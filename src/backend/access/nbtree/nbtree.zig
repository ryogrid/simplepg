//! B-tree access method (design/02 §2.5, design/06 §7).
//!
//! Port of the core of PostgreSQL's nbtree (src/backend/access/nbtree/)
//! for the simplepg subset: page format, metapage, pivot tuples with
//! suffix truncation, heap-TID tiebreaker (BTREE_VERSION 4 heapkeyspace
//! semantics), Lehman-Yao high keys and right links, page splits, root
//! split / new root, unique enforcement, forward/backward index scans
//! with ScanKeys, and bottom-up index build for CREATE INDEX /
//! ALTER TABLE ADD PRIMARY KEY.
//!
//! On-disk layouts verified against the REL_19_0 oracle headers
//! (nbtree.h, nbtxlog.h, itup.h, itemptr.h, skey.h):
//!   - BTPageOpaqueData: 16 bytes special space
//!     (btpo_prev u32, btpo_next u32, btpo_level u32, btpo_flags u16,
//!     btpo_cycleid u16).
//!   - BTMetaPageData at PageGetContents (offset 24): btm_magic
//!     0x053162, btm_version 4, btm_root, btm_level, btm_fastroot,
//!     btm_fastlevel, btm_last_cleanup_num_delpages,
//!     btm_last_cleanup_num_heap_tuples (float8), btm_allequalimage.
//!   - IndexTupleData: 6-byte t_tid (BlockIdData hi/lo u16 + offset
//!     u16) + u16 t_info (size 0x1FFF, INDEX_AM_RESERVED_BIT 0x2000 =
//!     INDEX_ALT_TID_MASK, INDEX_VAR_MASK 0x4000, INDEX_NULL_MASK
//!     0x8000). Null bitmap (INDEX_MAX_KEYS=32 bits = 4 bytes, bit set =
//!     NOT null) follows the header when INDEX_NULL_MASK is set; data
//!     starts at MAXALIGN(8) or MAXALIGN(8+4)=16.
//!   - Pivot tuples: INDEX_ALT_TID_MASK set, BT_IS_POSTING (0x2000 in
//!     t_tid offset) clear; low 12 bits of t_tid offset = number of key
//!     columns stored (suffix truncation: omitted columns are minus
//!     infinity); BT_PIVOT_HEAP_TID_ATTR (0x1000) means a heap TID
//!     tiebreaker is stored in the last 6 bytes of the tuple; t_tid
//!     block number is the downlink (internal) or top-parent (leaf
//!     high key).
//!   - Posting-list tuples (deduplication): INDEX_ALT_TID_MASK +
//!     BT_IS_POSTING set; low 12 bits of t_tid offset = number of heap
//!     TIDs; t_tid block number = byte offset of the TID array within
//!     the tuple. READ support only: scans expand posting lists and
//!     unique checks inspect every TID, but this implementation never
//!     writes posting lists (deduplicate_items=off equivalent,
//!     design/02 §2.5). Splits move posting tuples as opaque items, so
//!     encountering one cannot corrupt the tree.
//!   - WAL (RM_BTREE_ID=11): XLOG_BTREE_INSERT_LEAF 0x00,
//!     INSERT_UPPER 0x10, INSERT_META 0x20, SPLIT_L 0x30, SPLIT_R 0x40,
//!     NEWROOT 0xA0, with xl_btree_insert {offnum u16} + tuple,
//!     xl_btree_split {level u32, firstrightoff u16, newitemoff u16,
//!     postingoff u16}, xl_btree_newroot {rootblk u32, level u32}.
//!     Block-reference assignments follow nbtxlog.h. Index build logs
//!     each new page as a full-page image (XLOG_FPI, log_newpage
//!     equivalent) rather than a dedicated build record, matching
//!     PostgreSQL's btbuild WAL behavior.
//!
//! Deviations, deliberate: no INCLUDE columns, no opclass options
//! beyond ASC/DESC and NULLS FIRST/LAST, C collation only for text
//! (design/06 §7), no vacuum/page deletion, no dedup writing, insert
//! descent takes exclusive locks with lock coupling (simpler than
//! PostgreSQL's share-lock descent + cleanup locks; correctness first).

const std = @import("std");
const bufpage = @import("../../storage/page/bufpage.zig");
const bufmgr = @import("../../storage/buffer/bufmgr.zig");
const smgr_mod = @import("../../storage/smgr/smgr.zig");
const xlog = @import("../transam/xlog.zig");
const datum_mod = @import("../../utils/adt/datum.zig");
const types = @import("../../utils/adt/types.zig");

pub const Datum = datum_mod.Datum;
pub const Oid = types.Oid;
pub const BlockNumber = smgr_mod.BlockNumber;
pub const RelFileLocator = smgr_mod.RelFileLocator;
pub const BufferPool = bufmgr.BufferPool;
pub const Buffer = bufmgr.Buffer;

const BLCKSZ = bufpage.BLCKSZ;
const maxAlign = bufpage.maxAlign;

// ---------------------------------------------------------------- constants

pub const BTREE_METAPAGE: BlockNumber = 0;
pub const BTREE_MAGIC: u32 = 0x053162;
pub const BTREE_VERSION: u32 = 4;
pub const BTREE_MIN_VERSION: u32 = 2;
pub const P_NONE: BlockNumber = 0;
pub const INDEX_MAX_KEYS: usize = 32;

/// BTMaxItemSize (nbtree.h): 1/3 of usable page space minus a TID.
pub const BTMaxItemSize: usize = blk: {
    const usable = BLCKSZ - maxAlign(bufpage.SizeOfPageHeaderData + 3 * @sizeOf(bufpage.ItemIdData)) - maxAlign(@sizeOf(BTPageOpaqueData));
    break :blk (usable / 3) & ~(bufpage.MAXALIGN - 1) - maxAlign(6);
};

pub const BTREE_DEFAULT_FILLFACTOR: u32 = 90;
pub const BTREE_NONLEAF_FILLFACTOR: u32 = 70;

// btpo_flags bits (nbtree.h)
pub const BTP_LEAF: u16 = 1 << 0;
pub const BTP_ROOT: u16 = 1 << 1;
pub const BTP_DELETED: u16 = 1 << 2;
pub const BTP_META: u16 = 1 << 3;
pub const BTP_HALF_DEAD: u16 = 1 << 4;
pub const BTP_SPLIT_END: u16 = 1 << 5;
pub const BTP_HAS_GARBAGE: u16 = 1 << 6;
pub const BTP_INCOMPLETE_SPLIT: u16 = 1 << 7;
pub const BTP_HAS_FULLXID: u16 = 1 << 8;

// t_info bits (itup.h / nbtree.h)
pub const INDEX_SIZE_MASK: u16 = 0x1FFF;
pub const INDEX_ALT_TID_MASK: u16 = 0x2000;
pub const INDEX_VAR_MASK: u16 = 0x4000;
pub const INDEX_NULL_MASK: u16 = 0x8000;
pub const BT_OFFSET_MASK: u16 = 0x0FFF;
pub const BT_PIVOT_HEAP_TID_ATTR: u16 = 0x1000;
pub const BT_IS_POSTING: u16 = 0x2000;

// WAL info codes (nbtxlog.h)
pub const XLOG_BTREE_INSERT_LEAF: u8 = 0x00;
pub const XLOG_BTREE_INSERT_UPPER: u8 = 0x10;
pub const XLOG_BTREE_INSERT_META: u8 = 0x20;
pub const XLOG_BTREE_SPLIT_L: u8 = 0x30;
pub const XLOG_BTREE_SPLIT_R: u8 = 0x40;
pub const XLOG_BTREE_NEWROOT: u8 = 0xA0;
/// XLOG_FPI (pg_control.h): full-page image, used by index build.
pub const XLOG_FPI: u8 = 0xA0;

// B-tree strategy numbers (skey.h / stratnum.h)
pub const Strategy = enum(u16) {
    less = 1, // BTLessStrategyNumber
    less_equal = 2,
    equal = 3,
    greater_equal = 4,
    greater = 5,
};

pub const BTPageOpaqueData = extern struct {
    btpo_prev: BlockNumber,
    btpo_next: BlockNumber,
    btpo_level: u32,
    btpo_flags: u16,
    btpo_cycleid: u16,
};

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

comptime {
    std.debug.assert(@sizeOf(BTPageOpaqueData) == 16);
    std.debug.assert(@offsetOf(BTMetaPageData, "btm_magic") == 0);
    std.debug.assert(@offsetOf(BTMetaPageData, "btm_root") == 8);
    std.debug.assert(@offsetOf(BTMetaPageData, "btm_fastroot") == 16);
    std.debug.assert(@offsetOf(BTMetaPageData, "btm_last_cleanup_num_heap_tuples") == 32);
    std.debug.assert(@offsetOf(BTMetaPageData, "btm_allequalimage") == 40);
    std.debug.assert(BTMaxItemSize == 2704);
}

/// ItemPointerData, in-memory form. On disk: bi_hi u16, bi_lo u16,
/// ip_posid u16 (itemptr.h).
pub const ItemPointer = struct {
    block: BlockNumber = 0,
    offset: u16 = 0,

    pub fn eql(a: ItemPointer, b: ItemPointer) bool {
        return a.block == b.block and a.offset == b.offset;
    }
    pub fn order(a: ItemPointer, b: ItemPointer) std.math.Order {
        if (a.block != b.block) return std.math.order(a.block, b.block);
        return std.math.order(a.offset, b.offset);
    }
    pub const min: ItemPointer = .{ .block = 0, .offset = 0 };
    pub const max: ItemPointer = .{ .block = std.math.maxInt(u32), .offset = std.math.maxInt(u16) };
};

fn writeTid(dst: []u8, tid: ItemPointer) void {
    std.mem.writeInt(u16, dst[0..2], @intCast(tid.block >> 16), .little);
    std.mem.writeInt(u16, dst[2..4], @intCast(tid.block & 0xFFFF), .little);
    std.mem.writeInt(u16, dst[4..6], tid.offset, .little);
}

fn readTid(src: []const u8) ItemPointer {
    const hi = std.mem.readInt(u16, src[0..2], .little);
    const lo = std.mem.readInt(u16, src[2..4], .little);
    return .{
        .block = (@as(u32, hi) << 16) | lo,
        .offset = std.mem.readInt(u16, src[4..6], .little),
    };
}

// ---------------------------------------------------------------- descriptors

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

pub const IndexDesc = struct {
    loc: RelFileLocator,
    keys: []const KeyColumn,
    unique: bool = false,
    /// NULLS NOT DISTINCT (default false: NULLs are distinct).
    nulls_not_distinct: bool = false,
    fillfactor: u32 = BTREE_DEFAULT_FILLFACTOR,
};

/// Heap-tuple visibility for unique enforcement. The heap AM (parallel
/// work) supplies this; without it every existing tuple is assumed live.
pub const HeapVisibility = struct {
    ctx: *anyopaque,
    /// Return true if the heap tuple at `tid` is live for uniqueness
    /// purposes (committed and not deleted, or inserted by our own
    /// transaction). Dead/aborted tuples do not block a unique insert.
    is_live_fn: *const fn (ctx: *anyopaque, tid: ItemPointer) bool,
};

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

pub const Error = error{
    UniqueViolation,
    IndexRowTooBig,
    UnsupportedType,
    UnsupportedTupleForm, // e.g. TOAST pointer / compressed varlena in index
    CorruptIndex,
    OutOfMemory,
} || bufmgr.Error;

// ---------------------------------------------------------------- comparison

/// B-tree comparison of two non-null values of (possibly cross-family)
/// types. `type_oid` is the index column type and governs semantics
/// (bpchar trailing spaces, oid unsignedness, float NaN ordering).
pub fn compareValues(type_oid: Oid, a: Datum, b: Datum) std.math.Order {
    std.debug.assert(!a.isNull() and !b.isNull());
    // Cross-family numeric (int column vs float argument and vice versa).
    if ((a == .int and b == .float) or (a == .float and b == .int)) {
        return compareFloats(datumAsFloat(a), datumAsFloat(b));
    }
    return switch (a) {
        .bool => std.math.order(@intFromBool(a.bool), @intFromBool(b.bool)),
        .int => if (type_oid == types.OIDOID)
            std.math.order(@as(u32, @intCast(a.int)), @as(u32, @intCast(b.int)))
        else
            std.math.order(a.int, b.int),
        .float => compareFloats(a.float, b.float),
        .timestamp => std.math.order(a.timestamp, b.timestamp),
        .bytes => switch (type_oid) {
            types.BPCHAROID => types.bpcharCmp(a.bytes, b.bytes),
            types.NAMEOID => std.mem.order(u8, cString(a.bytes), cString(b.bytes)),
            types.CHAROID => std.math.order(
                @as(i8, @bitCast(if (a.bytes.len > 0) a.bytes[0] else 0)),
                @as(i8, @bitCast(if (b.bytes.len > 0) b.bytes[0] else 0)),
            ),
            // text/varchar, C collation: bytewise (design/06 §7).
            else => std.mem.order(u8, a.bytes, b.bytes),
        },
        .null => unreachable,
    };
}

fn datumAsFloat(d: Datum) f64 {
    return switch (d) {
        .int => @floatFromInt(d.int),
        .float => d.float,
        else => unreachable,
    };
}

/// float8cmp semantics: NaN greater than all non-NaN, NaN = NaN,
/// -0.0 = +0.0.
pub fn compareFloats(a: f64, b: f64) std.math.Order {
    const a_nan = std.math.isNan(a);
    const b_nan = std.math.isNan(b);
    if (a_nan and b_nan) return .eq;
    if (a_nan) return .gt;
    if (b_nan) return .lt;
    if (a < b) return .lt;
    if (a > b) return .gt;
    return .eq; // includes -0.0 vs +0.0
}

fn cString(s: []const u8) []const u8 {
    const end = std.mem.indexOfScalar(u8, s, 0) orelse s.len;
    return s[0..end];
}

/// Compare one key column honoring DESC / NULLS FIRST/LAST. Returns
/// order in index order.
pub fn compareColumn(col: KeyColumn, a: Datum, b: Datum) std.math.Order {
    if (a.isNull() and b.isNull()) return .eq;
    if (a.isNull()) return if (col.nullsFirst()) .lt else .gt;
    if (b.isNull()) return if (col.nullsFirst()) .gt else .lt;
    const ord = compareValues(col.type_oid, a, b);
    return if (col.desc) ord.invert() else ord;
}

/// Compare two full keys (values only, no TID) in index order.
pub fn compareKeys(desc: IndexDesc, a: []const Datum, b: []const Datum) std.math.Order {
    for (desc.keys, 0..) |col, i| {
        const ord = compareColumn(col, a[i], b[i]);
        if (ord != .eq) return ord;
    }
    return .eq;
}

