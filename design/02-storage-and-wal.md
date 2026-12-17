# 02. Storage and WAL

Status: design draft. Oracle: PostgreSQL 19.0 source tree in the `postgres/`
submodule. All structure layouts, constants, and record formats below refer to
that tree; where a value is version-dependent, the port must re-verify it
against the submodule rather than trusting this document.

## 1. Scope and compatibility contract

simplepg keeps PostgreSQL's on-disk formats byte-compatible:

- 8 KiB pages (`BLCKSZ = 8192`), heap and B-tree page layouts identical.
- Relation file layout `base/<dboid>/<relfilenode>` (plus segment suffixes and
  fork suffixes) identical.
- WAL segment files, `XLogRecord` framing, resource-manager IDs, and the
  record payloads of the resource managers we implement identical.
- `pg_control` and the SLRU areas (`pg_xact`, `pg_commit_ts` if enabled)
  identical in layout.

"Compatible" here means what `00-overview.md` section 5.2/5.3 define:
individual page and WAL formats match PostgreSQL's definitions (a page
written by simplepg is byte-level interpretable by PostgreSQL 19.0 code;
WAL records are formed as PostgreSQL forms them, so `pg_waldump` could
decode them given a matching control file). It does **not** by itself
promise that stock PostgreSQL can boot a simplepg data directory, or
that simplepg can open an arbitrary PostgreSQL data directory: catalog
contents, unsupported types, extensions, collations, and unsupported
index AMs are out of scope. Whether full bidirectional data-directory
compatibility is a goal is an open question (04 Q10); the working
assumption across the design set is own-initdb with format-compatible
pages/WAL (04 section 7.2, Option A).

Out of scope for storage: replication, backup/restore (base backup, PITR),
asynchronous I/O, tablespaces, unlogged/temporary tables (flagged below),
TOAST (see §2.4), other index AMs (hash, GiST, GIN, SP-GiST, BRIN), and
`io_method`/AIO machinery. Crash recovery from WAL **is** in scope: "no
backup" removes base backup and PITR, but a server that cannot recover from a
crash using its own WAL is not usable, and pgbench runs must survive a
restart. See §8.

Target platform is x86-64 Linux only, so we assume little-endian, 8-byte
alignment for `uint64`, and no `MAXALIGN` surprises: `MAXALIGN = 8`. All
on-disk structs are written with `extern struct` in Zig (C layout) and
compile-time size/offset assertions mirroring PostgreSQL's `StaticAssertDecl`s.

## 2. Page format

### 2.1 PageHeaderData

Every page (heap, B-tree leaf/internal, FSM, VM; SLRU pages are the
exception — they have no header) starts with `PageHeaderData`
(`src/include/storage/bufpage.h`), 24 bytes:

```c
typedef struct PageHeaderData
{
    PageXLogRecPtr pd_lsn;        /* 8: LSN of last WAL record affecting page */
    uint16  pd_checksum;          /* 2: page checksum, if enabled */
    uint16  pd_flags;             /* 2: PD_HAS_FREE_LINES | PD_PAGE_FULL | PD_ALL_VISIBLE */
    LocationIndex pd_lower;       /* 2: offset to start of free space */
    LocationIndex pd_upper;       /* 2: offset to end of free space */
    LocationIndex pd_special;     /* 2: offset to start of special space */
    uint16  pd_pagesize_version;  /* 2: page size (high bits) + layout version */
    TransactionId pd_prune_xid;   /* 4: oldest XID that may be pruned, or 0 */
} PageHeaderData;                 /* 24 bytes total */
```

`pd_pagesize_version` encodes `BLCKSZ` in the upper bits and
`PG_PAGE_LAYOUT_VERSION` (currently 4) in the low byte. Free space is the gap
between `pd_lower` (end of the line-pointer array) and `pd_upper` (start of
tuple data, which grows downward from `pd_special`). `pd_special` equals
`BLCKSZ` for heap pages and `BLCKSZ - sizeof(BTPageOpaqueData)` for B-tree
pages.

Page checksums: PostgreSQL 19 enables data checksums by default at
`initdb` time (`--no-data-checksums` opts out). simplepg will implement the
same FNV-1a-based checksum (`src/include/storage/checksum_impl.h`,
`pg_checksum_page`) because it is small, self-contained, and required for any
real compatibility story; whether it is on by default is an open question.
Checksums are verified on buffer read and written on buffer write-out, with
the usual special case that an all-zero page is accepted as valid (newly
extended relation).

### 2.2 Line pointers

Immediately after the header is the array of `ItemIdData`
(`src/include/storage/itemid.h`), 4 bytes each:

```c
typedef struct ItemIdData
{
    unsigned lp_off:15,      /* offset to tuple from page start */
             lp_flags:2,     /* LP_UNUSED=0, LP_NORMAL=1, LP_REDIRECT=2, LP_DEAD=3 */
             lp_len:15;      /* byte length of tuple */
} ItemIdData;
```

The bitfield layout is little-endian-dependent; on x86-64 with the C ABI it
packs `lp_off` in the low 15 bits. In Zig this must be an explicit
`packed struct(u32)` with fields in the same order, verified by assertions
against known encodings — not left to compiler layout choice. Offsets are
15-bit because `BLCKSZ = 8192 < 32768`; lengths likewise. Line pointer
numbers (`OffsetNumber`) are 1-based; `MaxOffsetNumber = BLCKSZ /
sizeof(ItemIdData) = 2048`, and in practice heap pages hold at most
`MaxHeapTuplesPerPage = (BLCKSZ - SizeOfPageHeaderData) /
(MAXALIGN(SizeofHeapTupleHeader) + sizeof(ItemIdData)) ≈ 291` tuples.

