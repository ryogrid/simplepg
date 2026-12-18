# Glossary

<details>
<summary>Relevant source files</summary>

- [`src/backend/access/heap/heapam.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/heap/heapam.zig)
- [`src/backend/access/nbtree/nbtree.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/nbtree/nbtree.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/backend/access/transam/xlog.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xlog.zig)

</details>

simplepg is a Zig port of a subset of PostgreSQL, and its storage and transaction code keeps PostgreSQL's vocabulary almost word for word: XID, CID, LSN, CLOG, HOT, TID, xmin/xmax, infomask, high key, right link, full-page image, resource manager. This page defines those terms as they are actually implemented in the four core files that use them most — the heap access method (`heapam.zig`), the B-tree access method (`nbtree.zig`), the transaction manager (`xact.zig`) and the write-ahead log (`xlog.zig`) — and points each term at the Zig symbol that embodies it. Where simplepg deliberately deviates from PostgreSQL (no subtransactions, no combo CIDs, no multixact, one WAL insert lock), the definition says so, because the PostgreSQL meaning of the word would otherwise mislead.

For the full treatment of each subsystem see [12 Heap Access Method](12-Heap-Access-Method.md), [13 B-Tree Indexes](13-B-Tree-Indexes.md), [14 Transactions](14-Transactions.md) and [15 Write-Ahead Log and Recovery](15-Write-Ahead-Log-and-Recovery.md). For broader context start at [1 Overview](1-Overview.md).

## Responsibilities

What the glossary terms name, by subsystem:

- **Transaction identity and state** — `TransactionId` (XID), command id (CID), `TxnState`, implicit vs explicit blocks, snapshots, and the commit/abort ordering in `src/backend/access/transam/xact.zig:Backend`.
- **Cluster-wide shared state** — `Shared` bundles the storage manager, buffer pool, WAL writer, CLOG, heap handle, XID generator, proc array, invalidation queue, OID counter and waits-for graph (`src/backend/access/transam/xact.zig:Shared`).
- **Tuple versioning (MVCC)** — `HeapTupleHeaderData` with `t_xmin`/`t_xmax`/`t_cid`/`t_ctid`, infomask hint bits, and the visibility predicates `satisfiesMVCC`, `satisfiesSelf`, `satisfiesAny`, `satisfiesDirty`, `satisfiesUpdate` (`src/backend/access/heap/heapam.zig:Heap`).
- **Concurrent modification results** — `TM_Result` and `TM_FailureData`, returned by `heapDelete`/`heapUpdate`/`heapLockTuple` instead of blocking.
- **HOT and pruning** — heap-only tuples, `HEAP_HOT_UPDATED`, redirect line pointers and `prunePageLocked`.
- **B-tree structure** — metapage, high key, right link, pivot tuple, posting list, heap-TID tiebreaker, suffix truncation, fillfactor (`src/backend/access/nbtree/nbtree.zig`).
- **WAL framing** — LSN (`XLogRecPtr`), segment, page header, `XLogRecord`, resource manager (`RmgrId`), block reference, full-page image, group commit (`src/backend/access/transam/xlog.zig`).

## Processing flow

The terms are easiest to place on the path of one autocommit write statement. Each node is a real function; the glossary terms in each label are the ones that function creates or consumes.

```mermaid
flowchart TD
    A["xact.zig: Backend.statementBegin - TxnState idle to in_block, implicit"] --> B["xact.zig: Backend.getSnapshot - statement Snapshot, curcid"]
    B --> C["xact.zig: Backend.ensureXid - lazy XID, proc array slot, CLOG extend"]
    C --> D["heapam.zig: heapInsert or heapUpdate - t_xmin, t_xmax, t_cid, ctid"]
    D -->|"HOT or new page"| E["heapam.zig: UpdateResult.hot"]
    D --> F["xlog.zig: RecordBuilder.registerBuffer - BlockRef, needs_backup"]
    E --> G["nbtree.zig: btinsert - index tuple, heap TID"]
    G --> F
    F --> H["xlog.zig: WalWriter.insert - XLogRecord, xl_prev, CRC, LSN"]
    H --> I["xact.zig: Backend.statementEnd - commandCounterIncrement"]
    I --> J["xact.zig: commitInternal - commit record"]
    J --> K["xlog.zig: WalWriter.flush - fdatasync, group commit"]
    K --> L["xact.zig: clog.setTreeStatus committed"]
    L --> M["xact.zig: finishTransaction - proc array clear, wake waiters, invalidations"]
```

