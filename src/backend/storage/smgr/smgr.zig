//! Storage manager (md.c equivalent) for simplepg.
//!
//! Port of the roles of PostgreSQL's `src/backend/storage/smgr/md.c` plus
//! the `smgr.c` dispatch layer collapsed to a single implementation, per
//! design/02-storage-and-wal.md section 4. File layout is PostgreSQL's:
//!
//!   base/<dbOid>/<relNumber>            main fork
//!   base/<dbOid>/<relNumber>_fsm|_vm|_init
//!   global/<relNumber>                  shared catalogs (spcOid 1664)
//!   <relNumber>[_fork].<seg>            segment seg > 0 (1 GiB segments)
//!
//! Constants verified against REL_19_0: ForkNumber MAIN=0 FSM=1 VM=2
//! INIT=3 (common/relpath.h), RELSEG_SIZE = 131072 blocks,
//! DEFAULTTABLESPACE_OID = 1663, GLOBALTABLESPACE_OID = 1664.
//!
//! Threading: one process, many backend threads, so PostgreSQL's
//! per-process fd.c virtual FD layer becomes a single global FD cache
//! with an LRU cap. Entries are reference-counted; the cache mutex is
//! never held across I/O. Unlinking a file whose FD is still referenced
//! unlinks the path immediately (POSIX keeps the inode alive) and closes
//! the FD when the last reference drops.
//!
//! Pending deletes mirror md.c's pending-unlink list: relation files
//! whose removal must wait for transaction commit / checkpoint are
//! queued with scheduleUnlink() and removed by processPendingDeletes().

const std = @import("std");
const linux = std.os.linux;
const bufpage = @import("../page/bufpage.zig");
const lwlock = @import("../lmgr/lwlock.zig");

pub const BLCKSZ = bufpage.BLCKSZ;

pub const Oid = u32;
pub const InvalidOid: Oid = 0;
pub const BlockNumber = u32;
pub const InvalidBlockNumber: BlockNumber = std.math.maxInt(BlockNumber);

pub const DEFAULTTABLESPACE_OID: Oid = 1663;
pub const GLOBALTABLESPACE_OID: Oid = 1664;

/// RELSEG_SIZE: blocks per segment file (1 GiB at BLCKSZ=8192).
pub const RELSEG_SIZE: u32 = 131072;

/// RelFileLocator (storage/relfilelocator.h). Tablespaces are out of
/// scope, so spc_oid is 1663 (or 1664 for shared catalogs); the field is
/// kept for BufferTag / WAL block-reference layout compatibility.
pub const RelFileLocator = struct {
    spc_oid: Oid = DEFAULTTABLESPACE_OID,
    db_oid: Oid,
    rel_oid: Oid,

    pub fn eql(a: RelFileLocator, b: RelFileLocator) bool {
        return a.spc_oid == b.spc_oid and a.db_oid == b.db_oid and a.rel_oid == b.rel_oid;
    }
};

pub const ForkNumber = enum(i8) {
    invalid = -1,
    main = 0,
    fsm = 1,
    vm = 2,
    init = 3,

    pub const MAX_FORKNUM: ForkNumber = .init;

    pub fn name(self: ForkNumber) []const u8 {
        return switch (self) {
            .invalid => "invalid",
            .main => "main",
            .fsm => "fsm",
            .vm => "vm",
            .init => "init",
        };
    }

    /// Filename suffix (forkNames in relpath.c; main has none).
    pub fn suffix(self: ForkNumber) []const u8 {
        return switch (self) {
            .invalid => "",
            .main => "",
            .fsm => "_fsm",
            .vm => "_vm",
            .init => "_init",
        };
    }
};

pub const Error = error{
    FileNotFound,
    AlreadyExists,
    AccessDenied,
    IoError,
    OutOfMemory,
};

fn errnoError(rc: usize) Error {
    return switch (linux.errno(rc)) {
        .NOENT => error.FileNotFound,
        .EXIST => error.AlreadyExists,
        .ACCES, .PERM => error.AccessDenied,
        .NOMEM => error.OutOfMemory,
        else => error.IoError,
    };
}

