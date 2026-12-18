# B-Tree Indexes

<details>
<summary>Relevant source files</summary>

- [`src/backend/access/nbtree/nbtree.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/nbtree/nbtree.zig)
- [`src/backend/executor/executor.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/executor/executor.zig)
- [`src/backend/commands/ddl.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/commands/ddl.zig)
- [`src/backend/access/heap/vacuum.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/heap/vacuum.zig)

</details>

simplepg's only index access method is a port of the core of PostgreSQL's nbtree, contained in a single file, `src/backend/access/nbtree/nbtree.zig`. It keeps PostgreSQL's on-disk layout (metapage at block 0, 16-byte `BTPageOpaqueData` special space, `IndexTupleData` headers, pivot tuples with suffix truncation, BTREE_VERSION 4 heap-TID tiebreakers, Lehman-Yao high keys and right links) and emits WAL records under the btree resource manager with PostgreSQL's record layouts (`XLOG_BTREE_INSERT_LEAF`, `XLOG_BTREE_SPLIT_L`/`_R`, `XLOG_BTREE_NEWROOT`, `XLOG_BTREE_VACUUM`), plus full-page images for index build. The file header lists the deliberate deviations: no INCLUDE columns, only ASC/DESC and NULLS FIRST/LAST options, C collation for text, no page deletion, no writing of deduplicated posting lists (they are read-only), and exclusive-lock coupling during insert descent instead of PostgreSQL's share-lock descent.

Control enters the module through five public entry points: `btinsert` (called per row by the executor), `btbeginscan` plus `Scan.next` (index scans in the executor), `btbuild` and `createEmptyIndex` (DDL: `CREATE INDEX`, primary keys, `TRUNCATE`), and `btbulkdelete` (the index pass of VACUUM). All of them work on pages obtained from the shared buffer pool through an `Env` value and write WAL through `xlog.RecordBuilder`; heap tuples are referenced only by `ItemPointer` (heap TID), and heap visibility for unique checks is supplied by the caller through the `HeapVisibility` callback.

## Components

- [13.1 B-Tree Page and Tuple Format](13-B-Tree-Indexes/13.1-B-Tree-Page-and-Tuple-Format.md) — metapage, page opaque data, data/pivot/posting tuple encodings, `formTuple` / `deformTuple`.
- [13.2 Key Comparison and Search Keys](13-B-Tree-Indexes/13.2-Key-Comparison-and-Search-Keys.md) — `compareValues`, `compareKeys`, `SearchKey` and `compareTupleToSearch`, including NULL ordering and truncated (minus-infinity) pivot columns.
- [13.3 Insertion and Page Splits](13-B-Tree-Indexes/13.3-Insertion-and-Page-Splits.md) — `btinsert`, `checkUnique`, `splitPage`, `insertDownlink`, `newRoot` and their WAL records.
- [13.4 Index Scans](13-B-Tree-Indexes/13.4-Index-Scans.md) — `ScanKey`, `btbeginscan`, `descendToLeaf`, and the forward/backward `Scan.next` iterator.
- [13.5 Index Build and Bulk Delete](13-B-Tree-Indexes/13.5-Index-Build-and-Bulk-Delete.md) — bottom-up `btbuild` from sorted entries and `btbulkdelete` for VACUUM.

## Subsystem diagram

```mermaid
flowchart TD
    EXE["executor.zig: insertIntoIndexes"] -->|"btinsert"| INS["nbtree.zig: btinsert"]
    EXS["executor.zig: nextIndexScan"] -->|"btbeginscan, next"| SCAN["nbtree.zig: btbeginscan / Scan"]
    DDL["ddl.zig: createIndex"] -->|"btbuild"| BUILD["nbtree.zig: btbuild"]
    TRUNC["ddl.zig: truncateTable"] -->|"createEmptyIndex"| EMPTY["nbtree.zig: createEmptyIndex"]
    VAC["vacuum.zig: vacuumRelation"] -->|"btbulkdelete"| BULK["nbtree.zig: btbulkdelete"]
    INS --> UNIQ["nbtree.zig: checkUnique"]
    INS --> SPLIT["nbtree.zig: splitPage"]
    SPLIT --> DOWN["nbtree.zig: insertDownlink / newRoot"]
    INS --> CMP["nbtree.zig: compareTupleToSearch"]
    SCAN --> CMP
    INS --> FMT["nbtree.zig: formTuple / deformTuple"]
    SCAN --> FMT
    BUILD --> FMT
    INS --> BUF["bufmgr.zig: BufferPool"]
    SCAN --> BUF
    BUILD --> BUF
    BULK --> BUF
    INS --> WAL["xlog.zig: RecordBuilder"]
    BUILD --> WAL
    BULK --> WAL
```

