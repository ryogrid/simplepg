//! Heap access method (design/02 §2.3/§2.6, design/03 §3–§5).
//!
//! Port of the relevant parts of PostgreSQL's
//! src/backend/access/heap/heapam.c + heapam_visibility.c +
//! heapam_handler.c (sequential scan), pruneheap.c (on-access pruning,
//! minimal), and storage/freespace (minimal FSM), for the simplepg
//! subset: READ COMMITTED only, no TOAST, no multixact (no FOR SHARE /
//! FK), no speculative insertion, no logical decoding.
//!
//! On-disk and WAL layouts verified against the REL_19_0 oracle:
//!   - HeapTupleHeaderData / infomask / infomask2:
//!     src/include/access/htup_details.h
//!   - xl_heap_insert/delete/update/lock/prune + info codes + flags:
//!     src/include/access/heapam_xlog.h; record assembly order and
//!     infobits computation: src/backend/access/heap/heapam.c
//!     (log_heap_insert/update, compute_infobits)
//!   - TM_Result: src/include/access/tableam.h
//!   - FSM categories: src/backend/storage/freespace/freespace.c
//!     (FSM_CAT_STEP = BLCKSZ/256 = 32, MaxFSMRequestSize =
//!     MaxHeapTupleSize = 8160); FSM page shape:
//!     src/include/storage/fsm_internals.h
//!
//! Documented deviations from PostgreSQL:
//!   - Tuple data is always included in INSERT/UPDATE WAL block data
//!     (XLH_*_CONTAINS_NEW_TUPLE set), as PostgreSQL does for logically
//!     logged relations; prefix/suffix compression of update tuple data
//!     is not done. Redo can consume either form.
//!   - Visibility-map maintenance (Phase 5): when PD_ALL_VISIBLE is
//!     cleared the VM bits are cleared under the heap lock and the VM
//!     buffer is registered in the same WAL record (insert/delete
//!     block 1, update blocks 2/3), as PostgreSQL.
//!   - FSM is a single-level map (bottom-level FSM pages only, no
//!     upper tree levels) stored in the _fsm fork with PostgreSQL's
//!     page shape; search is a linear scan of bottom-level leaves.
//!     The fork remains advisory/reconstructible, as in PostgreSQL.
//!   - Row-lock waits: heap_update/delete/lock_tuple do not block on
//!     a concurrent updater; they return TM_BeingModified and the
//!     caller (executor EvalPlanQual loop) waits/retries. This is the
//!     wait=false path of the PostgreSQL functions.
//!   - Combo CIDs are not generated: a tuple inserted and deleted by
//!     the same transaction stores cmax in t_cid (HEAP_COMBOCID clear);
//!     cmin is then unrecoverable, which only matters for same-
//!     transaction visibility of the pre-delete version — the tuple
//!     reads as deleted by own transaction, matching PostgreSQL's
//!     observable behavior for statements after the delete.
//!   - Pruning only collapses dead HOT chains and removes dead root
//!     tuples of HOT chains (redirect/dead/unused line pointers); it
//!     does not freeze, does not set VM bits, and does not reclaim
//!     space from non-HOT dead tuples (that is vacuum's job).

const std = @import("std");
const bufpage = @import("../../storage/page/bufpage.zig");
const bufmgr = @import("../../storage/buffer/bufmgr.zig");
const smgr_mod = @import("../../storage/smgr/smgr.zig");
const xlog = @import("../transam/xlog.zig");
const clog_mod = @import("../transam/clog.zig");
const xid_mod = @import("../transam/xid.zig");
const catalog = @import("../../catalog/catalog.zig");
const relcache = @import("../../utils/cache/relcache.zig");
const types = @import("../../utils/adt/types.zig");
const Datum = @import("../../utils/adt/datum.zig").Datum;
pub const visibilitymap = @import("visibilitymap.zig");

pub const TransactionId = xid_mod.TransactionId;
pub const InvalidTransactionId = xid_mod.InvalidTransactionId;
pub const BlockNumber = smgr_mod.BlockNumber;
pub const InvalidBlockNumber = smgr_mod.InvalidBlockNumber;
pub const OffsetNumber = bufpage.OffsetNumber;
pub const Snapshot = xid_mod.Snapshot;
pub const TupleDesc = relcache.TupleDesc;
pub const Relation = relcache.Relation;

pub const BLCKSZ = bufpage.BLCKSZ;
/// MaxHeapTupleSize (htup.h): BLCKSZ - MAXALIGN(SizeOfPageHeaderData +
/// sizeof(ItemIdData)) = 8192 - 32.
pub const MaxHeapTupleSize: usize = BLCKSZ - bufpage.maxAlign(bufpage.SizeOfPageHeaderData + @sizeOf(bufpage.ItemIdData));

// ---------------------------------------------------------------------
// Tuple header (htup_details.h)
// ---------------------------------------------------------------------

/// ItemPointerData: 6 bytes on disk (block u32 + offset u16).
pub const ItemPointer = struct {
    block: BlockNumber = InvalidBlockNumber,
    offset: OffsetNumber = bufpage.InvalidOffsetNumber,

    pub fn eql(a: ItemPointer, b: ItemPointer) bool {
        return a.block == b.block and a.offset == b.offset;
    }
    pub fn isValid(self: ItemPointer) bool {
        return self.block != InvalidBlockNumber and self.offset != bufpage.InvalidOffsetNumber;
    }
};

/// HeapTupleHeaderData. Field offsets match PostgreSQL exactly;
/// SizeofHeapTupleHeader (offset of t_bits) is 23, although the extern
/// struct's @sizeOf rounds up to 24 for alignment. Always use
/// SizeofHeapTupleHeader for on-disk arithmetic.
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

pub const SizeofHeapTupleHeader: usize = 23;

comptime {
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_xmin") == 0);
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_xmax") == 4);
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_cid") == 8);
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_ctid_block") == 12);
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_ctid_offset") == 16);
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_infomask2") == 18);
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_infomask") == 20);
    std.debug.assert(@offsetOf(HeapTupleHeaderData, "t_hoff") == 22);
    std.debug.assert(MaxHeapTupleSize == 8160);
}

// t_infomask bits (htup_details.h)
pub const HEAP_HASNULL: u16 = 0x0001;
pub const HEAP_HASVARWIDTH: u16 = 0x0002;
pub const HEAP_HASEXTERNAL: u16 = 0x0004;
pub const HEAP_HASOID_OLD: u16 = 0x0008;
pub const HEAP_XMAX_KEYSHR_LOCK: u16 = 0x0010;
pub const HEAP_COMBOCID: u16 = 0x0020;
pub const HEAP_XMAX_EXCL_LOCK: u16 = 0x0040;
pub const HEAP_XMAX_LOCK_ONLY: u16 = 0x0080;
pub const HEAP_XMAX_SHR_LOCK: u16 = HEAP_XMAX_EXCL_LOCK | HEAP_XMAX_KEYSHR_LOCK;
pub const HEAP_LOCK_MASK: u16 = HEAP_XMAX_SHR_LOCK | HEAP_XMAX_EXCL_LOCK | HEAP_XMAX_KEYSHR_LOCK;
pub const HEAP_XMIN_COMMITTED: u16 = 0x0100;
pub const HEAP_XMIN_INVALID: u16 = 0x0200;
pub const HEAP_XMIN_FROZEN: u16 = HEAP_XMIN_COMMITTED | HEAP_XMIN_INVALID;
pub const HEAP_XMAX_COMMITTED: u16 = 0x0400;
pub const HEAP_XMAX_INVALID: u16 = 0x0800;
pub const HEAP_XMAX_IS_MULTI: u16 = 0x1000;
pub const HEAP_UPDATED: u16 = 0x2000;
pub const HEAP_MOVED_OFF: u16 = 0x4000;
pub const HEAP_MOVED_IN: u16 = 0x8000;
pub const HEAP_XACT_MASK: u16 = 0xFFF0;
/// Bits cleared whenever t_xmax is reassigned (HEAP_XMAX_BITS).
pub const HEAP_XMAX_BITS: u16 = HEAP_XMAX_COMMITTED | HEAP_XMAX_INVALID |
    HEAP_XMAX_IS_MULTI | HEAP_LOCK_MASK | HEAP_XMAX_LOCK_ONLY;

// t_infomask2 bits (htup_details.h)
pub const HEAP_NATTS_MASK: u16 = 0x07FF;
pub const HEAP_KEYS_UPDATED: u16 = 0x2000;
pub const HEAP_HOT_UPDATED: u16 = 0x4000;
pub const HEAP_ONLY_TUPLE: u16 = 0x8000;
pub const HEAP2_XACT_MASK: u16 = 0xE000;

pub fn headerOf(tuple: []u8) *HeapTupleHeaderData {
    std.debug.assert(tuple.len >= SizeofHeapTupleHeader);
    return @ptrCast(@alignCast(tuple.ptr));
}
pub fn headerOfConst(tuple: []const u8) *const HeapTupleHeaderData {
    std.debug.assert(tuple.len >= SizeofHeapTupleHeader);
    return @ptrCast(@alignCast(tuple.ptr));
}
pub fn tupleCtid(hdr: *const HeapTupleHeaderData) ItemPointer {
    return .{ .block = hdr.t_ctid_block, .offset = hdr.t_ctid_offset };
}
pub fn setTupleCtid(hdr: *HeapTupleHeaderData, tid: ItemPointer) void {
    hdr.t_ctid_block = tid.block;
    hdr.t_ctid_offset = tid.offset;
}
pub fn xminFrozen(hdr: *const HeapTupleHeaderData) bool {
    return hdr.t_infomask & HEAP_XMIN_FROZEN == HEAP_XMIN_FROZEN;
}
/// HeapTupleHeaderGetXmin: frozen tuples report FrozenTransactionId.
pub fn tupleXmin(hdr: *const HeapTupleHeaderData) TransactionId {
    return if (xminFrozen(hdr)) xid_mod.FrozenTransactionId else hdr.t_xmin;
}
/// HEAP_XMAX_IS_LOCKED_ONLY (htup_details.h).
pub fn xmaxIsLockedOnly(infomask: u16) bool {
    return infomask & HEAP_XMAX_LOCK_ONLY != 0 or
        (infomask & (HEAP_XMAX_IS_MULTI | HEAP_LOCK_MASK)) == HEAP_XMAX_EXCL_LOCK;
}

// ---------------------------------------------------------------------
// WAL record layouts (heapam_xlog.h). Sizes are the PostgreSQL
// SizeOf* macros (offsetof last field + its size), which can be
// smaller than @sizeOf of the extern struct.
// ---------------------------------------------------------------------

pub const XLOG_HEAP_INSERT: u8 = 0x00;
pub const XLOG_HEAP_DELETE: u8 = 0x10;
pub const XLOG_HEAP_UPDATE: u8 = 0x20;
pub const XLOG_HEAP_TRUNCATE: u8 = 0x30;
pub const XLOG_HEAP_HOT_UPDATE: u8 = 0x40;
pub const XLOG_HEAP_CONFIRM: u8 = 0x50;
pub const XLOG_HEAP_LOCK: u8 = 0x60;
pub const XLOG_HEAP_INPLACE: u8 = 0x70;
pub const XLOG_HEAP_OPMASK: u8 = 0x70;
pub const XLOG_HEAP_INIT_PAGE: u8 = 0x80;

pub const XLOG_HEAP2_REWRITE: u8 = 0x00;
pub const XLOG_HEAP2_PRUNE_ON_ACCESS: u8 = 0x10;
pub const XLOG_HEAP2_PRUNE_VACUUM_SCAN: u8 = 0x20;
pub const XLOG_HEAP2_PRUNE_VACUUM_CLEANUP: u8 = 0x30;
pub const XLOG_HEAP2_MULTI_INSERT: u8 = 0x50;
pub const XLOG_HEAP2_LOCK_UPDATED: u8 = 0x60;
pub const XLOG_HEAP2_NEW_CID: u8 = 0x70;

pub const XLH_INSERT_ALL_VISIBLE_CLEARED: u8 = 1 << 0;
pub const XLH_INSERT_LAST_IN_MULTI: u8 = 1 << 1;
pub const XLH_INSERT_IS_SPECULATIVE: u8 = 1 << 2;
pub const XLH_INSERT_CONTAINS_NEW_TUPLE: u8 = 1 << 3;
pub const XLH_INSERT_ON_TOAST_RELATION: u8 = 1 << 4;
pub const XLH_INSERT_ALL_FROZEN_SET: u8 = 1 << 5;

pub const XLH_UPDATE_OLD_ALL_VISIBLE_CLEARED: u8 = 1 << 0;
pub const XLH_UPDATE_NEW_ALL_VISIBLE_CLEARED: u8 = 1 << 1;
pub const XLH_UPDATE_CONTAINS_OLD_TUPLE: u8 = 1 << 2;
pub const XLH_UPDATE_CONTAINS_OLD_KEY: u8 = 1 << 3;
pub const XLH_UPDATE_CONTAINS_NEW_TUPLE: u8 = 1 << 4;
pub const XLH_UPDATE_PREFIX_FROM_OLD: u8 = 1 << 5;
pub const XLH_UPDATE_SUFFIX_FROM_OLD: u8 = 1 << 6;

pub const XLH_DELETE_ALL_VISIBLE_CLEARED: u8 = 1 << 0;
pub const XLH_DELETE_CONTAINS_OLD_TUPLE: u8 = 1 << 1;
pub const XLH_DELETE_CONTAINS_OLD_KEY: u8 = 1 << 2;
pub const XLH_DELETE_IS_SUPER: u8 = 1 << 3;
pub const XLH_DELETE_IS_PARTITION_MOVE: u8 = 1 << 4;
pub const XLH_DELETE_NO_LOGICAL: u8 = 1 << 5;

pub const XLH_LOCK_ALL_FROZEN_CLEARED: u8 = 0x01;

// infobits_set flags (heapam_xlog.h)
pub const XLHL_XMAX_IS_MULTI: u8 = 0x01;
pub const XLHL_XMAX_LOCK_ONLY: u8 = 0x02;
pub const XLHL_XMAX_EXCL_LOCK: u8 = 0x04;
pub const XLHL_XMAX_KEYSHR_LOCK: u8 = 0x08;
pub const XLHL_KEYS_UPDATED: u8 = 0x10;

// xl_heap_prune flags (heapam_xlog.h)
pub const XLHP_IS_CATALOG_REL: u16 = 1 << 1;
pub const XLHP_CLEANUP_LOCK: u16 = 1 << 2;
pub const XLHP_HAS_CONFLICT_HORIZON: u16 = 1 << 3;
pub const XLHP_HAS_FREEZE_PLANS: u16 = 1 << 4;
pub const XLHP_HAS_REDIRECTIONS: u16 = 1 << 5;
pub const XLHP_HAS_DEAD_ITEMS: u16 = 1 << 6;
pub const XLHP_HAS_NOW_UNUSED_ITEMS: u16 = 1 << 7;
pub const XLHP_VM_ALL_VISIBLE: u16 = 1 << 8;
pub const XLHP_VM_ALL_FROZEN: u16 = 1 << 9;

pub const XlHeapHeader = extern struct {
    t_infomask2: u16,
    t_infomask: u16,
    t_hoff: u8,
};
pub const SizeOfHeapHeader: usize = 5;

pub const XlHeapInsert = extern struct {
    offnum: OffsetNumber,
    flags: u8,
};
pub const SizeOfHeapInsert: usize = 3;

pub const XlHeapDelete = extern struct {
    xmax: TransactionId,
    offnum: OffsetNumber,
    infobits_set: u8,
    flags: u8,
};
pub const SizeOfHeapDelete: usize = 8;

pub const XlHeapUpdate = extern struct {
    old_xmax: TransactionId,
    old_offnum: OffsetNumber,
    old_infobits_set: u8,
    flags: u8,
    new_xmax: TransactionId,
    new_offnum: OffsetNumber,
};
pub const SizeOfHeapUpdate: usize = 14;

