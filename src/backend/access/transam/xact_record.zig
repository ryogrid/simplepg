//! Commit/abort WAL record payload encoding for simplepg.
//!
//! Port of the record layouts in PostgreSQL's
//! `src/include/access/xact.h` (REL_19_0), emitted under RM_XACT_ID=1
//! (rmgrlist.h). Info codes (xact.h):
//!
//!   XLOG_XACT_COMMIT          0x00
//!   XLOG_XACT_ABORT           0x20
//!   XLOG_XACT_COMMIT_PREPARED 0x30  (not emitted; no 2PC)
//!   XLOG_XACT_ABORT_PREPARED  0x40  (not emitted; no 2PC)
//!   XLOG_XACT_ASSIGNMENT      0x50
//!   XLOG_XACT_OPMASK          0x70
//!   XLOG_XACT_HAS_INFO        0x80  (xl_xact_xinfo present)
//!
//! Payload layout for commit/abort:
//!   xl_xact_commit / xl_xact_abort { TimestampTz xact_time }  (8 bytes;
//!     TimestampTz is int64 microseconds since 2000-01-01 00:00 UTC)
//!   [xl_xact_xinfo { uint32 xinfo }]            if XLOG_XACT_HAS_INFO
//!   [xl_xact_dbinfo { Oid dbId; Oid tsId }]     if XINFO_HAS_DBINFO
//!   [xl_xact_subxacts { int32 nsubxacts; TransactionId subxacts[] }]
//!   [xl_xact_relfilelocators { int32 nrels; RelFileLocator[] }]
//!       RelFileLocator { Oid spcOid; Oid dbOid; RelFileNumber relNumber }
//!       (12 bytes each)
//!   [xl_xact_stats_items ...]                   if HAS_DROPPED_STATS
//!   [xl_xact_invals { int32 nmsgs; SharedInvalidationMessage[] }]
//!       (commit only; 16 bytes per message: int8 id + padding +
//!        union of {Oid dbId; Oid relId} / {Oid hashValue; Oid dbId} /
//!        {Oid relId; Oid dbId} — see sinval.h)
//!   [xl_xact_twophase ...]                      if HAS_TWOPHASE (unused)
//!   [gid string]                                if HAS_GID (unused)
//!   [xl_xact_origin, unaligned]                 if HAS_ORIGIN (unused)
//!
//! xinfo flag bits (xact.h XACT_XINFO_*): HAS_DBINFO 1<<0,
//! HAS_SUBXACTS 1<<1, HAS_RELFILELOCATORS 1<<2, HAS_INVALS 1<<3,
//! HAS_TWOPHASE 1<<4, HAS_ORIGIN 1<<5, HAS_AE_LOCKS 1<<6,
//! HAS_GID 1<<7, HAS_DROPPED_STATS 1<<8; completion flags in the top
//! bits: APPLY_FEEDBACK 1<<29, UPDATE_RELCACHE_FILE 1<<30,
//! FORCE_SYNC_COMMIT 1<<31.
//!
//! This module only encodes/decodes payloads and defines the callback
//! interface the transaction manager uses to hand records to the WAL
//! module (xlog.zig, written in parallel); it does not import it.
//!
//! Run `zig test xact_record.zig`.

const std = @import("std");
const xid_mod = @import("xid.zig");
const assert = std.debug.assert;

pub const TransactionId = xid_mod.TransactionId;
pub const Oid = u32;
/// TimestampTz: int64 microseconds since 2000-01-01 00:00:00 UTC.
pub const TimestampTz = i64;

pub const RM_XACT_ID: u8 = 1;

pub const XLOG_XACT_COMMIT: u8 = 0x00;
pub const XLOG_XACT_ABORT: u8 = 0x20;
pub const XLOG_XACT_COMMIT_PREPARED: u8 = 0x30;
pub const XLOG_XACT_ABORT_PREPARED: u8 = 0x40;
pub const XLOG_XACT_ASSIGNMENT: u8 = 0x50;
pub const XLOG_XACT_OPMASK: u8 = 0x70;
pub const XLOG_XACT_HAS_INFO: u8 = 0x80;

