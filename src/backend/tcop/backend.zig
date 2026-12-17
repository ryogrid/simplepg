//! Per-backend thread state and connection startup.
//!
//! Port of the startup half of PostgreSQL's `src/backend/tcop/postgres.c`
//! (`PostgresMain` up to the message loop) and `src/backend/libpq/auth.c`
//! under trust authentication, per design/01-architecture.md sections
//! 2/4 and design/05-wire-protocol-and-clients.md sections 1-2, 5:
//!
//!   - one thread per connection; `Backend` is the thread's state and
//!     is reachable via the thread-local `current` (PostgreSQL's
//!     process globals MyProc/MyBackendId collapse into this);
//!   - startup packet: protocol 3.0/3.2, `_pq_` extension parameters
//!     answered with NegotiateProtocolVersion, SSLRequest/GSSENCRequest
//!     rejected with 'N', CancelRequest dispatched to the postmaster
//!     registry via callback;
//!   - trust auth: AuthenticationOk immediately (owner decision D7);
//!   - ParameterStatus set, BackendKeyData (synthetic PID = registry
//!     slot, random 32-bit cancel key), ReadyForQuery;
//!   - then the socket is handed to a `Handler` (vtable) that owns the
//!     message loop. The default handler answers every query-bearing
//!     message with feature_not_supported until the protocol module
//!     (Phase 2 part B) plugs in.
//!
//! Role/database existence checks against pg_authid/pg_database
//! (design/05 section 1 step 3) wait for catalogs (Phase 3); until
//! then any user/database name is accepted under trust.
//!
//! Run `zig test backend.zig`.

const std = @import("std");
const pqcomm = @import("../libpq/pqcomm.zig");
const guc = @import("../utils/misc/guc.zig");
const elog = @import("../utils/error/elog.zig");
const assert = std.debug.assert;

// Protocol codes (PostgreSQL src/include/libpq/pqcomm.h).
pub const protocol_v3: u32 = 196608; // 3.0
pub const cancel_request_code: u32 = 80877102;
pub const ssl_request_code: u32 = 80877103;
pub const gssenc_request_code: u32 = 80877104;

/// Newest protocol minor version we implement. PG 18+ clients ask for
/// 3.2; we negotiate down to 3.0 (design/05 section 1).
pub const supported_minor: u16 = 0;

// SQLSTATEs not yet in elog's table.
const sqlstate_protocol_violation = elog.makeSqlstate("08P01");
const sqlstate_undefined_object = elog.makeSqlstate("42704");
const sqlstate_invalid_parameter_value = elog.makeSqlstate("22023");

pub const Param = struct {
    name: []const u8,
    value: []const u8,
};

/// Parsed startup packet body (everything after the length field).
/// Slices borrow from the packet buffer.
pub const StartupPacket = union(enum) {
    startup: struct {
        major: u16,
        minor: u16,
        params: []const Param,
    },
    cancel: struct {
        pid: i32,
        key: i32,
    },
    ssl_request,
    gssenc_request,
};

pub const ParseError = error{ ProtocolError, OutOfMemory };

/// Parse a startup packet body into `params_out` (caller-owned list,
/// reset by this function). Pure function over bytes; unit-tested.
pub fn parseStartupPacket(
    allocator: std.mem.Allocator,
    body: []const u8,
    params_out: *std.ArrayList(Param),
) ParseError!StartupPacket {
    if (body.len < 4) return error.ProtocolError;
    const code = std.mem.readInt(u32, body[0..4], .big);
    switch (code) {
        ssl_request_code => return .ssl_request,
        gssenc_request_code => return .gssenc_request,
        cancel_request_code => {
            // pid + secret key; 3.2 allows longer keys, we accept and
            // compare the first 4 bytes (our keys are 4 bytes).
            if (body.len < 12) return error.ProtocolError;
            return .{ .cancel = .{
                .pid = std.mem.readInt(i32, body[4..8], .big),
                .key = std.mem.readInt(i32, body[8..12], .big),
            } };
        },
        else => {},
    }
    const major: u16 = @intCast(code >> 16);
    const minor: u16 = @intCast(code & 0xffff);
    params_out.clearRetainingCapacity();
    var r = pqcomm.MsgReader{ .buf = body[4..] };
    while (true) {
        const name = r.getString() catch return error.ProtocolError;
        if (name.len == 0) break; // empty name terminates the list
        const value = r.getString() catch return error.ProtocolError;
        try params_out.append(allocator, .{ .name = name, .value = value });
    }
    return .{ .startup = .{ .major = major, .minor = minor, .params = params_out.items } };
}

