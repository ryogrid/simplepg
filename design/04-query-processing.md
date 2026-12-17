# 04 — Query Processing: Parser, Analysis, Rewrite, Planner, Executor, Catalogs

Status: design draft. Scope decisions marked **Assumption** are proposals by the
design author, not owner decisions; unresolved items are collected under
"Open questions" at the end.

Reference oracle: PostgreSQL 19.0, vendored as a git submodule at
`postgres/` in the working repository. All file paths below such as
`src/backend/parser/gram.y` refer to that tree. The goal is a port, not a
re-design: module boundaries, node types, and algorithms follow PostgreSQL
unless the reduced scope (READ COMMITTED only, B-tree only, multithreaded,
x86-64 Linux only, minimal types) makes a PostgreSQL mechanism unnecessary.

Supported statements (owner requirement): `SELECT`, `INSERT`, `UPDATE`,
`DELETE`, `CREATE DATABASE` (indexes are created together with it), `BEGIN`,
`ROLLBACK`, `COPY`. Clients that must work: `psql` and `pgbench`, including
`pgbench -i` initialization.

> **Scope tension to resolve first (see Open questions Q1).** `pgbench -i`
> does not only use the statements above. In PostgreSQL 19's
> `src/bin/pgbench/pgbench.c`, initialization issues, per database:
> `DROP TABLE IF EXISTS pgbench_accounts, pgbench_branches, pgbench_history,
> pgbench_tellers` (with `-i` re-init), `CREATE TABLE pgbench_branches
> (bid int NOT NULL, bbalance int, filler char(88))` and the analogous
> teller/account/history tables, then, in one transaction, `TRUNCATE TABLE` (all four tables) and
> `COPY <table> FROM STDIN WITH (FREEZE ON)` for branches, tellers, and
> accounts (the `FREEZE` option is used when the server reports version
> >= 14, preceded by an extended-protocol
> `SELECT relkind FROM pg_catalog.pg_class WHERE oid=$1::pg_catalog.regclass`
> check per table), then four separate `VACUUM ANALYZE pgbench_<table>`
> statements (skippable with `-n`), and finally
> `ALTER TABLE pgbench_branches ADD PRIMARY KEY (bid)` (and tellers,
> accounts). Default init steps are `dtgvp` in that order — vacuum
> *before* primary-key creation. (Verified against REL_19_0
> `pgbench.c` during design review.) A server that
> rejects `CREATE TABLE` / `ALTER TABLE ... ADD PRIMARY KEY` / `DROP TABLE`
> / `VACUUM ANALYZE` cannot complete `pgbench -i`. This document therefore
> designs those four statements as a minimal DDL subset as well, and flags
> the discrepancy for the owner rather than silently assuming it away.

## 1. Pipeline overview

The per-statement pipeline mirrors PostgreSQL's `exec_simple_query`
(`src/backend/tcop/postgres.c`):

```
SQL text
  -> scanner (flex) + parser (bison)      raw parse tree     [parser/]
  -> parse analysis                        Query tree         [parser/analyze.c]
  -> rewrite                               Query tree         [rewrite/]
  -> planner                               PlannedStmt        [optimizer/]
  -> executor                              tuples / command tag [executor/]
```

In the threaded model each connection is served by one worker thread (the
"backend thread"); the pipeline above runs entirely on that thread, exactly
as it runs in one backend process in PostgreSQL. Shared state touched by the
pipeline — buffer pool, lock manager, catalog caches — is covered by the
storage/concurrency design documents; this document only notes where query
processing depends on them.

Node representation: PostgreSQL uses a tagged node system (`NodeTag`,
`src/include/nodes/nodetypes.h`, generated `copyfuncs`/`equalfuncs`/
`outfuncs`). **Assumption:** in Zig we represent parse/plan trees as tagged
unions (`union(enum)`) with struct payloads, allocated from a per-query arena
(the equivalent of `MessageContext`/`QueryContext`). This removes the need
for `copyObject`/`equal` generics in most places; where the planner needs to
copy or compare expressions (e.g. equivalence classes, pathkeys), we write
explicit `clone`/`eql` functions for the expression node types we support.
String form (`nodeToString`) is only needed for debugging; a simple
`std.fmt` based dumper for the supported node types is sufficient.

## 2. Parser: flex scanner + bison grammar

### 2.1 What is ported

- Scanner: `src/backend/parser/scan.l` (flex) plus the hand-written parts in
  `src/backend/parser/scansup.c` and keyword table
  `src/include/parser/kwlist.h` / `src/backend/parser/kwlookup.c`.
- Grammar: `src/backend/parser/gram.y` (bison), roughly 20k lines in PG 19.
  We do **not** port it wholesale. We derive a subset grammar that accepts
  exactly the supported statements plus the minimal DDL of §1, and produces
  the same raw parse tree node shapes as PostgreSQL for those statements
  (`SelectStmt`, `InsertStmt`, `UpdateStmt`, `DeleteStmt`, `CopyStmt`,
  `TransactionStmt`, `CreatedbStmt`, and — pending Q1 — `CreateStmt`,
  `AlterTableStmt` restricted to `ADD PRIMARY KEY`, `DropStmt` restricted to
  tables, `VacuumStmt`).

Keeping PostgreSQL's raw node shapes matters because parse analysis (§3) is
then a fairly direct port of the corresponding `transform*` functions in
`src/backend/parser/analyze.c`, and because error messages/positions can
match the oracle, which simplifies differential testing against the
submodule build.

### 2.2 Grammar subset

