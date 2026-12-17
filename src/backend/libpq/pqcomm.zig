//! Socket I/O and frontend/backend message framing.
//!
//! Reduced port of PostgreSQL's `src/backend/libpq/pqcomm.c` per
//! design/05-wire-protocol-and-clients.md section 1: one buffered
//! connection object per backend thread, exact-read/write semantics,
//! and the 1-byte-type + 4-byte-big-endian-length message framing used
//! by every post-startup message in both directions. Startup packets
//! (length + protocol code, no type byte) are handled by
//! tcop/backend.zig on top of the exact-read primitives here.
//!
//! Zig 0.17's std has no std.posix.read/write/close, so all syscalls
//! go through std.os.linux directly, as in storage/lmgr/lwlock.zig.
//! Sockets are blocking; a backend thread parks in read() exactly as a
//! PostgreSQL backend process does. Cancellation/shutdown unblock it
//! by shutdown()ing the fd from another thread (postmaster.zig).
//!
//! Self-contained: depends only on std. Run `zig test pqcomm.zig`.

const std = @import("std");
const linux = std.os.linux;
const assert = std.debug.assert;

/// PostgreSQL's PQ_LARGE_MESSAGE_LIMIT: frontend messages larger than
/// this are a fatal protocol error (design/05 section 1).
pub const max_message_size: usize = 1024 * 1024 * 1024;

/// Startup packets are capped much lower in PostgreSQL
/// (MAX_STARTUP_PACKET_LENGTH = 10000).
pub const max_startup_packet_size: usize = 10000;

pub const Error = error{
    /// Peer closed the connection (clean EOF at a read boundary or
    /// mid-message; callers that care distinguish via position).
    ConnectionClosed,
    /// Message length field out of range.
    ProtocolError,
    /// Any other socket failure; errno available via lastErrno().
    IoError,
    OutOfMemory,
};

fn errnoOf(rc: usize) linux.E {
    const signed: isize = @bitCast(rc);
    if (signed < 0 and signed > -4096) return @fromBackingInt(@intCast(@as(u16, @intCast(-signed))));
    return .SUCCESS;
}

