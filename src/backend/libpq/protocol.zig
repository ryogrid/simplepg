//! Frontend/backend wire protocol message codec (design/05).
//!
//! Port of the message framing in PostgreSQL `src/backend/libpq/pqcomm.c`
//! and the message definitions in `doc/src/sgml/protocol.sgml`
//! (protocol 3.0, plus `NegotiateProtocolVersion` so PG 18+ clients that
//! request 3.2 fall back cleanly — design/05 §1).
//!
//! Framing: 1-byte message type + 4-byte big-endian length (including
//! itself) + body. All integers on the wire are big-endian; strings are
//! NUL-terminated unless length-prefixed.
//!
//! This module is pure codec: it parses frontend message bodies into
//! structs and encodes backend messages into a growable `Buffer`. It does
//! no socket I/O and knows nothing about execution; the message loop lives
//! in `tcop/dispatch.zig`, connection/startup handling in the postmaster.

const std = @import("std");
const elog = @import("../utils/error/elog.zig");

const Allocator = std.mem.Allocator;

/// PostgreSQL caps frontend messages at 1 GB (`PQ_LARGE_MESSAGE_LIMIT` in
/// pqcomm.c); anything larger is a fatal protocol error (design/05 §1).
pub const max_message_length: usize = 1_000_000_000;

/// Transaction status byte carried by ReadyForQuery.
pub const TxStatus = enum(u8) {
    idle = 'I', // not in a transaction block
    in_transaction = 'T', // in a transaction block
    failed_transaction = 'E', // in a failed transaction block
};

// ---------------------------------------------------------------------------
// Output buffer (PostgreSQL: StringInfo / pq_send* family)
// ---------------------------------------------------------------------------

/// Growable byte buffer backend messages are encoded into. One message at
/// a time is framed with `beginMessage`/`endMessage`, which back-patches
/// the length field; several messages may accumulate before a flush.
pub const Buffer = struct {
    alloc: Allocator,
    list: std.ArrayListUnmanaged(u8) = .empty,

    pub fn init(alloc: Allocator) Buffer {
        return .{ .alloc = alloc };
    }

    pub fn deinit(self: *Buffer) void {
        self.list.deinit(self.alloc);
        self.* = undefined;
    }

    pub fn clear(self: *Buffer) void {
        self.list.clearRetainingCapacity();
    }

    pub fn items(self: *const Buffer) []const u8 {
        return self.list.items;
    }

    pub fn appendByte(self: *Buffer, b: u8) Allocator.Error!void {
        try self.list.append(self.alloc, b);
    }

    pub fn appendBytes(self: *Buffer, bytes: []const u8) Allocator.Error!void {
        try self.list.appendSlice(self.alloc, bytes);
    }

    pub fn appendInt16(self: *Buffer, v: i16) Allocator.Error!void {
        var tmp: [2]u8 = undefined;
        std.mem.writeInt(i16, &tmp, v, .big);
        try self.appendBytes(&tmp);
    }

    pub fn appendInt32(self: *Buffer, v: i32) Allocator.Error!void {
        var tmp: [4]u8 = undefined;
        std.mem.writeInt(i32, &tmp, v, .big);
        try self.appendBytes(&tmp);
    }

    pub fn appendUint32(self: *Buffer, v: u32) Allocator.Error!void {
        var tmp: [4]u8 = undefined;
        std.mem.writeInt(u32, &tmp, v, .big);
        try self.appendBytes(&tmp);
    }

    /// NUL-terminated string.
    pub fn appendCString(self: *Buffer, s: []const u8) Allocator.Error!void {
        std.debug.assert(std.mem.indexOfScalar(u8, s, 0) == null);
        try self.appendBytes(s);
        try self.appendByte(0);
    }

    /// Start a framed message; returns the offset to pass to `endMessage`.
    pub fn beginMessage(self: *Buffer, msg_type: u8) Allocator.Error!usize {
        const offset = self.list.items.len;
        try self.appendByte(msg_type);
        try self.appendInt32(0); // length placeholder, patched by endMessage
        return offset;
    }

    /// Patch the length field of the message begun at `offset`
    /// (length includes the 4 length bytes, excludes the type byte).
    pub fn endMessage(self: *Buffer, offset: usize) void {
        const total = self.list.items.len - offset;
        std.debug.assert(total >= 5);
        const len: u32 = @intCast(total - 1);
        std.mem.writeInt(u32, self.list.items[offset + 1 ..][0..4], len, .big);
    }

    /// Append one already-encoded body as a framed message. Used by tests
    /// and by the COPY path to forward raw payloads.
    pub fn appendFramed(self: *Buffer, msg_type: u8, body: []const u8) Allocator.Error!void {
        const offset = try self.beginMessage(msg_type);
        try self.appendBytes(body);
        self.endMessage(offset);
    }
};

