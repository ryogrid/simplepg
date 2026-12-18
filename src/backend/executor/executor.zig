//! Executor + expression evaluation (design/04 §6, design/03 §6 EPQ).
//!
//! Volcano pull model over a tagged-union plan tree. The analyzer and
//! planner are parallel work, so this module defines the plan/expr
//! structs the executor consumes; the coordinator maps analyzer/planner
//! output onto them. Mapping contract:
//!
//! * `Expr.result_type`/`typmod` are the analyzed result type (as
//!   PostgreSQL's exprType/exprTypmod). Operator/function semantics are
//!   dispatched on argument result types + `Op`/`Func` tags, so the
//!   analyzer must insert `cast` nodes exactly where PostgreSQL would
//!   (e.g. int4+int8 arrives as cast(int4->int8)+int8, or both int8).
//!   Mixed int/float arithmetic is still handled defensively.
//! * `Var.scope`: `.scan` = the scan relation row (scan nodes, and the
//!   group-key row in Agg output), `.outer`/`.inner` = join inputs.
//!   `attno` is 1-based into that slot. In ModifyTable update_exprs and
//!   epq_qual, `.scan` is the (newest) target row.
//! * A plan node's `targetlist` empty means "pass child slot through"
//!   (scan nodes: full relation row, `slot.tid` set). Non-empty means
//!   project. ModifyTable's targetlist is RETURNING (empty = no rows
//!   returned). Agg targetlist may reference group keys via
//!   `Var{.scan, group_index+1}` and aggregates via `Aggref{aggno}`.
//! * IndexScan scan_keys carry already-analyzed comparison expressions;
//!   they may reference `.outer` (nestloop inner) and params.
//! * ModifyTable child rows: INSERT = full column values in table
//!   order; UPDATE/DELETE = target rows with `slot.tid` set (typically
//!   a SeqScan/IndexScan with empty targetlist). `epq_qual` must be the
//!   scan qual re-evaluated on the newest row version (single-relation
//!   EPQ; join EPQ is out of scope, design/03 §6).
//! * Errors are elog.PgError with the thread-local ErrorData filled
//!   (SQLSTATE + message), ready for the protocol layer.
//!
//! Deviations forced by the v1 type set (design/06): avg() returns
//! float8 (PostgreSQL: numeric for int input); sum(int) returns int8
//! with overflow error (PostgreSQL sum(int4) is int8, sum(int8) is
//! numeric); timestamp +/- int8 and timestamp-timestamp use
//! microseconds as int8 until an interval type exists.

const std = @import("std");
const heap = @import("../access/heap/heapam.zig");
const vacuum = @import("../access/heap/vacuum.zig");
const nbtree = @import("../access/nbtree/nbtree.zig");
const bufmgr = @import("../storage/buffer/bufmgr.zig");
const bufpage = @import("../storage/page/bufpage.zig");
const smgr = @import("../storage/smgr/smgr.zig");
const relcache = @import("../utils/cache/relcache.zig");
const datum_mod = @import("../utils/adt/datum.zig");
const types = @import("../utils/adt/types.zig");
const elog = @import("../utils/error/elog.zig");

pub const Datum = datum_mod.Datum;
pub const Oid = types.Oid;
pub const Error = elog.PgError;
pub const ItemPointer = heap.ItemPointer;
pub const Snapshot = heap.Snapshot;

fn raise(sqlstate: elog.Sqlstate, comptime fmt: []const u8, args: anytype) Error {
    return elog.ereportError(sqlstate, fmt, args);
}
fn oom() Error {
    return error.OutOfMemory;
}

/// Map storage-layer errors onto PgError with SQLSTATEs. Unique
/// violation detail is added by the caller (index name known there).
fn mapStorageError(err: anyerror) Error {
    return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.UniqueViolation => raise(elog.Sqlstate.unique_violation, "duplicate key value violates unique constraint", .{}),
        error.IndexRowTooBig => raise(elog.Sqlstate.program_limit_exceeded, "index row size exceeds maximum 2704", .{}),
        error.RowTooBig => raise(elog.Sqlstate.program_limit_exceeded, "row is too big: maximum size is {d}", .{heap.MaxHeapTupleSize}),
        else => raise(elog.Sqlstate.io_error, "storage error: {s}", .{@errorName(err)}),
    };
}

// ---------------------------------------------------------------------
// Relation handles (what the executor needs beyond relcache)
// ---------------------------------------------------------------------

pub const IndexHandle = struct {
    desc: nbtree.IndexDesc,
    /// Heap attnums (1-based) of the key columns, parallel to desc.keys.
    key_atts: []const u16,
    name: []const u8 = "",
};

pub const RelHandle = struct {
    heap_rel: heap.HeapRel,
    indexes: []const IndexHandle = &.{},

    pub fn relation(self: RelHandle) *const relcache.Relation {
        return self.heap_rel.rel;
    }
    pub fn desc(self: RelHandle) relcache.TupleDesc {
        return self.heap_rel.desc();
    }
};

// ---------------------------------------------------------------------
// Expressions
// ---------------------------------------------------------------------

pub const VarScope = enum { scan, outer, inner, corr }; // corr = correlated outer-query row (Env.corr_slot)
pub const Var = struct { scope: VarScope = .scan, attno: u16 };

pub const Op = enum {
    add,
    sub,
    mul,
    div,
    mod,
    pow, // ^ (float8 power)
    neg, // unary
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
};

pub const Func = enum {
    abs,
    length, // char_length / length(text)
    octet_length,
    lower,
    upper,
    btrim,
    ltrim,
    rtrim,
    substr, // substr(text, int[, int])
    replace,
    concat, // concat(any, ...) — nulls treated as empty
    round, // round(float8) -> float8
    sqrt,
    power,
    now, // transaction timestamp (env-supplied)
    clock_timestamp,
    pg_typeof, // returns regtype OID of arg type (analyzer supplies it)
    chr,
    ascii,
    repeat,
    format_type, // (oid, typmod) -> text
    pg_get_userbyid, // (oid) -> name
    obj_description, // (oid, name) -> text, always NULL in v1
    col_description, // (oid, int) -> text, always NULL in v1
    pg_table_is_visible,
    pg_is_other_temp_schema,
    pg_my_temp_schema,
    has_privilege, // has_*_privilege stubs: always true (no ACLs in v1)
    pg_get_expr, // (pg_node_tree, oid[, bool]) -> text, NULL in v1
    pg_get_indexdef, // (oid[, int, bool]) -> text via resolver
    pg_get_constraintdef, // (oid[, bool]) -> text via resolver
    pg_encoding_to_char, // (int) -> text
    set_config, // (text, text, bool) -> text (no-op GUC set in v1)
    current_setting, // (text[, bool]) -> text
    array_to_string, // (text, text) -> text stand-in for aclitem[]
    pg_is_in_recovery,
    pg_partition_ancestors, // (oid) -> oid, always NULL (no partitions)
    pg_partition_root, // (oid) -> oid, always NULL
    pg_relation_is_publishable, // (oid) -> bool
    pg_get_statisticsobjdef_columns, // (oid) -> text, NULL
    array_upper, // (text stand-in, int) -> int, NULL
    any_eq, // elem = ANY(array text stand-in) -> bool
    any_ne, // elem <> ANY(array text stand-in) -> bool
    subscript, // base[index] over text/int2vector stand-in
    array_of, // ARRAY(subquery) text stand-in: identity
};

pub const BoolOp = enum { and_, or_, not_ };
pub const NullTestKind = enum { is_null, is_not_null, is_true, is_not_true, is_false, is_not_false };
pub const AggKind = enum { count_star, count, sum, avg, min, max, bool_and, bool_or, string_agg };

pub const WhenClause = struct { cond: *const Expr, result: *const Expr };

pub const SubLinkKind = enum { exists, scalar, any, all };
pub const SubLink = struct {
    kind: SubLinkKind,
    /// Comparison for any/all (testexpr op subquery-row).
    op: Op = .eq,
    testexpr: ?*const Expr = null,
    subplan: *const Plan,
};

pub const ExprNode = union(enum) {
    var_: Var,
    const_: Datum,
    param: u32, // 1-based $n
    op: struct { op: Op, args: []const *const Expr },
    bool_: struct { op: BoolOp, args: []const *const Expr },
    func: struct { func: Func, args: []const *const Expr },
    aggref: struct { aggno: u32 },
    null_test: struct { kind: NullTestKind, arg: *const Expr },
    case_: struct { arg: ?*const Expr, whens: []const WhenClause, else_: ?*const Expr },
    coalesce: []const *const Expr,
    sublink: SubLink,
    cast: struct { arg: *const Expr },
};

pub const Expr = struct {
    result_type: Oid,
    typmod: i32 = -1,
    node: ExprNode,
};

// Convenience constructors (analyzer/planner may build literals too).
pub fn exprVar(scope: VarScope, attno: u16, result_type: Oid) Expr {
    return .{ .result_type = result_type, .node = .{ .var_ = .{ .scope = scope, .attno = attno } } };
}
pub fn exprConst(d: Datum, result_type: Oid) Expr {
    return .{ .result_type = result_type, .node = .{ .const_ = d } };
}
pub fn exprParam(n: u32, result_type: Oid) Expr {
    return .{ .result_type = result_type, .node = .{ .param = n } };
}

// ---------------------------------------------------------------------
// Plan tree
// ---------------------------------------------------------------------

pub const TargetEntry = struct {
    expr: *const Expr,
    resname: []const u8 = "",
};

pub const JoinType = enum { inner, left, right, full, semi, anti };

pub const JoinKey = struct { outer_expr: *const Expr, inner_expr: *const Expr };

pub const SortKey = struct {
    expr: *const Expr,
    desc: bool = false,
    nulls_first: ?bool = null, // null = PG default (NULLS LAST asc)

    pub fn nullsFirst(self: SortKey) bool {
        return self.nulls_first orelse self.desc;
    }
};

pub const IndexQual = struct {
    /// 1-based index column number.
    attno: u16,
    strategy: nbtree.Strategy = .equal,
    expr: *const Expr,
    search_null: bool = false, // IS NULL
    search_not_null: bool = false,
};

pub const AggSpec = struct {
    kind: AggKind,
    arg: ?*const Expr = null, // null only for count_star
    arg2: ?*const Expr = null, // string_agg delimiter
    distinct: bool = false,
};

pub const ModifyOp = enum { insert, update, delete };

pub const PlanNode = union(enum) {
    seq_scan: struct { rel: RelHandle },
    index_scan: struct {
        rel: RelHandle,
        index: IndexHandle,
        scan_keys: []const IndexQual = &.{},
        direction: nbtree.ScanDirection = .forward,
    },
    // Join input widths (slot column counts) are carried explicitly:
    // a null-extended outer-join row must be padded to the full
    // combined width even when no joined row has been emitted yet
    // (e.g. psql \d: pg_class LEFT JOIN pg_class tc ON toastrelid,
    // first row unmatched). 0 = unknown, infer from rows (tests).
    nest_loop: struct { left: *const Plan, right: *const Plan, join_type: JoinType = .inner, left_width: usize = 0, right_width: usize = 0 },
    hash_join: struct { left: *const Plan, right: *const Plan, join_type: JoinType = .inner, keys: []const JoinKey, left_width: usize = 0, right_width: usize = 0 },
    merge_join: struct { left: *const Plan, right: *const Plan, join_type: JoinType = .inner, keys: []const JoinKey, left_width: usize = 0, right_width: usize = 0 },
    sort: struct { child: *const Plan, keys: []const SortKey },
    hash_agg: struct { child: *const Plan, group_exprs: []const *const Expr = &.{}, aggs: []const AggSpec = &.{} },
    group_agg: struct { child: *const Plan, group_exprs: []const *const Expr = &.{}, aggs: []const AggSpec = &.{} },
    limit: struct { child: *const Plan, count: ?*const Expr = null, offset: ?*const Expr = null },
    unique: struct { child: *const Plan, key_exprs: []const *const Expr },
    result: struct { child: ?*const Plan = null },
    values_scan: struct { rows: []const []const *const Expr },
    /// generate_series(start, stop[, step]) range function.
    function_scan: struct { args: []const *const Expr },
    /// UNION [ALL]: concatenate child outputs (visible target list
    /// width); distinct dedups whole rows (UNION without ALL).
    append: struct { children: []const *const Plan, distinct: bool = false, col_types: []const Oid = &.{} },
    modify_table: struct {
        operation: ModifyOp,
        rel: RelHandle,
        child: *const Plan,
        /// UPDATE: per-column new-value exprs, parallel to table
        /// columns; null entry = keep old value. Empty for ins/del.
        update_exprs: []const ?*const Expr = &.{},
        /// Qual re-checked on the newest version in EPQ (design/03 §6).
        epq_qual: ?*const Expr = null,
    },
};

pub const Plan = struct {
    node: PlanNode,
    targetlist: []const TargetEntry = &.{},
    qual: ?*const Expr = null,
};

// ---------------------------------------------------------------------
// Tuple slot (execTuples.c subset)
// ---------------------------------------------------------------------

pub const Slot = struct {
    values: []Datum = &.{},
    /// Heap TID for scan/modify rows; invalid otherwise.
    tid: ItemPointer = .{},
    /// Materialized slots own duped bytes (arena); virtual slots point
    /// into a pinned page or another slot and are valid only until the
    /// producing node advances.
    materialized: bool = false,

    pub fn clear(self: *Slot) void {
        self.values = &.{};
        self.tid = .{};
        self.materialized = false;
    }
    pub fn storeVirtual(self: *Slot, values: []Datum, tid: ItemPointer) void {
        self.values = values;
        self.tid = tid;
        self.materialized = false;
    }
    /// Copy values (duping bytes) into `alloc`.
    pub fn storeMaterialized(self: *Slot, alloc: std.mem.Allocator, values: []const Datum, tid: ItemPointer) Error!void {
        const copy = alloc.alloc(Datum, values.len) catch return oom();
        for (values, copy) |v, *c| c.* = v.dupe(alloc) catch return oom();
        self.values = copy;
        self.tid = tid;
        self.materialized = true;
    }
    /// Fetch column `attno` (1-based). An out-of-range attno is a
    /// planner/conversion bug, not a user error — but it must never
    /// panic the server on a user query, so surface it as an
    /// internal error (XX000) instead of asserting.
    pub fn get(self: *const Slot, attno: u16) Error!Datum {
        if (attno < 1 or attno > self.values.len)
            return raise(elog.Sqlstate.internal_error, "Var attno {d} out of range for slot of width {d}", .{ attno, self.values.len });
        return self.values[attno - 1];
    }
};

// ---------------------------------------------------------------------
// Executor environment (EState subset)
// ---------------------------------------------------------------------

/// Row-lock wait supplied by the coordinator/lock manager: block until
/// `xid` commits or aborts (or raise, e.g. deadlock 40P01 / cancel).
/// After it returns the executor re-reads clog state and retries.
pub const LockWait = struct {
    ctx: *anyopaque,
    wait_fn: *const fn (ctx: *anyopaque, xid: heap.TransactionId) Error!void,

    pub fn wait(self: LockWait, xid: heap.TransactionId) Error!void {
        return self.wait_fn(self.ctx, xid);
    }
};

/// Result receiver: one call per output row (wire DataRow in the
/// protocol layer). Slot valid only during the call.
pub const ResultReceiver = struct {
    ctx: *anyopaque,
    receive_fn: *const fn (ctx: *anyopaque, slot: *const Slot) Error!void,

    pub fn receive(self: ResultReceiver, slot: *const Slot) Error!void {
        return self.receive_fn(self.ctx, slot);
    }
};

pub const Env = struct {
    /// Per-query arena: all executor state and retained tuples live
    /// here; freed wholesale at query end (per-query memory context).
    alloc: std.mem.Allocator,
    heap: *heap.Heap,
    snapshot: *const Snapshot,
    txn: heap.TxnCtx,
    params: []const Datum = &.{},
    lock_wait: ?LockWait = null,
    /// Transaction timestamp for now() (µs since 2000-01-01).
    xact_timestamp: i64 = 0,
    /// Rows affected by the top ModifyTable / COPY (command tag).
    rows_affected: u64 = 0,
    subplan_depth: u32 = 0,
    /// Session identity for current_database()/pg_backend_pid() etc.
    user_name: []const u8 = "postgres",
    db_name: []const u8 = "postgres",
    backend_pid: i32 = 0,
    /// Catalog access for regclass/regtype/regproc casts (the executor
    /// has no catalog handle of its own; the coordinator wires this).
    reg_resolver: ?RegResolver = null,
    /// Correlated-subquery outer row, set by evalSubLink for the
    /// duration of subplan execution (synchronous pull model, so a
    /// save/restore slot is sound; nestloop outer/inner slots are a
    /// different axis and must not be conflated with this).
    corr_slot: ?*const Slot = null,

    pub const RegResolver = struct {
        ctx: *anyopaque,
        /// Resolve reg* input text to an OID; null = does not exist.
        resolve_fn: *const fn (ctx: *anyopaque, target: Oid, input: []const u8) ?Oid,
        /// Render a regclass OID as a name (allocated in `alloc`);
        /// null = unknown OID (rendered numerically, as PostgreSQL).
        name_fn: *const fn (ctx: *anyopaque, alloc: std.mem.Allocator, oid: Oid) ?[]const u8,
        /// pg_get_indexdef / pg_get_constraintdef rendering; null =
        /// unknown object (function returns NULL).
        indexdef_fn: ?*const fn (ctx: *anyopaque, alloc: std.mem.Allocator, index_oid: Oid) ?[]const u8 = null,
        constraintdef_fn: ?*const fn (ctx: *anyopaque, alloc: std.mem.Allocator, con_oid: Oid) ?[]const u8 = null,
    };

    fn btEnv(self: *Env) nbtree.Env {
        return .{
            .pool = self.heap.pool,
            .wal = self.heap.wal,
            .alloc = self.alloc,
            .xid = self.txn.xid,
            .redo_lsn = self.heap.redo_lsn.load(.acquire),
        };
    }

    fn waitXid(self: *Env, xid: heap.TransactionId) Error!void {
        if (self.lock_wait) |lw| return lw.wait(xid);
        // No lock manager wired: a still-running holder cannot be
        // waited out; surface as lock_not_available rather than spin.
        return raise(elog.Sqlstate.lock_not_available, "could not obtain lock on row (transaction {d} in progress)", .{xid});
    }
};

/// Expression evaluation context (ExprContext subset).
pub const EContext = struct {
    scan: ?*const Slot = null,
    outer: ?*const Slot = null,
    inner: ?*const Slot = null,
    /// Aggregate result values for Aggref nodes (Agg output only).
    agg_values: ?[]const Datum = null,
};

/// Command tag text (design/05): SELECT n / INSERT 0 n / UPDATE n /
/// DELETE n / COPY n.
pub fn formatCommandTag(buf: []u8, tag: []const u8, rows: u64) []const u8 {
    if (std.mem.eql(u8, tag, "INSERT"))
        return std.fmt.bufPrint(buf, "INSERT 0 {d}", .{rows}) catch buf[0..0];
    return std.fmt.bufPrint(buf, "{s} {d}", .{ tag, rows }) catch buf[0..0];
}

// ---------------------------------------------------------------------
// Expression evaluation (execExprInterp.c, simplified interpreter)
// ---------------------------------------------------------------------

fn isIntType(oid: Oid) bool {
    return oid == types.INT2OID or oid == types.INT4OID or oid == types.INT8OID or oid == types.OIDOID or types.isRegOidType(oid);
}
fn isFloatType(oid: Oid) bool {
    return oid == types.FLOAT4OID or oid == types.FLOAT8OID;
}
fn isStringType(oid: Oid) bool {
    return oid == types.TEXTOID or oid == types.VARCHAROID or oid == types.BPCHAROID or
        oid == types.NAMEOID or oid == types.CHAROID;
}
fn isTimestampType(oid: Oid) bool {
    return oid == types.TIMESTAMPOID or oid == types.TIMESTAMPTZOID;
}

fn intRange(oid: Oid) struct { lo: i64, hi: i64 } {
    return switch (oid) {
        types.INT2OID => .{ .lo = std.math.minInt(i16), .hi = std.math.maxInt(i16) },
        types.INT4OID => .{ .lo = std.math.minInt(i32), .hi = std.math.maxInt(i32) },
        types.OIDOID, types.REGCLASSOID, types.REGPROCOID, types.REGTYPEOID, types.REGNAMESPACEOID => .{ .lo = 0, .hi = std.math.maxInt(u32) },
        else => .{ .lo = std.math.minInt(i64), .hi = std.math.maxInt(i64) },
    };
}

fn checkIntRange(oid: Oid, v: i128) Error!i64 {
    const r = intRange(oid);
    if (v < r.lo or v > r.hi)
        return raise(elog.Sqlstate.numeric_value_out_of_range, "{s} out of range", .{typeName(oid)});
    return @intCast(v);
}

