// Port of: src/backend/parser (PostgreSQL 19.0) — Zig side of the
// flex/bison parser interface (design/04 section 2, design/07 §4).
// Bison actions construct Zig-owned raw parse tree nodes
// (nodes/parsenodes.zig) in a per-query arena through the sp_* C ABI
// constructors; this file owns the entry point and error reporting.

const std = @import("std");
const parsenodes = @import("../nodes/parsenodes.zig");

pub const Node = parsenodes.Node;
pub const ParseCtx = parsenodes.ParseCtx;

extern fn simplepg_parse(sql: [*:0]const u8, ctx: *ParseCtx) c_int;

pub const ParseError = error{SyntaxError};

/// Result of a successful parse: the statement list (possibly empty
/// for an empty/comment-only query string, as in PostgreSQL).
pub const ParseResult = struct {
    stmts: []const *Node,
};

/// Error detail for a failed parse, mirroring PostgreSQL's
/// syntax_error ereport: message plus 1-based byte position.
pub const SyntaxErrorInfo = struct {
    message: []const u8,
    /// 1-based byte offset of the offending token; 0 if unknown.
    position: i32,
};

/// Parse a possibly multi-statement SQL string into raw parse trees
/// allocated in `arena` (the caller owns the arena and must keep it
/// alive while using the trees). On syntax error, returns
/// error.SyntaxError and, if `err_info` is non-null, fills it.
pub fn parseStmts(
    arena: std.mem.Allocator,
    sql: [:0]const u8,
    err_info: ?*SyntaxErrorInfo,
) ParseError!ParseResult {
    var ctx = ParseCtx{ .arena = arena };
    if (simplepg_parse(sql.ptr, &ctx) != 0) {
        if (err_info) |info| {
            info.* = .{
                .message = arena.dupe(u8, ctx.errMessage()) catch "syntax error",
                .position = ctx.err_pos,
            };
        }
        return error.SyntaxError;
    }
    return .{ .stmts = ctx.stmts.items };
}

/// Compatibility shim for the Phase 0 self-check in main.zig, which
/// expects parse("SELECT 1;") == 1. New code should use parseStmts.
pub fn parse(sql: [:0]const u8) ParseError!i64 {
    var arena_state = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena_state.deinit();
    const result = try parseStmts(arena_state.allocator(), sql, null);
    if (result.stmts.len != 1) return error.SyntaxError;
    const stmt = result.stmts[0];
    if (stmt.* != .select_stmt) return error.SyntaxError;
    const targets = stmt.select_stmt.target_list;
    if (targets.len != 1) return error.SyntaxError;
    const val = targets[0].res_target.val orelse return error.SyntaxError;
    if (val.* != .a_const or val.a_const.val != .ival)
        return error.SyntaxError;
    return val.a_const.val.ival;
}

// ---------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------

const testing = std.testing;

fn parseOk(arena: std.mem.Allocator, sql: [:0]const u8) ![]const *Node {
    var info: SyntaxErrorInfo = undefined;
    const result = parseStmts(arena, sql, &info) catch |err| {
        std.debug.print("parse failed for \"{s}\": {s} at {d}\n", .{
            sql, info.message, info.position,
        });
        return err;
    };
    return result.stmts;
}

test "parser: SELECT basics" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const stmts = try parseOk(arena, "SELECT 42;");
    try testing.expectEqual(@as(usize, 1), stmts.len);
    const sel = stmts[0].select_stmt;
    try testing.expectEqual(@as(usize, 1), sel.target_list.len);
    try testing.expectEqual(@as(i64, 42), sel.target_list[0].res_target.val.?.a_const.val.ival);

    const stmts2 = try parseOk(arena, "SELECT DISTINCT a, t.b AS c, count(*) FROM t JOIN u ON t.id = u.id " ++
        "WHERE a > 1 AND b IS NOT NULL GROUP BY a HAVING count(*) > 2 " ++
        "ORDER BY a DESC NULLS LAST LIMIT 10 OFFSET 5");
    const sel2 = stmts2[0].select_stmt;
    try testing.expect(sel2.distinct);
    try testing.expectEqual(@as(usize, 3), sel2.target_list.len);
    try testing.expectEqualStrings("c", sel2.target_list[1].res_target.name.?);
    try testing.expectEqual(@as(usize, 1), sel2.from_clause.len);
    try testing.expect(sel2.from_clause[0].* == .join_expr);
    try testing.expect(sel2.where_clause != null);
    try testing.expectEqual(@as(usize, 1), sel2.group_clause.len);
    try testing.expect(sel2.having_clause != null);
    try testing.expectEqual(@as(usize, 1), sel2.sort_clause.len);
    try testing.expect(sel2.limit_count != null);
    try testing.expect(sel2.limit_offset != null);
}

