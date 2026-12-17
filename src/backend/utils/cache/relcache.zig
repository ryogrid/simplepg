//! Relation cache (design/04 §7, decision D4): per-backend cache +
//! shared invalidation message queue, as in PostgreSQL
//! (utils/cache/relcache.c + inval.c), simplified for threads.
//!
//! Each backend thread owns a BackendCache; DDL in any backend appends
//! to the shared queue, and every backend drains messages newer than
//! its last-seen sequence number at command boundaries
//! (AcceptInvalidationMessages equivalent), evicting stale entries.

const std = @import("std");
const catalog = @import("../../catalog/catalog.zig");
const types = @import("../adt/types.zig");

pub const Oid = catalog.Oid;

/// Form_pg_class equivalent (subset the executor/planner consult).
pub const FormPgClass = struct {
    oid: Oid,
    relname: []const u8,
    relnamespace: Oid,
    relowner: Oid = catalog.BOOTSTRAP_SUPERUSERID,
    relam: Oid = catalog.HEAP_TABLE_AM_OID,
    relfilenode: Oid,
    reltablespace: Oid = 0,
    relpages: i32 = 0,
    reltuples: f32 = -1,
    relhasindex: bool = false,
    relisshared: bool = false,
    relpersistence: u8 = 'p',
    relkind: u8 = 'r',
    relnatts: i16 = 0,
    relispopulated: bool = true,
    relfrozenxid: u32 = 2,
};

pub const AttrDesc = struct {
    attname: []const u8,
    atttypid: Oid,
    attlen: i16,
    attnum: i16,
    atttypmod: i32 = -1,
    attbyval: bool,
    attalign: u8,
    attnotnull: bool = false,
    attisdropped: bool = false,
    attcollation: Oid = 0,
};

pub const TupleDesc = struct {
    natts: usize,
    attrs: []const AttrDesc,
};

pub const Relation = struct {
    rd_id: Oid,
    rd_rel: FormPgClass,
    rd_att: TupleDesc,
    /// Index relation OIDs on this relation (pg_index.indrelid = rd_id).
    rd_indexlist: []const Oid = &.{},
    rd_pkindex: Oid = catalog.InvalidOid,
    rd_refcnt: u32 = 0,
    rd_isvalid: bool = true,
};

/// Build a Relation descriptor for a bootstrap catalog from its
/// compiled-in definition (the bootstrap relcache path; user relations
/// are built from pg_class/pg_attribute rows by the same shape).
pub fn relationFromCatalog(alloc: std.mem.Allocator, def: *const catalog.CatalogDef) !*Relation {
    const attrs = try alloc.alloc(AttrDesc, def.columns.len);
    for (def.columns, 0..) |col, i| {
        const ti = catalog.typeInfo(col.type_oid).?;
        attrs[i] = .{
            .attname = col.name,
            .atttypid = col.type_oid,
            .attlen = ti.typlen,
            .attnum = @intCast(i + 1),
            .attbyval = ti.typbyval,
            .attalign = ti.typalign,
            .attnotnull = i == 0,
        };
    }
    const rel = try alloc.create(Relation);
    rel.* = .{
        .rd_id = def.oid,
        .rd_rel = .{
            .oid = def.oid,
            .relname = def.name,
            .relnamespace = catalog.PG_CATALOG_NAMESPACE,
            .relfilenode = def.oid,
            .reltablespace = if (def.shared) catalog.GLOBALTABLESPACE_OID else 0,
            .relisshared = def.shared,
            .relnatts = @intCast(def.columns.len),
        },
        .rd_att = .{ .natts = def.columns.len, .attrs = attrs },
    };
    return rel;
}

// ---------------------------------------------------------------------
// Shared invalidation queue (inval.c equivalent).
// ---------------------------------------------------------------------
pub const InvalidationKind = enum { relation, relcache_all, catalog_snapshot };
pub const InvalidationMessage = struct {
    seq: u64,
    db_oid: Oid, // 0 = all databases (shared catalog)
    rel_oid: Oid, // InvalidOid with relcache_all = flush everything
    kind: InvalidationKind,
};

pub const SharedInvalidationQueue = struct {
    mutex: @import("../../storage/lmgr/lwlock.zig").Mutex = .{},
    messages: std.ArrayList(InvalidationMessage) = .empty,
    next_seq: u64 = 1,
    alloc: std.mem.Allocator,

    pub fn init(alloc: std.mem.Allocator) SharedInvalidationQueue {
        return .{ .alloc = alloc };
    }
    pub fn deinit(self: *SharedInvalidationQueue) void {
        self.messages.deinit(self.alloc);
    }
    /// Append a message; returns its sequence number.
    pub fn send(self: *SharedInvalidationQueue, db_oid: Oid, rel_oid: Oid, kind: InvalidationKind) !u64 {
        self.mutex.lock();
        defer self.mutex.unlock();
        const seq = self.next_seq;
        self.next_seq += 1;
        try self.messages.append(self.alloc, .{ .seq = seq, .db_oid = db_oid, .rel_oid = rel_oid, .kind = kind });
        return seq;
    }
    /// Copy messages with seq > since into caller buffer.
    pub fn drainSince(self: *SharedInvalidationQueue, alloc: std.mem.Allocator, since: u64) ![]InvalidationMessage {
        self.mutex.lock();
        defer self.mutex.unlock();
        var out = std.ArrayList(InvalidationMessage).empty;
        for (self.messages.items) |m| if (m.seq > since) try out.append(alloc, m);
        return out.toOwnedSlice(alloc);
    }
};