Expressions (`a_expr` and friends in `gram.y`) are the bulk of the grammar.
The subset needed for psql/pgbench workloads and reasonable SQL:

- Column references, `*`, `table.*`, qualified names.
- Integer, float, and string literals; `TRUE`/`FALSE`/`NULL`; typed literals
  (`int '42'`, `DATE '...'` only if the type exists — with minimal types,
  only numeric/string type names); parameter references `$n` (required for
  the extended query protocol, see design/05).
- Operators: arithmetic `+ - * / %`, comparison `= <> != < <= > >=`,
  `AND OR NOT`, `IS NULL / IS NOT NULL`, `IS TRUE/FALSE`, `IN (list)`,
  `BETWEEN`, `LIKE`/`ILIKE` (string types), unary `-`/`+`, `::type` casts
  and `CAST(x AS type)`, `CASE WHEN`, `COALESCE`, `NULLIF`.
- Function calls with positional arguments, `DISTINCT` inside aggregates,
  aggregate `*` (`count(*)`), and `FILTER (WHERE ...)` — **Assumption:**
  `FILTER` can be deferred; pgbench does not need it. `OVER`/window
  functions: out of scope.
- Subqueries: scalar `(SELECT ...)`, `EXISTS (SELECT ...)`,
  `x IN (SELECT ...)`. **Assumption:** needed for a credible `SELECT`;
  pgbench's built-in TPC-B-like script does not use them. Phase 2 (see §5.2).

Statement-level subset:

- `SELECT [DISTINCT] target_list FROM from_list WHERE ... GROUP BY ...
  HAVING ... ORDER BY ... LIMIT n [OFFSET m]`, set operations
  `UNION/INTERSECT/EXCEPT [ALL]` (**Assumption:** Phase 2), joins
  `INNER/LEFT/RIGHT/FULL/CROSS JOIN ... ON/USING`, subqueries in `FROM`
  with alias, `VALUES` lists in `FROM` and in `INSERT`.
- `INSERT INTO t [(cols)] VALUES (...), (...) | SELECT ... [RETURNING ...]`.
  `ON CONFLICT`: **Assumption:** out of scope initially (needs speculative
  insertion machinery in the index AM); flag in Open questions.
- `UPDATE t SET col = expr [, ...] [FROM ...] [WHERE ...] [RETURNING ...]`.
- `DELETE FROM t [USING ...] [WHERE ...] [RETURNING ...]`.
- `BEGIN [WORK|TRANSACTION]`, `COMMIT`/`END`, `ROLLBACK`, `START
  TRANSACTION`. (Owner listed `BEGIN, ROLLBACK`; `COMMIT` is obviously
  required — pgbench issues it every transaction — and is included.)
  Isolation-level clauses are parsed; anything other than `READ COMMITTED`
  is either rejected or accepted-and-ignored — owner decision (Q2).
  Savepoints: **Assumption:** out of scope initially; psql does not require
  them, pgbench does not use them.
- `CREATE DATABASE name [WITH] [OWNER ...] [TEMPLATE ...] [ENCODING ...]`
  — options parsed, mostly validated-and-ignored or rejected (Q3).
- `COPY t [(cols)] FROM STDIN | TO STDOUT [WITH (options)]` — the wire
  side is in design/05; text format at minimum, CSV/binary optional (Q4).
  The `FREEZE` option must at least be accepted: `pgbench -i` issues
  `copy <table> from stdin with (freeze on)` for every table when the
  server reports version 14 or later (verified in pgbench source;
  re-verify for 19.0), and design/05 recommends reporting `19.0`.
  Whether FREEZE semantics (tuples born frozen) are implemented or the
  option is accepted-and-ignored initially is a storage decision; it
  must not be a syntax error.
- `SET` / `SHOW` / `RESET` / `DISCARD ALL` — session-state utility
  statements psql and pgbench issue (design/05 §7); the GUC set itself
  is defined in `01-architecture.md` section 9.
  `COPY ... FROM 'file'` (server-side file): **Assumption:** reject with
  the same error class as PostgreSQL would for a non-superuser, or support
  only under the data directory. pgbench uses `FROM STDIN` only.
- Pending Q1: `CREATE TABLE [IF NOT EXISTS] name (col type [NOT NULL]
  [PRIMARY KEY] [DEFAULT expr], ..., [PRIMARY KEY (cols)])`,
  `ALTER TABLE name ADD PRIMARY KEY (cols)`, `DROP TABLE [IF EXISTS]
  names`, `VACUUM [ANALYZE] [tables]`, `ANALYZE [tables]`.
  Column types restricted to the supported type set (§7.3). `DEFAULT`
  expressions: **Assumption:** support constant defaults only at first;
  pgbench tables have none.
- Everything else must produce a syntax error (SQLSTATE 42601), not a
  crash. The reduced grammar naturally does this. Note the behavioral
  difference from the oracle: a statement PostgreSQL accepts but we do not
  support yields `syntax error at or near "..."` instead of executing.
  **Assumption:** acceptable; alternatively parse-and-reject with
  `feature_not_supported` (0A000) for a curated list of common statements
  (`CREATE INDEX`, `GRANT`, ...) to give clearer errors. Owner decision
  (Q5). Note `CREATE INDEX` specifically: the owner requirement says
  indexes are created together with `CREATE DATABASE`, which suggests no
  standalone `CREATE INDEX`; but pgbench creates its PK indexes via
  `ALTER TABLE ... ADD PRIMARY KEY`, so index creation must exist as an
  internal operation regardless.

### 2.3 Scanner details

