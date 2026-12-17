/*-------------------------------------------------------------------------
 *
 * scan.l
 *	  simplepg scanner: reduced port of PostgreSQL's scan.l (19.0).
 *
 * Phase 0 stub: keywords/integers/semicolon only, matching gram.y.
 *
 * DEVIATION: reentrant scanner (%option reentrant), because simplepg
 * backends are threads, not processes (design/07 section 4).
 *
 *-------------------------------------------------------------------------
 */
%{
#include <stdlib.h>
#include <string.h>
#include <strings.h>

#include "gram.tab.h"
%}

%option reentrant
%option bison-bridge
%option noyywrap
%option nounput
%option noinput
%option prefix="yy"

digit		[0-9]
space		[ \t\n\r\f\v]

%%

{space}+			{ /* skip whitespace */ }

[Ss][Ee][Ll][Ee][Cc][Tt]	{ return SELECT; }

{digit}+			{
						yylval->ival = strtol(yytext, NULL, 10);
						return INTEGER;
					}

";"					{ return ';'; }

.					{ return yytext[0]; }

%%
