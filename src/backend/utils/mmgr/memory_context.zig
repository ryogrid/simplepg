//! Memory contexts: hierarchical arenas, ported from PostgreSQL
//! `src/backend/utils/mmgr/mcxt.c` + `aset.c` (see design/01-architecture.md
//! section 5.1).
//!
//! PostgreSQL's model is kept: a tree of contexts, bulk reset/delete at
//! transaction and statement boundaries, and error recovery by resetting a
//! context rather than freeing individual allocations. The implementation is
//! a `std.heap.ArenaAllocator` per context over a backing allocator.
//!
//! Threading rules (design/01 section 4.1): context trees are per-backend,
//! i.e. per-thread. `TopMemoryContext`, `CurrentMemoryContext` and the other
//! standard context pointers below are `threadlocal`; each backend thread
//! builds its own tree with `initThreadContexts` at session start. A plain
//! `MemoryContext` is NOT thread-safe and must only be touched by its owning
//! thread. Long-lived shared structures (buffer pool, lock tables) are
//! allocated once from a shared backing allocator and never freed; they do
//! not belong to any backend's tree. The one exception is
//! `LockedMemoryContext`, a mutex-guarded context for the rare shared,
//! resettable allocation domain; prefer not to need it.
//!
//! Allocation failure is an error, not a panic: every allocating entry point
//! returns `error.OutOfMemory`, which the error module maps to
//! `ERROR: out of memory` (SQLSTATE 53200), as PostgreSQL does.

const std = @import("std");
const Allocator = std.mem.Allocator;
const assert = std.debug.assert;

