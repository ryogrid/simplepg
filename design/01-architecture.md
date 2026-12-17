# simplepg — Architecture

This document describes the overall architecture of simplepg and, in
particular, every place where PostgreSQL's multiprocess design must change
because simplepg is **one process with one thread per backend/session**.
Subsystem-internal design (buffer pool, WAL, executor, planner, B-tree,
lock manager, catalogs) is covered by later documents; this document fixes
the frame they all hang from.

Conventions: PostgreSQL paths are relative to `postgres/src/` in the
submodule (PostgreSQL 19.0). "Backend" means a client session, whether
implemented by a PostgreSQL process or a simplepg thread.

## 1. Component map

The component structure mirrors PostgreSQL's:

| PostgreSQL component | simplepg counterpart | Notes |
|---|---|---|
| postmaster (`backend/postmaster/postmaster.c`) | Listener + session-thread spawner (`src/postmaster/`) | No `fork()`; see section 2. |
| Backend process (`backend/tcop/postgres.c`, `PostgresMain`) | Backend thread running the same main loop | One per connection. |
| Checkpointer (`backend/postmaster/checkpointer.c`) | Checkpointer thread | Minimal duties; section 7. |
| Background writer (`backend/postmaster/bgwriter.c`) | BGWriter thread | Minimal duties; section 7. |
| WAL writer (`backend/postmaster/walwriter.c`) | WAL writer thread (`02-storage-and-wal.md` section 7.3) | Periodic WAL flush; group-commit tuning remains an open question. |
| Autovacuum launcher/workers | Autovacuum-lite thread (proposed, `03-transactions-and-mvcc.md` section 4) | Not the PostgreSQL fleet; one thread vacuuming by dead-tuple counters. |
| Startup process (recovery) | Recovery phase in the main thread before listening | Section 8. |
| Shared memory (`backend/storage/ipc/shmem.c`, `ipci.c`) | Shared heap structures allocated at startup | Section 3. |
| Planner (`backend/optimizer/`) | Same, reduced to supported node types | Separate doc. |
| Executor (`backend/executor/`) | Same, reduced | Separate doc. |
| Access methods (`backend/access/heap`, `.../nbtree`, `.../transam`) | Same, reduced | Separate docs. |
| Storage manager (`backend/storage/smgr`, `.../buffer`, `.../file`, `.../freespace`) | Same, synchronous I/O only | No AIO. |
| WAL (`backend/access/transam/xlog*.c`) | Same record format and redo structure | Separate doc. |
| Parser (`backend/parser/gram.y`, `scan.l`) | flex/bison-generated C, reduced grammar, called via C ABI | Separate doc. |
| libpq protocol handling (`backend/libpq/`) | Ported into the backend thread | Wire-compatible per overview §5.1. |

Directory mapping (PostgreSQL → simplepg) follows the same shape so paths
stay predictable, e.g. `backend/executor/execMain.c` →
`src/backend/executor/exec_main.zig`, `include/storage/bufpage.h` →
`src/include/storage/bufpage.zig`. Exact file-by-file mapping is recorded
in each subsystem doc as it is written.

## 2. Postmaster: from process supervisor to listener + thread spawner

PostgreSQL's postmaster does four jobs: listen for connections, fork
backends and auxiliary processes, supervise them (restart on crash,
shutdown sequencing), and own shared memory creation. In simplepg:

- **Listening** is unchanged in substance: TCP socket(s) and/or Unix socket,
  accept loop, read the startup packet. `SSLRequest` and `GSSENCRequest`
  are refused (`N` response), as a PostgreSQL server without SSL does.
  `CancelRequest` is handled by looking up the target backend thread by
  (PID, secret key) pair — see section 6.3 for what "PID" means here.
- **Spawning**: on a valid startup packet, the postmaster allocates a
  `Backend` slot (section 3.2), creates a thread running `PostgresMain`
  with that slot, and hands it the connected socket. There is no fork, so
  there is no copy-on-write snapshot of postmaster state to worry about —
  but conversely, everything the backend thread touches that is not
  explicitly per-backend is *shared*, which is the central hazard of this
  design (section 4).