The four `lp_flags` states drive pruning and vacuum: `LP_NORMAL` (live tuple),
`LP_REDIRECT` (HOT root pointing at another line pointer on the same page),
`LP_DEAD` (dead, storage reclaimable by vacuum/prune, line pointer retained
until no snapshot can reference it), `LP_UNUSED` (free for reuse).

### 2.3 Heap tuple header

`HeapTupleHeaderData` (`src/include/access/htup_details.h`) is 23 bytes,
followed by the null bitmap and then user data at `t_hoff`:

```c
typedef struct HeapTupleHeaderData
{
    union { HeapTupleFields t_heap; DatumTupleFields t_datum; } t_choice; /* 12 */
    ItemPointerData t_ctid;   /* 6: current TID of this or newer version */
    uint16 t_infomask2;       /* 2: number of attributes + flags */
    uint16 t_infomask;        /* 2: visibility/lock flags */
    uint8  t_hoff;            /* 1: header size incl. bitmap, MAXALIGNed */
    bits8  t_bits[];          /* null bitmap, if HEAP_HASNULL */
} HeapTupleHeaderData;        /* offsetof(t_bits) = 23 */
```

`HeapTupleFields` is `t_xmin` (4), `t_xmax` (4), and a union of `t_cid`
(command ID within the inserting/deleting transaction) and `t_xvac` (vacuum
XID, legacy). `t_ctid` is `(BlockIdData, OffsetNumber)` = 4 + 2 bytes.
`t_infomask` carries the bits the MVCC code lives on: `HEAP_HASNULL`
(0x0001), `HEAP_HASVARWIDTH` (0x0002), `HEAP_HASEXTERNAL` (0x0004, TOAST),
`HEAP_HASOID_OLD` (0x0008), `HEAP_XMAX_KEYSHR_LOCK` (0x0010),
`HEAP_COMBOCID` (0x0020), `HEAP_XMAX_EXCL_LOCK` (0x0040),
`HEAP_XMAX_LOCK_ONLY` (0x0080), `HEAP_XMIN_COMMITTED` (0x0100),
`HEAP_XMIN_INVALID` (0x0200), `HEAP_XMIN_FROZEN` (both), `HEAP_XMAX_COMMITTED`
(0x0400), `HEAP_XMAX_INVALID` (0x0800), `HEAP_XMAX_IS_MULTI` (0x1000),
`HEAP_UPDATED` (0x2000), `HEAP_MOVED_OFF/IN` (legacy, 0x4000/0x8000).
`t_infomask2` low 11 bits are the attribute count (`HEAP_NATTS_MASK`
0x07FF); high bits: `HEAP_KEYS_UPDATED` (0x2000), `HEAP_HOT_UPDATED`
(0x4000), `HEAP_ONLY_TUPLE` (0x8000).

Datum layout inside the tuple (alignment per type `typalign`, varlena 1-byte
short / 4-byte headers, `cstring`, fixed-width by-value/by-reference) is
PostgreSQL's `fill_val`/`heap_fill_tuple` logic and is ported as-is for the
supported types. The supported type set is minimal numeric/string (see the
types document); all of them use standard PostgreSQL binary representations,
so tuples are byte-identical to PostgreSQL's for the same logical row.

### 2.4 TOAST: out of scope, with consequences

Decision proposed here (owner to confirm): **no TOAST**. No `pg_toast`
relations, no out-of-line storage, no compression (`pglz`/LZ4), no
`HEAP_HASEXTERNAL` tuples produced or expected.

Consequences that must be designed for, not discovered:

