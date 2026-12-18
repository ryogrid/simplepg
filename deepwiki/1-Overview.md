# Overview

<details>
<summary>Relevant source files</summary>

- [`build.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/build.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)
- [`src/backend/postmaster/postmaster.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/postmaster.zig)
- [`src/backend/tcop/backend.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/backend.zig)
- [`src/backend/tcop/dispatch.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/dispatch.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)
- [`src/backend/parser/parser.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/parser.zig)
- [`src/backend/parser/analyze.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/analyze.zig)
- [`src/backend/optimizer/planner.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/optimizer/planner.zig)
- [`src/backend/executor/executor.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/executor/executor.zig)
- [`src/backend/access/heap/heapam.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/heap/heapam.zig)
- [`src/backend/access/nbtree/nbtree.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/nbtree/nbtree.zig)
- [`src/backend/access/transam/xlog.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xlog.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/backend/catalog/catalog_access.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/catalog/catalog_access.zig)
- [`src/backend/storage/buffer/bufmgr.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/storage/buffer/bufmgr.zig)

</details>

simplepg is a port of the PostgreSQL 19.0 server core to Zig. It builds into one executable, `simplepg` (`build.zig:build`), that runs as a **single multithreaded process**: where PostgreSQL forks a backend process per connection, `Postmaster.acceptOne` in `src/backend/postmaster/postmaster.zig` spawns a thread that runs `tcop/backend.zig:serve`. The SQL grammar is the flex/bison pair `src/backend/parser/scan.l` / `gram.y`, compiled as C and linked into the Zig executable. The rest (parse analysis, planner, executor, heap and B-tree access methods, buffer manager, WAL, transactions, catalog) is Zig. The module headers note that the on-disk page, tuple and WAL formats were checked against the PostgreSQL REL_19_0 headers (see the header comments of `heapam.zig`, `nbtree.zig`, `xlog.zig` and `bufmgr.zig`).

Control enters in `src/main.zig:main`. It either creates a cluster (`--initdb`, `runInitdb`) or opens an existing one with `catalog_access.openCluster`, which runs crash recovery. Then it starts the checkpointer/bgwriter/walwriter threads and the autovacuum-lite worker, and finally the postmaster accept loop. Client SQL comes in over the PostgreSQL wire protocol (TCP or Unix socket). Each statement goes through parse → analyze → plan → execute. Results go back to the client as protocol messages, and changes reach disk through the buffer pool and the WAL.

## Components

- [2 Build System](2-Build-System.md): `build.zig` runs bison/flex (or uses the committed `src/backend/parser/generated/` sources with `-Dparser-gen=false`) and links the C parser into the Zig executable.
- [3 Server Entry Point and Startup](3-Server-Entry-Point-and-Startup.md): `src/main.zig` handles options, initdb, cluster open, and starting the background threads and the postmaster.
- [4 Query Lifecycle](4-Query-Lifecycle.md): the end-to-end path of one SQL statement through the system.
- [5 Connection Handling and Wire Protocol](5-Connection-Handling-and-Wire-Protocol.md): `postmaster.zig`, `tcop/backend.zig`, `tcop/dispatch.zig` and `libpq/`, covering accept, startup, and the simple, extended and COPY protocol state machines.
- [6 Query Coordination](6-Query-Coordination.md): `tcop/query.zig`, the real `QueryExecutor`, which bridges the parser, analyzer, planner and executor and wraps each statement in the xact statement protocol.
- [7 Parser](7-Parser.md): `parser/parser.zig:parseStmts` and the flex/bison grammar that produces raw `parsenodes` trees.
- [8 Semantic Analysis](8-Semantic-Analysis.md): `parser/analyze.zig:analyze` turns raw trees into typed `primnodes.Query` or resolved DDL.
- [9 Query Planner](9-Query-Planner.md): `optimizer/planner.zig:planQuery`, a cost-based planner that produces `plannodes.Plan`.
- [10 Executor](10-Executor.md): `executor/executor.zig`, a Volcano pull executor that also handles expression evaluation and COPY.
- [11 Storage Layer](11-Storage-Layer.md): `storage/buffer/bufmgr.zig`, `storage/smgr`, `storage/page`: the shared buffer pool, relation files and page layout.
- [12 Heap Access Method](12-Heap-Access-Method.md): `access/heap/heapam.zig`: tuples, MVCC visibility, insert/update/delete, HOT and pruning.
- [13 B-Tree Indexes](13-B-Tree-Indexes.md): `access/nbtree/nbtree.zig`: Lehman-Yao B-tree insert, scan and bulk build.
- [14 Transactions](14-Transactions.md): `access/transam/xact.zig`, `xid.zig`, `clog.zig`: XIDs, snapshots, commit and abort.
- [15 Write-Ahead Log and Recovery](15-Write-Ahead-Log-and-Recovery.md): `access/transam/xlog.zig` and `redo.zig`: WAL records, flush and crash recovery.
- [16 Catalog](16-Catalog.md): `catalog/catalog_access.zig`, `catalog.zig`, `bootstrap.zig`: system catalogs, the relcache and OID allocation.
- [17 DDL Commands](17-DDL-Commands.md): `commands/ddl.zig`: CREATE/DROP TABLE, CREATE INDEX, TRUNCATE, VACUUM and related commands.
- [18 Background Workers](18-Background-Workers.md): `postmaster/checkpointer.zig` and `autovacuum.zig`.
- [19 Runtime Infrastructure](19-Runtime-Infrastructure.md): `utils/`: elog errors, GUCs, datums and types, memory contexts.
- [20 Concurrency and Threading Model](20-Concurrency-and-Threading-Model.md): threads, locks and shared state in one process.
- [21 Glossary](21-Glossary.md): terms used across the wiki.

