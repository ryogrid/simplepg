//! Parse analysis (design/04 section 3): port of the relevant parts of
//! PostgreSQL src/backend/parser/analyze.c, parse_clause.c,
//! parse_expr.c, parse_target.c, parse_relation.c, parse_type.c,
//! parse_coerce.c, parse_oper.c, parse_func.c, parse_agg.c.
//!
//! Input is a raw parse tree (nodes/parsenodes.zig); output is an
//! analyzed primnodes.Query (or a resolved DDL/utility statement) with
//! RangeTblEntries, resolved Vars, and fully typed expression trees.
//! Name resolution goes through the CatalogProvider vtable below; the
//! coordinator supplies real catalog access, tests use a fake provider.
//! Operator/function/type resolution for the built-in set is compiled
//! in (design/04 section 3 assumption), with the provider consulted as
//! a fallback for catalog-defined objects.
//!
//! All output nodes are allocated in the caller-supplied arena (the
//! per-query context) and never freed individually. Errors are raised
//! through utils/error/elog.zig with PostgreSQL SQLSTATEs and message
//! wording (42P01 undefined table, 42703 undefined column, 42883
//! undefined function/operator, 42804 datatype mismatch, ...).

const std = @import("std");
const Allocator = std.mem.Allocator;
const parsenodes = @import("../nodes/parsenodes.zig");
const prim = @import("../nodes/primnodes.zig");
const types = @import("../utils/adt/types.zig");
const Datum = @import("../utils/adt/datum.zig").Datum;
const elog = @import("../utils/error/elog.zig");

const Node = parsenodes.Node;
pub const Oid = types.Oid;
const InvalidOid = prim.InvalidOid;
const UNKNOWNOID = prim.UNKNOWNOID;
const PgError = elog.PgError;

// ---------------------------------------------------------------------
// Catalog provider interface (coordinator implements this)
// ---------------------------------------------------------------------

/// A relation as seen by analysis: identity plus visible columns.
/// `columns` uses primnodes.ColumnInfo (name/type_oid/typmod/attnum/
/// not_null/attisdropped); attnum is the real attribute number.
pub const RelationInfo = struct {
    oid: Oid,
    name: []const u8,
    namespace_oid: Oid = 0,
    relkind: u8 = 'r',
    columns: []const prim.ColumnInfo = &.{},
};

pub const FunctionInfo = struct {
    oid: Oid,
    name: []const u8,
    argtypes: []const Oid = &.{},
    rettype: Oid,
    is_agg: bool = false,
};

pub const OperatorInfo = struct {
    oid: Oid,
    name: []const u8,
    lefttype: Oid = InvalidOid, // InvalidOid = unary prefix
    righttype: Oid,
    resulttype: Oid,
};

/// Vtable the coordinator implements over the real catalogs/relcache.
/// All lookups return null for "does not exist" (analysis raises the
/// PostgreSQL error). Returned slices must outlive the analysis (they
/// are referenced, not copied, except names copied into the arena
/// where noted). Search-path semantics are the provider's job:
/// lookup_relation(null, name) searches search_path (pg_catalog
/// implicitly first); lookup_relation(schema, name) is exact.
pub const CatalogProvider = struct {
    ctx: *anyopaque,
    lookup_relation: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8) ?RelationInfo,
    lookup_type: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8) ?Oid,
    lookup_function: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8, argtypes: []const Oid) ?FunctionInfo,
    lookup_operator: *const fn (ctx: *anyopaque, name: []const u8, lefttype: Oid, righttype: Oid) ?OperatorInfo,
};

// ---------------------------------------------------------------------
// Analyzed statement output
// ---------------------------------------------------------------------

pub const ResolvedColumn = struct {
    name: []const u8,
    type_oid: Oid,
    typmod: i32 = -1,
    not_null: bool = false,
    primary_key: bool = false,
    unique: bool = false,
    /// Analyzed DEFAULT expression (coerced to the column type).
    default_expr: ?*prim.Expr = null,
    /// Analyzed CHECK expression (boolean), if written inline.
    check_expr: ?*prim.Expr = null,
};

pub const ResolvedConstraint = struct {
    contype: parsenodes.Constraint.Type,
    conname: ?[]const u8 = null,
    keys: []const []const u8 = &.{},
    check_expr: ?*prim.Expr = null,
};

pub const CreateTableStmt = struct {
    schema: ?[]const u8 = null,
    relname: []const u8,
    columns: []const ResolvedColumn,
    constraints: []const ResolvedConstraint = &.{},
    if_not_exists: bool = false,
    temp: bool = false,
    unlogged: bool = false,
    options: []const *Node = &.{}, // raw DefElem list (fillfactor, ...)
};

pub const CreateIndexStmt = struct {
    idxname: ?[]const u8 = null,
    relid: Oid,
    relname: []const u8,
    /// Key attribute numbers (0 where the key is an expression).
    attnos: []const i16,
    /// Analyzed key expressions (null where the key is a plain column).
    exprs: []const ?*prim.Expr,
    unique: bool = false,
    if_not_exists: bool = false,
    where_clause: ?*prim.Expr = null,
};

pub const AlterTableStmt = struct {
    relid: Oid,
    relname: []const u8,
    cmds: []const Cmd,
    pub const Cmd = struct {
        subtype: parsenodes.AlterTableCmd.Subtype,
        constraint: ?ResolvedConstraint = null,
        column: ?ResolvedColumn = null, // ADD COLUMN
        name: ?[]const u8 = null, // DROP COLUMN
        if_exists: bool = false,
    };
};

pub const DropStmt = struct {
    objects: []const Object,
    if_exists: bool = false,
    remove_type: parsenodes.DropStmt.ObjectType = .table,
    pub const Object = struct {
        schema: ?[]const u8 = null,
        name: []const u8,
        /// Resolved OID, InvalidOid if it does not exist (only possible
        /// with if_exists; otherwise analysis raises 42P01).
        oid: Oid = InvalidOid,
    };
};

pub const CopyStmt = struct {
    relid: Oid,
    relname: []const u8,
    /// Target attribute numbers in COPY order (all columns if no list).
    attnos: []const i16,
    is_from: bool,
    filename: ?[]const u8 = null,
    options: []const *Node = &.{}, // raw DefElem list (freeze, format, ...)
};

/// Result of analysis. DML/SELECT produce a primnodes.Query; DDL is
/// resolved to the structs above; remaining utility statements
/// (BEGIN/COMMIT/ROLLBACK, CREATE DATABASE, VACUUM, TRUNCATE with
/// resolved OIDs in `truncate_relids`, SET/SHOW, EXPLAIN) pass through
/// as the raw node for the utility dispatcher.
pub const AnalyzedStmt = union(enum) {
    query: *prim.Query,
    create_table: *CreateTableStmt,
    create_index: *CreateIndexStmt,
    alter_table: *AlterTableStmt,
    drop_stmt: *DropStmt,
    copy_stmt: *CopyStmt,
    explain: *ExplainStmt,
    utility: *Node,
};

pub const ExplainStmt = struct {
    inner: AnalyzedStmt,
    options: []const *Node = &.{},
};

pub const AnalyzeResult = struct {
    stmt: AnalyzedStmt,
    /// Final parameter types, indexed by $n-1: declared types where
    /// given, otherwise inferred from context (UNKNOWNOID if never
    /// constrained). Length = highest parameter number seen.
    param_types: []const Oid,
};

/// Analyze one raw statement. `param_types` are the declared $n types
/// (extended protocol), or null to infer all of them.
pub fn analyze(
    arena: Allocator,
    provider: CatalogProvider,
    stmt: *Node,
    param_types: ?[]const Oid,
) PgError!AnalyzeResult {
    var az = Analyzer{
        .arena = arena,
        .provider = provider,
        .declared_params = param_types,
    };
    const out = try az.analyzeStmt(stmt);
    return .{ .stmt = out, .param_types = try az.finalParamTypes() };
}

// ---------------------------------------------------------------------
// Analyzer state
// ---------------------------------------------------------------------

const Level = struct {
    rtable: std.ArrayList(*prim.RangeTblEntry) = .empty,
    /// rtable indices visible for unqualified column references, in
    /// FROM order (the namespace). The DML result relation is added
    /// here too when it is scanned (UPDATE/DELETE/RETURNING).
    namespace: std.ArrayList(u32) = .empty,
    has_aggs: bool = false,
    has_sub_links: bool = false,
    /// Set while transforming WHERE/ON/GROUP BY: aggregates illegal.
    agg_forbidden: ?[]const u8 = null,
    /// Nesting depth of aggregate arguments (nested aggs illegal).
    agg_depth: u32 = 0,
};

