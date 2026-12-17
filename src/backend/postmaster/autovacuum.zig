//! Autovacuum-lite (design/03 §4.1 item 2, Phase 5).
//!
//! PostgreSQL runs a launcher plus a fleet of workers; simplepg v1
//! runs one thread that periodically asks the coordinator (via the
//! Hooks callback interface) for per-relation statistics and vacuums
//! / analyzes relations over threshold, in the same thread. This
//! keeps the module free of catalog/executor dependencies: the
//! coordinator wires Hooks to a Database session (see ddl.zig
//! autovacuumHooks) and decides when to start/stop the thread.
//!
//! Trigger policy (PostgreSQL defaults): vacuum when
//!   n_dead > autovacuum_vacuum_threshold (50)
//!            + autovacuum_vacuum_scale_factor (0.2) * reltuples
//! analyze when
//!   n_mod_since_analyze > autovacuum_analyze_threshold (50)
//!            + autovacuum_analyze_scale_factor (0.1) * reltuples
//! n_dead / n_mod_since_analyze come from the stats-lite counters
//! in vacuum.zig (executor ModifyTable hooks); reltuples is the
//! pg_class estimate supplied by the list callback (-1 = unknown,
//! treated as the live estimate, else 0).

const std = @import("std");
const lwlock = @import("../storage/lmgr/lwlock.zig");

const Allocator = std.mem.Allocator;

pub const RelStats = struct {
    db_oid: u32,
    rel_oid: u32,
    /// pg_class.reltuples; -1 when never analyzed/vacuumed.
    reltuples: f64 = -1,
    n_dead: i64 = 0,
    n_mod_since_analyze: i64 = 0,
};

pub const Hooks = struct {
    ctx: *anyopaque,
    /// List candidate relations (user tables) with current stats.
    /// Returned slice is allocated from `alloc` (per-cycle arena);
    /// the autovacuum thread frees it via the arena reset.
    list_relations: *const fn (ctx: *anyopaque, alloc: Allocator) anyerror![]RelStats,
    /// Vacuum one relation (own transaction; must not be called
    /// inside an explicit block). Errors are logged-and-skipped by
    /// the worker loop via the return value.
    vacuum_relation: *const fn (ctx: *anyopaque, db_oid: u32, rel_oid: u32) anyerror!void,
    /// Analyze one relation.
    analyze_relation: *const fn (ctx: *anyopaque, db_oid: u32, rel_oid: u32) anyerror!void,
};

pub const Options = struct {
    /// autovacuum_naptime, seconds (PostgreSQL default 60).
    naptime_s: u32 = 60,
    vacuum_threshold: f64 = 50,
    vacuum_scale_factor: f64 = 0.2,
    analyze_threshold: f64 = 50,
    analyze_scale_factor: f64 = 0.1,
};

pub fn needsVacuum(stats: RelStats, options: Options) bool {
    const tuples = if (stats.reltuples >= 0) stats.reltuples else 0;
    const threshold = options.vacuum_threshold + options.vacuum_scale_factor * tuples;
    return @as(f64, @floatFromInt(stats.n_dead)) > threshold;
}

pub fn needsAnalyze(stats: RelStats, options: Options) bool {
    const tuples = if (stats.reltuples >= 0) stats.reltuples else 0;
    const threshold = options.analyze_threshold + options.analyze_scale_factor * tuples;
    return @as(f64, @floatFromInt(stats.n_mod_since_analyze)) > threshold;
}

