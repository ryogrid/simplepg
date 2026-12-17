//! Per-connection message loop: simple and extended query protocol state
//! machines (design/05 §3–§4), ported from PostgreSQL
//! `src/backend/tcop/postgres.c` (`PostgresMain` loop, `exec_simple_query`,
//! `exec_parse_message` / `exec_bind_message` / `exec_execute_message`).
//!
//! The dispatcher owns protocol state only:
//!
//! * framing/parsing via `libpq/protocol.zig`,
//! * the extended-protocol error rule — after an error, discard frontend
//!   messages until `Sync`, then send `ReadyForQuery` (PostgreSQL's
//!   `ignore_till_sync`),
//! * COPY-in sub-state: after the executor starts a COPY FROM STDIN, route
//!   `CopyData`/`CopyDone`/`CopyFail` to it until it finishes,
//! * turning elog error records into `ErrorResponse`.
//!
//! Actual execution is delegated to a `QueryExecutor` vtable implemented by
//! the coordinator (parser/planner/executor/catalogs); transport I/O is
//! delegated to a `Transport` vtable (socket in production, fake in tests).
//! The executor writes result messages (RowDescription/DataRow/
//! CommandComplete/...) into the `protocol.Buffer` it is handed; the
//! dispatcher appends `ReadyForQuery` at the points the protocol requires
//! and flushes through the transport.

const std = @import("std");
const protocol = @import("../libpq/protocol.zig");
const elog = @import("../utils/error/elog.zig");

const Allocator = std.mem.Allocator;
pub const PgError = elog.PgError;

// ---------------------------------------------------------------------------
// Transport (socket layer; PostgreSQL: pqcomm.c)
// ---------------------------------------------------------------------------

/// One raw frontend message with framing stripped. `body` is allocated
/// with the allocator passed to `readMessage` and owned by the caller.
pub const RawMessage = struct {
    msg_type: u8,
    body: []u8,
};

pub const Transport = struct {
    ctx: *anyopaque,
    /// Read one framed frontend message. Returns null on clean EOF
    /// (client disconnected). Length validation against
    /// `protocol.max_message_length` is the transport's job.
    readMessage: *const fn (ctx: *anyopaque, alloc: Allocator) anyerror!?RawMessage,
    /// Write all bytes (the dispatcher flushes at ReadyForQuery / Flush /
    /// end of each simple-query cycle).
    writeBuffer: *const fn (ctx: *anyopaque, bytes: []const u8) anyerror!void,
};

// ---------------------------------------------------------------------------
// Query executor interface (implemented by the coordinator)
// ---------------------------------------------------------------------------

/// Result of a simple-query or Execute call that may have started COPY IN.
pub const ExecOutcome = enum {
    /// Statement(s) finished; CommandComplete already written to `out`.
    complete,
    /// COPY FROM STDIN started; CopyInResponse already written to `out`.
    /// The dispatcher now forwards CopyData/CopyDone/CopyFail to the
    /// executor's copy hooks.
    copy_in,
    /// Execute hit its row limit; PortalSuspended already written (or the
    /// dispatcher writes it — see `execute` contract below).
    suspended,
};

