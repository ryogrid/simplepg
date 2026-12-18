//! Crash recovery (redo) for simplepg: StartupXLOG reduced to
//! design/02-storage-and-wal.md §8. Recovery target is end of WAL only;
//! no archive recovery, PITR, or standby mode.
//!
//! Sequence (recover()):
//!   1. Read pg_control. Unless the previous shutdown was clean, mark
//!      DB_IN_CRASH_RECOVERY and fsync the control file.
//!   2. Scan WAL from checkPointCopy.redo with xlog.Reader (CRC and
//!      xl_prev chain validated; a torn final record is end-of-WAL,
//!      the normal crash case). Dispatch each record by xl_rmid.
//!   3. Block references are applied directly through the storage
//!      manager via a small page cache — recovery runs single-threaded
//!      before backends/buffer manager start, so no buffer pins are
//!      needed. The PostgreSQL rule applies per block: if the page's
//!      pd_lsn >= record EndRecPtr the block is already applied
//!      (BLK_DONE); a full-page image (BKPIMAGE_APPLY) restores the
//!      post-modification page and skips record-specific redo for that
//!      block; otherwise the resource manager's redo reconstructs the
//!      change. pd_lsn is set to the record EndRecPtr, as in
//!      PostgreSQL's redo routines.
//!   4. Flush all dirtied pages + fsync, flush/truncate CLOG, then (if
//!      recovery was actually needed) write an end-of-recovery
//!      checkpoint record and update pg_control to DB_IN_PRODUCTION
//!      with nextXid/nextOid advanced past everything seen.
//!
//! Record layouts verified against PostgreSQL 19.0 (REL_19_0):
//! heapam_xlog.h, nbtxlog.h, catalog/storage_xlog.h (xl_smgr_*),
//! commands/dbcommands_xlog.h (xl_dbase_*), utils/relmapper.h,
//! access/clog.h, access/xact.h, catalog/pg_control.h. Redo semantics
//! follow heapam_xlog.c / nbtxlog.c / storage.c smgr_redo /
//! dbcommands.c dbase_redo, reduced to simplepg's scope (no TOAST, no
//! multixact, no logical decoding, no hot standby conflicts).
//!
//! Implemented redo: RM_XLOG (checkpoint/noop/nextoid/switch/fpw/
//! parameter/end-of-recovery), RM_XACT (commit/abort incl. pending
//! relation unlinks, assignment), RM_CLOG (zeropage/truncate),
//! RM_SMGR (create/truncate), RM_DBASE (create file-copy/wal-log,
//! drop), RM_RELMAP (update), RM_HEAP (insert/delete/update/
//! hot-update/lock/confirm/inplace/truncate), RM_HEAP2 (prune
//! on-access/vacuum-scan/vacuum-cleanup incl. freeze plans,
//! multi-insert, lock-updated, new-cid no-op), RM_BTREE (insert
//! leaf/upper/meta, split L/R, newroot, vacuum/delete without posting
//! updates, meta-cleanup, reuse-page no-op).
//!
//! TODO (error.UnsupportedRedoRecord if encountered without a
//! full-page image covering the target block): heap2 rewrite;
//! btree insert-post (posting-list split), dedup, vacuum/delete with
//! posting-list updates, mark-page-halfdead, unlink-page; xact
//! prepared; all other resource managers (tblspc, multixact, standby,
//! hash/gin/gist/seq/spgist/brin, commit_ts, replorigin, generic,
//! logicalmsg). FSM free-space updates during redo are skipped (the
//! FSM is advisory; vacuum rebuilds it), as PostgreSQL itself does
//! when a page was restored from an image.

const std = @import("std");
const linux = std.os.linux;
const xlog = @import("xlog.zig");
const control = @import("control.zig");
const clog_mod = @import("clog.zig");
const xact_record = @import("xact_record.zig");
const xid_mod = @import("xid.zig");
const smgr_mod = @import("../../storage/smgr/smgr.zig");
const bufpage = @import("../../storage/page/bufpage.zig");

const Allocator = std.mem.Allocator;
const BLCKSZ = bufpage.BLCKSZ;

pub const RedoError = error{
    UnsupportedRedoRecord,
    CorruptRecord,
    CorruptWal,
};

pub const Options = struct {
    data_dir: []const u8,
    /// WAL segment size; null = take xlog_seg_size from pg_control.
    seg_size: ?u64 = null,
};

pub const Result = struct {
    /// Control file image after recovery (state DB_IN_PRODUCTION).
    control: control.ControlFileData,
    /// True if crash recovery ran (unclean shutdown or WAL beyond the
    /// shutdown checkpoint); an end-of-recovery checkpoint was written.
    needed_recovery: bool,
    redo_start_lsn: xlog.XLogRecPtr,
    /// End of valid WAL found by the scan (torn tail excluded).
    end_of_wal_lsn: xlog.XLogRecPtr,
    /// Where the next WalWriter should start inserting, and the
    /// xl_prev for its first record. Accounts for the end-of-recovery
    /// checkpoint when one was written.
    writer_start_lsn: xlog.XLogRecPtr,
    writer_prev_record_lsn: xlog.XLogRecPtr,
    records_replayed: u64,
    next_xid: control.FullTransactionId,
    next_oid: xlog.Oid,
};

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

fn rd16(data: []const u8, off: usize) u16 {
    return std.mem.readInt(u16, data[off..][0..2], .little);
}
fn rd32(data: []const u8, off: usize) u32 {
    return std.mem.readInt(u32, data[off..][0..4], .little);
}
fn rd64(data: []const u8, off: usize) u64 {
    return std.mem.readInt(u64, data[off..][0..8], .little);
}
fn wr16(data: []u8, off: usize, v: u16) void {
    std.mem.writeInt(u16, data[off..][0..2], v, .little);
}
fn wr32(data: []u8, off: usize, v: u32) void {
    std.mem.writeInt(u32, data[off..][0..4], v, .little);
}

fn toSmgrLocator(loc: xlog.RelFileLocator) smgr_mod.RelFileLocator {
    return .{ .spc_oid = loc.spc_oid, .db_oid = loc.db_oid, .rel_oid = loc.rel_number };
}
fn toSmgrFork(fork: xlog.ForkNumber) smgr_mod.ForkNumber {
    return @fromBackingInt(@intCast(@backingInt(fork)));
}

// Heap tuple header field offsets (htup_details.h, 23-byte header).
const T_XMIN = 0;
const T_XMAX = 4;
const T_CID = 8;
const T_CTID_BLK = 12;
const T_CTID_OFF = 16;
const T_INFOMASK2 = 18;
const T_INFOMASK = 20;
const T_HOFF = 22;
const SizeofHeapTupleHeader = 23;
const SizeOfHeapHeader = 5; // xl_heap_header

// t_infomask bits (htup_details.h)
const HEAP_XMAX_KEYSHR_LOCK: u16 = 0x0010;
const HEAP_XMAX_EXCL_LOCK: u16 = 0x0040;
const HEAP_XMAX_LOCK_ONLY: u16 = 0x0080;
const HEAP_XMIN_COMMITTED: u16 = 0x0100;
const HEAP_XMIN_INVALID: u16 = 0x0200;
const HEAP_XMIN_FROZEN: u16 = HEAP_XMIN_COMMITTED | HEAP_XMIN_INVALID;
const HEAP_XMAX_COMMITTED: u16 = 0x0400;
const HEAP_XMAX_INVALID: u16 = 0x0800;
const HEAP_XMAX_IS_MULTI: u16 = 0x1000;
const HEAP_MOVED: u16 = 0xC000;
const HEAP_XMAX_BITS: u16 = HEAP_XMAX_COMMITTED | HEAP_XMAX_INVALID |
    HEAP_XMAX_IS_MULTI | HEAP_XMAX_EXCL_LOCK | HEAP_XMAX_KEYSHR_LOCK |
    HEAP_XMAX_LOCK_ONLY;
// t_infomask2 bits
const HEAP_KEYS_UPDATED: u16 = 0x2000;
const HEAP_HOT_UPDATED: u16 = 0x4000;

// infobits_set bits (heapam_xlog.h XLHL_*)
const XLHL_XMAX_IS_MULTI: u8 = 0x01;
const XLHL_XMAX_LOCK_ONLY: u8 = 0x02;
const XLHL_XMAX_EXCL_LOCK: u8 = 0x04;
const XLHL_XMAX_KEYSHR_LOCK: u8 = 0x08;
const XLHL_KEYS_UPDATED: u8 = 0x10;

/// fix_infomask_from_infobits (heapam_xlog.c).
fn fixInfomaskFromInfobits(infobits: u8, tuple: []u8) void {
    var infomask = rd16(tuple, T_INFOMASK);
    var infomask2 = rd16(tuple, T_INFOMASK2);
    infomask &= ~(HEAP_XMAX_IS_MULTI | HEAP_XMAX_LOCK_ONLY |
        HEAP_XMAX_KEYSHR_LOCK | HEAP_XMAX_EXCL_LOCK);
    infomask2 &= ~HEAP_KEYS_UPDATED;
    if (infobits & XLHL_XMAX_IS_MULTI != 0) infomask |= HEAP_XMAX_IS_MULTI;
    if (infobits & XLHL_XMAX_LOCK_ONLY != 0) infomask |= HEAP_XMAX_LOCK_ONLY;
    if (infobits & XLHL_XMAX_EXCL_LOCK != 0) infomask |= HEAP_XMAX_EXCL_LOCK;
    if (infobits & XLHL_XMAX_KEYSHR_LOCK != 0) infomask |= HEAP_XMAX_KEYSHR_LOCK;
    if (infobits & XLHL_KEYS_UPDATED != 0) infomask2 |= HEAP_KEYS_UPDATED;
    wr16(tuple, T_INFOMASK, infomask);
    wr16(tuple, T_INFOMASK2, infomask2);
}

/// PageSetPrunable: pd_prune_xid = oldest such xid (bufpage.h).
fn pageSetPrunable(page: []u8, xid: xlog.TransactionId) void {
    const hdr = bufpage.header(page);
    if (hdr.pd_prune_xid == 0 or xid_mod.transactionIdPrecedes(xid, hdr.pd_prune_xid))
        hdr.pd_prune_xid = xid;
}

// ---------------------------------------------------------------------------
// Page cache over smgr (recovery is single-threaded, pre-buffer-manager)
// ---------------------------------------------------------------------------

const PageKey = struct {
    spc_oid: u32,
    db_oid: u32,
    rel_oid: u32,
    fork: i8,
    block: u32,
};

const PageEntry = struct {
    key: PageKey,
    page: []u8, // BLCKSZ, allocator-owned
    dirty: bool = false,
};

const PageCache = struct {
    alloc: Allocator,
    smgr: *smgr_mod.StorageManager,
    checksums: bool,
    entries: std.AutoHashMap(PageKey, *PageEntry),

    fn init(alloc: Allocator, smgr: *smgr_mod.StorageManager, checksums: bool) PageCache {
        return .{
            .alloc = alloc,
            .smgr = smgr,
            .checksums = checksums,
            .entries = std.AutoHashMap(PageKey, *PageEntry).init(alloc),
        };
    }

    fn deinit(self: *PageCache) void {
        var it = self.entries.valueIterator();
        while (it.next()) |e| {
            self.alloc.free(e.*.page);
            self.alloc.destroy(e.*);
        }
        self.entries.deinit();
    }

    fn locatorOf(key: PageKey) smgr_mod.RelFileLocator {
        return .{ .spc_oid = key.spc_oid, .db_oid = key.db_oid, .rel_oid = key.rel_oid };
    }

    /// Load (or zero-create in cache) one page. A missing relation file
    /// yields a zero page, mirroring XLogReadBufferForRedo's tolerance
    /// for relations dropped later in the WAL stream; the file is only
    /// materialized if the page is dirtied and flushed.
    fn get(self: *PageCache, loc: xlog.RelFileLocator, fork: xlog.ForkNumber, block: u32) !*PageEntry {
        const key = PageKey{
            .spc_oid = loc.spc_oid,
            .db_oid = loc.db_oid,
            .rel_oid = loc.rel_number,
            .fork = @intCast(@backingInt(fork)),
            .block = block,
        };
        if (self.entries.get(key)) |e| return e;
        if (self.entries.count() >= 512) try self.flushAll();
        const page = try self.alloc.alloc(u8, BLCKSZ);
        errdefer self.alloc.free(page);
        @memset(page, 0);
        self.smgr.readBlock(toSmgrLocator(loc), toSmgrFork(fork), block, page) catch |err| switch (err) {
            error.FileNotFound => @memset(page, 0),
            else => return err,
        };
        const entry = try self.alloc.create(PageEntry);
        entry.* = .{ .key = key, .page = page };
        try self.entries.put(key, entry);
        return entry;
    }

    fn markDirty(self: *PageCache, entry: *PageEntry, lsn: xlog.XLogRecPtr) void {
        _ = self;
        bufpage.header(entry.page).pd_lsn = lsn;
        entry.dirty = true;
    }

    fn flushAll(self: *PageCache) !void {
        var synced: std.ArrayList(PageKey) = .empty;
        defer synced.deinit(self.alloc);
        var it = self.entries.valueIterator();
        while (it.next()) |e| {
            if (!e.*.dirty) continue;
            if (self.checksums) {
                bufpage.header(e.*.page).pd_checksum =
                    bufpage.pgChecksumPage(e.*.page, e.*.key.block);
            }
            try self.smgr.writeBlock(locatorOf(e.*.key), @fromBackingInt(e.*.key.fork), e.*.key.block, e.*.page);
            e.*.dirty = false;
            // fsync each touched fork once.
            var seen = false;
            for (synced.items) |k| {
                if (k.spc_oid == e.*.key.spc_oid and k.db_oid == e.*.key.db_oid and
                    k.rel_oid == e.*.key.rel_oid and k.fork == e.*.key.fork) seen = true;
            }
            if (!seen) try synced.append(self.alloc, e.*.key);
        }
        for (synced.items) |k| {
            try self.smgr.fsyncFork(locatorOf(k), @fromBackingInt(k.fork));
        }
    }

    /// Drop cached pages of one relation (all forks) without writing:
    /// used before unlink/truncate so stale pages are not resurrected
    /// by a later flush. Caller flushes first if the pages matter.
    fn dropRelation(self: *PageCache, loc: smgr_mod.RelFileLocator) void {
        var keys: std.ArrayList(PageKey) = .empty;
        defer keys.deinit(self.alloc);
        var it = self.entries.keyIterator();
        while (it.next()) |k| {
            if (k.spc_oid == loc.spc_oid and k.db_oid == loc.db_oid and k.rel_oid == loc.rel_oid)
                keys.append(self.alloc, k.*) catch {};
        }
        for (keys.items) |k| {
            if (self.entries.fetchRemove(k)) |kv| {
                self.alloc.free(kv.value.page);
                self.alloc.destroy(kv.value);
            }
        }
    }
};

