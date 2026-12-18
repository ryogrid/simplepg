//! Phase 4 glue layer (design/04, design/05): the real QueryExecutor.
//!
//! Pipeline per statement (PostgreSQL tcop/postgres.c exec_simple_query
//! / exec_parse_message / exec_bind_message / exec_execute_message):
//!
//!   raw parse tree (parser/parser.zig, flex+bison)
//!     -> analyzed primnodes.Query / resolved DDL (parser/analyze.zig,
//!        catalog access through the CatalogProvider adapter below)
//!     -> planner.Query -> plannodes.Plan (optimizer/planner.zig)
//!     -> executor.Plan (executor/executor.zig)
//!
//! The three expression dialects (primnodes, plannodes, executor) are
//! bridged here. plannodes expressions are a lossy projection used for
//! costing and index/join matching; every plannodes Expr created here
//! is registered in a pointer map back to its primnodes original, so
//! executor conversion always starts from the full analyzed tree
//! (CASE/COALESCE/SubLink/casts survive). Executor Vars are slot
//! positions: each plan node output is described by a "shape" (the
//! list of (varno, attno) columns its slot carries, concatenated
//! left-to-right at joins), and conversion rewrites Vars against the
//! shape of the node that evaluates them. Only the top node projects
//! the visible target list; aggregate nodes project all target
//! entries (including resjunk) so ORDER BY above them can reference
//! output positions.
//!
//! DDL/utility dispatch goes to commands/ddl.zig and
//! access/transam/xact.zig; COPY FROM STDIN streams through the
//! dispatch COPY hooks into executor.copyIn, COPY TO STDOUT through
//! executor.copyOut. Statement boundaries run the xact protocol
//! (statementBegin/End/Error), so implicit transactions, aborted
//! blocks (25P02) and the ReadyForQuery status byte come from xact.

const std = @import("std");
const Allocator = std.mem.Allocator;

const dispatch = @import("dispatch.zig");
const protocol = @import("../libpq/protocol.zig");
const parser = @import("../parser/parser.zig");
const analyze = @import("../parser/analyze.zig");
const parsenodes = @import("../nodes/parsenodes.zig");
const prim = @import("../nodes/primnodes.zig");
const pn = @import("../nodes/plannodes.zig");
const planner = @import("../optimizer/planner.zig");
const executor = @import("../executor/executor.zig");
const ddl = @import("../commands/ddl.zig");
const ca = @import("../catalog/catalog_access.zig");
const catalog = @import("../catalog/catalog.zig");
const xact = @import("../access/transam/xact.zig");
const relcache = @import("../utils/cache/relcache.zig");
const types = @import("../utils/adt/types.zig");
const Datum = @import("../utils/adt/datum.zig").Datum;
const elog = @import("../utils/error/elog.zig");
const guc = @import("../utils/misc/guc.zig");
const nbtree = @import("../access/nbtree/nbtree.zig");
const vacuum = @import("../access/heap/vacuum.zig");

const PgError = elog.PgError;
const Oid = types.Oid;

fn raise(sqlstate: elog.Sqlstate, comptime fmt: []const u8, args: anytype) PgError {
    return elog.ereportError(sqlstate, fmt, args);
}
fn unsupported(comptime fmt: []const u8, args: anytype) PgError {
    return raise(.feature_not_supported, fmt, args);
}

/// Map storage/xact/ddl anyerror results onto PgError, preserving an
/// already-raised elog record.
fn mapAny(err: anyerror) PgError {
    return switch (err) {
        error.PgError => error.PgError,
        error.Fatal => error.Fatal,
        error.OutOfMemory => error.OutOfMemory,
        else => raise(.io_error, "storage error: {s}", .{@errorName(err)}),
    };
}

// ---------------------------------------------------------------------------
// CatalogProvider adapter: analyze.CatalogProvider over catalog_access
// ---------------------------------------------------------------------------

const ProviderCtx = struct {
    db: *ca.Database,
    arena: Allocator,

    fn lookupRelation(ctx: *anyopaque, schema: ?[]const u8, name: []const u8) ?analyze.RelationInfo {
        const self: *ProviderCtx = @ptrCast(@alignCast(ctx));
        const rel = (self.db.relationByName(schema, name) catch return null) orelse return null;
        const cols = self.arena.alloc(prim.ColumnInfo, rel.rd_att.attrs.len) catch return null;
        for (rel.rd_att.attrs, cols) |attr, *c| {
            c.* = .{
                .name = attr.attname,
                .type_oid = attr.atttypid,
                .typmod = attr.atttypmod,
                .attnum = attr.attnum,
                .not_null = attr.attnotnull,
                .attisdropped = attr.attisdropped,
            };
        }
        return .{
            .oid = rel.rd_id,
            .name = rel.rd_rel.relname,
            .namespace_oid = rel.rd_rel.relnamespace,
            .relkind = rel.rd_rel.relkind,
            .columns = cols,
        };
    }
    fn lookupType(ctx: *anyopaque, schema: ?[]const u8, name: []const u8) ?Oid {
        const self: *ProviderCtx = @ptrCast(@alignCast(ctx));
        _ = schema;
        const row = (self.db.typeByName(name) catch return null) orelse return null;
        return row.oid;
    }
    fn lookupFunction(ctx: *anyopaque, schema: ?[]const u8, name: []const u8, argtypes: []const Oid) ?analyze.FunctionInfo {
        const self: *ProviderCtx = @ptrCast(@alignCast(ctx));
        _ = schema;
        const row = (self.db.functionByName(name, argtypes) catch return null) orelse return null;
        return .{
            .oid = row.oid,
            .name = row.name,
            .argtypes = row.proargtypes,
            .rettype = row.prorettype,
            .is_agg = row.prokind == 'a',
        };
    }
    fn lookupOperator(_: *anyopaque, _: []const u8, _: Oid, _: Oid) ?analyze.OperatorInfo {
        return null; // compiled-in operator table only (design/04 §3)
    }
    fn provider(self: *ProviderCtx) analyze.CatalogProvider {
        return .{
            .ctx = self,
            .lookup_relation = lookupRelation,
            .lookup_type = lookupType,
            .lookup_function = lookupFunction,
            .lookup_operator = lookupOperator,
        };
    }
};

// ---------------------------------------------------------------------------
// Relation handles / planner index info from the catalogs
// ---------------------------------------------------------------------------

fn indexKeyAtts(db: *ca.Database, arena: Allocator, index_oid: Oid) ![]const u16 {
    const rows = try db.catalogCollect(2610, "indexrelid", index_oid);
    if (rows.len == 0) return &.{};
    const col_idx = catalog.lookupCatalog(2610).?.columnIndex("indkey").?;
    const indkey = try ca.decodeInt2Vector(arena, rows[0].values[col_idx].bytes);
    const out = try arena.alloc(u16, indkey.len);
    for (indkey, out) |a, *o| o.* = @intCast(a);
    return out;
}

fn relHandle(db: *ca.Database, arena: Allocator, rel: *const relcache.Relation) !executor.RelHandle {
    var indexes = std.ArrayList(executor.IndexHandle).empty;
    for (rel.rd_indexlist) |idx_oid| {
        const idx_rel = (try db.relationByOid(idx_oid)) orelse continue;
        const loc = db.locatorFor(idx_rel);
        const desc = try ddl.indexDescFor(db, idx_rel, loc);
        try indexes.append(arena, .{
            .desc = desc,
            .key_atts = try indexKeyAtts(db, arena, idx_oid),
            .name = idx_rel.rd_rel.relname,
        });
    }
    return .{
        .heap_rel = try db.heapRel(rel),
        .indexes = try indexes.toOwnedSlice(arena),
    };
}

fn plannerIndexes(db: *ca.Database, arena: Allocator, rel: *const relcache.Relation) ![]const planner.IndexInfo {
    var out = std.ArrayList(planner.IndexInfo).empty;
    for (rel.rd_indexlist) |idx_oid| {
        const idx_rel = (try db.relationByOid(idx_oid)) orelse continue;
        const key_atts = try indexKeyAtts(db, arena, idx_oid);
        const cols = try arena.alloc(i16, key_atts.len);
        for (key_atts, cols) |a, *c| c.* = @intCast(a);
        const desc = try ddl.indexDescFor(db, idx_rel, db.locatorFor(idx_rel));
        try out.append(arena, .{
            .oid = idx_oid,
            .name = idx_rel.rd_rel.relname,
            .columns = cols,
            .unique = desc.unique,
            .primary = idx_oid == rel.rd_pkindex,
            .pages = idx_rel.rd_rel.relpages,
            .tuples = idx_rel.rd_rel.reltuples,
        });
    }
    return out.toOwnedSlice(arena);
}

// ---------------------------------------------------------------------------
// primnodes -> plannodes expression projection (planner input)
// ---------------------------------------------------------------------------

const PlanCtx = struct {
    arena: Allocator,
    db: *ca.Database,
    /// plannodes Expr pointer -> primnodes original.
    back: std.AutoHashMap(*const pn.Expr, *const prim.Expr),

    fn init(arena: Allocator, db: *ca.Database) PlanCtx {
        return .{ .arena = arena, .db = db, .back = std.AutoHashMap(*const pn.Expr, *const prim.Expr).init(arena) };
    }

    fn reg(self: *PlanCtx, p: *pn.Expr, orig: *const prim.Expr) anyerror!*pn.Expr {
        self.back.put(p, orig) catch return error.OutOfMemory;
        return p;
    }
    fn mk(self: *PlanCtx, e: pn.Expr, orig: *const prim.Expr) anyerror!*pn.Expr {
        const p = self.arena.create(pn.Expr) catch return error.OutOfMemory;
        p.* = e;
        return self.reg(p, orig);
    }
    fn list(self: *PlanCtx, comptime T: type, items: []const T) anyerror![]T {
        return self.arena.dupe(T, items) catch return error.OutOfMemory;
    }

    fn expr(self: *PlanCtx, e: *const prim.Expr) anyerror!*pn.Expr {
        switch (e.*) {
            .var_ => |v| return self.mk(.{ .var_ = .{
                .varno = v.varno,
                .varattno = v.varattno,
                .vartype = v.vartype,
                .vartypmod = v.vartypmod,
                .varlevelsup = v.varlevelsup,
            } }, e),
            .const_ => |c| return self.mk(.{ .const_ = .{
                .consttype = c.consttype,
                .consttypmod = c.consttypmod,
                .constvalue = c.constvalue,
                .constisnull = c.constvalue.isNull(),
            } }, e),
            .param => |p| return self.mk(.{ .param = .{
                .paramid = p.paramid,
                .paramtype = p.paramtype,
                .paramtypmod = p.paramtypmod,
            } }, e),
            .op_expr => |o| {
                const converted_args = try self.args(o.args);
                return self.mk(.{ .op = .{
                    .opno = o.opno,
                    .opkind = switch (o.opkind) {
                        .add => .plus,
                        .sub, .unary_minus => .minus,
                        .mul => .mul,
                        .div => .div,
                        .mod => .mod,
                        .eq => .eq,
                        .ne => .ne,
                        .lt => .lt,
                        .le => .le,
                        .gt => .gt,
                        .ge => .ge,
                        .like => .like,
                        else => .other,
                    },
                    .opname = o.opname,
                    .result_type = o.resulttype,
                    .args = converted_args,
                } }, e);
            },
            .bool_expr => |b| return self.mk(.{ .bool_ = .{
                .boolop = switch (b.boolop) {
                    .and_op => .and_op,
                    .or_op => .or_op,
                    .not_op => .not_op,
                },
                .args = try self.args(b.args),
            } }, e),
            .func_expr => |f| return self.mk(.{ .func = .{
                .funcid = f.funcid,
                .funcname = f.funcname,
                .result_type = f.resulttype,
                .args = try self.args(f.args),
            } }, e),
            .aggref => |a| return self.mk(.{ .aggref = .{
                .aggfnoid = a.aggfnoid,
                .aggname = a.aggname,
                .result_type = a.aggtype,
                .args = try self.args(a.args),
                .aggstar = a.aggstar,
                .aggdistinct = a.aggdistinct,
            } }, e),
            .null_test => |n| return self.mk(.{ .null_test = .{
                .arg = try self.expr(n.arg),
                .is_not_null = n.is_not,
            } }, e),
            // Shapes plannodes lacks: project as a function call over
            // the subexpressions so relids/agg detection still work;
            // the pointer map restores the original for execution.
            .boolean_test => |b| return self.wrap(e, "boolean_test", prim.exprType(e), &.{b.arg}),
            .case_expr => |c| {
                var subs = std.ArrayList(*const prim.Expr).empty;
                if (c.arg) |a| subs.append(self.arena, a) catch return error.OutOfMemory;
                for (c.args) |w| {
                    subs.append(self.arena, w.expr) catch return error.OutOfMemory;
                    subs.append(self.arena, w.result) catch return error.OutOfMemory;
                }
                if (c.defresult) |d| subs.append(self.arena, d) catch return error.OutOfMemory;
                return self.wrap(e, "case", prim.exprType(e), subs.items);
            },
            .coalesce_expr => |c| return self.wrap(e, "coalesce", prim.exprType(e), c.args),
            .sub_link => |s| {
                if (s.testexpr) |t| return self.wrap(e, "sublink", prim.exprType(e), &.{t});
                return self.wrap(e, "sublink", prim.exprType(e), &.{});
            },
            .coerce_via_io => |c| return self.wrap(e, "coerce_via_io", prim.exprType(e), &.{c.arg}),
            .relabel_type => |r| return self.wrap(e, "relabel", prim.exprType(e), &.{r.arg}),
            .sql_value_function => return self.wrap(e, "sql_value_function", prim.exprType(e), &.{}),
        }
    }
    fn args(self: *PlanCtx, list_: []const *prim.Expr) anyerror![]const *pn.Expr {
        const out = self.arena.alloc(*pn.Expr, list_.len) catch return error.OutOfMemory;
        for (list_, out) |a, *o| o.* = try self.expr(a);
        return out;
    }
    fn wrap(self: *PlanCtx, orig: *const prim.Expr, name: []const u8, result_type: Oid, subs: []const *const prim.Expr) anyerror!*pn.Expr {
        const out = self.arena.alloc(*pn.Expr, subs.len) catch return error.OutOfMemory;
        for (subs, out) |a, *o| o.* = try self.expr(a);
        return self.mk(.{ .func = .{ .funcname = name, .result_type = result_type, .args = out } }, orig);
    }

    fn targetList(self: *PlanCtx, list_: []const *prim.TargetEntry) anyerror![]const pn.TargetEntry {
        const out = self.arena.alloc(pn.TargetEntry, list_.len) catch return error.OutOfMemory;
        for (list_, out) |te, *o| {
            o.* = .{
                .expr = try self.expr(te.expr),
                .resno = te.resno,
                .resname = te.resname,
                .resjunk = te.resjunk,
            };
        }
        return out;
    }

    fn splitAnd(self: *PlanCtx, e: ?*prim.Expr, out: *std.ArrayList(*pn.Expr)) anyerror!void {
        const q = e orelse return;
        if (q.* == .bool_expr and q.bool_expr.boolop == .and_op) {
            for (q.bool_expr.args) |a| try self.splitAnd(a, out);
            return;
        }
        out.append(self.arena, try self.expr(q)) catch return error.OutOfMemory;
    }

    fn collectQuals(self: *PlanCtx, jt: ?*prim.JoinTree, out: *std.ArrayList(*pn.Expr)) anyerror!void {
        const tree = jt orelse return;
        switch (tree.*) {
            .range_tbl_ref => {},
            .from_expr => |f| {
                for (f.fromlist) |item| try self.collectQuals(item, out);
                try self.splitAnd(f.quals, out);
            },
            .join_expr => |j| {
                if (j.jointype != .inner and j.jointype != .cross)
                    return unsupported("outer joins are not supported yet", .{});
                try self.collectQuals(j.larg, out);
                try self.collectQuals(j.rarg, out);
                try self.splitAnd(j.quals, out);
            },
        }
    }

    fn constInt(e: ?*prim.Expr) ?i64 {
        const x = e orelse return null;
        if (x.* == .const_ and !x.const_.constvalue.isNull())
            return x.const_.constvalue.asInt();
        return null;
    }

    /// primnodes.Query -> planner.Query (recursive for subquery RTEs).
    fn plannerQuery(self: *PlanCtx, q: *const prim.Query) anyerror!planner.Query {
        const arena = self.arena;
        var rtable = std.ArrayList(planner.RangeTblEntry).empty;
        for (q.rtable) |rte| {
            var entry = planner.RangeTblEntry{ .alias = rte.aliasname };
            switch (rte.kind) {
                .relation => {
                    const rel = (try self.db.relationByOid(rte.relid)) orelse
                        return raise(.undefined_table, "relation with OID {d} does not exist", .{rte.relid});
                    entry.rel = rel;
                    entry.indexes = try plannerIndexes(self.db, arena, rel);
                    // ANALYZE statistics from the in-memory store
                    // (vacuum.zig; no pg_statistic in v1).
                    const col_stats = vacuum.getStats(arena, self.db.db_oid, rel.rd_id);
                    if (col_stats.len > 0) {
                        const mapped = try arena.alloc(planner.ColumnStats, col_stats.len);
                        for (col_stats, mapped) |cs, *out| {
                            out.* = .{ .attno = cs.attno, .ndistinct = cs.ndistinct, .null_frac = cs.null_frac };
                        }
                        entry.stats = mapped;
                    }
                },
                .subquery => {
                    const sub = arena.create(planner.Query) catch return error.OutOfMemory;
                    sub.* = try self.plannerQuery(rte.subquery.?);
                    entry.subquery = sub;
                },
                .values, .join, .function => {},
            }
            rtable.append(arena, entry) catch return error.OutOfMemory;
        }

        var quals = std.ArrayList(*pn.Expr).empty;
        try self.collectQuals(q.jointree, &quals);

        var group_keys = std.ArrayList(pn.SortKey).empty;
        for (q.group_clause) |g| {
            const te = targetByResno(q, g.resno) orelse continue;
            group_keys.append(arena, .{ .expr = try self.expr(te.expr) }) catch return error.OutOfMemory;
        }
        var having = std.ArrayList(*pn.Expr).empty;
        try self.splitAnd(q.having_quals, &having);

        var sort_keys = std.ArrayList(pn.SortKey).empty;
        for (q.sort_clause) |s| {
            const te = targetByResno(q, s.resno) orelse continue;
            sort_keys.append(arena, .{
                .expr = try self.expr(te.expr),
                .descending = s.reverse,
                .nulls_first = s.nulls_first,
            }) catch return error.OutOfMemory;
        }

        // VALUES rows: INSERT rows are expanded to full table width
        // (target_list order); bare VALUES rows are output width.
        var values: []const []const *pn.Expr = &.{};
        if (q.values_lists.len > 0) {
            const rows = arena.alloc([]const *pn.Expr, q.values_lists.len) catch return error.OutOfMemory;
            for (q.values_lists, rows) |row, *out_row| {
                if (q.command_type == .insert) {
                    out_row.* = try self.expandInsertRow(q, row);
                } else {
                    const cells = arena.alloc(*pn.Expr, row.len) catch return error.OutOfMemory;
                    for (row, cells) |cell, *o| o.* = try self.expr(cell);
                    out_row.* = cells;
                }
            }
            values = rows;
        }

        return .{
            .command = switch (q.command_type) {
                .select => .select,
                .insert => .insert,
                .update => .update,
                .delete => .delete,
                .utility => return unsupported("utility statement in planner", .{}),
            },
            .range_table = try rtable.toOwnedSlice(arena),
            .target_list = try self.targetList(q.target_list),
            .quals = try quals.toOwnedSlice(arena),
            .group_clause = try group_keys.toOwnedSlice(arena),
            .having = try having.toOwnedSlice(arena),
            .sort_clause = try sort_keys.toOwnedSlice(arena),
            .limit_count = constInt(q.limit_count),
            .limit_offset = constInt(q.limit_offset) orelse 0,
            .distinct = q.distinct,
            .result_relation = q.result_relation,
            .returning = try self.targetList(q.returning_list),
            .values = values,
        };
    }

    /// One INSERT VALUES row (target-column width) -> full-width row
    /// in physical attno order, NULLs for unlisted columns. The
    /// mapping comes from target_list: resno = attnum, and the entry
    /// expr is the first row's source expr or a NULL default; source
    /// position is recovered by matching target columns in order.
    fn expandInsertRow(self: *PlanCtx, q: *const prim.Query, row: []const *prim.Expr) anyerror![]const *pn.Expr {
        const rte = q.rtable[q.result_relation - 1];
        const natts = rte.columns.len;
        const out = self.arena.alloc(*pn.Expr, natts) catch return error.OutOfMemory;
        for (out) |*o| o.* = try self.mk(.{ .const_ = .{ .consttype = types.TEXTOID, .constvalue = Datum.null_datum, .constisnull = true } }, q.target_list[0].expr);
        // target_list entries in attno order; entries whose expr is a
        // NULL const and which were not listed get NULL. Listed
        // columns appear in row order; identify them as the entries
        // that are not analyzer-inserted NULL defaults... but a listed
        // NULL is indistinguishable. Use values row width: the first
        // row's source exprs are exactly the non-default target
        // exprs, in target-column order, by pointer identity.
        var src_pos = std.AutoHashMap(*const prim.Expr, usize).init(self.arena);
        if (q.values_lists.len > 0) {
            for (q.values_lists[0], 0..) |cell, i|
                src_pos.put(cell, i) catch return error.OutOfMemory;
        }
        for (q.target_list) |te| {
            const idx: usize = @intCast(te.resno - 1);
            if (src_pos.get(te.expr)) |pos| {
                out[idx] = try self.expr(row[pos]);
            } else {
                out[idx] = try self.expr(te.expr); // NULL default
            }
        }
        return out;
    }
};

