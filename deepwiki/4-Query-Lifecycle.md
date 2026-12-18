# Query Lifecycle

<details>
<summary>Relevant source files</summary>

- [`src/backend/tcop/dispatch.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/dispatch.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)
- [`src/backend/libpq/protocol.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/libpq/protocol.zig)
- [`src/backend/parser/parser.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/parser.zig)
- [`src/backend/parser/analyze.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/analyze.zig)
- [`src/backend/optimizer/planner.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/optimizer/planner.zig)
- [`src/backend/executor/executor.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/executor/executor.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)

</details>

This page follows one SQL statement end to end: from a framed frontend message on the socket, through the per-connection message loop (`Dispatcher` in `tcop/dispatch.zig`), into the coordinator `Session` in `tcop/query.zig`, which runs the raw parser (`parser.parseStmts`), parse analysis (`analyze.analyze`), the cost-based planner (`planner.planQuery`), conversion into an executor plan, and finally the Volcano executor (`executor.execute`) — all wrapped in the transaction statement protocol of `xact.Backend` (`statementBegin` / `statementEnd` / `statementError`). Results are encoded as wire messages into a `protocol.Buffer`, and the dispatcher appends `ReadyForQuery` with the transaction status byte. The design mirrors PostgreSQL's `tcop/postgres.c` (`exec_simple_query`, `exec_parse_message`, `exec_bind_message`, `exec_execute_message`). Each stage has its own page: [Connection Handling and Wire Protocol](5-Connection-Handling-and-Wire-Protocol.md), [Query Coordination](6-Query-Coordination.md), [Parser](7-Parser.md), [Semantic Analysis](8-Semantic-Analysis.md), [Query Planner](9-Query-Planner.md), [Executor](10-Executor.md) and [Transactions](14-Transactions.md).

## Responsibilities

- Decode frontend messages (`Q`, `P`, `B`, `D`, `E`, `S`, `H`, `C`, `X`, `d`, `c`, `f`, `p`) into a `protocol.FrontendMessage` via `src/backend/libpq/protocol.zig:parseFrontend`; malformed bodies become FATAL `08P01`.
- Run the simple-query cycle: parse a possibly multi-statement string, then analyze/plan/execute each statement in order, and emit `RowDescription` / `DataRow*` / `CommandComplete` (or `EmptyQueryResponse`), followed by exactly one `ReadyForQuery`.
- Run the extended-query cycle: `Parse` stores a named `Prepared` statement, `Bind` builds a named `Portal` with decoded parameters, `Execute` runs it (materializing rows so `max_rows` can suspend), `Sync` emits `ReadyForQuery`.
- Apply the extended-protocol error rule: after an error, discard every message until `Sync` (`Dispatcher.ignore_till_sync`).
- Route COPY FROM STDIN data (`CopyData` / `CopyDone` / `CopyFail`) to the session's COPY hooks while `Dispatcher.copy_state` is armed, including a draining mode after errors.
- Bracket every non-transaction-control statement with `xact.Backend.statementBegin` / `statementEnd` / `statementError`, so autocommit (implicit transactions), aborted blocks (`25P02`) and the `I`/`T`/`E` status byte all come from the transaction manager.
- Allocate an XID only for writes (`Session.ensureWriteXid` -> `Backend.ensureXid`) and take a fresh READ COMMITTED snapshot per statement (`Backend.getSnapshot`).
- Convert analyzer output into the planner's input (`PlanCtx.plannerQuery`) and planner output into executor plans (`ExecCtx.convertQuery` / `convertPlan`), bridging three expression dialects.
- Turn `elog` error records into `ErrorResponse`, and notices raised during execution into `NoticeResponse` (via the thread-local `notice_out` hook).

## Processing flow

### Simple query (`'Q'`)