// ---------------------------------------------------------------------------
// Page manipulation helpers not in bufpage.zig
// ---------------------------------------------------------------------------

/// PageAddItem with overwrite=false semantics: line pointers at and
/// after `offset` shift right (bufpage.pageAddItem only overwrites /
/// appends). B-tree insert redo needs the shifting form.
fn pageAddItemShift(page: []u8, item: []const u8, offset: u16) !void {
    const hdr = bufpage.header(page);
    const max_off = bufpage.pageGetMaxOffsetNumber(page);
    if (offset < 1 or offset > max_off + 1) return RedoError.CorruptRecord;
    const aligned = bufpage.maxAlign(item.len);
    if (aligned + @sizeOf(bufpage.ItemIdData) > bufpage.pageGetFreeSpace(page))
        return RedoError.CorruptRecord;
    const new_upper = hdr.pd_upper - @as(u16, @intCast(aligned));
    @memcpy(page[new_upper..][0..item.len], item);
    hdr.pd_upper = new_upper;
    // Shift line pointers right, then insert. Slot max_off+1 is not
    // yet a valid line pointer (pageGetItemId asserts on it), so
    // address the array directly.
    const linp: [*]bufpage.ItemIdData = @ptrCast(@alignCast(page.ptr + bufpage.SizeOfPageHeaderData));
    var i: u16 = max_off;
    while (i >= offset) : (i -= 1) {
        linp[i] = linp[i - 1];
        if (i == offset) break;
    }
    hdr.pd_lower += @sizeOf(bufpage.ItemIdData);
    linp[offset - 1] = .{
        .lp_off = @intCast(new_upper),
        .lp_flags = bufpage.LP_NORMAL,
        .lp_len = @intCast(item.len),
    };
}

/// PageRepairFragmentation reduced: rebuild the page keeping line
/// pointer numbers/flags and special space, compacting tuple data.
/// LP_REDIRECT/LP_DEAD/LP_UNUSED pointers carry no tuple data.
fn pageRepairFragmentation(alloc: Allocator, page: []u8) !void {
    const hdr = bufpage.header(page);
    const special_size = BLCKSZ - hdr.pd_special;
    const max_off = bufpage.pageGetMaxOffsetNumber(page);
    const saved = try alloc.dupe(u8, page);
    defer alloc.free(saved);
    const saved_hdr = bufpage.header(saved).*;
    bufpage.pageInit(page, special_size);
    const new_hdr = bufpage.header(page);
    new_hdr.pd_lsn = saved_hdr.pd_lsn;
    new_hdr.pd_flags = saved_hdr.pd_flags;
    new_hdr.pd_prune_xid = saved_hdr.pd_prune_xid;
    if (special_size > 0)
        @memcpy(page[BLCKSZ - special_size ..], saved[BLCKSZ - special_size ..]);
    var off: u16 = 1;
    while (off <= max_off) : (off += 1) {
        const id = bufpage.pageGetItemId(saved, off).*;
        if (id.lp_flags == bufpage.LP_NORMAL) {
            const item = saved[id.lp_off .. id.lp_off + id.lp_len];
            _ = bufpage.pageAddItem(page, item, off, true) catch
                return RedoError.CorruptRecord;
        } else {
            // Ensure the line pointer slot exists, preserving flags
            // and redirect target (lp_off holds it for LP_REDIRECT).
            if (off > bufpage.pageGetMaxOffsetNumber(page)) {
                const empty = bufpage.pageAddItem(page, "", off, true) catch
                    return RedoError.CorruptRecord;
                _ = empty;
                // pageAddItem("") consumed no data space but set a
                // NORMAL pointer; fix it up below.
            }
            bufpage.pageGetItemId(page, off).* = id;
            if (id.lp_flags == bufpage.LP_UNUSED)
                new_hdr.pd_flags |= bufpage.PD_HAS_FREE_LINES;
        }
    }
}

/// IndexTupleSize: t_info low 13 bits (itup.h INDEX_SIZE_MASK).
fn indexTupleSize(tuple: []const u8) usize {
    return rd16(tuple, 6) & 0x1FFF;
}

// B-tree opaque area (nbtree.h BTPageOpaqueData, 16 bytes at page end)
const BT_OPAQUE_SIZE = 16;
const BTP_LEAF: u16 = 1 << 0;
const BTP_ROOT: u16 = 1 << 1;
const BTP_META: u16 = 1 << 3;
const BTP_SPLIT_END: u16 = 1 << 5;
const BTP_INCOMPLETE_SPLIT: u16 = 1 << 7;
const P_NONE: u32 = 0;
const BTREE_MAGIC: u32 = 0x053162;

fn btOpaque(page: []u8) []u8 {
    return page[BLCKSZ - BT_OPAQUE_SIZE ..];
}
fn btSetOpaque(page: []u8, prev: u32, next: u32, level: u32, flags: u16) void {
    const op = btOpaque(page);
    wr32(op, 0, prev);
    wr32(op, 4, next);
    wr32(op, 8, level);
    wr16(op, 12, flags);
    wr16(op, 14, 0); // btpo_cycleid
}

/// _bt_restore_page: tuples are MAXALIGN-padded IndexTupleData blobs,
/// added in reverse so line pointers end up in record order. lp_len
/// includes the padding, exactly as PostgreSQL stores it here.
fn btRestorePage(page: []u8, data: []const u8) !void {
    var sizes: std.ArrayList(usize) = .empty;
    defer sizes.deinit(std.heap.page_allocator);
    var pos: usize = 0;
    while (pos < data.len) {
        if (pos + 8 > data.len) return RedoError.CorruptRecord;
        const itemsz = bufpage.maxAlign(indexTupleSize(data[pos..]));
        if (itemsz == 0 or pos + itemsz > data.len) return RedoError.CorruptRecord;
        try sizes.append(std.heap.page_allocator, itemsz);
        pos += itemsz;
    }
    var start: usize = 0;
    var starts: std.ArrayList(usize) = .empty;
    defer starts.deinit(std.heap.page_allocator);
    for (sizes.items) |sz| {
        try starts.append(std.heap.page_allocator, start);
        start += sz;
    }
    var i: usize = sizes.items.len;
    while (i > 0) {
        i -= 1;
        _ = bufpage.pageAddItem(page, data[starts.items[i]..][0..sizes.items[i]], @intCast(i + 1), true) catch
            return RedoError.CorruptRecord;
    }
}

// ---------------------------------------------------------------------------
// Recovery state and record dispatch
// ---------------------------------------------------------------------------