fn targetByResno(q: *const prim.Query, resno: i16) ?*prim.TargetEntry {
    for (q.target_list) |te| if (te.resno == resno) return te;
    return null;
}

// ---------------------------------------------------------------------------
// plannodes.Plan -> executor.Plan conversion
// ---------------------------------------------------------------------------

/// One column of a plan node's output slot.
const ShapeCol = struct { varno: u32, attno: i16 };
const Shape = []const ShapeCol;

const Converted = struct {
    plan: *executor.Plan,
    shape: Shape,
    /// What the output slot carries: shape columns, exactly the
    /// visible target list, or all target entries incl. resjunk
    /// (aggregate output).
    output: enum { shape, visible, all_targets } = .shape,
};

const VarMode = union(enum) {
    /// Vars resolve against one concatenated shape (scan slot).
    scan: Shape,
    /// Join qual: left vars -> outer slot, right vars -> inner slot.
    join: struct { left: Shape, right: Shape },
    /// RETURNING / UPDATE SET / EPQ: vars of the result relation
    /// resolve to physical attnos; anything else is unsupported.
    result_rel: u32,
    /// Aggregate output: group-key exprs -> scan positions,
    /// Aggrefs -> agg_values positions.
    agg: struct { group_prims: []const *const prim.Expr, agg_prims: []const *const prim.Expr },
};

