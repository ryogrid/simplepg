# 07. Development Process

How simplepg is built: phase plan with exit criteria, oracle-based
verification against PostgreSQL 19.0, testing without CI, commit discipline,
TODO.md management, code layout, naming conventions, and flex/bison
integration with `build.zig`.

Fixed constraints from the requirements: implementation in Zig; parser with
flex + bison; x86-64 Linux only; development on the owner's machine
(WSL Ubuntu; zig 0.17.1 at `~/zig-x86_64-linux-0.17.1/zig`, flex 2.6.4,
bison 3.8.2); oracle PostgreSQL 19.0 as a git submodule at `postgres/`;
git + GitHub for code management; **no CI**; **no commit hooks**; progress
managed in `TODO.md`; commit and push every 1 task, or every 2–3 small
tasks; design documents first, with agent review.

> **Assumptions flagged.** (a) The repository is
> `/home/ryo/work/simplepg` on the owner's machine and has a GitHub remote
> the owner controls; this document does not name the remote URL.
> (b) "Agent review" means: before each commit/push (or at least each phase
> boundary), a reviewing agent that did not write the change reads the diff
> against the relevant design document and the oracle source, and its
> findings are addressed or explicitly deferred in TODO.md.
> (c) The final acceptance target is `pgbench -i` followed by a default
> pgbench run against simplepg, with psql usable interactively.

## 1. Principles

1. **Port, don't redesign.** Where PostgreSQL has a structure, algorithm, or
   file, simplepg has the corresponding structure, algorithm, or file,
   reduced to the supported scope. Deviations (multithreading instead of
   multiprocess, no TOAST, no replication) are documented in the design set
   with their rationale, not introduced silently in code.
2. **The oracle decides.** Any question of observable behavior — result
   rows, error messages, SQLSTATEs, page bytes, WAL record bytes, wire
   protocol bytes — is answered by running PostgreSQL 19.0 from the
   `postgres/` submodule, not by memory or documentation. If simplepg and
   the oracle disagree, simplepg is wrong until proven otherwise; intentional
   deviations are recorded in the design documents.
3. **Always runnable.** After every commit, the tree builds with
   `zig build` and the test suite (§5) passes. No commit leaves the server
   unstartable. Work-in-progress that cannot meet this bar stays uncommitted
   or on a short-lived branch merged only when green.
4. **Small steps, pushed often.** One TODO task (or 2–3 small ones) per
   commit+push. This substitutes for CI: the remote history is the backup
   and the review surface.

## 2. Repository layout

```
simplepg/
  LICENSE                 PostgreSQL license, derivative-work notice
  README.md
  TODO.md                 progress management (see §6)
  build.zig
  build.zig.zon           (no external Zig dependencies expected)
  design/                 this document set
  postgres/               git submodule: PostgreSQL 19.0 oracle (read-only)
  src/
    main.zig              entry point: postmaster / single-user / initdb modes
    backend/              mirrors PostgreSQL src/backend
      access/             heap, nbtree, transam (xact, clog, xlog)
      catalog/            catalog definitions, indexing, heap creation
      commands/           CREATE DATABASE, COPY, vacuum, ...
      executor/           execMain, nodeSeqscan, nodeIndexscan, ...
      nodes/              parse/plan node definitions, copy/equal/outfuncs subset
      optimizer/          planner (path, plan, prep)
      parser/             gram.y, scan.l, parse analysis
      postmaster/         postmaster, bgwriter, checkpointer threads
      storage/            buffer manager, smgr, freespace, lock manager
      tcop/               postgres.c main loop, wire protocol dispatch
      utils/              adt (types), error, init, misc (guc), mmgr (arenas)
    include/              shared type definitions mirroring src/include
    bin/                  initdb-equivalent tooling if separate binaries
  test/
    sql/                  regression-style SQL scripts
    expected/             expected outputs (oracle-generated, reviewed)
    scripts/              harness shell scripts
```

Layout rules:

- `src/backend/<dir>` mirrors PostgreSQL's `src/backend/<dir>`; a file
  ported from `src/backend/access/heap/heapam.c` lands at
  `src/backend/access/heap/heapam.zig`. This makes oracle diffing and
  "where is X ported?" questions trivial.
- Generated parser files (`gram.tab.c`, `scan.c`) are build artifacts, never
  committed. `gram.y` and `scan.l` are committed and are reduced ports of
  PostgreSQL's.