const Recovery = struct {
    alloc: Allocator,
    data_dir: []const u8,
    smgr: *smgr_mod.StorageManager,
    cache: *PageCache,
    clog: *clog_mod.Clog,
    ctl: *control.ControlFileData,
    /// Block ids whose page was restored from a full-page image (or
    /// already had pd_lsn >= record end) for the current record:
    /// record-specific redo for those blocks is skipped.
    done_blocks: [xlog.XLR_MAX_BLOCK_ID + 1]bool = @splat(false),
    max_xid_seen: xlog.TransactionId = 0,
    next_oid: xlog.Oid = 0,

    fn noteXid(self: *Recovery, xid: xlog.TransactionId) void {
        if (xid_mod.transactionIdIsNormal(xid) and
            (self.max_xid_seen == 0 or xid_mod.transactionIdFollows(xid, self.max_xid_seen)))
            self.max_xid_seen = xid;
    }
    fn noteOid(self: *Recovery, oid: xlog.Oid) void {
        if (oid >= self.next_oid) self.next_oid = oid + 1;
    }

    fn blockById(rec: *const xlog.Record, id: u8) ?*const xlog.ParsedBlock {
        for (rec.blocks) |*b| {
            if (b.id == id) return b;
        }
        return null;
    }

    /// XLogReadBufferForRedo reduced: load the block's page; apply its
    /// full-page image if present and not already applied. Returns the
    /// entry and whether record-specific redo is still needed.
    pub const RedoBuffer = struct { entry: *PageEntry, needs_redo: bool };

    fn readBufferForRedo(self: *Recovery, rec: *const xlog.Record, blk: *const xlog.ParsedBlock) !RedoBuffer {
        const entry = try self.cache.get(blk.locator, blk.fork, blk.block);
        if (bufpage.header(entry.page).pd_lsn >= rec.end_lsn and !blk.will_init) {
            self.done_blocks[blk.id] = true;
            return .{ .entry = entry, .needs_redo = false };
        }
        if (blk.image) |img| {
            @memcpy(entry.page, img);
            self.cache.markDirty(entry, rec.end_lsn);
            self.done_blocks[blk.id] = true;
            return .{ .entry = entry, .needs_redo = false };
        }
        return .{ .entry = entry, .needs_redo = true };
    }

    /// Pre-apply full-page images for every block reference, so
    /// handlers only reconstruct blocks without images. (PostgreSQL
    /// interleaves this per block; the end state is the same because
    /// images are post-modification snapshots.)
    fn applyImages(self: *Recovery, rec: *const xlog.Record) !void {
        self.done_blocks = @splat(false);
        for (rec.blocks) |*blk| {
            if (blk.image != null) {
                _ = try self.readBufferForRedo(rec, blk);
            }
        }
    }

    fn isDone(self: *Recovery, id: u8) bool {
        return id <= xlog.XLR_MAX_BLOCK_ID and self.done_blocks[id];
    }

    /// Clear visibility-map bits for a heap block (heap_xlog_vm_clear).
    /// VM fork page (visibilitymap.c, REL_19_0): bitmap at
    /// PageGetContents (offset MAXALIGN(SizeOfPageHeaderData)=24),
    /// MAPSIZE=8168 bytes, 2 bits per heap block, 32672 heap blocks
    /// per VM page. bits: 1 = all-visible, 2 = all-frozen.
    fn vmClear(self: *Recovery, rec: *const xlog.Record, heap_blk: *const xlog.ParsedBlock, vm_id: u8, bits: u8) !void {
        const vm_blk = blockById(rec, vm_id) orelse return;
        if (self.isDone(vm_id)) return;
        const r = try self.readBufferForRedo(rec, vm_blk);
        if (!r.needs_redo) return;
        const heap_block = heap_blk.block;
        const byte_off = 24 + (heap_block % 32672) / 4;
        const shift: u3 = @intCast((heap_block % 4) * 2);
        const mask: u8 = bits << shift;
        if (r.entry.page[byte_off] & mask != 0) {
            r.entry.page[byte_off] &= ~mask;
            self.cache.markDirty(r.entry, rec.end_lsn);
        }
    }

    fn vmSet(self: *Recovery, rec: *const xlog.Record, heap_block: u32, vm_id: u8, bits: u8) !void {
        const vm_blk = blockById(rec, vm_id) orelse return;
        if (self.isDone(vm_id)) return;
        const r = try self.readBufferForRedo(rec, vm_blk);
        if (!r.needs_redo) return;
        const byte_off = 24 + (heap_block % 32672) / 4;
        const shift: u3 = @intCast((heap_block % 4) * 2);
        r.entry.page[byte_off] |= bits << shift;
        self.cache.markDirty(r.entry, rec.end_lsn);
    }

    // -- RM_XLOG ------------------------------------------------------

    fn xlogRedo(self: *Recovery, rec: *const xlog.Record) !void {
        switch (rec.info & xlog.XLR_RMGR_INFO_MASK) {
            xlog.XLOG_CHECKPOINT_SHUTDOWN, xlog.XLOG_CHECKPOINT_ONLINE => {
                if (rec.main_data.len < @sizeOf(control.CheckPoint))
                    return RedoError.CorruptRecord;
                const ckpt = std.mem.bytesAsValue(control.CheckPoint, rec.main_data[0..@sizeOf(control.CheckPoint)]).*;
                self.ctl.check_point = rec.lsn;
                self.ctl.check_point_copy = ckpt;
                if (ckpt.next_oid > self.next_oid) self.next_oid = ckpt.next_oid;
            },
            xlog.XLOG_NEXTOID => {
                if (rec.main_data.len < 4) return RedoError.CorruptRecord;
                const next = rd32(rec.main_data, 0);
                if (next > self.next_oid) self.next_oid = next;
            },
            xlog.XLOG_FPW_CHANGE => {
                if (rec.main_data.len >= 1)
                    self.ctl.check_point_copy.full_page_writes = rec.main_data[0] != 0;
            },
            // NOOP, SWITCH, PARAMETER_CHANGE, END_OF_RECOVERY: nothing
            // to apply (the reader already follows segment switches).
            // FPI/FPI_FOR_HINT: block images already restored by
            // applyImages before dispatch (xlog_redo in PG).
            xlog.XLOG_NOOP, xlog.XLOG_SWITCH, xlog.XLOG_PARAMETER_CHANGE, xlog.XLOG_END_OF_RECOVERY, xlog.XLOG_FPI, xlog.XLOG_FPI_FOR_HINT => {},
            else => return RedoError.UnsupportedRedoRecord,
        }
    }

    // -- RM_XACT ------------------------------------------------------

    fn xactRedo(self: *Recovery, rec: *const xlog.Record) !void {
        switch (rec.info & xact_record.XLOG_XACT_OPMASK) {
            xact_record.XLOG_XACT_COMMIT, xact_record.XLOG_XACT_ABORT => {
                const committed = (rec.info & xact_record.XLOG_XACT_OPMASK) == xact_record.XLOG_XACT_COMMIT;
                const dec = xact_record.decodeCompletion(self.alloc, rec.info, rec.main_data) catch
                    return RedoError.CorruptRecord;
                defer dec.deinit(self.alloc);
                if (xid_mod.transactionIdIsNormal(rec.xid)) {
                    try self.clog.setTreeStatus(rec.xid, dec.subxacts, if (committed) .committed else .aborted, rec.end_lsn);
                }
                for (dec.subxacts) |sub| self.noteXid(sub);
                // Pending relation deletes carried by the commit record.
                for (dec.relfilelocators) |loc| {
                    const sloc = smgr_mod.RelFileLocator{
                        .spc_oid = loc.spc_oid,
                        .db_oid = loc.db_oid,
                        .rel_oid = loc.rel_number,
                    };
                    try self.cache.flushAll();
                    self.cache.dropRelation(sloc);
                    try self.smgr.unlinkAll(sloc);
                }
            },
            xact_record.XLOG_XACT_ASSIGNMENT => {
                if (rec.main_data.len < 8) return RedoError.CorruptRecord;
                const xtop = rd32(rec.main_data, 0);
                const nsub: usize = @intCast(rd32(rec.main_data, 4));
                try self.clog.extend(xtop);
                self.noteXid(xtop);
                var i: usize = 0;
                while (i < nsub and 8 + 4 * i + 4 <= rec.main_data.len) : (i += 1) {
                    const sub = rd32(rec.main_data, 8 + 4 * i);
                    try self.clog.extend(sub);
                    self.noteXid(sub);
                }
            },
            else => return RedoError.UnsupportedRedoRecord, // prepared xacts
        }
    }

    // -- RM_CLOG ------------------------------------------------------

    fn clogRedo(self: *Recovery, rec: *const xlog.Record) !void {
        switch (rec.info & xlog.XLR_RMGR_INFO_MASK) {
            clog_mod.CLOG_ZEROPAGE => {
                if (rec.main_data.len < 8) return RedoError.CorruptRecord;
                try self.clog.redoZeroPage(@bitCast(rd64(rec.main_data, 0)));
            },
            clog_mod.CLOG_TRUNCATE => {
                if (rec.main_data.len < @sizeOf(clog_mod.XlClogTruncate))
                    return RedoError.CorruptRecord;
                const tr = std.mem.bytesAsValue(clog_mod.XlClogTruncate, rec.main_data[0..@sizeOf(clog_mod.XlClogTruncate)]).*;
                try self.clog.redoTruncate(tr);
                if (tr.oldest_xact > self.ctl.check_point_copy.oldest_xid)
                    self.ctl.check_point_copy.oldest_xid = tr.oldest_xact;
            },
            else => return RedoError.UnsupportedRedoRecord,
        }
    }

    // -- RM_SMGR (catalog/storage_xlog.h) -----------------------------

    fn smgrRedo(self: *Recovery, rec: *const xlog.Record) !void {
        switch (rec.info & xlog.XLR_RMGR_INFO_MASK) {
            0x10 => { // XLOG_SMGR_CREATE: RelFileLocator + ForkNumber(int32)
                if (rec.main_data.len < 16) return RedoError.CorruptRecord;
                const loc = smgr_mod.RelFileLocator{
                    .spc_oid = rd32(rec.main_data, 0),
                    .db_oid = rd32(rec.main_data, 4),
                    .rel_oid = rd32(rec.main_data, 8),
                };
                const fork: smgr_mod.ForkNumber = @fromBackingInt(@intCast(@as(i32, @bitCast(rd32(rec.main_data, 12)))));
                try self.smgr.create(loc, fork, true);
                self.noteOid(loc.rel_oid);
            },
            0x20 => { // XLOG_SMGR_TRUNCATE: blkno, locator, flags
                if (rec.main_data.len < 20) return RedoError.CorruptRecord;
                const blkno = rd32(rec.main_data, 0);
                const loc = smgr_mod.RelFileLocator{
                    .spc_oid = rd32(rec.main_data, 4),
                    .db_oid = rd32(rec.main_data, 8),
                    .rel_oid = rd32(rec.main_data, 12),
                };
                const flags = rd32(rec.main_data, 16);
                try self.cache.flushAll();
                self.cache.dropRelation(loc);
                // Forcibly create, as smgr_redo does (relation may have
                // been dropped later in the WAL stream).
                try self.smgr.create(loc, .main, true);
                if (flags & 0x0001 != 0) // SMGR_TRUNCATE_HEAP
                    try self.smgr.truncate(loc, .main, blkno);
                if (flags & 0x0002 != 0 and self.smgr.exists(loc, .vm)) // VM
                    try self.smgr.truncate(loc, .vm, blkno / @as(u32, BLCKSZ * 4));
                if (flags & 0x0004 != 0 and self.smgr.exists(loc, .fsm)) // FSM
                    try self.smgr.truncate(loc, .fsm, fsmBlocksForHeapBlocks(blkno));
            },
            else => return RedoError.UnsupportedRedoRecord,
        }
    }

    // -- RM_DBASE (commands/dbcommands_xlog.h) ------------------------

    fn dbDirPath(self: *Recovery, buf: []u8, db_oid: u32) ![]const u8 {
        return std.fmt.bufPrint(buf, "{s}/base/{d}", .{ self.data_dir, db_oid });
    }

    fn dbaseRedo(self: *Recovery, rec: *const xlog.Record) !void {
        switch (rec.info & xlog.XLR_RMGR_INFO_MASK) {
            0x00 => { // CREATE_FILE_COPY: db, ts, src_db, src_ts
                if (rec.main_data.len < 16) return RedoError.CorruptRecord;
                const db_id = rd32(rec.main_data, 0);
                const src_db_id = rd32(rec.main_data, 8);
                self.noteOid(db_id);
                var dst_buf: [xlog.max_path_bytes]u8 = undefined;
                var src_buf: [xlog.max_path_bytes]u8 = undefined;
                const dst = try self.dbDirPath(&dst_buf, db_id);
                const src = try self.dbDirPath(&src_buf, src_db_id);
                try copyDir(self.alloc, src, dst);
            },
            0x10 => { // CREATE_WAL_LOG: db, ts; blocks logged separately
                if (rec.main_data.len < 8) return RedoError.CorruptRecord;
                const db_id = rd32(rec.main_data, 0);
                self.noteOid(db_id);
                var buf: [xlog.max_path_bytes]u8 = undefined;
                const dir = try self.dbDirPath(&buf, db_id);
                try xlog.makePath(dir);
            },
            0x20 => { // DROP: db_id, ntablespaces, tablespace_ids[]
                if (rec.main_data.len < 8) return RedoError.CorruptRecord;
                const db_id = rd32(rec.main_data, 0);
                try self.cache.flushAll();
                // Drop cached pages of this database.
                var keys: std.ArrayList(PageKey) = .empty;
                defer keys.deinit(self.alloc);
                var it = self.cache.entries.keyIterator();
                while (it.next()) |k| {
                    if (k.db_oid == db_id) try keys.append(self.alloc, k.*);
                }
                for (keys.items) |k| {
                    if (self.cache.entries.fetchRemove(k)) |kv| {
                        self.alloc.free(kv.value.page);
                        self.alloc.destroy(kv.value);
                    }
                }
                var buf: [xlog.max_path_bytes]u8 = undefined;
                const dir = try self.dbDirPath(&buf, db_id);
                try removeDirTree(self.alloc, dir);
            },
            else => return RedoError.UnsupportedRedoRecord,
        }
    }

    // -- RM_RELMAP ------------------------------------------------------

    fn relmapRedo(self: *Recovery, rec: *const xlog.Record) !void {
        if ((rec.info & xlog.XLR_RMGR_INFO_MASK) != 0) // XLOG_RELMAP_UPDATE
            return RedoError.UnsupportedRedoRecord;
        if (rec.main_data.len < 12) return RedoError.CorruptRecord;
        const dbid = rd32(rec.main_data, 0);
        const nbytes: usize = @intCast(rd32(rec.main_data, 8));
        if (rec.main_data.len < 12 + nbytes) return RedoError.CorruptRecord;
        var path_buf: [xlog.max_path_bytes]u8 = undefined;
        const path = if (dbid == 0)
            try std.fmt.bufPrint(&path_buf, "{s}/global/pg_filenode.map", .{self.data_dir})
        else
            try std.fmt.bufPrint(&path_buf, "{s}/base/{d}/pg_filenode.map", .{ self.data_dir, dbid });
        var dir_buf: [xlog.max_path_bytes]u8 = undefined;
        const dir = if (dbid == 0)
            try std.fmt.bufPrint(&dir_buf, "{s}/global", .{self.data_dir})
        else
            try std.fmt.bufPrint(&dir_buf, "{s}/base/{d}", .{ self.data_dir, dbid });
        try xlog.makePath(dir);
        const file = try xlog.openPath(path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true });
        defer xlog.closeFd(file);
        try xlog.pwriteAll(file, rec.main_data[12..][0..nbytes], 0);
        _ = linux.fsync(file);
    }
};

/// FSM fork blocks needed to cover heap_blocks heap blocks:
/// one FSM leaf page covers BLCKSZ heap blocks; upper levels add a
/// small overhead (freespace.c FSM tree). Approximation used only for
/// truncate: never shrink the FSM below what the tree needs.
fn fsmBlocksForHeapBlocks(heap_blocks: u32) u32 {
    if (heap_blocks == 0) return 0;
    var blocks: u32 = (heap_blocks + @as(u32, BLCKSZ) - 1) / @as(u32, BLCKSZ);
    var level = blocks;
    while (level > 1) {
        level = (level + @as(u32, BLCKSZ) - 1) / @as(u32, BLCKSZ);
        blocks += level;
    }
    return blocks;
}

fn listDirNames(alloc: Allocator, dir: []const u8) ![][]u8 {
    var names: std.ArrayList([]u8) = .empty;
    errdefer {
        for (names.items) |n| alloc.free(n);
        names.deinit(alloc);
    }
    const dir_fd = try xlog.openPath(dir, .{ .ACCMODE = .RDONLY, .DIRECTORY = true });
    defer xlog.closeFd(dir_fd);
    var dent_buf: [8192]u8 align(8) = undefined;
    while (true) {
        const rc = linux.getdents64(dir_fd, &dent_buf, dent_buf.len);
        if (linux.errno(rc) != .SUCCESS) return error.IoError;
        if (rc == 0) break;
        var off: usize = 0;
        while (off < rc) {
            const reclen = rd16(&dent_buf, off + 16);
            const name = std.mem.sliceTo(dent_buf[off + 19 ..], 0);
            off += reclen;
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) continue;
            try names.append(alloc, try alloc.dupe(u8, name));
        }
    }
    return names.toOwnedSlice(alloc);
}

fn copyDir(alloc: Allocator, src: []const u8, dst: []const u8) !void {
    try xlog.makePath(dst);
    const names = listDirNames(alloc, src) catch |err| switch (err) {
        error.FileNotFound => return, // template gone; later records recreate
        else => return err,
    };
    defer {
        for (names) |n| alloc.free(n);
        alloc.free(names);
    }
    for (names) |name| {
        var src_buf: [xlog.max_path_bytes]u8 = undefined;
        var dst_buf: [xlog.max_path_bytes]u8 = undefined;
        const src_path = try std.fmt.bufPrint(&src_buf, "{s}/{s}", .{ src, name });
        const dst_path = try std.fmt.bufPrint(&dst_buf, "{s}/{s}", .{ dst, name });
        const in = xlog.openPath(src_path, .{ .ACCMODE = .RDONLY }) catch continue;
        defer xlog.closeFd(in);
        const out = try xlog.openPath(dst_path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true });
        defer xlog.closeFd(out);
        var buf: [65536]u8 = undefined;
        var offset: u64 = 0;
        while (true) {
            const n = try xlog.preadAll(in, &buf, offset);
            if (n == 0) break;
            try xlog.pwriteAll(out, buf[0..n], offset);
            offset += n;
            if (n < buf.len) break;
        }
        _ = linux.fsync(out);
    }
    xlog.fsyncDir(dst) catch {};
}

fn removeDirTree(alloc: Allocator, dir: []const u8) !void {
    const names = listDirNames(alloc, dir) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer {
        for (names) |n| alloc.free(n);
        alloc.free(names);
    }
    for (names) |name| {
        var path_buf: [xlog.max_path_bytes]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buf, "{s}/{s}", .{ dir, name });
        const path_z = std.posix.toPosixPath(path) catch continue;
        _ = linux.unlink(&path_z);
    }
    const dir_z = std.posix.toPosixPath(dir) catch return;
    _ = linux.rmdir(&dir_z);
}

