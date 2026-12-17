//! Plan nodes (design/04 §5–§6), mirroring PostgreSQL's
//! include/nodes/plannodes.h + primnodes.h expression shapes, reduced
//! to the supported surface.
//!
//! Ownership: every node is allocated from the planner's arena
//! (per-query memory context) and lives until executor shutdown.
//! `Plan` is a tagged union; each variant embeds `PlanBase` as its
//! first field (`base`), the equivalent of PostgreSQL's Plan struct
//! header. Child plans are `*Plan` (lefttree/righttree equivalents
//! are named per node: outer/inner, subplan).
//!
//! Analyzed expressions also live here (PostgreSQL keeps them in
//! primnodes.h): Var/Const/Param/OpExpr/BoolExpr/FuncExpr/Aggref.
//! Parse analysis produces these; planner and executor consume them.
//! Var.varno is the 1-based range-table index, varattno the 1-based
//! attribute number (0 = whole-row, negative = system column, e.g.
//! -2 = ctid in PostgreSQL; SelfItemPointerAttributeNumber).

const std = @import("std");
const datum_mod = @import("../utils/adt/datum.zig");
const catalog = @import("../catalog/catalog.zig");

pub const Oid = catalog.Oid;
pub const Datum = datum_mod.Datum;

// ---------------------------------------------------------------------
// Analyzed expressions (primnodes.h subset)
// ---------------------------------------------------------------------

pub const Expr = union(enum) {
    var_: Var,
    const_: Const,
    param: Param,
    op: OpExpr,
    bool_: BoolExpr,
    func: FuncExpr,
    aggref: Aggref,
    null_test: NullTest,

    pub fn resultType(self: *const Expr) Oid {
        return switch (self.*) {
            .var_ => |v| v.vartype,
            .const_ => |c| c.consttype,
            .param => |p| p.paramtype,
            .op => |o| o.result_type,
            .bool_ => 16, // BOOLOID
            .func => |f| f.result_type,
            .aggref => |a| a.result_type,
            .null_test => 16,
        };
    }
};

pub const Var = struct {
    varno: u32, // 1-based range table index; 0 = outer query level
    varattno: i16, // 1-based attnum; 0 whole-row; <0 system column
    vartype: Oid,
    vartypmod: i32 = -1,
    varlevelsup: u32 = 0,
};

pub const Const = struct {
    consttype: Oid,
    consttypmod: i32 = -1,
    constvalue: Datum,
    constisnull: bool = false,
};

pub const Param = struct {
    paramid: i32, // 1-based $n
    paramtype: Oid,
    paramtypmod: i32 = -1,
};

/// Operator identity. Parse analysis resolves the operator; the
/// planner only needs the strategy class for index/join matching and
/// selectivity, the executor needs `opfuncid`-equivalent dispatch,
/// carried here as `opno` (pg_operator OID) plus `opname` for EXPLAIN.
pub const OpKind = enum {
    eq,
    ne,
    lt,
    le,
    gt,
    ge,
    plus,
    minus,
    mul,
    div,
    mod,
    like,
    other,

    pub fn isBtreeStrategy(self: OpKind) bool {
        return switch (self) {
            .eq, .lt, .le, .gt, .ge => true,
            else => false,
        };
    }
    pub fn commutator(self: OpKind) OpKind {
        return switch (self) {
            .lt => .gt,
            .le => .ge,
            .gt => .lt,
            .ge => .le,
            else => self,
        };
    }
    pub fn symbol(self: OpKind) []const u8 {
        return switch (self) {
            .eq => "=",
            .ne => "<>",
            .lt => "<",
            .le => "<=",
            .gt => ">",
            .ge => ">=",
            .plus => "+",
            .minus => "-",
            .mul => "*",
            .div => "/",
            .mod => "%",
            .like => "~~",
            .other => "?",
        };
    }
};

pub const OpExpr = struct {
    opno: Oid = 0,
    opkind: OpKind,
    opname: []const u8 = "",
    result_type: Oid,
    args: []const *Expr, // 1 (unary) or 2 (binary)
};

pub const BoolExpr = struct {
    pub const Op = enum { and_op, or_op, not_op };
    boolop: Op,
    args: []const *Expr,
};

pub const FuncExpr = struct {
    funcid: Oid = 0,
    funcname: []const u8,
    result_type: Oid,
    args: []const *Expr = &.{},
};

pub const Aggref = struct {
    aggfnoid: Oid = 0,
    aggname: []const u8, // count/sum/avg/min/max
    result_type: Oid,
    args: []const *Expr = &.{},
    aggstar: bool = false, // count(*)
    aggdistinct: bool = false,
};

pub const NullTest = struct {
    arg: *Expr,
    is_not_null: bool = false, // false: IS NULL, true: IS NOT NULL
};

pub const TargetEntry = struct {
    expr: *Expr,
    resno: i16, // 1-based output column
    resname: ?[]const u8 = null,
    resjunk: bool = false,
};

/// One ORDER BY / GROUP BY key. `expr` may reference a targetlist
/// entry (sort by output column) — the planner resolves that.
pub const SortKey = struct {
    expr: *Expr,
    descending: bool = false,
    nulls_first: bool = false,
};

// ---------------------------------------------------------------------
// Plan nodes (plannodes.h subset)
// ---------------------------------------------------------------------

