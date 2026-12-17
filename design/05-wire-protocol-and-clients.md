# 05 — Wire Protocol and Clients (psql, pgbench)

Status: design draft. Scope decisions marked **Assumption** are proposals by
the design author, not owner decisions; unresolved items are collected
under "Open questions" at the end.

Reference oracle: PostgreSQL 19.0, vendored as a git submodule at
`postgres/`. Protocol specification: `doc/src/sgml/protocol.sgml` in that
tree (also published as "Frontend/Backend Protocol"). Server implementation
reference: `src/backend/tcop/postgres.c`, `src/backend/libpq/pqcomm.c`,
`src/backend/libpq/auth.c`, `src/backend/commands/copyfrom.c` /
`copyto.c`. Client references: `src/bin/psql/`, `src/bin/pgbench/pgbench.c`,
and libpq `src/interfaces/libpq/fe-protocol3.c` (protocol version 3).

Goal: unmodified `psql` and `pgbench` binaries (from the oracle build or a
system install) work against simplepg. No other client is a requirement,
but following the protocol faithfully means libpq-based clients generally
work too.

## 1. Connection lifecycle

Transport: TCP (default port: PostgreSQL's 5432 would collide with a real
PostgreSQL on the same machine; **Assumption:** default port is
configurable and defaults to something else, e.g. 5433 — owner decision,
Q1) and Unix-domain socket in a configurable directory (psql/pgbench
default to the socket when no host is given; the socket directory default
must match what the clients are told via `-h`/`PGHOST`, so this is a
deployment choice, but supporting both transports is assumed). No TLS
initially: an `SSLRequest` gets the single-byte `N` reply and the
connection continues in cleartext, exactly as a PostgreSQL server without
SSL configured behaves. `GSSENCRequest` likewise gets `N`.
(**Assumption:** TLS out of scope; flag if `sslmode=require` clients must
work — Q2.)

