# Concurrency and Threading Model

<details>
<summary>Relevant source files</summary>

- [`src/backend/storage/lmgr/lwlock.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/storage/lmgr/lwlock.zig)
- [`src/backend/postmaster/postmaster.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/postmaster.zig)
- [`src/backend/tcop/backend.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/backend.zig)
- [`src/backend/postmaster/checkpointer.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/checkpointer.zig)
- [`src/backend/storage/buffer/bufmgr.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/storage/buffer/bufmgr.zig)
- [`src/backend/access/transam/xid.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xid.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/backend/utils/cache/relcache.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/cache/relcache.zig)

</details>

simplepg replaces PostgreSQL's process-per-connection architecture with a single multithreaded process. The postmaster thread accepts connections and spawns one OS thread per client running `serve` from `src/backend/tcop/backend.zig`; the checkpointer, background writer and WAL writer are dedicated threads started by `Checkpointer.start`; and everything PostgreSQL keeps in shared memory (buffer pool, proc array, XID generator, CLOG, invalidation queue, waits-for graph) lives on the process heap in `xact.Shared`, reached by every thread through pointers. Synchronization is built from a small set of futex-based primitives in `src/backend/storage/lmgr/lwlock.zig` (`SpinLock`, `Mutex`, `LWLock`, `ConditionVariable`, `Latch`), plus lock-free atomic state words where PostgreSQL also uses them (buffer descriptors, XID counter). Per-session "process globals" become `threadlocal` variables. A thread that panics while holding a lock takes the whole process down; there is no crashed-peer cleanup (`lwlock.zig` module comment).

For the transactional meaning of snapshots and XIDs see [14 Transactions](14-Transactions.md); for buffer replacement details see [11 Storage Layer](11-Storage-Layer.md); for the background threads' I/O work see [18 Background Workers](18-Background-Workers.md).

## Responsibilities

- Accept connections on TCP/Unix listeners and run each client on its own thread (`Postmaster.acceptOne`, `Postmaster.backendThreadMain`).
- Maintain the backend registry: slot index = synthetic PID, random cancel key, reaping of finished threads (`Postmaster.reapFinished`).
- Route CancelRequest packets from a short-lived thread to the target backend's atomic `cancel_requested` flag (`Postmaster.requestCancel`).
- Orderly shutdown from a signal handler using only async-signal-safe operations (atomic store + eventfd write in `Postmaster.requestShutdown`).
- Provide lock primitives with explicit fairness and lost-wakeup guarantees (`LWLock.acquire`, `LWLock.release`, `ConditionVariable.prepareToSleep` / `sleep` / `cancelSleep`).
- Protect shared buffers with a 64-bit atomic state word per descriptor (pin count, usage count, flags, content lock) and 128 partitioned mapping LWLocks (`BufferPool.readBufferStrategy`, `BufferPool.lockBuffer`).
- Serialize XID assignment and snapshot computation with `XidGenLock` and `ProcArrayLock` (`XidGen.assign`, `ProcArray.getSnapshotData`).
- Block a writer on a concurrent transaction and detect deadlock cycles (`xact.Backend.waitForXact`).
- Propagate catalog changes between threads via a sequence-numbered shared invalidation queue (`SharedInvalidationQueue.send`, `BackendCache.acceptInvalidations`).
- Run checkpoints, background writes and WAL flushes on dedicated threads coordinated through a mutex + condition variable request queue (`Checkpointer.requestCheckpoint`, `Checkpointer.checkpointerMain`).

## Processing flow

### Thread topology

