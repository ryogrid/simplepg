//! Cost-based planner (design/04 §5): port subset of
//! optimizer/plan/planner.c, path/allpaths.c, path/indxpath.c,
//! path/joinpath.c, path/costsize.c, util/pathnode.c.
//!
//! Input is the analyzed query. Parse analysis is parallel work; until
//! its `Query` lands, this module defines the minimal analyzed-query
//! structs it consumes (`Query`, `RangeTblEntry`, `IndexInfo`,
//! `ColumnStats`). Mapping from a PostgreSQL-shaped analyzed Query:
//!   Query.commandType      -> Query.command
//!   Query.rtable           -> Query.range_table (RangeTblEntry per RTE;
//!                             rel = relcache Relation, indexes from
//!                             pg_index rows for the relation)
//!   Query.targetList       -> Query.target_list ([]TargetEntry)
//!   Query.jointree.quals   -> Query.quals, flattened implicit-AND list
//!                             (restriction + join quals together; the
//!                             planner classifies by Var relids).
//!                             Outer-join quals are NOT supported yet:
//!                             join tree shape beyond inner/cross joins
//!                             must be rejected before planning.
//!   Query.groupClause      -> Query.group_clause ([]SortKey)
//!   Query.havingQual       -> Query.having
//!   Query.sortClause       -> Query.sort_clause ([]SortKey)
//!   Query.limitCount/Offset-> Query.limit_count / limit_offset (Const
//!                             folded to i64 by parse analysis)
//!   Query.distinctClause   -> Query.distinct
//!   Query.resultRelation   -> Query.result_relation (1-based, 0 = none)
//!   Query.returningList    -> Query.returning
//!   VALUES lists           -> Query.values (command = .select, no rtable)
//!   FROM subquery RTE      -> RangeTblEntry.subquery (planned recursively,
//!                             materialized as SubqueryScan; no pull-up,
//!                             design/04 §5.2 Phase 1 assumption)
//! Expression nodes are nodes/plannodes.zig Expr (Var/Const/Param/
//! OpExpr/BoolExpr/FuncExpr/Aggref/NullTest).
//!
//! Join search is subset DP (standard_join_search equivalent) capped
//! at MAX_JOIN_RELS relations; above the cap a greedy left-deep order
//! is used. No GEQO, no parallel paths, no bitmap scans, no memoize.

const std = @import("std");
const pn = @import("../nodes/plannodes.zig");
const relcache = @import("../utils/cache/relcache.zig");
const catalog = @import("../catalog/catalog.zig");

pub const Oid = catalog.Oid;
pub const Expr = pn.Expr;
pub const Plan = pn.Plan;

// ---------------------------------------------------------------------
// Analyzed-query input (see module doc for the mapping)
// ---------------------------------------------------------------------

pub const CmdType = enum { select, insert, update, delete };

pub const IndexInfo = struct {
    oid: Oid,
    name: []const u8,
    /// Heap attribute numbers of key columns, in index order.
    columns: []const i16,
    unique: bool = false,
    primary: bool = false,
    pages: i64 = 0, // pg_class.relpages of the index; 0 = unknown
    tuples: f64 = -1, // pg_class.reltuples; -1 = unknown
};

pub const ColumnStats = struct {
    attno: i16,
    ndistinct: f64 = 0, // >0 absolute, <0 fraction of rows, 0 unknown
    null_frac: f64 = 0,
    correlation: f64 = 0, // index/heap correlation, 0 = unknown/worst
};

pub const RangeTblEntry = struct {
    rel: ?*relcache.Relation = null, // null for subquery/values RTEs
    alias: []const u8 = "",
    indexes: []const IndexInfo = &.{},
    stats: []const ColumnStats = &.{},
    subquery: ?*const Query = null,

    pub fn relName(self: *const RangeTblEntry) []const u8 {
        if (self.rel) |r| return r.rd_rel.relname;
        return self.alias;
    }
    pub fn pages(self: *const RangeTblEntry) i64 {
        if (self.rel) |r| return @max(r.rd_rel.relpages, 0);
        return 0;
    }
    pub fn tuples(self: *const RangeTblEntry) f64 {
        if (self.rel) |r| {
            if (r.rd_rel.reltuples >= 0) return r.rd_rel.reltuples;
            // No ANALYZE data: estimate from pages (design/04 §5.3
            // option 2). ~100 tuples/page is the planner default
            // density guess; at least 10 rows for a nonempty table.
            const p = self.pages();
            if (p > 0) return @max(@as(f64, @floatFromInt(p)) * 100.0, 10);
            return 1000; // unknown size: PostgreSQL-ish default guess
        }
        return 1000;
    }
    pub fn statFor(self: *const RangeTblEntry, attno: i16) ?ColumnStats {
        for (self.stats) |s| if (s.attno == attno) return s;
        return null;
    }
};

pub const Query = struct {
    command: CmdType = .select,
    range_table: []const RangeTblEntry = &.{},
    target_list: []const pn.TargetEntry = &.{},
    quals: []const *Expr = &.{}, // implicit AND
    group_clause: []const pn.SortKey = &.{},
    having: []const *Expr = &.{},
    sort_clause: []const pn.SortKey = &.{},
    limit_count: ?i64 = null,
    limit_offset: i64 = 0,
    distinct: bool = false,
    result_relation: u32 = 0, // 1-based; INSERT/UPDATE/DELETE target
    returning: []const pn.TargetEntry = &.{},
    values: []const []const *Expr = &.{}, // VALUES rows (INSERT/SELECT)
    on_conflict_do_nothing: bool = false,
};

pub const PlannerError = error{
    TooManyRelations,
    UnsupportedQuery,
    OutOfMemory,
};

// Cost constants: PostgreSQL defaults (costsize.c / guc_tables.c).
pub const CostParams = struct {
    seq_page_cost: f64 = 1.0,
    random_page_cost: f64 = 4.0,
    cpu_tuple_cost: f64 = 0.01,
    cpu_index_tuple_cost: f64 = 0.005,
    cpu_operator_cost: f64 = 0.0025,
    effective_cache_size_pages: f64 = 524288, // 4GB / 8kB
    work_mem_kb: i64 = 4096,
    enable_seqscan: bool = true,
    enable_indexscan: bool = true,
    enable_hashjoin: bool = true,
    enable_mergejoin: bool = true,
    enable_nestloop: bool = true,
};

pub const MAX_JOIN_RELS = 10; // DP cap; greedy above this

// Default selectivities (selfuncs.h).
const DEFAULT_EQ_SEL: f64 = 0.005;
const DEFAULT_INEQ_SEL: f64 = 0.3333333333333333;
const DEFAULT_RANGE_INEQ_SEL: f64 = 0.005;
const DEFAULT_NEQ_SEL: f64 = 0.9;
const DEFAULT_NULL_SEL: f64 = 0.005;

// ---------------------------------------------------------------------
// Expression helpers
// ---------------------------------------------------------------------

/// Bitmask of range-table indexes referenced by Vars (bit i = RTE i+1).
fn exprRelids(e: *const Expr) u64 {
    return switch (e.*) {
        .var_ => |v| if (v.varno == 0 or v.varno > 64) 0 else @as(u64, 1) << @intCast(v.varno - 1),
        .const_, .param => 0,
        .op => |o| blk: {
            var m: u64 = 0;
            for (o.args) |a| m |= exprRelids(a);
            break :blk m;
        },
        .bool_ => |b| blk: {
            var m: u64 = 0;
            for (b.args) |a| m |= exprRelids(a);
            break :blk m;
        },
        .func => |f| blk: {
            var m: u64 = 0;
            for (f.args) |a| m |= exprRelids(a);
            break :blk m;
        },
        .aggref => |a| blk: {
            var m: u64 = 0;
            for (a.args) |x| m |= exprRelids(x);
            break :blk m;
        },
        .null_test => |n| exprRelids(n.arg),
    };
}

fn containsAggref(e: *const Expr) bool {
    return switch (e.*) {
        .aggref => true,
        .op => |o| anyAgg(o.args),
        .bool_ => |b| anyAgg(b.args),
        .func => |f| anyAgg(f.args),
        .null_test => |n| containsAggref(n.arg),
        else => false,
    };
}
fn anyAgg(args: []const *Expr) bool {
    for (args) |a| if (containsAggref(a)) return true;
    return false;
}

fn isVar(e: *const Expr) ?pn.Var {
    return if (e.* == .var_) e.var_ else null;
}
fn isConstLike(e: *const Expr) bool {
    return e.* == .const_ or e.* == .param;
}

/// ndistinct resolved to an absolute count, or 0 if unknown.
fn ndistinctAbs(rte: *const RangeTblEntry, attno: i16) f64 {
    const s = rte.statFor(attno) orelse return 0;
    if (s.ndistinct > 0) return s.ndistinct;
    if (s.ndistinct < 0) return -s.ndistinct * rte.tuples();
    return 0;
}

