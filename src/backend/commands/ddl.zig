//! DDL execution (design/04 §7, decision D1): CREATE TABLE,
//! CREATE INDEX / ALTER TABLE ADD PRIMARY KEY (btbuild), DROP TABLE /
//! DROP INDEX, CREATE DATABASE (template file copy), TRUNCATE,
//! VACUUM/ANALYZE acceptance.
//!
//! Every operation runs inside the caller's transaction (implicit
//! single-statement or explicit block; the dispatcher owns the
//! statement protocol in xact.Backend). Catalog rows are written
//! through catalog_access helpers, relation files are created with an
//! RM_SMGR XLOG_SMGR_CREATE record and registered as pending creates
//! (unlinked on abort via the abort record), dropped/truncated files
//! are registered as pending deletes (unlinked at commit, carried in
//! the commit record for redo). Relcache invalidations are queued on
//! the backend and broadcast at transaction end.
//!
//! Documented simplifications: no pg_depend rows, no reloptions
//! (fillfactor accepted, applied to index build only), no defaults/
//! CHECK/FK (0A000), no temp/unlogged tables, DROP DATABASE not
//! implemented (0A000), index opclass OIDs stored as 0, btbuild
//! indexes only tuples visible to the building transaction
//! (SnapshotSelf). VACUUM/ANALYZE run the Phase 5 two-pass vacuum
//! and sampling analyze in access/heap/vacuum.zig.

const std = @import("std");
const linux = std.os.linux;
const Allocator = std.mem.Allocator;

const catalog = @import("../catalog/catalog.zig");
const ca = @import("../catalog/catalog_access.zig");
const xact = @import("../access/transam/xact.zig");
const xlog = @import("../access/transam/xlog.zig");
const heapam = @import("../access/heap/heapam.zig");
pub const vacuum = @import("../access/heap/vacuum.zig");
pub const autovacuum = @import("../postmaster/autovacuum.zig");
const nbtree = @import("../access/nbtree/nbtree.zig");
const smgr_mod = @import("../storage/smgr/smgr.zig");
const relcache = @import("../utils/cache/relcache.zig");
const types = @import("../utils/adt/types.zig");
const Datum = @import("../utils/adt/datum.zig").Datum;
const elog = @import("../utils/error/elog.zig");
const parse = @import("../nodes/parsenodes.zig");

pub const Oid = catalog.Oid;
pub const Database = ca.Database;

const I = Datum.fromInt;
const B = Datum.fromBool;
const N = Datum.null_datum;
fn S(s: []const u8) Datum {
    return Datum.fromBytes(s);
}

/// Fresh catalog row (all NULL) in column order; set fields by name.
fn makeRow(alloc: Allocator, cat_oid: Oid) ![]Datum {
    const def = catalog.lookupCatalog(cat_oid).?;
    const row = try alloc.alloc(Datum, def.columns.len);
    @memset(row, N);
    return row;
}
fn set(row: []Datum, cat_oid: Oid, name: []const u8, value: Datum) void {
    row[catalog.lookupCatalog(cat_oid).?.columnIndex(name).?] = value;
}
fn get(row: []const Datum, cat_oid: Oid, name: []const u8) Datum {
    return row[catalog.lookupCatalog(cat_oid).?.columnIndex(name).?];
}

// RM_SMGR / RM_DBASE / RM_HEAP record info codes (storage_xlog.h,
// dbcommands_xlog.h, heapam_xlog.h; redo.zig is the reader).
const XLOG_SMGR_CREATE: u8 = 0x10;
const XLOG_DBASE_CREATE_FILE_COPY: u8 = 0x00;
const XLOG_HEAP_TRUNCATE: u8 = 0x30;

/// Create a relation file + WAL-log it + register pending create.
fn createRelationFile(db: *Database, loc: smgr_mod.RelFileLocator) !void {
    try db.cluster.smgr.create(loc, .main, false);
    var payload: [16]u8 = undefined;
    std.mem.writeInt(u32, payload[0..4], loc.spc_oid, .little);
    std.mem.writeInt(u32, payload[4..8], loc.db_oid, .little);
    std.mem.writeInt(u32, payload[8..12], loc.rel_oid, .little);
    std.mem.writeInt(i32, payload[12..16], 0, .little); // ForkNumber main
    _ = try db.cluster.walInsertMain(.smgr, XLOG_SMGR_CREATE, db.backend.xid, &payload);
    try db.backend.registerPendingCreate(loc);
}

fn pgClassRow(alloc: Allocator, args: struct {
    oid: Oid,
    name: []const u8,
    namespace: Oid,
    reltype: Oid = 0,
    relam: Oid,
    relfilenode: Oid,
    relkind: []const u8,
    relnatts: i16,
    relhasindex: bool = false,
    relpages: i32 = 0,
    reltuples: f64 = -1,
}) ![]Datum {
    const row = try makeRow(alloc, 1259);
    set(row, 1259, "oid", I(args.oid));
    set(row, 1259, "relname", S(args.name));
    set(row, 1259, "relnamespace", I(args.namespace));
    set(row, 1259, "reltype", I(args.reltype));
    set(row, 1259, "reloftype", I(0));
    set(row, 1259, "relowner", I(catalog.BOOTSTRAP_SUPERUSERID));
    set(row, 1259, "relam", I(args.relam));
    set(row, 1259, "relfilenode", I(args.relfilenode));
    set(row, 1259, "reltablespace", I(0));
    set(row, 1259, "relpages", I(args.relpages));
    set(row, 1259, "reltuples", Datum.fromFloat(args.reltuples));
    set(row, 1259, "relallvisible", I(0));
    set(row, 1259, "relallfrozen", I(0));
    set(row, 1259, "reltoastrelid", I(0));
    set(row, 1259, "relhasindex", B(args.relhasindex));
    set(row, 1259, "relisshared", B(false));
    set(row, 1259, "relpersistence", S("p"));
    set(row, 1259, "relkind", S(args.relkind));
    set(row, 1259, "relnatts", I(args.relnatts));
    set(row, 1259, "relchecks", I(0));
    set(row, 1259, "relhasrules", B(false));
    set(row, 1259, "relhastriggers", B(false));
    set(row, 1259, "relhassubclass", B(false));
    set(row, 1259, "relrowsecurity", B(false));
    set(row, 1259, "relforcerowsecurity", B(false));
    set(row, 1259, "relispopulated", B(true));
    set(row, 1259, "relreplident", S("d"));
    set(row, 1259, "relispartition", B(false));
    set(row, 1259, "relrewrite", I(0));
    set(row, 1259, "relfrozenxid", I(2));
    set(row, 1259, "relminmxid", I(1));
    return row;
}

fn pgAttributeRow(alloc: Allocator, args: struct {
    attrelid: Oid,
    attname: []const u8,
    atttypid: Oid,
    attnum: i16,
    atttypmod: i32 = -1,
    attnotnull: bool = false,
}) ![]Datum {
    const ti = catalog.typeInfo(args.atttypid) orelse
        return elog.ereportError(elog.makeSqlstate("42704"), "type with OID {d} does not exist", .{args.atttypid});
    const align_s: []const u8 = switch (ti.typalign) {
        'c' => "c",
        's' => "s",
        'i' => "i",
        'd' => "d",
        else => "i",
    };
    const row = try makeRow(alloc, 1249);
    set(row, 1249, "attrelid", I(args.attrelid));
    set(row, 1249, "attname", S(args.attname));
    set(row, 1249, "atttypid", I(args.atttypid));
    set(row, 1249, "attlen", I(ti.typlen));
    set(row, 1249, "attnum", I(args.attnum));
    set(row, 1249, "atttypmod", I(args.atttypmod));
    set(row, 1249, "attndims", I(0));
    set(row, 1249, "attbyval", B(ti.typbyval));
    set(row, 1249, "attalign", S(align_s));
    set(row, 1249, "attstorage", S(if (ti.typlen == -1) "x" else "p"));
    set(row, 1249, "attcompression", S("\x00"));
    set(row, 1249, "attnotnull", B(args.attnotnull));
    set(row, 1249, "atthasdef", B(false));
    set(row, 1249, "atthasmissing", B(false));
    set(row, 1249, "attidentity", S("\x00"));
    set(row, 1249, "attgenerated", S("\x00"));
    set(row, 1249, "attisdropped", B(false));
    set(row, 1249, "attislocal", B(true));
    set(row, 1249, "attinhcount", I(0));
    set(row, 1249, "attcollation", I(if (args.atttypid == types.TEXTOID or
        args.atttypid == types.VARCHAROID or args.atttypid == types.BPCHAROID or
        args.atttypid == types.NAMEOID) catalog.DEFAULT_COLLATION_OID else 0));
    set(row, 1249, "attstattarget", I(-1));
    return row;
}

fn pgTypeRow(alloc: Allocator, args: struct {
    oid: Oid,
    name: []const u8,
    namespace: Oid,
    typrelid: Oid,
}) ![]Datum {
    const row = try makeRow(alloc, 1247);
    set(row, 1247, "oid", I(args.oid));
    set(row, 1247, "typname", S(args.name));
    set(row, 1247, "typnamespace", I(args.namespace));
    set(row, 1247, "typowner", I(catalog.BOOTSTRAP_SUPERUSERID));
    set(row, 1247, "typlen", I(-1));
    set(row, 1247, "typbyval", B(false));
    set(row, 1247, "typtype", S("c"));
    set(row, 1247, "typcategory", S("C"));
    set(row, 1247, "typispreferred", B(false));
    set(row, 1247, "typisdefined", B(true));
    set(row, 1247, "typdelim", S(","));
    set(row, 1247, "typrelid", I(args.typrelid));
    set(row, 1247, "typsubscript", I(0));
    set(row, 1247, "typelem", I(0));
    set(row, 1247, "typarray", I(0));
    set(row, 1247, "typinput", I(0));
    set(row, 1247, "typoutput", I(0));
    set(row, 1247, "typreceive", I(0));
    set(row, 1247, "typsend", I(0));
    set(row, 1247, "typmodin", I(0));
    set(row, 1247, "typmodout", I(0));
    set(row, 1247, "typanalyze", I(0));
    set(row, 1247, "typalign", S("d"));
    set(row, 1247, "typstorage", S("x"));
    set(row, 1247, "typnotnull", B(false));
    set(row, 1247, "typbasetype", I(0));
    set(row, 1247, "typtypmod", I(-1));
    set(row, 1247, "typndims", I(0));
    set(row, 1247, "typcollation", I(0));
    return row;
}