pub fn typeName(oid: Oid) []const u8 {
    if (types.lookup(oid)) |ti| return ti.name;
    return switch (oid) {
        22 => "int2vector",
        24 => "regproc",
        2205 => "regclass",
        2206 => "regtype",
        28 => "xid",
        30 => "oidvector",
        else => "unknown",
    };
}

/// Three-way comparison honoring SQL-type semantics (bpchar trailing
/// spaces, float NaN ordering, oid unsignedness). Non-null inputs.
pub fn compareDatums(type_oid: Oid, a: Datum, b: Datum) std.math.Order {
    return nbtree.compareValues(type_oid, a, b);
}

fn datumAsFloat(d: Datum) f64 {
    return switch (d) {
        .int => |v| @floatFromInt(v),
        .float => |v| v,
        else => unreachable,
    };
}

pub fn evalExpr(env: *Env, expr: *const Expr, ec: EContext) Error!Datum {
    switch (expr.node) {
        .var_ => |v| {
            const slot = switch (v.scope) {
                .scan => ec.scan,
                .outer => ec.outer,
                .inner => ec.inner,
                .corr => env.corr_slot,
            } orelse return raise(elog.Sqlstate.internal_error, "Var with no slot in scope", .{});
            return slot.get(v.attno); // Error!Datum propagates
        },
        .const_ => |d| return d,
        .param => |n| {
            if (n < 1 or n > env.params.len)
                return raise(elog.Sqlstate.internal_error, "parameter ${d} out of range", .{n});
            return env.params[n - 1];
        },
        .bool_ => |b| return evalBool(env, b.op, b.args, ec),
        .op => |o| return evalOp(env, expr, o.op, o.args, ec),
        .func => |f| return evalFunc(env, expr, f.func, f.args, ec),
        .aggref => |a| {
            const vals = ec.agg_values orelse
                return raise(elog.Sqlstate.internal_error, "Aggref outside aggregate node", .{});
            return vals[a.aggno];
        },
        .null_test => |nt| {
            const v = try evalExpr(env, nt.arg, ec);
            const r = switch (nt.kind) {
                .is_null => v.isNull(),
                .is_not_null => !v.isNull(),
                .is_true => !v.isNull() and v.asBool(),
                .is_not_true => v.isNull() or !v.asBool(),
                .is_false => !v.isNull() and !v.asBool(),
                .is_not_false => v.isNull() or v.asBool(),
            };
            return Datum.fromBool(r);
        },
        .case_ => |c| {
            // The analyzer already rewrote simple CASE into equality
            // conditions (transformCase), so whens are boolean in both
            // forms; c.arg is retained only for shape.
            {
                _ = c.arg;
                for (c.whens) |w| {
                    const cv = try evalExpr(env, w.cond, ec);
                    if (!cv.isNull() and cv.asBool())
                        return evalExpr(env, w.result, ec);
                }
            }
            if (c.else_) |e| return evalExpr(env, e, ec);
            return Datum.null_datum;
        },
        .coalesce => |args| {
            for (args) |a| {
                const v = try evalExpr(env, a, ec);
                if (!v.isNull()) return v;
            }
            return Datum.null_datum;
        },
        .cast => |c| {
            const v = try evalExpr(env, c.arg, ec);
            return castDatum(env, v, c.arg.result_type, expr.result_type, expr.typmod);
        },
        .sublink => |s| return evalSubLink(env, s, ec),
    }
}

/// Qual semantics: true only when the expression is TRUE (not NULL).
pub fn evalQual(env: *Env, qual: ?*const Expr, ec: EContext) Error!bool {
    const q = qual orelse return true;
    const v = try evalExpr(env, q, ec);
    return !v.isNull() and v.asBool();
}

fn evalBool(env: *Env, op: BoolOp, args: []const *const Expr, ec: EContext) Error!Datum {
    switch (op) {
        .not_ => {
            const v = try evalExpr(env, args[0], ec);
            if (v.isNull()) return Datum.null_datum;
            return Datum.fromBool(!v.asBool());
        },
        .and_ => {
            var saw_null = false;
            for (args) |a| {
                const v = try evalExpr(env, a, ec);
                if (v.isNull()) {
                    saw_null = true;
                } else if (!v.asBool()) {
                    return Datum.fromBool(false); // short-circuit
                }
            }
            return if (saw_null) Datum.null_datum else Datum.fromBool(true);
        },
        .or_ => {
            var saw_null = false;
            for (args) |a| {
                const v = try evalExpr(env, a, ec);
                if (v.isNull()) {
                    saw_null = true;
                } else if (v.asBool()) {
                    return Datum.fromBool(true); // short-circuit
                }
            }
            return if (saw_null) Datum.null_datum else Datum.fromBool(false);
        },
    }
}

fn evalOp(env: *Env, expr: *const Expr, op: Op, args: []const *const Expr, ec: EContext) Error!Datum {
    // Unary minus.
    if (op == .neg) {
        const v = try evalExpr(env, args[0], ec);
        if (v.isNull()) return Datum.null_datum;
        if (isFloatType(args[0].result_type)) return Datum.fromFloat(-v.asFloat());
        const r = try checkIntRange(expr.result_type, -@as(i128, v.asInt()));
        return Datum.fromInt(r);
    }
    const a = try evalExpr(env, args[0], ec);
    const b = try evalExpr(env, args[1], ec);
    const at = args[0].result_type;
    const bt = args[1].result_type;
    if (a.isNull() or b.isNull()) return Datum.null_datum; // strict

    switch (op) {
        .eq, .ne, .lt, .le, .gt, .ge => {
            // Comparison type: string family compares as the wider
            // (bpchar semantics if either side is bpchar), numeric
            // cross-family via float, timestamp as timestamp.
            const cmp_type: Oid = if (isTimestampType(at) or isTimestampType(bt))
                types.TIMESTAMPOID
            else if (at == types.BPCHAROID or bt == types.BPCHAROID)
                types.BPCHAROID
            else if (isStringType(at))
                types.TEXTOID
            else if (isFloatType(at) or isFloatType(bt))
                types.FLOAT8OID
            else
                at;
            const ord = compareDatums(cmp_type, a, b);
            const r = switch (op) {
                .eq => ord == .eq,
                .ne => ord != .eq,
                .lt => ord == .lt,
                .le => ord != .gt,
                .gt => ord == .gt,
                .ge => ord != .lt,
                else => unreachable,
            };
            return Datum.fromBool(r);
        },
        .concat => {
            const sa = try datumToText(env, a, at);
            const sb = try datumToText(env, b, bt);
            const out = std.mem.concat(env.alloc, u8, &.{ sa, sb }) catch return oom();
            return Datum.fromBytes(out);
        },
        .like, .not_like, .ilike, .not_ilike => {
            const insensitive = op == .ilike or op == .not_ilike;
            const m = likeMatch(a.asBytes(), b.asBytes(), insensitive);
            return Datum.fromBool(if (op == .like or op == .ilike) m else !m);
        },
        .regex_match, .regex_not_match, .regex_imatch, .regex_not_imatch => {
            const insensitive = op == .regex_imatch or op == .regex_not_imatch;
            const m = try regexMatch(env, a.asBytes(), b.asBytes(), insensitive);
            return Datum.fromBool(if (op == .regex_match or op == .regex_imatch) m else !m);
        },
        .add, .sub, .mul, .div, .mod, .pow => {
            if (isTimestampType(at) and isTimestampType(bt) and op == .sub) {
                // Deviation: interval type deferred; microseconds int8.
                return Datum.fromInt(a.asTimestamp() -% b.asTimestamp());
            }
            if (isTimestampType(at) and isIntType(bt) and (op == .add or op == .sub)) {
                const d = if (op == .add) b.asInt() else -b.asInt();
                return Datum.fromTimestamp(a.asTimestamp() +% d);
            }
            if (isFloatType(at) or isFloatType(bt) or isFloatType(expr.result_type)) {
                const x = datumAsFloat(a);
                const y = datumAsFloat(b);
                const r: f64 = switch (op) {
                    .add => x + y,
                    .sub => x - y,
                    .mul => x * y,
                    // IEEE semantics: x/0 = ±Infinity, 0/0 = NaN
                    // (integer division by zero still raises 22012).
                    .div => x / y,
                    .pow => std.math.pow(f64, x, y),
                    .mod => blk: {
                        if (y == 0) return raise(elog.Sqlstate.division_by_zero, "division by zero", .{});
                        break :blk @rem(x, y);
                    },
                    else => unreachable,
                };
                if (expr.result_type == types.FLOAT4OID)
                    return Datum.fromFloat(@as(f32, @floatCast(r)));
                return Datum.fromFloat(r);
            }
            // Integer arithmetic with PostgreSQL overflow/div-zero errors.
            const x: i128 = a.asInt();
            const y: i128 = b.asInt();
            const r: i128 = switch (op) {
                .add => x + y,
                .sub => x - y,
                .mul => x * y,
                .div => blk: {
                    if (y == 0) return raise(elog.Sqlstate.division_by_zero, "division by zero", .{});
                    break :blk @divTrunc(x, y);
                },
                .mod => blk: {
                    if (y == 0) return raise(elog.Sqlstate.division_by_zero, "division by zero", .{});
                    break :blk @rem(x, y);
                },
                else => unreachable, // .pow always resolves to float8
            };
            return Datum.fromInt(try checkIntRange(expr.result_type, r));
        },
        .neg => unreachable,
    }
}

/// LIKE pattern match: % any run, _ any single char, \ escapes.
/// Byte-wise (UTF-8 safe for %/_ on multibyte: _ matches one byte —
/// documented simplification until collation/encoding work lands).
pub fn likeMatch(str: []const u8, pattern: []const u8, insensitive: bool) bool {
    // Iterative glob match with backtracking on %.
    var s: usize = 0;
    var p: usize = 0;
    var star_p: ?usize = null;
    var star_s: usize = 0;
    const eq = struct {
        fn f(x: u8, y: u8, ins: bool) bool {
            if (ins) return std.ascii.toLower(x) == std.ascii.toLower(y);
            return x == y;
        }
    }.f;
    while (s < str.len) {
        if (p < pattern.len) {
            const pc = pattern[p];
            if (pc == '%') {
                star_p = p;
                star_s = s;
                p += 1;
                continue;
            }
            if (pc == '_') {
                s += 1;
                p += 1;
                continue;
            }
            if (pc == '\\' and p + 1 < pattern.len) {
                if (eq(str[s], pattern[p + 1], insensitive)) {
                    s += 1;
                    p += 2;
                    continue;
                }
            } else if (eq(str[s], pc, insensitive)) {
                s += 1;
                p += 1;
                continue;
            }
        }
        if (star_p) |sp| {
            p = sp + 1;
            star_s += 1;
            s = star_s;
            continue;
        }
        return false;
    }
    while (p < pattern.len and pattern[p] == '%') p += 1;
    return p == pattern.len;
}

// libc POSIX regex (regex.h). @cImport is unavailable in this Zig
// version, so declare the three entry points directly; regex_t is
// opaque here with a generously sized, pointer-aligned buffer
// (glibc's struct re_pattern_buffer is well under 128 bytes).
const RegexT = extern struct { opaque_bytes: [128]u8 align(8) };
extern "c" fn regcomp(preg: *RegexT, pattern: [*:0]const u8, cflags: c_int) c_int;
extern "c" fn regexec(preg: *const RegexT, string: [*:0]const u8, nmatch: usize, pmatch: ?*anyopaque, eflags: c_int) c_int;
extern "c" fn regfree(preg: *RegexT) void;
extern "c" fn regerror(errcode: c_int, preg: *const RegexT, errbuf: [*]u8, errbuf_size: usize) usize;
const REG_EXTENDED: c_int = 1;
const REG_ICASE: c_int = 2;
const REG_NOSUB: c_int = 8;

/// POSIX ERE match via libc regcomp/regexec (the ~ operator).
/// PostgreSQL uses its own Spencer regex engine; libc ERE covers the
/// pattern shapes psql generates (anchored literals with escapes,
/// character classes, alternation). Differences: PostgreSQL ARE
/// extensions (\\d, \\w, non-greedy quantifiers, (?...) constructs)
/// are not supported and may error or match differently — documented
/// v1 subset. Invalid patterns raise 2201B, as PostgreSQL does.
pub fn regexMatch(env: *Env, str: []const u8, pattern: []const u8, insensitive: bool) Error!bool {
    const pat_z = env.alloc.dupeSentinel(u8, pattern, 0) catch return oom();
    const str_z = env.alloc.dupeSentinel(u8, str, 0) catch return oom();
    var re: RegexT = undefined;
    var flags: c_int = REG_EXTENDED | REG_NOSUB;
    if (insensitive) flags |= REG_ICASE;
    const rc = regcomp(&re, pat_z.ptr, flags);
    if (rc != 0) {
        var ebuf: [256]u8 = undefined;
        _ = regerror(rc, &re, &ebuf, ebuf.len);
        const msg = std.mem.sliceTo(&ebuf, 0);
        return raise(elog.makeSqlstate("2201B"), "invalid regular expression: {s}", .{msg});
    }
    defer regfree(&re);
    return regexec(&re, str_z.ptr, 0, null, 0) == 0;
}

/// Text rendering of a value via its type output function.
pub fn datumToText(env: *Env, d: Datum, type_oid: Oid) Error![]const u8 {
    if (d.isNull()) return "";
    if (type_oid == 705) return d.asBytes(); // unknown literal
    if (isStringType(type_oid)) {
        return if (type_oid == types.BPCHAROID) types.bpcharOut(d.asBytes()) else d.asBytes();
    }
    if (type_oid == types.REGCLASSOID) {
        if (env.reg_resolver) |r| {
            if (r.name_fn(r.ctx, env.alloc, @intCast(d.asInt()))) |name| return name;
        }
    }
    if (type_oid == types.REGNAMESPACEOID) {
        // Seeded schemas only (no CREATE SCHEMA in v1).
        return switch (d.asInt()) {
            11 => "pg_catalog",
            99 => "pg_toast",
            2200 => "public",
            16384 => "information_schema",
            else => std.fmt.allocPrint(env.alloc, "{d}", .{d.asInt()}) catch return oom(),
        };
    }
    if (type_oid == types.REGTYPEOID) {
        const buf = env.alloc.alloc(u8, 128) catch return oom();
        if (types.formatTypeName(buf, @intCast(d.asInt()), -1)) |name| return name;
    }
    const buf = env.alloc.alloc(u8, 256) catch return oom();
    const out = types.output(type_oid, d, buf) catch
        return raise(elog.Sqlstate.feature_not_supported, "output for type {s} not supported", .{typeName(type_oid)});
    return out;
}

/// Iterate elements of an array text stand-in: '{a,b}' (elements
/// may be double-quoted) or whitespace-separated vector text '1 2'.
const ArrayElems = struct {
    rest: []const u8,
    brace: bool,
    fn next(self: *ArrayElems) ?[]const u8 {
        var s = std.mem.trim(u8, self.rest, " \t");
        if (s.len == 0) return null;
        if (self.brace) {
            if (s[0] == '"') {
                const end = std.mem.indexOfScalarPos(u8, s, 1, '"') orelse s.len;
                const elem = s[1..end];
                self.rest = if (end + 1 < s.len) s[end + 1 ..] else "";
                if (self.rest.len > 0 and self.rest[0] == ',') self.rest = self.rest[1..];
                return elem;
            }
            const end = std.mem.indexOfScalar(u8, s, ',') orelse s.len;
            const elem = std.mem.trim(u8, s[0..end], " \t");
            self.rest = if (end < s.len) s[end + 1 ..] else "";
            return elem;
        }
        const end = std.mem.indexOfAny(u8, s, " \t") orelse s.len;
        const elem = s[0..end];
        self.rest = if (end < s.len) s[end + 1 ..] else "";
        return elem;
    }
};

fn arrayElems(text: []const u8) ArrayElems {
    const s = std.mem.trim(u8, text, " \t");
    if (s.len >= 2 and s[0] == '{' and s[s.len - 1] == '}')
        return .{ .rest = s[1 .. s.len - 1], .brace = true };
    return .{ .rest = s, .brace = false };
}

