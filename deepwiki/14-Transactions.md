# Transactions

<details>
<summary>Relevant source files</summary>

- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/backend/access/transam/xid.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xid.zig)
- [`src/backend/access/transam/clog.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/clog.zig)
- [`src/backend/access/transam/xact_record.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact_record.zig)

</details>

The transaction subsystem gives every backend thread PostgreSQL-style MVCC semantics in a reduced scope: one isolation level (READ COMMITTED, a fresh snapshot per statement), no subtransactions or savepoints (`Backend.savepoint` raises "savepoints are not supported"), no two-phase commit and no multixact. It lives in `src/backend/access/transam/` and is split into four files: XID arithmetic, XID assignment and snapshots (`xid.zig`), the on-disk commit log `pg_xact` (`clog.zig`), the commit/abort WAL payload format (`xact_record.zig`), and the per-backend transaction state machine plus the cluster-wide `Shared` state (`xact.zig`).

Control enters from the query dispatcher in `src/backend/tcop/query.zig`, which wraps every statement in `Backend.statementBegin` / `statementEnd` / `statementError`, asks for the statement snapshot with `Backend.getSnapshot`, and calls `Backend.waitForXact` when a row is locked by another transaction. DDL in `src/backend/commands/ddl.zig` forces an XID with `Backend.ensureXid`. Data leaves the subsystem as WAL records (through `Shared.walInsertMain` into the WAL writer), as 2-bit status entries in CLOG pages, and as snapshots that the heap access method uses for tuple visibility (`Snapshot.xidInProgress`, `Clog.didCommit`).

## Components

- [14.1 Transaction IDs and Snapshots](14-Transactions/14.1-Transaction-IDs-and-Snapshots.md) — `xid.zig`: 32-bit `TransactionId` with modulo-2^32 comparison, 64-bit `FullTransactionId`, the `XidGen` allocator with wraparound limits, and the `ProcArray` of backend slots that `getSnapshotData` scans to build a `Snapshot`.
- [14.2 Commit Log (CLOG)](14-Transactions/14.2-Commit-Log-CLOG.md) — `clog.zig`: the `pg_xact` SLRU with 2 bits per XID in 8 KiB pages, a 16-slot LRU page cache under `CLogControlLock`, extension, truncation, checkpoint flushing and redo helpers. Also covers the commit/abort record encoding in `xact_record.zig`.
- [14.3 Transaction Manager and Lock Waits](14-Transactions/14.3-Transaction-Manager-and-Lock-Waits.md) — `xact.zig`: `Shared` cluster state, the `Backend` state machine (BEGIN/COMMIT/ROLLBACK and the implicit-transaction statement protocol), lazy XID assignment, the commit/abort ordering, and `waitForXact` with its waits-for-graph deadlock detection.

## Subsystem diagram

```mermaid
flowchart TD
    TCOP["tcop/query.zig: statement dispatch"]
    DDL["commands/ddl.zig"]
    BACKEND["xact.zig: Backend"]
    SHARED["xact.zig: Shared"]
    XIDGEN["xid.zig: XidGen"]
    PROCARR["xid.zig: ProcArray"]
    SNAP["xid.zig: Snapshot"]
    CLOG["clog.zig: Clog"]
    XREC["xact_record.zig: encodeCommit / encodeAbort"]
    WAL["xlog.zig: WalWriter"]
    HEAP["heap/heapam.zig: visibility checks"]
    REDO["redo.zig: crash recovery"]

    TCOP -->|"statementBegin / End / Error"| BACKEND
    TCOP -->|"getSnapshot, waitForXact"| BACKEND
    DDL -->|"ensureXid"| BACKEND
    BACKEND -->|"uses"| SHARED
    BACKEND -->|"assign XID"| XIDGEN
    XIDGEN -->|"on_assign: setXid"| PROCARR
    XIDGEN -->|"on_assign: extend"| CLOG
    BACKEND -->|"getSnapshotData"| PROCARR
    PROCARR -->|"builds"| SNAP
    BACKEND -->|"commit or abort payload"| XREC
    XREC -->|"walInsertMain"| WAL
    BACKEND -->|"setTreeStatus"| CLOG
    CLOG -->|"ZEROPAGE / TRUNCATE records"| WAL
    HEAP -->|"xidInProgress"| SNAP
    HEAP -->|"didCommit"| CLOG
    REDO -->|"decodeCompletion, setTreeStatus"| CLOG
```

