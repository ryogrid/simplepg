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
#line 137 "gram.y"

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

#line 92 "generated/gram.tab.c"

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
  YYSYMBOL_OPERATOR = 203,                 /* OPERATOR  */
  YYSYMBOL_COLLATE = 204,                  /* COLLATE  */
  YYSYMBOL_205_ = 205,                     /* '<'  */
  YYSYMBOL_206_ = 206,                     /* '>'  */
  YYSYMBOL_207_ = 207,                     /* '='  */
  YYSYMBOL_208_ = 208,                     /* '+'  */
  YYSYMBOL_209_ = 209,                     /* '-'  */
  YYSYMBOL_210_ = 210,                     /* '*'  */
  YYSYMBOL_211_ = 211,                     /* '/'  */
  YYSYMBOL_212_ = 212,                     /* '%'  */
  YYSYMBOL_213_ = 213,                     /* '^'  */
  YYSYMBOL_UMINUS = 214,                   /* UMINUS  */
  YYSYMBOL_215_ = 215,                     /* '.'  */
  YYSYMBOL_216_ = 216,                     /* ';'  */
  YYSYMBOL_217_ = 217,                     /* '('  */
  YYSYMBOL_218_ = 218,                     /* ')'  */
  YYSYMBOL_219_ = 219,                     /* ','  */
  YYSYMBOL_220_ = 220,                     /* '['  */
  YYSYMBOL_221_ = 221,                     /* ']'  */
  YYSYMBOL_YYACCEPT = 222,                 /* $accept  */
  YYSYMBOL_stmt_list = 223,                /* stmt_list  */
  YYSYMBOL_stmt = 224,                     /* stmt  */
  YYSYMBOL_select_stmt = 225,              /* select_stmt  */
  YYSYMBOL_select_core = 226,              /* select_core  */
  YYSYMBOL_simple_select = 227,            /* simple_select  */
  YYSYMBOL_opt_distinct = 228,             /* opt_distinct  */
  YYSYMBOL_opt_all = 229,                  /* opt_all  */
  YYSYMBOL_target_list = 230,              /* target_list  */
  YYSYMBOL_target_el = 231,                /* target_el  */
  YYSYMBOL_opt_as_alias = 232,             /* opt_as_alias  */
  YYSYMBOL_opt_from_clause = 233,          /* opt_from_clause  */
  YYSYMBOL_from_list = 234,                /* from_list  */
  YYSYMBOL_table_ref = 235,                /* table_ref  */
  YYSYMBOL_joined_table = 236,             /* joined_table  */
  YYSYMBOL_join_type = 237,                /* join_type  */
  YYSYMBOL_opt_outer = 238,                /* opt_outer  */
  YYSYMBOL_opt_join_quals2 = 239,          /* opt_join_quals2  */
  YYSYMBOL_relation_expr = 240,            /* relation_expr  */
  YYSYMBOL_qualified_name = 241,           /* qualified_name  */
  YYSYMBOL_opt_alias_clause = 242,         /* opt_alias_clause  */
  YYSYMBOL_opt_col_aliases = 243,          /* opt_col_aliases  */
  YYSYMBOL_opt_where = 244,                /* opt_where  */
  YYSYMBOL_opt_group_clause = 245,         /* opt_group_clause  */
  YYSYMBOL_opt_having = 246,               /* opt_having  */
  YYSYMBOL_opt_sort_clause = 247,          /* opt_sort_clause  */
  YYSYMBOL_sort_list = 248,                /* sort_list  */
  YYSYMBOL_sort_by = 249,                  /* sort_by  */
  YYSYMBOL_opt_sort_dir = 250,             /* opt_sort_dir  */
  YYSYMBOL_opt_asc_desc = 251,             /* opt_asc_desc  */
  YYSYMBOL_opt_nulls_order = 252,          /* opt_nulls_order  */
  YYSYMBOL_opt_limit_clause = 253,         /* opt_limit_clause  */
  YYSYMBOL_insert_stmt = 254,              /* insert_stmt  */
  YYSYMBOL_opt_insert_cols = 255,          /* opt_insert_cols  */
  YYSYMBOL_insert_rest = 256,              /* insert_rest  */
  YYSYMBOL_values_list = 257,              /* values_list  */
  YYSYMBOL_opt_returning = 258,            /* opt_returning  */
  YYSYMBOL_update_stmt = 259,              /* update_stmt  */
  YYSYMBOL_set_list = 260,                 /* set_list  */
  YYSYMBOL_delete_stmt = 261,              /* delete_stmt  */
  YYSYMBOL_opt_using_clause = 262,         /* opt_using_clause  */
  YYSYMBOL_create_table_stmt = 263,        /* create_table_stmt  */
  YYSYMBOL_opt_temp = 264,                 /* opt_temp  */
  YYSYMBOL_opt_if_not_exists = 265,        /* opt_if_not_exists  */
  YYSYMBOL_opt_if_exists = 266,            /* opt_if_exists  */
  YYSYMBOL_opt_with_options = 267,         /* opt_with_options  */
  YYSYMBOL_table_elt_list = 268,           /* table_elt_list  */
  YYSYMBOL_table_elt = 269,                /* table_elt  */
  YYSYMBOL_column_def = 270,               /* column_def  */
  YYSYMBOL_col_constraint_list = 271,      /* col_constraint_list  */
  YYSYMBOL_col_constraint = 272,           /* col_constraint  */
  YYSYMBOL_table_constraint = 273,         /* table_constraint  */
  YYSYMBOL_opt_constraint_name = 274,      /* opt_constraint_name  */
  YYSYMBOL_create_index_stmt = 275,        /* create_index_stmt  */
  YYSYMBOL_opt_unique = 276,               /* opt_unique  */
  YYSYMBOL_opt_index_name = 277,           /* opt_index_name  */
  YYSYMBOL_opt_index_method = 278,         /* opt_index_method  */
  YYSYMBOL_index_params = 279,             /* index_params  */
  YYSYMBOL_index_elem = 280,               /* index_elem  */
  YYSYMBOL_drop_stmt = 281,                /* drop_stmt  */
  YYSYMBOL_qualified_name_list = 282,      /* qualified_name_list  */
  YYSYMBOL_opt_cascade_restrict = 283,     /* opt_cascade_restrict  */
  YYSYMBOL_alter_table_stmt = 284,         /* alter_table_stmt  */
  YYSYMBOL_alter_cmd_list = 285,           /* alter_cmd_list  */
  YYSYMBOL_alter_cmd = 286,                /* alter_cmd  */
  YYSYMBOL_opt_column = 287,               /* opt_column  */
  YYSYMBOL_createdb_stmt = 288,            /* createdb_stmt  */
  YYSYMBOL_opt_createdb_options = 289,     /* opt_createdb_options  */
  YYSYMBOL_def_list = 290,                 /* def_list  */
  YYSYMBOL_createdb_opt_list = 291,        /* createdb_opt_list  */
  YYSYMBOL_createdb_elem = 292,            /* createdb_elem  */
  YYSYMBOL_def_elem = 293,                 /* def_elem  */
  YYSYMBOL_def_name = 294,                 /* def_name  */
  YYSYMBOL_opt_equals = 295,               /* opt_equals  */
  YYSYMBOL_def_value = 296,                /* def_value  */
  YYSYMBOL_signed_iconst = 297,            /* signed_iconst  */
  YYSYMBOL_transaction_stmt = 298,         /* transaction_stmt  */
  YYSYMBOL_opt_work = 299,                 /* opt_work  */
  YYSYMBOL_opt_transaction_modes = 300,    /* opt_transaction_modes  */
  YYSYMBOL_transaction_mode_list = 301,    /* transaction_mode_list  */
  YYSYMBOL_transaction_mode = 302,         /* transaction_mode  */
  YYSYMBOL_iso_level = 303,                /* iso_level  */
  YYSYMBOL_copy_stmt = 304,                /* copy_stmt  */
  YYSYMBOL_opt_col_list = 305,             /* opt_col_list  */
  YYSYMBOL_copy_source = 306,              /* copy_source  */
  YYSYMBOL_copy_dest = 307,                /* copy_dest  */
  YYSYMBOL_opt_copy_options = 308,         /* opt_copy_options  */
  YYSYMBOL_copy_opt_list_legacy = 309,     /* copy_opt_list_legacy  */
  YYSYMBOL_copy_opt_legacy = 310,          /* copy_opt_legacy  */
  YYSYMBOL_vacuum_stmt = 311,              /* vacuum_stmt  */
  YYSYMBOL_opt_analyze_kw = 312,           /* opt_analyze_kw  */
  YYSYMBOL_opt_qualified_name_list = 313,  /* opt_qualified_name_list  */
  YYSYMBOL_truncate_stmt = 314,            /* truncate_stmt  */
  YYSYMBOL_opt_table_kw = 315,             /* opt_table_kw  */
  YYSYMBOL_opt_restart_identity = 316,     /* opt_restart_identity  */
  YYSYMBOL_variable_stmt = 317,            /* variable_stmt  */
  YYSYMBOL_opt_set_to = 318,               /* opt_set_to  */
  YYSYMBOL_var_name = 319,                 /* var_name  */
  YYSYMBOL_var_value_list = 320,           /* var_value_list  */
  YYSYMBOL_var_value = 321,                /* var_value  */
  YYSYMBOL_explain_stmt = 322,             /* explain_stmt  */
  YYSYMBOL_opt_explain_options = 323,      /* opt_explain_options  */
  YYSYMBOL_expr_list = 324,                /* expr_list  */
  YYSYMBOL_a_expr = 325,                   /* a_expr  */
  YYSYMBOL_qual_ColId = 326,               /* qual_ColId  */
  YYSYMBOL_b_expr = 327,                   /* b_expr  */
  YYSYMBOL_qual_Op = 328,                  /* qual_Op  */
  YYSYMBOL_operator_name = 329,            /* operator_name  */
  YYSYMBOL_primary_expr = 330,             /* primary_expr  */
  YYSYMBOL_columnref = 331,                /* columnref  */
  YYSYMBOL_func_expr = 332,                /* func_expr  */
  YYSYMBOL_func_name = 333,                /* func_name  */
  YYSYMBOL_opt_func_args = 334,            /* opt_func_args  */
  YYSYMBOL_func_args = 335,                /* func_args  */
  YYSYMBOL_case_expr = 336,                /* case_expr  */
  YYSYMBOL_case_when_list = 337,           /* case_when_list  */
  YYSYMBOL_opt_case_else = 338,            /* opt_case_else  */
  YYSYMBOL_typename = 339,                 /* typename  */
  YYSYMBOL_generic_typename = 340,         /* generic_typename  */
  YYSYMBOL_opt_tz = 341,                   /* opt_tz  */
  YYSYMBOL_opt_typmods = 342,              /* opt_typmods  */
  YYSYMBOL_typmod_list = 343,              /* typmod_list  */
  YYSYMBOL_opt_array_bounds = 344,         /* opt_array_bounds  */
  YYSYMBOL_column_list = 345,              /* column_list  */
  YYSYMBOL_ColId = 346,                    /* ColId  */
  YYSYMBOL_col_name_keyword = 347          /* col_name_keyword  */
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
#define YYFINAL  189
/* YYLAST -- Last index in YYTABLE.  */
#define YYLAST   6244

/* YYNTOKENS -- Number of terminals.  */
#define YYNTOKENS  222
/* YYNNTS -- Number of nonterminals.  */
#define YYNNTS  126
/* YYNRULES -- Number of rules.  */
#define YYNRULES  547
/* YYNSTATES -- Number of states.  */
#define YYNSTATES  948

/* YYMAXUTOK -- Last valid token kind.  */
#define YYMAXUTOK   460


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
       2,     2,     2,     2,     2,     2,     2,   212,     2,     2,
     217,   218,   210,   208,   219,   209,   215,   211,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,   216,
     205,   207,   206,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,   220,     2,   221,   213,     2,     2,     2,     2,     2,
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
     195,   196,   197,   198,   199,   200,   201,   202,   203,   204,
     214
};

#if YYDEBUG
/* YYRLINE[YYN] -- Source line where rule number YYN was defined.  */
static const yytype_int16 yyrline[] =
{
       0,   278,   278,   280,   281,   283,   288,   289,   290,   291,
     292,   293,   294,   295,   296,   297,   298,   299,   300,   301,
     302,   310,   316,   317,   320,   322,   324,   329,   333,   338,
     339,   343,   344,   345,   349,   350,   354,   356,   361,   362,
     363,   367,   368,   372,   373,   377,   379,   380,   382,   387,
     390,   393,   399,   400,   401,   402,   406,   407,   411,   413,
     416,   420,   421,   425,   427,   429,   434,   435,   436,   440,
     441,   445,   446,   450,   451,   455,   456,   460,   461,   465,
     466,   470,   475,   480,   481,   482,   486,   487,   488,   492,
     494,   496,   498,   500,   503,   511,   518,   519,   523,   525,
     531,   533,   535,   540,   541,   545,   551,   553,   558,   564,
     565,   573,   576,   582,   583,   584,   588,   589,   593,   594,
     598,   599,   600,   604,   605,   609,   610,   614,   619,   621,
     625,   628,   630,   633,   636,   639,   644,   647,   649,   654,
     655,   659,   666,   667,   671,   672,   676,   677,   681,   682,
     686,   688,   690,   695,   698,   701,   708,   709,   714,   715,
     716,   720,   725,   726,   730,   734,   738,   740,   745,   746,
     750,   755,   756,   757,   761,   762,   766,   767,   771,   776,
     778,   783,   784,   785,   786,   790,   791,   795,   796,   797,
     798,   799,   800,   804,   805,   806,   814,   816,   818,   820,
     822,   827,   828,   829,   833,   834,   838,   839,   844,   845,
     846,   847,   848,   852,   853,   854,   855,   859,   862,   868,
     869,   873,   874,   878,   879,   883,   884,   885,   890,   891,
     896,   898,   900,   902,   904,   907,   910,   913,   916,   921,
     923,   925,   927,   932,   933,   934,   935,   936,   940,   941,
     945,   951,   952,   953,   957,   958,   959,   963,   965,   967,
     969,   972,   974,   976,   978,   980,   983,   986,   989,   995,
     996,   997,  1001,  1002,  1015,  1016,  1020,  1021,  1022,  1023,
    1024,  1025,  1026,  1030,  1035,  1036,  1038,  1040,  1048,  1049,
    1053,  1054,  1056,  1058,  1060,  1062,  1064,  1066,  1068,  1070,
    1072,  1074,  1076,  1078,  1080,  1081,  1082,  1083,  1084,  1085,
    1086,  1089,  1092,  1095,  1098,  1101,  1104,  1106,  1108,  1110,
    1112,  1114,  1115,  1116,  1117,  1118,  1119,  1120,  1125,  1126,
    1128,  1137,  1138,  1139,  1140,  1145,  1146,  1147,  1148,  1149,
    1150,  1151,  1152,  1153,  1154,  1155,  1156,  1157,  1158,  1159,
    1160,  1161,  1163,  1174,  1175,  1176,  1180,  1181,  1182,  1183,
    1184,  1185,  1186,  1187,  1188,  1189,  1190,  1191,  1192,  1196,
    1197,  1198,  1199,  1200,  1201,  1202,  1203,  1204,  1205,  1206,
    1208,  1210,  1211,  1213,  1215,  1217,  1220,  1222,  1224,  1226,
    1228,  1230,  1232,  1235,  1238,  1244,  1246,  1249,  1252,  1257,
    1265,  1267,  1269,  1271,  1276,  1277,  1281,  1282,  1286,  1287,
    1291,  1293,  1298,  1300,  1305,  1306,  1314,  1315,  1317,  1319,
    1321,  1323,  1325,  1327,  1329,  1331,  1333,  1335,  1337,  1339,
    1341,  1344,  1346,  1348,  1354,  1356,  1358,  1360,  1362,  1364,
    1366,  1368,  1370,  1372,  1374,  1376,  1378,  1380,  1382,  1384,
    1386,  1391,  1392,  1393,  1397,  1398,  1402,  1404,  1409,  1411,
    1413,  1421,  1422,  1426,  1427,  1432,  1433,  1434,  1435,  1436,
    1437,  1438,  1439,  1440,  1441,  1442,  1443,  1444,  1445,  1446,
    1447,  1448,  1449,  1450,  1451,  1452,  1453,  1454,  1455,  1456,
    1457,  1458,  1459,  1460,  1461,  1462,  1463,  1464,  1465,  1466,
    1467,  1468,  1469,  1470,  1471,  1472,  1473,  1474,  1475,  1476,
    1477,  1478,  1479,  1480,  1481,  1482,  1483,  1484,  1485,  1486,
    1487,  1488,  1489,  1490,  1491,  1492,  1493,  1494,  1495,  1496,
    1497,  1498,  1499,  1500,  1501,  1502,  1503,  1504,  1505,  1506,
    1507,  1508,  1509,  1510,  1511,  1512,  1513,  1514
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
  "OIDS", "WRITE", "OPERATOR", "COLLATE", "'<'", "'>'", "'='", "'+'",
  "'-'", "'*'", "'/'", "'%'", "'^'", "UMINUS", "'.'", "';'", "'('", "')'",
  "','", "'['", "']'", "$accept", "stmt_list", "stmt", "select_stmt",
  "select_core", "simple_select", "opt_distinct", "opt_all", "target_list",
  "target_el", "opt_as_alias", "opt_from_clause", "from_list", "table_ref",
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
  "expr_list", "a_expr", "qual_ColId", "b_expr", "qual_Op",
  "operator_name", "primary_expr", "columnref", "func_expr", "func_name",
  "opt_func_args", "func_args", "case_expr", "case_when_list",
  "opt_case_else", "typename", "generic_typename", "opt_tz", "opt_typmods",
  "typmod_list", "opt_array_bounds", "column_list", "ColId",
  "col_name_keyword", YY_NULLPTR
};

static const char *
yysymbol_name (yysymbol_kind_t yysymbol)
{
  return yytname[yysymbol];
}
#endif

#define YYPACT_NINF (-826)

#define yypact_value_is_default(Yyn) \
  ((Yyn) == YYPACT_NINF)

#define YYTABLE_NINF (-456)

#define yytable_value_is_error(Yyn) \
  ((Yyn) == YYTABLE_NINF)

/* YYPACT[STATE-NUM] -- Index in YYTABLE of the portion describing
   STATE-NUM.  */
