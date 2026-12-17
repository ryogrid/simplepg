/* A Bison parser, made by GNU Bison 3.8.2.  */

/* Bison implementation for Yacc-like parsers in C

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

/* C LALR(1) parser skeleton written by Richard Stallman, by
   simplifying the original so-called "semantic" parser.  */

/* DO NOT RELY ON FEATURES THAT ARE NOT DOCUMENTED in the manual,
   especially those whose name start with YY_ or yy_.  They are
   private implementation details that can be changed or removed.  */

/* All symbols defined below should begin with yy or YY, to avoid
   infringing on user name space.  This should be done even for local
   variables, as they might otherwise be expanded by user macros.
   There are some unavoidable exceptions within include files to
   define necessary library symbols; they are noted "INFRINGES ON
   USER NAME SPACE" below.  */

/* Identify Bison output, and Bison version.  */
#define YYBISON 30802

/* Bison version string.  */
#define YYBISON_VERSION "3.8.2"

/* Skeleton name.  */
#define YYSKELETON_NAME "yacc.c"

/* Pure parsers.  */
#define YYPURE 2

/* Push parsers.  */
#define YYPUSH 0

/* Pull parsers.  */
#define YYPULL 1




/* First part of user prologue.  */
#line 136 "src/backend/parser/gram.y"

#include <stdlib.h>
#include <string.h>

#include "gram.tab.h"
#include "scan.h"

#define CTX ctx
#define LAPPEND(list, item) sp_list_append(CTX, (list), (item))
#define SAPPEND(list, s) sp_strlist_append(CTX, (list), (s))
#define L1(item) sp_list_append(CTX, NULL, (item))
#define L2(a, b) sp_list_append(CTX, L1(a), (b))
#define S1(s) sp_strlist_append(CTX, NULL, (s))
#define S2(a, b) sp_strlist_append(CTX, S1(a), (b))
#define BOOLOP(op, a, b) sp_bool_expr(CTX, (op), L2((a), (b)))
#define OPEXPR(op, a, b) sp_a_expr(CTX, SP_AEXPR_OP, (op), (a), (b))

void yyerror(YYLTYPE *loc, void *scanner, SpParseCtx *ctx,
			 const char *message);

#line 92 "src/backend/parser/generated/gram.tab.c"

# ifndef YY_CAST
#  ifdef __cplusplus
#   define YY_CAST(Type, Val) static_cast<Type> (Val)
#   define YY_REINTERPRET_CAST(Type, Val) reinterpret_cast<Type> (Val)
#  else
#   define YY_CAST(Type, Val) ((Type) (Val))
#   define YY_REINTERPRET_CAST(Type, Val) ((Type) (Val))
#  endif
# endif
# ifndef YY_NULLPTR
#  if defined __cplusplus
#   if 201103L <= __cplusplus
#    define YY_NULLPTR nullptr
#   else
#    define YY_NULLPTR 0
#   endif
#  else
#   define YY_NULLPTR ((void*)0)
#  endif
# endif

#include "gram.tab.h"
/* Symbol kind.  */
enum yysymbol_kind_t
{
  YYSYMBOL_YYEMPTY = -2,
  YYSYMBOL_YYEOF = 0,                      /* "end of file"  */
  YYSYMBOL_YYerror = 1,                    /* error  */
  YYSYMBOL_YYUNDEF = 2,                    /* "invalid token"  */
  YYSYMBOL_IDENT = 3,                      /* IDENT  */
  YYSYMBOL_SCONST = 4,                     /* SCONST  */
  YYSYMBOL_FCONST = 5,                     /* FCONST  */
  YYSYMBOL_ICONST = 6,                     /* ICONST  */
  YYSYMBOL_PARAM = 7,                      /* PARAM  */
  YYSYMBOL_Op = 8,                         /* Op  */
  YYSYMBOL_TYPECAST = 9,                   /* TYPECAST  */
  YYSYMBOL_LESS_EQUALS = 10,               /* LESS_EQUALS  */
  YYSYMBOL_GREATER_EQUALS = 11,            /* GREATER_EQUALS  */
  YYSYMBOL_NOT_EQUALS = 12,                /* NOT_EQUALS  */
  YYSYMBOL_SELECT = 13,                    /* SELECT  */
  YYSYMBOL_FROM = 14,                      /* FROM  */
  YYSYMBOL_WHERE = 15,                     /* WHERE  */
  YYSYMBOL_GROUP = 16,                     /* GROUP  */
  YYSYMBOL_BY = 17,                        /* BY  */
  YYSYMBOL_HAVING = 18,                    /* HAVING  */
  YYSYMBOL_ORDER = 19,                     /* ORDER  */
  YYSYMBOL_LIMIT = 20,                     /* LIMIT  */
  YYSYMBOL_OFFSET = 21,                    /* OFFSET  */
  YYSYMBOL_UNION = 22,                     /* UNION  */
  YYSYMBOL_INTERSECT = 23,                 /* INTERSECT  */
  YYSYMBOL_EXCEPT = 24,                    /* EXCEPT  */
  YYSYMBOL_ALL = 25,                       /* ALL  */
  YYSYMBOL_DISTINCT = 26,                  /* DISTINCT  */
  YYSYMBOL_INSERT = 27,                    /* INSERT  */
  YYSYMBOL_INTO = 28,                      /* INTO  */
  YYSYMBOL_VALUES = 29,                    /* VALUES  */
  YYSYMBOL_UPDATE = 30,                    /* UPDATE  */
  YYSYMBOL_SET = 31,                       /* SET  */
  YYSYMBOL_DELETE = 32,                    /* DELETE  */
  YYSYMBOL_CREATE = 33,                    /* CREATE  */
  YYSYMBOL_TABLE = 34,                     /* TABLE  */
  YYSYMBOL_INDEX = 35,                     /* INDEX  */
  YYSYMBOL_DROP = 36,                      /* DROP  */
  YYSYMBOL_ALTER = 37,                     /* ALTER  */
  YYSYMBOL_ADD = 38,                       /* ADD  */
  YYSYMBOL_PRIMARY = 39,                   /* PRIMARY  */
  YYSYMBOL_KEY = 40,                       /* KEY  */
  YYSYMBOL_DATABASE = 41,                  /* DATABASE  */
  YYSYMBOL_BEGIN_P = 42,                   /* BEGIN_P  */
  YYSYMBOL_COMMIT = 43,                    /* COMMIT  */
  YYSYMBOL_ROLLBACK = 44,                  /* ROLLBACK  */
  YYSYMBOL_END = 45,                       /* END  */
  YYSYMBOL_COPY = 46,                      /* COPY  */
  YYSYMBOL_VACUUM = 47,                    /* VACUUM  */
  YYSYMBOL_ANALYZE = 48,                   /* ANALYZE  */
  YYSYMBOL_ANALYSE = 49,                   /* ANALYSE  */
  YYSYMBOL_TRUNCATE = 50,                  /* TRUNCATE  */
  YYSYMBOL_JOIN = 51,                      /* JOIN  */
  YYSYMBOL_ON = 52,                        /* ON  */
  YYSYMBOL_USING = 53,                     /* USING  */
  YYSYMBOL_LEFT = 54,                      /* LEFT  */
  YYSYMBOL_RIGHT = 55,                     /* RIGHT  */
  YYSYMBOL_FULL = 56,                      /* FULL  */
  YYSYMBOL_INNER = 57,                     /* INNER  */
  YYSYMBOL_OUTER = 58,                     /* OUTER  */
  YYSYMBOL_CROSS = 59,                     /* CROSS  */
  YYSYMBOL_AS = 60,                        /* AS  */
  YYSYMBOL_AND = 61,                       /* AND  */
  YYSYMBOL_OR = 62,                        /* OR  */
  YYSYMBOL_NOT = 63,                       /* NOT  */
  YYSYMBOL_IS = 64,                        /* IS  */
  YYSYMBOL_IN_P = 65,                      /* IN_P  */
  YYSYMBOL_LIKE = 66,                      /* LIKE  */
  YYSYMBOL_ILIKE = 67,                     /* ILIKE  */
  YYSYMBOL_CASE = 68,                      /* CASE  */
  YYSYMBOL_WHEN = 69,                      /* WHEN  */
  YYSYMBOL_THEN = 70,                      /* THEN  */
  YYSYMBOL_ELSE = 71,                      /* ELSE  */
  YYSYMBOL_CAST = 72,                      /* CAST  */
  YYSYMBOL_EXISTS = 73,                    /* EXISTS  */
  YYSYMBOL_BETWEEN = 74,                   /* BETWEEN  */
  YYSYMBOL_CHECK = 75,                     /* CHECK  */
  YYSYMBOL_CONSTRAINT = 76,                /* CONSTRAINT  */
  YYSYMBOL_DEFAULT = 77,                   /* DEFAULT  */
  YYSYMBOL_UNIQUE = 78,                    /* UNIQUE  */
  YYSYMBOL_IF = 79,                        /* IF  */
  YYSYMBOL_TO = 80,                        /* TO  */
  YYSYMBOL_WITH = 81,                      /* WITH  */
  YYSYMBOL_WITHOUT = 82,                   /* WITHOUT  */
  YYSYMBOL_RETURNING = 83,                 /* RETURNING  */
  YYSYMBOL_EXPLAIN = 84,                   /* EXPLAIN  */
  YYSYMBOL_SHOW = 85,                      /* SHOW  */
  YYSYMBOL_RESET = 86,                     /* RESET  */
  YYSYMBOL_DISCARD = 87,                   /* DISCARD  */
  YYSYMBOL_START = 88,                     /* START  */
  YYSYMBOL_TRANSACTION = 89,               /* TRANSACTION  */
  YYSYMBOL_WORK = 90,                      /* WORK  */
  YYSYMBOL_LOCAL = 91,                     /* LOCAL  */
  YYSYMBOL_SESSION = 92,                   /* SESSION  */
  YYSYMBOL_TEMP = 93,                      /* TEMP  */
  YYSYMBOL_TEMPORARY = 94,                 /* TEMPORARY  */
  YYSYMBOL_UNLOGGED = 95,                  /* UNLOGGED  */
  YYSYMBOL_ASC = 96,                       /* ASC  */
  YYSYMBOL_DESC = 97,                      /* DESC  */
  YYSYMBOL_FIRST = 98,                     /* FIRST  */
  YYSYMBOL_LAST = 99,                      /* LAST  */
  YYSYMBOL_CURRENT_TIMESTAMP = 100,        /* CURRENT_TIMESTAMP  */
  YYSYMBOL_CURRENT_DATE = 101,             /* CURRENT_DATE  */
  YYSYMBOL_CURRENT_TIME = 102,             /* CURRENT_TIME  */
  YYSYMBOL_LOCALTIMESTAMP = 103,           /* LOCALTIMESTAMP  */
  YYSYMBOL_CURRENT_USER = 104,             /* CURRENT_USER  */
  YYSYMBOL_SESSION_USER = 105,             /* SESSION_USER  */
  YYSYMBOL_USER = 106,                     /* USER  */
  YYSYMBOL_TRUE_P = 107,                   /* TRUE_P  */
  YYSYMBOL_FALSE_P = 108,                  /* FALSE_P  */
  YYSYMBOL_NULL_P = 109,                   /* NULL_P  */
  YYSYMBOL_ISNULL = 110,                   /* ISNULL  */
  YYSYMBOL_NOTNULL = 111,                  /* NOTNULL  */
  YYSYMBOL_REFERENCES = 112,               /* REFERENCES  */
  YYSYMBOL_FOREIGN = 113,                  /* FOREIGN  */
  YYSYMBOL_INITIALLY = 114,                /* INITIALLY  */
  YYSYMBOL_DEFERRED = 115,                 /* DEFERRED  */
  YYSYMBOL_IMMEDIATE = 116,                /* IMMEDIATE  */
  YYSYMBOL_CONTINUE = 117,                 /* CONTINUE  */
  YYSYMBOL_UNKNOWN = 118,                  /* UNKNOWN  */
  YYSYMBOL_COALESCE = 119,                 /* COALESCE  */
  YYSYMBOL_NULLIF = 120,                   /* NULLIF  */
  YYSYMBOL_INT = 121,                      /* INT  */
  YYSYMBOL_INTEGER = 122,                  /* INTEGER  */
  YYSYMBOL_BIGINT = 123,                   /* BIGINT  */
  YYSYMBOL_SMALLINT = 124,                 /* SMALLINT  */
  YYSYMBOL_INT2 = 125,                     /* INT2  */
  YYSYMBOL_INT4 = 126,                     /* INT4  */
  YYSYMBOL_INT8 = 127,                     /* INT8  */
  YYSYMBOL_REAL = 128,                     /* REAL  */
  YYSYMBOL_DOUBLE = 129,                   /* DOUBLE  */
  YYSYMBOL_PRECISION = 130,                /* PRECISION  */
  YYSYMBOL_FLOAT = 131,                    /* FLOAT  */
  YYSYMBOL_VARCHAR = 132,                  /* VARCHAR  */
  YYSYMBOL_CHAR = 133,                     /* CHAR  */
  YYSYMBOL_CHARACTER = 134,                /* CHARACTER  */
  YYSYMBOL_VARYING = 135,                  /* VARYING  */
  YYSYMBOL_TEXT = 136,                     /* TEXT  */
  YYSYMBOL_BOOLEAN = 137,                  /* BOOLEAN  */
  YYSYMBOL_BOOL = 138,                     /* BOOL  */
  YYSYMBOL_TIMESTAMP = 139,                /* TIMESTAMP  */
  YYSYMBOL_TIMESTAMPTZ = 140,              /* TIMESTAMPTZ  */
  YYSYMBOL_DATE = 141,                     /* DATE  */
  YYSYMBOL_TIME = 142,                     /* TIME  */
  YYSYMBOL_ZONE = 143,                     /* ZONE  */
  YYSYMBOL_OWNER = 144,                    /* OWNER  */
  YYSYMBOL_TEMPLATE = 145,                 /* TEMPLATE  */
  YYSYMBOL_ENCODING = 146,                 /* ENCODING  */
  YYSYMBOL_FREEZE = 147,                   /* FREEZE  */
  YYSYMBOL_FORMAT = 148,                   /* FORMAT  */
  YYSYMBOL_CSV = 149,                      /* CSV  */
  YYSYMBOL_HEADER = 150,                   /* HEADER  */
  YYSYMBOL_DELIMITER = 151,                /* DELIMITER  */
  YYSYMBOL_QUOTE = 152,                    /* QUOTE  */
  YYSYMBOL_ESCAPE = 153,                   /* ESCAPE  */
  YYSYMBOL_STDIN = 154,                    /* STDIN  */
  YYSYMBOL_STDOUT = 155,                   /* STDOUT  */
  YYSYMBOL_ISOLATION = 156,                /* ISOLATION  */
  YYSYMBOL_LEVEL = 157,                    /* LEVEL  */
  YYSYMBOL_READ = 158,                     /* READ  */
  YYSYMBOL_COMMITTED = 159,                /* COMMITTED  */
  YYSYMBOL_REPEATABLE = 160,               /* REPEATABLE  */
  YYSYMBOL_SERIALIZABLE = 161,             /* SERIALIZABLE  */
  YYSYMBOL_UNCOMMITTED = 162,              /* UNCOMMITTED  */
  YYSYMBOL_VERBOSE = 163,                  /* VERBOSE  */
  YYSYMBOL_IDENTITY = 164,                 /* IDENTITY  */
  YYSYMBOL_RESTART = 165,                  /* RESTART  */
  YYSYMBOL_CASCADE = 166,                  /* CASCADE  */
  YYSYMBOL_RESTRICT = 167,                 /* RESTRICT  */
  YYSYMBOL_OFF = 168,                      /* OFF  */
  YYSYMBOL_ONLY = 169,                     /* ONLY  */
  YYSYMBOL_COLUMN = 170,                   /* COLUMN  */
  YYSYMBOL_FILLFACTOR = 171,               /* FILLFACTOR  */
  YYSYMBOL_BINARY = 172,                   /* BINARY  */
  YYSYMBOL_FORCE = 173,                    /* FORCE  */
  YYSYMBOL_NULLS = 174,                    /* NULLS  */
  YYSYMBOL_DEFERRABLE = 175,               /* DEFERRABLE  */
  YYSYMBOL_PLANS = 176,                    /* PLANS  */
  YYSYMBOL_SEQUENCES = 177,                /* SEQUENCES  */
  YYSYMBOL_COSTS = 178,                    /* COSTS  */
  YYSYMBOL_BUFFERS = 179,                  /* BUFFERS  */
  YYSYMBOL_SUMMARY = 180,                  /* SUMMARY  */
  YYSYMBOL_SETTINGS = 181,                 /* SETTINGS  */
  YYSYMBOL_WAL = 182,                      /* WAL  */
  YYSYMBOL_GENERIC_PLAN = 183,             /* GENERIC_PLAN  */
  YYSYMBOL_MEMORY = 184,                   /* MEMORY  */
  YYSYMBOL_SERIAL = 185,                   /* SERIAL  */
  YYSYMBOL_BIGSERIAL = 186,                /* BIGSERIAL  */
  YYSYMBOL_SMALLSERIAL = 187,              /* SMALLSERIAL  */
  YYSYMBOL_NUMERIC = 188,                  /* NUMERIC  */
  YYSYMBOL_DECIMAL = 189,                  /* DECIMAL  */
  YYSYMBOL_MONEY = 190,                    /* MONEY  */
  YYSYMBOL_BYTEA = 191,                    /* BYTEA  */
  YYSYMBOL_UUID = 192,                     /* UUID  */
  YYSYMBOL_JSON = 193,                     /* JSON  */
  YYSYMBOL_JSONB = 194,                    /* JSONB  */
  YYSYMBOL_NAME = 195,                     /* NAME  */
  YYSYMBOL_VALUE = 196,                    /* VALUE  */
  YYSYMBOL_TYPE = 197,                     /* TYPE  */
  YYSYMBOL_BTREE = 198,                    /* BTREE  */
  YYSYMBOL_METHOD = 199,                   /* METHOD  */
  YYSYMBOL_CONNECTION = 200,               /* CONNECTION  */
  YYSYMBOL_OIDS = 201,                     /* OIDS  */
  YYSYMBOL_WRITE = 202,                    /* WRITE  */
  YYSYMBOL_203_ = 203,                     /* '<'  */
  YYSYMBOL_204_ = 204,                     /* '>'  */
  YYSYMBOL_205_ = 205,                     /* '='  */
  YYSYMBOL_206_ = 206,                     /* '+'  */
  YYSYMBOL_207_ = 207,                     /* '-'  */
  YYSYMBOL_208_ = 208,                     /* '*'  */
  YYSYMBOL_209_ = 209,                     /* '/'  */
  YYSYMBOL_210_ = 210,                     /* '%'  */
  YYSYMBOL_211_ = 211,                     /* '^'  */
  YYSYMBOL_UMINUS = 212,                   /* UMINUS  */
  YYSYMBOL_213_ = 213,                     /* '.'  */
  YYSYMBOL_214_ = 214,                     /* ';'  */
  YYSYMBOL_215_ = 215,                     /* '('  */
  YYSYMBOL_216_ = 216,                     /* ')'  */
  YYSYMBOL_217_ = 217,                     /* ','  */
  YYSYMBOL_218_ = 218,                     /* '['  */
  YYSYMBOL_219_ = 219,                     /* ']'  */
  YYSYMBOL_YYACCEPT = 220,                 /* $accept  */
  YYSYMBOL_stmt_list = 221,                /* stmt_list  */
  YYSYMBOL_stmt = 222,                     /* stmt  */
  YYSYMBOL_select_stmt = 223,              /* select_stmt  */
  YYSYMBOL_select_core = 224,              /* select_core  */
  YYSYMBOL_simple_select = 225,            /* simple_select  */
  YYSYMBOL_opt_distinct = 226,             /* opt_distinct  */
  YYSYMBOL_opt_all = 227,                  /* opt_all  */
  YYSYMBOL_target_list = 228,              /* target_list  */
  YYSYMBOL_target_el = 229,                /* target_el  */
  YYSYMBOL_opt_as_alias = 230,             /* opt_as_alias  */
  YYSYMBOL_opt_from_clause = 231,          /* opt_from_clause  */
  YYSYMBOL_from_list = 232,                /* from_list  */
  YYSYMBOL_table_ref = 233,                /* table_ref  */
  YYSYMBOL_joined_table = 234,             /* joined_table  */
  YYSYMBOL_join_type = 235,                /* join_type  */
  YYSYMBOL_opt_outer = 236,                /* opt_outer  */
  YYSYMBOL_opt_join_quals2 = 237,          /* opt_join_quals2  */
  YYSYMBOL_relation_expr = 238,            /* relation_expr  */
  YYSYMBOL_qualified_name = 239,           /* qualified_name  */
  YYSYMBOL_opt_alias_clause = 240,         /* opt_alias_clause  */
  YYSYMBOL_opt_col_aliases = 241,          /* opt_col_aliases  */
  YYSYMBOL_opt_where = 242,                /* opt_where  */
  YYSYMBOL_opt_group_clause = 243,         /* opt_group_clause  */
  YYSYMBOL_opt_having = 244,               /* opt_having  */
  YYSYMBOL_opt_sort_clause = 245,          /* opt_sort_clause  */
  YYSYMBOL_sort_list = 246,                /* sort_list  */
  YYSYMBOL_sort_by = 247,                  /* sort_by  */
  YYSYMBOL_opt_sort_dir = 248,             /* opt_sort_dir  */
  YYSYMBOL_opt_asc_desc = 249,             /* opt_asc_desc  */
  YYSYMBOL_opt_nulls_order = 250,          /* opt_nulls_order  */
  YYSYMBOL_opt_limit_clause = 251,         /* opt_limit_clause  */
  YYSYMBOL_insert_stmt = 252,              /* insert_stmt  */
  YYSYMBOL_opt_insert_cols = 253,          /* opt_insert_cols  */
  YYSYMBOL_insert_rest = 254,              /* insert_rest  */
  YYSYMBOL_values_list = 255,              /* values_list  */
  YYSYMBOL_opt_returning = 256,            /* opt_returning  */
  YYSYMBOL_update_stmt = 257,              /* update_stmt  */
  YYSYMBOL_set_list = 258,                 /* set_list  */
  YYSYMBOL_delete_stmt = 259,              /* delete_stmt  */
  YYSYMBOL_opt_using_clause = 260,         /* opt_using_clause  */
  YYSYMBOL_create_table_stmt = 261,        /* create_table_stmt  */
  YYSYMBOL_opt_temp = 262,                 /* opt_temp  */
  YYSYMBOL_opt_if_not_exists = 263,        /* opt_if_not_exists  */
  YYSYMBOL_opt_if_exists = 264,            /* opt_if_exists  */
  YYSYMBOL_opt_with_options = 265,         /* opt_with_options  */
  YYSYMBOL_table_elt_list = 266,           /* table_elt_list  */
  YYSYMBOL_table_elt = 267,                /* table_elt  */
  YYSYMBOL_column_def = 268,               /* column_def  */
  YYSYMBOL_col_constraint_list = 269,      /* col_constraint_list  */
  YYSYMBOL_col_constraint = 270,           /* col_constraint  */
  YYSYMBOL_table_constraint = 271,         /* table_constraint  */
  YYSYMBOL_opt_constraint_name = 272,      /* opt_constraint_name  */
  YYSYMBOL_create_index_stmt = 273,        /* create_index_stmt  */
  YYSYMBOL_opt_unique = 274,               /* opt_unique  */
  YYSYMBOL_opt_index_name = 275,           /* opt_index_name  */
  YYSYMBOL_opt_index_method = 276,         /* opt_index_method  */
  YYSYMBOL_index_params = 277,             /* index_params  */
  YYSYMBOL_index_elem = 278,               /* index_elem  */
  YYSYMBOL_drop_stmt = 279,                /* drop_stmt  */
  YYSYMBOL_qualified_name_list = 280,      /* qualified_name_list  */
  YYSYMBOL_opt_cascade_restrict = 281,     /* opt_cascade_restrict  */
  YYSYMBOL_alter_table_stmt = 282,         /* alter_table_stmt  */
  YYSYMBOL_alter_cmd_list = 283,           /* alter_cmd_list  */
  YYSYMBOL_alter_cmd = 284,                /* alter_cmd  */
  YYSYMBOL_opt_column = 285,               /* opt_column  */
  YYSYMBOL_createdb_stmt = 286,            /* createdb_stmt  */
  YYSYMBOL_opt_createdb_options = 287,     /* opt_createdb_options  */
  YYSYMBOL_def_list = 288,                 /* def_list  */
  YYSYMBOL_createdb_opt_list = 289,        /* createdb_opt_list  */
  YYSYMBOL_createdb_elem = 290,            /* createdb_elem  */
  YYSYMBOL_def_elem = 291,                 /* def_elem  */
  YYSYMBOL_def_name = 292,                 /* def_name  */
  YYSYMBOL_opt_equals = 293,               /* opt_equals  */
  YYSYMBOL_def_value = 294,                /* def_value  */
  YYSYMBOL_signed_iconst = 295,            /* signed_iconst  */
  YYSYMBOL_transaction_stmt = 296,         /* transaction_stmt  */
  YYSYMBOL_opt_work = 297,                 /* opt_work  */
  YYSYMBOL_opt_transaction_modes = 298,    /* opt_transaction_modes  */
  YYSYMBOL_transaction_mode_list = 299,    /* transaction_mode_list  */
  YYSYMBOL_transaction_mode = 300,         /* transaction_mode  */
  YYSYMBOL_iso_level = 301,                /* iso_level  */
  YYSYMBOL_copy_stmt = 302,                /* copy_stmt  */
  YYSYMBOL_opt_col_list = 303,             /* opt_col_list  */
  YYSYMBOL_copy_source = 304,              /* copy_source  */
  YYSYMBOL_copy_dest = 305,                /* copy_dest  */
  YYSYMBOL_opt_copy_options = 306,         /* opt_copy_options  */
  YYSYMBOL_copy_opt_list_legacy = 307,     /* copy_opt_list_legacy  */
  YYSYMBOL_copy_opt_legacy = 308,          /* copy_opt_legacy  */
  YYSYMBOL_vacuum_stmt = 309,              /* vacuum_stmt  */
  YYSYMBOL_opt_analyze_kw = 310,           /* opt_analyze_kw  */
  YYSYMBOL_opt_qualified_name_list = 311,  /* opt_qualified_name_list  */
  YYSYMBOL_truncate_stmt = 312,            /* truncate_stmt  */
  YYSYMBOL_opt_table_kw = 313,             /* opt_table_kw  */
  YYSYMBOL_opt_restart_identity = 314,     /* opt_restart_identity  */
  YYSYMBOL_variable_stmt = 315,            /* variable_stmt  */
  YYSYMBOL_opt_set_to = 316,               /* opt_set_to  */
  YYSYMBOL_var_name = 317,                 /* var_name  */
  YYSYMBOL_var_value_list = 318,           /* var_value_list  */
  YYSYMBOL_var_value = 319,                /* var_value  */
  YYSYMBOL_explain_stmt = 320,             /* explain_stmt  */
  YYSYMBOL_opt_explain_options = 321,      /* opt_explain_options  */
  YYSYMBOL_expr_list = 322,                /* expr_list  */
  YYSYMBOL_a_expr = 323,                   /* a_expr  */
  YYSYMBOL_b_expr = 324,                   /* b_expr  */
  YYSYMBOL_primary_expr = 325,             /* primary_expr  */
  YYSYMBOL_columnref = 326,                /* columnref  */
  YYSYMBOL_func_expr = 327,                /* func_expr  */
  YYSYMBOL_func_name = 328,                /* func_name  */
  YYSYMBOL_opt_func_args = 329,            /* opt_func_args  */
  YYSYMBOL_func_args = 330,                /* func_args  */
  YYSYMBOL_case_expr = 331,                /* case_expr  */
  YYSYMBOL_case_when_list = 332,           /* case_when_list  */
  YYSYMBOL_opt_case_else = 333,            /* opt_case_else  */
  YYSYMBOL_typename = 334,                 /* typename  */
  YYSYMBOL_generic_typename = 335,         /* generic_typename  */
  YYSYMBOL_opt_tz = 336,                   /* opt_tz  */
  YYSYMBOL_opt_typmods = 337,              /* opt_typmods  */
  YYSYMBOL_typmod_list = 338,              /* typmod_list  */
  YYSYMBOL_opt_array_bounds = 339,         /* opt_array_bounds  */
  YYSYMBOL_column_list = 340,              /* column_list  */
  YYSYMBOL_ColId = 341,                    /* ColId  */
  YYSYMBOL_col_name_keyword = 342          /* col_name_keyword  */
};
typedef enum yysymbol_kind_t yysymbol_kind_t;




#ifdef short
# undef short
#endif

/* On compilers that do not define __PTRDIFF_MAX__ etc., make sure
   <limits.h> and (if available) <stdint.h> are included
   so that the code can choose integer types of a good width.  */

#ifndef __PTRDIFF_MAX__
# include <limits.h> /* INFRINGES ON USER NAME SPACE */
# if defined __STDC_VERSION__ && 199901 <= __STDC_VERSION__
#  include <stdint.h> /* INFRINGES ON USER NAME SPACE */
#  define YY_STDINT_H
# endif
#endif

/* Narrow types that promote to a signed type and that can represent a
   signed or unsigned integer of at least N bits.  In tables they can
   save space and decrease cache pressure.  Promoting to a signed type
   helps avoid bugs in integer arithmetic.  */

#ifdef __INT_LEAST8_MAX__
typedef __INT_LEAST8_TYPE__ yytype_int8;
#elif defined YY_STDINT_H
typedef int_least8_t yytype_int8;
#else
typedef signed char yytype_int8;
#endif

#ifdef __INT_LEAST16_MAX__
typedef __INT_LEAST16_TYPE__ yytype_int16;
#elif defined YY_STDINT_H
typedef int_least16_t yytype_int16;
#else
typedef short yytype_int16;
#endif

/* Work around bug in HP-UX 11.23, which defines these macros
   incorrectly for preprocessor constants.  This workaround can likely
   be removed in 2023, as HPE has promised support for HP-UX 11.23
   (aka HP-UX 11i v2) only through the end of 2022; see Table 2 of
   <https://h20195.www2.hpe.com/V2/getpdf.aspx/4AA4-7673ENW.pdf>.  */
#ifdef __hpux
# undef UINT_LEAST8_MAX
# undef UINT_LEAST16_MAX
# define UINT_LEAST8_MAX 255
# define UINT_LEAST16_MAX 65535
#endif

#if defined __UINT_LEAST8_MAX__ && __UINT_LEAST8_MAX__ <= __INT_MAX__
typedef __UINT_LEAST8_TYPE__ yytype_uint8;
#elif (!defined __UINT_LEAST8_MAX__ && defined YY_STDINT_H \
       && UINT_LEAST8_MAX <= INT_MAX)
typedef uint_least8_t yytype_uint8;
#elif !defined __UINT_LEAST8_MAX__ && UCHAR_MAX <= INT_MAX
typedef unsigned char yytype_uint8;
#else
typedef short yytype_uint8;
#endif

#if defined __UINT_LEAST16_MAX__ && __UINT_LEAST16_MAX__ <= __INT_MAX__
typedef __UINT_LEAST16_TYPE__ yytype_uint16;
#elif (!defined __UINT_LEAST16_MAX__ && defined YY_STDINT_H \
       && UINT_LEAST16_MAX <= INT_MAX)
typedef uint_least16_t yytype_uint16;
#elif !defined __UINT_LEAST16_MAX__ && USHRT_MAX <= INT_MAX
typedef unsigned short yytype_uint16;
#else
typedef int yytype_uint16;
#endif

