//! CLOG: the transaction commit log (pg_xact SLRU) for simplepg.
//!
//! Port of the roles of PostgreSQL's `src/backend/access/transam/clog.c`
//! and the SLRU machinery in `slru.c`, simplified per
//! design/02-storage-and-wal.md section 6.1: one LWLock-protected page
//! cache instead of the full SLRU slot/LRU apparatus, but the on-disk
//! format is exact:
//!
//!   * 8 KiB pages (BLCKSZ), 2 bits per XID, 4 XIDs per byte,
//!     32768 XIDs per page (CLOG_XACTS_PER_PAGE = BLCKSZ * 4).
//!   * Statuses: IN_PROGRESS=0x00, COMMITTED=0x01, ABORTED=0x02,
//!     SUB_COMMITTED=0x03 (clog.h). Subtransactions are out of scope;
//!     SUB_COMMITTED is never written but redo/reads tolerate it.
//!   * Segment files of SLRU_PAGES_PER_SEGMENT=32 pages
//!     (pg_config_manual.h), named by segment number in uppercase hex,
//!     zero-padded to at least 4 digits ("%04X", slru.c SlruFileName,
//!     long_segment_names=false for pg_xact), under pg_xact/.
//!   * XID -> page: xid / 32768; byte within page:
//!     (xid % 32768) / 4; bit shift: (xid % 4) * 2 (clog.c
//!     TransactionIdToPage/ToByte/ToBIndex).
//!
//! WAL emission goes through the WalSink callback interface below; the
//! WAL module (xlog.zig) is integrated by the caller, so this file does
//! not import it. Record info codes: CLOG_ZEROPAGE=0x00,
//! CLOG_TRUNCATE=0x10 under RM_CLOG_ID=3 (clog.h, rmgrlist.h).
//! xl_clog_truncate payload: int64 pageno, TransactionId oldestXact,
//! Oid oldestXactDb (16 bytes with padding after oldestXactDb? No:
//! 8 + 4 + 4 = 16, no padding).
//!
//! Durability: dirty pages are written back on cache eviction and at
//! checkpoint (flushAll). As in PostgreSQL, CLOG page writes are not
//! individually fsynced on every commit — the commit WAL record is the
//! durability mechanism; checkpoint fsyncs the segment files.
//!
//! Run `zig test clog.zig`.

const std = @import("std");
const linux = std.os.linux;
const lwlock = @import("../../storage/lmgr/lwlock.zig");
const xid_mod = @import("xid.zig");
const assert = std.debug.assert;

pub const TransactionId = xid_mod.TransactionId;

// ---------------------------------------------------------------------------
// Format constants (verified against REL_19_0 clog.c / clog.h /
// pg_config_manual.h)
// ---------------------------------------------------------------------------

pub const BLCKSZ: usize = 8192;
pub const CLOG_BITS_PER_XACT: u32 = 2;
pub const CLOG_XACTS_PER_BYTE: u32 = 4;
pub const CLOG_XACTS_PER_PAGE: u32 = BLCKSZ * CLOG_XACTS_PER_BYTE; // 32768
pub const CLOG_XACT_BITMASK: u8 = (1 << CLOG_BITS_PER_XACT) - 1; // 0x03
pub const SLRU_PAGES_PER_SEGMENT: i64 = 32;
pub const CLOG_XACTS_PER_SEGMENT: u64 = CLOG_XACTS_PER_PAGE * @as(u64, @intCast(SLRU_PAGES_PER_SEGMENT));

pub const XidStatus = enum(u2) {
    in_progress = 0x00,
    committed = 0x01,
    aborted = 0x02,
    sub_committed = 0x03,
};

/// WAL info codes under RM_CLOG_ID (clog.h).
pub const CLOG_ZEROPAGE: u8 = 0x00;
pub const CLOG_TRUNCATE: u8 = 0x10;
pub const RM_CLOG_ID: u8 = 3;

/// xl_clog_truncate (clog.h): pageno is the first page NOT truncated
/// (pages before it are removed).
pub const XlClogTruncate = extern struct {
    pageno: i64,
    oldest_xact: TransactionId,
    oldest_xact_db: u32, // Oid
};

