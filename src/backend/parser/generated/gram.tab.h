/* A Bison parser, made by GNU Bison 3.8.2.  */

/* Bison interface for Yacc-like parsers in C

   Copyright (C) 1984, 1989-1990, 2000-2015, 2018-2021 Free Software Foundation,
   Inc.

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.  */

/* As a special exception, you may create a larger work that contains
   part or all of the Bison parser skeleton and distribute that work
   under terms of your choice, so long as that work isn't itself a
   parser generator using the skeleton or a modified version thereof
   as a parser skeleton.  Alternatively, if you modify or redistribute
   the parser skeleton itself, you may (at your option) remove this
   special exception, which will cause the skeleton and the resulting
   Bison output files to be licensed under the GNU General Public
   License without this special exception.

   This special exception was added by the Free Software Foundation in
   version 2.2 of Bison.  */

/* DO NOT RELY ON FEATURES THAT ARE NOT DOCUMENTED in the manual,
   especially those whose name start with YY_ or yy_.  They are
   private implementation details that can be changed or removed.  */

#ifndef YY_YY_SRC_BACKEND_PARSER_GENERATED_GRAM_TAB_H_INCLUDED
# define YY_YY_SRC_BACKEND_PARSER_GENERATED_GRAM_TAB_H_INCLUDED
/* Debug traces.  */
#ifndef YYDEBUG
# define YYDEBUG 0
#endif
#if YYDEBUG
extern int yydebug;
#endif
/* "%code requires" blocks.  */
#line 17 "src/backend/parser/gram.y"

typedef struct SpParseCtx SpParseCtx;
typedef struct SpNode SpNode;
typedef struct SpList SpList;
typedef struct SpStrList SpStrList;

/* Enum ordinals shared with parsenodes.zig. */
/* AExpr.Kind */ enum { SP_AEXPR_OP=0, SP_AEXPR_IN, SP_AEXPR_NOT_IN,
	SP_AEXPR_BETWEEN, SP_AEXPR_NOT_BETWEEN, SP_AEXPR_LIKE, SP_AEXPR_NOT_LIKE,
	SP_AEXPR_ILIKE, SP_AEXPR_NOT_ILIKE, SP_AEXPR_NULLIF };
/* BoolExpr.Op */ enum { SP_BOOL_AND=0, SP_BOOL_OR, SP_BOOL_NOT };
/* BooleanTest.Kind */ enum { SP_IS_TRUE=0, SP_IS_NOT_TRUE, SP_IS_FALSE,
	SP_IS_NOT_FALSE, SP_IS_UNKNOWN, SP_IS_NOT_UNKNOWN };
/* SubLink.Type */ enum { SP_SUBLINK_EXISTS=0, SP_SUBLINK_ANY,
	SP_SUBLINK_ALL, SP_SUBLINK_SCALAR };
/* SQLValueFunction.Op */ enum { SP_SVF_CURRENT_TIMESTAMP=0,
	SP_SVF_CURRENT_DATE, SP_SVF_CURRENT_TIME, SP_SVF_LOCALTIMESTAMP,
	SP_SVF_CURRENT_USER, SP_SVF_SESSION_USER, SP_SVF_USER };
/* JoinExpr.Type */ enum { SP_JOIN_INNER=0, SP_JOIN_LEFT, SP_JOIN_RIGHT,
	SP_JOIN_FULL, SP_JOIN_CROSS };
/* SortBy.Dir */ enum { SP_SORT_DEFAULT=0, SP_SORT_ASC, SP_SORT_DESC };
/* SortBy.Nulls */ enum { SP_NULLS_DEFAULT=0, SP_NULLS_FIRST, SP_NULLS_LAST };
/* Constraint.Type */ enum { SP_CONSTR_PRIMARY_KEY=0, SP_CONSTR_UNIQUE,
	SP_CONSTR_NOT_NULL, SP_CONSTR_NULL, SP_CONSTR_DEFAULT, SP_CONSTR_CHECK };