const Analyzer = struct {
    arena: Allocator,
    provider: CatalogProvider,
    declared_params: ?[]const Oid,
    levels: std.ArrayList(*Level) = .empty,
    /// Inferred parameter types by $n-1 (UNKNOWNOID = unconstrained),
    /// plus every Param node created so late inference can patch them.
    inferred_params: std.ArrayList(Oid) = .empty,
    param_nodes: std.ArrayList(*prim.Param) = .empty,

    // -- allocation helpers -------------------------------------------
    fn create(self: *Analyzer, comptime T: type, value: T) PgError!*T {
        const p = try self.arena.create(T);
        p.* = value;
        return p;
    }
    fn expr(self: *Analyzer, e: prim.Expr) PgError!*prim.Expr {
        return self.create(prim.Expr, e);
    }
    fn dupe(self: *Analyzer, comptime T: type, items: []const T) PgError![]T {
        return self.arena.dupe(T, items);
    }
    fn list(self: *Analyzer, comptime T: type, items: []const T) PgError![]T {
        return self.dupe(T, items);
    }

    // -- type classification ------------------------------------------
    fn isNumeric(oid: Oid) bool {
        return switch (oid) {
            types.INT2OID, types.INT4OID, types.INT8OID, types.FLOAT4OID, types.FLOAT8OID, types.OIDOID,
            types.REGCLASSOID, types.REGPROCOID, types.REGTYPEOID, types.REGNAMESPACEOID => true,
            else => false,
        };
    }
    fn isInteger(oid: Oid) bool {
        return switch (oid) {
            types.INT2OID, types.INT4OID, types.INT8OID, types.OIDOID,
            types.REGCLASSOID, types.REGPROCOID, types.REGTYPEOID, types.REGNAMESPACEOID => true,
            else => false,
        };
    }
    fn isOidFamily(oid: Oid) bool {
        return oid == types.OIDOID or types.isRegOidType(oid);
    }
    fn isTextFamily(oid: Oid) bool {
        return switch (oid) {
            types.TEXTOID, types.VARCHAROID, types.BPCHAROID, types.NAMEOID, types.CHAROID => true,
            else => false,
        };
    }
    /// Numeric tower rank: int2 < int4 < oid < int8 < float4 < float8.
    fn numericRank(oid: Oid) u8 {
        return switch (oid) {
            types.INT2OID => 1,
            types.INT4OID => 2,
            types.OIDOID, types.REGCLASSOID, types.REGPROCOID, types.REGTYPEOID, types.REGNAMESPACEOID => 3,
            types.INT8OID => 4,
            types.FLOAT4OID => 5,
            types.FLOAT8OID => 6,
            else => 0,
        };
    }
    fn typeName(oid: Oid) []const u8 {
        // PostgreSQL format_type spelling for error messages.
        return switch (oid) {
            UNKNOWNOID => "unknown",
            types.BOOLOID => "boolean",
            types.INT2OID => "smallint",
            types.INT4OID => "integer",
            types.INT8OID => "bigint",
            types.FLOAT4OID => "real",
            types.FLOAT8OID => "double precision",
            types.TEXTOID => "text",
            types.VARCHAROID => "character varying",
            types.BPCHAROID => "character",
            types.NAMEOID => "name",
            types.CHAROID => "\"char\"",
            types.OIDOID => "oid",
            types.REGCLASSOID => "regclass",
            types.REGPROCOID => "regproc",
            types.REGTYPEOID => "regtype",
            types.REGNAMESPACEOID => "regnamespace",
            types.TIMESTAMPOID => "timestamp without time zone",
            types.TIMESTAMPTZOID => "timestamp with time zone",
            else => "unknown",
        };
    }
    /// Internal pg_type name (cast function name).
    fn internalTypeName(oid: Oid) []const u8 {
        if (types.lookup(oid)) |t| return t.name;
        return "unknown";
    }

    /// Preferred common type of two types, or InvalidOid if none
    /// (PostgreSQL select_common_type, reduced to the v1 type set).
    fn commonType(a: Oid, b: Oid) Oid {
        if (a == b) return a;
        if (a == UNKNOWNOID) return b;
        if (b == UNKNOWNOID) return a;
        if (isNumeric(a) and isNumeric(b)) {
            // oid mixes with integers as int8 (PostgreSQL has no
            // oid/int4 operator; int8 is the meeting point).
            if (isOidFamily(a) or isOidFamily(b)) {
                const other = if (isOidFamily(a)) b else a;
                // oid = regclass and friends: oideq on plain OIDs.
                if (isOidFamily(other)) return types.OIDOID;
                return if (isInteger(other)) types.INT8OID else other;
            }
            return if (numericRank(a) >= numericRank(b)) a else b;
        }
        if (isTextFamily(a) and isTextFamily(b)) return types.TEXTOID;
        if ((a == types.TIMESTAMPOID and b == types.TIMESTAMPTZOID) or
            (a == types.TIMESTAMPTZOID and b == types.TIMESTAMPOID))
            return types.TIMESTAMPTZOID;
        return InvalidOid;
    }

    // -- constants ------------------------------------------------------
    fn makeConst(self: *Analyzer, oid: Oid, typmod: i32, value: Datum) PgError!*prim.Expr {
        return self.expr(.{ .const_ = try self.create(prim.Const, .{
            .consttype = oid,
            .consttypmod = typmod,
            .constvalue = value,
        }) });
    }
    fn nullConst(self: *Analyzer, oid: Oid) PgError!*prim.Expr {
        return self.makeConst(oid, -1, Datum.null_datum);
    }

    /// regclassin/regtypein/regprocin: a numeric string is the OID
    /// itself; otherwise a (possibly schema-qualified, possibly quoted)
    /// name resolved through the catalog provider. Errors carry
    /// PostgreSQL SQLSTATEs: 42P01 relation, 42704 type, 42883 function.
    pub fn resolveRegInput(self: *Analyzer, target: Oid, s: []const u8) PgError!Oid {
        if (types.regOidLiteral(s)) |oid| return oid;
        const buf = try self.arena.alloc(u8, s.len + 1);
        const qn = types.parseQualifiedName(buf, s) catch
            return elog.ereportError(elog.Sqlstate.invalid_text_representation, "invalid input syntax for type {s}: \"{s}\"", .{ typeName(target), s });
        switch (target) {
            types.REGCLASSOID => {
                const rel = self.provider.lookup_relation(self.provider.ctx, qn.schema, qn.name) orelse
                    return elog.ereportError(elog.Sqlstate.undefined_table, "relation \"{s}\" does not exist", .{qn.name});
                return rel.oid;
            },
            types.REGTYPEOID => {
                // Type names may be display spellings (integer, ...);
                // the provider maps aliases. Schema is ignored in v1
                // (all seeded types are pg_catalog).
                return self.provider.lookup_type(self.provider.ctx, qn.schema, qn.name) orelse
                    return elog.ereportError(elog.makeSqlstate("42704"), "type \"{s}\" does not exist", .{qn.name});
            },
            types.REGPROCOID => {
                const fninfo = self.provider.lookup_function(self.provider.ctx, qn.schema, qn.name, &.{}) orelse
                    return elog.ereportError(elog.Sqlstate.undefined_function, "function \"{s}\" does not exist", .{qn.name});
                return fninfo.oid;
            },
            types.REGNAMESPACEOID => {
                // Seeded schemas only (no CREATE SCHEMA in v1).
                const known = .{
                    .{ "pg_catalog", @as(Oid, 11) },
                    .{ "pg_toast", @as(Oid, 99) },
                    .{ "public", @as(Oid, 2200) },
                    .{ "information_schema", @as(Oid, 16384) },
                };
                inline for (known) |e| {
                    if (std.mem.eql(u8, qn.name, e[0])) return e[1];
                }
                return elog.ereportError(elog.makeSqlstate("3F000"), "schema \"{s}\" does not exist", .{qn.name});
            },
            else => unreachable,
        }
    }

    /// Parse an unknown-type string literal as `target` (typmod applied),
    /// as PostgreSQL does via the type input function. Errors carry the
    /// input function's SQLSTATE/message.
    fn unknownConstToType(self: *Analyzer, s: []const u8, target: Oid, typmod: i32) PgError!*prim.Expr {
        if (types.isRegOidType(target))
            return self.makeConst(target, -1, Datum.fromInt(try self.resolveRegInput(target, s)));
        // Bytes payload must live in the arena. bpchar input pads to the
        // declared length, so size for the typmod length too (e.g. ''
        // into char(200) pads to 200 bytes).
        const need = @max(s.len, if (typmod > 4) @as(usize, @intCast(typmod - 4)) else 0);
        const buf = try self.arena.alloc(u8, @max(need, 64) + 64);
        const d = types.input(target, s, typmod, buf) catch |err| {
            var ebuf: [512]u8 = undefined;
            const msg = types.inputErrorMessage(&ebuf, err, target, s, typmod);
            const code = switch (err) {
                error.InvalidInputSyntax => elog.Sqlstate.invalid_text_representation,
                error.NumericOutOfRange => elog.Sqlstate.numeric_value_out_of_range,
                error.StringTooLong => elog.Sqlstate.string_data_right_truncation,
                error.DatetimeOutOfRange => elog.Sqlstate.datetime_field_overflow,
                error.UnsupportedType => elog.makeSqlstate("42704"),
            };
            return elog.ereportError(code, "{s}", .{msg});
        };
        // Re-home bytes into an exact arena slice.
        const value = if (d == .bytes) Datum.fromBytes(try self.dupe(u8, d.bytes)) else d;
        return self.makeConst(target, typmod, value);
    }

    // -- parameters -----------------------------------------------------
    fn paramType(self: *Analyzer, number: i32) Oid {
        if (self.declared_params) |dp| {
            if (number >= 1 and number <= dp.len and dp[@intCast(number - 1)] != InvalidOid)
                return dp[@intCast(number - 1)];
        }
        if (number >= 1 and number <= self.inferred_params.items.len)
            return self.inferred_params.items[@intCast(number - 1)];
        return UNKNOWNOID;
    }
    fn makeParam(self: *Analyzer, number: i32) PgError!*prim.Expr {
        if (number < 1)
            return elog.ereportError(elog.Sqlstate.syntax_error, "invalid parameter number: {d}", .{number});
        while (self.inferred_params.items.len < number)
            try self.inferred_params.append(self.arena, UNKNOWNOID);
        const p = try self.create(prim.Param, .{
            .paramid = number,
            .paramtype = self.paramType(number),
        });
        try self.param_nodes.append(self.arena, p);
        return self.expr(.{ .param = p });
    }
    /// Record a deduced parameter type; patch all Param nodes for $n.
    fn inferParamType(self: *Analyzer, number: i32, oid: Oid) PgError!void {
        if (oid == UNKNOWNOID or oid == InvalidOid) return;
        while (self.inferred_params.items.len < number)
            try self.inferred_params.append(self.arena, UNKNOWNOID);
        const cur = self.paramType(number);
        if (cur != UNKNOWNOID and cur != oid) {
            // Widen within the numeric tower / text family if possible.
            const common = commonType(cur, oid);
            if (common == InvalidOid)
                return elog.ereportError(elog.makeSqlstate("42P08"), "inconsistent types deduced for parameter ${d}", .{number});
            if (common == cur) return;
            self.inferred_params.items[@intCast(number - 1)] = common;
        } else {
            self.inferred_params.items[@intCast(number - 1)] = oid;
        }
        const final = self.inferred_params.items[@intCast(number - 1)];
        for (self.param_nodes.items) |p| {
            if (p.paramid == number) p.paramtype = final;
        }
    }
    fn finalParamTypes(self: *Analyzer) PgError![]const Oid {
        var n = self.inferred_params.items.len;
        if (self.declared_params) |dp| n = @max(n, dp.len);
        const out = try self.arena.alloc(Oid, n);
        for (out, 0..) |*o, i| o.* = self.paramType(@intCast(i + 1));
        return out;
    }

    // -- coercion -------------------------------------------------------
    const CoerceContext = enum { implicit, assignment, explicit };

    /// Coerce `e` to `target` (typmod), PostgreSQL coerce_to_target_type
    /// reduced to the v1 cast graph. Unknown literals are parsed;
    /// parameters deduce their type; text-family and integer-widening
    /// conversions relabel; other conversions become cast FuncExprs or
    /// CoerceViaIO (explicit context only, as in PostgreSQL).
    fn coerce(self: *Analyzer, e: *prim.Expr, target: Oid, typmod: i32, ctx: CoerceContext) PgError!*prim.Expr {
        const src = prim.exprType(e);
        if (src == target) {
            if (typmod >= 0 and prim.exprTypmod(e) != typmod and
                (target == types.VARCHAROID or target == types.BPCHAROID))
                return self.applyTypmod(e, target, typmod);
            return e;
        }
        if (src == UNKNOWNOID) {
            if (e.* == .const_ and !e.const_.constvalue.isNull())
                return self.unknownConstToType(e.const_.constvalue.bytes, target, typmod);
            if (e.* == .param) {
                try self.inferParamType(e.param.paramid, target);
                e.param.paramtypmod = typmod;
                return e;
            }
            // NULL or a compound unknown (CASE of unknowns): relabel.
            if (e.* == .const_) {
                e.const_.consttype = target;
                e.const_.consttypmod = typmod;
                return e;
            }
            return self.expr(.{ .relabel_type = try self.create(prim.RelabelType, .{
                .arg = e,
                .resulttype = target,
                .resulttypmod = typmod,
            }) });
        }
        // Integer widening / oid: same Datum carrier, relabel.
        if (isInteger(src) and isInteger(target) and numericRank(target) >= numericRank(src) and
            !(isOidFamily(src) and target != types.INT8OID and !isOidFamily(target)))
        {
            return self.relabel(e, target, typmod);
        }
        // Text family: relabel, applying typmod for varchar/bpchar.
        if (isTextFamily(src) and isTextFamily(target)) {
            const r = try self.relabel(e, target, typmod);
            if (typmod >= 0 and (target == types.VARCHAROID or target == types.BPCHAROID))
                return self.applyTypmod(r, target, typmod);
            return r;
        }
        // int -> float, float4 -> float8: cast function.
        if (isNumeric(src) and isNumeric(target)) {
            if (e.* == .const_ and !e.const_.constvalue.isNull())
                return self.foldNumericConst(e, target);
            return self.castFunc(e, target, typmod);
        }
        // timestamp <-> timestamptz: cast function (zone conversion).
        if ((src == types.TIMESTAMPOID and target == types.TIMESTAMPTZOID) or
            (src == types.TIMESTAMPTZOID and target == types.TIMESTAMPOID))
            return self.castFunc(e, target, typmod);
        // bool -> text and anything -> text in explicit context: via IO.
        // Assignment context allows IO coercion only from unknown
        // (handled above), matching PostgreSQL.
        if (ctx == .explicit) {
            return self.expr(.{ .coerce_via_io = try self.create(prim.CoerceViaIO, .{
                .arg = e,
                .resulttype = target,
                .resulttypmod = typmod,
            }) });
        }
        return self.cannotCoerce(src, target, ctx);
    }

    fn cannotCoerce(self: *Analyzer, src: Oid, target: Oid, ctx: CoerceContext) PgError {
        _ = self;
        return switch (ctx) {
            .assignment => elog.ereportError(elog.Sqlstate.datatype_mismatch, "column is of type {s} but expression is of type {s}", .{ typeName(target), typeName(src) }),
            .explicit => elog.ereportError(elog.makeSqlstate("42846"), "cannot cast type {s} to {s}", .{ typeName(src), typeName(target) }),
            .implicit => elog.ereportError(elog.Sqlstate.datatype_mismatch, "argument of type {s} cannot be coerced to type {s}", .{ typeName(src), typeName(target) }),
        };
    }

    fn relabel(self: *Analyzer, e: *prim.Expr, target: Oid, typmod: i32) PgError!*prim.Expr {
        if (e.* == .const_) {
            e.const_.consttype = target;
            e.const_.consttypmod = typmod;
            return e;
        }
        return self.expr(.{ .relabel_type = try self.create(prim.RelabelType, .{
            .arg = e,
            .resulttype = target,
            .resulttypmod = typmod,
        }) });
    }

    fn castFunc(self: *Analyzer, e: *prim.Expr, target: Oid, typmod: i32) PgError!*prim.Expr {
        return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
            .funcname = internalTypeName(target),
            .args = try self.list(*prim.Expr, &.{e}),
            .argtypes = try self.list(Oid, &.{prim.exprType(e)}),
            .resulttype = target,
            .resulttypmod = typmod,
        }) });
    }

    /// varchar/bpchar length enforcement: PostgreSQL calls the type's
    /// typmod function; represented as a cast FuncExpr to the same type
    /// with the typmod set (executor applies bpcharApplyTypmod).
    fn applyTypmod(self: *Analyzer, e: *prim.Expr, target: Oid, typmod: i32) PgError!*prim.Expr {
        if (e.* == .const_ and !e.const_.constvalue.isNull()) {
            const buf = try self.arena.alloc(u8, @max(e.const_.constvalue.bytes.len, @as(usize, @intCast(@max(typmod, 0)))) + 64);
            const out = types.bpcharApplyTypmod(buf, e.const_.constvalue.bytes, typmod, target == types.BPCHAROID) catch
                return elog.ereportError(elog.Sqlstate.string_data_right_truncation, "value too long for type {s}({d})", .{ typeName(target), typmod - 4 });
            e.const_.constvalue = Datum.fromBytes(try self.dupe(u8, out));
            e.const_.consttype = target;
            e.const_.consttypmod = typmod;
            return e;
        }
        return self.castFunc(e, target, typmod);
    }

    fn foldNumericConst(self: *Analyzer, e: *prim.Expr, target: Oid) PgError!*prim.Expr {
        const v = e.const_.constvalue;
        const out: Datum = switch (target) {
            types.INT2OID, types.INT4OID, types.INT8OID, types.OIDOID => blk: {
                const iv: i64 = switch (v) {
                    .int => |i| i,
                    .float => |f| blk2: {
                        if (std.math.isNan(f) or f > 9.223372036854776e18 or f < -9.223372036854776e18)
                            return elog.ereportError(elog.Sqlstate.numeric_value_out_of_range, "value out of range for type {s}", .{typeName(target)});
                        break :blk2 @intFromFloat(@round(f));
                    },
                    else => unreachable,
                };
                const range: struct { lo: i64, hi: i64 } = switch (target) {
                    types.INT2OID => .{ .lo = std.math.minInt(i16), .hi = std.math.maxInt(i16) },
                    types.INT4OID => .{ .lo = std.math.minInt(i32), .hi = std.math.maxInt(i32) },
                    types.OIDOID => .{ .lo = 0, .hi = std.math.maxInt(u32) },
                    else => .{ .lo = std.math.minInt(i64), .hi = std.math.maxInt(i64) },
                };
                if (iv < range.lo or iv > range.hi)
                    return elog.ereportError(elog.Sqlstate.numeric_value_out_of_range, "value \"{d}\" is out of range for type {s}", .{ iv, typeName(target) });
                break :blk Datum.fromInt(iv);
            },
            types.FLOAT4OID => Datum.fromFloat(@as(f32, @floatCast(switch (v) {
                .int => |i| @as(f64, @floatFromInt(i)),
                .float => |f| f,
                else => unreachable,
            }))),
            types.FLOAT8OID => Datum.fromFloat(switch (v) {
                .int => |i| @as(f64, @floatFromInt(i)),
                .float => |f| f,
                else => unreachable,
            }),
            else => unreachable,
        };
        return self.makeConst(target, -1, out);
    }

    /// Coerce to boolean for WHERE/HAVING/ON/CHECK (PostgreSQL
    /// coerce_to_boolean).
    fn coerceToBool(self: *Analyzer, e: *prim.Expr, clause: []const u8) PgError!*prim.Expr {
        const t = prim.exprType(e);
        if (t == types.BOOLOID) return e;
        if (t == UNKNOWNOID) return self.coerce(e, types.BOOLOID, -1, .implicit);
        return elog.ereportError(elog.Sqlstate.datatype_mismatch, "argument of {s} must be type boolean, not type {s}", .{ clause, typeName(t) });
    }

    // -- levels / range table -------------------------------------------
    fn pushLevel(self: *Analyzer) PgError!*Level {
        const lvl = try self.create(Level, .{});
        try self.levels.append(self.arena, lvl);
        return lvl;
    }
    fn popLevel(self: *Analyzer) void {
        _ = self.levels.pop();
    }
    fn curLevel(self: *Analyzer) *Level {
        return self.levels.items[self.levels.items.len - 1];
    }
    fn addRTE(self: *Analyzer, lvl: *Level, rte: *prim.RangeTblEntry, in_namespace: bool) PgError!u32 {
        try lvl.rtable.append(self.arena, rte);
        const idx: u32 = @intCast(lvl.rtable.items.len);
        if (in_namespace) try lvl.namespace.append(self.arena, idx);
        return idx;
    }

    fn lookupRelation(self: *Analyzer, rv: *parsenodes.RangeVar) PgError!RelationInfo {
        return self.provider.lookup_relation(self.provider.ctx, rv.schemaname, rv.relname) orelse
            return elog.ereportError(elog.Sqlstate.undefined_table, "relation \"{s}\" does not exist", .{rv.relname});
    }

    /// Add a RangeVar to the level (PostgreSQL addRangeTableEntry).
    /// Alias column names rename the eref columns.
    fn addRangeVar(self: *Analyzer, lvl: *Level, rv: *parsenodes.RangeVar, in_namespace: bool) PgError!u32 {
        const rel = try self.lookupRelation(rv);
        var cols = try self.dupe(prim.ColumnInfo, rel.columns);
        if (rv.alias) |alias| {
            if (alias.colnames.len > cols.len)
                return elog.ereportError(elog.makeSqlstate("42P10"), "table \"{s}\" has {d} columns available but {d} columns specified", .{ rv.relname, cols.len, alias.colnames.len });
            for (alias.colnames, 0..) |cn, i| cols[i].name = cn;
        }
        const rte = try self.create(prim.RangeTblEntry, .{
            .kind = .relation,
            .relid = rel.oid,
            .relkind = rel.relkind,
            .aliasname = if (rv.alias) |a| a.aliasname else rv.relname,
            .columns = cols,
            .in_from_cl = in_namespace,
        });
        return self.addRTE(lvl, rte, in_namespace);
    }

    /// Transform a FROM item into a join tree (PostgreSQL
    /// transformFromClauseItem).
    fn transformFromItem(self: *Analyzer, lvl: *Level, node: *Node) PgError!*prim.JoinTree {
        switch (node.*) {
            .range_var => |rv| {
                const idx = try self.addRangeVar(lvl, rv, true);
                return self.create(prim.JoinTree, .{ .range_tbl_ref = idx });
            },
            .range_subselect => |rs| {
                if (rs.alias == null)
                    return elog.ereportError(elog.Sqlstate.syntax_error, "subquery in FROM must have an alias", .{});
                const sub = try self.analyzeSelect(rs.subquery);
                var cols = std.ArrayList(prim.ColumnInfo).empty;
                for (sub.target_list) |te| {
                    if (te.resjunk) continue;
                    try cols.append(self.arena, .{
                        .name = te.resname orelse "?column?",
                        .type_oid = prim.exprType(te.expr),
                        .typmod = prim.exprTypmod(te.expr),
                        .attnum = te.resno,
                    });
                }
                const alias = rs.alias.?;
                if (alias.colnames.len > cols.items.len)
                    return elog.ereportError(elog.makeSqlstate("42P10"), "subquery \"{s}\" has {d} columns available but {d} columns specified", .{ alias.aliasname, cols.items.len, alias.colnames.len });
                for (alias.colnames, 0..) |cn, i| cols.items[i].name = cn;
                const rte = try self.create(prim.RangeTblEntry, .{
                    .kind = .subquery,
                    .aliasname = alias.aliasname,
                    .columns = try cols.toOwnedSlice(self.arena),
                    .subquery = sub,
                });
                const idx = try self.addRTE(lvl, rte, true);
                return self.create(prim.JoinTree, .{ .range_tbl_ref = idx });
            },
            .range_function => |rf| {
                // Only generate_series in v1 (psql \d publication
                // query). Args may reference outer levels (lateral
                // correlation); they are analyzed in this level so
                // outer vars get varlevelsup > 0.
                if (rf.func.* != .func_call)
                    return elog.ereportError(elog.Sqlstate.feature_not_supported, "unsupported FROM-clause function", .{});
                const fc = rf.func.func_call;
                const fname = fc.funcname[fc.funcname.len - 1];
                if (!std.mem.eql(u8, fname, "generate_series") or fc.args.len < 2 or fc.args.len > 3)
                    return elog.ereportError(elog.Sqlstate.feature_not_supported, "function {s} in FROM clause is not supported", .{fname});
                var fargs = std.ArrayList(*prim.Expr).empty;
                lvl.agg_forbidden = "FROM";
                for (fc.args) |a| try fargs.append(self.arena, try self.transformExpr(lvl, a, null));
                lvl.agg_forbidden = null;
                var coltype: Oid = types.INT4OID;
                for (fargs.items, 0..) |a, i| {
                    const at = prim.exprType(a);
                    if (at == types.INT8OID) coltype = types.INT8OID;
                    if (at == UNKNOWNOID)
                        fargs.items[i] = try self.coerce(a, types.INT4OID, -1, .implicit);
                }
                const aliasname = if (rf.alias) |a| a.aliasname else fname;
                var colname: []const u8 = fname;
                if (rf.alias) |a| {
                    if (a.colnames.len > 1)
                        return elog.ereportError(elog.makeSqlstate("42P10"), "function \"{s}\" has 1 column available but {d} columns specified", .{ fname, a.colnames.len });
                    if (a.colnames.len == 1) colname = a.colnames[0];
                }
                const cols = try self.arena.alloc(prim.ColumnInfo, 1);
                cols[0] = .{ .name = colname, .type_oid = coltype, .attnum = 1 };
                const rte = try self.create(prim.RangeTblEntry, .{
                    .kind = .function,
                    .aliasname = aliasname,
                    .columns = cols,
                    .func_name = fname,
                    .func_args = try fargs.toOwnedSlice(self.arena),
                });
                const idx = try self.addRTE(lvl, rte, true);
                return self.create(prim.JoinTree, .{ .range_tbl_ref = idx });
            },
            .join_expr => |je| {
                const larg = try self.transformFromItem(lvl, je.larg);
                const rarg = try self.transformFromItem(lvl, je.rarg);
                var quals: ?*prim.Expr = null;
                if (je.quals) |q| {
                    lvl.agg_forbidden = "JOIN/ON";
                    defer lvl.agg_forbidden = null;
                    quals = try self.coerceToBool(try self.transformExpr(lvl, q, null), "JOIN/ON");
                }
                if (je.using_clause.len > 0) {
                    // USING (a,b): equality quals on same-named columns.
                    // DEVIATION: output columns are not merged (both sides
                    // remain visible); unqualified reference to a USING
                    // column is ambiguous rather than merged.
                    for (je.using_clause) |colname| {
                        const lvar = try self.findColumnInTree(lvl, larg, colname) orelse
                            return elog.ereportError(elog.Sqlstate.undefined_column, "column \"{s}\" specified in USING clause does not exist in left table", .{colname});
                        const rvar = try self.findColumnInTree(lvl, rarg, colname) orelse
                            return elog.ereportError(elog.Sqlstate.undefined_column, "column \"{s}\" specified in USING clause does not exist in right table", .{colname});
                        const eq = try self.makeOpExpr("=", lvar, rvar);
                        quals = if (quals) |q| try self.makeBoolExpr(.and_op, &.{ q, eq }) else eq;
                    }
                }
                var rtindex: u32 = 0;
                if (je.alias) |alias| {
                    // Join RTE exposing all columns of both sides.
                    var cols = std.ArrayList(prim.ColumnInfo).empty;
                    try self.collectTreeColumns(lvl, larg, &cols);
                    try self.collectTreeColumns(lvl, rarg, &cols);
                    if (alias.colnames.len > cols.items.len)
                        return elog.ereportError(elog.makeSqlstate("42P10"), "table \"{s}\" has {d} columns available but {d} columns specified", .{ alias.aliasname, cols.items.len, alias.colnames.len });
                    for (alias.colnames, 0..) |cn, i| cols.items[i].name = cn;
                    const rte = try self.create(prim.RangeTblEntry, .{
                        .kind = .join,
                        .aliasname = alias.aliasname,
                        .columns = try cols.toOwnedSlice(self.arena),
                    });
                    rtindex = try self.addRTE(lvl, rte, true);
                }
                return self.create(prim.JoinTree, .{ .join_expr = try self.create(prim.JoinExpr, .{
                    .jointype = switch (je.jointype) {
                        .inner => .inner,
                        .left => .left,
                        .right => .right,
                        .full => .full,
                        .cross => .cross,
                    },
                    .larg = larg,
                    .rarg = rarg,
                    .quals = quals,
                    .rtindex = rtindex,
                    .aliasname = if (je.alias) |a| a.aliasname else null,
                }) });
            },
            else => return elog.ereportError(elog.Sqlstate.feature_not_supported, "unsupported FROM clause item", .{}),
        }
    }

    fn collectTreeColumns(self: *Analyzer, lvl: *Level, tree: *prim.JoinTree, out: *std.ArrayList(prim.ColumnInfo)) PgError!void {
        switch (tree.*) {
            .range_tbl_ref => |idx| try out.appendSlice(self.arena, lvl.rtable.items[idx - 1].columns),
            .join_expr => |je| {
                try self.collectTreeColumns(lvl, je.larg, out);
                try self.collectTreeColumns(lvl, je.rarg, out);
            },
            .from_expr => |fe| for (fe.fromlist) |item| try self.collectTreeColumns(lvl, item, out),
        }
    }

    fn findColumnInTree(self: *Analyzer, lvl: *Level, tree: *prim.JoinTree, colname: []const u8) PgError!?*prim.Expr {
        switch (tree.*) {
            .range_tbl_ref => |idx| {
                const rte = lvl.rtable.items[idx - 1];
                for (rte.columns) |col| {
                    if (!col.attisdropped and std.mem.eql(u8, col.name, colname))
                        return try self.makeVar(idx, col, 0);
                }
                return null;
            },
            .join_expr => |je| {
                if (try self.findColumnInTree(lvl, je.larg, colname)) |v| return v;
                return self.findColumnInTree(lvl, je.rarg, colname);
            },
            .from_expr => |fe| {
                for (fe.fromlist) |item| {
                    if (try self.findColumnInTree(lvl, item, colname)) |v| return v;
                }
                return null;
            },
        }
    }

    fn makeVar(self: *Analyzer, varno: u32, col: prim.ColumnInfo, level_sup: u32) PgError!*prim.Expr {
        return self.expr(.{ .var_ = try self.create(prim.Var, .{
            .varno = varno,
            .varattno = col.attnum,
            .vartype = col.type_oid,
            .vartypmod = col.typmod,
            .varlevelsup = level_sup,
        }) });
    }

    /// Resolve a ColumnRef (PostgreSQL scanRTEForColumn /
    /// scanNameSpaceForColumn): qualified by alias, or unqualified
    /// across the namespace; outer levels searched for correlation.
    fn transformColumnRef(self: *Analyzer, lvl: *Level, cr: *parsenodes.ColumnRef) PgError!*prim.Expr {
        var qual: ?[]const u8 = null;
        var colname: []const u8 = "";
        for (cr.fields) |f| {
            switch (f.*) {
                .string => |s| {
                    if (colname.len > 0) qual = colname;
                    colname = s.sval;
                },
                .a_star => return elog.ereportError(elog.Sqlstate.feature_not_supported, "whole-row reference is not supported", .{}),
                else => return elog.ereportError(elog.Sqlstate.syntax_error, "invalid column reference", .{}),
            }
        }
        // Search this level, then enclosing levels.
        var level_idx = self.levels.items.len;
        while (level_idx > 0) {
            level_idx -= 1;
            const l = self.levels.items[level_idx];
            const level_sup: u32 = @intCast(self.levels.items.len - 1 - level_idx);
            if (qual) |q| {
                for (l.namespace.items) |idx| {
                    const rte = l.rtable.items[idx - 1];
                    if (!std.mem.eql(u8, rte.aliasname, q)) continue;
                    for (rte.columns) |col| {
                        if (!col.attisdropped and std.mem.eql(u8, col.name, colname))
                            return self.makeVar(idx, col, level_sup);
                    }
                    return elog.ereportError(elog.Sqlstate.undefined_column, "column {s}.{s} does not exist", .{ q, colname });
                }
                // Qualifier not in this level: try outer levels.
                continue;
            } else {
                var found: ?*prim.Expr = null;
                for (l.namespace.items) |idx| {
                    const rte = l.rtable.items[idx - 1];
                    for (rte.columns) |col| {
                        if (col.attisdropped or !std.mem.eql(u8, col.name, colname)) continue;
                        if (found != null)
                            return elog.ereportError(elog.makeSqlstate("42702"), "column reference \"{s}\" is ambiguous", .{colname});
                        found = try self.makeVar(idx, col, level_sup);
                    }
                }
                if (found) |f| return f;
                // Whole-row reference to a single-column RTE by its
                // alias (e.g. generate_series(...) s, then prattrs[s]
                // in psql \d): resolves to the sole column.
                for (l.namespace.items) |idx| {
                    const rte = l.rtable.items[idx - 1];
                    if (rte.columns.len == 1 and std.mem.eql(u8, rte.aliasname, colname) and !rte.columns[0].attisdropped)
                        return self.makeVar(idx, rte.columns[0], level_sup);
                }
            }
        }
        _ = lvl;
        if (qual) |q|
            return elog.ereportError(elog.makeSqlstate("42P01"), "missing FROM-clause entry for table \"{s}\"", .{q});
        return elog.ereportError(elog.Sqlstate.undefined_column, "column \"{s}\" does not exist", .{colname});
    }

    /// Expand `*` / `t.*` in a target list into TargetEntries.
    fn expandStar(self: *Analyzer, lvl: *Level, node: *Node, out: *std.ArrayList(*prim.TargetEntry), resno: *i16) PgError!void {
        var qual: ?[]const u8 = null;
        if (node.* == .column_ref) {
            for (node.column_ref.fields) |f| {
                if (f.* == .string) qual = f.string.sval;
            }
        }
        var any = false;
        for (lvl.namespace.items) |idx| {
            const rte = lvl.rtable.items[idx - 1];
            if (qual) |q| if (!std.mem.eql(u8, rte.aliasname, q)) continue;
            any = true;
            for (rte.columns) |col| {
                if (col.attisdropped) continue;
                try out.append(self.arena, try self.create(prim.TargetEntry, .{
                    .expr = try self.makeVar(idx, col, 0),
                    .resno = resno.*,
                    .resname = col.name,
                }));
                resno.* += 1;
            }
        }
        if (!any) {
            if (qual) |q|
                return elog.ereportError(elog.makeSqlstate("42P01"), "missing FROM-clause entry for table \"{s}\"", .{q});
            return elog.ereportError(elog.Sqlstate.syntax_error, "SELECT * with no tables specified is not valid", .{});
        }
    }

    fn isStarRef(node: *Node) bool {
        if (node.* == .a_star) return true;
        if (node.* != .column_ref) return false;
        const fields = node.column_ref.fields;
        return fields.len > 0 and fields[fields.len - 1].* == .a_star;
    }

    // -- operators --------------------------------------------------------
    fn makeBoolExpr(self: *Analyzer, op: prim.BoolExpr.Op, args: []const *prim.Expr) PgError!*prim.Expr {
        return self.expr(.{ .bool_expr = try self.create(prim.BoolExpr, .{
            .boolop = op,
            .args = try self.dupe(*prim.Expr, args),
        }) });
    }

    /// Binary operator resolution (PostgreSQL make_op / oper()): the
    /// compiled-in table for the v1 type set, provider fallback.
    fn makeOpExpr(self: *Analyzer, opname: []const u8, lexpr0: *prim.Expr, rexpr0: *prim.Expr) PgError!*prim.Expr {
        // elem = ANY(array) / elem <> ANY(array): v1 arrays are text
        // stand-ins ('{a,b}'), so this becomes a membership function
        // over the array text (psql \d policy/statistics queries).
        if ((std.mem.eql(u8, opname, "=") or std.mem.eql(u8, opname, "<>") or std.mem.eql(u8, opname, "!=")) and
            rexpr0.* == .func_expr and std.mem.eql(u8, rexpr0.func_expr.funcname, "any") and rexpr0.func_expr.args.len == 1)
        {
            const args = try self.arena.alloc(*prim.Expr, 2);
            args[0] = if (prim.exprType(lexpr0) == UNKNOWNOID)
                try self.coerce(lexpr0, types.TEXTOID, -1, .implicit)
            else
                lexpr0;
            const arr = rexpr0.func_expr.args[0];
            args[1] = if (prim.exprType(arr) == UNKNOWNOID)
                try self.coerce(arr, types.TEXTOID, -1, .implicit)
            else
                arr;
            const argtypes = try self.arena.alloc(Oid, 2);
            argtypes[0] = prim.exprType(lexpr0);
            argtypes[1] = prim.exprType(args[1]);
            return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
                .funcname = if (std.mem.eql(u8, opname, "=")) "any_eq" else "any_ne",
                .args = args,
                .argtypes = argtypes,
                .resulttype = types.BOOLOID,
            }) });
        }
        var lexpr = lexpr0;
        var rexpr = rexpr0;
        var lt = prim.exprType(lexpr);
        var rt = prim.exprType(rexpr);
        // Parameter type deduction from the other side.
        if (lt == UNKNOWNOID and lexpr.* == .param and rt != UNKNOWNOID) {
            lexpr = try self.coerce(lexpr, rt, -1, .implicit);
            lt = rt;
        }
        if (rt == UNKNOWNOID and rexpr.* == .param and lt != UNKNOWNOID) {
            rexpr = try self.coerce(rexpr, lt, -1, .implicit);
            rt = lt;
        }

        const kind: prim.OpExpr.Kind = blk: {
            const table = .{
                .{ "+", .add },     .{ "-", .sub }, .{ "*", .mul }, .{ "/", .div },
                .{ "%", .mod },     .{ "^", .pow },     .{ "=", .eq },  .{ "<>", .ne }, .{ "!=", .ne },
                .{ "<", .lt },      .{ "<=", .le }, .{ ">", .gt },  .{ ">=", .ge },
                .{ "||", .concat },
                .{ "~", .regex_match }, .{ "!~", .regex_not_match },
                .{ "~*", .regex_imatch }, .{ "!~*", .regex_not_imatch },
                .{ "~~", .like }, .{ "!~~", .not_like },
                .{ "~~*", .ilike }, .{ "!~~*", .not_ilike },
            };
            inline for (table) |e| {
                if (std.mem.eql(u8, opname, e[0])) break :blk e[1];
            }
            // Unknown operator name: provider may know it.
            if (self.provider.lookup_operator(self.provider.ctx, opname, lt, rt)) |info| {
                return self.opExprNode(.eq, opname, info.oid, lt, rt, info.resulttype, lexpr, rexpr);
            }
            return self.undefinedOperator(opname, lt, rt);
        };

        switch (kind) {
            .pow => {
                // PostgreSQL ^ is float8 ^ float8 (numeric deferred):
                // numeric operands cast to float8, result float8.
                const common = commonType(lt, rt);
                if (common == InvalidOid or !isNumeric(common))
                    return self.undefinedOperator(opname, lt, rt);
                lexpr = try self.coerce(lexpr, types.FLOAT8OID, -1, .implicit);
                rexpr = try self.coerce(rexpr, types.FLOAT8OID, -1, .implicit);
                return self.opExprNode(kind, opname, InvalidOid, types.FLOAT8OID, types.FLOAT8OID, types.FLOAT8OID, lexpr, rexpr);
            },
            .add, .sub, .mul, .div, .mod => {
                const common = commonType(lt, rt);
                if (common == InvalidOid or !isNumeric(common))
                    return self.undefinedOperator(opname, lt, rt);
                // int2 arithmetic widens to int4 for + - * (PostgreSQL
                // int2pl/int2mi/int2mul return int4); / and % keep int2.
                var result = common;
                if (common == types.INT2OID and kind != .div and kind != .mod)
                    result = types.INT4OID;
                if (isOidFamily(common)) result = types.INT8OID;
                lexpr = try self.coerce(lexpr, common, -1, .implicit);
                rexpr = try self.coerce(rexpr, common, -1, .implicit);
                return self.opExprNode(kind, opname, InvalidOid, common, common, result, lexpr, rexpr);
            },
            .eq, .ne, .lt, .le, .gt, .ge => {
                const common = commonType(lt, rt);
                if (common == InvalidOid)
                    return self.undefinedOperator(opname, lt, rt);
                // bool only supports = and <> in PostgreSQL.
                if (common == types.BOOLOID and kind != .eq and kind != .ne)
                    return self.undefinedOperator(opname, lt, rt);
                lexpr = try self.coerce(lexpr, common, -1, .implicit);
                rexpr = try self.coerce(rexpr, common, -1, .implicit);
                return self.opExprNode(kind, opname, InvalidOid, common, common, types.BOOLOID, lexpr, rexpr);
            },
            .like, .not_like, .ilike, .not_ilike,
            .regex_match, .regex_not_match, .regex_imatch, .regex_not_imatch => {
                // text ~~ text / text ~ text family (name/bpchar sides
                // coerce to text, as PostgreSQL's name~text etc. do
                // through implicit cast in v1).
                if ((lt != UNKNOWNOID and !isTextFamily(lt)) or (rt != UNKNOWNOID and !isTextFamily(rt)))
                    return self.undefinedOperator(opname, lt, rt);
                lexpr = try self.coerce(lexpr, types.TEXTOID, -1, .implicit);
                rexpr = try self.coerce(rexpr, types.TEXTOID, -1, .implicit);
                return self.opExprNode(kind, opname, InvalidOid, types.TEXTOID, types.TEXTOID, types.BOOLOID, lexpr, rexpr);
            },
            .concat => {
                // text || text; non-text sides convert via IO
                // (PostgreSQL anyelement || text family).
                if (lt != UNKNOWNOID and !isTextFamily(lt))
                    lexpr = try self.coerce(lexpr, types.TEXTOID, -1, .explicit);
                if (rt != UNKNOWNOID and !isTextFamily(rt))
                    rexpr = try self.coerce(rexpr, types.TEXTOID, -1, .explicit);
                lexpr = try self.coerce(lexpr, types.TEXTOID, -1, .implicit);
                rexpr = try self.coerce(rexpr, types.TEXTOID, -1, .implicit);
                return self.opExprNode(kind, opname, InvalidOid, types.TEXTOID, types.TEXTOID, types.TEXTOID, lexpr, rexpr);
            },
            else => unreachable,
        }
    }

    fn opExprNode(self: *Analyzer, kind: prim.OpExpr.Kind, opname: []const u8, opno: Oid, lt: Oid, rt: Oid, result: Oid, lexpr: *prim.Expr, rexpr: *prim.Expr) PgError!*prim.Expr {
        return self.expr(.{ .op_expr = try self.create(prim.OpExpr, .{
            .opkind = kind,
            .opname = opname,
            .opno = opno,
            .lefttype = lt,
            .righttype = rt,
            .resulttype = result,
            .args = try self.list(*prim.Expr, &.{ lexpr, rexpr }),
        }) });
    }

    fn undefinedOperator(self: *Analyzer, opname: []const u8, lt: Oid, rt: Oid) PgError {
        _ = self;
        return elog.ereportError(elog.Sqlstate.undefined_function, "operator does not exist: {s} {s} {s}", .{ typeName(lt), opname, typeName(rt) });
    }

    fn makeUnaryOp(self: *Analyzer, opname: []const u8, arg0: *prim.Expr) PgError!*prim.Expr {
        var arg = arg0;
        const t = prim.exprType(arg);
        if (!isNumeric(t) and t != UNKNOWNOID)
            return elog.ereportError(elog.Sqlstate.undefined_function, "operator does not exist: {s} {s}", .{ opname, typeName(t) });
        if (t == UNKNOWNOID) arg = try self.coerce(arg, types.INT4OID, -1, .implicit);
        const at = prim.exprType(arg);
        // -int2 returns int4 in PostgreSQL.
        const result = if (at == types.INT2OID) types.INT4OID else at;
        return self.expr(.{ .op_expr = try self.create(prim.OpExpr, .{
            .opkind = if (std.mem.eql(u8, opname, "-")) .unary_minus else .unary_plus,
            .opname = opname,
            .righttype = at,
            .resulttype = result,
            .args = try self.list(*prim.Expr, &.{arg}),
        }) });
    }

    fn makeLikeExpr(self: *Analyzer, kind: prim.OpExpr.Kind, lexpr0: *prim.Expr, rexpr0: *prim.Expr) PgError!*prim.Expr {
        var lexpr = lexpr0;
        var rexpr = rexpr0;
        const lt = prim.exprType(lexpr);
        const rt = prim.exprType(rexpr);
        if ((lt != UNKNOWNOID and !isTextFamily(lt)) or (rt != UNKNOWNOID and !isTextFamily(rt)))
            return elog.ereportError(elog.Sqlstate.undefined_function, "operator does not exist: {s} {s} {s}", .{
                typeName(lt),
                switch (kind) {
                    .like => "~~",
                    .not_like => "!~~",
                    .ilike => "~~*",
                    else => "!~~*",
                },
                typeName(rt),
            });
        lexpr = try self.coerce(lexpr, types.TEXTOID, -1, .implicit);
        rexpr = try self.coerce(rexpr, types.TEXTOID, -1, .implicit);
        return self.opExprNode(kind, switch (kind) {
            .like => "~~",
            .not_like => "!~~",
            .ilike => "~~*",
            else => "!~~*",
        }, InvalidOid, types.TEXTOID, types.TEXTOID, types.BOOLOID, lexpr, rexpr);
    }

    // -- functions and aggregates -----------------------------------------
    const BuiltinFunc = struct {
        name: []const u8,
        argtypes: []const Oid, // exact match after unknown coercion
        rettype: Oid,
    };
    const builtin_funcs = [_]BuiltinFunc{
        .{ .name = "lower", .argtypes = &.{types.TEXTOID}, .rettype = types.TEXTOID },
        .{ .name = "upper", .argtypes = &.{types.TEXTOID}, .rettype = types.TEXTOID },
        .{ .name = "length", .argtypes = &.{types.TEXTOID}, .rettype = types.INT4OID },
        .{ .name = "char_length", .argtypes = &.{types.TEXTOID}, .rettype = types.INT4OID },
        .{ .name = "character_length", .argtypes = &.{types.TEXTOID}, .rettype = types.INT4OID },
        .{ .name = "octet_length", .argtypes = &.{types.TEXTOID}, .rettype = types.INT4OID },
        // bpchar variants ignore trailing spaces (bpcharlen/bpcharoctetlen);
        // exact-type match wins over the text entries above.
        .{ .name = "length", .argtypes = &.{types.BPCHAROID}, .rettype = types.INT4OID },
        .{ .name = "char_length", .argtypes = &.{types.BPCHAROID}, .rettype = types.INT4OID },
        .{ .name = "character_length", .argtypes = &.{types.BPCHAROID}, .rettype = types.INT4OID },
        .{ .name = "octet_length", .argtypes = &.{types.BPCHAROID}, .rettype = types.INT4OID },
        .{ .name = "abs", .argtypes = &.{types.INT2OID}, .rettype = types.INT2OID },
        .{ .name = "abs", .argtypes = &.{types.INT4OID}, .rettype = types.INT4OID },
        .{ .name = "abs", .argtypes = &.{types.INT8OID}, .rettype = types.INT8OID },
        .{ .name = "abs", .argtypes = &.{types.FLOAT4OID}, .rettype = types.FLOAT4OID },
        .{ .name = "abs", .argtypes = &.{types.FLOAT8OID}, .rettype = types.FLOAT8OID },
        .{ .name = "now", .argtypes = &.{}, .rettype = types.TIMESTAMPTZOID },
        .{ .name = "version", .argtypes = &.{}, .rettype = types.TEXTOID },
        .{ .name = "pg_backend_pid", .argtypes = &.{}, .rettype = types.INT4OID },
        .{ .name = "current_database", .argtypes = &.{}, .rettype = types.NAMEOID },
        .{ .name = "current_schema", .argtypes = &.{}, .rettype = types.NAMEOID },
        .{ .name = "format_type", .argtypes = &.{ types.OIDOID, types.INT4OID }, .rettype = types.TEXTOID },
        .{ .name = "pg_get_userbyid", .argtypes = &.{types.OIDOID}, .rettype = types.NAMEOID },
        .{ .name = "obj_description", .argtypes = &.{ types.OIDOID, types.NAMEOID }, .rettype = types.TEXTOID },
        .{ .name = "col_description", .argtypes = &.{ types.OIDOID, types.INT4OID }, .rettype = types.TEXTOID },
        .{ .name = "chr", .argtypes = &.{types.INT4OID}, .rettype = types.TEXTOID },
        .{ .name = "ascii", .argtypes = &.{types.TEXTOID}, .rettype = types.INT4OID },
        .{ .name = "repeat", .argtypes = &.{ types.TEXTOID, types.INT4OID }, .rettype = types.TEXTOID },
        .{ .name = "pg_table_is_visible", .argtypes = &.{types.OIDOID}, .rettype = types.BOOLOID },
        .{ .name = "pg_is_other_temp_schema", .argtypes = &.{types.OIDOID}, .rettype = types.BOOLOID },
        .{ .name = "pg_my_temp_schema", .argtypes = &.{}, .rettype = types.OIDOID },
        .{ .name = "has_table_privilege", .argtypes = &.{ types.OIDOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_table_privilege", .argtypes = &.{ types.TEXTOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_table_privilege", .argtypes = &.{ types.NAMEOID, types.OIDOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_any_column_privilege", .argtypes = &.{ types.OIDOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_any_column_privilege", .argtypes = &.{ types.TEXTOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_column_privilege", .argtypes = &.{ types.OIDOID, types.INT2OID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_column_privilege", .argtypes = &.{ types.OIDOID, types.NAMEOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_schema_privilege", .argtypes = &.{ types.OIDOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "has_database_privilege", .argtypes = &.{ types.OIDOID, types.TEXTOID }, .rettype = types.BOOLOID },
        .{ .name = "pg_get_expr", .argtypes = &.{ 194, types.OIDOID, types.BOOLOID }, .rettype = types.TEXTOID },
        .{ .name = "pg_get_expr", .argtypes = &.{ 194, types.OIDOID }, .rettype = types.TEXTOID },
        .{ .name = "pg_get_indexdef", .argtypes = &.{ types.OIDOID, types.INT4OID, types.BOOLOID }, .rettype = types.TEXTOID },
        .{ .name = "pg_get_indexdef", .argtypes = &.{types.OIDOID}, .rettype = types.TEXTOID },
        .{ .name = "pg_get_constraintdef", .argtypes = &.{ types.OIDOID, types.BOOLOID }, .rettype = types.TEXTOID },
        .{ .name = "pg_get_constraintdef", .argtypes = &.{types.OIDOID}, .rettype = types.TEXTOID },
        .{ .name = "pg_encoding_to_char", .argtypes = &.{types.INT4OID}, .rettype = types.TEXTOID },
        .{ .name = "set_config", .argtypes = &.{ types.TEXTOID, types.TEXTOID, types.BOOLOID }, .rettype = types.TEXTOID },
        .{ .name = "current_setting", .argtypes = &.{types.TEXTOID}, .rettype = types.TEXTOID },
        .{ .name = "current_setting", .argtypes = &.{ types.TEXTOID, types.BOOLOID }, .rettype = types.TEXTOID },
        .{ .name = "array_to_string", .argtypes = &.{ types.TEXTOID, types.TEXTOID }, .rettype = types.TEXTOID },
        .{ .name = "pg_is_in_recovery", .argtypes = &.{}, .rettype = types.BOOLOID },
        // psql \d surface: no partitions/publications/statistics in
        // v1, so these are exact for every object that can exist.
        // pg_partition_ancestors is set-returning in PostgreSQL;
        // the scalar NULL stand-in makes `IN (SELECT ancestors
        // UNION ALL VALUES (oid))` correct for non-partitions.
        .{ .name = "pg_partition_ancestors", .argtypes = &.{types.OIDOID}, .rettype = types.OIDOID },
        .{ .name = "pg_partition_root", .argtypes = &.{types.OIDOID}, .rettype = types.OIDOID },
        .{ .name = "pg_relation_is_publishable", .argtypes = &.{types.OIDOID}, .rettype = types.BOOLOID },
        .{ .name = "pg_get_statisticsobjdef_columns", .argtypes = &.{types.OIDOID}, .rettype = types.TEXTOID },
        .{ .name = "array_upper", .argtypes = &.{ types.TEXTOID, types.INT4OID }, .rettype = types.INT4OID },
    };

    fn isAggName(name: []const u8) bool {
        for ([_][]const u8{ "count", "sum", "avg", "min", "max", "string_agg" }) |n|
            if (std.mem.eql(u8, name, n)) return true;
        return false;
    }

    fn transformFuncCall(self: *Analyzer, lvl: *Level, fc: *parsenodes.FuncCall) PgError!*prim.Expr {
        const name = fc.funcname[fc.funcname.len - 1];
        const schema: ?[]const u8 = if (fc.funcname.len > 1) fc.funcname[fc.funcname.len - 2] else null;

        if (isAggName(name) and (schema == null or std.mem.eql(u8, schema.?, "pg_catalog")))
            return self.transformAggregate(lvl, fc, name);
        if (fc.agg_star)
            return elog.ereportError(elog.Sqlstate.syntax_error, "{s}(*) is not valid", .{name});

        var args = std.ArrayList(*prim.Expr).empty;
        for (fc.args) |a| try args.append(self.arena, try self.transformExpr(lvl, a, null));
        const argtypes = try self.arena.alloc(Oid, args.items.len);
        for (args.items, 0..) |a, i| argtypes[i] = prim.exprType(a);

        // Subscript base[index]: v1 arrays are text/int2vector
        // stand-ins; result is int2 for int2vector (prattrs[s] in
        // psql \d), text otherwise. Executor parses the stand-in.
        if (std.mem.eql(u8, name, "__subscript") and args.items.len == 2) {
            return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
                .funcname = name,
                .args = try args.toOwnedSlice(self.arena),
                .argtypes = argtypes,
                .resulttype = if (argtypes[0] == types.INT2VECTOROID) types.INT2OID else types.TEXTOID,
            }) });
        }
        // ANY(array) placeholder: rewritten by makeOpExpr for
        // = ANY / <> ANY; a bare ANY(...) is not executable.
        if (std.mem.eql(u8, name, "any") and args.items.len == 1) {
            return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
                .funcname = name,
                .args = try args.toOwnedSlice(self.arena),
                .argtypes = argtypes,
                .resulttype = argtypes[0],
            }) });
        }
        // ARRAY(subquery): text stand-in. Only psql \d uses it
        // (array_to_string(array(select rolname ...), ',')) over
        // the always-empty pg_policy in v1, so scalar-subquery
        // semantics never diverge observably; documented deviation.
        if (std.mem.eql(u8, name, "array") and args.items.len == 1 and fc.args[0].* == .sub_link) {
            return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
                .funcname = name,
                .args = try args.toOwnedSlice(self.arena),
                .argtypes = argtypes,
                .resulttype = types.TEXTOID,
            }) });
        }
        // pg_typeof(any) -> regtype: polymorphic, handled specially.
        if (std.mem.eql(u8, name, "pg_typeof") and args.items.len == 1) {
            return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
                .funcname = name,
                .args = try args.toOwnedSlice(self.arena),
                .argtypes = argtypes,
                .resulttype = types.REGTYPEOID,
            }) });
        }
        // Built-in table: exact types, or coercible (unknown/text-family/
        // numeric widening) to the declared argument types.
        // Two passes: exact argument types first (so length(bpchar)
        // picks the bpchar variant), then coercible matches.
        for (0..2) |pass| {
            for (builtin_funcs) |bf| {
            if (!std.mem.eql(u8, bf.name, name) or bf.argtypes.len != args.items.len) continue;
            var ok = true;
            for (argtypes, bf.argtypes) |at, bt| {
                if (pass == 0 and at != bt) {
                    ok = false;
                    break;
                }
                if (at == bt or at == UNKNOWNOID) continue;
                if (isTextFamily(at) and isTextFamily(bt)) continue;
                if (isNumeric(at) and isNumeric(bt) and numericRank(bt) >= numericRank(at)) continue;
                ok = false;
            }
            if (!ok) continue;
            for (args.items, bf.argtypes, 0..) |a, bt, i| {
                args.items[i] = try self.coerce(a, bt, -1, .implicit);
                argtypes[i] = bt;
            }
            return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
                .funcname = name,
                .args = try args.toOwnedSlice(self.arena),
                .argtypes = argtypes,
                .resulttype = bf.rettype,
            }) });
            }
        }
        // Provider fallback.
        if (self.provider.lookup_function(self.provider.ctx, schema, name, argtypes)) |info| {
            if (info.is_agg) return self.transformAggregate(lvl, fc, name);
            return self.expr(.{ .func_expr = try self.create(prim.FuncExpr, .{
                .funcname = name,
                .funcid = info.oid,
                .args = try args.toOwnedSlice(self.arena),
                .argtypes = argtypes,
                .resulttype = info.rettype,
            }) });
        }
        // PostgreSQL message: function name(type, ...) does not exist.
        var sig = std.ArrayList(u8).empty;
        try sig.appendSlice(self.arena, name);
        try sig.append(self.arena, '(');
        for (argtypes, 0..) |at, i| {
            if (i > 0) try sig.appendSlice(self.arena, ", ");
            try sig.appendSlice(self.arena, typeName(at));
        }
        try sig.append(self.arena, ')');
        return elog.ereportError(elog.Sqlstate.undefined_function, "function {s} does not exist", .{sig.items});
    }

    fn transformAggregate(self: *Analyzer, lvl: *Level, fc: *parsenodes.FuncCall, name: []const u8) PgError!*prim.Expr {
        if (lvl.agg_forbidden) |clause|
            return elog.ereportError(elog.makeSqlstate("42803"), "aggregates not allowed in {s} clause", .{clause});
        if (lvl.agg_depth > 0)
            return elog.ereportError(elog.makeSqlstate("42803"), "aggregate function calls cannot be nested", .{});
        lvl.has_aggs = true;

        var args = std.ArrayList(*prim.Expr).empty;
        lvl.agg_depth += 1;
        for (fc.args) |a| try args.append(self.arena, try self.transformExpr(lvl, a, null));
        lvl.agg_depth -= 1;
        const argtypes = try self.arena.alloc(Oid, args.items.len);
        for (args.items, 0..) |a, i| argtypes[i] = prim.exprType(a);

        var result: Oid = undefined;
        if (std.mem.eql(u8, name, "string_agg")) {
            if (args.items.len != 2 or fc.agg_star)
                return elog.ereportError(elog.Sqlstate.undefined_function, "function string_agg() does not exist", .{});
            for (args.items, 0..) |a, i| {
                if (prim.exprType(a) != types.TEXTOID) {
                    args.items[i] = try self.coerce(a, types.TEXTOID, -1, .implicit);
                    argtypes[i] = types.TEXTOID;
                }
            }
            result = types.TEXTOID;
        } else if (std.mem.eql(u8, name, "count")) {
            if (!fc.agg_star and args.items.len != 1)
                return elog.ereportError(elog.Sqlstate.undefined_function, "function count() does not exist", .{});
            result = types.INT8OID;
        } else {
            if (args.items.len != 1 or fc.agg_star)
                return elog.ereportError(elog.Sqlstate.undefined_function, "function {s}() does not exist", .{name});
            const at = argtypes[0];
            if (std.mem.eql(u8, name, "sum")) {
                // PostgreSQL: sum(int2/int4)=int8, sum(int8)=numeric
                // (deferred; int8 here, documented deviation),
                // sum(float4)=float8, sum(float8)=float8.
                result = switch (at) {
                    types.INT2OID, types.INT4OID, types.INT8OID => types.INT8OID,
                    types.FLOAT4OID, types.FLOAT8OID => types.FLOAT8OID,
                    else => return self.undefinedAgg(name, at),
                };
            } else if (std.mem.eql(u8, name, "avg")) {
                // PostgreSQL: avg(int)=numeric (deferred; float8 here),
                // avg(float)=float8.
                result = switch (at) {
                    types.INT2OID, types.INT4OID, types.INT8OID, types.FLOAT4OID, types.FLOAT8OID => types.FLOAT8OID,
                    else => return self.undefinedAgg(name, at),
                };
            } else { // min / max: any ordered v1 type
                if (at == UNKNOWNOID) {
                    args.items[0] = try self.coerce(args.items[0], types.TEXTOID, -1, .implicit);
                    argtypes[0] = types.TEXTOID;
                    result = types.TEXTOID;
                } else result = at;
            }
        }
        return self.expr(.{ .aggref = try self.create(prim.Aggref, .{
            .aggname = name,
            .args = try args.toOwnedSlice(self.arena),
            .argtypes = argtypes,
            .aggtype = result,
            .aggstar = fc.agg_star,
            .aggdistinct = fc.agg_distinct,
        }) });
    }

    fn undefinedAgg(self: *Analyzer, name: []const u8, at: Oid) PgError {
        _ = self;
        return elog.ereportError(elog.Sqlstate.undefined_function, "function {s}({s}) does not exist", .{ name, typeName(at) });
    }

    // -- type names -------------------------------------------------------
    const ResolvedType = struct { oid: Oid, typmod: i32 = -1 };

    /// Resolve a TypeName to (OID, typmod) (PostgreSQL typenameTypeId /
    /// typenameTypeMod). Built-in spellings first, provider fallback.
    fn resolveTypeName(self: *Analyzer, tn: *parsenodes.TypeName) PgError!ResolvedType {
        if (tn.array_bounds > 0)
            // v1 has no array types; a cast to T[] yields the text
            // stand-in ('{a,b}') so psql \d shapes like
            // prattrs::int2[] analyze. DDL rejects array columns
            // separately (ddl.zig).
            return .{ .oid = types.TEXTOID };
        const name = tn.names[tn.names.len - 1];
        const schema: ?[]const u8 = if (tn.names.len > 1) tn.names[tn.names.len - 2] else null;

        const oid: Oid = blk: {
            const aliases = .{
                .{ "bool", types.BOOLOID },               .{ "boolean", types.BOOLOID },
                .{ "int2", types.INT2OID },               .{ "smallint", types.INT2OID },
                .{ "int4", types.INT4OID },               .{ "int", types.INT4OID },
                .{ "integer", types.INT4OID },            .{ "int8", types.INT8OID },
                .{ "bigint", types.INT8OID },             .{ "float4", types.FLOAT4OID },
                .{ "real", types.FLOAT4OID },             .{ "float8", types.FLOAT8OID },
                .{ "float", types.FLOAT8OID },            .{ "double", types.FLOAT8OID },
                .{ "text", types.TEXTOID },               .{ "varchar", types.VARCHAROID },
                .{ "bpchar", types.BPCHAROID },           .{ "char", types.BPCHAROID },
                .{ "character", types.BPCHAROID },        .{ "name", types.NAMEOID },
                .{ "oid", types.OIDOID },                 .{ "timestamp", types.TIMESTAMPOID },
                .{ "timestamptz", types.TIMESTAMPTZOID },
                .{ "regclass", types.REGCLASSOID },
                .{ "regproc", types.REGPROCOID },
                .{ "regtype", types.REGTYPEOID },
                .{ "regnamespace", types.REGNAMESPACEOID },
            };
            inline for (aliases) |e| {
                if (std.mem.eql(u8, name, e[0])) break :blk e[1];
            }
            if (self.provider.lookup_type(self.provider.ctx, schema, name)) |o| break :blk o;
            return elog.ereportError(elog.makeSqlstate("42704"), "type \"{s}\" does not exist", .{name});
        };

        // Typmod: varchar(n)/char(n) -> n+4; timestamp(p) -> p.
        var typmod: i32 = -1;
        if (tn.typmods.len > 0) {
            const m = tn.typmods[0];
            if (m.* != .a_const or m.a_const.val != .ival)
                return elog.ereportError(elog.Sqlstate.syntax_error, "invalid type modifier", .{});
            const v = m.a_const.val.ival;
            switch (oid) {
                types.VARCHAROID, types.BPCHAROID => {
                    if (v < 1)
                        return elog.ereportError(elog.makeSqlstate("22023"), "length for type {s} must be at least 1", .{typeName(oid)});
                    typmod = @intCast(v + 4);
                },
                types.TIMESTAMPOID, types.TIMESTAMPTZOID => {
                    if (v < 0 or v > 6)
                        return elog.ereportError(elog.makeSqlstate("22023"), "timestamp({d}) precision must be between 0 and 6", .{v});
                    typmod = @intCast(v);
                },
                else => return elog.ereportError(elog.makeSqlstate("42704"), "type \"{s}\" does not exist", .{name}),
            }
        }
        return .{ .oid = oid, .typmod = typmod };
    }

    // -- expression transformation ----------------------------------------
    /// Transform a raw expression node (PostgreSQL transformExpr).
    /// `expected` is a context type hint for unknown literals/params
    /// (assignment targets, comparison sides already handled in
    /// makeOpExpr); the result is coerced to it when given.
    fn transformExpr(self: *Analyzer, lvl: *Level, node: *Node, expected: ?Oid) PgError!*prim.Expr {
        const e = try self.transformExprInner(lvl, node, expected);
        if (expected) |t| {
            if (prim.exprType(e) != t)
                return self.coerce(e, t, -1, .implicit);
        }
        return e;
    }

    fn transformExprInner(self: *Analyzer, lvl: *Level, node: *Node, expected: ?Oid) PgError!*prim.Expr {
        switch (node.*) {
            .a_const => |c| switch (c.val) {
                .ival => |v| {
                    const oid: Oid = if (v >= std.math.minInt(i32) and v <= std.math.maxInt(i32))
                        types.INT4OID
                    else
                        types.INT8OID;
                    return self.makeConst(oid, -1, Datum.fromInt(v));
                },
                .fval => |s| {
                    const v = types.float8In(s) catch
                        return elog.ereportError(elog.Sqlstate.numeric_value_out_of_range, "\"{s}\" is out of range for type double precision", .{s});
                    return self.makeConst(types.FLOAT8OID, -1, Datum.fromFloat(v));
                },
                .sval => |s| return self.makeConst(UNKNOWNOID, -1, Datum.fromBytes(s)),
                .boolval => |b| return self.makeConst(types.BOOLOID, -1, Datum.fromBool(b)),
                .null => return self.nullConst(UNKNOWNOID),
            },
            .column_ref => |cr| return self.transformColumnRef(lvl, cr),
            .param_ref => |p| return self.makeParam(p.number),
            .a_expr => |ae| return self.transformAExpr(lvl, ae),
            .bool_expr => |be| {
                var args = std.ArrayList(*prim.Expr).empty;
                for (be.args) |a| {
                    const e = try self.transformExpr(lvl, a, null);
                    try args.append(self.arena, try self.coerceToBool(e, "AND/OR/NOT"));
                }
                return self.makeBoolExpr(switch (be.boolop) {
                    .and_op => .and_op,
                    .or_op => .or_op,
                    .not_op => .not_op,
                }, args.items);
            },
            .func_call => |fc| return self.transformFuncCall(lvl, fc),
            .type_cast => |tc| {
                const rt = try self.resolveTypeName(tc.type_name);
                const arg = try self.transformExpr(lvl, tc.arg, null);
                return self.coerce(arg, rt.oid, rt.typmod, .explicit);
            },
            .collate_clause => |cc| {
                // Only the C/default collations exist in v1 (C
                // collation semantics throughout, design/06 §7), so
                // they are a no-op. psql's catalog queries write
                // COLLATE pg_catalog.default.
                const name = cc.collname[cc.collname.len - 1];
                const schema: ?[]const u8 = if (cc.collname.len > 1) cc.collname[0] else null;
                const in_pg_catalog = schema == null or std.mem.eql(u8, schema.?, "pg_catalog");
                const supported = in_pg_catalog and
                    (std.ascii.eqlIgnoreCase(name, "default") or
                        std.ascii.eqlIgnoreCase(name, "C") or
                        std.ascii.eqlIgnoreCase(name, "POSIX"));
                if (!supported) {
                    // ucs_basic is a real PostgreSQL built-in we do
                    // not implement; anything else does not exist.
                    if (in_pg_catalog and std.mem.eql(u8, name, "ucs_basic"))
                        return elog.ereportError(elog.Sqlstate.feature_not_supported, "collation \"{s}\" is not supported", .{name});
                    return elog.ereportError(elog.makeSqlstate("42704"), "collation \"{s}\" does not exist", .{name});
                }
                const arg = try self.transformExpr(lvl, cc.arg, expected);
                const t = prim.exprType(arg);
                switch (t) {
                    types.TEXTOID, types.VARCHAROID, types.BPCHAROID, types.NAMEOID, types.CHAROID, UNKNOWNOID => {},
                    else => return elog.ereportError(elog.makeSqlstate("42804"), "collations are not supported by type {s}", .{typeName(t)}),
                }
                return arg;
            },
            .null_test => |nt| {
                const arg = try self.transformExpr(lvl, nt.arg, null);
                return self.expr(.{ .null_test = try self.create(prim.NullTest, .{
                    .arg = arg,
                    .is_not = nt.is_not,
                }) });
            },
            .boolean_test => |bt| {
                const arg = try self.transformExpr(lvl, bt.arg, null);
                const coerced = try self.coerceToBool(arg, "IS");
                return self.expr(.{ .boolean_test = try self.create(prim.BooleanTest, .{
                    .arg = coerced,
                    .kind = switch (bt.kind) {
                        .is_true => .is_true,
                        .is_not_true => .is_not_true,
                        .is_false => .is_false,
                        .is_not_false => .is_not_false,
                        .is_unknown => .is_unknown,
                        .is_not_unknown => .is_not_unknown,
                    },
                }) });
            },
            .case_expr => |ce| return self.transformCase(lvl, ce),
            .coalesce_expr => |ce| {
                var args = std.ArrayList(*prim.Expr).empty;
                for (ce.args) |a| try args.append(self.arena, try self.transformExpr(lvl, a, null));
                const common = try self.commonTypeOfList(args.items, "COALESCE");
                for (args.items, 0..) |a, i|
                    args.items[i] = try self.coerce(a, common, -1, .implicit);
                return self.expr(.{ .coalesce_expr = try self.create(prim.CoalesceExpr, .{
                    .args = try args.toOwnedSlice(self.arena),
                    .coalescetype = common,
                }) });
            },
            .sub_link => |sl| return self.transformSubLink(lvl, sl),
            .sql_value_function => |svf| {
                const rt: Oid = switch (svf.op) {
                    .current_timestamp => types.TIMESTAMPTZOID,
                    .localtimestamp => types.TIMESTAMPOID,
                    .current_date, .current_time => return elog.ereportError(
                        elog.Sqlstate.feature_not_supported,
                        "{s} is not supported (no date/time types in v1)",
                        .{@tagName(svf.op)},
                    ),
                    .current_user, .session_user, .user => types.NAMEOID,
                };
                return self.expr(.{ .sql_value_function = try self.create(prim.SQLValueFunction, .{
                    .op = switch (svf.op) {
                        .current_timestamp => .current_timestamp,
                        .current_date => .current_date,
                        .current_time => .current_time,
                        .localtimestamp => .localtimestamp,
                        .current_user => .current_user,
                        .session_user => .session_user,
                        .user => .user,
                    },
                    .resulttype = rt,
                }) });
            },
            else => {
                return elog.ereportError(elog.Sqlstate.feature_not_supported, "unsupported expression node", .{});
            },
        }
    }

    fn commonTypeOfList(self: *Analyzer, exprs: []const *prim.Expr, context: []const u8) PgError!Oid {
        var common: Oid = UNKNOWNOID;
        for (exprs) |e| {
            const t = prim.exprType(e);
            const c = commonType(common, t);
            if (c == InvalidOid)
                return elog.ereportError(elog.Sqlstate.datatype_mismatch, "{s} types {s} and {s} cannot be matched", .{ context, typeName(common), typeName(t) });
            common = c;
        }
        _ = self;
        return if (common == UNKNOWNOID) types.TEXTOID else common;
    }

    fn transformCase(self: *Analyzer, lvl: *Level, ce: *parsenodes.CaseExpr) PgError!*prim.Expr {
        const operand: ?*prim.Expr = if (ce.arg) |a| try self.transformExpr(lvl, a, null) else null;
        var whens = std.ArrayList(*prim.CaseWhen).empty;
        var results = std.ArrayList(*prim.Expr).empty;
        for (ce.args) |w| {
            const when = w.case_when;
            var cond: *prim.Expr = undefined;
            if (operand) |op| {
                const cmp = try self.transformExpr(lvl, when.expr, null);
                cond = try self.makeOpExpr("=", op, cmp);
            } else {
                cond = try self.coerceToBool(try self.transformExpr(lvl, when.expr, null), "CASE/WHEN");
            }
            const result = try self.transformExpr(lvl, when.result, null);
            try results.append(self.arena, result);
            try whens.append(self.arena, try self.create(prim.CaseWhen, .{
                .expr = cond,
                .result = result,
            }));
        }
        var defresult: ?*prim.Expr = null;
        if (ce.defresult) |d| {
            defresult = try self.transformExpr(lvl, d, null);
            try results.append(self.arena, defresult.?);
        }
        const common = try self.commonTypeOfList(results.items, "CASE");
        for (whens.items) |w| w.result = try self.coerce(w.result, common, -1, .implicit);
        if (defresult) |d| defresult = try self.coerce(d, common, -1, .implicit);
        return self.expr(.{ .case_expr = try self.create(prim.CaseExpr, .{
            .arg = operand,
            .args = try whens.toOwnedSlice(self.arena),
            .defresult = defresult,
            .casetype = common,
        }) });
    }

    fn transformSubLink(self: *Analyzer, lvl: *Level, sl: *parsenodes.SubLink) PgError!*prim.Expr {
        lvl.has_sub_links = true;
        const sub = try self.analyzeSelect(sl.subselect);
        var out_cols: usize = 0;
        var out_type: Oid = UNKNOWNOID;
        var out_typmod: i32 = -1;
        for (sub.target_list) |te| {
            if (te.resjunk) continue;
            out_cols += 1;
            out_type = prim.exprType(te.expr);
            out_typmod = prim.exprTypmod(te.expr);
        }
        switch (sl.sublink_type) {
            .exists => return self.expr(.{ .sub_link = try self.create(prim.SubLink, .{
                .sublink_type = .exists,
                .subselect = sub,
                .resulttype = types.BOOLOID,
            }) }),
            .scalar => {
                if (out_cols != 1)
                    return elog.ereportError(elog.makeSqlstate("42601"), "subquery must return only one column", .{});
                return self.expr(.{ .sub_link = try self.create(prim.SubLink, .{
                    .sublink_type = .scalar,
                    .subselect = sub,
                    .resulttype = out_type,
                    .resulttypmod = out_typmod,
                }) });
            },
            .any, .all => {
                if (out_cols != 1)
                    return elog.ereportError(elog.makeSqlstate("42601"), "subquery must return only one column", .{});
                var testexpr = try self.transformExpr(lvl, sl.testexpr.?, null);
                const common = commonType(prim.exprType(testexpr), out_type);
                if (common == InvalidOid)
                    return elog.ereportError(elog.Sqlstate.datatype_mismatch, "IN types {s} and {s} cannot be matched", .{ typeName(prim.exprType(testexpr)), typeName(out_type) });
                testexpr = try self.coerce(testexpr, common, -1, .implicit);
                // Coerce subquery output to the common type as well.
                for (sub.target_list) |te| {
                    if (!te.resjunk)
                        te.expr = try self.coerce(te.expr, common, -1, .implicit);
                }
                return self.expr(.{ .sub_link = try self.create(prim.SubLink, .{
                    .sublink_type = if (sl.sublink_type == .any) .any else .all,
                    .testexpr = testexpr,
                    .subselect = sub,
                    .resulttype = types.BOOLOID,
                }) });
            },
        }
    }

    fn transformAExpr(self: *Analyzer, lvl: *Level, ae: *parsenodes.AExpr) PgError!*prim.Expr {
        switch (ae.kind) {
            .op => {
                if (ae.lexpr == null) {
                    const arg = try self.transformExpr(lvl, ae.rexpr.?, null);
                    return self.makeUnaryOp(ae.name, arg);
                }
                const l = try self.transformExpr(lvl, ae.lexpr.?, null);
                const r = try self.transformExpr(lvl, ae.rexpr.?, null);
                return self.makeOpExpr(ae.name, l, r);
            },
            .like, .not_like, .ilike, .not_ilike => {
                const l = try self.transformExpr(lvl, ae.lexpr.?, null);
                const r = try self.transformExpr(lvl, ae.rexpr.?, null);
                return self.makeLikeExpr(switch (ae.kind) {
                    .like => .like,
                    .not_like => .not_like,
                    .ilike => .ilike,
                    else => .not_ilike,
                }, l, r);
            },
            .between, .not_between => {
                const l = try self.transformExpr(lvl, ae.lexpr.?, null);
                const bounds = ae.rexpr.?.values_row.items;
                const lo = try self.transformExpr(lvl, bounds[0], null);
                const hi = try self.transformExpr(lvl, bounds[1], null);
                const ge = try self.makeOpExpr(">=", l, lo);
                const le = try self.makeOpExpr("<=", l, hi);
                const both = try self.makeBoolExpr(.and_op, &.{ ge, le });
                if (ae.kind == .between) return both;
                return self.makeBoolExpr(.not_op, &.{both});
            },
            .in, .not_in => {
                const l = try self.transformExpr(lvl, ae.lexpr.?, null);
                var result: *prim.Expr = undefined;
                if (ae.rexpr.?.* == .sub_link) {
                    const sl = ae.rexpr.?.sub_link;
                    var with_test = parsenodes.SubLink{
                        .sublink_type = .any,
                        .testexpr = ae.lexpr,
                        .subselect = sl.subselect,
                    };
                    result = try self.transformSubLink(lvl, &with_test);
                } else {
                    // IN list: OR of equalities (three-valued logic
                    // matches ScalarArrayOpExpr for a constant list).
                    const items = ae.rexpr.?.values_row.items;
                    if (items.len == 0)
                        return self.makeConst(types.BOOLOID, -1, Datum.fromBool(ae.kind == .not_in));
                    var ors = std.ArrayList(*prim.Expr).empty;
                    for (items) |item| {
                        const r = try self.transformExpr(lvl, item, null);
                        try ors.append(self.arena, try self.makeOpExpr("=", l, r));
                    }
                    result = if (ors.items.len == 1) ors.items[0] else try self.makeBoolExpr(.or_op, ors.items);
                }
                if (ae.kind == .in) return result;
                return self.makeBoolExpr(.not_op, &.{result});
            },
            .nullif => {
                const l = try self.transformExpr(lvl, ae.lexpr.?, null);
                const r = try self.transformExpr(lvl, ae.rexpr.?, null);
                const eq = try self.makeOpExpr("=", l, r);
                const lt = prim.exprType(l);
                const when = try self.create(prim.CaseWhen, .{
                    .expr = eq,
                    .result = try self.nullConst(lt),
                });
                return self.expr(.{ .case_expr = try self.create(prim.CaseExpr, .{
                    .args = try self.list(*prim.CaseWhen, &.{when}),
                    .defresult = l,
                    .casetype = lt,
                }) });
            },
        }
    }

    // -- target lists -------------------------------------------------------
    /// Default output column name for an expression (PostgreSQL
    /// FigureColname): column name for Vars, function name, else
    /// "?column?".
    fn figureColname(self: *Analyzer, lvl: *Level, raw: *Node, e: *prim.Expr) []const u8 {
        _ = self;
        switch (raw.*) {
            .column_ref => |cr| {
                var name: []const u8 = "?column?";
                for (cr.fields) |f| if (f.* == .string) {
                    name = f.string.sval;
                };
                return name;
            },
            .func_call => |fc| return fc.funcname[fc.funcname.len - 1],
            else => {},
        }
        switch (e.*) {
            .var_ => |v| {
                if (v.varlevelsup == 0 and v.varno >= 1 and v.varno <= lvl.rtable.items.len) {
                    for (lvl.rtable.items[v.varno - 1].columns) |col|
                        if (col.attnum == v.varattno) return col.name;
                }
                return "?column?";
            },
            .func_expr => |f| {
                // Internal stand-in names are not SQL-visible:
                // = ANY(...) and subscript are ?column? in PG.
                if (std.mem.eql(u8, f.funcname, "any_eq") or
                    std.mem.eql(u8, f.funcname, "any_ne") or
                    std.mem.eql(u8, f.funcname, "__subscript")) return "?column?";
                return f.funcname;
            },
            .aggref => |a| return a.aggname,
            .sql_value_function => |s| return @tagName(s.op),
            else => return "?column?",
        }
    }

    fn transformTargetList(self: *Analyzer, lvl: *Level, targets: []const *Node) PgError![]*prim.TargetEntry {
        var out = std.ArrayList(*prim.TargetEntry).empty;
        var resno: i16 = 1;
        for (targets) |t| {
            const rt = t.res_target;
            const val = rt.val orelse continue;
            if (isStarRef(val)) {
                try self.expandStar(lvl, val, &out, &resno);
                continue;
            }
            const e = try self.transformExpr(lvl, val, null);
            // Unknown-type output becomes text (PostgreSQL rule).
            const final = if (prim.exprType(e) == UNKNOWNOID)
                try self.coerce(e, types.TEXTOID, -1, .implicit)
            else
                e;
            try out.append(self.arena, try self.create(prim.TargetEntry, .{
                .expr = final,
                .resno = resno,
                .resname = rt.name orelse self.figureColname(lvl, val, final),
            }));
            resno += 1;
        }
        return out.toOwnedSlice(self.arena);
    }

    /// Find or add a resjunk target entry for a sort/group expression.
    fn findOrAddJunk(self: *Analyzer, targets: *std.ArrayList(*prim.TargetEntry), e: *prim.Expr) PgError!i16 {
        // Structural match is limited to Vars and identical pointers;
        // other expressions get their own junk entry (planner dedups).
        for (targets.items) |te| {
            if (te.expr == e) return te.resno;
            if (te.expr.* == .var_ and e.* == .var_ and
                te.expr.var_.varno == e.var_.varno and
                te.expr.var_.varattno == e.var_.varattno and
                te.expr.var_.varlevelsup == e.var_.varlevelsup)
                return te.resno;
        }
        const resno: i16 = @intCast(targets.items.len + 1);
        try targets.append(self.arena, try self.create(prim.TargetEntry, .{
            .expr = e,
            .resno = resno,
            .resjunk = true,
        }));
        return resno;
    }

    fn transformSortClause(self: *Analyzer, lvl: *Level, sort: []const *Node, targets: *std.ArrayList(*prim.TargetEntry)) PgError![]prim.SortClause {
        var out = std.ArrayList(prim.SortClause).empty;
        for (sort) |s| {
            const sb = s.sort_by;
            var resno: i16 = undefined;
            // Ordinal: ORDER BY 1
            if (sb.node.* == .a_const and sb.node.a_const.val == .ival) {
                const n = sb.node.a_const.val.ival;
                var visible: i64 = 0;
                var found: ?i16 = null;
                for (targets.items) |te| {
                    if (te.resjunk) continue;
                    visible += 1;
                    if (visible == n) found = te.resno;
                }
                resno = found orelse
                    return elog.ereportError(elog.makeSqlstate("42P10"), "ORDER BY position {d} is not in select list", .{n});
            } else if (sb.node.* == .column_ref and !isStarRef(sb.node) and
                sb.node.column_ref.fields.len == 1 and sb.node.column_ref.fields[0].* == .string and
                self.findOutputColumn(targets.items, sb.node.column_ref.fields[0].string.sval) != null)
            {
                // Output column name takes precedence (PostgreSQL rule).
                resno = self.findOutputColumn(targets.items, sb.node.column_ref.fields[0].string.sval).?;
            } else {
                const e = try self.transformExpr(lvl, sb.node, null);
                resno = try self.findOrAddJunk(targets, e);
            }
            const desc = sb.sortby_dir == .desc;
            const nulls_first = switch (sb.sortby_nulls) {
                .first => true,
                .last => false,
                .default => desc, // NULLS LAST for ASC, FIRST for DESC
            };
            try out.append(self.arena, .{
                .resno = resno,
                .sortop = if (desc) ">" else "<",
                .nulls_first = nulls_first,
                .reverse = desc,
            });
        }
        return out.toOwnedSlice(self.arena);
    }

    fn findOutputColumn(self: *Analyzer, targets: []const *prim.TargetEntry, name: []const u8) ?i16 {
        _ = self;
        var found: ?i16 = null;
        for (targets) |te| {
            if (te.resjunk) continue;
            if (te.resname) |rn| if (std.mem.eql(u8, rn, name)) {
                if (found != null) return null; // ambiguous: fall through to expr
                found = te.resno;
            };
        }
        return found;
    }

    fn transformGroupClause(self: *Analyzer, lvl: *Level, group: []const *Node, targets: *std.ArrayList(*prim.TargetEntry)) PgError![]prim.GroupClause {
        var out = std.ArrayList(prim.GroupClause).empty;
        lvl.agg_forbidden = "GROUP BY";
        defer lvl.agg_forbidden = null;
        for (group) |g| {
            var resno: i16 = undefined;
            if (g.* == .a_const and g.a_const.val == .ival) {
                const n = g.a_const.val.ival;
                var visible: i64 = 0;
                var found: ?i16 = null;
                for (targets.items) |te| {
                    if (te.resjunk) continue;
                    visible += 1;
                    if (visible == n) found = te.resno;
                }
                resno = found orelse
                    return elog.ereportError(elog.makeSqlstate("42P10"), "GROUP BY position {d} is not in select list", .{n});
            } else if (g.* == .column_ref and !isStarRef(g) and
                g.column_ref.fields.len == 1 and g.column_ref.fields[0].* == .string and
                self.findOutputColumn(targets.items, g.column_ref.fields[0].string.sval) != null)
            {
                resno = self.findOutputColumn(targets.items, g.column_ref.fields[0].string.sval).?;
            } else {
                const e = try self.transformExpr(lvl, g, null);
                resno = try self.findOrAddJunk(targets, e);
            }
            try out.append(self.arena, .{ .resno = resno });
        }
        return out.toOwnedSlice(self.arena);
    }

    fn transformLimit(self: *Analyzer, lvl: *Level, node: ?*Node) PgError!?*prim.Expr {
        const n = node orelse return null;
        const e = try self.transformExpr(lvl, n, null);
        const t = prim.exprType(e);
        if (t != UNKNOWNOID and !isInteger(t))
            return elog.ereportError(elog.Sqlstate.datatype_mismatch, "argument of LIMIT must be integer, not type {s}", .{typeName(t)});
        return try self.coerce(e, types.INT8OID, -1, .implicit);
    }

    // -- SELECT -------------------------------------------------------------
    fn analyzeSelect(self: *Analyzer, sel: *parsenodes.SelectStmt) PgError!*prim.Query {
        if (sel.op != .none) return self.analyzeSetOp(sel);
        if (sel.values.len > 0) return self.analyzeValues(sel);

        const lvl = try self.pushLevel();
        defer self.popLevel();

        var fromlist = std.ArrayList(*prim.JoinTree).empty;
        for (sel.from_clause) |item|
            try fromlist.append(self.arena, try self.transformFromItem(lvl, item));

        var quals: ?*prim.Expr = null;
        if (sel.where_clause) |w| {
            lvl.agg_forbidden = "WHERE";
            quals = try self.coerceToBool(try self.transformExpr(lvl, w, null), "WHERE");
            lvl.agg_forbidden = null;
        }

        const target_slice = try self.transformTargetList(lvl, sel.target_list);
        var targets = std.ArrayList(*prim.TargetEntry).empty;
        try targets.appendSlice(self.arena, target_slice);

        const group_clause = try self.transformGroupClause(lvl, sel.group_clause, &targets);

        var having: ?*prim.Expr = null;
        if (sel.having_clause) |h|
            having = try self.coerceToBool(try self.transformExpr(lvl, h, null), "HAVING");

        const sort_clause = try self.transformSortClause(lvl, sel.sort_clause, &targets);
        const limit_count = try self.transformLimit(lvl, sel.limit_count);
        const limit_offset = try self.transformLimit(lvl, sel.limit_offset);

        const jointree = try self.create(prim.JoinTree, .{ .from_expr = try self.create(prim.FromExpr, .{
            .fromlist = try fromlist.toOwnedSlice(self.arena),
            .quals = quals,
        }) });

        return self.create(prim.Query, .{
            .command_type = .select,
            .rtable = try lvl.rtable.toOwnedSlice(self.arena),
            .jointree = jointree,
            .target_list = try targets.toOwnedSlice(self.arena),
            .group_clause = group_clause,
            .having_quals = having,
            .sort_clause = sort_clause,
            .limit_count = limit_count,
            .limit_offset = limit_offset,
            .distinct = sel.distinct,
            .has_aggs = lvl.has_aggs,
            .has_sub_links = lvl.has_sub_links,
        });
    }

    fn analyzeValues(self: *Analyzer, sel: *parsenodes.SelectStmt) PgError!*prim.Query {
        const lvl = try self.pushLevel();
        defer self.popLevel();
        const rows = try self.transformValuesRows(lvl, sel.values, null);
        // Output columns from the first row's resolved types.
        var targets = std.ArrayList(*prim.TargetEntry).empty;
        for (rows[0], 0..) |e, i| {
            try targets.append(self.arena, try self.create(prim.TargetEntry, .{
                .expr = e,
                .resno = @intCast(i + 1),
                .resname = try std.fmt.allocPrint(self.arena, "column{d}", .{i + 1}),
            }));
        }
        const rte = try self.create(prim.RangeTblEntry, .{
            .kind = .values,
            .aliasname = "*VALUES*",
            .values_lists = rows,
        });
        _ = try self.addRTE(lvl, rte, true);
        return self.create(prim.Query, .{
            .command_type = .select,
            .rtable = try lvl.rtable.toOwnedSlice(self.arena),
            .target_list = try targets.toOwnedSlice(self.arena),
            .values_lists = rows,
            .has_sub_links = lvl.has_sub_links,
        });
    }

    /// VALUES rows with per-column common-type resolution. When
    /// `target_types` is given (INSERT), each column coerces to it
    /// (assignment context).
    fn transformValuesRows(self: *Analyzer, lvl: *Level, values: []const *Node, target_types: ?[]const ResolvedType) PgError![]const []const *prim.Expr {
        var rows = std.ArrayList([]const *prim.Expr).empty;
        var ncols: usize = 0;
        for (values) |row_node| {
            const items = row_node.values_row.items;
            if (ncols == 0) ncols = items.len;
            if (items.len != ncols)
                return elog.ereportError(elog.makeSqlstate("42601"), "VALUES lists must all be the same length", .{});
            var row = std.ArrayList(*prim.Expr).empty;
            for (items) |item| try row.append(self.arena, try self.transformExpr(lvl, item, null));
            try rows.append(self.arena, try row.toOwnedSlice(self.arena));
        }
        if (rows.items.len == 0) return rows.toOwnedSlice(self.arena);
        // Resolve each column to a common (or target) type.
        for (0..ncols) |c| {
            var common: Oid = UNKNOWNOID;
            if (target_types) |tt| {
                common = tt[c].oid;
            } else {
                for (rows.items) |row| {
                    const t = prim.exprType(row[c]);
                    const merged = commonType(common, t);
                    if (merged == InvalidOid)
                        return elog.ereportError(elog.Sqlstate.datatype_mismatch, "VALUES types {s} and {s} cannot be matched", .{ typeName(common), typeName(t) });
                    common = merged;
                }
                if (common == UNKNOWNOID) common = types.TEXTOID;
            }
            for (rows.items) |row| {
                const typmod: i32 = if (target_types) |tt| tt[c].typmod else -1;
                const ctx: CoerceContext = if (target_types != null) .assignment else .implicit;
                @constCast(row)[c] = try self.coerce(row[c], common, typmod, ctx);
            }
        }
        return rows.toOwnedSlice(self.arena);
    }

    fn analyzeSetOp(self: *Analyzer, sel: *parsenodes.SelectStmt) PgError!*prim.Query {
        const larg = try self.analyzeSelect(sel.larg.?);
        const rarg = try self.analyzeSelect(sel.rarg.?);
        const lcols = visibleTargets(larg);
        const rcols = visibleTargets(rarg);
        if (lcols.len != rcols.len)
            return elog.ereportError(elog.makeSqlstate("42601"), "each {s} query must have the same number of columns", .{switch (sel.op) {
                .union_op => "UNION",
                .intersect_op => "INTERSECT",
                .except_op => "EXCEPT",
                .none => unreachable,
            }});
        var targets = std.ArrayList(*prim.TargetEntry).empty;
        for (lcols, rcols, 0..) |lt, rt, i| {
            const common = commonType(prim.exprType(lt.expr), prim.exprType(rt.expr));
            if (common == InvalidOid)
                return elog.ereportError(elog.Sqlstate.datatype_mismatch, "{s} types {s} and {s} cannot be matched", .{
                    switch (sel.op) {
                        .union_op => "UNION",
                        .intersect_op => "INTERSECT",
                        .except_op => "EXCEPT",
                        .none => unreachable,
                    },
                    typeName(prim.exprType(lt.expr)),
                    typeName(prim.exprType(rt.expr)),
                });
            lt.expr = try self.coerce(lt.expr, common, -1, .implicit);
            rt.expr = try self.coerce(rt.expr, common, -1, .implicit);
            try targets.append(self.arena, try self.create(prim.TargetEntry, .{
                .expr = lt.expr,
                .resno = @intCast(i + 1),
                .resname = lt.resname,
            }));
        }
        // Sort/limit apply to the combined result; sort keys refer to
        // output columns by ordinal or name.
        const lvl = try self.pushLevel();
        defer self.popLevel();
        const sort_clause = try self.transformSortClause(lvl, sel.sort_clause, &targets);
        return self.create(prim.Query, .{
            .command_type = .select,
            .target_list = try targets.toOwnedSlice(self.arena),
            .sort_clause = sort_clause,
            .limit_count = try self.transformLimit(lvl, sel.limit_count),
            .limit_offset = try self.transformLimit(lvl, sel.limit_offset),
            .set_op = sel.op,
            .set_all = sel.all,
            .larg = larg,
            .rarg = rarg,
            .has_aggs = larg.has_aggs or rarg.has_aggs,
            .has_sub_links = larg.has_sub_links or rarg.has_sub_links,
        });
    }

    fn visibleTargets(q: *prim.Query) []*prim.TargetEntry {
        // target_list is arena-owned and mutable despite the const slice.
        var n: usize = 0;
        for (q.target_list) |te| if (!te.resjunk) {
            n += 1;
        };
        const buf = @constCast(q.target_list);
        var i: usize = 0;
        for (q.target_list) |te| if (!te.resjunk) {
            buf[i] = te;
            i += 1;
        };
        return buf[0..n];
    }

    // -- DML ------------------------------------------------------------------
    /// Resolve INSERT/UPDATE target column list to ColumnInfos.
    fn resolveTargetColumns(self: *Analyzer, rel: RelationInfo, cols: []const []const u8) PgError![]prim.ColumnInfo {
        var out = std.ArrayList(prim.ColumnInfo).empty;
        if (cols.len == 0) {
            for (rel.columns) |c| if (!c.attisdropped) try out.append(self.arena, c);
            return out.toOwnedSlice(self.arena);
        }
        for (cols) |name| {
            var found: ?prim.ColumnInfo = null;
            for (rel.columns) |c| {
                if (!c.attisdropped and std.mem.eql(u8, c.name, name)) found = c;
            }
            const col = found orelse
                return elog.ereportError(elog.Sqlstate.undefined_column, "column \"{s}\" of relation \"{s}\" does not exist", .{ name, rel.name });
            for (out.items) |prev| {
                if (prev.attnum == col.attnum)
                    return elog.ereportError(elog.makeSqlstate("42701"), "column \"{s}\" specified more than once", .{name});
            }
            try out.append(self.arena, col);
        }
        return out.toOwnedSlice(self.arena);
    }

    fn analyzeInsert(self: *Analyzer, ins: *parsenodes.InsertStmt) PgError!*prim.Query {
        const lvl = try self.pushLevel();
        defer self.popLevel();
        const rel = try self.lookupRelation(ins.relation);
        const result_idx = try self.addRangeVar(lvl, ins.relation, false);
        const target_cols = try self.resolveTargetColumns(rel, ins.cols);

        var values_lists: []const []const *prim.Expr = &.{};
        var select_query: ?*prim.Query = null;
        var source_exprs: []const *prim.Expr = &.{};

        if (ins.values.len > 0) {
            const tt = try self.arena.alloc(ResolvedType, target_cols.len);
            for (target_cols, 0..) |c, i| tt[i] = .{ .oid = c.type_oid, .typmod = c.typmod };
            // Column-count check before transforming.
            if (ins.values[0].values_row.items.len != target_cols.len)
                return elog.ereportError(elog.makeSqlstate("42601"), "INSERT has more expressions than target columns", .{});
            values_lists = try self.transformValuesRows(lvl, ins.values, tt);
            source_exprs = values_lists[0];
        } else if (ins.select_stmt) |sel| {
            select_query = try self.analyzeSelect(sel);
            const scols = visibleTargets(select_query.?);
            if (scols.len != target_cols.len)
                return elog.ereportError(elog.makeSqlstate("42601"), "INSERT has more expressions than target columns", .{});
            var exprs = std.ArrayList(*prim.Expr).empty;
            for (scols, target_cols) |te, col| {
                te.expr = try self.coerce(te.expr, col.type_oid, col.typmod, .assignment);
                try exprs.append(self.arena, te.expr);
            }
            source_exprs = try exprs.toOwnedSlice(self.arena);
        } else {
            return elog.ereportError(elog.Sqlstate.feature_not_supported, "INSERT without VALUES or SELECT is not supported", .{});
        }

        // Target list: one entry per table column (source expr or NULL
        // default), resno = attnum, as PostgreSQL builds it.
        var targets = std.ArrayList(*prim.TargetEntry).empty;
        for (rel.columns) |col| {
            if (col.attisdropped) continue;
            var e: ?*prim.Expr = null;
            for (target_cols, 0..) |tc, i| {
                if (tc.attnum == col.attnum) e = source_exprs[i];
            }
            try targets.append(self.arena, try self.create(prim.TargetEntry, .{
                .expr = e orelse try self.nullConst(col.type_oid),
                .resno = col.attnum,
                .resname = col.name,
            }));
        }

        // RETURNING sees the result relation.
        var returning: []*prim.TargetEntry = &.{};
        if (ins.returning_list.len > 0) {
            try lvl.namespace.append(self.arena, result_idx);
            returning = try self.transformTargetList(lvl, ins.returning_list);
            _ = lvl.namespace.pop();
        }

        return self.create(prim.Query, .{
            .command_type = .insert,
            .result_relation = result_idx,
            .rtable = try lvl.rtable.toOwnedSlice(self.arena),
            .target_list = try targets.toOwnedSlice(self.arena),
            .returning_list = returning,
            .values_lists = values_lists,
            .select_query = select_query,
            .has_sub_links = lvl.has_sub_links,
        });
    }

    fn analyzeUpdate(self: *Analyzer, upd: *parsenodes.UpdateStmt) PgError!*prim.Query {
        const lvl = try self.pushLevel();
        defer self.popLevel();
        const rel = try self.lookupRelation(upd.relation);
        const result_idx = try self.addRangeVar(lvl, upd.relation, true);

        var fromlist = std.ArrayList(*prim.JoinTree).empty;
        try fromlist.append(self.arena, try self.create(prim.JoinTree, .{ .range_tbl_ref = result_idx }));
        for (upd.from_clause) |item|
            try fromlist.append(self.arena, try self.transformFromItem(lvl, item));

        var quals: ?*prim.Expr = null;
        if (upd.where_clause) |w| {
            lvl.agg_forbidden = "WHERE";
            quals = try self.coerceToBool(try self.transformExpr(lvl, w, null), "WHERE");
            lvl.agg_forbidden = null;
        }

        var targets = std.ArrayList(*prim.TargetEntry).empty;
        for (upd.target_list) |t| {
            const rt = t.res_target;
            const colname = rt.name orelse
                return elog.ereportError(elog.Sqlstate.syntax_error, "UPDATE target without column", .{});
            var found: ?prim.ColumnInfo = null;
            for (rel.columns) |c| {
                if (!c.attisdropped and std.mem.eql(u8, c.name, colname)) found = c;
            }
            const col = found orelse
                return elog.ereportError(elog.Sqlstate.undefined_column, "column \"{s}\" of relation \"{s}\" does not exist", .{ colname, rel.name });
            for (targets.items) |prev| {
                if (prev.resno == col.attnum)
                    return elog.ereportError(elog.makeSqlstate("42701"), "multiple assignments to same column \"{s}\"", .{colname});
            }
            const e = try self.transformExpr(lvl, rt.val.?, null);
            const coerced = try self.coerce(e, col.type_oid, col.typmod, .assignment);
            try targets.append(self.arena, try self.create(prim.TargetEntry, .{
                .expr = coerced,
                .resno = col.attnum,
                .resname = col.name,
            }));
        }

        var returning: []*prim.TargetEntry = &.{};
        if (upd.returning_list.len > 0)
            returning = try self.transformTargetList(lvl, upd.returning_list);

        const jointree = try self.create(prim.JoinTree, .{ .from_expr = try self.create(prim.FromExpr, .{
            .fromlist = try fromlist.toOwnedSlice(self.arena),
            .quals = quals,
        }) });
        return self.create(prim.Query, .{
            .command_type = .update,
            .result_relation = result_idx,
            .rtable = try lvl.rtable.toOwnedSlice(self.arena),
            .jointree = jointree,
            .target_list = try targets.toOwnedSlice(self.arena),
            .returning_list = returning,
            .has_sub_links = lvl.has_sub_links,
        });
    }

    fn analyzeDelete(self: *Analyzer, del: *parsenodes.DeleteStmt) PgError!*prim.Query {
        const lvl = try self.pushLevel();
        defer self.popLevel();
        const result_idx = try self.addRangeVar(lvl, del.relation, true);

        var fromlist = std.ArrayList(*prim.JoinTree).empty;
        try fromlist.append(self.arena, try self.create(prim.JoinTree, .{ .range_tbl_ref = result_idx }));
        for (del.using_clause) |item|
            try fromlist.append(self.arena, try self.transformFromItem(lvl, item));

        var quals: ?*prim.Expr = null;
        if (del.where_clause) |w| {
            lvl.agg_forbidden = "WHERE";
            quals = try self.coerceToBool(try self.transformExpr(lvl, w, null), "WHERE");
            lvl.agg_forbidden = null;
        }

        var returning: []*prim.TargetEntry = &.{};
        if (del.returning_list.len > 0)
            returning = try self.transformTargetList(lvl, del.returning_list);

        const jointree = try self.create(prim.JoinTree, .{ .from_expr = try self.create(prim.FromExpr, .{
            .fromlist = try fromlist.toOwnedSlice(self.arena),
            .quals = quals,
        }) });
        return self.create(prim.Query, .{
            .command_type = .delete,
            .result_relation = result_idx,
            .rtable = try lvl.rtable.toOwnedSlice(self.arena),
            .jointree = jointree,
            .returning_list = returning,
            .has_sub_links = lvl.has_sub_links,
        });
    }

    // -- DDL ------------------------------------------------------------------
    fn analyzeCreateTable(self: *Analyzer, cs: *parsenodes.CreateStmt) PgError!*CreateTableStmt {
        var columns = std.ArrayList(ResolvedColumn).empty;
        var constraints = std.ArrayList(ResolvedConstraint).empty;
        // Level with a synthetic RTE so CHECK/DEFAULT can reference
        // columns (DEFAULT normally cannot, CHECK can).
        const lvl = try self.pushLevel();
        defer self.popLevel();

        for (cs.table_elts) |elt| {
            switch (elt.*) {
                .column_def => |cd| {
                    const rt = try self.resolveTypeName(cd.type_name);
                    for (columns.items) |prev| {
                        if (std.mem.eql(u8, prev.name, cd.colname))
                            return elog.ereportError(elog.makeSqlstate("42701"), "column \"{s}\" specified more than once", .{cd.colname});
                    }
                    var col = ResolvedColumn{
                        .name = cd.colname,
                        .type_oid = rt.oid,
                        .typmod = rt.typmod,
                    };
                    for (cd.constraints) |cnode| {
                        const con = cnode.constraint;
                        switch (con.contype) {
                            .not_null => col.not_null = true,
                            .primary_key => {
                                col.primary_key = true;
                                col.not_null = true;
                            },
                            .unique => col.unique = true,
                            .null_constraint => {},
                            .default => {
                                if (con.raw_expr) |de| {
                                    const e = try self.transformExpr(lvl, de, null);
                                    col.default_expr = try self.coerce(e, rt.oid, rt.typmod, .assignment);
                                }
                            },
                            .check => {
                                if (con.raw_expr) |ce| {
                                    // CHECK sees the table's columns so
                                    // far plus this one.
                                    try self.installCheckRTE(lvl, cs.relation.relname, columns.items, col);
                                    const e = try self.transformExpr(lvl, ce, null);
                                    col.check_expr = try self.coerceToBool(e, "CHECK");
                                    lvl.rtable.items.len = 0;
                                    lvl.namespace.items.len = 0;
                                }
                            },
                        }
                    }
                    try columns.append(self.arena, col);
                },
                .constraint => |con| {
                    var rc = ResolvedConstraint{
                        .contype = con.contype,
                        .conname = con.conname,
                        .keys = con.keys,
                    };
                    if (con.contype == .check) {
                        if (con.raw_expr) |ce| {
                            try self.installCheckRTE(lvl, cs.relation.relname, columns.items, null);
                            const e = try self.transformExpr(lvl, ce, null);
                            rc.check_expr = try self.coerceToBool(e, "CHECK");
                            lvl.rtable.items.len = 0;
                            lvl.namespace.items.len = 0;
                        }
                    }
                    try constraints.append(self.arena, rc);
                },
                else => return elog.ereportError(elog.Sqlstate.feature_not_supported, "unsupported CREATE TABLE element", .{}),
            }
        }
        if (columns.items.len == 0)
            return elog.ereportError(elog.Sqlstate.syntax_error, "CREATE TABLE must have at least one column", .{});
        return self.create(CreateTableStmt, .{
            .schema = cs.relation.schemaname,
            .relname = cs.relation.relname,
            .columns = try columns.toOwnedSlice(self.arena),
            .constraints = try constraints.toOwnedSlice(self.arena),
            .if_not_exists = cs.if_not_exists,
            .temp = cs.temp,
            .unlogged = cs.unlogged,
            .options = cs.options,
        });
    }

    fn installCheckRTE(self: *Analyzer, lvl: *Level, relname: []const u8, cols: []const ResolvedColumn, extra: ?ResolvedColumn) PgError!void {
        var infos = std.ArrayList(prim.ColumnInfo).empty;
        for (cols, 0..) |c, i| try infos.append(self.arena, .{
            .name = c.name,
            .type_oid = c.type_oid,
            .typmod = c.typmod,
            .attnum = @intCast(i + 1),
        });
        if (extra) |c| try infos.append(self.arena, .{
            .name = c.name,
            .type_oid = c.type_oid,
            .typmod = c.typmod,
            .attnum = @intCast(infos.items.len + 1),
        });
        const rte = try self.create(prim.RangeTblEntry, .{
            .kind = .relation,
            .aliasname = relname,
            .columns = try infos.toOwnedSlice(self.arena),
        });
        _ = try self.addRTE(lvl, rte, true);
    }

    fn analyzeCreateIndex(self: *Analyzer, is: *parsenodes.IndexStmt) PgError!*CreateIndexStmt {
        const lvl = try self.pushLevel();
        defer self.popLevel();
        const rel = try self.lookupRelation(is.relation);
        _ = try self.addRangeVar(lvl, is.relation, true);
        var attnos = std.ArrayList(i16).empty;
        var exprs = std.ArrayList(?*prim.Expr).empty;
        for (is.index_params) |p| {
            const elem = p.index_elem;
            if (elem.name) |colname| {
                var found: ?prim.ColumnInfo = null;
                for (rel.columns) |c| {
                    if (!c.attisdropped and std.mem.eql(u8, c.name, colname)) found = c;
                }
                const col = found orelse
                    return elog.ereportError(elog.Sqlstate.undefined_column, "column \"{s}\" does not exist", .{colname});
                try attnos.append(self.arena, col.attnum);
                try exprs.append(self.arena, null);
            } else if (elem.expr) |e| {
                lvl.agg_forbidden = "index expression";
                const te = try self.transformExpr(lvl, e, null);
                lvl.agg_forbidden = null;
                try attnos.append(self.arena, 0);
                try exprs.append(self.arena, te);
            }
        }
        var where: ?*prim.Expr = null;
        if (is.where_clause) |w| {
            lvl.agg_forbidden = "index predicate";
            where = try self.coerceToBool(try self.transformExpr(lvl, w, null), "WHERE");
            lvl.agg_forbidden = null;
        }
        return self.create(CreateIndexStmt, .{
            .idxname = is.idxname,
            .relid = rel.oid,
            .relname = rel.name,
            .attnos = try attnos.toOwnedSlice(self.arena),
            .exprs = try exprs.toOwnedSlice(self.arena),
            .unique = is.unique,
            .if_not_exists = is.if_not_exists,
            .where_clause = where,
        });
    }

    fn analyzeAlterTable(self: *Analyzer, at: *parsenodes.AlterTableStmt) PgError!*AlterTableStmt {
        const rel = try self.lookupRelation(at.relation);
        var cmds = std.ArrayList(AlterTableStmt.Cmd).empty;
        for (at.cmds) |cnode| {
            const cmd = cnode.alter_table_cmd;
            var out = AlterTableStmt.Cmd{
                .subtype = cmd.subtype,
                .name = cmd.name,
                .if_exists = cmd.if_exists,
            };
            switch (cmd.subtype) {
                .add_primary_key, .add_unique => {
                    const con = cmd.def.?.constraint;
                    // Validate key columns exist.
                    for (con.keys) |k| {
                        var found = false;
                        for (rel.columns) |c| {
                            if (!c.attisdropped and std.mem.eql(u8, c.name, k)) found = true;
                        }
                        if (!found)
                            return elog.ereportError(elog.Sqlstate.undefined_column, "column \"{s}\" of relation \"{s}\" does not exist", .{ k, rel.name });
                    }
                    out.constraint = .{
                        .contype = con.contype,
                        .conname = con.conname,
                        .keys = con.keys,
                    };
                },
                .add_column => {
                    const cd = cmd.def.?.column_def;
                    const rt = try self.resolveTypeName(cd.type_name);
                    out.column = .{
                        .name = cd.colname,
                        .type_oid = rt.oid,
                        .typmod = rt.typmod,
                    };
                },
                .drop_column => {},
            }
            try cmds.append(self.arena, out);
        }
        return self.create(AlterTableStmt, .{
            .relid = rel.oid,
            .relname = rel.name,
            .cmds = try cmds.toOwnedSlice(self.arena),
        });
    }

    fn analyzeDrop(self: *Analyzer, ds: *parsenodes.DropStmt) PgError!*DropStmt {
        var objects = std.ArrayList(DropStmt.Object).empty;
        for (ds.objects) |o| {
            const rv = o.range_var;
            var oid: Oid = InvalidOid;
            if (ds.remove_type != .database) {
                if (self.provider.lookup_relation(self.provider.ctx, rv.schemaname, rv.relname)) |rel| {
                    oid = rel.oid;
                } else if (!ds.if_exists) {
                    return elog.ereportError(elog.Sqlstate.undefined_table, "{s} \"{s}\" does not exist", .{
                        if (ds.remove_type == .index) "index" else "table",
                        rv.relname,
                    });
                }
            }
            try objects.append(self.arena, .{
                .schema = rv.schemaname,
                .name = rv.relname,
                .oid = oid,
            });
        }
        return self.create(DropStmt, .{
            .objects = try objects.toOwnedSlice(self.arena),
            .if_exists = ds.if_exists,
            .remove_type = ds.remove_type,
        });
    }

    fn analyzeCopy(self: *Analyzer, cs: *parsenodes.CopyStmt) PgError!*CopyStmt {
        const rel = try self.lookupRelation(cs.relation);
        const cols = try self.resolveTargetColumns(rel, cs.attlist);
        const attnos = try self.arena.alloc(i16, cols.len);
        for (cols, 0..) |c, i| attnos[i] = c.attnum;
        return self.create(CopyStmt, .{
            .relid = rel.oid,
            .relname = rel.name,
            .attnos = attnos,
            .is_from = cs.is_from,
            .filename = cs.filename,
            .options = cs.options,
        });
    }

    // -- dispatch -------------------------------------------------------------
    fn analyzeStmt(self: *Analyzer, stmt: *Node) PgError!AnalyzedStmt {
        switch (stmt.*) {
            .select_stmt => |sel| return .{ .query = try self.analyzeSelect(sel) },
            .insert_stmt => |ins| return .{ .query = try self.analyzeInsert(ins) },
            .update_stmt => |upd| return .{ .query = try self.analyzeUpdate(upd) },
            .delete_stmt => |del| return .{ .query = try self.analyzeDelete(del) },
            .create_stmt => |cs| return .{ .create_table = try self.analyzeCreateTable(cs) },
            .index_stmt => |is| return .{ .create_index = try self.analyzeCreateIndex(is) },
            .alter_table_stmt => |at| return .{ .alter_table = try self.analyzeAlterTable(at) },
            .drop_stmt => |ds| return .{ .drop_stmt = try self.analyzeDrop(ds) },
            .copy_stmt => |cs| return .{ .copy_stmt = try self.analyzeCopy(cs) },
            .explain_stmt => |es| return .{ .explain = try self.create(ExplainStmt, .{
                .inner = try self.analyzeStmt(es.query),
                .options = es.options,
            }) },
            // Utility pass-through: transaction control, CREATE
            // DATABASE, VACUUM, TRUNCATE, SET/SHOW. Relation existence
            // for VACUUM/TRUNCATE is validated here so errors match
            // PostgreSQL timing.
            .vacuum_stmt => |vs| {
                for (vs.rels) |r| _ = try self.lookupRelation(r.range_var);
                return .{ .utility = stmt };
            },
            .truncate_stmt => |ts| {
                for (ts.relations) |r| _ = try self.lookupRelation(r.range_var);
                return .{ .utility = stmt };
            },
            .transaction_stmt, .createdb_stmt, .variable_set_stmt, .variable_show_stmt => return .{ .utility = stmt },
            else => return elog.ereportError(elog.Sqlstate.feature_not_supported, "unsupported statement", .{}),
        }
    }
};