## Data flow

The main path is a single write statement in autocommit mode, from the dispatcher through commit.

1. **Statement start.** `xact.zig:Backend.statementBegin` moves an `idle` backend to `in_block` with `implicit = true` and resets `cid` to 0. In `aborted` state it raises 25P02 ("current transaction is aborted, commands ignored until end of transaction block").
2. **Snapshot.** `xact.zig:Backend.getSnapshot` calls `xid.zig:ProcArray.getSnapshotData` under `ProcArrayLock` shared. It sets `xmax` to the next XID, collects every running normal XID into `xip`, takes the oldest as `xmin`, sorts `xip` in modulo order, and pins the caller's `Proc.xmin` if it is unset. The snapshot is cached until `statementEnd`, and `Shared.refreshOldestXmin` pushes the new horizon into the heap.
3. **Lazy XID.** On the first write, `xact.zig:Backend.ensureXid` calls `xid.zig:XidGen.assign`. Inside `XidGenLock` its callback publishes the XID into the proc slot (`ProcArray.setXid`), extends CLOG (`clog.zig:Clog.extend`, which WAL-logs `CLOG_ZEROPAGE` for each new page), and, when the XID is the first on a CLOG page, logs `XLOG_XACT_ASSIGNMENT` built by `xact_record.zig:encodeAssignment`. Read-only statements never consume an XID.
4. **Row-lock wait (if any).** When the executor meets a tuple being modified, `xact.zig:Backend.waitForXact` polls `Clog.getStatus` and sleeps on the shared `wait_gen` futex in slices of at most 100 ms. It records a waits-for edge in `Shared.wait_edges` and raises 40P01 "deadlock detected" if this backend is the chosen victim of a cycle and `deadlock_timeout_ms` has passed.
5. **Statement end.** `xact.zig:Backend.statementEnd` increments the command counter, drops the snapshot and, because the transaction is implicit, calls `commitInternal`.
6. **Commit.** `xact.zig:Backend.commitInternal` encodes pending relation deletes and relcache invalidations with `xact_record.zig:encodeCommit`, inserts the record via `Shared.walInsertMain`, flushes WAL if synchronous commit is wanted or deletes are pending, then marks the XID committed with `clog.zig:Clog.setTreeStatus`.
7. **Finish.** `xact.zig:Backend.finishTransaction` clears the proc slot (`ProcArray.endTransaction`), clears the wait edge, wakes all XID waiters, broadcasts invalidations and refreshes the oldest xmin. Pending-delete files are unlinked only after that, and `resetAfterEnd` returns the backend to `idle`.

On error, `xact.zig:Backend.statementError` rolls an implicit transaction back through `abortInternal` (abort record carrying pending-create locators, CLOG marked `aborted`, created files unlinked) or moves an explicit block to `aborted`.

```mermaid
sequenceDiagram
    participant Q as "tcop/query.zig"
    participant B as "xact.zig Backend"
    participant G as "xid.zig XidGen"
    participant P as "xid.zig ProcArray"
    participant C as "clog.zig Clog"
    participant W as "xlog.zig WalWriter"
    Q->>B: statementBegin
    Q->>B: getSnapshot
    B->>P: getSnapshotData
    P-->>B: Snapshot xmin, xmax, xip
    Q->>B: ensureXid on first write
    B->>G: assign
    G->>P: setXid
    G->>C: extend
    Q->>B: statementEnd
    B->>W: insert commit record, flush if sync
    B->>C: setTreeStatus committed
    B->>P: endTransaction
    B-->>Q: idle again
```

## Shared data types

The vocabulary shared across the three child pages. `TransactionId` is a plain `u32` (`xid.zig:TransactionId`, line 31) with special values `Invalid=0`, `Bootstrap=1`, `Frozen=2`, `FirstNormal=3`.

```zig
// src/backend/access/transam/xid.zig:Snapshot (line 219)
pub const Snapshot = struct {
    xmin: TransactionId,
    xmax: TransactionId,
    /// In-progress XIDs in [xmin, xmax), sorted ascending in modulo
    /// order relative to xmin. Owned by the caller.
    xip: []TransactionId,
    curcid: u32 = 0,
```

`xmax` is the next XID at snapshot time, so anything at or after it is invisible; anything before `xmin` is finished; between them, membership in `xip` decides (`Snapshot.xidInProgress`). `curcid` is updated by `Backend.commandCounterIncrement` so a transaction sees its own earlier statements.

