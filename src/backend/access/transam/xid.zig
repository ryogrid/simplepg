//! Transaction IDs, XID assignment, and the proc array / snapshot
//! computation for simplepg.
//!
//! Port of the roles of PostgreSQL's `src/include/access/transam.h`
//! (TransactionId, FullTransactionId, modulo-2^32 comparisons),
//! `src/backend/access/transam/varsup.c` (GetNewTransactionId, wraparound
//! limits), and `src/backend/storage/ipc/procarray.c` (PGPROC registry,
//! GetSnapshotData) per design/03-transactions-and-mvcc.md sections 1-2.
//!
//! Threaded adaptation: the proc array is a fixed array of backend slots
//! (bounded by max_connections, as in PostgreSQL); each backend thread
//! owns one slot. `ProcArrayLock` and `XidGenLock` are futex LWLocks from
//! storage/lmgr/lwlock.zig. A backend's xmin horizon, once set by its
//! first snapshot, is held until transaction end (ProcArrayEndTransaction
//! equivalent), exactly as in PostgreSQL.
//!
//! Constants verified against PostgreSQL REL_19_0 transam.h:
//! Invalid=0, Bootstrap=1, Frozen=2, FirstNormal=3, Max=0xFFFFFFFF;
//! FullTransactionId is a u64 with epoch in the high 32 bits.
//!
//! Self-contained apart from lwlock.zig. Run `zig test xid.zig`.

const std = @import("std");
const lwlock = @import("../../storage/lmgr/lwlock.zig");
const assert = std.debug.assert;

// ---------------------------------------------------------------------------
// TransactionId basics (transam.h)
// ---------------------------------------------------------------------------

pub const TransactionId = u32;

pub const InvalidTransactionId: TransactionId = 0;
pub const BootstrapTransactionId: TransactionId = 1;
pub const FrozenTransactionId: TransactionId = 2;
pub const FirstNormalTransactionId: TransactionId = 3;
pub const MaxTransactionId: TransactionId = 0xFFFF_FFFF;

pub fn transactionIdIsValid(xid: TransactionId) bool {
    return xid != InvalidTransactionId;
}

pub fn transactionIdIsNormal(xid: TransactionId) bool {
    return xid >= FirstNormalTransactionId;
}

/// TransactionIdPrecedes: modulo-2^32 comparison. If either ID is a
/// permanent (special) XID, plain unsigned comparison; if both are
/// normal, signed-difference comparison. Verbatim port.
pub fn transactionIdPrecedes(id1: TransactionId, id2: TransactionId) bool {
    if (!transactionIdIsNormal(id1) or !transactionIdIsNormal(id2))
        return id1 < id2;
    const diff: i32 = @bitCast(id1 -% id2);
    return diff < 0;
}

pub fn transactionIdPrecedesOrEquals(id1: TransactionId, id2: TransactionId) bool {
    if (!transactionIdIsNormal(id1) or !transactionIdIsNormal(id2))
        return id1 <= id2;
    const diff: i32 = @bitCast(id1 -% id2);
    return diff <= 0;
}

pub fn transactionIdFollows(id1: TransactionId, id2: TransactionId) bool {
    return transactionIdPrecedes(id2, id1);
}

pub fn transactionIdFollowsOrEquals(id1: TransactionId, id2: TransactionId) bool {
    return transactionIdPrecedesOrEquals(id2, id1);
}

/// TransactionIdAdvance: increment, skipping special values on wrap.
pub fn transactionIdAdvance(xid: TransactionId) TransactionId {
    var next = xid +% 1;
    if (next < FirstNormalTransactionId) next = FirstNormalTransactionId;
    return next;
}

// ---------------------------------------------------------------------------
// FullTransactionId: 64-bit epoch+XID (transam.h)
// ---------------------------------------------------------------------------