Notes on the flow:

- A read-only statement stops after `getSnapshot`; it never calls `ensureXid`, so it never consumes an XID (`src/backend/access/transam/xact.zig:Backend.getSnapshot`).
- Index maintenance (`btinsert`) is skipped for a HOT update; `UpdateResult.hot` tells the caller so (`src/backend/access/heap/heapam.zig:UpdateResult`).
- `WalWriter.flush` runs on commit only when synchronous commit is wanted, or is forced when the commit record carries pending relation deletes (`src/backend/access/transam/xact.zig:Backend.commitInternal`).

When a write meets a row another transaction is modifying, the heap returns instead of blocking, and the transaction manager does the waiting:

```mermaid
sequenceDiagram
    participant EX as "Executor caller"
    participant HA as "heapam.zig"
    participant BK as "xact.zig Backend"
    participant SH as "xact.zig Shared"
    EX->>HA: heapUpdate or heapDelete
    HA->>HA: satisfiesUpdate on t_xmax
    HA-->>EX: TM_Result being_modified plus TM_FailureData
    EX->>BK: waitForXact with tmfd.xmax
    BK->>SH: register wait_edges slot entry
    BK->>BK: detectCycleLocked
    BK->>SH: futex wait on wait_gen
    SH-->>BK: wakeXactWaiters at any txn end
    BK-->>EX: return when CLOG status not in_progress
    EX->>HA: re-fetch and retry
```

## Key files

| file | role |
|---|---|
| `src/backend/access/transam/xact.zig` | `Shared` (cluster state), `Backend` (per-session transaction state machine), `TxnState`, `waitForXact` deadlock detection |
| `src/backend/access/transam/xlog.zig` | `XLogRecPtr`, `XLogRecord`, `RmgrId`, `RecordBuilder`, `BlockRef`, `WalWriter`, `Reader` |
| `src/backend/access/heap/heapam.zig` | `HeapTupleHeaderData`, `ItemPointer`, infomask bits, `TM_Result`, `TxnCtx`, `Heap` visibility, `heapInsert`/`heapUpdate`/`heapDelete`/`heapLockTuple`, `HeapScan`, `prunePageLocked`, FSM categories |
| `src/backend/access/nbtree/nbtree.zig` | `BTPageOpaqueData`, `BTMetaPageData`, `IndexDesc`, `KeyColumn`, `ScanKey`, `btinsert`, `btbeginscan`, `btbuild`, `btbulkdelete` |

## Public API / entry points

The glossary's terms surface in these signatures:

```zig
// src/backend/access/transam/xact.zig
pub fn statementBegin(self: *Backend) !void
pub fn statementEnd(self: *Backend) !void
pub fn statementError(self: *Backend) !void
pub fn ensureXid(self: *Backend) !TransactionId
pub fn getSnapshot(self: *Backend) !*const Snapshot
pub fn waitForXact(self: *Backend, xid: TransactionId) !void

// src/backend/access/transam/xlog.zig
pub fn insert(self: *WalWriter, builder: *RecordBuilder) !XLogRecPtr
pub fn flush(self: *WalWriter, lsn: XLogRecPtr) !void
pub fn next(self: *Reader) !?Record

// src/backend/access/heap/heapam.zig
pub fn heapInsert(heap: *Heap, rel: HeapRel, values: []const Datum, txn: TxnCtx, options: InsertOptions) !ItemPointer
pub fn heapDelete(heap: *Heap, rel: HeapRel, tid: ItemPointer, txn: TxnCtx, tmfd: *TM_FailureData) !TM_Result
pub fn heapUpdate(heap: *Heap, rel: HeapRel, tid: ItemPointer, new_values: []const Datum, txn: TxnCtx, tmfd: *TM_FailureData) !UpdateResult
pub fn heapBeginScan(heap: *Heap, rel: HeapRel, snapshot: ?*const Snapshot, txn: TxnCtx, kind: ScanKind) !HeapScan

// src/backend/access/nbtree/nbtree.zig
pub fn btinsert(env: Env, desc: IndexDesc, values: []const Datum, tid: ItemPointer, visibility: ?HeapVisibility) Error!void
pub fn btbeginscan(env: Env, desc: IndexDesc, keys: []const ScanKey, dir: ScanDirection) Error!Scan
```

