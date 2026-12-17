//! Lazy vacuum + ANALYZE (design/03 §4, Phase 5).
//!
//! Two-pass structure as PostgreSQL's heap_vacuum_rel (reduced):
//!   pass 1 (scan): per heap page under exclusive lock — collapse
//!     dead HOT chains (heapam.prunePageLocked), classify tuples
//!     (HeapTupleSatisfiesVacuum), mark dead root tuples LP_DEAD and
//!     collect their TIDs, dead heap-only tuples LP_UNUSED, freeze
//!     tuples older than the freeze limit, set PD_ALL_VISIBLE + VM
//!     bits when every tuple is visible to everyone (and ALL_FROZEN
//!     when additionally every tuple is frozen). WAL:
//!     XLOG_HEAP2_PRUNE_VACUUM_SCAN (RM_HEAP2) with xl_heap_prune
//!     sub-records in REL_19_0 heapam_xlog.h order (freeze plans,
//!     redirected, dead, unused, freeze offsets last) and the VM
//!     buffer registered as block 1 when VM bits are set; a newly
//!     extended VM page first gets a log_newpage XLOG_FPI.
//!   pass 2 (index vacuum): nbtree.btbulkdelete per index with the
//!     collected dead TID set (XLOG_BTREE_VACUUM per leaf page).
//!   pass 3 (heap cleanup): LP_DEAD -> LP_UNUSED + fragmentation
//!     repair, WAL XLOG_HEAP2_PRUNE_VACUUM_CLEANUP; a page that
//!     becomes all-visible/all-frozen only after cleanup gets its
//!     PD_ALL_VISIBLE/VM bits set in this record.
//!   FSM free-space records are refreshed for every touched page.
//!
//! Deviations from PostgreSQL (documented): every page is scanned
//! (no VM-based skipping, so reltuples is an exact live count);
//! no parallel vacuum, no cost-delay, no empty-tail truncation,
//! no eager scanning. Freeze limit defaults to the vacuum horizon
//! (aggressive: freeze everything visible-to-everyone), tunable via
//! Options.freeze_min_age (vacuum_freeze_min_age equivalent).
//!
//! ANALYZE: full scan with reservoir sampling (target 10000 rows),
//! per-column null_frac + ndistinct estimate. Statistics live in an
//! in-memory shared store (no pg_statistic catalog in v1); the
//! planner glue (tcop/query.zig) reads them into
//! planner.ColumnStats. The store is process-global: simplepg runs
//! one cluster per process. Per-relation dead-tuple estimate
//! counters (stats-lite, design/03 §4.1) live here too; the
//! executor's ModifyTable path increments them, autovacuum reads
//! them, vacuum resets them.

const std = @import("std");
const bufpage = @import("../../storage/page/bufpage.zig");
const bufmgr = @import("../../storage/buffer/bufmgr.zig");
const smgr_mod = @import("../../storage/smgr/smgr.zig");
const xlog = @import("../transam/xlog.zig");
const xid_mod = @import("../transam/xid.zig");
const heapam = @import("heapam.zig");
const vm = @import("visibilitymap.zig");
const nbtree = @import("../nbtree/nbtree.zig");
const Datum = @import("../../utils/adt/datum.zig").Datum;

pub const Heap = heapam.Heap;
pub const HeapRel = heapam.HeapRel;
pub const ItemPointer = heapam.ItemPointer;
pub const TransactionId = heapam.TransactionId;
const InvalidTransactionId = heapam.InvalidTransactionId;

// xlhp_freeze_plan frzflags (heapam_xlog.h, REL_19_0).
const XLH_FREEZE_XVAC: u8 = 0x02;
const XLH_INVALID_XVAC: u8 = 0x04;

pub const Options = struct {
    /// Freeze tuples with xmin older than horizon - freeze_min_age.
    /// 0 = freeze everything older than the horizon (aggressive).
    freeze_min_age: u32 = 0,
    /// Set PD_ALL_VISIBLE/VM bits (disable only for tests of the
    /// no-VM path).
    set_vm: bool = true,
};

pub const Result = struct {
    pages: u32 = 0,
    live_tuples: u64 = 0,
    dead_tuples: u64 = 0, // root tuples marked LP_DEAD in pass 1
    index_tuples_removed: u64 = 0,
    all_visible_pages: u32 = 0,
    all_frozen_pages: u32 = 0,
    tuples_frozen: u64 = 0,
    /// New relfrozenxid: oldest unfrozen xmin remaining, or the
    /// horizon when everything is frozen.
    relfrozenxid: TransactionId = xid_mod.FrozenTransactionId,
};

pub const TupleClass = enum { live, dead, recently_dead, insert_in_progress };

