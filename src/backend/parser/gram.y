/*-------------------------------------------------------------------------
 *
 * gram.y
 *	  simplepg grammar: reduced port of PostgreSQL's gram.y (19.0) for the
 *	  supported statement subset (design/04 section 2.2).  Raw parse
 *	  tree shapes follow PostgreSQL (SelectStmt, InsertStmt, ...);
 *	  nodes are Zig tagged unions allocated in the per-query arena via
 *	  the sp_* constructors in src/backend/nodes/parsenodes.zig.
 *
 * DEVIATION: bison pure parser with explicit scanner/context parameters,
 * because simplepg backends are threads, not processes (design/07 §4).
 * DEVIATION: ASC/DESC/FIRST/LAST are reserved here (unreserved in PG)
 * to keep target-alias parsing unambiguous in the reduced grammar.
 *
 *-------------------------------------------------------------------------
 */
%code requires {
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
}

%{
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
%}

%define api.pure full
/* Shift/reduce conflicts are the usual join/option ambiguities and
 * resolve correctly by shifting (join quals bind to the nearest join,
 * VACUUM VERBOSE is an option, INSERT INTO t (...) is a column list,
 * CHARACTER VARYING, ADD/DROP COLUMN, EXPLAIN ANALYZE/(...), ...).
 * Parenthesized selects are '(' select_core ')' with their own
 * sort/limit, which keeps scalar subqueries unambiguous. */
%expect 42
%locations
%lex-param   { void *scanner }
%parse-param { void *scanner }
%parse-param { SpParseCtx *ctx }

%union {
	long long	ival;
	char	   *str;
	SpNode	   *node;
	SpList	   *list;
	SpStrList  *strlist;
	struct { SpNode *limit; SpNode *offset; } limit_clause;
	struct { int dir; int nulls; } sort_dir;
	struct { SpNode *select_stmt; SpList *values; } insert_rest;
	struct { SpNode *quals; SpStrList *using_cols; } join_quals;
}

%token <str> IDENT SCONST FCONST
%token <ival> ICONST PARAM
%token <str> Op
%token TYPECAST LESS_EQUALS GREATER_EQUALS NOT_EQUALS

%token SELECT FROM WHERE GROUP BY HAVING
%token ORDER LIMIT OFFSET UNION INTERSECT EXCEPT
%token ALL DISTINCT INSERT INTO VALUES UPDATE
%token SET DELETE CREATE TABLE INDEX DROP
%token ALTER ADD PRIMARY KEY DATABASE BEGIN_P
%token COMMIT ROLLBACK END COPY VACUUM ANALYZE
%token ANALYSE TRUNCATE JOIN ON USING LEFT
%token RIGHT FULL INNER OUTER CROSS AS
%token AND OR NOT IS IN_P LIKE
%token ILIKE CASE WHEN THEN ELSE CAST
%token EXISTS BETWEEN CHECK CONSTRAINT DEFAULT UNIQUE
%token IF TO WITH WITHOUT RETURNING EXPLAIN
%token SHOW RESET DISCARD START TRANSACTION WORK
%token LOCAL SESSION TEMP TEMPORARY UNLOGGED ASC
%token DESC FIRST LAST CURRENT_TIMESTAMP CURRENT_DATE CURRENT_TIME
%token LOCALTIMESTAMP CURRENT_USER SESSION_USER USER TRUE_P FALSE_P
%token NULL_P ISNULL NOTNULL REFERENCES FOREIGN INITIALLY
%token DEFERRED IMMEDIATE CONTINUE UNKNOWN COALESCE NULLIF
%token INT INTEGER BIGINT SMALLINT INT2 INT4
%token INT8 REAL DOUBLE PRECISION FLOAT VARCHAR
%token CHAR CHARACTER VARYING TEXT BOOLEAN BOOL
%token TIMESTAMP TIMESTAMPTZ DATE TIME ZONE OWNER
%token TEMPLATE ENCODING FREEZE FORMAT CSV HEADER
%token DELIMITER QUOTE ESCAPE STDIN STDOUT ISOLATION
%token LEVEL READ COMMITTED REPEATABLE SERIALIZABLE UNCOMMITTED
%token VERBOSE IDENTITY RESTART CASCADE RESTRICT OFF
%token ONLY COLUMN FILLFACTOR BINARY FORCE NULLS
%token DEFERRABLE PLANS SEQUENCES COSTS BUFFERS SUMMARY
%token SETTINGS WAL GENERIC_PLAN MEMORY SERIAL BIGSERIAL
%token SMALLSERIAL NUMERIC DECIMAL MONEY BYTEA UUID
%token JSON JSONB NAME VALUE TYPE BTREE
%token METHOD CONNECTION OIDS WRITE OPERATOR COLLATE

/* Operator precedence, matching PostgreSQL gram.y (low to high). */
%left UNION EXCEPT
%left INTERSECT
%left OR
%left AND
%right NOT
%nonassoc IS ISNULL NOTNULL
%nonassoc '<' '>' '=' LESS_EQUALS GREATER_EQUALS NOT_EQUALS
%nonassoc BETWEEN IN_P LIKE ILIKE
%left Op OPERATOR
%left '+' '-'
%left '*' '/' '%'
%left '^'
%right UMINUS
%left TYPECAST
%left COLLATE
%left '.'

%type <node> stmt select_stmt simple_select select_core insert_stmt
%type <node> update_stmt delete_stmt create_table_stmt create_index_stmt
%type <node> drop_stmt alter_table_stmt createdb_stmt transaction_stmt
%type <node> copy_stmt vacuum_stmt truncate_stmt variable_stmt explain_stmt
%type <node> a_expr b_expr primary_expr columnref func_expr case_expr
%type <node> target_el table_ref joined_table relation_expr qualified_name
%type <node> opt_where opt_having opt_alias_clause
%type <node> table_elt column_def table_constraint col_constraint
%type <node> index_elem alter_cmd def_elem typename
%type <node> sort_by
%type <list> target_list from_list expr_list values_list opt_from_clause
%type <list> opt_group_clause opt_sort_clause sort_list set_list
%type <list> opt_returning table_elt_list col_constraint_list
%type <list> index_params qualified_name_list alter_cmd_list def_list
%type <list> opt_using_clause case_when_list
%type <list> func_args opt_func_args opt_typmods
%type <strlist> column_list opt_insert_cols opt_col_list func_name qual_ColId
%type <str> ColId col_name_keyword def_name opt_as_alias opt_index_name qual_Op operator_name
%type <str> opt_constraint_name var_name iso_level
%type <ival> opt_distinct opt_all opt_if_exists opt_if_not_exists
%type <ival> opt_unique opt_temp join_type opt_asc_desc
%type <ival> opt_nulls_order opt_array_bounds signed_iconst
%type <limit_clause> opt_limit_clause
%type <sort_dir> opt_sort_dir
%type <insert_rest> insert_rest
%type <join_quals> opt_join_quals2
%type <str> copy_source copy_dest opt_transaction_modes
%type <str> transaction_mode_list transaction_mode
%type <ival> opt_analyze_kw opt_restart_identity opt_tz
%type <strlist> opt_col_aliases
%type <list> opt_createdb_options createdb_opt_list opt_with_options
%type <list> opt_explain_options opt_copy_options
%type <list> copy_opt_list_legacy typmod_list var_value_list
%type <list> opt_qualified_name_list
%type <node> generic_typename var_value def_value opt_case_else
%type <node> copy_opt_legacy createdb_elem

