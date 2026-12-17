//! GUC (Grand Unified Configuration) subset for simplepg.
//!
//! Reduced port of PostgreSQL's `src/backend/utils/misc/guc.c` per
//! design/01-architecture.md section 9: a static table of typed variables
//! (bool/int/string/enum) with name, default, and context
//! (internal/postmaster/sighup/user — PostgreSQL's PGC_INTERNAL /
//! PGC_POSTMASTER / PGC_SIGHUP / PGC_USERSET; PGC_SUSET and friends are
//! collapsed away because simplepg has no roles).
//!
//! Storage model for the threaded architecture
//! (design/01-architecture.md section 4.1): definitions are shared and
//! immutable; user-context values are per-session (one `Session` per
//! backend thread, reachable via the thread-local `current`); postmaster
//! and sighup values live in one shared table behind a mutex, so a
//! config reload (SIGHUP equivalent) is visible to all sessions at once.
//! Internal variables are read-only constants reported to clients.
//!
//! `SET`/`SHOW`/`RESET` value parsing and formatting follow PostgreSQL:
//! booleans accept on/off/true/false/yes/no/1/0, integers accept unit
//! suffixes (kB/MB/GB, ms/s/min/h/d) where the variable declares a unit,
//! enums are case-insensitive, strings may be single-quoted.
//!
//! Self-contained: depends only on std. Run `zig test guc.zig`.

const std = @import("std");
const assert = std.debug.assert;

/// Plain futex mutex (Zig 0.17 has no std.Thread.Mutex; duplicated in
/// miniature here so this module stays self-contained — the canonical
/// one is storage/lmgr/lwlock.zig's Mutex).
const Mutex = struct {
    state: std.atomic.Value(u32) = .init(0),
    fn lock(self: *Mutex) void {
        if (self.state.cmpxchgStrong(0, 1, .acquire, .monotonic) == null) return;
        while (self.state.swap(2, .acquire) != 0) {
            _ = std.os.linux.futex_3arg(@ptrCast(&self.state), .{ .cmd = .WAIT, .private = true }, 2);
        }
    }
    fn unlock(self: *Mutex) void {
        if (self.state.swap(0, .release) == 2) {
            _ = std.os.linux.futex_3arg(@ptrCast(&self.state), .{ .cmd = .WAKE, .private = true }, 1);
        }
    }
};

pub const Context = enum {
    /// PGC_INTERNAL: read-only, fixed at build/startup (server_version…).
    internal,
    /// PGC_POSTMASTER: settable only before/at server start.
    postmaster,
    /// PGC_SIGHUP: settable in config file, applied on reload; not SET.
    sighup,
    /// PGC_USERSET: settable per session with SET.
    user,
};

pub const VarType = enum { bool, int, string, enumeration };

pub const Unit = enum { none, kilobytes, megabytes, milliseconds, seconds };

pub const Value = union(VarType) {
    bool: bool,
    int: i64,
    string: []const u8,
    enumeration: []const u8, // canonical spelling from the options list
};

pub const Definition = struct {
    name: []const u8,
    vartype: VarType,
    context: Context,
    boot_val: Value,
    min: i64 = std.math.minInt(i64),
    max: i64 = std.math.maxInt(i64),
    options: []const []const u8 = &.{}, // enum only
    unit: Unit = .none,
    /// GUC_REPORT: sent to clients in ParameterStatus at startup / on SET.
    report: bool = false,
    short_desc: []const u8 = "",
};

