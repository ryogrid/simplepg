# Server Entry Point and Startup

<details>
<summary>Relevant source files</summary>

- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)
- [`src/backend/postmaster/postmaster.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/postmaster.zig)
- [`src/backend/postmaster/checkpointer.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/checkpointer.zig)
- [`src/backend/postmaster/autovacuum.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/autovacuum.zig)
- [`src/backend/catalog/bootstrap.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/catalog/bootstrap.zig)
- [`src/backend/catalog/catalog_access.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/catalog/catalog_access.zig)
- [`src/backend/access/transam/redo.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/redo.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/backend/utils/misc/guc.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/misc/guc.zig)
- [`src/backend/commands/ddl.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/commands/ddl.zig)
- [`src/backend/tcop/backend.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/backend.zig)

</details>

`src/main.zig` is the single executable entry point of simplepg, a threaded port of PostgreSQL 19.0's `main.c` / `postmaster.c` dispatch. It has two modes. `simplepg --initdb -D DIR [--force]` builds a brand-new cluster from compiled-in catalog data (`bootstrap.initdb`) and exits. The default mode parses `-D/-p/-k/-c` into the shared GUC table, self-checks the parser, opens the cluster (which runs crash recovery through `redo.recover`), starts the checkpointer, background writer and WAL writer threads, starts the autovacuum-lite thread on the `postgres` database, and finally hands control to `Postmaster.run`, which accepts connections and spawns one backend thread per client until SIGINT/SIGTERM. Where PostgreSQL forks processes, every one of these actors is a thread inside one process (see [Concurrency and Threading Model](20-Concurrency-and-Threading-Model.md)).

## Responsibilities

- Parse the command line: `--initdb`, `-D`, `-p`, `-k`, `-c name=value`, `--help/-h/-?`, `--version/-V` (`src/main.zig:main`).
- Seed the process-wide GUC table (`guc.Shared`) with boot values and command-line overrides; force `unix_socket_directories=/tmp` as the server default.
- Create a cluster on `--initdb`: directory layout, `PG_VERSION`, `postgresql.conf`, catalog relation files, `catalog.map`, the first WAL segment with a shutdown checkpoint, and `global/pg_control` (`bootstrap.initdb` plus `main.zig:InitdbStorage`).
- Refuse to start without `-D` or on a directory lacking `global/pg_control`, with a hint to run `--initdb`.
- Open the cluster via `catalog_access.openCluster`, which calls `xact.Shared.init`, which runs `redo.recover` before building the buffer pool, WAL writer, CLOG and proc array.
- Start `checkpointer.Checkpointer` (three threads) with `CheckpointHooks` that bind it to the open cluster; failure is fatal.
- Start `autovacuum.Autovacuum` on a dedicated `Database` session for `postgres`; failure is logged and non-fatal.
- Build the postmaster from GUCs (`Postmaster.initFromGuc`), bind TCP and Unix listeners, print the listening banner, and block in `Postmaster.run`.
- Bridge each backend connection to the query stack through `backend_mod.Handler` callbacks (`handleMessage`, `onClose`) that lazily create a per-connection `ConnState` (see [Connection Handling and Wire Protocol](5-Connection-Handling-and-Wire-Protocol.md)).
- On shutdown, tear everything down in reverse order through `defer`s.

## Processing flow

### Startup sequence in `main`

```mermaid
flowchart TD
    A["main.zig: main()"] --> B{"argv0 == --initdb ?"}
    B -->|"yes"| C["main.zig: runInitdb()"]
    C --> D["bootstrap.zig: runInitdbCli()"]
    D --> E["bootstrap.zig: initdb()"]
    E --> F["InitdbStorage: writeRelationFile / writeInitialCheckpoint"]
    F --> G["exit: cluster initialized"]
    B -->|"no"| H["guc.Shared.init + applyConfigValue"]
    H --> I["parser.parse SELECT 1 self-check"]
    I --> J["access global/pg_control"]
    J --> K["catalog_access.openCluster()"]
    K --> L["xact.Shared.init()"]
    L --> M["redo.zig: recover()"]
    M --> N["Checkpointer.init + start()"]
    N --> O["Database.open postgres + Autovacuum.start()"]
    O --> P["Postmaster.initFromGuc()"]
    P --> Q["Postmaster.run()"]
    Q --> R["defers: autovacuum, checkpointer, cluster deinit"]
```

