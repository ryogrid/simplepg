# 06. Types and Functions

This document proposes the minimal type system for simplepg: which types exist,
their OIDs, input/output functions, operators, casts, comparison semantics, the
in-memory `Datum` representation in Zig, and varlena handling without TOAST.

Scope reminders from the requirements: minimal numeric and string types only;
wire protocol, WAL format, and page format compatible with PostgreSQL 19.0;
`psql` and `pgbench` (including `pgbench -i` initialization) must work;
statements are SELECT, INSERT, UPDATE, DELETE, CREATE DATABASE, BEGIN,
ROLLBACK, COPY.

> **Assumption flagged up front.** The statement list does not include
> CREATE TABLE / DROP TABLE / ALTER TABLE / CREATE INDEX / VACUUM / ANALYZE,
> but `pgbench -i` issues exactly those (see §2). This document assumes a
> minimal DDL subset sufficient for pgbench initialization is in scope, or
> equivalently that "CREATE DATABASE (indexes are created together with it)"
> is meant to cover the DDL pgbench needs. This needs owner confirmation; it
> is listed again under Open questions.

## 1. Design principles

1. **OID and on-disk compatibility first.** Every supported type keeps its
   PostgreSQL OID, its `typlen`/`typbyval`/`typalign`/`typstorage` values, and
   its on-disk representation, because page format and WAL format compatibility
   depend on tuple bytes being identical for the same logical row. Type
   metadata lives in `pg_type` rows seeded exactly as PostgreSQL seeds them
   for the supported subset.
2. **Port, don't reinvent.** Input/output functions, operator semantics
   (overflow checks, division-by-zero errors, text comparison under the
   database collation), and error messages/SQLSTATEs are ported from the
   corresponding PostgreSQL C files (`int.c`, `int8.c`, `float.c`,
   `varchar.c`, `varlena.c`, `bool.c`, `timestamp.c`, `numeric.c` if included).
   Where Zig makes a safer formulation natural (checked arithmetic instead of
   `pg_add_s32_overflow` macros), use it, but keep observable behavior
   identical.
3. **No type is added speculatively.** A type enters the set only if pgbench,
   psql's startup/catalog queries, the system catalogs themselves, or the wire
   protocol require it. Everything else is deferred and, if referenced by a
   user query, produces a clean "type does not exist" / "function does not
   exist" error rather than a crash.

## 2. What pgbench actually needs

`pgbench -i` (PostgreSQL 19, `src/bin/pgbench/pgbench.c`, `initGenerateData`
and the DDL strings) creates:

```sql
create table pgbench_history(tid int,bid int,aid int,delta int,mtime timestamp,filler char(22));
create table pgbench_tellers(tid int not null,bid int,tbalance int,filler char(84)) with (fillfactor=100);
create table pgbench_accounts(aid int not null,bid int,abalance int,filler char(84)) with (fillfactor=100);
create table pgbench_branches(bid int not null,bbalance int,filler char(88)) with (fillfactor=100);
-- data load via COPY (see below), then vacuum analyze on all four, then:
alter table pgbench_branches add primary key (bid);
alter table pgbench_tellers add primary key (tid);
alter table pgbench_accounts add primary key (aid);
```

(Verified against the pgbench source; re-verify against 19.0. Primary
keys are added after loading, not inline; `fillfactor` is a storage
parameter the CREATE TABLE grammar must accept. At very large scale
factors `aid` becomes `bigint`.)

Notes:

- `int` is `int4`. Primary keys create B-tree unique indexes
  (`pgbench_branches_pkey` etc.) — consistent with "B-tree only".
- `char(n)` is `bpchar` with a typmod. Filler columns are padded with spaces
  to the declared length; this padding is stored on disk and must match
  PostgreSQL byte-for-byte.
- `mtime timestamp` is `timestamp without time zone`. This is the one
  non-numeric, non-string type pgbench forces on us. It cannot be deferred.
- Data loading uses `COPY <table> FROM stdin WITH (freeze on)` for all
  four tables (FREEZE is used when the server reports version 14+) —
  consistent with COPY being in scope, but the FREEZE option must be
  accepted (see 04 §2.2).
  COPY text format therefore needs input functions for int4, bpchar, and
  timestamp at minimum, plus correct handling of `\N` for NULL.