pub const QueryExecutor = struct {
    ctx: *anyopaque,

    /// Simple query protocol: execute the (possibly multi-statement) SQL
    /// string, writing each statement's result sequence to `out`
    /// (RowDescription/DataRow*/CommandComplete, or EmptyQueryResponse for
    /// an empty string). Must NOT write ReadyForQuery — the dispatcher
    /// does, with `txStatus`. On error, return the elog error with the
    /// record filled; any partial output already in `out` is sent before
    /// the ErrorResponse, as in PostgreSQL.
    simpleQuery: *const fn (ctx: *anyopaque, sql: []const u8, out: *protocol.Buffer) PgError!ExecOutcome,

    /// Parse: analyze and store the named statement (empty name = unnamed,
    /// replaced). Dispatcher replies ParseComplete on success.
    parse: *const fn (ctx: *anyopaque, msg: protocol.ParseMsg) PgError!void,
    /// Bind: create/replace the named portal from the named statement.
    /// Dispatcher replies BindComplete on success.
    bind: *const fn (ctx: *anyopaque, msg: protocol.BindMsg) PgError!void,
    /// Describe statement: write ParameterDescription + RowDescription or
    /// NoData to `out`.
    describeStatement: *const fn (ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void,
    /// Describe portal: write RowDescription or NoData to `out`.
    describePortal: *const fn (ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void,
    /// Execute portal (max_rows 0 = unlimited): write DataRows and, on
    /// completion, CommandComplete; return `.suspended` (after writing
    /// PortalSuspended) if the row limit stopped execution mid-result, or
    /// `.copy_in` if COPY FROM STDIN started.
    execute: *const fn (ctx: *anyopaque, portal: []const u8, max_rows: i32, out: *protocol.Buffer) PgError!ExecOutcome,
    /// Close statement/portal. Closing a nonexistent name is not an error.
    closeStatement: *const fn (ctx: *anyopaque, name: []const u8) void,
    closePortal: *const fn (ctx: *anyopaque, name: []const u8) void,

    /// Current transaction status for ReadyForQuery ('I'/'T'/'E').
    txStatus: *const fn (ctx: *anyopaque) protocol.TxStatus,

    /// COPY IN hooks, required only if simpleQuery/execute can return
    /// `.copy_in`. `copyDone` finishes the COPY and writes CommandComplete
    /// ("COPY n") to `out`. On error from any hook the dispatcher reports
    /// it and drains remaining CopyData until CopyDone/CopyFail, matching
    /// PostgreSQL (design/05 §8).
    copyData: ?*const fn (ctx: *anyopaque, data: []const u8) PgError!void = null,
    copyDone: ?*const fn (ctx: *anyopaque, out: *protocol.Buffer) PgError!void = null,
    copyFail: ?*const fn (ctx: *anyopaque, message: []const u8, out: *protocol.Buffer) PgError!void = null,

    /// Called once when the session ends (Terminate or EOF): roll back any
    /// open transaction, release resources.
    terminate: ?*const fn (ctx: *anyopaque) void = null,
};

// ---------------------------------------------------------------------------
// Dispatcher
// ---------------------------------------------------------------------------

pub const Dispatcher = struct {
    alloc: Allocator,
    transport: Transport,
    executor: QueryExecutor,
    out: protocol.Buffer,
    /// Extended-protocol error recovery: discard until Sync.
    ignore_till_sync: bool = false,
    /// Inside COPY FROM STDIN started via simple query (ReadyForQuery is
    /// owed when COPY ends) vs via Execute (Sync is owed instead).
    copy_state: enum { none, simple, extended, draining_simple, draining_extended } = .none,
    /// Session is over (Terminate/EOF/FATAL).
    done: bool = false,

    pub fn init(alloc: Allocator, transport: Transport, executor: QueryExecutor) Dispatcher {
        return .{
            .alloc = alloc,
            .transport = transport,
            .executor = executor,
            .out = protocol.Buffer.init(alloc),
        };
    }

    pub fn deinit(self: *Dispatcher) void {
        self.out.deinit();
    }

    /// Run the message loop until Terminate, EOF, or a FATAL error.
    /// Transport errors propagate to the caller (connection teardown).
    pub fn run(self: *Dispatcher) anyerror!void {
        defer self.close();
        while (!self.done) {
            const raw = (try self.transport.readMessage(self.transport.ctx, self.alloc)) orelse break;
            defer self.alloc.free(raw.body);
            try self.handle(raw);
        }
    }

    /// Feed one already-read frontend message (used when the socket
    /// loop lives elsewhere, e.g. tcop/backend.zig's Handler).
    /// Returns true when the session is over (Terminate/FATAL).
    pub fn handleOne(self: *Dispatcher, msg_type: u8, body: []const u8) anyerror!bool {
        if (!self.done) try self.handle(.{ .msg_type = msg_type, .body = @constCast(body) });
        return self.done;
    }

    /// Session teardown hook (executor terminate). Idempotent.
    pub fn close(self: *Dispatcher) void {
        if (self.executor.terminate) |term| {
            term(self.executor.ctx);
            self.executor.terminate = null;
        }
    }

    fn flush(self: *Dispatcher) anyerror!void {
        if (self.out.items().len == 0) return;
        try self.transport.writeBuffer(self.transport.ctx, self.out.items());
        self.out.clear();
    }

    /// Append ErrorResponse for the current elog record and clear it.
    /// OutOfMemory without a record becomes SQLSTATE 53200.
    fn sendError(self: *Dispatcher, err: PgError) Allocator.Error!void {
        if (err == error.OutOfMemory) elog.noteOutOfMemory();
        try protocol.errorResponse(&self.out, elog.currentError());
        elog.flushErrorState();
    }

    /// Protocol violation: FATAL 08P01, ErrorResponse, close session
    /// (PostgreSQL: `ereport(FATAL, errcode(ERRCODE_PROTOCOL_VIOLATION))`).
    fn fatalProtocol(self: *Dispatcher, comptime fmt: []const u8, args: anytype) anyerror!void {
        const err = elog.ereportFatal(elog.makeSqlstate("08P01"), fmt, args);
        try self.sendError(err);
        try self.flush();
        self.done = true;
    }

    fn handle(self: *Dispatcher, raw: RawMessage) anyerror!void {
        // COPY IN sub-state takes precedence over everything: the client
        // is streaming data, and only CopyData/CopyDone/CopyFail (or a
        // disconnect) are meaningful. Even Terminate is data-plane here —
        // PostgreSQL treats unexpected messages during COPY as errors and
        // drains; we do the same via the draining states.
        if (self.copy_state != .none) return self.handleCopy(raw);

        const msg = protocol.parseFrontend(self.alloc, raw.msg_type, raw.body) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.InvalidMessage => return self.fatalProtocol(
                "invalid frontend message type {d}",
                .{raw.msg_type},
            ),
        };
        defer msg.deinit(self.alloc);

        // Error recovery: discard everything until Sync (Terminate still
        // ends the session). PostgreSQL: `ignore_till_sync` in postgres.c.
        if (self.ignore_till_sync) {
            switch (msg) {
                .sync => {
                    self.ignore_till_sync = false;
                    try protocol.readyForQuery(&self.out, self.executor.txStatus(self.executor.ctx));
                    try self.flush();
                },
                .terminate => self.done = true,
                else => {}, // discarded
            }
            return;
        }

        switch (msg) {
            .query => |sql| {
                const outcome = self.executor.simpleQuery(self.executor.ctx, sql, &self.out) catch |err| {
                    try self.sendError(err);
                    if (err == error.Fatal) {
                        try self.flush();
                        self.done = true;
                        return;
                    }
                    try protocol.readyForQuery(&self.out, self.executor.txStatus(self.executor.ctx));
                    return self.flush();
                };
                switch (outcome) {
                    .complete, .suspended => {
                        try protocol.readyForQuery(&self.out, self.executor.txStatus(self.executor.ctx));
                        try self.flush();
                    },
                    .copy_in => {
                        self.copy_state = .simple;
                        try self.flush(); // CopyInResponse must reach client
                    },
                }
            },
            .parse => |m| {
                self.executor.parse(self.executor.ctx, m) catch |err| return self.extendedError(err);
                try protocol.parseComplete(&self.out);
            },
            .bind => |m| {
                self.executor.bind(self.executor.ctx, m) catch |err| return self.extendedError(err);
                try protocol.bindComplete(&self.out);
            },
            .describe => |m| {
                const result = switch (m.kind) {
                    .statement => self.executor.describeStatement(self.executor.ctx, m.name, &self.out),
                    .portal => self.executor.describePortal(self.executor.ctx, m.name, &self.out),
                };
                result catch |err| return self.extendedError(err);
            },
            .execute => |m| {
                const outcome = self.executor.execute(self.executor.ctx, m.portal, m.max_rows, &self.out) catch |err|
                    return self.extendedError(err);
                if (outcome == .copy_in) {
                    self.copy_state = .extended;
                    try self.flush();
                }
                // .complete/.suspended: no reply beyond what the executor
                // wrote; ReadyForQuery comes at Sync.
            },
            .close => |m| {
                switch (m.kind) {
                    .statement => self.executor.closeStatement(self.executor.ctx, m.name),
                    .portal => self.executor.closePortal(self.executor.ctx, m.name),
                }
                try protocol.closeComplete(&self.out);
            },
            .sync => {
                try protocol.readyForQuery(&self.out, self.executor.txStatus(self.executor.ctx));
                try self.flush();
            },
            .flush => try self.flush(),
            .terminate => self.done = true,
            .copy_data, .copy_done, .copy_fail => {
                // COPY data outside COPY IN: protocol violation, but
                // recoverable like an extended-protocol error so a confused
                // client can resync at Sync.
                return self.extendedError(elog.ereportError(
                    elog.makeSqlstate("08P01"),
                    "COPY data received outside COPY IN",
                    .{},
                ));
            },
            .password => {
                // Trust auth never requests a password (design/05 §2).
                return self.extendedError(elog.ereportError(
                    elog.makeSqlstate("08P01"),
                    "unexpected PasswordMessage",
                    .{},
                ));
            },
        }
    }

    /// Error in an extended-protocol message: send ErrorResponse now,
    /// discard until Sync. FATAL closes the session immediately.
    fn extendedError(self: *Dispatcher, err: PgError) anyerror!void {
        try self.sendError(err);
        if (err == error.Fatal) {
            try self.flush();
            self.done = true;
            return;
        }
        self.ignore_till_sync = true;
        try self.flush();
    }

    fn handleCopy(self: *Dispatcher, raw: RawMessage) anyerror!void {
        const draining = self.copy_state == .draining_simple or self.copy_state == .draining_extended;
        switch (raw.msg_type) {
            'd' => {
                if (draining) return; // discard until CopyDone/CopyFail
                if (self.executor.copyData) |hook| {
                    hook(self.executor.ctx, raw.body) catch |err| {
                        try self.sendError(err);
                        if (err == error.Fatal) {
                            try self.flush();
                            self.done = true;
                            return;
                        }
                        // Report now, drain the rest of the stream
                        // (design/05 §8), finish at CopyDone/CopyFail.
                        self.copy_state = if (self.copy_state == .simple) .draining_simple else .draining_extended;
                        try self.flush();
                    };
                }
            },
            'c', 'f' => {
                const was_simple = self.copy_state == .simple or self.copy_state == .draining_simple;
                self.copy_state = .none;
                if (!draining) {
                    const result: PgError!void = if (raw.msg_type == 'c') blk: {
                        if (self.executor.copyDone) |hook| break :blk hook(self.executor.ctx, &self.out);
                        break :blk {};
                    } else blk: {
                        // CopyFail: client aborted; executor turns it into
                        // the COPY error (PostgreSQL: "COPY from stdin
                        // failed: ..."). Without a hook, synthesize it.
                        if (self.executor.copyFail) |hook| {
                            const text = std.mem.trimEnd(u8, raw.body, "\x00");
                            break :blk hook(self.executor.ctx, text, &self.out);
                        }
                        break :blk elog.ereportError(
                            elog.makeSqlstate("57014"),
                            "COPY from stdin failed",
                            .{},
                        );
                    };
                    result catch |err| {
                        try self.sendError(err);
                        if (err == error.Fatal) {
                            try self.flush();
                            self.done = true;
                            return;
                        }
                        if (!was_simple) self.ignore_till_sync = true;
                    };
                }
                if (was_simple) {
                    try protocol.readyForQuery(&self.out, self.executor.txStatus(self.executor.ctx));
                }
                try self.flush();
            },
            else => {
                // Unexpected message mid-COPY: error and drain, as
                // PostgreSQL does (CopyFrom checks message types).
                if (!draining) {
                    const err = elog.ereportError(
                        elog.makeSqlstate("08P01"),
                        "unexpected message type {d} during COPY",
                        .{raw.msg_type},
                    );
                    try self.sendError(err);
                    self.copy_state = if (self.copy_state == .simple) .draining_simple else .draining_extended;
                    try self.flush();
                }
            },
        }
    }
};

// ---------------------------------------------------------------------------
// Tests: stub executor answering SELECT 1, fake transport
// ---------------------------------------------------------------------------

const testing = std.testing;

/// Minimal executor: `select 1` (simple and prepared), empty query,
/// `select error` raises, `copy t from stdin` exercises COPY IN.
const Stub = struct {
    status: protocol.TxStatus = .idle,
    prepared: bool = false,
    bound: bool = false,
    copy_rows: usize = 0,
    terminated: bool = false,
    parse_calls: usize = 0,
    execute_calls: usize = 0,

    fn simpleQuery(ctx: *anyopaque, sql: []const u8, out: *protocol.Buffer) PgError!ExecOutcome {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        const trimmed = std.mem.trim(u8, sql, " \t\r\n;");
        if (trimmed.len == 0) {
            try protocol.emptyQueryResponse(out);
            return .complete;
        }
        if (std.ascii.eqlIgnoreCase(trimmed, "select 1")) {
            try writeSelect1(out);
            return .complete;
        }
        if (std.ascii.eqlIgnoreCase(trimmed, "select error")) {
            self.status = .failed_transaction;
            return elog.ereportError(.syntax_error, "syntax error at or near \"error\"", .{});
        }
        if (std.ascii.eqlIgnoreCase(trimmed, "copy t from stdin")) {
            self.copy_rows = 0;
            try protocol.copyInResponse(out, 0, &.{0});
            return .copy_in;
        }
        return elog.ereportError(.feature_not_supported, "stub: unsupported query", .{});
    }

    fn writeSelect1(out: *protocol.Buffer) PgError!void {
        try protocol.rowDescription(out, &.{.{ .name = "?column?", .type_oid = 23, .typlen = 4 }});
        try protocol.dataRow(out, &.{"1"});
        try protocol.commandComplete(out, "SELECT 1");
    }

    fn parse(ctx: *anyopaque, msg: protocol.ParseMsg) PgError!void {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        self.parse_calls += 1;
        if (std.mem.indexOf(u8, msg.query, "error") != null) {
            return elog.ereportError(.syntax_error, "syntax error", .{});
        }
        self.prepared = true;
    }

    fn bind(ctx: *anyopaque, msg: protocol.BindMsg) PgError!void {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        _ = msg;
        if (!self.prepared) return elog.ereportError(elog.makeSqlstate("26000"), "prepared statement does not exist", .{});
        self.bound = true;
    }

    fn describeStatement(ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void {
        _ = ctx;
        _ = name;
        try protocol.parameterDescription(out, &.{});
        try protocol.rowDescription(out, &.{.{ .name = "?column?", .type_oid = 23, .typlen = 4 }});
    }

    fn describePortal(ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void {
        _ = ctx;
        _ = name;
        try protocol.rowDescription(out, &.{.{ .name = "?column?", .type_oid = 23, .typlen = 4 }});
    }

    fn execute(ctx: *anyopaque, portal: []const u8, max_rows: i32, out: *protocol.Buffer) PgError!ExecOutcome {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        _ = portal;
        _ = max_rows;
        self.execute_calls += 1;
        if (!self.bound) return elog.ereportError(elog.makeSqlstate("34000"), "portal does not exist", .{});
        try protocol.dataRow(out, &.{"1"});
        try protocol.commandComplete(out, "SELECT 1");
        return .complete;
    }

    fn closeStatement(ctx: *anyopaque, name: []const u8) void {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        _ = name;
        self.prepared = false;
    }

    fn closePortal(ctx: *anyopaque, name: []const u8) void {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        _ = name;
        self.bound = false;
    }

    fn txStatus(ctx: *anyopaque) protocol.TxStatus {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        return self.status;
    }

    fn copyData(ctx: *anyopaque, data: []const u8) PgError!void {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        self.copy_rows += std.mem.count(u8, data, "\n");
    }

    fn copyDone(ctx: *anyopaque, out: *protocol.Buffer) PgError!void {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        var tmp: [32]u8 = undefined;
        const tag = std.fmt.bufPrint(&tmp, "COPY {d}", .{self.copy_rows}) catch unreachable;
        try protocol.commandComplete(out, tag);
    }

    fn copyFail(ctx: *anyopaque, message: []const u8, out: *protocol.Buffer) PgError!void {
        _ = ctx;
        _ = out;
        return elog.ereportError(elog.makeSqlstate("57014"), "COPY from stdin failed: {s}", .{message});
    }

    fn terminate(ctx: *anyopaque) void {
        const self: *Stub = @ptrCast(@alignCast(ctx));
        self.terminated = true;
    }

    fn executor(self: *Stub) QueryExecutor {
        return .{
            .ctx = self,
            .simpleQuery = simpleQuery,
            .parse = parse,
            .bind = bind,
            .describeStatement = describeStatement,
            .describePortal = describePortal,
            .execute = execute,
            .closeStatement = closeStatement,
            .closePortal = closePortal,
            .txStatus = txStatus,
            .copyData = copyData,
            .copyDone = copyDone,
            .copyFail = copyFail,
            .terminate = terminate,
        };
    }
};

/// Fake transport: scripted frontend messages in, captured backend bytes out.
const FakeTransport = struct {
    incoming: []const RawMessage,
    next: usize = 0,
    outgoing: std.ArrayListUnmanaged(u8) = .empty,
    alloc: Allocator,

    fn readMessage(ctx: *anyopaque, alloc: Allocator) anyerror!?RawMessage {
        const self: *FakeTransport = @ptrCast(@alignCast(ctx));
        if (self.next >= self.incoming.len) return null;
        const msg = self.incoming[self.next];
        self.next += 1;
        return .{ .msg_type = msg.msg_type, .body = try alloc.dupe(u8, msg.body) };
    }

    fn writeBuffer(ctx: *anyopaque, bytes: []const u8) anyerror!void {
        const self: *FakeTransport = @ptrCast(@alignCast(ctx));
        try self.outgoing.appendSlice(self.alloc, bytes);
    }

    fn transport(self: *FakeTransport) Transport {
        return .{ .ctx = self, .readMessage = readMessage, .writeBuffer = writeBuffer };
    }

    /// Backend message type bytes in order, e.g. "TDCZ".
    fn messageTypes(self: *const FakeTransport, buf: []u8) []const u8 {
        var n: usize = 0;
        var pos: usize = 0;
        const bytes = self.outgoing.items;
        while (pos + 5 <= bytes.len) {
            buf[n] = bytes[pos];
            n += 1;
            const len = std.mem.readInt(u32, bytes[pos + 1 ..][0..4], .big);
            pos += 1 + len;
        }
        std.debug.assert(pos == bytes.len);
        return buf[0..n];
    }
};

fn runScript(stub: *Stub, incoming: []const RawMessage) !FakeTransport {
    var fake = FakeTransport{ .incoming = incoming, .alloc = testing.allocator };
    var dispatcher = Dispatcher.init(testing.allocator, fake.transport(), stub.executor());
    defer dispatcher.deinit();
    try dispatcher.run();
    return fake;
}

test "dispatch: simple query SELECT 1 then Terminate" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var stub = Stub{};
    var fake = try runScript(&stub, &.{
        .{ .msg_type = 'Q', .body = @constCast("select 1\x00") },
        .{ .msg_type = 'X', .body = @constCast("") },
    });
    defer fake.outgoing.deinit(testing.allocator);

    var types_buf: [16]u8 = undefined;
    try testing.expectEqualStrings("TDCZ", fake.messageTypes(&types_buf));
    try testing.expect(stub.terminated);
    // ReadyForQuery status byte is 'I'.
    try testing.expectEqual(@as(u8, 'I'), fake.outgoing.items[fake.outgoing.items.len - 1]);
}

test "dispatch: empty query and simple-query error keep session usable" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var stub = Stub{};
    var fake = try runScript(&stub, &.{
        .{ .msg_type = 'Q', .body = @constCast("\x00") },
        .{ .msg_type = 'Q', .body = @constCast("select error\x00") },
        .{ .msg_type = 'Q', .body = @constCast("select 1\x00") },
        .{ .msg_type = 'X', .body = @constCast("") },
    });
    defer fake.outgoing.deinit(testing.allocator);

    var types_buf: [16]u8 = undefined;
    // EmptyQueryResponse+Ready, Error+Ready, then SELECT 1 normally.
    try testing.expectEqualStrings("IZEZTDCZ", fake.messageTypes(&types_buf));
    // The error's ReadyForQuery carried failed-transaction status 'E':
    // find the second 'Z' message body.
    const bytes = fake.outgoing.items;
    var pos: usize = 0;
    var z_count: usize = 0;
    while (pos + 5 <= bytes.len) {
        const len = std.mem.readInt(u32, bytes[pos + 1 ..][0..4], .big);
        if (bytes[pos] == 'Z') {
            z_count += 1;
            if (z_count == 2) try testing.expectEqual(@as(u8, 'E'), bytes[pos + 5]);
        }
        pos += 1 + len;
    }
    try testing.expect(std.mem.indexOf(u8, bytes, "42601") != null);
}

test "dispatch: extended Parse/Bind/Describe/Execute/Sync" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    // Build frontend bodies with the protocol Buffer helpers.
    var parse_body = protocol.Buffer.init(testing.allocator);
    defer parse_body.deinit();
    try parse_body.appendCString("");
    try parse_body.appendCString("select 1");
    try parse_body.appendInt16(0);

    var bind_body = protocol.Buffer.init(testing.allocator);
    defer bind_body.deinit();
    try bind_body.appendCString("");
    try bind_body.appendCString("");
    try bind_body.appendInt16(0); // param formats
    try bind_body.appendInt16(0); // params
    try bind_body.appendInt16(0); // result formats

    var describe_body = protocol.Buffer.init(testing.allocator);
    defer describe_body.deinit();
    try describe_body.appendByte('P');
    try describe_body.appendCString("");

    var execute_body = protocol.Buffer.init(testing.allocator);
    defer execute_body.deinit();
    try execute_body.appendCString("");
    try execute_body.appendInt32(0);

    var stub = Stub{};
    var fake = try runScript(&stub, &.{
        .{ .msg_type = 'P', .body = @constCast(parse_body.items()) },
        .{ .msg_type = 'B', .body = @constCast(bind_body.items()) },
        .{ .msg_type = 'D', .body = @constCast(describe_body.items()) },
        .{ .msg_type = 'E', .body = @constCast(execute_body.items()) },
        .{ .msg_type = 'S', .body = @constCast("") },
        .{ .msg_type = 'X', .body = @constCast("") },
    });
    defer fake.outgoing.deinit(testing.allocator);

    var types_buf: [16]u8 = undefined;
    // ParseComplete, BindComplete, RowDescription, DataRow,
    // CommandComplete, ReadyForQuery.
    try testing.expectEqualStrings("12TDCZ", fake.messageTypes(&types_buf));
    try testing.expectEqual(@as(usize, 1), stub.execute_calls);
}