pub const XlHeapLock = extern struct {
    xmax: TransactionId,
    offnum: OffsetNumber,
    infobits_set: u8,
    flags: u8,
};
pub const SizeOfHeapLock: usize = 8;

pub const XlHeapPrune = extern struct {
    flags: u16,
};
pub const SizeOfHeapPrune: usize = 2;

comptime {
    std.debug.assert(@offsetOf(XlHeapHeader, "t_hoff") + 1 == SizeOfHeapHeader);
    std.debug.assert(@offsetOf(XlHeapInsert, "flags") + 1 == SizeOfHeapInsert);
    std.debug.assert(@offsetOf(XlHeapDelete, "flags") + 1 == SizeOfHeapDelete);
    std.debug.assert(@offsetOf(XlHeapUpdate, "new_offnum") + 2 == SizeOfHeapUpdate);
    std.debug.assert(@offsetOf(XlHeapUpdate, "new_xmax") == 8);
    std.debug.assert(@offsetOf(XlHeapLock, "flags") + 1 == SizeOfHeapLock);
    std.debug.assert(@offsetOf(XlHeapPrune, "flags") + 2 == SizeOfHeapPrune);
}

/// compute_infobits (heapam.c).
pub fn computeInfobits(infomask: u16, infomask2: u16) u8 {
    var bits: u8 = 0;
    if (infomask & HEAP_XMAX_IS_MULTI != 0) bits |= XLHL_XMAX_IS_MULTI;
    if (infomask & HEAP_XMAX_LOCK_ONLY != 0) bits |= XLHL_XMAX_LOCK_ONLY;
    if (infomask & HEAP_XMAX_EXCL_LOCK != 0) bits |= XLHL_XMAX_EXCL_LOCK;
    if (infomask & HEAP_XMAX_KEYSHR_LOCK != 0) bits |= XLHL_XMAX_KEYSHR_LOCK;
    if (infomask2 & HEAP_KEYS_UPDATED != 0) bits |= XLHL_KEYS_UPDATED;
    return bits;
}

// ---------------------------------------------------------------------
// Tuple formation / deforming against a TupleDesc.
// Generalization of catalog.formTuple (which is bootstrap-frozen and
// CatalogDef-shaped); byte layout is identical.
// ---------------------------------------------------------------------

pub const FormError = error{
    UnknownType,
    RowTooBig,
    ExternalToastUnsupported,
    CorruptTuple,
};

fn attAlign(typalign: u8) usize {
    return switch (typalign) {
        'c' => 1,
        's' => 2,
        'i' => 4,
        'd' => 8,
        else => 1,
    };
}
fn alignUp(v: usize, a: usize) usize {
    return (v + a - 1) & ~(a - 1);
}

/// Types whose varlena payload is a complete pre-formed on-disk image
/// in the Datum bytes (catalog-internal; see catalog.formTuple).
fn isPreformedVarlena(oid: types.Oid) bool {
    return oid == catalog.INT2VECTOROID or oid == catalog.OIDVECTOROID or
        oid == catalog.PG_NODE_TREEOID or oid == catalog.ANYARRAYOID;
}

/// heap_form_tuple equivalent. Header transaction fields are left
/// zeroed except t_infomask/t_infomask2/t_hoff and the null bitmap;
/// heap_insert/update stamp xmin/xmax/cid/ctid. Caller owns result.
pub fn formTuple(alloc: std.mem.Allocator, desc: TupleDesc, values: []const Datum) ![]u8 {
    std.debug.assert(values.len == desc.natts);
    const natts = desc.natts;
    const bitmap_len = (natts + 7) / 8;
    const hoff = alignUp(SizeofHeapTupleHeader + bitmap_len, bufpage.MAXALIGN);
    var buf = try std.ArrayList(u8).initCapacity(alloc, hoff + 256);
    errdefer buf.deinit(alloc);
    try buf.appendNTimes(alloc, 0, hoff);
    var has_null = false;
    var has_varwidth = false;
    for (desc.attrs, values, 0..) |attr, val, i| {
        if (val.isNull() or attr.attisdropped) {
            has_null = true;
            continue;
        }
        buf.items[SizeofHeapTupleHeader + i / 8] |= @as(u8, 1) << @intCast(i % 8);
        const ti = catalog.typeInfo(attr.atttypid) orelse return error.UnknownType;
        if (ti.typlen == -1) has_varwidth = true;
        const payload_len: usize = if (ti.typlen == -1) val.bytes.len else @intCast(ti.typlen);
        // 1-byte short varlena header is byte-aligned in PostgreSQL
        // (att_addlength_datum / fill_val short-form rule).
        const short_form = ti.typlen == -1 and payload_len + 1 <= 126 and
            !isPreformedVarlena(attr.atttypid);
        const a: usize = if (short_form) 1 else attAlign(ti.typalign);
        const padded = alignUp(buf.items.len, a);
        try buf.appendNTimes(alloc, 0, padded - buf.items.len);
        switch (attr.atttypid) {
            types.BOOLOID => try buf.append(alloc, if (val.bool) 1 else 0),
            types.CHAROID => try buf.append(alloc, if (val.bytes.len > 0) val.bytes[0] else 0),
            types.NAMEOID => {
                var namebuf: [64]u8 = @splat(0);
                const n = @min(val.bytes.len, 63);
                @memcpy(namebuf[0..n], val.bytes[0..n]);
                try buf.appendSlice(alloc, &namebuf);
            },
            types.INT2OID => try appendInt(&buf, alloc, i16, @intCast(val.int)),
            types.INT4OID => try appendInt(&buf, alloc, i32, @intCast(val.int)),
            types.INT8OID => try appendInt(&buf, alloc, i64, val.int),
            types.TIMESTAMPOID, types.TIMESTAMPTZOID => try appendInt(&buf, alloc, i64, switch (val) {
                .timestamp => |t| t,
                .int => |v| v, // catalog seed rows carry timestamps as int
                else => unreachable,
            }),
            types.OIDOID, catalog.REGPROCOID, catalog.XIDOID => try appendInt(&buf, alloc, u32, @intCast(val.int)),
            types.FLOAT4OID => try appendInt(&buf, alloc, u32, @bitCast(@as(f32, @floatCast(val.float)))),
            types.FLOAT8OID => try appendInt(&buf, alloc, u64, @bitCast(val.float)),
            else => {
                if (ti.typlen != -1) return error.UnknownType;
                if (short_form) {
                    try buf.append(alloc, @intCast(((payload_len + 1) << 1) | 1));
                    try buf.appendSlice(alloc, val.bytes);
                } else if (isPreformedVarlena(attr.atttypid)) {
                    try buf.appendSlice(alloc, val.bytes);
                } else {
                    const total: u32 = @intCast(payload_len + 4);
                    try appendInt(&buf, alloc, u32, total << 2); // 4B uncompressed
                    try buf.appendSlice(alloc, val.bytes);
                }
            },
        }
    }
    if (buf.items.len > MaxHeapTupleSize) return error.RowTooBig;
    const hdr = headerOf(buf.items);
    hdr.t_infomask2 = @intCast(natts & HEAP_NATTS_MASK);
    var infomask: u16 = HEAP_XMAX_INVALID;
    if (has_null) infomask |= HEAP_HASNULL;
    if (has_varwidth) infomask |= HEAP_HASVARWIDTH;
    hdr.t_infomask = infomask;
    hdr.t_hoff = @intCast(hoff);
    return buf.toOwnedSlice(alloc);
}

fn appendInt(buf: *std.ArrayList(u8), alloc: std.mem.Allocator, comptime T: type, v: T) !void {
    var tmp: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &tmp, v, .little);
    try buf.appendSlice(alloc, &tmp);
}

/// heap_deform_tuple equivalent: fill `values` (len == desc.natts).
/// Bytes Datums slice into `tuple` (design/06 §8 lifetime rule: valid
/// while the source page stays pinned). Attributes beyond the tuple's
/// stored natts, dropped attributes, and bitmap-nulls deform as NULL.
pub fn deformTuple(desc: TupleDesc, tuple: []const u8, values: []Datum) FormError!void {
    std.debug.assert(values.len == desc.natts);
    const hdr = headerOfConst(tuple);
    const stored_natts: usize = hdr.t_infomask2 & HEAP_NATTS_MASK;
    const has_null = hdr.t_infomask & HEAP_HASNULL != 0;
    var off: usize = hdr.t_hoff;
    for (desc.attrs, 0..) |attr, i| {
        values[i] = Datum.null_datum;
        if (i >= stored_natts or attr.attisdropped) continue;
        if (has_null and tuple[SizeofHeapTupleHeader + i / 8] & (@as(u8, 1) << @intCast(i % 8)) == 0)
            continue;
        const ti = catalog.typeInfo(attr.atttypid) orelse return error.UnknownType;
        if (ti.typlen == -1) {
            // Varlena: 1-byte short, 4-byte uncompressed; compressed /
            // external (TOAST) headers are a clean error (no TOAST).
            if (off >= tuple.len) return error.CorruptTuple;
            const first = tuple[off];
            if (first & 1 == 1) {
                const total: usize = first >> 1;
                if (total < 1 or off + total > tuple.len) return error.CorruptTuple;
                values[i] = Datum.fromBytes(tuple[off + 1 .. off + total]);
                off += total;
            } else {
                off = alignUp(off, attAlign(ti.typalign));
                if (off + 4 > tuple.len) return error.CorruptTuple;
                const word = std.mem.readInt(u32, tuple[off..][0..4], .little);
                if (word & 3 == 2) return error.ExternalToastUnsupported; // 4B compressed / 1B external tag space
                const total: usize = word >> 2;
                if (total < 4 or off + total > tuple.len) return error.CorruptTuple;
                values[i] = if (isPreformedVarlena(attr.atttypid))
                    Datum.fromBytes(tuple[off .. off + total])
                else
                    Datum.fromBytes(tuple[off + 4 .. off + total]);
                off += total;
            }
            continue;
        }
        off = alignUp(off, attAlign(ti.typalign));
        const len: usize = @intCast(ti.typlen);
        if (off + len > tuple.len) return error.CorruptTuple;
        const raw = tuple[off .. off + len];
        values[i] = switch (attr.atttypid) {
            types.BOOLOID => Datum.fromBool(raw[0] != 0),
            types.CHAROID => Datum.fromBytes(raw[0..1]),
            types.NAMEOID => Datum.fromBytes(raw[0 .. std.mem.indexOfScalar(u8, raw, 0) orelse raw.len]),
            types.INT2OID => Datum.fromInt(std.mem.readInt(i16, raw[0..2], .little)),
            types.INT4OID => Datum.fromInt(std.mem.readInt(i32, raw[0..4], .little)),
            types.INT8OID => Datum.fromInt(std.mem.readInt(i64, raw[0..8], .little)),
            types.TIMESTAMPOID, types.TIMESTAMPTZOID => Datum.fromTimestamp(std.mem.readInt(i64, raw[0..8], .little)),
            types.OIDOID, catalog.REGPROCOID, catalog.XIDOID => Datum.fromInt(std.mem.readInt(u32, raw[0..4], .little)),
            types.FLOAT4OID => Datum.fromFloat(@as(f32, @bitCast(std.mem.readInt(u32, raw[0..4], .little)))),
            types.FLOAT8OID => Datum.fromFloat(@bitCast(std.mem.readInt(u64, raw[0..8], .little))),
            else => return error.UnknownType,
        };
        off += len;
    }
}

// ---------------------------------------------------------------------
// Visibility (heapam_visibility.c, design/03 §3)
// ---------------------------------------------------------------------

/// TM_Result (tableam.h).
pub const TM_Result = enum {
    ok, // TM_Ok
    invisible, // TM_Invisible
    self_modified, // TM_SelfModified
    updated, // TM_Updated
    deleted, // TM_Deleted
    being_modified, // TM_BeingModified
    would_block, // TM_WouldBlock
};

/// TM_FailureData subset the EvalPlanQual loop needs: where the newer
/// version is, who modified it, and (self-modified) the command id.
pub const TM_FailureData = struct {
    ctid: ItemPointer = .{},
    xmax: TransactionId = InvalidTransactionId,
    cmax: u32 = 0,
};

