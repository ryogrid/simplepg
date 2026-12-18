# Storage Layer

<details>
<summary>Relevant source files</summary>

- [`src/backend/storage/buffer/bufmgr.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/storage/buffer/bufmgr.zig)
- [`src/backend/storage/lmgr/lwlock.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/storage/lmgr/lwlock.zig)
- [`src/backend/storage/page/bufpage.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/storage/page/bufpage.zig)
- [`src/backend/storage/smgr/smgr.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/storage/smgr/smgr.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)

</details>

The storage layer is everything below the access methods: it turns a `(relation, fork, block)` address into an 8 KiB page image in memory, keeps those images cached in a shared buffer pool, and writes them back to PostgreSQL-layout relation files under the data directory. It is a port of PostgreSQL's `bufpage.c`, `md.c`/`smgr.c`, `bufmgr.c`/`buf_table.c` and `lwlock.c`/`condition_variable.c`/`latch.c`, adapted to simplepg's single-process, many-threads model: "shared buffers" are ordinary process heap allocated once at startup, and the per-process virtual-FD layer of PostgreSQL becomes one global, reference-counted FD cache (`src/backend/storage/smgr/smgr.zig` module comment).

Control enters from above through `BufferPool` calls made by the heap and B-tree access methods, the catalog and transaction code (`readBuffer`, `extendBuffer`, `lockBuffer`, `markBufferDirty`, `dropBuffers`), and from the background writer and checkpoint paths in `src/main.zig` (`flushOneBuffer`, `flushAllBuffers`). It leaves at the bottom as `pread`/`pwrite`/`fsync` system calls issued by `StorageManager`, and sideways through the WAL flush hook that the transaction subsystem installs so no data page reaches disk ahead of its WAL record (`src/backend/access/transam/xact.zig:Shared.init` calls `setWalFlushHook`).

## Components

- [11.1 Page Layout and Checksums](11-Storage-Layer/11.1-Page-Layout-and-Checksums.md) — `bufpage.zig`: the PostgreSQL-compatible 8 KiB page format (header, line pointers, tuple area, special space), `pageAddItem`, and the FNV-1a based `pgChecksumPage`.
- [11.2 Storage Manager](11-Storage-Layer/11.2-Storage-Manager.md) — `smgr.zig`: `StorageManager`, which maps a `RelFileLocator` + `ForkNumber` + block to a 1 GiB segment file and offset, with an LRU FD cache and a pending-delete list.
- [11.3 Buffer Manager](11-Storage-Layer/11.3-Buffer-Manager.md) — `bufmgr.zig`: `BufferPool`, the shared buffer cache with a 64-bit atomic state word per buffer, 128 partitioned mapping tables, clock-sweep replacement, strategy rings and the WAL-before-data hook.
- [11.4 Locks, Condition Variables and Latches](11-Storage-Layer/11.4-Locks-Condition-Variables-and-Latches.md) — `lwlock.zig`: `SpinLock`, futex `Mutex`, FIFO-fair `LWLock`, `ConditionVariable` and the eventfd-based `Latch` used across the whole server.

## Subsystem diagram

```mermaid
flowchart TD
    AM["access methods: heapam.zig, nbtree.zig"] -->|"readBuffer, lockBuffer"| BP["bufmgr.zig: BufferPool"]
    XACT["xact.zig: commit and abort"] -->|"dropBuffers"| BP
    XACT -->|"unlinkAll"| SM["smgr.zig: StorageManager"]
    MAIN["main.zig: bgwriter and checkpoint"] -->|"flushOneBuffer, flushAllBuffers"| BP
    BP -->|"pd_lsn via WalFlushHook"| WAL["xlog.zig: WalWriter.flush"]
    BP -->|"readBlock, writeBlock, extend, nblocks"| SM
    BP -->|"header, pgChecksumPage, pageVerifyChecksum"| PG["bufpage.zig: page format"]
    AM -->|"pageAddItem, pageGetItem"| PG
    BP -->|"partition LWLock, ConditionVariable"| LW["lwlock.zig: sync primitives"]
    SM -->|"Mutex around FD cache"| LW
    SM -->|"pread, pwrite, fsync"| FS["data_dir: base and global files"]
```

`bufpage.zig` and `lwlock.zig` are leaves with no dependency on the rest of the layer (`lwlock.zig` depends only on `std`); `smgr.zig` imports both; `bufmgr.zig` imports all three.