// ---------------------------------------------------------------------------
// CREATE TABLE
// ---------------------------------------------------------------------------

pub const ColumnSpec = struct {
    name: []const u8,
    type_oid: Oid,
    typmod: i32 = -1,
    not_null: bool = false,
    primary_key: bool = false,
    unique: bool = false,
};

pub const CreateTableOptions = struct {
    if_not_exists: bool = false,
};

/// CREATE TABLE. Returns the table OID. Inline PRIMARY KEY/UNIQUE
/// column flags and table-level keys (passed via `table_pk` /
/// `table_uniques` column-name lists) build indexes immediately.
pub fn createTable(
    db: *Database,
    schema: ?[]const u8,
    name: []const u8,
    columns: []const ColumnSpec,
    table_pk: []const []const u8,
    table_uniques: []const []const []const u8,
    options: CreateTableOptions,
) !Oid {
    const alloc = db.arenaAllocator();
    if (columns.len == 0)
        return elog.ereportError(.syntax_error, "CREATE TABLE requires at least one column", .{});
    for (columns, 0..) |c, i| {
        if (catalog.typeInfo(c.type_oid) == null)
            return elog.ereportError(elog.makeSqlstate("42704"), "type with OID {d} does not exist", .{c.type_oid});
        for (columns[0..i]) |prev| {
            if (std.mem.eql(u8, prev.name, c.name))
                return elog.ereportError(elog.makeSqlstate("42701"), "column \"{s}\" specified more than once", .{c.name});
        }
    }
    const namespace = if (schema) |s|
        (try db.namespaceByName(s)) orelse
            return elog.ereportError(elog.makeSqlstate("3F000"), "schema \"{s}\" does not exist", .{s})
    else
        catalog.PG_PUBLIC_NAMESPACE;

    if (try db.relationOidByName(namespace, name)) |existing| {
        if (options.if_not_exists) {
            try elog.elog(.NOTICE, "relation \"{s}\" already exists, skipping", .{name});
            return existing;
        }
        return elog.ereportError(.duplicate_table, "relation \"{s}\" already exists", .{name});
    }

    _ = try db.backend.ensureXid();
    const table_oid = try db.allocateOid();
    const rowtype_oid = try db.allocateOid();
    const loc = smgr_mod.RelFileLocator{ .db_oid = db.db_oid, .rel_oid = table_oid };
    try createRelationFile(db, loc);

    // Determine PK columns (table-level wins; inline flags otherwise).
    var pk_cols = std.ArrayList([]const u8).empty;
    defer pk_cols.deinit(alloc);
    if (table_pk.len > 0) {
        try pk_cols.appendSlice(alloc, table_pk);
    } else {
        for (columns) |c| if (c.primary_key) try pk_cols.append(alloc, c.name);
    }
    const isPkCol = struct {
        fn f(list: []const []const u8, n: []const u8) bool {
            for (list) |x| if (std.mem.eql(u8, x, n)) return true;
            return false;
        }
    }.f;

    _ = try db.catalogInsert(1259, try pgClassRow(alloc, .{
        .oid = table_oid,
        .name = name,
        .namespace = namespace,
        .reltype = rowtype_oid,
        .relam = catalog.HEAP_TABLE_AM_OID,
        .relfilenode = table_oid,
        .relkind = "r",
        .relnatts = @intCast(columns.len),
        .relhasindex = pk_cols.items.len > 0 or table_uniques.len > 0,
    }));
    _ = try db.catalogInsert(1247, try pgTypeRow(alloc, .{
        .oid = rowtype_oid,
        .name = name,
        .namespace = namespace,
        .typrelid = table_oid,
    }));
    for (columns, 0..) |c, i| {
        _ = try db.catalogInsert(1249, try pgAttributeRow(alloc, .{
            .attrelid = table_oid,
            .attname = c.name,
            .atttypid = c.type_oid,
            .attnum = @intCast(i + 1),
            .atttypmod = c.typmod,
            .attnotnull = c.not_null or isPkCol(pk_cols.items, c.name),
        }));
    }
    db.backend.commandCounterIncrement();
    try db.backend.registerInvalidation(db.db_oid, table_oid);

    if (pk_cols.items.len > 0) {
        _ = try createIndex(db, .{
            .table_oid = table_oid,
            .columns = try indexColumns(alloc, pk_cols.items),
            .unique = true,
            .primary_key = true,
        });
    }
    for (table_uniques) |uniq| {
        _ = try createIndex(db, .{
            .table_oid = table_oid,
            .columns = try indexColumns(alloc, uniq),
            .unique = true,
        });
    }
    for (columns) |c| {
        if (c.unique and !isPkCol(pk_cols.items, c.name)) {
            _ = try createIndex(db, .{
                .table_oid = table_oid,
                .columns = try indexColumns(alloc, &.{c.name}),
                .unique = true,
            });
        }
    }
    db.evictRelation(table_oid);
    return table_oid;
}

fn indexColumns(alloc: Allocator, names: []const []const u8) ![]IndexColumn {
    const cols = try alloc.alloc(IndexColumn, names.len);
    for (names, cols) |n, *c| c.* = .{ .name = n };
    return cols;
}

// ---------------------------------------------------------------------------
// CREATE INDEX / ADD PRIMARY KEY
// ---------------------------------------------------------------------------

pub const IndexColumn = struct {
    name: []const u8,
    desc: bool = false,
    nulls_first: ?bool = null,
};

pub const CreateIndexSpec = struct {
    /// Index name; null = default {table}_{cols}_key / {table}_pkey.
    name: ?[]const u8 = null,
    table_oid: Oid,
    columns: []const IndexColumn,
    unique: bool = false,
    primary_key: bool = false,
    constraint_name: ?[]const u8 = null,
    if_not_exists: bool = false,
    fillfactor: u32 = nbtree.BTREE_DEFAULT_FILLFACTOR,
};