/// Per-backend visibility context: own XID (Invalid if none assigned)
/// and current command id. CLOG access goes through Heap.
pub const TxnCtx = struct {
    xid: TransactionId = InvalidTransactionId,
    cid: u32 = 0,
};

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

    pub fn needsBackup(self: *Heap, page: []const u8) bool {
        if (!self.full_page_writes) return false;
        const pd_lsn = bufpage.header(@constCast(page)).pd_lsn;
        return pd_lsn < self.redo_lsn.load(.acquire);
    }

    fn clogCommitted(self: *Heap, xid: TransactionId) !bool {
        return self.clog.didCommit(xid);
    }
    fn clogAborted(self: *Heap, xid: TransactionId) !bool {
        return self.clog.didAbort(xid);
    }

    /// SetHintBits: cache a final CLOG answer in the tuple header.
    /// Not WAL-logged (reconstructible). Caller holds the buffer
    /// content lock (share or exclusive) and passes the buffer so the
    /// page can be marked dirty.
    fn setHintBits(self: *Heap, buf: bufmgr.Buffer, hdr: *HeapTupleHeaderData, infomask: u16) void {
        if (hdr.t_infomask & infomask == infomask) return;
        hdr.t_infomask |= infomask;
        self.pool.markBufferDirty(buf);
    }

    /// HeapTupleSatisfiesMVCC (heapam_visibility.c). `buf` is the
    /// pinned buffer holding the tuple, for hint-bit dirty marking;
    /// pass InvalidBuffer for a detached copy (no hints written).
    /// Snapshot bounds are checked before hint bits on the delete
    /// side, exactly as PostgreSQL (design/03 §3).
    pub fn satisfiesMVCC(
        self: *Heap,
        hdr: *HeapTupleHeaderData,
        snapshot: *const Snapshot,
        txn: TxnCtx,
        buf: bufmgr.Buffer,
    ) !bool {
        // Insert side.
        if (hdr.t_infomask & HEAP_XMIN_INVALID != 0 and !xminFrozen(hdr))
            return false;
        if (txn.xid != InvalidTransactionId and hdr.t_xmin == txn.xid and !xminFrozen(hdr)) {
            // Inserted by own transaction: visible iff inserted by an
            // earlier command (t_cmin < curcid), unless also deleted
            // by own transaction at an earlier command.
            if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId) {
                return hdr.t_cid < snapshot.curcid;
            }
            if (hdr.t_xmax == txn.xid) {
                if (xmaxIsLockedOnly(hdr.t_infomask)) return hdr.t_cid < snapshot.curcid;
                // Deleted/updated by own transaction; t_cid holds cmax
                // (no combo CID, see header note).
                return hdr.t_cid >= snapshot.curcid;
            }
            // Locked/deleted by someone else after our insert: fall
            // through to delete side with insert considered visible.
            if (hdr.t_cid >= snapshot.curcid) return false;
        } else if (xminFrozen(hdr) or hdr.t_infomask & HEAP_XMIN_COMMITTED != 0) {
            // Insert committed for everyone; proceed to delete side.
        } else {
            if (xid_mod.transactionIdFollowsOrEquals(hdr.t_xmin, snapshot.xmax))
                return false; // inserted after snapshot
            if (snapshot.xidInProgress(hdr.t_xmin))
                return false; // inserter running at snapshot time
            if (try self.clogCommitted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer)
                    self.setHintBits(buf, hdr, HEAP_XMIN_COMMITTED);
            } else if (try self.clogAborted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer)
                    self.setHintBits(buf, hdr, HEAP_XMIN_INVALID);
                return false;
            } else {
                return false; // still in progress (snapshot race)
            }
        }

        // Delete side.
        if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
            return true;
        if (xmaxIsLockedOnly(hdr.t_infomask))
            return true; // locker, not deleter
        if (txn.xid != InvalidTransactionId and hdr.t_xmax == txn.xid) {
            // Deleted by own transaction iff cmax < curcid. (If we
            // also inserted it, handled above.)
            return hdr.t_cid >= snapshot.curcid;
        }
        // Snapshot bounds first: a deleter that was running at
        // snapshot time, or started after it, does not hide the row
        // from this snapshot even if it has since committed.
        if (xid_mod.transactionIdFollowsOrEquals(hdr.t_xmax, snapshot.xmax))
            return true;
        if (snapshot.xidInProgress(hdr.t_xmax))
            return true;
        if (hdr.t_infomask & HEAP_XMAX_COMMITTED != 0)
            return false;
        if (try self.clogCommitted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer)
                self.setHintBits(buf, hdr, HEAP_XMAX_COMMITTED);
            return false;
        }
        if (try self.clogAborted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer)
                self.setHintBits(buf, hdr, HEAP_XMAX_INVALID);
            return true;
        }
        return true; // deleter still in progress
    }

    /// HeapTupleSatisfiesSelf: visible to own transaction's latest
    /// command state (catalog scans). No snapshot.
    pub fn satisfiesSelf(self: *Heap, hdr: *HeapTupleHeaderData, txn: TxnCtx, buf: bufmgr.Buffer) !bool {
        if (hdr.t_infomask & HEAP_XMIN_INVALID != 0 and !xminFrozen(hdr))
            return false;
        if (txn.xid != InvalidTransactionId and hdr.t_xmin == txn.xid and !xminFrozen(hdr)) {
            if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
                return hdr.t_cid < txn.cid;
            if (hdr.t_xmax == txn.xid) {
                if (xmaxIsLockedOnly(hdr.t_infomask)) return hdr.t_cid < txn.cid;
                return hdr.t_cid >= txn.cid;
            }
            if (hdr.t_cid >= txn.cid) return false;
        } else if (!xminFrozen(hdr) and hdr.t_infomask & HEAP_XMIN_COMMITTED == 0) {
            if (try self.clogCommitted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMIN_COMMITTED);
            } else if (try self.clogAborted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMIN_INVALID);
                return false;
            } else return false;
        }
        if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
            return true;
        if (xmaxIsLockedOnly(hdr.t_infomask)) return true;
        if (txn.xid != InvalidTransactionId and hdr.t_xmax == txn.xid)
            return hdr.t_cid >= txn.cid;
        if (hdr.t_infomask & HEAP_XMAX_COMMITTED != 0) return false;
        if (try self.clogCommitted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMAX_COMMITTED);
            return false;
        }
        if (try self.clogAborted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMAX_INVALID);
            return true;
        }
        return true;
    }

    /// HeapTupleSatisfiesAny: every physically present tuple.
    pub fn satisfiesAny(hdr: *const HeapTupleHeaderData) bool {
        _ = hdr;
        return true;
    }

    pub const DirtyResult = struct {
        visible: bool,
        /// XID of the in-progress inserter/deleter/locker, if any
        /// (HeapTupleSatisfiesDirty's xmax output for lock waits).
        xmax: TransactionId = InvalidTransactionId,
    };

    /// HeapTupleSatisfiesDirty: dirty read for the row-lock path;
    /// reports the XID to wait for when the tuple is being modified.
    pub fn satisfiesDirty(self: *Heap, hdr: *HeapTupleHeaderData, txn: TxnCtx, buf: bufmgr.Buffer) !DirtyResult {
        if (hdr.t_infomask & HEAP_XMIN_INVALID != 0 and !xminFrozen(hdr))
            return .{ .visible = false };
        if (txn.xid != InvalidTransactionId and hdr.t_xmin == txn.xid and !xminFrozen(hdr)) {
            if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
                return .{ .visible = hdr.t_cid < txn.cid };
            if (hdr.t_xmax == txn.xid) {
                if (xmaxIsLockedOnly(hdr.t_infomask)) return .{ .visible = hdr.t_cid < txn.cid };
                return .{ .visible = hdr.t_cid >= txn.cid };
            }
            if (hdr.t_cid >= txn.cid) return .{ .visible = false };
        } else if (!xminFrozen(hdr) and hdr.t_infomask & HEAP_XMIN_COMMITTED == 0) {
            if (try self.clogCommitted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMIN_COMMITTED);
            } else if (try self.clogAborted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMIN_INVALID);
                return .{ .visible = false };
            } else {
                return .{ .visible = true, .xmax = hdr.t_xmin };
            }
        }
        if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
            return .{ .visible = true };
        if (txn.xid != InvalidTransactionId and hdr.t_xmax == txn.xid) {
            if (xmaxIsLockedOnly(hdr.t_infomask)) return .{ .visible = true };
            return .{ .visible = hdr.t_cid >= txn.cid };
        }
        if (hdr.t_infomask & HEAP_XMAX_COMMITTED != 0) {
            return .{ .visible = xmaxIsLockedOnly(hdr.t_infomask) };
        }
        if (try self.clogCommitted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMAX_COMMITTED);
            return .{ .visible = xmaxIsLockedOnly(hdr.t_infomask) };
        }
        if (try self.clogAborted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMAX_INVALID);
            return .{ .visible = true };
        }
        // Deleter/locker in progress: visible, but caller must wait.
        return .{ .visible = true, .xmax = hdr.t_xmax };
    }

    /// HeapTupleSatisfiesUpdate: may this transaction update/delete/
    /// lock the tuple? Drives heap_update/delete/lock_tuple.
    pub fn satisfiesUpdate(
        self: *Heap,
        hdr: *HeapTupleHeaderData,
        self_tid: ItemPointer,
        txn: TxnCtx,
        buf: bufmgr.Buffer,
        tmfd: *TM_FailureData,
    ) !TM_Result {
        tmfd.* = .{ .ctid = tupleCtid(hdr), .xmax = hdr.t_xmax };
        // Insert side: tuple must be visible to us at all.
        if (hdr.t_infomask & HEAP_XMIN_INVALID != 0 and !xminFrozen(hdr))
            return .invisible;
        if (txn.xid != InvalidTransactionId and hdr.t_xmin == txn.xid and !xminFrozen(hdr)) {
            if (hdr.t_cid >= txn.cid and
                (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId or hdr.t_xmax != txn.xid))
                return .invisible; // inserted by current command
        } else if (!xminFrozen(hdr) and hdr.t_infomask & HEAP_XMIN_COMMITTED == 0) {
            if (try self.clogCommitted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMIN_COMMITTED);
            } else if (try self.clogAborted(hdr.t_xmin)) {
                if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMIN_INVALID);
                return .invisible;
            } else {
                tmfd.xmax = hdr.t_xmin;
                return .being_modified; // inserter still running
            }
        }
        // Delete/lock side.
        if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
            return .ok;
        if (txn.xid != InvalidTransactionId and hdr.t_xmax == txn.xid) {
            if (xmaxIsLockedOnly(hdr.t_infomask)) return .ok; // we hold the lock
            tmfd.cmax = hdr.t_cid;
            return .self_modified;
        }
        if (hdr.t_infomask & HEAP_XMAX_COMMITTED != 0) {
            if (xmaxIsLockedOnly(hdr.t_infomask)) return .ok;
            return if (tupleCtid(hdr).eql(self_tid)) .deleted else .updated;
        }
        if (try self.clogCommitted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMAX_COMMITTED);
            if (xmaxIsLockedOnly(hdr.t_infomask)) return .ok;
            return if (tupleCtid(hdr).eql(self_tid)) .deleted else .updated;
        }
        if (try self.clogAborted(hdr.t_xmax)) {
            if (buf != bufmgr.InvalidBuffer) self.setHintBits(buf, hdr, HEAP_XMAX_INVALID);
            return .ok;
        }
        return .being_modified;
    }
};

// ---------------------------------------------------------------------
// Relation handle + FSM (freespace.c, minimal single-level)
// ---------------------------------------------------------------------

/// What heap operations need beyond the relcache descriptor: where
/// the files are, and which attributes are indexed (for the HOT
/// decision; attnums, 1-based). Index AM integration fills this in.
pub const HeapRel = struct {
    rel: *const Relation,
    locator: smgr_mod.RelFileLocator,
    indexed_atts: []const u16 = &.{},

    pub fn desc(self: HeapRel) TupleDesc {
        return self.rel.rd_att;
    }
    fn isIndexed(self: HeapRel, attnum: u16) bool {
        for (self.indexed_atts) |a| if (a == attnum) return true;
        return false;
    }
};

/// FSM category conversion (freespace.c): 1 byte per heap page,
/// category = free/32, with 255 reserved for >= MaxHeapTupleSize.
pub const FSM_CAT_STEP: usize = BLCKSZ / 256; // 32
pub fn fsmSpaceAvailToCat(avail: usize) u8 {
    if (avail >= MaxHeapTupleSize) return 255;
    const cat = avail / FSM_CAT_STEP;
    return @intCast(@min(cat, 254));
}
pub fn fsmSpaceNeededToCat(needed: usize) u8 {
    if (needed >= MaxHeapTupleSize) return 255;
    return @intCast((needed + FSM_CAT_STEP - 1) / FSM_CAT_STEP);
}
pub fn fsmSpaceCatToAvail(cat: u8) usize {
    if (cat == 255) return MaxHeapTupleSize;
    return @as(usize, cat) * FSM_CAT_STEP;
}

// FSM page shape (fsm_internals.h): PageHeaderData, then
// FSMPageData { int fp_next_slot; uint8 fp_nodes[] } where the first
// NonLeafNodesPerPage nodes are the upper binary tree and the rest
// are leaves. We maintain leaves + tree maxima within the page so
// the bytes stay PostgreSQL-shaped, but only use one level of FSM
// pages (no upper FSM tree levels).
const FSM_NONLEAF_NODES: usize = BLCKSZ / 2 - 1; // 4095
const FSM_NODES_PER_PAGE: usize = BLCKSZ - bufpage.SizeOfPageHeaderData - 4;
pub const FSM_SLOTS_PER_PAGE: usize = FSM_NODES_PER_PAGE - FSM_NONLEAF_NODES; // 4069

comptime {
    std.debug.assert(FSM_SLOTS_PER_PAGE == 4069);
}

fn fsmNodes(page: []u8) []u8 {
    const off = bufpage.SizeOfPageHeaderData + 4;
    return page[off..][0..FSM_NODES_PER_PAGE];
}
fn fsmLeaf(page: []u8, slot: usize) *u8 {
    return &fsmNodes(page)[FSM_NONLEAF_NODES + slot];
}
/// fsm_rebuild_page: recompute upper tree nodes from leaves.
fn fsmRebuildPage(page: []u8) void {
    const nodes = fsmNodes(page);
    // The in-page tree is incomplete (fsmpage.c guards child
    // indexes against NodesPerPage the same way).
    var i: usize = FSM_NONLEAF_NODES;
    while (i > 0) {
        i -= 1;
        const l: u8 = if (2 * i + 1 < nodes.len) nodes[2 * i + 1] else 0;
        const r: u8 = if (2 * i + 2 < nodes.len) nodes[2 * i + 2] else 0;
        nodes[i] = @max(l, r);
    }
}
fn fsmPageInit(page: []u8) void {
    bufpage.pageInit(page, 0);
    // FSM pages use pd_lower/pd_upper as a plain header; PostgreSQL
    // initializes via PageInit then zeroes nodes. fp_next_slot = 0.
    @memset(page[bufpage.SizeOfPageHeaderData..], 0);
}

const Fsm = struct {
    heap: *Heap,
    rel: HeapRel,

    fn nblocks(self: Fsm) !BlockNumber {
        return self.heap.pool.smgr.nblocks(self.rel.locator, .fsm) catch |err| switch (err) {
            error.FileNotFound => 0,
            else => err,
        };
    }

    /// Record free space for a heap block (RecordPageWithFreeSpace).
    /// Creates/extends the FSM fork as needed. Not WAL-logged.
    fn recordFreeSpace(self: Fsm, heap_block: BlockNumber, avail: usize) !void {
        const fsm_block: BlockNumber = @intCast(heap_block / FSM_SLOTS_PER_PAGE);
        const slot: usize = heap_block % FSM_SLOTS_PER_PAGE;
        var nb = try self.nblocks();
        if (nb == 0) {
            try self.heap.pool.smgr.create(self.rel.locator, .fsm, false);
            nb = 0;
        }
        var buf: bufmgr.Buffer = undefined;
        if (fsm_block >= nb) {
            // Extend one page at a time up to the needed block.
            while (nb <= fsm_block) : (nb += 1) {
                buf = try self.heap.pool.extendBuffer(self.rel.locator, .fsm);
                fsmPageInit(self.heap.pool.page(buf));
                self.heap.pool.markBufferDirty(buf);
                if (nb < fsm_block) {
                    self.heap.pool.unlockBuffer(buf, .exclusive);
                    self.heap.pool.unpinBuffer(buf);
                }
            }
        } else {
            buf = try self.heap.pool.readBuffer(self.rel.locator, .fsm, fsm_block);
            self.heap.pool.lockBuffer(buf, .exclusive);
            if (bufpage.pageIsNew(self.heap.pool.page(buf)))
                fsmPageInit(self.heap.pool.page(buf));
        }
        defer self.heap.pool.unpinBuffer(buf);
        const page = self.heap.pool.page(buf);
        const cat = fsmSpaceAvailToCat(avail);
        if (fsmLeaf(page, slot).* != cat) {
            fsmLeaf(page, slot).* = cat;
            fsmRebuildPage(page);
            self.heap.pool.markBufferDirty(buf);
        }
        self.heap.pool.unlockBuffer(buf, .exclusive);
    }

    /// GetPageWithFreeSpace: first heap block whose recorded free
    /// space satisfies `needed`, or InvalidBlockNumber.
    fn getPageWithFreeSpace(self: Fsm, needed: usize) !BlockNumber {
        const min_cat = fsmSpaceNeededToCat(needed);
        const nb = try self.nblocks();
        var fsm_block: BlockNumber = 0;
        while (fsm_block < nb) : (fsm_block += 1) {
            const buf = try self.heap.pool.readBuffer(self.rel.locator, .fsm, fsm_block);
            self.heap.pool.lockBuffer(buf, .share);
            const page = self.heap.pool.page(buf);
            var found: ?BlockNumber = null;
            if (!bufpage.pageIsNew(page) and fsmNodes(page)[0] >= min_cat) {
                for (0..FSM_SLOTS_PER_PAGE) |slot| {
                    if (fsmLeaf(page, slot).* >= min_cat) {
                        found = fsm_block * @as(BlockNumber, FSM_SLOTS_PER_PAGE) + @as(BlockNumber, @intCast(slot));
                        break;
                    }
                }
            }
            self.heap.pool.unlockBuffer(buf, .share);
            self.heap.pool.unpinBuffer(buf);
            if (found) |b| return b;
        }
        return InvalidBlockNumber;
    }
};

pub fn locatorForWal(loc: smgr_mod.RelFileLocator) xlog.RelFileLocator {
    return .{ .spc_oid = loc.spc_oid, .db_oid = loc.db_oid, .rel_number = loc.rel_oid };
}

/// Clear PD_ALL_VISIBLE if set; returns true when cleared (the
/// XLH_*_ALL_VISIBLE_CLEARED condition). Caller then clears the VM
/// bits via visibilitymap.pinAndClear and registers the VM buffer.
fn clearAllVisible(page: []u8) bool {
    const hdr = bufpage.header(page);
    if (hdr.pd_flags & bufpage.PD_ALL_VISIBLE != 0) {
        hdr.pd_flags &= ~bufpage.PD_ALL_VISIBLE;
        return true;
    }
    return false;
}

