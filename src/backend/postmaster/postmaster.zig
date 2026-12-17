//! Postmaster: listener, accept loop, backend registry.
//!
//! Port of the connection-acceptance half of PostgreSQL's
//! `src/backend/postmaster/postmaster.c` to the threaded model
//! (design/01-architecture.md section 2, design/05 section 1):
//! where PostgreSQL forks a backend process per connection, simplepg
//! spawns a thread running tcop/backend.zig's `serve`. The registry
//! slot index is the synthetic PID reported in BackendKeyData; the
//! cancel key is a random 32-bit value, and CancelRequest dispatch
//! sets the target backend's `cancel_requested` flag.
//!
//! Shutdown (SIGINT/SIGTERM, or `requestShutdown`): stop accepting,
//! set every backend's terminate flag and shutdown() its socket to
//! unblock parked reads, join all backend threads, unlink Unix
//! sockets. This is PostgreSQL's immediate-shutdown shape; smart/fast
//! shutdown distinctions wait for transactions (Phase 4).
//!
//! Run tests via a root file importing this module (relative imports
//! cross directories): `zig test` on a file under src/ that imports
//! backend/postmaster/postmaster.zig.

const std = @import("std");
const linux = std.os.linux;
const backend_mod = @import("../tcop/backend.zig");
const pqcomm = @import("../libpq/pqcomm.zig");
const guc = @import("../utils/misc/guc.zig");
const lwlock = @import("../storage/lmgr/lwlock.zig");
const assert = std.debug.assert;

const Backend = backend_mod.Backend;

pub const Config = struct {
    port: u16 = 5432,
    /// Comma-separated, PostgreSQL listen_addresses syntax subset:
    /// "localhost", "*", dotted-quad IPv4, "::1", "::".
    listen_addresses: []const u8 = "localhost",
    /// Comma-separated directories; empty means no Unix socket.
    unix_socket_directories: []const u8 = "",
    max_connections: usize = 100,
};

pub const Error = error{
    ListenFailed,
    OutOfMemory,
};

const Slot = struct {
    backend: ?*Backend = null,
    thread: ?std.Thread = null,
    done: bool = false,
};

