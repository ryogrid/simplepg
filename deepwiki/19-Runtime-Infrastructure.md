# Runtime Infrastructure

<details>
<summary>Relevant source files</summary>

- [`src/backend/utils/adt/datum.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/adt/datum.zig)
- [`src/backend/utils/adt/types.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/adt/types.zig)
- [`src/backend/utils/error/elog.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/error/elog.zig)
- [`src/backend/utils/misc/guc.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/misc/guc.zig)
- [`src/backend/utils/mmgr/memory_context.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/utils/mmgr/memory_context.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)
- [`src/backend/tcop/backend.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/backend.zig)
- [`src/backend/tcop/dispatch.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/dispatch.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)
- [`src/backend/executor/executor.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/executor/executor.zig)
- [`src/backend/libpq/protocol.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/libpq/protocol.zig)
- [`src/backend/postmaster/postmaster.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/postmaster.zig)

</details>

The runtime infrastructure is the set of small, mostly self-contained modules under `src/backend/utils/` that every other subsystem leans on: the value representation (`Datum`), the built-in type table with its text input/output functions, the `ereport`/`elog` error machinery, the configuration-variable (GUC) store, and a PostgreSQL-style memory-context tree. They are ports of PostgreSQL's `utils/adt`, `utils/error/elog.c`, `utils/misc/guc.c` and `utils/mmgr/mcxt.c`/`aset.c`, reshaped for Zig: tagged unions instead of untagged words, error unions instead of `longjmp`, and `threadlocal` state instead of per-process globals (simplepg runs one backend per thread — see [Concurrency and Threading Model](20-Concurrency-and-Threading-Model.md)).

Control enters these modules from the server entry point (GUC values are seeded in `src/main.zig` and owned by the postmaster), from each backend thread (which installs its GUC `Session` and an elog notice hook), and from the query path (parameters and result columns are converted through `types.input`/`types.output`, and failures are raised through `elog`). Control leaves them through the wire protocol: `protocol.errorResponse` and `protocol.noticeResponse` serialize the thread-local `ErrorData` record for the client. None of the five modules imports anything outside `std` except `types.zig`, which imports `datum.zig`.

## Components

- [19.1 Datum Value Carrier](19-Runtime-Infrastructure/19.1-Datum-Value-Carrier.md) — `Datum`, the tagged union that carries every SQL value (including NULL) through the executor, catalog and access methods, plus its slice-lifetime rule and `dupe`.
- [19.2 Type Registry and I/O Functions](19-Runtime-Infrastructure/19.2-Type-Registry-and-IO-Functions.md) — the `registry` of supported `pg_type` rows (OID, `typlen`, `typbyval`, `typalign`) and the text `input`/`output` dispatch for bool, integers, floats, character types and timestamps.
- [19.3 Error Reporting](19-Runtime-Infrastructure/19.3-Error-Reporting.md) — the `Ereport` builder, `elog`/`ereportError`/`ereportFatal`/`ereportPanic`, SQLSTATE constants, the project-wide `PgError` set and the thread-local `ErrorData` record.
- [19.4 Memory Contexts](19-Runtime-Infrastructure/19.4-Memory-Contexts.md) — `MemoryContext`, an arena-per-node tree with reset/delete semantics, the standard `threadlocal` context pointers and `palloc`-family wrappers.
- [19.5 Configuration Parameters (GUC)](19-Runtime-Infrastructure/19.5-Configuration-Parameters-GUC.md) — the static `definitions` table, the mutex-guarded `Shared` store for postmaster/sighup values, per-backend `Session` state for `SET`/`SHOW`/`RESET`, and the `postgresql.conf`-subset parser.

## Subsystem diagram

```mermaid
flowchart TD
    MAIN["src/main.zig"]
    PM["postmaster/postmaster.zig"]
    BE["tcop/backend.zig: serve"]
    QRY["tcop/query.zig"]
    DISP["tcop/dispatch.zig: sendError"]
    EXEC["executor/executor.zig"]
    PROTO["libpq/protocol.zig"]
    GUC["utils/misc/guc.zig"]
    TYPES["utils/adt/types.zig"]
    DATUM["utils/adt/datum.zig"]
    ELOG["utils/error/elog.zig"]
    MCXT["utils/mmgr/memory_context.zig"]

    MAIN -->|"Shared.applyConfigValue"| GUC
    PM -->|"Session.init"| GUC
    BE -->|"sets guc.current"| GUC
    QRY -->|"input / output"| TYPES
    TYPES -->|"builds"| DATUM
    EXEC -->|"Datum values"| DATUM
    EXEC -->|"mapTypeInputError"| ELOG
    QRY -->|"notice_handler"| ELOG
    DISP -->|"currentError"| ELOG
    DISP -->|"errorResponse"| PROTO
    ELOG -->|"noticeHook"| PROTO
```

