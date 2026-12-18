# Parser

<details>
<summary>Relevant source files</summary>

- [`src/backend/parser/parser.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/parser.zig)
- [`src/backend/parser/gram.y`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/gram.y)
- [`src/backend/parser/scan.l`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/scan.l)
- [`src/backend/nodes/parsenodes.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/nodes/parsenodes.zig)
- [`src/backend/tcop/query.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/tcop/query.zig)
- [`src/backend/parser/analyze.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/analyze.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)
- [`build.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/build.zig)

</details>

The parser turns a SQL query string into a list of **raw parse trees**. It is a reduced port of PostgreSQL 19.0's flex/bison parser: a flex scanner (`src/backend/parser/scan.l`) and a bison grammar (`src/backend/parser/gram.y`) are compiled to C by `build.zig` and linked into the Zig executable. The Zig side (`src/backend/parser/parser.zig`) owns the entry point, and the node types the grammar builds live in Zig (`src/backend/nodes/parsenodes.zig`). The C grammar never defines node structs itself; each bison action calls an exported Zig constructor (`sp_select`, `sp_a_expr`, `sp_range_var`, ...) that allocates a node in a per-query arena.

Control enters through `src/backend/parser/parser.zig:parseStmts`, called from the session code in `src/backend/tcop/query.zig` (`simpleQuery` for the simple protocol, `parseMsg` for the extended protocol's Parse message). It leaves as a `ParseResult` holding a slice of `*Node` statements, which the session hands one by one to semantic analysis (`src/backend/parser/analyze.zig:analyze`). On a syntax error, `parseStmts` returns `error.SyntaxError` and fills a `SyntaxErrorInfo` with the message and a 1-based byte position.

## Components

- [7.1 Lexer](7-Parser/7.1-Lexer.md): the reentrant flex scanner in `scan.l`, covering keyword lookup, identifier downcasing and truncation, string, escape and dollar-quoted literals, nested comments, and token byte positions.
- [7.2 Grammar](7-Parser/7.2-Grammar.md): the bison pure parser in `gram.y`, covering the supported statement subset, operator precedence, and the actions that call the `sp_*` constructors.
- [7.3 Raw Parse Tree and Parser Interface](7-Parser/7.3-Raw-Parse-Tree-and-Parser-Interface.md): the `Node` tagged union and its payload structs, `ParseCtx`, the C ABI constructors, and the Zig entry points `parseStmts` and `parse`.

## Subsystem diagram

```mermaid
flowchart TD
    BZ["build.zig"] -->|"bison -d"| GY["gram.y"]
    BZ -->|"flex"| SL["scan.l"]
    BZ -.->|"parser-gen=false"| GEN["parser/generated sources"]
    Q["tcop/query.zig: simpleQuery, parseMsg"] -->|"SQL text"| PZ["parser.zig: parseStmts"]
    M["main.zig: startup self-check"] -->|"SELECT 1"| PP["parser.zig: parse"]
    PP --> PZ
    PZ -->|"extern call"| SP["gram.y: simplepg_parse"]
    SP -->|"yylex"| SL
    SP -->|"yyparse actions"| PN["parsenodes.zig: sp_* constructors"]
    SL -->|"sp_arena_strdup"| PN
    PN -->|"nodes in arena"| CTX["parsenodes.zig: ParseCtx"]
    CTX -->|"stmts"| PZ
    PZ -->|"ParseResult"| Q
    Q -->|"raw Node"| AZ["analyze.zig: analyze"]
```

The dotted edge marks the alternative build path: with `-Dparser-gen=false`, `build.zig` compiles the committed C files under `src/backend/parser/generated/` instead of running flex and bison. See [Build System](2-Build-System.md).

## Data flow

1. **Entry.** The session copies the query into its per-query arena as a NUL-terminated string and calls `src/backend/parser/parser.zig:parseStmts(arena, sql, &err_info)` (see `src/backend/tcop/query.zig:simpleQuery`).
2. **Context setup.** `parseStmts` builds a `ParseCtx{ .arena = arena }` and calls the C function `simplepg_parse` through `extern fn simplepg_parse(sql: [*:0]const u8, ctx: *ParseCtx) c_int`.
3. **Scanner init.** `src/backend/parser/gram.y:simplepg_parse` fills a stack-allocated `struct SpScanExtra` (holding the context pointer, byte offset, dollar-quote tag and literal buffer), then calls `yylex_init_extra` and `yy_scan_string`, and runs `yyparse(scanner, ctx)`.
4. **Tokenizing.** Each `yylex` call in `scan.l` sets `yylloc->first_column` from the running byte offset (`YY_USER_ACTION`). It also resolves keywords by binary search (`keyword_lookup`) and copies identifier and literal text into the Zig arena via `sp_arena_strdup`.
5. **Tree building.** Grammar actions call the exported constructors in `src/backend/nodes/parsenodes.zig` (for example `sp_select_sort_limit`, `sp_insert`, `sp_a_expr`). Lists are built incrementally with `sp_list_append` and `sp_strlist_append`. Every finished top-level statement is pushed with `sp_add_stmt` from the `stmt_list` rule.
6. **Errors.** A bison error reaches `yyerror`, which calls `sp_set_error(ctx, loc->first_column, message)`. A scanner error (such as an unterminated comment or string) is recorded in `SpScanExtra` by `scan_error` and copied to the context with `sp_set_error` after `yyparse` returns. `sp_set_error` keeps only the first error.
7. **Result.** On a zero return code, `parseStmts` returns `.{ .stmts = ctx.stmts.items }`. On a nonzero code, it copies `ctx.errMessage()` into the arena, sets `position = ctx.err_pos`, and returns `error.SyntaxError`.
8. **Hand-off.** `simpleQuery` sends `EmptyQueryResponse` for an empty statement list. Otherwise it runs each statement in turn. `parseMsg` rejects more than one statement ("cannot insert multiple commands into a prepared statement") and analyzes the single statement.

```mermaid
sequenceDiagram
    participant S as "query.zig Session"
    participant P as "parser.zig"
    participant G as "gram.y simplepg_parse"
    participant L as "scan.l yylex"
    participant N as "parsenodes.zig sp_*"
    S->>P: parseStmts(arena, sql, err_info)
    P->>G: simplepg_parse(sql, ctx)
    G->>L: yylex_init_extra, yy_scan_string
    G->>L: next token
    L->>N: sp_arena_strdup for idents and literals
    L-->>G: token, yylval, yylloc
    G->>N: sp_select, sp_a_expr, ... in actions
    G->>N: sp_add_stmt per statement
    G-->>P: 0 or nonzero
    P-->>S: ParseResult or error.SyntaxError
```

## Shared data types

All raw parse tree nodes are one Zig tagged union. Statement and expression nodes share it, as they share `Node*` in PostgreSQL:

```zig
// src/backend/nodes/parsenodes.zig:Node (line 14, abridged to the first members)
pub const Node = union(enum) {
    // Statements
    select_stmt: *SelectStmt,
    insert_stmt: *InsertStmt,
    update_stmt: *UpdateStmt,
    delete_stmt: *DeleteStmt,
    create_stmt: *CreateStmt,
    index_stmt: *IndexStmt,
    drop_stmt: *DropStmt,
    alter_table_stmt: *AlterTableStmt,
    createdb_stmt: *CreatedbStmt,
    transaction_stmt: *TransactionStmt,
    copy_stmt: *CopyStmt,
    vacuum_stmt: *VacuumStmt,
    truncate_stmt: *TruncateStmt,
    variable_set_stmt: *VariableSetStmt,
    variable_show_stmt: *VariableShowStmt,
    explain_stmt: *ExplainStmt,
    // Expressions / primnodes
    a_const: *AConst,
    column_ref: *ColumnRef,
    a_expr: *AExpr,
    bool_expr: *BoolExpr,
    func_call: *FuncCall,
    ...
```

Each variant holds a pointer to a payload struct allocated in the same arena. There are 16 statement kinds, 16 expression kinds and 15 support kinds such as `res_target`, `range_var`, `join_expr`, `type_name`, `column_def` and `def_elem`. The full list and every payload struct are covered in [7.3 Raw Parse Tree and Parser Interface](7-Parser/7.3-Raw-Parse-Tree-and-Parser-Interface.md).

The state shared between Zig, the scanner and the bison actions:

```zig
// src/backend/nodes/parsenodes.zig:ParseCtx (line 407)
pub const ParseCtx = struct {
    arena: Allocator,
    stmts: std.ArrayList(*Node) = .empty,
    err_pos: i32 = 0, // 1-based byte offset of the error token, 0 = none
    err_msg: [160]u8 = undefined,
    err_msg_len: usize = 0,

    pub fn errMessage(self: *const ParseCtx) []const u8 {
        return self.err_msg[0..self.err_msg_len];
    }
};
```

- `arena` backs every node, list and copied string, so a whole parse is freed by deinitializing the caller's arena.
- `stmts` is appended by `sp_add_stmt` in statement order.
- `err_pos`, `err_msg` and `err_msg_len` hold the first error only. `sp_set_error` returns early when `err_pos != 0` and truncates the message to 160 bytes.

C sees `ParseCtx` as the opaque type `SpParseCtx` declared in the `%code requires` block of `gram.y`.

The Zig API types returned to callers:

```zig
// src/backend/parser/parser.zig:ParseResult
pub const ParseResult = struct {
    stmts: []const *Node,
};

// src/backend/parser/parser.zig:SyntaxErrorInfo
pub const SyntaxErrorInfo = struct {
    message: []const u8,
    /// 1-based byte offset of the offending token; 0 if unknown.
    position: i32,
};
```

`stmts` may be empty for an empty or comment-only query string. `position` mirrors PostgreSQL's error cursor position.

## Key design decisions

- **Reentrant, thread-safe parser.** simplepg backends are threads, not processes. So `gram.y` uses `%define api.pure full` with explicit `scanner` and `ctx` parameters, and `scan.l` uses `%option reentrant` with `extra-type="struct SpScanExtra *"`. Both files mark this as a DEVIATION from PostgreSQL. See [Concurrency and Threading Model](20-Concurrency-and-Threading-Model.md).
- **Zig owns the tree; C only calls constructors.** Nodes are Zig tagged unions instead of PostgreSQL's `NodeTag` structs. The C grammar handles them through the opaque `SpNode`, `SpList` and `SpStrList` pointers. Enum values such as `SP_AEXPR_OP` and `SP_JOIN_LEFT` are declared in `gram.y` with ordinals that must match the Zig enums in `parsenodes.zig`.
- **Arena allocation without failure paths.** The constructors use `ctx.arena.create(...) catch unreachable`. Out-of-memory during parsing is not propagated as an error. The scanner's own literal buffer (`strbuf`) is separate `malloc` memory, freed by `simplepg_parse`.
- **Byte-offset error positions.** `YY_USER_ACTION` tracks a running byte offset, so `yylloc->first_column` is a 1-based byte position in the whole query string, not a column on a line.
- **Reduced grammar with a pinned conflict count.** `gram.y` declares `%expect 42` shift/reduce conflicts, all documented as resolving correctly by shifting. It also reserves `ASC`, `DESC`, `FIRST` and `LAST`, which are unreserved keywords in PostgreSQL. Unsupported statements, such as `GRANT`, fail as syntax errors.
- **Generated sources are optional at build time.** `build.zig` runs flex and bison by default (found through `$SIMPLEPG_FLEX` and `$SIMPLEPG_BISON` or `PATH`). `-Dparser-gen=false` uses the committed copies in `src/backend/parser/generated/`, which must be regenerated whenever `gram.y` or `scan.l` changes.
- **Startup self-check.** `src/main.zig` calls the compatibility shim `src/backend/parser/parser.zig:parse("SELECT 1;")` at startup and exits with "parser self-check failed" if the flex/bison pipeline is broken.

Related sections: [Query Lifecycle](4-Query-Lifecycle.md), [Query Coordination](6-Query-Coordination.md), [Semantic Analysis](8-Semantic-Analysis.md).

Sources:
- src/backend/parser/parser.zig
- src/backend/parser/gram.y
- src/backend/parser/scan.l
- src/backend/nodes/parsenodes.zig
- src/backend/tcop/query.zig
- src/backend/parser/analyze.zig
- src/main.zig
- build.zig

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