- After loading, `pgbench -i` runs `vacuum analyze pgbench_branches` etc.
  unless `--no-vacuum` is given. VACUUM/ANALYZE are not in the statement
  list; either they are accepted as no-ops (statistics are not needed if the
  planner is simple, but dead-tuple cleanup matters for long UPDATE-heavy
  pgbench runs) or pgbench must be run with `--no-vacuum`. Flagged in Open
  questions.
- With `-i --foreign-keys`, pgbench adds foreign keys via ALTER TABLE.
  Assumed out of scope; the default (no foreign keys) is the target.

The default pgbench transaction script is:

```sql
BEGIN;
UPDATE pgbench_accounts SET abalance = abalance + :delta WHERE aid = :aid;
SELECT abalance FROM pgbench_accounts WHERE aid = :aid;
UPDATE pgbench_tellers SET tbalance = tbalance + :delta WHERE tid = :tid;
UPDATE pgbench_branches SET bbalance = bbalance + :delta WHERE bid = :bid;
INSERT INTO pgbench_history (tid, bid, aid, delta, mtime)
  VALUES (:tid, :bid, :aid, :delta, CURRENT_TIMESTAMP);
END;
```

So the operator/function surface pgbench needs is small: int4 `+`, int4 `=`
(in WHERE and in index scans), and `CURRENT_TIMESTAMP` (i.e.
`transaction_timestamp()` returning `timestamptz` in PostgreSQL, cast to
`timestamp` on assignment — see §6). `END` must be accepted as COMMIT even
though the statement list names only BEGIN/ROLLBACK; likewise psql and
pgbench both send simple-query and extended-query protocol messages, and
pgbench with `-M prepared` uses Parse/Bind/Describe/Execute, so parameter
types ($1 int4 etc.) must be inferable.

psql additionally queries the system catalogs heavily at startup and for
`\d`-family commands, which pulls in catalog-internal types (§3.2) and a
handful of functions (e.g. `pg_catalog.pg_get_userbyid`, `format_type`,
`pg_table_is_visible`) — those belong to the catalog/compatibility design
document, but the type system must not block them: catalog columns use
`oid`, `name`, `int2`, `int4`, `bool`, `char` (single-byte `"char"`),
`text`, `float4` (e.g. `pg_class.reltuples` is `float4` in PG 19 — verify
against the oracle; historically `reltuples` was float4), and arrays such as
`oidvector`/`int2vector`/`text[]` in some catalogs. Array types are the
unpleasant part: even if user-facing array support is deferred, catalog rows
must be readable. Proposal: implement a minimal internal array representation
sufficient to store and output catalog array columns (1-D, fixed element
types oid/int2/text), without exposing general array operators. Flagged in
Open questions.

## 3. Proposed type set

### 3.1 User-visible types (v1)

| Type | OID | typlen | byval | align | storage | Notes |
|---|---|---|---|---|---|---|
| `bool` | 16 | 1 | yes | c | p | Needed by WHERE logic internally anyway; cheap. |
| `int2` (`smallint`) | 21 | 2 | yes | s | p | Catalog columns use it; user-visible for free. |
| `int4` (`int`, `integer`) | 23 | 4 | yes | i | p | pgbench core type. |
| `int8` (`bigint`) | 20 | 8 | yes | d | p | `count(*)` returns int8; psql/pgbench scripts may use it. |
| `float4` (`real`) | 700 | 4 | yes | i | p | Catalog `reltuples`; include for catalog fidelity. |
| `float8` (`double precision`) | 701 | 8 | yes | d | p | Averages/statistics; cheap to port from `float.c`. |
| `text` | 25 | -1 | no | i | x | Varlena. Storage `x` in catalog, but no TOAST (see §8). |
| `varchar(n)` | 1043 | -1 | no | i | x | Typmod length check + truncation-on-assignment-cast rules. |
| `bpchar(n)` (`char(n)`, `character(n)`) | 1042 | -1 | no | i | x | pgbench filler; space padding semantics are load-bearing. |
| `timestamp` (`timestamp without time zone`) | 1114 | 8 | yes | d | p | pgbench_history.mtime. Integer microseconds since 2000-01-01 (PG 19 default build). |
| `timestamptz` | 1184 | 8 | yes | d | p | Return type of `CURRENT_TIMESTAMP`/`now()`; needed so the assignment cast to `timestamp` behaves as in PG. Include minimally (UTC storage, session TimeZone rendering). |