/// PageSetPrunable: pd_prune_xid = oldest xmax that may make the
/// page prunable (min-update rule).
fn setPrunable(page: []u8, xid: TransactionId) void {
    const hdr = bufpage.header(page);
    if (hdr.pd_prune_xid == InvalidTransactionId or
        xid_mod.transactionIdPrecedes(xid, hdr.pd_prune_xid))
        hdr.pd_prune_xid = xid;
}

/// RelationGetNumberOfBlocks for the main fork (0 if file absent).
pub fn heapNblocks(heap: *Heap, rel: HeapRel) !BlockNumber {
    return heap.pool.smgr.nblocks(rel.locator, .main) catch |err| switch (err) {
        error.FileNotFound => 0,
        else => err,
    };
}

/// RecordPageWithFreeSpace wrapper for vacuum.
pub fn recordFreeSpace(heap: *Heap, rel: HeapRel, block: BlockNumber, avail: usize) !void {
    const fsm = Fsm{ .heap = heap, .rel = rel };
    try fsm.recordFreeSpace(block, avail);
}

pub const InsertOptions = struct {
    /// HEAP_INSERT_FROZEN: tuple born frozen (bootstrap/catalog).
    frozen: bool = false,
};

/// heap_insert: form, place (FSM-guided, extend when needed), WAL-log.
/// Returns the tuple's TID. Tuple data for WAL is the formed tuple
/// from SizeofHeapTupleHeader on, per log_heap_insert.
pub fn heapInsert(
    heap: *Heap,
    rel: HeapRel,
    values: []const Datum,
    txn: TxnCtx,
    options: InsertOptions,
) !ItemPointer {
    const tuple = try formTuple(heap.alloc, rel.desc(), values);
    defer heap.alloc.free(tuple);
    return heapInsertTuple(heap, rel, tuple, txn, options);
}

/// heap_insert with a pre-formed tuple (header fields stamped here).
pub fn heapInsertTuple(
    heap: *Heap,
    rel: HeapRel,
    tuple_in: []const u8,
    txn: TxnCtx,
    options: InsertOptions,
) !ItemPointer {
    if (tuple_in.len > MaxHeapTupleSize) return error.RowTooBig;
    const tuple = try heap.alloc.dupe(u8, tuple_in);
    defer heap.alloc.free(tuple);
    const hdr = headerOf(tuple);
    if (options.frozen) {
        hdr.t_xmin = xid_mod.FrozenTransactionId;
        hdr.t_infomask |= HEAP_XMIN_FROZEN;
    } else {
        hdr.t_xmin = txn.xid;
        hdr.t_infomask &= ~HEAP_XMIN_FROZEN;
    }
    hdr.t_xmax = InvalidTransactionId;
    hdr.t_cid = txn.cid;
    hdr.t_infomask |= HEAP_XMAX_INVALID;
    hdr.t_infomask &= ~(HEAP_XMAX_COMMITTED | HEAP_XMAX_IS_MULTI | HEAP_LOCK_MASK | HEAP_XMAX_LOCK_ONLY);

    const needed = bufpage.maxAlign(tuple.len) + @sizeOf(bufpage.ItemIdData);
    const fsm = Fsm{ .heap = heap, .rel = rel };

    var target: BlockNumber = try fsm.getPageWithFreeSpace(needed);
    while (true) {
        var buf: bufmgr.Buffer = undefined;
        var block: BlockNumber = undefined;
        var is_new_page = false;
        if (target == InvalidBlockNumber) {
            // Extend: create main fork file if absent (DDL normally
            // created it already; an empty file has nblocks == 0 too).
            block = try heapNblocks(heap, rel);
            if (block == 0 and !heap.pool.smgr.exists(rel.locator, .main))
                try heap.pool.smgr.create(rel.locator, .main, false);
            buf = try heap.pool.extendBuffer(rel.locator, .main); // pinned + exclusive lock
            is_new_page = true;
        } else {
            block = target;
            buf = try heap.pool.readBuffer(rel.locator, .main, block);
            heap.pool.lockBuffer(buf, .exclusive);
        }
        const page = heap.pool.page(buf);
        if (bufpage.pageIsNew(page)) {
            bufpage.pageInit(page, 0);
            is_new_page = true;
        }
        // Opportunistic pruning when the page is tight (design/03
        // §4.1); failure to prune is not fatal.
        if (bufpage.pageGetFreeSpace(page) < needed and !is_new_page) {
            _ = prunePageLocked(heap, rel, buf, block, txn) catch 0;
        }
        if (bufpage.pageGetFreeSpace(page) < needed) {
            // Record actual space and try another page / extend.
            const avail = bufpage.pageGetFreeSpace(page);
            heap.pool.unlockBuffer(buf, .exclusive);
            heap.pool.unpinBuffer(buf);
            try fsm.recordFreeSpace(block, avail);
            target = try fsm.getPageWithFreeSpace(needed);
            if (target == block) target = InvalidBlockNumber;
            continue;
        }

        const cleared_av = clearAllVisible(page);
        const off = bufpage.pageAddItem(page, tuple, bufpage.InvalidOffsetNumber, false) catch |err| switch (err) {
            error.NoSpace => {
                heap.pool.unlockBuffer(buf, .exclusive);
                heap.pool.unpinBuffer(buf);
                target = InvalidBlockNumber;
                continue;
            },
            else => return err,
        };
        const tid = ItemPointer{ .block = block, .offset = off };
        // Stamp ctid in the on-page copy.
        const item = bufpage.pageGetItem(page, bufpage.pageGetItemId(page, off));
        setTupleCtid(headerOf(item), tid);
        if (!options.frozen and xid_mod.transactionIdIsNormal(txn.xid))
            setPrunable(page, txn.xid);
        heap.pool.markBufferDirty(buf);

        // WAL: xl_heap_insert main data; block 0 data =
        // xl_heap_header + tuple[SizeofHeapTupleHeader..].
        var info: u8 = XLOG_HEAP_INSERT;
        const init_page = off == bufpage.FirstOffsetNumber and
            bufpage.pageGetMaxOffsetNumber(page) == bufpage.FirstOffsetNumber;
        if (init_page) info |= XLOG_HEAP_INIT_PAGE;
        var xlrec = XlHeapInsert{
            .offnum = off,
            .flags = XLH_INSERT_CONTAINS_NEW_TUPLE |
                (if (cleared_av) XLH_INSERT_ALL_VISIBLE_CLEARED else 0),
        };
        const on_page = bufpage.pageGetItem(page, bufpage.pageGetItemId(page, off));
        const ohdr = headerOfConst(on_page);
        var xlhdr = XlHeapHeader{
            .t_infomask2 = ohdr.t_infomask2,
            .t_infomask = ohdr.t_infomask,
            .t_hoff = ohdr.t_hoff,
        };
        var block_data = try std.ArrayList(u8).initCapacity(heap.alloc, SizeOfHeapHeader + on_page.len);
        defer block_data.deinit(heap.alloc);
        try block_data.appendSlice(heap.alloc, std.mem.asBytes(&xlhdr)[0..SizeOfHeapHeader]);
        try block_data.appendSlice(heap.alloc, on_page[SizeofHeapTupleHeader..]);

        // VM clear (Phase 5): pin+lock+clear while heap lock held;
        // registered as block 1 (HEAP_INSERT_BLKREF_VM) so redo
        // replays the clear (redo.zig vmClear).
        var vm_buf = bufmgr.InvalidBuffer;
        if (cleared_av) vm_buf = try visibilitymap.pinAndClear(heap.pool, rel.locator, block);
        defer if (vm_buf != bufmgr.InvalidBuffer) {
            heap.pool.unlockBuffer(vm_buf, .exclusive);
            heap.pool.unpinBuffer(vm_buf);
        };

        var builder = xlog.RecordBuilder.init(heap.alloc, .heap, info);
        defer builder.deinit();
        builder.xid = txn.xid;
        try builder.registerData(std.mem.asBytes(&xlrec)[0..SizeOfHeapInsert]);
        try builder.registerBuffer(.{
            .id = 0, // HEAP_INSERT_BLKREF_HEAP
            .locator = locatorForWal(rel.locator),
            .fork = .main,
            .block = block,
            .flags = .{ .will_init = init_page },
            .page = page,
            .needs_backup = heap.needsBackup(page),
            .data = block_data.items,
        });
        if (vm_buf != bufmgr.InvalidBuffer) {
            try builder.registerBuffer(.{
                .id = 1, // HEAP_INSERT_BLKREF_VM
                .locator = locatorForWal(rel.locator),
                .fork = .vm,
                .block = visibilitymap.mapBlock(block),
                .page = heap.pool.page(vm_buf),
                .needs_backup = heap.needsBackup(heap.pool.page(vm_buf)),
            });
        }
        const rec = try heap.wal.insertReturningStart(&builder);
        bufpage.header(page).pd_lsn = rec.start;
        if (vm_buf != bufmgr.InvalidBuffer)
            bufpage.header(heap.pool.page(vm_buf)).pd_lsn = rec.start;
        const avail_after = bufpage.pageGetFreeSpace(page);
        heap.pool.unlockBuffer(buf, .exclusive);
        heap.pool.unpinBuffer(buf);

        try fsm.recordFreeSpace(block, avail_after);
        return tid;
    }
}

// ---------------------------------------------------------------------
// Fetch / delete / lock / update
// ---------------------------------------------------------------------

pub const FetchResult = struct {
    buf: bufmgr.Buffer,
    /// Tuple bytes inside the pinned page (valid while pinned).
    tuple: []u8,
};

/// Pin + share-lock the page and return the tuple at `tid`, or null
/// if the line pointer is not LP_NORMAL. Caller unlocks/unpins.
pub fn fetchTuple(heap: *Heap, rel: HeapRel, tid: ItemPointer, lock_mode: bufmgr.LockMode) !?FetchResult {
    if (tid.block >= try heapNblocks(heap, rel)) return null;
    const buf = try heap.pool.readBuffer(rel.locator, .main, tid.block);
    heap.pool.lockBuffer(buf, lock_mode);
    const page = heap.pool.page(buf);
    if (bufpage.pageIsNew(page) or tid.offset > bufpage.pageGetMaxOffsetNumber(page) or
        tid.offset < bufpage.FirstOffsetNumber)
    {
        heap.pool.unlockBuffer(buf, lock_mode);
        heap.pool.unpinBuffer(buf);
        return null;
    }
    const id = bufpage.pageGetItemId(page, tid.offset);
    if (id.lp_flags != bufpage.LP_NORMAL) {
        heap.pool.unlockBuffer(buf, lock_mode);
        heap.pool.unpinBuffer(buf);
        return null;
    }
    return .{ .buf = buf, .tuple = bufpage.pageGetItem(page, id) };
}

pub fn releaseFetch(heap: *Heap, f: FetchResult, lock_mode: bufmgr.LockMode) void {
    heap.pool.unlockBuffer(f.buf, lock_mode);
    heap.pool.unpinBuffer(f.buf);
}

/// heap_delete (wait=false): mark xmax, WAL-log XLOG_HEAP_DELETE.
/// TM_BeingModified when a concurrent transaction holds the tuple;
/// the caller waits and retries (EvalPlanQual).
pub fn heapDelete(
    heap: *Heap,
    rel: HeapRel,
    tid: ItemPointer,
    txn: TxnCtx,
    tmfd: *TM_FailureData,
) !TM_Result {
    const f = (try fetchTuple(heap, rel, tid, .exclusive)) orelse return .invisible;
    defer releaseFetch(heap, f, .exclusive);
    const page = heap.pool.page(f.buf);
    const hdr = headerOf(f.tuple);
    const result = try heap.satisfiesUpdate(hdr, tid, txn, f.buf, tmfd);
    if (result != .ok) return result;

    const cleared_av = clearAllVisible(page);
    hdr.t_xmax = txn.xid;
    hdr.t_cid = txn.cid;
    hdr.t_infomask &= ~HEAP_XMAX_BITS;
    hdr.t_infomask2 |= HEAP_KEYS_UPDATED; // delete counts as key update
    setPrunable(page, txn.xid);
    heap.pool.markBufferDirty(f.buf);

    var xlrec = XlHeapDelete{
        .xmax = txn.xid,
        .offnum = tid.offset,
        .infobits_set = computeInfobits(hdr.t_infomask, hdr.t_infomask2),
        .flags = if (cleared_av) XLH_DELETE_ALL_VISIBLE_CLEARED else 0,
    };
    var vm_buf = bufmgr.InvalidBuffer;
    if (cleared_av) vm_buf = try visibilitymap.pinAndClear(heap.pool, rel.locator, tid.block);
    defer if (vm_buf != bufmgr.InvalidBuffer) {
        heap.pool.unlockBuffer(vm_buf, .exclusive);
        heap.pool.unpinBuffer(vm_buf);
    };

    var builder = xlog.RecordBuilder.init(heap.alloc, .heap, XLOG_HEAP_DELETE);
    defer builder.deinit();
    builder.xid = txn.xid;
    try builder.registerData(std.mem.asBytes(&xlrec)[0..SizeOfHeapDelete]);
    try builder.registerBuffer(.{
        .id = 0, // HEAP_DELETE_BLKREF_HEAP
        .locator = locatorForWal(rel.locator),
        .fork = .main,
        .block = tid.block,
        .page = page,
        .needs_backup = heap.needsBackup(page),
    });
    if (vm_buf != bufmgr.InvalidBuffer) {
        try builder.registerBuffer(.{
            .id = 1, // HEAP_DELETE_BLKREF_VM
            .locator = locatorForWal(rel.locator),
            .fork = .vm,
            .block = visibilitymap.mapBlock(tid.block),
            .page = heap.pool.page(vm_buf),
            .needs_backup = heap.needsBackup(heap.pool.page(vm_buf)),
        });
    }
    const rec = try heap.wal.insertReturningStart(&builder);
    bufpage.header(page).pd_lsn = rec.start;
    if (vm_buf != bufmgr.InvalidBuffer)
        bufpage.header(heap.pool.page(vm_buf)).pd_lsn = rec.start;
    return .ok;
}

pub const LockTupleMode = enum {
    key_share, // LockTupleKeyShare
    share, // LockTupleShare (needs multixact for concurrent holders)
    no_key_update, // LockTupleNoKeyUpdate
    exclusive, // LockTupleExclusive
};

/// heap_lock_tuple (wait=false, follow_updates=false): set xmax as
/// locker, WAL-log XLOG_HEAP_LOCK. Concurrent lock by another
/// transaction returns TM_BeingModified (no multixact: a second
/// locker cannot be recorded, design/03 §5.1).
pub fn heapLockTuple(
    heap: *Heap,
    rel: HeapRel,
    tid: ItemPointer,
    txn: TxnCtx,
    mode: LockTupleMode,
    tmfd: *TM_FailureData,
) !TM_Result {
    const f = (try fetchTuple(heap, rel, tid, .exclusive)) orelse return .invisible;
    defer releaseFetch(heap, f, .exclusive);
    const page = heap.pool.page(f.buf);
    const hdr = headerOf(f.tuple);
    const result = try heap.satisfiesUpdate(hdr, tid, txn, f.buf, tmfd);
    if (result != .ok) return result;
    if (hdr.t_xmax == txn.xid and xmaxIsLockedOnly(hdr.t_infomask))
        return .ok; // already locked by us

    hdr.t_xmax = txn.xid;
    hdr.t_infomask &= ~HEAP_XMAX_BITS;
    hdr.t_infomask |= HEAP_XMAX_LOCK_ONLY;
    switch (mode) {
        .key_share => hdr.t_infomask |= HEAP_XMAX_KEYSHR_LOCK,
        .share => hdr.t_infomask |= HEAP_XMAX_SHR_LOCK,
        .no_key_update, .exclusive => hdr.t_infomask |= HEAP_XMAX_EXCL_LOCK,
    }
    heap.pool.markBufferDirty(f.buf);

    var xlrec = XlHeapLock{
        .xmax = txn.xid,
        .offnum = tid.offset,
        .infobits_set = computeInfobits(hdr.t_infomask, hdr.t_infomask2),
        .flags = 0,
    };
    var builder = xlog.RecordBuilder.init(heap.alloc, .heap, XLOG_HEAP_LOCK);
    defer builder.deinit();
    builder.xid = txn.xid;
    try builder.registerData(std.mem.asBytes(&xlrec)[0..SizeOfHeapLock]);
    try builder.registerBuffer(.{
        .id = 0, // HEAP_LOCK_BLKREF_HEAP
        .locator = locatorForWal(rel.locator),
        .fork = .main,
        .block = tid.block,
        .page = page,
        .needs_backup = heap.needsBackup(page),
    });
    const rec = try heap.wal.insertReturningStart(&builder);
    bufpage.header(page).pd_lsn = rec.start;
    return .ok;
}

