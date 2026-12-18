# Heap Access Method

<details>
<summary>Relevant source files</summary>

- [`src/backend/access/heap/heapam.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/heap/heapam.zig)
- [`src/backend/access/heap/vacuum.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/heap/vacuum.zig)
- [`src/backend/access/heap/visibilitymap.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/heap/visibilitymap.zig)
- [`src/backend/executor/executor.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/executor/executor.zig)
- [`src/backend/catalog/catalog_access.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/catalog/catalog_access.zig)
- [`src/backend/commands/ddl.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/commands/ddl.zig)

</details>

The heap access method is simplepg's table storage: a Zig port of the relevant parts of PostgreSQL's `heapam.c`, `heapam_visibility.c`, `heapam_handler.c` (sequential scan), `pruneheap.c`, `freespace.c`, `visibilitymap.c` and lazy `vacuum`/`analyze`, restricted to the simplepg subset (READ COMMITTED only, no TOAST, no multixact, no speculative insertion, no logical decoding — see the module comment at the top of `src/backend/access/heap/heapam.zig`). On-disk tuple headers, WAL record layouts and FSM/VM page shapes are byte-compatible with PostgreSQL REL_19_0, verified by `comptime` offset assertions on `HeapTupleHeaderData`.

Control enters from three directions: the executor's scan and ModifyTable nodes (`src/backend/executor/executor.zig` calls `heapBeginScan`, `heapInsert`, `heapUpdate`, `heapDelete`; `heapLockTuple` is exported for row locking but has no production caller outside `heapam.zig` at this commit), catalog access (`src/backend/catalog/catalog_access.zig` uses the same entry points with `.self` scans), and the `VACUUM`/`ANALYZE` command (`src/backend/commands/ddl.zig` calls `vacuum.vacuumRelation` and `vacuum.analyzeRelation`). Everything leaves through the buffer manager (`bufmgr.BufferPool`: pages of the `main`, `fsm` and `vm` forks), the WAL writer (`xlog.WalWriter` via `xlog.RecordBuilder`), the commit log (`clog.Clog`, consulted for visibility), and — during vacuum only — the B-tree AM (`nbtree.btbulkdelete`).

## Components

- [12.1 Heap Tuple Format](12-Heap-Access-Method/12.1-Heap-Tuple-Format.md) — `HeapTupleHeaderData`, infomask bits, `formTuple`/`deformTuple` converting between `Datum` arrays and on-disk tuple bytes.
- [12.2 Tuple Visibility](12-Heap-Access-Method/12.2-Tuple-Visibility.md) — `Heap.satisfiesMVCC`, `satisfiesSelf`, `satisfiesAny`, `satisfiesDirty`, `satisfiesUpdate`, plus hint-bit caching of CLOG answers.
- [12.3 Relation Handles and Free Space Map](12-Heap-Access-Method/12.3-Relation-Handles-and-Free-Space-Map.md) — `HeapRel`, the single-level `Fsm` in the `_fsm` fork, and page selection for inserts.
- [12.4 Insert, Update, Delete and Row Locking](12-Heap-Access-Method/12.4-Insert-Update-Delete-and-Row-Locking.md) — `heapInsertTuple`, `heapUpdate` (HOT vs non-HOT), `heapDelete`, `heapLockTuple` and their WAL records.
- [12.5 Sequential Scan](12-Heap-Access-Method/12.5-Sequential-Scan.md) — `HeapScan.getNext`, HOT-chain following and on-access pruning during scans.
- [12.6 HOT Pruning](12-Heap-Access-Method/12.6-HOT-Pruning.md) — `prunePageLocked` collapsing dead HOT chains and `repairFragmentation`.
- [12.7 Vacuum, Analyze and Visibility Map](12-Heap-Access-Method/12.7-Vacuum-Analyze-and-Visibility-Map.md) — three-pass `vacuumRelation`, freezing, `analyzeRelation` with reservoir sampling, the in-memory statistics store, and the `_vm` fork.

## Subsystem diagram

```mermaid
flowchart TD
    EXEC["executor.zig: scan and ModifyTable nodes"]
    CAT["catalog_access.zig"]
    DDL["ddl.zig: VACUUM / ANALYZE"]
    SCAN["heapam.zig: HeapScan.getNext"]
    DML["heapam.zig: heapInsertTuple / heapUpdate / heapDelete"]
    VIS["heapam.zig: Heap.satisfies* visibility"]
    PRUNE["heapam.zig: prunePageLocked"]
    FSM["heapam.zig: Fsm"]
    VAC["vacuum.zig: vacuumRelation / analyzeRelation"]
    VM["visibilitymap.zig"]
    BUF["bufmgr.BufferPool"]
    WAL["xlog.WalWriter"]
    CLOG["clog.Clog"]
    BT["nbtree.btbulkdelete"]

    EXEC --> SCAN
    EXEC --> DML
    CAT --> SCAN
    CAT --> DML
    DDL --> VAC
    SCAN --> VIS
    DML --> VIS
    SCAN -->|"pd_prune_xid old"| PRUNE
    DML -->|"page tight"| PRUNE
    DML --> FSM
    DML -->|"clear bits"| VM
    VAC --> PRUNE
    VAC -->|"set bits"| VM
    VAC --> FSM
    VAC -->|"pass 2"| BT
    VAC -->|"ANALYZE"| SCAN
    VIS --> CLOG
    DML --> WAL
    PRUNE --> WAL
    VAC --> WAL
    FSM --> BUF
    VM --> BUF
    SCAN --> BUF
```

