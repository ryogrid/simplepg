// control.zig — pg_control file format, read/write with CRC.
// Port of the format defined in PostgreSQL's
// src/include/catalog/pg_control.h (verified against REL_19_0) and the
// read/write discipline of src/backend/access/transam/xlog.c
// (ReadControlFile / UpdateControlFile): the file is PG_CONTROL_FILE_SIZE
// bytes, the active struct must stay within one disk sector for atomic
// updates, and the CRC (CRC-32C over everything before the crc field)
// is stored last.
//
// Field names follow the C struct (blcksz, xlog_blcksz, xlog_seg_size,
// data_checksum_version, ...). Values simplepg does not use yet
// (mock_authentication_nonce, commit-ts XIDs, multixact counters) are
// kept in the layout so the file stays byte-compatible in shape.

const std = @import("std");
const xlog = @import("xlog.zig");

const Allocator = std.mem.Allocator;

/// PG_CONTROL_VERSION in PostgreSQL 19.0.
pub const PG_CONTROL_VERSION: u32 = 1905;
pub const PG_CONTROL_FILE_SIZE: usize = 8192;
pub const PG_CONTROL_MAX_SAFE_SIZE: usize = 512;
pub const MOCK_AUTH_NONCE_LEN: usize = 32;
pub const FLOATFORMAT_VALUE: f64 = 1234567.0;

/// DBState (pg_control.h).
pub const DBState = enum(i32) {
    startup = 0, // DB_STARTUP
    shutdowned = 1, // DB_SHUTDOWNED
    shutdowned_in_recovery = 2, // DB_SHUTDOWNED_IN_RECOVERY
    shutdowning = 3, // DB_SHUTDOWNING
    in_crash_recovery = 4, // DB_IN_CRASH_RECOVERY
    in_archive_recovery = 5, // DB_IN_ARCHIVE_RECOVERY
    in_production = 6, // DB_IN_PRODUCTION
    _,
};

/// wal_level values (xlog.h WalLevel).
pub const WalLevel = enum(i32) {
    minimal = 0,
    replica = 1,
    logical = 2,
};

/// FullTransactionId: 64-bit, epoch in high 32 bits (transam.h).
pub const FullTransactionId = extern struct {
    value: u64,

    pub fn fromXid(x: xlog.TransactionId) FullTransactionId {
        return .{ .value = x };
    }
    pub fn xid(self: FullTransactionId) xlog.TransactionId {
        return @truncate(self.value);
    }
};

/// CheckPoint: body of checkpoint WAL records and mirrored in
/// pg_control as checkPointCopy. Layout copied exactly from
/// pg_control.h (REL_19_0).
pub const CheckPoint = extern struct {
    redo: xlog.XLogRecPtr,
    this_timeline_id: xlog.TimeLineID,
    prev_timeline_id: xlog.TimeLineID,
    full_page_writes: bool,
    _pad0: [3]u8 = .{ 0, 0, 0 },
    wal_level: i32,
    logical_decoding_enabled: bool,
    _pad1: [7]u8 = @splat(0),
    next_xid: FullTransactionId,
    next_oid: xlog.Oid,
    next_multi: u32,
    next_multi_offset: u32,
    oldest_xid: xlog.TransactionId,
    oldest_xid_db: xlog.Oid,
    oldest_multi: u32,
    oldest_multi_db: xlog.Oid,
    time: i64, // pg_time_t
    oldest_commit_ts_xid: xlog.TransactionId,
    newest_commit_ts_xid: xlog.TransactionId,
    oldest_active_xid: xlog.TransactionId,
    _pad2: u32 = 0,
};

