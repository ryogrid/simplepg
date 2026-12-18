//! Minimal catalog definitions + bootstrap initial data (design/04 §7.1,
//! decision D2 own initdb). Relation OIDs and column lists verified
//! against PostgreSQL REL_19_0 src/include/catalog/*.h (CATALOG macros);
//! seed OIDs verified against the corresponding *.dat files.
//! Column layouts are identical to PostgreSQL's for retained catalogs.
//! Omitted catalogs (pg_policy, pg_rewrite, ...) simply do not exist.
//! pg_replication_origin is deliberately absent (no replication).

const std = @import("std");
const types = @import("../utils/adt/types.zig");
const Datum = @import("../utils/adt/datum.zig").Datum;
const bufpage = @import("../storage/page/bufpage.zig");

pub const Oid = types.Oid;
pub const InvalidOid: Oid = 0;
pub const FirstNormalObjectId: Oid = 16384;

// Catalog-internal type OIDs not in the user type registry (pg_type.dat).
pub const REGPROCOID: Oid = types.REGPROCOID;
pub const INT2VECTOROID: Oid = 22;
pub const XIDOID: Oid = 28;
pub const OIDVECTOROID: Oid = 30;
pub const PG_NODE_TREEOID: Oid = 194;
pub const ANYARRAYOID: Oid = 2277;

// Well-known object OIDs (verified in *.dat / headers, REL_19_0).
pub const PG_CATALOG_NAMESPACE: Oid = 11;
pub const PG_TOAST_NAMESPACE: Oid = 99;
pub const PG_PUBLIC_NAMESPACE: Oid = 2200;
/// information_schema is created by initdb SQL in PostgreSQL (no fixed
/// OID); simplepg assigns the first normal OID at bootstrap.
pub const INFORMATION_SCHEMA_NAMESPACE: Oid = FirstNormalObjectId;
pub const BOOTSTRAP_SUPERUSERID: Oid = 10;
pub const TEMPLATE1_DB_OID: Oid = 1;
pub const TEMPLATE0_DB_OID: Oid = 4;
pub const POSTGRES_DB_OID: Oid = 5;
pub const DEFAULTTABLESPACE_OID: Oid = 1663;
pub const GLOBALTABLESPACE_OID: Oid = 1664;
pub const HEAP_TABLE_AM_OID: Oid = 2;
pub const BTREE_AM_OID: Oid = 403;
pub const DEFAULT_COLLATION_OID: Oid = 100;
pub const C_COLLATION_OID: Oid = 950;
pub const POSIX_COLLATION_OID: Oid = 951;

pub const ColumnDef = struct {
    name: []const u8,
    type_oid: Oid,
};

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

