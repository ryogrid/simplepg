# Background Workers

<details>
<summary>Relevant source files</summary>

- [`src/backend/postmaster/checkpointer.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/checkpointer.zig)
- [`src/backend/postmaster/autovacuum.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/autovacuum.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)
- [`src/backend/commands/ddl.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/commands/ddl.zig)

</details>

PostgreSQL runs its checkpointer, background writer, WAL writer and autovacuum as separate auxiliary processes. simplepg runs them as threads inside the server process. Two files in `src/backend/postmaster/` hold them. `checkpointer.zig` owns three threads: the checkpointer, the bgwriter and the walwriter. `autovacuum.zig` owns one "autovacuum-lite" worker thread. Neither file imports the buffer manager, the catalog or the executor. Each one declares a `Hooks` struct of function pointers plus an opaque `ctx`, and the coordinator in `src/main.zig` fills those hooks with the real implementations. The only modules the workers import directly are `lwlock.zig` (mutexes and condition variables) and, for the checkpointer, the WAL writer `xlog.zig` and the control-file module `control.zig`.

Control enters at server startup. `src/main.zig` opens the cluster, builds a `CheckpointHooks` adapter around the `catalog_access.Cluster`, and calls `Checkpointer.init` and then `start`. It then opens a dedicated `Database` session on the `postgres` database, wraps it in `ddl.AutovacuumBinding`, and starts `Autovacuum`. Data leaves the workers in four forms: dirty pages flushed through the buffer pool, WAL flushed through `xlog.WalWriter.flush`, a checkpoint WAL record plus a rewritten `pg_control`, and VACUUM / ANALYZE runs through `ddl.vacuumAnalyze`. At shutdown the `defer` blocks in `main.zig` call `deinit`, which sets `stop_flag` and joins every thread.

## Components

- [18.1 Checkpointer, Background Writer and WAL Writer](18-Background-Workers/18.1-Checkpointer-Background-Writer-and-WAL-Writer.md): `checkpointer.zig:Checkpointer` runs `createCheckPoint` on request, on `checkpoint_timeout`, or once WAL volume passes `max_wal_size`. `bgwriterMain` flushes dirty buffers ahead of demand with an adaptive page quota. `walwriterMain` flushes the WAL tail every `wal_writer_delay_ms`.
- [18.2 Autovacuum-Lite](18-Background-Workers/18.2-Autovacuum-Lite.md): `autovacuum.zig:Autovacuum` is one thread that every `naptime_s` lists relations with their dead-tuple and modification counters, and vacuums or analyzes the ones over PostgreSQL's default thresholds (`needsVacuum`, `needsAnalyze`).

## Subsystem diagram

```mermaid
flowchart TD
    MAIN["src/main.zig: server startup"]
    CKH["main.zig: CheckpointHooks"]
    AVB["ddl.zig: AutovacuumBinding"]
    CKPT["checkpointer.zig: checkpointerMain"]
    BGW["checkpointer.zig: bgwriterMain"]
    WALW["checkpointer.zig: walwriterMain"]
    AV["autovacuum.zig: workerMain"]
    CREATE["checkpointer.zig: createCheckPoint"]
    XLOG["xlog.zig: WalWriter"]
    CTRL["control.zig: writeControlFile"]
    POOL["bufmgr.zig: buffer pool"]
    CLOG["clog truncate"]
    VAC["ddl.zig: vacuumAnalyze"]
    STATS["vacuum.zig: counterFor"]

    MAIN -->|"Checkpointer.init, start"| CKPT
    MAIN -->|"start"| BGW
    MAIN -->|"start"| WALW
    MAIN -->|"Autovacuum.init, start"| AV
    CKPT --> CREATE
    CREATE -->|"flush_buffers, sync_files"| CKH
    CKH --> POOL
    CKH -->|"truncate_slru"| CLOG
    CREATE -->|"checkpoint record"| XLOG
    CREATE --> CTRL
    BGW -->|"bgwriter_write"| CKH
    WALW -->|"flush"| XLOG
    WALW -->|"notifyWalInserted"| CKPT
    AV -->|"list_relations"| AVB
    AVB --> STATS
    AV -->|"vacuum_relation, analyze_relation"| AVB
    AVB --> VAC
```

## Data flow

The checkpointer side, from a trigger to an updated `pg_control`:

1. `checkpointer.zig:Checkpointer.start` spawns `checkpointerMain`, `bgwriterMain` and `walwriterMain`.
2. Every `wal_writer_delay_ms`, `walwriterMain` reads `wal.insertPosition()`, calls `wal.flush` if the insert position is past `flushedPosition()`, and then calls `notifyWalInserted`. That function adds one pending request when the WAL written since `last_redo_lsn` reaches `max_wal_size_bytes` and no request is already pending.
3. `checkpointerMain` checks every 100 ms. It runs a checkpoint when `pending_requests > 0`, or when `checkpoint_timeout_s` has passed and the WAL insert position has moved past `last_checkpoint_lsn`. `requestCheckpoint` is the explicit entry for callers that want one, and can block until `completed` advances.
4. `checkpointer.zig:createCheckPoint` takes `redo = wal.insertPosition()`, calls `hooks.flush_buffers` and `hooks.sync_files`, has `hooks.fill_checkpoint` fill the XID, OID and oldest-XID fields, inserts an `XLOG_CHECKPOINT_ONLINE` or `XLOG_CHECKPOINT_SHUTDOWN` record and flushes WAL to its end.
5. It then updates `control_data` under `control_lock` and writes it with `control.writeControlFile`, removes WAL segments older than `redo` with `wal.truncateSegmentsBefore`, calls the optional `truncate_slru` hook, bumps `completed` and broadcasts `request_cv`.
6. Independently, `bgwriterMain` calls `hooks.bgwriter_write(max_pages)` every `bgwriter_delay_ms`. In `main.zig:CheckpointHooks.bgwriterWrite` that walks the pool calling `flushOneBuffer`.

The autovacuum side, one cycle:

```mermaid
sequenceDiagram
    participant W as "autovacuum.zig workerMain"
    participant R as "Autovacuum.runCycle"
    participant B as "ddl.zig AutovacuumBinding"
    participant V as "ddl.zig vacuumAnalyze"
    W->>R: runCycle every naptime_s or on wake
    R->>B: list_relations with per-cycle arena
    B-->>R: RelStats slice from pg_class scan
    R->>R: needsVacuum and needsAnalyze per relation
    R->>B: vacuum_relation db_oid rel_oid
    B->>V: vacuumAnalyze inside statementBegin and statementEnd
    R->>B: analyze_relation db_oid rel_oid
    B->>V: vacuumAnalyze with analyze only
    R-->>W: action count, cycles counter incremented
```

1. `autovacuum.zig:workerMain` calls `runCycle`, then sleeps `naptime_s` in 100 ms steps, breaking early on `stop_flag` or a `wake()` request.
2. `runCycle` creates an arena and calls `hooks.list_relations`. `ddl.zig:AutovacuumBinding.listRelations` scans `pg_class` (OID 1259), keeps ordinary non-shared tables (`relkind = 'r'`), and fills each `RelStats` from `reltuples` and `vacuum.counterFor`.
3. For each relation, `needsVacuum` / `needsAnalyze` compare the counters with `threshold + scale_factor * reltuples`. Matching relations go to `vacuum_relation` / `analyze_relation`, which `AutovacuumBinding.runOne` turns into a `vacuumAnalyze` call inside its own statement.
4. Hook errors increment `errors` and the loop moves on to the next relation. Successes increment `vacuums_run` / `analyzes_run`.

## Shared data types

The two workers share no types with each other. Each defines its own vocabulary for talking to the coordinator.

```zig
// src/backend/postmaster/checkpointer.zig:CheckpointKind
pub const CheckpointKind = enum {
    online, // XLOG_CHECKPOINT_ONLINE
    shutdown, // XLOG_CHECKPOINT_SHUTDOWN
    end_of_recovery, // online record + state transition handled by caller
};
```

`CheckpointKind` chooses the WAL record type and the `pg_control` state. `shutdown` writes `XLOG_CHECKPOINT_SHUTDOWN` and sets the state to `.shutdowned`. The other two write `XLOG_CHECKPOINT_ONLINE` and move the state to `.in_production` if it is not already that.

```zig
// src/backend/postmaster/checkpointer.zig:Hooks
pub const Hooks = struct {
    ctx: *anyopaque,
    /// Write out all dirty buffers (BufferSync). Pages with pd_lsn
    /// beyond redo must have their WAL flushed first — the buffer
    /// manager's write path is responsible for that (WAL-before-data).
    flush_buffers: *const fn (ctx: *anyopaque, redo_lsn: xlog.XLogRecPtr) anyerror!void,
    /// fsync relation files dirtied since the last checkpoint
    /// (sync-request queue absorption). May be a no-op if the storage
    /// manager fsyncs eagerly.
    sync_files: *const fn (ctx: *anyopaque) anyerror!void,
    /// Fill the variable fields of the CheckPoint struct (nextXid,
    /// nextOid, oldestXid, ...). redo/timeline/time are set by the
    /// checkpointer after this returns.
    fill_checkpoint: *const fn (ctx: *anyopaque, ckpt: *control.CheckPoint) void,
    /// Truncate CLOG/SLRU below the oldest needed XID. Optional.
    truncate_slru: ?*const fn (ctx: *anyopaque, ckpt: *const control.CheckPoint) anyerror!void = null,
    /// Bgwriter: write up to max_pages dirty buffers ahead of the
    /// clock hand; return how many were written. Optional (bgwriter
    /// idles without it).
    bgwriter_write: ?*const fn (ctx: *anyopaque, max_pages: u32) anyerror!u32 = null,
};
```

`ctx` is passed back to every callback. The first three hooks are required. `truncate_slru` and `bgwriter_write` are optional, and without `bgwriter_write` the bgwriter thread does nothing on each round. The source comment says the buffer manager's write path, not the checkpointer, keeps WAL-before-data for pages whose `pd_lsn` is past `redo`. `main.zig:CheckpointHooks` provides all five hooks.

```zig
// src/backend/postmaster/checkpointer.zig:CheckpointerOptions
pub const CheckpointerOptions = struct {
    data_dir: []const u8,
    /// checkpoint_timeout, seconds (GUC default 300).
    checkpoint_timeout_s: u32 = 300,
    /// max_wal_size trigger, bytes since last checkpoint redo
    /// (GUC default 1 GB). 0 disables the volume trigger.
    max_wal_size_bytes: u64 = 1024 * 1024 * 1024,
    /// bgwriter_delay, ms (GUC default 200).
    bgwriter_delay_ms: u32 = 200,
    /// bgwriter_lru_maxpages (GUC default 100).
    bgwriter_lru_maxpages: u32 = 100,
    /// wal_writer_delay, ms (GUC default 200).
    wal_writer_delay_ms: u32 = 200,
};
```

The defaults follow PostgreSQL's GUC defaults. `max_wal_size_bytes = 0` turns off the WAL-volume trigger. `main.zig` sets `checkpoint_timeout_s` from the `checkpoint_timeout` GUC (at least 30) and `bgwriter_delay_ms` from `bgwriter_delay` (at least 10). The other fields keep their defaults.

```zig
// src/backend/postmaster/autovacuum.zig:RelStats
pub const RelStats = struct {
    db_oid: u32,
    rel_oid: u32,
    /// pg_class.reltuples; -1 when never analyzed/vacuumed.
    reltuples: f64 = -1,
    n_dead: i64 = 0,
    n_mod_since_analyze: i64 = 0,
};
```

`RelStats` is one row returned by `list_relations`. `n_dead` and `n_mod_since_analyze` come from the stats-lite counters in `vacuum.zig`. When `reltuples` is negative (unknown), the threshold functions treat it as 0, so only the flat threshold of 50 applies.

```zig
// src/backend/postmaster/autovacuum.zig:Hooks
pub const Hooks = struct {
    ctx: *anyopaque,
    /// List candidate relations (user tables) with current stats.
    /// Returned slice is allocated from `alloc` (per-cycle arena);
    /// the autovacuum thread frees it via the arena reset.
    list_relations: *const fn (ctx: *anyopaque, alloc: Allocator) anyerror![]RelStats,
    /// Vacuum one relation (own transaction; must not be called
    /// inside an explicit block). Errors are logged-and-skipped by
    /// the worker loop via the return value.
    vacuum_relation: *const fn (ctx: *anyopaque, db_oid: u32, rel_oid: u32) anyerror!void,
    /// Analyze one relation.
    analyze_relation: *const fn (ctx: *anyopaque, db_oid: u32, rel_oid: u32) anyerror!void,
};

// src/backend/postmaster/autovacuum.zig:Options
pub const Options = struct {
    /// autovacuum_naptime, seconds (PostgreSQL default 60).
    naptime_s: u32 = 60,
    vacuum_threshold: f64 = 50,
    vacuum_scale_factor: f64 = 0.2,
    analyze_threshold: f64 = 50,
    analyze_scale_factor: f64 = 0.1,
};
```

The slice that `list_relations` returns is allocated from the per-cycle arena and freed when `runCycle` resets it. `vacuum_relation` must run in its own transaction and must not be called inside an explicit block. `main.zig` passes `.{}`, so the defaults always apply.

## Key design decisions

- **Hooks instead of imports.** Both files reach the rest of the server only through `Hooks`. That lets `checkpointer.zig` and `autovacuum.zig` build without depending on the buffer manager, catalog or executor, and lets the coordinator decide what each hook does.
- **Polling loops, no timed wait.** `lwlock.ConditionVariable` has no timed wait, so `checkpointerMain` and the autovacuum nap both sleep in 100 ms steps with `nanosleep`. The bgwriter and walwriter sleep their full delay between rounds.
- **Log and keep going.** A failed checkpoint is logged, and `completed` is still bumped so `requestCheckpoint` waiters do not hang. bgwriter, walwriter and autovacuum errors are logged or counted and the loop carries on.
- **Skip idle checkpoints.** On timeout, the checkpointer only writes a checkpoint if the WAL insert position has moved past the last checkpoint. Otherwise it resets the timer.
- **Adaptive bgwriter quota.** `bgwriterMain` doubles `max_pages` (up to 4 times `bgwriter_lru_maxpages`) after a round that filled its quota, and halves it back toward the base after a round that wrote nothing.
- **Startup failure differs.** If the checkpointer fails to start, `main.zig` exits the process. If autovacuum fails to start, it prints "autovacuum disabled" and the server keeps running.
- **One database only.** The autovacuum session is opened on `postgres`. The comment in `main.zig` states that databases created later are not vacuumed until per-database workers exist.

See also [15 Write-Ahead Log and Recovery](15-Write-Ahead-Log-and-Recovery.md), [11 Storage Layer](11-Storage-Layer.md), [17 DDL Commands](17-DDL-Commands.md) and [3 Server Entry Point and Startup](3-Server-Entry-Point-and-Startup.md).

Sources:

- src/backend/postmaster/checkpointer.zig
- src/backend/postmaster/autovacuum.zig
- src/main.zig
- src/backend/commands/ddl.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