- The `postgres/` submodule is never modified. Local oracle builds happen
  inside it but build outputs are gitignored by PostgreSQL's own rules; do
  not commit anything under `postgres/`.
- No vendored third-party Zig packages in v1. If one becomes necessary, it
  is an owner decision recorded in TODO.md (license compatibility with the
  PostgreSQL license must be checked).

## 3. Naming conventions for ported code

Traceability beats Zig idiom where the two conflict:

- **Keep PostgreSQL names** for types, functions, and constants that
  correspond to oracle entities: `HeapTupleHeaderData`, `BufferDesc`,
  `heap_insert`, `btree_insert` (PG: `_bt_insert` — keep `_bt_insert` if
  Zig allows leading underscore identifiers in that position; otherwise
  `bt_insert` with a comment naming the original). Struct field names keep
  PG spelling (`t_xmin`, `pd_lsn`, `blkno`) even though Zig style prefers
  camelCase; this makes struct-layout comparison against `postgres/` headers
  mechanical.
- **Zig-native names** for genuinely new code (thread management replacing
  process management, arena wrappers): idiomatic snake_case functions,
  CamelCase types, no PG disguise.
- Every ported file starts with a header comment: original PostgreSQL path,
  version (19.0), and a one-line statement of what was omitted or changed
  (e.g. "TOAST paths removed; see design/06 §9"). Every ported function
  whose behavior intentionally deviates carries a `// DEVIATION:` comment
  citing the design document section.
- Error messages and SQLSTATEs are copied verbatim from the oracle,
  including `errhint`/`errdetail` text where implemented. Message text is
  part of the observable surface psql users see.
- Constants that define on-disk format (`BLCKSZ = 8192`, `MAXALIGN = 8`,
  `XLogRecord` layout, page header offsets) are defined once in
  `src/include/` mirrors and static-asserted (`comptime` checks on struct
  sizes/offsets) against the oracle values.

## 4. flex/bison integration with build.zig

The parser is PostgreSQL's approach: flex scanner (`scan.l`) + bison grammar
(`gram.y`), both reduced to the supported statement set, generating C code
that is compiled and linked into the Zig binary.

Build flow in `build.zig`:

1. Run `bison -d -o gram.tab.c src/backend/parser/gram.y` and
   `flex -o scan.c src/backend/parser/scan.l` as build steps
   (`std.Build.Step.Run`), with outputs in the build cache directory.
   flex/bison are build-time tools on the owner's machine (2.6.4 / 3.8.2);
   `build.zig` should fail with a clear message if they are absent.
2. Compile the generated C with `addCSourceFiles`, linking libc
   (`linkLibC`). Generated C is compiled with the same optimization mode as
   the Zig code; warnings from generated code are suppressed locally
   (`-Wno-unused-function` etc. as needed) rather than by editing generated
   output.
3. **Interface between C parser and Zig:** the grammar actions build parse
   tree nodes. Two options:
   - (a) Nodes are C structs defined in a shared header, allocated by C,
     then walked and converted to Zig node types after parsing. Simple,
     but duplicates node definitions.
   - (b) Grammar actions call `extern` Zig functions (exported with C ABI)
     that allocate Zig nodes and return opaque pointers (`*anyopaque` in C
     terms, `void*`). Node definitions live only in Zig; the grammar sees
     only opaque handles and a small set of constructor functions
     (`makeSelectStmt(...)`, `makeAExpr(...)`, … mirroring PG's `makeNode`
     patterns).
   Proposal: **(b)**. It keeps one node definition, lets Zig own memory
   (per-query arena, freed wholesale after execution — the analog of PG's
   `MessageContext`/`QueryContext` memory contexts), and confines C to
   scanning/parsing mechanics. The scanner likewise returns tokens with
   semantic values that are either scalars or pointers into the query arena
   (identifier/string literals copied by a Zig callback).
4. Reentrancy: PostgreSQL's scanner/parser are not reentrant in the
   multithreaded sense (they rely on process isolation). simplepg is
   multithreaded, so use flex's reentrant scanner (`%option reentrant`,
   `yyscan_t`) and bison's pure parser (`%define api.pure full`,
   `%lex-param`/`%parse-param`) from the start. Per-connection parser state
   lives in the connection's thread-local/session struct. This is a
   deliberate, documented deviation from the oracle's build configuration,
   invisible in observable behavior.