fn evalFunc(env: *Env, expr: *const Expr, func: Func, args: []const *const Expr, ec: EContext) Error!Datum {
    // Non-strict / zero-arg first.
    switch (func) {
        .now => return Datum.fromTimestamp(env.xact_timestamp),
        .clock_timestamp => {
            var ts: std.os.linux.timespec = undefined;
            _ = std.os.linux.clock_gettime(.REALTIME, &ts);
            const epoch_us: i64 = @as(i64, @intCast(ts.sec)) * 1_000_000 + @divTrunc(@as(i64, @intCast(ts.nsec)), 1000);
            return Datum.fromTimestamp(epoch_us - types.TIMESTAMP_EPOCH_DAYS * 86_400_000_000);
        },
        .concat => {
            var parts = std.ArrayList([]const u8).empty;
            for (args) |a| {
                const v = try evalExpr(env, a, ec);
                if (!v.isNull()) {
                    // concat() casts via text: bool renders true/false.
                    const part = if (a.result_type == types.BOOLOID)
                        (if (v.asBool()) "true" else "false")
                    else
                        try datumToText(env, v, a.result_type);
                    parts.append(env.alloc, part) catch return oom();
                }
            }
            const out = std.mem.concat(env.alloc, u8, parts.items) catch return oom();
            return Datum.fromBytes(out);
        },
        .pg_typeof => return Datum.fromInt(args[0].result_type),
        .pg_my_temp_schema => return Datum.fromInt(0),
        .pg_is_in_recovery => return Datum.fromBool(false),
        else => {},
    }
    var vals: [4]Datum = undefined;
    for (args, 0..) |a, i| {
        vals[i] = try evalExpr(env, a, ec);
        if (vals[i].isNull()) return Datum.null_datum; // strict
    }
    switch (func) {
        .abs => {
            if (isFloatType(args[0].result_type)) return Datum.fromFloat(@abs(vals[0].asFloat()));
            const v = vals[0].asInt();
            if (v == std.math.minInt(i64) and expr.result_type == types.INT8OID)
                return raise(elog.Sqlstate.numeric_value_out_of_range, "bigint out of range", .{});
            return Datum.fromInt(try checkIntRange(expr.result_type, if (v < 0) -@as(i128, v) else v));
        },
        .length => {
            const s = vals[0].asBytes();
            const trimmed = if (args[0].result_type == types.BPCHAROID) types.bpcharOut(s) else s;
            // Character count (UTF-8 codepoints), fallback bytes.
            const n = std.unicode.utf8CountCodepoints(trimmed) catch trimmed.len;
            return Datum.fromInt(@intCast(n));
        },
        .octet_length => {
            // bpchar octet_length ignores trailing spaces (bpcharoctetlen).
            const s = vals[0].asBytes();
            const trimmed = if (args[0].result_type == types.BPCHAROID) types.bpcharOut(s) else s;
            return Datum.fromInt(@intCast(trimmed.len));
        },
        .lower, .upper => {
            const s = vals[0].asBytes();
            const out = env.alloc.dupe(u8, s) catch return oom();
            for (out) |*c| c.* = if (func == .lower) std.ascii.toLower(c.*) else std.ascii.toUpper(c.*);
            return Datum.fromBytes(out);
        },
        .btrim, .ltrim, .rtrim => {
            const s = vals[0].asBytes();
            const chars: []const u8 = if (args.len > 1) vals[1].asBytes() else " ";
            const out = switch (func) {
                .btrim => std.mem.trim(u8, s, chars),
                .ltrim => std.mem.trimStart(u8, s, chars),
                else => std.mem.trimEnd(u8, s, chars),
            };
            return Datum.fromBytes(out);
        },
        .substr => {
            const s = vals[0].asBytes();
            var start: i64 = vals[1].asInt(); // 1-based
            var count: i64 = if (args.len > 2) vals[2].asInt() else @intCast(s.len);
            if (count < 0)
                return raise(elog.makeSqlstate("22011"), "negative substring length not allowed", .{});
            if (start < 1) {
                count += start - 1;
                start = 1;
            }
            if (count <= 0 or start > @as(i64, @intCast(s.len))) return Datum.fromBytes("");
            const lo: usize = @intCast(start - 1);
            const hi: usize = @min(s.len, lo + @as(usize, @intCast(count)));
            return Datum.fromBytes(s[lo..hi]);
        },
        .replace => {
            const s = vals[0].asBytes();
            const from = vals[1].asBytes();
            const to = vals[2].asBytes();
            if (from.len == 0) return Datum.fromBytes(s);
            const out = std.mem.replaceOwned(u8, env.alloc, s, from, to) catch return oom();
            return Datum.fromBytes(out);
        },
        .chr => {
            const cp = vals[0].asInt();
            if (cp < 0)
                return raise(elog.makeSqlstate("22023"), "character number must be positive", .{});
            if (cp == 0)
                return raise(elog.makeSqlstate("54000"), "null character not permitted", .{});
            if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF))
                return raise(elog.makeSqlstate("54000"), "requested character too large for encoding: UTF8", .{});
            const buf = env.alloc.alloc(u8, 4) catch return oom();
            const n = std.unicode.utf8Encode(@intCast(cp), buf) catch unreachable;
            return Datum.fromBytes(buf[0..n]);
        },
        .ascii => {
            const s = vals[0].asBytes();
            if (s.len == 0) return Datum.fromInt(0);
            const view = std.unicode.Utf8View.init(s) catch return Datum.fromInt(s[0]);
            var it = view.iterator();
            return Datum.fromInt(it.nextCodepoint() orelse 0);
        },
        .repeat => {
            const s = vals[0].asBytes();
            const count = vals[1].asInt();
            if (count <= 0 or s.len == 0) return Datum.fromBytes("");
            const total = std.math.mul(usize, s.len, @intCast(count)) catch
                return raise(elog.makeSqlstate("54000"), "requested length too large", .{});
            if (total > 1024 * 1024 * 1024)
                return raise(elog.makeSqlstate("54000"), "requested length too large", .{});
            const out = env.alloc.alloc(u8, total) catch return oom();
            var i: usize = 0;
            while (i < total) : (i += s.len) @memcpy(out[i .. i + s.len], s);
            return Datum.fromBytes(out);
        },
        .format_type => {
            const buf = env.alloc.alloc(u8, 160) catch return oom();
            const name = types.formatTypeName(buf, @intCast(vals[0].asInt()), @intCast(vals[1].asInt())) orelse
                return Datum.null_datum;
            return Datum.fromBytes(name);
        },
        .pg_get_userbyid => {
            // Only the bootstrap superuser exists (trust auth, D7);
            // PostgreSQL returns an empty name for unknown role OIDs.
            return Datum.fromBytes(if (vals[0].asInt() == 10) "postgres" else "");
        },
        .obj_description, .col_description => return Datum.null_datum,
        .pg_partition_ancestors, .pg_partition_root, .pg_get_statisticsobjdef_columns, .array_upper => return Datum.null_datum,
        .pg_relation_is_publishable => return Datum.fromBool(vals[0].asInt() != 0),
        .array_of => return Datum.fromBytes(try datumToText(env, vals[0], args[0].result_type)),
        .any_eq, .any_ne => {
            // Array text stand-in '{a,b}' (or int2vector '1 2').
            const elem = try datumToText(env, vals[0], args[0].result_type);
            const arr = try datumToText(env, vals[1], args[1].result_type);
            var it = arrayElems(arr);
            var any_match = false;
            var any_diff = false;
            while (it.next()) |e| {
                if (std.mem.eql(u8, e, elem)) any_match = true else any_diff = true;
            }
            return Datum.fromBool(if (func == .any_eq) any_match else any_diff);
        },
        .subscript => {
            const base = try datumToText(env, vals[0], args[0].result_type);
            const idx = vals[1].asInt();
            // int2vector/oidvector subscripts are 0-based over
            // whitespace-separated elements; array text '{a,b}'
            // subscripts are 1-based.
            const zero_based = args[0].result_type == types.INT2VECTOROID;
            var it = arrayElems(base);
            var i: i64 = if (zero_based) 0 else 1;
            while (it.next()) |e| : (i += 1) {
                if (i == idx) {
                    if (expr.result_type == types.INT2OID or expr.result_type == types.INT4OID)
                        return Datum.fromInt(std.fmt.parseInt(i64, e, 10) catch return Datum.null_datum);
                    return Datum.fromBytes(e);
                }
            }
            return Datum.null_datum;
        },
        .pg_table_is_visible => return Datum.fromBool(vals[0].asInt() != 0),
        .pg_is_other_temp_schema => return Datum.fromBool(false),
        .has_privilege => return Datum.fromBool(true),
        .pg_get_expr => return Datum.null_datum,
        .pg_get_indexdef => {
            if (env.reg_resolver) |r| {
                if (r.indexdef_fn) |f| {
                    if (f(r.ctx, env.alloc, @intCast(vals[0].asInt()))) |def| return Datum.fromBytes(def);
                }
            }
            return Datum.null_datum;
        },
        .pg_get_constraintdef => {
            if (env.reg_resolver) |r| {
                if (r.constraintdef_fn) |f| {
                    if (f(r.ctx, env.alloc, @intCast(vals[0].asInt()))) |def| return Datum.fromBytes(def);
                }
            }
            return Datum.null_datum;
        },
        .set_config => return vals[1],
        .array_to_string => return vals[0],
        .current_setting => {
            const name = vals[0].asBytes();
            if (std.ascii.eqlIgnoreCase(name, "server_version")) return Datum.fromBytes("19.0");
            if (std.ascii.eqlIgnoreCase(name, "search_path")) return Datum.fromBytes("\"$user\", public");
            if (std.ascii.eqlIgnoreCase(name, "client_encoding")) return Datum.fromBytes("UTF8");
            if (std.ascii.eqlIgnoreCase(name, "server_encoding")) return Datum.fromBytes("UTF8");
            if (std.ascii.eqlIgnoreCase(name, "TimeZone")) return Datum.fromBytes("UTC");
            if (args.len > 1 and vals[1].asBool()) return Datum.null_datum;
            return raise(elog.makeSqlstate("42704"), "unrecognized configuration parameter \"{s}\"", .{name});
        },
        .pg_encoding_to_char => return Datum.fromBytes(switch (vals[0].asInt()) {
            0 => "SQL_ASCII",
            6 => "UTF8",
            8 => "LATIN1",
            else => "",
        }),
        .round => return Datum.fromFloat(@round(vals[0].asFloat())),
        .sqrt => {
            const v = vals[0].asFloat();
            if (v < 0) return raise(elog.makeSqlstate("2201F"), "cannot take square root of a negative number", .{});
            return Datum.fromFloat(@sqrt(v));
        },
        .power => return Datum.fromFloat(std.math.pow(f64, vals[0].asFloat(), vals[1].asFloat())),
        .now, .clock_timestamp, .concat, .pg_typeof, .pg_my_temp_schema, .pg_is_in_recovery => unreachable,
    }
}

/// Cast between v1 types. Typmod applied for varchar/bpchar.
pub fn castDatum(env: *Env, v: Datum, from: Oid, to: Oid, typmod: i32) Error!Datum {
    if (v.isNull()) return Datum.null_datum;
    if (types.isRegOidType(to) and isStringType(from)) {
        // text -> regclass/regtype/regproc: catalog name resolution.
        if (types.regOidLiteral(v.asBytes())) |oid| return Datum.fromInt(oid);
        if (env.reg_resolver) |r| {
            if (r.resolve_fn(r.ctx, to, v.asBytes())) |oid| return Datum.fromInt(oid);
        }
        return switch (to) {
            types.REGCLASSOID => raise(elog.Sqlstate.undefined_table, "relation \"{s}\" does not exist", .{v.asBytes()}),
            types.REGTYPEOID => raise(elog.makeSqlstate("42704"), "type \"{s}\" does not exist", .{v.asBytes()}),
            else => raise(elog.Sqlstate.undefined_function, "function \"{s}\" does not exist", .{v.asBytes()}),
        };
    }
    if (from == to and !isStringType(to)) {
        if (isFloatType(to) and to == types.FLOAT4OID)
            return Datum.fromFloat(@as(f32, @floatCast(v.asFloat())));
        return v;
    }
    if (isIntType(to)) {
        if (isIntType(from)) return Datum.fromInt(try checkIntRange(to, v.asInt()));
        if (isFloatType(from)) {
            const f = v.asFloat();
            if (std.math.isNan(f) or std.math.isInf(f))
                return raise(elog.Sqlstate.numeric_value_out_of_range, "{s} out of range", .{typeName(to)});
            return Datum.fromInt(try checkIntRange(to, @intFromFloat(@round(f))));
        }
        if (isStringType(from)) {
            const parsed = types.intIn(v.asBytes()) catch |err| return mapTypeInputError(err, to, v.asBytes(), -1);
            return Datum.fromInt(try checkIntRange(to, parsed));
        }
        if (from == types.BOOLOID) return Datum.fromInt(if (v.asBool()) 1 else 0);
    }
    if (isFloatType(to)) {
        var f: f64 = undefined;
        if (isIntType(from)) {
            f = @floatFromInt(v.asInt());
        } else if (isFloatType(from)) {
            f = v.asFloat();
        } else if (isStringType(from)) {
            f = types.float8In(v.asBytes()) catch |err| return mapTypeInputError(err, to, v.asBytes(), -1);
        } else return unsupportedCast(from, to);
        if (to == types.FLOAT4OID) f = @as(f32, @floatCast(f));
        return Datum.fromFloat(f);
    }
    if (to == types.BOOLOID) {
        if (isStringType(from)) {
            const b = types.boolIn(v.asBytes()) catch |err| return mapTypeInputError(err, to, v.asBytes(), -1);
            return Datum.fromBool(b);
        }
        if (isIntType(from)) return Datum.fromBool(v.asInt() != 0);
        return unsupportedCast(from, to);
    }
    if (isStringType(to)) {
        // bool::text is 'true'/'false' (cast via IO differs from the
        // bool output function, which renders 't'/'f' in result rows).
        const s = if (from == types.BOOLOID)
            (if (v.asBool()) "true" else "false")
        else
            try datumToText(env, v, from);
        if (to == types.VARCHAROID or to == types.BPCHAROID) {
            const buf = env.alloc.alloc(u8, @max(s.len, if (typmod > 4) @as(usize, @intCast(typmod - 4)) else 0)) catch return oom();
            const out = types.bpcharApplyTypmod(buf, s, typmod, to == types.BPCHAROID) catch |err|
                return mapTypeInputError(err, to, s, typmod);
            return Datum.fromBytes(out);
        }
        if (to == types.NAMEOID and s.len > 63) return Datum.fromBytes(s[0..63]);
        return Datum.fromBytes(s);
    }
    if (isTimestampType(to)) {
        if (isTimestampType(from)) return v;
        if (isStringType(from)) {
            const ts = types.timestampIn(v.asBytes(), to == types.TIMESTAMPTZOID) catch |err|
                return mapTypeInputError(err, to, v.asBytes(), -1);
            return Datum.fromTimestamp(ts);
        }
        return unsupportedCast(from, to);
    }
    return unsupportedCast(from, to);
}

fn unsupportedCast(from: Oid, to: Oid) Error {
    return raise(elog.makeSqlstate("42846"), "cannot cast type {s} to {s}", .{ typeName(from), typeName(to) });
}

pub fn mapTypeInputError(err: types.TypeError, oid: Oid, input_str: []const u8, typmod: i32) Error {
    var buf: [512]u8 = undefined;
    const msg = types.inputErrorMessage(&buf, err, oid, input_str, typmod);
    const state = switch (err) {
        error.NumericOutOfRange => elog.Sqlstate.numeric_value_out_of_range,
        error.StringTooLong => elog.Sqlstate.string_data_right_truncation,
        error.UnsupportedType => elog.Sqlstate.feature_not_supported,
        else => elog.Sqlstate.invalid_text_representation,
    };
    // msg points into stack buf; ereportError copies into ErrorData.
    return raise(state, "{s}", .{msg});
}

/// Coerce a value into a table column (typmod, range, not-null).
pub fn coerceToColumn(env: *Env, v: Datum, attr: relcache.AttrDesc, relname: []const u8) Error!Datum {
    if (v.isNull()) {
        if (attr.attnotnull)
            return raise(elog.Sqlstate.not_null_violation, "null value in column \"{s}\" of relation \"{s}\" violates not-null constraint", .{ attr.attname, relname });
        return v;
    }
    // Values arrive typed by the analyzer; enforce storage invariants.
    if (isIntType(attr.atttypid) and v == .int)
        return Datum.fromInt(try checkIntRange(attr.atttypid, v.asInt()));
    if (attr.atttypid == types.FLOAT4OID and v == .float)
        return Datum.fromFloat(@as(f32, @floatCast(v.asFloat())));
    if ((attr.atttypid == types.VARCHAROID or attr.atttypid == types.BPCHAROID) and v == .bytes) {
        const s = v.asBytes();
        const need = @max(s.len, if (attr.atttypmod > 4) @as(usize, @intCast(attr.atttypmod - 4)) else 0);
        const buf = env.alloc.alloc(u8, need) catch return oom();
        const out = types.bpcharApplyTypmod(buf, s, attr.atttypmod, attr.atttypid == types.BPCHAROID) catch |err|
            return mapTypeInputError(err, attr.atttypid, s, attr.atttypmod);
        return Datum.fromBytes(out);
    }
    return v;
}

// ---------------------------------------------------------------------
// Executor state (ExecInitNode / ExecProcNode / ExecReScan / ExecEndNode)
// ---------------------------------------------------------------------

const Row = struct {
    values: []Datum,
    tid: ItemPointer = .{},
};

fn dupeRow(env: *Env, values: []const Datum, tid: ItemPointer) Error!Row {
    const copy = env.alloc.alloc(Datum, values.len) catch return oom();
    for (values, copy) |v, *c| c.* = v.dupe(env.alloc) catch return oom();
    return .{ .values = copy, .tid = tid };
}

/// Encode a value for hash/group/distinct keys. NULL encodes distinctly;
/// callers that must not match NULLs check before encoding.
fn encodeKey(env: *Env, buf: *std.ArrayList(u8), type_oid: Oid, v: Datum) Error!void {
    if (v.isNull()) {
        buf.append(env.alloc, 0) catch return oom();
        return;
    }
    buf.append(env.alloc, 1) catch return oom();
    switch (v) {
        .bool => |b| buf.append(env.alloc, if (b) 1 else 0) catch return oom(),
        .int => |i| {
            var tmp: [8]u8 = undefined;
            std.mem.writeInt(i64, &tmp, i, .little);
            buf.appendSlice(env.alloc, &tmp) catch return oom();
        },
        .float => |f| {
            var x = f;
            if (x == 0) x = 0; // normalize -0
            if (std.math.isNan(x)) x = std.math.nan(f64);
            var tmp: [8]u8 = undefined;
            std.mem.writeInt(u64, &tmp, @bitCast(x), .little);
            buf.appendSlice(env.alloc, &tmp) catch return oom();
        },
        .bytes => |s| {
            const t = if (type_oid == types.BPCHAROID) types.bpcharOut(s) else s;
            var tmp: [4]u8 = undefined;
            std.mem.writeInt(u32, &tmp, @intCast(t.len), .little);
            buf.appendSlice(env.alloc, &tmp) catch return oom();
            buf.appendSlice(env.alloc, t) catch return oom();
        },
        .timestamp => |t| {
            var tmp: [8]u8 = undefined;
            std.mem.writeInt(i64, &tmp, t, .little);
            buf.appendSlice(env.alloc, &tmp) catch return oom();
        },
        .null => unreachable,
    }
}

const AggState = struct {
    kind: AggKind,
    arg_type: Oid = types.INT8OID,
    count: i64 = 0,
    sum_int: i128 = 0,
    sum_float: f64 = 0,
    seen: bool = false,
    best: Datum = Datum.null_datum,
    bool_acc: ?bool = null,
    text_acc: ?[]const u8 = null,
    distinct_keys: ?std.StringHashMap(void) = null,

    fn transition(self: *AggState, env: *Env, spec: AggSpec, ec: EContext) Error!void {
        if (spec.kind == .count_star) {
            self.count += 1;
            self.seen = true;
            return;
        }
        const v = try evalExpr(env, spec.arg.?, ec);
        if (v.isNull()) return;
        if (spec.distinct) {
            if (self.distinct_keys == null)
                self.distinct_keys = std.StringHashMap(void).init(env.alloc);
            var buf = std.ArrayList(u8).empty;
            try encodeKey(env, &buf, spec.arg.?.result_type, v);
            const key = buf.toOwnedSlice(env.alloc) catch return oom();
            if (self.distinct_keys.?.contains(key)) return;
            self.distinct_keys.?.put(key, {}) catch return oom();
        }
        self.seen = true;
        switch (spec.kind) {
            .count_star => unreachable,
            .count => self.count += 1,
            .sum, .avg => {
                self.count += 1;
                if (v == .float) {
                    self.sum_float += v.asFloat();
                } else {
                    self.sum_int += v.asInt();
                    self.sum_float += @floatFromInt(v.asInt());
                }
            },
            .min, .max => {
                if (self.best.isNull()) {
                    self.best = v.dupe(env.alloc) catch return oom();
                } else {
                    const ord = compareDatums(self.arg_type, v, self.best);
                    if ((spec.kind == .min and ord == .lt) or (spec.kind == .max and ord == .gt))
                        self.best = v.dupe(env.alloc) catch return oom();
                }
            },
            .bool_and => self.bool_acc = (self.bool_acc orelse true) and v.asBool(),
            .bool_or => self.bool_acc = (self.bool_acc orelse false) or v.asBool(),
            .string_agg => {
                const part = try datumToText(env, v, spec.arg.?.result_type);
                if (self.text_acc) |acc| {
                    var delim: []const u8 = "";
                    if (spec.arg2) |d| {
                        const dv = try evalExpr(env, d, ec);
                        if (!dv.isNull()) delim = try datumToText(env, dv, d.result_type);
                    }
                    self.text_acc = std.mem.concat(env.alloc, u8, &.{ acc, delim, part }) catch return oom();
                } else {
                    self.text_acc = env.alloc.dupe(u8, part) catch return oom();
                }
            },
        }
    }

    fn final(self: *const AggState) Error!Datum {
        return switch (self.kind) {
            .count_star, .count => Datum.fromInt(self.count),
            .sum => blk: {
                if (!self.seen) break :blk Datum.null_datum;
                if (isFloatType(self.arg_type)) break :blk Datum.fromFloat(self.sum_float);
                if (self.sum_int < std.math.minInt(i64) or self.sum_int > std.math.maxInt(i64))
                    return raise(elog.Sqlstate.numeric_value_out_of_range, "bigint out of range", .{});
                break :blk Datum.fromInt(@intCast(self.sum_int));
            },
            .avg => blk: {
                if (self.count == 0) break :blk Datum.null_datum;
                break :blk Datum.fromFloat(self.sum_float / @as(f64, @floatFromInt(self.count)));
            },
            .min, .max => self.best,
            .bool_and, .bool_or => if (self.bool_acc) |b| Datum.fromBool(b) else Datum.null_datum,
            .string_agg => if (self.text_acc) |acc| Datum.fromBytes(acc) else Datum.null_datum,
        };
    }
};

const GroupState = struct {
    key_values: []Datum,
    aggs: []AggState,
};