Startup sequence per connection (one worker thread per connection in the
threaded model; the postmaster-equivalent accept loop hands the socket to
a new thread, mirroring PostgreSQL's fork-per-connection):

1. Read startup packet: protocol version. PostgreSQL 19 speaks protocol
   3.2 (introduced in PG 18): libpq/psql/pgbench from PG 18+ request 3.2
   and may send `_pq_`-prefixed protocol-extension parameters; a server
   supporting only 3.0 must reply `NegotiateProtocolVersion` listing the
   rejected options, after which the client continues at 3.0 (this also
   affects `BackendKeyData`/`CancelRequest`: pre-3.2 the secret key is
   exactly 4 bytes; 3.2 allows longer keys). Implementing 3.0 +
   `NegotiateProtocolVersion` is sufficient for PG 19 clients; claiming
   3.2 requires the long cancel key. Also handle the special codes
   `CancelRequest` 80877102, `SSLRequest` 80877103, `GSSENCRequest`
   80877104 before/instead of startup. (Verified against REL_19_0
   `protocol.sgml` during design review.)
2. Parse parameters: `user` (required), `database` (default: same as
   user), `application_name`, `client_encoding`, `DateStyle`, `TimeZone`,
   `standard_conforming_strings`, `options` (`-c name=value` startup
   options — psql and pgbench can both send these; support `-c` for the
   GUCs we implement, error or ignore unknown ones as PostgreSQL does:
   unknown `-c` parameter is an error in PostgreSQL unless in the
   `custom_variable_classes` style with a dot; match that).
3. Look up role in `pg_authid` and database in `pg_database`; errors must
   match PostgreSQL's: `FATAL: database "x" does not exist` (3D000),
   `FATAL: role "x" does not exist` (28000) — note PostgreSQL checks
   authentication before revealing some of these depending on `pg_hba`
   configuration; with trust auth (§2) the order is: auth succeeds
   trivially, then role/database existence is checked. psql displays these
   messages verbatim, and scripts grep for them.
4. Authenticate (§2).
5. Send `ParameterStatus` for the parameters libpq tracks:
   `server_version`, `server_encoding`, `client_encoding`,
   `application_name`, `default_transaction_read_only`, `in_hot_standby`
   (always `off` — no replication), `is_superuser`, `session_authorization`,
   `DateStyle`, `IntervalStyle`, `TimeZone`, `integer_datetimes` (`on`),
   `standard_conforming_strings` (`on`). `server_version` value is a
   deliberate choice: reporting `19.0` (or `19.0 (simplepg)`) makes psql
   enable version-dependent meta-command queries that assume a full
   PG19 catalog; reporting something lower changes psql's catalog queries
   to older forms. **Recommendation:** report `19.0` and make the catalogs
   satisfy psql 19's queries (see §8); but flag as owner decision (Q3),
   since claiming to be PostgreSQL 19.0 has support/identity implications.
   `server_version_num` is not sent at startup; psql obtains it via
   `SHOW server_version_num` in some paths — implement `SHOW` for the
   parameters we support (§7).
6. Send `BackendKeyData` (process ID + secret key) — in the threaded model
   the "PID" is a synthetic backend ID unique among live connections, and
   the secret is a random 32-bit (PG 18+ uses a longer cancel key;
   protocol-wise `BackendKeyData` carries a variable-length key in newer
   protocol negotiation — **Assumption:** implement the classic 4-byte PID
   + 4-byte key; libpq accepts it from any server). Used by cancel
   requests (§5).
7. Send `ReadyForQuery` with transaction status `I` (idle).

Message framing: 1-byte type + 4-byte big-endian length (including itself)
for all post-startup messages, both directions, exactly as PostgreSQL.
Maximum message size: PostgreSQL caps frontend messages (1 GB,
`PQ_LARGE_MESSAGE_LIMIT`); apply a similar cap and treat violations as
fatal protocol errors.

## 2. Authentication

**Assumption / recommendation:** trust authentication only — the server
immediately sends `AuthenticationOk` without a password exchange,
regardless of user (role must still exist in `pg_authid`, §1 step 3).
Rationale: owner scope has no user/permission management requirement
beyond what psql/pgbench need; pgbench and psql both work with trust;
password auth (cleartext/MD5/SCRAM-SHA-256) is a large amount of
security-critical code (`auth.c`, SCRAM in `src/common/scram-common.c`)
with no stated requirement. Consequences to accept explicitly: anyone who
can reach the socket/port can connect as any existing role including the
superuser; the server must therefore bind conservatively by default
(localhost + Unix socket) and document this. If the owner wants even
minimal password support, cleartext password against a stored plaintext/
hashed value is the cheap increment; SCRAM is the PostgreSQL-default
increment. Owner decision (Q4). There is no `pg_hba.conf` equivalent under
pure trust; a listen-address/port config replaces it.

## 3. Simple query protocol

`Query` ('Q') message containing one or more semicolon-separated
statements. This is what psql uses for almost everything (psql sends each
entered command, including multi-statement input, as a simple query) and
what pgbench uses by default (`--protocol=simple` is pgbench's default;
its TPC-B-like script statements are sent one per `Query` message via
`PQsendQuery`).

Semantics to match PostgreSQL exactly:

- Statements execute sequentially; each produces its own result sequence
  (`RowDescription` + `DataRow`* + `CommandComplete` for row-returning
  statements; just `CommandComplete` otherwise), followed by a single
  `ReadyForQuery` at the end.
- Implicit transaction: if not in an explicit `BEGIN` block, the whole
  `Query` string is one implicit transaction — if the third statement
  errors, the first two are rolled back too. Inside an explicit block,
  an error aborts the transaction (status `E` in `ReadyForQuery`) and
  subsequent statements get `ERROR: current transaction is aborted,
  commands ignored until end of transaction block` (25P02) until
  `ROLLBACK`/`COMMIT` (which then reports tag `ROLLBACK`).
- Empty query string / only comments: `EmptyQueryResponse` then
  `ReadyForQuery`. psql sends these.
- Command tags: `SELECT n`, `INSERT 0 n` (the `0` is the legacy OID
  field, always 0), `UPDATE n`, `DELETE n`, `COPY n`, `BEGIN`, `COMMIT`,
  `ROLLBACK`, `CREATE DATABASE`, `CREATE TABLE`, `ALTER TABLE`,
  `DROP TABLE`, `VACUUM`, `SET`, `SHOW` (returns one row), etc. pgbench
  checks command tags/status of its statements; psql prints tags.
- Row description: field name, table OID, column attribute number, type
  OID, type length, type modifier, format code (0 = text in simple
  protocol). psql uses table OID + attnum for some display features;
  expressions report table OID 0 / attnum 0, as PostgreSQL does.
- All values in text format, via each type's output function; NULL is
  length -1. Text encoding UTF-8 (**Assumption**, see design/04 Q3);
  `client_encoding` other than UTF8/SQL_ASCII: either error at startup
  (PostgreSQL would convert) or accept and ignore — Q5.

## 4. Extended query protocol

Messages: `Parse` ('P'), `Bind` ('B'), `Describe` ('D', statement or
portal), `Execute` ('E'), `Sync` ('S'), `Flush` ('H'), `Close` ('C').
Who needs it:

- pgbench `--protocol=extended` (Parse/Bind/Describe/Execute per
  statement, unnamed statement/portal) and `--protocol=prepared`
  (named statements prepared once per client, then Bind/Execute).
  Owner requirement says pgbench must work; whether all three protocols
  or only the default simple protocol are required is Q6 —
  **recommendation:** implement the full extended protocol; it is also
  what most libpq applications use, and the incremental work over simple
  query is bounded (statement/portal registries per connection).
- psql uses extended protocol for `\bind` (psql 16+) and for some
  internal queries with parameters; ordinary interactive SQL is simple
  protocol. Not implementing extended would break `\bind` only.

Semantics to match:

- `Parse`: statement name (empty = unnamed, replaced by next unnamed
  Parse), SQL text (single statement only — multiple statements are an
  error, unlike simple query), parameter type OIDs (0 = infer). Reply
  `ParseComplete`. Parse does parse analysis (types of parameters are
  resolved) but, in PostgreSQL, not planning. Errors at Parse time leave
  the connection usable after `Sync` (see error recovery below).
- `Bind`: portal name, statement name, parameter format codes (text/
  binary per parameter), parameter values, result format codes (per
  column or single-for-all). Reply `BindComplete`. Binary parameter
  decoding and binary result encoding require per-type send/receive
  functions for the supported types (§6); pgbench extended/prepared
  modes send parameters as text by default (libpq `PQexecParams` style
  with format 0), so binary support is for general libpq clients.
  **Assumption:** implement binary send/receive for the minimal type set;
  it is mechanical (fixed-width big-endian integers, length-prefixed
  strings, float bit patterns, timestamp as int64 microseconds since
  2000-01-01).
- `Describe` statement: `ParameterDescription` (parameter type OIDs) +
  `RowDescription` (or `NoData`). Describe portal: `RowDescription` or
  `NoData`. psql `\bind` + execute relies on this; pgbench extended mode
  issues Describe to learn result columns.
- `Execute`: portal, max rows (0 = unlimited). Partial execution with
  `PortalSuspended` when the row limit is hit mid-result; subsequent
  `Execute` resumes. **Assumption:** implement row-limit suspension
  (needed by libpq `PQsetSingleRowMode`-adjacent flows and cursors);
  pgbench does not use it. Cursors (`DECLARE`/`FETCH`) are out of scope
  as statements, but portal suspension is protocol-level and cheap once
  the executor is pull-based.
- `Sync`: end of extended-protocol cycle; server sends `ReadyForQuery`.
  Error recovery: after an error in any extended message, the server
  skips messages until `Sync`, then sends `ReadyForQuery` with the
  appropriate transaction status. This discard-until-Sync behavior is
  essential for libpq/pgbench to recover.
- `Flush`: flush output buffer without `ReadyForQuery`.
- `Close` statement/portal: reply `CloseComplete`; closing a nonexistent
  name is not an error.
- Prepared statement invalidation: if DDL changes a table a prepared
  statement references, PostgreSQL replans or errors with
  `cached plan must not change result type` (0A000) in the worst case.
  With replan-per-Execute (design/04 §5.4 assumption), this reduces to:
  re-analyze/replan at each Execute against current catalogs; if the
  result row description changed since Describe, libpq clients may be
  surprised but pgbench will not be. Document the divergence.

## 5. Cancel requests and connection termination

`CancelRequest` arrives on a *new* connection: length 16, code 80877102,
target backend PID + secret key. In the threaded model: look up the
target worker thread by synthetic PID, verify the secret, set its
"cancel pending" flag; the worker checks the flag at executor node
boundaries and lock waits (PostgreSQL checks `QueryCancelPending` in
`CHECK_FOR_INTERRUPTS`), then aborts the current statement with
`ERROR: canceling statement due to user request` (57014), rolling back
the current (sub)transaction per normal error rules. The cancel
connection itself is closed without reply, as in PostgreSQL. psql's
Ctrl-C sends exactly this; pgbench does not cancel.

`Terminate` ('X') message or socket EOF: roll back any open transaction,
release locks, end the worker thread. A panic in a backend thread is
**not** containable per-connection: per `01-architecture.md` section 2
and `02-storage-and-wal.md` section 8, a PostgreSQL-`PANIC`-equivalent
condition stops the whole process and recovery happens from WAL on next
start, because shared structures may already be inconsistent. Ordinary
errors (including `FATAL`-equivalents) end only the session. Protocol-
wise, a process abort drops all connections; clients see a closed
socket with no `ErrorResponse`, as with a PostgreSQL server crash.

## 6. Types on the wire

Type OIDs are PostgreSQL's, since clients hardcode them (libpq exposes
them, psql formats by them, pgbench checks result types loosely). For the
proposed minimal type set (design/04 §7.3):