// ---------------------------------------------------------------- tuple form/deform

fn alignFor(typalign: u8) usize {
    return switch (typalign) {
        'c' => 1,
        's' => 2,
        'i' => 4,
        'd' => 8,
        else => 1,
    };
}

fn alignUp(off: usize, alignment: usize) usize {
    return (off + alignment - 1) & ~(alignment - 1);
}

/// Varlena header size for a payload: short (1-byte) header when the
/// total fits in 126 bytes, else 4-byte uncompressed header. Matches
/// what index_form_tuple stores for a detoasted datum that PostgreSQL
/// would have short-headered on the heap; either form reads back
/// identically.
fn varlenaTotalLen(payload_len: usize) usize {
    return if (payload_len + 1 <= 126) payload_len + 1 else payload_len + 4;
}

fn writeVarlena(dst: []u8, payload: []const u8) usize {
    if (payload.len + 1 <= 126) {
        dst[0] = @intCast(((payload.len + 1) << 1) | 1);
        @memcpy(dst[1..][0..payload.len], payload);
        return payload.len + 1;
    }
    const total = payload.len + 4;
    std.mem.writeInt(u32, dst[0..4], @intCast(total << 2), .little);
    @memcpy(dst[4..][0..payload.len], payload);
    return total;
}

/// Parse a varlena at `src`; returns payload and total consumed length.
fn readVarlena(src: []const u8) Error!struct { payload: []const u8, total: usize } {
    if (src.len == 0) return error.CorruptIndex;
    const b0 = src[0];
    if (b0 & 1 == 1) {
        // 1-byte header (short), or 1-byte external (TOAST pointer).
        if (b0 == 0x01) return error.UnsupportedTupleForm; // VARATT_IS_EXTERNAL
        const total = b0 >> 1;
        if (total < 1 or total > src.len) return error.CorruptIndex;
        return .{ .payload = src[1..total], .total = total };
    }
    if (src.len < 4) return error.CorruptIndex;
    const header = std.mem.readInt(u32, src[0..4], .little);
    if (header & 3 == 2) return error.UnsupportedTupleForm; // 4B compressed
    const total = header >> 2;
    if (total < 4 or total > src.len) return error.CorruptIndex;
    return .{ .payload = src[4..total], .total = total };
}

fn attrStoredLen(ti: types.TypeInfo, d: Datum) usize {
    if (ti.typlen == -1) return varlenaTotalLen(d.bytes.len);
    return @intCast(ti.typlen);
}

fn writeAttr(dst: []u8, ti: types.TypeInfo, d: Datum) usize {
    if (ti.typlen == -1) return writeVarlena(dst, d.bytes);
    const len: usize = @intCast(ti.typlen);
    @memset(dst[0..len], 0);
    switch (ti.oid) {
        types.BOOLOID => dst[0] = @intFromBool(d.bool),
        types.CHAROID => dst[0] = if (d.bytes.len > 0) d.bytes[0] else 0,
        types.NAMEOID => {
            const n = @min(d.bytes.len, len - 1);
            @memcpy(dst[0..n], d.bytes[0..n]);
        },
        types.INT2OID => std.mem.writeInt(i16, dst[0..2], @intCast(d.int), .little),
        types.INT4OID, types.OIDOID => std.mem.writeInt(i32, dst[0..4], @intCast(d.int), .little),
        types.INT8OID => std.mem.writeInt(i64, dst[0..8], d.int, .little),
        types.FLOAT4OID => std.mem.writeInt(u32, dst[0..4], @bitCast(@as(f32, @floatCast(d.float))), .little),
        types.FLOAT8OID => std.mem.writeInt(u64, dst[0..8], @bitCast(d.float), .little),
        types.TIMESTAMPOID, types.TIMESTAMPTZOID => std.mem.writeInt(i64, dst[0..8], d.timestamp, .little),
        else => unreachable,
    }
    return len;
}

fn readAttr(src: []const u8, ti: types.TypeInfo) Error!struct { value: Datum, len: usize } {
    if (ti.typlen == -1) {
        const v = try readVarlena(src);
        return .{ .value = Datum.fromBytes(v.payload), .len = v.total };
    }
    const len: usize = @intCast(ti.typlen);
    if (src.len < len) return error.CorruptIndex;
    const value: Datum = switch (ti.oid) {
        types.BOOLOID => Datum.fromBool(src[0] != 0),
        types.CHAROID => Datum.fromBytes(src[0..1]),
        types.NAMEOID => Datum.fromBytes(cString(src[0..len])),
        types.INT2OID => Datum.fromInt(std.mem.readInt(i16, src[0..2], .little)),
        types.INT4OID => Datum.fromInt(std.mem.readInt(i32, src[0..4], .little)),
        types.OIDOID => Datum.fromInt(std.mem.readInt(u32, src[0..4], .little)),
        types.INT8OID => Datum.fromInt(std.mem.readInt(i64, src[0..8], .little)),
        types.FLOAT4OID => Datum.fromFloat(@as(f32, @bitCast(std.mem.readInt(u32, src[0..4], .little)))),
        types.FLOAT8OID => Datum.fromFloat(@bitCast(std.mem.readInt(u64, src[0..8], .little))),
        types.TIMESTAMPOID, types.TIMESTAMPTZOID => Datum.fromTimestamp(std.mem.readInt(i64, src[0..8], .little)),
        else => return error.UnsupportedType,
    };
    return .{ .value = value, .len = len };
}

pub const TupleKind = enum { data, pivot, posting };

pub fn tupleKind(tuple: []const u8) TupleKind {
    const t_info = std.mem.readInt(u16, tuple[6..8], .little);
    if (t_info & INDEX_ALT_TID_MASK == 0) return .data;
    const offset = std.mem.readInt(u16, tuple[4..6], .little);
    return if (offset & BT_IS_POSTING != 0) .posting else .pivot;
}

pub fn tupleSize(tuple: []const u8) usize {
    return std.mem.readInt(u16, tuple[6..8], .little) & INDEX_SIZE_MASK;
}

/// Heap TID of a data tuple; first TID of a posting tuple.
pub fn tupleHeapTid(tuple: []const u8) ItemPointer {
    return switch (tupleKind(tuple)) {
        .data => readTid(tuple[0..6]),
        .posting => readTid(postingTids(tuple)[0..6]),
        .pivot => unreachable,
    };
}

fn postingTids(tuple: []const u8) []const u8 {
    const off = readTid(tuple[0..6]).block; // posting offset abuse
    const n = postingCount(tuple);
    return tuple[off .. off + n * 6];
}

pub fn postingCount(tuple: []const u8) usize {
    const offset = std.mem.readInt(u16, tuple[4..6], .little);
    return offset & BT_OFFSET_MASK;
}

pub fn postingTidAt(tuple: []const u8, i: usize) ItemPointer {
    return readTid(postingTids(tuple)[i * 6 ..][0..6]);
}

/// Number of key columns stored in a tuple (pivot truncation aware).
pub fn tupleNAtts(desc: IndexDesc, tuple: []const u8) usize {
    if (tupleKind(tuple) == .pivot) {
        const offset = std.mem.readInt(u16, tuple[4..6], .little);
        return offset & BT_OFFSET_MASK;
    }
    return desc.keys.len;
}

fn pivotHeapTid(tuple: []const u8) ?ItemPointer {
    const offset = std.mem.readInt(u16, tuple[4..6], .little);
    if (offset & BT_PIVOT_HEAP_TID_ATTR == 0) return null;
    const size = tupleSize(tuple);
    return readTid(tuple[size - 6 .. size]);
}

/// Deform the stored key columns of a tuple into `values` (length =
/// desc.keys.len); columns beyond the stored count (truncated pivot)
/// are set to null and reported via the returned stored count — callers
/// comparing pivots must treat them as minus infinity, not NULL.
pub fn deformTuple(desc: IndexDesc, tuple: []const u8, values: []Datum) Error!usize {
    const nstored = tupleNAtts(desc, tuple);
    const t_info = std.mem.readInt(u16, tuple[6..8], .little);
    const has_nulls = t_info & INDEX_NULL_MASK != 0;
    var off: usize = if (has_nulls) maxAlign(8 + INDEX_MAX_KEYS / 8) else maxAlign(8);
    for (0..desc.keys.len) |i| {
        if (i >= nstored) {
            values[i] = Datum.null_datum;
            continue;
        }
        if (has_nulls) {
            const bitmap = tuple[8..12];
            const is_not_null = bitmap[i / 8] & (@as(u8, 1) << @intCast(i % 8)) != 0;
            if (!is_not_null) {
                values[i] = Datum.null_datum;
                continue;
            }
        }
        const ti = types.lookup(desc.keys[i].type_oid) orelse return error.UnsupportedType;
        off = alignUp(off, alignFor(ti.typalign));
        if (off > tuple.len) return error.CorruptIndex;
        const r = try readAttr(tuple[off..], ti);
        values[i] = r.value;
        off += r.len;
    }
    return nstored;
}

/// Form an index tuple. `nstored` <= desc.keys.len for pivots
/// (suffix truncation); data tuples store all columns. For pivots,
/// `tid.block` is the downlink/top-parent and `heap_tid` optionally
/// appends the tiebreaker TID. Result is allocated from `alloc`.
pub fn formTuple(
    alloc: std.mem.Allocator,
    desc: IndexDesc,
    values: []const Datum,
    nstored: usize,
    tid: ItemPointer,
    kind: enum { data, pivot },
    heap_tid: ?ItemPointer,
) Error![]u8 {
    std.debug.assert(nstored <= desc.keys.len);
    var has_nulls = false;
    var has_varwidth = false;
    for (0..nstored) |i| {
        if (values[i].isNull()) has_nulls = true;
        const ti = types.lookup(desc.keys[i].type_oid) orelse return error.UnsupportedType;
        if (ti.typlen == -1) has_varwidth = true;
    }
    var off: usize = if (has_nulls) maxAlign(8 + INDEX_MAX_KEYS / 8) else maxAlign(8);
    for (0..nstored) |i| {
        if (values[i].isNull()) continue;
        const ti = types.lookup(desc.keys[i].type_oid).?;
        off = alignUp(off, alignFor(ti.typalign));
        off += attrStoredLen(ti, values[i]);
    }
    var size = off;
    if (heap_tid != null) size = maxAlign(size) + 6;
    if (size > INDEX_SIZE_MASK) return error.IndexRowTooBig;

    const buf = alloc.alloc(u8, size) catch return error.OutOfMemory;
    @memset(buf, 0);
    // t_tid
    switch (kind) {
        .data => writeTid(buf[0..6], tid),
        .pivot => {
            var offset_field: u16 = @intCast(nstored);
            if (heap_tid != null) offset_field |= BT_PIVOT_HEAP_TID_ATTR;
            writeTid(buf[0..6], .{ .block = tid.block, .offset = offset_field });
        },
    }
    var t_info: u16 = @intCast(size);
    if (has_nulls) t_info |= INDEX_NULL_MASK;
    if (has_varwidth) t_info |= INDEX_VAR_MASK;
    if (kind == .pivot) t_info |= INDEX_ALT_TID_MASK;
    std.mem.writeInt(u16, buf[6..8], t_info, .little);
    if (has_nulls) {
        for (0..nstored) |i| {
            if (!values[i].isNull())
                buf[8 + i / 8] |= @as(u8, 1) << @intCast(i % 8);
        }
    }
    off = if (has_nulls) maxAlign(8 + INDEX_MAX_KEYS / 8) else maxAlign(8);
    for (0..nstored) |i| {
        if (values[i].isNull()) continue;
        const ti = types.lookup(desc.keys[i].type_oid).?;
        off = alignUp(off, alignFor(ti.typalign));
        off += writeAttr(buf[off..], ti, values[i]);
    }
    if (heap_tid) |ht| writeTid(buf[size - 6 .. size], ht);
    return buf;
}

// ---------------------------------------------------------------- page helpers

fn pageOpaque(page: []u8) *BTPageOpaqueData {
    return @ptrCast(@alignCast(page.ptr + BLCKSZ - @sizeOf(BTPageOpaqueData)));
}

fn initBtreePage(page: []u8, level: u32, flags: u16) void {
    bufpage.pageInit(page, @sizeOf(BTPageOpaqueData));
    const op = pageOpaque(page);
    op.* = .{ .btpo_prev = P_NONE, .btpo_next = P_NONE, .btpo_level = level, .btpo_flags = flags, .btpo_cycleid = 0 };
}

fn isRightmost(page: []u8) bool {
    return pageOpaque(page).btpo_next == P_NONE;
}
fn isLeaf(page: []u8) bool {
    return pageOpaque(page).btpo_flags & BTP_LEAF != 0;
}

/// First data item offset: item 1 is the high key on non-rightmost
/// pages, data starts at item 2 (P_FIRSTDATAKEY).
fn firstDataOffset(page: []u8) u16 {
    return if (isRightmost(page)) 1 else 2;
}

fn maxOffset(page: []u8) u16 {
    return bufpage.pageGetMaxOffsetNumber(page);
}

fn itemBytes(page: []u8, off: u16) []u8 {
    return bufpage.pageGetItem(page, bufpage.pageGetItemId(page, off));
}

/// Insert an item at line-pointer position `off`, shifting later line
/// pointers right. Caller checked space (item + one line pointer).
fn insertItemAt(page: []u8, item: []const u8, off: u16) Error!void {
    const hdr = bufpage.header(page);
    const aligned = maxAlign(item.len);
    if (aligned + @sizeOf(bufpage.ItemIdData) > bufpage.pageGetFreeSpace(page))
        return error.IndexRowTooBig; // caller treats as page-full signal path
    const new_upper = hdr.pd_upper - @as(u16, @intCast(aligned));
    @memcpy(page[new_upper..][0..item.len], item);
    hdr.pd_upper = new_upper;
    // Shift line pointers [off..max] one slot right.
    const max = maxOffset(page);
    const linp: [*]bufpage.ItemIdData = @ptrCast(@alignCast(page.ptr + @sizeOf(bufpage.PageHeaderData)));
    var i = max;
    while (i >= off) : (i -= 1) {
        linp[i] = linp[i - 1]; // slot i+1 (1-based) = index i
        if (i == 0) break;
    }
    hdr.pd_lower += @sizeOf(bufpage.ItemIdData);
    linp[off - 1] = .{
        .lp_off = @intCast(new_upper),
        .lp_flags = bufpage.LP_NORMAL,
        .lp_len = @intCast(item.len),
    };
}

