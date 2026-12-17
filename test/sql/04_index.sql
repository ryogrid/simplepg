-- Indexes: unique enforcement, index scan via EXPLAIN, ADD PRIMARY KEY.
drop table if exists ix1;
create table ix1 (a int, b text, c int);
-- (50 literal rows; generate_series in FROM is not supported yet)
insert into ix1 values
  (1, 'row1', 10),
  (2, 'row2', 20),
  (3, 'row3', 30),
  (4, 'row4', 40),
  (5, 'row5', 50),
  (6, 'row6', 60),
  (7, 'row7', 70),
  (8, 'row8', 80),
  (9, 'row9', 90),
  (10, 'row10', 100),
  (11, 'row11', 110),
  (12, 'row12', 120),
  (13, 'row13', 130),
  (14, 'row14', 140),
  (15, 'row15', 150),
  (16, 'row16', 160),
  (17, 'row17', 170),
  (18, 'row18', 180),
  (19, 'row19', 190),
  (20, 'row20', 200),
  (21, 'row21', 210),
  (22, 'row22', 220),
  (23, 'row23', 230),
  (24, 'row24', 240),
  (25, 'row25', 250),
  (26, 'row26', 260),
  (27, 'row27', 270),
  (28, 'row28', 280),
  (29, 'row29', 290),
  (30, 'row30', 300),
  (31, 'row31', 310),
  (32, 'row32', 320),
  (33, 'row33', 330),
  (34, 'row34', 340),
  (35, 'row35', 350),
  (36, 'row36', 360),
  (37, 'row37', 370),
  (38, 'row38', 380),
  (39, 'row39', 390),
  (40, 'row40', 400),
  (41, 'row41', 410),
  (42, 'row42', 420),
  (43, 'row43', 430),
  (44, 'row44', 440),
  (45, 'row45', 450),
  (46, 'row46', 460),
  (47, 'row47', 470),
  (48, 'row48', 480),
  (49, 'row49', 490),
  (50, 'row50', 500);
create index ix1_a_idx on ix1 (a);
explain select * from ix1 where a = 42;
select * from ix1 where a = 42;
explain select * from ix1 where c = 420;
create unique index ix1_c_idx on ix1 (c);
insert into ix1 values (101, 'dup-c', 420);
select count(*) from ix1;
-- ADD PRIMARY KEY on existing data (the pgbench -i flow)
drop table if exists ix2;
create table ix2 (a int, b text);
insert into ix2 values (2, 'two'), (1, 'one'), (3, 'three');
alter table ix2 add primary key (a);
insert into ix2 values (1, 'dup');
explain select * from ix2 where a = 2;
select * from ix2 order by a;
-- Primary key implies NOT NULL
insert into ix2 values (null, 'null-pk');
drop table ix1;
drop table ix2;
