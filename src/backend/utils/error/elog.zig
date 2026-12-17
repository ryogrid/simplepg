//! Error reporting: the `ereport`/`elog` equivalent, ported from PostgreSQL
//! `src/backend/utils/error/elog.c` (see design/01-architecture.md §5.2).
//!
//! PostgreSQL raises errors non-locally (`ereport(ERROR, ...)` longjmps to
//! the innermost `PG_TRY`). simplepg replaces the jump with Zig error
//! unions, keeping PostgreSQL's separation of the jump from the data:
//!
//! * Raising = fill the thread-local `ErrorData` record (SQLSTATE, message,
//!   detail, hint, context, position, object names) and return an error
//!   value from the single project-wide set `PgError`.
//! * `PG_TRY`/`PG_CATCH` sites become `catch` blocks; the handler reads the
//!   record via `currentError()`, then calls `flushErrorState()`.
//! * Levels below ERROR (DEBUG..WARNING) never return an error: they log
//!   and/or notify immediately, as in PostgreSQL. FATAL returns
//!   `error.Fatal`, which unwinds to the top of the backend thread and
//!   closes the connection. PANIC logs and aborts the process (recovery on
//!   next start via WAL), per design/01 §2.
//!
//! Typical ported call site:
//!
//!     if (tuple == null)
//!         return ereportError(.undefined_table,
//!             "relation \"{s}\" does not exist", .{name});
//!
//! With detail/hint, use the builder:
//!
//!     return Ereport.init(.ERROR)
//!         .errcode(.unique_violation)
//!         .errmsg("duplicate key value violates unique constraint \"{s}\"", .{idx})
//!         .errdetail("Key ({s})=({s}) already exists.", .{ col, val })
//!         .raise();
//!
//! Catch site (the `PG_CATCH` equivalent, e.g. the main loop):
//!
//!     runQuery() catch |err| {
//!         const edata = currentError();   // send ErrorResponse from this
//!         flushErrorState();
//!         if (err == error.Fatal) closeConnection();
//!     };

const std = @import("std");
const builtin = @import("builtin");

// ---------------------------------------------------------------------------
// Error levels (PostgreSQL: elog.h; numeric values preserved)
// ---------------------------------------------------------------------------

pub const Level = enum(i32) {
    DEBUG5 = 10,
    DEBUG4 = 11,
    DEBUG3 = 12,
    DEBUG2 = 13,
    DEBUG1 = 14,
    /// Server log only, never sent to client (PostgreSQL LOG).
    LOG = 15,
    /// Client message, always sent (PostgreSQL INFO).
    INFO = 17,
    NOTICE = 18,
    WARNING = 19,
    /// Abort current transaction.
    ERROR = 20,
    /// Abort current session.
    FATAL = 21,
    /// Abort all sessions / process (WAL recovery on restart).
    PANIC = 22,

    pub fn name(self: Level) []const u8 {
        return switch (self) {
            .DEBUG5, .DEBUG4, .DEBUG3, .DEBUG2, .DEBUG1 => "DEBUG",
            .LOG => "LOG",
            .INFO => "INFO",
            .NOTICE => "NOTICE",
            .WARNING => "WARNING",
            .ERROR => "ERROR",
            .FATAL => "FATAL",
            .PANIC => "PANIC",
        };
    }
};

// ---------------------------------------------------------------------------
// SQLSTATE codes (PostgreSQL: errcodes.h). Five-character codes; the common
// ones are named constants, `makeSqlstate` builds any other at comptime.
// ---------------------------------------------------------------------------