fn checkRc(rc: usize) Error!usize {
    if (linux.errno(rc) != .SUCCESS) return errnoError(rc);
    return rc;
}

const FdKey = struct {
    spc_oid: Oid,
    db_oid: Oid,
    rel_oid: Oid,
    fork: i8,
    seg: u32,
};

const FdEntry = struct {
    key: FdKey,
    fd: std.posix.fd_t,
    refs: u32 = 0,
    last_use: u64 = 0,
    /// Path already unlinked; close on last release.
    zombie: bool = false,
};

const PendingDelete = struct {
    loc: RelFileLocator,
    /// null = all forks.
    fork: ?ForkNumber,
};

pub const Options = struct {
    /// Blocks per segment; RELSEG_SIZE in production, small in tests.
    seg_blocks: u32 = RELSEG_SIZE,
    /// FD cache LRU cap (PostgreSQL max_files_per_process analogue).
    fd_cache_cap: usize = 1024,
    /// fsync GUC analogue; when false, fsync calls are skipped.
    fsync_enabled: bool = true,
};

pub const StorageManager = struct {
    allocator: std.mem.Allocator,
    data_dir: []u8,
    seg_blocks: u32,
    fd_cache_cap: usize,
    fsync_enabled: bool,

    mutex: lwlock.Mutex = .{},
    fd_cache: std.AutoHashMap(FdKey, *FdEntry),
    use_counter: u64 = 0,
    pending_deletes: std.ArrayList(PendingDelete) = .empty,

    pub fn init(allocator: std.mem.Allocator, data_dir: []const u8, opts: Options) Error!StorageManager {
        std.debug.assert(opts.seg_blocks > 0);
        return .{
            .allocator = allocator,
            .data_dir = try allocator.dupe(u8, data_dir),
            .seg_blocks = opts.seg_blocks,
            .fd_cache_cap = opts.fd_cache_cap,
            .fsync_enabled = opts.fsync_enabled,
            .fd_cache = std.AutoHashMap(FdKey, *FdEntry).init(allocator),
        };
    }

    pub fn deinit(self: *StorageManager) void {
        var it = self.fd_cache.valueIterator();
        while (it.next()) |entry| {
            _ = linux.close(entry.*.fd);
            self.allocator.destroy(entry.*);
        }
        self.fd_cache.deinit();
        self.pending_deletes.deinit(self.allocator);
        self.allocator.free(self.data_dir);
    }

    // ------------------------------------------------------------ paths

    /// Directory holding the relation's files (no trailing slash).
    pub fn databaseDirPath(self: *StorageManager, loc: RelFileLocator) Error![]u8 {
        if (loc.spc_oid == GLOBALTABLESPACE_OID) {
            return std.fmt.allocPrint(self.allocator, "{s}/global", .{self.data_dir}) catch return error.OutOfMemory;
        }
        return std.fmt.allocPrint(self.allocator, "{s}/base/{d}", .{ self.data_dir, loc.db_oid }) catch return error.OutOfMemory;
    }

    /// Full path of one segment file. Caller frees.
    pub fn relPath(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, seg: u32) Error![]u8 {
        const dir = try self.databaseDirPath(loc);
        defer self.allocator.free(dir);
        if (seg == 0) {
            return std.fmt.allocPrint(self.allocator, "{s}/{d}{s}", .{ dir, loc.rel_oid, fork.suffix() }) catch return error.OutOfMemory;
        }
        return std.fmt.allocPrint(self.allocator, "{s}/{d}{s}.{d}", .{ dir, loc.rel_oid, fork.suffix(), seg }) catch return error.OutOfMemory;
    }

    fn segmentOf(self: *StorageManager, block: BlockNumber) u32 {
        return block / self.seg_blocks;
    }

    fn offsetInSegment(self: *StorageManager, block: BlockNumber) u64 {
        return @as(u64, block % self.seg_blocks) * BLCKSZ;
    }

    // ------------------------------------------------------- directories

    fn mkdirOne(path: []const u8) Error!void {
        const path_z = std.posix.toPosixPath(path) catch return error.IoError;
        const rc = linux.mkdir(&path_z, 0o700);
        if (linux.errno(rc) == .EXIST) return;
        _ = try checkRc(rc);
    }

    /// mkdir -p for the database directory (and base/ above it).
    pub fn ensureDatabaseDir(self: *StorageManager, loc: RelFileLocator) Error!void {
        try mkdirOne(self.data_dir);
        if (loc.spc_oid == GLOBALTABLESPACE_OID) {
            const dir = try self.databaseDirPath(loc);
            defer self.allocator.free(dir);
            try mkdirOne(dir);
            return;
        }
        const base = std.fmt.allocPrint(self.allocator, "{s}/base", .{self.data_dir}) catch return error.OutOfMemory;
        defer self.allocator.free(base);
        try mkdirOne(base);
        const dir = try self.databaseDirPath(loc);
        defer self.allocator.free(dir);
        try mkdirOne(dir);
    }

    pub fn fsyncDir(self: *StorageManager, dir_path: []const u8) Error!void {
        if (!self.fsync_enabled) return;
        const path_z = std.posix.toPosixPath(dir_path) catch return error.IoError;
        const fd = try checkRc(linux.openat(linux.AT.FDCWD, &path_z, .{ .ACCMODE = .RDONLY }, 0));
        defer _ = linux.close(@intCast(fd));
        _ = try checkRc(linux.fsync(@intCast(fd)));
    }

    fn fsyncParentDir(self: *StorageManager, loc: RelFileLocator) Error!void {
        const dir = try self.databaseDirPath(loc);
        defer self.allocator.free(dir);
        try self.fsyncDir(dir);
    }

    // --------------------------------------------------------- FD cache

    fn evictLocked(self: *StorageManager) void {
        while (self.fd_cache.count() > self.fd_cache_cap) {
            var victim: ?*FdEntry = null;
            var it = self.fd_cache.valueIterator();
            while (it.next()) |entry| {
                if (entry.*.refs > 0) continue;
                if (victim == null or entry.*.last_use < victim.?.last_use) victim = entry.*;
            }
            const v = victim orelse return; // all referenced; allow overflow
            _ = self.fd_cache.remove(v.key);
            _ = linux.close(v.fd);
            self.allocator.destroy(v);
        }
    }

    /// Acquire a referenced FD for one segment file, opening it if
    /// needed. `create` allows O_CREAT (used by extend/write paths).
    fn acquireFd(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, seg: u32, create_file: bool) Error!*FdEntry {
        const key = FdKey{
            .spc_oid = loc.spc_oid,
            .db_oid = loc.db_oid,
            .rel_oid = loc.rel_oid,
            .fork = @backingInt(fork),
            .seg = seg,
        };
        self.mutex.lock();
        if (self.fd_cache.get(key)) |entry| {
            entry.refs += 1;
            self.use_counter += 1;
            entry.last_use = self.use_counter;
            self.mutex.unlock();
            return entry;
        }
        self.mutex.unlock();

        if (create_file) try self.ensureDatabaseDir(loc);
        const path = try self.relPath(loc, fork, seg);
        defer self.allocator.free(path);
        const path_z = std.posix.toPosixPath(path) catch return error.IoError;
        var flags: linux.O = .{ .ACCMODE = .RDWR };
        if (create_file) flags.CREAT = true;
        const fd_rc = linux.openat(linux.AT.FDCWD, &path_z, flags, 0o600);
        const fd: std.posix.fd_t = @intCast(try checkRc(fd_rc));

        const entry = self.allocator.create(FdEntry) catch {
            _ = linux.close(fd);
            return error.OutOfMemory;
        };
        entry.* = .{ .key = key, .fd = fd, .refs = 1 };

        self.mutex.lock();
        defer self.mutex.unlock();
        if (self.fd_cache.get(key)) |existing| {
            // Another thread opened it first; use theirs.
            _ = linux.close(fd);
            self.allocator.destroy(entry);
            existing.refs += 1;
            self.use_counter += 1;
            existing.last_use = self.use_counter;
            return existing;
        }
        self.use_counter += 1;
        entry.last_use = self.use_counter;
        self.fd_cache.put(key, entry) catch {
            _ = linux.close(fd);
            self.allocator.destroy(entry);
            return error.OutOfMemory;
        };
        self.evictLocked();
        return entry;
    }

    fn releaseFd(self: *StorageManager, entry: *FdEntry) void {
        self.mutex.lock();
        defer self.mutex.unlock();
        std.debug.assert(entry.refs > 0);
        entry.refs -= 1;
        if (entry.refs == 0 and entry.zombie) {
            _ = self.fd_cache.remove(entry.key);
            _ = linux.close(entry.fd);
            self.allocator.destroy(entry);
        }
    }

    /// Drop cached FDs for a fork (all segments) before unlink/truncate
    /// of higher segments. Referenced entries become zombies.
    fn dropCachedFds(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, min_seg: u32) void {
        self.mutex.lock();
        defer self.mutex.unlock();
        var to_remove: std.ArrayList(FdKey) = .empty;
        defer to_remove.deinit(self.allocator);
        var it = self.fd_cache.iterator();
        while (it.next()) |kv| {
            const k = kv.key_ptr.*;
            if (k.spc_oid == loc.spc_oid and k.db_oid == loc.db_oid and
                k.rel_oid == loc.rel_oid and k.fork == @backingInt(fork) and k.seg >= min_seg)
            {
                to_remove.append(self.allocator, k) catch {};
            }
        }
        for (to_remove.items) |k| {
            if (self.fd_cache.fetchRemove(k)) |kv| {
                const entry = kv.value;
                if (entry.refs == 0) {
                    _ = linux.close(entry.fd);
                    self.allocator.destroy(entry);
                } else {
                    entry.zombie = true;
                    // Re-insert so releaseFd can find and close it.
                    self.fd_cache.put(k, entry) catch {
                        _ = linux.close(entry.fd);
                        self.allocator.destroy(entry);
                    };
                }
            }
        }
    }

    pub fn cachedFdCount(self: *StorageManager) usize {
        self.mutex.lock();
        defer self.mutex.unlock();
        return self.fd_cache.count();
    }

    // ------------------------------------------------------------ create

    /// mdcreate: create segment 0 of a fork. With `is_redo`, an existing
    /// file is tolerated (recovery replaying a create record).
    pub fn create(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, is_redo: bool) Error!void {
        try self.ensureDatabaseDir(loc);
        const path = try self.relPath(loc, fork, 0);
        defer self.allocator.free(path);
        const path_z = std.posix.toPosixPath(path) catch return error.IoError;
        var flags: linux.O = .{ .ACCMODE = .RDWR, .CREAT = true };
        if (!is_redo) flags.EXCL = true;
        const rc = linux.openat(linux.AT.FDCWD, &path_z, flags, 0o600);
        if (linux.errno(rc) == .EXIST and is_redo) return;
        const fd: std.posix.fd_t = @intCast(try checkRc(rc));
        defer _ = linux.close(fd);
        if (self.fsync_enabled) _ = try checkRc(linux.fsync(fd));
        try self.fsyncParentDir(loc);
    }

    pub fn exists(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber) bool {
        const path = self.relPath(loc, fork, 0) catch return false;
        defer self.allocator.free(path);
        const path_z = std.posix.toPosixPath(path) catch return false;
        var st: linux.Statx = undefined;
        const rc = linux.statx(linux.AT.FDCWD, &path_z, 0, .{ .SIZE = true }, &st);
        return linux.errno(rc) == .SUCCESS;
    }

    // --------------------------------------------------------------- I/O

    /// mdread: read one block. A short read (block beyond EOF inside an
    /// existing segment) zero-fills the remainder, as md.c does for
    /// recovery. A missing segment file is an error.
    pub fn readBlock(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, block: BlockNumber, page: []u8) Error!void {
        std.debug.assert(page.len == BLCKSZ);
        const entry = try self.acquireFd(loc, fork, self.segmentOf(block), false);
        defer self.releaseFd(entry);
        var done: usize = 0;
        while (done < BLCKSZ) {
            const rc = linux.pread(entry.fd, page.ptr + done, BLCKSZ - done, @intCast(self.offsetInSegment(block) + done));
            const n = try checkRc(rc);
            if (n == 0) break; // EOF
            done += n;
        }
        if (done < BLCKSZ) @memset(page[done..], 0);
    }

    /// mdwrite: write one block, creating the segment file if needed
    /// (pwrite past EOF zero-fills any gap, matching mdextend semantics
    /// when writing a fresh block at the end).
    pub fn writeBlock(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, block: BlockNumber, page: []const u8) Error!void {
        std.debug.assert(page.len == BLCKSZ);
        const entry = try self.acquireFd(loc, fork, self.segmentOf(block), true);
        defer self.releaseFd(entry);
        var done: usize = 0;
        while (done < BLCKSZ) {
            const rc = linux.pwrite(entry.fd, page.ptr + done, BLCKSZ - done, @intCast(self.offsetInSegment(block) + done));
            const n = try checkRc(rc);
            if (n == 0) return error.IoError;
            done += n;
        }
    }

    /// mdextend: write `page` as block `block` (the caller supplies the
    /// new block number, normally nblocks()). Zero page if null.
    pub fn extend(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, block: BlockNumber, page: ?[]const u8) Error!void {
        if (page) |p| {
            try self.writeBlock(loc, fork, block, p);
        } else {
            const zero: [BLCKSZ]u8 = @splat(0);
            try self.writeBlock(loc, fork, block, &zero);
        }
    }

    /// mdnblocks: total blocks across segments. Missing fork = 0.
    pub fn nblocks(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber) Error!BlockNumber {
        var total: u64 = 0;
        var seg: u32 = 0;
        while (true) : (seg += 1) {
            const path = try self.relPath(loc, fork, seg);
            defer self.allocator.free(path);
            const path_z = std.posix.toPosixPath(path) catch return error.IoError;
            var st: linux.Statx = undefined;
            const rc = linux.statx(linux.AT.FDCWD, &path_z, 0, .{ .SIZE = true }, &st);
            if (linux.errno(rc) == .NOENT) break;
            _ = try checkRc(rc);
            total += st.size / BLCKSZ;
            if (st.size < @as(u64, self.seg_blocks) * BLCKSZ) break;
        }
        return @intCast(total);
    }

    /// mdtruncate: shrink a fork to `nblocks` blocks, removing higher
    /// segments. Growing via truncate is not supported (use extend).
    pub fn truncate(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber, nblocks_: BlockNumber) Error!void {
        const cur = try self.nblocks(loc, fork);
        if (nblocks_ >= cur) return;
        const last_seg: u32 = if (nblocks_ == 0) 0 else (nblocks_ - 1) / self.seg_blocks;
        const last_seg_blocks: u64 = if (nblocks_ == 0) 0 else nblocks_ - @as(u64, last_seg) * self.seg_blocks;

        // Remove segments above last_seg.
        self.dropCachedFds(loc, fork, last_seg + 1);
        var seg: u32 = last_seg + 1;
        while (true) : (seg += 1) {
            const path = try self.relPath(loc, fork, seg);
            defer self.allocator.free(path);
            const path_z = std.posix.toPosixPath(path) catch return error.IoError;
            const rc = linux.unlink(&path_z);
            if (linux.errno(rc) == .NOENT) break;
            _ = try checkRc(rc);
        }

        // Truncate the last segment itself.
        const entry = try self.acquireFd(loc, fork, last_seg, false);
        defer self.releaseFd(entry);
        _ = try checkRc(linux.ftruncate(entry.fd, @intCast(last_seg_blocks * BLCKSZ)));
        if (self.fsync_enabled) _ = try checkRc(linux.fsync(entry.fd));
        try self.fsyncParentDir(loc);
    }

    /// fsync every segment of a fork plus the containing directory
    /// (checkpoint sync-request processing).
    pub fn fsyncFork(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber) Error!void {
        if (!self.fsync_enabled) return;
        var seg: u32 = 0;
        while (true) : (seg += 1) {
            const entry = self.acquireFd(loc, fork, seg, false) catch |err| switch (err) {
                error.FileNotFound => break,
                else => return err,
            };
            const rc = linux.fsync(entry.fd);
            self.releaseFd(entry);
            _ = try checkRc(rc);
        }
        try self.fsyncParentDir(loc);
    }

    // ------------------------------------------------------------ unlink

    /// mdunlink one fork: remove all its segment files now.
    pub fn unlinkFork(self: *StorageManager, loc: RelFileLocator, fork: ForkNumber) Error!void {
        self.dropCachedFds(loc, fork, 0);
        var seg: u32 = 0;
        var removed_any = false;
        while (true) : (seg += 1) {
            const path = try self.relPath(loc, fork, seg);
            defer self.allocator.free(path);
            const path_z = std.posix.toPosixPath(path) catch return error.IoError;
            const rc = linux.unlink(&path_z);
            if (linux.errno(rc) == .NOENT) break;
            _ = try checkRc(rc);
            removed_any = true;
        }
        if (removed_any) try self.fsyncParentDir(loc);
    }

    /// mdunlink all forks of a relation.
    pub fn unlinkAll(self: *StorageManager, loc: RelFileLocator) Error!void {
        inline for ([_]ForkNumber{ .main, .fsm, .vm, .init }) |fork| {
            try self.unlinkFork(loc, fork);
        }
    }

    /// Queue a relation (or one fork) for deferred deletion, processed
    /// at checkpoint / transaction end via processPendingDeletes().
    pub fn scheduleUnlink(self: *StorageManager, loc: RelFileLocator, fork: ?ForkNumber) Error!void {
        self.mutex.lock();
        defer self.mutex.unlock();
        self.pending_deletes.append(self.allocator, .{ .loc = loc, .fork = fork }) catch return error.OutOfMemory;
    }

    pub fn pendingDeleteCount(self: *StorageManager) usize {
        self.mutex.lock();
        defer self.mutex.unlock();
        return self.pending_deletes.items.len;
    }

    /// Remove all queued relation files. Returns how many entries were
    /// processed. Missing files are not an error (already gone).
    pub fn processPendingDeletes(self: *StorageManager) Error!usize {
        self.mutex.lock();
        var list = self.pending_deletes;
        self.pending_deletes = .empty;
        self.mutex.unlock();
        defer list.deinit(self.allocator);
        for (list.items) |item| {
            if (item.fork) |fork| {
                try self.unlinkFork(item.loc, fork);
            } else {
                try self.unlinkAll(item.loc);
            }
        }
        return list.items.len;
    }
};