Port `scan.l` behavior for: identifiers (unquoted folded to lower case,
double-quoted preserved, 63-byte truncation `NAMEDATALEN-1`), string
literals with `''` escaping, `E'...'` escape strings, dollar-quoted strings
(psql sends these in some `\d` queries and users paste them; cheap to
support), `--` and nested `/* */` comments, `$n` parameters, operators
(including multi-char and the `OPERATOR(schema.op)` form — **Assumption:**
`OPERATOR()` form can be dropped), `::`, `:=`, `=>` (named notation —
droppable if function-call named arguments are out of scope).

The keyword list shrinks to the subset grammar's keywords, but the
reserved/unreserved categorization of retained keywords should match
`kwlist.h` so that e.g. a column named `value` or `type` behaves as in
PostgreSQL. This is mostly a matter of copying the relevant rows.

flex/bison integration with Zig: generate C sources with flex/bison at build
time and compile them with `zig cc` (or `@cImport` the generated headers),
with the parser actions written in C calling into Zig node-construction
functions via a small C ABI shim, **or** write actions that build a neutral
C-side tree which Zig then converts. **Assumption / recommendation:** parser
actions in C that call `extern` Zig functions to allocate nodes in the query
arena. This keeps one tree representation (the Zig tagged unions) and avoids
a second C tree type. The scanner needs the same treatment for literal
values. `YYLTYPE`/location tracking is kept: error positions
(`syntax error at or near "x" at character N`) are part of wire-visible
behavior that psql displays and tests may compare.

Reentrancy: PostgreSQL's parser uses globals (`parsetree`, scanner state in
`core_yyscan_t`). With one parser invocation per worker thread, the flex
scanner must be reentrant (`%option reentrant`) and bison pure
(`%define api.pure`), with per-parse state passed explicitly. This is a
mechanical change from `scan.l`/`gram.y`, which already mostly support it
(PostgreSQL itself runs the parser in a single-threaded backend, but the
scanner is already written around `yyscan_t`).

## 3. Parse analysis

Port of the relevant parts of `src/backend/parser/analyze.c`,
`parse_clause.c`, `parse_expr.c`, `parse_target.c`, `parse_relation.c`,
`parse_type.c`, `parse_coerce.c`, `parse_oper.c`, `parse_func.c`,
`parse_agg.c`. Output: a `Query` tree with `RangeTblEntry`s, resolved
`Var`s (varno/varattno), typed expression trees (`Const`, `Var`, `OpExpr`,
`FuncExpr`, `Aggref`, `BoolExpr`, `NullTest`, `CaseExpr`, `CoalesceExpr`,
`SubLink`, `Param`, `CoerceViaIO`/cast nodes as needed), `TargetEntry`s,
join tree, `groupClause`/`sortClause`/`limitCount`/`limitOffset`, and for
DML the result relation and `RETURNING` list.

Key simplifications from the reduced scope:

- **Types and coercion.** Only the minimal type set (§7.3) exists, so the
  implicit-cast graph is tiny: integer widening (`int2 -> int4 -> int8`),
  integer -> `float8`/`numeric` if those types are included, `varchar`/
  `bpchar` -> `text`, unknown literals resolved by context. Operator and
  function resolution still goes through catalogs (`pg_operator`,
  `pg_proc`) if we keep them (§7), but with a fixed built-in set the
  resolution tables can equally be compiled in. **Assumption:** keep
  `pg_proc`/`pg_operator` rows for the built-ins (psql `\df`/`\do` and
  `\d` output formatting query them), but resolve against an in-memory
  table built at startup from the same data, not by scanning catalogs per
  query. This is what PostgreSQL effectively does via syscache; we skip
  the syscache layer and use plain hash maps keyed by OID/name, invalidated
  wholesale on DDL (DDL is rare; see §7.4).
- **Name resolution.** Schemas: `public` plus `pg_catalog` only
  (**Assumption**; `CREATE SCHEMA` out of scope). `search_path` is parsed
  as a GUC but effectively fixed to `"$user", public` with `pg_catalog`
  implicitly first, as in PostgreSQL. No temporary tables initially
  (**Assumption**; psql does not need them, some user scripts do — Q6).
- **Aggregates.** `count`, `sum`, `avg`, `min`, `max` over numeric/string
  types; `GROUP BY` / `HAVING`. Aggregate argument/transition/final
  functions are the built-in ones from `pg_proc` equivalents compiled in.
- **DML specifics.** `UPDATE`/`DELETE` produce a `Query` with the target
  relation, a scan of it (possibly joined via `FROM`/`USING`), and
  expressions for new tuple values; row identity for the executor is the
  tuple TID carried through the plan (PostgreSQL's `ctid` junk attribute
  mechanism, `resjunk`). `INSERT ... SELECT` and multi-row `VALUES` use a
  `ValuesScan` or subquery plan feeding `ModifyTable`.

## 4. Rewrite

PostgreSQL's rewrite system (`src/backend/rewrite/`) implements views and
rules. With no views, no rules, and no `INSTEAD OF` triggers in scope, the
rewrite stage is nearly a no-op. What remains from `QueryRewrite`:

- Expanding `*` and whole-row references is actually done in parse analysis
  (`expandRTE` in `parse_target.c`), not rewrite; no action needed here.
- Row-level security policies: out of scope, no `securityQuals`.
- `RETURNING` and DML target handling need no rewriting.
- One real consumer: if `INSERT ... ON CONFLICT` were supported, rewrite/
  analysis builds the arbiter index inference; out of scope per §2.2.