// XID -> location helpers (clog.c macros).
pub fn transactionIdToPage(xid: TransactionId) i64 {
    return @intCast(xid / CLOG_XACTS_PER_PAGE);
}
pub fn transactionIdToByte(xid: TransactionId) usize {
    return (xid % CLOG_XACTS_PER_PAGE) / CLOG_XACTS_PER_BYTE;
}
pub fn transactionIdToBIndex(xid: TransactionId) u3 {
    return @intCast(xid % CLOG_XACTS_PER_BYTE);
}

fn dupeZ(alloc: std.mem.Allocator, s: []const u8) ![:0]u8 {
    const buf = try alloc.alloc(u8, s.len + 1);
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    return buf[0..s.len :0];
}

fn bufPrintZ(buf: []u8, comptime fmt: []const u8, args: anytype) ![:0]u8 {
    const s = try std.fmt.bufPrint(buf[0 .. buf.len - 1], fmt, args);
    buf[s.len] = 0;
    return buf[0..s.len :0];
}

// ---------------------------------------------------------------------------
// WAL callback interface (implemented by the xlog integration layer)
// ---------------------------------------------------------------------------

pub const WalSink = struct {
    ctx: ?*anyopaque = null,
    /// Emit XLOG_CLOG_ZEROPAGE for the given page number.
    /// Payload in PostgreSQL is the int64 pageno.
    emit_zero_page: ?*const fn (ctx: ?*anyopaque, pageno: i64) anyerror!void = null,
    /// Emit XLOG_CLOG_TRUNCATE with the xl_clog_truncate payload.
    emit_truncate: ?*const fn (ctx: ?*anyopaque, rec: XlClogTruncate) anyerror!void = null,
};

// ---------------------------------------------------------------------------
// Page cache
// ---------------------------------------------------------------------------

const CACHE_SLOTS = 16;

const Slot = struct {
    pageno: i64 = -1,
    dirty: bool = false,
    /// LRU clock: higher = more recently used.
    last_used: u64 = 0,
    data: [BLCKSZ]u8 = @splat(0),
};

pub const ClogError = error{
    IoError,
    /// Status requested for an XID whose page was truncated away.
    PageTruncated,
};

