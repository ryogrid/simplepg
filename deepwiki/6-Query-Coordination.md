# Query Coordination

<details>
<summary>Relevant source files</summary>

- [`src/backend/tcop/dispatch.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/dispatch.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)

</details>

Query coordination is the "traffic cop" layer (`src/backend/tcop/`) that sits between the wire protocol and the SQL engine. It is split into two halves joined by a vtable. `src/backend/tcop/dispatch.zig:Dispatcher` owns *protocol state only*: it parses frontend messages via `libpq/protocol.zig`, runs the simple- and extended-query state machines, implements PostgreSQL's `ignore_till_sync` error recovery, routes COPY-IN sub-protocol messages, converts elog error records into `ErrorResponse`, and appends `ReadyForQuery` at the points the protocol requires. Everything that actually executes SQL is delegated through `src/backend/tcop/dispatch.zig:QueryExecutor`.

`src/backend/tcop/query.zig:Session` is the real `QueryExecutor`. For each statement it drives the full pipeline — raw parse tree from `parser/parser.zig`, analysis through `parser/analyze.zig` (with catalog lookups served by an adapter over `catalog/catalog_access.zig`), planning by `optimizer/planner.zig`, conversion of the `plannodes.Plan` into an `executor.Plan`, and execution by `executor/executor.zig`. DDL and utility statements are routed to `commands/ddl.zig` and `access/transam/xact.zig`. Control enters from the connection layer (one message at a time via `Dispatcher.run` or `Dispatcher.handleOne`) and leaves as encoded backend messages written into a `protocol.Buffer`, which the dispatcher flushes through its `Transport`.

## Components

- [6.1 Session and Query Execution](6-Query-Coordination/6.1-Session-and-Query-Execution.md) — the `Dispatcher` message loop and the `Session` implementation of `QueryExecutor`: simple query, Parse/Bind/Describe/Execute, prepared statements and portals, and the per-statement transaction protocol.
- [6.2 Catalog Adapter and Planner Input](6-Query-Coordination/6.2-Catalog-Adapter-and-Planner-Input.md) — `ProviderCtx` (the `analyze.CatalogProvider` over the catalogs), relation/index handles, and the `PlanCtx` projection of analyzed `primnodes` into `planner.Query`.
- [6.3 Executor Plan Conversion](6-Query-Coordination/6.3-Executor-Plan-Conversion.md) — `ExecCtx`, which turns a `plannodes.Plan` into an `executor.Plan`, rewriting Vars against output "shapes".
- [6.4 Utility Commands and COPY](6-Query-Coordination/6.4-Utility-Commands-and-COPY.md) — DDL, transaction control, SET/SHOW, VACUUM/TRUNCATE, EXPLAIN, and COPY FROM STDIN / TO STDOUT streaming.

## Subsystem diagram

```mermaid
flowchart TD
    CONN["Connection handling and wire protocol"] --> DISP["dispatch.zig: Dispatcher"]
    DISP -->|"parseFrontend"| PROTO["libpq/protocol.zig"]
    DISP -->|"QueryExecutor vtable"| SESS["query.zig: Session"]
    SESS --> PARSE["parser/parser.zig: parseStmts"]
    SESS --> ANALYZE["parser/analyze.zig: analyze"]
    ANALYZE -->|"CatalogProvider"| PROV["query.zig: ProviderCtx"]
    PROV --> CAT["catalog/catalog_access.zig"]
    SESS --> PCTX["query.zig: PlanCtx"]
    PCTX --> PLAN["optimizer/planner.zig: planQuery"]
    PLAN --> ECTX["query.zig: ExecCtx"]
    ECTX --> EXEC["executor/executor.zig"]
    SESS --> DDL["commands/ddl.zig"]
    SESS --> XACT["access/transam/xact.zig"]
    SESS -->|"result messages"| BUF["protocol.Buffer"]
    DISP -->|"flush"| TRANS["dispatch.zig: Transport"]
```

## Data flow

The main path for a simple-protocol `Query` message:

1. `src/backend/tcop/dispatch.zig:Dispatcher.handle` parses the raw message with `protocol.parseFrontend`; an unknown type is a FATAL `08P01` protocol violation (`fatalProtocol`). If `copy_state` is not `.none`, the message goes to `handleCopy` instead; if `ignore_till_sync` is set, everything but `Sync`/`Terminate` is discarded.
2. For `.query`, the dispatcher calls `executor.simpleQuery`, which is `src/backend/tcop/query.zig:Session.simpleQuery`. It allocates a per-call arena, calls `parser.parseStmts`, and answers an empty string with `EmptyQueryResponse`.
3. Each parsed statement goes to `Session.runSimpleOne`: `analyzeOne` builds a `ProviderCtx` and calls `analyze.analyze`; `fieldsFor` computes the result columns, and `writeRowDescription` emits `RowDescription` (skipped for COPY FROM).
4. `Session.runAnalyzed` brackets execution with `backend().statementBegin()` / `statementEnd()` / `statementError()` (transaction-control statements bypass this so COMMIT/ROLLBACK work in an aborted block). It also installs `noticeHook` so NOTICEs land in the same output buffer.
5. `Session.runInner` switches on `analyze.AnalyzedStmt`: queries go to `runQuery`; CREATE/ALTER/DROP go to `commands/ddl.zig`; COPY to `runCopy`; EXPLAIN to `runExplain`; other utilities to `runUtility`.
6. `Session.runQuery` builds `PlanCtx` and `ExecCtx`, calls `ExecCtx.convertQuery` (which calls `PlanCtx.plannerQuery`, `planner.planQuery` and `convertPlan`), creates an `executor.Env` with `makeEnv`, and runs `executor.execute` with a `Receiver` that renders each slot via `renderValue`. The command tag (`SELECT n`, `INSERT 0 n`, ...) is built from the row count.
7. Back in `runSimpleOne`, rows become `DataRow`s and the tag becomes `CommandComplete`. The dispatcher then appends `ReadyForQuery` using `executor.txStatus` (mapped from `xact.Backend.statusByte`) and flushes.

```mermaid
sequenceDiagram
    participant C as "Client"
    participant D as "Dispatcher"
    participant S as "Session"
    participant P as "planner.zig"
    participant E as "executor.zig"
    C->>D: Query message
    D->>S: simpleQuery sql, out
    S->>S: parseStmts then analyze
    S->>S: runAnalyzed statementBegin
    S->>P: planQuery
    P-->>S: plannodes Plan
    S->>S: convertPlan to executor Plan
    S->>E: execute with Receiver
    E-->>S: rendered rows
    S-->>D: ExecOutcome complete
    D->>C: RowDescription, DataRow, CommandComplete, ReadyForQuery
```

The extended protocol reuses the same core: `Session.parseMsg` parses and analyzes one statement into a `Prepared`, `Session.bindMsg` decodes parameters into a `Portal`, and `Session.executeMsg` calls `runAnalyzed` on first Execute, materializes the rendered rows into the portal arena, then emits up to `max_rows` rows, returning `.suspended` with `PortalSuspended` when the limit is hit. The dispatcher sends `ReadyForQuery` only at `Sync`.

## Shared data types

The contract between the two halves:

```zig
// src/backend/tcop/dispatch.zig:ExecOutcome
pub const ExecOutcome = enum {
    complete,
    copy_in,
    suspended,
};
```

`complete` means `CommandComplete` is already written; `copy_in` means `CopyInResponse` is written and the dispatcher must now route `CopyData`/`CopyDone`/`CopyFail` to the copy hooks; `suspended` means an Execute row limit stopped output.

```zig
// src/backend/tcop/dispatch.zig:QueryExecutor (doc comments omitted)
pub const QueryExecutor = struct {
    ctx: *anyopaque,
    simpleQuery: *const fn (ctx: *anyopaque, sql: []const u8, out: *protocol.Buffer) PgError!ExecOutcome,
    parse: *const fn (ctx: *anyopaque, msg: protocol.ParseMsg) PgError!void,
    bind: *const fn (ctx: *anyopaque, msg: protocol.BindMsg) PgError!void,
    describeStatement: *const fn (ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void,
    describePortal: *const fn (ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void,
    execute: *const fn (ctx: *anyopaque, portal: []const u8, max_rows: i32, out: *protocol.Buffer) PgError!ExecOutcome,
    closeStatement: *const fn (ctx: *anyopaque, name: []const u8) void,
    closePortal: *const fn (ctx: *anyopaque, name: []const u8) void,
    txStatus: *const fn (ctx: *anyopaque) protocol.TxStatus,
    copyData: ?*const fn (ctx: *anyopaque, data: []const u8) PgError!void = null,
    copyDone: ?*const fn (ctx: *anyopaque, out: *protocol.Buffer) PgError!void = null,
    copyFail: ?*const fn (ctx: *anyopaque, message: []const u8, out: *protocol.Buffer) PgError!void = null,
    terminate: ?*const fn (ctx: *anyopaque) void = null,
};
```

Executor callbacks write result messages into `out` but must never write `ReadyForQuery`. `Session.queryExecutor` fills every slot, including the optional COPY hooks and `terminate` (which rolls back an open transaction).

```zig
// src/backend/tcop/dispatch.zig:Transport
pub const Transport = struct {
    ctx: *anyopaque,
    readMessage: *const fn (ctx: *anyopaque, alloc: Allocator) anyerror!?RawMessage,
    writeBuffer: *const fn (ctx: *anyopaque, bytes: []const u8) anyerror!void,
};
```

`readMessage` returns `null` on clean EOF; message length validation is the transport's job.

```zig
// src/backend/tcop/query.zig:Session
pub const Session = struct {
    alloc: Allocator,
    db: *ca.Database,
    guc_session: *guc.Session,
    user_name: []const u8 = "postgres",
    statements: std.StringHashMapUnmanaged(*Prepared) = .empty,
    portals: std.StringHashMapUnmanaged(*Portal) = .empty,
    copy_state: ?*CopyState = null,
    ...
};
```

`statements` and `portals` map names (empty string = unnamed) to heap objects that each own an arena. A `Portal` refers to its statement by `statement_name`, so Describe/Execute look up both. `copy_state` is non-null only between a COPY FROM STDIN start and `copyDone`/`copyFail`.

```zig
// src/backend/tcop/query.zig:Field
pub const Field = struct {
    name: []const u8,
    type_oid: Oid,
    typmod: i32 = -1,
    table_oid: Oid = 0,
    attnum: i16 = 0,
};
```

One `RowDescription` column, produced by `Session.fieldsFor`; `table_oid`/`attnum` are set only when the target entry is a plain Var of a base relation.

## Key design decisions

- **Protocol and execution are separated by a vtable.** `Dispatcher` knows nothing about SQL; `Session` never writes `ReadyForQuery`. Both `Transport` and `QueryExecutor` are `ctx` + function-pointer structs, so either side can be replaced.
- **Error recovery mirrors PostgreSQL.** Simple-query errors are followed immediately by `ReadyForQuery`; extended-protocol errors set `ignore_till_sync` (`Dispatcher.extendedError`). `error.Fatal` ends the session in both paths.
- **COPY is a dispatcher sub-state.** `copy_state` has `simple`/`extended` and `draining_*` variants: on a hook error the dispatcher reports once and discards remaining `CopyData` until `CopyDone`/`CopyFail`. When COPY began from a simple query, statements after it in the same string are kept in `CopyState.remaining` and run in `Session.finishCopyIn`.
- **Three expression dialects.** `primnodes` (analyzed), `plannodes` (a lossy projection for costing and index/join matching) and `executor` expressions are bridged in `query.zig`; `PlanCtx.back` maps each `plannodes` Expr back to its `primnodes` original so executor conversion starts from the full analyzed tree.
- **Planner bypasses.** `ExecCtx.convertQuery` routes set operations, outer-join SELECTs without aggregates, and `INSERT ... SELECT` to direct conversion paths (`convertSetOp`, `convertDirectSelect`, `convertInsertSelect`) because the planner has no outer-join concept.
- **Portals are fully materialized.** `executeMsg` runs the whole statement on first Execute and pages through stored rows afterwards; row limits do not stop execution early.
- **Transaction status comes from xact.** Statement boundaries call `statementBegin`/`statementEnd`/`statementError`, and `txStatus` maps `xact.Backend.statusByte()` to `I`/`T`/`E`.

See also: [5 Connection Handling and Wire Protocol](5-Connection-Handling-and-Wire-Protocol.md), [4 Query Lifecycle](4-Query-Lifecycle.md), [8 Semantic Analysis](8-Semantic-Analysis.md), [9 Query Planner](9-Query-Planner.md), [10 Executor](10-Executor.md), [14 Transactions](14-Transactions.md).

Sources:
- src/backend/tcop/dispatch.zig
- src/backend/tcop/query.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
