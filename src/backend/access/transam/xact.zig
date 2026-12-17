//! Transaction manager (design/03): per-backend transaction state
//! machine, lazy XID assignment, READ COMMITTED statement snapshots,
//! commit/abort sequences, and the row-lock wait queue with deadlock
//! detection.
//!
//! Port of the roles of src/backend/access/transam/xact.c +
//! varsup.c + storage/ipc/procarray.c (snapshot part), reduced to
//! simplepg scope: one isolation level (READ COMMITTED, fresh snapshot
//! per statement), no subtransactions/savepoints (SAVEPOINT raises
//! 0A000), no two-phase commit, no multixact.
//!
//! This module also owns `Shared`, the cluster-wide state every
//! backend thread shares (the shared-memory analogue, design/01 §3):
//! storage manager, buffer pool, WAL writer, CLOG, heap AM handle,
//! XID generator, proc array, invalidation queue, OID counter and the
//! waits-for graph. `catalog/catalog_access.zig` opens a cluster
//! (`Shared.init`, which runs crash recovery first) and binds
//! per-backend `Database` sessions to it; `commands/ddl.zig` executes
//! DDL against a session.
//!
//! Statement protocol expected from the dispatcher (tcop):
//!
//!     try backend.statementBegin();      // implicit txn if idle
//!     ... execute (snapshot via backend.getSnapshot(),
//!         XID via backend.ensureXid() on first write) ...
//!     try backend.statementEnd();        // cid++, implicit commit
//!   on error:
//!     try backend.statementError();      // implicit rollback, or
//!                                        // explicit block -> aborted
//!
//! BEGIN/COMMIT/ROLLBACK statements call begin()/commit()/rollback()
//! directly instead of the statement protocol above.
//!
//! Commit ordering (design/03 §6, xact.c RecordTransactionCommit):
//! WAL commit record -> flush if synchronous_commit (forced when the
//! record carries pending relation deletes) -> CLOG committed ->
//! proc-array clear -> wake XID waiters -> send invalidations ->
//! unlink pending-delete files. Abort mirrors it with the abort
//! record carrying pending-create locators for redo-time unlink.

const std = @import("std");
const linux = std.os.linux;
const Allocator = std.mem.Allocator;

const xid_mod = @import("xid.zig");
const clog_mod = @import("clog.zig");
const xlog = @import("xlog.zig");
const xact_record = @import("xact_record.zig");
const control = @import("control.zig");
const redo = @import("redo.zig");
const heapam = @import("../heap/heapam.zig");
const bufmgr = @import("../../storage/buffer/bufmgr.zig");
const smgr_mod = @import("../../storage/smgr/smgr.zig");
const lwlock = @import("../../storage/lmgr/lwlock.zig");
const relcache = @import("../../utils/cache/relcache.zig");
const elog = @import("../../utils/error/elog.zig");

pub const TransactionId = xid_mod.TransactionId;
pub const InvalidTransactionId = xid_mod.InvalidTransactionId;
pub const Snapshot = xid_mod.Snapshot;
pub const Oid = u32;

/// PostgreSQL TimestampTz: microseconds since 2000-01-01 00:00:00 UTC.
pub fn nowTimestampTz() i64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.REALTIME, &ts);
    const unix_us = ts.sec * 1_000_000 + @divTrunc(ts.nsec, 1000);
    // 2000-01-01 00:00:00 UTC = 946684800 unix seconds.
    return unix_us - 946_684_800 * 1_000_000;
}

fn monotonicMs() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @intCast(ts.sec * 1000 + @divTrunc(ts.nsec, 1_000_000));
}

fn futexWaitTimeout(word: *const std.atomic.Value(u32), expected: u32, timeout_ms: u64) void {
    const ts = linux.timespec{
        .sec = @intCast(timeout_ms / 1000),
        .nsec = @intCast((timeout_ms % 1000) * 1_000_000),
    };
    _ = linux.futex_4arg(@ptrCast(word), .{ .cmd = .WAIT, .private = true }, expected, &ts);
}
fn futexWakeAll(word: *const std.atomic.Value(u32)) void {
    _ = linux.futex_3arg(@ptrCast(word), .{ .cmd = .WAKE, .private = true }, std.math.maxInt(u32));
}

// ---------------------------------------------------------------------------
// Shared cluster state
// ---------------------------------------------------------------------------