static const yytype_int16 yypact[] =
{
    1323,    61,    53,  -157,  5924,  4756,   108,   518,   111,   117,
      42,    42,    42,    42,  5924,    19,  6040,  6040,     2,   -10,
    4640,  4840,    20,    65,    56,    31,  -826,  -826,   313,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  1521,  5924,   899,   -62,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,   -57,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  5040,  -826,   -51,  -826,  6040,  6040,    29,
    -826,   -33,   -32,  5924,  6040,  -826,  -826,  -826,   156,   160,
     163,   123,   123,   123,   123,  -826,  -826,   240,  -826,  -826,
    -826,    -9,  -826,  -826,    17,    17,  4556,  6040,  -826,   -14,
    -826,  -826,  -826,  -826,  6040,  -826,  -826,  4556,  1323,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,   240,    60,  -826,
    1323,   218,   116,   116,   116,   191,  -826,  -826,  -826,  -826,
    2143,  1729,    69,    82,  -826,  -826,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,    91,   113,    21,   321,    21,  2143,
    2143,  -826,  1314,    13,  -826,  2950,  -826,  -826,  -826,   128,
    -826,  -111,   130,  -826,   121,  4359,   132,  6040,  6040,   329,
     155,  6040,   -33,   -33,  3754,  -826,  -826,  3754,  6040,  5040,
    5240,   308,   308,   308,   335,  6040,  6040,  6040,  6040,   230,
     253,  -107,  -826,  -826,   193,  -826,  6040,    34,  -826,  -826,
    -826,  -826,  -826,   125,  -826,  -117,  -826,  -826,  6040,   -58,
     134,  -826,  -826,   397,  -826,  2143,  -826,  -826,    56,    56,
      56,  1936,  2143,  -826,  4463,  2143,  3369,    47,  2143,    56,
    2143,  2143,    86,   420,  -826,   441,     9,     9,  1314,   201,
     770,  2647,  1521,   417,  -826,  1421,  2143,  2143,  2143,  6040,
    2143,  2143,    45,    40,   219,  2143,  2143,  2350,  -826,  -826,
     241,  5440,  2143,  2143,  2143,  2143,  2143,  2143,  2143,  2143,
    2143,  -826,  2143,  -826,  1106,  3462,  6040,    67,  -826,  2143,
    5440,  2143,   242,   155,  6040,  6040,  -826,   261,  3754,  3754,
    -826,  -826,  -826,  -826,  -826,  -826,   474,   477,  -826,  -826,
    -826,   267,  -826,  -826,   439,  6040,  -826,  6040,  -826,   287,
     444,  6040,  6040,  6040,  -826,   -96,   -96,  -826,   139,  -826,
       7,  -826,  -826,   240,   216,  -826,    33,    37,  6040,  4556,
    -826,  3961,  -826,   333,   338,   273,  -826,   191,   285,  -826,
    3968,   498,  -826,   498,  -826,  4174,  4188,  4202,    47,  2143,
    2143,   480,  4278,   309,   238,   741,  -826,   250,  -826,  -826,
      32,  -826,  -826,  2550,   314,   371,  -826,  5040,  -826,  2143,
     519,    76,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
     408,   330,   330,   330,   -82,  -826,  -826,  -826,   330,   330,
    -826,   330,  -826,  -826,  -826,   330,   330,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,   463,   463,   463,  -826,  4463,
    4445,   350,  2143,  2143,  2350,    92,  -826,  -826,  -826,  -826,
    1314,  1326,  1326,  2350,  2350,   709,  -826,  3043,  -826,  -826,
     358,   463,   463,   463,   278,   278,    84,    84,    84,     9,
     172,  2143,  2143,   379,  4359,   426,   416,  -826,   114,   260,
     618,  -826,   576,  4359,   281,  -826,  -826,    38,   458,   299,
    6040,   267,   267,  -826,  -826,  3754,  2647,   417,  6040,  -826,
    3961,   606,   466,   471,   640,  -826,  -826,  -826,  -826,  -826,
     526,    39,   478,  -826,   -83,   547,  -826,  -826,  -826,  -826,
    6040,  -826,  -826,   312,  -826,  -826,   312,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,
    2143,  -826,  -826,  -826,   532,  2143,  2143,  2143,   662,  4292,
    4359,  -826,  1421,  -826,  -826,  2143,  -826,    86,  2550,   490,
     371,   495,  2647,  2647,   664,   664,   664,  -826,   674,   675,
    -826,  4359,   710,   711,  6040,  -826,   510,   510,   510,   510,
     510,   510,   510,   510,  -826,  -826,  -826,  -826,   330,  -826,
     510,   510,   510,   442,  -826,   510,   442,   510,   510,   510,
    -826,  -826,   510,   510,   510,   510,   510,   510,  1314,  1326,
    1326,   930,  -826,  -826,  -826,  -826,   514,   322,    79,    79,
    1421,  2350,  2350,  2350,  2350,  5440,  2350,  2350,  2350,  2350,
    2350,  2350,  2350,  2350,  2350,  2350,  -826,  -826,  -826,  -826,
    -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,  -826,   515,
     520,  5640,   327,   336,  -826,  -826,  2143,  3552,  -826,  -826,
    1521,  -826,  -826,  6040,   417,  2143,  -826,  -826,  -826,   314,
     576,  -826,  -826,  5840,  5840,  5924,  -826,   123,  6040,    22,
    6040,   139,  -826,  -826,  -826,  -826,   521,   730,  -826,  -826,
    -826,   732,   733,   735,  -826,   588,  -826,   551,  -826,  -826,
    -826,   459,  -826,  4359,  4359,  4359,  -826,  2143,   523,  3249,
    -826,  5040,  5040,   371,   457,  -826,  -826,  -826,  -826,  2647,
    2647,  2143,  2143,  -826,   330,   510,    27,   510,   510,   510,
     510,  -826,   510,   600,   601,  -826,   510,  -826,   510,   510,
     527,   342,  2350,  -826,  -826,  -826,   947,   947,   947,    55,
    -826,   947,   947,   947,   339,   339,    85,    85,    85,    79,
     428,  -826,   380,  -826,  -826,  -826,  -826,  4359,  -826,  -826,
     525,   550,   576,  4359,  -826,   347,  -826,  -826,  -826,    81,
    1421,   363,   701,  6040,  -826,   718,   542,  -826,  -826,  4556,
    -826,  -826,  -826,  -826,  6040,  -826,  -826,  -826,  4359,  -826,
    -826,  -826,  -826,  2143,   543,  -826,   371,   457,   544,  4359,
    -826,   540,  -826,   510,   619,   621,   510,   510,  -826,  -826,
      55,   548,  2143,  -826,   502,  5840,   725,   554,   555,  -826,
     502,  6040,   556,   273,   558,  6040,   382,   549,  4359,  6040,
    -826,   510,  -826,  -826,  -826,  -826,  4359,   559,   566,  -826,
    -826,   560,  2143,  6040,    23,  -826,  -826,  2750,  -826,  6040,
     399,  -826,   406,  4556,  -826,  6040,  3265,   415,  -826,   500,
    2143,   424,  -826,   552,   -39,   432,  -826,  -826,   434,   437,
    -826,  -826,   729,   678,   572,  2350,  -826,  -826,  3281,   417,
    2750,  -826,  6040,  -826,  -826,  -826,  -826,  -826,  -826,  2143,
     984,   552,  -826,  -826,  -826,  3353,  -826,  -826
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
      17,    18,    19,    20,    29,     0,     0,     0,    28,   463,
     465,   466,   467,   468,   469,   470,   471,   472,   473,   474,
     475,   476,   477,   478,   479,   480,   481,   482,   483,   484,
     485,   486,   487,   488,   489,   490,   491,   492,   493,   494,
     495,   496,   497,   498,   499,   500,   501,   502,   503,   504,
     505,   506,   507,   508,   509,   510,   511,   512,   513,   514,
     516,   517,   518,   519,   520,   521,   522,   523,   524,   525,
     526,   527,   528,   529,   530,   531,   532,   533,   534,   535,
     536,   537,   538,   539,   540,   541,   542,   543,   544,   545,
     546,   547,   515,    68,    61,    63,   464,     0,     0,   486,
     513,   271,   272,     0,     0,   142,   113,   114,     0,     0,
       0,   119,   119,   119,   119,   202,   201,   205,   198,   200,
     199,   220,   243,   244,   247,   247,     0,   249,   156,   248,
     241,   242,   251,   252,     0,   285,   286,     0,     0,   264,
     263,   262,   261,   265,   268,   266,   267,   205,     0,     1,
       3,     0,    33,    33,    33,    94,   372,   371,   370,   376,
       0,     0,     0,     0,   385,   386,   387,   388,   389,   390,
     391,   373,   374,   375,     0,     0,   483,   485,   486,     0,
       0,    37,     0,    42,    34,    40,   290,   369,   377,     0,
     381,   395,    97,   102,     0,   288,     0,     0,     0,     0,
      70,     0,   271,   271,     0,   270,   269,     0,     0,    68,
     173,   117,   117,   117,     0,     0,     0,     0,     0,     0,
       0,     0,   211,   196,   204,   206,     0,     0,   246,   245,
     182,   183,   184,     0,   174,   186,   181,   240,     0,   256,
       0,   283,   197,    78,     4,     0,    31,    32,     0,     0,
       0,     0,     0,    21,   293,     0,     0,   415,     0,     0,
       0,     0,     0,     0,   393,     0,   328,   327,     0,     0,
       0,     0,     0,    72,   353,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   296,   297,
       0,   515,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    36,     0,    39,   407,     0,     0,     0,   100,     0,
       0,     0,     0,    70,     0,     0,    67,    64,     0,     0,
     276,   278,   193,   282,   280,   281,     0,     0,   277,   260,
     279,   257,   274,   273,   110,     0,   170,   172,   176,   186,
       0,     0,     0,   145,   118,   160,   160,   155,     0,   212,
       0,   209,   210,     0,     0,   461,     0,     0,   249,     0,
     185,     0,   157,     0,     0,   160,   284,    94,    77,    79,
      85,    24,    25,    26,    90,    89,    91,     0,   415,     0,
       0,     0,     0,     0,     0,     0,   456,     0,   392,   394,
      78,   379,   378,     0,    41,    43,    46,    68,    35,     0,
      74,   455,   460,   460,   460,   460,   460,   460,   460,   460,
       0,   455,   455,   455,   455,   460,   460,   460,   455,   455,
     460,   455,   460,   460,   460,   455,   455,   460,   460,   460,
     460,   460,   460,   329,   416,   308,   309,   305,    38,   292,
     291,     0,     0,     0,     0,     0,   298,   300,   294,   302,
       0,   316,   318,     0,     0,     0,   335,     0,   333,   330,
     331,   306,   307,   304,   321,   322,   323,   324,   325,   326,
     320,     0,     0,     0,   408,     0,   406,   397,   396,     0,
       0,    98,   104,   289,     0,    62,    66,    42,     0,     0,
       0,   258,   259,   194,   195,     0,     0,    72,   171,   177,
       0,     0,     0,     0,     0,   144,   158,   159,   153,   154,
     169,   169,   161,   162,     0,     0,   216,   208,   207,   219,
       0,   222,   221,   227,   224,   223,   227,   239,   175,   187,
     192,   190,   191,   179,   188,   189,   255,   254,   250,    23,
       0,    83,    84,    81,    88,     0,     0,     0,     0,     0,
     414,   411,     0,   380,   383,     0,   454,     0,     0,     0,
       0,    46,     0,     0,    57,    57,    57,    52,     0,     0,
      45,    71,     0,    76,     0,   460,   417,   418,   420,   419,
     436,   437,   438,   421,   460,   460,   460,   460,   455,   460,
     429,   424,   439,   453,   460,   432,   453,   442,   443,   444,
     460,   460,   449,   445,   446,   447,   448,   450,     0,   317,
     319,     0,   299,   301,   295,   303,     0,     0,   350,   349,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   356,   360,   361,   362,
     358,   359,   357,   363,   364,   365,   366,   367,   368,     0,
       0,     0,     0,     0,   401,   400,     0,     0,    96,    99,
       0,    95,   101,     0,    72,     0,    69,    65,   275,   109,
     104,   178,   116,   140,   140,     0,   168,   119,     0,     0,
       0,     0,   213,   214,   215,   462,     0,     0,   230,   231,
     233,     0,     0,     0,   232,     0,   217,   226,   228,   218,
      80,     0,    82,    92,    93,   412,   410,     0,     0,     0,
     457,    68,    68,    44,    60,    56,    53,    54,    55,     0,
       0,     0,     0,    27,   455,   434,     0,   422,   423,   428,
     425,   460,   426,     0,     0,   460,   431,   460,   440,   441,
       0,     0,     0,   314,   312,   351,   340,   341,   337,   310,
     352,   338,   339,   336,   343,   344,   345,   346,   347,   348,
     342,   354,     0,   334,   332,   403,   402,   409,   399,   398,
     103,     0,   104,   106,   108,     0,   123,   125,   126,     0,
       0,     0,   147,     0,   139,     0,     0,   166,   163,     0,
     237,   234,   235,   236,     0,   229,    86,    87,   413,   382,
     384,    48,    47,     0,     0,    51,    50,    60,    73,    75,
     460,     0,   458,   427,     0,     0,   430,   433,   315,   313,
     311,     0,     0,   105,   122,   140,     0,     0,     0,   129,
     122,     0,     0,   160,     0,     0,     0,   238,    58,     0,
      49,   435,   459,   451,   452,   355,   107,     0,     0,   112,
     124,     0,     0,     0,   140,   111,   146,     0,   167,     0,
       0,   225,     0,     0,   121,     0,     0,     0,   128,     0,
       0,     0,   148,    85,    85,     0,   165,    59,     0,     0,
     138,   137,     0,     0,     0,     0,   133,   131,     0,    72,
       0,   152,     0,   150,   164,   120,   136,   132,   130,     0,
     134,    85,   141,   149,   405,     0,   151,   135
};

/* YYPGOTO[NTERM-NUM].  */
static const yytype_int16 yypgoto[] =
{
    -826,  -826,  -104,  -178,   -18,  -826,  -826,   464,    90,   479,
    -826,   265,   258,  -342,  -405,  -826,    58,   -50,     0,   264,
    -246,   445,  -518,  -826,  -826,   512,  -826,   221,  -805,  -826,
    -826,   389,  -826,  -826,  -826,  -826,  -675,  -826,  -826,  -826,
    -826,  -826,  -826,   425,  -145,   -61,    96,   -54,    93,  -826,
    -826,  -826,  -519,  -826,  -826,  -826,  -826,  -826,  -118,  -826,
    -131,  -375,  -826,  -826,    95,   263,  -826,  -826,  -175,   446,
    -343,   418,  -826,   447,   280,  -263,  -826,   115,   631,  -826,
     429,  -826,  -826,  -826,  -826,  -826,   257,  -826,    87,  -826,
     517,   -12,  -826,  -826,  -826,  -826,   443,    77,   332,  -224,
    -826,  -826,  -274,   -16,   164,  -444,  -345,    26,  -305,  -826,
    -825,  -826,  -826,   183,  -826,   545,   421,  -571,  -826,   202,
     -52,  -826,   159,  -331,    -4,  -826
};

/* YYDEFGOTO[NTERM-NUM].  */
static const yytype_int16 yydefgoto[] =
{
       0,    25,    26,    27,    28,    29,    45,   288,   223,   224,
     341,   313,   434,   435,   436,   609,   756,   845,   437,   134,
     239,   356,   440,   613,   763,   195,   408,   409,   583,   584,
     742,   293,    30,   347,   522,    48,   701,    31,   527,    32,
     537,    33,   149,   381,   255,   889,   815,   816,   817,   894,
     908,   818,   819,    34,   150,   544,   872,   911,   912,    35,
     169,   548,    36,   552,   553,   717,    37,   376,   273,   377,
     378,   274,   275,   401,   573,   368,    38,   157,   263,   264,
     265,   557,    39,   267,   563,   566,   736,   737,   738,    40,
     167,   170,    41,   174,   405,    42,   247,   141,   371,   372,
      43,   178,   234,   235,   499,   495,   342,   689,   226,   227,
     228,   229,   515,   516,   230,   297,   421,   473,   474,   775,
     303,   427,   616,   394,   231,   136
};

/* YYTABLE[YYPACT[STATE-NUM]] -- What to do in state STATE-NUM.  If
   positive, shift that token.  If negative, reduce the rule whose
   number is the opposite.  If YYTABLE_NINF, syntax error.  */
static const yytype_int16 yytable[] =
{
     135,   142,   280,   374,   133,   171,   188,   256,   257,   258,
     135,   549,   135,   135,   161,   519,   142,   142,   315,   710,
     369,   748,   496,  -127,   529,  -455,   424,   311,   601,   225,
     578,   189,   719,   851,   539,   814,   172,   561,   175,   426,
     651,   564,   135,   279,   309,   183,   232,   245,   396,   658,
     659,   191,   311,   628,   192,   193,   194,   581,   582,   403,
      47,   825,   391,   314,   660,   162,   163,   162,   163,     1,
     546,   547,   913,   164,   281,   164,   722,   524,  -140,   723,
       1,    46,   192,   193,   194,     3,   284,    44,   660,   785,
     400,   600,   362,   315,   660,   392,     3,   180,   182,   718,
     826,  -180,  -180,   485,   345,   913,  -404,   404,   931,   933,
     481,   482,   483,   184,   397,   718,   419,  -140,   420,   484,
     866,   423,   143,   278,   385,   386,   158,   159,   160,   240,
     309,   155,   156,   142,   142,   302,   946,   863,   574,   135,
     250,   286,   287,   249,   520,   151,   152,   486,   487,   488,
     675,   154,   153,   176,   187,   277,   867,   236,   489,   868,
     237,   278,   276,   135,   241,   554,   305,   555,   556,   521,
     135,   173,   244,   276,   246,   550,   932,   551,  -404,   496,
     165,   315,   165,   248,   294,   296,   812,   562,   496,   496,
     251,   610,   565,   601,   252,   539,   185,   186,   253,   652,
     653,   654,   254,   306,   307,   278,   310,   177,   266,   716,
     655,   291,   292,   350,   242,   243,   657,   786,   787,   788,
     789,   343,   791,   792,   793,   794,   795,   796,   797,   798,
     799,   800,   312,   135,   353,   285,   166,   357,   302,  -127,
     370,  -127,  -127,   370,   373,   240,   379,   190,   852,   869,
     283,   135,   135,   387,   135,   599,   600,   703,   330,   665,
     753,   754,   395,   669,   670,   671,   672,   673,   674,   410,
     411,   412,   413,    24,   135,   415,   416,   574,   283,   417,
     168,   168,   422,   665,    24,   425,   298,   315,   350,   665,
     430,   614,   310,   302,   366,   367,   225,   340,   674,   299,
     475,   476,   477,   259,   479,   480,   675,   135,   300,   491,
     492,   708,   656,   675,   675,   478,   501,   502,   503,   504,
     505,   506,   507,   508,   509,   304,   510,   500,   514,   697,
     301,  -405,   191,   523,   750,   192,   193,   194,   860,   348,
     349,   518,   395,   398,   399,   344,   500,   346,   660,   351,
     528,   395,   406,   399,   370,   370,   496,   496,   496,   496,
     354,   496,   496,   496,   496,   496,   496,   496,   496,   496,
     496,   379,   355,   379,   781,   909,   350,   135,   135,   545,
     335,   336,   337,   338,   339,   340,   567,   380,   676,   615,
     677,   678,   679,   726,   135,   276,   260,   575,   261,   625,
     626,   627,   629,   589,   590,   389,   633,   634,   384,   636,
     390,   942,   393,   640,   641,   262,   191,   846,   847,   431,
     599,   727,   603,   611,   428,   604,   605,   606,   607,   135,
     608,   168,   439,   240,   559,   560,   490,   660,   168,   546,
     547,   675,   675,   675,   675,   429,   675,   675,   675,   675,
     675,   675,   675,   675,   675,   675,   594,   349,   497,   728,
     525,   729,   730,   731,   732,   733,   649,   650,   596,   597,
     780,   314,   315,  -456,  -456,  -456,   530,   496,   698,   560,
     533,   940,   350,   534,   734,   735,   535,   848,   337,   338,
     339,   340,   536,   690,   400,   514,   514,   576,   898,   702,
     349,   352,   577,   877,   580,   841,   842,   541,   603,   843,
     844,   604,   605,   606,   607,   675,   608,   706,   560,   168,
     168,   193,   388,   773,   774,   591,   707,   593,   324,   325,
     326,   370,   135,   602,   379,   612,   575,   327,   624,   922,
     784,   349,   402,   665,   900,   805,   696,   302,   902,   671,
     672,   673,   674,  -143,   806,   696,   725,   836,   837,   144,
     859,   349,   907,   923,   410,   864,   865,   648,   915,   743,
     744,   745,   823,   691,   919,   924,   771,   925,   926,   749,
     430,   870,   865,   887,   888,   680,   681,   682,   683,   684,
     685,   686,   687,   688,   135,   675,   145,   694,   135,   135,
     901,   399,   617,   618,   619,   620,   621,   622,   623,   927,
     764,   146,   147,   148,   630,   631,   632,   916,   560,   635,
     496,   637,   638,   639,   917,   560,   642,   643,   644,   645,
     646,   647,   665,   921,   560,   696,   669,   670,   671,   672,
     673,   674,   929,   930,   695,   542,   543,   699,   581,   582,
     934,   560,   935,   399,   876,   936,   560,   289,   290,   700,
     727,   500,   168,   757,   758,   705,   330,   350,  -456,  -456,
    -456,   335,   336,   337,   338,   339,   340,   382,   383,   712,
     807,   268,   269,   713,   225,   358,   359,   804,   714,   813,
     531,   532,   715,   809,   692,   693,   716,   721,   728,   811,
     729,   730,   731,   732,   733,   724,   741,   746,   751,   820,
     820,   135,   850,   752,   824,   822,   820,   314,   660,   661,
     662,   663,   755,   734,   735,   759,   760,   761,   918,   762,
     766,   838,   783,   801,   830,   802,   831,   832,   829,   833,
     834,   839,   854,   855,   312,   858,   849,   240,   240,   314,
     315,   316,   317,   318,   871,   135,   135,   862,   874,   875,
     879,   882,   883,   349,   884,   891,   885,   904,   560,   937,
     664,   892,   893,   897,   765,   899,   903,   905,   314,   315,
     316,   317,   318,   767,   768,   769,   770,   938,   772,   939,
     810,   438,   704,   776,   709,   407,   579,   880,   526,   778,
     779,   740,   320,   321,   322,   323,   324,   325,   326,   895,
     821,   890,   943,   827,   720,   327,   828,   568,   282,   873,
     711,   538,   558,   739,   835,   276,   540,   878,   861,   790,
     395,   320,   321,   322,   323,   324,   325,   326,   777,   588,
       0,   418,     0,     0,   327,     0,   886,     0,     0,     0,
       0,   328,   329,     0,     0,     0,     0,     0,     0,     0,
       0,   820,     0,     0,     0,     0,     0,   896,     0,     0,
       0,   395,     0,     0,     0,   395,   906,     0,     0,     0,
     328,   329,     0,     0,     0,     0,     0,     0,     0,   395,
       0,     0,     0,   914,   928,   395,     0,     0,     0,   276,
       0,   395,    49,   196,   197,   198,   199,     0,     0,     0,
       0,     0,   330,   665,   666,   667,   668,   669,   670,   671,
     672,   673,   674,   945,     0,     0,   914,     0,   944,     0,
     853,     0,     0,     0,   856,     0,   857,     0,   314,   660,
     661,   662,   663,     0,   330,   350,   332,   333,   334,   335,
     336,   337,   338,   339,   340,   314,   660,  -456,  -456,  -456,
     595,     0,   200,     0,     0,     0,     0,   201,     0,     0,
       0,   202,   203,   330,   350,   332,   333,   334,   335,   336,
     337,   338,   339,   340,     0,     0,     0,     0,   432,     0,
       0,   782,   314,   660,   661,   662,   663,     0,     0,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,   881,
       0,     0,     0,     0,     0,     0,     0,     0,   214,   215,
      50,    51,    52,    53,    54,    55,    56,    57,    58,    59,
      60,    61,    62,    63,    64,    65,    66,    67,   216,    69,
     217,   218,    72,    73,    74,    75,    76,    77,    78,    79,
      80,    81,    82,    83,    84,    85,    86,    87,    88,    89,
      90,    91,    92,    93,    94,    95,    96,    97,   140,    99,
     100,   101,   102,   103,   104,   105,   106,   107,   108,   109,
     110,   111,   112,   113,   114,   115,   116,   117,   118,   119,
     120,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,     0,   132,     0,     0,     0,   219,   220,    49,
     196,   197,   198,   199,     0,     0,   222,   233,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   511,   512,   330,   665,   666,   667,   668,   669,   670,
     671,   672,   673,   674,     0,     0,     0,     0,     0,     0,
     330,   665,  -456,  -456,  -456,   669,   670,   671,   672,   673,
     674,     0,     0,     0,     0,     0,     0,     0,     0,   200,
       0,     0,     0,     0,   201,     0,     0,     0,   202,   203,
       0,     0,     0,     0,     0,     0,     0,   330,   665,   666,
     667,   668,   669,   670,   671,   672,   673,   674,     0,     0,
       0,     0,     0,     0,     0,     0,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   214,   215,    50,    51,    52,
      53,    54,    55,    56,    57,    58,    59,    60,    61,    62,
      63,    64,    65,    66,    67,   216,    69,   217,   218,    72,
      73,    74,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,    85,    86,    87,    88,    89,    90,    91,    92,
      93,    94,    95,    96,    97,   140,    99,   100,   101,   102,
     103,   104,   105,   106,   107,   108,   109,   110,   111,   112,
     113,   114,   115,   116,   117,   118,   119,   120,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,     0,
     132,     0,     0,     0,   219,   220,   513,    49,   196,   197,
     198,   199,     0,   222,     0,     0,     0,     1,     0,     0,
       0,     0,     0,     0,   314,   315,     1,     0,     0,     0,
       0,     0,     0,     3,     0,     0,     0,     0,     0,     0,
       2,     0,     3,     4,     5,     6,     7,     0,     0,     8,
       9,     0,     0,     0,     0,    10,    11,    12,    13,    14,
      15,    16,    17,    18,     0,     0,     0,   200,     0,     0,
       0,     0,   201,     0,     0,     0,   202,   203,     0,     0,
       0,  -456,  -456,  -456,     0,     0,     0,     0,     0,     0,
    -456,     0,     0,     0,     0,     0,     0,    19,    20,    21,
      22,    23,     0,     0,   204,   205,   206,   207,   208,   209,
     210,   211,   212,   213,   441,     0,     0,     0,     0,     0,
       0,     0,     0,   214,   215,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63,    64,
      65,    66,    67,   216,    69,   217,   218,    72,    73,    74,
      75,    76,    77,    78,    79,    80,    81,    82,    83,    84,
      85,    86,    87,    88,    89,    90,    91,    92,    93,    94,
      95,    96,    97,   140,    99,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,   110,   111,   112,   113,   114,
     115,   116,   117,   118,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,     0,   132,     0,
       0,     0,   219,   220,    49,   196,   197,   198,   199,   330,
     350,   308,     0,     0,   335,   336,   337,   338,   339,   340,
      24,     0,   442,   443,   444,   445,   446,   447,   448,   449,
     450,     0,   451,   452,   453,   454,     0,   455,   456,   457,
     458,   459,   460,   461,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   200,     0,     0,     0,     0,   201,
       0,     0,     0,   202,   203,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   462,   463,   464,   465,
     466,   467,   468,   469,   470,   471,   472,     0,     0,     0,
       0,   204,   205,   206,   207,   208,   209,   210,   211,   212,
     213,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     214,   215,    50,    51,    52,    53,    54,    55,    56,    57,
      58,    59,    60,    61,    62,    63,    64,    65,    66,    67,
     216,    69,   217,   218,    72,    73,    74,    75,    76,    77,
      78,    79,    80,    81,    82,    83,    84,    85,    86,    87,
      88,    89,    90,    91,    92,    93,    94,    95,    96,    97,
     140,    99,   100,   101,   102,   103,   104,   105,   106,   107,
     108,   109,   110,   111,   112,   113,   114,   115,   116,   117,
     118,   119,   120,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,     0,   132,     0,     0,     0,   219,
     220,   221,    49,   196,   197,   198,   199,     0,   222,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   200,     0,     0,     0,     0,   201,   295,     0,
       0,   202,   203,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   214,   215,
      50,    51,    52,    53,    54,    55,    56,    57,    58,    59,
      60,    61,    62,    63,    64,    65,    66,    67,   216,    69,
     217,   218,    72,    73,    74,    75,    76,    77,    78,    79,
      80,    81,    82,    83,    84,    85,    86,    87,    88,    89,
      90,    91,    92,    93,    94,    95,    96,    97,   140,    99,
     100,   101,   102,   103,   104,   105,   106,   107,   108,   109,
     110,   111,   112,   113,   114,   115,   116,   117,   118,   119,
     120,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,     0,   132,     0,     0,     0,   219,   220,    49,
     196,   197,   198,   199,     0,     0,   222,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   414,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   200,
       0,     0,     0,     0,   201,     0,     0,     0,   202,   203,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   214,   215,    50,    51,    52,
      53,    54,    55,    56,    57,    58,    59,    60,    61,    62,
      63,    64,    65,    66,    67,   216,    69,   217,   218,    72,
      73,    74,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,    85,    86,    87,    88,    89,    90,    91,    92,
      93,    94,    95,    96,    97,   140,    99,   100,   101,   102,
     103,   104,   105,   106,   107,   108,   109,   110,   111,   112,
     113,   114,   115,   116,   117,   118,   119,   120,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,     0,
     132,     0,     0,     0,   219,   220,    49,   196,   197,   198,
     199,     0,     0,   222,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   200,     0,     0,     0,
       0,   201,     0,     0,     0,   202,   203,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   204,   205,   206,   207,   208,   209,   210,
     211,   212,   213,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   214,   215,    50,    51,    52,    53,    54,    55,
      56,    57,    58,    59,    60,    61,    62,    63,    64,    65,
      66,    67,   216,    69,   217,   218,    72,    73,    74,    75,
      76,    77,    78,    79,    80,    81,    82,    83,    84,    85,
      86,    87,    88,    89,    90,    91,    92,    93,    94,    95,
      96,    97,   140,    99,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,   110,   111,   112,   113,   114,   115,
     116,   117,   118,   119,   120,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,     0,   132,     0,     0,
       0,   219,   220,    49,   196,   197,   198,   199,     0,     0,
     222,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   201,     0,
       0,     0,   202,   203,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     204,   205,   206,   207,   208,   209,   210,   211,   212,   213,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   214,
     215,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,   216,
      69,   217,   218,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,   493,   494,
       0,     0,     0,     1,     0,     0,     0,   222,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     3,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
      49,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,    98,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   598,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,    98,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
       0,   132,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   433,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,   314,   315,
     316,   317,   318,     0,     0,     0,     0,   910,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     319,   320,   321,   322,   323,   324,   325,   326,     0,     0,
       0,     0,     0,     0,   327,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,    49,     0,     0,     0,
       0,   676,     0,   677,   678,   679,     0,     0,     0,     0,
     328,   329,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,   330,   331,   332,   333,   334,   335,   336,
     337,   338,   339,   340,    50,    51,    52,    53,    54,    55,
      56,    57,    58,    59,    60,    61,    62,    63,    64,    65,
      66,    67,    68,    69,    70,    71,    72,    73,    74,    75,
      76,    77,    78,    79,    80,    81,    82,    83,    84,    85,
      86,    87,    88,    89,    90,    91,    92,    93,    94,    95,
      96,    97,   140,    99,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,   110,   111,   112,   113,   114,   115,
     116,   117,   118,   119,   120,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,     0,   132,   680,   681,
     682,   683,   684,   685,   686,   687,   688,   314,   315,   316,
     317,   318,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   314,   315,   316,   317,   318,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   314,
     315,   316,   317,   318,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     320,   321,   322,   323,   324,   325,   326,     0,     0,     0,
       0,     0,     0,   327,     0,     0,   320,   321,   322,   323,
     324,   325,   326,     0,     0,     0,     0,     0,     0,   327,
       0,     0,   320,   321,   322,   323,   324,   325,   326,     0,
       0,     0,     0,     0,     0,   327,     0,     0,     0,   328,
     329,   314,   315,   316,   317,   318,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   328,   329,   314,   315,   316,
     317,   318,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   328,   329,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   320,   321,   322,   323,   324,   325,
     326,     0,     0,     0,     0,     0,     0,   327,     0,     0,
     320,   321,   322,   323,   324,   325,   326,     0,   295,     0,
       0,     0,     0,   327,     0,     0,     0,     0,     0,     0,
       0,     0,   330,   350,   332,   333,   334,   335,   336,   337,
     338,   339,   340,   328,   329,    49,     0,   840,   330,   350,
     332,   333,   334,   335,   336,   337,   338,   339,   340,   328,
     329,     0,     0,   920,   330,   350,   332,   333,   334,   335,
     336,   337,   338,   339,   340,     0,     0,     0,     0,   941,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,    49,   330,   350,   332,   333,
     334,   335,   336,   337,   338,   339,   340,     0,     0,     0,
       0,   947,   330,   350,   332,   333,   334,   335,   336,   337,
     338,   339,   340,    50,    51,    52,    53,    54,    55,    56,
      57,    58,    59,    60,    61,    62,    63,    64,    65,    66,
      67,    68,    69,    70,    71,    72,    73,    74,    75,    76,
      77,    78,    79,    80,    81,    82,    83,    84,    85,    86,
      87,    88,    89,    90,    91,    92,    93,    94,    95,    96,
      97,   140,    99,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,   110,   111,   112,   113,   114,   115,   116,
     117,   118,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,     0,   132,     0,     0,     0,
       0,     0,   517,    50,    51,    52,    53,    54,    55,    56,
      57,    58,    59,    60,    61,    62,    63,    64,    65,    66,
      67,    68,    69,    70,    71,    72,    73,    74,    75,    76,
      77,    78,    79,    80,    81,    82,    83,    84,    85,    86,
      87,    88,    89,    90,    91,    92,    93,    94,    95,    96,
      97,   140,    99,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,   110,   111,   112,   113,   114,   115,   116,
     117,   118,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,     0,   132,    49,   360,   361,
     362,     0,   808,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   363,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   364,   365,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63,    64,
      65,    66,    67,    68,    69,    70,    71,    72,    73,    74,
      75,    76,    77,    78,    79,    80,    81,    82,    83,    84,
      85,    86,    87,    88,    89,    90,    91,    92,    93,    94,
      95,    96,    97,   140,    99,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,   110,   111,   112,   113,   114,
     115,   116,   117,   118,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,     0,   132,     0,
       0,     0,   366,   367,    49,   569,     0,   362,     0,     0,
       0,     0,     0,     0,     0,     0,   314,   315,   316,   317,
     318,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   570,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   320,
     321,   322,   323,   324,   325,   326,     0,     0,     0,     0,
       0,     0,   327,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   581,   582,     0,     0,   571,   572,
       0,     0,     0,     0,     0,     0,     0,     0,   328,   329,
       0,     0,    50,    51,    52,    53,    54,    55,    56,    57,
      58,    59,    60,    61,    62,    63,    64,    65,    66,    67,
      68,    69,    70,    71,    72,    73,    74,    75,    76,    77,
      78,    79,    80,    81,    82,    83,    84,    85,    86,    87,
      88,    89,    90,    91,    92,    93,    94,    95,    96,    97,
     140,    99,   100,   101,   102,   103,   104,   105,   106,   107,
     108,   109,   110,   111,   112,   113,   114,   115,   116,   117,
     118,   119,   120,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,     0,   132,     0,     0,     0,   366,
     367,   330,   350,   332,   333,   334,   335,   336,   337,   338,
     339,   340,   314,   315,   316,   317,   318,     0,     0,     0,
       0,     0,     0,     0,     0,   585,   314,   315,   316,   317,
     318,     0,     0,     0,     0,     0,     0,     0,   586,     0,
     314,   315,   316,   317,   318,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   320,   321,   322,   323,   324,
     325,   326,     0,     0,     0,     0,     0,     0,   327,   320,
     321,   322,   323,   324,   325,   326,     0,     0,     0,     0,
       0,     0,   327,   320,   321,   322,   323,   324,   325,   326,
       0,     0,   587,     0,     0,     0,   327,     0,     0,     0,
       0,     0,     0,     0,   328,   329,   314,   315,   316,   317,
     318,     0,     0,     0,     0,     0,     0,     0,   328,   329,
     314,   315,   316,   317,   318,     0,     0,     0,     0,     0,
       0,     0,   328,   329,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   592,   320,
     321,   322,   323,   324,   325,   326,     0,     0,     0,     0,
       0,     0,   327,   320,   321,   322,   323,   324,   325,   326,
       0,     0,   747,     0,     0,     0,   327,   314,   315,   316,
     317,   318,     0,     0,     0,     0,     0,   330,   350,   332,
     333,   334,   335,   336,   337,   338,   339,   340,   328,   329,
       0,   330,   350,   332,   333,   334,   335,   336,   337,   338,
     339,   340,   328,   329,     0,   330,   350,   332,   333,   334,
     335,   336,   337,   338,   339,   340,     0,     0,     0,     0,
     320,   321,   322,   323,   324,   325,   326,     0,     0,     0,
       0,     0,     0,   327,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   314,   315,   316,   317,   318,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   328,
     329,   314,   315,   316,   317,   318,     0,     0,     0,     0,
       0,   330,   350,   332,   333,   334,   335,   336,   337,   338,
     339,   340,     0,     0,     0,   330,   350,   332,   333,   334,
     335,   336,   337,   338,   339,   340,   320,     0,   322,   323,
     324,   325,   326,     0,     0,     0,     0,     0,     0,   327,
       0,     0,     0,     0,     0,     0,   322,   323,   324,   325,
     326,     0,     0,     0,     0,     0,     0,   327,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   328,   329,     0,     0,    49,
       0,     0,   330,   350,   332,   333,   334,   335,   336,   337,
     338,   339,   340,   328,   329,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   270,   271,     0,     0,     0,     0,
       0,     0,   272,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,    49,     0,     0,     0,     0,   330,   350,
     332,   333,   334,   335,   336,   337,   338,   339,   340,     0,
       0,     0,     0,     0,     0,   179,   330,   350,   332,   333,
     334,   335,   336,   337,   338,   339,   340,    50,    51,    52,
      53,    54,    55,    56,    57,    58,    59,    60,    61,    62,
      63,    64,    65,    66,    67,    68,    69,    70,    71,    72,
      73,    74,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,    85,    86,    87,    88,    89,    90,    91,    92,
      93,    94,    95,    96,    97,   140,    99,   100,   101,   102,
     103,   104,   105,   106,   107,   108,   109,   110,   111,   112,
     113,   114,   115,   116,   117,   118,   119,   120,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,    49,
     132,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,   137,   138,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   181,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,    50,    51,    52,
      53,    54,    55,    56,    57,    58,    59,    60,    61,    62,
      63,    64,    65,    66,    67,    68,    69,    70,   139,    72,
      73,    74,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,    85,    86,    87,    88,    89,    90,    91,    92,
      93,    94,    95,    96,    97,   140,    99,   100,   101,   102,
     103,   104,   105,   106,   107,   108,   109,   110,   111,   112,
     113,   114,   115,   116,   117,   118,   119,   120,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,     0,
     132,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     238,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   375,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   498,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   803,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   718,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,    49,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,    49,   132,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63,    64,
      65,    66,    67,    68,    69,    70,    71,    72,    73,    74,
      75,    76,    77,    78,    79,    80,    81,    82,    83,    84,
      85,    86,    87,    88,    89,    90,    91,    92,    93,    94,
      95,    96,    97,    98,    99,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,   110,   111,   112,   113,   114,
     115,   116,   117,   118,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,     0,   132,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,     0,   132
};

