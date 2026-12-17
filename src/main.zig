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
// `simplepg --initdb -D <dir> [--force]` creates a new cluster
// (catalog/bootstrap.zig) and exits.

const std = @import("std");
const parser = @import("backend/parser/parser.zig");
const postmaster_mod = @import("backend/postmaster/postmaster.zig");
const backend_mod = @import("backend/tcop/backend.zig");
const dispatch = @import("backend/tcop/dispatch.zig");
const stub_mod = @import("backend/tcop/stub_executor.zig");
const guc = @import("backend/utils/misc/guc.zig");
const bootstrap = @import("backend/catalog/bootstrap.zig");
const catalog = @import("backend/catalog/catalog.zig");
const smgr = @import("backend/storage/smgr/smgr.zig");
const control = @import("backend/access/transam/control.zig");
const xlog = @import("backend/access/transam/xlog.zig");
const xid_mod = @import("backend/access/transam/xid.zig");

pub const version_string = "simplepg 19.0-compatible development build";

const usage =
    \\Usage: simplepg [OPTION]...
    \\
    \\Options:
    \\  -p PORT        TCP port to listen on (default 5432)
    \\  -k DIR         Unix-domain socket directory (default /tmp, "" disables)
    \\  -c name=value  set a configuration parameter
    \\  --initdb -D DIR  create a new database cluster in DIR, then exit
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

// -- --initdb storage backend ----------------------------------------------
//
// Implements bootstrap.Storage on top of smgr + xlog + control:
// catalog pages become relation files (global/ for shared catalogs,
// base/<dboid>/ otherwise), the initial WAL segment carries one
// XLOG_CHECKPOINT_SHUTDOWN record, and global/pg_control points at it.
//
// Gaps vs PostgreSQL initdb (documented simplifications):
// - bootstrap calls writeControlFile before writeInitialCheckpoint,
//   but pg_control must reference the checkpoint LSN, so the control
//   file is actually written inside writeInitialCheckpoint, after the
//   WAL record is flushed (PostgreSQL's order). A crash before that
//   leaves a cluster without pg_control, i.e. visibly incomplete.
// - No WAL records describe the catalog relation files themselves
//   (no heap inserts / smgr create records): bootstrap data is, as in
//   PostgreSQL, not WAL-logged; recovery starts from the checkpoint.
// - pg_xact (clog) segment files are not pre-created; clog.zig creates
//   them on first use. Bootstrap tuples carry frozen xids, so no clog
//   state is needed to read them.
// - catalog_version_no is a placeholder until catalog versioning is
//   defined (verify CATALOG_VERSION_NO against the oracle then).

const initdb_catalog_version_no: u32 = 2026121801;

const InitdbStorage = struct {
    alloc: std.mem.Allocator,
    sm: ?smgr.StorageManager = null,
    system_identifier: u64,

    fn storage(self: *InitdbStorage) bootstrap.Storage {
        return .{
            .ctx = self,
            .writeRelationFile = writeRelationFile,
            .writeControlFile = writeControlFile,
            .writeInitialCheckpoint = writeInitialCheckpoint,
        };
    }

    fn manager(self: *InitdbStorage, data_dir: []const u8) !*smgr.StorageManager {
        if (self.sm == null)
            self.sm = try smgr.StorageManager.init(self.alloc, data_dir, .{});
        return &self.sm.?;
    }

    fn deinit(self: *InitdbStorage) void {
        if (self.sm) |*m| m.deinit();
    }

    fn writeRelationFile(ctx: *anyopaque, data_dir: []const u8, db_oid: catalog.Oid, relfilenode: catalog.Oid, pages: []const []const u8) anyerror!void {
        const self: *InitdbStorage = @ptrCast(@alignCast(ctx));
        const m = try self.manager(data_dir);
        const loc = smgr.RelFileLocator{
            .spc_oid = if (db_oid == 0) smgr.GLOBALTABLESPACE_OID else smgr.DEFAULTTABLESPACE_OID,
            .db_oid = db_oid,
            .rel_oid = relfilenode,
        };
        // is_redo=true tolerates a pre-existing file (--force re-init);
        // truncate below drops any stale tail pages.
        try m.create(loc, .main, true);
        for (pages, 0..) |page, i|
            try m.writeBlock(loc, .main, @intCast(i), page);
        try m.truncate(loc, .main, @intCast(pages.len));
        try m.fsyncFork(loc, .main);
    }

    fn writeControlFile(_: *anyopaque, _: []const u8) anyerror!void {
        // Deferred to writeInitialCheckpoint; see gap note above.
    }

    fn writeInitialCheckpoint(ctx: *anyopaque, data_dir: []const u8) anyerror!void {
        const self: *InitdbStorage = @ptrCast(@alignCast(ctx));
        const wal_dir = try std.fmt.allocPrint(self.alloc, "{s}/pg_wal", .{data_dir});
        defer self.alloc.free(wal_dir);

        var wal = try xlog.WalWriter.init(self.alloc, .{
            .wal_dir = wal_dir,
            .system_identifier = self.system_identifier,
        });
        defer wal.deinit();

        const redo = wal.insertPosition();
        var checkpoint = std.mem.zeroes(control.CheckPoint);
        checkpoint.redo = redo;
        checkpoint.this_timeline_id = 1;
        checkpoint.prev_timeline_id = 1;
        checkpoint.full_page_writes = true;
        checkpoint.wal_level = @backingInt(control.WalLevel.minimal);
        checkpoint.next_xid = control.FullTransactionId.fromXid(xid_mod.FirstNormalTransactionId);
        checkpoint.next_oid = catalog.FirstNormalObjectId;
        checkpoint.next_multi = 1;
        checkpoint.oldest_xid = xid_mod.FirstNormalTransactionId;
        checkpoint.oldest_xid_db = catalog.TEMPLATE1_DB_OID;
        checkpoint.oldest_multi = 1;
        checkpoint.oldest_multi_db = catalog.TEMPLATE1_DB_OID;
        checkpoint.time = xlog.nowSeconds();
        checkpoint.oldest_active_xid = xid_mod.FirstNormalTransactionId;

        var builder = xlog.RecordBuilder.init(self.alloc, .xlog, xlog.XLOG_CHECKPOINT_SHUTDOWN);
        defer builder.deinit();
        try builder.registerData(std.mem.asBytes(&checkpoint));
        const result = try wal.insertReturningStart(&builder);
        try wal.flush(result.end);

        var ctl = control.defaultControlFile(self.system_identifier, initdb_catalog_version_no);
        ctl.check_point = result.start;
        ctl.check_point_copy = checkpoint;
        try control.writeControlFile(data_dir, &ctl);
    }
};

