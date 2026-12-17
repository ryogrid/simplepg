//! Visibility map (design/03 §4, Phase 5): the _vm fork.
//!
//! Port of PostgreSQL's src/backend/access/heap/visibilitymap.c +
//! visibilitymapdefs.h (verified against REL_19_0):
//!   - 2 bits per heap page: VISIBILITYMAP_ALL_VISIBLE (0x01),
//!     VISIBILITYMAP_ALL_FROZEN (0x02); all-frozen implies all-visible.
//!   - MAPSIZE = BLCKSZ - MAXALIGN(SizeOfPageHeaderData) = 8168 bytes
//!     of bitmap per VM page, starting at PageGetContents (offset 24);
//!     HEAPBLOCKS_PER_PAGE = MAPSIZE * 4 = 32672 heap blocks per VM
//!     page; heap block x maps to VM block x/32672, byte
//!     (x % 32672)/4, bit offset (x % 4) * 2.
//!
//! WAL discipline (as PostgreSQL): VM bit changes are not separately
//! WAL-logged. The caller registers the VM buffer as a block reference
//! in the same record that logs the heap change (heap insert/delete:
//! block 1; update: blocks 2/3; prune/vacuum: block 1 with the
//! XLHP_VM_* flags), with a full-page image when the page needs backup
//! (first modification after a checkpoint). Redo (redo.zig vmSet /
//! vmClear) replays the bit change. When a VM page is first extended
//! by vacuum, vacuum additionally emits a log_newpage-style XLOG_FPI
//! for it (see vacuum.zig).
//!
//! Locking: callers pin the VM buffer before taking the heap buffer
//! lock when possible (visibilitymap_pin), then lock VM exclusive
//! while holding the heap lock. simplepg's heap paths pin+lock VM
//! after the heap lock when PD_ALL_VISIBLE was set; lock order is
//! therefore heap -> VM everywhere (vacuum uses the same order), so
//! no lock-order inversion. The race PostgreSQL's pin-first protocol
//! avoids (PD_ALL_VISIBLE set between check and lock) cannot lose a
//! clear here because the clear decision is made under the heap lock
//! from the page flag itself.

const std = @import("std");
const bufpage = @import("../../storage/page/bufpage.zig");
const bufmgr = @import("../../storage/buffer/bufmgr.zig");
const smgr_mod = @import("../../storage/smgr/smgr.zig");
const xlog = @import("../transam/xlog.zig");

pub const BlockNumber = smgr_mod.BlockNumber;
pub const RelFileLocator = smgr_mod.RelFileLocator;

pub const BITS_PER_HEAPBLOCK: usize = 2;
pub const ALL_VISIBLE: u8 = 0x01; // VISIBILITYMAP_ALL_VISIBLE
pub const ALL_FROZEN: u8 = 0x02; // VISIBILITYMAP_ALL_FROZEN
pub const VALID_BITS: u8 = ALL_VISIBLE | ALL_FROZEN;

pub const MAPSIZE: usize = bufpage.BLCKSZ - bufpage.maxAlign(bufpage.SizeOfPageHeaderData);
pub const HEAPBLOCKS_PER_BYTE: usize = 8 / BITS_PER_HEAPBLOCK; // 4
pub const HEAPBLOCKS_PER_PAGE: usize = MAPSIZE * HEAPBLOCKS_PER_BYTE; // 32672

comptime {
    std.debug.assert(MAPSIZE == 8168);
    std.debug.assert(HEAPBLOCKS_PER_PAGE == 32672);
}

pub fn mapBlock(heap_block: BlockNumber) BlockNumber {
    return @intCast(heap_block / HEAPBLOCKS_PER_PAGE);
}
fn mapByte(heap_block: BlockNumber) usize {
    return (heap_block % HEAPBLOCKS_PER_PAGE) / HEAPBLOCKS_PER_BYTE;
}
fn mapOffset(heap_block: BlockNumber) u3 {
    return @intCast((heap_block % HEAPBLOCKS_PER_BYTE) * BITS_PER_HEAPBLOCK);
}
fn mapPtr(page: []u8) []u8 {
    return page[bufpage.maxAlign(bufpage.SizeOfPageHeaderData)..][0..MAPSIZE];
}