pub const Postmaster = struct {
    allocator: std.mem.Allocator,
    shared_guc: *guc.Shared,
    handler: backend_mod.Handler,
    config: Config,

    mutex: lwlock.Mutex = .{},
    slots: []Slot,
    /// Threads spawned beyond max_connections (cancel dispatch /
    /// too-many-clients FATAL); reaped like slot threads.
    overflow: std.ArrayList(OverflowThread) = .empty,

    listen_fds: std.ArrayList(std.posix.fd_t) = .empty,
    unix_paths: std.ArrayList([]const u8) = .empty,
    /// Actual TCP port bound (differs from config when port = 0).
    bound_port: u16 = 0,

    shutdown_requested: std.atomic.Value(bool) = .init(false),
    wakeup_fd: std.posix.fd_t = -1,

    const OverflowThread = struct {
        backend: *Backend,
        thread: std.Thread,
        done: *std.atomic.Value(bool),
    };

    /// Build from GUC values (port, listen_addresses,
    /// unix_socket_directories, max_connections).
    pub fn initFromGuc(
        allocator: std.mem.Allocator,
        shared_guc: *guc.Shared,
        handler: backend_mod.Handler,
    ) Error!Postmaster {
        var session = guc.Session.init(allocator, shared_guc);
        defer session.deinit();
        return init(allocator, shared_guc, handler, .{
            .port = @intCast(session.getInt("port")),
            .listen_addresses = session.getString("listen_addresses"),
            .unix_socket_directories = session.getString("unix_socket_directories"),
            .max_connections = @intCast(session.getInt("max_connections")),
        });
    }

    pub fn init(
        allocator: std.mem.Allocator,
        shared_guc: *guc.Shared,
        handler: backend_mod.Handler,
        config: Config,
    ) Error!Postmaster {
        const slots = try allocator.alloc(Slot, config.max_connections);
        for (slots) |*s| s.* = .{};
        var self = Postmaster{
            .allocator = allocator,
            .shared_guc = shared_guc,
            .handler = handler,
            .config = config,
            .slots = slots,
        };
        errdefer self.deinit();
        self.wakeup_fd = blk: {
            const rc = linux.eventfd(0, linux.EFD.CLOEXEC | linux.EFD.NONBLOCK);
            if (errnoOf(rc) != .SUCCESS) return error.ListenFailed;
            break :blk @intCast(rc);
        };
        try self.setupListeners();
        return self;
    }

    pub fn deinit(self: *Postmaster) void {
        for (self.listen_fds.items) |fd| _ = linux.close(fd);
        self.listen_fds.deinit(self.allocator);
        for (self.unix_paths.items) |p| self.allocator.free(p);
        self.unix_paths.deinit(self.allocator);
        self.overflow.deinit(self.allocator);
        self.allocator.free(self.slots);
        if (self.wakeup_fd >= 0) _ = linux.close(self.wakeup_fd);
    }

    // -- listeners ------------------------------------------------------

    fn setupListeners(self: *Postmaster) Error!void {
        var it = std.mem.splitScalar(u8, self.config.listen_addresses, ',');
        while (it.next()) |raw| {
            const addr = std.mem.trim(u8, raw, " \t");
            if (addr.len == 0) continue;
            try self.listenTcp(addr);
        }
        var dit = std.mem.splitScalar(u8, self.config.unix_socket_directories, ',');
        while (dit.next()) |raw| {
            const dir = std.mem.trim(u8, raw, " \t");
            if (dir.len == 0) continue;
            try self.listenUnix(dir);
        }
        if (self.listen_fds.items.len == 0) return error.ListenFailed;
    }

    fn listenTcp(self: *Postmaster, addr_text: []const u8) Error!void {
        const is_v6 = std.mem.indexOfScalar(u8, addr_text, ':') != null;
        const family: u32 = if (is_v6) linux.AF.INET6 else linux.AF.INET;
        const fd = try makeListenSocket(family);
        errdefer _ = linux.close(fd);
        if (is_v6) {
            var addr = linux.sockaddr.in6{
                .port = std.mem.nativeToBig(u16, self.config.port),
                .flowinfo = 0,
                .addr = parseIpv6(addr_text) orelse return error.ListenFailed,
                .scope_id = 0,
            };
            // Dual-stack off: IPv4 listeners are configured separately.
            var one: i32 = 1;
            _ = linux.setsockopt(fd, linux.IPPROTO.IPV6, linux.IPV6.V6ONLY, std.mem.asBytes(&one), 4);
            if (errnoOf(linux.bind(fd, @ptrCast(&addr), @sizeOf(linux.sockaddr.in6))) != .SUCCESS)
                return error.ListenFailed;
        } else {
            var addr = linux.sockaddr.in{
                .port = std.mem.nativeToBig(u16, self.config.port),
                .addr = parseIpv4(addr_text) orelse return error.ListenFailed,
            };
            if (errnoOf(linux.bind(fd, @ptrCast(&addr), @sizeOf(linux.sockaddr.in))) != .SUCCESS)
                return error.ListenFailed;
        }
        if (errnoOf(linux.listen(fd, 128)) != .SUCCESS) return error.ListenFailed;
        if (self.bound_port == 0) {
            var bound: linux.sockaddr.in = undefined;
            var len: linux.socklen_t = @sizeOf(linux.sockaddr.in);
            if (errnoOf(linux.getsockname(fd, @ptrCast(&bound), &len)) == .SUCCESS)
                self.bound_port = std.mem.bigToNative(u16, bound.port);
        }
        try self.listen_fds.append(self.allocator, fd);
    }

    fn listenUnix(self: *Postmaster, dir: []const u8) Error!void {
        const path = try std.fmt.allocPrint(
            self.allocator,
            "{s}/.s.PGSQL.{d}",
            .{ dir, if (self.config.port != 0) self.config.port else self.bound_port },
        );
        errdefer self.allocator.free(path);
        if (path.len >= 108) return error.ListenFailed; // sun_path limit
        const fd = try makeListenSocket(linux.AF.UNIX);
        errdefer _ = linux.close(fd);
        var addr = linux.sockaddr.un{ .path = @splat(0) };
        @memcpy(addr.path[0..path.len], path);
        // Remove a stale socket file from a previous run. PostgreSQL
        // guards this with a lock file; that arrives with data-dir
        // management (Phase 3).
        const path_z = try self.allocator.dupeSentinel(u8, path, 0);
        defer self.allocator.free(path_z);
        _ = linux.unlink(path_z);
        const addr_len: linux.socklen_t = @intCast(@offsetOf(linux.sockaddr.un, "path") + path.len);
        if (errnoOf(linux.bind(fd, @ptrCast(&addr), addr_len)) != .SUCCESS)
            return error.ListenFailed;
        if (errnoOf(linux.listen(fd, 128)) != .SUCCESS) return error.ListenFailed;
        try self.listen_fds.append(self.allocator, fd);
        try self.unix_paths.append(self.allocator, path);
    }

    // -- accept loop ------------------------------------------------------

    /// Install signal handlers and accept connections until shutdown,
    /// then terminate and join all backends. Blocks the calling thread.
    pub fn run(self: *Postmaster) void {
        installSignalHandlers(self);
        self.acceptLoop();
        self.shutdownBackends();
        for (self.unix_paths.items) |p| {
            const path_z = self.allocator.dupeSentinel(u8, p, 0) catch continue;
            defer self.allocator.free(path_z);
            _ = linux.unlink(path_z);
        }
    }

    fn acceptLoop(self: *Postmaster) void {
        var pollfds: [65]linux.pollfd = undefined;
        while (!self.shutdown_requested.load(.acquire)) {
            const n_listen = @min(self.listen_fds.items.len, pollfds.len - 1);
            for (self.listen_fds.items[0..n_listen], 0..) |fd, i| {
                pollfds[i] = .{ .fd = fd, .events = linux.POLL.IN, .revents = 0 };
            }
            pollfds[n_listen] = .{ .fd = self.wakeup_fd, .events = linux.POLL.IN, .revents = 0 };
            const rc = linux.poll(&pollfds, @intCast(n_listen + 1), 1000);
            if (errnoOf(rc) == .INTR) continue;
            if (errnoOf(rc) != .SUCCESS) break;
            self.reapFinished();
            for (pollfds[0..n_listen]) |pfd| {
                if (pfd.revents & linux.POLL.IN != 0) self.acceptOne(pfd.fd);
            }
        }
    }

    fn acceptOne(self: *Postmaster, listen_fd: std.posix.fd_t) void {
        const rc = linux.accept4(listen_fd, null, null, linux.SOCK.CLOEXEC);
        if (errnoOf(rc) != .SUCCESS) return;
        const fd: std.posix.fd_t = @intCast(rc);
        var one: i32 = 1;
        _ = linux.setsockopt(fd, linux.IPPROTO.TCP, linux.TCP.NODELAY, std.mem.asBytes(&one), 4);

        self.mutex.lock();
        defer self.mutex.unlock();
        // Find a free registry slot.
        var slot_index: ?usize = null;
        for (self.slots, 0..) |*slot, i| {
            if (slot.backend == null) {
                slot_index = i;
                break;
            }
        }
        const pid: i32 = if (slot_index) |i| @intCast(i + 1) else -1;
        const backend = self.allocator.create(Backend) catch {
            _ = linux.close(fd);
            return;
        };
        backend.* = Backend.init(self.allocator, fd, pid, randomCancelKey(), self.shared_guc);
        backend.admitted = slot_index != null;

        // Overflow threads report completion through a heap flag
        // created before spawn (the arg is passed by value).
        var done_flag: ?*std.atomic.Value(bool) = null;
        if (slot_index == null) {
            done_flag = self.allocator.create(std.atomic.Value(bool)) catch {
                backend.deinit();
                self.allocator.destroy(backend);
                return;
            };
            done_flag.?.* = .init(false);
        }
        const arg = ThreadArg{
            .postmaster = self,
            .backend = backend,
            .slot_index = slot_index,
            .done_flag = done_flag,
        };
        const thread = std.Thread.spawn(.{}, backendThreadMain, .{arg}) catch {
            if (done_flag) |d| self.allocator.destroy(d);
            backend.deinit();
            self.allocator.destroy(backend);
            return;
        };
        if (slot_index) |i| {
            self.slots[i] = .{ .backend = backend, .thread = thread, .done = false };
        } else {
            self.overflow.append(self.allocator, .{
                .backend = backend,
                .thread = thread,
                .done = done_flag.?,
            }) catch {
                // Cannot track it: terminate; thread frees nothing, so
                // leak backend+flag rather than use-after-free. OOM-only.
                backend.requestTerminate();
            };
        }
    }

    const ThreadArg = struct {
        postmaster: *Postmaster,
        backend: *Backend,
        slot_index: ?usize,
        done_flag: ?*std.atomic.Value(bool) = null,
    };

    fn backendThreadMain(arg: ThreadArg) void {
        const self = arg.postmaster;
        backend_mod.serve(arg.backend, self.handler, .{
            .ctx = self,
            .dispatch = dispatchCancel,
        });
        self.mutex.lock();
        defer self.mutex.unlock();
        if (arg.slot_index) |i| {
            self.slots[i].done = true;
        } else if (arg.done_flag) |done| {
            done.store(true, .release);
        }
    }

    /// Join and free finished backend threads. Called from the accept
    /// loop; also the only place Backend memory is freed.
    fn reapFinished(self: *Postmaster) void {
        self.mutex.lock();
        defer self.mutex.unlock();
        for (self.slots) |*slot| {
            if (slot.backend != null and slot.done) {
                slot.thread.?.join();
                slot.backend.?.deinit();
                self.allocator.destroy(slot.backend.?);
                slot.* = .{};
            }
        }
        var i: usize = 0;
        while (i < self.overflow.items.len) {
            const entry = self.overflow.items[i];
            if (entry.done.load(.acquire)) {
                entry.thread.join();
                entry.backend.deinit();
                self.allocator.destroy(entry.backend);
                self.allocator.destroy(entry.done);
                _ = self.overflow.swapRemove(i);
            } else {
                i += 1;
            }
        }
    }

    fn shutdownBackends(self: *Postmaster) void {
        self.mutex.lock();
        for (self.slots) |*slot| {
            if (slot.backend) |b| b.requestTerminate();
        }
        for (self.overflow.items) |entry| entry.backend.requestTerminate();
        self.mutex.unlock();
        // Join everything (threads exit once their socket is shut down).
        while (true) {
            self.reapFinished();
            self.mutex.lock();
            var remaining: usize = self.overflow.items.len;
            for (self.slots) |*slot| {
                if (slot.backend != null) remaining += 1;
            }
            self.mutex.unlock();
            if (remaining == 0) break;
            sleepMs(10);
        }
    }

    // -- shutdown / cancel ------------------------------------------------

    /// Ask the accept loop to stop and terminate backends. Safe from
    /// any thread and from the signal handler path.
    pub fn requestShutdown(self: *Postmaster) void {
        self.shutdown_requested.store(true, .release);
        const one: u64 = 1;
        _ = linux.write(self.wakeup_fd, std.mem.asBytes(&one), 8);
    }

    /// CancelRequest dispatch: set the matching backend's flag.
    pub fn requestCancel(self: *Postmaster, pid: i32, key: i32) bool {
        if (pid < 1 or pid > @as(i32, @intCast(self.slots.len))) return false;
        self.mutex.lock();
        defer self.mutex.unlock();
        const slot = &self.slots[@intCast(pid - 1)];
        const backend = slot.backend orelse return false;
        if (backend.cancel_key != key) return false;
        backend.requestCancel();
        return true;
    }

    fn dispatchCancel(ctx: *anyopaque, pid: i32, key: i32) bool {
        const self: *Postmaster = @ptrCast(@alignCast(ctx));
        return self.requestCancel(pid, key);
    }

    /// Number of currently registered backends (tests/monitoring).
    pub fn activeBackends(self: *Postmaster) usize {
        self.mutex.lock();
        defer self.mutex.unlock();
        var n: usize = 0;
        for (self.slots) |*slot| {
            if (slot.backend != null) n += 1;
        }
        return n;
    }
};