%%

stmt_list:
			/* EMPTY */
		|	stmt_list ';'
		|	stmt_list ';' stmt
				{ sp_add_stmt(CTX, $3); }
		|	stmt
				{ sp_add_stmt(CTX, $1); }
		;

stmt:
			select_stmt
		|	insert_stmt
		|	update_stmt
		|	delete_stmt
		|	create_table_stmt
		|	create_index_stmt
		|	drop_stmt
		|	alter_table_stmt
		|	createdb_stmt
		|	transaction_stmt
		|	copy_stmt
		|	vacuum_stmt
		|	truncate_stmt
		|	variable_stmt
		|	explain_stmt
		;

/*****************************************************************************
 * SELECT
 *****************************************************************************/

select_stmt:
			select_core opt_sort_clause opt_limit_clause
				{ $$ = sp_select_sort_limit(CTX, $1, $2,
											$3.limit, $3.offset); }
		;

select_core:
			simple_select
		|	'(' select_core ')' opt_sort_clause opt_limit_clause
				{ $$ = sp_select_sort_limit(CTX, $2, $4,
											$5.limit, $5.offset); }
		|	select_core UNION opt_all select_core
				{ $$ = sp_set_op(CTX, SP_SETOP_UNION, $3, $1, $4); }
		|	select_core INTERSECT opt_all select_core
				{ $$ = sp_set_op(CTX, SP_SETOP_INTERSECT, $3, $1, $4); }
		|	select_core EXCEPT opt_all select_core
				{ $$ = sp_set_op(CTX, SP_SETOP_EXCEPT, $3, $1, $4); }
		;

simple_select:
			SELECT opt_distinct target_list opt_from_clause opt_where
					opt_group_clause opt_having
				{ $$ = sp_select(CTX, $2, $3, $4, $5, $6, $7,
								 NULL, NULL, NULL); }
		|	VALUES values_list
				{ $$ = sp_values_select(CTX, $2); }
		;

opt_distinct:
			DISTINCT				{ $$ = 1; }
		|	/* EMPTY */				{ $$ = 0; }
		;

opt_all:
			ALL						{ $$ = 1; }
		|	DISTINCT				{ $$ = 0; }
		|	/* EMPTY */				{ $$ = 0; }
		;

target_list:
			target_el					{ $$ = L1($1); }
		|	target_list ',' target_el	{ $$ = LAPPEND($1, $3); }
		;

target_el:
			a_expr opt_as_alias
				{ $$ = sp_res_target(CTX, $2, $1); }
		|	'*'
				{ $$ = sp_res_target(CTX, NULL, sp_a_star(CTX)); }
		;

