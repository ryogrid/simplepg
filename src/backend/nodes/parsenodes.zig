// Port of: src/include/nodes/parsenodes.h, primnodes.h (PostgreSQL 19.0)
// — raw parse tree node types for the supported statement subset
// (design/04 section 2). DEVIATION: PostgreSQL's NodeTag + struct system
// becomes a Zig tagged union; nodes are allocated in a per-query arena
// and constructed from bison actions through the sp_* C ABI constructors
// at the bottom of this file (design/07 section 4, option b). Field
// names follow PostgreSQL where practical.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// One raw parse tree node. Statement and expression nodes share the
/// union, as in PostgreSQL where both are Node*.
pub const Node = union(enum) {
    // Statements
    select_stmt: *SelectStmt,
    insert_stmt: *InsertStmt,
    update_stmt: *UpdateStmt,
    delete_stmt: *DeleteStmt,
    create_stmt: *CreateStmt,
    index_stmt: *IndexStmt,
    drop_stmt: *DropStmt,
    alter_table_stmt: *AlterTableStmt,
    createdb_stmt: *CreatedbStmt,
    transaction_stmt: *TransactionStmt,
    copy_stmt: *CopyStmt,
    vacuum_stmt: *VacuumStmt,
    truncate_stmt: *TruncateStmt,
    variable_set_stmt: *VariableSetStmt,
    variable_show_stmt: *VariableShowStmt,
    explain_stmt: *ExplainStmt,
    // Expressions / primnodes
    a_const: *AConst,
    column_ref: *ColumnRef,
    a_expr: *AExpr,
    bool_expr: *BoolExpr,
    func_call: *FuncCall,
    type_cast: *TypeCast,
    collate_clause: *CollateClause,
    param_ref: *ParamRef,
    a_star: *AStar,
    null_test: *NullTest,
    boolean_test: *BooleanTest,
    case_expr: *CaseExpr,
    case_when: *CaseWhen,
    coalesce_expr: *CoalesceExpr,
    sub_link: *SubLink,
    sql_value_function: *SQLValueFunction,
    // Support nodes
    res_target: *ResTarget,
    range_var: *RangeVar,
    alias: *Alias,
    join_expr: *JoinExpr,
    range_subselect: *RangeSubselect,
    range_function: *RangeFunction,
    sort_by: *SortBy,
    type_name: *TypeName,
    column_def: *ColumnDef,
    constraint: *Constraint,
    index_elem: *IndexElem,
    alter_table_cmd: *AlterTableCmd,
    def_elem: *DefElem,
    string: *String,
    values_row: *ValuesRow,
};

pub const SetOperation = enum { none, union_op, intersect_op, except_op };

pub const SelectStmt = struct {
    distinct: bool = false,
    target_list: []const *Node = &.{}, // ResTarget
    from_clause: []const *Node = &.{}, // RangeVar / JoinExpr / RangeSubselect
    where_clause: ?*Node = null,
    group_clause: []const *Node = &.{},
    having_clause: ?*Node = null,
    sort_clause: []const *Node = &.{}, // SortBy
    limit_count: ?*Node = null,
    limit_offset: ?*Node = null,
    // Set operations: larg/rarg set, other fields mostly empty except
    // sort_clause/limit_* which apply to the whole result.
    op: SetOperation = .none,
    all: bool = false,
    larg: ?*SelectStmt = null,
    rarg: ?*SelectStmt = null,
    /// Standalone VALUES rows (ValuesRow nodes); target_list empty then.
    values: []const *Node = &.{},
};

pub const InsertStmt = struct {
    relation: *RangeVar,
    cols: []const []const u8 = &.{},
    /// Source SELECT, or null when VALUES is used.
    select_stmt: ?*SelectStmt = null,
    /// VALUES rows (each a ValuesRow node), empty when SELECT is used.
    values: []const *Node = &.{},
    returning_list: []const *Node = &.{},
};

pub const UpdateStmt = struct {
    relation: *RangeVar,
    target_list: []const *Node = &.{}, // ResTarget (name = column)
    from_clause: []const *Node = &.{},
    where_clause: ?*Node = null,
    returning_list: []const *Node = &.{},
};

pub const DeleteStmt = struct {
    relation: *RangeVar,
    using_clause: []const *Node = &.{},
    where_clause: ?*Node = null,
    returning_list: []const *Node = &.{},
};

pub const CreateStmt = struct {
    relation: *RangeVar,
    table_elts: []const *Node = &.{}, // ColumnDef / Constraint
    if_not_exists: bool = false,
    temp: bool = false,
    unlogged: bool = false,
    options: []const *Node = &.{}, // DefElem, e.g. fillfactor
};

