// xlog.zig — WAL segment files, record framing, insert/flush, recovery
// reader. Port of the format-defining parts of PostgreSQL's
// src/backend/access/transam/xlog.c, xloginsert.c and xlogreader.c,
// reduced per design/02-storage-and-wal.md §5.
//
// Format constants verified against PostgreSQL 19.0 (REL_19_0):
//   src/include/access/xlog_internal.h  (XLOG_PAGE_MAGIC, page headers)
//   src/include/access/xlogrecord.h     (record/block/data headers, flags)
//   src/include/access/rmgrlist.h       (RmgrId numbering)
//   src/include/port/pg_crc32c.h        (CRC init/finalize rules)
//   xloginsert.c / xlogreader.c         (CRC computation order)
//
// Deliberate simplifications (documented deviations, format-compatible):
//   * One insert lock for all backends; PostgreSQL's partitioned
//     WALInsertLocks are deferred (design/02 §5.2 open question).
//   * No WAL buffer ring (wal_buffers): records are assembled in memory
//     and written through to the segment file under the insert lock.
//     XLogFlush then only needs fdatasync. Group commit still emerges:
//     waiters whose LSN is already covered return immediately, and one
//     flusher syncs on behalf of concurrent waiters.
//   * wal_compression is always off; full-page images use hole removal
//     only, exactly as PostgreSQL does with wal_compression=off.
//   * Segment recycling is not implemented yet; old segments are
//     unlinked by truncateSegmentsBefore (checkpointer).

const std = @import("std");
const lwlock = @import("../../storage/lmgr/lwlock.zig");

const Allocator = std.mem.Allocator;
const Mutex = lwlock.Mutex;
const ConditionVariable = lwlock.ConditionVariable;

// ---------------------------------------------------------------------------
// Raw fd helpers. Zig 0.17 std.fs requires an Io instance backend
// threads do not carry; like smgr.zig we use linux syscalls directly.
// ---------------------------------------------------------------------------

pub const linux = std.os.linux;
pub const Fd = std.posix.fd_t;
pub const max_path_bytes = 4096;

pub fn nowSeconds() i64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.REALTIME, &ts);
    return ts.sec;
}

fn checkRc(rc: usize) !usize {
    return switch (linux.errno(rc)) {
        .SUCCESS => rc,
        .NOENT => error.FileNotFound,
        .ACCES, .PERM => error.AccessDenied,
        else => error.IoError,
    };
}

pub fn openPath(path: []const u8, flags: linux.O) !Fd {
    const path_z = std.posix.toPosixPath(path) catch return error.IoError;
    const rc = linux.openat(linux.AT.FDCWD, &path_z, flags, 0o600);
    return @intCast(try checkRc(rc));
}

pub fn closeFd(fd: Fd) void {
    _ = linux.close(fd);
}

pub fn pwriteAll(fd: Fd, buf: []const u8, offset: u64) !void {
    var done: usize = 0;
    while (done < buf.len) {
        const rc = linux.pwrite(fd, buf.ptr + done, buf.len - done, @intCast(offset + done));
        done += try checkRc(rc);
    }
}

pub fn preadAll(fd: Fd, buf: []u8, offset: u64) !usize {
    var done: usize = 0;
    while (done < buf.len) {
        const rc = linux.pread(fd, buf.ptr + done, buf.len - done, @intCast(offset + done));
        const n = try checkRc(rc);
        if (n == 0) break;
        done += n;
    }
    return done;
}

pub fn makePath(path: []const u8) !void {
    // mkdir -p: create each prefix, ignoring EEXIST.
    var buf: [max_path_bytes]u8 = undefined;
    if (path.len >= buf.len) return error.IoError;
    @memcpy(buf[0..path.len], path);
    var i: usize = if (path.len > 0 and path[0] == '/') 1 else 0;
    while (i <= path.len) : (i += 1) {
        if (i == path.len or buf[i] == '/') {
            if (i == 0) continue;
            const saved = buf[i];
            buf[i] = 0;
            const rc = linux.mkdir(@ptrCast(&buf), 0o700);
            buf[i] = saved;
            switch (linux.errno(rc)) {
                .SUCCESS, .EXIST => {},
                else => return error.IoError,
            }
        }
    }
}

pub fn fsyncDir(path: []const u8) !void {
    const fd = try openPath(path, .{ .ACCMODE = .RDONLY, .DIRECTORY = true });
    defer closeFd(fd);
    _ = try checkRc(linux.fsync(fd));
}

pub fn fileSize(fd: Fd) !u64 {
    const rc = linux.lseek(fd, 0, linux.SEEK.END);
    return @intCast(try checkRc(rc));
}

// ---------------------------------------------------------------------------
// Types and constants (xlogdefs.h, xlog_internal.h, xlogrecord.h)
// ---------------------------------------------------------------------------

pub const XLogRecPtr = u64;
pub const InvalidXLogRecPtr: XLogRecPtr = 0;
pub const TimeLineID = u32;
pub const TransactionId = u32;
pub const InvalidTransactionId: TransactionId = 0;
pub const Oid = u32;
pub const BlockNumber = u32;
pub const InvalidBlockNumber: BlockNumber = 0xFFFF_FFFF;

/// XLOG_BLCKSZ: WAL page size. Fixed at 8 KiB (must match BLCKSZ here).
pub const XLOG_BLCKSZ: usize = 8192;
/// Default wal_segment_size (16 MB).
pub const DEFAULT_WAL_SEGMENT_SIZE: u64 = 16 * 1024 * 1024;
pub const WalSegMinSize: u64 = 1024 * 1024;
pub const WalSegMaxSize: u64 = 1024 * 1024 * 1024;

/// XLOG_PAGE_MAGIC in PostgreSQL 19.0 (xlog_internal.h). Changes most
/// major versions; re-verify against the oracle on version bumps.
pub const XLOG_PAGE_MAGIC: u16 = 0xD122;

pub const XLP_FIRST_IS_CONTRECORD: u16 = 0x0001;
pub const XLP_LONG_HEADER: u16 = 0x0002;
pub const XLP_FIRST_IS_OVERWRITE_CONTRECORD: u16 = 0x0004;
pub const XLP_ALL_FLAGS: u16 = 0x0007;

pub const MAXALIGN: usize = 8;
pub fn maxAlign(len: usize) usize {
    return (len + MAXALIGN - 1) & ~(MAXALIGN - 1);
}

/// Resource manager IDs (rmgrlist.h, REL_19_0). Part of the on-disk
/// format; never renumber.
pub const RmgrId = enum(u8) {
    xlog = 0, // RM_XLOG_ID
    xact = 1, // RM_XACT_ID
    smgr = 2, // RM_SMGR_ID
    clog = 3, // RM_CLOG_ID
    dbase = 4, // RM_DBASE_ID
    tblspc = 5, // RM_TBLSPC_ID
    multixact = 6, // RM_MULTIXACT_ID
    relmap = 7, // RM_RELMAP_ID
    standby = 8, // RM_STANDBY_ID
    heap2 = 9, // RM_HEAP2_ID
    heap = 10, // RM_HEAP_ID
    btree = 11, // RM_BTREE_ID
    hash = 12, // RM_HASH_ID
    gin = 13, // RM_GIN_ID
    gist = 14, // RM_GIST_ID
    seq = 15, // RM_SEQ_ID
    spgist = 16, // RM_SPGIST_ID
    brin = 17, // RM_BRIN_ID
    commit_ts = 18, // RM_COMMIT_TS_ID
    replorigin = 19, // RM_REPLORIGIN_ID
    generic = 20, // RM_GENERIC_ID
    logicalmsg = 21, // RM_LOGICALMSG_ID
    _,
};

/// XLOG rmgr info codes (pg_control.h, REL_19_0). High nibble of xl_info.
pub const XLOG_CHECKPOINT_SHUTDOWN: u8 = 0x00;
pub const XLOG_CHECKPOINT_ONLINE: u8 = 0x10;
pub const XLOG_NOOP: u8 = 0x20;
pub const XLOG_NEXTOID: u8 = 0x30;
pub const XLOG_SWITCH: u8 = 0x40;
pub const XLOG_PARAMETER_CHANGE: u8 = 0x60;
pub const XLOG_FPW_CHANGE: u8 = 0x80;
pub const XLOG_FPI: u8 = 0xA0;
pub const XLOG_FPI_FOR_HINT: u8 = 0xB0;
pub const XLOG_END_OF_RECOVERY: u8 = 0x90;