// ---------------------------------------------------------------------
// Tests: fake catalog with the pgbench tables (design/06 section 2)
// plus a small users/orders pair for joins and subqueries.
// ---------------------------------------------------------------------

const testing = std.testing;
const parser = @import("parser.zig");

const FakeCatalog = struct {
    const Col = prim.ColumnInfo;
    fn cols(comptime defs: []const struct { []const u8, Oid, i32 }) []const Col {
        comptime {
            var out: [defs.len]Col = undefined;
            for (defs, 0..) |d, i| out[i] = .{
                .name = d[0],
                .type_oid = d[1],
                .typmod = d[2],
                .attnum = @intCast(i + 1),
            };
            const final = out;
            return &final;
        }
    }
    const tables = [_]RelationInfo{
        .{ .oid = 16384, .name = "pgbench_branches", .columns = cols(&.{
            .{ "bid", types.INT4OID, -1 },
            .{ "bbalance", types.INT4OID, -1 },
            .{ "filler", types.BPCHAROID, 92 },
        }) },
        .{ .oid = 16385, .name = "pgbench_tellers", .columns = cols(&.{
            .{ "tid", types.INT4OID, -1 },
            .{ "bid", types.INT4OID, -1 },
            .{ "tbalance", types.INT4OID, -1 },
            .{ "filler", types.BPCHAROID, 88 },
        }) },
        .{ .oid = 16386, .name = "pgbench_accounts", .columns = cols(&.{
            .{ "aid", types.INT4OID, -1 },
            .{ "bid", types.INT4OID, -1 },
            .{ "abalance", types.INT4OID, -1 },
            .{ "filler", types.BPCHAROID, 88 },
        }) },
        .{ .oid = 16387, .name = "pgbench_history", .columns = cols(&.{
            .{ "tid", types.INT4OID, -1 },
            .{ "bid", types.INT4OID, -1 },
            .{ "aid", types.INT4OID, -1 },
            .{ "delta", types.INT4OID, -1 },
            .{ "mtime", types.TIMESTAMPOID, -1 },
            .{ "filler", types.BPCHAROID, 26 },
        }) },
        .{ .oid = 16388, .name = "users", .columns = cols(&.{
            .{ "id", types.INT8OID, -1 },
            .{ "name", types.TEXTOID, -1 },
            .{ "age", types.INT2OID, -1 },
            .{ "active", types.BOOLOID, -1 },
        }) },
        .{ .oid = 16389, .name = "orders", .columns = cols(&.{
            .{ "id", types.INT8OID, -1 },
            .{ "user_id", types.INT8OID, -1 },
            .{ "amount", types.FLOAT8OID, -1 },
        }) },
    };

    fn lookupRelation(_: *anyopaque, schema: ?[]const u8, name: []const u8) ?RelationInfo {
        if (schema) |s| {
            if (!std.mem.eql(u8, s, "public") and !std.mem.eql(u8, s, "pg_catalog"))
                return null;
        }
        for (tables) |t| if (std.mem.eql(u8, t.name, name)) return t;
        return null;
    }
    fn lookupType(_: *anyopaque, _: ?[]const u8, _: []const u8) ?Oid {
        return null;
    }
    fn lookupFunction(_: *anyopaque, _: ?[]const u8, _: []const u8, _: []const Oid) ?FunctionInfo {
        return null;
    }
    fn lookupOperator(_: *anyopaque, _: []const u8, _: Oid, _: Oid) ?OperatorInfo {
        return null;
    }
    fn provider() CatalogProvider {
        return .{
            .ctx = @ptrCast(@constCast(&tables)),
            .lookup_relation = lookupRelation,
            .lookup_type = lookupType,
            .lookup_function = lookupFunction,
            .lookup_operator = lookupOperator,
        };
    }
};

