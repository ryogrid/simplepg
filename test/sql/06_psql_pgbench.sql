-- psql/pgbench acceptance surface: regclass input, catalog queries
-- shaped like psql \dt / \d, OPERATOR(pg_catalog.~), scalar functions.
drop table if exists pgbench_branches;
create table pgbench_branches (bid int primary key, bbalance int, filler char(88));
-- regclass: name, qualified name, numeric OID, unknown name (42P01).
select 'pgbench_branches'::regclass;
select 'public.pgbench_branches'::regclass, 'pg_catalog.pg_class'::regclass;
select 'nosuch_table'::regclass;
-- pgbench -i relkind probe shape (parameter form covered by wire tests).
select relkind from pg_catalog.pg_class where oid = 'pgbench_branches'::regclass;
select 'integer'::regtype, 'varchar'::regtype;
select 'nosuchtype'::regtype;
-- Scalar functions psql/pgbench use.
select chr(65), ascii('A'), repeat('ab', 3), pg_typeof(1), pg_typeof('x'::text);
select format_type(1043, 14), format_type(1042, 92), format_type(23, -1);
select current_database(), current_schema(), current_user;
select pg_get_userbyid(10), obj_description(1259, 'pg_class');
select pg_table_is_visible('pgbench_branches'::regclass),
       has_table_privilege('pgbench_branches'::regclass, 'select');
-- Regex operators, bare and OPERATOR()-qualified.
select 'abc' ~ '^a', 'abc' ~* '^A', 'abc' !~ '^b', 'abc' !~* '^B';
select 'abc' OPERATOR(pg_catalog.~) '^a.c$',
       'abc' OPERATOR(pg_catalog.=) 'abc';
select relname from pg_catalog.pg_class
 where relname OPERATOR(pg_catalog.~) '^(pgbench_branches)$';
-- psql \dt shape: LEFT JOIN + CASE + pg_get_userbyid.
select n.nspname as "Schema", c.relname as "Name",
       case c.relkind when 'r' then 'table' when 'i' then 'index' end as "Type",
       pg_catalog.pg_get_userbyid(c.relowner) as "Owner"
  from pg_catalog.pg_class c
  left join pg_catalog.pg_namespace n on n.oid = c.relnamespace
 where c.relkind in ('r', 'p', '') and n.nspname <> 'pg_catalog'
   and n.nspname !~ '^pg_toast' and n.nspname <> 'information_schema'
   and pg_catalog.pg_table_is_visible(c.oid)
 order by 1, 2;
-- psql \d columns shape: format_type + correlated scalar subqueries.
select a.attname, pg_catalog.format_type(a.atttypid, a.atttypmod), a.attnotnull,
       (select pg_catalog.pg_get_expr(d.adbin, d.adrelid, true)
          from pg_catalog.pg_attrdef d
         where d.adrelid = a.attrelid and d.adnum = a.attnum and a.atthasdef)
  from pg_catalog.pg_attribute a
 where a.attrelid = 'pgbench_branches'::regclass and a.attnum > 0
   and not a.attisdropped
 order by a.attnum;
-- psql \d indexes shape: pg_get_indexdef / pg_get_constraintdef.
select c2.relname, i.indisprimary, i.indisunique,
       pg_catalog.pg_get_indexdef(i.indexrelid, 0, true),
       pg_catalog.pg_get_constraintdef(con.oid, true)
  from pg_catalog.pg_class c, pg_catalog.pg_class c2, pg_catalog.pg_index i
  left join pg_catalog.pg_constraint con
    on (conrelid = i.indrelid and conindid = i.indexrelid
        and contype in ('p', 'u', 'x'))
 where c.oid = 'pgbench_branches'::regclass and c.oid = i.indrelid
   and i.indexrelid = c2.oid
 order by i.indisprimary desc, c2.relname;
drop table pgbench_branches;
-- COLLATE postfix (psql \d relkind filter shape): default/C/POSIX are
-- no-ops in v1; unknown collations error.
select 't' operator(pg_catalog.~) '^(t)$' collate pg_catalog.default;
select 'abc' collate "C", 'abc' collate "POSIX", 'abc' collate default;
select 'abc' collate en_us;
select 'abc' collate ucs_basic;
select 1 collate "C";
