# Semantic Analysis

<details>
<summary>Relevant source files</summary>

- [`src/backend/parser/analyze.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/analyze.zig)
- [`src/backend/nodes/primnodes.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/nodes/primnodes.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)

</details>

Semantic analysis turns one raw parse tree (`parsenodes.Node`, produced by the [Parser](7-Parser.md)) into either a fully typed `primnodes.Query` (SELECT / INSERT / UPDATE / DELETE) or a resolved DDL/utility struct. It is a single-file port of PostgreSQL's `analyze.c`, `parse_clause.c`, `parse_expr.c`, `parse_target.c`, `parse_relation.c`, `parse_type.c`, `parse_coerce.c`, `parse_oper.c`, `parse_func.c` and `parse_agg.c`, all folded into `src/backend/parser/analyze.zig`. The output vocabulary (expressions, range table, join tree, `Query`) lives in `src/backend/nodes/primnodes.zig`.

Control enters through one public function, `src/backend/parser/analyze.zig:analyze`, called from `src/backend/tcop/query.zig:Session.analyzeOne` (see [Query Coordination](6-Query-Coordination.md)). The analyzer never touches catalogs directly: every name lookup goes through the `CatalogProvider` vtable, which `tcop/query.zig` implements as `ProviderCtx` over the real catalog access layer. The result, `AnalyzeResult`, flows back to the coordinator, which hands `Query` trees on to the [Query Planner](9-Query-Planner.md) and resolved DDL structs to the [DDL Commands](17-DDL-Commands.md). Errors are raised through `utils/error/elog.zig` with PostgreSQL SQLSTATEs and message wording (42P01, 42703, 42883, 42804, ...).

## Components

- [8.1 Analyzed Query Tree and Analyzer Interface](8-Semantic-Analysis/8.1-Analyzed-Query-Tree-and-Analyzer-Interface.md) — the `primnodes` output types, the `analyze()` entry point, `CatalogProvider`, `AnalyzedStmt` and the `Analyzer` / `Level` state.
- [8.2 Type Coercion and Parameters](8-Semantic-Analysis/8.2-Type-Coercion-and-Parameters.md) — `Analyzer.coerce`, `commonType`, unknown-literal parsing, `reg*` input, and `$n` parameter type inference.
- [8.3 FROM Clause and Column Resolution](8-Semantic-Analysis/8.3-FROM-Clause-and-Column-Resolution.md) — range table construction (`addRangeVar`, `transformFromItem`) and name lookup (`transformColumnRef`, `expandStar`) across query levels.
- [8.4 Expressions, Operators and Functions](8-Semantic-Analysis/8.4-Expressions-Operators-and-Functions.md) — `transformExpr`, the compiled-in operator table in `makeOpExpr`, function and aggregate resolution, CASE and sublinks.
- [8.5 SELECT Analysis](8-Semantic-Analysis/8.5-SELECT-Analysis.md) — `analyzeSelect`, target lists, GROUP BY / ORDER BY / LIMIT, VALUES and set operations.
- [8.6 DML and DDL Statement Analysis](8-Semantic-Analysis/8.6-DML-and-DDL-Statement-Analysis.md) — `analyzeInsert` / `analyzeUpdate` / `analyzeDelete` and the CREATE TABLE / INDEX, ALTER, DROP and COPY resolvers.

## Subsystem diagram

```mermaid
flowchart TD
    PARSER["parser/parser.zig: raw parsenodes.Node"]
    COORD["tcop/query.zig: Session.analyzeOne"]
    PROV["tcop/query.zig: ProviderCtx"]
    ENTRY["analyze.zig: analyze()"]
    DISP["analyze.zig: Analyzer.analyzeStmt"]
    SEL["analyze.zig: analyzeSelect / analyzeSetOp / analyzeValues"]
    DML["analyze.zig: analyzeInsert / analyzeUpdate / analyzeDelete"]
    DDL["analyze.zig: analyzeCreateTable / CreateIndex / AlterTable / Drop / Copy"]
    FROM["analyze.zig: transformFromItem / transformColumnRef"]
    EXPR["analyze.zig: transformExpr / makeOpExpr / transformFuncCall"]
    COERCE["analyze.zig: coerce / inferParamType"]
    PRIM["nodes/primnodes.zig: Query, Expr, RangeTblEntry"]
    PLAN["optimizer/planner.zig"]

    PARSER --> COORD
    COORD -->|"arena, provider, node"| ENTRY
    ENTRY --> DISP
    DISP --> SEL
    DISP --> DML
    DISP --> DDL
    SEL --> FROM
    SEL --> EXPR
    DML --> FROM
    DML --> EXPR
    DDL --> EXPR
    EXPR --> COERCE
    FROM -->|"lookup_relation"| PROV
    EXPR -->|"lookup_function / lookup_operator"| PROV
    SEL --> PRIM
    DML --> PRIM
    PRIM -->|"AnalyzeResult"| COORD
    COORD --> PLAN
```