pub fn createIndex(db: *Database, spec: CreateIndexSpec) !Oid {
    const alloc = db.arenaAllocator();
    const table = (try db.relationByOid(spec.table_oid)) orelse
        return elog.ereportError(.undefined_table, "relation with OID {d} does not exist", .{spec.table_oid});
    if (table.rd_rel.relkind != 'r')
        return elog.ereportError(.object_not_in_prerequisite_state, "\"{s}\" is not a table", .{table.rd_rel.relname});
    if (spec.primary_key and table.rd_pkindex != catalog.InvalidOid)
        return elog.ereportError(elog.makeSqlstate("42P16"), "multiple primary keys for table \"{s}\" are not allowed", .{table.rd_rel.relname});
    if (spec.columns.len == 0 or spec.columns.len > nbtree.INDEX_MAX_KEYS)
        return elog.ereportError(.program_limit_exceeded, "cannot use more than {d} columns in an index", .{nbtree.INDEX_MAX_KEYS});

    // Resolve key columns against the tuple descriptor.
    const key_atts = try alloc.alloc(i16, spec.columns.len);
    defer alloc.free(key_atts);
    const key_types = try alloc.alloc(Oid, spec.columns.len);
    defer alloc.free(key_types);
    for (spec.columns, 0..) |kc, i| {
        var found: ?relcache.AttrDesc = null;
        for (table.rd_att.attrs) |attr| {
            if (!attr.attisdropped and std.mem.eql(u8, attr.attname, kc.name)) found = attr;
        }
        const attr = found orelse
            return elog.ereportError(.undefined_column, "column \"{s}\" does not exist", .{kc.name});
        key_atts[i] = attr.attnum;
        key_types[i] = attr.atttypid;
    }

    // Index name.
    var name_buf: [128]u8 = undefined;
    const index_name = spec.name orelse blk: {
        if (spec.primary_key) {
            break :blk try std.fmt.bufPrint(&name_buf, "{s}_pkey", .{table.rd_rel.relname});
        }
        var w: std.Io.Writer = .fixed(&name_buf);
        try w.print("{s}", .{table.rd_rel.relname});
        for (spec.columns) |kc| try w.print("_{s}", .{kc.name});
        try w.print("_key", .{});
        break :blk w.buffered();
    };
    if (try db.relationOidByName(table.rd_rel.relnamespace, index_name)) |existing| {
        if (spec.if_not_exists) {
            try elog.elog(.NOTICE, "relation \"{s}\" already exists, skipping", .{index_name});
            return existing;
        }
        return elog.ereportError(.duplicate_table, "relation \"{s}\" already exists", .{index_name});
    }

    _ = try db.backend.ensureXid();
    const index_oid = try db.allocateOid();
    const loc = smgr_mod.RelFileLocator{ .db_oid = db.db_oid, .rel_oid = index_oid };
    try createRelationFile(db, loc);

    _ = try db.catalogInsert(1259, try pgClassRow(alloc, .{
        .oid = index_oid,
        .name = index_name,
        .namespace = table.rd_rel.relnamespace,
        .relam = catalog.BTREE_AM_OID,
        .relfilenode = index_oid,
        .relkind = "i",
        .relnatts = @intCast(spec.columns.len),
    }));
    for (spec.columns, 0..) |kc, i| {
        _ = try db.catalogInsert(1249, try pgAttributeRow(alloc, .{
            .attrelid = index_oid,
            .attname = kc.name,
            .atttypid = key_types[i],
            .attnum = @intCast(i + 1),
            .attnotnull = spec.primary_key,
        }));
    }
    {
        const row = try makeRow(alloc, 2610);
        set(row, 2610, "indexrelid", I(index_oid));
        set(row, 2610, "indrelid", I(spec.table_oid));
        set(row, 2610, "indnatts", I(@intCast(spec.columns.len)));
        set(row, 2610, "indnkeyatts", I(@intCast(spec.columns.len)));
        set(row, 2610, "indisunique", B(spec.unique or spec.primary_key));
        set(row, 2610, "indnullsnotdistinct", B(false));
        set(row, 2610, "indisprimary", B(spec.primary_key));
        set(row, 2610, "indisexclusion", B(false));
        set(row, 2610, "indimmediate", B(true));
        set(row, 2610, "indisclustered", B(false));
        set(row, 2610, "indisvalid", B(true));
        set(row, 2610, "indcheckxmin", B(false));
        set(row, 2610, "indisready", B(true));
        set(row, 2610, "indislive", B(true));
        set(row, 2610, "indisreplident", B(false));
        set(row, 2610, "indkey", S(try ca.encodeInt2Vector(alloc, key_atts)));
        const collations = try alloc.alloc(Oid, spec.columns.len);
        defer alloc.free(collations);
        const opclasses = try alloc.alloc(Oid, spec.columns.len);
        defer alloc.free(opclasses);
        const options = try alloc.alloc(i16, spec.columns.len);
        defer alloc.free(options);
        for (spec.columns, 0..) |kc, i| {
            collations[i] = if (key_types[i] == types.TEXTOID or key_types[i] == types.VARCHAROID or
                key_types[i] == types.BPCHAROID or key_types[i] == types.NAMEOID)
                catalog.DEFAULT_COLLATION_OID
            else
                0;
            opclasses[i] = 0; // default btree opclass; OID not seeded in v1
            var opt: i16 = 0;
            if (kc.desc) opt |= 1; // INDOPTION_DESC
            const nulls_first = kc.nulls_first orelse kc.desc;
            if (nulls_first) opt |= 2; // INDOPTION_NULLS_FIRST
            options[i] = opt;
        }
        set(row, 2610, "indcollation", S(try ca.encodeOidVector(alloc, collations)));
        set(row, 2610, "indclass", S(try ca.encodeOidVector(alloc, opclasses)));
        set(row, 2610, "indoption", S(try ca.encodeInt2Vector(alloc, options)));
        _ = try db.catalogInsert(2610, row);
    }
    if (spec.primary_key or spec.unique) {
        const con_oid = try db.allocateOid();
        const row = try makeRow(alloc, 2606);
        set(row, 2606, "oid", I(con_oid));
        set(row, 2606, "conname", S(spec.constraint_name orelse index_name));
        set(row, 2606, "connamespace", I(table.rd_rel.relnamespace));
        set(row, 2606, "contype", S(if (spec.primary_key) "p" else "u"));
        set(row, 2606, "condeferrable", B(false));
        set(row, 2606, "condeferred", B(false));
        set(row, 2606, "conenforced", B(true));
        set(row, 2606, "convalidated", B(true));
        set(row, 2606, "conrelid", I(spec.table_oid));
        set(row, 2606, "contypid", I(0));
        set(row, 2606, "conindid", I(index_oid));
        set(row, 2606, "conparentid", I(0));
        set(row, 2606, "confrelid", I(0));
        set(row, 2606, "confupdtype", S("\x00"));
        set(row, 2606, "confdeltype", S("\x00"));
        set(row, 2606, "confmatchtype", S("\x00"));
        set(row, 2606, "conislocal", B(true));
        set(row, 2606, "coninhcount", I(0));
        set(row, 2606, "connoinherit", B(false));
        set(row, 2606, "conperiod", B(false));
        _ = try db.catalogInsert(2606, row);
    }

    // Table pg_class.relhasindex = true; PK columns become NOT NULL.
    {
        const rows = try db.catalogCollect(1259, "oid", spec.table_oid);
        if (rows.len > 0 and !get(rows[0].values, 1259, "relhasindex").bool) {
            set(rows[0].values, 1259, "relhasindex", B(true));
            try db.catalogUpdate(1259, rows[0].tid, rows[0].values);
        }
    }
    if (spec.primary_key) {
        const rows = try db.catalogCollect(1249, "attrelid", spec.table_oid);
        for (rows) |r| {
            const attnum: i16 = @intCast(get(r.values, 1249, "attnum").int);
            for (key_atts) |ka| {
                if (ka == attnum and !get(r.values, 1249, "attnotnull").bool) {
                    set(r.values, 1249, "attnotnull", B(true));
                    try db.catalogUpdate(1249, r.tid, r.values);
                }
            }
        }
    }
    db.backend.commandCounterIncrement();

    // Build the index over existing heap tuples (SnapshotSelf).
    const entries = try collectBuildEntries(db, table, key_atts);
    const key_cols = try alloc.alloc(nbtree.KeyColumn, spec.columns.len);
    defer alloc.free(key_cols);
    for (spec.columns, 0..) |kc, i|
        key_cols[i] = .{ .type_oid = key_types[i], .desc = kc.desc, .nulls_first = kc.nulls_first };
    const desc = nbtree.IndexDesc{
        .loc = loc,
        .keys = key_cols,
        .unique = spec.unique or spec.primary_key,
        .fillfactor = spec.fillfactor,
    };
    const env = nbtree.Env{
        .pool = &db.cluster.pool,
        .wal = db.cluster.wal,
        .alloc = alloc,
        .xid = db.backend.xid,
        .redo_lsn = db.cluster.heap.redo_lsn.load(.acquire),
    };
    nbtree.btbuild(env, desc, entries, null) catch |err| switch (err) {
        error.UniqueViolation => return elog.ereportError(
            .unique_violation,
            "could not create unique index \"{s}\"",
            .{index_name},
        ),
        error.IndexRowTooBig => return elog.ereportError(
            .program_limit_exceeded,
            "index row size exceeds maximum {d} for index \"{s}\"",
            .{ nbtree.BTMaxItemSize, index_name },
        ),
        else => return err,
    };

    // Index statistics in pg_class.
    {
        const nblocks = db.cluster.smgr.nblocks(loc, .main) catch 0;
        const rows = try db.catalogCollect(1259, "oid", index_oid);
        if (rows.len > 0) {
            set(rows[0].values, 1259, "relpages", I(nblocks));
            set(rows[0].values, 1259, "reltuples", Datum.fromFloat(@floatFromInt(entries.len)));
            try db.catalogUpdate(1259, rows[0].tid, rows[0].values);
        }
    }
    db.backend.commandCounterIncrement();
    try db.backend.registerInvalidation(db.db_oid, index_oid);
    try db.backend.registerInvalidation(db.db_oid, spec.table_oid);
    db.evictRelation(spec.table_oid);
    db.evictRelation(index_oid);
    return index_oid;
}

fn collectBuildEntries(
    db: *Database,
    table: *const relcache.Relation,
    key_atts: []const i16,
) ![]nbtree.BuildEntry {
    const alloc = db.arenaAllocator();
    var arena = std.heap.ArenaAllocator.init(alloc);
    // Entries/values must outlive btbuild only; caller frees via
    // arena leak into db arena instead (DDL-rate, bounded).
    arena.deinit();
    const a = db.arena.allocator();
    var entries = std.ArrayList(nbtree.BuildEntry).empty;
    const hrel = try db.heapRel(table);
    var scan = try heapam.heapBeginScan(&db.cluster.heap, hrel, null, db.backend.txnCtx(), .self);
    defer scan.deinit();
    while (try scan.getNext()) |tid| {
        const values = try a.alloc(Datum, key_atts.len);
        for (key_atts, values) |att, *out|
            out.* = try scan.values[@intCast(att - 1)].dupe(a);
        try entries.append(a, .{
            .values = values,
            .tid = .{ .block = tid.block, .offset = tid.offset },
        });
    }
    return entries.items;
}

/// ALTER TABLE ... ADD PRIMARY KEY (cols).
pub fn alterTableAddPrimaryKey(
    db: *Database,
    schema: ?[]const u8,
    table_name: []const u8,
    columns: []const []const u8,
    constraint_name: ?[]const u8,
) !Oid {
    const table = (try db.relationByName(schema, table_name)) orelse
        return elog.ereportError(.undefined_table, "relation \"{s}\" does not exist", .{table_name});
    return createIndex(db, .{
        .table_oid = table.rd_id,
        .columns = try indexColumns(db.arenaAllocator(), columns),
        .unique = true,
        .primary_key = true,
        .constraint_name = constraint_name,
    });
}

// ---------------------------------------------------------------------------
// DROP TABLE / DROP INDEX
// ---------------------------------------------------------------------------

fn deleteCatalogRows(db: *Database, cat_oid: Oid, match_col: []const u8, match_oid: Oid) !void {
    const rows = try db.catalogCollect(cat_oid, match_col, match_oid);
    for (rows) |r| try db.catalogDelete(cat_oid, r.tid);
    // Own deletes are visible to SnapshotSelf until CCI; advance so
    // later collects in this DDL don't re-delete the same rows.
    if (rows.len > 0) db.backend.commandCounterIncrement();
}

fn dropIndexInternal(db: *Database, index_oid: Oid) !void {
    const rel = (try db.relationByOid(index_oid)) orelse return;
    const loc = db.locatorFor(rel);
    try deleteCatalogRows(db, 2610, "indexrelid", index_oid);
    try deleteCatalogRows(db, 2606, "conindid", index_oid);
    try deleteCatalogRows(db, 1249, "attrelid", index_oid);
    try deleteCatalogRows(db, 1259, "oid", index_oid);
    try db.backend.registerPendingDelete(loc);
    try db.backend.registerInvalidation(db.db_oid, index_oid);
    db.evictRelation(index_oid);
}

pub fn dropTable(db: *Database, schema: ?[]const u8, name: []const u8, if_exists: bool) !void {
    const table = (try db.relationByName(schema, name)) orelse {
        if (if_exists) {
            try elog.elog(.NOTICE, "table \"{s}\" does not exist, skipping", .{name});
            return;
        }
        return elog.ereportError(.undefined_table, "table \"{s}\" does not exist", .{name});
    };
    if (table.rd_rel.relkind != 'r')
        return elog.ereportError(.object_not_in_prerequisite_state, "\"{s}\" is not a table", .{name});
    _ = try db.backend.ensureXid();
    const table_oid = table.rd_id;
    const loc = db.locatorFor(table);
    // Indexes first (their catalog rows reference the table).
    const index_oids = try db.arenaAllocator().dupe(Oid, table.rd_indexlist);
    for (index_oids) |idx| try dropIndexInternal(db, idx);
    try deleteCatalogRows(db, 2606, "conrelid", table_oid);
    try deleteCatalogRows(db, 1249, "attrelid", table_oid);
    try deleteCatalogRows(db, 1247, "typrelid", table_oid);
    try deleteCatalogRows(db, 1259, "oid", table_oid);
    try db.backend.registerPendingDelete(loc);
    try db.backend.registerInvalidation(db.db_oid, table_oid);
    db.backend.commandCounterIncrement();
    db.evictRelation(table_oid);
}

