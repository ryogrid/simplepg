/*-------------------------------------------------------------------------
 *
 * gram.y
 *	  simplepg grammar: reduced port of PostgreSQL's gram.y (19.0).
 *
 * Phase 0 stub: parses only "SELECT <integer> [;]" to prove the
 * flex/bison -> C -> Zig pipeline end to end.  The full supported
 * statement set (design/00 section 4) lands in Phase 4.
 *
 * DEVIATION: bison pure parser with explicit scanner parameter, because
 * simplepg backends are threads, not processes (design/07 section 4).
 *
 *-------------------------------------------------------------------------
 */
%{
#include <stdlib.h>
#include <string.h>

#include "gram.tab.h"
#include "scan.h"

void yyerror(void *scanner, long *result, const char *message);
%}

%define api.pure full
%lex-param   { void *scanner }
%parse-param { void *scanner }
%parse-param { long *result }

%union {
	long		ival;
}

%token SELECT
%token <ival> INTEGER

%type <ival> stmt

%%

stmt_list:
			stmt opt_semi
				{
					*result = $1;
				}
		;

stmt:
			SELECT INTEGER
				{
					$$ = $2;
				}
		;

opt_semi:
			';'
		|	/* EMPTY */
		;

%%

void
yyerror(void *scanner, long *result, const char *message)
{
	(void) scanner;
	(void) result;
	(void) message;
	/* Phase 4: route into ereport with SQLSTATE 42601 and cursor pos. */
}

/*
 * simplepg_parse
 *		C ABI entry point called from Zig.  Parses one statement from a
 *		NUL-terminated string; on success returns 0 and stores the parsed
 *		integer literal in *result.  Returns nonzero on syntax error.
 *
 * Phase 4 replaces the long result with an opaque parse-tree handle
 * allocated by Zig node constructors (design/07 section 4, option b).
 */
int
simplepg_parse(const char *sql, long *result)
{
	yyscan_t	scanner;
	int			rc;

	if (yylex_init(&scanner) != 0)
		return 1;
	yy_scan_string(sql, scanner);
	rc = yyparse(scanner, result);
	yylex_destroy(scanner);
	return rc;
}
