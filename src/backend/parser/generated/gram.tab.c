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
#line 138 "src/backend/parser/gram.y"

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
#define YYLAST   6411

/* YYNTOKENS -- Number of terminals.  */
#define YYNTOKENS  222
/* YYNNTS -- Number of nonterminals.  */
#define YYNNTS  126
/* YYNRULES -- Number of rules.  */
#define YYNRULES  550
/* YYNSTATES -- Number of states.  */
#define YYNSTATES  958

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
       0,   279,   279,   281,   282,   284,   289,   290,   291,   292,
     293,   294,   295,   296,   297,   298,   299,   300,   301,   302,
     303,   311,   317,   318,   321,   323,   325,   330,   334,   339,
     340,   344,   345,   346,   350,   351,   355,   357,   362,   363,
     364,   368,   369,   373,   374,   378,   380,   381,   383,   385,
     390,   393,   396,   402,   403,   404,   405,   409,   410,   414,
     416,   419,   423,   424,   428,   430,   432,   437,   438,   439,
     443,   444,   448,   449,   453,   454,   458,   459,   463,   464,
     468,   469,   473,   478,   483,   484,   485,   489,   490,   491,
     495,   497,   499,   501,   503,   506,   514,   521,   522,   526,
     528,   534,   536,   538,   543,   544,   548,   554,   556,   561,
     567,   568,   576,   579,   585,   586,   587,   591,   592,   596,
     597,   601,   602,   603,   607,   608,   612,   613,   617,   622,
     624,   628,   631,   633,   636,   639,   642,   647,   650,   652,
     657,   658,   662,   669,   670,   674,   675,   679,   680,   684,
     685,   689,   691,   693,   698,   701,   704,   711,   712,   717,
     718,   719,   723,   728,   729,   733,   737,   741,   743,   748,
     749,   753,   758,   759,   760,   764,   765,   769,   770,   774,
     779,   781,   786,   787,   788,   789,   793,   794,   798,   799,
     800,   801,   802,   803,   807,   808,   809,   817,   819,   821,
     823,   825,   830,   831,   832,   836,   837,   841,   842,   847,
     848,   849,   850,   851,   855,   856,   857,   858,   862,   865,
     871,   872,   876,   877,   881,   882,   886,   887,   888,   893,
     894,   899,   901,   903,   905,   907,   910,   913,   916,   919,
     924,   926,   928,   930,   935,   936,   937,   938,   939,   943,
     944,   948,   954,   955,   956,   960,   961,   962,   966,   968,
     970,   972,   975,   977,   979,   981,   983,   986,   989,   992,
     998,   999,  1000,  1004,  1005,  1018,  1019,  1023,  1024,  1025,
    1026,  1027,  1028,  1029,  1033,  1038,  1039,  1041,  1043,  1051,
    1052,  1056,  1057,  1059,  1061,  1063,  1065,  1067,  1069,  1071,
    1073,  1075,  1077,  1079,  1081,  1083,  1084,  1085,  1086,  1087,
    1088,  1089,  1092,  1095,  1098,  1101,  1104,  1107,  1109,  1111,
    1113,  1115,  1117,  1118,  1119,  1120,  1121,  1122,  1123,  1128,
    1129,  1131,  1140,  1141,  1142,  1143,  1148,  1149,  1150,  1151,
    1152,  1153,  1154,  1155,  1156,  1157,  1158,  1159,  1160,  1161,
    1162,  1163,  1164,  1166,  1177,  1178,  1179,  1183,  1184,  1185,
    1186,  1187,  1188,  1189,  1190,  1191,  1192,  1193,  1194,  1195,
    1199,  1201,  1202,  1203,  1204,  1205,  1206,  1207,  1208,  1209,
    1210,  1211,  1213,  1215,  1216,  1218,  1220,  1222,  1225,  1227,
    1229,  1231,  1233,  1235,  1237,  1240,  1243,  1249,  1251,  1254,
    1257,  1262,  1270,  1272,  1275,  1277,  1279,  1284,  1285,  1289,
    1290,  1294,  1295,  1299,  1301,  1306,  1308,  1313,  1314,  1322,
    1323,  1325,  1327,  1329,  1331,  1333,  1335,  1337,  1339,  1341,
    1343,  1345,  1347,  1349,  1352,  1354,  1356,  1362,  1364,  1366,
    1368,  1370,  1372,  1374,  1376,  1378,  1380,  1382,  1384,  1386,
    1388,  1390,  1392,  1394,  1399,  1400,  1401,  1405,  1406,  1410,
    1412,  1417,  1419,  1421,  1429,  1430,  1434,  1435,  1440,  1441,
    1442,  1443,  1444,  1445,  1446,  1447,  1448,  1449,  1450,  1451,
    1452,  1453,  1454,  1455,  1456,  1457,  1458,  1459,  1460,  1461,
    1462,  1463,  1464,  1465,  1466,  1467,  1468,  1469,  1470,  1471,
    1472,  1473,  1474,  1475,  1476,  1477,  1478,  1479,  1480,  1481,
    1482,  1483,  1484,  1485,  1486,  1487,  1488,  1489,  1490,  1491,
    1492,  1493,  1494,  1495,  1496,  1497,  1498,  1499,  1500,  1501,
    1502,  1503,  1504,  1505,  1506,  1507,  1508,  1509,  1510,  1511,
    1512,  1513,  1514,  1515,  1516,  1517,  1518,  1519,  1520,  1521,
    1522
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

#define YYPACT_NINF (-845)

#define yypact_value_is_default(Yyn) \
  ((Yyn) == YYPACT_NINF)

#define YYTABLE_NINF (-459)

#define yytable_value_is_error(Yyn) \
  ((Yyn) == YYTABLE_NINF)

/* YYPACT[STATE-NUM] -- Index in YYTABLE of the portion describing
   STATE-NUM.  */
static const yytype_int16 yypact[] =
{
    1687,    75,   103,  -127,  6091,  4923,   102,   416,    70,   138,
      88,    88,    88,    88,  6091,    -9,  6207,  6207,    29,   -17,
    4807,  5007,    34,    71,    31,    26,  -845,  -845,   193,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  1688,  6091,  1066,   -44,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,   -28,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  5207,  -845,   -12,  -845,  6207,  6207,    79,
    -845,   -27,    21,  6091,  6207,  -845,  -845,  -845,   192,   204,
     220,   178,   178,   178,   178,  -845,  -845,    -6,  -845,  -845,
    -845,    65,  -845,  -845,    19,    19,  4723,  6207,  -845,    66,
    -845,  -845,  -845,  -845,  6207,  -845,  -845,  4723,  1687,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,    -6,    47,  -845,
    1687,   277,    56,    56,    56,   174,  -845,  -845,  -845,  -845,
    2310,  1896,    91,    97,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,    99,   111,    24,   332,    24,  2310,
    2310,  -845,  1481,    13,  -845,  3117,   121,  -845,  -845,   129,
    -845,  -107,   133,  -845,     1,  4526,   136,  6207,  6207,   335,
     152,  6207,   -27,   -27,  3921,  -845,  -845,  3921,  6207,  5207,
    5407,   294,   294,   294,   319,  6207,  6207,  6207,  6207,   219,
     258,   -96,  -845,  -845,   199,  -845,  6207,    62,  -845,  -845,
    -845,  -845,  -845,    87,  -845,  -121,  -845,  -845,  6207,   -40,
      92,  -845,  -845,   378,  -845,  2310,  -845,  -845,    31,    31,
      31,  2103,  2310,  -845,  4630,  2310,  3536,    25,  2310,    31,
    2310,  2310,    72,   418,  -845,   424,    20,    20,  1481,   249,
     914,  2814,  1688,   423,  -845,  1795,  2310,  2310,  2310,  6207,
    2310,  2310,   264,    40,   253,  2310,  2310,  2517,  -845,  -845,
     255,  5607,  2310,  2310,  2310,  2310,  2310,  2310,  2310,  2310,
    2310,  -845,  2310,  -845,  2310,  1273,  3629,  6207,    22,  -845,
    2310,  5607,  2310,   257,   152,  6207,  6207,  -845,   280,  3921,
    3921,  -845,  -845,  -845,  -845,  -845,  -845,   473,   516,  -845,
    -845,  -845,   311,  -845,  -845,   485,  6207,  -845,  6207,  -845,
     349,   479,  6207,  6207,  6207,  -845,   -74,   -74,  -845,    90,
    -845,     7,  -845,  -845,    -6,   100,  -845,    37,    44,  6207,
    4723,  -845,  4128,  -845,   396,   400,   122,  -845,   174,   348,
    -845,  4135,   547,  -845,   547,  -845,  4341,  4355,  4369,    25,
    2310,  2310,   531,  4445,   368,   115,   883,  -845,   126,  -845,
    -845,    42,  -845,  -845,  2717,   369,   489,  -845,  5207,  5207,
     -64,  -845,  2310,   577,   -32,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,   465,   379,   379,   379,   -73,  -845,  -845,
    -845,   379,   379,  -845,   379,  -845,  -845,  -845,   379,   379,
    -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  1295,  1295,
    1295,  -845,  4630,  4612,   381,  2310,  2310,  2517,     5,  -845,
    -845,  -845,  -845,  1481,   541,   541,  2517,  2517,   415,   121,
    3210,  -845,  -845,   382,  1295,  1295,  1295,   150,   150,    43,
      43,    43,    20,   113,   802,  2310,  2310,   383,   384,  4526,
     387,   390,  -845,    -8,   146,   571,  -845,   527,  4526,   158,
    -845,  -845,    16,   404,   172,  6207,   311,   311,  -845,  -845,
    3921,  2814,   423,  6207,  -845,  4128,   539,   397,   399,   578,
    -845,  -845,  -845,  -845,  -845,   459,    11,   412,  -845,   -42,
     474,  -845,  -845,  -845,  -845,  6207,  -845,  -845,   881,  -845,
    -845,   881,  -845,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  2310,  -845,  -845,  -845,   486,
    2310,  2310,  2310,   614,  4459,  4526,  -845,  1795,  -845,  -845,
    2310,  -845,    72,  2717,   443,   489,   444,  2814,  2814,   607,
     607,   607,  -845,   618,   619,  -845,  -845,  6207,  4526,   654,
     656,  6207,  -845,   457,   457,   457,   457,   457,   457,   457,
     457,  -845,  -845,  -845,  -845,   379,  -845,   457,   457,   457,
     339,  -845,   457,   339,   457,   457,   457,  -845,  -845,   457,
     457,   457,   457,   457,   457,  1481,   541,   541,   835,  -845,
    -845,  -845,  -845,   461,   223,    27,    27,  1795,  2517,  2517,
    2517,  2517,  5607,  2517,  2517,  2517,  2517,  2517,  2517,  2517,
    2517,  2517,  2517,  -845,  -845,  -845,  -845,  -845,  -845,  -845,
    -845,  -845,  -845,  -845,  -845,  -845,   462,   466,  5807,  -845,
     226,   229,  -845,  -845,  -845,  2310,  3719,  -845,  -845,  1688,
    -845,  -845,  6207,   423,  2310,  -845,  -845,  -845,   369,   527,
    -845,  -845,  6007,  6007,  6091,  -845,   178,  6207,    52,  6207,
      90,  -845,  -845,  -845,  -845,   468,   678,  -845,  -845,  -845,
     679,   682,   683,  -845,   543,  -845,   564,  -845,  -845,  -845,
     131,  -845,  4526,  4526,  4526,  -845,  2310,   478,  3416,  -845,
    5207,  5207,   489,   599,  -845,  -845,  -845,  -845,  2814,  2814,
       8,  2310,  2310,  -845,   379,   457,    28,   457,   457,   457,
     457,  -845,   457,   555,   557,  -845,   457,  -845,   457,   457,
     482,   234,  2517,  -845,  -845,  -845,  1144,  1144,  1144,   304,
    -845,  1144,  1144,  1144,   362,   362,    74,    74,    74,    27,
     480,  -845,   176,  -845,  -845,  -845,  -845,  4526,  -845,  -845,
     484,   494,   527,  4526,  -845,   236,  -845,  -845,  -845,    63,
    1795,   240,   651,  6207,  -845,   665,   490,  -845,  -845,  4723,
    -845,  -845,  -845,  -845,  6207,  -845,  -845,  -845,  4526,  -845,
    -845,  -845,  -845,  2310,   493,  -845,   489,   599,   487,  4526,
    -845,   491,  -845,   457,   579,   583,   457,   457,  -845,  -845,
     304,   503,  2310,  -845,   380,  6007,   687,   511,   512,  -845,
     380,  6207,   513,   122,   514,  6207,   259,   515,  4526,  6207,
    -845,   457,  -845,  -845,  -845,  -845,  4526,   518,   542,  -845,
    -845,   525,  2310,  6207,    45,  -845,  -845,  2917,  -845,  6207,
     284,  -845,   300,  4723,  -845,  6207,  3432,   302,  -845,   354,
    2310,   306,  -845,   432,   -41,   314,  -845,  -845,   316,   334,
    -845,  -845,   692,   637,   530,  2517,  -845,  -845,  3448,   423,
    2917,  -845,  6207,  -845,  -845,  -845,  -845,  -845,  -845,  2310,
    1308,   432,  -845,  -845,  -845,  3520,  -845,  -845
};

/* YYDEFACT[STATE-NUM] -- Default reduction number in state STATE-NUM.
   Performed when YYTABLE does not specify something else to do.  Zero
   means the default is an error.  */
static const yytype_int16 yydefact[] =
{
       2,    30,     0,     0,     0,     0,     0,   116,     0,     0,
     204,   204,   204,   204,     0,   248,   250,   250,   254,   288,
       0,     0,     0,     0,     0,     0,     5,     6,    79,    22,
       7,     8,     9,    10,    11,    12,    13,    14,    15,    16,
      17,    18,    19,    20,    29,     0,     0,     0,    28,   466,
     468,   469,   470,   471,   472,   473,   474,   475,   476,   477,
     478,   479,   480,   481,   482,   483,   484,   485,   486,   487,
     488,   489,   490,   491,   492,   493,   494,   495,   496,   497,
     498,   499,   500,   501,   502,   503,   504,   505,   506,   507,
     508,   509,   510,   511,   512,   513,   514,   515,   516,   517,
     519,   520,   521,   522,   523,   524,   525,   526,   527,   528,
     529,   530,   531,   532,   533,   534,   535,   536,   537,   538,
     539,   540,   541,   542,   543,   544,   545,   546,   547,   548,
     549,   550,   518,    69,    62,    64,   467,     0,     0,   489,
     516,   272,   273,     0,     0,   143,   114,   115,     0,     0,
       0,   120,   120,   120,   120,   203,   202,   206,   199,   201,
     200,   221,   244,   245,   248,   248,     0,   250,   157,   249,
     242,   243,   252,   253,     0,   286,   287,     0,     0,   265,
     264,   263,   262,   266,   269,   267,   268,   206,     0,     1,
       3,     0,    33,    33,    33,    95,   374,   373,   372,   378,
       0,     0,     0,     0,   387,   388,   389,   390,   391,   392,
     393,   375,   376,   377,     0,     0,   486,   488,   489,     0,
       0,    37,     0,    42,    34,    40,   291,   371,   379,     0,
     383,   397,    98,   103,     0,   289,     0,     0,     0,     0,
      71,     0,   272,   272,     0,   271,   270,     0,     0,    69,
     174,   118,   118,   118,     0,     0,     0,     0,     0,     0,
       0,     0,   212,   197,   205,   207,     0,     0,   247,   246,
     183,   184,   185,     0,   175,   187,   182,   241,     0,   257,
       0,   284,   198,    79,     4,     0,    31,    32,     0,     0,
       0,     0,     0,    21,   294,     0,     0,   418,     0,     0,
       0,     0,     0,     0,   395,     0,   329,   328,     0,     0,
       0,     0,     0,    73,   354,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   297,   298,
       0,   518,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    36,     0,    39,     0,   410,     0,     0,     0,   101,
       0,     0,     0,     0,    71,     0,     0,    68,    65,     0,
       0,   277,   279,   194,   283,   281,   282,     0,     0,   278,
     261,   280,   258,   275,   274,   111,     0,   171,   173,   177,
     187,     0,     0,     0,   146,   119,   161,   161,   156,     0,
     213,     0,   210,   211,     0,     0,   464,     0,     0,   250,
       0,   186,     0,   158,     0,     0,   161,   285,    95,    78,
      80,    86,    24,    25,    26,    91,    90,    92,     0,   418,
       0,     0,     0,     0,     0,     0,     0,   459,     0,   394,
     396,    79,   381,   380,     0,    41,    43,    46,    69,    69,
      64,    35,     0,    75,   458,   463,   463,   463,   463,   463,
     463,   463,   463,     0,   458,   458,   458,   458,   463,   463,
     463,   458,   458,   463,   458,   463,   463,   463,   458,   458,
     463,   463,   463,   463,   463,   463,   330,   419,   309,   310,
     306,    38,   293,   292,     0,     0,     0,     0,     0,   299,
     301,   295,   303,     0,   317,   319,     0,     0,     0,   336,
       0,   334,   331,   332,   307,   308,   305,   322,   323,   324,
     325,   326,   327,   321,     0,     0,     0,     0,     0,   411,
       0,   409,   399,   398,     0,     0,    99,   105,   290,     0,
      63,    67,    42,     0,     0,     0,   259,   260,   195,   196,
       0,     0,    73,   172,   178,     0,     0,     0,     0,     0,
     145,   159,   160,   154,   155,   170,   170,   162,   163,     0,
       0,   217,   209,   208,   220,     0,   223,   222,   228,   225,
     224,   228,   240,   176,   188,   193,   191,   192,   180,   189,
     190,   256,   255,   251,    23,     0,    84,    85,    82,    89,
       0,     0,     0,     0,     0,   417,   414,     0,   382,   385,
       0,   457,     0,     0,     0,     0,    46,     0,     0,    58,
      58,    58,    53,     0,     0,    45,    49,     0,    72,     0,
      77,     0,   463,   420,   421,   423,   422,   439,   440,   441,
     424,   463,   463,   463,   463,   458,   463,   432,   427,   442,
     456,   463,   435,   456,   445,   446,   447,   463,   463,   452,
     448,   449,   450,   451,   453,     0,   318,   320,     0,   300,
     302,   296,   304,     0,     0,   351,   350,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   357,   361,   362,   363,   359,   360,   358,
     364,   365,   366,   367,   368,   369,     0,     0,     0,   370,
       0,     0,   404,   403,   402,     0,     0,    97,   100,     0,
      96,   102,     0,    73,     0,    70,    66,   276,   110,   105,
     179,   117,   141,   141,     0,   169,   120,     0,     0,     0,
       0,   214,   215,   216,   465,     0,     0,   231,   232,   234,
       0,     0,     0,   233,     0,   218,   227,   229,   219,    81,
       0,    83,    93,    94,   415,   413,     0,     0,     0,   460,
      69,    69,    44,    61,    57,    54,    55,    56,     0,     0,
      65,     0,     0,    27,   458,   437,     0,   425,   426,   431,
     428,   463,   429,     0,     0,   463,   434,   463,   443,   444,
       0,     0,     0,   315,   313,   352,   341,   342,   338,   311,
     353,   339,   340,   337,   344,   345,   346,   347,   348,   349,
     343,   355,     0,   335,   333,   406,   405,   412,   401,   400,
     104,     0,   105,   107,   109,     0,   124,   126,   127,     0,
       0,     0,   148,     0,   140,     0,     0,   167,   164,     0,
     238,   235,   236,   237,     0,   230,    87,    88,   416,   384,
     386,    48,    47,     0,     0,    52,    51,    61,    74,    76,
     463,     0,   461,   430,     0,     0,   433,   436,   316,   314,
     312,     0,     0,   106,   123,   141,     0,     0,     0,   130,
     123,     0,     0,   161,     0,     0,     0,   239,    59,     0,
      50,   438,   462,   454,   455,   356,   108,     0,     0,   113,
     125,     0,     0,     0,   141,   112,   147,     0,   168,     0,
       0,   226,     0,     0,   122,     0,     0,     0,   129,     0,
       0,     0,   149,    86,    86,     0,   166,    60,     0,     0,
     139,   138,     0,     0,     0,     0,   134,   132,     0,    73,
       0,   153,     0,   151,   165,   121,   137,   133,   131,     0,
     135,    86,   142,   150,   408,     0,   152,   136
};

/* YYPGOTO[NTERM-NUM].  */
static const yytype_int16 yypgoto[] =
{
    -845,  -845,   -90,  -184,   -22,  -845,  -845,   361,    46,   446,
    -845,   227,   221,  -411,  -397,  -845,   -52,   -97,     0,   420,
    -234,   407,  -523,  -845,  -845,   492,  -845,   188,  -844,  -845,
    -845,   355,  -845,  -845,  -845,  -845,  -665,  -845,  -845,  -845,
    -845,  -845,  -845,   310,  -146,  -106,    53,   -98,    55,  -845,
    -845,  -845,  -545,  -845,  -845,  -845,  -845,  -845,  -159,  -845,
    -100,  -384,  -845,  -845,    58,   241,  -845,  -845,  -172,   406,
    -329,   398,  -845,   419,   251,  -270,  -845,   124,   613,  -845,
     410,  -845,  -845,  -845,  -845,  -845,   230,  -845,    59,  -845,
     414,     4,  -845,  -845,  -845,  -845,   340,    64,   225,  -220,
    -845,  -845,  -280,   148,   134,  -378,  -161,    -5,  -269,  -845,
    -268,  -845,  -845,    76,  -845,   519,   389,  -572,  -845,   166,
    -185,  -845,   320,  -338,    -4,  -845
};

/* YYDEFGOTO[NTERM-NUM].  */
static const yytype_int16 yydefgoto[] =
{
       0,    25,    26,    27,    28,    29,    45,   288,   223,   224,
     341,   313,   435,   436,   437,   614,   765,   855,   438,   134,
     239,   357,   443,   620,   773,   195,   409,   410,   588,   589,
     751,   293,    30,   348,   527,    48,   710,    31,   532,    32,
     542,    33,   149,   382,   255,   899,   825,   826,   827,   904,
     918,   828,   829,    34,   150,   549,   882,   921,   922,    35,
     169,   553,    36,   557,   558,   726,    37,   377,   273,   378,
     379,   274,   275,   402,   578,   369,    38,   157,   263,   264,
     265,   562,    39,   267,   568,   571,   745,   746,   747,    40,
     167,   170,    41,   174,   406,    42,   247,   141,   372,   373,
      43,   178,   234,   235,   502,   498,   342,   696,   226,   227,
     228,   229,   520,   521,   230,   297,   422,   476,   477,   785,
     303,   428,   623,   395,   231,   136
};

/* YYTABLE[YYPACT[STATE-NUM]] -- What to do in state STATE-NUM.  If
   positive, shift that token.  If negative, reduce the rule whose
   number is the opposite.  If YYTABLE_NINF, syntax error.  */