pub const catalogs = [_]CatalogDef{
    .{ .oid = 2601, .name = "pg_am", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "amname", .type_oid = types.NAMEOID },
        .{ .name = "amhandler", .type_oid = REGPROCOID },
        .{ .name = "amtype", .type_oid = types.CHAROID },
    } },
    .{ .oid = 1249, .name = "pg_attribute", .shared = false, .columns = &.{
        .{ .name = "attrelid", .type_oid = types.OIDOID },
        .{ .name = "attname", .type_oid = types.NAMEOID },
        .{ .name = "atttypid", .type_oid = types.OIDOID },
        .{ .name = "attlen", .type_oid = types.INT2OID },
        .{ .name = "attnum", .type_oid = types.INT2OID },
        .{ .name = "atttypmod", .type_oid = types.INT4OID },
        .{ .name = "attndims", .type_oid = types.INT2OID },
        .{ .name = "attbyval", .type_oid = types.BOOLOID },
        .{ .name = "attalign", .type_oid = types.CHAROID },
        .{ .name = "attstorage", .type_oid = types.CHAROID },
        .{ .name = "attcompression", .type_oid = types.CHAROID },
        .{ .name = "attnotnull", .type_oid = types.BOOLOID },
        .{ .name = "atthasdef", .type_oid = types.BOOLOID },
        .{ .name = "atthasmissing", .type_oid = types.BOOLOID },
        .{ .name = "attidentity", .type_oid = types.CHAROID },
        .{ .name = "attgenerated", .type_oid = types.CHAROID },
        .{ .name = "attisdropped", .type_oid = types.BOOLOID },
        .{ .name = "attislocal", .type_oid = types.BOOLOID },
        .{ .name = "attinhcount", .type_oid = types.INT2OID },
        .{ .name = "attcollation", .type_oid = types.OIDOID },
        .{ .name = "attstattarget", .type_oid = types.INT2OID },
        .{ .name = "attmissingval", .type_oid = ANYARRAYOID },
    } },
    .{ .oid = 1260, .name = "pg_authid", .shared = true, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "rolname", .type_oid = types.NAMEOID },
        .{ .name = "rolsuper", .type_oid = types.BOOLOID },
        .{ .name = "rolinherit", .type_oid = types.BOOLOID },
        .{ .name = "rolcreaterole", .type_oid = types.BOOLOID },
        .{ .name = "rolcreatedb", .type_oid = types.BOOLOID },
        .{ .name = "rolcanlogin", .type_oid = types.BOOLOID },
        .{ .name = "rolreplication", .type_oid = types.BOOLOID },
        .{ .name = "rolbypassrls", .type_oid = types.BOOLOID },
        .{ .name = "rolconnlimit", .type_oid = types.INT4OID },
        .{ .name = "rolpassword", .type_oid = types.TEXTOID },
        .{ .name = "rolvaliduntil", .type_oid = types.TIMESTAMPTZOID },
    } },
    .{ .oid = 2605, .name = "pg_cast", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "castsource", .type_oid = types.OIDOID },
        .{ .name = "casttarget", .type_oid = types.OIDOID },
        .{ .name = "castfunc", .type_oid = types.OIDOID },
        .{ .name = "castcontext", .type_oid = types.CHAROID },
        .{ .name = "castmethod", .type_oid = types.CHAROID },
    } },
    .{ .oid = 1259, .name = "pg_class", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "relname", .type_oid = types.NAMEOID },
        .{ .name = "relnamespace", .type_oid = types.OIDOID },
        .{ .name = "reltype", .type_oid = types.OIDOID },
        .{ .name = "reloftype", .type_oid = types.OIDOID },
        .{ .name = "relowner", .type_oid = types.OIDOID },
        .{ .name = "relam", .type_oid = types.OIDOID },
        .{ .name = "relfilenode", .type_oid = types.OIDOID },
        .{ .name = "reltablespace", .type_oid = types.OIDOID },
        .{ .name = "relpages", .type_oid = types.INT4OID },
        .{ .name = "reltuples", .type_oid = types.FLOAT4OID },
        .{ .name = "relallvisible", .type_oid = types.INT4OID },
        .{ .name = "relallfrozen", .type_oid = types.INT4OID },
        .{ .name = "reltoastrelid", .type_oid = types.OIDOID },
        .{ .name = "relhasindex", .type_oid = types.BOOLOID },
        .{ .name = "relisshared", .type_oid = types.BOOLOID },
        .{ .name = "relpersistence", .type_oid = types.CHAROID },
        .{ .name = "relkind", .type_oid = types.CHAROID },
        .{ .name = "relnatts", .type_oid = types.INT2OID },
        .{ .name = "relchecks", .type_oid = types.INT2OID },
        .{ .name = "relhasrules", .type_oid = types.BOOLOID },
        .{ .name = "relhastriggers", .type_oid = types.BOOLOID },
        .{ .name = "relhassubclass", .type_oid = types.BOOLOID },
        .{ .name = "relrowsecurity", .type_oid = types.BOOLOID },
        .{ .name = "relforcerowsecurity", .type_oid = types.BOOLOID },
        .{ .name = "relispopulated", .type_oid = types.BOOLOID },
        .{ .name = "relreplident", .type_oid = types.CHAROID },
        .{ .name = "relispartition", .type_oid = types.BOOLOID },
        .{ .name = "relrewrite", .type_oid = types.OIDOID },
        .{ .name = "relfrozenxid", .type_oid = XIDOID },
        .{ .name = "relminmxid", .type_oid = XIDOID },
        .{ .name = "relpartbound", .type_oid = PG_NODE_TREEOID },
    } },
    .{ .oid = 2604, .name = "pg_attrdef", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "adrelid", .type_oid = types.OIDOID },
        .{ .name = "adnum", .type_oid = types.INT2OID },
        .{ .name = "adbin", .type_oid = PG_NODE_TREEOID },
    } },
    .{ .oid = 6104, .name = "pg_publication", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "pubname", .type_oid = types.NAMEOID },
        .{ .name = "pubowner", .type_oid = types.OIDOID },
        .{ .name = "puballtables", .type_oid = types.BOOLOID },
        .{ .name = "pubinsert", .type_oid = types.BOOLOID },
        .{ .name = "pubupdate", .type_oid = types.BOOLOID },
        .{ .name = "pubdelete", .type_oid = types.BOOLOID },
        .{ .name = "pubtruncate", .type_oid = types.BOOLOID },
        .{ .name = "pubviaroot", .type_oid = types.BOOLOID },
    } },
    .{ .oid = 6106, .name = "pg_publication_rel", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "prpubid", .type_oid = types.OIDOID },
        .{ .name = "prrelid", .type_oid = types.OIDOID },
        .{ .name = "prqual", .type_oid = PG_NODE_TREEOID },
        .{ .name = "prattrs", .type_oid = INT2VECTOROID },
        .{ .name = "prexcept", .type_oid = types.BOOLOID },
    } },
    .{ .oid = 3456, .name = "pg_collation", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "collname", .type_oid = types.NAMEOID },
        .{ .name = "collnamespace", .type_oid = types.OIDOID },
        .{ .name = "collowner", .type_oid = types.OIDOID },
        .{ .name = "collprovider", .type_oid = types.CHAROID },
        .{ .name = "collisdeterministic", .type_oid = types.BOOLOID },
        .{ .name = "collencoding", .type_oid = types.INT4OID },
        .{ .name = "collcollate", .type_oid = types.TEXTOID },
        .{ .name = "collctype", .type_oid = types.TEXTOID },
        .{ .name = "colllocale", .type_oid = types.TEXTOID },
        .{ .name = "collicurules", .type_oid = types.TEXTOID },
        .{ .name = "collversion", .type_oid = types.TEXTOID },
    } },
    .{ .oid = 2606, .name = "pg_constraint", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "conname", .type_oid = types.NAMEOID },
        .{ .name = "connamespace", .type_oid = types.OIDOID },
        .{ .name = "contype", .type_oid = types.CHAROID },
        .{ .name = "condeferrable", .type_oid = types.BOOLOID },
        .{ .name = "condeferred", .type_oid = types.BOOLOID },
        .{ .name = "conenforced", .type_oid = types.BOOLOID },
        .{ .name = "convalidated", .type_oid = types.BOOLOID },
        .{ .name = "conrelid", .type_oid = types.OIDOID },
        .{ .name = "contypid", .type_oid = types.OIDOID },
        .{ .name = "conindid", .type_oid = types.OIDOID },
        .{ .name = "conparentid", .type_oid = types.OIDOID },
        .{ .name = "confrelid", .type_oid = types.OIDOID },
        .{ .name = "confupdtype", .type_oid = types.CHAROID },
        .{ .name = "confdeltype", .type_oid = types.CHAROID },
        .{ .name = "confmatchtype", .type_oid = types.CHAROID },
        .{ .name = "conislocal", .type_oid = types.BOOLOID },
        .{ .name = "coninhcount", .type_oid = types.INT2OID },
        .{ .name = "connoinherit", .type_oid = types.BOOLOID },
        .{ .name = "conperiod", .type_oid = types.BOOLOID },
        .{ .name = "conbin", .type_oid = PG_NODE_TREEOID },
    } },
    .{ .oid = 1262, .name = "pg_database", .shared = true, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "datname", .type_oid = types.NAMEOID },
        .{ .name = "datdba", .type_oid = types.OIDOID },
        .{ .name = "encoding", .type_oid = types.INT4OID },
        .{ .name = "datlocprovider", .type_oid = types.CHAROID },
        .{ .name = "datistemplate", .type_oid = types.BOOLOID },
        .{ .name = "datallowconn", .type_oid = types.BOOLOID },
        .{ .name = "dathasloginevt", .type_oid = types.BOOLOID },
        .{ .name = "datconnlimit", .type_oid = types.INT4OID },
        .{ .name = "datfrozenxid", .type_oid = XIDOID },
        .{ .name = "datminmxid", .type_oid = XIDOID },
        .{ .name = "dattablespace", .type_oid = types.OIDOID },
        .{ .name = "datcollate", .type_oid = types.TEXTOID },
        .{ .name = "datctype", .type_oid = types.TEXTOID },
        .{ .name = "datlocale", .type_oid = types.TEXTOID },
        .{ .name = "daticurules", .type_oid = types.TEXTOID },
        .{ .name = "datcollversion", .type_oid = types.TEXTOID },
        // PG: datacl aclitem[]; text stand-in (always NULL, no ACLs v1)
        // so psql \l can select it.
        .{ .name = "datacl", .type_oid = types.TEXTOID },
    } },
    .{ .oid = 2608, .name = "pg_depend", .shared = false, .columns = &.{
        .{ .name = "classid", .type_oid = types.OIDOID },
        .{ .name = "objid", .type_oid = types.OIDOID },
        .{ .name = "objsubid", .type_oid = types.INT4OID },
        .{ .name = "refclassid", .type_oid = types.OIDOID },
        .{ .name = "refobjid", .type_oid = types.OIDOID },
        .{ .name = "refobjsubid", .type_oid = types.INT4OID },
        .{ .name = "deptype", .type_oid = types.CHAROID },
    } },
    .{ .oid = 2610, .name = "pg_index", .shared = false, .columns = &.{
        .{ .name = "indexrelid", .type_oid = types.OIDOID },
        .{ .name = "indrelid", .type_oid = types.OIDOID },
        .{ .name = "indnatts", .type_oid = types.INT2OID },
        .{ .name = "indnkeyatts", .type_oid = types.INT2OID },
        .{ .name = "indisunique", .type_oid = types.BOOLOID },
        .{ .name = "indnullsnotdistinct", .type_oid = types.BOOLOID },
        .{ .name = "indisprimary", .type_oid = types.BOOLOID },
        .{ .name = "indisexclusion", .type_oid = types.BOOLOID },
        .{ .name = "indimmediate", .type_oid = types.BOOLOID },
        .{ .name = "indisclustered", .type_oid = types.BOOLOID },
        .{ .name = "indisvalid", .type_oid = types.BOOLOID },
        .{ .name = "indcheckxmin", .type_oid = types.BOOLOID },
        .{ .name = "indisready", .type_oid = types.BOOLOID },
        .{ .name = "indislive", .type_oid = types.BOOLOID },
        .{ .name = "indisreplident", .type_oid = types.BOOLOID },
        .{ .name = "indkey", .type_oid = INT2VECTOROID },
        .{ .name = "indcollation", .type_oid = OIDVECTOROID },
        .{ .name = "indclass", .type_oid = OIDVECTOROID },
        .{ .name = "indoption", .type_oid = INT2VECTOROID },
        .{ .name = "indexprs", .type_oid = PG_NODE_TREEOID },
        .{ .name = "indpred", .type_oid = PG_NODE_TREEOID },
    } },
    .{ .oid = 2615, .name = "pg_namespace", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "nspname", .type_oid = types.NAMEOID },
        .{ .name = "nspowner", .type_oid = types.OIDOID },
    } },
    .{ .oid = 2617, .name = "pg_operator", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "oprname", .type_oid = types.NAMEOID },
        .{ .name = "oprnamespace", .type_oid = types.OIDOID },
        .{ .name = "oprowner", .type_oid = types.OIDOID },
        .{ .name = "oprkind", .type_oid = types.CHAROID },
        .{ .name = "oprcanmerge", .type_oid = types.BOOLOID },
        .{ .name = "oprcanhash", .type_oid = types.BOOLOID },
        .{ .name = "oprleft", .type_oid = types.OIDOID },
        .{ .name = "oprright", .type_oid = types.OIDOID },
        .{ .name = "oprresult", .type_oid = types.OIDOID },
        .{ .name = "oprcom", .type_oid = types.OIDOID },
        .{ .name = "oprnegate", .type_oid = types.OIDOID },
        .{ .name = "oprcode", .type_oid = REGPROCOID },
        .{ .name = "oprrest", .type_oid = REGPROCOID },
        .{ .name = "oprjoin", .type_oid = REGPROCOID },
    } },
    .{ .oid = 1255, .name = "pg_proc", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "proname", .type_oid = types.NAMEOID },
        .{ .name = "pronamespace", .type_oid = types.OIDOID },
        .{ .name = "proowner", .type_oid = types.OIDOID },
        .{ .name = "prolang", .type_oid = types.OIDOID },
        .{ .name = "procost", .type_oid = types.FLOAT4OID },
        .{ .name = "prorows", .type_oid = types.FLOAT4OID },
        .{ .name = "provariadic", .type_oid = types.OIDOID },
        .{ .name = "prosupport", .type_oid = REGPROCOID },
        .{ .name = "prokind", .type_oid = types.CHAROID },
        .{ .name = "prosecdef", .type_oid = types.BOOLOID },
        .{ .name = "proleakproof", .type_oid = types.BOOLOID },
        .{ .name = "proisstrict", .type_oid = types.BOOLOID },
        .{ .name = "proretset", .type_oid = types.BOOLOID },
        .{ .name = "provolatile", .type_oid = types.CHAROID },
        .{ .name = "proparallel", .type_oid = types.CHAROID },
        .{ .name = "pronargs", .type_oid = types.INT2OID },
        .{ .name = "pronargdefaults", .type_oid = types.INT2OID },
        .{ .name = "prorettype", .type_oid = types.OIDOID },
        .{ .name = "proargtypes", .type_oid = OIDVECTOROID },
        .{ .name = "proargdefaults", .type_oid = PG_NODE_TREEOID },
        .{ .name = "prosrc", .type_oid = types.TEXTOID },
        .{ .name = "probin", .type_oid = types.TEXTOID },
        .{ .name = "prosqlbody", .type_oid = PG_NODE_TREEOID },
    } },
    .{ .oid = 1213, .name = "pg_tablespace", .shared = true, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "spcname", .type_oid = types.NAMEOID },
        .{ .name = "spcowner", .type_oid = types.OIDOID },
    } },
    .{ .oid = 1247, .name = "pg_type", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "typname", .type_oid = types.NAMEOID },
        .{ .name = "typnamespace", .type_oid = types.OIDOID },
        .{ .name = "typowner", .type_oid = types.OIDOID },
        .{ .name = "typlen", .type_oid = types.INT2OID },
        .{ .name = "typbyval", .type_oid = types.BOOLOID },
        .{ .name = "typtype", .type_oid = types.CHAROID },
        .{ .name = "typcategory", .type_oid = types.CHAROID },
        .{ .name = "typispreferred", .type_oid = types.BOOLOID },
        .{ .name = "typisdefined", .type_oid = types.BOOLOID },
        .{ .name = "typdelim", .type_oid = types.CHAROID },
        .{ .name = "typrelid", .type_oid = types.OIDOID },
        .{ .name = "typsubscript", .type_oid = REGPROCOID },
        .{ .name = "typelem", .type_oid = types.OIDOID },
        .{ .name = "typarray", .type_oid = types.OIDOID },
        .{ .name = "typinput", .type_oid = REGPROCOID },
        .{ .name = "typoutput", .type_oid = REGPROCOID },
        .{ .name = "typreceive", .type_oid = REGPROCOID },
        .{ .name = "typsend", .type_oid = REGPROCOID },
        .{ .name = "typmodin", .type_oid = REGPROCOID },
        .{ .name = "typmodout", .type_oid = REGPROCOID },
        .{ .name = "typanalyze", .type_oid = REGPROCOID },
        .{ .name = "typalign", .type_oid = types.CHAROID },
        .{ .name = "typstorage", .type_oid = types.CHAROID },
        .{ .name = "typnotnull", .type_oid = types.BOOLOID },
        .{ .name = "typbasetype", .type_oid = types.OIDOID },
        .{ .name = "typtypmod", .type_oid = types.INT4OID },
        .{ .name = "typndims", .type_oid = types.INT4OID },
        .{ .name = "typcollation", .type_oid = types.OIDOID },
        .{ .name = "typdefaultbin", .type_oid = PG_NODE_TREEOID },
        .{ .name = "typdefault", .type_oid = types.TEXTOID },
    } },
    // Empty-but-present catalogs psql \d queries unconditionally
    // (no partitions/policies/publications/statistics in v1, so
    // these stay empty; column subsets cover the \d query surface,
    // array columns are text stand-ins like pg_database.datacl).
    .{ .oid = 2611, .name = "pg_inherits", .shared = false, .columns = &.{
        .{ .name = "inhrelid", .type_oid = types.OIDOID },
        .{ .name = "inhparent", .type_oid = types.OIDOID },
        .{ .name = "inhseqno", .type_oid = types.INT4OID },
        .{ .name = "inhdetachpending", .type_oid = types.BOOLOID },
    } },
    .{ .oid = 3256, .name = "pg_policy", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "polname", .type_oid = types.NAMEOID },
        .{ .name = "polrelid", .type_oid = types.OIDOID },
        .{ .name = "polcmd", .type_oid = types.CHAROID },
        .{ .name = "polpermissive", .type_oid = types.BOOLOID },
        .{ .name = "polroles", .type_oid = types.TEXTOID },
        .{ .name = "polqual", .type_oid = PG_NODE_TREEOID },
        .{ .name = "polwithcheck", .type_oid = PG_NODE_TREEOID },
    } },
    .{ .oid = 3381, .name = "pg_statistic_ext", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "stxrelid", .type_oid = types.OIDOID },
        .{ .name = "stxname", .type_oid = types.NAMEOID },
        .{ .name = "stxnamespace", .type_oid = types.OIDOID },
        .{ .name = "stxowner", .type_oid = types.OIDOID },
        .{ .name = "stxstattarget", .type_oid = types.INT2OID },
        .{ .name = "stxkeys", .type_oid = INT2VECTOROID },
        .{ .name = "stxkind", .type_oid = types.TEXTOID },
    } },
    .{ .oid = 6237, .name = "pg_publication_namespace", .shared = false, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "pnpubid", .type_oid = types.OIDOID },
        .{ .name = "pnnspid", .type_oid = types.OIDOID },
    } },
    // pg_roles is a view over pg_authid in PostgreSQL; v1 keeps a
    // seeded table with the same name/columns psql reads.
    .{ .oid = 2616, .name = "pg_roles", .shared = true, .columns = &.{
        .{ .name = "oid", .type_oid = types.OIDOID },
        .{ .name = "rolname", .type_oid = types.NAMEOID },
        .{ .name = "rolsuper", .type_oid = types.BOOLOID },
        .{ .name = "rolinherit", .type_oid = types.BOOLOID },
        .{ .name = "rolcreaterole", .type_oid = types.BOOLOID },
        .{ .name = "rolcreatedb", .type_oid = types.BOOLOID },
        .{ .name = "rolcanlogin", .type_oid = types.BOOLOID },
        .{ .name = "rolreplication", .type_oid = types.BOOLOID },
        .{ .name = "rolconnlimit", .type_oid = types.INT4OID },
        .{ .name = "rolpassword", .type_oid = types.TEXTOID },
        .{ .name = "rolvaliduntil", .type_oid = types.TIMESTAMPTZOID },
        .{ .name = "rolbypassrls", .type_oid = types.BOOLOID },
        .{ .name = "rolconfig", .type_oid = types.TEXTOID },
    } },
};

