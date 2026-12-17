//! Phase 2 stub QueryExecutor: just enough SQL to exercise the wire
//! protocol end to end before the parser/planner/executor land
//! (Phase 4). Recognized statements (case-insensitive, optional
//! trailing semicolon):
//!
//!   SELECT <integer> [AS alias]      one int4 row, tag "SELECT 1"
//!   SELECT version()                 one text row
//!   BEGIN / START TRANSACTION        tx status 'I' -> 'T'
//!   COMMIT / END, ROLLBACK           tx status -> 'I'
//!   SET [SESSION|LOCAL] name [=|TO] value | SET name TO DEFAULT
//!   SHOW name | SHOW ALL, RESET name | RESET ALL, DISCARD ALL
//!   empty / comment-only             EmptyQueryResponse
//!
//! Everything else is ErrorResponse 0A000 feature_not_supported.
//! An error inside an explicit transaction block moves the status to
//! 'E'; further statements (except COMMIT/ROLLBACK/END) then fail
//! with 25P02, as in PostgreSQL.
//!
//! Extended protocol: Parse stores the SQL text by statement name,
//! Bind creates a portal, Describe reports the row shape the stub
//! would produce, Execute runs the same classification as simple
//! query (without RowDescription, which Describe already sent).
//! Parameter substitution ($1, ...) is NOT implemented yet: Bind with
//! parameters is accepted and stored, but Execute of a portal with
//! parameters fails with 0A000. Result format codes other than text
//! (0) likewise fail at Execute with 0A000.

const std = @import("std");
const dispatch = @import("dispatch.zig");
const protocol = @import("../libpq/protocol.zig");
const elog = @import("../utils/error/elog.zig");
const guc = @import("../utils/misc/guc.zig");

const Allocator = std.mem.Allocator;
const PgError = elog.PgError;

const int4_oid: u32 = 23;
const text_oid: u32 = 25;

const Statement = struct {
    sql: []u8,
    param_types: []u32,
};

const Portal = struct {
    statement_name: []u8,
    param_count: usize,
    result_formats: []i16,
    executed: bool = false,
};