// ---------------------------------------------------------------------
// Selectivity estimation (selfuncs.c subset)
// ---------------------------------------------------------------------

const Planner = struct {
    alloc: std.mem.Allocator, // arena
    query: *const Query,
    costs: CostParams,

    fn rte(self: *Planner, varno: u32) *const RangeTblEntry {
        return &self.query.range_table[varno - 1];
    }

    /// Selectivity of one qual assumed to be a restriction clause on a
    /// single relation (or a join clause if it references two).
    fn clauseSelectivity(self: *Planner, e: *const Expr) f64 {
        switch (e.*) {
            .op => |o| {
                if (o.args.len != 2) return DEFAULT_INEQ_SEL;
                const l = o.args[0];
                const r = o.args[1];
                const lv = isVar(l);
                const rv = isVar(r);
                if (lv != null and rv != null and lv.?.varno != rv.?.varno) {
                    // Join clause.
                    return switch (o.opkind) {
                        .eq => blk: {
                            const nd1 = ndistinctAbs(self.rte(lv.?.varno), lv.?.varattno);
                            const nd2 = ndistinctAbs(self.rte(rv.?.varno), rv.?.varattno);
                            const nd = @max(nd1, nd2);
                            break :blk if (nd > 0) 1.0 / nd else DEFAULT_EQ_SEL;
                        },
                        .lt, .le, .gt, .ge => DEFAULT_INEQ_SEL,
                        .ne => DEFAULT_NEQ_SEL,
                        else => DEFAULT_INEQ_SEL,
                    };
                }
                // Restriction: Var op Const/Param (either side).
                const v = lv orelse rv;
                if (v != null and (isConstLike(l) or isConstLike(r))) {
                    return switch (o.opkind) {
                        .eq => blk: {
                            const nd = ndistinctAbs(self.rte(v.?.varno), v.?.varattno);
                            break :blk if (nd > 0) 1.0 / nd else DEFAULT_EQ_SEL;
                        },
                        .lt, .le, .gt, .ge => DEFAULT_INEQ_SEL,
                        .ne => DEFAULT_NEQ_SEL,
                        .like => DEFAULT_RANGE_INEQ_SEL,
                        else => DEFAULT_INEQ_SEL,
                    };
                }
                return DEFAULT_INEQ_SEL;
            },
            .null_test => |n| {
                if (isVar(n.arg)) |v| {
                    if (self.rte(v.varno).statFor(v.varattno)) |s| {
                        return if (n.is_not_null) 1.0 - s.null_frac else @max(s.null_frac, DEFAULT_NULL_SEL);
                    }
                }
                return if (n.is_not_null) 1.0 - DEFAULT_NULL_SEL else DEFAULT_NULL_SEL;
            },
            .bool_ => |b| {
                // AND/OR/NOT over subclauses (prepqual normally splits
                // top-level AND; handle nested anyway).
                var sel: f64 = if (b.boolop == .and_op) 1.0 else 0.0;
                for (b.args) |a| {
                    const s = self.clauseSelectivity(a);
                    sel = switch (b.boolop) {
                        .and_op => sel * s,
                        .or_op => sel + s - sel * s,
                        .not_op => 1.0 - s,
                    };
                }
                return std.math.clamp(sel, 0.0, 1.0);
            },
            else => return DEFAULT_INEQ_SEL,
        }
    }

    fn qualsSelectivity(self: *Planner, quals: []const *Expr) f64 {
        var sel: f64 = 1.0;
        for (quals) |q| sel *= self.clauseSelectivity(q);
        return sel;
    }
};

// ---------------------------------------------------------------------
// Paths (pathnode.c / relnode.c subset)
// ---------------------------------------------------------------------

const PathKind = enum { seq_scan, index_scan, nest_loop, hash_join, merge_join, subquery_scan };

const Path = struct {
    kind: PathKind,
    relids: u64,
    startup_cost: f64 = 0,
    total_cost: f64,
    rows: f64,
    width: i32 = 32,
    // seq/index scan
    scanrelid: u32 = 0,
    index: ?*const IndexInfo = null,
    indexquals: []const pn.IndexQual = &.{},
    index_only: bool = false,
    // join
    outer: ?*Path = null,
    inner: ?*Path = null,
    joinquals: []const *Expr = &.{}, // all quals applied at this join
    hashquals: []const *Expr = &.{},
    mergequals: []const *Expr = &.{},
    /// Relations whose Vars parameterize this path (nestloop inner
    /// index scan); 0 = unparameterized.
    param_relids: u64 = 0,
    /// Sort order this path's output satisfies (merge join inputs,
    /// ordered index scan), as equality-qual keys; empty = unordered.
    sorted_on: []const *Expr = &.{},
};

const RelOptInfo = struct {
    relids: u64,
    rows: f64, // estimated output rows of cheapest path
    paths: std.ArrayList(*Path) = .empty,
    cheapest: ?*Path = null,

    fn consider(self: *RelOptInfo, alloc: std.mem.Allocator, p: *Path) !void {
        // add_path(): keep only paths not dominated on (param_relids,
        // sorted_on, cost). Small sets: simple dominance check.
        for (self.paths.items) |old| {
            if (old.param_relids == p.param_relids and
                old.sorted_on.len == p.sorted_on.len and
                old.total_cost <= p.total_cost and old.startup_cost <= p.startup_cost)
                return; // dominated
        }
        try self.paths.append(alloc, p);
        if (p.param_relids == 0) {
            if (self.cheapest == null or p.total_cost < self.cheapest.?.total_cost) {
                self.cheapest = p;
                self.rows = p.rows;
            }
        }
    }
};

fn clampRows(r: f64) f64 {
    return @max(r, 1.0);
}

/// Mackert-Lohman heap pages fetched for `rows` index tuples over
/// `pages` heap pages (costsize.c approx, correlation folded in by
/// caller via effective rows).
fn heapPagesFetched(pages: f64, rows: f64, cache_pages: f64) f64 {
    if (pages <= 0 or rows <= 0) return 0;
    if (rows >= pages) return pages;
    // PG formula with b = effective_cache_size bound.
    const b = @min(cache_pages, pages);
    _ = b;
    const pf = pages * (1.0 - std.math.pow(f64, 1.0 - 1.0 / pages, rows));
    return @min(pf, pages);
}

const IndexMatch = struct {
    quals: []pn.IndexQual,
    /// Restriction quals consumed by the index (subset of input).
    used: []const *Expr,
    rows: f64,
    full_key_eq: bool,
};

/// Match restriction quals against leading index columns
/// (create_index_paths core). A column is usable if it has an
/// equality qual, or (last usable column) range quals. `outer_relids`
/// != 0 additionally allows equality quals against Vars of those
/// relations (parameterized path for nestloop inner).
fn matchIndex(
    p: *Planner,
    rte: *const RangeTblEntry,
    scanrelid: u32,
    index: *const IndexInfo,
    quals: []const *Expr,
    outer_relids: u64,
) !?IndexMatch {
    var iquals = std.ArrayList(pn.IndexQual).empty;
    var used = std.ArrayList(*Expr).empty;
    var sel: f64 = 1.0;
    var eq_cols: usize = 0;
    for (index.columns) |attno| {
        var found_eq: ?*Expr = null;
        var found_range = std.ArrayList(*Expr).empty;
        for (quals) |q| {
            if (q.* != .op or q.op.args.len != 2) continue;
            if (!q.op.opkind.isBtreeStrategy()) continue;
            // Normalize: index Var on the left.
            var strat = q.op.opkind;
            var other: *Expr = undefined;
            if (isVar(q.op.args[0])) |v| {
                if (v.varno != scanrelid or v.varattno != attno) continue;
                other = q.op.args[1];
            } else if (isVar(q.op.args[1])) |v| {
                if (v.varno != scanrelid or v.varattno != attno) continue;
                strat = strat.commutator();
                other = q.op.args[0];
            } else continue;
            const other_relids = exprRelids(other);
            const usable = isConstLike(other) or
                (outer_relids != 0 and other_relids != 0 and (other_relids & ~outer_relids) == 0);
            if (!usable) continue;
            if (strat == .eq) {
                if (found_eq == null) found_eq = q;
            } else {
                try found_range.append(p.alloc, q);
            }
        }
        if (found_eq) |q| {
            const other = if (isVar(q.op.args[0]) != null and isVar(q.op.args[0]).?.varno == scanrelid) q.op.args[1] else q.op.args[0];
            try iquals.append(p.alloc, .{ .index_attno = attno, .strategy = .eq, .expr = other });
            try used.append(p.alloc, q);
            sel *= p.clauseSelectivity(q);
            eq_cols += 1;
            continue;
        }
        if (found_range.items.len > 0) {
            for (found_range.items) |q| {
                var strat = q.op.opkind;
                var other: *Expr = undefined;
                if (isVar(q.op.args[0])) |v| {
                    if (v.varno == scanrelid) {
                        other = q.op.args[1];
                    } else {
                        strat = strat.commutator();
                        other = q.op.args[0];
                    }
                } else {
                    strat = strat.commutator();
                    other = q.op.args[0];
                }
                try iquals.append(p.alloc, .{ .index_attno = attno, .strategy = strat, .expr = other });
                try used.append(p.alloc, q);
                sel *= p.clauseSelectivity(q);
            }
        }
        break; // first non-equality column ends the usable prefix
    }
    if (iquals.items.len == 0) return null;
    const tuples = rte.tuples();
    var rows = clampRows(tuples * sel);
    const full_key_eq = eq_cols == index.columns.len;
    if (index.unique and full_key_eq) rows = 1; // unique-index logic
    return .{
        .quals = try iquals.toOwnedSlice(p.alloc),
        .used = try used.toOwnedSlice(p.alloc),
        .rows = rows,
        .full_key_eq = full_key_eq,
    };
}