pub const Clog = struct {
    alloc: std.mem.Allocator,
    /// Directory holding segment files (e.g. "<datadir>/pg_xact"),
    /// owned copy, NUL-terminated for syscalls.
    dir: [:0]u8,
    lock: lwlock.LWLock = lwlock.LWLock.init(.clog, "CLogControlLock"),
    slots: [CACHE_SLOTS]Slot = @splat(.{}),
    use_counter: u64 = 0,
    wal: WalSink = .{},
    /// Highest page known to exist (zeroed/extended). -1 = none yet.
    latest_page: i64 = -1,

    pub fn init(alloc: std.mem.Allocator, dir: []const u8, wal: WalSink) !Clog {
        const dir_z = try dupeZ(alloc, dir);
        errdefer alloc.free(dir_z);
        // Create pg_xact directory if missing (initdb normally does).
        const rc = linux.mkdir(dir_z.ptr, 0o700);
        if (rc != 0) {
            const e: linux.E = @fromBackingInt(@intCast(@as(u16, @truncate(~rc +% 1))));
            if (e != .EXIST) return ClogError.IoError;
        }
        return .{ .alloc = alloc, .dir = dir_z, .wal = wal };
    }

    pub fn deinit(self: *Clog) void {
        self.alloc.free(self.dir);
    }

    fn segmentPath(self: *Clog, segno: i64, buf: []u8) [:0]u8 {
        // "%s/%04X" (slru.c SlruFileName, short names).
        const s = bufPrintZ(buf, "{s}/{X:0>4}", .{ self.dir, @as(u64, @intCast(segno)) }) catch unreachable;
        return s;
    }

    fn openSegment(self: *Clog, segno: i64, create: bool) !std.posix.fd_t {
        var path_buf: [1024]u8 = undefined;
        const path = self.segmentPath(segno, &path_buf);
        var flags: linux.O = .{ .ACCMODE = .RDWR };
        if (create) flags.CREAT = true;
        const rc = linux.open(path.ptr, flags, 0o600);
        if (@as(isize, @bitCast(rc)) < 0) return ClogError.IoError;
        return @intCast(rc);
    }

    /// Read one page from disk into slot data. Missing file/short read
    /// yields a zero page only when `zero_if_missing` (extension path);
    /// otherwise PageTruncated.
    fn readPageLocked(self: *Clog, pageno: i64, data: *[BLCKSZ]u8, zero_if_missing: bool) !void {
        const segno = @divFloor(pageno, SLRU_PAGES_PER_SEGMENT);
        const rpageno: i64 = pageno - segno * SLRU_PAGES_PER_SEGMENT;
        const fd = self.openSegment(segno, zero_if_missing) catch {
            if (zero_if_missing) {
                @memset(data, 0);
                return;
            }
            return ClogError.PageTruncated;
        };
        defer _ = linux.close(fd);
        const offset: i64 = rpageno * BLCKSZ;
        var done: usize = 0;
        while (done < BLCKSZ) {
            const rc = linux.pread(fd, data[done..].ptr, BLCKSZ - done, offset + @as(i64, @intCast(done)));
            if (@as(isize, @bitCast(rc)) < 0) return ClogError.IoError;
            if (rc == 0) break; // EOF: rest is zero
            done += rc;
        }
        if (done < BLCKSZ) {
            if (!zero_if_missing and done == 0 and pageno > self.latest_page)
                return ClogError.PageTruncated;
            @memset(data[done..], 0);
        }
    }

    fn writePageLocked(self: *Clog, pageno: i64, data: *const [BLCKSZ]u8) !void {
        const segno = @divFloor(pageno, SLRU_PAGES_PER_SEGMENT);
        const rpageno: i64 = pageno - segno * SLRU_PAGES_PER_SEGMENT;
        const fd = try self.openSegment(segno, true);
        defer _ = linux.close(fd);
        const offset: i64 = rpageno * BLCKSZ;
        var done: usize = 0;
        while (done < BLCKSZ) {
            const rc = linux.pwrite(fd, data[done..].ptr, BLCKSZ - done, offset + @as(i64, @intCast(done)));
            if (@as(isize, @bitCast(rc)) <= 0) return ClogError.IoError;
            done += rc;
        }
    }

    /// Find or load the slot for pageno. Caller holds lock (shared for
    /// reads of resident pages is not enough because loading mutates
    /// the cache; PostgreSQL's SLRU has the same property and uses
    /// per-slot locks. We take exclusive for simplicity — CLOG cache
    /// hits are short; revisit if profiling shows contention.)
    fn slotForLocked(self: *Clog, pageno: i64, zero_if_missing: bool) !*Slot {
        self.use_counter += 1;
        var victim: *Slot = &self.slots[0];
        for (&self.slots) |*s| {
            if (s.pageno == pageno) {
                s.last_used = self.use_counter;
                return s;
            }
            if (s.pageno < 0 or s.last_used < victim.last_used) victim = s;
        }
        if (victim.pageno >= 0 and victim.dirty) {
            try self.writePageLocked(victim.pageno, &victim.data);
        }
        try self.readPageLocked(pageno, &victim.data, zero_if_missing);
        victim.pageno = pageno;
        victim.dirty = false;
        victim.last_used = self.use_counter;
        return victim;
    }

    // ------------------------------------------------------------------
    // Public API (clog.c entry points)
    // ------------------------------------------------------------------

    /// ExtendCLOG: ensure the page containing newest_xact exists
    /// (zeroed), WAL-logging XLOG_CLOG_ZEROPAGE for each new page.
    /// Called when an XID is assigned across a page boundary.
    pub fn extend(self: *Clog, newest_xact: TransactionId) !void {
        const pageno = transactionIdToPage(newest_xact);
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        if (pageno <= self.latest_page) return;
        var p = self.latest_page + 1;
        while (p <= pageno) : (p += 1) {
            if (self.wal.emit_zero_page) |cb| try cb(self.wal.ctx, p);
            const slot = try self.slotForLocked(p, true);
            @memset(&slot.data, 0);
            slot.dirty = true;
            // Write through immediately so the segment file exists at
            // full size, as SimpleLruZeroPage does.
            try self.writePageLocked(p, &slot.data);
            slot.dirty = false;
            self.latest_page = p;
        }
    }

    /// TransactionIdSetTreeStatus: set status for xid and any subxids
    /// (subxids unused in simplepg, kept for interface fidelity).
    /// `lsn` is the commit/abort record LSN; PostgreSQL records it in
    /// the SLRU page LSN array for checkpoint flushing decisions. We
    /// accept and ignore it (checkpoint flushes all dirty pages).
    pub fn setTreeStatus(
        self: *Clog,
        xid: TransactionId,
        subxids: []const TransactionId,
        status: XidStatus,
        lsn: u64,
    ) !void {
        _ = lsn;
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        try self.setStatusLocked(xid, status);
        for (subxids) |sub| try self.setStatusLocked(sub, status);
    }

    fn setStatusLocked(self: *Clog, xid: TransactionId, status: XidStatus) !void {
        assert(xid_mod.transactionIdIsNormal(xid));
        const pageno = transactionIdToPage(xid);
        const slot = try self.slotForLocked(pageno, true);
        const byte = transactionIdToByte(xid);
        const shift: u3 = transactionIdToBIndex(xid) * 2;
        const mask: u8 = CLOG_XACT_BITMASK << shift;
        slot.data[byte] = (slot.data[byte] & ~mask) | (@as(u8, @backingInt(status)) << shift);
        slot.dirty = true;
        if (pageno > self.latest_page) self.latest_page = pageno;
    }

    /// TransactionIdGetStatus. Special XIDs: Bootstrap/Frozen read as
    /// committed (PostgreSQL handles these before consulting CLOG;
    /// doing it here keeps callers simple).
    pub fn getStatus(self: *Clog, xid: TransactionId) !XidStatus {
        if (xid == xid_mod.BootstrapTransactionId or xid == xid_mod.FrozenTransactionId)
            return .committed;
        assert(xid_mod.transactionIdIsNormal(xid));
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        const pageno = transactionIdToPage(xid);
        const slot = try self.slotForLocked(pageno, false);
        const byte = transactionIdToByte(xid);
        const shift: u3 = transactionIdToBIndex(xid) * 2;
        const bits: u2 = @truncate((slot.data[byte] >> shift) & CLOG_XACT_BITMASK);
        return @fromBackingInt(@intCast(bits));
    }

    pub fn didCommit(self: *Clog, xid: TransactionId) !bool {
        return (try self.getStatus(xid)) == .committed;
    }
    pub fn didAbort(self: *Clog, xid: TransactionId) !bool {
        return (try self.getStatus(xid)) == .aborted;
    }

    /// CheckPointCLOG: write all dirty pages and fsync segment files.
    pub fn checkpointFlush(self: *Clog) !void {
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        var synced_seg: [CACHE_SLOTS]i64 = @splat(-1);
        var n_synced: usize = 0;
        for (&self.slots) |*s| {
            if (s.pageno < 0 or !s.dirty) continue;
            try self.writePageLocked(s.pageno, &s.data);
            s.dirty = false;
            const segno = @divFloor(s.pageno, SLRU_PAGES_PER_SEGMENT);
            var seen = false;
            for (synced_seg[0..n_synced]) |x| {
                if (x == segno) seen = true;
            }
            if (!seen) {
                synced_seg[n_synced] = segno;
                n_synced += 1;
            }
        }
        for (synced_seg[0..n_synced]) |segno| {
            const fd = try self.openSegment(segno, false);
            defer _ = linux.close(fd);
            if (@as(isize, @bitCast(linux.fsync(fd))) < 0) return ClogError.IoError;
        }
    }

    /// TruncateCLOG: remove segment files entirely below the page
    /// containing oldest_xact, WAL-logging XLOG_CLOG_TRUNCATE first.
    /// The segment containing oldest_xact's page is kept whole
    /// (PostgreSQL truncates at segment granularity).
    pub fn truncate(self: *Clog, oldest_xact: TransactionId, oldest_xact_db: u32) !void {
        const pageno = transactionIdToPage(oldest_xact);
        const cutoff_seg = @divFloor(pageno, SLRU_PAGES_PER_SEGMENT);
        if (cutoff_seg <= 0) return;

        if (self.wal.emit_truncate) |cb| {
            try cb(self.wal.ctx, .{
                .pageno = pageno,
                .oldest_xact = oldest_xact,
                .oldest_xact_db = oldest_xact_db,
            });
        }

        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        // Evict cached pages in truncated segments.
        for (&self.slots) |*s| {
            if (s.pageno >= 0 and @divFloor(s.pageno, SLRU_PAGES_PER_SEGMENT) < cutoff_seg) {
                s.pageno = -1;
                s.dirty = false;
            }
        }
        var segno: i64 = 0;
        while (segno < cutoff_seg) : (segno += 1) {
            var path_buf: [1024]u8 = undefined;
            const path = self.segmentPath(segno, &path_buf);
            _ = linux.unlink(path.ptr); // missing is fine
        }
    }

    /// Redo helper: apply XLOG_CLOG_ZEROPAGE (zero the page).
    pub fn redoZeroPage(self: *Clog, pageno: i64) !void {
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        const slot = try self.slotForLocked(pageno, true);
        @memset(&slot.data, 0);
        try self.writePageLocked(pageno, &slot.data);
        slot.dirty = false;
        if (pageno > self.latest_page) self.latest_page = pageno;
    }

    /// Redo helper: apply XLOG_CLOG_TRUNCATE without re-emitting WAL.
    pub fn redoTruncate(self: *Clog, rec: XlClogTruncate) !void {
        const saved = self.wal;
        self.wal = .{};
        defer self.wal = saved;
        try self.truncate(rec.oldest_xact, rec.oldest_xact_db);
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

fn makeTempDir(alloc: std.mem.Allocator) ![:0]u8 {
    var buf: [256]u8 = undefined;
    const path = try bufPrintZ(&buf, "/tmp/simplepg-clog-test-{d}", .{linux.getpid()});
    _ = linux.mkdir(path.ptr, 0o700);
    // Clean any leftovers from a previous run.
    var i: u32 = 0;
    while (i < 8) : (i += 1) {
        var fbuf: [512]u8 = undefined;
        const f = bufPrintZ(&fbuf, "{s}/{X:0>4}", .{ path, i }) catch unreachable;
        _ = linux.unlink(f.ptr);
    }
    return dupeZ(alloc, path);
}

const WalRecorder = struct {
    zero_pages: std.ArrayList(i64) = .empty,
    truncates: std.ArrayList(XlClogTruncate) = .empty,
    alloc: std.mem.Allocator,

    fn onZeroPage(ctx: ?*anyopaque, pageno: i64) !void {
        const self: *WalRecorder = @ptrCast(@alignCast(ctx.?));
        try self.zero_pages.append(self.alloc, pageno);
    }
    fn onTruncate(ctx: ?*anyopaque, rec: XlClogTruncate) !void {
        const self: *WalRecorder = @ptrCast(@alignCast(ctx.?));
        try self.truncates.append(self.alloc, rec);
    }
    fn sink(self: *WalRecorder) WalSink {
        return .{ .ctx = self, .emit_zero_page = onZeroPage, .emit_truncate = onTruncate };
    }
};

test "format constants" {
    try testing.expectEqual(@as(u32, 32768), CLOG_XACTS_PER_PAGE);
    try testing.expectEqual(@as(i64, 32), SLRU_PAGES_PER_SEGMENT);
    try testing.expectEqual(@as(usize, 16), @sizeOf(XlClogTruncate));
    try testing.expectEqual(@as(i64, 0), transactionIdToPage(3));
    try testing.expectEqual(@as(i64, 1), transactionIdToPage(32768));
    try testing.expectEqual(@as(usize, 0), transactionIdToByte(3));
    try testing.expectEqual(@as(u3, 3), transactionIdToBIndex(3));
}

test "set/get status across pages and segments" {
    const alloc = testing.allocator;
    const dir = try makeTempDir(alloc);
    defer alloc.free(dir);
    var rec = WalRecorder{ .alloc = alloc };
    defer rec.zero_pages.deinit(alloc);
    defer rec.truncates.deinit(alloc);

    var clog = try Clog.init(alloc, dir, rec.sink());
    defer clog.deinit();

    // XIDs in page 0, page 1, and segment 1 (page 32 => xid 32*32768).
    const x1: TransactionId = 100;
    const x2: TransactionId = 32768 + 5;
    const x3: TransactionId = @intCast(CLOG_XACTS_PER_SEGMENT + 7);

    try clog.extend(x3);
    // Zero-page WAL emitted for every page 0..32.
    try testing.expectEqual(@as(usize, 33), rec.zero_pages.items.len);
    try testing.expectEqual(@as(i64, 32), rec.zero_pages.items[32]);

    try testing.expectEqual(XidStatus.in_progress, try clog.getStatus(x1));
    try clog.setTreeStatus(x1, &.{}, .committed, 0);
    try clog.setTreeStatus(x2, &.{}, .aborted, 0);
    try clog.setTreeStatus(x3, &.{}, .committed, 0);
    try testing.expectEqual(XidStatus.committed, try clog.getStatus(x1));
    try testing.expectEqual(XidStatus.aborted, try clog.getStatus(x2));
    try testing.expectEqual(XidStatus.committed, try clog.getStatus(x3));
    // Neighbours untouched.
    try testing.expectEqual(XidStatus.in_progress, try clog.getStatus(x1 + 1));
    try testing.expectEqual(XidStatus.in_progress, try clog.getStatus(x3 - 1));
    // Special XIDs read as committed.
    try testing.expectEqual(XidStatus.committed, try clog.getStatus(xid_mod.FrozenTransactionId));

    try clog.checkpointFlush();

    // Reopen: statuses persist on disk.
    var clog2 = try Clog.init(alloc, dir, .{});
    defer clog2.deinit();
    clog2.latest_page = 32;
    try testing.expectEqual(XidStatus.committed, try clog2.getStatus(x1));
    try testing.expectEqual(XidStatus.aborted, try clog2.getStatus(x2));
    try testing.expectEqual(XidStatus.committed, try clog2.getStatus(x3));

    // Truncate below segment 1: segment 0 file removed, WAL emitted.
    try clog2.truncate(x3, 16384);
    // clog2 has no sink; use clog (with recorder) for the WAL check.
    try clog.truncate(x3, 16384);
    try testing.expectEqual(@as(usize, 1), rec.truncates.items.len);
    try testing.expectEqual(@as(i64, 32), rec.truncates.items[0].pageno);
    try testing.expectEqual(x3, rec.truncates.items[0].oldest_xact);
    // x3 still readable; x1's page is gone.
    try testing.expectEqual(XidStatus.committed, try clog.getStatus(x3));
    try testing.expectError(ClogError.PageTruncated, clog.getStatus(x1));
}

test "byte-level encoding matches PostgreSQL layout" {
    const alloc = testing.allocator;
    const dir = try makeTempDir(alloc);
    defer alloc.free(dir);
    var clog = try Clog.init(alloc, dir, .{});
    defer clog.deinit();
    try clog.extend(10);
    // xid 4 -> byte 1, shift 0; xid 5 -> byte 1 shift 2; xid 6 shift 4.
    try clog.setTreeStatus(4, &.{}, .committed, 0); // 01
    try clog.setTreeStatus(5, &.{}, .aborted, 0); // 10 << 2
    try clog.setTreeStatus(6, &.{}, .sub_committed, 0); // 11 << 4
    try clog.checkpointFlush();

    var path_buf: [512]u8 = undefined;
    const path = try bufPrintZ(&path_buf, "{s}/0000", .{dir});
    const rc = linux.open(path.ptr, .{ .ACCMODE = .RDONLY }, 0);
    try testing.expect(@as(isize, @bitCast(rc)) >= 0);
    const fd: std.posix.fd_t = @intCast(rc);
    defer _ = linux.close(fd);
    var page: [BLCKSZ]u8 = undefined;
    const n = linux.pread(fd, &page, BLCKSZ, 0);
    try testing.expectEqual(BLCKSZ, n);
    try testing.expectEqual(@as(u8, 0b00_11_10_01), page[1]);
    try testing.expectEqual(@as(u8, 0), page[0]);
}
