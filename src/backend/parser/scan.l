/*-------------------------------------------------------------------------
 *
 * scan.l
 *	  simplepg scanner: reduced port of PostgreSQL's scan.l (19.0) for
 *	  the supported grammar (design/04 section 2.3).  Identifiers are
 *	  downcased and truncated to 63 bytes (NAMEDATALEN-1), quoted
 *	  identifiers preserved; string literals support '' escaping,
 *	  E'...' backslash escapes, and dollar quoting; comments are
 *	  -- line and nested block comments.
 *
 * DEVIATION: reentrant scanner (%option reentrant, yyextra state),
 * because simplepg backends are threads, not processes (design/07 §4).
 * DEVIATION: B'...'/X'...' bit-string literals return SCONST.
 *
 *-------------------------------------------------------------------------
 */
%{
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <ctype.h>
#include <errno.h>

#include "gram.tab.h"

#define YY_USER_ACTION \
	do { \
		yylloc->first_line = 1; \
		yylloc->last_line = 1; \
		yylloc->first_column = (int) yyextra->offset + 1; \
		yyextra->offset += yyleng; \
		yylloc->last_column = (int) yyextra->offset; \
	} while (0);

static void
scan_error(struct SpScanExtra *extra, int pos, const char *msg)
{
	if (extra->scan_err_msg == NULL)
	{
		extra->scan_err_pos = pos;
		extra->scan_err_msg = msg;
	}
}

static void
buf_reset(struct SpScanExtra *extra)
{
	extra->strbuf_len = 0;
	if (extra->strbuf != NULL)
		extra->strbuf[0] = '\0';
}

static void
buf_addn(struct SpScanExtra *extra, const char *s, unsigned long n)
{
	if (extra->strbuf_len + n + 1 > extra->strbuf_cap)
	{
		unsigned long cap = extra->strbuf_cap ? extra->strbuf_cap : 128;
		while (cap < extra->strbuf_len + n + 1)
			cap *= 2;
		extra->strbuf = realloc(extra->strbuf, cap);
		extra->strbuf_cap = cap;
	}
	memcpy(extra->strbuf + extra->strbuf_len, s, n);
	extra->strbuf_len += n;
	extra->strbuf[extra->strbuf_len] = '\0';
}

static void
buf_addc(struct SpScanExtra *extra, char c)
{
	buf_addn(extra, &c, 1);
}

/* Finish a string literal: copy buffer into the parse arena. */
static char *
buf_finish(struct SpScanExtra *extra)
{
	return sp_arena_strdup(extra->ctx,
						   extra->strbuf ? extra->strbuf : "",
						   extra->strbuf_len);
}

struct Keyword {
	const char *word;
	int			token;
};

static const struct Keyword keywords[] = {
	{ "add", ADD },
	{ "all", ALL },
	{ "alter", ALTER },
	{ "analyse", ANALYSE },
	{ "analyze", ANALYZE },
	{ "and", AND },
	{ "as", AS },
	{ "asc", ASC },
	{ "begin", BEGIN_P },
	{ "between", BETWEEN },
	{ "bigint", BIGINT },
	{ "bigserial", BIGSERIAL },
	{ "binary", BINARY },
	{ "bool", BOOL },
	{ "boolean", BOOLEAN },
	{ "btree", BTREE },
	{ "buffers", BUFFERS },
	{ "by", BY },
	{ "bytea", BYTEA },
	{ "cascade", CASCADE },
	{ "case", CASE },
	{ "cast", CAST },
	{ "char", CHAR },
	{ "character", CHARACTER },
	{ "check", CHECK },
	{ "coalesce", COALESCE },
	{ "collate", COLLATE },
	{ "column", COLUMN },
	{ "commit", COMMIT },
	{ "committed", COMMITTED },
	{ "connection", CONNECTION },
	{ "constraint", CONSTRAINT },
	{ "continue", CONTINUE },
	{ "copy", COPY },
	{ "costs", COSTS },
	{ "create", CREATE },
	{ "cross", CROSS },
	{ "csv", CSV },
	{ "current_date", CURRENT_DATE },
	{ "current_time", CURRENT_TIME },
	{ "current_timestamp", CURRENT_TIMESTAMP },
	{ "current_user", CURRENT_USER },
	{ "database", DATABASE },
	{ "date", DATE },
	{ "decimal", DECIMAL },
	{ "default", DEFAULT },
	{ "deferrable", DEFERRABLE },
	{ "deferred", DEFERRED },
	{ "delete", DELETE },
	{ "delimiter", DELIMITER },
	{ "desc", DESC },
	{ "discard", DISCARD },
	{ "distinct", DISTINCT },
	{ "double", DOUBLE },
	{ "drop", DROP },
	{ "else", ELSE },
	{ "encoding", ENCODING },
	{ "end", END },
	{ "escape", ESCAPE },
	{ "except", EXCEPT },
	{ "exists", EXISTS },
	{ "explain", EXPLAIN },
	{ "false", FALSE_P },
	{ "fillfactor", FILLFACTOR },
	{ "first", FIRST },
	{ "float", FLOAT },
	{ "force", FORCE },
	{ "foreign", FOREIGN },
	{ "format", FORMAT },
	{ "freeze", FREEZE },
	{ "from", FROM },
	{ "full", FULL },
	{ "generic_plan", GENERIC_PLAN },
	{ "group", GROUP },
	{ "having", HAVING },
	{ "header", HEADER },
	{ "identity", IDENTITY },
	{ "if", IF },
	{ "ilike", ILIKE },
	{ "immediate", IMMEDIATE },
	{ "in", IN_P },
	{ "index", INDEX },
	{ "initially", INITIALLY },
	{ "inner", INNER },
	{ "insert", INSERT },
	{ "int", INT },
	{ "int2", INT2 },
	{ "int4", INT4 },
	{ "int8", INT8 },
	{ "integer", INTEGER },
	{ "intersect", INTERSECT },
	{ "into", INTO },
	{ "is", IS },
	{ "isnull", ISNULL },
	{ "isolation", ISOLATION },
	{ "join", JOIN },
	{ "json", JSON },
	{ "jsonb", JSONB },
	{ "key", KEY },
	{ "last", LAST },
	{ "left", LEFT },
	{ "level", LEVEL },
	{ "like", LIKE },
	{ "limit", LIMIT },
	{ "local", LOCAL },
	{ "localtimestamp", LOCALTIMESTAMP },
	{ "memory", MEMORY },
	{ "method", METHOD },
	{ "money", MONEY },
	{ "name", NAME },
	{ "not", NOT },
	{ "notnull", NOTNULL },
	{ "null", NULL_P },
	{ "nullif", NULLIF },
	{ "nulls", NULLS },
	{ "numeric", NUMERIC },
	{ "off", OFF },
	{ "offset", OFFSET },
	{ "oids", OIDS },
	{ "on", ON },
	{ "only", ONLY },
	{ "operator", OPERATOR },
	{ "or", OR },
	{ "order", ORDER },
	{ "outer", OUTER },
	{ "owner", OWNER },
	{ "plans", PLANS },
	{ "precision", PRECISION },
	{ "primary", PRIMARY },
	{ "quote", QUOTE },
	{ "read", READ },
	{ "real", REAL },
	{ "references", REFERENCES },
	{ "repeatable", REPEATABLE },
	{ "reset", RESET },
	{ "restart", RESTART },
	{ "restrict", RESTRICT },
	{ "returning", RETURNING },
	{ "right", RIGHT },
	{ "rollback", ROLLBACK },
	{ "select", SELECT },
	{ "sequences", SEQUENCES },
	{ "serial", SERIAL },
	{ "serializable", SERIALIZABLE },
	{ "session", SESSION },
	{ "session_user", SESSION_USER },
	{ "set", SET },
	{ "settings", SETTINGS },
	{ "show", SHOW },
	{ "smallint", SMALLINT },
	{ "smallserial", SMALLSERIAL },
	{ "start", START },
	{ "stdin", STDIN },
	{ "stdout", STDOUT },
	{ "summary", SUMMARY },
	{ "table", TABLE },
	{ "temp", TEMP },
	{ "template", TEMPLATE },
	{ "temporary", TEMPORARY },
	{ "text", TEXT },
	{ "then", THEN },
	{ "time", TIME },
	{ "timestamp", TIMESTAMP },
	{ "timestamptz", TIMESTAMPTZ },
	{ "to", TO },
	{ "transaction", TRANSACTION },
	{ "true", TRUE_P },
	{ "truncate", TRUNCATE },
	{ "type", TYPE },
	{ "uncommitted", UNCOMMITTED },
	{ "union", UNION },
	{ "unique", UNIQUE },
	{ "unknown", UNKNOWN },
	{ "unlogged", UNLOGGED },
	{ "update", UPDATE },
	{ "user", USER },
	{ "using", USING },
	{ "uuid", UUID },
	{ "vacuum", VACUUM },
	{ "value", VALUE },
	{ "values", VALUES },
	{ "varchar", VARCHAR },
	{ "varying", VARYING },
	{ "verbose", VERBOSE },
	{ "wal", WAL },
	{ "when", WHEN },
	{ "where", WHERE },
	{ "with", WITH },
	{ "without", WITHOUT },
	{ "work", WORK },
	{ "write", WRITE },
	{ "zone", ZONE },
};

static int
keyword_lookup(const char *word)
{
	int			lo = 0;
	int			hi = (int) (sizeof(keywords) / sizeof(keywords[0])) - 1;

	while (lo <= hi)
	{
		int			mid = (lo + hi) / 2;
		int			cmp = strcmp(word, keywords[mid].word);

		if (cmp == 0)
			return keywords[mid].token;
		else if (cmp < 0)
			hi = mid - 1;
		else
			lo = mid + 1;
	}
	return 0;
}

/* Downcase + truncate an unquoted identifier in place (yytext). */
static int
process_ident(char *text, int len)
{
	int			i;
	int			n = len > 63 ? 63 : len;

	for (i = 0; i < n; i++)
	{
		unsigned char c = (unsigned char) text[i];

		if (c >= 'A' && c <= 'Z')
			text[i] = (char) (c - 'A' + 'a');
	}
	text[n] = '\0';
	return n;
}
%}