```mermaid
sequenceDiagram
    participant C as "Client"
    participant D as "dispatch.zig Dispatcher"
    participant P as "protocol.zig"
    participant S as "query.zig Session"
    participant PR as "parser.zig"
    participant A as "analyze.zig"
    participant X as "xact.zig Backend"
    participant PL as "planner.zig"
    participant E as "executor.zig"
    C->>D: "Q message"
    D->>P: "parseFrontend()"
    P-->>D: "FrontendMessage.query"
    D->>S: "simpleQuery(sql, out)"
    S->>PR: "parseStmts(arena, sql_z)"
    PR-->>S: "ParseResult.stmts"
    S->>A: "analyze() via analyzeOne"
    A-->>S: "AnalyzeResult"
    S->>P: "writeRowDescription"
    S->>X: "statementBegin()"
    S->>PL: "planQuery() via convertQuery"
    PL-->>S: "plannodes.Plan"
    S->>X: "getSnapshot() in makeEnv"
    S->>E: "execute(env, plan, receiver)"
    E-->>S: "rows via ResultReceiver"
    S->>X: "statementEnd()"
    S->>P: "dataRow + commandComplete"
    S-->>D: "ExecOutcome.complete"
    D->>X: "txStatus via statusByte()"
    D->>P: "readyForQuery()"
    D->>C: "flush via Transport.writeBuffer"
```

Step by step, for each statement in the string:

1. `src/backend/tcop/dispatch.zig:Dispatcher.run` reads a `RawMessage` through `Transport.readMessage`; `Dispatcher.handle` calls `protocol.parseFrontend`.
2. For `.query`, the dispatcher calls `QueryExecutor.simpleQuery`, which `Session.queryExecutor` binds to `src/backend/tcop/query.zig:Session.simpleQuery`.
3. `simpleQuery` creates a per-query `ArenaAllocator`, copies the SQL to a NUL-terminated buffer and calls `src/backend/parser/parser.zig:parseStmts` (the flex/bison parser via the `simplepg_parse` C ABI). A syntax error becomes `syntaxError(err_info)`; an empty statement list writes `EmptyQueryResponse`.
4. `Session.runSimpleOne` analyzes the raw node (`Session.analyzeOne` -> `src/backend/parser/analyze.zig:analyze`, with catalog lookups through the `ProviderCtx` `CatalogProvider` adapter), derives the output `Field`s (`fieldsFor`) and writes `RowDescription` up front unless the statement is `COPY FROM`.
5. `Session.runAnalyzed` runs the statement inside the xact statement protocol, then `runInner` dispatches on the `AnalyzedStmt` tag (query, DDL, COPY, EXPLAIN, utility).
6. For a DML/SELECT query, `Session.runQuery` calls `ensureWriteXid` for non-SELECT, converts the analyzed `prim.Query` into an `executor.Plan` (`ExecCtx.convertQuery`, which calls `planner.planQuery` for planner-supported shapes), builds an `executor.Env` (`makeEnv`) and calls `src/backend/executor/executor.zig:execute` with a local `Receiver` that renders each output slot into text/binary cells.
7. Back in `runSimpleOne`, every rendered row is written as `DataRow` and the command tag (`SELECT n`, `INSERT 0 n`, `UPDATE n`, `DELETE n`, ...) as `CommandComplete`.
8. When all statements finish, the dispatcher appends `ReadyForQuery` using `txStatus` (which maps `Backend.statusByte()` to `protocol.TxStatus`) and flushes.

### Inside one statement: analysis to execution

```mermaid
flowchart TD
    RA["Session.runAnalyzed"] --> TC{"transaction_stmt?"}
    TC -->|"yes"| BCR["Backend.begin / commit / rollback"]
    TC -->|"no"| SB["Backend.statementBegin"]
    SB --> INV["db.acceptInvalidations"]
    INV --> RI["Session.runInner"]
    RI -->|"query"| RQ["Session.runQuery"]
    RI -->|"DDL"| DDL["execCreateTable / ddl.dropTable ..."]
    RI -->|"copy_stmt"| CP["Session.runCopy"]
    RI -->|"explain"| EX["Session.runExplain"]
    RI -->|"utility"| UT["Session.runUtility"]
    RQ --> CQ["ExecCtx.convertQuery"]
    CQ -->|"outer join SELECT"| DS["convertDirectSelect"]
    CQ -->|"INSERT ... SELECT"| IS["convertInsertSelect"]
    CQ -->|"otherwise"| PQ["PlanCtx.plannerQuery"]
    PQ --> PLQ["planner.planQuery"]
    PLQ --> CVP["ExecCtx.convertPlan"]
    CVP --> EXE["executor.execute"]
    DS --> EXE
    IS --> EXE
    EXE --> SE["Backend.statementEnd or statementError"]
```