// ---------------------------------------------------------------- tests

const testing = std.testing;

fn testDataDir(tmp: *testing.TmpDir) ![]u8 {
    return std.fs.path.join(testing.allocator, &.{ ".zig-cache/tmp", &tmp.sub_path });
}

test "smgr create/extend/read/write/truncate/unlink round trip" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try testDataDir(&tmp);
    defer testing.allocator.free(dir);

    var smgr = try StorageManager.init(testing.allocator, dir, .{ .seg_blocks = 4 });
    defer smgr.deinit();

    const loc = RelFileLocator{ .db_oid = 16384, .rel_oid = 16385 };
    try testing.expect(!smgr.exists(loc, .main));
    try smgr.create(loc, .main, false);
    try testing.expect(smgr.exists(loc, .main));
    try testing.expectError(error.AlreadyExists, smgr.create(loc, .main, false));
    try smgr.create(loc, .main, true); // redo tolerates
    try testing.expectEqual(@as(BlockNumber, 0), try smgr.nblocks(loc, .main));

    // Extend 6 blocks: crosses the 4-block segment boundary.
    var page: [BLCKSZ]u8 = undefined;
    for (0..6) |i| {
        @memset(&page, @intCast(i + 1));
        try smgr.extend(loc, .main, @intCast(i), &page);
    }
    try testing.expectEqual(@as(BlockNumber, 6), try smgr.nblocks(loc, .main));

    var back: [BLCKSZ]u8 align(8) = undefined;
    try smgr.readBlock(loc, .main, 5, &back);
    try testing.expectEqual(@as(u8, 6), back[0]);
    try testing.expectEqual(@as(u8, 6), back[BLCKSZ - 1]);
    try smgr.readBlock(loc, .main, 0, &back);
    try testing.expectEqual(@as(u8, 1), back[0]);

    // Overwrite + zero-extend.
    @memset(&page, 0xAB);
    try smgr.writeBlock(loc, .main, 2, &page);
    try smgr.extend(loc, .main, 6, null);
    try smgr.readBlock(loc, .main, 6, &back);
    try testing.expectEqual(@as(u8, 0), back[100]);
    try testing.expectEqual(@as(BlockNumber, 7), try smgr.nblocks(loc, .main));

    // Forks are separate files with suffixes.
    try smgr.create(loc, .fsm, false);
    try smgr.create(loc, .vm, false);
    const fsm_path = try smgr.relPath(loc, .fsm, 0);
    defer testing.allocator.free(fsm_path);
    try testing.expect(std.mem.endsWith(u8, fsm_path, "16385_fsm"));
    const seg_path = try smgr.relPath(loc, .main, 1);
    defer testing.allocator.free(seg_path);
    try testing.expect(std.mem.endsWith(u8, seg_path, "base/16384/16385.1"));

    // Truncate back across the segment boundary.
    try smgr.truncate(loc, .main, 3);
    try testing.expectEqual(@as(BlockNumber, 3), try smgr.nblocks(loc, .main));
    try smgr.readBlock(loc, .main, 2, &back);
    try testing.expectEqual(@as(u8, 0xAB), back[0]);

    // Short read beyond EOF zero-fills.
    try smgr.readBlock(loc, .main, 3, &back);
    try testing.expectEqual(@as(u8, 0), back[0]);

    try smgr.fsyncFork(loc, .main);

    // Pending deletes.
    try smgr.scheduleUnlink(loc, null);
    try testing.expectEqual(@as(usize, 1), smgr.pendingDeleteCount());
    try testing.expectEqual(@as(usize, 1), try smgr.processPendingDeletes());
    try testing.expect(!smgr.exists(loc, .main));
    try testing.expect(!smgr.exists(loc, .fsm));
    try testing.expect(!smgr.exists(loc, .vm));
    try testing.expectEqual(@as(BlockNumber, 0), try smgr.nblocks(loc, .main));
}