The ordering matters: recovery (`M`) completes and pg_control is rewritten as `in_production` before any background thread or listener exists, so recovery runs strictly single-threaded, as the header of `redo.zig` requires ("recovery runs single-threaded before backends/buffer manager start, so no buffer pins are needed").

### Crash recovery inside `openCluster`

`catalog_access.openCluster` is a one-line wrapper over `xact.Shared.init`. With the default `ClusterOptions.run_recovery = true`, `Shared.init` calls `redo.recover` and seeds next XID, next OID and the WAL writer's start position from the returned `Result`.

```mermaid
flowchart TD
    A["redo.recover()"] --> B["control.readControlFile()"]
    B --> C{"state == shutdowned ?"}
    C -->|"no"| D["write state in_crash_recovery"]
    C -->|"yes"| E["xlog.Reader.init at checkPointCopy.redo"]
    D --> E
    E --> F["reader.next() loop"]
    F --> G["dispatch(): applyImages + rmgr redo"]
    G --> F
    F -->|"end of WAL"| H["cache.flushAll + clog.checkpointFlush"]
    H --> I["compute next_xid, clog.extend, clog.truncate"]
    I --> J{"needed = not shutdowned or saw_non_xlog"}
    J -->|"true"| K["insert XLOG_CHECKPOINT_ONLINE, flush"]
    K --> L["pg_control: check_point, state in_production"]
    J -->|"false"| M["pg_control: state in_production only"]
    L --> N["return Result"]
    M --> N
```

`dispatch` (in `redo.zig`) records the highest XID and OID seen, applies full-page images, then switches on `rec.rmid` to `xlogRedo`, `xactRedo`, `smgrRedo`, `clogRedo`, `dbaseRedo`, `relmapRedo`, `heapRedo`, `heap2Redo` or `btreeRedo`; any other resource manager returns `error.UnsupportedRedoRecord`. Details live in [Write-Ahead Log and Recovery](15-Write-Ahead-Log-and-Recovery.md).

### Connection admission and per-connection bridge

```mermaid
sequenceDiagram
    participant PM as Postmaster.acceptLoop
    participant TH as backendThreadMain
    participant SV as backend.serve
    participant MH as main.handleMessage
    participant CS as main.connState
    participant DB as Database.open
    participant DP as Dispatcher.handleOne
    PM->>PM: poll listen fds + wakeup eventfd, 1000 ms
    PM->>PM: reapFinished
    PM->>PM: acceptOne - accept4, TCP_NODELAY, pick free slot
    PM->>TH: std.Thread.spawn with ThreadArg
    TH->>SV: serve with handler and dispatchCancel
    SV->>MH: handle_message with msg_type and payload
    MH->>CS: first message only
    CS->>DB: open on backend.database_name
    DB-->>CS: Database session
    CS-->>MH: ConnState with Session + Dispatcher
    MH->>DP: handleOne with msg_type and payload
    DP-->>MH: done flag
    MH-->>SV: continue_session or terminate
    SV->>MH: on_close callback onClose
    TH->>PM: mark slot done under mutex
```

If `connState` fails (unknown database, too many clients), `handleMessage` sends the pending error (or a generic FATAL `could not open database`) and returns `.terminate`, mirroring PostgreSQL's `InitPostgres` FATAL.

### Checkpointer request loop

```mermaid
flowchart TD
    A["checkpointerMain()"] --> B{"pending_requests > 0 ?"}
    B -->|"yes"| C["createCheckPoint(pending_kind)"]
    B -->|"no"| D{"checkpoint_timeout elapsed ?"}
    D -->|"yes and WAL advanced"| C
    D -->|"no"| E["sleepMs 100"]
    C --> F["hooks.flush_buffers = flushAllBuffers"]
    F --> G["hooks.sync_files = fsyncDir on 5 dirs"]
    G --> H["hooks.fill_checkpoint"]
    H --> I["insert checkpoint record + wal.flush"]
    I --> J["control.writeControlFile"]
    J --> K["wal.truncateSegmentsBefore(redo)"]
    K --> L["hooks.truncate_slru = clog.truncate"]
    L --> M["completed += 1, broadcast"]
    M --> A
    E --> A
```

