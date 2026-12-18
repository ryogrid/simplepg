# Executor

<details>
<summary>Relevant source files</summary>

- [`src/backend/executor/executor.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/executor/executor.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)

</details>

The executor turns a finished plan tree into rows and table changes. It lives in a single file, `src/backend/executor/executor.zig`, which implements a Volcano-style pull model over a tagged-union plan tree (`PlanNode`) together with a tree-walking expression interpreter (`evalExpr`). The file also defines the plan and expression structs it consumes: per its header comment, the analyzer and planner were built in parallel, so the coordinator maps their output onto these executor-owned types (`ExecCtx.convertQuery` in `src/backend/tcop/query.zig`).

Control enters through three public entry points: `execute` (run a plan and stream rows to a `ResultReceiver`), `copyOut` (COPY TO, which wraps `execute`), and `copyIn` (COPY FROM, which inserts parsed lines directly). Data leaves either as one `receive` callback per output row, or as side effects on the heap and B-tree indexes (`heap.heapInsert`, `heap.heapUpdate`, `heap.heapDelete`, `insertIntoIndexes`), with the affected-row count left in `Env.rows_affected` for the command tag. See [Query Planner](9-Query-Planner.md) for where plans come from and [Heap Access Method](12-Heap-Access-Method.md) / [B-Tree Indexes](13-B-Tree-Indexes.md) for the storage calls the executor makes.

## Components

- [10.1 Executor Plans, Slots and Environment](10-Executor/10.1-Executor-Plans-Slots-and-Environment.md) — the plan/expression vocabulary (`Plan`, `PlanNode`, `Expr`), tuple `Slot`s, the per-query `Env` and evaluation context `EContext`, and the `execute` / COPY entry points.
- [10.2 Expression Evaluation](10-Executor/10.2-Expression-Evaluation.md) — `evalExpr`, `evalQual`, operators (`evalOp`), built-in functions (`evalFunc`), casts (`castDatum`), LIKE/regex matching and correlated `SubLink` subqueries (`evalSubLink`).
- [10.3 Plan Node Execution](10-Executor/10.3-Plan-Node-Execution.md) — `ExecNode` with `init` / `next` / `rescan` / `end`, and the per-node iterators: scans, nested-loop/hash/merge joins, sort, aggregation, limit, unique, append, values and `generate_series`.
- [10.4 ModifyTable and EvalPlanQual](10-Executor/10.4-ModifyTable-and-EvalPlanQual.md) — `execModifyTable`, `modifyOneRow`, the EvalPlanQual retry loop (`epqRefetch`, `fetchLatestVersion`), index maintenance and RETURNING.

## Subsystem diagram

```mermaid
flowchart TD
    Q["tcop/query.zig: Session.runQuery"] -->|"Plan + Env"| EX["executor.zig: execute"]
    C["tcop/query.zig: Session.runCopy"] -->|"COPY TO"| CO["executor.zig: copyOut"]
    C -->|"COPY FROM lines"| CI["executor.zig: copyIn"]
    CO --> EX
    EX -->|"init tree"| EN["executor.zig: ExecNode.init / next"]
    EN -->|"scan nodes"| HS["access/heap/heapam.zig: heapBeginScan"]
    EN -->|"index scans"| BT["access/nbtree/nbtree.zig: Scan"]
    EN -->|"quals, targetlists"| EV["executor.zig: evalExpr / evalQual"]
    EV -->|"SubLink"| SL["executor.zig: evalSubLink"]
    SL -->|"nested subplan"| EN
    EN -->|"modify_table"| MT["executor.zig: execModifyTable"]
    MT -->|"UPDATE / DELETE"| MO["executor.zig: modifyOneRow"]
    MO -->|"concurrent update"| EPQ["executor.zig: epqRefetch"]
    MT -->|"insert"| HW["access/heap/heapam.zig: heapInsert"]
    MO -->|"update / delete"| HW2["access/heap/heapam.zig: heapUpdate / heapDelete"]
    MT --> IX["executor.zig: insertIntoIndexes"]
    CI --> HW
    CI --> IX
    EX -->|"one call per row"| RR["ResultReceiver.receive"]
```

## Data flow

1. **Environment setup.** The coordinator builds an `Env` (`src/backend/tcop/query.zig:Session.makeEnv`) holding the per-query arena allocator, the heap handle, the MVCC snapshot, the transaction context, bind parameters, a `LockWait` callback and a `RegResolver` for `reg*` casts.
2. **Plan conversion.** `ExecCtx.convertQuery` (`src/backend/tcop/query.zig`) maps the analyzed query onto an executor `Plan`, then `Session.runQuery` calls `src/backend/executor/executor.zig:execute` with a `ResultReceiver` that renders each slot for the wire.
3. **Tree construction.** `execute` calls `src/backend/executor/executor.zig:ExecNode.init`, which recursively allocates one `ExecNode` per `Plan` node in `Env.alloc` and picks the matching `ExecNode.State` variant (`hash_agg` and `group_agg` share the `agg` state).
4. **Pulling rows.** `execute` loops on `ExecNode.next(null)`; `next` dispatches on the state tag to `nextSeqScan`, `nextHashJoin`, `nextSort`, `nextAgg`, and so on. Each node pulls from its children, filters with `evalQual(plan.qual)` and forms output via `ExecNode.project` — an empty `targetlist` passes the child slot through, otherwise each `TargetEntry.expr` is evaluated into `proj_values`.
5. **Expression evaluation.** `src/backend/executor/executor.zig:evalExpr` resolves `Var`s against the `EContext` slots (`scan`, `outer`, `inner`) or `Env.corr_slot`, and recurses into operators, functions, casts and `SubLink`s. `evalSubLink` builds and drains a fresh `ExecNode` for the subplan, saving and restoring `Env.corr_slot` around it and capping nesting at 32.
6. **Modifications.** A `modify_table` root runs once on its first `next`: `src/backend/executor/executor.zig:execModifyTable` drains and materializes the child, then inserts rows or calls `modifyOneRow` per target row. Concurrent-update outcomes (`being_modified`, `updated`, `self_modified`) go through `env.waitXid` and `epqRefetch`, which re-checks `epq_qual` against the newest row version. RETURNING rows are buffered and then streamed out by `nextModify`.
7. **Result and tag.** Each produced slot is handed to `ResultReceiver.receive`; `execute` returns the number of rows sent. For writes, `Env.rows_affected` holds the count the coordinator puts into `INSERT 0 n` / `UPDATE n` / `DELETE n`. `ExecNode.end` tears down scans recursively.

```mermaid
sequenceDiagram
    participant S as "query.zig Session"
    participant X as "execute"
    participant N as "ExecNode"
    participant E as "evalExpr"
    participant H as "heapam / nbtree"
    participant R as "ResultReceiver"
    S->>X: execute(env, plan, receiver)
    X->>N: ExecNode.init(env, plan)
    loop until next returns null
        X->>N: next(null)
        N->>H: getNext / scan next
        H-->>N: tuple values + tid
        N->>E: evalQual and targetlist
        E-->>N: Datum results
        N-->>X: *Slot
        X->>R: receive(slot)
    end
    X->>N: end()
    X-->>S: rows sent
```

## Shared data types

The plan tree is a plain struct wrapping a tagged union; every node carries its own targetlist and qual.

```zig
pub const Plan = struct {
    node: PlanNode,
    targetlist: []const TargetEntry = &.{},
    qual: ?*const Expr = null,
};
```
`src/backend/executor/executor.zig:Plan` (line 307)

`PlanNode` (line 267) has the variants `seq_scan`, `index_scan`, `nest_loop`, `hash_join`, `merge_join`, `sort`, `hash_agg`, `group_agg`, `limit`, `unique`, `result`, `values_scan`, `function_scan`, `append` and `modify_table`; its full definition and field meanings are covered in [10.1](10-Executor/10.1-Executor-Plans-Slots-and-Environment.md). An empty `targetlist` means "pass the child slot through", and for `modify_table` the targetlist is the RETURNING list.

Expressions are typed trees: `result_type` / `typmod` are the analyzed output type, and operator and function semantics dispatch on the argument types plus the `Op` / `Func` tags.

```zig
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
```
`src/backend/executor/executor.zig:ExprNode` (line 194), `src/backend/executor/executor.zig:Expr` (line 209)

`Var` is `struct { scope: VarScope = .scan, attno: u16 }` where `VarScope` is `scan`, `outer`, `inner` or `corr`; `attno` is 1-based into the slot that scope selects.

Rows move between nodes in slots:

```zig
pub const Slot = struct {
    values: []Datum = &.{},
    /// Heap TID for scan/modify rows; invalid otherwise.
    tid: ItemPointer = .{},
    /// Materialized slots own duped bytes (arena); virtual slots point
    /// into a pinned page or another slot and are valid only until the
    /// producing node advances.
    materialized: bool = false,
```
`src/backend/executor/executor.zig:Slot` (line 317)

`tid` is what lets UPDATE/DELETE locate the target heap tuple; `Slot.get` turns an out-of-range `attno` into an internal error (XX000) rather than a panic.

Expression context passed to every evaluation:

```zig
pub const EContext = struct {
    scan: ?*const Slot = null,
    outer: ?*const Slot = null,
    inner: ?*const Slot = null,
    /// Aggregate result values for Aggref nodes (Agg output only).
    agg_values: ?[]const Datum = null,
};
```
`src/backend/executor/executor.zig:EContext` (line 441)

The per-query `Env` (line 382) is shared by every node: `alloc` is the per-query arena freed at query end, `snapshot` and `txn` drive MVCC visibility and writes, `params` backs `$n`, `lock_wait` is the coordinator-supplied row-lock wait used by `waitXid`, `rows_affected` feeds the command tag, `subplan_depth` and `corr_slot` support correlated subqueries, and `reg_resolver` gives catalog access for `regclass`/`regtype` casts and `pg_get_indexdef`. Output leaves via a type-erased callback:

```zig
pub const ResultReceiver = struct {
    ctx: *anyopaque,
    receive_fn: *const fn (ctx: *anyopaque, slot: *const Slot) Error!void,

    pub fn receive(self: ResultReceiver, slot: *const Slot) Error!void {
        return self.receive_fn(self.ctx, slot);
    }
};
```
`src/backend/executor/executor.zig:ResultReceiver` (line 373)

Target relations are passed as `RelHandle` (line 87): a `heap.HeapRel` plus its `IndexHandle` list, each index carrying the 1-based heap attnums of its key columns (`key_atts`) so the executor can build index tuples itself.

## Key design decisions

- **Pull model, synchronous.** `ExecNode.next(outer)` returns one slot or null. The `outer` argument carries the nested-loop outer row (or correlated row) into the inner side, so parameterized index scans need no separate parameter mechanism.
- **Arena memory.** All executor state and retained tuples are allocated in `Env.alloc`; `ExecNode.end` only closes scans, and memory is released wholesale at query end.
- **Virtual vs. materialized slots.** Virtual slots point into pinned pages or another node's buffers and are valid only until the producer advances; blocking nodes and ModifyTable copy rows with `dupeRow` before retaining them.
- **ModifyTable drains its input first.** `execModifyTable` materializes all child rows before modifying anything, because scans hold page share-locks while positioned (modifying would self-deadlock) and it gives Halloween protection.
- **Single-relation EvalPlanQual.** On a concurrent update, the newest version is re-fetched and only `epq_qual` is re-evaluated against it; join EPQ is explicitly out of scope per the file header. The retry loop is bounded at 10,000 iterations.
- **No lock manager inside the executor.** Waiting on a row-holding transaction goes through `Env.lock_wait`; when none is wired, `waitXid` raises `lock_not_available` instead of spinning.
- **Errors are `elog.PgError` with SQLSTATE.** Storage errors are mapped by `mapStorageError` (e.g. `UniqueViolation` to `unique_violation`, oversize rows to `program_limit_exceeded`) so the protocol layer can report them directly.
- **Documented type deviations.** With the v1 type set, `avg()` returns float8, `sum(int)` returns int8 with an overflow error, and timestamp arithmetic uses int8 microseconds until an interval type exists.

Sources:
- src/backend/executor/executor.zig
- src/backend/tcop/query.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