// ---------------------------------------------------------------------
// Per-backend cache.
// ---------------------------------------------------------------------
pub const BackendCache = struct {
    alloc: std.mem.Allocator,
    db_oid: Oid,
    by_oid: std.AutoHashMap(Oid, *Relation),
    last_inval_seq: u64 = 0,

    pub fn init(alloc: std.mem.Allocator, db_oid: Oid) BackendCache {
        return .{ .alloc = alloc, .db_oid = db_oid, .by_oid = std.AutoHashMap(Oid, *Relation).init(alloc) };
    }
    pub fn deinit(self: *BackendCache) void {
        var it = self.by_oid.valueIterator();
        while (it.next()) |rel| {
            self.alloc.free(rel.*.rd_att.attrs);
            self.alloc.destroy(rel.*);
        }
        self.by_oid.deinit();
    }

    /// RelationIdGetRelation equivalent for catalogs; user-relation
    /// loading from heap rows plugs in here later.
    pub fn getRelation(self: *BackendCache, oid: Oid) !?*Relation {
        if (self.by_oid.get(oid)) |rel| {
            if (rel.rd_isvalid) return rel;
            self.evict(oid);
        }
        const def = catalog.lookupCatalog(oid) orelse return null;
        const rel = try relationFromCatalog(self.alloc, def);
        try self.by_oid.put(oid, rel);
        return rel;
    }

    pub fn evict(self: *BackendCache, oid: Oid) void {
        if (self.by_oid.fetchRemove(oid)) |kv| {
            self.alloc.free(kv.value.rd_att.attrs);
            self.alloc.destroy(kv.value);
        }
    }

    /// AcceptInvalidationMessages equivalent: drain shared queue and
    /// evict entries invalidated for this database (or all databases).
    pub fn acceptInvalidations(self: *BackendCache, queue: *SharedInvalidationQueue) !usize {
        const msgs = try queue.drainSince(self.alloc, self.last_inval_seq);
        defer self.alloc.free(msgs);
        var evicted: usize = 0;
        for (msgs) |m| {
            self.last_inval_seq = @max(self.last_inval_seq, m.seq);
            if (m.db_oid != 0 and m.db_oid != self.db_oid) continue;
            switch (m.kind) {
                .relation => if (self.by_oid.contains(m.rel_oid)) {
                    self.evict(m.rel_oid);
                    evicted += 1;
                },
                .relcache_all => {
                    evicted += self.by_oid.count();
                    var keys = std.ArrayList(Oid).empty;
                    defer keys.deinit(self.alloc);
                    var it = self.by_oid.keyIterator();
                    while (it.next()) |k| try keys.append(self.alloc, k.*);
                    for (keys.items) |k| self.evict(k);
                },
                .catalog_snapshot => {},
            }
        }
        return evicted;
    }
};

test "relcache build and invalidation flow" {
    const alloc = std.testing.allocator;
    var queue = SharedInvalidationQueue.init(alloc);
    defer queue.deinit();

    var backend_a = BackendCache.init(alloc, catalog.POSTGRES_DB_OID);
    defer backend_a.deinit();
    var backend_b = BackendCache.init(alloc, catalog.POSTGRES_DB_OID);
    defer backend_b.deinit();

    const pg_class = (try backend_a.getRelation(1259)).?;
    try std.testing.expectEqualStrings("pg_class", pg_class.rd_rel.relname);
    try std.testing.expectEqual(@as(usize, 32), pg_class.rd_att.natts);
    try std.testing.expectEqual(types.NAMEOID, pg_class.rd_att.attrs[1].atttypid);
    _ = try backend_a.getRelation(1249);
    _ = try backend_b.getRelation(1259);
    try std.testing.expectEqual(@as(u32, 2), backend_a.by_oid.count());

    // DDL in backend B invalidates pg_class for everyone.
    _ = try queue.send(catalog.POSTGRES_DB_OID, 1259, .relation);
    try std.testing.expectEqual(@as(usize, 1), try backend_a.acceptInvalidations(&queue));
    try std.testing.expect(!backend_a.by_oid.contains(1259));
    try std.testing.expect(backend_a.by_oid.contains(1249));
    // Rebuild on next access; no double-processing of old messages.
    _ = try backend_a.getRelation(1259);
    try std.testing.expectEqual(@as(usize, 0), try backend_a.acceptInvalidations(&queue));

    // Message for another database is ignored.
    _ = try queue.send(catalog.TEMPLATE1_DB_OID, 1249, .relation);
    try std.testing.expectEqual(@as(usize, 0), try backend_a.acceptInvalidations(&queue));
    try std.testing.expect(backend_a.by_oid.contains(1249));

    // Shared-catalog invalidation (db 0) + full flush.
    _ = try queue.send(0, 0, .relcache_all);
    try std.testing.expectEqual(@as(usize, 2), try backend_a.acceptInvalidations(&queue));
    try std.testing.expectEqual(@as(u32, 0), backend_a.by_oid.count());
    // Unknown relation returns null.
    try std.testing.expect((try backend_a.getRelation(999999)) == null);
}
