# Write-Ahead Log and Recovery

<details>
<summary>Relevant source files</summary>

- [`src/backend/access/transam/xlog.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xlog.zig)
- [`src/backend/access/transam/control.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/control.zig)
- [`src/backend/access/transam/redo.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/redo.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/backend/postmaster/checkpointer.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/checkpointer.zig)

</details>

simplepg's write-ahead log (WAL) is a port of the on-disk format and the core logic of PostgreSQL's `xlog.c`, `xloginsert.c` and `xlogreader.c`. The header comment says the constants were checked against PostgreSQL 19.0. Three files make up the subsystem. `src/backend/access/transam/xlog.zig` holds the record framing, `RecordBuilder` (assembly), `WalWriter` (insert, flush with group commit, segment switching and truncation) and `Reader` (sequential scanning for recovery). `src/backend/access/transam/control.zig` reads and writes the `global/pg_control` file. `src/backend/access/transam/redo.zig` runs crash recovery (`recover`), which replays WAL from the last checkpoint's redo point.

Data enters the subsystem from access methods and transaction code. The heap, B-tree, catalog and transaction-commit paths build a `RecordBuilder`, call `WalWriter.insert` / `insertReturningStart`, and then call `WalWriter.flush(lsn)` when they need durability. Three paths force WAL out: the buffer manager's WAL-flush hook (the WAL-before-data rule), the checkpointer's checkpoint records, and the background walwriter loop. Control returns to this subsystem at startup. `xact.zig: Shared.init` calls `redo.recover` and then opens the `WalWriter` at the LSN that recovery returns.

## Components

- [15.1 WAL Record Format and Assembly](15-Write-Ahead-Log-and-Recovery/15.1-WAL-Record-Format-and-Assembly.md): `XLogRecord`, page headers, block and data headers, CRC-32C, and `RecordBuilder.assemble`, which serializes block references, full-page images and main data.
- [15.2 WAL Writer and Group Commit](15-Write-Ahead-Log-and-Recovery/15.2-WAL-Writer-and-Group-Commit.md): `WalWriter`, with a single insert lock, page splitting across pages and segments, `flush` with group commit, `switchSegment` and `truncateSegmentsBefore`.
- [15.3 WAL Reader](15-Write-Ahead-Log-and-Recovery/15.3-WAL-Reader.md): `Reader.next`, which validates page headers, the `xl_prev` chain and CRC, and tells a torn tail (`end_of_wal`) apart from corruption.
- [15.4 Control File](15-Write-Ahead-Log-and-Recovery/15.4-Control-File.md): `ControlFileData` / `CheckPoint` layout, `readControlFile` and `writeControlFile` with CRC, version and compatibility checks.
- [15.5 Crash Recovery Sequence](15-Write-Ahead-Log-and-Recovery/15.5-Crash-Recovery-Sequence.md): `recover`, which covers the state transitions, the replay loop, the CLOG fix-up, the end-of-recovery checkpoint and how nextXid and nextOid are computed.
- [15.6 Heap and B-Tree Redo](15-Write-Ahead-Log-and-Recovery/15.6-Heap-and-B-Tree-Redo.md): `dispatch` by resource manager, `readBufferForRedo`, and the heap, heap2 and btree redo routines.

## Subsystem diagram

```mermaid
flowchart TD
    AM["heapam.zig / nbtree.zig / catalog_access.zig"] -->|"RecordBuilder"| RB["xlog.zig: RecordBuilder.assemble"]
    XACT["xact.zig: commit"] -->|"RecordBuilder"| RB
    RB --> WI["xlog.zig: WalWriter.insertReturningStart"]
    WI -->|"pwrite pages"| SEG[("pg_wal segment files")]
    XACT -->|"flush end_lsn"| WF["xlog.zig: WalWriter.flush"]
    BUF["bufmgr WAL flush hook"] -->|"flush page LSN"| WF
    CKPT["checkpointer.zig"] -->|"checkpoint record"| WI
    CKPT -->|"flush"| WF
    CKPT -->|"writeControlFile"| CTL["control.zig"]
    CKPT -->|"truncateSegmentsBefore"| SEG
    WF -->|"fdatasync"| SEG
    CTL --> PGC[("global/pg_control")]
    INIT["xact.zig: Shared.init"] -->|"run_recovery"| REC["redo.zig: recover"]
    REC -->|"readControlFile"| CTL
    REC --> RD["xlog.zig: Reader.next"]
    RD -->|"read"| SEG
    REC -->|"dispatch by rmid"| DSP["redo.zig: dispatch"]
    DSP -->|"PageCache + smgr"| DATA[("relation files")]
    REC -->|"writer_start_lsn"| INIT
```

## Data flow

**Normal operation (logging a change):**

1. A caller creates `xlog.RecordBuilder.init(alloc, rmid, info)`, then calls `registerBuffer(BlockRef)` for each page it modified and `registerData` for the main payload (`src/backend/access/transam/xlog.zig:RecordBuilder`).
2. `WalWriter.insertReturningStart` calls `RecordBuilder.assemble`. A block gets a full-page image when `force_image` is set or when `needs_backup` is true, unless `no_image` is set (`blockNeedsImage`). Images are stored without their `pd_lower`..`pd_upper` hole (`pageHole`).
3. Under `insert_lock`, the writer aligns `insert_pos` to MAXALIGN, pads to the next page if the 24-byte header would not fit, stamps `xl_prev` and `xl_crc`, and copies the bytes into `page_buf`. A record can span pages, and each continuation page carries `XLP_FIRST_IS_CONTRECORD` and `xlp_rem_len` (`xlog.zig:WalWriter.appendBytes`, `advancePage`, `beginPage`). The function returns `{start, end}`.
4. `WalWriter.flush(lsn)` returns at once if `flushed_pos >= lsn`. Otherwise one thread becomes the flusher. It writes the current partial page, runs `fdatasync` on every segment touched since the last flush, publishes `flushed_pos` and wakes the waiters through `flush_cv` (`xlog.zig:WalWriter.flush`, `flushLocked`).
5. A checkpoint inserts an `XLOG_CHECKPOINT_ONLINE` or `XLOG_CHECKPOINT_SHUTDOWN` record whose main data is a `control.CheckPoint`. It flushes that record, updates `check_point` and `check_point_copy` in pg_control through `control.writeControlFile`, and unlinks segments before the redo segment (`src/backend/postmaster/checkpointer.zig`).

**Startup (crash recovery):**

```mermaid
sequenceDiagram
    participant SH as "xact.zig Shared.init"
    participant RC as "redo.zig recover"
    participant CF as "control.zig"
    participant RD as "xlog.zig Reader"
    participant DS as "redo.zig dispatch"
    participant WW as "xlog.zig WalWriter"
    SH->>RC: recover(data_dir, seg_size)
    RC->>CF: readControlFile
    CF-->>RC: ControlFileData
    RC->>CF: writeControlFile state in_crash_recovery, if not clean
    RC->>RD: init at check_point_copy.redo
    RD-->>RC: next() returns Record
    RC->>DS: dispatch(record)
    RD-->>RC: next() returns null at end_of_wal
    RC->>RC: cache.flushAll, clog.checkpointFlush
    RC->>WW: init at end_of_wal, insert end-of-recovery checkpoint
    RC->>CF: writeControlFile state in_production
    RC-->>SH: Result with writer_start_lsn, next_xid, next_oid
    SH->>WW: init at writer_start_lsn
```

1. `redo.recover` reads pg_control. If the state is not `shutdowned`, it writes `in_crash_recovery` first (`src/backend/access/transam/redo.zig:recover`).
2. It opens `xlog.Reader` on `pg_wal` at `check_point_copy.redo` and loops over `next()`. It passes each record to `dispatch`, which records the highest XID and OID seen, applies full-page images first (`applyImages`), and then switches on `rmid` (`redo.zig:dispatch`).
3. If the first record is corrupt, recovery fails with `RedoError.CorruptWal`. A corrupt record after at least one good record is treated as the torn crash tail.
4. Recovered pages are flushed from the `PageCache`, then the CLOG is flushed, extended and truncated. If recovery was needed, an end-of-recovery `XLOG_CHECKPOINT_ONLINE` record is written at the end of WAL, and pg_control is set to `in_production` (`redo.zig:recover`).
5. The returned `Result` tells `Shared.init` where the new `WalWriter` must start (`writer_start_lsn`, `writer_prev_record_lsn`) and how to seed XID and OID allocation (`src/backend/access/transam/xact.zig:Shared.init`).

## Shared data types

The fixed record header is written by `WalWriter` and validated by `Reader`:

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

`xl_tot_len` covers the whole record, header included. `xl_prev` is the start LSN of the previous record, and the reader checks this chain. `xl_info` holds rmgr-specific bits in its high nibble (`XLR_RMGR_INFO_MASK`). `xl_rmid` is an `RmgrId`, whose numbering follows `rmgrlist.h` and must never change. `xl_crc` is CRC-32C over the record body and then the header up to the CRC field (`recordCrc`). A comptime assertion fixes the size at 24 bytes.

The producer side describes each modified page with a `BlockRef`:

```zig
// src/backend/access/transam/xlog.zig:BlockRef (line 395)
pub const BlockRef = struct {
    id: u8,
    locator: RelFileLocator,
    fork: ForkNumber,
    block: BlockNumber,
    flags: RegisterBufferFlags = .{},
    /// Current page image (BLCKSZ bytes) when the caller wants the WAL
    /// layer to decide on a full-page image; required if force_image or
    /// if needs_backup is true. Borrowed; must outlive insert().
    page: ?[]const u8 = null,
    /// Result of XLogCheckBufferNeedsBackup, computed by the buffer
    /// manager (pd_lsn < redo LSN and full_page_writes on).
    needs_backup: bool = false,
    /// rmgr-specific payload for this block (copied at insert).
    data: []const u8 = &.{},
};
```

The consumer side receives the same information, decoded, as a `Record` with `ParsedBlock`s:

```zig
// src/backend/access/transam/xlog.zig:ParsedBlock (line 920)
pub const ParsedBlock = struct {
    id: u8,
    fork: ForkNumber,
    locator: RelFileLocator,
    block: BlockNumber,
    has_image: bool,
    will_init: bool,
    /// Full-page image with hole restored to BLCKSZ, when has_image and
    /// BKPIMAGE_APPLY. Owned by the Record.
    image: ?[]u8 = null,
    /// rmgr payload for this block (slice of Record.raw).
    data: []const u8 = &.{},
};

// src/backend/access/transam/xlog.zig:Record (line 934)
pub const Record = struct {
    lsn: XLogRecPtr,
    end_lsn: XLogRecPtr,
    xid: TransactionId,
    info: u8,
    rmid: RmgrId,
    prev: XLogRecPtr,
    /// Whole record bytes (xl_tot_len). Owned.
    raw: []u8,
    blocks: []ParsedBlock,
    main_data: []const u8,
};
```

`end_lsn` matters for redo: `readBufferForRedo` skips a block when the page's `pd_lsn >= rec.end_lsn` and the block is not `will_init`, and redone pages are stamped with `end_lsn` (`redo.zig:readBufferForRedo`). `block.data` and `main_data` are slices into `raw`, so they live only as long as the `Record` does. (The code block above leaves out `Record.deinit`.)

A checkpoint record's main data and pg_control's `check_point_copy` use the same struct:

```zig
// src/backend/access/transam/control.zig:CheckPoint (line 61)
pub const CheckPoint = extern struct {
    redo: xlog.XLogRecPtr,
    this_timeline_id: xlog.TimeLineID,
    prev_timeline_id: xlog.TimeLineID,
    full_page_writes: bool,
    _pad0: [3]u8 = .{ 0, 0, 0 },
    wal_level: i32,
    logical_decoding_enabled: bool,
    _pad1: [7]u8 = @splat(0),
    next_xid: FullTransactionId,
    next_oid: xlog.Oid,
    next_multi: u32,
    next_multi_offset: u32,
    oldest_xid: xlog.TransactionId,
    oldest_xid_db: xlog.Oid,
    oldest_multi: u32,
    oldest_multi_db: xlog.Oid,
    time: i64, // pg_time_t
    oldest_commit_ts_xid: xlog.TransactionId,
    newest_commit_ts_xid: xlog.TransactionId,
    oldest_active_xid: xlog.TransactionId,
    _pad2: u32 = 0,
};
```

`redo` is where replay starts. `next_xid` and `next_oid` seed allocation after a restart. `oldest_xid` drives CLOG truncation in `recover`. The full `ControlFileData` (where `state: DBState` and `check_point` sit next to `check_point_copy`) and the `Result` of `recover` are quoted on [15.4 Control File](15-Write-Ahead-Log-and-Recovery/15.4-Control-File.md) and [15.5 Crash Recovery Sequence](15-Write-Ahead-Log-and-Recovery/15.5-Crash-Recovery-Sequence.md).

## Key design decisions

- **Format-compatible with PostgreSQL 19.0.** Page magic `0xD122`, the header layouts, `RmgrId` numbering, the `ControlFileData` layout (pinned with comptime offset asserts) and CRC-32C rules all follow PostgreSQL. The simplifications listed below change only the code, not the bytes on disk.
- **One insert lock and no WAL buffer ring.** Records are assembled outside the lock, then written through to the segment file under `insert_lock`. `flush` therefore only needs `fdatasync`. Group commit still happens: a waiter whose LSN is already covered returns at once, and one flusher syncs for all concurrent waiters (`xlog.zig` header comment, `WalWriter.flush`).
- **No WAL compression.** Full-page images only drop the page hole, which matches PostgreSQL with `wal_compression=off`.
- **Segments are unlinked, not recycled.** `truncateSegmentsBefore` removes files that come before the redo segment, on the current timeline only.
- **A torn tail is the normal end of WAL.** A zero page header, `xl_tot_len == 0` or a missing segment gives `ReadStatus.end_of_wal`. A bad magic, a broken `xl_prev` chain or a bad CRC gives `corrupt`, which is fatal only when no record could be read.
- **Recovery runs single-threaded, before the buffer manager starts.** Redo reads and writes pages through its own `PageCache` over `smgr`, with no buffer pins. A missing relation file reads as a zero page.
- **Recovery stops at the end of WAL only.** There is no archive recovery, PITR or standby mode. A record from an unsupported resource manager, such as hash or gin, fails with `UnsupportedRedoRecord` (`redo.zig` header comment, `dispatch`).
- **pg_control writes are atomic-sized.** The struct must fit in 512 bytes (`PG_CONTROL_MAX_SAFE_SIZE`). The full 8 KiB file is written, then the file and its `global/` directory are fsynced (`control.zig:writeControlFile`).

Sources:
- src/backend/access/transam/xlog.zig
- src/backend/access/transam/control.zig
- src/backend/access/transam/redo.zig
- src/backend/access/transam/xact.zig
- src/backend/postmaster/checkpointer.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