pub const FullTransactionId = struct {
    value: u64,

    pub fn fromEpochAndXid(ep: u32, x: TransactionId) FullTransactionId {
        return .{ .value = (@as(u64, ep) << 32) | x };
    }
    pub fn epoch(self: FullTransactionId) u32 {
        return @intCast(self.value >> 32);
    }
    pub fn xid(self: FullTransactionId) TransactionId {
        return @truncate(self.value);
    }
    pub fn isValid(self: FullTransactionId) bool {
        return transactionIdIsValid(self.xid());
    }
    pub fn isNormal(self: FullTransactionId) bool {
        return self.value >= FirstNormalFullTransactionId.value;
    }
    pub fn precedes(a: FullTransactionId, b: FullTransactionId) bool {
        return a.value < b.value;
    }
    pub fn precedesOrEquals(a: FullTransactionId, b: FullTransactionId) bool {
        return a.value <= b.value;
    }
    pub fn follows(a: FullTransactionId, b: FullTransactionId) bool {
        return a.value > b.value;
    }
    pub fn followsOrEquals(a: FullTransactionId, b: FullTransactionId) bool {
        return a.value >= b.value;
    }
    pub fn eql(a: FullTransactionId, b: FullTransactionId) bool {
        return a.value == b.value;
    }
    /// FullTransactionIdAdvance: increment the 64-bit value, skipping
    /// epochs whose low half would be a special XID.
    pub fn advance(self: FullTransactionId) FullTransactionId {
        var next = FullTransactionId{ .value = self.value + 1 };
        while (next.xid() < FirstNormalTransactionId)
            next.value += 1;
        return next;
    }
};

pub const InvalidFullTransactionId = FullTransactionId.fromEpochAndXid(0, InvalidTransactionId);
pub const FirstNormalFullTransactionId = FullTransactionId.fromEpochAndXid(0, FirstNormalTransactionId);

// ---------------------------------------------------------------------------
// XID assignment (varsup.c GetNewTransactionId, simplified)
// ---------------------------------------------------------------------------

pub const XidError = error{
    /// nextXid reached the wraparound stop limit: "database is not
    /// accepting commands to avoid wraparound data loss".
    WraparoundStopLimit,
};

/// Shared XID generator. PostgreSQL keeps nextXid in ShmemVariableCache
/// under XidGenLock; here it is an atomic full XID plus an LWLock for
/// the assignment critical section (publish into proc slot + CLOG
/// extension must be atomic w.r.t. snapshot computation).
pub const XidGen = struct {
    next_full_xid: std.atomic.Value(u64),
    lock: lwlock.LWLock = lwlock.LWLock.init(.xact, "XidGenLock"),
    /// Oldest XID still needed (datfrozenxid horizon), for wraparound
    /// limits. Updated by vacuum/checkpoint machinery.
    oldest_xid: std.atomic.Value(u32) = .init(FirstNormalTransactionId),

    pub fn init(start: FullTransactionId) XidGen {
        return .{ .next_full_xid = .init(start.value) };
    }

    pub fn peekNextXid(self: *const XidGen) TransactionId {
        return @truncate(self.next_full_xid.load(.acquire));
    }

    pub fn peekNextFullXid(self: *const XidGen) FullTransactionId {
        return .{ .value = self.next_full_xid.load(.acquire) };
    }

    /// Wraparound limits, following varsup.c: the stop limit is
    /// oldestXid + 2^31 - 1M (roughly); warn limit 10M before that.
    /// Returned as plain XIDs compared with modulo arithmetic.
    pub fn xidStopLimit(self: *const XidGen) TransactionId {
        const oldest = self.oldest_xid.load(.acquire);
        return oldest +% (1 << 31) -% 1_000_000;
    }
    pub fn xidWarnLimit(self: *const XidGen) TransactionId {
        return self.xidStopLimit() -% 10_000_000;
    }

    /// Allocate the next XID. Caller must publish it into its proc slot
    /// and extend CLOG; `on_assign` runs inside XidGenLock so snapshots
    /// never see an assigned-but-unpublished XID. The callback receives
    /// the assigned full XID and may fail (e.g. CLOG extension I/O);
    /// on failure the XID is still consumed, as in PostgreSQL.
    pub fn assign(
        self: *XidGen,
        ctx: ?*anyopaque,
        on_assign: ?*const fn (ctx: ?*anyopaque, xid: FullTransactionId) anyerror!void,
    ) !FullTransactionId {
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);

        const cur = FullTransactionId{ .value = self.next_full_xid.load(.monotonic) };
        if (transactionIdFollowsOrEquals(cur.xid(), self.xidStopLimit()) and
            transactionIdPrecedes(cur.xid(), self.oldest_xid.load(.monotonic)))
        {
            return XidError.WraparoundStopLimit;
        }
        const next = cur.advance();
        self.next_full_xid.store(next.value, .release);
        if (on_assign) |cb| try cb(ctx, cur);
        return cur;
    }
};