**Design:** keep an explicit rewrite step in the pipeline that currently
returns the query unchanged (plus, later, a place to hang view expansion if
views enter scope). Keeping the stage boundary costs nothing and preserves
the port's structure. `CREATE VIEW` is a syntax error under the subset
grammar.

## 5. Planner

Port subset of `src/backend/optimizer/`: `plan/planner.c`,
`plan/createplan.c`, `path/allpaths.c`, `path/indxpath.c`,
`path/joinpath.c`, `path/costsize.c`, `util/relnode.c`, `util/pathnode.c`,
`prep/prepjointree.c`, `prep/prepqual.c`, `prep/prepunion.c` (if set ops),
`geqo/` (only if join counts warrant it — see below).

### 5.1 What the workload actually needs

pgbench's built-in TPC-B-like transaction (per client, repeatedly):

```sql
BEGIN;
UPDATE pgbench_accounts SET abalance = abalance + :delta WHERE aid = :aid;
SELECT abalance FROM pgbench_accounts WHERE aid = :aid;
UPDATE pgbench_tellers  SET tbalance = tbalance + :delta WHERE tid = :tid;
UPDATE pgbench_branches SET bbalance = bbalance + :delta WHERE bid = :bid;
INSERT INTO pgbench_history (tid, bid, aid, delta, mtime)
  VALUES (:tid, :bid, :aid, :delta, CURRENT_TIMESTAMP);
END;
```

(Note: `CURRENT_TIMESTAMP` — a timestamp type/function. With "minimal
numeric and string types", `mtime timestamp` in `pgbench_history` and
`CURRENT_TIMESTAMP` must still work for `pgbench -i` + run. Either
`timestamp` joins the type set as a minimal extra, or `mtime` is stored via
a type that accepts the literal. **This forces `timestamp` (OID 1114) into
scope at least minimally** — see Q7. Similarly `filler char(88)` forces
`bpchar`.)

So the hot paths are: single-row PK index lookup + heap fetch + update
(HOT or not — storage design's concern), single-row index scan for the
`SELECT`, and a plain insert. Planner quality requirements beyond "pick the
PK index scan for `WHERE pk = const`" come from interactive psql use and
from `pgbench`'s other built-in scripts (`select-only`: PK lookup;
`simple-update`: as above minus the teller/branch updates; it still inserts into history) and custom scripts users
may run (aggregates over `pgbench_accounts`, e.g.
`SELECT sum(abalance) FROM pgbench_accounts`, joins
accounts–branches). The planner must therefore be a real, if small,
cost-based planner, not a pattern matcher — otherwise `sum(abalance)` over
a large accounts table or a join would still work via seq scan, but any
selective `WHERE` on a non-PK column and any join order choice would be
arbitrary.

### 5.2 Planner scope by phase

(Phase numbering in this section is planner-local and does not match the
project phases in `07-development-process.md` section 6; planner
"Phase 1" lands inside project Phase 4.)

**Phase 1 (pgbench-correct):**

- Single-relation planning: `SeqScan` and `IndexScan` paths; index path
  generation for B-tree indexes with `=`/`<`/`<=`/`>`/`>=` clauses on
  leading columns (port of the core of `create_index_paths` /
  `indxpath.c`, without skip scan, without `IN`-list expansion initially).
- Restriction clause selectivity: default selectivities and, if
  `pg_statistic` exists (§7), MCV/histogram-based estimates for `=`
  and range clauses (`selfuncs.c` subset). Without statistics, a PK
  equality must still be estimated as ~1 row: use index uniqueness
  (`indisunique`) to force rows=1 for full-key equality, as PostgreSQL
  does via unique-index logic in `indxpath.c`.
- Cost model: PostgreSQL defaults — `seq_page_cost=1.0`,
  `random_page_cost=4.0`, `cpu_tuple_cost=0.01`,
  `cpu_index_tuple_cost=0.005`, `cpu_operator_cost=0.0025`,
  `effective_cache_size` — with `cost_seqscan`/`cost_index` ported
  faithfully, including index correlation discount if statistics provide
  it (else assume correlation 0, i.e. worst case; absent ANALYZE data the
  defaults still favor index scans for 1-row lookups by a wide margin).
- `Sort` (for `ORDER BY`, and to feed merge join / group aggregate),
  `Limit`, `Agg` in both hashed and sorted/grouped forms
  (`nodeAgg.c`), `Unique` for `DISTINCT` (or hash aggregate with no
  aggregates — PostgreSQL uses `HashAggregate`/`Unique` depending on
  costing; either is fine).
- Joins: nested loop (with inner index scan parameterization — essential
  for `accounts JOIN branches ON abid = bid` style queries and for
  `UPDATE ... FROM`), hash join, merge join. Join search: dynamic
  programming over subsets as in `join_search`/`standard_join_search`
  (`joinrels.c`), capped at, say, 8–10 relations; GEQO omitted
  (**Assumption:** queries with more joined tables than the DP cap fall
  back to a greedy left-deep order; document the cap).
- `ModifyTable` planning for INSERT/UPDATE/DELETE, including the
  `ctid` junk attribute and `RETURNING` projection.
- Subqueries: `SubqueryScan` for `FROM` subqueries (with pull-up of simple
  subqueries, `prepjointree.c` subset — pull-up is where much planner
  complexity lives; **Assumption:** Phase 1 may skip pull-up and always
  materialize `SubqueryScan`, accepting worse plans for view-like queries,
  since there are no views). Scalar/`EXISTS`/`IN` sublinks executed as
  `SubPlan`/`InitPlan` (Phase 2 if needed).

**Phase 2 (psql-credible):**