// ---------------------------------------------------------------------------
// Frontend message parsing
// ---------------------------------------------------------------------------

pub const ParseError = error{
    /// Body is malformed (truncated, bad counts, missing NUL, trailing
    /// bytes, unknown type byte). PostgreSQL treats this as FATAL 08P01.
    InvalidMessage,
    OutOfMemory,
};

pub const DescribeKind = enum { statement, portal };
pub const CloseKind = enum { statement, portal };

pub const ParseMsg = struct {
    /// Statement name; empty = unnamed statement.
    name: []const u8,
    query: []const u8,
    /// Parameter type OIDs (0 = infer). Allocated; see `deinit`.
    param_types: []const u32,
};

pub const BindMsg = struct {
    /// Portal name; empty = unnamed portal.
    portal: []const u8,
    /// Statement name; empty = unnamed statement.
    statement: []const u8,
    /// Per-parameter format codes (0 text, 1 binary). Allocated.
    param_formats: []const i16,
    /// Parameter values; null = SQL NULL. Allocated array, borrowed bytes.
    params: []const ?[]const u8,
    /// Result format codes: empty = all text, one = all columns,
    /// otherwise per-column. Allocated.
    result_formats: []const i16,
};

pub const FrontendMessage = union(enum) {
    query: []const u8, // 'Q' simple query string
    parse: ParseMsg, // 'P'
    bind: BindMsg, // 'B'
    describe: struct { kind: DescribeKind, name: []const u8 }, // 'D'
    execute: struct { portal: []const u8, max_rows: i32 }, // 'E'
    sync, // 'S'
    flush, // 'H'
    close: struct { kind: CloseKind, name: []const u8 }, // 'C'
    terminate, // 'X'
    copy_data: []const u8, // 'd'
    copy_done, // 'c'
    copy_fail: []const u8, // 'f' error message
    password: []const u8, // 'p' PasswordMessage (also SASL/GSS responses)

    /// Free arrays allocated by `parseFrontend`. Borrowed slices (strings,
    /// parameter bytes, copy data) point into the caller's body buffer and
    /// are not freed.
    pub fn deinit(self: *const FrontendMessage, alloc: Allocator) void {
        switch (self.*) {
            .parse => |m| alloc.free(m.param_types),
            .bind => |m| {
                alloc.free(m.param_formats);
                alloc.free(m.params);
                alloc.free(m.result_formats);
            },
            else => {},
        }
    }
};

/// Cursor over a message body with PostgreSQL `pq_get*` semantics:
/// every read is bounds-checked, strings must be NUL-terminated.
const Reader = struct {
    buf: []const u8,
    pos: usize = 0,

    fn remaining(self: *const Reader) usize {
        return self.buf.len - self.pos;
    }

    fn byte(self: *Reader) ParseError!u8 {
        if (self.remaining() < 1) return error.InvalidMessage;
        defer self.pos += 1;
        return self.buf[self.pos];
    }

    fn int16(self: *Reader) ParseError!i16 {
        if (self.remaining() < 2) return error.InvalidMessage;
        defer self.pos += 2;
        return std.mem.readInt(i16, self.buf[self.pos..][0..2], .big);
    }

    fn int32(self: *Reader) ParseError!i32 {
        if (self.remaining() < 4) return error.InvalidMessage;
        defer self.pos += 4;
        return std.mem.readInt(i32, self.buf[self.pos..][0..4], .big);
    }

    fn uint32(self: *Reader) ParseError!u32 {
        return @bitCast(try self.int32());
    }

    fn cstring(self: *Reader) ParseError![]const u8 {
        const start = self.pos;
        const end = std.mem.indexOfScalarPos(u8, self.buf, start, 0) orelse
            return error.InvalidMessage;
        self.pos = end + 1;
        return self.buf[start..end];
    }

    fn bytes(self: *Reader, n: usize) ParseError![]const u8 {
        if (self.remaining() < n) return error.InvalidMessage;
        defer self.pos += n;
        return self.buf[self.pos..][0..n];
    }

    fn expectEnd(self: *const Reader) ParseError!void {
        if (self.remaining() != 0) return error.InvalidMessage;
    }

    /// Non-negative count field that cannot exceed the remaining body
    /// (each element needs at least `min_elem_bytes` on the wire); this
    /// keeps a corrupt count from forcing a huge allocation.
    fn count(self: *Reader, min_elem_bytes: usize) ParseError!usize {
        const n = try self.int16();
        if (n < 0) return error.InvalidMessage;
        const un: usize = @intCast(n);
        if (un > self.remaining() / @max(min_elem_bytes, 1)) return error.InvalidMessage;
        return un;
    }

    fn formatCodes(self: *Reader, alloc: Allocator) ParseError![]const i16 {
        const n = try self.count(2);
        const codes = try alloc.alloc(i16, n);
        errdefer alloc.free(codes);
        for (codes) |*c| {
            c.* = try self.int16();
            if (c.* != 0 and c.* != 1) return error.InvalidMessage;
        }
        return codes;
    }
};

