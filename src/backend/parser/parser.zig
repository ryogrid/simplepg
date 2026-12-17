// Port of: src/backend/parser (PostgreSQL 19.0) — Zig side of the
// flex/bison parser interface. Phase 0 stub: wraps the C entry point
// simplepg_parse() from gram.y. Phase 4 replaces the integer result
// with Zig-owned parse-tree nodes (design/07 section 4, option b).

const std = @import("std");

extern fn simplepg_parse(sql: [*:0]const u8, result: *c_long) c_int;

pub const ParseError = error{SyntaxError};

/// Parse one statement. Phase 0 grammar accepts only
/// "SELECT <integer> [;]" and returns the integer literal.
pub fn parse(sql: [:0]const u8) ParseError!i64 {
    var result: c_long = 0;
    if (simplepg_parse(sql.ptr, &result) != 0) return error.SyntaxError;
    return @intCast(result);
}

test "parser stub accepts SELECT integer" {
    try std.testing.expectEqual(@as(i64, 42), try parse("SELECT 42;"));
    try std.testing.expectEqual(@as(i64, 7), try parse("  select 7  "));
}

test "parser stub rejects garbage" {
    try std.testing.expectError(error.SyntaxError, parse("DROP TABLE t;"));
    try std.testing.expectError(error.SyntaxError, parse(""));
}