pub const MemoryContext = struct {
    /// Context name, for logging/debugging (PostgreSQL: `MemoryContext.name`).
    /// Borrowed; must outlive the context (string literals in practice).
    name: []const u8,
    parent: ?*MemoryContext,
    first_child: ?*MemoryContext = null,
    next_sibling: ?*MemoryContext = null,
    prev_sibling: ?*MemoryContext = null,
    /// The arena holding this context's allocations.
    arena: std.heap.ArenaAllocator,
    /// Allocator the context struct itself (and callback list) came from.
    /// For a child this is the parent's backing allocator, NOT the parent's
    /// arena: resetting a parent must not invalidate child structs before
    /// they are reset/deleted (children are always processed first).
    backing: Allocator,
    reset_callbacks: std.ArrayListUnmanaged(ResetCallback) = .empty,
    /// True once deleted; guards against use-after-delete in debug builds.
    deleted: bool = false,

    pub const ResetCallback = struct {
        func: *const fn (arg: ?*anyopaque) void,
        arg: ?*anyopaque = null,
    };

    /// Create a root context (PostgreSQL: `AllocSetContextCreate` with a NULL
    /// parent, e.g. TopMemoryContext). The struct is allocated from
    /// `backing`; the arena also draws from `backing`.
    pub fn createRoot(backing: Allocator, name: []const u8) Allocator.Error!*MemoryContext {
        const self = try backing.create(MemoryContext);
        self.* = .{
            .name = name,
            .parent = null,
            .arena = std.heap.ArenaAllocator.init(backing),
            .backing = backing,
        };
        return self;
    }

    /// Create a child context (PostgreSQL: `AllocSetContextCreate`).
    /// Deleting or resetting the parent deletes/resets children first.
    pub fn createChild(self: *MemoryContext, name: []const u8) Allocator.Error!*MemoryContext {
        assert(!self.deleted);
        const child = try MemoryContext.createRoot(self.backing, name);
        child.parent = self;
        // Link at head of child list, as mcxt.c does.
        child.next_sibling = self.first_child;
        if (self.first_child) |old| old.prev_sibling = child;
        self.first_child = child;
        return child;
    }

    /// The Zig allocator for this context. Allocations are freed in bulk by
    /// `reset`/`delete`; individual `free` is accepted but only reclaims the
    /// most recent allocation (arena semantics), mirroring pfree tolerance.
    pub fn allocator(self: *MemoryContext) Allocator {
        assert(!self.deleted);
        return self.arena.allocator();
    }

    /// Register a callback invoked on reset and on delete, before the
    /// context's memory is released (PostgreSQL:
    /// `MemoryContextRegisterResetCallback`). Callbacks run in registration
    /// order. The callback list itself lives outside the arena, so it
    /// survives resets; callbacks stay registered across resets, as in
    /// PostgreSQL.
    pub fn registerResetCallback(self: *MemoryContext, cb: ResetCallback) Allocator.Error!void {
        assert(!self.deleted);
        try self.reset_callbacks.append(self.backing, cb);
    }

    /// Reset the context: run reset callbacks, reset children (recursively,
    /// keeping the child contexts themselves), then release this context's
    /// allocations (PostgreSQL: `MemoryContextReset`). The context remains
    /// usable. All pointers into the context are invalid afterwards.
    pub fn reset(self: *MemoryContext) void {
        assert(!self.deleted);
        self.runResetCallbacks();
        var child = self.first_child;
        while (child) |c| : (child = c.next_sibling) c.reset();
        _ = self.arena.reset(.free_all);
    }

    /// Delete the context and all its children (PostgreSQL:
    /// `MemoryContextDelete`). Runs reset callbacks, unlinks from the
    /// parent, frees the arena and the context struct. The pointer is
    /// invalid afterwards. Deleting TopMemoryContext is allowed only at
    /// thread shutdown.
    pub fn delete(self: *MemoryContext) void {
        assert(!self.deleted);
        self.runResetCallbacks();
        // Delete children first; each unlinks itself from our child list.
        while (self.first_child) |child| child.delete();
        // Unlink from parent.
        if (self.prev_sibling) |prev| {
            prev.next_sibling = self.next_sibling;
        } else if (self.parent) |parent| {
            parent.first_child = self.next_sibling;
        }
        if (self.next_sibling) |next| next.prev_sibling = self.prev_sibling;
        self.deleted = true;
        self.arena.deinit();
        self.reset_callbacks.deinit(self.backing);
        const backing = self.backing;
        backing.destroy(self);
    }

    fn runResetCallbacks(self: *MemoryContext) void {
        for (self.reset_callbacks.items) |cb| cb.func(cb.arg);
    }

    // -- palloc-family convenience wrappers (PostgreSQL names kept) --------

    /// `palloc`: allocate `size` bytes, uninitialized.
    pub fn palloc(self: *MemoryContext, size: usize) Allocator.Error![]u8 {
        return self.allocator().alloc(u8, size);
    }

    /// `palloc0`: allocate `size` zeroed bytes.
    pub fn palloc0(self: *MemoryContext, size: usize) Allocator.Error![]u8 {
        const buf = try self.palloc(size);
        @memset(buf, 0);
        return buf;
    }

    /// Allocate one `T`, uninitialized.
    pub fn pallocObject(self: *MemoryContext, comptime T: type) Allocator.Error!*T {
        return self.allocator().create(T);
    }

    /// Allocate one zero-initialized `T` (PostgreSQL: `palloc0_object`).
    pub fn palloc0Object(self: *MemoryContext, comptime T: type) Allocator.Error!*T {
        const obj = try self.pallocObject(T);
        obj.* = std.mem.zeroes(T);
        return obj;
    }

    /// Allocate an array of `n` `T`, uninitialized.
    pub fn pallocArray(self: *MemoryContext, comptime T: type, n: usize) Allocator.Error![]T {
        return self.allocator().alloc(T, n);
    }

    /// `pfree`: individual free. Arena semantics: only the most recent
    /// allocation is actually reclaimed; anything else is a no-op and is
    /// reclaimed at reset/delete. Safe to call with any slice from this
    /// context.
    pub fn pfree(self: *MemoryContext, buf: []u8) void {
        self.allocator().free(buf);
    }

    /// `repalloc`: resize an allocation. May move; old pointer invalid.
    pub fn repalloc(self: *MemoryContext, buf: []u8, new_size: usize) Allocator.Error![]u8 {
        return self.allocator().realloc(buf, new_size);
    }

    /// `pstrdup`: duplicate a string into this context.
    pub fn pstrdup(self: *MemoryContext, s: []const u8) Allocator.Error![]u8 {
        return self.allocator().dupe(u8, s);
    }

    /// `pstrndup`: duplicate at most `n` bytes of `s`.
    pub fn pstrndup(self: *MemoryContext, s: []const u8, n: usize) Allocator.Error![]u8 {
        return self.allocator().dupe(u8, s[0..@min(n, s.len)]);
    }

    /// `psprintf`: formatted string in this context.
    pub fn psprintf(self: *MemoryContext, comptime fmt: []const u8, args: anytype) Allocator.Error![]u8 {
        return std.fmt.allocPrint(self.allocator(), fmt, args);
    }
};

// ---------------------------------------------------------------------------
// Standard per-thread context tree (PostgreSQL globals of the same names).
// ---------------------------------------------------------------------------