pub const XLR_INFO_MASK: u8 = 0x0F;
pub const XLR_RMGR_INFO_MASK: u8 = 0xF0;
pub const XLR_SPECIAL_REL_UPDATE: u8 = 0x01;
pub const XLR_CHECK_CONSISTENCY: u8 = 0x02;

pub const XLR_MAX_BLOCK_ID: u8 = 32;
pub const XLR_BLOCK_ID_DATA_SHORT: u8 = 255;
pub const XLR_BLOCK_ID_DATA_LONG: u8 = 254;
pub const XLR_BLOCK_ID_ORIGIN: u8 = 253;
pub const XLR_BLOCK_ID_TOPLEVEL_XID: u8 = 252;

pub const BKPBLOCK_FORK_MASK: u8 = 0x0F;
pub const BKPBLOCK_FLAG_MASK: u8 = 0xF0;
pub const BKPBLOCK_HAS_IMAGE: u8 = 0x10;
pub const BKPBLOCK_HAS_DATA: u8 = 0x20;
pub const BKPBLOCK_WILL_INIT: u8 = 0x40;
pub const BKPBLOCK_SAME_REL: u8 = 0x80;

pub const BKPIMAGE_HAS_HOLE: u8 = 0x01;
pub const BKPIMAGE_APPLY: u8 = 0x02;
pub const BKPIMAGE_COMPRESS_PGLZ: u8 = 0x04;
pub const BKPIMAGE_COMPRESS_LZ4: u8 = 0x08;
pub const BKPIMAGE_COMPRESS_ZSTD: u8 = 0x10;

/// Fork numbers (storage/relfilelocator.h ForkNumber). Low nibble of
/// fork_flags.
pub const ForkNumber = enum(u8) {
    main = 0,
    fsm = 1,
    vm = 2,
    init = 3,
};

/// RelFileLocator (storage/relfilelocator.h): 12 bytes, in this order.
pub const RelFileLocator = extern struct {
    spc_oid: Oid,
    db_oid: Oid,
    rel_number: Oid,
};

/// XLogRecord fixed header: 24 bytes, 2 pad bytes before xl_crc.
pub const XLogRecord = extern struct {
    xl_tot_len: u32,
    xl_xid: TransactionId,
    xl_prev: XLogRecPtr,
    xl_info: u8,
    xl_rmid: u8,
    _pad: [2]u8 = .{ 0, 0 },
    xl_crc: u32,
};
pub const SizeOfXLogRecord: usize = @offsetOf(XLogRecord, "xl_crc") + 4;

/// XLogPageHeaderData: 24 bytes on disk (MAXALIGN'd size is also 24).
pub const XLogPageHeaderData = extern struct {
    xlp_magic: u16,
    xlp_info: u16,
    xlp_tli: TimeLineID,
    xlp_pageaddr: XLogRecPtr,
    xlp_rem_len: u32,
    _pad: u32 = 0,
};
pub const SizeOfXLogShortPHD: usize = maxAlign(@sizeOf(XLogPageHeaderData));

/// XLogLongPageHeaderData: standard header + sysid/seg/blcksz checks.
pub const XLogLongPageHeaderData = extern struct {
    std: XLogPageHeaderData,
    xlp_sysid: u64,
    xlp_seg_size: u32,
    xlp_xlog_blcksz: u32,
};
pub const SizeOfXLogLongPHD: usize = maxAlign(@sizeOf(XLogLongPageHeaderData));

/// XLogRecordBlockHeader: 4 bytes; image header, RelFileLocator (unless
/// SAME_REL) and BlockNumber follow unaligned.
pub const XLogRecordBlockHeader = extern struct {
    id: u8,
    fork_flags: u8,
    data_length: u16,
};
pub const SizeOfXLogRecordBlockHeader: usize = 4;

/// XLogRecordBlockImageHeader: 5 bytes used (struct is 6 with padding;
/// PostgreSQL writes only offsetof(bimg_info)+1 bytes).
pub const XLogRecordBlockImageHeader = extern struct {
    length: u16,
    hole_offset: u16,
    bimg_info: u8,
    _pad: u8 = 0,
};
pub const SizeOfXLogRecordBlockImageHeader: usize = 5;
pub const SizeOfXLogRecordBlockCompressHeader: usize = 2;
pub const SizeOfXLogRecordDataHeaderShort: usize = 2;
pub const SizeOfXLogRecordDataHeaderLong: usize = 5;

comptime {
    std.debug.assert(@sizeOf(XLogRecord) == 24);
    std.debug.assert(SizeOfXLogRecord == 24);
    std.debug.assert(@offsetOf(XLogRecord, "xl_crc") == 20);
    std.debug.assert(@sizeOf(RelFileLocator) == 12);
    std.debug.assert(SizeOfXLogShortPHD == 24);
    std.debug.assert(SizeOfXLogLongPHD == 40);
    std.debug.assert(@sizeOf(XLogRecordBlockHeader) == 4);
}

// ---------------------------------------------------------------------------
// CRC-32C (Castagnoli), pg_crc32c rules: init 0xFFFFFFFF, final XOR.
// ---------------------------------------------------------------------------

pub const Crc32c = struct {
    state: u32 = 0xFFFF_FFFF,

    const table: [256]u32 = blk: {
        @setEvalBranchQuota(100_000);
        var t: [256]u32 = undefined;
        for (0..256) |i| {
            var crc: u32 = @intCast(i);
            for (0..8) |_| {
                crc = if (crc & 1 != 0) (crc >> 1) ^ 0x82F6_3B78 else crc >> 1;
            }
            t[i] = crc;
        }
        break :blk t;
    };

    pub fn update(self: *Crc32c, data: []const u8) void {
        var crc = self.state;
        for (data) |b| {
            crc = table[@as(u8, @truncate(crc)) ^ b] ^ (crc >> 8);
        }
        self.state = crc;
    }

    pub fn final(self: Crc32c) u32 {
        return self.state ^ 0xFFFF_FFFF;
    }

    pub fn compute(data: []const u8) u32 {
        var c = Crc32c{};
        c.update(data);
        return c.final();
    }
};

/// Record CRC exactly as xlogreader.c ValidateXLogRecordCRC: payload
/// after the fixed header first, then header bytes [0, offsetof xl_crc).
pub fn recordCrc(record_bytes: []const u8) u32 {
    var crc = Crc32c{};
    crc.update(record_bytes[SizeOfXLogRecord..]);
    crc.update(record_bytes[0..@offsetOf(XLogRecord, "xl_crc")]);
    return crc.final();
}

// ---------------------------------------------------------------------------
// Segment naming / LSN arithmetic
// ---------------------------------------------------------------------------

pub fn segmentNumber(lsn: XLogRecPtr, seg_size: u64) u64 {
    return lsn / seg_size;
}

pub fn segmentOffset(lsn: XLogRecPtr, seg_size: u64) u64 {
    return lsn & (seg_size - 1);
}

/// "%08X%08X%08X": timeline, log (segno / segs-per-log), segment.
pub fn segmentFileName(buf: *[24]u8, tli: TimeLineID, segno: u64, seg_size: u64) []const u8 {
    const segs_per_log: u64 = 0x1_0000_0000 / seg_size;
    const log: u64 = segno / segs_per_log;
    const seg: u64 = segno % segs_per_log;
    return std.fmt.bufPrint(buf, "{X:0>8}{X:0>8}{X:0>8}", .{ tli, log, seg }) catch unreachable;
}

pub fn parseSegmentFileName(name: []const u8, seg_size: u64) ?struct { tli: TimeLineID, segno: u64 } {
    if (name.len != 24) return null;
    const tli = std.fmt.parseInt(u32, name[0..8], 16) catch return null;
    const log = std.fmt.parseInt(u64, name[8..16], 16) catch return null;
    const seg = std.fmt.parseInt(u64, name[16..24], 16) catch return null;
    const segs_per_log: u64 = 0x1_0000_0000 / seg_size;
    if (seg >= segs_per_log) return null;
    return .{ .tli = tli, .segno = log * segs_per_log + seg };
}

