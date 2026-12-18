# DDL Commands

<details>
<summary>Relevant source files</summary>

- [`src/backend/commands/ddl.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/commands/ddl.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)

</details>

`src/backend/commands/ddl.zig` is the single module that executes schema-changing and maintenance statements: CREATE TABLE, CREATE INDEX, ALTER TABLE ADD PRIMARY KEY / ADD UNIQUE, DROP TABLE / DROP INDEX, CREATE DATABASE, TRUNCATE, and VACUUM / ANALYZE. It never decides transaction boundaries itself. Per its module header, every operation "runs inside the caller's transaction"; the dispatcher in `src/backend/tcop/query.zig` owns the statement protocol. Each command combines four side effects. It writes catalog rows through the `Database` session in `catalog_access.zig`. It creates or retires relation files through `smgr`. It writes WAL records (RM_SMGR, RM_DBASE, RM_HEAP). And it queues relcache invalidations on the backend, which are broadcast at transaction end.

Control enters from `Session.runInner` / `Session.runUtility` in `src/backend/tcop/query.zig` (and, for VACUUM/ANALYZE, also from the autovacuum worker through `ddl.AutovacuumBinding`, wired up in `src/main.zig`). Control leaves toward the catalog layer (`catalog_access.zig`, `catalog.zig`), the storage manager (`smgr.zig`), the B-tree access method (`nbtree.btbuild`, `nbtree.createEmptyIndex`), the heap (`heapam.heapBeginScan`, `vacuum.vacuumRelation`, `vacuum.analyzeRelation`), and the WAL (`cluster.walInsertMain`). The module also lists what it does not support: no `pg_depend` rows, no DEFAULT/CHECK/FK constraints, no temporary or unlogged tables, and no DROP DATABASE (all rejected with `0A000`). Index operator-class OIDs are stored as 0.

## Components

- [17.1 CREATE TABLE](17-DDL-Commands/17.1-CREATE-TABLE.md): `ddl.zig:createTable` validates the column list, creates the heap file, inserts the `pg_class`, `pg_type` (row type) and `pg_attribute` rows, then builds the PRIMARY KEY / UNIQUE indexes by calling `createIndex`.
- [17.2 CREATE INDEX and ADD PRIMARY KEY](17-DDL-Commands/17.2-CREATE-INDEX-and-ADD-PRIMARY-KEY.md): `ddl.zig:createIndex` (also behind `alterTableAddPrimaryKey` and ADD UNIQUE) writes `pg_class`/`pg_attribute`/`pg_index`/`pg_constraint` rows, scans the heap with `collectBuildEntries`, and calls `nbtree.btbuild`.
- [17.3 DROP, CREATE DATABASE, TRUNCATE and VACUUM](17-DDL-Commands/17.3-DROP-CREATE-DATABASE-TRUNCATE-and-VACUUM.md): `dropTable` / `dropIndex` remove catalog rows and register pending file deletes. `createDatabase` copies the template directory after a WAL record. `truncateTable` swaps in new relfilenodes. `vacuumAnalyze` and `AutovacuumBinding` drive `vacuum.zig`.

## Subsystem diagram

```mermaid
flowchart TD
    Q["tcop/query.zig: Session.runInner"] -->|"CREATE TABLE"| CT["ddl.zig: createTable"]
    Q -->|"CREATE INDEX / ALTER"| CI["ddl.zig: createIndex"]
    Q -->|"DROP"| DR["ddl.zig: dropTable / dropIndex"]
    U["tcop/query.zig: Session.runUtility"] -->|"CREATE DATABASE"| CD["ddl.zig: createdbStmt -> createDatabase"]
    U -->|"TRUNCATE"| TR["ddl.zig: truncateStmt -> truncateTable"]
    U -->|"VACUUM / ANALYZE"| VA["ddl.zig: vacuumStmt -> vacuumAnalyze"]
    AV["main.zig: AutovacuumBinding hooks"] --> VA
    CT -->|"PK / UNIQUE"| CI
    CT --> RF["ddl.zig: createRelationFile"]
    CI --> RF
    TR --> RF
    RF --> SM["storage/smgr/smgr.zig"]
    RF --> WAL["cluster.walInsertMain"]
    CI --> BT["access/nbtree/nbtree.zig: btbuild"]
    TR --> BT
    VA --> VAC["access/heap/vacuum.zig"]
    CT --> CAT["catalog/catalog_access.zig: Database"]
    CI --> CAT
    DR --> CAT
    CD --> CAT
    DR --> XB["xact Backend: pending deletes, invalidations"]
```

## Data flow

The main path is a CREATE TABLE with an inline PRIMARY KEY:

1. `src/backend/tcop/query.zig:Session.runInner` matches the analyzed `.create_table` statement, calls `ensureWriteXid`, then `execCreateTable`, which converts the analyzed columns into `ddl.ColumnSpec` values and calls `ddl.createTable`.
2. `src/backend/commands/ddl.zig:createTable` rejects empty or duplicate column lists and unknown type OIDs. It resolves the schema (default `catalog.PG_PUBLIC_NAMESPACE`) and checks for an existing relation, honoring `if_not_exists` with a NOTICE.
3. It allocates a table OID and a row-type OID, then calls `createRelationFile`. That function creates the main fork through `smgr.create`, writes an `XLOG_SMGR_CREATE` (0x10) record and calls `backend.registerPendingCreate`, so the file is unlinked if the transaction aborts.
4. Catalog rows are inserted with `db.catalogInsert` for `pg_class` (1259), `pg_type` (1247) and one `pg_attribute` (1249) row per column. Primary-key columns are forced `attnotnull`. After that come `commandCounterIncrement` and `registerInvalidation`.
5. For the primary key, each table-level UNIQUE list and each inline UNIQUE column, `createTable` calls `ddl.zig:createIndex`. That function writes `pg_class` / `pg_attribute` / `pg_index` (2610) and, for keys, `pg_constraint` (2606). It flips `relhasindex`, collects existing tuples with `collectBuildEntries` (a `SnapshotSelf`-style `.self` heap scan) and calls `nbtree.btbuild`. `error.UniqueViolation` becomes a `unique_violation` SQL error.
6. Finally `db.evictRelation` drops the cached relcache entry. The transaction commit (owned by the caller) broadcasts the queued invalidations.

```mermaid
sequenceDiagram
    participant S as "query.zig Session"
    participant D as "ddl.zig"
    participant DB as "catalog_access Database"
    participant SM as "smgr"
    participant BK as "xact Backend"
    participant BT as "nbtree"
    S->>D: createTable with columns, table_pk, table_uniques
    D->>BK: ensureXid
    D->>SM: create main fork
    D->>DB: walInsertMain XLOG_SMGR_CREATE
    D->>BK: registerPendingCreate
    D->>DB: catalogInsert pg_class, pg_type, pg_attribute
    D->>BK: commandCounterIncrement, registerInvalidation
    D->>D: createIndex for PK and UNIQUE
    D->>DB: catalogInsert pg_index, pg_constraint
    D->>BT: btbuild over heap entries
    D->>DB: evictRelation
    D-->>S: table OID
```

## Shared data types

The public request types are plain structs. The SQL front end (`query.zig`) fills them in and the `ddl.zig` entry points consume them.

```zig
// src/backend/commands/ddl.zig:ColumnSpec (line 220)
pub const ColumnSpec = struct {
    name: []const u8,
    type_oid: Oid,
    typmod: i32 = -1,
    not_null: bool = false,
    primary_key: bool = false,
    unique: bool = false,
};

// src/backend/commands/ddl.zig:CreateTableOptions (line 229)
pub const CreateTableOptions = struct {
    if_not_exists: bool = false,
};
```

`ColumnSpec` describes one column. `type_oid` must be known to `catalog.typeInfo`, and `typmod` carries a length or precision modifier (-1 = none). Inline `primary_key` flags are used only when no table-level key list is passed to `createTable`; the table-level list wins. A `unique` column that is also a PK column gets no extra index.

```zig
// src/backend/commands/ddl.zig:IndexColumn (line 359)
pub const IndexColumn = struct {
    name: []const u8,
    desc: bool = false,
    nulls_first: ?bool = null,
};

// src/backend/commands/ddl.zig:CreateIndexSpec (line 365)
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
```

`IndexColumn` is encoded into `pg_index.indoption`: bit 1 is DESC, and bit 2 is NULLS FIRST, where `nulls_first == null` defaults to the value of `desc`. `CreateIndexSpec` is the single request shape shared by CREATE TABLE keys, CREATE INDEX, ADD PRIMARY KEY and ADD UNIQUE. `primary_key` implies uniqueness and is rejected if the table already has `rd_pkindex`. `columns.len` is limited to `nbtree.INDEX_MAX_KEYS`. `fillfactor` reaches only the index build.

```zig
// src/backend/commands/ddl.zig:AutovacuumBinding (line 1043)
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
    // ...
};
```

`AutovacuumBinding` adapts one `Database` session to the `autovacuum.Hooks` callback interface. Each hook wraps its work in `statementBegin` / `statementEnd`, so it runs as its own implicit transaction. `src/main.zig` builds one binding on the `postgres` database.

## Key design decisions

- **Transactional file lifecycle.** New files are WAL-logged and registered as pending creates (`createRelationFile`). Dropped or truncated files are only registered as pending deletes (`registerPendingDelete`), so rollback leaves the old data intact.
- **TRUNCATE is a relfilenode swap.** `truncateTable` creates a fresh file for the heap and every index (indexes get `nbtree.createEmptyIndex`), points `pg_class.relfilenode` at it, and logs `XLOG_HEAP_TRUNCATE` (0x30) with the new filenodes.
- **CREATE DATABASE is WAL-first file copy.** `createDatabase` logs `XLOG_DBASE_CREATE_FILE_COPY`, flushes the WAL and all buffers, then copies `base/<template oid>` file by file. It refuses to run inside an explicit transaction block, and so does VACUUM (ANALYZE may).
- **Index build visibility.** `btbuild` indexes only tuples visible to the building transaction (`.self` scan in `collectBuildEntries`), as the module header states.
- **Parse-tree adapters vs analyzed path.** `ddl.zig` exposes `createTableStmt`, `createIndexStmt`, `dropStmt` and `alterTableStmt` adapters over raw parse nodes. However, `query.zig` drives CREATE TABLE / INDEX / ALTER / DROP from analyzed statements and calls `createTable`, `createIndex`, `alterTableAddPrimaryKey`, `dropTable` and `dropIndex` directly. Only `createdbStmt`, `truncateStmt` and `vacuumStmt` are used from `runUtility`.
- **Shared helpers.** `indexDescFor` rebuilds an `nbtree.IndexDesc` from `pg_index`. Besides VACUUM and TRUNCATE inside this module, `query.zig` uses it to build executor and planner index handles.

See also: [16 Catalog](16-Catalog.md), [13 B-Tree Indexes](13-B-Tree-Indexes.md), [14 Transactions](14-Transactions.md), [18 Background Workers](18-Background-Workers.md), [6 Query Coordination](6-Query-Coordination.md).

Sources:
- src/backend/commands/ddl.zig
- src/backend/tcop/query.zig
- src/main.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