`ExecCtx.convertQuery` picks one of several routes: set operations go to `convertSetOp`; a SELECT with an outer join and no aggregates/GROUP BY/HAVING bypasses the planner (the planner has a flat qual list and no outer-join concept) via `convertDirectSelect`; `INSERT ... SELECT` goes to `convertInsertSelect`; everything else is translated with `PlanCtx.plannerQuery`, planned by `planner.planQuery`, and converted with `convertPlan`. A SELECT whose converted output is not exactly the visible target list gets a `result` projection node on top, and a non-constant LIMIT/OFFSET the planner could not fold gets a `limit` wrapper. Any planner error other than `OutOfMemory` becomes `0A000` "query shape is not supported by the planner".

### Extended query (`P` / `B` / `D` / `E` / `S`)

```mermaid
sequenceDiagram
    participant C as "Client"
    participant D as "Dispatcher"
    participant S as "Session"
    participant X as "xact Backend"
    C->>D: "Parse"
    D->>S: "parseMsg"
    S->>X: "analyzeInStatement, statementBegin if idle"
    S-->>D: "Prepared stored in statements"
    D->>C: "ParseComplete"
    C->>D: "Bind"
    D->>S: "bindMsg, decodeParam per value"
    S-->>D: "Portal stored in portals"
    D->>C: "BindComplete"
    C->>D: "Describe portal"
    D->>S: "describePortal"
    S-->>C: "RowDescription or NoData"
    C->>D: "Execute max_rows"
    D->>S: "executeMsg"
    S->>X: "runAnalyzed on first Execute"
    S-->>C: "DataRow up to max_rows"
    S-->>C: "PortalSuspended or CommandComplete"
    C->>D: "Sync"
    D->>C: "ReadyForQuery with txStatus"
```

- `Session.parseMsg` parses the query, rejects more than one statement (`42601` "cannot insert multiple commands into a prepared statement") and an empty string, analyzes it with the client's declared parameter types, and stores a `Prepared` keyed by statement name (empty name = unnamed statement, replaced in place).
- `Session.analyzeInStatement` raises `25P02` when the backend is in the aborted state and, if the backend is idle, wraps analysis in its own `statementBegin`/`statementEnd` so catalog reads see a consistent view without committing an enclosing explicit block.
- `Session.bindMsg` checks the parameter count (`08P01` on mismatch when the statement has inferred types), decodes each parameter with `decodeParam` using the per-parameter or single shared format code, and stores a `Portal`.
- `Session.executeMsg` runs the statement only on the first Execute of a portal, copies the rendered rows into the portal's arena, then streams from `Portal.pos`. When `max_rows > 0` is reached it writes `PortalSuspended` and returns `.suspended`; otherwise it writes `CommandComplete`. The dispatcher writes nothing more until `Sync`.

## Key files

| file | role |
|------|------|
| `src/backend/tcop/dispatch.zig` | Message loop and protocol state machine: `Dispatcher.run`, `Dispatcher.handleOne`, `Dispatcher.handle`, `Dispatcher.extendedError`, `Dispatcher.handleCopy`; defines the `Transport` and `QueryExecutor` vtables and `ExecOutcome`. |
| `src/backend/tcop/query.zig` | The real `QueryExecutor`: `Session.simpleQuery`, `Session.parseMsg`, `Session.bindMsg`, `Session.executeMsg`, `Session.runAnalyzed`, `Session.runQuery`; analyzer-to-planner bridge `PlanCtx.plannerQuery`; planner-to-executor bridge `ExecCtx.convertQuery` / `ExecCtx.convertPlan`; `ProviderCtx` catalog adapter. |
| `src/backend/libpq/protocol.zig` | Pure codec: `parseFrontend`, `FrontendMessage`, `ParseMsg`, `BindMsg`, `TxStatus`, and encoders such as `dataRow`, `commandComplete`, `readyForQuery`, `errorResponse`, `portalSuspended`. |
| `src/backend/parser/parser.zig` | Raw parse entry point `parseStmts` over the bison grammar; `ParseResult`, `SyntaxErrorInfo`. |
| `src/backend/parser/analyze.zig` | `analyze` produces an `AnalyzedStmt` plus inferred `param_types`; `CatalogProvider` vtable for name resolution. |
| `src/backend/optimizer/planner.zig` | `planQuery` builds a `plannodes.Plan` from `planner.Query`; `explainPlan` renders EXPLAIN text; `CostParams`, `MAX_JOIN_RELS`. |
| `src/backend/executor/executor.zig` | `execute` drives an `ExecNode` tree in a pull loop and pushes rows to a `ResultReceiver`; `Env` carries snapshot, transaction context and params; `copyIn` / `copyOut` for COPY. |
| `src/backend/access/transam/xact.zig` | `Backend` transaction state machine: `statementBegin`, `statementEnd`, `statementError`, `begin`, `commit`, `rollback`, `ensureXid`, `getSnapshot`, `statusByte`. |