pub const PlanBase = struct {
    startup_cost: f64 = 0,
    total_cost: f64 = 0,
    plan_rows: f64 = 0,
    plan_width: i32 = 0,
    targetlist: []const TargetEntry = &.{},
    qual: []const *Expr = &.{}, // filter quals (implicit AND)
};

/// Index scan key: one index column condition, executor turns these
/// into ScanKeys. `expr` is the non-index side (Const/Param/Var of an
/// outer relation for parameterized scans).
pub const IndexQual = struct {
    index_attno: i16, // attribute number in the heap relation
    strategy: OpKind, // eq/lt/le/gt/ge, index column on the left
    expr: *Expr,
};

pub const SeqScan = struct {
    base: PlanBase,
    scanrelid: u32, // 1-based range table index
};

pub const IndexScan = struct {
    base: PlanBase,
    scanrelid: u32,
    indexoid: Oid,
    indexname: []const u8 = "",
    indexquals: []const IndexQual = &.{},
    indexorderby: []const SortKey = &.{}, // ordered scan (no sort needed)
    index_only: bool = false, // true => IndexOnlyScan semantics
};

pub const JoinType = enum { inner, left, right, full, semi, anti };

pub const NestLoop = struct {
    base: PlanBase,
    jointype: JoinType = .inner,
    outer: *Plan,
    inner: *Plan, // may be parameterized by outer Vars (indexquals)
    joinquals: []const *Expr = &.{}, // evaluated per pair (non-index)
};

pub const HashJoin = struct {
    base: PlanBase,
    jointype: JoinType = .inner,
    outer: *Plan,
    inner: *Plan, // hashed side
    hashquals: []const *Expr = &.{}, // equality quals only
    joinquals: []const *Expr = &.{}, // remaining quals
};

pub const MergeJoin = struct {
    base: PlanBase,
    jointype: JoinType = .inner,
    outer: *Plan,
    inner: *Plan,
    mergequals: []const *Expr = &.{}, // equality quals only
    joinquals: []const *Expr = &.{},
    sort_keys: []const SortKey = &.{}, // order both inputs arrive in
};

pub const Sort = struct {
    base: PlanBase,
    subplan: *Plan,
    sort_keys: []const SortKey,
};

pub const AggStrategy = enum { hashed, sorted };

pub const Agg = struct {
    base: PlanBase,
    subplan: *Plan,
    strategy: AggStrategy,
    group_keys: []const SortKey = &.{}, // empty = plain aggregate
    having: []const *Expr = &.{},
};

pub const Limit = struct {
    base: PlanBase,
    subplan: *Plan,
    limit_count: ?i64 = null, // null = ALL
    limit_offset: i64 = 0,
};

pub const Unique = struct {
    base: PlanBase,
    subplan: *Plan, // must arrive sorted on unique_keys
    unique_keys: []const SortKey,
};

pub const Result = struct {
    base: PlanBase,
    subplan: ?*Plan = null, // null = single-row result (SELECT 1)
    one_time_filter: ?*Expr = null,
};

pub const ValuesScan = struct {
    base: PlanBase,
    values: []const []const *Expr, // rows of expressions
};

pub const Append = struct {
    base: PlanBase,
    subplans: []const *Plan,
};

pub const SubqueryScan = struct {
    base: PlanBase,
    scanrelid: u32,
    subplan: *Plan,
};

pub const ModifyTableOp = enum { insert, update, delete };

pub const ModifyTable = struct {
    base: PlanBase,
    operation: ModifyTableOp,
    result_relid: u32, // range table index of target
    result_reloid: Oid,
    subplan: *Plan, // rows to insert / (ctid + new values) for update/delete
    returning: []const TargetEntry = &.{},
    /// For UPDATE/DELETE the subplan targetlist carries ctid as its
    /// last (resjunk) entry, as in PostgreSQL.
    on_conflict_do_nothing: bool = false,
};

pub const Plan = union(enum) {
    seq_scan: SeqScan,
    index_scan: IndexScan, // index_only flag distinguishes IndexOnlyScan
    nest_loop: NestLoop,
    hash_join: HashJoin,
    merge_join: MergeJoin,
    sort: Sort,
    agg: Agg, // strategy distinguishes HashAgg / GroupAgg
    limit: Limit,
    unique: Unique,
    result: Result,
    values_scan: ValuesScan,
    append: Append,
    subquery_scan: SubqueryScan,
    modify_table: ModifyTable,

    pub fn base(self: *Plan) *PlanBase {
        return switch (self.*) {
            inline else => |*n| &n.base,
        };
    }
    pub fn baseConst(self: *const Plan) *const PlanBase {
        return switch (self.*) {
            inline else => |*n| &n.base,
        };
    }
    pub fn nodeName(self: *const Plan) []const u8 {
        return switch (self.*) {
            .seq_scan => "Seq Scan",
            .index_scan => |n| if (n.index_only) "Index Only Scan" else "Index Scan",
            .nest_loop => "Nested Loop",
            .hash_join => "Hash Join",
            .merge_join => "Merge Join",
            .sort => "Sort",
            .agg => |n| switch (n.strategy) {
                .hashed => if (n.group_keys.len == 0) "Aggregate" else "HashAggregate",
                .sorted => "GroupAggregate",
            },
            .limit => "Limit",
            .unique => "Unique",
            .result => "Result",
            .values_scan => "Values Scan",
            .append => "Append",
            .subquery_scan => "Subquery Scan",
            .modify_table => |n| switch (n.operation) {
                .insert => "Insert",
                .update => "Update",
                .delete => "Delete",
            },
        };
    }
};