/// cost_index() subset: descent + index tuples + heap fetches.
fn costIndexScan(p: *Planner, rte: *const RangeTblEntry, index: *const IndexInfo, rows: f64, index_only: bool) struct { startup: f64, total: f64 } {
    const c = p.costs;
    const index_tuples = if (index.tuples >= 0) index.tuples else rte.tuples();
    const index_pages: f64 = if (index.pages > 0) @floatFromInt(index.pages) else @max(index_tuples / 200.0, 1);
    // B-tree descent: ~log fanout, charged as random page accesses
    // discounted by cache (PG charges cpu + small page cost here).
    const descent = @ceil(std.math.log(f64, 200.0, @max(index_pages, 1))) + 1;
    const startup = descent * c.cpu_operator_cost * 50.0;
    const index_page_cost = @min(index_pages, @max(rows / 200.0, 1)) * c.random_page_cost * 0.1;
    var heap_cost: f64 = 0;
    if (!index_only) {
        const pages: f64 = @floatFromInt(@max(rte.pages(), 1));
        // Correlation 0 (no stats): Mackert-Lohman fetch estimate.
        var corr: f64 = 0;
        if (index.columns.len > 0) {
            if (rte.statFor(index.columns[0])) |s| corr = @abs(s.correlation);
        }
        const fetched = heapPagesFetched(pages, rows, c.effective_cache_size_pages);
        const seq_fetched = @min(pages, rows);
        const eff_pages = corr * seq_fetched + (1.0 - corr) * fetched;
        heap_cost = eff_pages * c.random_page_cost;
        // Discount when the whole table fits in cache (PG does this
        // via effective_cache_size in cost_index).
        if (pages < c.effective_cache_size_pages) heap_cost *= 0.5;
    }
    const cpu = rows * (c.cpu_index_tuple_cost + c.cpu_operator_cost) +
        (if (index_only) 0 else rows * c.cpu_tuple_cost);
    return .{ .startup = startup, .total = startup + index_page_cost + heap_cost + cpu };
}

fn costSeqScan(p: *Planner, rte: *const RangeTblEntry, nquals: usize) struct { startup: f64, total: f64 } {
    const c = p.costs;
    const pages: f64 = @floatFromInt(@max(rte.pages(), 1));
    const tuples = rte.tuples();
    const cpu_per_tuple = c.cpu_tuple_cost + @as(f64, @floatFromInt(nquals)) * c.cpu_operator_cost;
    return .{ .startup = 0, .total = pages * c.seq_page_cost + tuples * cpu_per_tuple };
}

fn costSort(p: *Planner, input_cost: f64, rows: f64, width: i32) struct { startup: f64, total: f64 } {
    const c = p.costs;
    const comparison_cost = 2.0 * c.cpu_operator_cost;
    const tuples = @max(rows, 2);
    var startup = input_cost + comparison_cost * tuples * std.math.log2(tuples);
    // Spill penalty if the sort exceeds work_mem.
    const bytes = rows * @as(f64, @floatFromInt(@max(width, 8)));
    if (bytes > @as(f64, @floatFromInt(p.costs.work_mem_kb)) * 1024.0) {
        startup += bytes / 8192.0 * c.seq_page_cost * 2.0;
    }
    return .{ .startup = startup, .total = startup + c.cpu_operator_cost * rows };
}

/// Width estimate from a target list (8 bytes/column default, text 32).
fn targetWidth(tlist: []const pn.TargetEntry) i32 {
    var w: i32 = 0;
    for (tlist) |te| {
        w += switch (te.expr.resultType()) {
            25, 1042, 1043 => 32, // text/bpchar/varchar
            16, 18 => 1,
            21 => 2,
            23, 26, 700 => 4,
            else => 8,
        };
    }
    return @max(w, 8);
}

// ---------------------------------------------------------------------
// Base relation paths (allpaths.c set_rel_pathlist subset)
// ---------------------------------------------------------------------

fn restrictionQuals(p: *Planner, relids: u64) ![]*Expr {
    var out = std.ArrayList(*Expr).empty;
    for (p.query.quals) |q| {
        const qr = exprRelids(q);
        if (qr != 0 and (qr & ~relids) == 0) try out.append(p.alloc, q);
    }
    return out.toOwnedSlice(p.alloc);
}

fn buildBaseRel(p: *Planner, scanrelid: u32) !*RelOptInfo {
    const rte = p.rte(scanrelid);
    const relids = @as(u64, 1) << @intCast(scanrelid - 1);
    const rel = try p.alloc.create(RelOptInfo);
    rel.* = .{ .relids = relids, .rows = rte.tuples() };
    const quals = try restrictionQuals(p, relids);
    const sel = p.qualsSelectivity(quals);
    const out_rows = clampRows(rte.tuples() * sel);
    const width = targetWidth(p.query.target_list);

    if (rte.subquery != null) {
        const sub = try planQuery(p.alloc, rte.subquery.?, p.costs);
        const path = try p.alloc.create(Path);
        path.* = .{
            .kind = .subquery_scan,
            .relids = relids,
            .startup_cost = sub.baseConst().startup_cost,
            .total_cost = sub.baseConst().total_cost + out_rows * p.costs.cpu_tuple_cost,
            .rows = out_rows,
            .width = width,
            .scanrelid = scanrelid,
        };
        try rel.consider(p.alloc, path);
        return rel;
    }

    if (p.costs.enable_seqscan) {
        const c = costSeqScan(p, rte, quals.len);
        const path = try p.alloc.create(Path);
        path.* = .{ .kind = .seq_scan, .relids = relids, .startup_cost = c.startup, .total_cost = c.total, .rows = out_rows, .width = width, .scanrelid = scanrelid };
        try rel.consider(p.alloc, path);
    }
    if (p.costs.enable_indexscan) {
        for (rte.indexes) |*index| {
            const m = (try matchIndex(p, rte, scanrelid, index, quals, 0)) orelse continue;
            // Index-only if every Var referenced by targetlist+quals
            // for this rel is an index column.
            const io = indexOnlyPossible(p, scanrelid, index);
            const c = costIndexScan(p, rte, index, m.rows, io);
            const path = try p.alloc.create(Path);
            path.* = .{
                .kind = .index_scan,
                .relids = relids,
                .startup_cost = c.startup,
                .total_cost = c.total,
                // m.rows carries unique-index rows=1 forcing.
                .rows = @min(out_rows, m.rows),
                .width = width,
                .scanrelid = scanrelid,
                .index = index,
                .indexquals = m.quals,
                .index_only = io,
            };
            try rel.consider(p.alloc, path);
        }
    }
    if (rel.cheapest == null) { // seqscan disabled and no index path
        const c = costSeqScan(p, rte, quals.len);
        const path = try p.alloc.create(Path);
        path.* = .{ .kind = .seq_scan, .relids = relids, .total_cost = c.total + 1e10, .rows = out_rows, .width = width, .scanrelid = scanrelid };
        try rel.consider(p.alloc, path);
    }
    return rel;
}

fn indexOnlyPossible(p: *Planner, scanrelid: u32, index: *const IndexInfo) bool {
    // Collect attnos of this rel referenced in targetlist and quals.
    var needed = std.ArrayList(i16).empty;
    defer needed.deinit(p.alloc);
    collectVars(p.alloc, &needed, scanrelid, p.query.target_list);
    for (p.query.quals) |q| collectVarsExpr(p.alloc, &needed, scanrelid, q);
    if (needed.items.len == 0) return false;
    for (needed.items) |attno| {
        if (attno <= 0) return false; // ctid etc. not in index
        var found = false;
        for (index.columns) |c| if (c == attno) {
            found = true;
        };
        if (!found) return false;
    }
    return true;
}
fn collectVars(alloc: std.mem.Allocator, out: *std.ArrayList(i16), scanrelid: u32, tlist: []const pn.TargetEntry) void {
    for (tlist) |te| collectVarsExpr(alloc, out, scanrelid, te.expr);
}
fn collectVarsExpr(alloc: std.mem.Allocator, out: *std.ArrayList(i16), scanrelid: u32, e: *const Expr) void {
    switch (e.*) {
        .var_ => |v| if (v.varno == scanrelid) out.append(alloc, v.varattno) catch {},
        .op => |o| for (o.args) |a| collectVarsExpr(alloc, out, scanrelid, a),
        .bool_ => |b| for (b.args) |a| collectVarsExpr(alloc, out, scanrelid, a),
        .func => |f| for (f.args) |a| collectVarsExpr(alloc, out, scanrelid, a),
        .aggref => |a| for (a.args) |x| collectVarsExpr(alloc, out, scanrelid, x),
        .null_test => |n| collectVarsExpr(alloc, out, scanrelid, n.arg),
        else => {},
    }
}