- Maximum tuple size is bounded by one page: `MaxHeapTupleSize = BLCKSZ -
  MAXALIGN(SizeOfPageHeaderData + sizeof(ItemIdData)) ≈ 8160` bytes, and
  PostgreSQL's practical threshold for attempting TOAST is
  `TOAST_TUPLE_THRESHOLD = 2032` bytes. Without TOAST, an `INSERT`/`UPDATE`
  whose tuple exceeds what fits on an empty page must fail with an error
  (PostgreSQL's message is "row is too big: size N, maximum size 8160").
  With only numeric/string types, this means `text`/`varchar` values are
  effectively capped at roughly 8 KB per row (less with several wide
  columns). pgbench's schema (`pgbench_accounts.filler char(84)` etc.) is
  far below this.
- Index tuples have their own limit: a B-tree index entry must fit in
  roughly 1/3 page (`BTMaxItemSize ≈ 2704` bytes); PostgreSQL errors with
  "index row size N exceeds maximum 2704". Ported as-is.
- If simplepg ever opens a PostgreSQL-produced directory containing TOAST
  pointers, reads would fail; that is accepted under the subset contract
  and must produce a clean error, not a crash.

If the owner later wants wide strings, TOAST is a self-contained addition
(chunk table + `detoast` on access + heap WAL records for the toast
relation, which is just another heap). It is deliberately not in the first
implementation.

### 2.5 B-tree pages

B-tree page layout is PostgreSQL's: `BTPageOpaqueData` in the special space
(`btpo_prev`, `btpo_next`, `btpo_level`, `btpo_flags`, `btpo_cycleid` —
16 bytes), high key as item 1 on non-rightmost pages, `IndexTupleData`
header (6-byte `t_tid` + 2-byte `t_info` with size and flag bits including
nulls/has-varwidth and, for deduplication, posting-list encoding). Whether
to implement B-tree deduplication (`_bt_dedup_pass`, posting lists) in the
first version is an open question; pgbench's primary keys are unique, so
dedup is not needed for it, but the on-disk format must at least *read*
posting-list tuples if compatibility with PostgreSQL-written indexes is
claimed. Proposal: implement dedup-off writing (`deduplicate_items = off`
equivalent) first, keep the tuple-format code able to parse posting lists,
add dedup as a later task. Suffix truncation, page splits (including the
"split point" logic), Lehman-Yao right-link traversal, and the
`_bt_search`/`_bt_first`/`_bt_next` scan machinery are ported from
`nbtree` as-is; this is the single largest storage component and is treated
as a near-mechanical port.

### 2.6 FSM and visibility map

Two forks accompany each heap relation:

- **Free space map** (`_fsm` fork): a tree of pages, each byte recording
  free space in a heap page divided by 32; internal levels aggregate
  maxima. Ported from `src/backend/storage/freespace/`. FSM updates are
  not WAL-logged for data correctness; the fork is advisory and
  reconstructible. simplepg keeps the same contract: losing the FSM costs
  performance, never correctness.
- **Visibility map** (`_vm` fork): 2 bits per heap page
  (`VISIBILITYMAP_ALL_VISIBLE`, `VISIBILITYMAP_ALL_FROZEN`). Setting VM
  bits is WAL-logged (in PG 19 via full-page image of the VM page,
  `log_newpage_buffer`, inside the vacuum/prune operation — the old
  `XLOG_HEAP2_VISIBLE` record, 0x40, no longer exists) because
  index-only scans depend on it; clearing is folded into heap
  insert/update/delete records (`XLH_*_ALL_VISIBLE_CLEARED` flags). Index-only scans matter for pgbench only marginally, but the VM also
  gates vacuum skipping. Proposal: implement the VM (it is small) and
  index-only scans; the alternative (no VM, no index-only scans, vacuum
  scans everything) is listed as an open question because it changes the
  vacuum design in `03-transactions-and-mvcc.md`.

## 3. Buffer manager

### 3.1 Shared buffers as shared heap

PostgreSQL allocates `shared_buffers` (default 128 MB = 16384 buffers) in
SysV/POSIX shared memory so that independent backend *processes* share one
buffer pool. simplepg is multithreaded: one process, one thread per backend
session. "Shared memory" therefore collapses to ordinary process heap
allocated at postmaster startup, and the entire DSM/shared-memory-segment
apparatus (`src/backend/storage/ipc/`, `shmem.c`, `dsm.c`) is deleted. What
remains is the logical structure:

- `BufferBlocks`: `NBuffers × BLCKSZ` bytes of page images.
- `BufferDescriptors`: array of `BufferDesc`, one per buffer.
- `BufferTag` → buffer mapping: the buffer hash table
  (`src/backend/storage/buffer/buf_table.c`), keyed by
  `(RelFileLocator, forkNum, blockNum)` — in PostgreSQL 19
  `RelFileLocator` is `(spcOid, dbOid, relNumber)`; with no tablespaces,
  `spcOid` is always the default tablespace OID (1663) or the global
  tablespace (1664) for shared catalogs. Keeping the field preserves
  `BufferTag` layout and WAL block-reference encoding.
- Partitioned locks over the hash table (`NUM_BUFFER_PARTITIONS = 128`,
  each with its own LWLock) to reduce contention, as in PostgreSQL.

`BufferDesc` (`src/include/storage/buf_internals.h`) in PostgreSQL 19
carries only: `tag`, `buf_id`, `state`, `wait_backend_pgprocno`,
`io_wref` (AIO machinery — deleted, see §3.4), and `lock_waiters`.
There is no separate per-buffer content `LWLock` anymore: `state` is a
`pg_atomic_uint64` packing pin count in the low 18 bits
(`BUF_REFCOUNT_MASK`), a 4-bit usage count, 12 flag bits (`BM_LOCKED`,
`BM_DIRTY`, `BM_VALID`, `BM_TAG_VALID`, `BM_IO_IN_PROGRESS`, `BM_IO_ERROR`,
`BM_JUST_DIRTIED`, `BM_PIN_COUNT_WAITER`, `BM_PERMANENT`,
`BM_CHECKPOINT_NEEDED`, …), and the buffer content lock itself in the
high bits (18-bit share-lock count plus share-exclusive/exclusive bits,
`BM_LOCK_VAL_*`); content-lock waiters queue on `lock_waiters`.
(Verified against REL_19_0 `buf_internals.h` during design review;
older versions had a separate `content_lock` LWLock.)

The state word manipulation protocol is ported faithfully: pin/unpin via
atomic CAS loops on `state` (`PinBuffer`/`UnpinBuffer` in `bufmgr.c`),
`BM_LOCKED` spinlock semantics replaced by atomic test-and-set with
bounded spin then futex wait (see §3.3). This is the hottest contention
point in the system; correctness of the pin-count/usage-count/flag
interactions is subtle and is exactly the kind of code that must be ported,
not reinvented.

### 3.2 Replacement, pinning, and I/O

- Replacement: clock sweep over descriptors using the usage count
  (incremented on pin, capped at `BM_MAX_USAGE_COUNT = 5`, decremented by
  the sweep hand), with the same strategy-ring special cases PostgreSQL
  uses for bulk reads/writes (`BufferAccessStrategy`: `BAS_BULKREAD`,
  `BAS_BULKWRITE`, `BAS_VACUUM`). COPY and vacuum use rings so they do not
  evict the working set — relevant because pgbench initialization is a
  large COPY.
- `ReadBuffer`/`ReadBufferExtended` semantics preserved: pin, content lock
  (`BUFFER_LOCK_SHARE`/`EXCLUSIVE` via the buffer's LWLock), dirty marking
  (`MarkBufferDirty`), and the rule that a page's `pd_lsn` must be ≤ the
  flushed WAL LSN before the page may be written (WAL-before-data,
  enforced in `FlushBuffer` via `XLogFlush`).
- I/O is synchronous `pread`/`pwrite` on the relation file descriptor from
  the storage manager (§4). No AIO: `BM_IO_IN_PROGRESS` collapses to a
  simple "another thread is reading this buffer; wait on its condition"
  state, and `WaitIO` becomes a futex/condition wait. Read-ahead
  (`prefetch`) is dropped initially.
- Local buffers (`localbuf.c`, for temp tables): if temporary tables are
  out of scope (open question), the local buffer manager is deleted
  entirely and every relation goes through the shared pool.

### 3.3 LWLocks on futexes

PostgreSQL's LWLock (`src/backend/storage/lmgr/lwlock.c`) is a
shared/exclusive lock built on an atomic state word plus a wait queue of
`PGPROC`s parked on semaphores. In a threaded process the same design maps
directly onto Linux futexes:

- State word: one atomic `u32`/`u64`. Keeping PostgreSQL's exact bit
  layout (`LW_VAL_EXCLUSIVE`, `LW_VAL_SHARED` increments,
  `LW_FLAG_HAS_WAITERS`, `LW_FLAG_RELEASE_OK`) is not required for on-disk
  compatibility (LWLocks are never persisted), so the layout may be
  simplified; the *semantics* (shared/exclusive, wait-queue behavior
  roughly as PostgreSQL's, `LWLockAcquire` variants, tranche IDs for
  wait-event naming) are preserved.
- Waiters enqueue themselves on a per-lock queue (intrusive list through a
  per-thread `Proc` struct, the analogue of `PGPROC`), then sleep with
  `FUTEX_WAIT` on a per-thread futex word. Wakeups use `FUTEX_WAKE`.
  This replaces PostgreSQL's semaphore/`PGSemaphore` layer. The backend
  latch itself is an eventfd + atomic flag (per `01-architecture.md`
  section 6.2), because a backend must wait on its client socket and its
  latch simultaneously via `poll(2)`, which a futex word cannot do;
  `SetLatch` writes the eventfd. Pure lock waits (LWLock, heavyweight
  lock manager) use futexes as described above.
- Spinlocks (`S_LOCK`, `slock_t`) become plain atomic test-and-set with
  `std.atomic.spinLoopHint()` backoff; they protect only very short
  critical sections. No process-shared requirement exists anymore.
- Heavyweight locks (the lock manager, `lock.c`) keep PostgreSQL's design —
  hash table of `LOCK`/`PROCLOCK`, lock modes, conflict matrix — with
  `PGPROC` replaced by the per-thread `Proc`. Row-level tuple locks ride
  on this plus `t_xmax` (see `03-transactions-and-mvcc.md` §5).

Deadlock detection and lock timeouts run in the waiting backend after a
timeout (as in PostgreSQL); see the transactions document.

### 3.4 What is deleted relative to PostgreSQL

Shared memory segments and DSM; AIO (`src/backend/storage/aio/` — owner
specified non-async I/O, so only the synchronous path exists, inlined);
`io_wref` reference counting on buffer descriptors; checkpointer/bgwriter
as *processes* (they become threads, §7); the postmaster's shared-memory
reinitialization after a backend crash (a thread crash is a process
crash — see the architecture document for the failure model; there is no
"restart all backends" recovery, only WAL crash recovery on next start).

## 4. Storage manager (md.c equivalent)

The storage manager is a port of `src/backend/storage/smgr/md.c` plus the
`smgr.c` dispatch layer collapsed to a single implementation (no pluggable
SMGR API needed, but the `SMgrRelation` handle concept is kept):

- File layout: `base/<dbOid>/<relNumber>` for the main fork,
  `<relNumber>_fsm`, `<relNumber>_vm`, `<relNumber>_init` (init fork only
  for unlogged tables — dropped if unlogged tables are out of scope).
  Shared catalogs live in `global/<relNumber>`. Segments: files are split
  at `RELSEG_SIZE = 1 GB` (131072 blocks); segment *n* > 0 is
  `<relNumber>.<n>`. pgbench at scale 1 is ~16 MB per table, so segments
  are untested by pgbench but required for format compatibility at larger
  scales; the segment logic is mechanical and ported.
- `RelFileLocator` allocation: `relNumber` comes from the OID counter
  (shared with other OIDs, as in PostgreSQL, where relfilenode defaults to
  the relation's OID at creation). `CREATE DATABASE` copies template
  database files (see §6.3); there is no `CREATE TABLE` in the owner's
  statement list — tables come into existence via `CREATE DATABASE`
  initialization and, for pgbench, via the DDL pgbench issues during
  initialization, which the owner requires to work. The exact DDL subset
  pgbench needs (`CREATE TABLE`, `ALTER TABLE ... ADD PRIMARY KEY`,
  `CREATE INDEX`, `DROP TABLE IF EXISTS`, `TRUNCATE`, `VACUUM`/`ANALYZE`
  in some modes) is catalogued in the SQL-surface document; storage-wise
  each is a relation create/truncate/rewrite operation here. This tension
  between the owner's statement list and pgbench initialization DDL is
  flagged as an open question in that document and noted here because it
  determines which smgr operations must exist: create, extend, truncate,
  unlink, rename (for `CREATE DATABASE` template copy and vacuum rewrite
  if any).
- Operations: `mdcreate`, `mdextend` (zero-fill or write a supplied page;
  extension is WAL-logged at the heap/btree level, and the new page image
  is typically included as a full-page image in the extending record),
  `mdread`/`mdwrite` (`pread`/`pwrite` at `blockNum × BLCKSZ`),
  `mdtruncate`, `mdnblocks` (file size / BLCKSZ, cached in the
  `SMgrRelation` and invalidated carefully), `mdunlink` (deferred to
  commit via the pending-delete list, as in PostgreSQL: files of aborted
  creates are removed at transaction end; files of committed drops are
  removed after commit, with WAL smgr/dbase records making recovery
  consistent).
- File descriptor cache: PostgreSQL's `fd.c` virtual file descriptor layer
  (LRU cache over real FDs, `max_files_per_process`) exists because many
  processes each hold FDs. In one threaded process, a single global FD
  cache with a mutex (or partitioned locks) replaces it; the
  `AllocateFile`/`FreeFile` bookkeeping for non-relation files (WAL,
  control file) remains but simplifies. `fsync` policy follows
  PostgreSQL: relation files are fsynced at checkpoint if dirty since
  last checkpoint (tracked via the checkpointer's sync-request queue),
  WAL is fsynced per commit rules (§5.4), directory fsyncs on file
  create/unlink where PostgreSQL does them.
- `wal_level`, `fsync`, `full_page_writes`, `synchronous_commit` settings:
  the GUC surface is minimal, but these four affect storage semantics and
  are kept with PostgreSQL defaults (`wal_level = replica` equivalent
  behavior for our record set, `fsync = on`, `full_page_writes = on`,
  `synchronous_commit = on`). Whether they are user-settable or compiled
  constants is an open question; the code paths must exist either way
  because recovery correctness arguments depend on them.

## 5. WAL format

### 5.1 Segment files and LSNs

WAL lives in `pg_wal/` as segment files of `wal_segment_size` (default
16 MB), named by timeline and segment number in hex
(`%08X%08X%08X`: timeline, log, segment). LSN is a 64-bit byte offset into
the logical WAL stream (`XLogRecPtr`); `InvalidXLogRecPtr = 0`. Timeline
is always 1 (no replication, no PITR, no timeline switches — but the field
exists in segment names and the control file, and recovery must not break
if it sees timeline 1 only). Segment recycling (renaming old segments
ahead instead of unlink/create) is ported: it is a small amount of code
and avoids directory churn under pgbench load. `max_wal_size` /
`min_wal_size` checkpoint triggering is kept in simplified form (§7).

### 5.2 Record format

Each record (`src/include/access/xlogrecord.h`) is:

```c
typedef struct XLogRecord
{
    uint32 xl_tot_len;   /* total length of entire record */
    TransactionId xl_xid;/* transaction ID */
    XLogRecPtr xl_prev;  /* pointer to previous record in log */
    uint8  xl_info;      /* flag bits + info */
    RmgrId xl_rmid;      /* resource manager for this record */
    pg_crc32c xl_crc;    /* CRC of this record */
    /* XLogRecordBlockHeader / XLogRecordDataHeaderShort|Long follow */
} XLogRecord;            /* 24 bytes */
```

After the header come block references (`XLogRecordBlockHeader`: `id`,
`flags` — fork mask plus `HAS_IMAGE`, `HAS_DATA`, `WILL_INIT`, `SAME_REL`
bits — and `data_length`, then `RelFileLocator` + `BlockNumber` unless
`SAME_REL`), optional `XLogRecordBlockImageHeader` (plus a compression
header if the page image is compressed — hole compression only; WAL
compression of full-page images via pglz/LZ4/zstd is **not** implemented,
`wal_compression = off` always), then main data
(`XLogRecordDataHeaderShort`/`Long`), then the payloads. Records are
MAXALIGN-padded; a record may span segment/page boundaries with
`XLogLongPageHeaderData` continuation headers on each 8 KiB WAL page
(`XLogPageHeaderData`: `xlp_magic` — `XLOG_PAGE_MAGIC = 0xD122` in 19.0,
verified against REL_19_0 `xlog_internal.h` during design review; it
changes most major versions, so re-verify against the submodule —
`xlp_info`,
`xlp_tli`, `xlp_pageaddr`, `xlp_rem_len`).

CRC is CRC-32C (Castagnoli) over the record with `xl_crc` zeroed, computed
with the same slicing-by-8 (or hardware `crc32` instruction on x86-64)
implementation; PostgreSQL's `pg_crc32c` combine rules for header vs. data
are ported exactly, because redo validates CRC and any deviation makes
WAL unreadable by either side.

WAL insertion (`xloginsert.c`, `xlog.c` insert machinery) is one of the
most concurrency-sensitive parts of PostgreSQL: reservation of space in
the WAL buffers under `WALInsertLock` (partitioned in recent versions),
copying record data into the WAL buffer ring, and the
`Insert`/`CurrBytePos`/`LogwrtResult` bookkeeping. In a threaded process
the same structure is kept: WAL buffers are heap memory, insert locks are
our futex LWLocks, and the WAL writer thread (§7.3) plays the role of
PostgreSQL's walwriter process. Simplifying to a single insert mutex is
tempting and would work functionally, but it serializes all commits;
whether to port the partitioned design immediately or start simple is an
open question with a performance dimension pgbench will expose (pgbench
TPC-B-like at scale 1 is WAL-insert-bound at high client counts).

### 5.3 Resource managers: needed subset

`RmgrId` values (`src/include/access/rmgrlist.h`) are part of the format
and must not be renumbered. The subset simplepg emits and replays
(numeric IDs from recent versions; **verify against the 19.0 submodule**
before writing code):

| ID | Name | Needed for |
|----|------|-----------|
| 0 | `RM_XLOG_ID` | checkpoint records (`XLOG_CHECKPOINT_SHUTDOWN`/`ONLINE`), `XLOG_NOOP`, `XLOG_NEXTOID`, `XLOG_SWITCH`, parameter change |
| 1 | `RM_XACT_ID` | commit/abort records, `XLOG_XACT_ASSIGNMENT`; prepare not emitted (2PC out of scope) |
| 2 | `RM_SMGR_ID` | `XLOG_SMGR_CREATE`, `XLOG_SMGR_TRUNCATE` |
| 3 | `RM_CLOG_ID` | `XLOG_CLOG_TRUNCATE`, `XLOG_CLOG_ZEROPAGE` |
| 4 | `RM_DBASE_ID` | database create (file-copy / WAL-log strategies), `XLOG_DBASE_DROP` |
| 5 | `RM_TBLSPC_ID` | not emitted (no tablespaces) |
| 6 | `RM_MULTIXACT_ID` | only if multixacts are implemented (proposal: no; transactions doc §5) |
| 7 | `RM_RELMAP_ID` | `XLOG_RELMAP_UPDATE` for bootstrap catalogs, if PostgreSQL's catalog bootstrap structure is kept |
| 8 | `RM_STANDBY_ID` | not emitted (no standby) |
| 9 | `RM_HEAP2_ID` | prune records (`PRUNE_ON_ACCESS`/`PRUNE_VACUUM_SCAN`/`PRUNE_VACUUM_CLEANUP`), multi-insert, lock-updated, new-cid, rewrite. (PG 19 has no separate heap2 vacuum/visible/freeze records; vacuum and freeze ride the prune records.) |
| 10 | `RM_HEAP_ID` | insert, delete, update, HOT update, truncate, lock, in-place, confirm |
| 11 | `RM_BTREE_ID` | insert-leaf, split L/R, vacuum, delete, meta, reuse-page, vacuum-cleanup |
| 12–17 | hash/GIN/GiST/seq/SP-GiST/BRIN | not emitted; redo errors on them as PostgreSQL does for unregistered rmgrs |
| 18 | `RM_COMMIT_TS_ID` | only if commit timestamps are kept (proposal: no; §6.2) |
| 19 | `RM_REPLORIGIN_ID` | not emitted |
| 20 | `RM_GENERIC_ID` | not used; our code logs specific records |
| 21 | `RM_LOGICALMSG_ID` | not emitted |

(IDs verified against `src/include/access/rmgrlist.h` at REL_19_0 during
design review, 2026-12-18. Note `RM_XLOG_ID = 0` — checkpoint records belong
to it, not to `RM_XACT_ID`.)

Full-page writes: with `full_page_writes = on`, the first modification of a
page after a checkpoint includes the whole page image in the WAL record
(`BKPBLOCK_HAS_IMAGE`), protecting against torn writes. This is kept
exactly as PostgreSQL does it, including the `pd_lsn` comparison against
the redo pointer that decides whether an image is needed
(`XLogCheckBufferNeedsBackup`). It is also what makes the
checkpoint/`RedoRecPtr` machinery (§7, §8) necessary rather than optional.

### 5.4 Commit flush semantics

`synchronous_commit = on` default: a committing backend waits until WAL up
to its commit record's end LSN is flushed (`XLogFlush`) before reporting
success. Group commit emerges naturally: the first waiter flushes for
everyone whose records are already in the buffer. `commit_delay` /
`commit_siblings` are not implemented initially (open question; they only
matter for tuning). WAL fsync method is `fdatasync` (Linux default
`wal_sync_method = fdatasync`); `open_datasync` (`O_DSYNC`) is not used.

## 6. CLOG, commit_ts, SLRU

### 6.1 pg_xact (CLOG)

Transaction status lives in the `pg_xact` SLRU: 8 KiB pages, 2 bits per
XID (`TRANSACTION_STATUS_IN_PROGRESS = 0x00`, `COMMITTED = 0x01`,
`ABORTED = 0x02`, `SUB_COMMITTED = 0x03`), 32768 XIDs per page, files
named by page number in hex under `pg_xact/`. `TransactionIdDidCommit` /
`TransactionIdDidAbort` / `TransactionIdIsInProgress` consult, in order:
the backend's own XID cache, the shared proc array (running XIDs), then
CLOG. The SLRU machinery (`src/backend/access/transam/slru.c`) — shared
page cache with per-slot LRU and page-status states — is ported in
simplified form: one mutex-protected page cache is probably sufficient at
our scale, but the on-disk format and the
`XLOG_CLOG_ZEROPAGE`/`TRUNCATE` records are exact. CLOG truncation at
vacuum/checkpoint (removing pages older than the oldest needed XID) is
kept so `pg_xact` does not grow without bound during long pgbench runs.

Subtransactions/savepoints are out of scope (transactions document), so
`SUB_COMMITTED` status and `pg_subtrans` are not needed; the status code
still exists in the format and redo must not choke on it.

### 6.2 pg_commit_ts, pg_multixact, other SLRUs

- `pg_commit_ts`: only needed with `track_commit_timestamp = on`, which
  serves logical replication/conflict resolution. Proposal: **not
  implemented**; the control-file flag stays off.
- `pg_multixact`: needed only if multixacts (multiple row lockers,
  key-share locks from foreign keys) are implemented. With no foreign
  keys and a minimal row-lock design, proposal is to avoid multixacts
  entirely (transactions document §5); then `pg_multixact` is absent and
  `HEAP_XMAX_IS_MULTI` never appears in tuples we write.
- `pg_notify`, `pg_stat`, `pg_snapshots`, `pg_replslot`, `pg_twophase`:
  absent (no LISTEN/NOTIFY requirement stated, no replication, no 2PC).
  Statistics: pgbench does not read `pg_stat_*`; whether a minimal stats
  subsystem exists at all is an architecture-document question. Storage
  assumes none.

### 6.3 CREATE DATABASE and the template

`CREATE DATABASE` in PostgreSQL copies `template1` file-by-file
(`createdb` in `dbcommands.c`, strategy `file_copy`) or via WAL-logged
block copy (`wal_log` strategy). For simplepg: the initial database set
(`postgres`, `template1`, `template0`) is created by our initdb equivalent
at first startup; `CREATE DATABASE name` copies the template's files and
logs the corresponding `RM_DBASE_ID` record plus a checkpoint-forcing
record as PostgreSQL does, so recovery can reconstruct or remove a
half-created database. The catalog rows (`pg_database` entry, OID
allocation) are the catalog document's concern; storage provides: copy
directory tree, fsync, and the drop path (`XLOG_DBASE_DROP` + deferred
unlink of `base/<dbOid>/`).

## 7. Checkpoint and background writer (minimal port)

Owner requirement: background writer and checkpointer are ported, minimal
parts only. Both become dedicated threads in the postmaster process.

### 7.1 Checkpointer thread

Responsibilities, reduced to the essential:

1. Wake on request (explicit `CHECKPOINT` — if the statement is supported;
   it is not in the owner's list, but tests will want it; open question),
   on `checkpoint_timeout` (default 5 min), or when WAL volume since last
   checkpoint exceeds `max_wal_size` (default 1 GB) — signaled from WAL
   insertion.
2. Write a checkpoint record (`XLOG_CHECKPOINT_SHUTDOWN` or
   `XLOG_CHECKPOINT_ONLINE` under `RM_XLOG_ID`) containing the
   `CheckPoint` struct (`src/include/catalog/pg_control.h`): redo LSN,
   `ThisTimeLineID`/`PrevTimeLineID`, `fullPageWrites`, `wal_level`,
   `logicalDecodingEnabled`, `nextXid` (64-bit `FullTransactionId`),
   `nextOid`,
   `nextMulti`, `nextMultiOffset`, oldest active XID, oldest multi,
   timestamp, and the other fields PostgreSQL 19 defines — copied exactly,
   since recovery reads it and the control file mirrors it.
3. Flush all dirty buffers (the `BufferSync` clock-sweep pass with
   checkpoint write pacing — `checkpoint_completion_target` smoothing is
   kept in simple form: spread writes over the target fraction of the
   checkpoint interval; exact PostgreSQL pacing math is not required for
   correctness).
4. fsync relation files dirtied since the previous checkpoint (the sync
   request queue), fsync WAL, update `pg_control` (`checkPoint`,
   `checkPointCopy`), fsync control file and directory.
5. Recycle/remove WAL segments older than the redo point (respecting
   `wal_keep_size = 0`; no replication slots to hold WAL back).
6. Truncate CLOG (and other SLRUs if present) below the oldest XID still
   needed; update the control file's oldest-XID fields.
7. Absorb fsync requests as PostgreSQL's checkpointer does
   (`AbsorbSyncRequests`).

Crash safety argument is PostgreSQL's: recovery starts at the last
checkpoint's redo LSN; every page modified after that point either has its
changes in WAL records after the redo point or was flushed with a
`pd_lsn` that recovery checks before applying records
(`PageGetLSN(page) >= record LSN` ⇒ skip). Full-page writes after each
checkpoint bound torn-page risk.

### 7.2 Background writer thread

The bgwriter's job is to write dirty buffers ahead of demand so backends
rarely wait on eviction writes. Minimal port:

- Periodic wakeup (`bgwriter_delay`, default 200 ms), scan ahead of the
  clock-sweep hand up to `bgwriter_lru_maxpages` (default 100) buffers,
  write dirty ones (respecting WAL-before-data: flush WAL to the page's
  `pd_lsn` first), do not pin/evict — only clean.
- `bgwriter_lru_multiplier` adaptive scan sizing: keep a simple version.
- The checkpointer owns sync requests; bgwriter only cleans buffers.

If measurements show bgwriter is unnecessary at pgbench scale with large
`shared_buffers`, it still exists (owner asked for the port) but may idle.

### 7.3 WAL writer thread

PostgreSQL's walwriter process flushes WAL buffers periodically
(`wal_writer_delay`, default 200 ms) so that `synchronous_commit = off`
transactions and page write-outs do not stall. Ported as a thread with
the same simple loop: wake, `XLogFlush` up to the current insert
position, sleep. It also drives the "WAL volume since checkpoint"
accounting that triggers checkpoints.

### 7.4 Autovacuum

Vacuum strategy is decided in `03-transactions-and-mvcc.md` §4; storage
only notes that if a background vacuum thread exists, it is a normal
backend-like thread using the same buffer/WAL machinery, and its
`XLOG_HEAP2_PRUNE_*` records are ordinary WAL.

## 8. Recovery (redo only)

Startup sequence (postmaster thread, before accepting connections):

1. Read `pg_control`; verify format versions, block size, segment sizes.
   If the previous shutdown was clean (`DB_SHUTDOWNED`), still verify
   consistency; if not (`DB_IN_PRODUCTION` / `DB_IN_CRASH_RECOVERY`),
   enter crash recovery.
2. Determine redo start: `checkPointCopy.redo` from the control file;
   scan WAL from the last checkpoint record forward to find the true end
   of valid WAL (CRC and `xl_prev` chain validation, `ReadRecord`
   logic), tolerating a torn/partial final record — that is the normal
   crash case, not an error.
3. Replay records from redo LSN to end of WAL, dispatching by `xl_rmid`
   to each resource manager's redo function. Block references are applied
   through the buffer manager with the standard rule: if the page's
   `pd_lsn` ≥ record LSN, skip (already applied); if the record carries
   a full-page image, restore the image (with hole reconstruction) and
   set `pd_lsn`. Relation extension during redo (heap insert with init
   flag, smgr create/truncate records) recreates files as needed.
4. During replay, XID assignment records (`XLOG_XACT_ASSIGNMENT`) and
   commit/abort records rebuild CLOG status; the next XID is advanced
   past every XID seen. At end of recovery, transactions that were in
   progress at crash are treated as aborted (PostgreSQL's exact mechanism
   in `StartupXLOG` / xact redo is ported).
5. Write an end-of-recovery checkpoint, set state `DB_IN_PRODUCTION`,
   start bgwriter/checkpointer/walwriter threads, open the listening
   socket.

Explicitly not supported: archive recovery, PITR (`recovery_target_*`),
standby mode. `restore_command` etc. do not exist.

One threaded-architecture consequence: PostgreSQL can restart backends
after a backend crash and redo from the last checkpoint while the
postmaster survives. simplepg cannot: a fatal fault in any backend thread
takes the process down, and recovery is the full startup path above.
This makes memory safety in the Zig port a correctness issue, not just a
robustness one, and is called out in the architecture document.

## 9. Porting notes (C → Zig)

- On-disk structs: `extern struct` + `comptime` size/offset assertions
  mirroring PostgreSQL's static asserts. Bitfields (`ItemIdData`,
  `IndexTupleData.t_info`, `BufferDesc.state`) become `packed struct`
  with explicit bit widths; endianness is fixed little, asserted at
  startup.
- `palloc`/memory contexts: storage code allocates long-lived structures
  (buffer descriptors, WAL buffers) once at startup from a general
  allocator; per-operation scratch uses arena allocators reset per
  statement/transaction (see architecture document). No `ereport` longjmp:
  errors are Zig error unions; the storage layer must be careful that a
  failed operation never leaves a buffer pinned or a content lock held —
  `defer` for unpin/unlock is the idiom, and every early return path in
  ported code needs auditing against the C original's `PG_TRY` cleanup.
- Atomics: `std.atomic.Value` with explicit memory ordering; PostgreSQL's
  `pg_atomic_uint32` operations and memory barriers map to `.seq_cst`
  initially, relaxed only where the C code's ordering argument is
  understood and documented.
- The flex/bison parser is irrelevant to this document; storage has no
  parser surface.

## Open questions

1. Is bidirectional data-directory compatibility with stock PostgreSQL
   19.0 an actual goal (boot a simplepg directory with PostgreSQL), or is
   format compatibility a porting discipline only? This decides how much
   catalog/bootstrap compatibility (§6.3, relmapper) is required.
2. TOAST out of scope (§2.4): confirm. Wide `text` values then cap at
   ~8 KB/row with a hard error.
3. Data checksums on by default (PostgreSQL 19 default) or off for speed?
   Implementation exists either way.
4. B-tree deduplication: write-side dedup deferred, read-side posting-list
   parsing kept — confirm, or drop both?
5. Visibility map + index-only scans: implement (proposed) or omit and
   simplify vacuum?
6. Temporary and unlogged tables: in or out? Affects local buffers, init
   fork, and several WAL paths. pgbench does not need either; psql
   interactive use might want temp tables.
7. WAL insertion locking: port partitioned `WALInsertLock` immediately or
   start with a single mutex and measure with pgbench first?
8. GUC surface for storage (`shared_buffers`, `wal_level`, `fsync`,
   `full_page_writes`, `synchronous_commit`, checkpoint/bgwriter knobs):
   real GUCs, config file only, or compiled constants initially?
9. `CHECKPOINT` statement and `pg_stat_*` views: not in the owner's
   statement list; needed for testing/operations. Add as utility
   statements?
10. Multixact avoidance (§6.2) depends on the row-lock design in the
    transactions document; if key-share locks are wanted later,
    `pg_multixact` and `RM_MULTIXACT_ID` come back.
11. Exact `RmgrId` numbers, `XLOG_PAGE_MAGIC`, `CheckPoint` struct fields,
    and heap2 info codes must be verified against the 19.0 submodule
    before implementation; this document's values are from recent-version
    memory.