## Data flow

The main path is a DML statement writing a row and a later scan reading it back.

1. **Tuple formation.** `heapam.zig:heapInsert` calls `formTuple(heap.alloc, rel.desc(), values)` to turn a `Datum` slice into header-plus-data bytes, then delegates to `heapam.zig:heapInsertTuple`.
2. **Header stamping.** `heapInsertTuple` rejects tuples over `MaxHeapTupleSize` (8160 bytes, `error.RowTooBig`), sets `t_xmin = txn.xid` (or `FrozenTransactionId` with `HEAP_XMIN_FROZEN` when `InsertOptions.frozen`), `t_xmax = InvalidTransactionId`, `t_cid = txn.cid`, and `HEAP_XMAX_INVALID`.
3. **Page selection.** `Fsm.getPageWithFreeSpace(needed)` linearly scans bottom-level FSM leaves for a block whose category is large enough; `InvalidBlockNumber` means extend via `bufmgr.BufferPool.extendBuffer`. If the chosen page is tight, `prunePageLocked` is tried opportunistically; if space is still short the real free space is recorded with `Fsm.recordFreeSpace` and the loop retries.
4. **Placement and WAL.** Under the exclusive buffer lock the tuple is added with `bufpage.pageAddItem`, its `t_ctid` is set to its own TID, `setPrunable` updates `pd_prune_xid`, and `clearAllVisible` drops `PD_ALL_VISIBLE`. If that flag was set, `visibilitymap.zig:pinAndClear` clears the VM bits and the VM buffer is registered as block 1 of the same `XLOG_HEAP_INSERT` record. `heap.wal.insertReturningStart` returns the LSN stamped into `pd_lsn`.
5. **Update/delete.** `heapUpdate` and `heapDelete` re-fetch the tuple under an exclusive lock (`fetchTuple`) and gate on `Heap.satisfiesUpdate`, which returns a `TM_Result` plus `TM_FailureData`. `heapUpdate` chooses HOT when no indexed attribute (`HeapRel.indexed_atts`) changed and the new version fits on the same page; otherwise it places the new version with `placeNewTuple` and finishes with `finishUpdate`.
6. **Scan.** `heapam.zig:heapBeginScan` captures `nblocks`; `HeapScan.getNext` walks blocks under a share lock, skips `LP_UNUSED`/`LP_DEAD`, follows `LP_REDIRECT` and HOT chains (`visitChain`), and applies the visibility function selected by `ScanKind` in `visitTuple` before deforming values into `HeapScan.values`.
7. **Cleanup.** `vacuum.zig:vacuumRelation` prunes and classifies every page with `satisfiesVacuum`, freezes old tuples, sets VM bits, removes index entries through `nbtree.btbulkdelete`, then turns `LP_DEAD` into `LP_UNUSED` and refreshes FSM entries.

```mermaid
sequenceDiagram
    participant EX as "executor.zig"
    participant HA as "heapam.zig"
    participant FS as "Fsm"
    participant BP as "BufferPool"
    participant VMAP as "visibilitymap.zig"
    participant WL as "WalWriter"
    EX->>HA: heapInsert values, txn
    HA->>HA: formTuple then heapInsertTuple
    HA->>FS: getPageWithFreeSpace needed
    FS-->>HA: block or InvalidBlockNumber
    HA->>BP: readBuffer or extendBuffer, exclusive lock
    HA->>HA: pageAddItem, setTupleCtid, clearAllVisible
    HA->>VMAP: pinAndClear if PD_ALL_VISIBLE was set
    HA->>WL: insertReturningStart XLOG_HEAP_INSERT
    WL-->>HA: record start LSN
    HA->>BP: set pd_lsn, unlock and unpin
    HA->>FS: recordFreeSpace block, avail
    HA-->>EX: ItemPointer
```

## Shared data types

The handle carrying shared heap state, passed as `*Heap` to every operation:

```zig
// src/backend/access/heap/heapam.zig:Heap (line 523)
pub const Heap = struct {
    alloc: std.mem.Allocator,
    pool: *bufmgr.BufferPool,
    wal: *xlog.WalWriter,
    clog: *clog_mod.Clog,
    /// Redo point of the latest checkpoint; pages with pd_lsn below
    /// this need a full-page image on first modification after it
    /// (XLogCheckBufferNeedsBackup). Updated by the checkpointer.
    redo_lsn: std.atomic.Value(u64) = .init(0),
    full_page_writes: bool = true,
    /// Oldest xmin horizon for pruning decisions; the caller
    /// (proc array) refreshes it. Invalid = nothing running.
    oldest_xmin: std.atomic.Value(u32) = .init(InvalidTransactionId),
```