pub fn findParam(params: []const Param, name: []const u8) ?[]const u8 {
    for (params) |p| {
        if (std.mem.eql(u8, p.name, name)) return p.value;
    }
    return null;
}

/// Per-backend thread state. Allocated by the postmaster before spawn,
/// owned by the backend thread until it exits.
pub const Backend = struct {
    allocator: std.mem.Allocator,
    conn: pqcomm.Conn,
    /// Synthetic PID sent in BackendKeyData (= registry slot id).
    pid: i32,
    cancel_key: i32,
    /// Set by a CancelRequest naming this backend (design/05 section 5);
    /// the executor polls it at interrupt check points.
    cancel_requested: std.atomic.Value(bool) = .init(false),
    /// Set on postmaster shutdown; message loop exits at next boundary
    /// (the socket is also shutdown() to unblock a parked read).
    terminate_requested: std.atomic.Value(bool) = .init(false),

    /// False when max_connections was already reached at accept time:
    /// the connection is still serviced far enough to dispatch a
    /// CancelRequest, but a real startup gets FATAL 53300, as in
    /// PostgreSQL (which checks in the backend, not the postmaster).
    admitted: bool = true,

    session: guc.Session,
    user_name: []const u8 = "",
    database_name: []const u8 = "",
    application_name: []const u8 = "",
    /// ReadyForQuery transaction status byte: 'I', 'T', or 'E'.
    tx_status: u8 = 'I',
    /// Handler-owned per-connection state (set on first message,
    /// released from Handler.on_close).
    handler_state: ?*anyopaque = null,

    pub fn init(
        allocator: std.mem.Allocator,
        fd: std.posix.fd_t,
        pid: i32,
        cancel_key: i32,
        shared_guc: *guc.Shared,
    ) Backend {
        return .{
            .allocator = allocator,
            .conn = pqcomm.Conn.init(allocator, fd),
            .pid = pid,
            .cancel_key = cancel_key,
            .session = guc.Session.init(allocator, shared_guc),
        };
    }

    pub fn deinit(self: *Backend) void {
        self.conn.deinit();
        self.session.deinit();
        if (self.user_name.len > 0) self.allocator.free(self.user_name);
        if (self.database_name.len > 0) self.allocator.free(self.database_name);
        if (self.application_name.len > 0) self.allocator.free(self.application_name);
    }

    pub fn requestCancel(self: *Backend) void {
        self.cancel_requested.store(true, .release);
    }

    pub fn requestTerminate(self: *Backend) void {
        self.terminate_requested.store(true, .release);
        self.conn.shutdownFd();
    }

    /// Send an ErrorResponse ('E') or NoticeResponse ('N') from fields.
    pub fn sendErrorFields(
        self: *Backend,
        msg_type: u8,
        severity: []const u8,
        sqlstate: elog.Sqlstate,
        message: []const u8,
    ) pqcomm.Error!void {
        var msg = pqcomm.MsgBuilder.init(self.allocator);
        defer msg.deinit();
        try msg.putByte('S');
        try msg.putString(severity);
        try msg.putByte('V');
        try msg.putString(severity);
        try msg.putByte('C');
        try msg.putString(sqlstate.asSlice());
        try msg.putByte('M');
        try msg.putString(message);
        try msg.putByte(0);
        try msg.send(&self.conn, msg_type);
    }

    /// Send ErrorResponse from the thread-local ErrorData (elog).
    pub fn sendCurrentError(self: *Backend) pqcomm.Error!void {
        const edata = elog.currentError();
        var msg = pqcomm.MsgBuilder.init(self.allocator);
        defer msg.deinit();
        try msg.putByte('S');
        try msg.putString(edata.elevel.name());
        try msg.putByte('V');
        try msg.putString(edata.elevel.name());
        try msg.putByte('C');
        try msg.putString(edata.sqlstate.asSlice());
        try msg.putByte('M');
        try msg.putString(edata.message());
        if (edata.detail()) |d| {
            try msg.putByte('D');
            try msg.putString(d);
        }
        if (edata.hint()) |h| {
            try msg.putByte('H');
            try msg.putString(h);
        }
        if (edata.cursorpos != 0) {
            var tmp: [16]u8 = undefined;
            const s = std.fmt.bufPrint(&tmp, "{d}", .{edata.cursorpos}) catch unreachable;
            try msg.putByte('P');
            try msg.putString(s);
        }
        try msg.putByte(0);
        try msg.send(&self.conn, 'E');
    }

    pub fn sendReadyForQuery(self: *Backend) pqcomm.Error!void {
        try self.conn.writeMessage('Z', &[_]u8{self.tx_status});
    }

    pub fn sendParameterStatus(self: *Backend, name: []const u8, value: []const u8) pqcomm.Error!void {
        var msg = pqcomm.MsgBuilder.init(self.allocator);
        defer msg.deinit();
        try msg.putString(name);
        try msg.putString(value);
        try msg.send(&self.conn, 'S');
    }
};