`memory_context.zig` has no edges because it is not imported by any production file in this snapshot; the rest of the code allocates from per-statement `std.mem.Allocator` arenas passed explicitly (for example the `arena` parameter in `src/backend/tcop/query.zig`).

## Data flow

1. **Configuration at startup.** `src/main.zig` creates a `guc.Shared` with `guc.Shared.init` and applies command-line overrides through `Shared.applyConfigValue(name, text, true)`; `starting = true` is what allows `postmaster`-context variables such as `port` to change (`src/backend/utils/misc/guc.zig:Shared.applyConfigValue`). Config text in `postgresql.conf` syntax goes through `guc.applyConfigText`.
2. **Per-backend session.** Each connection's `Backend` holds a `guc.Session` built with `guc.Session.init(allocator, shared_guc)` (`src/backend/tcop/backend.zig`), and `backend.serve` publishes it in the thread-local `guc.current` for the life of the connection. User-context variables are copied into the session; the rest read through to `Shared` under its mutex (`guc.zig:Session.get`).
3. **Values in.** A text parameter is converted with `types.input(oid, bytes, typmod, buf)` into a `Datum`, then copied out of the scratch buffer with `Datum.dupe(arena)` (`src/backend/tcop/query.zig`). On a `types.TypeError`, `executor.mapTypeInputError` builds the PostgreSQL message with `types.inputErrorMessage` and maps the error to a SQLSTATE (22P02, 22003, 22001 or 0A000) before raising (`src/backend/executor/executor.zig:mapTypeInputError`).
4. **Values through the engine.** `Datum` is passed by value (it is asserted to be at most 24 bytes) through executor, heap, B-tree and catalog code; `bytes` slices borrow from tuple/page memory until a consumer calls `dupe` (`src/backend/utils/adt/datum.zig:Datum.dupe`).
5. **Values out.** Result columns are rendered with `types.output(type_oid, datum, buf)`; a NULL renders as an empty slice (`src/backend/utils/adt/types.zig:output`).
6. **Notices.** Around each statement, `query.zig` sets `elog.notice_handler = noticeHook`; `Ereport.raise` calls that hook for levels from `client_min_messages` up to but excluding ERROR, and `noticeHook` writes a NoticeResponse via `protocol.noticeResponse`.
7. **Errors.** At ERROR/FATAL, `Ereport.raise` copies the built record into the thread-local `current_error_data` and returns `error.PgError` or `error.Fatal`. The dispatcher's catch site, `Dispatcher.sendError` in `src/backend/tcop/dispatch.zig`, converts a bare `error.OutOfMemory` with `elog.noteOutOfMemory`, serializes `elog.currentError()` with `protocol.errorResponse`, then calls `elog.flushErrorState`.

```mermaid
sequenceDiagram
    participant Q as "tcop/query.zig"
    participant T as "adt/types.zig"
    participant X as "executor.zig"
    participant E as "error/elog.zig"
    participant D as "tcop/dispatch.zig"
    participant P as "libpq/protocol.zig"
    Q->>T: input oid, text, typmod
    T-->>Q: TypeError
    Q->>X: mapTypeInputError
    X->>E: raise with SQLSTATE
    E-->>X: error.PgError, record stored
    X-->>D: error propagates up
    D->>E: currentError
    D->>P: errorResponse
    D->>E: flushErrorState
```

## Shared data types

`Datum` is the vocabulary shared by the type functions and every consumer of values:

```zig
// src/backend/utils/adt/datum.zig:Datum
pub const Datum = union(enum) {
    null,
    bool: bool,
    /// int2 / int4 / int8 / oid / xid / cid carrier (sign-extended).
    int: i64,
    /// float4 (widened exactly) / float8 carrier.
    float: f64,
    /// text / varchar / bpchar / name / "char" payload, varlena header
    /// stripped. For bpchar the stored padding is retained in the slice;
    /// comparison/output trim trailing spaces per SQL-type semantics.
    bytes: []const u8,
    /// timestamp / timestamptz: microseconds since 2000-01-01 00:00:00
    /// (PostgreSQL epoch). Infinity = maxInt(i64), -infinity = minInt(i64),
    /// matching PostgreSQL's DT_NOBEGIN/DT_NOEND encoding.
    timestamp: i64,
```

The tag is a carrier kind, coarser than the SQL type; the SQL type OID and typmod travel separately in tuple descriptors and expression metadata. The OID-keyed row describing each SQL type is:

```zig
// src/backend/utils/adt/types.zig:TypeInfo
pub const TypeInfo = struct {
    oid: Oid,
    name: []const u8,
    typlen: i16, // -1 = varlena
    typbyval: bool,
    typalign: u8, // 'c' 's' 'i' 'd'
};
```