#ifndef YYPTRDIFF_T
# if defined __PTRDIFF_TYPE__ && defined __PTRDIFF_MAX__
#  define YYPTRDIFF_T __PTRDIFF_TYPE__
#  define YYPTRDIFF_MAXIMUM __PTRDIFF_MAX__
# elif defined PTRDIFF_MAX
#  ifndef ptrdiff_t
#   include <stddef.h> /* INFRINGES ON USER NAME SPACE */
#  endif
#  define YYPTRDIFF_T ptrdiff_t
#  define YYPTRDIFF_MAXIMUM PTRDIFF_MAX
# else
#  define YYPTRDIFF_T long
#  define YYPTRDIFF_MAXIMUM LONG_MAX
# endif
#endif

#ifndef YYSIZE_T
# ifdef __SIZE_TYPE__
#  define YYSIZE_T __SIZE_TYPE__
# elif defined size_t
#  define YYSIZE_T size_t
# elif defined __STDC_VERSION__ && 199901 <= __STDC_VERSION__
#  include <stddef.h> /* INFRINGES ON USER NAME SPACE */
#  define YYSIZE_T size_t
# else
#  define YYSIZE_T unsigned
# endif
#endif

#define YYSIZE_MAXIMUM                                  \
  YY_CAST (YYPTRDIFF_T,                                 \
           (YYPTRDIFF_MAXIMUM < YY_CAST (YYSIZE_T, -1)  \
            ? YYPTRDIFF_MAXIMUM                         \
            : YY_CAST (YYSIZE_T, -1)))

#define YYSIZEOF(X) YY_CAST (YYPTRDIFF_T, sizeof (X))


/* Stored state numbers (used for stacks). */
typedef yytype_int16 yy_state_t;

/* State numbers in computations.  */
typedef int yy_state_fast_t;

#ifndef YY_
# if defined YYENABLE_NLS && YYENABLE_NLS
#  if ENABLE_NLS
#   include <libintl.h> /* INFRINGES ON USER NAME SPACE */
#   define YY_(Msgid) dgettext ("bison-runtime", Msgid)
#  endif
# endif
# ifndef YY_
#  define YY_(Msgid) Msgid
# endif
#endif


#ifndef YY_ATTRIBUTE_PURE
# if defined __GNUC__ && 2 < __GNUC__ + (96 <= __GNUC_MINOR__)
#  define YY_ATTRIBUTE_PURE __attribute__ ((__pure__))
# else
#  define YY_ATTRIBUTE_PURE
# endif
#endif

#ifndef YY_ATTRIBUTE_UNUSED
# if defined __GNUC__ && 2 < __GNUC__ + (7 <= __GNUC_MINOR__)
#  define YY_ATTRIBUTE_UNUSED __attribute__ ((__unused__))
# else
#  define YY_ATTRIBUTE_UNUSED
# endif
#endif

/* Suppress unused-variable warnings by "using" E.  */
#if ! defined lint || defined __GNUC__
# define YY_USE(E) ((void) (E))
#else
# define YY_USE(E) /* empty */
#endif

/* Suppress an incorrect diagnostic about yylval being uninitialized.  */
#if defined __GNUC__ && ! defined __ICC && 406 <= __GNUC__ * 100 + __GNUC_MINOR__
# if __GNUC__ * 100 + __GNUC_MINOR__ < 407
#  define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN                           \
    _Pragma ("GCC diagnostic push")                                     \
    _Pragma ("GCC diagnostic ignored \"-Wuninitialized\"")
# else
#  define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN                           \
    _Pragma ("GCC diagnostic push")                                     \
    _Pragma ("GCC diagnostic ignored \"-Wuninitialized\"")              \
    _Pragma ("GCC diagnostic ignored \"-Wmaybe-uninitialized\"")
# endif
# define YY_IGNORE_MAYBE_UNINITIALIZED_END      \
    _Pragma ("GCC diagnostic pop")
#else
# define YY_INITIAL_VALUE(Value) Value
#endif
#ifndef YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
# define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
# define YY_IGNORE_MAYBE_UNINITIALIZED_END
#endif
#ifndef YY_INITIAL_VALUE
# define YY_INITIAL_VALUE(Value) /* Nothing. */
#endif

#if defined __cplusplus && defined __GNUC__ && ! defined __ICC && 6 <= __GNUC__
# define YY_IGNORE_USELESS_CAST_BEGIN                          \
    _Pragma ("GCC diagnostic push")                            \
    _Pragma ("GCC diagnostic ignored \"-Wuseless-cast\"")
# define YY_IGNORE_USELESS_CAST_END            \
    _Pragma ("GCC diagnostic pop")
#endif
#ifndef YY_IGNORE_USELESS_CAST_BEGIN
# define YY_IGNORE_USELESS_CAST_BEGIN
# define YY_IGNORE_USELESS_CAST_END
#endif


#define YY_ASSERT(E) ((void) (0 && (E)))

#if !defined yyoverflow

/* The parser invokes alloca or malloc; define the necessary symbols.  */

# ifdef YYSTACK_USE_ALLOCA
#  if YYSTACK_USE_ALLOCA
#   ifdef __GNUC__
#    define YYSTACK_ALLOC __builtin_alloca
#   elif defined __BUILTIN_VA_ARG_INCR
#    include <alloca.h> /* INFRINGES ON USER NAME SPACE */
#   elif defined _AIX
#    define YYSTACK_ALLOC __alloca
#   elif defined _MSC_VER
#    include <malloc.h> /* INFRINGES ON USER NAME SPACE */
#    define alloca _alloca
#   else
#    define YYSTACK_ALLOC alloca
#    if ! defined _ALLOCA_H && ! defined EXIT_SUCCESS
#     include <stdlib.h> /* INFRINGES ON USER NAME SPACE */
      /* Use EXIT_SUCCESS as a witness for stdlib.h.  */
#     ifndef EXIT_SUCCESS
#      define EXIT_SUCCESS 0
#     endif
#    endif
#   endif
#  endif
# endif

# ifdef YYSTACK_ALLOC
   /* Pacify GCC's 'empty if-body' warning.  */
#  define YYSTACK_FREE(Ptr) do { /* empty */; } while (0)
#  ifndef YYSTACK_ALLOC_MAXIMUM
    /* The OS might guarantee only one guard page at the bottom of the stack,
       and a page size can be as small as 4096 bytes.  So we cannot safely
       invoke alloca (N) if N exceeds 4096.  Use a slightly smaller number
       to allow for a few compiler-allocated temporary stack slots.  */
#   define YYSTACK_ALLOC_MAXIMUM 4032 /* reasonable circa 2006 */
#  endif
# else
#  define YYSTACK_ALLOC YYMALLOC
#  define YYSTACK_FREE YYFREE
#  ifndef YYSTACK_ALLOC_MAXIMUM
#   define YYSTACK_ALLOC_MAXIMUM YYSIZE_MAXIMUM
#  endif
#  if (defined __cplusplus && ! defined EXIT_SUCCESS \
       && ! ((defined YYMALLOC || defined malloc) \
             && (defined YYFREE || defined free)))
#   include <stdlib.h> /* INFRINGES ON USER NAME SPACE */
#   ifndef EXIT_SUCCESS
#    define EXIT_SUCCESS 0
#   endif
#  endif
#  ifndef YYMALLOC
#   define YYMALLOC malloc
#   if ! defined malloc && ! defined EXIT_SUCCESS
void *malloc (YYSIZE_T); /* INFRINGES ON USER NAME SPACE */
#   endif
#  endif
#  ifndef YYFREE
#   define YYFREE free
#   if ! defined free && ! defined EXIT_SUCCESS
void free (void *); /* INFRINGES ON USER NAME SPACE */
#   endif
#  endif
# endif
#endif /* !defined yyoverflow */

#if (! defined yyoverflow \
     && (! defined __cplusplus \
         || (defined YYLTYPE_IS_TRIVIAL && YYLTYPE_IS_TRIVIAL \
             && defined YYSTYPE_IS_TRIVIAL && YYSTYPE_IS_TRIVIAL)))

/* A type that is properly aligned for any stack member.  */
union yyalloc
{
  yy_state_t yyss_alloc;
  YYSTYPE yyvs_alloc;
  YYLTYPE yyls_alloc;
};

/* The size of the maximum gap between one aligned stack and the next.  */
# define YYSTACK_GAP_MAXIMUM (YYSIZEOF (union yyalloc) - 1)

/* The size of an array large to enough to hold all stacks, each with
   N elements.  */
# define YYSTACK_BYTES(N) \
     ((N) * (YYSIZEOF (yy_state_t) + YYSIZEOF (YYSTYPE) \
             + YYSIZEOF (YYLTYPE)) \
      + 2 * YYSTACK_GAP_MAXIMUM)

# define YYCOPY_NEEDED 1

/* Relocate STACK from its old location to the new one.  The
   local variables YYSIZE and YYSTACKSIZE give the old and new number of
   elements in the stack, and YYPTR gives the new location of the
   stack.  Advance YYPTR to a properly aligned location for the next
   stack.  */
# define YYSTACK_RELOCATE(Stack_alloc, Stack)                           \
    do                                                                  \
      {                                                                 \
        YYPTRDIFF_T yynewbytes;                                         \
        YYCOPY (&yyptr->Stack_alloc, Stack, yysize);                    \
        Stack = &yyptr->Stack_alloc;                                    \
        yynewbytes = yystacksize * YYSIZEOF (*Stack) + YYSTACK_GAP_MAXIMUM; \
        yyptr += yynewbytes / YYSIZEOF (*yyptr);                        \
      }                                                                 \
    while (0)

#endif

#if defined YYCOPY_NEEDED && YYCOPY_NEEDED
/* Copy COUNT objects from SRC to DST.  The source and destination do
   not overlap.  */
# ifndef YYCOPY
#  if defined __GNUC__ && 1 < __GNUC__
#   define YYCOPY(Dst, Src, Count) \
      __builtin_memcpy (Dst, Src, YY_CAST (YYSIZE_T, (Count)) * sizeof (*(Src)))
#  else
#   define YYCOPY(Dst, Src, Count)              \
      do                                        \
        {                                       \
          YYPTRDIFF_T yyi;                      \
          for (yyi = 0; yyi < (Count); yyi++)   \
            (Dst)[yyi] = (Src)[yyi];            \
        }                                       \
      while (0)
#  endif
# endif
#endif /* !YYCOPY_NEEDED */

/* YYFINAL -- State number of the termination state.  */
#define YYFINAL  188
/* YYLAST -- Last index in YYTABLE.  */
#define YYLAST   5774

/* YYNTOKENS -- Number of terminals.  */
#define YYNTOKENS  220
/* YYNNTS -- Number of nonterminals.  */
#define YYNNTS  123
/* YYNRULES -- Number of rules.  */
#define YYNRULES  524
/* YYNSTATES -- Number of states.  */
#define YYNSTATES  915

/* YYMAXUTOK -- Last valid token kind.  */
#define YYMAXUTOK   458


/* YYTRANSLATE(TOKEN-NUM) -- Symbol number corresponding to TOKEN-NUM
   as returned by yylex, with out-of-bounds checking.  */
#define YYTRANSLATE(YYX)                                \
  (0 <= (YYX) && (YYX) <= YYMAXUTOK                     \
   ? YY_CAST (yysymbol_kind_t, yytranslate[YYX])        \
   : YYSYMBOL_YYUNDEF)

/* YYTRANSLATE[TOKEN-NUM] -- Symbol number corresponding to TOKEN-NUM
   as returned by yylex.  */
static const yytype_uint8 yytranslate[] =
{
       0,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,   210,     2,     2,
     215,   216,   208,   206,   217,   207,   213,   209,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,   214,
     203,   205,   204,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,   218,     2,   219,   211,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     1,     2,     3,     4,
       5,     6,     7,     8,     9,    10,    11,    12,    13,    14,
      15,    16,    17,    18,    19,    20,    21,    22,    23,    24,
      25,    26,    27,    28,    29,    30,    31,    32,    33,    34,
      35,    36,    37,    38,    39,    40,    41,    42,    43,    44,
      45,    46,    47,    48,    49,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63,    64,
      65,    66,    67,    68,    69,    70,    71,    72,    73,    74,
      75,    76,    77,    78,    79,    80,    81,    82,    83,    84,
      85,    86,    87,    88,    89,    90,    91,    92,    93,    94,
      95,    96,    97,    98,    99,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,   110,   111,   112,   113,   114,
     115,   116,   117,   118,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,   132,   133,   134,
     135,   136,   137,   138,   139,   140,   141,   142,   143,   144,
     145,   146,   147,   148,   149,   150,   151,   152,   153,   154,
     155,   156,   157,   158,   159,   160,   161,   162,   163,   164,
     165,   166,   167,   168,   169,   170,   171,   172,   173,   174,
     175,   176,   177,   178,   179,   180,   181,   182,   183,   184,
     185,   186,   187,   188,   189,   190,   191,   192,   193,   194,
     195,   196,   197,   198,   199,   200,   201,   202,   212
};

#if YYDEBUG
/* YYRLINE[YYN] -- Source line where rule number YYN was defined.  */
static const yytype_int16 yyrline[] =
{
       0,   276,   276,   278,   279,   281,   286,   287,   288,   289,
     290,   291,   292,   293,   294,   295,   296,   297,   298,   299,
     300,   308,   314,   315,   318,   320,   322,   327,   331,   336,
     337,   341,   342,   343,   347,   348,   352,   354,   359,   360,
     361,   365,   366,   370,   371,   375,   377,   378,   380,   385,
     388,   391,   397,   398,   399,   400,   404,   405,   409,   411,
     414,   418,   419,   423,   425,   427,   432,   433,   434,   438,
     439,   443,   444,   448,   449,   453,   454,   458,   459,   463,
     464,   468,   473,   478,   479,   480,   484,   485,   486,   490,
     492,   494,   496,   498,   501,   509,   516,   517,   521,   523,
     529,   531,   533,   538,   539,   543,   549,   551,   556,   562,
     563,   571,   574,   580,   581,   582,   586,   587,   591,   592,
     596,   597,   598,   602,   603,   607,   608,   612,   617,   619,
     623,   626,   628,   631,   634,   637,   642,   645,   647,   652,
     653,   657,   664,   665,   669,   670,   674,   675,   679,   680,
     684,   686,   688,   693,   696,   699,   706,   707,   712,   713,
     714,   718,   723,   724,   728,   732,   736,   738,   743,   744,
     748,   753,   754,   755,   759,   760,   764,   765,   769,   774,
     776,   781,   782,   783,   784,   788,   789,   793,   794,   795,
     796,   797,   798,   802,   803,   804,   812,   814,   816,   818,
     820,   825,   826,   827,   831,   832,   836,   837,   842,   843,
     844,   845,   846,   850,   851,   852,   853,   857,   860,   866,
     867,   871,   872,   876,   877,   881,   882,   883,   888,   889,
     894,   896,   898,   900,   902,   905,   908,   911,   914,   919,
     921,   923,   925,   930,   931,   932,   933,   934,   938,   939,
     943,   949,   950,   951,   955,   956,   957,   961,   963,   965,
     967,   970,   972,   974,   976,   978,   981,   984,   987,   993,
     994,   995,   999,  1000,  1013,  1014,  1018,  1019,  1020,  1021,
    1022,  1023,  1024,  1028,  1033,  1034,  1036,  1038,  1046,  1047,
    1051,  1052,  1054,  1056,  1058,  1060,  1062,  1064,  1066,  1068,
    1070,  1072,  1074,  1076,  1078,  1079,  1080,  1081,  1082,  1083,
    1084,  1087,  1090,  1093,  1096,  1099,  1102,  1104,  1106,  1108,
    1110,  1112,  1113,  1114,  1115,  1116,  1117,  1118,  1123,  1124,
    1130,  1131,  1132,  1133,  1134,  1135,  1136,  1137,  1138,  1139,
    1140,  1141,  1142,  1143,  1144,  1145,  1146,  1151,  1152,  1153,
    1154,  1155,  1156,  1157,  1158,  1159,  1160,  1161,  1163,  1165,
    1166,  1168,  1170,  1172,  1175,  1177,  1179,  1181,  1183,  1185,
    1187,  1190,  1193,  1199,  1201,  1204,  1207,  1212,  1220,  1222,
    1224,  1226,  1231,  1232,  1236,  1237,  1241,  1242,  1246,  1248,
    1253,  1255,  1260,  1261,  1269,  1270,  1272,  1274,  1276,  1278,
    1280,  1282,  1284,  1286,  1288,  1290,  1292,  1294,  1296,  1299,
    1301,  1303,  1309,  1311,  1313,  1315,  1317,  1319,  1321,  1323,
    1325,  1327,  1329,  1331,  1333,  1335,  1337,  1339,  1341,  1346,
    1347,  1348,  1352,  1353,  1357,  1359,  1364,  1366,  1368,  1376,
    1377,  1381,  1382,  1387,  1388,  1389,  1390,  1391,  1392,  1393,
    1394,  1395,  1396,  1397,  1398,  1399,  1400,  1401,  1402,  1403,
    1404,  1405,  1406,  1407,  1408,  1409,  1410,  1411,  1412,  1413,
    1414,  1415,  1416,  1417,  1418,  1419,  1420,  1421,  1422,  1423,
    1424,  1425,  1426,  1427,  1428,  1429,  1430,  1431,  1432,  1433,
    1434,  1435,  1436,  1437,  1438,  1439,  1440,  1441,  1442,  1443,
    1444,  1445,  1446,  1447,  1448,  1449,  1450,  1451,  1452,  1453,
    1454,  1455,  1456,  1457,  1458,  1459,  1460,  1461,  1462,  1463,
    1464,  1465,  1466,  1467,  1468
};
#endif

/** Accessing symbol of state STATE.  */
#define YY_ACCESSING_SYMBOL(State) YY_CAST (yysymbol_kind_t, yystos[State])

#if YYDEBUG || 0
/* The user-facing name of the symbol whose (internal) number is
   YYSYMBOL.  No bounds checking.  */
static const char *yysymbol_name (yysymbol_kind_t yysymbol) YY_ATTRIBUTE_UNUSED;

/* YYTNAME[SYMBOL-NUM] -- String name of the symbol SYMBOL-NUM.
   First, the terminals, then, starting at YYNTOKENS, nonterminals.  */
static const char *const yytname[] =
{
  "\"end of file\"", "error", "\"invalid token\"", "IDENT", "SCONST",
  "FCONST", "ICONST", "PARAM", "Op", "TYPECAST", "LESS_EQUALS",
  "GREATER_EQUALS", "NOT_EQUALS", "SELECT", "FROM", "WHERE", "GROUP", "BY",
  "HAVING", "ORDER", "LIMIT", "OFFSET", "UNION", "INTERSECT", "EXCEPT",
  "ALL", "DISTINCT", "INSERT", "INTO", "VALUES", "UPDATE", "SET", "DELETE",
  "CREATE", "TABLE", "INDEX", "DROP", "ALTER", "ADD", "PRIMARY", "KEY",
  "DATABASE", "BEGIN_P", "COMMIT", "ROLLBACK", "END", "COPY", "VACUUM",
  "ANALYZE", "ANALYSE", "TRUNCATE", "JOIN", "ON", "USING", "LEFT", "RIGHT",
  "FULL", "INNER", "OUTER", "CROSS", "AS", "AND", "OR", "NOT", "IS",
  "IN_P", "LIKE", "ILIKE", "CASE", "WHEN", "THEN", "ELSE", "CAST",
  "EXISTS", "BETWEEN", "CHECK", "CONSTRAINT", "DEFAULT", "UNIQUE", "IF",
  "TO", "WITH", "WITHOUT", "RETURNING", "EXPLAIN", "SHOW", "RESET",
  "DISCARD", "START", "TRANSACTION", "WORK", "LOCAL", "SESSION", "TEMP",
  "TEMPORARY", "UNLOGGED", "ASC", "DESC", "FIRST", "LAST",
  "CURRENT_TIMESTAMP", "CURRENT_DATE", "CURRENT_TIME", "LOCALTIMESTAMP",
  "CURRENT_USER", "SESSION_USER", "USER", "TRUE_P", "FALSE_P", "NULL_P",
  "ISNULL", "NOTNULL", "REFERENCES", "FOREIGN", "INITIALLY", "DEFERRED",
  "IMMEDIATE", "CONTINUE", "UNKNOWN", "COALESCE", "NULLIF", "INT",
  "INTEGER", "BIGINT", "SMALLINT", "INT2", "INT4", "INT8", "REAL",
  "DOUBLE", "PRECISION", "FLOAT", "VARCHAR", "CHAR", "CHARACTER",
  "VARYING", "TEXT", "BOOLEAN", "BOOL", "TIMESTAMP", "TIMESTAMPTZ", "DATE",
  "TIME", "ZONE", "OWNER", "TEMPLATE", "ENCODING", "FREEZE", "FORMAT",
  "CSV", "HEADER", "DELIMITER", "QUOTE", "ESCAPE", "STDIN", "STDOUT",
  "ISOLATION", "LEVEL", "READ", "COMMITTED", "REPEATABLE", "SERIALIZABLE",
  "UNCOMMITTED", "VERBOSE", "IDENTITY", "RESTART", "CASCADE", "RESTRICT",
  "OFF", "ONLY", "COLUMN", "FILLFACTOR", "BINARY", "FORCE", "NULLS",
  "DEFERRABLE", "PLANS", "SEQUENCES", "COSTS", "BUFFERS", "SUMMARY",
  "SETTINGS", "WAL", "GENERIC_PLAN", "MEMORY", "SERIAL", "BIGSERIAL",
  "SMALLSERIAL", "NUMERIC", "DECIMAL", "MONEY", "BYTEA", "UUID", "JSON",
  "JSONB", "NAME", "VALUE", "TYPE", "BTREE", "METHOD", "CONNECTION",
  "OIDS", "WRITE", "'<'", "'>'", "'='", "'+'", "'-'", "'*'", "'/'", "'%'",
  "'^'", "UMINUS", "'.'", "';'", "'('", "')'", "','", "'['", "']'",
  "$accept", "stmt_list", "stmt", "select_stmt", "select_core",
  "simple_select", "opt_distinct", "opt_all", "target_list", "target_el",
  "opt_as_alias", "opt_from_clause", "from_list", "table_ref",
  "joined_table", "join_type", "opt_outer", "opt_join_quals2",
  "relation_expr", "qualified_name", "opt_alias_clause", "opt_col_aliases",
  "opt_where", "opt_group_clause", "opt_having", "opt_sort_clause",
  "sort_list", "sort_by", "opt_sort_dir", "opt_asc_desc",
  "opt_nulls_order", "opt_limit_clause", "insert_stmt", "opt_insert_cols",
  "insert_rest", "values_list", "opt_returning", "update_stmt", "set_list",
  "delete_stmt", "opt_using_clause", "create_table_stmt", "opt_temp",
  "opt_if_not_exists", "opt_if_exists", "opt_with_options",
  "table_elt_list", "table_elt", "column_def", "col_constraint_list",
  "col_constraint", "table_constraint", "opt_constraint_name",
  "create_index_stmt", "opt_unique", "opt_index_name", "opt_index_method",
  "index_params", "index_elem", "drop_stmt", "qualified_name_list",
  "opt_cascade_restrict", "alter_table_stmt", "alter_cmd_list",
  "alter_cmd", "opt_column", "createdb_stmt", "opt_createdb_options",
  "def_list", "createdb_opt_list", "createdb_elem", "def_elem", "def_name",
  "opt_equals", "def_value", "signed_iconst", "transaction_stmt",
  "opt_work", "opt_transaction_modes", "transaction_mode_list",
  "transaction_mode", "iso_level", "copy_stmt", "opt_col_list",
  "copy_source", "copy_dest", "opt_copy_options", "copy_opt_list_legacy",
  "copy_opt_legacy", "vacuum_stmt", "opt_analyze_kw",
  "opt_qualified_name_list", "truncate_stmt", "opt_table_kw",
  "opt_restart_identity", "variable_stmt", "opt_set_to", "var_name",
  "var_value_list", "var_value", "explain_stmt", "opt_explain_options",
  "expr_list", "a_expr", "b_expr", "primary_expr", "columnref",
  "func_expr", "func_name", "opt_func_args", "func_args", "case_expr",
  "case_when_list", "opt_case_else", "typename", "generic_typename",
  "opt_tz", "opt_typmods", "typmod_list", "opt_array_bounds",
  "column_list", "ColId", "col_name_keyword", YY_NULLPTR
};

static const char *
yysymbol_name (yysymbol_kind_t yysymbol)
{
  return yytname[yysymbol];
}
#endif

#define YYPACT_NINF (-783)

#define yypact_value_is_default(Yyn) \
  ((Yyn) == YYPACT_NINF)

#define YYTABLE_NINF (-434)

#define yytable_value_is_error(Yyn) \
  ((Yyn) == YYTABLE_NINF)

/* YYPACT[STATE-NUM] -- Index in YYTABLE of the portion describing
   STATE-NUM.  */
static const yytype_int16 yypact[] =
{
    1411,    33,    55,  -163,  5372,  4607,   130,   493,   136,    35,
      90,    90,    90,    90,  5372,   337,  5572,  5572,    13,   -18,
    4490,  4690,   322,   -16,    43,    26,  -783,  -783,   286,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  1609,  5372,   993,   -44,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,   -30,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  4890,  -783,   -23,  -783,  5572,  5572,   138,  -783,
     -37,    80,  5372,  5572,  -783,  -783,  -783,   300,   306,   309,
     269,   269,   269,   269,  -783,  -783,   -15,  -783,  -783,  -783,
     137,  -783,  -783,    64,    64,  4407,  5572,  -783,   167,  -783,
    -783,  -783,  -783,  5572,  -783,  -783,  4407,  1411,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,   -15,    44,  -783,  1411,
     374,   104,   104,   104,    67,  -783,  -783,  -783,  -783,  2225,
    1815,   144,   199,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  -783,  -783,   205,   208,    40,   421,    40,  2225,  2225,
    -783,  1404,    20,  -783,  3030,  -783,  -783,  -783,   212,  -783,
    -104,   216,  -783,   -69,  4234,   225,  5572,  5572,   417,   237,
    5572,   -37,   -37,  3632,  -783,  -783,  3632,  5572,  4890,  5090,
     375,   375,   375,   383,  5572,  5572,  5572,  5572,   285,   308,
    -107,  -783,  -783,   251,  -783,  5572,    37,  -783,  -783,  -783,
    -783,  -783,   165,  -783,   -65,  -783,  -783,  5572,   -67,   171,
    -783,  -783,   451,  -783,  2225,  -783,  -783,    43,    43,    43,
    2020,  2225,  -783,  4316,  2225,  3845,   132,  2225,    43,  2225,
    2225,    23,   477,  -783,   485,   486,   486,  1404,   281,   569,
    2725,  1609,   492,  2225,  1511,  2225,  2225,  2225,  5572,  2225,
    2225,   152,    -2,   318,  2225,  2225,  2430,  -783,  -783,  2225,
    2225,  2225,  2225,  2225,  2225,  2225,  2225,  2225,  -783,  -783,
    1198,  3344,  5572,    41,  -783,  2225,  2225,   305,   237,  5572,
    5572,  -783,   326,  3632,  3632,  -783,  -783,  -783,  -783,  -783,
    -783,   536,   538,  -783,  -783,  -783,   329,  -783,  -783,   495,
    5572,  -783,  5572,  -783,   368,   512,  5572,  5572,  5572,  -783,
     -90,   -90,  -783,   244,  -783,   204,  -783,  -783,   -15,   195,
    -783,    45,    31,  5572,  4407,  -783,  3837,  -783,   420,   428,
     -13,  -783,    67,   387,  -783,  3641,   577,  -783,   577,  -783,
    4049,  4063,  4077,   132,  2225,  2225,   584,  4153,   424,   213,
     500,  -783,   221,  -783,  -783,    62,  -783,  -783,  2630,   436,
     362,  -783,  4890,  -783,  2225,   641,   147,   154,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,   529,   445,   445,   445,
     -78,  -783,  -783,  -783,   445,   445,  -783,   445,  -783,  -783,
    -783,   445,   445,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,    92,    92,    92,  -783,  4316,   781,   446,  2225,  2225,
    2430,   218,  -783,  -783,  -783,  -783,  1404,  1212,  1212,  2430,
    2430,   113,  -783,    92,    92,    92,    54,    54,    36,    36,
      36,   486,  2225,  2225,   447,  4234,   448,   449,  -783,   182,
     228,   633,  -783,   582,  4234,   247,  -783,  -783,    24,   465,
     267,  5572,   329,   329,  -783,  -783,  3632,  2725,   492,  5572,
    -783,  3837,   596,   453,   456,   620,  -783,  -783,  -783,  -783,
    -783,   504,    21,   458,  -783,   -66,   518,  -783,  -783,  -783,
    -783,  5572,  -783,  -783,   341,  -783,  -783,   341,  -783,  -783,
    -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,  -783,
    -783,  2225,  -783,  -783,  -783,   503,  2225,  2225,  2225,   636,
    4167,  4234,  -783,  1511,  -783,  -783,  2225,  -783,    23,  2630,
     462,   362,   466,  2725,  2725,   628,   628,   628,  -783,   640,
     642,  -783,  4234,   670,   674,  5572,  -783,   476,   476,   476,
     476,   476,   476,   476,   476,  -783,  -783,  -783,  -783,   445,
    -783,   476,   476,   476,   193,  -783,   476,   193,   476,   476,
     476,  -783,  -783,   476,   476,   476,   476,   476,   476,  1404,
    1212,  1212,   597,  -783,  -783,  -783,  -783,   479,   287,   688,
     688,  2430,  1511,  2430,  2430,  2430,  2430,  2430,  2430,  2430,
    2430,  2430,  2430,  2430,  2430,  2430,   289,   299,  -783,  -783,
    2225,  3432,  -783,  -783,  1609,  -783,  -783,  5572,   492,  2225,
    -783,  -783,  -783,   436,   582,  -783,  -783,  5290,  5290,  5372,
    -783,   269,  5572,    14,  5572,   244,  -783,  -783,  -783,  -783,
     483,   695,  -783,  -783,  -783,   696,   697,   698,  -783,   560,
    -783,   444,  -783,  -783,  -783,   272,  -783,  4234,  4234,  4234,
    -783,  2225,   498,   822,  -783,  4890,  4890,   362,   595,  -783,
    -783,  -783,  -783,  2725,  2725,  2225,  2225,  -783,   445,   476,
      19,   476,   476,   476,   476,  -783,   476,   573,   574,  -783,
     476,  -783,   476,   476,   507,   302,  2430,  -783,  -783,   169,
    -783,   753,   753,   753,    81,   753,   753,   753,   122,   122,
      46,    46,    46,   688,  -783,  -783,  4234,  -783,  -783,   508,
     519,   582,  4234,  -783,   313,  -783,  -783,  -783,    71,  1511,
     315,   673,  5572,  -783,   687,   523,  -783,  -783,  4407,  -783,
    -783,  -783,  -783,  5572,  -783,  -783,  -783,  4234,  -783,  -783,
    -783,  -783,  2225,   524,  -783,   362,   595,   525,  4234,  -783,
     521,  -783,   476,   598,   603,   476,   476,  -783,  -783,    81,
    2225,  -783,   454,  5290,   707,   534,   539,  -783,   454,  5572,
     551,   -13,   552,  5572,   334,   553,  4234,  5572,  -783,   476,
    -783,  -783,  -783,  4234,   554,   567,  -783,  -783,   556,  2225,
    5572,    32,  -783,  -783,  2830,  -783,  5572,   338,  -783,   342,
    4407,  -783,  5572,   864,   353,  -783,   463,  2225,   366,  -783,
     502,   -32,   386,  -783,  -783,   396,   398,  -783,  -783,   713,
     672,   568,  2430,  -783,  -783,  3234,   492,  2830,  -783,  5572,
    -783,  -783,  -783,  -783,  -783,  -783,  2225,  1041,   502,  -783,
    -783,  -783,  3248,  -783,  -783
};