- **Supervision** mostly disappears, and what remains changes character:
  - A backend thread that hits a PostgreSQL-`FATAL`-equivalent condition
    exits the thread and closes its socket; the server keeps running.
  - A PostgreSQL-`PANIC`-equivalent condition (shared-state corruption,
    WAL write failure, buffer-pool invariant violation) cannot be contained
    by killing one thread, because shared structures may already be
    inconsistent and other threads may be mid-operation on them. The only
    sound response is the one PostgreSQL effectively takes after a backend
    crash — stop everything and recover from WAL — which in one process
    means: log, flush what is safely flushable, and `exit` the whole
    process (letting an external supervisor or the operator restart it into
    recovery). This is a deliberate, documented weakening versus
    PostgreSQL, mitigated by Zig memory safety (overview principle 4).
  - Shutdown: `SIGINT`/`SIGTERM` to the process requests fast/smart
    shutdown: stop accepting, ask backend threads to finish/abort, run a
    final checkpoint, exit. The signal handler itself only sets an atomic
    flag and wakes the accept loop (section 6.1); it never touches locks
    or allocators.
- **Shared memory creation** becomes ordinary heap allocation of the shared
  structures (section 3) before any thread starts, plus initialization of
  their locks. There is no `shmget`/`mmap(MAP_SHARED)`, no shared-memory
  segment sizing, and no `PGSharedMemoryCreate` equivalent. Sizing
  parameters that PostgreSQL derives from `shared_buffers` etc. still
  exist as configuration, but they size heap arrays.

`max_connections` still exists: it sizes the backend-slot array and bounds
concurrent sessions; excess connections get PostgreSQL's
`FATAL: sorry, too many clients already` (SQLSTATE 53300).

## 3. Shared state: shared memory → shared heap

### 3.1 What is shared

Everything PostgreSQL puts in shared memory remains shared, with the same
logical contents, because the algorithms assume it:

- Buffer pool: buffer descriptors (`BufferDesc` array), buffer blocks
  (8 KB pages), buffer mapping hash table, buffer strategy (clock-sweep)
  state, `BufferLocks` partitioning.
- WAL buffers and insert locks, `XLogCtl`, WAL insert position state.
- Lock manager: lock hash table, proc lock hash, deadlock-check state.
- Proc array: `PGPROC` entries, `ProcArray` (running transaction IDs,
  snapshot computation), `XactTop` / next XID counters, commit timestamp
  state if kept.
- CLOG (`pg_xact` SLRU), subtransaction SLRU if subtransactions are in
  scope, multixact SLRU if row-locking of the same tuple by multiple
  transactions is supported (it must be, for `SELECT ... FOR UPDATE`
  semantics under contention — or the design must state how it avoids
  multixacts; open question).
- Shared catalog caches' invalidation queue (`sinval`): in PostgreSQL this
  broadcasts cache-invalidation messages through shared memory. With
  threads it remains a shared queue with the same message format, consumed
  by backend threads at the same points (command start, lock acquisition).
  The mechanism is kept because catalog-cache coherence logic depends on
  *when* invalidations are processed, not just that they arrive.
- Checkpointer/bgwriter shared state (`CheckpointerShmem`, `BgWriterShmem`),
  statistics counters if kept, `ControlFile` image.

### 3.2 Backend slots (`PGPROC` and friends)

PostgreSQL's `PGPROC` is the per-backend shared-memory record: transaction
ID, snapshot xmin, lock waits, latch, etc. simplepg keeps a `Backend`
struct per slot in a fixed array sized by `max_connections` (+ slots for
background threads that need one, e.g. checkpointer). Each backend thread
owns exactly one slot for its lifetime; `MyProc` becomes a thread-local
pointer to that slot (section 4). Slot allocation/release is protected by
a mutex; the fast path (reading other slots for snapshot computation)
follows PostgreSQL's locking discipline (`ProcArrayLock` in shared mode)
translated to a reader-writer lock.

### 3.3 Synchronization primitives