pub fn dropIndex(db: *Database, schema: ?[]const u8, name: []const u8, if_exists: bool) !void {
    const rel = (try db.relationByName(schema, name)) orelse {
        if (if_exists) {
            try elog.elog(.NOTICE, "index \"{s}\" does not exist, skipping", .{name});
            return;
        }
        return elog.ereportError(.undefined_table, "index \"{s}\" does not exist", .{name});
    };
    if (rel.rd_rel.relkind != 'i')
        return elog.ereportError(.object_not_in_prerequisite_state, "\"{s}\" is not an index", .{name});
    _ = try db.backend.ensureXid();
    // Find owning table to maintain relhasindex.
    var owner: Oid = catalog.InvalidOid;
    {
        const rows = try db.catalogCollect(2610, "indexrelid", rel.rd_id);
        if (rows.len > 0) owner = @intCast(get(rows[0].values, 2610, "indrelid").int);
    }
    try dropIndexInternal(db, rel.rd_id);
    db.backend.commandCounterIncrement();
    if (owner != catalog.InvalidOid) {
        const remaining = try db.catalogCollect(2610, "indrelid", owner);
        if (remaining.len == 0) {
            const rows = try db.catalogCollect(1259, "oid", owner);
            if (rows.len > 0 and get(rows[0].values, 1259, "relhasindex").bool) {
                set(rows[0].values, 1259, "relhasindex", B(false));
                try db.catalogUpdate(1259, rows[0].tid, rows[0].values);
                db.backend.commandCounterIncrement();
            }
        }
        try db.backend.registerInvalidation(db.db_oid, owner);
        db.evictRelation(owner);
    }
}

// ---------------------------------------------------------------------------
// CREATE DATABASE (template file copy)
// ---------------------------------------------------------------------------

fn copyDatabaseDir(alloc: Allocator, src_dir: []const u8, dst_dir: []const u8) !void {
    const src_z = try std.posix.toPosixPath(src_dir);
    const dst_z = try std.posix.toPosixPath(dst_dir);
    _ = linux.mkdir(&dst_z, 0o700);
    const fd_rc = linux.openat(linux.AT.FDCWD, &src_z, .{ .ACCMODE = .RDONLY, .DIRECTORY = true }, 0);
    if (linux.errno(fd_rc) != .SUCCESS) return error.IoError;
    const fd: i32 = @intCast(fd_rc);
    defer _ = linux.close(fd);
    var buf: [8192]u8 align(8) = undefined;
    while (true) {
        const n = linux.getdents64(fd, &buf, buf.len);
        if (linux.errno(n) != .SUCCESS) return error.IoError;
        if (n == 0) break;
        var off: usize = 0;
        while (off < n) {
            const reclen = std.mem.readInt(u16, buf[off + 16 ..][0..2], .little);
            const dtype = buf[off + 18];
            const name = std.mem.sliceTo(buf[off + 19 ..], 0);
            off += reclen;
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) continue;
            if (dtype != 8 and dtype != 0) continue; // regular files only (flat layout)
            const src_path = try std.fmt.allocPrint(alloc, "{s}/{s}", .{ src_dir, name });
            defer alloc.free(src_path);
            const dst_path = try std.fmt.allocPrint(alloc, "{s}/{s}", .{ dst_dir, name });
            defer alloc.free(dst_path);
            try copyFile(src_path, dst_path);
        }
    }
    // fsync destination directory.
    const dfd_rc = linux.openat(linux.AT.FDCWD, &dst_z, .{ .ACCMODE = .RDONLY, .DIRECTORY = true }, 0);
    if (linux.errno(dfd_rc) == .SUCCESS) {
        _ = linux.fsync(@intCast(dfd_rc));
        _ = linux.close(@intCast(dfd_rc));
    }
}

fn copyFile(src_path: []const u8, dst_path: []const u8) !void {
    const src_z = try std.posix.toPosixPath(src_path);
    const dst_z = try std.posix.toPosixPath(dst_path);
    const sfd_rc = linux.openat(linux.AT.FDCWD, &src_z, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(sfd_rc) != .SUCCESS) return error.IoError;
    const sfd: i32 = @intCast(sfd_rc);
    defer _ = linux.close(sfd);
    const dfd_rc = linux.openat(linux.AT.FDCWD, &dst_z, .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true }, 0o600);
    if (linux.errno(dfd_rc) != .SUCCESS) return error.IoError;
    const dfd: i32 = @intCast(dfd_rc);
    defer _ = linux.close(dfd);
    var buf: [65536]u8 = undefined;
    while (true) {
        const n = linux.read(sfd, &buf, buf.len);
        if (linux.errno(n) != .SUCCESS) return error.IoError;
        if (n == 0) break;
        var written: usize = 0;
        while (written < n) {
            const w = linux.write(dfd, buf[written..].ptr, n - written);
            if (linux.errno(w) != .SUCCESS) return error.IoError;
            written += w;
        }
    }
    _ = linux.fsync(dfd);
}

/// CREATE DATABASE name [TEMPLATE template]. Not allowed inside an
/// explicit transaction block (PostgreSQL rule). The template
/// directory is copied file-by-file after an RM_DBASE
/// CREATE_FILE_COPY record is WAL-logged and flushed, so crash
/// recovery re-copies (redo dbaseRedo). Caller must ensure no other
/// backend is actively writing the template (template1 normally
/// idle); buffer pool is flushed before copying.
pub fn createDatabase(db: *Database, name: []const u8, template_name: []const u8) !Oid {
    const alloc = db.arenaAllocator();
    if (db.backend.inExplicitBlock())
        return elog.ereportError(.active_sql_transaction, "CREATE DATABASE cannot run inside a transaction block", .{});
    if (try db.databaseByName(name) != null)
        return elog.ereportError(.duplicate_database, "database \"{s}\" already exists", .{name});
    const template = (try db.databaseByName(template_name)) orelse
        return elog.ereportError(elog.makeSqlstate("3D000"), "template database \"{s}\" does not exist", .{template_name});

    _ = try db.backend.ensureXid();
    const new_oid = try db.allocateOid();

    // pg_database row: copy of template row with new oid/name.
    const rows = try db.catalogCollect(1262, "oid", template.oid);
    if (rows.len == 0)
        return elog.ereportError(.internal_error, "template database row missing", .{});
    const row = rows[0].values;
    set(row, 1262, "oid", I(new_oid));
    set(row, 1262, "datname", S(name));
    set(row, 1262, "datistemplate", B(false));
    set(row, 1262, "datallowconn", B(true));
    _ = try db.catalogInsert(1262, row);
    db.backend.commandCounterIncrement();

    // WAL first (redo re-copies), flush, then copy files.
    var payload: [16]u8 = undefined;
    std.mem.writeInt(u32, payload[0..4], new_oid, .little);
    std.mem.writeInt(u32, payload[4..8], smgr_mod.DEFAULTTABLESPACE_OID, .little);
    std.mem.writeInt(u32, payload[8..12], template.oid, .little);
    std.mem.writeInt(u32, payload[12..16], smgr_mod.DEFAULTTABLESPACE_OID, .little);
    const end_lsn = try db.cluster.walInsertMain(.dbase, XLOG_DBASE_CREATE_FILE_COPY, db.backend.xid, &payload);
    try db.cluster.wal.flush(end_lsn);
    _ = try db.cluster.pool.flushAllBuffers();

    const src_dir = try std.fmt.allocPrint(alloc, "{s}/base/{d}", .{ db.cluster.data_dir, template.oid });
    defer alloc.free(src_dir);
    const dst_dir = try std.fmt.allocPrint(alloc, "{s}/base/{d}", .{ db.cluster.data_dir, new_oid });
    defer alloc.free(dst_dir);
    try copyDatabaseDir(alloc, src_dir, dst_dir);
    try db.backend.registerInvalidation(0, 1262);
    return new_oid;
}

// ---------------------------------------------------------------------------
// TRUNCATE
// ---------------------------------------------------------------------------

/// TRUNCATE one table: new relfilenode for heap and each index,
/// old files pending-delete, XLOG_HEAP_TRUNCATE record. (Redo reads
/// the record's relids as relfilenumbers; we log the new
/// relfilenodes, whose files are already empty — see redo.zig note.)
pub fn truncateTable(db: *Database, schema: ?[]const u8, name: []const u8) !void {
    const table = (try db.relationByName(schema, name)) orelse
        return elog.ereportError(.undefined_table, "relation \"{s}\" does not exist", .{name});
    if (table.rd_rel.relkind != 'r')
        return elog.ereportError(.object_not_in_prerequisite_state, "\"{s}\" is not a table", .{name});
    _ = try db.backend.ensureXid();
    const alloc = db.arenaAllocator();
    var new_filenodes = std.ArrayList(Oid).empty;
    defer new_filenodes.deinit(alloc);

    const targets = try alloc.alloc(Oid, 1 + table.rd_indexlist.len);
    defer alloc.free(targets);
    targets[0] = table.rd_id;
    @memcpy(targets[1..], table.rd_indexlist);

    for (targets) |rel_oid| {
        const rel = (try db.relationByOid(rel_oid)).?;
        const old_loc = db.locatorFor(rel);
        const new_filenode = try db.allocateOid();
        const new_loc = smgr_mod.RelFileLocator{ .db_oid = db.db_oid, .rel_oid = new_filenode };
        try createRelationFile(db, new_loc);
        if (rel.rd_rel.relkind == 'i') {
            // Empty btree in the new file.
            const desc = try indexDescFor(db, rel, new_loc);
            const env = nbtree.Env{
                .pool = &db.cluster.pool,
                .wal = db.cluster.wal,
                .alloc = alloc,
                .xid = db.backend.xid,
                .redo_lsn = db.cluster.heap.redo_lsn.load(.acquire),
            };
            try nbtree.createEmptyIndex(env, desc);
        }
        const rows = try db.catalogCollect(1259, "oid", rel_oid);
        if (rows.len > 0) {
            set(rows[0].values, 1259, "relfilenode", I(new_filenode));
            set(rows[0].values, 1259, "relpages", I(0));
            set(rows[0].values, 1259, "reltuples", Datum.fromFloat(-1));
            set(rows[0].values, 1259, "relallvisible", I(0));
            set(rows[0].values, 1259, "relallfrozen", I(0));
            try db.catalogUpdate(1259, rows[0].tid, rows[0].values);
        }
        try db.backend.registerPendingDelete(old_loc);
        try db.backend.registerInvalidation(db.db_oid, rel_oid);
        try new_filenodes.append(alloc, new_filenode);
        db.evictRelation(rel_oid);
    }

    // xl_heap_truncate: dbId, nrelids, flags, relids[].
    const payload = try alloc.alloc(u8, 9 + 4 * new_filenodes.items.len);
    defer alloc.free(payload);
    std.mem.writeInt(u32, payload[0..4], db.db_oid, .little);
    std.mem.writeInt(u32, payload[4..8], @intCast(new_filenodes.items.len), .little);
    payload[8] = 0;
    for (new_filenodes.items, 0..) |fn_, i|
        std.mem.writeInt(u32, payload[9 + 4 * i ..][0..4], fn_, .little);
    _ = try db.cluster.walInsertMain(.heap, XLOG_HEAP_TRUNCATE, db.backend.xid, payload);
    db.backend.commandCounterIncrement();
}