/* YYDEFACT[STATE-NUM] -- Default reduction number in state STATE-NUM.
   Performed when YYTABLE does not specify something else to do.  Zero
   means the default is an error.  */
static const yytype_int16 yydefact[] =
{
       2,    30,     0,     0,     0,     0,     0,   115,     0,     0,
     203,   203,   203,   203,     0,   247,   249,   249,   253,   287,
       0,     0,     0,     0,     0,     0,     5,     6,    78,    22,
       7,     8,     9,    10,    11,    12,    13,    14,    15,    16,
      17,    18,    19,    20,    29,     0,     0,     0,    28,   441,
     443,   444,   445,   446,   447,   448,   449,   450,   451,   452,
     453,   454,   455,   456,   457,   458,   459,   460,   461,   462,
     463,   464,   465,   466,   467,   468,   469,   470,   471,   472,
     473,   474,   475,   476,   477,   478,   479,   480,   481,   482,
     483,   484,   485,   486,   487,   488,   489,   490,   491,   492,
     493,   494,   495,   496,   497,   498,   499,   500,   501,   502,
     503,   504,   505,   506,   507,   508,   509,   510,   511,   512,
     513,   514,   515,   516,   517,   518,   519,   520,   521,   522,
     523,   524,    68,    61,    63,   442,     0,     0,   464,   491,
     271,   272,     0,     0,   142,   113,   114,     0,     0,     0,
     119,   119,   119,   119,   202,   201,   205,   198,   200,   199,
     220,   243,   244,   247,   247,     0,   249,   156,   248,   241,
     242,   251,   252,     0,   285,   286,     0,     0,   264,   263,
     262,   261,   265,   268,   266,   267,   205,     0,     1,     3,
       0,    33,    33,    33,    94,   350,   349,   348,   354,     0,
       0,     0,     0,   363,   364,   365,   366,   367,   368,   369,
     351,   352,   353,     0,     0,   461,   463,   464,     0,     0,
      37,     0,    42,    34,    40,   290,   347,   355,     0,   359,
     373,    97,   102,     0,   288,     0,     0,     0,     0,    70,
       0,   271,   271,     0,   270,   269,     0,     0,    68,   173,
     117,   117,   117,     0,     0,     0,     0,     0,     0,     0,
       0,   211,   196,   204,   206,     0,     0,   246,   245,   182,
     183,   184,     0,   174,   186,   181,   240,     0,   256,     0,
     283,   197,    78,     4,     0,    31,    32,     0,     0,     0,
       0,     0,    21,   293,     0,     0,   393,     0,     0,     0,
       0,     0,     0,   371,     0,   328,   327,     0,     0,     0,
       0,     0,    72,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   296,   297,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    36,    39,
     385,     0,     0,     0,   100,     0,     0,     0,    70,     0,
       0,    67,    64,     0,     0,   276,   278,   193,   282,   280,
     281,     0,     0,   277,   260,   279,   257,   274,   273,   110,
       0,   170,   172,   176,   186,     0,     0,     0,   145,   118,
     160,   160,   155,     0,   212,     0,   209,   210,     0,     0,
     439,     0,     0,   249,     0,   185,     0,   157,     0,     0,
     160,   284,    94,    77,    79,    85,    24,    25,    26,    90,
      89,    91,     0,   393,     0,     0,     0,     0,     0,     0,
       0,   434,     0,   370,   372,    78,   357,   356,     0,    41,
      43,    46,    68,    35,     0,    74,   320,   433,   438,   438,
     438,   438,   438,   438,   438,   438,     0,   433,   433,   433,
     433,   438,   438,   438,   433,   433,   438,   433,   438,   438,
     438,   433,   433,   438,   438,   438,   438,   438,   438,   329,
     394,   308,   309,   305,    38,   292,   291,     0,     0,     0,
       0,     0,   298,   300,   294,   302,     0,   316,   318,     0,
       0,     0,   330,   306,   307,   304,   321,   322,   323,   324,
     325,   326,     0,     0,     0,   386,     0,   384,   375,   374,
       0,     0,    98,   104,   289,     0,    62,    66,    42,     0,
       0,     0,   258,   259,   194,   195,     0,     0,    72,   171,
     177,     0,     0,     0,     0,     0,   144,   158,   159,   153,
     154,   169,   169,   161,   162,     0,     0,   216,   208,   207,
     219,     0,   222,   221,   227,   224,   223,   227,   239,   175,
     187,   192,   190,   191,   179,   188,   189,   255,   254,   250,
      23,     0,    83,    84,    81,    88,     0,     0,     0,     0,
       0,   392,   389,     0,   358,   361,     0,   432,     0,     0,
       0,     0,    46,     0,     0,    57,    57,    57,    52,     0,
       0,    45,    71,     0,    76,     0,   438,   395,   396,   398,
     397,   414,   415,   416,   399,   438,   438,   438,   438,   433,
     438,   407,   402,   417,   431,   438,   410,   431,   420,   421,
     422,   438,   438,   427,   423,   424,   425,   426,   428,     0,
     317,   319,     0,   299,   301,   295,   303,     0,     0,   345,
     344,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   379,   378,
       0,     0,    96,    99,     0,    95,   101,     0,    72,     0,
      69,    65,   275,   109,   104,   178,   116,   140,   140,     0,
     168,   119,     0,     0,     0,     0,   213,   214,   215,   440,
       0,     0,   230,   231,   233,     0,     0,     0,   232,     0,
     217,   226,   228,   218,    80,     0,    82,    92,    93,   390,
     388,     0,     0,     0,   435,    68,    68,    44,    60,    56,
      53,    54,    55,     0,     0,     0,     0,    27,   433,   412,
       0,   400,   401,   406,   403,   438,   404,     0,     0,   438,
     409,   438,   418,   419,     0,     0,     0,   314,   312,   337,
     346,   335,   336,   332,   310,   333,   334,   331,   338,   339,
     340,   341,   342,   343,   381,   380,   387,   377,   376,   103,
       0,   104,   106,   108,     0,   123,   125,   126,     0,     0,
       0,   147,     0,   139,     0,     0,   166,   163,     0,   237,
     234,   235,   236,     0,   229,    86,    87,   391,   360,   362,
      48,    47,     0,     0,    51,    50,    60,    73,    75,   438,
       0,   436,   405,     0,     0,   408,   411,   315,   313,   311,
       0,   105,   122,   140,     0,     0,     0,   129,   122,     0,
       0,   160,     0,     0,     0,   238,    58,     0,    49,   413,
     437,   429,   430,   107,     0,     0,   112,   124,     0,     0,
       0,   140,   111,   146,     0,   167,     0,     0,   225,     0,
       0,   121,     0,     0,     0,   128,     0,     0,     0,   148,
      85,    85,     0,   165,    59,     0,     0,   138,   137,     0,
       0,     0,     0,   133,   131,     0,    72,     0,   152,     0,
     150,   164,   120,   136,   132,   130,     0,   134,    85,   141,
     149,   383,     0,   151,   135
};

/* YYPGOTO[NTERM-NUM].  */
static const yytype_int16 yypgoto[] =
{
    -783,  -783,   -63,  -143,   -21,  -783,  -783,   426,   108,   473,
    -783,   268,   260,  -405,  -395,  -783,    29,   -20,     0,    58,
    -240,   450,  -513,  -783,  -783,   513,  -783,   226,  -745,  -783,
    -783,   407,  -783,  -783,  -783,  -783,  -647,  -783,  -783,  -783,
    -783,  -783,  -783,   371,  -146,   -28,   123,   -19,   119,  -783,
    -783,  -783,  -522,  -783,  -783,  -783,  -783,  -783,   -82,  -783,
     -79,  -372,  -783,  -783,   124,   275,  -783,  -783,  -174,   452,
    -336,   429,  -783,   467,   293,  -277,  -783,   210,   632,  -783,
     432,  -783,  -783,  -783,  -783,  -783,   270,  -783,   114,  -783,
     464,     1,  -783,  -783,  -783,  -783,   397,    59,   288,  -222,
    -783,  -783,  -288,   142,  -449,  -255,  -783,  -782,  -783,  -783,
     153,  -783,   531,   415,  -561,  -783,   209,  -178,  -783,   292,
    -323,    -4,  -783
};

/* YYDEFGOTO[NTERM-NUM].  */
static const yytype_int16 yydefgoto[] =
{
       0,    25,    26,    27,    28,    29,    45,   287,   222,   223,
     338,   312,   429,   430,   431,   600,   730,   814,   432,   133,
     238,   351,   435,   604,   737,   194,   403,   404,   574,   575,
     716,   292,    30,   343,   513,    48,   675,    31,   518,    32,
     528,    33,   148,   376,   254,   856,   784,   785,   786,   861,
     875,   787,   788,    34,   149,   535,   840,   878,   879,    35,
     168,   539,    36,   543,   544,   691,    37,   371,   272,   372,
     373,   273,   274,   396,   564,   363,    38,   156,   262,   263,
     264,   548,    39,   266,   554,   557,   710,   711,   712,    40,
     166,   169,    41,   173,   400,    42,   246,   140,   366,   367,
      43,   177,   233,   234,   491,   225,   226,   227,   228,   506,
     507,   229,   296,   416,   469,   470,   749,   302,   422,   607,
     389,   230,   135
};

/* YYTABLE[YYPACT[STATE-NUM]] -- What to do in state STATE-NUM.  If
   positive, shift that token.  If negative, reduce the rule whose
   number is the opposite.  If YYTABLE_NINF, syntax error.  */
static const yytype_int16 yytable[] =
{
     134,   141,   279,   187,   132,   255,   256,   257,   369,   540,
     134,   419,   134,   134,   160,   684,   141,   141,   170,   510,
     693,   364,   722,   591,   421,   820,   188,   520,   569,   357,
     174,   642,  -127,   592,   310,   555,   530,   783,   310,   304,
     649,   650,   134,   244,  -433,   314,   231,   171,   258,   552,
     398,   391,    47,   794,     1,   652,     1,   619,   515,    44,
    -140,   481,   386,   314,   572,   573,   191,   192,   193,   153,
       3,   492,     3,   186,   167,   167,   537,   538,   308,   179,
     181,   190,   880,    46,   191,   192,   193,   290,   291,   651,
     652,   760,   795,   696,   278,   387,   697,   692,   399,  -140,
     313,   314,  -434,  -434,  -434,   482,   483,   484,   692,   341,
     834,  -382,   161,   162,   280,   880,   485,   392,   511,   565,
     163,   651,   652,   653,   654,   655,   283,   277,   239,   285,
     286,   652,   141,   141,   831,   898,   900,   301,   134,   249,
     395,   259,   248,   260,   142,   175,   835,   344,   345,   836,
     277,  -180,  -180,   537,   538,   418,   314,   323,   324,   325,
     261,   275,   134,   913,   308,   781,   326,   276,   245,   134,
     150,   151,   275,   235,   656,   380,   381,   152,   652,   154,
     155,   899,   172,  -382,   591,   236,   556,   224,   727,   728,
     240,   690,   601,   530,   592,   241,   242,   176,   648,   553,
     512,   414,   759,   415,   761,   762,   763,   764,   765,   766,
     767,   768,   769,   770,   771,   772,   773,   477,   478,   479,
     339,   157,   158,   159,   167,   492,   480,   164,   837,   361,
     362,   167,   134,   348,   492,   492,   352,   311,   821,   365,
     189,   677,   365,   368,   239,   374,  -127,   337,  -127,  -127,
     134,   134,   382,   134,   565,   301,    24,   665,    24,   606,
     282,   390,   334,   335,   336,   337,   406,   407,   408,   616,
     617,   618,   620,   134,   747,   748,   624,   625,   282,   627,
     541,   243,   542,   631,   632,   590,   425,   660,   661,   662,
     663,   664,   665,   247,   347,  -434,  -434,  -434,   332,   333,
     334,   335,   336,   337,   682,   190,   134,   829,   191,   192,
     193,   724,   167,   167,   474,   383,   657,   658,   659,   660,
     661,   662,   663,   664,   665,   643,   644,   645,   815,   816,
     662,   663,   664,   665,   250,   397,   646,   509,   390,   876,
     251,   293,   295,   647,   252,   519,   390,   182,   253,   365,
     365,   755,   265,   332,   333,   334,   335,   336,   337,   297,
     305,   306,   545,   309,   546,   547,   374,   605,   374,   301,
     805,   806,   134,   134,   536,   660,   661,   662,   663,   664,
     665,   393,   394,   909,   277,   161,   162,   401,   394,   134,
     275,   284,   566,   163,   558,   671,   492,  -383,   492,   492,
     492,   492,   492,   492,   492,   492,   492,   492,   492,   492,
     492,   550,   551,   594,   298,   183,   595,   596,   597,   598,
     299,   599,   700,   300,   134,   303,   405,   340,   239,   585,
     345,   342,   410,   411,   533,   534,   412,   587,   588,   417,
     346,   745,   420,   907,   672,   551,   590,   817,   349,   309,
     701,   167,   350,   224,   375,   436,   379,   471,   472,   473,
     384,   475,   476,   676,   345,   385,   487,   488,   388,   865,
     190,   493,   494,   495,   496,   497,   498,   499,   500,   501,
     845,   423,   505,   680,   551,   810,   811,   514,   702,   424,
     703,   704,   705,   706,   707,   314,   754,   426,   184,   185,
     164,   492,   889,   758,   345,   774,   670,   434,   313,   314,
     315,   316,   317,   708,   709,   775,   670,   681,   828,   345,
     867,   516,   365,   134,   869,   374,   890,   566,  -143,   832,
     833,   838,   833,   486,   143,   854,   855,   874,   891,   521,
     892,   893,   524,   882,   525,   792,   526,   699,   527,   886,
     868,   394,   165,   701,   883,   551,   580,   581,   884,   551,
     819,   319,   320,   321,   322,   323,   324,   325,   425,   888,
     551,   144,   894,   395,   326,   532,   602,   313,   314,   315,
     316,   317,   896,   897,   567,   134,   145,   146,   147,   134,
     134,   702,   568,   703,   704,   705,   706,   707,   572,   573,
     192,   738,   901,   551,   571,   651,   652,   653,   654,   655,
     327,   328,   902,   394,   903,   551,   708,   709,   288,   289,
     640,   641,   377,   378,   844,   731,   732,   267,   268,   582,
     319,   320,   321,   322,   323,   324,   325,   492,   353,   354,
     584,   522,   523,   326,   505,   505,   594,   812,   813,   595,
     596,   597,   598,   593,   599,   666,   667,   603,   756,   615,
     301,   639,   673,   668,   669,   674,   670,   778,   687,   686,
     679,   688,   689,   780,   690,   695,   698,   715,   725,   327,
     328,   720,   726,   789,   789,   134,   729,   735,   793,   791,
     789,   733,   736,   734,   740,   757,   885,   652,   798,   799,
     800,   801,   802,   329,   330,   331,   332,   333,   334,   335,
     336,   337,   803,   405,   808,   823,   824,   586,   717,   718,
     719,   239,   239,   827,   830,   311,   839,   842,   723,   134,
     134,   608,   609,   610,   611,   612,   613,   614,   843,   847,
     850,   851,   345,   621,   622,   623,   852,   858,   626,   859,
     628,   629,   630,   904,   860,   633,   634,   635,   636,   637,
     638,   651,   652,  -434,  -434,  -434,   864,   866,   871,   870,
     551,   872,   329,   330,   331,   332,   333,   334,   335,   336,
     337,   905,   779,   906,   433,   427,   678,   683,   841,   313,
     314,   315,   316,   317,   275,   402,   848,   714,   517,   390,
     657,   658,   659,   660,   661,   662,   663,   664,   665,   570,
     862,   790,   776,   796,   857,   910,   224,   694,   281,   797,
     549,   782,   529,   559,   685,   804,   413,   713,   579,   789,
     313,   314,   315,   316,   317,   863,   751,     0,     0,   390,
       0,   531,   319,   390,   321,   322,   323,   324,   325,     0,
       0,     0,     0,     0,     0,   326,   390,     0,     0,     0,
     881,     0,   390,   807,     0,     0,   275,     0,   390,     0,
       0,     0,   313,   314,   315,   316,   317,     0,   818,     0,
       0,     0,     0,   319,   320,   321,   322,   323,   324,   325,
       0,   327,   328,   881,     0,   911,   326,     0,   739,     0,
       0,     0,     0,     0,     0,     0,     0,   741,   742,   743,
     744,     0,   746,     0,     0,     0,     0,   750,     0,     0,
       0,     0,     0,   752,   753,   319,   320,   321,   322,   323,
     324,   325,   327,   328,     0,     0,     0,     0,   326,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   846,     0,  -434,  -434,  -434,   660,
     661,   662,   663,   664,   665,     0,     0,     0,     0,     0,
       0,     0,   853,     0,   327,   328,     0,     0,     0,     0,
       0,     0,     0,     0,   329,   330,   331,   332,   333,   334,
     335,   336,   337,     0,     0,     0,    49,   195,   196,   197,
     198,   873,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   895,
       0,     0,     0,     0,     0,   329,   330,   331,   332,   333,
     334,   335,   336,   337,     0,     0,     0,   822,   809,     0,
       0,   825,     0,   826,     0,     0,     0,     0,   912,   651,
     652,   653,   654,   655,     0,     0,   199,     0,     0,     0,
       0,   200,     0,     0,     0,   201,   202,   329,   330,   331,
     332,   333,   334,   335,   336,   337,     0,     0,     0,     0,
     887,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   203,   204,   205,   206,   207,   208,   209,
     210,   211,   212,     0,     0,     0,     0,     0,     0,     0,
       0,   849,   213,   214,    50,    51,    52,    53,    54,    55,
      56,    57,    58,    59,    60,    61,    62,    63,    64,    65,
      66,    67,   215,    69,   216,   217,    72,    73,    74,    75,
      76,    77,    78,    79,    80,    81,    82,    83,    84,    85,
      86,    87,    88,    89,    90,    91,    92,    93,    94,    95,
      96,    97,   139,    99,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,   110,   111,   112,   113,   114,   115,
     116,   117,   118,   119,   120,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,     0,     0,     0,   218,
     219,    49,   195,   196,   197,   198,     0,     0,   221,   232,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     313,   314,     0,   502,   503,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   657,   658,   659,   660,   661,   662,
     663,   664,   665,     0,     0,     0,     0,     0,     0,     0,
       0,   199,     0,     0,     0,     0,   200,     0,     0,     0,
     201,   202,     0,     0,     0,     0,     0,  -434,  -434,  -434,
       0,     0,     0,     0,     0,     0,  -434,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   213,   214,    50,
      51,    52,    53,    54,    55,    56,    57,    58,    59,    60,
      61,    62,    63,    64,    65,    66,    67,   215,    69,   216,
     217,    72,    73,    74,    75,    76,    77,    78,    79,    80,
      81,    82,    83,    84,    85,    86,    87,    88,    89,    90,
      91,    92,    93,    94,    95,    96,    97,   139,    99,   100,
     101,   102,   103,   104,   105,   106,   107,   108,   109,   110,
     111,   112,   113,   114,   115,   116,   117,   118,   119,   120,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,     0,     0,     0,   218,   219,   504,    49,   195,   196,
     197,   198,     0,   221,     0,     0,     0,     1,   332,   333,
     334,   335,   336,   337,     1,     0,     0,     0,     0,     0,
       0,     0,     0,     3,     0,     0,     0,     0,     2,     0,
       3,     4,     5,     6,     7,     0,     0,     8,     9,     0,
       0,     0,     0,    10,    11,    12,    13,    14,    15,    16,
      17,    18,     0,     0,     0,     0,     0,   199,     0,     0,
       0,     0,   200,     0,     0,     0,   201,   202,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,    19,    20,    21,    22,    23,
       0,     0,     0,     0,   203,   204,   205,   206,   207,   208,
     209,   210,   211,   212,   437,     0,     0,     0,     0,     0,
       0,     0,     0,   213,   214,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63,    64,
      65,    66,    67,   215,    69,   216,   217,    72,    73,    74,
      75,    76,    77,    78,    79,    80,    81,    82,    83,    84,
      85,    86,    87,    88,    89,    90,    91,    92,    93,    94,
      95,    96,    97,   139,    99,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,   110,   111,   112,   113,   114,
     115,   116,   117,   118,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,     0,     0,     0,
     218,   219,    49,   195,   196,   197,   198,     0,     0,   307,
       0,     0,     0,     0,     0,     0,    24,     0,     0,     0,
       0,     0,   438,   439,   440,   441,   442,   443,   444,   445,
     446,     0,   447,   448,   449,   450,     0,   451,   452,   453,
     454,   455,   456,   457,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   199,     0,     0,     0,     0,   200,     0,     0,
       0,   201,   202,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   458,   459,   460,   461,
     462,   463,   464,   465,   466,   467,   468,     0,     0,   203,
     204,   205,   206,   207,   208,   209,   210,   211,   212,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   213,   214,
      50,    51,    52,    53,    54,    55,    56,    57,    58,    59,
      60,    61,    62,    63,    64,    65,    66,    67,   215,    69,
     216,   217,    72,    73,    74,    75,    76,    77,    78,    79,
      80,    81,    82,    83,    84,    85,    86,    87,    88,    89,
      90,    91,    92,    93,    94,    95,    96,    97,   139,    99,
     100,   101,   102,   103,   104,   105,   106,   107,   108,   109,
     110,   111,   112,   113,   114,   115,   116,   117,   118,   119,
     120,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,     0,     0,     0,   218,   219,   220,    49,   195,
     196,   197,   198,     0,   221,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   199,     0,
       0,     0,     0,   200,   294,     0,     0,   201,   202,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   212,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   213,   214,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,    63,
      64,    65,    66,    67,   215,    69,   216,   217,    72,    73,
      74,    75,    76,    77,    78,    79,    80,    81,    82,    83,
      84,    85,    86,    87,    88,    89,    90,    91,    92,    93,
      94,    95,    96,    97,   139,    99,   100,   101,   102,   103,
     104,   105,   106,   107,   108,   109,   110,   111,   112,   113,
     114,   115,   116,   117,   118,   119,   120,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,     0,     0,
       0,   218,   219,    49,   195,   196,   197,   198,     0,     0,
     221,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   409,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   199,     0,     0,     0,     0,   200,     0,
       0,     0,   201,   202,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     203,   204,   205,   206,   207,   208,   209,   210,   211,   212,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   213,
     214,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,   215,
      69,   216,   217,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,     0,     0,     0,   218,   219,    49,   195,
     196,   197,   198,     0,     0,   221,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   199,     0,
       0,     0,     0,   200,     0,     0,     0,   201,   202,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   212,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   213,   214,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,    63,
      64,    65,    66,    67,   215,    69,   216,   217,    72,    73,
      74,    75,    76,    77,    78,    79,    80,    81,    82,    83,
      84,    85,    86,    87,    88,    89,    90,    91,    92,    93,
      94,    95,    96,    97,   139,    99,   100,   101,   102,   103,
     104,   105,   106,   107,   108,   109,   110,   111,   112,   113,
     114,   115,   116,   117,   118,   119,   120,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,     0,     0,
       0,   218,   219,    49,   195,   196,   197,   198,     0,     0,
     221,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   200,     0,
       0,     0,   201,   202,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     203,   204,   205,   206,   207,   208,   209,   210,   211,   212,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   213,
     214,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,   215,
      69,   216,   217,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,     0,     0,   489,   490,     0,     0,
       0,     0,     0,     1,     0,   221,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     3,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    49,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,    98,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   589,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,    63,
      64,    65,    66,    67,    68,    69,    70,    71,    72,    73,
      74,    75,    76,    77,    78,    79,    80,    81,    82,    83,
      84,    85,    86,    87,    88,    89,    90,    91,    92,    93,
      94,    95,    96,    97,    98,    99,   100,   101,   102,   103,
     104,   105,   106,   107,   108,   109,   110,   111,   112,   113,
     114,   115,   116,   117,   118,   119,   120,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     428,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,     0,     0,     0,     0,   313,   314,
     315,   316,   317,     0,     0,   877,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     318,   319,   320,   321,   322,   323,   324,   325,     0,     0,
       0,     0,     0,     0,   326,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     327,   328,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,   329,   330,   331,   332,   333,   334,   335,
     336,   337,   313,   314,   315,   316,   317,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   313,   314,   315,   316,
     317,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   319,   320,   321,   322,   323,
     324,   325,     0,     0,     0,     0,     0,     0,   326,   319,
     320,   321,   322,   323,   324,   325,     0,     0,     0,     0,
       0,     0,   326,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   327,   328,     0,    49,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   327,   328,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,    49,     0,   329,   330,   331,
     332,   333,   334,   335,   336,   337,     0,     0,     0,     0,
     908,   329,   330,   331,   332,   333,   334,   335,   336,   337,
       0,     0,     0,     0,   914,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63,    64,
      65,    66,    67,    68,    69,    70,    71,    72,    73,    74,
      75,    76,    77,    78,    79,    80,    81,    82,    83,    84,
      85,    86,    87,    88,    89,    90,    91,    92,    93,    94,
      95,    96,    97,   139,    99,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,   110,   111,   112,   113,   114,
     115,   116,   117,   118,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,     0,     0,     0,
       0,     0,   508,    50,    51,    52,    53,    54,    55,    56,
      57,    58,    59,    60,    61,    62,    63,    64,    65,    66,
      67,    68,    69,    70,    71,    72,    73,    74,    75,    76,
      77,    78,    79,    80,    81,    82,    83,    84,    85,    86,
      87,    88,    89,    90,    91,    92,    93,    94,    95,    96,
      97,   139,    99,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,   110,   111,   112,   113,   114,   115,   116,
     117,   118,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,    49,   355,   356,   357,     0,
     777,     0,     0,     0,     0,     0,     0,     0,     0,   313,
     314,   315,   316,   317,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   319,   320,   321,   322,   323,   324,   325,   358,
       0,     0,     0,     0,     0,   326,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   572,   573,   359,
     360,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   327,   328,    50,    51,    52,    53,    54,    55,    56,
      57,    58,    59,    60,    61,    62,    63,    64,    65,    66,
      67,    68,    69,    70,    71,    72,    73,    74,    75,    76,
      77,    78,    79,    80,    81,    82,    83,    84,    85,    86,
      87,    88,    89,    90,    91,    92,    93,    94,    95,    96,
      97,   139,    99,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,   110,   111,   112,   113,   114,   115,   116,
     117,   118,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,     0,     0,     0,   361,   362,
      49,   560,     0,   357,   329,   330,   331,   332,   333,   334,
     335,   336,   337,   313,   314,   315,   316,   317,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   561,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   319,   320,   321,   322,
     323,   324,   325,     0,   294,     0,     0,     0,     0,   326,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   562,   563,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   327,   328,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   139,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
       0,     0,     0,   361,   362,     0,     0,     0,   329,   330,
     331,   332,   333,   334,   335,   336,   337,   313,   314,   315,
     316,   317,     0,     0,     0,     0,     0,     0,     0,     0,
     576,   313,   314,   315,   316,   317,     0,     0,     0,     0,
       0,     0,     0,   577,     0,   313,   314,   315,   316,   317,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     319,   320,   321,   322,   323,   324,   325,     0,     0,     0,
       0,     0,     0,   326,   319,   320,   321,   322,   323,   324,
     325,     0,     0,     0,     0,     0,     0,   326,   319,   320,
     321,   322,   323,   324,   325,     0,     0,   578,     0,     0,
       0,   326,     0,     0,     0,     0,     0,     0,     0,   327,
     328,   313,   314,   315,   316,   317,     0,     0,     0,     0,
       0,     0,     0,   327,   328,   313,   314,   315,   316,   317,
       0,     0,     0,     0,     0,     0,     0,   327,   328,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   583,   319,   320,   321,   322,   323,   324,
     325,     0,     0,     0,     0,     0,     0,   326,   319,   320,
     321,   322,   323,   324,   325,     0,     0,   721,     0,     0,
       0,   326,   313,   314,   315,   316,   317,     0,     0,     0,
       0,     0,   329,   330,   331,   332,   333,   334,   335,   336,
     337,     0,     0,   327,   328,     0,   329,   330,   331,   332,
     333,   334,   335,   336,   337,     0,     0,   327,   328,     0,
     329,   330,   331,   332,   333,   334,   335,   336,   337,     0,
       0,     0,     0,     0,     0,   319,   320,   321,   322,   323,
     324,   325,     0,     0,     0,     0,     0,     0,   326,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   313,   314,   315,   316,   317,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   327,   328,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   329,   330,   331,   332,
     333,   334,   335,   336,   337,     0,     0,     0,     0,     0,
     329,   330,   331,   332,   333,   334,   335,   336,   337,   321,
     322,   323,   324,   325,     0,     0,     0,     0,     0,     0,
     326,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
      49,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   327,   328,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   329,   330,   331,
     332,   333,   334,   335,   336,   337,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   269,   270,     0,     0,     0,
       0,     0,     0,   271,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,    49,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   178,     0,     0,     0,   329,
     330,   331,   332,   333,   334,   335,   336,   337,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   139,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,     0,     0,     0,     0,   136,   137,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   180,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,   138,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   139,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     237,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   370,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   692,     0,     0,     0,
       0,     0,     0,     0,     0,    49,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   139,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    50,    51,    52,    53,    54,    55,    56,
      57,    58,    59,    60,    61,    62,    63,    64,    65,    66,
      67,    68,    69,    70,    71,    72,    73,    74,    75,    76,
      77,    78,    79,    80,    81,    82,    83,    84,    85,    86,
      87,    88,    89,    90,    91,    92,    93,    94,    95,    96,
      97,    98,    99,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,   110,   111,   112,   113,   114,   115,   116,
     117,   118,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,    49,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,    50,    51,    52,    53,    54,    55,    56,
      57,    58,    59,    60,    61,    62,    63,    64,    65,    66,
      67,    68,    69,    70,    71,    72,    73,    74,    75,    76,
      77,    78,    79,    80,    81,    82,    83,    84,    85,    86,
      87,    88,    89,    90,    91,    92,    93,    94,    95,    96,
      97,   139,    99,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,   110,   111,   112,   113,   114,   115,   116,
     117,   118,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131
};