pub const IndexStmt = struct {
    idxname: ?[]const u8 = null,
    relation: *RangeVar,
    index_params: []const *Node = &.{}, // IndexElem
    unique: bool = false,
    if_not_exists: bool = false,
    where_clause: ?*Node = null, // partial index predicate
};

pub const DropStmt = struct {
    pub const ObjectType = enum { table, index, database };
    objects: []const *Node = &.{}, // RangeVar
    if_exists: bool = false,
    remove_type: ObjectType = .table,
};

pub const AlterTableStmt = struct {
    relation: *RangeVar,
    cmds: []const *Node = &.{}, // AlterTableCmd
};

pub const AlterTableCmd = struct {
    pub const Subtype = enum { add_primary_key, add_unique, add_column, drop_column };
    subtype: Subtype,
    /// Constraint for ADD PRIMARY KEY / ADD UNIQUE, ColumnDef for ADD COLUMN.
    def: ?*Node = null,
    name: ?[]const u8 = null, // DROP COLUMN
    if_exists: bool = false,
};

pub const CreatedbStmt = struct {
    dbname: []const u8,
    options: []const *Node = &.{}, // DefElem
};

pub const TransactionStmt = struct {
    pub const Kind = enum { begin, commit, rollback };
    kind: Kind,
    /// Isolation level as written ("read committed", ...), if given.
    isolation_level: ?[]const u8 = null,
};

pub const CopyStmt = struct {
    relation: *RangeVar,
    attlist: []const []const u8 = &.{},
    is_from: bool,
    /// Null means STDIN (is_from) or STDOUT.
    filename: ?[]const u8 = null,
    options: []const *Node = &.{}, // DefElem
};

pub const VacuumStmt = struct {
    vacuum: bool = true,
    analyze: bool = false,
    rels: []const *Node = &.{}, // RangeVar; empty = whole database
};

pub const TruncateStmt = struct {
    relations: []const *Node = &.{}, // RangeVar
    restart_seqs: bool = false,
    cascade: bool = false,
};

pub const VariableSetStmt = struct {
    pub const Kind = enum { set, reset, reset_all, set_local };
    kind: Kind,
    name: []const u8 = "",
    args: []const *Node = &.{}, // AConst
};

pub const VariableShowStmt = struct {
    name: []const u8, // "all" for SHOW ALL
};

pub const ExplainStmt = struct {
    query: *Node,
    options: []const *Node = &.{}, // DefElem
};

// ---------------------------------------------------------------------
// Expressions
// ---------------------------------------------------------------------

pub const AConst = struct {
    pub const Value = union(enum) {
        ival: i64,
        fval: []const u8, // as written; converted in analysis
        sval: []const u8,
        boolval: bool,
        null,
    };
    val: Value,
};

pub const ColumnRef = struct {
    /// String and AStar nodes, e.g. [String "t", String "col"] or [AStar].
    fields: []const *Node,
};

pub const AExpr = struct {
    pub const Kind = enum {
        op, // name holds the operator, e.g. "+", "=", "||"
        in, // rexpr is a ValuesRow of expressions, or a SubLink
        not_in,
        between,
        not_between,
        like,
        not_like,
        ilike,
        not_ilike,
        nullif,
    };
    kind: Kind,
    name: []const u8 = "", // operator name for kind == .op
    lexpr: ?*Node = null,
    /// For BETWEEN: ValuesRow of (low, high). For IN: ValuesRow or SubLink.
    rexpr: ?*Node = null,
};

pub const BoolExpr = struct {
    pub const Op = enum { and_op, or_op, not_op };
    boolop: Op,
    args: []const *Node,
};

pub const FuncCall = struct {
    funcname: []const []const u8, // possibly schema-qualified
    args: []const *Node = &.{},
    agg_star: bool = false,
    agg_distinct: bool = false,
};

pub const TypeCast = struct {
    arg: *Node,
    type_name: *TypeName,
};

pub const CollateClause = struct {
    arg: *Node,
    /// Possibly schema-qualified collation name, e.g.
    /// ["pg_catalog", "default"] (PostgreSQL CollateClause.collname).
    collname: []const []const u8,
};

pub const ParamRef = struct {
    number: i32,
};

pub const AStar = struct {};

pub const NullTest = struct {
    arg: *Node,
    is_not: bool, // IS NOT NULL
};

pub const BooleanTest = struct {
    pub const Kind = enum { is_true, is_not_true, is_false, is_not_false, is_unknown, is_not_unknown };
    arg: *Node,
    kind: Kind,
};