pub const StubExecutor = struct {
    alloc: Allocator,
    session: *guc.Session,
    user_name: []const u8 = "",
    database_name: []const u8 = "",
    status: protocol.TxStatus = .idle,
    statements: std.StringHashMapUnmanaged(Statement) = .empty,
    portals: std.StringHashMapUnmanaged(Portal) = .empty,

    pub fn init(alloc: Allocator, session: *guc.Session) StubExecutor {
        return .{ .alloc = alloc, .session = session };
    }

    pub fn deinit(self: *StubExecutor) void {
        var sit = self.statements.iterator();
        while (sit.next()) |entry| {
            self.alloc.free(entry.key_ptr.*);
            self.alloc.free(entry.value_ptr.sql);
            self.alloc.free(entry.value_ptr.param_types);
        }
        self.statements.deinit(self.alloc);
        var pit = self.portals.iterator();
        while (pit.next()) |entry| {
            self.alloc.free(entry.key_ptr.*);
            self.alloc.free(entry.value_ptr.statement_name);
            self.alloc.free(entry.value_ptr.result_formats);
        }
        self.portals.deinit(self.alloc);
    }

    pub fn executor(self: *StubExecutor) dispatch.QueryExecutor {
        return .{
            .ctx = self,
            .simpleQuery = simpleQuery,
            .parse = parse,
            .bind = bind,
            .describeStatement = describeStatement,
            .describePortal = describePortal,
            .execute = execute,
            .closeStatement = closeStatement,
            .closePortal = closePortal,
            .txStatus = txStatus,
            .terminate = terminate,
        };
    }

    // -- statement classification --------------------------------------

    const Classified = union(enum) {
        empty,
        select_int: struct { value: i64, alias: ?[]const u8 },
        select_version: struct { alias: ?[]const u8 },
        begin,
        commit,
        rollback,
        set: struct { name: []const u8, value: ?[]const u8 }, // null = DEFAULT
        show: struct { name: []const u8 }, // "all" = SHOW ALL
        reset: struct { name: []const u8 }, // "all" = RESET ALL
        discard_all,
        unsupported,
    };

    /// Classify one statement (no trailing semicolon needed). Slices
    /// borrow from `sql`.
    fn classify(sql_raw: []const u8) Classified {
        const sql = stripCommentsAndTrim(sql_raw);
        if (sql.len == 0) return .empty;
        var words = WordIter{ .text = sql };
        const first = words.next() orelse return .empty;

        if (eqlCi(first, "select")) {
            const second = words.next() orelse return .unsupported;
            if (eqlCi(second, "version()")) {
                return .{ .select_version = .{ .alias = parseAlias(&words) } };
            }
            const value = std.fmt.parseInt(i64, second, 10) catch return .unsupported;
            if (value < std.math.minInt(i32) or value > std.math.maxInt(i32)) return .unsupported;
            const alias = parseAlias(&words);
            if (words.next() != null) return .unsupported;
            return .{ .select_int = .{ .value = value, .alias = alias } };
        }
        if (eqlCi(first, "begin") or
            (eqlCi(first, "start") and eqlCi(words.next() orelse "", "transaction")))
            return .begin;
        if (eqlCi(first, "commit") or eqlCi(first, "end")) return .commit;
        if (eqlCi(first, "rollback")) return .rollback;
        if (eqlCi(first, "discard") and eqlCi(words.next() orelse "", "all")) return .discard_all;
        if (eqlCi(first, "show")) {
            const name = words.next() orelse return .unsupported;
            return .{ .show = .{ .name = name } };
        }
        if (eqlCi(first, "reset")) {
            const name = words.next() orelse return .unsupported;
            return .{ .reset = .{ .name = name } };
        }
        if (eqlCi(first, "set")) return classifySet(sql);
        return .unsupported;
    }

    fn classifySet(sql: []const u8) Classified {
        // SET [SESSION|LOCAL] name [=|TO] value...
        var rest = std.mem.trim(u8, sql[3..], " \t\r\n");
        if (startsWithWordCi(rest, "session")) {
            rest = std.mem.trim(u8, rest["session".len..], " \t\r\n");
        } else if (startsWithWordCi(rest, "local")) {
            // LOCAL is treated as SESSION by the stub (no real tx yet).
            rest = std.mem.trim(u8, rest["local".len..], " \t\r\n");
        }
        // Name: identifier, possibly quoted.
        var i: usize = 0;
        if (i < rest.len and rest[i] == '"') {
            i += 1;
            while (i < rest.len and rest[i] != '"') i += 1;
            if (i < rest.len) i += 1;
        } else {
            while (i < rest.len and (std.ascii.isAlphanumeric(rest[i]) or rest[i] == '_' or rest[i] == '.')) i += 1;
        }
        if (i == 0) return .unsupported;
        const name = std.mem.trim(u8, rest[0..i], "\"");
        rest = std.mem.trim(u8, rest[i..], " \t\r\n");
        if (rest.len > 0 and rest[0] == '=') {
            rest = std.mem.trim(u8, rest[1..], " \t\r\n");
        } else if (startsWithWordCi(rest, "to")) {
            rest = std.mem.trim(u8, rest[2..], " \t\r\n");
        }
        if (rest.len == 0) return .unsupported;
        if (eqlCi(rest, "default")) return .{ .set = .{ .name = name, .value = null } };
        return .{ .set = .{ .name = name, .value = rest } };
    }

    fn parseAlias(words: *WordIter) ?[]const u8 {
        const save = words.pos;
        const w = words.next() orelse return null;
        if (eqlCi(w, "as")) {
            return words.next();
        }
        // Bare alias only if it is a plain identifier.
        if (std.ascii.isAlphabetic(w[0]) or w[0] == '_') return w;
        words.pos = save;
        return null;
    }

    // -- execution ------------------------------------------------------

    /// Run one classified statement. `describe` controls whether
    /// RowDescription is written (simple query) or not (Execute).
    fn runOne(self: *StubExecutor, sql: []const u8, out: *protocol.Buffer, describe: bool) PgError!void {
        const stmt = classify(sql);
        // Failed-transaction gate (PostgreSQL 25P02).
        if (self.status == .failed_transaction) {
            switch (stmt) {
                .commit, .rollback => {},
                else => return elog.ereportError(
                    elog.Sqlstate.in_failed_sql_transaction,
                    "current transaction is aborted, commands ignored until end of transaction block",
                    .{},
                ),
            }
        }
        self.runClassified(stmt, sql, out, describe) catch |err| {
            if (self.status == .in_transaction) self.status = .failed_transaction;
            return err;
        };
    }

    fn runClassified(self: *StubExecutor, stmt: Classified, sql: []const u8, out: *protocol.Buffer, describe: bool) PgError!void {
        switch (stmt) {
            .empty => try protocol.emptyQueryResponse(out),
            .select_int => |s| {
                if (describe) try protocol.rowDescription(out, &.{.{
                    .name = s.alias orelse "?column?",
                    .type_oid = int4_oid,
                    .typlen = 4,
                }});
                var tmp: [24]u8 = undefined;
                const text = std.fmt.bufPrint(&tmp, "{d}", .{s.value}) catch unreachable;
                try protocol.dataRow(out, &.{text});
                try protocol.commandComplete(out, "SELECT 1");
            },
            .select_version => |s| {
                if (describe) try protocol.rowDescription(out, &.{.{
                    .name = s.alias orelse "version",
                    .type_oid = text_oid,
                    .typlen = -1,
                }});
                try protocol.dataRow(out, &.{"PostgreSQL 19.0 on x86_64-pc-linux-gnu (simplepg, Zig port)"});
                try protocol.commandComplete(out, "SELECT 1");
            },
            .begin => {
                if (self.status == .idle) self.status = .in_transaction;
                try protocol.commandComplete(out, "BEGIN");
            },
            .commit => {
                self.status = .idle;
                try protocol.commandComplete(out, "COMMIT");
            },
            .rollback => {
                self.status = .idle;
                try protocol.commandComplete(out, "ROLLBACK");
            },
            .set => |s| {
                try self.applySet(s.name, s.value, out);
                try protocol.commandComplete(out, "SET");
            },
            .show => |s| try self.runShow(s.name, out, describe),
            .reset => |s| {
                if (eqlCi(s.name, "all")) {
                    self.session.resetAll();
                } else {
                    self.session.reset(s.name) catch |err| return gucError(err, s.name);
                    try self.reportIfNeeded(s.name, out);
                }
                try protocol.commandComplete(out, "RESET");
            },
            .discard_all => {
                self.session.resetAll();
                self.status = .idle;
                try protocol.commandComplete(out, "DISCARD ALL");
            },
            .unsupported => return elog.ereportError(
                elog.Sqlstate.feature_not_supported,
                "statement not supported yet by simplepg stub executor: {s}",
                .{std.mem.trim(u8, sql, " \t\r\n;")},
            ),
        }
    }

    fn applySet(self: *StubExecutor, name: []const u8, value: ?[]const u8, out: *protocol.Buffer) PgError!void {
        if (value) |v| {
            self.session.set(name, v) catch |err| return gucError(err, name);
        } else {
            self.session.reset(name) catch |err| return gucError(err, name);
        }
        try self.reportIfNeeded(name, out);
    }

    /// ParameterStatus for GUC_REPORT variables, as PostgreSQL sends
    /// after SET (design/05 section 1).
    fn reportIfNeeded(self: *StubExecutor, name: []const u8, out: *protocol.Buffer) PgError!void {
        const def = guc.findDefinition(name) orelse return;
        if (!def.report) return;
        const value = self.session.show(def.name) catch return;
        defer self.alloc.free(value);
        const wire_name = if (std.mem.eql(u8, def.name, "datestyle"))
            "DateStyle"
        else if (std.mem.eql(u8, def.name, "timezone"))
            "TimeZone"
        else
            def.name;
        try protocol.parameterStatus(out, wire_name, value);
    }

    fn runShow(self: *StubExecutor, name: []const u8, out: *protocol.Buffer, describe: bool) PgError!void {
        if (eqlCi(name, "all")) {
            if (describe) try protocol.rowDescription(out, &.{
                .{ .name = "name", .type_oid = text_oid, .typlen = -1 },
                .{ .name = "setting", .type_oid = text_oid, .typlen = -1 },
                .{ .name = "description", .type_oid = text_oid, .typlen = -1 },
            });
            for (&guc.definitions) |*def| {
                const value = self.session.show(def.name) catch continue;
                defer self.alloc.free(value);
                try protocol.dataRow(out, &.{ def.name, value, def.short_desc });
            }
            try protocol.commandComplete(out, "SHOW");
            return;
        }
        const def = guc.findDefinition(name) orelse
            return elog.ereportError(elog.makeSqlstate("42704"), "unrecognized configuration parameter \"{s}\"", .{name});
        const value = self.session.show(def.name) catch |err| return gucError(err, name);
        defer self.alloc.free(value);
        if (describe) try protocol.rowDescription(out, &.{.{
            .name = def.name,
            .type_oid = text_oid,
            .typlen = -1,
        }});
        try protocol.dataRow(out, &.{value});
        try protocol.commandComplete(out, "SHOW");
    }

    fn gucError(err: guc.ParseError, name: []const u8) PgError {
        return switch (err) {
            error.UnknownVariable => elog.ereportError(
                elog.makeSqlstate("42704"),
                "unrecognized configuration parameter \"{s}\"",
                .{name},
            ),
            error.CannotChangeNow => elog.ereportError(
                elog.makeSqlstate("55P02"),
                "parameter \"{s}\" cannot be changed now",
                .{name},
            ),
            error.OutOfMemory => error.OutOfMemory,
            else => elog.ereportError(
                elog.makeSqlstate("22023"),
                "invalid value for parameter \"{s}\"",
                .{name},
            ),
        };
    }

    // -- QueryExecutor vtable -------------------------------------------

    fn simpleQuery(ctx: *anyopaque, sql: []const u8, out: *protocol.Buffer) PgError!dispatch.ExecOutcome {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        // Split into statements on ';' outside single quotes (the stub
        // has no other string contexts to worry about).
        var start: usize = 0;
        var in_quote = false;
        var i: usize = 0;
        var ran_any = false;
        while (i <= sql.len) : (i += 1) {
            if (i < sql.len and sql[i] == '\'') in_quote = !in_quote;
            if (i == sql.len or (sql[i] == ';' and !in_quote)) {
                const part = sql[start..i];
                start = i + 1;
                if (stripCommentsAndTrim(part).len == 0) continue;
                ran_any = true;
                try self.runOne(part, out, true);
            }
        }
        if (!ran_any) try protocol.emptyQueryResponse(out);
        return .complete;
    }

    fn parse(ctx: *anyopaque, msg: protocol.ParseMsg) PgError!void {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        const sql_copy = try self.alloc.dupe(u8, msg.query);
        errdefer self.alloc.free(sql_copy);
        const types_copy = try self.alloc.dupe(u32, msg.param_types);
        errdefer self.alloc.free(types_copy);
        const gop = try self.statements.getOrPut(self.alloc, msg.name);
        if (gop.found_existing) {
            self.alloc.free(gop.value_ptr.sql);
            self.alloc.free(gop.value_ptr.param_types);
        } else {
            gop.key_ptr.* = try self.alloc.dupe(u8, msg.name);
        }
        gop.value_ptr.* = .{ .sql = sql_copy, .param_types = types_copy };
    }

    fn bind(ctx: *anyopaque, msg: protocol.BindMsg) PgError!void {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        if (!self.statements.contains(msg.statement)) {
            return elog.ereportError(
                elog.makeSqlstate("26000"),
                "prepared statement \"{s}\" does not exist",
                .{msg.statement},
            );
        }
        const stmt_name = try self.alloc.dupe(u8, msg.statement);
        errdefer self.alloc.free(stmt_name);
        const formats = try self.alloc.dupe(i16, msg.result_formats);
        errdefer self.alloc.free(formats);
        const gop = try self.portals.getOrPut(self.alloc, msg.portal);
        if (gop.found_existing) {
            self.alloc.free(gop.value_ptr.statement_name);
            self.alloc.free(gop.value_ptr.result_formats);
        } else {
            gop.key_ptr.* = try self.alloc.dupe(u8, msg.portal);
        }
        gop.value_ptr.* = .{
            .statement_name = stmt_name,
            .param_count = msg.params.len,
            .result_formats = formats,
        };
    }

    fn describeShape(self: *StubExecutor, sql: []const u8, out: *protocol.Buffer) PgError!void {
        _ = self;
        switch (classify(sql)) {
            .select_int => |s| try protocol.rowDescription(out, &.{.{
                .name = s.alias orelse "?column?",
                .type_oid = int4_oid,
                .typlen = 4,
            }}),
            .select_version => |s| try protocol.rowDescription(out, &.{.{
                .name = s.alias orelse "version",
                .type_oid = text_oid,
                .typlen = -1,
            }}),
            .show => |s| {
                if (eqlCi(s.name, "all")) {
                    try protocol.rowDescription(out, &.{
                        .{ .name = "name", .type_oid = text_oid, .typlen = -1 },
                        .{ .name = "setting", .type_oid = text_oid, .typlen = -1 },
                        .{ .name = "description", .type_oid = text_oid, .typlen = -1 },
                    });
                } else if (guc.findDefinition(s.name)) |def| {
                    try protocol.rowDescription(out, &.{.{
                        .name = def.name,
                        .type_oid = text_oid,
                        .typlen = -1,
                    }});
                } else {
                    return elog.ereportError(elog.makeSqlstate("42704"), "unrecognized configuration parameter \"{s}\"", .{s.name});
                }
            },
            else => try protocol.noData(out),
        }
    }

    fn describeStatement(ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        const stmt = self.statements.get(name) orelse
            return elog.ereportError(elog.makeSqlstate("26000"), "prepared statement \"{s}\" does not exist", .{name});
        try protocol.parameterDescription(out, stmt.param_types);
        try self.describeShape(stmt.sql, out);
    }

    fn describePortal(ctx: *anyopaque, name: []const u8, out: *protocol.Buffer) PgError!void {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        const portal = self.portals.get(name) orelse
            return elog.ereportError(elog.makeSqlstate("34000"), "portal \"{s}\" does not exist", .{name});
        const stmt = self.statements.get(portal.statement_name) orelse
            return elog.ereportError(elog.makeSqlstate("26000"), "prepared statement \"{s}\" does not exist", .{portal.statement_name});
        try self.describeShape(stmt.sql, out);
    }

    fn execute(ctx: *anyopaque, portal_name: []const u8, max_rows: i32, out: *protocol.Buffer) PgError!dispatch.ExecOutcome {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        _ = max_rows; // stub results are single-row; limit never suspends
        const portal = self.portals.getPtr(portal_name) orelse
            return elog.ereportError(elog.makeSqlstate("34000"), "portal \"{s}\" does not exist", .{portal_name});
        if (portal.param_count > 0) {
            return elog.ereportError(
                elog.Sqlstate.feature_not_supported,
                "parameter substitution is not implemented yet by simplepg stub executor",
                .{},
            );
        }
        for (portal.result_formats) |f| {
            if (f != 0) return elog.ereportError(
                elog.Sqlstate.feature_not_supported,
                "binary result format is not implemented yet by simplepg stub executor",
                .{},
            );
        }
        const stmt = self.statements.get(portal.statement_name) orelse
            return elog.ereportError(elog.makeSqlstate("26000"), "prepared statement \"{s}\" does not exist", .{portal.statement_name});
        // Copy SQL: runOne may DISCARD/replace statements.
        const sql = try self.alloc.dupe(u8, stmt.sql);
        defer self.alloc.free(sql);
        try self.runOne(sql, out, false);
        portal.executed = true;
        return .complete;
    }

    fn closeStatement(ctx: *anyopaque, name: []const u8) void {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        if (self.statements.fetchRemove(name)) |kv| {
            self.alloc.free(kv.key);
            self.alloc.free(kv.value.sql);
            self.alloc.free(kv.value.param_types);
        }
    }

    fn closePortal(ctx: *anyopaque, name: []const u8) void {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        if (self.portals.fetchRemove(name)) |kv| {
            self.alloc.free(kv.key);
            self.alloc.free(kv.value.statement_name);
            self.alloc.free(kv.value.result_formats);
        }
    }

    fn txStatus(ctx: *anyopaque) protocol.TxStatus {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        return self.status;
    }

    fn terminate(ctx: *anyopaque) void {
        const self: *StubExecutor = @ptrCast(@alignCast(ctx));
        self.status = .idle; // implicit rollback of the stub tx
    }
};