pub const ExecNode = struct {
    env: *Env,
    plan: *const Plan,
    slot: Slot = .{},
    proj_values: []Datum = &.{},
    state: State,

    const State = union(enum) {
        seq_scan: struct { scan: ?heap.HeapScan = null },
        index_scan: struct {
            scan: ?nbtree.Scan = null,
            key_values: []Datum = &.{},
            keys: []nbtree.ScanKey = &.{},
        },
        nest_loop: struct {
            left: *ExecNode,
            right: *ExecNode,
            outer_row: ?Row = null,
            outer_matched: bool = false,
            join_values: []Datum = &.{},
        },
        hash_join: struct {
            left: *ExecNode,
            right: *ExecNode,
            built: bool = false,
            inner_rows: []Row = &.{},
            inner_matched: []bool = &.{},
            table: ?std.StringHashMap(std.ArrayList(usize)) = null,
            outer_row: ?Row = null,
            outer_matched: bool = false,
            candidates: []const usize = &.{},
            cand_idx: usize = 0,
            emit_unmatched_inner: usize = 0,
            phase: enum { probe, unmatched } = .probe,
            join_values: []Datum = &.{},
        },
        merge_join: struct {
            left: *ExecNode,
            right: *ExecNode,
            inner_rows: ?[]Row = null,
            inner_matched: []bool = &.{},
            inner_pos: usize = 0,
            group_start: usize = 0,
            group_end: usize = 0,
            group_idx: usize = 0,
            outer_row: ?Row = null,
            outer_matched: bool = false,
            phase: enum { main, unmatched } = .main,
            emit_unmatched_inner: usize = 0,
            join_values: []Datum = &.{},
        },
        sort: struct { child: *ExecNode, rows: ?[]Row = null, idx: usize = 0 },
        agg: struct { child: *ExecNode, groups: ?[]GroupState = null, idx: usize = 0 },
        limit: struct { child: *ExecNode, remaining: ?i64 = null, to_skip: i64 = 0, started: bool = false },
        unique: struct { child: *ExecNode, prev_keys: ?[]Datum = null },
        result: struct { child: ?*ExecNode, done: bool = false },
        values_scan: struct { idx: usize = 0, values: []Datum = &.{} },
        function_scan: struct { started: bool = false, cur: i64 = 0, stop: i64 = 0, step: i64 = 1, empty: bool = true, values: [1]Datum = .{Datum.null_datum} },
        modify_table: struct { child: *ExecNode, done: bool = false, returning: []Row = &.{}, idx: usize = 0 },
        append: struct { children: []*ExecNode, idx: usize = 0, seen: ?std.StringHashMap(void) = null },
    };

    pub fn init(env: *Env, plan: *const Plan) Error!*ExecNode {
        const self = env.alloc.create(ExecNode) catch return oom();
        self.* = .{ .env = env, .plan = plan, .state = undefined };
        if (plan.targetlist.len > 0)
            self.proj_values = env.alloc.alloc(Datum, plan.targetlist.len) catch return oom();
        switch (plan.node) {
            .seq_scan => self.state = .{ .seq_scan = .{} },
            .index_scan => self.state = .{ .index_scan = .{} },
            .nest_loop => |n| self.state = .{ .nest_loop = .{
                .left = try ExecNode.init(env, n.left),
                .right = try ExecNode.init(env, n.right),
            } },
            .hash_join => |n| self.state = .{ .hash_join = .{
                .left = try ExecNode.init(env, n.left),
                .right = try ExecNode.init(env, n.right),
            } },
            .merge_join => |n| self.state = .{ .merge_join = .{
                .left = try ExecNode.init(env, n.left),
                .right = try ExecNode.init(env, n.right),
            } },
            .sort => |n| self.state = .{ .sort = .{ .child = try ExecNode.init(env, n.child) } },
            .hash_agg => |n| self.state = .{ .agg = .{ .child = try ExecNode.init(env, n.child) } },
            .group_agg => |n| self.state = .{ .agg = .{ .child = try ExecNode.init(env, n.child) } },
            .limit => |n| self.state = .{ .limit = .{ .child = try ExecNode.init(env, n.child) } },
            .unique => |n| self.state = .{ .unique = .{ .child = try ExecNode.init(env, n.child) } },
            .result => |n| self.state = .{ .result = .{
                .child = if (n.child) |c| try ExecNode.init(env, c) else null,
            } },
            .values_scan => self.state = .{ .values_scan = .{} },
            .function_scan => self.state = .{ .function_scan = .{} },
            .modify_table => |n| self.state = .{ .modify_table = .{ .child = try ExecNode.init(env, n.child) } },
            .append => |n| {
                const children = env.alloc.alloc(*ExecNode, n.children.len) catch return oom();
                for (n.children, children) |c, *o| o.* = try ExecNode.init(env, c);
                self.state = .{ .append = .{ .children = children } };
            },
        }
        return self;
    }

    pub fn end(self: *ExecNode) void {
        switch (self.state) {
            .seq_scan => |*s| if (s.scan) |*sc| {
                sc.deinit();
                s.scan = null;
            },
            .index_scan => |*s| if (s.scan) |*sc| {
                sc.deinit();
                s.scan = null;
            },
            .nest_loop => |*s| {
                s.left.end();
                s.right.end();
            },
            .hash_join => |*s| {
                s.left.end();
                s.right.end();
            },
            .merge_join => |*s| {
                s.left.end();
                s.right.end();
            },
            .sort => |*s| s.child.end(),
            .agg => |*s| s.child.end(),
            .limit => |*s| s.child.end(),
            .unique => |*s| s.child.end(),
            .result => |*s| if (s.child) |c| c.end(),
            .values_scan => {},
            .function_scan => {},
            .modify_table => |*s| s.child.end(),
            .append => |*s| for (s.children) |c| c.end(),
        }
    }

    pub fn rescan(self: *ExecNode) Error!void {
        switch (self.state) {
            .seq_scan => |*s| {
                if (s.scan) |*sc| sc.deinit();
                s.scan = null;
            },
            .index_scan => |*s| {
                if (s.scan) |*sc| sc.deinit();
                s.scan = null;
            },
            .nest_loop => |*s| {
                try s.left.rescan();
                try s.right.rescan();
                s.outer_row = null;
            },
            .hash_join => |*s| {
                try s.left.rescan();
                s.outer_row = null;
                s.candidates = &.{};
                s.cand_idx = 0;
                s.phase = .probe;
                s.emit_unmatched_inner = 0;
                if (s.inner_matched.len > 0) @memset(s.inner_matched, false);
            },
            .merge_join => |*s| {
                try s.left.rescan();
                s.outer_row = null;
                s.inner_pos = 0;
                s.phase = .main;
                s.emit_unmatched_inner = 0;
                if (s.inner_matched.len > 0) @memset(s.inner_matched, false);
            },
            .sort => |*s| s.idx = 0,
            .agg => |*s| s.idx = 0,
            .limit => |*s| {
                try s.child.rescan();
                s.started = false;
                s.remaining = null;
            },
            .unique => |*s| {
                try s.child.rescan();
                s.prev_keys = null;
            },
            .result => |*s| {
                if (s.child) |c| try c.rescan();
                s.done = false;
            },
            .values_scan => |*s| s.idx = 0,
            .function_scan => |*s| s.started = false,
            .modify_table => return raise(elog.Sqlstate.feature_not_supported, "ModifyTable cannot be rescanned", .{}),
            .append => |*s| {
                for (s.children) |c| try c.rescan();
                s.idx = 0;
                s.seen = null;
            },
        }
    }

    /// Project `ec` through this node's targetlist into self.slot, or
    /// pass `passthrough` through when the targetlist is empty.
    fn project(self: *ExecNode, ec: EContext, passthrough: ?*const Slot) Error!*Slot {
        if (self.plan.targetlist.len == 0) {
            const p = passthrough.?;
            self.slot.storeVirtual(p.values, p.tid);
            return &self.slot;
        }
        for (self.plan.targetlist, self.proj_values) |te, *out|
            out.* = try evalExpr(self.env, te.expr, ec);
        self.slot.storeVirtual(self.proj_values, if (passthrough) |p| p.tid else .{});
        return &self.slot;
    }

    pub fn next(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        return switch (self.state) {
            .seq_scan => self.nextSeqScan(outer),
            .index_scan => self.nextIndexScan(outer),
            .nest_loop => self.nextNestLoop(outer),
            .hash_join => self.nextHashJoin(outer),
            .merge_join => self.nextMergeJoin(outer),
            .sort => self.nextSort(outer),
            .agg => self.nextAgg(outer),
            .limit => self.nextLimit(outer),
            .unique => self.nextUnique(outer),
            .result => self.nextResult(outer),
            .values_scan => self.nextValues(outer),
            .function_scan => self.nextFunctionScan(outer),
            .modify_table => self.nextModify(outer),
            .append => self.nextAppend(outer),
        };
    }

    fn nextSeqScan(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const rel = self.plan.node.seq_scan.rel;
        const s = &self.state.seq_scan;
        if (s.scan == null) {
            s.scan = heap.heapBeginScan(self.env.heap, rel.heap_rel, self.env.snapshot, self.env.txn, .mvcc) catch |err|
                return mapStorageError(err);
        }
        while (true) {
            const tid = (s.scan.?.getNext() catch |err| return mapStorageError(err)) orelse return null;
            var row_slot = Slot{};
            row_slot.storeVirtual(s.scan.?.values, tid);
            // Correlated subquery quals reference the outer row.
            const ec = EContext{ .scan = &row_slot, .outer = outer };
            if (!try evalQual(self.env, self.plan.qual, ec)) continue;
            return self.project(ec, &row_slot);
        }
    }

    fn nextIndexScan(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.index_scan;
        const s = &self.state.index_scan;
        if (s.scan == null) {
            s.keys = self.env.alloc.alloc(nbtree.ScanKey, n.scan_keys.len) catch return oom();
            for (n.scan_keys, s.keys) |q, *k| {
                const v = try evalExpr(self.env, q.expr, .{ .outer = outer });
                k.* = .{
                    .attno = q.attno,
                    .strategy = q.strategy,
                    .arg = v,
                    .search_null = q.search_null,
                    .search_not_null = q.search_not_null,
                };
            }
            s.key_values = self.env.alloc.alloc(Datum, n.index.desc.keys.len) catch return oom();
            s.scan = nbtree.btbeginscan(self.env.btEnv(), n.index.desc, s.keys, n.direction) catch |err|
                return mapStorageError(err);
        }
        while (true) {
            const tid_bt = (s.scan.?.next(s.key_values) catch |err| return mapStorageError(err)) orelse return null;
            const tid = ItemPointer{ .block = tid_bt.block, .offset = tid_bt.offset };
            // Fetch heap tuple, following HOT chain / redirect to the
            // version visible to our snapshot (index points at root).
            const fetched = try fetchVisibleVersion(self.env, n.rel, tid);
            const row = fetched orelse continue;
            var row_slot = Slot{};
            row_slot.storeVirtual(row.values, row.tid);
            const ec = EContext{ .scan = &row_slot, .outer = outer };
            if (!try evalQual(self.env, self.plan.qual, ec)) continue;
            return self.project(ec, &row_slot);
        }
    }

    fn nextNestLoop(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const jt = self.plan.node.nest_loop.join_type;
        if (jt == .right or jt == .full)
            return raise(elog.Sqlstate.feature_not_supported, "nestloop right/full join: planner must swap sides", .{});
        const s = &self.state.nest_loop;
        while (true) {
            if (s.outer_row == null) {
                const l = (try s.left.next(outer)) orelse return null;
                s.outer_row = try dupeRow(self.env, l.values, l.tid);
                s.outer_matched = false;
                try s.right.rescan();
            }
            var outer_slot = Slot{};
            outer_slot.storeVirtual(s.outer_row.?.values, s.outer_row.?.tid);
            if (try s.right.next(&outer_slot)) |r| {
                const right_row = try dupeRow(self.env, r.values, r.tid);
                // Join qual is plan.qual; test before emitting.
                if (try self.joinQualPasses(s.outer_row.?, right_row)) {
                    s.outer_matched = true;
                    if (jt == .semi) {
                        const out = try self.emitJoin(&s.join_values, s.outer_row.?, right_row);
                        s.outer_row = null;
                        return out;
                    }
                    if (jt == .anti) continue;
                    return self.emitJoin(&s.join_values, s.outer_row.?, right_row);
                }
                continue;
            }
            // Inner exhausted for this outer row.
            const finished = s.outer_row.?;
            const matched = s.outer_matched;
            s.outer_row = null;
            if (!matched and jt == .left)
                return self.emitJoinNullRight(&s.join_values, finished, s.right);
            if (!matched and jt == .anti)
                return self.emitJoinNullRight(&s.join_values, finished, s.right);
        }
    }

    fn joinQualPasses(self: *ExecNode, left: Row, right: Row) Error!bool {
        var ls = Slot{};
        ls.storeVirtual(left.values, left.tid);
        var rs = Slot{};
        rs.storeVirtual(right.values, right.tid);
        return evalQual(self.env, self.plan.qual, .{ .outer = &ls, .inner = &rs });
    }

    /// Declared join input widths from the plan node (0 = unknown).
    fn joinWidths(self: *ExecNode) struct { left: usize, right: usize } {
        return switch (self.plan.node) {
            .nest_loop => |n| .{ .left = n.left_width, .right = n.right_width },
            .hash_join => |n| .{ .left = n.left_width, .right = n.right_width },
            .merge_join => |n| .{ .left = n.left_width, .right = n.right_width },
            else => .{ .left = 0, .right = 0 },
        };
    }

    fn emitJoin(self: *ExecNode, join_values: *[]Datum, left: Row, right: Row) Error!*Slot {
        const w = self.joinWidths();
        return self.emitJoinParts(
            join_values,
            left,
            right,
            if (w.left != 0) w.left else left.values.len,
            if (w.right != 0) w.right else right.values.len,
        );
    }
    fn emitJoinNullRight(self: *ExecNode, join_values: *[]Datum, left: Row, right_node: *ExecNode) Error!*Slot {
        _ = right_node;
        // Right width: declared plan width first; else infer from a
        // previous joined row. (Inferring alone broke psql \d: the
        // first LEFT JOIN row is unmatched, so no previous row
        // exists and the null-extended slot came out too narrow.)
        const w = self.joinWidths();
        const right_natts = if (w.right != 0)
            w.right
        else if (join_values.len > left.values.len)
            join_values.len - left.values.len
        else
            0;
        const left_natts = if (w.left != 0) w.left else left.values.len;
        return self.emitJoinParts(join_values, left, null, left_natts, right_natts);
    }
    fn emitJoinNullLeft(self: *ExecNode, join_values: *[]Datum, right: Row) Error!*Slot {
        const w = self.joinWidths();
        const left_natts = if (w.left != 0)
            w.left
        else if (join_values.len > right.values.len)
            join_values.len - right.values.len
        else
            0;
        const right_natts = if (w.right != 0) w.right else right.values.len;
        return self.emitJoinParts(join_values, null, right, left_natts, right_natts);
    }
    fn emitJoinParts(self: *ExecNode, join_values: *[]Datum, left: ?Row, right: ?Row, left_natts: usize, right_natts: usize) Error!*Slot {
        const total = left_natts + right_natts;
        if (join_values.len != total)
            join_values.* = self.env.alloc.alloc(Datum, total) catch return oom();
        // Bounds-guarded: a row narrower than the declared width
        // pads with NULLs rather than panicking.
        for (0..left_natts) |i|
            join_values.*[i] = if (left != null and i < left.?.values.len) left.?.values[i] else Datum.null_datum;
        for (0..right_natts) |i|
            join_values.*[left_natts + i] = if (right != null and i < right.?.values.len) right.?.values[i] else Datum.null_datum;
        var joined = Slot{};
        joined.storeVirtual(join_values.*, .{});
        var ls = Slot{};
        var rs = Slot{};
        if (left) |l| ls.storeVirtual(l.values, l.tid) else {
            const nulls = self.env.alloc.alloc(Datum, left_natts) catch return oom();
            @memset(nulls, Datum.null_datum);
            ls.storeVirtual(nulls, .{});
        }
        if (right) |r| rs.storeVirtual(r.values, r.tid) else {
            const nulls = self.env.alloc.alloc(Datum, right_natts) catch return oom();
            @memset(nulls, Datum.null_datum);
            rs.storeVirtual(nulls, .{});
        }
        const ec = EContext{ .scan = &joined, .outer = &ls, .inner = &rs };
        return self.project(ec, &joined);
    }

    fn nextHashJoin(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.hash_join;
        const s = &self.state.hash_join;
        if (!s.built) {
            s.built = true;
            var rows = std.ArrayList(Row).empty;
            var table = std.StringHashMap(std.ArrayList(usize)).init(self.env.alloc);
            while (try s.right.next(outer)) |r| {
                const row = try dupeRow(self.env, r.values, r.tid);
                const idx = rows.items.len;
                rows.append(self.env.alloc, row) catch return oom();
                var slot = Slot{};
                slot.storeVirtual(row.values, row.tid);
                const key = try joinKeyEncode(self.env, n.keys, .inner, &slot);
                if (key) |k| {
                    const gop = table.getOrPut(k) catch return oom();
                    if (!gop.found_existing) gop.value_ptr.* = std.ArrayList(usize).empty;
                    gop.value_ptr.append(self.env.alloc, idx) catch return oom();
                }
            }
            s.inner_rows = rows.toOwnedSlice(self.env.alloc) catch return oom();
            s.inner_matched = self.env.alloc.alloc(bool, s.inner_rows.len) catch return oom();
            @memset(s.inner_matched, false);
            s.table = table;
        }
        while (true) {
            if (s.phase == .unmatched) {
                // Right/full: emit inner rows never matched.
                while (s.emit_unmatched_inner < s.inner_rows.len) {
                    const i = s.emit_unmatched_inner;
                    s.emit_unmatched_inner += 1;
                    if (s.inner_matched[i]) continue;
                    return self.emitJoinNullLeft(&s.join_values, s.inner_rows[i]);
                }
                return null;
            }
            if (s.outer_row == null) {
                const l = (try s.left.next(outer)) orelse {
                    if (n.join_type == .right or n.join_type == .full) {
                        s.phase = .unmatched;
                        continue;
                    }
                    return null;
                };
                s.outer_row = try dupeRow(self.env, l.values, l.tid);
                s.outer_matched = false;
                s.cand_idx = 0;
                var slot = Slot{};
                slot.storeVirtual(s.outer_row.?.values, s.outer_row.?.tid);
                const key = try joinKeyEncode(self.env, n.keys, .outer, &slot);
                s.candidates = if (key) |k|
                    if (s.table.?.get(k)) |list| list.items else &.{}
                else
                    &.{};
            }
            while (s.cand_idx < s.candidates.len) {
                const i = s.candidates[s.cand_idx];
                s.cand_idx += 1;
                const right_row = s.inner_rows[i];
                if (!try self.joinQualPasses(s.outer_row.?, right_row)) continue;
                s.inner_matched[i] = true;
                s.outer_matched = true;
                switch (n.join_type) {
                    .semi => {
                        const out = try self.emitJoin(&s.join_values, s.outer_row.?, right_row);
                        s.outer_row = null;
                        return out;
                    },
                    .anti => continue,
                    else => return self.emitJoin(&s.join_values, s.outer_row.?, right_row),
                }
            }
            const finished = s.outer_row.?;
            const matched = s.outer_matched;
            s.outer_row = null;
            if (!matched and (n.join_type == .left or n.join_type == .full or n.join_type == .anti)) {
                if (self.joinWidths().right == 0 and s.inner_rows.len > 0) {
                    // No declared width: seed join_values so the
                    // helper can infer right width from inner rows.
                    const total = finished.values.len + s.inner_rows[0].values.len;
                    if (s.join_values.len != total)
                        s.join_values = self.env.alloc.alloc(Datum, total) catch return oom();
                }
                return self.emitJoinNullRight(&s.join_values, finished, s.right);
            }
        }
    }

    fn nextMergeJoin(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.merge_join;
        const s = &self.state.merge_join;
        if (s.inner_rows == null) {
            // Inner is materialized once (mark/restore equivalent);
            // both inputs must arrive sorted on the join keys.
            var rows = std.ArrayList(Row).empty;
            while (try s.right.next(outer)) |r|
                rows.append(self.env.alloc, try dupeRow(self.env, r.values, r.tid)) catch return oom();
            s.inner_rows = rows.toOwnedSlice(self.env.alloc) catch return oom();
            s.inner_matched = self.env.alloc.alloc(bool, s.inner_rows.?.len) catch return oom();
            @memset(s.inner_matched, false);
        }
        const inner = s.inner_rows.?;
        while (true) {
            if (s.phase == .unmatched) {
                while (s.emit_unmatched_inner < inner.len) {
                    const i = s.emit_unmatched_inner;
                    s.emit_unmatched_inner += 1;
                    if (s.inner_matched[i]) continue;
                    return self.emitJoinNullLeft(&s.join_values, inner[i]);
                }
                return null;
            }
            if (s.outer_row == null) {
                const l = (try s.left.next(outer)) orelse {
                    if (n.join_type == .right or n.join_type == .full) {
                        s.phase = .unmatched;
                        continue;
                    }
                    return null;
                };
                s.outer_row = try dupeRow(self.env, l.values, l.tid);
                s.outer_matched = false;
                // Advance inner past keys < outer key; find equal group.
                while (s.inner_pos < inner.len) {
                    const ord = try self.mergeCompare(s.outer_row.?, inner[s.inner_pos]);
                    if (ord == .gt) {
                        s.inner_pos += 1;
                    } else break;
                }
                s.group_start = s.inner_pos;
                s.group_end = s.inner_pos;
                while (s.group_end < inner.len) {
                    const ord = try self.mergeCompare(s.outer_row.?, inner[s.group_end]);
                    if (ord != .eq) break;
                    s.group_end += 1;
                }
                s.group_idx = s.group_start;
            }
            while (s.group_idx < s.group_end) {
                const i = s.group_idx;
                s.group_idx += 1;
                if (!try self.joinQualPasses(s.outer_row.?, inner[i])) continue;
                s.inner_matched[i] = true;
                s.outer_matched = true;
                switch (n.join_type) {
                    .semi => {
                        const out = try self.emitJoin(&s.join_values, s.outer_row.?, inner[i]);
                        s.outer_row = null;
                        return out;
                    },
                    .anti => continue,
                    else => return self.emitJoin(&s.join_values, s.outer_row.?, inner[i]),
                }
            }
            const finished = s.outer_row.?;
            const matched = s.outer_matched;
            s.outer_row = null;
            if (!matched and (n.join_type == .left or n.join_type == .full or n.join_type == .anti)) {
                if (self.joinWidths().right == 0 and inner.len > 0) {
                    const total = finished.values.len + inner[0].values.len;
                    if (s.join_values.len != total)
                        s.join_values = self.env.alloc.alloc(Datum, total) catch return oom();
                }
                return self.emitJoinNullRight(&s.join_values, finished, s.right);
            }
        }
    }

    /// Compare outer join keys vs inner join keys (NULLs never equal:
    /// treated as greater than any value, PG mergejoin skips them).
    fn mergeCompare(self: *ExecNode, left: Row, right: Row) Error!std.math.Order {
        const keys = self.plan.node.merge_join.keys;
        var ls = Slot{};
        ls.storeVirtual(left.values, left.tid);
        var rs = Slot{};
        rs.storeVirtual(right.values, right.tid);
        for (keys) |k| {
            const lv = try evalExpr(self.env, k.outer_expr, .{ .outer = &ls, .scan = &ls });
            const rv = try evalExpr(self.env, k.inner_expr, .{ .inner = &rs, .scan = &rs });
            if (lv.isNull() or rv.isNull()) {
                if (lv.isNull() and rv.isNull()) continue;
                return if (lv.isNull()) .gt else .lt;
            }
            const ord = compareDatums(k.outer_expr.result_type, lv, rv);
            if (ord != .eq) return ord;
        }
        return .eq;
    }

    fn nextSort(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.sort;
        const s = &self.state.sort;
        if (s.rows == null) {
            const Keyed = struct { row: Row, keys: []Datum };
            var keyed = std.ArrayList(Keyed).empty;
            while (try s.child.next(outer)) |r| {
                const row = try dupeRow(self.env, r.values, r.tid);
                var slot = Slot{};
                slot.storeVirtual(row.values, row.tid);
                const keys = self.env.alloc.alloc(Datum, n.keys.len) catch return oom();
                for (n.keys, keys) |k, *kv| {
                    const v = try evalExpr(self.env, k.expr, .{ .scan = &slot, .outer = outer });
                    kv.* = v.dupe(self.env.alloc) catch return oom();
                }
                keyed.append(self.env.alloc, .{ .row = row, .keys = keys }) catch return oom();
            }
            const Ctx = struct {
                keys: []const SortKey,
                fn less(ctx: @This(), a: Keyed, b: Keyed) bool {
                    for (ctx.keys, a.keys, b.keys) |k, av, bv| {
                        if (av.isNull() or bv.isNull()) {
                            if (av.isNull() and bv.isNull()) continue;
                            const null_first = k.nullsFirst();
                            return if (av.isNull()) null_first else !null_first;
                        }
                        const ord = compareDatums(k.expr.result_type, av, bv);
                        if (ord != .eq) return if (k.desc) ord == .gt else ord == .lt;
                    }
                    return false;
                }
            };
            std.sort.block(Keyed, keyed.items, Ctx{ .keys = n.keys }, Ctx.less);
            const rows = self.env.alloc.alloc(Row, keyed.items.len) catch return oom();
            for (keyed.items, rows) |k, *r| r.* = k.row;
            s.rows = rows;
        }
        if (s.idx >= s.rows.?.len) return null;
        const row = s.rows.?[s.idx];
        s.idx += 1;
        var slot = Slot{};
        slot.storeVirtual(row.values, row.tid);
        if (!try evalQual(self.env, self.plan.qual, .{ .scan = &slot, .outer = outer }))
            return self.nextSort(outer);
        return self.project(.{ .scan = &slot, .outer = outer }, &slot);
    }

    fn nextAgg(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const is_hash = self.plan.node == .hash_agg;
        const group_exprs = if (is_hash) self.plan.node.hash_agg.group_exprs else self.plan.node.group_agg.group_exprs;
        const agg_specs = if (is_hash) self.plan.node.hash_agg.aggs else self.plan.node.group_agg.aggs;
        const s = &self.state.agg;
        if (s.groups == null) {
            var groups = std.ArrayList(GroupState).empty;
            var table = std.StringHashMap(usize).init(self.env.alloc);
            var last_key: ?[]u8 = null;
            while (try s.child.next(outer)) |r| {
                const row = try dupeRow(self.env, r.values, r.tid);
                var slot = Slot{};
                slot.storeVirtual(row.values, row.tid);
                const ec = EContext{ .scan = &slot, .outer = outer };
                const key_values = self.env.alloc.alloc(Datum, group_exprs.len) catch return oom();
                var key_buf = std.ArrayList(u8).empty;
                for (group_exprs, key_values) |ge, *kv| {
                    const v = try evalExpr(self.env, ge, ec);
                    kv.* = v.dupe(self.env.alloc) catch return oom();
                    try encodeKey(self.env, &key_buf, ge.result_type, v);
                }
                const key = key_buf.toOwnedSlice(self.env.alloc) catch return oom();
                var gidx: usize = undefined;
                if (is_hash) {
                    if (table.get(key)) |existing| {
                        gidx = existing;
                    } else {
                        gidx = groups.items.len;
                        table.put(key, gidx) catch return oom();
                        try appendGroup(self.env, &groups, key_values, agg_specs);
                    }
                } else {
                    // GroupAgg: input sorted; new group on key change.
                    if (last_key == null or !std.mem.eql(u8, last_key.?, key)) {
                        gidx = groups.items.len;
                        last_key = key;
                        try appendGroup(self.env, &groups, key_values, agg_specs);
                    } else {
                        gidx = groups.items.len - 1;
                    }
                }
                for (groups.items[gidx].aggs, agg_specs) |*st, spec|
                    try st.transition(self.env, spec, ec);
            }
            // Aggregate without GROUP BY over empty input: one row.
            if (group_exprs.len == 0 and groups.items.len == 0)
                try appendGroup(self.env, &groups, &.{}, agg_specs);
            s.groups = groups.toOwnedSlice(self.env.alloc) catch return oom();
        }
        while (s.idx < s.groups.?.len) {
            const g = &s.groups.?[s.idx];
            s.idx += 1;
            const agg_values = self.env.alloc.alloc(Datum, agg_specs.len) catch return oom();
            for (g.aggs, agg_values) |*st, *av| av.* = try st.final();
            var key_slot = Slot{};
            key_slot.storeVirtual(g.key_values, .{});
            const ec = EContext{ .scan = &key_slot, .outer = outer, .agg_values = agg_values };
            if (!try evalQual(self.env, self.plan.qual, ec)) continue; // HAVING
            return self.project(ec, &key_slot);
        }
        return null;
    }

    fn nextLimit(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.limit;
        const s = &self.state.limit;
        if (!s.started) {
            s.started = true;
            if (n.offset) |e| {
                const v = try evalExpr(self.env, e, .{ .outer = outer });
                s.to_skip = if (v.isNull()) 0 else @max(0, v.asInt());
            }
            if (n.count) |e| {
                const v = try evalExpr(self.env, e, .{ .outer = outer });
                s.remaining = if (v.isNull()) null else @max(0, v.asInt());
            }
            while (s.to_skip > 0) : (s.to_skip -= 1) {
                if ((try s.child.next(outer)) == null) return null;
            }
        }
        if (s.remaining) |*rem| {
            if (rem.* <= 0) return null;
            rem.* -= 1;
        }
        const r = (try s.child.next(outer)) orelse return null;
        const ec = EContext{ .scan = r, .outer = outer };
        if (!try evalQual(self.env, self.plan.qual, ec)) return self.nextLimit(outer);
        return self.project(ec, r);
    }

    fn nextUnique(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.unique;
        const s = &self.state.unique;
        while (try s.child.next(outer)) |r| {
            const row = try dupeRow(self.env, r.values, r.tid);
            var slot = Slot{};
            slot.storeVirtual(row.values, row.tid);
            const keys = self.env.alloc.alloc(Datum, n.key_exprs.len) catch return oom();
            for (n.key_exprs, keys) |ke, *kv| {
                const v = try evalExpr(self.env, ke, .{ .scan = &slot, .outer = outer });
                kv.* = v.dupe(self.env.alloc) catch return oom();
            }
            if (s.prev_keys) |prev| {
                var same = true;
                for (n.key_exprs, prev, keys) |ke, pv, kv| {
                    // Unique treats NULLs as equal (DISTINCT semantics).
                    if (pv.isNull() and kv.isNull()) continue;
                    if (pv.isNull() or kv.isNull() or compareDatums(ke.result_type, pv, kv) != .eq) {
                        same = false;
                        break;
                    }
                }
                if (same) continue;
            }
            s.prev_keys = keys;
            if (!try evalQual(self.env, self.plan.qual, .{ .scan = &slot, .outer = outer })) continue;
            return self.project(.{ .scan = &slot, .outer = outer }, &slot);
        }
        return null;
    }

    fn nextAppend(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.append;
        const s = &self.state.append;
        while (s.idx < s.children.len) {
            const r = (try s.children[s.idx].next(outer)) orelse {
                s.idx += 1;
                continue;
            };
            const row = try dupeRow(self.env, r.values, r.tid);
            if (n.distinct) {
                if (s.seen == null) s.seen = std.StringHashMap(void).init(self.env.alloc);
                var key_buf = std.ArrayList(u8).empty;
                for (row.values, 0..) |v, i| {
                    const ty: Oid = if (i < n.col_types.len) n.col_types[i] else types.TEXTOID;
                    try encodeKey(self.env, &key_buf, ty, v);
                }
                const key = key_buf.toOwnedSlice(self.env.alloc) catch return oom();
                if (s.seen.?.contains(key)) continue;
                s.seen.?.put(key, {}) catch return oom();
            }
            var slot = Slot{};
            slot.storeVirtual(row.values, row.tid);
            if (!try evalQual(self.env, self.plan.qual, .{ .scan = &slot, .outer = outer })) continue;
            return self.project(.{ .scan = &slot, .outer = outer }, &slot);
        }
        return null;
    }

    fn nextResult(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const s = &self.state.result;
        if (s.child) |child| {
            while (try child.next(outer)) |r| {
                const ec = EContext{ .scan = r, .outer = outer };
                if (!try evalQual(self.env, self.plan.qual, ec)) continue;
                return self.project(ec, r);
            }
            return null;
        }
        if (s.done) return null;
        s.done = true;
        const ec = EContext{ .outer = outer };
        if (!try evalQual(self.env, self.plan.qual, ec)) return null;
        var empty = Slot{};
        empty.storeVirtual(&.{}, .{});
        return self.project(ec, &empty);
    }

    fn nextValues(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.values_scan;
        const s = &self.state.values_scan;
        while (s.idx < n.rows.len) {
            const row_exprs = n.rows[s.idx];
            s.idx += 1;
            if (s.values.len != row_exprs.len)
                s.values = self.env.alloc.alloc(Datum, row_exprs.len) catch return oom();
            for (row_exprs, s.values) |e, *v|
                v.* = try evalExpr(self.env, e, .{ .outer = outer });
            var slot = Slot{};
            slot.storeVirtual(s.values, .{});
            const ec = EContext{ .scan = &slot, .outer = outer };
            if (!try evalQual(self.env, self.plan.qual, ec)) continue;
            return self.project(ec, &slot);
        }
        return null;
    }

    fn nextFunctionScan(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const n = self.plan.node.function_scan;
        const s = &self.state.function_scan;
        if (!s.started) {
            s.started = true;
            s.empty = true;
            // Args may reference the outer (correlated) slot.
            const ec = EContext{ .outer = outer };
            const start = try evalExpr(self.env, n.args[0], ec);
            const stop = try evalExpr(self.env, n.args[1], ec);
            const step = if (n.args.len > 2) try evalExpr(self.env, n.args[2], ec) else Datum.fromInt(1);
            if (!start.isNull() and !stop.isNull() and !step.isNull() and step.asInt() != 0) {
                s.cur = start.asInt();
                s.stop = stop.asInt();
                s.step = step.asInt();
                s.empty = false;
            }
        }
        while (!s.empty) {
            if ((s.step > 0 and s.cur > s.stop) or (s.step < 0 and s.cur < s.stop)) {
                s.empty = true;
                break;
            }
            s.values[0] = Datum.fromInt(s.cur);
            s.cur += s.step;
            var slot = Slot{};
            slot.storeVirtual(&s.values, .{});
            const ec = EContext{ .scan = &slot, .outer = outer };
            if (!try evalQual(self.env, self.plan.qual, ec)) continue;
            return self.project(ec, &slot);
        }
        return null;
    }

    fn nextModify(self: *ExecNode, outer: ?*const Slot) Error!?*Slot {
        const s = &self.state.modify_table;
        if (!s.done) {
            s.done = true;
            s.returning = try execModifyTable(self.env, self.plan, s.child, outer);
        }
        if (s.idx >= s.returning.len) return null;
        const row = s.returning[s.idx];
        s.idx += 1;
        self.slot.storeVirtual(row.values, row.tid);
        return &self.slot;
    }
};

