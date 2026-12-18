//! Catalog access (design/04 §7): open a cluster/database, load
//! relation descriptors from pg_class/pg_attribute/pg_index into the
//! per-backend relcache, resolve names (relation/type/function/
//! namespace/database) for the analyzer, allocate OIDs, and provide
//! catalog tuple insert/update/delete helpers for DDL.
//!
//! Layering: `xact.Shared` owns cluster-wide state; a `Database` is
//! one backend session bound to a database (transaction state +
//! relcache). DDL (commands/ddl.zig) and the executor work through a
//! `Database`.
//!
//! Visibility: catalog scans use SnapshotSelf semantics
//! (heapam ScanKind.self), so a backend sees its own uncommitted DDL.
//! Own inserts become visible to later scans after
//! Backend.commandCounterIncrement(); DDL increments between phases.
//! Other backends see catalog changes after commit + invalidation
//! broadcast (acceptInvalidations at statement boundaries).
//!
//! Simplifications (documented deviations): no syscache hash indexes
//! (catalog scans are sequential; catalogs are small), no pg_depend
//! maintenance, function lookup consults pg_proc only (built-in
//! functions are the analyzer's compiled-in table; pg_proc seed is
//! empty in v1).

const std = @import("std");
const Allocator = std.mem.Allocator;

const catalog = @import("catalog.zig");
const bootstrap = @import("bootstrap.zig");
const xact = @import("../access/transam/xact.zig");
const xlog = @import("../access/transam/xlog.zig");
const control = @import("../access/transam/control.zig");
const xid_mod = @import("../access/transam/xid.zig");
const heapam = @import("../access/heap/heapam.zig");
const smgr_mod = @import("../storage/smgr/smgr.zig");
const relcache = @import("../utils/cache/relcache.zig");
const types = @import("../utils/adt/types.zig");
const Datum = @import("../utils/adt/datum.zig").Datum;
const elog = @import("../utils/error/elog.zig");

pub const Oid = catalog.Oid;
pub const Cluster = xact.Shared;
pub const ClusterOptions = xact.ClusterOptions;

/// Open an existing cluster (runs crash recovery; see xact.Shared).
pub fn openCluster(alloc: Allocator, options: ClusterOptions) !*Cluster {
    return xact.Shared.init(alloc, options);
}

// ---------------------------------------------------------------------------
// initdb storage backend (bootstrap.Storage on smgr + xlog + control).
// main.zig has its own copy for the --initdb CLI; this one lets tests
// and embedders create a cluster without going through main.
// ---------------------------------------------------------------------------

const InitdbStorage = struct {
    alloc: Allocator,
    sm: ?smgr_mod.StorageManager = null,
    system_identifier: u64,

    fn storage(self: *InitdbStorage) bootstrap.Storage {
        return .{
            .ctx = self,
            .writeRelationFile = writeRelationFile,
            .writeControlFile = writeControlFile,
            .writeInitialCheckpoint = writeInitialCheckpoint,
        };
    }
    fn manager(self: *InitdbStorage, data_dir: []const u8) !*smgr_mod.StorageManager {
        if (self.sm == null)
            self.sm = try smgr_mod.StorageManager.init(self.alloc, data_dir, .{});
        return &self.sm.?;
    }
    fn deinit(self: *InitdbStorage) void {
        if (self.sm) |*m| m.deinit();
    }
    fn writeRelationFile(ctx: *anyopaque, data_dir: []const u8, db_oid: Oid, relfilenode: Oid, pages: []const []const u8) anyerror!void {
        const self: *InitdbStorage = @ptrCast(@alignCast(ctx));
        const m = try self.manager(data_dir);
        const loc = smgr_mod.RelFileLocator{
            .spc_oid = if (db_oid == 0) smgr_mod.GLOBALTABLESPACE_OID else smgr_mod.DEFAULTTABLESPACE_OID,
            .db_oid = db_oid,
            .rel_oid = relfilenode,
        };
        try m.create(loc, .main, true);
        for (pages, 0..) |page, i| try m.writeBlock(loc, .main, @intCast(i), page);
        try m.truncate(loc, .main, @intCast(pages.len));
        try m.fsyncFork(loc, .main);
    }
    fn writeControlFile(_: *anyopaque, _: []const u8) anyerror!void {
        // Deferred: pg_control must reference the checkpoint LSN, so
        // it is written in writeInitialCheckpoint (PostgreSQL order).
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
        var ctl = control.defaultControlFile(self.system_identifier, 2026121801);
        ctl.check_point = result.start;
        ctl.check_point_copy = checkpoint;
        try control.writeControlFile(data_dir, &ctl);
    }
};