static const yytype_int16 yytable[] =
{
     135,   142,   188,   554,   133,   280,   256,   257,   258,   524,
     135,   728,   135,   135,   161,   375,   142,   142,   534,   719,
     425,   171,   583,   605,   370,   757,   189,   311,  -458,   315,
     311,   175,   427,   305,   861,     1,   667,   606,   309,   162,
     163,   566,   135,   439,     1,  -128,   232,   164,   569,   544,
    -141,     3,   315,   245,   824,   586,   587,   259,   499,   183,
       3,   191,   635,   172,   192,   193,   194,   162,   163,   192,
     193,   194,   529,   392,   279,   164,   397,   404,   363,   941,
     943,   286,   287,   667,   180,   182,   401,   727,   281,  -141,
      47,   835,   551,   552,   420,   795,   421,  -181,  -181,   525,
     284,    44,   876,   488,   151,   152,   393,   956,   346,   658,
    -407,   153,   659,   660,   661,   424,   143,   731,   665,   666,
     732,   727,   315,   662,   309,   405,   555,   184,   556,   240,
     836,    46,   579,   142,   142,   158,   159,   160,   877,   135,
     250,   878,   398,   249,   302,   278,   176,   489,   490,   491,
     260,   617,   261,  -407,   165,   386,   387,   873,   492,   315,
     187,   518,   276,   135,   526,   559,   439,   560,   561,   262,
     135,   277,   154,   276,   942,   236,  -407,   155,   156,   278,
     246,   725,   165,   621,   683,   302,   684,   685,   686,   237,
     822,   567,   605,   225,   291,   292,   762,   763,   173,   570,
     177,   242,   243,   241,   615,   616,   606,   706,   166,  -408,
     185,   186,   191,   664,   544,   192,   193,   194,   499,   349,
     350,   343,   244,   535,   351,  -408,   251,   499,   499,   846,
     847,   672,   312,   135,   354,   712,   248,   358,   252,    24,
     371,   302,   190,   371,   374,   240,   380,   351,    24,   862,
     604,   135,   135,   388,   135,   253,   340,   254,   879,   622,
     283,  -128,   396,  -128,  -128,   283,   412,   413,   414,   632,
     633,   634,   636,   439,   135,   579,   640,   641,   672,   643,
     367,   368,   266,   647,   648,   278,   431,   681,   551,   552,
     796,   797,   798,   799,   285,   801,   802,   803,   804,   805,
     806,   807,   808,   809,   810,   399,   400,   440,   298,   663,
     407,   400,   314,   667,   299,   481,   300,   351,   564,   565,
     717,   335,   336,   337,   338,   339,   340,   503,   301,   484,
     485,   486,   759,   599,   350,   439,   304,   682,   487,   439,
     439,   344,   523,   396,   601,   602,   345,   503,   294,   296,
     347,   533,   396,   352,   351,   371,   371,   856,   857,   919,
     337,   338,   339,   340,   707,   565,   355,   306,   307,   356,
     310,   667,   380,   381,   380,   791,   711,   350,   135,   135,
     550,   687,   688,   689,   690,   691,   692,   693,   694,   695,
     715,   565,   385,   932,   390,   135,   276,   191,   580,   499,
     499,   499,   499,   572,   499,   499,   499,   499,   499,   499,
     499,   499,   499,   499,   870,   391,   952,   933,   394,   604,
     783,   784,   429,   314,   667,   668,   669,   670,   430,   934,
     440,   935,   936,   411,   240,   240,   168,   168,   442,   416,
     417,   794,   350,   418,   815,   705,   423,   816,   705,   426,
     781,  -144,   869,   350,   874,   875,   310,   144,   880,   875,
     225,   897,   898,   937,   478,   479,   480,   432,   482,   483,
     493,   790,   500,   494,   495,   530,   671,   911,   400,   538,
     504,   505,   506,   507,   508,   509,   510,   511,   512,   667,
     513,   858,   514,   519,   145,   535,   697,   682,   528,   908,
     439,   439,   926,   565,   682,   682,   887,   330,   672,   146,
     147,   148,   676,   677,   678,   679,   680,   681,   927,   565,
     931,   565,   539,   499,   939,   940,   851,   852,   586,   587,
     540,   716,   944,   565,   945,   400,   371,   440,   541,   380,
     608,   580,   546,   609,   610,   611,   612,   910,   613,   314,
     315,   912,   946,   565,   289,   290,   401,   950,   766,   767,
     581,   734,   383,   384,   582,   917,   672,   585,   594,   595,
     193,   925,   678,   679,   680,   681,   596,   929,   268,   269,
     833,   431,   359,   360,   536,   537,   598,   168,   607,   860,
     618,   700,   701,   619,   168,   631,   302,   698,   655,   440,
     708,   702,   703,   440,   440,   704,  -459,  -459,  -459,   705,
     709,   714,   721,   770,   722,  -459,   723,   774,   330,   672,
     673,   674,   675,   676,   677,   678,   679,   680,   681,   725,
     724,   730,   733,   656,   657,   682,   682,   682,   682,   923,
     682,   682,   682,   682,   682,   682,   682,   682,   682,   682,
     608,   853,   854,   609,   610,   611,   612,   353,   613,   755,
     750,   760,   761,   519,   519,   764,   499,   886,   503,   768,
     769,   771,   923,   736,   772,   168,   168,   776,   389,   793,
     811,   812,   840,   841,   672,   839,   842,   843,   676,   677,
     678,   679,   680,   681,   814,   844,   849,   864,   403,   865,
     868,   872,   819,   312,   881,   884,   350,   885,   821,   682,
     889,   737,   892,   738,   739,   740,   741,   742,   830,   830,
     135,   895,   893,   834,   832,   830,   894,   901,   902,   903,
     907,   909,   947,   411,   565,   913,   743,   744,   752,   753,
     754,   928,   915,   914,   330,   351,   948,   949,   758,   335,
     336,   337,   338,   339,   340,   820,   240,   240,   441,   713,
     890,   531,   718,   584,   440,   440,   624,   625,   626,   627,
     628,   629,   630,   749,   905,   408,   831,   900,   637,   638,
     639,   953,   543,   642,   837,   644,   645,   646,   838,   682,
     649,   650,   651,   652,   653,   654,   720,   729,   573,   545,
     282,   748,   547,   548,   563,   845,   800,   871,   593,   787,
     314,   315,   316,   317,   318,   419,     0,     0,     0,   168,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   883,
       0,     0,     0,     0,     0,   276,     0,     0,     0,     0,
     396,     0,     0,   314,   667,   668,   669,   670,     0,     0,
       0,     0,     0,   817,     0,     0,     0,   225,     0,     0,
       0,     0,   823,   320,   321,   322,   323,   324,   325,   326,
       0,   830,     0,     0,     0,     0,   327,   906,     0,     0,
       0,   396,     0,     0,     0,   396,     0,     0,     0,     0,
       0,   314,   315,   316,   317,   318,   792,     0,     0,   396,
       0,     0,     0,   924,   848,   396,     0,     0,     0,   276,
       0,   396,   328,   329,     0,     0,     0,     0,     0,     0,
     859,     0,   314,   315,   316,   317,   318,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   924,     0,   954,     0,
       0,     0,   775,     0,   320,   321,   322,   323,   324,   325,
     326,   777,   778,   779,   780,     0,   782,   327,     0,     0,
       0,   786,   735,     0,     0,     0,     0,   788,   789,     0,
       0,     0,     0,     0,     0,   320,   321,   322,   323,   324,
     325,   326,     0,     0,     0,     0,     0,     0,   327,     0,
     736,     0,     0,   328,   329,     0,     0,     0,     0,     0,
       0,   888,     0,     0,     0,   330,   351,   332,   333,   334,
     335,   336,   337,   338,   339,   340,     0,     0,     0,     0,
     896,     0,     0,   699,   328,   329,     0,     0,   737,     0,
     738,   739,   740,   741,   742,     0,     0,     0,   330,   672,
     673,   674,   675,   676,   677,   678,   679,   680,   681,     0,
     916,     0,     0,   743,   744,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   938,    49,
     196,   197,   198,   199,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   330,   351,   332,   333,
     334,   335,   336,   337,   338,   339,   340,   955,     0,     0,
       0,   863,   600,     0,     0,   866,     0,   867,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   330,   351,   332,
     333,   334,   335,   336,   337,   338,   339,   340,     0,   200,
       0,     0,   433,     0,   201,     0,     0,     0,   202,   203,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   314,   667,  -459,  -459,  -459,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,     0,     0,     0,     0,
     891,     0,     0,     0,     0,   214,   215,    50,    51,    52,
      53,    54,    55,    56,    57,    58,    59,    60,    61,    62,
      63,    64,    65,    66,    67,   216,    69,   217,   218,    72,
      73,    74,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,    85,    86,    87,    88,    89,    90,    91,    92,
      93,    94,    95,    96,    97,   140,    99,   100,   101,   102,
     103,   104,   105,   106,   107,   108,   109,   110,   111,   112,
     113,   114,   115,   116,   117,   118,   119,   120,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,     0,
     132,     0,     0,     0,   219,   220,    49,   196,   197,   198,
     199,     0,     0,   222,   233,     0,     1,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   515,   516,
       0,     0,     3,   314,   315,  -459,  -459,  -459,     0,     0,
       0,     0,     0,     0,     0,     0,   314,   667,   668,   669,
     670,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   200,     0,     0,     0,
       0,   201,     0,     0,     0,   202,   203,   330,   672,  -459,
    -459,  -459,   676,   677,   678,   679,   680,   681,     0,     0,
     324,   325,   326,     0,     0,     0,     0,     0,     0,   327,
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
       0,   219,   220,   517,    49,   196,   197,   198,   199,     0,
     308,     0,     0,     0,     1,     0,     0,     0,   330,   351,
    -459,  -459,  -459,   335,   336,   337,   338,   339,   340,     0,
       3,   330,   672,   673,   674,   675,   676,   677,   678,   679,
     680,   681,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   200,     0,     0,     0,     0,   201,
       0,     0,     0,   202,   203,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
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
     220,    49,   196,   197,   198,   199,     0,     0,   308,     0,
       1,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     2,     0,     3,     4,     5,     6,
       7,     0,     0,     8,     9,     0,     0,     0,     0,    10,
      11,    12,    13,    14,    15,    16,    17,    18,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   200,     0,     0,     0,     0,   201,     0,     0,     0,
     202,   203,     0,     0,     0,     0,     0,     0,     0,     0,
       0,    19,    20,    21,    22,    23,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   204,   205,
     206,   207,   208,   209,   210,   211,   212,   213,   444,     0,
       0,     0,     0,     0,     0,     0,     0,   214,   215,    50,
      51,    52,    53,    54,    55,    56,    57,    58,    59,    60,
      61,    62,    63,    64,    65,    66,    67,   216,    69,   217,
     218,    72,    73,    74,    75,    76,    77,    78,    79,    80,
      81,    82,    83,    84,    85,    86,    87,    88,    89,    90,
      91,    92,    93,    94,    95,    96,    97,   140,    99,   100,
     101,   102,   103,   104,   105,   106,   107,   108,   109,   110,
     111,   112,   113,   114,   115,   116,   117,   118,   119,   120,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,     0,   132,     0,     0,     0,   219,   220,   221,    49,
     196,   197,   198,   199,    24,   222,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   445,   446,   447,   448,
     449,   450,   451,   452,   453,     0,   454,   455,   456,   457,
       0,   458,   459,   460,   461,   462,   463,   464,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,   200,
       0,     0,     0,     0,   201,   295,     0,     0,   202,   203,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     465,   466,   467,   468,   469,   470,   471,   472,   473,   474,
     475,     0,     0,     0,     0,     0,   204,   205,   206,   207,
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
       0,     0,     0,     0,     0,     0,     0,     0,   415,     0,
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
       0,     0,     0,   200,     0,     0,     0,     0,   201,     0,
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
     129,   130,   131,     0,   132,     0,     0,     0,   219,   220,
      49,   196,   197,   198,   199,     0,     0,   222,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   201,     0,     0,     0,   202,
     203,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   204,   205,   206,
     207,   208,   209,   210,   211,   212,   213,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   214,   215,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,   216,    69,   217,   218,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,   496,   497,     0,     0,     0,
       1,     0,     0,     0,   222,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     3,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,    49,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,    98,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   603,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63,    64,
      65,    66,    67,    68,    69,    70,    71,    72,    73,    74,
      75,    76,    77,    78,    79,    80,    81,    82,    83,    84,
      85,    86,    87,    88,    89,    90,    91,    92,    93,    94,
      95,    96,    97,    98,    99,   100,   101,   102,   103,   104,
     105,   106,   107,   108,   109,   110,   111,   112,   113,   114,
     115,   116,   117,   118,   119,   120,   121,   122,   123,   124,
     125,   126,   127,   128,   129,   130,   131,     0,   132,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   434,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,   314,   315,   316,   317,   318,
       0,     0,     0,     0,   920,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   319,   320,   321,
     322,   323,   324,   325,   326,     0,     0,     0,     0,     0,
       0,   327,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,    49,     0,     0,     0,     0,   683,     0,
     684,   685,   686,     0,     0,     0,     0,   328,   329,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
     330,   331,   332,   333,   334,   335,   336,   337,   338,   339,
     340,    50,    51,    52,    53,    54,    55,    56,    57,    58,
      59,    60,    61,    62,    63,    64,    65,    66,    67,    68,
      69,    70,    71,    72,    73,    74,    75,    76,    77,    78,
      79,    80,    81,    82,    83,    84,    85,    86,    87,    88,
      89,    90,    91,    92,    93,    94,    95,    96,    97,   140,
      99,   100,   101,   102,   103,   104,   105,   106,   107,   108,
     109,   110,   111,   112,   113,   114,   115,   116,   117,   118,
     119,   120,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,     0,   132,   687,   688,   689,   690,   691,
     692,   693,   694,   695,   314,   315,   316,   317,   318,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     314,   315,   316,   317,   318,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   314,   315,   316,   317,
     318,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   320,   321,   322,
     323,   324,   325,   326,     0,     0,     0,     0,     0,     0,
     327,     0,     0,   320,   321,   322,   323,   324,   325,   326,
       0,     0,     0,     0,     0,     0,   327,     0,     0,   320,
     321,   322,   323,   324,   325,   326,     0,     0,     0,     0,
       0,     0,   327,     0,     0,     0,   328,   329,   314,   315,
     316,   317,   318,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   328,   329,   314,   315,   316,   317,   318,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   328,   329,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   320,   321,   322,   323,   324,   325,   326,     0,     0,
       0,     0,     0,     0,   327,     0,     0,   320,   321,   322,
     323,   324,   325,   326,     0,   295,     0,     0,     0,     0,
     327,     0,     0,     0,     0,     0,     0,     0,     0,   330,
     351,   332,   333,   334,   335,   336,   337,   338,   339,   340,
     328,   329,    49,     0,   850,   330,   351,   332,   333,   334,
     335,   336,   337,   338,   339,   340,   328,   329,     0,     0,
     930,   330,   351,   332,   333,   334,   335,   336,   337,   338,
     339,   340,     0,     0,     0,     0,   951,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,    49,   330,   351,   332,   333,   334,   335,   336,
     337,   338,   339,   340,     0,     0,     0,     0,   957,   330,
     351,   332,   333,   334,   335,   336,   337,   338,   339,   340,
      50,    51,    52,    53,    54,    55,    56,    57,    58,    59,
      60,    61,    62,    63,    64,    65,    66,    67,    68,    69,
      70,    71,    72,    73,    74,    75,    76,    77,    78,    79,
      80,    81,    82,    83,    84,    85,    86,    87,    88,    89,
      90,    91,    92,    93,    94,    95,    96,    97,   140,    99,
     100,   101,   102,   103,   104,   105,   106,   107,   108,   109,
     110,   111,   112,   113,   114,   115,   116,   117,   118,   119,
     120,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,     0,   132,     0,     0,     0,     0,     0,   522,
      50,    51,    52,    53,    54,    55,    56,    57,    58,    59,
      60,    61,    62,    63,    64,    65,    66,    67,    68,    69,
      70,    71,    72,    73,    74,    75,    76,    77,    78,    79,
      80,    81,    82,    83,    84,    85,    86,    87,    88,    89,
      90,    91,    92,    93,    94,    95,    96,    97,   140,    99,
     100,   101,   102,   103,   104,   105,   106,   107,   108,   109,
     110,   111,   112,   113,   114,   115,   116,   117,   118,   119,
     120,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,     0,   132,    49,   361,   362,   363,     0,   818,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   364,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   365,   366,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,    50,    51,    52,    53,    54,    55,    56,    57,
      58,    59,    60,    61,    62,    63,    64,    65,    66,    67,
      68,    69,    70,    71,    72,    73,    74,    75,    76,    77,
      78,    79,    80,    81,    82,    83,    84,    85,    86,    87,
      88,    89,    90,    91,    92,    93,    94,    95,    96,    97,
     140,    99,   100,   101,   102,   103,   104,   105,   106,   107,
     108,   109,   110,   111,   112,   113,   114,   115,   116,   117,
     118,   119,   120,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,     0,   132,     0,     0,     0,   367,
     368,    49,   574,     0,   363,     0,     0,     0,     0,     0,
       0,     0,     0,   314,   315,   316,   317,   318,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     575,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   320,   321,   322,   323,
     324,   325,   326,     0,     0,     0,     0,     0,     0,   327,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   586,   587,     0,     0,   576,   577,     0,     0,     0,
       0,     0,     0,     0,     0,   328,   329,     0,     0,    50,
      51,    52,    53,    54,    55,    56,    57,    58,    59,    60,
      61,    62,    63,    64,    65,    66,    67,    68,    69,    70,
      71,    72,    73,    74,    75,    76,    77,    78,    79,    80,
      81,    82,    83,    84,    85,    86,    87,    88,    89,    90,
      91,    92,    93,    94,    95,    96,    97,   140,    99,   100,
     101,   102,   103,   104,   105,   106,   107,   108,   109,   110,
     111,   112,   113,   114,   115,   116,   117,   118,   119,   120,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,     0,   132,     0,     0,     0,   367,   368,   330,   351,
     332,   333,   334,   335,   336,   337,   338,   339,   340,   314,
     315,   316,   317,   318,     0,     0,     0,     0,     0,     0,
       0,     0,   590,   314,   315,   316,   317,   318,     0,     0,
       0,     0,     0,     0,     0,   591,     0,   314,   315,   316,
     317,   318,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   320,   321,   322,   323,   324,   325,   326,     0,
       0,     0,     0,     0,     0,   327,   320,   321,   322,   323,
     324,   325,   326,     0,     0,     0,     0,     0,     0,   327,
     320,   321,   322,   323,   324,   325,   326,     0,     0,   592,
       0,     0,     0,   327,     0,     0,     0,     0,     0,     0,
       0,   328,   329,   314,   315,   316,   317,   318,     0,     0,
       0,     0,     0,     0,     0,   328,   329,   314,   315,   316,
     317,   318,     0,     0,     0,     0,     0,     0,     0,   328,
     329,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,   597,   320,   321,   322,   323,
     324,   325,   326,     0,     0,     0,     0,     0,     0,   327,
     320,   321,   322,   323,   324,   325,   326,     0,     0,   756,
       0,     0,     0,   327,   314,   315,   316,   317,   318,     0,
       0,     0,     0,     0,   330,   351,   332,   333,   334,   335,
     336,   337,   338,   339,   340,   328,   329,     0,   330,   351,
     332,   333,   334,   335,   336,   337,   338,   339,   340,   328,
     329,     0,   330,   351,   332,   333,   334,   335,   336,   337,
     338,   339,   340,     0,     0,     0,     0,   320,   321,   322,
     323,   324,   325,   326,     0,     0,     0,     0,     0,     0,
     327,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
     314,   315,   316,   317,   318,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,   328,   329,   314,   315,
     316,   317,   318,     0,     0,     0,     0,     0,   330,   351,
     332,   333,   334,   335,   336,   337,   338,   339,   340,     0,
       0,     0,   330,   351,   332,   333,   334,   335,   336,   337,
     338,   339,   340,   320,     0,   322,   323,   324,   325,   326,
       0,     0,     0,     0,     0,     0,   327,     0,     0,     0,
       0,     0,     0,   322,   323,   324,   325,   326,     0,     0,
       0,     0,     0,     0,   327,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   328,   329,     0,     0,    49,     0,     0,   330,
     351,   332,   333,   334,   335,   336,   337,   338,   339,   340,
     328,   329,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,   270,   271,     0,     0,     0,     0,     0,     0,   272,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
      49,     0,     0,     0,     0,   330,   351,   332,   333,   334,
     335,   336,   337,   338,   339,   340,     0,     0,     0,     0,
       0,     0,   179,   330,   351,   332,   333,   334,   335,   336,
     337,   338,   339,   340,    50,    51,    52,    53,    54,    55,
      56,    57,    58,    59,    60,    61,    62,    63,    64,    65,
      66,    67,    68,    69,    70,    71,    72,    73,    74,    75,
      76,    77,    78,    79,    80,    81,    82,    83,    84,    85,
      86,    87,    88,    89,    90,    91,    92,    93,    94,    95,
      96,    97,   140,    99,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,   110,   111,   112,   113,   114,   115,
     116,   117,   118,   119,   120,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,    49,   132,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,   137,   138,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,   181,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,    50,    51,    52,    53,    54,    55,
      56,    57,    58,    59,    60,    61,    62,    63,    64,    65,
      66,    67,    68,    69,    70,   139,    72,    73,    74,    75,
      76,    77,    78,    79,    80,    81,    82,    83,    84,    85,
      86,    87,    88,    89,    90,    91,    92,    93,    94,    95,
      96,    97,   140,    99,   100,   101,   102,   103,   104,   105,
     106,   107,   108,   109,   110,   111,   112,   113,   114,   115,
     116,   117,   118,   119,   120,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,     0,   132,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,   238,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,   376,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   501,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,   813,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,   727,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,    49,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
      49,   132,    50,    51,    52,    53,    54,    55,    56,    57,
      58,    59,    60,    61,    62,    63,    64,    65,    66,    67,
      68,    69,    70,    71,    72,    73,    74,    75,    76,    77,
      78,    79,    80,    81,    82,    83,    84,    85,    86,    87,
      88,    89,    90,    91,    92,    93,    94,    95,    96,    97,
      98,    99,   100,   101,   102,   103,   104,   105,   106,   107,
     108,   109,   110,   111,   112,   113,   114,   115,   116,   117,
     118,   119,   120,   121,   122,   123,   124,   125,   126,   127,
     128,   129,   130,   131,     0,   132,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     0,     0,     0,    50,    51,
      52,    53,    54,    55,    56,    57,    58,    59,    60,    61,
      62,    63,    64,    65,    66,    67,    68,    69,    70,    71,
      72,    73,    74,    75,    76,    77,    78,    79,    80,    81,
      82,    83,    84,    85,    86,    87,    88,    89,    90,    91,
      92,    93,    94,    95,    96,    97,   140,    99,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,   110,   111,
     112,   113,   114,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
       0,   132
};