// -- helpers --------------------------------------------------------------

fn errnoOf(rc: usize) linux.E {
    const signed: isize = @bitCast(rc);
    if (signed < 0 and signed > -4096) return @fromBackingInt(@intCast(@as(u16, @intCast(-signed))));
    return .SUCCESS;
}

fn makeListenSocket(family: u32) Error!std.posix.fd_t {
    const rc = linux.socket(family, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0);
    if (errnoOf(rc) != .SUCCESS) return error.ListenFailed;
    const fd: std.posix.fd_t = @intCast(rc);
    var one: i32 = 1;
    _ = linux.setsockopt(fd, linux.SOL.SOCKET, linux.SO.REUSEADDR, std.mem.asBytes(&one), 4);
    return fd;
}

fn parseIpv4(text: []const u8) ?u32 {
    if (std.mem.eql(u8, text, "localhost")) return ipv4Bytes(127, 0, 0, 1);
    if (std.mem.eql(u8, text, "*")) return 0;
    var parts: [4]u8 = undefined;
    var it = std.mem.splitScalar(u8, text, '.');
    for (&parts) |*p| {
        const part = it.next() orelse return null;
        p.* = std.fmt.parseInt(u8, part, 10) catch return null;
    }
    if (it.next() != null) return null;
    return ipv4Bytes(parts[0], parts[1], parts[2], parts[3]);
}

