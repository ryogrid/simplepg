# Query Planner

<details>
<summary>Relevant source files</summary>

- [`src/backend/optimizer/planner.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/optimizer/planner.zig)
- [`src/backend/nodes/plannodes.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/nodes/plannodes.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)

</details>

The query planner is a cost-based optimizer that turns one analyzed query into a tree of plan nodes. It is a reduced port of PostgreSQL's `optimizer/plan/planner.c`, `path/allpaths.c`, `path/indxpath.c`, `path/joinpath.c`, `path/costsize.c` and `util/pathnode.c`, all folded into the single file `src/backend/optimizer/planner.zig`. Its output vocabulary, the `Plan` tagged union plus the analyzed expression nodes (`Expr`, `Var`, `Const`, `OpExpr`, ...), lives in `src/backend/nodes/plannodes.zig`, the equivalent of PostgreSQL's `plannodes.h` and the `primnodes.h` expression subset.

Control enters through `src/backend/optimizer/planner.zig:planQuery`, which receives a planner-local `Query` (not the analyzer's `primnodes.Query`) and a `CostParams` block. The coordinator in `src/backend/tcop/query.zig` builds that input with `PlanCtx.plannerQuery`, which projects the analyzed tree into planner shapes and attaches relcache relations, index descriptors (`plannerIndexes`) and column statistics. The resulting `*Plan` leaves the planner in two directions: `ExecCtx.convertPlan` in `tcop/query.zig` rewrites it into an executor plan (see [Executor](10-Executor.md)), and `Session.runExplain` passes it to `src/backend/optimizer/planner.zig:explainPlan` to render EXPLAIN text. The planner itself never touches storage; all sizing comes from `pg_class` fields on the relcache entry and the statistics supplied with the query.

## Components

- [9.1 Plan Nodes](9-Query-Planner/9.1-Plan-Nodes.md): the `Plan` union and its variants (`SeqScan`, `IndexScan`, `NestLoop`, `HashJoin`, `MergeJoin`, `Sort`, `Agg`, `Limit`, `Unique`, `Result`, `ValuesScan`, `Append`, `SubqueryScan`, `ModifyTable`) plus the analyzed expression nodes in `nodes/plannodes.zig`.
- [9.2 Selectivity Estimation and Path Generation](9-Query-Planner/9.2-Selectivity-Estimation-and-Path-Generation.md): `Planner.clauseSelectivity`, cost functions (`costSeqScan`, `costIndexScan`, `costSort`), `buildBaseRel`, `matchIndex`, `addJoinPaths` and the `joinSearch` dynamic programming over `RelOptInfo`/`Path`.
- [9.3 Plan Creation and EXPLAIN](9-Query-Planner/9.3-Plan-Creation-and-EXPLAIN.md): `planQuery`, `createPlan`, the upper-level wrappers (`makeAgg`, `makeDistinct`, `applySortLimit`, `makeModifyTable`) and the text EXPLAIN printer `explainPlan` / `explainNode`.

## Subsystem diagram

```mermaid
flowchart TD
    ANALYZE["Semantic analysis: primnodes.Query"]
    PCTX["tcop/query.zig: PlanCtx.plannerQuery"]
    PQ["planner.zig: planQuery"]
    SPECIAL["VALUES or no-FROM: ValuesScan / Result"]
    BASE["planner.zig: buildBaseRel"]
    SEL["planner.zig: Planner.clauseSelectivity"]
    JOIN["planner.zig: joinSearch + addJoinPaths"]
    CREATE["planner.zig: createPlan"]
    UPPER["planner.zig: makeAgg / makeDistinct"]
    TOP["planner.zig: applySortLimit / makeModifyTable"]
    NODES["nodes/plannodes.zig: Plan"]
    CONV["tcop/query.zig: ExecCtx.convertPlan"]
    EXPL["planner.zig: explainPlan"]
    EXEC["Executor"]

    ANALYZE --> PCTX
    PCTX -->|"planner.Query"| PQ
    PQ --> SPECIAL
    PQ --> BASE
    BASE --> SEL
    BASE -->|"RelOptInfo per RTE"| JOIN
    JOIN -->|"cheapest Path"| CREATE
    CREATE --> UPPER
    UPPER --> TOP
    SPECIAL --> TOP
    TOP -->|"*Plan"| NODES
    NODES --> CONV
    NODES --> EXPL
    CONV --> EXEC
```

## Data flow

1. **Input projection.** `src/backend/tcop/query.zig:PlanCtx.plannerQuery` maps each analyzed range-table entry to a `planner.RangeTblEntry` (relcache `Relation`, `IndexInfo` list from `plannerIndexes`, `ColumnStats`), and recursively plans FROM-subqueries into `RangeTblEntry.subquery`. Queries with outer joins in a plain SELECT bypass the planner and go through `convertDirectSelect` in the same file.
2. **Short circuits.** `src/backend/optimizer/planner.zig:planQuery` handles `VALUES` lists (a `ValuesScan`, wrapped by `makeModifyTable` for `INSERT ... VALUES`) and SELECT without FROM (a single-row `Result`) before any path search. More than 64 range-table entries fails with `error.TooManyRelations`, because relation sets are `u64` bitmasks.
3. **Base relations.** For every RTE except the INSERT target, `src/backend/optimizer/planner.zig:buildBaseRel` classifies the flat `Query.quals` list by Var relids (`exprRelids`, `restrictionQuals`), estimates output rows with `Planner.qualsSelectivity`, and adds a seq scan path, one index path per matching index (`matchIndex`, `costIndexScan`, index-only when `indexOnlyPossible`), or a `subquery_scan` path. `RelOptInfo.consider` keeps only non-dominated paths and tracks the cheapest unparameterized one.
4. **Join search.** `src/backend/optimizer/planner.zig:joinSearch` builds join relations level by level over relid subsets (subset DP) when there are at most `MAX_JOIN_RELS` (10) base relations, and falls back to a greedy left-deep order above that. `addJoinPaths` costs nested loop, hash join and merge join alternatives for each outer/inner pair.
5. **Path to plan.** `src/backend/optimizer/planner.zig:createPlan` converts the cheapest `Path` of the top `RelOptInfo` into `Plan` nodes, recomputing filter quals (index scans drop the quals consumed as `IndexQual`s via `minusQuals`) and wrapping both merge join inputs in `Sort` nodes via `makeSort`.
6. **Upper levels.** `planQuery` adds `makeAgg` when the target list or HAVING contains an `Aggref` or there is a GROUP BY (hashed vs sorted strategy chosen by cost), otherwise `makeDistinct` for `SELECT DISTINCT`. Non-SELECT commands are topped by `makeModifyTable`; SELECTs get `applySortLimit` (a `Sort` for ORDER BY, a `Limit` with prorated cost).
7. **Consumers.** The `*Plan` is returned to `tcop/query.zig`, which either converts it for execution (`ExecCtx.convertPlan`) or renders it with `src/backend/optimizer/planner.zig:explainPlan` for EXPLAIN.

```mermaid
sequenceDiagram
    participant S as "tcop/query.zig Session"
    participant PC as "PlanCtx"
    participant P as "planner.zig"
    participant X as "ExecCtx.convertPlan"
    S->>PC: plannerQuery with analyzed Query
    PC-->>S: planner.Query
    S->>P: planQuery with CostParams defaults
    P->>P: buildBaseRel per RTE
    P->>P: joinSearch then createPlan
    P->>P: makeAgg or makeDistinct, then sort, limit or ModifyTable
    P-->>S: Plan tree
    alt EXPLAIN
        S->>P: explainPlan
        P-->>S: text lines
    else execution
        S->>X: convertPlan
        X-->>S: executor plan
    end
```

## Shared data types

The planner's input is its own `Query`, defined in `planner.zig` so that planning does not depend on the analyzer's node types:

```zig
// src/backend/optimizer/planner.zig:Query (line 105)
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
```

`quals` holds restriction and join conditions together as one implicit-AND list; the planner sorts them out by which range-table entries their Vars reference. `result_relation` and every `Var.varno` are 1-based indexes into `range_table`. `limit_count` is already folded to an integer by analysis.

```zig
// src/backend/optimizer/planner.zig:RangeTblEntry (line 72)
pub const RangeTblEntry = struct {
    rel: ?*relcache.Relation = null, // null for subquery/values RTEs
    alias: []const u8 = "",
    indexes: []const IndexInfo = &.{},
    stats: []const ColumnStats = &.{},
    subquery: ?*const Query = null,
```

`rel` supplies `relpages` / `reltuples` for sizing (`RangeTblEntry.tuples` guesses about 100 tuples per page, or 1000 rows, when `reltuples` is negative). `indexes` drives index path generation; `stats` feeds `ndistinct` and `null_frac` into selectivity. `subquery` is set for a FROM-subquery entry, which `buildBaseRel` plans recursively and scans as a `SubqueryScan` (the struct continues with the helper methods `relName`, `pages`, `tuples` and `statFor`).

The output is the `Plan` union. Every variant embeds `PlanBase` as its `base` field, which `Plan.base()` / `Plan.baseConst()` expose uniformly:

```zig
// src/backend/nodes/plannodes.zig:PlanBase (line 182)
pub const PlanBase = struct {
    startup_cost: f64 = 0,
    total_cost: f64 = 0,
    plan_rows: f64 = 0,
    plan_width: i32 = 0,
    targetlist: []const TargetEntry = &.{},
    qual: []const *Expr = &.{}, // filter quals (implicit AND)
};
```

```zig
// src/backend/nodes/plannodes.zig:Plan (line 309)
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
```

Costs and row counts in `PlanBase` are what EXPLAIN prints; `qual` is the filter evaluated after the node produces a row. Expressions throughout are `src/backend/nodes/plannodes.zig:Expr` values (`var_`, `const_`, `param`, `op`, `bool_`, `func`, `aggref`, `null_test`). Field-level detail for every variant is on [9.1 Plan Nodes](9-Query-Planner/9.1-Plan-Nodes.md); the internal `Path` and `RelOptInfo` search structures are covered in [9.2](9-Query-Planner/9.2-Selectivity-Estimation-and-Path-Generation.md).

## Key design decisions

- **Separate planner input type.** `planner.zig` defines its own `Query` / `RangeTblEntry` / `IndexInfo` / `ColumnStats` rather than consuming `primnodes.Query`. The module comment documents the field mapping, and `tcop/query.zig` notes that plannodes expressions are a lossy projection used for costing and index/join matching, registered in a pointer map back to the analyzed originals for executor conversion.
- **PostgreSQL cost model.** `CostParams` carries PostgreSQL's default constants (`seq_page_cost` 1.0, `random_page_cost` 4.0, `cpu_tuple_cost` 0.01, `cpu_index_tuple_cost` 0.005, `cpu_operator_cost` 0.0025) and `enable_*` switches; default selectivities (`DEFAULT_EQ_SEL` 0.005, `DEFAULT_INEQ_SEL` 1/3, ...) mirror `selfuncs.h`. The callers in `tcop/query.zig` pass `.{}`, so the defaults are always in effect.
- **Bitmask relids.** Relation sets are `u64` masks (bit i = RTE i+1), which caps planning at 64 range-table entries.
- **Bounded join search.** Subset DP up to `MAX_JOIN_RELS` = 10 relations, greedy above; no GEQO, parallel paths, bitmap scans or memoize (module comment).
- **No ordered-path tracking yet.** Merge join inputs, GroupAggregate and ORDER BY always get an explicit `Sort`; comments in `createPlan`, `makeAgg` and `applySortLimit` mark ordered index scans as deferred.
- **Inner joins only.** Outer-join quals are not supported by the planner; such SELECTs are routed around it by `tcop/query.zig`, and other unsupported shapes surface as `error.UnsupportedQuery`, which the coordinator reports as "query shape is not supported by the planner".
- **Arena ownership.** All paths and plan nodes are allocated from the per-query arena passed to `planQuery` and live until executor shutdown (`plannodes.zig` module comment), so nothing is freed individually.

See also: [Semantic Analysis](8-Semantic-Analysis.md), [Query Coordination](6-Query-Coordination.md), [Executor](10-Executor.md).

Sources:
- src/backend/optimizer/planner.zig
- src/backend/nodes/plannodes.zig
- src/backend/tcop/query.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