PostgreSQL layers its own primitives over shared memory: spinlocks
(`slock_t`), LWLocks, semaphores (for heavyweight lock waits and latches),
and condition variables. The mapping to Zig / POSIX threads:

| PostgreSQL primitive | simplepg replacement | Rationale |
|---|---|---|
| Spinlock (`SpinLockAcquire/Release`) | `std.Thread.Mutex` in its fast (futex-based) form, or a thin atomic spin-then-futex lock | Critical sections are the same tiny ones; a pure spinlock burns CPU under contention with many threads on few cores, and there is no cross-process requirement. Where PostgreSQL relies on spinlock semantics for *interrupt* masking (signal handlers), see section 6. |
| LWLock | Futex-based shared/exclusive lock per `02-storage-and-wal.md` section 3.3, with the same tranche/name structure | Same shared/exclusive semantics. PostgreSQL's LWLock fairness and deadlock-avoidance conventions (lock ordering) are preserved as coding rules; the implementation need not replicate the wait queue exactly. |
| Semaphore waits (`PGSemaphoreLock`, proc semaphore) | Per-backend condition variable + mutex, i.e. a latch (below) | PostgreSQL itself moved most waits to latches. |
| Latch (`WaitLatch`, `SetLatch`) | Per-backend latch: atomic flag + condition variable (or futex) + socket-poll integration | Backend threads must wait simultaneously on: client socket input, lock grants, WAL flush completion, cancel requests. PostgreSQL does this with `WaitEventSet` over latch + sockets. simplepg needs the same multiplexing; implementation options are in section 6.2. |
| Condition variable (`ConditionVariableBroadcast` etc.) | `std.Thread.Condition` with a mutex | Direct equivalent. |
| Atomics (`pg_atomic_uint32` etc.) | Zig `@atomicLoad`/`@atomicStore`/`@cmpxchgWeak` with explicit orderings | Memory ordering must be audited per site; PostgreSQL's `pg_memory_barrier` points are the guide. x86-64's strong model hides bugs that the code should not rely on hiding. |

Two PostgreSQL assumptions do **not** carry over and must be checked at
every ported site:

1. **"The other process might die holding this lock."** PostgreSQL has
   recovery paths for locks held by crashed backends (e.g. lock-manager
   cleanup on backend exit, `LWLock` held-at-crash handling via
   reinitialization). With threads, a thread that dies (panics) while
   holding a lock takes the process with it (section 2); there is no
   partial-cleanup path. Code ported from PostgreSQL that exists solely
   for crashed-peer cleanup is dropped, and the drop is noted.
2. **Signals as the wakeup/cancel channel.** PostgreSQL uses `SIGUSR1`
   (latch wakeup, sinval, procsignal), `SIGINT` (query cancel), `SIGTERM`
   (terminate backend), `SIGQUIT` (immediate shutdown). Threads cannot be
   individually signalled this way portably; section 6 replaces each use.

## 4. Process-global state that must become per-thread or synchronized

This is the largest mechanical risk in the port. PostgreSQL backend code
freely reads and writes process-global variables, safe because each backend
is a process. In simplepg every such global falls into exactly one of
three classes, and the port of each file must classify its globals:

### 4.1 Per-backend state → thread-local (`threadlocal var`)

State that is conceptually "this session's" becomes Zig `threadlocal`.
Representative examples (not exhaustive; each subsystem doc extends the
list for its files):

- `MyProc`, `MyBackendId`, `MyProcPid` (see 6.3), `MyDatabaseId`,
  `MyDatabaseTableSpace`, `MyStartTime`.
- Transaction state: `CurrentTransactionState` and the whole
  `xact.c` state block (`TopTransactionStateData` becomes per-thread),
  `CurrentCommandId`, snapshot stack (`FirstSnapshotSet`,
  `RegisteredSnapshots`), `ActiveSnapshot`.
- Memory context pointers: `CurrentMemoryContext`, `TopMemoryContext`,
  `ErrorContext`, `MessageContext`, `CacheMemoryContext`,
  `TopTransactionContext`, `CurTransactionContext` (section 5).