pub const CaseExpr = struct {
    arg: ?*Node = null,
    args: []const *Node = &.{}, // CaseWhen
    defresult: ?*Node = null,
};

pub const CaseWhen = struct {
    expr: *Node,
    result: *Node,
};

pub const CoalesceExpr = struct {
    args: []const *Node,
};

pub const SubLink = struct {
    pub const Type = enum { exists, any, all, scalar };
    sublink_type: Type,
    testexpr: ?*Node = null, // for ANY/ALL (x IN (SELECT ...))
    subselect: *SelectStmt,
};

pub const SQLValueFunction = struct {
    pub const Op = enum { current_timestamp, current_date, current_time, localtimestamp, current_user, session_user, user };
    op: Op,
};

// ---------------------------------------------------------------------
// Support nodes
// ---------------------------------------------------------------------

pub const ResTarget = struct {
    name: ?[]const u8 = null, // output column name / UPDATE column
    val: ?*Node = null,
};

pub const RangeVar = struct {
    schemaname: ?[]const u8 = null,
    relname: []const u8,
    alias: ?*Alias = null,
};

pub const Alias = struct {
    aliasname: []const u8,
    colnames: []const []const u8 = &.{},
};

pub const JoinExpr = struct {
    pub const Type = enum { inner, left, right, full, cross };
    jointype: Type,
    larg: *Node,
    rarg: *Node,
    quals: ?*Node = null, // ON expression
    using_clause: []const []const u8 = &.{},
    alias: ?*Alias = null,
};

pub const RangeSubselect = struct {
    subquery: *SelectStmt,
    alias: ?*Alias = null,
};

pub const RangeFunction = struct {
    func: *Node, // FuncCall
    alias: ?*Alias = null,
};

pub const SortBy = struct {
    pub const Dir = enum { default, asc, desc };
    pub const Nulls = enum { default, first, last };
    node: *Node,
    sortby_dir: Dir = .default,
    sortby_nulls: Nulls = .default,
};

pub const TypeName = struct {
    names: []const []const u8, // e.g. ["pg_catalog", "int4"] or ["varchar"]
    typmods: []const *Node = &.{}, // AConst
    array_bounds: i32 = 0,
};

pub const ColumnDef = struct {
    colname: []const u8,
    type_name: *TypeName,
    constraints: []const *Node = &.{}, // Constraint
};

pub const Constraint = struct {
    pub const Type = enum { primary_key, unique, not_null, null_constraint, default, check };
    contype: Type,
    conname: ?[]const u8 = null,
    keys: []const []const u8 = &.{}, // table-level PK/UNIQUE columns
    raw_expr: ?*Node = null, // DEFAULT / CHECK expression
};

pub const IndexElem = struct {
    name: ?[]const u8 = null, // column name, or null for expression
    expr: ?*Node = null,
    ordering: SortBy.Dir = .default,
    nulls: SortBy.Nulls = .default,
};

pub const DefElem = struct {
    defname: []const u8,
    arg: ?*Node = null, // AConst
};

pub const String = struct {
    sval: []const u8,
};

/// A parenthesized expression list: one VALUES row, an IN list, or a
/// BETWEEN bound pair. (PostgreSQL uses a bare List here.)
pub const ValuesRow = struct {
    items: []const *Node,
};

// ---------------------------------------------------------------------
// Parse context and C ABI constructors
// ---------------------------------------------------------------------

/// State shared between parser.zig, the scanner, and bison actions.
/// Opaque to C (SpParseCtx in gram.y).
pub const ParseCtx = struct {
    arena: Allocator,
    stmts: std.ArrayList(*Node) = .empty,
    err_pos: i32 = 0, // 1-based byte offset of the error token, 0 = none
    err_msg: [160]u8 = undefined,
    err_msg_len: usize = 0,

    pub fn errMessage(self: *const ParseCtx) []const u8 {
        return self.err_msg[0..self.err_msg_len];
    }
};

const Ctx = *ParseCtx;
const CStr = ?[*:0]const u8;

fn allocNode(ctx: Ctx, node: Node) *Node {
    const p = ctx.arena.create(Node) catch unreachable;
    p.* = node;
    return p;
}

fn allocPayload(ctx: Ctx, comptime T: type, value: T) *T {
    const p = ctx.arena.create(T) catch unreachable;
    p.* = value;
    return p;
}

fn sliceOf(ctx: Ctx, s: CStr) []const u8 {
    _ = ctx;
    return if (s) |p| std.mem.span(p) else "";
}

fn optSlice(ctx: Ctx, s: CStr) ?[]const u8 {
    _ = ctx;
    return if (s) |p| std.mem.span(p) else null;
}

