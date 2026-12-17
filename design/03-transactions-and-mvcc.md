# 03. Transactions and MVCC

Status: design draft. Oracle: PostgreSQL 19.0 source tree in the `postgres/`
submodule. simplepg supports exactly one isolation level, READ COMMITTED,
implemented the way PostgreSQL implements it: a fresh MVCC snapshot per
statement. (The owner's note "READ COMMITTED (snapshot isolation)" is read
as PostgreSQL's READ COMMITTED, which is statement-level snapshot
isolation; it is not REPEATABLE READ / SSI. Flagged in Open questions.)

Out of scope: REPEATABLE READ, SERIALIZABLE/SSI, subtransactions and
savepoints, two-phase commit (`PREPARE TRANSACTION`), distributed
transactions, `SELECT ... FOR SHARE` key-share locking semantics beyond
what row locks need (see §5), advisory locks (flagged), and logical
decoding. In scope: `BEGIN`/`COMMIT`/`ROLLBACK` (note: the owner's
statement list names `BEGIN` and `ROLLBACK`; `COMMIT`/`END` are obviously
required for psql and pgbench and are assumed), implicit single-statement
transactions (autocommit), row locks taken by `UPDATE`/`DELETE`, deadlock
detection, and enough vacuum/pruning to keep pgbench workloads healthy.

## 1. Transaction IDs and assignment

- XIDs are 32-bit (`TransactionId`), allocated from the shared
  `nextXid` counter in `ShmemVariableCache` (in simplepg: a global atomic
  plus the `ProcArray` lock discipline below). Special XIDs:
  `InvalidTransactionId = 0`, `BootstrapTransactionId = 1`,
  `FrozenTransactionId = 2`, `FirstNormalTransactionId = 3`.
  Wraparound arithmetic uses PostgreSQL's modulo-2^32 comparison
  (`TransactionIdPrecedes` etc., signed-difference based); the port keeps
  these helpers verbatim.
- An XID is assigned lazily: a backend that only reads (or runs utility
  statements that need no XID) does not consume one until it first writes
  or takes a snapshot that must be registered. PostgreSQL assigns the XID
  at first `GetCurrentTransactionId` call, typically on first write;
  read-only statements use a snapshot with `xmin` from the proc array and
  the backend's `PGPROC.xid` stays invalid until needed. This matters for
  pgbench read-only (`-S`) runs not burning XIDs, and for snapshot
  correctness (§2).
- Assignment protocol (`GetNewTransactionId` in `varsup.c`): under
  `XidGenLock`, take `nextXid`, advance it (skipping special values),
  check against wraparound limits (`xidStopLimit`, `xidWarnLimit`,
  `xidWrapLimit` derived from `oldestXid`/`datfrozenxid`), publish the
  new XID into the backend's `Proc` slot, and WAL-log
  `XLOG_XACT_ASSIGNMENT` when the XID crosses a CLOG page boundary
  (so recovery knows to zero the new CLOG page). In the threaded design
  `XidGenLock` is one of our futex LWLocks; contention is negligible
  (one short critical section per writing transaction).