pub threadlocal var TopMemoryContext: ?*MemoryContext = null;
pub threadlocal var ErrorContext: ?*MemoryContext = null;
pub threadlocal var MessageContext: ?*MemoryContext = null;
pub threadlocal var CacheMemoryContext: ?*MemoryContext = null;
pub threadlocal var TopTransactionContext: ?*MemoryContext = null;
pub threadlocal var CurTransactionContext: ?*MemoryContext = null;
pub threadlocal var CurrentMemoryContext: ?*MemoryContext = null;

/// Build this thread's standard context tree (PostgreSQL:
/// `MemoryContextInit` + the early `PostgresMain` context creation).
/// `backing` should be a process-wide allocator (e.g. `std.heap.smp_allocator`
/// or the C allocator); it must outlive the thread. Call once per backend
/// thread before anything allocates; `deinitThreadContexts` at thread exit.
pub fn initThreadContexts(backing: Allocator) Allocator.Error!void {
    assert(TopMemoryContext == null);
    const top = try MemoryContext.createRoot(backing, "TopMemoryContext");
    TopMemoryContext = top;
    CurrentMemoryContext = top;
    errdefer deinitThreadContexts();
    ErrorContext = try top.createChild("ErrorContext");
    MessageContext = try top.createChild("MessageContext");
    CacheMemoryContext = try top.createChild("CacheMemoryContext");
    TopTransactionContext = try top.createChild("TopTransactionContext");
    CurTransactionContext = TopTransactionContext;
}

/// Tear down this thread's context tree (backend thread exit).
pub fn deinitThreadContexts() void {
    if (TopMemoryContext) |top| top.delete();
    TopMemoryContext = null;
    ErrorContext = null;
    MessageContext = null;
    CacheMemoryContext = null;
    TopTransactionContext = null;
    CurTransactionContext = null;
    CurrentMemoryContext = null;
}

/// `MemoryContextSwitchTo`: set the current context, return the previous one.
/// Callers restore with `defer _ = MemoryContextSwitchTo(old);` — the Zig
/// spelling of PostgreSQL's switch/switch-back idiom.
pub fn MemoryContextSwitchTo(ctx: *MemoryContext) *MemoryContext {
    const old = CurrentMemoryContext orelse ctx;
    CurrentMemoryContext = ctx;
    return old;
}

/// The current context; asserts the thread tree was initialized.
pub fn currentContext() *MemoryContext {
    return CurrentMemoryContext orelse
        @panic("CurrentMemoryContext is null: initThreadContexts not called");
}

// Current-context palloc family, for code ported closely from C where
// threading an allocator through would obscure the port (design/01 §5.1).
// New Zig-idiomatic code should take an Allocator or *MemoryContext.

pub fn palloc(size: usize) Allocator.Error![]u8 {
    return currentContext().palloc(size);
}

pub fn palloc0(size: usize) Allocator.Error![]u8 {
    return currentContext().palloc0(size);
}

pub fn pfree(buf: []u8) void {
    currentContext().pfree(buf);
}

pub fn repalloc(buf: []u8, new_size: usize) Allocator.Error![]u8 {
    return currentContext().repalloc(buf, new_size);
}

pub fn pstrdup(s: []const u8) Allocator.Error![]u8 {
    return currentContext().pstrdup(s);
}

pub fn psprintf(comptime fmt: []const u8, args: anytype) Allocator.Error![]u8 {
    return currentContext().psprintf(fmt, args);
}

// ---------------------------------------------------------------------------
// Shared context (the exception, not the rule)
// ---------------------------------------------------------------------------

/// A mutex-guarded memory context for shared, resettable allocations.
/// Allocations and resets are serialized; pointers handed out are only valid
/// until the next reset, so holders must synchronize externally beyond that.
/// PostgreSQL has no direct equivalent (shared memory is never reset);
/// prefer allocating shared structures once from a backing allocator.
/// Minimal futex mutex (Zig 0.17 std has no blocking mutex outside std.Io).
/// The sync module (storage/lmgr) will own the general-purpose version;
/// this local copy keeps the module self-contained.
const FutexMutex = struct {
    state: std.atomic.Value(u32) = .init(0), // 0 free, 1 held, 2 held+waiters

    fn lock(self: *FutexMutex) void {
        if (self.state.cmpxchgStrong(0, 1, .acquire, .monotonic) == null) return;
        while (true) {
            if (self.state.swap(2, .acquire) == 0) return;
            _ = std.os.linux.futex_4arg(&self.state.raw, .{ .cmd = .WAIT, .private = true }, 2, null);
        }
    }

    fn unlock(self: *FutexMutex) void {
        if (self.state.swap(0, .release) == 2) {
            _ = std.os.linux.futex_3arg(&self.state.raw, .{ .cmd = .WAKE, .private = true }, 1);
        }
    }
};