test "dispatch: extended error discards until Sync, then recovers" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var bad_parse = protocol.Buffer.init(testing.allocator);
    defer bad_parse.deinit();
    try bad_parse.appendCString("");
    try bad_parse.appendCString("select error");
    try bad_parse.appendInt16(0);

    var good_parse = protocol.Buffer.init(testing.allocator);
    defer good_parse.deinit();
    try good_parse.appendCString("");
    try good_parse.appendCString("select 1");
    try good_parse.appendInt16(0);

    var bind_body = protocol.Buffer.init(testing.allocator);
    defer bind_body.deinit();
    try bind_body.appendCString("");
    try bind_body.appendCString("");
    try bind_body.appendInt16(0);
    try bind_body.appendInt16(0);
    try bind_body.appendInt16(0);

    var execute_body = protocol.Buffer.init(testing.allocator);
    defer execute_body.deinit();
    try execute_body.appendCString("");
    try execute_body.appendInt32(0);

    var stub = Stub{};
    var fake = try runScript(&stub, &.{
        .{ .msg_type = 'P', .body = @constCast(bad_parse.items()) }, // errors
        .{ .msg_type = 'B', .body = @constCast(bind_body.items()) }, // discarded
        .{ .msg_type = 'E', .body = @constCast(execute_body.items()) }, // discarded
        .{ .msg_type = 'S', .body = @constCast("") }, // ReadyForQuery
        .{ .msg_type = 'P', .body = @constCast(good_parse.items()) }, // works again
        .{ .msg_type = 'S', .body = @constCast("") },
        .{ .msg_type = 'X', .body = @constCast("") },
    });
    defer fake.outgoing.deinit(testing.allocator);

    var types_buf: [16]u8 = undefined;
    // Error, Ready, ParseComplete, Ready. Bind/Execute never ran.
    try testing.expectEqualStrings("EZ1Z", fake.messageTypes(&types_buf));
    try testing.expectEqual(@as(usize, 0), stub.execute_calls);
    try testing.expectEqual(@as(usize, 2), stub.parse_calls);
}

