// Port of: src/include/nodes/primnodes.h + parsenodes.h (Query,
// RangeTblEntry, TargetEntry) (PostgreSQL 19.0) — the *analyzed* tree
// produced by parser/analyze.zig (design/04 section 3).
// DEVIATION: PostgreSQL's NodeTag + struct system becomes Zig tagged
// unions, as in parsenodes.zig. Nodes are allocated in a per-query arena
// and never freed individually. Field names follow PostgreSQL where
// practical; expression type access is exprType()/exprTypmod() below
// (PostgreSQL: exprType() in nodeFuncs.c).

const std = @import("std");
const Datum = @import("../utils/adt/datum.zig").Datum;
const types = @import("../utils/adt/types.zig");
const parsenodes = @import("parsenodes.zig");

pub const Oid = types.Oid;
pub const InvalidOid: Oid = 0;
/// Type of an untyped string literal (pg_type.dat, REL_19_0). Resolved
/// to a concrete type during analysis; never reaches the executor.
pub const UNKNOWNOID: Oid = 705;

// ---------------------------------------------------------------------
// Expressions
// ---------------------------------------------------------------------

pub const Expr = union(enum) {
    var_: *Var,
    const_: *Const,
    param: *Param,
    op_expr: *OpExpr,
    bool_expr: *BoolExpr,
    func_expr: *FuncExpr,
    aggref: *Aggref,
    null_test: *NullTest,
    boolean_test: *BooleanTest,
    case_expr: *CaseExpr,
    coalesce_expr: *CoalesceExpr,
    sub_link: *SubLink,
    coerce_via_io: *CoerceViaIO,
    relabel_type: *RelabelType,
    sql_value_function: *SQLValueFunction,
};

/// PostgreSQL Var: varno is the 1-based index into Query.rtable;
/// varattno is the attribute number (1-based; 0 = whole-row, unused in
/// v1); varlevelsup counts enclosing query levels for outer references.
pub const Var = struct {
    varno: u32,
    varattno: i16,
    vartype: Oid,
    vartypmod: i32 = -1,
    varlevelsup: u32 = 0,
};

pub const Const = struct {
    consttype: Oid,
    consttypmod: i32 = -1,
    constvalue: Datum,
};

/// External parameter ($n). paramtype is the declared type, or inferred
/// from context during analysis (see analyze.AnalyzeResult.param_types).
pub const Param = struct {
    paramid: i32,
    paramtype: Oid,
    paramtypmod: i32 = -1,
};

/// Operator application. DEVIATION: PostgreSQL stores the pg_operator
/// OID (opno) and resolved function OID (opfuncid); simplepg resolves
/// against a compiled-in table (design/04 section 3), so the node
/// carries the operator name, a dispatch kind for the executor, and the
/// resolved argument/result types. opno is the provider's operator OID
/// when the operator came from the catalog, else InvalidOid.
pub const OpExpr = struct {
    pub const Kind = enum {
        add,
        sub,
        mul,
        div,
        mod,
        pow, // ^
        eq,
        ne,
        lt,
        le,
        gt,
        ge,
        concat, // ||
        like,
        not_like,
        ilike,
        not_ilike,
        regex_match, // ~
        regex_not_match, // !~
        regex_imatch, // ~*
        regex_not_imatch, // !~*
        unary_minus,
        unary_plus,
    };
    opkind: Kind,
    opname: []const u8,
    opno: Oid = InvalidOid,
    /// Resolved operand types (after coercion of args).
    lefttype: Oid = InvalidOid, // InvalidOid for unary
    righttype: Oid = InvalidOid,
    resulttype: Oid,
    args: []const *Expr, // 1 (unary) or 2
};

pub const BoolExpr = struct {
    pub const Op = enum { and_op, or_op, not_op };
    boolop: Op,
    args: []const *Expr,
};

/// Scalar function call, including cast functions (funcname is then the
/// target type's internal name, e.g. "int4", as in pg_proc). funcid is
/// the provider's pg_proc OID when resolved from the catalog, else
/// InvalidOid for compiled-in functions; the executor dispatches
/// compiled-ins on (funcname, argtypes).
pub const FuncExpr = struct {
    funcname: []const u8,
    funcid: Oid = InvalidOid,
    args: []const *Expr = &.{},
    argtypes: []const Oid = &.{},
    resulttype: Oid,
    resulttypmod: i32 = -1,
};