/// The calling thread's backend (null outside backend threads).
pub threadlocal var current: ?*Backend = null;

/// Message-loop plug-in. The protocol module implements this; the
/// default handler below is the Phase 2A placeholder.
pub const Handler = struct {
    ctx: *anyopaque,
    /// Handle one frontend message. Return .terminate to end the
    /// session (Terminate message, fatal error). Errors other than
    /// connection loss are the handler's to convert into
    /// ErrorResponse; returning an error ends the session.
    handle_message: *const fn (ctx: *anyopaque, backend: *Backend, msg_type: u8, payload: []const u8) anyerror!Action,
    /// Called once when serve() returns for a started session
    /// (Terminate, EOF, or shutdown): release handler_state.
    on_close: ?*const fn (ctx: *anyopaque, backend: *Backend) void = null,

    pub const Action = enum { continue_session, terminate };
};

var default_ctx: u8 = 0;

/// Placeholder handler: every query-bearing message gets
/// feature_not_supported (0A000); ReadyForQuery follows simple Query
/// and Sync, matching the points where PostgreSQL sends it.
pub const default_handler = Handler{
    .ctx = &default_ctx,
    .handle_message = defaultHandleMessage,
};

fn defaultHandleMessage(_: *anyopaque, backend: *Backend, msg_type: u8, _: []const u8) anyerror!Handler.Action {
    switch (msg_type) {
        'X' => return .terminate,
        'Q', 'P', 'B', 'D', 'E', 'C', 'F', 'd', 'c', 'f' => {
            try backend.sendErrorFields(
                'E',
                "ERROR",
                elog.Sqlstate.feature_not_supported,
                "query execution is not implemented yet",
            );
            if (msg_type == 'Q') try backend.sendReadyForQuery();
            try backend.conn.flush();
        },
        'S' => {
            try backend.sendReadyForQuery();
            try backend.conn.flush();
        },
        'H' => try backend.conn.flush(),
        else => {
            // Unknown frontend message: PostgreSQL treats this as fatal.
            try backend.sendErrorFields(
                'E',
                "FATAL",
                sqlstate_protocol_violation,
                "invalid frontend message type",
            );
            try backend.conn.flush();
            return .terminate;
        },
    }
    return .continue_session;
}

/// Callback into the postmaster registry for CancelRequest dispatch.
pub const CancelDispatcher = struct {
    ctx: *anyopaque,
    /// Returns true if a live backend matched (pid, key).
    dispatch: *const fn (ctx: *anyopaque, pid: i32, key: i32) bool,
};

pub const ServeError = pqcomm.Error || error{StartupRejected};

/// Run one connection end to end on the calling (backend) thread:
/// startup negotiation, trust auth, parameter status, then the
/// handler's message loop until Terminate/EOF/shutdown. The caller
/// (postmaster) owns `backend` and calls deinit after this returns.
pub fn serve(backend: *Backend, handler: Handler, cancel: ?CancelDispatcher) void {
    current = backend;
    guc.current = &backend.session;
    defer {
        current = null;
        guc.current = null;
    }
    serveInner(backend, handler, cancel) catch {};
}