fn appendGroup(env: *Env, groups: *std.ArrayList(GroupState), key_values: []Datum, agg_specs: []const AggSpec) Error!void {
    const aggs = env.alloc.alloc(AggState, agg_specs.len) catch return oom();
    for (agg_specs, aggs) |spec, *st| {
        st.* = .{
            .kind = spec.kind,
            .arg_type = if (spec.arg) |a| a.result_type else types.INT8OID,
        };
    }
    groups.append(env.alloc, .{ .key_values = key_values, .aggs = aggs }) catch return oom();
}

fn joinKeyEncode(env: *Env, keys: []const JoinKey, side: enum { outer, inner }, slot: *const Slot) Error!?[]u8 {
    var buf = std.ArrayList(u8).empty;
    for (keys) |k| {
        const e = if (side == .outer) k.outer_expr else k.inner_expr;
        const ec: EContext = if (side == .outer)
            .{ .outer = slot, .scan = slot }
        else
            .{ .inner = slot, .scan = slot };
        const v = try evalExpr(env, e, ec);
        if (v.isNull()) return null; // NULL keys never join-match
        try encodeKey(env, &buf, e.result_type, v);
    }
    return buf.toOwnedSlice(env.alloc) catch return oom();
}

/// Fetch the version of the row at `tid` visible to env.snapshot,
/// following LP_REDIRECT and HOT chains. Values are duped into the
/// query arena. Null when no version is visible.
pub fn fetchVisibleVersion(env: *Env, rel: RelHandle, tid_in: ItemPointer) Error!?Row {
    var tid = tid_in;
    var guard: usize = 0;
    while (true) {
        guard += 1;
        if (guard > 10_000) return raise(elog.Sqlstate.internal_error, "HOT chain too long", .{});
        // Resolve redirect line pointers.
        const f = heap.fetchTuple(env.heap, rel.heap_rel, tid, .share) catch |err| return mapStorageError(err);
        if (f == null) {
            const target = try redirectTarget(env, rel, tid);
            if (target) |t| {
                tid = t;
                continue;
            }
            return null;
        }
        const fetch = f.?;
        const hdr = heap.headerOf(fetch.tuple);
        const visible = env.heap.satisfiesMVCC(hdr, env.snapshot, env.txn, fetch.buf) catch |err| {
            heap.releaseFetch(env.heap, fetch, .share);
            return mapStorageError(err);
        };
        if (visible) {
            const values = env.alloc.alloc(Datum, rel.desc().natts) catch return oom();
            heap.deformTuple(rel.desc(), fetch.tuple, values) catch |err| {
                heap.releaseFetch(env.heap, fetch, .share);
                return mapStorageError(err);
            };
            // Dupe bytes before unpinning.
            for (values) |*v| v.* = v.dupe(env.alloc) catch return oom();
            heap.releaseFetch(env.heap, fetch, .share);
            return .{ .values = values, .tid = tid };
        }
        const hot = hdr.t_infomask2 & heap.HEAP_HOT_UPDATED != 0;
        const ctid = heap.tupleCtid(hdr);
        heap.releaseFetch(env.heap, fetch, .share);
        if (hot and !ctid.eql(tid)) {
            tid = ctid;
            continue;
        }
        return null;
    }
}

fn redirectTarget(env: *Env, rel: RelHandle, tid: ItemPointer) Error!?ItemPointer {
    const pool = env.heap.pool;
    const buf = pool.readBuffer(rel.heap_rel.locator, .main, tid.block) catch |err| return mapStorageError(err);
    defer pool.unpinBuffer(buf);
    pool.lockBuffer(buf, .share);
    defer pool.unlockBuffer(buf, .share);
    const page = pool.page(buf);
    if (bufpage.pageIsNew(page) or tid.offset > bufpage.pageGetMaxOffsetNumber(page) or
        tid.offset < bufpage.FirstOffsetNumber) return null;
    const id = bufpage.pageGetItemId(page, tid.offset);
    if (id.lp_flags != bufpage.LP_REDIRECT) return null;
    return .{ .block = tid.block, .offset = @intCast(id.lp_off) };
}

/// Fetch newest version for EPQ (satisfiesSelf semantics), following
/// ctid chain from `tid`. Null when deleted/invisible to us.
fn fetchLatestVersion(env: *Env, rel: RelHandle, tid_in: ItemPointer) Error!?Row {
    var tid = tid_in;
    var guard: usize = 0;
    while (true) {
        guard += 1;
        if (guard > 10_000) return raise(elog.Sqlstate.internal_error, "update chain too long", .{});
        const f = heap.fetchTuple(env.heap, rel.heap_rel, tid, .share) catch |err| return mapStorageError(err);
        if (f == null) {
            const target = try redirectTarget(env, rel, tid);
            if (target) |t| {
                tid = t;
                continue;
            }
            return null;
        }
        const fetch = f.?;
        const hdr = heap.headerOf(fetch.tuple);
        const visible = env.heap.satisfiesSelf(hdr, env.txn, fetch.buf) catch |err| {
            heap.releaseFetch(env.heap, fetch, .share);
            return mapStorageError(err);
        };
        if (visible) {
            const values = env.alloc.alloc(Datum, rel.desc().natts) catch return oom();
            heap.deformTuple(rel.desc(), fetch.tuple, values) catch |err| {
                heap.releaseFetch(env.heap, fetch, .share);
                return mapStorageError(err);
            };
            for (values) |*v| v.* = v.dupe(env.alloc) catch return oom();
            heap.releaseFetch(env.heap, fetch, .share);
            return .{ .values = values, .tid = tid };
        }
        // Not visible to self: if updated (ctid moved), follow; if
        // deleted or aborted insert, row is gone for EPQ purposes.
        const ctid = heap.tupleCtid(hdr);
        const updated = !ctid.eql(tid) and
            hdr.t_infomask & heap.HEAP_XMAX_INVALID == 0 and
            !heap.xmaxIsLockedOnly(hdr.t_infomask);
        heap.releaseFetch(env.heap, fetch, .share);
        if (updated) {
            tid = ctid;
            continue;
        }
        return null;
    }
}

// ---------------------------------------------------------------------
// ModifyTable (nodeModifyTable.c subset + EvalPlanQual, design/03 §6)
// ---------------------------------------------------------------------

const UniqueCheckCtx = struct {
    env: *Env,
    rel: RelHandle,
    /// TID of the row being inserted/updated (self is not a conflict).
    self_tid: ItemPointer,

    fn isLive(ctx_opaque: *anyopaque, tid_bt: nbtree.ItemPointer) bool {
        const ctx: *UniqueCheckCtx = @ptrCast(@alignCast(ctx_opaque));
        var tid = ItemPointer{ .block = tid_bt.block, .offset = tid_bt.offset };
        // Dirty read: if another transaction is inserting/deleting
        // this tuple, wait for it, then re-evaluate (PG _bt_check_unique
        // + SpeculativeInsertionWait equivalent, simplified).
        var guard: usize = 0;
        while (guard < 1000) : (guard += 1) {
            if (tid.eql(ctx.self_tid)) return false;
            const f = heap.fetchTuple(ctx.env.heap, ctx.rel.heap_rel, tid, .share) catch return true;
            if (f == null) {
                // LP_REDIRECT (pruned HOT chain root): the chain head
                // decides. A HOT successor has no index entry of its
                // own, so assuming "live" here would false-positive
                // when that head was since updated non-HOT by us.
                // LP_DEAD/LP_UNUSED: dead, does not block.
                const target = redirectTarget(ctx.env, ctx.rel, tid) catch return true;
                if (target) |t| {
                    tid = t;
                    continue;
                }
                return false;
            }
            const fetch = f.?;
            const hdr = heap.headerOf(fetch.tuple);
            const own_xid = ctx.env.txn.xid;
            // Deleted/updated by our own transaction: dead for
            // uniqueness, whatever the command id. This is the
            // non-HOT UPDATE case (e.g. pgbench fillfactor=100 pages
            // have no room for a HOT successor): heapUpdate stamps
            // the old version xmax=own xid, cmax=current cid, then
            // insertIntoIndexes checks the new entry against the old
            // one. satisfiesDirty reports cmax >= curcid as visible
            // (snapshot semantics), which must not be read as a live
            // duplicate — PG _bt_check_unique treats a tuple updated
            // by the current transaction as no conflict; the
            // successor version carries its own index entry.
            if (own_xid != heap.InvalidTransactionId and hdr.t_xmax == own_xid and
                hdr.t_infomask & heap.HEAP_XMAX_INVALID == 0 and
                !heap.xmaxIsLockedOnly(hdr.t_infomask))
            {
                heap.releaseFetch(ctx.env.heap, fetch, .share);
                return false;
            }
            // Inserted by our own transaction and not deleted above:
            // live, even within the inserting command (multi-row
            // INSERT / COPY duplicates must conflict). satisfiesDirty
            // hides cmin >= curcid, which is snapshot visibility, not
            // uniqueness liveness.
            if (own_xid != heap.InvalidTransactionId and hdr.t_xmin == own_xid and
                !heap.xminFrozen(hdr) and
                hdr.t_infomask & heap.HEAP_XMIN_INVALID == 0)
            {
                heap.releaseFetch(ctx.env.heap, fetch, .share);
                return true;
            }
            const dirty = ctx.env.heap.satisfiesDirty(hdr, ctx.env.txn, fetch.buf) catch {
                heap.releaseFetch(ctx.env.heap, fetch, .share);
                return true;
            };
            const xmax = dirty.xmax;
            const visible = dirty.visible;
            // A tuple deleted/updated by a committed txn is dead even
            // though satisfiesDirty may report it visible (xmax set).
            const xmax_committed = hdr.t_infomask & heap.HEAP_XMAX_COMMITTED != 0 and
                !heap.xmaxIsLockedOnly(hdr.t_infomask);
            heap.releaseFetch(ctx.env.heap, fetch, .share);
            if (xmax != heap.InvalidTransactionId and xmax != ctx.env.txn.xid) {
                ctx.env.waitXid(xmax) catch return true;
                continue;
            }
            if (xmax_committed) return false;
            return visible;
        }
        return true;
    }
};