const ExecCtx = struct {
    arena: Allocator,
    db: *ca.Database,
    pctx: *PlanCtx,
    /// Shape of the enclosing query level (correlated Vars).
    outer_shape: ?Shape = null,
    /// Shape of the enclosing query level for correlated Vars
    /// (varlevelsup > 0); distinct from outer_shape, which join
    /// conversion temporarily repurposes for parameterized scans.
    corr_shape: ?Shape = null,
    db_user_name: []const u8 = "postgres",
    db_name: []const u8 = "postgres",

    fn mk(self: *ExecCtx, e: executor.Expr) anyerror!*executor.Expr {
        const p = self.arena.create(executor.Expr) catch return error.OutOfMemory;
        p.* = e;
        return p;
    }
    fn mkPlan(self: *ExecCtx, node: executor.PlanNode) anyerror!*executor.Plan {
        const p = self.arena.create(executor.Plan) catch return error.OutOfMemory;
        p.* = .{ .node = node };
        return p;
    }

    fn shapePos(shape: Shape, varno: u32, attno: i16) ?u16 {
        for (shape, 0..) |c, i| {
            if (c.varno == varno and c.attno == attno) return @intCast(i + 1);
        }
        return null;
    }

    fn varExpr(self: *ExecCtx, v: *const prim.Var, mode: VarMode) anyerror!*executor.Expr {
        if (v.varlevelsup > 0) {
            if (v.varlevelsup != 1) return unsupported("correlated subqueries nested more than one level are not supported", .{});
            const shape = self.corr_shape orelse self.outer_shape orelse
                return raise(.internal_error, "outer reference without outer shape", .{});
            const pos = shapePos(shape, v.varno, v.varattno) orelse
                return unsupported("correlated reference to column not in outer row", .{});
            return self.mk(.{ .result_type = v.vartype, .typmod = v.vartypmod, .node = .{ .var_ = .{ .scope = .corr, .attno = pos } } });
        }
        switch (mode) {
            .scan => |shape| {
                const pos = shapePos(shape, v.varno, v.varattno) orelse
                    return unsupported("column reference outside plan shape", .{});
                return self.mk(.{ .result_type = v.vartype, .typmod = v.vartypmod, .node = .{ .var_ = .{ .scope = .scan, .attno = pos } } });
            },
            .join => |j| {
                if (shapePos(j.left, v.varno, v.varattno)) |pos|
                    return self.mk(.{ .result_type = v.vartype, .typmod = v.vartypmod, .node = .{ .var_ = .{ .scope = .outer, .attno = pos } } });
                if (shapePos(j.right, v.varno, v.varattno)) |pos|
                    return self.mk(.{ .result_type = v.vartype, .typmod = v.vartypmod, .node = .{ .var_ = .{ .scope = .inner, .attno = pos } } });
                return unsupported("join qual column outside join shape", .{});
            },
            .result_rel => |rr| {
                if (v.varno != rr)
                    return unsupported("references to other relations in UPDATE SET/RETURNING are not supported", .{});
                return self.mk(.{ .result_type = v.vartype, .typmod = v.vartypmod, .node = .{ .var_ = .{ .scope = .scan, .attno = @intCast(v.varattno) } } });
            },
            .agg => return unsupported("non-grouped column in aggregate output", .{}),
        }
    }

    fn exprList(self: *ExecCtx, list_: []const *prim.Expr, mode: VarMode) anyerror![]const *const executor.Expr {
        const out = self.arena.alloc(*const executor.Expr, list_.len) catch return error.OutOfMemory;
        for (list_, out) |a, *o| o.* = try self.expr(a, mode);
        return out;
    }

    /// primnodes Expr -> executor Expr under a Var resolution mode.
    fn expr(self: *ExecCtx, e: *const prim.Expr, mode: VarMode) anyerror!*executor.Expr {
        const rt = prim.exprType(e);
        const tm = prim.exprTypmod(e);
        switch (e.*) {
            .var_ => |v| {
                // In agg mode a Var may be a group key.
                if (mode == .agg) {
                    for (mode.agg.group_prims, 0..) |g, i| {
                        if (g.* == .var_ and g.var_.varno == v.varno and g.var_.varattno == v.varattno and v.varlevelsup == 0)
                            return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .var_ = .{ .scope = .scan, .attno = @intCast(i + 1) } } });
                    }
                }
                return self.varExpr(v, mode);
            },
            .const_ => |c| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .const_ = c.constvalue } }),
            .param => |p| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .param = @intCast(p.paramid) } }),
            .op_expr => |o| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .op = .{
                .op = switch (o.opkind) {
                    .add => .add,
                    .sub => .sub,
                    .mul => .mul,
                    .div => .div,
                    .mod => .mod,
                    .pow => .pow,
                    .eq => .eq,
                    .ne => .ne,
                    .lt => .lt,
                    .le => .le,
                    .gt => .gt,
                    .ge => .ge,
                    .concat => .concat,
                    .like => .like,
                    .not_like => .not_like,
                    .ilike => .ilike,
                    .not_ilike => .not_ilike,
                    .regex_match => .regex_match,
                    .regex_not_match => .regex_not_match,
                    .regex_imatch => .regex_imatch,
                    .regex_not_imatch => .regex_not_imatch,
                    .unary_minus => .neg,
                    .unary_plus => return self.expr(o.args[0], mode),
                },
                .args = try self.exprList(o.args, mode),
            } } }),
            .bool_expr => |b| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .bool_ = .{
                .op = switch (b.boolop) {
                    .and_op => .and_,
                    .or_op => .or_,
                    .not_op => .not_,
                },
                .args = try self.exprList(b.args, mode),
            } } }),
            .func_expr => |f| {
                if (funcKind(f.funcname)) |kind| {
                    return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .func = .{
                        .func = kind,
                        .args = try self.exprList(f.args, mode),
                    } } });
                }
                // Cast functions are named by the target type's
                // internal name (analyzer castFunc); version() and
                // friends are handled as special forms.
                if (std.mem.eql(u8, f.funcname, "current_database"))
                    return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .const_ = Datum.fromBytes(self.db_name) } });
                if (std.mem.eql(u8, f.funcname, "current_schema"))
                    return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .const_ = Datum.fromBytes("public") } });
                if (std.mem.eql(u8, f.funcname, "pg_backend_pid"))
                    return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .const_ = Datum.fromInt(std.os.linux.getpid()) } });
                if (std.mem.eql(u8, f.funcname, "version"))
                    return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .const_ = Datum.fromBytes("PostgreSQL 19.0 on x86_64-pc-linux-gnu (simplepg, Zig port)") } });
                if (f.args.len == 1 and isTypeName(f.funcname)) {
                    return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .cast = .{
                        .arg = try self.expr(f.args[0], mode),
                    } } });
                }
                return unsupported("function {s} is not supported by the executor", .{f.funcname});
            },
            .aggref => {
                if (mode != .agg) return unsupported("aggregate outside aggregate node", .{});
                for (mode.agg.agg_prims, 0..) |g, i| {
                    if (g == e)
                        return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .aggref = .{ .aggno = @intCast(i) } } });
                }
                return unsupported("aggregate not collected by planner", .{});
            },
            .null_test => |n| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .null_test = .{
                .kind = if (n.is_not) .is_not_null else .is_null,
                .arg = try self.expr(n.arg, mode),
            } } }),
            .boolean_test => |b| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .null_test = .{
                .kind = switch (b.kind) {
                    .is_true => .is_true,
                    .is_not_true => .is_not_true,
                    .is_false => .is_false,
                    .is_not_false => .is_not_false,
                    .is_unknown => .is_null,
                    .is_not_unknown => .is_not_null,
                },
                .arg = try self.expr(b.arg, mode),
            } } }),
            .case_expr => |c| {
                const whens = self.arena.alloc(executor.WhenClause, c.args.len) catch return error.OutOfMemory;
                for (c.args, whens) |w, *o| {
                    o.* = .{
                        .cond = try self.expr(w.expr, mode),
                        .result = try self.expr(w.result, mode),
                    };
                }
                return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .case_ = .{
                    .arg = if (c.arg) |a| try self.expr(a, mode) else null,
                    .whens = whens,
                    .else_ = if (c.defresult) |d| try self.expr(d, mode) else null,
                } } });
            },
            .coalesce_expr => |c| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{
                .coalesce = try self.exprList(c.args, mode),
            } }),
            .sub_link => |s| {
                // The subquery's outer shape is the current scan shape.
                const cur_shape: ?Shape = switch (mode) {
                    .scan => |shape| shape,
                    else => null,
                };
                var sub_ctx = self.*;
                sub_ctx.outer_shape = cur_shape;
                sub_ctx.corr_shape = cur_shape;
                const sub = try sub_ctx.convertQuery(s.subselect);
                const op: executor.Op = if (s.testexpr) |t| blk: {
                    _ = t;
                    break :blk .eq; // analyzer encodes IN as ANY with eq
                } else .eq;
                return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .sublink = .{
                    .kind = switch (s.sublink_type) {
                        .exists => .exists,
                        .scalar => .scalar,
                        .any => .any,
                        .all => .all,
                    },
                    .op = op,
                    .testexpr = if (s.testexpr) |t| try self.expr(t, mode) else null,
                    .subplan = sub.plan,
                } } });
            },
            .coerce_via_io => |c| return self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .cast = .{
                .arg = try self.expr(c.arg, mode),
            } } }),
            .relabel_type => |r| {
                const inner = try self.expr(r.arg, mode);
                // Binary-compatible relabel: keep the node, restamp type.
                const copy = try self.mk(inner.*);
                copy.result_type = rt;
                copy.typmod = tm;
                return copy;
            },
            .sql_value_function => |s| {
                return switch (s.op) {
                    .current_timestamp, .localtimestamp => self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .func = .{ .func = .now, .args = &.{} } } }),
                    .current_user, .session_user, .user => self.mk(.{ .result_type = rt, .typmod = tm, .node = .{ .const_ = Datum.fromBytes(self.db_user_name) } }),
                    .current_date, .current_time => unsupported("CURRENT_DATE/CURRENT_TIME are not supported", .{}),
                };
            },
        }
    }

    fn primOf(self: *ExecCtx, e: *const pn.Expr) ?*const prim.Expr {
        return self.pctx.back.get(e);
    }

    /// Convert a planner qual list (ANDed) to one executor qual.
    fn qual(self: *ExecCtx, quals: []const *pn.Expr, mode: VarMode) anyerror!?*const executor.Expr {
        if (quals.len == 0) return null;
        const parts = self.arena.alloc(*const executor.Expr, quals.len) catch return error.OutOfMemory;
        for (quals, parts) |q, *o| {
            const orig = self.primOf(q) orelse
                return unsupported("planner qual without analyzed original", .{});
            o.* = try self.expr(orig, mode);
        }
        if (parts.len == 1) return parts[0];
        return try self.mk(.{ .result_type = types.BOOLOID, .node = .{ .bool_ = .{ .op = .and_, .args = parts } } });
    }

    fn rteShape(self: *ExecCtx, q: *const prim.Query, varno: u32) anyerror!Shape {
        const rte = q.rtable[varno - 1];
        const cols = self.arena.alloc(ShapeCol, rte.columns.len) catch return error.OutOfMemory;
        for (rte.columns, cols) |c, *o| o.* = .{ .varno = varno, .attno = c.attnum };
        return cols;
    }

    fn concatShape(self: *ExecCtx, a: Shape, b: Shape) anyerror!Shape {
        const out = self.arena.alloc(ShapeCol, a.len + b.len) catch return error.OutOfMemory;
        @memcpy(out[0..a.len], a);
        @memcpy(out[a.len..], b);
        return out;
    }

    /// Full query conversion: prim Query -> planner -> executor Plan
    /// projecting the visible target list (or RETURNING for DML).
    fn convertQuery(self: *ExecCtx, q: *const prim.Query) anyerror!Converted {
        if (q.set_op != .none) return self.convertSetOp(q);
        // The planner has no outer-join concept (flat qual list), so
        // SELECTs whose jointree contains LEFT/RIGHT/FULL JOIN take a
        // direct executor-plan path: seq scans + nestloop joins in
        // jointree order. This is the psql catalog-query shape
        // (\dt, \d); aggregates/groups still go through the planner
        // and therefore reject outer joins for now.
        if (q.command_type == .select and !q.has_aggs and q.group_clause.len == 0 and
            q.having_quals == null and hasOuterJoin(q.jointree))
            return self.convertDirectSelect(q);
        if (q.command_type == .insert and q.select_query != null)
            return self.convertInsertSelect(q);
        const pq = try self.pctx.plannerQuery(q);
        const plan = planner.planQuery(self.arena, &pq, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return unsupported("query shape is not supported by the planner", .{}),
        };
        var conv = try self.convertPlan(q, plan);
        if (q.command_type == .select and conv.output != .visible) {
            const proj = try self.mkPlan(.{ .result = .{ .child = conv.plan } });
            if (conv.output == .shape) {
                proj.targetlist = try self.visibleTargetList(q, .{ .scan = conv.shape });
            } else {
                // Aggregate output: pick visible positions.
                var tl = std.ArrayList(executor.TargetEntry).empty;
                for (q.target_list, 0..) |te, i| {
                    if (te.resjunk) continue;
                    tl.append(self.arena, .{
                        .expr = try self.mk(.{ .result_type = prim.exprType(te.expr), .node = .{ .var_ = .{ .scope = .scan, .attno = @intCast(i + 1) } } }),
                        .resname = te.resname orelse "?column?",
                    }) catch return error.OutOfMemory;
                }
                proj.targetlist = tl.toOwnedSlice(self.arena) catch return error.OutOfMemory;
            }
            conv = .{ .plan = proj, .shape = &.{}, .output = .visible };
        }
        // Non-constant LIMIT/OFFSET the planner could not fold.
        if (q.limit_count != null or q.limit_offset != null) {
            const need_wrap = plan.* != .limit;
            if (need_wrap) {
                const wrapped = try self.mkPlan(.{ .limit = .{
                    .child = conv.plan,
                    .count = if (q.limit_count) |e| try self.expr(e, .{ .scan = conv.shape }) else null,
                    .offset = if (q.limit_offset) |e| try self.expr(e, .{ .scan = conv.shape }) else null,
                } });
                conv.plan = wrapped;
            }
        }
        return conv;
    }

    fn hasOuterJoin(jt: ?*prim.JoinTree) bool {
        const tree = jt orelse return false;
        return switch (tree.*) {
            .range_tbl_ref => false,
            .from_expr => |f| blk: {
                for (f.fromlist) |item| if (hasOuterJoin(item)) break :blk true;
                break :blk false;
            },
            .join_expr => |j| j.jointype == .left or j.jointype == .right or j.jointype == .full or
                hasOuterJoin(j.larg) or hasOuterJoin(j.rarg),
        };
    }

    /// Build an executor plan directly from the jointree (nestloop
    /// joins, seq scans), then sort/project/distinct. WHERE quals from
    /// FromExpr apply at the node that completes their scope: the
    /// topmost from_expr qual is applied over the whole join shape.
    fn convertDirectSelect(self: *ExecCtx, q: *const prim.Query) anyerror!Converted {
        var conv = try self.directJointree(q, q.jointree.?);
        if (q.sort_clause.len > 0) {
            const keys = self.arena.alloc(executor.SortKey, q.sort_clause.len) catch return error.OutOfMemory;
            for (q.sort_clause, keys) |sc, *o| {
                const te = targetByResno(q, sc.resno) orelse
                    return unsupported("sort key without target entry", .{});
                o.* = .{
                    .expr = try self.expr(te.expr, .{ .scan = conv.shape }),
                    .desc = sc.reverse,
                    .nulls_first = sc.nulls_first,
                };
            }
            const p = try self.mkPlan(.{ .sort = .{ .child = conv.plan, .keys = keys } });
            conv.plan = p;
        }
        const proj = try self.mkPlan(.{ .result = .{ .child = conv.plan } });
        proj.targetlist = try self.visibleTargetList(q, .{ .scan = conv.shape });
        var plan = proj;
        if (q.distinct) {
            const keys = self.arena.alloc(*const executor.Expr, proj.targetlist.len) catch return error.OutOfMemory;
            for (proj.targetlist, keys, 0..) |te, *o, i| {
                o.* = try self.mk(.{ .result_type = te.expr.result_type, .node = .{ .var_ = .{ .scope = .scan, .attno = @intCast(i + 1) } } });
            }
            plan = try self.mkPlan(.{ .unique = .{ .child = proj, .key_exprs = keys } });
        }
        return .{ .plan = plan, .shape = &.{}, .output = .visible };
    }

    fn directJointree(self: *ExecCtx, q: *const prim.Query, jt: *prim.JoinTree) anyerror!Converted {
        switch (jt.*) {
            .range_tbl_ref => |varno| {
                const rte = q.rtable[varno - 1];
                if (rte.kind == .function) {
                    const fargs = self.arena.alloc(*const executor.Expr, rte.func_args.len) catch return error.OutOfMemory;
                    for (rte.func_args, fargs) |a, *o|
                        o.* = try self.expr(a, .{ .scan = self.outer_shape orelse &.{} });
                    const p = try self.mkPlan(.{ .function_scan = .{ .args = fargs } });
                    return .{ .plan = p, .shape = try self.rteShape(q, varno) };
                }
                if (rte.kind != .relation)
                    return unsupported("outer join over subquery/values is not supported yet", .{});
                const rel = (try self.db.relationByOid(rte.relid)) orelse
                    return raise(.undefined_table, "relation with OID {d} does not exist", .{rte.relid});
                const p = try self.mkPlan(.{ .seq_scan = .{ .rel = try relHandle(self.db, self.arena, rel) } });
                return .{ .plan = p, .shape = try self.rteShape(q, varno) };
            },
            .from_expr => |f| {
                if (f.fromlist.len == 0) {
                    const p = try self.mkPlan(.{ .result = .{ .child = null } });
                    if (f.quals) |quals| p.qual = try self.expr(quals, .{ .scan = &.{} });
                    return .{ .plan = p, .shape = &.{} };
                }
                var conv = try self.directJointree(q, f.fromlist[0]);
                for (f.fromlist[1..]) |item| {
                    const right = try self.directJointree(q, item);
                    const shape = try self.concatShape(conv.shape, right.shape);
                    const p = try self.mkPlan(.{ .nest_loop = .{ .left = conv.plan, .right = right.plan, .join_type = .inner, .left_width = conv.shape.len, .right_width = right.shape.len } });
                    conv = .{ .plan = p, .shape = shape };
                }
                if (f.quals) |quals| {
                    // WHERE over the concatenated shape: wrap in Result
                    // so the qual sees scan-scope Vars in shape order.
                    const p = try self.mkPlan(.{ .result = .{ .child = conv.plan } });
                    p.qual = try self.expr(quals, .{ .scan = conv.shape });
                    conv.plan = p;
                }
                return conv;
            },
            .join_expr => |j| {
                const left = try self.directJointree(q, j.larg);
                const right = try self.directJointree(q, j.rarg);
                const jt_exec: executor.JoinType = switch (j.jointype) {
                    .inner, .cross => .inner,
                    .left => .left,
                    .right => .right,
                    .full => .full,
                };
                // Executor nestloop implements left (and inner/semi/
                // anti); right/full need side swapping with shape
                // reordering, not done in v1.
                if (jt_exec == .right or jt_exec == .full)
                    return unsupported("RIGHT/FULL JOIN is not supported yet", .{});
                const p = try self.mkPlan(.{ .nest_loop = .{ .left = left.plan, .right = right.plan, .join_type = jt_exec, .left_width = left.shape.len, .right_width = right.shape.len } });
                if (j.quals) |quals|
                    p.qual = try self.expr(quals, .{ .join = .{ .left = left.shape, .right = right.shape } });
                return .{ .plan = p, .shape = try self.concatShape(left.shape, right.shape) };
            },
        }
    }

    fn convertSetOp(self: *ExecCtx, q: *const prim.Query) anyerror!Converted {
        if (q.set_op != .union_op)
            return unsupported("INTERSECT/EXCEPT are not supported yet", .{});
        const left = try self.convertQuery(q.larg.?);
        const right = try self.convertQuery(q.rarg.?);
        // Both children project their visible target lists (analyzer
        // already coerced them to the common output types).
        const children = self.arena.alloc(*const executor.Plan, 2) catch return error.OutOfMemory;
        children[0] = left.plan;
        children[1] = right.plan;
        const col_types = self.arena.alloc(Oid, q.target_list.len) catch return error.OutOfMemory;
        for (q.target_list, col_types) |te, *o| o.* = prim.exprType(te.expr);
        var plan = try self.mkPlan(.{ .append = .{
            .children = children,
            .distinct = !q.set_all,
            .col_types = col_types,
        } });
        if (q.sort_clause.len > 0) {
            const keys = self.arena.alloc(executor.SortKey, q.sort_clause.len) catch return error.OutOfMemory;
            for (q.sort_clause, keys) |sc, *o| {
                const te = targetByResno(q, sc.resno) orelse
                    return unsupported("sort key without target entry", .{});
                o.* = .{
                    .expr = try self.mk(.{ .result_type = prim.exprType(te.expr), .node = .{ .var_ = .{ .scope = .scan, .attno = @intCast(sc.resno) } } }),
                    .desc = sc.reverse,
                    .nulls_first = sc.nulls_first,
                };
            }
            plan = try self.mkPlan(.{ .sort = .{ .child = plan, .keys = keys } });
        }
        if (q.limit_count != null or q.limit_offset != null) {
            plan = try self.mkPlan(.{ .limit = .{
                .child = plan,
                .count = if (q.limit_count) |e| try self.expr(e, .{ .scan = &.{} }) else null,
                .offset = if (q.limit_offset) |e| try self.expr(e, .{ .scan = &.{} }) else null,
            } });
        }
        return .{ .plan = plan, .shape = &.{}, .output = .visible };
    }

    fn convertInsertSelect(self: *ExecCtx, q: *const prim.Query) anyerror!Converted {
        const sel = q.select_query.?;
        const child = try self.convertQuery(sel);
        // Project select output to full table width.
        const rte = q.rtable[q.result_relation - 1];
        const rel = (try self.db.relationByOid(rte.relid)) orelse
            return raise(.undefined_table, "relation with OID {d} does not exist", .{rte.relid});
        const handle = try relHandle(self.db, self.arena, rel);
        const natts = rel.rd_att.attrs.len;
        const proj = self.arena.alloc(executor.TargetEntry, natts) catch return error.OutOfMemory;
        // target_list exprs are the (coerced) select target exprs or
        // NULL defaults; select output positions match by pointer.
        for (proj) |*p| p.* = .{ .expr = try self.mk(.{ .result_type = types.TEXTOID, .node = .{ .const_ = Datum.null_datum } }) };
        for (q.target_list) |te| {
            const idx: usize = @intCast(te.resno - 1);
            var pos: ?usize = null;
            for (sel.target_list, 0..) |ste, i| {
                if (!ste.resjunk and ste.expr == te.expr) pos = i;
            }
            if (pos) |p| {
                proj[idx] = .{ .expr = try self.mk(.{
                    .result_type = prim.exprType(te.expr),
                    .node = .{ .var_ = .{ .scope = .scan, .attno = @intCast(p + 1) } },
                }) };
            } else {
                proj[idx] = .{ .expr = try self.expr(te.expr, .{ .scan = child.shape }) };
            }
        }
        const proj_plan = try self.mkPlan(.{ .result = .{ .child = child.plan } });
        proj_plan.targetlist = proj;
        const modify = try self.mkPlan(.{ .modify_table = .{
            .operation = .insert,
            .rel = handle,
            .child = proj_plan,
        } });
        modify.targetlist = try self.returningList(q);
        return .{ .plan = modify, .shape = &.{}, .output = .visible };
    }

    fn returningList(self: *ExecCtx, q: *const prim.Query) anyerror![]const executor.TargetEntry {
        const out = self.arena.alloc(executor.TargetEntry, q.returning_list.len) catch return error.OutOfMemory;
        for (q.returning_list, out) |te, *o| {
            o.* = .{
                .expr = try self.expr(te.expr, .{ .result_rel = q.result_relation }),
                .resname = te.resname orelse "?column?",
            };
        }
        return out;
    }

    /// Convert one plannodes.Plan node. `q` is the owning prim Query
    /// (for RTE shapes and DML details).
    fn convertPlan(self: *ExecCtx, q: *const prim.Query, plan: *const pn.Plan) anyerror!Converted {
        switch (plan.*) {
            .seq_scan => |n| {
                const rte = q.rtable[n.scanrelid - 1];
                if (rte.kind == .values) {
                    const rows = try self.valuesRows(rte.values_lists);
                    const p = try self.mkPlan(.{ .values_scan = .{ .rows = rows } });
                    p.qual = try self.qual(n.base.qual, .{ .scan = try self.rteShape(q, n.scanrelid) });
                    return .{ .plan = p, .shape = try self.rteShape(q, n.scanrelid) };
                }
                if (rte.kind == .function) {
                    // generate_series: args may reference outer
                    // (correlated) Vars; same-level lateral Vars
                    // resolve against the recorded outer shape.
                    const fargs = self.arena.alloc(*const executor.Expr, rte.func_args.len) catch return error.OutOfMemory;
                    for (rte.func_args, fargs) |a, *o|
                        o.* = try self.expr(a, .{ .scan = self.outer_shape orelse &.{} });
                    const p = try self.mkPlan(.{ .function_scan = .{ .args = fargs } });
                    p.qual = try self.qual(n.base.qual, .{ .scan = try self.rteShape(q, n.scanrelid) });
                    return .{ .plan = p, .shape = try self.rteShape(q, n.scanrelid) };
                }
                const rel = (try self.db.relationByOid(rte.relid)) orelse
                    return raise(.undefined_table, "relation with OID {d} does not exist", .{rte.relid});
                const shape = try self.rteShape(q, n.scanrelid);
                const p = try self.mkPlan(.{ .seq_scan = .{ .rel = try relHandle(self.db, self.arena, rel) } });
                p.qual = try self.qual(n.base.qual, .{ .scan = shape });
                return .{ .plan = p, .shape = shape };
            },
            .index_scan => |n| {
                const rte = q.rtable[n.scanrelid - 1];
                const rel = (try self.db.relationByOid(rte.relid)) orelse
                    return raise(.undefined_table, "relation with OID {d} does not exist", .{rte.relid});
                const handle = try relHandle(self.db, self.arena, rel);
                var index_handle: ?executor.IndexHandle = null;
                for (handle.indexes, rel.rd_indexlist) |ih, idx_oid| {
                    if (idx_oid == n.indexoid) index_handle = ih;
                }
                const ih = index_handle orelse
                    return raise(.internal_error, "index {d} not found on relation", .{n.indexoid});
                const shape = try self.rteShape(q, n.scanrelid);
                const keys = self.arena.alloc(executor.IndexQual, n.indexquals.len) catch return error.OutOfMemory;
                for (n.indexquals, keys) |iq, *o| {
                    // Index column position (1-based) within the index.
                    var attno: u16 = 0;
                    for (ih.key_atts, 0..) |ka, i| {
                        if (ka == @as(u16, @intCast(iq.index_attno))) attno = @intCast(i + 1);
                    }
                    const orig = self.primOf(iq.expr) orelse
                        return unsupported("index qual without analyzed original", .{});
                    // The qual expr may reference outer relations
                    // (parameterized nestloop inner): those Vars are
                    // evaluated against the outer slot, whose shape
                    // is the join's left shape — recorded by the
                    // caller in outer_shape during join conversion.
                    const mode: VarMode = if (self.outer_shape) |os| .{ .scan = os } else .{ .scan = shape };
                    const converted = try self.indexQualExpr(orig, mode, shape);
                    o.* = .{
                        .attno = attno,
                        .strategy = switch (iq.strategy) {
                            .eq => .equal,
                            .lt => .less,
                            .le => .less_equal,
                            .gt => .greater,
                            .ge => .greater_equal,
                            else => .equal,
                        },
                        .expr = converted,
                    };
                }
                const p = try self.mkPlan(.{ .index_scan = .{
                    .rel = handle,
                    .index = ih,
                    .scan_keys = keys,
                } });
                p.qual = try self.qual(n.base.qual, .{ .scan = shape });
                return .{ .plan = p, .shape = shape };
            },
            .subquery_scan => |n| {
                const rte = q.rtable[n.scanrelid - 1];
                const sub = try self.convertQuery(rte.subquery.?);
                const shape = try self.rteShape(q, n.scanrelid);
                // Subquery output positions are the shape columns;
                // wrap in Result to apply the scan qual.
                const p = try self.mkPlan(.{ .result = .{ .child = sub.plan } });
                p.qual = try self.qual(n.base.qual, .{ .scan = shape });
                return .{ .plan = p, .shape = shape };
            },
            .nest_loop => |n| return self.convertJoin(q, .nest_loop, n.outer, n.inner, n.jointype, n.joinquals, &.{}, &.{}),
            .hash_join => |n| return self.convertJoin(q, .hash_join, n.outer, n.inner, n.jointype, n.joinquals, n.hashquals, &.{}),
            .merge_join => |n| return self.convertJoin(q, .merge_join, n.outer, n.inner, n.jointype, n.joinquals, &.{}, n.mergequals),
            .sort => |n| {
                const child = try self.convertPlan(q, n.subplan);
                const keys = self.arena.alloc(executor.SortKey, n.sort_keys.len) catch return error.OutOfMemory;
                for (n.sort_keys, keys) |k, *o| {
                    o.* = .{
                        .expr = try self.sortKeyExpr(q, k.expr, child.shape),
                        .desc = k.descending,
                        .nulls_first = k.nulls_first,
                    };
                }
                const p = try self.mkPlan(.{ .sort = .{ .child = child.plan, .keys = keys } });
                return .{ .plan = p, .shape = child.shape, .output = child.output };
            },
            .agg => |n| return self.convertAgg(q, n),
            .limit => |n| {
                const child = try self.convertPlan(q, n.subplan);
                const p = try self.mkPlan(.{ .limit = .{
                    .child = child.plan,
                    .count = if (n.limit_count) |c| try self.mk(.{ .result_type = types.INT8OID, .node = .{ .const_ = Datum.fromInt(c) } }) else null,
                    .offset = if (n.limit_offset != 0) try self.mk(.{ .result_type = types.INT8OID, .node = .{ .const_ = Datum.fromInt(n.limit_offset) } }) else null,
                } });
                return .{ .plan = p, .shape = child.shape, .output = child.output };
            },
            .unique => |n| {
                const child = try self.convertPlan(q, n.subplan);
                const keys = self.arena.alloc(*const executor.Expr, n.unique_keys.len) catch return error.OutOfMemory;
                for (n.unique_keys, keys) |k, *o| o.* = try self.sortKeyExpr(q, k.expr, child.shape);
                const p = try self.mkPlan(.{ .unique = .{ .child = child.plan, .key_exprs = keys } });
                return .{ .plan = p, .shape = child.shape, .output = child.output };
            },
            .result => |n| {
                // SELECT with no FROM (or one-time filter).
                const p = try self.mkPlan(.{ .result = .{ .child = null } });
                p.qual = try self.qual(n.base.qual, .{ .scan = &.{} });
                p.targetlist = try self.visibleTargetList(q, .{ .scan = &.{} });
                return .{ .plan = p, .shape = &.{}, .output = .visible };
            },
            .values_scan => |n| {
                const rows = self.arena.alloc([]const *const executor.Expr, n.values.len) catch return error.OutOfMemory;
                for (n.values, rows) |row, *out_row| {
                    const cells = self.arena.alloc(*const executor.Expr, row.len) catch return error.OutOfMemory;
                    for (row, cells) |cell, *o| {
                        const orig = self.primOf(cell) orelse
                            return unsupported("VALUES cell without analyzed original", .{});
                        o.* = try self.expr(orig, .{ .scan = &.{} });
                    }
                    out_row.* = cells;
                }
                const p = try self.mkPlan(.{ .values_scan = .{ .rows = rows } });
                return .{ .plan = p, .shape = &.{}, .output = .visible };
            },
            .append => return unsupported("Append plans are not supported yet", .{}),
            .modify_table => |n| return self.convertModify(q, n),
        }
    }

    fn valuesRows(self: *ExecCtx, rows: []const []const *prim.Expr) anyerror![]const []const *const executor.Expr {
        const out = self.arena.alloc([]const *const executor.Expr, rows.len) catch return error.OutOfMemory;
        for (rows, out) |row, *out_row| {
            const cells = self.arena.alloc(*const executor.Expr, row.len) catch return error.OutOfMemory;
            for (row, cells) |cell, *o| o.* = try self.expr(cell, .{ .scan = &.{} });
            out_row.* = cells;
        }
        return out;
    }

    /// Index qual RHS: constants/params as-is; outer Vars become
    /// scope=.outer against the recorded outer shape.
    fn indexQualExpr(self: *ExecCtx, e: *const prim.Expr, mode: VarMode, scan_shape: Shape) anyerror!*executor.Expr {
        _ = scan_shape;
        if (e.* == .var_ and self.outer_shape != null) {
            const v = e.var_;
            if (shapePos(self.outer_shape.?, v.varno, v.varattno)) |pos| {
                return self.mk(.{ .result_type = v.vartype, .typmod = v.vartypmod, .node = .{ .var_ = .{ .scope = .outer, .attno = pos } } });
            }
        }
        // General expression: convert with scan=outer shape, then
        // restamp scan Vars to outer scope.
        const converted = try self.expr(e, mode);
        if (self.outer_shape != null) restampScanToOuter(converted);
        return converted;
    }

    fn sortKeyExpr(self: *ExecCtx, q: *const prim.Query, e: *const pn.Expr, shape: Shape) anyerror!*const executor.Expr {
        const orig = self.primOf(e) orelse
            return unsupported("sort key without analyzed original", .{});
        // If the child already projects target entries (agg output),
        // the shape is empty and keys reference output positions.
        if (shape.len == 0) {
            for (q.target_list, 0..) |te, i| {
                if (te.expr == orig or (te.expr.* == .var_ and orig.* == .var_ and
                    te.expr.var_.varno == orig.var_.varno and te.expr.var_.varattno == orig.var_.varattno))
                {
                    return self.mk(.{ .result_type = prim.exprType(orig), .node = .{ .var_ = .{ .scope = .scan, .attno = @intCast(i + 1) } } });
                }
            }
            return unsupported("sort key not in aggregate output", .{});
        }
        return self.expr(orig, .{ .scan = shape });
    }

    fn visibleTargetList(self: *ExecCtx, q: *const prim.Query, mode: VarMode) anyerror![]const executor.TargetEntry {
        var out = std.ArrayList(executor.TargetEntry).empty;
        for (q.target_list) |te| {
            if (te.resjunk) continue;
            out.append(self.arena, .{
                .expr = try self.expr(te.expr, mode),
                .resname = te.resname orelse "?column?",
            }) catch return error.OutOfMemory;
        }
        return out.toOwnedSlice(self.arena);
    }

    const JoinKind = enum { nest_loop, hash_join, merge_join };

    fn convertJoin(
        self: *ExecCtx,
        q: *const prim.Query,
        kind: JoinKind,
        outer: *const pn.Plan,
        inner: *const pn.Plan,
        jointype: pn.JoinType,
        joinquals: []const *pn.Expr,
        hashquals: []const *pn.Expr,
        mergequals: []const *pn.Expr,
    ) anyerror!Converted {
        const left = try self.convertPlan(q, outer);
        // Parameterized inner index scans reference left Vars.
        const saved_outer = self.outer_shape;
        self.outer_shape = left.shape;
        const right = try self.convertPlan(q, inner);
        self.outer_shape = saved_outer;

        const jt: executor.JoinType = switch (jointype) {
            .inner => .inner,
            .left => .left,
            .right => .right,
            .full => .full,
            .semi => .semi,
            .anti => .anti,
        };
        const mode = VarMode{ .join = .{ .left = left.shape, .right = right.shape } };
        const shape = try self.concatShape(left.shape, right.shape);

        const p = switch (kind) {
            .nest_loop => try self.mkPlan(.{ .nest_loop = .{ .left = left.plan, .right = right.plan, .join_type = jt, .left_width = left.shape.len, .right_width = right.shape.len } }),
            .hash_join => blk: {
                const keys = try self.joinKeys(hashquals, left.shape, right.shape);
                break :blk try self.mkPlan(.{ .hash_join = .{ .left = left.plan, .right = right.plan, .join_type = jt, .keys = keys, .left_width = left.shape.len, .right_width = right.shape.len } });
            },
            .merge_join => blk: {
                // Planner wrapped both inputs in Sort nodes keyed on
                // the left expression; conversion of those sorts
                // already happened inside convertPlan. Executor
                // merge join needs per-side key exprs.
                const keys = try self.joinKeys(mergequals, left.shape, right.shape);
                break :blk try self.mkPlan(.{ .merge_join = .{ .left = left.plan, .right = right.plan, .join_type = jt, .keys = keys, .left_width = left.shape.len, .right_width = right.shape.len } });
            },
        };
        p.qual = try self.qual(joinquals, mode);
        return .{ .plan = p, .shape = shape };
    }

    fn joinKeys(self: *ExecCtx, quals: []const *pn.Expr, left: Shape, right: Shape) anyerror![]const executor.JoinKey {
        const out = self.arena.alloc(executor.JoinKey, quals.len) catch return error.OutOfMemory;
        for (quals, out) |qual_pn, *o| {
            const orig = self.primOf(qual_pn) orelse
                return unsupported("join qual without analyzed original", .{});
            if (orig.* != .op_expr or orig.op_expr.args.len != 2)
                return unsupported("non-equality join key", .{});
            const a = orig.op_expr.args[0];
            const b = orig.op_expr.args[1];
            // Decide sides by which shape each side's Vars belong to.
            const a_left = exprInShape(a, left);
            const b_left = exprInShape(b, left);
            if (a_left and !b_left) {
                o.* = .{
                    .outer_expr = try self.expr(a, .{ .join = .{ .left = left, .right = right } }),
                    .inner_expr = try self.expr(b, .{ .join = .{ .left = left, .right = right } }),
                };
            } else if (b_left and !a_left) {
                o.* = .{
                    .outer_expr = try self.expr(b, .{ .join = .{ .left = left, .right = right } }),
                    .inner_expr = try self.expr(a, .{ .join = .{ .left = left, .right = right } }),
                };
            } else {
                return unsupported("join key sides cannot be separated", .{});
            }
        }
        return out;
    }

    fn convertAgg(self: *ExecCtx, q: *const prim.Query, n: pn.Agg) anyerror!Converted {
        const child = try self.convertPlan(q, n.subplan);
        // Collect aggregate prims from target list + having.
        var agg_prims = std.ArrayList(*const prim.Expr).empty;
        for (q.target_list) |te| try collectAggs(self.arena, te.expr, &agg_prims);
        if (q.having_quals) |h| try collectAggs(self.arena, h, &agg_prims);

        const group_prims = self.arena.alloc(*const prim.Expr, n.group_keys.len) catch return error.OutOfMemory;
        const group_exprs = self.arena.alloc(*const executor.Expr, n.group_keys.len) catch return error.OutOfMemory;
        for (n.group_keys, group_prims, group_exprs) |k, *gp, *ge| {
            gp.* = self.primOf(k.expr) orelse
                return unsupported("group key without analyzed original", .{});
            ge.* = try self.expr(gp.*, .{ .scan = child.shape });
        }
        const specs = self.arena.alloc(executor.AggSpec, agg_prims.items.len) catch return error.OutOfMemory;
        for (agg_prims.items, specs) |ap, *spec| {
            const a = ap.aggref;
            spec.* = .{
                .kind = if (a.aggstar) .count_star else aggKind(a.aggname) orelse
                    return unsupported("aggregate {s} is not supported", .{a.aggname}),
                .arg = if (a.args.len > 0) try self.expr(a.args[0], .{ .scan = child.shape }) else null,
                .arg2 = if (a.args.len > 1) try self.expr(a.args[1], .{ .scan = child.shape }) else null,
                .distinct = a.aggdistinct,
            };
        }
        const p = switch (n.strategy) {
            .hashed => try self.mkPlan(.{ .hash_agg = .{ .child = child.plan, .group_exprs = group_exprs, .aggs = specs } }),
            .sorted => try self.mkPlan(.{ .group_agg = .{ .child = child.plan, .group_exprs = group_exprs, .aggs = specs } }),
        };
        const mode = VarMode{ .agg = .{ .group_prims = group_prims, .agg_prims = agg_prims.items } };
        if (n.having.len > 0) {
            const parts = self.arena.alloc(*const executor.Expr, n.having.len) catch return error.OutOfMemory;
            for (n.having, parts) |h, *o| {
                const orig = self.primOf(h) orelse return unsupported("HAVING without analyzed original", .{});
                o.* = try self.expr(orig, mode);
            }
            p.qual = if (parts.len == 1) parts[0] else try self.mk(.{ .result_type = types.BOOLOID, .node = .{ .bool_ = .{ .op = .and_, .args = parts } } });
        }
        // Project ALL target entries (incl. resjunk) so a Sort above
        // can reference output positions; the top-level wrapper
        // strips junk columns.
        const tl = self.arena.alloc(executor.TargetEntry, q.target_list.len) catch return error.OutOfMemory;
        for (q.target_list, tl) |te, *o| {
            o.* = .{
                .expr = try self.expr(te.expr, mode),
                .resname = te.resname orelse "?column?",
            };
        }
        p.targetlist = tl;
        return .{ .plan = p, .shape = &.{}, .output = .all_targets };
    }

    fn convertModify(self: *ExecCtx, q: *const prim.Query, n: pn.ModifyTable) anyerror!Converted {
        const rte = q.rtable[q.result_relation - 1];
        const rel = (try self.db.relationByOid(rte.relid)) orelse
            return raise(.undefined_table, "relation with OID {d} does not exist", .{rte.relid});
        const handle = try relHandle(self.db, self.arena, rel);
        var child = try self.convertPlan(q, n.subplan);

        const op: executor.ModifyOp = switch (n.operation) {
            .insert => .insert,
            .update => .update,
            .delete => .delete,
        };
        var update_exprs: []const ?*const executor.Expr = &.{};
        var epq_qual: ?*const executor.Expr = null;
        if (op != .insert) {
            // Child must yield exactly the result-relation row (with
            // tid). If the child shape is wider (joins), project the
            // result columns; tid passes through projection.
            const want = try self.rteShape(q, q.result_relation);
            if (!shapeEql(child.shape, want)) {
                const proj = self.arena.alloc(executor.TargetEntry, want.len) catch return error.OutOfMemory;
                for (want, proj) |col, *o| {
                    const pos = shapePos(child.shape, col.varno, col.attno) orelse
                        return unsupported("result relation not in plan shape", .{});
                    o.* = .{ .expr = try self.mk(.{
                        .result_type = types.TEXTOID,
                        .node = .{ .var_ = .{ .scope = .scan, .attno = pos } },
                    }) };
                }
                const proj_plan = try self.mkPlan(.{ .result = .{ .child = child.plan } });
                proj_plan.targetlist = proj;
                child = .{ .plan = proj_plan, .shape = want };
            }
            // EPQ qual: WHERE quals referencing only the result rel.
            var quals = std.ArrayList(*pn.Expr).empty;
            try self.pctx.collectQuals(q.jointree, &quals);
            var epq_parts = std.ArrayList(*const executor.Expr).empty;
            for (quals.items) |qual_pn| {
                const orig = self.primOf(qual_pn) orelse continue;
                if (exprOnlyRel(orig, q.result_relation))
                    epq_parts.append(self.arena, try self.expr(orig, .{ .result_rel = q.result_relation })) catch return error.OutOfMemory;
            }
            if (epq_parts.items.len == 1) {
                epq_qual = epq_parts.items[0];
            } else if (epq_parts.items.len > 1) {
                epq_qual = try self.mk(.{ .result_type = types.BOOLOID, .node = .{ .bool_ = .{ .op = .and_, .args = epq_parts.items } } });
            }
        }
        if (op == .update) {
            const natts = rel.rd_att.attrs.len;
            const exprs = self.arena.alloc(?*const executor.Expr, natts) catch return error.OutOfMemory;
            @memset(exprs, null);
            for (q.target_list) |te| {
                exprs[@intCast(te.resno - 1)] = try self.expr(te.expr, .{ .result_rel = q.result_relation });
            }
            update_exprs = exprs;
        }
        const p = try self.mkPlan(.{ .modify_table = .{
            .operation = op,
            .rel = handle,
            .child = child.plan,
            .update_exprs = update_exprs,
            .epq_qual = epq_qual,
        } });
        p.targetlist = try self.returningList(q);
        return .{ .plan = p, .shape = &.{}, .output = .visible };
    }
};