/// Rebuild an nbtree.IndexDesc for an existing index relation.
pub fn indexDescFor(db: *Database, index_rel: *const relcache.Relation, loc: smgr_mod.RelFileLocator) !nbtree.IndexDesc {
    const a = db.arena.allocator();
    const rows = try db.catalogCollect(2610, "indexrelid", index_rel.rd_id);
    if (rows.len == 0)
        return elog.ereportError(.internal_error, "pg_index row missing for index {d}", .{index_rel.rd_id});
    const row = rows[0].values;
    const indkey = try ca.decodeInt2Vector(a, get(row, 2610, "indkey").bytes);
    const indoption = try ca.decodeInt2Vector(a, get(row, 2610, "indoption").bytes);
    const table_oid: Oid = @intCast(get(row, 2610, "indrelid").int);
    const table = (try db.relationByOid(table_oid)).?;
    const keys = try a.alloc(nbtree.KeyColumn, indkey.len);
    for (indkey, 0..) |attnum, i| {
        var type_oid: Oid = types.INT4OID;
        for (table.rd_att.attrs) |attr| {
            if (attr.attnum == attnum) type_oid = attr.atttypid;
        }
        const opt: i16 = if (i < indoption.len) indoption[i] else 0;
        keys[i] = .{
            .type_oid = type_oid,
            .desc = opt & 1 != 0,
            .nulls_first = opt & 2 != 0,
        };
    }
    return .{
        .loc = loc,
        .keys = keys,
        .unique = get(row, 2610, "indisunique").bool,
    };
}

// ---------------------------------------------------------------------------
// VACUUM / ANALYZE
// ---------------------------------------------------------------------------

/// VACUUM [ANALYZE] / ANALYZE for the named tables (empty = all user
/// tables in this database). Phase 5: two-pass lazy vacuum
/// (vacuum.zig: prune/mark-dead/freeze/VM, index bulk delete, heap
/// cleanup) and sampling ANALYZE storing per-column statistics in
/// the in-memory stats store for the planner. pg_class
/// relpages/reltuples/relallvisible/relallfrozen/relfrozenxid are
/// updated from the vacuum/analyze results. VACUUM cannot run
/// inside an explicit transaction block (PostgreSQL rule); ANALYZE
/// can.
pub fn vacuumAnalyze(
    db: *Database,
    tables: []const []const u8,
    do_vacuum: bool,
    do_analyze: bool,
) !void {
    if (do_vacuum and db.backend.inExplicitBlock())
        return elog.ereportError(.active_sql_transaction, "VACUUM cannot run inside a transaction block", .{});
    const alloc = db.arenaAllocator();
    var targets = std.ArrayList(Oid).empty;
    defer targets.deinit(alloc);
    if (tables.len > 0) {
        for (tables) |name| {
            const rel = (try db.relationByName(null, name)) orelse
                return elog.ereportError(.undefined_table, "relation \"{s}\" does not exist", .{name});
            try targets.append(alloc, rel.rd_id);
        }
    } else {
        const Ctx = struct {
            list: *std.ArrayList(Oid),
            alloc: Allocator,
            fn cb(ctx: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                const kind = get(values, 1259, "relkind");
                if (kind.isNull() or kind.bytes.len == 0 or kind.bytes[0] != 'r') return;
                if (get(values, 1259, "relisshared").bool) return;
                try ctx.list.append(ctx.alloc, @intCast(get(values, 1259, "oid").int));
            }
        };
        var ctx = Ctx{ .list = &targets, .alloc = alloc };
        try db.scanCatalog(1259, &ctx, Ctx.cb);
    }

    if (do_vacuum) _ = try db.backend.ensureXid();
    db.cluster.refreshOldestXmin();
    for (targets.items) |rel_oid| {
        const rel = (try db.relationByOid(rel_oid)) orelse continue;
        if (rel.rd_rel.relkind != 'r') continue;
        const hrel = try db.heapRel(rel);
        var vac_result: ?vacuum.Result = null;
        if (do_vacuum) {
            // Index descriptors for pass 2 (btbulkdelete).
            var indexes = std.ArrayList(nbtree.IndexDesc).empty;
            defer indexes.deinit(alloc);
            for (rel.rd_indexlist) |idx_oid| {
                const idx_rel = (try db.relationByOid(idx_oid)) orelse continue;
                try indexes.append(alloc, try indexDescFor(db, idx_rel, db.locatorFor(idx_rel)));
            }
            vac_result = try vacuum.vacuumRelation(
                &db.cluster.heap, hrel, indexes.items, db.backend.txnCtx(), .{},
            );
            vacuum.noteVacuumed(db.db_oid, rel_oid, vac_result.?.live_tuples);
        }
        var ana_result: ?vacuum.AnalyzeResult = null;
        if (do_analyze) {
            const snapshot = try db.backend.getSnapshot();
            ana_result = try vacuum.analyzeRelation(
                &db.cluster.heap, hrel, snapshot, db.backend.txnCtx(), 10000,
            );
            vacuum.storeStats(db.db_oid, rel_oid, ana_result.?.stats);
            db.cluster.heap.alloc.free(ana_result.?.stats); // storeStats copies
            vacuum.noteAnalyzed(db.db_oid, rel_oid, ana_result.?.live_tuples);
        }
        // pg_class statistics update.
        const rows = try db.catalogCollect(1259, "oid", rel_oid);
        if (rows.len > 0) {
            const row = rows[0].values;
            if (vac_result) |vr| {
                set(row, 1259, "relpages", I(vr.pages));
                set(row, 1259, "reltuples", Datum.fromFloat(@floatFromInt(vr.live_tuples)));
                set(row, 1259, "relallvisible", I(vr.all_visible_pages));
                set(row, 1259, "relallfrozen", I(vr.all_frozen_pages));
                const old_frozen: u32 = @intCast(get(row, 1259, "relfrozenxid").int);
                // relfrozenxid never moves backwards.
                const new_frozen = if (@import("../access/transam/xid.zig").transactionIdPrecedes(old_frozen, vr.relfrozenxid))
                    vr.relfrozenxid
                else
                    old_frozen;
                set(row, 1259, "relfrozenxid", I(new_frozen));
            }
            if (ana_result) |ar| {
                set(row, 1259, "relpages", I(ar.pages));
                set(row, 1259, "reltuples", Datum.fromFloat(@floatFromInt(ar.live_tuples)));
            }
            try db.catalogUpdate(1259, rows[0].tid, row);
        }
        try db.backend.registerInvalidation(db.db_oid, rel_oid);
        db.evictRelation(rel_oid);
        db.backend.commandCounterIncrement();
    }
}

/// Autovacuum hooks bound to one Database session (the coordinator
/// owns the session and the thread lifecycle; the worker thread
/// must be the session's only user while running). list_relations
/// reports user tables in this database with pg_class reltuples and
/// the stats-lite counters; vacuum/analyze run as their own
/// implicit transactions via the backend statement protocol.
pub const AutovacuumBinding = struct {
    db: *Database,

    pub fn hooks(self: *AutovacuumBinding) autovacuum.Hooks {
        return .{
            .ctx = self,
            .list_relations = listRelations,
            .vacuum_relation = vacuumOne,
            .analyze_relation = analyzeOne,
        };
    }

    fn listRelations(ctx: *anyopaque, alloc: Allocator) anyerror![]autovacuum.RelStats {
        const self: *AutovacuumBinding = @ptrCast(@alignCast(ctx));
        const db = self.db;
        var out = std.ArrayList(autovacuum.RelStats).empty;
        const Ctx = struct {
            db: *Database,
            out: *std.ArrayList(autovacuum.RelStats),
            alloc: Allocator,
            fn cb(c: *@This(), values: []const Datum, _: heapam.ItemPointer) !void {
                const kind = get(values, 1259, "relkind");
                if (kind.isNull() or kind.bytes.len == 0 or kind.bytes[0] != 'r') return;
                if (get(values, 1259, "relisshared").bool) return;
                const oid: Oid = @intCast(get(values, 1259, "oid").int);
                const counter = vacuum.counterFor(c.db.db_oid, oid);
                try c.out.append(c.alloc, .{
                    .db_oid = c.db.db_oid,
                    .rel_oid = oid,
                    .reltuples = get(values, 1259, "reltuples").asFloat(),
                    .n_dead = counter.n_dead,
                    .n_mod_since_analyze = counter.n_mod_since_analyze,
                });
            }
        };
        var c = Ctx{ .db = db, .out = &out, .alloc = alloc };
        try db.backend.statementBegin();
        defer db.backend.statementEnd() catch {};
        try db.scanCatalog(1259, &c, Ctx.cb);
        return out.toOwnedSlice(alloc);
    }

    fn runOne(ctx: *anyopaque, rel_oid: u32, do_vacuum: bool, do_analyze: bool) anyerror!void {
        const self: *AutovacuumBinding = @ptrCast(@alignCast(ctx));
        const db = self.db;
        try db.backend.statementBegin();
        const rel = (try db.relationByOid(rel_oid)) orelse {
            try db.backend.statementEnd();
            return;
        };
        const name = try db.arenaAllocator().dupe(u8, rel.rd_rel.relname);
        errdefer db.backend.statementError() catch {};
        try vacuumAnalyze(db, &.{name}, do_vacuum, do_analyze);
        try db.backend.statementEnd();
    }
    fn vacuumOne(ctx: *anyopaque, _: u32, rel_oid: u32) anyerror!void {
        return runOne(ctx, rel_oid, true, false);
    }
    fn analyzeOne(ctx: *anyopaque, _: u32, rel_oid: u32) anyerror!void {
        return runOne(ctx, rel_oid, false, true);
    }
};

// ---------------------------------------------------------------------------
// Parse-tree adapters
// ---------------------------------------------------------------------------