fn insertIntoIndexes(env: *Env, rel: RelHandle, values: []const Datum, tid: ItemPointer) Error!void {
    for (rel.indexes) |idx| {
        const key_values = env.alloc.alloc(Datum, idx.key_atts.len) catch return oom();
        for (idx.key_atts, key_values) |attno, *kv| kv.* = values[attno - 1];
        var ctx = UniqueCheckCtx{ .env = env, .rel = rel, .self_tid = tid };
        const vis: ?nbtree.HeapVisibility = if (idx.desc.unique)
            .{ .ctx = &ctx, .is_live_fn = UniqueCheckCtx.isLive }
        else
            null;
        nbtree.btinsert(env.btEnv(), idx.desc, key_values, .{ .block = tid.block, .offset = tid.offset }, vis) catch |err| {
            if (err == error.UniqueViolation) {
                // Detail with key values, PG wording.
                var detail = std.ArrayList(u8).empty;
                detail.appendSlice(env.alloc, "Key (") catch return oom();
                for (idx.key_atts, 0..) |attno, i| {
                    if (i > 0) detail.appendSlice(env.alloc, ", ") catch return oom();
                    detail.appendSlice(env.alloc, rel.desc().attrs[attno - 1].attname) catch return oom();
                }
                detail.appendSlice(env.alloc, ")=(") catch return oom();
                for (idx.key_atts, 0..) |attno, i| {
                    if (i > 0) detail.appendSlice(env.alloc, ", ") catch return oom();
                    const attr = rel.desc().attrs[attno - 1];
                    const txt = datumToText(env, values[attno - 1], attr.atttypid) catch "?";
                    detail.appendSlice(env.alloc, txt) catch return oom();
                }
                detail.appendSlice(env.alloc, ") already exists.") catch return oom();
                var e = elog.Ereport.init(.ERROR);
                _ = e.errcode(elog.Sqlstate.unique_violation)
                    .errmsg("duplicate key value violates unique constraint \"{s}\"", .{idx.name})
                    .errdetail("{s}", .{detail.items})
                    .errconstraint(null, rel.relation().rd_rel.relname, idx.name);
                e.raise() catch |raise_err| return raise_err;
                unreachable;
            }
            return mapStorageError(err);
        };
    }
}

fn coerceRow(env: *Env, rel: RelHandle, values: []const Datum) Error![]Datum {
    const desc = rel.desc();
    if (values.len != desc.natts)
        return raise(elog.makeSqlstate("42601"), "INSERT has more expressions than target columns", .{});
    const out = env.alloc.alloc(Datum, desc.natts) catch return oom();
    for (desc.attrs, values, out) |attr, v, *o|
        o.* = try coerceToColumn(env, v, attr, rel.relation().rd_rel.relname);
    return out;
}

/// Execute ModifyTable fully; returns RETURNING rows (materialized).
/// Sets env.rows_affected.
fn execModifyTable(env: *Env, plan: *const Plan, child: *ExecNode, outer: ?*const Slot) Error![]Row {
    const n = plan.node.modify_table;
    const rel = n.rel;
    var returning = std.ArrayList(Row).empty;
    var affected: u64 = 0;

    // Drain and materialize the child first: scan nodes hold page
    // share-locks while positioned, and modifying rows on a locked
    // page would self-deadlock. Materializing also gives Halloween
    // protection (updated rows are not revisited by the scan).
    var inputs = std.ArrayList(Row).empty;
    while (try child.next(outer)) |r|
        inputs.append(env.alloc, try dupeRow(env, r.values, r.tid)) catch return oom();
    child.end();

    for (inputs.items) |input| {
        switch (n.operation) {
            .insert => {
                const values = try coerceRow(env, rel, input.values);
                const tid = heap.heapInsert(env.heap, rel.heap_rel, values, env.txn, .{}) catch |err|
                    return mapStorageError(err);
                try insertIntoIndexes(env, rel, values, tid);
                vacuum.noteInsert(rel.heap_rel.locator.db_oid, rel.relation().rd_id);
                affected += 1;
                if (plan.targetlist.len > 0) {
                    var slot = Slot{};
                    slot.storeVirtual(values, tid);
                    try appendReturning(env, plan, &returning, &slot);
                }
            },
            .delete, .update => {
                const done = try modifyOneRow(env, plan, input, &returning);
                if (done) affected += 1;
            },
        }
    }
    env.rows_affected = affected;
    return returning.toOwnedSlice(env.alloc) catch return oom();
}

fn appendReturning(env: *Env, plan: *const Plan, returning: *std.ArrayList(Row), slot: *const Slot) Error!void {
    const values = env.alloc.alloc(Datum, plan.targetlist.len) catch return oom();
    for (plan.targetlist, values) |te, *v| {
        const val = try evalExpr(env, te.expr, .{ .scan = slot });
        v.* = val.dupe(env.alloc) catch return oom();
    }
    returning.append(env.alloc, .{ .values = values, .tid = slot.tid }) catch return oom();
}

/// UPDATE/DELETE one row with EvalPlanQual retry loop. Returns true
/// when a row was actually updated/deleted.
fn modifyOneRow(env: *Env, plan: *const Plan, input: Row, returning: *std.ArrayList(Row)) Error!bool {
    const n = plan.node.modify_table;
    const rel = n.rel;
    var cur = input; // row version we are trying to modify
    var guard: usize = 0;
    while (true) {
        guard += 1;
        if (guard > 10_000)
            return raise(elog.Sqlstate.internal_error, "EvalPlanQual loop too long", .{});
        var tmfd: heap.TM_FailureData = .{};

        if (n.operation == .delete) {
            const result = heap.heapDelete(env.heap, rel.heap_rel, cur.tid, env.txn, &tmfd) catch |err|
                return mapStorageError(err);
            switch (result) {
                .ok => {
                    vacuum.noteDead(rel.heap_rel.locator.db_oid, rel.relation().rd_id);
                    if (plan.targetlist.len > 0) {
                        var slot = Slot{};
                        slot.storeVirtual(cur.values, cur.tid);
                        try appendReturning(env, plan, returning, &slot);
                    }
                    return true;
                },
                .being_modified => {
                    try env.waitXid(tmfd.xmax);
                    // After wait, row may be updated/deleted: EPQ.
                    const latest = try epqRefetch(env, plan, cur.tid) orelse return false;
                    cur = latest;
                    continue;
                },
                .updated => {
                    const latest = try epqRefetch(env, plan, tmfd.ctid) orelse return false;
                    cur = latest;
                    continue;
                },
                .deleted, .invisible => return false,
                .self_modified => {
                    if (tmfd.cmax >= env.txn.cid) return false;
                    const latest = try epqRefetch(env, plan, tmfd.ctid) orelse return false;
                    cur = latest;
                    continue;
                },
                .would_block => return raise(elog.Sqlstate.lock_not_available, "could not obtain lock on row", .{}),
            }
        }

        // UPDATE: compute new values from cur (newest known version).
        var cur_slot = Slot{};
        cur_slot.storeVirtual(cur.values, cur.tid);
        const new_values = env.alloc.alloc(Datum, rel.desc().natts) catch return oom();
        for (new_values, 0..) |*nv, i| {
            if (i < n.update_exprs.len and n.update_exprs[i] != null) {
                nv.* = try evalExpr(env, n.update_exprs[i].?, .{ .scan = &cur_slot });
            } else {
                nv.* = cur.values[i];
            }
        }
        const coerced = try coerceRow(env, rel, new_values);
        const upd = heap.heapUpdate(env.heap, rel.heap_rel, cur.tid, coerced, env.txn, &tmfd) catch |err|
            return mapStorageError(err);
        switch (upd.result) {
            .ok => {
                if (!upd.hot) try insertIntoIndexes(env, rel, coerced, upd.new_tid);
                vacuum.noteUpdate(rel.heap_rel.locator.db_oid, rel.relation().rd_id);
                if (plan.targetlist.len > 0) {
                    var slot = Slot{};
                    slot.storeVirtual(coerced, upd.new_tid);
                    try appendReturning(env, plan, returning, &slot);
                }
                return true;
            },
            .being_modified => {
                try env.waitXid(tmfd.xmax);
                const latest = try epqRefetch(env, plan, cur.tid) orelse return false;
                cur = latest;
                continue;
            },
            .updated => {
                const latest = try epqRefetch(env, plan, tmfd.ctid) orelse return false;
                cur = latest;
                continue;
            },
            .deleted, .invisible => return false,
            .self_modified => {
                if (tmfd.cmax >= env.txn.cid) return false;
                const latest = try epqRefetch(env, plan, tmfd.ctid) orelse return false;
                cur = latest;
                continue;
            },
            .would_block => return raise(elog.Sqlstate.lock_not_available, "could not obtain lock on row", .{}),
        }
    }
}

/// EPQ recheck: fetch newest version starting at `tid`, verify it
/// still satisfies epq_qual; null = row no longer qualifies/gone.
fn epqRefetch(env: *Env, plan: *const Plan, tid: ItemPointer) Error!?Row {
    const n = plan.node.modify_table;
    const latest = (try fetchLatestVersion(env, n.rel, tid)) orelse return null;
    var slot = Slot{};
    slot.storeVirtual(latest.values, latest.tid);
    if (!try evalQual(env, n.epq_qual, .{ .scan = &slot })) return null;
    return latest;
}

// ---------------------------------------------------------------------
// SubLink + top-level execution
// ---------------------------------------------------------------------

fn evalSubLink(env: *Env, s: SubLink, ec: EContext) Error!Datum {
    if (env.subplan_depth >= 32)
        return raise(elog.Sqlstate.program_limit_exceeded, "subquery nesting too deep", .{});
    env.subplan_depth += 1;
    defer env.subplan_depth -= 1;
    const outer = ec.scan orelse ec.outer;
    const saved_corr = env.corr_slot;
    env.corr_slot = outer;
    defer env.corr_slot = saved_corr;
    var node = try ExecNode.init(env, s.subplan);
    defer node.end();

    switch (s.kind) {
        .exists => {
            const r = try node.next(outer);
            return Datum.fromBool(r != null);
        },
        .scalar => {
            const first = (try node.next(outer)) orelse return Datum.null_datum;
            const value = first.values[0].dupe(env.alloc) catch return oom();
            if ((try node.next(outer)) != null)
                return raise(elog.makeSqlstate("21000"), "more than one row returned by a subquery used as an expression", .{});
            return value;
        },
        .any, .all => {
            const test_val = try evalExpr(env, s.testexpr.?, ec);
            if (test_val.isNull()) return Datum.null_datum;
            var saw_null = false;
            var saw_any = false;
            while (try node.next(outer)) |r| {
                saw_any = true;
                const v = r.values[0];
                if (v.isNull()) {
                    saw_null = true;
                    continue;
                }
                const ord = compareDatums(s.testexpr.?.result_type, test_val, v);
                const m = switch (s.op) {
                    .eq => ord == .eq,
                    .ne => ord != .eq,
                    .lt => ord == .lt,
                    .le => ord != .gt,
                    .gt => ord == .gt,
                    .ge => ord != .lt,
                    else => return raise(elog.Sqlstate.feature_not_supported, "unsupported ANY/ALL operator", .{}),
                };
                if (s.kind == .any and m) return Datum.fromBool(true);
                if (s.kind == .all and !m) return Datum.fromBool(false);
            }
            if (saw_null) return Datum.null_datum;
            if (!saw_any) return Datum.fromBool(s.kind == .all);
            return Datum.fromBool(s.kind == .all);
        },
    }
}

/// Execute a plan to completion, streaming rows to the receiver.
/// Returns rows sent. For ModifyTable roots, env.rows_affected holds
/// the command-tag count and RETURNING rows are streamed.
pub fn execute(env: *Env, plan: *const Plan, receiver: ?ResultReceiver) Error!u64 {
    var node = try ExecNode.init(env, plan);
    defer node.end();
    var sent: u64 = 0;
    while (try node.next(null)) |slot| {
        if (receiver) |rcv| try rcv.receive(slot);
        sent += 1;
    }
    return sent;
}

// ---------------------------------------------------------------------
// COPY execution helpers (commands/copyfrom.c / copyto.c subset)
// ---------------------------------------------------------------------

pub const CopyFormat = enum { text, csv };

pub const CopyOptions = struct {
    format: CopyFormat = .text,
    /// 0 = default for format (tab text, comma csv).
    delimiter: u8 = 0,
    /// NULL marker; null = default ("\N" text, unquoted empty csv).
    null_marker: ?[]const u8 = null,
    quote: u8 = '"',
    header: bool = false,

    pub fn delim(self: CopyOptions) u8 {
        if (self.delimiter != 0) return self.delimiter;
        return if (self.format == .csv) ',' else '\t';
    }
    pub fn nullMarker(self: CopyOptions) []const u8 {
        if (self.null_marker) |m| return m;
        return if (self.format == .csv) "" else "\\N";
    }
};

/// Line source for COPY IN (protocol CopyData reassembly lives in the
/// protocol layer; here lines arrive without trailing newline).
pub const CopyLineSource = struct {
    ctx: *anyopaque,
    next_fn: *const fn (ctx: *anyopaque) Error!?[]const u8,
};
/// Byte sink for COPY OUT.
pub const CopySink = struct {
    ctx: *anyopaque,
    write_fn: *const fn (ctx: *anyopaque, bytes: []const u8) Error!void,
};

/// COPY FROM: parse rows, insert with index maintenance. `columns`
/// are 1-based attnos in file order; unlisted columns get NULL
/// (defaults are the analyzer/coordinator's concern — pass all
/// columns or accept NULLs). FREEZE is accepted by the caller and is
/// a no-op here (tuples are inserted normally; visibility semantics
/// of FREEZE matter only within the loading transaction).
pub fn copyIn(env: *Env, rel: RelHandle, columns: []const u16, opts: CopyOptions, source: CopyLineSource) Error!u64 {
    var count: u64 = 0;
    var first = true;
    while (try source.next_fn(source.ctx)) |line| {
        if (opts.format == .text and std.mem.eql(u8, line, "\\.")) break;
        if (first and opts.header) {
            first = false;
            continue;
        }
        first = false;
        if (line.len == 0 and opts.format == .csv) continue;
        const fields = try parseCopyLine(env, line, opts);
        if (fields.len != columns.len)
            return raise(elog.makeSqlstate("22P04"), "missing data for column \"{s}\"", .{
                if (fields.len < columns.len)
                    rel.desc().attrs[columns[fields.len] - 1].attname
                else
                    "?",
            });
        const values = env.alloc.alloc(Datum, rel.desc().natts) catch return oom();
        @memset(values, Datum.null_datum);
        for (columns, fields) |attno, field| {
            const attr = rel.desc().attrs[attno - 1];
            values[attno - 1] = if (field) |text|
                try copyFieldInput(env, attr, text)
            else
                Datum.null_datum;
        }
        const coerced = try coerceRow(env, rel, values);
        const tid = heap.heapInsert(env.heap, rel.heap_rel, coerced, env.txn, .{}) catch |err|
            return mapStorageError(err);
        try insertIntoIndexes(env, rel, coerced, tid);
        vacuum.noteInsert(rel.heap_rel.locator.db_oid, rel.relation().rd_id);
        count += 1;
    }
    env.rows_affected = count;
    return count;
}

fn copyFieldInput(env: *Env, attr: relcache.AttrDesc, text: []const u8) Error!Datum {
    // bpchar input pads to the declared length, so the buffer must hold
    // max(input length, typmod length) — pgbench COPY sends an empty
    // filler for char(84), which pads to 84 bytes.
    const need = @max(text.len, if (attr.atttypmod > 4) @as(usize, @intCast(attr.atttypmod - 4)) else 0);
    const buf = env.alloc.alloc(u8, @max(need, 64)) catch return oom();
    return types.input(attr.atttypid, text, attr.atttypmod, buf) catch |err|
        return mapTypeInputError(err, attr.atttypid, text, attr.atttypmod);
}

/// Parse one COPY line into fields; null field = SQL NULL.
pub fn parseCopyLine(env: *Env, line: []const u8, opts: CopyOptions) Error![]?[]const u8 {
    return switch (opts.format) {
        .text => parseCopyTextLine(env, line, opts),
        .csv => parseCopyCsvLine(env, line, opts),
    };
}

fn parseCopyTextLine(env: *Env, line: []const u8, opts: CopyOptions) Error![]?[]const u8 {
    var fields = std.ArrayList(?[]const u8).empty;
    const delim = opts.delim();
    var start: usize = 0;
    while (true) {
        var end = start;
        while (end < line.len and line[end] != delim) end += 1;
        const raw = line[start..end];
        if (std.mem.eql(u8, raw, opts.nullMarker())) {
            fields.append(env.alloc, null) catch return oom();
        } else {
            fields.append(env.alloc, try unescapeCopyText(env, raw)) catch return oom();
        }
        if (end >= line.len) break;
        start = end + 1;
        if (start > line.len) break;
        if (start == line.len) {
            // Trailing delimiter: one more empty field.
            fields.append(env.alloc, try unescapeCopyText(env, "")) catch return oom();
            break;
        }
    }
    return fields.toOwnedSlice(env.alloc) catch return oom();
}

fn unescapeCopyText(env: *Env, raw: []const u8) Error![]const u8 {
    if (std.mem.indexOfScalar(u8, raw, '\\') == null) return raw;
    var out = std.ArrayList(u8).empty;
    var i: usize = 0;
    while (i < raw.len) {
        if (raw[i] != '\\' or i + 1 >= raw.len) {
            out.append(env.alloc, raw[i]) catch return oom();
            i += 1;
            continue;
        }
        const c = raw[i + 1];
        switch (c) {
            'b' => {
                out.append(env.alloc, 0x08) catch return oom();
                i += 2;
            },
            'f' => {
                out.append(env.alloc, 0x0C) catch return oom();
                i += 2;
            },
            'n' => {
                out.append(env.alloc, '\n') catch return oom();
                i += 2;
            },
            'r' => {
                out.append(env.alloc, '\r') catch return oom();
                i += 2;
            },
            't' => {
                out.append(env.alloc, '\t') catch return oom();
                i += 2;
            },
            'v' => {
                out.append(env.alloc, 0x0B) catch return oom();
                i += 2;
            },
            'x' => {
                var v: u8 = 0;
                var n: usize = 0;
                while (n < 2 and i + 2 + n < raw.len) : (n += 1) {
                    const d = std.fmt.charToDigit(raw[i + 2 + n], 16) catch break;
                    v = v * 16 + @as(u8, @intCast(d));
                }
                if (n == 0) {
                    out.append(env.alloc, 'x') catch return oom();
                    i += 2;
                } else {
                    out.append(env.alloc, v) catch return oom();
                    i += 2 + n;
                }
            },
            '0'...'7' => {
                var v: u16 = 0;
                var n: usize = 0;
                while (n < 3 and i + 1 + n < raw.len and raw[i + 1 + n] >= '0' and raw[i + 1 + n] <= '7') : (n += 1)
                    v = v * 8 + (raw[i + 1 + n] - '0');
                out.append(env.alloc, @truncate(v)) catch return oom();
                i += 1 + n;
            },
            else => {
                out.append(env.alloc, c) catch return oom();
                i += 2;
            },
        }
    }
    return out.toOwnedSlice(env.alloc) catch return oom();
}