pub const Sqlstate = struct {
    code: [5]u8,

    pub fn eql(self: Sqlstate, other: Sqlstate) bool {
        return std.mem.eql(u8, &self.code, &other.code);
    }

    pub fn asSlice(self: *const Sqlstate) []const u8 {
        return &self.code;
    }

    pub const successful_completion = makeSqlstate("00000");
    pub const warning = makeSqlstate("01000");
    pub const no_data = makeSqlstate("02000");
    pub const feature_not_supported = makeSqlstate("0A000");
    pub const invalid_transaction_state = makeSqlstate("25001");
    pub const active_sql_transaction = makeSqlstate("25001");
    pub const no_active_sql_transaction = makeSqlstate("25P01");
    pub const in_failed_sql_transaction = makeSqlstate("25P02");
    pub const invalid_authorization_specification = makeSqlstate("28000");
    pub const invalid_password = makeSqlstate("28P01");
    pub const string_data_right_truncation = makeSqlstate("22001");
    pub const numeric_value_out_of_range = makeSqlstate("22003");
    pub const division_by_zero = makeSqlstate("22012");
    pub const invalid_text_representation = makeSqlstate("22P02");
    pub const invalid_datetime_format = makeSqlstate("22007");
    pub const datetime_field_overflow = makeSqlstate("22008");
    pub const not_null_violation = makeSqlstate("23502");
    pub const foreign_key_violation = makeSqlstate("23503");
    pub const unique_violation = makeSqlstate("23505");
    pub const check_violation = makeSqlstate("23514");
    pub const insufficient_privilege = makeSqlstate("42501");
    pub const datatype_mismatch = makeSqlstate("42804");
    pub const undefined_column = makeSqlstate("42703");
    pub const undefined_function = makeSqlstate("42883");
    pub const undefined_table = makeSqlstate("42P01");
    pub const duplicate_database = makeSqlstate("42P04");
    pub const duplicate_table = makeSqlstate("42P07");
    pub const syntax_error = makeSqlstate("42601");
    pub const insufficient_resources = makeSqlstate("53000");
    pub const disk_full = makeSqlstate("53100");
    pub const out_of_memory = makeSqlstate("53200");
    pub const too_many_connections = makeSqlstate("53300");
    pub const program_limit_exceeded = makeSqlstate("54000");
    pub const object_not_in_prerequisite_state = makeSqlstate("55000");
    pub const lock_not_available = makeSqlstate("55P03");
    pub const io_error = makeSqlstate("58030");
    pub const query_canceled = makeSqlstate("57014");
    pub const admin_shutdown = makeSqlstate("57P01");
    pub const cannot_connect_now = makeSqlstate("57P03");
    pub const serialization_failure = makeSqlstate("40001");
    pub const deadlock_detected = makeSqlstate("40P01");
    pub const internal_error = makeSqlstate("XX000");
};

pub fn makeSqlstate(comptime code: *const [5]u8) Sqlstate {
    return .{ .code = code.* };
}

// ---------------------------------------------------------------------------
// The project-wide error set (design/01 §5.2). Members are the classes a
// caller might distinguish; the full PostgreSQL error data rides in the
// thread-local ErrorData record. `error.OutOfMemory` is included so
// allocator failures compose with `try` and are converted at catch sites.
// ---------------------------------------------------------------------------

pub const PgError = error{
    /// A PostgreSQL ERROR; see currentError() for SQLSTATE/message.
    PgError,
    /// A PostgreSQL FATAL; unwind to backend-thread top, close connection.
    Fatal,
    /// Allocation failure; maps to SQLSTATE 53200 at the catch site.
    OutOfMemory,
};

// ---------------------------------------------------------------------------
// ErrorData (PostgreSQL: ErrorData in elog.h). Fixed-size buffers instead of
// ErrorContext allocations: raising an error must not itself allocate (it
// may be reporting out-of-memory). Overlong fields are truncated, as
// PostgreSQL truncates at its own limits.
// ---------------------------------------------------------------------------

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

    pub fn message(self: *const ErrorData) []const u8 {
        return self.message_buf[0..self.message_len];
    }
    pub fn detail(self: *const ErrorData) ?[]const u8 {
        return if (self.detail_len > 0) self.detail_buf[0..self.detail_len] else null;
    }
    pub fn hint(self: *const ErrorData) ?[]const u8 {
        return if (self.hint_len > 0) self.hint_buf[0..self.hint_len] else null;
    }
    pub fn context(self: *const ErrorData) ?[]const u8 {
        return if (self.context_len > 0) self.context_buf[0..self.context_len] else null;
    }

    fn reset(self: *ErrorData, level: Level) void {
        self.* = .{ .elevel = level };
    }

    fn setField(buf: []u8, len: *usize, comptime fmt: []const u8, args: anytype) void {
        const written = std.fmt.bufPrint(buf, fmt, args) catch blk: {
            // Truncate: keep what fits, as PostgreSQL does at its limits.
            break :blk buf[0..buf.len];
        };
        len.* = written.len;
    }
};

threadlocal var current_error_data: ErrorData = .{};
threadlocal var error_data_valid: bool = false;

/// The current thread's error record. Valid after a PgError is returned and
/// until `flushErrorState`. (PostgreSQL: `CopyErrorData` / `GetErrorData`.)
pub fn currentError() *const ErrorData {
    return &current_error_data;
}

pub fn hasCurrentError() bool {
    return error_data_valid;
}

/// Clear the error record (PostgreSQL: `FlushErrorState`). Catch handlers
/// call this after consuming `currentError()`.
pub fn flushErrorState() void {
    error_data_valid = false;
    current_error_data.reset(.ERROR);
}