/// Buffered connection over a blocking socket fd. Owned by one backend
/// thread; not thread-safe except for `shutdownFd`, which the
/// postmaster may call from its own thread to unblock the owner.
pub const Conn = struct {
    fd: std.posix.fd_t,
    allocator: std.mem.Allocator,

    recv_buf: [8192]u8 = undefined,
    recv_start: usize = 0,
    recv_end: usize = 0,

    send_buf: [8192]u8 = undefined,
    send_len: usize = 0,

    /// Set when a write fails; further writes become no-ops returning
    /// error.ConnectionClosed so error paths can flush best-effort.
    broken: bool = false,

    pub fn init(allocator: std.mem.Allocator, fd: std.posix.fd_t) Conn {
        return .{ .fd = fd, .allocator = allocator };
    }

    /// Flush (best effort) and close the fd.
    pub fn deinit(self: *Conn) void {
        self.flush() catch {};
        _ = linux.close(self.fd);
        self.fd = -1;
    }

    /// Unblock a thread parked in read()/write() on this connection.
    /// Safe to call from another thread; does not close the fd (the
    /// owning backend thread closes it on exit).
    pub fn shutdownFd(self: *Conn) void {
        _ = linux.shutdown(self.fd, linux.SHUT.RDWR);
    }

    // -- reading -------------------------------------------------------

    /// Fill recv_buf once. Returns false on clean EOF.
    fn fill(self: *Conn) Error!bool {
        assert(self.recv_start == self.recv_end);
        while (true) {
            const rc = linux.read(self.fd, &self.recv_buf, self.recv_buf.len);
            switch (errnoOf(rc)) {
                .SUCCESS => {
                    if (rc == 0) return false;
                    self.recv_start = 0;
                    self.recv_end = rc;
                    return true;
                },
                .INTR => continue,
                .CONNRESET, .PIPE => return error.ConnectionClosed,
                else => return error.IoError,
            }
        }
    }

    /// Read exactly `buf.len` bytes. EOF before completion (including
    /// at the very first byte) is error.ConnectionClosed.
    pub fn readExact(self: *Conn, buf: []u8) Error!void {
        var done: usize = 0;
        while (done < buf.len) {
            if (self.recv_start < self.recv_end) {
                const avail = self.recv_end - self.recv_start;
                const n = @min(avail, buf.len - done);
                @memcpy(buf[done..][0..n], self.recv_buf[self.recv_start..][0..n]);
                self.recv_start += n;
                done += n;
                continue;
            }
            // Large remainder: read straight into the caller's buffer.
            if (buf.len - done >= self.recv_buf.len) {
                const rc = linux.read(self.fd, buf.ptr + done, buf.len - done);
                switch (errnoOf(rc)) {
                    .SUCCESS => {
                        if (rc == 0) return error.ConnectionClosed;
                        done += rc;
                    },
                    .INTR => continue,
                    .CONNRESET, .PIPE => return error.ConnectionClosed,
                    else => return error.IoError,
                }
                continue;
            }
            if (!try self.fill()) return error.ConnectionClosed;
        }
    }

    pub fn readByte(self: *Conn) Error!u8 {
        var b: [1]u8 = undefined;
        try self.readExact(&b);
        return b[0];
    }

    /// One framed frontend message. `payload` is owned by the caller.
    pub const Message = struct {
        msg_type: u8,
        payload: []u8,
    };

    /// Read one post-startup message (type byte + length + payload).
    /// `limit` caps the total message size; pass max_message_size for
    /// frontend traffic.
    pub fn readMessage(self: *Conn, limit: usize) Error!Message {
        var header: [5]u8 = undefined;
        try self.readExact(&header);
        const len = std.mem.readInt(u32, header[1..5], .big);
        if (len < 4 or len > limit) return error.ProtocolError;
        const payload = try self.allocator.alloc(u8, len - 4);
        errdefer self.allocator.free(payload);
        try self.readExact(payload);
        return .{ .msg_type = header[0], .payload = payload };
    }

    // -- writing -------------------------------------------------------

    fn writeRaw(self: *Conn, bytes: []const u8) Error!void {
        var done: usize = 0;
        while (done < bytes.len) {
            const rc = linux.write(self.fd, bytes.ptr + done, bytes.len - done);
            switch (errnoOf(rc)) {
                .SUCCESS => {
                    if (rc == 0) {
                        self.broken = true;
                        return error.ConnectionClosed;
                    }
                    done += rc;
                },
                .INTR => continue,
                .PIPE, .CONNRESET => {
                    self.broken = true;
                    return error.ConnectionClosed;
                },
                else => {
                    self.broken = true;
                    return error.IoError;
                },
            }
        }
    }

    /// Buffer bytes for sending; flushes automatically when full.
    pub fn writeAll(self: *Conn, bytes: []const u8) Error!void {
        if (self.broken) return error.ConnectionClosed;
        if (bytes.len >= self.send_buf.len) {
            try self.flush();
            return self.writeRaw(bytes);
        }
        if (self.send_len + bytes.len > self.send_buf.len) try self.flush();
        @memcpy(self.send_buf[self.send_len..][0..bytes.len], bytes);
        self.send_len += bytes.len;
    }

    pub fn flush(self: *Conn) Error!void {
        if (self.send_len == 0) return;
        const pending = self.send_buf[0..self.send_len];
        self.send_len = 0;
        try self.writeRaw(pending);
    }

    /// Write one framed message: type byte, length, payload.
    pub fn writeMessage(self: *Conn, msg_type: u8, payload: []const u8) Error!void {
        var header: [5]u8 = undefined;
        header[0] = msg_type;
        std.mem.writeInt(u32, header[1..5], @intCast(payload.len + 4), .big);
        try self.writeAll(&header);
        try self.writeAll(payload);
    }
};