/// The initial variable set (design/01-architecture.md section 9).
/// Order is alphabetical by name, as in PostgreSQL's tables.
pub const definitions = [_]Definition{
    .{ .name = "bgwriter_delay", .vartype = .int, .context = .sighup, .boot_val = .{ .int = 200 }, .min = 10, .max = 10000, .unit = .milliseconds, .short_desc = "Background writer sleep time between rounds." },
    .{ .name = "checkpoint_timeout", .vartype = .int, .context = .sighup, .boot_val = .{ .int = 300 }, .min = 30, .max = 86400, .unit = .seconds, .short_desc = "Sets the maximum time between automatic WAL checkpoints." },
    .{ .name = "client_encoding", .vartype = .string, .context = .user, .boot_val = .{ .string = "UTF8" }, .report = true, .short_desc = "Sets the client's character set encoding." },
    .{ .name = "datestyle", .vartype = .string, .context = .user, .boot_val = .{ .string = "ISO, MDY" }, .report = true, .short_desc = "Sets the display format for date and time values." },
    .{ .name = "fsync", .vartype = .bool, .context = .sighup, .boot_val = .{ .bool = true }, .short_desc = "Forces synchronization of updates to disk." },
    .{ .name = "integer_datetimes", .vartype = .bool, .context = .internal, .boot_val = .{ .bool = true }, .report = true, .short_desc = "Datetimes are integer based." },
    .{ .name = "listen_addresses", .vartype = .string, .context = .postmaster, .boot_val = .{ .string = "localhost" }, .short_desc = "Sets the host name or IP address(es) to listen to." },
    .{ .name = "lock_timeout", .vartype = .int, .context = .user, .boot_val = .{ .int = 0 }, .min = 0, .max = 2147483647, .unit = .milliseconds, .short_desc = "Sets the maximum allowed duration of any wait for a lock." },
    .{ .name = "log_min_messages", .vartype = .enumeration, .context = .sighup, .boot_val = .{ .enumeration = "warning" }, .options = &.{ "debug5", "debug4", "debug3", "debug2", "debug1", "info", "notice", "warning", "error", "log", "fatal", "panic" }, .short_desc = "Sets the message levels that are logged." },
    .{ .name = "max_connections", .vartype = .int, .context = .postmaster, .boot_val = .{ .int = 100 }, .min = 1, .max = 262143, .short_desc = "Sets the maximum number of concurrent connections." },
    .{ .name = "max_wal_size", .vartype = .int, .context = .sighup, .boot_val = .{ .int = 1024 }, .min = 2, .max = 2147483647, .unit = .megabytes, .short_desc = "Sets the WAL size that triggers a checkpoint." },
    .{ .name = "port", .vartype = .int, .context = .postmaster, .boot_val = .{ .int = 5432 }, .min = 1, .max = 65535, .short_desc = "Sets the TCP port the server listens on." },
    .{ .name = "search_path", .vartype = .string, .context = .user, .boot_val = .{ .string = "\"$user\", public" }, .short_desc = "Sets the schema search order for names that are not schema-qualified." },
    .{ .name = "server_encoding", .vartype = .string, .context = .internal, .boot_val = .{ .string = "UTF8" }, .report = true, .short_desc = "Shows the server (database) character set encoding." },
    .{ .name = "server_version", .vartype = .string, .context = .internal, .boot_val = .{ .string = "19.0" }, .report = true, .short_desc = "Shows the server version." },
    // Stored in kB (PostgreSQL stores 8kB pages; use-site converts).
    .{ .name = "shared_buffers", .vartype = .int, .context = .postmaster, .boot_val = .{ .int = 131072 }, .min = 16, .max = 1073741823, .unit = .kilobytes, .short_desc = "Sets the number of shared memory buffers used by the server." },
    .{ .name = "standard_conforming_strings", .vartype = .bool, .context = .user, .boot_val = .{ .bool = true }, .report = true, .short_desc = "Causes '...' strings to treat backslashes literally." },
    .{ .name = "statement_timeout", .vartype = .int, .context = .user, .boot_val = .{ .int = 0 }, .min = 0, .max = 2147483647, .unit = .milliseconds, .short_desc = "Sets the maximum allowed duration of any statement." },
    .{ .name = "synchronous_commit", .vartype = .enumeration, .context = .user, .boot_val = .{ .enumeration = "on" }, .options = &.{ "off", "local", "remote_write", "remote_apply", "on" }, .short_desc = "Sets the current transaction's synchronization level." },
    .{ .name = "timezone", .vartype = .string, .context = .user, .boot_val = .{ .string = "UTC" }, .report = true, .short_desc = "Sets the time zone for displaying and interpreting time stamps." },
    .{ .name = "unix_socket_directories", .vartype = .string, .context = .postmaster, .boot_val = .{ .string = "" }, .short_desc = "Sets the directories where Unix-domain sockets will be created." },
    .{ .name = "wal_buffers", .vartype = .int, .context = .postmaster, .boot_val = .{ .int = 1024 }, .min = -1, .max = 262143, .unit = .kilobytes, .short_desc = "Sets the number of disk-page buffers in shared memory for WAL." },
    // Fixed: no replication in scope (design/00-overview.md).
    .{ .name = "wal_level", .vartype = .enumeration, .context = .internal, .boot_val = .{ .enumeration = "minimal" }, .options = &.{ "minimal", "replica", "logical" }, .short_desc = "Sets the level of information written to the WAL." },
};