/// ControlFileData, layout copied exactly from pg_control.h (REL_19_0).
/// bool fields are 1 byte in C; explicit padding keeps offsets honest.
pub const ControlFileData = extern struct {
    system_identifier: u64,
    pg_control_version: u32,
    catalog_version_no: u32,

    state: DBState,
    _pad0: u32 = 0,
    time: i64,
    check_point: xlog.XLogRecPtr,
    check_point_copy: CheckPoint,
    unlogged_lsn: xlog.XLogRecPtr,

    min_recovery_point: xlog.XLogRecPtr,
    min_recovery_point_tli: xlog.TimeLineID,
    _pad1: u32 = 0,
    backup_start_point: xlog.XLogRecPtr,
    backup_end_point: xlog.XLogRecPtr,
    backup_end_required: bool,
    _pad2: [3]u8 = .{ 0, 0, 0 },

    wal_level: i32,
    wal_log_hints: bool,
    _pad3: [3]u8 = .{ 0, 0, 0 },
    max_connections: i32,
    max_worker_processes: i32,
    max_wal_senders: i32,
    max_prepared_xacts: i32,
    max_locks_per_xact: i32,
    track_commit_timestamp: bool,
    _pad4: [3]u8 = .{ 0, 0, 0 },

    max_align: u32,
    _pad5: u32 = 0,
    float_format: f64,

    blcksz: u32,
    relseg_size: u32,
    slru_pages_per_segment: u32,
    xlog_blcksz: u32,
    xlog_seg_size: u32,
    name_data_len: u32,
    index_max_keys: u32,
    toast_max_chunk_size: u32,
    loblksize: u32,

    float8_by_val: bool,
    _pad6: [3]u8 = .{ 0, 0, 0 },
    data_checksum_version_init: u32,
    data_checksum_version: u32,
    default_char_signedness: bool,
    _pad7: [3]u8 = .{ 0, 0, 0 },
    mock_authentication_nonce: [MOCK_AUTH_NONCE_LEN]u8,

    /// CRC of all above; MUST BE LAST.
    crc: u32,
    _pad8: u32 = 0,
};

comptime {
    std.debug.assert(@offsetOf(ControlFileData, "pg_control_version") == 8);
    std.debug.assert(@sizeOf(ControlFileData) <= PG_CONTROL_MAX_SAFE_SIZE);
    std.debug.assert(@sizeOf(ControlFileData) <= PG_CONTROL_FILE_SIZE);
    // CheckPoint: redo(8) tli(4+4) fpw(1+3) wal_level(4) lde(1+7)
    // nextXid(8) then 4-byte fields... time is 8-aligned.
    std.debug.assert(@offsetOf(CheckPoint, "next_xid") == 32);
    std.debug.assert(@offsetOf(CheckPoint, "time") % 8 == 0);
}

pub const ControlError = error{
    ControlFileMissing,
    ControlFileTooShort,
    ControlFileBadCrc,
    ControlFileBadVersion,
    ControlFileIncompatible,
};

/// CRC over the struct bytes before the crc field, pg_crc32c rules
/// (UpdateControlFile: INIT/COMP over offsetof(crc)/FIN).
pub fn computeCrc(data: *const ControlFileData) u32 {
    const bytes = std.mem.asBytes(data);
    return xlog.Crc32c.compute(bytes[0..@offsetOf(ControlFileData, "crc")]);
}

pub fn stampCrc(data: *ControlFileData) void {
    data.crc = computeCrc(data);
}