%option reentrant
%option bison-bridge
%option bison-locations
%option noyywrap
%option nounput
%option noinput
%option prefix="yy"
%option extra-type="struct SpScanExtra *"

%x XSTR XESTR XDOLQ XCOMMENT

digit		[0-9]
ident_start	[A-Za-z_\200-\377]
ident_cont	[A-Za-z0-9_$\200-\377]
space		[ \t\n\r\f\v]
hexdigit	[0-9A-Fa-f]
exp			[eE][+-]?{digit}+
dolq_cont	[A-Za-z0-9_\200-\377]

%%

{space}+			{ /* skip whitespace */ }

"--"[^\n]*			{ /* line comment */ }

"/*"				{
						yyextra->comment_depth = 1;
						BEGIN(XCOMMENT);
					}
<XCOMMENT>{
	"/*"			{ yyextra->comment_depth++; }
	"*/"			{
						if (--yyextra->comment_depth == 0)
							BEGIN(INITIAL);
					}
	[^*/]+			{ /* skip */ }
	.				{ /* skip */ }
	<<EOF>>			{
						scan_error(yyextra, yylloc->first_column,
								   "unterminated /* comment");
						BEGIN(INITIAL);
						return 0;
					}
}

{ident_start}{ident_cont}*	{
						int		n = process_ident(yytext, yyleng);
						int		tok = keyword_lookup(yytext);

						if (tok != 0)
							return tok;
						yylval->str = sp_arena_strdup(yyextra->ctx,
													  yytext, n);
						return IDENT;
					}