// ---------------------------------------------------------------------------
// RM_HEAP / RM_HEAP2 (heapam_xlog.h; semantics from heapam_xlog.c)
// ---------------------------------------------------------------------------

const XLOG_HEAP_INIT_PAGE: u8 = 0x80;
const XLH_INSERT_ALL_VISIBLE_CLEARED: u8 = 1 << 0;
const XLH_INSERT_ALL_FROZEN_SET: u8 = 1 << 5;
const XLH_UPDATE_OLD_ALL_VISIBLE_CLEARED: u8 = 1 << 0;
const XLH_UPDATE_NEW_ALL_VISIBLE_CLEARED: u8 = 1 << 1;
const XLH_UPDATE_PREFIX_FROM_OLD: u8 = 1 << 5;
const XLH_UPDATE_SUFFIX_FROM_OLD: u8 = 1 << 6;
const XLH_DELETE_ALL_VISIBLE_CLEARED: u8 = 1 << 0;
const XLH_DELETE_IS_SUPER: u8 = 1 << 3;
const XLH_DELETE_IS_PARTITION_MOVE: u8 = 1 << 4;
const XLH_LOCK_ALL_FROZEN_CLEARED: u8 = 0x01;
const VM_ALL_VISIBLE: u8 = 1;
const VM_ALL_FROZEN: u8 = 2;
const VM_VALID_BITS: u8 = VM_ALL_VISIBLE | VM_ALL_FROZEN;

/// Reconstruct a heap tuple from xl_heap_header + logged data (the
/// bytes after SizeofHeapTupleHeader). Caller frees.
fn reconstructTuple(
    alloc: Allocator,
    xlhdr_and_data: []const u8,
    xmin: xlog.TransactionId,
    xmax: xlog.TransactionId,
    ctid_block: u32,
    ctid_off: u16,
) ![]u8 {
    if (xlhdr_and_data.len <= SizeOfHeapHeader) return RedoError.CorruptRecord;
    const data = xlhdr_and_data[SizeOfHeapHeader..];
    const tuple = try alloc.alloc(u8, SizeofHeapTupleHeader + data.len);
    @memset(tuple[0..SizeofHeapTupleHeader], 0);
    @memcpy(tuple[SizeofHeapTupleHeader..], data);
    wr32(tuple, T_XMIN, xmin);
    wr32(tuple, T_XMAX, xmax);
    wr32(tuple, T_CID, 0); // FirstCommandId
    wr32(tuple, T_CTID_BLK, ctid_block);
    wr16(tuple, T_CTID_OFF, ctid_off);
    wr16(tuple, T_INFOMASK2, rd16(xlhdr_and_data, 0));
    wr16(tuple, T_INFOMASK, rd16(xlhdr_and_data, 2));
    tuple[T_HOFF] = xlhdr_and_data[4];
    return tuple;
}

fn heapInsertRedo(self: *Recovery, rec: *const xlog.Record) !void {
    // xl_heap_insert: offnum u16, flags u8
    if (rec.main_data.len < 3) return RedoError.CorruptRecord;
    const offnum = rd16(rec.main_data, 0);
    const flags = rec.main_data[2];
    const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    if (flags & XLH_INSERT_ALL_VISIBLE_CLEARED != 0)
        try self.vmClear(rec, blk, 1, VM_VALID_BITS);
    if (self.isDone(0)) return;
    const r = try self.readBufferForRedo(rec, blk);
    if (!r.needs_redo) return;
    if (rec.info & XLOG_HEAP_INIT_PAGE != 0)
        bufpage.pageInit(r.entry.page, 0);
    if (bufpage.pageGetMaxOffsetNumber(r.entry.page) + 1 < offnum)
        return RedoError.CorruptRecord;
    const tuple = try reconstructTuple(self.alloc, blk.data, rec.xid, 0, blk.block, offnum);
    defer self.alloc.free(tuple);
    _ = bufpage.pageAddItem(r.entry.page, tuple, offnum, true) catch
        return RedoError.CorruptRecord;
    if (xid_mod.transactionIdIsNormal(rec.xid) and
        rd16(tuple, T_INFOMASK) & HEAP_XMIN_FROZEN != HEAP_XMIN_FROZEN)
        pageSetPrunable(r.entry.page, rec.xid);
    if (flags & XLH_INSERT_ALL_VISIBLE_CLEARED != 0)
        bufpage.header(r.entry.page).pd_flags &= ~bufpage.PD_ALL_VISIBLE;
    self.cache.markDirty(r.entry, rec.end_lsn);
}

fn heapMultiInsertRedo(self: *Recovery, rec: *const xlog.Record) !void {
    // xl_heap_multi_insert: flags u8, ntuples u16, offsets[] (omitted
    // when INIT_PAGE; tuples then land at 1..ntuples)
    if (rec.main_data.len < 3) return RedoError.CorruptRecord;
    const flags = rec.main_data[0];
    const ntuples = rd16(rec.main_data, 1);
    const is_init = rec.info & XLOG_HEAP_INIT_PAGE != 0;
    const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    if (flags & XLH_INSERT_ALL_VISIBLE_CLEARED != 0)
        try self.vmClear(rec, blk, 1, VM_VALID_BITS);
    if (self.isDone(0)) {
        // FPI applied; VM all-frozen bookkeeping below still applies.
    } else {
        const r = try self.readBufferForRedo(rec, blk);
        if (r.needs_redo) {
            if (is_init) bufpage.pageInit(r.entry.page, 0);
            var pos: usize = 0; // cursor in blk.data, SHORTALIGNed entries
            var i: u16 = 0;
            while (i < ntuples) : (i += 1) {
                const offnum: u16 = if (is_init) i + 1 else blk_off: {
                    if (rec.main_data.len < 3 + 2 * (@as(usize, i) + 1))
                        return RedoError.CorruptRecord;
                    break :blk_off rd16(rec.main_data, 3 + 2 * i);
                };
                pos = (pos + 1) & ~@as(usize, 1); // SHORTALIGN
                // xl_multi_insert_tuple: datalen u16, infomask2, infomask, hoff
                if (pos + 7 > blk.data.len) return RedoError.CorruptRecord;
                const datalen = rd16(blk.data, pos);
                if (pos + 7 + datalen > blk.data.len) return RedoError.CorruptRecord;
                // Reuse reconstructTuple via a synthetic xl_heap_header.
                var synth: [SizeOfHeapHeader]u8 = undefined;
                @memcpy(synth[0..2], blk.data[pos + 2 ..][0..2]);
                @memcpy(synth[2..4], blk.data[pos + 4 ..][0..2]);
                synth[4] = blk.data[pos + 6];
                const tuple = try self.alloc.alloc(u8, SizeofHeapTupleHeader + datalen);
                defer self.alloc.free(tuple);
                @memset(tuple[0..SizeofHeapTupleHeader], 0);
                @memcpy(tuple[SizeofHeapTupleHeader..], blk.data[pos + 7 ..][0..datalen]);
                wr32(tuple, T_XMIN, rec.xid);
                wr32(tuple, T_CTID_BLK, blk.block);
                wr16(tuple, T_CTID_OFF, offnum);
                wr16(tuple, T_INFOMASK2, rd16(&synth, 0));
                wr16(tuple, T_INFOMASK, rd16(&synth, 2));
                tuple[T_HOFF] = synth[4];
                if (bufpage.pageGetMaxOffsetNumber(r.entry.page) + 1 < offnum)
                    return RedoError.CorruptRecord;
                _ = bufpage.pageAddItem(r.entry.page, tuple, offnum, true) catch
                    return RedoError.CorruptRecord;
                pos += 7 + datalen;
            }
            if (flags & XLH_INSERT_ALL_VISIBLE_CLEARED != 0)
                bufpage.header(r.entry.page).pd_flags &= ~bufpage.PD_ALL_VISIBLE;
            if (flags & XLH_INSERT_ALL_FROZEN_SET != 0)
                bufpage.header(r.entry.page).pd_flags |= bufpage.PD_ALL_VISIBLE;
            self.cache.markDirty(r.entry, rec.end_lsn);
        }
    }
    if (flags & XLH_INSERT_ALL_FROZEN_SET != 0)
        try self.vmSet(rec, blk.block, 1, VM_VALID_BITS);
}

/// Shared delete/lock/lock-updated tuple marking. `kind` selects the
/// ctid/hot-updated handling of heapam_xlog.c.
fn heapMarkTuple(
    self: *Recovery,
    rec: *const xlog.Record,
    xmax: xlog.TransactionId,
    offnum: u16,
    infobits: u8,
    flags: u8,
    kind: enum { delete, lock },
) !void {
    const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    if (kind == .delete and flags & XLH_DELETE_ALL_VISIBLE_CLEARED != 0)
        try self.vmClear(rec, blk, 1, VM_VALID_BITS);
    if (kind == .lock and flags & XLH_LOCK_ALL_FROZEN_CLEARED != 0)
        try self.vmClear(rec, blk, 1, VM_ALL_FROZEN);
    if (self.isDone(0)) return;
    const r = try self.readBufferForRedo(rec, blk);
    if (!r.needs_redo) return;
    if (offnum < 1 or offnum > bufpage.pageGetMaxOffsetNumber(r.entry.page))
        return RedoError.CorruptRecord;
    const id = bufpage.pageGetItemId(r.entry.page, offnum);
    if (id.lp_flags != bufpage.LP_NORMAL) return RedoError.CorruptRecord;
    const tuple = r.entry.page[id.lp_off .. id.lp_off + id.lp_len];
    wr16(tuple, T_INFOMASK, rd16(tuple, T_INFOMASK) & ~(HEAP_XMAX_BITS | HEAP_MOVED));
    wr16(tuple, T_INFOMASK2, rd16(tuple, T_INFOMASK2) & ~HEAP_KEYS_UPDATED);
    if (kind == .delete)
        wr16(tuple, T_INFOMASK2, rd16(tuple, T_INFOMASK2) & ~HEAP_HOT_UPDATED);
    fixInfomaskFromInfobits(infobits, tuple);
    if (kind == .delete and flags & XLH_DELETE_IS_SUPER != 0) {
        wr32(tuple, T_XMIN, 0);
    } else {
        wr32(tuple, T_XMAX, xmax);
    }
    wr32(tuple, T_CID, 0); // cmax = FirstCommandId
    switch (kind) {
        .delete => {
            pageSetPrunable(r.entry.page, rec.xid);
            if (flags & XLH_DELETE_ALL_VISIBLE_CLEARED != 0)
                bufpage.header(r.entry.page).pd_flags &= ~bufpage.PD_ALL_VISIBLE;
            if (flags & XLH_DELETE_IS_PARTITION_MOVE == 0) {
                wr32(tuple, T_CTID_BLK, blk.block);
                wr16(tuple, T_CTID_OFF, offnum);
            }
        },
        .lock => {
            const infomask = rd16(tuple, T_INFOMASK);
            const locked_only = infomask & HEAP_XMAX_LOCK_ONLY != 0 or
                (infomask & (HEAP_XMAX_IS_MULTI | HEAP_XMAX_EXCL_LOCK | HEAP_XMAX_KEYSHR_LOCK)) == HEAP_XMAX_EXCL_LOCK;
            if (locked_only) {
                wr16(tuple, T_INFOMASK2, rd16(tuple, T_INFOMASK2) & ~HEAP_HOT_UPDATED);
                wr32(tuple, T_CTID_BLK, blk.block);
                wr16(tuple, T_CTID_OFF, offnum);
            }
        },
    }
    self.cache.markDirty(r.entry, rec.end_lsn);
}