fn serveInner(backend: *Backend, handler: Handler, cancel: ?CancelDispatcher) ServeError!void {
    const alloc = backend.allocator;
    var params: std.ArrayList(Param) = .empty;
    defer params.deinit(alloc);

    // Startup phase: SSL/GSS requests may precede the real packet.
    // The packet body must outlive the loop (param slices borrow from
    // it), so it is freed manually, not with a loop-scoped defer.
    var packet_body: ?[]u8 = null;
    defer if (packet_body) |b| alloc.free(b);
    const startup = while (true) {
        var len_buf: [4]u8 = undefined;
        try backend.conn.readExact(&len_buf);
        const total_len = std.mem.readInt(u32, &len_buf, .big);
        if (total_len < 8 or total_len > pqcomm.max_startup_packet_size) {
            try fatal(backend, sqlstate_protocol_violation, "invalid length of startup packet");
            return error.StartupRejected;
        }
        if (packet_body) |b| alloc.free(b);
        const body = try alloc.alloc(u8, total_len - 4);
        packet_body = body;
        try backend.conn.readExact(body);
        const packet = parseStartupPacket(alloc, body, &params) catch {
            try fatal(backend, sqlstate_protocol_violation, "invalid startup packet layout");
            return error.StartupRejected;
        };
        switch (packet) {
            .ssl_request, .gssenc_request => {
                // No TLS/GSS (design/05 section 1): single-byte 'N',
                // then the client retries with a plain startup packet.
                try backend.conn.writeAll("N");
                try backend.conn.flush();
                continue;
            },
            .cancel => |c| {
                if (cancel) |d| _ = d.dispatch(d.ctx, c.pid, c.key);
                return; // cancel connections close without a reply
            },
            .startup => |s| break s,
        }
    };

    if (!backend.admitted) {
        try fatal(backend, elog.Sqlstate.too_many_connections, "sorry, too many clients already");
        return error.StartupRejected;
    }
    if (startup.major != 3) {
        try fatal(backend, elog.Sqlstate.feature_not_supported, "unsupported frontend protocol");
        return error.StartupRejected;
    }

    // Negotiate down to 3.0 when the client asked for more, listing
    // the _pq_ extension options we do not recognize (all of them).
    if (startup.minor > supported_minor or hasPqExtension(startup.params)) {
        var msg = pqcomm.MsgBuilder.init(alloc);
        defer msg.deinit();
        try msg.putInt32(supported_minor);
        var count: i32 = 0;
        for (startup.params) |p| {
            if (std.mem.startsWith(u8, p.name, "_pq_")) count += 1;
        }
        try msg.putInt32(count);
        for (startup.params) |p| {
            if (std.mem.startsWith(u8, p.name, "_pq_")) try msg.putString(p.name);
        }
        try msg.send(&backend.conn, 'v'); // NegotiateProtocolVersion
    }

    const user = findParam(startup.params, "user") orelse {
        try fatal(backend, elog.Sqlstate.invalid_authorization_specification, "no PostgreSQL user name specified in startup packet");
        return error.StartupRejected;
    };
    backend.user_name = try alloc.dupe(u8, user);
    backend.database_name = try alloc.dupe(u8, findParam(startup.params, "database") orelse user);
    if (findParam(startup.params, "application_name")) |app| {
        backend.application_name = try alloc.dupe(u8, app);
    }
    try applyStartupParams(backend, startup.params);

    // Trust authentication (D7): AuthenticationOk, no password exchange.
    {
        var msg = pqcomm.MsgBuilder.init(alloc);
        defer msg.deinit();
        try msg.putInt32(0);
        try msg.send(&backend.conn, 'R');
    }
    try sendParameterStatusSet(backend);
    {
        var msg = pqcomm.MsgBuilder.init(alloc);
        defer msg.deinit();
        try msg.putInt32(backend.pid);
        try msg.putInt32(backend.cancel_key);
        try msg.send(&backend.conn, 'K'); // BackendKeyData
    }
    try backend.sendReadyForQuery();
    try backend.conn.flush();

    // Message loop.
    defer if (handler.on_close) |on_close| on_close(handler.ctx, backend);
    while (!backend.terminate_requested.load(.acquire)) {
        const message = backend.conn.readMessage(pqcomm.max_message_size) catch return;
        defer alloc.free(message.payload);
        const action = handler.handle_message(handler.ctx, backend, message.msg_type, message.payload) catch return;
        if (action == .terminate) return;
    }
}