/// Node list handle passed through bison actions (SpList in C).
const NodeList = std.ArrayList(*Node);
/// String list handle (SpStrList in C).
const StrList = std.ArrayList([]const u8);

fn nodeSlice(ctx: Ctx, list: ?*NodeList) []const *Node {
    _ = ctx;
    const l = list orelse return &.{};
    return l.items;
}

fn strSlice(ctx: Ctx, list: ?*StrList) []const []const u8 {
    _ = ctx;
    const l = list orelse return &.{};
    return l.items;
}

export fn sp_list_append(ctx: Ctx, list: ?*NodeList, item: *Node) *NodeList {
    const l = list orelse allocPayload(ctx, NodeList, .empty);
    l.append(ctx.arena, item) catch unreachable;
    return l;
}

export fn sp_strlist_append(ctx: Ctx, list: ?*StrList, s: [*:0]const u8) *StrList {
    const l = list orelse allocPayload(ctx, StrList, .empty);
    l.append(ctx.arena, std.mem.span(s)) catch unreachable;
    return l;
}

/// Copy a scanner token into the arena; returns a NUL-terminated string.
export fn sp_arena_strdup(ctx: Ctx, s: [*]const u8, len: usize) [*:0]u8 {
    const buf = ctx.arena.alloc(u8, len + 1) catch unreachable;
    @memcpy(buf[0..len], s[0..len]);
    buf[len] = 0;
    return @ptrCast(buf.ptr);
}

export fn sp_add_stmt(ctx: Ctx, stmt: *Node) void {
    ctx.stmts.append(ctx.arena, stmt) catch unreachable;
}

export fn sp_set_error(ctx: Ctx, pos: c_int, msg: [*:0]const u8) void {
    if (ctx.err_pos != 0) return; // keep the first error
    ctx.err_pos = pos;
    const m = std.mem.span(msg);
    const n = @min(m.len, ctx.err_msg.len);
    @memcpy(ctx.err_msg[0..n], m[0..n]);
    ctx.err_msg_len = n;
}

// --- Expression constructors -------------------------------------------

export fn sp_string(ctx: Ctx, s: [*:0]const u8) *Node {
    return allocNode(ctx, .{ .string = allocPayload(ctx, String, .{ .sval = std.mem.span(s) }) });
}

export fn sp_a_star(ctx: Ctx) *Node {
    return allocNode(ctx, .{ .a_star = allocPayload(ctx, AStar, .{}) });
}

export fn sp_int_const(ctx: Ctx, v: i64) *Node {
    return allocNode(ctx, .{ .a_const = allocPayload(ctx, AConst, .{ .val = .{ .ival = v } }) });
}

export fn sp_float_const(ctx: Ctx, s: [*:0]const u8) *Node {
    return allocNode(ctx, .{ .a_const = allocPayload(ctx, AConst, .{ .val = .{ .fval = std.mem.span(s) } }) });
}

export fn sp_string_const(ctx: Ctx, s: [*:0]const u8) *Node {
    return allocNode(ctx, .{ .a_const = allocPayload(ctx, AConst, .{ .val = .{ .sval = std.mem.span(s) } }) });
}

export fn sp_bool_const(ctx: Ctx, v: c_int) *Node {
    return allocNode(ctx, .{ .a_const = allocPayload(ctx, AConst, .{ .val = .{ .boolval = v != 0 } }) });
}

export fn sp_null_const(ctx: Ctx) *Node {
    return allocNode(ctx, .{ .a_const = allocPayload(ctx, AConst, .{ .val = .null }) });
}

export fn sp_column_ref(ctx: Ctx, fields: ?*NodeList) *Node {
    return allocNode(ctx, .{ .column_ref = allocPayload(ctx, ColumnRef, .{ .fields = nodeSlice(ctx, fields) }) });
}

export fn sp_param_ref(ctx: Ctx, number: c_int) *Node {
    return allocNode(ctx, .{ .param_ref = allocPayload(ctx, ParamRef, .{ .number = number }) });
}

// kind: AExpr.Kind ordinal (see SP_AEXPR_* in gram.y)
export fn sp_a_expr(ctx: Ctx, kind: c_int, name: CStr, lexpr: ?*Node, rexpr: ?*Node) *Node {
    return allocNode(ctx, .{ .a_expr = allocPayload(ctx, AExpr, .{
        .kind = @enumFromInt(kind),
        .name = sliceOf(ctx, name),
        .lexpr = lexpr,
        .rexpr = rexpr,
    }) });
}