`pool`, `wal` and `clog` are the three subsystems the heap writes to or consults. `redo_lsn` drives `Heap.needsBackup` (full-page image when `pd_lsn < redo_lsn` and `full_page_writes`). `oldest_xmin` is the single horizon used by on-access pruning, `prunePageLocked` and `vacuumRelation`.

The relation handle every operation takes:

```zig
// src/backend/access/heap/heapam.zig:HeapRel (line 798)
pub const HeapRel = struct {
    rel: *const Relation,
    locator: smgr_mod.RelFileLocator,
    indexed_atts: []const u16 = &.{},
```

`rel` supplies the `TupleDesc` (`HeapRel.desc()` returns `rel.rd_att`); `locator` names the files of all three forks; `indexed_atts` (1-based attnums) is what `heapUpdate` checks to decide HOT eligibility.

Tuple identity and per-backend transaction context:

```zig
// src/backend/access/heap/heapam.zig:ItemPointer (line 83)
pub const ItemPointer = struct {
    block: BlockNumber = InvalidBlockNumber,
    offset: OffsetNumber = bufpage.InvalidOffsetNumber,
```

```zig
// src/backend/access/heap/heapam.zig:TxnCtx (line 518)
pub const TxnCtx = struct {
    xid: TransactionId = InvalidTransactionId,
    cid: u32 = 0,
};
```

`ItemPointer` is the TID returned by inserts, stored in `t_ctid` and in index entries. `TxnCtx.xid` is `InvalidTransactionId` when the backend has no XID yet; `cid` is the current command id used for same-transaction visibility.

Outcome of a write attempt, shared by `satisfiesUpdate`, `heapDelete`, `heapLockTuple` and `heapUpdate`:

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
```

On a non-`ok` result, `TM_FailureData.ctid` points at the newer version (for `updated`), `xmax` names the transaction to wait for (for `being_modified`), and `cmax` is filled for `self_modified`. `heapUpdate` wraps this in `UpdateResult` with `new_tid`, `hot` and `indexed_cols_changed`, which tells the executor whether index entries must be inserted. The on-disk tuple header (`HeapTupleHeaderData`) is covered in [12.1 Heap Tuple Format](12-Heap-Access-Method/12.1-Heap-Tuple-Format.md); vacuum's `Options`/`Result` in [12.7](12-Heap-Access-Method/12.7-Vacuum-Analyze-and-Visibility-Map.md).

## Key design decisions

- **No blocking on row locks.** `heapUpdate`, `heapDelete` and `heapLockTuple` implement only PostgreSQL's `wait=false` path: a concurrent modifier yields `TM_Result.being_modified`, and the executor's EvalPlanQual loop waits and retries (module comment in `heapam.zig`).
- **No combo CIDs.** A tuple inserted and deleted by the same transaction stores cmax in `t_cid`; cmin is lost, which `satisfiesMVCC` accounts for by treating such a row as deleted by its own transaction.
- **No multixact.** `heapLockTuple` cannot record a second locker; a concurrent lock returns `being_modified`.
- **Full tuple data in WAL.** INSERT/UPDATE records always set `XLH_*_CONTAINS_NEW_TUPLE` and never use prefix/suffix compression.
- **Single-level FSM.** Only bottom-level FSM pages exist, searched linearly; the fork is advisory and not WAL-logged.
- **VM bits ride on heap WAL records.** VM changes are never logged separately: the VM buffer is registered in the heap record (insert/delete block 1, update blocks 2/3, prune/vacuum block 1). Lock order is heap then VM everywhere (`visibilitymap.zig` module comment).
- **Pruning is narrow.** `prunePageLocked` only collapses dead HOT chains and removes dead HOT roots; it does not freeze, set VM bits, or reclaim non-HOT dead tuples — that is `vacuumRelation`'s job.
- **Vacuum scans every page.** There is no VM-based skipping, so `reltuples` is an exact live count; ANALYZE statistics live in a process-global in-memory store rather than `pg_statistic` (`vacuum.zig` module comment).

See also: [11 Storage Layer](11-Storage-Layer.md), [13 B-Tree Indexes](13-B-Tree-Indexes.md), [14 Transactions](14-Transactions.md), [15 Write-Ahead Log and Recovery](15-Write-Ahead-Log-and-Recovery.md), [10 Executor](10-Executor.md).

Sources:

- src/backend/access/heap/heapam.zig
- src/backend/access/heap/vacuum.zig
- src/backend/access/heap/visibilitymap.zig
- src/backend/executor/executor.zig
- src/backend/catalog/catalog_access.zig
- src/backend/commands/ddl.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