fn itemFits(page: []u8, item_len: usize) bool {
    return maxAlign(item_len) + @sizeOf(bufpage.ItemIdData) <= bufpage.pageGetFreeSpace(page);
}

/// Rebuild a page from a list of items (split/build path), preserving
/// the opaque fields the caller sets afterwards.
fn rebuildPage(page: []u8, items: []const []const u8, level: u32, flags: u16, prev: BlockNumber, next: BlockNumber) void {
    initBtreePage(page, level, flags);
    const op = pageOpaque(page);
    op.btpo_prev = prev;
    op.btpo_next = next;
    for (items) |item| {
        _ = bufpage.pageAddItem(page, item, bufpage.InvalidOffsetNumber, false) catch unreachable;
    }
}

/// Collect copies of all items on a page into `alloc`.
fn collectItems(alloc: std.mem.Allocator, page: []u8) Error![][]u8 {
    const max = maxOffset(page);
    const items = alloc.alloc([]u8, max) catch return error.OutOfMemory;
    for (0..max) |i| {
        items[i] = alloc.dupe(u8, itemBytes(page, @intCast(i + 1))) catch return error.OutOfMemory;
    }
    return items;
}

// ---------------------------------------------------------------- WAL helpers

fn xlogLocator(desc: IndexDesc) xlog.RelFileLocator {
    return .{ .spc_oid = desc.loc.spc_oid, .db_oid = desc.loc.db_oid, .rel_number = desc.loc.rel_oid };
}

fn needsBackup(env: Env, page: []u8) bool {
    return env.redo_lsn != 0 and bufpage.header(page).pd_lsn < env.redo_lsn;
}

fn blockRef(env: Env, desc: IndexDesc, id: u8, block: BlockNumber, page: ?[]u8, data: []const u8, flags: xlog.RegisterBufferFlags) xlog.BlockRef {
    return .{
        .id = id,
        .locator = xlogLocator(desc),
        .fork = .main,
        .block = block,
        .flags = flags,
        .page = page,
        .needs_backup = if (page) |p| needsBackup(env, p) else false,
        .data = data,
    };
}

/// Insert a WAL record; returns end LSN (0 when WAL is disabled).
fn walInsert(env: Env, builder: *xlog.RecordBuilder) Error!u64 {
    const wal = env.wal orelse return 0;
    builder.xid = env.xid;
    return wal.insert(builder) catch return error.IoError;
}

/// Append an index tuple to a WAL block-data payload in restore
/// format: tuples are MAXALIGN-padded (nbtxlog.c logs
/// MAXALIGN(IndexTupleSize) bytes; _bt_restore_page and the split
/// redo walk the payload by aligned sizes). Unpadded concatenation
/// corrupts replay for any tuple whose size is not already aligned
/// (e.g. text keys).
fn appendPaddedTuple(alloc: std.mem.Allocator, list: *std.ArrayList(u8), tuple: []const u8) Error!void {
    try list.appendSlice(alloc, tuple);
    const pad = maxAlign(tuple.len) - tuple.len;
    if (pad > 0) try list.appendNTimes(alloc, 0, pad);
}

fn setPageLsn(page: []u8, lsn: u64) void {
    if (lsn != 0) bufpage.header(page).pd_lsn = lsn;
}

// ---------------------------------------------------------------- metapage

pub const MetaInfo = struct {
    root: BlockNumber,
    level: u32,
    fastroot: BlockNumber,
    fastlevel: u32,
};

fn metaPtr(page: []u8) *BTMetaPageData {
    return @ptrCast(@alignCast(page.ptr + bufpage.SizeOfPageHeaderData));
}

fn allequalImage(desc: IndexDesc) bool {
    for (desc.keys) |col| {
        // float -0.0/+0.0 and NaN payloads: equal keys, unequal images.
        if (col.type_oid == types.FLOAT4OID or col.type_oid == types.FLOAT8OID) return false;
    }
    return true;
}

fn writeMetaPage(page: []u8, desc: IndexDesc, root: BlockNumber, level: u32) void {
    initBtreePage(page, 0, BTP_META);
    metaPtr(page).* = .{
        .btm_magic = BTREE_MAGIC,
        .btm_version = BTREE_VERSION,
        .btm_root = root,
        .btm_level = level,
        .btm_fastroot = root,
        .btm_fastlevel = level,
        .btm_last_cleanup_num_delpages = 0,
        .btm_last_cleanup_num_heap_tuples = 0,
        .btm_allequalimage = allequalImage(desc),
    };
    // pd_lower must cover the metadata struct (_bt_metapinit sets
    // pd_lower = SizeOfPageHeaderData + sizeof(BTMetaPageData)).
    // Otherwise the struct lies in the page hole (pd_lower..pd_upper)
    // and a full-page WAL image restores it as zeros: after recovery
    // the metapage magic is 0 and every index access fails with
    // CorruptIndex.
    bufpage.header(page).pd_lower =
        @intCast(bufpage.SizeOfPageHeaderData + @sizeOf(BTMetaPageData));
}

/// Read and validate the metapage. Caller does not hold locks.
pub fn readMeta(env: Env, desc: IndexDesc) Error!MetaInfo {
    const buf = try env.pool.readBuffer(desc.loc, .main, BTREE_METAPAGE);
    defer env.pool.unpinBuffer(buf);
    env.pool.lockBuffer(buf, .share);
    defer env.pool.unlockBuffer(buf, .share);
    const page = env.pool.page(buf);
    if (bufpage.pageIsNew(page)) return error.CorruptIndex;
    const meta = metaPtr(page);
    if (meta.btm_magic != BTREE_MAGIC) return error.CorruptIndex;
    if (meta.btm_version < BTREE_MIN_VERSION or meta.btm_version > BTREE_VERSION)
        return error.CorruptIndex;
    return .{
        .root = meta.btm_root,
        .level = meta.btm_level,
        .fastroot = meta.btm_fastroot,
        .fastlevel = meta.btm_fastlevel,
    };
}

/// Create an empty index: metapage + empty leaf root (block 1).
/// The relation file must already exist and be empty.
pub fn createEmptyIndex(env: Env, desc: IndexDesc) Error!void {
    // Block 0: metapage. Block 1: root leaf.
    const meta_buf = try env.pool.extendBuffer(desc.loc, .main);
    std.debug.assert(env.pool.bufferDesc(meta_buf).tag.block == 0);
    const root_buf = try env.pool.extendBuffer(desc.loc, .main);
    std.debug.assert(env.pool.bufferDesc(root_buf).tag.block == 1);

    const root_page = env.pool.page(root_buf);
    initBtreePage(root_page, 0, BTP_LEAF | BTP_ROOT | BTP_SPLIT_END);
    const meta_page = env.pool.page(meta_buf);
    writeMetaPage(meta_page, desc, 1, 0);

    // log_newpage FPI for both pages.
    for ([_]struct { buf: Buffer, block: BlockNumber }{ .{ .buf = root_buf, .block = 1 }, .{ .buf = meta_buf, .block = 0 } }) |e| {
        var builder = xlog.RecordBuilder.init(env.alloc, .xlog, XLOG_FPI);
        defer builder.deinit();
        try builder.registerBuffer(blockRef(env, desc, 0, e.block, env.pool.page(e.buf), &.{}, .{ .force_image = true, .will_init = true }));
        const lsn = try walInsert(env, &builder);
        setPageLsn(env.pool.page(e.buf), lsn);
        env.pool.markBufferDirty(e.buf);
    }
    env.pool.unlockBuffer(root_buf, .exclusive);
    env.pool.unpinBuffer(root_buf);
    env.pool.unlockBuffer(meta_buf, .exclusive);
    env.pool.unpinBuffer(meta_buf);
}

// ---------------------------------------------------------------- search keys

/// A search key for descent/insert positioning: `npresent` leading
/// columns have values; the rest are minus infinity. `tid` is the
/// heap-TID tiebreaker bound (min for lower-bound searches, max for
/// upper-bound, the new TID for inserts).
const SearchKey = struct {
    values: []const Datum,
    npresent: usize,
    tid: ItemPointer,
    /// Descend to the rightmost leaf regardless of values.
    plus_inf: bool = false,
};

/// Compare a stored tuple (data, pivot, or posting) against a search
/// key, in index order. Truncated pivot columns are minus infinity.
fn compareTupleToSearch(
    desc: IndexDesc,
    tuple: []const u8,
    search: SearchKey,
    scratch: []Datum,
) Error!std.math.Order {
    const kind = tupleKind(tuple);
    const nstored = try deformTuple(desc, tuple, scratch);
    const ncompare = @min(nstored, search.npresent);
    for (0..ncompare) |i| {
        const ord = compareColumn(desc.keys[i], scratch[i], search.values[i]);
        if (ord != .eq) return ord;
    }
    if (nstored < search.npresent) {
        // Pivot truncated before a column the search specifies:
        // omitted columns are minus infinity, so pivot < search.
        // (A pivot with a heap-TID tiebreaker stores all key columns,
        // so this case never has one.)
        return .lt;
    }
    if (search.npresent < desc.keys.len) {
        // Search key is minus infinity in the remaining columns;
        // any stored value (including NULL) is greater... except a
        // truncated pivot that also ends here, handled below.
        if (nstored > search.npresent) return .gt;
        // Both truncated at the same point: fall through to TID.
    }
    // All compared columns equal: heap-TID tiebreaker.
    const tuple_tid: ?ItemPointer = switch (kind) {
        .data, .posting => tupleHeapTid(tuple),
        .pivot => pivotHeapTid(tuple),
    };
    if (tuple_tid) |tt| return tt.order(search.tid);
    // Pivot without tiebreaker: minus-infinity TID.
    return if (search.tid.eql(ItemPointer.min)) .eq else .lt;
}

/// Binary search on a page's data items: first offset whose tuple is
/// > search (insertion point), in [first_data, max+1].
fn pageSearchInsertOffset(
    desc: IndexDesc,
    page: []u8,
    search: SearchKey,
    scratch: []Datum,
) Error!u16 {
    var lo: u16 = firstDataOffset(page);
    var hi: u16 = maxOffset(page) + 1; // exclusive
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const ord = try compareTupleToSearch(desc, itemBytes(page, mid), search, scratch);
        if (ord == .gt) {
            hi = mid;
        } else {
            lo = mid + 1;
        }
    }
    return lo;
}

/// On an internal page, choose the child to descend into: the last
/// pivot <= search (first pivot is minus infinity, so one always
/// exists). Returns the downlink block.
fn internalChooseChild(
    desc: IndexDesc,
    page: []u8,
    search: SearchKey,
    scratch: []Datum,
) Error!BlockNumber {
    if (search.plus_inf) {
        const last = itemBytes(page, maxOffset(page));
        return readTid(last[0..6]).block;
    }
    const insert_off = try pageSearchInsertOffset(desc, page, search, scratch);
    // insert_off is first pivot > search; child is the pivot before it.
    const child_off = if (insert_off > firstDataOffset(page)) insert_off - 1 else firstDataOffset(page);
    return readTid(itemBytes(page, child_off)[0..6]).block;
}

/// If `search` is greater than this page's high key, the caller must
/// move right (Lehman-Yao). Returns true when move-right is needed.
fn needsMoveRight(
    desc: IndexDesc,
    page: []u8,
    search: SearchKey,
    scratch: []Datum,
) Error!bool {
    if (isRightmost(page) or search.plus_inf) return false;
    const hikey = itemBytes(page, 1);
    const ord = try compareTupleToSearch(desc, hikey, search, scratch);
    return ord == .lt; // search > high key
}

// ---------------------------------------------------------------- separators

/// Form a separator pivot by suffix truncation (_bt_truncate): keep
/// columns up to the first one where lastleft and firstright differ;
/// if all key columns are equal, keep all and append firstright's
/// heap TID as tiebreaker. `downlink` is stored in t_tid block
/// (right child for a parent pivot, P_NONE for a leaf high key).
fn formSeparator(
    alloc: std.mem.Allocator,
    desc: IndexDesc,
    lastleft_values: []const Datum,
    firstright_values: []const Datum,
    firstright_tid: ItemPointer,
    downlink: BlockNumber,
) Error![]u8 {
    var nstored: usize = desc.keys.len;
    var heap_tid: ?ItemPointer = firstright_tid;
    for (0..desc.keys.len) |i| {
        if (compareColumn(desc.keys[i], lastleft_values[i], firstright_values[i]) != .eq) {
            nstored = i + 1;
            heap_tid = null;
            break;
        }
    }
    return formTuple(alloc, desc, firstright_values, nstored, .{ .block = downlink }, .pivot, heap_tid);
}

fn withDownlink(alloc: std.mem.Allocator, pivot: []const u8, downlink: BlockNumber) Error![]u8 {
    const copy = alloc.dupe(u8, pivot) catch return error.OutOfMemory;
    const tid = readTid(copy[0..6]);
    writeTid(copy[0..6], .{ .block = downlink, .offset = tid.offset });
    return copy;
}

// ---------------------------------------------------------------- split

const SplitResult = struct {
    /// Separator pivot with downlink = right page; insert into parent.
    separator: []u8,
    left_block: BlockNumber,
    right_block: BlockNumber,
    level: u32,
};