/// LSN formatting as PostgreSQL %X/%X.
pub fn formatLsn(buf: []u8, lsn: XLogRecPtr) []const u8 {
    return std.fmt.bufPrint(buf, "{X}/{X}", .{ lsn >> 32, lsn & 0xFFFF_FFFF }) catch unreachable;
}

// ---------------------------------------------------------------------------
// Record assembly: XLogBeginInsert / XLogRegisterBuffer / XLogRegisterData
// / XLogInsert (xloginsert.c), as an explicit builder instead of
// PostgreSQL's thread-global registration state.
// ---------------------------------------------------------------------------

pub const RegisterBufferFlags = struct {
    /// REGBUF_FORCE_IMAGE: always include a full-page image.
    force_image: bool = false,
    /// REGBUF_WILL_INIT: redo will reinitialize the page.
    will_init: bool = false,
    /// REGBUF_NO_IMAGE: never include an image (caller guarantees the
    /// page does not need one, e.g. newly created relation).
    no_image: bool = false,
};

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

pub const RecordBuilder = struct {
    allocator: Allocator,
    rmid: RmgrId,
    info: u8,
    xid: TransactionId = InvalidTransactionId,
    blocks: std.ArrayList(BlockRef) = .empty,
    main_data: std.ArrayList(u8) = .empty,

    pub fn init(allocator: Allocator, rmid: RmgrId, info: u8) RecordBuilder {
        return .{ .allocator = allocator, .rmid = rmid, .info = info };
    }

    pub fn deinit(self: *RecordBuilder) void {
        self.blocks.deinit(self.allocator);
        self.main_data.deinit(self.allocator);
    }

    /// XLogRegisterBuffer + XLogRegisterBufferData, combined.
    pub fn registerBuffer(self: *RecordBuilder, ref: BlockRef) !void {
        std.debug.assert(ref.id <= XLR_MAX_BLOCK_ID);
        try self.blocks.append(self.allocator, ref);
    }

    /// XLogRegisterData: appends to the main data portion.
    pub fn registerData(self: *RecordBuilder, data: []const u8) !void {
        try self.main_data.appendSlice(self.allocator, data);
    }

    fn blockNeedsImage(ref: BlockRef) bool {
        if (ref.flags.no_image) return false;
        return ref.flags.force_image or ref.needs_backup;
    }

    /// Serialize the record body (everything after the fixed header is
    /// included; the header's xl_prev/xl_crc are filled by the writer,
    /// which alone knows the insertion LSN). Layout per xlogrecord.h:
    /// block headers, main-data header, block payloads, main data.
    /// Block payload order is: image (hole removed) then block data,
    /// matching xloginsert.c's rdata chain.
    fn assemble(self: *RecordBuilder, allocator: Allocator) ![]u8 {
        var out: std.ArrayList(u8) = .empty;
        errdefer out.deinit(allocator);
        // Fixed header placeholder.
        try out.appendNTimes(allocator, 0, SizeOfXLogRecord);

        var prev_locator: ?RelFileLocator = null;
        for (self.blocks.items) |ref| {
            const has_image = blockNeedsImage(ref);
            const same_rel = if (prev_locator) |p|
                p.spc_oid == ref.locator.spc_oid and p.db_oid == ref.locator.db_oid and p.rel_number == ref.locator.rel_number
            else
                false;
            var fork_flags: u8 = @backingInt(ref.fork) & BKPBLOCK_FORK_MASK;
            if (has_image) fork_flags |= BKPBLOCK_HAS_IMAGE;
            if (ref.data.len > 0) fork_flags |= BKPBLOCK_HAS_DATA;
            if (ref.flags.will_init) fork_flags |= BKPBLOCK_WILL_INIT;
            if (same_rel) fork_flags |= BKPBLOCK_SAME_REL;

            try out.append(allocator, ref.id);
            try out.append(allocator, fork_flags);
            try appendInt(u16, &out, allocator, @intCast(ref.data.len));
            if (has_image) {
                const page = ref.page orelse return error.MissingPageImage;
                const hole = pageHole(page);
                const img_len: u16 = @intCast(page.len - hole.len);
                try appendInt(u16, &out, allocator, img_len);
                try appendInt(u16, &out, allocator, @intCast(hole.offset));
                var bimg_info: u8 = BKPIMAGE_APPLY;
                if (hole.len > 0) bimg_info |= BKPIMAGE_HAS_HOLE;
                try out.append(allocator, bimg_info);
            }
            if (!same_rel) {
                try appendInt(u32, &out, allocator, ref.locator.spc_oid);
                try appendInt(u32, &out, allocator, ref.locator.db_oid);
                try appendInt(u32, &out, allocator, ref.locator.rel_number);
            }
            try appendInt(u32, &out, allocator, ref.block);
            prev_locator = ref.locator;
        }

        if (self.main_data.items.len > 0) {
            if (self.main_data.items.len < 256) {
                try out.append(allocator, XLR_BLOCK_ID_DATA_SHORT);
                try out.append(allocator, @intCast(self.main_data.items.len));
            } else {
                try out.append(allocator, XLR_BLOCK_ID_DATA_LONG);
                try appendInt(u32, &out, allocator, @intCast(self.main_data.items.len));
            }
        }

        for (self.blocks.items) |ref| {
            if (blockNeedsImage(ref)) {
                const page = ref.page.?;
                const hole = pageHole(page);
                try out.appendSlice(allocator, page[0..hole.offset]);
                try out.appendSlice(allocator, page[hole.offset + hole.len ..]);
            }
            try out.appendSlice(allocator, ref.data);
        }
        try out.appendSlice(allocator, self.main_data.items);
        return out.toOwnedSlice(allocator);
    }
};

fn appendInt(comptime T: type, out: *std.ArrayList(u8), allocator: Allocator, value: T) !void {
    var buf: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &buf, value, .little);
    try out.appendSlice(allocator, &buf);
}

/// The "hole" in a data page: [pd_lower, pd_upper) when the page header
/// looks sane, else no hole. Mirrors the check in xloginsert.c
/// (XLogRecordAssemble / GetPageHoleLength logic).
pub fn pageHole(page: []const u8) struct { offset: usize, len: usize } {
    if (page.len != XLOG_BLCKSZ) return .{ .offset = 0, .len = 0 };
    const pd_lower = std.mem.readInt(u16, page[12..14], .little);
    const pd_upper = std.mem.readInt(u16, page[14..16], .little);
    if (pd_lower >= 24 and pd_upper >= pd_lower and pd_upper <= XLOG_BLCKSZ) {
        return .{ .offset = pd_lower, .len = pd_upper - pd_lower };
    }
    return .{ .offset = 0, .len = 0 };
}

// ---------------------------------------------------------------------------
// WAL writer: insert + flush with group commit
// ---------------------------------------------------------------------------

pub const WalWriterOptions = struct {
    /// Directory holding segment files (pg_wal).
    wal_dir: []const u8,
    seg_size: u64 = DEFAULT_WAL_SEGMENT_SIZE,
    timeline: TimeLineID = 1,
    system_identifier: u64 = 0,
    /// First insertion LSN. PostgreSQL initdb starts in segment 1 just
    /// after the long page header; that is the default when null.
    start_lsn: ?XLogRecPtr = null,
    /// LSN of the previous record, for xl_prev chaining after recovery.
    prev_record_lsn: XLogRecPtr = InvalidXLogRecPtr,
};