pub const UpdateResult = struct {
    result: TM_Result,
    /// New tuple TID when result == .ok.
    new_tid: ItemPointer = .{},
    /// True when the update was HOT (no index maintenance needed).
    hot: bool = false,
    /// True when indexed columns changed (TU_All vs TU_None).
    indexed_cols_changed: bool = false,
};

fn datumsEqual(a: Datum, b: Datum) bool {
    if (a.isNull() or b.isNull()) return a.isNull() and b.isNull();
    return switch (a) {
        .bool => |v| b == .bool and b.bool == v,
        .int => |v| b == .int and b.int == v,
        .float => |v| b == .float and b.float == v,
        .bytes => |v| b == .bytes and std.mem.eql(u8, v, b.bytes),
        .timestamp => |v| (b == .timestamp and b.timestamp == v) or (b == .int and b.int == v),
        .null => unreachable,
    };
}

/// heap_update (wait=false): HOT when no indexed column changes and
/// the new version fits on the same page; otherwise the new version
/// goes through the insert path's page selection. WAL:
/// XLOG_HEAP_HOT_UPDATE / XLOG_HEAP_UPDATE with xl_heap_update main
/// data and xl_heap_header + new tuple data in block 0; block 1
/// references the old page when it differs.
pub fn heapUpdate(
    heap: *Heap,
    rel: HeapRel,
    tid: ItemPointer,
    new_values: []const Datum,
    txn: TxnCtx,
    tmfd: *TM_FailureData,
) !UpdateResult {
    const desc = rel.desc();
    // Deform old tuple (copy bytes out; page lock released later).
    const old_values = try heap.alloc.alloc(Datum, desc.natts);
    defer heap.alloc.free(old_values);
    var old_copy: []u8 = undefined;
    {
        const f = (try fetchTuple(heap, rel, tid, .share)) orelse return .{ .result = .invisible };
        defer releaseFetch(heap, f, .share);
        old_copy = try heap.alloc.dupe(u8, f.tuple);
    }
    defer heap.alloc.free(old_copy);
    try deformTuple(desc, old_copy, old_values);

    var indexed_changed = false;
    for (desc.attrs, old_values, new_values) |attr, ov, nv| {
        if (rel.isIndexed(@intCast(attr.attnum)) and !datumsEqual(ov, nv))
            indexed_changed = true;
    }

    const new_tuple = try formTuple(heap.alloc, desc, new_values);
    defer heap.alloc.free(new_tuple);

    // Lock old page exclusively and re-check.
    const f = (try fetchTuple(heap, rel, tid, .exclusive)) orelse return .{ .result = .invisible };
    const old_page = heap.pool.page(f.buf);
    const old_hdr = headerOf(f.tuple);
    const check = try heap.satisfiesUpdate(old_hdr, tid, txn, f.buf, tmfd);
    if (check != .ok) {
        releaseFetch(heap, f, .exclusive);
        return .{ .result = check, .indexed_cols_changed = indexed_changed };
    }

    const needed = bufpage.maxAlign(new_tuple.len) + @sizeOf(bufpage.ItemIdData);
    const hot_possible = !indexed_changed and
        bufpage.pageGetFreeSpace(old_page) >= needed;

    // Stamp new tuple header.
    const nt = try heap.alloc.dupe(u8, new_tuple);
    defer heap.alloc.free(nt);
    const nhdr = headerOf(nt);
    nhdr.t_xmin = txn.xid;
    nhdr.t_xmax = InvalidTransactionId;
    nhdr.t_cid = txn.cid;
    nhdr.t_infomask |= HEAP_UPDATED | HEAP_XMAX_INVALID;
    if (hot_possible) nhdr.t_infomask2 |= HEAP_ONLY_TUPLE;

    var new_buf: bufmgr.Buffer = f.buf;
    var new_block: BlockNumber = tid.block;
    var new_page: []u8 = old_page;
    var new_off: OffsetNumber = undefined;
    var same_page = true;

    if (hot_possible) {
        new_off = bufpage.pageAddItem(old_page, nt, bufpage.InvalidOffsetNumber, false) catch |err| switch (err) {
            error.NoSpace => unreachable, // free space checked above
            else => return err,
        };
    } else {
        // Non-HOT: release old page, insert new version via FSM path
        // (without WAL yet — the UPDATE record covers both), then
        // re-acquire old page. Simplification: place new tuple first
        // under its own page lock, then mark old. A concurrent
        // updater racing in between is caught by the re-check.
        releaseFetch(heap, f, .exclusive);
        const placed = try placeNewTuple(heap, rel, nt, needed);
        new_buf = placed.buf;
        new_block = placed.block;
        new_page = heap.pool.page(new_buf);
        new_off = placed.offset;
        same_page = new_block == tid.block;
        if (same_page) {
            // Landed on the old page after all; still non-HOT
            // (indexed change or it did not fit before pruning).
            nhdr.t_infomask2 &= ~HEAP_ONLY_TUPLE;
        }
        // Re-acquire old page (exclusive; same buffer if same page —
        // placeNewTuple left it locked, so only lock when different).
        if (!same_page) {
            const f2 = (try fetchTuple(heap, rel, tid, .exclusive)) orelse {
                heap.pool.unlockBuffer(new_buf, .exclusive);
                heap.pool.unpinBuffer(new_buf);
                return .{ .result = .invisible };
            };
            const check2 = try heap.satisfiesUpdate(headerOf(f2.tuple), tid, txn, f2.buf, tmfd);
            if (check2 != .ok) {
                // New version already placed but uncommitted-xmin;
                // mark it invalid so it is invisible garbage for
                // vacuum/pruning, then report.
                const np = heap.pool.page(new_buf);
                const nid = bufpage.pageGetItemId(np, new_off);
                headerOf(bufpage.pageGetItem(np, nid)).t_infomask |= HEAP_XMIN_INVALID;
                heap.pool.markBufferDirty(new_buf);
                heap.pool.unlockBuffer(new_buf, .exclusive);
                heap.pool.unpinBuffer(new_buf);
                releaseFetch(heap, f2, .exclusive);
                return .{ .result = check2, .indexed_cols_changed = indexed_changed };
            }
            // Mark old tuple updated.
            try finishUpdate(heap, rel, tid, f2, new_buf, new_block, new_off, false, indexed_changed, txn);
            releaseFetch(heap, f2, .exclusive);
            heap.pool.unlockBuffer(new_buf, .exclusive);
            heap.pool.unpinBuffer(new_buf);
            return .{
                .result = .ok,
                .new_tid = .{ .block = new_block, .offset = new_off },
                .hot = false,
                .indexed_cols_changed = indexed_changed,
            };
        }
        // Same page via placement: old tuple is in new_page.
        const id = bufpage.pageGetItemId(new_page, tid.offset);
        const f3 = FetchResult{ .buf = new_buf, .tuple = bufpage.pageGetItem(new_page, id) };
        try finishUpdate(heap, rel, tid, f3, new_buf, new_block, new_off, false, indexed_changed, txn);
        heap.pool.unlockBuffer(new_buf, .exclusive);
        heap.pool.unpinBuffer(new_buf);
        return .{
            .result = .ok,
            .new_tid = .{ .block = new_block, .offset = new_off },
            .hot = false,
            .indexed_cols_changed = indexed_changed,
        };
    }

    // HOT path: both versions on old_page, lock held throughout.
    try finishUpdate(heap, rel, tid, f, new_buf, new_block, new_off, true, indexed_changed, txn);
    const avail_after = bufpage.pageGetFreeSpace(old_page);
    releaseFetch(heap, f, .exclusive);
    const fsm = Fsm{ .heap = heap, .rel = rel };
    fsm.recordFreeSpace(tid.block, avail_after) catch {};
    return .{
        .result = .ok,
        .new_tid = .{ .block = new_block, .offset = new_off },
        .hot = true,
        .indexed_cols_changed = indexed_changed,
    };
}

const PlacedTuple = struct { buf: bufmgr.Buffer, block: BlockNumber, offset: OffsetNumber };

/// Place a formed tuple on a page with space (FSM / extend), leaving
/// the buffer pinned + exclusive-locked. No WAL, no header stamping
/// beyond ctid. Used by non-HOT update.
fn placeNewTuple(heap: *Heap, rel: HeapRel, tuple: []const u8, needed: usize) !PlacedTuple {
    const fsm = Fsm{ .heap = heap, .rel = rel };
    var target: BlockNumber = try fsm.getPageWithFreeSpace(needed);
    while (true) {
        var buf: bufmgr.Buffer = undefined;
        var block: BlockNumber = undefined;
        if (target == InvalidBlockNumber) {
            block = try heapNblocks(heap, rel);
            if (block == 0) try heap.pool.smgr.create(rel.locator, .main, false);
            buf = try heap.pool.extendBuffer(rel.locator, .main);
        } else {
            block = target;
            buf = try heap.pool.readBuffer(rel.locator, .main, block);
            heap.pool.lockBuffer(buf, .exclusive);
        }
        const page = heap.pool.page(buf);
        if (bufpage.pageIsNew(page)) bufpage.pageInit(page, 0);
        if (bufpage.pageGetFreeSpace(page) < needed) {
            const avail = bufpage.pageGetFreeSpace(page);
            heap.pool.unlockBuffer(buf, .exclusive);
            heap.pool.unpinBuffer(buf);
            try fsm.recordFreeSpace(block, avail);
            target = try fsm.getPageWithFreeSpace(needed);
            if (target == block) target = InvalidBlockNumber;
            continue;
        }
        const off = try bufpage.pageAddItem(page, tuple, bufpage.InvalidOffsetNumber, false);
        const item = bufpage.pageGetItem(page, bufpage.pageGetItemId(page, off));
        setTupleCtid(headerOf(item), .{ .block = block, .offset = off });
        heap.pool.markBufferDirty(buf);
        return .{ .buf = buf, .block = block, .offset = off };
    }
}

/// Mark old tuple updated, stamp new tuple ctid, emit UPDATE/HOT WAL.
/// Old buffer (f.buf) and new buffer both exclusive-locked by caller;
/// they may be the same buffer.
fn finishUpdate(
    heap: *Heap,
    rel: HeapRel,
    tid: ItemPointer,
    f: FetchResult,
    new_buf: bufmgr.Buffer,
    new_block: BlockNumber,
    new_off: OffsetNumber,
    hot: bool,
    indexed_changed: bool,
    txn: TxnCtx,
) !void {
    const old_page = heap.pool.page(f.buf);
    const new_page = heap.pool.page(new_buf);
    const old_hdr = headerOf(f.tuple);
    const cleared_old = clearAllVisible(old_page);
    const cleared_new = if (new_buf != f.buf) clearAllVisible(new_page) else false;

    old_hdr.t_xmax = txn.xid;
    old_hdr.t_cid = txn.cid;
    old_hdr.t_infomask &= ~HEAP_XMAX_BITS;
    if (hot) old_hdr.t_infomask2 |= HEAP_HOT_UPDATED;
    if (indexed_changed) old_hdr.t_infomask2 |= HEAP_KEYS_UPDATED;
    setTupleCtid(old_hdr, .{ .block = new_block, .offset = new_off });
    setPrunable(old_page, txn.xid);
    heap.pool.markBufferDirty(f.buf);

    const new_item = bufpage.pageGetItem(new_page, bufpage.pageGetItemId(new_page, new_off));
    const new_hdr = headerOf(new_item);
    setTupleCtid(new_hdr, .{ .block = new_block, .offset = new_off });
    if (hot) new_hdr.t_infomask2 |= HEAP_ONLY_TUPLE;
    setPrunable(new_page, txn.xid);
    heap.pool.markBufferDirty(new_buf);

    var info: u8 = if (hot) XLOG_HEAP_HOT_UPDATE else XLOG_HEAP_UPDATE;
    const init_page = new_off == bufpage.FirstOffsetNumber and
        bufpage.pageGetMaxOffsetNumber(new_page) == bufpage.FirstOffsetNumber;
    if (init_page) info |= XLOG_HEAP_INIT_PAGE;

    var xlrec = XlHeapUpdate{
        .old_xmax = txn.xid,
        .old_offnum = tid.offset,
        .old_infobits_set = computeInfobits(old_hdr.t_infomask, old_hdr.t_infomask2),
        .flags = XLH_UPDATE_CONTAINS_NEW_TUPLE |
            (if (cleared_old) XLH_UPDATE_OLD_ALL_VISIBLE_CLEARED else 0) |
            (if (cleared_new) XLH_UPDATE_NEW_ALL_VISIBLE_CLEARED else 0),
        .new_xmax = new_hdr.t_xmax,
        .new_offnum = new_off,
    };
    var xlhdr = XlHeapHeader{
        .t_infomask2 = new_hdr.t_infomask2,
        .t_infomask = new_hdr.t_infomask,
        .t_hoff = new_hdr.t_hoff,
    };
    var block_data = try std.ArrayList(u8).initCapacity(heap.alloc, SizeOfHeapHeader + new_item.len);
    defer block_data.deinit(heap.alloc);
    try block_data.appendSlice(heap.alloc, std.mem.asBytes(&xlhdr)[0..SizeOfHeapHeader]);
    try block_data.appendSlice(heap.alloc, new_item[SizeofHeapTupleHeader..]);

    var builder = xlog.RecordBuilder.init(heap.alloc, .heap, info);
    defer builder.deinit();
    builder.xid = txn.xid;
    try builder.registerData(std.mem.asBytes(&xlrec)[0..SizeOfHeapUpdate]);
    try builder.registerBuffer(.{
        .id = 0, // HEAP_UPDATE_BLKREF_HEAP_NEW
        .locator = locatorForWal(rel.locator),
        .fork = .main,
        .block = new_block,
        .flags = .{ .will_init = init_page },
        .page = new_page,
        .needs_backup = heap.needsBackup(new_page),
        .data = block_data.items,
    });
    if (new_block != tid.block) {
        try builder.registerBuffer(.{
            .id = 1, // HEAP_UPDATE_BLKREF_HEAP_OLD
            .locator = locatorForWal(rel.locator),
            .fork = .main,
            .block = tid.block,
            .page = old_page,
            .needs_backup = heap.needsBackup(old_page),
        });
    }
    // VM clears: block 2 = VM covering new page, block 3 = VM
    // covering old page (only when distinct VM page or only old
    // cleared; heapam_xlog.h). When both heap pages share one VM
    // page and both cleared, one buffer covers both clears.
    var vm_new = bufmgr.InvalidBuffer;
    var vm_old = bufmgr.InvalidBuffer;
    defer {
        if (vm_new != bufmgr.InvalidBuffer) {
            heap.pool.unlockBuffer(vm_new, .exclusive);
            heap.pool.unpinBuffer(vm_new);
        }
        if (vm_old != bufmgr.InvalidBuffer and vm_old != vm_new) {
            heap.pool.unlockBuffer(vm_old, .exclusive);
            heap.pool.unpinBuffer(vm_old);
        }
    }
    if (cleared_new) vm_new = try visibilitymap.pinAndClear(heap.pool, rel.locator, new_block);
    if (cleared_old) {
        if (vm_new != bufmgr.InvalidBuffer and
            visibilitymap.mapBlock(tid.block) == visibilitymap.mapBlock(new_block))
        {
            _ = visibilitymap.clearBitsLocked(heap.pool, vm_new, tid.block, visibilitymap.VALID_BITS);
            vm_old = vm_new;
        } else {
            vm_old = try visibilitymap.pinAndClear(heap.pool, rel.locator, tid.block);
        }
    }
    if (vm_new != bufmgr.InvalidBuffer) {
        try builder.registerBuffer(.{
            .id = 2, // HEAP_UPDATE_BLKREF_VM_NEW
            .locator = locatorForWal(rel.locator),
            .fork = .vm,
            .block = visibilitymap.mapBlock(new_block),
            .page = heap.pool.page(vm_new),
            .needs_backup = heap.needsBackup(heap.pool.page(vm_new)),
        });
    }
    if (vm_old != bufmgr.InvalidBuffer and vm_old != vm_new) {
        try builder.registerBuffer(.{
            .id = 3, // HEAP_UPDATE_BLKREF_VM_OLD
            .locator = locatorForWal(rel.locator),
            .fork = .vm,
            .block = visibilitymap.mapBlock(tid.block),
            .page = heap.pool.page(vm_old),
            .needs_backup = heap.needsBackup(heap.pool.page(vm_old)),
        });
    }
    const rec = try heap.wal.insertReturningStart(&builder);
    bufpage.header(new_page).pd_lsn = rec.start;
    if (new_buf != f.buf) bufpage.header(old_page).pd_lsn = rec.start;
    if (vm_new != bufmgr.InvalidBuffer)
        bufpage.header(heap.pool.page(vm_new)).pd_lsn = rec.start;
    if (vm_old != bufmgr.InvalidBuffer and vm_old != vm_new)
        bufpage.header(heap.pool.page(vm_old)).pd_lsn = rec.start;
}