| Type | OID | Text format | Binary format |
|---|---|---|---|
| boolean | 16 | `t`/`f` | 1 byte 0/1 |
| int8 | 20 | decimal | 8-byte BE |
| int2 | 21 | decimal | 2-byte BE |
| int4 | 23 | decimal | 4-byte BE |
| text | 25 | raw | raw bytes |
| float4 | 700 | shortest round-trip decimal | 4-byte IEEE BE |
| float8 | 701 | shortest round-trip decimal | 8-byte IEEE BE |
| bpchar | 1042 | raw, trailing spaces trimmed on output per type semantics | raw bytes |
| varchar | 1043 | raw | raw bytes |
| numeric | 1700 | decimal | base-10000 digit groups (PostgreSQL `numeric_send` format) — **deferred in v1** per 06 §3; listed for completeness |
| timestamp | 1114 | `YYYY-MM-DD HH:MM:SS[.ffffff]` | int64 µs since 2000-01-01 00:00:00 |
| date | 1082 | `YYYY-MM-DD` | int32 days since 2000-01-01 — **deferred in v1** per 06 §3 |
| unknown | 705 | raw | raw |

Array types, composite types, `oid` (26) as a user-visible type: `oid`
appears in catalogs (`pg_class.oid` etc.) and psql reads it, so OID 26
must at least be describable and output-formattable even if users cannot
create `oid` columns. Similarly `name` (19), `char` (18), `aclitem`
(1033), `regtype`/`regproc` (2206/24) appear in catalog columns psql
selects; their output functions are needed for `\d`-family queries even
though the types are not user-creatable. This is a real, if small, tail:
enumerate by running psql meta-commands against the oracle with
`echo_hidden` and collecting every type OID in the row descriptions.