test "parser: pgbench -i statements" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // Exact statement shapes issued by pgbench -i (REL_19_0 pgbench.c,
    // default init steps dtgvp).
    const drop = try parseOk(arena, "DROP TABLE IF EXISTS pgbench_accounts, pgbench_branches, " ++
        "pgbench_history, pgbench_tellers");
    try testing.expectEqual(@as(usize, 4), drop[0].drop_stmt.objects.len);
    try testing.expect(drop[0].drop_stmt.if_exists);

    const create = try parseOk(arena, "CREATE TABLE pgbench_branches (bid int NOT NULL, " ++
        "bbalance int, filler char(88)) WITH (fillfactor=100)");
    const cs = create[0].create_stmt;
    try testing.expectEqualStrings("pgbench_branches", cs.relation.relname);
    try testing.expectEqual(@as(usize, 3), cs.table_elts.len);
    try testing.expectEqualStrings("int4", cs.table_elts[0].column_def.type_name.names[0]);
    try testing.expectEqual(@as(usize, 1), cs.table_elts[0].column_def.constraints.len);
    try testing.expectEqualStrings("bpchar", cs.table_elts[2].column_def.type_name.names[0]);
    try testing.expectEqual(@as(usize, 1), cs.options.len);

    _ = try parseOk(arena, "CREATE TABLE pgbench_accounts (aid bigint NOT NULL, " ++
        "bid int, abalance int, filler char(84)) WITH (fillfactor=100)");
    _ = try parseOk(arena, "CREATE TABLE pgbench_history (tid int, bid int, aid bigint, " ++
        "delta int, mtime timestamp)");

    const trunc = try parseOk(arena, "TRUNCATE TABLE pgbench_branches, pgbench_tellers, " ++
        "pgbench_accounts, pgbench_history");
    try testing.expectEqual(@as(usize, 4), trunc[0].truncate_stmt.relations.len);

    const copy = try parseOk(arena, "copy pgbench_branches from stdin with (freeze on)");
    try testing.expect(copy[0].copy_stmt.is_from);
    try testing.expect(copy[0].copy_stmt.filename == null);
    try testing.expectEqual(@as(usize, 1), copy[0].copy_stmt.options.len);
    try testing.expectEqualStrings("freeze", copy[0].copy_stmt.options[0].def_elem.defname);

    const vac = try parseOk(arena, "VACUUM ANALYZE pgbench_branches");
    try testing.expect(vac[0].vacuum_stmt.vacuum);
    try testing.expect(vac[0].vacuum_stmt.analyze);

    const alter = try parseOk(arena, "ALTER TABLE pgbench_branches ADD PRIMARY KEY (bid)");
    const cmd = alter[0].alter_table_stmt.cmds[0].alter_table_cmd;
    try testing.expectEqual(.add_primary_key, cmd.subtype);
    try testing.expectEqualStrings("bid", cmd.def.?.constraint.keys[0]);

    // Extended-protocol relkind check before COPY.
    _ = try parseOk(arena, "SELECT relkind FROM pg_catalog.pg_class " ++
        "WHERE oid=$1::pg_catalog.regclass");
}

test "parser: pgbench TPC-B script" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const script =
        \\BEGIN;
        \\UPDATE pgbench_accounts SET abalance = abalance + 123 WHERE aid = 456;
        \\SELECT abalance FROM pgbench_accounts WHERE aid = 456;
        \\UPDATE pgbench_tellers SET tbalance = tbalance + 123 WHERE tid = 7;
        \\UPDATE pgbench_branches SET bbalance = bbalance + 123 WHERE bid = 3;
        \\INSERT INTO pgbench_history (tid, bid, aid, delta, mtime) VALUES (7, 3, 456, 123, CURRENT_TIMESTAMP);
        \\END;
    ;
    const stmts = try parseOk(arena, script);
    try testing.expectEqual(@as(usize, 7), stmts.len);
    try testing.expectEqual(.begin, stmts[0].transaction_stmt.kind);
    try testing.expect(stmts[1].* == .update_stmt);
    try testing.expect(stmts[2].* == .select_stmt);
    try testing.expect(stmts[5].* == .insert_stmt);
    try testing.expectEqual(@as(usize, 5), stmts[5].insert_stmt.cols.len);
    try testing.expectEqual(@as(usize, 1), stmts[5].insert_stmt.values.len);
    try testing.expectEqual(.commit, stmts[6].transaction_stmt.kind);

    // Prepared/extended form with parameters.
    _ = try parseOk(arena, "UPDATE pgbench_accounts SET abalance = abalance + $1 WHERE aid = $2");
}