/// Parse one frontend message body (framing already stripped by the
/// transport). String/byte slices borrow from `body`, which must outlive
/// the returned message; the arrays in Parse/Bind are allocated with
/// `alloc` and freed by `FrontendMessage.deinit`.
pub fn parseFrontend(alloc: Allocator, msg_type: u8, body: []const u8) ParseError!FrontendMessage {
    var r = Reader{ .buf = body };
    switch (msg_type) {
        'Q' => {
            const sql = try r.cstring();
            try r.expectEnd();
            return .{ .query = sql };
        },
        'P' => {
            const name = try r.cstring();
            const query = try r.cstring();
            const n = try r.count(4);
            const param_types = try alloc.alloc(u32, n);
            errdefer alloc.free(param_types);
            for (param_types) |*t| t.* = try r.uint32();
            try r.expectEnd();
            return .{ .parse = .{ .name = name, .query = query, .param_types = param_types } };
        },
        'B' => {
            const portal = try r.cstring();
            const statement = try r.cstring();
            const param_formats = try r.formatCodes(alloc);
            errdefer alloc.free(param_formats);
            const nparams = try r.count(4);
            const params = try alloc.alloc(?[]const u8, nparams);
            errdefer alloc.free(params);
            for (params) |*p| {
                const len = try r.int32();
                if (len == -1) {
                    p.* = null;
                } else if (len < 0) {
                    return error.InvalidMessage;
                } else {
                    p.* = try r.bytes(@intCast(len));
                }
            }
            const result_formats = try r.formatCodes(alloc);
            errdefer alloc.free(result_formats);
            try r.expectEnd();
            return .{ .bind = .{
                .portal = portal,
                .statement = statement,
                .param_formats = param_formats,
                .params = params,
                .result_formats = result_formats,
            } };
        },
        'D' => {
            const kind: DescribeKind = switch (try r.byte()) {
                'S' => .statement,
                'P' => .portal,
                else => return error.InvalidMessage,
            };
            const name = try r.cstring();
            try r.expectEnd();
            return .{ .describe = .{ .kind = kind, .name = name } };
        },
        'E' => {
            const portal = try r.cstring();
            const max_rows = try r.int32();
            if (max_rows < 0) return error.InvalidMessage;
            try r.expectEnd();
            return .{ .execute = .{ .portal = portal, .max_rows = max_rows } };
        },
        'S' => {
            try r.expectEnd();
            return .sync;
        },
        'H' => {
            try r.expectEnd();
            return .flush;
        },
        'C' => {
            const kind: CloseKind = switch (try r.byte()) {
                'S' => .statement,
                'P' => .portal,
                else => return error.InvalidMessage,
            };
            const name = try r.cstring();
            try r.expectEnd();
            return .{ .close = .{ .kind = kind, .name = name } };
        },
        'X' => {
            try r.expectEnd();
            return .terminate;
        },
        'd' => return .{ .copy_data = body },
        'c' => {
            try r.expectEnd();
            return .copy_done;
        },
        'f' => {
            const msg = try r.cstring();
            try r.expectEnd();
            return .{ .copy_fail = msg };
        },
        'p' => {
            // PasswordMessage is a NUL-terminated string; SASLInitialResponse
            // shares the type byte but trust auth never requests it.
            const pw = try r.cstring();
            try r.expectEnd();
            return .{ .password = pw };
        },
        else => return error.InvalidMessage,
    }
}

// ---------------------------------------------------------------------------
// Backend message encoding
// ---------------------------------------------------------------------------