## Public API / entry points

From `src/backend/tcop/dispatch.zig`:

```zig
pub fn init(alloc: Allocator, transport: Transport, executor: QueryExecutor) Dispatcher
pub fn run(self: *Dispatcher) anyerror!void
pub fn handleOne(self: *Dispatcher, msg_type: u8, body: []const u8) anyerror!bool
pub fn close(self: *Dispatcher) void
```

`run` owns the read loop; `handleOne` feeds a single already-read message when the socket loop lives elsewhere (the comment names `tcop/backend.zig`'s Handler) and returns `true` once the session is over.

From `src/backend/tcop/query.zig`:

```zig
pub fn init(alloc: Allocator, db: *ca.Database, guc_session: *guc.Session) Session
pub fn queryExecutor(self: *Session) dispatch.QueryExecutor
```

Stage entry points called along the way:

```zig
// src/backend/parser/parser.zig
pub fn parseStmts(arena: std.mem.Allocator, sql: [:0]const u8, err_info: ?*SyntaxErrorInfo) ParseError!ParseResult
// src/backend/parser/analyze.zig
pub fn analyze(arena: Allocator, provider: CatalogProvider, stmt: *Node, param_types: ?[]const Oid) PgError!AnalyzeResult
// src/backend/optimizer/planner.zig
pub fn planQuery(alloc: std.mem.Allocator, query: *const Query, costs: CostParams) PlannerError!*Plan
// src/backend/executor/executor.zig
pub fn execute(env: *Env, plan: *const Plan, receiver: ?ResultReceiver) Error!u64
```

## Key data structures

### `QueryExecutor` — the dispatcher/coordinator seam

`src/backend/tcop/dispatch.zig:QueryExecutor` (line 70)

```zig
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

(Doc comments omitted.) `ctx` is the `*Session`. The contract: implementations write result messages into `out` but must never write `ReadyForQuery` — the dispatcher owns that. Partial output already in `out` is sent before an `ErrorResponse`. The COPY hooks are optional but required whenever `simpleQuery`/`execute` can return `.copy_in`. `terminate` runs once at session end; `Session.terminate` rolls back any open transaction.

### `ExecOutcome`

`src/backend/tcop/dispatch.zig:ExecOutcome` (line 58)

```zig
pub const ExecOutcome = enum {
    complete,
    copy_in,
    suspended,
};
```

`complete` means `CommandComplete` is already written; `copy_in` means `CopyInResponse` is already written and the dispatcher must now route COPY messages; `suspended` means an Execute stopped at its row limit after `PortalSuspended`.

### `Dispatcher`

`src/backend/tcop/dispatch.zig:Dispatcher` (line 123)

```zig
pub const Dispatcher = struct {
    alloc: Allocator,
    transport: Transport,
    executor: QueryExecutor,
    out: protocol.Buffer,
    /// Extended-protocol error recovery: discard until Sync.
    ignore_till_sync: bool = false,
    /// Inside COPY FROM STDIN started via simple query (ReadyForQuery is
    /// owed when COPY ends) vs via Execute (Sync is owed instead).
    copy_state: enum { none, simple, extended, draining_simple, draining_extended } = .none,
    /// Session is over (Terminate/EOF/FATAL).
    done: bool = false,
```

- `out` accumulates all backend messages between flushes; `flush` writes it through `Transport.writeBuffer` and clears it.
- `ignore_till_sync` and `copy_state` are the two protocol sub-states. `copy_state` takes precedence: while it is not `.none`, `handle` forwards every raw message to `handleCopy` without even decoding it.
- The `simple` vs `extended` split encodes what is owed when COPY ends: `ReadyForQuery` immediately (simple) or nothing until the client's `Sync` (extended). The `draining_*` variants discard `CopyData` after a COPY error until `CopyDone`/`CopyFail`.
- `done` stops the loop on `Terminate`, EOF, or any `error.Fatal`.

### `FrontendMessage`, `ParseMsg`, `BindMsg`

`src/backend/libpq/protocol.zig:FrontendMessage` (line 156)

```zig
pub const FrontendMessage = union(enum) {
    query: []const u8, // 'Q' simple query string
    parse: ParseMsg, // 'P'
    bind: BindMsg, // 'B'
    describe: struct { kind: DescribeKind, name: []const u8 }, // 'D'
    execute: struct { portal: []const u8, max_rows: i32 }, // 'E'
    sync, // 'S'
    flush, // 'H'
    close: struct { kind: CloseKind, name: []const u8 }, // 'C'
    terminate, // 'X'
    copy_data: []const u8, // 'd'
    copy_done, // 'c'
    copy_fail: []const u8, // 'f' error message
    password: []const u8, // 'p' PasswordMessage (also SASL/GSS responses)
```

`src/backend/libpq/protocol.zig:BindMsg` (line 142)

```zig
pub const BindMsg = struct {
    /// Portal name; empty = unnamed portal.
    portal: []const u8,
    /// Statement name; empty = unnamed statement.
    statement: []const u8,
    /// Per-parameter format codes (0 text, 1 binary). Allocated.
    param_formats: []const i16,
    /// Parameter values; null = SQL NULL. Allocated array, borrowed bytes.
    params: []const ?[]const u8,
    /// Result format codes: empty = all text, one = all columns,
    /// otherwise per-column. Allocated.
    result_formats: []const i16,
};
```

Strings and parameter bytes are borrowed from the raw body buffer; only the arrays are allocated and freed by `FrontendMessage.deinit`. Because the dispatcher frees the body after `handle` returns, the session must copy anything it keeps (it does: names are `dupe`d into the session allocator and parameters are decoded into `Datum`s in the portal arena).

### `Session`, `Prepared`, `Portal`

`src/backend/tcop/query.zig:Session` (line 1730)

```zig
pub const Session = struct {
    alloc: Allocator,
    db: *ca.Database,
    guc_session: *guc.Session,
    user_name: []const u8 = "postgres",
    statements: std.StringHashMapUnmanaged(*Prepared) = .empty,
    portals: std.StringHashMapUnmanaged(*Portal) = .empty,
    copy_state: ?*CopyState = null,
```

`src/backend/tcop/query.zig:Prepared` (line 1685) and `Portal` (line 1697)

```zig
const Prepared = struct {
    arena: std.heap.ArenaAllocator,
    stmt: analyze.AnalyzedStmt,
    param_types: []const Oid,
    fields: []const Field,
    tag: []const u8,
```

```zig
const Portal = struct {
    arena: std.heap.ArenaAllocator,
    statement_name: []u8,
    params: []const Datum,
    result_formats: []const i16,
    /// Materialized rendered rows after first Execute.
    rows: ?[]const []const ?[]const u8 = null,
    tag: []const u8 = "",
    pos: usize = 0,
    started_copy: bool = false,
```

- `db` is the per-backend catalog session; `db.backend` is the `xact.Backend` reached through `Session.backend()`.
- A `Prepared` keeps the analyzed tree (not a plan): planning happens anew at each first Execute. Its `arena` owns the parse and analysis trees.
- A `Portal` refers to its statement by `statement_name`, not by pointer, so `executeMsg` re-looks it up and reports `26000` if the statement was closed in between. `rows == null` marks a portal not yet executed; after the first Execute, `rows` and `tag` live in the portal arena and `pos` is the resume cursor.

### `AnalyzedStmt` and `AnalyzeResult`

`src/backend/parser/analyze.zig:AnalyzedStmt` (line 170)

```zig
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
```

```zig
pub const AnalyzeResult = struct {
    stmt: AnalyzedStmt,
    param_types: []const Oid,
};
```

The tag drives `Session.runInner`, `Session.tagFor` (command tags) and `Session.fieldsFor` (row description). `param_types` is indexed by `$n - 1` and becomes `Prepared.param_types` and the `ParameterDescription` sent for Describe statement.

### `executor.Env`

`src/backend/executor/executor.zig:Env` (line 382), main fields:

```zig
pub const Env = struct {
    alloc: std.mem.Allocator,
    heap: *heap.Heap,
    snapshot: *const Snapshot,
    txn: heap.TxnCtx,
    params: []const Datum = &.{},
    lock_wait: ?LockWait = null,
    xact_timestamp: i64 = 0,
    rows_affected: u64 = 0,
```

`Session.makeEnv` fills it per statement: `snapshot` from `Backend.getSnapshot()`, `txn` from `Backend.txnCtx()` (current XID and command id), `params` from the portal, and `lock_wait` pointing at `Session.waitXid` -> `Backend.waitForXact`, so a writer blocked on a row lock waits on the holding transaction. `rows_affected` is read back by `runQuery` to build `INSERT 0 n` / `UPDATE n` / `DELETE n`; for SELECT the tag uses the row count returned by `execute`.

### `xact.Backend` statement state

`src/backend/access/transam/xact.zig:TxnState` (line 290)

```zig
pub const TxnState = enum {
    idle, // TBLOCK_DEFAULT
    in_block, // TBLOCK_INPROGRESS (explicit or implicit)
    aborted, // TBLOCK_ABORT: error inside explicit block
};
```

`Backend.state` plus `Backend.implicit` decide what happens at statement boundaries: `statementBegin` turns `idle` into an implicit `in_block`; `statementEnd` increments the command counter, drops the snapshot and commits if `implicit`; `statementError` rolls back an implicit transaction or moves an explicit block to `aborted`. `statusByte` maps the three states to `'I'`, `'T'`, `'E'`.

## Internal structure

**Memory.** Every simple query gets one `ArenaAllocator` (`simpleQuery`) that holds the raw trees, analysis output, planner and executor structures and rendered rows; it is freed after the last statement, or handed to `CopyState.remaining_arena` if a COPY interrupts the batch. Extended protocol uses one arena per `Prepared`, one per `Portal`, and a short-lived arena per first Execute; rows are deep-copied into the portal arena so the execution arena can be freed immediately.

**Three expression dialects.** Analysis yields `primnodes` expressions; the planner consumes lossy `plannodes` expressions; the executor needs `executor.Expr` with slot-position Vars. `PlanCtx` records every created `plannodes` expression in `PlanCtx.back` (a pointer map back to its `primnodes` original), so `ExecCtx` always converts from the full analyzed tree, keeping CASE, COALESCE, SubLinks and casts intact. Executor Vars are resolved against a `Shape` (a list of `(varno, attno)` columns) of the node that evaluates them; join shapes concatenate left then right.

**Transaction control is special.** `runAnalyzed` routes `BEGIN`/`COMMIT`/`ROLLBACK` directly to `Backend.begin`/`commit`/`rollback` and skips `statementBegin`, because COMMIT and ROLLBACK must be legal in the aborted state. `COMMIT` of an aborted block returns `.rolled_back`, and the command tag becomes `ROLLBACK`.

**Relcache invalidations** are accepted at every statement start (`db.acceptInvalidations()` in `runAnalyzed` and `analyzeInStatement`), so DDL committed by another backend is visible to the next statement's catalog lookups.

**Notices.** While a statement runs, `elog.notice_handler` is set to `noticeHook`, which appends `NoticeResponse` to the thread-local `notice_out` buffer; both are cleared afterwards. Warnings such as "there is already a transaction in progress" reach the client this way.

**COPY FROM STDIN.** `runCopy` arms `Session.copy_state` and returns `copy_in = true` without calling `statementEnd`. The dispatcher sets its own `copy_state` and forwards `CopyData` to `Session.copyData`. `CopyDone` / `CopyFail` call `finishCopyIn`, which runs `executor.copyIn` over the buffered lines, then calls `statementEnd` (or `statementError`), writes `COPY n`, and finally runs any statements left in the simple-query batch via `runSimpleOne`.

```mermaid
flowchart LR
    Q["simpleQuery or executeMsg"] --> RC["runCopy arms Session.copy_state"]
    RC --> DS["Dispatcher.copy_state = simple or extended"]
    DS --> CD["handleCopy: CopyData to copyData hook"]
    CD --> FIN["CopyDone or CopyFail"]
    FIN --> FC["Session.finishCopyIn"]
    FC --> CI["executor.copyIn"]
    CI --> SEND["Backend.statementEnd, CommandComplete COPY n"]
    SEND --> REM["runSimpleOne for remaining statements"]
    REM --> RFQ["ReadyForQuery if simple"]
```

## Edge cases and invariants

- **Exactly one `ReadyForQuery` per simple query**, even with many statements or an error midway. On error, `simpleQuery` frees the arena and returns; earlier statements' results stay in `out` and are sent ahead of the `ErrorResponse`, then `ReadyForQuery`. Later statements in the same string are not run.
- **Autocommit per statement.** In a multi-statement simple query outside `BEGIN`, each statement is its own implicit transaction: `statementBegin` opens it and `statementEnd` commits it, so a failure in statement 3 does not undo statements 1 and 2.
- **Aborted blocks.** Inside a failed explicit block, `statementBegin` raises `25P02` ("current transaction is aborted, commands ignored until end of transaction block"); `analyzeInStatement` raises the same at Parse time. Only `COMMIT`/`ROLLBACK` get through, and `txStatus` reports `E`.
- **Extended-protocol errors** (`Dispatcher.extendedError`) send `ErrorResponse`, set `ignore_till_sync`, and discard everything until `Sync`, which then sends `ReadyForQuery`. `Terminate` is still honored while discarding.
- **FATAL errors** (`error.Fatal`) and malformed frontend messages (`fatalProtocol`, SQLSTATE `08P01`) flush the error and set `done`, ending the session. `COPY` messages outside COPY IN and an unexpected `PasswordMessage` are reported as recoverable `08P01` errors instead.
- **COPY error handling** follows the documented PostgreSQL behavior: an error in a `CopyData` hook is reported immediately, then the rest of the stream is drained until `CopyDone`/`CopyFail`. `CopyFail` becomes `57014` "COPY from stdin failed: ...". In the extended case the dispatcher additionally sets `ignore_till_sync`.
- **OOM without an error record** is converted to SQLSTATE `53200` by `Dispatcher.sendError` (`elog.noteOutOfMemory`).
- **Non-PgError failures** from storage, xact or DDL code are mapped by `query.zig:mapAny` to SQLSTATE `58030` (`io_error`) "storage error: ..." so the protocol always sees a `PgError`.
- **XIDs are lazy.** Only writes (`runQuery` for non-SELECT, DDL, TRUNCATE, COPY FROM) call `ensureWriteXid`; read-only statements never consume an XID but still pin the xmin horizon through their snapshot. `ensureXid` fails with "database is not accepting commands to avoid wraparound data loss" at the wraparound stop limit.
- **Isolation.** Only READ COMMITTED exists: `Backend.begin` rejects any other isolation level with `0A000`, and savepoints are rejected (`Backend.savepoint`).
- **Portal suspension is materialized.** The first Execute runs the full statement and renders all rows; later Executes only page through `Portal.rows`. Effects of a suspended UPDATE/DELETE ... RETURNING are therefore fully applied on the first Execute.
- **Prepared statements are re-planned.** `Prepared` stores only the analyzed tree; `runAnalyzed` plans it on each first Execute of a new portal.
- **Planner limits.** `planner.planQuery` returns `TooManyRelations` above 64 range-table entries and uses DP join search only up to `MAX_JOIN_RELS = 10` relations (greedy beyond). EXPLAIN supports only query statements (`runExplain`).
- **Closing a missing name is not an error** (`closeStatement`, `closePortal`), matching the `QueryExecutor` contract; Describe/Execute of a missing name raise `26000` (statement) or `34000` (portal).
- **Session end.** `Dispatcher.close` calls `terminate` once (it nulls the hook afterwards), and `Session.terminate` rolls back any open transaction.

Sources:
- src/backend/tcop/dispatch.zig
- src/backend/tcop/query.zig
- src/backend/libpq/protocol.zig
- src/backend/parser/parser.zig
- src/backend/parser/analyze.zig
- src/backend/optimizer/planner.zig
- src/backend/executor/executor.zig
- src/backend/access/transam/xact.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
