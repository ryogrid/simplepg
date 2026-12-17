# simplepg

A port of the PostgreSQL core from C to Zig.

simplepg reimplements a subset of the PostgreSQL 19.0 server core —
postmaster, planner, executor, storage manager — as a multithreaded
single process for x86-64 Linux. The wire protocol, WAL format, and page
format are compatible with PostgreSQL for the supported feature set:
SELECT, INSERT, UPDATE, DELETE, CREATE DATABASE, BEGIN, ROLLBACK, COPY
(plus the minimal DDL that `pgbench -i` requires), READ COMMITTED
isolation, B-tree indexes only, and a minimal numeric/string type set.
Replication, backup, and asynchronous I/O are out of scope. The goal is
that `psql` and `pgbench` (including initialization) work against it.

The parser is generated with flex and bison. The official PostgreSQL
19.0 tree is vendored as the `postgres/` git submodule and serves as the
reference oracle for the port.

See `design/` for the detailed design documents and `TODO.md` for the
task breakdown and progress ledger.

## License

PostgreSQL License; simplepg is a derivative work of PostgreSQL.
See `LICENSE`.