## Key files

| file | role |
|---|---|
| `src/main.zig:main` | Argument parsing, GUC seeding, cluster open, thread startup, postmaster run |
| `src/main.zig:InitdbStorage` | `bootstrap.Storage` implementation over `smgr`, `xlog` and `control` for `--initdb` |
| `src/main.zig:CheckpointHooks` | Binds `checkpointer.Hooks` to `catalog_access.Cluster` (buffer flush, fsync, CheckPoint fields, CLOG truncation, bgwriter writes) |
| `src/main.zig:ConnState` / `handleMessage` / `onClose` | Per-connection bridge from `tcop/backend.zig` to `Database` + `query.Session` + `dispatch.Dispatcher` |
| `src/backend/postmaster/postmaster.zig:Postmaster` | Listeners, accept loop, backend registry, cancel dispatch, shutdown |
| `src/backend/postmaster/checkpointer.zig:Checkpointer` | Checkpointer, bgwriter and walwriter threads; `createCheckPoint` |
| `src/backend/postmaster/autovacuum.zig:Autovacuum` | Single autovacuum-lite worker thread with threshold policy |
| `src/backend/catalog/bootstrap.zig:initdb` | Cluster directory layout and catalog relation files from compiled-in rows |
| `src/backend/catalog/catalog_access.zig:openCluster` | Opens a cluster (`xact.Shared.init`, which runs recovery) |
| `src/backend/catalog/catalog_access.zig:Database` | One backend session bound to a database (used per connection and by autovacuum) |
| `src/backend/access/transam/redo.zig:recover` | Crash recovery: WAL replay and end-of-recovery checkpoint |
| `src/backend/utils/misc/guc.zig:Shared` | Process-wide GUC values written by the command line |

## Public API / entry points

```zig
// src/main.zig
pub fn main(init: std.process.Init) !void
pub const version_string = "simplepg 19.0-compatible development build";

// src/backend/catalog/bootstrap.zig
pub fn initdb(alloc: std.mem.Allocator, options: Options, storage: Storage) !void
pub fn runInitdbCli(alloc: std.mem.Allocator, args: []const []const u8, storage: Storage) !void

// src/backend/catalog/catalog_access.zig
pub fn openCluster(alloc: Allocator, options: ClusterOptions) !*Cluster
pub fn open(cluster: *Cluster, alloc: Allocator, db_name: []const u8) !*Database   // Database.open

// src/backend/access/transam/redo.zig
pub fn recover(alloc: Allocator, options: Options) !Result

// src/backend/postmaster/postmaster.zig  (methods of Postmaster)
pub fn initFromGuc(allocator: std.mem.Allocator, shared_guc: *guc.Shared, handler: backend_mod.Handler) Error!Postmaster
pub fn init(allocator: std.mem.Allocator, shared_guc: *guc.Shared, handler: backend_mod.Handler, config: Config) Error!Postmaster
pub fn run(self: *Postmaster) void
pub fn requestShutdown(self: *Postmaster) void
pub fn requestCancel(self: *Postmaster, pid: i32, key: i32) bool
pub fn activeBackends(self: *Postmaster) usize

// src/backend/postmaster/checkpointer.zig  (methods of Checkpointer)
pub fn init(allocator: Allocator, wal: *xlog.WalWriter, hooks: Hooks, options: CheckpointerOptions, control_data: control.ControlFileData) !*Checkpointer
pub fn start(self: *Checkpointer) !void
pub fn createCheckPoint(self: *Checkpointer, kind: CheckpointKind) !CheckpointResult
pub fn requestCheckpoint(self: *Checkpointer, kind: CheckpointKind, wait: bool) void
pub fn notifyWalInserted(self: *Checkpointer, end_lsn: xlog.XLogRecPtr) void
pub fn updateState(self: *Checkpointer, state: control.DBState) !void

// src/backend/postmaster/autovacuum.zig
pub fn needsVacuum(stats: RelStats, options: Options) bool
pub fn needsAnalyze(stats: RelStats, options: Options) bool
pub fn runCycle(self: *Autovacuum) u64       // Autovacuum method
pub fn wake(self: *Autovacuum) void           // Autovacuum method

// src/backend/utils/misc/guc.zig
pub fn applyConfigValue(self: *Shared, name: []const u8, text: []const u8, starting: bool) ParseError!void
pub fn applyConfigText(shared: *Shared, text: []const u8, starting: bool, err_out: ?*ConfigError) ParseError!void
```