fn hasPqExtension(params: []const Param) bool {
    for (params) |p| {
        if (std.mem.startsWith(u8, p.name, "_pq_")) return true;
    }
    return false;
}

/// Apply startup-packet parameters that map onto session GUCs.
/// Unknown parameters are fatal, as in PostgreSQL, except dotted
/// custom-variable-class names which are accepted and ignored.
fn applyStartupParams(backend: *Backend, params: []const Param) ServeError!void {
    for (params) |p| {
        if (std.mem.eql(u8, p.name, "user") or
            std.mem.eql(u8, p.name, "database") or
            std.mem.eql(u8, p.name, "application_name") or
            std.mem.eql(u8, p.name, "replication") or
            std.mem.startsWith(u8, p.name, "_pq_"))
        {
            continue;
        }
        if (std.mem.eql(u8, p.name, "options")) {
            try applyOptions(backend, p.value);
            continue;
        }
        // Startup names use PostgreSQL's canonical GUC spellings;
        // DateStyle/TimeZone map to our lowercase definitions.
        const guc_name = if (std.ascii.eqlIgnoreCase(p.name, "DateStyle"))
            "datestyle"
        else if (std.ascii.eqlIgnoreCase(p.name, "TimeZone"))
            "timezone"
        else
            p.name;
        backend.session.set(guc_name, p.value) catch |err| switch (err) {
            error.UnknownVariable => {
                if (std.mem.indexOfScalar(u8, p.name, '.') != null) continue;
                var tmp: [256]u8 = undefined;
                const m = std.fmt.bufPrint(&tmp, "unrecognized configuration parameter \"{s}\"", .{p.name}) catch "unrecognized configuration parameter";
                try fatal(backend, sqlstate_undefined_object, m);
                return error.StartupRejected;
            },
            else => {
                var tmp: [256]u8 = undefined;
                const m = std.fmt.bufPrint(&tmp, "invalid value for parameter \"{s}\": \"{s}\"", .{ p.name, p.value }) catch "invalid parameter value";
                try fatal(backend, sqlstate_invalid_parameter_value, m);
                return error.StartupRejected;
            },
        };
    }
}

/// `options` startup parameter: space-separated `-c name=value` pairs
/// (the only form psql/pgbench generate).
fn applyOptions(backend: *Backend, options: []const u8) ServeError!void {
    var it = std.mem.tokenizeAny(u8, options, " \t");
    while (it.next()) |tok| {
        if (!std.mem.eql(u8, tok, "-c")) continue;
        const pair = it.next() orelse break;
        const eq = std.mem.indexOfScalar(u8, pair, '=') orelse continue;
        const name = pair[0..eq];
        const value = pair[eq + 1 ..];
        backend.session.set(name, value) catch {
            if (std.mem.indexOfScalar(u8, name, '.') != null) continue;
            var tmp: [256]u8 = undefined;
            const m = std.fmt.bufPrint(&tmp, "unrecognized configuration parameter \"{s}\"", .{name}) catch "unrecognized configuration parameter";
            try fatal(backend, sqlstate_undefined_object, m);
            return error.StartupRejected;
        };
    }
}

/// ParameterStatus set libpq tracks (design/05 section 1 step 5).
fn sendParameterStatusSet(backend: *Backend) pqcomm.Error!void {
    const s = &backend.session;
    try backend.sendParameterStatus("server_version", s.getString("server_version"));
    try backend.sendParameterStatus("server_encoding", s.getString("server_encoding"));
    try backend.sendParameterStatus("client_encoding", s.getString("client_encoding"));
    try backend.sendParameterStatus("application_name", backend.application_name);
    try backend.sendParameterStatus("default_transaction_read_only", "off");
    try backend.sendParameterStatus("in_hot_standby", "off");
    try backend.sendParameterStatus("is_superuser", "on");
    try backend.sendParameterStatus("session_authorization", backend.user_name);
    try backend.sendParameterStatus("DateStyle", s.getString("datestyle"));
    try backend.sendParameterStatus("IntervalStyle", "postgres");
    try backend.sendParameterStatus("TimeZone", s.getString("timezone"));
    try backend.sendParameterStatus("integer_datetimes", if (s.getBool("integer_datetimes")) "on" else "off");
    try backend.sendParameterStatus("standard_conforming_strings", if (s.getBool("standard_conforming_strings")) "on" else "off");
}