## Data flow

1. **Entry.** `src/backend/tcop/query.zig:Session.analyzeOne` builds a `ProviderCtx` and calls `src/backend/parser/analyze.zig:analyze` with the per-query arena, the provider, the raw node, and the declared parameter types (extended protocol) or `null`.
2. **Dispatch.** `analyze` creates an `Analyzer` and calls `src/backend/parser/analyze.zig:Analyzer.analyzeStmt`, which switches on the node tag: SELECT/INSERT/UPDATE/DELETE produce `.query`; CREATE TABLE/INDEX, ALTER TABLE, DROP and COPY produce resolved structs; EXPLAIN recursively analyzes its inner statement; VACUUM and TRUNCATE have their relations checked via `lookupRelation` and pass through as `.utility`, as do transaction control, CREATE DATABASE and SET/SHOW. Anything else raises `feature_not_supported`.
3. **Scope.** Each (sub)query pushes a `Level` (`Analyzer.pushLevel`) holding its range table and namespace; `transformFromItem` / `addRangeVar` populate it through `CatalogProvider.lookup_relation`.
4. **Name resolution.** `src/backend/parser/analyze.zig:Analyzer.transformColumnRef` searches the current level and then enclosing levels, producing a `primnodes.Var` whose `varlevelsup` counts how many levels out the column was found; ambiguous names raise 42702.
5. **Expressions.** `src/backend/parser/analyze.zig:Analyzer.transformExpr` turns raw expressions into typed `primnodes.Expr` trees. String literals start as `UNKNOWNOID` constants; operators resolve first against a compiled-in table in `makeOpExpr`, functions against compiled-in built-ins in `transformFuncCall`, with the provider as fallback for catalog-defined objects.
6. **Coercion and parameters.** Whenever an expression meets a required type, `src/backend/parser/analyze.zig:Analyzer.coerce` either returns it unchanged, parses an unknown literal, deduces a `$n` type (`inferParamType`, which patches every `Param` node for that number), relabels, or inserts a cast `FuncExpr` / `CoerceViaIO`.
7. **Assembly.** Statement analyzers such as `src/backend/parser/analyze.zig:Analyzer.analyzeSelect` build the `JoinTree`, `TargetEntry` list, sort/group clauses and limits, and allocate the final `primnodes.Query`.
8. **Return.** `analyze` returns `AnalyzeResult{ stmt, param_types }`, with `param_types` computed by `Analyzer.finalParamTypes`. The coordinator uses it, for example, in `Session.fieldsFor` to derive result column descriptions from `target_list` / `returning_list`.

```mermaid
sequenceDiagram
    participant S as "tcop/query.zig Session"
    participant A as "analyze.zig analyze"
    participant Z as "Analyzer"
    participant P as "ProviderCtx"
    S->>A: analyze(arena, provider, node, declared)
    A->>Z: analyzeStmt(node)
    Z->>Z: pushLevel, transformFromItem
    Z->>P: lookup_relation(schema, name)
    P-->>Z: RelationInfo with ColumnInfo list
    Z->>Z: transformExpr, coerce, inferParamType
    Z-->>A: AnalyzedStmt
    A->>Z: finalParamTypes()
    A-->>S: AnalyzeResult
```

## Shared data types

The interface between the coordinator and the analyzer is the provider vtable and the result union:

```zig
// src/backend/parser/analyze.zig:CatalogProvider (line 73)
pub const CatalogProvider = struct {
    ctx: *anyopaque,
    lookup_relation: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8) ?RelationInfo,
    lookup_type: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8) ?Oid,
    lookup_function: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8, argtypes: []const Oid) ?FunctionInfo,
    lookup_operator: *const fn (ctx: *anyopaque, name: []const u8, lefttype: Oid, righttype: Oid) ?OperatorInfo,
};
```

