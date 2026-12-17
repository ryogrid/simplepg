// checkpointer.zig — checkpointer, background writer and WAL writer
// threads (minimal port, design/02-storage-and-wal.md §7).
//
// PostgreSQL runs these as auxiliary processes; simplepg runs them as
// dedicated threads. All interaction with the buffer manager, catalogs
// and SLRUs goes through the explicit Hooks interface below so the
// coordinator can wire in Phase 3A (buffer manager) and later phases
// without this file depending on them.
//
// CreateCheckPoint sequence (reduced from xlog.c CreateCheckPoint):
//   1. redo = current WAL insert position
//   2. hooks.flush_buffers(redo)      -- BufferSync equivalent
//   3. hooks.sync_files()             -- absorb fsync requests
//   4. insert checkpoint WAL record (RM_XLOG_ID, CheckPoint body)
//   5. XLogFlush to record end
//   6. update pg_control (checkPoint, checkPointCopy, state) + fsync
//   7. truncate WAL segments before redo
//   8. hooks.truncate_slru()          -- CLOG etc., optional

const std = @import("std");
const lwlock = @import("../storage/lmgr/lwlock.zig");
const xlog = @import("../access/transam/xlog.zig");
const control = @import("../access/transam/control.zig");

const Allocator = std.mem.Allocator;
const Mutex = lwlock.Mutex;
const ConditionVariable = lwlock.ConditionVariable;

pub const CheckpointKind = enum {
    online, // XLOG_CHECKPOINT_ONLINE
    shutdown, // XLOG_CHECKPOINT_SHUTDOWN
    end_of_recovery, // online record + state transition handled by caller
};

/// Integration hooks supplied by the coordinator. All are called from
/// the checkpointer/bgwriter thread (except where noted); they must be
/// thread-safe against backend threads.
pub const Hooks = struct {
    ctx: *anyopaque,
    /// Write out all dirty buffers (BufferSync). Pages with pd_lsn
    /// beyond redo must have their WAL flushed first — the buffer
    /// manager's write path is responsible for that (WAL-before-data).
    flush_buffers: *const fn (ctx: *anyopaque, redo_lsn: xlog.XLogRecPtr) anyerror!void,
    /// fsync relation files dirtied since the last checkpoint
    /// (sync-request queue absorption). May be a no-op if the storage
    /// manager fsyncs eagerly.
    sync_files: *const fn (ctx: *anyopaque) anyerror!void,
    /// Fill the variable fields of the CheckPoint struct (nextXid,
    /// nextOid, oldestXid, ...). redo/timeline/time are set by the
    /// checkpointer after this returns.
    fill_checkpoint: *const fn (ctx: *anyopaque, ckpt: *control.CheckPoint) void,
    /// Truncate CLOG/SLRU below the oldest needed XID. Optional.
    truncate_slru: ?*const fn (ctx: *anyopaque, ckpt: *const control.CheckPoint) anyerror!void = null,
    /// Bgwriter: write up to max_pages dirty buffers ahead of the
    /// clock hand; return how many were written. Optional (bgwriter
    /// idles without it).
    bgwriter_write: ?*const fn (ctx: *anyopaque, max_pages: u32) anyerror!u32 = null,
};

pub const CheckpointerOptions = struct {
    data_dir: []const u8,
    /// checkpoint_timeout, seconds (GUC default 300).
    checkpoint_timeout_s: u32 = 300,
    /// max_wal_size trigger, bytes since last checkpoint redo
    /// (GUC default 1 GB). 0 disables the volume trigger.
    max_wal_size_bytes: u64 = 1024 * 1024 * 1024,
    /// bgwriter_delay, ms (GUC default 200).
    bgwriter_delay_ms: u32 = 200,
    /// bgwriter_lru_maxpages (GUC default 100).
    bgwriter_lru_maxpages: u32 = 100,
    /// wal_writer_delay, ms (GUC default 200).
    wal_writer_delay_ms: u32 = 200,
};