`DateStyle`/`IntervalStyle`/`TimeZone` GUCs affect timestamp text output;
with only `timestamp without time zone` in scope, `TimeZone` is inert and
`DateStyle` can be accepted-but-fixed to `ISO, MDY` (**Assumption**;
psql sets DateStyle from its own configuration in some locales — if the
server errors on `SET DateStyle`, psql startup still succeeds but prints
an error; better to accept the SET and honor at least ISO format).

## 7. Errors, notices, and session state messages

`ErrorResponse` ('E') and `NoticeResponse` ('N') with fields: severity
(`S` localized, `V` non-localized — send both, same value), SQLSTATE
(`C`), message (`M`), detail (`D`), hint (`H`), position (`P`, character
position in the query string), internal position/query (`p`/`q`, only if
we generate internal queries — we do not), context (`W`), schema/table/
column/constraint names (`s`/`t`/`c`/`n`) where applicable — psql prints
several of these and unique-violation errors from pgbench (duplicate PK
on re-init without drop) are diagnosed via constraint name. File/line/
function fields (`F`/`L`/`R`): PostgreSQL sends them; clients ignore
them; **Assumption:** omit or fill with our source location — omitting is
protocol-legal.

SQLSTATEs must match PostgreSQL for the errors clients branch on:
42601 syntax error, 42P01 undefined table, 42703 undefined column,
23505 unique violation, 23502 not-null violation, 25P02 aborted
transaction, 57014 query canceled, 3D000 invalid catalog name,
28000 invalid authorization, 53300 too many connections (connection
limit in threaded model: cap worker threads, reply FATAL 53300 beyond
it), 22012 division by zero, 22003 numeric out of range, 22P02 invalid
text representation (bad integer input — pgbench/psql surface this).

