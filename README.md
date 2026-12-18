# simplepg

A port of the PostgreSQL core from C to Zig.

simplepg reimplements a subset of the PostgreSQL 19.0 server core —
postmaster, planner, executor, storage manager — as a multithreaded
single process for x86-64 Linux. The wire protocol, WAL format, and page
format are compatible with PostgreSQL for the supported feature set.
The parser is generated with flex and bison. The official PostgreSQL
19.0 tree is vendored as the `postgres/` git submodule and serves as the
reference oracle for the port.

See `design/` for the detailed design documents and `TODO.md` for the
task breakdown and progress ledger.

## Building

Requirements: Zig 0.17.1, flex, bison, a C compiler (for the generated
parser), and libc headers, on x86-64 Linux.

```sh
zig build            # produces zig-out/bin/simplepg
zig build test       # unit tests
python3 test/scripts/run_regression.py   # SQL regression suite
```

The generated parser sources are also committed under
`src/backend/parser/generated/`, so `zig build -Dparser-gen=false`
builds without flex/bison.

## Running

```sh
# create a new cluster
./zig-out/bin/simplepg --initdb -D /path/to/data

# start the server (default port 5432, Unix socket in /tmp)
./zig-out/bin/simplepg -D /path/to/data -p 5433

# connect with stock PostgreSQL client tools
psql -h 127.0.0.1 -p 5433 -U postgres -d postgres
pgbench -h 127.0.0.1 -p 5433 -U postgres -i -s 1 postgres
pgbench -h 127.0.0.1 -p 5433 -U postgres -c 4 -j 2 -T 10 postgres
```

Other options: `-k DIR` sets the Unix-domain socket directory
(`-k ""` disables it), `-c name=value` sets a configuration parameter,
`--help` / `--version` print and exit. Authentication is trust-only;
any user name is accepted.

## Scope

Supported: SELECT, INSERT, UPDATE, DELETE, COPY (text/CSV, incl.
FREEZE acceptance), BEGIN/COMMIT/ROLLBACK, CREATE DATABASE, and the
minimal DDL that `pgbench -i` requires (CREATE/DROP TABLE,
ALTER TABLE ADD PRIMARY KEY, CREATE INDEX, TRUNCATE, VACUUM, ANALYZE).
READ COMMITTED isolation with statement-level snapshots and
EvalPlanQual, B-tree indexes only, HOT updates, pruning, minimal
vacuum + autovacuum-lite, WAL with full-page writes and crash
recovery, checkpointer/bgwriter/walwriter threads, deadlock
detection. Minimal type set: bool, int2/4/8, float4/8, text,
varchar, bpchar, timestamp, timestamptz, oid and the reg* types,
name, "char". Replication, backup, and asynchronous I/O are out of
scope.

## Verified client compatibility (2026-12-18)

Checked against stock PostgreSQL 19.0 `psql` and `pgbench` built from
the `postgres/` oracle tree:

- `pgbench -i -s 1` completes (drop/create tables, client-side COPY
  of 100,000 account rows, vacuum, primary-key creation) in ~8.5 s.
- Default TPC-B-like `pgbench` run completes with zero failed
  transactions in simple, extended, and prepared protocol modes;
  ~260 tps with 4 clients / 2 threads on the development machine
  (scale factor 1).
- `psql` sessions work, including `\d <table>` and `\dt`.
- `kill -9` followed by restart recovers from WAL and serves queries
  again (replay is currently slow; see limitations).

## Known limitations

- No TOAST: rows must fit on one page (~8 KB cap).
- `numeric` is deferred: decimal literals such as `1.5` are float8,
  and `avg()` over integers returns float8 instead of numeric.
- Outer joins: LEFT JOIN only (no RIGHT/FULL); outer join combined
  with aggregates is unsupported. Set operations: UNION / UNION ALL
  only (no INTERSECT/EXCEPT).
- No column DEFAULT or CHECK constraints (defaults are not stored, so
  `\d` shows none), no ADD/DROP COLUMN, no expression or partial
  indexes, no temporary/unlogged tables, no savepoints, no
  ON CONFLICT, no COPY binary or server-side file formats.
- Trust authentication only; `server_version` is reported as 19.0.
- C collation only: `COLLATE` accepts default/C/POSIX, other
  collations error. Regex operators use POSIX ERE; PostgreSQL ARE
  extensions (`\d`, non-greedy, `(?...)`) are unsupported.
- Autovacuum currently covers only the `postgres` database.
- ANALYZE statistics are kept in memory only and lost on restart.
- Vacuum is a full scan (no visibility-map skipping, parallelism,
  cost delay, or tail truncation).
- Crash-recovery WAL replay is slow on large WAL volumes.
- Unsupported features raise SQLSTATE 0A000 rather than returning
  wrong results.

## License

PostgreSQL License; simplepg is a derivative work of PostgreSQL.
See `LICENSE`.