// ---------------------------------------------------------------------------
// Proc array and snapshots (procarray.c GetSnapshotData)
// ---------------------------------------------------------------------------

/// One backend slot (PGPROC analogue). Written by the owning backend
/// thread; read by snapshot computation under ProcArrayLock.
pub const Proc = struct {
    in_use: bool = false,
    /// This backend's current transaction XID, or Invalid if none
    /// assigned yet (lazy assignment, design/03 section 1).
    xid: TransactionId = InvalidTransactionId,
    /// xmin horizon pinned by the first snapshot of the transaction;
    /// Invalid until then. Held until transaction end.
    xmin: TransactionId = InvalidTransactionId,
    /// Database OID the backend is connected to (0 = none/internal).
    database_id: u32 = 0,
    /// Backend ID (slot index + 1), for BackendKeyData/cancel routing.
    backend_id: u32 = 0,
};

pub const Snapshot = struct {
    xmin: TransactionId,
    xmax: TransactionId,
    /// In-progress XIDs in [xmin, xmax), sorted ascending in modulo
    /// order relative to xmin. Owned by the caller.
    xip: []TransactionId,
    curcid: u32 = 0,

    pub fn deinit(self: *Snapshot, alloc: std.mem.Allocator) void {
        alloc.free(self.xip);
    }

    pub fn xidInProgress(self: *const Snapshot, xid: TransactionId) bool {
        if (transactionIdFollowsOrEquals(xid, self.xmax)) return false;
        if (transactionIdPrecedes(xid, self.xmin)) return false;
        for (self.xip) |x| {
            if (x == xid) return true;
        }
        return false;
    }
};