// ---------------------------------------------------------------------
// Join paths (joinpath.c / joinrels.c subset)
// ---------------------------------------------------------------------

/// Quals whose relids are within `relids` and touch both sides.
fn joinQuals(p: *Planner, left: u64, right: u64) ![]*Expr {
    var out = std.ArrayList(*Expr).empty;
    for (p.query.quals) |q| {
        const qr = exprRelids(q);
        if (qr == 0) continue;
        if ((qr & left) != 0 and (qr & right) != 0 and (qr & ~(left | right)) == 0)
            try out.append(p.alloc, q);
    }
    return out.toOwnedSlice(p.alloc);
}

fn eqQualsOf(alloc: std.mem.Allocator, quals: []const *Expr) ![]*Expr {
    var out = std.ArrayList(*Expr).empty;
    for (quals) |q| {
        if (q.* == .op and q.op.opkind == .eq and q.op.args.len == 2 and
            isVar(q.op.args[0]) != null and isVar(q.op.args[1]) != null)
            try out.append(alloc, q);
    }
    return out.toOwnedSlice(alloc);
}

fn joinRows(p: *Planner, outer_rows: f64, inner_rows: f64, quals: []const *Expr) f64 {
    var sel: f64 = 1.0;
    for (quals) |q| sel *= p.clauseSelectivity(q);
    return clampRows(outer_rows * inner_rows * sel);
}

fn addJoinPaths(p: *Planner, joinrel: *RelOptInfo, outer: *RelOptInfo, inner: *RelOptInfo) !void {
    const quals = try joinQuals(p, outer.relids, inner.relids);
    const eq = try eqQualsOf(p.alloc, quals);
    const c = p.costs;
    const out_rows = joinRows(p, outer.rows, inner.rows, quals);
    const width = targetWidth(p.query.target_list);
    const outer_path = outer.cheapest.?;
    const inner_path = inner.cheapest.?;

    // Nested loop (plain inner rescan).
    if (c.enable_nestloop) {
        const cpu = outer.rows * inner.rows * (c.cpu_tuple_cost + @as(f64, @floatFromInt(quals.len)) * c.cpu_operator_cost);
        const path = try p.alloc.create(Path);
        path.* = .{
            .kind = .nest_loop,
            .relids = joinrel.relids,
            .startup_cost = outer_path.startup_cost,
            .total_cost = outer_path.total_cost + outer.rows * inner_path.total_cost + cpu,
            .rows = out_rows,
            .width = width,
            .outer = outer_path,
            .inner = inner_path,
            .joinquals = quals,
        };
        try joinrel.consider(p.alloc, path);

        // Parameterized inner index scan: inner must be a single rel
        // with an index whose leading column(s) are equated to outer.
        if (@popCount(inner.relids) == 1 and c.enable_indexscan) {
            const scanrelid: u32 = @intCast(@ctz(inner.relids) + 1);
            const rte = p.rte(scanrelid);
            if (rte.subquery == null) {
                const all_quals = try restrictionPlusJoin(p, inner.relids, outer.relids);
                for (rte.indexes) |*index| {
                    const m = (try matchIndex(p, rte, scanrelid, index, all_quals, outer.relids)) orelse continue;
                    // Must actually use a parameterized (outer Var) qual.
                    var parameterized = false;
                    for (m.quals) |iq| if (exprRelids(iq.expr) & outer.relids != 0) {
                        parameterized = true;
                    };
                    if (!parameterized) continue;
                    const io = indexOnlyPossible(p, scanrelid, index);
                    const ic = costIndexScan(p, rte, index, m.rows, io);
                    const inner_p = try p.alloc.create(Path);
                    inner_p.* = .{
                        .kind = .index_scan,
                        .relids = inner.relids,
                        .startup_cost = ic.startup,
                        .total_cost = ic.total,
                        .rows = m.rows,
                        .width = width,
                        .scanrelid = scanrelid,
                        .index = index,
                        .indexquals = m.quals,
                        .index_only = io,
                        .param_relids = outer.relids,
                    };
                    const path2 = try p.alloc.create(Path);
                    path2.* = .{
                        .kind = .nest_loop,
                        .relids = joinrel.relids,
                        .startup_cost = outer_path.startup_cost,
                        .total_cost = outer_path.total_cost + outer.rows * ic.total +
                            out_rows * c.cpu_tuple_cost,
                        .rows = out_rows,
                        .width = width,
                        .outer = outer_path,
                        .inner = inner_p,
                        // Index quals consume the eq quals; keep the rest.
                        .joinquals = try minusQuals(p.alloc, quals, m.used),
                    };
                    try joinrel.consider(p.alloc, path2);
                }
            }
        }
    }

    // Hash join: needs equality qual(s); hash the smaller side
    // (caller tries both orders, so inner = hashed side here).
    if (c.enable_hashjoin and eq.len > 0) {
        const hash_cost = inner_path.total_cost + inner.rows * c.cpu_operator_cost;
        const cpu = (outer.rows + inner.rows) * c.cpu_operator_cost +
            out_rows * c.cpu_tuple_cost;
        const path = try p.alloc.create(Path);
        path.* = .{
            .kind = .hash_join,
            .relids = joinrel.relids,
            .startup_cost = outer_path.startup_cost + hash_cost,
            .total_cost = outer_path.total_cost + hash_cost + cpu,
            .rows = out_rows,
            .width = width,
            .outer = outer_path,
            .inner = inner_path,
            .joinquals = try minusQuals(p.alloc, quals, eq),
            .hashquals = eq,
        };
        try joinrel.consider(p.alloc, path);
    }

    // Merge join: equality qual(s); inputs sorted (sort cost added
    // unless already sorted on the join keys — approximated: always
    // add sort cost here; createplan inserts Sort nodes).
    if (c.enable_mergejoin and eq.len > 0) {
        const so = costSort(p, outer_path.total_cost, outer.rows, width);
        const si = costSort(p, inner_path.total_cost, inner.rows, width);
        const cpu = (outer.rows + inner.rows) * (c.cpu_tuple_cost + c.cpu_operator_cost);
        const path = try p.alloc.create(Path);
        path.* = .{
            .kind = .merge_join,
            .relids = joinrel.relids,
            .startup_cost = so.startup + si.startup,
            .total_cost = so.total + si.total + cpu,
            .rows = out_rows,
            .width = width,
            .outer = outer_path,
            .inner = inner_path,
            .joinquals = try minusQuals(p.alloc, quals, eq),
            .mergequals = eq,
        };
        try joinrel.consider(p.alloc, path);
    }
}

fn restrictionPlusJoin(p: *Planner, relids: u64, outer_relids: u64) ![]*Expr {
    var out = std.ArrayList(*Expr).empty;
    for (p.query.quals) |q| {
        const qr = exprRelids(q);
        if (qr != 0 and (qr & relids) != 0 and (qr & ~(relids | outer_relids)) == 0)
            try out.append(p.alloc, q);
    }
    return out.toOwnedSlice(p.alloc);
}

fn minusQuals(alloc: std.mem.Allocator, quals: []const *Expr, remove: []const *Expr) ![]*Expr {
    var out = std.ArrayList(*Expr).empty;
    outer: for (quals) |q| {
        for (remove) |r| if (q == r) continue :outer;
        try out.append(alloc, q);
    }
    return out.toOwnedSlice(alloc);
}