opt_as_alias:
			AS ColId				{ $$ = $2; }
		|	ColId					{ $$ = $1; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

opt_from_clause:
			FROM from_list			{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

from_list:
			table_ref					{ $$ = L1($1); }
		|	from_list ',' table_ref		{ $$ = LAPPEND($1, $3); }
		;

table_ref:
			relation_expr opt_alias_clause
				{ $$ = sp_set_alias(CTX, $1, $2); }
		|	joined_table
		|	'(' joined_table ')' opt_alias_clause
				{ $$ = sp_set_alias(CTX, $2, $4); }
		|	'(' select_stmt ')' opt_alias_clause
				{ $$ = sp_range_subselect(CTX, $2, $4); }
		|	func_expr opt_alias_clause
				{ $$ = sp_range_function(CTX, $1, $2); }
		;

joined_table:
			table_ref join_type JOIN table_ref opt_join_quals2
				{ $$ = sp_join_expr(CTX, $2, $1, $4, $5.quals,
									$5.using_cols, NULL); }
		|	table_ref CROSS JOIN table_ref
				{ $$ = sp_join_expr(CTX, SP_JOIN_CROSS, $1, $4,
									NULL, NULL, NULL); }
		|	table_ref JOIN table_ref opt_join_quals2
				{ $$ = sp_join_expr(CTX, SP_JOIN_INNER, $1, $3,
									$4.quals, $4.using_cols, NULL); }
		;

join_type:
			INNER					{ $$ = SP_JOIN_INNER; }
		|	LEFT opt_outer			{ $$ = SP_JOIN_LEFT; }
		|	RIGHT opt_outer			{ $$ = SP_JOIN_RIGHT; }
		|	FULL opt_outer			{ $$ = SP_JOIN_FULL; }
		;

opt_outer:
			OUTER
		|	/* EMPTY */
		;

opt_join_quals2:
			ON a_expr
				{ $$.quals = $2; $$.using_cols = NULL; }
		|	USING '(' column_list ')'
				{ $$.quals = NULL; $$.using_cols = $3; }
		|	/* EMPTY */
				{ $$.quals = NULL; $$.using_cols = NULL; }
		;

relation_expr:
			qualified_name
		|	ONLY '(' qualified_name ')'		{ $$ = $3; }
		;

qualified_name:
			ColId
				{ $$ = sp_range_var(CTX, NULL, $1, NULL); }
		|	ColId '.' ColId
				{ $$ = sp_range_var(CTX, $1, $3, NULL); }
		|	ColId '.' ColId '.' ColId
				{ $$ = sp_range_var(CTX, $3, $5, NULL); }
		;

opt_alias_clause:
			AS ColId opt_col_aliases	{ $$ = sp_alias(CTX, $2, $3); }
		|	ColId opt_col_aliases		{ $$ = sp_alias(CTX, $1, $2); }
		|	/* EMPTY */					{ $$ = NULL; }
		;

opt_col_aliases:
			'(' column_list ')'		{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

opt_where:
			WHERE a_expr			{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

opt_group_clause:
			GROUP BY expr_list		{ $$ = $3; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

opt_having:
			HAVING a_expr			{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

opt_sort_clause:
			ORDER BY sort_list		{ $$ = $3; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

sort_list:
			sort_by						{ $$ = L1($1); }
		|	sort_list ',' sort_by		{ $$ = LAPPEND($1, $3); }
		;

sort_by:
			a_expr opt_sort_dir
				{ $$ = sp_sort_by(CTX, $1, $2.dir, $2.nulls); }
		;

opt_sort_dir:
			opt_asc_desc opt_nulls_order
				{ $$.dir = $1; $$.nulls = $2; }
		;

opt_asc_desc:
			ASC						{ $$ = SP_SORT_ASC; }
		|	DESC					{ $$ = SP_SORT_DESC; }
		|	/* EMPTY */				{ $$ = SP_SORT_DEFAULT; }
		;

opt_nulls_order:
			NULLS FIRST				{ $$ = SP_NULLS_FIRST; }
		|	NULLS LAST				{ $$ = SP_NULLS_LAST; }
		|	/* EMPTY */				{ $$ = SP_NULLS_DEFAULT; }
		;

opt_limit_clause:
			LIMIT a_expr
				{ $$.limit = $2; $$.offset = NULL; }
		|	LIMIT ALL
				{ $$.limit = NULL; $$.offset = NULL; }
		|	OFFSET a_expr
				{ $$.limit = NULL; $$.offset = $2; }
		|	LIMIT a_expr OFFSET a_expr
				{ $$.limit = $2; $$.offset = $4; }
		|	OFFSET a_expr LIMIT a_expr
				{ $$.limit = $4; $$.offset = $2; }
		|	/* EMPTY */
				{ $$.limit = NULL; $$.offset = NULL; }
		;

/*****************************************************************************
 * INSERT / UPDATE / DELETE
 *****************************************************************************/

insert_stmt:
			INSERT INTO relation_expr opt_insert_cols insert_rest
					opt_returning
				{ $$ = sp_insert(CTX, $3, $4, $5.select_stmt,
								 $5.values, $6); }
		;

opt_insert_cols:
			'(' column_list ')'		{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

insert_rest:
			select_stmt
				{ $$.select_stmt = $1; $$.values = NULL; }
		|	DEFAULT VALUES
				{ $$.select_stmt = NULL;
				  $$.values = L1(sp_values_row(CTX, NULL)); }
		;

values_list:
			'(' expr_list ')'
				{ $$ = L1(sp_values_row(CTX, $2)); }
		|	values_list ',' '(' expr_list ')'
				{ $$ = LAPPEND($1, sp_values_row(CTX, $4)); }
		|	'(' ')'
				{ $$ = L1(sp_values_row(CTX, NULL)); }
		;

opt_returning:
			RETURNING target_list	{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

update_stmt:
			UPDATE relation_expr opt_alias_clause SET set_list
					opt_from_clause opt_where opt_returning
				{ $$ = sp_update(CTX, sp_set_alias(CTX, $2, $3), $5, $6, $7, $8); }
		;

set_list:
			ColId '=' a_expr
				{ $$ = L1(sp_res_target(CTX, $1, $3)); }
		|	set_list ',' ColId '=' a_expr
				{ $$ = LAPPEND($1, sp_res_target(CTX, $3, $5)); }
		;

delete_stmt:
			DELETE FROM relation_expr opt_alias_clause opt_using_clause
					opt_where opt_returning
				{ $$ = sp_delete(CTX, sp_set_alias(CTX, $3, $4), $5, $6, $7); }
		;

opt_using_clause:
			USING from_list			{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

/*****************************************************************************
 * CREATE TABLE / INDEX, DROP, ALTER, CREATE DATABASE
 *****************************************************************************/

create_table_stmt:
			CREATE opt_temp TABLE opt_if_not_exists qualified_name
					'(' table_elt_list ')' opt_with_options
				{ $$ = sp_create_table(CTX, $5, $7, $4, $2, 0, $9); }
		|	CREATE UNLOGGED TABLE opt_if_not_exists qualified_name
					'(' table_elt_list ')' opt_with_options
				{ $$ = sp_create_table(CTX, $5, $7, $4, 0, 1, $9); }
		;

opt_temp:
			TEMP					{ $$ = 1; }
		|	TEMPORARY				{ $$ = 1; }
		|	/* EMPTY */				{ $$ = 0; }
		;

opt_if_not_exists:
			IF NOT EXISTS			{ $$ = 1; }
		|	/* EMPTY */				{ $$ = 0; }
		;

opt_if_exists:
			IF EXISTS				{ $$ = 1; }
		|	/* EMPTY */				{ $$ = 0; }
		;

opt_with_options:
			WITH '(' def_list ')'	{ $$ = $3; }
		|	WITHOUT OIDS	{ $$ = NULL; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

table_elt_list:
			table_elt						{ $$ = L1($1); }
		|	table_elt_list ',' table_elt	{ $$ = LAPPEND($1, $3); }
		;

table_elt:
			column_def
		|	table_constraint
		;

column_def:
			ColId typename col_constraint_list
				{ $$ = sp_column_def(CTX, $1, $2, $3); }
		;

col_constraint_list:
			col_constraint_list col_constraint
				{ $$ = LAPPEND($1, $2); }
		|	/* EMPTY */				{ $$ = NULL; }
		;

col_constraint:
			opt_constraint_name NOT NULL_P
				{ $$ = sp_constraint(CTX, SP_CONSTR_NOT_NULL, $1,
									 NULL, NULL); }
		|	opt_constraint_name NULL_P
				{ $$ = sp_constraint(CTX, SP_CONSTR_NULL, $1, NULL, NULL); }
		|	opt_constraint_name PRIMARY KEY
				{ $$ = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, $1,
									 NULL, NULL); }
		|	opt_constraint_name UNIQUE
				{ $$ = sp_constraint(CTX, SP_CONSTR_UNIQUE, $1,
									 NULL, NULL); }
		|	opt_constraint_name DEFAULT b_expr
				{ $$ = sp_constraint(CTX, SP_CONSTR_DEFAULT, $1,
									 NULL, $3); }
		|	opt_constraint_name CHECK '(' a_expr ')'
				{ $$ = sp_constraint(CTX, SP_CONSTR_CHECK, $1, NULL, $4); }
		;

table_constraint:
			opt_constraint_name PRIMARY KEY '(' column_list ')'
				{ $$ = sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, $1,
									 $5, NULL); }
		|	opt_constraint_name UNIQUE '(' column_list ')'
				{ $$ = sp_constraint(CTX, SP_CONSTR_UNIQUE, $1, $4, NULL); }
		|	opt_constraint_name CHECK '(' a_expr ')'
				{ $$ = sp_constraint(CTX, SP_CONSTR_CHECK, $1, NULL, $4); }
		;

opt_constraint_name:
			CONSTRAINT ColId		{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

create_index_stmt:
			CREATE opt_unique INDEX opt_if_not_exists opt_index_name
					ON relation_expr opt_index_method
					'(' index_params ')' opt_where
				{ $$ = sp_create_index(CTX, $5, $7, $10, $2, $4, $12); }
		;

opt_unique:
			UNIQUE					{ $$ = 1; }
		|	/* EMPTY */				{ $$ = 0; }
		;

opt_index_name:
			ColId					{ $$ = $1; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

opt_index_method:
			USING ColId				{ (void) $2; }
		|	/* EMPTY */
		;

index_params:
			index_elem						{ $$ = L1($1); }
		|	index_params ',' index_elem		{ $$ = LAPPEND($1, $3); }
		;

index_elem:
			ColId opt_sort_dir
				{ $$ = sp_index_elem(CTX, $1, NULL, $2.dir, $2.nulls); }
		|	'(' a_expr ')' opt_sort_dir
				{ $$ = sp_index_elem(CTX, NULL, $2, $4.dir, $4.nulls); }
		|	func_expr opt_sort_dir
				{ $$ = sp_index_elem(CTX, NULL, $1, $2.dir, $2.nulls); }
		;

drop_stmt:
			DROP TABLE opt_if_exists qualified_name_list
					opt_cascade_restrict
				{ $$ = sp_drop(CTX, $4, $3, SP_DROP_TABLE); }
		|	DROP INDEX opt_if_exists qualified_name_list
					opt_cascade_restrict
				{ $$ = sp_drop(CTX, $4, $3, SP_DROP_INDEX); }
		|	DROP DATABASE opt_if_exists ColId
				{ $$ = sp_drop(CTX,
							   L1(sp_range_var(CTX, NULL, $4, NULL)),
							   $3, SP_DROP_DATABASE); }
		;

qualified_name_list:
			qualified_name						{ $$ = L1($1); }
		|	qualified_name_list ',' qualified_name
				{ $$ = LAPPEND($1, $3); }
		;

opt_cascade_restrict:
			CASCADE
		|	RESTRICT
		|	/* EMPTY */
		;

alter_table_stmt:
			ALTER TABLE opt_if_exists qualified_name alter_cmd_list
				{ $$ = sp_alter_table(CTX, $4, $5); (void) $3; }
		;

alter_cmd_list:
			alter_cmd						{ $$ = L1($1); }
		|	alter_cmd_list ',' alter_cmd	{ $$ = LAPPEND($1, $3); }
		;

alter_cmd:
			ADD opt_constraint_name PRIMARY KEY '(' column_list ')'
				{ $$ = sp_alter_cmd(CTX, SP_AT_ADD_PRIMARY_KEY,
						sp_constraint(CTX, SP_CONSTR_PRIMARY_KEY, $2,
									  $6, NULL), NULL, 0); }
		|	ADD opt_constraint_name UNIQUE '(' column_list ')'
				{ $$ = sp_alter_cmd(CTX, SP_AT_ADD_UNIQUE,
						sp_constraint(CTX, SP_CONSTR_UNIQUE, $2,
									  $5, NULL), NULL, 0); }
		|	ADD opt_column column_def
				{ $$ = sp_alter_cmd(CTX, SP_AT_ADD_COLUMN, $3, NULL, 0); }
		|	DROP opt_column opt_if_exists ColId opt_cascade_restrict
				{ $$ = sp_alter_cmd(CTX, SP_AT_DROP_COLUMN, NULL, $4, $3); }
		;

opt_column:
			COLUMN
		|	/* EMPTY */
		;

createdb_stmt:
			CREATE DATABASE ColId opt_createdb_options
				{ $$ = sp_create_database(CTX, $3, $4); }
		;

opt_createdb_options:
			WITH createdb_opt_list	{ $$ = $2; }
		|	createdb_opt_list
		|	/* EMPTY */				{ $$ = NULL; }
		;

def_list:
			def_elem						{ $$ = L1($1); }
		|	def_list ',' def_elem			{ $$ = LAPPEND($1, $3); }
		;

createdb_opt_list:
			createdb_elem						{ $$ = L1($1); }
		|	createdb_opt_list createdb_elem		{ $$ = LAPPEND($1, $2); }
		;

createdb_elem:
			ColId opt_equals def_value
				{ $$ = sp_def_elem(CTX, $1, $3); }
		;

def_elem:
			def_name opt_equals def_value
				{ $$ = sp_def_elem(CTX, $1, $3); }
		|	def_name
				{ $$ = sp_def_elem(CTX, $1, NULL); }
		;

def_name:
			ColId
		|	ANALYZE					{ $$ = "analyze"; }
		|	ANALYSE					{ $$ = "analyze"; }
		|	FULL					{ $$ = "full"; }
		;

opt_equals:
			'='
		|	/* EMPTY */
		;

def_value:
			SCONST					{ $$ = sp_string_const(CTX, $1); }
		|	signed_iconst			{ $$ = sp_int_const(CTX, $1); }
		|	ColId					{ $$ = sp_string_const(CTX, $1); }
		|	TRUE_P					{ $$ = sp_bool_const(CTX, 1); }
		|	FALSE_P					{ $$ = sp_bool_const(CTX, 0); }
		|	ON						{ $$ = sp_bool_const(CTX, 1); }
		;

signed_iconst:
			ICONST					{ $$ = $1; }
		|	'+' ICONST				{ $$ = $2; }
		|	'-' ICONST				{ $$ = -$2; }
		;

/*****************************************************************************
 * Transactions, COPY, VACUUM, TRUNCATE, SET/SHOW, EXPLAIN
 *****************************************************************************/

transaction_stmt:
			BEGIN_P opt_work opt_transaction_modes
				{ $$ = sp_transaction(CTX, SP_TXN_BEGIN, $3); }
		|	START TRANSACTION opt_transaction_modes
				{ $$ = sp_transaction(CTX, SP_TXN_BEGIN, $3); }
		|	COMMIT opt_work
				{ $$ = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
		|	END opt_work
				{ $$ = sp_transaction(CTX, SP_TXN_COMMIT, NULL); }
		|	ROLLBACK opt_work
				{ $$ = sp_transaction(CTX, SP_TXN_ROLLBACK, NULL); }
		;

opt_work:
			WORK
		|	TRANSACTION
		|	/* EMPTY */
		;

opt_transaction_modes:
			transaction_mode_list	{ $$ = $1; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

transaction_mode_list:
			transaction_mode					{ $$ = $1; }
		|	transaction_mode_list ',' transaction_mode
				{ $$ = $1 ? $1 : $3; }
		;

transaction_mode:
			ISOLATION LEVEL iso_level		{ $$ = $3; }
		|	READ ONLY						{ $$ = NULL; }
		|	READ WRITE						{ $$ = NULL; }
		|	DEFERRABLE						{ $$ = NULL; }
		|	NOT DEFERRABLE					{ $$ = NULL; }
		;

iso_level:
			READ COMMITTED			{ $$ = "read committed"; }
		|	READ UNCOMMITTED		{ $$ = "read uncommitted"; }
		|	REPEATABLE READ			{ $$ = "repeatable read"; }
		|	SERIALIZABLE			{ $$ = "serializable"; }
		;

copy_stmt:
			COPY relation_expr opt_col_list FROM copy_source
					opt_copy_options
				{ $$ = sp_copy(CTX, $2, $3, 1, $5, $6); }
		|	COPY relation_expr opt_col_list TO copy_dest
					opt_copy_options
				{ $$ = sp_copy(CTX, $2, $3, 0, $5, $6); }
		;

opt_col_list:
			'(' column_list ')'		{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

copy_source:
			STDIN					{ $$ = NULL; }
		|	SCONST					{ $$ = $1; }
		;

copy_dest:
			STDOUT					{ $$ = NULL; }
		|	SCONST					{ $$ = $1; }
		;

opt_copy_options:
			WITH '(' def_list ')'			{ $$ = $3; }
		|	copy_opt_list_legacy			{ $$ = $1; }
		|	/* EMPTY */						{ $$ = NULL; }
		;

/* Pre-9.0 COPY option syntax, still accepted by PostgreSQL. */
copy_opt_list_legacy:
			copy_opt_legacy						{ $$ = L1($1); }
		|	copy_opt_list_legacy copy_opt_legacy
				{ $$ = LAPPEND($1, $2); }
		;

copy_opt_legacy:
			FREEZE		{ $$ = sp_def_elem(CTX, "freeze",
								sp_bool_const(CTX, 1)); }
		|	CSV			{ $$ = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "csv")); }
		|	BINARY		{ $$ = sp_def_elem(CTX, "format",
								sp_string_const(CTX, "binary")); }
		|	HEADER		{ $$ = sp_def_elem(CTX, "header",
								sp_bool_const(CTX, 1)); }
		|	DELIMITER SCONST
				{ $$ = sp_def_elem(CTX, "delimiter",
								   sp_string_const(CTX, $2)); }
		|	QUOTE SCONST
				{ $$ = sp_def_elem(CTX, "quote",
								   sp_string_const(CTX, $2)); }
		|	ESCAPE SCONST
				{ $$ = sp_def_elem(CTX, "escape",
								   sp_string_const(CTX, $2)); }
		|	NULL_P SCONST
				{ $$ = sp_def_elem(CTX, "null",
								   sp_string_const(CTX, $2)); }
		|	FORCE QUOTE column_list
				{ $$ = sp_def_elem(CTX, "force_quote", NULL); }
		;

vacuum_stmt:
			VACUUM '(' def_list ')' opt_qualified_name_list
				{ $$ = sp_vacuum_opts(CTX, $3, $5); }
		|	VACUUM opt_analyze_kw opt_qualified_name_list
				{ $$ = sp_vacuum(CTX, 1, $2, $3); }
		|	ANALYZE opt_qualified_name_list
				{ $$ = sp_vacuum(CTX, 0, 1, $2); }
		|	ANALYSE opt_qualified_name_list
				{ $$ = sp_vacuum(CTX, 0, 1, $2); }
		;

opt_analyze_kw:
			ANALYZE					{ $$ = 1; }
		|	ANALYSE					{ $$ = 1; }
		|	VERBOSE opt_analyze_kw	{ $$ = $2; }
		|	FULL opt_analyze_kw		{ $$ = $2; }
		|	/* EMPTY */				{ $$ = 0; }
		;

opt_qualified_name_list:
			qualified_name_list
		|	/* EMPTY */				{ $$ = NULL; }
		;

truncate_stmt:
			TRUNCATE opt_table_kw qualified_name_list
					opt_restart_identity opt_cascade_restrict
				{ $$ = sp_truncate(CTX, $3, $4, 0); }
		;

opt_table_kw:
			TABLE
		|	ONLY
		|	/* EMPTY */
		;

opt_restart_identity:
			RESTART IDENTITY		{ $$ = 1; }
		|	CONTINUE IDENTITY	{ $$ = 0; }
		|	/* EMPTY */				{ $$ = 0; }
		;

variable_stmt:
			SET var_name opt_set_to var_value_list
				{ $$ = sp_variable_set(CTX, SP_VAR_SET, $2, $4); }
		|	SET LOCAL var_name opt_set_to var_value_list
				{ $$ = sp_variable_set(CTX, SP_VAR_SET_LOCAL, $3, $5); }
		|	SET SESSION var_name opt_set_to var_value_list
				{ $$ = sp_variable_set(CTX, SP_VAR_SET, $3, $5); }
		|	SET TIME ZONE var_value
				{ $$ = sp_variable_set(CTX, SP_VAR_SET, "timezone",
									   L1($4)); }
		|	RESET var_name
				{ $$ = sp_variable_set(CTX, SP_VAR_RESET, $2, NULL); }
		|	RESET ALL
				{ $$ = sp_variable_set(CTX, SP_VAR_RESET_ALL, NULL, NULL); }
		|	SHOW var_name
				{ $$ = sp_variable_show(CTX, $2); }
		|	SHOW ALL
				{ $$ = sp_variable_show(CTX, "all"); }
		|	DISCARD ALL
				{ $$ = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard", NULL); }
		|	DISCARD PLANS
				{ $$ = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_plans", NULL); }
		|	DISCARD SEQUENCES
				{ $$ = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_sequences", NULL); }
		|	DISCARD TEMP
				{ $$ = sp_variable_set(CTX, SP_VAR_RESET_ALL,
									   "discard_temp", NULL); }
		;

opt_set_to:
			'='
		|	TO
		|	/* EMPTY */
		;

var_name:
			ColId					{ $$ = $1; }
		|	ColId '.' ColId
				{
					/* custom variable class: keep "class.name" */
					char *buf = sp_arena_strdup(CTX, $1,
												strlen($1) + strlen($3) + 1);
					strcpy(buf, $1);
					strcat(buf, ".");
					strcat(buf, $3);
					$$ = buf;
				}
		;

var_value_list:
			var_value						{ $$ = L1($1); }
		|	var_value_list ',' var_value	{ $$ = LAPPEND($1, $3); }
		;

var_value:
			SCONST					{ $$ = sp_string_const(CTX, $1); }
		|	signed_iconst			{ $$ = sp_int_const(CTX, $1); }
		|	FCONST					{ $$ = sp_float_const(CTX, $1); }
		|	ColId					{ $$ = sp_string_const(CTX, $1); }
		|	TRUE_P					{ $$ = sp_bool_const(CTX, 1); }
		|	FALSE_P					{ $$ = sp_bool_const(CTX, 0); }
		|	DEFAULT					{ $$ = sp_null_const(CTX); }
		;

explain_stmt:
			EXPLAIN opt_explain_options stmt
				{ $$ = sp_explain(CTX, $3, $2); }
		;

opt_explain_options:
			'(' def_list ')'		{ $$ = $2; }
		|	ANALYZE					{ $$ = L1(sp_def_elem(CTX, "analyze",
										sp_bool_const(CTX, 1))); }
		|	VERBOSE					{ $$ = L1(sp_def_elem(CTX, "verbose",
										sp_bool_const(CTX, 1))); }
		|	/* EMPTY */				{ $$ = NULL; }
		;

/*****************************************************************************
 * Expressions
 *****************************************************************************/

expr_list:
			a_expr						{ $$ = L1($1); }
		|	expr_list ',' a_expr		{ $$ = LAPPEND($1, $3); }
		;

a_expr:
			primary_expr
		|	a_expr OR a_expr
				{ $$ = BOOLOP(SP_BOOL_OR, $1, $3); }
		|	a_expr AND a_expr
				{ $$ = BOOLOP(SP_BOOL_AND, $1, $3); }
		|	NOT a_expr
				{ $$ = sp_bool_expr(CTX, SP_BOOL_NOT, L1($2)); }
		|	a_expr IS NULL_P
				{ $$ = sp_null_test(CTX, $1, 0); }
		|	a_expr IS NOT NULL_P
				{ $$ = sp_null_test(CTX, $1, 1); }
		|	a_expr ISNULL
				{ $$ = sp_null_test(CTX, $1, 0); }
		|	a_expr NOTNULL
				{ $$ = sp_null_test(CTX, $1, 1); }
		|	a_expr IS TRUE_P
				{ $$ = sp_boolean_test(CTX, $1, SP_IS_TRUE); }
		|	a_expr IS NOT TRUE_P
				{ $$ = sp_boolean_test(CTX, $1, SP_IS_NOT_TRUE); }
		|	a_expr IS FALSE_P
				{ $$ = sp_boolean_test(CTX, $1, SP_IS_FALSE); }
		|	a_expr IS NOT FALSE_P
				{ $$ = sp_boolean_test(CTX, $1, SP_IS_NOT_FALSE); }
		|	a_expr IS UNKNOWN
				{ $$ = sp_boolean_test(CTX, $1, SP_IS_UNKNOWN); }
		|	a_expr IS NOT UNKNOWN
				{ $$ = sp_boolean_test(CTX, $1, SP_IS_NOT_UNKNOWN); }
		|	a_expr '=' a_expr		{ $$ = OPEXPR("=", $1, $3); }
		|	a_expr NOT_EQUALS a_expr	{ $$ = OPEXPR("<>", $1, $3); }
		|	a_expr '<' a_expr		{ $$ = OPEXPR("<", $1, $3); }
		|	a_expr '>' a_expr		{ $$ = OPEXPR(">", $1, $3); }
		|	a_expr LESS_EQUALS a_expr	{ $$ = OPEXPR("<=", $1, $3); }
		|	a_expr GREATER_EQUALS a_expr	{ $$ = OPEXPR(">=", $1, $3); }
		|	a_expr BETWEEN b_expr AND b_expr %prec BETWEEN
				{ $$ = sp_a_expr(CTX, SP_AEXPR_BETWEEN, NULL, $1,
								 sp_values_row(CTX, L2($3, $5))); }
		|	a_expr NOT BETWEEN b_expr AND b_expr %prec BETWEEN
				{ $$ = sp_a_expr(CTX, SP_AEXPR_NOT_BETWEEN, NULL, $1,
								 sp_values_row(CTX, L2($4, $6))); }
		|	a_expr IN_P '(' expr_list ')' %prec IN_P
				{ $$ = sp_a_expr(CTX, SP_AEXPR_IN, NULL, $1,
								 sp_values_row(CTX, $4)); }
		|	a_expr NOT IN_P '(' expr_list ')' %prec IN_P
				{ $$ = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, $1,
								 sp_values_row(CTX, $5)); }
		|	a_expr IN_P '(' select_stmt ')' %prec IN_P
				{ $$ = sp_a_expr(CTX, SP_AEXPR_IN, NULL, $1,
						sp_sublink(CTX, SP_SUBLINK_ANY, $1, $4)); }
		|	a_expr NOT IN_P '(' select_stmt ')' %prec IN_P
				{ $$ = sp_a_expr(CTX, SP_AEXPR_NOT_IN, NULL, $1,
						sp_sublink(CTX, SP_SUBLINK_ALL, $1, $5)); }
		|	a_expr LIKE a_expr
				{ $$ = sp_a_expr(CTX, SP_AEXPR_LIKE, NULL, $1, $3); }
		|	a_expr NOT LIKE a_expr
				{ $$ = sp_a_expr(CTX, SP_AEXPR_NOT_LIKE, NULL, $1, $4); }
		|	a_expr ILIKE a_expr
				{ $$ = sp_a_expr(CTX, SP_AEXPR_ILIKE, NULL, $1, $3); }
		|	a_expr NOT ILIKE a_expr
				{ $$ = sp_a_expr(CTX, SP_AEXPR_NOT_ILIKE, NULL, $1, $4); }
		|	a_expr qual_Op a_expr %prec Op
				{ $$ = OPEXPR($2, $1, $3); }
		|	a_expr '+' a_expr		{ $$ = OPEXPR("+", $1, $3); }
		|	a_expr '-' a_expr		{ $$ = OPEXPR("-", $1, $3); }
		|	a_expr '*' a_expr		{ $$ = OPEXPR("*", $1, $3); }
		|	a_expr '/' a_expr		{ $$ = OPEXPR("/", $1, $3); }
		|	a_expr '%' a_expr		{ $$ = OPEXPR("%", $1, $3); }
		|	a_expr '^' a_expr		{ $$ = OPEXPR("^", $1, $3); }
		|	'-' a_expr %prec UMINUS
				{
					if ($2 && 0) { /* folded in analysis */ }
					$$ = OPEXPR("-", NULL, $2);
				}
		|	'+' a_expr %prec UMINUS	{ $$ = $2; }
		|	a_expr TYPECAST typename
				{ $$ = sp_type_cast(CTX, $1, $3); }
		|	a_expr COLLATE qual_ColId
				{ $$ = sp_collate_clause(CTX, $1, $3); }
		;

/* qual_ColId: possibly schema-qualified collation name, as psql's
 * catalog queries write it (COLLATE pg_catalog.default). DEFAULT is
 * not a ColId in this reduced grammar, so it is admitted explicitly
 * here (in PostgreSQL "default" is an unreserved keyword). */
qual_ColId:
			ColId				{ $$ = S1($1); }
		|	ColId '.' ColId		{ $$ = S2($1, $3); }
		|	DEFAULT				{ $$ = S1("default"); }
		|	ColId '.' DEFAULT	{ $$ = S2($1, "default"); }
		;

/* b_expr: like a_expr but no top-level AND/OR/NOT/IS (for DEFAULT). */
b_expr:
			primary_expr
		|	b_expr '=' b_expr		{ $$ = OPEXPR("=", $1, $3); }
		|	b_expr NOT_EQUALS b_expr	{ $$ = OPEXPR("<>", $1, $3); }
		|	b_expr '<' b_expr		{ $$ = OPEXPR("<", $1, $3); }
		|	b_expr '>' b_expr		{ $$ = OPEXPR(">", $1, $3); }
		|	b_expr LESS_EQUALS b_expr	{ $$ = OPEXPR("<=", $1, $3); }
		|	b_expr GREATER_EQUALS b_expr	{ $$ = OPEXPR(">=", $1, $3); }
		|	b_expr qual_Op b_expr %prec Op	{ $$ = OPEXPR($2, $1, $3); }
		|	b_expr '+' b_expr		{ $$ = OPEXPR("+", $1, $3); }
		|	b_expr '-' b_expr		{ $$ = OPEXPR("-", $1, $3); }
		|	b_expr '*' b_expr		{ $$ = OPEXPR("*", $1, $3); }
		|	b_expr '/' b_expr		{ $$ = OPEXPR("/", $1, $3); }
		|	b_expr '%' b_expr		{ $$ = OPEXPR("%", $1, $3); }
		|	b_expr '^' b_expr		{ $$ = OPEXPR("^", $1, $3); }
		|	'-' b_expr %prec UMINUS	{ $$ = OPEXPR("-", NULL, $2); }
		|	'+' b_expr %prec UMINUS	{ $$ = $2; }
		|	b_expr TYPECAST typename
				{ $$ = sp_type_cast(CTX, $1, $3); }
		|	b_expr COLLATE qual_ColId
				{ $$ = sp_collate_clause(CTX, $1, $3); }
		;

/* qual_Op: bare operator or OPERATOR(schema.op) / OPERATOR(op), as
 * psql's catalog queries write them (OPERATOR(pg_catalog.~),
 * OPERATOR(pg_catalog.=)). The schema qualifier is accepted and
 * dropped: v1 resolves operators from the compiled-in pg_catalog set
 * only, so a non-pg_catalog qualifier resolves identically (documented
 * simplification). */
qual_Op:
			Op					{ $$ = $1; }
		|	OPERATOR '(' operator_name ')'	{ $$ = $3; }
		|	OPERATOR '(' ColId '.' operator_name ')' { $$ = $5; }
		;

operator_name:
			Op					{ $$ = $1; }
		|	'='					{ $$ = "="; }
		|	'<'					{ $$ = "<"; }
		|	'>'					{ $$ = ">"; }
		|	LESS_EQUALS			{ $$ = "<="; }
		|	GREATER_EQUALS			{ $$ = ">="; }
		|	NOT_EQUALS			{ $$ = "<>"; }
		|	'+'					{ $$ = "+"; }
		|	'-'					{ $$ = "-"; }
		|	'*'					{ $$ = "*"; }
		|	'/'					{ $$ = "/"; }
		|	'%'					{ $$ = "%"; }
		|	'^'					{ $$ = "^"; }
		;

primary_expr:
			primary_expr '[' a_expr ']'
				{ $$ = sp_func_call(CTX, S1("__subscript"), L2($1, $3), 0, 0); }
		|	columnref
		|	ICONST					{ $$ = sp_int_const(CTX, $1); }
		|	FCONST					{ $$ = sp_float_const(CTX, $1); }
		|	SCONST					{ $$ = sp_string_const(CTX, $1); }
		|	TRUE_P					{ $$ = sp_bool_const(CTX, 1); }
		|	FALSE_P					{ $$ = sp_bool_const(CTX, 0); }
		|	NULL_P					{ $$ = sp_null_const(CTX); }
		|	PARAM					{ $$ = sp_param_ref(CTX, (int) $1); }
		|	func_expr
		|	'(' a_expr ')'			{ $$ = $2; }
		|	'(' select_stmt ')'
				{ $$ = sp_sublink(CTX, SP_SUBLINK_SCALAR, NULL, $2); }
		|	EXISTS '(' select_stmt ')'
				{ $$ = sp_sublink(CTX, SP_SUBLINK_EXISTS, NULL, $3); }
		|	case_expr
		|	CAST '(' a_expr AS typename ')'
				{ $$ = sp_type_cast(CTX, $3, $5); }
		|	COALESCE '(' expr_list ')'
				{ $$ = sp_coalesce(CTX, $3); }
		|	NULLIF '(' a_expr ',' a_expr ')'
				{ $$ = sp_a_expr(CTX, SP_AEXPR_NULLIF, NULL, $3, $5); }
		|	CURRENT_TIMESTAMP
				{ $$ = sp_sql_value_function(CTX,
						SP_SVF_CURRENT_TIMESTAMP); }
		|	CURRENT_DATE
				{ $$ = sp_sql_value_function(CTX, SP_SVF_CURRENT_DATE); }
		|	CURRENT_TIME
				{ $$ = sp_sql_value_function(CTX, SP_SVF_CURRENT_TIME); }
		|	LOCALTIMESTAMP
				{ $$ = sp_sql_value_function(CTX, SP_SVF_LOCALTIMESTAMP); }
		|	CURRENT_USER
				{ $$ = sp_sql_value_function(CTX, SP_SVF_CURRENT_USER); }
		|	SESSION_USER
				{ $$ = sp_sql_value_function(CTX, SP_SVF_SESSION_USER); }
		|	USER
				{ $$ = sp_sql_value_function(CTX, SP_SVF_USER); }
		|	TIMESTAMP opt_typmods SCONST
				{ $$ = sp_type_cast(CTX, sp_string_const(CTX, $3),
						sp_type_name(CTX, S1("timestamp"), $2, 0)); }
		|	DATE SCONST
				{ $$ = sp_type_cast(CTX, sp_string_const(CTX, $2),
						sp_type_name(CTX, S1("date"), NULL, 0)); }
		|	TIME opt_typmods SCONST
				{ $$ = sp_type_cast(CTX, sp_string_const(CTX, $3),
						sp_type_name(CTX, S1("time"), $2, 0)); }
		;

columnref:
			ColId
				{ $$ = sp_column_ref(CTX, L1(sp_string(CTX, $1))); }
		|	ColId '.' ColId
				{ $$ = sp_column_ref(CTX,
						L2(sp_string(CTX, $1), sp_string(CTX, $3))); }
		|	ColId '.' '*'
				{ $$ = sp_column_ref(CTX,
						L2(sp_string(CTX, $1), sp_a_star(CTX))); }
		|	ColId '.' ColId '.' ColId
				{ $$ = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, $1),
								   sp_string(CTX, $3)),
								sp_string(CTX, $5))); }
		|	ColId '.' ColId '.' '*'
				{ $$ = sp_column_ref(CTX,
						LAPPEND(L2(sp_string(CTX, $1),
								   sp_string(CTX, $3)),
								sp_a_star(CTX))); }
		;

func_expr:
			func_name '(' opt_func_args ')'
				{ $$ = sp_func_call(CTX, $1, $3, 0, 0); }
		|	func_name '(' select_stmt ')'
				{ $$ = sp_func_call(CTX, $1,
					L1(sp_sublink(CTX, SP_SUBLINK_SCALAR, NULL, $3)), 0, 0); }
		|	func_name '(' '*' ')'
				{ $$ = sp_func_call(CTX, $1, NULL, 1, 0); }
		|	func_name '(' DISTINCT func_args ')'
				{ $$ = sp_func_call(CTX, $1, $4, 0, 1); }
		|	func_name '(' ALL func_args ')'
				{ $$ = sp_func_call(CTX, $1, $4, 0, 0); }
		;

func_name:
			ColId					{ $$ = S1($1); }
		|	ColId '.' ColId			{ $$ = S2($1, $3); }
		;

opt_func_args:
			func_args
		|	/* EMPTY */				{ $$ = NULL; }
		;

func_args:
			a_expr						{ $$ = L1($1); }
		|	func_args ',' a_expr		{ $$ = LAPPEND($1, $3); }
		;

case_expr:
			CASE a_expr case_when_list opt_case_else END
				{ $$ = sp_case_expr(CTX, $2, $3, $4); }
		|	CASE case_when_list opt_case_else END
				{ $$ = sp_case_expr(CTX, NULL, $2, $3); }
		;

case_when_list:
			WHEN a_expr THEN a_expr
				{ $$ = L1(sp_case_when(CTX, $2, $4)); }
		|	case_when_list WHEN a_expr THEN a_expr
				{ $$ = LAPPEND($1, sp_case_when(CTX, $3, $5)); }
		;

opt_case_else:
			ELSE a_expr				{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

/*****************************************************************************
 * Type names
 *****************************************************************************/

typename:
			generic_typename
		|	INT opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("int4"), NULL, $2); }
		|	INTEGER opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("int4"), NULL, $2); }
		|	SMALLINT opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("int2"), NULL, $2); }
		|	BIGINT opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("int8"), NULL, $2); }
		|	REAL opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("float4"), NULL, $2); }
		|	DOUBLE PRECISION opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("float8"), NULL, $3); }
		|	FLOAT opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("float8"), $2, $3); }
		|	BOOLEAN opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("bool"), NULL, $2); }
		|	CHAR opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("bpchar"), $2, $3); }
		|	CHARACTER opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("bpchar"), $2, $3); }
		|	CHARACTER VARYING opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("varchar"), $3, $4); }
		|	VARCHAR opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("varchar"), $2, $3); }
		|	TEXT opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("text"), NULL, $2); }
		|	TIMESTAMP opt_typmods opt_tz opt_array_bounds
				{ $$ = sp_type_name(CTX,
						S1($3 ? "timestamptz" : "timestamp"), $2, $4); }
		|	TIMESTAMPTZ opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("timestamptz"), $2, $3); }
		|	DATE opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("date"), NULL, $2); }
		|	TIME opt_typmods opt_tz opt_array_bounds
				{ $$ = sp_type_name(CTX,
						S1($3 ? "timetz" : "time"), $2, $4); }
		;