pub const ClusterOptions = struct {
    data_dir: []const u8,
    nbuffers: u32 = 256,
    max_backends: usize = 100,
    /// WAL segment size; null = xlog_seg_size from pg_control.
    wal_seg_size: ?u64 = null,
    fsync_enabled: bool = true,
    /// Cluster default for synchronous_commit (per-backend override
    /// on Backend.sync_commit).
    synchronous_commit: bool = true,
    deadlock_timeout_ms: u64 = 1000,
    /// Run crash recovery (redo.recover) before opening. Disable only
    /// when the caller already recovered this data directory in this
    /// process lifetime.
    run_recovery: bool = true,
};

pub const Shared = struct {
    alloc: Allocator,
    data_dir: []u8,
    control: control.ControlFileData,
    smgr: smgr_mod.StorageManager,
    pool: bufmgr.BufferPool,
    wal: *xlog.WalWriter,
    clog: clog_mod.Clog,
    heap: heapam.Heap,
    xid_gen: xid_mod.XidGen,
    proc_array: xid_mod.ProcArray,
    inval: relcache.SharedInvalidationQueue,
    synchronous_commit: bool,
    deadlock_timeout_ms: u64,

    /// OID counter (varsup.c ShmemVariableCache.nextOid). Allocation
    /// itself lives in catalog_access.allocateOid, which WAL-logs
    /// XLOG_NEXTOID under oid_lock.
    oid_lock: lwlock.Mutex = .{},
    next_oid: Oid,

    /// Waits-for graph for row-lock waits (deadlock.c reduced):
    /// wait_edges[slot] = XID that backend slot waits for, or Invalid.
    /// wait_gen is bumped (and futex-woken) at every transaction end.
    wait_lock: lwlock.Mutex = .{},
    wait_edges: []TransactionId,
    wait_gen: std.atomic.Value(u32) = .init(0),

    /// Open a cluster: run crash recovery, then build the shared
    /// structures seeded from the recovery result (next XID/OID, WAL
    /// insert position). The data directory must already exist
    /// (bootstrap.initdb via the --initdb storage backend in main).
    pub fn init(alloc: Allocator, options: ClusterOptions) !*Shared {
        const self = try alloc.create(Shared);
        errdefer alloc.destroy(self);

        var next_xid = xid_mod.FirstNormalFullTransactionId;
        var next_oid: Oid = 16384; // FirstNormalObjectId
        var writer_start: ?xlog.XLogRecPtr = null;
        var writer_prev: xlog.XLogRecPtr = xlog.InvalidXLogRecPtr;
        var ctl: control.ControlFileData = undefined;
        if (options.run_recovery) {
            const result = try redo.recover(alloc, .{
                .data_dir = options.data_dir,
                .seg_size = options.wal_seg_size,
            });
            ctl = result.control;
            next_xid = .{ .value = result.next_xid.value };
            next_oid = result.next_oid;
            writer_start = result.writer_start_lsn;
            writer_prev = result.writer_prev_record_lsn;
        } else {
            ctl = try control.readControlFile(options.data_dir);
            next_xid = .{ .value = ctl.check_point_copy.next_xid.value };
            next_oid = ctl.check_point_copy.next_oid;
        }
        if (next_oid < 16384) next_oid = 16384;
        const seg_size = options.wal_seg_size orelse ctl.xlog_seg_size;

        self.alloc = alloc;
        self.data_dir = try alloc.dupe(u8, options.data_dir);
        errdefer alloc.free(self.data_dir);
        self.control = ctl;
        self.synchronous_commit = options.synchronous_commit;
        self.deadlock_timeout_ms = options.deadlock_timeout_ms;
        self.next_oid = next_oid;
        self.oid_lock = .{};
        self.wait_lock = .{};
        self.wait_gen = .init(0);

        self.smgr = try smgr_mod.StorageManager.init(alloc, options.data_dir, .{
            .fsync_enabled = options.fsync_enabled,
        });
        errdefer self.smgr.deinit();
        self.pool = try bufmgr.BufferPool.init(alloc, &self.smgr, options.nbuffers);
        errdefer self.pool.deinit();

        const wal_dir = try std.fmt.allocPrint(alloc, "{s}/pg_wal", .{options.data_dir});
        defer alloc.free(wal_dir);
        self.wal = try xlog.WalWriter.init(alloc, .{
            .wal_dir = wal_dir,
            .seg_size = seg_size,
            .timeline = ctl.check_point_copy.this_timeline_id,
            .system_identifier = ctl.system_identifier,
            .start_lsn = writer_start,
            .prev_record_lsn = writer_prev,
        });
        errdefer self.wal.deinit();
        // Buffer flush must not write a page ahead of its WAL (WAL
        // rule); bufmgr consults this hook before flushing dirty pages.
        self.pool.setWalFlushHook(.{
            .ctx = self.wal,
            .flush_fn = struct {
                fn flush(ctx: *anyopaque, lsn: u64) anyerror!void {
                    const wal: *xlog.WalWriter = @ptrCast(@alignCast(ctx));
                    try wal.flush(lsn);
                }
            }.flush,
        });

        const clog_dir = try std.fmt.allocPrint(alloc, "{s}/pg_xact", .{options.data_dir});
        defer alloc.free(clog_dir);
        self.clog = try clog_mod.Clog.init(alloc, clog_dir, .{
            .ctx = self,
            .emit_zero_page = emitClogZeroPage,
            .emit_truncate = emitClogTruncate,
        });
        errdefer self.clog.deinit();
        if (next_xid.xid() > xid_mod.FirstNormalTransactionId) {
            self.clog.latest_page = clog_mod.transactionIdToPage(next_xid.xid() - 1);
            try self.clog.extend(next_xid.xid() - 1);
        }

        self.heap = .{
            .alloc = alloc,
            .pool = &self.pool,
            .wal = self.wal,
            .clog = &self.clog,
            .redo_lsn = .init(ctl.check_point_copy.redo),
            .full_page_writes = ctl.check_point_copy.full_page_writes,
        };
        self.xid_gen = xid_mod.XidGen.init(next_xid);
        self.xid_gen.oldest_xid.store(ctl.check_point_copy.oldest_xid, .release);
        self.proc_array = try xid_mod.ProcArray.init(alloc, options.max_backends);
        errdefer self.proc_array.deinit();
        self.inval = relcache.SharedInvalidationQueue.init(alloc);
        errdefer self.inval.deinit();
        self.wait_edges = try alloc.alloc(TransactionId, options.max_backends);
        @memset(self.wait_edges, InvalidTransactionId);
        return self;
    }

    pub fn deinit(self: *Shared) void {
        const alloc = self.alloc;
        alloc.free(self.wait_edges);
        self.inval.deinit();
        self.proc_array.deinit();
        self.clog.deinit();
        self.wal.deinit();
        self.pool.deinit();
        self.smgr.deinit();
        alloc.free(self.data_dir);
        alloc.destroy(self);
    }

    /// Insert one WAL record with main data only; returns end LSN.
    pub fn walInsertMain(self: *Shared, rmid: xlog.RmgrId, info: u8, xid: TransactionId, payload: []const u8) !xlog.XLogRecPtr {
        var builder = xlog.RecordBuilder.init(self.alloc, rmid, info);
        defer builder.deinit();
        builder.xid = xid;
        try builder.registerData(payload);
        return self.wal.insert(&builder);
    }

    fn emitClogZeroPage(ctx: ?*anyopaque, pageno: i64) anyerror!void {
        const self: *Shared = @ptrCast(@alignCast(ctx.?));
        var payload: [8]u8 = undefined;
        std.mem.writeInt(i64, &payload, pageno, .little);
        _ = try self.walInsertMain(.clog, clog_mod.CLOG_ZEROPAGE, InvalidTransactionId, &payload);
    }
    fn emitClogTruncate(ctx: ?*anyopaque, rec: clog_mod.XlClogTruncate) anyerror!void {
        const self: *Shared = @ptrCast(@alignCast(ctx.?));
        _ = try self.walInsertMain(.clog, clog_mod.CLOG_TRUNCATE, InvalidTransactionId, std.mem.asBytes(&rec));
    }

    /// Refresh the heap pruning horizon from the proc array.
    pub fn refreshOldestXmin(self: *Shared) void {
        self.heap.oldest_xmin.store(self.proc_array.oldestXmin(&self.xid_gen), .release);
    }

    fn wakeXactWaiters(self: *Shared) void {
        _ = self.wait_gen.fetchAdd(1, .release);
        futexWakeAll(&self.wait_gen);
    }
};