/// DP over subsets (standard_join_search): levels 2..n, both orders.
/// Above MAX_JOIN_RELS, greedy left-deep by cheapest incremental cost.
fn joinSearch(p: *Planner, base: []const *RelOptInfo) !*RelOptInfo {
    const n = base.len;
    if (n == 1) return base[0];
    var levels = std.AutoHashMap(u64, *RelOptInfo).init(p.alloc);
    for (base) |b| try levels.put(b.relids, b);

    if (n > MAX_JOIN_RELS) {
        // Greedy: start from smallest rel, repeatedly add the rel
        // giving the cheapest join.
        var cur: *RelOptInfo = base[0];
        for (base) |b| if (b.rows < cur.rows) {
            cur = b;
        };
        var used: u64 = cur.relids;
        while (@popCount(used) < n) {
            var best: ?*RelOptInfo = null;
            for (base) |b| {
                if (used & b.relids != 0) continue;
                const jr = try p.alloc.create(RelOptInfo);
                jr.* = .{ .relids = used | b.relids, .rows = 1 };
                try addJoinPaths(p, jr, cur, b);
                try addJoinPaths(p, jr, b, cur);
                if (best == null or jr.cheapest.?.total_cost < best.?.cheapest.?.total_cost) best = jr;
            }
            cur = best.?;
            used = cur.relids;
        }
        return cur;
    }

    var level: usize = 2;
    while (level <= n) : (level += 1) {
        var it = levels.iterator();
        var keys = std.ArrayList(u64).empty;
        while (it.next()) |e| try keys.append(p.alloc, e.key_ptr.*);
        for (keys.items) |lk| {
            if (@popCount(lk) >= level) continue;
            for (keys.items) |rk| {
                if (lk & rk != 0) continue;
                if (@popCount(lk) + @popCount(rk) != level) continue;
                const relids = lk | rk;
                const jr = levels.get(relids) orelse blk: {
                    const r = try p.alloc.create(RelOptInfo);
                    r.* = .{ .relids = relids, .rows = 1 };
                    try levels.put(relids, r);
                    break :blk r;
                };
                try addJoinPaths(p, jr, levels.get(lk).?, levels.get(rk).?);
            }
        }
    }
    const all: u64 = (@as(u64, 1) << @intCast(n)) - 1;
    return levels.get(all).?;
}

// ---------------------------------------------------------------------
// createplan.c subset: Path -> Plan
// ---------------------------------------------------------------------

fn createPlan(p: *Planner, path: *Path) PlannerError!*Plan {
    const plan = try p.alloc.create(Plan);
    const base: pn.PlanBase = .{
        .startup_cost = path.startup_cost,
        .total_cost = path.total_cost,
        .plan_rows = path.rows,
        .plan_width = path.width,
        .targetlist = p.query.target_list,
    };
    switch (path.kind) {
        .seq_scan => {
            var b = base;
            b.qual = try restrictionQuals(p, path.relids);
            plan.* = .{ .seq_scan = .{ .base = b, .scanrelid = path.scanrelid } };
        },
        .index_scan => {
            var b = base;
            // Filter quals = restriction quals not consumed by index.
            const quals = try restrictionQuals(p, path.relids);
            var used = std.ArrayList(*Expr).empty;
            for (quals) |q| {
                // A qual is consumed if it matches an indexqual shape.
                for (path.indexquals) |iq| {
                    if (q.* == .op and q.op.args.len == 2 and q.op.opkind == iq.strategy) {
                        const v = isVar(q.op.args[0]) orelse isVar(q.op.args[1]);
                        if (v != null and v.?.varno == path.scanrelid and v.?.varattno == iq.index_attno)
                            try used.append(p.alloc, q);
                    }
                }
            }
            b.qual = try minusQuals(p.alloc, quals, used.items);
            plan.* = .{ .index_scan = .{
                .base = b,
                .scanrelid = path.scanrelid,
                .indexoid = path.index.?.oid,
                .indexname = path.index.?.name,
                .indexquals = path.indexquals,
                .index_only = path.index_only,
            } };
        },
        .subquery_scan => {
            var b = base;
            b.qual = try restrictionQuals(p, path.relids);
            const rte = p.rte(path.scanrelid);
            const sub = try planQuery(p.alloc, rte.subquery.?, p.costs);
            plan.* = .{ .subquery_scan = .{ .base = b, .scanrelid = path.scanrelid, .subplan = sub } };
        },
        .nest_loop => plan.* = .{ .nest_loop = .{
            .base = base,
            .outer = try createPlan(p, path.outer.?),
            .inner = try createPlan(p, path.inner.?),
            .joinquals = path.joinquals,
        } },
        .hash_join => plan.* = .{ .hash_join = .{
            .base = base,
            .outer = try createPlan(p, path.outer.?),
            .inner = try createPlan(p, path.inner.?),
            .hashquals = path.hashquals,
            .joinquals = path.joinquals,
        } },
        .merge_join => {
            // Sort both inputs on the merge keys (executor requires
            // sorted inputs; ordered index scan optimization deferred).
            const keys = try mergeSortKeys(p, path.mergequals);
            plan.* = .{ .merge_join = .{
                .base = base,
                .outer = try makeSort(p, try createPlan(p, path.outer.?), keys),
                .inner = try makeSort(p, try createPlan(p, path.inner.?), keys),
                .mergequals = path.mergequals,
                .joinquals = path.joinquals,
                .sort_keys = keys,
            } };
        },
    }
    return plan;
}

fn mergeSortKeys(p: *Planner, mergequals: []const *Expr) ![]pn.SortKey {
    var keys = std.ArrayList(pn.SortKey).empty;
    for (mergequals) |q| try keys.append(p.alloc, .{ .expr = q.op.args[0] });
    return keys.toOwnedSlice(p.alloc);
}

fn makeSort(p: *Planner, sub: *Plan, keys: []const pn.SortKey) !*Plan {
    const sb = sub.baseConst();
    const c = costSort(p, sb.total_cost, sb.plan_rows, sb.plan_width);
    const plan = try p.alloc.create(Plan);
    plan.* = .{ .sort = .{
        .base = .{
            .startup_cost = c.startup,
            .total_cost = c.total,
            .plan_rows = sb.plan_rows,
            .plan_width = sb.plan_width,
            .targetlist = sb.targetlist,
        },
        .subplan = sub,
        .sort_keys = keys,
    } };
    return plan;
}

// ---------------------------------------------------------------------
// Top-level planning (planner.c grouping_planner subset)
// ---------------------------------------------------------------------

pub fn planQuery(alloc: std.mem.Allocator, query: *const Query, costs: CostParams) PlannerError!*Plan {
    var p = Planner{ .alloc = alloc, .query = query, .costs = costs };

    // INSERT ... VALUES / bare VALUES.
    if (query.values.len > 0 and query.range_table.len <= 1) {
        const vs = try alloc.create(Plan);
        vs.* = .{ .values_scan = .{
            .base = .{
                .total_cost = @as(f64, @floatFromInt(query.values.len)) * costs.cpu_tuple_cost,
                .plan_rows = @floatFromInt(query.values.len),
                .plan_width = targetWidth(query.target_list),
                .targetlist = query.target_list,
            },
            .values = query.values,
        } };
        if (query.command == .insert) return makeModifyTable(&p, vs);
        return applySortLimit(&p, vs);
    }

    // SELECT with no FROM: Result node.
    if (query.range_table.len == 0) {
        const r = try alloc.create(Plan);
        r.* = .{ .result = .{ .base = .{
            .total_cost = costs.cpu_tuple_cost,
            .plan_rows = 1,
            .plan_width = targetWidth(query.target_list),
            .targetlist = query.target_list,
            .qual = query.quals,
        } } };
        return applySortLimit(&p, r);
    }
    if (query.range_table.len > 64) return error.TooManyRelations;

    // Base rels: skip the result relation for INSERT (target only);
    // for UPDATE/DELETE it is scanned like any other rel.
    var base = std.ArrayList(*RelOptInfo).empty;
    for (query.range_table, 1..) |_, i| {
        if (query.command == .insert and i == query.result_relation) continue;
        try base.append(alloc, try buildBaseRel(&p, @intCast(i)));
    }
    var plan: *Plan = undefined;
    if (base.items.len == 0) {
        // INSERT INTO t SELECT ... with no source rel handled above;
        // INSERT with only target and no VALUES is invalid upstream.
        return error.UnsupportedQuery;
    } else {
        const top = try joinSearch(&p, base.items);
        plan = try createPlan(&p, top.cheapest.?);
    }

    // Aggregation / grouping / DISTINCT.
    const has_agg = blk: {
        for (query.target_list) |te| if (containsAggref(te.expr)) break :blk true;
        for (query.having) |h| if (containsAggref(h)) break :blk true;
        break :blk false;
    };
    if (has_agg or query.group_clause.len > 0) {
        plan = try makeAgg(&p, plan);
    } else if (query.distinct) {
        plan = try makeDistinct(&p, plan);
    }

    if (query.command != .select) {
        return makeModifyTable(&p, plan);
    }
    return applySortLimit(&p, plan);
}