/// Split a locked page. `data_items` are the page's data items
/// (excluding high key) with the new item already inserted at
/// `new_item_index`; `old_hikey` is the page's current high key if
/// non-rightmost. On return the page and its new right sibling are
/// unlocked/unpinned and BTP_INCOMPLETE_SPLIT is set on the left page
/// until the downlink lands in the parent.
fn splitPage(
    env: Env,
    desc: IndexDesc,
    buf: Buffer,
    block: BlockNumber,
    data_items: []const []const u8,
    new_item_index: usize,
    old_hikey: ?[]const u8,
    child_left_sibling: ?BlockNumber,
    scratch: []Datum,
) Error!SplitResult {
    const page = env.pool.page(buf);
    const op = pageOpaque(page);
    const level = op.btpo_level;
    const leaf = isLeaf(page);
    const old_next = op.btpo_next;
    const old_prev = op.btpo_prev;
    const was_root = op.btpo_flags & BTP_ROOT != 0;
    const first_data_orig = firstDataOffset(page);

    // Choose split point: half the bytes on each side (at least one
    // data item per side; internal right side also gets a minus-inf
    // pivot synthesized from firstright).
    std.debug.assert(data_items.len >= 2);
    var total: usize = 0;
    for (data_items) |item| total += maxAlign(item.len) + 4;
    var acc: usize = 0;
    var split_idx: usize = data_items.len / 2;
    for (data_items, 0..) |item, i| {
        acc += maxAlign(item.len) + 4;
        if (acc >= total / 2) {
            split_idx = i + 1;
            break;
        }
    }
    split_idx = std.math.clamp(split_idx, 1, data_items.len - 1);
    const left_items = data_items[0..split_idx];
    const right_items = data_items[split_idx..];
    const new_on_left = new_item_index < split_idx;

    // Separator / left high key.
    var lastleft_values: [INDEX_MAX_KEYS]Datum = undefined;
    var firstright_values: [INDEX_MAX_KEYS]Datum = undefined;
    _ = scratch;
    const separator: []u8 = if (leaf) blk: {
        _ = try deformTuple(desc, left_items[left_items.len - 1], &lastleft_values);
        _ = try deformTuple(desc, right_items[0], &firstright_values);
        break :blk try formSeparator(env.alloc, desc, &lastleft_values, &firstright_values, tupleHeapTid(right_items[0]), P_NONE);
    } else blk: {
        // Internal: firstright pivot itself is the separator.
        break :blk try withDownlink(env.alloc, right_items[0], P_NONE);
    };

    // Allocate right page (extend returns it pinned + exclusive).
    const right_buf = try env.pool.extendBuffer(desc.loc, .main);
    const right_block = env.pool.bufferDesc(right_buf).tag.block;
    const right_page = env.pool.page(right_buf);

    // Right page data items.
    var right_disk_items: std.ArrayList([]const u8) = .empty;
    defer right_disk_items.deinit(env.alloc);
    if (old_hikey) |hk| try right_disk_items.append(env.alloc, hk);
    if (leaf) {
        for (right_items) |item| try right_disk_items.append(env.alloc, item);
    } else {
        // Minus-infinity pivot pointing at firstright's child.
        const minus_inf = try formTuple(env.alloc, desc, &firstright_values, 0, .{ .block = readTid(right_items[0][0..6]).block }, .pivot, null);
        try right_disk_items.append(env.alloc, minus_inf);
        for (right_items[1..]) |item| try right_disk_items.append(env.alloc, item);
    }
    const right_flags: u16 = (if (leaf) BTP_LEAF else 0) | (if (old_next == P_NONE) BTP_SPLIT_END else 0);
    rebuildPage(right_page, right_disk_items.items, level, right_flags, block, old_next);

    // Left page: high key + left items.
    var left_disk_items: std.ArrayList([]const u8) = .empty;
    defer left_disk_items.deinit(env.alloc);
    try left_disk_items.append(env.alloc, separator); // high key, downlink P_NONE
    for (left_items) |item| try left_disk_items.append(env.alloc, item);
    const left_flags: u16 = (if (leaf) BTP_LEAF else 0) | BTP_INCOMPLETE_SPLIT |
        (if (was_root) BTP_ROOT else 0);
    rebuildPage(page, left_disk_items.items, level, left_flags, old_prev, right_block);

    // Fix right sibling's prev link.
    var next_buf: ?Buffer = null;
    if (old_next != P_NONE) {
        const nb = try env.pool.readBuffer(desc.loc, .main, old_next);
        env.pool.lockBuffer(nb, .exclusive);
        pageOpaque(env.pool.page(nb)).btpo_prev = right_block;
        env.pool.markBufferDirty(nb);
        next_buf = nb;
    }

    // WAL: XLOG_BTREE_SPLIT_L/R.
    {
        var builder = xlog.RecordBuilder.init(env.alloc, .btree, if (new_on_left) XLOG_BTREE_SPLIT_L else XLOG_BTREE_SPLIT_R);
        defer builder.deinit();
        var main_data: [10]u8 = undefined;
        std.mem.writeInt(u32, main_data[0..4], level, .little);
        const orig_first_right = split_idx - @intFromBool(new_item_index < split_idx);
        const firstrightoff: u16 = first_data_orig + @as(u16, @intCast(orig_first_right));
        const newitemoff: u16 = 2 + @as(u16, @intCast(if (new_on_left) new_item_index else new_item_index - split_idx));
        std.mem.writeInt(u16, main_data[4..6], firstrightoff, .little);
        std.mem.writeInt(u16, main_data[6..8], newitemoff, .little);
        std.mem.writeInt(u16, main_data[8..10], 0, .little); // postingoff
        try builder.registerData(&main_data);

        // Blk 0: left page; data = [new item if L] + left high key.
        var left_data: std.ArrayList(u8) = .empty;
        defer left_data.deinit(env.alloc);
        if (new_on_left) try appendPaddedTuple(env.alloc, &left_data, data_items[new_item_index]);
        try appendPaddedTuple(env.alloc, &left_data, separator);
        try builder.registerBuffer(blockRef(env, desc, 0, block, page, left_data.items, .{}));

        // Blk 1: right page; data = all right tuples (restore format).
        var right_data: std.ArrayList(u8) = .empty;
        defer right_data.deinit(env.alloc);
        for (right_disk_items.items) |item| try appendPaddedTuple(env.alloc, &right_data, item);
        try builder.registerBuffer(blockRef(env, desc, 1, right_block, right_page, right_data.items, .{ .will_init = true }));

        // Blk 2: next block, if any. Blk 3: child's left sibling.
        if (next_buf) |nb| {
            try builder.registerBuffer(blockRef(env, desc, 2, old_next, env.pool.page(nb), &.{}, .{}));
        }
        if (child_left_sibling) |cls| {
            try builder.registerBuffer(blockRef(env, desc, 3, cls, null, &.{}, .{}));
        }
        const lsn = try walInsert(env, &builder);
        setPageLsn(page, lsn);
        setPageLsn(right_page, lsn);
        if (next_buf) |nb| setPageLsn(env.pool.page(nb), lsn);
    }
    env.pool.markBufferDirty(buf);
    env.pool.markBufferDirty(right_buf);

    if (next_buf) |nb| {
        env.pool.unlockBuffer(nb, .exclusive);
        env.pool.unpinBuffer(nb);
    }
    env.pool.unlockBuffer(right_buf, .exclusive);
    env.pool.unpinBuffer(right_buf);
    env.pool.unlockBuffer(buf, .exclusive);
    env.pool.unpinBuffer(buf);

    return .{
        .separator = try withDownlink(env.alloc, separator, right_block),
        .left_block = block,
        .right_block = right_block,
        .level = level,
    };
}

/// Clear BTP_INCOMPLETE_SPLIT on a page after its downlink is in place.
fn clearIncompleteSplit(env: Env, desc: IndexDesc, block: BlockNumber) Error!void {
    const buf = try env.pool.readBuffer(desc.loc, .main, block);
    defer env.pool.unpinBuffer(buf);
    env.pool.lockBuffer(buf, .exclusive);
    defer env.pool.unlockBuffer(buf, .exclusive);
    const op = pageOpaque(env.pool.page(buf));
    if (op.btpo_flags & BTP_INCOMPLETE_SPLIT != 0) {
        op.btpo_flags &= ~BTP_INCOMPLETE_SPLIT;
        env.pool.markBufferDirty(buf);
    }
}

/// Create a new root above a split root; update metapage.
fn newRoot(env: Env, desc: IndexDesc, split: SplitResult) Error!void {
    const root_buf = try env.pool.extendBuffer(desc.loc, .main);
    const root_block = env.pool.bufferDesc(root_buf).tag.block;
    const root_page = env.pool.page(root_buf);
    const level = split.level + 1;

    var values: [INDEX_MAX_KEYS]Datum = undefined;
    const minus_inf = try formTuple(env.alloc, desc, &values, 0, .{ .block = split.left_block }, .pivot, null);
    const items = [_][]const u8{ minus_inf, split.separator };
    rebuildPage(root_page, &items, level, BTP_ROOT | BTP_SPLIT_END, P_NONE, P_NONE);

    // Left child loses BTP_ROOT / incomplete-split; metapage updated.
    const left_buf = try env.pool.readBuffer(desc.loc, .main, split.left_block);
    env.pool.lockBuffer(left_buf, .exclusive);
    {
        const op = pageOpaque(env.pool.page(left_buf));
        op.btpo_flags &= ~(BTP_ROOT | BTP_INCOMPLETE_SPLIT);
        env.pool.markBufferDirty(left_buf);
    }
    const meta_buf = try env.pool.readBuffer(desc.loc, .main, BTREE_METAPAGE);
    env.pool.lockBuffer(meta_buf, .exclusive);
    const meta_page = env.pool.page(meta_buf);
    {
        const meta = metaPtr(meta_page);
        meta.btm_root = root_block;
        meta.btm_level = level;
        meta.btm_fastroot = root_block;
        meta.btm_fastlevel = level;
        env.pool.markBufferDirty(meta_buf);
    }

    // WAL: XLOG_BTREE_NEWROOT. Blk0 new root (tuples as data),
    // blk1 left child, blk2 metapage.
    {
        var builder = xlog.RecordBuilder.init(env.alloc, .btree, XLOG_BTREE_NEWROOT);
        defer builder.deinit();
        var main_data: [8]u8 = undefined;
        std.mem.writeInt(u32, main_data[0..4], root_block, .little);
        std.mem.writeInt(u32, main_data[4..8], level, .little);
        try builder.registerData(&main_data);
        var root_data: std.ArrayList(u8) = .empty;
        defer root_data.deinit(env.alloc);
        for (items) |item| try appendPaddedTuple(env.alloc, &root_data, item);
        try builder.registerBuffer(blockRef(env, desc, 0, root_block, root_page, root_data.items, .{ .will_init = true }));
        try builder.registerBuffer(blockRef(env, desc, 1, split.left_block, env.pool.page(left_buf), &.{}, .{}));
        try builder.registerBuffer(blockRef(env, desc, 2, BTREE_METAPAGE, meta_page, &.{}, .{}));
        const lsn = try walInsert(env, &builder);
        setPageLsn(root_page, lsn);
        setPageLsn(env.pool.page(left_buf), lsn);
        setPageLsn(meta_page, lsn);
    }
    env.pool.markBufferDirty(root_buf);
    env.pool.unlockBuffer(meta_buf, .exclusive);
    env.pool.unpinBuffer(meta_buf);
    env.pool.unlockBuffer(left_buf, .exclusive);
    env.pool.unpinBuffer(left_buf);
    env.pool.unlockBuffer(root_buf, .exclusive);
    env.pool.unpinBuffer(root_buf);
}

// ---------------------------------------------------------------- insert

/// Insert a downlink pivot into the parent stack, splitting upward as
/// needed. `stack` holds ancestor blocks root-first (leaf's parent
/// last); consumed from the end.
fn insertDownlink(
    env: Env,
    desc: IndexDesc,
    stack: *std.ArrayList(BlockNumber),
    initial: SplitResult,
    scratch: []Datum,
) Error!void {
    var split = initial;
    while (true) {
        if (stack.items.len == 0) {
            try newRoot(env, desc, split);
            return;
        }
        const parent_block = stack.pop().?;
        // Search key from the separator, for positioning/move-right.
        var sep_values: [INDEX_MAX_KEYS]Datum = undefined;
        const nstored = try deformTuple(desc, split.separator, &sep_values);
        const search = SearchKey{
            .values = &sep_values,
            .npresent = nstored,
            .tid = pivotHeapTid(split.separator) orelse ItemPointer.min,
        };

        var buf = try env.pool.readBuffer(desc.loc, .main, parent_block);
        env.pool.lockBuffer(buf, .exclusive);
        var block = parent_block;
        // Move right if the parent split meanwhile.
        while (try needsMoveRight(desc, env.pool.page(buf), search, scratch)) {
            const next = pageOpaque(env.pool.page(buf)).btpo_next;
            env.pool.unlockBuffer(buf, .exclusive);
            env.pool.unpinBuffer(buf);
            block = next;
            buf = try env.pool.readBuffer(desc.loc, .main, block);
            env.pool.lockBuffer(buf, .exclusive);
        }
        const page = env.pool.page(buf);
        const off = try pageSearchInsertOffset(desc, page, search, scratch);
        if (itemFits(page, split.separator.len)) {
            try insertItemAt(page, split.separator, off);
            // WAL INSERT_UPPER: blk0 parent + xl_btree_insert + tuple,
            // blk1 child's left sibling.
            var builder = xlog.RecordBuilder.init(env.alloc, .btree, XLOG_BTREE_INSERT_UPPER);
            defer builder.deinit();
            // xl_btree_insert: offnum in main data, tuple as block data.
            var off_bytes: [2]u8 = undefined;
            std.mem.writeInt(u16, &off_bytes, off, .little);
            try builder.registerData(&off_bytes);
            try builder.registerBuffer(blockRef(env, desc, 0, block, page, split.separator, .{}));
            try builder.registerBuffer(blockRef(env, desc, 1, split.left_block, null, &.{}, .{}));
            const lsn = try walInsert(env, &builder);
            setPageLsn(page, lsn);
            env.pool.markBufferDirty(buf);
            env.pool.unlockBuffer(buf, .exclusive);
            env.pool.unpinBuffer(buf);
            try clearIncompleteSplit(env, desc, split.left_block);
            return;
        }
        // Parent full: split it with the new pivot included.
        const old_hikey: ?[]u8 = if (isRightmost(page)) null else try env.alloc.dupe(u8, itemBytes(page, 1));
        const first_data = firstDataOffset(page);
        var items: std.ArrayList([]const u8) = .empty;
        defer items.deinit(env.alloc);
        var i: u16 = first_data;
        while (i <= maxOffset(page)) : (i += 1) {
            try items.append(env.alloc, try env.alloc.dupe(u8, itemBytes(page, i)));
        }
        const new_index: usize = off - first_data;
        try items.insert(env.alloc, new_index, split.separator);
        split = try splitPage(env, desc, buf, block, items.items, new_index, old_hikey, split.left_block, scratch);
        // Continue ascending with the new separator.
    }
}