// -- text helpers ---------------------------------------------------------

fn eqlCi(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

fn startsWithWordCi(text: []const u8, word: []const u8) bool {
    if (text.len < word.len) return false;
    if (!std.ascii.eqlIgnoreCase(text[0..word.len], word)) return false;
    if (text.len == word.len) return true;
    const c = text[word.len];
    return !(std.ascii.isAlphanumeric(c) or c == '_');
}

/// Trim whitespace/semicolons and drop leading -- line comments.
fn stripCommentsAndTrim(sql: []const u8) []const u8 {
    var s = std.mem.trim(u8, sql, " \t\r\n;");
    while (std.mem.startsWith(u8, s, "--")) {
        const nl = std.mem.indexOfScalar(u8, s, '\n') orelse return "";
        s = std.mem.trim(u8, s[nl + 1 ..], " \t\r\n;");
    }
    return s;
}

const WordIter = struct {
    text: []const u8,
    pos: usize = 0,

    fn next(self: *WordIter) ?[]const u8 {
        while (self.pos < self.text.len and
            std.mem.indexOfScalar(u8, " \t\r\n", self.text[self.pos]) != null) self.pos += 1;
        if (self.pos >= self.text.len) return null;
        const start = self.pos;
        while (self.pos < self.text.len and
            std.mem.indexOfScalar(u8, " \t\r\n;", self.text[self.pos]) == null) self.pos += 1;
        return self.text[start..self.pos];
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

const Fixture = struct {
    shared: guc.Shared,
    session: guc.Session,
    stub: StubExecutor,
    out: protocol.Buffer,

    fn init(self: *Fixture) void {
        self.shared = guc.Shared.init(testing.allocator);
        self.session = guc.Session.init(testing.allocator, &self.shared);
        self.stub = StubExecutor.init(testing.allocator, &self.session);
        self.out = protocol.Buffer.init(testing.allocator);
    }
    fn deinit(self: *Fixture) void {
        self.out.deinit();
        self.stub.deinit();
        self.session.deinit();
        self.shared.deinit();
    }
    fn query(self: *Fixture, sql: []const u8) PgError!void {
        self.out.clear();
        _ = try StubExecutor.simpleQuery(&self.stub, sql, &self.out);
    }
};

test "stub: SELECT int, BEGIN/COMMIT status, SHOW/SET" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var fx: Fixture = undefined;
    fx.init();
    defer fx.deinit();

    try fx.query("SELECT 42");
    try testing.expect(std.mem.indexOf(u8, fx.out.items(), "?column?") != null);
    try testing.expect(std.mem.indexOf(u8, fx.out.items(), "42") != null);
    try testing.expect(std.mem.indexOf(u8, fx.out.items(), "SELECT 1") != null);
    try testing.expectEqual(protocol.TxStatus.idle, fx.stub.status);

    try fx.query("begin");
    try testing.expectEqual(protocol.TxStatus.in_transaction, fx.stub.status);
    try fx.query("SHOW server_version");
    try testing.expect(std.mem.indexOf(u8, fx.out.items(), "19.0") != null);
    try fx.query("SET statement_timeout = 1234");
    try fx.query("show statement_timeout");
    try testing.expect(std.mem.indexOf(u8, fx.out.items(), "1234") != null);
    try fx.query("RESET statement_timeout");
    try fx.query("COMMIT");
    try testing.expectEqual(protocol.TxStatus.idle, fx.stub.status);
}

test "stub: error in tx -> failed status, 25P02 until ROLLBACK" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var fx: Fixture = undefined;
    fx.init();
    defer fx.deinit();

    // Error outside tx: stays idle.
    try testing.expectError(error.PgError, fx.query("SELECT * FROM t"));
    try testing.expectEqual(protocol.TxStatus.idle, fx.stub.status);

    try fx.query("BEGIN");
    try testing.expectError(error.PgError, fx.query("DELETE FROM t"));
    try testing.expectEqual(protocol.TxStatus.failed_transaction, fx.stub.status);
    try testing.expectError(error.PgError, fx.query("SELECT 1"));
    try testing.expect(std.mem.indexOf(u8, elog.currentError().sqlstate.asSlice(), "25P02") != null);
    elog.flushErrorState();
    try fx.query("ROLLBACK");
    try testing.expectEqual(protocol.TxStatus.idle, fx.stub.status);
    try fx.query("SELECT 1");
}

test "stub: extended parse/bind/describe/execute, params rejected" {
    elog.log_sink = struct {
        fn sink(_: []const u8) void {}
    }.sink;
    defer elog.log_sink = null;

    var fx: Fixture = undefined;
    fx.init();
    defer fx.deinit();
    const ex = fx.stub.executor();

    try ex.parse(ex.ctx, .{ .name = "s1", .query = "SELECT 7", .param_types = &.{} });
    try ex.bind(ex.ctx, .{
        .portal = "",
        .statement = "s1",
        .param_formats = &.{},
        .params = &.{},
        .result_formats = &.{},
    });
    fx.out.clear();
    try ex.describePortal(ex.ctx, "", &fx.out);
    try testing.expectEqual(@as(u8, 'T'), fx.out.items()[0]);
    fx.out.clear();
    _ = try ex.execute(ex.ctx, "", 0, &fx.out);
    try testing.expect(std.mem.indexOf(u8, fx.out.items(), "7") != null);
    try testing.expect(std.mem.indexOf(u8, fx.out.items(), "SELECT 1") != null);

    // Bind with a parameter: Execute must fail 0A000 (documented).
    try ex.bind(ex.ctx, .{
        .portal = "p2",
        .statement = "s1",
        .param_formats = &.{0},
        .params = &.{"1"},
        .result_formats = &.{},
    });
    fx.out.clear();
    try testing.expectError(error.PgError, ex.execute(ex.ctx, "p2", 0, &fx.out));
    try testing.expect(std.mem.indexOf(u8, elog.currentError().sqlstate.asSlice(), "0A000") != null);
    elog.flushErrorState();
}