fn makeAgg(p: *Planner, sub: *Plan) !*Plan {
    const sb = sub.baseConst();
    const groups: f64 = if (p.query.group_clause.len == 0)
        1
    else
        clampRows(@min(sb.plan_rows, 200)); // default group estimate
    // HashAgg vs GroupAgg(+Sort): cost both, pick cheaper. Sorted
    // input already ordered on group keys would favor GroupAgg;
    // ordered-path tracking is deferred, so GroupAgg pays a Sort.
    const hash_cost = sb.total_cost + sb.plan_rows * (p.costs.cpu_operator_cost * 2) +
        groups * p.costs.cpu_tuple_cost;
    const sort_c = costSort(p, sb.total_cost, sb.plan_rows, sb.plan_width);
    const group_cost = sort_c.total + sb.plan_rows * p.costs.cpu_operator_cost;
    const plan = try p.alloc.create(Plan);
    if (p.query.group_clause.len > 0 and group_cost < hash_cost) {
        const sorted = try makeSort(p, sub, p.query.group_clause);
        plan.* = .{ .agg = .{
            .base = .{ .startup_cost = sort_c.startup, .total_cost = group_cost, .plan_rows = groups, .plan_width = targetWidth(p.query.target_list), .targetlist = p.query.target_list },
            .subplan = sorted,
            .strategy = .sorted,
            .group_keys = p.query.group_clause,
            .having = p.query.having,
        } };
    } else {
        plan.* = .{ .agg = .{
            .base = .{ .startup_cost = hash_cost, .total_cost = hash_cost, .plan_rows = groups, .plan_width = targetWidth(p.query.target_list), .targetlist = p.query.target_list },
            .subplan = sub,
            .strategy = .hashed,
            .group_keys = p.query.group_clause,
            .having = p.query.having,
        } };
    }
    return plan;
}

fn makeDistinct(p: *Planner, sub: *Plan) !*Plan {
    // HashAggregate with group keys = targetlist (PG's usual choice);
    // Unique over Sort is the alternative when ORDER BY matches.
    var keys = std.ArrayList(pn.SortKey).empty;
    for (p.query.target_list) |te| if (!te.resjunk) try keys.append(p.alloc, .{ .expr = te.expr });
    const sb = sub.baseConst();
    const rows = clampRows(sb.plan_rows * 0.8);
    if (p.query.sort_clause.len > 0) {
        const sorted = try makeSort(p, sub, try keys.toOwnedSlice(p.alloc));
        const plan = try p.alloc.create(Plan);
        plan.* = .{ .unique = .{
            .base = .{ .startup_cost = sorted.baseConst().startup_cost, .total_cost = sorted.baseConst().total_cost, .plan_rows = rows, .plan_width = sb.plan_width, .targetlist = p.query.target_list },
            .subplan = sorted,
            .unique_keys = sorted.sort.sort_keys,
        } };
        return plan;
    }
    const plan = try p.alloc.create(Plan);
    plan.* = .{ .agg = .{
        .base = .{ .startup_cost = sb.total_cost, .total_cost = sb.total_cost + sb.plan_rows * p.costs.cpu_operator_cost * 2, .plan_rows = rows, .plan_width = sb.plan_width, .targetlist = p.query.target_list },
        .subplan = sub,
        .strategy = .hashed,
        .group_keys = try keys.toOwnedSlice(p.alloc),
    } };
    return plan;
}

fn applySortLimit(p: *Planner, sub: *Plan) !*Plan {
    var plan = sub;
    if (p.query.sort_clause.len > 0 and plan.* != .unique) {
        // Ordered index scan could avoid this; deferred (pathkeys).
        plan = try makeSort(p, plan, p.query.sort_clause);
    }
    if (p.query.limit_count != null or p.query.limit_offset > 0) {
        const sb = plan.baseConst();
        const count: f64 = if (p.query.limit_count) |n| @floatFromInt(@max(n, 0)) else sb.plan_rows;
        const offset: f64 = @floatFromInt(p.query.limit_offset);
        const rows = clampRows(@min(count, @max(sb.plan_rows - offset, 0)));
        // Prorate subplan cost (cost_limit subset).
        const frac = if (sb.plan_rows > 0) @min(1.0, (offset + count) / sb.plan_rows) else 1.0;
        const total = sb.startup_cost + (sb.total_cost - sb.startup_cost) * frac;
        const lp = try p.alloc.create(Plan);
        lp.* = .{ .limit = .{
            .base = .{ .startup_cost = sb.startup_cost, .total_cost = total, .plan_rows = rows, .plan_width = sb.plan_width, .targetlist = sb.targetlist },
            .subplan = plan,
            .limit_count = p.query.limit_count,
            .limit_offset = p.query.limit_offset,
        } };
        plan = lp;
    }
    return plan;
}

fn makeModifyTable(p: *Planner, sub: *Plan) !*Plan {
    const rte = p.rte(p.query.result_relation);
    const sb = sub.baseConst();
    const plan = try p.alloc.create(Plan);
    plan.* = .{ .modify_table = .{
        .base = .{
            .startup_cost = sb.startup_cost,
            .total_cost = sb.total_cost + sb.plan_rows * (p.costs.cpu_tuple_cost * 10),
            .plan_rows = sb.plan_rows,
            .plan_width = targetWidth(p.query.returning),
            .targetlist = p.query.returning,
        },
        .operation = switch (p.query.command) {
            .insert => .insert,
            .update => .update,
            .delete => .delete,
            .select => unreachable,
        },
        .result_relid = p.query.result_relation,
        .result_reloid = if (rte.rel) |r| r.rd_id else 0,
        .subplan = sub,
        .returning = p.query.returning,
        .on_conflict_do_nothing = p.query.on_conflict_do_nothing,
    } };
    return plan;
}

// ---------------------------------------------------------------------
// EXPLAIN (commands/explain.c subset, text format)
// ---------------------------------------------------------------------

const ListWriter = struct {
    alloc: std.mem.Allocator,
    out: *std.ArrayList(u8),
    fn writeAll(self: ListWriter, bytes: []const u8) !void {
        try self.out.appendSlice(self.alloc, bytes);
    }
    fn print(self: ListWriter, comptime fmt: []const u8, args: anytype) !void {
        const s = try std.fmt.allocPrint(self.alloc, fmt, args);
        try self.out.appendSlice(self.alloc, s);
    }
};

pub fn explainPlan(alloc: std.mem.Allocator, query: *const Query, plan: *const Plan) ![]u8 {
    var out = std.ArrayList(u8).empty;
    try explainNode(alloc, &out, query, plan, 0);
    return out.toOwnedSlice(alloc);
}

fn explainNode(alloc: std.mem.Allocator, out: *std.ArrayList(u8), query: *const Query, plan: *const Plan, depth: usize) !void {
    const w = ListWriter{ .alloc = alloc, .out = out };
    for (0..depth) |_| try w.writeAll("  ");
    if (depth > 0) try w.writeAll("->  ");
    try w.writeAll(plan.nodeName());
    switch (plan.*) {
        .seq_scan => |n| try w.print(" on {s}", .{relNameOf(query, n.scanrelid)}),
        .index_scan => |n| try w.print(" using {s} on {s}", .{ n.indexname, relNameOf(query, n.scanrelid) }),
        .modify_table => |n| try w.print(" on {s}", .{relNameOf(query, n.result_relid)}),
        .subquery_scan => |n| try w.print(" on {s}", .{relNameOf(query, n.scanrelid)}),
        else => {},
    }
    const b = plan.baseConst();
    try w.print("  (cost={d:.2}..{d:.2} rows={d:.0} width={d})\n", .{ b.startup_cost, b.total_cost, b.plan_rows, b.plan_width });

    const indent = depth + 1;
    switch (plan.*) {
        .index_scan => |n| {
            if (n.indexquals.len > 0) {
                try writeIndent(alloc, out, indent);
                try w.writeAll("Index Cond: ");
                for (n.indexquals, 0..) |iq, i| {
                    if (i > 0) try w.writeAll(" AND ");
                    try w.print("({s} {s} ", .{ attNameOf(query, n.scanrelid, iq.index_attno), iq.strategy.symbol() });
                    try writeExpr(alloc, out, query, iq.expr);
                    try w.writeAll(")");
                }
                try w.writeAll("\n");
            }
            try writeFilter(alloc, out, query, b.qual, indent);
        },
        .seq_scan, .subquery_scan, .result => try writeFilter(alloc, out, query, b.qual, indent),
        .nest_loop => |n| {
            try writeJoinQuals(alloc, out, query, "Join Filter", n.joinquals, indent);
            try explainNode(alloc, out, query, n.outer, depth + 1);
            try explainNode(alloc, out, query, n.inner, depth + 1);
        },
        .hash_join => |n| {
            try writeJoinQuals(alloc, out, query, "Hash Cond", n.hashquals, indent);
            try writeJoinQuals(alloc, out, query, "Join Filter", n.joinquals, indent);
            try explainNode(alloc, out, query, n.outer, depth + 1);
            try explainNode(alloc, out, query, n.inner, depth + 1);
        },
        .merge_join => |n| {
            try writeJoinQuals(alloc, out, query, "Merge Cond", n.mergequals, indent);
            try writeJoinQuals(alloc, out, query, "Join Filter", n.joinquals, indent);
            try explainNode(alloc, out, query, n.outer, depth + 1);
            try explainNode(alloc, out, query, n.inner, depth + 1);
        },
        .sort => |n| {
            try writeIndent(alloc, out, indent);
            try w.writeAll("Sort Key: ");
            for (n.sort_keys, 0..) |k, i| {
                if (i > 0) try w.writeAll(", ");
                try writeExpr(alloc, out, query, k.expr);
                if (k.descending) try w.writeAll(" DESC");
            }
            try w.writeAll("\n");
            try explainNode(alloc, out, query, n.subplan, depth + 1);
        },
        .agg => |n| {
            if (n.group_keys.len > 0) {
                try writeIndent(alloc, out, indent);
                try w.writeAll("Group Key: ");
                for (n.group_keys, 0..) |k, i| {
                    if (i > 0) try w.writeAll(", ");
                    try writeExpr(alloc, out, query, k.expr);
                }
                try w.writeAll("\n");
            }
            try explainNode(alloc, out, query, n.subplan, depth + 1);
        },
        .limit => |n| try explainNode(alloc, out, query, n.subplan, depth + 1),
        .unique => |n| try explainNode(alloc, out, query, n.subplan, depth + 1),
        .append => |n| for (n.subplans) |s| try explainNode(alloc, out, query, s, depth + 1),
        .modify_table => |n| try explainNode(alloc, out, query, n.subplan, depth + 1),
        .values_scan => {},
    }
}