pub const Xinfo = packed struct(u32) {
    has_dbinfo: bool = false, // 1<<0
    has_subxacts: bool = false, // 1<<1
    has_relfilelocators: bool = false, // 1<<2
    has_invals: bool = false, // 1<<3
    has_twophase: bool = false, // 1<<4
    has_origin: bool = false, // 1<<5
    has_ae_locks: bool = false, // 1<<6
    has_gid: bool = false, // 1<<7
    has_dropped_stats: bool = false, // 1<<8
    _pad: u20 = 0,
    completion_apply_feedback: bool = false, // 1<<29
    completion_update_relcache_file: bool = false, // 1<<30
    completion_force_sync_commit: bool = false, // 1<<31

    pub fn isEmpty(self: Xinfo) bool {
        return @as(u32, @bitCast(self)) == 0;
    }
};

/// xl_xact_dbinfo
pub const XlXactDbInfo = extern struct {
    db_id: Oid,
    ts_id: Oid,
};

/// RelFileLocator (relfilelocator.h): spcOid, dbOid, relNumber.
pub const RelFileLocator = extern struct {
    spc_oid: Oid,
    db_oid: Oid,
    rel_number: u32, // RelFileNumber
};

/// SharedInvalidationMessage (sinval.h): int8 id, then a union whose
/// largest arm is two Oids; total 16 bytes with alignment padding.
pub const SharedInvalidationMessage = extern struct {
    id: i8,
    _pad: [3]u8 = .{ 0, 0, 0 },
    /// Union payload: interpretation depends on id
    /// (SHAREDINVALCATALOG_ID etc.). Kept as two Oid words:
    /// catalog: {dbId, catId} layout per sinval.h is
    /// { Oid dbId; Oid relId } for relcache, { Oid hashValue;
    /// Oid dbId } for relcache-by-hash... exact arm selected by id.
    a: Oid,
    b: Oid,
    _pad2: u32 = 0,
};

/// What a commit/abort record carries in simplepg. Subxacts are always
/// empty (no savepoints) but the field exists so the encoder matches
/// the format; dropped-stats/twophase/gid/origin are never emitted.
pub const XactCompletion = struct {
    xact_time: TimestampTz,
    db_info: ?XlXactDbInfo = null,
    subxacts: []const TransactionId = &.{},
    relfilelocators: []const RelFileLocator = &.{},
    invals: []const SharedInvalidationMessage = &.{}, // commit only
    force_sync_commit: bool = false,
    update_relcache_file: bool = false,

    pub fn xinfo(self: *const XactCompletion) Xinfo {
        return .{
            .has_dbinfo = self.db_info != null,
            .has_subxacts = self.subxacts.len > 0,
            .has_relfilelocators = self.relfilelocators.len > 0,
            .has_invals = self.invals.len > 0,
            .completion_force_sync_commit = self.force_sync_commit,
            .completion_update_relcache_file = self.update_relcache_file,
        };
    }
};

pub const EncodedRecord = struct {
    /// xl_info byte for the WAL record header.
    info: u8,
    /// Main data payload (owned by caller).
    payload: []u8,

    pub fn deinit(self: *EncodedRecord, alloc: std.mem.Allocator) void {
        alloc.free(self.payload);
    }
};

fn encode(alloc: std.mem.Allocator, base_info: u8, c: *const XactCompletion) !EncodedRecord {
    const info_flags = c.xinfo();
    const has_info = !info_flags.isEmpty();

    var size: usize = 8; // xl_xact_commit/abort xact_time
    if (has_info) size += 4; // xl_xact_xinfo
    if (c.db_info != null) size += @sizeOf(XlXactDbInfo);
    if (c.subxacts.len > 0) size += 4 + 4 * c.subxacts.len;
    if (c.relfilelocators.len > 0) size += 4 + @sizeOf(RelFileLocator) * c.relfilelocators.len;
    if (c.invals.len > 0) size += 4 + @sizeOf(SharedInvalidationMessage) * c.invals.len;

    const buf = try alloc.alloc(u8, size);
    errdefer alloc.free(buf);
    var pos: usize = 0;
    const put = struct {
        fn put(buf_: []u8, pos_: *usize, bytes: []const u8) void {
            @memcpy(buf_[pos_.*..][0..bytes.len], bytes);
            pos_.* += bytes.len;
        }
        fn putInt(buf_: []u8, pos_: *usize, comptime T: type, v: T) void {
            std.mem.writeInt(T, buf_[pos_.*..][0..@sizeOf(T)], v, .little);
            pos_.* += @sizeOf(T);
        }
    };

    put.putInt(buf, &pos, i64, c.xact_time);
    if (has_info) put.putInt(buf, &pos, u32, @bitCast(info_flags));
    if (c.db_info) |db| {
        put.putInt(buf, &pos, u32, db.db_id);
        put.putInt(buf, &pos, u32, db.ts_id);
    }
    if (c.subxacts.len > 0) {
        put.putInt(buf, &pos, i32, @intCast(c.subxacts.len));
        for (c.subxacts) |s| put.putInt(buf, &pos, u32, s);
    }
    if (c.relfilelocators.len > 0) {
        put.putInt(buf, &pos, i32, @intCast(c.relfilelocators.len));
        for (c.relfilelocators) |r| {
            put.putInt(buf, &pos, u32, r.spc_oid);
            put.putInt(buf, &pos, u32, r.db_oid);
            put.putInt(buf, &pos, u32, r.rel_number);
        }
    }
    if (c.invals.len > 0) {
        put.putInt(buf, &pos, i32, @intCast(c.invals.len));
        for (c.invals) |m| put.put(buf, &pos, std.mem.asBytes(&m));
    }
    assert(pos == size);

    return .{
        .info = base_info | (if (has_info) XLOG_XACT_HAS_INFO else 0),
        .payload = buf,
    };
}

