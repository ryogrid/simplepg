//! Shared buffer manager for simplepg.
//!
//! Port of the core of PostgreSQL's `src/backend/storage/buffer/bufmgr.c`
//! and `buf_table.c`, per design/02-storage-and-wal.md section 3.
//! Multithreaded single process: "shared buffers" are process heap
//! allocated at startup, sized from the shared_buffers GUC (stored in
//! kB; nbuffers = kB / 8).
//!
//! BufferDesc.state is PostgreSQL 19's 64-bit atomic state word
//! (verified against REL_19_0 src/include/storage/buf_internals.h):
//!
//!   bits  0..17  pin (ref) count          BUF_REFCOUNT_BITS = 18
//!   bits 18..21  usage count              BUF_USAGECOUNT_BITS = 4
//!   bits 22..33  flags                    BUF_FLAG_BITS = 12
//!   bits 34..51  content-lock share count (MAX_BACKENDS_BITS = 18)
//!   bit  52      share-exclusive lock     BM_LOCK_VAL_SHARE_EXCLUSIVE
//!   bit  53      exclusive lock           BM_LOCK_VAL_EXCLUSIVE
//!
//! Flag bits (BUF_DEFINE_FLAG(n) at shift 22+n): BM_LOCKED 0 (buffer
//! header spinlock), BM_DIRTY 1, BM_VALID 2, BM_TAG_VALID 3,
//! BM_IO_IN_PROGRESS 4, BM_IO_ERROR 5, (6 unused; was BM_JUST_DIRTIED),
//! BM_PIN_COUNT_WAITER 7, BM_CHECKPOINT_NEEDED 8, BM_PERMANENT 9,
//! BM_LOCK_HAS_WAITERS 10, BM_LOCK_WAKE_IN_PROGRESS 11.
//! BM_MAX_USAGE_COUNT = 5. There is no separate content LWLock in PG19;
//! the content lock lives in the state word, waiters queue per buffer
//! (here: a ConditionVariable per descriptor).
//!
//! Deviations, deliberate: synchronous I/O only (no AIO, io_wref
//! deleted); NUM_BUFFER_PARTITIONS = 128 partitioned mapping locks with
//! one hash table per partition; strategy rings kept in simple form;
//! WAL-before-data enforced through a flush hook callback (the WAL
//! module registers it; until then flushing a dirty page with pd_lsn
//! set and no hook is allowed only if no hook is registered, matching
//! pre-WAL bring-up — the hook must be installed before WAL exists).

const std = @import("std");
const bufpage = @import("../page/bufpage.zig");
const lwlock = @import("../lmgr/lwlock.zig");
const smgr_mod = @import("../smgr/smgr.zig");

pub const BLCKSZ = bufpage.BLCKSZ;
pub const RelFileLocator = smgr_mod.RelFileLocator;
pub const ForkNumber = smgr_mod.ForkNumber;
pub const BlockNumber = smgr_mod.BlockNumber;
pub const StorageManager = smgr_mod.StorageManager;

/// Buffer handle: 1-based like PostgreSQL's Buffer; 0 = InvalidBuffer.
pub const Buffer = u32;
pub const InvalidBuffer: Buffer = 0;

pub const NUM_BUFFER_PARTITIONS = 128;
pub const BM_MAX_USAGE_COUNT: u32 = 5;

// State-word layout (buf_internals.h, REL_19_0).
const BUF_REFCOUNT_BITS = 18;
const BUF_USAGECOUNT_BITS = 4;
const BUF_FLAG_BITS = 12;
const BUF_FLAG_SHIFT = BUF_REFCOUNT_BITS + BUF_USAGECOUNT_BITS; // 22
const BM_LOCK_SHIFT = BUF_FLAG_SHIFT + BUF_FLAG_BITS; // 34
const MAX_BACKENDS_BITS = 18;

const BUF_REFCOUNT_MASK: u64 = (1 << BUF_REFCOUNT_BITS) - 1;
const BUF_USAGECOUNT_SHIFT = BUF_REFCOUNT_BITS;
const BUF_USAGECOUNT_MASK: u64 = ((1 << BUF_USAGECOUNT_BITS) - 1) << BUF_USAGECOUNT_SHIFT;
const BUF_USAGECOUNT_ONE: u64 = 1 << BUF_REFCOUNT_BITS;

fn flagBit(n: u6) u64 {
    return @as(u64, 1) << (BUF_FLAG_SHIFT + n);
}
pub const BM_LOCKED: u64 = flagBit(0);
pub const BM_DIRTY: u64 = flagBit(1);
pub const BM_VALID: u64 = flagBit(2);
pub const BM_TAG_VALID: u64 = flagBit(3);
pub const BM_IO_IN_PROGRESS: u64 = flagBit(4);
pub const BM_IO_ERROR: u64 = flagBit(5);
pub const BM_PIN_COUNT_WAITER: u64 = flagBit(7);
pub const BM_CHECKPOINT_NEEDED: u64 = flagBit(8);
pub const BM_PERMANENT: u64 = flagBit(9);
pub const BM_LOCK_HAS_WAITERS: u64 = flagBit(10);
pub const BM_LOCK_WAKE_IN_PROGRESS: u64 = flagBit(11);

