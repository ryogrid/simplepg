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

-- Real psql 19.0 \d pgbench_accounts query sequence (describe.c
-- describeOneTableDetails), with the table OID psql substitutes
-- written as 'pgbench_accounts'::regclass. Regression: Q2's chained
-- LEFT JOIN (pg_class LEFT JOIN pg_class tc ON reltoastrelid=0,
-- first row unmatched, then LEFT JOIN pg_am) panicked the server
-- (slot width inferred from a previous joined row that did not
-- exist). Q6-Q9 also cover UNION, = ANY(array), ARRAY(subquery),
-- generate_series in FROM, subscript, and string_agg.
create table pgbench_accounts (aid int, bid int, abalance int, filler char(84));
alter table pgbench_accounts add primary key (aid);
insert into pgbench_accounts values (1, 1, 0, 'x');
SELECT n.nspname, c.relname
FROM pg_catalog.pg_class c
     LEFT JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
WHERE c.relname OPERATOR(pg_catalog.~) '^(pgbench_accounts)$' COLLATE pg_catalog.default
  AND pg_catalog.pg_table_is_visible(c.oid)
ORDER BY 1, 2;
SELECT c.relchecks, c.relkind, c.relhasindex, c.relhasrules, c.relhastriggers, c.relrowsecurity, c.relforcerowsecurity, false AS relhasoids, c.relispartition, '', c.reltablespace, CASE WHEN c.reloftype = 0 THEN '' ELSE c.reloftype::pg_catalog.regtype::pg_catalog.text END, c.relpersistence, c.relreplident, am.amname
FROM pg_catalog.pg_class c
 LEFT JOIN pg_catalog.pg_class tc ON (c.reltoastrelid = tc.oid)
 LEFT JOIN pg_catalog.pg_am am ON (c.relam = am.oid)
WHERE c.oid = 'pgbench_accounts'::regclass;
SELECT a.attname,
  pg_catalog.format_type(a.atttypid, a.atttypmod),
  (SELECT pg_catalog.pg_get_expr(d.adbin, d.adrelid, true)
   FROM pg_catalog.pg_attrdef d
   WHERE d.adrelid = a.attrelid AND d.adnum = a.attnum AND a.atthasdef),
  a.attnotnull,
  (SELECT c.collname FROM pg_catalog.pg_collation c, pg_catalog.pg_type t
   WHERE c.oid = a.attcollation AND t.oid = a.atttypid AND a.attcollation <> t.typcollation) AS attcollation,
  a.attidentity,
  a.attgenerated
FROM pg_catalog.pg_attribute a
WHERE a.attrelid = 'pgbench_accounts'::regclass AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;
SELECT c2.relname, i.indisprimary, i.indisunique, i.indisclustered, i.indisvalid, pg_catalog.pg_get_indexdef(i.indexrelid, 0, true),
  pg_catalog.pg_get_constraintdef(con.oid, true), contype, condeferrable, condeferred, i.indisreplident, c2.reltablespace, con.conperiod
FROM pg_catalog.pg_class c, pg_catalog.pg_class c2, pg_catalog.pg_index i
  LEFT JOIN pg_catalog.pg_constraint con ON (conrelid = i.indrelid AND conindid = i.indexrelid AND contype IN ('p','u','x'))
WHERE c.oid = 'pgbench_accounts'::regclass AND c.oid = i.indrelid AND i.indexrelid = c2.oid
ORDER BY i.indisprimary DESC, c2.relname;
SELECT true as sametable, conname,
  pg_catalog.pg_get_constraintdef(r.oid, true) as condef,
  conrelid::pg_catalog.regclass AS ontable
FROM pg_catalog.pg_constraint r
WHERE r.conrelid = 'pgbench_accounts'::regclass AND r.contype = 'f'
     AND conparentid = 0
ORDER BY conname;
SELECT conname, conrelid::pg_catalog.regclass AS ontable,
       pg_catalog.pg_get_constraintdef(oid, true) AS condef
  FROM pg_catalog.pg_constraint c
 WHERE confrelid IN (SELECT pg_catalog.pg_partition_ancestors('pgbench_accounts'::regclass)
                     UNION ALL VALUES ('pgbench_accounts'::regclass::pg_catalog.regclass))
       AND contype = 'f' AND conparentid = 0