\"([^"]|\"\")+\"	{
						/* quoted identifier */
						buf_reset(yyextra);
						{
							int i;
							for (i = 1; i < yyleng - 1; i++)
							{
								if (yytext[i] == '"' &&
									yytext[i + 1] == '"')
									i++;
								buf_addc(yyextra, yytext[i]);
							}
						}
						if (yyextra->strbuf_len > 63)
						{
							yyextra->strbuf_len = 63;
							yyextra->strbuf[63] = '\0';
						}
						yylval->str = buf_finish(yyextra);
						return IDENT;
					}

\"\"				{
						scan_error(yyextra, yylloc->first_column,
								   "zero-length delimited identifier");
						yylval->str = sp_arena_strdup(yyextra->ctx, "", 0);
						return IDENT;
					}

{digit}({digit}|_)*	{
						char	buf[64];
						int		i, j = 0;
						char   *end;
						long long v;

						for (i = 0; i < yyleng && j < 63; i++)
							if (yytext[i] != '_')
								buf[j++] = yytext[i];
						buf[j] = '\0';
						errno = 0;
						v = strtoll(buf, &end, 10);
						if (errno == ERANGE)
						{
							/* too large for int8: float literal,
							 * as in PostgreSQL */
							yylval->str = sp_arena_strdup(yyextra->ctx,
														  buf, j);
							return FCONST;
						}
						yylval->ival = v;
						return ICONST;
					}