/// btinsert: insert one index tuple. Unique indexes check existing
/// equal keys through `visibility` (null = assume all live).
pub fn btinsert(
    env: Env,
    desc: IndexDesc,
    values: []const Datum,
    tid: ItemPointer,
    visibility: ?HeapVisibility,
) Error!void {
    std.debug.assert(values.len == desc.keys.len);
    const tuple = try formTuple(env.alloc, desc, values, desc.keys.len, tid, .data, null);
    if (tuple.len > BTMaxItemSize) return error.IndexRowTooBig;

    if (desc.unique) try checkUnique(env, desc, values, tid, visibility);

    var scratch: [INDEX_MAX_KEYS]Datum = undefined;
    const search = SearchKey{ .values = values, .npresent = desc.keys.len, .tid = tid };

    // Descend from the fast root with exclusive lock coupling,
    // recording the ancestor stack for split propagation.
    const meta = try readMeta(env, desc);
    var stack: std.ArrayList(BlockNumber) = .empty;
    defer stack.deinit(env.alloc);

    var block = meta.fastroot;
    var buf = try env.pool.readBuffer(desc.loc, .main, block);
    env.pool.lockBuffer(buf, .exclusive);
    while (!isLeaf(env.pool.page(buf))) {
        // Move right across internal splits if needed.
        while (try needsMoveRight(desc, env.pool.page(buf), search, &scratch)) {
            const next = pageOpaque(env.pool.page(buf)).btpo_next;
            env.pool.unlockBuffer(buf, .exclusive);
            env.pool.unpinBuffer(buf);
            block = next;
            buf = try env.pool.readBuffer(desc.loc, .main, block);
            env.pool.lockBuffer(buf, .exclusive);
        }
        const child = try internalChooseChild(desc, env.pool.page(buf), search, &scratch);
        try stack.append(env.alloc, block);
        const child_buf = try env.pool.readBuffer(desc.loc, .main, child);
        env.pool.lockBuffer(child_buf, .exclusive);
        env.pool.unlockBuffer(buf, .exclusive);
        env.pool.unpinBuffer(buf);
        buf = child_buf;
        block = child;
    }
    // Leaf: move right if a concurrent split moved our key range.
    while (try needsMoveRight(desc, env.pool.page(buf), search, &scratch)) {
        const next = pageOpaque(env.pool.page(buf)).btpo_next;
        env.pool.unlockBuffer(buf, .exclusive);
        env.pool.unpinBuffer(buf);
        block = next;
        buf = try env.pool.readBuffer(desc.loc, .main, block);
        env.pool.lockBuffer(buf, .exclusive);
    }
    const page = env.pool.page(buf);
    const off = try pageSearchInsertOffset(desc, page, search, &scratch);
    if (itemFits(page, tuple.len)) {
        try insertItemAt(page, tuple, off);
        var builder = xlog.RecordBuilder.init(env.alloc, .btree, XLOG_BTREE_INSERT_LEAF);
        defer builder.deinit();
        // xl_btree_insert: offnum in main data, tuple as block data.
        var off_bytes: [2]u8 = undefined;
        std.mem.writeInt(u16, &off_bytes, off, .little);
        try builder.registerData(&off_bytes);
        try builder.registerBuffer(blockRef(env, desc, 0, block, page, tuple, .{}));
        const lsn = try walInsert(env, &builder);
        setPageLsn(page, lsn);
        env.pool.markBufferDirty(buf);
        env.pool.unlockBuffer(buf, .exclusive);
        env.pool.unpinBuffer(buf);
        return;
    }
    // Leaf full: split.
    const old_hikey: ?[]u8 = if (isRightmost(page)) null else try env.alloc.dupe(u8, itemBytes(page, 1));
    const first_data = firstDataOffset(page);
    var items: std.ArrayList([]const u8) = .empty;
    defer items.deinit(env.alloc);
    var i: u16 = first_data;
    while (i <= maxOffset(page)) : (i += 1) {
        try items.append(env.alloc, try env.alloc.dupe(u8, itemBytes(page, i)));
    }
    const new_index: usize = off - first_data;
    try items.insert(env.alloc, new_index, tuple);
    const split = try splitPage(env, desc, buf, block, items.items, new_index, old_hikey, null, &scratch);
    try insertDownlink(env, desc, &stack, split, &scratch);
}

/// Unique enforcement: scan equal keys; any live tuple with a
/// different TID is a violation. NULL keys are distinct unless
/// NULLS NOT DISTINCT.
fn checkUnique(
    env: Env,
    desc: IndexDesc,
    values: []const Datum,
    tid: ItemPointer,
    visibility: ?HeapVisibility,
) Error!void {
    var has_null = false;
    for (values) |v| {
        if (v.isNull()) has_null = true;
    }
    if (has_null and !desc.nulls_not_distinct) return;

    var keys_buf: [INDEX_MAX_KEYS]ScanKey = undefined;
    for (desc.keys, 0..) |_, i| {
        keys_buf[i] = .{
            .attno = @intCast(i + 1),
            .strategy = .equal,
            .arg = values[i],
            .search_null = values[i].isNull(),
        };
    }
    var scan = try btbeginscan(env, desc, keys_buf[0..desc.keys.len], .forward);
    defer scan.deinit();
    var out_values: [INDEX_MAX_KEYS]Datum = undefined;
    while (try scan.next(&out_values)) |existing_tid| {
        if (existing_tid.eql(tid)) continue;
        const live = if (visibility) |vis| vis.is_live_fn(vis.ctx, existing_tid) else true;
        if (live) return error.UniqueViolation;
    }
}

// ---------------------------------------------------------------- scan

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

pub const ScanDirection = enum { forward, backward };

fn keyForColumn(keys: []const ScanKey, col_index: usize) ?ScanKey {
    for (keys) |k| {
        if (k.attno == col_index + 1) return k;
    }
    return null;
}

fn tupleMatchesKeys(desc: IndexDesc, keys: []const ScanKey, values: []const Datum) bool {
    for (keys) |k| {
        const col = desc.keys[k.attno - 1];
        const v = values[k.attno - 1];
        if (k.search_null) {
            if (!v.isNull()) return false;
            continue;
        }
        if (k.search_not_null) {
            if (v.isNull()) return false;
            continue;
        }
        if (v.isNull() or k.arg.isNull()) return false; // strict operator
        const ord = compareColumn(col, v, k.arg);
        const ok = switch (k.strategy) {
            .less => ord == .lt,
            .less_equal => ord != .gt,
            .equal => ord == .eq,
            .greater_equal => ord != .lt,
            .greater => ord == .gt,
        };
        if (!ok) return false;
    }
    return true;
}

/// True when scanning in `dir` can stop: the tuple is past the bound
/// implied by the leading equality/range keys.
fn scanPastEnd(desc: IndexDesc, keys: []const ScanKey, values: []const Datum, dir: ScanDirection) bool {
    for (desc.keys, 0..) |col, i| {
        const k = keyForColumn(keys, i) orelse return false;
        if (k.search_null or k.search_not_null) {
            // IS NULL is an equality on the null position; IS NOT NULL
            // gives no bound. Treat search_null like equal below.
            if (k.search_not_null) return false;
            const ord = compareColumn(col, values[i], Datum.null_datum);
            if (ord == .eq) continue;
            return switch (dir) {
                .forward => ord == .gt,
                .backward => ord == .lt,
            };
        }
        if (k.arg.isNull()) return false;
        const ord = compareColumn(col, values[i], k.arg);
        switch (k.strategy) {
            .equal => {
                if (ord == .eq) continue;
                return switch (dir) {
                    .forward => ord == .gt,
                    .backward => ord == .lt,
                };
            },
            .less, .less_equal => {
                // Upper bound: forward scan stops past it.
                if (dir == .forward) return ord == .gt or (k.strategy == .less and ord == .eq);
                return false;
            },
            .greater, .greater_equal => {
                if (dir == .backward) return ord == .lt or (k.strategy == .greater and ord == .eq);
                return false;
            },
        }
    }
    return false;
}

/// Descend to a leaf for `search`, returning it pinned + share-locked.
fn descendToLeaf(
    env: Env,
    desc: IndexDesc,
    search: SearchKey,
    scratch: []Datum,
) Error!struct { buf: Buffer, block: BlockNumber } {
    const meta = try readMeta(env, desc);
    var block = meta.fastroot;
    var buf = try env.pool.readBuffer(desc.loc, .main, block);
    env.pool.lockBuffer(buf, .share);
    while (!isLeaf(env.pool.page(buf))) {
        while (try needsMoveRight(desc, env.pool.page(buf), search, scratch)) {
            const next = pageOpaque(env.pool.page(buf)).btpo_next;
            env.pool.unlockBuffer(buf, .share);
            env.pool.unpinBuffer(buf);
            block = next;
            buf = try env.pool.readBuffer(desc.loc, .main, block);
            env.pool.lockBuffer(buf, .share);
        }
        const child = try internalChooseChild(desc, env.pool.page(buf), search, scratch);
        const child_buf = try env.pool.readBuffer(desc.loc, .main, child);
        env.pool.lockBuffer(child_buf, .share);
        env.pool.unlockBuffer(buf, .share);
        env.pool.unpinBuffer(buf);
        buf = child_buf;
        block = child;
    }
    // Leaf move-right (concurrent split), or to rightmost for plus_inf.
    while (true) {
        const page = env.pool.page(buf);
        const move = if (search.plus_inf)
            pageOpaque(page).btpo_next != P_NONE
        else
            try needsMoveRight(desc, page, search, scratch);
        if (!move) break;
        const next = pageOpaque(page).btpo_next;
        env.pool.unlockBuffer(buf, .share);
        env.pool.unpinBuffer(buf);
        block = next;
        buf = try env.pool.readBuffer(desc.loc, .main, block);
        env.pool.lockBuffer(buf, .share);
    }
    return .{ .buf = buf, .block = block };
}

pub const Scan = struct {
    env: Env,
    desc: IndexDesc,
    keys: []const ScanKey,
    dir: ScanDirection,
    buf: ?Buffer = null,
    block: BlockNumber = P_NONE,
    offset: u16 = 0,
    posting_index: usize = 0,
    done: bool = false,
    scratch: [INDEX_MAX_KEYS]Datum = undefined,

    pub fn deinit(self: *Scan) void {
        if (self.buf) |buf| {
            self.env.pool.unlockBuffer(buf, .share);
            self.env.pool.unpinBuffer(buf);
            self.buf = null;
        }
    }

    fn releasePage(self: *Scan) void {
        if (self.buf) |buf| {
            self.env.pool.unlockBuffer(buf, .share);
            self.env.pool.unpinBuffer(buf);
            self.buf = null;
        }
    }

    /// Move to the adjacent leaf page; false when there is none.
    fn moveToAdjacentPage(self: *Scan) Error!bool {
        const page = self.env.pool.page(self.buf.?);
        const adjacent = switch (self.dir) {
            .forward => pageOpaque(page).btpo_next,
            .backward => pageOpaque(page).btpo_prev,
        };
        if (adjacent == P_NONE) {
            self.releasePage();
            self.done = true;
            return false;
        }
        const new_buf = try self.env.pool.readBuffer(self.desc.loc, .main, adjacent);
        self.env.pool.lockBuffer(new_buf, .share);
        self.releasePage();
        self.buf = new_buf;
        self.block = adjacent;
        self.posting_index = 0;
        const new_page = self.env.pool.page(new_buf);
        self.offset = switch (self.dir) {
            .forward => firstDataOffset(new_page),
            .backward => maxOffset(new_page),
        };
        return true;
    }

    /// Next matching tuple: returns its heap TID and deforms key
    /// values into `values_out` (slices valid until the next call).
    pub fn next(self: *Scan, values_out: []Datum) Error!?ItemPointer {
        if (self.done) return null;
        while (self.buf != null) {
            const page = self.env.pool.page(self.buf.?);
            const max = maxOffset(page);
            const first_data = firstDataOffset(page);
            if (self.offset < first_data or self.offset > max) {
                if (!try self.moveToAdjacentPage()) return null;
                continue;
            }
            if (bufpage.pageGetItemId(page, self.offset).lp_flags != bufpage.LP_NORMAL) {
                self.advanceOffset();
                continue;
            }
            const tuple = itemBytes(page, self.offset);
            _ = try deformTuple(self.desc, tuple, &self.scratch);
            if (scanPastEnd(self.desc, self.keys, &self.scratch, self.dir)) {
                self.done = true;
                self.releasePage();
                return null;
            }
            const matches = tupleMatchesKeys(self.desc, self.keys, &self.scratch);
            if (!matches) {
                self.advanceOffset();
                continue;
            }
            // Posting list expansion.
            if (tupleKind(tuple) == .posting) {
                const n = postingCount(tuple);
                const idx = switch (self.dir) {
                    .forward => self.posting_index,
                    .backward => n - 1 - self.posting_index,
                };
                const tid = postingTidAt(tuple, idx);
                @memcpy(values_out[0..self.desc.keys.len], self.scratch[0..self.desc.keys.len]);
                self.posting_index += 1;
                if (self.posting_index >= n) {
                    self.posting_index = 0;
                    self.advanceOffset();
                }
                return tid;
            }
            const tid = tupleHeapTid(tuple);
            @memcpy(values_out[0..self.desc.keys.len], self.scratch[0..self.desc.keys.len]);
            self.advanceOffset();
            return tid;
        }
        return null;
    }

    fn advanceOffset(self: *Scan) void {
        switch (self.dir) {
            .forward => self.offset += 1,
            .backward => self.offset -= 1,
        }
        self.posting_index = 0;
    }
};

/// btbeginscan: position at the first candidate tuple for the keys.
pub fn btbeginscan(
    env: Env,
    desc: IndexDesc,
    keys: []const ScanKey,
    dir: ScanDirection,
) Error!Scan {
    // Build descent bound from leading columns.
    var bound_values: [INDEX_MAX_KEYS]Datum = undefined;
    var npresent: usize = 0;
    var tid_bound = ItemPointer.min;
    var has_bound = false;
    for (desc.keys, 0..) |_, i| {
        const k = keyForColumn(keys, i) orelse break;
        if (k.search_not_null) break;
        if (k.search_null) {
            bound_values[i] = Datum.null_datum;
            npresent = i + 1;
            has_bound = true;
            tid_bound = switch (dir) {
                .forward => ItemPointer.min,
                .backward => ItemPointer.max,
            };
            continue;
        }
        const usable = switch (dir) {
            .forward => k.strategy == .equal or k.strategy == .greater or k.strategy == .greater_equal,
            .backward => k.strategy == .equal or k.strategy == .less or k.strategy == .less_equal,
        };
        if (!usable) break;
        bound_values[i] = k.arg;
        npresent = i + 1;
        has_bound = true;
        tid_bound = switch (k.strategy) {
            .equal => switch (dir) {
                .forward => ItemPointer.min,
                .backward => ItemPointer.max,
            },
            .greater, .less => switch (dir) {
                .forward => ItemPointer.max,
                .backward => ItemPointer.min,
            },
            .greater_equal, .less_equal => switch (dir) {
                .forward => ItemPointer.min,
                .backward => ItemPointer.max,
            },
        };
        if (k.strategy != .equal) break;
    }

    var scan = Scan{ .env = env, .desc = desc, .keys = keys, .dir = dir };
    var scratch: [INDEX_MAX_KEYS]Datum = undefined;
    const search = SearchKey{
        .values = &bound_values,
        .npresent = npresent,
        .tid = tid_bound,
        .plus_inf = !has_bound and dir == .backward,
    };
    const leaf = try descendToLeaf(env, desc, search, &scratch);
    scan.buf = leaf.buf;
    scan.block = leaf.block;
    const page = env.pool.page(leaf.buf);
    if (!has_bound) {
        scan.offset = switch (dir) {
            .forward => firstDataOffset(page),
            .backward => maxOffset(page),
        };
    } else {
        const insert_off = try pageSearchInsertOffset(desc, page, search, &scratch);
        scan.offset = switch (dir) {
            .forward => insert_off,
            .backward => insert_off - 1,
        };
    }
    return scan;
}

