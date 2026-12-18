//! initdb-equivalent bootstrap (design/04 §7.2 Option A, decision D2):
//! simplepg creates its own cluster from compiled-in catalog initial
//! data (catalog.zig), mirroring PostgreSQL's postgres.bki bootstrap in
//! miniature. Storage/WAL/control-file writing are parallel work, so
//! this module writes directory layout + config itself and delegates
//! relation files, control file and the initial checkpoint to a
//! storage callback interface.
//!
//! Documented simplifications vs PostgreSQL:
//! - pg_filenode.map / pg_internal.init are replaced by a text
//!   `catalog.map` per database (and one in global/) listing
//!   relname -> relfilenode; relfilenode == catalog OID at bootstrap,
//!   so the map is informational until relfilenode remapping exists.
//! - No pg_hba.conf / pg_ident.conf (trust auth only, D7); a minimal
//!   postgresql.conf with defaults is written.

const std = @import("std");
const catalog = @import("catalog.zig");
const bufpage = @import("../storage/page/bufpage.zig");

pub const PG_VERSION_CONTENTS = "19\n";
pub const DEFAULT_CONF =
    \\# simplepg configuration (PostgreSQL-compatible subset)
    \\port = 5432
    \\listen_addresses = 'localhost'
    \\max_connections = 100
    \\shared_buffers = 128MB
    \\wal_level = replica
    \\fsync = on
    \\
;

/// Storage layer callback: implemented by smgr/WAL modules when they
/// land; tests use a recording fake.
pub const Storage = struct {
    ctx: *anyopaque,
    /// Write one relation file. db_oid == 0 means global/ (shared).
    writeRelationFile: *const fn (ctx: *anyopaque, data_dir: []const u8, db_oid: catalog.Oid, relfilenode: catalog.Oid, pages: []const []const u8) anyerror!void,
    /// Write global/pg_control (initial state).
    writeControlFile: *const fn (ctx: *anyopaque, data_dir: []const u8) anyerror!void,
    /// Write the initial checkpoint WAL record / first WAL segment.
    writeInitialCheckpoint: *const fn (ctx: *anyopaque, data_dir: []const u8) anyerror!void,
};

pub const Options = struct {
    data_dir: []const u8,
    /// Refuse to init into a non-empty directory unless true.
    force: bool = false,
};

pub const BootstrapError = error{
    DataDirNotEmpty,
    MissingDataDirArg,
    IoError,
};

const linux = std.os.linux;

fn mkdirOne(path: []const u8) !void {
    const path_z = std.posix.toPosixPath(path) catch return error.IoError;
    const rc = linux.mkdir(&path_z, 0o700);
    if (linux.errno(rc) == .EXIST) return;
    if (linux.errno(rc) != .SUCCESS) return error.IoError;
}

fn dirIsEmpty(path: []const u8) !bool {
    const path_z = std.posix.toPosixPath(path) catch return error.IoError;
    const fd_rc = linux.openat(linux.AT.FDCWD, &path_z, .{ .ACCMODE = .RDONLY, .DIRECTORY = true }, 0);
    if (linux.errno(fd_rc) != .SUCCESS) return error.IoError;
    const fd: i32 = @intCast(fd_rc);
    defer _ = linux.close(fd);
    var buf: [4096]u8 align(8) = undefined;
    const n = linux.getdents64(fd, &buf, buf.len);
    if (linux.errno(n) != .SUCCESS) return error.IoError;
    // Entries "." and ".." only => empty. Walk dirents.
    var off: usize = 0;
    while (off < n) {
        const reclen = std.mem.readInt(u16, buf[off + 16 ..][0..2], .little);
        const name = std.mem.sliceTo(buf[off + 19 ..], 0);
        if (!std.mem.eql(u8, name, ".") and !std.mem.eql(u8, name, "..")) return false;
        off += reclen;
    }
    return true;
}

fn writeFileAt(path: []const u8, contents: []const u8) !void {
    const path_z = std.posix.toPosixPath(path) catch return error.IoError;
    const fd_rc = linux.openat(linux.AT.FDCWD, &path_z, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true }, 0o600);
    if (linux.errno(fd_rc) != .SUCCESS) return error.IoError;
    const fd: i32 = @intCast(fd_rc);
    defer _ = linux.close(fd);
    var written: usize = 0;
    while (written < contents.len) {
        const n = linux.write(fd, contents.ptr + written, contents.len - written);
        if (linux.errno(n) != .SUCCESS) return error.IoError;
        written += n;
    }
}

