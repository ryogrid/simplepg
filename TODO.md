# simplepg — TODO and progress ledger

Progress is managed in this file. Check off tasks as they land; record the
commit hash next to completed tasks. Commit and push every 1 task, or every
2–3 small tasks. Design documents live in `design/`; read the relevant one
before starting a phase. The PostgreSQL 19.0 oracle is the `postgres/`
submodule — verify every format constant against it before coding it.

## Open decisions (owner)

Blocking (decided 2026-12-18: all recommendations adopted):

- [x] D1. DDL subset: CREATE/DROP TABLE, ALTER TABLE ADD PRIMARY KEY,
      VACUUM/ANALYZE acceptance, COMMIT/END — assumed required by
      `pgbench -i` (design/00 §4, design/04 Q1). Before Phase 3.
- [x] D2. Bootstrap: own initdb (recommended, design/04 Option A) vs
      starting on a stock PostgreSQL 19.0 initdb cluster. Before Phase 3.
- [x] D3. Datum representation: tagged union (design/06 Option B) vs
      faithful 8-byte word (Option A). Before Phase 4.
- [x] D4. Catalog cache: per-backend cache + invalidation queue
      (design/01, 03) vs shared cache (design/04 §7.4). Before Phase 3.
- [x] D5. Type set confirmation: float4/float8 and timestamp/timestamptz
      in v1 (pgbench forces timestamp + bpchar); numeric deferred, so
      `1.5` is float8 unlike PostgreSQL. Before Phase 3.
- [x] D6. VACUUM scope: pruning + minimal vacuum + autovacuum-lite
      (design/03 §4); ANALYZE real statistics vs no-op. Before Phase 5.
- [x] D7. Authentication trust-only; `server_version` reported as 19.0
      (affects pgbench COPY FREEZE and psql catalog queries). Before Phase 2.

Deferrable: TOAST absence (~8 KB row cap), psql meta-command fidelity,
grammar reduction strategy, page checksums default, WAL insert-lock
partitioning, multixact avoidance (no FOR SHARE/FK), savepoints,
ON CONFLICT, COPY formats, config file format, build mode, performance
targets. See the Open questions section of each design document.

## Phase 0 — Repository and skeleton

- [x] Register `postgres/` (REL_19_0) as a git submodule
- [x] LICENSE (PostgreSQL License, derivative notice)
- [x] design/ document set (00–07), agent-reviewed
- [x] TODO.md (this file) and README.md
- [x] build.zig skeleton: `simplepg` executable, flex/bison generation step,
      libc linking; builds and prints version
- [x] Source tree layout mirroring PostgreSQL `src/backend` (design/07 §2)
- [x] Test harness skeleton: SQL regression runner with oracle-generated
      expected output (design/07 §5) — test/scripts/run_regression.py,
      pure-Python wire client; expected outputs generated from simplepg
      and reviewed against PostgreSQL behavior, deviations marked in .sql

## Phase 1 — Foundations

- [x] Memory contexts on Zig arenas; per-thread current context
- [x] Error handling: ereport equivalent on Zig error unions + thread-local
      ErrorData; SQLSTATEs
- [x] Synchronization: spinlock, LWLock (futex), latch (eventfd + poll),
      condition variables
- [x] GUC subset: define/parse config file + command line, SHOW/SET/RESET
- [x] Logging (stderr, PostgreSQL-like format)
- [x] Datum + minimal type input/output (bool, int2/4/8, float4/8, text,
      varchar, bpchar, timestamp, timestamptz, oid, name, "char")
- [x] Page primitives: PageHeaderData, line pointers, item insertion,
      page checksums (verify constants against oracle)

## Phase 2 — Server shell and wire protocol

- [x] postmaster: listener (TCP + Unix socket), thread-per-backend spawn,
      synthetic BackendKeyData, cancel-request handling
- [x] Startup packet, protocol 3.0/3.2 negotiation
      (NegotiateProtocolVersion), trust authentication, ParameterStatus
- [x] Simple query protocol loop with stub executor (SELECT 1 path)
- [x] Extended query protocol: Parse/Bind/Describe/Execute/Sync/Flush/Close
- [x] ErrorResponse / NoticeResponse / CommandComplete / ReadyForQuery
- [x] psql connects and runs trivial queries (verified 2026-12-18 with
      stock psql 19.0 from the oracle tree; see Phase 6)

## Phase 3 — Storage, catalogs, DDL

- [x] Storage manager (md equivalent): relation files, forks, segments,
      fsync policy, pending deletes
- [x] Buffer manager: shared buffers, BufferDesc state word (PG19 layout),
      clock sweep, pin/unpin discipline
- [x] WAL: segment files, XLogRecord framing, CRC-32C, insert + flush,
      full-page writes, group commit basics
- [x] pg_control, checkpoint record (RM_XLOG_ID), checkpointer thread,
      background writer thread (minimal)
- [x] Crash recovery: redo from last checkpoint (heap/btree/xact/clog/
      smgr/dbase/relmap resource managers as they land)