`ErrorData` is what the error module hands to the protocol layer. Its text fields are fixed-size buffers so that raising an error never allocates:

```zig
// src/backend/utils/error/elog.zig:ErrorData (fields)
pub const ErrorData = struct {
    elevel: Level = .ERROR,
    sqlstate: Sqlstate = Sqlstate.internal_error,
    message_buf: [1024]u8 = undefined,
    message_len: usize = 0,
    detail_buf: [1024]u8 = undefined,
    detail_len: usize = 0,
    hint_buf: [512]u8 = undefined,
    hint_len: usize = 0,
    context_buf: [512]u8 = undefined,
    context_len: usize = 0,
    /// Cursor position in the query string (1-based), 0 = none.
    cursorpos: i32 = 0,
    /// Internal position (generated query), 0 = none.
    internalpos: i32 = 0,
    // Object-name fields for ErrorResponse; borrowed slices (must outlive
    // the catch handler, i.e. point into catalog/context memory).
    schema_name: ?[]const u8 = null,
    table_name: ?[]const u8 = null,
    column_name: ?[]const u8 = null,
    datatype_name: ?[]const u8 = null,
    constraint_name: ?[]const u8 = null,
    // Source location (PostgreSQL: filename/lineno/funcname).
    filename: ?[]const u8 = null,
    lineno: i32 = 0,
    funcname: ?[]const u8 = null,
```

The error value that crosses module boundaries is deliberately tiny; the details ride in the record above:

```zig
// src/backend/utils/error/elog.zig:PgError
pub const PgError = error{
    /// A PostgreSQL ERROR; see currentError() for SQLSTATE/message.
    PgError,
    /// A PostgreSQL FATAL; unwind to backend-thread top, close connection.
    Fatal,
    /// Allocation failure; maps to SQLSTATE 53200 at the catch site.
    OutOfMemory,
};
```

GUC values are a tagged union keyed by the variable's declared type; `Definition` rows (name, `vartype`, `context`, `boot_val`, range, enum `options`, `unit`, `report`) are described in the GUC child page.

```zig
// src/backend/utils/misc/guc.zig:Value
pub const Value = union(VarType) {
    bool: bool,
    int: i64,
    string: []const u8,
    enumeration: []const u8, // canonical spelling from the options list
};
```

## Key design decisions

- **Tagged `Datum` with NULL as a value.** There are no parallel `isnull` arrays; accessors such as `Datum.asInt` panic on a kind mismatch because a mismatch means the type metadata was wrong (`datum.zig`).
- **Borrowed bytes, explicit copies.** A `bytes` slice is valid only while its source tuple/page is alive; sort, hash, materialize and index-build code must call `Datum.dupe` into its own arena.
- **PostgreSQL-compatible type metadata.** OIDs, `typlen`, `typbyval` and `typalign` in `types.registry` match PostgreSQL's `pg_type` seed data so on-disk tuples and wire type OIDs line up; unsupported types yield `error.UnsupportedType`.
- **Errors split into value and record.** Zig error unions replace `longjmp`, while SQLSTATE, message, detail, hint and position live in a `threadlocal` `ErrorData`; catch sites must call `flushErrorState` after consuming it. FATAL returns `error.Fatal` to end the session; PANIC logs and calls `panic_hook`, which aborts the process.
- **Thread-local everything per backend.** `elog`'s record and `notice_handler`, `guc.current`, and the memory-context pointers (`TopMemoryContext`, `CurrentMemoryContext`, …) are all `threadlocal`, matching simplepg's thread-per-backend model.
- **Two-level GUC storage.** Definitions are immutable and shared; `postmaster`/`sighup` values live in one mutex-protected `Shared` table so a reload is visible to every session at once, while `user` values are per-`Session`. `Session.set` rejects anything that is not `user` context with `error.CannotChangeNow`.
- **Logging thresholds are plain variables.** `elog.log_min_messages` (default WARNING) and `elog.client_min_messages` (default NOTICE) are module variables; no production file outside `elog.zig` assigns them in this snapshot, so the `log_min_messages` GUC entry is not yet wired to them.
- **Memory contexts are ported but not yet in use.** `memory_context.zig` implements the PostgreSQL tree (`createChild`, `reset`, `delete`, reset callbacks, `LockedMemoryContext`), but no production module imports it; current code passes `std.mem.Allocator` arenas explicitly.

Sources:
- src/backend/utils/adt/datum.zig
- src/backend/utils/adt/types.zig
- src/backend/utils/error/elog.zig
- src/backend/utils/misc/guc.zig
- src/backend/utils/mmgr/memory_context.zig
- src/main.zig
- src/backend/tcop/backend.zig
- src/backend/tcop/dispatch.zig
- src/backend/tcop/query.zig
- src/backend/executor/executor.zig
- src/backend/libpq/protocol.zig
- src/backend/postmaster/postmaster.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
