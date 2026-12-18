-- Type I/O, casts, operators, and input errors.
-- Integer arithmetic and overflow
select 1 + 2, 7 - 10, 6 * 7, 7 / 2, 7 % 3, -5;
select 2147483647 + 1;
select 9223372036854775807::bigint;
select 1 / 0;
-- Floats (numeric is deferred per decision D5, so 1.5 is float8)
select 1.5 + 2.25, 3::float8 / 2, 1.0e10, -0.25;
-- bool::text is 'true'/'false'; bool output in rows is t/f.
select '42'::int + 1, 7::text, 1.5::int, 2.5::int, 't'::bool, true::text;
select 'abc'::int;
-- Float division by zero is IEEE: Infinity/-Infinity/NaN.
select 1.0 / 0, -1.0 / 0, 0.0 / 0;
-- ^ casts numeric operands to float8.
select 2 ^ 10, 9.0 ^ 0.5;
-- Text
select 'a' || 'b', length('hello'), upper('abc'), lower('ABC');
select 'it''s', '' = '', 'abc' < 'abd';
drop table if exists v1;
create table v1 (a varchar(3), b char(5), c text);
insert into v1 values ('xy', 'xy', 'xy');
select a, b, c from v1;
-- length/char_length/octet_length ignore trailing spaces for bpchar only.
select length(a), length(b), length(c) from v1;
select char_length(b), octet_length(b), octet_length(c) from v1;
insert into v1 values ('toolong', 'x', 'x');
insert into v1 values ('x', 'toolong', 'x');
drop table v1;
-- Boolean logic and NULL semantics
select true and false, true or false, not true;
select null and true, null or true, null is null, 1 = null;
select coalesce(null, 'fallback');
-- Timestamp I/O
select '2026-01-02 03:04:05'::timestamp;
select '2026-01-02'::timestamp;
select 'not-a-date'::timestamp;
-- (timestamptz display assumes server timezone UTC, the simplepg default)
drop table if exists ts1;
create table ts1 (a int, t timestamp, z timestamptz);
insert into ts1 values (1, '2026-12-18 10:00:00', '2026-12-18 10:00:00+09');
select * from ts1;
select t < '2027-01-01'::timestamp from ts1;
drop table ts1;
-- bpchar padding: short/empty input pads to the declared length even
-- when it exceeds internal buffer minimums (pgbench COPY sends an
-- empty filler for char(84); regression for spurious 22001).
create table bp1 (a int, filler char(84), big char(200));
insert into bp1 values (1, '', '');
insert into bp1 values (2, 'x', 'y');
select a, length(filler), length(big) from bp1 order by a;
insert into bp1 values (3, 'abc                                                                                   ', '');
select a, filler from bp1 where a = 3;
drop table bp1;