test "parser: DML and DDL coverage" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const ins = try parseOk(arena, "INSERT INTO t (a, b) VALUES (1, 'x'), (2, 'y') RETURNING a");
    try testing.expectEqual(@as(usize, 2), ins[0].insert_stmt.values.len);
    try testing.expectEqual(@as(usize, 1), ins[0].insert_stmt.returning_list.len);

    _ = try parseOk(arena, "INSERT INTO t SELECT * FROM u WHERE x IN (1, 2, 3)");
    _ = try parseOk(arena, "DELETE FROM t USING u WHERE t.id = u.id AND t.x BETWEEN 1 AND 10");
    _ = try parseOk(arena, "CREATE UNIQUE INDEX IF NOT EXISTS idx ON t USING btree (a DESC, b)");
    _ = try parseOk(arena, "CREATE INDEX ON t (lower(name)) WHERE a > 0");
    _ = try parseOk(arena, "CREATE TABLE t (id int PRIMARY KEY, name varchar(32) NOT NULL " ++
        "DEFAULT 'x', val double precision, ts timestamptz, " ++
        "CONSTRAINT uq UNIQUE (name))");
    _ = try parseOk(arena, "CREATE DATABASE foo WITH OWNER ryo ENCODING 'UTF8'");
    _ = try parseOk(arena, "COPY t (a, b) TO STDOUT WITH (FORMAT csv, HEADER on)");
    _ = try parseOk(arena, "COPY t FROM '/tmp/data.txt' WITH (DELIMITER ',')");
    _ = try parseOk(arena, "BEGIN ISOLATION LEVEL READ COMMITTED");
    _ = try parseOk(arena, "ROLLBACK");
    _ = try parseOk(arena, "SET client_encoding TO 'UTF8'");
    _ = try parseOk(arena, "SET LOCAL work_mem = '64MB'");
    _ = try parseOk(arena, "SHOW server_version");
    _ = try parseOk(arena, "RESET ALL");
    _ = try parseOk(arena, "DISCARD ALL");
    _ = try parseOk(arena, "EXPLAIN SELECT 1");
    _ = try parseOk(arena, "EXPLAIN (ANALYZE, FORMAT text) SELECT 1");
    _ = try parseOk(arena, "ANALYZE t");
    _ = try parseOk(arena, "VACUUM (ANALYZE) t");
    _ = try parseOk(arena, "SELECT CASE WHEN a > 1 THEN 'big' ELSE 'small' END, " ++
        "COALESCE(b, 0), NULLIF(c, 0), CAST(d AS text), e::int8 FROM t");
    _ = try parseOk(arena, "SELECT * FROM t WHERE EXISTS (SELECT 1 FROM u WHERE u.id = t.id)");
    _ = try parseOk(arena, "SELECT (SELECT max(x) FROM u)");
    _ = try parseOk(arena, "SELECT ((SELECT 1))");
    _ = try parseOk(arena, "SELECT a FROM t UNION ALL SELECT a FROM u ORDER BY 1 LIMIT 5");
    _ = try parseOk(arena, "SELECT * FROM (SELECT a FROM t) AS sub (x) LEFT JOIN u USING (id)");
    _ = try parseOk(arena, "VALUES (1, 'a'), (2, 'b')");
    _ = try parseOk(arena, "SELECT 'it''s', E'esc\\n\\x41', $$dollar$$, $tag$x$tag$");
    _ = try parseOk(arena, "SELECT \"Quoted Ident\", 1.5e3, .5, 0x1F");
    _ = try parseOk(arena, "-- comment\nSELECT /* nested /* c */ c */ 1");
    _ = try parseOk(arena, "SELECT timestamp '2026-12-18 07:00:00'");
    _ = try parseOk(arena, "");
    _ = try parseOk(arena, "  ; ; ");
}

test "parser: operator precedence" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    // 1 + 2 * 3 = 7 AND NOT false  ->  AND at the top.
    const stmts = try parseOk(arena, "SELECT 1 + 2 * 3 = 7 AND NOT false");
    const top = stmts[0].select_stmt.target_list[0].res_target.val.?;
    try testing.expect(top.* == .bool_expr);
    try testing.expectEqual(.and_op, top.bool_expr.boolop);
    const eq = top.bool_expr.args[0];
    try testing.expectEqualStrings("=", eq.a_expr.name);
    try testing.expectEqualStrings("+", eq.a_expr.lexpr.?.a_expr.name);
    try testing.expectEqualStrings("*", eq.a_expr.lexpr.?.a_expr.rexpr.?.a_expr.name);

    // BETWEEN binds tighter than AND.
    const stmts2 = try parseOk(arena, "SELECT * FROM t WHERE x BETWEEN 1 AND 5 AND y = 2");
    const where = stmts2[0].select_stmt.where_clause.?;
    try testing.expect(where.* == .bool_expr);
    try testing.expectEqual(.between, where.bool_expr.args[0].a_expr.kind);
}

test "parser: syntax error position" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var info: SyntaxErrorInfo = undefined;
    try testing.expectError(error.SyntaxError, parseStmts(arena, "SELECT FROM t", &info));
    // FROM starts at byte 8 (1-based).
    try testing.expectEqual(@as(i32, 8), info.position);

    try testing.expectError(error.SyntaxError, parseStmts(arena, "SELEC 1", &info));
    try testing.expectEqual(@as(i32, 1), info.position);

    try testing.expectError(error.SyntaxError, parseStmts(arena, "SELECT 'unterminated", &info));

    try testing.expectError(error.SyntaxError, parseStmts(arena, "GRANT SELECT ON t TO ryo", &info));
}

test "parser: Phase 0 compatibility shim" {
    try testing.expectEqual(@as(i64, 1), try parse("SELECT 1;"));
    try testing.expectEqual(@as(i64, 42), try parse("  select 42  "));
    try testing.expectError(error.SyntaxError, parse("DROP TABLE t;"));
}