generic_typename:
			IDENT opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1($1), $2, $3); }
		|	IDENT '.' ColId opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S2($1, $3), $4, $5); }
		|	INT2 opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("int2"), NULL, $2); }
		|	INT4 opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("int4"), NULL, $2); }
		|	INT8 opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("int8"), NULL, $2); }
		|	BOOL opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("bool"), NULL, $2); }
		|	NUMERIC opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("numeric"), $2, $3); }
		|	DECIMAL opt_typmods opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("numeric"), $2, $3); }
		|	SERIAL opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("serial"), NULL, $2); }
		|	BIGSERIAL opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("bigserial"), NULL, $2); }
		|	SMALLSERIAL opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("smallserial"), NULL, $2); }
		|	BYTEA opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("bytea"), NULL, $2); }
		|	UUID opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("uuid"), NULL, $2); }
		|	JSON opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("json"), NULL, $2); }
		|	JSONB opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("jsonb"), NULL, $2); }
		|	MONEY opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("money"), NULL, $2); }
		|	NAME opt_array_bounds
				{ $$ = sp_type_name(CTX, S1("name"), NULL, $2); }
		;

opt_tz:
			WITH TIME ZONE			{ $$ = 1; }
		|	WITHOUT TIME ZONE		{ $$ = 0; }
		|	/* EMPTY */				{ $$ = 0; }
		;