const databases = [_]catalog.Oid{
    catalog.TEMPLATE1_DB_OID,
    catalog.TEMPLATE0_DB_OID,
    catalog.POSTGRES_DB_OID,
};

/// Pack formed tuples into 8 KiB pages (bufpage layout).
fn packPages(alloc: std.mem.Allocator, def: *const catalog.CatalogDef, rows: []const []const @import("../utils/adt/datum.zig").Datum) ![][]u8 {
    var pages = std.ArrayList([]u8).empty;
    var page = try alloc.alignedAlloc(u8, .of(u64), bufpage.BLCKSZ);
    @memset(page, 0);
    bufpage.pageInit(page, 0);
    for (rows) |r| {
        const tup = try catalog.formTuple(alloc, def, r);
        _ = bufpage.pageAddItem(page, tup, bufpage.InvalidOffsetNumber, false) catch {
            try pages.append(alloc, page);
            page = try alloc.alignedAlloc(u8, .of(u64), bufpage.BLCKSZ);
            @memset(page, 0);
            bufpage.pageInit(page, 0);
            _ = try bufpage.pageAddItem(page, tup, bufpage.InvalidOffsetNumber, false);
            continue;
        };
    }
    try pages.append(alloc, page);
    return pages.toOwnedSlice(alloc);
}

/// Create a new cluster in options.data_dir.
pub fn initdb(alloc: std.mem.Allocator, options: Options, storage: Storage) !void {
    var arena = std.heap.ArenaAllocator.init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    const root = options.data_dir;

    try mkdirOne(root);
    if (!options.force and !try dirIsEmpty(root)) return error.DataDirNotEmpty;

    for ([_][]const u8{ "base", "global", "pg_wal", "pg_xact", "pg_commit_ts", "pg_multixact", "pg_tblspc", "pg_stat", "pg_logical", "pg_replslot", "pg_twophase", "pg_dynshmem", "pg_notify", "pg_serial", "pg_snapshots", "pg_stat_tmp", "pg_subtrans" }) |d| {
        try mkdirOne(try std.fmt.allocPrint(a, "{s}/{s}", .{ root, d }));
    }
    for (databases) |db| {
        try mkdirOne(try std.fmt.allocPrint(a, "{s}/base/{d}", .{ root, db }));
    }
    try writeFileAt(try std.fmt.allocPrint(a, "{s}/PG_VERSION", .{root}), PG_VERSION_CONTENTS);
    try writeFileAt(try std.fmt.allocPrint(a, "{s}/postgresql.conf", .{root}), DEFAULT_CONF);
    try writeFileAt(try std.fmt.allocPrint(a, "{s}/postgresql.auto.conf", .{root}), "# Do not edit this file manually!\n");

    const all_rows = try catalog.initialRows(a);
    for (all_rows) |ir| {
        const def = catalog.lookupCatalog(ir.catalog_oid).?;
        const pages = try packPages(a, def, ir.rows);
        const page_slices = try a.alloc([]const u8, pages.len);
        for (pages, 0..) |pg, i| page_slices[i] = pg;
        if (def.shared) {
            try storage.writeRelationFile(storage.ctx, root, 0, def.oid, page_slices);
        } else {
            for (databases) |db| {
                try storage.writeRelationFile(storage.ctx, root, db, def.oid, page_slices);
            }
        }
    }

    // catalog.map (pg_filenode.map simplification, see module doc).
    for (databases) |db| {
        var map = std.ArrayList(u8).empty;
        for (&catalog.catalogs) |*c| {
            if (c.shared) continue;
            try map.appendSlice(a, try std.fmt.allocPrint(a, "{s} {d}\n", .{ c.name, c.oid }));
        }
        try writeFileAt(try std.fmt.allocPrint(a, "{s}/base/{d}/catalog.map", .{ root, db }), map.items);
        try writeFileAt(try std.fmt.allocPrint(a, "{s}/base/{d}/PG_VERSION", .{ root, db }), PG_VERSION_CONTENTS);
    }
    {
        var map = std.ArrayList(u8).empty;
        for (&catalog.catalogs) |*c| {
            if (!c.shared) continue;
            try map.appendSlice(a, try std.fmt.allocPrint(a, "{s} {d}\n", .{ c.name, c.oid }));
        }
        try writeFileAt(try std.fmt.allocPrint(a, "{s}/global/catalog.map", .{root}), map.items);
    }

    try storage.writeControlFile(storage.ctx, root);
    try storage.writeInitialCheckpoint(storage.ctx, root);
}