Command-line usage, verbatim from `src/main.zig`:

```text
Usage: simplepg [OPTION]...

Options:
  -D DIR         data directory of an existing cluster (required)
  -p PORT        TCP port to listen on (default 5432)
  -k DIR         Unix-domain socket directory (default /tmp, "" disables)
  -c name=value  set a configuration parameter
  --initdb -D DIR  create a new database cluster in DIR, then exit
  --help         show this help, then exit
  --version      output version information, then exit
```

`--initdb` is only recognized as the first argument. `runInitdbCli` additionally accepts `--pgdata=DIR` and `--force`, and silently ignores unknown arguments.

## Key data structures

### `ConnState` and `ServerState` — `src/main.zig:57`

```zig
const ConnState = struct {
    backend: *backend_mod.Backend,
    db: *catalog_access.Database,
    session: query_mod.Session,
    dispatcher: dispatch.Dispatcher,

    fn transport(self: *ConnState) dispatch.Transport {
        return .{ .ctx = self, .readMessage = readMessage, .writeBuffer = writeBuffer };
    }
    ...
};

/// Server-wide state handed to the backend Handler: the open cluster.
const ServerState = struct {
    cluster: *catalog_access.Cluster,
};
```

- `backend` — the `tcop/backend.zig` connection object; `writeBuffer` writes to `backend.conn` and flushes immediately.
- `db` — the `Database` session opened on `backend.database_name` (from the startup packet).
- `session` — `query_mod.Session` bound to `db` and to the backend's GUC session; `user_name` is copied from the backend.
- `dispatcher` — protocol dispatcher wired to `session.queryExecutor()`.
- Invariant: the transport never reads. `readMessage` always returns `null`, because the socket loop lives in `backend.serve` and messages are pushed in through `Dispatcher.handleOne`.
- Invariant: a `ConnState` is stored in `backend.handler_state` on the first message and is the only owner of `db`. `onClose` clears `handler_state` before freeing, then closes the dispatcher, session and database in that order.

### `CheckpointHooks` — `src/main.zig:137`

```zig
const CheckpointHooks = struct {
    cluster: *catalog_access.Cluster,

    fn hooks(self: *CheckpointHooks) checkpointer_mod.Hooks {
        return .{
            .ctx = self,
            .flush_buffers = flushBuffers,
            .sync_files = syncFiles,
            .fill_checkpoint = fillCheckpoint,
            .truncate_slru = truncateSlru,
            .bgwriter_write = bgwriterWrite,
        };
    }
    ...
};
```

- `flushBuffers` calls `pool.flushAllBuffers()` (bufmgr consults the WAL flush hook installed by `xact.Shared.init`, so WAL-before-data holds), then stores the current WAL insert position into `cluster.heap.redo_lsn`. The `redo_lsn` argument passed by the checkpointer is ignored.
- `syncFiles` fsyncs only the directories `""`, `/base`, `/global`, `/pg_wal`, `/pg_xact`; per-file fsync is a documented gap, and errors are swallowed.
- `fillCheckpoint` reads `xid_gen.peekNextFullXid()`, `next_oid` under `oid_lock`, and `proc_array.oldestXmin()`, and pins multixact fields to 1 and `oldest_*_db` to `TEMPLATE1_DB_OID`.
- `truncateSlru` calls `clog.truncate(oldest_xid, oldest_xid_db)`.
- `bgwriterWrite` walks buffers `1..nbuffers` calling `flushOneBuffer` until `max_pages` were written.

### `InitdbStorage` — `src/main.zig:227`