Deferred (not in v1; add only on demand): `numeric` (1700), `date` (1082),
`time` (1083), `interval` (1186), `bytea` (17), `uuid` (2950), `json`/`jsonb`,
`money`, geometric types, ranges, general arrays, domains, enums, composite
types. Rationale: none is required by pgbench or psql startup. `numeric` is
the most likely first addition (exact decimal arithmetic is commonly
expected), but its implementation (`numeric.c` is ~7000 lines) is out of
proportion to v1; flagged in Open questions.

### 3.2 Catalog-internal types

These exist because catalog tables use them; they need storage, input/output,
and equality at minimum, but not a full operator suite:

| Type | OID | Notes |
|---|---|---|
| `oid` | 26 | uint32; catalog primary keys, regclass/regtype rendering. |
| `"char"` | 18 | Single byte, e.g. `pg_class.relkind`. Distinct from `bpchar`. |
| `name` | 19 | 64-byte fixed, NUL-padded; identifier columns. |
| `regproc`/`regtype`/`regclass`/`regnamespace` | 24/2206/2205/4089 | OID aliases with name-resolving output; psql `\d` output depends on them. Minimal: store oid, output via catalog lookup. |
| `oidvector` / `int2vector` | 30 / 22 | Fixed catalog array-ish types (`pg_index.indkey` is int2vector). |
| `aclitem` | 1033 | Appears in `pg_class.relacl` etc. if ACL columns are kept. Either implement minimal storage/output or drop ACL columns from catalogs (deviates from PG catalog shape; psql queries selecting them would fail). Flagged in Open questions. |
| `pg_node_tree` | 194 | `pg_rewrite.ev_action`, defaults/constraints storage. If views/rules are out of scope, columns can exist but stay NULL. |
| `xid` / `cid` / `tid` | 28 / 29 / 27 | Tuple header fields surfaced as system columns (`xmin`, `xmax`, `ctid`). Needed for page-format fidelity and debugging; minimal output functions. |

## 4. Input/output functions

Each type gets `typinput`/`typoutput` ported from PostgreSQL, with identical
accepted syntax and identical error messages/SQLSTATEs (22P02 invalid input
syntax, 22003 numeric out of range, etc.). Text format is the only wire
format that must be perfect in v1; binary send/receive functions
(`typsend`/`typreceive`) are needed if clients request binary results
(pgbench does not by default; psql does not). Proposal: implement send/receive
for the fixed-size types (trivially the on-disk bytes, with byte-order
conversion for int2/4/8, float4/8, timestamp) and for text/varchar/bpchar
(raw bytes), since they are cheap and remove a class of client
incompatibilities. Flagged as an assumption.

Per type:

- **bool**: accept `t/f/true/false/yes/no/on/off/1/0` (prefix rules as in
  `bool.c`); output `t`/`f`.
- **int2/int4/int8**: decimal with optional sign; also hex/octal/binary
  literals `0x`/`0o`/`0b` as accepted by PG 16+ input functions; range
  checks with 22003. Output plain decimal.
- **float4/float8**: `strtof`/`strtod` semantics via libc (we link libc for
  flex/bison anyway), plus `Infinity`, `-Infinity`, `NaN` spellings; output
  shortest-round-trip using PostgreSQL's Ryu-based formatting (`d2s`/`f2s`
  port or Zig's `std.fmt` float formatting — must verify byte-identical
  output against the oracle for a corpus of values; `extra_float_digits`
  GUC behavior: default 1 in modern PG means shortest exact). This is a
  known fiddly area; see Open questions.