const BM_LOCK_VAL_SHARED: u64 = @as(u64, 1) << BM_LOCK_SHIFT;
const BM_LOCK_VAL_SHARE_EXCLUSIVE: u64 = @as(u64, 1) << (BM_LOCK_SHIFT + MAX_BACKENDS_BITS);
const BM_LOCK_VAL_EXCLUSIVE: u64 = @as(u64, 1) << (BM_LOCK_SHIFT + MAX_BACKENDS_BITS + 1);
const BM_LOCK_SHARED_MASK: u64 = ((@as(u64, 1) << MAX_BACKENDS_BITS) - 1) << BM_LOCK_SHIFT;
const BM_LOCK_MASK: u64 = BM_LOCK_SHARED_MASK | BM_LOCK_VAL_SHARE_EXCLUSIVE | BM_LOCK_VAL_EXCLUSIVE;

fn stateRefCount(state: u64) u32 {
    return @intCast(state & BUF_REFCOUNT_MASK);
}
fn stateUsageCount(state: u64) u32 {
    return @intCast((state & BUF_USAGECOUNT_MASK) >> BUF_USAGECOUNT_SHIFT);
}
fn stateShareLockCount(state: u64) u32 {
    return @intCast((state & BM_LOCK_SHARED_MASK) >> BM_LOCK_SHIFT);
}

pub const BufferTag = struct {
    loc: RelFileLocator,
    fork: ForkNumber,
    block: BlockNumber,

    pub fn eql(a: BufferTag, b: BufferTag) bool {
        return a.loc.eql(b.loc) and a.fork == b.fork and a.block == b.block;
    }

    fn hash(self: BufferTag) u64 {
        var h = std.hash.Wyhash.init(0);
        h.update(std.mem.asBytes(&self.loc.spc_oid));
        h.update(std.mem.asBytes(&self.loc.db_oid));
        h.update(std.mem.asBytes(&self.loc.rel_oid));
        h.update(std.mem.asBytes(&@backingInt(self.fork)));
        h.update(std.mem.asBytes(&self.block));
        return h.final();
    }
};

const BufferTagContext = struct {
    pub fn hash(_: BufferTagContext, key: BufferTag) u64 {
        return key.hash();
    }
    pub fn eql(_: BufferTagContext, a: BufferTag, b: BufferTag) bool {
        return BufferTag.eql(a, b);
    }
};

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

    pub fn refCount(self: *BufferDesc) u32 {
        return stateRefCount(self.state.load(.acquire));
    }
    pub fn usageCount(self: *BufferDesc) u32 {
        return stateUsageCount(self.state.load(.acquire));
    }
    pub fn isDirty(self: *BufferDesc) bool {
        return self.state.load(.acquire) & BM_DIRTY != 0;
    }
    pub fn isValid(self: *BufferDesc) bool {
        return self.state.load(.acquire) & BM_VALID != 0;
    }
};

pub const LockMode = enum { share, share_exclusive, exclusive };

/// WAL-before-data hook: called with a dirty page's pd_lsn before the
/// page is written out; must flush WAL through that LSN.
pub const WalFlushHook = struct {
    ctx: *anyopaque,
    flush_fn: *const fn (ctx: *anyopaque, lsn: u64) anyerror!void,
};

/// BufferAccessStrategy ring (BAS_BULKREAD/BULKWRITE/VACUUM analogue):
/// a small ring of buffers reused cyclically so bulk operations do not
/// evict the working set. Not thread-safe; one per operation, as in PG.
pub const StrategyRing = struct {
    buffers: []Buffer,
    current: usize = 0,

    pub fn init(allocator: std.mem.Allocator, ring_size: usize) !StrategyRing {
        const buffers = try allocator.alloc(Buffer, ring_size);
        @memset(buffers, InvalidBuffer);
        return .{ .buffers = buffers };
    }
    pub fn deinit(self: *StrategyRing, allocator: std.mem.Allocator) void {
        allocator.free(self.buffers);
    }
};

pub const Error = error{
    NoBufferAvailable,
    BufferPinned,
    ChecksumFailure,
    OutOfMemory,
} || smgr_mod.Error;

