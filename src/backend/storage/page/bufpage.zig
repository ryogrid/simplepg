//! Page primitives: PostgreSQL-compatible page layout (design/02 §2).
//! Port of the relevant parts of src/include/storage/bufpage.h,
//! itemid.h, and src/backend/storage/page/bufpage.c, plus the page
//! checksum from src/include/storage/checksum_impl.h (verified against
//! the REL_19_0 oracle source).
//!
//! A Page is a []u8 of BLCKSZ bytes, 8-byte aligned (MAXALIGN). All
//! multi-byte fields are native little-endian (x86-64 only target).

const std = @import("std");

pub const BLCKSZ: usize = 8192;
pub const MAXALIGN: usize = 8;
pub const PG_PAGE_LAYOUT_VERSION: u16 = 4;

pub fn maxAlign(len: usize) usize {
    return (len + MAXALIGN - 1) & ~(MAXALIGN - 1);
}

// pd_flags bits (bufpage.h)
pub const PD_HAS_FREE_LINES: u16 = 0x0001;
pub const PD_PAGE_FULL: u16 = 0x0002;
pub const PD_ALL_VISIBLE: u16 = 0x0004;
pub const PD_VALID_FLAG_BITS: u16 = 0x0007;

pub const LocationIndex = u16;
pub const OffsetNumber = u16;
pub const InvalidOffsetNumber: OffsetNumber = 0;
pub const FirstOffsetNumber: OffsetNumber = 1;
pub const MaxOffsetNumber: OffsetNumber = @intCast(BLCKSZ / @sizeOf(ItemIdData));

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

comptime {
    std.debug.assert(@sizeOf(PageHeaderData) == 24);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_lsn") == 0);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_checksum") == 8);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_flags") == 10);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_lower") == 12);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_upper") == 14);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_special") == 16);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_pagesize_version") == 18);
    std.debug.assert(@offsetOf(PageHeaderData, "pd_prune_xid") == 20);
}

/// SizeOfPageHeaderData: header without line pointers, MAXALIGNed.
pub const SizeOfPageHeaderData: usize = maxAlign(@offsetOf(PageHeaderData, "pd_prune_xid") + 4);

// lp_flags values (itemid.h)
pub const LP_UNUSED: u2 = 0;
pub const LP_NORMAL: u2 = 1;
pub const LP_REDIRECT: u2 = 2;
pub const LP_DEAD: u2 = 3;

/// ItemIdData: 4-byte line pointer. Field order in the packed struct
/// matches the x86-64 C bitfield layout: lp_off in the low 15 bits,
/// then lp_flags, then lp_len in the high 15 bits.
pub const ItemIdData = packed struct(u32) {
    lp_off: u15,
    lp_flags: u2,
    lp_len: u15,
};

comptime {
    std.debug.assert(@sizeOf(ItemIdData) == 4);
    // Known encoding: off=8192-100, flags=LP_NORMAL, len=100
    const id = ItemIdData{ .lp_off = 8092, .lp_flags = LP_NORMAL, .lp_len = 100 };
    std.debug.assert(@as(u32, @bitCast(id)) == 8092 | (@as(u32, 1) << 15) | (@as(u32, 100) << 17));
}

pub const Page = []u8;

pub fn header(page: Page) *PageHeaderData {
    std.debug.assert(page.len == BLCKSZ);
    return @ptrCast(@alignCast(page.ptr));
}

fn linePointers(page: Page) [*]ItemIdData {
    return @ptrCast(@alignCast(page.ptr + @sizeOf(PageHeaderData)));
}

/// PageInit: initialize a page with `special_size` bytes of special space
/// at the end (0 for heap, sizeof(BTPageOpaqueData) for B-tree).
pub fn pageInit(page: Page, special_size: usize) void {
    @memset(page, 0);
    const hdr = header(page);
    hdr.pd_flags = 0;
    hdr.pd_lower = @intCast(SizeOfPageHeaderData);
    hdr.pd_upper = @intCast(BLCKSZ - special_size);
    hdr.pd_special = @intCast(BLCKSZ - special_size);
    hdr.pd_pagesize_version = @intCast(BLCKSZ | PG_PAGE_LAYOUT_VERSION);
    // pd_lsn, pd_checksum, pd_prune_xid already zero.
}

pub fn pageIsNew(page: Page) bool {
    return header(page).pd_upper == 0;
}

/// PageGetMaxOffsetNumber
pub fn pageGetMaxOffsetNumber(page: Page) OffsetNumber {
    const lower = header(page).pd_lower;
    if (lower <= SizeOfPageHeaderData) return 0;
    return @intCast((lower - SizeOfPageHeaderData) / @sizeOf(ItemIdData));
}

/// PageGetFreeSpace: contiguous free space between line pointers and
/// tuple data. (Fragmented space inside the tuple area is not counted;
/// see pageGetHeapFreeSpace in PostgreSQL for the fragmentation-aware
/// variant, added with pruning.)
pub fn pageGetFreeSpace(page: Page) usize {
    const hdr = header(page);
    if (hdr.pd_upper <= hdr.pd_lower) return 0;
    return hdr.pd_upper - hdr.pd_lower;
}