0[xX]{hexdigit}({hexdigit}|_)*	{
						char	buf[64];
						int		i, j = 0;

						for (i = 0; i < yyleng && j < 63; i++)
							if (yytext[i] != '_')
								buf[j++] = yytext[i];
						buf[j] = '\0';
						yylval->ival = strtoll(buf, NULL, 16);
						return ICONST;
					}

0[oO][0-7]([0-7]|_)*	{
						yylval->ival = strtoll(yytext + 2, NULL, 8);
						return ICONST;
					}

0[bB][01]([01]|_)*	{
						yylval->ival = strtoll(yytext + 2, NULL, 2);
						return ICONST;
					}

({digit}({digit}|_)*\.{digit}*|\.{digit}+)({exp})?	{
						yylval->str = sp_arena_strdup(yyextra->ctx,
													  yytext, yyleng);
						return FCONST;
					}

{digit}({digit}|_)*{exp}	{
						yylval->str = sp_arena_strdup(yyextra->ctx,
													  yytext, yyleng);
						return FCONST;
					}

\$[0-9]+			{
						yylval->ival = strtoll(yytext + 1, NULL, 10);
						return PARAM;
					}

\$({ident_start}{dolq_cont}*)?\$	{
						yyextra->dollar_tag = malloc(yyleng + 1);
						memcpy(yyextra->dollar_tag, yytext, yyleng + 1);
						yyextra->token_start = yylloc->first_column;
						buf_reset(yyextra);
						BEGIN(XDOLQ);
					}

<XDOLQ>{
	\$({ident_start}{dolq_cont}*)?\$	{
						if (strcmp(yytext, yyextra->dollar_tag) == 0)
						{
							free(yyextra->dollar_tag);
							yyextra->dollar_tag = NULL;
							BEGIN(INITIAL);
							yylloc->first_column =
								yyextra->token_start;
							yylval->str = buf_finish(yyextra);
							return SCONST;
						}
						buf_addn(yyextra, yytext, yyleng);
					}
	[^$]+			{ buf_addn(yyextra, yytext, yyleng); }
	\$				{ buf_addc(yyextra, '$'); }
	<<EOF>>			{
						scan_error(yyextra, yyextra->token_start,
								   "unterminated dollar-quoted string");
						BEGIN(INITIAL);
						yylval->str = buf_finish(yyextra);
						return SCONST;
					}
}