static const yytype_int16 yycheck[] =
{
       4,     5,   177,   249,     4,    17,    24,   152,   153,   154,
      14,   386,    16,    17,    14,   346,    20,    21,     9,   537,
     244,   592,   327,     0,   355,     4,   300,    14,   433,    45,
     405,     0,   551,     6,   377,   710,    34,     4,    48,   302,
     484,     4,    46,   174,   222,    25,    46,    80,    14,   493,
     494,    19,    14,   135,    22,    23,    24,    96,    97,   117,
     217,    39,   169,     8,     9,    48,    49,    48,    49,    13,
     166,   167,   897,    56,   178,    56,   159,   351,    39,   162,
      13,    28,    22,    23,    24,    29,   190,    26,     9,   660,
     207,   433,     6,     9,     9,   202,    29,    20,    21,    76,
      78,   218,   219,    63,   215,   930,   217,   165,   913,   914,
      65,    66,    67,    93,    80,    76,    69,    78,    71,    74,
      39,   299,    14,   219,   255,   256,    11,    12,    13,   133,
     308,    89,    90,   137,   138,   217,   941,   812,   401,   143,
     144,    25,    26,   143,    77,    34,    35,   107,   108,   109,
     495,    34,    41,   163,    89,   167,    75,   219,   118,    78,
     217,   219,   166,   167,   215,   158,   218,   160,   161,   347,
     174,   169,   143,   177,   207,    36,   215,    38,   217,   484,
     163,     9,   163,   215,   200,   201,   704,   154,   493,   494,
      34,   437,   155,   598,    34,   538,   176,   177,    35,   107,
     108,   109,    79,   219,   220,   219,   222,   217,   217,   170,
     118,    20,    21,   204,   137,   138,   490,   661,   662,   663,
     664,   225,   666,   667,   668,   669,   670,   671,   672,   673,
     674,   675,   219,   237,   238,    17,   217,   241,   217,   216,
     244,   218,   219,   247,   248,   249,   250,   216,   221,   820,
     218,   255,   256,   257,   258,   433,   598,   219,   203,   204,
     602,   603,   266,   208,   209,   210,   211,   212,   213,   285,
     288,   289,   290,   217,   278,   291,   292,   540,   218,   295,
      16,    17,   298,   204,   217,   301,   217,     9,   204,   204,
     308,   215,   308,   217,   208,   209,   312,   213,   213,   217,
     316,   317,   318,    63,   320,   321,   651,   311,   217,   325,
     326,   535,   490,   658,   659,   319,   332,   333,   334,   335,
     336,   337,   338,   339,   340,     4,   342,   331,   344,   215,
     217,   217,    19,   349,   597,    22,    23,    24,   782,   218,
     219,   345,   346,   218,   219,   217,   350,   217,     9,   217,
     354,   355,   218,   219,   358,   359,   661,   662,   663,   664,
      31,   666,   667,   668,   669,   670,   671,   672,   673,   674,
     675,   375,   217,   377,   648,   894,   204,   381,   382,   383,
     208,   209,   210,   211,   212,   213,   398,    79,     8,   441,
      10,    11,    12,    81,   398,   399,   156,   401,   158,   451,
     452,   453,   454,   419,   420,   175,   458,   459,    73,   461,
     157,   929,   219,   465,   466,   175,    19,   759,   760,   218,
     598,   109,    51,   439,     4,    54,    55,    56,    57,   433,
      59,   167,    15,   437,   218,   219,   217,     9,   174,   166,
     167,   786,   787,   788,   789,     4,   791,   792,   793,   794,
     795,   796,   797,   798,   799,   800,   218,   219,   217,   147,
     218,   149,   150,   151,   152,   153,   482,   483,   218,   219,
     648,     8,     9,    10,    11,    12,   215,   782,   218,   219,
       6,   925,   204,     6,   172,   173,   219,   761,   210,   211,
     212,   213,    53,   497,   207,   511,   512,   164,   873,   218,
     219,   237,   164,   834,   219,   751,   752,    63,    51,    52,
      53,    54,    55,    56,    57,   860,    59,   218,   219,   255,
     256,    23,   258,    81,    82,    45,   530,   218,    65,    66,
      67,   535,   536,   219,   538,    16,   540,    74,   130,    39,
     218,   219,   278,   204,   875,   218,   219,   217,   879,   210,
     211,   212,   213,    35,   218,   219,   560,    98,    99,    41,
     218,   219,   893,    63,   580,   218,   219,   217,   899,   585,
     586,   587,   717,   215,   905,    75,   628,    77,    78,   595,
     598,   218,   219,    81,    82,   205,   206,   207,   208,   209,
     210,   211,   212,   213,   598,   940,    78,   218,   602,   603,
     218,   219,   443,   444,   445,   446,   447,   448,   449,   109,
     614,    93,    94,    95,   455,   456,   457,   218,   219,   460,
     925,   462,   463,   464,   218,   219,   467,   468,   469,   470,
     471,   472,   204,   218,   219,   219,   208,   209,   210,   211,
     212,   213,   218,   219,   218,   381,   382,    29,    96,    97,
     218,   219,   218,   219,   829,   218,   219,   193,   194,    83,
     109,   665,   398,   605,   606,   207,   203,   204,   205,   206,
     207,   208,   209,   210,   211,   212,   213,   252,   253,    73,
     696,   164,   165,   217,   700,   242,   243,   691,   217,   705,
     358,   359,    52,   697,   511,   512,   170,   219,   147,   703,
     149,   150,   151,   152,   153,   158,   174,    45,   218,   713,
     714,   715,   764,   218,   718,   715,   720,     8,     9,    10,
      11,    12,    58,   172,   173,    51,    51,    17,   903,    18,
     220,   747,   218,   218,     4,   215,     4,     4,   217,     4,
     152,   218,   142,   142,   219,   218,   762,   751,   752,     8,
       9,    10,    11,    12,    53,   759,   760,   207,    40,   217,
     217,   221,   143,   219,   143,    40,   218,   201,   219,    40,
      61,   217,   217,   217,   615,   217,   217,   217,     8,     9,
      10,    11,    12,   624,   625,   626,   627,   109,   629,   217,
     700,   312,   527,   634,   536,   283,   407,   847,   353,   640,
     641,   580,    61,    62,    63,    64,    65,    66,    67,   870,
     714,   865,   930,   720,   551,    74,   721,   399,   187,   823,
     540,   375,   393,   566,   737,   829,   379,   843,   802,   665,
     834,    61,    62,    63,    64,    65,    66,    67,   636,   418,
      -1,   296,    -1,    -1,    74,    -1,   862,    -1,    -1,    -1,
      -1,   110,   111,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   865,    -1,    -1,    -1,    -1,    -1,   871,    -1,    -1,
      -1,   875,    -1,    -1,    -1,   879,   892,    -1,    -1,    -1,
     110,   111,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   893,
      -1,    -1,    -1,   897,   910,   899,    -1,    -1,    -1,   903,
      -1,   905,     3,     4,     5,     6,     7,    -1,    -1,    -1,
      -1,    -1,   203,   204,   205,   206,   207,   208,   209,   210,
     211,   212,   213,   939,    -1,    -1,   930,    -1,   932,    -1,
     771,    -1,    -1,    -1,   775,    -1,   777,    -1,     8,     9,
      10,    11,    12,    -1,   203,   204,   205,   206,   207,   208,
     209,   210,   211,   212,   213,     8,     9,    10,    11,    12,
     219,    -1,    63,    -1,    -1,    -1,    -1,    68,    -1,    -1,
      -1,    72,    73,   203,   204,   205,   206,   207,   208,   209,
     210,   211,   212,   213,    -1,    -1,    -1,    -1,   218,    -1,
      -1,    61,     8,     9,    10,    11,    12,    -1,    -1,   100,
     101,   102,   103,   104,   105,   106,   107,   108,   109,   850,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   119,   120,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,   132,   133,   134,   135,   136,   137,   138,   139,   140,
     141,   142,   143,   144,   145,   146,   147,   148,   149,   150,
     151,   152,   153,   154,   155,   156,   157,   158,   159,   160,
     161,   162,   163,   164,   165,   166,   167,   168,   169,   170,
     171,   172,   173,   174,   175,   176,   177,   178,   179,   180,
     181,   182,   183,   184,   185,   186,   187,   188,   189,   190,
     191,   192,   193,   194,   195,   196,   197,   198,   199,   200,
     201,   202,    -1,   204,    -1,    -1,    -1,   208,   209,     3,
       4,     5,     6,     7,    -1,    -1,   217,   218,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    25,    26,   203,   204,   205,   206,   207,   208,   209,
     210,   211,   212,   213,    -1,    -1,    -1,    -1,    -1,    -1,
     203,   204,   205,   206,   207,   208,   209,   210,   211,   212,
     213,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    63,
      -1,    -1,    -1,    -1,    68,    -1,    -1,    -1,    72,    73,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   203,   204,   205,
     206,   207,   208,   209,   210,   211,   212,   213,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   100,   101,   102,   103,
     104,   105,   106,   107,   108,   109,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   119,   120,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,   132,   133,
     134,   135,   136,   137,   138,   139,   140,   141,   142,   143,
     144,   145,   146,   147,   148,   149,   150,   151,   152,   153,
     154,   155,   156,   157,   158,   159,   160,   161,   162,   163,
     164,   165,   166,   167,   168,   169,   170,   171,   172,   173,
     174,   175,   176,   177,   178,   179,   180,   181,   182,   183,
     184,   185,   186,   187,   188,   189,   190,   191,   192,   193,
     194,   195,   196,   197,   198,   199,   200,   201,   202,    -1,
     204,    -1,    -1,    -1,   208,   209,   210,     3,     4,     5,
       6,     7,    -1,   217,    -1,    -1,    -1,    13,    -1,    -1,
      -1,    -1,    -1,    -1,     8,     9,    13,    -1,    -1,    -1,
      -1,    -1,    -1,    29,    -1,    -1,    -1,    -1,    -1,    -1,
      27,    -1,    29,    30,    31,    32,    33,    -1,    -1,    36,
      37,    -1,    -1,    -1,    -1,    42,    43,    44,    45,    46,
      47,    48,    49,    50,    -1,    -1,    -1,    63,    -1,    -1,
      -1,    -1,    68,    -1,    -1,    -1,    72,    73,    -1,    -1,
      -1,    65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,
      74,    -1,    -1,    -1,    -1,    -1,    -1,    84,    85,    86,
      87,    88,    -1,    -1,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,     3,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,   119,   120,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,   132,   133,   134,   135,
     136,   137,   138,   139,   140,   141,   142,   143,   144,   145,
     146,   147,   148,   149,   150,   151,   152,   153,   154,   155,
     156,   157,   158,   159,   160,   161,   162,   163,   164,   165,
     166,   167,   168,   169,   170,   171,   172,   173,   174,   175,
     176,   177,   178,   179,   180,   181,   182,   183,   184,   185,
     186,   187,   188,   189,   190,   191,   192,   193,   194,   195,
     196,   197,   198,   199,   200,   201,   202,    -1,   204,    -1,
      -1,    -1,   208,   209,     3,     4,     5,     6,     7,   203,
     204,   217,    -1,    -1,   208,   209,   210,   211,   212,   213,
     217,    -1,   121,   122,   123,   124,   125,   126,   127,   128,
     129,    -1,   131,   132,   133,   134,    -1,   136,   137,   138,
     139,   140,   141,   142,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    63,    -1,    -1,    -1,    -1,    68,
      -1,    -1,    -1,    72,    73,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   185,   186,   187,   188,
     189,   190,   191,   192,   193,   194,   195,    -1,    -1,    -1,
      -1,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,   132,   133,   134,   135,   136,   137,   138,
     139,   140,   141,   142,   143,   144,   145,   146,   147,   148,
     149,   150,   151,   152,   153,   154,   155,   156,   157,   158,
     159,   160,   161,   162,   163,   164,   165,   166,   167,   168,
     169,   170,   171,   172,   173,   174,   175,   176,   177,   178,
     179,   180,   181,   182,   183,   184,   185,   186,   187,   188,
     189,   190,   191,   192,   193,   194,   195,   196,   197,   198,
     199,   200,   201,   202,    -1,   204,    -1,    -1,    -1,   208,
     209,   210,     3,     4,     5,     6,     7,    -1,   217,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    63,    -1,    -1,    -1,    -1,    68,    69,    -1,
      -1,    72,    73,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   100,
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
     201,   202,    -1,   204,    -1,    -1,    -1,   208,   209,     3,
       4,     5,     6,     7,    -1,    -1,   217,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    25,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    63,
      -1,    -1,    -1,    -1,    68,    -1,    -1,    -1,    72,    73,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   100,   101,   102,   103,
     104,   105,   106,   107,   108,   109,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   119,   120,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,   132,   133,
     134,   135,   136,   137,   138,   139,   140,   141,   142,   143,
     144,   145,   146,   147,   148,   149,   150,   151,   152,   153,
     154,   155,   156,   157,   158,   159,   160,   161,   162,   163,
     164,   165,   166,   167,   168,   169,   170,   171,   172,   173,
     174,   175,   176,   177,   178,   179,   180,   181,   182,   183,
     184,   185,   186,   187,   188,   189,   190,   191,   192,   193,
     194,   195,   196,   197,   198,   199,   200,   201,   202,    -1,
     204,    -1,    -1,    -1,   208,   209,     3,     4,     5,     6,
       7,    -1,    -1,   217,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    63,    -1,    -1,    -1,
      -1,    68,    -1,    -1,    -1,    72,    73,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,   100,   101,   102,   103,   104,   105,   106,
     107,   108,   109,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,   119,   120,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,   132,   133,   134,   135,   136,
     137,   138,   139,   140,   141,   142,   143,   144,   145,   146,
     147,   148,   149,   150,   151,   152,   153,   154,   155,   156,
     157,   158,   159,   160,   161,   162,   163,   164,   165,   166,
     167,   168,   169,   170,   171,   172,   173,   174,   175,   176,
     177,   178,   179,   180,   181,   182,   183,   184,   185,   186,
     187,   188,   189,   190,   191,   192,   193,   194,   195,   196,
     197,   198,   199,   200,   201,   202,    -1,   204,    -1,    -1,
      -1,   208,   209,     3,     4,     5,     6,     7,    -1,    -1,
     217,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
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
     200,   201,   202,     3,   204,    -1,    -1,    -1,   208,   209,
      -1,    -1,    -1,    13,    -1,    -1,    -1,   217,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    29,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
       3,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,   204,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   217,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
      -1,   204,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   217,    -1,    -1,    -1,    -1,    -1,
      -1,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,   204,    -1,    -1,    -1,     8,     9,
      10,    11,    12,    -1,    -1,    -1,    -1,   217,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      60,    61,    62,    63,    64,    65,    66,    67,    -1,    -1,
      -1,    -1,    -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,     3,    -1,    -1,    -1,
      -1,     8,    -1,    10,    11,    12,    -1,    -1,    -1,    -1,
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
     210,   211,   212,   213,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,   132,   133,   134,   135,   136,
     137,   138,   139,   140,   141,   142,   143,   144,   145,   146,
     147,   148,   149,   150,   151,   152,   153,   154,   155,   156,
     157,   158,   159,   160,   161,   162,   163,   164,   165,   166,
     167,   168,   169,   170,   171,   172,   173,   174,   175,   176,
     177,   178,   179,   180,   181,   182,   183,   184,   185,   186,
     187,   188,   189,   190,   191,   192,   193,   194,   195,   196,
     197,   198,   199,   200,   201,   202,    -1,   204,   205,   206,
     207,   208,   209,   210,   211,   212,   213,     8,     9,    10,
      11,    12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,     8,
       9,    10,    11,    12,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      61,    62,    63,    64,    65,    66,    67,    -1,    -1,    -1,
      -1,    -1,    -1,    74,    -1,    -1,    61,    62,    63,    64,
      65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,
      -1,    -1,    61,    62,    63,    64,    65,    66,    67,    -1,
      -1,    -1,    -1,    -1,    -1,    74,    -1,    -1,    -1,   110,
     111,     8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   110,   111,     8,     9,    10,
      11,    12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   110,   111,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    61,    62,    63,    64,    65,    66,
      67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    -1,    -1,
      61,    62,    63,    64,    65,    66,    67,    -1,    69,    -1,
      -1,    -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,   203,   204,   205,   206,   207,   208,   209,   210,
     211,   212,   213,   110,   111,     3,    -1,   218,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,   110,
     111,    -1,    -1,   218,   203,   204,   205,   206,   207,   208,
     209,   210,   211,   212,   213,    -1,    -1,    -1,    -1,   218,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,     3,   203,   204,   205,   206,
     207,   208,   209,   210,   211,   212,   213,    -1,    -1,    -1,
      -1,   218,   203,   204,   205,   206,   207,   208,   209,   210,
     211,   212,   213,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,   132,   133,   134,   135,   136,   137,
     138,   139,   140,   141,   142,   143,   144,   145,   146,   147,
     148,   149,   150,   151,   152,   153,   154,   155,   156,   157,
     158,   159,   160,   161,   162,   163,   164,   165,   166,   167,
     168,   169,   170,   171,   172,   173,   174,   175,   176,   177,
     178,   179,   180,   181,   182,   183,   184,   185,   186,   187,
     188,   189,   190,   191,   192,   193,   194,   195,   196,   197,
     198,   199,   200,   201,   202,    -1,   204,    -1,    -1,    -1,
      -1,    -1,   210,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,   132,   133,   134,   135,   136,   137,
     138,   139,   140,   141,   142,   143,   144,   145,   146,   147,
     148,   149,   150,   151,   152,   153,   154,   155,   156,   157,
     158,   159,   160,   161,   162,   163,   164,   165,   166,   167,
     168,   169,   170,   171,   172,   173,   174,   175,   176,   177,
     178,   179,   180,   181,   182,   183,   184,   185,   186,   187,
     188,   189,   190,   191,   192,   193,   194,   195,   196,   197,
     198,   199,   200,   201,   202,    -1,   204,     3,     4,     5,
       6,    -1,   210,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    77,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   107,   108,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,   132,   133,   134,   135,
     136,   137,   138,   139,   140,   141,   142,   143,   144,   145,
     146,   147,   148,   149,   150,   151,   152,   153,   154,   155,
     156,   157,   158,   159,   160,   161,   162,   163,   164,   165,
     166,   167,   168,   169,   170,   171,   172,   173,   174,   175,
     176,   177,   178,   179,   180,   181,   182,   183,   184,   185,
     186,   187,   188,   189,   190,   191,   192,   193,   194,   195,
     196,   197,   198,   199,   200,   201,   202,    -1,   204,    -1,
      -1,    -1,   208,   209,     3,     4,    -1,     6,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,     8,     9,    10,    11,
      12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    52,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    61,
      62,    63,    64,    65,    66,    67,    -1,    -1,    -1,    -1,
      -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    96,    97,    -1,    -1,   107,   108,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,   111,
      -1,    -1,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,   132,   133,   134,   135,   136,   137,   138,
     139,   140,   141,   142,   143,   144,   145,   146,   147,   148,
     149,   150,   151,   152,   153,   154,   155,   156,   157,   158,
     159,   160,   161,   162,   163,   164,   165,   166,   167,   168,
     169,   170,   171,   172,   173,   174,   175,   176,   177,   178,
     179,   180,   181,   182,   183,   184,   185,   186,   187,   188,
     189,   190,   191,   192,   193,   194,   195,   196,   197,   198,
     199,   200,   201,   202,    -1,   204,    -1,    -1,    -1,   208,
     209,   203,   204,   205,   206,   207,   208,   209,   210,   211,
     212,   213,     8,     9,    10,    11,    12,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    21,     8,     9,    10,    11,
      12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    20,    -1,
       8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    61,    62,    63,    64,    65,
      66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    61,
      62,    63,    64,    65,    66,    67,    -1,    -1,    -1,    -1,
      -1,    -1,    74,    61,    62,    63,    64,    65,    66,    67,
      -1,    -1,    70,    -1,    -1,    -1,    74,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   110,   111,     8,     9,    10,    11,
      12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,   111,
       8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,   110,   111,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    60,    61,
      62,    63,    64,    65,    66,    67,    -1,    -1,    -1,    -1,
      -1,    -1,    74,    61,    62,    63,    64,    65,    66,    67,
      -1,    -1,    70,    -1,    -1,    -1,    74,     8,     9,    10,
      11,    12,    -1,    -1,    -1,    -1,    -1,   203,   204,   205,
     206,   207,   208,   209,   210,   211,   212,   213,   110,   111,
      -1,   203,   204,   205,   206,   207,   208,   209,   210,   211,
     212,   213,   110,   111,    -1,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,    -1,    -1,    -1,    -1,
      61,    62,    63,    64,    65,    66,    67,    -1,    -1,    -1,
      -1,    -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,
     111,     8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,
      -1,   203,   204,   205,   206,   207,   208,   209,   210,   211,
     212,   213,    -1,    -1,    -1,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,    61,    -1,    63,    64,
      65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,
      -1,    -1,    -1,    -1,    -1,    -1,    63,    64,    65,    66,
      67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   110,   111,    -1,    -1,     3,
      -1,    -1,   203,   204,   205,   206,   207,   208,   209,   210,
     211,   212,   213,   110,   111,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    48,    49,    -1,    -1,    -1,    -1,
      -1,    -1,    56,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,     3,    -1,    -1,    -1,    -1,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,    -1,
      -1,    -1,    -1,    -1,    -1,    25,   203,   204,   205,   206,
     207,   208,   209,   210,   211,   212,   213,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,   132,   133,
     134,   135,   136,   137,   138,   139,   140,   141,   142,   143,
     144,   145,   146,   147,   148,   149,   150,   151,   152,   153,
     154,   155,   156,   157,   158,   159,   160,   161,   162,   163,
     164,   165,   166,   167,   168,   169,   170,   171,   172,   173,
     174,   175,   176,   177,   178,   179,   180,   181,   182,   183,
     184,   185,   186,   187,   188,   189,   190,   191,   192,   193,
     194,   195,   196,   197,   198,   199,   200,   201,   202,     3,
     204,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,   204,    -1,    -1,    91,    92,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    25,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,   132,   133,
     134,   135,   136,   137,   138,   139,   140,   141,   142,   143,
     144,   145,   146,   147,   148,   149,   150,   151,   152,   153,
     154,   155,   156,   157,   158,   159,   160,   161,   162,   163,
     164,   165,   166,   167,   168,   169,   170,   171,   172,   173,
     174,   175,   176,   177,   178,   179,   180,   181,   182,   183,
     184,   185,   186,   187,   188,   189,   190,   191,   192,   193,
     194,   195,   196,   197,   198,   199,   200,   201,   202,    -1,
     204,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,     3,   204,    -1,    -1,    -1,    -1,    -1,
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
     200,   201,   202,     3,   204,    -1,    -1,    -1,    -1,    -1,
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
     200,   201,   202,     3,   204,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    77,    -1,    -1,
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
     200,   201,   202,     3,   204,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    77,    -1,    -1,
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
     200,   201,   202,     3,   204,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    76,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,     3,    -1,    -1,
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
     200,   201,   202,     3,   204,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,   132,   133,   134,   135,
     136,   137,   138,   139,   140,   141,   142,   143,   144,   145,
     146,   147,   148,   149,   150,   151,   152,   153,   154,   155,
     156,   157,   158,   159,   160,   161,   162,   163,   164,   165,
     166,   167,   168,   169,   170,   171,   172,   173,   174,   175,
     176,   177,   178,   179,   180,   181,   182,   183,   184,   185,
     186,   187,   188,   189,   190,   191,   192,   193,   194,   195,
     196,   197,   198,   199,   200,   201,   202,    -1,   204,    -1,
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
     200,   201,   202,    -1,   204
};