static const yytype_int16 yycheck[] =
{
       4,     5,    24,   387,     4,   177,   152,   153,   154,   347,
      14,   556,    16,    17,    14,   249,    20,    21,   356,   542,
     300,    17,   406,   434,   244,   597,     0,    14,     4,     9,
      14,    48,   302,   218,     6,    13,     9,   434,   222,    48,
      49,     4,    46,   311,    13,     0,    46,    56,     4,   378,
      39,    29,     9,    80,   719,    96,    97,    63,   327,    25,
      29,    19,   135,    34,    22,    23,    24,    48,    49,    22,
      23,    24,   352,   169,   174,    56,    14,   117,     6,   923,
     924,    25,    26,     9,    20,    21,   207,    76,   178,    78,
     217,    39,   166,   167,    69,   667,    71,   218,   219,    77,
     190,    26,    39,    63,    34,    35,   202,   951,   215,   487,
     217,    41,   107,   108,   109,   299,    14,   159,   496,   497,
     162,    76,     9,   118,   308,   165,    36,    93,    38,   133,
      78,    28,   402,   137,   138,    11,    12,    13,    75,   143,
     144,    78,    80,   143,   217,   219,   163,   107,   108,   109,
     156,   215,   158,   217,   163,   255,   256,   822,   118,     9,
      89,   345,   166,   167,   348,   158,   434,   160,   161,   175,
     174,   167,    34,   177,   215,   219,   217,    89,    90,   219,
     207,   170,   163,   215,     8,   217,    10,    11,    12,   217,
     713,   154,   603,    45,    20,    21,   607,   608,   169,   155,
     217,   137,   138,   215,   438,   439,   603,   215,   217,   217,
     176,   177,    19,   493,   543,    22,    23,    24,   487,   218,
     219,   225,   143,   215,   204,   217,    34,   496,   497,    98,
      99,   204,   219,   237,   238,   219,   215,   241,    34,   217,
     244,   217,   216,   247,   248,   249,   250,   204,   217,   221,
     434,   255,   256,   257,   258,    35,   213,    79,   830,   444,
     218,   216,   266,   218,   219,   218,   288,   289,   290,   454,
     455,   456,   457,   541,   278,   545,   461,   462,   204,   464,
     208,   209,   217,   468,   469,   219,   308,   213,   166,   167,
     668,   669,   670,   671,    17,   673,   674,   675,   676,   677,
     678,   679,   680,   681,   682,   218,   219,   311,   217,   493,
     218,   219,     8,     9,   217,   319,   217,   204,   218,   219,
     540,   208,   209,   210,   211,   212,   213,   331,   217,    65,
      66,    67,   602,   218,   219,   603,     4,   498,    74,   607,
     608,   220,   346,   347,   218,   219,   217,   351,   200,   201,
     217,   355,   356,   217,   204,   359,   360,   768,   769,   904,
     210,   211,   212,   213,   218,   219,    31,   219,   220,   217,
     222,     9,   376,    79,   378,   655,   218,   219,   382,   383,
     384,   205,   206,   207,   208,   209,   210,   211,   212,   213,
     218,   219,    73,    39,   175,   399,   400,    19,   402,   668,
     669,   670,   671,   399,   673,   674,   675,   676,   677,   678,
     679,   680,   681,   682,   792,   157,   939,    63,   219,   603,
      81,    82,     4,     8,     9,    10,    11,    12,     4,    75,
     434,    77,    78,   285,   438,   439,    16,    17,    15,   291,
     292,   218,   219,   295,   218,   219,   298,   218,   219,   301,
     635,    35,   218,   219,   218,   219,   308,    41,   218,   219,
     312,    81,    82,   109,   316,   317,   318,   218,   320,   321,
     217,   655,   217,   325,   326,   218,    61,   218,   219,     6,
     332,   333,   334,   335,   336,   337,   338,   339,   340,     9,
     342,   771,   344,   345,    78,   215,   500,   658,   350,   883,
     768,   769,   218,   219,   665,   666,   844,   203,   204,    93,
      94,    95,   208,   209,   210,   211,   212,   213,   218,   219,
     218,   219,     6,   792,   218,   219,   760,   761,    96,    97,
     219,   535,   218,   219,   218,   219,   540,   541,    53,   543,
      51,   545,    63,    54,    55,    56,    57,   885,    59,     8,
       9,   889,   218,   219,   193,   194,   207,   935,   610,   611,
     164,   565,   252,   253,   164,   903,   204,   219,   420,   421,
      23,   909,   210,   211,   212,   213,    45,   915,   164,   165,
     726,   603,   242,   243,   359,   360,   218,   167,   219,   774,
     442,   515,   516,    16,   174,   130,   217,   215,   217,   603,
      29,   218,   218,   607,   608,   218,    65,    66,    67,   219,
      83,   207,    73,   617,   217,    74,   217,   621,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,   170,
      52,   219,   158,   485,   486,   796,   797,   798,   799,   907,
     801,   802,   803,   804,   805,   806,   807,   808,   809,   810,
      51,    52,    53,    54,    55,    56,    57,   237,    59,    45,
     174,   218,   218,   515,   516,    58,   935,   839,   672,    51,
      51,    17,   940,   109,    18,   255,   256,   220,   258,   218,
     218,   215,     4,     4,   204,   217,     4,     4,   208,   209,
     210,   211,   212,   213,   698,   152,   218,   142,   278,   142,
     218,   207,   706,   219,    53,    40,   219,   217,   712,   870,
     217,   147,   221,   149,   150,   151,   152,   153,   722,   723,
     724,   218,   143,   727,   724,   729,   143,    40,   217,   217,
     217,   217,    40,   585,   219,   217,   172,   173,   590,   591,
     592,   913,   217,   201,   203,   204,   109,   217,   600,   208,
     209,   210,   211,   212,   213,   709,   760,   761,   312,   532,
     857,   354,   541,   408,   768,   769,   446,   447,   448,   449,
     450,   451,   452,   585,   880,   283,   723,   875,   458,   459,
     460,   940,   376,   463,   729,   465,   466,   467,   730,   950,
     470,   471,   472,   473,   474,   475,   545,   556,   400,   380,
     187,   571,   382,   383,   394,   746,   672,   812,   419,   643,
       8,     9,    10,    11,    12,   296,    -1,    -1,    -1,   399,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   833,
      -1,    -1,    -1,    -1,    -1,   839,    -1,    -1,    -1,    -1,
     844,    -1,    -1,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,   705,    -1,    -1,    -1,   709,    -1,    -1,
      -1,    -1,   714,    61,    62,    63,    64,    65,    66,    67,
      -1,   875,    -1,    -1,    -1,    -1,    74,   881,    -1,    -1,
      -1,   885,    -1,    -1,    -1,   889,    -1,    -1,    -1,    -1,
      -1,     8,     9,    10,    11,    12,    61,    -1,    -1,   903,
      -1,    -1,    -1,   907,   756,   909,    -1,    -1,    -1,   913,
      -1,   915,   110,   111,    -1,    -1,    -1,    -1,    -1,    -1,
     772,    -1,     8,     9,    10,    11,    12,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   940,    -1,   942,    -1,
      -1,    -1,   622,    -1,    61,    62,    63,    64,    65,    66,
      67,   631,   632,   633,   634,    -1,   636,    74,    -1,    -1,
      -1,   641,    81,    -1,    -1,    -1,    -1,   647,   648,    -1,
      -1,    -1,    -1,    -1,    -1,    61,    62,    63,    64,    65,
      66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,    -1,
     109,    -1,    -1,   110,   111,    -1,    -1,    -1,    -1,    -1,
      -1,   853,    -1,    -1,    -1,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,    -1,    -1,    -1,    -1,
     872,    -1,    -1,   221,   110,   111,    -1,    -1,   147,    -1,
     149,   150,   151,   152,   153,    -1,    -1,    -1,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,    -1,
     902,    -1,    -1,   172,   173,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   920,     3,
       4,     5,     6,     7,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   203,   204,   205,   206,
     207,   208,   209,   210,   211,   212,   213,   949,    -1,    -1,
      -1,   781,   219,    -1,    -1,   785,    -1,   787,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   203,   204,   205,
     206,   207,   208,   209,   210,   211,   212,   213,    -1,    63,
      -1,    -1,   218,    -1,    68,    -1,    -1,    -1,    72,    73,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,     8,     9,    10,    11,    12,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   100,   101,   102,   103,
     104,   105,   106,   107,   108,   109,    -1,    -1,    -1,    -1,
     860,    -1,    -1,    -1,    -1,   119,   120,   121,   122,   123,
     124,   125,   126,   127,   128,   129,   130,   131,   132,   133,
     134,   135,   136,   137,   138,   139,   140,   141,   142,   143,
     144,   145,   146,   147,   148,   149,   150,   151,   152,   153,
     154,   155,   156,   157,   158,   159,   160,   161,   162,   163,
     164,   165,   166,   167,   168,   169,   170,   171,   172,   173,
     174,   175,   176,   177,   178,   179,   180,   181,   182,   183,
     184,   185,   186,   187,   188,   189,   190,   191,   192,   193,
     194,   195,   196,   197,   198,   199,   200,   201,   202,    -1,
     204,    -1,    -1,    -1,   208,   209,     3,     4,     5,     6,
       7,    -1,    -1,   217,   218,    -1,    13,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    25,    26,
      -1,    -1,    29,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,     8,     9,    10,    11,
      12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    63,    -1,    -1,    -1,
      -1,    68,    -1,    -1,    -1,    72,    73,   203,   204,   205,
     206,   207,   208,   209,   210,   211,   212,   213,    -1,    -1,
      65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,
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
      -1,   208,   209,   210,     3,     4,     5,     6,     7,    -1,
     217,    -1,    -1,    -1,    13,    -1,    -1,    -1,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,    -1,
      29,   203,   204,   205,   206,   207,   208,   209,   210,   211,
     212,   213,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    63,    -1,    -1,    -1,    -1,    68,
      -1,    -1,    -1,    72,    73,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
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
     209,     3,     4,     5,     6,     7,    -1,    -1,   217,    -1,
      13,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    27,    -1,    29,    30,    31,    32,
      33,    -1,    -1,    36,    37,    -1,    -1,    -1,    -1,    42,
      43,    44,    45,    46,    47,    48,    49,    50,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    63,    -1,    -1,    -1,    -1,    68,    -1,    -1,    -1,
      72,    73,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    84,    85,    86,    87,    88,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   100,   101,
     102,   103,   104,   105,   106,   107,   108,   109,     3,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   119,   120,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
     132,   133,   134,   135,   136,   137,   138,   139,   140,   141,
     142,   143,   144,   145,   146,   147,   148,   149,   150,   151,
     152,   153,   154,   155,   156,   157,   158,   159,   160,   161,
     162,   163,   164,   165,   166,   167,   168,   169,   170,   171,
     172,   173,   174,   175,   176,   177,   178,   179,   180,   181,
     182,   183,   184,   185,   186,   187,   188,   189,   190,   191,
     192,   193,   194,   195,   196,   197,   198,   199,   200,   201,
     202,    -1,   204,    -1,    -1,    -1,   208,   209,   210,     3,
       4,     5,     6,     7,   217,   217,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   121,   122,   123,   124,
     125,   126,   127,   128,   129,    -1,   131,   132,   133,   134,
      -1,   136,   137,   138,   139,   140,   141,   142,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    63,
      -1,    -1,    -1,    -1,    68,    69,    -1,    -1,    72,    73,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
     185,   186,   187,   188,   189,   190,   191,   192,   193,   194,
     195,    -1,    -1,    -1,    -1,    -1,   100,   101,   102,   103,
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
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    25,    -1,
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
     200,   201,   202,    -1,   204,    -1,    -1,    -1,   208,   209,
       3,     4,     5,     6,     7,    -1,    -1,   217,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    68,    -1,    -1,    -1,    72,
      73,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,   100,   101,   102,
     103,   104,   105,   106,   107,   108,   109,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   119,   120,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,   208,   209,    -1,    -1,    -1,
      13,    -1,    -1,    -1,   217,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    29,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,     3,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   217,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   130,   131,   132,   133,   134,   135,
     136,   137,   138,   139,   140,   141,   142,   143,   144,   145,
     146,   147,   148,   149,   150,   151,   152,   153,   154,   155,
     156,   157,   158,   159,   160,   161,   162,   163,   164,   165,
     166,   167,   168,   169,   170,   171,   172,   173,   174,   175,
     176,   177,   178,   179,   180,   181,   182,   183,   184,   185,
     186,   187,   188,   189,   190,   191,   192,   193,   194,   195,
     196,   197,   198,   199,   200,   201,   202,    -1,   204,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   217,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,     8,     9,    10,    11,    12,
      -1,    -1,    -1,    -1,   217,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    60,    61,    62,
      63,    64,    65,    66,    67,    -1,    -1,    -1,    -1,    -1,
      -1,    74,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,     3,    -1,    -1,    -1,    -1,     8,    -1,
      10,    11,    12,    -1,    -1,    -1,    -1,   110,   111,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
     203,   204,   205,   206,   207,   208,   209,   210,   211,   212,
     213,   121,   122,   123,   124,   125,   126,   127,   128,   129,
     130,   131,   132,   133,   134,   135,   136,   137,   138,   139,
     140,   141,   142,   143,   144,   145,   146,   147,   148,   149,
     150,   151,   152,   153,   154,   155,   156,   157,   158,   159,
     160,   161,   162,   163,   164,   165,   166,   167,   168,   169,
     170,   171,   172,   173,   174,   175,   176,   177,   178,   179,
     180,   181,   182,   183,   184,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   196,   197,   198,   199,
     200,   201,   202,    -1,   204,   205,   206,   207,   208,   209,
     210,   211,   212,   213,     8,     9,    10,    11,    12,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
       8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,     8,     9,    10,    11,
      12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    61,    62,    63,
      64,    65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,
      74,    -1,    -1,    61,    62,    63,    64,    65,    66,    67,
      -1,    -1,    -1,    -1,    -1,    -1,    74,    -1,    -1,    61,
      62,    63,    64,    65,    66,    67,    -1,    -1,    -1,    -1,
      -1,    -1,    74,    -1,    -1,    -1,   110,   111,     8,     9,
      10,    11,    12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,   110,   111,     8,     9,    10,    11,    12,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,   111,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    61,    62,    63,    64,    65,    66,    67,    -1,    -1,
      -1,    -1,    -1,    -1,    74,    -1,    -1,    61,    62,    63,
      64,    65,    66,    67,    -1,    69,    -1,    -1,    -1,    -1,
      74,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   203,
     204,   205,   206,   207,   208,   209,   210,   211,   212,   213,
     110,   111,     3,    -1,   218,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,   110,   111,    -1,    -1,
     218,   203,   204,   205,   206,   207,   208,   209,   210,   211,
     212,   213,    -1,    -1,    -1,    -1,   218,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,     3,   203,   204,   205,   206,   207,   208,   209,
     210,   211,   212,   213,    -1,    -1,    -1,    -1,   218,   203,
     204,   205,   206,   207,   208,   209,   210,   211,   212,   213,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,   132,   133,   134,   135,   136,   137,   138,   139,   140,
     141,   142,   143,   144,   145,   146,   147,   148,   149,   150,
     151,   152,   153,   154,   155,   156,   157,   158,   159,   160,
     161,   162,   163,   164,   165,   166,   167,   168,   169,   170,
     171,   172,   173,   174,   175,   176,   177,   178,   179,   180,
     181,   182,   183,   184,   185,   186,   187,   188,   189,   190,
     191,   192,   193,   194,   195,   196,   197,   198,   199,   200,
     201,   202,    -1,   204,    -1,    -1,    -1,    -1,    -1,   210,
     121,   122,   123,   124,   125,   126,   127,   128,   129,   130,
     131,   132,   133,   134,   135,   136,   137,   138,   139,   140,
     141,   142,   143,   144,   145,   146,   147,   148,   149,   150,
     151,   152,   153,   154,   155,   156,   157,   158,   159,   160,
     161,   162,   163,   164,   165,   166,   167,   168,   169,   170,
     171,   172,   173,   174,   175,   176,   177,   178,   179,   180,
     181,   182,   183,   184,   185,   186,   187,   188,   189,   190,
     191,   192,   193,   194,   195,   196,   197,   198,   199,   200,
     201,   202,    -1,   204,     3,     4,     5,     6,    -1,   210,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    77,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   107,   108,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,   132,   133,   134,   135,   136,   137,   138,
     139,   140,   141,   142,   143,   144,   145,   146,   147,   148,
     149,   150,   151,   152,   153,   154,   155,   156,   157,   158,
     159,   160,   161,   162,   163,   164,   165,   166,   167,   168,
     169,   170,   171,   172,   173,   174,   175,   176,   177,   178,
     179,   180,   181,   182,   183,   184,   185,   186,   187,   188,
     189,   190,   191,   192,   193,   194,   195,   196,   197,   198,
     199,   200,   201,   202,    -1,   204,    -1,    -1,    -1,   208,
     209,     3,     4,    -1,     6,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      52,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    61,    62,    63,    64,
      65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    96,    97,    -1,    -1,   107,   108,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   110,   111,    -1,    -1,   121,
     122,   123,   124,   125,   126,   127,   128,   129,   130,   131,
     132,   133,   134,   135,   136,   137,   138,   139,   140,   141,
     142,   143,   144,   145,   146,   147,   148,   149,   150,   151,
     152,   153,   154,   155,   156,   157,   158,   159,   160,   161,
     162,   163,   164,   165,   166,   167,   168,   169,   170,   171,
     172,   173,   174,   175,   176,   177,   178,   179,   180,   181,
     182,   183,   184,   185,   186,   187,   188,   189,   190,   191,
     192,   193,   194,   195,   196,   197,   198,   199,   200,   201,
     202,    -1,   204,    -1,    -1,    -1,   208,   209,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,     8,
       9,    10,    11,    12,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    21,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    20,    -1,     8,     9,    10,
      11,    12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    61,    62,    63,    64,    65,    66,    67,    -1,
      -1,    -1,    -1,    -1,    -1,    74,    61,    62,    63,    64,
      65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,
      61,    62,    63,    64,    65,    66,    67,    -1,    -1,    70,
      -1,    -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,   110,   111,     8,     9,    10,    11,    12,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,   110,   111,     8,     9,    10,
      11,    12,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   110,
     111,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    60,    61,    62,    63,    64,
      65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,    74,
      61,    62,    63,    64,    65,    66,    67,    -1,    -1,    70,
      -1,    -1,    -1,    74,     8,     9,    10,    11,    12,    -1,
      -1,    -1,    -1,    -1,   203,   204,   205,   206,   207,   208,
     209,   210,   211,   212,   213,   110,   111,    -1,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,   110,
     111,    -1,   203,   204,   205,   206,   207,   208,   209,   210,
     211,   212,   213,    -1,    -1,    -1,    -1,    61,    62,    63,
      64,    65,    66,    67,    -1,    -1,    -1,    -1,    -1,    -1,
      74,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
       8,     9,    10,    11,    12,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,   110,   111,     8,     9,
      10,    11,    12,    -1,    -1,    -1,    -1,    -1,   203,   204,
     205,   206,   207,   208,   209,   210,   211,   212,   213,    -1,
      -1,    -1,   203,   204,   205,   206,   207,   208,   209,   210,
     211,   212,   213,    61,    -1,    63,    64,    65,    66,    67,
      -1,    -1,    -1,    -1,    -1,    -1,    74,    -1,    -1,    -1,
      -1,    -1,    -1,    63,    64,    65,    66,    67,    -1,    -1,
      -1,    -1,    -1,    -1,    74,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,   110,   111,    -1,    -1,     3,    -1,    -1,   203,
     204,   205,   206,   207,   208,   209,   210,   211,   212,   213,
     110,   111,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    48,    49,    -1,    -1,    -1,    -1,    -1,    -1,    56,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
       3,    -1,    -1,    -1,    -1,   203,   204,   205,   206,   207,
     208,   209,   210,   211,   212,   213,    -1,    -1,    -1,    -1,
      -1,    -1,    25,   203,   204,   205,   206,   207,   208,   209,
     210,   211,   212,   213,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,   132,   133,   134,   135,   136,
     137,   138,   139,   140,   141,   142,   143,   144,   145,   146,
     147,   148,   149,   150,   151,   152,   153,   154,   155,   156,
     157,   158,   159,   160,   161,   162,   163,   164,   165,   166,
     167,   168,   169,   170,   171,   172,   173,   174,   175,   176,
     177,   178,   179,   180,   181,   182,   183,   184,   185,   186,
     187,   188,   189,   190,   191,   192,   193,   194,   195,   196,
     197,   198,   199,   200,   201,   202,     3,   204,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    91,    92,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    25,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,   121,   122,   123,   124,   125,   126,
     127,   128,   129,   130,   131,   132,   133,   134,   135,   136,
     137,   138,   139,   140,   141,   142,   143,   144,   145,   146,
     147,   148,   149,   150,   151,   152,   153,   154,   155,   156,
     157,   158,   159,   160,   161,   162,   163,   164,   165,   166,
     167,   168,   169,   170,   171,   172,   173,   174,   175,   176,
     177,   178,   179,   180,   181,   182,   183,   184,   185,   186,
     187,   188,   189,   190,   191,   192,   193,   194,   195,   196,
     197,   198,   199,   200,   201,   202,    -1,   204,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    60,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    81,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    77,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    77,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    76,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,     3,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
       3,   204,   121,   122,   123,   124,   125,   126,   127,   128,
     129,   130,   131,   132,   133,   134,   135,   136,   137,   138,
     139,   140,   141,   142,   143,   144,   145,   146,   147,   148,
     149,   150,   151,   152,   153,   154,   155,   156,   157,   158,
     159,   160,   161,   162,   163,   164,   165,   166,   167,   168,
     169,   170,   171,   172,   173,   174,   175,   176,   177,   178,
     179,   180,   181,   182,   183,   184,   185,   186,   187,   188,
     189,   190,   191,   192,   193,   194,   195,   196,   197,   198,
     199,   200,   201,   202,    -1,   204,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,   121,   122,
     123,   124,   125,   126,   127,   128,   129,   130,   131,   132,
     133,   134,   135,   136,   137,   138,   139,   140,   141,   142,
     143,   144,   145,   146,   147,   148,   149,   150,   151,   152,
     153,   154,   155,   156,   157,   158,   159,   160,   161,   162,
     163,   164,   165,   166,   167,   168,   169,   170,   171,   172,
     173,   174,   175,   176,   177,   178,   179,   180,   181,   182,
     183,   184,   185,   186,   187,   188,   189,   190,   191,   192,
     193,   194,   195,   196,   197,   198,   199,   200,   201,   202,
      -1,   204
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
     213,   232,   328,   346,   220,   217,   215,   217,   255,   218,
     219,   204,   217,   241,   346,    31,   217,   243,   346,   318,
     318,     4,     5,     6,    77,   107,   108,   208,   209,   297,
     321,   346,   320,   321,   346,   242,    81,   289,   291,   292,
     346,    79,   265,   265,   265,    73,   282,   282,   346,   241,
     175,   157,   169,   202,   219,   345,   346,    14,    80,   218,
     219,   207,   295,   241,   117,   165,   316,   218,   247,   248,
     249,   325,   226,   226,   226,    25,   325,   325,   325,   337,
      69,    71,   338,   325,   225,   324,   325,   297,   343,     4,
       4,   226,   218,   218,   217,   234,   235,   236,   240,   332,
     346,   231,    15,   244,     3,   121,   122,   123,   124,   125,
     126,   127,   128,   129,   131,   132,   133,   134,   136,   137,
     138,   139,   140,   141,   142,   185,   186,   187,   188,   189,
     190,   191,   192,   193,   194,   195,   339,   340,   325,   325,
     325,   346,   325,   325,    65,    66,    67,    74,    63,   107,
     108,   109,   118,   217,   325,   325,   208,   209,   327,   330,
     217,    77,   326,   346,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,    25,    26,   210,   225,   325,
     334,   335,   210,   346,   345,    77,   225,   256,   325,   324,
     218,   243,   260,   346,   345,   215,   320,   320,     6,     6,
     219,    53,   262,   291,   292,   295,    63,   241,   241,   277,
     346,   166,   167,   283,   283,    36,    38,   285,   286,   158,
     160,   161,   303,   302,   218,   219,     4,   154,   306,     4,
     155,   307,   313,   293,     4,    52,   107,   108,   296,   297,
     346,   164,   164,   283,   253,   219,    96,    97,   250,   251,
      21,    20,    70,   338,   325,   325,    45,    60,   218,   218,
     219,   218,   219,   217,   225,   235,   236,   219,    51,    54,
      55,    56,    57,    59,   237,   242,   242,   215,   325,    16,
     245,   215,   342,   344,   344,   344,   344,   344,   344,   344,
     344,   130,   342,   342,   342,   135,   342,   344,   344,   344,
     342,   342,   344,   342,   344,   344,   344,   342,   342,   344,
     344,   344,   344,   344,   344,   217,   325,   325,   327,   107,
     108,   109,   118,   225,   324,   327,   327,     9,    10,    11,
      12,    61,   204,   205,   206,   207,   208,   209,   210,   211,
     212,   213,   328,     8,    10,    11,    12,   205,   206,   207,
     208,   209,   210,   211,   212,   213,   329,   346,   215,   221,
     335,   335,   218,   218,   218,   219,   215,   218,    29,    83,
     258,   218,   219,   233,   207,   218,   346,   321,   234,   244,
     296,    73,   217,   217,    52,   170,   287,    76,   274,   287,
     219,   159,   162,   158,   346,    81,   109,   147,   149,   150,
     151,   152,   153,   172,   173,   308,   309,   310,   308,   249,
     174,   252,   325,   325,   325,    45,    70,   339,   325,   297,
     218,   218,   235,   235,    58,   238,   238,   238,    51,    51,
     346,    17,    18,   246,   346,   344,   220,   344,   344,   344,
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
     232,   233,   233,   234,   234,   235,   235,   235,   235,   235,
     236,   236,   236,   237,   237,   237,   237,   238,   238,   239,
     239,   239,   240,   240,   241,   241,   241,   242,   242,   242,
     243,   243,   244,   244,   245,   245,   246,   246,   247,   247,
     248,   248,   249,   250,   251,   251,   251,   252,   252,   252,
     253,   253,   253,   253,   253,   253,   254,   255,   255,   256,
     256,   257,   257,   257,   258,   258,   259,   260,   260,   261,
     262,   262,   263,   263,   264,   264,   264,   265,   265,   266,
     266,   267,   267,   267,   268,   268,   269,   269,   270,   271,
     271,   272,   272,   272,   272,   272,   272,   273,   273,   273,
     274,   274,   275,   276,   276,   277,   277,   278,   278,   279,
     279,   280,   280,   280,   281,   281,   281,   282,   282,   283,
     283,   283,   284,   285,   285,   286,   286,   286,   286,   287,
     287,   288,   289,   289,   289,   290,   290,   291,   291,   292,
     293,   293,   294,   294,   294,   294,   295,   295,   296,   296,
     296,   296,   296,   296,   297,   297,   297,   298,   298,   298,
     298,   298,   299,   299,   299,   300,   300,   301,   301,   302,
     302,   302,   302,   302,   303,   303,   303,   303,   304,   304,
     305,   305,   306,   306,   307,   307,   308,   308,   308,   309,
     309,   310,   310,   310,   310,   310,   310,   310,   310,   310,
     311,   311,   311,   311,   312,   312,   312,   312,   312,   313,
     313,   314,   315,   315,   315,   316,   316,   316,   317,   317,
     317,   317,   317,   317,   317,   317,   317,   317,   317,   317,
     318,   318,   318,   319,   319,   320,   320,   321,   321,   321,
     321,   321,   321,   321,   322,   323,   323,   323,   323,   324,
     324,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   325,   325,   325,   325,   325,   325,   325,   325,
     325,   325,   326,   326,   326,   326,   327,   327,   327,   327,
     327,   327,   327,   327,   327,   327,   327,   327,   327,   327,
     327,   327,   327,   327,   328,   328,   328,   329,   329,   329,
     329,   329,   329,   329,   329,   329,   329,   329,   329,   329,
     330,   330,   330,   330,   330,   330,   330,   330,   330,   330,
     330,   330,   330,   330,   330,   330,   330,   330,   330,   330,
     330,   330,   330,   330,   330,   330,   330,   331,   331,   331,
     331,   331,   332,   332,   332,   332,   332,   333,   333,   334,
     334,   335,   335,   336,   336,   337,   337,   338,   338,   339,
     339,   339,   339,   339,   339,   339,   339,   339,   339,   339,
     339,   339,   339,   339,   339,   339,   339,   340,   340,   340,
     340,   340,   340,   340,   340,   340,   340,   340,   340,   340,
     340,   340,   340,   340,   341,   341,   341,   342,   342,   343,
     343,   344,   344,   344,   345,   345,   346,   346,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347,   347,   347,   347,   347,   347,   347,   347,   347,   347,
     347
};