[eE]'				{
						yyextra->token_start = yylloc->first_column;
						buf_reset(yyextra);
						BEGIN(XESTR);
					}

[bBxX]'[^']*'		{
						/* bit-string literal: SCONST (deviation) */
						yylval->str = sp_arena_strdup(yyextra->ctx,
													  yytext + 2,
													  yyleng - 3);
						return SCONST;
					}

'					{
						yyextra->token_start = yylloc->first_column;
						buf_reset(yyextra);
						BEGIN(XSTR);
					}

<XSTR>{
	''				{ buf_addc(yyextra, '\''); }
	'				{
						BEGIN(INITIAL);
						yylloc->first_column = yyextra->token_start;
						yylval->str = buf_finish(yyextra);
						return SCONST;
					}
	[^']+			{ buf_addn(yyextra, yytext, yyleng); }
	<<EOF>>			{
						scan_error(yyextra, yyextra->token_start,
								   "unterminated quoted string");
						BEGIN(INITIAL);
						yylval->str = buf_finish(yyextra);
						return SCONST;
					}
}

<XESTR>{
	''				{ buf_addc(yyextra, '\''); }
	'				{
						BEGIN(INITIAL);
						yylloc->first_column = yyextra->token_start;
						yylval->str = buf_finish(yyextra);
						return SCONST;
					}
	\\[btnfrv]		{
						char c = yytext[1];
						buf_addc(yyextra,
								 c == 'b' ? '\b' : c == 't' ? '\t' :
								 c == 'n' ? '\n' : c == 'f' ? '\f' :
								 c == 'r' ? '\r' : '\v');
					}
	\\x{hexdigit}{1,2}	{
						buf_addc(yyextra,
								 (char) strtol(yytext + 2, NULL, 16));
					}
	\\[0-7]{1,3}	{
						buf_addc(yyextra,
								 (char) strtol(yytext + 1, NULL, 8));
					}
	\\u{hexdigit}{4}	{
						/* encode as UTF-8 */
						long cp = strtol(yytext + 2, NULL, 16);
						if (cp < 0x80)
							buf_addc(yyextra, (char) cp);
						else if (cp < 0x800)
						{
							buf_addc(yyextra, (char) (0xC0 | (cp >> 6)));
							buf_addc(yyextra,
									 (char) (0x80 | (cp & 0x3F)));
						}
						else
						{
							buf_addc(yyextra, (char) (0xE0 | (cp >> 12)));
							buf_addc(yyextra,
									 (char) (0x80 | ((cp >> 6) & 0x3F)));
							buf_addc(yyextra,
									 (char) (0x80 | (cp & 0x3F)));
						}
					}
	\\.				{ buf_addc(yyextra, yytext[1]); }
	[^'\\]+			{ buf_addn(yyextra, yytext, yyleng); }
	<<EOF>>			{
						scan_error(yyextra, yyextra->token_start,
								   "unterminated quoted string");
						BEGIN(INITIAL);
						yylval->str = buf_finish(yyextra);
						return SCONST;
					}
}

"<="				{ return LESS_EQUALS; }
">="				{ return GREATER_EQUALS; }
"<>"				{ return NOT_EQUALS; }
"!="				{ return NOT_EQUALS; }
"::"				{ return TYPECAST; }
	/* Regex match and LIKE-pattern operators (PostgreSQL Op tokens). */
"!~~*" |
"~~*" |
"!~~" |
"~~" |
"!~*" |
"~*" |
"!~" |
"~" {
					yylval->str = sp_arena_strdup(yyextra->ctx,
												  yytext, yyleng);
					return Op;
				}
"||"				{
						yylval->str = sp_arena_strdup(yyextra->ctx,
													  "||", 2);
						return Op;
					}

[-+*/%^<>=.,;()\[\]]	{ return yytext[0]; }

.					{
						scan_error(yyextra, yylloc->first_column,
								   "invalid character");
						return yytext[0];
					}

%%