// ---------------------------------------------------------------------
// Sequential scan (heapam_handler.c heap_getnextslot, minimal)
// ---------------------------------------------------------------------

pub const ScanKind = enum { mvcc, self, any, dirty };

pub const HeapScan = struct {
    heap: *Heap,
    rel: HeapRel,
    snapshot: ?*const Snapshot,
    txn: TxnCtx,
    kind: ScanKind = .mvcc,
    nblocks: BlockNumber,
    block: BlockNumber = 0,
    offset: OffsetNumber = bufpage.FirstOffsetNumber,
    buf: bufmgr.Buffer = bufmgr.InvalidBuffer,
    /// Current tuple (deformed values slice into the pinned page;
    /// valid until the next getNext/endScan call).
    values: []Datum,
    cur_tid: ItemPointer = .{},
    /// For dirty scans: XID to wait for, when set.
    dirty_xmax: TransactionId = InvalidTransactionId,

    pub fn deinit(self: *HeapScan) void {
        self.endScan();
        self.heap.alloc.free(self.values);
    }
    pub fn endScan(self: *HeapScan) void {
        if (self.buf != bufmgr.InvalidBuffer) {
            self.heap.pool.unlockBuffer(self.buf, .share);
            self.heap.pool.unpinBuffer(self.buf);
            self.buf = bufmgr.InvalidBuffer;
        }
    }

    /// Advance to the next visible tuple; returns its TID or null at
    /// end. HOT chains: root line pointers (LP_NORMAL, not
    /// HEAP_ONLY_TUPLE) and redirect targets are followed; heap-only
    /// tuples are reached only through their chain, as in PostgreSQL.
    pub fn getNext(self: *HeapScan) !?ItemPointer {
        while (self.block < self.nblocks) {
            if (self.buf == bufmgr.InvalidBuffer) {
                self.buf = try self.heap.pool.readBuffer(self.rel.locator, .main, self.block);
                self.heap.pool.lockBuffer(self.buf, .share);
                self.offset = bufpage.FirstOffsetNumber;
                // On-access pruning opportunity (design/03 §4.1):
                // only when pd_prune_xid says the page may have dead
                // HOT chains older than the horizon. Needs exclusive
                // lock; try conditionally to avoid scan stalls.
                const page0 = self.heap.pool.page(self.buf);
                const prune_xid = bufpage.header(page0).pd_prune_xid;
                const horizon = self.heap.oldest_xmin.load(.acquire);
                if (prune_xid != InvalidTransactionId and horizon != InvalidTransactionId and
                    xid_mod.transactionIdPrecedes(prune_xid, horizon))
                {
                    self.heap.pool.unlockBuffer(self.buf, .share);
                    if (self.heap.pool.conditionalLockBuffer(self.buf, .exclusive)) {
                        _ = prunePageLocked(self.heap, self.rel, self.buf, self.block, self.txn) catch 0;
                        self.heap.pool.unlockBuffer(self.buf, .exclusive);
                    }
                    self.heap.pool.lockBuffer(self.buf, .share);
                }
            }
            const page = self.heap.pool.page(self.buf);
            if (bufpage.pageIsNew(page)) {
                self.advanceBlock();
                continue;
            }
            const max_off = bufpage.pageGetMaxOffsetNumber(page);
            while (self.offset <= max_off) {
                const off = self.offset;
                self.offset += 1;
                const id = bufpage.pageGetItemId(page, off);
                switch (id.lp_flags) {
                    bufpage.LP_UNUSED, bufpage.LP_DEAD => continue,
                    bufpage.LP_REDIRECT => {
                        // Follow redirect to the HOT chain head.
                        const target: OffsetNumber = @intCast(id.lp_off);
                        if (try self.visitChain(page, target)) |tid| return tid;
                        continue;
                    },
                    bufpage.LP_NORMAL => {
                        const tuple = bufpage.pageGetItem(page, id);
                        const hdr = headerOf(tuple);
                        if (hdr.t_infomask2 & HEAP_ONLY_TUPLE != 0)
                            continue; // reached via chain root only
                        if (try self.visitTuple(page, off)) |tid| return tid;
                        // Invisible root may head a HOT chain whose
                        // newer version is visible.
                        if (hdr.t_infomask2 & HEAP_HOT_UPDATED != 0) {
                            const ctid = tupleCtid(hdr);
                            if (ctid.block == self.block and ctid.offset != off) {
                                if (try self.visitChain(page, ctid.offset)) |tid| return tid;
                            }
                        }
                        continue;
                    },
                }
            }
            self.advanceBlock();
        }
        return null;
    }

    fn advanceBlock(self: *HeapScan) void {
        if (self.buf != bufmgr.InvalidBuffer) {
            self.heap.pool.unlockBuffer(self.buf, .share);
            self.heap.pool.unpinBuffer(self.buf);
            self.buf = bufmgr.InvalidBuffer;
        }
        self.block += 1;
        self.offset = bufpage.FirstOffsetNumber;
    }

    /// Walk a HOT chain starting at `start` on the current page.
    fn visitChain(self: *HeapScan, page: []u8, start: OffsetNumber) !?ItemPointer {
        var off = start;
        var guard: usize = 0;
        while (off >= bufpage.FirstOffsetNumber and off <= bufpage.pageGetMaxOffsetNumber(page)) {
            guard += 1;
            if (guard > bufpage.MaxOffsetNumber) break;
            const id = bufpage.pageGetItemId(page, off);
            if (id.lp_flags != bufpage.LP_NORMAL) return null;
            if (try self.visitTuple(page, off)) |tid| return tid;
            const hdr = headerOf(bufpage.pageGetItem(page, id));
            if (hdr.t_infomask2 & HEAP_HOT_UPDATED == 0) return null;
            const ctid = tupleCtid(hdr);
            if (ctid.block != self.block or ctid.offset == off) return null;
            off = ctid.offset;
        }
        return null;
    }

    fn visitTuple(self: *HeapScan, page: []u8, off: OffsetNumber) !?ItemPointer {
        const id = bufpage.pageGetItemId(page, off);
        const tuple = bufpage.pageGetItem(page, id);
        const hdr = headerOf(tuple);
        const visible = switch (self.kind) {
            .mvcc => try self.heap.satisfiesMVCC(hdr, self.snapshot.?, self.txn, self.buf),
            .self => try self.heap.satisfiesSelf(hdr, self.txn, self.buf),
            .any => Heap.satisfiesAny(hdr),
            .dirty => blk: {
                const r = try self.heap.satisfiesDirty(hdr, self.txn, self.buf);
                self.dirty_xmax = r.xmax;
                break :blk r.visible;
            },
        };
        if (!visible) return null;
        try deformTuple(self.rel.desc(), tuple, self.values);
        self.cur_tid = .{ .block = self.block, .offset = off };
        return self.cur_tid;
    }
};

/// heap_beginscan equivalent.
pub fn heapBeginScan(
    heap: *Heap,
    rel: HeapRel,
    snapshot: ?*const Snapshot,
    txn: TxnCtx,
    kind: ScanKind,
) !HeapScan {
    return .{
        .heap = heap,
        .rel = rel,
        .snapshot = snapshot,
        .txn = txn,
        .kind = kind,
        .nblocks = try heapNblocks(heap, rel),
        .values = try heap.alloc.alloc(Datum, rel.desc().natts),
    };
}

// ---------------------------------------------------------------------
// Pruning (pruneheap.c, minimal HOT-chain collapse)
// ---------------------------------------------------------------------

/// Is this tuple dead for everyone at/after the horizon?
fn tupleDeadForPrune(heap: *Heap, hdr: *const HeapTupleHeaderData, horizon: TransactionId) !bool {
    // Aborted insert: dead.
    if (hdr.t_infomask & HEAP_XMIN_INVALID != 0 and !xminFrozen(hdr)) return true;
    if (!xminFrozen(hdr) and hdr.t_infomask & HEAP_XMIN_COMMITTED == 0) {
        if (try heap.clogAborted(hdr.t_xmin)) return true;
        if (!try heap.clogCommitted(hdr.t_xmin)) return false; // in progress
    }
    // Committed delete/update older than horizon: dead.
    if (hdr.t_infomask & HEAP_XMAX_INVALID != 0 or hdr.t_xmax == InvalidTransactionId)
        return false;
    if (xmaxIsLockedOnly(hdr.t_infomask)) return false;
    if (horizon != InvalidTransactionId and
        !xid_mod.transactionIdPrecedes(hdr.t_xmax, horizon))
        return false; // some snapshot may still see it
    if (hdr.t_infomask & HEAP_XMAX_COMMITTED != 0) return true;
    return heap.clogCommitted(hdr.t_xmax);
}

/// Prune dead HOT chains on a page whose exclusive content lock is
/// held. Emits XLOG_HEAP2_PRUNE_ON_ACCESS (RM_HEAP2) when anything
/// changed. Returns number of line pointers changed.
///
/// Rules (pruneheap.c reduced): a HOT chain whose intermediate
/// versions are dead collapses to a redirect from the root to the
/// first live version; dead heap-only tuples become LP_UNUSED; a
/// fully dead chain's root becomes LP_DEAD (index entries may still
/// point at it) and its heap-only members LP_UNUSED. Tuple data is
/// compacted (PageRepairFragmentation equivalent) so free space is
/// actually reclaimed.
pub fn prunePageLocked(
    heap: *Heap,
    rel: HeapRel,
    buf: bufmgr.Buffer,
    block: BlockNumber,
    txn: TxnCtx,
) !usize {
    const page = heap.pool.page(buf);
    if (bufpage.pageIsNew(page)) return 0;
    const horizon = heap.oldest_xmin.load(.acquire);
    const max_off = bufpage.pageGetMaxOffsetNumber(page);

    var redirected = std.ArrayList(OffsetNumber).empty; // pairs
    defer redirected.deinit(heap.alloc);
    var now_dead = std.ArrayList(OffsetNumber).empty;
    defer now_dead.deinit(heap.alloc);
    var now_unused = std.ArrayList(OffsetNumber).empty;
    defer now_unused.deinit(heap.alloc);

    // Snapshot line-pointer state; decide per root chain.
    var off: OffsetNumber = bufpage.FirstOffsetNumber;
    while (off <= max_off) : (off += 1) {
        const id = bufpage.pageGetItemId(page, off);
        if (id.lp_flags != bufpage.LP_NORMAL and id.lp_flags != bufpage.LP_REDIRECT)
            continue;
        // Resolve chain head.
        var head: OffsetNumber = off;
        if (id.lp_flags == bufpage.LP_REDIRECT) {
            head = @intCast(id.lp_off);
            if (head < bufpage.FirstOffsetNumber or head > max_off) continue;
            if (bufpage.pageGetItemId(page, head).lp_flags != bufpage.LP_NORMAL) continue;
        } else {
            const hdr = headerOf(bufpage.pageGetItem(page, id));
            if (hdr.t_infomask2 & HEAP_ONLY_TUPLE != 0) continue; // not a root
            if (hdr.t_infomask2 & HEAP_HOT_UPDATED == 0) continue; // no chain
        }
        // Walk chain collecting offsets.
        var chain = std.ArrayList(OffsetNumber).empty;
        defer chain.deinit(heap.alloc);
        var cur: OffsetNumber = head;
        var guard: usize = 0;
        while (true) {
            guard += 1;
            if (guard > bufpage.MaxOffsetNumber) break;
            const cid = bufpage.pageGetItemId(page, cur);
            if (cid.lp_flags != bufpage.LP_NORMAL) break;
            try chain.append(heap.alloc, cur);
            const hdr = headerOf(bufpage.pageGetItem(page, cid));
            if (hdr.t_infomask2 & HEAP_HOT_UPDATED == 0) break;
            const ctid = tupleCtid(hdr);
            if (ctid.block != block or ctid.offset == cur) break;
            cur = ctid.offset;
            if (cur < bufpage.FirstOffsetNumber or cur > max_off) break;
        }
        if (chain.items.len == 0) continue;
        // First live version in chain.
        var first_live: ?usize = null;
        for (chain.items, 0..) |coff, i| {
            const hdr = headerOfConst(bufpage.pageGetItem(page, bufpage.pageGetItemId(page, coff)));
            if (!try tupleDeadForPrune(heap, hdr, horizon)) {
                first_live = i;
                break;
            }
        }
        if (first_live) |live_idx| {
            if (live_idx == 0 and id.lp_flags == bufpage.LP_NORMAL) continue;
            // Dead versions before the live one become unused; root
            // redirects to the live version (unless root is live).
            for (chain.items[0..live_idx]) |coff| {
                if (coff != off) try now_unused.append(heap.alloc, coff);
            }
            if (chain.items[live_idx] != off) {
                try redirected.append(heap.alloc, off);
                try redirected.append(heap.alloc, chain.items[live_idx]);
            }
        } else {
            // Whole chain dead: root LP_DEAD, heap-only members unused.
            if (id.lp_flags == bufpage.LP_REDIRECT) {
                try now_unused.append(heap.alloc, off);
            } else {
                try now_dead.append(heap.alloc, off);
            }
            for (chain.items) |coff| {
                if (coff != off) try now_unused.append(heap.alloc, coff);
            }
        }
    }

    const changed = redirected.items.len / 2 + now_dead.items.len + now_unused.items.len;
    if (changed == 0) return 0;

    // Apply line-pointer changes, then compact tuple data.
    var i: usize = 0;
    while (i < redirected.items.len) : (i += 2) {
        const id = bufpage.pageGetItemId(page, redirected.items[i]);
        id.* = .{ .lp_off = @intCast(redirected.items[i + 1]), .lp_flags = bufpage.LP_REDIRECT, .lp_len = 0 };
    }
    for (now_dead.items) |o| {
        const id = bufpage.pageGetItemId(page, o);
        id.* = .{ .lp_off = 0, .lp_flags = bufpage.LP_DEAD, .lp_len = 0 };
    }
    for (now_unused.items) |o| {
        const id = bufpage.pageGetItemId(page, o);
        id.* = .{ .lp_off = 0, .lp_flags = bufpage.LP_UNUSED, .lp_len = 0 };
    }
    repairFragmentation(page);
    bufpage.header(page).pd_prune_xid = InvalidTransactionId;
    heap.pool.markBufferDirty(buf);

    // WAL: RM_HEAP2 XLOG_HEAP2_PRUNE_ON_ACCESS; main data
    // xl_heap_prune{flags} (+ conflict horizon when pruning removed
    // XID-bearing tuples: horizon, unaligned, after flags);
    // block 0 data: xlhp_prune_items sub-records in flag order
    // (redirections, dead, unused).
    var flags: u16 = XLHP_CLEANUP_LOCK;
    if (redirected.items.len > 0) flags |= XLHP_HAS_REDIRECTIONS;
    if (now_dead.items.len > 0) flags |= XLHP_HAS_DEAD_ITEMS;
    if (now_unused.items.len > 0) flags |= XLHP_HAS_NOW_UNUSED_ITEMS;
    if (horizon != InvalidTransactionId) flags |= XLHP_HAS_CONFLICT_HORIZON;

    var main_data = std.ArrayList(u8).empty;
    defer main_data.deinit(heap.alloc);
    var xlrec = XlHeapPrune{ .flags = flags };
    try main_data.appendSlice(heap.alloc, std.mem.asBytes(&xlrec)[0..SizeOfHeapPrune]);
    if (flags & XLHP_HAS_CONFLICT_HORIZON != 0) {
        var hz = horizon;
        try main_data.appendSlice(heap.alloc, std.mem.asBytes(&hz));
    }
    var block_data = std.ArrayList(u8).empty;
    defer block_data.deinit(heap.alloc);
    const subrecords = [_][]const OffsetNumber{
        redirected.items,
        now_dead.items,
        now_unused.items,
    };
    const sub_flags = [_]u16{ XLHP_HAS_REDIRECTIONS, XLHP_HAS_DEAD_ITEMS, XLHP_HAS_NOW_UNUSED_ITEMS };
    for (subrecords, sub_flags) |items, sf| {
        if (flags & sf == 0) continue;
        const ntargets: u16 = if (sf == XLHP_HAS_REDIRECTIONS)
            @intCast(items.len / 2)
        else
            @intCast(items.len);
        try block_data.appendSlice(heap.alloc, std.mem.asBytes(&ntargets));
        for (items) |o| try block_data.appendSlice(heap.alloc, std.mem.asBytes(&o));
    }

    var builder = xlog.RecordBuilder.init(heap.alloc, .heap2, XLOG_HEAP2_PRUNE_ON_ACCESS);
    defer builder.deinit();
    builder.xid = txn.xid;
    try builder.registerData(main_data.items);
    try builder.registerBuffer(.{
        .id = 0,
        .locator = locatorForWal(rel.locator),
        .fork = .main,
        .block = block,
        .page = page,
        .needs_backup = heap.needsBackup(page),
        .data = block_data.items,
    });
    const rec = try heap.wal.insertReturningStart(&builder);
    bufpage.header(page).pd_lsn = rec.start;

    const fsm = Fsm{ .heap = heap, .rel = rel };
    fsm.recordFreeSpace(block, bufpage.pageGetFreeSpace(page)) catch {};
    return changed;
}