- Set operations (`UNION` etc. via `Append` + `Unique`/`HashAggregate`),
  `ValuesScan`, `Materialize`, `Memoize` (optional), index-only scans
  (needs visibility map — storage design decides if VM exists; if page
  format compatibility includes the VM fork, index-only scan is feasible),
  `IN`-list index scans (`ScalarArrayOpExpr`), `BitmapHeapScan`/
  `BitmapIndexScan` for medium-selectivity index conditions,
  `Gather`/parallel query: **out of scope** (threaded model could do it,
  but owner scope does not ask; `max_parallel_workers_per_gather=0`
  equivalent).

Explicitly out of planner scope: partitioning, inheritance, foreign
tables, lateral joins (Phase 2 at earliest), window functions, grouping
sets/rollup/cube, `ORDER BY` index pathkeys beyond single-index ordered
scans (ordered index scan to avoid a sort is Phase 1-cheap: pathkeys from
index order, `build_index_paths` already produces them).

### 5.3 Statistics and ANALYZE

`pgbench -i` runs `VACUUM ANALYZE` per table (unless `-n`), before creating primary keys. Two options:

1. Accept `VACUUM`/`ANALYZE` and implement ANALYZE for real: sample heap
   pages, compute `pg_class.reltuples`/`relpages`, and per-column
   `pg_statistic` rows (null fraction, n_distinct, MCVs, histogram,
   correlation) for numeric/string columns. This is a port of
   `commands/analyze.c` + `utils/adt/selfuncs.c` consumers. Significant
   but self-contained work.
2. Accept and no-op them, maintaining `reltuples`/`relpages` incrementally
   or by periodic heap scan, and plan with default selectivities.

**Recommendation:** Phase 1 = option 2 plus accurate `relpages` (from
relation size) and `reltuples` maintained approximately (e.g. updated by
COPY/INSERT counts and by a lightweight count during checkpoint/vacuum).
PK-lookup plans are correct without statistics; aggregate/join plans are
merely less informed. Phase 2 = real ANALYZE if plan quality on
non-PK predicates matters. Owner decision (Q8). Note `VACUUM` itself
(dead-tuple reclamation) is storage's concern; query processing only needs
the statement accepted and routed.

### 5.4 Prepared statements and plan caching

The extended query protocol (design/05) introduces named/unnamed prepared
statements. PostgreSQL caches plans (`utils/cache/plancache.c`) with
generic-vs-custom plan choice after 5 executions. **Assumption:** Phase 1
replans on every `Execute` (parse analysis + planning per execution;
pgbench's default protocol is simple query, and even `--protocol=prepared`
tolerates replanning functionally, just slower). Phase 2: cache the
analyzed `Query` per prepared statement and replan only on catalog
invalidation; generic plans with `Param` nodes in index quals are then
required, which the planner must support (parameterized index scan with
runtime key). Flag as Q9 because it affects benchmark comparability with
the oracle.

## 6. Executor

Port subset of `src/backend/executor/`. Volcano-style pull model
(`ExecProcNode`) exactly as PostgreSQL; in Zig, each plan node is a struct
with a vtable-like function pointer set, or a tagged union with a dispatch
switch — **Assumption:** tagged union + switch; choose for code clarity.

Node types needed:

| Node | PostgreSQL source | Phase |
|---|---|---|
| SeqScan | `nodeSeqscan.c` | 1 |
| IndexScan | `nodeIndexscan.c` | 1 |
| IndexOnlyScan | `nodeIndexonlyscan.c` | 2 (needs VM) |
| BitmapHeapScan + BitmapIndexScan | `nodeBitmap*.c` | 2 |
| NestLoop | `nodeNestloop.c` | 1 |
| HashJoin (+ Hash) | `nodeHashjoin.c`, `nodeHash.c` | 1 |
| MergeJoin | `nodeMergejoin.c` | 1 |
| Sort | `nodeSort.c` + `utils/sort/tuplesort.c` | 1 |
| Agg (hashed/sorted) | `nodeAgg.c` | 1 |
| Limit | `nodeLimit.c` | 1 |
| Unique | `nodeUnique.c` | 1 |
| Result | `nodeResult.c` | 1 |
| ModifyTable | `nodeModifyTable.c` | 1 |
| ValuesScan | `nodeValuesscan.c` | 1 (multi-row INSERT) |
| SubqueryScan | `nodeSubqueryscan.c` | 1 |
| Append | `nodeAppend.c` | 2 (set ops) |
| Materialize / Memoize | `nodeMaterial.c`, `nodeMemoize.c` | 2 |
| LockRows | `nodeLockRows.c` | 2 (`SELECT ... FOR UPDATE`) |
| SetOp | `nodeSetOp.c` | 2 |

`SELECT ... FOR UPDATE/SHARE`: pgbench does not need it; psql users might.
**Assumption:** Phase 2; until then the grammar rejects the locking clause
(or analysis rejects with `feature_not_supported`).

Executor infrastructure to port:

- Tuple slots: `TupleTableSlot` equivalents — virtual slots (array of
  `Datum` values) and heap-tuple slots. The in-memory `Datum`
  representation is **not** settled here: `06-types-and-functions.md`
  section 8 proposes a tagged union (Option B) over PostgreSQL's untagged
  8-byte word (Option A), and that choice is an owner-level open
  question. Page/WAL format compatibility does not depend on it (only
  tuple formation/deforming converts), but executor code shape does, so
  it must be decided before Phase 4 implementation.