pub fn lookupCatalog(oid: Oid) ?*const CatalogDef {
    for (&catalogs) |*c| if (c.oid == oid) return c;
    return null;
}
pub fn lookupCatalogByName(name: []const u8) ?*const CatalogDef {
    for (&catalogs) |*c| if (std.mem.eql(u8, c.name, name)) return c;
    return null;
}

/// Type metadata for catalog-internal types, for tuple formation and
/// pg_type seed rows. typlen/align from pg_type.dat (REL_19_0).
pub const internal_types = [_]types.TypeInfo{
    .{ .oid = INT2VECTOROID, .name = "int2vector", .typlen = -1, .typbyval = false, .typalign = 'i' },
    .{ .oid = XIDOID, .name = "xid", .typlen = 4, .typbyval = true, .typalign = 'i' },
    .{ .oid = OIDVECTOROID, .name = "oidvector", .typlen = -1, .typbyval = false, .typalign = 'i' },
    .{ .oid = PG_NODE_TREEOID, .name = "pg_node_tree", .typlen = -1, .typbyval = false, .typalign = 'i' },
    .{ .oid = ANYARRAYOID, .name = "anyarray", .typlen = -1, .typbyval = false, .typalign = 'i' },
};

pub fn typeInfo(oid: Oid) ?types.TypeInfo {
    if (types.lookup(oid)) |t| return t;
    for (internal_types) |t| if (t.oid == oid) return t;
    return null;
}