pub const LockedMemoryContext = struct {
    mutex: FutexMutex = .{},
    ctx: *MemoryContext,

    pub fn init(backing: Allocator, name: []const u8) Allocator.Error!LockedMemoryContext {
        return .{ .ctx = try MemoryContext.createRoot(backing, name) };
    }

    pub fn deinit(self: *LockedMemoryContext) void {
        self.mutex.lock();
        defer self.mutex.unlock();
        self.ctx.delete();
    }

    pub fn palloc(self: *LockedMemoryContext, size: usize) Allocator.Error![]u8 {
        self.mutex.lock();
        defer self.mutex.unlock();
        return self.ctx.palloc(size);
    }

    pub fn pstrdup(self: *LockedMemoryContext, s: []const u8) Allocator.Error![]u8 {
        self.mutex.lock();
        defer self.mutex.unlock();
        return self.ctx.pstrdup(s);
    }

    pub fn reset(self: *LockedMemoryContext) void {
        self.mutex.lock();
        defer self.mutex.unlock();
        self.ctx.reset();
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "context tree: alloc, child, reset, delete" {
    const top = try MemoryContext.createRoot(testing.allocator, "Top");
    defer top.delete();

    const buf = try top.palloc(64);
    @memset(buf, 0xAB);
    try testing.expectEqual(@as(u8, 0xAB), buf[63]);

    const child = try top.createChild("Child");
    const s = try child.pstrdup("hello");
    try testing.expectEqualStrings("hello", s);

    const obj = try child.palloc0Object(struct { a: u32, b: u64 });
    try testing.expectEqual(@as(u32, 0), obj.a);

    // Reset parent: children survive as contexts, allocations released.
    top.reset();
    const s2 = try child.psprintf("x={d}", .{42});
    try testing.expectEqualStrings("x=42", s2);

    // Delete child explicitly; parent child list updated.
    child.delete();
    try testing.expect(top.first_child == null);
}

test "reset callbacks run on reset and delete, in order" {
    const Counter = struct {
        var order: [4]u32 = undefined;
        var n: usize = 0;
        fn cb(arg: ?*anyopaque) void {
            const v: *u32 = @ptrCast(@alignCast(arg.?));
            order[n] = v.*;
            n += 1;
        }
    };
    Counter.n = 0;
    var one: u32 = 1;
    var two: u32 = 2;

    const top = try MemoryContext.createRoot(testing.allocator, "Top");
    try top.registerResetCallback(.{ .func = Counter.cb, .arg = &one });
    try top.registerResetCallback(.{ .func = Counter.cb, .arg = &two });
    top.reset();
    try testing.expectEqualSlices(u32, &.{ 1, 2 }, Counter.order[0..Counter.n]);
    top.delete(); // callbacks run again
    try testing.expectEqualSlices(u32, &.{ 1, 2, 1, 2 }, Counter.order[0..Counter.n]);
}

test "thread contexts and current-context palloc" {
    try initThreadContexts(testing.allocator);
    defer deinitThreadContexts();

    try testing.expect(TopMemoryContext != null);
    try testing.expect(CurrentMemoryContext == TopMemoryContext);

    const old = MemoryContextSwitchTo(MessageContext.?);
    defer _ = MemoryContextSwitchTo(old);
    const s = try pstrdup("in MessageContext");
    try testing.expectEqualStrings("in MessageContext", s);
    const z = try palloc0(16);
    try testing.expectEqual(@as(u8, 0), z[15]);
    const grown = try repalloc(try palloc(4), 128);
    try testing.expectEqual(@as(usize, 128), grown.len);
    pfree(grown); // arena: no-op or reclaim, must not crash

    // Resetting MessageContext is the per-message cleanup boundary.
    MessageContext.?.reset();
}

test "locked shared context" {
    var shared = try LockedMemoryContext.init(testing.allocator, "Shared");
    defer shared.deinit();
    const s = try shared.pstrdup("shared string");
    try testing.expectEqualStrings("shared string", s);
    shared.reset();
    const buf = try shared.palloc(8);
    try testing.expectEqual(@as(usize, 8), buf.len);
}

test "allocation failure is error.OutOfMemory" {
    var failing = std.testing.FailingAllocator.init(testing.allocator, .{ .fail_index = 0 });
    try testing.expectError(
        error.OutOfMemory,
        MemoryContext.createRoot(failing.allocator(), "Top"),
    );
}