- Error handling state: the `PG_exception_stack` equivalent, `error_context_stack`,
  current error data being built (section 5.2).
- GUC state: the per-session values of all GUC variables
  (`statement_timeout`, `search_path`, `client_encoding`, ...). The GUC
  *definitions* are shared and immutable after startup; values are
  thread-local, with `SET`/`RESET`/transaction-local semantics preserved.
- Catalog caches: `RelCache` (relation cache), `SysCache`, typcache,
  plancache — per-backend in PostgreSQL, hence thread-local here, kept
  coherent via the shared sinval queue (3.1).
- Resource owners (`CurrentResourceOwner` stack), buffer pin tracking,
  `LocalBuffer` pool (temporary tables are out of scope, but the local
  buffer mechanism may still be dropped entirely — open question).
- Protocol state: input/output buffers (`PqRecvBuffer`, `PqSendBuffer`
  equivalents), `DoingCommandRead`, copy state, prepared-statement and
  portal hash tables.
- Parser/planner/executor working state: anything PostgreSQL keeps in
  globals during a query (`QueryDesc`, `EState` are heap objects already;
  the globals around them, e.g. `ExecutorStart` hooks, are not).
- `InterruptPending` flags: `QueryCancelPending`, `ProcDiePending`,
  `ClientConnectionLost` become per-backend atomics in the `Backend` slot
  (settable by other threads), checked at the same `CHECK_FOR_INTERRUPTS`
  points (section 6.2).

### 4.2 Shared state → synchronized shared structures

State that is genuinely global and mutable moves into the shared structures
of section 3 with explicit locking, even where PostgreSQL "got away with"
a plain global because only the postmaster or only one process wrote it:

- Next OID counter, next XID counter (already shared in PostgreSQL via
  `ShmemVariableCache`; stays shared).
- `ControlFile` image and checkpoint state.
- Configuration that is `PGC_POSTMASTER` context: read-only after startup,
  shared immutably — the one easy case.
- Statistics / activity reporting (`pg_stat_activity` backing data): if
  kept at all, it is the `Backend` slot array itself.
- Anything in PostgreSQL marked `static` inside a function that caches
  across calls within a backend (e.g. cached function pointers, one-time
  initialization flags): each must be audited — either it becomes
  thread-local (per-backend cache) or properly synchronized shared
  (immutable-after-init). Zig's lazy `std.once`-style initialization is
  used for the latter. **No unsynchronized mutable global may survive the
  port**; this is a review checklist item for every file.

### 4.3 Constants and immutable tables

Operator/type catalog bootstrap data, keyword tables, error-message tables,
lock conflict matrices, etc. are shared read-only. In Zig these are `const`
declarations; no synchronization needed.

### 4.4 The C parser boundary

The flex/bison-generated parser is C code with its own globals (scanner
state, `yylloc`, the parse tree being built, PostgreSQL's `base_yylex`
state). It must be built reentrant (`%option reentrant` for flex,
`%define api.pure` for bison) so each backend thread parses independently.
PostgreSQL's scanner is already largely reentrant (`yyscan_t`); the audit
for remaining globals (e.g. `scan_errposition` plumbing, literal-buffer
state) is part of the parser doc. Parse trees are Zig tagged-union nodes
allocated from a per-query arena; grammar actions call exported Zig
constructor functions through the C ABI (the working assumption in
`04-query-processing.md` section 2.3 and `07-development-process.md`
section 4; the alternative, C-struct trees converted after parsing,
remains open question 12 below). Either way, no parser state may leak
between threads.

## 5. Memory management and error handling

### 5.1 Memory contexts in Zig

PostgreSQL's memory contexts (`utils/mmgr/mcxt.c`, `aset.c`) provide:
hierarchical arenas, bulk reset/free at transaction and statement
boundaries, and — critically — the guarantee that error recovery can free
everything a failed operation allocated by resetting a context. The port
keeps the *model* and reimplements it on Zig allocators:

- A `MemoryContext` is a Zig struct wrapping an arena allocator
  (`std.heap.ArenaAllocator` over a backing allocator) plus parent/child
  links, a name, and reset/delete callbacks equivalent to PostgreSQL's.