pub fn findDefinition(name: []const u8) ?*const Definition {
    for (&definitions) |*def| {
        if (std.ascii.eqlIgnoreCase(def.name, name)) return def;
    }
    return null;
}

fn indexOf(def: *const Definition) usize {
    return (@intFromPtr(def) - @intFromPtr(&definitions[0])) / @sizeOf(Definition);
}

// ---------------------------------------------------------------------------
// Value parsing / formatting (PostgreSQL SET/SHOW surface syntax)
// ---------------------------------------------------------------------------

pub const ParseError = error{
    InvalidValue,
    OutOfRange,
    UnknownVariable,
    CannotChangeNow, // context forbids changing it this way
    OutOfMemory,
};

pub fn parseBool(text: []const u8) ParseError!bool {
    const t = std.mem.trim(u8, text, " \t");
    const truthy = [_][]const u8{ "on", "true", "yes", "1", "t", "y" };
    const falsy = [_][]const u8{ "off", "false", "no", "0", "f", "n" };
    for (truthy) |v| if (std.ascii.eqlIgnoreCase(t, v)) return true;
    for (falsy) |v| if (std.ascii.eqlIgnoreCase(t, v)) return false;
    return error.InvalidValue;
}

/// Parse an integer with an optional unit suffix, converting into the
/// variable's base unit. PostgreSQL accepts e.g. '128MB' for
/// shared_buffers (base 8kB pages are handled by the caller-visible
/// kilobyte unit: values are stored in kB for shared_buffers/wal_buffers
/// — see note in definitions; page conversion happens at use site).
pub fn parseInt(def: *const Definition, text: []const u8) ParseError!i64 {
    var t = std.mem.trim(u8, text, " \t");
    // Split numeric prefix from unit suffix.
    var i: usize = 0;
    if (i < t.len and (t[i] == '-' or t[i] == '+')) i += 1;
    while (i < t.len and std.ascii.isDigit(t[i])) i += 1;
    if (i == 0 or (i == 1 and (t[0] == '-' or t[0] == '+')))
        return error.InvalidValue;
    const num = std.fmt.parseInt(i64, t[0..i], 10) catch return error.InvalidValue;
    const suffix = std.mem.trim(u8, t[i..], " \t");
    _ = &t;

    var value: i64 = num;
    if (suffix.len > 0) {
        value = try convertUnit(def.unit, num, suffix);
    }
    if (value < def.min or value > def.max) return error.OutOfRange;
    return value;
}