// op: 0=AND 1=OR 2=NOT
export fn sp_bool_expr(ctx: Ctx, op: c_int, args: ?*NodeList) *Node {
    return allocNode(ctx, .{ .bool_expr = allocPayload(ctx, BoolExpr, .{
        .boolop = @enumFromInt(op),
        .args = nodeSlice(ctx, args),
    }) });
}

export fn sp_func_call(ctx: Ctx, name: ?*StrList, args: ?*NodeList, agg_star: c_int, agg_distinct: c_int) *Node {
    return allocNode(ctx, .{ .func_call = allocPayload(ctx, FuncCall, .{
        .funcname = strSlice(ctx, name),
        .args = nodeSlice(ctx, args),
        .agg_star = agg_star != 0,
        .agg_distinct = agg_distinct != 0,
    }) });
}

export fn sp_type_name(ctx: Ctx, names: ?*StrList, typmods: ?*NodeList, array_bounds: c_int) *Node {
    return allocNode(ctx, .{ .type_name = allocPayload(ctx, TypeName, .{
        .names = strSlice(ctx, names),
        .typmods = nodeSlice(ctx, typmods),
        .array_bounds = array_bounds,
    }) });
}

export fn sp_type_cast(ctx: Ctx, arg: *Node, type_name: *Node) *Node {
    return allocNode(ctx, .{ .type_cast = allocPayload(ctx, TypeCast, .{
        .arg = arg,
        .type_name = type_name.type_name,
    }) });
}

export fn sp_collate_clause(ctx: Ctx, arg: *Node, collname: ?*StrList) *Node {
    return allocNode(ctx, .{ .collate_clause = allocPayload(ctx, CollateClause, .{
        .arg = arg,
        .collname = strSlice(ctx, collname),
    }) });
}

export fn sp_null_test(ctx: Ctx, arg: *Node, is_not: c_int) *Node {
    return allocNode(ctx, .{ .null_test = allocPayload(ctx, NullTest, .{ .arg = arg, .is_not = is_not != 0 }) });
}

// kind: BooleanTest.Kind ordinal
export fn sp_boolean_test(ctx: Ctx, arg: *Node, kind: c_int) *Node {
    return allocNode(ctx, .{ .boolean_test = allocPayload(ctx, BooleanTest, .{
        .arg = arg,
        .kind = @enumFromInt(kind),
    }) });
}

export fn sp_case_when(ctx: Ctx, expr: *Node, result: *Node) *Node {
    return allocNode(ctx, .{ .case_when = allocPayload(ctx, CaseWhen, .{ .expr = expr, .result = result }) });
}

export fn sp_case_expr(ctx: Ctx, arg: ?*Node, whens: ?*NodeList, defresult: ?*Node) *Node {
    return allocNode(ctx, .{ .case_expr = allocPayload(ctx, CaseExpr, .{
        .arg = arg,
        .args = nodeSlice(ctx, whens),
        .defresult = defresult,
    }) });
}

export fn sp_coalesce(ctx: Ctx, args: ?*NodeList) *Node {
    return allocNode(ctx, .{ .coalesce_expr = allocPayload(ctx, CoalesceExpr, .{ .args = nodeSlice(ctx, args) }) });
}

// type: SubLink.Type ordinal
export fn sp_sublink(ctx: Ctx, link_type: c_int, testexpr: ?*Node, subselect: *Node) *Node {
    return allocNode(ctx, .{ .sub_link = allocPayload(ctx, SubLink, .{
        .sublink_type = @enumFromInt(link_type),
        .testexpr = testexpr,
        .subselect = subselect.select_stmt,
    }) });
}

// op: SQLValueFunction.Op ordinal
export fn sp_sql_value_function(ctx: Ctx, op: c_int) *Node {
    return allocNode(ctx, .{ .sql_value_function = allocPayload(ctx, SQLValueFunction, .{ .op = @enumFromInt(op) }) });
}

export fn sp_values_row(ctx: Ctx, items: ?*NodeList) *Node {
    return allocNode(ctx, .{ .values_row = allocPayload(ctx, ValuesRow, .{ .items = nodeSlice(ctx, items) }) });
}

// --- Support-node constructors -----------------------------------------

export fn sp_res_target(ctx: Ctx, name: CStr, val: ?*Node) *Node {
    return allocNode(ctx, .{ .res_target = allocPayload(ctx, ResTarget, .{
        .name = optSlice(ctx, name),
        .val = val,
    }) });
}

export fn sp_alias(ctx: Ctx, name: [*:0]const u8, colnames: ?*StrList) *Node {
    return allocNode(ctx, .{ .alias = allocPayload(ctx, Alias, .{
        .aliasname = std.mem.span(name),
        .colnames = strSlice(ctx, colnames),
    }) });
}