## Subsystem diagram

```mermaid
flowchart TD
    Client["psql / pgbench client"] -->|"wire protocol"| PM["postmaster.zig: Postmaster"]
    Main["main.zig: main"] -->|"openCluster"| CA["catalog_access.zig"]
    Main -->|"start"| BG["checkpointer.zig / autovacuum.zig"]
    Main -->|"run"| PM
    PM -->|"thread per connection"| BE["tcop/backend.zig: serve"]
    BE -->|"handleMessage"| DSP["tcop/dispatch.zig: Dispatcher"]
    DSP -->|"QueryExecutor vtable"| QRY["tcop/query.zig: Session"]
    QRY -->|"parseStmts"| PAR["parser/parser.zig + gram.y/scan.l"]
    QRY -->|"analyze"| AN["parser/analyze.zig"]
    AN -->|"CatalogProvider"| CA
    QRY -->|"planQuery"| PL["optimizer/planner.zig"]
    QRY -->|"execute"| EX["executor/executor.zig"]
    QRY -->|"DDL"| DDL["commands/ddl.zig"]
    QRY -->|"statementBegin/End"| XACT["access/transam/xact.zig"]
    EX --> HEAP["access/heap/heapam.zig"]
    EX --> BT["access/nbtree/nbtree.zig"]
    HEAP --> BUF["storage/buffer/bufmgr.zig"]
    BT --> BUF
    HEAP -->|"WAL records"| WAL["access/transam/xlog.zig"]
    BT -->|"WAL records"| WAL
```

`checkpointer.zig` reaches the buffer pool and WAL through the hook table that `main.zig:CheckpointHooks` builds (`flushAllBuffers`, `flushOneBuffer`, `clog.truncate`).

## Data flow

1. **Startup.** `src/main.zig:main` parses `-D/-p/-k/-c`. It calls `catalog_access.openCluster`, which is `xact.Shared.init`; that runs `redo.recover` when `run_recovery` is set and then builds the buffer pool, WAL writer, CLOG, heap and proc array. `main` then starts `Checkpointer` and `Autovacuum` and builds `Postmaster.initFromGuc` with a `backend_mod.Handler` whose callbacks are `handleMessage` and `onClose`.
2. **Accept.** `Postmaster.run` → `acceptLoop` polls the listen sockets. `acceptOne` takes a registry slot, whose index plus 1 becomes the synthetic PID, and spawns `backendThreadMain`, which calls `backend_mod.serve`.
3. **Per-connection state.** For the first message after startup, `main.zig:connState` opens a `catalog_access.Database` for the requested database and creates a `query.Session` and a `dispatch.Dispatcher` wired to `Session.queryExecutor()`. Every frontend message then goes through `Dispatcher.handleOne`.
4. **Simple query.** The dispatcher calls `QueryExecutor.simpleQuery`, which is `query.zig:Session.simpleQuery`. That function runs `parser.parseStmts` in a per-query arena, then `runSimpleOne` for each statement, which calls `analyzeOne` (`analyze.analyze`) and then `runAnalyzed`.
5. **Transaction wrap.** `runAnalyzed` handles BEGIN/COMMIT/ROLLBACK directly. Every other statement runs between `xact.Backend.statementBegin` and `statementEnd`, or `statementError` on failure.
6. **Plan and execute.** For a `primnodes.Query`, `ExecCtx.convertQuery` calls `planner.planQuery` and converts the `plannodes.Plan` into an `executor.Plan`. `executor.execute` then pulls `Slot`s from the root node and passes each one to a receiver that renders it as a DataRow. Utility statements go to `commands/ddl.zig` instead.
7. **Storage.** Executor scan and modify nodes call `heapam.zig` (`heapBeginScan`, `heapInsert`, `heapUpdate`, `heapDelete`) and `nbtree.zig` (`btinsert`, `btbeginscan`). These read and modify pages through `bufmgr.BufferPool.readBuffer` and emit WAL with `xlog.WalWriter.insert`.
8. **Reply.** The session writes RowDescription, DataRow and CommandComplete into the `protocol.Buffer`. The dispatcher adds ReadyForQuery with `txStatus` and flushes through `ConnState.writeBuffer`.

