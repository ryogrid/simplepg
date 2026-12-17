//! Synchronization primitives for simplepg.
//!
//! Port of the roles played by PostgreSQL's `slock_t` spinlocks, LWLocks
//! (`src/backend/storage/lmgr/lwlock.c`), condition variables
//! (`src/backend/storage/lmgr/condition_variable.c`) and latches
//! (`src/backend/storage/ipc/latch.c`), adapted to a single multithreaded
//! process per design/01-architecture.md section 3.3 and
//! design/02-storage-and-wal.md section 3.3:
//!
//!   * SpinLock: plain atomic test-and-set with spinLoopHint backoff.
//!   * LWLock: shared/exclusive lock; atomic state word for the fast path,
//!     FIFO wait queue of stack-allocated waiter nodes parked on per-waiter
//!     futex words for the slow path. Fairness: once waiters are queued,
//!     new arrivals enqueue behind them (no barging), except that a batch
//!     of consecutive shared waiters at the head of the queue is granted
//!     together. This is stricter than PostgreSQL (which lets shared
//!     lockers barge ahead of a queued exclusive waiter in some paths);
//!     the stricter rule prevents writer starvation and is invisible to
//!     correct lock-ordering discipline.
//!   * ConditionVariable: PostgreSQL-style prepare/sleep/cancel protocol
//!     plus a convenience wait/signal/broadcast on top of a mutex.
//!   * Latch: atomic flag + eventfd, so a backend can poll(2) on its
//!     client socket and its latch simultaneously (WaitLatchOrSocket).
//!
//! Unlike PostgreSQL there is no crashed-peer cleanup: a thread that
//! panics while holding a lock takes the process with it
//! (design/01-architecture.md section 2), so no held-at-crash handling
//! exists here.
//!
//! Self-contained: depends only on std. Run `zig test lwlock.zig`.

const std = @import("std");
const linux = std.os.linux;
const assert = std.debug.assert;

// ---------------------------------------------------------------------------
// Futex helpers (private futexes; all waiters are threads of this process)
// ---------------------------------------------------------------------------

fn futexWait(word: *const std.atomic.Value(u32), expected: u32) void {
    // Returns on wake, on value mismatch (EAGAIN), or spuriously; callers
    // always re-check their condition in a loop.
    _ = linux.futex_3arg(
        @ptrCast(word),
        .{ .cmd = .WAIT, .private = true },
        expected,
    );
}

fn futexWake(word: *const std.atomic.Value(u32), count: u32) void {
    _ = linux.futex_3arg(
        @ptrCast(word),
        .{ .cmd = .WAKE, .private = true },
        count,
    );
}

// ---------------------------------------------------------------------------
// SpinLock — PostgreSQL slock_t / S_LOCK
// ---------------------------------------------------------------------------

pub const SpinLock = struct {
    state: std.atomic.Value(u32) = .init(0), // 0 = free, 1 = held

    pub fn lock(self: *SpinLock) void {
        var spins: u32 = 0;
        while (self.state.cmpxchgWeak(0, 1, .acquire, .monotonic) != null) {
            spins += 1;
            if (spins < 100) {
                std.atomic.spinLoopHint();
            } else {
                // Long hold (or oversubscribed cores): yield rather than
                // burn a core, mirroring PostgreSQL's s_lock backoff to
                // a semaphore sleep, simplified for threads.
                std.Thread.yield() catch {};
                spins = 0;
            }
        }
    }

    pub fn tryLock(self: *SpinLock) bool {
        return self.state.cmpxchgStrong(0, 1, .acquire, .monotonic) == null;
    }

    pub fn unlock(self: *SpinLock) void {
        assert(self.state.load(.monotonic) == 1);
        self.state.store(0, .release);
    }
};

// ---------------------------------------------------------------------------
// Mutex — plain futex mutex (Mutex no longer exists in Zig
// 0.17; std.Io.Mutex needs an Io instance, which backend threads do not
// carry). Three-state protocol as in std.Io.Mutex.
// ---------------------------------------------------------------------------