Every lookup returns `null` for "does not exist", and the analyzer raises the PostgreSQL error. Search-path semantics belong to the provider: a `null` schema searches the path, a given schema is exact. In `tcop/query.zig`, `ProviderCtx.lookupOperator` always returns `null`, so only the compiled-in operators are available in the running server.

```zig
// src/backend/parser/analyze.zig:AnalyzedStmt (line 170)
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

// src/backend/parser/analyze.zig:AnalyzeResult (line 186)
pub const AnalyzeResult = struct {
    stmt: AnalyzedStmt,
    /// Final parameter types, indexed by $n-1: declared types where
    /// given, otherwise inferred from context (UNKNOWNOID if never
    /// constrained). Length = highest parameter number seen.
    param_types: []const Oid,
};
```

`param_types` has one entry per parameter number up to the highest one seen (or the declared count, whichever is larger); declared types win over inferred ones (`Analyzer.paramType`).

The central analyzed tree is `primnodes.Query`:

```zig
// src/backend/nodes/primnodes.zig:Query (line 336)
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
```

Key invariants: `result_relation`, `JoinTree.range_tbl_ref` and `Var.varno` are all 1-based indices into `rtable`. `SortClause.resno` and `GroupClause.resno` point at `TargetEntry.resno` values, possibly of `resjunk` entries added only to support sorting or grouping. For INSERT exactly one of `values_lists` / `select_query` is set.

Expressions are a tagged union; every variant carries its resolved result type, which `primnodes.exprType` / `exprTypmod` read back:

```zig
// src/backend/nodes/primnodes.zig:Expr (line 25)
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

// src/backend/nodes/primnodes.zig:Var (line 46)
pub const Var = struct {
    varno: u32,
    varattno: i16,
    vartype: Oid,
    vartypmod: i32 = -1,
    varlevelsup: u32 = 0,
};
```

`varattno` is the real attribute number for relation entries and the 1-based output position for subquery/VALUES entries (see `ColumnInfo.attnum`). `varlevelsup > 0` marks an outer reference from a correlated subquery. The full set of node types (`RangeTblEntry`, `TargetEntry`, `JoinTree`, `OpExpr`, `FuncExpr`, ...) is documented in [8.1](8-Semantic-Analysis/8.1-Analyzed-Query-Tree-and-Analyzer-Interface.md).

## Key design decisions

- **Arena allocation, no frees.** All output nodes are allocated in the caller-supplied per-query arena and never freed individually (header comments of both `analyze.zig` and `primnodes.zig`).
- **Tagged unions instead of NodeTag.** PostgreSQL's NodeTag/struct system becomes Zig tagged unions (`primnodes.Expr`, `JoinTree`, `AnalyzedStmt`).
- **Compiled-in resolution first.** Operators carry an `OpExpr.Kind` dispatch tag and the operator name rather than `pg_operator`/`pg_proc` OIDs; `opno` and `funcid` are set only when the provider resolved the object from the catalog, otherwise `InvalidOid`.
- **`UNKNOWNOID` (705) never reaches the executor.** String literals and NULLs start as unknown and are resolved to a concrete type by `coerce` or `commonType`; parameters never constrained by context stay `UNKNOWNOID` in `param_types`.
- **Reduced cast graph.** `coerce` relabels integer widening and text-family conversions (`RelabelType`, same Datum carrier), uses cast `FuncExpr`s for numeric and timestamp conversions, and allows `CoerceViaIO` only in explicit context.
- **Errors match PostgreSQL timing.** Even pass-through utility statements (VACUUM, TRUNCATE) have their relations looked up during analysis so "relation does not exist" errors are raised at the same point as in PostgreSQL.
- **Three expression dialects.** `primnodes` is the full analyzed form; `tcop/query.zig` projects it into planner and executor expressions while keeping a pointer map back to the `primnodes` original (see [Query Coordination](6-Query-Coordination.md)).

Sources:
- src/backend/parser/analyze.zig
- src/backend/nodes/primnodes.zig
- src/backend/tcop/query.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