const Partition = struct {
    lock: lwlock.LWLock = lwlock.LWLock.init(.main, "buffer mapping"),
    table: std.HashMap(BufferTag, u32, BufferTagContext, std.hash_map.default_max_load_percentage),
};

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

    /// shared_buffers GUC value (kB) -> buffer count.
    pub fn nbuffersFromSharedBuffersKb(kb: i64) u32 {
        const n = @divTrunc(kb, @as(i64, BLCKSZ / 1024));
        return @intCast(@max(n, 16)); // PG minimum shared_buffers = 16 pages-ish floor
    }

    pub fn init(allocator: std.mem.Allocator, smgr: *StorageManager, nbuffers: u32) Error!BufferPool {
        std.debug.assert(nbuffers > 0);
        const descs = allocator.alloc(BufferDesc, nbuffers) catch return error.OutOfMemory;
        errdefer allocator.free(descs);
        for (descs, 0..) |*d, i| d.* = .{ .buf_id = @intCast(i) };
        const blocks = allocator.alignedAlloc(u8, .fromByteUnits(BLCKSZ), @as(usize, nbuffers) * BLCKSZ) catch return error.OutOfMemory;
        errdefer allocator.free(blocks);
        @memset(blocks, 0);
        var pool = BufferPool{
            .allocator = allocator,
            .smgr = smgr,
            .nbuffers = nbuffers,
            .descs = descs,
            .blocks = blocks,
            .partitions = undefined,
        };
        for (&pool.partitions) |*p| {
            p.* = .{ .table = std.HashMap(BufferTag, u32, BufferTagContext, std.hash_map.default_max_load_percentage).init(allocator) };
        }
        return pool;
    }

    pub fn deinit(self: *BufferPool) void {
        for (&self.partitions) |*p| p.table.deinit();
        self.allocator.free(self.blocks);
        self.allocator.free(self.descs);
    }

    pub fn setWalFlushHook(self: *BufferPool, hook: WalFlushHook) void {
        self.wal_hook = hook;
    }

    fn desc(self: *BufferPool, buf: Buffer) *BufferDesc {
        std.debug.assert(buf != InvalidBuffer and buf <= self.nbuffers);
        return &self.descs[buf - 1];
    }

    pub fn bufferDesc(self: *BufferPool, buf: Buffer) *BufferDesc {
        return self.desc(buf);
    }

    /// Page image of a pinned buffer.
    pub fn page(self: *BufferPool, buf: Buffer) []u8 {
        const id = buf - 1;
        return self.blocks[@as(usize, id) * BLCKSZ ..][0..BLCKSZ];
    }

    fn partitionFor(tag: BufferTag) usize {
        return @intCast(tag.hash() % NUM_BUFFER_PARTITIONS);
    }

    // ---------------------------------------------------- header lock

    /// Acquire BM_LOCKED (buffer header spinlock) via CAS on state.
    fn lockHeader(d: *BufferDesc) u64 {
        var spins: u32 = 0;
        while (true) {
            const s = d.state.load(.acquire);
            if (s & BM_LOCKED == 0) {
                if (d.state.cmpxchgWeak(s, s | BM_LOCKED, .acquire, .monotonic) == null) {
                    return s | BM_LOCKED;
                }
            }
            spins += 1;
            if (spins < 100) {
                std.atomic.spinLoopHint();
            } else {
                std.Thread.yield() catch {};
                spins = 0;
            }
        }
    }

    fn unlockHeader(d: *BufferDesc) void {
        // Atomic subtract: pins may be released concurrently.
        _ = d.state.fetchSub(BM_LOCKED, .release);
    }

    // --------------------------------------------------------- pinning

    /// PinBuffer: increment pin count (and usage count, capped, when
    /// `bump_usage`). Caller must already know the buffer cannot be
    /// recycled (found via mapping table under partition lock, or
    /// already pinned).
    fn pinDesc(d: *BufferDesc, bump_usage: bool) void {
        var s = d.state.load(.acquire);
        while (true) {
            std.debug.assert(stateRefCount(s) < BUF_REFCOUNT_MASK);
            var next = s + 1;
            if (bump_usage and stateUsageCount(s) < BM_MAX_USAGE_COUNT) {
                next += BUF_USAGECOUNT_ONE;
            }
            if (d.state.cmpxchgWeak(s, next, .acq_rel, .acquire)) |actual| {
                s = actual;
                continue;
            }
            return;
        }
    }

    pub fn pinBuffer(self: *BufferPool, buf: Buffer) void {
        pinDesc(self.desc(buf), true);
    }

    /// UnpinBuffer: decrement pin count; wake a pin-count waiter when
    /// the count reaches the sole-pin threshold it waits for (here:
    /// broadcast when count drops to <= 1 and BM_PIN_COUNT_WAITER set).
    pub fn unpinBuffer(self: *BufferPool, buf: Buffer) void {
        const d = self.desc(buf);
        const prev = d.state.fetchSub(1, .acq_rel);
        std.debug.assert(stateRefCount(prev) > 0);
        if (prev & BM_PIN_COUNT_WAITER != 0 and stateRefCount(prev) <= 2) {
            d.wait_cv.broadcast();
        }
    }

    /// Wait until this is the only pin (LockBufferForCleanup analogue).
    /// Caller must hold one pin. Returns with sole pin.
    pub fn waitSolePin(self: *BufferPool, buf: Buffer) void {
        const d = self.desc(buf);
        while (true) {
            const s = d.state.load(.acquire);
            if (stateRefCount(s) == 1) return;
            var st: lwlock.ConditionVariable.SleepState = .{};
            d.wait_cv.prepareToSleep(&st);
            // Re-check under the waiter flag to avoid missed wakeups:
            // unpin broadcasts only when the flag is set.
            const s2 = d.state.fetchOr(BM_PIN_COUNT_WAITER, .acq_rel);
            if (stateRefCount(s2) == 1) {
                _ = d.wait_cv.cancelSleep(&st);
                _ = d.state.fetchAnd(~BM_PIN_COUNT_WAITER, .acq_rel);
                return;
            }
            _ = d.wait_cv.sleep(&st);
            _ = d.state.fetchAnd(~BM_PIN_COUNT_WAITER, .acq_rel);
        }
    }

    // ----------------------------------------------------- content lock

    fn tryContentLock(d: *BufferDesc, mode: LockMode) bool {
        var s = d.state.load(.acquire);
        while (true) {
            const share = stateShareLockCount(s);
            const share_excl = s & BM_LOCK_VAL_SHARE_EXCLUSIVE != 0;
            const excl = s & BM_LOCK_VAL_EXCLUSIVE != 0;
            const ok = switch (mode) {
                .share => !excl,
                .share_exclusive => !excl and !share_excl,
                .exclusive => !excl and !share_excl and share == 0,
            };
            if (!ok) return false;
            const add: u64 = switch (mode) {
                .share => BM_LOCK_VAL_SHARED,
                .share_exclusive => BM_LOCK_VAL_SHARE_EXCLUSIVE,
                .exclusive => BM_LOCK_VAL_EXCLUSIVE,
            };
            if (d.state.cmpxchgWeak(s, s + add, .acq_rel, .acquire)) |actual| {
                s = actual;
                continue;
            }
            return true;
        }
    }

    /// LockBuffer: acquire the buffer content lock. Buffer must be pinned.
    pub fn lockBuffer(self: *BufferPool, buf: Buffer, mode: LockMode) void {
        const d = self.desc(buf);
        std.debug.assert(d.refCount() > 0);
        if (tryContentLock(d, mode)) return;
        while (true) {
            var st: lwlock.ConditionVariable.SleepState = .{};
            d.wait_cv.prepareToSleep(&st);
            _ = d.state.fetchOr(BM_LOCK_HAS_WAITERS, .acq_rel);
            if (tryContentLock(d, mode)) {
                _ = d.wait_cv.cancelSleep(&st);
                return;
            }
            _ = d.wait_cv.sleep(&st);
            if (tryContentLock(d, mode)) return;
        }
    }

    /// ConditionalLockBuffer.
    pub fn conditionalLockBuffer(self: *BufferPool, buf: Buffer, mode: LockMode) bool {
        return tryContentLock(self.desc(buf), mode);
    }

    /// UnlockBuffer (content lock). Wakes waiters.
    pub fn unlockBuffer(self: *BufferPool, buf: Buffer, mode: LockMode) void {
        const d = self.desc(buf);
        const sub: u64 = switch (mode) {
            .share => BM_LOCK_VAL_SHARED,
            .share_exclusive => BM_LOCK_VAL_SHARE_EXCLUSIVE,
            .exclusive => BM_LOCK_VAL_EXCLUSIVE,
        };
        const prev = d.state.fetchSub(sub, .acq_rel);
        std.debug.assert(prev & BM_LOCK_MASK != 0);
        if (prev & BM_LOCK_HAS_WAITERS != 0) {
            d.wait_cv.broadcast();
        }
    }

    // ------------------------------------------------------------ dirty

    /// MarkBufferDirty: caller holds pin + content lock (exclusive or
    /// share-exclusive), as in PostgreSQL.
    pub fn markBufferDirty(self: *BufferPool, buf: Buffer) void {
        const d = self.desc(buf);
        _ = d.state.fetchOr(BM_DIRTY | BM_CHECKPOINT_NEEDED, .acq_rel);
    }

    // -------------------------------------------------------------- I/O

    /// FlushBuffer: write a dirty buffer out, enforcing WAL-before-data
    /// via the registered hook. Caller holds a pin. Clears BM_DIRTY.
    pub fn flushBuffer(self: *BufferPool, buf: Buffer) Error!void {
        const d = self.desc(buf);
        std.debug.assert(d.refCount() > 0);
        const s = d.state.load(.acquire);
        if (s & BM_DIRTY == 0 or s & BM_VALID == 0 or s & BM_TAG_VALID == 0) return;
        const pg = self.page(buf);
        if (self.wal_hook) |hook| {
            const lsn = bufpage.header(pg).pd_lsn;
            if (lsn != 0) hook.flush_fn(hook.ctx, lsn) catch return error.IoError;
        }
        if (self.data_checksums) {
            var copy: [BLCKSZ]u8 align(8) = undefined;
            @memcpy(&copy, pg);
            bufpage.header(&copy).pd_checksum = bufpage.pgChecksumPage(&copy, d.tag.block);
            try self.smgr.writeBlock(d.tag.loc, d.tag.fork, d.tag.block, &copy);
        } else {
            try self.smgr.writeBlock(d.tag.loc, d.tag.fork, d.tag.block, pg);
        }
        _ = d.state.fetchAnd(~(BM_DIRTY | BM_CHECKPOINT_NEEDED), .acq_rel);
    }

    /// FlushOneBuffer for checkpointer/bgwriter: pin if needed, flush
    /// if dirty. Returns true if a write happened.
    pub fn flushOneBuffer(self: *BufferPool, buf: Buffer) Error!bool {
        const d = self.desc(buf);
        pinDesc(d, false);
        defer self.unpinBuffer(buf);
        if (!d.isDirty()) return false;
        try self.flushBuffer(buf);
        return true;
    }

    /// FlushAllBuffers (BufferSync core): write every dirty buffer.
    /// Returns the number written. Checkpoint pacing is the caller's
    /// concern.
    pub fn flushAllBuffers(self: *BufferPool) Error!usize {
        var written: usize = 0;
        for (1..self.nbuffers + 1) |i| {
            if (try self.flushOneBuffer(@intCast(i))) written += 1;
        }
        return written;
    }

    fn waitIo(d: *BufferDesc) void {
        while (d.state.load(.acquire) & BM_IO_IN_PROGRESS != 0) {
            var st: lwlock.ConditionVariable.SleepState = .{};
            d.wait_cv.prepareToSleep(&st);
            if (d.state.load(.acquire) & BM_IO_IN_PROGRESS == 0) {
                _ = d.wait_cv.cancelSleep(&st);
                return;
            }
            _ = d.wait_cv.sleep(&st);
        }
    }

    // ------------------------------------------------------- replacement

    /// Clock sweep: find a victim, pin it, flush if dirty, remove its
    /// old mapping, and return it with header lock held and only
    /// BM_LOCKED + pin count set. Caller assigns the new tag, inserts
    /// the mapping, then unlocks the header.
    fn getVictim(self: *BufferPool) Error!*BufferDesc {
        var scanned: u32 = 0;
        const max_scan = self.nbuffers * (BM_MAX_USAGE_COUNT + 2);
        while (scanned < max_scan) : (scanned += 1) {
            const id = self.next_victim.fetchAdd(1, .monotonic) % self.nbuffers;
            const d = &self.descs[id];
            const s = d.state.load(.acquire);
            if (s & BM_LOCKED != 0) continue;
            if (stateRefCount(s) > 0) continue;
            if (stateUsageCount(s) > 0) {
                // Decrement usage and move on (clock hand pass).
                _ = d.state.cmpxchgWeak(s, s - BUF_USAGECOUNT_ONE, .acq_rel, .monotonic);
                continue;
            }
            // Claim: header lock + pin, only if still unpinned/unlocked.
            if (d.state.cmpxchgWeak(s, (s | BM_LOCKED) + 1, .acq_rel, .monotonic) != null) continue;

            // We hold header lock + sole pin. Flush if dirty.
            const cur = d.state.load(.acquire);
            if (cur & BM_DIRTY != 0 and cur & BM_TAG_VALID != 0) {
                const buf: Buffer = id + 1;
                // flushBuffer needs tag/page; header lock held is fine
                // (it does not take it), matching PG's FlushBuffer
                // under header lock in the victim path.
                self.flushBuffer(buf) catch |err| {
                    unlockHeader(d);
                    self.unpinBuffer(buf);
                    return err;
                };
            }
            // Remove old mapping.
            if (cur & BM_TAG_VALID != 0) {
                const old_tag = d.tag;
                const part = &self.partitions[partitionFor(old_tag)];
                part.lock.acquire(.exclusive);
                if (part.table.get(old_tag)) |mapped| {
                    if (mapped == id) _ = part.table.remove(old_tag);
                }
                part.lock.release(.exclusive);
            }
            // Reset state: keep header lock + pin, clear the rest
            // (usage reset to 1, as PG sets on assignment).
            var s2 = d.state.load(.acquire);
            while (true) {
                const next = BM_LOCKED | 1 | BUF_USAGECOUNT_ONE;
                if (d.state.cmpxchgWeak(s2, next, .acq_rel, .acquire)) |actual| {
                    s2 = actual;
                    continue;
                }
                break;
            }
            return d;
        }
        return error.NoBufferAvailable;
    }

    // --------------------------------------------------------- ReadBuffer

    /// ReadBuffer: pin and return the buffer for (loc, fork, block),
    /// reading it from disk on a miss. Content lock NOT taken.
    pub fn readBuffer(self: *BufferPool, loc: RelFileLocator, fork: ForkNumber, block: BlockNumber) Error!Buffer {
        return self.readBufferStrategy(loc, fork, block, null);
    }

    pub fn readBufferStrategy(self: *BufferPool, loc: RelFileLocator, fork: ForkNumber, block: BlockNumber, ring: ?*StrategyRing) Error!Buffer {
        const tag = BufferTag{ .loc = loc, .fork = fork, .block = block };
        const part = &self.partitions[partitionFor(tag)];

        // Fast path: mapping hit.
        part.lock.acquire(.shared);
        if (part.table.get(tag)) |id| {
            const d = &self.descs[id];
            pinDesc(d, ring == null);
            part.lock.release(.shared);
            waitIo(d);
            if (d.state.load(.acquire) & BM_IO_ERROR != 0) {
                self.unpinBuffer(id + 1);
                return error.IoError;
            }
            return id + 1;
        }
        part.lock.release(.shared);

        // Strategy ring reuse: if the next ring buffer is unpinned and
        // not the one we want, recycle it directly.
        var victim: ?*BufferDesc = null;
        if (ring) |r| {
            if (r.buffers.len > 0) {
                const candidate = r.buffers[r.current];
                r.current = (r.current + 1) % r.buffers.len;
                if (candidate != InvalidBuffer) {
                    const d = self.desc(candidate);
                    const s = d.state.load(.acquire);
                    if (stateRefCount(s) == 0 and s & BM_LOCKED == 0) {
                        if (d.state.cmpxchgWeak(s, (s | BM_LOCKED) + 1, .acq_rel, .monotonic) == null) {
                            const cur = d.state.load(.acquire);
                            if (cur & BM_DIRTY != 0 and cur & BM_TAG_VALID != 0) {
                                self.flushBuffer(candidate) catch |err| {
                                    unlockHeader(d);
                                    self.unpinBuffer(candidate);
                                    return err;
                                };
                            }
                            if (cur & BM_TAG_VALID != 0) {
                                const old_tag = d.tag;
                                const opart = &self.partitions[partitionFor(old_tag)];
                                opart.lock.acquire(.exclusive);
                                if (opart.table.get(old_tag)) |mapped| {
                                    if (mapped == d.buf_id) _ = opart.table.remove(old_tag);
                                }
                                opart.lock.release(.exclusive);
                            }
                            _ = d.state.store(BM_LOCKED | 1, .release);
                            victim = d;
                        }
                    }
                }
            }
        }
        const d = victim orelse try self.getVictim();
        // Header lock held, pinned, state reset. Assign tag + mapping,
        // rechecking for a racing insert of the same tag.
        part.lock.acquire(.exclusive);
        if (part.table.get(tag)) |id| {
            // Lost the race: release victim, use the winner.
            part.lock.release(.exclusive);
            unlockHeader(d);
            self.unpinBuffer(d.buf_id + 1);
            const winner = &self.descs[id];
            pinDesc(winner, ring == null);
            waitIo(winner);
            return id + 1;
        }
        d.tag = tag;
        part.table.put(tag, d.buf_id) catch {
            part.lock.release(.exclusive);
            unlockHeader(d);
            self.unpinBuffer(d.buf_id + 1);
            return error.OutOfMemory;
        };
        _ = d.state.fetchOr(BM_TAG_VALID | BM_IO_IN_PROGRESS, .acq_rel);
        part.lock.release(.exclusive);
        unlockHeader(d);
        if (ring) |r| {
            if (r.buffers.len > 0) {
                // Record in the slot we just advanced past.
                const slot = (r.current + r.buffers.len - 1) % r.buffers.len;
                r.buffers[slot] = d.buf_id + 1;
            }
        }

        // Synchronous read outside all locks.
        const pg = self.page(d.buf_id + 1);
        self.smgr.readBlock(loc, fork, block, pg) catch |err| {
            _ = d.state.fetchAnd(~BM_IO_IN_PROGRESS, .acq_rel);
            _ = d.state.fetchOr(BM_IO_ERROR, .acq_rel);
            d.wait_cv.broadcast();
            self.unpinBuffer(d.buf_id + 1);
            return err;
        };
        if (self.data_checksums and !bufpage.pageVerifyChecksum(pg, block)) {
            _ = d.state.fetchAnd(~BM_IO_IN_PROGRESS, .acq_rel);
            _ = d.state.fetchOr(BM_IO_ERROR, .acq_rel);
            d.wait_cv.broadcast();
            self.unpinBuffer(d.buf_id + 1);
            return error.ChecksumFailure;
        }
        _ = d.state.fetchOr(BM_VALID, .acq_rel);
        _ = d.state.fetchAnd(~BM_IO_IN_PROGRESS, .acq_rel);
        d.wait_cv.broadcast();
        return d.buf_id + 1;
    }

    /// ReadBuffer with P_NEW: extend the relation by one zero block and
    /// return its buffer pinned + exclusive content lock held (PG's
    /// ReadBufferExtended with RBM_NORMAL on P_NEW returns locked in
    /// the extend path via LockBufferForCleanup semantics; here the
    /// caller gets the exclusive lock explicitly).
    pub fn extendBuffer(self: *BufferPool, loc: RelFileLocator, fork: ForkNumber) Error!Buffer {
        self.extend_lock.lock();
        defer self.extend_lock.unlock();
        const nblocks = try self.smgr.nblocks(loc, fork);
        try self.smgr.extend(loc, fork, nblocks, null);
        const buf = try self.readBuffer(loc, fork, nblocks);
        self.lockBuffer(buf, .exclusive);
        return buf;
    }

    /// DropBuffers for a relation fork (DROP TABLE / TRUNCATE): remove
    /// mappings and invalidate. Buffers must be unpinned (callers hold
    /// the relation lock exclusively, as in PG); pinned buffers are an
    /// error rather than a wait, for now.
    pub fn dropBuffers(self: *BufferPool, loc: RelFileLocator, fork: ?ForkNumber) Error!usize {
        var dropped: usize = 0;
        for (self.descs) |*d| {
            const s = d.state.load(.acquire);
            if (s & BM_TAG_VALID == 0) continue;
            if (!d.tag.loc.eql(loc)) continue;
            if (fork) |f| {
                if (d.tag.fork != f) continue;
            }
            if (stateRefCount(s) > 0) return error.BufferPinned;
            const tag = d.tag;
            const part = &self.partitions[partitionFor(tag)];
            part.lock.acquire(.exclusive);
            if (part.table.get(tag)) |mapped| {
                if (mapped == d.buf_id) _ = part.table.remove(tag);
            }
            part.lock.release(.exclusive);
            _ = lockHeader(d);
            _ = d.state.store(0, .release);
            dropped += 1;
        }
        return dropped;
    }

    /// Count dirty buffers (diagnostics / checkpoint decisions).
    pub fn dirtyCount(self: *BufferPool) usize {
        var n: usize = 0;
        for (self.descs) |*d| {
            if (d.isDirty()) n += 1;
        }
        return n;
    }
};