static const yytype_int16 yycheck[] =
{
       4,     5,   176,    24,     4,   151,   152,   153,   248,   381,
      14,   299,    16,    17,    14,   528,    20,    21,    17,   342,
     542,   243,   583,   428,   301,     6,     0,   350,   400,     6,
      48,   480,     0,   428,    14,     4,   372,   684,    14,   217,
     489,   490,    46,    80,     4,     9,    46,    34,    63,     4,
     117,    14,   215,    39,    13,     9,    13,   135,   346,    26,
      39,    63,   169,     9,    96,    97,    22,    23,    24,    34,
      29,   326,    29,    89,    16,    17,   166,   167,   221,    20,
      21,    19,   864,    28,    22,    23,    24,    20,    21,     8,
       9,   652,    78,   159,   173,   202,   162,    76,   165,    78,
       8,     9,    10,    11,    12,   107,   108,   109,    76,   213,
      39,   215,    48,    49,   177,   897,   118,    80,    77,   396,
      56,     8,     9,    10,    11,    12,   189,   217,   132,    25,
      26,     9,   136,   137,   781,   880,   881,   215,   142,   143,
     205,   156,   142,   158,    14,   163,    75,   216,   217,    78,
     217,   216,   217,   166,   167,   298,     9,    65,    66,    67,
     175,   165,   166,   908,   307,   678,    74,   166,   205,   173,
      34,    35,   176,   217,    61,   254,   255,    41,     9,    89,
      90,   213,   169,   215,   589,   215,   155,    45,   593,   594,
     213,   170,   432,   529,   589,   136,   137,   215,   486,   154,
     343,    69,   651,    71,   653,   654,   655,   656,   657,   658,
     659,   660,   661,   662,   663,   664,   665,    65,    66,    67,
     224,    11,    12,    13,   166,   480,    74,   163,   789,   206,
     207,   173,   236,   237,   489,   490,   240,   217,   219,   243,
     214,   217,   246,   247,   248,   249,   214,   211,   216,   217,
     254,   255,   256,   257,   531,   215,   215,   211,   215,   437,
     216,   265,   208,   209,   210,   211,   287,   288,   289,   447,
     448,   449,   450,   277,    81,    82,   454,   455,   216,   457,
      36,   143,    38,   461,   462,   428,   307,   206,   207,   208,
     209,   210,   211,   213,   236,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   526,    19,   310,   756,    22,    23,
      24,   588,   254,   255,   318,   257,   203,   204,   205,   206,
     207,   208,   209,   210,   211,   107,   108,   109,   733,   734,
     208,   209,   210,   211,    34,   277,   118,   341,   342,   861,
      34,   199,   200,   486,    35,   349,   350,    25,    79,   353,
     354,   639,   215,   206,   207,   208,   209,   210,   211,   215,
     218,   219,   158,   221,   160,   161,   370,   213,   372,   215,
      98,    99,   376,   377,   378,   206,   207,   208,   209,   210,
     211,   216,   217,   896,   217,    48,    49,   216,   217,   393,
     394,    17,   396,    56,   393,   213,   651,   215,   653,   654,
     655,   656,   657,   658,   659,   660,   661,   662,   663,   664,
     665,   216,   217,    51,   215,    93,    54,    55,    56,    57,
     215,    59,    81,   215,   428,     4,   284,   215,   432,   216,
     217,   215,   290,   291,   376,   377,   294,   216,   217,   297,
     215,   619,   300,   892,   216,   217,   589,   735,    31,   307,
     109,   393,   215,   311,    79,   313,    73,   315,   316,   317,
     175,   319,   320,   216,   217,   157,   324,   325,   217,   841,
      19,   329,   330,   331,   332,   333,   334,   335,   336,   337,
     803,     4,   340,   216,   217,   725,   726,   345,   147,     4,
     149,   150,   151,   152,   153,     9,   639,   216,   176,   177,
     163,   756,    39,   216,   217,   216,   217,    15,     8,     9,
      10,    11,    12,   172,   173,   216,   217,   521,   216,   217,
     843,   216,   526,   527,   847,   529,    63,   531,    35,   216,
     217,   216,   217,   215,    41,    81,    82,   860,    75,   213,
      77,    78,     6,   866,     6,   691,   217,   551,    53,   872,
     216,   217,   215,   109,   216,   217,   414,   415,   216,   217,
     738,    61,    62,    63,    64,    65,    66,    67,   589,   216,
     217,    78,   109,   205,    74,    63,   434,     8,     9,    10,
      11,    12,   216,   217,   164,   589,    93,    94,    95,   593,
     594,   147,   164,   149,   150,   151,   152,   153,    96,    97,
      23,   605,   216,   217,   217,     8,     9,    10,    11,    12,
     110,   111,   216,   217,   216,   217,   172,   173,   192,   193,
     478,   479,   251,   252,   798,   596,   597,   163,   164,    45,
      61,    62,    63,    64,    65,    66,    67,   892,   241,   242,
     216,   353,   354,    74,   502,   503,    51,    52,    53,    54,
      55,    56,    57,   217,    59,   502,   503,    16,    61,   130,
     215,   215,    29,   216,   216,    83,   217,   671,   215,    73,
     205,   215,    52,   677,   170,   217,   158,   174,   216,   110,
     111,    45,   216,   687,   688,   689,    58,    17,   692,   689,
     694,    51,    18,    51,   218,   216,   870,     9,   215,     4,
       4,     4,     4,   203,   204,   205,   206,   207,   208,   209,
     210,   211,   152,   571,   216,   142,   142,   217,   576,   577,
     578,   725,   726,   216,   205,   217,    53,    40,   586,   733,
     734,   439,   440,   441,   442,   443,   444,   445,   215,   215,
     219,   143,   217,   451,   452,   453,   143,    40,   456,   215,
     458,   459,   460,    40,   215,   463,   464,   465,   466,   467,
     468,     8,     9,    10,    11,    12,   215,   215,   201,   215,
     217,   215,   203,   204,   205,   206,   207,   208,   209,   210,
     211,   109,   674,   215,   311,   216,   518,   527,   792,     8,
       9,    10,    11,    12,   798,   282,   816,   571,   348,   803,
     203,   204,   205,   206,   207,   208,   209,   210,   211,   402,
     838,   688,   670,   694,   833,   897,   674,   542,   186,   695,
     388,   679,   370,   394,   531,   711,   295,   557,   413,   833,
       8,     9,    10,    11,    12,   839,   627,    -1,    -1,   843,
      -1,   374,    61,   847,    63,    64,    65,    66,    67,    -1,
      -1,    -1,    -1,    -1,    -1,    74,   860,    -1,    -1,    -1,
     864,    -1,   866,   721,    -1,    -1,   870,    -1,   872,    -1,
      -1,    -1,     8,     9,    10,    11,    12,    -1,   736,    -1,
      -1,    -1,    -1,    61,    62,    63,    64,    65,    66,    67,
      -1,   110,   111,   897,    -1,   899,    74,    -1,   606,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   615,   616,   617,
     618,    -1,   620,    -1,    -1,    -1,    -1,   625,    -1,    -1,
      -1,    -1,    -1,   631,   632,    61,    62,    63,    64,    65,
      66,    67,   110,   111,    -1,    -1,    -1,    -1,    74,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   812,    -1,   203,   204,   205,   206,
     207,   208,   209,   210,   211,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,   830,    -1,   110,   111,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   203,   204,   205,   206,   207,   208,
     209,   210,   211,    -1,    -1,    -1,     3,     4,     5,     6,
       7,   859,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   877,
      -1,    -1,    -1,    -1,    -1,   203,   204,   205,   206,   207,
     208,   209,   210,   211,    -1,    -1,    -1,   745,   216,    -1,
      -1,   749,    -1,   751,    -1,    -1,    -1,    -1,   906,     8,
       9,    10,    11,    12,    -1,    -1,    63,    -1,    -1,    -1,
      -1,    68,    -1,    -1,    -1,    72,    73,   203,   204,   205,
     206,   207,   208,   209,   210,   211,    -1,    -1,    -1,    -1,
     216,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   819,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,   132,   133,   134,   135,   136,
     137,   138,   139,   140,   141,   142,   143,   144,   145,   146,
     147,   148,   149,   150,   151,   152,   153,   154,   155,   156,
     157,   158,   159,   160,   161,   162,   163,   164,   165,   166,
     167,   168,   169,   170,   171,   172,   173,   174,   175,   176,
     177,   178,   179,   180,   181,   182,   183,   184,   185,   186,
     187,   188,   189,   190,   191,   192,   193,   194,   195,   196,
     197,   198,   199,   200,   201,   202,    -1,    -1,    -1,   206,
     207,     3,     4,     5,     6,     7,    -1,    -1,   215,   216,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
       8,     9,    -1,    25,    26,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   203,   204,   205,   206,   207,   208,
     209,   210,   211,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    63,    -1,    -1,    -1,    -1,    68,    -1,    -1,    -1,
      72,    73,    -1,    -1,    -1,    -1,    -1,    65,    66,    67,
      -1,    -1,    -1,    -1,    -1,    -1,    74,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
     132,   133,   134,   135,   136,   137,   138,   139,   140,   141,
     142,   143,   144,   145,   146,   147,   148,   149,   150,   151,
     152,   153,   154,   155,   156,   157,   158,   159,   160,   161,
     162,   163,   164,   165,   166,   167,   168,   169,   170,   171,
     172,   173,   174,   175,   176,   177,   178,   179,   180,   181,
     182,   183,   184,   185,   186,   187,   188,   189,   190,   191,
     192,   193,   194,   195,   196,   197,   198,   199,   200,   201,
     202,    -1,    -1,    -1,   206,   207,   208,     3,     4,     5,
       6,     7,    -1,   215,    -1,    -1,    -1,    13,   206,   207,
     208,   209,   210,   211,    13,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    29,    -1,    -1,    -1,    -1,    27,    -1,
      29,    30,    31,    32,    33,    -1,    -1,    36,    37,    -1,
      -1,    -1,    -1,    42,    43,    44,    45,    46,    47,    48,
      49,    50,    -1,    -1,    -1,    -1,    -1,    63,    -1,    -1,
      -1,    -1,    68,    -1,    -1,    -1,    72,    73,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    84,    85,    86,    87,    88,
      -1,    -1,    -1,    -1,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,     3,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,   119,   120,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,   132,   133,   134,   135,
     136,   137,   138,   139,   140,   141,   142,   143,   144,   145,
     146,   147,   148,   149,   150,   151,   152,   153,   154,   155,
     156,   157,   158,   159,   160,   161,   162,   163,   164,   165,
     166,   167,   168,   169,   170,   171,   172,   173,   174,   175,
     176,   177,   178,   179,   180,   181,   182,   183,   184,   185,
     186,   187,   188,   189,   190,   191,   192,   193,   194,   195,
     196,   197,   198,   199,   200,   201,   202,    -1,    -1,    -1,
     206,   207,     3,     4,     5,     6,     7,    -1,    -1,   215,
      -1,    -1,    -1,    -1,    -1,    -1,   215,    -1,    -1,    -1,
      -1,    -1,   121,   122,   123,   124,   125,   126,   127,   128,
     129,    -1,   131,   132,   133,   134,    -1,   136,   137,   138,
     139,   140,   141,   142,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    63,    -1,    -1,    -1,    -1,    68,    -1,    -1,
      -1,    72,    73,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   185,   186,   187,   188,
     189,   190,   191,   192,   193,   194,   195,    -1,    -1,   100,
     101,   102,   103,   104,   105,   106,   107,   108,   109,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   119,   120,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,   132,   133,   134,   135,   136,   137,   138,   139,   140,
     141,   142,   143,   144,   145,   146,   147,   148,   149,   150,
     151,   152,   153,   154,   155,   156,   157,   158,   159,   160,
     161,   162,   163,   164,   165,   166,   167,   168,   169,   170,
     171,   172,   173,   174,   175,   176,   177,   178,   179,   180,
     181,   182,   183,   184,   185,   186,   187,   188,   189,   190,
     191,   192,   193,   194,   195,   196,   197,   198,   199,   200,
     201,   202,    -1,    -1,    -1,   206,   207,   208,     3,     4,
       5,     6,     7,    -1,   215,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    63,    -1,
      -1,    -1,    -1,    68,    69,    -1,    -1,    72,    73,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,   132,   133,   134,
     135,   136,   137,   138,   139,   140,   141,   142,   143,   144,
     145,   146,   147,   148,   149,   150,   151,   152,   153,   154,
     155,   156,   157,   158,   159,   160,   161,   162,   163,   164,
     165,   166,   167,   168,   169,   170,   171,   172,   173,   174,
     175,   176,   177,   178,   179,   180,   181,   182,   183,   184,
     185,   186,   187,   188,   189,   190,   191,   192,   193,   194,
     195,   196,   197,   198,   199,   200,   201,   202,    -1,    -1,
      -1,   206,   207,     3,     4,     5,     6,     7,    -1,    -1,
     215,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    25,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    63,    -1,    -1,    -1,    -1,    68,    -1,
      -1,    -1,    72,    73,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
     100,   101,   102,   103,   104,   105,   106,   107,   108,   109,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   119,
     120,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,    -1,    -1,    -1,   206,   207,     3,     4,
       5,     6,     7,    -1,    -1,   215,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    63,    -1,
      -1,    -1,    -1,    68,    -1,    -1,    -1,    72,    73,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,   132,   133,   134,
     135,   136,   137,   138,   139,   140,   141,   142,   143,   144,
     145,   146,   147,   148,   149,   150,   151,   152,   153,   154,
     155,   156,   157,   158,   159,   160,   161,   162,   163,   164,
     165,   166,   167,   168,   169,   170,   171,   172,   173,   174,
     175,   176,   177,   178,   179,   180,   181,   182,   183,   184,
     185,   186,   187,   188,   189,   190,   191,   192,   193,   194,
     195,   196,   197,   198,   199,   200,   201,   202,    -1,    -1,
      -1,   206,   207,     3,     4,     5,     6,     7,    -1,    -1,
     215,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    68,    -1,
      -1,    -1,    72,    73,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
     100,   101,   102,   103,   104,   105,   106,   107,   108,   109,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   119,
     120,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,    -1,    -1,   206,   207,    -1,    -1,
      -1,    -1,    -1,    13,    -1,   215,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    29,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,     3,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   215,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,   132,   133,   134,
     135,   136,   137,   138,   139,   140,   141,   142,   143,   144,
     145,   146,   147,   148,   149,   150,   151,   152,   153,   154,
     155,   156,   157,   158,   159,   160,   161,   162,   163,   164,
     165,   166,   167,   168,   169,   170,   171,   172,   173,   174,
     175,   176,   177,   178,   179,   180,   181,   182,   183,   184,
     185,   186,   187,   188,   189,   190,   191,   192,   193,   194,
     195,   196,   197,   198,   199,   200,   201,   202,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
     215,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,    -1,    -1,    -1,    -1,     8,     9,
      10,    11,    12,    -1,    -1,   215,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      60,    61,    62,    63,    64,    65,    66,    67,    -1,    -1,
      -1,    -1,    -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
     110,   111,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,   203,   204,   205,   206,   207,   208,   209,
     210,   211,     8,     9,    10,    11,    12,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,     8,     9,    10,    11,
      12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    61,    62,    63,    64,    65,
      66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    61,
      62,    63,    64,    65,    66,    67,    -1,    -1,    -1,    -1,
      -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   110,   111,    -1,     3,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,   111,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,     3,    -1,   203,   204,   205,
     206,   207,   208,   209,   210,   211,    -1,    -1,    -1,    -1,
     216,   203,   204,   205,   206,   207,   208,   209,   210,   211,
      -1,    -1,    -1,    -1,   216,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,   132,   133,   134,   135,
     136,   137,   138,   139,   140,   141,   142,   143,   144,   145,
     146,   147,   148,   149,   150,   151,   152,   153,   154,   155,
     156,   157,   158,   159,   160,   161,   162,   163,   164,   165,
     166,   167,   168,   169,   170,   171,   172,   173,   174,   175,
     176,   177,   178,   179,   180,   181,   182,   183,   184,   185,
     186,   187,   188,   189,   190,   191,   192,   193,   194,   195,
     196,   197,   198,   199,   200,   201,   202,    -1,    -1,    -1,
      -1,    -1,   208,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,   132,   133,   134,   135,   136,   137,
     138,   139,   140,   141,   142,   143,   144,   145,   146,   147,
     148,   149,   150,   151,   152,   153,   154,   155,   156,   157,
     158,   159,   160,   161,   162,   163,   164,   165,   166,   167,
     168,   169,   170,   171,   172,   173,   174,   175,   176,   177,
     178,   179,   180,   181,   182,   183,   184,   185,   186,   187,
     188,   189,   190,   191,   192,   193,   194,   195,   196,   197,
     198,   199,   200,   201,   202,     3,     4,     5,     6,    -1,
     208,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,     8,
       9,    10,    11,    12,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    61,    62,    63,    64,    65,    66,    67,    77,
      -1,    -1,    -1,    -1,    -1,    74,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    96,    97,   107,
     108,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   110,   111,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,   132,   133,   134,   135,   136,   137,
     138,   139,   140,   141,   142,   143,   144,   145,   146,   147,
     148,   149,   150,   151,   152,   153,   154,   155,   156,   157,
     158,   159,   160,   161,   162,   163,   164,   165,   166,   167,
     168,   169,   170,   171,   172,   173,   174,   175,   176,   177,
     178,   179,   180,   181,   182,   183,   184,   185,   186,   187,
     188,   189,   190,   191,   192,   193,   194,   195,   196,   197,
     198,   199,   200,   201,   202,    -1,    -1,    -1,   206,   207,
       3,     4,    -1,     6,   203,   204,   205,   206,   207,   208,
     209,   210,   211,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    52,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    61,    62,    63,    64,
      65,    66,    67,    -1,    69,    -1,    -1,    -1,    -1,    74,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   107,   108,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   110,   111,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
      -1,    -1,    -1,   206,   207,    -1,    -1,    -1,   203,   204,
     205,   206,   207,   208,   209,   210,   211,     8,     9,    10,
      11,    12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      21,     8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    20,    -1,     8,     9,    10,    11,    12,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      61,    62,    63,    64,    65,    66,    67,    -1,    -1,    -1,
      -1,    -1,    -1,    74,    61,    62,    63,    64,    65,    66,
      67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    61,    62,
      63,    64,    65,    66,    67,    -1,    -1,    70,    -1,    -1,
      -1,    74,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,
     111,     8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,   110,   111,     8,     9,    10,    11,    12,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,   111,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    60,    61,    62,    63,    64,    65,    66,
      67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    61,    62,
      63,    64,    65,    66,    67,    -1,    -1,    70,    -1,    -1,
      -1,    74,     8,     9,    10,    11,    12,    -1,    -1,    -1,
      -1,    -1,   203,   204,   205,   206,   207,   208,   209,   210,
     211,    -1,    -1,   110,   111,    -1,   203,   204,   205,   206,
     207,   208,   209,   210,   211,    -1,    -1,   110,   111,    -1,
     203,   204,   205,   206,   207,   208,   209,   210,   211,    -1,
      -1,    -1,    -1,    -1,    -1,    61,    62,    63,    64,    65,
      66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,     8,     9,    10,    11,    12,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   110,   111,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   203,   204,   205,   206,
     207,   208,   209,   210,   211,    -1,    -1,    -1,    -1,    -1,
     203,   204,   205,   206,   207,   208,   209,   210,   211,    63,
      64,    65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,
      74,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
       3,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   110,   111,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   203,   204,   205,
     206,   207,   208,   209,   210,   211,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    48,    49,    -1,    -1,    -1,
      -1,    -1,    -1,    56,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,     3,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    25,    -1,    -1,    -1,   203,
     204,   205,   206,   207,   208,   209,   210,   211,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,    -1,    -1,    -1,    -1,    91,    92,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    25,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      60,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    81,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    76,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,     3,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,   132,   133,   134,   135,   136,   137,
     138,   139,   140,   141,   142,   143,   144,   145,   146,   147,
     148,   149,   150,   151,   152,   153,   154,   155,   156,   157,
     158,   159,   160,   161,   162,   163,   164,   165,   166,   167,
     168,   169,   170,   171,   172,   173,   174,   175,   176,   177,
     178,   179,   180,   181,   182,   183,   184,   185,   186,   187,
     188,   189,   190,   191,   192,   193,   194,   195,   196,   197,
     198,   199,   200,   201,   202,     3,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,   132,   133,   134,   135,   136,   137,
     138,   139,   140,   141,   142,   143,   144,   145,   146,   147,
     148,   149,   150,   151,   152,   153,   154,   155,   156,   157,
     158,   159,   160,   161,   162,   163,   164,   165,   166,   167,
     168,   169,   170,   171,   172,   173,   174,   175,   176,   177,
     178,   179,   180,   181,   182,   183,   184,   185,   186,   187,
     188,   189,   190,   191,   192,   193,   194,   195,   196,   197,
     198,   199,   200,   201,   202
};

/* YYSTOS[STATE-NUM] -- The symbol kind of the accessing symbol of
   state STATE-NUM.  */
static const yytype_int16 yystos[] =
{
       0,    13,    27,    29,    30,    31,    32,    33,    36,    37,
      42,    43,    44,    45,    46,    47,    48,    49,    50,    84,
      85,    86,    87,    88,   215,   221,   222,   223,   224,   225,
     252,   257,   259,   261,   273,   279,   282,   286,   296,   302,
     309,   312,   315,   320,    26,   226,    28,   215,   255,     3,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,   132,   133,   134,   135,   136,   137,   138,   139,   140,
     141,   142,   143,   144,   145,   146,   147,   148,   149,   150,
     151,   152,   153,   154,   155,   156,   157,   158,   159,   160,
     161,   162,   163,   164,   165,   166,   167,   168,   169,   170,
     171,   172,   173,   174,   175,   176,   177,   178,   179,   180,
     181,   182,   183,   184,   185,   186,   187,   188,   189,   190,
     191,   192,   193,   194,   195,   196,   197,   198,   199,   200,
     201,   202,   238,   239,   341,   342,    91,    92,   142,   169,
     317,   341,    14,    41,    78,    93,    94,    95,   262,   274,
      34,    35,    41,    34,    89,    90,   297,   297,   297,   297,
     238,    48,    49,    56,   163,   215,   310,   239,   280,   311,
     311,    34,   169,   313,    48,   163,   215,   321,    25,   317,
      25,   317,    25,    93,   176,   177,    89,   224,     0,   214,
      19,    22,    23,    24,   245,     4,     5,     6,     7,    63,
      68,    72,    73,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,   119,   120,   139,   141,   142,   206,   207,
     208,   215,   228,   229,   323,   325,   326,   327,   328,   331,
     341,   238,   216,   322,   323,   217,   215,    60,   240,   341,
     213,   317,   317,   143,    80,   205,   316,   213,   238,   341,
      34,    34,    35,    79,   264,   264,   264,   264,    63,   156,
     158,   175,   298,   299,   300,   215,   303,   310,   310,    48,
      49,    56,   288,   291,   292,   341,   311,   217,   280,   288,
     222,   298,   216,   222,    17,    25,    26,   227,   227,   227,
      20,    21,   251,   323,    69,   323,   332,   215,   215,   215,
     215,   215,   337,     4,   337,   323,   323,   215,   223,   323,
      14,   217,   231,     8,     9,    10,    11,    12,    60,    61,
      62,    63,    64,    65,    66,    67,    74,   110,   111,   203,
     204,   205,   206,   207,   208,   209,   210,   211,   230,   341,
     215,   213,   215,   253,   216,   217,   215,   239,   341,    31,
     215,   241,   341,   316,   316,     4,     5,     6,    77,   107,
     108,   206,   207,   295,   319,   341,   318,   319,   341,   240,
      81,   287,   289,   290,   341,    79,   263,   263,   263,    73,
     280,   280,   341,   239,   175,   157,   169,   202,   217,   340,
     341,    14,    80,   216,   217,   205,   293,   239,   117,   165,
     314,   216,   245,   246,   247,   323,   224,   224,   224,    25,
     323,   323,   323,   332,    69,    71,   333,   323,   223,   322,
     323,   295,   338,     4,     4,   224,   216,   216,   215,   232,
     233,   234,   238,   229,    15,   242,   323,     3,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   131,   132,   133,
     134,   136,   137,   138,   139,   140,   141,   142,   185,   186,
     187,   188,   189,   190,   191,   192,   193,   194,   195,   334,
     335,   323,   323,   323,   341,   323,   323,    65,    66,    67,
      74,    63,   107,   108,   109,   118,   215,   323,   323,   206,
     207,   324,   325,   323,   323,   323,   323,   323,   323,   323,
     323,   323,    25,    26,   208,   323,   329,   330,   208,   341,
     340,    77,   223,   254,   323,   322,   216,   241,   258,   341,
     340,   213,   318,   318,     6,     6,   217,    53,   260,   289,
     290,   293,    63,   239,   239,   275,   341,   166,   167,   281,
     281,    36,    38,   283,   284,   158,   160,   161,   301,   300,
     216,   217,     4,   154,   304,     4,   155,   305,   311,   291,
       4,    52,   107,   108,   294,   295,   341,   164,   164,   281,
     251,   217,    96,    97,   248,   249,    21,    20,    70,   333,
     323,   323,    45,    60,   216,   216,   217,   216,   217,   215,
     223,   233,   234,   217,    51,    54,    55,    56,    57,    59,
     235,   240,   323,    16,   243,   213,   337,   339,   339,   339,
     339,   339,   339,   339,   339,   130,   337,   337,   337,   135,
     337,   339,   339,   339,   337,   337,   339,   337,   339,   339,
     339,   337,   337,   339,   339,   339,   339,   339,   339,   215,
     323,   323,   324,   107,   108,   109,   118,   223,   322,   324,
     324,     8,     9,    10,    11,    12,    61,   203,   204,   205,
     206,   207,   208,   209,   210,   211,   330,   330,   216,   216,
     217,   213,   216,    29,    83,   256,   216,   217,   231,   205,
     216,   341,   319,   232,   242,   294,    73,   215,   215,    52,
     170,   285,    76,   272,   285,   217,   159,   162,   158,   341,
      81,   109,   147,   149,   150,   151,   152,   153,   172,   173,
     306,   307,   308,   306,   247,   174,   250,   323,   323,   323,
      45,    70,   334,   323,   295,   216,   216,   233,   233,    58,
     236,   236,   236,    51,    51,    17,    18,   244,   341,   339,
     218,   339,   339,   339,   339,   337,   339,    81,    82,   336,
     339,   336,   339,   339,   223,   322,    61,   216,   216,   324,
     334,   324,   324,   324,   324,   324,   324,   324,   324,   324,
     324,   324,   324,   324,   216,   216,   323,   208,   341,   228,
     341,   242,   323,   256,   266,   267,   268,   271,   272,   341,
     266,   238,   264,   341,    39,    78,   268,   284,   215,     4,
       4,     4,     4,   152,   308,    98,    99,   323,   216,   216,
     240,   240,    52,    53,   237,   233,   233,   322,   323,   337,
       6,   219,   339,   142,   142,   339,   339,   216,   216,   324,
     205,   256,   216,   217,    39,    75,    78,   334,   216,    53,
     276,   341,    40,   215,   288,   340,   323,   215,   237,   339,
     219,   143,   143,   323,    81,    82,   265,   267,    40,   215,
     215,   269,   265,   341,   215,   281,   215,   340,   216,   340,
     215,   201,   215,   323,   340,   270,   272,   215,   277,   278,
     327,   341,   340,   216,   216,   288,   340,   216,   216,    39,
      63,    75,    77,    78,   109,   323,   216,   217,   248,   213,
     248,   216,   216,   216,    40,   109,   215,   324,   216,   242,
     278,   341,   323,   248,   216
};

/* YYR1[RULE-NUM] -- Symbol kind of the left-hand side of rule RULE-NUM.  */
static const yytype_int16 yyr1[] =
{
       0,   220,   221,   221,   221,   221,   222,   222,   222,   222,
     222,   222,   222,   222,   222,   222,   222,   222,   222,   222,
     222,   223,   224,   224,   224,   224,   224,   225,   225,   226,
     226,   227,   227,   227,   228,   228,   229,   229,   230,   230,
     230,   231,   231,   232,   232,   233,   233,   233,   233,   234,
     234,   234,   235,   235,   235,   235,   236,   236,   237,   237,
     237,   238,   238,   239,   239,   239,   240,   240,   240,   241,
     241,   242,   242,   243,   243,   244,   244,   245,   245,   246,
     246,   247,   248,   249,   249,   249,   250,   250,   250,   251,
     251,   251,   251,   251,   251,   252,   253,   253,   254,   254,
     255,   255,   255,   256,   256,   257,   258,   258,   259,   260,
     260,   261,   261,   262,   262,   262,   263,   263,   264,   264,
     265,   265,   265,   266,   266,   267,   267,   268,   269,   269,
     270,   270,   270,   270,   270,   270,   271,   271,   271,   272,
     272,   273,   274,   274,   275,   275,   276,   276,   277,   277,
     278,   278,   278,   279,   279,   279,   280,   280,   281,   281,
     281,   282,   283,   283,   284,   284,   284,   284,   285,   285,
     286,   287,   287,   287,   288,   288,   289,   289,   290,   291,
     291,   292,   292,   292,   292,   293,   293,   294,   294,   294,
     294,   294,   294,   295,   295,   295,   296,   296,   296,   296,
     296,   297,   297,   297,   298,   298,   299,   299,   300,   300,
     300,   300,   300,   301,   301,   301,   301,   302,   302,   303,
     303,   304,   304,   305,   305,   306,   306,   306,   307,   307,
     308,   308,   308,   308,   308,   308,   308,   308,   308,   309,
     309,   309,   309,   310,   310,   310,   310,   310,   311,   311,
     312,   313,   313,   313,   314,   314,   314,   315,   315,   315,
     315,   315,   315,   315,   315,   315,   315,   315,   315,   316,
     316,   316,   317,   317,   318,   318,   319,   319,   319,   319,
     319,   319,   319,   320,   321,   321,   321,   321,   322,   322,
     323,   323,   323,   323,   323,   323,   323,   323,   323,   323,
     323,   323,   323,   323,   323,   323,   323,   323,   323,   323,
     323,   323,   323,   323,   323,   323,   323,   323,   323,   323,
     323,   323,   323,   323,   323,   323,   323,   323,   323,   323,
     324,   324,   324,   324,   324,   324,   324,   324,   324,   324,
     324,   324,   324,   324,   324,   324,   324,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   326,   326,   326,   326,   326,   327,   327,
     327,   327,   328,   328,   329,   329,   330,   330,   331,   331,
     332,   332,   333,   333,   334,   334,   334,   334,   334,   334,
     334,   334,   334,   334,   334,   334,   334,   334,   334,   334,
     334,   334,   335,   335,   335,   335,   335,   335,   335,   335,
     335,   335,   335,   335,   335,   335,   335,   335,   335,   336,
     336,   336,   337,   337,   338,   338,   339,   339,   339,   340,
     340,   341,   341,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342,   342,   342,   342,   342,   342,
     342,   342,   342,   342,   342
};

/* YYR2[RULE-NUM] -- Number of symbols on the right-hand side of rule RULE-NUM.  */
static const yytype_int8 yyr2[] =
{
       0,     2,     0,     2,     3,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     3,     1,     5,     4,     4,     4,     7,     2,     1,
       0,     1,     1,     0,     1,     3,     2,     1,     2,     1,
       0,     2,     0,     1,     3,     2,     1,     4,     4,     5,
       4,     4,     1,     2,     2,     2,     1,     0,     2,     4,
       0,     1,     4,     1,     3,     5,     3,     2,     0,     3,
       0,     2,     0,     3,     0,     2,     0,     3,     0,     1,
       3,     2,     2,     1,     1,     0,     2,     2,     0,     2,
       2,     2,     4,     4,     0,     6,     3,     0,     1,     2,
       3,     5,     2,     2,     0,     8,     3,     5,     7,     2,
       0,     9,     9,     1,     1,     0,     3,     0,     2,     0,
       4,     2,     0,     1,     3,     1,     1,     3,     2,     0,
       3,     2,     3,     2,     3,     5,     6,     5,     5,     2,
       0,    12,     1,     0,     1,     0,     2,     0,     1,     3,
       2,     4,     2,     5,     5,     4,     1,     3,     1,     1,
       0,     5,     1,     3,     7,     6,     3,     5,     1,     0,
       4,     2,     1,     0,     1,     3,     1,     2,     3,     3,
       1,     1,     1,     1,     1,     1,     0,     1,     1,     1,
       1,     1,     1,     1,     2,     2,     3,     3,     2,     2,
       2,     1,     1,     0,     1,     0,     1,     3,     3,     2,
       2,     1,     2,     2,     2,     2,     1,     6,     6,     3,
       0,     1,     1,     1,     1,     4,     1,     0,     1,     2,
       1,     1,     1,     1,     2,     2,     2,     2,     3,     5,
       3,     2,     2,     1,     1,     2,     2,     0,     1,     0,
       5,     1,     1,     0,     2,     2,     0,     4,     5,     5,
       4,     2,     2,     2,     2,     2,     2,     2,     2,     1,
       1,     0,     1,     3,     1,     3,     1,     1,     1,     1,
       1,     1,     1,     3,     3,     1,     1,     0,     1,     3,
       1,     3,     3,     2,     3,     4,     2,     2,     3,     4,
       3,     4,     3,     4,     3,     3,     3,     3,     3,     3,
       5,     6,     5,     6,     5,     6,     3,     4,     3,     4,
       3,     3,     3,     3,     3,     3,     3,     2,     2,     3,
       1,     3,     3,     3,     3,     3,     3,     3,     3,     3,
       3,     3,     3,     3,     2,     2,     3,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     3,     3,     4,     1,
       6,     4,     6,     1,     1,     1,     1,     1,     1,     1,
       3,     2,     3,     1,     3,     3,     5,     5,     4,     4,
       5,     5,     1,     3,     1,     0,     1,     3,     5,     4,
       4,     5,     2,     0,     1,     2,     2,     2,     2,     2,
       3,     3,     2,     3,     3,     4,     3,     2,     4,     3,
       2,     4,     3,     5,     2,     2,     2,     2,     3,     3,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     3,
       3,     0,     3,     0,     1,     3,     3,     4,     0,     1,
       3,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1
};