/// PageRepairFragmentation equivalent: compact LP_NORMAL tuple data
/// to the end of the page, preserving line-pointer order semantics.
pub fn repairFragmentation(page: []u8) void {
    const hdr = bufpage.header(page);
    const max_off = bufpage.pageGetMaxOffsetNumber(page);
    // Collect live items, sort by current lp_off descending, rewrite
    // from pd_special downward (PostgreSQL compacts in offset order;
    // exact placement is not format-visible).
    var items: [bufpage.MaxOffsetNumber]struct { off: OffsetNumber, src: usize, len: usize } = undefined;
    var n: usize = 0;
    var off: OffsetNumber = bufpage.FirstOffsetNumber;
    while (off <= max_off) : (off += 1) {
        const id = bufpage.pageGetItemId(page, off);
        if (id.lp_flags == bufpage.LP_NORMAL) {
            items[n] = .{ .off = off, .src = id.lp_off, .len = id.lp_len };
            n += 1;
        }
    }
    // Copy live tuples to a scratch buffer first (overlap-safe).
    var scratch: [BLCKSZ]u8 = undefined;
    var scratch_len: usize = 0;
    var new_offs: [bufpage.MaxOffsetNumber]usize = undefined;
    for (items[0..n], 0..) |it, idx| {
        @memcpy(scratch[scratch_len..][0..it.len], page[it.src..][0..it.len]);
        new_offs[idx] = scratch_len;
        scratch_len += bufpage.maxAlign(it.len);
    }
    var upper: usize = hdr.pd_special;
    // Place in reverse so scratch offsets map monotonically.
    var idx: usize = n;
    while (idx > 0) {
        idx -= 1;
        const it = items[idx];
        upper -= bufpage.maxAlign(it.len);
        @memcpy(page[upper..][0..it.len], scratch[new_offs[idx]..][0..it.len]);
        const id = bufpage.pageGetItemId(page, it.off);
        id.lp_off = @intCast(upper);
    }
    hdr.pd_upper = @intCast(upper);
    // Recompute PD_HAS_FREE_LINES.
    hdr.pd_flags &= ~bufpage.PD_HAS_FREE_LINES;
    off = bufpage.FirstOffsetNumber;
    while (off <= max_off) : (off += 1) {
        if (bufpage.pageGetItemId(page, off).lp_flags == bufpage.LP_UNUSED) {
            hdr.pd_flags |= bufpage.PD_HAS_FREE_LINES;
            break;
        }
    }
}

// ---------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------

const testing = std.testing;

const TestEnv = struct {
    arena: std.heap.ArenaAllocator,
    smgr: smgr_mod.StorageManager,
    pool: bufmgr.BufferPool,
    wal: *xlog.WalWriter,
    clog: clog_mod.Clog,
    heap: Heap,
    rel: HeapRel,
    dir: []u8,
    wal_dir: []u8,

    fn init(tmp: *testing.TmpDir) !*TestEnv {
        const alloc = testing.allocator;
        const self = try alloc.create(TestEnv);
        errdefer alloc.destroy(self);
        self.arena = std.heap.ArenaAllocator.init(alloc);
        const aalloc = self.arena.allocator();
        self.dir = try std.fs.path.join(alloc, &.{ ".zig-cache/tmp", &tmp.sub_path });
        self.wal_dir = try std.fs.path.join(alloc, &.{ self.dir, "pg_wal" });
        const clog_dir = try std.fs.path.join(aalloc, &.{ self.dir, "pg_xact" });
        const base_dir = try std.fs.path.join(aalloc, &.{ self.dir, "base", "5" });
        try xlog.makePath(base_dir);
        self.smgr = try smgr_mod.StorageManager.init(alloc, self.dir, .{ .fsync_enabled = false });
        self.pool = try bufmgr.BufferPool.init(alloc, &self.smgr, 64);
        self.wal = try xlog.WalWriter.init(alloc, .{
            .wal_dir = self.wal_dir,
            .seg_size = 1024 * 1024,
            .system_identifier = 12345,
        });
        self.clog = try clog_mod.Clog.init(alloc, clog_dir, .{});
        try self.clog.extend(1000);
        self.heap = .{
            .alloc = alloc,
            .pool = &self.pool,
            .wal = self.wal,
            .clog = &self.clog,
        };
        // Table t(id int4 PK, val text, amount float8)
        const attrs = try aalloc.alloc(relcache.AttrDesc, 3);
        attrs[0] = .{ .attname = "id", .atttypid = types.INT4OID, .attlen = 4, .attnum = 1, .attbyval = true, .attalign = 'i', .attnotnull = true };
        attrs[1] = .{ .attname = "val", .atttypid = types.TEXTOID, .attlen = -1, .attnum = 2, .attbyval = false, .attalign = 'i' };
        attrs[2] = .{ .attname = "amount", .atttypid = types.FLOAT8OID, .attlen = 8, .attnum = 3, .attbyval = true, .attalign = 'd' };
        const relation = try aalloc.create(Relation);
        relation.* = .{
            .rd_id = 16384,
            .rd_rel = .{
                .oid = 16384,
                .relname = "t",
                .relnamespace = catalog.PG_PUBLIC_NAMESPACE,
                .relfilenode = 16384,
                .relnatts = 3,
                .relhasindex = true,
            },
            .rd_att = .{ .natts = 3, .attrs = attrs },
        };
        self.rel = .{
            .rel = relation,
            .locator = .{ .spc_oid = smgr_mod.DEFAULTTABLESPACE_OID, .db_oid = 5, .rel_oid = 16384 },
            .indexed_atts = &.{1},
        };
        return self;
    }

    fn deinit(self: *TestEnv) void {
        self.wal.deinit();
        self.clog.deinit();
        self.pool.deinit();
        self.smgr.deinit();
        self.arena.deinit();
        testing.allocator.free(self.wal_dir);
        testing.allocator.free(self.dir);
        testing.allocator.destroy(self);
    }

    fn commit(self: *TestEnv, xid: TransactionId) !void {
        try self.clog.setTreeStatus(xid, &.{}, .committed, 0);
    }
    fn abort(self: *TestEnv, xid: TransactionId) !void {
        try self.clog.setTreeStatus(xid, &.{}, .aborted, 0);
    }
    fn snap(xmin: TransactionId, xmax: TransactionId, xip: []TransactionId, curcid: u32) Snapshot {
        return .{ .xmin = xmin, .xmax = xmax, .xip = xip, .curcid = curcid };
    }
    fn scanAll(self: *TestEnv, snapshot: *const Snapshot, txn: TxnCtx) ![]i64 {
        var scan = try heapBeginScan(&self.heap, self.rel, snapshot, txn, .mvcc);
        defer scan.deinit();
        var ids = std.ArrayList(i64).empty;
        errdefer ids.deinit(testing.allocator);
        while (try scan.getNext()) |_| try ids.append(testing.allocator, scan.values[0].int);
        return ids.toOwnedSlice(testing.allocator);
    }
};

test "form/deform roundtrip" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const attrs = [_]relcache.AttrDesc{
        .{ .attname = "a", .atttypid = types.INT2OID, .attlen = 2, .attnum = 1, .attbyval = true, .attalign = 's' },
        .{ .attname = "b", .atttypid = types.BOOLOID, .attlen = 1, .attnum = 2, .attbyval = true, .attalign = 'c' },
        .{ .attname = "c", .atttypid = types.TEXTOID, .attlen = -1, .attnum = 3, .attbyval = false, .attalign = 'i' },
        .{ .attname = "d", .atttypid = types.BPCHAROID, .attlen = -1, .attnum = 4, .attbyval = false, .attalign = 'i' },
        .{ .attname = "e", .atttypid = types.TIMESTAMPOID, .attlen = 8, .attnum = 5, .attbyval = true, .attalign = 'd' },
        .{ .attname = "f", .atttypid = types.NAMEOID, .attlen = 64, .attnum = 6, .attbyval = false, .attalign = 'c' },
        .{ .attname = "g", .atttypid = types.INT8OID, .attlen = 8, .attnum = 7, .attbyval = true, .attalign = 'd' },
    };
    const desc = TupleDesc{ .natts = attrs.len, .attrs = &attrs };
    const long_text: [200]u8 = @splat(0x78); // forces 4-byte varlena header
    const values = [_]Datum{
        Datum.fromInt(-7),
        Datum.fromBool(true),
        Datum.fromBytes(&long_text),
        Datum.null_datum,
        Datum.fromTimestamp(123456789),
        Datum.fromBytes("hello"),
        Datum.fromInt(-9000000000),
    };
    const tuple = try formTuple(alloc, desc, &values);
    const hdr = headerOfConst(tuple);
    try testing.expect(hdr.t_infomask & HEAP_HASNULL != 0);
    try testing.expect(hdr.t_infomask & HEAP_HASVARWIDTH != 0);
    try testing.expectEqual(@as(u16, 7), hdr.t_infomask2 & HEAP_NATTS_MASK);
    try testing.expectEqual(@as(u8, 24), hdr.t_hoff); // align(23+1)
    var out: [7]Datum = undefined;
    try deformTuple(desc, tuple, &out);
    try testing.expectEqual(@as(i64, -7), out[0].int);
    try testing.expect(out[1].bool);
    try testing.expectEqualStrings(&long_text, out[2].bytes);
    try testing.expect(out[3].isNull());
    try testing.expectEqual(@as(i64, 123456789), out[4].timestamp);
    try testing.expectEqualStrings("hello", out[5].bytes);
    try testing.expectEqual(@as(i64, -9000000000), out[6].int);

    // Short-form text + no nulls: bitmap still present (hoff covers it).
    const values2 = [_]Datum{
        Datum.fromInt(1),        Datum.fromBool(false),  Datum.fromBytes("hi"),
        Datum.fromBytes("ab  "), Datum.fromTimestamp(0), Datum.fromBytes("n"),
        Datum.fromInt(2),
    };
    const tuple2 = try formTuple(alloc, desc, &values2);
    try testing.expect(headerOfConst(tuple2).t_infomask & HEAP_HASNULL == 0);
    try deformTuple(desc, tuple2, &out);
    try testing.expectEqualStrings("hi", out[2].bytes);
    try testing.expectEqualStrings("ab  ", out[3].bytes);
}

test "insert and snapshot visibility" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try TestEnv.init(&tmp);
    defer env.deinit();

    const tid1 = try heapInsert(&env.heap, env.rel, &.{
        Datum.fromInt(1), Datum.fromBytes("one"), Datum.fromFloat(1.5),
    }, .{ .xid = 100, .cid = 0 }, .{});
    try testing.expectEqual(@as(BlockNumber, 0), tid1.block);
    try testing.expectEqual(@as(OffsetNumber, 1), tid1.offset);

    // Uncommitted: invisible to a snapshot that sees 100 in progress,
    // visible to own transaction at a later command.
    var xip = [_]TransactionId{100};
    var s1 = TestEnv.snap(100, 101, &xip, 0);
    const ids1 = try env.scanAll(&s1, .{ .xid = 200 });
    defer testing.allocator.free(ids1);
    try testing.expectEqual(@as(usize, 0), ids1.len);
    var s_own = TestEnv.snap(100, 101, &xip, 1);
    const ids_own = try env.scanAll(&s_own, .{ .xid = 100, .cid = 1 });
    defer testing.allocator.free(ids_own);
    try testing.expectEqualSlices(i64, &.{1}, ids_own);
    // Same command that inserted it: not yet visible (cmin !< curcid).
    var s_same = TestEnv.snap(100, 101, &xip, 0);
    const ids_same = try env.scanAll(&s_same, .{ .xid = 100, .cid = 0 });
    defer testing.allocator.free(ids_same);
    try testing.expectEqual(@as(usize, 0), ids_same.len);

    try env.commit(100);
    // Snapshot taken before commit (xmax=100): still invisible.
    var s_before = TestEnv.snap(100, 100, &.{}, 0);
    const ids_before = try env.scanAll(&s_before, .{ .xid = 200 });
    defer testing.allocator.free(ids_before);
    try testing.expectEqual(@as(usize, 0), ids_before.len);
    // Snapshot after: visible; hint bit gets set.
    var s_after = TestEnv.snap(101, 101, &.{}, 0);
    const ids_after = try env.scanAll(&s_after, .{ .xid = 200 });
    defer testing.allocator.free(ids_after);
    try testing.expectEqualSlices(i64, &.{1}, ids_after);
    const f = (try fetchTuple(&env.heap, env.rel, tid1, .share)).?;
    try testing.expect(headerOfConst(f.tuple).t_infomask & HEAP_XMIN_COMMITTED != 0);
    releaseFetch(&env.heap, f, .share);

    // Aborted insert: invisible to everyone.
    _ = try heapInsert(&env.heap, env.rel, &.{
        Datum.fromInt(2), Datum.fromBytes("two"), Datum.fromFloat(2.5),
    }, .{ .xid = 101, .cid = 0 }, .{});
    try env.abort(101);
    var s2 = TestEnv.snap(102, 102, &.{}, 0);
    const ids2 = try env.scanAll(&s2, .{ .xid = 200 });
    defer testing.allocator.free(ids2);
    try testing.expectEqualSlices(i64, &.{1}, ids2);
}