// ---------------------------------------------------------------------------
// Log / notice plumbing
// ---------------------------------------------------------------------------

/// Minimum level written to the server log (GUC `log_min_messages`).
/// Process-wide; set at startup / on config reload.
pub var log_min_messages: Level = .WARNING;
/// Minimum level sent to the client as NoticeResponse
/// (GUC `client_min_messages`).
pub var client_min_messages: Level = .NOTICE;

/// Sink for formatted log lines. Default: stderr. Tests replace this.
/// Thread-local so tests and per-backend redirection do not race.
pub threadlocal var log_sink: ?*const fn (line: []const u8) void = null;

/// Client notice hook: called for levels >= client_min_messages below ERROR
/// (and for ERROR/FATAL the protocol layer sends ErrorResponse from the
/// catch site instead). Set per backend thread by the protocol layer.
pub threadlocal var notice_handler: ?*const fn (edata: *const ErrorData) void = null;

/// PANIC exit hook; default aborts the process. Tests replace it.
pub var panic_hook: *const fn () noreturn = defaultPanicHook;

fn defaultPanicHook() noreturn {
    // abort(): SIGABRT for a core dump, then exit_group as backstop.
    _ = std.os.linux.kill(std.os.linux.getpid(), .ABRT);
    std.os.linux.exit_group(2);
}

fn writeStderr(bytes: []const u8) void {
    var rest = bytes;
    while (rest.len > 0) {
        const n = std.os.linux.write(2, rest.ptr, rest.len);
        if (n == 0 or @as(isize, @bitCast(n)) < 0) break;
        rest = rest[n..];
    }
}

fn emitLogLine(edata: *const ErrorData) void {
    if (@backingInt(edata.elevel) < @backingInt(log_min_messages)) return;
    var buf: [4096]u8 = undefined;
    const line = formatLogLine(&buf, edata);
    if (log_sink) |sink| sink(line) else writeStderr(line);
}

/// Format one PostgreSQL-style log record:
/// `2026-12-18 07:00:00.000 UTC [12345:678] ERROR:  message` followed by
/// DETAIL/HINT/CONTEXT/STATEMENT-style continuation lines. Timestamps are
/// UTC until the GUC/timezone layer lands (log_timezone).
pub fn formatLogLine(buf: []u8, edata: *const ErrorData) []const u8 {
    var w: std.Io.Writer = .fixed(buf);
    var ts: std.os.linux.timespec = undefined;
    _ = std.os.linux.clock_gettime(.REALTIME, &ts);
    const ms: i64 = @as(i64, @intCast(ts.sec)) * 1000 + @divTrunc(@as(i64, @intCast(ts.nsec)), 1_000_000);
    const secs: i64 = @divFloor(ms, 1000);
    const millis: u64 = @intCast(ms - secs * 1000);
    const epoch = std.time.epoch.EpochSeconds{ .secs = @intCast(secs) };
    const day = epoch.getEpochDay();
    const ymd = day.calculateYearDay();
    const md = ymd.calculateMonthDay();
    const tod = epoch.getDaySeconds();
    w.print("{d:0>4}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}:{d:0>2}.{d:0>3} UTC [{d}:{d}] {s}:  {s}\n", .{
        ymd.year,
        @backingInt(md.month),
        md.day_index + 1,
        tod.getHoursIntoDay(),
        tod.getMinutesIntoHour(),
        tod.getSecondsIntoMinute(),
        millis,
        std.os.linux.getpid(),
        std.Thread.getCurrentId(),
        edata.elevel.name(),
        edata.message(),
    }) catch {};
    if (edata.detail()) |d| w.print("\tDETAIL:  {s}\n", .{d}) catch {};
    if (edata.hint()) |h| w.print("\tHINT:  {s}\n", .{h}) catch {};
    if (edata.context()) |c| w.print("\tCONTEXT:  {s}\n", .{c}) catch {};
    return w.buffered();
}

// ---------------------------------------------------------------------------
// ereport builder (PostgreSQL: errstart/errcode/errmsg/.../errfinish)
// ---------------------------------------------------------------------------