/// One column of a RowDescription (PostgreSQL: `pq_sendrowdescription`).
pub const FieldDescription = struct {
    name: []const u8,
    /// OID of the source table, 0 for expressions.
    table_oid: u32 = 0,
    /// Column attribute number within the table, 0 for expressions.
    attnum: i16 = 0,
    type_oid: u32,
    /// Type length (-1 = variable), from pg_type.typlen.
    typlen: i16,
    /// Type modifier, -1 = none.
    typmod: i32 = -1,
    /// Format code: 0 text, 1 binary.
    format: i16 = 0,
};

pub fn rowDescription(buf: *Buffer, fields: []const FieldDescription) Allocator.Error!void {
    const off = try buf.beginMessage('T');
    try buf.appendInt16(@intCast(fields.len));
    for (fields) |f| {
        try buf.appendCString(f.name);
        try buf.appendUint32(f.table_oid);
        try buf.appendInt16(f.attnum);
        try buf.appendUint32(f.type_oid);
        try buf.appendInt16(f.typlen);
        try buf.appendInt32(f.typmod);
        try buf.appendInt16(f.format);
    }
    buf.endMessage(off);
}

/// One result row; values are already rendered in the negotiated format
/// (text via the type output function, or binary via its send function).
/// Null entries are SQL NULL (length -1).
pub fn dataRow(buf: *Buffer, values: []const ?[]const u8) Allocator.Error!void {
    const off = try buf.beginMessage('D');
    try buf.appendInt16(@intCast(values.len));
    for (values) |v| {
        if (v) |bytes| {
            try buf.appendInt32(@intCast(bytes.len));
            try buf.appendBytes(bytes);
        } else {
            try buf.appendInt32(-1);
        }
    }
    buf.endMessage(off);
}

pub fn commandComplete(buf: *Buffer, tag: []const u8) Allocator.Error!void {
    const off = try buf.beginMessage('C');
    try buf.appendCString(tag);
    buf.endMessage(off);
}

pub fn readyForQuery(buf: *Buffer, status: TxStatus) Allocator.Error!void {
    const off = try buf.beginMessage('Z');
    try buf.appendByte(@backingInt(status));
    buf.endMessage(off);
}

/// ErrorResponse ('E') / NoticeResponse ('N') from an elog record.
/// Field codes per protocol.sgml; both 'S' (localized) and 'V'
/// (non-localized) severity are sent with the same value, as PostgreSQL
/// does. File/line/function are included when the record carries them.
fn errorOrNotice(buf: *Buffer, msg_type: u8, edata: *const elog.ErrorData) Allocator.Error!void {
    const off = try buf.beginMessage(msg_type);
    const severity = edata.elevel.name();
    try appendErrorField(buf, 'S', severity);
    try appendErrorField(buf, 'V', severity);
    try appendErrorField(buf, 'C', edata.sqlstate.asSlice());
    try appendErrorField(buf, 'M', edata.message());
    if (edata.detail()) |d| try appendErrorField(buf, 'D', d);
    if (edata.hint()) |h| try appendErrorField(buf, 'H', h);
    if (edata.cursorpos > 0) try appendErrorFieldInt(buf, 'P', edata.cursorpos);
    if (edata.internalpos > 0) try appendErrorFieldInt(buf, 'p', edata.internalpos);
    if (edata.context()) |c| try appendErrorField(buf, 'W', c);
    if (edata.schema_name) |s| try appendErrorField(buf, 's', s);
    if (edata.table_name) |t| try appendErrorField(buf, 't', t);
    if (edata.column_name) |c| try appendErrorField(buf, 'c', c);
    if (edata.datatype_name) |d| try appendErrorField(buf, 'd', d);
    if (edata.constraint_name) |n| try appendErrorField(buf, 'n', n);
    if (edata.filename) |f| try appendErrorField(buf, 'F', f);
    if (edata.lineno > 0) try appendErrorFieldInt(buf, 'L', edata.lineno);
    if (edata.funcname) |f| try appendErrorField(buf, 'R', f);
    try buf.appendByte(0); // field list terminator
    buf.endMessage(off);
}

fn appendErrorField(buf: *Buffer, code: u8, value: []const u8) Allocator.Error!void {
    try buf.appendByte(code);
    try buf.appendCString(value);
}

fn appendErrorFieldInt(buf: *Buffer, code: u8, value: i32) Allocator.Error!void {
    var tmp: [16]u8 = undefined;
    const s = std.fmt.bufPrint(&tmp, "{d}", .{value}) catch unreachable;
    try appendErrorField(buf, code, s);
}

pub fn errorResponse(buf: *Buffer, edata: *const elog.ErrorData) Allocator.Error!void {
    return errorOrNotice(buf, 'E', edata);
}