pub const WalWriter = struct {
    allocator: Allocator,
    wal_dir: []u8,
    seg_size: u64,
    timeline: TimeLineID,
    system_identifier: u64,

    /// Single insert lock (partitioned WALInsertLocks deferred).
    insert_lock: Mutex = .{},
    /// Next byte to write (logical stream position, headers included).
    insert_pos: XLogRecPtr,
    prev_record_lsn: XLogRecPtr,

    /// Current WAL page being filled, and its start LSN.
    page_buf: [XLOG_BLCKSZ]u8 = @splat(0),
    page_start: XLogRecPtr,
    /// Bytes used in page_buf (header + record data written so far).
    page_used: usize,

    seg_file: ?Fd = null,
    seg_no: u64 = 0,

    /// Highest LSN known flushed (fdatasync'd). Waiters sleep on
    /// flush_cv until this covers their record end.
    flushed_pos: std.atomic.Value(u64) = .init(0),
    flush_lock: Mutex = .{},
    flush_cv: ConditionVariable = .{},
    flushing: bool = false,

    pub fn init(allocator: Allocator, options: WalWriterOptions) !*WalWriter {
        std.debug.assert(options.seg_size >= XLOG_BLCKSZ * 2);
        std.debug.assert(std.math.isPowerOfTwo(options.seg_size));
        const self = try allocator.create(WalWriter);
        errdefer allocator.destroy(self);
        const start = options.start_lsn orelse
            (options.seg_size + SizeOfXLogLongPHD);
        self.* = .{
            .allocator = allocator,
            .wal_dir = try allocator.dupe(u8, options.wal_dir),
            .seg_size = options.seg_size,
            .timeline = options.timeline,
            .system_identifier = options.system_identifier,
            .insert_pos = start,
            .prev_record_lsn = options.prev_record_lsn,
            .page_start = start - (start % XLOG_BLCKSZ),
            .page_used = @intCast(start % XLOG_BLCKSZ),
        };
        errdefer allocator.free(self.wal_dir);
        try makePath(options.wal_dir);
        // Position at the start page; the page header is (re)written by
        // beginPage when the first record lands. If start is mid-page
        // (recovery resume), preload the existing page so the records
        // before start survive the next whole-page write; bytes at and
        // after start are overwritten by new records (the torn tail).
        try self.openSegment(segmentNumber(start, options.seg_size));
        if (start % XLOG_BLCKSZ != 0) {
            _ = preadAll(self.seg_file.?, &self.page_buf, segmentOffset(self.page_start, options.seg_size)) catch 0;
            const saved = self.page_buf;
            self.beginPage(self.page_start, 0, false);
            // Restore pre-existing record bytes after the page header.
            const hdr_size = self.page_used;
            @memcpy(self.page_buf[hdr_size..], saved[hdr_size..]);
        } else {
            self.beginPage(self.page_start, 0, false);
        }
        self.page_used = @intCast(start % XLOG_BLCKSZ);
        if (self.page_used == 0) {
            // Start exactly at a page boundary: records begin after
            // the page header beginPage just stamped.
            self.page_used = if (segmentOffset(self.page_start, options.seg_size) == 0)
                SizeOfXLogLongPHD
            else
                SizeOfXLogShortPHD;
            self.insert_pos = self.page_start + self.page_used;
        }
        self.flushed_pos.store(start, .release);
        return self;
    }

    pub fn deinit(self: *WalWriter) void {
        if (self.seg_file) |f| closeFd(f);
        self.allocator.free(self.wal_dir);
        self.allocator.destroy(self);
    }

    fn segmentPath(self: *WalWriter, segno: u64, buf: []u8) ![]const u8 {
        var name_buf: [24]u8 = undefined;
        const name = segmentFileName(&name_buf, self.timeline, segno, self.seg_size);
        return std.fmt.bufPrint(buf, "{s}/{s}", .{ self.wal_dir, name });
    }

    fn openSegment(self: *WalWriter, segno: u64) !void {
        if (self.seg_file != null and self.seg_no == segno) return;
        if (self.seg_file) |f| closeFd(f);
        var path_buf: [max_path_bytes]u8 = undefined;
        const path = try self.segmentPath(segno, &path_buf);
        const file = try openPath(path, .{ .ACCMODE = .RDWR, .CREAT = true });
        errdefer closeFd(file);
        // Pre-size like PostgreSQL's segment creation (zero-filled).
        if (try fileSize(file) < self.seg_size)
            _ = try checkRc(linux.ftruncate(file, @intCast(self.seg_size)));
        self.seg_file = file;
        self.seg_no = segno;
    }

    /// Initialize page_buf as the page starting at page_start. rem_len is
    /// the continuation length when a record spans into this page.
    fn beginPage(self: *WalWriter, page_start: XLogRecPtr, rem_len: u32, contrecord: bool) void {
        @memset(&self.page_buf, 0);
        self.page_start = page_start;
        const seg_off = segmentOffset(page_start, self.seg_size);
        const is_seg_start = seg_off == 0;
        var info: u16 = 0;
        if (contrecord) info |= XLP_FIRST_IS_CONTRECORD;
        if (is_seg_start) info |= XLP_LONG_HEADER;
        const hdr = XLogPageHeaderData{
            .xlp_magic = XLOG_PAGE_MAGIC,
            .xlp_info = info,
            .xlp_tli = self.timeline,
            .xlp_pageaddr = page_start,
            .xlp_rem_len = rem_len,
        };
        @memcpy(self.page_buf[0..@sizeOf(XLogPageHeaderData)], std.mem.asBytes(&hdr));
        if (is_seg_start) {
            const long = XLogLongPageHeaderData{
                .std = hdr,
                .xlp_sysid = self.system_identifier,
                .xlp_seg_size = @intCast(self.seg_size),
                .xlp_xlog_blcksz = XLOG_BLCKSZ,
            };
            @memcpy(self.page_buf[0..@sizeOf(XLogLongPageHeaderData)], std.mem.asBytes(&long));
            self.page_used = SizeOfXLogLongPHD;
        } else {
            self.page_used = SizeOfXLogShortPHD;
        }
    }

    fn writeCurrentPage(self: *WalWriter) !void {
        const segno = segmentNumber(self.page_start, self.seg_size);
        try self.openSegment(segno);
        const off = segmentOffset(self.page_start, self.seg_size);
        try pwriteAll(self.seg_file.?, &self.page_buf, off);
    }

    /// Advance to the next page, writing the finished one. rem_len is
    /// the number of record bytes still to come (continuation).
    fn advancePage(self: *WalWriter, rem_len: u32) !void {
        try self.writeCurrentPage();
        const next = self.page_start + XLOG_BLCKSZ;
        self.beginPage(next, rem_len, rem_len > 0);
    }

    /// XLogInsert: assemble, stamp xl_prev + CRC, append to the stream
    /// (splitting across pages/segments), return the record end LSN.
    /// The record start LSN is available via lastRecordLsn() pattern:
    /// use insertReturningStart if needed.
    pub fn insert(self: *WalWriter, builder: *RecordBuilder) !XLogRecPtr {
        return (try self.insertReturningStart(builder)).end;
    }

    pub const InsertResult = struct { start: XLogRecPtr, end: XLogRecPtr };

    pub fn insertReturningStart(self: *WalWriter, builder: *RecordBuilder) !InsertResult {
        const body = try builder.assemble(self.allocator);
        defer self.allocator.free(body);

        self.insert_lock.lock();
        defer self.insert_lock.unlock();

        // Records start MAXALIGN'd; pad with zeros (reader skips padding
        // by trusting xl_tot_len + alignment, as PostgreSQL does).
        const aligned = maxAlign(@intCast(self.insert_pos));
        if (aligned != self.insert_pos) {
            try self.appendBytes(&@as([MAXALIGN]u8, @splat(0)), @intCast(aligned - self.insert_pos), 0);
        }
        // Not enough room for even the fixed header: pad to page end.
        if (XLOG_BLCKSZ - self.page_used < SizeOfXLogRecord) {
            const pad = XLOG_BLCKSZ - self.page_used;
            @memset(self.page_buf[self.page_used..], 0);
            self.page_used = XLOG_BLCKSZ;
            self.insert_pos += pad;
            try self.advancePage(0);
            self.insert_pos = self.page_start + self.page_used;
        }

        const start = self.insert_pos;
        var hdr = XLogRecord{
            .xl_tot_len = @intCast(body.len),
            .xl_xid = builder.xid,
            .xl_prev = self.prev_record_lsn,
            .xl_info = builder.info,
            .xl_rmid = @backingInt(builder.rmid),
            .xl_crc = 0,
        };
        @memcpy(body[0..SizeOfXLogRecord], std.mem.asBytes(&hdr));
        hdr.xl_crc = recordCrc(body);
        @memcpy(body[0..SizeOfXLogRecord], std.mem.asBytes(&hdr));

        try self.appendBytes(body, body.len, body.len);
        self.prev_record_lsn = start;
        return .{ .start = start, .end = self.insert_pos };
    }

    /// Append n bytes from data, splitting across pages. total_remaining
    /// is the record bytes remaining including this chunk, used for
    /// xlp_rem_len on continuation pages (0 for padding).
    fn appendBytes(self: *WalWriter, data: []const u8, n: usize, total_remaining: usize) !void {
        var written: usize = 0;
        while (written < n) {
            if (self.page_used == XLOG_BLCKSZ) {
                const rem: u32 = if (total_remaining > written)
                    @intCast(total_remaining - written)
                else
                    0;
                try self.advancePage(rem);
                // insert_pos is an LSN: it must skip the page header
                // beginPage just stamped, or xl_prev/start LSNs drift
                // behind the physical record positions.
                self.insert_pos = self.page_start + self.page_used;
            }
            const space = XLOG_BLCKSZ - self.page_used;
            const chunk = @min(space, n - written);
            @memcpy(self.page_buf[self.page_used..][0..chunk], data[written..][0..chunk]);
            self.page_used += chunk;
            self.insert_pos += chunk;
            written += chunk;
        }
    }

    pub fn insertPosition(self: *WalWriter) XLogRecPtr {
        self.insert_lock.lock();
        defer self.insert_lock.unlock();
        return self.insert_pos;
    }

    pub fn flushedPosition(self: *WalWriter) XLogRecPtr {
        return self.flushed_pos.load(.acquire);
    }

    /// XLogFlush: make WAL durable up to lsn (fdatasync). Group commit:
    /// if another thread is already flushing, wait for it; it syncs
    /// everything inserted so far, which covers most waiters.
    pub fn flush(self: *WalWriter, lsn: XLogRecPtr) !void {
        if (self.flushed_pos.load(.acquire) >= lsn) return;
        self.flush_lock.lock();
        while (self.flushing) {
            self.flush_cv.wait(&self.flush_lock);
            if (self.flushed_pos.load(.acquire) >= lsn) {
                self.flush_lock.unlock();
                return;
            }
        }
        self.flushing = true;
        self.flush_lock.unlock();
        defer {
            self.flush_lock.lock();
            self.flushing = false;
            self.flush_cv.broadcast();
            self.flush_lock.unlock();
        }
        try self.flushLocked(lsn);
    }

    fn flushLocked(self: *WalWriter, lsn: XLogRecPtr) !void {
        // Write the partial current page, then fdatasync every segment
        // touched since the last flush. We keep only the current
        // segment open; earlier segments were written page-by-page but
        // not synced, so reopen and sync them if the flush spans them.
        self.insert_lock.lock();
        const upto = @max(lsn, self.insert_pos);
        const cur_seg = self.seg_no;
        const prev_flushed = self.flushed_pos.load(.acquire);
        self.writeCurrentPage() catch |err| {
            self.insert_lock.unlock();
            return err;
        };
        self.insert_lock.unlock();

        var segno = segmentNumber(prev_flushed, self.seg_size);
        const last_seg = segmentNumber(upto -| 1, self.seg_size);
        while (segno <= last_seg) : (segno += 1) {
            if (segno == cur_seg) {
                try syncFile(self.seg_file.?);
            } else {
                var path_buf: [max_path_bytes]u8 = undefined;
                const path = try self.segmentPath(segno, &path_buf);
                const f = try openPath(path, .{ .ACCMODE = .RDONLY });
                defer closeFd(f);
                try syncFile(f);
            }
        }
        self.flushed_pos.store(upto, .release);
    }

    /// XLogSwitch: pad to the end of the current segment and start the
    /// next one. Returns the LSN where the new segment begins.
    pub fn switchSegment(self: *WalWriter) !XLogRecPtr {
        self.insert_lock.lock();
        defer self.insert_lock.unlock();
        const cur_seg = segmentNumber(self.insert_pos, self.seg_size);
        const next_seg_start = (cur_seg + 1) * self.seg_size;
        // Zero-fill the rest of the current page and segment. Remaining
        // pages are already zero (pre-sized file); only the current
        // page needs writing.
        @memset(self.page_buf[self.page_used..], 0);
        self.page_used = XLOG_BLCKSZ;
        try self.writeCurrentPage();
        self.insert_pos = next_seg_start;
        self.beginPage(next_seg_start, 0, false);
        self.insert_pos = next_seg_start + self.page_used;
        try self.openSegment(cur_seg + 1);
        return next_seg_start;
    }

    /// Remove segment files strictly before the segment containing
    /// redo_lsn (checkpointer recycling point; unlink form for now).
    /// Returns the number of segments removed.
    pub fn truncateSegmentsBefore(self: *WalWriter, redo_lsn: XLogRecPtr) !usize {
        const keep_from = segmentNumber(redo_lsn, self.seg_size);
        const dir_fd = try openPath(self.wal_dir, .{ .ACCMODE = .RDONLY, .DIRECTORY = true });
        defer closeFd(dir_fd);
        var removed: usize = 0;
        var names: std.ArrayList([]u8) = .empty;
        defer {
            for (names.items) |n| self.allocator.free(n);
            names.deinit(self.allocator);
        }
        var dent_buf: [8192]u8 align(8) = undefined;
        while (true) {
            const n = try checkRc(linux.getdents64(dir_fd, &dent_buf, dent_buf.len));
            if (n == 0) break;
            var off: usize = 0;
            while (off < n) {
                const reclen = std.mem.readInt(u16, dent_buf[off + 16 ..][0..2], .little);
                const name = std.mem.sliceTo(dent_buf[off + 19 ..], 0);
                off += reclen;
                const parsed = parseSegmentFileName(name, self.seg_size) orelse continue;
                if (parsed.tli != self.timeline) continue;
                if (parsed.segno < keep_from) {
                    try names.append(self.allocator, try self.allocator.dupe(u8, name));
                }
            }
        }
        for (names.items) |name| {
            var path_buf: [max_path_bytes]u8 = undefined;
            const path = std.fmt.bufPrint(&path_buf, "{s}/{s}", .{ self.wal_dir, name }) catch continue;
            const path_z = std.posix.toPosixPath(path) catch continue;
            if (linux.errno(linux.unlink(&path_z)) == .SUCCESS) removed += 1;
        }
        return removed;
    }
};