/* YYR2[RULE-NUM] -- Number of symbols on the right-hand side of rule RULE-NUM.  */
static const yytype_int8 yyr2[] =
{
       0,     2,     0,     2,     3,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     3,     1,     5,     4,     4,     4,     7,     2,     1,
       0,     1,     1,     0,     1,     3,     2,     1,     2,     1,
       0,     2,     0,     1,     3,     2,     1,     4,     4,     2,
       5,     4,     4,     1,     2,     2,     2,     1,     0,     2,
       4,     0,     1,     4,     1,     3,     5,     3,     2,     0,
       3,     0,     2,     0,     3,     0,     2,     0,     3,     0,
       1,     3,     2,     2,     1,     1,     0,     2,     2,     0,
       2,     2,     2,     4,     4,     0,     6,     3,     0,     1,
       2,     3,     5,     2,     2,     0,     8,     3,     5,     7,
       2,     0,     9,     9,     1,     1,     0,     3,     0,     2,
       0,     4,     2,     0,     1,     3,     1,     1,     3,     2,
       0,     3,     2,     3,     2,     3,     5,     6,     5,     5,
       2,     0,    12,     1,     0,     1,     0,     2,     0,     1,
       3,     2,     4,     2,     5,     5,     4,     1,     3,     1,
       1,     0,     5,     1,     3,     7,     6,     3,     5,     1,
       0,     4,     2,     1,     0,     1,     3,     1,     2,     3,
       3,     1,     1,     1,     1,     1,     1,     0,     1,     1,
       1,     1,     1,     1,     1,     2,     2,     3,     3,     2,
       2,     2,     1,     1,     0,     1,     0,     1,     3,     3,
       2,     2,     1,     2,     2,     2,     2,     1,     6,     6,
       3,     0,     1,     1,     1,     1,     4,     1,     0,     1,
       2,     1,     1,     1,     1,     2,     2,     2,     2,     3,
       5,     3,     2,     2,     1,     1,     2,     2,     0,     1,
       0,     5,     1,     1,     0,     2,     2,     0,     4,     5,
       5,     4,     2,     2,     2,     2,     2,     2,     2,     2,
       1,     1,     0,     1,     3,     1,     3,     1,     1,     1,
       1,     1,     1,     1,     3,     3,     1,     1,     0,     1,
       3,     1,     3,     3,     2,     3,     4,     2,     2,     3,
       4,     3,     4,     3,     4,     3,     3,     3,     3,     3,
       3,     5,     6,     5,     6,     5,     6,     3,     4,     3,
       4,     3,     3,     3,     3,     3,     3,     3,     2,     2,
       3,     3,     1,     3,     1,     3,     1,     3,     3,     3,
       3,     3,     3,     3,     3,     3,     3,     3,     3,     3,
       2,     2,     3,     3,     1,     4,     6,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       4,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       3,     3,     4,     1,     6,     4,     6,     1,     1,     1,
       1,     1,     1,     1,     3,     2,     3,     1,     3,     3,
       5,     5,     4,     4,     4,     5,     5,     1,     3,     1,
       0,     1,     3,     5,     4,     4,     5,     2,     0,     1,
       2,     2,     2,     2,     2,     3,     3,     2,     3,     3,
       4,     3,     2,     4,     3,     2,     4,     3,     5,     2,
       2,     2,     2,     3,     3,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     3,     3,     0,     3,     0,     1,
       3,     3,     4,     0,     1,     3,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     1,     1,     1,     1,     1,
       1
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
#line 283 "src/backend/parser/gram.y"
                                { sp_add_stmt(CTX, (yyvsp[0].node)); }
#line 3379 "src/backend/parser/generated/gram.tab.c"
    break;

  case 5: /* stmt_list: stmt  */
#line 285 "src/backend/parser/gram.y"
                                { sp_add_stmt(CTX, (yyvsp[0].node)); }
#line 3385 "src/backend/parser/generated/gram.tab.c"
    break;

  case 21: /* select_stmt: select_core opt_sort_clause opt_limit_clause  */
#line 312 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_select_sort_limit(CTX, (yyvsp[-2].node), (yyvsp[-1].list),
											(yyvsp[0].limit_clause).limit, (yyvsp[0].limit_clause).offset); }
#line 3392 "src/backend/parser/generated/gram.tab.c"
    break;

  case 23: /* select_core: '(' select_core ')' opt_sort_clause opt_limit_clause  */
#line 319 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_select_sort_limit(CTX, (yyvsp[-3].node), (yyvsp[-1].list),
											(yyvsp[0].limit_clause).limit, (yyvsp[0].limit_clause).offset); }
#line 3399 "src/backend/parser/generated/gram.tab.c"
    break;

  case 24: /* select_core: select_core UNION opt_all select_core  */
#line 322 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_UNION, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3405 "src/backend/parser/generated/gram.tab.c"
    break;

  case 25: /* select_core: select_core INTERSECT opt_all select_core  */
#line 324 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_INTERSECT, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3411 "src/backend/parser/generated/gram.tab.c"
    break;

  case 26: /* select_core: select_core EXCEPT opt_all select_core  */
#line 326 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_op(CTX, SP_SETOP_EXCEPT, (yyvsp[-1].ival), (yyvsp[-3].node), (yyvsp[0].node)); }
#line 3417 "src/backend/parser/generated/gram.tab.c"
    break;

  case 27: /* simple_select: SELECT opt_distinct target_list opt_from_clause opt_where opt_group_clause opt_having  */
#line 332 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_select(CTX, (yyvsp[-5].ival), (yyvsp[-4].list), (yyvsp[-3].list), (yyvsp[-2].node), (yyvsp[-1].list), (yyvsp[0].node),
								 NULL, NULL, NULL); }
#line 3424 "src/backend/parser/generated/gram.tab.c"
    break;

  case 28: /* simple_select: VALUES values_list  */
#line 335 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_values_select(CTX, (yyvsp[0].list)); }
#line 3430 "src/backend/parser/generated/gram.tab.c"
    break;

  case 29: /* opt_distinct: DISTINCT  */
#line 339 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3436 "src/backend/parser/generated/gram.tab.c"
    break;

  case 30: /* opt_distinct: %empty  */
#line 340 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3442 "src/backend/parser/generated/gram.tab.c"
    break;

  case 31: /* opt_all: ALL  */
#line 344 "src/backend/parser/gram.y"
                                                                        { (yyval.ival) = 1; }
#line 3448 "src/backend/parser/generated/gram.tab.c"
    break;

  case 32: /* opt_all: DISTINCT  */
#line 345 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3454 "src/backend/parser/generated/gram.tab.c"
    break;

  case 33: /* opt_all: %empty  */
#line 346 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3460 "src/backend/parser/generated/gram.tab.c"
    break;

  case 34: /* target_list: target_el  */
#line 350 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3466 "src/backend/parser/generated/gram.tab.c"
    break;

  case 35: /* target_list: target_list ',' target_el  */
#line 351 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3472 "src/backend/parser/generated/gram.tab.c"
    break;

  case 36: /* target_el: a_expr opt_as_alias  */
#line 356 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_res_target(CTX, (yyvsp[0].str), (yyvsp[-1].node)); }
#line 3478 "src/backend/parser/generated/gram.tab.c"
    break;

  case 37: /* target_el: '*'  */
#line 358 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_res_target(CTX, NULL, sp_a_star(CTX)); }
#line 3484 "src/backend/parser/generated/gram.tab.c"
    break;

  case 38: /* opt_as_alias: AS ColId  */
#line 362 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 3490 "src/backend/parser/generated/gram.tab.c"
    break;

  case 39: /* opt_as_alias: ColId  */
#line 363 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 3496 "src/backend/parser/generated/gram.tab.c"
    break;

  case 40: /* opt_as_alias: %empty  */
#line 364 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 3502 "src/backend/parser/generated/gram.tab.c"
    break;

  case 41: /* opt_from_clause: FROM from_list  */
#line 368 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3508 "src/backend/parser/generated/gram.tab.c"
    break;

  case 42: /* opt_from_clause: %empty  */
#line 369 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3514 "src/backend/parser/generated/gram.tab.c"
    break;

  case 43: /* from_list: table_ref  */
#line 373 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3520 "src/backend/parser/generated/gram.tab.c"
    break;

  case 44: /* from_list: from_list ',' table_ref  */
#line 374 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3526 "src/backend/parser/generated/gram.tab.c"
    break;

  case 45: /* table_ref: relation_expr opt_alias_clause  */
#line 379 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_alias(CTX, (yyvsp[-1].node), (yyvsp[0].node)); }
#line 3532 "src/backend/parser/generated/gram.tab.c"
    break;

  case 47: /* table_ref: '(' joined_table ')' opt_alias_clause  */
#line 382 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_set_alias(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 3538 "src/backend/parser/generated/gram.tab.c"
    break;

  case 48: /* table_ref: '(' select_stmt ')' opt_alias_clause  */
#line 384 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_subselect(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 3544 "src/backend/parser/generated/gram.tab.c"
    break;

  case 49: /* table_ref: func_expr opt_alias_clause  */
#line 386 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_function(CTX, (yyvsp[-1].node), (yyvsp[0].node)); }
#line 3550 "src/backend/parser/generated/gram.tab.c"
    break;

  case 50: /* joined_table: table_ref join_type JOIN table_ref opt_join_quals2  */
#line 391 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_join_expr(CTX, (yyvsp[-3].ival), (yyvsp[-4].node), (yyvsp[-1].node), (yyvsp[0].join_quals).quals,
									(yyvsp[0].join_quals).using_cols, NULL); }
#line 3557 "src/backend/parser/generated/gram.tab.c"
    break;

  case 51: /* joined_table: table_ref CROSS JOIN table_ref  */
#line 394 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_join_expr(CTX, SP_JOIN_CROSS, (yyvsp[-3].node), (yyvsp[0].node),
									NULL, NULL, NULL); }
#line 3564 "src/backend/parser/generated/gram.tab.c"
    break;

  case 52: /* joined_table: table_ref JOIN table_ref opt_join_quals2  */
#line 397 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_join_expr(CTX, SP_JOIN_INNER, (yyvsp[-3].node), (yyvsp[-1].node),
									(yyvsp[0].join_quals).quals, (yyvsp[0].join_quals).using_cols, NULL); }
#line 3571 "src/backend/parser/generated/gram.tab.c"
    break;

  case 53: /* join_type: INNER  */
#line 402 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_JOIN_INNER; }
#line 3577 "src/backend/parser/generated/gram.tab.c"
    break;

  case 54: /* join_type: LEFT opt_outer  */
#line 403 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = SP_JOIN_LEFT; }
#line 3583 "src/backend/parser/generated/gram.tab.c"
    break;

  case 55: /* join_type: RIGHT opt_outer  */
#line 404 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = SP_JOIN_RIGHT; }
#line 3589 "src/backend/parser/generated/gram.tab.c"
    break;

  case 56: /* join_type: FULL opt_outer  */
#line 405 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = SP_JOIN_FULL; }
#line 3595 "src/backend/parser/generated/gram.tab.c"
    break;

  case 59: /* opt_join_quals2: ON a_expr  */
#line 415 "src/backend/parser/gram.y"
                                { (yyval.join_quals).quals = (yyvsp[0].node); (yyval.join_quals).using_cols = NULL; }
#line 3601 "src/backend/parser/generated/gram.tab.c"
    break;

  case 60: /* opt_join_quals2: USING '(' column_list ')'  */
#line 417 "src/backend/parser/gram.y"
                                { (yyval.join_quals).quals = NULL; (yyval.join_quals).using_cols = (yyvsp[-1].strlist); }
#line 3607 "src/backend/parser/generated/gram.tab.c"
    break;

  case 61: /* opt_join_quals2: %empty  */
#line 419 "src/backend/parser/gram.y"
                                { (yyval.join_quals).quals = NULL; (yyval.join_quals).using_cols = NULL; }
#line 3613 "src/backend/parser/generated/gram.tab.c"
    break;

  case 63: /* relation_expr: ONLY '(' qualified_name ')'  */
#line 424 "src/backend/parser/gram.y"
                                                                { (yyval.node) = (yyvsp[-1].node); }
#line 3619 "src/backend/parser/generated/gram.tab.c"
    break;

  case 64: /* qualified_name: ColId  */
#line 429 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_var(CTX, NULL, (yyvsp[0].str), NULL); }
#line 3625 "src/backend/parser/generated/gram.tab.c"
    break;

  case 65: /* qualified_name: ColId '.' ColId  */
#line 431 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_var(CTX, (yyvsp[-2].str), (yyvsp[0].str), NULL); }
#line 3631 "src/backend/parser/generated/gram.tab.c"
    break;

  case 66: /* qualified_name: ColId '.' ColId '.' ColId  */
#line 433 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_range_var(CTX, (yyvsp[-2].str), (yyvsp[0].str), NULL); }
#line 3637 "src/backend/parser/generated/gram.tab.c"
    break;

  case 67: /* opt_alias_clause: AS ColId opt_col_aliases  */
#line 437 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_alias(CTX, (yyvsp[-1].str), (yyvsp[0].strlist)); }
#line 3643 "src/backend/parser/generated/gram.tab.c"
    break;

  case 68: /* opt_alias_clause: ColId opt_col_aliases  */
#line 438 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_alias(CTX, (yyvsp[-1].str), (yyvsp[0].strlist)); }
#line 3649 "src/backend/parser/generated/gram.tab.c"
    break;

  case 69: /* opt_alias_clause: %empty  */
#line 439 "src/backend/parser/gram.y"
                                                                        { (yyval.node) = NULL; }
#line 3655 "src/backend/parser/generated/gram.tab.c"
    break;

  case 70: /* opt_col_aliases: '(' column_list ')'  */
#line 443 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 3661 "src/backend/parser/generated/gram.tab.c"
    break;

  case 71: /* opt_col_aliases: %empty  */
#line 444 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 3667 "src/backend/parser/generated/gram.tab.c"
    break;

  case 72: /* opt_where: WHERE a_expr  */
#line 448 "src/backend/parser/gram.y"
                                                        { (yyval.node) = (yyvsp[0].node); }
#line 3673 "src/backend/parser/generated/gram.tab.c"
    break;

  case 73: /* opt_where: %empty  */
#line 449 "src/backend/parser/gram.y"
                                                                { (yyval.node) = NULL; }
#line 3679 "src/backend/parser/generated/gram.tab.c"
    break;

  case 74: /* opt_group_clause: GROUP BY expr_list  */
#line 453 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3685 "src/backend/parser/generated/gram.tab.c"
    break;

  case 75: /* opt_group_clause: %empty  */
#line 454 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3691 "src/backend/parser/generated/gram.tab.c"
    break;

  case 76: /* opt_having: HAVING a_expr  */
#line 458 "src/backend/parser/gram.y"
                                                        { (yyval.node) = (yyvsp[0].node); }
#line 3697 "src/backend/parser/generated/gram.tab.c"
    break;

  case 77: /* opt_having: %empty  */
#line 459 "src/backend/parser/gram.y"
                                                                { (yyval.node) = NULL; }
#line 3703 "src/backend/parser/generated/gram.tab.c"
    break;

  case 78: /* opt_sort_clause: ORDER BY sort_list  */
#line 463 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3709 "src/backend/parser/generated/gram.tab.c"
    break;

  case 79: /* opt_sort_clause: %empty  */
#line 464 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3715 "src/backend/parser/generated/gram.tab.c"
    break;

  case 80: /* sort_list: sort_by  */
#line 468 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 3721 "src/backend/parser/generated/gram.tab.c"
    break;

  case 81: /* sort_list: sort_list ',' sort_by  */
#line 469 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3727 "src/backend/parser/generated/gram.tab.c"
    break;

  case 82: /* sort_by: a_expr opt_sort_dir  */
#line 474 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sort_by(CTX, (yyvsp[-1].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 3733 "src/backend/parser/generated/gram.tab.c"
    break;

  case 83: /* opt_sort_dir: opt_asc_desc opt_nulls_order  */
#line 479 "src/backend/parser/gram.y"
                                { (yyval.sort_dir).dir = (yyvsp[-1].ival); (yyval.sort_dir).nulls = (yyvsp[0].ival); }
#line 3739 "src/backend/parser/generated/gram.tab.c"
    break;

  case 84: /* opt_asc_desc: ASC  */
#line 483 "src/backend/parser/gram.y"
                                                                        { (yyval.ival) = SP_SORT_ASC; }
#line 3745 "src/backend/parser/generated/gram.tab.c"
    break;

  case 85: /* opt_asc_desc: DESC  */
#line 484 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_SORT_DESC; }
#line 3751 "src/backend/parser/generated/gram.tab.c"
    break;

  case 86: /* opt_asc_desc: %empty  */
#line 485 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_SORT_DEFAULT; }
#line 3757 "src/backend/parser/generated/gram.tab.c"
    break;

  case 87: /* opt_nulls_order: NULLS FIRST  */
#line 489 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_NULLS_FIRST; }
#line 3763 "src/backend/parser/generated/gram.tab.c"
    break;

  case 88: /* opt_nulls_order: NULLS LAST  */
#line 490 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_NULLS_LAST; }
#line 3769 "src/backend/parser/generated/gram.tab.c"
    break;

  case 89: /* opt_nulls_order: %empty  */
#line 491 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = SP_NULLS_DEFAULT; }
#line 3775 "src/backend/parser/generated/gram.tab.c"
    break;

  case 90: /* opt_limit_clause: LIMIT a_expr  */
#line 496 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[0].node); (yyval.limit_clause).offset = NULL; }
#line 3781 "src/backend/parser/generated/gram.tab.c"
    break;

  case 91: /* opt_limit_clause: LIMIT ALL  */
#line 498 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = NULL; }
#line 3787 "src/backend/parser/generated/gram.tab.c"
    break;

  case 92: /* opt_limit_clause: OFFSET a_expr  */