```mermaid
flowchart TD
    PM["Postmaster.run: acceptLoop"] -->|"poll listen_fds + wakeup_fd"| ACC["Postmaster.acceptOne"]
    ACC -->|"std.Thread.spawn"| BTM["backendThreadMain"]
    BTM --> SERVE["backend.zig: serve"]
    SERVE -->|"sets threadlocal current"| LOOP["serveInner message loop"]
    LOOP -->|"Handler.handle_message"| XB["xact.Backend statement protocol"]
    XB --> SH["xact.Shared"]
    SH --> POOL["bufmgr.BufferPool"]
    SH --> PA["xid.ProcArray + ProcArrayLock"]
    SH --> XG["xid.XidGen + XidGenLock"]
    SH --> INV["relcache.SharedInvalidationQueue"]
    SH --> WG["wait_edges + wait_gen futex"]
    CK["Checkpointer.start"] --> CKM["checkpointerMain thread"]
    CK --> BGW["bgwriterMain thread"]
    CK --> WW["walwriterMain thread"]
    CKM -->|"hooks.flush_buffers"| POOL
    BGW -->|"hooks.bgwriter_write"| POOL
    PM -->|"reapFinished: join + free"| BTM
    SIG["onShutdownSignal"] -->|"requestShutdown"| PM
```

The postmaster thread is the only thread that frees `Backend` memory: `backendThreadMain` merely marks its slot `done` (or sets its heap-allocated overflow `done_flag`) under `Postmaster.mutex`, and the next `acceptLoop` iteration calls `reapFinished`, which joins the thread, calls `Backend.deinit` and destroys it. The `poll` in `acceptLoop` uses a 1000 ms timeout, so finished threads are reaped at least once per second even without new connections.

### LWLock acquire and release under contention

```mermaid
sequenceDiagram
    participant T1 as "Holder thread"
    participant L as "LWLock"
    participant T2 as "Waiter thread"
    T2->>L: "tryAcquire fails, state held"
    T2->>L: "acquireSlow: queue_lock.lock"
    T2->>L: "re-check tryAcquireLocked, still held"
    T2->>L: "enqueue stack Waiter at tail"
    T2->>L: "fetchOr waiters_bit"
    T2->>L: "grantQueuedLocked, nothing grantable"
    T2->>L: "queue_lock.unlock"
    T2->>T2: "futexWait on waiter.granted"
    T1->>L: "release: next has waiters_bit"
    T1->>L: "releaseSlow: queue_lock.lock"
    T1->>L: "store released state"
    T1->>L: "grantQueuedLocked: grant head, store state"
    T1->>T2: "granted = 1, futexWake"
    T2->>T2: "returns owning the lock"
```

Ownership is handed off: the releaser records the waiter's hold in the state word before waking it, so the woken thread never re-runs a CAS.

### Row-lock wait with deadlock detection

```mermaid
sequenceDiagram
    participant B as "xact.Backend waitForXact"
    participant C as "Clog"
    participant W as "Shared.wait_lock"
    participant P as "ProcArrayLock"
    participant G as "Shared.wait_gen"
    B->>C: "getStatus xid"
    C-->>B: "in_progress"
    B->>W: "lock, wait_edges slot = xid"
    B->>P: "detectCycleLocked: findSlotByXid shared"
    B->>W: "unlock"
    B->>B: "victim and timeout elapsed: raise 40P01"
    B->>G: "load gen"
    B->>C: "re-check getStatus"
    B->>G: "futexWaitTimeout gen, up to 100 ms"
    G-->>B: "woken by wakeXactWaiters at any txn end"
    B->>W: "clearWaitEdge after xid finished"
```

## Key files