pub fn noticeResponse(buf: *Buffer, edata: *const elog.ErrorData) Allocator.Error!void {
    return errorOrNotice(buf, 'N', edata);
}

pub fn parameterDescription(buf: *Buffer, param_types: []const u32) Allocator.Error!void {
    const off = try buf.beginMessage('t');
    try buf.appendInt16(@intCast(param_types.len));
    for (param_types) |t| try buf.appendUint32(t);
    buf.endMessage(off);
}

pub fn parameterStatus(buf: *Buffer, name: []const u8, value: []const u8) Allocator.Error!void {
    const off = try buf.beginMessage('S');
    try buf.appendCString(name);
    try buf.appendCString(value);
    buf.endMessage(off);
}

fn emptyMessage(buf: *Buffer, msg_type: u8) Allocator.Error!void {
    const off = try buf.beginMessage(msg_type);
    buf.endMessage(off);
}

pub fn parseComplete(buf: *Buffer) Allocator.Error!void {
    return emptyMessage(buf, '1');
}

pub fn bindComplete(buf: *Buffer) Allocator.Error!void {
    return emptyMessage(buf, '2');
}

pub fn closeComplete(buf: *Buffer) Allocator.Error!void {
    return emptyMessage(buf, '3');
}

pub fn emptyQueryResponse(buf: *Buffer) Allocator.Error!void {
    return emptyMessage(buf, 'I');
}

pub fn portalSuspended(buf: *Buffer) Allocator.Error!void {
    return emptyMessage(buf, 's');
}

pub fn noData(buf: *Buffer) Allocator.Error!void {
    return emptyMessage(buf, 'n');
}

/// Backend CopyDone ('c'), ending a COPY TO STDOUT data stream.
pub fn copyDone(buf: *Buffer) Allocator.Error!void {
    return emptyMessage(buf, 'c');
}

/// Backend CopyData ('d') for COPY TO STDOUT.
pub fn copyData(buf: *Buffer, data: []const u8) Allocator.Error!void {
    try buf.appendFramed('d', data);
}

fn copyResponse(buf: *Buffer, msg_type: u8, overall_format: i16, column_formats: []const i16) Allocator.Error!void {
    const off = try buf.beginMessage(msg_type);
    try buf.appendByte(@intCast(overall_format)); // 0 text, 1 binary
    try buf.appendInt16(@intCast(column_formats.len));
    for (column_formats) |f| try buf.appendInt16(f);
    buf.endMessage(off);
}

/// CopyInResponse ('G'): server is ready to receive COPY FROM STDIN data.
pub fn copyInResponse(buf: *Buffer, overall_format: i16, column_formats: []const i16) Allocator.Error!void {
    return copyResponse(buf, 'G', overall_format, column_formats);
}

/// CopyOutResponse ('H'): server is about to send COPY TO STDOUT data.
pub fn copyOutResponse(buf: *Buffer, overall_format: i16, column_formats: []const i16) Allocator.Error!void {
    return copyResponse(buf, 'H', overall_format, column_formats);
}

/// AuthenticationOk ('R' with code 0) — trust auth (design/05 §2, D7).
pub fn authenticationOk(buf: *Buffer) Allocator.Error!void {
    const off = try buf.beginMessage('R');
    try buf.appendInt32(0);
    buf.endMessage(off);
}

/// AuthenticationCleartextPassword ('R' code 3). Not used under trust
/// auth; provided so a future password mode needs no codec change.
pub fn authenticationCleartextPassword(buf: *Buffer) Allocator.Error!void {
    const off = try buf.beginMessage('R');
    try buf.appendInt32(3);
    buf.endMessage(off);
}

/// BackendKeyData ('K'): synthetic backend ID + cancel secret key
/// (design/05 §1 step 6). Protocol 3.0 form: 4-byte key.
pub fn backendKeyData(buf: *Buffer, pid: i32, secret_key: i32) Allocator.Error!void {
    const off = try buf.beginMessage('K');
    try buf.appendInt32(pid);
    try buf.appendInt32(secret_key);
    buf.endMessage(off);
}

/// BackendKeyData with a variable-length key (protocol 3.2 form).
pub fn backendKeyDataWithKey(buf: *Buffer, pid: i32, secret_key: []const u8) Allocator.Error!void {
    const off = try buf.beginMessage('K');
    try buf.appendInt32(pid);
    try buf.appendBytes(secret_key);
    buf.endMessage(off);
}

