# Catalog

<details>
<summary>Relevant source files</summary>

- [`src/backend/catalog/catalog.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/catalog/catalog.zig)
- [`src/backend/catalog/bootstrap.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/catalog/bootstrap.zig)
- [`src/backend/catalog/catalog_access.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/catalog/catalog_access.zig)
- [`src/backend/utils/cache/relcache.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/cache/relcache.zig)
- [`src/backend/access/transam/xact.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/access/transam/xact.zig)
- [`src/backend/commands/ddl.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/commands/ddl.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)

</details>

The catalog subsystem is simplepg's system-catalog layer: a reduced set of PostgreSQL catalogs (`pg_class`, `pg_attribute`, `pg_type`, `pg_namespace`, `pg_database`, `pg_index`, `pg_proc`, ...) whose relation OIDs and column layouts match PostgreSQL REL_19_0, stored as ordinary heap relations. Catalog definitions are compiled into the binary (`src/backend/catalog/catalog.zig:catalogs`), and an `initdb`-equivalent (`src/backend/catalog/bootstrap.zig:initdb`) turns them into on-disk relation files with frozen seed tuples. There are no hash-indexed syscaches: every lookup is a sequential heap scan over a small catalog.

Control enters the subsystem in three places: the `--initdb` CLI path (`src/main.zig` calls `bootstrap.runInitdbCli`), a client connection opening a session (`src/main.zig:connState` calls `catalog_access.Database.open`), and per-statement work from the query layer and DDL (`src/backend/tcop/query.zig`, `src/backend/commands/ddl.zig`), which resolve names, read relation descriptors and insert/update/delete catalog rows through a `Database`. Data leaves through the heap access method (`heapam.heapBeginScan`, `heapInsert`, `heapUpdate`, `heapDelete`), the storage manager at bootstrap time, WAL (`XLOG_NEXTOID`, initial checkpoint) and the cluster-wide invalidation queue.

## Components

- [16.1 Catalog Definitions and Seed Data](16-Catalog/16.1-Catalog-Definitions-and-Seed-Data.md) — `catalog.zig`: compiled-in `CatalogDef` table, well-known OIDs, catalog-internal types, `formTuple` and the `initialRows` bootstrap rows.
- [16.2 Cluster Bootstrap](16-Catalog/16.2-Cluster-Bootstrap.md) — `bootstrap.zig`: creates the data directory layout, packs seed rows into 8 KiB pages and hands them to a `Storage` callback, writes `catalog.map`, control file and initial checkpoint.
- [16.3 Catalog Access and Database Sessions](16-Catalog/16.3-Catalog-Access-and-Database-Sessions.md) — `catalog_access.zig`: the per-backend `Database` session, descriptor loading from `pg_class`/`pg_attribute`/`pg_index`, name resolution, `CatalogProvider` for the analyzer, OID allocation and catalog DML helpers.
- [16.4 Relation Cache and Invalidation](16-Catalog/16.4-Relation-Cache-and-Invalidation.md) — `relcache.zig`: `Relation` descriptors, the per-backend `BackendCache` and the `SharedInvalidationQueue` that keeps backends coherent after DDL.

## Subsystem diagram

```mermaid
flowchart TD
    MAIN["src/main.zig"]
    QUERY["tcop/query.zig: Session"]
    DDL["commands/ddl.zig"]
    BOOT["catalog/bootstrap.zig: initdb"]
    DEFS["catalog/catalog.zig: catalogs, initialRows"]
    ACCESS["catalog/catalog_access.zig: Database"]
    PROV["CatalogProvider vtable"]
    RELC["utils/cache/relcache.zig: BackendCache"]
    INVQ["relcache.zig: SharedInvalidationQueue"]
    XACT["access/transam/xact.zig: Backend, Shared"]
    HEAP["access/heap/heapam.zig"]
    SMGR["storage/smgr/smgr.zig"]
    WAL["access/transam/xlog.zig"]

    MAIN -->|"--initdb"| BOOT
    BOOT -->|"reads defs and seed rows"| DEFS
    BOOT -->|"Storage callbacks"| SMGR
    BOOT -->|"initial checkpoint"| WAL
    MAIN -->|"Database.open"| ACCESS
    QUERY -->|"acceptInvalidations"| ACCESS
    QUERY -->|"name lookups"| PROV
    PROV --> ACCESS
    DDL -->|"allocateOid, catalogInsert"| ACCESS
    ACCESS -->|"relationFromCatalog"| DEFS
    ACCESS -->|"by_oid cache"| RELC
    ACCESS -->|"scanCatalog, catalog DML"| HEAP
    ACCESS -->|"XLOG_NEXTOID"| WAL
    DDL -->|"registerInvalidation"| XACT
    XACT -->|"send at xact end"| INVQ
    RELC -->|"drainSince"| INVQ
```