```zig
const InitdbStorage = struct {
    alloc: std.mem.Allocator,
    sm: ?smgr.StorageManager = null,
    system_identifier: u64,
    ...
};
```

- `sm` is created lazily on the first `writeRelationFile` call with the data directory it is handed.
- `system_identifier` is `(now << 32) | pid`, computed in `runInitdb`.
- `writeRelationFile` creates the file with `is_redo=true` (tolerates an existing file under `--force`), writes every page, truncates stale tail pages, and fsyncs. `db_oid == 0` selects `GLOBALTABLESPACE_OID`.
- `writeControlFile` is intentionally empty: pg_control must point at the checkpoint LSN, so it is written at the end of `writeInitialCheckpoint` after the `XLOG_CHECKPOINT_SHUTDOWN` record is flushed. A crash before that leaves a directory without pg_control, which `main` then refuses to start on.
- `catalog_access.zig` carries a second, near-identical `InitdbStorage` for tests and embedders.

### `bootstrap.Storage` and `bootstrap.Options` — `src/backend/catalog/bootstrap.zig:35`

```zig
pub const Storage = struct {
    ctx: *anyopaque,
    /// Write one relation file. db_oid == 0 means global/ (shared).
    writeRelationFile: *const fn (ctx: *anyopaque, data_dir: []const u8, db_oid: catalog.Oid, relfilenode: catalog.Oid, pages: []const []const u8) anyerror!void,
    /// Write global/pg_control (initial state).
    writeControlFile: *const fn (ctx: *anyopaque, data_dir: []const u8) anyerror!void,
    /// Write the initial checkpoint WAL record / first WAL segment.
    writeInitialCheckpoint: *const fn (ctx: *anyopaque, data_dir: []const u8) anyerror!void,
};

pub const Options = struct {
    data_dir: []const u8,
    /// Refuse to init into a non-empty directory unless true.
    force: bool = false,
};
```

`initdb` always calls `writeControlFile` before `writeInitialCheckpoint`; relation files are written once per shared catalog into `global/` and once per database (`TEMPLATE1_DB_OID`, `TEMPLATE0_DB_OID`, `POSTGRES_DB_OID`) for non-shared catalogs. Catalog OID equals relfilenode at bootstrap.

### `Postmaster`, `Config` and `Slot` — `src/backend/postmaster/postmaster.zig:32`

```zig
pub const Config = struct {
    port: u16 = 5432,
    /// Comma-separated, PostgreSQL listen_addresses syntax subset:
    /// "localhost", "*", dotted-quad IPv4, "::1", "::".
    listen_addresses: []const u8 = "localhost",
    /// Comma-separated directories; empty means no Unix socket.
    unix_socket_directories: []const u8 = "",
    max_connections: usize = 100,
};

const Slot = struct {
    backend: ?*Backend = null,
    thread: ?std.Thread = null,
    done: bool = false,
};

pub const Postmaster = struct {
    allocator: std.mem.Allocator,
    shared_guc: *guc.Shared,
    handler: backend_mod.Handler,
    config: Config,

    mutex: lwlock.Mutex = .{},
    slots: []Slot,
    /// Threads spawned beyond max_connections (cancel dispatch /
    /// too-many-clients FATAL); reaped like slot threads.
    overflow: std.ArrayList(OverflowThread) = .empty,

    listen_fds: std.ArrayList(std.posix.fd_t) = .empty,
    unix_paths: std.ArrayList([]const u8) = .empty,
    /// Actual TCP port bound (differs from config when port = 0).
    bound_port: u16 = 0,

    shutdown_requested: std.atomic.Value(bool) = .init(false),
    wakeup_fd: std.posix.fd_t = -1,
    ...
};
```

- `slots` has exactly `max_connections` entries; the slot index plus 1 is the synthetic PID sent in BackendKeyData. A connection with no free slot gets PID `-1`, `admitted = false`, and is tracked in `overflow` with a heap-allocated `done` flag so it can still serve a CancelRequest or receive the too-many-clients FATAL.
- `mutex` guards `slots` and `overflow`; `reapFinished` is the only place backend memory is freed.
- `wakeup_fd` is an `eventfd` polled alongside listeners so `requestShutdown` (called from the signal handler) wakes `poll` immediately.