/// NegotiateProtocolVersion ('v'): sent when the client requests a newer
/// minor version (e.g. 3.2) or `_pq_` protocol-extension parameters we do
/// not support; the client then continues at the version we name
/// (design/05 §1). `minor` is the newest minor version we support (0).
pub fn negotiateProtocolVersion(
    buf: *Buffer,
    minor: i32,
    unrecognized_options: []const []const u8,
) Allocator.Error!void {
    const off = try buf.beginMessage('v');
    try buf.appendInt32(minor);
    try buf.appendInt32(@intCast(unrecognized_options.len));
    for (unrecognized_options) |opt| try buf.appendCString(opt);
    buf.endMessage(off);
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

/// Split a framed backend message for assertions: type byte + body.
fn unframe(bytes: []const u8) struct { msg_type: u8, body: []const u8 } {
    std.debug.assert(bytes.len >= 5);
    const len = std.mem.readInt(u32, bytes[1..5], .big);
    std.debug.assert(len == bytes.len - 1);
    return .{ .msg_type = bytes[0], .body = bytes[5..] };
}

test "buffer framing patches length, accumulates messages" {
    var buf = Buffer.init(testing.allocator);
    defer buf.deinit();
    try commandComplete(&buf, "SELECT 1");
    try readyForQuery(&buf, .idle);
    const bytes = buf.items();
    // 'C' + len(4+9) + "SELECT 1\0", then 'Z' + len 5 + 'I'
    try testing.expectEqual(@as(usize, 14 + 6), bytes.len);
    const first = unframe(bytes[0..14]);
    try testing.expectEqual(@as(u8, 'C'), first.msg_type);
    try testing.expectEqualStrings("SELECT 1\x00", first.body);
    const second = unframe(bytes[14..]);
    try testing.expectEqual(@as(u8, 'Z'), second.msg_type);
    try testing.expectEqualStrings("I", second.body);
}

test "frontend parse: simple query, sync, terminate, copy" {
    const alloc = testing.allocator;
    const q = try parseFrontend(alloc, 'Q', "select 1\x00");
    try testing.expectEqualStrings("select 1", q.query);

    try testing.expectEqual(FrontendMessage.sync, try parseFrontend(alloc, 'S', ""));
    try testing.expectEqual(FrontendMessage.flush, try parseFrontend(alloc, 'H', ""));
    try testing.expectEqual(FrontendMessage.terminate, try parseFrontend(alloc, 'X', ""));
    try testing.expectEqual(FrontendMessage.copy_done, try parseFrontend(alloc, 'c', ""));

    const d = try parseFrontend(alloc, 'd', "1\tfoo\n2\tbar\n");
    try testing.expectEqualStrings("1\tfoo\n2\tbar\n", d.copy_data);

    const f = try parseFrontend(alloc, 'f', "user aborted\x00");
    try testing.expectEqualStrings("user aborted", f.copy_fail);

    const p = try parseFrontend(alloc, 'p', "secret\x00");
    try testing.expectEqualStrings("secret", p.password);
}

test "frontend parse: Parse/Bind/Describe/Execute/Close round-trip fields" {
    const alloc = testing.allocator;

    // Parse: name "s1", query, 2 param types (23, 0)
    var body = Buffer.init(alloc);
    defer body.deinit();
    try body.appendCString("s1");
    try body.appendCString("select $1, $2");
    try body.appendInt16(2);
    try body.appendUint32(23);
    try body.appendUint32(0);
    const pm = try parseFrontend(alloc, 'P', body.items());
    defer pm.deinit(alloc);
    try testing.expectEqualStrings("s1", pm.parse.name);
    try testing.expectEqualStrings("select $1, $2", pm.parse.query);
    try testing.expectEqualSlices(u32, &.{ 23, 0 }, pm.parse.param_types);

    // Bind: portal "", statement "s1", formats [0,1], params ["42", NULL],
    // result formats [1]
    body.clear();
    try body.appendCString("");
    try body.appendCString("s1");
    try body.appendInt16(2);
    try body.appendInt16(0);
    try body.appendInt16(1);
    try body.appendInt16(2);
    try body.appendInt32(2);
    try body.appendBytes("42");
    try body.appendInt32(-1);
    try body.appendInt16(1);
    try body.appendInt16(1);
    const bm = try parseFrontend(alloc, 'B', body.items());
    defer bm.deinit(alloc);
    try testing.expectEqualStrings("", bm.bind.portal);
    try testing.expectEqualStrings("s1", bm.bind.statement);
    try testing.expectEqualSlices(i16, &.{ 0, 1 }, bm.bind.param_formats);
    try testing.expectEqualStrings("42", bm.bind.params[0].?);
    try testing.expect(bm.bind.params[1] == null);
    try testing.expectEqualSlices(i16, &.{1}, bm.bind.result_formats);

    body.clear();
    try body.appendByte('S');
    try body.appendCString("s1");
    const dm = try parseFrontend(alloc, 'D', body.items());
    try testing.expectEqual(DescribeKind.statement, dm.describe.kind);
    try testing.expectEqualStrings("s1", dm.describe.name);

    body.clear();
    try body.appendCString("");
    try body.appendInt32(100);
    const em = try parseFrontend(alloc, 'E', body.items());
    try testing.expectEqual(@as(i32, 100), em.execute.max_rows);

    body.clear();
    try body.appendByte('P');
    try body.appendCString("portal1");
    const cm = try parseFrontend(alloc, 'C', body.items());
    try testing.expectEqual(CloseKind.portal, cm.close.kind);
    try testing.expectEqualStrings("portal1", cm.close.name);
}

test "frontend parse rejects malformed bodies" {
    const alloc = testing.allocator;
    // Missing NUL terminator.
    try testing.expectError(error.InvalidMessage, parseFrontend(alloc, 'Q', "select 1"));
    // Trailing garbage after Sync.
    try testing.expectError(error.InvalidMessage, parseFrontend(alloc, 'S', "x"));
    // Unknown type byte.
    try testing.expectError(error.InvalidMessage, parseFrontend(alloc, '!', ""));
    // Bind with bogus format code 7.
    var body = Buffer.init(alloc);
    defer body.deinit();
    try body.appendCString("");
    try body.appendCString("");
    try body.appendInt16(1);
    try body.appendInt16(7);
    try testing.expectError(error.InvalidMessage, parseFrontend(alloc, 'B', body.items()));
    // Bind with parameter length overrunning the body.
    body.clear();
    try body.appendCString("");
    try body.appendCString("");
    try body.appendInt16(0);
    try body.appendInt16(1);
    try body.appendInt32(100);
    try body.appendBytes("ab");
    try testing.expectError(error.InvalidMessage, parseFrontend(alloc, 'B', body.items()));
    // Negative max_rows.
    body.clear();
    try body.appendCString("");
    try body.appendInt32(-5);
    try testing.expectError(error.InvalidMessage, parseFrontend(alloc, 'E', body.items()));
    // Describe with bad kind byte.
    body.clear();
    try body.appendByte('X');
    try body.appendCString("s");
    try testing.expectError(error.InvalidMessage, parseFrontend(alloc, 'D', body.items()));
}

test "backend encode: RowDescription + DataRow + ParameterDescription" {
    var buf = Buffer.init(testing.allocator);
    defer buf.deinit();
    try rowDescription(&buf, &.{
        .{ .name = "?column?", .type_oid = 23, .typlen = 4 },
        .{ .name = "name", .table_oid = 16384, .attnum = 2, .type_oid = 25, .typlen = -1, .typmod = -1 },
    });
    const rd = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'T'), rd.msg_type);
    var r = Reader{ .buf = rd.body };
    try testing.expectEqual(@as(i16, 2), try r.int16());
    try testing.expectEqualStrings("?column?", try r.cstring());
    try testing.expectEqual(@as(u32, 0), try r.uint32());
    try testing.expectEqual(@as(i16, 0), try r.int16());
    try testing.expectEqual(@as(u32, 23), try r.uint32());
    try testing.expectEqual(@as(i16, 4), try r.int16());
    try testing.expectEqual(@as(i32, -1), try r.int32());
    try testing.expectEqual(@as(i16, 0), try r.int16());

    buf.clear();
    try dataRow(&buf, &.{ "1", null, "foo" });
    const dr = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'D'), dr.msg_type);
    r = Reader{ .buf = dr.body };
    try testing.expectEqual(@as(i16, 3), try r.int16());
    try testing.expectEqual(@as(i32, 1), try r.int32());
    try testing.expectEqualStrings("1", try r.bytes(1));
    try testing.expectEqual(@as(i32, -1), try r.int32());
    try testing.expectEqual(@as(i32, 3), try r.int32());
    try testing.expectEqualStrings("foo", try r.bytes(3));
    try r.expectEnd();

    buf.clear();
    try parameterDescription(&buf, &.{ 23, 25 });
    const pd = unframe(buf.items());
    try testing.expectEqual(@as(u8, 't'), pd.msg_type);
    r = Reader{ .buf = pd.body };
    try testing.expectEqual(@as(i16, 2), try r.int16());
    try testing.expectEqual(@as(u32, 23), try r.uint32());
    try testing.expectEqual(@as(u32, 25), try r.uint32());
}