- The standard context tree is preserved: `TopMemoryContext` →
  `ErrorContext`, `MessageContext`, `CacheMemoryContext`,
  `TopTransactionContext` → `CurTransactionContext`, per-query
  `ExecutorState` context, per-tuple contexts in executor nodes, etc.
  Context pointers are thread-local (4.1); each backend thread builds its
  own tree at session start.
- `palloc`/`pfree`/`repalloc` become allocator-taking APIs in Zig style
  where practical (`allocator.alloc(...)`), but hot paths ported closely
  from C may use a current-context convenience wrapper to keep the port
  readable. The rule: **allocation failure is an error, not a panic**
  (PostgreSQL raises `ERROR: out of memory`, SQLSTATE 53200); Zig
  `error.OutOfMemory` maps to it.
- Long-lived shared structures (buffer pool, lock tables) are allocated
  once at startup from a shared allocator and never freed; they are not
  part of any backend's context tree.
- Leak discipline: PostgreSQL tolerates small leaks into
  `CurTransactionContext` because it is reset at transaction end. The same
  tolerance applies here, with the same boundaries — which is why the
  context tree shape is preserved rather than "modernized" into
  fine-grained manual frees.

### 5.2 Errors: `ereport`/`longjmp` → Zig error unions

PostgreSQL error handling is non-local: `ereport(ERROR, ...)` longjmps to
the innermost `PG_TRY` block, typically the transaction-abort handler in
`PostgresMain`, unwinding through arbitrary C frames and relying on
memory-context reset + resource-owner cleanup to release state.

simplepg replaces this with Zig error unions, under these rules:

- Every function that can raise a PostgreSQL `ERROR` returns an error
  union. The error set is a single project-wide set (working name
  `PgError`) whose members correspond to error *classes* the caller might
  distinguish, plus a thread-local "current error" record carrying the
  full PostgreSQL error data: SQLSTATE, primary message, detail, hint,
  context, position, schema/table/column/constraint names — i.e. the
  fields of PostgreSQL's `ErrorData`. Raising an error = fill the
  thread-local record, return the error value. This mirrors how
  PostgreSQL itself separates the jump from the data.
- `PG_TRY`/`PG_CATCH` sites become `catch` blocks. The important ones:
  the main loop's transaction-abort handler, subtransaction rollback
  (if savepoints are in scope), and the handful of internal
  try/catch uses (e.g. in `COPY`, in index builds). Each ported site must
  be checked for cleanup that PostgreSQL performs in `PG_CATCH` *or
  relies on context reset for*; in Zig the cleanup must be explicit
  (`defer`/`errdefer` + context reset at the same boundaries).
- `ereport(FATAL)` (session-ending) becomes a distinguished error that
  unwinds to the top of the backend thread, which then closes the
  connection. `ereport(PANIC)` becomes a Zig panic / process abort path
  (section 2). `WARNING`/`NOTICE`/`INFO` are not errors: they format and
  send a protocol message immediately, as PostgreSQL does.
- `CHECK_FOR_INTERRUPTS` points become explicit checks returning a
  cancel/terminate error (section 6.2). This preserves PostgreSQL's
  cooperative-cancellation semantics: a query is only interrupted at the
  same points PostgreSQL would interrupt it.
- Assertions: PostgreSQL `Assert()` (enabled in assertion builds) maps to
  Zig `std.debug.assert`, active in `Debug`/`ReleaseSafe` builds. The
  default development build is `ReleaseSafe` or `Debug` so bounds checks
  and assertions are live; whether a `ReleaseFast` build is ever the
  deliverable is an open question. `elog(ERROR, "unrecognized ...")`
  defensive errors in PostgreSQL stay errors, not assertions, unless the
  input is provably internal.

The cost of this design is real and should be stated plainly: error-union
threading makes signatures noisier than C's, and every ported function
needs its error behaviour decided. The benefit is that cleanup paths are
visible to the compiler and to reviewers, which matters more in a threaded
server where a missed cleanup can corrupt shared state for everyone.