pub fn pageGetItemId(page: Page, offset: OffsetNumber) *ItemIdData {
    std.debug.assert(offset >= FirstOffsetNumber and offset <= pageGetMaxOffsetNumber(page));
    return &linePointers(page)[offset - 1];
}

/// PageGetItem: tuple bytes for a line pointer.
pub fn pageGetItem(page: Page, item_id: *const ItemIdData) []u8 {
    return page[item_id.lp_off .. item_id.lp_off + item_id.lp_len];
}

pub const PageAddItemError = error{
    /// Item does not fit (PostgreSQL returns InvalidOffsetNumber; heap
    /// callers turn that into "row is too big" / page-full handling).
    NoSpace,
    InvalidOffset,
};

/// PageAddItem (bufpage.c), simplified: insert `item` at line pointer
/// `offset` (0 = append / reuse first LP_UNUSED slot when the page has
/// PD_HAS_FREE_LINES). `overwrite` allows replacing an existing slot's
/// pointer (used by index build / vacuum repair). Tuple data is copied
/// into the page, MAXALIGNed downward from pd_upper; lp_len records the
/// unaligned size, as in PostgreSQL.
pub fn pageAddItem(page: Page, item: []const u8, offset: OffsetNumber, overwrite: bool) PageAddItemError!OffsetNumber {
    const hdr = header(page);
    const aligned_size = maxAlign(item.len);
    var need_line_pointer = true;
    var off = offset;

    if (off == InvalidOffsetNumber) {
        // Append, reusing a free line pointer if flagged.
        off = pageGetMaxOffsetNumber(page) + 1;
        if (hdr.pd_flags & PD_HAS_FREE_LINES != 0) {
            var i: OffsetNumber = FirstOffsetNumber;
            while (i <= pageGetMaxOffsetNumber(page)) : (i += 1) {
                if (pageGetItemId(page, i).lp_flags == LP_UNUSED) {
                    off = i;
                    need_line_pointer = false;
                    break;
                }
            }
        }
    } else {
        if (off > pageGetMaxOffsetNumber(page) + 1) return error.InvalidOffset;
        if (off <= pageGetMaxOffsetNumber(page)) {
            if (!overwrite and pageGetItemId(page, off).lp_flags != LP_UNUSED)
                return error.InvalidOffset;
            need_line_pointer = false;
        }
    }

    const lower_needed: usize = if (need_line_pointer) @sizeOf(ItemIdData) else 0;
    if (aligned_size + lower_needed > pageGetFreeSpace(page)) return error.NoSpace;

    const new_upper = hdr.pd_upper - @as(LocationIndex, @intCast(aligned_size));
    @memcpy(page[new_upper..][0..item.len], item);
    hdr.pd_upper = new_upper;
    if (need_line_pointer) hdr.pd_lower += @sizeOf(ItemIdData);

    const id = pageGetItemId(page, off);
    id.* = .{
        .lp_off = @intCast(new_upper),
        .lp_flags = LP_NORMAL,
        .lp_len = @intCast(item.len),
    };
    return off;
}

/// PageIndexTupleDeleteNoCompact analog for marking: set lp_flags.
pub fn pageSetItemFlags(page: Page, offset: OffsetNumber, flags: u2) void {
    pageGetItemId(page, offset).lp_flags = flags;
    if (flags == LP_UNUSED) header(page).pd_flags |= PD_HAS_FREE_LINES;
}

// ---------------------------------------------------------------- checksum
// Port of checksum_impl.h / checksum_block_internal.h (REL_19_0):
// 32 parallel FNV-1a-based sums over uint32 columns, two extra zero
// rounds, xor fold, blkno mixed in, reduced mod 65535 + 1.

const N_SUMS = 32;
const FNV_PRIME: u32 = 16777619;
const checksumBaseOffsets = [N_SUMS]u32{
    0x5B1F36E9, 0xB8525960, 0x02AB50AA, 0x1DE66D2A,
    0x79FF467A, 0x9BB9F8A3, 0x217E7CD2, 0x83E13D2C,
    0xF8D4474F, 0xE39EB970, 0x42C6AE16, 0x993216FA,
    0x7B093B5D, 0x98DAFF3C, 0xF718902A, 0x0B1C9CDB,
    0xE58F764B, 0x187636BC, 0x5D7B3BB1, 0xE73DE7DE,
    0x92BEC979, 0xCCA6C0B2, 0x304A0979, 0x85AA43D4,
    0x783125BB, 0x6CA8EAA2, 0xE407EAC6, 0x4B5CFC3E,
    0x9FBF8C76, 0x15CA20BE, 0xF2CA9FD3, 0x959BD756,
};

fn checksumComp(sum: u32, value: u32) u32 {
    const tmp = sum ^ value;
    return (tmp *% FNV_PRIME) ^ (tmp >> 17);
}