fn ipv4Bytes(a: u8, b: u8, c: u8, d: u8) u32 {
    // sockaddr.in.addr is network byte order in memory.
    return @bitCast([4]u8{ a, b, c, d });
}

fn parseIpv6(text: []const u8) ?[16]u8 {
    if (std.mem.eql(u8, text, "::1")) {
        var addr: [16]u8 = @splat(0);
        addr[15] = 1;
        return addr;
    }
    if (std.mem.eql(u8, text, "::") or std.mem.eql(u8, text, "*")) return @splat(0);
    return null; // general IPv6 literals: later, with getaddrinfo
}

fn randomCancelKey() i32 {
    var bytes: [4]u8 = undefined;
    const rc = linux.getrandom(&bytes, bytes.len, 0);
    if (errnoOf(rc) != .SUCCESS) {
        // Fallback: time + pid mixing; cancel keys are not secrets
        // against a local attacker under trust auth, just unguessable
        // enough to avoid accidental cross-cancel.
        var ts: linux.timespec = undefined;
        _ = linux.clock_gettime(.REALTIME, &ts);
        const mixed: u64 = @bitCast(ts.sec *% 1_000_000_007 +% ts.nsec);
        return @bitCast(@as(u32, @truncate(mixed ^ (mixed >> 32))));
    }
    return @bitCast(bytes);
}