#line 500 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = (yyvsp[0].node); }
#line 3793 "src/backend/parser/generated/gram.tab.c"
    break;

  case 93: /* opt_limit_clause: LIMIT a_expr OFFSET a_expr  */
#line 502 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[-2].node); (yyval.limit_clause).offset = (yyvsp[0].node); }
#line 3799 "src/backend/parser/generated/gram.tab.c"
    break;

  case 94: /* opt_limit_clause: OFFSET a_expr LIMIT a_expr  */
#line 504 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = (yyvsp[0].node); (yyval.limit_clause).offset = (yyvsp[-2].node); }
#line 3805 "src/backend/parser/generated/gram.tab.c"
    break;

  case 95: /* opt_limit_clause: %empty  */
#line 506 "src/backend/parser/gram.y"
                                { (yyval.limit_clause).limit = NULL; (yyval.limit_clause).offset = NULL; }
#line 3811 "src/backend/parser/generated/gram.tab.c"
    break;

  case 96: /* insert_stmt: INSERT INTO relation_expr opt_insert_cols insert_rest opt_returning  */
#line 516 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_insert(CTX, (yyvsp[-3].node), (yyvsp[-2].strlist), (yyvsp[-1].insert_rest).select_stmt,
								 (yyvsp[-1].insert_rest).values, (yyvsp[0].list)); }
#line 3818 "src/backend/parser/generated/gram.tab.c"
    break;

  case 97: /* opt_insert_cols: '(' column_list ')'  */
#line 521 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 3824 "src/backend/parser/generated/gram.tab.c"
    break;

  case 98: /* opt_insert_cols: %empty  */
#line 522 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 3830 "src/backend/parser/generated/gram.tab.c"
    break;

  case 99: /* insert_rest: select_stmt  */
#line 527 "src/backend/parser/gram.y"
                                { (yyval.insert_rest).select_stmt = (yyvsp[0].node); (yyval.insert_rest).values = NULL; }
#line 3836 "src/backend/parser/generated/gram.tab.c"
    break;

  case 100: /* insert_rest: DEFAULT VALUES  */
#line 529 "src/backend/parser/gram.y"
                                { (yyval.insert_rest).select_stmt = NULL;
				  (yyval.insert_rest).values = L1(sp_values_row(CTX, NULL)); }
#line 3843 "src/backend/parser/generated/gram.tab.c"
    break;

  case 101: /* values_list: '(' expr_list ')'  */
#line 535 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_values_row(CTX, (yyvsp[-1].list))); }
#line 3849 "src/backend/parser/generated/gram.tab.c"
    break;

  case 102: /* values_list: values_list ',' '(' expr_list ')'  */
#line 537 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_values_row(CTX, (yyvsp[-1].list))); }
#line 3855 "src/backend/parser/generated/gram.tab.c"
    break;

  case 103: /* values_list: '(' ')'  */
#line 539 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_values_row(CTX, NULL)); }
#line 3861 "src/backend/parser/generated/gram.tab.c"
    break;

  case 104: /* opt_returning: RETURNING target_list  */
#line 543 "src/backend/parser/gram.y"
                                                { (yyval.list) = (yyvsp[0].list); }
#line 3867 "src/backend/parser/generated/gram.tab.c"
    break;

  case 105: /* opt_returning: %empty  */
#line 544 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3873 "src/backend/parser/generated/gram.tab.c"
    break;

  case 106: /* update_stmt: UPDATE relation_expr opt_alias_clause SET set_list opt_from_clause opt_where opt_returning  */
#line 550 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_update(CTX, sp_set_alias(CTX, (yyvsp[-6].node), (yyvsp[-5].node)), (yyvsp[-3].list), (yyvsp[-2].list), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3879 "src/backend/parser/generated/gram.tab.c"
    break;

  case 107: /* set_list: ColId '=' a_expr  */
#line 555 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_res_target(CTX, (yyvsp[-2].str), (yyvsp[0].node))); }
#line 3885 "src/backend/parser/generated/gram.tab.c"
    break;

  case 108: /* set_list: set_list ',' ColId '=' a_expr  */
#line 557 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_res_target(CTX, (yyvsp[-2].str), (yyvsp[0].node))); }
#line 3891 "src/backend/parser/generated/gram.tab.c"
    break;

  case 109: /* delete_stmt: DELETE FROM relation_expr opt_alias_clause opt_using_clause opt_where opt_returning  */
#line 563 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_delete(CTX, sp_set_alias(CTX, (yyvsp[-4].node), (yyvsp[-3].node)), (yyvsp[-2].list), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3897 "src/backend/parser/generated/gram.tab.c"
    break;

  case 110: /* opt_using_clause: USING from_list  */
#line 567 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[0].list); }
#line 3903 "src/backend/parser/generated/gram.tab.c"
    break;

  case 111: /* opt_using_clause: %empty  */
#line 568 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3909 "src/backend/parser/generated/gram.tab.c"
    break;

  case 112: /* create_table_stmt: CREATE opt_temp TABLE opt_if_not_exists qualified_name '(' table_elt_list ')' opt_with_options  */
#line 578 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_table(CTX, (yyvsp[-4].node), (yyvsp[-2].list), (yyvsp[-5].ival), (yyvsp[-7].ival), 0, (yyvsp[0].list)); }
#line 3915 "src/backend/parser/generated/gram.tab.c"
    break;

  case 113: /* create_table_stmt: CREATE UNLOGGED TABLE opt_if_not_exists qualified_name '(' table_elt_list ')' opt_with_options  */
#line 581 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_table(CTX, (yyvsp[-4].node), (yyvsp[-2].list), (yyvsp[-5].ival), 0, 1, (yyvsp[0].list)); }
#line 3921 "src/backend/parser/generated/gram.tab.c"
    break;

  case 114: /* opt_temp: TEMP  */
#line 585 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3927 "src/backend/parser/generated/gram.tab.c"
    break;

  case 115: /* opt_temp: TEMPORARY  */
#line 586 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3933 "src/backend/parser/generated/gram.tab.c"
    break;

  case 116: /* opt_temp: %empty  */
#line 587 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3939 "src/backend/parser/generated/gram.tab.c"
    break;

  case 117: /* opt_if_not_exists: IF NOT EXISTS  */
#line 591 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 1; }
#line 3945 "src/backend/parser/generated/gram.tab.c"
    break;

  case 118: /* opt_if_not_exists: %empty  */
#line 592 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3951 "src/backend/parser/generated/gram.tab.c"
    break;

  case 119: /* opt_if_exists: IF EXISTS  */
#line 596 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 3957 "src/backend/parser/generated/gram.tab.c"
    break;

  case 120: /* opt_if_exists: %empty  */
#line 597 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 3963 "src/backend/parser/generated/gram.tab.c"
    break;

  case 121: /* opt_with_options: WITH '(' def_list ')'  */
#line 601 "src/backend/parser/gram.y"
                                                { (yyval.list) = (yyvsp[-1].list); }
#line 3969 "src/backend/parser/generated/gram.tab.c"
    break;

  case 122: /* opt_with_options: WITHOUT OIDS  */
#line 602 "src/backend/parser/gram.y"
                                        { (yyval.list) = NULL; }
#line 3975 "src/backend/parser/generated/gram.tab.c"
    break;

  case 123: /* opt_with_options: %empty  */
#line 603 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 3981 "src/backend/parser/generated/gram.tab.c"
    break;

  case 124: /* table_elt_list: table_elt  */
#line 607 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 3987 "src/backend/parser/generated/gram.tab.c"
    break;

  case 125: /* table_elt_list: table_elt_list ',' table_elt  */
#line 608 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 3993 "src/backend/parser/generated/gram.tab.c"
    break;

  case 128: /* column_def: ColId typename col_constraint_list  */
#line 618 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_def(CTX, (yyvsp[-2].str), (yyvsp[-1].node), (yyvsp[0].list)); }
#line 3999 "src/backend/parser/generated/gram.tab.c"
    break;

  case 129: /* col_constraint_list: col_constraint_list col_constraint  */
#line 623 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 4005 "src/backend/parser/generated/gram.tab.c"
    break;

  case 130: /* col_constraint_list: %empty  */
#line 624 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 4011 "src/backend/parser/generated/gram.tab.c"
    break;

  case 131: /* col_constraint: opt_constraint_name NOT NULL_P  */
#line 629 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_NOT_NULL, (yyvsp[-2].str),
									 NULL, NULL); }
#line 4018 "src/backend/parser/generated/gram.tab.c"
    break;

  case 132: /* col_constraint: opt_constraint_name NULL_P  */
#line 632 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_NULL, (yyvsp[-1].str), NULL, NULL); }
#line 4024 "src/backend/parser/generated/gram.tab.c"
    break;

  case 133: /* col_constraint: opt_constraint_name PRIMARY KEY  */
#line 634 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-2].str),
									 NULL, NULL); }
#line 4031 "src/backend/parser/generated/gram.tab.c"
    break;

  case 134: /* col_constraint: opt_constraint_name UNIQUE  */
#line 637 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-1].str),
									 NULL, NULL); }
#line 4038 "src/backend/parser/generated/gram.tab.c"
    break;

  case 135: /* col_constraint: opt_constraint_name DEFAULT b_expr  */
#line 640 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_DEFAULT, (yyvsp[-2].str),
									 NULL, (yyvsp[0].node)); }
#line 4045 "src/backend/parser/generated/gram.tab.c"
    break;

  case 136: /* col_constraint: opt_constraint_name CHECK '(' a_expr ')'  */
#line 643 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_CHECK, (yyvsp[-4].str), NULL, (yyvsp[-1].node)); }
#line 4051 "src/backend/parser/generated/gram.tab.c"
    break;

  case 137: /* table_constraint: opt_constraint_name PRIMARY KEY '(' column_list ')'  */
#line 648 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-5].str),
									 (yyvsp[-1].strlist), NULL); }
#line 4058 "src/backend/parser/generated/gram.tab.c"
    break;

  case 138: /* table_constraint: opt_constraint_name UNIQUE '(' column_list ')'  */
#line 651 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-4].str), (yyvsp[-1].strlist), NULL); }
#line 4064 "src/backend/parser/generated/gram.tab.c"
    break;

  case 139: /* table_constraint: opt_constraint_name CHECK '(' a_expr ')'  */
#line 653 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_constraint(CTX, SP_CONSTR_CHECK, (yyvsp[-4].str), NULL, (yyvsp[-1].node)); }
#line 4070 "src/backend/parser/generated/gram.tab.c"
    break;

  case 140: /* opt_constraint_name: CONSTRAINT ColId  */
#line 657 "src/backend/parser/gram.y"
                                                        { (yyval.str) = (yyvsp[0].str); }
#line 4076 "src/backend/parser/generated/gram.tab.c"
    break;

  case 141: /* opt_constraint_name: %empty  */
#line 658 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4082 "src/backend/parser/generated/gram.tab.c"
    break;

  case 142: /* create_index_stmt: CREATE opt_unique INDEX opt_if_not_exists opt_index_name ON relation_expr opt_index_method '(' index_params ')' opt_where  */
#line 665 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_index(CTX, (yyvsp[-7].str), (yyvsp[-5].node), (yyvsp[-2].list), (yyvsp[-10].ival), (yyvsp[-8].ival), (yyvsp[0].node)); }
#line 4088 "src/backend/parser/generated/gram.tab.c"
    break;

  case 143: /* opt_unique: UNIQUE  */
#line 669 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 4094 "src/backend/parser/generated/gram.tab.c"
    break;

  case 144: /* opt_unique: %empty  */
#line 670 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 4100 "src/backend/parser/generated/gram.tab.c"
    break;

  case 145: /* opt_index_name: ColId  */
#line 674 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4106 "src/backend/parser/generated/gram.tab.c"
    break;

  case 146: /* opt_index_name: %empty  */
#line 675 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4112 "src/backend/parser/generated/gram.tab.c"
    break;

  case 147: /* opt_index_method: USING ColId  */
#line 679 "src/backend/parser/gram.y"
                                                                { (void) (yyvsp[0].str); }
#line 4118 "src/backend/parser/generated/gram.tab.c"
    break;

  case 149: /* index_params: index_elem  */
#line 684 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4124 "src/backend/parser/generated/gram.tab.c"
    break;

  case 150: /* index_params: index_params ',' index_elem  */
#line 685 "src/backend/parser/gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4130 "src/backend/parser/generated/gram.tab.c"
    break;

  case 151: /* index_elem: ColId opt_sort_dir  */
#line 690 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_index_elem(CTX, (yyvsp[-1].str), NULL, (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 4136 "src/backend/parser/generated/gram.tab.c"
    break;

  case 152: /* index_elem: '(' a_expr ')' opt_sort_dir  */
#line 692 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_index_elem(CTX, NULL, (yyvsp[-2].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 4142 "src/backend/parser/generated/gram.tab.c"
    break;

  case 153: /* index_elem: func_expr opt_sort_dir  */
#line 694 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_index_elem(CTX, NULL, (yyvsp[-1].node), (yyvsp[0].sort_dir).dir, (yyvsp[0].sort_dir).nulls); }
#line 4148 "src/backend/parser/generated/gram.tab.c"
    break;

  case 154: /* drop_stmt: DROP TABLE opt_if_exists qualified_name_list opt_cascade_restrict  */
#line 700 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_drop(CTX, (yyvsp[-1].list), (yyvsp[-2].ival), SP_DROP_TABLE); }
#line 4154 "src/backend/parser/generated/gram.tab.c"
    break;

  case 155: /* drop_stmt: DROP INDEX opt_if_exists qualified_name_list opt_cascade_restrict  */
#line 703 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_drop(CTX, (yyvsp[-1].list), (yyvsp[-2].ival), SP_DROP_INDEX); }
#line 4160 "src/backend/parser/generated/gram.tab.c"
    break;

  case 156: /* drop_stmt: DROP DATABASE opt_if_exists ColId  */
#line 705 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_drop(CTX,
							   L1(sp_range_var(CTX, NULL, (yyvsp[0].str), NULL)),
							   (yyvsp[-1].ival), SP_DROP_DATABASE); }
#line 4168 "src/backend/parser/generated/gram.tab.c"
    break;

  case 157: /* qualified_name_list: qualified_name  */
#line 711 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4174 "src/backend/parser/generated/gram.tab.c"
    break;

  case 158: /* qualified_name_list: qualified_name_list ',' qualified_name  */
#line 713 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4180 "src/backend/parser/generated/gram.tab.c"
    break;

  case 162: /* alter_table_stmt: ALTER TABLE opt_if_exists qualified_name alter_cmd_list  */
#line 724 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_table(CTX, (yyvsp[-1].node), (yyvsp[0].list)); (void) (yyvsp[-2].ival); }
#line 4186 "src/backend/parser/generated/gram.tab.c"
    break;

  case 163: /* alter_cmd_list: alter_cmd  */
#line 728 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4192 "src/backend/parser/generated/gram.tab.c"
    break;

  case 164: /* alter_cmd_list: alter_cmd_list ',' alter_cmd  */
#line 729 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4198 "src/backend/parser/generated/gram.tab.c"
    break;

  case 165: /* alter_cmd: ADD opt_constraint_name PRIMARY KEY '(' column_list ')'  */
#line 734 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_PRIMARY_KEY,
						sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, (yyvsp[-5].str),
									  (yyvsp[-1].strlist), NULL), NULL, 0); }
#line 4206 "src/backend/parser/generated/gram.tab.c"
    break;

  case 166: /* alter_cmd: ADD opt_constraint_name UNIQUE '(' column_list ')'  */
#line 738 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_UNIQUE,
						sp_constraint(CTX, SP_CONSTR_UNIQUE, (yyvsp[-4].str),
									  (yyvsp[-1].strlist), NULL), NULL, 0); }
#line 4214 "src/backend/parser/generated/gram.tab.c"
    break;

  case 167: /* alter_cmd: ADD opt_column column_def  */
#line 742 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_ADD_COLUMN, (yyvsp[0].node), NULL, 0); }
#line 4220 "src/backend/parser/generated/gram.tab.c"
    break;

  case 168: /* alter_cmd: DROP opt_column opt_if_exists ColId opt_cascade_restrict  */
#line 744 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_alter_cmd(CTX, SP_AT_DROP_COLUMN, NULL, (yyvsp[-1].str), (yyvsp[-2].ival)); }
#line 4226 "src/backend/parser/generated/gram.tab.c"
    break;

  case 171: /* createdb_stmt: CREATE DATABASE ColId opt_createdb_options  */
#line 754 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_create_database(CTX, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4232 "src/backend/parser/generated/gram.tab.c"
    break;

  case 172: /* opt_createdb_options: WITH createdb_opt_list  */
#line 758 "src/backend/parser/gram.y"
                                                { (yyval.list) = (yyvsp[0].list); }
#line 4238 "src/backend/parser/generated/gram.tab.c"
    break;

  case 174: /* opt_createdb_options: %empty  */
#line 760 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 4244 "src/backend/parser/generated/gram.tab.c"
    break;

  case 175: /* def_list: def_elem  */
#line 764 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4250 "src/backend/parser/generated/gram.tab.c"
    break;

  case 176: /* def_list: def_list ',' def_elem  */
#line 765 "src/backend/parser/gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4256 "src/backend/parser/generated/gram.tab.c"
    break;

  case 177: /* createdb_opt_list: createdb_elem  */
#line 769 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4262 "src/backend/parser/generated/gram.tab.c"
    break;

  case 178: /* createdb_opt_list: createdb_opt_list createdb_elem  */
#line 770 "src/backend/parser/gram.y"
                                                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 4268 "src/backend/parser/generated/gram.tab.c"
    break;

  case 179: /* createdb_elem: ColId opt_equals def_value  */
#line 775 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[-2].str), (yyvsp[0].node)); }
#line 4274 "src/backend/parser/generated/gram.tab.c"
    break;

  case 180: /* def_elem: def_name opt_equals def_value  */
#line 780 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[-2].str), (yyvsp[0].node)); }
#line 4280 "src/backend/parser/generated/gram.tab.c"
    break;

  case 181: /* def_elem: def_name  */
#line 782 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, (yyvsp[0].str), NULL); }
#line 4286 "src/backend/parser/generated/gram.tab.c"
    break;

  case 183: /* def_name: ANALYZE  */
#line 787 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "analyze"; }
#line 4292 "src/backend/parser/generated/gram.tab.c"
    break;

  case 184: /* def_name: ANALYSE  */
#line 788 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "analyze"; }
#line 4298 "src/backend/parser/generated/gram.tab.c"
    break;

  case 185: /* def_name: FULL  */
#line 789 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "full"; }
#line 4304 "src/backend/parser/generated/gram.tab.c"
    break;

  case 188: /* def_value: SCONST  */
#line 798 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4310 "src/backend/parser/generated/gram.tab.c"
    break;

  case 189: /* def_value: signed_iconst  */
#line 799 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 4316 "src/backend/parser/generated/gram.tab.c"
    break;

  case 190: /* def_value: ColId  */
#line 800 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4322 "src/backend/parser/generated/gram.tab.c"
    break;

  case 191: /* def_value: TRUE_P  */
#line 801 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4328 "src/backend/parser/generated/gram.tab.c"
    break;

  case 192: /* def_value: FALSE_P  */
#line 802 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 4334 "src/backend/parser/generated/gram.tab.c"
    break;

  case 193: /* def_value: ON  */
#line 803 "src/backend/parser/gram.y"
                                                                        { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4340 "src/backend/parser/generated/gram.tab.c"
    break;

  case 194: /* signed_iconst: ICONST  */
#line 807 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4346 "src/backend/parser/generated/gram.tab.c"
    break;

  case 195: /* signed_iconst: '+' ICONST  */
#line 808 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4352 "src/backend/parser/generated/gram.tab.c"
    break;

  case 196: /* signed_iconst: '-' ICONST  */
#line 809 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = -(yyvsp[0].ival); }
#line 4358 "src/backend/parser/generated/gram.tab.c"
    break;

  case 197: /* transaction_stmt: BEGIN_P opt_work opt_transaction_modes  */
#line 818 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_BEGIN, (yyvsp[0].str)); }
#line 4364 "src/backend/parser/generated/gram.tab.c"
    break;

  case 198: /* transaction_stmt: START TRANSACTION opt_transaction_modes  */
#line 820 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_BEGIN, (yyvsp[0].str)); }
#line 4370 "src/backend/parser/generated/gram.tab.c"
    break;

  case 199: /* transaction_stmt: COMMIT opt_work  */
#line 822 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
#line 4376 "src/backend/parser/generated/gram.tab.c"
    break;

  case 200: /* transaction_stmt: END opt_work  */
#line 824 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
#line 4382 "src/backend/parser/generated/gram.tab.c"
    break;

  case 201: /* transaction_stmt: ROLLBACK opt_work  */
#line 826 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_transaction(CTX, SP_TXN_ROLLBACK, NULL); }
#line 4388 "src/backend/parser/generated/gram.tab.c"
    break;

  case 205: /* opt_transaction_modes: transaction_mode_list  */
#line 836 "src/backend/parser/gram.y"
                                                { (yyval.str) = (yyvsp[0].str); }
#line 4394 "src/backend/parser/generated/gram.tab.c"
    break;

  case 206: /* opt_transaction_modes: %empty  */
#line 837 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4400 "src/backend/parser/generated/gram.tab.c"
    break;

  case 207: /* transaction_mode_list: transaction_mode  */
#line 841 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4406 "src/backend/parser/generated/gram.tab.c"
    break;

  case 208: /* transaction_mode_list: transaction_mode_list ',' transaction_mode  */
#line 843 "src/backend/parser/gram.y"
                                { (yyval.str) = (yyvsp[-2].str) ? (yyvsp[-2].str) : (yyvsp[0].str); }
#line 4412 "src/backend/parser/generated/gram.tab.c"
    break;

  case 209: /* transaction_mode: ISOLATION LEVEL iso_level  */
#line 847 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4418 "src/backend/parser/generated/gram.tab.c"
    break;

  case 210: /* transaction_mode: READ ONLY  */
#line 848 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4424 "src/backend/parser/generated/gram.tab.c"
    break;

  case 211: /* transaction_mode: READ WRITE  */
#line 849 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4430 "src/backend/parser/generated/gram.tab.c"
    break;

  case 212: /* transaction_mode: DEFERRABLE  */
#line 850 "src/backend/parser/gram.y"
                                                                                { (yyval.str) = NULL; }
#line 4436 "src/backend/parser/generated/gram.tab.c"
    break;

  case 213: /* transaction_mode: NOT DEFERRABLE  */
#line 851 "src/backend/parser/gram.y"
                                                                        { (yyval.str) = NULL; }
#line 4442 "src/backend/parser/generated/gram.tab.c"
    break;

  case 214: /* iso_level: READ COMMITTED  */
#line 855 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "read committed"; }
#line 4448 "src/backend/parser/generated/gram.tab.c"
    break;

  case 215: /* iso_level: READ UNCOMMITTED  */
#line 856 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "read uncommitted"; }
#line 4454 "src/backend/parser/generated/gram.tab.c"
    break;

  case 216: /* iso_level: REPEATABLE READ  */
#line 857 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "repeatable read"; }
#line 4460 "src/backend/parser/generated/gram.tab.c"
    break;

  case 217: /* iso_level: SERIALIZABLE  */
#line 858 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "serializable"; }
#line 4466 "src/backend/parser/generated/gram.tab.c"
    break;

  case 218: /* copy_stmt: COPY relation_expr opt_col_list FROM copy_source opt_copy_options  */
#line 864 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_copy(CTX, (yyvsp[-4].node), (yyvsp[-3].strlist), 1, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4472 "src/backend/parser/generated/gram.tab.c"
    break;

  case 219: /* copy_stmt: COPY relation_expr opt_col_list TO copy_dest opt_copy_options  */
#line 867 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_copy(CTX, (yyvsp[-4].node), (yyvsp[-3].strlist), 0, (yyvsp[-1].str), (yyvsp[0].list)); }
#line 4478 "src/backend/parser/generated/gram.tab.c"
    break;

  case 220: /* opt_col_list: '(' column_list ')'  */
#line 871 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = (yyvsp[-1].strlist); }
#line 4484 "src/backend/parser/generated/gram.tab.c"
    break;

  case 221: /* opt_col_list: %empty  */
#line 872 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = NULL; }
#line 4490 "src/backend/parser/generated/gram.tab.c"
    break;

  case 222: /* copy_source: STDIN  */
#line 876 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4496 "src/backend/parser/generated/gram.tab.c"
    break;

  case 223: /* copy_source: SCONST  */
#line 877 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4502 "src/backend/parser/generated/gram.tab.c"
    break;

  case 224: /* copy_dest: STDOUT  */
#line 881 "src/backend/parser/gram.y"
                                                                { (yyval.str) = NULL; }
#line 4508 "src/backend/parser/generated/gram.tab.c"
    break;

  case 225: /* copy_dest: SCONST  */
#line 882 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4514 "src/backend/parser/generated/gram.tab.c"
    break;

  case 226: /* opt_copy_options: WITH '(' def_list ')'  */
#line 886 "src/backend/parser/gram.y"
                                                                { (yyval.list) = (yyvsp[-1].list); }
#line 4520 "src/backend/parser/generated/gram.tab.c"
    break;

  case 227: /* opt_copy_options: copy_opt_list_legacy  */
#line 887 "src/backend/parser/gram.y"
                                                                { (yyval.list) = (yyvsp[0].list); }
#line 4526 "src/backend/parser/generated/gram.tab.c"
    break;

  case 228: /* opt_copy_options: %empty  */
#line 888 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = NULL; }
#line 4532 "src/backend/parser/generated/gram.tab.c"
    break;

  case 229: /* copy_opt_list_legacy: copy_opt_legacy  */
#line 893 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4538 "src/backend/parser/generated/gram.tab.c"
    break;

  case 230: /* copy_opt_list_legacy: copy_opt_list_legacy copy_opt_legacy  */
#line 895 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-1].list), (yyvsp[0].node)); }
#line 4544 "src/backend/parser/generated/gram.tab.c"
    break;

  case 231: /* copy_opt_legacy: FREEZE  */
#line 899 "src/backend/parser/gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "freeze",
								sp_bool_const(CTX, 1)); }