## Glossary of terms

### Transactions (`xact.zig`)

| Term | Meaning in simplepg | Symbol |
|---|---|---|
| XID / `TransactionId` | 32-bit transaction id. Assigned lazily on the first write or row lock, never for read-only statements. `InvalidTransactionId` (0) means "none assigned". | `src/backend/access/transam/xact.zig:Backend.ensureXid` |
| CID / command id | Per-transaction statement counter `Backend.cid`; incremented by `commandCounterIncrement` at every successful `statementEnd`, and copied into the snapshot's `curcid`. | `src/backend/access/transam/xact.zig:Backend.commandCounterIncrement` |
| Snapshot | READ COMMITTED statement snapshot taken lazily by `getSnapshot` from the proc array and dropped at `statementEnd` / `statementError` / transaction end. Visibility code uses its `xmax`, `curcid` and `xidInProgress`. | `src/backend/access/transam/xact.zig:Backend.getSnapshot` |
| Implicit transaction | Autocommit wrapper started by `statementBegin` when the backend is `idle` (`implicit = true`); committed by `statementEnd`, rolled back by `statementError`. | `src/backend/access/transam/xact.zig:Backend.statementBegin` |
| Explicit block | `BEGIN … COMMIT`. An error inside it moves `TxnState` to `aborted`; further statements fail with 25P02 until COMMIT/ROLLBACK. | `src/backend/access/transam/xact.zig:Backend.statementError` |
| Status byte | ReadyForQuery transaction status: `'I'` idle, `'T'` in block, `'E'` aborted. | `src/backend/access/transam/xact.zig:Backend.statusByte` |
| CLOG | Commit log in `pg_xact`; transaction status is written with `setTreeStatus` (committed/aborted) after the WAL record, and read with `getStatus` / `didCommit` / `didAbort`. | `src/backend/access/transam/xact.zig:Shared.clog` |
| Proc array | Array of backend slots holding running XIDs; source of snapshots and of the `oldestXmin` horizon. A slot is claimed in `Backend.init` ("sorry, too many clients already" when full). | `src/backend/access/transam/xact.zig:Shared.proc_array` |
| Oldest xmin horizon | `Heap.oldest_xmin`, refreshed by `Shared.refreshOldestXmin` after XID assignment, snapshot and transaction end; pruning only removes tuples dead before it. | `src/backend/access/transam/xact.zig:Shared.refreshOldestXmin` |
| Pending deletes / creates | Relation files to unlink at commit (DROP/TRUNCATE) or at abort (files created by the aborted transaction). Encoded into the commit/abort WAL record so redo can repeat the unlink. | `src/backend/access/transam/xact.zig:Backend.registerPendingDelete` |
| Invalidation | Relcache invalidation queued with `registerInvalidation` and broadcast in `finishTransaction`; `db_oid` 0 means a shared catalog. | `src/backend/access/transam/xact.zig:Backend.registerInvalidation` |
| Synchronous commit | Whether commit waits for `WalWriter.flush`; cluster default `Shared.synchronous_commit`, per-session override `Backend.sync_commit`. | `src/backend/access/transam/xact.zig:Backend.syncCommitWanted` |
| Waits-for graph | `Shared.wait_edges[slot]` = XID that slot waits for; used for deadlock detection with `deadlock_timeout_ms`. | `src/backend/access/transam/xact.zig:Backend.waitForXact` |
| Wraparound stop limit | `XidGen.assign` failure surfaced as "database is not accepting commands to avoid wraparound data loss". | `src/backend/access/transam/xact.zig:Backend.ensureXid` |
| OID counter | `Shared.next_oid`, seeded from recovery and never below 16384 (FirstNormalObjectId), guarded by `oid_lock`. | `src/backend/access/transam/xact.zig:Shared.init` |