// ---------------------------------------------------------------- build

pub const BuildEntry = struct {
    values: []const Datum,
    tid: ItemPointer,
};

const BuildPage = struct {
    block: BlockNumber,
    first_values: []const Datum,
    first_tid: ItemPointer,
    last_values: []const Datum,
    last_tid: ItemPointer,
};

fn pageUsableBytes() usize {
    return BLCKSZ - bufpage.SizeOfPageHeaderData - @sizeOf(BTPageOpaqueData);
}

fn itemCost(len: usize) usize {
    return maxAlign(len) + @sizeOf(bufpage.ItemIdData);
}

/// Write one built page with FPI WAL (log_newpage equivalent).
fn writeBuiltPage(
    env: Env,
    desc: IndexDesc,
    items: []const []const u8,
    level: u32,
    flags: u16,
    prev: BlockNumber,
    next: BlockNumber,
) Error!BlockNumber {
    const buf = try env.pool.extendBuffer(desc.loc, .main);
    const block = env.pool.bufferDesc(buf).tag.block;
    const page = env.pool.page(buf);
    rebuildPage(page, items, level, flags, prev, next);
    var builder = xlog.RecordBuilder.init(env.alloc, .xlog, XLOG_FPI);
    defer builder.deinit();
    try builder.registerBuffer(blockRef(env, desc, 0, block, page, &.{}, .{ .force_image = true, .will_init = true }));
    const lsn = try walInsert(env, &builder);
    setPageLsn(page, lsn);
    env.pool.markBufferDirty(buf);
    env.pool.unlockBuffer(buf, .exclusive);
    env.pool.unpinBuffer(buf);
    return block;
}

/// Fix prev/next links after a level is written (pages are written
/// left to right; next is known only after the following page).
fn linkBuiltPages(env: Env, desc: IndexDesc, pages: []const BuildPage) Error!void {
    for (pages, 0..) |p, i| {
        const buf = try env.pool.readBuffer(desc.loc, .main, p.block);
        env.pool.lockBuffer(buf, .exclusive);
        const op = pageOpaque(env.pool.page(buf));
        op.btpo_prev = if (i == 0) P_NONE else pages[i - 1].block;
        op.btpo_next = if (i + 1 == pages.len) P_NONE else pages[i + 1].block;
        if (i + 1 == pages.len) op.btpo_flags |= BTP_SPLIT_END;
        // The link fixups must be WAL-logged (full-page image, like
        // the page writes themselves): without this, crash recovery
        // restores the pre-link images with btpo_next/btpo_prev =
        // P_NONE and scans cannot move right across built pages.
        var builder = xlog.RecordBuilder.init(env.alloc, .xlog, XLOG_FPI);
        defer builder.deinit();
        try builder.registerBuffer(blockRef(env, desc, 0, p.block, env.pool.page(buf), &.{}, .{ .force_image = true, .will_init = true }));
        const lsn = try walInsert(env, &builder);
        setPageLsn(env.pool.page(buf), lsn);
        env.pool.markBufferDirty(buf);
        env.pool.unlockBuffer(buf, .exclusive);
        env.pool.unpinBuffer(buf);
    }
}

/// btbuild: build the index from unsorted entries (CREATE INDEX /
/// ADD PRIMARY KEY on existing data). The relation file must exist
/// and be empty. Pages are WAL-logged as full-page images
/// (XLOG_FPI), as PostgreSQL's btbuild does via log_newpage.
pub fn btbuild(
    env: Env,
    desc: IndexDesc,
    entries_in: []const BuildEntry,
    visibility: ?HeapVisibility,
) Error!void {
    if (entries_in.len == 0) {
        try createEmptyIndex(env, desc);
        return;
    }
    // Sort a copy by (key, tid).
    const entries = env.alloc.dupe(BuildEntry, entries_in) catch return error.OutOfMemory;
    const SortCtx = struct {
        desc: IndexDesc,
        fn less(ctx: @This(), a: BuildEntry, b: BuildEntry) bool {
            const ord = compareKeys(ctx.desc, a.values, b.values);
            if (ord != .eq) return ord == .lt;
            return a.tid.order(b.tid) == .lt;
        }
    };
    std.sort.block(BuildEntry, entries, SortCtx{ .desc = desc }, SortCtx.less);

    // Form leaf tuples; check size and uniqueness on the sorted run.
    const tuples = env.alloc.alloc([]u8, entries.len) catch return error.OutOfMemory;
    for (entries, 0..) |e, i| {
        tuples[i] = try formTuple(env.alloc, desc, e.values, desc.keys.len, e.tid, .data, null);
        if (tuples[i].len > BTMaxItemSize) return error.IndexRowTooBig;
        if (desc.unique and i > 0 and compareKeys(desc, entries[i - 1].values, e.values) == .eq) {
            var has_null = false;
            for (e.values) |v| {
                if (v.isNull()) has_null = true;
            }
            if (!has_null or desc.nulls_not_distinct) {
                const live = if (visibility) |vis| vis.is_live_fn(vis.ctx, entries[i - 1].tid) else true;
                if (live) return error.UniqueViolation;
            }
        }
    }

    // Metapage first (block 0), filled in at the end.
    const meta_buf = try env.pool.extendBuffer(desc.loc, .main);
    std.debug.assert(env.pool.bufferDesc(meta_buf).tag.block == 0);
    env.pool.unlockBuffer(meta_buf, .exclusive);
    env.pool.unpinBuffer(meta_buf);

    // Leaf level.
    var pages: std.ArrayList(BuildPage) = .empty;
    defer pages.deinit(env.alloc);
    {
        const target = pageUsableBytes() * desc.fillfactor / 100;
        var start: usize = 0;
        while (start < entries.len) {
            var end = start;
            var cost: usize = 0;
            while (end < entries.len) {
                const c = itemCost(tuples[end].len);
                if (end > start and cost + c > target) break;
                cost += c;
                end += 1;
            }
            // Reserve high-key space when not the last page: shrink
            // until items + separator fit the page.
            while (end < entries.len and end > start + 1) {
                const sep = try formSeparator(env.alloc, desc, entries[end - 1].values, entries[end].values, entries[end].tid, P_NONE);
                if (cost + itemCost(sep.len) <= pageUsableBytes()) break;
                end -= 1;
                cost -= itemCost(tuples[end].len);
            }
            var items: std.ArrayList([]const u8) = .empty;
            defer items.deinit(env.alloc);
            if (end < entries.len) {
                const sep = try formSeparator(env.alloc, desc, entries[end - 1].values, entries[end].values, entries[end].tid, P_NONE);
                try items.append(env.alloc, sep);
            }
            for (tuples[start..end]) |t| try items.append(env.alloc, t);
            const block = try writeBuiltPage(env, desc, items.items, 0, BTP_LEAF, P_NONE, P_NONE);
            try pages.append(env.alloc, .{
                .block = block,
                .first_values = entries[start].values,
                .first_tid = entries[start].tid,
                .last_values = entries[end - 1].values,
                .last_tid = entries[end - 1].tid,
            });
            start = end;
        }
    }
    try linkBuiltPages(env, desc, pages.items);

    // Internal levels until a single root page remains.
    var level: u32 = 0;
    while (pages.items.len > 1) {
        level += 1;
        // Pivot items for this level: minus-inf for the first child,
        // separator for each subsequent child.
        const pivots = env.alloc.alloc([]u8, pages.items.len) catch return error.OutOfMemory;
        for (pages.items, 0..) |child, i| {
            if (i == 0) {
                var values: [INDEX_MAX_KEYS]Datum = undefined;
                pivots[i] = try formTuple(env.alloc, desc, &values, 0, .{ .block = child.block }, .pivot, null);
            } else {
                pivots[i] = try formSeparator(env.alloc, desc, pages.items[i - 1].last_values, child.first_values, child.first_tid, child.block);
            }
        }
        var upper: std.ArrayList(BuildPage) = .empty;
        defer upper.deinit(env.alloc);
        const target = pageUsableBytes() * BTREE_NONLEAF_FILLFACTOR / 100;
        var start: usize = 0;
        while (start < pages.items.len) {
            var end = start;
            var cost: usize = 0;
            while (end < pages.items.len) {
                // First item on the page becomes minus-inf (small).
                const c = if (end == start) itemCost(16) else itemCost(pivots[end].len);
                if (end > start and cost + c > target) break;
                cost += c;
                end += 1;
            }
            if (end == start) end = start + 1; // always progress
            var items: std.ArrayList([]const u8) = .empty;
            defer items.deinit(env.alloc);
            if (end < pages.items.len) {
                // High key: separator to the next page's first child.
                const sep = try formSeparator(env.alloc, desc, pages.items[end - 1].last_values, pages.items[end].first_values, pages.items[end].first_tid, P_NONE);
                try items.append(env.alloc, sep);
            }
            // First pivot on page -> minus-inf with same downlink.
            {
                var values: [INDEX_MAX_KEYS]Datum = undefined;
                const minus_inf = try formTuple(env.alloc, desc, &values, 0, .{ .block = pages.items[start].block }, .pivot, null);
                try items.append(env.alloc, minus_inf);
            }
            for (pivots[start + 1 .. end]) |p| try items.append(env.alloc, p);
            const block = try writeBuiltPage(env, desc, items.items, level, 0, P_NONE, P_NONE);
            try upper.append(env.alloc, .{
                .block = block,
                .first_values = pages.items[start].first_values,
                .first_tid = pages.items[start].first_tid,
                .last_values = pages.items[end - 1].last_values,
                .last_tid = pages.items[end - 1].last_tid,
            });
            start = end;
        }
        try linkBuiltPages(env, desc, upper.items);
        pages.deinit(env.alloc);
        pages = upper;
        upper = .empty;
    }

    // Root flag + metapage.
    const root_block = pages.items[0].block;
    {
        const buf = try env.pool.readBuffer(desc.loc, .main, root_block);
        env.pool.lockBuffer(buf, .exclusive);
        pageOpaque(env.pool.page(buf)).btpo_flags |= BTP_ROOT;
        var builder = xlog.RecordBuilder.init(env.alloc, .xlog, XLOG_FPI);
        defer builder.deinit();
        try builder.registerBuffer(blockRef(env, desc, 0, root_block, env.pool.page(buf), &.{}, .{ .force_image = true, .will_init = true }));
        const lsn = try walInsert(env, &builder);
        setPageLsn(env.pool.page(buf), lsn);
        env.pool.markBufferDirty(buf);
        env.pool.unlockBuffer(buf, .exclusive);
        env.pool.unpinBuffer(buf);
    }
    {
        const buf = try env.pool.readBuffer(desc.loc, .main, BTREE_METAPAGE);
        env.pool.lockBuffer(buf, .exclusive);
        const page = env.pool.page(buf);
        writeMetaPage(page, desc, root_block, level);
        var builder = xlog.RecordBuilder.init(env.alloc, .xlog, XLOG_FPI);
        defer builder.deinit();
        try builder.registerBuffer(blockRef(env, desc, 0, BTREE_METAPAGE, page, &.{}, .{ .force_image = true, .will_init = true }));
        const lsn = try walInsert(env, &builder);
        setPageLsn(page, lsn);
        env.pool.markBufferDirty(buf);
        env.pool.unlockBuffer(buf, .exclusive);
        env.pool.unpinBuffer(buf);
    }
}


// ---------------------------------------------------------------- bulk delete

pub const XLOG_BTREE_VACUUM: u8 = 0xC0; // nbtxlog.h (REL_19_0)

/// PageRepairFragmentation for btree pages (special space preserved).
fn repairFragmentation(page: []u8) void {
    const hdr = bufpage.header(page);
    const max_off = maxOffset(page);
    var scratch: [BLCKSZ]u8 = undefined;
    var scratch_len: usize = 0;
    var items: [bufpage.MaxOffsetNumber]struct { off: u16, src: usize, len: usize, scratch_off: usize } = undefined;
    var n: usize = 0;
    var off: u16 = 1;
    while (off <= max_off) : (off += 1) {
        const id = bufpage.pageGetItemId(page, off);
        if (id.lp_flags == bufpage.LP_NORMAL) {
            @memcpy(scratch[scratch_len..][0..id.lp_len], page[id.lp_off..][0..id.lp_len]);
            items[n] = .{ .off = off, .src = id.lp_off, .len = id.lp_len, .scratch_off = scratch_len };
            scratch_len += maxAlign(id.lp_len);
            n += 1;
        }
    }
    var upper: usize = hdr.pd_special;
    var idx: usize = n;
    while (idx > 0) {
        idx -= 1;
        const it = items[idx];
        upper -= maxAlign(it.len);
        @memcpy(page[upper..][0..it.len], scratch[it.scratch_off..][0..it.len]);
        bufpage.pageGetItemId(page, it.off).lp_off = @intCast(upper);
    }
    hdr.pd_upper = @intCast(upper);
    hdr.pd_flags &= ~bufpage.PD_HAS_FREE_LINES;
    off = 1;
    while (off <= max_off) : (off += 1) {
        if (bufpage.pageGetItemId(page, off).lp_flags == bufpage.LP_UNUSED) {
            hdr.pd_flags |= bufpage.PD_HAS_FREE_LINES;
            break;
        }
    }
}