fn sleepMs(ms: u64) void {
    var ts = linux.timespec{ .sec = @intCast(ms / 1000), .nsec = @intCast((ms % 1000) * 1_000_000) };
    _ = linux.nanosleep(&ts, null);
}

// Signal handling: handler only sets the atomic + writes the eventfd
// (both async-signal-safe); the accept loop does the rest.
var signal_postmaster: ?*Postmaster = null;

fn onShutdownSignal(_: linux.SIG) callconv(.c) void {
    if (signal_postmaster) |pm| pm.requestShutdown();
}

fn installSignalHandlers(pm: *Postmaster) void {
    signal_postmaster = pm;
    const act = linux.Sigaction{
        .handler = .{ .handler = onShutdownSignal },
        .mask = std.mem.zeroes(linux.sigset_t),
        .flags = 0,
    };
    _ = linux.sigaction(.INT, &act, null);
    _ = linux.sigaction(.TERM, &act, null);
    // Writes to closed sockets must return EPIPE, not kill the server.
    const ignore = linux.Sigaction{
        .handler = .{ .handler = @ptrFromInt(1) }, // SIG_IGN
        .mask = std.mem.zeroes(linux.sigset_t),
        .flags = 0,
    };
    _ = linux.sigaction(.PIPE, &ignore, null);
}

// ---------------------------------------------------------------------------
// Tests: real sockets, default handler
// ---------------------------------------------------------------------------

const testing = std.testing;

const TestServer = struct {
    shared: guc.Shared,
    pm: Postmaster,
    thread: std.Thread,

    fn start(max_connections: usize) !*TestServer {
        const alloc = testing.allocator;
        const self = try alloc.create(TestServer);
        self.shared = guc.Shared.init(alloc);
        self.pm = try Postmaster.init(alloc, &self.shared, backend_mod.default_handler, .{
            .port = 0, // ephemeral
            .listen_addresses = "127.0.0.1",
            .unix_socket_directories = "",
            .max_connections = max_connections,
        });
        self.thread = try std.Thread.spawn(.{}, Postmaster.run, .{&self.pm});
        return self;
    }

    fn stop(self: *TestServer) void {
        self.pm.requestShutdown();
        self.thread.join();
        self.pm.deinit();
        self.shared.deinit();
        testing.allocator.destroy(self);
    }

    fn connect(self: *TestServer) !pqcomm.Conn {
        const rc = linux.socket(linux.AF.INET, linux.SOCK.STREAM, 0);
        if (errnoOf(rc) != .SUCCESS) return error.IoError;
        const fd: std.posix.fd_t = @intCast(rc);
        var addr = linux.sockaddr.in{
            .port = std.mem.nativeToBig(u16, self.pm.bound_port),
            .addr = ipv4Bytes(127, 0, 0, 1),
        };
        if (errnoOf(linux.connect(fd, @ptrCast(&addr), @sizeOf(linux.sockaddr.in))) != .SUCCESS)
            return error.IoError;
        return pqcomm.Conn.init(testing.allocator, fd);
    }
};