### `Checkpointer` — `src/backend/postmaster/checkpointer.zig:75`

```zig
pub const Checkpointer = struct {
    allocator: Allocator,
    wal: *xlog.WalWriter,
    hooks: Hooks,
    options: CheckpointerOptions,
    data_dir: []u8,

    /// Control file image owned by the checkpointer; updated under
    /// control_lock and written on each checkpoint / state change.
    control_data: control.ControlFileData,
    control_lock: Mutex = .{},

    // Request queue state (guarded by request_lock).
    request_lock: Mutex = .{},
    request_cv: ConditionVariable = .{},
    pending_requests: u32 = 0,
    pending_kind: CheckpointKind = .online,
    /// Completed checkpoint count; requesters wait for it to advance.
    completed: u64 = 0,
    last_redo_lsn: xlog.XLogRecPtr = xlog.InvalidXLogRecPtr,
    last_checkpoint_lsn: xlog.XLogRecPtr = xlog.InvalidXLogRecPtr,
    last_checkpoint_time_s: i64 = 0,
    shutdown_requested: bool = false,

    thread: ?std.Thread = null,
    bgwriter_thread: ?std.Thread = null,
    walwriter_thread: ?std.Thread = null,
    stop_flag: std.atomic.Value(bool) = .init(false),
    ...
};
```

- `control_data` starts as the post-recovery `cluster.control` handed in by `main`; `last_redo_lsn` and `last_checkpoint_lsn` are seeded from it.
- `pending_kind` is sticky toward `.shutdown`: any shutdown request in a batch wins, and it is reset to `.online` once consumed.
- `completed` is a generation counter. `requestCheckpoint(.., wait=true)` waits until `completed >= old + 1`; a failed checkpoint also bumps `completed` so waiters never hang.

`CheckpointerOptions` defaults: `checkpoint_timeout_s = 300`, `max_wal_size_bytes = 1 GiB`, `bgwriter_delay_ms = 200`, `bgwriter_lru_maxpages = 100`, `wal_writer_delay_ms = 200`. `main` overrides only `checkpoint_timeout_s` (at least 30) and `bgwriter_delay_ms` (at least 10) from GUCs.

### `Autovacuum`, `RelStats`, `Options` — `src/backend/postmaster/autovacuum.zig:27`

```zig
pub const RelStats = struct {
    db_oid: u32,
    rel_oid: u32,
    /// pg_class.reltuples; -1 when never analyzed/vacuumed.
    reltuples: f64 = -1,
    n_dead: i64 = 0,
    n_mod_since_analyze: i64 = 0,
};

pub const Options = struct {
    /// autovacuum_naptime, seconds (PostgreSQL default 60).
    naptime_s: u32 = 60,
    vacuum_threshold: f64 = 50,
    vacuum_scale_factor: f64 = 0.2,
    analyze_threshold: f64 = 50,
    analyze_scale_factor: f64 = 0.1,
};
```

A relation is vacuumed when `n_dead > 50 + 0.2 * reltuples` and analyzed when `n_mod_since_analyze > 50 + 0.1 * reltuples`, with `reltuples < 0` treated as 0. `main` passes default `Options` (`.{}`), and `ddl.AutovacuumBinding.listRelations` lists only non-shared `relkind = 'r'` rows of `pg_class` in the bound database.

### `redo.Result` — `src/backend/access/transam/redo.zig:80`

```zig
pub const Result = struct {
    /// Control file image after recovery (state DB_IN_PRODUCTION).
    control: control.ControlFileData,
    /// True if crash recovery ran (unclean shutdown or WAL beyond the
    /// shutdown checkpoint); an end-of-recovery checkpoint was written.
    needed_recovery: bool,
    redo_start_lsn: xlog.XLogRecPtr,
    /// End of valid WAL found by the scan (torn tail excluded).
    end_of_wal_lsn: xlog.XLogRecPtr,
    /// Where the next WalWriter should start inserting, and the
    /// xl_prev for its first record. Accounts for the end-of-recovery
    /// checkpoint when one was written.
    writer_start_lsn: xlog.XLogRecPtr,
    writer_prev_record_lsn: xlog.XLogRecPtr,
    records_replayed: u64,
    next_xid: control.FullTransactionId,
    next_oid: xlog.Oid,
};
```