/// Aggregate call (count/sum/avg/min/max in v1). aggstar = count(*).
pub const Aggref = struct {
    aggname: []const u8,
    aggfnoid: Oid = InvalidOid,
    args: []const *Expr = &.{},
    argtypes: []const Oid = &.{},
    aggtype: Oid,
    aggtypmod: i32 = -1,
    aggstar: bool = false,
    aggdistinct: bool = false,
};

pub const NullTest = struct {
    arg: *Expr,
    is_not: bool, // IS NOT NULL
};

pub const BooleanTest = struct {
    pub const Kind = enum { is_true, is_not_true, is_false, is_not_false, is_unknown, is_not_unknown };
    arg: *Expr,
    kind: Kind,
};

pub const CaseWhen = struct {
    expr: *Expr, // boolean condition (arg = expr pre-transformed for simple CASE)
    result: *Expr,
};

pub const CaseExpr = struct {
    arg: ?*Expr = null, // simple-CASE operand, if any (already compared in whens)
    args: []const *CaseWhen = &.{},
    defresult: ?*Expr = null,
    casetype: Oid,
    casetypmod: i32 = -1,
};

pub const CoalesceExpr = struct {
    args: []const *Expr,
    coalescetype: Oid,
    coalescetypmod: i32 = -1,
};

/// Subquery expression. For any/all, testexpr is compared against the
/// subquery's single output column (IN / ANY / ALL); resulttype is bool.
/// For scalar, resulttype is the subquery column type. exists: bool.
pub const SubLink = struct {
    pub const Type = enum { exists, any, all, scalar };
    sublink_type: Type,
    testexpr: ?*Expr = null,
    subselect: *Query,
    resulttype: Oid,
    resulttypmod: i32 = -1,
};

/// Conversion through the type input/output functions (PostgreSQL
/// CoerceViaIO): executor renders arg with its type's output function
/// and parses with resulttype's input function (typmod applied).
pub const CoerceViaIO = struct {
    arg: *Expr,
    resulttype: Oid,
    resulttypmod: i32 = -1,
};

/// Binary-compatible relabel (PostgreSQL RelabelType): no executor work.
/// Used for text-family conversions and integer widening, whose Datum
/// carriers are identical in simplepg (design/06 section 8).
pub const RelabelType = struct {
    arg: *Expr,
    resulttype: Oid,
    resulttypmod: i32 = -1,
};

pub const SQLValueFunction = struct {
    pub const Op = enum { current_timestamp, current_date, current_time, localtimestamp, current_user, session_user, user };
    op: Op,
    resulttype: Oid,
    resulttypmod: i32 = -1,
};

pub fn exprType(expr: *const Expr) Oid {
    return switch (expr.*) {
        .var_ => |v| v.vartype,
        .const_ => |c| c.consttype,
        .param => |p| p.paramtype,
        .op_expr => |o| o.resulttype,
        .bool_expr, .null_test, .boolean_test => types.BOOLOID,
        .func_expr => |f| f.resulttype,
        .aggref => |a| a.aggtype,
        .case_expr => |c| c.casetype,
        .coalesce_expr => |c| c.coalescetype,
        .sub_link => |s| s.resulttype,
        .coerce_via_io => |c| c.resulttype,
        .relabel_type => |r| r.resulttype,
        .sql_value_function => |s| s.resulttype,
    };
}

pub fn exprTypmod(expr: *const Expr) i32 {
    return switch (expr.*) {
        .var_ => |v| v.vartypmod,
        .const_ => |c| c.consttypmod,
        .param => |p| p.paramtypmod,
        .func_expr => |f| f.resulttypmod,
        .aggref => |a| a.aggtypmod,
        .case_expr => |c| c.casetypmod,
        .coalesce_expr => |c| c.coalescetypmod,
        .sub_link => |s| s.resulttypmod,
        .coerce_via_io => |c| c.resulttypmod,
        .relabel_type => |r| r.resulttypmod,
        .sql_value_function => |s| s.resulttypmod,
        else => -1,
    };
}

// ---------------------------------------------------------------------
// Query tree (PostgreSQL: Query, RangeTblEntry, TargetEntry in
// parsenodes.h)
// ---------------------------------------------------------------------

pub const CmdType = enum { select, insert, update, delete, utility };

/// One output column of a range-table entry (the eref column list).
pub const ColumnInfo = struct {
    name: []const u8,
    type_oid: Oid,
    typmod: i32 = -1,
    /// Attribute number in the underlying relation; for subquery/values
    /// entries, the 1-based output position. Var.varattno refers to it.
    attnum: i16,
    not_null: bool = false,
    attisdropped: bool = false,
};