/// Create a fresh cluster in data_dir (initdb equivalent).
pub fn initdbCluster(alloc: Allocator, data_dir: []const u8) !void {
    const now: u64 = @intCast(xlog.nowSeconds());
    const pid: u64 = @intCast(std.os.linux.getpid());
    var store = InitdbStorage{
        .alloc = alloc,
        .system_identifier = (now << 32) | pid,
    };
    defer store.deinit();
    try bootstrap.initdb(alloc, .{ .data_dir = data_dir }, store.storage());
}

// ---------------------------------------------------------------------------
// int2vector / oidvector on-disk images (ArrayType header + data).
// Catalog tuple formation stores these pre-formed (catalog.formTuple);
// deform returns the whole image as Datum.bytes.
// ---------------------------------------------------------------------------

fn encodeVector(alloc: Allocator, elem_type: Oid, elem_size: usize, n: usize) ![]u8 {
    const header_len = 24; // ArrayType(16) + dims[1] + lbound[1]
    const total = header_len + n * elem_size;
    const buf = try alloc.alloc(u8, total);
    @memset(buf, 0);
    std.mem.writeInt(u32, buf[0..4], @intCast(total << 2), .little); // varlena 4B
    std.mem.writeInt(i32, buf[4..8], 1, .little); // ndim
    std.mem.writeInt(i32, buf[8..12], 0, .little); // dataoffset (no nulls)
    std.mem.writeInt(u32, buf[12..16], elem_type, .little);
    std.mem.writeInt(i32, buf[16..20], @intCast(n), .little); // dims[0]
    std.mem.writeInt(i32, buf[20..24], 1, .little); // lbound[0]
    return buf;
}

pub fn encodeInt2Vector(alloc: Allocator, vals: []const i16) ![]u8 {
    const buf = try encodeVector(alloc, types.INT2OID, 2, vals.len);
    for (vals, 0..) |v, i|
        std.mem.writeInt(i16, buf[24 + 2 * i ..][0..2], v, .little);
    return buf;
}
pub fn encodeOidVector(alloc: Allocator, vals: []const Oid) ![]u8 {
    const buf = try encodeVector(alloc, types.OIDOID, 4, vals.len);
    for (vals, 0..) |v, i|
        std.mem.writeInt(u32, buf[24 + 4 * i ..][0..4], v, .little);
    return buf;
}
pub fn decodeInt2Vector(alloc: Allocator, image: []const u8) ![]i16 {
    if (image.len < 24) return &.{};
    const n: usize = @intCast(@max(0, std.mem.readInt(i32, image[16..20], .little)));
    const out = try alloc.alloc(i16, n);
    for (out, 0..) |*v, i|
        v.* = std.mem.readInt(i16, image[24 + 2 * i ..][0..2], .little);
    return out;
}
pub fn decodeOidVector(alloc: Allocator, image: []const u8) ![]Oid {
    if (image.len < 24) return &.{};
    const n: usize = @intCast(@max(0, std.mem.readInt(i32, image[16..20], .little)));
    const out = try alloc.alloc(Oid, n);
    for (out, 0..) |*v, i|
        v.* = std.mem.readInt(u32, image[24 + 4 * i ..][0..4], .little);
    return out;
}

// ---------------------------------------------------------------------------
// Row views returned by name lookups (strings owned by caller arena).
// ---------------------------------------------------------------------------

pub const TypeRow = struct {
    oid: Oid,
    name: []const u8,
    namespace: Oid,
    typlen: i16,
    typbyval: bool,
    typtype: u8,
    typcategory: u8,
    typrelid: Oid,
    typelem: Oid,
    typarray: Oid,
    typalign: u8,
    typcollation: Oid,
};

pub const ProcRow = struct {
    oid: Oid,
    name: []const u8,
    namespace: Oid,
    pronargs: i16,
    prorettype: Oid,
    proargtypes: []const Oid,
    prokind: u8,
    provolatile: u8,
    proisstrict: bool,
    proretset: bool,
};

pub const DatabaseRow = struct {
    oid: Oid,
    name: []const u8,
    owner: Oid,
    encoding: i32,
    is_template: bool,
    allow_conn: bool,
    datfrozenxid: u32,
    tablespace: Oid,
};

/// Analyzer-facing catalog provider (vtable; parse analysis depends
/// on this interface, not on Database directly).
pub const CatalogProvider = struct {
    ctx: *anyopaque,
    lookup_relation: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8) anyerror!?*relcache.Relation,
    lookup_type: *const fn (ctx: *anyopaque, name: []const u8) anyerror!?TypeRow,
    lookup_function: *const fn (ctx: *anyopaque, name: []const u8, arg_types: []const Oid) anyerror!?ProcRow,
    lookup_namespace: *const fn (ctx: *anyopaque, name: []const u8) anyerror!?Oid,
};