test "smgr global tablespace path and fd cache cap" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try testDataDir(&tmp);
    defer testing.allocator.free(dir);

    var smgr = try StorageManager.init(testing.allocator, dir, .{ .fd_cache_cap = 2 });
    defer smgr.deinit();

    const gloc = RelFileLocator{ .spc_oid = GLOBALTABLESPACE_OID, .db_oid = 0, .rel_oid = 1260 };
    const gpath = try smgr.relPath(gloc, .main, 0);
    defer testing.allocator.free(gpath);
    try testing.expect(std.mem.endsWith(u8, gpath, "global/1260"));
    try smgr.create(gloc, .main, false);
    try testing.expect(smgr.exists(gloc, .main));

    // Touch 4 relations; cache must stay at cap (all unreferenced).
    var page: [BLCKSZ]u8 = undefined;
    @memset(&page, 7);
    for (0..4) |i| {
        const loc = RelFileLocator{ .db_oid = 5, .rel_oid = @intCast(100 + i) };
        try smgr.create(loc, .main, false);
        try smgr.extend(loc, .main, 0, &page);
        var back: [BLCKSZ]u8 align(8) = undefined;
        try smgr.readBlock(loc, .main, 0, &back);
        try testing.expectEqual(@as(u8, 7), back[0]);
    }
    try testing.expect(smgr.cachedFdCount() <= 2);
}