```zig
// src/backend/access/transam/xid.zig:Proc (line 205)
pub const Proc = struct {
    in_use: bool = false,
    /// This backend's current transaction XID, or Invalid if none
    /// assigned yet (lazy assignment, design/03 section 1).
    xid: TransactionId = InvalidTransactionId,
    /// xmin horizon pinned by the first snapshot of the transaction;
    /// Invalid until then. Held until transaction end.
    xmin: TransactionId = InvalidTransactionId,
    /// Database OID the backend is connected to (0 = none/internal).
    database_id: u32 = 0,
    /// Backend ID (slot index + 1), for BackendKeyData/cancel routing.
    backend_id: u32 = 0,
};
```

One `Proc` per backend thread; `ProcArray.oldestXmin` takes the minimum of every slot's `xid` and `xmin` to compute the vacuum/pruning horizon.

```zig
// src/backend/access/transam/clog.zig:XidStatus (line 58)
pub const XidStatus = enum(u2) {
    in_progress = 0x00,
    committed = 0x01,
    aborted = 0x02,
    sub_committed = 0x03,
};
```

The 2-bit value stored per XID in `pg_xact`. `sub_committed` is never written but is tolerated on read.

```zig
// src/backend/access/transam/xact.zig:TxnState (line 290)
pub const TxnState = enum {
    idle, // TBLOCK_DEFAULT
    in_block, // TBLOCK_INPROGRESS (explicit or implicit)
    aborted, // TBLOCK_ABORT: error inside explicit block
};
```

`Backend.statusByte` maps these to the ReadyForQuery byte `'I'`, `'T'` and `'E'`. `Backend.implicit` distinguishes an autocommit statement from a `BEGIN` block while in `in_block`.

```zig
// src/backend/access/transam/xact_record.zig:XactCompletion (line 116)
pub const XactCompletion = struct {
    xact_time: TimestampTz,
    db_info: ?XlXactDbInfo = null,
    subxacts: []const TransactionId = &.{},
    relfilelocators: []const RelFileLocator = &.{},
    invals: []const SharedInvalidationMessage = &.{}, // commit only
    force_sync_commit: bool = false,
    update_relcache_file: bool = false,
```

The input to `encodeCommit` / `encodeAbort`. On commit `relfilelocators` lists files to delete, on abort the files the transaction created; `XactCompletion.xinfo` derives the `XACT_XINFO_*` flag word from which fields are non-empty.

## Key design decisions

- **On-disk compatibility.** XID constants, modulo comparison (`xid.zig:transactionIdPrecedes`), the CLOG page/segment layout and the `RM_XACT_ID` / `RM_CLOG_ID` record formats are ported from PostgreSQL so that the files match its layout.
- **Lazy XID assignment.** XIDs are taken only on the first write or row lock (`Backend.ensureXid`), so read-only transactions never touch `XidGenLock` or CLOG. Assignment and publication happen inside `XidGenLock` so a snapshot never sees an assigned but unpublished XID; lock order is `XidGenLock` then `ProcArrayLock`.
- **Commit ordering.** WAL commit record, optional flush, CLOG commit bit, proc-array clear, waiter wakeup, invalidations, then file unlinks (`commitInternal`, `finishTransaction`). The WAL record, not the CLOG page, is the durability point; CLOG pages are written on eviction and at `Clog.checkpointFlush`.
- **Forced flush for file deletes.** A commit that carries pending relation deletes sets `force_sync_commit` and flushes WAL regardless of `synchronous_commit`, so files are never unlinked before the commit is durable.
- **Simple lock waits.** There is no lock table: `waitForXact` waits on CLOG status plus a global generation futex bumped at every transaction end, and deadlocks are detected on a per-slot waits-for array, choosing the highest slot in the cycle as the single victim.
- **Callbacks instead of imports.** `clog.zig` emits WAL through a `WalSink` of function pointers that `Shared.init` wires to `Shared.walInsertMain`, so the CLOG module does not import `xlog.zig`.

See also [Write-Ahead Log and Recovery](15-Write-Ahead-Log-and-Recovery.md), [Heap Access Method](12-Heap-Access-Method.md) and [Concurrency and Threading Model](20-Concurrency-and-Threading-Model.md).

Sources:
- src/backend/access/transam/xact.zig
- src/backend/access/transam/xid.zig
- src/backend/access/transam/clog.zig
- src/backend/access/transam/xact_record.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