fn analyzeSql(arena: Allocator, sql: [:0]const u8) !AnalyzeResult {
    var info: parser.SyntaxErrorInfo = undefined;
    const result = try parser.parseStmts(arena, sql, &info);
    try testing.expectEqual(@as(usize, 1), result.stmts.len);
    return analyze(arena, FakeCatalog.provider(), result.stmts[0], null);
}

fn analyzeSqlErr(arena: Allocator, sql: [:0]const u8, sqlstate: []const u8) !void {
    elog.flushErrorState();
    const r = analyzeSql(arena, sql);
    try testing.expectError(error.PgError, r);
    try testing.expectEqualStrings(sqlstate, elog.currentError().sqlstate.asSlice());
    elog.flushErrorState();
}

test "analyze pgbench TPC-B statements" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    // UPDATE pgbench_accounts SET abalance = abalance + $1 WHERE aid = $2
    {
        const r = try analyzeSql(arena, "UPDATE pgbench_accounts SET abalance = abalance + $1 WHERE aid = $2");
        const q = r.stmt.query;
        try testing.expectEqual(prim.CmdType.update, q.command_type);
        try testing.expectEqual(@as(u32, 1), q.result_relation);
        try testing.expectEqual(@as(Oid, 16386), q.rtable[0].relid);
        try testing.expectEqual(@as(usize, 1), q.target_list.len);
        try testing.expectEqual(@as(i16, 3), q.target_list[0].resno); // abalance
        const set_expr = q.target_list[0].expr;
        try testing.expect(set_expr.* == .op_expr);
        try testing.expectEqual(types.INT4OID, prim.exprType(set_expr));
        // Params inferred as int4 from context.
        try testing.expectEqualSlices(Oid, &.{ types.INT4OID, types.INT4OID }, r.param_types);
        const quals = q.jointree.?.from_expr.quals.?;
        try testing.expect(quals.* == .op_expr and quals.op_expr.opkind == .eq);
    }
    // SELECT abalance FROM pgbench_accounts WHERE aid = $1
    {
        const r = try analyzeSql(arena, "SELECT abalance FROM pgbench_accounts WHERE aid = $1");
        const q = r.stmt.query;
        try testing.expectEqual(prim.CmdType.select, q.command_type);
        try testing.expectEqual(@as(usize, 1), q.target_list.len);
        try testing.expectEqualStrings("abalance", q.target_list[0].resname.?);
        try testing.expectEqual(types.INT4OID, r.param_types[0]);
    }
    // INSERT INTO pgbench_history ... CURRENT_TIMESTAMP
    {
        const r = try analyzeSql(arena, "INSERT INTO pgbench_history (tid, bid, aid, delta, mtime) " ++
            "VALUES ($1, $2, $3, $4, CURRENT_TIMESTAMP)");
        const q = r.stmt.query;
        try testing.expectEqual(prim.CmdType.insert, q.command_type);
        try testing.expectEqual(@as(usize, 1), q.values_lists.len);
        try testing.expectEqual(@as(usize, 5), q.values_lists[0].len);
        const mtime = q.values_lists[0][4];
        // CURRENT_TIMESTAMP is timestamptz, coerced to timestamp column.
        try testing.expectEqual(types.TIMESTAMPOID, prim.exprType(mtime));
        try testing.expectEqual(@as(usize, 6), q.target_list.len); // incl. filler NULL
        try testing.expect(q.target_list[5].expr.* == .const_);
        try testing.expect(q.target_list[5].expr.const_.constvalue.isNull());
    }
    // UPDATE pgbench_tellers / pgbench_branches shapes
    {
        const r = try analyzeSql(arena, "UPDATE pgbench_tellers SET tbalance = tbalance + $1 WHERE tid = $2");
        try testing.expectEqual(@as(Oid, 16385), r.stmt.query.rtable[0].relid);
        const r2 = try analyzeSql(arena, "SELECT bbalance FROM pgbench_branches WHERE bid = $1");
        try testing.expectEqual(types.INT4OID, prim.exprType(r2.stmt.query.target_list[0].expr));
    }
}