#line 4551 "src/backend/parser/generated/gram.tab.c"
    break;

  case 232: /* copy_opt_legacy: CSV  */
#line 901 "src/backend/parser/gram.y"
                                                { (yyval.node) = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "csv")); }
#line 4558 "src/backend/parser/generated/gram.tab.c"
    break;

  case 233: /* copy_opt_legacy: BINARY  */
#line 903 "src/backend/parser/gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "binary")); }
#line 4565 "src/backend/parser/generated/gram.tab.c"
    break;

  case 234: /* copy_opt_legacy: HEADER  */
#line 905 "src/backend/parser/gram.y"
                                        { (yyval.node) = sp_def_elem(CTX, "header",
								sp_bool_const(CTX, 1)); }
#line 4572 "src/backend/parser/generated/gram.tab.c"
    break;

  case 235: /* copy_opt_legacy: DELIMITER SCONST  */
#line 908 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "delimiter",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4579 "src/backend/parser/generated/gram.tab.c"
    break;

  case 236: /* copy_opt_legacy: QUOTE SCONST  */
#line 911 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "quote",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4586 "src/backend/parser/generated/gram.tab.c"
    break;

  case 237: /* copy_opt_legacy: ESCAPE SCONST  */
#line 914 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "escape",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4593 "src/backend/parser/generated/gram.tab.c"
    break;

  case 238: /* copy_opt_legacy: NULL_P SCONST  */
#line 917 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "null",
								   sp_string_const(CTX, (yyvsp[0].str))); }
#line 4600 "src/backend/parser/generated/gram.tab.c"
    break;

  case 239: /* copy_opt_legacy: FORCE QUOTE column_list  */
#line 920 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_def_elem(CTX, "force_quote", NULL); }
#line 4606 "src/backend/parser/generated/gram.tab.c"
    break;

  case 240: /* vacuum_stmt: VACUUM '(' def_list ')' opt_qualified_name_list  */
#line 925 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum_opts(CTX, (yyvsp[-2].list), (yyvsp[0].list)); }
#line 4612 "src/backend/parser/generated/gram.tab.c"
    break;

  case 241: /* vacuum_stmt: VACUUM opt_analyze_kw opt_qualified_name_list  */
#line 927 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 1, (yyvsp[-1].ival), (yyvsp[0].list)); }
#line 4618 "src/backend/parser/generated/gram.tab.c"
    break;

  case 242: /* vacuum_stmt: ANALYZE opt_qualified_name_list  */
#line 929 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 0, 1, (yyvsp[0].list)); }
#line 4624 "src/backend/parser/generated/gram.tab.c"
    break;

  case 243: /* vacuum_stmt: ANALYSE opt_qualified_name_list  */
#line 931 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_vacuum(CTX, 0, 1, (yyvsp[0].list)); }
#line 4630 "src/backend/parser/generated/gram.tab.c"
    break;

  case 244: /* opt_analyze_kw: ANALYZE  */
#line 935 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 4636 "src/backend/parser/generated/gram.tab.c"
    break;

  case 245: /* opt_analyze_kw: ANALYSE  */
#line 936 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 1; }
#line 4642 "src/backend/parser/generated/gram.tab.c"
    break;

  case 246: /* opt_analyze_kw: VERBOSE opt_analyze_kw  */
#line 937 "src/backend/parser/gram.y"
                                                { (yyval.ival) = (yyvsp[0].ival); }
#line 4648 "src/backend/parser/generated/gram.tab.c"
    break;

  case 247: /* opt_analyze_kw: FULL opt_analyze_kw  */
#line 938 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = (yyvsp[0].ival); }
#line 4654 "src/backend/parser/generated/gram.tab.c"
    break;

  case 248: /* opt_analyze_kw: %empty  */
#line 939 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 4660 "src/backend/parser/generated/gram.tab.c"
    break;

  case 250: /* opt_qualified_name_list: %empty  */
#line 944 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 4666 "src/backend/parser/generated/gram.tab.c"
    break;

  case 251: /* truncate_stmt: TRUNCATE opt_table_kw qualified_name_list opt_restart_identity opt_cascade_restrict  */
#line 950 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_truncate(CTX, (yyvsp[-2].list), (yyvsp[-1].ival), 0); }
#line 4672 "src/backend/parser/generated/gram.tab.c"
    break;

  case 255: /* opt_restart_identity: RESTART IDENTITY  */
#line 960 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 1; }
#line 4678 "src/backend/parser/generated/gram.tab.c"
    break;

  case 256: /* opt_restart_identity: CONTINUE IDENTITY  */
#line 961 "src/backend/parser/gram.y"
                                                { (yyval.ival) = 0; }
#line 4684 "src/backend/parser/generated/gram.tab.c"
    break;

  case 257: /* opt_restart_identity: %empty  */
#line 962 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 4690 "src/backend/parser/generated/gram.tab.c"
    break;

  case 258: /* variable_stmt: SET var_name opt_set_to var_value_list  */
#line 967 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4696 "src/backend/parser/generated/gram.tab.c"
    break;

  case 259: /* variable_stmt: SET LOCAL var_name opt_set_to var_value_list  */
#line 969 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET_LOCAL, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4702 "src/backend/parser/generated/gram.tab.c"
    break;

  case 260: /* variable_stmt: SET SESSION var_name opt_set_to var_value_list  */
#line 971 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, (yyvsp[-2].str), (yyvsp[0].list)); }
#line 4708 "src/backend/parser/generated/gram.tab.c"
    break;

  case 261: /* variable_stmt: SET TIME ZONE var_value  */
#line 973 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_SET, "timezone",
									   L1((yyvsp[0].node))); }
#line 4715 "src/backend/parser/generated/gram.tab.c"
    break;

  case 262: /* variable_stmt: RESET var_name  */
#line 976 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET, (yyvsp[0].str), NULL); }
#line 4721 "src/backend/parser/generated/gram.tab.c"
    break;

  case 263: /* variable_stmt: RESET ALL  */
#line 978 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL, NULL, NULL); }
#line 4727 "src/backend/parser/generated/gram.tab.c"
    break;

  case 264: /* variable_stmt: SHOW var_name  */
#line 980 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_show(CTX, (yyvsp[0].str)); }
#line 4733 "src/backend/parser/generated/gram.tab.c"
    break;

  case 265: /* variable_stmt: SHOW ALL  */
#line 982 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_show(CTX, "all"); }
#line 4739 "src/backend/parser/generated/gram.tab.c"
    break;

  case 266: /* variable_stmt: DISCARD ALL  */
#line 984 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard", NULL); }
#line 4746 "src/backend/parser/generated/gram.tab.c"
    break;

  case 267: /* variable_stmt: DISCARD PLANS  */
#line 987 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_plans", NULL); }
#line 4753 "src/backend/parser/generated/gram.tab.c"
    break;

  case 268: /* variable_stmt: DISCARD SEQUENCES  */
#line 990 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_sequences", NULL); }
#line 4760 "src/backend/parser/generated/gram.tab.c"
    break;

  case 269: /* variable_stmt: DISCARD TEMP  */
#line 993 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_temp", NULL); }
#line 4767 "src/backend/parser/generated/gram.tab.c"
    break;

  case 273: /* var_name: ColId  */
#line 1004 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 4773 "src/backend/parser/generated/gram.tab.c"
    break;

  case 274: /* var_name: ColId '.' ColId  */
#line 1006 "src/backend/parser/gram.y"
                                {
					/* custom variable class: keep "class.name" */
					char *buf = sp_arena_strdup(CTX, (yyvsp[-2].str),
												strlen((yyvsp[-2].str)) + strlen((yyvsp[0].str)) + 1);
					strcpy(buf, (yyvsp[-2].str));
					strcat(buf, ".");
					strcat(buf, (yyvsp[0].str));
					(yyval.str) = buf;
				}
#line 4787 "src/backend/parser/generated/gram.tab.c"
    break;

  case 275: /* var_value_list: var_value  */
#line 1018 "src/backend/parser/gram.y"
                                                                                { (yyval.list) = L1((yyvsp[0].node)); }
#line 4793 "src/backend/parser/generated/gram.tab.c"
    break;

  case 276: /* var_value_list: var_value_list ',' var_value  */
#line 1019 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4799 "src/backend/parser/generated/gram.tab.c"
    break;

  case 277: /* var_value: SCONST  */
#line 1023 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4805 "src/backend/parser/generated/gram.tab.c"
    break;

  case 278: /* var_value: signed_iconst  */
#line 1024 "src/backend/parser/gram.y"
                                                        { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 4811 "src/backend/parser/generated/gram.tab.c"
    break;

  case 279: /* var_value: FCONST  */
#line 1025 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_float_const(CTX, (yyvsp[0].str)); }
#line 4817 "src/backend/parser/generated/gram.tab.c"
    break;

  case 280: /* var_value: ColId  */
#line 1026 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 4823 "src/backend/parser/generated/gram.tab.c"
    break;

  case 281: /* var_value: TRUE_P  */
#line 1027 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 4829 "src/backend/parser/generated/gram.tab.c"
    break;

  case 282: /* var_value: FALSE_P  */
#line 1028 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 4835 "src/backend/parser/generated/gram.tab.c"
    break;

  case 283: /* var_value: DEFAULT  */
#line 1029 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_null_const(CTX); }
#line 4841 "src/backend/parser/generated/gram.tab.c"
    break;

  case 284: /* explain_stmt: EXPLAIN opt_explain_options stmt  */
#line 1034 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_explain(CTX, (yyvsp[0].node), (yyvsp[-1].list)); }
#line 4847 "src/backend/parser/generated/gram.tab.c"
    break;

  case 285: /* opt_explain_options: '(' def_list ')'  */
#line 1038 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[-1].list); }
#line 4853 "src/backend/parser/generated/gram.tab.c"
    break;

  case 286: /* opt_explain_options: ANALYZE  */
#line 1039 "src/backend/parser/gram.y"
                                                                { (yyval.list) = L1(sp_def_elem(CTX, "analyze",
										sp_bool_const(CTX, 1))); }
#line 4860 "src/backend/parser/generated/gram.tab.c"
    break;

  case 287: /* opt_explain_options: VERBOSE  */
#line 1041 "src/backend/parser/gram.y"
                                                                { (yyval.list) = L1(sp_def_elem(CTX, "verbose",
										sp_bool_const(CTX, 1))); }
#line 4867 "src/backend/parser/generated/gram.tab.c"
    break;

  case 288: /* opt_explain_options: %empty  */
#line 1043 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 4873 "src/backend/parser/generated/gram.tab.c"
    break;

  case 289: /* expr_list: a_expr  */
#line 1051 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 4879 "src/backend/parser/generated/gram.tab.c"
    break;

  case 290: /* expr_list: expr_list ',' a_expr  */
#line 1052 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 4885 "src/backend/parser/generated/gram.tab.c"
    break;

  case 292: /* a_expr: a_expr OR a_expr  */
#line 1058 "src/backend/parser/gram.y"
                                { (yyval.node) = BOOLOP(SP_BOOL_OR, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4891 "src/backend/parser/generated/gram.tab.c"
    break;

  case 293: /* a_expr: a_expr AND a_expr  */
#line 1060 "src/backend/parser/gram.y"
                                { (yyval.node) = BOOLOP(SP_BOOL_AND, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4897 "src/backend/parser/generated/gram.tab.c"
    break;

  case 294: /* a_expr: NOT a_expr  */
#line 1062 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_bool_expr(CTX, SP_BOOL_NOT, L1((yyvsp[0].node))); }
#line 4903 "src/backend/parser/generated/gram.tab.c"
    break;

  case 295: /* a_expr: a_expr IS NULL_P  */
#line 1064 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-2].node), 0); }
#line 4909 "src/backend/parser/generated/gram.tab.c"
    break;

  case 296: /* a_expr: a_expr IS NOT NULL_P  */
#line 1066 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-3].node), 1); }
#line 4915 "src/backend/parser/generated/gram.tab.c"
    break;

  case 297: /* a_expr: a_expr ISNULL  */
#line 1068 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-1].node), 0); }
#line 4921 "src/backend/parser/generated/gram.tab.c"
    break;

  case 298: /* a_expr: a_expr NOTNULL  */
#line 1070 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_null_test(CTX, (yyvsp[-1].node), 1); }
#line 4927 "src/backend/parser/generated/gram.tab.c"
    break;

  case 299: /* a_expr: a_expr IS TRUE_P  */
#line 1072 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_TRUE); }
#line 4933 "src/backend/parser/generated/gram.tab.c"
    break;

  case 300: /* a_expr: a_expr IS NOT TRUE_P  */
#line 1074 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_TRUE); }
#line 4939 "src/backend/parser/generated/gram.tab.c"
    break;

  case 301: /* a_expr: a_expr IS FALSE_P  */
#line 1076 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_FALSE); }
#line 4945 "src/backend/parser/generated/gram.tab.c"
    break;

  case 302: /* a_expr: a_expr IS NOT FALSE_P  */
#line 1078 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_FALSE); }
#line 4951 "src/backend/parser/generated/gram.tab.c"
    break;

  case 303: /* a_expr: a_expr IS UNKNOWN  */
#line 1080 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-2].node), SP_IS_UNKNOWN); }
#line 4957 "src/backend/parser/generated/gram.tab.c"
    break;

  case 304: /* a_expr: a_expr IS NOT UNKNOWN  */
#line 1082 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_boolean_test(CTX, (yyvsp[-3].node), SP_IS_NOT_UNKNOWN); }
#line 4963 "src/backend/parser/generated/gram.tab.c"
    break;

  case 305: /* a_expr: a_expr '=' a_expr  */
#line 1083 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4969 "src/backend/parser/generated/gram.tab.c"
    break;

  case 306: /* a_expr: a_expr NOT_EQUALS a_expr  */
#line 1084 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<>", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4975 "src/backend/parser/generated/gram.tab.c"
    break;

  case 307: /* a_expr: a_expr '<' a_expr  */
#line 1085 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4981 "src/backend/parser/generated/gram.tab.c"
    break;

  case 308: /* a_expr: a_expr '>' a_expr  */
#line 1086 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4987 "src/backend/parser/generated/gram.tab.c"
    break;

  case 309: /* a_expr: a_expr LESS_EQUALS a_expr  */
#line 1087 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4993 "src/backend/parser/generated/gram.tab.c"
    break;

  case 310: /* a_expr: a_expr GREATER_EQUALS a_expr  */
#line 1088 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 4999 "src/backend/parser/generated/gram.tab.c"
    break;

  case 311: /* a_expr: a_expr BETWEEN b_expr AND b_expr  */
#line 1090 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_BETWEEN, NULL, (yyvsp[-4].node),
								 sp_values_row(CTX, L2((yyvsp[-2].node), (yyvsp[0].node)))); }
#line 5006 "src/backend/parser/generated/gram.tab.c"
    break;

  case 312: /* a_expr: a_expr NOT BETWEEN b_expr AND b_expr  */
#line 1093 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_BETWEEN, NULL, (yyvsp[-5].node),
								 sp_values_row(CTX, L2((yyvsp[-2].node), (yyvsp[0].node)))); }
#line 5013 "src/backend/parser/generated/gram.tab.c"
    break;

  case 313: /* a_expr: a_expr IN_P '(' expr_list ')'  */
#line 1096 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_IN, NULL, (yyvsp[-4].node),
								 sp_values_row(CTX, (yyvsp[-1].list))); }
#line 5020 "src/backend/parser/generated/gram.tab.c"
    break;

  case 314: /* a_expr: a_expr NOT IN_P '(' expr_list ')'  */
#line 1099 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, (yyvsp[-5].node),
								 sp_values_row(CTX, (yyvsp[-1].list))); }
#line 5027 "src/backend/parser/generated/gram.tab.c"
    break;

  case 315: /* a_expr: a_expr IN_P '(' select_stmt ')'  */
#line 1102 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_IN, NULL, (yyvsp[-4].node),
						sp_sublink(CTX, SP_SUBLINK_ANY, (yyvsp[-4].node), (yyvsp[-1].node))); }
#line 5034 "src/backend/parser/generated/gram.tab.c"
    break;

  case 316: /* a_expr: a_expr NOT IN_P '(' select_stmt ')'  */
#line 1105 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, (yyvsp[-5].node),
						sp_sublink(CTX, SP_SUBLINK_ALL, (yyvsp[-5].node), (yyvsp[-1].node))); }
#line 5041 "src/backend/parser/generated/gram.tab.c"
    break;

  case 317: /* a_expr: a_expr LIKE a_expr  */
#line 1108 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_LIKE, NULL, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5047 "src/backend/parser/generated/gram.tab.c"
    break;

  case 318: /* a_expr: a_expr NOT LIKE a_expr  */
#line 1110 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_LIKE, NULL, (yyvsp[-3].node), (yyvsp[0].node)); }
#line 5053 "src/backend/parser/generated/gram.tab.c"
    break;

  case 319: /* a_expr: a_expr ILIKE a_expr  */
#line 1112 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_ILIKE, NULL, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5059 "src/backend/parser/generated/gram.tab.c"
    break;

  case 320: /* a_expr: a_expr NOT ILIKE a_expr  */
#line 1114 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NOT_ILIKE, NULL, (yyvsp[-3].node), (yyvsp[0].node)); }
#line 5065 "src/backend/parser/generated/gram.tab.c"
    break;

  case 321: /* a_expr: a_expr qual_Op a_expr  */