### 5.3 Allocation across the C boundary

The parser (C) builds parse-tree nodes by calling back into Zig
constructor functions exposed via the C ABI; nodes live in the backend's
per-query arena (`MessageContext`-equivalent) and are freed by reset.
This is the working assumption (04 section 2.3, 07 section 4); the
alternative (C-struct tree deep-copied into Zig structs) is open
question 12.
Zig code must never free C `malloc` memory or vice versa except through
the agreed arena.

## 6. Signals, cancellation, and waiting

### 6.1 Process-level signals

Only the process as a whole receives Unix signals, and only for lifecycle:

- `SIGINT`/`SIGTERM`: request shutdown (fast shutdown semantics: abort
  running transactions, checkpoint, exit). Handler sets an atomic flag;
  the postmaster loop observes it.
- `SIGQUIT`: immediate shutdown (no checkpoint; recovery on next start),
  mirroring PostgreSQL.
- `SIGPIPE`: ignored; socket errors surface as write failures, as in
  PostgreSQL.
- `SIGHUP`: configuration reload if a config file exists; otherwise
  ignored/logged. (PostgreSQL also uses `SIGHUP` to reload `pg_hba.conf`;
  with trust-only auth there is nothing to reload — open question.)

No signal is ever used to communicate with a specific backend thread.
In particular there is no `SIGUSR1` latch wakeup and no signal-handler
code running in backend threads; this removes PostgreSQL's whole
"signal handler sets a flag, main code checks it" apparatus
(`src/backend/storage/ipc/signalfuncs` equivalents, `procsignal.c`) and
replaces it with atomics + condition variables.

### 6.2 Per-backend interrupts and waiting

- **Query cancel**: a `CancelRequest` packet (or `pg_cancel_backend`
  equivalent, if implemented) sets `QueryCancelPending` (atomic) in the
  target `Backend` slot and wakes its latch. The backend thread observes
  it at `CHECK_FOR_INTERRUPTS` points and raises
  `ERROR: canceling statement due to user request` (57014), exactly as
  PostgreSQL. A backend blocked in a lock wait or socket read must wake
  promptly: lock waits wait on the backend latch, socket reads are part
  of the wait set below.
- **Backend terminate**: same mechanism with `ProcDiePending`, raising
  `FATAL: terminating connection due to administrator command` (57P01).
- **Waiting**: backend threads wait on combinations of {client socket
  readable, latch set, timeout}. PostgreSQL's `WaitEventSet` +
  `WaitLatchOrSocket` is the model. Implementation: `poll(2)` on the
  socket plus a per-backend eventfd/pipe that latch-setters write to.
  (A pure condition-variable design cannot wait on a socket; a pure
  `poll` design needs the fd. The eventfd approach is the working
  assumption; the alternative — a dedicated reader thread per connection —
  doubles thread count and complicates cancel semantics, and is not
  planned.) Lock-manager waits, WAL-flush waits, and sinval processing
  all funnel through the latch, as in PostgreSQL.

### 6.3 Backend identity

PostgreSQL identifies backends by OS PID in the protocol (`BackendKeyData`
carries PID + secret key) and in `pg_stat_activity`. simplepg has one PID.
The protocol field is filled with a per-backend synthetic ID (slot index
or a monotonically assigned backend number) plus a random secret key;
`CancelRequest` lookup uses that pair. Clients (libpq) treat the PID as
opaque for cancellation purposes, so this is wire-compatible. Anything
that displays a PID (`pg_stat_activity.pid`, log line prefixes) shows the
synthetic ID; this is a documented cosmetic deviation.

## 7. Background threads

### 7.1 Checkpointer thread