- Wraparound protection: even though simplepg will never run long enough
  to wrap 2^32 XIDs in practice, the freeze machinery (§4.3) and the
  stop-limit error ("database is not accepting commands to avoid
  wraparound data loss") are ported in minimal form, because the
  alternative — silently corrupting visibility after 2 billion
  transactions — is the kind of bug that only appears in long pgbench
  soak runs. `oldestXid` tracking in the control file and per-database
  `datfrozenxid` in `pg_database` are kept.
- Command IDs: each transaction has a `CommandId` counter starting at 0,
  incremented per statement (`CommandCounterIncrement`). Tuple headers
  store `t_cmin`/`t_cmax` (combined into `t_cid` with the `HEAP_COMBOCID`
  combo-CID table when a tuple is inserted and deleted by the same
  transaction). This is what makes a transaction see its own uncommitted
  changes statement-by-statement under READ COMMITTED. The combo CID
  machinery (`combocid.c`) is small and ported.

## 2. Snapshots under READ COMMITTED

### 2.1 Snapshot structure

`SnapshotData` (`src/include/utils/snapshot.h`): `xmin` (oldest running
XID at snapshot time), `xmax` (next XID to be assigned; XIDs ≥ xmax are
invisible), `xip[]` (array of in-progress XIDs between xmin and xmax),
`xcnt`, plus `subxip`/`subxcnt` (subtransactions — always empty here),
`curcid`, `takenDuringRecovery`, `speculativeToken` (speculative
insertion for `INSERT ... ON CONFLICT` — out of scope unless upsert is
added; flagged), `active_count`, `regd_count`, `lsn` (for logical
decoding snapshots; unused), and `snapshot_type` (`SNAPSHOT_MVCC` is the
only kind we take for user queries; `SNAPSHOT_CATALOG`,
`SNAPSHOT_SELF`, `SNAPSHOT_ANY`, `SNAPSHOT_TOAST` exist for internal
catalog scans and vacuum — catalog scans use `SnapshotSelf`-like
semantics in places and `GetCatalogSnapshot`; the port keeps the kinds it
needs and deletes the rest).

### 2.2 Taking the snapshot

`GetSnapshotData` (`src/backend/storage/ipc/procarray.c`) under
`ProcArrayLock` (shared): scan all `Proc` slots, collect running XIDs,
compute `xmin` = minimum running XID (or `nextXid` if none), `xmax` =
`nextXid`, fill `xip`. Also compute/update the global `oldestXmin`
horizon used by vacuum and pruning (the minimum `xmin` over all backends'
registered snapshots and running XIDs, including prepared transactions —
none here — and replication slots — none here). In the threaded design
`ProcArrayLock` is an LWLock and the scan is over the fixed array of
backend thread slots; `max_connections` bounds the array size exactly as
in PostgreSQL.

Registration: the snapshot is pushed on the backend's snapshot stack
(`PushActiveSnapshot`) for the duration of the statement and registered
(`RegisterSnapshot`) if it must survive across statements — under READ
COMMITTED it does not, except that the *transaction's* `xmin` horizon
must remain pinned while the transaction is open if it has taken a
snapshot, because its later statements' row-lock waits and EvalPlanQual
rechecks (§5) reason about tuples relative to the transaction. PostgreSQL
handles this via `MyProc->xmin` being set from the first snapshot and
held until transaction end (`GetSnapshotData` sets `proc->xmin` if unset;
cleared at `ProcArrayEndTransaction`). Ported as-is: this is why a long
open READ COMMITTED transaction blocks vacuum even though each statement
gets a fresh snapshot.

### 2.3 READ COMMITTED statement semantics

Per statement (per `ExecutorStart` for query statements):

1. Take a fresh snapshot (`GetTransactionSnapshot` returns a new snapshot
   each call under READ COMMITTED; under REPEATABLE READ it would return
   the transaction's first snapshot — that branch is deleted).
2. The statement sees all rows committed before the snapshot was taken,
   plus its own transaction's changes (via `t_cmin`/`t_cmax` vs.
   `curcid`), and does not see other in-progress transactions' changes.
3. For `UPDATE`/`DELETE`, rows that were concurrently updated by a
   transaction that committed after the snapshot are re-fetched and
   re-checked against the qual (EvalPlanQual, §5.2) rather than raising
   a serialization error. This is the defining READ COMMITTED behavior
   pgbench relies on: concurrent updates to the same `pgbench_accounts`
   row serialize on the row lock, then the waiter updates the newest
   version.
4. `SELECT` never blocks on row locks and never waits for writers.

Catalog snapshots: DDL and catalog reads use `GetCatalogSnapshot` with
invalidation handling (`AcceptInvalidationMessages`); the cache
invalidation machinery (`inval.c`, shared invalidation queue) is ported
in simplified form — in one process it can be a mutex-protected ring
buffer of invalidation messages that each backend drains at statement
start, instead of PostgreSQL's shared-memory SI queue with per-backend
read pointers. The semantics (a backend must not use stale relcache/
syscache entries after another backend's DDL commits) are preserved.

## 3. Tuple visibility: HeapTupleSatisfiesMVCC

Ported from `src/backend/access/heap/heapam_visibility.c`, essentially
mechanically. Given tuple header `t_xmin`, `t_xmax`, `t_infomask`, and
snapshot `(xmin, xmax, xip)`:

Insert side (`t_xmin`):
- `HEAP_XMIN_INVALID`: invisible (aborted insert, or never inserted).
- `t_xmin` is own XID: visible iff `t_cmin < curcid` (inserted by an
  earlier statement of this transaction); if the tuple was also deleted
  by own XID, apply the delete-side rules with `t_cmax`.
- `HEAP_XMIN_FROZEN` or `HEAP_XMIN_COMMITTED` hint bit set: insert is
  committed, proceed to delete side. (Frozen means `t_xmin` is treated
  as committed for all snapshots.)
- `t_xmin >= snapshot.xmax`: inserted by a transaction that started
  after the snapshot — invisible.
- `t_xmin` in `xip`: inserter still running (or was at snapshot time) —
  invisible, unless it is own XID (handled above). Note the subtlety:
  even if that transaction has since committed, this snapshot must not
  see the row; that is what makes the snapshot a snapshot.
- Otherwise consult CLOG: if committed, set hint bit
  `HEAP_XMIN_COMMITTED` (under buffer content lock, see §3.1) and
  proceed; if aborted, set `HEAP_XMIN_INVALID` and return invisible; if
  still in progress (started before snapshot but not in `xip` because
  it had no XID yet when the snapshot was taken — the classic race),
  invisible.

Delete side (`t_xmax`, only if insert is visible):
- `HEAP_XMAX_INVALID` or `t_xmax` invalid: not deleted — visible.
- `HEAP_XMAX_LOCK_ONLY`: `t_xmax` is a locker, not a deleter — visible
  (lock handling is §5).
- `t_xmax` is own XID: deleted iff `t_cmax < curcid`.
- `HEAP_XMAX_COMMITTED` hint: deleted by a committed transaction —
  invisible, *unless* the deleter committed after this snapshot was
  taken. The hint bit alone does not record when; the check is:
  if `t_xmax >= snapshot.xmax` or `t_xmax` in `xip`, the delete is not
  visible to this snapshot even though it committed. This ordering —
  snapshot bounds first, hint bits as cache — is the heart of the
  function and must be ported exactly.
- `t_xmax` in `xip` or `>= xmax`: deleter was running at snapshot time
  or started later — row still visible to this snapshot.
- Otherwise consult CLOG: committed ⇒ invisible (+ set hint), aborted ⇒
  visible (+ set `HEAP_XMAX_INVALID` hint), in progress ⇒ visible.

The other satisfies functions are ported as needed: `HeapTupleSatisfiesSelf`
(catalog/internal scans), `HeapTupleSatisfiesAny` (vacuum, `pgstattuple`-like
internal use), `HeapTupleSatisfiesVacuum` (§4), `HeapTupleSatisfiesDirty`
(speculative insertion / `SELECT FOR UPDATE` dirty reads — needed by the
row-lock wait path, §5.1), `HeapTupleSatisfiesUpdate` (the
`HeapTupleSatisfiesUpdate` result enum `HeapTupleMayBeUpdated`,
`HeapTupleInvisible`, `HeapTupleSelfUpdated`, `HeapTupleUpdated`,
`HeapTupleBeingUpdated` drives the UPDATE/DELETE lock-and-recheck loop).
`HeapTupleSatisfiesToast` is deleted with TOAST.

### 3.1 Hint bits

Hint bits (`HEAP_XMIN_COMMITTED`, `HEAP_XMIN_INVALID`,
`HEAP_XMAX_COMMITTED`, `HEAP_XMAX_INVALID`) are cached CLOG answers
written into the tuple header by whoever first checks visibility, under
the buffer content lock in share mode upgraded as PostgreSQL does
(`SetHintBits` with `BufferIsDirty` marking; hint-bit writes are **not**
WAL-logged — they are reconstructible from CLOG, and losing them in a
crash is harmless). Two rules are load-bearing:

- A hint bit may only be set when the CLOG answer is final (committed/
  aborted) **and** — for `HEAP_XMAX_COMMITTED` — with the
  `TransactionIdPrecedes(t_xmax, OldestXmin)`-style guard PostgreSQL
  applies in some paths to avoid setting hints that would break
  in-progress snapshots. The exact guards in `SetHintBits` callers are
  ported, not approximated.
- Hint bits are why CLOG truncation is safe: once every tuple that
  references an old XID has hint bits (or is frozen), the CLOG page can
  go away. Vacuum (§4) is what guarantees this eventually happens;
  without vacuum, CLOG truncation stalls and `pg_xact` grows — one of
  the reasons "no vacuum at all" is not viable (§4.1).

Frozen tuples: `HEAP_XMIN_FROZEN` = `HEAP_XMIN_COMMITTED |
HEAP_XMIN_INVALID` together, with `t_xmin` possibly rewritten to
`FrozenTransactionId` by vacuum freeze. Bootstrap/catalog tuples are
born frozen. Visibility treats frozen xmin as committed for everyone.

## 4. Vacuum and pruning: minimal but real

### 4.1 Decision: implement pruning + minimal vacuum

"No vacuum" is rejected. pgbench's default TPC-B-like script updates
`pgbench_accounts`/`pgbench_tellers`/`pgbench_branches` rows in place;
without reclamation every update leaves a dead tuple version, tables and
indexes bloat without bound, HOT chains lengthen, and a long run slows
to a crawl and eventually fills the disk. PostgreSQL's own pgbench
documentation assumes autovacuum. The owner asked for minimal
background writer/checkpointer; vacuum was not mentioned, so this is a
proposal requiring confirmation, but some form of it is not optional
for a usable system.

Proposed minimal design, in order of importance:

1. **Page pruning** (`heap_page_prune`, `pruneheap.c`): opportunistic,
   during `UPDATE`/`DELETE`/insert page access when the page is
   nearly full and `pd_prune_xid` indicates prunable tuples. Removes
   dead HOT chain members, converts dead root line pointers to
   `LP_REDIRECT`/`LP_DEAD`, compacts free space, updates FSM. WAL-logged
   as `XLOG_HEAP2_PRUNE_ON_ACCESS` (PG 19 heap2 info codes, verified
   against REL_19_0 `heapam_xlog.h`: `PRUNE_ON_ACCESS` 0x10,
   `PRUNE_VACUUM_SCAN` 0x20, `PRUNE_VACUUM_CLEANUP` 0x30; no separate
   heap2 vacuum/visible/freeze records — freeze rides the prune
   records). Pruning
   alone keeps HOT-update workloads (pgbench updates non-indexed
   columns: `abalance`, so updates are HOT-eligible) from bloating
   indexes, and is where most reclamation happens in practice.
2. **Minimal vacuum** (`heap_vacuum_rel` reduced): a background thread
   (autovacuum-lite) plus an explicit `VACUUM` utility statement if the
   owner allows it (pgbench `-i` runs `VACUUM ANALYZE` in some modes
   unless `-n`; `ANALYZE` needs statistics — see Open questions).
   The minimal vacuum does, per relation: scan heap pages (skipping
   all-visible pages via VM), collect dead TIDs
   (`HeapTupleSatisfiesVacuum` = `HEAP_TUPLE_DEAD` when both xmin and
   xmax are committed/aborted appropriately and xmax precedes
   `OldestXmin`), remove index entries pointing at them
   (`btbulkdelete` per index), then remove the heap tuples / set line
   pointers `LP_UNUSED`, truncate empty tail pages
   (`XLOG_HEAP2_PRUNE_VACUUM_CLEANUP` / smgr truncate), update FSM and VM, freeze old
   tuples (§4.3), and advance `relfrozenxid`. Two-pass structure
   (collect → index cleanup → heap cleanup) is kept because index
   entries must not point at reclaimed line pointers.
   What is cut versus PostgreSQL: parallel vacuum, vacuum strategies/
   cost delay tuning (a simple fixed delay or none), eager scanning,
   `VACUUM (options)` syntax beyond bare `VACUUM [table]`, verbose
   reporting beyond a minimal command tag, and the full autovacuum
   worker/launcher fleet — replaced by one thread that periodically
   checks per-relation dead-tuple counters (maintained in shared
   stats-lite counters incremented on update/delete) against
   `autovacuum_vacuum_threshold + scale_factor × reltuples` with
   PostgreSQL's defaults (50 + 0.2), or simply vacuums relations whose
   dead count exceeds a threshold. Trigger policy is an open question;
   the mechanism is not.
3. **HOT updates** are assumed implemented in the heap update path
   (`heap_update` with `HeapDetermineColumnsInfo`: if no indexed column
   changed and the new version fits on the same page, set
   `HEAP_HOT_UPDATED` on the old tuple, `HEAP_ONLY_TUPLE` on the new,
   chain via `t_ctid`, no new index entries). This is not vacuum, but
   vacuum/prune design depends on it, and pgbench performance depends
   on it heavily. Flagged here so it is not lost between documents.

### 4.2 What vacuum must never do

Remove a tuple version any open snapshot can still see: the
`OldestXmin` horizon (minimum over all backends' `xmin`, §2.2) is the
hard bound; `HeapTupleSatisfiesVacuum` returns `HEAP_TUPLE_RECENTLY_DEAD`
for tuples deleted by XIDs ≥ horizon, and those stay. In the threaded
design the horizon computation is a scan of backend slots under
`ProcArrayLock`; a backend that has taken a snapshot but not yet
registered `xmin` is the classic race, handled by PostgreSQL's ordering
(set `proc->xmin` inside `GetSnapshotData` under the same lock) and
ported exactly.

### 4.3 Freeze

Vacuum freezes tuples whose `t_xmin` precedes the freeze cutoff
(`vacuum_freeze_min_age` default 50M transactions — effectively never
in simplepg's expected lifetime, but catalog/bootstrap tuples and the
mechanism exist). Freezing sets `HEAP_XMIN_FROZEN` (and clears xmax if
aborted/invalid), WAL-logged in the prune/vacuum records, advances
`relfrozenxid`/`datfrozenxid`, and is what eventually permits CLOG
truncation and XID wraparound safety. Minimal implementation: freeze
during vacuum when `t_xmin` is older than the cutoff; no aggressive
vacuum distinction initially (every vacuum is aggressive enough to
advance `relfrozenxid` when it scans all pages; VM-skipped pages are
the subtlety — PostgreSQL's aggressive vacuum scans all-visible but
not all-frozen pages. If VM is implemented, this logic comes with it;
see storage document Open questions).

## 5. Row locks, UPDATE/DELETE, EvalPlanQual

### 5.1 Tuple lock mechanics

`UPDATE`/`DELETE` (and `SELECT ... FOR UPDATE` if supported — not in
the owner's list; pgbench does not use it; flagged) lock the target
tuple before modifying it:

- The lock is recorded in the tuple header: `t_xmax` = locking XID,
  `HEAP_XMAX_LOCK_ONLY` set, plus `HEAP_XMAX_EXCL_LOCK` (exclusive,
  for UPDATE/DELETE/FOR UPDATE) or `HEAP_XMAX_KEYSHR_LOCK` (key-share,
  for foreign-key checks — no FKs, so key-share may be omitted; see
  below). If the tuple already has a committed deleter/updater, the
  READ COMMITTED path goes to EvalPlanQual (§5.2). If it has an
  in-progress locker/updater, the backend waits: it takes a heavyweight
  lock on the tuple's TID (`LockTuple` → lock manager lock on
  `(relOid, block, offset)` in `ExclusiveLock` mode, or the
  transaction-ID lock `XactLockTableWait` on the holder's XID —
  PostgreSQL uses the XID lock for the wait and the tuple lock to
  serialize lockers; both are ported).
- `heap_lock_tuple` / `heap_update` / `heap_delete` return
  `HeapTupleSatisfiesUpdate` outcomes; `TM_Ok`, `TM_Updated`,
  `TM_Deleted`, `TM_SelfModified`, `TM_BeingModified`,
  `TM_Invisible` (`TM_Result`) drive the executor's retry loop.
  `TM_BeingModified` ⇒ wait for the other transaction
  (`XactLockTableWait`), then re-fetch the tuple (following `t_ctid`
  chain if updated) and retry. This loop, in
  `ExecUpdate`/`ExecDelete` (`nodeModifyTable.c`), is ported with its
  structure intact; it is where READ COMMITTED update semantics live.
- Multixacts: PostgreSQL uses a multixact when several transactions
  hold compatible locks (key-share + key-share, or key-share +
  updater). With no foreign keys and (proposed) no `FOR SHARE`, the
  only lockers are exclusive updaters/deleters, which conflict with
  each other, so a single `t_xmax` locker suffices and
  `HEAP_XMAX_IS_MULTI` never occurs. This deletes `pg_multixact`,
  `multixact.c`, and a large amount of lock-mode matrix complexity.
  It is a real semantic reduction: `SELECT ... FOR SHARE`/`FOR KEY
  SHARE` and FK enforcement would need multixacts back. Owner to
  confirm (Open questions). Speculative insertion tokens
  (`INSERT ... ON CONFLICT`) similarly omitted unless upsert is wanted.

### 5.2 EvalPlanQual

When the row an UPDATE/DELETE wants was updated by a concurrent
transaction that has now committed, READ COMMITTED requires
re-evaluating the statement's qual against the newest row version and
applying the update to that version if it still qualifies
(`EvalPlanQual` in `execMain.c` / `nodeModifyTable.c`):

1. Follow the `t_ctid` chain to the latest version (through HOT chains
   and cross-page updates), locking each version as needed
   (`heap_lock_updated_tuple`).
2. Materialize the latest version as a slot, re-run the scan qual and
   any join quals against it (the EPQ recheck scan with
   `SnapshotSelf`-like visibility for the target row).
3. If it qualifies, proceed with update/delete on the new version
   (target list expressions are evaluated against the new version —
   this is why `UPDATE t SET x = x + 1` under contention increments
   the latest value, and pgbench's `abalance = abalance + :delta`
   depends on it).
4. If it no longer qualifies, skip the row. If it was deleted, skip.

EPQ with joins/subqueries is the hairiest part of the executor; with
the supported query subset (single-table UPDATE/DELETE presumably;
joins in UPDATE `FROM` flagged in the SQL-surface document) the
recheck reduces to re-evaluating quals on one slot. The design keeps
PostgreSQL's EPQ structure (separate EPQ state, recheck relation
scan) so that widening the query subset later does not require
redesign.

### 5.3 Deadlock detection

Waits happen on: heavyweight locks (table locks, tuple locks, XID
locks). PostgreSQL detects deadlocks in the lock manager: when a
backend has waited `deadlock_timeout` (default 1 s), it runs cycle
detection over the waits-for graph (`DeadLockCheck` in `deadlock.c`,
building edges from `LOCK` wait queues and holder lists, with the
"soft" edges for tuple/XID waits via `GetWaitEvent` equivalents) and
aborts one victim (itself, if it is in the cycle, with error
`deadlock detected`, SQLSTATE 40P01).

Minimal port: same algorithm, run by the waiting backend thread after
the timeout (no separate deadlock thread needed — PostgreSQL also runs
it in the waiter). The waits-for graph is built from the lock manager's
shared structures under `LockMgrLock` partitions. Simplifications
allowed: no prepared-transaction edges, no multixact edges. Not
allowed: skipping detection — pgbench with multiple clients updating
tellers/branches/accounts in different orders can deadlock, and a hang
is far worse than an abort. `lock_timeout` and `statement_timeout`
support is a small addition on the same wait infrastructure (futex
wait with deadline); whether to expose them is an open question.

## 6. Transaction lifecycle

- `BEGIN`: creates the transaction state (`StartTransaction`), no XID
  yet, isolation fixed READ COMMITTED (`BEGIN ISOLATION LEVEL ...`
  other than READ COMMITTED errors, or is accepted-and-ignored —
  psql/pgbench do not send it; erroring is more honest. Open
  question). `SET TRANSACTION` similarly constrained.
- First statement: snapshot per §2.3; XID assigned on first write (or
  first row lock).
- `COMMIT`: `CommitTransaction` — WAL `XLOG_XACT_COMMIT` record
  (with the list of relations with pending file deletions, invalidation
  messages, and other `xl_xact_commit` payload fields PostgreSQL
  includes; fields for subtransactions, two-phase, and logical
  decoding are empty/absent), flush WAL to commit LSN if
  `synchronous_commit = on`, mark CLOG committed
  (`TransactionIdCommitTree` collapses to single XID), release locks
  (`ProcArrayEndTransaction` ordering: remove from proc array before
  or after CLOG marking is a correctness-critical sequence —
  PostgreSQL marks CLOG, then ends the proc-array entry, with
  `XactLockTable` release waking waiters; port the order exactly),
  process pending deletes, send invalidation messages.
- `ROLLBACK`: `XLOG_XACT_ABORT` record (only if an XID was assigned),
  CLOG aborted, locks released, pending creates unlinked. Tuple
  versions written by the aborted transaction remain on pages as
  dead-on-arrival (`t_xmin` aborted ⇒ invisible; `t_xmax` aborted ⇒
  still live) until prune/vacuum reclaims them; hint bits make the
  aborted status cheap to re-check.
- Error inside a transaction: transaction enters aborted state
  (`TBLOCK_ABORT`); subsequent statements error with "current
  transaction is aborted" (25P02) until `ROLLBACK`/`COMMIT` (which
  rolls back). Without savepoints there is no partial recovery —
  this matches PostgreSQL behavior without savepoints and is what
  psql expects. Autocommit statement error: implicit rollback of
  that statement's transaction.
- Idle-in-transaction: holds `xmin` horizon (§2.2) and any locks;
  no timeout by default (PostgreSQL default
  `idle_in_transaction_session_timeout = 0`).

## 7. Concurrency structure summary

Shared structures and their locks (all futex LWLocks, storage doc §3.3):

| Structure | Lock | Notes |
|---|---|---|
| Proc array (backend slots, XIDs, xmins) | `ProcArrayLock` | snapshot taking, horizon computation |
| XID assignment | `XidGenLock` | `nextXid`, wraparound limits |
| CLOG SLRU cache | per-SLRU lock(s) | status read/write |
| Lock manager hash | `LockMgrLock` (partitioned in PG; single lock initially acceptable?) | heavyweight locks, deadlock graph |
| Buffer pool | per-partition + per-buffer content locks | storage doc §3 |
| WAL insertion | `WALInsertLock` (partitioned) | storage doc §5.2 |
| Invalidation queue | mutex | simplified SI queue, §2.3 |

Whether lock-manager partitioning (`NUM_LOCK_PARTITIONS = 16`) is
ported immediately or a single lock suffices is a performance question
pgbench will answer; correctness does not depend on it. Flagged.

## Open questions

1. "READ COMMITTED (snapshot isolation)": confirm this means
   PostgreSQL READ COMMITTED (fresh snapshot per statement, EPQ
   recheck), not transaction-level snapshot isolation
   (REPEATABLE READ). This document assumes the former.
2. Vacuum: owner did not mention it. Confirm pruning + minimal vacuum
   + autovacuum-lite thread (§4.1), and whether explicit `VACUUM`
   (and `ANALYZE`, which pgbench `-i` may issue and which needs a
   statistics subsystem) are supported statements.
3. Multixact avoidance (§5.1): confirm no `SELECT ... FOR SHARE` /
   `FOR KEY SHARE`, no foreign keys, hence no multixacts and no
   `pg_multixact`. Also confirm `SELECT ... FOR UPDATE` in or out
   (it works without multixacts).
4. `INSERT ... ON CONFLICT` (speculative insertion): in or out?
   pgbench does not need it; psql users may.
5. Advisory locks (`pg_advisory_lock`): in or out? Cheap on top of the
   lock manager, but not in the statement list.
6. `BEGIN ISOLATION LEVEL REPEATABLE READ/SERIALIZABLE`: hard error
   (proposed) or silently treat as READ COMMITTED?
7. Autovacuum trigger policy and whether the bgwriter/checkpointer
   threads and vacuum thread are one "background maintenance" thread
   or separate threads as in PostgreSQL (proposed: separate, matching
   the owner's "port bgwriter and checkpointer" instruction).
8. Lock manager partitioning and WAL insert lock partitioning:
   port PostgreSQL's partitioned design now, or single-lock first
   and measure?
9. `lock_timeout` / `statement_timeout` / `deadlock_timeout`
   exposure: real GUCs or constants?
10. HOT updates (§4.1 item 3): assumed in scope; confirm, since
    omitting them changes prune/vacuum design and pgbench numbers
    drastically.