export fn sp_range_var(ctx: Ctx, schema: CStr, relname: [*:0]const u8, alias: ?*Node) *Node {
    return allocNode(ctx, .{ .range_var = allocPayload(ctx, RangeVar, .{
        .schemaname = optSlice(ctx, schema),
        .relname = std.mem.span(relname),
        .alias = if (alias) |a| a.alias else null,
    }) });
}

// jointype: JoinExpr.Type ordinal
export fn sp_join_expr(ctx: Ctx, jointype: c_int, larg: *Node, rarg: *Node, quals: ?*Node, using: ?*StrList, alias: ?*Node) *Node {
    return allocNode(ctx, .{ .join_expr = allocPayload(ctx, JoinExpr, .{
        .jointype = @enumFromInt(jointype),
        .larg = larg,
        .rarg = rarg,
        .quals = quals,
        .using_clause = strSlice(ctx, using),
        .alias = if (alias) |a| a.alias else null,
    }) });
}

export fn sp_range_subselect(ctx: Ctx, subquery: *Node, alias: ?*Node) *Node {
    return allocNode(ctx, .{ .range_subselect = allocPayload(ctx, RangeSubselect, .{
        .subquery = subquery.select_stmt,
        .alias = if (alias) |a| a.alias else null,
    }) });
}

export fn sp_range_function(ctx: Ctx, func: *Node, alias: ?*Node) *Node {
    return allocNode(ctx, .{ .range_function = allocPayload(ctx, RangeFunction, .{
        .func = func,
        .alias = if (alias) |a| a.alias else null,
    }) });
}

// dir: SortBy.Dir ordinal; nulls: SortBy.Nulls ordinal
export fn sp_sort_by(ctx: Ctx, node: *Node, dir: c_int, nulls: c_int) *Node {
    return allocNode(ctx, .{ .sort_by = allocPayload(ctx, SortBy, .{
        .node = node,
        .sortby_dir = @enumFromInt(dir),
        .sortby_nulls = @enumFromInt(nulls),
    }) });
}

export fn sp_column_def(ctx: Ctx, name: [*:0]const u8, type_name: *Node, constraints: ?*NodeList) *Node {
    return allocNode(ctx, .{ .column_def = allocPayload(ctx, ColumnDef, .{
        .colname = std.mem.span(name),
        .type_name = type_name.type_name,
        .constraints = nodeSlice(ctx, constraints),
    }) });
}

// contype: Constraint.Type ordinal
export fn sp_constraint(ctx: Ctx, contype: c_int, conname: CStr, keys: ?*StrList, expr: ?*Node) *Node {
    return allocNode(ctx, .{ .constraint = allocPayload(ctx, Constraint, .{
        .contype = @enumFromInt(contype),
        .conname = optSlice(ctx, conname),
        .keys = strSlice(ctx, keys),
        .raw_expr = expr,
    }) });
}

export fn sp_index_elem(ctx: Ctx, name: CStr, expr: ?*Node, ordering: c_int, nulls: c_int) *Node {
    return allocNode(ctx, .{ .index_elem = allocPayload(ctx, IndexElem, .{
        .name = optSlice(ctx, name),
        .expr = expr,
        .ordering = @enumFromInt(ordering),
        .nulls = @enumFromInt(nulls),
    }) });
}

// subtype: AlterTableCmd.Subtype ordinal
export fn sp_alter_cmd(ctx: Ctx, subtype: c_int, def: ?*Node, name: CStr, if_exists: c_int) *Node {
    return allocNode(ctx, .{ .alter_table_cmd = allocPayload(ctx, AlterTableCmd, .{
        .subtype = @enumFromInt(subtype),
        .def = def,
        .name = optSlice(ctx, name),
        .if_exists = if_exists != 0,
    }) });
}

export fn sp_def_elem(ctx: Ctx, name: [*:0]const u8, arg: ?*Node) *Node {
    return allocNode(ctx, .{ .def_elem = allocPayload(ctx, DefElem, .{
        .defname = std.mem.span(name),
        .arg = arg,
    }) });
}

// --- Statement constructors --------------------------------------------

export fn sp_select(ctx: Ctx, distinct: c_int, targets: ?*NodeList, from: ?*NodeList, where: ?*Node, group: ?*NodeList, having: ?*Node, sort: ?*NodeList, limit: ?*Node, offset: ?*Node) *Node {
    return allocNode(ctx, .{ .select_stmt = allocPayload(ctx, SelectStmt, .{
        .distinct = distinct != 0,
        .target_list = nodeSlice(ctx, targets),
        .from_clause = nodeSlice(ctx, from),
        .where_clause = where,
        .group_clause = nodeSlice(ctx, group),
        .having_clause = having,
        .sort_clause = nodeSlice(ctx, sort),
        .limit_count = limit,
        .limit_offset = offset,
    }) });
}