/// CLI entry for `simplepg --initdb -D <dir> [--force]`.
/// Coordinator wires this into main.zig; storage is supplied there.
pub fn runInitdbCli(alloc: std.mem.Allocator, args: []const []const u8, storage: Storage) !void {
    var data_dir: ?[]const u8 = null;
    var force = false;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "-D") and i + 1 < args.len) {
            i += 1;
            data_dir = args[i];
        } else if (std.mem.startsWith(u8, args[i], "--pgdata=")) {
            data_dir = args[i]["--pgdata=".len..];
        } else if (std.mem.eql(u8, args[i], "--force")) {
            force = true;
        }
    }
    const dir = data_dir orelse return error.MissingDataDirArg;
    try initdb(alloc, .{ .data_dir = dir, .force = force }, storage);
}

// ---------------------------------------------------------------------
const FakeStorage = struct {
    relation_files: usize = 0,
    shared_files: usize = 0,
    total_pages: usize = 0,
    control_written: bool = false,
    checkpoint_written: bool = false,

    fn writeRelation(ctx: *anyopaque, _: []const u8, db_oid: catalog.Oid, _: catalog.Oid, pages: []const []const u8) anyerror!void {
        const self: *FakeStorage = @ptrCast(@alignCast(ctx));
        self.relation_files += 1;
        if (db_oid == 0) self.shared_files += 1;
        self.total_pages += pages.len;
        for (pages) |p| try std.testing.expectEqual(bufpage.BLCKSZ, p.len);
    }
    fn writeControl(ctx: *anyopaque, _: []const u8) anyerror!void {
        const self: *FakeStorage = @ptrCast(@alignCast(ctx));
        self.control_written = true;
    }
    fn writeCheckpoint(ctx: *anyopaque, _: []const u8) anyerror!void {
        const self: *FakeStorage = @ptrCast(@alignCast(ctx));
        self.checkpoint_written = true;
    }
    fn storage(self: *FakeStorage) Storage {
        return .{ .ctx = self, .writeRelationFile = writeRelation, .writeControlFile = writeControl, .writeInitialCheckpoint = writeCheckpoint };
    }
};

test "bootstrap into temp dir with fake storage" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const data_dir = try std.fs.path.join(std.testing.allocator, &.{ ".zig-cache/tmp", &tmp.sub_path, "data" });
    defer std.testing.allocator.free(data_dir);

    var fake = FakeStorage{};
    try runInitdbCli(std.testing.allocator, &.{ "-D", data_dir }, fake.storage());

    // 4 shared catalogs once (incl. pg_roles) + 19 per-database
    // catalogs x 3 databases (incl. pg_inherits/pg_policy/
    // pg_statistic_ext/pg_publication_namespace for psql \d).
    try std.testing.expectEqual(@as(usize, 4), fake.shared_files);
    try std.testing.expectEqual(@as(usize, 4 + 19 * 3), fake.relation_files);
    try std.testing.expect(fake.total_pages >= fake.relation_files);
    try std.testing.expect(fake.control_written and fake.checkpoint_written);

    for ([_][]const u8{ "PG_VERSION", "base/1", "base/4", "base/5", "global", "pg_wal", "postgresql.conf", "base/5/catalog.map", "global/catalog.map" }) |p| {
        const full = try std.fs.path.join(std.testing.allocator, &.{ data_dir, p });
        defer std.testing.allocator.free(full);
        const path_z = try std.posix.toPosixPath(full);
        const fd_rc = linux.openat(linux.AT.FDCWD, &path_z, .{ .ACCMODE = .RDONLY }, 0);
        try std.testing.expect(linux.errno(fd_rc) == .SUCCESS);
        if (std.mem.eql(u8, p, "PG_VERSION")) {
            var buf: [16]u8 = undefined;
            const n = linux.read(@intCast(fd_rc), &buf, buf.len);
            try std.testing.expectEqualStrings("19\n", buf[0..n]);
        }
        _ = linux.close(@intCast(fd_rc));
    }
    // Second init into same dir refuses.
    try std.testing.expectError(error.DataDirNotEmpty, initdb(std.testing.allocator, .{ .data_dir = data_dir }, fake.storage()));
}