- **text/varchar/bpchar**: input validates against database encoding
  (assume UTF8 database encoding only; SQL_ASCII/LATIN1 etc. out of scope —
  flagged). varchar/bpchar typmod handling: on assignment cast, over-length
  values are truncated only if the excess is all spaces, else error 22001;
  bpchar values are space-padded to typmod length on storage and trailing
  spaces are semantically insignificant in comparisons (see §7).
- **timestamp/timestamptz**: port the datetime parser subset needed for ISO
  input (`YYYY-MM-DD HH:MM:SS[.ffffff]`, with timezone offset for
  timestamptz) and ISO output (DateStyle=ISO default). Full PostgreSQL
  datetime parsing (month names, `epoch`, `infinity`, BC dates, Julian
  dates) is large; v1 supports ISO forms plus `epoch`/`infinity`/`-infinity`
  special values if cheap, and errors cleanly otherwise. COPY of
  pgbench_history is not part of init (history starts empty), so timestamp
  input is exercised mainly by user INSERTs and the CURRENT_TIMESTAMP path.
  Flagged in Open questions.

## 5. Operators and functions

Minimum operator set, all ported with PostgreSQL semantics (including NULL
propagation: strict functions return NULL on NULL input):

- **Comparison** for every v1 type: `=  <>  <  <=  >  >=`, returning bool.
  Cross-type integer comparisons (int2 vs int4 vs int8) and int/float mixes
  via the cast graph (§6) exactly as PostgreSQL resolves them — e.g.
  `int4col = 1` uses int4eq; `int8col = 1` promotes the literal.
- **Integer arithmetic**: `+ - * / %` for int2/int4/int8 (with the usual
  result-type rules: int2 op int2 → int2 for `+`/`-`/`*`? No — PostgreSQL
  returns int2 for int2+int2? Actually `int2pl` returns int2 and can overflow;
  `int24pl` etc. exist for mixed. Port the operator table faithfully from
  `pg_operator` seed data for the supported types rather than inventing
  rules.) Overflow → 22003; division by zero → 22012. Unary `-`/`+`.
  Bitwise `& | # ~ << >>` for integers: cheap, include.
- **Float arithmetic**: `+ - * /` for float4/float8, unary `-`; division by
  zero follows PostgreSQL (error 22012 for float too, unlike IEEE default —
  `float8div` checks explicitly). `float8` aggregates `avg` etc. if
  aggregates are in scope (see below).
- **Boolean**: `AND OR NOT` in the executor (three-valued logic), `IS TRUE /
  IS FALSE / IS UNKNOWN` if the parser grammar keeps them (it will, since we
  port `gram.y` subset — decide whether unsupported grammar productions are
  removed or parsed-then-rejected; see the parser design document).
- **Text**: `=` etc. under database collation (assume `C` collation or
  libc `en_US.UTF-8`? — collation choice affects bpchar/text ordering and
  index byte order; flagged in Open questions. Proposal: support `C` and
  `C.UTF-8` deterministic collations only in v1, using memcmp semantics,
  and document the deviation). `||` concatenation for text (psql catalog
  queries use it), `LIKE`/`ILIKE` maybe (psql `\d` patterns use `~` regex
  matching on catalog names in some commands — regex support is a big
  dependency; flagged).
- **Timestamp**: comparisons; `timestamp - timestamp → interval` requires
  interval type — deferred, so this operator is absent in v1 (clean error).
  `CURRENT_TIMESTAMP`, `now()`, `transaction_timestamp()`,
  `statement_timestamp()`, `clock_timestamp()` returning timestamptz.
  `CURRENT_DATE`/`CURRENT_TIME` deferred with date/time types.
- **Aggregates**: pgbench does not need them, but psql users will type
  `count(*)`. Proposal: `count(*)`, `count(expr)`, `sum(int)`, `min/max`
  for ordered types, `avg` for int/float — small, and the executor design
  should not preclude them. Flagged as assumption (aggregates are not named
  in the requirements; SELECT is, and a SELECT without aggregates is a
  strange subset).

Functions beyond operators: keep the catalog (`pg_proc`) seeded only with
functions actually implemented, so that `\df` and error messages are honest.
Do not seed phantom rows for unimplemented functions.

## 6. Casts

Port the relevant slice of `pg_cast` for the v1 type set, with PostgreSQL
cast contexts (implicit / assignment / explicit):