enum { YYENOMEM = -2 };

#define yyerrok         (yyerrstatus = 0)
#define yyclearin       (yychar = YYEMPTY)

#define YYACCEPT        goto yyacceptlab
#define YYABORT         goto yyabortlab
#define YYERROR         goto yyerrorlab
#define YYNOMEM         goto yyexhaustedlab


#define YYRECOVERING()  (!!yyerrstatus)

#define YYBACKUP(Token, Value)                                    \
  do                                                              \
    if (yychar == YYEMPTY)                                        \
      {                                                           \
        yychar = (Token);                                         \
        yylval = (Value);                                         \
        YYPOPSTACK (yylen);                                       \
        yystate = *yyssp;                                         \
        goto yybackup;                                            \
      }                                                           \
    else                                                          \
      {                                                           \
        yyerror (&yylloc, scanner, ctx, YY_("syntax error: cannot back up")); \
        YYERROR;                                                  \
      }                                                           \
  while (0)

/* Backward compatibility with an undocumented macro.
   Use YYerror or YYUNDEF. */
#define YYERRCODE YYUNDEF

/* YYLLOC_DEFAULT -- Set CURRENT to span from RHS[1] to RHS[N].
   If N is 0, then set CURRENT to the empty location which ends
   the previous symbol: RHS[0] (always defined).  */

#ifndef YYLLOC_DEFAULT
# define YYLLOC_DEFAULT(Current, Rhs, N)                                \
    do                                                                  \
      if (N)                                                            \
        {                                                               \
          (Current).first_line   = YYRHSLOC (Rhs, 1).first_line;        \
          (Current).first_column = YYRHSLOC (Rhs, 1).first_column;      \
          (Current).last_line    = YYRHSLOC (Rhs, N).last_line;         \
          (Current).last_column  = YYRHSLOC (Rhs, N).last_column;       \
        }                                                               \
      else                                                              \
        {                                                               \
          (Current).first_line   = (Current).last_line   =              \
            YYRHSLOC (Rhs, 0).last_line;                                \
          (Current).first_column = (Current).last_column =              \
            YYRHSLOC (Rhs, 0).last_column;                              \
        }                                                               \
    while (0)
#endif

#define YYRHSLOC(Rhs, K) ((Rhs)[K])


/* Enable debugging if requested.  */
#if YYDEBUG

# ifndef YYFPRINTF
#  include <stdio.h> /* INFRINGES ON USER NAME SPACE */
#  define YYFPRINTF fprintf
# endif

# define YYDPRINTF(Args)                        \
do {                                            \
  if (yydebug)                                  \
    YYFPRINTF Args;                             \
} while (0)


/* YYLOCATION_PRINT -- Print the location on the stream.
   This macro was not mandated originally: define only if we know
   we won't break user code: when these are the locations we know.  */

# ifndef YYLOCATION_PRINT

#  if defined YY_LOCATION_PRINT

   /* Temporary convenience wrapper in case some people defined the
      undocumented and private YY_LOCATION_PRINT macros.  */
#   define YYLOCATION_PRINT(File, Loc)  YY_LOCATION_PRINT(File, *(Loc))

#  elif defined YYLTYPE_IS_TRIVIAL && YYLTYPE_IS_TRIVIAL

/* Print *YYLOCP on YYO.  Private, do not rely on its existence. */

YY_ATTRIBUTE_UNUSED
static int
yy_location_print_ (FILE *yyo, YYLTYPE const * const yylocp)
{
  int res = 0;
  int end_col = 0 != yylocp->last_column ? yylocp->last_column - 1 : 0;
  if (0 <= yylocp->first_line)
    {
      res += YYFPRINTF (yyo, "%d", yylocp->first_line);
      if (0 <= yylocp->first_column)
        res += YYFPRINTF (yyo, ".%d", yylocp->first_column);
    }
  if (0 <= yylocp->last_line)
    {
      if (yylocp->first_line < yylocp->last_line)
        {
          res += YYFPRINTF (yyo, "-%d", yylocp->last_line);
          if (0 <= end_col)
            res += YYFPRINTF (yyo, ".%d", end_col);
        }
      else if (0 <= end_col && yylocp->first_column < end_col)
        res += YYFPRINTF (yyo, "-%d", end_col);
    }
  return res;
}

#   define YYLOCATION_PRINT  yy_location_print_

    /* Temporary convenience wrapper in case some people defined the
       undocumented and private YY_LOCATION_PRINT macros.  */
#   define YY_LOCATION_PRINT(File, Loc)  YYLOCATION_PRINT(File, &(Loc))

#  else

#   define YYLOCATION_PRINT(File, Loc) ((void) 0)
    /* Temporary convenience wrapper in case some people defined the
       undocumented and private YY_LOCATION_PRINT macros.  */
#   define YY_LOCATION_PRINT  YYLOCATION_PRINT

#  endif
# endif /* !defined YYLOCATION_PRINT */


# define YY_SYMBOL_PRINT(Title, Kind, Value, Location)                    \
do {                                                                      \
  if (yydebug)                                                            \
    {                                                                     \
      YYFPRINTF (stderr, "%s ", Title);                                   \
      yy_symbol_print (stderr,                                            \
                  Kind, Value, Location, scanner, ctx); \
      YYFPRINTF (stderr, "\n");                                           \
    }                                                                     \
} while (0)


/*-----------------------------------.
| Print this symbol's value on YYO.  |
`-----------------------------------*/

static void
yy_symbol_value_print (FILE *yyo,
                       yysymbol_kind_t yykind, YYSTYPE const * const yyvaluep, YYLTYPE const * const yylocationp, void *scanner, SpParseCtx *ctx)
{
  FILE *yyoutput = yyo;
  YY_USE (yyoutput);
  YY_USE (yylocationp);
  YY_USE (scanner);
  YY_USE (ctx);
  if (!yyvaluep)
    return;
  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  YY_USE (yykind);
  YY_IGNORE_MAYBE_UNINITIALIZED_END
}


/*---------------------------.
| Print this symbol on YYO.  |
`---------------------------*/

static void
yy_symbol_print (FILE *yyo,
                 yysymbol_kind_t yykind, YYSTYPE const * const yyvaluep, YYLTYPE const * const yylocationp, void *scanner, SpParseCtx *ctx)
{
  YYFPRINTF (yyo, "%s %s (",
             yykind < YYNTOKENS ? "token" : "nterm", yysymbol_name (yykind));

  YYLOCATION_PRINT (yyo, yylocationp);
  YYFPRINTF (yyo, ": ");
  yy_symbol_value_print (yyo, yykind, yyvaluep, yylocationp, scanner, ctx);
  YYFPRINTF (yyo, ")");
}

/*------------------------------------------------------------------.
| yy_stack_print -- Print the state stack from its BOTTOM up to its |
| TOP (included).                                                   |
`------------------------------------------------------------------*/

static void
yy_stack_print (yy_state_t *yybottom, yy_state_t *yytop)
{
  YYFPRINTF (stderr, "Stack now");
  for (; yybottom <= yytop; yybottom++)
    {
      int yybot = *yybottom;
      YYFPRINTF (stderr, " %d", yybot);
    }
  YYFPRINTF (stderr, "\n");
}

# define YY_STACK_PRINT(Bottom, Top)                            \
do {                                                            \
  if (yydebug)                                                  \
    yy_stack_print ((Bottom), (Top));                           \
} while (0)


/*------------------------------------------------.
| Report that the YYRULE is going to be reduced.  |
`------------------------------------------------*/

static void
yy_reduce_print (yy_state_t *yyssp, YYSTYPE *yyvsp, YYLTYPE *yylsp,
                 int yyrule, void *scanner, SpParseCtx *ctx)
{
  int yylno = yyrline[yyrule];
  int yynrhs = yyr2[yyrule];
  int yyi;
  YYFPRINTF (stderr, "Reducing stack by rule %d (line %d):\n",
             yyrule - 1, yylno);
  /* The symbols being reduced.  */
  for (yyi = 0; yyi < yynrhs; yyi++)
    {
      YYFPRINTF (stderr, "   $%d = ", yyi + 1);
      yy_symbol_print (stderr,
                       YY_ACCESSING_SYMBOL (+yyssp[yyi + 1 - yynrhs]),
                       &yyvsp[(yyi + 1) - (yynrhs)],
                       &(yylsp[(yyi + 1) - (yynrhs)]), scanner, ctx);
      YYFPRINTF (stderr, "\n");
    }
}

# define YY_REDUCE_PRINT(Rule)          \
do {                                    \
  if (yydebug)                          \
    yy_reduce_print (yyssp, yyvsp, yylsp, Rule, scanner, ctx); \
} while (0)

/* Nonzero means print parse trace.  It is left uninitialized so that
   multiple parsers can coexist.  */
int yydebug;
#else /* !YYDEBUG */
# define YYDPRINTF(Args) ((void) 0)
# define YY_SYMBOL_PRINT(Title, Kind, Value, Location)
# define YY_STACK_PRINT(Bottom, Top)
# define YY_REDUCE_PRINT(Rule)
#endif /* !YYDEBUG */


/* YYINITDEPTH -- initial size of the parser's stacks.  */
#ifndef YYINITDEPTH
# define YYINITDEPTH 200
#endif

/* YYMAXDEPTH -- maximum size the stacks can grow to (effective only
   if the built-in stack extension method is used).

   Do not make this value too large; the results are undefined if
   YYSTACK_ALLOC_MAXIMUM < YYSTACK_BYTES (YYMAXDEPTH)
   evaluated with infinite-precision integer arithmetic.  */

#ifndef YYMAXDEPTH
# define YYMAXDEPTH 10000
#endif






/*-----------------------------------------------.
| Release the memory associated to this symbol.  |
`-----------------------------------------------*/

static void
yydestruct (const char *yymsg,
            yysymbol_kind_t yykind, YYSTYPE *yyvaluep, YYLTYPE *yylocationp, void *scanner, SpParseCtx *ctx)
{
  YY_USE (yyvaluep);
  YY_USE (yylocationp);
  YY_USE (scanner);
  YY_USE (ctx);
  if (!yymsg)
    yymsg = "Deleting";
  YY_SYMBOL_PRINT (yymsg, yykind, yyvaluep, yylocationp);

  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  YY_USE (yykind);
  YY_IGNORE_MAYBE_UNINITIALIZED_END
}






/*----------.
| yyparse.  |
`----------*/

int
yyparse (void *scanner, SpParseCtx *ctx)
{
/* Lookahead token kind.  */
int yychar;


/* The semantic value of the lookahead symbol.  */
/* Default value used for initialization, for pacifying older GCCs
   or non-GCC compilers.  */
YY_INITIAL_VALUE (static YYSTYPE yyval_default;)
YYSTYPE yylval YY_INITIAL_VALUE (= yyval_default);

/* Location data for the lookahead symbol.  */
static YYLTYPE yyloc_default
# if defined YYLTYPE_IS_TRIVIAL && YYLTYPE_IS_TRIVIAL
  = { 1, 1, 1, 1 }
# endif
;
YYLTYPE yylloc = yyloc_default;

    /* Number of syntax errors so far.  */
    int yynerrs = 0;

    yy_state_fast_t yystate = 0;
    /* Number of tokens to shift before error messages enabled.  */
    int yyerrstatus = 0;

    /* Refer to the stacks through separate pointers, to allow yyoverflow
       to reallocate them elsewhere.  */

    /* Their size.  */
    YYPTRDIFF_T yystacksize = YYINITDEPTH;

    /* The state stack: array, bottom, top.  */
    yy_state_t yyssa[YYINITDEPTH];
    yy_state_t *yyss = yyssa;
    yy_state_t *yyssp = yyss;

    /* The semantic value stack: array, bottom, top.  */
    YYSTYPE yyvsa[YYINITDEPTH];
    YYSTYPE *yyvs = yyvsa;
    YYSTYPE *yyvsp = yyvs;

    /* The location stack: array, bottom, top.  */
    YYLTYPE yylsa[YYINITDEPTH];
    YYLTYPE *yyls = yylsa;
    YYLTYPE *yylsp = yyls;

  int yyn;
  /* The return value of yyparse.  */
  int yyresult;
  /* Lookahead symbol kind.  */
  yysymbol_kind_t yytoken = YYSYMBOL_YYEMPTY;
  /* The variables used to return semantic value and location from the
     action routines.  */
  YYSTYPE yyval;
  YYLTYPE yyloc;

  /* The locations where the error started and ended.  */
  YYLTYPE yyerror_range[3];



#define YYPOPSTACK(N)   (yyvsp -= (N), yyssp -= (N), yylsp -= (N))

  /* The number of symbols on the RHS of the reduced rule.
     Keep to zero when no symbol should be popped.  */
  int yylen = 0;

  YYDPRINTF ((stderr, "Starting parse\n"));

  yychar = YYEMPTY; /* Cause a token to be read.  */

  yylsp[0] = yylloc;
  goto yysetstate;


/*------------------------------------------------------------.
| yynewstate -- push a new state, which is found in yystate.  |
`------------------------------------------------------------*/
yynewstate:
  /* In all cases, when you get here, the value and location stacks
     have just been pushed.  So pushing a state here evens the stacks.  */
  yyssp++;


/*--------------------------------------------------------------------.
| yysetstate -- set current state (the top of the stack) to yystate.  |
`--------------------------------------------------------------------*/
yysetstate:
  YYDPRINTF ((stderr, "Entering state %d\n", yystate));
  YY_ASSERT (0 <= yystate && yystate < YYNSTATES);
  YY_IGNORE_USELESS_CAST_BEGIN
  *yyssp = YY_CAST (yy_state_t, yystate);
  YY_IGNORE_USELESS_CAST_END
  YY_STACK_PRINT (yyss, yyssp);

  if (yyss + yystacksize - 1 <= yyssp)
#if !defined yyoverflow && !defined YYSTACK_RELOCATE
    YYNOMEM;
#else
    {
      /* Get the current used size of the three stacks, in elements.  */
      YYPTRDIFF_T yysize = yyssp - yyss + 1;

# if defined yyoverflow
      {
        /* Give user a chance to reallocate the stack.  Use copies of
           these so that the &'s don't force the real ones into
           memory.  */
        yy_state_t *yyss1 = yyss;
        YYSTYPE *yyvs1 = yyvs;
        YYLTYPE *yyls1 = yyls;

        /* Each stack pointer address is followed by the size of the
           data in use in that stack, in bytes.  This used to be a
           conditional around just the two extra args, but that might
           be undefined if yyoverflow is a macro.  */
        yyoverflow (YY_("memory exhausted"),
                    &yyss1, yysize * YYSIZEOF (*yyssp),
                    &yyvs1, yysize * YYSIZEOF (*yyvsp),
                    &yyls1, yysize * YYSIZEOF (*yylsp),
                    &yystacksize);
        yyss = yyss1;
        yyvs = yyvs1;
        yyls = yyls1;
      }
# else /* defined YYSTACK_RELOCATE */
      /* Extend the stack our own way.  */
      if (YYMAXDEPTH <= yystacksize)
        YYNOMEM;
      yystacksize *= 2;
      if (YYMAXDEPTH < yystacksize)
        yystacksize = YYMAXDEPTH;

      {
        yy_state_t *yyss1 = yyss;
        union yyalloc *yyptr =
          YY_CAST (union yyalloc *,
                   YYSTACK_ALLOC (YY_CAST (YYSIZE_T, YYSTACK_BYTES (yystacksize))));
        if (! yyptr)
          YYNOMEM;
        YYSTACK_RELOCATE (yyss_alloc, yyss);
        YYSTACK_RELOCATE (yyvs_alloc, yyvs);
        YYSTACK_RELOCATE (yyls_alloc, yyls);
#  undef YYSTACK_RELOCATE
        if (yyss1 != yyssa)
          YYSTACK_FREE (yyss1);
      }
# endif

      yyssp = yyss + yysize - 1;
      yyvsp = yyvs + yysize - 1;
      yylsp = yyls + yysize - 1;

      YY_IGNORE_USELESS_CAST_BEGIN
      YYDPRINTF ((stderr, "Stack size increased to %ld\n",
                  YY_CAST (long, yystacksize)));
      YY_IGNORE_USELESS_CAST_END

      if (yyss + yystacksize - 1 <= yyssp)
        YYABORT;
    }
#endif /* !defined yyoverflow && !defined YYSTACK_RELOCATE */


  if (yystate == YYFINAL)
    YYACCEPT;

  goto yybackup;


/*-----------.
| yybackup.  |
`-----------*/
yybackup:
  /* Do appropriate processing given the current state.  Read a
     lookahead token if we need one and don't already have one.  */

  /* First try to decide what to do without reference to lookahead token.  */
  yyn = yypact[yystate];
  if (yypact_value_is_default (yyn))
    goto yydefault;

  /* Not known => get a lookahead token if don't already have one.  */

  /* YYCHAR is either empty, or end-of-input, or a valid lookahead.  */
  if (yychar == YYEMPTY)
    {
      YYDPRINTF ((stderr, "Reading a token\n"));
      yychar = yylex (&yylval, &yylloc, scanner);
    }

  if (yychar <= YYEOF)
    {
      yychar = YYEOF;
      yytoken = YYSYMBOL_YYEOF;
      YYDPRINTF ((stderr, "Now at end of input.\n"));
    }
  else if (yychar == YYerror)
    {
      /* The scanner already issued an error message, process directly
         to error recovery.  But do not keep the error token as
         lookahead, it is too special and may lead us to an endless
         loop in error recovery. */
      yychar = YYUNDEF;
      yytoken = YYSYMBOL_YYerror;
      yyerror_range[1] = yylloc;
      goto yyerrlab1;
    }
  else
    {
      yytoken = YYTRANSLATE (yychar);
      YY_SYMBOL_PRINT ("Next token is", yytoken, &yylval, &yylloc);
    }

  /* If the proper action on seeing token YYTOKEN is to reduce or to
     detect an error, take that action.  */
  yyn += yytoken;
  if (yyn < 0 || YYLAST < yyn || yycheck[yyn] != yytoken)
    goto yydefault;
  yyn = yytable[yyn];
  if (yyn <= 0)
    {
      if (yytable_value_is_error (yyn))
        goto yyerrlab;
      yyn = -yyn;
      goto yyreduce;
    }

  /* Count tokens shifted since error; after three, turn off error
     status.  */
  if (yyerrstatus)
    yyerrstatus--;

  /* Shift the lookahead token.  */
  YY_SYMBOL_PRINT ("Shifting", yytoken, &yylval, &yylloc);
  yystate = yyn;
  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  *++yyvsp = yylval;
  YY_IGNORE_MAYBE_UNINITIALIZED_END
  *++yylsp = yylloc;

  /* Discard the shifted token.  */
  yychar = YYEMPTY;
  goto yynewstate;


/*-----------------------------------------------------------.
| yydefault -- do the default action for the current state.  |
`-----------------------------------------------------------*/
yydefault:
  yyn = yydefact[yystate];
  if (yyn == 0)
    goto yyerrlab;
  goto yyreduce;


/*-----------------------------.
| yyreduce -- do a reduction.  |
`-----------------------------*/
yyreduce:
  /* yyn is the number of a rule to reduce with.  */
  yylen = yyr2[yyn];

  /* If YYLEN is nonzero, implement the default value of the action:
     '$$ = $1'.

     Otherwise, the following line sets YYVAL to garbage.
     This behavior is undocumented and Bison
     users should not rely upon it.  Assigning to YYVAL
     unconditionally makes the parser a bit smaller, and it avoids a
     GCC warning that YYVAL may be used uninitialized.  */
  yyval = yyvsp[1-yylen];

  /* Default location. */
  YYLLOC_DEFAULT (yyloc, (yylsp - yylen), yylen);
  yyerror_range[1] = yyloc;
  YY_REDUCE_PRINT (yyn);
  switch (yyn)
    {
  case 4: /* stmt_list: stmt_list ';' stmt  */
#line 280 "src/backend/parser/gram.y"
                                { sp_add_stmt(CTX, (yyvsp[0].node)); }
#line 3223 "src/backend/parser/generated/gram.tab.c"
    break;

  case 5: /* stmt_list: stmt  */
#line 282 "src/backend/parser/gram.y"
                                { sp_add_stmt(CTX, (yyvsp[0].node)); }
#line 3229 "src/backend/parser/generated/gram.tab.c"
    break;

  case 21: /* select_stmt: select_core opt_sort_clause opt_limit_clause  */
#line 309 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_select_sort_limit(CTX, (yyvsp[-2].node), (yyvsp[-1].list),
											(yyvsp[0].limit_clause).limit, (yyvsp[0].limit_clause).offset); }
#line 3236 "src/backend/parser/generated/gram.tab.c"
    break;

  case 23: /* select_core: '(' select_core ')' opt_sort_clause opt_limit_clause  */
#line 316 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_select_sort_limit(CTX, (yyvsp[-3].node), (yyvsp[-1].list),
											(yyvsp[0].limit_clause).limit, (yyvsp[0].limit_clause).offset); }
#line 3243 "src/backend/parser/generated/gram.tab.c"
    break;

  case 24: /* select_core: select_core UNION opt_all select_core  */
#line 319 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_UNION, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3249 "src/backend/parser/generated/gram.tab.c"
    break;

  case 25: /* select_core: select_core INTERSECT opt_all select_core  */
#line 321 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_INTERSECT, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3255 "src/backend/parser/generated/gram.tab.c"
    break;

  case 26: /* select_core: select_core EXCEPT opt_all select_core  */
#line 323 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_EXCEPT, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3261 "src/backend/parser/generated/gram.tab.c"
    break;

  case 27: /* simple_select: SELECT opt_distinct target_list opt_from_clause opt_where opt_group_clause opt_having  */
#line 329 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_select(CTX, (yyvsp[-5].ival), (yyvsp[-4].list), (yyvsp[-3].list), (yyvsp[-2].node), (yyvsp[-1].list), (yyvsp[0].node),
								 NULL, NULL, NULL); }
#line 3268 "src/backend/parser/generated/gram.tab.c"
    break;

  case 28: /* simple_select: VALUES values_list  */
#line 332 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_values_select(CTX, (yyvsp[0].list)); }
#line 3274 "src/backend/parser/generated/gram.tab.c"
    break;

  case 29: /* opt_distinct: DISTINCT  */
#line 336 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3280 "src/backend/parser/generated/gram.tab.c"
    break;

  case 30: /* opt_distinct: %empty  */
#line 337 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3286 "src/backend/parser/generated/gram.tab.c"
    break;

  case 31: /* opt_all: ALL  */
#line 341 "src/backend/parser/gram.y"
                                                                        { (yyval.ival) = 1; }
#line 3292 "src/backend/parser/generated/gram.tab.c"
    break;

  case 32: /* opt_all: DISTINCT  */
#line 342 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3298 "src/backend/parser/generated/gram.tab.c"
    break;

  case 33: /* opt_all: %empty  */
#line 343 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3304 "src/backend/parser/generated/gram.tab.c"
    break;

  case 34: /* target_list: target_el  */
#line 347 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3310 "src/backend/parser/generated/gram.tab.c"
    break;

  case 35: /* target_list: target_list ',' target_el  */
#line 348 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3316 "src/backend/parser/generated/gram.tab.c"
    break;

  case 36: /* target_el: a_expr opt_as_alias  */
#line 353 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_res_target(CTX, (yyvsp[0].str), (yyvsp[-1].node)); }
#line 3322 "src/backend/parser/generated/gram.tab.c"
    break;

  case 37: /* target_el: '*'  */
#line 355 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_res_target(CTX, NULL, sp_a_star(CTX)); }
#line 3328 "src/backend/parser/generated/gram.tab.c"
    break;

  case 38: /* opt_as_alias: AS ColId  */
#line 359 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 3334 "src/backend/parser/generated/gram.tab.c"
    break;

  case 39: /* opt_as_alias: ColId  */
#line 360 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 3340 "src/backend/parser/generated/gram.tab.c"
    break;

  case 40: /* opt_as_alias: %empty  */
#line 361 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 3346 "src/backend/parser/generated/gram.tab.c"
    break;

  case 41: /* opt_from_clause: FROM from_list  */
#line 365 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3352 "src/backend/parser/generated/gram.tab.c"
    break;

  case 42: /* opt_from_clause: %empty  */
#line 366 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3358 "src/backend/parser/generated/gram.tab.c"
    break;

  case 43: /* from_list: table_ref  */
#line 370 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3364 "src/backend/parser/generated/gram.tab.c"
    break;

  case 44: /* from_list: from_list ',' table_ref  */
#line 371 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3370 "src/backend/parser/generated/gram.tab.c"
    break;

  case 45: /* table_ref: relation_expr opt_alias_clause  */
#line 376 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_alias(CTX, (yyvsp[-1].node), (yyvsp[0].node)); }
#line 3376 "src/backend/parser/generated/gram.tab.c"
    break;

  case 47: /* table_ref: '(' joined_table ')' opt_alias_clause  */
#line 379 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_alias(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 3382 "src/backend/parser/generated/gram.tab.c"
    break;

  case 48: /* table_ref: '(' select_stmt ')' opt_alias_clause  */
#line 381 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_subselect(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 3388 "src/backend/parser/generated/gram.tab.c"
    break;

  case 49: /* joined_table: table_ref join_type JOIN table_ref opt_join_quals2  */
#line 386 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_join_expr(CTX, (yyvsp[-3].ival), (yyvsp[-4].node), (yyvsp[-1].node), (yyvsp[0].join_quals).quals,
									(yyvsp[0].join_quals).using_cols, NULL); }
#line 3395 "src/backend/parser/generated/gram.tab.c"
    break;

  case 50: /* joined_table: table_ref CROSS JOIN table_ref  */
#line 389 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_join_expr(CTX, SP_JOIN_CROSS, (yyvsp[-3].node), (yyvsp[0].node),
									NULL, NULL, NULL); }
#line 3402 "src/backend/parser/generated/gram.tab.c"
    break;

  case 51: /* joined_table: table_ref JOIN table_ref opt_join_quals2  */
#line 392 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_join_expr(CTX, SP_JOIN_INNER, (yyvsp[-3].node), (yyvsp[-1].node),
									(yyvsp[0].join_quals).quals, (yyvsp[0].join_quals).using_cols, NULL); }
#line 3409 "src/backend/parser/generated/gram.tab.c"
    break;

  case 52: /* join_type: INNER  */
#line 397 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_JOIN_INNER; }
#line 3415 "src/backend/parser/generated/gram.tab.c"
    break;

  case 53: /* join_type: LEFT opt_outer  */
#line 398 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = SP_JOIN_LEFT; }
#line 3421 "src/backend/parser/generated/gram.tab.c"
    break;

  case 54: /* join_type: RIGHT opt_outer  */
#line 399 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = SP_JOIN_RIGHT; }
#line 3427 "src/backend/parser/generated/gram.tab.c"
    break;

  case 55: /* join_type: FULL opt_outer  */
#line 400 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = SP_JOIN_FULL; }
#line 3433 "src/backend/parser/generated/gram.tab.c"
    break;

  case 58: /* opt_join_quals2: ON a_expr  */
#line 410 "src/backend/parser/gram.y"
                                { (yyval.join_quals).quals = (yyvsp[0].node); (yyval.join_quals).using_cols = NULL; }
#line 3439 "src/backend/parser/generated/gram.tab.c"
    break;

  case 59: /* opt_join_quals2: USING '(' column_list ')'  */
#line 412 "src/backend/parser/gram.y"
                                { (yyval.join_quals).quals = NULL; (yyval.join_quals).using_cols = (yyvsp[-1].strlist); }
#line 3445 "src/backend/parser/generated/gram.tab.c"
    break;

  case 60: /* opt_join_quals2: %empty  */
#line 414 "src/backend/parser/gram.y"
                                { (yyval.join_quals).quals = NULL; (yyval.join_quals).using_cols = NULL; }
#line 3451 "src/backend/parser/generated/gram.tab.c"
    break;

  case 62: /* relation_expr: ONLY '(' qualified_name ')'  */
#line 419 "src/backend/parser/gram.y"
                                                                { (yyval.node) = (yyvsp[-1].node); }
#line 3457 "src/backend/parser/generated/gram.tab.c"
    break;

  case 63: /* qualified_name: ColId  */
#line 424 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_var(CTX, NULL, (yyvsp[0].str), NULL); }
#line 3463 "src/backend/parser/generated/gram.tab.c"
    break;

  case 64: /* qualified_name: ColId '.' ColId  */
#line 426 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_var(CTX, (yyvsp[-2].str), (yyvsp[0].str), NULL); }
#line 3469 "src/backend/parser/generated/gram.tab.c"
    break;

  case 65: /* qualified_name: ColId '.' ColId '.' ColId  */
#line 428 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_var(CTX, (yyvsp[-2].str), (yyvsp[0].str), NULL); }
#line 3475 "src/backend/parser/generated/gram.tab.c"
    break;

  case 66: /* opt_alias_clause: AS ColId opt_col_aliases  */
#line 432 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_alias(CTX, (yyvsp[-1].str), (yyvsp[0].strlist)); }
#line 3481 "src/backend/parser/generated/gram.tab.c"
    break;

  case 67: /* opt_alias_clause: ColId opt_col_aliases  */
#line 433 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_alias(CTX, (yyvsp[-1].str), (yyvsp[0].strlist)); }
#line 3487 "src/backend/parser/generated/gram.tab.c"
    break;

  case 68: /* opt_alias_clause: %empty  */
#line 434 "src/backend/parser/gram.y"
                                                                        { (yyval.node) = NULL; }
#line 3493 "src/backend/parser/generated/gram.tab.c"
    break;

  case 69: /* opt_col_aliases: '(' column_list ')'  */
#line 438 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 3499 "src/backend/parser/generated/gram.tab.c"
    break;

  case 70: /* opt_col_aliases: %empty  */
#line 439 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 3505 "src/backend/parser/generated/gram.tab.c"
    break;

  case 71: /* opt_where: WHERE a_expr  */
#line 443 "src/backend/parser/gram.y"
                                                        { (yyval.node) = (yyvsp[0].node); }
#line 3511 "src/backend/parser/generated/gram.tab.c"
    break;

  case 72: /* opt_where: %empty  */
#line 444 "src/backend/parser/gram.y"
                                                                { (yyval.node) = NULL; }
#line 3517 "src/backend/parser/generated/gram.tab.c"
    break;

  case 73: /* opt_group_clause: GROUP BY expr_list  */