test "dispatch: COPY IN via simple query streams CopyData to executor" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var stub = Stub{};
    var fake = try runScript(&stub, &.{
        .{ .msg_type = 'Q', .body = @constCast("copy t from stdin\x00") },
        .{ .msg_type = 'd', .body = @constCast("1\n2\n") },
        .{ .msg_type = 'd', .body = @constCast("3\n") },
        .{ .msg_type = 'c', .body = @constCast("") },
        .{ .msg_type = 'Q', .body = @constCast("select 1\x00") },
        .{ .msg_type = 'X', .body = @constCast("") },
    });
    defer fake.outgoing.deinit(testing.allocator);

    var types_buf: [16]u8 = undefined;
    // CopyInResponse, CommandComplete(COPY 3), Ready, then SELECT 1.
    try testing.expectEqualStrings("GCZTDCZ", fake.messageTypes(&types_buf));
    try testing.expect(std.mem.indexOf(u8, fake.outgoing.items, "COPY 3") != null);
}

test "dispatch: malformed frontend message is FATAL and closes session" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var stub = Stub{};
    var fake = try runScript(&stub, &.{
        .{ .msg_type = 'Q', .body = @constCast("select 1") }, // no NUL
        .{ .msg_type = 'Q', .body = @constCast("select 1\x00") }, // never read
    });
    defer fake.outgoing.deinit(testing.allocator);

    var types_buf: [16]u8 = undefined;
    try testing.expectEqualStrings("E", fake.messageTypes(&types_buf));
    try testing.expect(std.mem.indexOf(u8, fake.outgoing.items, "08P01") != null);
    try testing.expect(std.mem.indexOf(u8, fake.outgoing.items, "FATAL") != null);
    try testing.expect(stub.terminated);
}