fn convertUnit(base: Unit, num: i64, suffix: []const u8) ParseError!i64 {
    // Factor of the given suffix relative to the variable's base unit,
    // as a rational mul/div to stay exact.
    const Suffix = struct { name: []const u8, mul: i64, div: i64 };
    const table: []const Suffix = switch (base) {
        .none => return error.InvalidValue,
        .kilobytes => &.{
            .{ .name = "kB", .mul = 1, .div = 1 },
            .{ .name = "MB", .mul = 1024, .div = 1 },
            .{ .name = "GB", .mul = 1024 * 1024, .div = 1 },
            .{ .name = "TB", .mul = 1024 * 1024 * 1024, .div = 1 },
        },
        .megabytes => &.{
            .{ .name = "kB", .mul = 1, .div = 1024 },
            .{ .name = "MB", .mul = 1, .div = 1 },
            .{ .name = "GB", .mul = 1024, .div = 1 },
            .{ .name = "TB", .mul = 1024 * 1024, .div = 1 },
        },
        .milliseconds => &.{
            .{ .name = "ms", .mul = 1, .div = 1 },
            .{ .name = "s", .mul = 1000, .div = 1 },
            .{ .name = "min", .mul = 60_000, .div = 1 },
            .{ .name = "h", .mul = 3_600_000, .div = 1 },
            .{ .name = "d", .mul = 86_400_000, .div = 1 },
        },
        .seconds => &.{
            .{ .name = "ms", .mul = 1, .div = 1000 },
            .{ .name = "s", .mul = 1, .div = 1 },
            .{ .name = "min", .mul = 60, .div = 1 },
            .{ .name = "h", .mul = 3600, .div = 1 },
            .{ .name = "d", .mul = 86400, .div = 1 },
        },
    };
    for (table) |s| {
        if (std.ascii.eqlIgnoreCase(suffix, s.name)) {
            const scaled = @mulWithOverflow(num, s.mul);
            if (scaled[1] != 0) return error.OutOfRange;
            if (@rem(scaled[0], s.div) != 0) return error.InvalidValue;
            return @divTrunc(scaled[0], s.div);
        }
    }
    return error.InvalidValue;
}

/// Strip one level of single quotes ('' escapes a quote), PostgreSQL
/// config-file / SET string syntax. Returns a slice of `text` when no
/// unescaping is needed, else an allocated copy the caller owns.
fn unquote(allocator: std.mem.Allocator, text: []const u8) ParseError![]const u8 {
    const t = std.mem.trim(u8, text, " \t");
    if (t.len < 2 or t[0] != '\'' or t[t.len - 1] != '\'') return t;
    const inner = t[1 .. t.len - 1];
    if (std.mem.indexOf(u8, inner, "''") == null) return inner;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var i: usize = 0;
    while (i < inner.len) {
        if (inner[i] == '\'' and i + 1 < inner.len and inner[i + 1] == '\'') {
            try out.append(allocator, '\'');
            i += 2;
        } else {
            try out.append(allocator, inner[i]);
            i += 1;
        }
    }
    return out.toOwnedSlice(allocator);
}

/// Parse a textual value for `def`. String results may allocate (only
/// when unescaping was needed); the caller dupes if it stores them.
/// String results are always freshly allocated; the caller owns them
/// (Session/Shared adopt them via ownValue).
pub fn parseValue(allocator: std.mem.Allocator, def: *const Definition, text: []const u8) ParseError!Value {
    const t = try unquote(allocator, text);
    defer if (t.ptr != text.ptr and !isSubslice(text, t)) allocator.free(t);
    return switch (def.vartype) {
        .bool => .{ .bool = try parseBool(t) },
        .int => .{ .int = try parseInt(def, t) },
        .string => .{ .string = try allocator.dupe(u8, t) },
        .enumeration => blk: {
            for (def.options) |opt| {
                if (std.ascii.eqlIgnoreCase(t, opt))
                    break :blk .{ .enumeration = opt };
            }
            return error.InvalidValue;
        },
    };
}

fn isSubslice(haystack: []const u8, needle: []const u8) bool {
    const h = @intFromPtr(haystack.ptr);
    const n = @intFromPtr(needle.ptr);
    return n >= h and n + needle.len <= h + haystack.len;
}

/// Format a value the way SHOW does. Caller owns the result.
pub fn formatValue(allocator: std.mem.Allocator, def: *const Definition, value: Value) ![]u8 {
    return switch (value) {
        .bool => |b| allocator.dupe(u8, if (b) "on" else "off"),
        .string => |s| allocator.dupe(u8, s),
        .enumeration => |s| allocator.dupe(u8, s),
        .int => |n| switch (def.unit) {
            .kilobytes => formatMemory(allocator, n), // n in kB
            .megabytes => formatMemory(allocator, n * 1024),
            .milliseconds, .seconds, .none => std.fmt.allocPrint(allocator, "{d}", .{n}),
        },
    };
}