5. `yyerror` and scanner errors are routed into simplepg's error mechanism
   (SQLSTATE 42601 syntax error, with cursor position for the wire
   protocol's `P` field), matching PG message formats
   (`syntax error at or near "..."`).

Zig version note: zig 0.17.1 is a development-series version; `build.zig`
APIs may shift. Pin the exact zig version in README/TODO and treat upgrades
as explicit tasks with a full test run, not drive-by changes.

## 5. Testing strategy (no CI)

No CI means the local test discipline carries the whole quality burden.
Three layers, all runnable via one command (`zig build test` plus
`test/scripts/run-all.sh` or a single `zig build check` step — decide in
Phase 0 and document in README):

### 5.1 Unit tests

Zig `test` blocks colocated with code for pure components: varlena header
encode/decode, tuple formation/deforming round-trips, B-tree page split
logic on synthetic pages, WAL record encode/decode, type input/output
round-trips, datetime conversion. Fast, no server needed.

### 5.2 Regression-style SQL tests

Modeled on PostgreSQL's `pg_regress`: each test is `test/sql/<name>.sql`
plus `test/expected/<name>.out`. The harness starts a fresh simplepg
instance on a scratch data directory and a private port/socket, runs the
script through the real `psql` client (from the oracle build, so client
behavior is not a variable), captures output, and diffs against expected.

- Expected outputs are **generated from the oracle** (same script against
  PostgreSQL 19.0 with matching configuration: `--locale=C`, UTF8, UTC
  timezone, `extra_float_digits` default), then reviewed by a human/agent
  before committing. A diff between simplepg output and oracle output is a
  bug or a documented deviation — never silently "updated expected output"
  without identifying which.
- Scripts cover: type I/O and operators, DDL subset, INSERT/UPDATE/DELETE
  with index scans, transactions (BEGIN/ROLLBACK visibility, READ COMMITTED
  statement-level snapshots with two concurrent sessions), COPY in/out,
  error cases (SQLSTATE + message), and the exact pgbench DDL/DML.
- Concurrency tests use multiple psql sessions driven by the harness with
  deterministic interleaving (lock-step via advisory coordination or simply
  sequential statements from two sessions), not timing races.

### 5.3 Acceptance: pgbench

The phase-ending acceptance test, and the project's definition of done for
v1:

```
pgbench -i -s 1 -h <socket> -p <port> <db>     # initialization incl. COPY load
pgbench -c 4 -j 2 -T 30 -h <socket> -p <port> <db>   # default TPC-B-like script
```

Success = init completes (tables, primary-key indexes, COPY load, vacuum
analyze if in scope), the run completes with no errors, tps reported, and
post-run consistency checks pass (e.g. sum of branch/teller/account balances
unchanged in aggregate, history row count equals committed transactions).
Also run `pgbench -M prepared` once per phase gate to exercise the extended
query protocol. Absolute tps is recorded in TODO.md for trend visibility but
is not a gate; correctness is.

### 5.4 Byte-compatibility checks

Page and WAL format compatibility is verified directly, not assumed:

- **Page layout:** create the same table with the same rows in oracle and
  simplepg (same locale/encoding, no TOAST-triggering values), then compare
  heap page bytes (via `pageinspect` on the oracle side if available, or
  raw file reads) modulo fields that legitimately differ (LSNs, xids,
  checksums if enabled, hint bits). The check script masks those fields
  explicitly and diffs the rest: page header, item pointers, tuple headers,
  null bitmaps, attribute bytes including alignment padding and bpchar
  padding. Index pages likewise for B-tree structure (metapage, root/leaf
  layout, item order) — exact split-point equality is expected only if the
  insert order and fillfactor match; differences are investigated, not
  waved through.
- **WAL records:** run the same single transaction on both, dump with
  `pg_waldump` (oracle) and simplepg's equivalent dump tool (a minimal
  waldump is itself a TODO task — it doubles as the WAL reader test), and
  compare record types, resource managers, block references, and payload
  structure. LSNs and timestamps will differ; record *structure* must not.
- **Crash recovery:** kill -9 the server mid-workload, restart, verify
  committed transactions survive and uncommitted ones vanish, and the
  database passes the regression suite afterwards. This is the real test
  of WAL/checkpointer correctness and is a phase gate (§6, Phase 5+).