/// Number of VM blocks needed to cover `nheapblocks` heap blocks
/// (visibilitymap_truncation_length).
pub fn truncationLength(nheapblocks: BlockNumber) BlockNumber {
    if (nheapblocks == 0) return 0;
    return @intCast((nheapblocks + HEAPBLOCKS_PER_PAGE - 1) / HEAPBLOCKS_PER_PAGE);
}

fn vmNblocks(pool: *bufmgr.BufferPool, loc: RelFileLocator) !BlockNumber {
    return pool.smgr.nblocks(loc, .vm) catch |err| switch (err) {
        error.FileNotFound => 0,
        else => err,
    };
}

/// Pin the VM buffer covering `heap_block`, extending the _vm fork
/// (zeroed pages) when `extend` is set. Returns InvalidBuffer when
/// the fork does not cover the block and extend is false.
/// Caller unpins. Buffer is returned unlocked.
pub fn pin(pool: *bufmgr.BufferPool, loc: RelFileLocator, heap_block: BlockNumber, extend: bool) !bufmgr.Buffer {
    const mb = mapBlock(heap_block);
    var nb = try vmNblocks(pool, loc);
    if (mb >= nb) {
        if (!extend) return bufmgr.InvalidBuffer;
        if (nb == 0 and !pool.smgr.exists(loc, .vm))
            try pool.smgr.create(loc, .vm, false);
        while (nb <= mb) : (nb += 1) {
            const buf = try pool.extendBuffer(loc, .vm); // pinned + exclusive
            const page = pool.page(buf);
            bufpage.pageInit(page, 0);
            @memset(mapPtr(page), 0);
            pool.markBufferDirty(buf);
            pool.unlockBuffer(buf, .exclusive);
            if (nb < mb) pool.unpinBuffer(buf) else return buf;
        }
        unreachable;
    }
    return pool.readBuffer(loc, .vm, mb);
}

/// visibilitymap_get_status: bits for one heap block (0 when no VM).
pub fn getStatus(pool: *bufmgr.BufferPool, loc: RelFileLocator, heap_block: BlockNumber) !u8 {
    const buf = try pin(pool, loc, heap_block, false);
    if (buf == bufmgr.InvalidBuffer) return 0;
    defer pool.unpinBuffer(buf);
    pool.lockBuffer(buf, .share);
    defer pool.unlockBuffer(buf, .share);
    const page = pool.page(buf);
    if (bufpage.pageIsNew(page)) return 0;
    return (mapPtr(page)[mapByte(heap_block)] >> mapOffset(heap_block)) & VALID_BITS;
}

/// Set bits in a pinned, exclusively locked VM buffer
/// (visibilitymap_set). Returns the previous bits. Caller registers
/// the buffer in its WAL record and sets pd_lsn after insert.
pub fn setBitsLocked(pool: *bufmgr.BufferPool, buf: bufmgr.Buffer, heap_block: BlockNumber, flags: u8) u8 {
    std.debug.assert(flags & VALID_BITS == flags);
    std.debug.assert(flags != ALL_FROZEN); // frozen implies visible
    const page = pool.page(buf);
    if (bufpage.pageIsNew(page)) {
        bufpage.pageInit(page, 0);
        @memset(mapPtr(page), 0);
    }
    const map = mapPtr(page);
    const byte = mapByte(heap_block);
    const shift = mapOffset(heap_block);
    const prev = (map[byte] >> shift) & VALID_BITS;
    if (prev & flags != flags) {
        map[byte] |= flags << shift;
        pool.markBufferDirty(buf);
    }
    return prev;
}

/// Clear bits in a pinned, exclusively locked VM buffer
/// (visibilitymap_clear). Returns true when any bit was cleared.
/// Never clear ALL_VISIBLE alone (would leave ALL_FROZEN set).
pub fn clearBitsLocked(pool: *bufmgr.BufferPool, buf: bufmgr.Buffer, heap_block: BlockNumber, flags: u8) bool {
    std.debug.assert(flags & VALID_BITS != 0);
    std.debug.assert(flags != ALL_VISIBLE);
    const page = pool.page(buf);
    if (bufpage.pageIsNew(page)) return false;
    const map = mapPtr(page);
    const byte = mapByte(heap_block);
    const mask = flags << mapOffset(heap_block);
    if (map[byte] & mask == 0) return false;
    map[byte] &= ~mask;
    pool.markBufferDirty(buf);
    return true;
}