test "backend encode: ErrorResponse fields from elog record" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;
    elog.flushErrorState();

    var e = elog.Ereport.init(.ERROR);
    _ = e.errcode(.unique_violation)
        .errmsg("duplicate key value violates unique constraint \"{s}\"", .{"pgbench_accounts_pkey"})
        .errdetail("Key (aid)=(42) already exists.", .{})
        .errconstraint("public", "pgbench_accounts", "pgbench_accounts_pkey")
        .errposition(15);
    try testing.expectError(error.PgError, e.raise());
    defer elog.flushErrorState();

    var buf = Buffer.init(testing.allocator);
    defer buf.deinit();
    try errorResponse(&buf, elog.currentError());
    const msg = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'E'), msg.msg_type);

    // Walk the field list.
    var fields: [128]?[]const u8 = @splat(null);
    var r = Reader{ .buf = msg.body };
    while (true) {
        const code = try r.byte();
        if (code == 0) break;
        fields[code] = try r.cstring();
    }
    try r.expectEnd();
    try testing.expectEqualStrings("ERROR", fields['S'].?);
    try testing.expectEqualStrings("ERROR", fields['V'].?);
    try testing.expectEqualStrings("23505", fields['C'].?);
    try testing.expectEqualStrings(
        "duplicate key value violates unique constraint \"pgbench_accounts_pkey\"",
        fields['M'].?,
    );
    try testing.expectEqualStrings("Key (aid)=(42) already exists.", fields['D'].?);
    try testing.expectEqualStrings("15", fields['P'].?);
    try testing.expectEqualStrings("public", fields['s'].?);
    try testing.expectEqualStrings("pgbench_accounts", fields['t'].?);
    try testing.expectEqualStrings("pgbench_accounts_pkey", fields['n'].?);
}