#line 1116 "src/backend/parser/gram.y"
                                { (yyval.node) = OPEXPR((yyvsp[-1].str), (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5071 "src/backend/parser/generated/gram.tab.c"
    break;

  case 322: /* a_expr: a_expr '+' a_expr  */
#line 1117 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("+", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5077 "src/backend/parser/generated/gram.tab.c"
    break;

  case 323: /* a_expr: a_expr '-' a_expr  */
#line 1118 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("-", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5083 "src/backend/parser/generated/gram.tab.c"
    break;

  case 324: /* a_expr: a_expr '*' a_expr  */
#line 1119 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("*", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5089 "src/backend/parser/generated/gram.tab.c"
    break;

  case 325: /* a_expr: a_expr '/' a_expr  */
#line 1120 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("/", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5095 "src/backend/parser/generated/gram.tab.c"
    break;

  case 326: /* a_expr: a_expr '%' a_expr  */
#line 1121 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("%", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5101 "src/backend/parser/generated/gram.tab.c"
    break;

  case 327: /* a_expr: a_expr '^' a_expr  */
#line 1122 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("^", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5107 "src/backend/parser/generated/gram.tab.c"
    break;

  case 328: /* a_expr: '-' a_expr  */
#line 1124 "src/backend/parser/gram.y"
                                {
					if ((yyvsp[0].node) && 0) { /* folded in analysis */ }
					(yyval.node) = OPEXPR("-", NULL, (yyvsp[0].node));
				}
#line 5116 "src/backend/parser/generated/gram.tab.c"
    break;

  case 329: /* a_expr: '+' a_expr  */
#line 1128 "src/backend/parser/gram.y"
                                                { (yyval.node) = (yyvsp[0].node); }
#line 5122 "src/backend/parser/generated/gram.tab.c"
    break;

  case 330: /* a_expr: a_expr TYPECAST typename  */
#line 1130 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5128 "src/backend/parser/generated/gram.tab.c"
    break;

  case 331: /* a_expr: a_expr COLLATE qual_ColId  */
#line 1132 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_collate_clause(CTX, (yyvsp[-2].node), (yyvsp[0].strlist)); }
#line 5134 "src/backend/parser/generated/gram.tab.c"
    break;

  case 332: /* qual_ColId: ColId  */
#line 1140 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5140 "src/backend/parser/generated/gram.tab.c"
    break;

  case 333: /* qual_ColId: ColId '.' ColId  */
#line 1141 "src/backend/parser/gram.y"
                                                { (yyval.strlist) = S2((yyvsp[-2].str), (yyvsp[0].str)); }
#line 5146 "src/backend/parser/generated/gram.tab.c"
    break;

  case 334: /* qual_ColId: DEFAULT  */
#line 1142 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = S1("default"); }
#line 5152 "src/backend/parser/generated/gram.tab.c"
    break;

  case 335: /* qual_ColId: ColId '.' DEFAULT  */
#line 1143 "src/backend/parser/gram.y"
                                                { (yyval.strlist) = S2((yyvsp[-2].str), "default"); }
#line 5158 "src/backend/parser/generated/gram.tab.c"
    break;

  case 337: /* b_expr: b_expr '=' b_expr  */
#line 1149 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5164 "src/backend/parser/generated/gram.tab.c"
    break;

  case 338: /* b_expr: b_expr NOT_EQUALS b_expr  */
#line 1150 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<>", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5170 "src/backend/parser/generated/gram.tab.c"
    break;

  case 339: /* b_expr: b_expr '<' b_expr  */
#line 1151 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5176 "src/backend/parser/generated/gram.tab.c"
    break;

  case 340: /* b_expr: b_expr '>' b_expr  */
#line 1152 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5182 "src/backend/parser/generated/gram.tab.c"
    break;

  case 341: /* b_expr: b_expr LESS_EQUALS b_expr  */
#line 1153 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("<=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5188 "src/backend/parser/generated/gram.tab.c"
    break;

  case 342: /* b_expr: b_expr GREATER_EQUALS b_expr  */
#line 1154 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR(">=", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5194 "src/backend/parser/generated/gram.tab.c"
    break;

  case 343: /* b_expr: b_expr qual_Op b_expr  */
#line 1155 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR((yyvsp[-1].str), (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5200 "src/backend/parser/generated/gram.tab.c"
    break;

  case 344: /* b_expr: b_expr '+' b_expr  */
#line 1156 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("+", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5206 "src/backend/parser/generated/gram.tab.c"
    break;

  case 345: /* b_expr: b_expr '-' b_expr  */
#line 1157 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("-", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5212 "src/backend/parser/generated/gram.tab.c"
    break;

  case 346: /* b_expr: b_expr '*' b_expr  */
#line 1158 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("*", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5218 "src/backend/parser/generated/gram.tab.c"
    break;

  case 347: /* b_expr: b_expr '/' b_expr  */
#line 1159 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("/", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5224 "src/backend/parser/generated/gram.tab.c"
    break;

  case 348: /* b_expr: b_expr '%' b_expr  */
#line 1160 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("%", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5230 "src/backend/parser/generated/gram.tab.c"
    break;

  case 349: /* b_expr: b_expr '^' b_expr  */
#line 1161 "src/backend/parser/gram.y"
                                                        { (yyval.node) = OPEXPR("^", (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5236 "src/backend/parser/generated/gram.tab.c"
    break;

  case 350: /* b_expr: '-' b_expr  */
#line 1162 "src/backend/parser/gram.y"
                                                { (yyval.node) = OPEXPR("-", NULL, (yyvsp[0].node)); }
#line 5242 "src/backend/parser/generated/gram.tab.c"
    break;

  case 351: /* b_expr: '+' b_expr  */
#line 1163 "src/backend/parser/gram.y"
                                                { (yyval.node) = (yyvsp[0].node); }
#line 5248 "src/backend/parser/generated/gram.tab.c"
    break;

  case 352: /* b_expr: b_expr TYPECAST typename  */
#line 1165 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-2].node), (yyvsp[0].node)); }
#line 5254 "src/backend/parser/generated/gram.tab.c"
    break;

  case 353: /* b_expr: b_expr COLLATE qual_ColId  */
#line 1167 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_collate_clause(CTX, (yyvsp[-2].node), (yyvsp[0].strlist)); }
#line 5260 "src/backend/parser/generated/gram.tab.c"
    break;

  case 354: /* qual_Op: Op  */
#line 1177 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 5266 "src/backend/parser/generated/gram.tab.c"
    break;

  case 355: /* qual_Op: OPERATOR '(' operator_name ')'  */
#line 1178 "src/backend/parser/gram.y"
                                                        { (yyval.str) = (yyvsp[-1].str); }
#line 5272 "src/backend/parser/generated/gram.tab.c"
    break;

  case 356: /* qual_Op: OPERATOR '(' ColId '.' operator_name ')'  */
#line 1179 "src/backend/parser/gram.y"
                                                                 { (yyval.str) = (yyvsp[-1].str); }
#line 5278 "src/backend/parser/generated/gram.tab.c"
    break;

  case 357: /* operator_name: Op  */
#line 1183 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 5284 "src/backend/parser/generated/gram.tab.c"
    break;

  case 358: /* operator_name: '='  */
#line 1184 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "="; }
#line 5290 "src/backend/parser/generated/gram.tab.c"
    break;

  case 359: /* operator_name: '<'  */
#line 1185 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "<"; }
#line 5296 "src/backend/parser/generated/gram.tab.c"
    break;

  case 360: /* operator_name: '>'  */
#line 1186 "src/backend/parser/gram.y"
                                                                { (yyval.str) = ">"; }
#line 5302 "src/backend/parser/generated/gram.tab.c"
    break;

  case 361: /* operator_name: LESS_EQUALS  */
#line 1187 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "<="; }
#line 5308 "src/backend/parser/generated/gram.tab.c"
    break;

  case 362: /* operator_name: GREATER_EQUALS  */
#line 1188 "src/backend/parser/gram.y"
                                                        { (yyval.str) = ">="; }
#line 5314 "src/backend/parser/generated/gram.tab.c"
    break;

  case 363: /* operator_name: NOT_EQUALS  */
#line 1189 "src/backend/parser/gram.y"
                                                        { (yyval.str) = "<>"; }
#line 5320 "src/backend/parser/generated/gram.tab.c"
    break;

  case 364: /* operator_name: '+'  */
#line 1190 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "+"; }
#line 5326 "src/backend/parser/generated/gram.tab.c"
    break;

  case 365: /* operator_name: '-'  */
#line 1191 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "-"; }
#line 5332 "src/backend/parser/generated/gram.tab.c"
    break;

  case 366: /* operator_name: '*'  */
#line 1192 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "*"; }
#line 5338 "src/backend/parser/generated/gram.tab.c"
    break;

  case 367: /* operator_name: '/'  */
#line 1193 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "/"; }
#line 5344 "src/backend/parser/generated/gram.tab.c"
    break;

  case 368: /* operator_name: '%'  */
#line 1194 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "%"; }
#line 5350 "src/backend/parser/generated/gram.tab.c"
    break;

  case 369: /* operator_name: '^'  */
#line 1195 "src/backend/parser/gram.y"
                                                                { (yyval.str) = "^"; }
#line 5356 "src/backend/parser/generated/gram.tab.c"
    break;

  case 370: /* primary_expr: primary_expr '[' a_expr ']'  */
#line 1200 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, S1("__subscript"), L2((yyvsp[-3].node), (yyvsp[-1].node)), 0, 0); }
#line 5362 "src/backend/parser/generated/gram.tab.c"
    break;

  case 372: /* primary_expr: ICONST  */
#line 1202 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_int_const(CTX, (yyvsp[0].ival)); }
#line 5368 "src/backend/parser/generated/gram.tab.c"
    break;

  case 373: /* primary_expr: FCONST  */
#line 1203 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_float_const(CTX, (yyvsp[0].str)); }
#line 5374 "src/backend/parser/generated/gram.tab.c"
    break;

  case 374: /* primary_expr: SCONST  */
#line 1204 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_string_const(CTX, (yyvsp[0].str)); }
#line 5380 "src/backend/parser/generated/gram.tab.c"
    break;

  case 375: /* primary_expr: TRUE_P  */
#line 1205 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 1); }
#line 5386 "src/backend/parser/generated/gram.tab.c"
    break;

  case 376: /* primary_expr: FALSE_P  */
#line 1206 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_bool_const(CTX, 0); }
#line 5392 "src/backend/parser/generated/gram.tab.c"
    break;

  case 377: /* primary_expr: NULL_P  */
#line 1207 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_null_const(CTX); }
#line 5398 "src/backend/parser/generated/gram.tab.c"
    break;

  case 378: /* primary_expr: PARAM  */
#line 1208 "src/backend/parser/gram.y"
                                                                { (yyval.node) = sp_param_ref(CTX, (int) (yyvsp[0].ival)); }
#line 5404 "src/backend/parser/generated/gram.tab.c"
    break;

  case 380: /* primary_expr: '(' a_expr ')'  */
#line 1210 "src/backend/parser/gram.y"
                                                        { (yyval.node) = (yyvsp[-1].node); }
#line 5410 "src/backend/parser/generated/gram.tab.c"
    break;

  case 381: /* primary_expr: '(' select_stmt ')'  */
#line 1212 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sublink(CTX, SP_SUBLINK_SCALAR, NULL, (yyvsp[-1].node)); }
#line 5416 "src/backend/parser/generated/gram.tab.c"
    break;

  case 382: /* primary_expr: EXISTS '(' select_stmt ')'  */
#line 1214 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sublink(CTX, SP_SUBLINK_EXISTS, NULL, (yyvsp[-1].node)); }
#line 5422 "src/backend/parser/generated/gram.tab.c"
    break;

  case 384: /* primary_expr: CAST '(' a_expr AS typename ')'  */
#line 1217 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, (yyvsp[-3].node), (yyvsp[-1].node)); }
#line 5428 "src/backend/parser/generated/gram.tab.c"
    break;

  case 385: /* primary_expr: COALESCE '(' expr_list ')'  */
#line 1219 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_coalesce(CTX, (yyvsp[-1].list)); }
#line 5434 "src/backend/parser/generated/gram.tab.c"
    break;

  case 386: /* primary_expr: NULLIF '(' a_expr ',' a_expr ')'  */
#line 1221 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_a_expr(CTX, SP_AEXPR_NULLIF, NULL, (yyvsp[-3].node), (yyvsp[-1].node)); }
#line 5440 "src/backend/parser/generated/gram.tab.c"
    break;

  case 387: /* primary_expr: CURRENT_TIMESTAMP  */
#line 1223 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX,
						SP_SVF_CURRENT_TIMESTAMP); }
#line 5447 "src/backend/parser/generated/gram.tab.c"
    break;

  case 388: /* primary_expr: CURRENT_DATE  */
#line 1226 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_DATE); }
#line 5453 "src/backend/parser/generated/gram.tab.c"
    break;

  case 389: /* primary_expr: CURRENT_TIME  */
#line 1228 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_TIME); }
#line 5459 "src/backend/parser/generated/gram.tab.c"
    break;

  case 390: /* primary_expr: LOCALTIMESTAMP  */
#line 1230 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_LOCALTIMESTAMP); }
#line 5465 "src/backend/parser/generated/gram.tab.c"
    break;

  case 391: /* primary_expr: CURRENT_USER  */
#line 1232 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_CURRENT_USER); }
#line 5471 "src/backend/parser/generated/gram.tab.c"
    break;

  case 392: /* primary_expr: SESSION_USER  */
#line 1234 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_SESSION_USER); }
#line 5477 "src/backend/parser/generated/gram.tab.c"
    break;

  case 393: /* primary_expr: USER  */
#line 1236 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_sql_value_function(CTX, SP_SVF_USER); }
#line 5483 "src/backend/parser/generated/gram.tab.c"
    break;

  case 394: /* primary_expr: TIMESTAMP opt_typmods SCONST  */
#line 1238 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("timestamp"), (yyvsp[-1].list), 0)); }
#line 5490 "src/backend/parser/generated/gram.tab.c"
    break;

  case 395: /* primary_expr: DATE SCONST  */
#line 1241 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("date"), NULL, 0)); }
#line 5497 "src/backend/parser/generated/gram.tab.c"
    break;

  case 396: /* primary_expr: TIME opt_typmods SCONST  */
#line 1244 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_cast(CTX, sp_string_const(CTX, (yyvsp[0].str)),
						sp_type_name(CTX, S1("time"), (yyvsp[-1].list), 0)); }
#line 5504 "src/backend/parser/generated/gram.tab.c"
    break;

  case 397: /* columnref: ColId  */
#line 1250 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX, L1(sp_string(CTX, (yyvsp[0].str)))); }
#line 5510 "src/backend/parser/generated/gram.tab.c"
    break;

  case 398: /* columnref: ColId '.' ColId  */
#line 1252 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						L2(sp_string(CTX, (yyvsp[-2].str)), sp_string(CTX, (yyvsp[0].str)))); }
#line 5517 "src/backend/parser/generated/gram.tab.c"
    break;

  case 399: /* columnref: ColId '.' '*'  */
#line 1255 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						L2(sp_string(CTX, (yyvsp[-2].str)), sp_a_star(CTX))); }
#line 5524 "src/backend/parser/generated/gram.tab.c"
    break;

  case 400: /* columnref: ColId '.' ColId '.' ColId  */
#line 1258 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, (yyvsp[-4].str)),
								   sp_string(CTX, (yyvsp[-2].str))),
								sp_string(CTX, (yyvsp[0].str)))); }
#line 5533 "src/backend/parser/generated/gram.tab.c"
    break;

  case 401: /* columnref: ColId '.' ColId '.' '*'  */
#line 1263 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, (yyvsp[-4].str)),
								   sp_string(CTX, (yyvsp[-2].str))),
								sp_a_star(CTX))); }
#line 5542 "src/backend/parser/generated/gram.tab.c"
    break;

  case 402: /* func_expr: func_name '(' opt_func_args ')'  */
#line 1271 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-3].strlist), (yyvsp[-1].list), 0, 0); }
#line 5548 "src/backend/parser/generated/gram.tab.c"
    break;

  case 403: /* func_expr: func_name '(' select_stmt ')'  */
#line 1273 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-3].strlist),
					L1(sp_sublink(CTX, SP_SUBLINK_SCALAR, NULL, (yyvsp[-1].node))), 0, 0); }
#line 5555 "src/backend/parser/generated/gram.tab.c"
    break;

  case 404: /* func_expr: func_name '(' '*' ')'  */
#line 1276 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-3].strlist), NULL, 1, 0); }
#line 5561 "src/backend/parser/generated/gram.tab.c"
    break;

  case 405: /* func_expr: func_name '(' DISTINCT func_args ')'  */
#line 1278 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-4].strlist), (yyvsp[-1].list), 0, 1); }
#line 5567 "src/backend/parser/generated/gram.tab.c"
    break;

  case 406: /* func_expr: func_name '(' ALL func_args ')'  */
#line 1280 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_func_call(CTX, (yyvsp[-4].strlist), (yyvsp[-1].list), 0, 0); }
#line 5573 "src/backend/parser/generated/gram.tab.c"
    break;

  case 407: /* func_name: ColId  */
#line 1284 "src/backend/parser/gram.y"
                                                                { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5579 "src/backend/parser/generated/gram.tab.c"
    break;

  case 408: /* func_name: ColId '.' ColId  */
#line 1285 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = S2((yyvsp[-2].str), (yyvsp[0].str)); }
#line 5585 "src/backend/parser/generated/gram.tab.c"
    break;

  case 410: /* opt_func_args: %empty  */
#line 1290 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 5591 "src/backend/parser/generated/gram.tab.c"
    break;

  case 411: /* func_args: a_expr  */
#line 1294 "src/backend/parser/gram.y"
                                                                        { (yyval.list) = L1((yyvsp[0].node)); }
#line 5597 "src/backend/parser/generated/gram.tab.c"
    break;

  case 412: /* func_args: func_args ',' a_expr  */
#line 1295 "src/backend/parser/gram.y"
                                                        { (yyval.list) = LAPPEND((yyvsp[-2].list), (yyvsp[0].node)); }
#line 5603 "src/backend/parser/generated/gram.tab.c"
    break;

  case 413: /* case_expr: CASE a_expr case_when_list opt_case_else END  */
#line 1300 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_case_expr(CTX, (yyvsp[-3].node), (yyvsp[-2].list), (yyvsp[-1].node)); }
#line 5609 "src/backend/parser/generated/gram.tab.c"
    break;

  case 414: /* case_expr: CASE case_when_list opt_case_else END  */
#line 1302 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_case_expr(CTX, NULL, (yyvsp[-2].list), (yyvsp[-1].node)); }
#line 5615 "src/backend/parser/generated/gram.tab.c"
    break;

  case 415: /* case_when_list: WHEN a_expr THEN a_expr  */
#line 1307 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_case_when(CTX, (yyvsp[-2].node), (yyvsp[0].node))); }
#line 5621 "src/backend/parser/generated/gram.tab.c"
    break;

  case 416: /* case_when_list: case_when_list WHEN a_expr THEN a_expr  */
#line 1309 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-4].list), sp_case_when(CTX, (yyvsp[-2].node), (yyvsp[0].node))); }
#line 5627 "src/backend/parser/generated/gram.tab.c"
    break;

  case 417: /* opt_case_else: ELSE a_expr  */
#line 1313 "src/backend/parser/gram.y"
                                                                { (yyval.node) = (yyvsp[0].node); }
#line 5633 "src/backend/parser/generated/gram.tab.c"
    break;

  case 418: /* opt_case_else: %empty  */
#line 1314 "src/backend/parser/gram.y"
                                                                { (yyval.node) = NULL; }
#line 5639 "src/backend/parser/generated/gram.tab.c"
    break;

  case 420: /* typename: INT opt_array_bounds  */
#line 1324 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5645 "src/backend/parser/generated/gram.tab.c"
    break;

  case 421: /* typename: INTEGER opt_array_bounds  */
#line 1326 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5651 "src/backend/parser/generated/gram.tab.c"
    break;

  case 422: /* typename: SMALLINT opt_array_bounds  */
#line 1328 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int2"), NULL, (yyvsp[0].ival)); }
#line 5657 "src/backend/parser/generated/gram.tab.c"
    break;

  case 423: /* typename: BIGINT opt_array_bounds  */
#line 1330 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int8"), NULL, (yyvsp[0].ival)); }
#line 5663 "src/backend/parser/generated/gram.tab.c"
    break;

  case 424: /* typename: REAL opt_array_bounds  */
#line 1332 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float4"), NULL, (yyvsp[0].ival)); }
#line 5669 "src/backend/parser/generated/gram.tab.c"
    break;

  case 425: /* typename: DOUBLE PRECISION opt_array_bounds  */
#line 1334 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float8"), NULL, (yyvsp[0].ival)); }
#line 5675 "src/backend/parser/generated/gram.tab.c"
    break;

  case 426: /* typename: FLOAT opt_typmods opt_array_bounds  */
#line 1336 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("float8"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5681 "src/backend/parser/generated/gram.tab.c"
    break;

  case 427: /* typename: BOOLEAN opt_array_bounds  */
#line 1338 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bool"), NULL, (yyvsp[0].ival)); }
#line 5687 "src/backend/parser/generated/gram.tab.c"
    break;

  case 428: /* typename: CHAR opt_typmods opt_array_bounds  */
#line 1340 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bpchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5693 "src/backend/parser/generated/gram.tab.c"
    break;

  case 429: /* typename: CHARACTER opt_typmods opt_array_bounds  */
#line 1342 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bpchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5699 "src/backend/parser/generated/gram.tab.c"
    break;

  case 430: /* typename: CHARACTER VARYING opt_typmods opt_array_bounds  */
#line 1344 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("varchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5705 "src/backend/parser/generated/gram.tab.c"
    break;

  case 431: /* typename: VARCHAR opt_typmods opt_array_bounds  */
#line 1346 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("varchar"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5711 "src/backend/parser/generated/gram.tab.c"
    break;

  case 432: /* typename: TEXT opt_array_bounds  */
#line 1348 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("text"), NULL, (yyvsp[0].ival)); }
#line 5717 "src/backend/parser/generated/gram.tab.c"
    break;

  case 433: /* typename: TIMESTAMP opt_typmods opt_tz opt_array_bounds  */
#line 1350 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX,
						S1((yyvsp[-1].ival) ? "timestamptz" : "timestamp"), (yyvsp[-2].list), (yyvsp[0].ival)); }
#line 5724 "src/backend/parser/generated/gram.tab.c"
    break;

  case 434: /* typename: TIMESTAMPTZ opt_typmods opt_array_bounds  */
#line 1353 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("timestamptz"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5730 "src/backend/parser/generated/gram.tab.c"
    break;

  case 435: /* typename: DATE opt_array_bounds  */
#line 1355 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("date"), NULL, (yyvsp[0].ival)); }
#line 5736 "src/backend/parser/generated/gram.tab.c"
    break;

  case 436: /* typename: TIME opt_typmods opt_tz opt_array_bounds  */
#line 1357 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX,
						S1((yyvsp[-1].ival) ? "timetz" : "time"), (yyvsp[-2].list), (yyvsp[0].ival)); }
#line 5743 "src/backend/parser/generated/gram.tab.c"
    break;

  case 437: /* generic_typename: IDENT opt_typmods opt_array_bounds  */
#line 1363 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1((yyvsp[-2].str)), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5749 "src/backend/parser/generated/gram.tab.c"
    break;

  case 438: /* generic_typename: IDENT '.' ColId opt_typmods opt_array_bounds  */
#line 1365 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S2((yyvsp[-4].str), (yyvsp[-2].str)), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5755 "src/backend/parser/generated/gram.tab.c"
    break;

  case 439: /* generic_typename: INT2 opt_array_bounds  */
#line 1367 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int2"), NULL, (yyvsp[0].ival)); }
#line 5761 "src/backend/parser/generated/gram.tab.c"
    break;

  case 440: /* generic_typename: INT4 opt_array_bounds  */
#line 1369 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int4"), NULL, (yyvsp[0].ival)); }
#line 5767 "src/backend/parser/generated/gram.tab.c"
    break;

  case 441: /* generic_typename: INT8 opt_array_bounds  */
#line 1371 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("int8"), NULL, (yyvsp[0].ival)); }
#line 5773 "src/backend/parser/generated/gram.tab.c"
    break;

  case 442: /* generic_typename: BOOL opt_array_bounds  */
#line 1373 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bool"), NULL, (yyvsp[0].ival)); }
#line 5779 "src/backend/parser/generated/gram.tab.c"
    break;

  case 443: /* generic_typename: NUMERIC opt_typmods opt_array_bounds  */
#line 1375 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("numeric"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5785 "src/backend/parser/generated/gram.tab.c"
    break;

  case 444: /* generic_typename: DECIMAL opt_typmods opt_array_bounds  */
#line 1377 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("numeric"), (yyvsp[-1].list), (yyvsp[0].ival)); }
#line 5791 "src/backend/parser/generated/gram.tab.c"
    break;

  case 445: /* generic_typename: SERIAL opt_array_bounds  */
#line 1379 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("serial"), NULL, (yyvsp[0].ival)); }
#line 5797 "src/backend/parser/generated/gram.tab.c"
    break;

  case 446: /* generic_typename: BIGSERIAL opt_array_bounds  */
#line 1381 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bigserial"), NULL, (yyvsp[0].ival)); }
#line 5803 "src/backend/parser/generated/gram.tab.c"
    break;

  case 447: /* generic_typename: SMALLSERIAL opt_array_bounds  */
#line 1383 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("smallserial"), NULL, (yyvsp[0].ival)); }
#line 5809 "src/backend/parser/generated/gram.tab.c"
    break;

  case 448: /* generic_typename: BYTEA opt_array_bounds  */
#line 1385 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("bytea"), NULL, (yyvsp[0].ival)); }
#line 5815 "src/backend/parser/generated/gram.tab.c"
    break;

  case 449: /* generic_typename: UUID opt_array_bounds  */
#line 1387 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("uuid"), NULL, (yyvsp[0].ival)); }
#line 5821 "src/backend/parser/generated/gram.tab.c"
    break;

  case 450: /* generic_typename: JSON opt_array_bounds  */