/* AlterTableCmd.Subtype */ enum { SP_AT_ADD_PRIMARY_KEY=0, SP_AT_ADD_UNIQUE,
	SP_AT_ADD_COLUMN, SP_AT_DROP_COLUMN };
/* DropStmt.ObjectType */ enum { SP_DROP_TABLE=0, SP_DROP_INDEX,
	SP_DROP_DATABASE };
/* TransactionStmt.Kind */ enum { SP_TXN_BEGIN=0, SP_TXN_COMMIT,
	SP_TXN_ROLLBACK };
/* VariableSetStmt.Kind */ enum { SP_VAR_SET=0, SP_VAR_RESET,
	SP_VAR_RESET_ALL, SP_VAR_SET_LOCAL };
/* SelectStmt.SetOperation */ enum { SP_SETOP_NONE=0, SP_SETOP_UNION,
	SP_SETOP_INTERSECT, SP_SETOP_EXCEPT };

SpList *sp_list_append(SpParseCtx *ctx, SpList *list, SpNode *item);
SpStrList *sp_strlist_append(SpParseCtx *ctx, SpStrList *list, const char *s);
char *sp_arena_strdup(SpParseCtx *ctx, const char *s, unsigned long len);
void sp_add_stmt(SpParseCtx *ctx, SpNode *stmt);
void sp_set_error(SpParseCtx *ctx, int pos, const char *msg);

SpNode *sp_string(SpParseCtx *, const char *);
SpNode *sp_a_star(SpParseCtx *);
SpNode *sp_int_const(SpParseCtx *, long long);
SpNode *sp_float_const(SpParseCtx *, const char *);
SpNode *sp_string_const(SpParseCtx *, const char *);
SpNode *sp_bool_const(SpParseCtx *, int);
SpNode *sp_null_const(SpParseCtx *);
SpNode *sp_column_ref(SpParseCtx *, SpList *);
SpNode *sp_param_ref(SpParseCtx *, int);
SpNode *sp_a_expr(SpParseCtx *, int, const char *, SpNode *, SpNode *);
SpNode *sp_bool_expr(SpParseCtx *, int, SpList *);
SpNode *sp_func_call(SpParseCtx *, SpStrList *, SpList *, int, int);
SpNode *sp_type_name(SpParseCtx *, SpStrList *, SpList *, int);
SpNode *sp_type_cast(SpParseCtx *, SpNode *, SpNode *);
SpNode *sp_collate_clause(SpParseCtx *, SpNode *, SpStrList *);
SpNode *sp_null_test(SpParseCtx *, SpNode *, int);
SpNode *sp_boolean_test(SpParseCtx *, SpNode *, int);
SpNode *sp_case_when(SpParseCtx *, SpNode *, SpNode *);
SpNode *sp_case_expr(SpParseCtx *, SpNode *, SpList *, SpNode *);
SpNode *sp_coalesce(SpParseCtx *, SpList *);
SpNode *sp_sublink(SpParseCtx *, int, SpNode *, SpNode *);
SpNode *sp_sql_value_function(SpParseCtx *, int);
SpNode *sp_values_row(SpParseCtx *, SpList *);
SpNode *sp_res_target(SpParseCtx *, const char *, SpNode *);
SpNode *sp_alias(SpParseCtx *, const char *, SpStrList *);
SpNode *sp_range_var(SpParseCtx *, const char *, const char *, SpNode *);
SpNode *sp_join_expr(SpParseCtx *, int, SpNode *, SpNode *, SpNode *,
					 SpStrList *, SpNode *);