/* YYSTOS[STATE-NUM] -- The symbol kind of the accessing symbol of
   state STATE-NUM.  */
static const yytype_int16 yystos[] =
{
       0,    13,    27,    29,    30,    31,    32,    33,    36,    37,
      42,    43,    44,    45,    46,    47,    48,    49,    50,    84,
      85,    86,    87,    88,   217,   223,   224,   225,   226,   227,
     254,   259,   261,   263,   275,   281,   284,   288,   298,   304,
     311,   314,   317,   322,    26,   228,    28,   217,   257,     3,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,   132,   133,   134,   135,   136,   137,   138,   139,   140,
     141,   142,   143,   144,   145,   146,   147,   148,   149,   150,
     151,   152,   153,   154,   155,   156,   157,   158,   159,   160,
     161,   162,   163,   164,   165,   166,   167,   168,   169,   170,
     171,   172,   173,   174,   175,   176,   177,   178,   179,   180,
     181,   182,   183,   184,   185,   186,   187,   188,   189,   190,
     191,   192,   193,   194,   195,   196,   197,   198,   199,   200,
     201,   202,   204,   240,   241,   346,   347,    91,    92,   142,
     169,   319,   346,    14,    41,    78,    93,    94,    95,   264,
     276,    34,    35,    41,    34,    89,    90,   299,   299,   299,
     299,   240,    48,    49,    56,   163,   217,   312,   241,   282,
     313,   313,    34,   169,   315,    48,   163,   217,   323,    25,
     319,    25,   319,    25,    93,   176,   177,    89,   226,     0,
     216,    19,    22,    23,    24,   247,     4,     5,     6,     7,
      63,    68,    72,    73,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,   119,   120,   139,   141,   142,   208,
     209,   210,   217,   230,   231,   325,   330,   331,   332,   333,
     336,   346,   240,   218,   324,   325,   219,   217,    60,   242,
     346,   215,   319,   319,   143,    80,   207,   318,   215,   240,
     346,    34,    34,    35,    79,   266,   266,   266,   266,    63,
     156,   158,   175,   300,   301,   302,   217,   305,   312,   312,
      48,    49,    56,   290,   293,   294,   346,   313,   219,   282,
     290,   224,   300,   218,   224,    17,    25,    26,   229,   229,
     229,    20,    21,   253,   325,    69,   325,   337,   217,   217,
     217,   217,   217,   342,     4,   342,   325,   325,   217,   225,
     325,    14,   219,   233,     8,     9,    10,    11,    12,    60,
      61,    62,    63,    64,    65,    66,    67,    74,   110,   111,
     203,   204,   205,   206,   207,   208,   209,   210,   211,   212,
     213,   232,   328,   346,   217,   215,   217,   255,   218,   219,
     204,   217,   241,   346,    31,   217,   243,   346,   318,   318,
       4,     5,     6,    77,   107,   108,   208,   209,   297,   321,
     346,   320,   321,   346,   242,    81,   289,   291,   292,   346,
      79,   265,   265,   265,    73,   282,   282,   346,   241,   175,
     157,   169,   202,   219,   345,   346,    14,    80,   218,   219,
     207,   295,   241,   117,   165,   316,   218,   247,   248,   249,
     325,   226,   226,   226,    25,   325,   325,   325,   337,    69,
      71,   338,   325,   225,   324,   325,   297,   343,     4,     4,
     226,   218,   218,   217,   234,   235,   236,   240,   231,    15,
     244,     3,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   131,   132,   133,   134,   136,   137,   138,   139,   140,
     141,   142,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   339,   340,   325,   325,   325,   346,   325,
     325,    65,    66,    67,    74,    63,   107,   108,   109,   118,
     217,   325,   325,   208,   209,   327,   330,   217,    77,   326,
     346,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,    25,    26,   210,   325,   334,   335,   210,   346,   345,
      77,   225,   256,   325,   324,   218,   243,   260,   346,   345,
     215,   320,   320,     6,     6,   219,    53,   262,   291,   292,
     295,    63,   241,   241,   277,   346,   166,   167,   283,   283,
      36,    38,   285,   286,   158,   160,   161,   303,   302,   218,
     219,     4,   154,   306,     4,   155,   307,   313,   293,     4,
      52,   107,   108,   296,   297,   346,   164,   164,   283,   253,
     219,    96,    97,   250,   251,    21,    20,    70,   338,   325,
     325,    45,    60,   218,   218,   219,   218,   219,   217,   225,
     235,   236,   219,    51,    54,    55,    56,    57,    59,   237,
     242,   325,    16,   245,   215,   342,   344,   344,   344,   344,
     344,   344,   344,   344,   130,   342,   342,   342,   135,   342,
     344,   344,   344,   342,   342,   344,   342,   344,   344,   344,
     342,   342,   344,   344,   344,   344,   344,   344,   217,   325,
     325,   327,   107,   108,   109,   118,   225,   324,   327,   327,
       9,    10,    11,    12,    61,   204,   205,   206,   207,   208,
     209,   210,   211,   212,   213,   328,     8,    10,    11,    12,
     205,   206,   207,   208,   209,   210,   211,   212,   213,   329,
     346,   215,   335,   335,   218,   218,   219,   215,   218,    29,
      83,   258,   218,   219,   233,   207,   218,   346,   321,   234,
     244,   296,    73,   217,   217,    52,   170,   287,    76,   274,
     287,   219,   159,   162,   158,   346,    81,   109,   147,   149,
     150,   151,   152,   153,   172,   173,   308,   309,   310,   308,
     249,   174,   252,   325,   325,   325,    45,    70,   339,   325,
     297,   218,   218,   235,   235,    58,   238,   238,   238,    51,
      51,    17,    18,   246,   346,   344,   220,   344,   344,   344,
     344,   342,   344,    81,    82,   341,   344,   341,   344,   344,
     225,   324,    61,   218,   218,   339,   327,   327,   327,   327,
     326,   327,   327,   327,   327,   327,   327,   327,   327,   327,
     327,   218,   215,    77,   346,   218,   218,   325,   210,   346,
     230,   346,   244,   325,   258,   268,   269,   270,   273,   274,
     346,   268,   240,   266,   346,    39,    78,   270,   286,   217,
       4,     4,     4,     4,   152,   310,    98,    99,   325,   218,
     218,   242,   242,    52,    53,   239,   235,   235,   324,   325,
     342,     6,   221,   344,   142,   142,   344,   344,   218,   218,
     327,   329,   207,   258,   218,   219,    39,    75,    78,   339,
     218,    53,   278,   346,    40,   217,   290,   345,   325,   217,
     239,   344,   221,   143,   143,   218,   325,    81,    82,   267,
     269,    40,   217,   217,   271,   267,   346,   217,   283,   217,
     345,   218,   345,   217,   201,   217,   325,   345,   272,   274,
     217,   279,   280,   332,   346,   345,   218,   218,   290,   345,
     218,   218,    39,    63,    75,    77,    78,   109,   325,   218,
     219,   250,   215,   250,   218,   218,   218,    40,   109,   217,
     327,   218,   244,   280,   346,   325,   250,   218
};