fn formatMemory(allocator: std.mem.Allocator, kb: i64) ![]u8 {
    if (kb != 0 and @rem(kb, 1024 * 1024) == 0)
        return std.fmt.allocPrint(allocator, "{d}GB", .{@divTrunc(kb, 1024 * 1024)});
    if (kb != 0 and @rem(kb, 1024) == 0)
        return std.fmt.allocPrint(allocator, "{d}MB", .{@divTrunc(kb, 1024)});
    return std.fmt.allocPrint(allocator, "{d}kB", .{kb});
}

// ---------------------------------------------------------------------------
// Shared (postmaster/sighup) values + per-session values
// ---------------------------------------------------------------------------

/// Process-wide values for postmaster/sighup/internal variables.
/// Initialized from boot values; config file application and reload
/// write here under the mutex.
pub const Shared = struct {
    mutex: Mutex = .{},
    values: [definitions.len]Value = bootValues(),
    /// Owned string copies for values replaced via config (leaked on
    /// replace is acceptable for config-scale churn; freed at deinit).
    owned: std.ArrayList([]const u8) = .empty,
    allocator: std.mem.Allocator,

    fn bootValues() [definitions.len]Value {
        var vals: [definitions.len]Value = undefined;
        for (definitions, 0..) |def, i| vals[i] = def.boot_val;
        return vals;
    }

    pub fn init(allocator: std.mem.Allocator) Shared {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Shared) void {
        for (self.owned.items) |s| self.allocator.free(s);
        self.owned.deinit(self.allocator);
    }

    pub fn get(self: *Shared, def: *const Definition) Value {
        self.mutex.lock();
        defer self.mutex.unlock();
        return self.values[indexOf(def)];
    }

    /// Apply one config-file / command-line setting. `starting` is true
    /// before the server starts accepting connections (postmaster
    /// variables may still change); on reload it is false and postmaster
    /// variables are rejected, as in PostgreSQL.
    pub fn applyConfigValue(self: *Shared, name: []const u8, text: []const u8, starting: bool) ParseError!void {
        const def = findDefinition(name) orelse return error.UnknownVariable;
        switch (def.context) {
            .internal => return error.CannotChangeNow,
            .postmaster => if (!starting) return error.CannotChangeNow,
            .sighup, .user => {},
        }
        const parsed = try parseValue(self.allocator, def, text);
        self.mutex.lock();
        defer self.mutex.unlock();
        self.values[indexOf(def)] = try self.ownValue(parsed);
    }

    fn ownValue(self: *Shared, value: Value) ParseError!Value {
        switch (value) {
            .string => |s| {
                try self.owned.append(self.allocator, s);
                return value;
            },
            else => return value,
        }
    }
};