These checks run locally on demand and at phase gates; they are too
environment-sensitive (oracle build present, file paths) to be part of the
per-commit suite, but the per-commit suite must always pass.

## 6. Phases

Each phase ends with: test suite green, agent review of the phase diff,
TODO.md updated, commit+push. Phases are sequential; within a phase, tasks
are TODO.md items committed individually per §7.

**Phase 0 — Scaffolding.**
Repo init, LICENSE (PostgreSQL license + derivative notice), README,
TODO.md with full task breakdown, `postgres/` submodule pinned at 19.0,
oracle built locally, `build.zig` skeleton (flex/bison steps wired with a
trivial grammar), design document set committed.
*Exit:* `zig build` produces a binary that prints version; oracle psql/
pgbench binaries run; design set reviewed.

**Phase 1 — Storage foundations.**
Page format, buffer manager (shared, multithreaded, LWLocks → Zig mutex/
rwlock equivalents), smgr (regular files, segment naming as PG), free space
map minimal, heap tuple formation/deforming, heap insert/scan/delete/update
without indexes or transactions (single-threaded test harness).
*Exit:* unit tests + page byte-compatibility check for a hand-built table
pass against the oracle.

**Phase 2 — Transactions and WAL.**
XID assignment, clog (pg_xact), snapshot (READ COMMITTED statement
snapshots), tuple visibility, row locks for UPDATE/DELETE, WAL writing
(XLogInsert path, record format), checkpoint (minimal checkpointer thread),
bgwriter (minimal), crash recovery (redo from checkpoint).
*Exit:* kill -9 recovery test passes; WAL structure comparison vs oracle
for INSERT/UPDATE/DELETE/COMMIT records passes.

**Phase 3 — Catalogs and DDL.**
System catalogs (pg_class, pg_attribute, pg_type, pg_proc, pg_operator,
pg_cast, pg_index, pg_database, …) seeded for the supported subset;
initdb-equivalent bootstrap; CREATE DATABASE; CREATE/DROP TABLE; primary
keys and CREATE INDEX (B-tree build); name resolution.
*Exit:* fresh cluster initializes; pgbench DDL statements execute; psql
connects and `\d pgbench_accounts` output matches oracle modulo documented
deviations.

**Phase 4 — Parser, planner, executor.**
flex/bison grammar for the supported statements; parse analysis (name/type
resolution, cast insertion); planner per `04-query-processing.md`
section 5.2 Phase 1 (seq/index scan, nestloop/hash/merge join, sort,
aggregate, limit; cost model minimal but PG-shaped); executor nodes for
SELECT/INSERT/UPDATE/DELETE; type system per design/06; COPY in/out.
*Exit:* regression suite covering the pgbench transaction script passes
single-session; EXPLAIN output shape resembles PG (exact costs not gated).

**Phase 5 — Wire protocol and concurrency.**
Postmaster thread accepting connections, per-connection backend threads,
simple + extended query protocol, authentication (trust at minimum;
md5/scram only if required — flagged), GUC handling for the parameters
psql/pgbench set, cancellation, concurrent READ COMMITTED behavior
(row-lock waits, EvalPlanQual-equivalent recheck for UPDATE/DELETE).
*Exit:* psql interactive use works; two-session concurrency regression
tests pass; `pgbench -i -s 1` completes against simplepg.

**Phase 6 — Acceptance and hardening.**
Full pgbench acceptance (§5.3) including `-M prepared`; crash recovery
under pgbench load; byte-compatibility suite (§5.4) green; error-message
audit against oracle for common failures; README documents scope,
deviations, and how to build/run/test.
*Exit:* acceptance criteria met and recorded in TODO.md with the exact
commands and results; agent review of the whole tree against the design
set; final push.

Post-v1 candidates (not committed scope): numeric type, more DDL,
parallel query, additional authentication, TOAST. (Hash join/aggregate
are v1 per 04 section 5.2.) Each
requires a design update and owner approval before entering TODO.md as
active work.

## 7. Commit discipline and TODO.md management

- **TODO.md is the single progress ledger.** Structure: phase sections,
  checkbox tasks (`- [ ]` / `- [x]`), each task small enough for one commit
  (or explicitly marked small enough to batch 2–3). Completed tasks get the
  commit hash appended. Blocked tasks state the blocker. Design decisions
  made during implementation that deviate from the design set are recorded
  in TODO.md and folded back into the design documents at phase gates.
