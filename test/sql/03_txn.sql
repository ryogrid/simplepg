-- Transactions: begin/commit/rollback, aborted state.
drop table if exists tx1;
create table tx1 (a int primary key, b text);
insert into tx1 values (1, 'base');
begin;
insert into tx1 values (2, 'in-txn');
select * from tx1 order by a;
commit;
select * from tx1 order by a;
begin;
insert into tx1 values (3, 'doomed');
delete from tx1 where a = 1;
rollback;
select * from tx1 order by a;
-- Aborted transaction state: commands ignored until rollback (25P02)
begin;
insert into tx1 values (1, 'dup-pk');
select 1;
insert into tx1 values (4, 'never');
rollback;
select * from tx1 order by a;
-- Commit of an aborted transaction rolls back (tag ROLLBACK in PG)
begin;
select 1 / 0;
commit;
select * from tx1 order by a;
-- BEGIN inside a transaction warns and is a no-op in PostgreSQL
begin;
begin;
insert into tx1 values (5, 'five');
commit;
select * from tx1 order by a;
-- COMMIT/ROLLBACK with no transaction in progress warn in PostgreSQL
commit;
rollback;
drop table tx1;