`xact.Shared.init` copies `control`, `next_xid`, `next_oid` (clamped to at least 16384), `writer_start_lsn` and `writer_prev_record_lsn` into the cluster, so the live `WalWriter` continues exactly after the last replayed or end-of-recovery record.

### `guc.Shared` — `src/backend/utils/misc/guc.zig:292`

```zig
pub const Shared = struct {
    mutex: Mutex = .{},
    values: [definitions.len]Value = bootValues(),
    /// Owned string copies for values replaced via config (leaked on
    /// replace is acceptable for config-scale churn; freed at deinit).
    owned: std.ArrayList([]const u8) = .empty,
    allocator: std.mem.Allocator,
    ...
};
```

`values` is indexed by position in the static `definitions` table. `main` calls `applyConfigValue(name, text, starting=true)` for every `-p`, `-k` and `-c`, so postmaster-context variables such as `port`, `max_connections` and `shared_buffers` may be set; internal variables (`server_version`, `wal_level`, ...) are rejected with `CannotChangeNow`.

## Internal structure

**GUC to subsystem mapping.** `main` reads GUCs through two private helpers, `gucInt` and `gucBool`, which fall back to `0` / `true` for unknown names. The derived values are:

| GUC | Consumer | Conversion in `main` |
|---|---|---|
| `shared_buffers` (kB, boot 131072) | `ClusterOptions.nbuffers` | `max(16, shared_buffers / 8)` buffers, i.e. 16384 at the default |
| `max_connections` | `ClusterOptions.max_backends` and `Postmaster.Config.max_connections` | `max(1, value)` for the cluster |
| `synchronous_commit` (enum) | `ClusterOptions.synchronous_commit` | anything other than `off` is true |
| `checkpoint_timeout` (s) | `CheckpointerOptions.checkpoint_timeout_s` | `max(30, value)` |
| `bgwriter_delay` (ms) | `CheckpointerOptions.bgwriter_delay_ms` | `max(10, value)` |
| `port`, `listen_addresses`, `unix_socket_directories` | `Postmaster.initFromGuc` | read through a temporary `guc.Session` |

`max_wal_size`, `fsync` and `wal_buffers` are defined GUCs but `main` does not forward them; the checkpointer uses its built-in 1 GiB volume trigger.

**Listener setup.** `setupListeners` splits `listen_addresses` and `unix_socket_directories` on commas. IPv4 accepts `localhost`, `*` and dotted quads; IPv6 accepts only `::1`, `::` and `*` (general literals return null and fail with `ListenFailed`). IPv6 sockets set `IPV6_V6ONLY`. Unix sockets are named `DIR/.s.PGSQL.PORT`, any stale file is unlinked first, and paths of 108 bytes or more are rejected. Zero listeners is an error.

**Signals.** `installSignalHandlers` maps SIGINT and SIGTERM to `onShutdownSignal`, which only stores `shutdown_requested` and writes the eventfd (async-signal-safe); SIGPIPE is ignored so writes to closed sockets return EPIPE.

**Background threads.** `Checkpointer.start` spawns `checkpointerMain`, `bgwriterMain` and `walwriterMain`. The walwriter flushes WAL every `wal_writer_delay_ms` when the insert position is past the flushed position and then calls `notifyWalInserted`, which is the only path that raises a volume-triggered checkpoint request in the current code. The bgwriter doubles its page quota (up to 4x `bgwriter_lru_maxpages`) when a round fills it and halves it back toward the base when a round writes nothing. `Autovacuum.workerMain` runs `runCycle`, then sleeps `naptime_s` in 100 ms steps, breaking early on `wake()` or stop.

**Shutdown order.** `Postmaster.run` returns after `acceptLoop` exits, `shutdownBackends` sets every backend's terminate flag and polls `reapFinished` every 10 ms until all threads are joined, and the Unix socket files are unlinked. Back in `main`, deferred cleanups run in reverse: `pm.deinit`, autovacuum `deinit` (stops and joins its thread) plus `av_db.close`, `checkpointer.deinit` (sets `stop_flag`, broadcasts, joins three threads), `cluster.deinit`, and `shared.deinit`.