- **Commit granularity:** 1 task = 1 commit normally; 2–3 trivially small
  tasks may share a commit. Commit messages: imperative summary line naming
  the subsystem (`access/heap: port heap_insert`), body noting oracle files
  ported and deviations. No commit hooks are configured (per requirements);
  message quality is maintained by discipline and agent review.
- **Push after every commit** (or every batch). Never force-push shared
  history without owner instruction.
- **Agent review:** before push at phase gates, and for any commit touching
  on-disk format, WAL, visibility, or locking, a reviewing agent checks the
  diff against the oracle source and design docs. Findings are fixed in a
  follow-up commit or recorded as TODO items with rationale. Review does
  not block small, mechanical commits within a phase, but the phase gate
  review covers them retroactively.
- **Working tree hygiene:** generated files (parser C output, oracle build
  artifacts, test data directories, core dumps) are gitignored. The
  `postgres/` submodule pointer changes only by explicit task (it is pinned
  at 19.0; there should be no reason to move it in v1).
- **Machine use:** development and tests run on the owner's machine
  (WSL Ubuntu). Long builds/tests are run there rather than assumed; disk
  space and existing uncommitted work on that machine are respected —
  check `git status` in the repo before starting a session, never discard
  uncommitted changes that are not ours.

## 8. Oracle usage summary

- Build PostgreSQL 19.0 from `postgres/` once (Phase 0); keep its `psql`,
  `pgbench`, `pg_waldump`, and server binaries as the reference toolchain.
  Client tools used against simplepg are always the oracle's, proving wire
  compatibility rather than assuming it.
- Behavioral questions: run it on the oracle. Source questions: read
  `postgres/src/...`. Format questions: `postgres/src/include/...` headers
  plus page/WAL dumps from a live oracle cluster.
- `gdb` against the oracle server is explicitly permitted for understanding
  behavior (e.g. breakpointing `heap_insert` during a pgbench insert to see
  exact call paths). Findings that influence design are noted in the
  relevant design document or TODO.md.
- Oracle cluster configuration for comparisons: UTF8 encoding, `--locale=C`
  (or C.UTF-8), `timezone=UTC`, checksums setting matched to simplepg's
  choice (decide in storage design; affects page byte comparisons).

## Open questions

1. **DDL/VACUUM scope.** Phase 3/5 assume CREATE/DROP TABLE, CREATE INDEX,
   and vacuum-analyze (at least as accepted statements) because
   `pgbench -i` needs them, although the statement list names only
   CREATE DATABASE. Confirm scope and whether VACUUM is real or no-op in v1.
2. **Authentication.** Trust-only acceptable for v1, or is
   password/scram-sha-256 required for psql/pgbench compatibility claims?
3. **Data checksums.** Enable PG-style page checksums (affects byte
   comparisons and bgwriter/checkpointer work) or omit in v1?
4. **Repository remote and visibility.** GitHub remote URL, public/private,
   and whether the `postgres/` submodule points at the official
   postgresql/postgresql repository at the REL_19_0 tag/commit.
5. **Parser node interface.** Option (b) (Zig-owned nodes, opaque handles
   in grammar) proposed; confirm, or prefer C-struct nodes (option a) for
   closer gram.y porting.
6. **Grammar reduction strategy.** Delete unsupported productions from
   gram.y (smaller grammar, syntax errors for unsupported SQL) vs keep
   grammar and reject at parse analysis (better error messages, larger
   port). Affects Phase 4 size significantly.
7. **Test harness command.** Single `zig build check` vs shell scripts
   under `test/scripts/`; and whether regression expected-output files are
   oracle-generated-then-reviewed (proposed) or hand-written.
8. **Agent review cadence.** Phase gates + format/locking commits
   (proposed), or review every commit? The latter slows the 1-task-1-commit
   rhythm.
9. **initdb.** Separate binary (PG-shaped) or a mode of the main binary
   (`simplepg initdb`)? Affects Phase 3 packaging and README instructions.
10. **Performance expectations.** Is there a tps floor for pgbench
    acceptance (e.g. within some factor of the oracle on the same machine),
    or is correctness-only acceptance sufficient for v1?