fn syncFile(file: Fd) !void {
    // fdatasync: wal_sync_method default on Linux.
    const rc = linux.fdatasync(file);
    switch (linux.errno(rc)) {
        .SUCCESS => {},
        else => return error.WalSyncFailed,
    }
}

// ---------------------------------------------------------------------------
// Recovery reader: XLogReader reduced to sequential redo scanning.
// Validates page headers, xl_prev chain and CRC; a torn/zero tail is
// reported as end-of-WAL, not an error (the normal crash case).
// ---------------------------------------------------------------------------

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

    pub fn deinit(self: *Record, allocator: Allocator) void {
        for (self.blocks) |b| {
            if (b.image) |img| allocator.free(img);
        }
        allocator.free(self.blocks);
        allocator.free(self.raw);
    }
};

pub const ReadStatus = enum {
    record,
    /// Clean end: zero padding / missing segment / torn final record.
    end_of_wal,
    /// Corruption that is not a plausible torn tail (bad magic, bad CRC
    /// with valid-looking continuation, broken xl_prev chain).
    corrupt,
};

pub const Reader = struct {
    allocator: Allocator,
    wal_dir: []u8,
    seg_size: u64,
    timeline: TimeLineID,
    /// Next record start to read.
    pos: XLogRecPtr,
    prev_record_lsn: XLogRecPtr = InvalidXLogRecPtr,
    check_prev_chain: bool = true,
    status: ReadStatus = .end_of_wal,
    /// Human-readable reason when status == .corrupt.
    corrupt_reason: []const u8 = "",

    seg_file: ?Fd = null,
    seg_no: u64 = std.math.maxInt(u64),
    page_buf: [XLOG_BLCKSZ]u8 = @splat(0),
    page_start: XLogRecPtr = InvalidXLogRecPtr,

    pub fn init(allocator: Allocator, wal_dir: []const u8, seg_size: u64, timeline: TimeLineID, start_lsn: XLogRecPtr) !Reader {
        return .{
            .allocator = allocator,
            .wal_dir = try allocator.dupe(u8, wal_dir),
            .seg_size = seg_size,
            .timeline = timeline,
            .pos = start_lsn,
        };
    }

    pub fn deinit(self: *Reader) void {
        if (self.seg_file) |f| closeFd(f);
        self.allocator.free(self.wal_dir);
    }

    fn loadPage(self: *Reader, page_start: XLogRecPtr) !bool {
        if (self.page_start == page_start and self.seg_file != null) return true;
        const segno = segmentNumber(page_start, self.seg_size);
        if (self.seg_no != segno) {
            if (self.seg_file) |f| closeFd(f);
            self.seg_file = null;
            var name_buf: [24]u8 = undefined;
            const name = segmentFileName(&name_buf, self.timeline, segno, self.seg_size);
            var path_buf: [max_path_bytes]u8 = undefined;
            const path = try std.fmt.bufPrint(&path_buf, "{s}/{s}", .{ self.wal_dir, name });
            self.seg_file = openPath(path, .{ .ACCMODE = .RDONLY }) catch |err| switch (err) {
                error.FileNotFound => return false,
                else => return err,
            };
            self.seg_no = segno;
        }
        const off = segmentOffset(page_start, self.seg_size);
        const n = try preadAll(self.seg_file.?, &self.page_buf, off);
        if (n < XLOG_BLCKSZ) @memset(self.page_buf[n..], 0);
        self.page_start = page_start;
        return true;
    }

    const PageCheck = enum { ok, zero, bad };

    fn checkPageHeader(self: *Reader, page_start: XLogRecPtr, expect_contrecord: ?bool) PageCheck {
        const hdr = std.mem.bytesAsValue(XLogPageHeaderData, self.page_buf[0..@sizeOf(XLogPageHeaderData)]);
        if (hdr.xlp_magic == 0 and hdr.xlp_info == 0 and hdr.xlp_pageaddr == 0) return .zero;
        if (hdr.xlp_magic != XLOG_PAGE_MAGIC) return .bad;
        if (hdr.xlp_info & ~XLP_ALL_FLAGS != 0) return .bad;
        if (hdr.xlp_tli != self.timeline) return .bad;
        if (hdr.xlp_pageaddr != page_start) return .bad;
        const is_cont = hdr.xlp_info & XLP_FIRST_IS_CONTRECORD != 0;
        if (expect_contrecord) |expect| {
            if (is_cont != expect) return .bad;
        }
        const is_seg_start = segmentOffset(page_start, self.seg_size) == 0;
        const is_long = hdr.xlp_info & XLP_LONG_HEADER != 0;
        if (is_seg_start != is_long) return .bad;
        if (is_long) {
            const long = std.mem.bytesAsValue(XLogLongPageHeaderData, self.page_buf[0..@sizeOf(XLogLongPageHeaderData)]);
            if (long.xlp_seg_size != self.seg_size) return .bad;
            if (long.xlp_xlog_blcksz != XLOG_BLCKSZ) return .bad;
        }
        return .ok;
    }

    fn pageHeaderSize(self: *Reader) usize {
        const hdr = std.mem.bytesAsValue(XLogPageHeaderData, self.page_buf[0..@sizeOf(XLogPageHeaderData)]);
        return if (hdr.xlp_info & XLP_LONG_HEADER != 0) SizeOfXLogLongPHD else SizeOfXLogShortPHD;
    }

    /// Read the next record. Returns null at end-of-WAL or corruption;
    /// inspect self.status / self.corrupt_reason to distinguish.
    pub fn next(self: *Reader) !?Record {
        // Skip MAXALIGN padding and page-tail padding.
        while (true) {
            const page_start = self.pos - (self.pos % XLOG_BLCKSZ);
            if (!try self.loadPage(page_start)) {
                self.status = .end_of_wal;
                return null;
            }
            switch (self.checkPageHeader(page_start, null)) {
                .zero => {
                    self.status = .end_of_wal;
                    return null;
                },
                .bad => {
                    self.status = .corrupt;
                    self.corrupt_reason = "invalid WAL page header";
                    return null;
                },
                .ok => {},
            }
            const hdr_size = self.pageHeaderSize();
            if (self.pos % XLOG_BLCKSZ < hdr_size) {
                self.pos = page_start + hdr_size;
            }
            // A record cannot start at the data start of a continuation
            // page (that space belongs to the previous record). Mid-page
            // positions are fine: the previous record ended there.
            {
                const phdr = std.mem.bytesAsValue(XLogPageHeaderData, self.page_buf[0..@sizeOf(XLogPageHeaderData)]);
                if (phdr.xlp_info & XLP_FIRST_IS_CONTRECORD != 0 and
                    self.pos == page_start + hdr_size and
                    self.prev_record_lsn == InvalidXLogRecPtr)
                {
                    self.status = .corrupt;
                    self.corrupt_reason = "record starts in continuation page";
                    return null;
                }
            }
            // Remaining space too small for a record header: padding to
            // the next page (writer guarantees this).
            if (XLOG_BLCKSZ - (self.pos % XLOG_BLCKSZ) < SizeOfXLogRecord) {
                self.pos = page_start + XLOG_BLCKSZ;
                continue;
            }
            break;
        }

        const start = self.pos;
        // Peek the fixed header (it never spans pages: writer pads).
        const page_off: usize = @intCast(start % XLOG_BLCKSZ);
        const hdr_bytes = self.page_buf[page_off..][0..SizeOfXLogRecord];
        const hdr = std.mem.bytesAsValue(XLogRecord, hdr_bytes).*;
        if (hdr.xl_tot_len == 0) {
            // Zero tail: torn write or preallocated segment space.
            self.status = .end_of_wal;
            return null;
        }
        if (hdr.xl_tot_len < SizeOfXLogRecord or hdr.xl_tot_len > 1020 * 1024 * 1024) {
            self.status = .corrupt;
            self.corrupt_reason = "implausible xl_tot_len";
            return null;
        }
        if (self.check_prev_chain and self.prev_record_lsn != InvalidXLogRecPtr and hdr.xl_prev != self.prev_record_lsn) {
            self.status = .corrupt;
            self.corrupt_reason = "xl_prev chain broken";
            return null;
        }

        // Gather record bytes across pages, validating continuation
        // headers and xlp_rem_len.
        const raw = try self.allocator.alloc(u8, hdr.xl_tot_len);
        errdefer self.allocator.free(raw);
        var gathered: usize = 0;
        var cur = start;
        while (gathered < hdr.xl_tot_len) {
            const page_start = cur - (cur % XLOG_BLCKSZ);
            if (!try self.loadPage(page_start)) {
                self.allocator.free(raw);
                self.status = .end_of_wal; // torn: segment missing
                return null;
            }
            if (gathered > 0) {
                switch (self.checkPageHeader(page_start, true)) {
                    .ok => {
                        const phdr = std.mem.bytesAsValue(XLogPageHeaderData, self.page_buf[0..@sizeOf(XLogPageHeaderData)]);
                        if (phdr.xlp_rem_len != hdr.xl_tot_len - gathered) {
                            self.allocator.free(raw);
                            self.status = .corrupt;
                            self.corrupt_reason = "xlp_rem_len mismatch";
                            return null;
                        }
                    },
                    .zero => {
                        self.allocator.free(raw);
                        self.status = .end_of_wal; // torn tail
                        return null;
                    },
                    .bad => {
                        self.allocator.free(raw);
                        self.status = .corrupt;
                        self.corrupt_reason = "invalid continuation page header";
                        return null;
                    },
                }
                cur = page_start + self.pageHeaderSize();
            }
            const off: usize = @intCast(cur % XLOG_BLCKSZ);
            const chunk = @min(XLOG_BLCKSZ - off, hdr.xl_tot_len - gathered);
            @memcpy(raw[gathered..][0..chunk], self.page_buf[off..][0..chunk]);
            gathered += chunk;
            cur += chunk;
        }

        if (recordCrc(raw) != hdr.xl_crc) {
            self.allocator.free(raw);
            // A CRC failure at the very tail is the torn-write case;
            // PostgreSQL treats it as end-of-WAL during crash recovery.
            // Callers that need strictness can check whether more valid
            // WAL was expected. We report corrupt only when the record
            // header itself looked fully formed and chained; the
            // distinction is exposed via status for the coordinator.
            self.status = .corrupt;
            self.corrupt_reason = "record CRC mismatch";
            return null;
        }

        const parsed = try parseRecordBody(self.allocator, raw);
        self.prev_record_lsn = start;
        self.pos = maxAlign(@intCast(cur));
        self.status = .record;
        return Record{
            .lsn = start,
            .end_lsn = cur,
            .xid = hdr.xl_xid,
            .info = hdr.xl_info,
            .rmid = @fromBackingInt(@intCast(hdr.xl_rmid)),
            .prev = hdr.xl_prev,
            .raw = raw,
            .blocks = parsed.blocks,
            .main_data = parsed.main_data,
        };
    }
};