#line 1389 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("json"), NULL, (yyvsp[0].ival)); }
#line 5827 "src/backend/parser/generated/gram.tab.c"
    break;

  case 451: /* generic_typename: JSONB opt_array_bounds  */
#line 1391 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("jsonb"), NULL, (yyvsp[0].ival)); }
#line 5833 "src/backend/parser/generated/gram.tab.c"
    break;

  case 452: /* generic_typename: MONEY opt_array_bounds  */
#line 1393 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("money"), NULL, (yyvsp[0].ival)); }
#line 5839 "src/backend/parser/generated/gram.tab.c"
    break;

  case 453: /* generic_typename: NAME opt_array_bounds  */
#line 1395 "src/backend/parser/gram.y"
                                { (yyval.node) = sp_type_name(CTX, S1("name"), NULL, (yyvsp[0].ival)); }
#line 5845 "src/backend/parser/generated/gram.tab.c"
    break;

  case 454: /* opt_tz: WITH TIME ZONE  */
#line 1399 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 1; }
#line 5851 "src/backend/parser/generated/gram.tab.c"
    break;

  case 455: /* opt_tz: WITHOUT TIME ZONE  */
#line 1400 "src/backend/parser/gram.y"
                                                        { (yyval.ival) = 0; }
#line 5857 "src/backend/parser/generated/gram.tab.c"
    break;

  case 456: /* opt_tz: %empty  */
#line 1401 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 5863 "src/backend/parser/generated/gram.tab.c"
    break;

  case 457: /* opt_typmods: '(' typmod_list ')'  */
#line 1405 "src/backend/parser/gram.y"
                                                        { (yyval.list) = (yyvsp[-1].list); }
#line 5869 "src/backend/parser/generated/gram.tab.c"
    break;

  case 458: /* opt_typmods: %empty  */
#line 1406 "src/backend/parser/gram.y"
                                                                { (yyval.list) = NULL; }
#line 5875 "src/backend/parser/generated/gram.tab.c"
    break;

  case 459: /* typmod_list: signed_iconst  */
#line 1411 "src/backend/parser/gram.y"
                                { (yyval.list) = L1(sp_int_const(CTX, (yyvsp[0].ival))); }
#line 5881 "src/backend/parser/generated/gram.tab.c"
    break;

  case 460: /* typmod_list: typmod_list ',' signed_iconst  */
#line 1413 "src/backend/parser/gram.y"
                                { (yyval.list) = LAPPEND((yyvsp[-2].list), sp_int_const(CTX, (yyvsp[0].ival))); }
#line 5887 "src/backend/parser/generated/gram.tab.c"
    break;

  case 461: /* opt_array_bounds: opt_array_bounds '[' ']'  */
#line 1418 "src/backend/parser/gram.y"
                                { (yyval.ival) = (yyvsp[-2].ival) + 1; }
#line 5893 "src/backend/parser/generated/gram.tab.c"
    break;

  case 462: /* opt_array_bounds: opt_array_bounds '[' ICONST ']'  */
#line 1420 "src/backend/parser/gram.y"
                                { (yyval.ival) = (yyvsp[-3].ival) + 1; }
#line 5899 "src/backend/parser/generated/gram.tab.c"
    break;

  case 463: /* opt_array_bounds: %empty  */
#line 1421 "src/backend/parser/gram.y"
                                                                { (yyval.ival) = 0; }
#line 5905 "src/backend/parser/generated/gram.tab.c"
    break;

  case 464: /* column_list: ColId  */
#line 1429 "src/backend/parser/gram.y"
                                                                        { (yyval.strlist) = S1((yyvsp[0].str)); }
#line 5911 "src/backend/parser/generated/gram.tab.c"
    break;

  case 465: /* column_list: column_list ',' ColId  */
#line 1430 "src/backend/parser/gram.y"
                                                        { (yyval.strlist) = SAPPEND((yyvsp[-2].strlist), (yyvsp[0].str)); }
#line 5917 "src/backend/parser/generated/gram.tab.c"
    break;

  case 466: /* ColId: IDENT  */
#line 1434 "src/backend/parser/gram.y"
                                                                { (yyval.str) = (yyvsp[0].str); }
#line 5923 "src/backend/parser/generated/gram.tab.c"
    break;

  case 468: /* col_name_keyword: INT  */
#line 1440 "src/backend/parser/gram.y"
                                                                        { (yyval.str) = "int"; }
#line 5929 "src/backend/parser/generated/gram.tab.c"
    break;

  case 469: /* col_name_keyword: INTEGER  */
#line 1441 "src/backend/parser/gram.y"
                                { (yyval.str) = "integer"; }
#line 5935 "src/backend/parser/generated/gram.tab.c"
    break;

  case 470: /* col_name_keyword: BIGINT  */
#line 1442 "src/backend/parser/gram.y"
                               { (yyval.str) = "bigint"; }
#line 5941 "src/backend/parser/generated/gram.tab.c"
    break;

  case 471: /* col_name_keyword: SMALLINT  */
#line 1443 "src/backend/parser/gram.y"
                                 { (yyval.str) = "smallint"; }
#line 5947 "src/backend/parser/generated/gram.tab.c"
    break;

  case 472: /* col_name_keyword: INT2  */
#line 1444 "src/backend/parser/gram.y"
                             { (yyval.str) = "int2"; }
#line 5953 "src/backend/parser/generated/gram.tab.c"
    break;

  case 473: /* col_name_keyword: INT4  */
#line 1445 "src/backend/parser/gram.y"
                             { (yyval.str) = "int4"; }
#line 5959 "src/backend/parser/generated/gram.tab.c"
    break;

  case 474: /* col_name_keyword: INT8  */
#line 1446 "src/backend/parser/gram.y"
                             { (yyval.str) = "int8"; }
#line 5965 "src/backend/parser/generated/gram.tab.c"
    break;

  case 475: /* col_name_keyword: REAL  */
#line 1447 "src/backend/parser/gram.y"
                             { (yyval.str) = "real"; }
#line 5971 "src/backend/parser/generated/gram.tab.c"
    break;

  case 476: /* col_name_keyword: DOUBLE  */
#line 1448 "src/backend/parser/gram.y"
                               { (yyval.str) = "double"; }
#line 5977 "src/backend/parser/generated/gram.tab.c"
    break;

  case 477: /* col_name_keyword: PRECISION  */
#line 1449 "src/backend/parser/gram.y"
                                  { (yyval.str) = "precision"; }
#line 5983 "src/backend/parser/generated/gram.tab.c"
    break;

  case 478: /* col_name_keyword: FLOAT  */
#line 1450 "src/backend/parser/gram.y"
                              { (yyval.str) = "float"; }
#line 5989 "src/backend/parser/generated/gram.tab.c"
    break;

  case 479: /* col_name_keyword: VARCHAR  */
#line 1451 "src/backend/parser/gram.y"
                                { (yyval.str) = "varchar"; }
#line 5995 "src/backend/parser/generated/gram.tab.c"
    break;

  case 480: /* col_name_keyword: CHAR  */
#line 1452 "src/backend/parser/gram.y"
                             { (yyval.str) = "char"; }
#line 6001 "src/backend/parser/generated/gram.tab.c"
    break;

  case 481: /* col_name_keyword: CHARACTER  */
#line 1453 "src/backend/parser/gram.y"
                                  { (yyval.str) = "character"; }
#line 6007 "src/backend/parser/generated/gram.tab.c"
    break;

  case 482: /* col_name_keyword: VARYING  */
#line 1454 "src/backend/parser/gram.y"
                                { (yyval.str) = "varying"; }
#line 6013 "src/backend/parser/generated/gram.tab.c"
    break;

  case 483: /* col_name_keyword: TEXT  */
#line 1455 "src/backend/parser/gram.y"
                             { (yyval.str) = "text"; }
#line 6019 "src/backend/parser/generated/gram.tab.c"
    break;

  case 484: /* col_name_keyword: BOOLEAN  */
#line 1456 "src/backend/parser/gram.y"
                                { (yyval.str) = "boolean"; }
#line 6025 "src/backend/parser/generated/gram.tab.c"
    break;

  case 485: /* col_name_keyword: BOOL  */
#line 1457 "src/backend/parser/gram.y"
                             { (yyval.str) = "bool"; }
#line 6031 "src/backend/parser/generated/gram.tab.c"
    break;

  case 486: /* col_name_keyword: TIMESTAMP  */
#line 1458 "src/backend/parser/gram.y"
                                  { (yyval.str) = "timestamp"; }
#line 6037 "src/backend/parser/generated/gram.tab.c"
    break;

  case 487: /* col_name_keyword: TIMESTAMPTZ  */
#line 1459 "src/backend/parser/gram.y"
                                    { (yyval.str) = "timestamptz"; }
#line 6043 "src/backend/parser/generated/gram.tab.c"
    break;

  case 488: /* col_name_keyword: DATE  */
#line 1460 "src/backend/parser/gram.y"
                             { (yyval.str) = "date"; }
#line 6049 "src/backend/parser/generated/gram.tab.c"
    break;

  case 489: /* col_name_keyword: TIME  */
#line 1461 "src/backend/parser/gram.y"
                             { (yyval.str) = "time"; }
#line 6055 "src/backend/parser/generated/gram.tab.c"
    break;

  case 490: /* col_name_keyword: ZONE  */
#line 1462 "src/backend/parser/gram.y"
                             { (yyval.str) = "zone"; }
#line 6061 "src/backend/parser/generated/gram.tab.c"
    break;

  case 491: /* col_name_keyword: OWNER  */
#line 1463 "src/backend/parser/gram.y"
                              { (yyval.str) = "owner"; }
#line 6067 "src/backend/parser/generated/gram.tab.c"
    break;

  case 492: /* col_name_keyword: TEMPLATE  */
#line 1464 "src/backend/parser/gram.y"
                                 { (yyval.str) = "template"; }
#line 6073 "src/backend/parser/generated/gram.tab.c"
    break;

  case 493: /* col_name_keyword: ENCODING  */
#line 1465 "src/backend/parser/gram.y"
                                 { (yyval.str) = "encoding"; }
#line 6079 "src/backend/parser/generated/gram.tab.c"
    break;

  case 494: /* col_name_keyword: FREEZE  */
#line 1466 "src/backend/parser/gram.y"
                               { (yyval.str) = "freeze"; }
#line 6085 "src/backend/parser/generated/gram.tab.c"
    break;

  case 495: /* col_name_keyword: FORMAT  */
#line 1467 "src/backend/parser/gram.y"
                               { (yyval.str) = "format"; }
#line 6091 "src/backend/parser/generated/gram.tab.c"
    break;

  case 496: /* col_name_keyword: CSV  */
#line 1468 "src/backend/parser/gram.y"
                            { (yyval.str) = "csv"; }
#line 6097 "src/backend/parser/generated/gram.tab.c"
    break;

  case 497: /* col_name_keyword: HEADER  */
#line 1469 "src/backend/parser/gram.y"
                               { (yyval.str) = "header"; }
#line 6103 "src/backend/parser/generated/gram.tab.c"
    break;

  case 498: /* col_name_keyword: DELIMITER  */
#line 1470 "src/backend/parser/gram.y"
                                  { (yyval.str) = "delimiter"; }
#line 6109 "src/backend/parser/generated/gram.tab.c"
    break;

  case 499: /* col_name_keyword: QUOTE  */
#line 1471 "src/backend/parser/gram.y"
                              { (yyval.str) = "quote"; }
#line 6115 "src/backend/parser/generated/gram.tab.c"
    break;

  case 500: /* col_name_keyword: ESCAPE  */
#line 1472 "src/backend/parser/gram.y"
                               { (yyval.str) = "escape"; }
#line 6121 "src/backend/parser/generated/gram.tab.c"
    break;

  case 501: /* col_name_keyword: STDIN  */
#line 1473 "src/backend/parser/gram.y"
                              { (yyval.str) = "stdin"; }
#line 6127 "src/backend/parser/generated/gram.tab.c"
    break;

  case 502: /* col_name_keyword: STDOUT  */
#line 1474 "src/backend/parser/gram.y"
                               { (yyval.str) = "stdout"; }
#line 6133 "src/backend/parser/generated/gram.tab.c"
    break;

  case 503: /* col_name_keyword: ISOLATION  */
#line 1475 "src/backend/parser/gram.y"
                                  { (yyval.str) = "isolation"; }
#line 6139 "src/backend/parser/generated/gram.tab.c"
    break;

  case 504: /* col_name_keyword: LEVEL  */
#line 1476 "src/backend/parser/gram.y"
                              { (yyval.str) = "level"; }
#line 6145 "src/backend/parser/generated/gram.tab.c"
    break;

  case 505: /* col_name_keyword: READ  */
#line 1477 "src/backend/parser/gram.y"
                             { (yyval.str) = "read"; }
#line 6151 "src/backend/parser/generated/gram.tab.c"
    break;

  case 506: /* col_name_keyword: COMMITTED  */
#line 1478 "src/backend/parser/gram.y"
                                  { (yyval.str) = "committed"; }
#line 6157 "src/backend/parser/generated/gram.tab.c"
    break;

  case 507: /* col_name_keyword: REPEATABLE  */
#line 1479 "src/backend/parser/gram.y"
                                   { (yyval.str) = "repeatable"; }
#line 6163 "src/backend/parser/generated/gram.tab.c"
    break;

  case 508: /* col_name_keyword: SERIALIZABLE  */
#line 1480 "src/backend/parser/gram.y"
                                     { (yyval.str) = "serializable"; }
#line 6169 "src/backend/parser/generated/gram.tab.c"
    break;

  case 509: /* col_name_keyword: UNCOMMITTED  */
#line 1481 "src/backend/parser/gram.y"
                                    { (yyval.str) = "uncommitted"; }
#line 6175 "src/backend/parser/generated/gram.tab.c"
    break;

  case 510: /* col_name_keyword: VERBOSE  */
#line 1482 "src/backend/parser/gram.y"
                                { (yyval.str) = "verbose"; }
#line 6181 "src/backend/parser/generated/gram.tab.c"
    break;

  case 511: /* col_name_keyword: IDENTITY  */
#line 1483 "src/backend/parser/gram.y"
                                 { (yyval.str) = "identity"; }
#line 6187 "src/backend/parser/generated/gram.tab.c"
    break;

  case 512: /* col_name_keyword: RESTART  */
#line 1484 "src/backend/parser/gram.y"
                                { (yyval.str) = "restart"; }
#line 6193 "src/backend/parser/generated/gram.tab.c"
    break;

  case 513: /* col_name_keyword: CASCADE  */
#line 1485 "src/backend/parser/gram.y"
                                { (yyval.str) = "cascade"; }
#line 6199 "src/backend/parser/generated/gram.tab.c"
    break;

  case 514: /* col_name_keyword: RESTRICT  */
#line 1486 "src/backend/parser/gram.y"
                                 { (yyval.str) = "restrict"; }
#line 6205 "src/backend/parser/generated/gram.tab.c"
    break;

  case 515: /* col_name_keyword: OFF  */
#line 1487 "src/backend/parser/gram.y"
                            { (yyval.str) = "off"; }
#line 6211 "src/backend/parser/generated/gram.tab.c"
    break;

  case 516: /* col_name_keyword: ONLY  */
#line 1488 "src/backend/parser/gram.y"
                             { (yyval.str) = "only"; }
#line 6217 "src/backend/parser/generated/gram.tab.c"
    break;

  case 517: /* col_name_keyword: COLUMN  */
#line 1489 "src/backend/parser/gram.y"
                               { (yyval.str) = "column"; }
#line 6223 "src/backend/parser/generated/gram.tab.c"
    break;

  case 518: /* col_name_keyword: COLLATE  */
#line 1490 "src/backend/parser/gram.y"
                                { (yyval.str) = "collate"; }
#line 6229 "src/backend/parser/generated/gram.tab.c"
    break;

  case 519: /* col_name_keyword: FILLFACTOR  */
#line 1491 "src/backend/parser/gram.y"
                                   { (yyval.str) = "fillfactor"; }
#line 6235 "src/backend/parser/generated/gram.tab.c"
    break;

  case 520: /* col_name_keyword: BINARY  */
#line 1492 "src/backend/parser/gram.y"
                               { (yyval.str) = "binary"; }
#line 6241 "src/backend/parser/generated/gram.tab.c"
    break;

  case 521: /* col_name_keyword: FORCE  */
#line 1493 "src/backend/parser/gram.y"
                              { (yyval.str) = "force"; }
#line 6247 "src/backend/parser/generated/gram.tab.c"
    break;

  case 522: /* col_name_keyword: NULLS  */
#line 1494 "src/backend/parser/gram.y"
                              { (yyval.str) = "nulls"; }
#line 6253 "src/backend/parser/generated/gram.tab.c"
    break;

  case 523: /* col_name_keyword: DEFERRABLE  */
#line 1495 "src/backend/parser/gram.y"
                                   { (yyval.str) = "deferrable"; }
#line 6259 "src/backend/parser/generated/gram.tab.c"
    break;

  case 524: /* col_name_keyword: PLANS  */
#line 1496 "src/backend/parser/gram.y"
                              { (yyval.str) = "plans"; }
#line 6265 "src/backend/parser/generated/gram.tab.c"
    break;

  case 525: /* col_name_keyword: SEQUENCES  */
#line 1497 "src/backend/parser/gram.y"
                                  { (yyval.str) = "sequences"; }
#line 6271 "src/backend/parser/generated/gram.tab.c"
    break;

  case 526: /* col_name_keyword: COSTS  */
#line 1498 "src/backend/parser/gram.y"
                              { (yyval.str) = "costs"; }
#line 6277 "src/backend/parser/generated/gram.tab.c"
    break;

  case 527: /* col_name_keyword: BUFFERS  */
#line 1499 "src/backend/parser/gram.y"
                                { (yyval.str) = "buffers"; }
#line 6283 "src/backend/parser/generated/gram.tab.c"
    break;

  case 528: /* col_name_keyword: SUMMARY  */
#line 1500 "src/backend/parser/gram.y"
                                { (yyval.str) = "summary"; }
#line 6289 "src/backend/parser/generated/gram.tab.c"
    break;

  case 529: /* col_name_keyword: SETTINGS  */
#line 1501 "src/backend/parser/gram.y"
                                 { (yyval.str) = "settings"; }
#line 6295 "src/backend/parser/generated/gram.tab.c"
    break;

  case 530: /* col_name_keyword: WAL  */
#line 1502 "src/backend/parser/gram.y"
                            { (yyval.str) = "wal"; }
#line 6301 "src/backend/parser/generated/gram.tab.c"
    break;

  case 531: /* col_name_keyword: GENERIC_PLAN  */
#line 1503 "src/backend/parser/gram.y"
                                     { (yyval.str) = "generic_plan"; }
#line 6307 "src/backend/parser/generated/gram.tab.c"
    break;

  case 532: /* col_name_keyword: MEMORY  */
#line 1504 "src/backend/parser/gram.y"
                               { (yyval.str) = "memory"; }
#line 6313 "src/backend/parser/generated/gram.tab.c"
    break;

  case 533: /* col_name_keyword: SERIAL  */
#line 1505 "src/backend/parser/gram.y"
                               { (yyval.str) = "serial"; }
#line 6319 "src/backend/parser/generated/gram.tab.c"
    break;

  case 534: /* col_name_keyword: BIGSERIAL  */
#line 1506 "src/backend/parser/gram.y"
                                  { (yyval.str) = "bigserial"; }
#line 6325 "src/backend/parser/generated/gram.tab.c"
    break;

  case 535: /* col_name_keyword: SMALLSERIAL  */
#line 1507 "src/backend/parser/gram.y"
                                    { (yyval.str) = "smallserial"; }
#line 6331 "src/backend/parser/generated/gram.tab.c"
    break;

  case 536: /* col_name_keyword: NUMERIC  */
#line 1508 "src/backend/parser/gram.y"
                                { (yyval.str) = "numeric"; }
#line 6337 "src/backend/parser/generated/gram.tab.c"
    break;

  case 537: /* col_name_keyword: DECIMAL  */
#line 1509 "src/backend/parser/gram.y"
                                { (yyval.str) = "decimal"; }
#line 6343 "src/backend/parser/generated/gram.tab.c"
    break;

  case 538: /* col_name_keyword: MONEY  */
#line 1510 "src/backend/parser/gram.y"
                              { (yyval.str) = "money"; }
#line 6349 "src/backend/parser/generated/gram.tab.c"
    break;

  case 539: /* col_name_keyword: BYTEA  */
#line 1511 "src/backend/parser/gram.y"
                              { (yyval.str) = "bytea"; }
#line 6355 "src/backend/parser/generated/gram.tab.c"
    break;

  case 540: /* col_name_keyword: UUID  */
#line 1512 "src/backend/parser/gram.y"
                             { (yyval.str) = "uuid"; }
#line 6361 "src/backend/parser/generated/gram.tab.c"
    break;

  case 541: /* col_name_keyword: JSON  */
#line 1513 "src/backend/parser/gram.y"
                             { (yyval.str) = "json"; }
#line 6367 "src/backend/parser/generated/gram.tab.c"
    break;

  case 542: /* col_name_keyword: JSONB  */
#line 1514 "src/backend/parser/gram.y"
                              { (yyval.str) = "jsonb"; }
#line 6373 "src/backend/parser/generated/gram.tab.c"
    break;

  case 543: /* col_name_keyword: NAME  */
#line 1515 "src/backend/parser/gram.y"
                             { (yyval.str) = "name"; }
#line 6379 "src/backend/parser/generated/gram.tab.c"
    break;

  case 544: /* col_name_keyword: VALUE  */
#line 1516 "src/backend/parser/gram.y"
                              { (yyval.str) = "value"; }
#line 6385 "src/backend/parser/generated/gram.tab.c"
    break;

  case 545: /* col_name_keyword: TYPE  */
#line 1517 "src/backend/parser/gram.y"
                             { (yyval.str) = "type"; }
#line 6391 "src/backend/parser/generated/gram.tab.c"
    break;

  case 546: /* col_name_keyword: BTREE  */
#line 1518 "src/backend/parser/gram.y"
                              { (yyval.str) = "btree"; }
#line 6397 "src/backend/parser/generated/gram.tab.c"
    break;

  case 547: /* col_name_keyword: METHOD  */
#line 1519 "src/backend/parser/gram.y"
                               { (yyval.str) = "method"; }
#line 6403 "src/backend/parser/generated/gram.tab.c"
    break;

  case 548: /* col_name_keyword: CONNECTION  */
#line 1520 "src/backend/parser/gram.y"
                                   { (yyval.str) = "connection"; }
#line 6409 "src/backend/parser/generated/gram.tab.c"
    break;

  case 549: /* col_name_keyword: OIDS  */
#line 1521 "src/backend/parser/gram.y"
                             { (yyval.str) = "oids"; }
#line 6415 "src/backend/parser/generated/gram.tab.c"
    break;

  case 550: /* col_name_keyword: WRITE  */
#line 1522 "src/backend/parser/gram.y"
                              { (yyval.str) = "write"; }
#line 6421 "src/backend/parser/generated/gram.tab.c"
    break;


#line 6425 "src/backend/parser/generated/gram.tab.c"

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

#line 1525 "src/backend/parser/gram.y"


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