fn sendStartup(conn: *pqcomm.Conn, code: u32, params: []const backend_mod.Param) !void {
    var body: std.ArrayList(u8) = .empty;
    defer body.deinit(testing.allocator);
    var tmp: [4]u8 = undefined;
    std.mem.writeInt(u32, &tmp, code, .big);
    try body.appendSlice(testing.allocator, &tmp);
    for (params) |p| {
        try body.appendSlice(testing.allocator, p.name);
        try body.append(testing.allocator, 0);
        try body.appendSlice(testing.allocator, p.value);
        try body.append(testing.allocator, 0);
    }
    try body.append(testing.allocator, 0);
    std.mem.writeInt(u32, &tmp, @intCast(body.items.len + 4), .big);
    try conn.writeAll(&tmp);
    try conn.writeAll(body.items);
    try conn.flush();
}

/// Read messages until ReadyForQuery; returns BackendKeyData pid/key.
fn readUntilReady(conn: *pqcomm.Conn) !struct { pid: i32, key: i32, saw_auth_ok: bool, saw_negotiate: bool, saw_server_version: bool } {
    var result: @TypeOf(try readUntilReady(conn)) = .{
        .pid = 0,
        .key = 0,
        .saw_auth_ok = false,
        .saw_negotiate = false,
        .saw_server_version = false,
    };
    while (true) {
        const m = try conn.readMessage(pqcomm.max_message_size);
        defer testing.allocator.free(m.payload);
        switch (m.msg_type) {
            'R' => result.saw_auth_ok = true,
            'v' => result.saw_negotiate = true,
            'S' => {
                var r = pqcomm.MsgReader{ .buf = m.payload };
                const name = try r.getString();
                const value = try r.getString();
                if (std.mem.eql(u8, name, "server_version") and std.mem.eql(u8, value, "19.0"))
                    result.saw_server_version = true;
            },
            'K' => {
                var r = pqcomm.MsgReader{ .buf = m.payload };
                result.pid = try r.getInt32();
                result.key = try r.getInt32();
            },
            'Z' => return result,
            'E' => {
                std.debug.print("unexpected ErrorResponse: {s}\n", .{m.payload});
                return error.UnexpectedErrorResponse;
            },
            else => return error.UnexpectedMessage,
        }
    }
}

test "startup, negotiate, query placeholder, terminate" {
    const server = try TestServer.start(4);
    defer server.stop();
    var conn = try server.connect();
    defer conn.deinit();

    // SSLRequest first: expect 'N'.
    var ssl: [8]u8 = undefined;
    std.mem.writeInt(u32, ssl[0..4], 8, .big);
    std.mem.writeInt(u32, ssl[4..8], backend_mod.ssl_request_code, .big);
    try conn.writeAll(&ssl);
    try conn.flush();
    try testing.expectEqual(@as(u8, 'N'), try conn.readByte());

    // Protocol 3.2 with a _pq_ option: expect NegotiateProtocolVersion.
    try sendStartup(&conn, (3 << 16) | 2, &.{
        .{ .name = "user", .value = "ryo" },
        .{ .name = "database", .value = "postgres" },
        .{ .name = "_pq_.protocol_negotiation", .value = "1" },
    });
    const info = try readUntilReady(&conn);
    try testing.expect(info.saw_auth_ok);
    try testing.expect(info.saw_negotiate);
    try testing.expect(info.saw_server_version);
    try testing.expect(info.pid >= 1);

    // Simple query: default handler -> ErrorResponse 0A000 + Ready.
    try conn.writeMessage('Q', "SELECT 1\x00");
    try conn.flush();
    const err_msg = try conn.readMessage(pqcomm.max_message_size);
    defer testing.allocator.free(err_msg.payload);
    try testing.expectEqual(@as(u8, 'E'), err_msg.msg_type);
    try testing.expect(std.mem.indexOf(u8, err_msg.payload, "0A000") != null);
    const ready = try conn.readMessage(pqcomm.max_message_size);
    defer testing.allocator.free(ready.payload);
    try testing.expectEqual(@as(u8, 'Z'), ready.msg_type);

    try conn.writeMessage('X', "");
    try conn.flush();
}