const ParsedBody = struct {
    blocks: []ParsedBlock,
    main_data: []const u8,
};

/// Decode block references + main data from a validated record.
/// Mirrors DecodeXLogRecord in xlogreader.c (no compression support:
/// compressed images are reported as an error, wal_compression=off).
pub fn parseRecordBody(allocator: Allocator, raw: []const u8) !ParsedBody {
    var blocks: std.ArrayList(ParsedBlock) = .empty;
    errdefer {
        for (blocks.items) |b| if (b.image) |img| allocator.free(img);
        blocks.deinit(allocator);
    }
    // First pass over headers, remembering payload layout.
    const HeaderInfo = struct {
        block_index: usize,
        image_len: usize = 0,
        hole_offset: usize = 0,
        bimg_info: u8 = 0,
        data_len: usize = 0,
    };
    var infos: std.ArrayList(HeaderInfo) = .empty;
    defer infos.deinit(allocator);

    var ptr: usize = SizeOfXLogRecord;
    var main_data_len: usize = 0;
    var prev_locator: ?RelFileLocator = null;
    // Headers end where the remaining bytes are exactly the payload
    // total accumulated so far (xlogreader.c DecodeXLogRecord): a
    // record with no main data (e.g. XLOG_FPI from log_newpage) has
    // no DATA_SHORT header, so the payload must not be reparsed as
    // further block headers.
    var payload_total: usize = 0;
    while (ptr + payload_total < raw.len) {
        const id = raw[ptr];
        if (id == XLR_BLOCK_ID_DATA_SHORT) {
            if (ptr + 2 > raw.len) return error.CorruptRecord;
            main_data_len = raw[ptr + 1];
            ptr += SizeOfXLogRecordDataHeaderShort;
            break;
        } else if (id == XLR_BLOCK_ID_DATA_LONG) {
            if (ptr + 5 > raw.len) return error.CorruptRecord;
            main_data_len = std.mem.readInt(u32, raw[ptr + 1 ..][0..4], .little);
            ptr += SizeOfXLogRecordDataHeaderLong;
            break;
        } else if (id <= XLR_MAX_BLOCK_ID) {
            if (ptr + SizeOfXLogRecordBlockHeader > raw.len) return error.CorruptRecord;
            const fork_flags = raw[ptr + 1];
            const data_len = std.mem.readInt(u16, raw[ptr + 2 ..][0..2], .little);
            ptr += SizeOfXLogRecordBlockHeader;
            var info = HeaderInfo{ .block_index = blocks.items.len, .data_len = data_len };
            const has_image = fork_flags & BKPBLOCK_HAS_IMAGE != 0;
            if (has_image) {
                if (ptr + SizeOfXLogRecordBlockImageHeader > raw.len) return error.CorruptRecord;
                info.image_len = std.mem.readInt(u16, raw[ptr..][0..2], .little);
                info.hole_offset = std.mem.readInt(u16, raw[ptr + 2 ..][0..2], .little);
                info.bimg_info = raw[ptr + 4];
                ptr += SizeOfXLogRecordBlockImageHeader;
                if (info.bimg_info & (BKPIMAGE_COMPRESS_PGLZ | BKPIMAGE_COMPRESS_LZ4 | BKPIMAGE_COMPRESS_ZSTD) != 0) {
                    if (info.bimg_info & BKPIMAGE_HAS_HOLE != 0) ptr += SizeOfXLogRecordBlockCompressHeader;
                    return error.CompressedImageUnsupported;
                }
            }
            var locator: RelFileLocator = undefined;
            if (fork_flags & BKPBLOCK_SAME_REL != 0) {
                locator = prev_locator orelse return error.CorruptRecord;
            } else {
                if (ptr + 12 > raw.len) return error.CorruptRecord;
                locator = .{
                    .spc_oid = std.mem.readInt(u32, raw[ptr..][0..4], .little),
                    .db_oid = std.mem.readInt(u32, raw[ptr + 4 ..][0..4], .little),
                    .rel_number = std.mem.readInt(u32, raw[ptr + 8 ..][0..4], .little),
                };
                ptr += 12;
            }
            if (ptr + 4 > raw.len) return error.CorruptRecord;
            const block = std.mem.readInt(u32, raw[ptr..][0..4], .little);
            ptr += 4;
            prev_locator = locator;
            payload_total += info.image_len + info.data_len;
            try blocks.append(allocator, .{
                .id = id,
                .fork = @fromBackingInt(@intCast(fork_flags & BKPBLOCK_FORK_MASK)),
                .locator = locator,
                .block = block,
                .has_image = has_image,
                .will_init = fork_flags & BKPBLOCK_WILL_INIT != 0,
            });
            try infos.append(allocator, info);
        } else {
            return error.CorruptRecord;
        }
    }

    // Payloads: per block, image then data; then main data.
    for (infos.items) |info| {
        var blk = &blocks.items[info.block_index];
        if (blk.has_image) {
            if (ptr + info.image_len > raw.len) return error.CorruptRecord;
            if (info.bimg_info & BKPIMAGE_APPLY != 0) {
                const img = try allocator.alloc(u8, XLOG_BLCKSZ);
                errdefer allocator.free(img);
                @memset(img, 0);
                const hole_len = XLOG_BLCKSZ - info.image_len;
                if (info.bimg_info & BKPIMAGE_HAS_HOLE != 0) {
                    if (info.hole_offset + hole_len > XLOG_BLCKSZ) return error.CorruptRecord;
                    @memcpy(img[0..info.hole_offset], raw[ptr..][0..info.hole_offset]);
                    const rest = info.image_len - info.hole_offset;
                    @memcpy(img[info.hole_offset + hole_len ..][0..rest], raw[ptr + info.hole_offset ..][0..rest]);
                } else {
                    if (info.image_len != XLOG_BLCKSZ) return error.CorruptRecord;
                    @memcpy(img, raw[ptr..][0..XLOG_BLCKSZ]);
                }
                blk.image = img;
            }
            ptr += info.image_len;
        }
        if (ptr + info.data_len > raw.len) return error.CorruptRecord;
        blk.data = raw[ptr..][0..info.data_len];
        ptr += info.data_len;
    }
    if (ptr + main_data_len > raw.len) return error.CorruptRecord;
    const main_data = raw[ptr..][0..main_data_len];

    return .{ .blocks = try blocks.toOwnedSlice(allocator), .main_data = main_data };
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "crc32c known vector" {
    // Standard CRC-32C check value for "123456789".
    try testing.expectEqual(@as(u32, 0xE306_9283), Crc32c.compute("123456789"));
    try testing.expectEqual(@as(u32, 0), Crc32c.compute(""));
}

test "segment file naming" {
    var buf: [24]u8 = undefined;
    // Segment 1 of 16MB segments, timeline 1: PG initdb's first segment.
    try testing.expectEqualStrings("000000010000000000000001", segmentFileName(&buf, 1, 1, DEFAULT_WAL_SEGMENT_SIZE));
    // 16MB segments: 256 per log.
    try testing.expectEqualStrings("000000010000000100000000", segmentFileName(&buf, 1, 256, DEFAULT_WAL_SEGMENT_SIZE));
    const parsed = parseSegmentFileName("00000001000000010000000A", DEFAULT_WAL_SEGMENT_SIZE).?;
    try testing.expectEqual(@as(u64, 266), parsed.segno);
    try testing.expect(parseSegmentFileName("not-a-segment", DEFAULT_WAL_SEGMENT_SIZE) == null);
}

fn testWalDir(tmp: *testing.TmpDir, buf: []u8) ![]const u8 {
    return std.fmt.bufPrint(buf, ".zig-cache/tmp/{s}", .{tmp.sub_path});
}

test "wal insert/read round trip with block ref, image and main data" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [max_path_bytes]u8 = undefined;
    const dir = try testWalDir(&tmp, &path_buf);
    const alloc = testing.allocator;
    const seg_size: u64 = 64 * 1024;

    const writer = try WalWriter.init(alloc, .{
        .wal_dir = dir,
        .seg_size = seg_size,
        .system_identifier = 0x1122_3344_5566_7788,
    });
    defer writer.deinit();
    const start_lsn = writer.insertPosition();
    try testing.expectEqual(seg_size + SizeOfXLogLongPHD, start_lsn);

    // Record 1: main data only.
    var b1 = RecordBuilder.init(alloc, .xact, 0x00);
    defer b1.deinit();
    b1.xid = 100;
    try b1.registerData("commit-ish payload");
    const r1 = try writer.insertReturningStart(&b1);
    try testing.expectEqual(start_lsn, r1.start);

    // Record 2: block ref with FPI (hole) + block data + main data.
    var page: [XLOG_BLCKSZ]u8 = @splat(0);
    std.mem.writeInt(u16, page[12..14], 100, .little); // pd_lower
    std.mem.writeInt(u16, page[14..16], 8000, .little); // pd_upper
    page[24] = 0xAB;
    page[8100] = 0xCD;
    var b2 = RecordBuilder.init(alloc, .heap, 0x00);
    defer b2.deinit();
    b2.xid = 101;
    try b2.registerBuffer(.{
        .id = 0,
        .locator = .{ .spc_oid = 1663, .db_oid = 5, .rel_number = 16384 },
        .fork = .main,
        .block = 7,
        .flags = .{ .force_image = true },
        .page = &page,
        .data = "tuple-data",
    });
    // Second block, same relation: SAME_REL must be used.
    try b2.registerBuffer(.{
        .id = 1,
        .locator = .{ .spc_oid = 1663, .db_oid = 5, .rel_number = 16384 },
        .fork = .main,
        .block = 8,
        .data = "more",
    });
    try b2.registerData("main!");
    const r2 = try writer.insertReturningStart(&b2);
    try writer.flush(r2.end);
    try testing.expect(writer.flushedPosition() >= r2.end);

    var reader = try Reader.init(alloc, dir, seg_size, 1, start_lsn);
    defer reader.deinit();

    var rec1 = (try reader.next()).?;
    defer rec1.deinit(alloc);
    try testing.expectEqual(r1.start, rec1.lsn);
    try testing.expectEqual(RmgrId.xact, rec1.rmid);
    try testing.expectEqual(@as(TransactionId, 100), rec1.xid);
    try testing.expectEqualStrings("commit-ish payload", rec1.main_data);
    try testing.expectEqual(@as(usize, 0), rec1.blocks.len);

    var rec2 = (try reader.next()).?;
    defer rec2.deinit(alloc);
    try testing.expectEqual(r2.start, rec2.lsn);
    try testing.expectEqual(r1.start, rec2.prev);
    try testing.expectEqualStrings("main!", rec2.main_data);
    try testing.expectEqual(@as(usize, 2), rec2.blocks.len);
    try testing.expect(rec2.blocks[0].has_image);
    try testing.expectEqual(@as(BlockNumber, 7), rec2.blocks[0].block);
    try testing.expectEqualStrings("tuple-data", rec2.blocks[0].data);
    const img = rec2.blocks[0].image.?;
    try testing.expectEqual(@as(u8, 0xAB), img[24]);
    try testing.expectEqual(@as(u8, 0xCD), img[8100]);
    try testing.expectEqual(@as(u8, 0), img[4000]); // hole restored zero
    try testing.expectEqual(@as(Oid, 16384), rec2.blocks[1].locator.rel_number);
    try testing.expectEqualStrings("more", rec2.blocks[1].data);

    // Torn/zero tail: clean end.
    try testing.expect((try reader.next()) == null);
    try testing.expectEqual(ReadStatus.end_of_wal, reader.status);
}