/// btbulkdelete (nbtree.c, reduced): scan every leaf page and remove
/// index tuples whose heap TID is in `dead`. WAL per modified page:
/// XLOG_BTREE_VACUUM {ndeleted u16, nupdated u16=0} with deleted
/// offsets in block 0 data (nbtxlog.h xl_btree_vacuum, REL_19_0;
/// redo in redo.zig btreeVacuumDeleteRedo). Posting-list tuples are
/// never written by simplepg (dedup off), but if one is encountered
/// with a subset of dead TIDs it is compacted in place and the page
/// is WAL-logged as a full-page image instead (redo does not support
/// xl_btree_update posting updates yet). Returns tuples removed
/// (posting TIDs counted individually).
pub fn btbulkdelete(env: Env, desc: IndexDesc, dead: []const ItemPointer) Error!u64 {
    if (dead.len == 0) return 0;
    var dead_set = std.AutoHashMap(u64, void).init(env.alloc);
    defer dead_set.deinit();
    for (dead) |tid| {
        const key = (@as(u64, tid.block) << 16) | tid.offset;
        dead_set.put(key, {}) catch return error.OutOfMemory;
    }
    const isDead = struct {
        fn f(set: *std.AutoHashMap(u64, void), tid: ItemPointer) bool {
            return set.contains((@as(u64, tid.block) << 16) | tid.offset);
        }
    }.f;

    const nblocks = env.pool.smgr.nblocks(desc.loc, .main) catch |err| switch (err) {
        error.FileNotFound => return 0,
        else => return err,
    };
    var removed: u64 = 0;
    var block: BlockNumber = 1; // block 0 is the metapage
    while (block < nblocks) : (block += 1) {
        const buf = try env.pool.readBuffer(desc.loc, .main, block);
        env.pool.lockBuffer(buf, .exclusive);
        const page = env.pool.page(buf);
        if (bufpage.pageIsNew(page) or !isLeaf(page)) {
            env.pool.unlockBuffer(buf, .exclusive);
            env.pool.unpinBuffer(buf);
            continue;
        }
        var del_offsets: std.ArrayList(u16) = .empty;
        defer del_offsets.deinit(env.alloc);
        var posting_updated = false;
        const max_off = maxOffset(page);
        var off: u16 = firstDataOffset(page);
        while (off <= max_off) : (off += 1) {
            const id = bufpage.pageGetItemId(page, off);
            if (id.lp_flags != bufpage.LP_NORMAL) continue;
            const tuple = itemBytes(page, off);
            switch (tupleKind(tuple)) {
                .data => {
                    if (isDead(&dead_set, tupleHeapTid(tuple))) {
                        del_offsets.append(env.alloc, off) catch return error.OutOfMemory;
                        removed += 1;
                    }
                },
                .posting => {
                    const n = postingCount(tuple);
                    var ndead: usize = 0;
                    for (0..n) |i| {
                        if (isDead(&dead_set, postingTidAt(tuple, i))) ndead += 1;
                    }
                    if (ndead == 0) continue;
                    removed += ndead;
                    if (ndead == n) {
                        del_offsets.append(env.alloc, off) catch return error.OutOfMemory;
                    } else {
                        // Compact surviving TIDs in place.
                        const tids_off = readTid(tuple[0..6]).block;
                        var w: usize = 0;
                        for (0..n) |i| {
                            const tid = postingTidAt(tuple, i);
                            if (isDead(&dead_set, tid)) continue;
                            writeTid(tuple[tids_off + w * 6 ..][0..6], tid);
                            w += 1;
                        }
                        const offset_field = std.mem.readInt(u16, tuple[4..6], .little);
                        std.mem.writeInt(u16, tuple[4..6], (offset_field & ~BT_OFFSET_MASK) | @as(u16, @intCast(w)), .little);
                        const new_size = tids_off + w * 6;
                        const t_info = std.mem.readInt(u16, tuple[6..8], .little);
                        std.mem.writeInt(u16, tuple[6..8], (t_info & ~INDEX_SIZE_MASK) | @as(u16, @intCast(new_size)), .little);
                        id.lp_len = @intCast(new_size);
                        posting_updated = true;
                    }
                },
                .pivot => continue, // high key; never a heap entry
            }
        }
        if (del_offsets.items.len == 0 and !posting_updated) {
            env.pool.unlockBuffer(buf, .exclusive);
            env.pool.unpinBuffer(buf);
            continue;
        }
        // PageIndexMultiDelete: remove the line pointers entirely
        // (index pages carry no LP_UNUSED holes after vacuum).
        if (del_offsets.items.len > 0) {
            var keep: std.ArrayList(bufpage.ItemIdData) = .empty;
            defer keep.deinit(env.alloc);
            var o: u16 = 1;
            while (o <= max_off) : (o += 1) {
                var deleted = false;
                for (del_offsets.items) |d| if (d == o) {
                    deleted = true;
                };
                if (!deleted) keep.append(env.alloc, bufpage.pageGetItemId(page, o).*) catch return error.OutOfMemory;
            }
            for (keep.items, 0..) |id, i| {
                bufpage.pageGetItemId(page, @intCast(i + 1)).* = id;
            }
            bufpage.header(page).pd_lower -= @intCast(4 * del_offsets.items.len);
        }
        repairFragmentation(page);
        env.pool.markBufferDirty(buf);

        if (env.wal != null) {
            if (posting_updated) {
                var builder = xlog.RecordBuilder.init(env.alloc, .xlog, XLOG_FPI);
                defer builder.deinit();
                try builder.registerBuffer(blockRef(env, desc, 0, block, page, &.{}, .{ .force_image = true, .will_init = true }));
                const lsn = try walInsert(env, &builder);
                setPageLsn(page, lsn);
            } else {
                var main_data: [4]u8 = undefined;
                std.mem.writeInt(u16, main_data[0..2], @intCast(del_offsets.items.len), .little);
                std.mem.writeInt(u16, main_data[2..4], 0, .little); // nupdated
                var block_data: std.ArrayList(u8) = .empty;
                defer block_data.deinit(env.alloc);
                for (del_offsets.items) |o| {
                    var b: [2]u8 = undefined;
                    std.mem.writeInt(u16, &b, o, .little);
                    block_data.appendSlice(env.alloc, &b) catch return error.OutOfMemory;
                }
                var builder = xlog.RecordBuilder.init(env.alloc, .btree, XLOG_BTREE_VACUUM);
                defer builder.deinit();
                try builder.registerData(&main_data);
                try builder.registerBuffer(blockRef(env, desc, 0, block, page, block_data.items, .{}));
                const lsn = try walInsert(env, &builder);
                setPageLsn(page, lsn);
            }
        }
        env.pool.unlockBuffer(buf, .exclusive);
        env.pool.unpinBuffer(buf);
    }
    return removed;
}

// ---------------------------------------------------------------- tests

const testing = std.testing;

const TestEnv = struct {
    arena: std.heap.ArenaAllocator,
    smgr: smgr_mod.StorageManager,
    pool: BufferPool,
    wal: ?*xlog.WalWriter = null,
    dir: []u8,

    fn init(tmp: *testing.TmpDir, nbuffers: u32, with_wal: bool) !*TestEnv {
        const dir = try std.fs.path.join(testing.allocator, &.{ ".zig-cache/tmp", &tmp.sub_path });
        const self = try testing.allocator.create(TestEnv);
        self.arena = std.heap.ArenaAllocator.init(testing.allocator);
        const alloc = self.arena.allocator();
        self.smgr = try smgr_mod.StorageManager.init(alloc, dir, .{});
        self.pool = try BufferPool.init(alloc, &self.smgr, nbuffers);
        self.wal = null;
        self.dir = dir;
        if (with_wal) {
            const wal_dir = try std.fs.path.join(testing.allocator, &.{ dir, "pg_wal" });
            defer testing.allocator.free(wal_dir);
            self.wal = try xlog.WalWriter.init(self.arena.allocator(), .{ .wal_dir = wal_dir });
        }
        return self;
    }

    fn deinit(self: *TestEnv) void {
        if (self.wal) |w| w.deinit();
        self.pool.deinit();
        self.smgr.deinit();
        self.arena.deinit();
        testing.allocator.free(self.dir);
        testing.allocator.destroy(self);
    }

    fn env(self: *TestEnv) Env {
        return .{
            .pool = &self.pool,
            .wal = self.wal,
            .alloc = self.arena.allocator(),
            .xid = 100,
        };
    }

    fn makeIndex(self: *TestEnv, rel_oid: u32, keys: []const KeyColumn, unique: bool) !IndexDesc {
        const loc = RelFileLocator{ .db_oid = 16384, .rel_oid = rel_oid };
        try self.smgr.create(loc, .main, false);
        return .{ .loc = loc, .keys = keys, .unique = unique };
    }
};

fn scanAllInts(env: Env, desc: IndexDesc, dir: ScanDirection, alloc: std.mem.Allocator) ![]i64 {
    var scan = try btbeginscan(env, desc, &.{}, dir);
    defer scan.deinit();
    var out: std.ArrayList(i64) = .empty;
    var values: [INDEX_MAX_KEYS]Datum = undefined;
    while (try scan.next(&values)) |_| {
        try out.append(alloc, values[0].asInt());
    }
    return out.toOwnedSlice(alloc);
}

test "metapage pd_lower covers metadata (FPI hole must not swallow it)" {
    const t = testing;
    var page: [BLCKSZ]u8 align(8) = undefined;
    const desc = IndexDesc{
        .loc = .{ .spc_oid = 1663, .db_oid = 5, .rel_oid = 16386 },
        .keys = &.{.{ .type_oid = types.INT4OID }},
    };
    writeMetaPage(&page, desc, 3, 1);
    const hdr = bufpage.header(&page);
    try t.expectEqual(
        @as(u16, @intCast(bufpage.SizeOfPageHeaderData + @sizeOf(BTMetaPageData))),
        hdr.pd_lower,
    );
    // Simulate full-page-image restore: hole pd_lower..pd_upper zeroed.
    @memset(page[hdr.pd_lower..hdr.pd_upper], 0);
    const meta = metaPtr(&page);
    try t.expectEqual(BTREE_MAGIC, meta.btm_magic);
    try t.expectEqual(@as(BlockNumber, 3), meta.btm_root);
    try t.expectEqual(@as(u32, 1), meta.btm_level);
}

test "comparison semantics" {
    const t = testing;
    // Float: NaN greatest, NaN = NaN, -0 = +0.
    try t.expectEqual(std.math.Order.gt, compareFloats(std.math.nan(f64), std.math.inf(f64)));
    try t.expectEqual(std.math.Order.eq, compareFloats(std.math.nan(f64), std.math.nan(f64)));
    try t.expectEqual(std.math.Order.eq, compareFloats(-0.0, 0.0));
    // bpchar trailing spaces insignificant.
    try t.expectEqual(std.math.Order.eq, compareValues(types.BPCHAROID, Datum.fromBytes("ab  "), Datum.fromBytes("ab")));
    try t.expectEqual(std.math.Order.lt, compareValues(types.BPCHAROID, Datum.fromBytes("ab"), Datum.fromBytes("abc")));
    // NULL ordering: ASC nulls last, DESC nulls first (PG defaults).
    const asc = KeyColumn{ .type_oid = types.INT4OID };
    const desc_col = KeyColumn{ .type_oid = types.INT4OID, .desc = true };
    try t.expectEqual(std.math.Order.gt, compareColumn(asc, Datum.null_datum, Datum.fromInt(5)));
    try t.expectEqual(std.math.Order.lt, compareColumn(desc_col, Datum.null_datum, Datum.fromInt(5)));
    try t.expectEqual(std.math.Order.gt, compareColumn(desc_col, Datum.fromInt(3), Datum.fromInt(5)));
    const asc_nf = KeyColumn{ .type_oid = types.INT4OID, .nulls_first = true };
    try t.expectEqual(std.math.Order.lt, compareColumn(asc_nf, Datum.null_datum, Datum.fromInt(5)));
}

test "tuple form/deform round trip, pivot, posting parse" {
    const t = testing;
    var arena = std.heap.ArenaAllocator.init(t.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const desc = IndexDesc{
        .loc = .{ .db_oid = 1, .rel_oid = 1 },
        .keys = &.{
            .{ .type_oid = types.INT4OID },
            .{ .type_oid = types.TEXTOID },
            .{ .type_oid = types.FLOAT8OID },
        },
    };
    const values = [_]Datum{ Datum.fromInt(-7), Datum.fromBytes("hello"), Datum.null_datum };
    const tuple = try formTuple(alloc, desc, &values, 3, .{ .block = 42, .offset = 3 }, .data, null);
    try t.expectEqual(TupleKind.data, tupleKind(tuple));
    try t.expectEqual(tuple.len, tupleSize(tuple));
    try t.expect(tupleHeapTid(tuple).eql(.{ .block = 42, .offset = 3 }));
    var out: [INDEX_MAX_KEYS]Datum = undefined;
    try t.expectEqual(@as(usize, 3), try deformTuple(desc, tuple, &out));
    try t.expectEqual(@as(i64, -7), out[0].asInt());
    try t.expectEqualStrings("hello", out[1].asBytes());
    try t.expect(out[2].isNull());
    // Null bitmap + varwidth flags set.
    const t_info = std.mem.readInt(u16, tuple[6..8], .little);
    try t.expect(t_info & INDEX_NULL_MASK != 0);
    try t.expect(t_info & INDEX_VAR_MASK != 0);

    // Truncated pivot: 1 stored column, downlink in t_tid block.
    const pivot = try formTuple(alloc, desc, &values, 1, .{ .block = 99 }, .pivot, null);
    try t.expectEqual(TupleKind.pivot, tupleKind(pivot));
    try t.expectEqual(@as(usize, 1), tupleNAtts(desc, pivot));
    try t.expectEqual(@as(u32, 99), readTid(pivot[0..6]).block);
    try t.expect(pivotHeapTid(pivot) == null);

    // Hand-crafted posting tuple: int key 5, TIDs (1,1) (1,2) (2,1).
    const desc1 = IndexDesc{ .loc = desc.loc, .keys = &.{.{ .type_oid = types.INT4OID }} };
    const base = try formTuple(alloc, desc1, &.{Datum.fromInt(5)}, 1, .{ .block = 1, .offset = 1 }, .data, null);
    const posting_off = maxAlign(base.len);
    const posting = try alloc.alloc(u8, posting_off + 3 * 6);
    @memset(posting, 0);
    @memcpy(posting[0..base.len], base);
    writeTid(posting[0..6], .{ .block = @intCast(posting_off), .offset = 3 | BT_IS_POSTING });
    std.mem.writeInt(u16, posting[6..8], @as(u16, @intCast(posting.len)) | INDEX_ALT_TID_MASK, .little);
    writeTid(posting[posting_off..][0..6], .{ .block = 1, .offset = 1 });
    writeTid(posting[posting_off + 6 ..][0..6], .{ .block = 1, .offset = 2 });
    writeTid(posting[posting_off + 12 ..][0..6], .{ .block = 2, .offset = 1 });
    try t.expectEqual(TupleKind.posting, tupleKind(posting));
    try t.expectEqual(@as(usize, 3), postingCount(posting));
    try t.expect(postingTidAt(posting, 2).eql(.{ .block = 2, .offset = 1 }));
    try t.expect(tupleHeapTid(posting).eql(.{ .block = 1, .offset = 1 }));
    _ = try deformTuple(desc1, posting, &out);
    try t.expectEqual(@as(i64, 5), out[0].asInt());
}

test "insert 10k random int keys, scan forward/backward/range" {
    const t = testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp, 64, false);
    defer te.deinit();
    const desc = try te.makeIndex(20001, &.{.{ .type_oid = types.INT4OID }}, false);
    const env = te.env();
    try createEmptyIndex(env, desc);

    const n = 10000;
    const keys = try te.arena.allocator().alloc(i64, n);
    for (keys, 0..) |*k, i| k.* = @intCast(i);
    var prng = std.Random.DefaultPrng.init(42);
    prng.random().shuffle(i64, keys);
    for (keys) |k| {
        try btinsert(env, desc, &.{Datum.fromInt(k)}, .{ .block = @intCast(k), .offset = 1 }, null);
    }
    const meta = try readMeta(env, desc);
    try t.expect(meta.level >= 1); // splits produced an internal root

    const fwd = try scanAllInts(env, desc, .forward, te.arena.allocator());
    try t.expectEqual(@as(usize, n), fwd.len);
    for (fwd, 0..) |v, i| try t.expectEqual(@as(i64, @intCast(i)), v);

    const bwd = try scanAllInts(env, desc, .backward, te.arena.allocator());
    try t.expectEqual(@as(usize, n), bwd.len);
    for (bwd, 0..) |v, i| try t.expectEqual(@as(i64, @intCast(n - 1 - i)), v);

    // Equality scan.
    {
        var scan = try btbeginscan(env, desc, &.{.{ .attno = 1, .strategy = .equal, .arg = Datum.fromInt(7777) }}, .forward);
        defer scan.deinit();
        var values: [INDEX_MAX_KEYS]Datum = undefined;
        const tid = (try scan.next(&values)).?;
        try t.expect(tid.eql(.{ .block = 7777, .offset = 1 }));
        try t.expectEqual(@as(i64, 7777), values[0].asInt());
        try t.expect((try scan.next(&values)) == null);
    }
    // Range scan 100 <= k < 110, and backward k > 9995.
    {
        var scan = try btbeginscan(env, desc, &.{
            .{ .attno = 1, .strategy = .greater_equal, .arg = Datum.fromInt(100) },
            .{ .attno = 1, .strategy = .less, .arg = Datum.fromInt(110) },
        }, .forward);
        defer scan.deinit();
        var values: [INDEX_MAX_KEYS]Datum = undefined;
        var count: usize = 0;
        while (try scan.next(&values)) |_| {
            try t.expectEqual(@as(i64, @intCast(100 + count)), values[0].asInt());
            count += 1;
        }
        try t.expectEqual(@as(usize, 10), count);
    }
    {
        var scan = try btbeginscan(env, desc, &.{.{ .attno = 1, .strategy = .greater, .arg = Datum.fromInt(9995) }}, .backward);
        defer scan.deinit();
        var values: [INDEX_MAX_KEYS]Datum = undefined;
        var expect: i64 = 9999;
        while (try scan.next(&values)) |_| {
            try t.expectEqual(expect, values[0].asInt());
            expect -= 1;
        }
        try t.expectEqual(@as(i64, 9995), expect);
    }
    // Flush + evict: data survives through the buffer pool to disk.
    _ = try te.pool.flushAllBuffers();
    const again = try scanAllInts(env, desc, .forward, te.arena.allocator());
    try t.expectEqual(@as(usize, n), again.len);
}