// ---------------------------------------------------------------------
// Tuple formation against bufpage/Datum only (storage is parallel work).
// HeapTupleHeaderData layout (htup_details.h): xmin,xmax,cid u32 each,
// ctid (block u32, offset u16), infomask2 u16, infomask u16, hoff u8.
// ---------------------------------------------------------------------
pub const SizeofHeapTupleHeader: usize = 23;
pub const HEAP_HASNULL: u16 = 0x0001;
pub const HEAP_HASVARWIDTH: u16 = 0x0002;
pub const HEAP_XMIN_COMMITTED: u16 = 0x0100;
pub const HEAP_XMIN_INVALID: u16 = 0x0200;
pub const HEAP_XMIN_FROZEN: u16 = HEAP_XMIN_COMMITTED | HEAP_XMIN_INVALID;
pub const HEAP_XMAX_INVALID: u16 = 0x0800;

fn alignUp(v: usize, a: usize) usize {
    return (v + a - 1) & ~(a - 1);
}
fn attAlign(typalign: u8) usize {
    return switch (typalign) {
        'c' => 1,
        's' => 2,
        'i' => 4,
        'd' => 8,
        else => 1,
    };
}

/// Form an on-disk heap tuple. Bootstrap tuples are frozen
/// (HEAP_XMIN_FROZEN, xmax invalid), as PostgreSQL bootstrap does.
/// `bytes` Datums for varlena types are payload (header added here);
/// for int2vector/oidvector/pg_node_tree/anyarray they must already be
/// complete on-disk images (documented simplification).
pub fn formTuple(alloc: std.mem.Allocator, def: *const CatalogDef, values: []const Datum) ![]u8 {
    std.debug.assert(values.len == def.columns.len);
    const natts = def.columns.len;
    const bitmap_len = (natts + 7) / 8;
    const hoff = alignUp(SizeofHeapTupleHeader + bitmap_len, bufpage.MAXALIGN);
    var buf = try std.ArrayList(u8).initCapacity(alloc, hoff + 256);
    errdefer buf.deinit(alloc);
    try buf.appendNTimes(alloc, 0, hoff);
    var has_null = false;
    var has_varwidth = false;
    for (def.columns, values, 0..) |col, val, i| {
        if (val.isNull()) {
            has_null = true;
            continue;
        }
        buf.items[SizeofHeapTupleHeader + i / 8] |= @as(u8, 1) << @intCast(i % 8);
        const ti = typeInfo(col.type_oid) orelse return error.UnknownCatalogType;
        if (ti.typlen == -1) has_varwidth = true;
        // varlena short headers allow 'c' alignment in PostgreSQL when
        // the 1-byte form is used; keep it simple: align per typalign
        // except short-form varlena which is byte-aligned.
        const payload_len: usize = if (ti.typlen == -1) val.bytes.len else @intCast(ti.typlen);
        const short_form = ti.typlen == -1 and payload_len + 1 <= 126 and
            col.type_oid != INT2VECTOROID and col.type_oid != OIDVECTOROID and
            col.type_oid != PG_NODE_TREEOID and col.type_oid != ANYARRAYOID;
        const a: usize = if (short_form) 1 else attAlign(ti.typalign);
        const padded = alignUp(buf.items.len, a);
        try buf.appendNTimes(alloc, 0, padded - buf.items.len);
        switch (col.type_oid) {
            types.BOOLOID => try buf.append(alloc, if (val.bool) 1 else 0),
            types.CHAROID => try buf.append(alloc, if (val.bytes.len > 0) val.bytes[0] else 0),
            types.NAMEOID => {
                var namebuf: [64]u8 = @splat(0);
                @memcpy(namebuf[0..@min(val.bytes.len, 63)], val.bytes[0..@min(val.bytes.len, 63)]);
                try buf.appendSlice(alloc, &namebuf);
            },
            types.INT2OID => try appendInt(&buf, alloc, i16, @intCast(val.int)),
            types.INT4OID => try appendInt(&buf, alloc, i32, @intCast(val.int)),
            types.INT8OID, types.TIMESTAMPOID, types.TIMESTAMPTZOID => try appendInt(&buf, alloc, i64, val.int),
            types.OIDOID, REGPROCOID, types.REGCLASSOID, types.REGTYPEOID, XIDOID => try appendInt(&buf, alloc, u32, @intCast(val.int)),
            types.FLOAT4OID => try appendInt(&buf, alloc, u32, @bitCast(@as(f32, @floatCast(val.float)))),
            types.FLOAT8OID => try appendInt(&buf, alloc, u64, @bitCast(val.float)),
            else => {
                if (ti.typlen != -1) return error.UnknownCatalogType;
                if (short_form) {
                    try buf.append(alloc, @intCast(((payload_len + 1) << 1) | 1));
                    try buf.appendSlice(alloc, val.bytes);
                } else if (col.type_oid == INT2VECTOROID or col.type_oid == OIDVECTOROID or
                    col.type_oid == PG_NODE_TREEOID or col.type_oid == ANYARRAYOID)
                {
                    try buf.appendSlice(alloc, val.bytes); // pre-formed image
                } else {
                    const total: u32 = @intCast(payload_len + 4);
                    try appendInt(&buf, alloc, u32, total << 2); // 4B uncompressed
                    try buf.appendSlice(alloc, val.bytes);
                }
            },
        }
    }
    // Header.
    const h = buf.items;
    std.mem.writeInt(u32, h[0..4], 2, .little); // xmin = FrozenTransactionId
    std.mem.writeInt(u32, h[4..8], 0, .little); // xmax
    std.mem.writeInt(u32, h[8..12], 0, .little); // cid
    std.mem.writeInt(u32, h[12..16], 0, .little); // ctid block
    std.mem.writeInt(u16, h[16..18], 0, .little); // ctid offset
    std.mem.writeInt(u16, h[18..20], @intCast(natts), .little); // infomask2
    var infomask: u16 = HEAP_XMIN_FROZEN | HEAP_XMAX_INVALID;
    if (has_null) infomask |= HEAP_HASNULL;
    if (has_varwidth) infomask |= HEAP_HASVARWIDTH;
    std.mem.writeInt(u16, h[20..22], infomask, .little);
    h[22] = @intCast(hoff);
    return buf.toOwnedSlice(alloc);
}