- Expression evaluation: interpreted only, no JIT (owner scope excludes
  async IO and replication; JIT is not mentioned — **Assumption:** no JIT,
  matching `jit=off`). Port the expression-step interpreter
  (`execExprInterp.c`) in simplified form: compile each expression tree to
  a flat array of steps (`ExprState`) once per plan node init, evaluate
  with a value/null stack. This is much simpler than PostgreSQL's full
  step set (no `EEOP_*` variants for every type combination); a generic
  step per node type with function-pointer calls for operators/functions
  is adequate. Short-circuit `AND`/`OR`, `CASE`, `COALESCE` semantics must
  match, including not evaluating error-raising branches
  (`SELECT CASE WHEN x<>0 THEN 1/x END`).
- Projection (`ExecProject`), qualification filtering, `RETURNING`
  projection, junk-attribute handling for `ctid`.
- `ModifyTable`: INSERT (index insertion for all B-tree indexes, unique
  checking via index AM), UPDATE (new tuple version, HOT decision is
  storage/index concern; EvalPlanQual recheck under READ COMMITTED when a
  concurrent update is encountered — this is required for correctness of
  pgbench under contention: two clients updating the same account row must
  serialize and the second must re-read the newest version and re-apply
  `abalance = abalance + delta`. Port `EvalPlanQual` logic for the
  single-relation case at minimum), DELETE. Command tags:
  `INSERT 0 n`, `UPDATE n`, `DELETE n`, `SELECT n` (see design/05).
- COPY execution: `commands/copyfrom.c` / `copyto.c` subset — text format
  parse/emit per column type input/output functions, `NULL` marker `\N`,
  delimiter/quote handling for CSV if supported (Q4). pgbench `-i` COPYs
  `pgbench_accounts` rows as tab-separated text with `filler` strings;
  throughput here determines init time at large scale factors, so the
  COPY path should insert directly (heap insert + index build deferred
  until `ADD PRIMARY KEY`, which is the order pgbench uses — accounts are
  COPYed before the PK is added, so no per-row index maintenance during
  COPY; good).
- Sort: `tuplesort` port with in-memory quicksort and spill to temp files
  past `work_mem`. **Assumption:** Phase 1 in-memory only with a generous
  `work_mem` default and an error (or unbounded memory) beyond it;
  external merge sort Phase 2. Hash aggregate/join similarly need spill
  handling eventually; Phase 1 in-memory with `work_mem` as a soft limit.
- Errors: PostgreSQL `ereport`/`elog` with SQLSTATEs becomes Zig error
  unions plus a thread-local error record (message, detail, hint, SQLSTATE,
  position) that the protocol layer serializes (design/05). Transaction
  abort semantics on error must match: error inside explicit transaction
  puts it in aborted state (`25P02` on subsequent commands until
  `ROLLBACK`), which pgbench and psql both observe.

## 7. Catalogs and bootstrap

### 7.1 Which catalogs

PostgreSQL 19 has ~80 `pg_catalog` tables. We need only those that (a) the
server itself consults, and (b) psql's meta-commands and common
introspection queries touch. Minimal set:

| Catalog | Why |
|---|---|
| `pg_database` | `CREATE DATABASE`, connection startup lookup, `\l` |
| `pg_class` | every relation/index; planner (`relpages`, `reltuples`), `\d`, `\dt` |
| `pg_attribute` | columns of every relation; tuple descriptor construction |
| `pg_type` | type OIDs, typlen/byval/align, input/output functions; `\d` formatting |
| `pg_namespace` | `pg_catalog`, `public`; `\dn`, name resolution |
| `pg_index` | index definitions, PK/unique flags; planner, `\d` |
| `pg_constraint` | primary keys (psql `\d` shows them; pgbench adds PKs) |
| `pg_authid` | roles; connection user lookup, `\du` (trust auth still needs a role row) |
| `pg_proc` | built-in functions; `\df`, `format_type` support functions |
| `pg_operator` | built-in operators; `\do`, planner operator lookup |
| `pg_am` | `btree` row; `\d` index display joins it |
| `pg_tablespace` | `pg_default`/`pg_global` rows; `\db`, some psql queries |
| `pg_statistic` | only if real ANALYZE (Q8); else omit or keep empty |
| `pg_depend` | psql `\d` queries it for some objects; can exist empty |
| `pg_description` | comments; psql `\d+` joins it; can exist empty |
| `pg_collation` | string comparison semantics; `default`/`C`/`POSIX` rows |
| `pg_cast` | cast graph consulted by parse analysis (§3, 06 §6); seeded for the supported types |
| `pg_settings` | conditional: minimal relation for `SHOW ALL` / psql `\dconfig` (05 §7, Q7 there) |
| `pg_roles` | conditional: view in PostgreSQL; may be a real table with the view's columns for psql `\du` (05 §9) |

Catalogs deliberately omitted (queries against them error with
`relation "pg_xxx" does not exist`, unlike the oracle): `pg_policy`,
`pg_rewrite`, `pg_trigger`, `pg_extension`, `pg_publication`, etc.
**Assumption:** acceptable divergence; psql's common meta-commands
(`\d`, `\dt`, `\l`, `\du`, `\df`, `\dn`) must be tested against the real
psql 19 binary and the catalog set extended until they work (design/05
§9). Views in `pg_catalog` that psql uses indirectly and
`information_schema`: **Assumption:** out of scope initially.

Catalog heap tuples use the same page format as user tables (owner
requirement: page format compatibility), with catalog-specific tuple
layouts defined by the column sets we choose. If we keep column sets
identical to PostgreSQL's for the retained catalogs, catalog pages are in
principle readable by the oracle and vice versa — see §7.2 option B.