```mermaid
sequenceDiagram
    participant C as Client
    participant D as "dispatch.Dispatcher"
    participant S as "query.Session"
    participant P as "parser + analyze"
    participant PL as "planner"
    participant E as "executor"
    C->>D: Query message
    D->>S: simpleQuery
    S->>P: parseStmts then analyze
    P-->>S: AnalyzedStmt
    S->>PL: planQuery
    PL-->>S: plannodes.Plan
    S->>E: execute with Receiver
    E-->>S: Slot per row
    S-->>D: RowDescription, DataRow, CommandComplete
    D-->>C: results plus ReadyForQuery
```

## Shared data types

The protocol layer and the SQL engine are connected only by the `QueryExecutor` vtable (`src/backend/tcop/dispatch.zig:QueryExecutor`, line 70), shown here without its doc comments:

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

The implementation writes result messages into `out` but never ReadyForQuery; the dispatcher adds that, using `txStatus`. `ExecOutcome` (`complete`, `copy_in`, `suspended`) tells the dispatcher whether to switch into COPY-in routing.

After analysis, every statement is one of the variants of `src/backend/parser/analyze.zig:AnalyzedStmt` (line 170):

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

`query` goes to the planner and executor. The DDL variants go to `commands/ddl.zig`. `utility` carries raw nodes such as `transaction_stmt`, which `runAnalyzed` handles itself.

Cluster-wide state is `catalog_access.Cluster`, an alias for `src/backend/access/transam/xact.zig:Shared` (line 110):

```zig
pub const Shared = struct {
    alloc: Allocator,
    data_dir: []u8,
    control: control.ControlFileData,
    smgr: smgr_mod.StorageManager,
    pool: bufmgr.BufferPool,
    wal: *xlog.WalWriter,
    clog: clog_mod.Clog,
    heap: heapam.Heap,
    xid_gen: xid_mod.XidGen,
    proc_array: xid_mod.ProcArray,
    inval: relcache.SharedInvalidationQueue,
    synchronous_commit: bool,
    deadlock_timeout_ms: u64,

    /// OID counter (varsup.c ShmemVariableCache.nextOid). Allocation
    /// itself lives in catalog_access.allocateOid, which WAL-logs
    /// XLOG_NEXTOID under oid_lock.
    oid_lock: lwlock.Mutex = .{},
    next_oid: Oid,

    /// Waits-for graph for row-lock waits (deadlock.c reduced):
    /// wait_edges[slot] = XID that backend slot waits for, or Invalid.
    /// wait_gen is bumped (and futex-woken) at every transaction end.
    wait_lock: lwlock.Mutex = .{},
    wait_edges: []TransactionId,
    wait_gen: std.atomic.Value(u32) = .init(0),
```

This struct is the in-process stand-in for PostgreSQL's shared memory: `pool` holds the shared buffers, `wal` the WAL insert/flush state, `clog` the commit status, `proc_array` the running transactions used for snapshots, and `inval` the catalog-invalidation queue. Each session holds a `catalog_access.Database`, which contains its own `xact.Backend` (transaction state) and relcache and points back to this `Shared`.

Executor rows travel as `src/backend/executor/executor.zig:Slot` (line 317):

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

## Key design decisions

- **Threads, not processes.** Connections are threads managed by `Postmaster`. Shared memory becomes heap-allocated structs reached through `xact.Shared`, and `max_connections` sizes the slot registry (`postmaster.zig:Postmaster.init`).
- **Vtable seams.** `dispatch.Transport`, `dispatch.QueryExecutor`, `analyze.CatalogProvider`, `bufmgr.WalFlushHook` and `checkpointer_mod.Hooks` separate the layers, so each layer can run against a fake implementation.
- **Three expression dialects.** `primnodes` (analyzer output), `plannodes` (the planner's lossy projection) and `executor.Expr` are separate types. `query.zig` keeps a pointer map from each plannodes Expr back to its primnodes original, so the executor tree is always built from the full analyzed expression (see the `query.zig` header comment).
- **Per-query arenas.** Parse trees, analyzed trees, plans and executor state are allocated in a single arena that is freed when the statement finishes (`Session.simpleQuery`, `executor.Env.alloc`).
- **WAL before data.** `bufmgr.WalFlushHook` flushes WAL up to a page's `pd_lsn` before that page is written. `heapam.Heap.needsBackup` adds a full-page image on the first change to a page after a checkpoint's redo point.
- **C parser, Zig nodes.** Bison actions build Zig-owned `parsenodes` through C ABI constructors (`parser.zig` header). With `-Dparser-gen=false`, the build uses the committed generated parser sources instead of running flex and bison.

Sources:
- build.zig
- src/main.zig
- src/backend/postmaster/postmaster.zig
- src/backend/tcop/backend.zig
- src/backend/tcop/dispatch.zig
- src/backend/tcop/query.zig
- src/backend/parser/parser.zig
- src/backend/parser/analyze.zig
- src/backend/optimizer/planner.zig
- src/backend/executor/executor.zig
- src/backend/access/heap/heapam.zig
- src/backend/access/nbtree/nbtree.zig
- src/backend/access/transam/xlog.zig
- src/backend/access/transam/xact.zig
- src/backend/catalog/catalog_access.zig
- src/backend/storage/buffer/bufmgr.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