/// HeapTupleSatisfiesVacuum (heapam_visibility.c, reduced: no
/// multixact, no speculative tokens). `horizon` is OldestXmin:
/// tuples deleted by XIDs >= horizon may still be visible to some
/// snapshot and are only recently dead.
pub fn satisfiesVacuum(heap: *Heap, hdr: *const heapam.HeapTupleHeaderData, horizon: TransactionId, my_xid: TransactionId) !TupleClass {
    // Insert side.
    if (hdr.t_infomask & heapam.HEAP_XMIN_INVALID != 0 and !heapam.xminFrozen(hdr))
        return .dead; // aborted insert
    if (my_xid != InvalidTransactionId and hdr.t_xmin == my_xid and !heapam.xminFrozen(hdr))
        return .live; // our own insert (vacuum normally has none)
    if (!heapam.xminFrozen(hdr) and hdr.t_infomask & heapam.HEAP_XMIN_COMMITTED == 0) {
        if (try heap.clog.didAbort(hdr.t_xmin)) return .dead;
        if (!try heap.clog.didCommit(hdr.t_xmin)) return .insert_in_progress;
    }
    // Delete side.
    if (hdr.t_infomask & heapam.HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
        return .live;
    if (heapam.xmaxIsLockedOnly(hdr.t_infomask)) {
        // Locker only: live unless the locker aborted (then the lock
        // is gone but the tuple is still live either way).
        return .live;
    }
    if (my_xid != InvalidTransactionId and hdr.t_xmax == my_xid)
        return .recently_dead;
    const xmax_committed = hdr.t_infomask & heapam.HEAP_XMAX_COMMITTED != 0 or
        try heap.clog.didCommit(hdr.t_xmax);
    if (!xmax_committed) {
        if (try heap.clog.didAbort(hdr.t_xmax)) return .live;
        return .recently_dead; // deleter still in progress
    }
    if (horizon != InvalidTransactionId and
        !xid_mod.transactionIdPrecedes(hdr.t_xmax, horizon))
        return .recently_dead;
    return .dead;
}

const FreezePlan = struct {
    xmax: TransactionId,
    infomask2: u16,
    infomask: u16, // final infomask after freezing
    frzflags: u8,
    offsets: std.ArrayList(heapam.OffsetNumber) = .empty,
};

/// Emit one xl_heap_prune record (scan or cleanup variant) for a
/// page already modified in memory. VM buffer, when non-invalid, is
/// pinned + exclusively locked by the caller and registered as
/// block 1; pd_lsn of heap (and VM) pages is stamped here.
fn emitPruneRecord(
    heap: *Heap,
    rel: HeapRel,
    info: u8,
    block: heapam.BlockNumber,
    page: []u8,
    vm_buf: bufmgr.Buffer,
    flags: u16,
    horizon: TransactionId,
    plans: []const FreezePlan,
    now_dead: []const heapam.OffsetNumber,
    now_unused: []const heapam.OffsetNumber,
    txn: heapam.TxnCtx,
) !void {
    var main_data: std.ArrayList(u8) = .empty;
    defer main_data.deinit(heap.alloc);
    var fl = flags;
    if (plans.len > 0) fl |= heapam.XLHP_HAS_FREEZE_PLANS;
    if (now_dead.len > 0) fl |= heapam.XLHP_HAS_DEAD_ITEMS;
    if (now_unused.len > 0) fl |= heapam.XLHP_HAS_NOW_UNUSED_ITEMS;
    if (horizon != InvalidTransactionId and (plans.len > 0 or now_dead.len > 0 or now_unused.len > 0))
        fl |= heapam.XLHP_HAS_CONFLICT_HORIZON;
    try main_data.appendSlice(heap.alloc, std.mem.asBytes(&fl));
    if (fl & heapam.XLHP_HAS_CONFLICT_HORIZON != 0) {
        var hz = horizon;
        try main_data.appendSlice(heap.alloc, std.mem.asBytes(&hz));
    }

    var block_data: std.ArrayList(u8) = .empty;
    defer block_data.deinit(heap.alloc);
    if (plans.len > 0) {
        // xlhp_freeze_plans: nplans u16 + 2 pad + plans (12 B each:
        // xmax, infomask2, infomask, frzflags, pad, ntuples).
        const nplans: u16 = @intCast(plans.len);
        try block_data.appendSlice(heap.alloc, std.mem.asBytes(&nplans));
        try block_data.appendSlice(heap.alloc, &.{ 0, 0 });
        for (plans) |plan| {
            var rec: [12]u8 = @splat(0);
            std.mem.writeInt(u32, rec[0..4], plan.xmax, .little);
            std.mem.writeInt(u16, rec[4..6], plan.infomask2, .little);
            std.mem.writeInt(u16, rec[6..8], plan.infomask, .little);
            rec[8] = plan.frzflags;
            std.mem.writeInt(u16, rec[10..12], @intCast(plan.offsets.items.len), .little);
            try block_data.appendSlice(heap.alloc, &rec);
        }
    }
    const subrecords = [_]struct { flag: u16, items: []const heapam.OffsetNumber }{
        .{ .flag = heapam.XLHP_HAS_DEAD_ITEMS, .items = now_dead },
        .{ .flag = heapam.XLHP_HAS_NOW_UNUSED_ITEMS, .items = now_unused },
    };
    for (subrecords) |sub| {
        if (fl & sub.flag == 0) continue;
        const n: u16 = @intCast(sub.items.len);
        try block_data.appendSlice(heap.alloc, std.mem.asBytes(&n));
        for (sub.items) |o| try block_data.appendSlice(heap.alloc, std.mem.asBytes(&o));
    }
    // Freeze offsets last (heapam_xlog.h layout).
    for (plans) |plan| {
        for (plan.offsets.items) |o| try block_data.appendSlice(heap.alloc, std.mem.asBytes(&o));
    }

    var builder = xlog.RecordBuilder.init(heap.alloc, .heap2, info);
    defer builder.deinit();
    builder.xid = txn.xid;
    try builder.registerData(main_data.items);
    try builder.registerBuffer(.{
        .id = 0,
        .locator = heapam.locatorForWal(rel.locator),
        .fork = .main,
        .block = block,
        .page = page,
        .needs_backup = heap.needsBackup(page),
        .data = block_data.items,
    });
    if (vm_buf != bufmgr.InvalidBuffer) {
        try builder.registerBuffer(.{
            .id = 1, // VM page (heap2 prune block 1)
            .locator = heapam.locatorForWal(rel.locator),
            .fork = .vm,
            .block = vm.mapBlock(block),
            .page = heap.pool.page(vm_buf),
            .needs_backup = heap.needsBackup(heap.pool.page(vm_buf)),
        });
    }
    const rec = try heap.wal.insertReturningStart(&builder);
    bufpage.header(page).pd_lsn = rec.start;
    if (vm_buf != bufmgr.InvalidBuffer)
        bufpage.header(heap.pool.page(vm_buf)).pd_lsn = rec.start;
}

/// Page-level all-visible/all-frozen evaluation over current line
/// pointers. Caller holds the exclusive buffer lock. Returns VM
/// bits the page qualifies for (0, ALL_VISIBLE, or both).
fn pageVmBits(heap: *Heap, page: []u8, horizon: TransactionId, my_xid: TransactionId) !u8 {
    if (bufpage.pageIsNew(page)) return vm.VALID_BITS; // empty page
    const max_off = bufpage.pageGetMaxOffsetNumber(page);
    var all_visible = true;
    var all_frozen = true;
    var off: heapam.OffsetNumber = bufpage.FirstOffsetNumber;
    while (off <= max_off) : (off += 1) {
        const id = bufpage.pageGetItemId(page, off);
        switch (id.lp_flags) {
            bufpage.LP_UNUSED => continue,
            bufpage.LP_DEAD => {
                all_visible = false;
                all_frozen = false;
            },
            bufpage.LP_REDIRECT => {
                // Target tuple evaluated at its own offset.
                continue;
            },
            bufpage.LP_NORMAL => {
                const hdr = heapam.headerOfConst(bufpage.pageGetItem(page, id));
                const class = try satisfiesVacuum(heap, hdr, horizon, my_xid);
                switch (class) {
                    .live => {
                        // Visible to everyone only if xmin precedes
                        // the horizon (or is frozen).
                        if (!heapam.xminFrozen(hdr) and horizon != InvalidTransactionId and
                            !xid_mod.transactionIdPrecedes(hdr.t_xmin, horizon))
                            all_visible = false;
                        if (!heapam.xminFrozen(hdr)) all_frozen = false;
                        // A live tuple with a committed/locking xmax
                        // is not all-frozen (xmax XID remains).
                        if (hdr.t_infomask & heapam.HEAP_XMAX_INVALID == 0 and
                            hdr.t_xmax != InvalidTransactionId and
                            !heapam.xmaxIsLockedOnly(hdr.t_infomask))
                            all_visible = false;
                        if (heapam.xmaxIsLockedOnly(hdr.t_infomask) and
                            hdr.t_xmax != InvalidTransactionId)
                            all_frozen = false;
                    },
                    .dead, .recently_dead, .insert_in_progress => {
                        all_visible = false;
                        all_frozen = false;
                    },
                }
            },
        }
    }
    if (!all_visible) return 0;
    return if (all_frozen) vm.VALID_BITS else vm.ALL_VISIBLE;
}

/// Set PD_ALL_VISIBLE + VM bits for a page qualifying for `bits`.
/// Pins/locks the VM buffer (extending the fork, with log_newpage
/// FPI for a freshly extended VM page) and returns it pinned +
/// exclusively locked for WAL registration; caller unlocks/unpins
/// after emitPruneRecord. Returns InvalidBuffer when bits == 0 or
/// the bits were already fully set (no WAL needed for VM).
fn applyVmBits(
    heap: *Heap,
    rel: HeapRel,
    block: heapam.BlockNumber,
    page: []u8,
    bits: u8,
    txn: heapam.TxnCtx,
) !bufmgr.Buffer {
    if (bits == 0) return bufmgr.InvalidBuffer;
    bufpage.header(page).pd_flags |= bufpage.PD_ALL_VISIBLE;
    const before = try vm.getStatus(heap.pool, rel.locator, block);
    if (before & bits == bits) return bufmgr.InvalidBuffer;
    const vm_existed = heap.pool.smgr.exists(rel.locator, .vm);
    const buf = try vm.pin(heap.pool, rel.locator, block, true);
    heap.pool.lockBuffer(buf, .exclusive);
    if (!vm_existed) {
        // Fresh VM fork: log_newpage FPI so the page image is in WAL
        // before the prune record references it.
        _ = try vm.logNewpage(heap.alloc, heap.wal, rel.locator, vm.mapBlock(block), heap.pool.page(buf), txn.xid);
    }
    _ = vm.setBitsLocked(heap.pool, buf, block, bits);
    return buf;
}

/// Lazy vacuum of one heap relation. `indexes` are the relation's
/// B-tree indexes (for pass 2). Caller refreshed heap.oldest_xmin
/// (cluster.refreshOldestXmin) and holds no buffer locks; vacuum
/// must not run inside an explicit transaction block (DDL enforces).
pub fn vacuumRelation(
    heap: *Heap,
    rel: HeapRel,
    indexes: []const nbtree.IndexDesc,
    txn: heapam.TxnCtx,
    options: Options,
) !Result {
    const alloc = heap.alloc;
    var result = Result{};
    const horizon = heap.oldest_xmin.load(.acquire);
    const freeze_limit: TransactionId = if (horizon == InvalidTransactionId)
        InvalidTransactionId
    else
        horizon -% options.freeze_min_age;
    const nblocks = try heapam.heapNblocks(heap, rel);
    result.pages = nblocks;

    var dead_tids: std.ArrayList(ItemPointer) = .empty;
    defer dead_tids.deinit(alloc);
    var cleanup_pages: std.ArrayList(heapam.BlockNumber) = .empty;
    defer cleanup_pages.deinit(alloc);
    var oldest_unfrozen: TransactionId = InvalidTransactionId;

    // ---- Pass 1: scan, prune, mark dead, freeze, set VM bits.
    var block: heapam.BlockNumber = 0;
    while (block < nblocks) : (block += 1) {
        const buf = try heap.pool.readBuffer(rel.locator, .main, block);
        heap.pool.lockBuffer(buf, .exclusive);
        const page = heap.pool.page(buf);
        if (bufpage.pageIsNew(page)) {
            heap.pool.unlockBuffer(buf, .exclusive);
            heap.pool.unpinBuffer(buf);
            continue;
        }
        // Collapse dead HOT chains first (own WAL record).
        _ = heapam.prunePageLocked(heap, rel, buf, block, txn) catch 0;

        var now_dead: std.ArrayList(heapam.OffsetNumber) = .empty;
        defer now_dead.deinit(alloc);
        var now_unused: std.ArrayList(heapam.OffsetNumber) = .empty;
        defer now_unused.deinit(alloc);
        var plans: std.ArrayList(FreezePlan) = .empty;
        defer {
            for (plans.items) |*p| p.offsets.deinit(alloc);
            plans.deinit(alloc);
        }

        const max_off = bufpage.pageGetMaxOffsetNumber(page);
        var off: heapam.OffsetNumber = bufpage.FirstOffsetNumber;
        while (off <= max_off) : (off += 1) {
            const id = bufpage.pageGetItemId(page, off);
            switch (id.lp_flags) {
                bufpage.LP_UNUSED => continue,
                bufpage.LP_DEAD => {
                    // Pre-existing dead root (earlier prune): index
                    // entries may still point here; collect for
                    // pass 2 and clean up in pass 3.
                    try dead_tids.append(alloc, .{ .block = block, .offset = off });
                    continue;
                },
                bufpage.LP_REDIRECT => continue,
                bufpage.LP_NORMAL => {},
            }
            const hdr = heapam.headerOf(bufpage.pageGetItem(page, id));
            const class = try satisfiesVacuum(heap, hdr, horizon, txn.xid);
            const heap_only = hdr.t_infomask2 & heapam.HEAP_ONLY_TUPLE != 0;
            switch (class) {
                .dead => {
                    if (heap_only) {
                        try now_unused.append(alloc, off);
                    } else {
                        try now_dead.append(alloc, off);
                        try dead_tids.append(alloc, .{ .block = block, .offset = off });
                        result.dead_tuples += 1;
                    }
                },
                .live, .recently_dead, .insert_in_progress => {
                    // Freeze live tuples older than the freeze limit.
                    if (class == .live and !heapam.xminFrozen(hdr) and
                        freeze_limit != InvalidTransactionId and
                        xid_mod.transactionIdPrecedes(hdr.t_xmin, freeze_limit))
                    {
                        var final_infomask = hdr.t_infomask | heapam.HEAP_XMIN_FROZEN;
                        var frzflags: u8 = 0;
                        var plan_xmax: TransactionId = hdr.t_xmax;
                        const xmax_gone = hdr.t_infomask & heapam.HEAP_XMAX_INVALID != 0 or
                            hdr.t_xmax == InvalidTransactionId or
                            (try heap.clog.didAbort(hdr.t_xmax));
                        if (xmax_gone) {
                            final_infomask |= heapam.HEAP_XMAX_INVALID;
                            final_infomask &= ~heapam.HEAP_XMAX_COMMITTED;
                            frzflags |= XLH_INVALID_XVAC;
                            plan_xmax = InvalidTransactionId;
                        } else if (heapam.xmaxIsLockedOnly(hdr.t_infomask)) {
                            frzflags |= XLH_FREEZE_XVAC;
                        }
                        // Group into an existing identical plan.
                        var found: ?*FreezePlan = null;
                        for (plans.items) |*p| {
                            if (p.xmax == plan_xmax and p.infomask == final_infomask and
                                p.infomask2 == hdr.t_infomask2 and p.frzflags == frzflags)
                            {
                                found = p;
                                break;
                            }
                        }
                        const plan = found orelse blk: {
                            try plans.append(alloc, .{
                                .xmax = plan_xmax,
                                .infomask2 = hdr.t_infomask2,
                                .infomask = final_infomask,
                                .frzflags = frzflags,
                            });
                            break :blk &plans.items[plans.items.len - 1];
                        };
                        try plan.offsets.append(alloc, off);
                        // Apply in memory exactly as redo will.
                        hdr.t_infomask = final_infomask;
                        if (frzflags & XLH_INVALID_XVAC != 0) hdr.t_xmax = InvalidTransactionId;
                        result.tuples_frozen += 1;
                    }
                    if (!heapam.xminFrozen(hdr)) {
                        if (oldest_unfrozen == InvalidTransactionId or
                            xid_mod.transactionIdPrecedes(hdr.t_xmin, oldest_unfrozen))
                            oldest_unfrozen = hdr.t_xmin;
                    }
                },
            }
        }

        // Apply line-pointer changes + compaction.
        for (now_dead.items) |o| {
            bufpage.pageGetItemId(page, o).* = .{ .lp_off = 0, .lp_flags = bufpage.LP_DEAD, .lp_len = 0 };
        }
        for (now_unused.items) |o| {
            bufpage.pageGetItemId(page, o).* = .{ .lp_off = 0, .lp_flags = bufpage.LP_UNUSED, .lp_len = 0 };
        }
        if (now_dead.items.len > 0) try cleanup_pages.append(alloc, block);
        if (now_unused.items.len > 0 or plans.items.len > 0)
            heapam.repairFragmentation(page);

        // Live row count: roots (incl. redirects) with a live or
        // recently-dead version in their HOT chain.
        result.live_tuples += try countLiveRows(heap, page, block, horizon, txn.xid);

        // VM bits after this pass's changes. Pages still holding
        // LP_DEAD items do not qualify yet; pass 3 re-evaluates.
        var vm_bits: u8 = 0;
        var vm_buf = bufmgr.InvalidBuffer;
        if (options.set_vm) {
            vm_bits = try pageVmBits(heap, page, horizon, txn.xid);
            if (vm_bits != 0) {
                vm_buf = try applyVmBits(heap, rel, block, page, vm_bits, txn);
                if (vm_bits & vm.ALL_VISIBLE != 0) result.all_visible_pages += 1;
                if (vm_bits & vm.ALL_FROZEN != 0) result.all_frozen_pages += 1;
            }
        }

        const changed = now_dead.items.len > 0 or now_unused.items.len > 0 or
            plans.items.len > 0 or vm_buf != bufmgr.InvalidBuffer;
        if (changed) {
            heap.pool.markBufferDirty(buf);
            var flags: u16 = heapam.XLHP_CLEANUP_LOCK;
            if (vm_bits & vm.ALL_VISIBLE != 0) flags |= heapam.XLHP_VM_ALL_VISIBLE;
            if (vm_bits & vm.ALL_FROZEN != 0) flags |= heapam.XLHP_VM_ALL_FROZEN;
            try emitPruneRecord(
                heap, rel, heapam.XLOG_HEAP2_PRUNE_VACUUM_SCAN, block, page,
                vm_buf, flags, horizon, plans.items, now_dead.items,
                now_unused.items, txn,
            );
        }
        if (vm_buf != bufmgr.InvalidBuffer) {
            heap.pool.unlockBuffer(vm_buf, .exclusive);
            heap.pool.unpinBuffer(vm_buf);
        }
        const avail = bufpage.pageGetFreeSpace(page);
        heap.pool.unlockBuffer(buf, .exclusive);
        heap.pool.unpinBuffer(buf);
        heapam.recordFreeSpace(heap, rel, block, avail) catch {};
    }

    // ---- Pass 2: index vacuum.
    if (dead_tids.items.len > 0) {
        // nbtree ItemPointer is layout-identical (block, offset).
        const dead_bt = try alloc.alloc(nbtree.ItemPointer, dead_tids.items.len);
        defer alloc.free(dead_bt);
        for (dead_tids.items, dead_bt) |tid, *out| out.* = .{ .block = tid.block, .offset = tid.offset };
        for (indexes) |desc| {
            const env = nbtree.Env{
                .pool = heap.pool,
                .wal = heap.wal,
                .alloc = alloc,
                .xid = txn.xid,
                .redo_lsn = heap.redo_lsn.load(.acquire),
            };
            result.index_tuples_removed += try nbtree.btbulkdelete(env, desc, dead_bt);
        }
    }

    // ---- Pass 3: heap cleanup (LP_DEAD -> LP_UNUSED).
    // Re-scan all pages: pre-existing LP_DEAD pages were collected
    // into dead_tids but only newly-dead pages are in cleanup_pages.
    var seen_cleanup = std.AutoHashMap(heapam.BlockNumber, void).init(alloc);
    defer seen_cleanup.deinit();
    for (cleanup_pages.items) |b| try seen_cleanup.put(b, {});
    for (dead_tids.items) |tid| try seen_cleanup.put(tid.block, {});
    var cit = seen_cleanup.keyIterator();
    while (cit.next()) |bp| {
        const b = bp.*;
        const buf = try heap.pool.readBuffer(rel.locator, .main, b);
        heap.pool.lockBuffer(buf, .exclusive);
        const page = heap.pool.page(buf);
        var now_unused: std.ArrayList(heapam.OffsetNumber) = .empty;
        defer now_unused.deinit(alloc);
        if (!bufpage.pageIsNew(page)) {
            const max_off = bufpage.pageGetMaxOffsetNumber(page);
            var off: heapam.OffsetNumber = bufpage.FirstOffsetNumber;
            while (off <= max_off) : (off += 1) {
                const id = bufpage.pageGetItemId(page, off);
                if (id.lp_flags == bufpage.LP_DEAD) {
                    id.* = .{ .lp_off = 0, .lp_flags = bufpage.LP_UNUSED, .lp_len = 0 };
                    try now_unused.append(alloc, off);
                }
            }
        }
        var vm_bits: u8 = 0;
        var vm_buf = bufmgr.InvalidBuffer;
        if (options.set_vm and now_unused.items.len > 0) {
            vm_bits = try pageVmBits(heap, page, horizon, txn.xid);
            if (vm_bits != 0) {
                const before = try vm.getStatus(heap.pool, rel.locator, b);
                vm_buf = try applyVmBits(heap, rel, b, page, vm_bits, txn);
                if (before & vm.ALL_VISIBLE == 0 and vm_bits & vm.ALL_VISIBLE != 0)
                    result.all_visible_pages += 1;
                if (before & vm.ALL_FROZEN == 0 and vm_bits & vm.ALL_FROZEN != 0)
                    result.all_frozen_pages += 1;
            }
        }
        if (now_unused.items.len > 0 or vm_buf != bufmgr.InvalidBuffer) {
            heapam.repairFragmentation(page);
            heap.pool.markBufferDirty(buf);
            var flags: u16 = 0; // cleanup: ordinary exclusive lock
            if (vm_bits & vm.ALL_VISIBLE != 0) flags |= heapam.XLHP_VM_ALL_VISIBLE;
            if (vm_bits & vm.ALL_FROZEN != 0) flags |= heapam.XLHP_VM_ALL_FROZEN;
            try emitPruneRecord(
                heap, rel, heapam.XLOG_HEAP2_PRUNE_VACUUM_CLEANUP, b, page,
                vm_buf, flags, horizon, &.{}, &.{}, now_unused.items, txn,
            );
        }
        if (vm_buf != bufmgr.InvalidBuffer) {
            heap.pool.unlockBuffer(vm_buf, .exclusive);
            heap.pool.unpinBuffer(vm_buf);
        }
        const avail = bufpage.pageGetFreeSpace(page);
        heap.pool.unlockBuffer(buf, .exclusive);
        heap.pool.unpinBuffer(buf);
        heapam.recordFreeSpace(heap, rel, b, avail) catch {};
    }

    result.relfrozenxid = if (oldest_unfrozen != InvalidTransactionId)
        oldest_unfrozen
    else if (horizon != InvalidTransactionId)
        horizon
    else
        xid_mod.FrozenTransactionId;
    return result;
}

/// Count rows on a page with at least one live/recently-dead version
/// (HOT chain aware). Caller holds the buffer lock.
fn countLiveRows(heap: *Heap, page: []u8, block: heapam.BlockNumber, horizon: TransactionId, my_xid: TransactionId) !u64 {
    var count: u64 = 0;
    const max_off = bufpage.pageGetMaxOffsetNumber(page);
    var off: heapam.OffsetNumber = bufpage.FirstOffsetNumber;
    while (off <= max_off) : (off += 1) {
        const id = bufpage.pageGetItemId(page, off);
        var head: heapam.OffsetNumber = off;
        switch (id.lp_flags) {
            bufpage.LP_UNUSED, bufpage.LP_DEAD => continue,
            bufpage.LP_REDIRECT => head = @intCast(id.lp_off),
            bufpage.LP_NORMAL => {
                const hdr = heapam.headerOfConst(bufpage.pageGetItem(page, id));
                if (hdr.t_infomask2 & heapam.HEAP_ONLY_TUPLE != 0) continue;
            },
        }
        // Walk the HOT chain from head.
        var cur = head;
        var guard: usize = 0;
        while (cur >= bufpage.FirstOffsetNumber and cur <= max_off) {
            guard += 1;
            if (guard > bufpage.MaxOffsetNumber) break;
            const cid = bufpage.pageGetItemId(page, cur);
            if (cid.lp_flags != bufpage.LP_NORMAL) break;
            const hdr = heapam.headerOfConst(bufpage.pageGetItem(page, cid));
            const class = try satisfiesVacuum(heap, hdr, horizon, my_xid);
            if (class == .live or class == .recently_dead) {
                count += 1;
                break;
            }
            if (hdr.t_infomask2 & heapam.HEAP_HOT_UPDATED == 0) break;
            const ctid = heapam.tupleCtid(hdr);
            if (ctid.block != block or ctid.offset == cur) break;
            cur = ctid.offset;
        }
    }
    return count;
}

// ---------------------------------------------------------------------
// ANALYZE + in-memory statistics store
// ---------------------------------------------------------------------

pub const ColumnStat = struct {
    attno: i16,
    ndistinct: f64 = 0, // absolute estimate; 0 = unknown
    null_frac: f64 = 0,
};

pub const AnalyzeResult = struct {
    pages: u32 = 0,
    live_tuples: u64 = 0,
    sampled: u64 = 0,
    stats: []ColumnStat = &.{}, // owned by caller's allocator
};

const StatsKey = struct { db_oid: u32, rel_oid: u32 };
const Counter = struct {
    n_dead: i64 = 0, // dead-tuple estimate since last vacuum
    n_live: i64 = -1, // live estimate; -1 unknown
    n_mod_since_analyze: i64 = 0,
};

var store_lock: @import("../../storage/lmgr/lwlock.zig").Mutex = .{};
var stats_store: ?std.AutoHashMap(StatsKey, []ColumnStat) = null;
var counters: ?std.AutoHashMap(StatsKey, Counter) = null;
/// Global store allocator: process-lifetime (one cluster/process).
const store_alloc = std.heap.page_allocator;

fn statsMap() *std.AutoHashMap(StatsKey, []ColumnStat) {
    if (stats_store == null) stats_store = std.AutoHashMap(StatsKey, []ColumnStat).init(store_alloc);
    return &stats_store.?;
}
fn counterMap() *std.AutoHashMap(StatsKey, Counter) {
    if (counters == null) counters = std.AutoHashMap(StatsKey, Counter).init(store_alloc);
    return &counters.?;
}

pub fn storeStats(db_oid: u32, rel_oid: u32, stats: []const ColumnStat) void {
    store_lock.lock();
    defer store_lock.unlock();
    const copy = store_alloc.dupe(ColumnStat, stats) catch return;
    const map = statsMap();
    if (map.get(.{ .db_oid = db_oid, .rel_oid = rel_oid })) |old| store_alloc.free(old);
    map.put(.{ .db_oid = db_oid, .rel_oid = rel_oid }, copy) catch {
        store_alloc.free(copy);
    };
}

/// Copy of stored column stats for the planner; empty when ANALYZE
/// has not run on the relation in this process lifetime.
pub fn getStats(alloc: std.mem.Allocator, db_oid: u32, rel_oid: u32) []ColumnStat {
    store_lock.lock();
    defer store_lock.unlock();
    const found = statsMap().get(.{ .db_oid = db_oid, .rel_oid = rel_oid }) orelse return &.{};
    return alloc.dupe(ColumnStat, found) catch &.{};
}

/// Executor ModifyTable hooks (stats-lite counters).
pub fn noteInsert(db_oid: u32, rel_oid: u32) void {
    store_lock.lock();
    defer store_lock.unlock();
    const e = counterMap().getOrPut(.{ .db_oid = db_oid, .rel_oid = rel_oid }) catch return;
    if (!e.found_existing) e.value_ptr.* = .{};
    if (e.value_ptr.n_live >= 0) e.value_ptr.n_live += 1;
    e.value_ptr.n_mod_since_analyze += 1;
}
pub fn noteDead(db_oid: u32, rel_oid: u32) void {
    store_lock.lock();
    defer store_lock.unlock();
    const e = counterMap().getOrPut(.{ .db_oid = db_oid, .rel_oid = rel_oid }) catch return;
    if (!e.found_existing) e.value_ptr.* = .{};
    e.value_ptr.n_dead += 1;
    if (e.value_ptr.n_live > 0) e.value_ptr.n_live -= 1;
    e.value_ptr.n_mod_since_analyze += 1;
}
/// UPDATE: old version becomes dead, live count unchanged.
pub fn noteUpdate(db_oid: u32, rel_oid: u32) void {
    store_lock.lock();
    defer store_lock.unlock();
    const e = counterMap().getOrPut(.{ .db_oid = db_oid, .rel_oid = rel_oid }) catch return;
    if (!e.found_existing) e.value_ptr.* = .{};
    e.value_ptr.n_dead += 1;
    e.value_ptr.n_mod_since_analyze += 1;
}
pub fn noteVacuumed(db_oid: u32, rel_oid: u32, live_tuples: u64) void {
    store_lock.lock();
    defer store_lock.unlock();
    const e = counterMap().getOrPut(.{ .db_oid = db_oid, .rel_oid = rel_oid }) catch return;
    if (!e.found_existing) e.value_ptr.* = .{};
    e.value_ptr.n_dead = 0;
    e.value_ptr.n_live = @intCast(live_tuples);
}
pub fn noteAnalyzed(db_oid: u32, rel_oid: u32, live_tuples: u64) void {
    store_lock.lock();
    defer store_lock.unlock();
    const e = counterMap().getOrPut(.{ .db_oid = db_oid, .rel_oid = rel_oid }) catch return;
    if (!e.found_existing) e.value_ptr.* = .{};
    e.value_ptr.n_live = @intCast(live_tuples);
    e.value_ptr.n_mod_since_analyze = 0;
}
pub fn counterFor(db_oid: u32, rel_oid: u32) Counter {
    store_lock.lock();
    defer store_lock.unlock();
    return counterMap().get(.{ .db_oid = db_oid, .rel_oid = rel_oid }) orelse .{};
}

/// ANALYZE one relation: MVCC scan, reservoir-sample up to
/// `sample_target` rows, per-column null_frac + ndistinct estimate
/// (exact when the whole table fits in the sample; otherwise
/// distinct-in-sample scaled by total/sample, capped at total —
/// a simplification of PostgreSQL's estimator in analyze.c).
pub fn analyzeRelation(
    heap: *Heap,
    rel: HeapRel,
    snapshot: *const heapam.Snapshot,
    txn: heapam.TxnCtx,
    sample_target: usize,
) !AnalyzeResult {
    const alloc = heap.alloc;
    const desc = rel.desc();
    var result = AnalyzeResult{ .pages = try heapam.heapNblocks(heap, rel) };

    // Reservoir of encoded rows (one hash key per column per row).
    var sample: std.ArrayList([]?[]u8) = .empty;
    defer {
        for (sample.items) |row| {
            for (row) |cell| if (cell) |c| alloc.free(c);
            alloc.free(row);
        }
        sample.deinit(alloc);
    }
    var prng = std.Random.DefaultPrng.init(@intCast(xlog.nowSeconds() *% 2654435761 +% rel.rel.rd_id));
    const rand = prng.random();

    var scan = try heapam.heapBeginScan(heap, rel, snapshot, txn, .mvcc);
    defer scan.deinit();
    while (try scan.getNext()) |_| {
        result.live_tuples += 1;
        if (sample.items.len < sample_target) {
            try sample.append(alloc, try encodeRow(alloc, scan.values));
        } else if (sample_target > 0) {
            const j = rand.uintLessThan(u64, result.live_tuples);
            if (j < sample_target) {
                const row = sample.items[@intCast(j)];
                for (row) |cell| if (cell) |c| alloc.free(c);
                alloc.free(row);
                sample.items[@intCast(j)] = try encodeRow(alloc, scan.values);
            }
        }
    }
    result.sampled = sample.items.len;

    const stats = try alloc.alloc(ColumnStat, desc.natts);
    for (desc.attrs, 0..) |attr, i| {
        var nulls: u64 = 0;
        var distinct = std.StringHashMap(void).init(alloc);
        defer distinct.deinit();
        for (sample.items) |row| {
            if (row[i]) |cell| {
                try distinct.put(cell, {});
            } else nulls += 1;
        }
        const sampled_f: f64 = @floatFromInt(@max(result.sampled, 1));
        const distinct_f: f64 = @floatFromInt(distinct.count());
        var ndistinct: f64 = 0;
        if (result.live_tuples > 0 and result.sampled > 0) {
            if (result.sampled >= result.live_tuples) {
                ndistinct = distinct_f;
            } else {
                ndistinct = @min(distinct_f * @as(f64, @floatFromInt(result.live_tuples)) / sampled_f,
                    @as(f64, @floatFromInt(result.live_tuples)));
            }
        }
        stats[i] = .{
            .attno = attr.attnum,
            .ndistinct = ndistinct,
            .null_frac = @as(f64, @floatFromInt(nulls)) / sampled_f,
        };
    }
    result.stats = stats;
    return result;
}

fn encodeRow(alloc: std.mem.Allocator, values: []const Datum) ![]?[]u8 {
    const row = try alloc.alloc(?[]u8, values.len);
    errdefer alloc.free(row);
    for (values, row) |v, *out| {
        out.* = switch (v) {
            .null => null,
            .bool => |b| try alloc.dupe(u8, if (b) "b1" else "b0"),
            .int => |n| try std.fmt.allocPrint(alloc, "i{d}", .{n}),
            .float => |f| try std.fmt.allocPrint(alloc, "f{d}", .{@as(u64, @bitCast(f))}),
            .timestamp => |t| try std.fmt.allocPrint(alloc, "t{d}", .{t}),
            .bytes => |b| blk: {
                const buf = try alloc.alloc(u8, b.len + 1);
                buf[0] = 's';
                @memcpy(buf[1..], b);
                break :blk buf;
            },
        };
    }
    return row;
}