### 7.2 Bootstrap / initdb strategy

Two strategies, to be decided by the owner (Q10):

**Option A — own init (recommended).** A `simplepg --initdb` mode (or
first-start initialization) that creates the data directory, control file,
`template1`/`postgres` databases, and populates catalogs from compiled-in
initial data (the equivalent of PostgreSQL's `postgres.bki` generated from
`src/include/catalog/*.dat`, restricted to our catalog/type/function set).
`CREATE DATABASE` then copies the template database directory file-by-file
(PostgreSQL's default `FILE_COPY` strategy in `commands/dbcommands.c`),
assigning a new database OID and inserting a `pg_database` row.
Advantages: catalog contents match exactly what the server implements (no
rows describing unsupported types/functions that psql would then display
but the server cannot execute); no dependency on running oracle binaries;
init is fast and testable. Disadvantages: we must author the initial-data
tables (types, operators, functions, catalog self-descriptions — the
bootstrap catalogs `pg_class`, `pg_attribute`, `pg_type`, `pg_proc` need
hand-seeded rows describing themselves, as in PostgreSQL's bootstrap mode,
`src/backend/bootstrap/bootparse.y`); a data directory created by us is
not expected to be startable by real PostgreSQL (catalogs missing), despite
page-level compatibility.

**Option B — reuse PostgreSQL initdb output.** Run the oracle's `initdb`
(from the submodule build) to create a cluster, then start simplepg on it,
relying on page/WAL/control-file format compatibility. Advantages: full
catalog contents, psql meta-commands see a complete `pg_catalog`, and
"format compatible" is proven in the strongest sense. Disadvantages:
catalogs describe ~80 tables and hundreds of types/functions we do not
implement — every catalog scan, `\d` output, and error path must tolerate
rows for unsupported objects; `pg_proc` rows reference C function symbols
(`probin`/`prosrc`) that do not exist in our binary, so function lookup
must special-case built-ins by OID anyway; the control file and WAL must
be accepted exactly (system identifier, catalog version `CATALOG_VERSION_NO`,
checkpoint record format), coupling us to byte-level details the owner may
not intend; and shipping/running requires the oracle build present, which
conflicts with a standalone Zig binary. Also `CREATE DATABASE ... TEMPLATE`
copying a full PostgreSQL template propagates all of the above into every
database.

**Recommendation:** Option A, with catalog column layouts kept identical
to PostgreSQL's for retained catalogs where free to do so, so that
page-format compatibility remains meaningful and a future Option-B
experiment stays possible. The owner requirement "WAL format and page
format compatible" is then interpreted as: same on-disk page layout
(`PageHeaderData`, line pointers, tuple header, HOT chains, toast pointer
format if TOAST exists — storage design), same WAL record framing and
resource-manager record types for the operations we perform, such that
records we write are parseable by `pg_waldump` and pages by `pageinspect`.
Whether byte-level cluster interchangeability (Option B) is actually
required is Q10.

Bootstrap-mode mechanics under Option A: mirror PostgreSQL's approach in
miniature — a hardcoded "bootstrap" phase where the four bootstrap catalogs
are created from compiled-in row data with fixed OIDs (PostgreSQL assigns
catalog OIDs < 16384 from `*.dat` files; we should reuse PostgreSQL's OID
assignments for retained objects so that type OIDs, operator OIDs, and
function OIDs match the oracle — this matters for the wire protocol,
design/05 §6, and for any test comparing `pg_type` contents). User objects
get OIDs from 16384 upward (`FirstNormalObjectId`), allocated from a
shared counter persisted in the control file / checkpoint, replacing
PostgreSQL's `pg_control` + WAL-logged OID counter.

### 7.3 Type system (minimal numeric/string)

Proposed set (**Assumption**, owner to confirm — Q7):

| Type | OID | Notes |
|---|---|---|
| `boolean` | 16 | needed for `WHERE` results, `IS TRUE`, psql display |
| `int8`/`bigint` | 20 | |
| `int2`/`smallint` | 21 | |
| `int4`/`integer` | 23 | pgbench tables |
| `text` | 25 | |
| `float4`/`real` | 700 | "numeric minimum" — include? |
| `float8`/`double precision` | 701 | aggregates `avg` return float8/numeric |
| `bpchar`/`char(n)` | 1042 | pgbench `filler char(88)` — required |
| `varchar(n)` | 1043 | |
| `numeric` | 1700 | `avg(int)` returns numeric in PostgreSQL; include? |
| `timestamp` | 1114 | pgbench `mtime`, `CURRENT_TIMESTAMP` — required in some form |
| `date` | 1082 | optional |
| `void` | 2278 | function return placeholder in `pg_proc` |
| `unknown` | 705 | literal resolution |

Each type needs: input/output functions (text format; binary send/receive
for extended protocol parameters/results — design/05), comparison
operators and B-tree operator class (for indexes and `ORDER BY`/`GROUP
BY`), hash function (hash join/aggregate), cast functions per §3, and
aggregate transition functions where applicable. `numeric` is the
expensive one (arbitrary precision, `utils/adt/numeric.c` ~7k lines);
**Assumption:** if included, implement a reduced numeric (e.g. backed by
i128 fixed-point with PostgreSQL-compatible text I/O and on-disk varlena
format) and accept divergence for extreme precision. Whether `avg()`
returning `float8` instead of `numeric` is acceptable divergence is part
of Q7. String collation: bytewise/`C` collation only
(**Assumption**); `LIKE`/`ILIKE` ASCII case folding; encoding UTF-8 only
(**Assumption** — `CREATE DATABASE ... ENCODING` other than UTF8/SQL_ASCII
rejected or ignored, Q3).

TOAST: `char(88)`/`text` values in pgbench are small; but arbitrary user
text can exceed page size. Page-format compatibility implies the toast
pointer format; whether actual TOAST storage (external toast table,
compression) is implemented or oversized tuples are rejected is a storage
design question with a query-processing surface (detoasting in executor,
`pg_class.reltoastrelid`). Flagged as Q11.

### 7.4 Catalog caches and invalidation

> **Conflict to resolve (owner/architecture decision).** This section
> proposes shared catalog caches with no invalidation queue.
> `01-architecture.md` sections 3.1/4.1 and
> `03-transactions-and-mvcc.md` section 2.3 propose the opposite:
> per-backend relcache/syscache kept coherent by a shared sinval queue,
> preserving PostgreSQL's invalidation timing. Both cannot be built.
> The shared-cache design is simpler; the per-backend design ports
> PostgreSQL's coherence logic (and its timing assumptions in DDL and
> planner code) more literally. Decide before Phase 3.