#line 448 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3523 "src/backend/parser/generated/gram.tab.c"
    break;

  case 74: /* opt_group_clause: %empty  */
#line 449 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3529 "src/backend/parser/generated/gram.tab.c"
    break;

  case 75: /* opt_having: HAVING a_expr  */
#line 453 "src/backend/parser/gram.y"
                                                        { (yyval.node) = (yyvsp[0].node); }
#line 3535 "src/backend/parser/generated/gram.tab.c"
    break;

  case 76: /* opt_having: %empty  */
#line 454 "src/backend/parser/gram.y"
                                                                { (yyval.node) = NULL; }
#line 3541 "src/backend/parser/generated/gram.tab.c"
    break;

  case 77: /* opt_sort_clause: ORDER BY sort_list  */
#line 458 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3547 "src/backend/parser/generated/gram.tab.c"
    break;

  case 78: /* opt_sort_clause: %empty  */
#line 459 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3553 "src/backend/parser/generated/gram.tab.c"
    break;

  case 79: /* sort_list: sort_by  */
#line 463 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3559 "src/backend/parser/generated/gram.tab.c"
    break;

  case 80: /* sort_list: sort_list ',' sort_by  */
#line 464 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3565 "src/backend/parser/generated/gram.tab.c"
    break;

  case 81: /* sort_by: a_expr opt_sort_dir  */
#line 469 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sort_by(CTX, (yyvsp[-1].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 3571 "src/backend/parser/generated/gram.tab.c"
    break;

  case 82: /* opt_sort_dir: opt_asc_desc opt_nulls_order  */
#line 474 "src/backend/parser/gram.y"
                                { (yyval.sort_dir).dir = (yyvsp[-1].ival); (yyval.sort_dir).nulls = (yyvsp[0].ival); }
#line 3577 "src/backend/parser/generated/gram.tab.c"
    break;

  case 83: /* opt_asc_desc: ASC  */
#line 478 "src/backend/parser/gram.y"
                                                                        { (yyval.ival) = SP_SORT_ASC; }
#line 3583 "src/backend/parser/generated/gram.tab.c"
    break;

  case 84: /* opt_asc_desc: DESC  */
#line 479 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_SORT_DESC; }
#line 3589 "src/backend/parser/generated/gram.tab.c"
    break;

  case 85: /* opt_asc_desc: %empty  */
#line 480 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_SORT_DEFAULT; }
#line 3595 "src/backend/parser/generated/gram.tab.c"
    break;

  case 86: /* opt_nulls_order: NULLS FIRST  */
#line 484 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_NULLS_FIRST; }
#line 3601 "src/backend/parser/generated/gram.tab.c"
    break;

  case 87: /* opt_nulls_order: NULLS LAST  */
#line 485 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_NULLS_LAST; }
#line 3607 "src/backend/parser/generated/gram.tab.c"
    break;

  case 88: /* opt_nulls_order: %empty  */
#line 486 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_NULLS_DEFAULT; }
#line 3613 "src/backend/parser/generated/gram.tab.c"
    break;

  case 89: /* opt_limit_clause: LIMIT a_expr  */
#line 491 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[0].node); (yyval.limit_clause).offset = NULL; }
#line 3619 "src/backend/parser/generated/gram.tab.c"
    break;

  case 90: /* opt_limit_clause: LIMIT ALL  */
#line 493 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = NULL; }
#line 3625 "src/backend/parser/generated/gram.tab.c"
    break;

  case 91: /* opt_limit_clause: OFFSET a_expr  */
#line 495 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = (yyvsp[0].node); }
#line 3631 "src/backend/parser/generated/gram.tab.c"
    break;

  case 92: /* opt_limit_clause: LIMIT a_expr OFFSET a_expr  */
#line 497 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[-2].node); (yyval.limit_clause).offset = (yyvsp[0].node); }
#line 3637 "src/backend/parser/generated/gram.tab.c"
    break;

  case 93: /* opt_limit_clause: OFFSET a_expr LIMIT a_expr  */
#line 499 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[0].node); (yyval.limit_clause).offset = (yyvsp[-2].node); }
#line 3643 "src/backend/parser/generated/gram.tab.c"
    break;

  case 94: /* opt_limit_clause: %empty  */
#line 501 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = NULL; }
#line 3649 "src/backend/parser/generated/gram.tab.c"
    break;

  case 95: /* insert_stmt: INSERT INTO relation_expr opt_insert_cols insert_rest opt_returning  */
#line 511 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_insert(CTX, (yyvsp[-3].node), (yyvsp[-2].strlist), (yyvsp[-1].insert_rest).select_stmt,
								 (yyvsp[-1].insert_rest).values, (yyvsp[0].list)); }
#line 3656 "src/backend/parser/generated/gram.tab.c"
    break;

  case 96: /* opt_insert_cols: '(' column_list ')'  */
#line 516 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 3662 "src/backend/parser/generated/gram.tab.c"
    break;

  case 97: /* opt_insert_cols: %empty  */
#line 517 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 3668 "src/backend/parser/generated/gram.tab.c"
    break;

  case 98: /* insert_rest: select_stmt  */
#line 522 "src/backend/parser/gram.y"
                                { (yyval.insert_rest).select_stmt = (yyvsp[0].node); (yyval.insert_rest).values = NULL; }
#line 3674 "src/backend/parser/generated/gram.tab.c"
    break;

  case 99: /* insert_rest: DEFAULT VALUES  */
#line 524 "src/backend/parser/gram.y"
                                { (yyval.insert_rest).select_stmt = NULL;
				  (yyval.insert_rest).values = L1(sp_values_row(CTX, NULL)); }
#line 3681 "src/backend/parser/generated/gram.tab.c"
    break;

  case 100: /* values_list: '(' expr_list ')'  */
#line 530 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_values_row(CTX, (yyvsp[-1].list))); }
#line 3687 "src/backend/parser/generated/gram.tab.c"
    break;

  case 101: /* values_list: values_list ',' '(' expr_list ')'  */
#line 532 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_values_row(CTX, (yyvsp[-1].list))); }
#line 3693 "src/backend/parser/generated/gram.tab.c"
    break;

  case 102: /* values_list: '(' ')'  */
#line 534 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_values_row(CTX, NULL)); }
#line 3699 "src/backend/parser/generated/gram.tab.c"
    break;

  case 103: /* opt_returning: RETURNING target_list  */
#line 538 "src/backend/parser/gram.y"
                                                { (yyval.list) = (yyvsp[0].list); }
#line 3705 "src/backend/parser/generated/gram.tab.c"
    break;

  case 104: /* opt_returning: %empty  */
#line 539 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3711 "src/backend/parser/generated/gram.tab.c"
    break;

  case 105: /* update_stmt: UPDATE relation_expr opt_alias_clause SET set_list opt_from_clause opt_where opt_returning  */
#line 545 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_update(CTX, sp_set_alias(CTX, (yyvsp[-6].node), (yyvsp[-5].node)), (yyvsp[-3].list), (yyvsp[-2].list), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3717 "src/backend/parser/generated/gram.tab.c"
    break;

  case 106: /* set_list: ColId '=' a_expr  */
#line 550 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_res_target(CTX, (yyvsp[-2].str), (yyvsp[0].node))); }
#line 3723 "src/backend/parser/generated/gram.tab.c"
    break;

  case 107: /* set_list: set_list ',' ColId '=' a_expr  */
#line 552 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_res_target(CTX, (yyvsp[-2].str), (yyvsp[0].node))); }
#line 3729 "src/backend/parser/generated/gram.tab.c"
    break;

  case 108: /* delete_stmt: DELETE FROM relation_expr opt_alias_clause opt_using_clause opt_where opt_returning  */
#line 558 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_delete(CTX, sp_set_alias(CTX, (yyvsp[-4].node), (yyvsp[-3].node)), (yyvsp[-2].list), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3735 "src/backend/parser/generated/gram.tab.c"
    break;

  case 109: /* opt_using_clause: USING from_list  */
#line 562 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3741 "src/backend/parser/generated/gram.tab.c"
    break;

  case 110: /* opt_using_clause: %empty  */
#line 563 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3747 "src/backend/parser/generated/gram.tab.c"
    break;

  case 111: /* create_table_stmt: CREATE opt_temp TABLE opt_if_not_exists qualified_name '(' table_elt_list ')' opt_with_options  */
#line 573 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_table(CTX, (yyvsp[-4].node), (yyvsp[-2].list), (yyvsp[-5].ival), (yyvsp[-7].ival), 0, (yyvsp[0].list)); }
#line 3753 "src/backend/parser/generated/gram.tab.c"
    break;

  case 112: /* create_table_stmt: CREATE UNLOGGED TABLE opt_if_not_exists qualified_name '(' table_elt_list ')' opt_with_options  */
#line 576 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_table(CTX, (yyvsp[-4].node), (yyvsp[-2].list), (yyvsp[-5].ival), 0, 1, (yyvsp[0].list)); }
#line 3759 "src/backend/parser/generated/gram.tab.c"
    break;

  case 113: /* opt_temp: TEMP  */
#line 580 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3765 "src/backend/parser/generated/gram.tab.c"
    break;

  case 114: /* opt_temp: TEMPORARY  */
#line 581 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3771 "src/backend/parser/generated/gram.tab.c"
    break;

  case 115: /* opt_temp: %empty  */
#line 582 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3777 "src/backend/parser/generated/gram.tab.c"
    break;

  case 116: /* opt_if_not_exists: IF NOT EXISTS  */
#line 586 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 1; }
#line 3783 "src/backend/parser/generated/gram.tab.c"
    break;

  case 117: /* opt_if_not_exists: %empty  */
#line 587 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3789 "src/backend/parser/generated/gram.tab.c"
    break;

  case 118: /* opt_if_exists: IF EXISTS  */
#line 591 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3795 "src/backend/parser/generated/gram.tab.c"
    break;

  case 119: /* opt_if_exists: %empty  */
#line 592 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3801 "src/backend/parser/generated/gram.tab.c"
    break;

  case 120: /* opt_with_options: WITH '(' def_list ')'  */
#line 596 "src/backend/parser/gram.y"
                                                { (yyval.list) = (yyvsp[-1].list); }
#line 3807 "src/backend/parser/generated/gram.tab.c"
    break;

  case 121: /* opt_with_options: WITHOUT OIDS  */
#line 597 "src/backend/parser/gram.y"
                                        { (yyval.list) = NULL; }
#line 3813 "src/backend/parser/generated/gram.tab.c"
    break;

  case 122: /* opt_with_options: %empty  */
#line 598 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3819 "src/backend/parser/generated/gram.tab.c"
    break;

  case 123: /* table_elt_list: table_elt  */
#line 602 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 3825 "src/backend/parser/generated/gram.tab.c"
    break;

  case 124: /* table_elt_list: table_elt_list ',' table_elt  */
#line 603 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3831 "src/backend/parser/generated/gram.tab.c"
    break;

  case 127: /* column_def: ColId typename col_constraint_list  */
#line 613 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_def(CTX, (yyvsp[-2].str), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3837 "src/backend/parser/generated/gram.tab.c"
    break;

  case 128: /* col_constraint_list: col_constraint_list col_constraint  */
#line 618 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 3843 "src/backend/parser/generated/gram.tab.c"
    break;

  case 129: /* col_constraint_list: %empty  */
#line 619 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3849 "src/backend/parser/generated/gram.tab.c"
    break;

  case 130: /* col_constraint: opt_constraint_name NOT NULL_P  */
#line 624 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_NOT_NULL, (yyvsp[-2].str),
									 NULL, NULL); }
#line 3856 "src/backend/parser/generated/gram.tab.c"
    break;

  case 131: /* col_constraint: opt_constraint_name NULL_P  */
#line 627 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_NULL, (yyvsp[-1].str), NULL, NULL); }
#line 3862 "src/backend/parser/generated/gram.tab.c"
    break;

  case 132: /* col_constraint: opt_constraint_name PRIMARY KEY  */
#line 629 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-2].str),
									 NULL, NULL); }
#line 3869 "src/backend/parser/generated/gram.tab.c"
    break;

  case 133: /* col_constraint: opt_constraint_name UNIQUE  */
#line 632 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-1].str),
									 NULL, NULL); }
#line 3876 "src/backend/parser/generated/gram.tab.c"
    break;

  case 134: /* col_constraint: opt_constraint_name DEFAULT b_expr  */
#line 635 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_DEFAULT, (yyvsp[-2].str),
									 NULL, (yyvsp[0].node)); }
#line 3883 "src/backend/parser/generated/gram.tab.c"
    break;

  case 135: /* col_constraint: opt_constraint_name CHECK '(' a_expr ')'  */
#line 638 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_CHECK, (yyvsp[-4].str), NULL, (yyvsp[-1].node)); }
#line 3889 "src/backend/parser/generated/gram.tab.c"
    break;

  case 136: /* table_constraint: opt_constraint_name PRIMARY KEY '(' column_list ')'  */
#line 643 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-5].str),
									 (yyvsp[-1].strlist), NULL); }
#line 3896 "src/backend/parser/generated/gram.tab.c"
    break;

  case 137: /* table_constraint: opt_constraint_name UNIQUE '(' column_list ')'  */
#line 646 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-4].str), (yyvsp[-1].strlist), NULL); }
#line 3902 "src/backend/parser/generated/gram.tab.c"
    break;

  case 138: /* table_constraint: opt_constraint_name CHECK '(' a_expr ')'  */
#line 648 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_CHECK, (yyvsp[-4].str), NULL, (yyvsp[-1].node)); }
#line 3908 "src/backend/parser/generated/gram.tab.c"
    break;

  case 139: /* opt_constraint_name: CONSTRAINT ColId  */
#line 652 "src/backend/parser/gram.y"
                                                        { (yyval.str) = (yyvsp[0].str); }
#line 3914 "src/backend/parser/generated/gram.tab.c"
    break;

  case 140: /* opt_constraint_name: %empty  */
#line 653 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 3920 "src/backend/parser/generated/gram.tab.c"
    break;

  case 141: /* create_index_stmt: CREATE opt_unique INDEX opt_if_not_exists opt_index_name ON relation_expr opt_index_method '(' index_params ')' opt_where  */
#line 660 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_index(CTX, (yyvsp[-7].str), (yyvsp[-5].node), (yyvsp[-2].list), (yyvsp[-10].ival), (yyvsp[-8].ival), (yyvsp[0].node)); }
#line 3926 "src/backend/parser/generated/gram.tab.c"
    break;

  case 142: /* opt_unique: UNIQUE  */
#line 664 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3932 "src/backend/parser/generated/gram.tab.c"
    break;

  case 143: /* opt_unique: %empty  */
#line 665 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3938 "src/backend/parser/generated/gram.tab.c"
    break;

  case 144: /* opt_index_name: ColId  */
#line 669 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 3944 "src/backend/parser/generated/gram.tab.c"
    break;

  case 145: /* opt_index_name: %empty  */
#line 670 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 3950 "src/backend/parser/generated/gram.tab.c"
    break;

  case 146: /* opt_index_method: USING ColId  */
#line 674 "src/backend/parser/gram.y"
                                                                { (void) (yyvsp[0].str); }
#line 3956 "src/backend/parser/generated/gram.tab.c"
    break;

  case 148: /* index_params: index_elem  */
#line 679 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 3962 "src/backend/parser/generated/gram.tab.c"
    break;

  case 149: /* index_params: index_params ',' index_elem  */
#line 680 "src/backend/parser/gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3968 "src/backend/parser/generated/gram.tab.c"
    break;

  case 150: /* index_elem: ColId opt_sort_dir  */
#line 685 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_index_elem(CTX, (yyvsp[-1].str), NULL, (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 3974 "src/backend/parser/generated/gram.tab.c"
    break;

  case 151: /* index_elem: '(' a_expr ')' opt_sort_dir  */
#line 687 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_index_elem(CTX, NULL, (yyvsp[-2].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 3980 "src/backend/parser/generated/gram.tab.c"
    break;

  case 152: /* index_elem: func_expr opt_sort_dir  */
#line 689 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_index_elem(CTX, NULL, (yyvsp[-1].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 3986 "src/backend/parser/generated/gram.tab.c"
    break;

  case 153: /* drop_stmt: DROP TABLE opt_if_exists qualified_name_list opt_cascade_restrict  */
#line 695 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_drop(CTX, (yyvsp[-1].list), (yyvsp[-2].ival), SP_DROP_TABLE); }
#line 3992 "src/backend/parser/generated/gram.tab.c"
    break;

  case 154: /* drop_stmt: DROP INDEX opt_if_exists qualified_name_list opt_cascade_restrict  */
#line 698 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_drop(CTX, (yyvsp[-1].list), (yyvsp[-2].ival), SP_DROP_INDEX); }
#line 3998 "src/backend/parser/generated/gram.tab.c"
    break;

  case 155: /* drop_stmt: DROP DATABASE opt_if_exists ColId  */
#line 700 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_drop(CTX,
							   L1(sp_range_var(CTX, NULL, (yyvsp[0].str), NULL)),
							   (yyvsp[-1].ival), SP_DROP_DATABASE); }
#line 4006 "src/backend/parser/generated/gram.tab.c"
    break;

  case 156: /* qualified_name_list: qualified_name  */
#line 706 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4012 "src/backend/parser/generated/gram.tab.c"
    break;

  case 157: /* qualified_name_list: qualified_name_list ',' qualified_name  */
#line 708 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4018 "src/backend/parser/generated/gram.tab.c"
    break;

  case 161: /* alter_table_stmt: ALTER TABLE opt_if_exists qualified_name alter_cmd_list  */
#line 719 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_table(CTX, (yyvsp[-1].node), (yyvsp[0].list)); (void) (yyvsp[-2].ival); }
#line 4024 "src/backend/parser/generated/gram.tab.c"
    break;

  case 162: /* alter_cmd_list: alter_cmd  */
#line 723 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4030 "src/backend/parser/generated/gram.tab.c"
    break;

  case 163: /* alter_cmd_list: alter_cmd_list ',' alter_cmd  */
#line 724 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4036 "src/backend/parser/generated/gram.tab.c"
    break;

  case 164: /* alter_cmd: ADD opt_constraint_name PRIMARY KEY '(' column_list ')'  */
#line 729 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_PRIMARY_KEY,
						sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-5].str),
									  (yyvsp[-1].strlist), NULL), NULL, 0); }
#line 4044 "src/backend/parser/generated/gram.tab.c"
    break;

  case 165: /* alter_cmd: ADD opt_constraint_name UNIQUE '(' column_list ')'  */
#line 733 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_UNIQUE,
						sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-4].str),
									  (yyvsp[-1].strlist), NULL), NULL, 0); }
#line 4052 "src/backend/parser/generated/gram.tab.c"
    break;

  case 166: /* alter_cmd: ADD opt_column column_def  */
#line 737 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_COLUMN, (yyvsp[0].node), NULL, 0); }
#line 4058 "src/backend/parser/generated/gram.tab.c"
    break;

  case 167: /* alter_cmd: DROP opt_column opt_if_exists ColId opt_cascade_restrict  */
#line 739 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_DROP_COLUMN, NULL, (yyvsp[-1].str), (yyvsp[-2].ival)); }
#line 4064 "src/backend/parser/generated/gram.tab.c"
    break;

  case 170: /* createdb_stmt: CREATE DATABASE ColId opt_createdb_options  */
#line 749 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_database(CTX, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4070 "src/backend/parser/generated/gram.tab.c"
    break;

  case 171: /* opt_createdb_options: WITH createdb_opt_list  */
#line 753 "src/backend/parser/gram.y"
                                                { (yyval.list) = (yyvsp[0].list); }
#line 4076 "src/backend/parser/generated/gram.tab.c"
    break;

  case 173: /* opt_createdb_options: %empty  */
#line 755 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 4082 "src/backend/parser/generated/gram.tab.c"
    break;

  case 174: /* def_list: def_elem  */
#line 759 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4088 "src/backend/parser/generated/gram.tab.c"
    break;

  case 175: /* def_list: def_list ',' def_elem  */
#line 760 "src/backend/parser/gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4094 "src/backend/parser/generated/gram.tab.c"
    break;

  case 176: /* createdb_opt_list: createdb_elem  */
#line 764 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4100 "src/backend/parser/generated/gram.tab.c"
    break;

  case 177: /* createdb_opt_list: createdb_opt_list createdb_elem  */
#line 765 "src/backend/parser/gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 4106 "src/backend/parser/generated/gram.tab.c"
    break;

  case 178: /* createdb_elem: ColId opt_equals def_value  */
#line 770 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[-2].str), (yyvsp[0].node)); }
#line 4112 "src/backend/parser/generated/gram.tab.c"
    break;

  case 179: /* def_elem: def_name opt_equals def_value  */
#line 775 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[-2].str), (yyvsp[0].node)); }
#line 4118 "src/backend/parser/generated/gram.tab.c"
    break;

  case 180: /* def_elem: def_name  */
#line 777 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[0].str), NULL); }
#line 4124 "src/backend/parser/generated/gram.tab.c"
    break;

  case 182: /* def_name: ANALYZE  */
#line 782 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "analyze"; }
#line 4130 "src/backend/parser/generated/gram.tab.c"
    break;

  case 183: /* def_name: ANALYSE  */
#line 783 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "analyze"; }
#line 4136 "src/backend/parser/generated/gram.tab.c"
    break;

  case 184: /* def_name: FULL  */
#line 784 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "full"; }
#line 4142 "src/backend/parser/generated/gram.tab.c"
    break;

  case 187: /* def_value: SCONST  */
#line 793 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4148 "src/backend/parser/generated/gram.tab.c"
    break;

  case 188: /* def_value: signed_iconst  */
#line 794 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 4154 "src/backend/parser/generated/gram.tab.c"
    break;

  case 189: /* def_value: ColId  */
#line 795 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4160 "src/backend/parser/generated/gram.tab.c"
    break;

  case 190: /* def_value: TRUE_P  */
#line 796 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4166 "src/backend/parser/generated/gram.tab.c"
    break;

  case 191: /* def_value: FALSE_P  */
#line 797 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 4172 "src/backend/parser/generated/gram.tab.c"
    break;

  case 192: /* def_value: ON  */
#line 798 "src/backend/parser/gram.y"
                                                                        { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4178 "src/backend/parser/generated/gram.tab.c"
    break;

  case 193: /* signed_iconst: ICONST  */
#line 802 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4184 "src/backend/parser/generated/gram.tab.c"
    break;

  case 194: /* signed_iconst: '+' ICONST  */
#line 803 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4190 "src/backend/parser/generated/gram.tab.c"
    break;

  case 195: /* signed_iconst: '-' ICONST  */
#line 804 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = -(yyvsp[0].ival); }
#line 4196 "src/backend/parser/generated/gram.tab.c"
    break;

  case 196: /* transaction_stmt: BEGIN_P opt_work opt_transaction_modes  */
#line 813 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_BEGIN, (yyvsp[0].str)); }
#line 4202 "src/backend/parser/generated/gram.tab.c"
    break;

  case 197: /* transaction_stmt: START TRANSACTION opt_transaction_modes  */
#line 815 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_BEGIN, (yyvsp[0].str)); }
#line 4208 "src/backend/parser/generated/gram.tab.c"
    break;

  case 198: /* transaction_stmt: COMMIT opt_work  */
#line 817 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
#line 4214 "src/backend/parser/generated/gram.tab.c"
    break;

  case 199: /* transaction_stmt: END opt_work  */
#line 819 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
#line 4220 "src/backend/parser/generated/gram.tab.c"
    break;

  case 200: /* transaction_stmt: ROLLBACK opt_work  */
#line 821 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_ROLLBACK, NULL); }
#line 4226 "src/backend/parser/generated/gram.tab.c"
    break;

  case 204: /* opt_transaction_modes: transaction_mode_list  */
#line 831 "src/backend/parser/gram.y"
                                                { (yyval.str) = (yyvsp[0].str); }
#line 4232 "src/backend/parser/generated/gram.tab.c"
    break;

  case 205: /* opt_transaction_modes: %empty  */
#line 832 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4238 "src/backend/parser/generated/gram.tab.c"
    break;

  case 206: /* transaction_mode_list: transaction_mode  */
#line 836 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4244 "src/backend/parser/generated/gram.tab.c"
    break;

  case 207: /* transaction_mode_list: transaction_mode_list ',' transaction_mode  */
#line 838 "src/backend/parser/gram.y"
                                { (yyval.str) = (yyvsp[-2].str) ? (yyvsp[-2].str) : (yyvsp[0].str); }
#line 4250 "src/backend/parser/generated/gram.tab.c"
    break;

  case 208: /* transaction_mode: ISOLATION LEVEL iso_level  */
#line 842 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4256 "src/backend/parser/generated/gram.tab.c"
    break;

  case 209: /* transaction_mode: READ ONLY  */
#line 843 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4262 "src/backend/parser/generated/gram.tab.c"
    break;

  case 210: /* transaction_mode: READ WRITE  */
#line 844 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4268 "src/backend/parser/generated/gram.tab.c"
    break;

  case 211: /* transaction_mode: DEFERRABLE  */
#line 845 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4274 "src/backend/parser/generated/gram.tab.c"
    break;

  case 212: /* transaction_mode: NOT DEFERRABLE  */
#line 846 "src/backend/parser/gram.y"
                                                                        { (yyval.str) = NULL; }
#line 4280 "src/backend/parser/generated/gram.tab.c"
    break;

  case 213: /* iso_level: READ COMMITTED  */
#line 850 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "read committed"; }
#line 4286 "src/backend/parser/generated/gram.tab.c"
    break;

  case 214: /* iso_level: READ UNCOMMITTED  */
#line 851 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "read uncommitted"; }
#line 4292 "src/backend/parser/generated/gram.tab.c"
    break;

  case 215: /* iso_level: REPEATABLE READ  */
#line 852 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "repeatable read"; }
#line 4298 "src/backend/parser/generated/gram.tab.c"
    break;

  case 216: /* iso_level: SERIALIZABLE  */
#line 853 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "serializable"; }
#line 4304 "src/backend/parser/generated/gram.tab.c"
    break;

  case 217: /* copy_stmt: COPY relation_expr opt_col_list FROM copy_source opt_copy_options  */
#line 859 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_copy(CTX, (yyvsp[-4].node), (yyvsp[-3].strlist), 1, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4310 "src/backend/parser/generated/gram.tab.c"
    break;

  case 218: /* copy_stmt: COPY relation_expr opt_col_list TO copy_dest opt_copy_options  */
#line 862 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_copy(CTX, (yyvsp[-4].node), (yyvsp[-3].strlist), 0, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4316 "src/backend/parser/generated/gram.tab.c"
    break;

  case 219: /* opt_col_list: '(' column_list ')'  */
#line 866 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 4322 "src/backend/parser/generated/gram.tab.c"
    break;

  case 220: /* opt_col_list: %empty  */
#line 867 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 4328 "src/backend/parser/generated/gram.tab.c"
    break;

  case 221: /* copy_source: STDIN  */
#line 871 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4334 "src/backend/parser/generated/gram.tab.c"
    break;

  case 222: /* copy_source: SCONST  */
#line 872 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4340 "src/backend/parser/generated/gram.tab.c"
    break;

  case 223: /* copy_dest: STDOUT  */
#line 876 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4346 "src/backend/parser/generated/gram.tab.c"
    break;

  case 224: /* copy_dest: SCONST  */
#line 877 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4352 "src/backend/parser/generated/gram.tab.c"
    break;

  case 225: /* opt_copy_options: WITH '(' def_list ')'  */
#line 881 "src/backend/parser/gram.y"
                                                                { (yyval.list) = (yyvsp[-1].list); }
#line 4358 "src/backend/parser/generated/gram.tab.c"
    break;

  case 226: /* opt_copy_options: copy_opt_list_legacy  */
#line 882 "src/backend/parser/gram.y"
                                                                { (yyval.list) = (yyvsp[0].list); }
#line 4364 "src/backend/parser/generated/gram.tab.c"
    break;

  case 227: /* opt_copy_options: %empty  */
#line 883 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = NULL; }
#line 4370 "src/backend/parser/generated/gram.tab.c"
    break;

  case 228: /* copy_opt_list_legacy: copy_opt_legacy  */
#line 888 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4376 "src/backend/parser/generated/gram.tab.c"
    break;

  case 229: /* copy_opt_list_legacy: copy_opt_list_legacy copy_opt_legacy  */
#line 890 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 4382 "src/backend/parser/generated/gram.tab.c"
    break;

  case 230: /* copy_opt_legacy: FREEZE  */
#line 894 "src/backend/parser/gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "freeze",
								sp_bool_const(CTX, 1)); }
#line 4389 "src/backend/parser/generated/gram.tab.c"
    break;

  case 231: /* copy_opt_legacy: CSV  */
#line 896 "src/backend/parser/gram.y"
                                                { (yyval.node) = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "csv")); }
#line 4396 "src/backend/parser/generated/gram.tab.c"
    break;

  case 232: /* copy_opt_legacy: BINARY  */
#line 898 "src/backend/parser/gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "binary")); }
#line 4403 "src/backend/parser/generated/gram.tab.c"
    break;

  case 233: /* copy_opt_legacy: HEADER  */
#line 900 "src/backend/parser/gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "header",
								sp_bool_const(CTX, 1)); }
#line 4410 "src/backend/parser/generated/gram.tab.c"
    break;

  case 234: /* copy_opt_legacy: DELIMITER SCONST  */
#line 903 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "delimiter",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4417 "src/backend/parser/generated/gram.tab.c"
    break;

  case 235: /* copy_opt_legacy: QUOTE SCONST  */
#line 906 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "quote",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4424 "src/backend/parser/generated/gram.tab.c"
    break;

  case 236: /* copy_opt_legacy: ESCAPE SCONST  */
#line 909 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "escape",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4431 "src/backend/parser/generated/gram.tab.c"
    break;

  case 237: /* copy_opt_legacy: NULL_P SCONST  */
#line 912 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "null",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4438 "src/backend/parser/generated/gram.tab.c"
    break;

  case 238: /* copy_opt_legacy: FORCE QUOTE column_list  */
#line 915 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "force_quote", NULL); }
#line 4444 "src/backend/parser/generated/gram.tab.c"
    break;

  case 239: /* vacuum_stmt: VACUUM '(' def_list ')' opt_qualified_name_list  */
#line 920 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum_opts(CTX, (yyvsp[-2].list), (yyvsp[0].list)); }
#line 4450 "src/backend/parser/generated/gram.tab.c"
    break;

  case 240: /* vacuum_stmt: VACUUM opt_analyze_kw opt_qualified_name_list  */
#line 922 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 1, (yyvsp[-1].ival), (yyvsp[0].list)); }
#line 4456 "src/backend/parser/generated/gram.tab.c"
    break;

  case 241: /* vacuum_stmt: ANALYZE opt_qualified_name_list  */
#line 924 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 0, 1, (yyvsp[0].list)); }
#line 4462 "src/backend/parser/generated/gram.tab.c"
    break;

  case 242: /* vacuum_stmt: ANALYSE opt_qualified_name_list  */
#line 926 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 0, 1, (yyvsp[0].list)); }
#line 4468 "src/backend/parser/generated/gram.tab.c"
    break;

  case 243: /* opt_analyze_kw: ANALYZE  */
#line 930 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 4474 "src/backend/parser/generated/gram.tab.c"
    break;

  case 244: /* opt_analyze_kw: ANALYSE  */
#line 931 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 4480 "src/backend/parser/generated/gram.tab.c"
    break;

  case 245: /* opt_analyze_kw: VERBOSE opt_analyze_kw  */
#line 932 "src/backend/parser/gram.y"
                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4486 "src/backend/parser/generated/gram.tab.c"
    break;

  case 246: /* opt_analyze_kw: FULL opt_analyze_kw  */