fn shapeEql(a: Shape, b: Shape) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| if (x.varno != y.varno or x.attno != y.attno) return false;
    return true;
}

fn exprInShape(e: *const prim.Expr, shape: Shape) bool {
    // True when every Var in e belongs to shape (and at least one does).
    var found = false;
    var ok = true;
    const Ctx = struct {
        shape: Shape,
        found: *bool,
        ok: *bool,
        fn walk(ctx: *@This(), x: *const prim.Expr) void {
            switch (x.*) {
                .var_ => |v| {
                    if (v.varlevelsup > 0) return;
                    ctx.found.* = true;
                    if (ExecCtx.shapePos(ctx.shape, v.varno, v.varattno) == null) ctx.ok.* = false;
                },
                .op_expr => |o| for (o.args) |a| ctx.walk(a),
                .bool_expr => |b| for (b.args) |a| ctx.walk(a),
                .func_expr => |f| for (f.args) |a| ctx.walk(a),
                .aggref => |a| for (a.args) |arg| ctx.walk(arg),
                .null_test => |n| ctx.walk(n.arg),
                .boolean_test => |b| ctx.walk(b.arg),
                .case_expr => |c| {
                    if (c.arg) |a| ctx.walk(a);
                    for (c.args) |w| {
                        ctx.walk(w.expr);
                        ctx.walk(w.result);
                    }
                    if (c.defresult) |d| ctx.walk(d);
                },
                .coalesce_expr => |c| for (c.args) |a| ctx.walk(a),
                .coerce_via_io => |c| ctx.walk(c.arg),
                .relabel_type => |r| ctx.walk(r.arg),
                else => {},
            }
        }
    };
    var ctx = Ctx{ .shape = shape, .found = &found, .ok = &ok };
    ctx.walk(e);
    return found and ok;
}