// Column-index helpers against compiled-in catalog definitions.
fn col(cat_oid: Oid, name: []const u8) usize {
    return catalog.lookupCatalog(cat_oid).?.columnIndex(name).?;
}
fn vInt(values: []const Datum, idx: usize) i64 {
    return if (values[idx].isNull()) 0 else values[idx].int;
}
fn vOid(values: []const Datum, idx: usize) Oid {
    return @intCast(vInt(values, idx));
}
fn vBool(values: []const Datum, idx: usize) bool {
    return !values[idx].isNull() and values[idx].bool;
}
fn vBytes(values: []const Datum, idx: usize) []const u8 {
    return if (values[idx].isNull()) "" else values[idx].bytes;
}
fn vChar(values: []const Datum, idx: usize) u8 {
    const b = vBytes(values, idx);
    return if (b.len > 0) b[0] else 0;
}
fn vFloat(values: []const Datum, idx: usize) f64 {
    return if (values[idx].isNull()) 0 else values[idx].float;
}

// ---------------------------------------------------------------------------
// Database session
// ---------------------------------------------------------------------------

pub const Database = struct {
    alloc: Allocator,
    cluster: *Cluster,
    db_oid: Oid,
    db_name: []u8,
    backend: xact.Backend,
    cache: relcache.BackendCache,
    /// Arena owning relcache descriptors/strings and lookup results.
    /// The BackendCache allocates from it, so eviction frees are
    /// arena no-ops and everything is released at close().
    arena: std.heap.ArenaAllocator,
    /// rel_oid -> indexed attnums (HOT decision), arena-owned values.
    indexed_atts: std.AutoHashMap(Oid, []const u16),

    /// Connect to a database by name: resolve pg_database, register
    /// the backend proc slot, prepare an empty relcache. Catalog
    /// relations are loaded lazily on first use.
    pub fn open(cluster: *Cluster, alloc: Allocator, db_name: []const u8) !*Database {
        const self = try alloc.create(Database);
        errdefer alloc.destroy(self);
        self.alloc = alloc;
        self.cluster = cluster;
        self.db_oid = 0;
        self.db_name = try alloc.dupe(u8, db_name);
        errdefer alloc.free(self.db_name);
        self.arena = std.heap.ArenaAllocator.init(alloc);
        errdefer self.arena.deinit();
        self.backend = try xact.Backend.init(cluster, alloc, 0);
        errdefer self.backend.deinit();
        self.cache = relcache.BackendCache.init(self.arena.allocator(), 0);
        self.indexed_atts = std.AutoHashMap(Oid, []const u16).init(alloc);
        errdefer self.indexed_atts.deinit();

        const row = (try self.databaseByName(db_name)) orelse
            return elog.ereportError(elog.makeSqlstate("3D000"), "database \"{s}\" does not exist", .{db_name});
        if (!row.allow_conn)
            return elog.ereportError(.object_not_in_prerequisite_state, "database \"{s}\" is not currently accepting connections", .{db_name});
        self.db_oid = row.oid;
        self.backend.db_oid = row.oid;
        self.cache.db_oid = row.oid;
        cluster.proc_array.lock.acquire(.exclusive);
        cluster.proc_array.procs[self.backend.slot].database_id = row.oid;
        cluster.proc_array.lock.release(.exclusive);
        return self;
    }

    pub fn close(self: *Database) void {
        self.backend.deinit();
        self.cache.deinit();
        self.indexed_atts.deinit();
        self.arena.deinit();
        self.alloc.free(self.db_name);
        self.alloc.destroy(self);
    }

    fn aalloc(self: *Database) Allocator {
        return self.arena.allocator();
    }

    /// Session arena: DDL/lookup scratch lives here until close().
    pub fn arenaAllocator(self: *Database) Allocator {
        return self.arena.allocator();
    }

    /// AcceptInvalidationMessages: drain the shared queue, evict
    /// stale relcache entries. Call at statement boundaries.
    pub fn acceptInvalidations(self: *Database) !void {
        const evicted = try self.cache.acceptInvalidations(&self.cluster.inval);
        if (evicted > 0) self.indexed_atts.clearRetainingCapacity();
    }

    pub fn evictRelation(self: *Database, oid: Oid) void {
        self.cache.evict(oid);
        _ = self.indexed_atts.remove(oid);
    }

    // -- Relation descriptors -------------------------------------------

    /// Locator for a relation descriptor: shared catalogs live in
    /// global/ (db_oid 0), everything else in base/<db_oid>/.
    pub fn locatorFor(self: *const Database, rel: *const relcache.Relation) smgr_mod.RelFileLocator {
        return .{
            .spc_oid = if (rel.rd_rel.relisshared) smgr_mod.GLOBALTABLESPACE_OID else smgr_mod.DEFAULTTABLESPACE_OID,
            .db_oid = if (rel.rd_rel.relisshared) 0 else self.db_oid,
            .rel_oid = rel.rd_rel.relfilenode,
        };
    }

    /// Bootstrap descriptor for a catalog (compiled-in definition),
    /// cached. Used to scan catalogs before/without pg_class rows.
    pub fn catalogRelation(self: *Database, cat_oid: Oid) !*relcache.Relation {
        if (self.cache.by_oid.get(cat_oid)) |rel| {
            if (rel.rd_isvalid) return rel;
            self.cache.evict(cat_oid);
        }
        const def = catalog.lookupCatalog(cat_oid) orelse
            return elog.ereportError(.internal_error, "catalog {d} does not exist", .{cat_oid});
        const rel = try relcache.relationFromCatalog(self.aalloc(), def);
        try self.cache.by_oid.put(cat_oid, rel);
        return rel;
    }

    /// RelationIdGetRelation: cache, else load from
    /// pg_class/pg_attribute/pg_index rows. Null if no such relation.
    pub fn relationByOid(self: *Database, oid: Oid) !?*relcache.Relation {
        if (self.cache.by_oid.get(oid)) |rel| {
            if (rel.rd_isvalid) return rel;
            self.cache.evict(oid);
        }
        const rel = (try self.loadRelation(oid)) orelse {
            // Catalog without a pg_class row visible yet: fall back
            // to the compiled-in definition.
            if (catalog.lookupCatalog(oid) != null) return try self.catalogRelation(oid);
            return null;
        };
        try self.cache.by_oid.put(oid, rel);
        return rel;
    }

    fn loadRelation(self: *Database, oid: Oid) !?*relcache.Relation {
        const a = self.aalloc();
        // pg_class row.
        var form: ?relcache.FormPgClass = null;
        {
            const Ctx = struct {
                db: *Database,
                oid: Oid,
                form: *?relcache.FormPgClass,
                fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                    if (vOid(values, col(1259, "oid")) != ctx.oid) return;
                    const aa = ctx.db.aalloc();
                    ctx.form.* = .{
                        .oid = ctx.oid,
                        .relname = try aa.dupe(u8, vBytes(values, col(1259, "relname"))),
                        .relnamespace = vOid(values, col(1259, "relnamespace")),
                        .relowner = vOid(values, col(1259, "relowner")),
                        .relam = vOid(values, col(1259, "relam")),
                        .relfilenode = vOid(values, col(1259, "relfilenode")),
                        .reltablespace = vOid(values, col(1259, "reltablespace")),
                        .relpages = @intCast(vInt(values, col(1259, "relpages"))),
                        .reltuples = @floatCast(vFloat(values, col(1259, "reltuples"))),
                        .relhasindex = vBool(values, col(1259, "relhasindex")),
                        .relisshared = vBool(values, col(1259, "relisshared")),
                        .relpersistence = vChar(values, col(1259, "relpersistence")),
                        .relkind = vChar(values, col(1259, "relkind")),
                        .relnatts = @intCast(vInt(values, col(1259, "relnatts"))),
                        .relispopulated = vBool(values, col(1259, "relispopulated")),
                        .relfrozenxid = @intCast(vInt(values, col(1259, "relfrozenxid"))),
                    };
                }
            };
            var ctx = Ctx{ .db = self, .oid = oid, .form = &form };
            try self.scanCatalog(1259, &ctx, Ctx.cb);
        }
        const rd_rel = form orelse return null;

        // pg_attribute rows, ordered by attnum.
        var attrs = std.ArrayList(relcache.AttrDesc).empty;
        {
            const Ctx = struct {
                db: *Database,
                oid: Oid,
                attrs: *std.ArrayList(relcache.AttrDesc),
                fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                    if (vOid(values, col(1249, "attrelid")) != ctx.oid) return;
                    const aa = ctx.db.aalloc();
                    try ctx.attrs.append(aa, .{
                        .attname = try aa.dupe(u8, vBytes(values, col(1249, "attname"))),
                        .atttypid = vOid(values, col(1249, "atttypid")),
                        .attlen = @intCast(vInt(values, col(1249, "attlen"))),
                        .attnum = @intCast(vInt(values, col(1249, "attnum"))),
                        .atttypmod = @intCast(vInt(values, col(1249, "atttypmod"))),
                        .attbyval = vBool(values, col(1249, "attbyval")),
                        .attalign = vChar(values, col(1249, "attalign")),
                        .attnotnull = vBool(values, col(1249, "attnotnull")),
                        .attisdropped = vBool(values, col(1249, "attisdropped")),
                        .attcollation = vOid(values, col(1249, "attcollation")),
                    });
                }
            };
            var ctx = Ctx{ .db = self, .oid = oid, .attrs = &attrs };
            try self.scanCatalog(1249, &ctx, Ctx.cb);
        }
        std.mem.sort(relcache.AttrDesc, attrs.items, {}, struct {
            fn lt(_: void, x: relcache.AttrDesc, y: relcache.AttrDesc) bool {
                return x.attnum < y.attnum;
            }
        }.lt);
        // Pad attnum gaps with dropped placeholders (tuple layout
        // counts physical attributes).
        var physical = std.ArrayList(relcache.AttrDesc).empty;
        var expect: i16 = 1;
        for (attrs.items) |attr| {
            while (expect < attr.attnum) : (expect += 1) {
                try physical.append(a, .{
                    .attname = "",
                    .atttypid = types.INT4OID,
                    .attlen = 4,
                    .attnum = expect,
                    .attbyval = true,
                    .attalign = 'i',
                    .attisdropped = true,
                });
            }
            try physical.append(a, attr);
            expect = attr.attnum + 1;
        }

        // pg_index rows: index list + primary key index.
        var indexlist = std.ArrayList(Oid).empty;
        var pkindex: Oid = catalog.InvalidOid;
        {
            const Ctx = struct {
                db: *Database,
                oid: Oid,
                list: *std.ArrayList(Oid),
                pk: *Oid,
                fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                    if (vOid(values, col(2610, "indrelid")) != ctx.oid) return;
                    const idx = vOid(values, col(2610, "indexrelid"));
                    try ctx.list.append(ctx.db.aalloc(), idx);
                    if (vBool(values, col(2610, "indisprimary"))) ctx.pk.* = idx;
                }
            };
            var ctx = Ctx{ .db = self, .oid = oid, .list = &indexlist, .pk = &pkindex };
            try self.scanCatalog(2610, &ctx, Ctx.cb);
        }

        const rel = try a.create(relcache.Relation);
        rel.* = .{
            .rd_id = oid,
            .rd_rel = rd_rel,
            .rd_att = .{ .natts = physical.items.len, .attrs = physical.items },
            .rd_indexlist = indexlist.items,
            .rd_pkindex = pkindex,
        };
        return rel;
    }

    /// Name resolution with a minimal search path: explicit schema,
    /// else public then pg_catalog.
    pub fn relationByName(self: *Database, schema: ?[]const u8, name: []const u8) !?*relcache.Relation {
        if (schema) |s| {
            const nsp = (try self.namespaceByName(s)) orelse
                return elog.ereportError(elog.makeSqlstate("3F000"), "schema \"{s}\" does not exist", .{s});
            const oid = try self.relationOidByName(nsp, name);
            return if (oid) |o| try self.relationByOid(o) else null;
        }
        for ([_]Oid{ catalog.PG_PUBLIC_NAMESPACE, catalog.PG_CATALOG_NAMESPACE }) |nsp| {
            if (try self.relationOidByName(nsp, name)) |o|
                return try self.relationByOid(o);
        }
        return null;
    }

    pub fn relationOidByName(self: *Database, namespace: Oid, name: []const u8) !?Oid {
        var found: ?Oid = null;
        const Ctx = struct {
            nsp: Oid,
            name: []const u8,
            found: *?Oid,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                if (vOid(values, col(1259, "relnamespace")) != ctx.nsp) return;
                if (!std.mem.eql(u8, vBytes(values, col(1259, "relname")), ctx.name)) return;
                ctx.found.* = vOid(values, col(1259, "oid"));
            }
        };
        var ctx = Ctx{ .nsp = namespace, .name = name, .found = &found };
        try self.scanCatalog(1259, &ctx, Ctx.cb);
        return found;
    }

    /// HeapRel handle for heap AM calls (locator + indexed attnums).
    pub fn heapRel(self: *Database, rel: *const relcache.Relation) !heapam.HeapRel {
        return .{
            .rel = rel,
            .locator = self.locatorFor(rel),
            .indexed_atts = try self.indexedAtts(rel.rd_id),
        };
    }

    /// Attnums covered by any index on the relation (HOT decision).
    pub fn indexedAtts(self: *Database, rel_oid: Oid) ![]const u16 {
        if (self.indexed_atts.get(rel_oid)) |atts| return atts;
        var list = std.ArrayList(u16).empty;
        const a = self.aalloc();
        const Ctx = struct {
            db: *Database,
            oid: Oid,
            list: *std.ArrayList(u16),
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                if (vOid(values, col(2610, "indrelid")) != ctx.oid) return;
                const keys = try decodeInt2Vector(ctx.db.aalloc(), vBytes(values, col(2610, "indkey")));
                for (keys) |k| {
                    if (k <= 0) continue;
                    const att: u16 = @intCast(k);
                    var seen = false;
                    for (ctx.list.items) |x| if (x == att) {
                        seen = true;
                    };
                    if (!seen) try ctx.list.append(ctx.db.aalloc(), att);
                }
            }
        };
        var ctx = Ctx{ .db = self, .oid = rel_oid, .list = &list };
        try self.scanCatalog(2610, &ctx, Ctx.cb);
        const atts = try list.toOwnedSlice(a);
        try self.indexed_atts.put(rel_oid, atts);
        return atts;
    }

    // -- Name lookups -----------------------------------------------------

    pub fn namespaceByName(self: *Database, name: []const u8) !?Oid {
        var found: ?Oid = null;
        const Ctx = struct {
            name: []const u8,
            found: *?Oid,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                if (std.mem.eql(u8, vBytes(values, col(2615, "nspname")), ctx.name))
                    ctx.found.* = vOid(values, col(2615, "oid"));
            }
        };
        var ctx = Ctx{ .name = name, .found = &found };
        try self.scanCatalog(2615, &ctx, Ctx.cb);
        return found;
    }

    pub fn namespaceName(self: *Database, oid: Oid) !?[]const u8 {
        var found: ?[]const u8 = null;
        const Ctx = struct {
            db: *Database,
            oid: Oid,
            found: *?[]const u8,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                if (vOid(values, col(2615, "oid")) == ctx.oid)
                    ctx.found.* = try ctx.db.aalloc().dupe(u8, vBytes(values, col(2615, "nspname")));
            }
        };
        var ctx = Ctx{ .db = self, .oid = oid, .found = &found };
        try self.scanCatalog(2615, &ctx, Ctx.cb);
        return found;
    }

    pub fn databaseByName(self: *Database, name: []const u8) !?DatabaseRow {
        var found: ?DatabaseRow = null;
        const Ctx = struct {
            db: *Database,
            name: []const u8,
            found: *?DatabaseRow,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                if (!std.mem.eql(u8, vBytes(values, col(1262, "datname")), ctx.name)) return;
                ctx.found.* = .{
                    .oid = vOid(values, col(1262, "oid")),
                    .name = try ctx.db.aalloc().dupe(u8, vBytes(values, col(1262, "datname"))),
                    .owner = vOid(values, col(1262, "datdba")),
                    .encoding = @intCast(vInt(values, col(1262, "encoding"))),
                    .is_template = vBool(values, col(1262, "datistemplate")),
                    .allow_conn = vBool(values, col(1262, "datallowconn")),
                    .datfrozenxid = @intCast(vInt(values, col(1262, "datfrozenxid"))),
                    .tablespace = vOid(values, col(1262, "dattablespace")),
                };
            }
        };
        var ctx = Ctx{ .db = self, .name = name, .found = &found };
        try self.scanCatalog(1262, &ctx, Ctx.cb);
        return found;
    }

    /// SQL type name aliases resolved before pg_type lookup.
    /// "char" maps to bpchar (SQL char(n)); the single-byte "char"
    /// type (OID 18) is reachable by OID only.
    fn typeNameAlias(name: []const u8) []const u8 {
        const aliases = [_]struct { from: []const u8, to: []const u8 }{
            .{ .from = "integer", .to = "int4" },
            .{ .from = "int", .to = "int4" },
            .{ .from = "bigint", .to = "int8" },
            .{ .from = "smallint", .to = "int2" },
            .{ .from = "boolean", .to = "bool" },
            .{ .from = "real", .to = "float4" },
            .{ .from = "double precision", .to = "float8" },
            .{ .from = "character varying", .to = "varchar" },
            .{ .from = "character", .to = "bpchar" },
            .{ .from = "char", .to = "bpchar" },
            .{ .from = "timestamp without time zone", .to = "timestamp" },
            .{ .from = "timestamp with time zone", .to = "timestamptz" },
        };
        for (aliases) |al| if (std.ascii.eqlIgnoreCase(name, al.from)) return al.to;
        return name;
    }

    pub fn typeByName(self: *Database, name: []const u8) !?TypeRow {
        const canonical = typeNameAlias(name);
        var found: ?TypeRow = null;
        const Ctx = struct {
            db: *Database,
            name: []const u8,
            found: *?TypeRow,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                // Prefer pg_catalog types over same-named rowtypes.
                if (!std.mem.eql(u8, vBytes(values, col(1247, "typname")), ctx.name)) return;
                if (ctx.found.* != null and vOid(values, col(1247, "typnamespace")) != catalog.PG_CATALOG_NAMESPACE) return;
                ctx.found.* = try typeRowFromValues(ctx.db, values);
            }
        };
        var ctx = Ctx{ .db = self, .name = canonical, .found = &found };
        try self.scanCatalog(1247, &ctx, Ctx.cb);
        return found;
    }

    pub fn typeByOid(self: *Database, oid: Oid) !?TypeRow {
        var found: ?TypeRow = null;
        const Ctx = struct {
            db: *Database,
            oid: Oid,
            found: *?TypeRow,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                if (vOid(values, col(1247, "oid")) == ctx.oid)
                    ctx.found.* = try typeRowFromValues(ctx.db, values);
            }
        };
        var ctx = Ctx{ .db = self, .oid = oid, .found = &found };
        try self.scanCatalog(1247, &ctx, Ctx.cb);
        return found;
    }

    fn typeRowFromValues(self: *Database, values: []const Datum) !TypeRow {
        return .{
            .oid = vOid(values, col(1247, "oid")),
            .name = try self.aalloc().dupe(u8, vBytes(values, col(1247, "typname"))),
            .namespace = vOid(values, col(1247, "typnamespace")),
            .typlen = @intCast(vInt(values, col(1247, "typlen"))),
            .typbyval = vBool(values, col(1247, "typbyval")),
            .typtype = vChar(values, col(1247, "typtype")),
            .typcategory = vChar(values, col(1247, "typcategory")),
            .typrelid = vOid(values, col(1247, "typrelid")),
            .typelem = vOid(values, col(1247, "typelem")),
            .typarray = vOid(values, col(1247, "typarray")),
            .typalign = vChar(values, col(1247, "typalign")),
            .typcollation = vOid(values, col(1247, "typcollation")),
        };
    }

    /// Exact-signature function lookup in pg_proc. Built-in functions
    /// are not seeded in v1; the analyzer resolves those from its
    /// compiled-in table and consults this for user/catalog rows.
    pub fn functionByName(self: *Database, name: []const u8, arg_types: []const Oid) !?ProcRow {
        var found: ?ProcRow = null;
        const Ctx = struct {
            db: *Database,
            name: []const u8,
            args: []const Oid,
            found: *?ProcRow,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                if (!std.mem.eql(u8, vBytes(values, col(1255, "proname")), ctx.name)) return;
                const stored = try decodeOidVector(ctx.db.aalloc(), vBytes(values, col(1255, "proargtypes")));
                if (!std.mem.eql(Oid, stored, ctx.args)) return;
                ctx.found.* = .{
                    .oid = vOid(values, col(1255, "oid")),
                    .name = try ctx.db.aalloc().dupe(u8, vBytes(values, col(1255, "proname"))),
                    .namespace = vOid(values, col(1255, "pronamespace")),
                    .pronargs = @intCast(vInt(values, col(1255, "pronargs"))),
                    .prorettype = vOid(values, col(1255, "prorettype")),
                    .proargtypes = stored,
                    .prokind = vChar(values, col(1255, "prokind")),
                    .provolatile = vChar(values, col(1255, "provolatile")),
                    .proisstrict = vBool(values, col(1255, "proisstrict")),
                    .proretset = vBool(values, col(1255, "proretset")),
                };
            }
        };
        var ctx = Ctx{ .db = self, .name = name, .args = arg_types, .found = &found };
        try self.scanCatalog(1255, &ctx, Ctx.cb);
        return found;
    }

    pub fn catalogProvider(self: *Database) CatalogProvider {
        return .{
            .ctx = self,
            .lookup_relation = struct {
                fn f(ctx: *anyopaque, schema: ?[]const u8, name: []const u8) anyerror!?*relcache.Relation {
                    const db: *Database = @ptrCast(@alignCast(ctx));
                    return db.relationByName(schema, name);
                }
            }.f,
            .lookup_type = struct {
                fn f(ctx: *anyopaque, name: []const u8) anyerror!?TypeRow {
                    const db: *Database = @ptrCast(@alignCast(ctx));
                    return db.typeByName(name);
                }
            }.f,
            .lookup_function = struct {
                fn f(ctx: *anyopaque, name: []const u8, arg_types: []const Oid) anyerror!?ProcRow {
                    const db: *Database = @ptrCast(@alignCast(ctx));
                    return db.functionByName(name, arg_types);
                }
            }.f,
            .lookup_namespace = struct {
                fn f(ctx: *anyopaque, name: []const u8) anyerror!?Oid {
                    const db: *Database = @ptrCast(@alignCast(ctx));
                    return db.namespaceByName(name);
                }
            }.f,
        };
    }

    // -- OID allocation ---------------------------------------------------

    /// GetNewObjectId: take next_oid, WAL-log XLOG_NEXTOID with the
    /// following value so recovery never reissues it. (PostgreSQL
    /// logs in batches of 8192; DDL-rate allocation makes per-OID
    /// logging acceptable and simpler to reason about.)
    pub fn allocateOid(self: *Database) !Oid {
        const cluster = self.cluster;
        cluster.oid_lock.lock();
        defer cluster.oid_lock.unlock();
        var oid = cluster.next_oid;
        if (oid < catalog.FirstNormalObjectId) oid = catalog.FirstNormalObjectId;
        cluster.next_oid = oid + 1;
        var payload: [4]u8 = undefined;
        std.mem.writeInt(u32, &payload, cluster.next_oid, .little);
        _ = try cluster.walInsertMain(.xlog, xlog.XLOG_NEXTOID, self.backend.xid, &payload);
        return oid;
    }

    // -- Catalog tuple access ---------------------------------------------

    /// Sequential catalog scan with SnapshotSelf visibility. The
    /// callback receives deformed values (bytes slice into the pinned
    /// page, valid only during the callback) and the tuple TID.
    pub fn scanCatalog(
        self: *Database,
        cat_oid: Oid,
        ctx: anytype,
        comptime cb: fn (@TypeOf(ctx), []const Datum, heapam.ItemPointer) anyerror!void,
    ) !void {
        const rel = try self.catalogRelation(cat_oid);
        const hrel = heapam.HeapRel{ .rel = rel, .locator = self.locatorFor(rel) };
        var scan = try heapam.heapBeginScan(&self.cluster.heap, hrel, null, self.backend.txnCtx(), .self);
        defer scan.deinit();
        while (try scan.getNext()) |tid| {
            try cb(ctx, scan.values, tid);
        }
    }

    /// Insert one catalog row (values in catalog column order).
    /// Assigns an XID if needed. Caller registers invalidations and
    /// increments the command counter before rescanning.
    pub fn catalogInsert(self: *Database, cat_oid: Oid, values: []const Datum) !heapam.ItemPointer {
        _ = try self.backend.ensureXid();
        const rel = try self.catalogRelation(cat_oid);
        const hrel = heapam.HeapRel{ .rel = rel, .locator = self.locatorFor(rel) };
        return heapam.heapInsert(&self.cluster.heap, hrel, values, self.backend.txnCtx(), .{});
    }

    pub fn catalogUpdate(self: *Database, cat_oid: Oid, tid: heapam.ItemPointer, values: []const Datum) !void {
        _ = try self.backend.ensureXid();
        const rel = try self.catalogRelation(cat_oid);
        const hrel = heapam.HeapRel{ .rel = rel, .locator = self.locatorFor(rel) };
        var tmfd = heapam.TM_FailureData{};
        const result = try heapam.heapUpdate(&self.cluster.heap, hrel, tid, values, self.backend.txnCtx(), &tmfd);
        if (result.result != .ok)
            return elog.ereportError(.serialization_failure, "could not update catalog {d} tuple (concurrent modification)", .{cat_oid});
    }

    pub fn catalogDelete(self: *Database, cat_oid: Oid, tid: heapam.ItemPointer) !void {
        _ = try self.backend.ensureXid();
        const rel = try self.catalogRelation(cat_oid);
        const hrel = heapam.HeapRel{ .rel = rel, .locator = self.locatorFor(rel) };
        var tmfd = heapam.TM_FailureData{};
        const result = try heapam.heapDelete(&self.cluster.heap, hrel, tid, self.backend.txnCtx(), &tmfd);
        if (result != .ok)
            return elog.ereportError(.serialization_failure, "could not delete catalog {d} tuple (concurrent modification)", .{cat_oid});
    }

    /// Collect (tid, values-copy) for catalog rows matching a
    /// predicate column value, for update/delete loops that must not
    /// scan while modifying. Values are arena copies (bytes duped).
    pub fn catalogCollect(
        self: *Database,
        cat_oid: Oid,
        match_col: []const u8,
        match_oid: Oid,
    ) ![]CollectedRow {
        const a = self.aalloc();
        var rows = std.ArrayList(CollectedRow).empty;
        const Ctx = struct {
            db: *Database,
            cat_oid: Oid,
            match_idx: usize,
            match_oid: Oid,
            rows: *std.ArrayList(CollectedRow),
            fn cb(ctx: *@This(), values: []const Datum, tid: heapam.ItemPointer) !void {
                if (vOid(values, ctx.match_idx) != ctx.match_oid) return;
                const aa = ctx.db.aalloc();
                const copy = try aa.alloc(Datum, values.len);
                for (values, copy) |v, *out| out.* = try v.dupe(aa);
                try ctx.rows.append(aa, .{ .tid = tid, .values = copy });
            }
        };
        var ctx = Ctx{
            .db = self,
            .cat_oid = cat_oid,
            .match_idx = col(cat_oid, match_col),
            .match_oid = match_oid,
            .rows = &rows,
        };
        try self.scanCatalog(cat_oid, &ctx, Ctx.cb);
        return rows.toOwnedSlice(a);
    }

    pub const CollectedRow = struct {
        tid: heapam.ItemPointer,
        values: []Datum,
    };
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "vector encode/decode round trip" {
    const alloc = testing.allocator;
    const img = try encodeInt2Vector(alloc, &.{ 1, 3, -2 });
    defer alloc.free(img);
    const back = try decodeInt2Vector(alloc, img);
    defer alloc.free(back);
    try testing.expectEqualSlices(i16, &.{ 1, 3, -2 }, back);
    const oimg = try encodeOidVector(alloc, &.{ 1978, 0, 100 });
    defer alloc.free(oimg);
    const oback = try decodeOidVector(alloc, oimg);
    defer alloc.free(oback);
    try testing.expectEqualSlices(Oid, &.{ 1978, 0, 100 }, oback);
}