fn heapUpdateRedo(self: *Recovery, rec: *const xlog.Record, hot: bool) !void {
    // xl_heap_update: old_xmax u32, old_offnum u16, old_infobits u8,
    // flags u8, new_xmax u32, new_offnum u16  (14 bytes)
    if (rec.main_data.len < 14) return RedoError.CorruptRecord;
    const old_xmax = rd32(rec.main_data, 0);
    const old_offnum = rd16(rec.main_data, 4);
    const old_infobits = rec.main_data[6];
    const flags = rec.main_data[7];
    const new_xmax = rd32(rec.main_data, 8);
    const new_offnum = rd16(rec.main_data, 12);
    const new_blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    const old_blk = Recovery.blockById(rec, 1) orelse new_blk;
    const same_page = old_blk.block == new_blk.block and
        old_blk.locator.rel_number == new_blk.locator.rel_number;

    if (flags & XLH_UPDATE_NEW_ALL_VISIBLE_CLEARED != 0)
        try self.vmClear(rec, new_blk, 2, VM_VALID_BITS);
    if (flags & XLH_UPDATE_OLD_ALL_VISIBLE_CLEARED != 0) {
        if (Recovery.blockById(rec, 3) != null)
            try self.vmClear(rec, old_blk, 3, VM_VALID_BITS)
        else if (Recovery.blockById(rec, 2) != null)
            // Both heap pages share one VM page (block 2 covers both).
            try self.vmClear(rec, old_blk, 2, VM_VALID_BITS);
    }

    // Old tuple version. Keep a copy: prefix/suffix reconstruction and
    // same-page pageAddItem may move/replace page contents.
    var old_tuple_copy: ?[]u8 = null;
    defer if (old_tuple_copy) |t| self.alloc.free(t);
    if (!self.isDone(old_blk.id)) {
        const r = try self.readBufferForRedo(rec, old_blk);
        if (r.needs_redo) {
            if (old_offnum < 1 or old_offnum > bufpage.pageGetMaxOffsetNumber(r.entry.page))
                return RedoError.CorruptRecord;
            const id = bufpage.pageGetItemId(r.entry.page, old_offnum);
            if (id.lp_flags != bufpage.LP_NORMAL) return RedoError.CorruptRecord;
            const tuple = r.entry.page[id.lp_off .. id.lp_off + id.lp_len];
            old_tuple_copy = try self.alloc.dupe(u8, tuple);
            wr16(tuple, T_INFOMASK, rd16(tuple, T_INFOMASK) & ~(HEAP_XMAX_BITS | HEAP_MOVED));
            wr16(tuple, T_INFOMASK2, rd16(tuple, T_INFOMASK2) & ~HEAP_KEYS_UPDATED);
            if (hot) {
                wr16(tuple, T_INFOMASK2, rd16(tuple, T_INFOMASK2) | HEAP_HOT_UPDATED);
            } else {
                wr16(tuple, T_INFOMASK2, rd16(tuple, T_INFOMASK2) & ~HEAP_HOT_UPDATED);
            }
            fixInfomaskFromInfobits(old_infobits, tuple);
            wr32(tuple, T_XMAX, old_xmax);
            wr32(tuple, T_CID, 0);
            wr32(tuple, T_CTID_BLK, new_blk.block);
            wr16(tuple, T_CTID_OFF, new_offnum);
            pageSetPrunable(r.entry.page, rec.xid);
            if (flags & XLH_UPDATE_OLD_ALL_VISIBLE_CLEARED != 0)
                bufpage.header(r.entry.page).pd_flags &= ~bufpage.PD_ALL_VISIBLE;
            self.cache.markDirty(r.entry, rec.end_lsn);
        }
    }
    if (old_tuple_copy == null and (flags & (XLH_UPDATE_PREFIX_FROM_OLD | XLH_UPDATE_SUFFIX_FROM_OLD)) != 0) {
        // Old page already applied (FPI/newer pd_lsn) but prefix/suffix
        // still needed: read the old tuple without modifying it.
        const entry = try self.cache.get(old_blk.locator, old_blk.fork, old_blk.block);
        if (old_offnum >= 1 and old_offnum <= bufpage.pageGetMaxOffsetNumber(entry.page)) {
            const id = bufpage.pageGetItemId(entry.page, old_offnum);
            if (id.lp_flags == bufpage.LP_NORMAL)
                old_tuple_copy = try self.alloc.dupe(u8, entry.page[id.lp_off .. id.lp_off + id.lp_len]);
        }
    }

    // New tuple version. On the same page as the old tuple, pd_lsn
    // was already stamped with this record's end above, so bypass
    // the already-applied check (PostgreSQL reuses the same buffer
    // and action for both halves).
    if (self.isDone(0)) return;
    const r: Recovery.RedoBuffer = if (same_page)
        .{ .entry = try self.cache.get(new_blk.locator, new_blk.fork, new_blk.block), .needs_redo = true }
    else
        try self.readBufferForRedo(rec, new_blk);
    if (!r.needs_redo) return;
    if (!same_page and rec.info & XLOG_HEAP_INIT_PAGE != 0)
        bufpage.pageInit(r.entry.page, 0);
    if (bufpage.pageGetMaxOffsetNumber(r.entry.page) + 1 < new_offnum)
        return RedoError.CorruptRecord;

    var data = new_blk.data;
    var prefixlen: usize = 0;
    var suffixlen: usize = 0;
    if (flags & XLH_UPDATE_PREFIX_FROM_OLD != 0) {
        if (data.len < 2) return RedoError.CorruptRecord;
        prefixlen = rd16(data, 0);
        data = data[2..];
    }
    if (flags & XLH_UPDATE_SUFFIX_FROM_OLD != 0) {
        if (data.len < 2) return RedoError.CorruptRecord;
        suffixlen = rd16(data, 0);
        data = data[2..];
    }
    if (data.len <= SizeOfHeapHeader) return RedoError.CorruptRecord;
    const hoff = data[4];
    const logged = data[SizeOfHeapHeader..]; // bitmap/padding + middle data
    const bitmap_len = hoff - SizeofHeapTupleHeader;
    if (logged.len < bitmap_len) return RedoError.CorruptRecord;
    const old_tuple = old_tuple_copy orelse &[_]u8{};
    if ((prefixlen > 0 or suffixlen > 0) and old_tuple.len == 0)
        return RedoError.CorruptRecord;
    const tuple_len = SizeofHeapTupleHeader + logged.len + prefixlen + suffixlen;
    const tuple = try self.alloc.alloc(u8, tuple_len);
    defer self.alloc.free(tuple);
    @memset(tuple[0..SizeofHeapTupleHeader], 0);
    var pos: usize = SizeofHeapTupleHeader;
    if (prefixlen > 0) {
        @memcpy(tuple[pos..][0..bitmap_len], logged[0..bitmap_len]);
        pos += bitmap_len;
        const old_hoff = old_tuple[T_HOFF];
        @memcpy(tuple[pos..][0..prefixlen], old_tuple[old_hoff..][0..prefixlen]);
        pos += prefixlen;
        @memcpy(tuple[pos..][0 .. logged.len - bitmap_len], logged[bitmap_len..]);
        pos += logged.len - bitmap_len;
    } else {
        @memcpy(tuple[pos..][0..logged.len], logged);
        pos += logged.len;
    }
    if (suffixlen > 0) {
        @memcpy(tuple[pos..][0..suffixlen], old_tuple[old_tuple.len - suffixlen ..]);
        pos += suffixlen;
    }
    std.debug.assert(pos == tuple_len);
    wr32(tuple, T_XMIN, rec.xid);
    wr32(tuple, T_XMAX, new_xmax);
    wr32(tuple, T_CTID_BLK, new_blk.block);
    wr16(tuple, T_CTID_OFF, new_offnum);
    wr16(tuple, T_INFOMASK2, rd16(data, 0));
    wr16(tuple, T_INFOMASK, rd16(data, 2));
    tuple[T_HOFF] = hoff;
    _ = bufpage.pageAddItem(r.entry.page, tuple, new_offnum, true) catch
        return RedoError.CorruptRecord;
    if (flags & XLH_UPDATE_NEW_ALL_VISIBLE_CLEARED != 0)
        bufpage.header(r.entry.page).pd_flags &= ~bufpage.PD_ALL_VISIBLE;
    pageSetPrunable(r.entry.page, rec.xid);
    self.cache.markDirty(r.entry, rec.end_lsn);
}

fn heapTruncateRedo(self: *Recovery, rec: *const xlog.Record) !void {
    // xl_heap_truncate: dbId u32, nrelids u32, flags u8, relids[]
    // (then sequence relids if XLH_TRUNCATE_RESTART_SEQS; those are
    // reset via catalog updates in PostgreSQL, not file truncation).
    if (rec.main_data.len < 9) return RedoError.CorruptRecord;
    const db_id = rd32(rec.main_data, 0);
    const nrelids = rd32(rec.main_data, 4);
    try self.cache.flushAll();
    var i: u32 = 0;
    while (i < nrelids) : (i += 1) {
        if (rec.main_data.len < 9 + 4 * (i + 1)) return RedoError.CorruptRecord;
        const relid = rd32(rec.main_data, 9 + 4 * i);
        // NOTE: relids are relation OIDs; simplepg assumes
        // relfilenumber == OID for truncated relations until the
        // relmapper/catalog integration provides the mapping.
        const loc = smgr_mod.RelFileLocator{ .db_oid = db_id, .rel_oid = relid };
        self.cache.dropRelation(loc);
        try self.smgr.create(loc, .main, true);
        try self.smgr.truncate(loc, .main, 0);
        if (self.smgr.exists(loc, .vm)) try self.smgr.truncate(loc, .vm, 0);
        if (self.smgr.exists(loc, .fsm)) try self.smgr.truncate(loc, .fsm, 0);
    }
}

fn heapPruneRedo(self: *Recovery, rec: *const xlog.Record) !void {
    // xl_heap_prune: flags u16 (+ conflict horizon xid if flagged).
    // Block 0 data: freeze plans, redirected, dead, unused sub-records
    // in flag order, then freeze offsets (heapam_xlog.h).
    if (rec.main_data.len < 2) return RedoError.CorruptRecord;
    const flags = rd16(rec.main_data, 0);
    const XLHP_HAS_FREEZE_PLANS: u16 = 1 << 4;
    const XLHP_HAS_REDIRECTIONS: u16 = 1 << 5;
    const XLHP_HAS_DEAD_ITEMS: u16 = 1 << 6;
    const XLHP_HAS_NOW_UNUSED_ITEMS: u16 = 1 << 7;
    const XLHP_VM_ALL_VISIBLE: u16 = 1 << 8;
    const XLHP_VM_ALL_FROZEN: u16 = 1 << 9;
    const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;

    if (!self.isDone(0)) {
        const r = try self.readBufferForRedo(rec, blk);
        if (r.needs_redo) {
            const page = r.entry.page;
            var data = blk.data;
            // Freeze plans first; offsets are at the very end.
            const Plan = struct { xmax: u32, infomask2: u16, infomask: u16, frzflags: u8, ntuples: u16 };
            var plans: std.ArrayList(Plan) = .empty;
            defer plans.deinit(self.alloc);
            if (flags & XLHP_HAS_FREEZE_PLANS != 0) {
                if (data.len < 4) return RedoError.CorruptRecord;
                const nplans = rd16(data, 0);
                data = data[4..]; // nplans + 2 pad bytes (alignment)
                var i: u16 = 0;
                while (i < nplans) : (i += 1) {
                    // xlhp_freeze_plan: xmax, infomask2, infomask,
                    // frzflags, pad, ntuples (12 bytes)
                    if (data.len < 12) return RedoError.CorruptRecord;
                    try plans.append(self.alloc, .{
                        .xmax = rd32(data, 0),
                        .infomask2 = rd16(data, 4),
                        .infomask = rd16(data, 6),
                        .frzflags = data[8],
                        .ntuples = rd16(data, 10),
                    });
                    data = data[12..];
                }
            }
            const readItems = struct {
                fn f(data_ptr: *[]const u8, count_mul: usize) ![]const u8 {
                    if (data_ptr.len < 2) return RedoError.CorruptRecord;
                    const n = rd16(data_ptr.*, 0);
                    const bytes = 2 * count_mul * n;
                    if (data_ptr.len < 2 + bytes) return RedoError.CorruptRecord;
                    const items = data_ptr.*[2..][0..bytes];
                    data_ptr.* = data_ptr.*[2 + bytes ..];
                    return items;
                }
            }.f;
            if (flags & XLHP_HAS_REDIRECTIONS != 0) {
                const items = try readItems(&data, 2);
                var i: usize = 0;
                while (i + 4 <= items.len) : (i += 4) {
                    const from = rd16(items, i);
                    const to = rd16(items, i + 2);
                    if (from >= 1 and from <= bufpage.pageGetMaxOffsetNumber(page)) {
                        bufpage.pageGetItemId(page, from).* = .{
                            .lp_off = @intCast(to),
                            .lp_flags = bufpage.LP_REDIRECT,
                            .lp_len = 0,
                        };
                    }
                }
            }
            if (flags & XLHP_HAS_DEAD_ITEMS != 0) {
                const items = try readItems(&data, 1);
                var i: usize = 0;
                while (i + 2 <= items.len) : (i += 2) {
                    const off = rd16(items, i);
                    if (off >= 1 and off <= bufpage.pageGetMaxOffsetNumber(page))
                        bufpage.pageGetItemId(page, off).lp_flags = bufpage.LP_DEAD;
                }
            }
            if (flags & XLHP_HAS_NOW_UNUSED_ITEMS != 0) {
                const items = try readItems(&data, 1);
                var i: usize = 0;
                while (i + 2 <= items.len) : (i += 2) {
                    const off = rd16(items, i);
                    if (off >= 1 and off <= bufpage.pageGetMaxOffsetNumber(page)) {
                        bufpage.pageGetItemId(page, off).* = .{
                            .lp_off = 0,
                            .lp_flags = bufpage.LP_UNUSED,
                            .lp_len = 0,
                        };
                        bufpage.header(page).pd_flags |= bufpage.PD_HAS_FREE_LINES;
                    }
                }
            }
            // Freeze offsets follow all sub-records.
            for (plans.items) |plan| {
                var i: u16 = 0;
                while (i < plan.ntuples) : (i += 1) {
                    if (data.len < 2) return RedoError.CorruptRecord;
                    const off = rd16(data, 0);
                    data = data[2..];
                    if (off < 1 or off > bufpage.pageGetMaxOffsetNumber(page)) continue;
                    const id = bufpage.pageGetItemId(page, off);
                    if (id.lp_flags != bufpage.LP_NORMAL) continue;
                    const tuple = page[id.lp_off .. id.lp_off + id.lp_len];
                    wr16(tuple, T_INFOMASK, plan.infomask);
                    wr16(tuple, T_INFOMASK2, plan.infomask2);
                    if (plan.frzflags & 0x02 != 0) // XLH_FREEZE_XVAC
                        wr32(tuple, T_XMAX, plan.xmax);
                    if (plan.frzflags & 0x04 != 0) // XLH_INVALID_XVAC
                        wr32(tuple, T_XMAX, 0);
                }
            }
            try pageRepairFragmentation(self.alloc, page);
            self.cache.markDirty(r.entry, rec.end_lsn);
        }
    }
    // VM bits set by vacuum scan/cleanup (block 1 is the VM page).
    var vm_bits: u8 = 0;
    if (flags & XLHP_VM_ALL_VISIBLE != 0) vm_bits |= VM_ALL_VISIBLE;
    if (flags & XLHP_VM_ALL_FROZEN != 0) vm_bits |= VM_ALL_FROZEN;
    if (vm_bits != 0) try self.vmSet(rec, blk.block, 1, vm_bits);
}