/// pg_checksum_page: checksum field is treated as zero during the
/// computation (and restored — updating it is the caller's job).
pub fn pgChecksumPage(page: Page, blkno: u32) u16 {
    const hdr = header(page);
    const saved = hdr.pd_checksum;
    hdr.pd_checksum = 0;
    defer hdr.pd_checksum = saved;

    var sums = checksumBaseOffsets;
    const words: []const u32 = @ptrCast(@alignCast(page[0..BLCKSZ]));
    const rows = BLCKSZ / (4 * N_SUMS);
    for (0..rows) |i| {
        for (0..N_SUMS) |j| {
            sums[j] = checksumComp(sums[j], words[i * N_SUMS + j]);
        }
    }
    for (0..2) |_| {
        for (0..N_SUMS) |j| sums[j] = checksumComp(sums[j], 0);
    }
    var result: u32 = 0;
    for (sums) |s| result ^= s;
    result ^= blkno;
    return @intCast((result % 65535) + 1);
}

/// Verify a page checksum; all-zero (new) pages are accepted, matching
/// PostgreSQL's buffer-read behavior.
pub fn pageVerifyChecksum(page: Page, blkno: u32) bool {
    if (pageIsNew(page)) return true;
    return header(page).pd_checksum == pgChecksumPage(page, blkno);
}

// ---------------------------------------------------------------- tests

test "page init and add/get item" {
    const t = std.testing;
    var page_buf: [BLCKSZ]u8 align(8) = undefined;
    const page: Page = &page_buf;
    pageInit(page, 0);
    const hdr = header(page);
    try t.expectEqual(@as(u16, BLCKSZ | 4), hdr.pd_pagesize_version);
    try t.expectEqual(@as(OffsetNumber, 0), pageGetMaxOffsetNumber(page));
    try t.expectEqual(BLCKSZ - SizeOfPageHeaderData, pageGetFreeSpace(page));

    const item1 = "hello tuple";
    const off1 = try pageAddItem(page, item1, InvalidOffsetNumber, false);
    try t.expectEqual(@as(OffsetNumber, 1), off1);
    const id1 = pageGetItemId(page, off1);
    try t.expectEqual(LP_NORMAL, id1.lp_flags);
    try t.expectEqualStrings(item1, pageGetItem(page, id1));
    // Tuple data MAXALIGNed at page end; lp_len is unaligned size.
    try t.expectEqual(@as(u15, @intCast(BLCKSZ - maxAlign(item1.len))), id1.lp_off);
    try t.expectEqual(@as(u15, item1.len), id1.lp_len);

    const off2 = try pageAddItem(page, "second", InvalidOffsetNumber, false);
    try t.expectEqual(@as(OffsetNumber, 2), off2);
    try t.expectEqualStrings("second", pageGetItem(page, pageGetItemId(page, off2)));
    try t.expectEqualStrings(item1, pageGetItem(page, pageGetItemId(page, off1)));
}

test "page full and free-line reuse" {
    const t = std.testing;
    var page_buf: [BLCKSZ]u8 align(8) = undefined;
    const page: Page = &page_buf;
    pageInit(page, 0);
    var big: [4000]u8 = @splat(0xAB);
    _ = try pageAddItem(page, &big, InvalidOffsetNumber, false);
    _ = try pageAddItem(page, &big, InvalidOffsetNumber, false);
    try t.expectError(error.NoSpace, pageAddItem(page, &big, InvalidOffsetNumber, false));

    // Free a line pointer, then a small item reuses the slot.
    pageSetItemFlags(page, 1, LP_UNUSED);
    try t.expect(header(page).pd_flags & PD_HAS_FREE_LINES != 0);
    const off = try pageAddItem(page, "x", InvalidOffsetNumber, false);
    try t.expectEqual(@as(OffsetNumber, 1), off);
}

test "special space (btree-style)" {
    const t = std.testing;
    var page_buf: [BLCKSZ]u8 align(8) = undefined;
    const page: Page = &page_buf;
    pageInit(page, 16); // sizeof(BTPageOpaqueData)
    try t.expectEqual(@as(u16, BLCKSZ - 16), header(page).pd_special);
    try t.expectEqual(@as(u16, BLCKSZ - 16), header(page).pd_upper);
}

test "checksum" {
    const t = std.testing;
    var page_buf: [BLCKSZ]u8 align(8) = undefined;
    const page: Page = &page_buf;
    pageInit(page, 0);
    _ = try pageAddItem(page, "checksum me", InvalidOffsetNumber, false);
    const c1 = pgChecksumPage(page, 7);
    try t.expect(c1 != 0);
    header(page).pd_checksum = c1;
    try t.expect(pageVerifyChecksum(page, 7));
    // Checksum computation ignores the stored checksum field itself.
    header(page).pd_checksum = 0xBEEF;
    try t.expectEqual(c1, pgChecksumPage(page, 7));
    header(page).pd_checksum = c1;
    // Wrong block number and corrupted data both fail.
    try t.expect(!pageVerifyChecksum(page, 8));
    page[BLCKSZ - 1] ^= 0xFF;
    try t.expect(!pageVerifyChecksum(page, 7));
}
