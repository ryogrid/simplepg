-- Joins, grouping, aggregates, ordering, limit.
drop table if exists dept;
drop table if exists emp;
create table dept (id int primary key, name text);
create table emp (id int primary key, dept_id int, name text, salary int);
insert into dept values (1, 'eng'), (2, 'sales'), (3, 'empty');
insert into emp values
  (1, 1, 'alice', 100), (2, 1, 'bob', 90), (3, 2, 'carol', 80),
  (4, 2, 'dave', 70), (5, null, 'erin', 60);
select e.name, d.name from emp e join dept d on e.dept_id = d.id
  order by e.id;
-- LEFT JOIN via the direct executor-plan path (nestloop); erin has
-- NULL dept. RIGHT/FULL JOIN and outer join + aggregates still 0A000.
select e.name, d.name from emp e left join dept d on e.dept_id = d.id
  order by e.id;
select d.name, count(e.id), sum(e.salary) from dept d
  join emp e on e.dept_id = d.id group by d.name order by d.name;
select dept_id, count(*), min(salary), max(salary), sum(salary)
  from emp group by dept_id order by dept_id;
-- DEVIATION: PostgreSQL avg(int) returns numeric (85.0000000000000000);
-- numeric is deferred (D5) so simplepg returns a float/integer value.
select avg(salary) from emp;
select dept_id, count(*) from emp group by dept_id
  having count(*) > 1 order by dept_id;
select name from emp order by salary desc limit 2;
select name from emp order by salary desc limit 2 offset 2;
select distinct dept_id from emp order by dept_id;
select name from emp where dept_id in (1, 2) and salary >= 90 order by id;
select name, case when salary >= 90 then 'high' else 'low' end
  from emp order by id;
select count(*) from emp where name like 'a%';
drop table emp;
drop table dept;