| file | role |
|---|---|
| `src/backend/storage/lmgr/lwlock.zig:LWLock` | Shared/exclusive FIFO lock: atomic fast path, futex-parked waiter queue |
| `src/backend/storage/lmgr/lwlock.zig:SpinLock` | Test-and-set lock with `spinLoopHint`, yielding after 100 spins |
| `src/backend/storage/lmgr/lwlock.zig:Mutex` | Three-state futex mutex (0 free, 1 held, 2 held with waiters) |
| `src/backend/storage/lmgr/lwlock.zig:ConditionVariable` | PostgreSQL prepare/sleep/cancel protocol plus `wait(mutex)` |
| `src/backend/storage/lmgr/lwlock.zig:Latch` | Atomic flag + eventfd so a thread can `poll` its latch and socket together |
| `src/backend/postmaster/postmaster.zig:Postmaster` | Accept loop, slot registry, cancel dispatch, shutdown and reaping |
| `src/backend/tcop/backend.zig:Backend` | Per-connection thread state; atomic cancel and terminate flags |
| `src/backend/tcop/backend.zig:serve` | Thread body: binds thread-locals, startup handshake, message loop |
| `src/backend/storage/buffer/bufmgr.zig:BufferPool` | Shared buffers; partitioned mapping locks; clock-sweep victim search |
| `src/backend/storage/buffer/bufmgr.zig:BufferDesc` | 64-bit atomic state word plus per-buffer `wait_cv` |
| `src/backend/access/transam/xid.zig:XidGen` | Atomic next full XID guarded by `XidGenLock` for assignment |
| `src/backend/access/transam/xid.zig:ProcArray` | Per-backend `Proc` slots under `ProcArrayLock`; snapshots and horizons |
| `src/backend/access/transam/xact.zig:Shared` | Cluster-wide heap-resident shared state, waits-for graph |
| `src/backend/access/transam/xact.zig:Backend` | Per-backend transaction state machine, `waitForXact` |
| `src/backend/postmaster/checkpointer.zig:Checkpointer` | Checkpointer, bgwriter, walwriter threads and request queue |
| `src/backend/utils/cache/relcache.zig:SharedInvalidationQueue` | Mutex-guarded append-only invalidation log |
| `src/backend/utils/cache/relcache.zig:BackendCache` | Per-thread relation cache drained by sequence number |

## Public API / entry points

```zig
// lwlock.zig
pub fn acquire(self: *LWLock, mode: LWLockMode) void
pub fn tryAcquire(self: *LWLock, mode: LWLockMode) bool
pub fn release(self: *LWLock, mode: LWLockMode) void
pub fn prepareToSleep(self: *ConditionVariable, st: *SleepState) void
pub fn sleep(self: *ConditionVariable, st: *SleepState) bool
pub fn cancelSleep(self: *ConditionVariable, st: *SleepState) bool
pub fn signal(self: *ConditionVariable) void
pub fn broadcast(self: *ConditionVariable) void
pub fn wait(self: *ConditionVariable, mutex: *Mutex) void
pub fn set(self: *Latch) void
pub fn wait(self: *Latch, timeout_ms: i32, socket_fd: std.posix.fd_t) WaitEvents

// postmaster.zig
pub fn run(self: *Postmaster) void
pub fn requestShutdown(self: *Postmaster) void
pub fn requestCancel(self: *Postmaster, pid: i32, key: i32) bool

// backend.zig
pub fn serve(backend: *Backend, handler: Handler, cancel: ?CancelDispatcher) void
pub threadlocal var current: ?*Backend = null;

// bufmgr.zig
pub fn readBufferStrategy(self: *BufferPool, loc: RelFileLocator, fork: ForkNumber, block: BlockNumber, ring: ?*StrategyRing) Error!Buffer
pub fn lockBuffer(self: *BufferPool, buf: Buffer, mode: LockMode) void
pub fn unlockBuffer(self: *BufferPool, buf: Buffer, mode: LockMode) void
pub fn waitSolePin(self: *BufferPool, buf: Buffer) void

// xid.zig
pub fn assign(self: *XidGen, ctx: ?*anyopaque, on_assign: ?*const fn (ctx: ?*anyopaque, xid: FullTransactionId) anyerror!void) !FullTransactionId
pub fn getSnapshotData(self: *ProcArray, alloc: std.mem.Allocator, xid_gen: *const XidGen, my_slot: ?usize) !Snapshot

// xact.zig
pub fn waitForXact(self: *Backend, xid: TransactionId) !void

// checkpointer.zig
pub fn start(self: *Checkpointer) !void
pub fn requestCheckpoint(self: *Checkpointer, kind: CheckpointKind, wait: bool) void
```

## Key data structures

### `LWLock`

`src/backend/storage/lmgr/lwlock.zig:LWLock` (line 151)