Port of the minimal checkpointer: waits for checkpoint requests (timed:
`checkpoint_timeout`; WAL-volume: `max_wal_size`; explicit: shutdown,
`CREATE DATABASE`, etc.), then performs `CreateCheckPoint`: flush dirty
buffers (via the buffer pool's checkpoint flush), write the checkpoint
WAL record, update the control file, recycle/remove old WAL segments
subject to the no-replication/no-backup scope (segments older than the
checkpoint are simply recycled). It owns the same shared state
(`CheckpointerShmem` equivalent) and the same request-flag protocol
(`ckpt_flags`) as PostgreSQL, with the latch replaced per section 3.3.
Restartpoints do not exist (no replication).

### 7.2 Background writer thread

Port of the minimal bgwriter: periodic scan of the buffer pool writing
dirty buffers ahead of demand (`bgwriter_delay`, `bgwriter_lru_maxpages`,
`bgwriter_lru_multiplier` semantics preserved in simplified form), so
backend threads rarely have to write a dirty victim themselves. It does
not do autovacuum triggering, statistics, or SLRU truncation beyond what
the checkpointer needs; PostgreSQL's bgwriter duties that exist for
autovacuum are dropped with autovacuum.

### 7.3 What does not exist

No autovacuum launcher/workers, no logical replication launcher/workers,
no parallel workers, no archiver, no stats collector process (statistics,
if any, are in-process counters), no syslogger process (logging goes to
stderr/file from whichever thread emits it, serialized by a log mutex;
log format follows PostgreSQL's default `log_line_prefix` approximately —
exact format is an open question).

## 8. Startup, recovery, shutdown

1. Parse configuration; allocate shared structures (section 3).
2. Read the control file (`global/pg_control` equivalent — format
   compatibility per overview §5.2/§5.3 assumptions).
3. If the previous shutdown was not clean, run recovery in the main
   thread: replay WAL from the last checkpoint's redo point using the
   ported resource-manager redo functions, to end of WAL. No hot standby,
   no `recovery_target` — recovery always runs to the end and then opens
   for connections. (Whether recovery is in the initial scope or staged
   after basic operation works is a `TODO.md` sequencing decision; the
   design assumes it exists before any durability claim is made.)
4. Start checkpointer and bgwriter threads; open listening sockets;
   accept connections.
5. Shutdown (section 2): stop accepting, terminate or drain backend
   threads, final checkpoint, write control file as shut down cleanly,
   exit.

Single-user/debug mode: PostgreSQL's `--single` backend is extremely
useful during development (bootstrap, debugging without protocol). A
simplepg equivalent — main thread runs one backend session against
stdin/stdout — is assumed in scope as a development tool. Open question
below.

## 9. Configuration

PostgreSQL's GUC system is ported in reduced form: a table of variables
with name, type, default, context (`PGC_POSTMASTER`, `PGC_SIGHUP`,
`PGC_USERSET`, `PGC_SUSET` collapsed as appropriate given no roles), and
per-session storage for user-settable ones. Required initially:
`port`, `listen_addresses` (or a simpler equivalent), `unix_socket_directories`
equivalent if Unix sockets are supported, `max_connections`,
`shared_buffers`, `wal_buffers`, `checkpoint_timeout`, `max_wal_size`,
`bgwriter_delay` and friends, `fsync`, `synchronous_commit`,
`statement_timeout`, `lock_timeout`, `search_path`, `client_encoding`,
`server_encoding`, `DateStyle`, `TimeZone`, `standard_conforming_strings`,
`integer_datetimes` (read-only, reported to clients), `server_version`
(read-only). `SET`/`SHOW`/`RESET` work for these; unknown variables error
as PostgreSQL does. Whether a `postgresql.conf`-format file is read, or
configuration is command-line/environment only, is an open question.
`SET` parameters sent in the startup packet (libpq sends e.g.
`client_encoding`, and applications send `search_path`, `statement_timeout`)
must be accepted for the supported set and error cleanly otherwise —
actually, PostgreSQL errors on unknown startup parameters only in some
cases; exact behaviour to match is noted for the protocol doc.

## 10. Threading rules (summary for reviewers)

1. No unsynchronized mutable globals. Every global is `const`, thread-local,
   or behind a named lock/atomic in a shared structure.
2. Lock ordering follows PostgreSQL's documented order (LWLock tranches,
   buffer locks before WAL insert locks, etc.) wherever the same locks
   exist. New locks get a place in the order, recorded in their subsystem
   doc.