// op: 1=UNION 2=INTERSECT 3=EXCEPT (SetOperation ordinal)
export fn sp_set_op(ctx: Ctx, op: c_int, all: c_int, larg: *Node, rarg: *Node) *Node {
    return allocNode(ctx, .{ .select_stmt = allocPayload(ctx, SelectStmt, .{
        .op = @enumFromInt(op),
        .all = all != 0,
        .larg = larg.select_stmt,
        .rarg = rarg.select_stmt,
    }) });
}

/// Attach ORDER BY / LIMIT / OFFSET to an existing SelectStmt (set-op
/// results and parenthesized selects); returns the same node.
export fn sp_select_sort_limit(ctx: Ctx, stmt: *Node, sort: ?*NodeList, limit: ?*Node, offset: ?*Node) *Node {
    const s = stmt.select_stmt;
    if (sort != null) s.sort_clause = nodeSlice(ctx, sort);
    if (limit != null) s.limit_count = limit;
    if (offset != null) s.limit_offset = offset;
    return stmt;
}

export fn sp_insert(ctx: Ctx, relation: *Node, cols: ?*StrList, select_stmt: ?*Node, values: ?*NodeList, returning: ?*NodeList) *Node {
    return allocNode(ctx, .{ .insert_stmt = allocPayload(ctx, InsertStmt, .{
        .relation = relation.range_var,
        .cols = strSlice(ctx, cols),
        .select_stmt = if (select_stmt) |s|
            (if (s.select_stmt.values.len > 0) null else s.select_stmt)
        else
            null,
        .values = if (select_stmt) |s|
            (if (s.select_stmt.values.len > 0) s.select_stmt.values else nodeSlice(ctx, values))
        else
            nodeSlice(ctx, values),
        .returning_list = nodeSlice(ctx, returning),
    }) });
}

export fn sp_update(ctx: Ctx, relation: *Node, targets: ?*NodeList, from: ?*NodeList, where: ?*Node, returning: ?*NodeList) *Node {
    return allocNode(ctx, .{ .update_stmt = allocPayload(ctx, UpdateStmt, .{
        .relation = relation.range_var,
        .target_list = nodeSlice(ctx, targets),
        .from_clause = nodeSlice(ctx, from),
        .where_clause = where,
        .returning_list = nodeSlice(ctx, returning),
    }) });
}

export fn sp_delete(ctx: Ctx, relation: *Node, using: ?*NodeList, where: ?*Node, returning: ?*NodeList) *Node {
    return allocNode(ctx, .{ .delete_stmt = allocPayload(ctx, DeleteStmt, .{
        .relation = relation.range_var,
        .using_clause = nodeSlice(ctx, using),
        .where_clause = where,
        .returning_list = nodeSlice(ctx, returning),
    }) });
}

export fn sp_create_table(ctx: Ctx, relation: *Node, elts: ?*NodeList, if_not_exists: c_int, temp: c_int, unlogged: c_int, options: ?*NodeList) *Node {
    return allocNode(ctx, .{ .create_stmt = allocPayload(ctx, CreateStmt, .{
        .relation = relation.range_var,
        .table_elts = nodeSlice(ctx, elts),
        .if_not_exists = if_not_exists != 0,
        .temp = temp != 0,
        .unlogged = unlogged != 0,
        .options = nodeSlice(ctx, options),
    }) });
}

export fn sp_create_index(ctx: Ctx, idxname: CStr, relation: *Node, params: ?*NodeList, unique: c_int, if_not_exists: c_int, where: ?*Node) *Node {
    return allocNode(ctx, .{ .index_stmt = allocPayload(ctx, IndexStmt, .{
        .idxname = optSlice(ctx, idxname),
        .relation = relation.range_var,
        .index_params = nodeSlice(ctx, params),
        .unique = unique != 0,
        .if_not_exists = if_not_exists != 0,
        .where_clause = where,
    }) });
}

// remove_type: DropStmt.ObjectType ordinal
export fn sp_drop(ctx: Ctx, objects: ?*NodeList, if_exists: c_int, remove_type: c_int) *Node {
    return allocNode(ctx, .{ .drop_stmt = allocPayload(ctx, DropStmt, .{
        .objects = nodeSlice(ctx, objects),
        .if_exists = if_exists != 0,
        .remove_type = @enumFromInt(remove_type),
    }) });
}