## Data flow

1. **Cluster creation.** `src/backend/catalog/bootstrap.zig:runInitdbCli` parses `-D`/`--pgdata=`/`--force` and calls `initdb`, which creates `base/`, `global/`, `pg_wal/` and the other PostgreSQL directories plus `base/1`, `base/4`, `base/5` for template1, template0 and postgres. It calls `src/backend/catalog/catalog.zig:initialRows`, packs each catalog's rows into pages with `packPages` (which calls `catalog.formTuple`), and writes shared catalogs once (db_oid 0) and every other catalog once per database via `Storage.writeRelationFile`. It finishes with `catalog.map` files, `writeControlFile` and `writeInitialCheckpoint`. The concrete storage backend in `src/backend/catalog/catalog_access.zig:InitdbStorage` writes blocks through the storage manager and logs an `XLOG_CHECKPOINT_SHUTDOWN` record with `next_oid = FirstNormalObjectId` before writing `pg_control`.
2. **Session open.** `src/backend/catalog/catalog_access.zig:Database.open` creates a `xact.Backend`, an empty `relcache.BackendCache`, resolves the database through `databaseByName` (a `pg_database` scan), rejects missing databases (SQLSTATE `3D000`) or ones with `datallowconn = false`, and records the database OID in the proc array slot.
3. **Statement boundary.** Before each statement, `src/backend/tcop/query.zig:Session.runAnalyzed` and `analyzeInStatement` call `Database.acceptInvalidations`, which drains the shared queue through `BackendCache.acceptInvalidations` and evicts stale descriptors.
4. **Name resolution and descriptors.** The analyzer goes through `Database.catalogProvider`, whose callbacks forward to `relationByName`, `typeByName`, `functionByName` and `namespaceByName`. `relationByName` searches an explicit schema, or else `public` then `pg_catalog`; `relationByOid` returns a cached valid `Relation` or builds one in `loadRelation` from `pg_class`, `pg_attribute` (sorted by `attnum`, gaps padded with dropped placeholders) and `pg_index`. All scans go through `Database.scanCatalog`, which opens a heap scan with `ScanKind.self` visibility over a descriptor obtained from `catalogRelation` (the compiled-in definition via `relcache.relationFromCatalog`).
5. **DDL writes.** `src/backend/commands/ddl.zig:createTable` allocates OIDs with `Database.allocateOid` (WAL-logs `XLOG_NEXTOID` per OID under `oid_lock`), inserts rows with `catalogInsert` into `pg_class`, `pg_type` and `pg_attribute`, and queues an invalidation with `xact.Backend.registerInvalidation`.
6. **Invalidation broadcast.** At transaction end (both the commit and abort paths), `src/backend/access/transam/xact.zig:Backend.finishTransaction` sends each pending invalidation to `Shared.inval` via `SharedInvalidationQueue.send`; other backends pick it up at their next statement boundary (step 3).

```mermaid
sequenceDiagram
    participant DDLB as "Backend A: ddl.zig"
    participant DBA as "Database A"
    participant XA as "xact.Backend A"
    participant Q as "SharedInvalidationQueue"
    participant DBB as "Database B"
    participant CB as "BackendCache B"
    DDLB->>DBA: allocateOid()
    DDLB->>DBA: catalogInsert(1259, row)
    DBA->>DBA: heapInsert with txnCtx
    DDLB->>XA: registerInvalidation(db_oid, table_oid)
    XA->>Q: send(db_oid, rel_oid, relation) in finishTransaction
    DBB->>CB: acceptInvalidations(queue)
    CB->>Q: drainSince(last_inval_seq)
    Q-->>CB: messages with seq greater than last seen
    CB->>CB: evict(rel_oid)
    DBB->>DBB: relationByOid reloads from pg_class
```

## Shared data types

The compiled-in catalog schema is the vocabulary every other component starts from:

```zig
// src/backend/catalog/catalog.zig:ColumnDef (line 45)
pub const ColumnDef = struct {
    name: []const u8,
    type_oid: Oid,
};

// src/backend/catalog/catalog.zig:CatalogDef (line 50)
pub const CatalogDef = struct {
    oid: Oid,
    name: []const u8,
    /// Shared catalogs live in global/, others in base/<dboid>/.
    shared: bool,
    columns: []const ColumnDef,

    pub fn columnIndex(self: CatalogDef, name: []const u8) ?usize {
        for (self.columns, 0..) |c, i| if (std.mem.eql(u8, c.name, name)) return i;
        return null;
    }
};
```

`oid` is both the catalog's relation OID and, at bootstrap, its `relfilenode`. `shared` selects `global/` (db_oid 0) versus `base/<dboid>/`, and `columns` is in physical attribute order; `catalog_access.zig` reads tuple values by position via `columnIndex`. Seed data travels from `catalog.zig` to `bootstrap.zig` as:

```zig
// src/backend/catalog/catalog.zig:InitialRows (line 546)
pub const InitialRows = struct {
    catalog_oid: Oid,
    rows: []const []const Datum,
};
```

Each inner slice is one row of `Datum`s in `CatalogDef.columns` order (`formTuple` asserts the lengths match).

The relation descriptor shared by the session layer, the heap AM and the executor:

```zig
// src/backend/utils/cache/relcache.zig:Relation (line 54)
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
```

`rd_rel` is a `FormPgClass` subset of `pg_class` (notably `relfilenode`, `relisshared`, `relkind`, `relnatts`); `rd_att.attrs` holds one `AttrDesc` per physical attribute, including dropped placeholders, so `natts` matches the on-disk tuple layout. `rd_isvalid = false` forces a rebuild on the next lookup. Invalidations are carried as:

```zig
// src/backend/utils/cache/relcache.zig:InvalidationMessage (line 103)
pub const InvalidationMessage = struct {
    seq: u64,
    db_oid: Oid, // 0 = all databases (shared catalog)
    rel_oid: Oid, // InvalidOid with relcache_all = flush everything
    kind: InvalidationKind,
};
```

`seq` is assigned monotonically by `SharedInvalidationQueue.send`; each `BackendCache` remembers `last_inval_seq` so a message is processed once per backend. The analyzer sees the catalog only through this vtable:

```zig
// src/backend/catalog/catalog_access.zig:CatalogProvider (line 237)
pub const CatalogProvider = struct {
    ctx: *anyopaque,
    lookup_relation: *const fn (ctx: *anyopaque, schema: ?[]const u8, name: []const u8) anyerror!?*relcache.Relation,
    lookup_type: *const fn (ctx: *anyopaque, name: []const u8) anyerror!?TypeRow,
    lookup_function: *const fn (ctx: *anyopaque, name: []const u8, arg_types: []const Oid) anyerror!?ProcRow,
    lookup_namespace: *const fn (ctx: *anyopaque, name: []const u8) anyerror!?Oid,
};
```

`TypeRow`, `ProcRow` and `DatabaseRow` (same file) are plain row views returned by the lookups; their field-level detail is in [16.3](16-Catalog/16.3-Catalog-Access-and-Database-Sessions.md).

## Key design decisions

- **Own initdb, no BKI.** The cluster is built from compiled-in definitions and `initialRows` rather than `postgres.bki`; bootstrap tuples are written frozen (`HEAP_XMIN_FROZEN`, xmax invalid). `pg_filenode.map` is replaced by an informational text `catalog.map` per database plus one in `global/`, because `relfilenode == catalog OID` at bootstrap.
- **Shared vs per-database catalogs.** `pg_authid`, `pg_database`, `pg_tablespace` and `pg_roles` are shared; all others are copied into each of the three bootstrap databases. `Database.locatorFor` routes shared relations to db_oid 0 in the global tablespace.
- **Bootstrap fallback descriptors.** `Database.catalogRelation` builds catalog descriptors from `CatalogDef` without reading `pg_class`, which breaks the chicken-and-egg problem of scanning `pg_class` to describe `pg_class`. `relationByOid` also falls back to it when a catalog has no visible `pg_class` row.
- **Sequential scans, SnapshotSelf.** There are no syscache hash indexes; every lookup is `scanCatalog` with `ScanKind.self`, so a backend sees its own uncommitted DDL once the command counter is incremented. `pg_depend` is not maintained and `pg_proc` is seeded empty (built-in functions live in the analyzer).
- **Per-OID WAL logging.** `allocateOid` never hands out OIDs below `FirstNormalObjectId` (16384) and logs `XLOG_NEXTOID` for every allocation instead of PostgreSQL's batches of 8192, trading WAL volume for simplicity at DDL rates.
- **Thread-based invalidation.** Backends are threads sharing one in-memory `SharedInvalidationQueue` (mutex-protected list) rather than PostgreSQL's shared-memory sinval ring; invalidations are queued per transaction and broadcast in `finishTransaction`. Descriptors are allocated from the session arena, so eviction does not free memory until `Database.close`.

See also: [14 Transactions](14-Transactions.md), [12 Heap Access Method](12-Heap-Access-Method.md), [17 DDL Commands](17-DDL-Commands.md), [8 Semantic Analysis](8-Semantic-Analysis.md).

Sources:
- src/backend/catalog/catalog.zig
- src/backend/catalog/bootstrap.zig
- src/backend/catalog/catalog_access.zig
- src/backend/utils/cache/relcache.zig
- src/backend/access/transam/xact.zig
- src/backend/commands/ddl.zig
- src/backend/tcop/query.zig
- src/main.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