fn appendInt(buf: *std.ArrayList(u8), alloc: std.mem.Allocator, comptime T: type, v: T) !void {
    var tmp: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &tmp, v, .little);
    try buf.appendSlice(alloc, &tmp);
}

// ---------------------------------------------------------------------
// Bootstrap initial rows. Each row is a Datum slice in column order.
// ---------------------------------------------------------------------
pub const InitialRows = struct {
    catalog_oid: Oid,
    rows: []const []const Datum,
};

fn row(alloc: std.mem.Allocator, vals: []const Datum) ![]Datum {
    return alloc.dupe(Datum, vals);
}

/// Build all bootstrap rows. Caller owns via arena.
pub fn initialRows(alloc: std.mem.Allocator) ![]InitialRows {
    var out = std.ArrayList(InitialRows).empty;
    const N = Datum.null_datum;
    const I = Datum.fromInt;
    const B = Datum.fromBool;
    const S = Datum.fromBytes;

    // pg_namespace (nspowner: postgres; public owned by pg_database_owner
    // in PG, simplified to bootstrap superuser — no ACLs in v1).
    {
        var rows = std.ArrayList([]const Datum).empty;
        try rows.append(alloc, try row(alloc, &.{ I(PG_CATALOG_NAMESPACE), S("pg_catalog"), I(BOOTSTRAP_SUPERUSERID) }));
        try rows.append(alloc, try row(alloc, &.{ I(PG_TOAST_NAMESPACE), S("pg_toast"), I(BOOTSTRAP_SUPERUSERID) }));
        try rows.append(alloc, try row(alloc, &.{ I(PG_PUBLIC_NAMESPACE), S("public"), I(BOOTSTRAP_SUPERUSERID) }));
        try rows.append(alloc, try row(alloc, &.{ I(INFORMATION_SCHEMA_NAMESPACE), S("information_schema"), I(BOOTSTRAP_SUPERUSERID) }));
        try out.append(alloc, .{ .catalog_oid = 2615, .rows = try rows.toOwnedSlice(alloc) });
    }
    // pg_authid: bootstrap superuser only (trust auth, D7).
    {
        var rows = std.ArrayList([]const Datum).empty;
        try rows.append(alloc, try row(alloc, &.{ I(BOOTSTRAP_SUPERUSERID), S("postgres"), B(true), B(true), B(true), B(true), B(true), B(true), B(true), I(-1), N, N }));
        try out.append(alloc, .{ .catalog_oid = 1260, .rows = try rows.toOwnedSlice(alloc) });
    }
    // pg_database: template1, template0, postgres. Encoding 6 = UTF8.
    {
        var rows = std.ArrayList([]const Datum).empty;
        const dbs = [_]struct { oid: Oid, name: []const u8, tmpl: bool, allow: bool }{
            .{ .oid = TEMPLATE1_DB_OID, .name = "template1", .tmpl = true, .allow = true },
            .{ .oid = TEMPLATE0_DB_OID, .name = "template0", .tmpl = true, .allow = false },
            .{ .oid = POSTGRES_DB_OID, .name = "postgres", .tmpl = false, .allow = true },
        };
        for (dbs) |d| try rows.append(alloc, try row(alloc, &.{
            I(d.oid), S(d.name), I(BOOTSTRAP_SUPERUSERID), I(6), S("c"), B(d.tmpl), B(d.allow), B(false), I(-1), I(2), I(1), I(DEFAULTTABLESPACE_OID), S("C"), S("C"), N, N, N, N,
        }));
        try out.append(alloc, .{ .catalog_oid = 1262, .rows = try rows.toOwnedSlice(alloc) });
    }
    // pg_tablespace
    {
        var rows = std.ArrayList([]const Datum).empty;
        try rows.append(alloc, try row(alloc, &.{ I(DEFAULTTABLESPACE_OID), S("pg_default"), I(BOOTSTRAP_SUPERUSERID) }));
        try rows.append(alloc, try row(alloc, &.{ I(GLOBALTABLESPACE_OID), S("pg_global"), I(BOOTSTRAP_SUPERUSERID) }));
        try out.append(alloc, .{ .catalog_oid = 1213, .rows = try rows.toOwnedSlice(alloc) });
    }
    // pg_am: heap + btree only.
    {
        var rows = std.ArrayList([]const Datum).empty;
        try rows.append(alloc, try row(alloc, &.{ I(HEAP_TABLE_AM_OID), S("heap"), I(0), S("t") }));
        try rows.append(alloc, try row(alloc, &.{ I(BTREE_AM_OID), S("btree"), I(0), S("i") }));
        try out.append(alloc, .{ .catalog_oid = 2601, .rows = try rows.toOwnedSlice(alloc) });
    }
    // pg_collation: default/C/POSIX (provider 'd'/'c', encoding -1).
    {
        var rows = std.ArrayList([]const Datum).empty;
        try rows.append(alloc, try row(alloc, &.{ I(DEFAULT_COLLATION_OID), S("default"), I(PG_CATALOG_NAMESPACE), I(BOOTSTRAP_SUPERUSERID), S("d"), B(true), I(-1), N, N, N, N, N }));
        try rows.append(alloc, try row(alloc, &.{ I(C_COLLATION_OID), S("C"), I(PG_CATALOG_NAMESPACE), I(BOOTSTRAP_SUPERUSERID), S("c"), B(true), I(-1), S("C"), S("C"), N, N, N }));
        try rows.append(alloc, try row(alloc, &.{ I(POSIX_COLLATION_OID), S("POSIX"), I(PG_CATALOG_NAMESPACE), I(BOOTSTRAP_SUPERUSERID), S("c"), B(true), I(-1), S("POSIX"), S("POSIX"), N, N, N }));
        try out.append(alloc, .{ .catalog_oid = 3456, .rows = try rows.toOwnedSlice(alloc) });
    }
    // pg_type: user registry + catalog-internal types.
    {
        var rows = std.ArrayList([]const Datum).empty;
        var all = std.ArrayList(types.TypeInfo).empty;
        try all.appendSlice(alloc, &types.registry);
        try all.appendSlice(alloc, &internal_types);
        for (all.items) |t| {
            const align_s = try alloc.dupe(u8, &[_]u8{t.typalign});
            try rows.append(alloc, try row(alloc, &.{
                I(t.oid), S(t.name), I(PG_CATALOG_NAMESPACE), I(BOOTSTRAP_SUPERUSERID),
                I(t.typlen), B(t.typbyval), S("b"), S("U"), B(false), B(true), S(","),
                I(0), I(0), I(0), I(0), I(0), I(0), I(0), I(0), I(0), I(0), I(0),
                S(align_s), S(if (t.typlen == -1) "x" else "p"), B(false), I(0), I(-1), I(0),
                I(if (t.oid == types.TEXTOID or t.oid == types.VARCHAROID or t.oid == types.BPCHAROID or t.oid == types.NAMEOID) DEFAULT_COLLATION_OID else 0),
                N, N,
            }));
        }
        try out.append(alloc, .{ .catalog_oid = 1247, .rows = try rows.toOwnedSlice(alloc) });
    }
    // pg_class + pg_attribute: self-description of every catalog.
    {
        var class_rows = std.ArrayList([]const Datum).empty;
        var attr_rows = std.ArrayList([]const Datum).empty;
        for (&catalogs) |*c| {
            try class_rows.append(alloc, try row(alloc, &.{
                I(c.oid), S(c.name), I(PG_CATALOG_NAMESPACE), I(0), I(0), I(BOOTSTRAP_SUPERUSERID),
                I(HEAP_TABLE_AM_OID), I(c.oid), I(if (c.shared) GLOBALTABLESPACE_OID else 0),
                I(0), Datum.fromFloat(-1), I(0), I(0), I(0), B(false), B(c.shared),
                S("p"), S("r"), I(@intCast(c.columns.len)), I(0), B(false), B(false), B(false),
                B(false), B(false), B(true), S("d"), B(false), I(0), I(2), I(1), N,
            }));
            for (c.columns, 0..) |col, i| {
                const ti = typeInfo(col.type_oid).?;
                const align_s = try alloc.dupe(u8, &[_]u8{ti.typalign});
                try attr_rows.append(alloc, try row(alloc, &.{
                    I(c.oid), S(col.name), I(col.type_oid), I(ti.typlen), I(@intCast(i + 1)), I(-1),
                    I(0), B(ti.typbyval), S(align_s), S(if (ti.typlen == -1) "x" else "p"), S("\x00"),
                    B(i == 0), B(false), B(false), S("\x00"), S("\x00"), B(false), B(true), I(0),
                    I(if (col.type_oid == types.TEXTOID or col.type_oid == types.NAMEOID) DEFAULT_COLLATION_OID else 0),
                    I(-1), N,
                }));
            }
        }
        try out.append(alloc, .{ .catalog_oid = 1259, .rows = try class_rows.toOwnedSlice(alloc) });
        try out.append(alloc, .{ .catalog_oid = 1249, .rows = try attr_rows.toOwnedSlice(alloc) });
    }
    // pg_roles: mirror of the pg_authid bootstrap row.
    {
        var rows = std.ArrayList([]const Datum).empty;
        try rows.append(alloc, try row(alloc, &.{ I(BOOTSTRAP_SUPERUSERID), S("postgres"), B(true), B(true), B(true), B(true), B(true), B(true), I(-1), N, N, B(true), N }));
        try out.append(alloc, .{ .catalog_oid = 2616, .rows = try rows.toOwnedSlice(alloc) });
    }
    // Empty-but-present catalogs: pg_index, pg_depend, pg_cast,
    // pg_operator, pg_proc, pg_constraint (seeded by later phases).
    for ([_]Oid{ 2610, 2608, 2605, 2617, 1255, 2606, 2604, 6104, 6106, 2611, 3256, 3381, 6237 }) |oid| {
        try out.append(alloc, .{ .catalog_oid = oid, .rows = &.{} });
    }
    return out.toOwnedSlice(alloc);
}

