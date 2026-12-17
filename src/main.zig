// simplepg entry point.
//
// Mirrors PostgreSQL's src/backend/main/main.c dispatch. Default action
// (Phase 2): start the postmaster with GUC defaults port=5432,
// listen_addresses=localhost, unix_socket_directories=/tmp, serving
// each backend thread through tcop/backend.zig + tcop/dispatch.zig
// with the Phase 2 stub executor (tcop/stub_executor.zig).
//
// Options: -p PORT, -k DIR (unix socket directory, "" disables),
// -c name=value (any GUC), --help, --version.

const std = @import("std");
const parser = @import("backend/parser/parser.zig");
const postmaster_mod = @import("backend/postmaster/postmaster.zig");
const backend_mod = @import("backend/tcop/backend.zig");
const dispatch = @import("backend/tcop/dispatch.zig");
const stub_mod = @import("backend/tcop/stub_executor.zig");
const guc = @import("backend/utils/misc/guc.zig");

pub const version_string = "simplepg 19.0-compatible development build";

const usage =
    \\Usage: simplepg [OPTION]...
    \\
    \\Options:
    \\  -p PORT        TCP port to listen on (default 5432)
    \\  -k DIR         Unix-domain socket directory (default /tmp, "" disables)
    \\  -c name=value  set a configuration parameter
    \\  --help         show this help, then exit
    \\  --version      output version information, then exit
    \\
    \\simplepg is a port of the PostgreSQL 19.0 core to Zig.
    \\
;

// -- per-connection bridge: pqcomm Conn <-> dispatch.Transport -----------

const ConnState = struct {
    backend: *backend_mod.Backend,
    stub: stub_mod.StubExecutor,
    dispatcher: dispatch.Dispatcher,

    fn transport(self: *ConnState) dispatch.Transport {
        return .{ .ctx = self, .readMessage = readMessage, .writeBuffer = writeBuffer };
    }

    // The socket loop lives in backend.serve; messages are fed via
    // Dispatcher.handleOne, so the transport never reads.
    fn readMessage(_: *anyopaque, _: std.mem.Allocator) anyerror!?dispatch.RawMessage {
        return null;
    }

    fn writeBuffer(ctx: *anyopaque, bytes: []const u8) anyerror!void {
        const self: *ConnState = @ptrCast(@alignCast(ctx));
        try self.backend.conn.writeAll(bytes);
        try self.backend.conn.flush();
    }
};

var handler_ctx: u8 = 0;

const server_handler = backend_mod.Handler{
    .ctx = &handler_ctx,
    .handle_message = handleMessage,
    .on_close = onClose,
};

fn handleMessage(_: *anyopaque, backend: *backend_mod.Backend, msg_type: u8, payload: []const u8) anyerror!backend_mod.Handler.Action {
    const state = try connState(backend);
    const done = try state.dispatcher.handleOne(msg_type, payload);
    // Keep Backend.tx_status in sync for any ReadyForQuery the
    // startup path might still send.
    backend.tx_status = @intFromEnum(state.stub.status);
    return if (done) .terminate else .continue_session;
}

fn connState(backend: *backend_mod.Backend) !*ConnState {
    if (backend.handler_state) |p| return @ptrCast(@alignCast(p));
    const alloc = backend.allocator;
    const state = try alloc.create(ConnState);
    state.backend = backend;
    state.stub = stub_mod.StubExecutor.init(alloc, &backend.session);
    state.stub.user_name = backend.user_name;
    state.stub.database_name = backend.database_name;
    state.dispatcher = dispatch.Dispatcher.init(alloc, state.transport(), state.stub.executor());
    backend.handler_state = state;
    return state;
}

fn onClose(_: *anyopaque, backend: *backend_mod.Backend) void {
    const p = backend.handler_state orelse return;
    backend.handler_state = null;
    const state: *ConnState = @ptrCast(@alignCast(p));
    state.dispatcher.close();
    state.dispatcher.deinit();
    state.stub.deinit();
    backend.allocator.destroy(state);
}