## Data flow

The main path is a page read followed by a modification and an eventual write-back.

1. **Lookup.** `src/backend/storage/buffer/bufmgr.zig:BufferPool.readBufferStrategy` builds a `BufferTag` from `(loc, fork, block)`, hashes it to one of `NUM_BUFFER_PARTITIONS` partitions, and probes that partition's hash table under a shared `LWLock`. A hit pins the descriptor (`pinDesc`), waits for any in-progress I/O (`waitIo`) and returns the 1-based `Buffer`.
2. **Victim selection.** On a miss the pool takes the next slot of the caller's `StrategyRing`, if any, or runs the clock sweep in `BufferPool.getVictim`, which decrements usage counts until it finds an unpinned, zero-usage buffer and claims it with a CAS that sets `BM_LOCKED` and a pin.
3. **Write-back of the victim.** If the victim is dirty, `BufferPool.flushBuffer` first calls the registered `WalFlushHook` with the page's `pd_lsn`, then, when `data_checksums` is on, stamps a checksum computed by `bufpage.pgChecksumPage` into a copy of the page, and hands it to `StorageManager.writeBlock`.
4. **Remap and read.** The old tag is removed from its partition, the new tag is inserted under the target partition's exclusive lock (rechecking for a racing insert), `BM_TAG_VALID | BM_IO_IN_PROGRESS` is set, and the block is read outside all locks by `src/backend/storage/smgr/smgr.zig:StorageManager.readBlock`, which locates the segment file via `relPath` and the cached FD via `acquireFd`. With checksums on, `bufpage.pageVerifyChecksum` must pass or the read fails with `error.ChecksumFailure`.
5. **Use.** The caller takes the content lock with `BufferPool.lockBuffer` (share, share-exclusive or exclusive, encoded in the state word; waiters sleep on the descriptor's `ConditionVariable`), edits the page through `bufpage` helpers, and calls `markBufferDirty`.
6. **Relation growth.** `BufferPool.extendBuffer` serialises on `extend_lock`, asks `StorageManager.nblocks` for the current size, writes a zero block with `StorageManager.extend`, then reads it back pinned and exclusively locked.
7. **Background and checkpoint writes.** `bgwriterWrite` in `src/main.zig` calls `flushOneBuffer` over the pool up to a page budget, and the checkpoint hook `flushBuffers` there calls `flushAllBuffers`; both go through `flushBuffer`, so the WAL rule from step 3 always applies.

```mermaid
sequenceDiagram
    participant AM as "access method"
    participant BP as "BufferPool"
    participant WAL as "WalFlushHook"
    participant SM as "StorageManager"
    AM->>BP: readBuffer loc, fork, block
    BP->>BP: partition lookup under shared LWLock
    alt "mapping miss"
        BP->>BP: getVictim clock sweep
        opt "victim is dirty"
            BP->>WAL: flush_fn with pd_lsn
            BP->>SM: writeBlock old tag
        end
        BP->>SM: readBlock new tag
        SM-->>BP: 8 KiB page image
        BP->>BP: pageVerifyChecksum if enabled
    end
    BP-->>AM: pinned Buffer
    AM->>BP: lockBuffer exclusive
    AM->>BP: markBufferDirty
    AM->>BP: unlockBuffer and unpinBuffer
```

## Shared data types

These are the types that cross component boundaries; the child pages cover their internals.

```zig
pub const RelFileLocator = struct {
    spc_oid: Oid = DEFAULTTABLESPACE_OID,
    db_oid: Oid,
    rel_oid: Oid,

    pub fn eql(a: RelFileLocator, b: RelFileLocator) bool {
        return a.spc_oid == b.spc_oid and a.db_oid == b.db_oid and a.rel_oid == b.rel_oid;
    }
};
```
`src/backend/storage/smgr/smgr.zig:RelFileLocator` (line 48). Identifies a relation's files. `spc_oid` is only ever 1663 (`DEFAULTTABLESPACE_OID`, files under `base/<db_oid>/`) or 1664 (`GLOBALTABLESPACE_OID`, files under `global/`); tablespaces are otherwise out of scope, but the field is kept so `BufferTag` and WAL block references match PostgreSQL's layout.

```zig
pub const ForkNumber = enum(i8) {
    invalid = -1,
    main = 0,
    fsm = 1,
    vm = 2,
    init = 3,
```
`src/backend/storage/smgr/smgr.zig:ForkNumber` (line 58, methods omitted). Selects the file of a relation; `suffix()` yields `""`, `_fsm`, `_vm` or `_init`, matching PostgreSQL's `relpath.h` numbering.

```zig
pub const BufferTag = struct {
    loc: RelFileLocator,
    fork: ForkNumber,
    block: BlockNumber,
```
`src/backend/storage/buffer/bufmgr.zig:BufferTag` (line 98, methods omitted). The key of the buffer mapping table; its Wyhash value both selects the partition (`partitionFor`) and indexes the per-partition hash map. `BlockNumber` is `u32`, with `InvalidBlockNumber` = `maxInt(u32)`.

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
`src/backend/storage/buffer/bufmgr.zig:BufferDesc` (line 127, accessor methods omitted). `state` packs pin count (bits 0..17), usage count (18..21), the `BM_*` flags (22..33) and the content lock (34..53) into one atomic word, so pinning, dirtying and locking are all CAS operations on it. The page bytes are not in the descriptor: `BufferPool.page(buf)` slices them out of the pool's `blocks` array at `(buf - 1) * BLCKSZ`. The public handle `Buffer` is `u32`, 1-based, with `InvalidBuffer = 0`.

```zig
pub const WalFlushHook = struct {
    ctx: *anyopaque,
    flush_fn: *const fn (ctx: *anyopaque, lsn: u64) anyerror!void,
};
```
`src/backend/storage/buffer/bufmgr.zig:WalFlushHook` (line 157). The only upward dependency of the layer, inverted into a callback so `bufmgr.zig` need not import the WAL module.

```zig
pub const PageHeaderData = extern struct {
    pd_lsn: u64, // PageXLogRecPtr
    pd_checksum: u16,
    pd_flags: u16,
    pd_lower: LocationIndex,
    pd_upper: LocationIndex,
    pd_special: LocationIndex,
    pd_pagesize_version: u16,
    pd_prune_xid: u32, // TransactionId
    // pd_linp[] follows
};
```
`src/backend/storage/page/bufpage.zig:PageHeaderData` (line 32). The 24-byte header at the start of every page; `comptime` asserts pin every field offset to PostgreSQL's. `pd_lsn` is what `flushBuffer` passes to the WAL hook, `pd_checksum` is written only on flush when checksums are on, and free space is the gap between `pd_lower` (end of line pointers) and `pd_upper` (start of tuple data). A `Page` is simply `[]u8` of length `BLCKSZ` (8192).

## Key design decisions

- **Threads, not processes.** Buffers, the FD cache and all locks live in one address space; there is no shared-memory segment and no crashed-peer lock cleanup — a panicking thread takes the process down (`lwlock.zig` module comment).
- **Content lock in the state word.** Following PostgreSQL 19, there is no separate content `LWLock` per buffer; share, share-exclusive and exclusive holds are counted in bits 34..53 of `BufferDesc.state`, and waiters park on `wait_cv`.
- **Synchronous I/O only.** No AIO; reads happen in the calling thread with `BM_IO_IN_PROGRESS` set so concurrent readers of the same block wait in `waitIo` instead of issuing duplicate reads.
- **WAL-before-data via callback.** `flushBuffer` invokes `WalFlushHook` for any page with a non-zero `pd_lsn` before writing it; `xact.zig` installs a hook that calls `WalWriter.flush`.
- **Checksums computed on a copy.** The in-pool page is never modified by checksumming; `flushBuffer` checksums a stack copy, and all-zero new pages always verify (`pageVerifyChecksum`).
- **FIFO-fair LWLocks.** Once waiters queue, new arrivals cannot barge, which is stricter than PostgreSQL and prevents writer starvation (`lwlock.zig:LWLock.tryAcquire`).
- **File drop ordering.** Transaction commit and abort in `xact.zig` call `BufferPool.dropBuffers` before `StorageManager.unlinkAll`, so no buffer can later write into an unlinked relation; `dropBuffers` refuses with `error.BufferPinned` rather than waiting.

Sources:

- src/backend/storage/buffer/bufmgr.zig
- src/backend/storage/lmgr/lwlock.zig
- src/backend/storage/page/bufpage.zig
- src/backend/storage/smgr/smgr.zig
- src/backend/access/transam/xact.zig
- src/main.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