/// Per-backend-session GUC state. User-context values live here;
/// postmaster/sighup/internal values are read through to `shared`.
pub const Session = struct {
    allocator: std.mem.Allocator,
    shared: *Shared,
    values: [definitions.len]Value,
    owned: std.ArrayList([]const u8) = .empty,

    pub fn init(allocator: std.mem.Allocator, shared: *Shared) Session {
        var self: Session = .{
            .allocator = allocator,
            .shared = shared,
            .values = undefined,
        };
        // Seed user variables from the shared table (config-file values
        // for user variables act as the session default, as in PG).
        shared.mutex.lock();
        defer shared.mutex.unlock();
        for (definitions, 0..) |def, i| {
            self.values[i] = if (def.context == .user)
                shared.values[i]
            else
                def.boot_val;
        }
        return self;
    }

    pub fn deinit(self: *Session) void {
        for (self.owned.items) |s| self.allocator.free(s);
        self.owned.deinit(self.allocator);
    }

    pub fn get(self: *Session, def: *const Definition) Value {
        if (def.context == .user) return self.values[indexOf(def)];
        return self.shared.get(def);
    }

    pub fn getByName(self: *Session, name: []const u8) ParseError!Value {
        const def = findDefinition(name) orelse return error.UnknownVariable;
        return self.get(def);
    }

    pub fn getBool(self: *Session, name: []const u8) bool {
        return (self.getByName(name) catch unreachable).bool; // caller uses known names
    }

    pub fn getInt(self: *Session, name: []const u8) i64 {
        return (self.getByName(name) catch unreachable).int;
    }

    pub fn getString(self: *Session, name: []const u8) []const u8 {
        const v = self.getByName(name) catch unreachable;
        return switch (v) {
            .string => |s| s,
            .enumeration => |s| s,
            else => unreachable,
        };
    }

    /// SET name = value. Only user-context variables may be SET.
    pub fn set(self: *Session, name: []const u8, text: []const u8) ParseError!void {
        const def = findDefinition(name) orelse return error.UnknownVariable;
        if (def.context != .user) return error.CannotChangeNow;
        const parsed = try parseValue(self.allocator, def, text);
        self.values[indexOf(def)] = try self.ownValue(parsed);
    }

    /// SET with an already-typed value (startup packet parameters arrive
    /// as strings too; this is for internal callers).
    pub fn setValue(self: *Session, name: []const u8, value: Value) ParseError!void {
        const def = findDefinition(name) orelse return error.UnknownVariable;
        if (def.context != .user) return error.CannotChangeNow;
        assert(std.meta.activeTag(value) == def.vartype);
        self.values[indexOf(def)] = try self.ownValue(value);
    }

    /// RESET name: back to the config/boot default.
    pub fn reset(self: *Session, name: []const u8) ParseError!void {
        const def = findDefinition(name) orelse return error.UnknownVariable;
        if (def.context != .user) return error.CannotChangeNow;
        self.values[indexOf(def)] = self.shared.get(def);
    }

    /// RESET ALL.
    pub fn resetAll(self: *Session) void {
        for (&definitions) |*def| {
            if (def.context == .user)
                self.values[indexOf(def)] = self.shared.get(def);
        }
    }

    /// SHOW name. Caller owns the formatted string.
    pub fn show(self: *Session, name: []const u8) ParseError![]u8 {
        const def = findDefinition(name) orelse return error.UnknownVariable;
        return formatValue(self.allocator, def, self.get(def));
    }

    fn ownValue(self: *Session, value: Value) ParseError!Value {
        switch (value) {
            .string => |s| {
                try self.owned.append(self.allocator, s);
                return value;
            },
            else => return value,
        }
    }
};

/// The calling backend thread's session (design/01 section 4.1).
pub threadlocal var current: ?*Session = null;

// ---------------------------------------------------------------------------
// Config file parser (postgresql.conf subset)
// ---------------------------------------------------------------------------

pub const ConfigError = struct {
    line: usize,
    err: ParseError,
};

/// Apply a whole postgresql.conf-format text to `shared`.
/// Syntax subset: `name = value`, `name value`, `#` comments,
/// single-quoted strings with '' escaping. `include` directives are not
/// supported yet. On error, returns the 1-based line number via
/// `err_out` and stops (settings before the error remain applied,
/// matching PostgreSQL's reload behavior closely enough for Phase 1;
/// startup treats any error as fatal).
pub fn applyConfigText(shared: *Shared, text: []const u8, starting: bool, err_out: ?*ConfigError) ParseError!void {
    var lines = std.mem.splitScalar(u8, text, '\n');
    var lineno: usize = 0;
    while (lines.next()) |raw_line| {
        lineno += 1;
        const line = stripComment(raw_line);
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (trimmed.len == 0) continue;

        // name [=] value
        var i: usize = 0;
        while (i < trimmed.len and (std.ascii.isAlphanumeric(trimmed[i]) or trimmed[i] == '_' or trimmed[i] == '.')) i += 1;
        if (i == 0) {
            if (err_out) |e| e.* = .{ .line = lineno, .err = error.InvalidValue };
            return error.InvalidValue;
        }
        const name = trimmed[0..i];
        var rest = std.mem.trimStart(u8, trimmed[i..], " \t");
        if (rest.len > 0 and rest[0] == '=') {
            rest = std.mem.trimStart(u8, rest[1..], " \t");
        }
        if (rest.len == 0) {
            if (err_out) |e| e.* = .{ .line = lineno, .err = error.InvalidValue };
            return error.InvalidValue;
        }
        shared.applyConfigValue(name, rest, starting) catch |err| {
            if (err_out) |e| e.* = .{ .line = lineno, .err = err };
            return err;
        };
    }
}