```zig
pub const LWLock = struct {
    // State word layout (simplified from PostgreSQL's; not persisted):
    //   bits 0..29 : shared holder count
    //   bit  30    : exclusive held
    //   bit  31    : waiters queued (fast path must not barge)
    const shared_mask: u32 = (1 << 30) - 1;
    const excl_bit: u32 = 1 << 30;
    const waiters_bit: u32 = 1 << 31;

    state: std.atomic.Value(u32) = .init(0),
    /// Guards the wait queue and slow-path state transitions.
    queue_lock: SpinLock = .{},
    queue_head: ?*Waiter = null,
    queue_tail: ?*Waiter = null,
    tranche: Tranche = .main,
    /// Optional name for diagnostics (PostgreSQL tranche name analogue).
    name: []const u8 = "",

    const Waiter = struct {
        mode: LWLockMode,
        /// Futex word: 0 = waiting, 1 = granted.
        granted: std.atomic.Value(u32) = .init(0),
        next: ?*Waiter = null,
    };
```

- `state` packs the holder count (bits 0..29), exclusive bit 30, and `waiters_bit` 31. While `waiters_bit` is set, `tryAcquire` returns false even if the lock is momentarily free: new arrivals never barge past the queue.
- `queue_lock` (a `SpinLock`) guards `queue_head`/`queue_tail` and every slow-path state transition, so grant decisions see a consistent state-plus-queue pair.
- `Waiter` nodes live on the waiting thread's stack (`acquireSlow` declares `var waiter`); the per-waiter `granted` word is the futex the thread parks on.
- Invariant: `waiters_bit` is set iff the queue is non-empty after any `grantQueuedLocked` (it clears the bit when the queue drains). `grantQueuedLocked` grants either one exclusive waiter or a run of consecutive shared waiters at the head.
- `tranche` (`Tranche` enum: `buffer_content`, `wal_insert`, `proc_array`, `xact`, ...) and `name` are diagnostic only.

### `ConditionVariable` and `Latch`

`src/backend/storage/lmgr/lwlock.zig:ConditionVariable` (line 372)

```zig
pub const ConditionVariable = struct {
    queue_lock: SpinLock = .{},
    queue_head: ?*Waiter = null,
    queue_tail: ?*Waiter = null,

    const Waiter = struct {
        /// Futex word: 0 = waiting, 1 = signaled.
        signaled: std.atomic.Value(u32) = .init(0),
        next: ?*Waiter = null,
    };

    /// Per-waiter sleep state; allocate on the waiting thread's stack.
    pub const SleepState = struct {
        waiter: Waiter = .{},
        prepared: bool = false,
    };
```

`src/backend/storage/lmgr/lwlock.zig:Latch` (line 508)

```zig
pub const Latch = struct {
    is_set: std.atomic.Value(bool) = .init(false),
    event_fd: std.posix.fd_t = -1,
```

- A waiter enqueues in `prepareToSleep` *before* releasing whatever protects the condition, so a signal sent in between is not lost. `cancelSleep` returns false when a signal already dequeued the node.
- `signal` and `broadcast` store `signaled` and call `futexWake` while still holding `queue_lock`, because the waiter's node is on its stack and may be reused the moment it observes the signal.
- `Latch.set` writes the eventfd only on the false-to-true transition of `is_set`; `Latch.wait` polls the eventfd and an optional socket and reports `latch_set`, `socket_readable` or `timeout` in `WaitEvents`.

### `Postmaster` registry

`src/backend/postmaster/postmaster.zig:Slot` and `Postmaster` (lines 47, 53)

```zig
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
```