fn resolveTypeName(db: *Database, tn: *parse.TypeName) !struct { oid: Oid, typmod: i32 } {
    if (tn.array_bounds > 0)
        return elog.ereportError(.feature_not_supported, "array types are not supported", .{});
    if (tn.names.len == 0)
        return elog.ereportError(.syntax_error, "missing type name", .{});
    const name = tn.names[tn.names.len - 1];
    var typmod: i32 = -1;
    var mod_val: ?i64 = null;
    if (tn.typmods.len > 0) {
        const node = tn.typmods[0];
        if (node.* == .a_const and node.a_const.val == .ival)
            mod_val = node.a_const.val.ival;
    }
    // float(p): p < 25 -> real, else double precision.
    if (std.ascii.eqlIgnoreCase(name, "float")) {
        const p = mod_val orelse 53;
        return .{ .oid = if (p < 25) types.FLOAT4OID else types.FLOAT8OID, .typmod = -1 };
    }
    const row = (try db.typeByName(name)) orelse
        return elog.ereportError(elog.makeSqlstate("42704"), "type \"{s}\" does not exist", .{name});
    if (mod_val) |m| {
        switch (row.oid) {
            types.VARCHAROID, types.BPCHAROID => {
                if (m < 0 or m > 10_485_760)
                    return elog.ereportError(.program_limit_exceeded, "length for type {s} must be at least 0", .{name});
                typmod = @intCast(m + 4); // VARHDRSZ
            },
            types.TIMESTAMPOID, types.TIMESTAMPTZOID => {
                if (m < 0 or m > 6)
                    return elog.ereportError(.program_limit_exceeded, "precision for type {s} must be between 0 and 6", .{name});
                typmod = @intCast(m);
            },
            else => {},
        }
    }
    return .{ .oid = row.oid, .typmod = typmod };
}

pub fn createTableStmt(db: *Database, stmt: *parse.CreateStmt) !Oid {
    if (stmt.temp or stmt.unlogged)
        return elog.ereportError(.feature_not_supported, "temporary/unlogged tables are not supported", .{});
    const alloc = db.arenaAllocator();
    var columns = std.ArrayList(ColumnSpec).empty;
    defer columns.deinit(alloc);
    var table_pk: []const []const u8 = &.{};
    var table_uniques = std.ArrayList([]const []const u8).empty;
    defer table_uniques.deinit(alloc);
    for (stmt.table_elts) |elt| {
        switch (elt.*) {
            .column_def => |cd| {
                const t = try resolveTypeName(db, cd.type_name);
                var spec = ColumnSpec{ .name = cd.colname, .type_oid = t.oid, .typmod = t.typmod };
                for (cd.constraints) |con_node| {
                    const con = con_node.constraint;
                    switch (con.contype) {
                        .not_null => spec.not_null = true,
                        .primary_key => spec.primary_key = true,
                        .unique => spec.unique = true,
                        .null_constraint => {},
                        .default, .check => return elog.ereportError(
                            .feature_not_supported,
                            "DEFAULT/CHECK constraints are not supported",
                            .{},
                        ),
                    }
                }
                try columns.append(alloc, spec);
            },
            .constraint => |con| {
                switch (con.contype) {
                    .primary_key => table_pk = con.keys,
                    .unique => try table_uniques.append(alloc, con.keys),
                    else => return elog.ereportError(
                        .feature_not_supported,
                        "constraint type is not supported",
                        .{},
                    ),
                }
            },
            else => return elog.ereportError(.syntax_error, "unexpected element in CREATE TABLE", .{}),
        }
    }
    return createTable(
        db,
        stmt.relation.schemaname,
        stmt.relation.relname,
        columns.items,
        table_pk,
        table_uniques.items,
        .{ .if_not_exists = stmt.if_not_exists },
    );
}

pub fn createIndexStmt(db: *Database, stmt: *parse.IndexStmt) !Oid {
    if (stmt.where_clause != null)
        return elog.ereportError(.feature_not_supported, "partial indexes are not supported", .{});
    const table = (try db.relationByName(stmt.relation.schemaname, stmt.relation.relname)) orelse
        return elog.ereportError(.undefined_table, "relation \"{s}\" does not exist", .{stmt.relation.relname});
    const alloc = db.arenaAllocator();
    const cols = try alloc.alloc(IndexColumn, stmt.index_params.len);
    defer alloc.free(cols);
    for (stmt.index_params, cols) |node, *out| {
        const elem = node.index_elem;
        const col_name = elem.name orelse
            return elog.ereportError(.feature_not_supported, "expression indexes are not supported", .{});
        out.* = .{
            .name = col_name,
            .desc = elem.ordering == .desc,
            .nulls_first = switch (elem.nulls) {
                .default => null,
                .first => true,
                .last => false,
            },
        };
    }
    return createIndex(db, .{
        .name = stmt.idxname,
        .table_oid = table.rd_id,
        .columns = cols,
        .unique = stmt.unique,
        .if_not_exists = stmt.if_not_exists,
    });
}

pub fn dropStmt(db: *Database, stmt: *parse.DropStmt) !void {
    for (stmt.objects) |node| {
        const rv = node.range_var;
        switch (stmt.remove_type) {
            .table => try dropTable(db, rv.schemaname, rv.relname, stmt.if_exists),
            .index => try dropIndex(db, rv.schemaname, rv.relname, stmt.if_exists),
            .database => return elog.ereportError(.feature_not_supported, "DROP DATABASE is not supported", .{}),
        }
    }
}

pub fn alterTableStmt(db: *Database, stmt: *parse.AlterTableStmt) !void {
    for (stmt.cmds) |node| {
        const cmd = node.alter_table_cmd;
        switch (cmd.subtype) {
            .add_primary_key => {
                const con = if (cmd.def) |d| d.constraint else return elog.ereportError(.syntax_error, "ADD PRIMARY KEY without columns", .{});
                _ = try alterTableAddPrimaryKey(db, stmt.relation.schemaname, stmt.relation.relname, con.keys, con.conname);
            },
            .add_unique => {
                const con = if (cmd.def) |d| d.constraint else return elog.ereportError(.syntax_error, "ADD UNIQUE without columns", .{});
                const table = (try db.relationByName(stmt.relation.schemaname, stmt.relation.relname)) orelse
                    return elog.ereportError(.undefined_table, "relation \"{s}\" does not exist", .{stmt.relation.relname});
                _ = try createIndex(db, .{
                    .table_oid = table.rd_id,
                    .columns = try indexColumns(db.arenaAllocator(), con.keys),
                    .unique = true,
                    .constraint_name = con.conname,
                });
            },
            .add_column, .drop_column => return elog.ereportError(
                .feature_not_supported,
                "ADD/DROP COLUMN is not supported",
                .{},
            ),
        }
    }
}

pub fn createdbStmt(db: *Database, stmt: *parse.CreatedbStmt) !Oid {
    var template: []const u8 = "template1";
    for (stmt.options) |node| {
        const opt = node.def_elem;
        if (std.ascii.eqlIgnoreCase(opt.defname, "template")) {
            if (opt.arg) |arg| {
                if (arg.* == .a_const and arg.a_const.val == .sval)
                    template = arg.a_const.val.sval;
            }
        } else if (std.ascii.eqlIgnoreCase(opt.defname, "encoding")) {
            if (opt.arg) |arg| {
                if (arg.* == .a_const and arg.a_const.val == .sval and
                    !std.ascii.eqlIgnoreCase(arg.a_const.val.sval, "UTF8") and
                    !std.ascii.eqlIgnoreCase(arg.a_const.val.sval, "UTF-8"))
                    return elog.ereportError(.feature_not_supported, "encoding \"{s}\" is not supported", .{arg.a_const.val.sval});
            }
        }
        // OWNER / TABLESPACE / CONNECTION LIMIT etc.: accepted, ignored.
    }
    return createDatabase(db, stmt.dbname, template);
}

pub fn truncateStmt(db: *Database, stmt: *parse.TruncateStmt) !void {
    for (stmt.relations) |node| {
        const rv = node.range_var;
        try truncateTable(db, rv.schemaname, rv.relname);
    }
}

pub fn vacuumStmt(db: *Database, stmt: *parse.VacuumStmt) !void {
    const alloc = db.arenaAllocator();
    const names = try alloc.alloc([]const u8, stmt.rels.len);
    defer alloc.free(names);
    for (stmt.rels, names) |node, *out| out.* = node.range_var.relname;
    try vacuumAnalyze(db, names, stmt.vacuum, stmt.analyze);
}

// ---------------------------------------------------------------------------
// Tests: temp cluster end-to-end (initdb -> open -> DDL -> DML
// visibility -> drop / create database / truncate / vacuum).
// ---------------------------------------------------------------------------

const testing = std.testing;

const TestCluster = struct {
    tmp: testing.TmpDir,
    data_dir: []u8,
    cluster: *ca.Cluster,

    fn init() !TestCluster {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const data_dir = try std.fs.path.join(testing.allocator, &.{ ".zig-cache/tmp", &tmp.sub_path, "data" });
        errdefer testing.allocator.free(data_dir);
        try ca.initdbCluster(testing.allocator, data_dir);
        const cluster = try ca.openCluster(testing.allocator, .{
            .data_dir = data_dir,
            .nbuffers = 128,
            .fsync_enabled = false,
        });
        return .{ .tmp = tmp, .data_dir = data_dir, .cluster = cluster };
    }
    fn deinit(self: *TestCluster) void {
        self.cluster.deinit();
        testing.allocator.free(self.data_dir);
        self.tmp.cleanup();
    }
};

fn runStmt(db: *Database, comptime f: anytype, args: anytype) !void {
    try db.backend.statementBegin();
    errdefer db.backend.statementError() catch {};
    try @call(.auto, f, .{db} ++ args);
    try db.backend.statementEnd();
}

fn countRows(db: *Database, table_oid: Oid) !usize {
    const rel = (try db.relationByOid(table_oid)).?;
    const hrel = try db.heapRel(rel);
    const snapshot = try db.backend.getSnapshot();
    var scan = try heapam.heapBeginScan(&db.cluster.heap, hrel, snapshot, db.backend.txnCtx(), .mvcc);
    defer scan.deinit();
    var n: usize = 0;
    while (try scan.getNext()) |_| n += 1;
    return n;
}

fn insertRow(db: *Database, table_oid: Oid, values: []const Datum) !void {
    _ = try db.backend.ensureXid();
    const rel = (try db.relationByOid(table_oid)).?;
    const hrel = try db.heapRel(rel);
    _ = try heapam.heapInsert(&db.cluster.heap, hrel, values, db.backend.txnCtx(), .{});
}