pub const Checkpointer = struct {
    allocator: Allocator,
    wal: *xlog.WalWriter,
    hooks: Hooks,
    options: CheckpointerOptions,
    data_dir: []u8,

    /// Control file image owned by the checkpointer; updated under
    /// control_lock and written on each checkpoint / state change.
    control_data: control.ControlFileData,
    control_lock: Mutex = .{},

    // Request queue state (guarded by request_lock).
    request_lock: Mutex = .{},
    request_cv: ConditionVariable = .{},
    pending_requests: u32 = 0,
    pending_kind: CheckpointKind = .online,
    /// Completed checkpoint count; requesters wait for it to advance.
    completed: u64 = 0,
    last_redo_lsn: xlog.XLogRecPtr = xlog.InvalidXLogRecPtr,
    last_checkpoint_lsn: xlog.XLogRecPtr = xlog.InvalidXLogRecPtr,
    last_checkpoint_time_s: i64 = 0,
    shutdown_requested: bool = false,

    thread: ?std.Thread = null,
    bgwriter_thread: ?std.Thread = null,
    walwriter_thread: ?std.Thread = null,
    stop_flag: std.atomic.Value(bool) = .init(false),

    pub fn init(
        allocator: Allocator,
        wal: *xlog.WalWriter,
        hooks: Hooks,
        options: CheckpointerOptions,
        control_data: control.ControlFileData,
    ) !*Checkpointer {
        const self = try allocator.create(Checkpointer);
        self.* = .{
            .allocator = allocator,
            .wal = wal,
            .hooks = hooks,
            .options = options,
            .data_dir = try allocator.dupe(u8, options.data_dir),
            .control_data = control_data,
            .last_redo_lsn = control_data.check_point_copy.redo,
            .last_checkpoint_lsn = control_data.check_point,
            .last_checkpoint_time_s = xlog.nowSeconds(),
        };
        return self;
    }

    pub fn deinit(self: *Checkpointer) void {
        self.stop();
        self.allocator.free(self.data_dir);
        self.allocator.destroy(self);
    }

    // -----------------------------------------------------------------
    // Checkpoint execution (also callable synchronously, e.g. at
    // startup end-of-recovery or in tests)
    // -----------------------------------------------------------------

    pub const CheckpointResult = struct {
        redo_lsn: xlog.XLogRecPtr,
        record_lsn: xlog.XLogRecPtr,
        record_end_lsn: xlog.XLogRecPtr,
    };

    pub fn createCheckPoint(self: *Checkpointer, kind: CheckpointKind) !CheckpointResult {
        const redo = self.wal.insertPosition();

        try self.hooks.flush_buffers(self.hooks.ctx, redo);
        try self.hooks.sync_files(self.hooks.ctx);

        var ckpt = std.mem.zeroes(control.CheckPoint);
        self.hooks.fill_checkpoint(self.hooks.ctx, &ckpt);
        ckpt.redo = redo;
        ckpt.this_timeline_id = self.wal.timeline;
        ckpt.prev_timeline_id = self.wal.timeline;
        ckpt.time = xlog.nowSeconds();

        var builder = xlog.RecordBuilder.init(self.allocator, .xlog, switch (kind) {
            .online, .end_of_recovery => xlog.XLOG_CHECKPOINT_ONLINE,
            .shutdown => xlog.XLOG_CHECKPOINT_SHUTDOWN,
        });
        defer builder.deinit();
        try builder.registerData(std.mem.asBytes(&ckpt));
        const inserted = try self.wal.insertReturningStart(&builder);
        try self.wal.flush(inserted.end);

        // Update pg_control.
        self.control_lock.lock();
        self.control_data.check_point = inserted.start;
        self.control_data.check_point_copy = ckpt;
        if (kind == .shutdown) {
            self.control_data.state = .shutdowned;
        } else if (self.control_data.state != .in_production) {
            self.control_data.state = .in_production;
        }
        const write_result = control.writeControlFile(self.data_dir, &self.control_data);
        self.control_lock.unlock();
        try write_result;

        _ = try self.wal.truncateSegmentsBefore(redo);
        if (self.hooks.truncate_slru) |f| try f(self.hooks.ctx, &ckpt);

        self.request_lock.lock();
        self.last_redo_lsn = redo;
        self.last_checkpoint_lsn = inserted.start;
        self.last_checkpoint_time_s = xlog.nowSeconds();
        self.completed += 1;
        self.request_cv.broadcast();
        self.request_lock.unlock();

        return .{
            .redo_lsn = redo,
            .record_lsn = inserted.start,
            .record_end_lsn = inserted.end,
        };
    }

    /// Update only the DBState in pg_control (startup/shutdown
    /// transitions), fsync'd.
    pub fn updateState(self: *Checkpointer, state: control.DBState) !void {
        self.control_lock.lock();
        defer self.control_lock.unlock();
        self.control_data.state = state;
        try control.writeControlFile(self.data_dir, &self.control_data);
    }

    // -----------------------------------------------------------------
    // Request queue + threads
    // -----------------------------------------------------------------

    /// RequestCheckpoint: queue a checkpoint; if wait is true, block
    /// until a checkpoint that started after this request completes.
    pub fn requestCheckpoint(self: *Checkpointer, kind: CheckpointKind, wait: bool) void {
        self.request_lock.lock();
        const target = self.completed + 1;
        self.pending_requests += 1;
        if (kind == .shutdown) self.pending_kind = .shutdown;
        self.request_cv.broadcast();
        if (wait) {
            while (self.completed < target and !self.stop_flag.load(.acquire)) {
                self.request_cv.wait(&self.request_lock);
            }
        }
        self.request_lock.unlock();
    }

    /// Called from WAL insertion paths (or periodically) to trigger a
    /// checkpoint when WAL volume since redo exceeds max_wal_size.
    pub fn notifyWalInserted(self: *Checkpointer, end_lsn: xlog.XLogRecPtr) void {
        if (self.options.max_wal_size_bytes == 0) return;
        self.request_lock.lock();
        defer self.request_lock.unlock();
        if (self.last_redo_lsn != xlog.InvalidXLogRecPtr and
            end_lsn > self.last_redo_lsn and
            end_lsn - self.last_redo_lsn >= self.options.max_wal_size_bytes and
            self.pending_requests == 0)
        {
            self.pending_requests += 1;
            self.request_cv.broadcast();
        }
    }

    pub fn start(self: *Checkpointer) !void {
        self.stop_flag.store(false, .release);
        self.thread = try std.Thread.spawn(.{}, checkpointerMain, .{self});
        self.bgwriter_thread = try std.Thread.spawn(.{}, bgwriterMain, .{self});
        self.walwriter_thread = try std.Thread.spawn(.{}, walwriterMain, .{self});
    }

    pub fn stop(self: *Checkpointer) void {
        self.stop_flag.store(true, .release);
        self.request_lock.lock();
        self.request_cv.broadcast();
        self.request_lock.unlock();
        if (self.thread) |t| {
            t.join();
            self.thread = null;
        }
        if (self.bgwriter_thread) |t| {
            t.join();
            self.bgwriter_thread = null;
        }
        if (self.walwriter_thread) |t| {
            t.join();
            self.walwriter_thread = null;
        }
    }

    fn checkpointerMain(self: *Checkpointer) void {
        while (!self.stop_flag.load(.acquire)) {
            // Wait for a request or the timeout, polling at 100 ms
            // (ConditionVariable has no timed wait yet).
            var do_checkpoint = false;
            var kind: CheckpointKind = .online;
            {
                self.request_lock.lock();
                defer self.request_lock.unlock();
                if (self.pending_requests > 0) {
                    do_checkpoint = true;
                    kind = self.pending_kind;
                    self.pending_requests = 0;
                    self.pending_kind = .online;
                } else if (xlog.nowSeconds() - self.last_checkpoint_time_s >=
                    @as(i64, @intCast(self.options.checkpoint_timeout_s)))
                {
                    // Only checkpoint on timeout if WAL advanced, as
                    // PostgreSQL does (avoid useless checkpoints).
                    if (self.wal.insertPosition() > self.last_checkpoint_lsn) {
                        do_checkpoint = true;
                        kind = .online;
                    } else {
                        self.last_checkpoint_time_s = xlog.nowSeconds();
                    }
                }
            }
            if (do_checkpoint) {
                _ = self.createCheckPoint(kind) catch |err| {
                    std.log.err("checkpoint failed: {s}", .{@errorName(err)});
                    // Wake waiters so they do not hang forever; the
                    // failure is logged, matching PostgreSQL's
                    // log-and-continue checkpointer behavior.
                    self.request_lock.lock();
                    self.completed += 1;
                    self.request_cv.broadcast();
                    self.request_lock.unlock();
                };
            } else {
                sleepMs(100);
            }
        }
    }

    fn bgwriterMain(self: *Checkpointer) void {
        // Simple adaptive scan sizing (bgwriter_lru_multiplier reduced
        // to: grow when the previous round filled its quota, shrink
        // when it wrote nothing).
        var max_pages: u32 = self.options.bgwriter_lru_maxpages;
        while (!self.stop_flag.load(.acquire)) {
            sleepMs(self.options.bgwriter_delay_ms);
            if (self.stop_flag.load(.acquire)) break;
            const write_fn = self.hooks.bgwriter_write orelse continue;
            const written = write_fn(self.hooks.ctx, max_pages) catch |err| {
                std.log.err("bgwriter round failed: {s}", .{@errorName(err)});
                continue;
            };
            if (written >= max_pages and max_pages < self.options.bgwriter_lru_maxpages * 4) {
                max_pages *= 2;
            } else if (written == 0 and max_pages > self.options.bgwriter_lru_maxpages) {
                max_pages = @max(self.options.bgwriter_lru_maxpages, max_pages / 2);
            }
        }
    }

    fn walwriterMain(self: *Checkpointer) void {
        while (!self.stop_flag.load(.acquire)) {
            sleepMs(self.options.wal_writer_delay_ms);
            if (self.stop_flag.load(.acquire)) break;
            const pos = self.wal.insertPosition();
            if (pos > self.wal.flushedPosition()) {
                self.wal.flush(pos) catch |err| {
                    std.log.err("walwriter flush failed: {s}", .{@errorName(err)});
                };
            }
            self.notifyWalInserted(pos);
        }
    }
};