fn exprOnlyRel(e: *const prim.Expr, varno: u32) bool {
    // Every Var references varno (constants allowed).
    var ok = true;
    const Ctx = struct {
        varno: u32,
        ok: *bool,
        fn walk(ctx: *@This(), x: *const prim.Expr) void {
            switch (x.*) {
                .var_ => |v| if (v.varlevelsup == 0 and v.varno != ctx.varno) {
                    ctx.ok.* = false;
                },
                .op_expr => |o| for (o.args) |a| ctx.walk(a),
                .bool_expr => |b| for (b.args) |a| ctx.walk(a),
                .func_expr => |f| for (f.args) |a| ctx.walk(a),
                .aggref => |a| for (a.args) |arg| ctx.walk(arg),
                .null_test => |n| ctx.walk(n.arg),
                .boolean_test => |b| ctx.walk(b.arg),
                .case_expr => |c| {
                    if (c.arg) |a| ctx.walk(a);
                    for (c.args) |w| {
                        ctx.walk(w.expr);
                        ctx.walk(w.result);
                    }
                    if (c.defresult) |d| ctx.walk(d);
                },
                .coalesce_expr => |c| for (c.args) |a| ctx.walk(a),
                .coerce_via_io => |c| ctx.walk(c.arg),
                .relabel_type => |r| ctx.walk(r.arg),
                else => {},
            }
        }
    };
    var ctx = Ctx{ .varno = varno, .ok = &ok };
    ctx.walk(e);
    return ok;
}

fn collectAggs(arena: Allocator, e: *const prim.Expr, out: *std.ArrayList(*const prim.Expr)) anyerror!void {
    switch (e.*) {
        .aggref => {
            for (out.items) |existing| if (existing == e) return;
            out.append(arena, e) catch return error.OutOfMemory;
        },
        .op_expr => |o| for (o.args) |a| try collectAggs(arena, a, out),
        .bool_expr => |b| for (b.args) |a| try collectAggs(arena, a, out),
        .func_expr => |f| for (f.args) |a| try collectAggs(arena, a, out),
        .null_test => |n| try collectAggs(arena, n.arg, out),
        .boolean_test => |b| try collectAggs(arena, b.arg, out),
        .case_expr => |c| {
            if (c.arg) |a| try collectAggs(arena, a, out);
            for (c.args) |w| {
                try collectAggs(arena, w.expr, out);
                try collectAggs(arena, w.result, out);
            }
            if (c.defresult) |d| try collectAggs(arena, d, out);
        },
        .coalesce_expr => |c| for (c.args) |a| try collectAggs(arena, a, out),
        .coerce_via_io => |c| try collectAggs(arena, c.arg, out),
        .relabel_type => |r| try collectAggs(arena, r.arg, out),
        else => {},
    }
}

fn restampScanToOuter(e: *executor.Expr) void {
    switch (e.node) {
        .var_ => |*v| if (v.scope == .scan) {
            v.scope = .outer;
        },
        .op => |o| for (o.args) |a| restampScanToOuter(@constCast(a)),
        .bool_ => |b| for (b.args) |a| restampScanToOuter(@constCast(a)),
        .func => |f| for (f.args) |a| restampScanToOuter(@constCast(a)),
        .null_test => |n| restampScanToOuter(@constCast(n.arg)),
        .case_ => |c| {
            if (c.arg) |a| restampScanToOuter(@constCast(a));
            for (c.whens) |w| {
                restampScanToOuter(@constCast(w.cond));
                restampScanToOuter(@constCast(w.result));
            }
            if (c.else_) |a| restampScanToOuter(@constCast(a));
        },
        .coalesce => |args| for (args) |a| restampScanToOuter(@constCast(a)),
        .cast => |c| restampScanToOuter(@constCast(c.arg)),
        else => {},
    }
}

fn funcKind(name: []const u8) ?executor.Func {
    const map = .{
        .{ "abs", executor.Func.abs },
        .{ "length", executor.Func.length },
        .{ "char_length", executor.Func.length },
        .{ "character_length", executor.Func.length },
        .{ "octet_length", executor.Func.octet_length },
        .{ "lower", executor.Func.lower },
        .{ "upper", executor.Func.upper },
        .{ "btrim", executor.Func.btrim },
        .{ "trim", executor.Func.btrim },
        .{ "ltrim", executor.Func.ltrim },
        .{ "rtrim", executor.Func.rtrim },
        .{ "substr", executor.Func.substr },
        .{ "substring", executor.Func.substr },
        .{ "replace", executor.Func.replace },
        .{ "concat", executor.Func.concat },
        .{ "round", executor.Func.round },
        .{ "sqrt", executor.Func.sqrt },
        .{ "power", executor.Func.power },
        .{ "now", executor.Func.now },
        .{ "clock_timestamp", executor.Func.clock_timestamp },
        .{ "pg_typeof", executor.Func.pg_typeof },
        .{ "chr", executor.Func.chr },
        .{ "ascii", executor.Func.ascii },
        .{ "repeat", executor.Func.repeat },
        .{ "format_type", executor.Func.format_type },
        .{ "pg_get_userbyid", executor.Func.pg_get_userbyid },
        .{ "obj_description", executor.Func.obj_description },
        .{ "col_description", executor.Func.col_description },
        .{ "pg_table_is_visible", executor.Func.pg_table_is_visible },
        .{ "pg_is_other_temp_schema", executor.Func.pg_is_other_temp_schema },
        .{ "pg_my_temp_schema", executor.Func.pg_my_temp_schema },
        .{ "has_table_privilege", executor.Func.has_privilege },
        .{ "has_any_column_privilege", executor.Func.has_privilege },
        .{ "has_column_privilege", executor.Func.has_privilege },
        .{ "has_schema_privilege", executor.Func.has_privilege },
        .{ "has_database_privilege", executor.Func.has_privilege },
        .{ "pg_get_expr", executor.Func.pg_get_expr },
        .{ "pg_get_indexdef", executor.Func.pg_get_indexdef },
        .{ "pg_get_constraintdef", executor.Func.pg_get_constraintdef },
        .{ "pg_encoding_to_char", executor.Func.pg_encoding_to_char },
        .{ "set_config", executor.Func.set_config },
        .{ "current_setting", executor.Func.current_setting },
        .{ "array_to_string", executor.Func.array_to_string },
        .{ "pg_is_in_recovery", executor.Func.pg_is_in_recovery },
        .{ "pg_partition_ancestors", executor.Func.pg_partition_ancestors },
        .{ "pg_partition_root", executor.Func.pg_partition_root },
        .{ "pg_relation_is_publishable", executor.Func.pg_relation_is_publishable },
        .{ "pg_get_statisticsobjdef_columns", executor.Func.pg_get_statisticsobjdef_columns },
        .{ "array_upper", executor.Func.array_upper },
        .{ "any_eq", executor.Func.any_eq },
        .{ "any_ne", executor.Func.any_ne },
        .{ "__subscript", executor.Func.subscript },
        .{ "array", executor.Func.array_of },
    };
    inline for (map) |entry| {
        if (std.mem.eql(u8, name, entry[0])) return entry[1];
    }
    return null;
}

fn aggKind(name: []const u8) ?executor.AggKind {
    if (std.mem.eql(u8, name, "count")) return .count;
    if (std.mem.eql(u8, name, "sum")) return .sum;
    if (std.mem.eql(u8, name, "avg")) return .avg;
    if (std.mem.eql(u8, name, "min")) return .min;
    if (std.mem.eql(u8, name, "max")) return .max;
    if (std.mem.eql(u8, name, "bool_and")) return .bool_and;
    if (std.mem.eql(u8, name, "bool_or")) return .bool_or;
    if (std.mem.eql(u8, name, "string_agg")) return .string_agg;
    return null;
}

fn isTypeName(name: []const u8) bool {
    const names = [_][]const u8{
        "bool", "char", "name", "int8", "int2", "int4", "text", "oid",
        "float4", "float8", "bpchar", "varchar", "timestamp", "timestamptz",
        "regclass", "regproc", "regtype",
    };
    for (names) |n| if (std.mem.eql(u8, name, n)) return true;
    return false;
}

// ---------------------------------------------------------------------------
// Session: dispatch.QueryExecutor implementation
// ---------------------------------------------------------------------------

pub const Field = struct {
    name: []const u8,
    type_oid: Oid,
    typmod: i32 = -1,
    table_oid: Oid = 0,
    attnum: i16 = 0,
};

const Prepared = struct {
    arena: std.heap.ArenaAllocator,
    stmt: analyze.AnalyzedStmt,
    param_types: []const Oid,
    fields: []const Field,
    tag: []const u8,
    /// Raw node for utility statements that need it (SET/SHOW/...).
    fn deinit(self: *Prepared) void {
        self.arena.deinit();
    }
};

const Portal = struct {
    arena: std.heap.ArenaAllocator,
    statement_name: []u8,
    params: []const Datum,
    result_formats: []const i16,
    /// Materialized rendered rows after first Execute.
    rows: ?[]const []const ?[]const u8 = null,
    tag: []const u8 = "",
    pos: usize = 0,
    started_copy: bool = false,
    fn deinit(self: *Portal) void {
        self.arena.deinit();
    }
};

const CopyState = struct {
    arena: std.heap.ArenaAllocator,
    rel: executor.RelHandle,
    columns: []const u16,
    opts: executor.CopyOptions,
    pending: std.ArrayList(u8) = .empty,
    lines: std.ArrayList([]u8) = .empty,
    /// Remaining simple-query statements to run after COPY ends.
    remaining: []const *parsenodes.Node = &.{},
    remaining_arena: ?std.heap.ArenaAllocator = null,
    failed: bool = false,
};

threadlocal var notice_out: ?*protocol.Buffer = null;
fn noticeHook(edata: *const elog.ErrorData) void {
    if (notice_out) |out| protocol.noticeResponse(out, edata) catch {};
}