pub const Mutex = struct {
    state: std.atomic.Value(u32) = .init(0), // 0 free, 1 held, 2 held+waiters

    pub fn lock(self: *Mutex) void {
        if (self.state.cmpxchgStrong(0, 1, .acquire, .monotonic) == null) return;
        while (self.state.swap(2, .acquire) != 0) {
            futexWait(&self.state, 2);
        }
    }

    pub fn tryLock(self: *Mutex) bool {
        return self.state.cmpxchgStrong(0, 1, .acquire, .monotonic) == null;
    }

    pub fn unlock(self: *Mutex) void {
        switch (self.state.swap(0, .release)) {
            0 => unreachable,
            1 => {},
            else => futexWake(&self.state, 1),
        }
    }
};

fn sleepMs(ms: u64) void {
    var req: linux.timespec = .{ .sec = @intCast(ms / 1000), .nsec = @intCast((ms % 1000) * 1_000_000) };
    _ = linux.nanosleep(&req, &req);
}

// ---------------------------------------------------------------------------
// LWLock — PostgreSQL LWLockAcquire/LWLockRelease
// ---------------------------------------------------------------------------

pub const LWLockMode = enum { shared, exclusive };

/// Tranche IDs name groups of LWLocks for wait-event reporting, as in
/// PostgreSQL (LWLockRegisterTranche). The numeric values only need to be
/// stable within simplepg; they are not persisted.
pub const Tranche = enum(u16) {
    main = 0,
    buffer_content = 1,
    buffer_io = 2,
    wal_insert = 3,
    wal_write = 4,
    proc_array = 5,
    clog = 6,
    xact = 7,
    lock_manager = 8,
    catalog = 9,
    checkpointer = 10,
    bgwriter = 11,
    user_defined = 100,
    _,
};