### Heap and MVCC (`heapam.zig`)

| Term | Meaning in simplepg | Symbol |
|---|---|---|
| TID / ctid / `ItemPointer` | (block, offset) address of a tuple; 6 bytes on disk. `t_ctid` in a tuple header points to its newer version (or itself). | `src/backend/access/heap/heapam.zig:ItemPointer` |
| xmin / xmax | Inserting XID and deleting/locking XID stored in each tuple header. | `src/backend/access/heap/heapam.zig:HeapTupleHeaderData` |
| `t_cid` (cmin/cmax) | Command id of the insert, or of the delete when the same transaction deleted it. No combo CIDs: cmin is lost once the same transaction deletes the row. | `src/backend/access/heap/heapam.zig:Heap.satisfiesMVCC` |
| Infomask / hint bits | `t_infomask` flags such as `HEAP_XMIN_COMMITTED`, `HEAP_XMIN_INVALID`, `HEAP_XMAX_COMMITTED`, `HEAP_XMAX_INVALID`; set by `setHintBits` to cache a CLOG answer. Not WAL-logged. | `src/backend/access/heap/heapam.zig:HEAP_XMIN_COMMITTED` |
| Frozen | `HEAP_XMIN_FROZEN` = `HEAP_XMIN_COMMITTED` plus `HEAP_XMIN_INVALID` both set; visible to everyone. `InsertOptions.frozen` creates born-frozen tuples for bootstrap/catalog. | `src/backend/access/heap/heapam.zig:xminFrozen` |
| Lock-only xmax | xmax set by `heapLockTuple` with `HEAP_XMAX_LOCK_ONLY`; a locker, not a deleter, so the row stays visible. | `src/backend/access/heap/heapam.zig:xmaxIsLockedOnly` |
| `TxnCtx` | The pair (own XID, current CID) that visibility checks need. | `src/backend/access/heap/heapam.zig:TxnCtx` |
| Scan kinds | `mvcc` (snapshot), `self` (own latest command state, catalog scans), `any`, `dirty` (sees in-progress rows, sets `dirty_xmax` to wait on). | `src/backend/access/heap/heapam.zig:ScanKind` |
| `TM_Result` | Outcome of a modify attempt: `ok`, `invisible`, `self_modified`, `updated`, `deleted`, `being_modified`, `would_block`. | `src/backend/access/heap/heapam.zig:TM_Result` |
| EvalPlanQual loop | Caller-side retry: on `being_modified` the executor calls `waitForXact`, re-fetches the newer version via `TM_FailureData.ctid`, and retries. | `src/backend/access/heap/heapam.zig:TM_FailureData` |
| HOT (heap-only tuple) | Update that keeps the new version on the same page when no indexed column changed; marks old tuple `HEAP_HOT_UPDATED`, new one `HEAP_ONLY_TUPLE`, and needs no index insert. | `src/backend/access/heap/heapam.zig:heapUpdate` |
| HOT chain / redirect | Sequence of versions linked by ctid on one page. Scans enter only through root line pointers or redirects. | `src/backend/access/heap/heapam.zig:HeapScan.getNext` |
| Pruning | On-access collapse of dead HOT chains into redirect/dead/unused line pointers; no freezing, no VM bits, no reclaim of non-HOT dead tuples. | `src/backend/access/heap/heapam.zig:prunePageLocked` |
| FSM category | One byte per heap page; `FSM_CAT_STEP` = BLCKSZ/256 = 32 bytes of free space per step. Single-level map, linear search. | `src/backend/access/heap/heapam.zig:fsmSpaceAvailToCat` |
| `MaxHeapTupleSize` | 8160 bytes: largest tuple that fits on an 8 KB page. | `src/backend/access/heap/heapam.zig:MaxHeapTupleSize` |
| Visibility map (VM) | Clearing `PD_ALL_VISIBLE` also clears VM bits and registers the VM buffer in the same WAL record. | `src/backend/access/heap/heapam.zig:visibilitymap` |