pub const Session = struct {
    alloc: Allocator,
    db: *ca.Database,
    guc_session: *guc.Session,
    user_name: []const u8 = "postgres",
    statements: std.StringHashMapUnmanaged(*Prepared) = .empty,
    portals: std.StringHashMapUnmanaged(*Portal) = .empty,
    copy_state: ?*CopyState = null,

    pub fn init(alloc: Allocator, db: *ca.Database, guc_session: *guc.Session) Session {
        return .{ .alloc = alloc, .db = db, .guc_session = guc_session };
    }

    pub fn deinit(self: *Session) void {
        var sit = self.statements.iterator();
        while (sit.next()) |e| {
            self.alloc.free(e.key_ptr.*);
            e.value_ptr.*.deinit();
            self.alloc.destroy(e.value_ptr.*);
        }
        self.statements.deinit(self.alloc);
        var pit = self.portals.iterator();
        while (pit.next()) |e| {
            self.alloc.free(e.key_ptr.*);
            self.alloc.free(e.value_ptr.*.statement_name);
            e.value_ptr.*.deinit();
            self.alloc.destroy(e.value_ptr.*);
        }
        self.portals.deinit(self.alloc);
        if (self.copy_state) |cs| self.freeCopyState(cs);
    }

    pub fn queryExecutor(self: *Session) dispatch.QueryExecutor {
        return .{
            .ctx = self,
            .simpleQuery = simpleQuery,
            .parse = parseMsg,
            .bind = bindMsg,
            .describeStatement = describeStatement,
            .describePortal = describePortal,
            .execute = executeMsg,
            .closeStatement = closeStatement,
            .closePortal = closePortal,
            .txStatus = txStatus,
            .copyData = copyData,
            .copyDone = copyDone,
            .copyFail = copyFail,
            .terminate = terminate,
        };
    }

    fn backend(self: *Session) *xact.Backend {
        return &self.db.backend;
    }

    fn txStatus(ctx: *anyopaque) protocol.TxStatus {
        const self: *Session = @ptrCast(@alignCast(ctx));
        return switch (self.backend().statusByte()) {
            'T' => .in_transaction,
            'E' => .failed_transaction,
            else => .idle,
        };
    }

    fn terminate(ctx: *anyopaque) void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        if (self.backend().state != .idle) self.backend().rollback() catch {};
    }

    // -- analysis -----------------------------------------------------

    fn analyzeOne(self: *Session, arena: Allocator, node: *parsenodes.Node, declared: ?[]const Oid) anyerror!analyze.AnalyzeResult {
        var pctx = ProviderCtx{ .db = self.db, .arena = arena };
        return analyze.analyze(arena, pctx.provider(), node, declared);
    }

    fn fieldsFor(_: *Session, arena: Allocator, stmt: analyze.AnalyzedStmt) anyerror![]const Field {
        switch (stmt) {
            .query => |q| {
                const list_ = if (q.command_type == .select) q.target_list else q.returning_list;
                var out = std.ArrayList(Field).empty;
                for (list_) |te| {
                    if (te.resjunk) continue;
                    var table_oid: Oid = 0;
                    var attnum: i16 = 0;
                    if (te.expr.* == .var_ and te.expr.var_.varlevelsup == 0) {
                        const v = te.expr.var_;
                        if (v.varno >= 1 and v.varno <= q.rtable.len) {
                            const rte = q.rtable[v.varno - 1];
                            if (rte.kind == .relation) {
                                table_oid = rte.relid;
                                attnum = v.varattno;
                            }
                        }
                    }
                    out.append(arena, .{
                        .name = te.resname orelse "?column?",
                        .type_oid = prim.exprType(te.expr),
                        .typmod = prim.exprTypmod(te.expr),
                        .table_oid = table_oid,
                        .attnum = attnum,
                    }) catch return error.OutOfMemory;
                }
                return out.toOwnedSlice(arena) catch return error.OutOfMemory;
            },
            .explain => {
                const out = arena.alloc(Field, 1) catch return error.OutOfMemory;
                out[0] = .{ .name = "QUERY PLAN", .type_oid = types.TEXTOID };
                return out;
            },
            .utility => |node| {
                if (node.* == .variable_show_stmt) {
                    if (std.ascii.eqlIgnoreCase(node.variable_show_stmt.name, "all")) {
                        const out = arena.alloc(Field, 3) catch return error.OutOfMemory;
                        out[0] = .{ .name = "name", .type_oid = types.TEXTOID };
                        out[1] = .{ .name = "setting", .type_oid = types.TEXTOID };
                        out[2] = .{ .name = "description", .type_oid = types.TEXTOID };
                        return out;
                    }
                    const def = guc.findDefinition(node.variable_show_stmt.name);
                    const out = arena.alloc(Field, 1) catch return error.OutOfMemory;
                    out[0] = .{ .name = if (def) |d| d.name else node.variable_show_stmt.name, .type_oid = types.TEXTOID };
                    return out;
                }
                return &.{};
            },
            else => return &.{},
        }
    }

    fn tagFor(stmt: analyze.AnalyzedStmt) []const u8 {
        return switch (stmt) {
            .query => |q| switch (q.command_type) {
                .select => "SELECT",
                .insert => "INSERT",
                .update => "UPDATE",
                .delete => "DELETE",
                .utility => "OK",
            },
            .create_table => "CREATE TABLE",
            .create_index => "CREATE INDEX",
            .alter_table => "ALTER TABLE",
            .drop_stmt => |d| switch (d.remove_type) {
                .table => "DROP TABLE",
                .index => "DROP INDEX",
                .database => "DROP DATABASE",
            },
            .copy_stmt => "COPY",
            .explain => "EXPLAIN",
            .utility => |node| switch (node.*) {
                .transaction_stmt => |t| switch (t.kind) {
                    .begin => "BEGIN",
                    .commit => "COMMIT",
                    .rollback => "ROLLBACK",
                },
                .createdb_stmt => "CREATE DATABASE",
                .vacuum_stmt => |v| if (v.vacuum) "VACUUM" else "ANALYZE",
                .truncate_stmt => "TRUNCATE TABLE",
                .variable_set_stmt => |s| switch (s.kind) {
                    .reset, .reset_all => "RESET",
                    else => "SET",
                },
                .variable_show_stmt => "SHOW",
                else => "OK",
            },
        };
    }

    // -- execution core -------------------------------------------------

    const RunResult = struct {
        rows: []const []const ?[]const u8 = &.{},
        tag: []const u8,
        copy_in: bool = false,
    };

    /// Execute one analyzed statement inside the xact statement
    /// protocol. Rows are rendered (text or per result_formats).
    /// COPY FROM STDIN returns copy_in=true with copy_state armed;
    /// the statement protocol completes in copyDone/copyFail.
    fn runAnalyzed(
        self: *Session,
        arena: Allocator,
        stmt: analyze.AnalyzedStmt,
        params: []const Datum,
        result_formats: []const i16,
        out: *protocol.Buffer,
    ) anyerror!RunResult {
        // Transaction control bypasses statementBegin (COMMIT and
        // ROLLBACK are legal in aborted state).
        if (stmt == .utility and stmt.utility.* == .transaction_stmt) {
            const t = stmt.utility.transaction_stmt;
            notice_out = out;
            defer notice_out = null;
            elog.notice_handler = noticeHook;
            defer elog.notice_handler = null;
            switch (t.kind) {
                .begin => {
                    _ = try self.backend().begin(t.isolation_level);
                    return .{ .tag = "BEGIN" };
                },
                .commit => {
                    const r = try self.backend().commit();
                    return .{ .tag = if (r == .rolled_back) "ROLLBACK" else "COMMIT" };
                },
                .rollback => {
                    try self.backend().rollback();
                    return .{ .tag = "ROLLBACK" };
                },
            }
        }

        try self.backend().statementBegin();
        self.db.acceptInvalidations() catch {};
        notice_out = out;
        elog.notice_handler = noticeHook;
        const result = self.runInner(arena, stmt, params, result_formats, out);
        elog.notice_handler = null;
        notice_out = null;
        if (result) |r| {
            if (r.copy_in) return r; // statement completes at COPY end
            try self.backend().statementEnd();
            return r;
        } else |err| {
            self.backend().statementError() catch {};
            return err;
        }
    }

    fn makeEnv(self: *Session, arena: Allocator, params: []const Datum) anyerror!executor.Env {
        // Writes need an XID; read-only statements do not consume one
        // unless they lock rows (executor waits via lock_wait).
        const snap = try self.backend().getSnapshot();
        return .{
            .alloc = arena,
            .heap = &self.db.cluster.heap,
            .snapshot = snap,
            .txn = self.backend().txnCtx(),
            .params = params,
            .lock_wait = .{ .ctx = self, .wait_fn = waitXid },
            .xact_timestamp = xact.nowTimestampTz(),
            .user_name = self.user_name,
            .db_name = self.db.db_name,
            .backend_pid = std.os.linux.getpid(),
            .reg_resolver = .{
                .ctx = self.db,
                .resolve_fn = regResolve,
                .name_fn = regName,
                .indexdef_fn = indexDef,
                .constraintdef_fn = constraintDef,
            },
        };
    }

    fn waitXid(ctx: *anyopaque, xid: u32) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        return self.backend().waitForXact(xid) catch |err| mapAny(err);
    }

    fn ensureWriteXid(self: *Session) anyerror!void {
        _ = try self.backend().ensureXid();
    }

    fn runInner(
        self: *Session,
        arena: Allocator,
        stmt: analyze.AnalyzedStmt,
        params: []const Datum,
        result_formats: []const i16,
        out: *protocol.Buffer,
    ) anyerror!RunResult {
        switch (stmt) {
            .query => |q| return self.runQuery(arena, q, params, result_formats),
            .create_table => |ct| {
                try self.ensureWriteXid();
                try self.execCreateTable(arena, ct);
                return .{ .tag = "CREATE TABLE" };
            },
            .create_index => |ci| {
                try self.ensureWriteXid();
                try self.execCreateIndex(arena, ci);
                return .{ .tag = "CREATE INDEX" };
            },
            .alter_table => |at| {
                try self.ensureWriteXid();
                try self.execAlterTable(arena, at);
                return .{ .tag = "ALTER TABLE" };
            },
            .drop_stmt => |d| {
                try self.ensureWriteXid();
                for (d.objects) |obj| {
                    switch (d.remove_type) {
                        .table => try ddl.dropTable(self.db, obj.schema, obj.name, d.if_exists),
                        .index => try ddl.dropIndex(self.db, obj.schema, obj.name, d.if_exists),
                        .database => return unsupported("DROP DATABASE is not supported", .{}),
                    }
                }
                return .{ .tag = tagFor(stmt) };
            },
            .copy_stmt => |cs| return self.runCopy(arena, cs, params, out),
            .explain => |ex| return self.runExplain(arena, ex),
            .utility => |node| return self.runUtility(arena, node, out),
        }
    }

    fn runQuery(
        self: *Session,
        arena: Allocator,
        q: *const prim.Query,
        params: []const Datum,
        result_formats: []const i16,
    ) anyerror!RunResult {
        if (q.command_type != .select) try self.ensureWriteXid();
        var pctx = PlanCtx.init(arena, self.db);
        var ectx = ExecCtx{ .arena = arena, .db = self.db, .pctx = &pctx, .db_user_name = self.user_name, .db_name = self.db.db_name };
        const conv = try ectx.convertQuery(q);
        var env = try self.makeEnv(arena, params);
        const fields = try self.fieldsFor(arena, .{ .query = @constCast(q) });
        var rows = std.ArrayList([]const ?[]const u8).empty;
        const Receiver = struct {
            arena: Allocator,
            db: *ca.Database,
            fields: []const Field,
            formats: []const i16,
            rows: *std.ArrayList([]const ?[]const u8),
            fn receive(ctx: *anyopaque, slot: *const executor.Slot) PgError!void {
                const r: *@This() = @ptrCast(@alignCast(ctx));
                const rendered = r.arena.alloc(?[]const u8, r.fields.len) catch return error.OutOfMemory;
                for (r.fields, rendered, 0..) |f, *o, i| {
                    const v = if (i < slot.values.len) slot.values[i] else Datum.null_datum;
                    o.* = renderValue(r.db, r.arena, v, f.type_oid, formatFor(r.formats, i)) catch |err| return mapAny(err);
                }
                r.rows.append(r.arena, rendered) catch return error.OutOfMemory;
            }
        };
        var receiver = Receiver{ .arena = arena, .db = self.db, .fields = fields, .formats = result_formats, .rows = &rows };
        const sent = try executor.execute(&env, conv.plan, .{ .ctx = &receiver, .receive_fn = Receiver.receive });
        const tag = switch (q.command_type) {
            .select => try std.fmt.allocPrint(arena, "SELECT {d}", .{sent}),
            .insert => try std.fmt.allocPrint(arena, "INSERT 0 {d}", .{env.rows_affected}),
            .update => try std.fmt.allocPrint(arena, "UPDATE {d}", .{env.rows_affected}),
            .delete => try std.fmt.allocPrint(arena, "DELETE {d}", .{env.rows_affected}),
            .utility => "OK",
        };
        return .{ .rows = rows.items, .tag = tag };
    }

    fn execCreateTable(self: *Session, arena: Allocator, ct: *const analyze.CreateTableStmt) anyerror!void {
        const cols = arena.alloc(ddl.ColumnSpec, ct.columns.len) catch return error.OutOfMemory;
        for (ct.columns, cols) |c, *o| {
            if (c.default_expr != null or c.check_expr != null)
                return unsupported("DEFAULT/CHECK constraints are not supported", .{});
            o.* = .{
                .name = c.name,
                .type_oid = c.type_oid,
                .typmod = c.typmod,
                .not_null = c.not_null,
                .primary_key = c.primary_key,
                .unique = c.unique,
            };
        }
        var table_pk: []const []const u8 = &.{};
        var table_uniques = std.ArrayList([]const []const u8).empty;
        for (ct.constraints) |con| {
            switch (con.contype) {
                .primary_key => table_pk = con.keys,
                .unique => table_uniques.append(arena, con.keys) catch return error.OutOfMemory,
                .check => return unsupported("CHECK constraints are not supported", .{}),
                else => {},
            }
        }
        if (ct.temp or ct.unlogged)
            return unsupported("temporary/unlogged tables are not supported", .{});
        _ = try ddl.createTable(self.db, ct.schema, ct.relname, cols, table_pk, table_uniques.items, .{ .if_not_exists = ct.if_not_exists });
    }

    fn execCreateIndex(self: *Session, arena: Allocator, ci: *const analyze.CreateIndexStmt) anyerror!void {
        if (ci.where_clause != null)
            return unsupported("partial indexes are not supported", .{});
        const rel = (try self.db.relationByOid(ci.relid)) orelse
            return raise(.undefined_table, "relation \"{s}\" does not exist", .{ci.relname});
        const cols = arena.alloc(ddl.IndexColumn, ci.attnos.len) catch return error.OutOfMemory;
        for (ci.attnos, ci.exprs, cols) |attno, expr_opt, *o| {
            if (expr_opt != null or attno == 0)
                return unsupported("expression indexes are not supported", .{});
            var name: []const u8 = "";
            for (rel.rd_att.attrs) |attr| {
                if (attr.attnum == attno) name = attr.attname;
            }
            o.* = .{ .name = name };
        }
        _ = try ddl.createIndex(self.db, .{
            .name = ci.idxname,
            .table_oid = ci.relid,
            .columns = cols,
            .unique = ci.unique,
            .if_not_exists = ci.if_not_exists,
        });
    }

    fn execAlterTable(self: *Session, arena: Allocator, at: *const analyze.AlterTableStmt) anyerror!void {
        for (at.cmds) |cmd| {
            switch (cmd.subtype) {
                .add_primary_key => {
                    const con = cmd.constraint orelse return raise(.syntax_error, "ADD PRIMARY KEY without columns", .{});
                    _ = try ddl.alterTableAddPrimaryKey(self.db, null, at.relname, con.keys, con.conname);
                },
                .add_unique => {
                    const con = cmd.constraint orelse return raise(.syntax_error, "ADD UNIQUE without columns", .{});
                    const cols = arena.alloc(ddl.IndexColumn, con.keys.len) catch return error.OutOfMemory;
                    for (con.keys, cols) |k, *o| o.* = .{ .name = k };
                    _ = try ddl.createIndex(self.db, .{
                        .table_oid = at.relid,
                        .columns = cols,
                        .unique = true,
                        .constraint_name = con.conname,
                    });
                },
                .add_column, .drop_column => return unsupported("ADD/DROP COLUMN is not supported", .{}),
            }
        }
    }

    fn runUtility(self: *Session, arena: Allocator, node: *parsenodes.Node, out: *protocol.Buffer) anyerror!RunResult {
        switch (node.*) {
            .createdb_stmt => {
                _ = try ddl.createdbStmt(self.db, node.createdb_stmt);
                return .{ .tag = "CREATE DATABASE" };
            },
            .truncate_stmt => {
                try self.ensureWriteXid();
                try ddl.truncateStmt(self.db, node.truncate_stmt);
                return .{ .tag = "TRUNCATE TABLE" };
            },
            .vacuum_stmt => |v| {
                try ddl.vacuumStmt(self.db, node.vacuum_stmt);
                return .{ .tag = if (v.vacuum) "VACUUM" else "ANALYZE" };
            },
            .variable_set_stmt => |s| {
                try self.applySet(arena, s.*, out);
                return .{ .tag = switch (s.kind) {
                    .reset, .reset_all => "RESET",
                    else => "SET",
                } };
            },
            .variable_show_stmt => |s| return self.runShow(arena, s.name),
            else => return unsupported("statement is not supported", .{}),
        }
    }

    fn applySet(self: *Session, arena: Allocator, s: parsenodes.VariableSetStmt, out: *protocol.Buffer) anyerror!void {
        switch (s.kind) {
            .reset_all => {
                self.guc_session.resetAll();
                return;
            },
            .reset => {
                self.guc_session.reset(s.name) catch |err| return gucError(err, s.name);
            },
            .set, .set_local => {
                if (s.args.len == 0) {
                    // SET name TO DEFAULT
                    self.guc_session.reset(s.name) catch |err| return gucError(err, s.name);
                } else {
                    var value = std.ArrayList(u8).empty;
                    for (s.args, 0..) |arg, i| {
                        if (i > 0) value.append(arena, ',') catch return error.OutOfMemory;
                        const text = constText(arg) orelse
                            return raise(.syntax_error, "invalid SET value", .{});
                        value.appendSlice(arena, text) catch return error.OutOfMemory;
                    }
                    self.guc_session.set(s.name, value.items) catch |err| return gucError(err, s.name);
                }
            },
        }
        // synchronous_commit drives the xact backend.
        if (std.ascii.eqlIgnoreCase(s.name, "synchronous_commit")) {
            const shown = self.guc_session.show("synchronous_commit") catch "on";
            self.backend().sync_commit = !std.ascii.eqlIgnoreCase(shown, "off");
        }
        try self.reportIfNeeded(s.name, out);
    }

    fn reportIfNeeded(self: *Session, name: []const u8, out: *protocol.Buffer) anyerror!void {
        const def = guc.findDefinition(name) orelse return;
        if (!def.report) return;
        const value = self.guc_session.show(def.name) catch return;
        defer self.alloc.free(value);
        const wire_name = if (std.mem.eql(u8, def.name, "datestyle"))
            "DateStyle"
        else if (std.mem.eql(u8, def.name, "timezone"))
            "TimeZone"
        else
            def.name;
        try protocol.parameterStatus(out, wire_name, value);
    }

    fn runShow(self: *Session, arena: Allocator, name: []const u8) anyerror!RunResult {
        var rows = std.ArrayList([]const ?[]const u8).empty;
        if (std.ascii.eqlIgnoreCase(name, "all")) {
            for (&guc.definitions) |*def| {
                const value = self.guc_session.show(def.name) catch continue;
                defer self.alloc.free(value);
                const row = arena.alloc(?[]const u8, 3) catch return error.OutOfMemory;
                row[0] = def.name;
                row[1] = arena.dupe(u8, value) catch return error.OutOfMemory;
                row[2] = def.short_desc;
                rows.append(arena, row) catch return error.OutOfMemory;
            }
            return .{ .rows = rows.items, .tag = "SHOW" };
        }
        const def = guc.findDefinition(name) orelse
            return raise(elog.makeSqlstate("42704"), "unrecognized configuration parameter \"{s}\"", .{name});
        const value = self.guc_session.show(def.name) catch |err| return gucError(err, name);
        defer self.alloc.free(value);
        const row = arena.alloc(?[]const u8, 1) catch return error.OutOfMemory;
        row[0] = arena.dupe(u8, value) catch return error.OutOfMemory;
        rows.append(arena, row) catch return error.OutOfMemory;
        return .{ .rows = rows.items, .tag = "SHOW" };
    }

    fn runExplain(self: *Session, arena: Allocator, ex: *const analyze.ExplainStmt) anyerror!RunResult {
        if (ex.inner != .query)
            return unsupported("EXPLAIN of non-query statements is not supported", .{});
        const q = ex.inner.query;
        var pctx = PlanCtx.init(arena, self.db);
        const pq = try pctx.plannerQuery(q);
        const plan = planner.planQuery(arena, &pq, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return unsupported("query shape is not supported by the planner", .{}),
        };
        const text = try planner.explainPlan(arena, &pq, plan);
        var rows = std.ArrayList([]const ?[]const u8).empty;
        var it = std.mem.splitScalar(u8, std.mem.trimEnd(u8, text, "\n"), '\n');
        while (it.next()) |line| {
            const row = arena.alloc(?[]const u8, 1) catch return error.OutOfMemory;
            row[0] = line;
            rows.append(arena, row) catch return error.OutOfMemory;
        }
        return .{ .rows = rows.items, .tag = "EXPLAIN" };
    }

    // -- COPY -----------------------------------------------------------

    fn copyOptions(arena: Allocator, options: []const *parsenodes.Node) anyerror!executor.CopyOptions {
        var opts = executor.CopyOptions{};
        for (options) |node| {
            const def = node.def_elem;
            const arg_text: ?[]const u8 = if (def.arg) |a| constText(a) else null;
            if (std.ascii.eqlIgnoreCase(def.defname, "format")) {
                if (arg_text) |t| {
                    if (std.ascii.eqlIgnoreCase(t, "csv")) opts.format = .csv else if (std.ascii.eqlIgnoreCase(t, "text")) opts.format = .text else if (std.ascii.eqlIgnoreCase(t, "binary")) return unsupported("COPY binary format is not supported", .{});
                }
            } else if (std.ascii.eqlIgnoreCase(def.defname, "delimiter")) {
                if (arg_text) |t| if (t.len > 0) {
                    opts.delimiter = t[0];
                };
            } else if (std.ascii.eqlIgnoreCase(def.defname, "null")) {
                opts.null_marker = arg_text;
            } else if (std.ascii.eqlIgnoreCase(def.defname, "header")) {
                opts.header = true;
                if (arg_text) |t| opts.header = parseBoolText(t);
            } else if (std.ascii.eqlIgnoreCase(def.defname, "quote")) {
                if (arg_text) |t| if (t.len > 0) {
                    opts.quote = t[0];
                };
            } else if (std.ascii.eqlIgnoreCase(def.defname, "freeze")) {
                // Accepted; semantics: rows are inserted normally
                // (design/05 §8 — FREEZE is an optimization hint here).
            } else if (std.ascii.eqlIgnoreCase(def.defname, "encoding")) {
                // UTF8 only; accepted and ignored.
            } else {
                _ = arena;
                return unsupported("COPY option \"{s}\" is not supported", .{def.defname});
            }
        }
        return opts;
    }

    fn runCopy(
        self: *Session,
        arena: Allocator,
        cs: *const analyze.CopyStmt,
        params: []const Datum,
        out: *protocol.Buffer,
    ) anyerror!RunResult {
        _ = params;
        if (cs.filename != null)
            return unsupported("COPY with a server-side file is not supported", .{});
        const rel = (try self.db.relationByOid(cs.relid)) orelse
            return raise(.undefined_table, "relation \"{s}\" does not exist", .{cs.relname});
        const handle = try relHandle(self.db, arena, rel);
        const opts = try copyOptions(arena, cs.options);
        const columns = arena.alloc(u16, cs.attnos.len) catch return error.OutOfMemory;
        for (cs.attnos, columns) |a, *o| o.* = @intCast(a);

        if (cs.is_from) {
            try self.ensureWriteXid();
            const state = self.alloc.create(CopyState) catch return error.OutOfMemory;
            state.* = .{
                .arena = std.heap.ArenaAllocator.init(self.alloc),
                .rel = handle,
                .columns = columns,
                .opts = opts,
            };
            // RelHandle slices live in the statement arena; move the
            // index list into the copy arena so it outlives it.
            state.rel.indexes = state.arena.allocator().dupe(executor.IndexHandle, handle.indexes) catch return error.OutOfMemory;
            state.columns = state.arena.allocator().dupe(u16, columns) catch return error.OutOfMemory;
            self.copy_state = state;
            const formats = arena.alloc(i16, columns.len) catch return error.OutOfMemory;
            @memset(formats, 0);
            try protocol.copyInResponse(out, 0, formats);
            return .{ .tag = "COPY", .copy_in = true };
        }

        // COPY TO STDOUT: stream through the output buffer.
        var env = try self.makeEnv(arena, &.{});
        const col_types = arena.alloc(Oid, columns.len) catch return error.OutOfMemory;
        for (columns, col_types) |attno, *o| {
            o.* = types.TEXTOID;
            for (rel.rd_att.attrs) |attr| {
                if (attr.attnum == attno) o.* = attr.atttypid;
            }
        }
        // Plan: seq scan projecting the COPY columns in order.
        const proj = arena.alloc(executor.TargetEntry, columns.len) catch return error.OutOfMemory;
        for (columns, proj, col_types) |attno, *o, t| {
            const e = arena.create(executor.Expr) catch return error.OutOfMemory;
            e.* = .{ .result_type = t, .node = .{ .var_ = .{ .scope = .scan, .attno = attno } } };
            o.* = .{ .expr = e };
        }
        const plan = arena.create(executor.Plan) catch return error.OutOfMemory;
        plan.* = .{ .node = .{ .seq_scan = .{ .rel = handle } }, .targetlist = proj };
        const formats = arena.alloc(i16, columns.len) catch return error.OutOfMemory;
        @memset(formats, 0);
        try protocol.copyOutResponse(out, 0, formats);
        const Sink = struct {
            out: *protocol.Buffer,
            fn write(ctx: *anyopaque, bytes: []const u8) PgError!void {
                const s: *@This() = @ptrCast(@alignCast(ctx));
                try protocol.copyData(s.out, bytes);
            }
        };
        var sink = Sink{ .out = out };
        const n = try executor.copyOut(&env, plan, col_types, opts, .{ .ctx = &sink, .write_fn = Sink.write });
        try protocol.copyDone(out);
        return .{ .tag = try std.fmt.allocPrint(arena, "COPY {d}", .{n}) };
    }

    fn freeCopyState(self: *Session, cs: *CopyState) void {
        cs.pending.deinit(self.alloc);
        for (cs.lines.items) |line| self.alloc.free(line);
        cs.lines.deinit(self.alloc);
        if (cs.remaining_arena) |*a| a.deinit();
        cs.arena.deinit();
        self.alloc.destroy(cs);
    }

    fn copyData(ctx: *anyopaque, data: []const u8) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        const cs = self.copy_state orelse return raise(.internal_error, "CopyData outside COPY", .{});
        cs.pending.appendSlice(self.alloc, data) catch return error.OutOfMemory;
        // Split complete lines; keep the tail buffered. The COPY
        // end marker "\." is handled by copyDone draining.
        while (std.mem.indexOfScalar(u8, cs.pending.items, '\n')) |nl| {
            const line = self.alloc.dupe(u8, cs.pending.items[0..nl]) catch return error.OutOfMemory;
            cs.lines.append(self.alloc, line) catch return error.OutOfMemory;
            const rest = cs.pending.items[nl + 1 ..];
            std.mem.copyForwards(u8, cs.pending.items[0..rest.len], rest);
            cs.pending.shrinkRetainingCapacity(rest.len);
        }
    }

    fn finishCopyIn(self: *Session, out: *protocol.Buffer, fail_message: ?[]const u8) anyerror!void {
        const cs = self.copy_state orelse return;
        self.copy_state = null;
        defer self.freeCopyState(cs);
        const arena = cs.arena.allocator();
        notice_out = out;
        elog.notice_handler = noticeHook;
        defer {
            elog.notice_handler = null;
            notice_out = null;
        }
        const result: anyerror!u64 = blk: {
            if (fail_message) |msg| {
                break :blk raise(elog.makeSqlstate("57014"), "COPY from stdin failed: {s}", .{msg});
            }
            // Trailing partial line (no newline) counts as a row
            // unless it is the end marker.
            if (cs.pending.items.len > 0 and !std.mem.eql(u8, cs.pending.items, "\\.")) {
                const line = self.alloc.dupe(u8, cs.pending.items) catch return error.OutOfMemory;
                cs.lines.append(self.alloc, line) catch return error.OutOfMemory;
            }
            var lines = std.ArrayList([]const u8).empty;
            for (cs.lines.items) |line| {
                if (std.mem.eql(u8, line, "\\.")) break;
                lines.append(arena, line) catch return error.OutOfMemory;
            }
            const Source = struct {
                lines: []const []const u8,
                idx: usize = 0,
                fn next(ctx: *anyopaque) PgError!?[]const u8 {
                    const s: *@This() = @ptrCast(@alignCast(ctx));
                    if (s.idx >= s.lines.len) return null;
                    defer s.idx += 1;
                    return s.lines[s.idx];
                }
            };
            var source = Source{ .lines = lines.items };
            var env = try self.makeEnv(arena, &.{});
            break :blk executor.copyIn(&env, cs.rel, cs.columns, cs.opts, .{ .ctx = &source, .next_fn = Source.next });
        };
        if (result) |n| {
            try self.backend().statementEnd();
            var tag_buf: [32]u8 = undefined;
            const tag = std.fmt.bufPrint(&tag_buf, "COPY {d}", .{n}) catch "COPY";
            try protocol.commandComplete(out, tag);
        } else |err| {
            self.backend().statementError() catch {};
            return err;
        }
        // Remaining simple-query statements after the COPY.
        if (cs.remaining.len > 0) {
            var rem_arena = cs.remaining_arena.?;
            cs.remaining_arena = null;
            defer rem_arena.deinit();
            for (cs.remaining) |node| {
                _ = try self.runSimpleOne(rem_arena.allocator(), node, out);
            }
        }
    }

    fn copyDone(ctx: *anyopaque, out: *protocol.Buffer) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        return self.finishCopyIn(out, null) catch |err| mapAny(err);
    }
    fn copyFail(ctx: *anyopaque, message: []const u8, out: *protocol.Buffer) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        return self.finishCopyIn(out, message) catch |err| mapAny(err);
    }

    // -- simple query -----------------------------------------------------

    fn runSimpleOne(self: *Session, arena: Allocator, node: *parsenodes.Node, out: *protocol.Buffer) anyerror!dispatch.ExecOutcome {
        const analyzed = try self.analyzeOne(arena, node, null);
        const fields = try self.fieldsFor(arena, analyzed.stmt);
        const is_copy_from = analyzed.stmt == .copy_stmt and analyzed.stmt.copy_stmt.is_from;
        if (fields.len > 0 and !is_copy_from) {
            try writeRowDescription(arena, out, fields, &.{});
        }
        const result = try self.runAnalyzed(arena, analyzed.stmt, &.{}, &.{}, out);
        if (result.copy_in) return .copy_in;
        for (result.rows) |row| try protocol.dataRow(out, row);
        try protocol.commandComplete(out, result.tag);
        return .complete;
    }

    fn simpleQuery(ctx: *anyopaque, sql: []const u8, out: *protocol.Buffer) PgError!dispatch.ExecOutcome {
        const self: *Session = @ptrCast(@alignCast(ctx));
        var arena_state = std.heap.ArenaAllocator.init(self.alloc);
        const arena = arena_state.allocator();
        const sql_z = arena.dupeSentinel(u8, sql, 0) catch return error.OutOfMemory;
        var err_info: parser.SyntaxErrorInfo = undefined;
        const parsed = parser.parseStmts(arena, sql_z, &err_info) catch {
            arena_state.deinit();
            return syntaxError(err_info);
        };
        if (parsed.stmts.len == 0) {
            arena_state.deinit();
            try protocol.emptyQueryResponse(out);
            return .complete;
        }
        for (parsed.stmts, 0..) |node, i| {
            const outcome = self.runSimpleOne(arena, node, out) catch |err| {
                arena_state.deinit();
                return mapAny(err);
            };
            if (outcome == .copy_in) {
                // Keep the arena + remaining statements for copyDone.
                if (self.copy_state) |cs| {
                    cs.remaining = parsed.stmts[i + 1 ..];
                    cs.remaining_arena = arena_state;
                } else {
                    arena_state.deinit();
                }
                return .copy_in;
            }
        }
        arena_state.deinit();
        return .complete;
    }

    // -- extended protocol ------------------------------------------------

    fn parseMsg(ctx: *anyopaque, msg: protocol.ParseMsg) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        var arena_state = std.heap.ArenaAllocator.init(self.alloc);
        errdefer arena_state.deinit();
        const arena = arena_state.allocator();
        const sql_z = arena.dupeSentinel(u8, msg.query, 0) catch return error.OutOfMemory;
        var err_info: parser.SyntaxErrorInfo = undefined;
        const parsed = parser.parseStmts(arena, sql_z, &err_info) catch
            return syntaxError(err_info);
        if (parsed.stmts.len > 1)
            return raise(.syntax_error, "cannot insert multiple commands into a prepared statement", .{});
        const declared: ?[]const Oid = if (msg.param_types.len > 0) msg.param_types else null;
        var stmt: analyze.AnalyzedStmt = undefined;
        var param_types: []const Oid = &.{};
        if (parsed.stmts.len == 1) {
            // Analysis runs inside a statement for catalog visibility;
            // use an implicit statement scope that does not commit a
            // surrounding explicit block.
            const analyzed = self.analyzeInStatement(arena, parsed.stmts[0], declared) catch |err| return mapAny(err);
            stmt = analyzed.stmt;
            param_types = analyzed.param_types;
        } else {
            // Empty query: represent as utility no-op via SHOW-less
            // marker — use a Result query through SELECT with no
            // target? PostgreSQL allows empty prepared statements;
            // model as utility transaction-less node is complex, so
            // store an explain-free empty SELECT via parser.
            return raise(.syntax_error, "empty query string", .{});
        }
        const prepared = self.alloc.create(Prepared) catch return error.OutOfMemory;
        prepared.* = .{
            .arena = arena_state,
            .stmt = stmt,
            .param_types = param_types,
            .fields = self.fieldsFor(arena, stmt) catch |err| return mapAny(err),
            .tag = tagFor(stmt),
        };
        const gop = self.statements.getOrPut(self.alloc, msg.name) catch return error.OutOfMemory;
        if (gop.found_existing) {
            gop.value_ptr.*.deinit();
            self.alloc.destroy(gop.value_ptr.*);
        } else {
            gop.key_ptr.* = self.alloc.dupe(u8, msg.name) catch return error.OutOfMemory;
        }
        gop.value_ptr.* = prepared;
    }

    fn analyzeInStatement(self: *Session, arena: Allocator, node: *parsenodes.Node, declared: ?[]const Oid) anyerror!analyze.AnalyzeResult {
        // In aborted state, Parse of non-transaction statements
        // errors 25P02 in PostgreSQL.
        if (self.backend().state == .aborted and
            !(node.* == .transaction_stmt))
        {
            return raise(.in_failed_sql_transaction, "current transaction is aborted, commands ignored until end of transaction block", .{});
        }
        const was_idle = self.backend().state == .idle;
        if (was_idle) try self.backend().statementBegin();
        self.db.acceptInvalidations() catch {};
        const result = self.analyzeOne(arena, node, declared);
        if (result) |r| {
            if (was_idle) try self.backend().statementEnd();
            return r;
        } else |err| {
            if (was_idle) self.backend().statementError() catch {};
            return err;
        }
    }

    fn bindMsg(ctx: *anyopaque, msg: protocol.BindMsg) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        const prepared = self.statements.get(msg.statement) orelse
            return raise(elog.makeSqlstate("26000"), "prepared statement \"{s}\" does not exist", .{msg.statement});
        var arena_state = std.heap.ArenaAllocator.init(self.alloc);
        errdefer arena_state.deinit();
        const arena = arena_state.allocator();
        if (msg.params.len != prepared.param_types.len and prepared.param_types.len > 0)
            return raise(elog.makeSqlstate("08P01"), "bind message supplies {d} parameters, but prepared statement \"{s}\" requires {d}", .{ msg.params.len, msg.statement, prepared.param_types.len });
        const params = arena.alloc(Datum, msg.params.len) catch return error.OutOfMemory;
        for (msg.params, params, 0..) |raw, *o, i| {
            const oid: Oid = if (i < prepared.param_types.len) prepared.param_types[i] else types.TEXTOID;
            const format: i16 = if (msg.param_formats.len == 1) msg.param_formats[0] else if (i < msg.param_formats.len) msg.param_formats[i] else 0;
            o.* = decodeParam(self.db, arena, raw, oid, format) catch |err| return mapAny(err);
        }
        const portal = self.alloc.create(Portal) catch return error.OutOfMemory;
        portal.* = .{
            .arena = arena_state,
            .statement_name = self.alloc.dupe(u8, msg.portal) catch return error.OutOfMemory,
            .params = params,
            .result_formats = arena.dupe(i16, msg.result_formats) catch return error.OutOfMemory,
        };
        // Portal.statement_name holds the statement name (for lookup
        // at Execute); the map key is the portal name.
        self.alloc.free(portal.statement_name);
        portal.statement_name = self.alloc.dupe(u8, msg.statement) catch return error.OutOfMemory;
        const gop = self.portals.getOrPut(self.alloc, msg.portal) catch return error.OutOfMemory;
        if (gop.found_existing) {
            self.alloc.free(gop.value_ptr.*.statement_name);
            gop.value_ptr.*.deinit();
            self.alloc.destroy(gop.value_ptr.*);
        } else {
            gop.key_ptr.* = self.alloc.dupe(u8, msg.portal) catch return error.OutOfMemory;
        }
        gop.value_ptr.* = portal;
    }

    fn describeStatement(ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        const prepared = self.statements.get(name) orelse
            return raise(elog.makeSqlstate("26000"), "prepared statement \"{s}\" does not exist", .{name});
        try protocol.parameterDescription(out, prepared.param_types);
        if (prepared.fields.len == 0) {
            try protocol.noData(out);
        } else {
            var arena_state = std.heap.ArenaAllocator.init(self.alloc);
            defer arena_state.deinit();
            writeRowDescription(arena_state.allocator(), out, prepared.fields, &.{}) catch |err| return mapAny(err);
        }
    }

    fn describePortal(ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        const portal = self.portals.get(name) orelse
            return raise(elog.makeSqlstate("34000"), "portal \"{s}\" does not exist", .{name});
        const prepared = self.statements.get(portal.statement_name) orelse
            return raise(elog.makeSqlstate("26000"), "prepared statement \"{s}\" does not exist", .{portal.statement_name});
        if (prepared.fields.len == 0) {
            try protocol.noData(out);
        } else {
            var arena_state = std.heap.ArenaAllocator.init(self.alloc);
            defer arena_state.deinit();
            writeRowDescription(arena_state.allocator(), out, prepared.fields, portal.result_formats) catch |err| return mapAny(err);
        }
    }

    fn executeMsg(ctx: *anyopaque, portal_name: []const u8, max_rows: i32, out: *protocol.Buffer) PgError!dispatch.ExecOutcome {
        const self: *Session = @ptrCast(@alignCast(ctx));
        const portal = self.portals.get(portal_name) orelse
            return raise(elog.makeSqlstate("34000"), "portal \"{s}\" does not exist", .{portal_name});
        const prepared = self.statements.get(portal.statement_name) orelse
            return raise(elog.makeSqlstate("26000"), "prepared statement \"{s}\" does not exist", .{portal.statement_name});
        if (portal.rows == null) {
            var arena_state = std.heap.ArenaAllocator.init(self.alloc);
            defer arena_state.deinit();
            const arena = arena_state.allocator();
            const result = self.runAnalyzed(arena, prepared.stmt, portal.params, portal.result_formats, out) catch |err| return mapAny(err);
            if (result.copy_in) {
                portal.started_copy = true;
                return .copy_in;
            }
            // Materialize into the portal arena for suspension.
            const parena = portal.arena.allocator();
            const rows = parena.alloc([]const ?[]const u8, result.rows.len) catch return error.OutOfMemory;
            for (result.rows, rows) |row, *o| {
                const cells = parena.alloc(?[]const u8, row.len) catch return error.OutOfMemory;
                for (row, cells) |cell, *c| {
                    c.* = if (cell) |bytes| parena.dupe(u8, bytes) catch return error.OutOfMemory else null;
                }
                o.* = cells;
            }
            portal.rows = rows;
            portal.tag = parena.dupe(u8, result.tag) catch return error.OutOfMemory;
            portal.pos = 0;
        }
        const rows = portal.rows.?;
        var emitted: usize = 0;
        while (portal.pos < rows.len) {
            if (max_rows > 0 and emitted >= @as(usize, @intCast(max_rows))) {
                try protocol.portalSuspended(out);
                return .suspended;
            }
            try protocol.dataRow(out, rows[portal.pos]);
            portal.pos += 1;
            emitted += 1;
        }
        try protocol.commandComplete(out, portal.tag);
        return .complete;
    }

    fn closeStatement(ctx: *anyopaque, name: []const u8) void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        if (self.statements.fetchRemove(name)) |kv| {
            self.alloc.free(kv.key);
            kv.value.deinit();
            self.alloc.destroy(kv.value);
        }
    }
    fn closePortal(ctx: *anyopaque, name: []const u8) void {
        const self: *Session = @ptrCast(@alignCast(ctx));
        if (self.portals.fetchRemove(name)) |kv| {
            self.alloc.free(kv.key);
            self.alloc.free(kv.value.statement_name);
            kv.value.deinit();
            self.alloc.destroy(kv.value);
        }
    }
};