## Edge cases and invariants

- **No shutdown checkpoint on exit.** Nothing in `main` calls `requestCheckpoint(.shutdown, ..)` or `updateState`, and `xact.Shared.deinit` only frees structures. pg_control therefore stays `in_production` after a SIGTERM, so the next start sees `was_shutdowned == false`, marks `in_crash_recovery`, replays WAL from the last checkpoint's redo point and writes an end-of-recovery checkpoint.
- **Corrupt WAL at the redo point is fatal.** In `redo.recover`, a reader status of `.corrupt` with zero records replayed returns `RedoError.CorruptWal`; `main` then prints `could not open cluster` and exits 1. A corrupt record after at least one valid record is treated as the torn end of WAL.
- **Unsupported resource managers abort startup.** `dispatch` returns `UnsupportedRedoRecord` for any rmgr outside xlog/xact/smgr/clog/dbase/relmap/heap/heap2/btree, which fails `openCluster`.
- **`needed_recovery` after a clean shutdown.** Even if pg_control says `shutdowned`, any non-XLOG record after the checkpoint (`saw_non_xlog`) forces the end-of-recovery checkpoint.
- **Startup preconditions.** Missing `-D` and a missing `global/pg_control` both exit with status 1 before the cluster is touched. The parser self-check (`parser.parse("SELECT 1;")`) runs after argument parsing and before the data-directory check.
- **Invalid `-c` or `-p` values.** `-p` errors print `invalid port number`; `-c` errors print the pair and the `ParseError` name (`UnknownVariable`, `OutOfRange`, `InvalidValue`, `CannotChangeNow`); both go through `usageError`, which exits 1. `-k` errors are `catch unreachable` because a string GUC cannot fail to parse.
- **`postgresql.conf` is not read at startup.** `bootstrap.initdb` writes `DEFAULT_CONF`, and `guc.applyConfigText` exists, but `main` never loads the file. Configuration comes only from boot values and the command line. If it were applied as written, its `wal_level = replica` line would fail because `wal_level` is internal.
- **initdb non-empty directory.** `initdb` refuses a non-empty directory with `DataDirNotEmpty` unless `--force`; `dirIsEmpty` inspects only the first 4096-byte `getdents64` batch. Errors are printed as `simplepg --initdb: <ErrorName>` with exit status 1.
- **Checkpointer failure is fatal, autovacuum failure is not.** Errors from `Checkpointer.init` or `start` exit the process; errors opening the `postgres` database or starting the worker print `autovacuum disabled` and the server keeps running. Autovacuum covers only the `postgres` database.
- **Checkpoint timing.** `checkpointerMain` polls every 100 ms because `ConditionVariable` has no timed wait. A timeout checkpoint is skipped (and the timer reset) when the WAL insert position has not moved past `last_checkpoint_lsn`. Checkpoint errors are logged with `std.log.err` and the loop continues.
- **Accept loop limits.** `acceptLoop` polls at most 64 listen fds plus the eventfd (`pollfds: [65]`), with a 1000 ms timeout; `EINTR` restarts the loop, any other poll error ends it. Listen backlog is 128.
- **Cancel keys.** `randomCancelKey` uses `getrandom`, falling back to a time-mixed value; `requestCancel` only matches admitted slots (PID 1..`max_connections`) and requires the exact key.
- **OOM in `acceptOne`.** If an overflow thread cannot be appended to `overflow`, the backend is told to terminate and its memory is deliberately leaked rather than risking a use-after-free.

Sources:
- src/main.zig
- src/backend/postmaster/postmaster.zig
- src/backend/postmaster/checkpointer.zig
- src/backend/postmaster/autovacuum.zig
- src/backend/catalog/bootstrap.zig
- src/backend/catalog/catalog_access.zig
- src/backend/access/transam/redo.zig
- src/backend/access/transam/xact.zig
- src/backend/utils/misc/guc.zig
- src/backend/commands/ddl.zig
- src/backend/tcop/backend.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
