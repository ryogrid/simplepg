# Build System

<details>
<summary>Relevant source files</summary>

- [`build.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/build.zig)
- [`build.zig.zon`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/build.zig.zon)
- [`src/backend/parser/gram.y`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/gram.y)
- [`src/backend/parser/scan.l`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/scan.l)
- [`src/backend/parser/parser.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/parser.zig)
- [`src/backend/parser/generated/gram.tab.c`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/generated/gram.tab.c)
- [`src/backend/parser/generated/gram.tab.h`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/generated/gram.tab.h)
- [`src/backend/parser/generated/scan.c`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/generated/scan.c)
- [`src/backend/parser/generated/scan.h`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/parser/generated/scan.h)
- [`src/backend/nodes/parsenodes.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/backend/nodes/parsenodes.zig)
- [`src/main.zig`](https://github.com/ryogrid/simplepg/blob/7c0e24f86565a9b71d18b19904810d7be707105f/src/main.zig)

</details>

simplepg is built with the Zig build system alone: `build.zig` produces a single executable named `simplepg` from `src/main.zig`, and links into it two C translation units — a bison-generated LALR parser (`gram.tab.c`) and a flex-generated reentrant scanner (`scan.c`). By default those C files are regenerated from `src/backend/parser/gram.y` and `src/backend/parser/scan.l` into the Zig build cache on every build that needs them; with `-Dparser-gen=false` the build instead compiles the pre-generated copies committed under `src/backend/parser/generated/`, so machines without flex/bison can still build. The same C sources are linked into the unit-test binary. The Zig side reaches the C parser through one `extern` function, `simplepg_parse`, declared in `src/backend/parser/parser.zig`; in the opposite direction, bison actions call `export fn sp_*` constructors defined in Zig (`src/backend/nodes/parsenodes.zig`). The package manifest `build.zig.zon` declares no dependencies. For what the grammar actually accepts, see [7 Parser](7-Parser.md); for the overall architecture, see [1 Overview](1-Overview.md).

## Responsibilities

- Expose the standard `-Dtarget` and `-Doptimize` options (`b.standardTargetOptions`, `b.standardOptimizeOption`) and one project option, `parser-gen` (bool, default `true`) — `build.zig:build`.
- Locate flex and bison through the environment variables `SIMPLEPG_FLEX` / `SIMPLEPG_BISON`, falling back to `flex` / `bison` on `PATH` — `build.zig:toolPath`.
- Run `bison -d -o <cache>/gram.tab.c src/backend/parser/gram.y` and `flex --outfile=<cache>/scan.c --header-file=<cache>/scan.h src/backend/parser/scan.l` as `std.Build.Step.Run` steps whose outputs are `LazyPath`s in the cache ("Generated sources live in the build cache, never in the source tree").
- Alternatively, point the same `LazyPath` variables at the committed files in `src/backend/parser/generated/`.
- Compile both C files with `-std=gnu11` and three warning suppressions, with the directories holding `gram.tab.h` and `scan.h` on the include path, into a libc-linked root module.
- Install the `simplepg` artifact, and define the `run` step (depends on install) and the `test` step (runs the unit-test binary rooted at `src/all_tests.zig`, which gets the identical C sources because `parser.zig` declares the extern).
- Pin package metadata: name `simplepg`, version `19.0.0-dev`, `minimum_zig_version = "0.17.1"`, and the set of paths included in the package — `build.zig.zon`.

## Processing flow

The build graph that `zig build` constructs, for both values of `-Dparser-gen`:

```mermaid
flowchart TD
    A["zig build"] --> B["build.zig: build()"]
    B --> C{"parser-gen option"}
    C -->|"true, default"| D["toolPath: SIMPLEPG_BISON or bison"]
    C -->|"true, default"| E["toolPath: SIMPLEPG_FLEX or flex"]
    D --> F["Run step: bison gram.y"]
    E --> G["Run step: flex scan.l"]
    F --> H["cache: gram.tab.c + gram.tab.h"]
    G --> I["cache: scan.c + scan.h"]
    C -->|"false"| J["src/backend/parser/generated/*"]
    H --> K["root_module: src/main.zig + addCSourceFile x2"]
    I --> K
    J --> K
    H --> L["test_module: src/all_tests.zig + addCSourceFile x2"]
    I --> L
    J --> L
    K --> M["addExecutable simplepg"]
    M --> N["installArtifact"]
    N --> O["step run"]
    L --> P["addTest"]
    P --> Q["step test"]
```

Once linked, the generated C code runs entirely inside the Zig process. A parse call crosses the language boundary twice — Zig to C for `simplepg_parse`, then C back to Zig for every node constructor:

```mermaid
sequenceDiagram
    participant Z as "parser.zig parseStmts"
    participant G as "gram.tab.c simplepg_parse"
    participant S as "scan.c yylex"
    participant P as "parsenodes.zig sp_*"
    Z->>G: simplepg_parse with sql and ParseCtx
    G->>S: yylex_init_extra then yy_scan_string
    G->>G: yyparse with scanner and ctx
    G->>S: yylex per token
    S->>P: sp_arena_strdup for IDENT and literals
    G->>P: sp_select, sp_insert, ... in rule actions
    G->>P: sp_add_stmt per completed stmt
    G->>P: yyerror calls sp_set_error on syntax error
    G->>S: yylex_destroy, free strbuf and dollar_tag
    G-->>Z: 0 on success, nonzero on error
```

On a nonzero return, `parseStmts` copies `ctx.errMessage()` into the caller's arena and returns `error.SyntaxError` (`src/backend/parser/parser.zig:parseStmts`).

## Key files

| file | role |
|---|---|
| `build.zig` | `build.zig:build` defines options, generator run steps, root/test modules, `run` and `test` steps; `build.zig:toolPath` resolves flex/bison paths from the environment |
| `build.zig.zon` | Package manifest: name, version `19.0.0-dev`, fingerprint, `minimum_zig_version`, empty `.dependencies`, packaged `.paths` |
| `src/backend/parser/gram.y` | Bison input. `%code requires` block declares the shared enums, all `sp_*` prototypes and `struct SpScanExtra`; epilogue defines `gram.y:yyerror` and the C ABI entry `gram.y:simplepg_parse` |
| `src/backend/parser/scan.l` | Flex input. Reentrant scanner with `YY_USER_ACTION` byte-offset tracking, `scan.l:keyword_lookup` binary search, `scan.l:process_ident`, literal buffer helpers `buf_addn`/`buf_finish` |
| `src/backend/parser/generated/gram.tab.c` | Committed bison 3.8.2 output, used only with `-Dparser-gen=false` |
| `src/backend/parser/generated/gram.tab.h` | Committed token enum, `YYSTYPE`, `YYLTYPE`, `struct SpScanExtra` and the `yyparse (void *scanner, SpParseCtx *ctx)` prototype |
| `src/backend/parser/generated/scan.c` | Committed flex 2.6.4 output |
| `src/backend/parser/generated/scan.h` | Committed scanner header: `yylex_init_extra`, `yy_scan_string`, `yylex_destroy`, and the bison-bridge `YY_DECL` |
| `src/backend/parser/parser.zig` | Zig side of the boundary: `extern fn simplepg_parse`, `parser.zig:parseStmts`, `parser.zig:parse` |
| `src/backend/nodes/parsenodes.zig` | `parsenodes.zig:ParseCtx` and the `export fn sp_*` constructors that the C code links against |
| `src/main.zig` | Startup self-check that calls `parser.parse("SELECT 1;")` so a broken generated parser fails loudly |

## Public API / entry points

Build-level entry points (command line):

| invocation | effect |
|---|---|
| `zig build` | Default install step: builds and installs `simplepg` |
| `zig build run` | `run_step` — runs the installed artifact (`run_cmd.step.dependOn(b.getInstallStep())`) |
| `zig build test` | `test_step` — builds and runs the unit-test binary rooted at `src/all_tests.zig` |
| `-Dparser-gen=false` | Use `src/backend/parser/generated/*` instead of running flex/bison |
| `SIMPLEPG_FLEX`, `SIMPLEPG_BISON` | Override the generator executables, read via `b.graph.environ_map` |

Code-level entry points across the C/Zig boundary:

```zig
// src/backend/parser/parser.zig
extern fn simplepg_parse(sql: [*:0]const u8, ctx: *ParseCtx) c_int;

pub fn parseStmts(
    arena: std.mem.Allocator,
    sql: [:0]const u8,
    err_info: ?*SyntaxErrorInfo,
) ParseError!ParseResult

pub fn parse(sql: [:0]const u8) ParseError!i64
```

```c
/* src/backend/parser/gram.y (epilogue) */
int simplepg_parse(const char *sql, SpParseCtx *ctx);
void yyerror(YYLTYPE *loc, void *scanner, SpParseCtx *ctx, const char *message);

/* src/backend/parser/generated/gram.tab.h */
int yyparse (void *scanner, SpParseCtx *ctx);
```

`parseStmts` is the real API, called from `src/backend/tcop/query.zig` and `src/backend/parser/analyze.zig`. `parse` is described in its doc comment as a "Compatibility shim for the Phase 0 self-check in main.zig": it builds its own `page_allocator` arena, requires exactly one `SELECT` whose single target is an integer constant, and returns that integer.

## Key data structures

### `build.zig:build` locals

`build.zig` has no named types of its own; its shape is four `LazyPath` variables that both branches of the `parser-gen` switch must fill:

```zig
    var gram_c: std.Build.LazyPath = undefined;
    var scan_c: std.Build.LazyPath = undefined;
    var gram_dir: std.Build.LazyPath = undefined;
    var scan_dir: std.Build.LazyPath = undefined;
```

- `gram_c` / `scan_c` — the C files handed to `addCSourceFile`. In generator mode they come from `bison_run.addOutputFileArg("gram.tab.c")` and `flex_run.addPrefixedOutputFileArg("--outfile=", "scan.c")`.
- `gram_dir` — `gram_c.dirname()`. Bison `-d` writes `gram.tab.h` beside `gram.tab.c`, so the directory, not the header, is what is declared.
- `scan_dir` — `scan_h.dirname()`, where `scan_h` is the `--header-file=` output of the flex step.
- Invariant: in fallback mode `scan_dir = gram_dir = src/backend/parser/generated`. Because the dirs are `LazyPath`s derived from run-step outputs, adding them as include paths makes compilation of both C files depend on both generator steps — required because `scan.l` includes `gram.tab.h` and `gram.y` includes `scan.h`.

The compiler flags shared by both modules:

```zig
    const c_flags = &[_][]const u8{
        "-std=gnu11",
        "-Wno-unused-function",
        "-Wno-unused-parameter",
        "-Wno-sign-compare",
    };
```

The suppressions target generator boilerplate (unused static helpers, unused `yyscanner` parameters, signed/unsigned comparisons in generated tables).

### `build.zig.zon` manifest

```zig
.{
    .name = .simplepg,
    .version = "19.0.0-dev",
    .fingerprint = 0xd76e701a5a02d0a5,
    .minimum_zig_version = "0.17.1",
    .dependencies = .{},
    .paths = .{
        "build.zig",
        "build.zig.zon",
        "src",
        "LICENSE",
        "README.md",
    },
}
```

`.dependencies` is empty: libc (via `.link_libc = true`) and the external flex/bison executables are the only things outside the Zig standard library. The version string tracks the PostgreSQL 19.0 code base being ported. `.paths` includes the whole `src` tree, so the committed `generated/` sources ship with the package.

### `struct SpScanExtra` — `src/backend/parser/gram.y:SpScanExtra`

Declared in the `%code requires` block so that it lands in `gram.tab.h` and is visible to both generated files; `scan.l` names it as `%option extra-type="struct SpScanExtra *"`.

```c
struct SpScanExtra {
	SpParseCtx *ctx;
	long		offset;			/* bytes consumed so far */
	char	   *dollar_tag;		/* active dollar-quote tag, or NULL */
	char	   *strbuf;			/* literal accumulation buffer (malloc) */
	unsigned long strbuf_len;
	unsigned long strbuf_cap;
	int			scan_err_pos;
	const char *scan_err_msg;
	int		comment_depth;
	int		token_start;
};
```

- `ctx` — the Zig `ParseCtx`, passed to `sp_arena_strdup` so token text is copied into the per-query arena.
- `offset` — advanced by `YY_USER_ACTION` by `yyleng` for every matched rule; `yylloc->first_column = offset + 1`, making locations 1-based byte offsets (`first_line` is always 1).
- `dollar_tag`, `strbuf`, `strbuf_len`, `strbuf_cap` — malloc-owned buffers for dollar-quoted and quoted literals; `buf_addn` grows `strbuf_cap` by doubling from 128. `simplepg_parse` frees both after `yylex_destroy`.
- `scan_err_pos`, `scan_err_msg` — first lexical error only (`scan.l:scan_error` ignores later ones); checked by `simplepg_parse` after `yyparse` returns.
- `comment_depth` — nesting depth for `/* */` comments in state `XCOMMENT`.
- `token_start` — start position of a multi-rule literal, used for error positions on unterminated strings.

All ten fields are explicitly initialised in `simplepg_parse` on the C stack, so each parse owns a private scanner state.

### `ParseCtx` — `src/backend/nodes/parsenodes.zig:ParseCtx`

```zig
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

C sees it only as the opaque `typedef struct SpParseCtx SpParseCtx;`. `stmts` is appended by `sp_add_stmt`; `err_pos` / `err_msg` are written once by `sp_set_error` ("keep the first error"), with the message truncated to 160 bytes.

### `ParseResult` and `SyntaxErrorInfo` — `src/backend/parser/parser.zig`

```zig
pub const ParseResult = struct {
    stmts: []const *Node,
};

pub const SyntaxErrorInfo = struct {
    message: []const u8,
    /// 1-based byte offset of the offending token; 0 if unknown.
    position: i32,
};
```

`stmts` aliases `ctx.stmts.items` and may be empty for an empty or comment-only string. `message` is duplicated into the caller's arena (falling back to the literal `"syntax error"` if that allocation fails).

## Internal structure

**Two mirrored modules.** `root_module` (root `src/main.zig`) and `test_module` (root `src/all_tests.zig`) receive identical `addIncludePath` and `addCSourceFile` calls. The comment explains why the test module needs them: `parser.zig` declares `extern fn simplepg_parse`, so any binary importing the parser must link the C objects. Both modules set `.link_libc = true` because the generated code uses `malloc`/`realloc`/`free` and `<string.h>`.

**Bidirectional linkage without a C header on the Zig side.** Zig does not `@cImport` `gram.tab.h`; it declares only `simplepg_parse` by hand. All other symbols flow the other way: `gram.y` prototypes such as `SpNode *sp_select(...)` and `void sp_add_stmt(SpParseCtx *ctx, SpNode *stmt)` are resolved at link time by `export fn` definitions in `parsenodes.zig`. The enum ordinals (`SP_AEXPR_OP=0`, `SP_JOIN_INNER=0`, ...) in `gram.y` are commented "Enum ordinals shared with parsenodes.zig" — they must stay in sync by hand; the build does not check them.

**Reentrancy is a build-level choice.** Both inputs are marked DEVIATION from PostgreSQL because "simplepg backends are threads, not processes": `gram.y` uses `%define api.pure full`, `%locations`, `%lex-param { void *scanner }` and `%parse-param { SpParseCtx *ctx }`; `scan.l` uses `%option reentrant`, `bison-bridge`, `bison-locations`, `noyywrap`, `nounput`, `noinput`, `prefix="yy"`. The result is that the generated `yylex` takes `(YYSTYPE *, YYLTYPE *, yyscan_t)` (see `YY_DECL` in `scan.h`) and no globals are shared between concurrent parses.

**Committed sources record their generation command.** The `#line` directives in the committed files reference `src/backend/parser/gram.y`, `src/backend/parser/scan.l` and `src/backend/parser/generated/scan.c`, i.e. they were produced from the repository root writing into `generated/`. Headers show the tool versions: `YYBISON_VERSION "3.8.2"` and flex `2.6.4` (`YY_FLEX_MAJOR_VERSION 2`, `MINOR 6`, `SUBMINOR 4`). In cache mode the paths and versions are whatever the local tools produce.

```mermaid
flowchart LR
    Y["gram.y"] -->|"bison -d"| GC["gram.tab.c"]
    Y -->|"bison -d"| GH["gram.tab.h"]
    L["scan.l"] -->|"flex --header-file"| SC["scan.c"]
    L -->|"flex"| SH["scan.h"]
    GH -->|"included by"| SC
    SH -->|"included by"| GC
    GH -->|"included by"| GC
    GC --> O["linked into simplepg"]
    SC --> O
    PZ["parser.zig extern simplepg_parse"] --> O
    PN["parsenodes.zig export sp_*"] --> O
```

**Startup self-check.** `src/main.zig` calls `parser.parse("SELECT 1;")` after argument parsing; on error it prints "parser self-check failed" and exits with status 1, and it asserts the result equals 1. This catches a mis-generated or mis-linked parser at runtime before any data directory is opened.

## Edge cases and invariants

- **Grammar conflicts are pinned.** `gram.y` declares `%expect 42`; the comment lists the intended shift/reduce conflicts (join quals, `VACUUM VERBOSE`, `INSERT INTO t (...)`, `CHARACTER VARYING`, `ADD/DROP COLUMN`, `EXPLAIN ANALYZE`). Editing the grammar so the count changes makes bison report a mismatch, so the generator step is the first place grammar regressions surface.
- **Stale committed sources.** `build.zig` notes that with `-Dparser-gen=false` the committed sources must be regenerated "whenever gram.y/scan.l change". Nothing in the build enforces this; a stale `generated/` silently builds an older grammar.
- **Missing tools.** With the default `parser-gen=true`, an absent `flex`/`bison` (and no `SIMPLEPG_FLEX`/`SIMPLEPG_BISON`) makes the corresponding `Run` step fail; the fallback is opt-in only.
- **Header placement.** Only directories are declared for headers. If bison were invoked without `-d`, `gram.tab.h` would not exist and `scan.c` would fail to compile; the build relies on bison writing the header next to `-o`.
- **First error wins, from two sources.** Syntax errors go through `yyerror` to `sp_set_error`; lexical errors are buffered in `SpScanExtra` and applied after `yyparse` via `sp_set_error`. Since `sp_set_error` ignores calls once `err_pos != 0`, a syntax error reported during parsing takes precedence over a lexical error recorded earlier — and `simplepg_parse` returns 1 whenever `scan_err_msg` is set, even if `yyparse` succeeded (for example, the scanner returns `SCONST` for an unterminated quoted string so that parsing can finish).
- **Scanner allocation failure.** If `yylex_init_extra` fails, `simplepg_parse` returns 1 without setting an error message, so `SyntaxErrorInfo.message` is empty and `position` is 0.
- **Memory ownership.** Everything allocated through `sp_*` lives in the caller's arena (allocation failures there hit `catch unreachable`); only `strbuf` and `dollar_tag` are `malloc`ed and are freed by `simplepg_parse` on every path after the scanner is created.
- **Identifier limits.** `scan.l:process_ident` downcases ASCII letters and truncates unquoted identifiers to 63 bytes (NAMEDATALEN-1); quoted identifiers are truncated to 63 bytes as well, and `""` produces a "zero-length delimited identifier" error.

Sources:

- `build.zig`
- `build.zig.zon`
- `src/backend/parser/gram.y`
- `src/backend/parser/scan.l`
- `src/backend/parser/parser.zig`
- `src/backend/parser/generated/gram.tab.c`
- `src/backend/parser/generated/gram.tab.h`
- `src/backend/parser/generated/scan.c`
- `src/backend/parser/generated/scan.h`
- `src/backend/nodes/parsenodes.zig`
- `src/main.zig`

<sub>Generated by deepwiki-with-muse from `simplepg` @ `7c0e24f86`</sub>