// ---------------------------------------------------------------------------
// Wire value rendering / parameter decoding
// ---------------------------------------------------------------------------

/// regclassin/regtypein/regprocin against the real catalogs, shared by
/// parameter decoding and executor casts. Null = does not exist.
fn regResolve(ctx: *anyopaque, target: Oid, input: []const u8) ?Oid {
    const db: *ca.Database = @ptrCast(@alignCast(ctx));
    if (types.regOidLiteral(input)) |oid| return oid;
    var buf: [512]u8 = undefined;
    const qn = types.parseQualifiedName(&buf, input) catch return null;
    return switch (target) {
        types.REGCLASSOID => blk: {
            const rel = (db.relationByName(qn.schema, qn.name) catch return null) orelse return null;
            break :blk rel.rd_id;
        },
        types.REGTYPEOID => blk: {
            const row = (db.typeByName(qn.name) catch return null) orelse return null;
            break :blk row.oid;
        },
        types.REGPROCOID => blk: {
            const row = (db.functionByName(qn.name, &.{}) catch return null) orelse return null;
            break :blk row.oid;
        },
        else => null,
    };
}

/// regclassout: relation name (schema-qualified only when outside the
/// v1 search path of public + pg_catalog, mirroring PostgreSQL).
fn regName(ctx: *anyopaque, alloc: Allocator, oid: Oid) ?[]const u8 {
    const db: *ca.Database = @ptrCast(@alignCast(ctx));
    const rel = (db.relationByOid(oid) catch return null) orelse return null;
    const nsp = rel.rd_rel.relnamespace;
    if (nsp == catalog.PG_PUBLIC_NAMESPACE or nsp == catalog.PG_CATALOG_NAMESPACE)
        return alloc.dupe(u8, rel.rd_rel.relname) catch null;
    const nsp_name = db.namespaceName(nsp) catch return null;
    if (nsp_name) |n| return std.fmt.allocPrint(alloc, "{s}.{s}", .{ n, rel.rd_rel.relname }) catch null;
    return alloc.dupe(u8, rel.rd_rel.relname) catch null;
}