test "unique enforcement, NULLs distinct, visibility callback" {
    const t = testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp, 32, false);
    defer te.deinit();
    const desc = try te.makeIndex(20002, &.{.{ .type_oid = types.INT4OID }}, true);
    const env = te.env();
    try createEmptyIndex(env, desc);

    try btinsert(env, desc, &.{Datum.fromInt(5)}, .{ .block = 1, .offset = 1 }, null);
    try t.expectError(error.UniqueViolation, btinsert(env, desc, &.{Datum.fromInt(5)}, .{ .block = 1, .offset = 2 }, null));
    // Same TID reinsert is not a violation (update path).
    try btinsert(env, desc, &.{Datum.fromInt(6)}, .{ .block = 1, .offset = 1 }, null);
    // NULLs are distinct by default.
    try btinsert(env, desc, &.{Datum.null_datum}, .{ .block = 2, .offset = 1 }, null);
    try btinsert(env, desc, &.{Datum.null_datum}, .{ .block = 2, .offset = 2 }, null);
    // Dead existing tuple does not block.
    const DeadCtx = struct {
        fn isLive(_: *anyopaque, _: ItemPointer) bool {
            return false;
        }
    };
    var dummy: u8 = 0;
    try btinsert(env, desc, &.{Datum.fromInt(5)}, .{ .block = 3, .offset = 1 }, .{ .ctx = &dummy, .is_live_fn = DeadCtx.isLive });

    // IS NULL scan finds both nulls, ordered last.
    var scan = try btbeginscan(env, desc, &.{.{ .attno = 1, .search_null = true }}, .forward);
    defer scan.deinit();
    var values: [INDEX_MAX_KEYS]Datum = undefined;
    var nulls: usize = 0;
    while (try scan.next(&values)) |_| {
        try t.expect(values[0].isNull());
        nulls += 1;
    }
    try t.expectEqual(@as(usize, 2), nulls);
}

test "text keys, multi-column, desc ordering" {
    const t = testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp, 32, false);
    defer te.deinit();
    const alloc = te.arena.allocator();
    const desc = try te.makeIndex(20003, &.{
        .{ .type_oid = types.TEXTOID },
        .{ .type_oid = types.INT4OID, .desc = true },
    }, false);
    const env = te.env();
    try createEmptyIndex(env, desc);

    var prng = std.Random.DefaultPrng.init(7);
    for (0..3000) |i| {
        const word = try std.fmt.allocPrint(alloc, "key-{d:0>4}", .{prng.random().intRangeAtMost(u32, 0, 99)});
        try btinsert(env, desc, &.{ Datum.fromBytes(word), Datum.fromInt(@intCast(i)) }, .{ .block = @intCast(i), .offset = 1 }, null);
    }
    // Verify index order: text asc, int desc within equal text.
    var scan = try btbeginscan(env, desc, &.{}, .forward);
    defer scan.deinit();
    var values: [INDEX_MAX_KEYS]Datum = undefined;
    var prev_word: []const u8 = "";
    var prev_int: i64 = std.math.maxInt(i64);
    var count: usize = 0;
    while (try scan.next(&values)) |_| {
        const word = try alloc.dupe(u8, values[0].asBytes());
        const ord = std.mem.order(u8, prev_word, word);
        try t.expect(ord != .gt);
        if (ord == .eq) try t.expect(values[1].asInt() < prev_int);
        prev_word = word;
        prev_int = values[1].asInt();
        count += 1;
    }
    try t.expectEqual(@as(usize, 3000), count);
}

test "btbuild from unsorted entries, then insert more" {
    const t = testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp, 64, true);
    defer te.deinit();
    const alloc = te.arena.allocator();
    const desc = try te.makeIndex(20004, &.{.{ .type_oid = types.INT8OID }}, true);
    const env = te.env();

    const n = 10000;
    const entries = try alloc.alloc(BuildEntry, n);
    var prng = std.Random.DefaultPrng.init(99);
    const keys = try alloc.alloc(i64, n);
    for (keys, 0..) |*k, i| k.* = @intCast(i * 2); // even keys
    prng.random().shuffle(i64, keys);
    for (entries, 0..) |*e, i| {
        const vals = try alloc.alloc(Datum, 1);
        vals[0] = Datum.fromInt(keys[i]);
        e.* = .{ .values = vals, .tid = .{ .block = @intCast(keys[i]), .offset = 1 } };
    }
    try btbuild(env, desc, entries, null);
    const meta = try readMeta(env, desc);
    try t.expect(meta.level >= 1);

    const fwd = try scanAllInts(env, desc, .forward, alloc);
    try t.expectEqual(@as(usize, n), fwd.len);
    for (fwd, 0..) |v, i| try t.expectEqual(@as(i64, @intCast(i * 2)), v);

    // Insert odd keys into the built tree (splits of built pages).
    for (0..1000) |i| {
        const k: i64 = @intCast(i * 2 + 1);
        try btinsert(env, desc, &.{Datum.fromInt(k)}, .{ .block = @intCast(k), .offset = 2 }, null);
    }
    try t.expectError(error.UniqueViolation, btinsert(env, desc, &.{Datum.fromInt(100)}, .{ .block = 5, .offset = 5 }, null));
    const all = try scanAllInts(env, desc, .forward, alloc);
    try t.expectEqual(@as(usize, n + 1000), all.len);
    for (all[0..2000], 0..) |v, i| try t.expectEqual(@as(i64, @intCast(i)), v);
}

test "wal-logged inserts with splits set pd_lsn" {
    const t = testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp, 32, true);
    defer te.deinit();
    const desc = try te.makeIndex(20005, &.{.{ .type_oid = types.INT4OID }}, false);
    const env = te.env();
    try createEmptyIndex(env, desc);
    for (0..5000) |i| {
        try btinsert(env, desc, &.{Datum.fromInt(@intCast(i))}, .{ .block = @intCast(i), .offset = 1 }, null);
    }
    try te.wal.?.flush(te.wal.?.insertPosition());
    const meta = try readMeta(env, desc);
    const buf = try te.pool.readBuffer(desc.loc, .main, meta.fastroot);
    defer te.pool.unpinBuffer(buf);
    try t.expect(bufpage.header(te.pool.page(buf)).pd_lsn != 0);
    const fwd = try scanAllInts(env, desc, .forward, te.arena.allocator());
    try t.expectEqual(@as(usize, 5000), fwd.len);
}

test "split-heavy wide text keys, duplicate keys ordered by tid" {
    const t = testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp, 64, false);
    defer te.deinit();
    const alloc = te.arena.allocator();
    const desc = try te.makeIndex(20006, &.{.{ .type_oid = types.TEXTOID }}, false);
    const env = te.env();
    try createEmptyIndex(env, desc);

    // ~200-byte keys: ~35 tuples/page, 5000 inserts -> deep tree.
    var prng = std.Random.DefaultPrng.init(1234);
    const order = try alloc.alloc(u32, 5000);
    for (order, 0..) |*o, i| o.* = @intCast(i);
    prng.random().shuffle(u32, order);
    for (order) |i| {
        const pad = try alloc.alloc(u8, 190);
        @memset(pad, 'x');
        const key = try std.fmt.allocPrint(alloc, "k{d:0>6}-{s}", .{ i, pad });
        try btinsert(env, desc, &.{Datum.fromBytes(key)}, .{ .block = i, .offset = 1 }, null);
    }
    // Duplicates of one key, inserted out of TID order.
    for ([_]u16{ 9, 3, 7 }) |off| {
        try btinsert(env, desc, &.{Datum.fromBytes("dup")}, .{ .block = 1, .offset = off }, null);
    }
    const meta = try readMeta(env, desc);
    try t.expect(meta.level >= 2);

    var scan = try btbeginscan(env, desc, &.{}, .forward);
    defer scan.deinit();
    var values: [INDEX_MAX_KEYS]Datum = undefined;
    var prev: []const u8 = "";
    var count: usize = 0;
    var dup_offsets: [3]u16 = undefined;
    var ndup: usize = 0;
    while (try scan.next(&values)) |tid| {
        const key = values[0].asBytes();
        try t.expect(std.mem.order(u8, prev, key) != .gt);
        if (std.mem.eql(u8, key, "dup")) {
            dup_offsets[ndup] = tid.offset;
            ndup += 1;
        }
        prev = try alloc.dupe(u8, key);
        count += 1;
    }
    try t.expectEqual(@as(usize, 5003), count);
    try t.expectEqual([_]u16{ 3, 7, 9 }, dup_offsets);
}

test "posting list tuple expands in scan" {
    const t = testing;
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    var te = try TestEnv.init(&tmp, 16, false);
    defer te.deinit();
    const alloc = te.arena.allocator();
    const desc = try te.makeIndex(20007, &.{.{ .type_oid = types.INT4OID }}, false);
    const env = te.env();
    try createEmptyIndex(env, desc);

    // Hand-write a leaf page containing a posting tuple for key 5
    // (TIDs (1,1),(1,2),(2,1)) plus a plain tuple for key 9, as a
    // PostgreSQL-written deduplicated index would contain.
    const base = try formTuple(alloc, desc, &.{Datum.fromInt(5)}, 1, .{ .block = 1, .offset = 1 }, .data, null);
    const posting_off = maxAlign(base.len);
    const posting = try alloc.alloc(u8, posting_off + 3 * 6);
    @memset(posting, 0);
    @memcpy(posting[0..base.len], base);
    writeTid(posting[0..6], .{ .block = @intCast(posting_off), .offset = 3 | BT_IS_POSTING });
    std.mem.writeInt(u16, posting[6..8], @as(u16, @intCast(posting.len)) | INDEX_ALT_TID_MASK, .little);
    writeTid(posting[posting_off..][0..6], .{ .block = 1, .offset = 1 });
    writeTid(posting[posting_off + 6 ..][0..6], .{ .block = 1, .offset = 2 });
    writeTid(posting[posting_off + 12 ..][0..6], .{ .block = 2, .offset = 1 });
    const plain = try formTuple(alloc, desc, &.{Datum.fromInt(9)}, 1, .{ .block = 3, .offset = 1 }, .data, null);

    const buf = try env.pool.readBuffer(desc.loc, .main, 1);
    env.pool.lockBuffer(buf, .exclusive);
    rebuildPage(env.pool.page(buf), &.{ posting, plain }, 0, BTP_LEAF | BTP_ROOT | BTP_SPLIT_END, P_NONE, P_NONE);
    env.pool.markBufferDirty(buf);
    env.pool.unlockBuffer(buf, .exclusive);
    env.pool.unpinBuffer(buf);

    var scan = try btbeginscan(env, desc, &.{}, .forward);
    defer scan.deinit();
    var values: [INDEX_MAX_KEYS]Datum = undefined;
    const expect_tids = [_]ItemPointer{
        .{ .block = 1, .offset = 1 },
        .{ .block = 1, .offset = 2 },
        .{ .block = 2, .offset = 1 },
        .{ .block = 3, .offset = 1 },
    };
    for (expect_tids) |expect| {
        const tid = (try scan.next(&values)).?;
        try t.expect(tid.eql(expect));
    }
    try t.expect((try scan.next(&values)) == null);

    // Backward scan expands the posting list in reverse.
    var bscan = try btbeginscan(env, desc, &.{}, .backward);
    defer bscan.deinit();
    var i: usize = expect_tids.len;
    while (try bscan.next(&values)) |tid| {
        i -= 1;
        try t.expect(tid.eql(expect_tids[i]));
    }
    try t.expectEqual(@as(usize, 0), i);
}