pub fn encodeCommit(alloc: std.mem.Allocator, c: *const XactCompletion) !EncodedRecord {
    return encode(alloc, XLOG_XACT_COMMIT, c);
}

pub fn encodeAbort(alloc: std.mem.Allocator, c: *const XactCompletion) !EncodedRecord {
    assert(c.invals.len == 0); // no invalidation messages on abort
    return encode(alloc, XLOG_XACT_ABORT, c);
}

/// xl_xact_assignment { TransactionId xtop; int nsubxacts;
/// TransactionId xsub[] } — logged when an XID crosses a CLOG page
/// boundary so recovery zeroes the new page.
pub fn encodeAssignment(
    alloc: std.mem.Allocator,
    xtop: TransactionId,
    subxacts: []const TransactionId,
) !EncodedRecord {
    const buf = try alloc.alloc(u8, 8 + 4 * subxacts.len);
    std.mem.writeInt(u32, buf[0..4], xtop, .little);
    std.mem.writeInt(i32, buf[4..8], @intCast(subxacts.len), .little);
    for (subxacts, 0..) |s, i|
        std.mem.writeInt(u32, buf[8 + 4 * i ..][0..4], s, .little);
    return .{ .info = XLOG_XACT_ASSIGNMENT, .payload = buf };
}

// ---------------------------------------------------------------------------
// Decoding (redo path)
// ---------------------------------------------------------------------------

pub const DecodedCompletion = struct {
    xact_time: TimestampTz,
    xinfo: Xinfo = .{},
    db_info: ?XlXactDbInfo = null,
    subxacts: []const TransactionId = &.{},
    relfilelocators: []const RelFileLocator = &.{},
    invals: []const SharedInvalidationMessage = &.{},

    pub fn deinit(self: *const DecodedCompletion, alloc: std.mem.Allocator) void {
        alloc.free(self.subxacts);
        alloc.free(self.relfilelocators);
        alloc.free(self.invals);
    }
};

pub const DecodeError = error{ TruncatedRecord, OutOfMemory };