/// pg_get_indexdef: CREATE [UNIQUE] INDEX name ON schema.table USING
/// btree (cols). Column list from pg_index.indkey; expression keys are
/// rendered as their attno placeholder (v1 indexes are plain columns).
fn indexDef(ctx: *anyopaque, alloc: Allocator, index_oid: Oid) ?[]const u8 {
    const db: *ca.Database = @ptrCast(@alignCast(ctx));
    const idx_rel = (db.relationByOid(index_oid) catch return null) orelse return null;
    const rows = db.catalogCollect(2610, "indexrelid", index_oid) catch return null;
    if (rows.len == 0) return null;
    const def = catalog.lookupCatalog(2610).?;
    const vals = rows[0].values;
    const indrelid: Oid = @intCast(vals[def.columnIndex("indrelid").?].asInt());
    const unique = vals[def.columnIndex("indisunique").?].asBool();
    const table = (db.relationByOid(indrelid) catch return null) orelse return null;
    const key_atts = indexKeyAtts(db, alloc, index_oid) catch return null;
    var cols = std.ArrayList(u8).empty;
    for (key_atts, 0..) |attno, i| {
        if (i > 0) cols.appendSlice(alloc, ", ") catch return null;
        var name: []const u8 = "?";
        for (table.rd_att.attrs) |attr| {
            if (attr.attnum == attno) name = attr.attname;
        }
        cols.appendSlice(alloc, name) catch return null;
    }
    const schema = (db.namespaceName(table.rd_rel.relnamespace) catch null) orelse "public";
    return std.fmt.allocPrint(alloc, "CREATE {s}INDEX {s} ON {s}.{s} USING btree ({s})", .{
        if (unique) "UNIQUE " else "",
        idx_rel.rd_rel.relname,
        schema,
        table.rd_rel.relname,
        cols.items,
    }) catch null;
}

/// pg_get_constraintdef for p/u constraints via the backing index key
/// columns; other constraint types render NULL in v1 (CHECK bodies are
/// not stored deparsed).
fn constraintDef(ctx: *anyopaque, alloc: Allocator, con_oid: Oid) ?[]const u8 {
    const db: *ca.Database = @ptrCast(@alignCast(ctx));
    const rows = db.catalogCollect(2606, "oid", con_oid) catch return null;
    if (rows.len == 0) return null;
    const def = catalog.lookupCatalog(2606).?;
    const vals = rows[0].values;
    const contype = vals[def.columnIndex("contype").?].asBytes();
    const conindid: Oid = @intCast(vals[def.columnIndex("conindid").?].asInt());
    const conrelid: Oid = @intCast(vals[def.columnIndex("conrelid").?].asInt());
    if (conindid == 0 or contype.len == 0) return null;
    const table = (db.relationByOid(conrelid) catch return null) orelse return null;
    const key_atts = indexKeyAtts(db, alloc, conindid) catch return null;
    var cols = std.ArrayList(u8).empty;
    for (key_atts, 0..) |attno, i| {
        if (i > 0) cols.appendSlice(alloc, ", ") catch return null;
        var name: []const u8 = "?";
        for (table.rd_att.attrs) |attr| {
            if (attr.attnum == attno) name = attr.attname;
        }
        cols.appendSlice(alloc, name) catch return null;
    }
    const kind: []const u8 = switch (contype[0]) {
        'p' => "PRIMARY KEY",
        'u' => "UNIQUE",
        else => return null,
    };
    return std.fmt.allocPrint(alloc, "{s} ({s})", .{ kind, cols.items }) catch null;
}

fn formatFor(formats: []const i16, i: usize) i16 {
    if (formats.len == 0) return 0;
    if (formats.len == 1) return formats[0];
    return if (i < formats.len) formats[i] else 0;
}

fn writeRowDescription(arena: Allocator, out: *protocol.Buffer, fields: []const Field, formats: []const i16) anyerror!void {
    const descs = arena.alloc(protocol.FieldDescription, fields.len) catch return error.OutOfMemory;
    for (fields, descs, 0..) |f, *o, i| {
        o.* = .{
            .name = f.name,
            .table_oid = f.table_oid,
            .attnum = f.attnum,
            .type_oid = f.type_oid,
            .typlen = if (types.lookup(f.type_oid)) |ti| ti.typlen else -1,
            .typmod = f.typmod,
            .format = formatFor(formats, i),
        };
    }
    try protocol.rowDescription(out, descs);
}

fn renderValue(db: *ca.Database, arena: Allocator, v: Datum, type_oid: Oid, format: i16) anyerror!?[]const u8 {
    if (v.isNull()) return null;
    if (format == 1) return try encodeBinary(arena, v, type_oid);
    if (type_oid == types.REGCLASSOID) {
        if (regName(db, arena, @intCast(v.asInt()))) |name| return name;
    }
    if (type_oid == types.REGTYPEOID) {
        const buf = arena.alloc(u8, 128) catch return error.OutOfMemory;
        if (types.formatTypeName(buf, @intCast(v.asInt()), -1)) |name| return name;
    }
    if (type_oid == types.REGNAMESPACEOID) {
        // Seeded schemas only (no CREATE SCHEMA in v1).
        return switch (v.asInt()) {
            11 => "pg_catalog",
            99 => "pg_toast",
            2200 => "public",
            16384 => "information_schema",
            else => std.fmt.allocPrint(arena, "{d}", .{v.asInt()}) catch return error.OutOfMemory,
        };
    }
    const payload_len: usize = switch (v) { .bytes => |b| b.len, else => 0 };
    const buf = arena.alloc(u8, @max(payload_len, 128) + 64) catch return error.OutOfMemory;
    const text = types.output(type_oid, v, buf) catch
        return raise(.internal_error, "no output function for type {d}", .{type_oid});
    return text;
}

fn encodeBinary(arena: Allocator, v: Datum, type_oid: Oid) anyerror![]const u8 {
    switch (type_oid) {
        types.BOOLOID => {
            const b = arena.alloc(u8, 1) catch return error.OutOfMemory;
            b[0] = if (v.asBool()) 1 else 0;
            return b;
        },
        types.INT2OID => {
            const b = arena.alloc(u8, 2) catch return error.OutOfMemory;
            std.mem.writeInt(i16, b[0..2], @intCast(v.asInt()), .big);
            return b;
        },
        types.INT4OID, types.OIDOID, types.REGCLASSOID, types.REGPROCOID, types.REGTYPEOID, types.REGNAMESPACEOID => {
            const b = arena.alloc(u8, 4) catch return error.OutOfMemory;
            std.mem.writeInt(i32, b[0..4], @intCast(v.asInt()), .big);
            return b;
        },
        types.INT8OID, types.TIMESTAMPOID, types.TIMESTAMPTZOID => {
            const b = arena.alloc(u8, 8) catch return error.OutOfMemory;
            std.mem.writeInt(i64, b[0..8], v.asInt(), .big);
            return b;
        },
        types.FLOAT4OID => {
            const b = arena.alloc(u8, 4) catch return error.OutOfMemory;
            std.mem.writeInt(u32, b[0..4], @bitCast(@as(f32, @floatCast(v.asFloat()))), .big);
            return b;
        },
        types.FLOAT8OID => {
            const b = arena.alloc(u8, 8) catch return error.OutOfMemory;
            std.mem.writeInt(u64, b[0..8], @bitCast(v.asFloat()), .big);
            return b;
        },
        else => return v.asBytes(),
    }
}

fn decodeParam(db: *ca.Database, arena: Allocator, raw: ?[]const u8, oid: Oid, format: i16) anyerror!Datum {
    const bytes = raw orelse return Datum.null_datum;
    const effective: Oid = if (oid == 0 or oid == prim.UNKNOWNOID) types.TEXTOID else oid;
    if (format == 1) {
        return switch (effective) {
            types.BOOLOID => Datum.fromBool(bytes.len > 0 and bytes[0] != 0),
            types.INT2OID => Datum.fromInt(if (bytes.len == 2) std.mem.readInt(i16, bytes[0..2], .big) else 0),
            types.INT4OID => Datum.fromInt(if (bytes.len == 4) std.mem.readInt(i32, bytes[0..4], .big) else 0),
            types.OIDOID, types.REGCLASSOID, types.REGPROCOID, types.REGTYPEOID => Datum.fromInt(if (bytes.len == 4) std.mem.readInt(u32, bytes[0..4], .big) else 0),
            types.INT8OID => Datum.fromInt(if (bytes.len == 8) std.mem.readInt(i64, bytes[0..8], .big) else 0),
            types.TIMESTAMPOID, types.TIMESTAMPTZOID => Datum.fromTimestamp(if (bytes.len == 8) std.mem.readInt(i64, bytes[0..8], .big) else 0),
            types.FLOAT4OID => Datum.fromFloat(if (bytes.len == 4) @as(f32, @bitCast(std.mem.readInt(u32, bytes[0..4], .big))) else 0),
            types.FLOAT8OID => Datum.fromFloat(if (bytes.len == 8) @as(f64, @bitCast(std.mem.readInt(u64, bytes[0..8], .big))) else 0),
            else => Datum.fromBytes(arena.dupe(u8, bytes) catch return error.OutOfMemory),
        };
    }
    if (types.isRegOidType(effective)) {
        // regclassin & friends: name resolution against the catalogs
        // (this is the pgbench -i relkind probe path).
        if (regResolve(db, effective, bytes)) |resolved| return Datum.fromInt(resolved);
        return switch (effective) {
            types.REGCLASSOID => raise(.undefined_table, "relation \"{s}\" does not exist", .{bytes}),
            types.REGTYPEOID => raise(elog.makeSqlstate("42704"), "type \"{s}\" does not exist", .{bytes}),
            else => raise(.undefined_function, "function \"{s}\" does not exist", .{bytes}),
        };
    }
    const buf = arena.alloc(u8, bytes.len + 64) catch return error.OutOfMemory;
    const d = types.input(effective, bytes, -1, buf) catch |err|
        return executor.mapTypeInputError(err, effective, bytes, -1);
    return d.dupe(arena) catch return error.OutOfMemory;
}

fn constText(node: *parsenodes.Node) ?[]const u8 {
    if (node.* != .a_const) return null;
    return switch (node.a_const.val) {
        .sval => |s| s,
        .fval => |s| s,
        .ival => |i| if (i == 1) "1" else if (i == 0) "0" else null,
        .boolval => |b| if (b) "true" else "false",
        .null => null,
    };
}

fn parseBoolText(t: []const u8) bool {
    return std.ascii.eqlIgnoreCase(t, "true") or std.ascii.eqlIgnoreCase(t, "on") or
        std.ascii.eqlIgnoreCase(t, "yes") or std.mem.eql(u8, t, "1");
}

fn syntaxError(info: parser.SyntaxErrorInfo) PgError {
    var e = elog.Ereport.init(.ERROR);
    _ = e.errcode(.syntax_error).errmsg("{s}", .{info.message}).errposition(info.position);
    e.raise() catch |err| return err;
    unreachable;
}

fn gucError(err: guc.ParseError, name: []const u8) PgError {
    return switch (err) {
        error.UnknownVariable => raise(elog.makeSqlstate("42704"), "unrecognized configuration parameter \"{s}\"", .{name}),
        error.CannotChangeNow => raise(elog.makeSqlstate("55P02"), "parameter \"{s}\" cannot be changed now", .{name}),
        error.OutOfMemory => error.OutOfMemory,
        else => raise(elog.makeSqlstate("22023"), "invalid value for parameter \"{s}\"", .{name}),
    };
}