pub const Ereport = struct {
    edata: ErrorData,

    pub fn init(level: Level) Ereport {
        var self = Ereport{ .edata = .{} };
        self.edata.reset(level);
        // PostgreSQL default SQLSTATE by level.
        self.edata.sqlstate = switch (level) {
            .ERROR, .FATAL, .PANIC => Sqlstate.internal_error,
            .WARNING => makeSqlstate("01000"),
            else => Sqlstate.successful_completion,
        };
        return self;
    }

    pub fn errcode(self: *Ereport, sqlstate: Sqlstate) *Ereport {
        self.edata.sqlstate = sqlstate;
        return self;
    }

    pub fn errmsg(self: *Ereport, comptime fmt: []const u8, args: anytype) *Ereport {
        ErrorData.setField(&self.edata.message_buf, &self.edata.message_len, fmt, args);
        return self;
    }

    pub fn errdetail(self: *Ereport, comptime fmt: []const u8, args: anytype) *Ereport {
        ErrorData.setField(&self.edata.detail_buf, &self.edata.detail_len, fmt, args);
        return self;
    }

    pub fn errhint(self: *Ereport, comptime fmt: []const u8, args: anytype) *Ereport {
        ErrorData.setField(&self.edata.hint_buf, &self.edata.hint_len, fmt, args);
        return self;
    }

    pub fn errcontext(self: *Ereport, comptime fmt: []const u8, args: anytype) *Ereport {
        ErrorData.setField(&self.edata.context_buf, &self.edata.context_len, fmt, args);
        return self;
    }

    pub fn errposition(self: *Ereport, cursorpos: i32) *Ereport {
        self.edata.cursorpos = cursorpos;
        return self;
    }

    pub fn errtable(self: *Ereport, schema: ?[]const u8, table: ?[]const u8) *Ereport {
        self.edata.schema_name = schema;
        self.edata.table_name = table;
        return self;
    }

    pub fn errconstraint(self: *Ereport, schema: ?[]const u8, table: ?[]const u8, constraint: ?[]const u8) *Ereport {
        self.edata.schema_name = schema;
        self.edata.table_name = table;
        self.edata.constraint_name = constraint;
        return self;
    }

    /// `errfinish`: log/notify, and for ERROR/FATAL fill the thread-local
    /// record and return the error value. PANIC never returns.
    pub fn raise(self: *Ereport) PgError!void {
        const level = self.edata.elevel;
        if (level == .PANIC) {
            current_error_data = self.edata;
            error_data_valid = true;
            emitLogLine(&self.edata);
            panic_hook();
        }
        emitLogLine(&self.edata);
        if (@backingInt(level) >= @backingInt(Level.ERROR)) {
            current_error_data = self.edata;
            error_data_valid = true;
            return if (level == .FATAL) error.Fatal else error.PgError;
        }
        if (@backingInt(level) >= @backingInt(client_min_messages)) {
            if (notice_handler) |handler| handler(&self.edata);
        }
    }
};

// ---------------------------------------------------------------------------
// Convenience entry points (PostgreSQL: elog / ereport one-liners)
// ---------------------------------------------------------------------------

/// `elog(level, fmt, args)`: log/notify below ERROR; at ERROR/FATAL fill the
/// record and return the error. PANIC never returns.
pub fn elog(level: Level, comptime fmt: []const u8, args: anytype) PgError!void {
    var e = Ereport.init(level);
    _ = e.errmsg(fmt, args);
    return e.raise();
}

/// Raise a PostgreSQL ERROR with the given SQLSTATE. Returns the error value
/// for `return ereportError(...)` at ported call sites.
pub fn ereportError(sqlstate: Sqlstate, comptime fmt: []const u8, args: anytype) PgError {
    var e = Ereport.init(.ERROR);
    _ = e.errcode(sqlstate).errmsg(fmt, args);
    e.raise() catch |err| return err;
    unreachable;
}

/// Raise a PostgreSQL FATAL (session-ending). Returns `error.Fatal`.
pub fn ereportFatal(sqlstate: Sqlstate, comptime fmt: []const u8, args: anytype) PgError {
    var e = Ereport.init(.FATAL);
    _ = e.errcode(sqlstate).errmsg(fmt, args);
    e.raise() catch |err| return err;
    unreachable;
}

/// `ereport(PANIC, ...)`: log and abort the process; WAL recovery on
/// restart. Never returns.
pub fn ereportPanic(comptime fmt: []const u8, args: anytype) noreturn {
    var e = Ereport.init(.PANIC);
    _ = e.errmsg(fmt, args);
    e.raise() catch unreachable;
    unreachable;
}