test "catalog definitions consistent" {
    var seen = std.AutoHashMap(Oid, void).init(std.testing.allocator);
    defer seen.deinit();
    for (&catalogs) |*c| {
        try std.testing.expect(!seen.contains(c.oid));
        try seen.put(c.oid, {});
        try std.testing.expect(c.columns.len > 0);
        for (c.columns) |col| try std.testing.expect(typeInfo(col.type_oid) != null);
    }
    // Verified REL_19_0 relation OIDs.
    try std.testing.expectEqual(@as(Oid, 1259), lookupCatalogByName("pg_class").?.oid);
    try std.testing.expectEqual(@as(Oid, 1249), lookupCatalogByName("pg_attribute").?.oid);
    try std.testing.expectEqual(@as(Oid, 1247), lookupCatalogByName("pg_type").?.oid);
    try std.testing.expectEqual(@as(Oid, 1262), lookupCatalogByName("pg_database").?.oid);
    try std.testing.expectEqual(@as(Oid, 2615), lookupCatalogByName("pg_namespace").?.oid);
    try std.testing.expectEqual(@as(Oid, 2601), lookupCatalogByName("pg_am").?.oid);
    try std.testing.expectEqual(@as(Oid, 2610), lookupCatalogByName("pg_index").?.oid);
    try std.testing.expectEqual(@as(Oid, 2608), lookupCatalogByName("pg_depend").?.oid);
    try std.testing.expectEqual(@as(Oid, 1260), lookupCatalogByName("pg_authid").?.oid);
    try std.testing.expectEqual(@as(Oid, 1213), lookupCatalogByName("pg_tablespace").?.oid);
    try std.testing.expectEqual(@as(Oid, 2605), lookupCatalogByName("pg_cast").?.oid);
    try std.testing.expectEqual(@as(Oid, 2617), lookupCatalogByName("pg_operator").?.oid);
    try std.testing.expectEqual(@as(Oid, 1255), lookupCatalogByName("pg_proc").?.oid);
    try std.testing.expectEqual(@as(Oid, 3456), lookupCatalogByName("pg_collation").?.oid);
    try std.testing.expect(lookupCatalogByName("pg_replication_origin") == null);
    // Column counts verified against REL_19_0 headers.
    try std.testing.expectEqual(@as(usize, 32), lookupCatalogByName("pg_class").?.columns.len);
    try std.testing.expectEqual(@as(usize, 22), lookupCatalogByName("pg_attribute").?.columns.len);
    try std.testing.expectEqual(@as(usize, 31), lookupCatalogByName("pg_type").?.columns.len);
    try std.testing.expectEqual(@as(usize, 18), lookupCatalogByName("pg_database").?.columns.len);
}

test "initial rows form tuples" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const all = try initialRows(alloc);
    var total: usize = 0;
    for (all) |ir| {
        const def = lookupCatalog(ir.catalog_oid).?;
        for (ir.rows) |r| {
            try std.testing.expectEqual(def.columns.len, r.len);
            const tup = try formTuple(alloc, def, r);
            try std.testing.expect(tup.len >= SizeofHeapTupleHeader);
            const infomask = std.mem.readInt(u16, tup[20..22], .little);
            try std.testing.expect(infomask & HEAP_XMIN_FROZEN == HEAP_XMIN_FROZEN);
            total += 1;
        }
    }
    try std.testing.expect(total > 100);
}