fn fatal(backend: *Backend, sqlstate: elog.Sqlstate, message: []const u8) pqcomm.Error!void {
    try backend.sendErrorFields('E', "FATAL", sqlstate, message);
    try backend.conn.flush();
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

fn buildStartupBody(alloc: std.mem.Allocator, code: u32, params: []const Param) ![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    errdefer buf.deinit(alloc);
    var tmp: [4]u8 = undefined;
    std.mem.writeInt(u32, &tmp, code, .big);
    try buf.appendSlice(alloc, &tmp);
    for (params) |p| {
        try buf.appendSlice(alloc, p.name);
        try buf.append(alloc, 0);
        try buf.appendSlice(alloc, p.value);
        try buf.append(alloc, 0);
    }
    try buf.append(alloc, 0);
    return buf.toOwnedSlice(alloc);
}

test "parse startup packet 3.0" {
    const body = try buildStartupBody(testing.allocator, protocol_v3, &.{
        .{ .name = "user", .value = "ryo" },
        .{ .name = "database", .value = "postgres" },
    });
    defer testing.allocator.free(body);
    var params: std.ArrayList(Param) = .empty;
    defer params.deinit(testing.allocator);
    const packet = try parseStartupPacket(testing.allocator, body, &params);
    try testing.expectEqual(@as(u16, 3), packet.startup.major);
    try testing.expectEqual(@as(u16, 0), packet.startup.minor);
    try testing.expectEqualStrings("ryo", findParam(packet.startup.params, "user").?);
    try testing.expectEqualStrings("postgres", findParam(packet.startup.params, "database").?);
}

test "parse startup packet 3.2 with _pq_ extension" {
    const body = try buildStartupBody(testing.allocator, (3 << 16) | 2, &.{
        .{ .name = "user", .value = "ryo" },
        .{ .name = "_pq_.protocol_negotiation", .value = "1" },
    });
    defer testing.allocator.free(body);
    var params: std.ArrayList(Param) = .empty;
    defer params.deinit(testing.allocator);
    const packet = try parseStartupPacket(testing.allocator, body, &params);
    try testing.expectEqual(@as(u16, 2), packet.startup.minor);
    try testing.expect(hasPqExtension(packet.startup.params));
}

test "parse ssl/gss/cancel codes" {
    var params: std.ArrayList(Param) = .empty;
    defer params.deinit(testing.allocator);
    var body: [12]u8 = undefined;
    std.mem.writeInt(u32, body[0..4], ssl_request_code, .big);
    try testing.expectEqual(StartupPacket.ssl_request, try parseStartupPacket(testing.allocator, body[0..4], &params));
    std.mem.writeInt(u32, body[0..4], gssenc_request_code, .big);
    try testing.expectEqual(StartupPacket.gssenc_request, try parseStartupPacket(testing.allocator, body[0..4], &params));
    std.mem.writeInt(u32, body[0..4], cancel_request_code, .big);
    std.mem.writeInt(i32, body[4..8], 4242, .big);
    std.mem.writeInt(i32, body[8..12], -777, .big);
    const packet = try parseStartupPacket(testing.allocator, &body, &params);
    try testing.expectEqual(@as(i32, 4242), packet.cancel.pid);
    try testing.expectEqual(@as(i32, -777), packet.cancel.key);
}

test "malformed startup packets rejected" {
    var params: std.ArrayList(Param) = .empty;
    defer params.deinit(testing.allocator);
    try testing.expectError(error.ProtocolError, parseStartupPacket(testing.allocator, &[_]u8{ 0, 3 }, &params));
    // Unterminated parameter name.
    var body: [8]u8 = undefined;
    std.mem.writeInt(u32, body[0..4], protocol_v3, .big);
    @memcpy(body[4..8], "user");
    try testing.expectError(error.ProtocolError, parseStartupPacket(testing.allocator, &body, &params));
}