SpNode *sp_range_subselect(SpParseCtx *, SpNode *, SpNode *);
SpNode *sp_range_function(SpParseCtx *, SpNode *, SpNode *);
SpNode *sp_sort_by(SpParseCtx *, SpNode *, int, int);
SpNode *sp_column_def(SpParseCtx *, const char *, SpNode *, SpList *);
SpNode *sp_constraint(SpParseCtx *, int, const char *, SpStrList *, SpNode *);
SpNode *sp_index_elem(SpParseCtx *, const char *, SpNode *, int, int);
SpNode *sp_alter_cmd(SpParseCtx *, int, SpNode *, const char *, int);
SpNode *sp_def_elem(SpParseCtx *, const char *, SpNode *);
SpNode *sp_select(SpParseCtx *, int, SpList *, SpList *, SpNode *, SpList *,
				  SpNode *, SpList *, SpNode *, SpNode *);
SpNode *sp_set_op(SpParseCtx *, int, int, SpNode *, SpNode *);
SpNode *sp_select_sort_limit(SpParseCtx *, SpNode *, SpList *, SpNode *,
							 SpNode *);
SpNode *sp_values_select(SpParseCtx *, SpList *);
SpNode *sp_insert(SpParseCtx *, SpNode *, SpStrList *, SpNode *, SpList *,
				  SpList *);
SpNode *sp_update(SpParseCtx *, SpNode *, SpList *, SpList *, SpNode *,
				  SpList *);
SpNode *sp_delete(SpParseCtx *, SpNode *, SpList *, SpNode *, SpList *);
SpNode *sp_create_table(SpParseCtx *, SpNode *, SpList *, int, int, int,
						SpList *);
SpNode *sp_create_index(SpParseCtx *, const char *, SpNode *, SpList *, int,
						int, SpNode *);
SpNode *sp_drop(SpParseCtx *, SpList *, int, int);
SpNode *sp_alter_table(SpParseCtx *, SpNode *, SpList *);
SpNode *sp_create_database(SpParseCtx *, const char *, SpList *);
SpNode *sp_transaction(SpParseCtx *, int, const char *);
SpNode *sp_copy(SpParseCtx *, SpNode *, SpStrList *, int, const char *,
				SpList *);
SpNode *sp_vacuum(SpParseCtx *, int, int, SpList *);
SpNode *sp_truncate(SpParseCtx *, SpList *, int, int);
SpNode *sp_variable_set(SpParseCtx *, int, const char *, SpList *);
SpNode *sp_variable_show(SpParseCtx *, const char *);
SpNode *sp_explain(SpParseCtx *, SpNode *, SpList *);
SpNode *sp_set_alias(SpParseCtx *, SpNode *, SpNode *);
SpNode *sp_vacuum_opts(SpParseCtx *, SpList *, SpList *);

/* Scanner extra state (scan.l %option extra-type). */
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

#line 170 "src/backend/parser/generated/gram.tab.h"