ORDER BY conname;
SELECT pol.polname, pol.polpermissive,
  CASE WHEN pol.polroles = '{0}' THEN NULL ELSE pg_catalog.array_to_string(array(select rolname from pg_catalog.pg_roles where oid = any (pol.polroles) order by 1),',') END,
  pg_catalog.pg_get_expr(pol.polqual, pol.polrelid),
  pg_catalog.pg_get_expr(pol.polwithcheck, pol.polrelid),
  CASE pol.polcmd
    WHEN 'r' THEN 'SELECT'
    WHEN 'a' THEN 'INSERT'
    WHEN 'w' THEN 'UPDATE'
    WHEN 'd' THEN 'DELETE'
    END AS cmd
FROM pg_catalog.pg_policy pol
WHERE pol.polrelid = 'pgbench_accounts'::regclass ORDER BY 1;
SELECT oid, stxrelid::pg_catalog.regclass, stxnamespace::pg_catalog.regnamespace::pg_catalog.text AS nsp, stxname,
pg_catalog.pg_get_statisticsobjdef_columns(oid) AS columns,
  'd' = any(stxkind) AS ndist_enabled,
  'f' = any(stxkind) AS deps_enabled,
  'm' = any(stxkind) AS mcv_enabled,
stxstattarget
FROM pg_catalog.pg_statistic_ext
WHERE stxrelid = 'pgbench_accounts'::regclass
ORDER BY nsp, stxname;
SELECT pubname
     , NULL
     , NULL
FROM pg_catalog.pg_publication p
     JOIN pg_catalog.pg_publication_namespace pn ON p.oid = pn.pnpubid
     JOIN pg_catalog.pg_class pc ON pc.relnamespace = pn.pnnspid
WHERE pc.oid ='pgbench_accounts'::regclass and pg_catalog.pg_relation_is_publishable('pgbench_accounts'::regclass)
UNION
SELECT pubname
     , pg_catalog.pg_get_expr(pr.prqual, c.oid)
     , (CASE WHEN pr.prattrs IS NOT NULL THEN
         (SELECT pg_catalog.string_agg(attname, ', ')
           FROM pg_catalog.generate_series(0, pg_catalog.array_upper(pr.prattrs::pg_catalog.int2[], 1)) s,
                pg_catalog.pg_attribute
          WHERE attrelid = pr.prrelid AND attnum = prattrs[s])
        ELSE NULL END) 
FROM pg_catalog.pg_publication p
     JOIN pg_catalog.pg_publication_rel pr ON p.oid = pr.prpubid
     JOIN pg_catalog.pg_class c ON c.oid = pr.prrelid
WHERE pr.prrelid = 'pgbench_accounts'::regclass
 AND NOT pr.prexcept
UNION
SELECT pubname
     , NULL
     , NULL
FROM pg_catalog.pg_publication p
WHERE p.puballtables AND pg_catalog.pg_relation_is_publishable('pgbench_accounts'::regclass)
     AND NOT EXISTS (
     SELECT 1
     FROM pg_catalog.pg_publication_rel pr
     WHERE pr.prpubid = p.oid AND
     (pr.prrelid = 'pgbench_accounts'::regclass OR pr.prrelid = pg_catalog.pg_partition_root('pgbench_accounts'::regclass)))
ORDER BY 1;
SELECT pubname
FROM pg_catalog.pg_publication p
JOIN pg_catalog.pg_publication_rel pr ON p.oid = pr.prpubid
WHERE (pr.prrelid = 'pgbench_accounts'::regclass OR pr.prrelid = pg_catalog.pg_partition_root('pgbench_accounts'::regclass))
AND pr.prexcept
ORDER BY 1;
SELECT c.oid::pg_catalog.regclass
FROM pg_catalog.pg_class c, pg_catalog.pg_inherits i
WHERE c.oid = i.inhparent AND i.inhrelid = 'pgbench_accounts'::regclass
  AND c.relkind != 'p' AND c.relkind != 'I'
ORDER BY inhseqno;
SELECT c.oid::pg_catalog.regclass, c.relkind, inhdetachpending, pg_catalog.pg_get_expr(c.relpartbound, c.oid)
FROM pg_catalog.pg_class c, pg_catalog.pg_inherits i
WHERE c.oid = i.inhrelid AND i.inhparent = 'pgbench_accounts'::regclass
ORDER BY pg_catalog.pg_get_expr(c.relpartbound, c.oid) = 'DEFAULT', c.oid::pg_catalog.regclass::pg_catalog.text;
select 'd' = any('{d,f}'), 'x' = any('{d,f}'), 0 = any('{0}');
select x from generate_series(1, 3) s(x);
select string_agg(attname, ', ') from (select 'a' as attname union all select 'b') t;
select 1 union select 1 union all select 2 order by 1;
drop table pgbench_accounts;