export fn sp_alter_table(ctx: Ctx, relation: *Node, cmds: ?*NodeList) *Node {
    return allocNode(ctx, .{ .alter_table_stmt = allocPayload(ctx, AlterTableStmt, .{
        .relation = relation.range_var,
        .cmds = nodeSlice(ctx, cmds),
    }) });
}

export fn sp_create_database(ctx: Ctx, dbname: [*:0]const u8, options: ?*NodeList) *Node {
    return allocNode(ctx, .{ .createdb_stmt = allocPayload(ctx, CreatedbStmt, .{
        .dbname = std.mem.span(dbname),
        .options = nodeSlice(ctx, options),
    }) });
}

// kind: TransactionStmt.Kind ordinal
export fn sp_transaction(ctx: Ctx, kind: c_int, isolation: CStr) *Node {
    return allocNode(ctx, .{ .transaction_stmt = allocPayload(ctx, TransactionStmt, .{
        .kind = @enumFromInt(kind),
        .isolation_level = optSlice(ctx, isolation),
    }) });
}

export fn sp_copy(ctx: Ctx, relation: *Node, attlist: ?*StrList, is_from: c_int, filename: CStr, options: ?*NodeList) *Node {
    return allocNode(ctx, .{ .copy_stmt = allocPayload(ctx, CopyStmt, .{
        .relation = relation.range_var,
        .attlist = strSlice(ctx, attlist),
        .is_from = is_from != 0,
        .filename = optSlice(ctx, filename),
        .options = nodeSlice(ctx, options),
    }) });
}

export fn sp_vacuum(ctx: Ctx, vacuum: c_int, analyze: c_int, rels: ?*NodeList) *Node {
    return allocNode(ctx, .{ .vacuum_stmt = allocPayload(ctx, VacuumStmt, .{
        .vacuum = vacuum != 0,
        .analyze = analyze != 0,
        .rels = nodeSlice(ctx, rels),
    }) });
}

export fn sp_truncate(ctx: Ctx, relations: ?*NodeList, restart_seqs: c_int, cascade: c_int) *Node {
    return allocNode(ctx, .{ .truncate_stmt = allocPayload(ctx, TruncateStmt, .{
        .relations = nodeSlice(ctx, relations),
        .restart_seqs = restart_seqs != 0,
        .cascade = cascade != 0,
    }) });
}

// kind: VariableSetStmt.Kind ordinal
export fn sp_variable_set(ctx: Ctx, kind: c_int, name: CStr, args: ?*NodeList) *Node {
    return allocNode(ctx, .{ .variable_set_stmt = allocPayload(ctx, VariableSetStmt, .{
        .kind = @enumFromInt(kind),
        .name = sliceOf(ctx, name),
        .args = nodeSlice(ctx, args),
    }) });
}

export fn sp_variable_show(ctx: Ctx, name: [*:0]const u8) *Node {
    return allocNode(ctx, .{ .variable_show_stmt = allocPayload(ctx, VariableShowStmt, .{
        .name = std.mem.span(name),
    }) });
}

export fn sp_explain(ctx: Ctx, query: *Node, options: ?*NodeList) *Node {
    return allocNode(ctx, .{ .explain_stmt = allocPayload(ctx, ExplainStmt, .{
        .query = query,
        .options = nodeSlice(ctx, options),
    }) });
}

export fn sp_values_select(ctx: Ctx, values: ?*NodeList) *Node {
    return allocNode(ctx, .{ .select_stmt = allocPayload(ctx, SelectStmt, .{
        .values = nodeSlice(ctx, values),
    }) });
}

/// Attach a table alias to a RangeVar or JoinExpr node; returns it.
export fn sp_set_alias(ctx: Ctx, node: *Node, alias: ?*Node) *Node {
    _ = ctx;
    if (alias) |a| {
        switch (node.*) {
            .range_var => |rv| rv.alias = a.alias,
            .join_expr => |j| j.alias = a.alias,
            else => {},
        }
    }
    return node;
}

/// VACUUM (options) form: interpret DefElem options (analyze, verbose,
/// full, freeze, ...) into a VacuumStmt.
export fn sp_vacuum_opts(ctx: Ctx, options: ?*NodeList, rels: ?*NodeList) *Node {
    var analyze = false;
    if (options) |opts| {
        for (opts.items) |o| {
            if (o.* == .def_elem and std.mem.eql(u8, o.def_elem.defname, "analyze"))
                analyze = true;
        }
    }
    return allocNode(ctx, .{ .vacuum_stmt = allocPayload(ctx, VacuumStmt, .{
        .vacuum = true,
        .analyze = analyze,
        .rels = nodeSlice(ctx, rels),
    }) });
}