// -- main ------------------------------------------------------------------

pub fn main(init: std.process.Init) !void {
    const alloc = std.heap.smp_allocator;
    var args = init.minimal.args.iterate();
    _ = args.skip(); // argv[0]

    var stdout_buffer: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(init.io, &stdout_buffer);
    const stdout = &stdout_writer.interface;
    defer stdout.flush() catch {};

    var shared = guc.Shared.init(alloc);
    defer shared.deinit();
    // GUC defaults for the server (design/05): unix sockets in /tmp
    // unless overridden; port/listen_addresses boot values already
    // are 5432/localhost.
    shared.applyConfigValue("unix_socket_directories", "/tmp", true) catch unreachable;

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-V")) {
            try stdout.print("{s}\n", .{version_string});
            return;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "-?")) {
            try stdout.writeAll(usage);
            return;
        } else if (std.mem.eql(u8, arg, "-p")) {
            const value = args.next() orelse return usageError(init, "-p requires a port number");
            shared.applyConfigValue("port", value, true) catch
                return usageError(init, "invalid port number");
        } else if (std.mem.eql(u8, arg, "-k")) {
            const value = args.next() orelse return usageError(init, "-k requires a directory");
            shared.applyConfigValue("unix_socket_directories", value, true) catch unreachable;
        } else if (std.mem.eql(u8, arg, "-c")) {
            const pair = args.next() orelse return usageError(init, "-c requires name=value");
            const eq = std.mem.indexOfScalar(u8, pair, '=') orelse
                return usageError(init, "-c requires name=value");
            shared.applyConfigValue(pair[0..eq], pair[eq + 1 ..], true) catch |err| {
                var tmp: [256]u8 = undefined;
                const m = std.fmt.bufPrint(&tmp, "invalid configuration parameter: {s} ({s})", .{ pair, @errorName(err) }) catch "invalid configuration parameter";
                return usageError(init, m);
            };
        } else {
            var tmp: [256]u8 = undefined;
            const m = std.fmt.bufPrint(&tmp, "unrecognized option: {s}", .{arg}) catch "unrecognized option";
            return usageError(init, m);
        }
    }

    // Exercise the flex/bison pipeline so a broken parser fails loudly.
    const probe = parser.parse("SELECT 1;") catch {
        try stdout.print("{s}\nparser self-check failed\n", .{version_string});
        std.process.exit(1);
    };
    std.debug.assert(probe == 1);

    var pm = postmaster_mod.Postmaster.initFromGuc(alloc, &shared, server_handler) catch |err| {
        var stderr_buffer: [1024]u8 = undefined;
        var stderr_writer = std.Io.File.stderr().writer(init.io, &stderr_buffer);
        const stderr = &stderr_writer.interface;
        try stderr.print("simplepg: could not start postmaster: {s}\n", .{@errorName(err)});
        try stderr.flush();
        std.process.exit(1);
    };
    defer pm.deinit();

    {
        var stderr_buffer: [1024]u8 = undefined;
        var stderr_writer = std.Io.File.stderr().writer(init.io, &stderr_buffer);
        const stderr = &stderr_writer.interface;
        try stderr.print("{s}\nlistening on port {d} (listen_addresses={s}, unix_socket_directories={s})\n", .{
            version_string,
            pm.bound_port,
            pm.config.listen_addresses,
            pm.config.unix_socket_directories,
        });
        try stderr.flush();
    }
    pm.run(); // until SIGINT/SIGTERM
}

fn usageError(init: std.process.Init, message: []const u8) void {
    var stderr_buffer: [1024]u8 = undefined;
    var stderr_writer = std.Io.File.stderr().writer(init.io, &stderr_buffer);
    const stderr = &stderr_writer.interface;
    stderr.print("simplepg: {s}\nTry \"simplepg --help\" for more information.\n", .{message}) catch {};
    stderr.flush() catch {};
    std.process.exit(1);
}

test {
    _ = parser;
}