fn writeIndent(alloc: std.mem.Allocator, out: *std.ArrayList(u8), depth: usize) !void {
    for (0..depth) |_| try out.appendSlice(alloc, "  ");
    try out.appendSlice(alloc, "  ");
}
fn writeFilter(alloc: std.mem.Allocator, out: *std.ArrayList(u8), query: *const Query, quals: []const *Expr, depth: usize) !void {
    try writeJoinQuals(alloc, out, query, "Filter", quals, depth);
}
fn writeJoinQuals(alloc: std.mem.Allocator, out: *std.ArrayList(u8), query: *const Query, label: []const u8, quals: []const *Expr, depth: usize) !void {
    if (quals.len == 0) return;
    try writeIndent(alloc, out, depth);
    try (ListWriter{ .alloc = alloc, .out = out }).print("{s}: ", .{label});
    for (quals, 0..) |q, i| {
        if (i > 0) try out.appendSlice(alloc, " AND ");
        try writeExpr(alloc, out, query, q);
    }
    try out.append(alloc, '\n');
}

fn relNameOf(query: *const Query, varno: u32) []const u8 {
    if (varno == 0 or varno > query.range_table.len) return "?";
    return query.range_table[varno - 1].relName();
}
fn attNameOf(query: *const Query, varno: u32, attno: i16) []const u8 {
    if (varno == 0 or varno > query.range_table.len) return "?";
    const rte = &query.range_table[varno - 1];
    if (rte.rel) |r| {
        if (attno >= 1 and attno <= r.rd_att.attrs.len)
            return r.rd_att.attrs[@intCast(attno - 1)].attname;
    }
    return "?column?";
}

fn writeExpr(alloc: std.mem.Allocator, out: *std.ArrayList(u8), query: *const Query, e: *const Expr) !void {
    const w = ListWriter{ .alloc = alloc, .out = out };
    switch (e.*) {
        .var_ => |v| try w.writeAll(attNameOf(query, v.varno, v.varattno)),
        .const_ => |c| {
            if (c.constisnull) {
                try w.writeAll("NULL");
            } else switch (c.constvalue) {
                .int => |i| try w.print("{d}", .{i}),
                .float => |f| try w.print("{d}", .{f}),
                .bool => |bv| try w.writeAll(if (bv) "true" else "false"),
                .bytes => |s| try w.print("'{s}'", .{s}),
                else => try w.writeAll("?"),
            }
        },
        .param => |pm| try w.print("${d}", .{pm.paramid}),
        .op => |o| {
            try w.writeAll("(");
            if (o.args.len == 2) {
                try writeExpr(alloc, out, query, o.args[0]);
                try w.print(" {s} ", .{o.opkind.symbol()});
                try writeExpr(alloc, out, query, o.args[1]);
            } else if (o.args.len == 1) {
                try w.print("{s} ", .{o.opkind.symbol()});
                try writeExpr(alloc, out, query, o.args[0]);
            }
            try w.writeAll(")");
        },
        .bool_ => |b| {
            try w.writeAll("(");
            for (b.args, 0..) |a, i| {
                if (i > 0) try w.writeAll(switch (b.boolop) {
                    .and_op => " AND ",
                    .or_op => " OR ",
                    .not_op => "",
                });
                if (b.boolop == .not_op) try w.writeAll("NOT ");
                try writeExpr(alloc, out, query, a);
            }
            try w.writeAll(")");
        },
        .func => |f| {
            try w.print("{s}(", .{f.funcname});
            for (f.args, 0..) |a, i| {
                if (i > 0) try w.writeAll(", ");
                try writeExpr(alloc, out, query, a);
            }
            try w.writeAll(")");
        },
        .aggref => |a| {
            try w.print("{s}(", .{a.aggname});
            if (a.aggstar) try w.writeAll("*");
            for (a.args, 0..) |x, i| {
                if (i > 0) try w.writeAll(", ");
                try writeExpr(alloc, out, query, x);
            }
            try w.writeAll(")");
        },
        .null_test => |n| {
            try writeExpr(alloc, out, query, n.arg);
            try w.writeAll(if (n.is_not_null) " IS NOT NULL" else " IS NULL");
        },
    }
}

// ---------------------------------------------------------------------
// Tests: fake pgbench relations
// ---------------------------------------------------------------------

const testing = std.testing;

fn fakeRelation(alloc: std.mem.Allocator, oid: Oid, name: []const u8, cols: []const []const u8, pages: i32, tuples: f32) !*relcache.Relation {
    const attrs = try alloc.alloc(relcache.AttrDesc, cols.len);
    for (cols, 0..) |c, i| attrs[i] = .{
        .attname = c,
        .atttypid = 23,
        .attlen = 4,
        .attnum = @intCast(i + 1),
        .attbyval = true,
        .attalign = 'i',
    };
    const rel = try alloc.create(relcache.Relation);
    rel.* = .{
        .rd_id = oid,
        .rd_rel = .{ .oid = oid, .relname = name, .relnamespace = 2200, .relfilenode = oid, .relpages = pages, .reltuples = tuples, .relhasindex = true, .relnatts = @intCast(cols.len) },
        .rd_att = .{ .natts = cols.len, .attrs = attrs },
    };
    return rel;
}

fn varExpr(alloc: std.mem.Allocator, varno: u32, attno: i16) !*Expr {
    const e = try alloc.create(Expr);
    e.* = .{ .var_ = .{ .varno = varno, .varattno = attno, .vartype = 23 } };
    return e;
}
fn constExpr(alloc: std.mem.Allocator, v: i64) !*Expr {
    const e = try alloc.create(Expr);
    e.* = .{ .const_ = .{ .consttype = 23, .constvalue = .{ .int = v } } };
    return e;
}
fn opExpr(alloc: std.mem.Allocator, kind: pn.OpKind, l: *Expr, r: *Expr) !*Expr {
    const e = try alloc.create(Expr);
    const args = try alloc.alloc(*Expr, 2);
    args[0] = l;
    args[1] = r;
    e.* = .{ .op = .{ .opkind = kind, .result_type = 16, .args = args } };
    return e;
}

/// pgbench_accounts(aid PK, bid, abalance, filler), scale 1:
/// 100000 rows, ~1639 pages; PK index on aid.
fn accountsRte(alloc: std.mem.Allocator) !RangeTblEntry {
    const rel = try fakeRelation(alloc, 16384, "pgbench_accounts", &.{ "aid", "bid", "abalance", "filler" }, 1639, 100000);
    const idx = try alloc.alloc(IndexInfo, 1);
    idx[0] = .{ .oid = 16390, .name = "pgbench_accounts_pkey", .columns = &.{1}, .unique = true, .primary = true, .pages = 274, .tuples = 100000 };
    return .{ .rel = rel, .alias = "pgbench_accounts", .indexes = idx };
}
fn branchesRte(alloc: std.mem.Allocator) !RangeTblEntry {
    const rel = try fakeRelation(alloc, 16385, "pgbench_branches", &.{ "bid", "bbalance", "filler" }, 1, 1);
    const idx = try alloc.alloc(IndexInfo, 1);
    idx[0] = .{ .oid = 16391, .name = "pgbench_branches_pkey", .columns = &.{1}, .unique = true, .primary = true, .pages = 2, .tuples = 1 };
    return .{ .rel = rel, .alias = "pgbench_branches", .indexes = idx };
}

test "point lookup on PK chooses IndexScan with rows=1" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rte = try accountsRte(a);
    const qual = try opExpr(a, .eq, try varExpr(a, 1, 1), try constExpr(a, 42));
    const tlist = [_]pn.TargetEntry{.{ .expr = try varExpr(a, 1, 3), .resno = 1, .resname = "abalance" }};
    const q = Query{ .range_table = &.{rte}, .target_list = &tlist, .quals = &.{qual} };
    const plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .index_scan);
    try testing.expectEqual(@as(f64, 1), plan.baseConst().plan_rows);
    try testing.expectEqual(@as(usize, 1), plan.index_scan.indexquals.len);
    try testing.expect(!plan.index_scan.index_only); // abalance not in index
    const text = try explainPlan(a, &q, plan);
    try testing.expect(std.mem.indexOf(u8, text, "Index Scan using pgbench_accounts_pkey on pgbench_accounts") != null);
    try testing.expect(std.mem.indexOf(u8, text, "Index Cond: (aid = 42)") != null);
}