/* YYR1[RULE-NUM] -- Symbol kind of the left-hand side of rule RULE-NUM.  */
static const yytype_int16 yyr1[] =
{
       0,   222,   223,   223,   223,   223,   224,   224,   224,   224,
     224,   224,   224,   224,   224,   224,   224,   224,   224,   224,
     224,   225,   226,   226,   226,   226,   226,   227,   227,   228,
     228,   229,   229,   229,   230,   230,   231,   231,   232,   232,
     232,   233,   233,   234,   234,   235,   235,   235,   235,   236,
     236,   236,   237,   237,   237,   237,   238,   238,   239,   239,
     239,   240,   240,   241,   241,   241,   242,   242,   242,   243,
     243,   244,   244,   245,   245,   246,   246,   247,   247,   248,
     248,   249,   250,   251,   251,   251,   252,   252,   252,   253,
     253,   253,   253,   253,   253,   254,   255,   255,   256,   256,
     257,   257,   257,   258,   258,   259,   260,   260,   261,   262,
     262,   263,   263,   264,   264,   264,   265,   265,   266,   266,
     267,   267,   267,   268,   268,   269,   269,   270,   271,   271,
     272,   272,   272,   272,   272,   272,   273,   273,   273,   274,
     274,   275,   276,   276,   277,   277,   278,   278,   279,   279,
     280,   280,   280,   281,   281,   281,   282,   282,   283,   283,
     283,   284,   285,   285,   286,   286,   286,   286,   287,   287,
     288,   289,   289,   289,   290,   290,   291,   291,   292,   293,
     293,   294,   294,   294,   294,   295,   295,   296,   296,   296,
     296,   296,   296,   297,   297,   297,   298,   298,   298,   298,
     298,   299,   299,   299,   300,   300,   301,   301,   302,   302,
     302,   302,   302,   303,   303,   303,   303,   304,   304,   305,
     305,   306,   306,   307,   307,   308,   308,   308,   309,   309,
     310,   310,   310,   310,   310,   310,   310,   310,   310,   311,
     311,   311,   311,   312,   312,   312,   312,   312,   313,   313,
     314,   315,   315,   315,   316,   316,   316,   317,   317,   317,
     317,   317,   317,   317,   317,   317,   317,   317,   317,   318,
     318,   318,   319,   319,   320,   320,   321,   321,   321,   321,
     321,   321,   321,   322,   323,   323,   323,   323,   324,   324,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   326,   326,   326,   326,   327,   327,   327,   327,   327,
     327,   327,   327,   327,   327,   327,   327,   327,   327,   327,
     327,   327,   327,   328,   328,   328,   329,   329,   329,   329,
     329,   329,   329,   329,   329,   329,   329,   329,   329,   330,
     330,   330,   330,   330,   330,   330,   330,   330,   330,   330,
     330,   330,   330,   330,   330,   330,   330,   330,   330,   330,
     330,   330,   330,   330,   330,   331,   331,   331,   331,   331,
     332,   332,   332,   332,   333,   333,   334,   334,   335,   335,
     336,   336,   337,   337,   338,   338,   339,   339,   339,   339,
     339,   339,   339,   339,   339,   339,   339,   339,   339,   339,
     339,   339,   339,   339,   340,   340,   340,   340,   340,   340,
     340,   340,   340,   340,   340,   340,   340,   340,   340,   340,
     340,   341,   341,   341,   342,   342,   343,   343,   344,   344,
     344,   345,   345,   346,   346,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347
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
       3,     1,     3,     1,     3,     1,     3,     3,     3,     3,
       3,     3,     3,     3,     3,     3,     3,     3,     3,     2,
       2,     3,     3,     1,     4,     6,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     3,     3,
       4,     1,     6,     4,     6,     1,     1,     1,     1,     1,
       1,     1,     3,     2,     3,     1,     3,     3,     5,     5,
       4,     4,     5,     5,     1,     3,     1,     0,     1,     3,
       5,     4,     4,     5,     2,     0,     1,     2,     2,     2,
       2,     2,     3,     3,     2,     3,     3,     4,     3,     2,
       4,     3,     2,     4,     3,     5,     2,     2,     2,     2,
       3,     3,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     3,     3,     0,     3,     0,     1,     3,     3,     4,
       0,     1,     3,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1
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
#line 282 "gram.y"
                                { sp_add_stmt(CTX, (yyvsp[0].node)); }
#line 3339 "generated/gram.tab.c"
    break;

  case 5: /* stmt_list: stmt  */
#line 284 "gram.y"
                                { sp_add_stmt(CTX, (yyvsp[0].node)); }
#line 3345 "generated/gram.tab.c"
    break;

  case 21: /* select_stmt: select_core opt_sort_clause opt_limit_clause  */
#line 311 "gram.y"
                                { (yyval.node) = sp_select_sort_limit(CTX, (yyvsp[-2].node), (yyvsp[-1].list),
											(yyvsp[0].limit_clause).limit, (yyvsp[0].limit_clause).offset); }
#line 3352 "generated/gram.tab.c"
    break;

  case 23: /* select_core: '(' select_core ')' opt_sort_clause opt_limit_clause  */
#line 318 "gram.y"
                                { (yyval.node) = sp_select_sort_limit(CTX, (yyvsp[-3].node), (yyvsp[-1].list),
											(yyvsp[0].limit_clause).limit, (yyvsp[0].limit_clause).offset); }
#line 3359 "generated/gram.tab.c"
    break;

  case 24: /* select_core: select_core UNION opt_all select_core  */
#line 321 "gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_UNION, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3365 "generated/gram.tab.c"
    break;

  case 25: /* select_core: select_core INTERSECT opt_all select_core  */
#line 323 "gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_INTERSECT, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3371 "generated/gram.tab.c"
    break;

  case 26: /* select_core: select_core EXCEPT opt_all select_core  */
#line 325 "gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_EXCEPT, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3377 "generated/gram.tab.c"
    break;

  case 27: /* simple_select: SELECT opt_distinct target_list opt_from_clause opt_where opt_group_clause opt_having  */
#line 331 "gram.y"
                                { (yyval.node) = sp_select(CTX, (yyvsp[-5].ival), (yyvsp[-4].list), (yyvsp[-3].list), (yyvsp[-2].node), (yyvsp[-1].list), (yyvsp[0].node),
								 NULL, NULL, NULL); }
#line 3384 "generated/gram.tab.c"
    break;

  case 28: /* simple_select: VALUES values_list  */
#line 334 "gram.y"
                                { (yyval.node) = sp_values_select(CTX, (yyvsp[0].list)); }
#line 3390 "generated/gram.tab.c"
    break;

  case 29: /* opt_distinct: DISTINCT  */
#line 338 "gram.y"
                                                                { (yyval.ival) = 1; }
#line 3396 "generated/gram.tab.c"
    break;

  case 30: /* opt_distinct: %empty  */
#line 339 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 3402 "generated/gram.tab.c"
    break;

  case 31: /* opt_all: ALL  */
#line 343 "gram.y"
                                                                        { (yyval.ival) = 1; }
#line 3408 "generated/gram.tab.c"
    break;

  case 32: /* opt_all: DISTINCT  */
#line 344 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 3414 "generated/gram.tab.c"
    break;

  case 33: /* opt_all: %empty  */
#line 345 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 3420 "generated/gram.tab.c"
    break;

  case 34: /* target_list: target_el  */
#line 349 "gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3426 "generated/gram.tab.c"
    break;

  case 35: /* target_list: target_list ',' target_el  */
#line 350 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3432 "generated/gram.tab.c"
    break;

  case 36: /* target_el: a_expr opt_as_alias  */
#line 355 "gram.y"
                                { (yyval.node) = sp_res_target(CTX, (yyvsp[0].str), (yyvsp[-1].node)); }
#line 3438 "generated/gram.tab.c"
    break;

  case 37: /* target_el: '*'  */
#line 357 "gram.y"
                                { (yyval.node) = sp_res_target(CTX, NULL, sp_a_star(CTX)); }
#line 3444 "generated/gram.tab.c"
    break;

  case 38: /* opt_as_alias: AS ColId  */
#line 361 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 3450 "generated/gram.tab.c"
    break;

  case 39: /* opt_as_alias: ColId  */
#line 362 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 3456 "generated/gram.tab.c"
    break;

  case 40: /* opt_as_alias: %empty  */
#line 363 "gram.y"
                                                                { (yyval.str) = NULL; }
#line 3462 "generated/gram.tab.c"
    break;

  case 41: /* opt_from_clause: FROM from_list  */
#line 367 "gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3468 "generated/gram.tab.c"
    break;

  case 42: /* opt_from_clause: %empty  */
#line 368 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 3474 "generated/gram.tab.c"
    break;

  case 43: /* from_list: table_ref  */
#line 372 "gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3480 "generated/gram.tab.c"
    break;

  case 44: /* from_list: from_list ',' table_ref  */
#line 373 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3486 "generated/gram.tab.c"
    break;

  case 45: /* table_ref: relation_expr opt_alias_clause  */
#line 378 "gram.y"
                                { (yyval.node) = sp_set_alias(CTX, (yyvsp[-1].node), (yyvsp[0].node)); }
#line 3492 "generated/gram.tab.c"
    break;

  case 47: /* table_ref: '(' joined_table ')' opt_alias_clause  */
#line 381 "gram.y"
                                { (yyval.node) = sp_set_alias(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 3498 "generated/gram.tab.c"
    break;

  case 48: /* table_ref: '(' select_stmt ')' opt_alias_clause  */
#line 383 "gram.y"
                                { (yyval.node) = sp_range_subselect(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 3504 "generated/gram.tab.c"
    break;

  case 49: /* joined_table: table_ref join_type JOIN table_ref opt_join_quals2  */
#line 388 "gram.y"
                                { (yyval.node) = sp_join_expr(CTX, (yyvsp[-3].ival), (yyvsp[-4].node), (yyvsp[-1].node), (yyvsp[0].join_quals).quals,
									(yyvsp[0].join_quals).using_cols, NULL); }
#line 3511 "generated/gram.tab.c"
    break;

  case 50: /* joined_table: table_ref CROSS JOIN table_ref  */
#line 391 "gram.y"
                                { (yyval.node) = sp_join_expr(CTX, SP_JOIN_CROSS, (yyvsp[-3].node), (yyvsp[0].node),
									NULL, NULL, NULL); }
#line 3518 "generated/gram.tab.c"
    break;

  case 51: /* joined_table: table_ref JOIN table_ref opt_join_quals2  */
#line 394 "gram.y"
                                { (yyval.node) = sp_join_expr(CTX, SP_JOIN_INNER, (yyvsp[-3].node), (yyvsp[-1].node),
									(yyvsp[0].join_quals).quals, (yyvsp[0].join_quals).using_cols, NULL); }
#line 3525 "generated/gram.tab.c"
    break;

  case 52: /* join_type: INNER  */
#line 399 "gram.y"
                                                                { (yyval.ival) = SP_JOIN_INNER; }
#line 3531 "generated/gram.tab.c"
    break;

  case 53: /* join_type: LEFT opt_outer  */
#line 400 "gram.y"
                                                        { (yyval.ival) = SP_JOIN_LEFT; }
#line 3537 "generated/gram.tab.c"
    break;

  case 54: /* join_type: RIGHT opt_outer  */
#line 401 "gram.y"
                                                        { (yyval.ival) = SP_JOIN_RIGHT; }
#line 3543 "generated/gram.tab.c"
    break;

  case 55: /* join_type: FULL opt_outer  */
#line 402 "gram.y"
                                                        { (yyval.ival) = SP_JOIN_FULL; }
#line 3549 "generated/gram.tab.c"
    break;

  case 58: /* opt_join_quals2: ON a_expr  */
#line 412 "gram.y"
                                { (yyval.join_quals).quals = (yyvsp[0].node); (yyval.join_quals).using_cols = NULL; }
#line 3555 "generated/gram.tab.c"
    break;

  case 59: /* opt_join_quals2: USING '(' column_list ')'  */
#line 414 "gram.y"
                                { (yyval.join_quals).quals = NULL; (yyval.join_quals).using_cols = (yyvsp[-1].strlist); }
#line 3561 "generated/gram.tab.c"
    break;

  case 60: /* opt_join_quals2: %empty  */
#line 416 "gram.y"
                                { (yyval.join_quals).quals = NULL; (yyval.join_quals).using_cols = NULL; }
#line 3567 "generated/gram.tab.c"
    break;

  case 62: /* relation_expr: ONLY '(' qualified_name ')'  */
#line 421 "gram.y"
                                                                { (yyval.node) = (yyvsp[-1].node); }
#line 3573 "generated/gram.tab.c"
    break;

  case 63: /* qualified_name: ColId  */
#line 426 "gram.y"
                                { (yyval.node) = sp_range_var(CTX, NULL, (yyvsp[0].str), NULL); }
#line 3579 "generated/gram.tab.c"
    break;

  case 64: /* qualified_name: ColId '.' ColId  */
#line 428 "gram.y"
                                { (yyval.node) = sp_range_var(CTX, (yyvsp[-2].str), (yyvsp[0].str), NULL); }
#line 3585 "generated/gram.tab.c"
    break;

  case 65: /* qualified_name: ColId '.' ColId '.' ColId  */
#line 430 "gram.y"
                                { (yyval.node) = sp_range_var(CTX, (yyvsp[-2].str), (yyvsp[0].str), NULL); }
#line 3591 "generated/gram.tab.c"
    break;

  case 66: /* opt_alias_clause: AS ColId opt_col_aliases  */
#line 434 "gram.y"
                                                        { (yyval.node) = sp_alias(CTX, (yyvsp[-1].str), (yyvsp[0].strlist)); }
#line 3597 "generated/gram.tab.c"
    break;

  case 67: /* opt_alias_clause: ColId opt_col_aliases  */
#line 435 "gram.y"
                                                        { (yyval.node) = sp_alias(CTX, (yyvsp[-1].str), (yyvsp[0].strlist)); }
#line 3603 "generated/gram.tab.c"
    break;

  case 68: /* opt_alias_clause: %empty  */
#line 436 "gram.y"
                                                                        { (yyval.node) = NULL; }
#line 3609 "generated/gram.tab.c"
    break;

  case 69: /* opt_col_aliases: '(' column_list ')'  */
#line 440 "gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 3615 "generated/gram.tab.c"
    break;

  case 70: /* opt_col_aliases: %empty  */
#line 441 "gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 3621 "generated/gram.tab.c"
    break;

  case 71: /* opt_where: WHERE a_expr  */
#line 445 "gram.y"
                                                        { (yyval.node) = (yyvsp[0].node); }
#line 3627 "generated/gram.tab.c"
    break;

  case 72: /* opt_where: %empty  */
#line 446 "gram.y"
                                                                { (yyval.node) = NULL; }
#line 3633 "generated/gram.tab.c"
    break;

  case 73: /* opt_group_clause: GROUP BY expr_list  */
#line 450 "gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3639 "generated/gram.tab.c"
    break;

  case 74: /* opt_group_clause: %empty  */
#line 451 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 3645 "generated/gram.tab.c"
    break;

  case 75: /* opt_having: HAVING a_expr  */
#line 455 "gram.y"
                                                        { (yyval.node) = (yyvsp[0].node); }
#line 3651 "generated/gram.tab.c"
    break;

  case 76: /* opt_having: %empty  */
#line 456 "gram.y"
                                                                { (yyval.node) = NULL; }
#line 3657 "generated/gram.tab.c"
    break;

  case 77: /* opt_sort_clause: ORDER BY sort_list  */
#line 460 "gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3663 "generated/gram.tab.c"
    break;

  case 78: /* opt_sort_clause: %empty  */
#line 461 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 3669 "generated/gram.tab.c"
    break;

  case 79: /* sort_list: sort_by  */
#line 465 "gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3675 "generated/gram.tab.c"
    break;

  case 80: /* sort_list: sort_list ',' sort_by  */
#line 466 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3681 "generated/gram.tab.c"
    break;

  case 81: /* sort_by: a_expr opt_sort_dir  */
#line 471 "gram.y"
                                { (yyval.node) = sp_sort_by(CTX, (yyvsp[-1].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 3687 "generated/gram.tab.c"
    break;

  case 82: /* opt_sort_dir: opt_asc_desc opt_nulls_order  */
#line 476 "gram.y"
                                { (yyval.sort_dir).dir = (yyvsp[-1].ival); (yyval.sort_dir).nulls = (yyvsp[0].ival); }
#line 3693 "generated/gram.tab.c"
    break;

  case 83: /* opt_asc_desc: ASC  */
#line 480 "gram.y"
                                                                        { (yyval.ival) = SP_SORT_ASC; }
#line 3699 "generated/gram.tab.c"
    break;

  case 84: /* opt_asc_desc: DESC  */
#line 481 "gram.y"
                                                                { (yyval.ival) = SP_SORT_DESC; }
#line 3705 "generated/gram.tab.c"
    break;

  case 85: /* opt_asc_desc: %empty  */
#line 482 "gram.y"
                                                                { (yyval.ival) = SP_SORT_DEFAULT; }
#line 3711 "generated/gram.tab.c"
    break;

  case 86: /* opt_nulls_order: NULLS FIRST  */
#line 486 "gram.y"
                                                                { (yyval.ival) = SP_NULLS_FIRST; }
#line 3717 "generated/gram.tab.c"
    break;

  case 87: /* opt_nulls_order: NULLS LAST  */
#line 487 "gram.y"
                                                                { (yyval.ival) = SP_NULLS_LAST; }
#line 3723 "generated/gram.tab.c"
    break;

  case 88: /* opt_nulls_order: %empty  */
#line 488 "gram.y"
                                                                { (yyval.ival) = SP_NULLS_DEFAULT; }
#line 3729 "generated/gram.tab.c"
    break;

  case 89: /* opt_limit_clause: LIMIT a_expr  */
#line 493 "gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[0].node); (yyval.limit_clause).offset = NULL; }
#line 3735 "generated/gram.tab.c"
    break;

  case 90: /* opt_limit_clause: LIMIT ALL  */
#line 495 "gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = NULL; }
#line 3741 "generated/gram.tab.c"
    break;

  case 91: /* opt_limit_clause: OFFSET a_expr  */
#line 497 "gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = (yyvsp[0].node); }
#line 3747 "generated/gram.tab.c"
    break;

  case 92: /* opt_limit_clause: LIMIT a_expr OFFSET a_expr  */
#line 499 "gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[-2].node); (yyval.limit_clause).offset = (yyvsp[0].node); }
#line 3753 "generated/gram.tab.c"
    break;

  case 93: /* opt_limit_clause: OFFSET a_expr LIMIT a_expr  */
#line 501 "gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[0].node); (yyval.limit_clause).offset = (yyvsp[-2].node); }
#line 3759 "generated/gram.tab.c"
    break;

  case 94: /* opt_limit_clause: %empty  */
#line 503 "gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = NULL; }
#line 3765 "generated/gram.tab.c"
    break;

  case 95: /* insert_stmt: INSERT INTO relation_expr opt_insert_cols insert_rest opt_returning  */
#line 513 "gram.y"
                                { (yyval.node) = sp_insert(CTX, (yyvsp[-3].node), (yyvsp[-2].strlist), (yyvsp[-1].insert_rest).select_stmt,
								 (yyvsp[-1].insert_rest).values, (yyvsp[0].list)); }
#line 3772 "generated/gram.tab.c"
    break;

  case 96: /* opt_insert_cols: '(' column_list ')'  */
#line 518 "gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 3778 "generated/gram.tab.c"
    break;

  case 97: /* opt_insert_cols: %empty  */
#line 519 "gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 3784 "generated/gram.tab.c"
    break;

  case 98: /* insert_rest: select_stmt  */
#line 524 "gram.y"
                                { (yyval.insert_rest).select_stmt = (yyvsp[0].node); (yyval.insert_rest).values = NULL; }
#line 3790 "generated/gram.tab.c"
    break;

  case 99: /* insert_rest: DEFAULT VALUES  */
#line 526 "gram.y"
                                { (yyval.insert_rest).select_stmt = NULL;
				  (yyval.insert_rest).values = L1(sp_values_row(CTX, NULL)); }
#line 3797 "generated/gram.tab.c"
    break;

  case 100: /* values_list: '(' expr_list ')'  */
#line 532 "gram.y"
                                { (yyval.list) = L1(sp_values_row(CTX, (yyvsp[-1].list))); }
#line 3803 "generated/gram.tab.c"
    break;

  case 101: /* values_list: values_list ',' '(' expr_list ')'  */
#line 534 "gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_values_row(CTX, (yyvsp[-1].list))); }
#line 3809 "generated/gram.tab.c"
    break;

  case 102: /* values_list: '(' ')'  */
#line 536 "gram.y"
                                { (yyval.list) = L1(sp_values_row(CTX, NULL)); }
#line 3815 "generated/gram.tab.c"
    break;

  case 103: /* opt_returning: RETURNING target_list  */
#line 540 "gram.y"
                                                { (yyval.list) = (yyvsp[0].list); }
#line 3821 "generated/gram.tab.c"
    break;

  case 104: /* opt_returning: %empty  */
#line 541 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 3827 "generated/gram.tab.c"
    break;

  case 105: /* update_stmt: UPDATE relation_expr opt_alias_clause SET set_list opt_from_clause opt_where opt_returning  */
#line 547 "gram.y"
                                { (yyval.node) = sp_update(CTX, sp_set_alias(CTX, (yyvsp[-6].node), (yyvsp[-5].node)), (yyvsp[-3].list), (yyvsp[-2].list), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3833 "generated/gram.tab.c"
    break;

  case 106: /* set_list: ColId '=' a_expr  */
#line 552 "gram.y"
                                { (yyval.list) = L1(sp_res_target(CTX, (yyvsp[-2].str), (yyvsp[0].node))); }
#line 3839 "generated/gram.tab.c"
    break;

  case 107: /* set_list: set_list ',' ColId '=' a_expr  */
#line 554 "gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_res_target(CTX, (yyvsp[-2].str), (yyvsp[0].node))); }
#line 3845 "generated/gram.tab.c"
    break;

  case 108: /* delete_stmt: DELETE FROM relation_expr opt_alias_clause opt_using_clause opt_where opt_returning  */
#line 560 "gram.y"
                                { (yyval.node) = sp_delete(CTX, sp_set_alias(CTX, (yyvsp[-4].node), (yyvsp[-3].node)), (yyvsp[-2].list), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3851 "generated/gram.tab.c"
    break;

  case 109: /* opt_using_clause: USING from_list  */
#line 564 "gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3857 "generated/gram.tab.c"
    break;

  case 110: /* opt_using_clause: %empty  */
#line 565 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 3863 "generated/gram.tab.c"
    break;

  case 111: /* create_table_stmt: CREATE opt_temp TABLE opt_if_not_exists qualified_name '(' table_elt_list ')' opt_with_options  */
#line 575 "gram.y"
                                { (yyval.node) = sp_create_table(CTX, (yyvsp[-4].node), (yyvsp[-2].list), (yyvsp[-5].ival), (yyvsp[-7].ival), 0, (yyvsp[0].list)); }
#line 3869 "generated/gram.tab.c"
    break;

  case 112: /* create_table_stmt: CREATE UNLOGGED TABLE opt_if_not_exists qualified_name '(' table_elt_list ')' opt_with_options  */
#line 578 "gram.y"
                                { (yyval.node) = sp_create_table(CTX, (yyvsp[-4].node), (yyvsp[-2].list), (yyvsp[-5].ival), 0, 1, (yyvsp[0].list)); }
#line 3875 "generated/gram.tab.c"
    break;

  case 113: /* opt_temp: TEMP  */
#line 582 "gram.y"
                                                                { (yyval.ival) = 1; }
#line 3881 "generated/gram.tab.c"
    break;

  case 114: /* opt_temp: TEMPORARY  */
#line 583 "gram.y"
                                                                { (yyval.ival) = 1; }
#line 3887 "generated/gram.tab.c"
    break;

  case 115: /* opt_temp: %empty  */
#line 584 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 3893 "generated/gram.tab.c"
    break;

  case 116: /* opt_if_not_exists: IF NOT EXISTS  */
#line 588 "gram.y"
                                                        { (yyval.ival) = 1; }
#line 3899 "generated/gram.tab.c"
    break;

  case 117: /* opt_if_not_exists: %empty  */
#line 589 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 3905 "generated/gram.tab.c"
    break;

  case 118: /* opt_if_exists: IF EXISTS  */
#line 593 "gram.y"
                                                                { (yyval.ival) = 1; }
#line 3911 "generated/gram.tab.c"
    break;

  case 119: /* opt_if_exists: %empty  */
#line 594 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 3917 "generated/gram.tab.c"
    break;

  case 120: /* opt_with_options: WITH '(' def_list ')'  */
#line 598 "gram.y"
                                                { (yyval.list) = (yyvsp[-1].list); }
#line 3923 "generated/gram.tab.c"
    break;

  case 121: /* opt_with_options: WITHOUT OIDS  */
#line 599 "gram.y"
                                        { (yyval.list) = NULL; }
#line 3929 "generated/gram.tab.c"
    break;

  case 122: /* opt_with_options: %empty  */
#line 600 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 3935 "generated/gram.tab.c"
    break;

  case 123: /* table_elt_list: table_elt  */
#line 604 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 3941 "generated/gram.tab.c"
    break;

  case 124: /* table_elt_list: table_elt_list ',' table_elt  */
#line 605 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3947 "generated/gram.tab.c"
    break;

  case 127: /* column_def: ColId typename col_constraint_list  */
#line 615 "gram.y"
                                { (yyval.node) = sp_column_def(CTX, (yyvsp[-2].str), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3953 "generated/gram.tab.c"
    break;

  case 128: /* col_constraint_list: col_constraint_list col_constraint  */
#line 620 "gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 3959 "generated/gram.tab.c"
    break;

  case 129: /* col_constraint_list: %empty  */
#line 621 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 3965 "generated/gram.tab.c"
    break;

  case 130: /* col_constraint: opt_constraint_name NOT NULL_P  */
#line 626 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_NOT_NULL, (yyvsp[-2].str),
									 NULL, NULL); }
#line 3972 "generated/gram.tab.c"
    break;

  case 131: /* col_constraint: opt_constraint_name NULL_P  */
#line 629 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_NULL, (yyvsp[-1].str), NULL, NULL); }
#line 3978 "generated/gram.tab.c"
    break;

  case 132: /* col_constraint: opt_constraint_name PRIMARY KEY  */
#line 631 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-2].str),
									 NULL, NULL); }
#line 3985 "generated/gram.tab.c"
    break;

  case 133: /* col_constraint: opt_constraint_name UNIQUE  */
#line 634 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-1].str),
									 NULL, NULL); }
#line 3992 "generated/gram.tab.c"
    break;

  case 134: /* col_constraint: opt_constraint_name DEFAULT b_expr  */
#line 637 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_DEFAULT, (yyvsp[-2].str),
									 NULL, (yyvsp[0].node)); }
#line 3999 "generated/gram.tab.c"
    break;

  case 135: /* col_constraint: opt_constraint_name CHECK '(' a_expr ')'  */
#line 640 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_CHECK, (yyvsp[-4].str), NULL, (yyvsp[-1].node)); }
#line 4005 "generated/gram.tab.c"
    break;

  case 136: /* table_constraint: opt_constraint_name PRIMARY KEY '(' column_list ')'  */
#line 645 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-5].str),
									 (yyvsp[-1].strlist), NULL); }
#line 4012 "generated/gram.tab.c"
    break;

  case 137: /* table_constraint: opt_constraint_name UNIQUE '(' column_list ')'  */
#line 648 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-4].str), (yyvsp[-1].strlist), NULL); }
#line 4018 "generated/gram.tab.c"
    break;

  case 138: /* table_constraint: opt_constraint_name CHECK '(' a_expr ')'  */
#line 650 "gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_CHECK, (yyvsp[-4].str), NULL, (yyvsp[-1].node)); }
#line 4024 "generated/gram.tab.c"
    break;

  case 139: /* opt_constraint_name: CONSTRAINT ColId  */
#line 654 "gram.y"
                                                        { (yyval.str) = (yyvsp[0].str); }
#line 4030 "generated/gram.tab.c"
    break;

  case 140: /* opt_constraint_name: %empty  */
#line 655 "gram.y"
                                                                { (yyval.str) = NULL; }
#line 4036 "generated/gram.tab.c"
    break;

  case 141: /* create_index_stmt: CREATE opt_unique INDEX opt_if_not_exists opt_index_name ON relation_expr opt_index_method '(' index_params ')' opt_where  */
#line 662 "gram.y"
                                { (yyval.node) = sp_create_index(CTX, (yyvsp[-7].str), (yyvsp[-5].node), (yyvsp[-2].list), (yyvsp[-10].ival), (yyvsp[-8].ival), (yyvsp[0].node)); }
#line 4042 "generated/gram.tab.c"
    break;

  case 142: /* opt_unique: UNIQUE  */
#line 666 "gram.y"
                                                                { (yyval.ival) = 1; }
#line 4048 "generated/gram.tab.c"
    break;

  case 143: /* opt_unique: %empty  */
#line 667 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 4054 "generated/gram.tab.c"
    break;

  case 144: /* opt_index_name: ColId  */
#line 671 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4060 "generated/gram.tab.c"
    break;

  case 145: /* opt_index_name: %empty  */
#line 672 "gram.y"
                                                                { (yyval.str) = NULL; }
#line 4066 "generated/gram.tab.c"
    break;

  case 146: /* opt_index_method: USING ColId  */
#line 676 "gram.y"
                                                                { (void) (yyvsp[0].str); }
#line 4072 "generated/gram.tab.c"
    break;

  case 148: /* index_params: index_elem  */
#line 681 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4078 "generated/gram.tab.c"
    break;

  case 149: /* index_params: index_params ',' index_elem  */
#line 682 "gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4084 "generated/gram.tab.c"
    break;

  case 150: /* index_elem: ColId opt_sort_dir  */
#line 687 "gram.y"
                                { (yyval.node) = sp_index_elem(CTX, (yyvsp[-1].str), NULL, (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 4090 "generated/gram.tab.c"
    break;

  case 151: /* index_elem: '(' a_expr ')' opt_sort_dir  */
#line 689 "gram.y"
                                { (yyval.node) = sp_index_elem(CTX, NULL, (yyvsp[-2].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 4096 "generated/gram.tab.c"
    break;

  case 152: /* index_elem: func_expr opt_sort_dir  */
#line 691 "gram.y"
                                { (yyval.node) = sp_index_elem(CTX, NULL, (yyvsp[-1].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 4102 "generated/gram.tab.c"
    break;

  case 153: /* drop_stmt: DROP TABLE opt_if_exists qualified_name_list opt_cascade_restrict  */
#line 697 "gram.y"
                                { (yyval.node) = sp_drop(CTX, (yyvsp[-1].list), (yyvsp[-2].ival), SP_DROP_TABLE); }
#line 4108 "generated/gram.tab.c"
    break;

  case 154: /* drop_stmt: DROP INDEX opt_if_exists qualified_name_list opt_cascade_restrict  */
#line 700 "gram.y"
                                { (yyval.node) = sp_drop(CTX, (yyvsp[-1].list), (yyvsp[-2].ival), SP_DROP_INDEX); }
#line 4114 "generated/gram.tab.c"
    break;

  case 155: /* drop_stmt: DROP DATABASE opt_if_exists ColId  */
#line 702 "gram.y"
                                { (yyval.node) = sp_drop(CTX,
							   L1(sp_range_var(CTX, NULL, (yyvsp[0].str), NULL)),
							   (yyvsp[-1].ival), SP_DROP_DATABASE); }
#line 4122 "generated/gram.tab.c"
    break;

  case 156: /* qualified_name_list: qualified_name  */
#line 708 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4128 "generated/gram.tab.c"
    break;

  case 157: /* qualified_name_list: qualified_name_list ',' qualified_name  */
#line 710 "gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4134 "generated/gram.tab.c"
    break;

  case 161: /* alter_table_stmt: ALTER TABLE opt_if_exists qualified_name alter_cmd_list  */
#line 721 "gram.y"
                                { (yyval.node) = sp_alter_table(CTX, (yyvsp[-1].node), (yyvsp[0].list)); (void) (yyvsp[-2].ival); }
#line 4140 "generated/gram.tab.c"
    break;

  case 162: /* alter_cmd_list: alter_cmd  */
#line 725 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4146 "generated/gram.tab.c"
    break;

  case 163: /* alter_cmd_list: alter_cmd_list ',' alter_cmd  */
#line 726 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4152 "generated/gram.tab.c"
    break;

  case 164: /* alter_cmd: ADD opt_constraint_name PRIMARY KEY '(' column_list ')'  */
#line 731 "gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_PRIMARY_KEY,
						sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-5].str),
									  (yyvsp[-1].strlist), NULL), NULL, 0); }
#line 4160 "generated/gram.tab.c"
    break;

  case 165: /* alter_cmd: ADD opt_constraint_name UNIQUE '(' column_list ')'  */
#line 735 "gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_UNIQUE,
						sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-4].str),
									  (yyvsp[-1].strlist), NULL), NULL, 0); }
#line 4168 "generated/gram.tab.c"
    break;

  case 166: /* alter_cmd: ADD opt_column column_def  */
#line 739 "gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_COLUMN, (yyvsp[0].node), NULL, 0); }
#line 4174 "generated/gram.tab.c"
    break;

  case 167: /* alter_cmd: DROP opt_column opt_if_exists ColId opt_cascade_restrict  */
#line 741 "gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_DROP_COLUMN, NULL, (yyvsp[-1].str), (yyvsp[-2].ival)); }
#line 4180 "generated/gram.tab.c"
    break;

  case 170: /* createdb_stmt: CREATE DATABASE ColId opt_createdb_options  */
#line 751 "gram.y"
                                { (yyval.node) = sp_create_database(CTX, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4186 "generated/gram.tab.c"
    break;

  case 171: /* opt_createdb_options: WITH createdb_opt_list  */
#line 755 "gram.y"
                                                { (yyval.list) = (yyvsp[0].list); }
#line 4192 "generated/gram.tab.c"
    break;

  case 173: /* opt_createdb_options: %empty  */
#line 757 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 4198 "generated/gram.tab.c"
    break;

  case 174: /* def_list: def_elem  */
#line 761 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4204 "generated/gram.tab.c"
    break;

  case 175: /* def_list: def_list ',' def_elem  */
#line 762 "gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4210 "generated/gram.tab.c"
    break;

  case 176: /* createdb_opt_list: createdb_elem  */
#line 766 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4216 "generated/gram.tab.c"
    break;

  case 177: /* createdb_opt_list: createdb_opt_list createdb_elem  */
#line 767 "gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 4222 "generated/gram.tab.c"
    break;

  case 178: /* createdb_elem: ColId opt_equals def_value  */
#line 772 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[-2].str), (yyvsp[0].node)); }
#line 4228 "generated/gram.tab.c"
    break;

  case 179: /* def_elem: def_name opt_equals def_value  */
#line 777 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[-2].str), (yyvsp[0].node)); }
#line 4234 "generated/gram.tab.c"
    break;

  case 180: /* def_elem: def_name  */
#line 779 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[0].str), NULL); }
#line 4240 "generated/gram.tab.c"
    break;

  case 182: /* def_name: ANALYZE  */
#line 784 "gram.y"
                                                                { (yyval.str) = "analyze"; }
#line 4246 "generated/gram.tab.c"
    break;

  case 183: /* def_name: ANALYSE  */
#line 785 "gram.y"
                                                                { (yyval.str) = "analyze"; }
#line 4252 "generated/gram.tab.c"
    break;

  case 184: /* def_name: FULL  */
#line 786 "gram.y"
                                                                { (yyval.str) = "full"; }
#line 4258 "generated/gram.tab.c"
    break;

  case 187: /* def_value: SCONST  */
#line 795 "gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4264 "generated/gram.tab.c"
    break;

  case 188: /* def_value: signed_iconst  */
#line 796 "gram.y"
                                                        { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 4270 "generated/gram.tab.c"
    break;

  case 189: /* def_value: ColId  */
#line 797 "gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4276 "generated/gram.tab.c"
    break;

  case 190: /* def_value: TRUE_P  */
#line 798 "gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4282 "generated/gram.tab.c"
    break;

  case 191: /* def_value: FALSE_P  */
#line 799 "gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 4288 "generated/gram.tab.c"
    break;

  case 192: /* def_value: ON  */
#line 800 "gram.y"
                                                                        { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4294 "generated/gram.tab.c"
    break;

  case 193: /* signed_iconst: ICONST  */
#line 804 "gram.y"
                                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4300 "generated/gram.tab.c"
    break;

  case 194: /* signed_iconst: '+' ICONST  */
#line 805 "gram.y"
                                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4306 "generated/gram.tab.c"
    break;

  case 195: /* signed_iconst: '-' ICONST  */
#line 806 "gram.y"
                                                                { (yyval.ival) = -(yyvsp[0].ival); }
#line 4312 "generated/gram.tab.c"
    break;

  case 196: /* transaction_stmt: BEGIN_P opt_work opt_transaction_modes  */
#line 815 "gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_BEGIN, (yyvsp[0].str)); }
#line 4318 "generated/gram.tab.c"
    break;

  case 197: /* transaction_stmt: START TRANSACTION opt_transaction_modes  */
#line 817 "gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_BEGIN, (yyvsp[0].str)); }
#line 4324 "generated/gram.tab.c"
    break;

  case 198: /* transaction_stmt: COMMIT opt_work  */
#line 819 "gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
#line 4330 "generated/gram.tab.c"
    break;

  case 199: /* transaction_stmt: END opt_work  */
#line 821 "gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
#line 4336 "generated/gram.tab.c"
    break;

  case 200: /* transaction_stmt: ROLLBACK opt_work  */
#line 823 "gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_ROLLBACK, NULL); }
#line 4342 "generated/gram.tab.c"
    break;

  case 204: /* opt_transaction_modes: transaction_mode_list  */
#line 833 "gram.y"
                                                { (yyval.str) = (yyvsp[0].str); }
#line 4348 "generated/gram.tab.c"
    break;

  case 205: /* opt_transaction_modes: %empty  */
#line 834 "gram.y"
                                                                { (yyval.str) = NULL; }
#line 4354 "generated/gram.tab.c"
    break;

  case 206: /* transaction_mode_list: transaction_mode  */
#line 838 "gram.y"
                                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4360 "generated/gram.tab.c"
    break;

  case 207: /* transaction_mode_list: transaction_mode_list ',' transaction_mode  */
#line 840 "gram.y"
                                { (yyval.str) = (yyvsp[-2].str) ? (yyvsp[-2].str) : (yyvsp[0].str); }
#line 4366 "generated/gram.tab.c"
    break;

  case 208: /* transaction_mode: ISOLATION LEVEL iso_level  */
#line 844 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4372 "generated/gram.tab.c"
    break;

  case 209: /* transaction_mode: READ ONLY  */
#line 845 "gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4378 "generated/gram.tab.c"
    break;

  case 210: /* transaction_mode: READ WRITE  */
#line 846 "gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4384 "generated/gram.tab.c"
    break;

  case 211: /* transaction_mode: DEFERRABLE  */
#line 847 "gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4390 "generated/gram.tab.c"
    break;

  case 212: /* transaction_mode: NOT DEFERRABLE  */
#line 848 "gram.y"
                                                                        { (yyval.str) = NULL; }
#line 4396 "generated/gram.tab.c"
    break;

  case 213: /* iso_level: READ COMMITTED  */
#line 852 "gram.y"
                                                        { (yyval.str) = "read committed"; }
#line 4402 "generated/gram.tab.c"
    break;

  case 214: /* iso_level: READ UNCOMMITTED  */
#line 853 "gram.y"
                                                        { (yyval.str) = "read uncommitted"; }
#line 4408 "generated/gram.tab.c"
    break;

  case 215: /* iso_level: REPEATABLE READ  */
#line 854 "gram.y"
                                                        { (yyval.str) = "repeatable read"; }
#line 4414 "generated/gram.tab.c"
    break;

  case 216: /* iso_level: SERIALIZABLE  */
#line 855 "gram.y"
                                                        { (yyval.str) = "serializable"; }
#line 4420 "generated/gram.tab.c"
    break;

  case 217: /* copy_stmt: COPY relation_expr opt_col_list FROM copy_source opt_copy_options  */
#line 861 "gram.y"
                                { (yyval.node) = sp_copy(CTX, (yyvsp[-4].node), (yyvsp[-3].strlist), 1, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4426 "generated/gram.tab.c"
    break;

  case 218: /* copy_stmt: COPY relation_expr opt_col_list TO copy_dest opt_copy_options  */
#line 864 "gram.y"
                                { (yyval.node) = sp_copy(CTX, (yyvsp[-4].node), (yyvsp[-3].strlist), 0, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4432 "generated/gram.tab.c"
    break;

  case 219: /* opt_col_list: '(' column_list ')'  */
#line 868 "gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 4438 "generated/gram.tab.c"
    break;

  case 220: /* opt_col_list: %empty  */
#line 869 "gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 4444 "generated/gram.tab.c"
    break;

  case 221: /* copy_source: STDIN  */
#line 873 "gram.y"
                                                                { (yyval.str) = NULL; }
#line 4450 "generated/gram.tab.c"
    break;

  case 222: /* copy_source: SCONST  */
#line 874 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4456 "generated/gram.tab.c"
    break;

  case 223: /* copy_dest: STDOUT  */
#line 878 "gram.y"
                                                                { (yyval.str) = NULL; }
#line 4462 "generated/gram.tab.c"
    break;

  case 224: /* copy_dest: SCONST  */
#line 879 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4468 "generated/gram.tab.c"
    break;

  case 225: /* opt_copy_options: WITH '(' def_list ')'  */
#line 883 "gram.y"
                                                                { (yyval.list) = (yyvsp[-1].list); }
#line 4474 "generated/gram.tab.c"
    break;

  case 226: /* opt_copy_options: copy_opt_list_legacy  */
#line 884 "gram.y"
                                                                { (yyval.list) = (yyvsp[0].list); }
#line 4480 "generated/gram.tab.c"
    break;

  case 227: /* opt_copy_options: %empty  */
#line 885 "gram.y"
                                                                                { (yyval.list) = NULL; }
#line 4486 "generated/gram.tab.c"
    break;

  case 228: /* copy_opt_list_legacy: copy_opt_legacy  */
#line 890 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4492 "generated/gram.tab.c"
    break;

  case 229: /* copy_opt_list_legacy: copy_opt_list_legacy copy_opt_legacy  */
#line 892 "gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 4498 "generated/gram.tab.c"
    break;

  case 230: /* copy_opt_legacy: FREEZE  */
#line 896 "gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "freeze",
								sp_bool_const(CTX, 1)); }
#line 4505 "generated/gram.tab.c"
    break;

  case 231: /* copy_opt_legacy: CSV  */
#line 898 "gram.y"
                                                { (yyval.node) = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "csv")); }
#line 4512 "generated/gram.tab.c"
    break;

  case 232: /* copy_opt_legacy: BINARY  */
#line 900 "gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "binary")); }
#line 4519 "generated/gram.tab.c"
    break;

  case 233: /* copy_opt_legacy: HEADER  */
#line 902 "gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "header",
								sp_bool_const(CTX, 1)); }
#line 4526 "generated/gram.tab.c"
    break;

  case 234: /* copy_opt_legacy: DELIMITER SCONST  */
#line 905 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "delimiter",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4533 "generated/gram.tab.c"
    break;

  case 235: /* copy_opt_legacy: QUOTE SCONST  */
#line 908 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "quote",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4540 "generated/gram.tab.c"
    break;

  case 236: /* copy_opt_legacy: ESCAPE SCONST  */
#line 911 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "escape",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4547 "generated/gram.tab.c"
    break;

  case 237: /* copy_opt_legacy: NULL_P SCONST  */
#line 914 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "null",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4554 "generated/gram.tab.c"
    break;

  case 238: /* copy_opt_legacy: FORCE QUOTE column_list  */
#line 917 "gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "force_quote", NULL); }
#line 4560 "generated/gram.tab.c"
    break;

  case 239: /* vacuum_stmt: VACUUM '(' def_list ')' opt_qualified_name_list  */
#line 922 "gram.y"
                                { (yyval.node) = sp_vacuum_opts(CTX, (yyvsp[-2].list), (yyvsp[0].list)); }
#line 4566 "generated/gram.tab.c"
    break;

  case 240: /* vacuum_stmt: VACUUM opt_analyze_kw opt_qualified_name_list  */
#line 924 "gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 1, (yyvsp[-1].ival), (yyvsp[0].list)); }
#line 4572 "generated/gram.tab.c"
    break;

  case 241: /* vacuum_stmt: ANALYZE opt_qualified_name_list  */
#line 926 "gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 0, 1, (yyvsp[0].list)); }
#line 4578 "generated/gram.tab.c"
    break;

  case 242: /* vacuum_stmt: ANALYSE opt_qualified_name_list  */
#line 928 "gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 0, 1, (yyvsp[0].list)); }
#line 4584 "generated/gram.tab.c"
    break;

  case 243: /* opt_analyze_kw: ANALYZE  */
#line 932 "gram.y"
                                                                { (yyval.ival) = 1; }
#line 4590 "generated/gram.tab.c"
    break;

  case 244: /* opt_analyze_kw: ANALYSE  */
#line 933 "gram.y"
                                                                { (yyval.ival) = 1; }
#line 4596 "generated/gram.tab.c"
    break;

  case 245: /* opt_analyze_kw: VERBOSE opt_analyze_kw  */
#line 934 "gram.y"
                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4602 "generated/gram.tab.c"
    break;

  case 246: /* opt_analyze_kw: FULL opt_analyze_kw  */
#line 935 "gram.y"
                                                        { (yyval.ival) = (yyvsp[0].ival); }
#line 4608 "generated/gram.tab.c"
    break;

  case 247: /* opt_analyze_kw: %empty  */
#line 936 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 4614 "generated/gram.tab.c"
    break;

  case 249: /* opt_qualified_name_list: %empty  */
#line 941 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 4620 "generated/gram.tab.c"
    break;

  case 250: /* truncate_stmt: TRUNCATE opt_table_kw qualified_name_list opt_restart_identity opt_cascade_restrict  */
#line 947 "gram.y"
                                { (yyval.node) = sp_truncate(CTX, (yyvsp[-2].list), (yyvsp[-1].ival), 0); }
#line 4626 "generated/gram.tab.c"
    break;

  case 254: /* opt_restart_identity: RESTART IDENTITY  */
#line 957 "gram.y"
                                                        { (yyval.ival) = 1; }
#line 4632 "generated/gram.tab.c"
    break;

  case 255: /* opt_restart_identity: CONTINUE IDENTITY  */
#line 958 "gram.y"
                                                { (yyval.ival) = 0; }
#line 4638 "generated/gram.tab.c"
    break;

  case 256: /* opt_restart_identity: %empty  */
#line 959 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 4644 "generated/gram.tab.c"
    break;

  case 257: /* variable_stmt: SET var_name opt_set_to var_value_list  */
#line 964 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4650 "generated/gram.tab.c"
    break;

  case 258: /* variable_stmt: SET LOCAL var_name opt_set_to var_value_list  */
#line 966 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET_LOCAL, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4656 "generated/gram.tab.c"
    break;

  case 259: /* variable_stmt: SET SESSION var_name opt_set_to var_value_list  */
#line 968 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4662 "generated/gram.tab.c"
    break;

  case 260: /* variable_stmt: SET TIME ZONE var_value  */
#line 970 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, "timezone",
									   L1((yyvsp[0].node))); }
#line 4669 "generated/gram.tab.c"
    break;

  case 261: /* variable_stmt: RESET var_name  */
#line 973 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET, (yyvsp[0].str), NULL); }
#line 4675 "generated/gram.tab.c"
    break;

  case 262: /* variable_stmt: RESET ALL  */
#line 975 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL, NULL, NULL); }
#line 4681 "generated/gram.tab.c"
    break;

  case 263: /* variable_stmt: SHOW var_name  */
#line 977 "gram.y"
                                { (yyval.node) = sp_variable_show(CTX, (yyvsp[0].str)); }
#line 4687 "generated/gram.tab.c"
    break;

  case 264: /* variable_stmt: SHOW ALL  */
#line 979 "gram.y"
                                { (yyval.node) = sp_variable_show(CTX, "all"); }
#line 4693 "generated/gram.tab.c"
    break;

  case 265: /* variable_stmt: DISCARD ALL  */
#line 981 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard", NULL); }
#line 4700 "generated/gram.tab.c"
    break;

  case 266: /* variable_stmt: DISCARD PLANS  */
#line 984 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_plans", NULL); }
#line 4707 "generated/gram.tab.c"
    break;

  case 267: /* variable_stmt: DISCARD SEQUENCES  */
#line 987 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_sequences", NULL); }
#line 4714 "generated/gram.tab.c"
    break;

  case 268: /* variable_stmt: DISCARD TEMP  */
#line 990 "gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_temp", NULL); }
#line 4721 "generated/gram.tab.c"
    break;

  case 272: /* var_name: ColId  */
#line 1001 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4727 "generated/gram.tab.c"
    break;

  case 273: /* var_name: ColId '.' ColId  */
#line 1003 "gram.y"
                                {
					/* custom variable class: keep "class.name" */
					char *buf = sp_arena_strdup(CTX, (yyvsp[-2].str),
												strlen((yyvsp[-2].str)) + strlen((yyvsp[0].str)) + 1);
					strcpy(buf, (yyvsp[-2].str));
					strcat(buf, ".");
					strcat(buf, (yyvsp[0].str));
					(yyval.str) = buf;
				}
#line 4741 "generated/gram.tab.c"
    break;

  case 274: /* var_value_list: var_value  */
#line 1015 "gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4747 "generated/gram.tab.c"
    break;

  case 275: /* var_value_list: var_value_list ',' var_value  */
#line 1016 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4753 "generated/gram.tab.c"
    break;

  case 276: /* var_value: SCONST  */
#line 1020 "gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4759 "generated/gram.tab.c"
    break;

  case 277: /* var_value: signed_iconst  */
#line 1021 "gram.y"
                                                        { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 4765 "generated/gram.tab.c"
    break;

  case 278: /* var_value: FCONST  */
#line 1022 "gram.y"
                                                                { (yyval.node) = sp_float_const(CTX, (yyvsp[0].str)); }
#line 4771 "generated/gram.tab.c"
    break;

  case 279: /* var_value: ColId  */
#line 1023 "gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4777 "generated/gram.tab.c"
    break;

  case 280: /* var_value: TRUE_P  */
#line 1024 "gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4783 "generated/gram.tab.c"
    break;

  case 281: /* var_value: FALSE_P  */
#line 1025 "gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 4789 "generated/gram.tab.c"
    break;

  case 282: /* var_value: DEFAULT  */
#line 1026 "gram.y"
                                                                { (yyval.node) = sp_null_const(CTX); }
#line 4795 "generated/gram.tab.c"
    break;

  case 283: /* explain_stmt: EXPLAIN opt_explain_options stmt  */
#line 1031 "gram.y"
                                { (yyval.node) = sp_explain(CTX, (yyvsp[0].node), (yyvsp[-1].list)); }
#line 4801 "generated/gram.tab.c"
    break;

  case 284: /* opt_explain_options: '(' def_list ')'  */
#line 1035 "gram.y"
                                                        { (yyval.list) = (yyvsp[-1].list); }
#line 4807 "generated/gram.tab.c"
    break;

  case 285: /* opt_explain_options: ANALYZE  */
#line 1036 "gram.y"
                                                                { (yyval.list) = L1(sp_def_elem(CTX, "analyze",
										sp_bool_const(CTX, 1))); }
#line 4814 "generated/gram.tab.c"
    break;

  case 286: /* opt_explain_options: VERBOSE  */
#line 1038 "gram.y"
                                                                { (yyval.list) = L1(sp_def_elem(CTX, "verbose",
										sp_bool_const(CTX, 1))); }
#line 4821 "generated/gram.tab.c"
    break;

  case 287: /* opt_explain_options: %empty  */
#line 1040 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 4827 "generated/gram.tab.c"
    break;

  case 288: /* expr_list: a_expr  */
#line 1048 "gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 4833 "generated/gram.tab.c"
    break;

  case 289: /* expr_list: expr_list ',' a_expr  */
#line 1049 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4839 "generated/gram.tab.c"
    break;

  case 291: /* a_expr: a_expr OR a_expr  */
#line 1055 "gram.y"
                                { (yyval.node) = BOOLOP(SP_BOOL_OR, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4845 "generated/gram.tab.c"
    break;

  case 292: /* a_expr: a_expr AND a_expr  */
#line 1057 "gram.y"
                                { (yyval.node) = BOOLOP(SP_BOOL_AND, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4851 "generated/gram.tab.c"
    break;

  case 293: /* a_expr: NOT a_expr  */
#line 1059 "gram.y"
                                { (yyval.node) = sp_bool_expr(CTX, SP_BOOL_NOT, L1((yyvsp[0].node))); }
#line 4857 "generated/gram.tab.c"
    break;

  case 294: /* a_expr: a_expr IS NULL_P  */
#line 1061 "gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-2].node), 0); }
#line 4863 "generated/gram.tab.c"
    break;

  case 295: /* a_expr: a_expr IS NOT NULL_P  */
#line 1063 "gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-3].node), 1); }
#line 4869 "generated/gram.tab.c"
    break;

  case 296: /* a_expr: a_expr ISNULL  */
#line 1065 "gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-1].node), 0); }
#line 4875 "generated/gram.tab.c"
    break;

  case 297: /* a_expr: a_expr NOTNULL  */
#line 1067 "gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-1].node), 1); }
#line 4881 "generated/gram.tab.c"
    break;

  case 298: /* a_expr: a_expr IS TRUE_P  */
#line 1069 "gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_TRUE); }
#line 4887 "generated/gram.tab.c"
    break;

  case 299: /* a_expr: a_expr IS NOT TRUE_P  */
#line 1071 "gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_TRUE); }
#line 4893 "generated/gram.tab.c"
    break;

  case 300: /* a_expr: a_expr IS FALSE_P  */
#line 1073 "gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_FALSE); }
#line 4899 "generated/gram.tab.c"
    break;

  case 301: /* a_expr: a_expr IS NOT FALSE_P  */
#line 1075 "gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_FALSE); }
#line 4905 "generated/gram.tab.c"
    break;

  case 302: /* a_expr: a_expr IS UNKNOWN  */
#line 1077 "gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_UNKNOWN); }
#line 4911 "generated/gram.tab.c"
    break;

  case 303: /* a_expr: a_expr IS NOT UNKNOWN  */
#line 1079 "gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_UNKNOWN); }
#line 4917 "generated/gram.tab.c"
    break;

  case 304: /* a_expr: a_expr '=' a_expr  */
#line 1080 "gram.y"
                                                        { (yyval.node) = OPEXPR("=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4923 "generated/gram.tab.c"
    break;

  case 305: /* a_expr: a_expr NOT_EQUALS a_expr  */
#line 1081 "gram.y"
                                                        { (yyval.node) = OPEXPR("<>", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4929 "generated/gram.tab.c"
    break;

  case 306: /* a_expr: a_expr '<' a_expr  */
#line 1082 "gram.y"
                                                        { (yyval.node) = OPEXPR("<", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4935 "generated/gram.tab.c"
    break;

  case 307: /* a_expr: a_expr '>' a_expr  */
#line 1083 "gram.y"
                                                        { (yyval.node) = OPEXPR(">", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4941 "generated/gram.tab.c"
    break;

  case 308: /* a_expr: a_expr LESS_EQUALS a_expr  */
#line 1084 "gram.y"
                                                        { (yyval.node) = OPEXPR("<=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4947 "generated/gram.tab.c"
    break;

  case 309: /* a_expr: a_expr GREATER_EQUALS a_expr  */
#line 1085 "gram.y"
                                                        { (yyval.node) = OPEXPR(">=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4953 "generated/gram.tab.c"
    break;

  case 310: /* a_expr: a_expr BETWEEN b_expr AND b_expr  */
#line 1087 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_BETWEEN, NULL, (yyvsp[-4].node),
								 sp_values_row(CTX, L2((yyvsp[-2].node), (yyvsp[0].node)))); }
#line 4960 "generated/gram.tab.c"
    break;

  case 311: /* a_expr: a_expr NOT BETWEEN b_expr AND b_expr  */
#line 1090 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_BETWEEN, NULL, (yyvsp[-5].node),
								 sp_values_row(CTX, L2((yyvsp[-2].node), (yyvsp[0].node)))); }
#line 4967 "generated/gram.tab.c"
    break;

  case 312: /* a_expr: a_expr IN_P '(' expr_list ')'  */
#line 1093 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_IN, NULL, (yyvsp[-4].node),
								 sp_values_row(CTX, (yyvsp[-1].list))); }
#line 4974 "generated/gram.tab.c"
    break;

  case 313: /* a_expr: a_expr NOT IN_P '(' expr_list ')'  */
#line 1096 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, (yyvsp[-5].node),
								 sp_values_row(CTX, (yyvsp[-1].list))); }
#line 4981 "generated/gram.tab.c"
    break;

  case 314: /* a_expr: a_expr IN_P '(' select_stmt ')'  */
#line 1099 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_IN, NULL, (yyvsp[-4].node),
						sp_sublink(CTX, SP_SUBLINK_ANY, (yyvsp[-4].node), (yyvsp[-1].node))); }
#line 4988 "generated/gram.tab.c"
    break;

  case 315: /* a_expr: a_expr NOT IN_P '(' select_stmt ')'  */
#line 1102 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, (yyvsp[-5].node),
						sp_sublink(CTX, SP_SUBLINK_ALL, (yyvsp[-5].node), (yyvsp[-1].node))); }
#line 4995 "generated/gram.tab.c"
    break;

  case 316: /* a_expr: a_expr LIKE a_expr  */
#line 1105 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_LIKE, NULL, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5001 "generated/gram.tab.c"
    break;

  case 317: /* a_expr: a_expr NOT LIKE a_expr  */
#line 1107 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_LIKE, NULL, (yyvsp[-3].node), (yyvsp[0].node)); }
#line 5007 "generated/gram.tab.c"
    break;

  case 318: /* a_expr: a_expr ILIKE a_expr  */
#line 1109 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_ILIKE, NULL, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5013 "generated/gram.tab.c"
    break;

  case 319: /* a_expr: a_expr NOT ILIKE a_expr  */
#line 1111 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_ILIKE, NULL, (yyvsp[-3].node), (yyvsp[0].node)); }
#line 5019 "generated/gram.tab.c"
    break;

  case 320: /* a_expr: a_expr qual_Op a_expr  */
#line 1113 "gram.y"
                                { (yyval.node) = OPEXPR((yyvsp[-1].str), (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5025 "generated/gram.tab.c"
    break;

  case 321: /* a_expr: a_expr '+' a_expr  */
#line 1114 "gram.y"
                                                        { (yyval.node) = OPEXPR("+", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5031 "generated/gram.tab.c"
    break;

  case 322: /* a_expr: a_expr '-' a_expr  */
#line 1115 "gram.y"
                                                        { (yyval.node) = OPEXPR("-", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5037 "generated/gram.tab.c"
    break;

  case 323: /* a_expr: a_expr '*' a_expr  */
#line 1116 "gram.y"
                                                        { (yyval.node) = OPEXPR("*", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5043 "generated/gram.tab.c"
    break;

  case 324: /* a_expr: a_expr '/' a_expr  */
#line 1117 "gram.y"
                                                        { (yyval.node) = OPEXPR("/", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5049 "generated/gram.tab.c"
    break;

  case 325: /* a_expr: a_expr '%' a_expr  */
#line 1118 "gram.y"
                                                        { (yyval.node) = OPEXPR("%", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5055 "generated/gram.tab.c"
    break;

  case 326: /* a_expr: a_expr '^' a_expr  */
#line 1119 "gram.y"
                                                        { (yyval.node) = OPEXPR("^", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5061 "generated/gram.tab.c"
    break;

  case 327: /* a_expr: '-' a_expr  */
#line 1121 "gram.y"
                                {
					if ((yyvsp[0].node) && 0) { /* folded in analysis */ }
					(yyval.node) = OPEXPR("-", NULL, (yyvsp[0].node));
				}
#line 5070 "generated/gram.tab.c"
    break;

  case 328: /* a_expr: '+' a_expr  */
#line 1125 "gram.y"
                                                { (yyval.node) = (yyvsp[0].node); }
#line 5076 "generated/gram.tab.c"
    break;

  case 329: /* a_expr: a_expr TYPECAST typename  */
#line 1127 "gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5082 "generated/gram.tab.c"
    break;

  case 330: /* a_expr: a_expr COLLATE qual_ColId  */
#line 1129 "gram.y"
                                { (yyval.node) = sp_collate_clause(CTX, (yyvsp[-2].node), (yyvsp[0].strlist)); }
#line 5088 "generated/gram.tab.c"
    break;

  case 331: /* qual_ColId: ColId  */
#line 1137 "gram.y"
                                                        { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5094 "generated/gram.tab.c"
    break;

  case 332: /* qual_ColId: ColId '.' ColId  */
#line 1138 "gram.y"
                                                { (yyval.strlist) = S2((yyvsp[-2].str), (yyvsp[0].str)); }
#line 5100 "generated/gram.tab.c"
    break;

  case 333: /* qual_ColId: DEFAULT  */
#line 1139 "gram.y"
                                                        { (yyval.strlist) = S1("default"); }
#line 5106 "generated/gram.tab.c"
    break;

  case 334: /* qual_ColId: ColId '.' DEFAULT  */
#line 1140 "gram.y"
                                                { (yyval.strlist) = S2((yyvsp[-2].str), "default"); }
#line 5112 "generated/gram.tab.c"
    break;

  case 336: /* b_expr: b_expr '=' b_expr  */
#line 1146 "gram.y"
                                                        { (yyval.node) = OPEXPR("=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5118 "generated/gram.tab.c"
    break;

  case 337: /* b_expr: b_expr NOT_EQUALS b_expr  */
#line 1147 "gram.y"
                                                        { (yyval.node) = OPEXPR("<>", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5124 "generated/gram.tab.c"
    break;

  case 338: /* b_expr: b_expr '<' b_expr  */
#line 1148 "gram.y"
                                                        { (yyval.node) = OPEXPR("<", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5130 "generated/gram.tab.c"
    break;

  case 339: /* b_expr: b_expr '>' b_expr  */
#line 1149 "gram.y"
                                                        { (yyval.node) = OPEXPR(">", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5136 "generated/gram.tab.c"
    break;

  case 340: /* b_expr: b_expr LESS_EQUALS b_expr  */
#line 1150 "gram.y"
                                                        { (yyval.node) = OPEXPR("<=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5142 "generated/gram.tab.c"
    break;

  case 341: /* b_expr: b_expr GREATER_EQUALS b_expr  */
#line 1151 "gram.y"
                                                        { (yyval.node) = OPEXPR(">=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5148 "generated/gram.tab.c"
    break;

  case 342: /* b_expr: b_expr qual_Op b_expr  */
#line 1152 "gram.y"
                                                        { (yyval.node) = OPEXPR((yyvsp[-1].str), (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5154 "generated/gram.tab.c"
    break;

  case 343: /* b_expr: b_expr '+' b_expr  */
#line 1153 "gram.y"
                                                        { (yyval.node) = OPEXPR("+", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5160 "generated/gram.tab.c"
    break;

  case 344: /* b_expr: b_expr '-' b_expr  */
#line 1154 "gram.y"
                                                        { (yyval.node) = OPEXPR("-", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5166 "generated/gram.tab.c"
    break;

  case 345: /* b_expr: b_expr '*' b_expr  */
#line 1155 "gram.y"
                                                        { (yyval.node) = OPEXPR("*", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5172 "generated/gram.tab.c"
    break;

  case 346: /* b_expr: b_expr '/' b_expr  */
#line 1156 "gram.y"
                                                        { (yyval.node) = OPEXPR("/", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5178 "generated/gram.tab.c"
    break;

  case 347: /* b_expr: b_expr '%' b_expr  */
#line 1157 "gram.y"
                                                        { (yyval.node) = OPEXPR("%", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5184 "generated/gram.tab.c"
    break;

  case 348: /* b_expr: b_expr '^' b_expr  */
#line 1158 "gram.y"
                                                        { (yyval.node) = OPEXPR("^", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5190 "generated/gram.tab.c"
    break;

  case 349: /* b_expr: '-' b_expr  */
#line 1159 "gram.y"
                                                { (yyval.node) = OPEXPR("-", NULL, (yyvsp[0].node)); }
#line 5196 "generated/gram.tab.c"
    break;

  case 350: /* b_expr: '+' b_expr  */
#line 1160 "gram.y"
                                                { (yyval.node) = (yyvsp[0].node); }
#line 5202 "generated/gram.tab.c"
    break;

  case 351: /* b_expr: b_expr TYPECAST typename  */
#line 1162 "gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5208 "generated/gram.tab.c"
    break;

  case 352: /* b_expr: b_expr COLLATE qual_ColId  */
#line 1164 "gram.y"
                                { (yyval.node) = sp_collate_clause(CTX, (yyvsp[-2].node), (yyvsp[0].strlist)); }
#line 5214 "generated/gram.tab.c"
    break;

  case 353: /* qual_Op: Op  */
#line 1174 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 5220 "generated/gram.tab.c"
    break;

  case 354: /* qual_Op: OPERATOR '(' operator_name ')'  */
#line 1175 "gram.y"
                                                        { (yyval.str) = (yyvsp[-1].str); }
#line 5226 "generated/gram.tab.c"
    break;

  case 355: /* qual_Op: OPERATOR '(' ColId '.' operator_name ')'  */
#line 1176 "gram.y"
                                                                 { (yyval.str) = (yyvsp[-1].str); }
#line 5232 "generated/gram.tab.c"
    break;

  case 356: /* operator_name: Op  */
#line 1180 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 5238 "generated/gram.tab.c"
    break;

  case 357: /* operator_name: '='  */
#line 1181 "gram.y"
                                                                { (yyval.str) = "="; }
#line 5244 "generated/gram.tab.c"
    break;

  case 358: /* operator_name: '<'  */
#line 1182 "gram.y"
                                                                { (yyval.str) = "<"; }
#line 5250 "generated/gram.tab.c"
    break;

  case 359: /* operator_name: '>'  */
#line 1183 "gram.y"
                                                                { (yyval.str) = ">"; }
#line 5256 "generated/gram.tab.c"
    break;

  case 360: /* operator_name: LESS_EQUALS  */
#line 1184 "gram.y"
                                                        { (yyval.str) = "<="; }
#line 5262 "generated/gram.tab.c"
    break;

  case 361: /* operator_name: GREATER_EQUALS  */
#line 1185 "gram.y"
                                                        { (yyval.str) = ">="; }
#line 5268 "generated/gram.tab.c"
    break;

  case 362: /* operator_name: NOT_EQUALS  */
#line 1186 "gram.y"
                                                        { (yyval.str) = "<>"; }
#line 5274 "generated/gram.tab.c"
    break;

  case 363: /* operator_name: '+'  */
#line 1187 "gram.y"
                                                                { (yyval.str) = "+"; }
#line 5280 "generated/gram.tab.c"
    break;

  case 364: /* operator_name: '-'  */
#line 1188 "gram.y"
                                                                { (yyval.str) = "-"; }
#line 5286 "generated/gram.tab.c"
    break;

  case 365: /* operator_name: '*'  */
#line 1189 "gram.y"
                                                                { (yyval.str) = "*"; }
#line 5292 "generated/gram.tab.c"
    break;

  case 366: /* operator_name: '/'  */
#line 1190 "gram.y"
                                                                { (yyval.str) = "/"; }
#line 5298 "generated/gram.tab.c"
    break;

  case 367: /* operator_name: '%'  */
#line 1191 "gram.y"
                                                                { (yyval.str) = "%"; }
#line 5304 "generated/gram.tab.c"
    break;

  case 368: /* operator_name: '^'  */
#line 1192 "gram.y"
                                                                { (yyval.str) = "^"; }
#line 5310 "generated/gram.tab.c"
    break;

  case 370: /* primary_expr: ICONST  */
#line 1197 "gram.y"
                                                                { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 5316 "generated/gram.tab.c"
    break;

  case 371: /* primary_expr: FCONST  */
#line 1198 "gram.y"
                                                                { (yyval.node) = sp_float_const(CTX, (yyvsp[0].str)); }
#line 5322 "generated/gram.tab.c"
    break;

  case 372: /* primary_expr: SCONST  */
#line 1199 "gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 5328 "generated/gram.tab.c"
    break;

  case 373: /* primary_expr: TRUE_P  */
#line 1200 "gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 5334 "generated/gram.tab.c"
    break;

  case 374: /* primary_expr: FALSE_P  */
#line 1201 "gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 5340 "generated/gram.tab.c"
    break;

  case 375: /* primary_expr: NULL_P  */
#line 1202 "gram.y"
                                                                { (yyval.node) = sp_null_const(CTX); }
#line 5346 "generated/gram.tab.c"
    break;

  case 376: /* primary_expr: PARAM  */
#line 1203 "gram.y"
                                                                { (yyval.node) = sp_param_ref(CTX, (int) (yyvsp[0].ival)); }
#line 5352 "generated/gram.tab.c"
    break;

  case 378: /* primary_expr: '(' a_expr ')'  */
#line 1205 "gram.y"
                                                        { (yyval.node) = (yyvsp[-1].node); }
#line 5358 "generated/gram.tab.c"
    break;

  case 379: /* primary_expr: '(' select_stmt ')'  */
#line 1207 "gram.y"
                                { (yyval.node) = sp_sublink(CTX, SP_SUBLINK_SCALAR, NULL, (yyvsp[-1].node)); }
#line 5364 "generated/gram.tab.c"
    break;

  case 380: /* primary_expr: EXISTS '(' select_stmt ')'  */
#line 1209 "gram.y"
                                { (yyval.node) = sp_sublink(CTX, SP_SUBLINK_EXISTS, NULL, (yyvsp[-1].node)); }
#line 5370 "generated/gram.tab.c"
    break;

  case 382: /* primary_expr: CAST '(' a_expr AS typename ')'  */
#line 1212 "gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-3].node), (yyvsp[-1].node)); }
#line 5376 "generated/gram.tab.c"
    break;

  case 383: /* primary_expr: COALESCE '(' expr_list ')'  */
#line 1214 "gram.y"
                                { (yyval.node) = sp_coalesce(CTX, (yyvsp[-1].list)); }
#line 5382 "generated/gram.tab.c"
    break;

  case 384: /* primary_expr: NULLIF '(' a_expr ',' a_expr ')'  */
#line 1216 "gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NULLIF, NULL, (yyvsp[-3].node), (yyvsp[-1].node)); }
#line 5388 "generated/gram.tab.c"
    break;

  case 385: /* primary_expr: CURRENT_TIMESTAMP  */
#line 1218 "gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX,
						SP_SVF_CURRENT_TIMESTAMP); }
#line 5395 "generated/gram.tab.c"
    break;

  case 386: /* primary_expr: CURRENT_DATE  */
#line 1221 "gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_DATE); }
#line 5401 "generated/gram.tab.c"
    break;

  case 387: /* primary_expr: CURRENT_TIME  */
#line 1223 "gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_TIME); }
#line 5407 "generated/gram.tab.c"
    break;

  case 388: /* primary_expr: LOCALTIMESTAMP  */
#line 1225 "gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_LOCALTIMESTAMP); }
#line 5413 "generated/gram.tab.c"
    break;

  case 389: /* primary_expr: CURRENT_USER  */
#line 1227 "gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_USER); }
#line 5419 "generated/gram.tab.c"
    break;

  case 390: /* primary_expr: SESSION_USER  */
#line 1229 "gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_SESSION_USER); }
#line 5425 "generated/gram.tab.c"
    break;

  case 391: /* primary_expr: USER  */
#line 1231 "gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_USER); }
#line 5431 "generated/gram.tab.c"
    break;

  case 392: /* primary_expr: TIMESTAMP opt_typmods SCONST  */
#line 1233 "gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("timestamp"), (yyvsp[-1].list), 0)); }
#line 5438 "generated/gram.tab.c"
    break;

  case 393: /* primary_expr: DATE SCONST  */
#line 1236 "gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("date"), NULL, 0)); }
#line 5445 "generated/gram.tab.c"
    break;

  case 394: /* primary_expr: TIME opt_typmods SCONST  */
#line 1239 "gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("time"), (yyvsp[-1].list), 0)); }
#line 5452 "generated/gram.tab.c"
    break;

  case 395: /* columnref: ColId  */
#line 1245 "gram.y"
                                { (yyval.node) = sp_column_ref(CTX, L1(sp_string(CTX, (yyvsp[0].str)))); }
#line 5458 "generated/gram.tab.c"
    break;

  case 396: /* columnref: ColId '.' ColId  */
#line 1247 "gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						L2(sp_string(CTX, (yyvsp[-2].str)), sp_string(CTX, (yyvsp[0].str)))); }
#line 5465 "generated/gram.tab.c"
    break;

  case 397: /* columnref: ColId '.' '*'  */
#line 1250 "gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						L2(sp_string(CTX, (yyvsp[-2].str)), sp_a_star(CTX))); }
#line 5472 "generated/gram.tab.c"
    break;

  case 398: /* columnref: ColId '.' ColId '.' ColId  */
#line 1253 "gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, (yyvsp[-4].str)),
								   sp_string(CTX, (yyvsp[-2].str))),
								sp_string(CTX, (yyvsp[0].str)))); }
#line 5481 "generated/gram.tab.c"
    break;

  case 399: /* columnref: ColId '.' ColId '.' '*'  */
#line 1258 "gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, (yyvsp[-4].str)),
								   sp_string(CTX, (yyvsp[-2].str))),
								sp_a_star(CTX))); }
#line 5490 "generated/gram.tab.c"
    break;

  case 400: /* func_expr: func_name '(' opt_func_args ')'  */
#line 1266 "gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-3].strlist), (yyvsp[-1].list), 0, 0); }
#line 5496 "generated/gram.tab.c"
    break;

  case 401: /* func_expr: func_name '(' '*' ')'  */
#line 1268 "gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-3].strlist), NULL, 1, 0); }
#line 5502 "generated/gram.tab.c"
    break;

  case 402: /* func_expr: func_name '(' DISTINCT func_args ')'  */
#line 1270 "gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-4].strlist), (yyvsp[-1].list), 0, 1); }
#line 5508 "generated/gram.tab.c"
    break;

  case 403: /* func_expr: func_name '(' ALL func_args ')'  */
#line 1272 "gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-4].strlist), (yyvsp[-1].list), 0, 0); }
#line 5514 "generated/gram.tab.c"
    break;

  case 404: /* func_name: ColId  */
#line 1276 "gram.y"
                                                                { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5520 "generated/gram.tab.c"
    break;

  case 405: /* func_name: ColId '.' ColId  */
#line 1277 "gram.y"
                                                        { (yyval.strlist) = S2((yyvsp[-2].str), (yyvsp[0].str)); }
#line 5526 "generated/gram.tab.c"
    break;

  case 407: /* opt_func_args: %empty  */
#line 1282 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 5532 "generated/gram.tab.c"
    break;

  case 408: /* func_args: a_expr  */
#line 1286 "gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 5538 "generated/gram.tab.c"
    break;

  case 409: /* func_args: func_args ',' a_expr  */
#line 1287 "gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 5544 "generated/gram.tab.c"
    break;

  case 410: /* case_expr: CASE a_expr case_when_list opt_case_else END  */
#line 1292 "gram.y"
                                { (yyval.node) = sp_case_expr(CTX, (yyvsp[-3].node), (yyvsp[-2].list), (yyvsp[-1].node)); }
#line 5550 "generated/gram.tab.c"
    break;

  case 411: /* case_expr: CASE case_when_list opt_case_else END  */
#line 1294 "gram.y"
                                { (yyval.node) = sp_case_expr(CTX, NULL, (yyvsp[-2].list), (yyvsp[-1].node)); }
#line 5556 "generated/gram.tab.c"
    break;

  case 412: /* case_when_list: WHEN a_expr THEN a_expr  */
#line 1299 "gram.y"
                                { (yyval.list) = L1(sp_case_when(CTX, (yyvsp[-2].node), (yyvsp[0].node))); }
#line 5562 "generated/gram.tab.c"
    break;

  case 413: /* case_when_list: case_when_list WHEN a_expr THEN a_expr  */
#line 1301 "gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_case_when(CTX, (yyvsp[-2].node), (yyvsp[0].node))); }
#line 5568 "generated/gram.tab.c"
    break;

  case 414: /* opt_case_else: ELSE a_expr  */
#line 1305 "gram.y"
                                                                { (yyval.node) = (yyvsp[0].node); }
#line 5574 "generated/gram.tab.c"
    break;

  case 415: /* opt_case_else: %empty  */
#line 1306 "gram.y"
                                                                { (yyval.node) = NULL; }
#line 5580 "generated/gram.tab.c"
    break;

  case 417: /* typename: INT opt_array_bounds  */
#line 1316 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5586 "generated/gram.tab.c"
    break;

  case 418: /* typename: INTEGER opt_array_bounds  */
#line 1318 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5592 "generated/gram.tab.c"
    break;

  case 419: /* typename: SMALLINT opt_array_bounds  */
#line 1320 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int2"), NULL, (yyvsp[0].ival)); }
#line 5598 "generated/gram.tab.c"
    break;

  case 420: /* typename: BIGINT opt_array_bounds  */
#line 1322 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int8"), NULL, (yyvsp[0].ival)); }
#line 5604 "generated/gram.tab.c"
    break;

  case 421: /* typename: REAL opt_array_bounds  */
#line 1324 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float4"), NULL, (yyvsp[0].ival)); }
#line 5610 "generated/gram.tab.c"
    break;

  case 422: /* typename: DOUBLE PRECISION opt_array_bounds  */
#line 1326 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float8"), NULL, (yyvsp[0].ival)); }
#line 5616 "generated/gram.tab.c"
    break;

  case 423: /* typename: FLOAT opt_typmods opt_array_bounds  */
#line 1328 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float8"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5622 "generated/gram.tab.c"
    break;

  case 424: /* typename: BOOLEAN opt_array_bounds  */
#line 1330 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bool"), NULL, (yyvsp[0].ival)); }
#line 5628 "generated/gram.tab.c"
    break;

  case 425: /* typename: CHAR opt_typmods opt_array_bounds  */
#line 1332 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bpchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5634 "generated/gram.tab.c"
    break;

  case 426: /* typename: CHARACTER opt_typmods opt_array_bounds  */
#line 1334 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bpchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5640 "generated/gram.tab.c"
    break;

  case 427: /* typename: CHARACTER VARYING opt_typmods opt_array_bounds  */
#line 1336 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("varchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5646 "generated/gram.tab.c"
    break;

  case 428: /* typename: VARCHAR opt_typmods opt_array_bounds  */
#line 1338 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("varchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5652 "generated/gram.tab.c"
    break;

  case 429: /* typename: TEXT opt_array_bounds  */
#line 1340 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("text"), NULL, (yyvsp[0].ival)); }
#line 5658 "generated/gram.tab.c"
    break;

  case 430: /* typename: TIMESTAMP opt_typmods opt_tz opt_array_bounds  */
#line 1342 "gram.y"
                                { (yyval.node) = sp_type_name(CTX,
						S1((yyvsp[-1].ival) ? "timestamptz" : "timestamp"), (yyvsp[-2].list), (yyvsp[0].ival)); }
#line 5665 "generated/gram.tab.c"
    break;

  case 431: /* typename: TIMESTAMPTZ opt_typmods opt_array_bounds  */
#line 1345 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("timestamptz"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5671 "generated/gram.tab.c"
    break;

  case 432: /* typename: DATE opt_array_bounds  */
#line 1347 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("date"), NULL, (yyvsp[0].ival)); }
#line 5677 "generated/gram.tab.c"
    break;

  case 433: /* typename: TIME opt_typmods opt_tz opt_array_bounds  */
#line 1349 "gram.y"
                                { (yyval.node) = sp_type_name(CTX,
						S1((yyvsp[-1].ival) ? "timetz" : "time"), (yyvsp[-2].list), (yyvsp[0].ival)); }
#line 5684 "generated/gram.tab.c"
    break;

  case 434: /* generic_typename: IDENT opt_typmods opt_array_bounds  */
#line 1355 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1((yyvsp[-2].str)), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5690 "generated/gram.tab.c"
    break;

  case 435: /* generic_typename: IDENT '.' ColId opt_typmods opt_array_bounds  */
#line 1357 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S2((yyvsp[-4].str), (yyvsp[-2].str)), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5696 "generated/gram.tab.c"
    break;

  case 436: /* generic_typename: INT2 opt_array_bounds  */
#line 1359 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int2"), NULL, (yyvsp[0].ival)); }
#line 5702 "generated/gram.tab.c"
    break;

  case 437: /* generic_typename: INT4 opt_array_bounds  */
#line 1361 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5708 "generated/gram.tab.c"
    break;

  case 438: /* generic_typename: INT8 opt_array_bounds  */
#line 1363 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int8"), NULL, (yyvsp[0].ival)); }
#line 5714 "generated/gram.tab.c"
    break;

  case 439: /* generic_typename: BOOL opt_array_bounds  */
#line 1365 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bool"), NULL, (yyvsp[0].ival)); }
#line 5720 "generated/gram.tab.c"
    break;

  case 440: /* generic_typename: NUMERIC opt_typmods opt_array_bounds  */
#line 1367 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("numeric"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5726 "generated/gram.tab.c"
    break;

  case 441: /* generic_typename: DECIMAL opt_typmods opt_array_bounds  */
#line 1369 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("numeric"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5732 "generated/gram.tab.c"
    break;

  case 442: /* generic_typename: SERIAL opt_array_bounds  */
#line 1371 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("serial"), NULL, (yyvsp[0].ival)); }
#line 5738 "generated/gram.tab.c"
    break;

  case 443: /* generic_typename: BIGSERIAL opt_array_bounds  */
#line 1373 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bigserial"), NULL, (yyvsp[0].ival)); }
#line 5744 "generated/gram.tab.c"
    break;

  case 444: /* generic_typename: SMALLSERIAL opt_array_bounds  */
#line 1375 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("smallserial"), NULL, (yyvsp[0].ival)); }
#line 5750 "generated/gram.tab.c"
    break;

  case 445: /* generic_typename: BYTEA opt_array_bounds  */
#line 1377 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bytea"), NULL, (yyvsp[0].ival)); }
#line 5756 "generated/gram.tab.c"
    break;

  case 446: /* generic_typename: UUID opt_array_bounds  */
#line 1379 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("uuid"), NULL, (yyvsp[0].ival)); }
#line 5762 "generated/gram.tab.c"
    break;

  case 447: /* generic_typename: JSON opt_array_bounds  */
#line 1381 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("json"), NULL, (yyvsp[0].ival)); }
#line 5768 "generated/gram.tab.c"
    break;

  case 448: /* generic_typename: JSONB opt_array_bounds  */
#line 1383 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("jsonb"), NULL, (yyvsp[0].ival)); }
#line 5774 "generated/gram.tab.c"
    break;

  case 449: /* generic_typename: MONEY opt_array_bounds  */
#line 1385 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("money"), NULL, (yyvsp[0].ival)); }
#line 5780 "generated/gram.tab.c"
    break;

  case 450: /* generic_typename: NAME opt_array_bounds  */
#line 1387 "gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("name"), NULL, (yyvsp[0].ival)); }
#line 5786 "generated/gram.tab.c"
    break;

  case 451: /* opt_tz: WITH TIME ZONE  */
#line 1391 "gram.y"
                                                        { (yyval.ival) = 1; }
#line 5792 "generated/gram.tab.c"
    break;

  case 452: /* opt_tz: WITHOUT TIME ZONE  */
#line 1392 "gram.y"
                                                        { (yyval.ival) = 0; }
#line 5798 "generated/gram.tab.c"
    break;

  case 453: /* opt_tz: %empty  */
#line 1393 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 5804 "generated/gram.tab.c"
    break;

  case 454: /* opt_typmods: '(' typmod_list ')'  */
#line 1397 "gram.y"
                                                        { (yyval.list) = (yyvsp[-1].list); }
#line 5810 "generated/gram.tab.c"
    break;

  case 455: /* opt_typmods: %empty  */
#line 1398 "gram.y"
                                                                { (yyval.list) = NULL; }
#line 5816 "generated/gram.tab.c"
    break;

  case 456: /* typmod_list: signed_iconst  */
#line 1403 "gram.y"
                                { (yyval.list) = L1(sp_int_const(CTX, (yyvsp[0].ival))); }
#line 5822 "generated/gram.tab.c"
    break;

  case 457: /* typmod_list: typmod_list ',' signed_iconst  */
#line 1405 "gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-2].list), sp_int_const(CTX, (yyvsp[0].ival))); }
#line 5828 "generated/gram.tab.c"
    break;

  case 458: /* opt_array_bounds: opt_array_bounds '[' ']'  */
#line 1410 "gram.y"
                                { (yyval.ival) = (yyvsp[-2].ival) + 1; }
#line 5834 "generated/gram.tab.c"
    break;

  case 459: /* opt_array_bounds: opt_array_bounds '[' ICONST ']'  */
#line 1412 "gram.y"
                                { (yyval.ival) = (yyvsp[-3].ival) + 1; }
#line 5840 "generated/gram.tab.c"
    break;

  case 460: /* opt_array_bounds: %empty  */
#line 1413 "gram.y"
                                                                { (yyval.ival) = 0; }
#line 5846 "generated/gram.tab.c"
    break;

  case 461: /* column_list: ColId  */
#line 1421 "gram.y"
                                                                        { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5852 "generated/gram.tab.c"
    break;

  case 462: /* column_list: column_list ',' ColId  */
#line 1422 "gram.y"
                                                        { (yyval.strlist) = SAPPEND((yyvsp[-2].strlist), (yyvsp[0].str)); }
#line 5858 "generated/gram.tab.c"
    break;

  case 463: /* ColId: IDENT  */
#line 1426 "gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 5864 "generated/gram.tab.c"
    break;

  case 465: /* col_name_keyword: INT  */
#line 1432 "gram.y"
                                                                        { (yyval.str) = "int"; }
#line 5870 "generated/gram.tab.c"
    break;

  case 466: /* col_name_keyword: INTEGER  */
#line 1433 "gram.y"
                                { (yyval.str) = "integer"; }
#line 5876 "generated/gram.tab.c"
    break;

  case 467: /* col_name_keyword: BIGINT  */
#line 1434 "gram.y"
                               { (yyval.str) = "bigint"; }
#line 5882 "generated/gram.tab.c"
    break;

  case 468: /* col_name_keyword: SMALLINT  */
#line 1435 "gram.y"
                                 { (yyval.str) = "smallint"; }
#line 5888 "generated/gram.tab.c"
    break;

  case 469: /* col_name_keyword: INT2  */
#line 1436 "gram.y"
                             { (yyval.str) = "int2"; }
#line 5894 "generated/gram.tab.c"
    break;

  case 470: /* col_name_keyword: INT4  */
#line 1437 "gram.y"
                             { (yyval.str) = "int4"; }
#line 5900 "generated/gram.tab.c"
    break;

  case 471: /* col_name_keyword: INT8  */
#line 1438 "gram.y"
                             { (yyval.str) = "int8"; }
#line 5906 "generated/gram.tab.c"
    break;

  case 472: /* col_name_keyword: REAL  */
#line 1439 "gram.y"
                             { (yyval.str) = "real"; }
#line 5912 "generated/gram.tab.c"
    break;

  case 473: /* col_name_keyword: DOUBLE  */
#line 1440 "gram.y"
                               { (yyval.str) = "double"; }
#line 5918 "generated/gram.tab.c"
    break;

  case 474: /* col_name_keyword: PRECISION  */
#line 1441 "gram.y"
                                  { (yyval.str) = "precision"; }
#line 5924 "generated/gram.tab.c"
    break;

  case 475: /* col_name_keyword: FLOAT  */
#line 1442 "gram.y"
                              { (yyval.str) = "float"; }
#line 5930 "generated/gram.tab.c"
    break;

  case 476: /* col_name_keyword: VARCHAR  */
#line 1443 "gram.y"
                                { (yyval.str) = "varchar"; }
#line 5936 "generated/gram.tab.c"
    break;

  case 477: /* col_name_keyword: CHAR  */
#line 1444 "gram.y"
                             { (yyval.str) = "char"; }
#line 5942 "generated/gram.tab.c"
    break;

  case 478: /* col_name_keyword: CHARACTER  */
#line 1445 "gram.y"
                                  { (yyval.str) = "character"; }
#line 5948 "generated/gram.tab.c"
    break;

  case 479: /* col_name_keyword: VARYING  */
#line 1446 "gram.y"
                                { (yyval.str) = "varying"; }
#line 5954 "generated/gram.tab.c"
    break;

  case 480: /* col_name_keyword: TEXT  */
#line 1447 "gram.y"
                             { (yyval.str) = "text"; }
#line 5960 "generated/gram.tab.c"
    break;

  case 481: /* col_name_keyword: BOOLEAN  */
#line 1448 "gram.y"
                                { (yyval.str) = "boolean"; }
#line 5966 "generated/gram.tab.c"
    break;

  case 482: /* col_name_keyword: BOOL  */
#line 1449 "gram.y"
                             { (yyval.str) = "bool"; }
#line 5972 "generated/gram.tab.c"
    break;

  case 483: /* col_name_keyword: TIMESTAMP  */
#line 1450 "gram.y"
                                  { (yyval.str) = "timestamp"; }
#line 5978 "generated/gram.tab.c"
    break;

  case 484: /* col_name_keyword: TIMESTAMPTZ  */
#line 1451 "gram.y"
                                    { (yyval.str) = "timestamptz"; }
#line 5984 "generated/gram.tab.c"
    break;

  case 485: /* col_name_keyword: DATE  */
#line 1452 "gram.y"
                             { (yyval.str) = "date"; }
#line 5990 "generated/gram.tab.c"
    break;

  case 486: /* col_name_keyword: TIME  */
#line 1453 "gram.y"
                             { (yyval.str) = "time"; }
#line 5996 "generated/gram.tab.c"
    break;

  case 487: /* col_name_keyword: ZONE  */
#line 1454 "gram.y"
                             { (yyval.str) = "zone"; }
#line 6002 "generated/gram.tab.c"
    break;

  case 488: /* col_name_keyword: OWNER  */
#line 1455 "gram.y"
                              { (yyval.str) = "owner"; }
#line 6008 "generated/gram.tab.c"
    break;

  case 489: /* col_name_keyword: TEMPLATE  */
#line 1456 "gram.y"
                                 { (yyval.str) = "template"; }
#line 6014 "generated/gram.tab.c"
    break;

  case 490: /* col_name_keyword: ENCODING  */
#line 1457 "gram.y"
                                 { (yyval.str) = "encoding"; }
#line 6020 "generated/gram.tab.c"
    break;

  case 491: /* col_name_keyword: FREEZE  */
#line 1458 "gram.y"
                               { (yyval.str) = "freeze"; }
#line 6026 "generated/gram.tab.c"
    break;

  case 492: /* col_name_keyword: FORMAT  */
#line 1459 "gram.y"
                               { (yyval.str) = "format"; }
#line 6032 "generated/gram.tab.c"
    break;

  case 493: /* col_name_keyword: CSV  */
#line 1460 "gram.y"
                            { (yyval.str) = "csv"; }
#line 6038 "generated/gram.tab.c"
    break;

  case 494: /* col_name_keyword: HEADER  */
#line 1461 "gram.y"
                               { (yyval.str) = "header"; }
#line 6044 "generated/gram.tab.c"
    break;

  case 495: /* col_name_keyword: DELIMITER  */
#line 1462 "gram.y"
                                  { (yyval.str) = "delimiter"; }
#line 6050 "generated/gram.tab.c"
    break;

  case 496: /* col_name_keyword: QUOTE  */
#line 1463 "gram.y"
                              { (yyval.str) = "quote"; }
#line 6056 "generated/gram.tab.c"
    break;

  case 497: /* col_name_keyword: ESCAPE  */
#line 1464 "gram.y"
                               { (yyval.str) = "escape"; }
#line 6062 "generated/gram.tab.c"
    break;

  case 498: /* col_name_keyword: STDIN  */
#line 1465 "gram.y"
                              { (yyval.str) = "stdin"; }
#line 6068 "generated/gram.tab.c"
    break;

  case 499: /* col_name_keyword: STDOUT  */
#line 1466 "gram.y"
                               { (yyval.str) = "stdout"; }
#line 6074 "generated/gram.tab.c"
    break;

  case 500: /* col_name_keyword: ISOLATION  */
#line 1467 "gram.y"
                                  { (yyval.str) = "isolation"; }
#line 6080 "generated/gram.tab.c"
    break;

  case 501: /* col_name_keyword: LEVEL  */
#line 1468 "gram.y"
                              { (yyval.str) = "level"; }
#line 6086 "generated/gram.tab.c"
    break;

  case 502: /* col_name_keyword: READ  */
#line 1469 "gram.y"
                             { (yyval.str) = "read"; }
#line 6092 "generated/gram.tab.c"
    break;

  case 503: /* col_name_keyword: COMMITTED  */
#line 1470 "gram.y"
                                  { (yyval.str) = "committed"; }
#line 6098 "generated/gram.tab.c"
    break;

  case 504: /* col_name_keyword: REPEATABLE  */
#line 1471 "gram.y"
                                   { (yyval.str) = "repeatable"; }
#line 6104 "generated/gram.tab.c"
    break;

  case 505: /* col_name_keyword: SERIALIZABLE  */
#line 1472 "gram.y"
                                     { (yyval.str) = "serializable"; }
#line 6110 "generated/gram.tab.c"
    break;

  case 506: /* col_name_keyword: UNCOMMITTED  */
#line 1473 "gram.y"
                                    { (yyval.str) = "uncommitted"; }
#line 6116 "generated/gram.tab.c"
    break;

  case 507: /* col_name_keyword: VERBOSE  */
#line 1474 "gram.y"
                                { (yyval.str) = "verbose"; }
#line 6122 "generated/gram.tab.c"
    break;

  case 508: /* col_name_keyword: IDENTITY  */
#line 1475 "gram.y"
                                 { (yyval.str) = "identity"; }
#line 6128 "generated/gram.tab.c"
    break;

  case 509: /* col_name_keyword: RESTART  */
#line 1476 "gram.y"
                                { (yyval.str) = "restart"; }
#line 6134 "generated/gram.tab.c"
    break;

  case 510: /* col_name_keyword: CASCADE  */
#line 1477 "gram.y"
                                { (yyval.str) = "cascade"; }
#line 6140 "generated/gram.tab.c"
    break;

  case 511: /* col_name_keyword: RESTRICT  */
#line 1478 "gram.y"
                                 { (yyval.str) = "restrict"; }
#line 6146 "generated/gram.tab.c"
    break;

  case 512: /* col_name_keyword: OFF  */
#line 1479 "gram.y"
                            { (yyval.str) = "off"; }
#line 6152 "generated/gram.tab.c"
    break;

  case 513: /* col_name_keyword: ONLY  */
#line 1480 "gram.y"
                             { (yyval.str) = "only"; }
#line 6158 "generated/gram.tab.c"
    break;

  case 514: /* col_name_keyword: COLUMN  */
#line 1481 "gram.y"
                               { (yyval.str) = "column"; }
#line 6164 "generated/gram.tab.c"
    break;

  case 515: /* col_name_keyword: COLLATE  */
#line 1482 "gram.y"
                                { (yyval.str) = "collate"; }
#line 6170 "generated/gram.tab.c"
    break;

  case 516: /* col_name_keyword: FILLFACTOR  */
#line 1483 "gram.y"
                                   { (yyval.str) = "fillfactor"; }
#line 6176 "generated/gram.tab.c"
    break;

  case 517: /* col_name_keyword: BINARY  */
#line 1484 "gram.y"
                               { (yyval.str) = "binary"; }
#line 6182 "generated/gram.tab.c"
    break;

  case 518: /* col_name_keyword: FORCE  */
#line 1485 "gram.y"
                              { (yyval.str) = "force"; }
#line 6188 "generated/gram.tab.c"
    break;

  case 519: /* col_name_keyword: NULLS  */
#line 1486 "gram.y"
                              { (yyval.str) = "nulls"; }
#line 6194 "generated/gram.tab.c"
    break;

  case 520: /* col_name_keyword: DEFERRABLE  */
#line 1487 "gram.y"
                                   { (yyval.str) = "deferrable"; }
#line 6200 "generated/gram.tab.c"
    break;

  case 521: /* col_name_keyword: PLANS  */
#line 1488 "gram.y"
                              { (yyval.str) = "plans"; }
#line 6206 "generated/gram.tab.c"
    break;

  case 522: /* col_name_keyword: SEQUENCES  */
#line 1489 "gram.y"
                                  { (yyval.str) = "sequences"; }
#line 6212 "generated/gram.tab.c"
    break;

  case 523: /* col_name_keyword: COSTS  */
#line 1490 "gram.y"
                              { (yyval.str) = "costs"; }
#line 6218 "generated/gram.tab.c"
    break;

  case 524: /* col_name_keyword: BUFFERS  */
#line 1491 "gram.y"
                                { (yyval.str) = "buffers"; }
#line 6224 "generated/gram.tab.c"
    break;

  case 525: /* col_name_keyword: SUMMARY  */
#line 1492 "gram.y"
                                { (yyval.str) = "summary"; }
#line 6230 "generated/gram.tab.c"
    break;

  case 526: /* col_name_keyword: SETTINGS  */
#line 1493 "gram.y"
                                 { (yyval.str) = "settings"; }
#line 6236 "generated/gram.tab.c"
    break;

  case 527: /* col_name_keyword: WAL  */
#line 1494 "gram.y"
                            { (yyval.str) = "wal"; }
#line 6242 "generated/gram.tab.c"
    break;

  case 528: /* col_name_keyword: GENERIC_PLAN  */
#line 1495 "gram.y"
                                     { (yyval.str) = "generic_plan"; }
#line 6248 "generated/gram.tab.c"
    break;

  case 529: /* col_name_keyword: MEMORY  */
#line 1496 "gram.y"
                               { (yyval.str) = "memory"; }
#line 6254 "generated/gram.tab.c"
    break;

  case 530: /* col_name_keyword: SERIAL  */
#line 1497 "gram.y"
                               { (yyval.str) = "serial"; }
#line 6260 "generated/gram.tab.c"
    break;

  case 531: /* col_name_keyword: BIGSERIAL  */
#line 1498 "gram.y"
                                  { (yyval.str) = "bigserial"; }
#line 6266 "generated/gram.tab.c"
    break;

  case 532: /* col_name_keyword: SMALLSERIAL  */
#line 1499 "gram.y"
                                    { (yyval.str) = "smallserial"; }
#line 6272 "generated/gram.tab.c"
    break;

  case 533: /* col_name_keyword: NUMERIC  */
#line 1500 "gram.y"
                                { (yyval.str) = "numeric"; }
#line 6278 "generated/gram.tab.c"
    break;

  case 534: /* col_name_keyword: DECIMAL  */
#line 1501 "gram.y"
                                { (yyval.str) = "decimal"; }
#line 6284 "generated/gram.tab.c"
    break;

  case 535: /* col_name_keyword: MONEY  */
#line 1502 "gram.y"
                              { (yyval.str) = "money"; }
#line 6290 "generated/gram.tab.c"
    break;

  case 536: /* col_name_keyword: BYTEA  */
#line 1503 "gram.y"
                              { (yyval.str) = "bytea"; }
#line 6296 "generated/gram.tab.c"
    break;

  case 537: /* col_name_keyword: UUID  */
#line 1504 "gram.y"
                             { (yyval.str) = "uuid"; }
#line 6302 "generated/gram.tab.c"
    break;

  case 538: /* col_name_keyword: JSON  */
#line 1505 "gram.y"
                             { (yyval.str) = "json"; }
#line 6308 "generated/gram.tab.c"
    break;

  case 539: /* col_name_keyword: JSONB  */
#line 1506 "gram.y"
                              { (yyval.str) = "jsonb"; }
#line 6314 "generated/gram.tab.c"
    break;

  case 540: /* col_name_keyword: NAME  */
#line 1507 "gram.y"
                             { (yyval.str) = "name"; }
#line 6320 "generated/gram.tab.c"
    break;

  case 541: /* col_name_keyword: VALUE  */
#line 1508 "gram.y"
                              { (yyval.str) = "value"; }
#line 6326 "generated/gram.tab.c"
    break;

  case 542: /* col_name_keyword: TYPE  */
#line 1509 "gram.y"
                             { (yyval.str) = "type"; }
#line 6332 "generated/gram.tab.c"
    break;

  case 543: /* col_name_keyword: BTREE  */
#line 1510 "gram.y"
                              { (yyval.str) = "btree"; }
#line 6338 "generated/gram.tab.c"
    break;

  case 544: /* col_name_keyword: METHOD  */
#line 1511 "gram.y"
                               { (yyval.str) = "method"; }
#line 6344 "generated/gram.tab.c"
    break;

  case 545: /* col_name_keyword: CONNECTION  */
#line 1512 "gram.y"
                                   { (yyval.str) = "connection"; }
#line 6350 "generated/gram.tab.c"
    break;

  case 546: /* col_name_keyword: OIDS  */
#line 1513 "gram.y"
                             { (yyval.str) = "oids"; }
#line 6356 "generated/gram.tab.c"
    break;

  case 547: /* col_name_keyword: WRITE  */
#line 1514 "gram.y"
                              { (yyval.str) = "write"; }
#line 6362 "generated/gram.tab.c"
    break;


#line 6366 "generated/gram.tab.c"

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

#line 1517 "gram.y"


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