test "ddl end-to-end: create table/index, txn visibility, drop, create database" {
    var tc = try TestCluster.init();
    defer tc.deinit();
    const alloc = testing.allocator;

    var db = try ca.Database.open(tc.cluster, alloc, "postgres");
    defer db.close();

    // CREATE TABLE t(id int4 primary key, val text) in autocommit.
    var table_oid: Oid = 0;
    try db.backend.statementBegin();
    table_oid = try createTable(db, null, "t", &.{
        .{ .name = "id", .type_oid = types.INT4OID, .primary_key = true },
        .{ .name = "val", .type_oid = types.TEXTOID },
    }, &.{}, &.{}, .{});
    try db.backend.statementEnd();
    try testing.expect(table_oid >= catalog.FirstNormalObjectId);

    // Catalog visibility: relation, type, pk index.
    const rel = (try db.relationByName(null, "t")).?;
    try testing.expectEqual(table_oid, rel.rd_id);
    try testing.expectEqual(@as(usize, 2), rel.rd_att.natts);
    try testing.expect(rel.rd_pkindex != catalog.InvalidOid);
    try testing.expect(rel.rd_att.attrs[0].attnotnull);
    const rowtype = (try db.typeByName("t")).?;
    try testing.expectEqual(table_oid, rowtype.typrelid);
    try testing.expectEqual(types.INT4OID, (try db.typeByName("integer")).?.oid);
    try testing.expectEqual(types.BPCHAROID, (try db.typeByName("char")).?.oid);

    // Duplicate create errors; IF NOT EXISTS skips.
    try db.backend.statementBegin();
    try testing.expectError(error.PgError, createTable(db, null, "t", &.{
        .{ .name = "id", .type_oid = types.INT4OID },
    }, &.{}, &.{}, .{}));
    try db.backend.statementError();
    try db.backend.statementBegin();
    _ = try createTable(db, null, "t", &.{
        .{ .name = "id", .type_oid = types.INT4OID },
    }, &.{}, &.{}, .{ .if_not_exists = true });
    try db.backend.statementEnd();

    // Explicit transaction: insert, invisible to second session until
    // commit; rollback discards.
    var db2 = try ca.Database.open(tc.cluster, alloc, "postgres");
    defer db2.close();

    _ = try db.backend.begin(null);
    try db.backend.statementBegin();
    try insertRow(db, table_oid, &.{ Datum.fromInt(1), Datum.fromBytes("one") });
    try db.backend.statementEnd();
    try db2.backend.statementBegin();
    try testing.expectEqual(@as(usize, 0), try countRows(db2, table_oid));
    try db2.backend.statementEnd();
    // Own transaction sees it.
    try db.backend.statementBegin();
    try testing.expectEqual(@as(usize, 1), try countRows(db, table_oid));
    try db.backend.statementEnd();
    _ = try db.backend.commit();
    try db2.backend.statementBegin();
    try testing.expectEqual(@as(usize, 1), try countRows(db2, table_oid));
    try db2.backend.statementEnd();

    _ = try db.backend.begin(null);
    try db.backend.statementBegin();
    try insertRow(db, table_oid, &.{ Datum.fromInt(2), Datum.fromBytes("two") });
    try db.backend.statementEnd();
    try db.backend.rollback();
    try db.backend.statementBegin();
    try testing.expectEqual(@as(usize, 1), try countRows(db, table_oid));
    try db.backend.statementEnd();

    // Error inside explicit block -> aborted state -> 25P02, COMMIT
    // rolls back.
    _ = try db.backend.begin(null);
    try db.backend.statementBegin();
    try insertRow(db, table_oid, &.{ Datum.fromInt(3), Datum.fromBytes("three") });
    try db.backend.statementEnd();
    try db.backend.statementBegin();
    try db.backend.statementError(); // simulate executor error
    try testing.expectEqual(@as(u8, 'E'), db.backend.statusByte());
    try testing.expectError(error.PgError, db.backend.statementBegin());
    try testing.expectEqual(xact.CommitResult.rolled_back, try db.backend.commit());
    try db.backend.statementBegin();
    try testing.expectEqual(@as(usize, 1), try countRows(db, table_oid));
    try db.backend.statementEnd();

    // CREATE INDEX + ANALYZE statistics.
    try db.backend.statementBegin();
    const idx_oid = try createIndex(db, .{
        .table_oid = table_oid,
        .columns = &.{.{ .name = "val" }},
    });
    try db.backend.statementEnd();
    try testing.expect((try db.relationByOid(idx_oid)) != null);
    try runStmt(db, vacuumAnalyze, .{ &[_][]const u8{"t"}, true, true });
    const rel2 = (try db.relationByOid(table_oid)).?;
    try testing.expectEqual(@as(f32, 1), rel2.rd_rel.reltuples);

    // TRUNCATE empties but keeps the table + indexes.
    try runStmt(db, truncateTable, .{ null, "t" });
    try db.backend.statementBegin();
    try testing.expectEqual(@as(usize, 0), try countRows(db, table_oid));
    try db.backend.statementEnd();
    try testing.expect((try db.relationByName(null, "t")) != null);

    // CREATE DATABASE from template1, then connect to it.
    try db.backend.statementBegin();
    const new_db_oid = try createDatabase(db, "appdb", "template1");
    try db.backend.statementEnd();
    try testing.expect(new_db_oid >= catalog.FirstNormalObjectId);
    var db3 = try ca.Database.open(tc.cluster, alloc, "appdb");
    defer db3.close();
    try testing.expectEqual(new_db_oid, db3.db_oid);
    try testing.expect((try db3.relationByName(null, "pg_class")) != null);
    try testing.expect((try db3.relationByName(null, "t")) == null);

    // DROP TABLE removes catalog rows; second drop errors / IF EXISTS.
    try runStmt(db, dropTable, .{ null, "t", false });
    try testing.expect((try db.relationByName(null, "t")) == null);
    try runStmt(db, dropTable, .{ null, "t", true });
    try db.backend.statementBegin();
    try testing.expectError(error.PgError, dropTable(db, null, "t", false));
    try db.backend.statementError();
}

test "alter table add primary key on existing data with duplicates fails" {
    var tc = try TestCluster.init();
    defer tc.deinit();
    const alloc = testing.allocator;
    var db = try ca.Database.open(tc.cluster, alloc, "postgres");
    defer db.close();

    try db.backend.statementBegin();
    const table_oid = try createTable(db, null, "u", &.{
        .{ .name = "id", .type_oid = types.INT4OID },
        .{ .name = "filler", .type_oid = types.BPCHAROID, .typmod = 92 },
    }, &.{}, &.{}, .{});
    try db.backend.statementEnd();

    for ([_]i64{ 1, 2, 2 }) |id| {
        try db.backend.statementBegin();
        try insertRow(db, table_oid, &.{ Datum.fromInt(id), Datum.fromBytes("x") });
        try db.backend.statementEnd();
    }
    // Duplicate keys: ADD PRIMARY KEY must fail with unique violation.
    try db.backend.statementBegin();
    try testing.expectError(error.PgError, alterTableAddPrimaryKey(db, null, "u", &.{"id"}, null));
    try testing.expect(elog.currentError().sqlstate.eql(elog.Sqlstate.unique_violation));
    try db.backend.statementError();

    // Delete duplicates via truncate + fresh data, then it succeeds.
    try runStmt(db, truncateTable, .{ null, "u" });
    for ([_]i64{ 1, 2, 3 }) |id| {
        try db.backend.statementBegin();
        try insertRow(db, table_oid, &.{ Datum.fromInt(id), Datum.fromBytes("y") });
        try db.backend.statementEnd();
    }
    try db.backend.statementBegin();
    _ = try alterTableAddPrimaryKey(db, null, "u", &.{"id"}, null);
    try db.backend.statementEnd();
    const rel = (try db.relationByName(null, "u")).?;
    try testing.expect(rel.rd_pkindex != catalog.InvalidOid);
    // Second PK is rejected.
    try db.backend.statementBegin();
    try testing.expectError(error.PgError, alterTableAddPrimaryKey(db, null, "u", &.{"id"}, null));
    try db.backend.statementError();
}

test "cluster restart: committed table and rows survive recovery" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const alloc = testing.allocator;
    const data_dir = try std.fs.path.join(alloc, &.{ ".zig-cache/tmp", &tmp.sub_path, "data" });
    defer alloc.free(data_dir);
    try ca.initdbCluster(alloc, data_dir);
    {
        const cluster = try ca.openCluster(alloc, .{ .data_dir = data_dir, .nbuffers = 128, .fsync_enabled = false });
        defer cluster.deinit();
        var db = try ca.Database.open(cluster, alloc, "postgres");
        defer db.close();
        try db.backend.statementBegin();
        const table_oid = try createTable(db, null, "persist", &.{
            .{ .name = "id", .type_oid = types.INT4OID, .primary_key = true },
        }, &.{}, &.{}, .{});
        try db.backend.statementEnd();
        try db.backend.statementBegin();
        try insertRow(db, table_oid, &.{Datum.fromInt(42)});
        try db.backend.statementEnd();
    }
    // Reopen: redo runs, catalogs and heap must be intact.
    const cluster = try ca.openCluster(alloc, .{ .data_dir = data_dir, .nbuffers = 128, .fsync_enabled = false });
    defer cluster.deinit();
    var db = try ca.Database.open(cluster, alloc, "postgres");
    defer db.close();
    const rel = (try db.relationByName(null, "persist")).?;
    try testing.expect(rel.rd_pkindex != catalog.InvalidOid);
    try db.backend.statementBegin();
    try testing.expectEqual(@as(usize, 1), try countRows(db, rel.rd_id));
    try db.backend.statementEnd();
}

test "row lock wait and deadlock detection" {
    var tc = try TestCluster.init();
    defer tc.deinit();
    const alloc = testing.allocator;
    tc.cluster.deadlock_timeout_ms = 50;

    var db_a = try ca.Database.open(tc.cluster, alloc, "postgres");
    defer db_a.close();
    var db_b = try ca.Database.open(tc.cluster, alloc, "postgres");
    defer db_b.close();

    _ = try db_a.backend.begin(null);
    const xid_a = try db_a.backend.ensureXid();
    _ = try db_b.backend.begin(null);
    const xid_b = try db_b.backend.ensureXid();

    // A waits for B in a thread; B waits for A -> one deadlock victim.
    const Waiter = struct {
        backend: *xact.Backend,
        xid: xact.TransactionId,
        result: ?anyerror = null,
        fn run(self: *@This()) void {
            self.backend.waitForXact(self.xid) catch |err| {
                self.result = err;
            };
        }
    };
    var waiter = Waiter{ .backend = &db_a.backend, .xid = xid_b };
    const thread = try std.Thread.spawn(.{}, Waiter.run, .{&waiter});
    // Give A time to register its edge.
    var ts = linux.timespec{ .sec = 0, .nsec = 20 * 1_000_000 };
    _ = linux.nanosleep(&ts, &ts);
    const b_result = db_b.backend.waitForXact(xid_a);
    if (b_result) |_| {
        // B was not the victim: A must have been aborted as victim;
        // roll A back so B's wait can complete... (B already returned
        // only if A ended; handled below.)
    } else |err| {
        try testing.expectEqual(error.PgError, err);
        try testing.expect(elog.currentError().sqlstate.eql(elog.Sqlstate.deadlock_detected));
        // Victim B rolls back, releasing A.
        try db_b.backend.rollback();
    }
    thread.join();
    if (waiter.result) |err| {
        try testing.expectEqual(error.PgError, err);
        try db_a.backend.rollback();
        _ = try db_b.backend.commit();
    } else {
        _ = try db_a.backend.commit();
    }
}