/// Convenience for heap insert/update/delete: pin + lock + clear all
/// bits for `heap_block`, leaving the buffer pinned and exclusively
/// locked so the caller can register it in the WAL record, then
/// unlock/unpin. Returns InvalidBuffer when no VM page exists yet
/// (nothing to clear; redo likewise no-ops without the block ref —
/// but the caller still sets the XLH_*_ALL_VISIBLE_CLEARED flag from
/// PD_ALL_VISIBLE, matching PostgreSQL).
pub fn pinAndClear(pool: *bufmgr.BufferPool, loc: RelFileLocator, heap_block: BlockNumber) !bufmgr.Buffer {
    const buf = try pin(pool, loc, heap_block, false);
    if (buf == bufmgr.InvalidBuffer) return buf;
    pool.lockBuffer(buf, .exclusive);
    _ = clearBitsLocked(pool, buf, heap_block, VALID_BITS);
    return buf;
}

/// visibilitymap_count: count all-visible / all-frozen heap blocks
/// below `nheapblocks`.
pub fn count(pool: *bufmgr.BufferPool, loc: RelFileLocator, nheapblocks: BlockNumber) !struct { all_visible: BlockNumber, all_frozen: BlockNumber } {
    var av: BlockNumber = 0;
    var af: BlockNumber = 0;
    const nvm = @min(try vmNblocks(pool, loc), truncationLength(nheapblocks));
    var mb: BlockNumber = 0;
    while (mb < nvm) : (mb += 1) {
        const buf = try pool.readBuffer(loc, .vm, mb);
        pool.lockBuffer(buf, .share);
        const page = pool.page(buf);
        if (!bufpage.pageIsNew(page)) {
            const map = mapPtr(page);
            const base = mb * @as(BlockNumber, HEAPBLOCKS_PER_PAGE);
            const limit = @min(nheapblocks - base, @as(BlockNumber, HEAPBLOCKS_PER_PAGE));
            var i: BlockNumber = 0;
            while (i < limit) : (i += 1) {
                const bits = (map[mapByte(base + i)] >> mapOffset(base + i)) & VALID_BITS;
                if (bits & ALL_VISIBLE != 0) av += 1;
                if (bits & ALL_FROZEN != 0) af += 1;
            }
        }
        pool.unlockBuffer(buf, .share);
        pool.unpinBuffer(buf);
    }
    return .{ .all_visible = av, .all_frozen = af };
}

/// log_newpage equivalent for a VM page: XLOG_FPI with a full-page
/// image (force_image + will_init), as PostgreSQL's vacuum does when
/// it extends the VM fork. Caller holds the VM buffer pinned +
/// exclusively locked; sets pd_lsn from the returned start LSN.
pub fn logNewpage(
    alloc: std.mem.Allocator,
    wal: *xlog.WalWriter,
    loc: RelFileLocator,
    vm_block: BlockNumber,
    page: []u8,
    xid: u32,
) !xlog.XLogRecPtr {
    var builder = xlog.RecordBuilder.init(alloc, .xlog, xlog.XLOG_FPI);
    defer builder.deinit();
    builder.xid = xid;
    try builder.registerBuffer(.{
        .id = 0,
        .locator = .{ .spc_oid = loc.spc_oid, .db_oid = loc.db_oid, .rel_number = loc.rel_oid },
        .fork = .vm,
        .block = vm_block,
        .flags = .{ .force_image = true, .will_init = true },
        .page = page,
        .needs_backup = true,
    });
    const rec = try wal.insertReturningStart(&builder);
    bufpage.header(page).pd_lsn = rec.start;
    return rec.start;
}

// ---------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------

const testing = std.testing;

test "vm mapping constants match REL_19_0" {
    try testing.expectEqual(@as(BlockNumber, 0), mapBlock(0));
    try testing.expectEqual(@as(BlockNumber, 0), mapBlock(32671));
    try testing.expectEqual(@as(BlockNumber, 1), mapBlock(32672));
    try testing.expectEqual(@as(usize, 0), mapByte(0));
    try testing.expectEqual(@as(usize, 1), mapByte(4));
    try testing.expectEqual(@as(u3, 6), mapOffset(3));
    try testing.expectEqual(@as(BlockNumber, 0), truncationLength(0));
    try testing.expectEqual(@as(BlockNumber, 1), truncationLength(1));
    try testing.expectEqual(@as(BlockNumber, 2), truncationLength(32673));
}