fn heapRedo(self: *Recovery, rec: *const xlog.Record) !void {
    switch (rec.info & 0x70) { // XLOG_HEAP_OPMASK
        0x00 => try heapInsertRedo(self, rec),
        0x10 => { // DELETE: xmax, offnum, infobits, flags (8 bytes)
            if (rec.main_data.len < 8) return RedoError.CorruptRecord;
            try heapMarkTuple(self, rec, rd32(rec.main_data, 0), rd16(rec.main_data, 4), rec.main_data[6], rec.main_data[7], .delete);
        },
        0x20 => try heapUpdateRedo(self, rec, false),
        0x30 => try heapTruncateRedo(self, rec),
        0x40 => try heapUpdateRedo(self, rec, true),
        0x50 => { // CONFIRM: offnum; ctid reset to self
            if (rec.main_data.len < 2) return RedoError.CorruptRecord;
            const offnum = rd16(rec.main_data, 0);
            const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
            if (!self.isDone(0)) {
                const r = try self.readBufferForRedo(rec, blk);
                if (r.needs_redo) {
                    if (offnum < 1 or offnum > bufpage.pageGetMaxOffsetNumber(r.entry.page))
                        return RedoError.CorruptRecord;
                    const id = bufpage.pageGetItemId(r.entry.page, offnum);
                    if (id.lp_flags != bufpage.LP_NORMAL) return RedoError.CorruptRecord;
                    const tuple = r.entry.page[id.lp_off .. id.lp_off + id.lp_len];
                    wr32(tuple, T_CTID_BLK, blk.block);
                    wr16(tuple, T_CTID_OFF, offnum);
                    self.cache.markDirty(r.entry, rec.end_lsn);
                }
            }
        },
        0x60 => { // LOCK: xmax, offnum, infobits, flags
            if (rec.main_data.len < 8) return RedoError.CorruptRecord;
            try heapMarkTuple(self, rec, rd32(rec.main_data, 0), rd16(rec.main_data, 4), rec.main_data[6], rec.main_data[7], .lock);
        },
        0x70 => { // INPLACE: offnum in main; block data = new tuple
            if (rec.main_data.len < 2) return RedoError.CorruptRecord;
            const offnum = rd16(rec.main_data, 0);
            const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
            if (!self.isDone(0)) {
                const r = try self.readBufferForRedo(rec, blk);
                if (r.needs_redo) {
                    if (offnum < 1 or offnum > bufpage.pageGetMaxOffsetNumber(r.entry.page))
                        return RedoError.CorruptRecord;
                    const id = bufpage.pageGetItemId(r.entry.page, offnum);
                    if (id.lp_flags != bufpage.LP_NORMAL or blk.data.len != id.lp_len)
                        return RedoError.CorruptRecord;
                    @memcpy(r.entry.page[id.lp_off..][0..id.lp_len], blk.data);
                    self.cache.markDirty(r.entry, rec.end_lsn);
                }
            }
        },
        else => unreachable,
    }
}

fn heap2Redo(self: *Recovery, rec: *const xlog.Record) !void {
    switch (rec.info & 0x70) {
        0x10, 0x20, 0x30 => try heapPruneRedo(self, rec),
        0x50 => try heapMultiInsertRedo(self, rec),
        0x60 => { // LOCK_UPDATED: same layout as LOCK
            if (rec.main_data.len < 8) return RedoError.CorruptRecord;
            try heapMarkTuple(self, rec, rd32(rec.main_data, 0), rd16(rec.main_data, 4), rec.main_data[6], rec.main_data[7], .lock);
        },
        0x70 => {}, // NEW_CID: in-memory combo CID only; no redo
        else => return RedoError.UnsupportedRedoRecord, // REWRITE
    }
}

// ---------------------------------------------------------------------------
// RM_BTREE (nbtxlog.h; semantics from nbtxlog.c)
// ---------------------------------------------------------------------------

/// _bt_restore_meta: block data is xl_btree_metadata (29 bytes used:
/// version, root, level, fastroot, fastlevel, last_cleanup_num_delpages,
/// allequalimage). Metapage is reinitialized from scratch.
fn btRestoreMeta(self: *Recovery, rec: *const xlog.Record, block_id: u8) !void {
    const blk = Recovery.blockById(rec, block_id) orelse return RedoError.CorruptRecord;
    if (blk.data.len < 25) return RedoError.CorruptRecord;
    const entry = try self.cache.get(blk.locator, blk.fork, blk.block);
    bufpage.pageInit(entry.page, BT_OPAQUE_SIZE);
    const md = entry.page[bufpage.SizeOfPageHeaderData..];
    wr32(md, 0, BTREE_MAGIC);
    wr32(md, 4, rd32(blk.data, 0)); // version
    wr32(md, 8, rd32(blk.data, 4)); // root
    wr32(md, 12, rd32(blk.data, 8)); // level
    wr32(md, 16, rd32(blk.data, 12)); // fastroot
    wr32(md, 20, rd32(blk.data, 16)); // fastlevel
    wr32(md, 24, rd32(blk.data, 20)); // last_cleanup_num_delpages
    // BTMetaPageData: float8 at offset 32 (4 bytes padding at 28),
    // allequalimage at 40, sizeof 48 (nbtree.h).
    // btm_last_cleanup_num_heap_tuples (float8, deprecated) = -1.0
    std.mem.writeInt(u64, md[32..][0..8], @bitCast(@as(f64, -1.0)), .little);
    md[40] = blk.data[24]; // allequalimage
    btSetOpaque(entry.page, P_NONE, P_NONE, 0, BTP_META);
    bufpage.header(entry.page).pd_lower =
        @intCast(bufpage.SizeOfPageHeaderData + 48); // sizeof(BTMetaPageData)
    self.cache.markDirty(entry, rec.end_lsn);
}

fn btClearIncompleteSplit(self: *Recovery, rec: *const xlog.Record, block_id: u8) !void {
    const blk = Recovery.blockById(rec, block_id) orelse return;
    if (self.isDone(block_id)) return;
    const r = try self.readBufferForRedo(rec, blk);
    if (!r.needs_redo) return;
    const op = btOpaque(r.entry.page);
    wr16(op, 12, rd16(op, 12) & ~BTP_INCOMPLETE_SPLIT);
    self.cache.markDirty(r.entry, rec.end_lsn);
}

fn btreeInsertRedo(self: *Recovery, rec: *const xlog.Record, is_leaf: bool, is_meta: bool) !void {
    // xl_btree_insert: offnum u16; block 0 data = index tuple
    if (rec.main_data.len < 2) return RedoError.CorruptRecord;
    const offnum = rd16(rec.main_data, 0);
    if (!is_leaf) try btClearIncompleteSplit(self, rec, 1);
    const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    if (!self.isDone(0)) {
        const r = try self.readBufferForRedo(rec, blk);
        if (r.needs_redo) {
            try pageAddItemShift(r.entry.page, blk.data, offnum);
            self.cache.markDirty(r.entry, rec.end_lsn);
        }
    }
    if (is_meta) try btRestoreMeta(self, rec, 2);
}

fn btreeSplitRedo(self: *Recovery, rec: *const xlog.Record, newitem_on_left: bool) !void {
    // xl_btree_split: level u32, firstrightoff u16, newitemoff u16,
    // postingoff u16 (10 bytes)
    if (rec.main_data.len < 10) return RedoError.CorruptRecord;
    const level = rd32(rec.main_data, 0);
    const firstrightoff = rd16(rec.main_data, 4);
    const newitemoff = rd16(rec.main_data, 6);
    const postingoff = rd16(rec.main_data, 8);
    const is_leaf = level == 0;
    const left_blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    const right_blk = Recovery.blockById(rec, 1) orelse return RedoError.CorruptRecord;
    const next_blk = Recovery.blockById(rec, 2);
    if (postingoff != 0 and !self.isDone(0))
        return RedoError.UnsupportedRedoRecord; // posting-list split swap
    if (!is_leaf) try btClearIncompleteSplit(self, rec, 3);

    // Right page reconstructed from scratch (block 1 data = its tuples).
    if (!self.isDone(1)) {
        const entry = try self.cache.get(right_blk.locator, right_blk.fork, right_blk.block);
        bufpage.pageInit(entry.page, BT_OPAQUE_SIZE);
        btSetOpaque(entry.page, left_blk.block, if (next_blk) |n| n.block else P_NONE, level, (if (is_leaf) BTP_LEAF else @as(u16, 0)) | (if (next_blk == null) BTP_SPLIT_END else @as(u16, 0)));
        try btRestorePage(entry.page, right_blk.data);
        self.cache.markDirty(entry, rec.end_lsn);
    }

    // Left page: high key + items before firstrightoff (+ new item).
    if (!self.isDone(0)) {
        const r = try self.readBufferForRedo(rec, left_blk);
        if (r.needs_redo) {
            var data = left_blk.data;
            var newitem: ?[]const u8 = null;
            if (newitem_on_left) {
                if (data.len < 8) return RedoError.CorruptRecord;
                const sz = bufpage.maxAlign(indexTupleSize(data));
                if (sz > data.len) return RedoError.CorruptRecord;
                newitem = data[0..sz];
                data = data[sz..];
            }
            if (data.len < 8) return RedoError.CorruptRecord;
            const hikey_sz = bufpage.maxAlign(indexTupleSize(data));
            if (hikey_sz > data.len) return RedoError.CorruptRecord;
            const hikey = data[0..hikey_sz];

            const orig = try self.alloc.dupe(u8, r.entry.page);
            defer self.alloc.free(orig);
            const orig_opaque = btOpaque(orig);
            const rightmost = rd32(orig_opaque, 4) == P_NONE;
            const first_data_key: u16 = if (rightmost) 1 else 2; // P_FIRSTDATAKEY
            bufpage.pageInit(r.entry.page, BT_OPAQUE_SIZE);
            @memcpy(btOpaque(r.entry.page), orig_opaque);
            var leftoff: u16 = 1; // P_HIKEY
            try pageAddItemShift(r.entry.page, hikey, leftoff);
            leftoff += 1;
            var off = first_data_key;
            while (off < firstrightoff) : (off += 1) {
                if (newitem_on_left and off == newitemoff) {
                    try pageAddItemShift(r.entry.page, newitem.?, leftoff);
                    leftoff += 1;
                }
                const id = bufpage.pageGetItemId(orig, off);
                const item = orig[id.lp_off .. id.lp_off + id.lp_len];
                try pageAddItemShift(r.entry.page, item, leftoff);
                leftoff += 1;
            }
            if (newitem_on_left and off == newitemoff) {
                try pageAddItemShift(r.entry.page, newitem.?, leftoff);
                leftoff += 1;
            }
            const op = btOpaque(r.entry.page);
            wr16(op, 12, BTP_INCOMPLETE_SPLIT | (if (is_leaf) BTP_LEAF else @as(u16, 0)));
            wr32(op, 4, right_blk.block); // btpo_next
            wr16(op, 14, 0); // cycleid
            self.cache.markDirty(r.entry, rec.end_lsn);
        }
    }

    // Fix btpo_prev of the page right of the new right sibling.
    if (next_blk) |nblk| {
        if (!self.isDone(2)) {
            const r = try self.readBufferForRedo(rec, nblk);
            if (r.needs_redo) {
                wr32(btOpaque(r.entry.page), 0, right_blk.block);
                self.cache.markDirty(r.entry, rec.end_lsn);
            }
        }
    }
}

fn btreeNewrootRedo(self: *Recovery, rec: *const xlog.Record) !void {
    // xl_btree_newroot: rootblk u32, level u32. Unlike INSERT_META,
    // NEWROOT carries no xl_btree_metadata payload (nbtxlog.h): the
    // metapage (blk 2) is updated in place from rootblk/level, which
    // also become the fast root. Calling btRestoreMeta here made any
    // replay spanning a root split fail (or, had it not failed,
    // would have rebuilt the metapage from absent data).
    if (rec.main_data.len < 8) return RedoError.CorruptRecord;
    const rootblk = rd32(rec.main_data, 0);
    const level = rd32(rec.main_data, 4);
    const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    if (!self.isDone(0)) {
        const entry = try self.cache.get(blk.locator, blk.fork, blk.block);
        bufpage.pageInit(entry.page, BT_OPAQUE_SIZE);
        btSetOpaque(entry.page, P_NONE, P_NONE, level, BTP_ROOT | BTP_SPLIT_END | (if (level == 0) BTP_LEAF else @as(u16, 0)));
        if (level > 0) {
            try btRestorePage(entry.page, blk.data);
            try btClearIncompleteSplit(self, rec, 1);
        }
        self.cache.markDirty(entry, rec.end_lsn);
    }
    if (!self.isDone(2)) {
        const meta_blk = Recovery.blockById(rec, 2) orelse return RedoError.CorruptRecord;
        const r = try self.readBufferForRedo(rec, meta_blk);
        if (r.needs_redo) {
            const md = r.entry.page[bufpage.SizeOfPageHeaderData..];
            if (rd32(md, 0) != BTREE_MAGIC) {
                // Metapage contents missing (e.g. restored from a
                // full-page image whose hole covered the metadata,
                // written before writeMetaPage set pd_lower).
                // Reconstruct the invariant fields; root/level come
                // from the record below. allequalimage=false is the
                // safe value (only disables dedup, never written).
                bufpage.pageInit(r.entry.page, BT_OPAQUE_SIZE);
                wr32(md, 0, BTREE_MAGIC);
                wr32(md, 4, 4); // BTREE_VERSION
                std.mem.writeInt(u64, md[32..][0..8], @bitCast(@as(f64, -1.0)), .little);
                md[40] = 0; // allequalimage
                btSetOpaque(r.entry.page, P_NONE, P_NONE, 0, BTP_META);
                bufpage.header(r.entry.page).pd_lower =
                    @intCast(bufpage.SizeOfPageHeaderData + 48);
            }
            // BTMetaPageData offsets: root 8, level 12, fastroot 16,
            // fastlevel 20 (nbtree.h). Magic/version/allequalimage
            // are preserved from the existing metapage.
            wr32(md, 8, rootblk);
            wr32(md, 12, level);
            wr32(md, 16, rootblk);
            wr32(md, 20, level);
            self.cache.markDirty(r.entry, rec.end_lsn);
        }
    }
}