/// Decode a commit/abort payload. Section slices are copies made
/// with `alloc` (free with DecodedCompletion.deinit): the payload
/// inside a WAL record is not suitably aligned for direct casts
/// (main data follows a 2-byte DATA_SHORT header), so borrowing
/// slices would be unaligned. Unknown xinfo sections
/// (twophase/gid/origin/dropped-stats) stop decoding of later
/// sections, matching PostgreSQL redo tolerance: simplepg never
/// emits them.
pub fn decodeCompletion(alloc: std.mem.Allocator, info: u8, payload: []const u8) DecodeError!DecodedCompletion {
    if (payload.len < 8) return DecodeError.TruncatedRecord;
    var out = DecodedCompletion{
        .xact_time = std.mem.readInt(i64, payload[0..8], .little),
    };
    if (info & XLOG_XACT_HAS_INFO == 0) return out;
    var pos: usize = 8;
    if (payload.len < pos + 4) return DecodeError.TruncatedRecord;
    out.xinfo = @bitCast(std.mem.readInt(u32, payload[pos..][0..4], .little));
    pos += 4;

    if (out.xinfo.has_dbinfo) {
        if (payload.len < pos + 8) return DecodeError.TruncatedRecord;
        out.db_info = .{
            .db_id = std.mem.readInt(u32, payload[pos..][0..4], .little),
            .ts_id = std.mem.readInt(u32, payload[pos + 4 ..][0..4], .little),
        };
        pos += 8;
    }
    if (out.xinfo.has_subxacts) {
        if (payload.len < pos + 4) return DecodeError.TruncatedRecord;
        const n: usize = @intCast(std.mem.readInt(i32, payload[pos..][0..4], .little));
        pos += 4;
        if (payload.len < pos + 4 * n) return DecodeError.TruncatedRecord;
        const subs = try alloc.alloc(TransactionId, n);
        @memcpy(std.mem.sliceAsBytes(subs), payload[pos..][0 .. 4 * n]);
        out.subxacts = subs;
        pos += 4 * n;
    }
    if (out.xinfo.has_relfilelocators) {
        if (payload.len < pos + 4) return DecodeError.TruncatedRecord;
        const n: usize = @intCast(std.mem.readInt(i32, payload[pos..][0..4], .little));
        pos += 4;
        const bytes = @sizeOf(RelFileLocator) * n;
        if (payload.len < pos + bytes) return DecodeError.TruncatedRecord;
        const locs = try alloc.alloc(RelFileLocator, n);
        @memcpy(std.mem.sliceAsBytes(locs), payload[pos..][0..bytes]);
        out.relfilelocators = locs;
        pos += bytes;
    }
    if (out.xinfo.has_dropped_stats) {
        // xl_xact_stats_items precedes invals; not emitted by simplepg.
        // Bail out rather than guess: caller treats as end of record.
        return out;
    }
    if (out.xinfo.has_invals) {
        if (payload.len < pos + 4) return DecodeError.TruncatedRecord;
        const n: usize = @intCast(std.mem.readInt(i32, payload[pos..][0..4], .little));
        pos += 4;
        const bytes = @sizeOf(SharedInvalidationMessage) * n;
        if (payload.len < pos + bytes) return DecodeError.TruncatedRecord;
        const msgs = try alloc.alloc(SharedInvalidationMessage, n);
        @memcpy(std.mem.sliceAsBytes(msgs), payload[pos..][0..bytes]);
        out.invals = msgs;
        pos += bytes;
    }
    return out;
}

// ---------------------------------------------------------------------------
// WAL callback interface
// ---------------------------------------------------------------------------