// ---------------------------------------------------------------------------
// Per-backend transaction state
// ---------------------------------------------------------------------------

pub const TxnState = enum {
    idle, // TBLOCK_DEFAULT
    in_block, // TBLOCK_INPROGRESS (explicit or implicit)
    aborted, // TBLOCK_ABORT: error inside explicit block
};

pub const BeginResult = enum { started, already_in_block };
pub const CommitResult = enum { committed, rolled_back, no_transaction };

const PendingInval = struct { db_oid: Oid, rel_oid: Oid };

pub const Backend = struct {
    shared: *Shared,
    alloc: Allocator,
    slot: usize,
    db_oid: Oid,
    state: TxnState = .idle,
    /// True when the current block is a single-statement implicit
    /// transaction (autocommit) rather than BEGIN..COMMIT.
    implicit: bool = false,
    xid: TransactionId = InvalidTransactionId,
    cid: u32 = 0,
    /// Statement snapshot; taken lazily by getSnapshot(), dropped at
    /// statementEnd()/transaction end (READ COMMITTED).
    snapshot: ?Snapshot = null,
    /// synchronous_commit override; null = cluster default. The
    /// dispatcher sets this from the session GUC.
    sync_commit: ?bool = null,
    /// Relation files to unlink at commit (DROP/TRUNCATE old files).
    pending_deletes: std.ArrayList(smgr_mod.RelFileLocator) = .empty,
    /// Relation files created by this transaction; unlinked at abort.
    pending_creates: std.ArrayList(smgr_mod.RelFileLocator) = .empty,
    /// Relcache invalidations to broadcast at transaction end.
    pending_invals: std.ArrayList(PendingInval) = .empty,

    pub fn init(shared: *Shared, alloc: Allocator, db_oid: Oid) !Backend {
        const slot = shared.proc_array.registerBackend(db_oid) orelse
            return elog.ereportError(.too_many_connections, "sorry, too many clients already", .{});
        return .{ .shared = shared, .alloc = alloc, .slot = slot, .db_oid = db_oid };
    }

    pub fn deinit(self: *Backend) void {
        if (self.state != .idle) self.rollback() catch {};
        self.clearSnapshot();
        self.pending_deletes.deinit(self.alloc);
        self.pending_creates.deinit(self.alloc);
        self.pending_invals.deinit(self.alloc);
        self.shared.proc_array.unregisterBackend(self.slot);
    }

    /// ReadyForQuery transaction-status byte ('I'/'T'/'E').
    pub fn statusByte(self: *const Backend) u8 {
        return switch (self.state) {
            .idle => 'I',
            .in_block => 'T',
            .aborted => 'E',
        };
    }

    pub fn inExplicitBlock(self: *const Backend) bool {
        return self.state != .idle and !self.implicit;
    }

    // -- BEGIN / COMMIT / ROLLBACK -------------------------------------

    /// BEGIN. Only READ COMMITTED exists; another isolation level is
    /// a hard error (design/03 open question 6, honest-error choice).
    pub fn begin(self: *Backend, isolation_level: ?[]const u8) !BeginResult {
        if (isolation_level) |level| {
            if (!std.ascii.eqlIgnoreCase(level, "read committed"))
                return elog.ereportError(.feature_not_supported, "isolation level \"{s}\" is not supported", .{level});
        }
        switch (self.state) {
            .in_block, .aborted => {
                try elog.elog(.WARNING, "there is already a transaction in progress", .{});
                return .already_in_block;
            },
            .idle => {
                self.state = .in_block;
                self.implicit = false;
                self.cid = 0;
                return .started;
            },
        }
    }

    /// COMMIT/END. In aborted state this rolls back (PostgreSQL
    /// semantics); with no transaction it warns (25P01).
    pub fn commit(self: *Backend) !CommitResult {
        switch (self.state) {
            .idle => {
                try elog.elog(.WARNING, "there is no transaction in progress", .{});
                return .no_transaction;
            },
            .aborted => {
                try self.abortInternal();
                return .rolled_back;
            },
            .in_block => {
                try self.commitInternal();
                return .committed;
            },
        }
    }

    pub fn rollback(self: *Backend) !void {
        switch (self.state) {
            .idle => try elog.elog(.WARNING, "there is no transaction in progress", .{}),
            .in_block, .aborted => try self.abortInternal(),
        }
    }

    /// SAVEPOINT / RELEASE / ROLLBACK TO: no subtransactions.
    pub fn savepoint(self: *Backend) !void {
        _ = self;
        return elog.ereportError(.feature_not_supported, "savepoints are not supported", .{});
    }

    // -- Statement protocol ---------------------------------------------

    /// Start one statement: begin an implicit transaction if idle;
    /// error 25P02 in aborted state (except COMMIT/ROLLBACK, which
    /// the dispatcher routes to commit()/rollback() directly).
    pub fn statementBegin(self: *Backend) !void {
        switch (self.state) {
            .idle => {
                self.state = .in_block;
                self.implicit = true;
                self.cid = 0;
            },
            .in_block => {},
            .aborted => return elog.ereportError(
                .in_failed_sql_transaction,
                "current transaction is aborted, commands ignored until end of transaction block",
                .{},
            ),
        }
    }

    /// Successful statement end: command counter increment, drop the
    /// statement snapshot, commit if implicit.
    pub fn statementEnd(self: *Backend) !void {
        self.commandCounterIncrement();
        self.clearSnapshot();
        if (self.implicit and self.state == .in_block) try self.commitInternal();
    }

    /// Statement raised an error: implicit transaction rolls back;
    /// explicit block enters aborted state.
    pub fn statementError(self: *Backend) !void {
        self.clearSnapshot();
        if (self.state == .idle) return;
        if (self.implicit) {
            try self.abortInternal();
        } else {
            self.state = .aborted;
        }
    }

    pub fn commandCounterIncrement(self: *Backend) void {
        self.cid += 1;
        if (self.snapshot) |*snap| snap.curcid = self.cid;
    }

    fn clearSnapshot(self: *Backend) void {
        if (self.snapshot) |*snap| {
            snap.deinit(self.alloc);
            self.snapshot = null;
        }
    }

    // -- XID and snapshot ------------------------------------------------

    /// GetCurrentTransactionId: assign lazily on first write/row lock.
    /// Assignment publishes into the proc slot and extends CLOG under
    /// XidGenLock; crossing a CLOG page boundary WAL-logs
    /// XLOG_XACT_ASSIGNMENT (design/03 §1).
    pub fn ensureXid(self: *Backend) !TransactionId {
        if (self.xid != InvalidTransactionId) return self.xid;
        std.debug.assert(self.state == .in_block);
        const Ctx = struct {
            backend: *Backend,
            fn onAssign(ctx: ?*anyopaque, full: xid_mod.FullTransactionId) anyerror!void {
                const b: *Backend = @ptrCast(@alignCast(ctx.?));
                const shared = b.shared;
                shared.proc_array.setXid(b.slot, full.xid());
                try shared.clog.extend(full.xid());
                if (full.xid() % clog_mod.CLOG_XACTS_PER_PAGE == 0) {
                    var rec = try xact_record.encodeAssignment(shared.alloc, full.xid(), &.{});
                    defer rec.deinit(shared.alloc);
                    _ = try shared.walInsertMain(.xact, rec.info, full.xid(), rec.payload);
                }
            }
        };
        const full = self.shared.xid_gen.assign(self, Ctx.onAssign) catch |err| switch (err) {
            error.WraparoundStopLimit => return elog.ereportError(
                .object_not_in_prerequisite_state,
                "database is not accepting commands to avoid wraparound data loss",
                .{},
            ),
            else => return err,
        };
        self.xid = full.xid();
        self.shared.refreshOldestXmin();
        return self.xid;
    }

    /// GetTransactionSnapshot (READ COMMITTED): a fresh snapshot per
    /// statement, cached until statementEnd. Read-only statements do
    /// not consume an XID; the proc slot xmin horizon is pinned by
    /// getSnapshotData until transaction end (design/03 §2.2).
    pub fn getSnapshot(self: *Backend) !*const Snapshot {
        if (self.snapshot == null) {
            var snap = try self.shared.proc_array.getSnapshotData(
                self.alloc,
                &self.shared.xid_gen,
                self.slot,
            );
            snap.curcid = self.cid;
            self.snapshot = snap;
            self.shared.refreshOldestXmin();
        }
        return &self.snapshot.?;
    }

    pub fn txnCtx(self: *const Backend) heapam.TxnCtx {
        return .{ .xid = self.xid, .cid = self.cid };
    }

    // -- Pending file / invalidation registration (DDL) ------------------

    pub fn registerPendingDelete(self: *Backend, loc: smgr_mod.RelFileLocator) !void {
        try self.pending_deletes.append(self.alloc, loc);
    }
    pub fn registerPendingCreate(self: *Backend, loc: smgr_mod.RelFileLocator) !void {
        try self.pending_creates.append(self.alloc, loc);
    }
    /// Queue a relcache invalidation for broadcast at transaction end
    /// (db_oid 0 = shared catalog, all databases).
    pub fn registerInvalidation(self: *Backend, db_oid: Oid, rel_oid: Oid) !void {
        try self.pending_invals.append(self.alloc, .{ .db_oid = db_oid, .rel_oid = rel_oid });
    }

    // -- Commit / abort internals ----------------------------------------

    fn syncCommitWanted(self: *const Backend) bool {
        return self.sync_commit orelse self.shared.synchronous_commit;
    }

    fn commitInternal(self: *Backend) !void {
        const shared = self.shared;
        self.clearSnapshot();
        if (self.xid != InvalidTransactionId) {
            // Encode pending deletes + invalidations into the commit
            // record so redo can unlink files (xact.c).
            const rels = try self.alloc.alloc(xact_record.RelFileLocator, self.pending_deletes.items.len);
            defer self.alloc.free(rels);
            for (self.pending_deletes.items, rels) |loc, *out|
                out.* = .{ .spc_oid = loc.spc_oid, .db_oid = loc.db_oid, .rel_number = loc.rel_oid };
            const invals = try self.alloc.alloc(xact_record.SharedInvalidationMessage, self.pending_invals.items.len);
            defer self.alloc.free(invals);
            for (self.pending_invals.items, invals) |inv, *out|
                out.* = .{ .id = 1, .a = inv.db_oid, .b = inv.rel_oid }; // SHAREDINVALRELCACHE_ID
            const force_sync = rels.len > 0;
            var rec = try xact_record.encodeCommit(self.alloc, &.{
                .xact_time = nowTimestampTz(),
                .db_info = .{ .db_id = self.db_oid, .ts_id = smgr_mod.DEFAULTTABLESPACE_OID },
                .relfilelocators = rels,
                .invals = invals,
                .force_sync_commit = force_sync,
            });
            defer rec.deinit(self.alloc);
            const end_lsn = try shared.walInsertMain(.xact, rec.info, self.xid, rec.payload);
            if (self.syncCommitWanted() or force_sync) try shared.wal.flush(end_lsn);
            try shared.clog.setTreeStatus(self.xid, &.{}, .committed, end_lsn);
        }
        self.finishTransaction();
        // Pending deletes: unlink after the commit record is durable
        // (forced sync above when the list is non-empty).
        for (self.pending_deletes.items) |loc| {
            _ = shared.pool.dropBuffers(loc, null) catch 0;
            shared.smgr.unlinkAll(loc) catch {};
        }
        self.resetAfterEnd();
    }

    fn abortInternal(self: *Backend) !void {
        const shared = self.shared;
        self.clearSnapshot();
        if (self.xid != InvalidTransactionId) {
            const rels = try self.alloc.alloc(xact_record.RelFileLocator, self.pending_creates.items.len);
            defer self.alloc.free(rels);
            for (self.pending_creates.items, rels) |loc, *out|
                out.* = .{ .spc_oid = loc.spc_oid, .db_oid = loc.db_oid, .rel_number = loc.rel_oid };
            var rec = try xact_record.encodeAbort(self.alloc, &.{
                .xact_time = nowTimestampTz(),
                .db_info = .{ .db_id = self.db_oid, .ts_id = smgr_mod.DEFAULTTABLESPACE_OID },
                .relfilelocators = rels,
            });
            defer rec.deinit(self.alloc);
            const end_lsn = try shared.walInsertMain(.xact, rec.info, self.xid, rec.payload);
            try shared.clog.setTreeStatus(self.xid, &.{}, .aborted, end_lsn);
        }
        self.finishTransaction();
        // Files created by the aborted transaction go away; files it
        // meant to delete stay.
        for (self.pending_creates.items) |loc| {
            _ = shared.pool.dropBuffers(loc, null) catch 0;
            shared.smgr.unlinkAll(loc) catch {};
        }
        self.resetAfterEnd();
    }

    /// Proc-array clear + waiter wakeup + invalidation broadcast.
    /// Runs after CLOG is marked, before file unlinks (design/03 §6).
    fn finishTransaction(self: *Backend) void {
        const shared = self.shared;
        shared.proc_array.endTransaction(self.slot);
        shared.wait_lock.lock();
        shared.wait_edges[self.slot] = InvalidTransactionId;
        shared.wait_lock.unlock();
        shared.wakeXactWaiters();
        for (self.pending_invals.items) |inv|
            _ = shared.inval.send(inv.db_oid, inv.rel_oid, .relation) catch {};
        shared.refreshOldestXmin();
    }

    fn resetAfterEnd(self: *Backend) void {
        self.state = .idle;
        self.implicit = false;
        self.xid = InvalidTransactionId;
        self.cid = 0;
        self.pending_deletes.clearRetainingCapacity();
        self.pending_creates.clearRetainingCapacity();
        self.pending_invals.clearRetainingCapacity();
    }

    // -- Row-lock wait (XactLockTableWait) + deadlock detection ----------

    /// Wait until `xid` commits or aborts. The executor calls this on
    /// TM_BeingModified, then re-fetches and retries (EvalPlanQual).
    /// Waits on the shared generation futex (woken at every
    /// transaction end) in deadlock_timeout slices; after the first
    /// timeout — and on every wake — the waits-for graph is checked
    /// for a cycle through this backend, raising 40P01 for the
    /// waiter that closes the cycle (deadlock.c reduced, design/03
    /// §5.3). Exactly one participant is chosen as victim (highest
    /// proc slot in the cycle, deterministic) so the others proceed
    /// once it aborts.
    pub fn waitForXact(self: *Backend, xid: TransactionId) !void {
        if (xid == InvalidTransactionId or xid == self.xid) return;
        const shared = self.shared;
        const start_ms = monotonicMs();
        while (true) {
            const status = try shared.clog.getStatus(xid);
            if (status != .in_progress) break;
            // Register our waits-for edge before sleeping so a cycle
            // is visible to every participant.
            shared.wait_lock.lock();
            shared.wait_edges[self.slot] = xid;
            const cycle_victim = self.detectCycleLocked();
            shared.wait_lock.unlock();
            if (cycle_victim == self.slot and
                monotonicMs() - start_ms >= shared.deadlock_timeout_ms)
            {
                self.clearWaitEdge();
                return elog.ereportError(.deadlock_detected, "deadlock detected", .{});
            }
            const gen = shared.wait_gen.load(.acquire);
            // Re-check after registering: the holder may have ended
            // between the CLOG read and edge registration.
            if ((try shared.clog.getStatus(xid)) != .in_progress) break;
            const slice_ms: u64 = @min(shared.deadlock_timeout_ms, 100);
            futexWaitTimeout(&shared.wait_gen, gen, slice_ms);
        }
        self.clearWaitEdge();
    }

    fn clearWaitEdge(self: *Backend) void {
        self.shared.wait_lock.lock();
        self.shared.wait_edges[self.slot] = InvalidTransactionId;
        self.shared.wait_lock.unlock();
    }

    /// Caller holds wait_lock. Follow slot -> waited XID -> holder
    /// slot -> ... ; a cycle exists iff we return to our own XID.
    /// Returns the victim slot (highest slot in the cycle) or null.
    fn detectCycleLocked(self: *Backend) ?usize {
        const shared = self.shared;
        if (self.xid == InvalidTransactionId) return null;
        var victim = self.slot;
        var waited = shared.wait_edges[self.slot];
        var guard: usize = 0;
        while (waited != InvalidTransactionId and guard <= shared.wait_edges.len) : (guard += 1) {
            if (waited == self.xid) return victim;
            const holder = findSlotByXid(shared, waited) orelse return null;
            victim = @max(victim, holder);
            waited = shared.wait_edges[holder];
        }
        return null;
    }
};

/// Find the proc slot currently holding `xid`, if any. Reads slots
/// under ProcArrayLock shared; called with wait_lock held (lock order
/// wait_lock -> ProcArrayLock; finishTransaction takes wait_lock only
/// after endTransaction released ProcArrayLock, so no inversion).
fn findSlotByXid(shared: *Shared, xid: TransactionId) ?usize {
    shared.proc_array.lock.acquire(.shared);
    defer shared.proc_array.lock.release(.shared);
    for (shared.proc_array.procs, 0..) |p, i| {
        if (p.in_use and p.xid == xid) return i;
    }
    return null;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "timestamp conversion sanity" {
    const now = nowTimestampTz();
    // After 2026-01-01 and before 2100-01-01 in PG epoch microseconds.
    try testing.expect(now > 26 * 365 * 24 * 3600 * 1_000_000);
    try testing.expect(now < 100 * 365 * 24 * 3600 * 1_000_000);
}