- [x] CLOG (pg_xact) SLRU; XID assignment; commit/abort records
- [x] Catalogs: minimal set (design/04 §7.1), bootstrap per D2,
      relcache/syscache per D4
- [x] CREATE DATABASE (template copy), CREATE/DROP TABLE,
      ALTER TABLE ADD PRIMARY KEY, CREATE INDEX (B-tree build, btbuild)
- [x] Heap access method: insert/update/delete, HOT updates, pruning

## Phase 4 — Query processing

- [x] flex scanner subset (scan.l derived), reentrant
- [x] bison grammar subset (gram.y derived), pure parser, Zig node
      constructors in per-query arena
- [x] Parse analysis: name resolution, coercion graph, operator/function
      resolution from compiled-in tables + catalogs
- [x] Planner Phase 1: seq scan, index scan, nestloop/hash/merge join,
      sort, aggregate, limit, unique, ModifyTable; PG cost constants
- [x] Executor: node types for Phase 1 plans, interpreted expressions,
      EvalPlanQual for READ COMMITTED contention
- [x] Transactions: BEGIN/COMMIT/ROLLBACK, statement snapshots,
      HeapTupleSatisfiesMVCC, row locks, deadlock detection
- [x] COPY IN/OUT incl. FREEZE option acceptance; TRUNCATE (pgbench -i)
- [x] B-tree search/insert/delete/split (dedup read side; write-side
      dedup deferrable), unique enforcement

## Phase 5 — Vacuum and robustness

- [x] Minimal VACUUM (two-pass) + ANALYZE per D6; autovacuum-lite thread
      (2026-12-18: vacuum.zig lazy vacuum + freeze + index bulk delete,
      ANALYZE reservoir sample -> in-memory stats store read by planner,
      autovacuum.zig launcher/worker + ddl AutovacuumBinding; thread
      started from main after cluster open, joined on shutdown;
      covers the postgres database only)
- [x] FSM/VM forks; visibility map maintenance
      (2026-12-18: visibilitymap.zig PG layout 2 bits/page; set by
      vacuum, cleared by heap insert/update/delete in the same WAL
      record; redo VM byte offset fixed to PG layout)
- [x] kill -9 recovery test (verified 2026-12-18 live wire test); page/WAL byte-compatibility checks vs oracle
- [x] Regression suite grown to cover supported statement surface
      (01_basic … 06_psql_pgbench; 193 statements;
      COPY not covered by harness — pgbench -i acceptance covers it)

## Phase 6 — Acceptance

Verified 2026-12-18 against stock psql/pgbench 19.0 built from the
`postgres/` oracle tree, on the development machine:

- [x] `pgbench -i -s 1` completes (drop/create/COPY FREEZE/vacuum/PK
      steps; 100,000 account rows, ~8.5 s)
- [x] `pgbench` default TPC-B-like run completes with zero failed
      transactions, simple + extended + prepared protocols
      (~260 tps, 4 clients / 2 threads, scale factor 1)
- [x] psql session: DDL, DML, COPY, transactions, error cases,
      `\d <table>`, `\dt`
- [x] kill -9 + restart: WAL recovery, then pgbench/psql work again
      (replay is slow — see future work)
- [x] README: build/run instructions, scope statement, limitations

Acceptance fixes along the way: regclass/regproc/regtype/regnamespace
resolution, catalog helper functions (format_type, pg_get_userbyid,
pg_get_indexdef, …), OPERATOR(schema.op) + regex operators, COLLATE
clause, LEFT JOIN + UNION execution, bpchar padding buffer sizing in
COPY/INSERT, unique-check liveness for same-transaction updates,
B-tree metapage pd_lower (FPI hole stripping zeroed the metadata),
split/newroot redo payload alignment, join NULL-extension widths.

## Future work (known gaps)

- TOAST (rows currently capped at ~8 KB); numeric type (decimal
  literals are float8, avg(int) returns float8)
- RIGHT/FULL JOIN, outer join + aggregates, INTERSECT/EXCEPT,
  UPDATE/DELETE FROM/USING references in SET/RETURNING
- Column DEFAULT/CHECK, ADD/DROP COLUMN, expression/partial indexes,
  temporary/unlogged tables, savepoints, ON CONFLICT
- COPY binary and server-side file formats; EXPLAIN ANALYZE execution;
  DISCARD ALL; prepared-statement invalidation on DDL
- Non-C collations; PostgreSQL ARE regex extensions
- Autovacuum for databases other than postgres; persistent ANALYZE
  statistics (currently in-memory only)
- Vacuum: visibility-map skipping, parallelism, cost delay, tail
  truncation; catalog VACUUM coverage
- Faster crash-recovery WAL replay; explicit shutdown checkpoint
  (recovery currently covers clean shutdown too)
- First user table OID 16384 collides with
  INFORMATION_SCHEMA_NAMESPACE; ARRAY(subquery) is a text stand-in;
  pg_partition_ancestors is a scalar NULL stand-in