/// Convert an allocator failure at a catch site into the PostgreSQL error
/// record (`ERROR: out of memory`, 53200), unless a record is already set.
pub fn noteOutOfMemory() void {
    if (error_data_valid) return;
    var e = Ereport.init(.ERROR);
    _ = e.errcode(.out_of_memory).errmsg("out of memory", .{});
    current_error_data = e.edata;
    error_data_valid = true;
    emitLogLine(&e.edata);
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

const Capture = struct {
    var buf: [8192]u8 = undefined;
    var len: usize = 0;
    var notices: usize = 0;
    fn sink(line: []const u8) void {
        @memcpy(buf[len..][0..line.len], line);
        len += line.len;
    }
    fn notice(_: *const ErrorData) void {
        notices += 1;
    }
    fn reset() void {
        len = 0;
        notices = 0;
    }
    fn text() []const u8 {
        return buf[0..len];
    }
};

test "ereportError fills ErrorData and returns error.PgError" {
    Capture.reset();
    log_sink = Capture.sink;
    defer log_sink = null;
    flushErrorState();

    const err = ereportError(.undefined_table, "relation \"{s}\" does not exist", .{"pgbench_accounts"});
    try testing.expectEqual(error.PgError, err);
    try testing.expect(hasCurrentError());
    const edata = currentError();
    try testing.expectEqual(Level.ERROR, edata.elevel);
    try testing.expect(edata.sqlstate.eql(Sqlstate.undefined_table));
    try testing.expectEqualStrings("42P01", edata.sqlstate.asSlice());
    try testing.expectEqualStrings("relation \"pgbench_accounts\" does not exist", edata.message());
    // Logged in PostgreSQL format.
    try testing.expect(std.mem.indexOf(u8, Capture.text(), "ERROR:  relation") != null);
    flushErrorState();
    try testing.expect(!hasCurrentError());
}

test "builder with detail/hint; FATAL returns error.Fatal" {
    Capture.reset();
    log_sink = Capture.sink;
    defer log_sink = null;

    var e = Ereport.init(.ERROR);
    const result = e.errcode(.unique_violation)
        .errmsg("duplicate key value violates unique constraint \"{s}\"", .{"pgbench_accounts_pkey"})
        .errdetail("Key (aid)=({d}) already exists.", .{42})
        .raise();
    try testing.expectError(error.PgError, result);
    try testing.expectEqualStrings("Key (aid)=(42) already exists.", currentError().detail().?);
    try testing.expect(std.mem.indexOf(u8, Capture.text(), "\tDETAIL:  Key (aid)=(42)") != null);
    flushErrorState();

    try testing.expectEqual(
        error.Fatal,
        ereportFatal(.admin_shutdown, "terminating connection due to administrator command", .{}),
    );
    try testing.expectEqual(Level.FATAL, currentError().elevel);
    flushErrorState();
}

test "below ERROR: elog logs/notifies and succeeds" {
    Capture.reset();
    log_sink = Capture.sink;
    notice_handler = Capture.notice;
    defer {
        log_sink = null;
        notice_handler = null;
    }
    try elog(.NOTICE, "table \"{s}\" does not exist, skipping", .{"pgbench_history"});
    try testing.expectEqual(@as(usize, 1), Capture.notices);
    // NOTICE is below default log_min_messages=WARNING: not logged.
    try testing.expectEqual(@as(usize, 0), Capture.len);
    try elog(.WARNING, "something odd: {d}", .{7});
    try testing.expect(std.mem.indexOf(u8, Capture.text(), "WARNING:  something odd: 7") != null);
}

test "log line format" {
    var edata = ErrorData{};
    edata.reset(.ERROR);
    ErrorData.setField(&edata.message_buf, &edata.message_len, "checkpoint starting: {s}", .{"immediate"});
    var buf: [1024]u8 = undefined;
    const line = formatLogLine(&buf, &edata);
    // YYYY-MM-DD HH:MM:SS.mmm UTC [pid:tid] ERROR:  message\n
    try testing.expect(line.len > 40);
    try testing.expectEqual(@as(u8, '-'), line[4]);
    try testing.expect(std.mem.indexOf(u8, line, " UTC [") != null);
    try testing.expect(std.mem.endsWith(u8, line, "] ERROR:  checkpoint starting: immediate\n"));
}

test "noteOutOfMemory sets 53200 once" {
    Capture.reset();
    log_sink = Capture.sink;
    defer log_sink = null;
    flushErrorState();
    noteOutOfMemory();
    try testing.expect(currentError().sqlstate.eql(Sqlstate.out_of_memory));
    try testing.expectEqualStrings("out of memory", currentError().message());
    flushErrorState();
}

test "sqlstate constants" {
    try testing.expectEqualStrings("23505", Sqlstate.unique_violation.asSlice());
    try testing.expectEqualStrings("57014", Sqlstate.query_canceled.asSlice());
    try testing.expect(makeSqlstate("XX000").eql(Sqlstate.internal_error));
    _ = builtin;
}