test "backend encode: startup and misc messages" {
    var buf = Buffer.init(testing.allocator);
    defer buf.deinit();

    try authenticationOk(&buf);
    var msg = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'R'), msg.msg_type);
    try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0 }, msg.body);

    buf.clear();
    try parameterStatus(&buf, "server_version", "19.0");
    msg = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'S'), msg.msg_type);
    try testing.expectEqualStrings("server_version\x0019.0\x00", msg.body);

    buf.clear();
    try backendKeyData(&buf, 12345, -987);
    msg = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'K'), msg.msg_type);
    var r = Reader{ .buf = msg.body };
    try testing.expectEqual(@as(i32, 12345), try r.int32());
    try testing.expectEqual(@as(i32, -987), try r.int32());

    buf.clear();
    try negotiateProtocolVersion(&buf, 0, &.{ "_pq_.foo", "_pq_.bar" });
    msg = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'v'), msg.msg_type);
    r = Reader{ .buf = msg.body };
    try testing.expectEqual(@as(i32, 0), try r.int32());
    try testing.expectEqual(@as(i32, 2), try r.int32());
    try testing.expectEqualStrings("_pq_.foo", try r.cstring());
    try testing.expectEqualStrings("_pq_.bar", try r.cstring());

    // Empty-body messages: type + length 4.
    inline for (.{ parseComplete, bindComplete, closeComplete, emptyQueryResponse, portalSuspended, noData, copyDone }, .{ '1', '2', '3', 'I', 's', 'n', 'c' }) |func, expected| {
        buf.clear();
        try func(&buf);
        try testing.expectEqualSlices(u8, &.{ expected, 0, 0, 0, 4 }, buf.items());
    }

    buf.clear();
    try copyInResponse(&buf, 0, &.{ 0, 0, 0 });
    msg = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'G'), msg.msg_type);
    r = Reader{ .buf = msg.body };
    try testing.expectEqual(@as(u8, 0), try r.byte());
    try testing.expectEqual(@as(i16, 3), try r.int16());

    buf.clear();
    try copyOutResponse(&buf, 1, &.{1});
    msg = unframe(buf.items());
    try testing.expectEqual(@as(u8, 'H'), msg.msg_type);
    r = Reader{ .buf = msg.body };
    try testing.expectEqual(@as(u8, 1), try r.byte());
    try testing.expectEqual(@as(i16, 1), try r.int16());
    try testing.expectEqual(@as(i16, 1), try r.int16());

    buf.clear();
    try readyForQuery(&buf, .failed_transaction);
    msg = unframe(buf.items());
    try testing.expectEqualStrings("E", msg.body);
}