opt_typmods:
			'(' typmod_list ')'		{ $$ = $2; }
		|	/* EMPTY */				{ $$ = NULL; }
		;

typmod_list:
			signed_iconst
				{ $$ = L1(sp_int_const(CTX, $1)); }
		|	typmod_list ',' signed_iconst
				{ $$ = LAPPEND($1, sp_int_const(CTX, $3)); }
		;

opt_array_bounds:
			opt_array_bounds '[' ']'
				{ $$ = $1 + 1; }
		|	opt_array_bounds '[' ICONST ']'
				{ $$ = $1 + 1; }
		|	/* EMPTY */				{ $$ = 0; }
		;

/*****************************************************************************
 * Names
 *****************************************************************************/

column_list:
			ColId						{ $$ = S1($1); }
		|	column_list ',' ColId		{ $$ = SAPPEND($1, $3); }
		;

ColId:
			IDENT					{ $$ = $1; }
		|	col_name_keyword
		;

col_name_keyword:
			/* generated below */
			INT						{ $$ = "int"; }
		|	INTEGER { $$ = "integer"; }
		|	BIGINT { $$ = "bigint"; }
		|	SMALLINT { $$ = "smallint"; }
		|	INT2 { $$ = "int2"; }
		|	INT4 { $$ = "int4"; }
		|	INT8 { $$ = "int8"; }
		|	REAL { $$ = "real"; }
		|	DOUBLE { $$ = "double"; }
		|	PRECISION { $$ = "precision"; }
		|	FLOAT { $$ = "float"; }
		|	VARCHAR { $$ = "varchar"; }
		|	CHAR { $$ = "char"; }
		|	CHARACTER { $$ = "character"; }
		|	VARYING { $$ = "varying"; }
		|	TEXT { $$ = "text"; }
		|	BOOLEAN { $$ = "boolean"; }
		|	BOOL { $$ = "bool"; }
		|	TIMESTAMP { $$ = "timestamp"; }
		|	TIMESTAMPTZ { $$ = "timestamptz"; }
		|	DATE { $$ = "date"; }
		|	TIME { $$ = "time"; }
		|	ZONE { $$ = "zone"; }
		|	OWNER { $$ = "owner"; }
		|	TEMPLATE { $$ = "template"; }
		|	ENCODING { $$ = "encoding"; }
		|	FREEZE { $$ = "freeze"; }
		|	FORMAT { $$ = "format"; }
		|	CSV { $$ = "csv"; }
		|	HEADER { $$ = "header"; }
		|	DELIMITER { $$ = "delimiter"; }
		|	QUOTE { $$ = "quote"; }
		|	ESCAPE { $$ = "escape"; }
		|	STDIN { $$ = "stdin"; }
		|	STDOUT { $$ = "stdout"; }
		|	ISOLATION { $$ = "isolation"; }
		|	LEVEL { $$ = "level"; }
		|	READ { $$ = "read"; }
		|	COMMITTED { $$ = "committed"; }
		|	REPEATABLE { $$ = "repeatable"; }
		|	SERIALIZABLE { $$ = "serializable"; }
		|	UNCOMMITTED { $$ = "uncommitted"; }
		|	VERBOSE { $$ = "verbose"; }
		|	IDENTITY { $$ = "identity"; }
		|	RESTART { $$ = "restart"; }
		|	CASCADE { $$ = "cascade"; }
		|	RESTRICT { $$ = "restrict"; }
		|	OFF { $$ = "off"; }
		|	ONLY { $$ = "only"; }
		|	COLUMN { $$ = "column"; }
		|	COLLATE { $$ = "collate"; }
		|	FILLFACTOR { $$ = "fillfactor"; }
		|	BINARY { $$ = "binary"; }
		|	FORCE { $$ = "force"; }
		|	NULLS { $$ = "nulls"; }
		|	DEFERRABLE { $$ = "deferrable"; }
		|	PLANS { $$ = "plans"; }
		|	SEQUENCES { $$ = "sequences"; }
		|	COSTS { $$ = "costs"; }
		|	BUFFERS { $$ = "buffers"; }
		|	SUMMARY { $$ = "summary"; }
		|	SETTINGS { $$ = "settings"; }
		|	WAL { $$ = "wal"; }
		|	GENERIC_PLAN { $$ = "generic_plan"; }
		|	MEMORY { $$ = "memory"; }
		|	SERIAL { $$ = "serial"; }
		|	BIGSERIAL { $$ = "bigserial"; }
		|	SMALLSERIAL { $$ = "smallserial"; }
		|	NUMERIC { $$ = "numeric"; }
		|	DECIMAL { $$ = "decimal"; }
		|	MONEY { $$ = "money"; }
		|	BYTEA { $$ = "bytea"; }
		|	UUID { $$ = "uuid"; }
		|	JSON { $$ = "json"; }
		|	JSONB { $$ = "jsonb"; }
		|	NAME { $$ = "name"; }
		|	VALUE { $$ = "value"; }
		|	TYPE { $$ = "type"; }
		|	BTREE { $$ = "btree"; }
		|	METHOD { $$ = "method"; }
		|	CONNECTION { $$ = "connection"; }
		|	OIDS { $$ = "oids"; }
		|	WRITE { $$ = "write"; }
		;

%%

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