pub const LWLock = struct {
    // State word layout (simplified from PostgreSQL's; not persisted):
    //   bits 0..29 : shared holder count
    //   bit  30    : exclusive held
    //   bit  31    : waiters queued (fast path must not barge)
    const shared_mask: u32 = (1 << 30) - 1;
    const excl_bit: u32 = 1 << 30;
    const waiters_bit: u32 = 1 << 31;

    state: std.atomic.Value(u32) = .init(0),
    /// Guards the wait queue and slow-path state transitions.
    queue_lock: SpinLock = .{},
    queue_head: ?*Waiter = null,
    queue_tail: ?*Waiter = null,
    tranche: Tranche = .main,
    /// Optional name for diagnostics (PostgreSQL tranche name analogue).
    name: []const u8 = "",

    const Waiter = struct {
        mode: LWLockMode,
        /// Futex word: 0 = waiting, 1 = granted.
        granted: std.atomic.Value(u32) = .init(0),
        next: ?*Waiter = null,
    };

    pub fn init(tranche: Tranche, name: []const u8) LWLock {
        return .{ .tranche = tranche, .name = name };
    }

    /// LWLockAcquire. Blocks until granted.
    pub fn acquire(self: *LWLock, mode: LWLockMode) void {
        if (self.tryAcquire(mode)) return;
        self.acquireSlow(mode);
    }

    /// LWLockConditionalAcquire. Returns false instead of blocking.
    /// Note: also returns false if waiters are queued, even if the lock
    /// is momentarily grantable — barging would break FIFO fairness.
    pub fn tryAcquire(self: *LWLock, mode: LWLockMode) bool {
        var s = self.state.load(.monotonic);
        while (true) {
            if (s & waiters_bit != 0) return false;
            const next: u32 = switch (mode) {
                .shared => blk: {
                    if (s & excl_bit != 0) return false;
                    assert((s & shared_mask) < shared_mask);
                    break :blk s + 1;
                },
                .exclusive => blk: {
                    if (s != 0) return false;
                    break :blk excl_bit;
                },
            };
            if (self.state.cmpxchgWeak(s, next, .acquire, .monotonic)) |actual| {
                s = actual;
                continue;
            }
            return true;
        }
    }

    fn acquireSlow(self: *LWLock, mode: LWLockMode) void {
        var waiter: Waiter = .{ .mode = mode };
        self.queue_lock.lock();
        // Re-check under the queue lock: the lock may have become free
        // (and the queue empty) since the fast path failed.
        if (self.queue_head == null and self.tryAcquireLocked(mode)) {
            self.queue_lock.unlock();
            return;
        }
        // Enqueue at tail; set waiters_bit so the fast path stops barging.
        if (self.queue_tail) |tail| {
            tail.next = &waiter;
        } else {
            self.queue_head = &waiter;
        }
        self.queue_tail = &waiter;
        _ = self.state.fetchOr(waiters_bit, .monotonic);
        // The holder may have released via the fast path between our
        // tryAcquireLocked re-check and setting waiters_bit; without
        // this grant pass we would sleep on a free lock (lost wakeup).
        self.grantQueuedLocked();
        self.queue_lock.unlock();

        while (waiter.granted.load(.acquire) == 0) {
            futexWait(&waiter.granted, 0);
        }
        // Ownership was transferred to us by the releaser, which already
        // updated the state word on our behalf.
    }

    /// tryAcquire variant used with queue_lock held and an empty queue.
    /// The waiters_bit may still be set from a just-drained queue; clear
    /// it as part of granting.
    fn tryAcquireLocked(self: *LWLock, mode: LWLockMode) bool {
        var s = self.state.load(.monotonic);
        while (true) {
            const base = s & ~waiters_bit;
            const next: u32 = switch (mode) {
                .shared => blk: {
                    if (base & excl_bit != 0) return false;
                    break :blk base + 1;
                },
                .exclusive => blk: {
                    if (base != 0) return false;
                    break :blk excl_bit;
                },
            };
            if (self.state.cmpxchgWeak(s, next, .acquire, .monotonic)) |actual| {
                s = actual;
                continue;
            }
            return true;
        }
    }

    /// LWLockRelease. The caller must hold the lock in `mode`.
    pub fn release(self: *LWLock, mode: LWLockMode) void {
        // Fast path: decrement; if no waiters, done.
        var s = self.state.load(.monotonic);
        while (true) {
            const next: u32 = switch (mode) {
                .shared => blk: {
                    assert(s & shared_mask > 0);
                    break :blk s - 1;
                },
                .exclusive => blk: {
                    assert(s & excl_bit != 0);
                    break :blk s & ~excl_bit;
                },
            };
            if (next & waiters_bit == 0) {
                if (self.state.cmpxchgWeak(s, next, .release, .monotonic)) |actual| {
                    s = actual;
                    continue;
                }
                return;
            }
            // Waiters exist: hand off under the queue lock so the grant
            // decision sees a consistent state+queue pair. Do not publish
            // `next` yet; releaseSlow recomputes from current state.
            break;
        }
        self.releaseSlow(mode);
    }

    fn releaseSlow(self: *LWLock, mode: LWLockMode) void {
        self.queue_lock.lock();
        defer self.queue_lock.unlock();

        var s = self.state.load(.monotonic);
        s = switch (mode) {
            .shared => s - 1,
            .exclusive => s & ~excl_bit,
        };
        // Publish the release (waiters_bit still set, so the fast path
        // cannot barge), then grant queued waiters.
        self.state.store(s, .release);
        self.grantQueuedLocked();
    }

    /// Grant waiters from the head of the queue while grantable: one
    /// exclusive waiter, or a consecutive batch of shared waiters.
    /// Caller holds queue_lock. The state word is published before
    /// any waiter is woken, so a woken holder that releases at once
    /// observes the ownership recorded for it.
    fn grantQueuedLocked(self: *LWLock) void {
        var s = self.state.load(.monotonic);
        var granted_head: ?*Waiter = null;
        var granted_tail: ?*Waiter = null;
        while (self.queue_head) |head| {
            const grantable = switch (head.mode) {
                .shared => s & excl_bit == 0,
                .exclusive => (s & (excl_bit | shared_mask)) == 0,
            };
            if (!grantable) break;
            self.queue_head = head.next;
            if (self.queue_head == null) self.queue_tail = null;
            s = switch (head.mode) {
                .shared => s + 1,
                .exclusive => s | excl_bit,
            };
            head.next = null;
            if (granted_tail) |tail| {
                tail.next = head;
            } else {
                granted_head = head;
            }
            granted_tail = head;
            if (head.mode == .exclusive) break;
        }

        if (self.queue_head == null) s &= ~waiters_bit;
        // Publish the new state BEFORE waking granted waiters: a woken
        // holder may release immediately, and its release must observe
        // the ownership this grant recorded in the state word.
        self.state.store(s, .release);
        var waiter = granted_head;
        while (waiter) |w| {
            const next = w.next;
            w.next = null;
            w.granted.store(1, .release);
            futexWake(&w.granted, 1);
            waiter = next;
        }
    }

    /// Diagnostic: is the lock currently held (by anyone)?
    pub fn isHeld(self: *const LWLock) bool {
        return self.state.load(.monotonic) & (excl_bit | shared_mask) != 0;
    }
};