test "analyze pgbench -i DDL shapes" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    {
        const r = try analyzeSql(arena, "CREATE TABLE pgbench_accounts (aid int NOT NULL, " ++
            "bid int, abalance int, filler char(84)) WITH (fillfactor=100)");
        const ct = r.stmt.create_table;
        try testing.expectEqualStrings("pgbench_accounts", ct.relname);
        try testing.expectEqual(@as(usize, 4), ct.columns.len);
        try testing.expectEqual(types.INT4OID, ct.columns[0].type_oid);
        try testing.expect(ct.columns[0].not_null);
        try testing.expectEqual(types.BPCHAROID, ct.columns[3].type_oid);
        try testing.expectEqual(@as(i32, 88), ct.columns[3].typmod); // 84+4
    }
    {
        const r = try analyzeSql(arena, "CREATE TABLE pgbench_history (tid int, bid int, aid int, " ++
            "delta int, mtime timestamp, filler char(22))");
        try testing.expectEqual(types.TIMESTAMPOID, r.stmt.create_table.columns[4].type_oid);
        try testing.expectEqual(@as(i32, 26), r.stmt.create_table.columns[5].typmod);
    }
    {
        const r = try analyzeSql(arena, "ALTER TABLE pgbench_accounts ADD PRIMARY KEY (aid)");
        const at = r.stmt.alter_table;
        try testing.expectEqual(@as(Oid, 16386), at.relid);
        try testing.expectEqual(@as(usize, 1), at.cmds.len);
        try testing.expectEqualStrings("aid", at.cmds[0].constraint.?.keys[0]);
    }
    {
        const r = try analyzeSql(arena, "DROP TABLE IF EXISTS pgbench_accounts, pgbench_branches, " ++
            "pgbench_history, pgbench_tellers");
        try testing.expectEqual(@as(usize, 4), r.stmt.drop_stmt.objects.len);
        try testing.expectEqual(@as(Oid, 16386), r.stmt.drop_stmt.objects[0].oid);
    }
    {
        const r = try analyzeSql(arena, "COPY pgbench_accounts FROM stdin WITH (freeze on)");
        try testing.expect(r.stmt.copy_stmt.is_from);
        try testing.expectEqual(@as(usize, 4), r.stmt.copy_stmt.attnos.len);
    }
    {
        const r = try analyzeSql(arena, "TRUNCATE pgbench_accounts, pgbench_branches, " ++
            "pgbench_history, pgbench_tellers");
        try testing.expect(r.stmt.utility.* == .truncate_stmt);
        const r2 = try analyzeSql(arena, "vacuum analyze pgbench_accounts");
        try testing.expect(r2.stmt.utility.* == .vacuum_stmt);
        const r3 = try analyzeSql(arena, "BEGIN");
        try testing.expect(r3.stmt.utility.* == .transaction_stmt);
    }
}