test "wal record spanning pages and segment switch" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [max_path_bytes]u8 = undefined;
    const dir = try testWalDir(&tmp, &path_buf);
    const alloc = testing.allocator;
    const seg_size: u64 = 32 * 1024; // 4 pages

    const writer = try WalWriter.init(alloc, .{ .wal_dir = dir, .seg_size = seg_size });
    defer writer.deinit();
    const start_lsn = writer.insertPosition();

    // Big main data: spans multiple pages and crosses into next segment.
    const big = try alloc.alloc(u8, 40_000);
    defer alloc.free(big);
    for (big, 0..) |*b, i| b.* = @truncate(i * 31 + 7);
    var b = RecordBuilder.init(alloc, .heap, 0x40);
    defer b.deinit();
    try b.registerData(big);
    const r = try writer.insertReturningStart(&b);
    try writer.flush(r.end);
    try testing.expect(segmentNumber(r.end, seg_size) > segmentNumber(r.start, seg_size));

    var reader = try Reader.init(alloc, dir, seg_size, 1, start_lsn);
    defer reader.deinit();
    var rec = (try reader.next()).?;
    defer rec.deinit(alloc);
    try testing.expectEqualSlices(u8, big, rec.main_data);
    try testing.expect((try reader.next()) == null);
    try testing.expectEqual(ReadStatus.end_of_wal, reader.status);

    // Segment truncation removes segments before the redo segment.
    const removed = try writer.truncateSegmentsBefore(r.end);
    try testing.expect(removed >= 1);
}