/// Defaults for a fresh cluster (initdb equivalent values; coordinator
/// fills system_identifier, catalog_version_no, checkpoint fields).
pub fn defaultControlFile(system_identifier: u64, catalog_version_no: u32) ControlFileData {
    var data = std.mem.zeroes(ControlFileData);
    data.system_identifier = system_identifier;
    data.pg_control_version = PG_CONTROL_VERSION;
    data.catalog_version_no = catalog_version_no;
    data.state = .shutdowned;
    data.wal_level = @backingInt(WalLevel.minimal);
    data.max_connections = 100;
    data.max_worker_processes = 8;
    data.max_wal_senders = 0;
    data.max_prepared_xacts = 0;
    data.max_locks_per_xact = 64;
    data.max_align = 8;
    data.float_format = FLOATFORMAT_VALUE;
    data.blcksz = 8192;
    data.relseg_size = 131072; // 1GB / 8KB
    data.slru_pages_per_segment = 32;
    data.xlog_blcksz = xlog.XLOG_BLCKSZ;
    data.xlog_seg_size = @intCast(xlog.DEFAULT_WAL_SEGMENT_SIZE);
    data.name_data_len = 64;
    data.index_max_keys = 32;
    data.toast_max_chunk_size = 2032;
    data.loblksize = 2048;
    data.float8_by_val = true;
    data.data_checksum_version_init = 0;
    data.data_checksum_version = 0;
    data.default_char_signedness = true;
    data.check_point_copy.this_timeline_id = 1;
    data.check_point_copy.prev_timeline_id = 1;
    data.check_point_copy.full_page_writes = true;
    data.check_point_copy.wal_level = @backingInt(WalLevel.minimal);
    return data;
}

fn controlPath(buf: []u8, data_dir: []const u8) ![]const u8 {
    return std.fmt.bufPrint(buf, "{s}/global/pg_control", .{data_dir});
}

/// ReadControlFile: read, check size, CRC, version and the hardware /
/// build compatibility fields. Returns the struct by value.
pub fn readControlFile(data_dir: []const u8) !ControlFileData {
    var path_buf: [xlog.max_path_bytes]u8 = undefined;
    const path = try controlPath(&path_buf, data_dir);
    const file = xlog.openPath(path, .{ .ACCMODE = .RDONLY }) catch |err| switch (err) {
        error.FileNotFound => return ControlError.ControlFileMissing,
        else => return err,
    };
    defer xlog.closeFd(file);
    var buf: [PG_CONTROL_FILE_SIZE]u8 = undefined;
    const n = try xlog.preadAll(file, &buf, 0);
    if (n < @sizeOf(ControlFileData)) return ControlError.ControlFileTooShort;
    const data = std.mem.bytesAsValue(ControlFileData, buf[0..@sizeOf(ControlFileData)]).*;
    // Version check before CRC, as PostgreSQL does, so an incompatible
    // file gets a version error rather than a CRC error.
    if (data.pg_control_version != PG_CONTROL_VERSION)
        return ControlError.ControlFileBadVersion;
    if (computeCrc(&data) != data.crc)
        return ControlError.ControlFileBadCrc;
    if (data.max_align != 8 or data.float_format != FLOATFORMAT_VALUE or
        data.blcksz != 8192 or data.xlog_blcksz != xlog.XLOG_BLCKSZ)
        return ControlError.ControlFileIncompatible;
    return data;
}