test "analyze expressions: coercion, operators, aggregates" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    // Numeric tower: int2 + int4 -> int4; int4 + float8 -> float8.
    {
        const r = try analyzeSql(arena, "SELECT age + 1, amount + 1, age + age FROM users, orders");
        const q = r.stmt.query;
        try testing.expectEqual(types.INT4OID, prim.exprType(q.target_list[0].expr));
        try testing.expectEqual(types.FLOAT8OID, prim.exprType(q.target_list[1].expr));
        try testing.expectEqual(types.INT4OID, prim.exprType(q.target_list[2].expr)); // int2+int2
    }
    // Unknown literal coerced by comparison context; LIKE; ||; IS NULL.
    {
        const r = try analyzeSql(arena, "SELECT * FROM users WHERE name = 'alice' AND name LIKE 'a%' " ++
            "AND active AND age IS NOT NULL");
        const q = r.stmt.query;
        try testing.expectEqual(@as(usize, 4), q.target_list.len); // star expanded
        const quals = q.jointree.?.from_expr.quals.?;
        try testing.expect(quals.* == .bool_expr);
    }
    {
        const r = try analyzeSql(arena, "SELECT name || '!' FROM users");
        try testing.expectEqual(types.TEXTOID, prim.exprType(r.stmt.query.target_list[0].expr));
    }
    // Aggregates + GROUP BY + HAVING + ORDER BY ordinal + LIMIT.
    {
        const r = try analyzeSql(arena, "SELECT bid, count(*), sum(abalance), avg(abalance) " ++
            "FROM pgbench_accounts GROUP BY bid HAVING count(*) > 10 ORDER BY 2 DESC LIMIT 5");
        const q = r.stmt.query;
        try testing.expect(q.has_aggs);
        try testing.expectEqual(types.INT8OID, prim.exprType(q.target_list[1].expr));
        try testing.expectEqual(types.INT8OID, prim.exprType(q.target_list[2].expr));
        try testing.expectEqual(types.FLOAT8OID, prim.exprType(q.target_list[3].expr));
        try testing.expectEqual(@as(usize, 1), q.group_clause.len);
        try testing.expectEqual(@as(usize, 1), q.sort_clause.len);
        try testing.expect(q.sort_clause[0].reverse);
        try testing.expect(q.limit_count != null);
        try testing.expectEqual(types.INT8OID, prim.exprType(q.limit_count.?));
    }
    // CASE / COALESCE / casts / subqueries.
    {
        const r = try analyzeSql(arena, "SELECT CASE WHEN age > 18 THEN 'adult' ELSE 'minor' END, " ++
            "coalesce(name, 'anon'), age::bigint, '42'::int FROM users " ++
            "WHERE id IN (SELECT user_id FROM orders WHERE amount > 100) " ++
            "AND EXISTS (SELECT 1 FROM orders o WHERE o.user_id = users.id)");
        const q = r.stmt.query;
        try testing.expectEqual(types.TEXTOID, prim.exprType(q.target_list[0].expr));
        try testing.expectEqual(types.TEXTOID, prim.exprType(q.target_list[1].expr));
        try testing.expectEqual(types.INT8OID, prim.exprType(q.target_list[2].expr));
        try testing.expectEqual(types.INT4OID, prim.exprType(q.target_list[3].expr));
        try testing.expectEqual(@as(i64, 42), q.target_list[3].expr.const_.constvalue.int);
        try testing.expect(q.has_sub_links);
    }
    // Join with ON, qualified refs, alias.
    {
        const r = try analyzeSql(arena, "SELECT u.name, o.amount FROM users u JOIN orders o " ++
            "ON o.user_id = u.id WHERE u.active = true");
        const q = r.stmt.query;
        try testing.expectEqual(@as(usize, 2), q.rtable.len);
        try testing.expect(q.jointree.?.from_expr.fromlist[0].* == .join_expr);
    }
    // INSERT ... SELECT, DELETE ... USING, RETURNING, set op, VALUES.
    {
        const r = try analyzeSql(arena, "INSERT INTO orders (id, user_id, amount) " ++
            "SELECT id, id, 1.5 FROM users RETURNING id");
        try testing.expect(r.stmt.query.select_query != null);
        try testing.expectEqual(@as(usize, 1), r.stmt.query.returning_list.len);
        const r2 = try analyzeSql(arena, "DELETE FROM orders USING users WHERE orders.user_id = users.id");
        try testing.expectEqual(prim.CmdType.delete, r2.stmt.query.command_type);
        const r3 = try analyzeSql(arena, "SELECT aid FROM pgbench_accounts UNION ALL SELECT tid FROM pgbench_tellers ORDER BY 1");
        try testing.expect(r3.stmt.query.set_op == .union_op);
        const r4 = try analyzeSql(arena, "VALUES (1, 'a'), (2, 'b')");
        try testing.expectEqual(types.INT4OID, prim.exprType(r4.stmt.query.target_list[0].expr));
        try testing.expectEqual(types.TEXTOID, prim.exprType(r4.stmt.query.target_list[1].expr));
    }
}