test "full scan and non-indexed qual choose SeqScan" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rte = try accountsRte(a);
    const tlist = [_]pn.TargetEntry{.{ .expr = try varExpr(a, 1, 3), .resno = 1 }};
    // No qual.
    var q = Query{ .range_table = &.{rte}, .target_list = &tlist };
    var plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .seq_scan);
    try testing.expectEqual(@as(f64, 100000), plan.baseConst().plan_rows);
    // Qual on non-indexed column.
    const qual = try opExpr(a, .gt, try varExpr(a, 1, 3), try constExpr(a, 0));
    q = Query{ .range_table = &.{rte}, .target_list = &tlist, .quals = &.{qual} };
    plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .seq_scan);
    try testing.expectEqual(@as(usize, 1), plan.baseConst().qual.len);
}

test "index-only scan when targetlist covered by index" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rte = try accountsRte(a);
    const qual = try opExpr(a, .eq, try varExpr(a, 1, 1), try constExpr(a, 7));
    const tlist = [_]pn.TargetEntry{.{ .expr = try varExpr(a, 1, 1), .resno = 1 }};
    const q = Query{ .range_table = &.{rte}, .target_list = &tlist, .quals = &.{qual} };
    const plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .index_scan);
    try testing.expect(plan.index_scan.index_only);
}

test "join accounts-branches: parameterized nestloop or hash, not merge+sorts" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const acc = try accountsRte(a);
    const br = try branchesRte(a);
    // SELECT abalance, bbalance FROM accounts, branches WHERE accounts.bid = branches.bid
    const qual = try opExpr(a, .eq, try varExpr(a, 1, 2), try varExpr(a, 2, 1));
    const tlist = [_]pn.TargetEntry{
        .{ .expr = try varExpr(a, 1, 3), .resno = 1 },
        .{ .expr = try varExpr(a, 2, 2), .resno = 2 },
    };
    const q = Query{ .range_table = &.{ acc, br }, .target_list = &tlist, .quals = &.{qual} };
    const plan = try planQuery(a, &q, .{});
    // branches has 1 row: nestloop with outer=branches + parameterized
    // index scan on... accounts.bid has no index, so hash join (hash
    // branches, seq scan accounts) or nestloop seq rescan. Either is
    // sane; merge join with two sorts must not win.
    try testing.expect(plan.* == .hash_join or plan.* == .nest_loop);
    const text = try explainPlan(a, &q, plan);
    std.debug.print("\n{s}", .{text});
}

test "join with PK lookup inner chooses nestloop + parameterized index scan" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // Small outer (branches, 1 row... use tellers-like 10 rows) joined
    // to accounts on aid = tid-ish: outer small, inner PK lookup.
    const tellers_rel = try fakeRelation(a, 16386, "pgbench_tellers", &.{ "tid", "bid", "tbalance" }, 1, 10);
    const tellers = RangeTblEntry{ .rel = tellers_rel, .alias = "pgbench_tellers" };
    const acc = try accountsRte(a);
    const qual = try opExpr(a, .eq, try varExpr(a, 2, 1), try varExpr(a, 1, 1)); // accounts.aid = tellers.tid
    const tlist = [_]pn.TargetEntry{.{ .expr = try varExpr(a, 2, 3), .resno = 1 }};
    const q = Query{ .range_table = &.{ tellers, acc }, .target_list = &tlist, .quals = &.{qual} };
    const plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .nest_loop);
    try testing.expect(plan.nest_loop.inner.* == .index_scan);
    try testing.expectEqual(@as(usize, 1), plan.nest_loop.inner.index_scan.indexquals.len);
    // Index qual expr is the outer Var.
    const iq = plan.nest_loop.inner.index_scan.indexquals[0];
    try testing.expect(iq.expr.* == .var_ and iq.expr.var_.varno == 1);
}

test "aggregate sum over accounts: HashAgg over SeqScan; group by bid" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rte = try accountsRte(a);
    const sum_arg = try varExpr(a, 1, 3);
    const agg = try a.create(Expr);
    agg.* = .{ .aggref = .{ .aggname = "sum", .result_type = 20, .args = &.{sum_arg} } };
    const tlist = [_]pn.TargetEntry{.{ .expr = agg, .resno = 1 }};
    var q = Query{ .range_table = &.{rte}, .target_list = &tlist };
    var plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .agg);
    try testing.expectEqual(@as(f64, 1), plan.baseConst().plan_rows);
    try testing.expect(plan.agg.subplan.* == .seq_scan);

    // GROUP BY bid
    const tlist2 = [_]pn.TargetEntry{
        .{ .expr = try varExpr(a, 1, 2), .resno = 1 },
        .{ .expr = agg, .resno = 2 },
    };
    q = Query{ .range_table = &.{rte}, .target_list = &tlist2, .group_clause = &.{.{ .expr = try varExpr(a, 1, 2) }} };
    plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .agg);
    try testing.expectEqual(@as(usize, 1), plan.agg.group_keys.len);
    const text = try explainPlan(a, &q, plan);
    try testing.expect(std.mem.indexOf(u8, text, "Group Key: bid") != null);
}

test "sort + limit shape and EXPLAIN snapshot" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rte = try accountsRte(a);
    const qual = try opExpr(a, .gt, try varExpr(a, 1, 3), try constExpr(a, 100));
    const tlist = [_]pn.TargetEntry{.{ .expr = try varExpr(a, 1, 1), .resno = 1 }};
    const q = Query{
        .range_table = &.{rte},
        .target_list = &tlist,
        .quals = &.{qual},
        .sort_clause = &.{.{ .expr = try varExpr(a, 1, 3), .descending = true }},
        .limit_count = 10,
    };
    const plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .limit);
    try testing.expect(plan.limit.subplan.* == .sort);
    try testing.expect(plan.limit.subplan.sort.subplan.* == .seq_scan);
    try testing.expectEqual(@as(f64, 10), plan.baseConst().plan_rows);
    const text = try explainPlan(a, &q, plan);
    std.debug.print("\n{s}", .{text});
    try testing.expect(std.mem.startsWith(u8, text, "Limit  (cost="));
    try testing.expect(std.mem.indexOf(u8, text, "Sort Key: abalance DESC") != null);
    try testing.expect(std.mem.indexOf(u8, text, "Filter: (abalance > 100)") != null);
}

test "UPDATE by PK: ModifyTable over IndexScan; INSERT VALUES" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rte = try accountsRte(a);
    const qual = try opExpr(a, .eq, try varExpr(a, 1, 1), try constExpr(a, 5));
    const tlist = [_]pn.TargetEntry{.{ .expr = try varExpr(a, 1, 3), .resno = 1 }};
    var q = Query{ .command = .update, .range_table = &.{rte}, .target_list = &tlist, .quals = &.{qual}, .result_relation = 1 };
    var plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .modify_table);
    try testing.expect(plan.modify_table.operation == .update);
    try testing.expect(plan.modify_table.subplan.* == .index_scan);

    const row = [_]*Expr{ try constExpr(a, 1), try constExpr(a, 2) };
    q = Query{ .command = .insert, .range_table = &.{rte}, .result_relation = 1, .values = &.{&row} };
    plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .modify_table);
    try testing.expect(plan.modify_table.subplan.* == .values_scan);
}

test "three-way join DP completes with sane shape" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const acc = try accountsRte(a);
    const br = try branchesRte(a);
    const tellers_rel = try fakeRelation(a, 16386, "pgbench_tellers", &.{ "tid", "bid", "tbalance" }, 1, 10);
    const tellers = RangeTblEntry{ .rel = tellers_rel, .alias = "pgbench_tellers" };
    const q1 = try opExpr(a, .eq, try varExpr(a, 1, 2), try varExpr(a, 2, 1)); // acc.bid=br.bid
    const q2 = try opExpr(a, .eq, try varExpr(a, 3, 2), try varExpr(a, 2, 1)); // tellers.bid=br.bid
    const tlist = [_]pn.TargetEntry{.{ .expr = try varExpr(a, 1, 3), .resno = 1 }};
    const q = Query{ .range_table = &.{ acc, br, tellers }, .target_list = &tlist, .quals = &.{ q1, q2 } };
    const plan = try planQuery(a, &q, .{});
    try testing.expect(plan.* == .hash_join or plan.* == .nest_loop or plan.* == .merge_join);
    const text = try explainPlan(a, &q, plan);
    std.debug.print("\n{s}", .{text});
}