/// Remove a `#` comment that is outside single quotes.
fn stripComment(line: []const u8) []const u8 {
    var in_quote = false;
    var i: usize = 0;
    while (i < line.len) : (i += 1) {
        switch (line[i]) {
            '\'' => {
                if (in_quote and i + 1 < line.len and line[i + 1] == '\'') {
                    i += 1; // escaped quote
                } else {
                    in_quote = !in_quote;
                }
            },
            '#' => if (!in_quote) return line[0..i],
            else => {},
        }
    }
    return line;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

const testing = std.testing;

test "definitions are alphabetical and findable" {
    for (definitions[0 .. definitions.len - 1], definitions[1..]) |a, b| {
        try testing.expect(std.mem.order(u8, a.name, b.name) == .lt);
    }
    try testing.expect(findDefinition("PORT") != null);
    try testing.expect(findDefinition("TimeZone") != null);
    try testing.expect(findDefinition("no_such_guc") == null);
}

test "bool parsing forms" {
    for ([_][]const u8{ "on", "ON", "true", "yes", "1", "t" }) |s|
        try testing.expect(try parseBool(s));
    for ([_][]const u8{ "off", "false", "no", "0", "f" }) |s|
        try testing.expect(!try parseBool(s));
    try testing.expectError(error.InvalidValue, parseBool("maybe"));
}

test "int parsing with units and range" {
    const sb = findDefinition("shared_buffers").?;
    try testing.expectEqual(@as(i64, 131072), try parseInt(sb, "128MB")); // kB
    try testing.expectEqual(@as(i64, 16384), try parseInt(sb, "16384"));
    try testing.expectError(error.OutOfRange, parseInt(sb, "1"));
    const st = findDefinition("statement_timeout").?;
    try testing.expectEqual(@as(i64, 5000), try parseInt(st, "5s"));
    try testing.expectEqual(@as(i64, 120000), try parseInt(st, "2min"));
    const port = findDefinition("port").?;
    try testing.expectError(error.InvalidValue, parseInt(port, "5432MB"));
    try testing.expectError(error.OutOfRange, parseInt(port, "70000"));
}

test "session SET/SHOW/RESET and context enforcement" {
    var shared = Shared.init(testing.allocator);
    defer shared.deinit();
    var session = Session.init(testing.allocator, &shared);
    defer session.deinit();

    // Defaults.
    try testing.expectEqualStrings("19.0", session.getString("server_version"));
    try testing.expectEqualStrings("UTF8", session.getString("server_encoding"));
    try testing.expectEqual(@as(i64, 5432), session.getInt("port"));
    {
        const shown = try session.show("shared_buffers");
        defer testing.allocator.free(shown);
        try testing.expectEqualStrings("128MB", shown);
    }

    // SET user variable, SHOW reflects it.
    try session.set("statement_timeout", "5s");
    try testing.expectEqual(@as(i64, 5000), session.getInt("statement_timeout"));
    try session.set("synchronous_commit", "OFF");
    try testing.expectEqualStrings("off", session.getString("synchronous_commit"));
    try session.set("search_path", "'public, pg_catalog'");
    try testing.expectEqualStrings("public, pg_catalog", session.getString("search_path"));

    // RESET restores default.
    try session.reset("statement_timeout");
    try testing.expectEqual(@as(i64, 0), session.getInt("statement_timeout"));

    // Context enforcement.
    try testing.expectError(error.CannotChangeNow, session.set("port", "5433"));
    try testing.expectError(error.CannotChangeNow, session.set("fsync", "off"));
    try testing.expectError(error.CannotChangeNow, session.set("server_version", "1.0"));
    try testing.expectError(error.CannotChangeNow, session.set("wal_level", "replica"));
    try testing.expectError(error.UnknownVariable, session.set("bogus", "1"));
    try testing.expectError(error.InvalidValue, session.set("synchronous_commit", "sometimes"));
}

test "sessions are isolated; sighup reload is shared" {
    var shared = Shared.init(testing.allocator);
    defer shared.deinit();
    var s1 = Session.init(testing.allocator, &shared);
    defer s1.deinit();
    var s2 = Session.init(testing.allocator, &shared);
    defer s2.deinit();

    try s1.set("statement_timeout", "1000");
    try testing.expectEqual(@as(i64, 0), s2.getInt("statement_timeout"));

    // Reload changes sighup var for both sessions.
    try shared.applyConfigValue("fsync", "off", false);
    try testing.expect(!s1.getBool("fsync"));
    try testing.expect(!s2.getBool("fsync"));

    // Postmaster var cannot change on reload, can at startup.
    try testing.expectError(error.CannotChangeNow, shared.applyConfigValue("port", "5433", false));
    try shared.applyConfigValue("port", "5433", true);
    try testing.expectEqual(@as(i64, 5433), s1.getInt("port"));
}

test "config file parsing" {
    var shared = Shared.init(testing.allocator);
    defer shared.deinit();
    const conf =
        \\# comment line
        \\port = 5544
        \\listen_addresses = 'localhost, 127.0.0.1'  # trailing comment
        \\shared_buffers = 256MB
        \\fsync = off
        \\log_min_messages = debug1
        \\statement_timeout 2s
        \\search_path = 'it''s, public'
        \\
    ;
    try applyConfigText(&shared, conf, true, null);
    var session = Session.init(testing.allocator, &shared);
    defer session.deinit();
    try testing.expectEqual(@as(i64, 5544), session.getInt("port"));
    try testing.expectEqualStrings("localhost, 127.0.0.1", session.getString("listen_addresses"));
    try testing.expectEqual(@as(i64, 262144), session.getInt("shared_buffers"));
    try testing.expect(!session.getBool("fsync"));
    try testing.expectEqualStrings("debug1", session.getString("log_min_messages"));
    // User var from config seeds the session default.
    try testing.expectEqual(@as(i64, 2000), session.getInt("statement_timeout"));
    try testing.expectEqualStrings("it's, public", session.getString("search_path"));
    // RESET returns to the config value, not the boot value.
    try session.set("statement_timeout", "1");
    try session.reset("statement_timeout");
    try testing.expectEqual(@as(i64, 2000), session.getInt("statement_timeout"));
}

test "config file error reports line" {
    var shared = Shared.init(testing.allocator);
    defer shared.deinit();
    var cerr: ConfigError = undefined;
    const conf = "port = 5432\nbogus_guc = 1\n";
    try testing.expectError(error.UnknownVariable, applyConfigText(&shared, conf, true, &cerr));
    try testing.expectEqual(@as(usize, 2), cerr.line);
}

test "show formatting" {
    var shared = Shared.init(testing.allocator);
    defer shared.deinit();
    var session = Session.init(testing.allocator, &shared);
    defer session.deinit();
    const cases = [_][2][]const u8{
        .{ "fsync", "on" },
        .{ "integer_datetimes", "on" },
        .{ "max_wal_size", "1GB" },
        .{ "wal_level", "minimal" },
        .{ "datestyle", "ISO, MDY" },
        .{ "timezone", "UTC" },
    };
    for (cases) |c| {
        const shown = try session.show(c[0]);
        defer testing.allocator.free(shown);
        try testing.expectEqualStrings(c[1], shown);
    }
}