// ---------------------------------------------------------------- tests

const testing = std.testing;

fn testPool(tmp: *testing.TmpDir, nbuffers: u32) !struct { smgr: StorageManager, pool: BufferPool, dir: []u8 } {
    const dir = try std.fs.path.join(testing.allocator, &.{ ".zig-cache/tmp", &tmp.sub_path });
    var smgr = try StorageManager.init(testing.allocator, dir, .{});
    const pool = try BufferPool.init(testing.allocator, &smgr, nbuffers);
    return .{ .smgr = smgr, .pool = pool, .dir = dir };
}

test "bufmgr read/pin/dirty/flush/evict round trip" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try testPool(&tmp, 4);
    defer testing.allocator.free(env.dir);
    defer env.smgr.deinit();
    defer env.pool.deinit();
    // pool holds pointer to smgr; fix after move
    env.pool.smgr = &env.smgr;

    const loc = RelFileLocator{ .db_oid = 16384, .rel_oid = 20000 };
    try env.smgr.create(loc, .main, false);
    for (0..8) |i| {
        var pg: [BLCKSZ]u8 align(8) = undefined;
        @memset(&pg, @intCast(i + 1));
        bufpage.pageInit(&pg, 0);
        pg[100] = @intCast(i + 1);
        try env.smgr.extend(loc, .main, @intCast(i), &pg);
    }

    // Read block 0, modify under exclusive lock, mark dirty, unpin.
    const b0 = try env.pool.readBuffer(loc, .main, 0);
    try testing.expectEqual(@as(u8, 1), env.pool.page(b0)[100]);
    env.pool.lockBuffer(b0, .exclusive);
    env.pool.page(b0)[100] = 0xEE;
    env.pool.markBufferDirty(b0);
    env.pool.unlockBuffer(b0, .exclusive);
    try testing.expectEqual(@as(usize, 1), env.pool.dirtyCount());
    env.pool.unpinBuffer(b0);

    // Flush all; disk must show the change.
    try testing.expectEqual(@as(usize, 1), try env.pool.flushAllBuffers());
    var back: [BLCKSZ]u8 align(8) = undefined;
    try env.smgr.readBlock(loc, .main, 0, &back);
    try testing.expectEqual(@as(u8, 0xEE), back[100]);

    // Cycle through more blocks than buffers: eviction must work and
    // data must stay correct.
    for (0..8) |i| {
        const b = try env.pool.readBuffer(loc, .main, @intCast(i));
        const expect: u8 = if (i == 0) 0xEE else @intCast(i + 1);
        try testing.expectEqual(expect, env.pool.page(b)[100]);
        env.pool.unpinBuffer(b);
    }

    // Dirty eviction: dirty block 1, then force it out.
    const b1 = try env.pool.readBuffer(loc, .main, 1);
    env.pool.lockBuffer(b1, .exclusive);
    env.pool.page(b1)[100] = 0xDD;
    env.pool.markBufferDirty(b1);
    env.pool.unlockBuffer(b1, .exclusive);
    env.pool.unpinBuffer(b1);
    for (2..8) |i| {
        const b = try env.pool.readBuffer(loc, .main, @intCast(i));
        env.pool.unpinBuffer(b);
    }
    try env.smgr.readBlock(loc, .main, 1, &back);
    try testing.expectEqual(@as(u8, 0xDD), back[100]);

    // Extend path.
    const nb = try env.pool.extendBuffer(loc, .main);
    try testing.expectEqual(@as(BlockNumber, 8), env.pool.bufferDesc(nb).tag.block);
    env.pool.unlockBuffer(nb, .exclusive);
    env.pool.unpinBuffer(nb);
    try testing.expectEqual(@as(BlockNumber, 9), try env.smgr.nblocks(loc, .main));

    // Drop buffers.
    _ = try env.pool.dropBuffers(loc, .main);
    const b2 = try env.pool.readBuffer(loc, .main, 2);
    try testing.expectEqual(@as(u8, 3), env.pool.page(b2)[100]);
    env.pool.unpinBuffer(b2);
}