/// UpdateControlFile: stamp time + CRC, write the full 8 KiB file,
/// fsync file and containing directory.
pub fn writeControlFile(data_dir: []const u8, data: *ControlFileData) !void {
    data.time = xlog.nowSeconds();
    stampCrc(data);
    var dir_buf: [xlog.max_path_bytes]u8 = undefined;
    const global_dir = try std.fmt.bufPrint(&dir_buf, "{s}/global", .{data_dir});
    try xlog.makePath(global_dir);
    var path_buf: [xlog.max_path_bytes]u8 = undefined;
    const path = try controlPath(&path_buf, data_dir);
    const file = try xlog.openPath(path, .{ .ACCMODE = .RDWR, .CREAT = true });
    defer xlog.closeFd(file);
    var buf: [PG_CONTROL_FILE_SIZE]u8 = @splat(0);
    @memcpy(buf[0..@sizeOf(ControlFileData)], std.mem.asBytes(data));
    try xlog.pwriteAll(file, &buf, 0);
    _ = std.os.linux.fsync(file);
    // fsync the directory so the file creation itself is durable.
    xlog.fsyncDir(global_dir) catch return error.ControlDirSyncFailed;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "pg_control round trip" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [xlog.max_path_bytes]u8 = undefined;
    const dir = try std.fmt.bufPrint(&path_buf, ".zig-cache/tmp/{s}", .{tmp.sub_path});

    var data = defaultControlFile(0xDEAD_BEEF_1234_5678, 2026121801);
    data.state = .in_production;
    data.check_point = 0x1_0000_0028;
    data.check_point_copy.redo = 0x1_0000_0028;
    data.check_point_copy.next_xid = FullTransactionId.fromXid(12345);
    data.check_point_copy.next_oid = 20000;
    data.data_checksum_version = 1;
    try writeControlFile(dir, &data);

    // Physical size is PG_CONTROL_FILE_SIZE.
    {
        var ctl_buf: [xlog.max_path_bytes]u8 = undefined;
        const ctl_path = try std.fmt.bufPrint(&ctl_buf, "{s}/global/pg_control", .{dir});
        const ctl_fd = try xlog.openPath(ctl_path, .{ .ACCMODE = .RDONLY });
        defer xlog.closeFd(ctl_fd);
        try testing.expectEqual(@as(u64, PG_CONTROL_FILE_SIZE), try xlog.fileSize(ctl_fd));
    }

    const back = try readControlFile(dir);
    try testing.expectEqual(@as(u64, 0xDEAD_BEEF_1234_5678), back.system_identifier);
    try testing.expectEqual(PG_CONTROL_VERSION, back.pg_control_version);
    try testing.expectEqual(@as(u32, 2026121801), back.catalog_version_no);
    try testing.expectEqual(DBState.in_production, back.state);
    try testing.expectEqual(@as(xlog.XLogRecPtr, 0x1_0000_0028), back.check_point);
    try testing.expectEqual(@as(xlog.XLogRecPtr, 0x1_0000_0028), back.check_point_copy.redo);
    try testing.expectEqual(@as(xlog.TransactionId, 12345), back.check_point_copy.next_xid.xid());
    try testing.expectEqual(@as(u32, 8192), back.blcksz);
    try testing.expectEqual(@as(u32, xlog.XLOG_BLCKSZ), back.xlog_blcksz);
    try testing.expectEqual(@as(u32, @intCast(xlog.DEFAULT_WAL_SEGMENT_SIZE)), back.xlog_seg_size);
    try testing.expectEqual(@as(u32, 1), back.data_checksum_version);
    try testing.expectEqual(back.crc, computeCrc(&back));
}

test "pg_control CRC corruption and version mismatch are detected" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [xlog.max_path_bytes]u8 = undefined;
    const dir = try std.fmt.bufPrint(&path_buf, ".zig-cache/tmp/{s}", .{tmp.sub_path});

    var data = defaultControlFile(42, 1);
    try writeControlFile(dir, &data);

    // Corrupt a byte inside the CRC-covered region.
    {
        var ctl_buf: [xlog.max_path_bytes]u8 = undefined;
        const ctl_path = try std.fmt.bufPrint(&ctl_buf, "{s}/global/pg_control", .{dir});
        const file = try xlog.openPath(ctl_path, .{ .ACCMODE = .RDWR });
        defer xlog.closeFd(file);
        try xlog.pwriteAll(file, &[_]u8{0xFF}, 100);
    }
    try testing.expectError(ControlError.ControlFileBadCrc, readControlFile(dir));

    // Wrong version (with CRC restamped so only version is wrong).
    data.pg_control_version = PG_CONTROL_VERSION - 1;
    try writeControlFile(dir, &data);
    try testing.expectError(ControlError.ControlFileBadVersion, readControlFile(dir));

    // Missing file.
    var tmp2 = testing.tmpDir(.{});
    defer tmp2.cleanup();
    var path_buf2: [xlog.max_path_bytes]u8 = undefined;
    const dir2 = try std.fmt.bufPrint(&path_buf2, ".zig-cache/tmp/{s}", .{tmp2.sub_path});
    try testing.expectError(ControlError.ControlFileMissing, readControlFile(dir2));
}