// ---------------------------------------------------------------------------
// ConditionVariable — PostgreSQL condition_variable.c
// ---------------------------------------------------------------------------

/// PostgreSQL's protocol is prepare-to-sleep / sleep / cancel-sleep, so a
/// waiter can release other locks between deciding to sleep and sleeping
/// without missing a wakeup. The same three steps are provided, plus a
/// mutex-based convenience wait.
pub const ConditionVariable = struct {
    queue_lock: SpinLock = .{},
    queue_head: ?*Waiter = null,
    queue_tail: ?*Waiter = null,

    const Waiter = struct {
        /// Futex word: 0 = waiting, 1 = signaled.
        signaled: std.atomic.Value(u32) = .init(0),
        next: ?*Waiter = null,
    };

    /// Per-waiter sleep state; allocate on the waiting thread's stack.
    pub const SleepState = struct {
        waiter: Waiter = .{},
        prepared: bool = false,
    };

    /// ConditionVariablePrepareToSleep: enqueue before releasing whatever
    /// lock protects the condition.
    pub fn prepareToSleep(self: *ConditionVariable, st: *SleepState) void {
        assert(!st.prepared);
        st.waiter = .{};
        self.queue_lock.lock();
        if (self.queue_tail) |tail| {
            tail.next = &st.waiter;
        } else {
            self.queue_head = &st.waiter;
        }
        self.queue_tail = &st.waiter;
        self.queue_lock.unlock();
        st.prepared = true;
    }

    /// ConditionVariableSleep: block until signaled. Returns true if
    /// signaled, false on spurious wakeup timeout path (unused; kept for
    /// parity with PostgreSQL's bool return). Re-prepare before sleeping
    /// again.
    pub fn sleep(self: *ConditionVariable, st: *SleepState) bool {
        _ = self;
        assert(st.prepared);
        while (st.waiter.signaled.load(.acquire) == 0) {
            futexWait(&st.waiter.signaled, 0);
        }
        st.prepared = false;
        return true;
    }

    /// ConditionVariableCancelSleep: remove from queue if still queued.
    /// Returns true if the waiter was still queued (not signaled).
    pub fn cancelSleep(self: *ConditionVariable, st: *SleepState) bool {
        if (!st.prepared) return false;
        self.queue_lock.lock();
        defer self.queue_lock.unlock();
        var prev: ?*Waiter = null;
        var cur = self.queue_head;
        while (cur) |node| {
            if (node == &st.waiter) {
                if (prev) |p| {
                    p.next = node.next;
                } else {
                    self.queue_head = node.next;
                }
                if (self.queue_tail == node) self.queue_tail = prev;
                st.prepared = false;
                return true;
            }
            prev = node;
            cur = node.next;
        }
        // Already dequeued by a signal; the signal is pending delivery.
        st.prepared = false;
        return false;
    }

    /// ConditionVariableSignal: wake the longest-waiting waiter, if any.
    /// The signal store + futex wake happen under queue_lock: waiter
    /// nodes live on the waiting thread's stack, and once signaled the
    /// waiter may immediately reuse or destroy its SleepState (e.g.
    /// re-prepare in a retry loop), so the signaller must finish
    /// touching the node before any path that could recycle it can
    /// proceed. Re-prepare/cancel both take queue_lock, which orders
    /// them after the wake.
    pub fn signal(self: *ConditionVariable) void {
        self.queue_lock.lock();
        defer self.queue_lock.unlock();
        const head = self.queue_head orelse return;
        self.queue_head = head.next;
        if (self.queue_head == null) self.queue_tail = null;
        head.next = null;
        head.signaled.store(1, .release);
        futexWake(&head.signaled, 1);
    }

    /// ConditionVariableBroadcast: wake all current waiters. The whole
    /// walk runs under queue_lock for the same reason as signal():
    /// unlocking before walking lets woken waiters overwrite their
    /// stack node's `next` (re-prepare) or return and invalidate the
    /// node while the broadcaster is still traversing the chain.
    pub fn broadcast(self: *ConditionVariable) void {
        self.queue_lock.lock();
        defer self.queue_lock.unlock();
        var cur = self.queue_head;
        self.queue_head = null;
        self.queue_tail = null;
        while (cur) |node| {
            const next = node.next;
            node.next = null;
            node.signaled.store(1, .release);
            futexWake(&node.signaled, 1);
            cur = next;
        }
    }

    /// Convenience: wait on `mutex` (a SpinLock used as a short mutex is
    /// NOT suitable — the mutex is released while sleeping, so it must be
    /// a real mutex; use LWLock exclusive or Mutex via the
    /// generic form below).
    pub fn wait(self: *ConditionVariable, mutex: *Mutex) void {
        var st: SleepState = .{};
        self.prepareToSleep(&st);
        mutex.unlock();
        _ = self.sleep(&st);
        mutex.lock();
    }
};