`ParameterStatus` ('S') is sent at startup (§1) and whenever a tracked
parameter changes via `SET` (libpq updates its view; psql's prompt and
`\encoding` depend on it). `SET`/`SHOW`/`RESET` statements: support the
GUCs we implement (`client_encoding`, `DateStyle`, `TimeZone`,
`application_name`, `search_path`, `standard_conforming_strings`,
`default_transaction_isolation`, `work_mem`, `statement_timeout`?,
`extra_float_digits`?) and error `unrecognized configuration parameter`
(42704) for others, as PostgreSQL does — except that psql at startup
issues `SET` for a few parameters based on its variables and tolerates
errors poorly in scripts with `ON_ERROR_STOP`. Enumerate psql's startup
queries (it runs e.g. `SELECT pg_catalog.set_config('search_path', '',
false)` in some meta-commands, and queries `pg_settings` for `\dconfig`
in psql 19) and support what they touch. `pg_settings` view: **Assumption:**
provide a minimal `pg_settings` relation (name, setting, unit, category,
short_desc, context, vartype, source, min_val, max_val, enumvals,
boot_val, reset_val, sourcefile, sourceline, pending_restart) populated
for implemented GUCs, since psql and many tools query it; or accept that
`\dconfig` fails. Q7.

`NotificationResponse` ('A', LISTEN/NOTIFY): out of scope; no `LISTEN`
statement support. `NoticeResponse` is used for e.g. `DROP TABLE IF
EXISTS` on a missing table (`NOTICE: table "x" does not exist, skipping`)
— pgbench `-i` re-init triggers exactly this and its output is compared
by users; implement notices for the IF EXISTS / IF NOT EXISTS paths we
support.

## 8. COPY protocol

`COPY t FROM STDIN` (simple or extended protocol): server replies
`CopyInResponse` ('G') with overall format (0 text / 1 binary) and
per-column format codes; client sends `CopyData` ('d') chunks and
`CopyDone` ('c') or `CopyFail` ('f'); server then sends
`CommandComplete` with tag `COPY n` and `ReadyForQuery` (simple) or
waits for `Sync` (extended). `COPY t TO STDOUT`: `CopyOutResponse`
('H'), `CopyData` rows, `CopyDone`, `CommandComplete`.