fn btreeVacuumDeleteRedo(self: *Recovery, rec: *const xlog.Record, is_delete: bool) !void {
    // xl_btree_vacuum: ndeleted u16, nupdated u16
    // xl_btree_delete: horizon xid, ndeleted, nupdated, isCatalogRel
    const hdr_len: usize = if (is_delete) 9 else 4;
    if (rec.main_data.len < hdr_len) return RedoError.CorruptRecord;
    const ndeleted = rd16(rec.main_data, if (is_delete) 4 else 0);
    const nupdated = rd16(rec.main_data, if (is_delete) 6 else 2);
    const blk = Recovery.blockById(rec, 0) orelse return RedoError.CorruptRecord;
    if (self.isDone(0)) return;
    if (nupdated > 0) return RedoError.UnsupportedRedoRecord; // posting updates
    const r = try self.readBufferForRedo(rec, blk);
    if (!r.needs_redo) return;
    if (blk.data.len < 2 * @as(usize, ndeleted)) return RedoError.CorruptRecord;
    // PageIndexMultiDelete: remove line pointers, shift the rest.
    {
        const page = r.entry.page;
        const max_off = bufpage.pageGetMaxOffsetNumber(page);
        var keep: std.ArrayList(bufpage.ItemIdData) = .empty;
        defer keep.deinit(self.alloc);
        var o: u16 = 1;
        while (o <= max_off) : (o += 1) {
            var deleted = false;
            var i: u16 = 0;
            while (i < ndeleted) : (i += 1) {
                if (rd16(blk.data, 2 * i) == o) deleted = true;
            }
            if (!deleted) try keep.append(self.alloc, bufpage.pageGetItemId(page, o).*);
        }
        for (keep.items, 0..) |id, idx| {
            bufpage.pageGetItemId(page, @intCast(idx + 1)).* = id;
        }
        bufpage.header(page).pd_lower -= @intCast(4 * (max_off - keep.items.len));
    }
    try pageRepairFragmentation(self.alloc, r.entry.page);
    self.cache.markDirty(r.entry, rec.end_lsn);
}

fn btreeRedo(self: *Recovery, rec: *const xlog.Record) !void {
    switch (rec.info & 0xF0) {
        0x00 => try btreeInsertRedo(self, rec, true, false), // INSERT_LEAF
        0x10 => try btreeInsertRedo(self, rec, false, false), // INSERT_UPPER
        0x20 => try btreeInsertRedo(self, rec, false, true), // INSERT_META
        0x30 => try btreeSplitRedo(self, rec, true), // SPLIT_L
        0x40 => try btreeSplitRedo(self, rec, false), // SPLIT_R
        0x70 => try btreeVacuumDeleteRedo(self, rec, true), // DELETE
        0xA0 => try btreeNewrootRedo(self, rec), // NEWROOT
        0xC0 => try btreeVacuumDeleteRedo(self, rec, false), // VACUUM
        0xD0 => {}, // REUSE_PAGE: hot-standby conflict point only
        0xE0 => try btRestoreMeta(self, rec, 0), // META_CLEANUP
        // INSERT_POST, DEDUP, UNLINK_PAGE(_META), MARK_PAGE_HALFDEAD
        else => {
            if (self.isDone(0)) return; // covered by full-page image
            return RedoError.UnsupportedRedoRecord;
        },
    }
}

// ---------------------------------------------------------------------------
// recover(): the startup sequence
// ---------------------------------------------------------------------------

fn dispatch(self: *Recovery, rec: *const xlog.Record) !void {
    self.noteXid(rec.xid);
    for (rec.blocks) |blk| {
        self.noteOid(blk.locator.rel_number);
        self.noteOid(blk.locator.db_oid);
    }
    try self.applyImages(rec);
    switch (rec.rmid) {
        .xlog => try self.xlogRedo(rec),
        .xact => try self.xactRedo(rec),
        .smgr => try self.smgrRedo(rec),
        .clog => try self.clogRedo(rec),
        .dbase => try self.dbaseRedo(rec),
        .relmap => try self.relmapRedo(rec),
        .heap => try heapRedo(self, rec),
        .heap2 => try heap2Redo(self, rec),
        .btree => try btreeRedo(self, rec),
        else => return RedoError.UnsupportedRedoRecord,
    }
}