- int2 ↔ int4 ↔ int8: implicit widening, assignment/explicit narrowing with
  range check.
- int ↔ float4/float8: implicit int→float (with the same precision-loss
  behavior), assignment float→int (rounding as in `ftoi4` etc.).
- int/float/bool/timestamp → text: assignment/explicit (output function).
- text → int/float/bool/timestamp: explicit (input function). Note: unknown
  string literals are coerced via input function directly, not via cast.
- varchar/bpchar ↔ text: implicit (binary-coercible; typmod application on
  assignment to varchar(n)/bpchar(n) columns, including bpchar padding).
- timestamptz → timestamp: assignment cast used by
  `INSERT ... CURRENT_TIMESTAMP` into `mtime timestamp`. Semantics: convert
  using session TimeZone. If TimeZone handling is minimal (UTC default),
  behavior matches a PostgreSQL server configured with `timezone=UTC`; a
  non-UTC session zone would differ. Flagged in Open questions.
- timestamp → timestamptz: assignment, inverse conversion.
- oid ↔ int4/int8: explicit only, as in PG.

Unknown-type literal resolution follows PostgreSQL: string literals start as
type `unknown` (OID 705) and are coerced to the target type at parse analysis;
numeric literals resolve to int4, then int8, then float8 (numeric if it has
a decimal point/exponent and doesn't fit — without numeric type, `1.5`
becomes float8, which differs from PostgreSQL where it is numeric. Observable
difference; flagged in Open questions).

## 7. Comparison and B-tree opclasses

Each v1 type gets a default B-tree opclass (`int4_ops`, `text_ops`,
`bpchar_ops`, `timestamp_ops`, etc.) with the five comparison operators and
the comparison support function (btint4cmp, bpcharcmp, timestamp_cmp, …),
ported from PostgreSQL. Cross-type opfamily members for the integer family
(int2/int4/int8 share `integer_ops` family) and float family are needed so
that `WHERE int8col = 1` can use an index and so index scans with int4 keys
against int8 columns work as in PG.

Semantics that must match exactly, because index byte order and uniqueness
depend on them:

- **bpchar**: trailing spaces insignificant; `bpchareq` ignores them, and
  the B-tree ordering (`bpcharcmp`) likewise. Stored value is padded, but
  comparison is on the unpadded logical value. This affects pgbench filler
  columns if anyone indexes them (they don't by default) and primary-key
  behavior for char(n) keys generally.
- **float**: NaN compares greater than all non-NaN values and equal to
  itself for B-tree purposes (`float8cmp` semantics), even though
  `float8eq(NaN, NaN)` is false in WHERE. -0.0 = 0.0.
- **text**: collation-dependent ordering; with C collation, memcmp of the
  encoded bytes. NULLs sort as larger than any value (NULLS LAST for ASC),
  matching PG defaults, including in unique indexes (NULLs distinct by
  default in PG 19 unless NULLS NOT DISTINCT — support default only).
- **timestamp**: int64 microsecond comparison; infinity values sort at the
  extremes.

Hash opclasses: not needed (B-tree only, no hash joins required by pgbench;
planner can use nestloop/merge/hash internally at its discretion — if hash
join is implemented, it needs hash functions per type, which are cheap to
port, but no user-visible hash index). Flagged as planner-internal decision.

## 8. Datum representation in Zig

PostgreSQL's `Datum` is an untagged 8-byte word: by-value types store the
value (sign-extended or bit-reinterpreted), by-reference types store a
pointer, and NULL is tracked separately (isnull flags in slots, null bitmap
in tuples). The type is known only from context (catalogs, expression node
types).

simplepg does not need in-memory compatibility, only on-disk and wire
compatibility. Two candidate representations:

**Option A — faithful port: `Datum = u64` (usize) + separate isnull.**
Pros: executor, tuple deforming, and function-call machinery port almost
line-by-line; `FunctionCallInfo` analog is trivial; performance identical in
shape to PG. Cons: unsafe in Zig — every access needs `@ptrFromInt` /
`@bitCast` with the type known from context; the compiler cannot catch
type confusion; varlena pointers have no lifetime tracking.

**Option B — tagged union:**
```zig
const Datum = union(enum) {
    null,
    bool: bool,
    int2: i16,
    int4: i32,
    int8: i64,
    float4: f32,
    float8: f64,
    oid: u32,
    timestamp: i64,        // microseconds since 2000-01-01
    timestamptz: i64,
    bytes: []const u8,     // text/varchar/bpchar payload, header stripped
    // catalog-internal kinds as needed
};
```
This is roughly 24 bytes (tag + slice) copied by value. Pros: type-safe,
NULL is a value (no parallel isnull arrays), exhaustive switches catch
missing cases when types are added, slices carry length so varlena header
parsing happens once at deform time. Cons: diverges from PG executor
structure (every `DatumGetInt32` becomes a union access — mechanical but
pervasive); larger copies in tight executor loops; function dispatch tables
keyed by OID must still exist for catalog-driven calls (operators resolved
from `pg_operator`), so the union does not remove the need for a
`callFunction(oid, args)` layer that switches on OID.

**Proposal: Option B**, with these rules:

- The union kind is a *carrier kind*, coarser than SQL type: text, varchar,
  and bpchar share `bytes`; the SQL type (and typmod) always travels
  alongside in expression/slot metadata (`TupleDesc` attribute types), as it
  does in PostgreSQL. bpchar padding/comparison semantics are applied based
  on the attribute/expression type, not the carrier.
- `bytes` slices point into the tuple buffer (page or slot memory) whenever
  possible — deforming a tuple produces slices into the original bytes, no
  copying. Lifetime rule: a Datum's slice is valid only while its source
  tuple/slot is pinned/alive; code that retains values across executor
  steps (sort, hash table, materialize) must copy into its own arena.
  This mirrors PostgreSQL's detoast/pointer-lifetime discipline and must be
  documented at each retaining node.
- Conversion to/from on-disk form happens in exactly two places: tuple
  formation/deforming (`heaptuple` port) and index tuple formation. There,
  alignment (`typalign`), varlena headers (1-byte short vs 4-byte, see §9),
  bpchar padding, and name/oidvector fixed layouts are applied so the bytes
  match PostgreSQL.
- Function/operator implementation signature:
  `fn (ctx: *CallContext, args: []const Datum) Error!Datum`, dispatched via a
  comptime-generated table keyed by `pg_proc` OID for implemented functions.
  Strictness (NULL in → NULL out) is handled by the dispatcher from
  `pg_proc.proisstrict`, as in PG.

Flagged in Open questions: Option A vs B is an owner-level decision because
it shapes how literally executor code can be ported.

## 9. Varlena handling without TOAST

PostgreSQL varlena types (text, varchar, bpchar) have four header forms:
4-byte uncompressed, 4-byte compressed (TOAST compression), 1-byte short
(payload ≤ 126 bytes), and 1-byte external (TOAST pointer). simplepg has no
TOAST (requirements: minimal scope; replication/backup out; TOAST not
mentioned — assumed out, flagged).

Rules for v1:

- **Writing**: always write the 1-byte short header when payload ≤ 126
  bytes, else the 4-byte uncompressed header — the same choice PostgreSQL's
  `heap_fill_tuple`/`fill_val` makes for values that fit inline. Never write
  compressed or external headers.
- **Reading**: accept short and 4-byte uncompressed headers. Encountering a
  compressed or external header (only possible if reading a data directory
  or page image produced by real PostgreSQL with TOASTed values) is an
  error, reported cleanly. Whether simplepg must open a PostgreSQL-created
  cluster at all is a broader compatibility question (catalogs would need to
  match); page/WAL *format* compatibility is required, cluster interchange
  is assumed not required. Flagged in Open questions.
- **Size limit**: a tuple must fit in one 8 KiB page. With page header
  (24 B), item pointer (4 B), tuple header (23 B + null bitmap, padded to
  MAXALIGN 8), the maximum total attribute payload is roughly 8,100 bytes
  (exact bound computed as in PG: `MaxHeapTupleSize` ≈ 8164 usable). INSERT/
  UPDATE/COPY rows exceeding it fail with an error analogous to PG's
  "row is too large" (SQLSTATE 54000, `program_limit_exceeded`) — in PG that
  error appears only when even TOAST cannot shrink the row; in simplepg it
  appears at ~8 KB. This is an observable behavioral difference, accepted
  for v1 and documented. pgbench rows are tiny (filler ≤ 88 chars), so
  pgbench is unaffected.
- **Index tuples**: B-tree index entries have a much smaller limit
  (~2,704 bytes for a single-column key on an 8 KiB page, 1/3 page rule).
  Text primary keys longer than that error at insert, as in PG without
  deduplication/compression tricks. pgbench keys are int4; unaffected.
- **No detoasting cost model**: planner statistics (`avg_width`) still
  tracked if ANALYZE exists; otherwise defaults. Not type-system visible.

## 10. Encoding and collation assumptions

- Database encoding: UTF8 only. `CREATE DATABASE ... ENCODING` other than
  UTF8 (or SQL_ASCII treated as bytes?) errors. Client encoding conversion:
  assume clients speak UTF8; `client_encoding` GUC accepted, conversion only
  for UTF8/SQL_ASCII identity. psql/pgbench in a UTF8 locale work unchanged.
- Collation: `C` / `C.UTF-8` deterministic only. `CREATE DATABASE` with a
  libc/ICU collation either errors or is silently mapped — decide; erroring
  is more honest. Text ordering then is byte order, which differs from a
  PostgreSQL cluster created with e.g. `en_US.UTF-8`. Since simplepg creates
  its own clusters, internal consistency holds; byte-compatibility checks
  against the oracle must create the oracle cluster with `--locale=C` (or
  C.UTF-8) to be comparable. See 07-development-process.md.

## Open questions

1. **DDL scope.** CREATE TABLE / DROP TABLE / ALTER TABLE / CREATE INDEX /
   VACUUM / ANALYZE are required by `pgbench -i` but absent from the
   statement list. Confirm the minimal DDL subset is in scope, and whether
   VACUUM/ANALYZE are real implementations or accepted no-ops in v1.
2. **Aggregates and GROUP BY.** Not named in requirements. Include
   count/sum/min/max/avg in v1, or defer?
3. **numeric.** Defer (with `1.5` literals becoming float8, unlike PG), or
   include a minimal numeric? This affects literal typing observably.
4. **Datum representation.** Tagged union (Option B, proposed) vs faithful
   8-byte word (Option A). Owner decision; shapes executor porting style.
5. **TOAST.** Confirm no TOAST in v1, with ~8 KB row-size limit and clean
   errors on compressed/external varlena headers when reading foreign pages.
6. **Cluster interchange.** Is opening a PostgreSQL-19-created data
   directory (or vice versa) a goal, or only page/WAL format compatibility
   within simplepg-created clusters? This decides how exact catalog contents
   (aclitem, pg_node_tree, array columns) must be.
7. **Catalog-internal types.** Implement aclitem / reg* / oidvector /
   int2vector / minimal arrays for catalog fidelity, or trim catalog
   columns and accept psql `\d` breakage in places?
8. **Collation/encoding.** UTF8 + C/C.UTF-8 only — acceptable? What should
   `CREATE DATABASE` do with other locales/encodings: error or map?
9. **TimeZone.** Minimal UTC-only timestamptz rendering/conversion, or port
   the timezone database handling? Affects `CURRENT_TIMESTAMP` → `timestamp`
   assignment results vs a non-UTC oracle.
10. **Float output.** Port PostgreSQL's Ryu shortest-round-trip formatting
    for byte-identical float output, or accept Zig std formatting after
    verifying equivalence on a test corpus?
11. **Binary wire format.** Implement typsend/typreceive for v1 types
    (proposed: yes, cheap) or text format only?
12. **Regex/LIKE.** psql catalog queries use `~` in some `\d` variants.
    Port a regex engine (large), use libc regex (syntax differs from PG's
    ARE), or accept partial psql breakage?
13. **END/COMMIT.** Statement list names BEGIN/ROLLBACK only; pgbench sends
    END. Assume COMMIT/END/START TRANSACTION are in scope.