/* Token kinds.  */
#ifndef YYTOKENTYPE
# define YYTOKENTYPE
  enum yytokentype
  {
    YYEMPTY = -2,
    YYEOF = 0,                     /* "end of file"  */
    YYerror = 256,                 /* error  */
    YYUNDEF = 257,                 /* "invalid token"  */
    IDENT = 258,                   /* IDENT  */
    SCONST = 259,                  /* SCONST  */
    FCONST = 260,                  /* FCONST  */
    ICONST = 261,                  /* ICONST  */
    PARAM = 262,                   /* PARAM  */
    Op = 263,                      /* Op  */
    TYPECAST = 264,                /* TYPECAST  */
    LESS_EQUALS = 265,             /* LESS_EQUALS  */
    GREATER_EQUALS = 266,          /* GREATER_EQUALS  */
    NOT_EQUALS = 267,              /* NOT_EQUALS  */
    SELECT = 268,                  /* SELECT  */
    FROM = 269,                    /* FROM  */
    WHERE = 270,                   /* WHERE  */
    GROUP = 271,                   /* GROUP  */
    BY = 272,                      /* BY  */
    HAVING = 273,                  /* HAVING  */
    ORDER = 274,                   /* ORDER  */
    LIMIT = 275,                   /* LIMIT  */
    OFFSET = 276,                  /* OFFSET  */
    UNION = 277,                   /* UNION  */
    INTERSECT = 278,               /* INTERSECT  */
    EXCEPT = 279,                  /* EXCEPT  */
    ALL = 280,                     /* ALL  */
    DISTINCT = 281,                /* DISTINCT  */
    INSERT = 282,                  /* INSERT  */
    INTO = 283,                    /* INTO  */
    VALUES = 284,                  /* VALUES  */
    UPDATE = 285,                  /* UPDATE  */
    SET = 286,                     /* SET  */
    DELETE = 287,                  /* DELETE  */
    CREATE = 288,                  /* CREATE  */
    TABLE = 289,                   /* TABLE  */
    INDEX = 290,                   /* INDEX  */
    DROP = 291,                    /* DROP  */
    ALTER = 292,                   /* ALTER  */
    ADD = 293,                     /* ADD  */
    PRIMARY = 294,                 /* PRIMARY  */
    KEY = 295,                     /* KEY  */
    DATABASE = 296,                /* DATABASE  */
    BEGIN_P = 297,                 /* BEGIN_P  */
    COMMIT = 298,                  /* COMMIT  */
    ROLLBACK = 299,                /* ROLLBACK  */
    END = 300,                     /* END  */
    COPY = 301,                    /* COPY  */
    VACUUM = 302,                  /* VACUUM  */
    ANALYZE = 303,                 /* ANALYZE  */
    ANALYSE = 304,                 /* ANALYSE  */
    TRUNCATE = 305,                /* TRUNCATE  */
    JOIN = 306,                    /* JOIN  */
    ON = 307,                      /* ON  */
    USING = 308,                   /* USING  */
    LEFT = 309,                    /* LEFT  */
    RIGHT = 310,                   /* RIGHT  */
    FULL = 311,                    /* FULL  */
    INNER = 312,                   /* INNER  */
    OUTER = 313,                   /* OUTER  */
    CROSS = 314,                   /* CROSS  */
    AS = 315,                      /* AS  */
    AND = 316,                     /* AND  */
    OR = 317,                      /* OR  */
    NOT = 318,                     /* NOT  */
    IS = 319,                      /* IS  */
    IN_P = 320,                    /* IN_P  */
    LIKE = 321,                    /* LIKE  */
    ILIKE = 322,                   /* ILIKE  */
    CASE = 323,                    /* CASE  */
    WHEN = 324,                    /* WHEN  */
    THEN = 325,                    /* THEN  */
    ELSE = 326,                    /* ELSE  */
    CAST = 327,                    /* CAST  */
    EXISTS = 328,                  /* EXISTS  */
    BETWEEN = 329,                 /* BETWEEN  */
    CHECK = 330,                   /* CHECK  */
    CONSTRAINT = 331,              /* CONSTRAINT  */
    DEFAULT = 332,                 /* DEFAULT  */
    UNIQUE = 333,                  /* UNIQUE  */
    IF = 334,                      /* IF  */
    TO = 335,                      /* TO  */
    WITH = 336,                    /* WITH  */
    WITHOUT = 337,                 /* WITHOUT  */
    RETURNING = 338,               /* RETURNING  */
    EXPLAIN = 339,                 /* EXPLAIN  */
    SHOW = 340,                    /* SHOW  */
    RESET = 341,                   /* RESET  */
    DISCARD = 342,                 /* DISCARD  */
    START = 343,                   /* START  */
    TRANSACTION = 344,             /* TRANSACTION  */
    WORK = 345,                    /* WORK  */
    LOCAL = 346,                   /* LOCAL  */
    SESSION = 347,                 /* SESSION  */
    TEMP = 348,                    /* TEMP  */
    TEMPORARY = 349,               /* TEMPORARY  */
    UNLOGGED = 350,                /* UNLOGGED  */
    ASC = 351,                     /* ASC  */
    DESC = 352,                    /* DESC  */
    FIRST = 353,                   /* FIRST  */
    LAST = 354,                    /* LAST  */
    CURRENT_TIMESTAMP = 355,       /* CURRENT_TIMESTAMP  */
    CURRENT_DATE = 356,            /* CURRENT_DATE  */
    CURRENT_TIME = 357,            /* CURRENT_TIME  */
    LOCALTIMESTAMP = 358,          /* LOCALTIMESTAMP  */
    CURRENT_USER = 359,            /* CURRENT_USER  */
    SESSION_USER = 360,            /* SESSION_USER  */
    USER = 361,                    /* USER  */
    TRUE_P = 362,                  /* TRUE_P  */
    FALSE_P = 363,                 /* FALSE_P  */
    NULL_P = 364,                  /* NULL_P  */
    ISNULL = 365,                  /* ISNULL  */
    NOTNULL = 366,                 /* NOTNULL  */
    REFERENCES = 367,              /* REFERENCES  */
    FOREIGN = 368,                 /* FOREIGN  */
    INITIALLY = 369,               /* INITIALLY  */
    DEFERRED = 370,                /* DEFERRED  */
    IMMEDIATE = 371,               /* IMMEDIATE  */
    CONTINUE = 372,                /* CONTINUE  */
    UNKNOWN = 373,                 /* UNKNOWN  */
    COALESCE = 374,                /* COALESCE  */
    NULLIF = 375,                  /* NULLIF  */
    INT = 376,                     /* INT  */
    INTEGER = 377,                 /* INTEGER  */
    BIGINT = 378,                  /* BIGINT  */
    SMALLINT = 379,                /* SMALLINT  */
    INT2 = 380,                    /* INT2  */
    INT4 = 381,                    /* INT4  */
    INT8 = 382,                    /* INT8  */
    REAL = 383,                    /* REAL  */
    DOUBLE = 384,                  /* DOUBLE  */
    PRECISION = 385,               /* PRECISION  */
    FLOAT = 386,                   /* FLOAT  */
    VARCHAR = 387,                 /* VARCHAR  */
    CHAR = 388,                    /* CHAR  */
    CHARACTER = 389,               /* CHARACTER  */
    VARYING = 390,                 /* VARYING  */
    TEXT = 391,                    /* TEXT  */
    BOOLEAN = 392,                 /* BOOLEAN  */
    BOOL = 393,                    /* BOOL  */
    TIMESTAMP = 394,               /* TIMESTAMP  */
    TIMESTAMPTZ = 395,             /* TIMESTAMPTZ  */
    DATE = 396,                    /* DATE  */
    TIME = 397,                    /* TIME  */
    ZONE = 398,                    /* ZONE  */
    OWNER = 399,                   /* OWNER  */
    TEMPLATE = 400,                /* TEMPLATE  */
    ENCODING = 401,                /* ENCODING  */
    FREEZE = 402,                  /* FREEZE  */
    FORMAT = 403,                  /* FORMAT  */
    CSV = 404,                     /* CSV  */
    HEADER = 405,                  /* HEADER  */
    DELIMITER = 406,               /* DELIMITER  */
    QUOTE = 407,                   /* QUOTE  */
    ESCAPE = 408,                  /* ESCAPE  */
    STDIN = 409,                   /* STDIN  */
    STDOUT = 410,                  /* STDOUT  */
    ISOLATION = 411,               /* ISOLATION  */
    LEVEL = 412,                   /* LEVEL  */
    READ = 413,                    /* READ  */
    COMMITTED = 414,               /* COMMITTED  */
    REPEATABLE = 415,              /* REPEATABLE  */
    SERIALIZABLE = 416,            /* SERIALIZABLE  */
    UNCOMMITTED = 417,             /* UNCOMMITTED  */
    VERBOSE = 418,                 /* VERBOSE  */
    IDENTITY = 419,                /* IDENTITY  */
    RESTART = 420,                 /* RESTART  */
    CASCADE = 421,                 /* CASCADE  */
    RESTRICT = 422,                /* RESTRICT  */
    OFF = 423,                     /* OFF  */
    ONLY = 424,                    /* ONLY  */
    COLUMN = 425,                  /* COLUMN  */
    FILLFACTOR = 426,              /* FILLFACTOR  */
    BINARY = 427,                  /* BINARY  */
    FORCE = 428,                   /* FORCE  */
    NULLS = 429,                   /* NULLS  */
    DEFERRABLE = 430,              /* DEFERRABLE  */
    PLANS = 431,                   /* PLANS  */
    SEQUENCES = 432,               /* SEQUENCES  */
    COSTS = 433,                   /* COSTS  */
    BUFFERS = 434,                 /* BUFFERS  */
    SUMMARY = 435,                 /* SUMMARY  */
    SETTINGS = 436,                /* SETTINGS  */
    WAL = 437,                     /* WAL  */
    GENERIC_PLAN = 438,            /* GENERIC_PLAN  */
    MEMORY = 439,                  /* MEMORY  */
    SERIAL = 440,                  /* SERIAL  */
    BIGSERIAL = 441,               /* BIGSERIAL  */
    SMALLSERIAL = 442,             /* SMALLSERIAL  */
    NUMERIC = 443,                 /* NUMERIC  */
    DECIMAL = 444,                 /* DECIMAL  */
    MONEY = 445,                   /* MONEY  */
    BYTEA = 446,                   /* BYTEA  */
    UUID = 447,                    /* UUID  */
    JSON = 448,                    /* JSON  */
    JSONB = 449,                   /* JSONB  */
    NAME = 450,                    /* NAME  */
    VALUE = 451,                   /* VALUE  */
    TYPE = 452,                    /* TYPE  */
    BTREE = 453,                   /* BTREE  */
    METHOD = 454,                  /* METHOD  */
    CONNECTION = 455,              /* CONNECTION  */
    OIDS = 456,                    /* OIDS  */
    WRITE = 457,                   /* WRITE  */
    OPERATOR = 458,                /* OPERATOR  */
    COLLATE = 459,                 /* COLLATE  */
    UMINUS = 460                   /* UMINUS  */
  };
  typedef enum yytokentype yytoken_kind_t;