test "phase5 vacuum: churn, VM, index cleanup, freeze, analyze, autovacuum" {
    var tc = try TestCluster.init();
    defer tc.deinit();
    const alloc = testing.allocator;
    var db = try ca.Database.open(tc.cluster, alloc, "postgres");
    defer db.close();

    try db.backend.statementBegin();
    const table_oid = try createTable(db, null, "v", &.{
        .{ .name = "id", .type_oid = types.INT4OID, .primary_key = true },
        .{ .name = "val", .type_oid = types.INT4OID },
        .{ .name = "pad", .type_oid = types.TEXTOID },
    }, &.{}, &.{}, .{});
    try db.backend.statementEnd();
    try db.backend.statementBegin();
    const val_idx_oid = try createIndex(db, .{
        .table_oid = table_oid,
        .columns = &.{.{ .name = "val" }},
    });
    try db.backend.statementEnd();

    const rel = (try db.relationByOid(table_oid)).?;
    const pk_idx_oid = rel.rd_pkindex;
    const pad_arr: [200]u8 = @splat(0x78); const pad: []const u8 = &pad_arr;

    // Insert 100 rows with index maintenance (executor equivalent).
    const insertIdx = struct {
        fn f(db_: *Database, table_oid_: Oid, pk_: Oid, val_idx_: Oid, values: []const Datum) !heapam.ItemPointer {
            _ = try db_.backend.ensureXid();
            const r = (try db_.relationByOid(table_oid_)).?;
            const hrel = try db_.heapRel(r);
            const tid = try heapam.heapInsert(&db_.cluster.heap, hrel, values, db_.backend.txnCtx(), .{});
            for ([_]Oid{ pk_, val_idx_ }) |idx_oid| {
                const idx_rel = (try db_.relationByOid(idx_oid)).?;
                var desc = try indexDescFor(db_, idx_rel, db_.locatorFor(idx_rel));
                desc.unique = false; // no visibility callback in test helper
                const key = if (idx_oid == pk_) values[0] else values[1];
                try nbtree.btinsert(.{
                    .pool = &db_.cluster.pool,
                    .wal = db_.cluster.wal,
                    .alloc = db_.arenaAllocator(),
                    .xid = db_.backend.xid,
                    .redo_lsn = db_.cluster.heap.redo_lsn.load(.acquire),
                }, desc, &.{key}, .{ .block = tid.block, .offset = tid.offset }, null);
            }
            return tid;
        }
    }.f;

    var tids: [101]heapam.ItemPointer = undefined;
    for (1..101) |i| {
        try db.backend.statementBegin();
        const val: Datum = if (i % 10 == 3) Datum.null_datum else Datum.fromInt(@intCast(i));
        tids[i] = try insertIdx(db, table_oid, pk_idx_oid, val_idx_oid, &.{
            Datum.fromInt(@intCast(i)), val, Datum.fromBytes(pad),
        });
        try db.backend.statementEnd();
    }
    const hrel0 = try db.heapRel((try db.relationByOid(table_oid)).?);
    const pages_before = try heapam.heapNblocks(&db.cluster.heap, hrel0);
    try testing.expect(pages_before >= 2);

    // Delete even ids; update id%5==1 (val indexed -> non-HOT).
    for (1..101) |i| {
        if (i % 2 == 0) {
            try db.backend.statementBegin();
            _ = try db.backend.ensureXid();
            const r = (try db.relationByOid(table_oid)).?;
            const hrel = try db.heapRel(r);
            var tmfd = heapam.TM_FailureData{};
            const res = try heapam.heapDelete(&db.cluster.heap, hrel, tids[i], db.backend.txnCtx(), &tmfd);
            try testing.expectEqual(heapam.TM_Result.ok, res);
            try db.backend.statementEnd();
        } else if (i % 5 == 1) {
            try db.backend.statementBegin();
            _ = try db.backend.ensureXid();
            const r = (try db.relationByOid(table_oid)).?;
            const hrel = try db.heapRel(r);
            var tmfd = heapam.TM_FailureData{};
            const upd = try heapam.heapUpdate(&db.cluster.heap, hrel, tids[i], &.{
                Datum.fromInt(@intCast(i)), Datum.fromInt(@intCast(i + 1000)), Datum.fromBytes(pad),
            }, db.backend.txnCtx(), &tmfd);
            try testing.expectEqual(heapam.TM_Result.ok, upd.result);
            try testing.expect(!upd.hot);
            // Index maintenance for the new version.
            for ([_]Oid{ pk_idx_oid, val_idx_oid }) |idx_oid| {
                const idx_rel = (try db.relationByOid(idx_oid)).?;
                var desc = try indexDescFor(db, idx_rel, db.locatorFor(idx_rel));
                desc.unique = false;
                const key = if (idx_oid == pk_idx_oid) Datum.fromInt(@intCast(i)) else Datum.fromInt(@intCast(i + 1000));
                try nbtree.btinsert(.{
                    .pool = &db.cluster.pool,
                    .wal = db.cluster.wal,
                    .alloc = db.arenaAllocator(),
                    .xid = db.backend.xid,
                    .redo_lsn = db.cluster.heap.redo_lsn.load(.acquire),
                }, desc, &.{key}, .{ .block = upd.new_tid.block, .offset = upd.new_tid.offset }, null);
            }
            tids[i] = upd.new_tid;
            try db.backend.statementEnd();
        }
    }

    // VACUUM ANALYZE.
    try runStmt(db, vacuumAnalyze, .{ &[_][]const u8{"v"}, true, true });

    try db.backend.statementBegin();
    try testing.expectEqual(@as(usize, 50), try countRows(db, table_oid));
    try db.backend.statementEnd();

    // pg_class stats updated.
    const rel2 = (try db.relationByOid(table_oid)).?;
    try testing.expectEqual(@as(f32, 50), rel2.rd_rel.reltuples);
    const rows = try db.catalogCollect(1259, "oid", table_oid);
    try testing.expect(get(rows[0].values, 1259, "relallvisible").int >= 1);
    try testing.expect(get(rows[0].values, 1259, "relfrozenxid").int > 2);

    // VM bits set on heap pages; all live tuples frozen.
    const hrel = try db.heapRel(rel2);
    const vm_mod = heapam.visibilitymap;
    var vm_visible: u32 = 0;
    for (0..pages_before) |b| {
        const bits = try vm_mod.getStatus(&db.cluster.pool, hrel.locator, @intCast(b));
        if (bits & vm_mod.ALL_VISIBLE != 0) vm_visible += 1;
    }
    try testing.expect(vm_visible >= 1);
    {
        var scan = try heapam.heapBeginScan(&db.cluster.heap, hrel, null, .{}, .any);
        defer scan.deinit();
        var live_seen: usize = 0;
        while (try scan.getNext()) |tid| {
            _ = tid;
            live_seen += 1;
        }
        // .any scan returns chain heads only: 50 live rows.
        try testing.expectEqual(@as(usize, 50), live_seen);
    }

    // Index scans see no dead entries: val index has 50 entries.
    {
        const idx_rel = (try db.relationByOid(val_idx_oid)).?;
        const desc = try indexDescFor(db, idx_rel, db.locatorFor(idx_rel));
        var scan = try nbtree.btbeginscan(.{
            .pool = &db.cluster.pool,
            .wal = db.cluster.wal,
            .alloc = alloc,
            .xid = 0,
        }, desc, &.{}, .forward);
        defer scan.deinit();
        var values: [nbtree.INDEX_MAX_KEYS]Datum = undefined;
        var n: usize = 0;
        while (try scan.next(&values)) |_| n += 1;
        try testing.expectEqual(@as(usize, 50), n);
    }

    // ANALYZE stats: val null for id%10==3 (10 of 50 live), ndistinct 40.
    const stats = vacuum.getStats(alloc, db.db_oid, table_oid);
    defer alloc.free(stats);
    try testing.expectEqual(@as(usize, 3), stats.len);
    try testing.expectApproxEqAbs(@as(f64, 40), stats[1].ndistinct, 0.01);
    try testing.expectApproxEqAbs(@as(f64, 0.2), stats[1].null_frac, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 50), stats[0].ndistinct, 0.01);

    // Insert into a vacuumed page clears its VM all-visible bit.
    try db.backend.statementBegin();
    const new_tid = try insertIdx(db, table_oid, pk_idx_oid, val_idx_oid, &.{
        Datum.fromInt(151), Datum.fromInt(151), Datum.fromBytes(pad),
    });
    try db.backend.statementEnd();
    const bits_after_insert = try vm_mod.getStatus(&db.cluster.pool, hrel.locator, new_tid.block);
    try testing.expect(bits_after_insert & vm_mod.ALL_VISIBLE == 0);

    // FSM reuse: insert 50 more rows; heap must not grow past the
    // pre-vacuum page count (dead space reclaimed).
    for (101..151) |i| {
        try db.backend.statementBegin();
        _ = try insertIdx(db, table_oid, pk_idx_oid, val_idx_oid, &.{
            Datum.fromInt(@intCast(i)), Datum.fromInt(@intCast(i)), Datum.fromBytes(pad),
        });
        try db.backend.statementEnd();
    }
    const pages_after = try heapam.heapNblocks(&db.cluster.heap, hrel);
    try testing.expect(pages_after <= pages_before + 1);

    // Insert into an all-visible page cleared its VM bit (the pages
    // that received inserts are no longer all-visible; at minimum
    // the first insert target page lost the bit if it had it).
    // Autovacuum binding: force counters over threshold, run cycle.
    for (0..200) |_| vacuum.noteDead(db.db_oid, table_oid);
    var binding = AutovacuumBinding{ .db = db };
    const av = try autovacuum.Autovacuum.init(alloc, binding.hooks(), .{});
    defer av.deinit();
    const actions = av.runCycle();
    try testing.expect(actions >= 1);
    try testing.expect(av.vacuums_run.load(.monotonic) >= 1);
    try testing.expectEqual(@as(i64, 0), vacuum.counterFor(db.db_oid, table_oid).n_dead);
}