#line 933 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = (yyvsp[0].ival); }
#line 4492 "src/backend/parser/generated/gram.tab.c"
    break;

  case 247: /* opt_analyze_kw: %empty  */
#line 934 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 4498 "src/backend/parser/generated/gram.tab.c"
    break;

  case 249: /* opt_qualified_name_list: %empty  */
#line 939 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 4504 "src/backend/parser/generated/gram.tab.c"
    break;

  case 250: /* truncate_stmt: TRUNCATE opt_table_kw qualified_name_list opt_restart_identity opt_cascade_restrict  */
#line 945 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_truncate(CTX, (yyvsp[-2].list), (yyvsp[-1].ival), 0); }
#line 4510 "src/backend/parser/generated/gram.tab.c"
    break;

  case 254: /* opt_restart_identity: RESTART IDENTITY  */
#line 955 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 1; }
#line 4516 "src/backend/parser/generated/gram.tab.c"
    break;

  case 255: /* opt_restart_identity: CONTINUE IDENTITY  */
#line 956 "src/backend/parser/gram.y"
                                                { (yyval.ival) = 0; }
#line 4522 "src/backend/parser/generated/gram.tab.c"
    break;

  case 256: /* opt_restart_identity: %empty  */
#line 957 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 4528 "src/backend/parser/generated/gram.tab.c"
    break;

  case 257: /* variable_stmt: SET var_name opt_set_to var_value_list  */
#line 962 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4534 "src/backend/parser/generated/gram.tab.c"
    break;

  case 258: /* variable_stmt: SET LOCAL var_name opt_set_to var_value_list  */
#line 964 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET_LOCAL, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4540 "src/backend/parser/generated/gram.tab.c"
    break;

  case 259: /* variable_stmt: SET SESSION var_name opt_set_to var_value_list  */
#line 966 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4546 "src/backend/parser/generated/gram.tab.c"
    break;

  case 260: /* variable_stmt: SET TIME ZONE var_value  */
#line 968 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, "timezone",
									   L1((yyvsp[0].node))); }
#line 4553 "src/backend/parser/generated/gram.tab.c"
    break;

  case 261: /* variable_stmt: RESET var_name  */
#line 971 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET, (yyvsp[0].str), NULL); }
#line 4559 "src/backend/parser/generated/gram.tab.c"
    break;

  case 262: /* variable_stmt: RESET ALL  */
#line 973 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL, NULL, NULL); }
#line 4565 "src/backend/parser/generated/gram.tab.c"
    break;

  case 263: /* variable_stmt: SHOW var_name  */
#line 975 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_show(CTX, (yyvsp[0].str)); }
#line 4571 "src/backend/parser/generated/gram.tab.c"
    break;

  case 264: /* variable_stmt: SHOW ALL  */
#line 977 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_show(CTX, "all"); }
#line 4577 "src/backend/parser/generated/gram.tab.c"
    break;

  case 265: /* variable_stmt: DISCARD ALL  */
#line 979 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard", NULL); }
#line 4584 "src/backend/parser/generated/gram.tab.c"
    break;

  case 266: /* variable_stmt: DISCARD PLANS  */
#line 982 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_plans", NULL); }
#line 4591 "src/backend/parser/generated/gram.tab.c"
    break;

  case 267: /* variable_stmt: DISCARD SEQUENCES  */
#line 985 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_sequences", NULL); }
#line 4598 "src/backend/parser/generated/gram.tab.c"
    break;

  case 268: /* variable_stmt: DISCARD TEMP  */
#line 988 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_temp", NULL); }
#line 4605 "src/backend/parser/generated/gram.tab.c"
    break;

  case 272: /* var_name: ColId  */
#line 999 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4611 "src/backend/parser/generated/gram.tab.c"
    break;

  case 273: /* var_name: ColId '.' ColId  */
#line 1001 "src/backend/parser/gram.y"
                                {
					/* custom variable class: keep "class.name" */
					char *buf = sp_arena_strdup(CTX, (yyvsp[-2].str),
												strlen((yyvsp[-2].str)) + strlen((yyvsp[0].str)) + 1);
					strcpy(buf, (yyvsp[-2].str));
					strcat(buf, ".");
					strcat(buf, (yyvsp[0].str));
					(yyval.str) = buf;
				}
#line 4625 "src/backend/parser/generated/gram.tab.c"
    break;

  case 274: /* var_value_list: var_value  */
#line 1013 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4631 "src/backend/parser/generated/gram.tab.c"
    break;

  case 275: /* var_value_list: var_value_list ',' var_value  */
#line 1014 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4637 "src/backend/parser/generated/gram.tab.c"
    break;

  case 276: /* var_value: SCONST  */
#line 1018 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4643 "src/backend/parser/generated/gram.tab.c"
    break;

  case 277: /* var_value: signed_iconst  */
#line 1019 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 4649 "src/backend/parser/generated/gram.tab.c"
    break;

  case 278: /* var_value: FCONST  */
#line 1020 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_float_const(CTX, (yyvsp[0].str)); }
#line 4655 "src/backend/parser/generated/gram.tab.c"
    break;

  case 279: /* var_value: ColId  */
#line 1021 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4661 "src/backend/parser/generated/gram.tab.c"
    break;

  case 280: /* var_value: TRUE_P  */
#line 1022 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4667 "src/backend/parser/generated/gram.tab.c"
    break;

  case 281: /* var_value: FALSE_P  */
#line 1023 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 4673 "src/backend/parser/generated/gram.tab.c"
    break;

  case 282: /* var_value: DEFAULT  */
#line 1024 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_null_const(CTX); }
#line 4679 "src/backend/parser/generated/gram.tab.c"
    break;

  case 283: /* explain_stmt: EXPLAIN opt_explain_options stmt  */
#line 1029 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_explain(CTX, (yyvsp[0].node), (yyvsp[-1].list)); }
#line 4685 "src/backend/parser/generated/gram.tab.c"
    break;

  case 284: /* opt_explain_options: '(' def_list ')'  */
#line 1033 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[-1].list); }
#line 4691 "src/backend/parser/generated/gram.tab.c"
    break;

  case 285: /* opt_explain_options: ANALYZE  */
#line 1034 "src/backend/parser/gram.y"
                                                                { (yyval.list) = L1(sp_def_elem(CTX, "analyze",
										sp_bool_const(CTX, 1))); }
#line 4698 "src/backend/parser/generated/gram.tab.c"
    break;

  case 286: /* opt_explain_options: VERBOSE  */
#line 1036 "src/backend/parser/gram.y"
                                                                { (yyval.list) = L1(sp_def_elem(CTX, "verbose",
										sp_bool_const(CTX, 1))); }
#line 4705 "src/backend/parser/generated/gram.tab.c"
    break;

  case 287: /* opt_explain_options: %empty  */
#line 1038 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 4711 "src/backend/parser/generated/gram.tab.c"
    break;

  case 288: /* expr_list: a_expr  */
#line 1046 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 4717 "src/backend/parser/generated/gram.tab.c"
    break;

  case 289: /* expr_list: expr_list ',' a_expr  */
#line 1047 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4723 "src/backend/parser/generated/gram.tab.c"
    break;

  case 291: /* a_expr: a_expr OR a_expr  */
#line 1053 "src/backend/parser/gram.y"
                                { (yyval.node) = BOOLOP(SP_BOOL_OR, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4729 "src/backend/parser/generated/gram.tab.c"
    break;

  case 292: /* a_expr: a_expr AND a_expr  */
#line 1055 "src/backend/parser/gram.y"
                                { (yyval.node) = BOOLOP(SP_BOOL_AND, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4735 "src/backend/parser/generated/gram.tab.c"
    break;

  case 293: /* a_expr: NOT a_expr  */
#line 1057 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_bool_expr(CTX, SP_BOOL_NOT, L1((yyvsp[0].node))); }
#line 4741 "src/backend/parser/generated/gram.tab.c"
    break;

  case 294: /* a_expr: a_expr IS NULL_P  */
#line 1059 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-2].node), 0); }
#line 4747 "src/backend/parser/generated/gram.tab.c"
    break;

  case 295: /* a_expr: a_expr IS NOT NULL_P  */
#line 1061 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-3].node), 1); }
#line 4753 "src/backend/parser/generated/gram.tab.c"
    break;

  case 296: /* a_expr: a_expr ISNULL  */
#line 1063 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-1].node), 0); }
#line 4759 "src/backend/parser/generated/gram.tab.c"
    break;

  case 297: /* a_expr: a_expr NOTNULL  */
#line 1065 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-1].node), 1); }
#line 4765 "src/backend/parser/generated/gram.tab.c"
    break;

  case 298: /* a_expr: a_expr IS TRUE_P  */
#line 1067 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_TRUE); }
#line 4771 "src/backend/parser/generated/gram.tab.c"
    break;

  case 299: /* a_expr: a_expr IS NOT TRUE_P  */
#line 1069 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_TRUE); }
#line 4777 "src/backend/parser/generated/gram.tab.c"
    break;

  case 300: /* a_expr: a_expr IS FALSE_P  */
#line 1071 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_FALSE); }
#line 4783 "src/backend/parser/generated/gram.tab.c"
    break;

  case 301: /* a_expr: a_expr IS NOT FALSE_P  */
#line 1073 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_FALSE); }
#line 4789 "src/backend/parser/generated/gram.tab.c"
    break;

  case 302: /* a_expr: a_expr IS UNKNOWN  */
#line 1075 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_UNKNOWN); }
#line 4795 "src/backend/parser/generated/gram.tab.c"
    break;

  case 303: /* a_expr: a_expr IS NOT UNKNOWN  */
#line 1077 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_UNKNOWN); }
#line 4801 "src/backend/parser/generated/gram.tab.c"
    break;

  case 304: /* a_expr: a_expr '=' a_expr  */
#line 1078 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4807 "src/backend/parser/generated/gram.tab.c"
    break;

  case 305: /* a_expr: a_expr NOT_EQUALS a_expr  */
#line 1079 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<>", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4813 "src/backend/parser/generated/gram.tab.c"
    break;

  case 306: /* a_expr: a_expr '<' a_expr  */
#line 1080 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4819 "src/backend/parser/generated/gram.tab.c"
    break;

  case 307: /* a_expr: a_expr '>' a_expr  */
#line 1081 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4825 "src/backend/parser/generated/gram.tab.c"
    break;

  case 308: /* a_expr: a_expr LESS_EQUALS a_expr  */
#line 1082 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4831 "src/backend/parser/generated/gram.tab.c"
    break;

  case 309: /* a_expr: a_expr GREATER_EQUALS a_expr  */
#line 1083 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4837 "src/backend/parser/generated/gram.tab.c"
    break;

  case 310: /* a_expr: a_expr BETWEEN b_expr AND b_expr  */
#line 1085 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_BETWEEN, NULL, (yyvsp[-4].node),
								 sp_values_row(CTX, L2((yyvsp[-2].node), (yyvsp[0].node)))); }
#line 4844 "src/backend/parser/generated/gram.tab.c"
    break;

  case 311: /* a_expr: a_expr NOT BETWEEN b_expr AND b_expr  */
#line 1088 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_BETWEEN, NULL, (yyvsp[-5].node),
								 sp_values_row(CTX, L2((yyvsp[-2].node), (yyvsp[0].node)))); }
#line 4851 "src/backend/parser/generated/gram.tab.c"
    break;

  case 312: /* a_expr: a_expr IN_P '(' expr_list ')'  */
#line 1091 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_IN, NULL, (yyvsp[-4].node),
								 sp_values_row(CTX, (yyvsp[-1].list))); }
#line 4858 "src/backend/parser/generated/gram.tab.c"
    break;

  case 313: /* a_expr: a_expr NOT IN_P '(' expr_list ')'  */
#line 1094 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, (yyvsp[-5].node),
								 sp_values_row(CTX, (yyvsp[-1].list))); }
#line 4865 "src/backend/parser/generated/gram.tab.c"
    break;

  case 314: /* a_expr: a_expr IN_P '(' select_stmt ')'  */
#line 1097 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_IN, NULL, (yyvsp[-4].node),
						sp_sublink(CTX, SP_SUBLINK_ANY, (yyvsp[-4].node), (yyvsp[-1].node))); }
#line 4872 "src/backend/parser/generated/gram.tab.c"
    break;

  case 315: /* a_expr: a_expr NOT IN_P '(' select_stmt ')'  */
#line 1100 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, (yyvsp[-5].node),
						sp_sublink(CTX, SP_SUBLINK_ALL, (yyvsp[-5].node), (yyvsp[-1].node))); }
#line 4879 "src/backend/parser/generated/gram.tab.c"
    break;

  case 316: /* a_expr: a_expr LIKE a_expr  */
#line 1103 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_LIKE, NULL, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4885 "src/backend/parser/generated/gram.tab.c"
    break;

  case 317: /* a_expr: a_expr NOT LIKE a_expr  */
#line 1105 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_LIKE, NULL, (yyvsp[-3].node), (yyvsp[0].node)); }
#line 4891 "src/backend/parser/generated/gram.tab.c"
    break;

  case 318: /* a_expr: a_expr ILIKE a_expr  */
#line 1107 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_ILIKE, NULL, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4897 "src/backend/parser/generated/gram.tab.c"
    break;

  case 319: /* a_expr: a_expr NOT ILIKE a_expr  */
#line 1109 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_ILIKE, NULL, (yyvsp[-3].node), (yyvsp[0].node)); }
#line 4903 "src/backend/parser/generated/gram.tab.c"
    break;

  case 320: /* a_expr: a_expr Op a_expr  */
#line 1111 "src/backend/parser/gram.y"
                                { (yyval.node) = OPEXPR((yyvsp[-1].str), (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4909 "src/backend/parser/generated/gram.tab.c"
    break;

  case 321: /* a_expr: a_expr '+' a_expr  */
#line 1112 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("+", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4915 "src/backend/parser/generated/gram.tab.c"
    break;

  case 322: /* a_expr: a_expr '-' a_expr  */
#line 1113 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("-", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4921 "src/backend/parser/generated/gram.tab.c"
    break;

  case 323: /* a_expr: a_expr '*' a_expr  */
#line 1114 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("*", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4927 "src/backend/parser/generated/gram.tab.c"
    break;

  case 324: /* a_expr: a_expr '/' a_expr  */
#line 1115 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("/", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4933 "src/backend/parser/generated/gram.tab.c"
    break;

  case 325: /* a_expr: a_expr '%' a_expr  */
#line 1116 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("%", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4939 "src/backend/parser/generated/gram.tab.c"
    break;

  case 326: /* a_expr: a_expr '^' a_expr  */
#line 1117 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("^", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4945 "src/backend/parser/generated/gram.tab.c"
    break;

  case 327: /* a_expr: '-' a_expr  */
#line 1119 "src/backend/parser/gram.y"
                                {
					if ((yyvsp[0].node) && 0) { /* folded in analysis */ }
					(yyval.node) = OPEXPR("-", NULL, (yyvsp[0].node));
				}
#line 4954 "src/backend/parser/generated/gram.tab.c"
    break;

  case 328: /* a_expr: '+' a_expr  */
#line 1123 "src/backend/parser/gram.y"
                                                { (yyval.node) = (yyvsp[0].node); }
#line 4960 "src/backend/parser/generated/gram.tab.c"
    break;

  case 329: /* a_expr: a_expr TYPECAST typename  */
#line 1125 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4966 "src/backend/parser/generated/gram.tab.c"
    break;

  case 331: /* b_expr: b_expr '=' b_expr  */
#line 1131 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4972 "src/backend/parser/generated/gram.tab.c"
    break;

  case 332: /* b_expr: b_expr NOT_EQUALS b_expr  */
#line 1132 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<>", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4978 "src/backend/parser/generated/gram.tab.c"
    break;

  case 333: /* b_expr: b_expr '<' b_expr  */
#line 1133 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4984 "src/backend/parser/generated/gram.tab.c"
    break;

  case 334: /* b_expr: b_expr '>' b_expr  */
#line 1134 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4990 "src/backend/parser/generated/gram.tab.c"
    break;

  case 335: /* b_expr: b_expr LESS_EQUALS b_expr  */
#line 1135 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4996 "src/backend/parser/generated/gram.tab.c"
    break;

  case 336: /* b_expr: b_expr GREATER_EQUALS b_expr  */
#line 1136 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5002 "src/backend/parser/generated/gram.tab.c"
    break;

  case 337: /* b_expr: b_expr Op b_expr  */
#line 1137 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR((yyvsp[-1].str), (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5008 "src/backend/parser/generated/gram.tab.c"
    break;

  case 338: /* b_expr: b_expr '+' b_expr  */
#line 1138 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("+", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5014 "src/backend/parser/generated/gram.tab.c"
    break;

  case 339: /* b_expr: b_expr '-' b_expr  */
#line 1139 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("-", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5020 "src/backend/parser/generated/gram.tab.c"
    break;

  case 340: /* b_expr: b_expr '*' b_expr  */
#line 1140 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("*", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5026 "src/backend/parser/generated/gram.tab.c"
    break;

  case 341: /* b_expr: b_expr '/' b_expr  */
#line 1141 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("/", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5032 "src/backend/parser/generated/gram.tab.c"
    break;

  case 342: /* b_expr: b_expr '%' b_expr  */
#line 1142 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("%", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5038 "src/backend/parser/generated/gram.tab.c"
    break;

  case 343: /* b_expr: b_expr '^' b_expr  */
#line 1143 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("^", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5044 "src/backend/parser/generated/gram.tab.c"
    break;

  case 344: /* b_expr: '-' b_expr  */
#line 1144 "src/backend/parser/gram.y"
                                                { (yyval.node) = OPEXPR("-", NULL, (yyvsp[0].node)); }
#line 5050 "src/backend/parser/generated/gram.tab.c"
    break;

  case 345: /* b_expr: '+' b_expr  */
#line 1145 "src/backend/parser/gram.y"
                                                { (yyval.node) = (yyvsp[0].node); }
#line 5056 "src/backend/parser/generated/gram.tab.c"
    break;

  case 346: /* b_expr: b_expr TYPECAST typename  */
#line 1147 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5062 "src/backend/parser/generated/gram.tab.c"
    break;

  case 348: /* primary_expr: ICONST  */
#line 1152 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 5068 "src/backend/parser/generated/gram.tab.c"
    break;

  case 349: /* primary_expr: FCONST  */
#line 1153 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_float_const(CTX, (yyvsp[0].str)); }
#line 5074 "src/backend/parser/generated/gram.tab.c"
    break;

  case 350: /* primary_expr: SCONST  */
#line 1154 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 5080 "src/backend/parser/generated/gram.tab.c"
    break;

  case 351: /* primary_expr: TRUE_P  */
#line 1155 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 5086 "src/backend/parser/generated/gram.tab.c"
    break;

  case 352: /* primary_expr: FALSE_P  */
#line 1156 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 5092 "src/backend/parser/generated/gram.tab.c"
    break;

  case 353: /* primary_expr: NULL_P  */
#line 1157 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_null_const(CTX); }
#line 5098 "src/backend/parser/generated/gram.tab.c"
    break;

  case 354: /* primary_expr: PARAM  */
#line 1158 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_param_ref(CTX, (int) (yyvsp[0].ival)); }
#line 5104 "src/backend/parser/generated/gram.tab.c"
    break;

  case 356: /* primary_expr: '(' a_expr ')'  */
#line 1160 "src/backend/parser/gram.y"
                                                        { (yyval.node) = (yyvsp[-1].node); }
#line 5110 "src/backend/parser/generated/gram.tab.c"
    break;

  case 357: /* primary_expr: '(' select_stmt ')'  */
#line 1162 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sublink(CTX, SP_SUBLINK_SCALAR, NULL, (yyvsp[-1].node)); }
#line 5116 "src/backend/parser/generated/gram.tab.c"
    break;

  case 358: /* primary_expr: EXISTS '(' select_stmt ')'  */
#line 1164 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sublink(CTX, SP_SUBLINK_EXISTS, NULL, (yyvsp[-1].node)); }
#line 5122 "src/backend/parser/generated/gram.tab.c"
    break;

  case 360: /* primary_expr: CAST '(' a_expr AS typename ')'  */
#line 1167 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-3].node), (yyvsp[-1].node)); }
#line 5128 "src/backend/parser/generated/gram.tab.c"
    break;

  case 361: /* primary_expr: COALESCE '(' expr_list ')'  */
#line 1169 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_coalesce(CTX, (yyvsp[-1].list)); }
#line 5134 "src/backend/parser/generated/gram.tab.c"
    break;

  case 362: /* primary_expr: NULLIF '(' a_expr ',' a_expr ')'  */
#line 1171 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NULLIF, NULL, (yyvsp[-3].node), (yyvsp[-1].node)); }
#line 5140 "src/backend/parser/generated/gram.tab.c"
    break;

  case 363: /* primary_expr: CURRENT_TIMESTAMP  */
#line 1173 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX,
						SP_SVF_CURRENT_TIMESTAMP); }
#line 5147 "src/backend/parser/generated/gram.tab.c"
    break;

  case 364: /* primary_expr: CURRENT_DATE  */
#line 1176 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_DATE); }
#line 5153 "src/backend/parser/generated/gram.tab.c"
    break;

  case 365: /* primary_expr: CURRENT_TIME  */
#line 1178 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_TIME); }
#line 5159 "src/backend/parser/generated/gram.tab.c"
    break;

  case 366: /* primary_expr: LOCALTIMESTAMP  */
#line 1180 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_LOCALTIMESTAMP); }
#line 5165 "src/backend/parser/generated/gram.tab.c"
    break;

  case 367: /* primary_expr: CURRENT_USER  */
#line 1182 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_USER); }
#line 5171 "src/backend/parser/generated/gram.tab.c"
    break;

  case 368: /* primary_expr: SESSION_USER  */
#line 1184 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_SESSION_USER); }
#line 5177 "src/backend/parser/generated/gram.tab.c"
    break;

  case 369: /* primary_expr: USER  */
#line 1186 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_USER); }
#line 5183 "src/backend/parser/generated/gram.tab.c"
    break;

  case 370: /* primary_expr: TIMESTAMP opt_typmods SCONST  */
#line 1188 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("timestamp"), (yyvsp[-1].list), 0)); }
#line 5190 "src/backend/parser/generated/gram.tab.c"
    break;

  case 371: /* primary_expr: DATE SCONST  */
#line 1191 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("date"), NULL, 0)); }
#line 5197 "src/backend/parser/generated/gram.tab.c"
    break;

  case 372: /* primary_expr: TIME opt_typmods SCONST  */
#line 1194 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("time"), (yyvsp[-1].list), 0)); }
#line 5204 "src/backend/parser/generated/gram.tab.c"
    break;

  case 373: /* columnref: ColId  */
#line 1200 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX, L1(sp_string(CTX, (yyvsp[0].str)))); }
#line 5210 "src/backend/parser/generated/gram.tab.c"
    break;

  case 374: /* columnref: ColId '.' ColId  */
#line 1202 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						L2(sp_string(CTX, (yyvsp[-2].str)), sp_string(CTX, (yyvsp[0].str)))); }
#line 5217 "src/backend/parser/generated/gram.tab.c"
    break;

  case 375: /* columnref: ColId '.' '*'  */
#line 1205 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						L2(sp_string(CTX, (yyvsp[-2].str)), sp_a_star(CTX))); }
#line 5224 "src/backend/parser/generated/gram.tab.c"
    break;

  case 376: /* columnref: ColId '.' ColId '.' ColId  */
#line 1208 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, (yyvsp[-4].str)),
								   sp_string(CTX, (yyvsp[-2].str))),
								sp_string(CTX, (yyvsp[0].str)))); }
#line 5233 "src/backend/parser/generated/gram.tab.c"
    break;

  case 377: /* columnref: ColId '.' ColId '.' '*'  */
#line 1213 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, (yyvsp[-4].str)),
								   sp_string(CTX, (yyvsp[-2].str))),
								sp_a_star(CTX))); }
#line 5242 "src/backend/parser/generated/gram.tab.c"
    break;

  case 378: /* func_expr: func_name '(' opt_func_args ')'  */
#line 1221 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-3].strlist), (yyvsp[-1].list), 0, 0); }
#line 5248 "src/backend/parser/generated/gram.tab.c"
    break;

  case 379: /* func_expr: func_name '(' '*' ')'  */
#line 1223 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-3].strlist), NULL, 1, 0); }
#line 5254 "src/backend/parser/generated/gram.tab.c"
    break;

  case 380: /* func_expr: func_name '(' DISTINCT func_args ')'  */
#line 1225 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-4].strlist), (yyvsp[-1].list), 0, 1); }
#line 5260 "src/backend/parser/generated/gram.tab.c"
    break;

  case 381: /* func_expr: func_name '(' ALL func_args ')'  */
#line 1227 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-4].strlist), (yyvsp[-1].list), 0, 0); }
#line 5266 "src/backend/parser/generated/gram.tab.c"
    break;

  case 382: /* func_name: ColId  */
#line 1231 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5272 "src/backend/parser/generated/gram.tab.c"
    break;

  case 383: /* func_name: ColId '.' ColId  */
#line 1232 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = S2((yyvsp[-2].str), (yyvsp[0].str)); }
#line 5278 "src/backend/parser/generated/gram.tab.c"
    break;

  case 385: /* opt_func_args: %empty  */
#line 1237 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 5284 "src/backend/parser/generated/gram.tab.c"
    break;

  case 386: /* func_args: a_expr  */
#line 1241 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 5290 "src/backend/parser/generated/gram.tab.c"
    break;

  case 387: /* func_args: func_args ',' a_expr  */
#line 1242 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 5296 "src/backend/parser/generated/gram.tab.c"
    break;

  case 388: /* case_expr: CASE a_expr case_when_list opt_case_else END  */
#line 1247 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_case_expr(CTX, (yyvsp[-3].node), (yyvsp[-2].list), (yyvsp[-1].node)); }
#line 5302 "src/backend/parser/generated/gram.tab.c"
    break;

  case 389: /* case_expr: CASE case_when_list opt_case_else END  */
#line 1249 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_case_expr(CTX, NULL, (yyvsp[-2].list), (yyvsp[-1].node)); }
#line 5308 "src/backend/parser/generated/gram.tab.c"
    break;

  case 390: /* case_when_list: WHEN a_expr THEN a_expr  */
#line 1254 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_case_when(CTX, (yyvsp[-2].node), (yyvsp[0].node))); }
#line 5314 "src/backend/parser/generated/gram.tab.c"
    break;

  case 391: /* case_when_list: case_when_list WHEN a_expr THEN a_expr  */
#line 1256 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_case_when(CTX, (yyvsp[-2].node), (yyvsp[0].node))); }
#line 5320 "src/backend/parser/generated/gram.tab.c"
    break;

  case 392: /* opt_case_else: ELSE a_expr  */
#line 1260 "src/backend/parser/gram.y"
                                                                { (yyval.node) = (yyvsp[0].node); }
#line 5326 "src/backend/parser/generated/gram.tab.c"
    break;

  case 393: /* opt_case_else: %empty  */
#line 1261 "src/backend/parser/gram.y"
                                                                { (yyval.node) = NULL; }
#line 5332 "src/backend/parser/generated/gram.tab.c"
    break;

  case 395: /* typename: INT opt_array_bounds  */
#line 1271 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5338 "src/backend/parser/generated/gram.tab.c"
    break;

  case 396: /* typename: INTEGER opt_array_bounds  */
#line 1273 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5344 "src/backend/parser/generated/gram.tab.c"
    break;

  case 397: /* typename: SMALLINT opt_array_bounds  */
#line 1275 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int2"), NULL, (yyvsp[0].ival)); }
#line 5350 "src/backend/parser/generated/gram.tab.c"
    break;

  case 398: /* typename: BIGINT opt_array_bounds  */
#line 1277 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int8"), NULL, (yyvsp[0].ival)); }
#line 5356 "src/backend/parser/generated/gram.tab.c"
    break;

  case 399: /* typename: REAL opt_array_bounds  */
#line 1279 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float4"), NULL, (yyvsp[0].ival)); }
#line 5362 "src/backend/parser/generated/gram.tab.c"
    break;

  case 400: /* typename: DOUBLE PRECISION opt_array_bounds  */
#line 1281 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float8"), NULL, (yyvsp[0].ival)); }
#line 5368 "src/backend/parser/generated/gram.tab.c"
    break;

  case 401: /* typename: FLOAT opt_typmods opt_array_bounds  */
#line 1283 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float8"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5374 "src/backend/parser/generated/gram.tab.c"
    break;

  case 402: /* typename: BOOLEAN opt_array_bounds  */
#line 1285 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bool"), NULL, (yyvsp[0].ival)); }
#line 5380 "src/backend/parser/generated/gram.tab.c"
    break;

  case 403: /* typename: CHAR opt_typmods opt_array_bounds  */
#line 1287 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bpchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5386 "src/backend/parser/generated/gram.tab.c"
    break;

  case 404: /* typename: CHARACTER opt_typmods opt_array_bounds  */
#line 1289 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bpchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5392 "src/backend/parser/generated/gram.tab.c"
    break;

  case 405: /* typename: CHARACTER VARYING opt_typmods opt_array_bounds  */
#line 1291 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("varchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5398 "src/backend/parser/generated/gram.tab.c"
    break;

  case 406: /* typename: VARCHAR opt_typmods opt_array_bounds  */
#line 1293 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("varchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5404 "src/backend/parser/generated/gram.tab.c"
    break;

  case 407: /* typename: TEXT opt_array_bounds  */
#line 1295 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("text"), NULL, (yyvsp[0].ival)); }
#line 5410 "src/backend/parser/generated/gram.tab.c"
    break;

  case 408: /* typename: TIMESTAMP opt_typmods opt_tz opt_array_bounds  */
#line 1297 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX,
						S1((yyvsp[-1].ival) ? "timestamptz" : "timestamp"), (yyvsp[-2].list), (yyvsp[0].ival)); }
#line 5417 "src/backend/parser/generated/gram.tab.c"
    break;

  case 409: /* typename: TIMESTAMPTZ opt_typmods opt_array_bounds  */
#line 1300 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("timestamptz"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5423 "src/backend/parser/generated/gram.tab.c"
    break;

  case 410: /* typename: DATE opt_array_bounds  */
#line 1302 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("date"), NULL, (yyvsp[0].ival)); }
#line 5429 "src/backend/parser/generated/gram.tab.c"
    break;

  case 411: /* typename: TIME opt_typmods opt_tz opt_array_bounds  */
#line 1304 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX,
						S1((yyvsp[-1].ival) ? "timetz" : "time"), (yyvsp[-2].list), (yyvsp[0].ival)); }
#line 5436 "src/backend/parser/generated/gram.tab.c"
    break;

  case 412: /* generic_typename: IDENT opt_typmods opt_array_bounds  */
#line 1310 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1((yyvsp[-2].str)), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5442 "src/backend/parser/generated/gram.tab.c"
    break;

  case 413: /* generic_typename: IDENT '.' ColId opt_typmods opt_array_bounds  */
#line 1312 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S2((yyvsp[-4].str), (yyvsp[-2].str)), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5448 "src/backend/parser/generated/gram.tab.c"
    break;

  case 414: /* generic_typename: INT2 opt_array_bounds  */
#line 1314 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int2"), NULL, (yyvsp[0].ival)); }
#line 5454 "src/backend/parser/generated/gram.tab.c"
    break;

  case 415: /* generic_typename: INT4 opt_array_bounds  */
#line 1316 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5460 "src/backend/parser/generated/gram.tab.c"
    break;

  case 416: /* generic_typename: INT8 opt_array_bounds  */
#line 1318 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int8"), NULL, (yyvsp[0].ival)); }
#line 5466 "src/backend/parser/generated/gram.tab.c"
    break;

  case 417: /* generic_typename: BOOL opt_array_bounds  */