test "wal CRC corruption is detected" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [max_path_bytes]u8 = undefined;
    const dir = try testWalDir(&tmp, &path_buf);
    const alloc = testing.allocator;
    const seg_size: u64 = 64 * 1024;

    const writer = try WalWriter.init(alloc, .{ .wal_dir = dir, .seg_size = seg_size });
    const start_lsn = writer.insertPosition();
    var b = RecordBuilder.init(alloc, .xact, 0x00);
    defer b.deinit();
    try b.registerData("payload to corrupt");
    const r = try writer.insertReturningStart(&b);
    try writer.flush(r.end);
    writer.deinit();

    // Flip a payload byte in the segment file.
    var name_buf: [24]u8 = undefined;
    const name = segmentFileName(&name_buf, 1, segmentNumber(start_lsn, seg_size), seg_size);
    var file_path_buf: [max_path_bytes]u8 = undefined;
    const file_path = try std.fmt.bufPrint(&file_path_buf, "{s}/{s}", .{ dir, name });
    const file = try openPath(file_path, .{ .ACCMODE = .RDWR });
    defer closeFd(file);
    const off = segmentOffset(start_lsn, seg_size) + SizeOfXLogRecord + 4;
    var byte: [1]u8 = undefined;
    _ = try preadAll(file, &byte, off);
    byte[0] ^= 0xFF;
    try pwriteAll(file, &byte, off);

    var reader = try Reader.init(alloc, dir, seg_size, 1, start_lsn);
    defer reader.deinit();
    try testing.expect((try reader.next()) == null);
    try testing.expectEqual(ReadStatus.corrupt, reader.status);
    try testing.expectEqualStrings("record CRC mismatch", reader.corrupt_reason);
}

test "wal group commit: concurrent flush waiters" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [max_path_bytes]u8 = undefined;
    const dir = try testWalDir(&tmp, &path_buf);
    const alloc = testing.allocator;
    const seg_size: u64 = 64 * 1024;

    const writer = try WalWriter.init(alloc, .{ .wal_dir = dir, .seg_size = seg_size });
    defer writer.deinit();

    const Worker = struct {
        fn run(w: *WalWriter, id: u32) void {
            var b = RecordBuilder.init(std.heap.page_allocator, .xact, 0x00);
            defer b.deinit();
            b.xid = 1000 + id;
            b.registerData("concurrent") catch return;
            const end = w.insert(&b) catch return;
            w.flush(end) catch return;
        }
    };
    var threads: [8]std.Thread = undefined;
    for (&threads, 0..) |*t, i| {
        t.* = try std.Thread.spawn(.{}, Worker.run, .{ writer, @as(u32, @intCast(i)) });
    }
    for (&threads) |*t| t.join();
    try testing.expect(writer.flushedPosition() >= writer.insertPosition());
}