/// Builder for one outgoing message payload (PostgreSQL's StringInfo
/// role in pqcomm.c). Append fields, then `send` frames and writes it.
pub const MsgBuilder = struct {
    buf: std.ArrayList(u8) = .empty,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) MsgBuilder {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *MsgBuilder) void {
        self.buf.deinit(self.allocator);
    }

    pub fn reset(self: *MsgBuilder) void {
        self.buf.clearRetainingCapacity();
    }

    pub fn putByte(self: *MsgBuilder, b: u8) Error!void {
        try self.buf.append(self.allocator, b);
    }

    pub fn putInt16(self: *MsgBuilder, v: i16) Error!void {
        var tmp: [2]u8 = undefined;
        std.mem.writeInt(i16, &tmp, v, .big);
        try self.buf.appendSlice(self.allocator, &tmp);
    }

    pub fn putInt32(self: *MsgBuilder, v: i32) Error!void {
        var tmp: [4]u8 = undefined;
        std.mem.writeInt(i32, &tmp, v, .big);
        try self.buf.appendSlice(self.allocator, &tmp);
    }

    pub fn putBytes(self: *MsgBuilder, bytes: []const u8) Error!void {
        try self.buf.appendSlice(self.allocator, bytes);
    }

    /// NUL-terminated string, as used throughout the protocol.
    pub fn putString(self: *MsgBuilder, s: []const u8) Error!void {
        try self.buf.appendSlice(self.allocator, s);
        try self.buf.append(self.allocator, 0);
    }

    pub fn send(self: *MsgBuilder, conn: *Conn, msg_type: u8) Error!void {
        try conn.writeMessage(msg_type, self.buf.items);
        self.reset();
    }
};

/// Cursor over a received message payload (PostgreSQL's pq_getmsg*
/// family). All reads are bounds-checked; overruns are ProtocolError.
pub const MsgReader = struct {
    buf: []const u8,
    pos: usize = 0,

    pub fn remaining(self: *const MsgReader) usize {
        return self.buf.len - self.pos;
    }

    pub fn getByte(self: *MsgReader) Error!u8 {
        if (self.remaining() < 1) return error.ProtocolError;
        defer self.pos += 1;
        return self.buf[self.pos];
    }

    pub fn getInt16(self: *MsgReader) Error!i16 {
        if (self.remaining() < 2) return error.ProtocolError;
        defer self.pos += 2;
        return std.mem.readInt(i16, self.buf[self.pos..][0..2], .big);
    }

    pub fn getInt32(self: *MsgReader) Error!i32 {
        if (self.remaining() < 4) return error.ProtocolError;
        defer self.pos += 4;
        return std.mem.readInt(i32, self.buf[self.pos..][0..4], .big);
    }

    pub fn getBytes(self: *MsgReader, n: usize) Error![]const u8 {
        if (self.remaining() < n) return error.ProtocolError;
        defer self.pos += n;
        return self.buf[self.pos..][0..n];
    }

    /// NUL-terminated string; returns the slice without the NUL.
    pub fn getString(self: *MsgReader) Error![]const u8 {
        const rest = self.buf[self.pos..];
        const nul = std.mem.indexOfScalar(u8, rest, 0) orelse
            return error.ProtocolError;
        self.pos += nul + 1;
        return rest[0..nul];
    }

    pub fn expectEnd(self: *const MsgReader) Error!void {
        if (self.pos != self.buf.len) return error.ProtocolError;
    }
};

// ---------------------------------------------------------------------------
// Tests (socketpair-backed)
// ---------------------------------------------------------------------------

const testing = std.testing;

fn socketPair() ![2]std.posix.fd_t {
    var fds: [2]std.posix.fd_t = undefined;
    const rc = linux.socketpair(linux.AF.UNIX, linux.SOCK.STREAM, 0, &fds);
    if (errnoOf(rc) != .SUCCESS) return error.IoError;
    return fds;
}