#line 1320 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bool"), NULL, (yyvsp[0].ival)); }
#line 5472 "src/backend/parser/generated/gram.tab.c"
    break;

  case 418: /* generic_typename: NUMERIC opt_typmods opt_array_bounds  */
#line 1322 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("numeric"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5478 "src/backend/parser/generated/gram.tab.c"
    break;

  case 419: /* generic_typename: DECIMAL opt_typmods opt_array_bounds  */
#line 1324 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("numeric"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5484 "src/backend/parser/generated/gram.tab.c"
    break;

  case 420: /* generic_typename: SERIAL opt_array_bounds  */
#line 1326 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("serial"), NULL, (yyvsp[0].ival)); }
#line 5490 "src/backend/parser/generated/gram.tab.c"
    break;

  case 421: /* generic_typename: BIGSERIAL opt_array_bounds  */
#line 1328 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bigserial"), NULL, (yyvsp[0].ival)); }
#line 5496 "src/backend/parser/generated/gram.tab.c"
    break;

  case 422: /* generic_typename: SMALLSERIAL opt_array_bounds  */
#line 1330 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("smallserial"), NULL, (yyvsp[0].ival)); }
#line 5502 "src/backend/parser/generated/gram.tab.c"
    break;

  case 423: /* generic_typename: BYTEA opt_array_bounds  */
#line 1332 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bytea"), NULL, (yyvsp[0].ival)); }
#line 5508 "src/backend/parser/generated/gram.tab.c"
    break;

  case 424: /* generic_typename: UUID opt_array_bounds  */
#line 1334 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("uuid"), NULL, (yyvsp[0].ival)); }
#line 5514 "src/backend/parser/generated/gram.tab.c"
    break;

  case 425: /* generic_typename: JSON opt_array_bounds  */
#line 1336 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("json"), NULL, (yyvsp[0].ival)); }
#line 5520 "src/backend/parser/generated/gram.tab.c"
    break;

  case 426: /* generic_typename: JSONB opt_array_bounds  */
#line 1338 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("jsonb"), NULL, (yyvsp[0].ival)); }
#line 5526 "src/backend/parser/generated/gram.tab.c"
    break;

  case 427: /* generic_typename: MONEY opt_array_bounds  */
#line 1340 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("money"), NULL, (yyvsp[0].ival)); }
#line 5532 "src/backend/parser/generated/gram.tab.c"
    break;

  case 428: /* generic_typename: NAME opt_array_bounds  */
#line 1342 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("name"), NULL, (yyvsp[0].ival)); }
#line 5538 "src/backend/parser/generated/gram.tab.c"
    break;

  case 429: /* opt_tz: WITH TIME ZONE  */
#line 1346 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 1; }
#line 5544 "src/backend/parser/generated/gram.tab.c"
    break;

  case 430: /* opt_tz: WITHOUT TIME ZONE  */
#line 1347 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 0; }
#line 5550 "src/backend/parser/generated/gram.tab.c"
    break;

  case 431: /* opt_tz: %empty  */
#line 1348 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 5556 "src/backend/parser/generated/gram.tab.c"
    break;

  case 432: /* opt_typmods: '(' typmod_list ')'  */
#line 1352 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[-1].list); }
#line 5562 "src/backend/parser/generated/gram.tab.c"
    break;

  case 433: /* opt_typmods: %empty  */
#line 1353 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 5568 "src/backend/parser/generated/gram.tab.c"
    break;

  case 434: /* typmod_list: signed_iconst  */
#line 1358 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_int_const(CTX, (yyvsp[0].ival))); }
#line 5574 "src/backend/parser/generated/gram.tab.c"
    break;

  case 435: /* typmod_list: typmod_list ',' signed_iconst  */
#line 1360 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-2].list), sp_int_const(CTX, (yyvsp[0].ival))); }
#line 5580 "src/backend/parser/generated/gram.tab.c"
    break;

  case 436: /* opt_array_bounds: opt_array_bounds '[' ']'  */
#line 1365 "src/backend/parser/gram.y"
                                { (yyval.ival) = (yyvsp[-2].ival) + 1; }
#line 5586 "src/backend/parser/generated/gram.tab.c"
    break;

  case 437: /* opt_array_bounds: opt_array_bounds '[' ICONST ']'  */
#line 1367 "src/backend/parser/gram.y"
                                { (yyval.ival) = (yyvsp[-3].ival) + 1; }
#line 5592 "src/backend/parser/generated/gram.tab.c"
    break;

  case 438: /* opt_array_bounds: %empty  */
#line 1368 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 5598 "src/backend/parser/generated/gram.tab.c"
    break;

  case 439: /* column_list: ColId  */
#line 1376 "src/backend/parser/gram.y"
                                                                        { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5604 "src/backend/parser/generated/gram.tab.c"
    break;

  case 440: /* column_list: column_list ',' ColId  */
#line 1377 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = SAPPEND((yyvsp[-2].strlist), (yyvsp[0].str)); }
#line 5610 "src/backend/parser/generated/gram.tab.c"
    break;

  case 441: /* ColId: IDENT  */
#line 1381 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 5616 "src/backend/parser/generated/gram.tab.c"
    break;

  case 443: /* col_name_keyword: INT  */
#line 1387 "src/backend/parser/gram.y"
                                                                        { (yyval.str) = "int"; }
#line 5622 "src/backend/parser/generated/gram.tab.c"
    break;

  case 444: /* col_name_keyword: INTEGER  */
#line 1388 "src/backend/parser/gram.y"
                                { (yyval.str) = "integer"; }
#line 5628 "src/backend/parser/generated/gram.tab.c"
    break;

  case 445: /* col_name_keyword: BIGINT  */
#line 1389 "src/backend/parser/gram.y"
                               { (yyval.str) = "bigint"; }
#line 5634 "src/backend/parser/generated/gram.tab.c"
    break;

  case 446: /* col_name_keyword: SMALLINT  */
#line 1390 "src/backend/parser/gram.y"
                                 { (yyval.str) = "smallint"; }
#line 5640 "src/backend/parser/generated/gram.tab.c"
    break;

  case 447: /* col_name_keyword: INT2  */
#line 1391 "src/backend/parser/gram.y"
                             { (yyval.str) = "int2"; }
#line 5646 "src/backend/parser/generated/gram.tab.c"
    break;

  case 448: /* col_name_keyword: INT4  */
#line 1392 "src/backend/parser/gram.y"
                             { (yyval.str) = "int4"; }
#line 5652 "src/backend/parser/generated/gram.tab.c"
    break;

  case 449: /* col_name_keyword: INT8  */
#line 1393 "src/backend/parser/gram.y"
                             { (yyval.str) = "int8"; }
#line 5658 "src/backend/parser/generated/gram.tab.c"
    break;

  case 450: /* col_name_keyword: REAL  */
#line 1394 "src/backend/parser/gram.y"
                             { (yyval.str) = "real"; }
#line 5664 "src/backend/parser/generated/gram.tab.c"
    break;

  case 451: /* col_name_keyword: DOUBLE  */
#line 1395 "src/backend/parser/gram.y"
                               { (yyval.str) = "double"; }
#line 5670 "src/backend/parser/generated/gram.tab.c"
    break;

  case 452: /* col_name_keyword: PRECISION  */
#line 1396 "src/backend/parser/gram.y"
                                  { (yyval.str) = "precision"; }
#line 5676 "src/backend/parser/generated/gram.tab.c"
    break;

  case 453: /* col_name_keyword: FLOAT  */
#line 1397 "src/backend/parser/gram.y"
                              { (yyval.str) = "float"; }
#line 5682 "src/backend/parser/generated/gram.tab.c"
    break;

  case 454: /* col_name_keyword: VARCHAR  */
#line 1398 "src/backend/parser/gram.y"
                                { (yyval.str) = "varchar"; }
#line 5688 "src/backend/parser/generated/gram.tab.c"
    break;

  case 455: /* col_name_keyword: CHAR  */
#line 1399 "src/backend/parser/gram.y"
                             { (yyval.str) = "char"; }
#line 5694 "src/backend/parser/generated/gram.tab.c"
    break;

  case 456: /* col_name_keyword: CHARACTER  */
#line 1400 "src/backend/parser/gram.y"
                                  { (yyval.str) = "character"; }
#line 5700 "src/backend/parser/generated/gram.tab.c"
    break;

  case 457: /* col_name_keyword: VARYING  */
#line 1401 "src/backend/parser/gram.y"
                                { (yyval.str) = "varying"; }
#line 5706 "src/backend/parser/generated/gram.tab.c"
    break;

  case 458: /* col_name_keyword: TEXT  */
#line 1402 "src/backend/parser/gram.y"
                             { (yyval.str) = "text"; }
#line 5712 "src/backend/parser/generated/gram.tab.c"
    break;

  case 459: /* col_name_keyword: BOOLEAN  */
#line 1403 "src/backend/parser/gram.y"
                                { (yyval.str) = "boolean"; }
#line 5718 "src/backend/parser/generated/gram.tab.c"
    break;

  case 460: /* col_name_keyword: BOOL  */
#line 1404 "src/backend/parser/gram.y"
                             { (yyval.str) = "bool"; }
#line 5724 "src/backend/parser/generated/gram.tab.c"
    break;

  case 461: /* col_name_keyword: TIMESTAMP  */
#line 1405 "src/backend/parser/gram.y"
                                  { (yyval.str) = "timestamp"; }
#line 5730 "src/backend/parser/generated/gram.tab.c"
    break;

  case 462: /* col_name_keyword: TIMESTAMPTZ  */
#line 1406 "src/backend/parser/gram.y"
                                    { (yyval.str) = "timestamptz"; }
#line 5736 "src/backend/parser/generated/gram.tab.c"
    break;

  case 463: /* col_name_keyword: DATE  */
#line 1407 "src/backend/parser/gram.y"
                             { (yyval.str) = "date"; }
#line 5742 "src/backend/parser/generated/gram.tab.c"
    break;

  case 464: /* col_name_keyword: TIME  */
#line 1408 "src/backend/parser/gram.y"
                             { (yyval.str) = "time"; }
#line 5748 "src/backend/parser/generated/gram.tab.c"
    break;

  case 465: /* col_name_keyword: ZONE  */
#line 1409 "src/backend/parser/gram.y"
                             { (yyval.str) = "zone"; }
#line 5754 "src/backend/parser/generated/gram.tab.c"
    break;

  case 466: /* col_name_keyword: OWNER  */
#line 1410 "src/backend/parser/gram.y"
                              { (yyval.str) = "owner"; }
#line 5760 "src/backend/parser/generated/gram.tab.c"
    break;

  case 467: /* col_name_keyword: TEMPLATE  */
#line 1411 "src/backend/parser/gram.y"
                                 { (yyval.str) = "template"; }
#line 5766 "src/backend/parser/generated/gram.tab.c"
    break;

  case 468: /* col_name_keyword: ENCODING  */
#line 1412 "src/backend/parser/gram.y"
                                 { (yyval.str) = "encoding"; }
#line 5772 "src/backend/parser/generated/gram.tab.c"
    break;

  case 469: /* col_name_keyword: FREEZE  */
#line 1413 "src/backend/parser/gram.y"
                               { (yyval.str) = "freeze"; }
#line 5778 "src/backend/parser/generated/gram.tab.c"
    break;

  case 470: /* col_name_keyword: FORMAT  */
#line 1414 "src/backend/parser/gram.y"
                               { (yyval.str) = "format"; }
#line 5784 "src/backend/parser/generated/gram.tab.c"
    break;

  case 471: /* col_name_keyword: CSV  */
#line 1415 "src/backend/parser/gram.y"
                            { (yyval.str) = "csv"; }
#line 5790 "src/backend/parser/generated/gram.tab.c"
    break;

  case 472: /* col_name_keyword: HEADER  */
#line 1416 "src/backend/parser/gram.y"
                               { (yyval.str) = "header"; }
#line 5796 "src/backend/parser/generated/gram.tab.c"
    break;

  case 473: /* col_name_keyword: DELIMITER  */
#line 1417 "src/backend/parser/gram.y"
                                  { (yyval.str) = "delimiter"; }
#line 5802 "src/backend/parser/generated/gram.tab.c"
    break;

  case 474: /* col_name_keyword: QUOTE  */
#line 1418 "src/backend/parser/gram.y"
                              { (yyval.str) = "quote"; }
#line 5808 "src/backend/parser/generated/gram.tab.c"
    break;

  case 475: /* col_name_keyword: ESCAPE  */
#line 1419 "src/backend/parser/gram.y"
                               { (yyval.str) = "escape"; }
#line 5814 "src/backend/parser/generated/gram.tab.c"
    break;

  case 476: /* col_name_keyword: STDIN  */
#line 1420 "src/backend/parser/gram.y"
                              { (yyval.str) = "stdin"; }
#line 5820 "src/backend/parser/generated/gram.tab.c"
    break;

  case 477: /* col_name_keyword: STDOUT  */
#line 1421 "src/backend/parser/gram.y"
                               { (yyval.str) = "stdout"; }
#line 5826 "src/backend/parser/generated/gram.tab.c"
    break;

  case 478: /* col_name_keyword: ISOLATION  */
#line 1422 "src/backend/parser/gram.y"
                                  { (yyval.str) = "isolation"; }
#line 5832 "src/backend/parser/generated/gram.tab.c"
    break;

  case 479: /* col_name_keyword: LEVEL  */
#line 1423 "src/backend/parser/gram.y"
                              { (yyval.str) = "level"; }
#line 5838 "src/backend/parser/generated/gram.tab.c"
    break;

  case 480: /* col_name_keyword: READ  */
#line 1424 "src/backend/parser/gram.y"
                             { (yyval.str) = "read"; }
#line 5844 "src/backend/parser/generated/gram.tab.c"
    break;

  case 481: /* col_name_keyword: COMMITTED  */
#line 1425 "src/backend/parser/gram.y"
                                  { (yyval.str) = "committed"; }
#line 5850 "src/backend/parser/generated/gram.tab.c"
    break;

  case 482: /* col_name_keyword: REPEATABLE  */
#line 1426 "src/backend/parser/gram.y"
                                   { (yyval.str) = "repeatable"; }
#line 5856 "src/backend/parser/generated/gram.tab.c"
    break;

  case 483: /* col_name_keyword: SERIALIZABLE  */
#line 1427 "src/backend/parser/gram.y"
                                     { (yyval.str) = "serializable"; }
#line 5862 "src/backend/parser/generated/gram.tab.c"
    break;

  case 484: /* col_name_keyword: UNCOMMITTED  */
#line 1428 "src/backend/parser/gram.y"
                                    { (yyval.str) = "uncommitted"; }
#line 5868 "src/backend/parser/generated/gram.tab.c"
    break;

  case 485: /* col_name_keyword: VERBOSE  */
#line 1429 "src/backend/parser/gram.y"
                                { (yyval.str) = "verbose"; }
#line 5874 "src/backend/parser/generated/gram.tab.c"
    break;

  case 486: /* col_name_keyword: IDENTITY  */
#line 1430 "src/backend/parser/gram.y"
                                 { (yyval.str) = "identity"; }
#line 5880 "src/backend/parser/generated/gram.tab.c"
    break;

  case 487: /* col_name_keyword: RESTART  */
#line 1431 "src/backend/parser/gram.y"
                                { (yyval.str) = "restart"; }
#line 5886 "src/backend/parser/generated/gram.tab.c"
    break;

  case 488: /* col_name_keyword: CASCADE  */
#line 1432 "src/backend/parser/gram.y"
                                { (yyval.str) = "cascade"; }
#line 5892 "src/backend/parser/generated/gram.tab.c"
    break;

  case 489: /* col_name_keyword: RESTRICT  */
#line 1433 "src/backend/parser/gram.y"
                                 { (yyval.str) = "restrict"; }
#line 5898 "src/backend/parser/generated/gram.tab.c"
    break;

  case 490: /* col_name_keyword: OFF  */
#line 1434 "src/backend/parser/gram.y"
                            { (yyval.str) = "off"; }
#line 5904 "src/backend/parser/generated/gram.tab.c"
    break;

  case 491: /* col_name_keyword: ONLY  */
#line 1435 "src/backend/parser/gram.y"
                             { (yyval.str) = "only"; }
#line 5910 "src/backend/parser/generated/gram.tab.c"
    break;

  case 492: /* col_name_keyword: COLUMN  */
#line 1436 "src/backend/parser/gram.y"
                               { (yyval.str) = "column"; }
#line 5916 "src/backend/parser/generated/gram.tab.c"
    break;

  case 493: /* col_name_keyword: FILLFACTOR  */
#line 1437 "src/backend/parser/gram.y"
                                   { (yyval.str) = "fillfactor"; }
#line 5922 "src/backend/parser/generated/gram.tab.c"
    break;

  case 494: /* col_name_keyword: BINARY  */
#line 1438 "src/backend/parser/gram.y"
                               { (yyval.str) = "binary"; }
#line 5928 "src/backend/parser/generated/gram.tab.c"
    break;

  case 495: /* col_name_keyword: FORCE  */
#line 1439 "src/backend/parser/gram.y"
                              { (yyval.str) = "force"; }
#line 5934 "src/backend/parser/generated/gram.tab.c"
    break;

  case 496: /* col_name_keyword: NULLS  */
#line 1440 "src/backend/parser/gram.y"
                              { (yyval.str) = "nulls"; }
#line 5940 "src/backend/parser/generated/gram.tab.c"
    break;

  case 497: /* col_name_keyword: DEFERRABLE  */
#line 1441 "src/backend/parser/gram.y"
                                   { (yyval.str) = "deferrable"; }
#line 5946 "src/backend/parser/generated/gram.tab.c"
    break;

  case 498: /* col_name_keyword: PLANS  */
#line 1442 "src/backend/parser/gram.y"
                              { (yyval.str) = "plans"; }
#line 5952 "src/backend/parser/generated/gram.tab.c"
    break;

  case 499: /* col_name_keyword: SEQUENCES  */
#line 1443 "src/backend/parser/gram.y"
                                  { (yyval.str) = "sequences"; }
#line 5958 "src/backend/parser/generated/gram.tab.c"
    break;

  case 500: /* col_name_keyword: COSTS  */
#line 1444 "src/backend/parser/gram.y"
                              { (yyval.str) = "costs"; }
#line 5964 "src/backend/parser/generated/gram.tab.c"
    break;

  case 501: /* col_name_keyword: BUFFERS  */
#line 1445 "src/backend/parser/gram.y"
                                { (yyval.str) = "buffers"; }
#line 5970 "src/backend/parser/generated/gram.tab.c"
    break;

  case 502: /* col_name_keyword: SUMMARY  */
#line 1446 "src/backend/parser/gram.y"
                                { (yyval.str) = "summary"; }
#line 5976 "src/backend/parser/generated/gram.tab.c"
    break;

  case 503: /* col_name_keyword: SETTINGS  */
#line 1447 "src/backend/parser/gram.y"
                                 { (yyval.str) = "settings"; }
#line 5982 "src/backend/parser/generated/gram.tab.c"
    break;

  case 504: /* col_name_keyword: WAL  */
#line 1448 "src/backend/parser/gram.y"
                            { (yyval.str) = "wal"; }
#line 5988 "src/backend/parser/generated/gram.tab.c"
    break;

  case 505: /* col_name_keyword: GENERIC_PLAN  */
#line 1449 "src/backend/parser/gram.y"
                                     { (yyval.str) = "generic_plan"; }
#line 5994 "src/backend/parser/generated/gram.tab.c"
    break;

  case 506: /* col_name_keyword: MEMORY  */
#line 1450 "src/backend/parser/gram.y"
                               { (yyval.str) = "memory"; }
#line 6000 "src/backend/parser/generated/gram.tab.c"
    break;

  case 507: /* col_name_keyword: SERIAL  */
#line 1451 "src/backend/parser/gram.y"
                               { (yyval.str) = "serial"; }
#line 6006 "src/backend/parser/generated/gram.tab.c"
    break;

  case 508: /* col_name_keyword: BIGSERIAL  */
#line 1452 "src/backend/parser/gram.y"
                                  { (yyval.str) = "bigserial"; }
#line 6012 "src/backend/parser/generated/gram.tab.c"
    break;

  case 509: /* col_name_keyword: SMALLSERIAL  */
#line 1453 "src/backend/parser/gram.y"
                                    { (yyval.str) = "smallserial"; }
#line 6018 "src/backend/parser/generated/gram.tab.c"
    break;

  case 510: /* col_name_keyword: NUMERIC  */
#line 1454 "src/backend/parser/gram.y"
                                { (yyval.str) = "numeric"; }
#line 6024 "src/backend/parser/generated/gram.tab.c"
    break;

  case 511: /* col_name_keyword: DECIMAL  */
#line 1455 "src/backend/parser/gram.y"
                                { (yyval.str) = "decimal"; }
#line 6030 "src/backend/parser/generated/gram.tab.c"
    break;

  case 512: /* col_name_keyword: MONEY  */
#line 1456 "src/backend/parser/gram.y"
                              { (yyval.str) = "money"; }
#line 6036 "src/backend/parser/generated/gram.tab.c"
    break;

  case 513: /* col_name_keyword: BYTEA  */
#line 1457 "src/backend/parser/gram.y"
                              { (yyval.str) = "bytea"; }
#line 6042 "src/backend/parser/generated/gram.tab.c"
    break;

  case 514: /* col_name_keyword: UUID  */
#line 1458 "src/backend/parser/gram.y"
                             { (yyval.str) = "uuid"; }
#line 6048 "src/backend/parser/generated/gram.tab.c"
    break;

  case 515: /* col_name_keyword: JSON  */
#line 1459 "src/backend/parser/gram.y"
                             { (yyval.str) = "json"; }
#line 6054 "src/backend/parser/generated/gram.tab.c"
    break;

  case 516: /* col_name_keyword: JSONB  */
#line 1460 "src/backend/parser/gram.y"
                              { (yyval.str) = "jsonb"; }
#line 6060 "src/backend/parser/generated/gram.tab.c"
    break;

  case 517: /* col_name_keyword: NAME  */
#line 1461 "src/backend/parser/gram.y"
                             { (yyval.str) = "name"; }
#line 6066 "src/backend/parser/generated/gram.tab.c"
    break;

  case 518: /* col_name_keyword: VALUE  */
#line 1462 "src/backend/parser/gram.y"
                              { (yyval.str) = "value"; }
#line 6072 "src/backend/parser/generated/gram.tab.c"
    break;

  case 519: /* col_name_keyword: TYPE  */
#line 1463 "src/backend/parser/gram.y"
                             { (yyval.str) = "type"; }
#line 6078 "src/backend/parser/generated/gram.tab.c"
    break;

  case 520: /* col_name_keyword: BTREE  */
#line 1464 "src/backend/parser/gram.y"
                              { (yyval.str) = "btree"; }
#line 6084 "src/backend/parser/generated/gram.tab.c"
    break;

  case 521: /* col_name_keyword: METHOD  */
#line 1465 "src/backend/parser/gram.y"
                               { (yyval.str) = "method"; }
#line 6090 "src/backend/parser/generated/gram.tab.c"
    break;

  case 522: /* col_name_keyword: CONNECTION  */
#line 1466 "src/backend/parser/gram.y"
                                   { (yyval.str) = "connection"; }
#line 6096 "src/backend/parser/generated/gram.tab.c"
    break;

  case 523: /* col_name_keyword: OIDS  */
#line 1467 "src/backend/parser/gram.y"
                             { (yyval.str) = "oids"; }
#line 6102 "src/backend/parser/generated/gram.tab.c"
    break;

  case 524: /* col_name_keyword: WRITE  */
#line 1468 "src/backend/parser/gram.y"
                              { (yyval.str) = "write"; }
#line 6108 "src/backend/parser/generated/gram.tab.c"
    break;


#line 6112 "src/backend/parser/generated/gram.tab.c"

      default: break;
    }
  /* User semantic actions sometimes alter yychar, and that requires
     that yytoken be updated with the new translation.  We take the
     approach of translating immediately before every use of yytoken.
     One alternative is translating here after every semantic action,
     but that translation would be missed if the semantic action invokes
     YYABORT, YYACCEPT, or YYERROR immediately after altering yychar or
     if it invokes YYBACKUP.  In the case of YYABORT or YYACCEPT, an
     incorrect destructor might then be invoked immediately.  In the
     case of YYERROR or YYBACKUP, subsequent parser actions might lead
     to an incorrect destructor call or verbose syntax error message
     before the lookahead is translated.  */
  YY_SYMBOL_PRINT ("-> $$ =", YY_CAST (yysymbol_kind_t, yyr1[yyn]), &yyval, &yyloc);

  YYPOPSTACK (yylen);
  yylen = 0;

  *++yyvsp = yyval;
  *++yylsp = yyloc;

  /* Now 'shift' the result of the reduction.  Determine what state
     that goes to, based on the state we popped back to and the rule
     number reduced by.  */
  {
    const int yylhs = yyr1[yyn] - YYNTOKENS;
    const int yyi = yypgoto[yylhs] + *yyssp;
    yystate = (0 <= yyi && yyi <= YYLAST && yycheck[yyi] == *yyssp
               ? yytable[yyi]
               : yydefgoto[yylhs]);
  }

  goto yynewstate;


/*--------------------------------------.
| yyerrlab -- here on detecting error.  |
`--------------------------------------*/
yyerrlab:
  /* Make sure we have latest lookahead translation.  See comments at
     user semantic actions for why this is necessary.  */
  yytoken = yychar == YYEMPTY ? YYSYMBOL_YYEMPTY : YYTRANSLATE (yychar);
  /* If not already recovering from an error, report this error.  */
  if (!yyerrstatus)
    {
      ++yynerrs;
      yyerror (&yylloc, scanner, ctx, YY_("syntax error"));
    }

  yyerror_range[1] = yylloc;
  if (yyerrstatus == 3)
    {
      /* If just tried and failed to reuse lookahead token after an
         error, discard it.  */

      if (yychar <= YYEOF)
        {
          /* Return failure if at end of input.  */
          if (yychar == YYEOF)
            YYABORT;
        }
      else
        {
          yydestruct ("Error: discarding",
                      yytoken, &yylval, &yylloc, scanner, ctx);
          yychar = YYEMPTY;
        }
    }

  /* Else will try to reuse lookahead token after shifting the error
     token.  */
  goto yyerrlab1;


/*---------------------------------------------------.
| yyerrorlab -- error raised explicitly by YYERROR.  |
`---------------------------------------------------*/
yyerrorlab:
  /* Pacify compilers when the user code never invokes YYERROR and the
     label yyerrorlab therefore never appears in user code.  */
  if (0)
    YYERROR;
  ++yynerrs;

  /* Do not reclaim the symbols of the rule whose action triggered
     this YYERROR.  */
  YYPOPSTACK (yylen);
  yylen = 0;
  YY_STACK_PRINT (yyss, yyssp);
  yystate = *yyssp;
  goto yyerrlab1;


/*-------------------------------------------------------------.
| yyerrlab1 -- common code for both syntax error and YYERROR.  |
`-------------------------------------------------------------*/
yyerrlab1:
  yyerrstatus = 3;      /* Each real token shifted decrements this.  */

  /* Pop stack until we find a state that shifts the error token.  */
  for (;;)
    {
      yyn = yypact[yystate];
      if (!yypact_value_is_default (yyn))
        {
          yyn += YYSYMBOL_YYerror;
          if (0 <= yyn && yyn <= YYLAST && yycheck[yyn] == YYSYMBOL_YYerror)
            {
              yyn = yytable[yyn];
              if (0 < yyn)
                break;
            }
        }

      /* Pop the current state because it cannot handle the error token.  */
      if (yyssp == yyss)
        YYABORT;

      yyerror_range[1] = *yylsp;
      yydestruct ("Error: popping",
                  YY_ACCESSING_SYMBOL (yystate), yyvsp, yylsp, scanner, ctx);
      YYPOPSTACK (1);
      yystate = *yyssp;
      YY_STACK_PRINT (yyss, yyssp);
    }

  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  *++yyvsp = yylval;
  YY_IGNORE_MAYBE_UNINITIALIZED_END

  yyerror_range[2] = yylloc;
  ++yylsp;
  YYLLOC_DEFAULT (*yylsp, yyerror_range, 2);

  /* Shift the error token.  */
  YY_SYMBOL_PRINT ("Shifting", YY_ACCESSING_SYMBOL (yyn), yyvsp, yylsp);

  yystate = yyn;
  goto yynewstate;


/*-------------------------------------.
| yyacceptlab -- YYACCEPT comes here.  |
`-------------------------------------*/
yyacceptlab:
  yyresult = 0;
  goto yyreturnlab;


/*-----------------------------------.
| yyabortlab -- YYABORT comes here.  |
`-----------------------------------*/
yyabortlab:
  yyresult = 1;
  goto yyreturnlab;


/*-----------------------------------------------------------.
| yyexhaustedlab -- YYNOMEM (memory exhaustion) comes here.  |
`-----------------------------------------------------------*/
yyexhaustedlab:
  yyerror (&yylloc, scanner, ctx, YY_("memory exhausted"));
  yyresult = 2;
  goto yyreturnlab;


/*----------------------------------------------------------.
| yyreturnlab -- parsing is finished, clean up and return.  |
`----------------------------------------------------------*/
yyreturnlab:
  if (yychar != YYEMPTY)
    {
      /* Make sure we have latest lookahead translation.  See comments at
         user semantic actions for why this is necessary.  */
      yytoken = YYTRANSLATE (yychar);
      yydestruct ("Cleanup: discarding lookahead",
                  yytoken, &yylval, &yylloc, scanner, ctx);
    }
  /* Do not reclaim the symbols of the rule whose action triggered
     this YYABORT or YYACCEPT.  */
  YYPOPSTACK (yylen);
  YY_STACK_PRINT (yyss, yyssp);
  while (yyssp != yyss)
    {
      yydestruct ("Cleanup: popping",
                  YY_ACCESSING_SYMBOL (+*yyssp), yyvsp, yylsp, scanner, ctx);
      YYPOPSTACK (1);
    }
#ifndef yyoverflow
  if (yyss != yyssa)
    YYSTACK_FREE (yyss);
#endif

  return yyresult;
}

#line 1471 "src/backend/parser/gram.y"


void
yyerror(YYLTYPE *loc, void *scanner, SpParseCtx *ctx, const char *message)
{
	(void) scanner;
	sp_set_error(ctx, loc ? loc->first_column : 0, message);
}

/*
 * simplepg_parse
 *		C ABI entry point called from Zig.  Parses a possibly
 *		multi-statement string; statements are appended to ctx via
 *		sp_add_stmt.  Returns 0 on success, nonzero on syntax error
 *		(details in ctx via sp_set_error).
 */
int
simplepg_parse(const char *sql, SpParseCtx *ctx)
{
	yyscan_t	scanner;
	struct SpScanExtra extra;
	int			rc;

	extra.ctx = ctx;
	extra.offset = 0;
	extra.dollar_tag = NULL;
	extra.strbuf = NULL;
	extra.strbuf_len = 0;
	extra.strbuf_cap = 0;
	extra.scan_err_pos = 0;
	extra.scan_err_msg = NULL;
	extra.comment_depth = 0;
	extra.token_start = 0;

	if (yylex_init_extra(&extra, &scanner) != 0)
		return 1;
	yy_scan_string(sql, scanner);
	rc = yyparse(scanner, ctx);
	yylex_destroy(scanner);
	free(extra.strbuf);
	free(extra.dollar_tag);
	if (extra.scan_err_msg != NULL)
	{
		sp_set_error(ctx, extra.scan_err_pos, extra.scan_err_msg);
		return 1;
	}
	return rc;
}