test "HOT vs non-HOT update, delete, lock conflict" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try TestEnv.init(&tmp);
    defer env.deinit();
    var tmfd: TM_FailureData = .{};

    const tid = try heapInsert(&env.heap, env.rel, &.{
        Datum.fromInt(1), Datum.fromBytes("one"), Datum.fromFloat(1.0),
    }, .{ .xid = 100, .cid = 0 }, .{});
    try env.commit(100);

    // HOT: indexed column (id) unchanged, fits same page.
    const upd = try heapUpdate(&env.heap, env.rel, tid, &.{
        Datum.fromInt(1), Datum.fromBytes("uno"), Datum.fromFloat(1.0),
    }, .{ .xid = 101, .cid = 0 }, &tmfd);
    try testing.expectEqual(TM_Result.ok, upd.result);
    try testing.expect(upd.hot);
    try testing.expect(!upd.indexed_cols_changed);
    try testing.expectEqual(tid.block, upd.new_tid.block);
    {
        const f = (try fetchTuple(&env.heap, env.rel, tid, .share)).?;
        const hdr = headerOfConst(f.tuple);
        try testing.expect(hdr.t_infomask2 & HEAP_HOT_UPDATED != 0);
        try testing.expectEqual(@as(TransactionId, 101), hdr.t_xmax);
        try testing.expect(tupleCtid(hdr).eql(upd.new_tid));
        releaseFetch(&env.heap, f, .share);
        const f2 = (try fetchTuple(&env.heap, env.rel, upd.new_tid, .share)).?;
        try testing.expect(headerOfConst(f2.tuple).t_infomask2 & HEAP_ONLY_TUPLE != 0);
        releaseFetch(&env.heap, f2, .share);
    }
    // Before 101 commits, old snapshot sees old version; after, new.
    var xip = [_]TransactionId{101};
    var s_mid = TestEnv.snap(101, 102, &xip, 0);
    var scan = try heapBeginScan(&env.heap, env.rel, &s_mid, .{ .xid = 200 }, .mvcc);
    try testing.expect((try scan.getNext()) != null);
    try testing.expectEqualStrings("one", scan.values[1].bytes);
    try testing.expect((try scan.getNext()) == null);
    scan.deinit();
    try env.commit(101);
    var s_after = TestEnv.snap(102, 102, &.{}, 0);
    var scan2 = try heapBeginScan(&env.heap, env.rel, &s_after, .{ .xid = 200 }, .mvcc);
    try testing.expect((try scan2.getNext()) != null);
    try testing.expectEqualStrings("uno", scan2.values[1].bytes);
    try testing.expect((try scan2.getNext()) == null);
    scan2.deinit();

    // Non-HOT: indexed column changes.
    const upd2 = try heapUpdate(&env.heap, env.rel, upd.new_tid, &.{
        Datum.fromInt(2), Datum.fromBytes("dos"), Datum.fromFloat(2.0),
    }, .{ .xid = 102, .cid = 0 }, &tmfd);
    try testing.expectEqual(TM_Result.ok, upd2.result);
    try testing.expect(!upd2.hot);
    try testing.expect(upd2.indexed_cols_changed);
    try env.commit(102);
    var s3 = TestEnv.snap(103, 103, &.{}, 0);
    const ids = try env.scanAll(&s3, .{ .xid = 200 });
    defer testing.allocator.free(ids);
    try testing.expectEqualSlices(i64, &.{2}, ids);

    // Lock conflict: 103 locks, 104 update -> being_modified.
    try testing.expectEqual(TM_Result.ok, try heapLockTuple(
        &env.heap,
        env.rel,
        upd2.new_tid,
        .{ .xid = 103, .cid = 0 },
        .exclusive,
        &tmfd,
    ));
    const blocked = try heapUpdate(&env.heap, env.rel, upd2.new_tid, &.{
        Datum.fromInt(2), Datum.fromBytes("x"), Datum.fromFloat(0),
    }, .{ .xid = 104, .cid = 0 }, &tmfd);
    try testing.expectEqual(TM_Result.being_modified, blocked.result);
    try testing.expectEqual(@as(TransactionId, 103), tmfd.xmax);
    // Locker aborts; update now succeeds. (Abort leaves xmax=103 with
    // LOCK_ONLY; satisfiesUpdate consults CLOG.)
    try env.abort(103);
    const upd3 = try heapUpdate(&env.heap, env.rel, upd2.new_tid, &.{
        Datum.fromInt(2), Datum.fromBytes("zwei"), Datum.fromFloat(2.0),
    }, .{ .xid = 104, .cid = 0 }, &tmfd);
    try testing.expectEqual(TM_Result.ok, upd3.result);
    try env.commit(104);

    // Delete: visible before commit to old snapshot, gone after.
    try testing.expectEqual(TM_Result.ok, try heapDelete(
        &env.heap,
        env.rel,
        upd3.new_tid,
        .{ .xid = 105, .cid = 0 },
        &tmfd,
    ));
    var xip5 = [_]TransactionId{105};
    var s_del_mid = TestEnv.snap(105, 106, &xip5, 0);
    const ids_mid = try env.scanAll(&s_del_mid, .{ .xid = 200 });
    defer testing.allocator.free(ids_mid);
    try testing.expectEqualSlices(i64, &.{2}, ids_mid);
    try env.commit(105);
    var s_del = TestEnv.snap(106, 106, &.{}, 0);
    const ids_del = try env.scanAll(&s_del, .{ .xid = 200 });
    defer testing.allocator.free(ids_del);
    try testing.expectEqual(@as(usize, 0), ids_del.len);
    // Second delete by another txn: already deleted.
    try testing.expectEqual(TM_Result.deleted, try heapDelete(
        &env.heap,
        env.rel,
        upd3.new_tid,
        .{ .xid = 106, .cid = 0 },
        &tmfd,
    ));
}

test "pruning collapses dead HOT chain" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try TestEnv.init(&tmp);
    defer env.deinit();
    var tmfd: TM_FailureData = .{};

    const tid = try heapInsert(&env.heap, env.rel, &.{
        Datum.fromInt(1), Datum.fromBytes("v1"), Datum.fromFloat(0),
    }, .{ .xid = 100, .cid = 0 }, .{});
    try env.commit(100);
    const upd1 = try heapUpdate(&env.heap, env.rel, tid, &.{
        Datum.fromInt(1), Datum.fromBytes("v2"), Datum.fromFloat(0),
    }, .{ .xid = 101, .cid = 0 }, &tmfd);
    try testing.expect(upd1.hot);
    try env.commit(101);
    const upd2 = try heapUpdate(&env.heap, env.rel, upd1.new_tid, &.{
        Datum.fromInt(1), Datum.fromBytes("v3"), Datum.fromFloat(0),
    }, .{ .xid = 102, .cid = 0 }, &tmfd);
    try testing.expect(upd2.hot);
    try env.commit(102);

    // Horizon past both updaters: root + v2 dead, v3 live.
    env.heap.oldest_xmin.store(200, .release);
    const buf = try env.pool.readBuffer(env.rel.locator, .main, 0);
    env.pool.lockBuffer(buf, .exclusive);
    const changed = try prunePageLocked(&env.heap, env.rel, buf, 0, .{ .xid = 200 });
    try testing.expect(changed >= 2);
    const page = env.pool.page(buf);
    try testing.expectEqual(bufpage.LP_REDIRECT, bufpage.pageGetItemId(page, tid.offset).lp_flags);
    try testing.expectEqual(@as(u15, @intCast(upd2.new_tid.offset)), bufpage.pageGetItemId(page, tid.offset).lp_off);
    try testing.expectEqual(bufpage.LP_UNUSED, bufpage.pageGetItemId(page, upd1.new_tid.offset).lp_flags);
    env.pool.unlockBuffer(buf, .exclusive);
    env.pool.unpinBuffer(buf);

    var s = TestEnv.snap(200, 200, &.{}, 0);
    var scan = try heapBeginScan(&env.heap, env.rel, &s, .{ .xid = 201 }, .mvcc);
    try testing.expect((try scan.getNext()) != null);
    try testing.expectEqualStrings("v3", scan.values[1].bytes);
    try testing.expect((try scan.getNext()) == null);
    scan.deinit();

    // Delete the live version; whole chain dead -> root LP_DEAD.
    try testing.expectEqual(TM_Result.ok, try heapDelete(
        &env.heap,
        env.rel,
        upd2.new_tid,
        .{ .xid = 103, .cid = 0 },
        &tmfd,
    ));
    try env.commit(103);
    const buf2 = try env.pool.readBuffer(env.rel.locator, .main, 0);
    env.pool.lockBuffer(buf2, .exclusive);
    _ = try prunePageLocked(&env.heap, env.rel, buf2, 0, .{ .xid = 200 });
    const page2 = env.pool.page(buf2);
    // Root was a redirect; fully-dead redirect becomes LP_UNUSED.
    try testing.expectEqual(bufpage.LP_UNUSED, bufpage.pageGetItemId(page2, tid.offset).lp_flags);
    try testing.expectEqual(bufpage.LP_UNUSED, bufpage.pageGetItemId(page2, upd2.new_tid.offset).lp_flags);
    env.pool.unlockBuffer(buf2, .exclusive);
    env.pool.unpinBuffer(buf2);
}

test "FSM guides insert to page with space and extends" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try TestEnv.init(&tmp);
    defer env.deinit();

    // ~200-byte rows: a page holds roughly 35; insert 80.
    const filler: [180]u8 = @splat(0x79);
    var last_block: BlockNumber = 0;
    for (0..80) |i| {
        const tid = try heapInsert(&env.heap, env.rel, &.{
            Datum.fromInt(@intCast(i)), Datum.fromBytes(&filler), Datum.fromFloat(0),
        }, .{ .xid = 100, .cid = @intCast(i) }, .{});
        last_block = tid.block;
    }
    try env.commit(100);
    try testing.expect(last_block >= 2);
    try testing.expect(try env.smgr.nblocks(env.rel.locator, .fsm) >= 1);
    var s = TestEnv.snap(101, 101, &.{}, 0);
    const ids = try env.scanAll(&s, .{ .xid = 200 });
    defer testing.allocator.free(ids);
    try testing.expectEqual(@as(usize, 80), ids.len);
    // FSM category sanity.
    try testing.expectEqual(@as(u8, 255), fsmSpaceAvailToCat(8160));
    try testing.expectEqual(@as(u8, 254), fsmSpaceAvailToCat(8159));
    try testing.expectEqual(@as(u8, 1), fsmSpaceAvailToCat(32));
    try testing.expectEqual(@as(usize, 8160), fsmSpaceCatToAvail(255));
}

test "WAL records readable and well-formed" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = try TestEnv.init(&tmp);
    defer env.deinit();
    var tmfd: TM_FailureData = .{};

    const tid = try heapInsert(&env.heap, env.rel, &.{
        Datum.fromInt(1), Datum.fromBytes("one"), Datum.fromFloat(1),
    }, .{ .xid = 100, .cid = 0 }, .{});
    try env.commit(100);
    const u = try heapUpdate(&env.heap, env.rel, tid, &.{
        Datum.fromInt(1), Datum.fromBytes("uno"), Datum.fromFloat(1),
    }, .{ .xid = 101, .cid = 0 }, &tmfd);
    try testing.expect(u.hot);
    try env.commit(101);
    try testing.expectEqual(TM_Result.ok, try heapLockTuple(
        &env.heap,
        env.rel,
        u.new_tid,
        .{ .xid = 102, .cid = 0 },
        .exclusive,
        &tmfd,
    ));
    try env.abort(102);
    try testing.expectEqual(TM_Result.ok, try heapDelete(
        &env.heap,
        env.rel,
        u.new_tid,
        .{ .xid = 103, .cid = 0 },
        &tmfd,
    ));
    try env.commit(103);
    env.heap.oldest_xmin.store(200, .release);
    const buf = try env.pool.readBuffer(env.rel.locator, .main, 0);
    env.pool.lockBuffer(buf, .exclusive);
    _ = try prunePageLocked(&env.heap, env.rel, buf, 0, .{ .xid = 200 });
    env.pool.unlockBuffer(buf, .exclusive);
    env.pool.unpinBuffer(buf);

    try env.wal.flush(env.wal.insertPosition());
    const seg_size: u64 = 1024 * 1024;
    var reader = try xlog.Reader.init(
        testing.allocator,
        env.wal_dir,
        seg_size,
        1,
        seg_size + xlog.SizeOfXLogLongPHD,
    );
    defer reader.deinit();

    var seen = std.ArrayList(struct { rmid: xlog.RmgrId, info: u8 }).empty;
    defer seen.deinit(testing.allocator);
    while (try reader.next()) |*rec| {
        var r = rec.*;
        defer r.deinit(testing.allocator);
        try seen.append(testing.allocator, .{ .rmid = r.rmid, .info = r.info });
        if (r.rmid == .heap and r.info & XLOG_HEAP_OPMASK == XLOG_HEAP_INSERT) {
            // First insert on new page: INIT_PAGE; main data is
            // xl_heap_insert (3 bytes); block 0 data starts with
            // xl_heap_header (5 bytes).
            try testing.expect(r.info & XLOG_HEAP_INIT_PAGE != 0);
            try testing.expectEqual(SizeOfHeapInsert, r.main_data.len);
            try testing.expectEqual(@as(usize, 1), r.blocks.len);
            try testing.expect(r.blocks[0].data.len > SizeOfHeapHeader);
            const xlhdr = std.mem.bytesAsValue(XlHeapHeader, r.blocks[0].data[0..SizeOfHeapHeader]);
            try testing.expectEqual(@as(u16, 3), xlhdr.t_infomask2 & HEAP_NATTS_MASK);
        }
        if (r.rmid == .heap and r.info & XLOG_HEAP_OPMASK == XLOG_HEAP_HOT_UPDATE) {
            try testing.expectEqual(SizeOfHeapUpdate, r.main_data.len);
            const xlrec = std.mem.bytesAsValue(XlHeapUpdate, r.main_data[0..SizeOfHeapUpdate]);
            try testing.expectEqual(tid.offset, xlrec.old_offnum);
            try testing.expectEqual(u.new_tid.offset, xlrec.new_offnum);
            try testing.expect(xlrec.flags & XLH_UPDATE_CONTAINS_NEW_TUPLE != 0);
        }
        if (r.rmid == .heap2) {
            try testing.expectEqual(XLOG_HEAP2_PRUNE_ON_ACCESS, r.info);
            try testing.expect(r.main_data.len >= SizeOfHeapPrune);
            const flags = std.mem.readInt(u16, r.main_data[0..2], .little);
            try testing.expect(flags & XLHP_CLEANUP_LOCK != 0);
        }
    }
    try testing.expectEqual(xlog.ReadStatus.end_of_wal, reader.status);
    // insert, hot update, lock, delete, prune
    try testing.expectEqual(@as(usize, 5), seen.items.len);
    try testing.expectEqual(xlog.RmgrId.heap, seen.items[0].rmid);
    try testing.expectEqual(xlog.RmgrId.heap2, seen.items[4].rmid);
}