fn runInitdb(alloc: std.mem.Allocator, init: std.process.Init, args: []const []const u8) !void {
    // System identifier: seconds since epoch in the high bits, pid in
    // the low bits (PostgreSQL uses time + pid similarly).
    const now: u64 = @intCast(xlog.nowSeconds());
    const pid: u64 = @intCast(std.os.linux.getpid());
    var store = InitdbStorage{
        .alloc = alloc,
        .system_identifier = (now << 32) | pid,
    };
    defer store.deinit();
    bootstrap.runInitdbCli(alloc, args, store.storage()) catch |err| {
        var stderr_buffer: [1024]u8 = undefined;
        var stderr_writer = std.Io.File.stderr().writer(init.io, &stderr_buffer);
        const stderr = &stderr_writer.interface;
        try stderr.print("simplepg --initdb: {s}\n", .{@errorName(err)});
        try stderr.flush();
        std.process.exit(1);
    };
    var stdout_buffer: [1024]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(init.io, &stdout_buffer);
    const stdout = &stdout_writer.interface;
    try stdout.print("simplepg: cluster initialized\n", .{});
    try stdout.flush();
}

// -- main ------------------------------------------------------------------

pub fn main(init: std.process.Init) !void {
    const alloc = std.heap.smp_allocator;
    var arg_list = std.ArrayList([]const u8).empty;
    defer arg_list.deinit(alloc);
    {
        var it = init.minimal.args.iterate();
        _ = it.skip(); // argv[0]
        while (it.next()) |arg| try arg_list.append(alloc, arg);
    }
    const argv = arg_list.items;

    if (argv.len > 0 and std.mem.eql(u8, argv[0], "--initdb")) {
        try runInitdb(alloc, init, argv[1..]);
        return;
    }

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

    var arg_index: usize = 0;
    while (arg_index < argv.len) : (arg_index += 1) {
        const arg = argv[arg_index];
        if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-V")) {
            try stdout.print("{s}\n", .{version_string});
            return;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "-?")) {
            try stdout.writeAll(usage);
            return;
        } else if (std.mem.eql(u8, arg, "-p")) {
            arg_index += 1;
            if (arg_index >= argv.len) return usageError(init, "-p requires a port number");
            const value = argv[arg_index];
            shared.applyConfigValue("port", value, true) catch
                return usageError(init, "invalid port number");
        } else if (std.mem.eql(u8, arg, "-k")) {
            arg_index += 1;
            if (arg_index >= argv.len) return usageError(init, "-k requires a directory");
            const value = argv[arg_index];
            shared.applyConfigValue("unix_socket_directories", value, true) catch unreachable;
        } else if (std.mem.eql(u8, arg, "-c")) {
            arg_index += 1;
            if (arg_index >= argv.len) return usageError(init, "-c requires name=value");
            const pair = argv[arg_index];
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