- `slots` has `max_connections` entries; the slot index plus one is the synthetic PID sent in BackendKeyData. All slot and `overflow` access is under `mutex`.
- `overflow` holds threads accepted when no slot was free. They still run `serve` so a CancelRequest can be dispatched, but a real startup gets FATAL 53300 because `Backend.admitted` is false. Each overflow entry signals completion through a heap-allocated `done` atomic created before spawn.
- `shutdown_requested` + `wakeup_fd` (an eventfd included in the accept loop's poll set) let any thread or the signal handler stop the loop immediately.

### `Backend` (connection thread state)

`src/backend/tcop/backend.zig:Backend` (line 118)

```zig
pub const Backend = struct {
    allocator: std.mem.Allocator,
    conn: pqcomm.Conn,
    /// Synthetic PID sent in BackendKeyData (= registry slot id).
    pid: i32,
    cancel_key: i32,
    /// Set by a CancelRequest naming this backend (design/05 section 5);
    /// the executor polls it at interrupt check points.
    cancel_requested: std.atomic.Value(bool) = .init(false),
    /// Set on postmaster shutdown; message loop exits at next boundary
    /// (the socket is also shutdown() to unblock a parked read).
    terminate_requested: std.atomic.Value(bool) = .init(false),

    /// False when max_connections was already reached at accept time:
    /// the connection is still serviced far enough to dispatch a
    /// CancelRequest, but a real startup gets FATAL 53300, as in
    /// PostgreSQL (which checks in the backend, not the postmaster).
    admitted: bool = true,

    session: guc.Session,
    user_name: []const u8 = "",
    database_name: []const u8 = "",
    application_name: []const u8 = "",
    /// ReadyForQuery transaction status byte: 'I', 'T', or 'E'.
    tx_status: u8 = 'I',
    /// Handler-owned per-connection state (set on first message,
    /// released from Handler.on_close).
    handler_state: ?*anyopaque = null,
```

- Only `cancel_requested` and `terminate_requested` are touched by other threads; both are atomics written with `.release` and read with `.acquire`. Everything else belongs to the owning thread.
- `requestTerminate` sets the flag and calls `conn.shutdownFd()` so a thread blocked in a socket read returns; the message loop checks `terminate_requested` before each `readMessage`.
- `serve` binds `current = backend` and `guc.current = &backend.session` (both `threadlocal`) for the thread's lifetime and clears them on exit.

### `BufferDesc` and `BufferPool`

`src/backend/storage/buffer/bufmgr.zig:BufferDesc` (line 127)

```zig
pub const BufferDesc = struct {
    tag: BufferTag = .{
        .loc = .{ .spc_oid = 0, .db_oid = 0, .rel_oid = 0 },
        .fork = .invalid,
        .block = smgr_mod.InvalidBlockNumber,
    },
    buf_id: u32 = 0, // 0-based index
    state: std.atomic.Value(u64) = .init(0),
    /// Content-lock and I/O waiters (PostgreSQL lock_waiters queue +
    /// per-buffer I/O condition variable, combined).
    wait_cv: lwlock.ConditionVariable = .{},
```

`src/backend/storage/buffer/bufmgr.zig:BufferPool` (line 191)

```zig
pub const BufferPool = struct {
    allocator: std.mem.Allocator,
    smgr: *StorageManager,
    nbuffers: u32,
    descs: []BufferDesc,
    blocks: []align(BLCKSZ) u8, // nbuffers * BLCKSZ, page-aligned base
    partitions: [NUM_BUFFER_PARTITIONS]Partition,
    next_victim: std.atomic.Value(u32) = .init(0),
    /// Serializes relation extension (PG's relation extension lock,
    /// simplified to one pool-wide mutex).
    extend_lock: lwlock.Mutex = .{},
    wal_hook: ?WalFlushHook = null,
    data_checksums: bool = false,
```

- `state` is PostgreSQL 19's 64-bit word: pin count (bits 0..17), usage count (18..21, capped at `BM_MAX_USAGE_COUNT` = 5), flags (22..33, including the header spinlock `BM_LOCKED`, `BM_DIRTY`, `BM_VALID`, `BM_TAG_VALID`, `BM_IO_IN_PROGRESS`, `BM_PIN_COUNT_WAITER`, `BM_LOCK_HAS_WAITERS`), share-lock count (34..51), share-exclusive bit 52 and exclusive bit 53. There is no separate content LWLock.
- `wait_cv` is shared by content-lock waiters, I/O waiters and the sole-pin waiter of `waitSolePin`; wakers always `broadcast`, so each waiter re-checks its own condition.
- `partitions` holds 128 `Partition`s, each an `LWLock` named "buffer mapping" plus its own hash map from `BufferTag` to buffer index; a tag's partition is `hash % NUM_BUFFER_PARTITIONS`.
- `next_victim` is the clock hand, advanced with `fetchAdd` so concurrent sweepers never contend on a lock.
- Invariant: a buffer found in the mapping table may be pinned only while the partition lock is held (`readBufferStrategy` pins before releasing the shared partition lock); otherwise it could be recycled between lookup and pin.

### `XidGen`, `Proc`, `ProcArray`

`src/backend/access/transam/xid.zig:XidGen` (line 143), `Proc` (line 205), `ProcArray` (line 241)

```zig
pub const XidGen = struct {
    next_full_xid: std.atomic.Value(u64),
    lock: lwlock.LWLock = lwlock.LWLock.init(.xact, "XidGenLock"),
    /// Oldest XID still needed (datfrozenxid horizon), for wraparound
    /// limits. Updated by vacuum/checkpoint machinery.
    oldest_xid: std.atomic.Value(u32) = .init(FirstNormalTransactionId),
```

```zig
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

```zig
pub const ProcArray = struct {
    procs: []Proc,
    lock: lwlock.LWLock = lwlock.LWLock.init(.proc_array, "ProcArrayLock"),
    alloc: std.mem.Allocator,
```

- `next_full_xid` is atomic so `peekNextXid` can read it without the lock, but `assign` holds `XidGenLock` exclusive across read-advance-store and the `on_assign` callback, which publishes the XID into the proc slot (`ProcArray.setXid`, taking `ProcArrayLock` exclusive) and extends CLOG. Lock order is therefore XidGenLock then ProcArrayLock.
- `getSnapshotData` holds `ProcArrayLock` shared while scanning `procs`; it also writes the caller's own `xmin` once per transaction, which is safe because each slot is written only by its owning thread.

### `Shared` (cluster state) and waits-for graph

`src/backend/access/transam/xact.zig:Shared` (line 110)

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

- `wait_edges` has `max_backends` entries indexed by proc slot; it is read and written only under `wait_lock`.
- `wait_gen` is a single generation counter used as a futex word: `wakeXactWaiters` increments it and wakes all waiters at every commit or abort, so waiters cannot sleep through the end of the transaction they wait for (they load `gen` before the final CLOG re-check).

### `Checkpointer`

`src/backend/postmaster/checkpointer.zig:Checkpointer` (line 75)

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
```

- `request_lock` guards `pending_requests`, `pending_kind`, `completed` and the `last_*` fields; `request_cv` is broadcast whenever a request arrives or a checkpoint completes.
- A requester with `wait = true` records `target = completed + 1` and sleeps until `completed >= target` or `stop_flag` is set. A pending `.shutdown` kind sticks until consumed.
- `control_lock` serializes writes of `control_data` to pg_control (`createCheckPoint`, `updateState`).

### `SharedInvalidationQueue` and `BackendCache`

`src/backend/utils/cache/relcache.zig:SharedInvalidationQueue` (line 110), `BackendCache` (line 144)

```zig
pub const SharedInvalidationQueue = struct {
    mutex: @import("../../storage/lmgr/lwlock.zig").Mutex = .{},
    messages: std.ArrayList(InvalidationMessage) = .empty,
    next_seq: u64 = 1,
    alloc: std.mem.Allocator,
```

```zig
pub const BackendCache = struct {
    alloc: std.mem.Allocator,
    db_oid: Oid,
    by_oid: std.AutoHashMap(Oid, *Relation),
    last_inval_seq: u64 = 0,
```

- The queue is shared and mutex-protected; each `BackendCache` is owned by one thread and needs no lock. `last_inval_seq` records the highest sequence number already processed, so `acceptInvalidations` never applies a message twice.

## Internal structure

### Lock hierarchy and nesting seen in the code

```mermaid
flowchart LR
    XG["XidGenLock exclusive"] -->|"on_assign: setXid"| PA["ProcArrayLock"]
    WL["Shared.wait_lock"] -->|"findSlotByXid shared"| PA
    HDR["BM_LOCKED header bit"] -->|"getVictim removes old mapping"| PART["partition LWLock exclusive"]
    PART -->|"pin while held"| PIN["pinDesc CAS"]
    EXT["BufferPool.extend_lock"] -->|"readBuffer"| PART
    REQ["Checkpointer.request_lock"] -->|"request_cv.wait"| CV["ConditionVariable"]
```

- **XID assignment:** `XidGenLock` (exclusive) then `ProcArrayLock` (exclusive, inside `ProcArray.setXid`), then CLOG extension and possibly a WAL insert, all inside the callback (`xact.Backend.ensureXid`).
- **Deadlock check:** `wait_lock` then `ProcArrayLock` shared (`findSlotByXid`). `finishTransaction` calls `ProcArray.endTransaction` first and takes `wait_lock` only after `ProcArrayLock` is released, which is why there is no inversion (comment on `xact.zig:findSlotByXid`).
- **Buffer replacement:** `getVictim` claims a buffer with one CAS that sets `BM_LOCKED` and adds a pin, flushes it if dirty while holding the header bit, then takes the old tag's partition lock exclusive to remove the mapping. `readBufferStrategy` then takes the new tag's partition lock exclusive, re-checks for a racing insert of the same tag, and on a lost race releases its victim and pins the winner.
- **Synchronous reads happen outside all locks:** after inserting the mapping with `BM_TAG_VALID | BM_IO_IN_PROGRESS`, the partition lock and header bit are dropped before `smgr.readBlock`. Concurrent readers of the same tag find the mapping, pin, and park in `waitIo` on `wait_cv` until the reader clears `BM_IO_IN_PROGRESS` and broadcasts.
- **Content locks:** `lockBuffer` tries a CAS, otherwise `prepareToSleep`, sets `BM_LOCK_HAS_WAITERS`, retries, and sleeps; `unlockBuffer` broadcasts only if `BM_LOCK_HAS_WAITERS` was set. The flag is never cleared on unlock, so after the first contention every unlock of that buffer broadcasts.

### Startup and shutdown of threads

- `Postmaster.run` installs SIGINT/SIGTERM handlers (`onShutdownSignal` calls `requestShutdown`) and sets SIGPIPE to ignored so writes to dead sockets return EPIPE.
- `shutdownBackends` calls `requestTerminate` on every slot and overflow backend under `mutex`, then loops `reapFinished` with 10 ms sleeps until no backend remains, then unlinks Unix socket files. This is PostgreSQL's immediate-shutdown shape; in-progress transactions are not waited for (module comment).
- `Checkpointer.stop` sets `stop_flag`, broadcasts `request_cv` to release waiting requesters, and joins the three threads. `checkpointerMain` polls every 100 ms because `ConditionVariable` has no timed wait; `bgwriterMain` and `walwriterMain` sleep `bgwriter_delay_ms` / `wal_writer_delay_ms` between rounds.
- The walwriter thread also feeds the max_wal_size trigger by calling `notifyWalInserted` with the current insert position each round.

### Commit ordering across threads

`xact.Backend.commitInternal` writes the commit WAL record, flushes it if synchronous commit is wanted (forced when relation files must be deleted), marks CLOG committed, and only then calls `finishTransaction`, which clears the proc slot, clears this slot's wait edge, bumps `wait_gen`, and sends queued relcache invalidations. Other threads therefore see the XID as committed in CLOG no later than they stop seeing it as running in a snapshot.

## Edge cases and invariants

- **No barging in LWLocks:** `tryAcquire` returns false whenever `waiters_bit` is set, even if the lock is grantable; it is therefore not a pure "is it free" probe. This is stricter than PostgreSQL and prevents writer starvation (`lwlock.zig` module comment).
- **Lost-wakeup guard in `acquireSlow`:** after enqueueing and setting `waiters_bit`, the waiter itself runs `grantQueuedLocked`, covering a holder that released via the fast path between the re-check and setting the bit.
- **Publish before wake:** `grantQueuedLocked` stores the new state before waking any waiter, so a woken holder that releases immediately decrements the correct counts.
- **Spinning:** `SpinLock.lock` and `BufferPool.lockHeader` spin with `spinLoopHint` for 100 iterations, then `std.Thread.yield` and restart the count. `SpinLock` is not suitable for `ConditionVariable.wait`, which needs a `Mutex` that can be released while sleeping.
- **Futex waits are spurious-safe:** `futexWait` may return on mismatch or spuriously; every caller loops on its condition (`waiter.granted`, `signaled`, mutex state).
- **max_connections overflow:** connections beyond `max_connections` are still given a thread (tracked in `overflow`) so CancelRequest packets work; real startups on them get "sorry, too many clients already" (SQLSTATE 53300) from `serveInner`. `xact.Backend.init` raises the same error if `ProcArray.registerBackend` finds no free proc slot.
- **Cancel flag has no reader yet:** `Postmaster.requestCancel` validates the PID range and compares `cancel_key`, then sets `Backend.cancel_requested`. Its doc comment says the executor polls it, but no code under `src/` reads `cancel_requested` in this snapshot, so cancellation currently has no effect on a running query. Cancel keys come from `getrandom`, with a clock-based fallback.
- **Deadlock victim choice:** `detectCycleLocked` follows slot to waited XID to holder slot and returns the highest slot number in the cycle; only that backend raises `deadlock detected` (40P01), and only once `deadlock_timeout_ms` (default 1000) has elapsed since it started waiting. Others keep waiting and are woken when the victim aborts. The walk is bounded by `wait_edges.len` iterations. A backend without an XID can never be a cycle member.
- **Wait slices:** `waitForXact` sleeps at most `min(deadlock_timeout_ms, 100)` ms per iteration, so it re-reads CLOG and re-checks the graph at least every 100 ms even without a wake.
- **XID wraparound:** `XidGen.assign` returns `WraparoundStopLimit` when the next XID is between `oldest_xid + 2^31 - 1,000,000` and `oldest_xid`; `ensureXid` maps it to "database is not accepting commands to avoid wraparound data loss". On callback failure the XID is still consumed.
- **Snapshot race tolerance:** `getSnapshotData` skips any slot XID that is not before `xmax` (`nextXid`), treating it as a stale read racing assignment. Since assignment publishes under `XidGenLock` while snapshots read under `ProcArrayLock`, this ordering argument mirrors PostgreSQL's.
- **Buffer pins:** `pinDesc` asserts the pin count stays below the 18-bit maximum. `dropBuffers` refuses (`error.BufferPinned`) rather than waits when a buffer of the dropped relation is pinned. `getVictim` gives up with `NoBufferAvailable` after `nbuffers * (BM_MAX_USAGE_COUNT + 2)` probes.
- **Sole-pin wait:** `unpinBuffer` broadcasts `wait_cv` when `BM_PIN_COUNT_WAITER` is set and the previous count was at most 2; `waitSolePin` sets the flag after `prepareToSleep` and re-checks to avoid missing that wake.
- **Relation extension** is serialized pool-wide by `extend_lock`, not per relation.
- **Invalidation queue growth:** `SharedInvalidationQueue.messages` is append-only; nothing in `relcache.zig` trims it, and `drainSince` copies and scans the whole list under the mutex on every call. Messages for other databases are skipped but still advance `last_inval_seq`.
- **Checkpoint failure** is logged and still increments `completed` and broadcasts `request_cv`, so waiting requesters are released rather than hanging. Timeout-driven checkpoints are skipped when the WAL insert position has not moved past `last_checkpoint_lsn`.
- **bgwriter adaptivity:** the per-round page quota doubles (up to 4x `bgwriter_lru_maxpages`) when a round fills it and halves back toward the base when a round writes nothing.

Sources:
- src/backend/storage/lmgr/lwlock.zig
- src/backend/postmaster/postmaster.zig
- src/backend/tcop/backend.zig
- src/backend/postmaster/checkpointer.zig
- src/backend/storage/buffer/bufmgr.zig
- src/backend/access/transam/xid.zig
- src/backend/access/transam/xact.zig
- src/backend/utils/cache/relcache.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