test "analyze errors carry PostgreSQL SQLSTATEs" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    try analyzeSqlErr(arena, "SELECT * FROM nosuch", "42P01");
    try analyzeSqlErr(arena, "SELECT nosuch FROM users", "42703");
    try analyzeSqlErr(arena, "SELECT u.nosuch FROM users u", "42703");
    try analyzeSqlErr(arena, "SELECT nosuchfn(1)", "42883");
    try analyzeSqlErr(arena, "SELECT 1 + 'x'", "22P02"); // unknown literal parsed as int, as in PG
    try analyzeSqlErr(arena, "SELECT true + 1", "42883"); // operator does not exist
    try analyzeSqlErr(arena, "SELECT * FROM users WHERE age", "42804");
    try analyzeSqlErr(arena, "INSERT INTO users (id, name) VALUES ('x', 'a')", "22P02");
    try analyzeSqlErr(arena, "INSERT INTO users (id) VALUES (1, 2)", "42601");
    try analyzeSqlErr(arena, "UPDATE users SET nosuch = 1", "42703");
    try analyzeSqlErr(arena, "SELECT count(*) FROM users WHERE count(*) > 1", "42803");
    try analyzeSqlErr(arena, "CREATE TABLE t (x nosuchtype)", "42704");
    try analyzeSqlErr(arena, "SELECT id FROM users, orders", "42702"); // ambiguous
    // Message wording spot checks.
    elog.flushErrorState();
    _ = analyzeSql(arena, "SELECT * FROM nosuch") catch {};
    try testing.expectEqualStrings("relation \"nosuch\" does not exist", elog.currentError().message());
    elog.flushErrorState();
}