3. No blocking operation (socket I/O, disk I/O, lock wait) while holding a
   spinlock-equivalent or a buffer content lock, except where PostgreSQL
   itself does so with the same lock held (those sites are individually
   justified in subsystem docs).
4. Cancellation is cooperative and only at PostgreSQL's
   `CHECK_FOR_INTERRUPTS` points. There is no asynchronous thread kill.
5. A panic in any thread is a process abort (section 2). Therefore:
   validate at trust boundaries (wire input, on-disk pages/WAL), assert
   internally, and never let client input reach an unchecked index or
   length.
6. Backend threads never touch another backend's thread-local state; all
   cross-backend communication goes through the shared structures and
   latches.

## 11. Open questions

1. **WAL writer thread / group commit.** PostgreSQL's walwriter plus
   `commit_delay` group-commit machinery: port minimally, or have each
   committing backend flush WAL itself (simpler; `synchronous_commit`
   semantics preserved, throughput under many clients lower)? Affects
   pgbench numbers at high client counts.
2. **Multixact support.** `SELECT ... FOR SHARE` / key-share locks from
   multiple transactions on one tuple require multixacts in PostgreSQL.
   Is `FOR SHARE` in scope at all? If only `FOR UPDATE` (exclusive) is
   supported, multixact SLRU can be omitted — but foreign-key checks use
   key-share locks internally; with no FK support assumed, that path does
   not arise. Confirm FKs are out of scope.
3. **Local buffers / temporary tables.** `CREATE TEMP TABLE` is not in the
   statement list. Confirm temp tables are out, allowing the local buffer
   pool to be omitted entirely.
4. **Subtransactions.** Savepoints (overview open question 11) determine
   whether subtransaction SLRU, subxact abort cleanup, and nested
   resource owners are needed. Architecture impact is significant;
   decide early.
5. **Single-user mode.** Confirm a `--single`-like debug mode is wanted.
6. **Build mode.** Is `ReleaseSafe` (bounds checks + assertions) the
   default deliverable build, accepting the performance cost, or is
   `ReleaseFast` expected for pgbench runs? This interacts with the
   panic-is-process-abort failure model.
7. **Logging.** Destination (stderr only?), format fidelity to
   PostgreSQL's `log_line_prefix`, and whether `log_statement`-style
   logging is wanted for debugging pgbench/psql interactions.
8. **Configuration file.** `postgresql.conf` compatibility, command-line
   only, or both? Is `SIGHUP` reload required?
9. **Unix socket vs TCP.** Both, or TCP only? (Affects `listen_addresses`
   handling and the wait-set implementation only mildly, but `psql`
   defaults to Unix socket on Linux, so supporting it is convenient.)
10. **Statistics / `pg_stat_activity`.** How much introspection must work
    for `psql` usage (`\d` needs catalogs, not stats; but users will run
    `SELECT * FROM pg_stat_activity`)? Minimal view over the backend-slot
    array assumed.
11. **Latch implementation.** eventfd + `poll` (assumed) vs. futex-based
    latch with a separate socket-wait strategy. Decide in the IPC design
    doc with a prototype measurement if needed.
12. **Parser tree representation.** C structs in a Zig arena (assumed) vs.
    translation to Zig node structs. Decided in the parser doc; flagged
    here because it affects executor/planner input types everywhere.
13. **Error-set granularity.** One project-wide Zig error set (assumed)
    vs. per-subsystem sets with conversion at boundaries. The former is
    simpler for a port; confirm no objection.
14. **Recovery scope for first milestones.** Is crash recovery required
    before pgbench is declared working, or staged after? (Design assumes
    the mechanism exists; sequencing is `TODO.md`'s call — confirm.)
15. **`statement_timeout` / `lock_timeout` implementation.** PostgreSQL
    uses `SIGALRM`-based timeouts (`timeout.c`). With threads, this
    becomes deadline checks in wait loops plus a timer thread or
    per-wait timeout computation. Confirm timeouts are in scope at all
    for the first version (pgbench does not need them; `psql` users set
    `statement_timeout` occasionally).
