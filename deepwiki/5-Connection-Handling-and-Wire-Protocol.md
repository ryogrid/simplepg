# Connection Handling and Wire Protocol

<details>
<summary>Relevant source files</summary>

- [`src/backend/postmaster/postmaster.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/postmaster/postmaster.zig)
- [`src/backend/tcop/backend.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/backend.zig)
- [`src/backend/tcop/dispatch.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/dispatch.zig)
- [`src/backend/libpq/pqcomm.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/libpq/pqcomm.zig)
- [`src/backend/libpq/protocol.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/libpq/protocol.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)

</details>

This subsystem is simplepg's port of PostgreSQL's connection front end: the postmaster accept loop, per-connection backend startup, PostgreSQL protocol 3.0 message framing, and the simple/extended query message loop. Where PostgreSQL forks one process per connection, simplepg spawns one **thread** per connection. `Postmaster.acceptLoop` in `src/backend/postmaster/postmaster.zig` polls the TCP and Unix listen sockets. For each accepted socket it allocates a `Backend` and starts a thread that runs `serve` from `src/backend/tcop/backend.zig`.

Bytes enter through `pqcomm.Conn`, a buffered blocking socket wrapper. `serve` handles the startup packet, trust authentication and ParameterStatus itself. It then passes each framed message to a pluggable `Handler`. In the real server, `src/main.zig:handleMessage` is that handler: it feeds each message into `dispatch.Dispatcher`, which decodes it with `protocol.parseFrontend` and calls the `QueryExecutor` vtable implemented by the query coordinator (see [Query Coordination](6-Query-Coordination.md)). Results go back the other way. The executor encodes backend messages into a `protocol.Buffer`, and the dispatcher flushes that buffer through its `Transport` to the same `pqcomm.Conn`.

## Components

- [5.1 Postmaster and Backend Threads](5-Connection-Handling-and-Wire-Protocol/5.1-Postmaster-and-Backend-Threads.md): `Postmaster` listener setup, the poll-based accept loop, the backend registry (`slots` plus `overflow`), CancelRequest routing and immediate shutdown.
- [5.2 Wire Protocol Codec and Socket I/O](5-Connection-Handling-and-Wire-Protocol/5.2-Wire-Protocol-Codec-and-Socket-IO.md): `pqcomm.Conn` buffered I/O with `MsgBuilder`/`MsgReader`, and the `protocol.zig` codec (`Buffer`, `FrontendMessage`, backend message encoders).
- [5.3 Backend Startup and Authentication](5-Connection-Handling-and-Wire-Protocol/5.3-Backend-Startup-and-Authentication.md): `parseStartupPacket`, SSL/GSS refusal, protocol negotiation, startup GUCs, trust auth, ParameterStatus and BackendKeyData.
- [5.4 Message Dispatch Loop](5-Connection-Handling-and-Wire-Protocol/5.4-Message-Dispatch-Loop.md): `Dispatcher` state machine covering the simple and extended query protocols, `ignore_till_sync` error recovery and the COPY IN sub-state.

## Subsystem diagram

```mermaid
flowchart TD
    Client["PostgreSQL client: psql, libpq"]
    Main["main.zig: Postmaster.initFromGuc, pm.run"]
    PM["postmaster.zig: Postmaster.acceptLoop"]
    Reg["postmaster.zig: slots and overflow registry"]
    Thr["postmaster.zig: backendThreadMain"]
    Serve["backend.zig: serve, serveInner"]
    Conn["pqcomm.zig: Conn"]
    Handler["main.zig: handleMessage, Handler vtable"]
    Disp["dispatch.zig: Dispatcher.handleOne"]
    Codec["protocol.zig: parseFrontend, Buffer"]
    QE["tcop/query.zig: Session.queryExecutor"]
    GUC["utils/misc/guc.zig: Session"]

    Client -->|"TCP or Unix socket"| PM
    Main --> PM
    PM -->|"accept4, spawn"| Thr
    PM --> Reg
    Thr --> Serve
    Serve -->|"readExact, readMessage, writeAll"| Conn
    Conn -->|"responses"| Client
    Serve -->|"startup params"| GUC
    Serve -->|"CancelDispatcher"| Reg
    Serve -->|"handle_message"| Handler
    Handler --> Disp
    Disp --> Codec
    Disp -->|"QueryExecutor vtable"| QE
    Disp -->|"Transport.writeBuffer"| Conn
```

## Data flow

1. **Listen and accept.** `src/main.zig` builds a `Handler` whose callbacks are `handleMessage` and `onClose`. It calls `Postmaster.initFromGuc` with the `port`, `listen_addresses`, `unix_socket_directories` and `max_connections` GUCs, then calls `Postmaster.run`. `src/backend/postmaster/postmaster.zig:acceptLoop` polls every listen fd plus an eventfd used to wake up for shutdown. `acceptOne` accepts the socket, sets `TCP_NODELAY`, picks a free registry slot (synthetic PID = slot index + 1), creates a `Backend` with a random cancel key from `randomCancelKey`, and spawns `backendThreadMain`.
2. **Startup.** `src/backend/tcop/backend.zig:serve` sets the thread-locals `backend.current` and `guc.current`. `serveInner` reads length-prefixed startup packets with `Conn.readExact` and parses them with `parseStartupPacket`. SSLRequest and GSSENCRequest are answered with a single `N` byte. A CancelRequest calls `CancelDispatcher.dispatch`, which reaches `Postmaster.requestCancel`, and the connection closes with no reply.
3. **Admission and negotiation.** If no slot was free (`admitted == false`), the backend sends FATAL 53300 "sorry, too many clients already". A requested minor version above `supported_minor` (0), or any `_pq_` parameter, gets a NegotiateProtocolVersion (`v`) reply. `applyStartupParams` copies the startup parameters into the session GUCs.
4. **Trust auth and ready.** The backend sends AuthenticationOk (`R`, 0), the ParameterStatus set from `sendParameterStatusSet`, BackendKeyData (`K`), and ReadyForQuery (`Z`), then flushes.
5. **Message loop.** Until `terminate_requested` is set, `serveInner` calls `Conn.readMessage(pqcomm.max_message_size)` and passes the type byte and payload to `Handler.handle_message`.
6. **Dispatch.** `src/main.zig:handleMessage` lazily creates a `ConnState` through `connState`: it opens the database, builds a `query.Session` and a `Dispatcher`. It then calls `Dispatcher.handleOne`. `src/backend/tcop/dispatch.zig:handle` decodes the message with `protocol.parseFrontend` and calls the matching `QueryExecutor` function. It appends ParseComplete, BindComplete, CloseComplete or ReadyForQuery where the protocol requires them, and flushes `out` through `Transport.writeBuffer`.
7. **Teardown.** On Terminate, EOF or shutdown, `serveInner` calls `Handler.on_close`, which is `main.zig:onClose`; that closes the dispatcher, the session and the database. `backendThreadMain` marks its slot `done`. The next `reapFinished` pass in the accept loop joins the thread and frees the `Backend`.

```mermaid
sequenceDiagram
    participant C as "Client"
    participant PM as "Postmaster"
    participant B as "backend.serve"
    participant H as "main.handleMessage"
    participant D as "Dispatcher"
    participant Q as "QueryExecutor"
    C->>PM: connect
    PM->>B: spawn backendThreadMain
    C->>B: StartupMessage
    B-->>C: AuthenticationOk, ParameterStatus, BackendKeyData
    B-->>C: ReadyForQuery
    C->>B: Query Q
    B->>H: handle_message
    H->>D: handleOne
    D->>Q: simpleQuery
    Q-->>D: rows written to protocol.Buffer
    D-->>C: RowDescription, DataRow, CommandComplete, ReadyForQuery
    C->>B: Terminate X
    B->>H: on_close
```

## Shared data types

`src/backend/tcop/backend.zig:Backend` (line 118) holds the per-thread state. The postmaster creates it and serve/dispatch use it:

```zig
pub const Backend = struct {
    allocator: std.mem.Allocator,
    conn: pqcomm.Conn,
    /// Synthetic PID sent in BackendKeyData (= registry slot id).
    pid: i32,
    cancel_key: i32,
    /// Set by a CancelRequest naming this backend (design/05 section 5);
    /// the executor polls it at interrupt check points.
    cancel_requested: std.atomic.Value(bool) = .init(false),
    /// Set on postmaster shutdown; message loop exits at next boundary
    /// (the socket is also shutdown() to unblock a parked read).
    terminate_requested: std.atomic.Value(bool) = .init(false),

    /// False when max_connections was already reached at accept time:
    /// the connection is still serviced far enough to dispatch a
    /// CancelRequest, but a real startup gets FATAL 53300, as in
    /// PostgreSQL (which checks in the backend, not the postmaster).
    admitted: bool = true,

    session: guc.Session,
    user_name: []const u8 = "",
    database_name: []const u8 = "",
    application_name: []const u8 = "",
    /// ReadyForQuery transaction status byte: 'I', 'T', or 'E'.
    tx_status: u8 = 'I',
    /// Handler-owned per-connection state (set on first message,
    /// released from Handler.on_close).
    handler_state: ?*anyopaque = null,
    // ... methods
};
```

`pid` and `cancel_key` are the pair a CancelRequest must match in `Postmaster.requestCancel`. The two atomics are the only fields other threads write: the postmaster sets `cancel_requested` through `requestCancel`, and sets `terminate_requested` through `requestTerminate`, which also calls `Conn.shutdownFd` to wake a blocked `read`. `handler_state` points to the handler's own per-connection state; in the server it is `main.zig:ConnState`.

`src/backend/tcop/backend.zig:Handler` (line 251) is the plug-in point between startup and the message loop:

```zig
pub const Handler = struct {
    ctx: *anyopaque,
    /// Handle one frontend message. Return .terminate to end the
    /// session (Terminate message, fatal error). Errors other than
    /// connection loss are the handler's to convert into
    /// ErrorResponse; returning an error ends the session.
    handle_message: *const fn (ctx: *anyopaque, backend: *Backend, msg_type: u8, payload: []const u8) anyerror!Action,
    /// Called once when serve() returns for a started session
    /// (Terminate, EOF, or shutdown): release handler_state.
    on_close: ?*const fn (ctx: *anyopaque, backend: *Backend) void = null,

    pub const Action = enum { continue_session, terminate };
};
```

`src/backend/libpq/pqcomm.zig:Conn` (line 51) is the socket wrapper. Each backend thread owns its own `Conn`:

```zig
pub const Conn = struct {
    fd: std.posix.fd_t,
    allocator: std.mem.Allocator,

    recv_buf: [8192]u8 = undefined,
    recv_start: usize = 0,
    recv_end: usize = 0,

    send_buf: [8192]u8 = undefined,
    send_len: usize = 0,

    /// Set when a write fails; further writes become no-ops returning
    /// error.ConnectionClosed so error paths can flush best-effort.
    broken: bool = false,
    // ... methods
};
```

`recv_buf[recv_start..recv_end]` holds bytes that have been received but not yet consumed. `send_buf[0..send_len]` holds output that has not been flushed. Once a write fails, `broken` stays set, and later writes return `ConnectionClosed` without touching the socket.

`src/backend/tcop/dispatch.zig:Transport` (line 42) and `QueryExecutor` (line 70) are the two vtables the dispatcher depends on. `QueryExecutor` has one function pointer per protocol step: `simpleQuery`, `parse`, `bind`, `describeStatement`, `describePortal`, `execute`, `closeStatement`, `closePortal` and `txStatus`. It also has optional `copyData`, `copyDone`, `copyFail` and `terminate` hooks.

```zig
pub const Transport = struct {
    ctx: *anyopaque,
    readMessage: *const fn (ctx: *anyopaque, alloc: Allocator) anyerror!?RawMessage,
    writeBuffer: *const fn (ctx: *anyopaque, bytes: []const u8) anyerror!void,
};
```

`src/backend/libpq/protocol.zig:FrontendMessage` (line 156) is the decoded form of every frontend message type:

```zig
pub const FrontendMessage = union(enum) {
    query: []const u8, // 'Q' simple query string
    parse: ParseMsg, // 'P'
    bind: BindMsg, // 'B'
    describe: struct { kind: DescribeKind, name: []const u8 }, // 'D'
    execute: struct { portal: []const u8, max_rows: i32 }, // 'E'
    sync, // 'S'
    flush, // 'H'
    close: struct { kind: CloseKind, name: []const u8 }, // 'C'
    terminate, // 'X'
    copy_data: []const u8, // 'd'
    copy_done, // 'c'
    copy_fail: []const u8, // 'f' error message
    password: []const u8, // 'p' PasswordMessage (also SASL/GSS responses)
    // ... deinit
};
```

String and byte slices in a `FrontendMessage` point into the caller's body buffer. Only the arrays inside `ParseMsg` and `BindMsg` are allocated, and `FrontendMessage.deinit` frees them.

## Key design decisions

- **Thread per connection, blocking sockets.** A backend thread blocks in `read()` the way a PostgreSQL backend process does. Shutdown and termination wake it from another thread with `Conn.shutdownFd`; nothing closes the fd from outside the owning thread.
- **Registry slot index is the PID.** Connections beyond `max_connections` still get a thread in the `overflow` list. This lets them deliver a CancelRequest; a real startup on such a connection gets FATAL 53300 inside the backend, which matches where PostgreSQL makes that check.
- **Two framing helpers.** `backend.zig` writes its startup and error messages through `pqcomm.MsgBuilder` directly to `Conn`. The query path goes through `protocol.Buffer`, and `dispatch.zig` flushes it in one batch. In `main.zig`, the dispatcher's `Transport.readMessage` always returns null, because `serve` owns the read loop and passes messages in through `handleOne`.
- **Trust auth only.** AuthenticationOk is sent at once, and the dispatcher rejects a PasswordMessage with 08P01. No role or database check happens at startup; opening the database in `main.zig:connState` is where an unknown database fails.
- **Protocol 3.0 with negotiation.** Clients that ask for 3.2 get NegotiateProtocolVersion, which lists every `_pq_` option as unrecognized.
- **Immediate shutdown.** `requestShutdown` is safe to call from a signal handler: it sets an atomic and writes the eventfd. `shutdownBackends` then terminates and joins every thread. SIGPIPE is ignored, so writing to a closed socket returns EPIPE instead of killing the server.

See also: [Server Entry Point and Startup](3-Server-Entry-Point-and-Startup.md), [Query Lifecycle](4-Query-Lifecycle.md), [Concurrency and Threading Model](20-Concurrency-and-Threading-Model.md).

Sources:
- src/backend/postmaster/postmaster.zig
- src/backend/tcop/backend.zig
- src/backend/tcop/dispatch.zig
- src/backend/libpq/pqcomm.zig
- src/backend/libpq/protocol.zig
- src/main.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