pub const ProcArray = struct {
    procs: []Proc,
    lock: lwlock.LWLock = lwlock.LWLock.init(.proc_array, "ProcArrayLock"),
    alloc: std.mem.Allocator,

    pub fn init(alloc: std.mem.Allocator, max_backends: usize) !ProcArray {
        const procs = try alloc.alloc(Proc, max_backends);
        for (procs, 0..) |*p, i| p.* = .{ .backend_id = @intCast(i + 1) };
        return .{ .procs = procs, .alloc = alloc };
    }

    pub fn deinit(self: *ProcArray) void {
        self.alloc.free(self.procs);
    }

    /// Claim a slot for a new backend thread. Returns slot index.
    pub fn registerBackend(self: *ProcArray, database_id: u32) ?usize {
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        for (self.procs, 0..) |*p, i| {
            if (!p.in_use) {
                p.in_use = true;
                p.xid = InvalidTransactionId;
                p.xmin = InvalidTransactionId;
                p.database_id = database_id;
                return i;
            }
        }
        return null;
    }

    pub fn unregisterBackend(self: *ProcArray, slot: usize) void {
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        const p = &self.procs[slot];
        p.in_use = false;
        p.xid = InvalidTransactionId;
        p.xmin = InvalidTransactionId;
        p.database_id = 0;
    }

    /// Publish the backend's assigned XID (called from XidGen.assign's
    /// callback, i.e. under XidGenLock; takes ProcArrayLock exclusive
    /// briefly, matching PostgreSQL's lock ordering XidGen -> ProcArray).
    pub fn setXid(self: *ProcArray, slot: usize, xid: TransactionId) void {
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        self.procs[slot].xid = xid;
    }

    /// ProcArrayEndTransaction: clear xid and xmin horizon.
    pub fn endTransaction(self: *ProcArray, slot: usize) void {
        self.lock.acquire(.exclusive);
        defer self.lock.release(.exclusive);
        self.procs[slot].xid = InvalidTransactionId;
        self.procs[slot].xmin = InvalidTransactionId;
    }

    /// GetSnapshotData: under ProcArrayLock shared, collect running
    /// XIDs, xmin = oldest running XID (or nextXid if none),
    /// xmax = nextXid. Also pins the caller's xmin horizon if unset.
    /// `my_slot` may be null for internal callers.
    pub fn getSnapshotData(
        self: *ProcArray,
        alloc: std.mem.Allocator,
        xid_gen: *const XidGen,
        my_slot: ?usize,
    ) !Snapshot {
        self.lock.acquire(.shared);
        defer self.lock.release(.shared);

        const xmax = xid_gen.peekNextXid();
        var xmin = xmax;
        var xip: std.ArrayList(TransactionId) = .empty;
        errdefer xip.deinit(alloc);

        for (self.procs) |p| {
            if (!p.in_use) continue;
            const xid = p.xid;
            if (!transactionIdIsNormal(xid)) continue;
            // A running XID is always < nextXid in modulo terms; one
            // that is not is a stale read racing assignment — skip it,
            // PostgreSQL relies on the same ordering argument.
            if (transactionIdFollowsOrEquals(xid, xmax)) continue;
            try xip.append(alloc, xid);
            if (transactionIdPrecedes(xid, xmin)) xmin = xid;
        }

        // Sort xip in modulo order starting at xmin.
        const items = xip.items;
        std.mem.sort(TransactionId, items, xmin, struct {
            fn lt(base: TransactionId, a: TransactionId, b: TransactionId) bool {
                return (a -% base) < (b -% base);
            }
        }.lt);

        if (my_slot) |slot| {
            // Pin horizon for the rest of the transaction. Slot fields
            // are written by the owning thread; snapshot computation
            // only reads others' slots under the shared lock, and the
            // owner writing its own xmin here matches PostgreSQL
            // (MyProc->xmin set in GetSnapshotData).
            if (!transactionIdIsValid(self.procs[slot].xmin))
                self.procs[slot].xmin = xmin;
        }

        return .{
            .xmin = xmin,
            .xmax = xmax,
            .xip = try xip.toOwnedSlice(alloc),
        };
    }

    /// Global oldest xmin horizon for vacuum/pruning: minimum over
    /// running XIDs and pinned xmin horizons. Returns nextXid when
    /// nothing is running.
    pub fn oldestXmin(self: *ProcArray, xid_gen: *const XidGen) TransactionId {
        self.lock.acquire(.shared);
        defer self.lock.release(.shared);
        var oldest = xid_gen.peekNextXid();
        for (self.procs) |p| {
            if (!p.in_use) continue;
            if (transactionIdIsNormal(p.xid) and transactionIdPrecedes(p.xid, oldest))
                oldest = p.xid;
            if (transactionIdIsNormal(p.xmin) and transactionIdPrecedes(p.xmin, oldest))
                oldest = p.xmin;
        }
        return oldest;
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "special XID constants" {
    try testing.expectEqual(@as(TransactionId, 0), InvalidTransactionId);
    try testing.expectEqual(@as(TransactionId, 1), BootstrapTransactionId);
    try testing.expectEqual(@as(TransactionId, 2), FrozenTransactionId);
    try testing.expectEqual(@as(TransactionId, 3), FirstNormalTransactionId);
    try testing.expect(!transactionIdIsNormal(FrozenTransactionId));
    try testing.expect(transactionIdIsNormal(FirstNormalTransactionId));
}

test "modulo comparison without wrap" {
    try testing.expect(transactionIdPrecedes(10, 20));
    try testing.expect(!transactionIdPrecedes(20, 10));
    try testing.expect(transactionIdPrecedesOrEquals(10, 10));
    try testing.expect(transactionIdFollows(20, 10));
    try testing.expect(transactionIdFollowsOrEquals(10, 10));
    // Special XIDs compare as plain unsigned.
    try testing.expect(transactionIdPrecedes(BootstrapTransactionId, 100));
    try testing.expect(transactionIdPrecedes(FrozenTransactionId, FirstNormalTransactionId));
}

test "modulo comparison across wraparound" {
    const near_max: TransactionId = 0xFFFF_FFF0;
    const wrapped: TransactionId = 100;
    // near_max was assigned before wrapped (wrap in between).
    try testing.expect(transactionIdPrecedes(near_max, wrapped));
    try testing.expect(transactionIdFollows(wrapped, near_max));
    try testing.expect(!transactionIdPrecedes(wrapped, near_max));
    // Half the space away is the ambiguity boundary; signed diff decides.
    try testing.expect(transactionIdPrecedes(100, 100 + (1 << 31) - 1));
    try testing.expect(transactionIdFollows(100, 100 + (1 << 31) + 1));
}

test "advance skips special XIDs" {
    try testing.expectEqual(@as(TransactionId, 11), transactionIdAdvance(10));
    try testing.expectEqual(FirstNormalTransactionId, transactionIdAdvance(MaxTransactionId));
}

test "FullTransactionId epoch handling" {
    const a = FullTransactionId.fromEpochAndXid(1, 100);
    const b = FullTransactionId.fromEpochAndXid(0, MaxTransactionId);
    try testing.expect(a.follows(b));
    try testing.expectEqual(@as(u32, 1), a.epoch());
    try testing.expectEqual(@as(TransactionId, 100), a.xid());
    const wrapped = FullTransactionId.fromEpochAndXid(0, MaxTransactionId).advance();
    try testing.expectEqual(@as(u32, 1), wrapped.epoch());
    try testing.expectEqual(FirstNormalTransactionId, wrapped.xid());
    try testing.expect(!InvalidFullTransactionId.isValid());
    try testing.expect(FirstNormalFullTransactionId.isNormal());
}

test "XidGen assignment sequence" {
    var gen = XidGen.init(FirstNormalFullTransactionId);
    const a = try gen.assign(null, null);
    const b = try gen.assign(null, null);
    try testing.expectEqual(FirstNormalTransactionId, a.xid());
    try testing.expectEqual(FirstNormalTransactionId + 1, b.xid());
    try testing.expectEqual(FirstNormalTransactionId + 2, gen.peekNextXid());
}

test "snapshot computation with fake proc array" {
    const alloc = testing.allocator;
    var gen = XidGen.init(FullTransactionId.fromEpochAndXid(0, 1000));
    var pa = try ProcArray.init(alloc, 8);
    defer pa.deinit();

    const s1 = pa.registerBackend(16384).?;
    const s2 = pa.registerBackend(16384).?;
    const s3 = pa.registerBackend(16384).?;

    // No running XIDs: xmin == xmax == nextXid, empty xip.
    var snap = try pa.getSnapshotData(alloc, &gen, s1);
    try testing.expectEqual(@as(TransactionId, 1000), snap.xmin);
    try testing.expectEqual(@as(TransactionId, 1000), snap.xmax);
    try testing.expectEqual(@as(usize, 0), snap.xip.len);
    snap.deinit(alloc);
    pa.endTransaction(s1);

    // Two running transactions.
    pa.setXid(s1, 990);
    pa.setXid(s2, 995);
    // s3 has no XID yet (lazy assignment).
    snap = try pa.getSnapshotData(alloc, &gen, s3);
    defer snap.deinit(alloc);
    try testing.expectEqual(@as(TransactionId, 990), snap.xmin);
    try testing.expectEqual(@as(TransactionId, 1000), snap.xmax);
    try testing.expectEqualSlices(TransactionId, &.{ 990, 995 }, snap.xip);
    try testing.expect(snap.xidInProgress(995));
    try testing.expect(!snap.xidInProgress(991)); // committed before snapshot
    try testing.expect(!snap.xidInProgress(1000)); // >= xmax
    // Caller's horizon pinned.
    try testing.expectEqual(@as(TransactionId, 990), pa.procs[s3].xmin);
    try testing.expectEqual(@as(TransactionId, 990), pa.oldestXmin(&gen));

    // After s1 ends, oldest horizon is s3's pinned xmin.
    pa.endTransaction(s1);
    try testing.expectEqual(@as(TransactionId, 990), pa.oldestXmin(&gen));
    pa.endTransaction(s2);
    pa.endTransaction(s3);
    try testing.expectEqual(@as(TransactionId, 1000), pa.oldestXmin(&gen));
}

test "snapshot across XID wraparound" {
    const alloc = testing.allocator;
    var gen = XidGen.init(FullTransactionId.fromEpochAndXid(1, 50));
    var pa = try ProcArray.init(alloc, 4);
    defer pa.deinit();
    const s1 = pa.registerBackend(1).?;
    const s2 = pa.registerBackend(1).?;
    pa.setXid(s1, 0xFFFF_FFF0); // assigned before wrap
    pa.setXid(s2, 40); // assigned after wrap
    var snap = try pa.getSnapshotData(alloc, &gen, null);
    defer snap.deinit(alloc);
    try testing.expectEqual(@as(TransactionId, 0xFFFF_FFF0), snap.xmin);
    try testing.expectEqual(@as(TransactionId, 50), snap.xmax);
    try testing.expectEqualSlices(TransactionId, &.{ 0xFFFF_FFF0, 40 }, snap.xip);
    try testing.expect(snap.xidInProgress(40));
    try testing.expect(!snap.xidInProgress(45));
}