## Data flow

The main write path is a row insert into an indexed table; the main read path is an index scan.

1. **Insert entry.** For each index of a relation, `src/backend/executor/executor.zig:insertIntoIndexes` extracts the key columns, builds a `HeapVisibility` callback when the index is unique, and calls `src/backend/access/nbtree/nbtree.zig:btinsert`. A `UniqueViolation` error is turned into PostgreSQL's `Key (...)` detail message there.
2. **Tuple formation and uniqueness.** `btinsert` builds a data tuple with `formTuple`, rejects it with `IndexRowTooBig` if it exceeds `BTMaxItemSize`, and for unique indexes runs `checkUnique`, which scans equal keys and asks the visibility callback whether a matching heap TID is live.
3. **Descent.** `btinsert` reads the metapage via `readMeta`, starts at `fastroot`, and descends with exclusive lock coupling: `needsMoveRight` follows `btpo_next` right links when the key is beyond the page's high key, `internalChooseChild` picks the downlink, and each visited internal block is pushed onto an ancestor stack.
4. **Leaf insert or split.** On the leaf, `pageSearchInsertOffset` finds the position. If `itemFits`, the tuple is placed with `insertItemAt` and logged as `XLOG_BTREE_INSERT_LEAF`. Otherwise the page's items plus the new tuple go to `splitPage`, and `insertDownlink` pushes the separator into the parent from the stack, recursing upward and calling `newRoot` when the root splits.
5. **Scan entry.** `src/backend/executor/executor.zig:nextIndexScan` calls `btbeginscan` with the plan node's `ScanKey`s and direction. `btbeginscan` derives a descent bound from the leading key columns and positions on a leaf via `descendToLeaf`.
6. **Scan iteration.** `Scan.next` walks line pointers on the current leaf, skips non-`LP_NORMAL` items, deforms each tuple, stops when `scanPastEnd` reports the key range is exhausted, filters with `tupleMatchesKeys`, expands posting lists, and moves across siblings with `moveToAdjacentPage`. It returns the heap TID for the executor to fetch.
7. **Build and maintenance.** `src/backend/commands/ddl.zig:createIndex` collects `BuildEntry` values from the heap and calls `btbuild`, which sorts by (key, TID), writes leaf and upper levels bottom-up, and logs each page as an `XLOG_FPI` image. `src/backend/access/heap/vacuum.zig:vacuumRelation` passes dead heap TIDs to `btbulkdelete`, which removes matching leaf tuples and logs `XLOG_BTREE_VACUUM`.

```mermaid
sequenceDiagram
    participant EX as "executor.zig"
    participant BT as "nbtree.zig"
    participant BP as "BufferPool"
    participant WL as "xlog.zig"
    EX->>BT: "btinsert(env, desc, values, tid, vis)"
    BT->>BT: "formTuple, checkUnique"
    BT->>BP: "readMeta, readBuffer fastroot"
    BT->>BP: "lock coupling down to leaf"
    alt "tuple fits"
        BT->>WL: "XLOG_BTREE_INSERT_LEAF"
    else "leaf full"
        BT->>WL: "split record via splitPage"
        BT->>BT: "insertDownlink into parent"
    end
    BT-->>EX: "ok or UniqueViolation"
    EX->>BT: "btbeginscan(env, desc, keys, dir)"
    BT->>BP: "descendToLeaf"
    EX->>BT: "Scan.next"
    BT-->>EX: "heap ItemPointer or null"
```

## Shared data types

The descriptors below are passed between every entry point; tuple- and page-level layouts are covered in [13.1](13-B-Tree-Indexes/13.1-B-Tree-Page-and-Tuple-Format.md).

```zig
pub const IndexDesc = struct {
    loc: RelFileLocator,
    keys: []const KeyColumn,
    unique: bool = false,
    /// NULLS NOT DISTINCT (default false: NULLs are distinct).
    nulls_not_distinct: bool = false,
    fillfactor: u32 = BTREE_DEFAULT_FILLFACTOR,
};
```
`src/backend/access/nbtree/nbtree.zig:IndexDesc` — `loc` names the index relation file in the buffer pool; `keys` gives one `KeyColumn` per index column (length at most `INDEX_MAX_KEYS` = 32); `unique` enables `checkUnique`; `fillfactor` (default 90) bounds how full `btbuild` packs leaf pages.