/// The transaction manager hands encoded records to the WAL layer
/// through this sink; the integration layer binds it to xlog.zig's
/// insert API. Returns the record end LSN.
pub const WalSink = struct {
    ctx: ?*anyopaque = null,
    insert: *const fn (
        ctx: ?*anyopaque,
        rmgr_id: u8,
        info: u8,
        payload: []const u8,
    ) anyerror!u64,

    pub fn emitCommit(self: WalSink, alloc: std.mem.Allocator, c: *const XactCompletion) !u64 {
        var rec = try encodeCommit(alloc, c);
        defer rec.deinit(alloc);
        return self.insert(self.ctx, RM_XACT_ID, rec.info, rec.payload);
    }
    pub fn emitAbort(self: WalSink, alloc: std.mem.Allocator, c: *const XactCompletion) !u64 {
        var rec = try encodeAbort(alloc, c);
        defer rec.deinit(alloc);
        return self.insert(self.ctx, RM_XACT_ID, rec.info, rec.payload);
    }
    pub fn emitAssignment(self: WalSink, alloc: std.mem.Allocator, xtop: TransactionId) !u64 {
        var rec = try encodeAssignment(alloc, xtop, &.{});
        defer rec.deinit(alloc);
        return self.insert(self.ctx, RM_XACT_ID, rec.info, rec.payload);
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "struct sizes match PostgreSQL layout" {
    try testing.expectEqual(@as(usize, 8), @sizeOf(XlXactDbInfo));
    try testing.expectEqual(@as(usize, 12), @sizeOf(RelFileLocator));
    try testing.expectEqual(@as(usize, 16), @sizeOf(SharedInvalidationMessage));
    try testing.expectEqual(@as(usize, 4), @sizeOf(Xinfo));
    // Flag bit positions.
    const x = Xinfo{ .has_dbinfo = true, .completion_force_sync_commit = true };
    try testing.expectEqual(@as(u32, (1 << 0) | (1 << 31)), @as(u32, @bitCast(x)));
}

test "minimal commit record is just xact_time, no HAS_INFO" {
    const alloc = testing.allocator;
    var rec = try encodeCommit(alloc, &.{ .xact_time = 123_456_789 });
    defer rec.deinit(alloc);
    try testing.expectEqual(XLOG_XACT_COMMIT, rec.info);
    try testing.expectEqual(@as(usize, 8), rec.payload.len);
    const dec = try decodeCompletion(alloc, rec.info, rec.payload);
    defer dec.deinit(alloc);
    try testing.expectEqual(@as(TimestampTz, 123_456_789), dec.xact_time);
    try testing.expect(dec.xinfo.isEmpty());
}

test "commit record with dbinfo, relfilelocators, invals round-trips" {
    const alloc = testing.allocator;
    const rels = [_]RelFileLocator{
        .{ .spc_oid = 1663, .db_oid = 16384, .rel_number = 16400 },
        .{ .spc_oid = 1663, .db_oid = 16384, .rel_number = 16401 },
    };
    const invals = [_]SharedInvalidationMessage{
        .{ .id = 1, .a = 16384, .b = 1259 },
    };
    var rec = try encodeCommit(alloc, &.{
        .xact_time = -42,
        .db_info = .{ .db_id = 16384, .ts_id = 1663 },
        .relfilelocators = &rels,
        .invals = &invals,
        .force_sync_commit = true,
    });
    defer rec.deinit(alloc);
    try testing.expectEqual(XLOG_XACT_COMMIT | XLOG_XACT_HAS_INFO, rec.info);
    // 8 time + 4 xinfo + 8 dbinfo + (4+24) rels + (4+16) invals = 68
    try testing.expectEqual(@as(usize, 68), rec.payload.len);
    const xinfo_bits = std.mem.readInt(u32, rec.payload[8..12], .little);
    try testing.expectEqual(
        @as(u32, (1 << 0) | (1 << 2) | (1 << 3) | (1 << 31)),
        xinfo_bits,
    );

    const dec = try decodeCompletion(alloc, rec.info, rec.payload);
    defer dec.deinit(alloc);
    try testing.expectEqual(@as(TimestampTz, -42), dec.xact_time);
    try testing.expectEqual(@as(Oid, 16384), dec.db_info.?.db_id);
    try testing.expectEqual(@as(usize, 2), dec.relfilelocators.len);
    try testing.expectEqual(@as(u32, 16401), dec.relfilelocators[1].rel_number);
    try testing.expectEqual(@as(usize, 1), dec.invals.len);
    try testing.expectEqual(@as(i8, 1), dec.invals[0].id);
    try testing.expect(dec.xinfo.completion_force_sync_commit);
}

test "abort record info code and assignment record" {
    const alloc = testing.allocator;
    var rec = try encodeAbort(alloc, &.{ .xact_time = 7, .db_info = .{ .db_id = 5, .ts_id = 1663 } });
    defer rec.deinit(alloc);
    try testing.expectEqual(XLOG_XACT_ABORT | XLOG_XACT_HAS_INFO, rec.info);
    try testing.expectEqual(@as(usize, 20), rec.payload.len);

    var asg = try encodeAssignment(alloc, 32768, &.{});
    defer asg.deinit(alloc);
    try testing.expectEqual(XLOG_XACT_ASSIGNMENT, asg.info);
    try testing.expectEqual(@as(usize, 8), asg.payload.len);
    try testing.expectEqual(@as(u32, 32768), std.mem.readInt(u32, asg.payload[0..4], .little));
    try testing.expectEqual(@as(i32, 0), std.mem.readInt(i32, asg.payload[4..8], .little));
}

test "WalSink emits through callback" {
    const alloc = testing.allocator;
    const Recorder = struct {
        rmgr: u8 = 0,
        info: u8 = 0,
        payload_len: usize = 0,
        fn insert(ctx: ?*anyopaque, rmgr: u8, info: u8, payload: []const u8) !u64 {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            self.rmgr = rmgr;
            self.info = info;
            self.payload_len = payload.len;
            return 0x1234;
        }
    };
    var r = Recorder{};
    const sink = WalSink{ .ctx = &r, .insert = Recorder.insert };
    const lsn = try sink.emitCommit(alloc, &.{ .xact_time = 1 });
    try testing.expectEqual(@as(u64, 0x1234), lsn);
    try testing.expectEqual(RM_XACT_ID, r.rmgr);
    try testing.expectEqual(XLOG_XACT_COMMIT, r.info);
    try testing.expectEqual(@as(usize, 8), r.payload_len);
}