fn parseCopyCsvLine(env: *Env, line: []const u8, opts: CopyOptions) Error![]?[]const u8 {
    var fields = std.ArrayList(?[]const u8).empty;
    const delim = opts.delim();
    var i: usize = 0;
    while (true) {
        if (i < line.len and line[i] == opts.quote) {
            // Quoted field.
            i += 1;
            var out = std.ArrayList(u8).empty;
            var closed = false;
            while (i < line.len) {
                if (line[i] == opts.quote) {
                    if (i + 1 < line.len and line[i + 1] == opts.quote) {
                        out.append(env.alloc, opts.quote) catch return oom();
                        i += 2;
                    } else {
                        i += 1;
                        closed = true;
                        break;
                    }
                } else {
                    out.append(env.alloc, line[i]) catch return oom();
                    i += 1;
                }
            }
            if (!closed)
                return raise(elog.makeSqlstate("22P04"), "unterminated CSV quoted field", .{});
            const value = out.toOwnedSlice(env.alloc) catch return oom();
            // Quoted value equal to a non-empty null marker is NULL
            // only when marker explicitly set (PG: FORCE_NULL aside,
            // quoted empty is empty string, not NULL).
            if (opts.null_marker != null and std.mem.eql(u8, value, opts.nullMarker())) {
                fields.append(env.alloc, null) catch return oom();
            } else {
                fields.append(env.alloc, value) catch return oom();
            }
        } else {
            const start = i;
            while (i < line.len and line[i] != delim) i += 1;
            const raw = line[start..i];
            if (std.mem.eql(u8, raw, opts.nullMarker())) {
                fields.append(env.alloc, null) catch return oom();
            } else {
                fields.append(env.alloc, raw) catch return oom();
            }
        }
        if (i >= line.len) break;
        if (line[i] != delim)
            return raise(elog.makeSqlstate("22P04"), "extra data after last expected column", .{});
        i += 1;
        if (i == line.len) {
            // Trailing delimiter: empty last field (NULL in csv).
            const empty: ?[]const u8 = if (opts.nullMarker().len == 0) null else "";
            fields.append(env.alloc, empty) catch return oom();
            break;
        }
    }
    return fields.toOwnedSlice(env.alloc) catch return oom();
}

/// COPY TO: run plan, format each row. Column types from targetlist
/// (or `column_types` when targetlist empty).
pub fn copyOut(env: *Env, plan: *const Plan, column_types: []const Oid, opts: CopyOptions, sink: CopySink) Error!u64 {
    var count: u64 = 0;
    if (opts.header and plan.targetlist.len > 0) {
        var line = std.ArrayList(u8).empty;
        for (plan.targetlist, 0..) |te, i| {
            if (i > 0) line.append(env.alloc, opts.delim()) catch return oom();
            line.appendSlice(env.alloc, te.resname) catch return oom();
        }
        line.append(env.alloc, '\n') catch return oom();
        try sink.write_fn(sink.ctx, line.items);
    }
    const Ctx = struct {
        env: *Env,
        plan: *const Plan,
        column_types: []const Oid,
        opts: CopyOptions,
        sink: CopySink,
        count: *u64,
        fn receive(ctx: *anyopaque, slot: *const Slot) Error!void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            const line = try formatCopyRow(self.env, self.plan, self.column_types, slot, self.opts);
            try self.sink.write_fn(self.sink.ctx, line);
            self.count.* += 1;
        }
    };
    var ctx = Ctx{ .env = env, .plan = plan, .column_types = column_types, .opts = opts, .sink = sink, .count = &count };
    _ = try execute(env, plan, .{ .ctx = &ctx, .receive_fn = Ctx.receive });
    env.rows_affected = count;
    return count;
}

pub fn formatCopyRow(env: *Env, plan: *const Plan, column_types: []const Oid, slot: *const Slot, opts: CopyOptions) Error![]u8 {
    var line = std.ArrayList(u8).empty;
    for (slot.values, 0..) |v, i| {
        if (i > 0) line.append(env.alloc, opts.delim()) catch return oom();
        if (v.isNull()) {
            line.appendSlice(env.alloc, opts.nullMarker()) catch return oom();
            continue;
        }
        const type_oid = if (plan.targetlist.len > 0)
            plan.targetlist[i].expr.result_type
        else
            column_types[i];
        const text = try datumToText(env, v, type_oid);
        switch (opts.format) {
            .text => try appendEscapedCopyText(env, &line, text, opts),
            .csv => try appendCsvField(env, &line, text, opts),
        }
    }
    line.append(env.alloc, '\n') catch return oom();
    return line.toOwnedSlice(env.alloc) catch return oom();
}

fn appendEscapedCopyText(env: *Env, line: *std.ArrayList(u8), text: []const u8, opts: CopyOptions) Error!void {
    for (text) |c| {
        const esc: ?[]const u8 = switch (c) {
            0x08 => "\\b",
            0x0C => "\\f",
            '\n' => "\\n",
            '\r' => "\\r",
            '\t' => "\\t",
            0x0B => "\\v",
            '\\' => "\\\\",
            else => null,
        };
        if (esc) |e| {
            line.appendSlice(env.alloc, e) catch return oom();
        } else if (c == opts.delim()) {
            line.append(env.alloc, '\\') catch return oom();
            line.append(env.alloc, c) catch return oom();
        } else {
            line.append(env.alloc, c) catch return oom();
        }
    }
}

fn appendCsvField(env: *Env, line: *std.ArrayList(u8), text: []const u8, opts: CopyOptions) Error!void {
    const needs_quote = text.len == 0 or
        std.mem.indexOfScalar(u8, text, opts.delim()) != null or
        std.mem.indexOfScalar(u8, text, opts.quote) != null or
        std.mem.indexOfScalar(u8, text, '\n') != null or
        std.mem.indexOfScalar(u8, text, '\r') != null or
        std.mem.eql(u8, text, opts.nullMarker());
    if (!needs_quote) {
        line.appendSlice(env.alloc, text) catch return oom();
        return;
    }
    line.append(env.alloc, opts.quote) catch return oom();
    for (text) |c| {
        if (c == opts.quote) line.append(env.alloc, opts.quote) catch return oom();
        line.append(env.alloc, c) catch return oom();
    }
    line.append(env.alloc, opts.quote) catch return oom();
}

// ---------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------

const testing = std.testing;
const xlog = @import("../access/transam/xlog.zig");
const clog_mod = @import("../access/transam/clog.zig");
const catalog = @import("../catalog/catalog.zig");

const TestEnv = struct {
    arena: std.heap.ArenaAllocator,
    smgr_inst: smgr.StorageManager,
    pool: bufmgr.BufferPool,
    wal: *xlog.WalWriter,
    clog: clog_mod.Clog,
    heap_inst: heap.Heap,
    accounts: RelHandle,
    branches: RelHandle,
    dir: []u8,
    wal_dir: []u8,
    snapshot: Snapshot = .{ .xmin = 1000, .xmax = 1000, .xip = &.{} },
    xip_buf: [4]heap.TransactionId = undefined,

    fn makeRel(
        self: *TestEnv,
        oid: Oid,
        name: []const u8,
        attrs: []const relcache.AttrDesc,
        index_oid: Oid,
        index_name: []const u8,
    ) !RelHandle {
        const a = self.arena.allocator();
        const relation = try a.create(relcache.Relation);
        relation.* = .{
            .rd_id = oid,
            .rd_rel = .{
                .oid = oid,
                .relname = name,
                .relnamespace = catalog.PG_PUBLIC_NAMESPACE,
                .relfilenode = oid,
                .relnatts = @intCast(attrs.len),
                .relhasindex = true,
            },
            .rd_att = .{ .natts = attrs.len, .attrs = attrs },
        };
        const locator = smgr.RelFileLocator{ .db_oid = 5, .rel_oid = oid };
        const index_locator = smgr.RelFileLocator{ .db_oid = 5, .rel_oid = index_oid };
        try self.smgr_inst.create(index_locator, .main, false);
        const keys = try a.alloc(nbtree.KeyColumn, 1);
        keys[0] = .{ .type_oid = types.INT4OID };
        const idx_desc = nbtree.IndexDesc{ .loc = index_locator, .keys = keys, .unique = true };
        try nbtree.createEmptyIndex(.{
            .pool = &self.pool,
            .wal = self.wal,
            .alloc = a,
        }, idx_desc);
        const indexes = try a.alloc(IndexHandle, 1);
        const key_atts = try a.alloc(u16, 1);
        key_atts[0] = 1;
        indexes[0] = .{ .desc = idx_desc, .key_atts = key_atts, .name = index_name };
        const indexed = try a.alloc(u16, 1);
        indexed[0] = 1;
        return .{
            .heap_rel = .{ .rel = relation, .locator = locator, .indexed_atts = indexed },
            .indexes = indexes,
        };
    }

    fn init(tmp: *testing.TmpDir) !*TestEnv {
        const alloc = testing.allocator;
        const self = try alloc.create(TestEnv);
        errdefer alloc.destroy(self);
        self.arena = std.heap.ArenaAllocator.init(alloc);
        const a = self.arena.allocator();
        self.dir = try std.fs.path.join(alloc, &.{ ".zig-cache/tmp", &tmp.sub_path });
        self.wal_dir = try std.fs.path.join(alloc, &.{ self.dir, "pg_wal" });
        const clog_dir = try std.fs.path.join(a, &.{ self.dir, "pg_xact" });
        const base_dir = try std.fs.path.join(a, &.{ self.dir, "base", "5" });
        try xlog.makePath(base_dir);
        self.smgr_inst = try smgr.StorageManager.init(alloc, self.dir, .{ .fsync_enabled = false });
        self.pool = try bufmgr.BufferPool.init(alloc, &self.smgr_inst, 128);
        self.wal = try xlog.WalWriter.init(alloc, .{
            .wal_dir = self.wal_dir,
            .seg_size = 1024 * 1024,
            .system_identifier = 12345,
        });
        self.clog = try clog_mod.Clog.init(alloc, clog_dir, .{});
        try self.clog.extend(2000);
        self.heap_inst = .{
            .alloc = alloc,
            .pool = &self.pool,
            .wal = self.wal,
            .clog = &self.clog,
        };
        const acct_attrs = try a.alloc(relcache.AttrDesc, 4);
        acct_attrs[0] = .{ .attname = "id", .atttypid = types.INT4OID, .attlen = 4, .attnum = 1, .attbyval = true, .attalign = 'i', .attnotnull = true };
        acct_attrs[1] = .{ .attname = "name", .atttypid = types.TEXTOID, .attlen = -1, .attnum = 2, .attbyval = false, .attalign = 'i' };
        acct_attrs[2] = .{ .attname = "balance", .atttypid = types.INT8OID, .attlen = 8, .attnum = 3, .attbyval = true, .attalign = 'd' };
        acct_attrs[3] = .{ .attname = "branch_id", .atttypid = types.INT4OID, .attlen = 4, .attnum = 4, .attbyval = true, .attalign = 'i' };
        self.accounts = try self.makeRel(16384, "accounts", acct_attrs, 16385, "accounts_pkey");
        const br_attrs = try a.alloc(relcache.AttrDesc, 2);
        br_attrs[0] = .{ .attname = "id", .atttypid = types.INT4OID, .attlen = 4, .attnum = 1, .attbyval = true, .attalign = 'i', .attnotnull = true };
        br_attrs[1] = .{ .attname = "bname", .atttypid = types.TEXTOID, .attlen = -1, .attnum = 2, .attbyval = false, .attalign = 'i' };
        self.branches = try self.makeRel(16386, "branches", br_attrs, 16387, "branches_pkey");
        self.snapshot = .{ .xmin = 1000, .xmax = 1000, .xip = &.{} };
        return self;
    }

    fn deinit(self: *TestEnv) void {
        self.wal.deinit();
        self.clog.deinit();
        self.pool.deinit();
        self.smgr_inst.deinit();
        self.arena.deinit();
        testing.allocator.free(self.wal_dir);
        testing.allocator.free(self.dir);
        testing.allocator.destroy(self);
    }

    fn commit(self: *TestEnv, xid: heap.TransactionId) !void {
        try self.clog.setTreeStatus(xid, &.{}, .committed, 0);
    }

    fn env(self: *TestEnv, xid: heap.TransactionId, cid: u32) Env {
        return .{
            .alloc = self.arena.allocator(),
            .heap = &self.heap_inst,
            .snapshot = &self.snapshot,
            .txn = .{ .xid = xid, .cid = cid },
            .xact_timestamp = 0,
        };
    }

    fn setSnapshot(self: *TestEnv, xmin: heap.TransactionId, xmax: heap.TransactionId, xip: []const heap.TransactionId, curcid: u32) void {
        @memcpy(self.xip_buf[0..xip.len], xip);
        self.snapshot = .{ .xmin = xmin, .xmax = xmax, .xip = self.xip_buf[0..xip.len], .curcid = curcid };
    }
};

// Expr/plan builders for tests (arena-allocated).
const B = struct {
    a: std.mem.Allocator,
    fn e(self: B, result_type: Oid, node: ExprNode) *Expr {
        const p = self.a.create(Expr) catch unreachable;
        p.* = .{ .result_type = result_type, .node = node };
        return p;
    }
    fn var_(self: B, scope: VarScope, attno: u16, t: Oid) *Expr {
        return self.e(t, .{ .var_ = .{ .scope = scope, .attno = attno } });
    }
    fn int(self: B, v: i64) *Expr {
        return self.e(types.INT4OID, .{ .const_ = Datum.fromInt(v) });
    }
    fn int8(self: B, v: i64) *Expr {
        return self.e(types.INT8OID, .{ .const_ = Datum.fromInt(v) });
    }
    fn text(self: B, v: []const u8) *Expr {
        return self.e(types.TEXTOID, .{ .const_ = Datum.fromBytes(v) });
    }
    fn nullOf(self: B, t: Oid) *Expr {
        return self.e(t, .{ .const_ = Datum.null_datum });
    }
    fn op(self: B, o: Op, result_type: Oid, args: []const *const Expr) *Expr {
        const dup = self.a.dupe(*const Expr, args) catch unreachable;
        return self.e(result_type, .{ .op = .{ .op = o, .args = dup } });
    }
    fn plan(self: B, node: PlanNode) *Plan {
        const p = self.a.create(Plan) catch unreachable;
        p.* = .{ .node = node };
        return p;
    }
    fn planQ(self: B, node: PlanNode, qual: ?*const Expr, targetlist: []const TargetEntry) *Plan {
        const p = self.a.create(Plan) catch unreachable;
        p.* = .{ .node = node, .qual = qual, .targetlist = self.a.dupe(TargetEntry, targetlist) catch unreachable };
        return p;
    }
    fn te(_: B, expr: *const Expr, name: []const u8) TargetEntry {
        return .{ .expr = expr, .resname = name };
    }
};

const Collector = struct {
    a: std.mem.Allocator,
    rows: std.ArrayList([]Datum) = .empty,
    fn receive(ctx: *anyopaque, slot: *const Slot) Error!void {
        const self: *Collector = @ptrCast(@alignCast(ctx));
        const copy = self.a.alloc(Datum, slot.values.len) catch return error.OutOfMemory;
        for (slot.values, copy) |v, *c| c.* = v.dupe(self.a) catch return error.OutOfMemory;
        self.rows.append(self.a, copy) catch return error.OutOfMemory;
    }
    fn receiver(self: *Collector) ResultReceiver {
        return .{ .ctx = self, .receive_fn = receive };
    }
};

fn insertAccounts(te: *TestEnv, xid: heap.TransactionId) !void {
    const b = B{ .a = te.arena.allocator() };
    const rows = [_][]const *const Expr{
        &.{ b.int(1), b.text("alice"), b.int8(100), b.int(10) },
        &.{ b.int(2), b.text("bob"), b.int8(200), b.int(10) },
        &.{ b.int(3), b.text("carol"), b.int8(300), b.int(20) },
        &.{ b.int(4), b.nullOf(types.TEXTOID), b.int8(-50), b.nullOf(types.INT4OID) },
    };
    const row_slices = try te.arena.allocator().dupe([]const *const Expr, &rows);
    const values = b.plan(.{ .values_scan = .{ .rows = row_slices } });
    const modify = b.plan(.{ .modify_table = .{ .operation = .insert, .rel = te.accounts, .child = values } });
    var env = te.env(xid, 0);
    _ = try execute(&env, modify, null);
    try testing.expectEqual(@as(u64, 4), env.rows_affected);
    const brows = [_][]const *const Expr{
        &.{ b.int(10), b.text("main") },
        &.{ b.int(20), b.text("west") },
    };
    const bslices = try te.arena.allocator().dupe([]const *const Expr, &brows);
    const bvalues = b.plan(.{ .values_scan = .{ .rows = bslices } });
    const bmodify = b.plan(.{ .modify_table = .{ .operation = .insert, .rel = te.branches, .child = bvalues } });
    var env2 = te.env(xid, 1);
    _ = try execute(&env2, bmodify, null);
    try te.commit(xid);
}

test "expression evaluation semantics" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const b = B{ .a = arena.allocator() };
    var dummy_heap: heap.Heap = undefined;
    var snap = Snapshot{ .xmin = 1, .xmax = 1, .xip = &.{} };
    var env = Env{ .alloc = arena.allocator(), .heap = &dummy_heap, .snapshot = &snap, .txn = .{} };
    const ec = EContext{};

    // NULL logic: true AND null = null; false AND null = false (short-circuit).
    const true_e = b.e(types.BOOLOID, .{ .const_ = Datum.fromBool(true) });
    const false_e = b.e(types.BOOLOID, .{ .const_ = Datum.fromBool(false) });
    const null_e = b.nullOf(types.BOOLOID);
    const and_args = try arena.allocator().dupe(*const Expr, &.{ true_e, null_e });
    try testing.expect((try evalExpr(&env, b.e(types.BOOLOID, .{ .bool_ = .{ .op = .and_, .args = and_args } }), ec)).isNull());
    const and_args2 = try arena.allocator().dupe(*const Expr, &.{ false_e, null_e });
    try testing.expect(!(try evalExpr(&env, b.e(types.BOOLOID, .{ .bool_ = .{ .op = .and_, .args = and_args2 } }), ec)).asBool());
    // Division by zero raises 22012; CASE short-circuits it.
    const div = b.op(.div, types.INT4OID, &.{ b.int(1), b.int(0) });
    try testing.expectError(error.PgError, evalExpr(&env, div, ec));
    try testing.expectEqualStrings("22012", elog.currentError().sqlstate.asSlice());
    elog.flushErrorState();
    const whens = try arena.allocator().dupe(WhenClause, &.{.{ .cond = false_e, .result = div }});
    const case_e = b.e(types.INT4OID, .{ .case_ = .{ .arg = null, .whens = whens, .else_ = b.int(7) } });
    try testing.expectEqual(@as(i64, 7), (try evalExpr(&env, case_e, ec)).asInt());
    // LIKE / ILIKE / concat / coalesce / cast.
    try testing.expect((try evalExpr(&env, b.op(.like, types.BOOLOID, &.{ b.text("alice"), b.text("a%_e") }), ec)).asBool());
    try testing.expect((try evalExpr(&env, b.op(.ilike, types.BOOLOID, &.{ b.text("ALICE"), b.text("a%") }), ec)).asBool());
    try testing.expect(!(try evalExpr(&env, b.op(.like, types.BOOLOID, &.{ b.text("alice"), b.text("b%") }), ec)).asBool());
    const concat = try evalExpr(&env, b.op(.concat, types.TEXTOID, &.{ b.text("a"), b.int(42) }), ec);
    try testing.expectEqualStrings("a42", concat.asBytes());
    const coal_args = try arena.allocator().dupe(*const Expr, &.{ b.nullOf(types.INT4OID), b.int(3) });
    try testing.expectEqual(@as(i64, 3), (try evalExpr(&env, b.e(types.INT4OID, .{ .coalesce = coal_args }), ec)).asInt());
    const cast_e = b.e(types.INT4OID, .{ .cast = .{ .arg = b.text("123") } });
    try testing.expectEqual(@as(i64, 123), (try evalExpr(&env, cast_e, ec)).asInt());
    // int overflow.
    const big = b.op(.add, types.INT4OID, &.{ b.int(2147483647), b.int(1) });
    try testing.expectError(error.PgError, evalExpr(&env, big, ec));
    elog.flushErrorState();
    // timestamp comparison.
    const ts1 = b.e(types.TIMESTAMPOID, .{ .const_ = Datum.fromTimestamp(100) });
    const ts2 = b.e(types.TIMESTAMPOID, .{ .const_ = Datum.fromTimestamp(200) });
    try testing.expect((try evalExpr(&env, b.op(.lt, types.BOOLOID, &.{ ts1, ts2 }), ec)).asBool());
}