pgbench `-i` fills branches, tellers, and accounts via
`COPY <table> FROM STDIN WITH (FREEZE ON)` in text format (tab-separated,
`\N` for NULL — branch/teller `filler` is NULL, accounts `filler` is the
empty string, blank-padded by the `bpchar` type). Before each COPY it
runs, via extended protocol,
`SELECT relkind FROM pg_catalog.pg_class WHERE oid=$1::pg_catalog.regclass`
to decide on `FREEZE`, so `regclass` input and `pg_class.relkind` must
work even in simple-protocol-only deployments. Data generation is wrapped
in `begin` … `truncate table` (all four tables) … COPYs … `commit`. Data volume at scale factor 1 is 100,000 rows; the
server must stream `CopyData` without buffering the whole input, parse
rows incrementally (a row may span `CopyData` chunks; a chunk may contain
many rows), and apply the same type input functions and constraint checks
as INSERT. Error mid-COPY: abort, roll back the COPY's effects (the whole
implicit transaction), report the error with line context
(`CONTEXT: COPY pgbench_accounts, line 12345`) as PostgreSQL does, and
discard further CopyData until CopyDone/CopyFail before resuming normal
protocol — libpq handles this state machine on the client side, but the
server must not misinterpret trailing CopyData as new messages.

psql `\copy` uses the same protocol; `\copy ... to/from file` is
client-side file handling, so it works if COPY TO STDOUT/FROM STDIN work.

Binary COPY format (header `PGCOPY\n\377\r\n\0`, per-row field counts):
**Assumption:** Phase 2 unless Q4 in design/04 decides otherwise;
pgbench does not use it.

## 9. psql meta-commands and catalog surface

Meta-commands are client-side; the server only sees the SQL psql
generates. The requirement "psql must work" is interpreted as: connect,
run SQL, and common meta-commands produce correct output. What they need:

