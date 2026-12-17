-- Basic DDL/DML: create, insert, select, update, delete.
drop table if exists t1;
create table t1 (a int primary key, b text, c int);
insert into t1 values (1, 'one', 10), (2, 'two', 20), (3, 'three', 30);
select * from t1 order by a;
select a, b from t1 where c >= 20 order by a;
select a from t1 where b = 'two';
update t1 set c = c + 5 where a = 2;
select * from t1 order by a;
update t1 set b = 'ONE' where a = 1 returning a, b;
delete from t1 where a = 3;
select * from t1 order by a;
delete from t1 where a = 99;
insert into t1 (a, b) values (4, 'four');
select a, b, c, c is null from t1 order by a;
select count(*) from t1;
-- Error cases
insert into t1 values (1, 'dup', 0);
select * from nosuch_table;
select nosuch_col from t1;
insert into t1 values ('notanint', 'x', 1);
drop table t1;
select * from t1;