pub const Autovacuum = struct {
    alloc: Allocator,
    hooks: Hooks,
    options: Options,
    thread: ?std.Thread = null,
    stop_flag: std.atomic.Value(bool) = .init(false),
    /// Completed cycles / actions, for tests and observability.
    cycles: std.atomic.Value(u64) = .init(0),
    vacuums_run: std.atomic.Value(u64) = .init(0),
    analyzes_run: std.atomic.Value(u64) = .init(0),
    errors: std.atomic.Value(u64) = .init(0),
    wake_lock: lwlock.Mutex = .{},
    wake_cv: lwlock.ConditionVariable = .{},
    wake_requested: bool = false,

    pub fn init(alloc: Allocator, hooks: Hooks, options: Options) !*Autovacuum {
        const self = try alloc.create(Autovacuum);
        self.* = .{ .alloc = alloc, .hooks = hooks, .options = options };
        return self;
    }

    pub fn deinit(self: *Autovacuum) void {
        self.stop();
        self.alloc.destroy(self);
    }

    pub fn start(self: *Autovacuum) !void {
        self.stop_flag.store(false, .release);
        self.thread = try std.Thread.spawn(.{}, workerMain, .{self});
    }

    pub fn stop(self: *Autovacuum) void {
        self.stop_flag.store(true, .release);
        self.wake_lock.lock();
        self.wake_cv.broadcast();
        self.wake_lock.unlock();
        if (self.thread) |t| {
            t.join();
            self.thread = null;
        }
    }

    /// Wake the worker for an immediate cycle (tests / manual nudge).
    pub fn wake(self: *Autovacuum) void {
        self.wake_lock.lock();
        self.wake_requested = true;
        self.wake_cv.broadcast();
        self.wake_lock.unlock();
    }

    /// One launcher+worker cycle: list, then vacuum/analyze every
    /// relation over threshold. Callable synchronously (tests, and
    /// a future SQL-callable trigger). Returns actions taken.
    pub fn runCycle(self: *Autovacuum) u64 {
        var arena = std.heap.ArenaAllocator.init(self.alloc);
        defer arena.deinit();
        const rels = self.hooks.list_relations(self.hooks.ctx, arena.allocator()) catch {
            _ = self.errors.fetchAdd(1, .monotonic);
            return 0;
        };
        var actions: u64 = 0;
        for (rels) |rel| {
            if (self.stop_flag.load(.acquire)) break;
            const do_vacuum = needsVacuum(rel, self.options);
            const do_analyze = needsAnalyze(rel, self.options);
            if (do_vacuum) {
                self.hooks.vacuum_relation(self.hooks.ctx, rel.db_oid, rel.rel_oid) catch {
                    _ = self.errors.fetchAdd(1, .monotonic);
                    continue;
                };
                _ = self.vacuums_run.fetchAdd(1, .monotonic);
                actions += 1;
            }
            if (do_analyze) {
                self.hooks.analyze_relation(self.hooks.ctx, rel.db_oid, rel.rel_oid) catch {
                    _ = self.errors.fetchAdd(1, .monotonic);
                    continue;
                };
                _ = self.analyzes_run.fetchAdd(1, .monotonic);
                actions += 1;
            }
        }
        _ = self.cycles.fetchAdd(1, .monotonic);
        return actions;
    }

    fn workerMain(self: *Autovacuum) void {
        while (!self.stop_flag.load(.acquire)) {
            _ = self.runCycle();
            // Sleep naptime, polling for stop/wake at 100 ms
            // (ConditionVariable has no timed wait yet; same pattern
            // as checkpointer.zig).
            var slept_ms: u64 = 0;
            const nap_ms: u64 = @as(u64, self.options.naptime_s) * 1000;
            while (slept_ms < nap_ms and !self.stop_flag.load(.acquire)) {
                self.wake_lock.lock();
                const wake_now = self.wake_requested;
                self.wake_requested = false;
                self.wake_lock.unlock();
                if (wake_now) break;
                sleepMs(100);
                slept_ms += 100;
            }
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

// ---------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------

const testing = std.testing;

test "autovacuum thresholds follow PostgreSQL defaults" {
    const opts = Options{};
    // 50 + 0.2*1000 = 250
    try testing.expect(!needsVacuum(.{ .db_oid = 1, .rel_oid = 2, .reltuples = 1000, .n_dead = 250 }, opts));
    try testing.expect(needsVacuum(.{ .db_oid = 1, .rel_oid = 2, .reltuples = 1000, .n_dead = 251 }, opts));
    // Unknown reltuples: threshold is the flat 50.
    try testing.expect(needsVacuum(.{ .db_oid = 1, .rel_oid = 2, .reltuples = -1, .n_dead = 51 }, opts));
    // Analyze: 50 + 0.1*1000 = 150
    try testing.expect(!needsAnalyze(.{ .db_oid = 1, .rel_oid = 2, .reltuples = 1000, .n_mod_since_analyze = 150 }, opts));
    try testing.expect(needsAnalyze(.{ .db_oid = 1, .rel_oid = 2, .reltuples = 1000, .n_mod_since_analyze = 151 }, opts));
}

test "autovacuum cycle drives callbacks" {
    const Ctx = struct {
        vacuumed: u32 = 0,
        analyzed: u32 = 0,
        fn list(ctx: *anyopaque, alloc: Allocator) anyerror![]RelStats {
            _ = ctx;
            const rels = try alloc.alloc(RelStats, 2);
            rels[0] = .{ .db_oid = 1, .rel_oid = 10, .reltuples = 100, .n_dead = 100, .n_mod_since_analyze = 100 };
            rels[1] = .{ .db_oid = 1, .rel_oid = 11, .reltuples = 100, .n_dead = 1, .n_mod_since_analyze = 1 };
            return rels;
        }
        fn vac(ctx: *anyopaque, _: u32, _: u32) anyerror!void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.vacuumed += 1;
        }
        fn ana(ctx: *anyopaque, _: u32, _: u32) anyerror!void {
            const self: *@This() = @ptrCast(@alignCast(ctx));
            self.analyzed += 1;
        }
    };
    var ctx = Ctx{};
    const av = try Autovacuum.init(testing.allocator, .{
        .ctx = &ctx,
        .list_relations = Ctx.list,
        .vacuum_relation = Ctx.vac,
        .analyze_relation = Ctx.ana,
    }, .{});
    defer av.deinit();
    try testing.expectEqual(@as(u64, 2), av.runCycle());
    try testing.expectEqual(@as(u32, 1), ctx.vacuumed);
    try testing.expectEqual(@as(u32, 1), ctx.analyzed);
}