| Meta-command | Server surface needed |
|---|---|
| `\d table` | Queries over `pg_class`, `pg_attribute`, `pg_type`, `pg_index`, `pg_constraint`, `pg_namespace`, `pg_am`, `pg_description`, `pg_depend`, plus functions `format_type(oid, typmod)`, `pg_get_expr`, `pg_get_constraintdef`, `pg_get_indexdef`, `obj_description`, `col_description`, `pg_get_userbyid`, `pg_table_is_visible`, `pg_type_is_visible`, and `oid`/`regtype` output. This is the single largest catalog/function surface. |
| `\dt`, `\di`, `\ds`, `\dv` | `pg_class` + `pg_namespace` + `pg_table_is_visible`, `pg_get_userbyid` |
| `\l` | `pg_database` + `pg_get_userbyid`, `pg_encoding_to_char`, `has_database_privilege` (psql 19 `\l` includes privilege columns) |
| `\du` | `pg_authid`/`pg_roles` (view — or make `pg_roles` a real table with the view's columns), `pg_has_role` in some forms |
| `\df`, `\do` | `pg_proc`/`pg_operator` + `pg_namespace`, `format_type`, `pg_get_function_arguments` etc. |
| `\dn` | `pg_namespace` + owner |
| `\dconfig` (psql 19) | `pg_settings` |
| `\conninfo`, `\encoding` | `ParameterStatus` values, `SHOW` |
| `\timing`, `\pset`, `\x`, `\a`, `\f` | purely client-side |
| `\copy` | COPY protocol (§8) |
| `\bind` | extended protocol (§4) |
| `\!`, `\e`, `\i`, `\o`, `\q` | client-side |

Strategy: capture psql 19's exact queries by running the oracle psql with
`\set ECHO_HIDDEN on` for each meta-command in the table, and treat
"those queries execute and return sane rows" as the acceptance test.
Functions like `format_type` and `pg_get_indexdef` are implemented as
built-ins over our catalogs (they are catalog-reading functions, not
general SQL). Privilege-check functions (`has_database_privilege`,
`has_table_privilege`, `pg_has_role`) can return `true` unconditionally
under trust/no-ACL assumptions (**Assumption**), which matches a
superuser session's view. Whether `\d` fidelity is required at all, or
only basic SQL execution in psql, is an owner decision with large scope
consequences (Q8). **Recommendation:** require `\d`, `\dt`, `\l`, `\du`
to work; treat the rest as best-effort.

Similarly pgbench's surface beyond the TPC-B script: `pgbench -i` (§8,
design/04 §1), `--protocol` modes (§4), `-c` clients / `-j` threads
(many concurrent connections — threaded server must handle at least
hundreds), `-T`/`-t` run modes, custom scripts with `\set` variables and
`:var` substitution (client-side; server sees plain SQL), and
`pgbench --initialize` variants `--foreign-keys` (adds `ALTER TABLE ...
ADD FOREIGN KEY` — **out of scope unless Q9 decides otherwise**;
foreign keys are not in the owner's statement list) and
`--partition-method` (partitioning — out of scope). pgbench also queries
`SELECT 1 FROM pgbench_branches` style existence checks? No — it relies
on errors from its DDL/DML. It does read `server_version` to decide
feature use in some paths, another reason §1's version choice matters.

## 10. Concurrency notes (protocol level)

- One worker thread per connection; no connection pooling in-server.
  Cap concurrent connections (PostgreSQL `max_connections`, default 100;
  pgbench `-c` can exceed that in tests — **Assumption:** default cap
  higher, e.g. 1000, configurable; beyond cap, FATAL 53300).
- Output buffering per connection; `Flush`/`Sync`/ReadyForQuery force
  flush. Nagle: set `TCP_NODELAY` as PostgreSQL does — pgbench latency
  numbers are meaningless otherwise.
- `statement_timeout` / `lock_timeout`: **Assumption:** not implemented
  initially; `SET` of them either errors (42704) or is accepted-and-
  ignored. pgbench does not set them; psql users sometimes do. Q10.
- Idle-in-transaction handling: none (no timeout), matching default
  PostgreSQL.

## Open questions

- **Q1.** Default listen port and Unix socket directory (avoid colliding
  with a real PostgreSQL on 5432)? Config file format/location for these?
- **Q2.** TLS: confirmed out of scope (SSLRequest answered `N`)?
- **Q3.** `server_version` reported to clients: `19.0`, `19.0 (simplepg)`,
  or a distinct simplepg version (accepting psql behavior changes)?
- **Q4 (blocking-ish).** Authentication: trust-only acceptable, with
  localhost/socket-only default binding? Or is password auth (cleartext
  or SCRAM-SHA-256) required?
- **Q5.** `client_encoding` other than UTF8/SQL_ASCII: error, or accept
  and ignore (no transcoding)?
- **Q6.** pgbench `--protocol=extended` and `--protocol=prepared`:
  required, or is default simple protocol sufficient? (This document
  recommends implementing extended regardless.)
- **Q7.** `pg_settings` minimal relation for `\dconfig` and `SHOW ALL`:
  in scope?
- **Q8 (blocking-ish).** psql meta-command fidelity: is `\d`/`\dt`/`\l`/
  `\du` correctness required, or only SQL execution through psql? This
  drives catalog/function surface in design/04 §7.
- **Q9.** pgbench `--foreign-keys` and `--partition-method` init modes:
  confirmed out of scope?
- **Q10.** `SET` for unimplemented GUCs (`statement_timeout`, etc.):
  error like PostgreSQL, or accept-and-ignore for client compatibility?
- **Q11.** Binary COPY and binary parameter/result formats: Phase 1 or
  Phase 2? (Text formats suffice for psql + pgbench default modes.)