#endif

/* Value type.  */
#if ! defined YYSTYPE && ! defined YYSTYPE_IS_DECLARED
union YYSTYPE
{
#line 172 "src/backend/parser/gram.y"

	long long	ival;
	char	   *str;
	SpNode	   *node;
	SpList	   *list;
	SpStrList  *strlist;
	struct { SpNode *limit; SpNode *offset; } limit_clause;
	struct { int dir; int nulls; } sort_dir;
	struct { SpNode *select_stmt; SpList *values; } insert_rest;
	struct { SpNode *quals; SpStrList *using_cols; } join_quals;

#line 404 "src/backend/parser/generated/gram.tab.h"

};
typedef union YYSTYPE YYSTYPE;
# define YYSTYPE_IS_TRIVIAL 1
# define YYSTYPE_IS_DECLARED 1
#endif

/* Location type.  */
#if ! defined YYLTYPE && ! defined YYLTYPE_IS_DECLARED
typedef struct YYLTYPE YYLTYPE;
struct YYLTYPE
{
  int first_line;
  int first_column;
  int last_line;
  int last_column;
};
# define YYLTYPE_IS_DECLARED 1
# define YYLTYPE_IS_TRIVIAL 1
#endif




int yyparse (void *scanner, SpParseCtx *ctx);


#endif /* !YY_YY_SRC_BACKEND_PARSER_GENERATED_GRAM_TAB_H_INCLUDED  */