```zig
pub const KeyColumn = struct {
    type_oid: Oid,
    desc: bool = false,
    /// null = PostgreSQL default (NULLS LAST for ASC, FIRST for DESC;
    /// i.e. NULL sorts larger than any value).
    nulls_first: ?bool = null,

    pub fn nullsFirst(self: KeyColumn) bool {
        return self.nulls_first orelse self.desc;
    }
};
```
`src/backend/access/nbtree/nbtree.zig:KeyColumn` — `type_oid` selects comparison semantics in `compareValues`; `desc` and `nulls_first` define index order.

```zig
pub const Env = struct {
    pool: *BufferPool,
    wal: ?*xlog.WalWriter = null,
    alloc: std.mem.Allocator,
    xid: u32 = 0,
    /// Redo LSN for full-page-write decisions (pd_lsn < redo_lsn needs
    /// a backup image). 0 disables FPW, matching pre-checkpoint state
    /// where the caller has not supplied a redo point.
    redo_lsn: u64 = 0,
};
```
`src/backend/access/nbtree/nbtree.zig:Env` — the caller-supplied runtime context. `wal` is optional (no WAL is written when null); `redo_lsn` drives `needsBackup`, which decides whether a block reference carries a full-page image.

```zig
pub const ItemPointer = struct {
    block: BlockNumber = 0,
    offset: u16 = 0,
```
`src/backend/access/nbtree/nbtree.zig:ItemPointer` — the heap TID stored in every leaf tuple and used as the final tiebreaker in key order; `ItemPointer.min` / `ItemPointer.max` serve as lower/upper search bounds.

```zig
pub const HeapVisibility = struct {
    ctx: *anyopaque,
    /// Return true if the heap tuple at `tid` is live for uniqueness
    /// purposes (committed and not deleted, or inserted by our own
    /// transaction). Dead/aborted tuples do not block a unique insert.
    is_live_fn: *const fn (ctx: *anyopaque, tid: ItemPointer) bool,
};
```
`src/backend/access/nbtree/nbtree.zig:HeapVisibility` — keeps nbtree independent of the heap AM; when absent, every existing entry is treated as live.

```zig
pub const ScanKey = struct {
    /// 1-based index column number.
    attno: u16,
    strategy: Strategy = .equal,
    arg: Datum = Datum.null_datum,
    /// SK_SEARCHNULL: column IS NULL.
    search_null: bool = false,
    /// SK_SEARCHNOTNULL: column IS NOT NULL.
    search_not_null: bool = false,
};
```
`src/backend/access/nbtree/nbtree.zig:ScanKey` — one qualifier per index column; `strategy` is the B-tree strategy number (`less` = 1 through `greater` = 5).

## Key design decisions

- **Single-file port with PostgreSQL-compatible bytes.** Page and WAL layouts follow PostgreSQL headers, and `comptime` asserts pin sizes and offsets such as `@sizeOf(BTPageOpaqueData) == 16` and `BTMaxItemSize == 2704`.
- **Heap TID as a key attribute.** With BTREE_VERSION 4 semantics every key is unique once the TID is appended, so duplicates are ordered and pivots can carry a TID tiebreaker (`BT_PIVOT_HEAP_TID_ATTR`).
- **Exclusive lock coupling on insert.** Descent in `btinsert` holds exclusive locks hand over hand and records an ancestor stack; right-link moves (`needsMoveRight`) still handle concurrent splits. `BTP_INCOMPLETE_SPLIT` marks a left page until its downlink lands in the parent.
- **Posting lists are read-only.** Scans, unique checks and `btbulkdelete` handle posting tuples, but nothing writes new ones; splits move them as opaque items.
- **No page deletion.** `btbulkdelete` removes tuples from leaf pages but never unlinks empty pages.
- **Build logs full pages.** `btbuild` and `createEmptyIndex` write each new page as an `XLOG_FPI` image rather than a dedicated build record.

See also: [12 Heap Access Method](12-Heap-Access-Method.md), [11 Storage Layer](11-Storage-Layer.md), [15 Write-Ahead Log and Recovery](15-Write-Ahead-Log-and-Recovery.md), [10 Executor](10-Executor.md), [17 DDL Commands](17-DDL-Commands.md).

Sources:
- src/backend/access/nbtree/nbtree.zig
- src/backend/executor/executor.zig
- src/backend/commands/ddl.zig
- src/backend/access/heap/vacuum.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