pub const RangeTblEntry = struct {
    pub const Kind = enum { relation, subquery, values, join, function };
    kind: Kind,
    /// Relation OID for kind == .relation, else InvalidOid.
    relid: Oid = InvalidOid,
    relkind: u8 = 'r',
    /// Effective reference name (alias if given, else relation name).
    aliasname: []const u8,
    /// Column list visible to name resolution (eref).
    columns: []const ColumnInfo = &.{},
    /// Analyzed subquery for kind == .subquery.
    subquery: ?*Query = null,
    /// VALUES rows for kind == .values (already type-resolved).
    values_lists: []const []const *Expr = &.{},
    /// Range function (generate_series) for kind == .function:
    /// analyzed argument exprs (may reference outer levels).
    func_name: []const u8 = "",
    func_args: []const *Expr = &.{},
    /// True if this entry appears in the FROM clause (PostgreSQL
    /// inFromCl); the DML result relation is not inFromCl unless it is
    /// also scanned.
    in_from_cl: bool = true,
};

pub const TargetEntry = struct {
    expr: *Expr,
    /// 1-based position in the result (for DML: target attribute number).
    resno: i16,
    resname: ?[]const u8 = null,
    /// Junk attribute (sort/group support, ctid): not part of output.
    resjunk: bool = false,
};

/// Join tree (PostgreSQL jointree): FromExpr / JoinExpr / RangeTblRef.
pub const JoinTree = union(enum) {
    range_tbl_ref: u32, // 1-based rtable index
    from_expr: *FromExpr,
    join_expr: *JoinExpr,
};

pub const FromExpr = struct {
    fromlist: []const *JoinTree = &.{},
    quals: ?*Expr = null, // WHERE clause
};

pub const JoinExpr = struct {
    pub const Type = enum { inner, left, right, full, cross };
    jointype: Type,
    larg: *JoinTree,
    rarg: *JoinTree,
    quals: ?*Expr = null, // ON clause
    /// rtable index of the join's own RangeTblEntry (kind == .join),
    /// 0 if none was created (no alias / no USING merge in v1: always
    /// created when alias present).
    rtindex: u32 = 0,
    aliasname: ?[]const u8 = null,
};

/// ORDER BY element. resno refers to a TargetEntry (possibly resjunk)
/// in Query.target_list (PostgreSQL tleSortGroupRef mechanism).
pub const SortClause = struct {
    resno: i16,
    /// "<" (ascending) or ">" (descending), PostgreSQL sortop name.
    sortop: []const u8 = "<",
    nulls_first: bool = false,
    reverse: bool = false,
};

pub const GroupClause = struct {
    resno: i16,
    sortop: []const u8 = "=",
};

pub const Query = struct {
    command_type: CmdType,
    /// rtable index of the INSERT/UPDATE/DELETE target, 0 for SELECT.
    result_relation: u32 = 0,
    rtable: []const *RangeTblEntry = &.{},
    jointree: ?*JoinTree = null,
    target_list: []const *TargetEntry = &.{},
    returning_list: []const *TargetEntry = &.{},
    group_clause: []const GroupClause = &.{},
    having_quals: ?*Expr = null,
    sort_clause: []const SortClause = &.{},
    limit_count: ?*Expr = null, // int8
    limit_offset: ?*Expr = null, // int8
    distinct: bool = false,
    has_aggs: bool = false,
    has_sub_links: bool = false,
    /// INSERT source: exactly one of these is set for INSERT.
    values_lists: []const []const *Expr = &.{},
    select_query: ?*Query = null,
    /// Set operations (UNION/INTERSECT/EXCEPT): larg/rarg analyzed,
    /// target_list coerced to the common output types; sort/limit on
    /// this Query apply to the combined result.
    set_op: parsenodes.SetOperation = .none,
    set_all: bool = false,
    larg: ?*Query = null,
    rarg: ?*Query = null,
};

test "exprType/exprTypmod" {
    const t = std.testing;
    var v = Var{ .varno = 1, .varattno = 2, .vartype = types.INT4OID };
    const e = Expr{ .var_ = &v };
    try t.expectEqual(types.INT4OID, exprType(&e));
    try t.expectEqual(@as(i32, -1), exprTypmod(&e));
    var c = Const{ .consttype = types.VARCHAROID, .consttypmod = 14, .constvalue = Datum.fromBytes("x") };
    const e2 = Expr{ .const_ = &c };
    try t.expectEqual(types.VARCHAROID, exprType(&e2));
    try t.expectEqual(@as(i32, 14), exprTypmod(&e2));
}