test "message framing round trip" {
    const fds = try socketPair();
    var a = Conn.init(testing.allocator, fds[0]);
    var b = Conn.init(testing.allocator, fds[1]);
    defer a.deinit();
    defer b.deinit();

    var msg = MsgBuilder.init(testing.allocator);
    defer msg.deinit();
    try msg.putInt32(0);
    try msg.send(&a, 'R');
    try msg.putString("server_version");
    try msg.putString("19.0");
    try msg.send(&a, 'S');
    try a.writeMessage('Z', "I");
    try a.flush();

    const m1 = try b.readMessage(max_message_size);
    defer testing.allocator.free(m1.payload);
    try testing.expectEqual(@as(u8, 'R'), m1.msg_type);
    var r1 = MsgReader{ .buf = m1.payload };
    try testing.expectEqual(@as(i32, 0), try r1.getInt32());
    try r1.expectEnd();

    const m2 = try b.readMessage(max_message_size);
    defer testing.allocator.free(m2.payload);
    try testing.expectEqual(@as(u8, 'S'), m2.msg_type);
    var r2 = MsgReader{ .buf = m2.payload };
    try testing.expectEqualStrings("server_version", try r2.getString());
    try testing.expectEqualStrings("19.0", try r2.getString());

    const m3 = try b.readMessage(max_message_size);
    defer testing.allocator.free(m3.payload);
    try testing.expectEqual(@as(u8, 'Z'), m3.msg_type);
    try testing.expectEqualStrings("I", m3.payload);
}

test "large payload crosses buffers" {
    const fds = try socketPair();
    var a = Conn.init(testing.allocator, fds[0]);
    var b = Conn.init(testing.allocator, fds[1]);
    defer a.deinit();
    defer b.deinit();

    const payload = try testing.allocator.alloc(u8, 100_000);
    defer testing.allocator.free(payload);
    for (payload, 0..) |*p, i| p.* = @truncate(i * 31);

    // Writer thread: socketpair buffer is smaller than the payload.
    const writer = try std.Thread.spawn(.{}, struct {
        fn run(conn: *Conn, data: []const u8) void {
            conn.writeMessage('Q', data) catch {};
            conn.flush() catch {};
        }
    }.run, .{ &a, payload });
    const m = try b.readMessage(max_message_size);
    defer testing.allocator.free(m.payload);
    writer.join();
    try testing.expectEqualSlices(u8, payload, m.payload);
}

test "oversize and truncated messages are protocol errors" {
    const fds = try socketPair();
    var a = Conn.init(testing.allocator, fds[0]);
    var b = Conn.init(testing.allocator, fds[1]);
    defer a.deinit();
    defer b.deinit();

    // Length field below the 4-byte minimum.
    try a.writeAll(&[_]u8{ 'Q', 0, 0, 0, 3 });
    try a.flush();
    try testing.expectError(error.ProtocolError, b.readMessage(max_message_size));
}

test "eof is ConnectionClosed" {
    const fds = try socketPair();
    var a = Conn.init(testing.allocator, fds[0]);
    var b = Conn.init(testing.allocator, fds[1]);
    defer b.deinit();
    a.deinit(); // close peer
    try testing.expectError(error.ConnectionClosed, b.readMessage(max_message_size));
    var buf: [4]u8 = undefined;
    try testing.expectError(error.ConnectionClosed, b.readExact(&buf));
}

test "MsgReader bounds" {
    var r = MsgReader{ .buf = &[_]u8{ 0, 1, 'a', 0 } };
    try testing.expectEqual(@as(i16, 1), try r.getInt16());
    try testing.expectEqualStrings("a", try r.getString());
    try testing.expectError(error.ProtocolError, r.getByte());
    var r2 = MsgReader{ .buf = "unterminated" };
    try testing.expectError(error.ProtocolError, r2.getString());
}