### B-tree (`nbtree.zig`)

| Term | Meaning in simplepg | Symbol |
|---|---|---|
| Metapage | Block 0 (`BTREE_METAPAGE`) holding `BTMetaPageData`: magic `0x053162`, version 4, root and fast root. | `src/backend/access/nbtree/nbtree.zig:BTMetaPageData` |
| Special space / opaque | 16-byte `BTPageOpaqueData` at the end of every B-tree page: sibling links, level, flags. | `src/backend/access/nbtree/nbtree.zig:BTPageOpaqueData` |
| Right link / left link | `btpo_next` / `btpo_prev`; `P_NONE` (0) means no sibling. | `src/backend/access/nbtree/nbtree.zig:P_NONE` |
| High key | Item 1 on every non-rightmost page: upper bound of the page. A search key greater than it means "move right" (Lehman-Yao). | `src/backend/access/nbtree/nbtree.zig:needsMoveRight` |
| Pivot tuple | Separator in internal pages and high keys; `INDEX_ALT_TID_MASK` set, low 12 bits of the TID offset = number of stored key columns. | `src/backend/access/nbtree/nbtree.zig:TupleKind` |
| Suffix truncation | Pivot tuples omit trailing key columns, which then compare as minus infinity. | `src/backend/access/nbtree/nbtree.zig:BT_OFFSET_MASK` |
| Heap-TID tiebreaker | Heap TID treated as the last key column (heapkeyspace, BTREE_VERSION 4); flagged in pivots by `BT_PIVOT_HEAP_TID_ATTR`. Makes duplicate keys ordered by TID. | `src/backend/access/nbtree/nbtree.zig:ItemPointer.order` |
| Posting list | Deduplicated tuple holding many heap TIDs (`BT_IS_POSTING`). Read-only support: scans expand them, the code never writes them. | `src/backend/access/nbtree/nbtree.zig:postingCount` |
| Fillfactor | Leaf default 90 (`BTREE_DEFAULT_FILLFACTOR`), internal 70 (`BTREE_NONLEAF_FILLFACTOR`); used by bottom-up build. | `src/backend/access/nbtree/nbtree.zig:IndexDesc` |
| `BTMaxItemSize` | 2704 bytes; larger index tuples fail with `IndexRowTooBig`. | `src/backend/access/nbtree/nbtree.zig:btinsert` |
| ScanKey / strategy | Per-column condition: strategy 1..5 (`less` … `greater`) plus `search_null` / `search_not_null`. | `src/backend/access/nbtree/nbtree.zig:ScanKey` |
| Unique check | For unique indexes, equal existing keys are checked against heap liveness through the `HeapVisibility` callback; NULLs are distinct unless `nulls_not_distinct`. | `src/backend/access/nbtree/nbtree.zig:HeapVisibility` |
| Lock coupling | Insert descent holds exclusive locks hand over hand (simpler than PostgreSQL's share-lock descent). | `src/backend/access/nbtree/nbtree.zig:btinsert` |

### Write-ahead log (`xlog.zig`)

| Term | Meaning in simplepg | Symbol |
|---|---|---|
| LSN / `XLogRecPtr` | 64-bit byte position in the logical WAL stream, page headers included; `InvalidXLogRecPtr` is 0. | `src/backend/access/transam/xlog.zig:XLogRecPtr` |
| Segment | WAL file of `seg_size` bytes (default 16 MiB, power of two, 1 MiB..1 GiB), named from timeline, log and segment numbers. | `src/backend/access/transam/xlog.zig:segmentFileName` |
| WAL page | `XLOG_BLCKSZ` = 8192-byte unit with a 24-byte short or 40-byte long page header (`XLP_LONG_HEADER` on the first page of a segment). | `src/backend/access/transam/xlog.zig:XLogPageHeaderData` |
| Continuation record | A record that spans pages; the next page header has `XLP_FIRST_IS_CONTRECORD` and `xlp_rem_len` = bytes still owed. | `src/backend/access/transam/xlog.zig:XLP_FIRST_IS_CONTRECORD` |
| Resource manager (rmgr) | Subsystem owning a record type; `RmgrId` numbering is on-disk format (xact 1, clog 3, heap2 9, heap 10, btree 11). | `src/backend/access/transam/xlog.zig:RmgrId` |
| `xl_info` | High nibble = rmgr-specific opcode (e.g. `XLOG_HEAP_INSERT`, `XLOG_BTREE_SPLIT_L`), low nibble = generic `XLR_*` flags. | `src/backend/access/transam/xlog.zig:XLR_RMGR_INFO_MASK` |
| `xl_prev` | LSN of the previous record; the reader validates the chain. | `src/backend/access/transam/xlog.zig:XLogRecord` |
| Block reference | Page touched by a record (`BlockRef`): relation, fork, block, optional image and per-block data. Up to `XLR_MAX_BLOCK_ID` (32). | `src/backend/access/transam/xlog.zig:BlockRef` |
| Full-page image (FPI) | Copy of a page logged on its first modification after a checkpoint (`pd_lsn` < redo LSN and full_page_writes on); hole between `pd_lower` and `pd_upper` removed, never compressed. | `src/backend/access/heap/heapam.zig:Heap.needsBackup` |
| Redo LSN | Checkpoint redo point; `Heap.redo_lsn` and `nbtree Env.redo_lsn` compare page LSNs to it. | `src/backend/access/heap/heapam.zig:Heap` |
| WAL rule | A dirty data page is not written before its WAL; `Shared.init` installs a flush hook in the buffer pool that calls `WalWriter.flush`. | `src/backend/access/transam/xact.zig:Shared.init` |
| Group commit | Concurrent `flush` callers wait on `flush_cv` while one flusher fdatasyncs everything inserted so far. | `src/backend/access/transam/xlog.zig:WalWriter.flush` |
| End of WAL vs corrupt | Reader distinguishes a torn or zero tail (`end_of_wal`, normal after crash) from real corruption (`corrupt`, with `corrupt_reason`). | `src/backend/access/transam/xlog.zig:ReadStatus` |

## Key data structures

### `HeapTupleHeaderData` and `ItemPointer`

```zig
// src/backend/access/heap/heapam.zig:ItemPointer (line 83)
pub const ItemPointer = struct {
    block: BlockNumber = InvalidBlockNumber,
    offset: OffsetNumber = bufpage.InvalidOffsetNumber,
    ...
};

// src/backend/access/heap/heapam.zig:HeapTupleHeaderData (line 99)
pub const HeapTupleHeaderData = extern struct {
    t_xmin: TransactionId,
    t_xmax: TransactionId,
    /// t_cid (inserting/deleting command id) / t_xvac union.
    t_cid: u32,
    t_ctid_block: BlockNumber,
    t_ctid_offset: OffsetNumber,
    t_infomask2: u16,
    t_infomask: u16,
    t_hoff: u8,
};
```

- `t_xmin` / `t_xmax`: inserting and deleting (or locking) XIDs. `t_xmax` = 0 or `HEAP_XMAX_INVALID` means "not deleted".
- `t_cid`: single command id — cmin until the same transaction deletes the row, then cmax.
- `t_ctid_block` / `t_ctid_offset`: the version chain pointer; the `ItemPointer` of the next version, or of itself if newest.
- `t_infomask2`: low 11 bits (`HEAP_NATTS_MASK`) = attribute count; high bits `HEAP_KEYS_UPDATED`, `HEAP_HOT_UPDATED`, `HEAP_ONLY_TUPLE`.
- `t_infomask`: null/varwidth flags plus the XID hint bits and lock bits.
- `t_hoff`: offset of the user data.
- Invariant: on-disk size is `SizeofHeapTupleHeader` = 23 even though `@sizeOf` is 24; field offsets are asserted at comptime.

### `TxnCtx`, `TM_Result`, `TM_FailureData`

```zig
// src/backend/access/heap/heapam.zig:TM_Result (line 498)
pub const TM_Result = enum {
    ok, // TM_Ok
    invisible, // TM_Invisible
    self_modified, // TM_SelfModified
    updated, // TM_Updated
    deleted, // TM_Deleted
    being_modified, // TM_BeingModified
    would_block, // TM_WouldBlock
};

pub const TM_FailureData = struct {
    ctid: ItemPointer = .{},
    xmax: TransactionId = InvalidTransactionId,
    cmax: u32 = 0,
};

pub const TxnCtx = struct {
    xid: TransactionId = InvalidTransactionId,
    cid: u32 = 0,
};
```

`TxnCtx` is produced by `Backend.txnCtx()` in `xact.zig` and passed to every heap call. On a non-`ok` result, `TM_FailureData` tells the caller where the newer version is (`ctid`), whom to wait for (`xmax`) and, for `self_modified`, the command id (`cmax`).

### `TxnState` and `Backend`

```zig
// src/backend/access/transam/xact.zig:TxnState (line 290)
pub const TxnState = enum {
    idle, // TBLOCK_DEFAULT
    in_block, // TBLOCK_INPROGRESS (explicit or implicit)
    aborted, // TBLOCK_ABORT: error inside explicit block
};

// src/backend/access/transam/xact.zig:Backend (line 301), fields
pub const Backend = struct {
    shared: *Shared,
    alloc: Allocator,
    slot: usize,
    db_oid: Oid,
    state: TxnState = .idle,
    implicit: bool = false,
    xid: TransactionId = InvalidTransactionId,
    cid: u32 = 0,
    snapshot: ?Snapshot = null,
    sync_commit: ?bool = null,
    pending_deletes: std.ArrayList(smgr_mod.RelFileLocator) = .empty,
    pending_creates: std.ArrayList(smgr_mod.RelFileLocator) = .empty,
    pending_invals: std.ArrayList(PendingInval) = .empty,
    ...
};
```

- `slot`: proc-array index; also the index into `Shared.wait_edges`.
- `xid` is Invalid until `ensureXid`; `resetAfterEnd` returns `state`, `implicit`, `xid`, `cid` and the pending lists to their defaults.
- `snapshot` is non-null only between the first `getSnapshot` of a statement and its end.
- Invariant: `implicit` is meaningful only while `state == .in_block`; `inExplicitBlock` is `state != .idle and !implicit`.

### `XLogRecord` and `RmgrId`

```zig
// src/backend/access/transam/xlog.zig:XLogRecord (line 233)
pub const XLogRecord = extern struct {
    xl_tot_len: u32,
    xl_xid: TransactionId,
    xl_prev: XLogRecPtr,
    xl_info: u8,
    xl_rmid: u8,
    _pad: [2]u8 = .{ 0, 0 },
    xl_crc: u32,
};
```

- `xl_tot_len`: whole record length including this 24-byte header; the reader treats 0 as end of WAL and anything below 24 or above about 1020 MiB as corrupt.
- `xl_xid`: owning transaction, or Invalid for non-transactional records (CLOG zero-page, checkpoints).
- `xl_prev` and `xl_crc` are filled by `WalWriter.insertReturningStart`, the only place that knows the insert position; the CRC is CRC-32C over the body then the header prefix (`recordCrc`).
- `xl_rmid` is a `RmgrId` value; numbering follows PostgreSQL's `rmgrlist.h` and must never change.

### `BTPageOpaqueData` and `BTMetaPageData`

```zig
// src/backend/access/nbtree/nbtree.zig:BTPageOpaqueData (line 132)
pub const BTPageOpaqueData = extern struct {
    btpo_prev: BlockNumber,
    btpo_next: BlockNumber,
    btpo_level: u32,
    btpo_flags: u16,
    btpo_cycleid: u16,
};

// src/backend/access/nbtree/nbtree.zig:BTMetaPageData (line 140)
pub const BTMetaPageData = extern struct {
    btm_magic: u32,
    btm_version: u32,
    btm_root: BlockNumber,
    btm_level: u32,
    btm_fastroot: BlockNumber,
    btm_fastlevel: u32,
    btm_last_cleanup_num_delpages: u32,
    _pad: u32 = 0,
    btm_last_cleanup_num_heap_tuples: f64,
    btm_allequalimage: bool,
};
```

- `btpo_level` is 0 for leaves; `btpo_flags` carries `BTP_LEAF`, `BTP_ROOT`, `BTP_META` and the other `BTP_*` bits.
- `btm_root`/`btm_level` describe the true root; `btm_fastroot`/`btm_fastlevel` the root that descents start from.
- Layout is asserted at comptime (opaque is 16 bytes; `btm_allequalimage` at offset 40).

## Internal structure

- **Who owns which term.** `Shared` (xact.zig) is the one place that wires the shared structures together: it constructs the `Heap` with pointers to the pool, WAL writer and CLOG, and seeds `Heap.redo_lsn` and `full_page_writes` from the control file. The B-tree has no long-lived handle; each call receives an `Env` carrying the pool, optional WAL writer, XID and redo LSN.
- **Two `ItemPointer` types.** `heapam.zig` and `nbtree.zig` each define an `ItemPointer`. The heap one defaults to `InvalidBlockNumber`; the B-tree one defaults to block 0 and adds `order`, `min` and `max` because TIDs act as a sort key there. Both describe the same 6-byte on-disk TID.
- **Hint bits are a cache.** `setHintBits` only marks the buffer dirty; the CLOG remains the source of truth. Passing `InvalidBuffer` (a detached copy) skips writing hints.
- **Snapshot before hints on the delete side.** `satisfiesMVCC` checks the snapshot's `xmax` and in-progress list before consulting `HEAP_XMAX_COMMITTED`, so a deleter that was running when the snapshot was taken does not hide the row even after it commits.
- **One WAL insert lock.** `WalWriter.insert_lock` serializes all inserts; there is no WAL buffer ring, so `flush` is just "write the current partial page and fdatasync each segment touched".

## Edge cases and invariants

- **Commit ordering** (`commitInternal` then `finishTransaction`): WAL commit record, flush if wanted or forced by pending deletes, CLOG committed, proc-array clear, wake XID waiters, broadcast invalidations, then unlink pending-delete files. Abort mirrors this, but unlinks pending creates and never forces a flush.
- **CLOG page boundary.** When a new XID is a multiple of `CLOG_XACTS_PER_PAGE`, `ensureXid` WAL-logs an XACT assignment record so recovery can extend the CLOG.
- **Deadlock victim.** `detectCycleLocked` follows slot to waited XID to holder slot; the victim is the highest slot in the cycle, and it raises 40P01 only after `deadlock_timeout_ms`. Waiting happens in slices of at most 100 ms on the `wait_gen` futex. Lock order is `wait_lock` then ProcArrayLock.
- **Unsupported features fail loudly.** Isolation levels other than READ COMMITTED and savepoints raise `feature_not_supported`; a second concurrent row locker returns `being_modified` because there is no multixact.
- **WAL record start.** Records start MAXALIGN'd (8 bytes); if fewer than 24 bytes remain on a page the writer pads to the page end, so a fixed header never spans pages.
- **Torn tail is normal.** The recovery `Reader` reports a zero or truncated last record as `end_of_wal`, not as an error.
- **Index size limits.** `INDEX_MAX_KEYS` = 32 key columns; tuples above `BTMaxItemSize` (2704) are rejected.

Sources:
- src/backend/access/heap/heapam.zig
- src/backend/access/nbtree/nbtree.zig
- src/backend/access/transam/xact.zig
- src/backend/access/transam/xlog.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