test "bufmgr wal hook receives pd_lsn before write" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try testPool(&tmp, 4);
    defer testing.allocator.free(env.dir);
    defer env.smgr.deinit();
    defer env.pool.deinit();
    env.pool.smgr = &env.smgr;

    const Ctx = struct {
        seen: u64 = 0,
        fn flush(ctx: *anyopaque, lsn: u64) anyerror!void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.seen = lsn;
        }
    };
    var ctx = Ctx{};
    env.pool.setWalFlushHook(.{ .ctx = &ctx, .flush_fn = Ctx.flush });

    const loc = RelFileLocator{ .db_oid = 1, .rel_oid = 30000 };
    try env.smgr.create(loc, .main, false);
    const b = try env.pool.extendBuffer(loc, .main);
    bufpage.pageInit(env.pool.page(b), 0);
    bufpage.header(env.pool.page(b)).pd_lsn = 0x12345678;
    env.pool.markBufferDirty(b);
    env.pool.unlockBuffer(b, .exclusive);
    try env.pool.flushBuffer(b);
    env.pool.unpinBuffer(b);
    try testing.expectEqual(@as(u64, 0x12345678), ctx.seen);
}

test "bufmgr concurrent pin and content lock" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try testPool(&tmp, 8);
    defer testing.allocator.free(env.dir);
    defer env.smgr.deinit();
    defer env.pool.deinit();
    env.pool.smgr = &env.smgr;

    const loc = RelFileLocator{ .db_oid = 1, .rel_oid = 40000 };
    try env.smgr.create(loc, .main, false);
    for (0..4) |i| {
        var pg: [BLCKSZ]u8 align(8) = undefined;
        bufpage.pageInit(&pg, 0);
        try env.smgr.extend(loc, .main, @intCast(i), &pg);
    }

    const Ctx = struct {
        pool: *BufferPool,
        loc: RelFileLocator,
        counter: std.atomic.Value(u64) = .init(0),
        fn worker(self: *@This()) void {
            for (0..200) |i| {
                const block: BlockNumber = @intCast(i % 4);
                const buf = self.pool.readBuffer(self.loc, .main, block) catch unreachable;
                self.pool.lockBuffer(buf, .exclusive);
                const pg = self.pool.page(buf);
                const v = std.mem.readInt(u64, pg[200..208], .little);
                std.mem.writeInt(u64, pg[200..208], v + 1, .little);
                self.pool.markBufferDirty(buf);
                self.pool.unlockBuffer(buf, .exclusive);
                self.pool.unpinBuffer(buf);
                _ = self.counter.fetchAdd(1, .monotonic);
            }
        }
    };
    var ctx = Ctx{ .pool = &env.pool, .loc = loc };
    var threads: [8]std.Thread = undefined;
    for (&threads) |*t| t.* = try std.Thread.spawn(.{}, Ctx.worker, .{&ctx});
    for (&threads) |*t| t.join();
    try testing.expectEqual(@as(u64, 1600), ctx.counter.load(.monotonic));

    // Sum of per-block counters = 1600 (no lost updates under lock).
    var total: u64 = 0;
    for (0..4) |i| {
        const buf = try env.pool.readBuffer(loc, .main, @intCast(i));
        env.pool.lockBuffer(buf, .share);
        total += std.mem.readInt(u64, env.pool.page(buf)[200..208], .little);
        env.pool.unlockBuffer(buf, .share);
        env.pool.unpinBuffer(buf);
    }
    try testing.expectEqual(@as(u64, 1600), total);
    _ = try env.pool.flushAllBuffers();
}

test "shared_buffers kb conversion" {
    // 128MB = 131072 kB -> 16384 buffers.
    try testing.expectEqual(@as(u32, 16384), BufferPool.nbuffersFromSharedBuffersKb(131072));
    try testing.expectEqual(@as(u32, 16), BufferPool.nbuffersFromSharedBuffersKb(16));
}