test "insert, seq scan with qual, index scan, unique violation" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp);
    defer te.deinit();
    try insertAccounts(te, 100);
    const b = B{ .a = te.arena.allocator() };

    // SELECT id, balance FROM accounts WHERE balance > 150
    const qual = b.op(.gt, types.BOOLOID, &.{ b.var_(.scan, 3, types.INT8OID), b.int8(150) });
    const scan = b.planQ(.{ .seq_scan = .{ .rel = te.accounts } }, qual, &.{
        b.te(b.var_(.scan, 1, types.INT4OID), "id"),
        b.te(b.var_(.scan, 3, types.INT8OID), "balance"),
    });
    var env = te.env(200, 0);
    var coll = Collector{ .a = te.arena.allocator() };
    const sent = try execute(&env, scan, coll.receiver());
    try testing.expectEqual(@as(u64, 2), sent);
    try testing.expectEqual(@as(i64, 2), coll.rows.items[0][0].asInt());
    try testing.expectEqual(@as(i64, 3), coll.rows.items[1][0].asInt());

    // Index scan id = 3.
    const keys = try te.arena.allocator().dupe(IndexQual, &.{.{ .attno = 1, .strategy = .equal, .expr = b.int(3) }});
    const iscan = b.plan(.{ .index_scan = .{ .rel = te.accounts, .index = te.accounts.indexes[0], .scan_keys = keys } });
    var coll2 = Collector{ .a = te.arena.allocator() };
    _ = try execute(&env, iscan, coll2.receiver());
    try testing.expectEqual(@as(usize, 1), coll2.rows.items.len);
    try testing.expectEqualStrings("carol", coll2.rows.items[0][1].asBytes());

    // Duplicate PK insert -> 23505.
    const rows = [_][]const *const Expr{&.{ b.int(3), b.text("dupe"), b.int8(1), b.int(10) }};
    const slices = try te.arena.allocator().dupe([]const *const Expr, &rows);
    const modify = b.plan(.{ .modify_table = .{
        .operation = .insert,
        .rel = te.accounts,
        .child = b.plan(.{ .values_scan = .{ .rows = slices } }),
    } });
    var env3 = te.env(201, 0);
    try testing.expectError(error.PgError, execute(&env3, modify, null));
    try testing.expectEqualStrings("23505", elog.currentError().sqlstate.asSlice());
    elog.flushErrorState();
}

test "joins: nestloop, hash, merge, left" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp);
    defer te.deinit();
    try insertAccounts(te, 100);
    const b = B{ .a = te.arena.allocator() };
    var env = te.env(200, 0);

    const join_qual = b.op(.eq, types.BOOLOID, &.{ b.var_(.outer, 4, types.INT4OID), b.var_(.inner, 1, types.INT4OID) });
    const target = [_]TargetEntry{
        b.te(b.var_(.outer, 2, types.TEXTOID), "name"),
        b.te(b.var_(.inner, 2, types.TEXTOID), "bname"),
    };
    // NestLoop
    {
        const left = b.plan(.{ .seq_scan = .{ .rel = te.accounts } });
        const right = b.plan(.{ .seq_scan = .{ .rel = te.branches } });
        const join = b.planQ(.{ .nest_loop = .{ .left = left, .right = right } }, join_qual, &target);
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, join, coll.receiver());
        try testing.expectEqual(@as(usize, 3), coll.rows.items.len);
        try testing.expectEqualStrings("main", coll.rows.items[0][1].asBytes());
    }
    // HashJoin
    {
        const keys = try te.arena.allocator().dupe(JoinKey, &.{.{
            .outer_expr = b.var_(.outer, 4, types.INT4OID),
            .inner_expr = b.var_(.inner, 1, types.INT4OID),
        }});
        const left = b.plan(.{ .seq_scan = .{ .rel = te.accounts } });
        const right = b.plan(.{ .seq_scan = .{ .rel = te.branches } });
        const join = b.planQ(.{ .hash_join = .{ .left = left, .right = right, .keys = keys } }, null, &target);
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, join, coll.receiver());
        try testing.expectEqual(@as(usize, 3), coll.rows.items.len);
    }
    // MergeJoin (inputs sorted on join keys)
    {
        const keys = try te.arena.allocator().dupe(JoinKey, &.{.{
            .outer_expr = b.var_(.outer, 4, types.INT4OID),
            .inner_expr = b.var_(.inner, 1, types.INT4OID),
        }});
        const sort_keys_l = try te.arena.allocator().dupe(SortKey, &.{.{ .expr = b.var_(.scan, 4, types.INT4OID) }});
        const sort_keys_r = try te.arena.allocator().dupe(SortKey, &.{.{ .expr = b.var_(.scan, 1, types.INT4OID) }});
        const left = b.plan(.{ .sort = .{ .child = b.plan(.{ .seq_scan = .{ .rel = te.accounts } }), .keys = sort_keys_l } });
        const right = b.plan(.{ .sort = .{ .child = b.plan(.{ .seq_scan = .{ .rel = te.branches } }), .keys = sort_keys_r } });
        const join = b.planQ(.{ .merge_join = .{ .left = left, .right = right, .keys = keys } }, null, &target);
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, join, coll.receiver());
        try testing.expectEqual(@as(usize, 3), coll.rows.items.len);
    }
    // Left join: account 4 has NULL branch -> null-extended row.
    {
        const keys = try te.arena.allocator().dupe(JoinKey, &.{.{
            .outer_expr = b.var_(.outer, 4, types.INT4OID),
            .inner_expr = b.var_(.inner, 1, types.INT4OID),
        }});
        const left = b.plan(.{ .seq_scan = .{ .rel = te.accounts } });
        const right = b.plan(.{ .seq_scan = .{ .rel = te.branches } });
        const join = b.planQ(.{ .hash_join = .{ .left = left, .right = right, .join_type = .left, .keys = keys } }, null, &target);
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, join, coll.receiver());
        try testing.expectEqual(@as(usize, 4), coll.rows.items.len);
        try testing.expect(coll.rows.items[3][1].isNull());
    }
}

test "aggregate, sort, limit, unique, sublink" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp);
    defer te.deinit();
    try insertAccounts(te, 100);
    const b = B{ .a = te.arena.allocator() };
    var env = te.env(200, 0);

    // SELECT branch_id, count(*), sum(balance), avg(balance) GROUP BY branch_id
    {
        const group_exprs = try te.arena.allocator().dupe(*const Expr, &.{b.var_(.scan, 4, types.INT4OID)});
        const aggs = try te.arena.allocator().dupe(AggSpec, &.{
            .{ .kind = .count_star },
            .{ .kind = .sum, .arg = b.var_(.scan, 3, types.INT8OID) },
            .{ .kind = .avg, .arg = b.var_(.scan, 3, types.INT8OID) },
            .{ .kind = .max, .arg = b.var_(.scan, 3, types.INT8OID) },
        });
        const agg = b.planQ(.{ .hash_agg = .{
            .child = b.plan(.{ .seq_scan = .{ .rel = te.accounts } }),
            .group_exprs = group_exprs,
            .aggs = aggs,
        } }, null, &.{
            b.te(b.var_(.scan, 1, types.INT4OID), "branch_id"),
            b.te(b.e(types.INT8OID, .{ .aggref = .{ .aggno = 0 } }), "count"),
            b.te(b.e(types.INT8OID, .{ .aggref = .{ .aggno = 1 } }), "sum"),
            b.te(b.e(types.FLOAT8OID, .{ .aggref = .{ .aggno = 2 } }), "avg"),
            b.te(b.e(types.INT8OID, .{ .aggref = .{ .aggno = 3 } }), "max"),
        });
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, agg, coll.receiver());
        try testing.expectEqual(@as(usize, 3), coll.rows.items.len); // 10, 20, NULL
        var found10 = false;
        for (coll.rows.items) |row| {
            if (!row[0].isNull() and row[0].asInt() == 10) {
                found10 = true;
                try testing.expectEqual(@as(i64, 2), row[1].asInt());
                try testing.expectEqual(@as(i64, 300), row[2].asInt());
                try testing.expectEqual(@as(f64, 150.0), row[3].asFloat());
                try testing.expectEqual(@as(i64, 200), row[4].asInt());
            }
        }
        try testing.expect(found10);
    }
    // Sort desc + limit 2: balances 300, 200.
    {
        const sort_keys = try te.arena.allocator().dupe(SortKey, &.{.{ .expr = b.var_(.scan, 3, types.INT8OID), .desc = true }});
        const sort = b.plan(.{ .sort = .{ .child = b.plan(.{ .seq_scan = .{ .rel = te.accounts } }), .keys = sort_keys } });
        const limit = b.planQ(.{ .limit = .{ .child = sort, .count = b.int8(2) } }, null, &.{
            b.te(b.var_(.scan, 3, types.INT8OID), "balance"),
        });
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, limit, coll.receiver());
        try testing.expectEqual(@as(usize, 2), coll.rows.items.len);
        try testing.expectEqual(@as(i64, 300), coll.rows.items[0][0].asInt());
        try testing.expectEqual(@as(i64, 200), coll.rows.items[1][0].asInt());
    }
    // Unique branch_id over sorted input.
    {
        const sort_keys = try te.arena.allocator().dupe(SortKey, &.{.{ .expr = b.var_(.scan, 4, types.INT4OID) }});
        const sort = b.plan(.{ .sort = .{ .child = b.plan(.{ .seq_scan = .{ .rel = te.accounts } }), .keys = sort_keys } });
        const key_exprs = try te.arena.allocator().dupe(*const Expr, &.{b.var_(.scan, 4, types.INT4OID)});
        const uniq = b.planQ(.{ .unique = .{ .child = sort, .key_exprs = key_exprs } }, null, &.{
            b.te(b.var_(.scan, 4, types.INT4OID), "branch_id"),
        });
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, uniq, coll.receiver());
        try testing.expectEqual(@as(usize, 3), coll.rows.items.len);
    }
    // EXISTS sublink + scalar sublink via Result.
    {
        const sub = b.planQ(.{ .seq_scan = .{ .rel = te.branches } }, b.op(.eq, types.BOOLOID, &.{ b.var_(.scan, 1, types.INT4OID), b.int(20) }), &.{b.te(b.int(1), "?column?")});
        const exists_e = b.e(types.BOOLOID, .{ .sublink = .{ .kind = .exists, .subplan = sub } });
        const result = b.planQ(.{ .result = .{} }, null, &.{b.te(exists_e, "exists")});
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, result, coll.receiver());
        try testing.expect(coll.rows.items[0][0].asBool());
    }
}

test "update/delete with returning, EPQ concurrent update, lock wait" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp);
    defer te.deinit();
    try insertAccounts(te, 100);
    const b = B{ .a = te.arena.allocator() };

    // UPDATE accounts SET balance = balance + 10 WHERE id = 1 RETURNING balance
    {
        const qual = b.op(.eq, types.BOOLOID, &.{ b.var_(.scan, 1, types.INT4OID), b.int(1) });
        const scan = b.planQ(.{ .seq_scan = .{ .rel = te.accounts } }, qual, &.{});
        const update_exprs = try te.arena.allocator().dupe(?*const Expr, &.{
            null,                                                                         null,
            b.op(.add, types.INT8OID, &.{ b.var_(.scan, 3, types.INT8OID), b.int8(10) }), null,
        });
        const modify = b.planQ(.{ .modify_table = .{
            .operation = .update,
            .rel = te.accounts,
            .child = scan,
            .update_exprs = update_exprs,
            .epq_qual = qual,
        } }, null, &.{b.te(b.var_(.scan, 3, types.INT8OID), "balance")});
        var env = te.env(200, 0);
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, modify, coll.receiver());
        try testing.expectEqual(@as(u64, 1), env.rows_affected);
        try testing.expectEqual(@as(i64, 110), coll.rows.items[0][0].asInt());
        try te.commit(200);
    }

    // EPQ: concurrent txn 300 updates id=2 balance 200 -> 1000, commits.
    // Our snapshot predates 300 (xmax=300), so scan sees 200; UPDATE
    // balance+10 must re-apply on newest version => 1010.
    {
        var tmfd: heap.TM_FailureData = .{};
        // Find tid of id=2 via index scan fetch.
        const keys = try te.arena.allocator().dupe(IndexQual, &.{.{ .attno = 1, .strategy = .equal, .expr = b.int(2) }});
        const iscan = b.plan(.{ .index_scan = .{ .rel = te.accounts, .index = te.accounts.indexes[0], .scan_keys = keys } });
        te.setSnapshot(1000, 1000, &.{}, 0);
        var env0 = te.env(299, 0);
        var coll0 = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env0, iscan, coll0.receiver());
        const old_values = coll0.rows.items[0];
        // Direct heap update by txn 300 (need tid: scan heap).
        var scan = try heap.heapBeginScan(&te.heap_inst, te.accounts.heap_rel, &te.snapshot, .{ .xid = 299 }, .mvcc);
        var tid2: ItemPointer = .{};
        while (try scan.getNext()) |tid| {
            if (scan.values[0].asInt() == 2) tid2 = tid;
        }
        scan.deinit();
        var new_values = try te.arena.allocator().dupe(Datum, old_values);
        new_values[2] = Datum.fromInt(1000);
        const upd = try heap.heapUpdate(&te.heap_inst, te.accounts.heap_rel, tid2, new_values, .{ .xid = 300, .cid = 0 }, &tmfd);
        try testing.expectEqual(heap.TM_Result.ok, upd.result);
        try te.commit(300);

        // Our statement snapshot: xmax=300 (300 not visible).
        te.setSnapshot(300, 300, &.{}, 0);
        const qual = b.op(.eq, types.BOOLOID, &.{ b.var_(.scan, 1, types.INT4OID), b.int(2) });
        const scan_plan = b.planQ(.{ .seq_scan = .{ .rel = te.accounts } }, qual, &.{});
        const update_exprs = try te.arena.allocator().dupe(?*const Expr, &.{
            null,                                                                         null,
            b.op(.add, types.INT8OID, &.{ b.var_(.scan, 3, types.INT8OID), b.int8(10) }), null,
        });
        const modify = b.planQ(.{ .modify_table = .{
            .operation = .update,
            .rel = te.accounts,
            .child = scan_plan,
            .update_exprs = update_exprs,
            .epq_qual = qual,
        } }, null, &.{b.te(b.var_(.scan, 3, types.INT8OID), "balance")});
        var env = te.env(301, 0);
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, modify, coll.receiver());
        try testing.expectEqual(@as(u64, 1), env.rows_affected);
        try testing.expectEqual(@as(i64, 1010), coll.rows.items[0][0].asInt());
        try te.commit(301);
        te.setSnapshot(1000, 1000, &.{}, 0);
    }

    // Lock wait: txn 400 locks id=3 (uncommitted); our UPDATE waits via
    // callback, which commits 400; update then proceeds.
    {
        var scan = try heap.heapBeginScan(&te.heap_inst, te.accounts.heap_rel, &te.snapshot, .{ .xid = 399 }, .mvcc);
        var tid3: ItemPointer = .{};
        while (try scan.getNext()) |tid| {
            if (scan.values[0].asInt() == 3) tid3 = tid;
        }
        scan.deinit();
        var tmfd: heap.TM_FailureData = .{};
        const lock_res = try heap.heapLockTuple(&te.heap_inst, te.accounts.heap_rel, tid3, .{ .xid = 400, .cid = 0 }, .exclusive, &tmfd);
        try testing.expectEqual(heap.TM_Result.ok, lock_res);

        const WaitCtx = struct {
            te: *TestEnv,
            waited: bool = false,
            fn wait(ctx: *anyopaque, xid: heap.TransactionId) Error!void {
                const self: *@This() = @ptrCast(@alignCast(ctx));
                self.waited = true;
                self.te.commit(xid) catch return error.PgError;
            }
        };
        var wait_ctx = WaitCtx{ .te = te };
        const qual = b.op(.eq, types.BOOLOID, &.{ b.var_(.scan, 1, types.INT4OID), b.int(3) });
        const scan_plan = b.planQ(.{ .seq_scan = .{ .rel = te.accounts } }, qual, &.{});
        const update_exprs = try te.arena.allocator().dupe(?*const Expr, &.{
            null,                                                                        null,
            b.op(.add, types.INT8OID, &.{ b.var_(.scan, 3, types.INT8OID), b.int8(1) }), null,
        });
        const modify = b.plan(.{ .modify_table = .{
            .operation = .update,
            .rel = te.accounts,
            .child = scan_plan,
            .update_exprs = update_exprs,
            .epq_qual = qual,
        } });
        var env = te.env(401, 0);
        env.lock_wait = .{ .ctx = &wait_ctx, .wait_fn = WaitCtx.wait };
        _ = try execute(&env, modify, null);
        try testing.expect(wait_ctx.waited);
        try testing.expectEqual(@as(u64, 1), env.rows_affected);
        try te.commit(401);
    }

    // DELETE id=4.
    {
        const qual = b.op(.eq, types.BOOLOID, &.{ b.var_(.scan, 1, types.INT4OID), b.int(4) });
        const scan_plan = b.planQ(.{ .seq_scan = .{ .rel = te.accounts } }, qual, &.{});
        const modify = b.plan(.{ .modify_table = .{
            .operation = .delete,
            .rel = te.accounts,
            .child = scan_plan,
            .epq_qual = qual,
        } });
        var env = te.env(402, 0);
        _ = try execute(&env, modify, null);
        try testing.expectEqual(@as(u64, 1), env.rows_affected);
        try te.commit(402);
        te.setSnapshot(1000, 1000, &.{}, 1);
        env.txn.cid = 1;
        // Verify gone.
        const all = b.plan(.{ .seq_scan = .{ .rel = te.accounts } });
        var coll = Collector{ .a = te.arena.allocator() };
        _ = try execute(&env, all, coll.receiver());
        try testing.expectEqual(@as(usize, 3), coll.rows.items.len);
    }
}

test "COPY text round-trip and CSV" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp);
    defer te.deinit();
    const b = B{ .a = te.arena.allocator() };
    var env = te.env(100, 0);

    const Lines = struct {
        lines: []const []const u8,
        idx: usize = 0,
        fn next(ctx: *anyopaque) Error!?[]const u8 {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            if (self.idx >= self.lines.len) return null;
            defer self.idx += 1;
            return self.lines[self.idx];
        }
    };
    var lines = Lines{ .lines = &.{
        "1\talice\t100\t10",
        "2\tbo\\tb\t200\t\\N",
        "3\t\\N\t-5\t20",
        "\\.",
        "4\tignored\t0\t10",
    } };
    const n = try copyIn(&env, te.accounts, &.{ 1, 2, 3, 4 }, .{}, .{ .ctx = &lines, .next_fn = Lines.next });
    try testing.expectEqual(@as(u64, 3), n);
    try te.commit(100);
    te.setSnapshot(1000, 1000, &.{}, 1);
    env.txn.cid = 1;

    // COPY OUT text.
    const Sink = struct {
        a: std.mem.Allocator,
        buf: std.ArrayList(u8) = .empty,
        fn write(ctx: *anyopaque, bytes: []const u8) Error!void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.buf.appendSlice(self.a, bytes) catch return error.OutOfMemory;
        }
    };
    var sink = Sink{ .a = te.arena.allocator() };
    const scan = b.plan(.{ .seq_scan = .{ .rel = te.accounts } });
    const out_n = try copyOut(&env, scan, &.{ types.INT4OID, types.TEXTOID, types.INT8OID, types.INT4OID }, .{}, .{ .ctx = &sink, .write_fn = Sink.write });
    try testing.expectEqual(@as(u64, 3), out_n);
    try testing.expect(std.mem.indexOf(u8, sink.buf.items, "1\talice\t100\t10\n") != null);
    try testing.expect(std.mem.indexOf(u8, sink.buf.items, "bo\\tb") != null);
    try testing.expect(std.mem.indexOf(u8, sink.buf.items, "3\t\\N\t-5\t20\n") != null);

    // CSV parse: quoted comma, doubled quote, unquoted empty = NULL,
    // quoted empty = empty string.
    const fields = try parseCopyLine(&env, "1,\"a,b\",\"say \"\"hi\"\"\",,\"\"", .{ .format = .csv });
    try testing.expectEqual(@as(usize, 5), fields.len);
    try testing.expectEqualStrings("a,b", fields[1].?);
    try testing.expectEqualStrings("say \"hi\"", fields[2].?);
    try testing.expect(fields[3] == null);
    try testing.expectEqualStrings("", fields[4].?);

    // CSV out quoting.
    var sink2 = Sink{ .a = te.arena.allocator() };
    _ = try copyOut(&env, scan, &.{ types.INT4OID, types.TEXTOID, types.INT8OID, types.INT4OID }, .{ .format = .csv }, .{ .ctx = &sink2, .write_fn = Sink.write });
    try testing.expect(std.mem.indexOf(u8, sink2.buf.items, "2,bo\tb,200,\n") != null);
}