// ---------------------------------------------------------------------------
// Latch — PostgreSQL latch.c (eventfd + poll form)
// ---------------------------------------------------------------------------

pub const WaitEvents = struct {
    latch_set: bool = false,
    socket_readable: bool = false,
    timeout: bool = false,
};

pub const Latch = struct {
    is_set: std.atomic.Value(bool) = .init(false),
    event_fd: std.posix.fd_t = -1,

    pub fn init() !Latch {
        const rc = linux.eventfd(0, linux.EFD.NONBLOCK | linux.EFD.CLOEXEC);
        switch (linux.errno(rc)) {
            .SUCCESS => {},
            else => return error.EventFdFailed,
        }
        return .{ .event_fd = @intCast(rc) };
    }

    pub fn deinit(self: *Latch) void {
        if (self.event_fd >= 0) {
            _ = linux.close(self.event_fd);
            self.event_fd = -1;
        }
    }

    /// SetLatch: callable from any thread.
    pub fn set(self: *Latch) void {
        if (!self.is_set.swap(true, .release)) {
            const one: u64 = 1;
            _ = linux.write(self.event_fd, @ptrCast(&one), 8);
        }
    }

    /// ResetLatch: called by the owning backend before waiting.
    pub fn reset(self: *Latch) void {
        self.is_set.store(false, .release);
        var buf: u64 = undefined;
        _ = linux.read(self.event_fd, @ptrCast(&buf), 8);
    }

    /// WaitLatch / WaitLatchOrSocket. `timeout_ms` < 0 waits forever.
    /// `socket_fd` < 0 waits on the latch only. Returns which events
    /// fired; the caller re-checks its real condition and calls reset()
    /// before waiting again, exactly as in PostgreSQL.
    pub fn wait(self: *Latch, timeout_ms: i32, socket_fd: std.posix.fd_t) WaitEvents {
        if (self.is_set.load(.acquire)) return .{ .latch_set = true };

        var fds: [2]std.posix.pollfd = .{
            .{ .fd = self.event_fd, .events = linux.POLL.IN, .revents = 0 },
            .{ .fd = socket_fd, .events = linux.POLL.IN, .revents = 0 },
        };
        const nfds: usize = if (socket_fd >= 0) 2 else 1;
        const ready = std.posix.poll(fds[0..nfds], timeout_ms) catch 0;

        var ev: WaitEvents = .{};
        if (self.is_set.load(.acquire) or (fds[0].revents & linux.POLL.IN) != 0)
            ev.latch_set = true;
        if (socket_fd >= 0 and (fds[1].revents & (linux.POLL.IN | linux.POLL.HUP | linux.POLL.ERR)) != 0)
            ev.socket_readable = true;
        if (ready == 0 and !ev.latch_set and !ev.socket_readable)
            ev.timeout = true;
        return ev;
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "spinlock mutual exclusion under contention" {
    var lock: SpinLock = .{};
    var counter: u64 = 0;
    const worker = struct {
        fn run(l: *SpinLock, c: *u64) void {
            for (0..50_000) |_| {
                l.lock();
                c.* += 1;
                l.unlock();
            }
        }
    }.run;
    var threads: [8]std.Thread = undefined;
    for (&threads) |*t| t.* = try std.Thread.spawn(.{}, worker, .{ &lock, &counter });
    for (threads) |t| t.join();
    try testing.expectEqual(@as(u64, 400_000), counter);
}

test "lwlock shared/exclusive basics and tryAcquire" {
    var lock = LWLock.init(.main, "test");
    try testing.expect(lock.tryAcquire(.shared));
    try testing.expect(lock.tryAcquire(.shared));
    try testing.expect(!lock.tryAcquire(.exclusive));
    lock.release(.shared);
    try testing.expect(!lock.tryAcquire(.exclusive));
    lock.release(.shared);
    try testing.expect(lock.tryAcquire(.exclusive));
    try testing.expect(!lock.tryAcquire(.shared));
    try testing.expect(!lock.tryAcquire(.exclusive));
    lock.release(.exclusive);
    try testing.expect(!lock.isHeld());
}

test "lwlock contention: writers exclude readers and each other" {
    var lock = LWLock.init(.main, "contention");
    var value: u64 = 0;
    var active_writers = std.atomic.Value(u32).init(0);
    var active_readers = std.atomic.Value(u32).init(0);
    var violations = std.atomic.Value(u32).init(0);

    const Ctx = struct {
        lock: *LWLock,
        value: *u64,
        writers: *std.atomic.Value(u32),
        readers: *std.atomic.Value(u32),
        violations: *std.atomic.Value(u32),
    };
    const writer = struct {
        fn run(ctx: Ctx) void {
            for (0..2_000) |_| {
                ctx.lock.acquire(.exclusive);
                if (ctx.writers.fetchAdd(1, .monotonic) != 0)
                    _ = ctx.violations.fetchAdd(1, .monotonic);
                if (ctx.readers.load(.monotonic) != 0)
                    _ = ctx.violations.fetchAdd(1, .monotonic);
                ctx.value.* += 1;
                _ = ctx.writers.fetchSub(1, .monotonic);
                ctx.lock.release(.exclusive);
            }
        }
    }.run;
    const reader = struct {
        fn run(ctx: Ctx) void {
            for (0..2_000) |_| {
                ctx.lock.acquire(.shared);
                _ = ctx.readers.fetchAdd(1, .monotonic);
                if (ctx.writers.load(.monotonic) != 0)
                    _ = ctx.violations.fetchAdd(1, .monotonic);
                _ = ctx.value.*;
                _ = ctx.readers.fetchSub(1, .monotonic);
                ctx.lock.release(.shared);
            }
        }
    }.run;

    const ctx: Ctx = .{
        .lock = &lock,
        .value = &value,
        .writers = &active_writers,
        .readers = &active_readers,
        .violations = &violations,
    };
    var threads: [8]std.Thread = undefined;
    for (0..4) |i| threads[i] = try std.Thread.spawn(.{}, writer, .{ctx});
    for (4..8) |i| threads[i] = try std.Thread.spawn(.{}, reader, .{ctx});
    for (threads) |t| t.join();
    try testing.expectEqual(@as(u64, 8_000), value);
    try testing.expectEqual(@as(u32, 0), violations.load(.monotonic));
}

test "lwlock FIFO fairness: queued writer is not starved by readers" {
    var lock = LWLock.init(.main, "fairness");
    lock.acquire(.exclusive);
    var order = std.atomic.Value(u32).init(0);
    var writer_order = std.atomic.Value(u32).init(0);
    var reader_order = std.atomic.Value(u32).init(0);

    const Ctx = struct {
        lock: *LWLock,
        order: *std.atomic.Value(u32),
        slot: *std.atomic.Value(u32),
    };
    const writer = struct {
        fn run(ctx: Ctx) void {
            ctx.lock.acquire(.exclusive);
            ctx.slot.store(ctx.order.fetchAdd(1, .monotonic) + 1, .monotonic);
            ctx.lock.release(.exclusive);
        }
    }.run;
    const reader = struct {
        fn run(ctx: Ctx) void {
            ctx.lock.acquire(.shared);
            ctx.slot.store(ctx.order.fetchAdd(1, .monotonic) + 1, .monotonic);
            ctx.lock.release(.shared);
        }
    }.run;

    // Writer queues first, reader second; writer must be granted first
    // even though a shared grant would also be possible after release.
    const wt = try std.Thread.spawn(.{}, writer, .{Ctx{ .lock = &lock, .order = &order, .slot = &writer_order }});
    sleepMs(50);
    const rt = try std.Thread.spawn(.{}, reader, .{Ctx{ .lock = &lock, .order = &order, .slot = &reader_order }});
    sleepMs(50);
    lock.release(.exclusive);
    wt.join();
    rt.join();
    try testing.expectEqual(@as(u32, 1), writer_order.load(.monotonic));
    try testing.expectEqual(@as(u32, 2), reader_order.load(.monotonic));
}

test "condition variable signal and broadcast" {
    var cv: ConditionVariable = .{};
    var mutex: Mutex = .{};
    var ready: u32 = 0;

    const Ctx = struct {
        cv: *ConditionVariable,
        mutex: *Mutex,
        ready: *u32,
    };
    const waiter = struct {
        fn run(ctx: Ctx) void {
            ctx.mutex.lock();
            while (ctx.ready.* == 0) ctx.cv.wait(ctx.mutex);
            ctx.ready.* -= 1;
            ctx.mutex.unlock();
        }
    }.run;
    const ctx: Ctx = .{ .cv = &cv, .mutex = &mutex, .ready = &ready };
    var threads: [4]std.Thread = undefined;
    for (&threads) |*t| t.* = try std.Thread.spawn(.{}, waiter, .{ctx});
    sleepMs(50);
    mutex.lock();
    ready = 4;
    mutex.unlock();
    cv.broadcast();
    for (threads) |t| t.join();
    try testing.expectEqual(@as(u32, 0), ready);
}

test "condition variable prepare/sleep/cancel" {
    var cv: ConditionVariable = .{};
    var st: ConditionVariable.SleepState = .{};
    cv.prepareToSleep(&st);
    try testing.expect(cv.cancelSleep(&st)); // was queued
    cv.prepareToSleep(&st);
    cv.signal(); // dequeues + signals
    try testing.expect(cv.sleep(&st)); // returns immediately
}

test "latch set/wait/reset and timeout" {
    var latch = try Latch.init();
    defer latch.deinit();

    // Timeout with nothing set.
    var ev = latch.wait(30, -1);
    try testing.expect(ev.timeout and !ev.latch_set);

    // Set from another thread wakes the wait.
    const setter = struct {
        fn run(l: *Latch) void {
            sleepMs(30);
            l.set();
        }
    }.run;
    const t = try std.Thread.spawn(.{}, setter, .{&latch});
    ev = latch.wait(5_000, -1);
    t.join();
    try testing.expect(ev.latch_set and !ev.timeout);

    // Still set until reset; then timeout again.
    ev = latch.wait(0, -1);
    try testing.expect(ev.latch_set);
    latch.reset();
    ev = latch.wait(30, -1);
    try testing.expect(ev.timeout);
}

test "latch wait with socket readable" {
    var latch = try Latch.init();
    defer latch.deinit();
    var fds: [2]std.posix.fd_t = undefined;
    try testing.expectEqual(@as(usize, 0), linux.pipe(&fds));
    defer _ = linux.close(fds[0]);
    defer _ = linux.close(fds[1]);

    const ev0 = latch.wait(30, fds[0]);
    try testing.expect(ev0.timeout and !ev0.socket_readable);

    _ = linux.write(fds[1], "x", 1);
    const ev1 = latch.wait(5_000, fds[0]);
    try testing.expect(ev1.socket_readable and !ev1.latch_set);
}