PostgreSQL's syscache/relcache with invalidation messages
(`utils/cache/inval.c`) exists because backends are processes. In one
process with threads, caches can be genuinely shared: a global relcache
(hash map OID -> relation descriptor) guarded by a RW-lock, invalidated
synchronously by DDL under the appropriate lock. This deletes the entire
invalidation-message machinery. Care needed: a running query must keep
using the tuple descriptor it planned with even if DDL commits meanwhile;
PostgreSQL solves this with lock levels (`AccessShareLock` on scanned
relations vs `AccessExclusiveLock` for DDL). We keep the same lock-level
discipline (lock manager design) and reference-count relcache entries so
in-flight queries hold their descriptor. **Assumption:** DDL
(`CREATE TABLE`, `ALTER ... ADD PRIMARY KEY`, `DROP TABLE`,
`CREATE DATABASE`) takes locks that exclude concurrent access to the
affected relation, as in PostgreSQL; no attempt at online DDL.

## 8. Testing strategy (query processing)

- Differential testing against the oracle submodule build: same SQL script
  to both servers via psql, compare stdout/stderr/command tags. Start with
  pgbench `-i` + short run, and psql meta-command smoke tests.
- `EXPLAIN` support: **Assumption:** implement `EXPLAIN` (text format)
  early — it is the main debugging tool for planner work and psql users
  expect it; `EXPLAIN ANALYZE` Phase 2. This adds `ExplainStmt` to the
  grammar subset. Owner confirmation in Q5.
- PostgreSQL's regression tests (`src/test/regress`) are mostly out of
  scope (they exercise unsupported features), but selected files
  (`select`, `insert`, `update`, `delete`, `join`, `aggregates`,
  `limit`, `copy`) can be mined for test cases.

## Open questions

- **Q1 (blocking).** The owner's statement list omits `CREATE TABLE`,
  `ALTER TABLE ... ADD PRIMARY KEY`, `DROP TABLE`, and `VACUUM ANALYZE`,
  all of which `pgbench -i` issues. Confirm these four are in scope as a
  minimal DDL subset (this document assumes yes), or specify how pgbench
  initialization is expected to work otherwise (e.g. pre-created schema
  via `CREATE DATABASE`).
- **Q2.** Non-`READ COMMITTED` isolation clauses in `BEGIN`: reject with
  error, or accept and silently run as READ COMMITTED? Same question for
  `SET TRANSACTION` / `SET default_transaction_isolation`.
- **Q3.** `CREATE DATABASE` options (owner, template, encoding, locale,
  tablespace): which are honored, ignored, or rejected? Is UTF-8-only
  encoding acceptable?
- **Q4.** COPY formats: text only, or also CSV and binary? Server-side
  file COPY (`FROM 'path'`) supported, restricted, or rejected?
- **Q5.** Unsupported-but-valid PostgreSQL statements: plain syntax error
  from the subset grammar, or curated `feature_not_supported` errors?
  Is `EXPLAIN` in scope? `CREATE INDEX` standalone (owner text suggests
  indexes only via `CREATE DATABASE` / PK creation)?
- **Q6.** Temporary tables, savepoints, `SELECT ... FOR UPDATE`:
  confirmed out of scope for Phase 1?
- **Q7.** Exact type set: is `timestamp` accepted as a required extra
  (pgbench `mtime`/`CURRENT_TIMESTAMP`)? `float4`/`float8`? `numeric`
  (full, reduced, or absent with `avg()` returning float8)? `date`?
  `boolean`?
- **Q8.** ANALYZE: real statistics collection, or accept-and-no-op with
  approximate `reltuples` (Phase 1 recommendation)? Is `VACUUM` expected
  to reclaim space (storage design) or merely be accepted?
- **Q9.** Prepared-statement plan caching: replan per `Execute` in
  Phase 1 acceptable, given pgbench `--protocol=prepared` benchmark
  comparability?
- **Q10 (blocking).** Bootstrap strategy: own initdb with compiled-in
  catalog data (recommended), or must simplepg start on a data directory
  created by PostgreSQL 19 `initdb` (and/or vice versa)? This decides how
  literally "page/WAL format compatible" must be taken at cluster level.
- **Q11.** TOAST: implemented, or oversized tuples rejected? Affects
  executor detoasting and `pg_class` contents.
- **Q12.** `INSERT ... ON CONFLICT`, `RETURNING` (assumed in), window
  functions, CTEs (`WITH`): confirm phase placement. CTEs in particular
  are common in psql use; this document currently omits them entirely.