test "cancel request sets backend flag; wrong key does not" {
    const server = try TestServer.start(4);
    defer server.stop();
    var conn = try server.connect();
    defer conn.deinit();
    try sendStartup(&conn, backend_mod.protocol_v3, &.{
        .{ .name = "user", .value = "ryo" },
    });
    const info = try readUntilReady(&conn);

    // Wrong key first.
    var bad = try server.connect();
    var packet: [16]u8 = undefined;
    std.mem.writeInt(u32, packet[0..4], 16, .big);
    std.mem.writeInt(u32, packet[4..8], backend_mod.cancel_request_code, .big);
    std.mem.writeInt(i32, packet[8..12], info.pid, .big);
    std.mem.writeInt(i32, packet[12..16], info.key ^ 1, .big);
    try bad.writeAll(&packet);
    try bad.flush();
    bad.deinit();
    sleepMs(100);
    {
        server.pm.mutex.lock();
        defer server.pm.mutex.unlock();
        const b = server.pm.slots[@intCast(info.pid - 1)].backend.?;
        try testing.expect(!b.cancel_requested.load(.acquire));
    }

    // Correct key.
    var good = try server.connect();
    std.mem.writeInt(i32, packet[12..16], info.key, .big);
    try good.writeAll(&packet);
    try good.flush();
    good.deinit();
    sleepMs(100);
    {
        server.pm.mutex.lock();
        defer server.pm.mutex.unlock();
        const b = server.pm.slots[@intCast(info.pid - 1)].backend.?;
        try testing.expect(b.cancel_requested.load(.acquire));
    }
    try conn.writeMessage('X', "");
    try conn.flush();
}

test "max_connections enforced with FATAL 53300" {
    const server = try TestServer.start(1);
    defer server.stop();
    var first = try server.connect();
    defer first.deinit();
    try sendStartup(&first, backend_mod.protocol_v3, &.{
        .{ .name = "user", .value = "ryo" },
    });
    _ = try readUntilReady(&first);

    var second = try server.connect();
    defer second.deinit();
    try sendStartup(&second, backend_mod.protocol_v3, &.{
        .{ .name = "user", .value = "ryo" },
    });
    const m = try second.readMessage(pqcomm.max_message_size);
    defer testing.allocator.free(m.payload);
    try testing.expectEqual(@as(u8, 'E'), m.msg_type);
    try testing.expect(std.mem.indexOf(u8, m.payload, "53300") != null);
    try testing.expect(std.mem.indexOf(u8, m.payload, "too many clients") != null);

    try first.writeMessage('X', "");
    try first.flush();
}

test "unix socket listener" {
    const alloc = testing.allocator;
    var shared = guc.Shared.init(alloc);
    defer shared.deinit();
    var pm = try Postmaster.init(alloc, &shared, backend_mod.default_handler, .{
        .port = 55433,
        .listen_addresses = "",
        .unix_socket_directories = "/tmp",
        .max_connections = 2,
    });
    const thread = try std.Thread.spawn(.{}, Postmaster.run, .{&pm});
    defer {
        pm.requestShutdown();
        thread.join();
        pm.deinit();
    }
    const rc = linux.socket(linux.AF.UNIX, linux.SOCK.STREAM, 0);
    try testing.expect(errnoOf(rc) == .SUCCESS);
    const fd: std.posix.fd_t = @intCast(rc);
    var addr = linux.sockaddr.un{ .path = @splat(0) };
    const path = "/tmp/.s.PGSQL.55433";
    @memcpy(addr.path[0..path.len], path);
    const addr_len: linux.socklen_t = @intCast(@offsetOf(linux.sockaddr.un, "path") + path.len);
    try testing.expect(errnoOf(linux.connect(fd, @ptrCast(&addr), addr_len)) == .SUCCESS);
    var conn = pqcomm.Conn.init(alloc, fd);
    defer conn.deinit();
    try sendStartup(&conn, backend_mod.protocol_v3, &.{
        .{ .name = "user", .value = "ryo" },
    });
    const info = try readUntilReady(&conn);
    try testing.expect(info.saw_auth_ok);
    try conn.writeMessage('X', "");
    try conn.flush();
}