/// Run crash recovery on a data directory. See file header for the
/// sequence. The caller opens the WalWriter at
/// result.writer_start_lsn with prev_record_lsn =
/// result.writer_prev_record_lsn, and seeds XID/OID allocation from
/// result.next_xid / result.next_oid.
pub fn recover(alloc: Allocator, options: Options) !Result {
    var ctl = try control.readControlFile(options.data_dir);
    const seg_size = options.seg_size orelse ctl.xlog_seg_size;
    const timeline = ctl.check_point_copy.this_timeline_id;
    const redo_start = ctl.check_point_copy.redo;
    const was_shutdowned = ctl.state == .shutdowned;

    var smgr = try smgr_mod.StorageManager.init(alloc, options.data_dir, .{});
    defer smgr.deinit();
    var cache = PageCache.init(alloc, &smgr, ctl.data_checksum_version > 0);
    defer cache.deinit();

    const pg_xact_dir = try std.fmt.allocPrint(alloc, "{s}/pg_xact", .{options.data_dir});
    defer alloc.free(pg_xact_dir);
    var clog = try clog_mod.Clog.init(alloc, pg_xact_dir, .{});
    defer clog.deinit();
    // Latest clog page implied by the checkpoint's nextXid.
    if (ctl.check_point_copy.next_xid.xid() > xid_mod.FirstNormalTransactionId)
        clog.latest_page = clog_mod.transactionIdToPage(ctl.check_point_copy.next_xid.xid() - 1);

    if (!was_shutdowned) {
        ctl.state = .in_crash_recovery;
        try control.writeControlFile(options.data_dir, &ctl);
    }

    var state = Recovery{
        .alloc = alloc,
        .data_dir = options.data_dir,
        .smgr = &smgr,
        .cache = &cache,
        .clog = &clog,
        .ctl = &ctl,
        .next_oid = ctl.check_point_copy.next_oid,
    };

    const wal_dir = try std.fmt.allocPrint(alloc, "{s}/pg_wal", .{options.data_dir});
    defer alloc.free(wal_dir);
    var reader = try xlog.Reader.init(alloc, wal_dir, seg_size, timeline, redo_start);
    defer reader.deinit();

    var records: u64 = 0;
    var saw_non_xlog = false;
    var last_record_lsn: xlog.XLogRecPtr = xlog.InvalidXLogRecPtr;
    while (try reader.next()) |*rec| {
        var record = rec.*;
        defer record.deinit(alloc);
        if (record.rmid != .xlog) saw_non_xlog = true;
        try dispatch(&state, &record);
        records += 1;
        last_record_lsn = record.lsn;
    }
    if (reader.status == .corrupt and records == 0) {
        // The checkpoint record at the redo point must be readable;
        // anything else means the WAL/control pair is inconsistent.
        // After at least one valid record, an invalid record is the
        // torn crash tail: PostgreSQL's ReadRecord likewise treats
        // the first invalid record as end-of-WAL during recovery.
        return RedoError.CorruptWal;
    }
    const end_of_wal = reader.pos;

    // Flush recovered pages and CLOG before the end-of-recovery
    // checkpoint, so the checkpoint's redo point covers them.
    try cache.flushAll();
    try clog.checkpointFlush();

    // nextXid: past the checkpoint value and every XID seen.
    var next_xid = ctl.check_point_copy.next_xid;
    if (state.max_xid_seen != 0) {
        const epoch = next_xid.value >> 32;
        var candidate = (epoch << 32) | state.max_xid_seen;
        if (candidate < next_xid.value and state.max_xid_seen < next_xid.xid())
            candidate += @as(u64, 1) << 32; // wrapped past checkpoint epoch
        if (candidate >= next_xid.value)
            next_xid = .{ .value = candidate + 1 };
    }
    if (next_xid.xid() < xid_mod.FirstNormalTransactionId)
        next_xid = control.FullTransactionId.fromXid(xid_mod.FirstNormalTransactionId);
    // Ensure the CLOG page for the newest assigned XID exists.
    if (next_xid.xid() > xid_mod.FirstNormalTransactionId)
        try clog.extend(next_xid.xid() - 1);
    // Truncate CLOG below the checkpoint's oldest XID.
    const oldest_xid = ctl.check_point_copy.oldest_xid;
    if (xid_mod.transactionIdIsNormal(oldest_xid) and oldest_xid > xid_mod.FirstNormalTransactionId) {
        clog.truncate(oldest_xid, ctl.check_point_copy.oldest_xid_db) catch {};
        try clog.checkpointFlush();
    }

    const needed = !was_shutdowned or saw_non_xlog;
    var writer_start = end_of_wal;
    var writer_prev = last_record_lsn;

    if (needed) {
        // End-of-recovery checkpoint: online checkpoint record at the
        // end of WAL, then pg_control -> DB_IN_PRODUCTION.
        var wal = try xlog.WalWriter.init(alloc, .{
            .wal_dir = wal_dir,
            .seg_size = seg_size,
            .timeline = timeline,
            .system_identifier = ctl.system_identifier,
            .start_lsn = end_of_wal,
            .prev_record_lsn = last_record_lsn,
        });
        defer wal.deinit();
        const redo = wal.insertPosition();
        var ckpt = ctl.check_point_copy;
        ckpt.redo = redo;
        ckpt.this_timeline_id = timeline;
        ckpt.prev_timeline_id = timeline;
        ckpt.next_xid = next_xid;
        ckpt.next_oid = state.next_oid;
        ckpt.time = xlog.nowSeconds();
        if (!xid_mod.transactionIdIsNormal(ckpt.oldest_xid))
            ckpt.oldest_xid = next_xid.xid();
        ckpt.oldest_active_xid = next_xid.xid();

        var builder = xlog.RecordBuilder.init(alloc, .xlog, xlog.XLOG_CHECKPOINT_ONLINE);
        defer builder.deinit();
        try builder.registerData(std.mem.asBytes(&ckpt));
        const inserted = try wal.insertReturningStart(&builder);
        try wal.flush(inserted.end);

        ctl.check_point = inserted.start;
        ctl.check_point_copy = ckpt;
        ctl.state = .in_production;
        try control.writeControlFile(options.data_dir, &ctl);

        writer_start = wal.insertPosition();
        writer_prev = inserted.start;
    } else {
        // Clean shutdown: no end-of-recovery checkpoint; just the
        // state transition (PostgreSQL does the same).
        ctl.state = .in_production;
        ctl.check_point_copy.next_xid = next_xid;
        ctl.check_point_copy.next_oid = state.next_oid;
        try control.writeControlFile(options.data_dir, &ctl);
    }

    return .{
        .control = ctl,
        .needed_recovery = needed,
        .redo_start_lsn = redo_start,
        .end_of_wal_lsn = end_of_wal,
        .writer_start_lsn = writer_start,
        .writer_prev_record_lsn = writer_prev,
        .records_replayed = records,
        .next_xid = next_xid,
        .next_oid = state.next_oid,
    };
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

fn testTuple(alloc: Allocator, xmin: u32, payload: []const u8) ![]u8 {
    // 23-byte header, t_hoff=24 (1 null-bitmap byte), then payload.
    const tuple = try alloc.alloc(u8, 24 + payload.len);
    @memset(tuple, 0);
    wr32(tuple, T_XMIN, xmin);
    wr16(tuple, T_INFOMASK2, 1); // 1 attribute
    wr16(tuple, T_INFOMASK, 0x0001); // HEAP_HASNULL
    tuple[T_HOFF] = 24;
    tuple[23] = 0x01; // null bitmap: att1 not null
    @memcpy(tuple[24..], payload);
    return tuple;
}

/// xl_heap_header + tuple bytes after SizeofHeapTupleHeader, as
/// heap insert/update WAL block data carries them.
fn heapBlockData(alloc: Allocator, tuple: []const u8) ![]u8 {
    const data = try alloc.alloc(u8, SizeOfHeapHeader + (tuple.len - SizeofHeapTupleHeader));
    wr16(data, 0, rd16(tuple, T_INFOMASK2));
    wr16(data, 2, rd16(tuple, T_INFOMASK));
    data[4] = tuple[T_HOFF];
    @memcpy(data[SizeOfHeapHeader..], tuple[SizeofHeapTupleHeader..]);
    return data;
}

test "crash recovery: FPI + non-FPI heap redo, btree insert, commit, torn tail" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const alloc = testing.allocator;
    var dir_buf: [xlog.max_path_bytes]u8 = undefined;
    const dir = try std.fmt.bufPrint(&dir_buf, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    const seg_size: u64 = 64 * 1024;
    const db_oid: u32 = 16384;
    const heap_rel: u32 = 16385;
    const index_rel: u32 = 16386;
    const heap_loc = xlog.RelFileLocator{ .spc_oid = 1663, .db_oid = db_oid, .rel_number = heap_rel };

    // Pre-existing btree leaf page (rightmost, empty) on disk.
    {
        var smgr = try smgr_mod.StorageManager.init(alloc, dir, .{});
        defer smgr.deinit();
        const iloc = smgr_mod.RelFileLocator{ .db_oid = db_oid, .rel_oid = index_rel };
        try smgr.create(iloc, .main, false);
        var page: [BLCKSZ]u8 align(8) = undefined;
        bufpage.pageInit(&page, BT_OPAQUE_SIZE);
        btSetOpaque(&page, P_NONE, P_NONE, 0, BTP_LEAF);
        try smgr.writeBlock(iloc, .main, 0, &page);
        try smgr.fsyncFork(iloc, .main);
    }

    const wal_dir = try std.fmt.allocPrint(alloc, "{s}/pg_wal", .{dir});
    defer alloc.free(wal_dir);
    var wal = try xlog.WalWriter.init(alloc, .{
        .wal_dir = wal_dir,
        .seg_size = seg_size,
        .system_identifier = 0xABCD,
    });
    const redo_start = wal.insertPosition();

    // Initial checkpoint record.
    var ckpt = std.mem.zeroes(control.CheckPoint);
    ckpt.redo = redo_start;
    ckpt.this_timeline_id = 1;
    ckpt.prev_timeline_id = 1;
    ckpt.full_page_writes = true;
    ckpt.next_xid = control.FullTransactionId.fromXid(100);
    ckpt.next_oid = 16384;
    ckpt.oldest_xid = 100;
    ckpt.oldest_xid_db = db_oid;
    ckpt.oldest_active_xid = 100;
    {
        var b = xlog.RecordBuilder.init(alloc, .xlog, xlog.XLOG_CHECKPOINT_SHUTDOWN);
        defer b.deinit();
        try b.registerData(std.mem.asBytes(&ckpt));
        _ = try wal.insert(&b);
    }
    // smgr create for the heap relation.
    {
        var payload: [16]u8 = undefined;
        wr32(&payload, 0, 1663);
        wr32(&payload, 4, db_oid);
        wr32(&payload, 8, heap_rel);
        wr32(&payload, 12, 0); // MAIN_FORKNUM
        var b = xlog.RecordBuilder.init(alloc, .smgr, 0x10);
        defer b.deinit();
        try b.registerData(&payload);
        _ = try wal.insert(&b);
    }
    // Heap insert #1 with full-page image (page already has tuple 1).
    const tuple1 = try testTuple(alloc, 100, "first-row");
    defer alloc.free(tuple1);
    {
        var page: [BLCKSZ]u8 align(8) = undefined;
        bufpage.pageInit(&page, 0);
        const t1 = try alloc.dupe(u8, tuple1);
        defer alloc.free(t1);
        wr32(t1, T_CTID_BLK, 0);
        wr16(t1, T_CTID_OFF, 1);
        _ = try bufpage.pageAddItem(&page, t1, 1, true);
        const data = try heapBlockData(alloc, tuple1);
        defer alloc.free(data);
        var main: [3]u8 = undefined;
        wr16(&main, 0, 1); // offnum
        main[2] = 0;
        var b = xlog.RecordBuilder.init(alloc, .heap, 0x00);
        defer b.deinit();
        b.xid = 100;
        try b.registerBuffer(.{
            .id = 0,
            .locator = heap_loc,
            .fork = .main,
            .block = 0,
            .flags = .{ .force_image = true },
            .page = &page,
            .data = data,
        });
        try b.registerData(&main);
        _ = try wal.insert(&b);
    }
    // Heap insert #2 without image: redo must reconstruct it.
    const tuple2 = try testTuple(alloc, 101, "second-row");
    defer alloc.free(tuple2);
    {
        const data = try heapBlockData(alloc, tuple2);
        defer alloc.free(data);
        var main: [3]u8 = undefined;
        wr16(&main, 0, 2);
        main[2] = 0;
        var b = xlog.RecordBuilder.init(alloc, .heap, 0x00);
        defer b.deinit();
        b.xid = 101;
        try b.registerBuffer(.{ .id = 0, .locator = heap_loc, .fork = .main, .block = 0, .data = data });
        try b.registerData(&main);
        _ = try wal.insert(&b);
    }
    // Heap update: offnum 1 -> new version at offnum 3 (same page).
    const tuple3 = try testTuple(alloc, 102, "first-row-v2");
    defer alloc.free(tuple3);
    {
        const data = try heapBlockData(alloc, tuple3);
        defer alloc.free(data);
        var main: [14]u8 = undefined;
        wr32(&main, 0, 102); // old_xmax
        wr16(&main, 4, 1); // old_offnum
        main[6] = 0; // old_infobits
        main[7] = 0; // flags
        wr32(&main, 8, 0); // new_xmax
        wr16(&main, 12, 3); // new_offnum
        var b = xlog.RecordBuilder.init(alloc, .heap, 0x20);
        defer b.deinit();
        b.xid = 102;
        try b.registerBuffer(.{ .id = 0, .locator = heap_loc, .fork = .main, .block = 0, .data = data });
        try b.registerData(&main);
        _ = try wal.insert(&b);
    }
    // Heap delete of offnum 2.
    {
        var main: [8]u8 = undefined;
        wr32(&main, 0, 103);
        wr16(&main, 4, 2);
        main[6] = 0;
        main[7] = 0;
        var b = xlog.RecordBuilder.init(alloc, .heap, 0x10);
        defer b.deinit();
        b.xid = 103;
        try b.registerBuffer(.{ .id = 0, .locator = heap_loc, .fork = .main, .block = 0 });
        try b.registerData(&main);
        _ = try wal.insert(&b);
    }
    // B-tree insert-leaf (no image) into the pre-existing leaf page.
    {
        var itup: [16]u8 = @splat(0);
        wr32(&itup, 0, 0); // heap tid block
        wr16(&itup, 4, 1); // heap tid offset
        wr16(&itup, 6, 16); // t_info: size 16
        @memcpy(itup[8..16], "key-0001");
        var main: [2]u8 = undefined;
        wr16(&main, 0, 1);
        var b = xlog.RecordBuilder.init(alloc, .btree, 0x00);
        defer b.deinit();
        b.xid = 100;
        try b.registerBuffer(.{
            .id = 0,
            .locator = .{ .spc_oid = 1663, .db_oid = db_oid, .rel_number = index_rel },
            .fork = .main,
            .block = 0,
            .data = &itup,
        });
        try b.registerData(&main);
        _ = try wal.insert(&b);
    }
    // Commits for 100..103.
    for ([_]u32{ 100, 101, 102, 103 }) |xid| {
        var enc = try xact_record.encodeCommit(alloc, &.{ .xact_time = 42 });
        defer enc.deinit(alloc);
        var b = xlog.RecordBuilder.init(alloc, .xact, enc.info);
        defer b.deinit();
        b.xid = xid;
        try b.registerData(enc.payload);
        _ = try wal.insert(&b);
    }
    const wal_end = xlog.maxAlign(@intCast(wal.insertPosition()));
    try wal.flush(wal_end);
    wal.deinit();

    // Torn tail: a partial record header claiming 200 bytes.
    {
        var name_buf: [24]u8 = undefined;
        const name = xlog.segmentFileName(&name_buf, 1, xlog.segmentNumber(wal_end, seg_size), seg_size);
        var path_buf: [xlog.max_path_bytes]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buf, "{s}/{s}", .{ wal_dir, name });
        const file = try xlog.openPath(path, .{ .ACCMODE = .RDWR });
        defer xlog.closeFd(file);
        var hdr: [xlog.SizeOfXLogRecord]u8 = @splat(0);
        wr32(&hdr, 0, 200);
        try xlog.pwriteAll(file, &hdr, xlog.segmentOffset(wal_end, seg_size));
    }

    // pg_control: crash state (was in production).
    var ctl = control.defaultControlFile(0xABCD, 2026121801);
    ctl.state = .in_production;
    ctl.xlog_seg_size = @intCast(seg_size);
    ctl.check_point = redo_start;
    ctl.check_point_copy = ckpt;
    try control.writeControlFile(dir, &ctl);

    const result = try recover(alloc, .{ .data_dir = dir });
    try testing.expect(result.needed_recovery);
    try testing.expectEqual(control.DBState.in_production, result.control.state);
    try testing.expectEqual(@as(u32, 104), result.next_xid.xid());
    try testing.expect(result.next_oid > index_rel);
    try testing.expect(result.control.check_point > redo_start);
    try testing.expectEqual(wal_end, result.end_of_wal_lsn);

    // Verify heap page contents.
    var smgr = try smgr_mod.StorageManager.init(alloc, dir, .{});
    defer smgr.deinit();
    var page: [BLCKSZ]u8 align(8) = undefined;
    try smgr.readBlock(.{ .db_oid = db_oid, .rel_oid = heap_rel }, .main, 0, &page);
    try testing.expectEqual(@as(u16, 3), bufpage.pageGetMaxOffsetNumber(&page));
    const id1 = bufpage.pageGetItemId(&page, 1);
    const t1 = page[id1.lp_off .. id1.lp_off + id1.lp_len];
    try testing.expectEqual(@as(u32, 100), rd32(t1, T_XMIN));
    try testing.expectEqual(@as(u32, 102), rd32(t1, T_XMAX)); // updated by 102
    try testing.expectEqual(@as(u16, 3), rd16(t1, T_CTID_OFF));
    const id2 = bufpage.pageGetItemId(&page, 2);
    const t2 = page[id2.lp_off .. id2.lp_off + id2.lp_len];
    try testing.expectEqual(@as(u32, 101), rd32(t2, T_XMIN));
    try testing.expectEqual(@as(u32, 103), rd32(t2, T_XMAX)); // deleted by 103
    try testing.expectEqualStrings("second-row", t2[24..]);
    const id3 = bufpage.pageGetItemId(&page, 3);
    const t3 = page[id3.lp_off .. id3.lp_off + id3.lp_len];
    try testing.expectEqual(@as(u32, 102), rd32(t3, T_XMIN));
    try testing.expectEqualStrings("first-row-v2", t3[24..]);
    try testing.expect(bufpage.header(&page).pd_lsn > redo_start);

    // Verify btree leaf got the index tuple.
    var ipage: [BLCKSZ]u8 align(8) = undefined;
    try smgr.readBlock(.{ .db_oid = db_oid, .rel_oid = index_rel }, .main, 0, &ipage);
    try testing.expectEqual(@as(u16, 1), bufpage.pageGetMaxOffsetNumber(&ipage));
    const iid = bufpage.pageGetItemId(&ipage, 1);
    try testing.expectEqualStrings("key-0001", ipage[iid.lp_off + 8 .. iid.lp_off + 16]);

    // CLOG: all four transactions committed.
    const pg_xact_dir = try std.fmt.allocPrint(alloc, "{s}/pg_xact", .{dir});
    defer alloc.free(pg_xact_dir);
    var clog = try clog_mod.Clog.init(alloc, pg_xact_dir, .{});
    defer clog.deinit();
    clog.latest_page = 0;
    for ([_]u32{ 100, 101, 102, 103 }) |xid| {
        try testing.expectEqual(clog_mod.XidStatus.committed, try clog.getStatus(xid));
    }

    // Second recovery (state in_production, redo at EOR checkpoint)
    // is idempotent: no duplicated tuples.
    const result2 = try recover(alloc, .{ .data_dir = dir });
    try testing.expectEqual(@as(u32, 104), result2.next_xid.xid());
    var page2: [BLCKSZ]u8 align(8) = undefined;
    try smgr.readBlock(.{ .db_oid = db_oid, .rel_oid = heap_rel }, .main, 0, &page2);
    try testing.expectEqual(@as(u16, 3), bufpage.pageGetMaxOffsetNumber(&page2));
}

test "clean shutdown: no end-of-recovery checkpoint" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const alloc = testing.allocator;
    var dir_buf: [xlog.max_path_bytes]u8 = undefined;
    const dir = try std.fmt.bufPrint(&dir_buf, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    const seg_size: u64 = 64 * 1024;
    const wal_dir = try std.fmt.allocPrint(alloc, "{s}/pg_wal", .{dir});
    defer alloc.free(wal_dir);

    var wal = try xlog.WalWriter.init(alloc, .{ .wal_dir = wal_dir, .seg_size = seg_size, .system_identifier = 7 });
    const redo_start = wal.insertPosition();
    var ckpt = std.mem.zeroes(control.CheckPoint);
    ckpt.redo = redo_start;
    ckpt.this_timeline_id = 1;
    ckpt.prev_timeline_id = 1;
    ckpt.full_page_writes = true;
    ckpt.next_xid = control.FullTransactionId.fromXid(50);
    ckpt.next_oid = 16384;
    ckpt.oldest_xid = 50;
    {
        var b = xlog.RecordBuilder.init(alloc, .xlog, xlog.XLOG_CHECKPOINT_SHUTDOWN);
        defer b.deinit();
        try b.registerData(std.mem.asBytes(&ckpt));
        const end = try wal.insert(&b);
        try wal.flush(end);
    }
    wal.deinit();

    var ctl = control.defaultControlFile(7, 2026121801);
    ctl.state = .shutdowned;
    ctl.xlog_seg_size = @intCast(seg_size);
    ctl.check_point = redo_start;
    ctl.check_point_copy = ckpt;
    try control.writeControlFile(dir, &ctl);

    const result = try recover(alloc, .{ .data_dir = dir });
    try testing.expect(!result.needed_recovery);
    try testing.expectEqual(control.DBState.in_production, result.control.state);
    try testing.expectEqual(@as(u32, 50), result.next_xid.xid());
    try testing.expectEqual(@as(u64, 1), result.records_replayed);
}