fn sleepMs(ms: u32) void {
    var req: std.os.linux.timespec = .{
        .sec = @intCast(ms / 1000),
        .nsec = @intCast((ms % 1000) * 1_000_000),
    };
    _ = std.os.linux.nanosleep(&req, &req);
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

const TestHooks = struct {
    flush_calls: u32 = 0,
    sync_calls: u32 = 0,
    bgwriter_calls: u32 = 0,
    last_redo: xlog.XLogRecPtr = 0,

    fn flushBuffers(ctx: *anyopaque, redo: xlog.XLogRecPtr) anyerror!void {
        const self: *TestHooks = @ptrCast(@alignCast(ctx));
        self.flush_calls += 1;
        self.last_redo = redo;
    }
    fn syncFiles(ctx: *anyopaque) anyerror!void {
        const self: *TestHooks = @ptrCast(@alignCast(ctx));
        self.sync_calls += 1;
    }
    fn fillCheckpoint(ctx: *anyopaque, ckpt: *control.CheckPoint) void {
        _ = ctx;
        ckpt.full_page_writes = true;
        ckpt.wal_level = @backingInt(control.WalLevel.minimal);
        ckpt.next_xid = control.FullTransactionId.fromXid(777);
        ckpt.next_oid = 20000;
        ckpt.oldest_xid = 100;
    }
    fn bgwriterWrite(ctx: *anyopaque, max_pages: u32) anyerror!u32 {
        const self: *TestHooks = @ptrCast(@alignCast(ctx));
        self.bgwriter_calls += 1;
        _ = max_pages;
        return 0;
    }
};

test "createCheckPoint writes WAL record and updates pg_control" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [xlog.max_path_bytes]u8 = undefined;
    const dir = try std.fmt.bufPrint(&path_buf, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    const alloc = testing.allocator;
    const seg_size: u64 = 64 * 1024;

    var wal_dir_buf: [xlog.max_path_bytes]u8 = undefined;
    const wal_dir = try std.fmt.bufPrint(&wal_dir_buf, "{s}/pg_wal", .{dir});
    const writer = try xlog.WalWriter.init(alloc, .{
        .wal_dir = wal_dir,
        .seg_size = seg_size,
        .system_identifier = 999,
    });
    defer writer.deinit();
    const start_lsn = writer.insertPosition();

    // Some WAL before the checkpoint.
    var b = xlog.RecordBuilder.init(alloc, .heap, 0x00);
    defer b.deinit();
    try b.registerData("pre-checkpoint");
    _ = try writer.insert(&b);

    var hooks_state = TestHooks{};
    var ctrl = control.defaultControlFile(999, 1);
    ctrl.xlog_seg_size = @intCast(seg_size);
    try control.writeControlFile(dir, &ctrl);

    const ckptr = try Checkpointer.init(alloc, writer, .{
        .ctx = &hooks_state,
        .flush_buffers = TestHooks.flushBuffers,
        .sync_files = TestHooks.syncFiles,
        .fill_checkpoint = TestHooks.fillCheckpoint,
        .bgwriter_write = TestHooks.bgwriterWrite,
    }, .{ .data_dir = dir }, ctrl);
    defer ckptr.deinit();

    const result = try ckptr.createCheckPoint(.online);
    try testing.expectEqual(@as(u32, 1), hooks_state.flush_calls);
    try testing.expectEqual(@as(u32, 1), hooks_state.sync_calls);
    try testing.expectEqual(result.redo_lsn, hooks_state.last_redo);
    try testing.expect(result.record_lsn >= result.redo_lsn);
    try testing.expect(writer.flushedPosition() >= result.record_end_lsn);

    // pg_control reflects the checkpoint.
    const back = try control.readControlFile(dir);
    try testing.expectEqual(result.record_lsn, back.check_point);
    try testing.expectEqual(result.redo_lsn, back.check_point_copy.redo);
    try testing.expectEqual(@as(xlog.TransactionId, 777), back.check_point_copy.next_xid.xid());
    try testing.expectEqual(control.DBState.in_production, back.state);

    // The checkpoint record is readable from WAL with the right shape.
    var reader = try xlog.Reader.init(alloc, wal_dir, seg_size, 1, start_lsn);
    defer reader.deinit();
    var rec1 = (try reader.next()).?;
    defer rec1.deinit(alloc);
    var rec2 = (try reader.next()).?;
    defer rec2.deinit(alloc);
    try testing.expectEqual(xlog.RmgrId.xlog, rec2.rmid);
    try testing.expectEqual(xlog.XLOG_CHECKPOINT_ONLINE, rec2.info & xlog.XLR_RMGR_INFO_MASK);
    try testing.expectEqual(result.record_lsn, rec2.lsn);
    try testing.expectEqual(@as(usize, @sizeOf(control.CheckPoint)), rec2.main_data.len);
    const ckpt_body = std.mem.bytesAsValue(control.CheckPoint, rec2.main_data[0..@sizeOf(control.CheckPoint)]);
    try testing.expectEqual(result.redo_lsn, ckpt_body.redo);
    try testing.expectEqual(@as(xlog.TransactionId, 777), ckpt_body.next_xid.xid());

    // Shutdown checkpoint flips state.
    _ = try ckptr.createCheckPoint(.shutdown);
    const back2 = try control.readControlFile(dir);
    try testing.expectEqual(control.DBState.shutdowned, back2.state);
}

test "checkpointer thread services requests; bgwriter/walwriter run" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [xlog.max_path_bytes]u8 = undefined;
    const dir = try std.fmt.bufPrint(&path_buf, ".zig-cache/tmp/{s}", .{tmp.sub_path});
    const alloc = testing.allocator;
    const seg_size: u64 = 64 * 1024;

    var wal_dir_buf: [xlog.max_path_bytes]u8 = undefined;
    const wal_dir = try std.fmt.bufPrint(&wal_dir_buf, "{s}/pg_wal", .{dir});
    const writer = try xlog.WalWriter.init(alloc, .{ .wal_dir = wal_dir, .seg_size = seg_size });
    defer writer.deinit();

    var hooks_state = TestHooks{};
    var ctrl = control.defaultControlFile(1, 1);
    ctrl.xlog_seg_size = @intCast(seg_size);
    try control.writeControlFile(dir, &ctrl);

    const ckptr = try Checkpointer.init(alloc, writer, .{
        .ctx = &hooks_state,
        .flush_buffers = TestHooks.flushBuffers,
        .sync_files = TestHooks.syncFiles,
        .fill_checkpoint = TestHooks.fillCheckpoint,
        .bgwriter_write = TestHooks.bgwriterWrite,
    }, .{
        .data_dir = dir,
        .checkpoint_timeout_s = 3600,
        .bgwriter_delay_ms = 20,
        .wal_writer_delay_ms = 20,
    }, ctrl);
    defer ckptr.deinit();

    try ckptr.start();
    ckptr.requestCheckpoint(.online, true);
    try testing.expect(hooks_state.flush_calls >= 1);
    // Give bgwriter a chance to run at least once.
    sleepMs(100);
    ckptr.stop();
    try testing.expect(hooks_state.bgwriter_calls >= 1);
}
