-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_zdomain.vhd -- trace_domain with compression: the same ports, ring and host.  VHDL-2008, no vendor cells.
--
--   u : entity work.trace_zdomain generic map (W => 36, DEPTH => 1024, ID => x"00000001") port map ( ... as trace_domain ... )
--
-- The buffer holds, for each row, which bytes have changed and those bytes; equal rows, rows that repeat an earlier
-- stretch of the last 512, and clocks without a row are counted.  It takes a row every clock, whatever is in it: what
-- does not compress costs depth, never rows.  Rows are padded to 4, 8, 16 or 32 bytes (W at most 256); a word of the
-- buffer is 11 bytes wider than that (12 for 32).  DEPTH words, a power of two, 512 .. 16384.  Beside it stand the 512 rows of
-- history and a table of 512 x 16.  The trigger is loaded: see host/trigger.py.  Clock constraints as for trace_domain.
-- needs trace_pkg.vhd
-- needs trace_nano.vhd
-- needs trace_ram.vhd

-- THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
-- them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_squeeze_n16 is
  port (
    ck : in std_logic;
    b : in unsigned(127 downto 0);
    v : in unsigned(15 downto 0);
    t : in unsigned(1 downto 0);
    o : out unsigned(127 downto 0) := (others => '0');
    n : out unsigned(4 downto 0) := (others => '0');
    ot : out unsigned(1 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_squeeze_n16 is
  signal x : unsigned(15 downto 0) := (others => '0');
  signal c : unsigned(1 downto 0) := (others => '0');
  signal x_1 : unsigned(15 downto 0) := (others => '0');   -- x$1
  signal c_1 : unsigned(1 downto 0) := (others => '0');   -- c$1
  signal x_2 : unsigned(15 downto 0) := (others => '0');   -- x$2
  signal c_2 : unsigned(1 downto 0) := (others => '0');   -- c$2
  signal x_3 : unsigned(15 downto 0) := (others => '0');   -- x$3
  signal c_3 : unsigned(1 downto 0) := (others => '0');   -- c$3
  signal x_4 : unsigned(15 downto 0) := (others => '0');   -- x$4
  signal c_4 : unsigned(1 downto 0) := (others => '0');   -- c$4
  signal x_5 : unsigned(15 downto 0) := (others => '0');   -- x$5
  signal c_5 : unsigned(1 downto 0) := (others => '0');   -- c$5
  signal x_6 : unsigned(15 downto 0) := (others => '0');   -- x$6
  signal c_6 : unsigned(1 downto 0) := (others => '0');   -- c$6
  signal x_7 : unsigned(15 downto 0) := (others => '0');   -- x$7
  signal c_7 : unsigned(1 downto 0) := (others => '0');   -- c$7
  signal st : unsigned(1 downto 0) := (others => '0');
  signal x_8 : unsigned(31 downto 0) := (others => '0');   -- x$8
  signal c_8 : unsigned(2 downto 0) := (others => '0');   -- c$8
  signal x_9 : unsigned(31 downto 0) := (others => '0');   -- x$9
  signal c_9 : unsigned(2 downto 0) := (others => '0');   -- c$9
  signal x_10 : unsigned(31 downto 0) := (others => '0');   -- x$10
  signal c_10 : unsigned(2 downto 0) := (others => '0');   -- c$10
  signal x_11 : unsigned(31 downto 0) := (others => '0');   -- x$11
  signal c_11 : unsigned(2 downto 0) := (others => '0');   -- c$11
  signal st_1 : unsigned(1 downto 0) := (others => '0');   -- st$1
  signal x_12 : unsigned(63 downto 0) := (others => '0');   -- x$12
  signal c_12 : unsigned(3 downto 0) := (others => '0');   -- c$12
  signal x_13 : unsigned(63 downto 0) := (others => '0');   -- x$13
  signal c_13 : unsigned(3 downto 0) := (others => '0');   -- c$13
  signal st_2 : unsigned(1 downto 0) := (others => '0');   -- st$2
  signal r : unsigned(31 downto 0);
  signal r_1 : unsigned(31 downto 0);
  signal r_2 : unsigned(31 downto 0);
  signal r_3 : unsigned(31 downto 0);
  signal r_4 : unsigned(63 downto 0);
  signal r_5 : unsigned(63 downto 0);
  signal r_6 : unsigned(63 downto 0);
  signal r_7 : unsigned(63 downto 0);
  signal r_8 : unsigned(127 downto 0);
  signal r_9 : unsigned(127 downto 0);
  signal r_10 : unsigned(127 downto 0);
begin

  r <= sel(c(0) = '1', to_unsigned(0, 8) & x_1 & to_unsigned(0, 8), to_unsigned(0, 16) & x_1);
  r_1 <= sel(c_2(0) = '1', to_unsigned(0, 8) & x_3 & to_unsigned(0, 8), to_unsigned(0, 16) & x_3);
  r_2 <= sel(c_4(0) = '1', to_unsigned(0, 8) & x_5 & to_unsigned(0, 8), to_unsigned(0, 16) & x_5);
  r_3 <= sel(c_6(0) = '1', to_unsigned(0, 8) & x_7 & to_unsigned(0, 8), to_unsigned(0, 16) & x_7);
  r_4 <= sel(c_8(0) = '1', to_unsigned(0, 24) & x_9 & to_unsigned(0, 8), to_unsigned(0, 32) & x_9);
  r_5 <= sel(c_8(1) = '1', r_4(47 downto 0) & to_unsigned(0, 16), r_4);
  r_6 <= sel(c_10(0) = '1', to_unsigned(0, 24) & x_11 & to_unsigned(0, 8), to_unsigned(0, 32) & x_11);
  r_7 <= sel(c_10(1) = '1', r_6(47 downto 0) & to_unsigned(0, 16), r_6);
  r_8 <= sel(c_12(0) = '1', to_unsigned(0, 56) & x_13 & to_unsigned(0, 8), to_unsigned(0, 64) & x_13);
  r_9 <= sel(c_12(1) = '1', r_8(111 downto 0) & to_unsigned(0, 16), r_8);
  r_10 <= sel(c_12(2) = '1', r_9(95 downto 0) & to_unsigned(0, 32), r_9);
  process (ck)
  begin
    if rising_edge(ck) then
      x <= unsigned'(to_unsigned(0, 8) & b(7 downto 0)) or sel(v(0) = '1', b(15 downto 8) & to_unsigned(0, 8), to_unsigned(0, 8) & b(15 downto 8));
      c <= to_u(v(0), 2) + to_u(v(1), 2);
      x_1 <= unsigned'(to_unsigned(0, 8) & b(23 downto 16)) or sel(v(2) = '1', b(31 downto 24) & to_unsigned(0, 8), to_unsigned(0, 8) & b(31 downto 24));
      c_1 <= to_u(v(2), 2) + to_u(v(3), 2);
      x_2 <= unsigned'(to_unsigned(0, 8) & b(39 downto 32)) or sel(v(4) = '1', b(47 downto 40) & to_unsigned(0, 8), to_unsigned(0, 8) & b(47 downto 40));
      c_2 <= to_u(v(4), 2) + to_u(v(5), 2);
      x_3 <= unsigned'(to_unsigned(0, 8) & b(55 downto 48)) or sel(v(6) = '1', b(63 downto 56) & to_unsigned(0, 8), to_unsigned(0, 8) & b(63 downto 56));
      c_3 <= to_u(v(6), 2) + to_u(v(7), 2);
      x_4 <= unsigned'(to_unsigned(0, 8) & b(71 downto 64)) or sel(v(8) = '1', b(79 downto 72) & to_unsigned(0, 8), to_unsigned(0, 8) & b(79 downto 72));
      c_4 <= to_u(v(8), 2) + to_u(v(9), 2);
      x_5 <= unsigned'(to_unsigned(0, 8) & b(87 downto 80)) or sel(v(10) = '1', b(95 downto 88) & to_unsigned(0, 8), to_unsigned(0, 8) & b(95 downto 88));
      c_5 <= to_u(v(10), 2) + to_u(v(11), 2);
      x_6 <= unsigned'(to_unsigned(0, 8) & b(103 downto 96)) or sel(v(12) = '1', b(111 downto 104) & to_unsigned(0, 8), to_unsigned(0, 8) & b(111 downto 104));
      c_6 <= to_u(v(12), 2) + to_u(v(13), 2);
      x_7 <= unsigned'(to_unsigned(0, 8) & b(119 downto 112)) or sel(v(14) = '1', b(127 downto 120) & to_unsigned(0, 8), to_unsigned(0, 8) & b(127 downto 120));
      c_7 <= to_u(v(14), 2) + to_u(v(15), 2);
      st <= t;
      x_8 <= unsigned'(to_unsigned(0, 16) & x) or sel(c(1) = '1', r(15 downto 0) & to_unsigned(0, 16), r);
      c_8 <= resize(c, 3) + resize(c_1, 3);
      x_9 <= unsigned'(to_unsigned(0, 16) & x_2) or sel(c_2(1) = '1', r_1(15 downto 0) & to_unsigned(0, 16), r_1);
      c_9 <= resize(c_2, 3) + resize(c_3, 3);
      x_10 <= unsigned'(to_unsigned(0, 16) & x_4) or sel(c_4(1) = '1', r_2(15 downto 0) & to_unsigned(0, 16), r_2);
      c_10 <= resize(c_4, 3) + resize(c_5, 3);
      x_11 <= unsigned'(to_unsigned(0, 16) & x_6) or sel(c_6(1) = '1', r_3(15 downto 0) & to_unsigned(0, 16), r_3);
      c_11 <= resize(c_6, 3) + resize(c_7, 3);
      st_1 <= st;
      x_12 <= unsigned'(to_unsigned(0, 32) & x_8) or sel(c_8(2) = '1', r_5(31 downto 0) & to_unsigned(0, 32), r_5);
      c_12 <= resize(c_8, 4) + resize(c_9, 4);
      x_13 <= unsigned'(to_unsigned(0, 32) & x_10) or sel(c_10(2) = '1', r_7(31 downto 0) & to_unsigned(0, 32), r_7);
      c_13 <= resize(c_10, 4) + resize(c_11, 4);
      st_2 <= st_1;
      o <= unsigned'(to_unsigned(0, 64) & x_12) or sel(c_12(3) = '1', r_10(63 downto 0) & to_unsigned(0, 64), r_10);
      n <= resize(c_12, 5) + resize(c_13, 5);
      ot <= st_2;
    end if;
  end process;
end architecture;

-- THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
-- them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_squeeze_n21 is
  port (
    ck : in std_logic;
    b : in unsigned(167 downto 0);
    v : in unsigned(20 downto 0);
    t : in unsigned(1 downto 0);
    o : out unsigned(167 downto 0) := (others => '0');
    n : out unsigned(4 downto 0) := (others => '0');
    ot : out unsigned(1 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_squeeze_n21 is
  signal x : unsigned(15 downto 0) := (others => '0');
  signal c : unsigned(1 downto 0) := (others => '0');
  signal x_1 : unsigned(15 downto 0) := (others => '0');   -- x$1
  signal c_1 : unsigned(1 downto 0) := (others => '0');   -- c$1
  signal x_2 : unsigned(15 downto 0) := (others => '0');   -- x$2
  signal c_2 : unsigned(1 downto 0) := (others => '0');   -- c$2
  signal x_3 : unsigned(15 downto 0) := (others => '0');   -- x$3
  signal c_3 : unsigned(1 downto 0) := (others => '0');   -- c$3
  signal x_4 : unsigned(15 downto 0) := (others => '0');   -- x$4
  signal c_4 : unsigned(1 downto 0) := (others => '0');   -- c$4
  signal x_5 : unsigned(15 downto 0) := (others => '0');   -- x$5
  signal c_5 : unsigned(1 downto 0) := (others => '0');   -- c$5
  signal x_6 : unsigned(15 downto 0) := (others => '0');   -- x$6
  signal c_6 : unsigned(1 downto 0) := (others => '0');   -- c$6
  signal x_7 : unsigned(15 downto 0) := (others => '0');   -- x$7
  signal c_7 : unsigned(1 downto 0) := (others => '0');   -- c$7
  signal x_8 : unsigned(15 downto 0) := (others => '0');   -- x$8
  signal c_8 : unsigned(1 downto 0) := (others => '0');   -- c$8
  signal x_9 : unsigned(15 downto 0) := (others => '0');   -- x$9
  signal c_9 : unsigned(1 downto 0) := (others => '0');   -- c$9
  signal y : unsigned(7 downto 0) := (others => '0');
  signal c1 : std_logic := '0';
  signal st : unsigned(1 downto 0) := (others => '0');
  signal x_10 : unsigned(31 downto 0) := (others => '0');   -- x$10
  signal c_10 : unsigned(2 downto 0) := (others => '0');   -- c$10
  signal x_11 : unsigned(31 downto 0) := (others => '0');   -- x$11
  signal c_11 : unsigned(2 downto 0) := (others => '0');   -- c$11
  signal x_12 : unsigned(31 downto 0) := (others => '0');   -- x$12
  signal c_12 : unsigned(2 downto 0) := (others => '0');   -- c$12
  signal x_13 : unsigned(31 downto 0) := (others => '0');   -- x$13
  signal c_13 : unsigned(2 downto 0) := (others => '0');   -- c$13
  signal x_14 : unsigned(31 downto 0) := (others => '0');   -- x$14
  signal c_14 : unsigned(2 downto 0) := (others => '0');   -- c$14
  signal y_1 : unsigned(7 downto 0) := (others => '0');   -- y$1
  signal c1_1 : std_logic := '0';   -- c1$1
  signal st_1 : unsigned(1 downto 0) := (others => '0');   -- st$1
  signal x_15 : unsigned(63 downto 0) := (others => '0');   -- x$15
  signal c_15 : unsigned(3 downto 0) := (others => '0');   -- c$15
  signal x_16 : unsigned(63 downto 0) := (others => '0');   -- x$16
  signal c_16 : unsigned(3 downto 0) := (others => '0');   -- c$16
  signal x_17 : unsigned(39 downto 0) := (others => '0');   -- x$17
  signal c_17 : unsigned(2 downto 0) := (others => '0');   -- c$17
  signal st_2 : unsigned(1 downto 0) := (others => '0');   -- st$2
  signal x_18 : unsigned(127 downto 0) := (others => '0');   -- x$18
  signal c_18 : unsigned(4 downto 0) := (others => '0');   -- c$18
  signal y_2 : unsigned(39 downto 0) := (others => '0');   -- y$2
  signal c1_2 : unsigned(2 downto 0) := (others => '0');   -- c1$2
  signal st_3 : unsigned(1 downto 0) := (others => '0');   -- st$3
  signal r : unsigned(31 downto 0);
  signal r_1 : unsigned(31 downto 0);
  signal r_2 : unsigned(31 downto 0);
  signal r_3 : unsigned(31 downto 0);
  signal r_4 : unsigned(31 downto 0);
  signal r_5 : unsigned(63 downto 0);
  signal r_6 : unsigned(63 downto 0);
  signal r_7 : unsigned(63 downto 0);
  signal r_8 : unsigned(63 downto 0);
  signal r_9 : unsigned(39 downto 0);
  signal r_10 : unsigned(39 downto 0);
  signal r_11 : unsigned(127 downto 0);
  signal r_12 : unsigned(127 downto 0);
  signal r_13 : unsigned(127 downto 0);
  signal r_14 : unsigned(167 downto 0);
  signal r_15 : unsigned(167 downto 0);
  signal r_16 : unsigned(167 downto 0);
  signal r_17 : unsigned(167 downto 0);
begin

  r <= sel(c(0) = '1', to_unsigned(0, 8) & x_1 & to_unsigned(0, 8), to_unsigned(0, 16) & x_1);
  r_1 <= sel(c_2(0) = '1', to_unsigned(0, 8) & x_3 & to_unsigned(0, 8), to_unsigned(0, 16) & x_3);
  r_2 <= sel(c_4(0) = '1', to_unsigned(0, 8) & x_5 & to_unsigned(0, 8), to_unsigned(0, 16) & x_5);
  r_3 <= sel(c_6(0) = '1', to_unsigned(0, 8) & x_7 & to_unsigned(0, 8), to_unsigned(0, 16) & x_7);
  r_4 <= sel(c_8(0) = '1', to_unsigned(0, 8) & x_9 & to_unsigned(0, 8), to_unsigned(0, 16) & x_9);
  r_5 <= sel(c_10(0) = '1', to_unsigned(0, 24) & x_11 & to_unsigned(0, 8), to_unsigned(0, 32) & x_11);
  r_6 <= sel(c_10(1) = '1', r_5(47 downto 0) & to_unsigned(0, 16), r_5);
  r_7 <= sel(c_12(0) = '1', to_unsigned(0, 24) & x_13 & to_unsigned(0, 8), to_unsigned(0, 32) & x_13);
  r_8 <= sel(c_12(1) = '1', r_7(47 downto 0) & to_unsigned(0, 16), r_7);
  r_9 <= sel(c_14(0) = '1', to_unsigned(0, 24) & y_1 & to_unsigned(0, 8), to_unsigned(0, 32) & y_1);
  r_10 <= sel(c_14(1) = '1', r_9(23 downto 0) & to_unsigned(0, 16), r_9);
  r_11 <= sel(c_15(0) = '1', to_unsigned(0, 56) & x_16 & to_unsigned(0, 8), to_unsigned(0, 64) & x_16);
  r_12 <= sel(c_15(1) = '1', r_11(111 downto 0) & to_unsigned(0, 16), r_11);
  r_13 <= sel(c_15(2) = '1', r_12(95 downto 0) & to_unsigned(0, 32), r_12);
  r_14 <= sel(c_18(0) = '1', to_unsigned(0, 120) & y_2 & to_unsigned(0, 8), to_unsigned(0, 128) & y_2);
  r_15 <= sel(c_18(1) = '1', r_14(151 downto 0) & to_unsigned(0, 16), r_14);
  r_16 <= sel(c_18(2) = '1', r_15(135 downto 0) & to_unsigned(0, 32), r_15);
  r_17 <= sel(c_18(3) = '1', r_16(103 downto 0) & to_unsigned(0, 64), r_16);
  process (ck)
  begin
    if rising_edge(ck) then
      x <= unsigned'(to_unsigned(0, 8) & b(7 downto 0)) or sel(v(0) = '1', b(15 downto 8) & to_unsigned(0, 8), to_unsigned(0, 8) & b(15 downto 8));
      c <= to_u(v(0), 2) + to_u(v(1), 2);
      x_1 <= unsigned'(to_unsigned(0, 8) & b(23 downto 16)) or sel(v(2) = '1', b(31 downto 24) & to_unsigned(0, 8), to_unsigned(0, 8) & b(31 downto 24));
      c_1 <= to_u(v(2), 2) + to_u(v(3), 2);
      x_2 <= unsigned'(to_unsigned(0, 8) & b(39 downto 32)) or sel(v(4) = '1', b(47 downto 40) & to_unsigned(0, 8), to_unsigned(0, 8) & b(47 downto 40));
      c_2 <= to_u(v(4), 2) + to_u(v(5), 2);
      x_3 <= unsigned'(to_unsigned(0, 8) & b(55 downto 48)) or sel(v(6) = '1', b(63 downto 56) & to_unsigned(0, 8), to_unsigned(0, 8) & b(63 downto 56));
      c_3 <= to_u(v(6), 2) + to_u(v(7), 2);
      x_4 <= unsigned'(to_unsigned(0, 8) & b(71 downto 64)) or sel(v(8) = '1', b(79 downto 72) & to_unsigned(0, 8), to_unsigned(0, 8) & b(79 downto 72));
      c_4 <= to_u(v(8), 2) + to_u(v(9), 2);
      x_5 <= unsigned'(to_unsigned(0, 8) & b(87 downto 80)) or sel(v(10) = '1', b(95 downto 88) & to_unsigned(0, 8), to_unsigned(0, 8) & b(95 downto 88));
      c_5 <= to_u(v(10), 2) + to_u(v(11), 2);
      x_6 <= unsigned'(to_unsigned(0, 8) & b(103 downto 96)) or sel(v(12) = '1', b(111 downto 104) & to_unsigned(0, 8), to_unsigned(0, 8) & b(111 downto 104));
      c_6 <= to_u(v(12), 2) + to_u(v(13), 2);
      x_7 <= unsigned'(to_unsigned(0, 8) & b(119 downto 112)) or sel(v(14) = '1', b(127 downto 120) & to_unsigned(0, 8), to_unsigned(0, 8) & b(127 downto 120));
      c_7 <= to_u(v(14), 2) + to_u(v(15), 2);
      x_8 <= unsigned'(to_unsigned(0, 8) & b(135 downto 128)) or sel(v(16) = '1', b(143 downto 136) & to_unsigned(0, 8), to_unsigned(0, 8) & b(143 downto 136));
      c_8 <= to_u(v(16), 2) + to_u(v(17), 2);
      x_9 <= unsigned'(to_unsigned(0, 8) & b(151 downto 144)) or sel(v(18) = '1', b(159 downto 152) & to_unsigned(0, 8), to_unsigned(0, 8) & b(159 downto 152));
      c_9 <= to_u(v(18), 2) + to_u(v(19), 2);
      y <= b(167 downto 160);
      c1 <= v(20);
      st <= t;
      x_10 <= unsigned'(to_unsigned(0, 16) & x) or sel(c(1) = '1', r(15 downto 0) & to_unsigned(0, 16), r);
      c_10 <= resize(c, 3) + resize(c_1, 3);
      x_11 <= unsigned'(to_unsigned(0, 16) & x_2) or sel(c_2(1) = '1', r_1(15 downto 0) & to_unsigned(0, 16), r_1);
      c_11 <= resize(c_2, 3) + resize(c_3, 3);
      x_12 <= unsigned'(to_unsigned(0, 16) & x_4) or sel(c_4(1) = '1', r_2(15 downto 0) & to_unsigned(0, 16), r_2);
      c_12 <= resize(c_4, 3) + resize(c_5, 3);
      x_13 <= unsigned'(to_unsigned(0, 16) & x_6) or sel(c_6(1) = '1', r_3(15 downto 0) & to_unsigned(0, 16), r_3);
      c_13 <= resize(c_6, 3) + resize(c_7, 3);
      x_14 <= unsigned'(to_unsigned(0, 16) & x_8) or sel(c_8(1) = '1', r_4(15 downto 0) & to_unsigned(0, 16), r_4);
      c_14 <= resize(c_8, 3) + resize(c_9, 3);
      y_1 <= y;
      c1_1 <= c1;
      st_1 <= st;
      x_15 <= unsigned'(to_unsigned(0, 32) & x_10) or sel(c_10(2) = '1', r_6(31 downto 0) & to_unsigned(0, 32), r_6);
      c_15 <= resize(c_10, 4) + resize(c_11, 4);
      x_16 <= unsigned'(to_unsigned(0, 32) & x_12) or sel(c_12(2) = '1', r_8(31 downto 0) & to_unsigned(0, 32), r_8);
      c_16 <= resize(c_12, 4) + resize(c_13, 4);
      x_17 <= unsigned'(to_unsigned(0, 8) & x_14) or sel(c_14(2) = '1', r_10(7 downto 0) & to_unsigned(0, 32), r_10);
      c_17 <= c_14 + to_u(c1_1, 3);
      st_2 <= st_1;
      x_18 <= unsigned'(to_unsigned(0, 64) & x_15) or sel(c_15(3) = '1', r_13(63 downto 0) & to_unsigned(0, 64), r_13);
      c_18 <= resize(c_15, 5) + resize(c_16, 5);
      y_2 <= x_17;
      c1_2 <= c_17;
      st_3 <= st_2;
      o <= unsigned'(to_unsigned(0, 40) & x_18) or sel(c_18(4) = '1', r_17(39 downto 0) & to_unsigned(0, 128), r_17);
      n <= c_18 + resize(c1_2, 5);
      ot <= st_3;
    end if;
  end process;
end architecture;

-- THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
-- them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_squeeze_n30 is
  port (
    ck : in std_logic;
    b : in unsigned(239 downto 0);
    v : in unsigned(29 downto 0);
    t : in unsigned(1 downto 0);
    o : out unsigned(239 downto 0) := (others => '0');
    n : out unsigned(4 downto 0) := (others => '0');
    ot : out unsigned(1 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_squeeze_n30 is
  signal x : unsigned(15 downto 0) := (others => '0');
  signal c : unsigned(1 downto 0) := (others => '0');
  signal x_1 : unsigned(15 downto 0) := (others => '0');   -- x$1
  signal c_1 : unsigned(1 downto 0) := (others => '0');   -- c$1
  signal x_2 : unsigned(15 downto 0) := (others => '0');   -- x$2
  signal c_2 : unsigned(1 downto 0) := (others => '0');   -- c$2
  signal x_3 : unsigned(15 downto 0) := (others => '0');   -- x$3
  signal c_3 : unsigned(1 downto 0) := (others => '0');   -- c$3
  signal x_4 : unsigned(15 downto 0) := (others => '0');   -- x$4
  signal c_4 : unsigned(1 downto 0) := (others => '0');   -- c$4
  signal x_5 : unsigned(15 downto 0) := (others => '0');   -- x$5
  signal c_5 : unsigned(1 downto 0) := (others => '0');   -- c$5
  signal x_6 : unsigned(15 downto 0) := (others => '0');   -- x$6
  signal c_6 : unsigned(1 downto 0) := (others => '0');   -- c$6
  signal x_7 : unsigned(15 downto 0) := (others => '0');   -- x$7
  signal c_7 : unsigned(1 downto 0) := (others => '0');   -- c$7
  signal x_8 : unsigned(15 downto 0) := (others => '0');   -- x$8
  signal c_8 : unsigned(1 downto 0) := (others => '0');   -- c$8
  signal x_9 : unsigned(15 downto 0) := (others => '0');   -- x$9
  signal c_9 : unsigned(1 downto 0) := (others => '0');   -- c$9
  signal x_10 : unsigned(15 downto 0) := (others => '0');   -- x$10
  signal c_10 : unsigned(1 downto 0) := (others => '0');   -- c$10
  signal x_11 : unsigned(15 downto 0) := (others => '0');   -- x$11
  signal c_11 : unsigned(1 downto 0) := (others => '0');   -- c$11
  signal x_12 : unsigned(15 downto 0) := (others => '0');   -- x$12
  signal c_12 : unsigned(1 downto 0) := (others => '0');   -- c$12
  signal x_13 : unsigned(15 downto 0) := (others => '0');   -- x$13
  signal c_13 : unsigned(1 downto 0) := (others => '0');   -- c$13
  signal x_14 : unsigned(15 downto 0) := (others => '0');   -- x$14
  signal c_14 : unsigned(1 downto 0) := (others => '0');   -- c$14
  signal st : unsigned(1 downto 0) := (others => '0');
  signal x_15 : unsigned(31 downto 0) := (others => '0');   -- x$15
  signal c_15 : unsigned(2 downto 0) := (others => '0');   -- c$15
  signal x_16 : unsigned(31 downto 0) := (others => '0');   -- x$16
  signal c_16 : unsigned(2 downto 0) := (others => '0');   -- c$16
  signal x_17 : unsigned(31 downto 0) := (others => '0');   -- x$17
  signal c_17 : unsigned(2 downto 0) := (others => '0');   -- c$17
  signal x_18 : unsigned(31 downto 0) := (others => '0');   -- x$18
  signal c_18 : unsigned(2 downto 0) := (others => '0');   -- c$18
  signal x_19 : unsigned(31 downto 0) := (others => '0');   -- x$19
  signal c_19 : unsigned(2 downto 0) := (others => '0');   -- c$19
  signal x_20 : unsigned(31 downto 0) := (others => '0');   -- x$20
  signal c_20 : unsigned(2 downto 0) := (others => '0');   -- c$20
  signal x_21 : unsigned(31 downto 0) := (others => '0');   -- x$21
  signal c_21 : unsigned(2 downto 0) := (others => '0');   -- c$21
  signal y : unsigned(15 downto 0) := (others => '0');
  signal c1 : unsigned(1 downto 0) := (others => '0');
  signal st_1 : unsigned(1 downto 0) := (others => '0');   -- st$1
  signal x_22 : unsigned(63 downto 0) := (others => '0');   -- x$22
  signal c_22 : unsigned(3 downto 0) := (others => '0');   -- c$22
  signal x_23 : unsigned(63 downto 0) := (others => '0');   -- x$23
  signal c_23 : unsigned(3 downto 0) := (others => '0');   -- c$23
  signal x_24 : unsigned(63 downto 0) := (others => '0');   -- x$24
  signal c_24 : unsigned(3 downto 0) := (others => '0');   -- c$24
  signal x_25 : unsigned(47 downto 0) := (others => '0');   -- x$25
  signal c_25 : unsigned(2 downto 0) := (others => '0');   -- c$25
  signal st_2 : unsigned(1 downto 0) := (others => '0');   -- st$2
  signal x_26 : unsigned(127 downto 0) := (others => '0');   -- x$26
  signal c_26 : unsigned(4 downto 0) := (others => '0');   -- c$26
  signal x_27 : unsigned(111 downto 0) := (others => '0');   -- x$27
  signal c_27 : unsigned(3 downto 0) := (others => '0');   -- c$27
  signal st_3 : unsigned(1 downto 0) := (others => '0');   -- st$3
  signal r : unsigned(31 downto 0);
  signal r_1 : unsigned(31 downto 0);
  signal r_2 : unsigned(31 downto 0);
  signal r_3 : unsigned(31 downto 0);
  signal r_4 : unsigned(31 downto 0);
  signal r_5 : unsigned(31 downto 0);
  signal r_6 : unsigned(31 downto 0);
  signal r_7 : unsigned(63 downto 0);
  signal r_8 : unsigned(63 downto 0);
  signal r_9 : unsigned(63 downto 0);
  signal r_10 : unsigned(63 downto 0);
  signal r_11 : unsigned(63 downto 0);
  signal r_12 : unsigned(63 downto 0);
  signal r_13 : unsigned(47 downto 0);
  signal r_14 : unsigned(47 downto 0);
  signal r_15 : unsigned(127 downto 0);
  signal r_16 : unsigned(127 downto 0);
  signal r_17 : unsigned(127 downto 0);
  signal r_18 : unsigned(111 downto 0);
  signal r_19 : unsigned(111 downto 0);
  signal r_20 : unsigned(111 downto 0);
  signal r_21 : unsigned(239 downto 0);
  signal r_22 : unsigned(239 downto 0);
  signal r_23 : unsigned(239 downto 0);
  signal r_24 : unsigned(239 downto 0);
begin

  r <= sel(c(0) = '1', to_unsigned(0, 8) & x_1 & to_unsigned(0, 8), to_unsigned(0, 16) & x_1);
  r_1 <= sel(c_2(0) = '1', to_unsigned(0, 8) & x_3 & to_unsigned(0, 8), to_unsigned(0, 16) & x_3);
  r_2 <= sel(c_4(0) = '1', to_unsigned(0, 8) & x_5 & to_unsigned(0, 8), to_unsigned(0, 16) & x_5);
  r_3 <= sel(c_6(0) = '1', to_unsigned(0, 8) & x_7 & to_unsigned(0, 8), to_unsigned(0, 16) & x_7);
  r_4 <= sel(c_8(0) = '1', to_unsigned(0, 8) & x_9 & to_unsigned(0, 8), to_unsigned(0, 16) & x_9);
  r_5 <= sel(c_10(0) = '1', to_unsigned(0, 8) & x_11 & to_unsigned(0, 8), to_unsigned(0, 16) & x_11);
  r_6 <= sel(c_12(0) = '1', to_unsigned(0, 8) & x_13 & to_unsigned(0, 8), to_unsigned(0, 16) & x_13);
  r_7 <= sel(c_15(0) = '1', to_unsigned(0, 24) & x_16 & to_unsigned(0, 8), to_unsigned(0, 32) & x_16);
  r_8 <= sel(c_15(1) = '1', r_7(47 downto 0) & to_unsigned(0, 16), r_7);
  r_9 <= sel(c_17(0) = '1', to_unsigned(0, 24) & x_18 & to_unsigned(0, 8), to_unsigned(0, 32) & x_18);
  r_10 <= sel(c_17(1) = '1', r_9(47 downto 0) & to_unsigned(0, 16), r_9);
  r_11 <= sel(c_19(0) = '1', to_unsigned(0, 24) & x_20 & to_unsigned(0, 8), to_unsigned(0, 32) & x_20);
  r_12 <= sel(c_19(1) = '1', r_11(47 downto 0) & to_unsigned(0, 16), r_11);
  r_13 <= sel(c_21(0) = '1', to_unsigned(0, 24) & y & to_unsigned(0, 8), to_unsigned(0, 32) & y);
  r_14 <= sel(c_21(1) = '1', r_13(31 downto 0) & to_unsigned(0, 16), r_13);
  r_15 <= sel(c_22(0) = '1', to_unsigned(0, 56) & x_23 & to_unsigned(0, 8), to_unsigned(0, 64) & x_23);
  r_16 <= sel(c_22(1) = '1', r_15(111 downto 0) & to_unsigned(0, 16), r_15);
  r_17 <= sel(c_22(2) = '1', r_16(95 downto 0) & to_unsigned(0, 32), r_16);
  r_18 <= sel(c_24(0) = '1', to_unsigned(0, 56) & x_25 & to_unsigned(0, 8), to_unsigned(0, 64) & x_25);
  r_19 <= sel(c_24(1) = '1', r_18(95 downto 0) & to_unsigned(0, 16), r_18);
  r_20 <= sel(c_24(2) = '1', r_19(79 downto 0) & to_unsigned(0, 32), r_19);
  r_21 <= sel(c_26(0) = '1', to_unsigned(0, 120) & x_27 & to_unsigned(0, 8), to_unsigned(0, 128) & x_27);
  r_22 <= sel(c_26(1) = '1', r_21(223 downto 0) & to_unsigned(0, 16), r_21);
  r_23 <= sel(c_26(2) = '1', r_22(207 downto 0) & to_unsigned(0, 32), r_22);
  r_24 <= sel(c_26(3) = '1', r_23(175 downto 0) & to_unsigned(0, 64), r_23);
  process (ck)
  begin
    if rising_edge(ck) then
      x <= unsigned'(to_unsigned(0, 8) & b(7 downto 0)) or sel(v(0) = '1', b(15 downto 8) & to_unsigned(0, 8), to_unsigned(0, 8) & b(15 downto 8));
      c <= to_u(v(0), 2) + to_u(v(1), 2);
      x_1 <= unsigned'(to_unsigned(0, 8) & b(23 downto 16)) or sel(v(2) = '1', b(31 downto 24) & to_unsigned(0, 8), to_unsigned(0, 8) & b(31 downto 24));
      c_1 <= to_u(v(2), 2) + to_u(v(3), 2);
      x_2 <= unsigned'(to_unsigned(0, 8) & b(39 downto 32)) or sel(v(4) = '1', b(47 downto 40) & to_unsigned(0, 8), to_unsigned(0, 8) & b(47 downto 40));
      c_2 <= to_u(v(4), 2) + to_u(v(5), 2);
      x_3 <= unsigned'(to_unsigned(0, 8) & b(55 downto 48)) or sel(v(6) = '1', b(63 downto 56) & to_unsigned(0, 8), to_unsigned(0, 8) & b(63 downto 56));
      c_3 <= to_u(v(6), 2) + to_u(v(7), 2);
      x_4 <= unsigned'(to_unsigned(0, 8) & b(71 downto 64)) or sel(v(8) = '1', b(79 downto 72) & to_unsigned(0, 8), to_unsigned(0, 8) & b(79 downto 72));
      c_4 <= to_u(v(8), 2) + to_u(v(9), 2);
      x_5 <= unsigned'(to_unsigned(0, 8) & b(87 downto 80)) or sel(v(10) = '1', b(95 downto 88) & to_unsigned(0, 8), to_unsigned(0, 8) & b(95 downto 88));
      c_5 <= to_u(v(10), 2) + to_u(v(11), 2);
      x_6 <= unsigned'(to_unsigned(0, 8) & b(103 downto 96)) or sel(v(12) = '1', b(111 downto 104) & to_unsigned(0, 8), to_unsigned(0, 8) & b(111 downto 104));
      c_6 <= to_u(v(12), 2) + to_u(v(13), 2);
      x_7 <= unsigned'(to_unsigned(0, 8) & b(119 downto 112)) or sel(v(14) = '1', b(127 downto 120) & to_unsigned(0, 8), to_unsigned(0, 8) & b(127 downto 120));
      c_7 <= to_u(v(14), 2) + to_u(v(15), 2);
      x_8 <= unsigned'(to_unsigned(0, 8) & b(135 downto 128)) or sel(v(16) = '1', b(143 downto 136) & to_unsigned(0, 8), to_unsigned(0, 8) & b(143 downto 136));
      c_8 <= to_u(v(16), 2) + to_u(v(17), 2);
      x_9 <= unsigned'(to_unsigned(0, 8) & b(151 downto 144)) or sel(v(18) = '1', b(159 downto 152) & to_unsigned(0, 8), to_unsigned(0, 8) & b(159 downto 152));
      c_9 <= to_u(v(18), 2) + to_u(v(19), 2);
      x_10 <= unsigned'(to_unsigned(0, 8) & b(167 downto 160)) or sel(v(20) = '1', b(175 downto 168) & to_unsigned(0, 8), to_unsigned(0, 8) & b(175 downto 168));
      c_10 <= to_u(v(20), 2) + to_u(v(21), 2);
      x_11 <= unsigned'(to_unsigned(0, 8) & b(183 downto 176)) or sel(v(22) = '1', b(191 downto 184) & to_unsigned(0, 8), to_unsigned(0, 8) & b(191 downto 184));
      c_11 <= to_u(v(22), 2) + to_u(v(23), 2);
      x_12 <= unsigned'(to_unsigned(0, 8) & b(199 downto 192)) or sel(v(24) = '1', b(207 downto 200) & to_unsigned(0, 8), to_unsigned(0, 8) & b(207 downto 200));
      c_12 <= to_u(v(24), 2) + to_u(v(25), 2);
      x_13 <= unsigned'(to_unsigned(0, 8) & b(215 downto 208)) or sel(v(26) = '1', b(223 downto 216) & to_unsigned(0, 8), to_unsigned(0, 8) & b(223 downto 216));
      c_13 <= to_u(v(26), 2) + to_u(v(27), 2);
      x_14 <= unsigned'(to_unsigned(0, 8) & b(231 downto 224)) or sel(v(28) = '1', b(239 downto 232) & to_unsigned(0, 8), to_unsigned(0, 8) & b(239 downto 232));
      c_14 <= to_u(v(28), 2) + to_u(v(29), 2);
      st <= t;
      x_15 <= unsigned'(to_unsigned(0, 16) & x) or sel(c(1) = '1', r(15 downto 0) & to_unsigned(0, 16), r);
      c_15 <= resize(c, 3) + resize(c_1, 3);
      x_16 <= unsigned'(to_unsigned(0, 16) & x_2) or sel(c_2(1) = '1', r_1(15 downto 0) & to_unsigned(0, 16), r_1);
      c_16 <= resize(c_2, 3) + resize(c_3, 3);
      x_17 <= unsigned'(to_unsigned(0, 16) & x_4) or sel(c_4(1) = '1', r_2(15 downto 0) & to_unsigned(0, 16), r_2);
      c_17 <= resize(c_4, 3) + resize(c_5, 3);
      x_18 <= unsigned'(to_unsigned(0, 16) & x_6) or sel(c_6(1) = '1', r_3(15 downto 0) & to_unsigned(0, 16), r_3);
      c_18 <= resize(c_6, 3) + resize(c_7, 3);
      x_19 <= unsigned'(to_unsigned(0, 16) & x_8) or sel(c_8(1) = '1', r_4(15 downto 0) & to_unsigned(0, 16), r_4);
      c_19 <= resize(c_8, 3) + resize(c_9, 3);
      x_20 <= unsigned'(to_unsigned(0, 16) & x_10) or sel(c_10(1) = '1', r_5(15 downto 0) & to_unsigned(0, 16), r_5);
      c_20 <= resize(c_10, 3) + resize(c_11, 3);
      x_21 <= unsigned'(to_unsigned(0, 16) & x_12) or sel(c_12(1) = '1', r_6(15 downto 0) & to_unsigned(0, 16), r_6);
      c_21 <= resize(c_12, 3) + resize(c_13, 3);
      y <= x_14;
      c1 <= c_14;
      st_1 <= st;
      x_22 <= unsigned'(to_unsigned(0, 32) & x_15) or sel(c_15(2) = '1', r_8(31 downto 0) & to_unsigned(0, 32), r_8);
      c_22 <= resize(c_15, 4) + resize(c_16, 4);
      x_23 <= unsigned'(to_unsigned(0, 32) & x_17) or sel(c_17(2) = '1', r_10(31 downto 0) & to_unsigned(0, 32), r_10);
      c_23 <= resize(c_17, 4) + resize(c_18, 4);
      x_24 <= unsigned'(to_unsigned(0, 32) & x_19) or sel(c_19(2) = '1', r_12(31 downto 0) & to_unsigned(0, 32), r_12);
      c_24 <= resize(c_19, 4) + resize(c_20, 4);
      x_25 <= unsigned'(to_unsigned(0, 16) & x_21) or sel(c_21(2) = '1', r_14(15 downto 0) & to_unsigned(0, 32), r_14);
      c_25 <= c_21 + resize(c1, 3);
      st_2 <= st_1;
      x_26 <= unsigned'(to_unsigned(0, 64) & x_22) or sel(c_22(3) = '1', r_17(63 downto 0) & to_unsigned(0, 64), r_17);
      c_26 <= resize(c_22, 5) + resize(c_23, 5);
      x_27 <= unsigned'(to_unsigned(0, 48) & x_24) or sel(c_24(3) = '1', r_20(47 downto 0) & to_unsigned(0, 64), r_20);
      c_27 <= c_24 + resize(c_25, 4);
      st_3 <= st_2;
      o <= unsigned'(to_unsigned(0, 112) & x_26) or sel(c_26(4) = '1', r_24(111 downto 0) & to_unsigned(0, 128), r_24);
      n <= c_26 + resize(c_27, 5);
      ot <= st_3;
    end if;
  end process;
end architecture;

-- THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
-- them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_squeeze_n48 is
  port (
    ck : in std_logic;
    b : in unsigned(383 downto 0);
    v : in unsigned(47 downto 0);
    t : in unsigned(1 downto 0);
    o : out unsigned(383 downto 0) := (others => '0');
    n : out unsigned(5 downto 0) := (others => '0');
    ot : out unsigned(1 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_squeeze_n48 is
  signal x : unsigned(15 downto 0) := (others => '0');
  signal c : unsigned(1 downto 0) := (others => '0');
  signal x_1 : unsigned(15 downto 0) := (others => '0');   -- x$1
  signal c_1 : unsigned(1 downto 0) := (others => '0');   -- c$1
  signal x_2 : unsigned(15 downto 0) := (others => '0');   -- x$2
  signal c_2 : unsigned(1 downto 0) := (others => '0');   -- c$2
  signal x_3 : unsigned(15 downto 0) := (others => '0');   -- x$3
  signal c_3 : unsigned(1 downto 0) := (others => '0');   -- c$3
  signal x_4 : unsigned(15 downto 0) := (others => '0');   -- x$4
  signal c_4 : unsigned(1 downto 0) := (others => '0');   -- c$4
  signal x_5 : unsigned(15 downto 0) := (others => '0');   -- x$5
  signal c_5 : unsigned(1 downto 0) := (others => '0');   -- c$5
  signal x_6 : unsigned(15 downto 0) := (others => '0');   -- x$6
  signal c_6 : unsigned(1 downto 0) := (others => '0');   -- c$6
  signal x_7 : unsigned(15 downto 0) := (others => '0');   -- x$7
  signal c_7 : unsigned(1 downto 0) := (others => '0');   -- c$7
  signal x_8 : unsigned(15 downto 0) := (others => '0');   -- x$8
  signal c_8 : unsigned(1 downto 0) := (others => '0');   -- c$8
  signal x_9 : unsigned(15 downto 0) := (others => '0');   -- x$9
  signal c_9 : unsigned(1 downto 0) := (others => '0');   -- c$9
  signal x_10 : unsigned(15 downto 0) := (others => '0');   -- x$10
  signal c_10 : unsigned(1 downto 0) := (others => '0');   -- c$10
  signal x_11 : unsigned(15 downto 0) := (others => '0');   -- x$11
  signal c_11 : unsigned(1 downto 0) := (others => '0');   -- c$11
  signal x_12 : unsigned(15 downto 0) := (others => '0');   -- x$12
  signal c_12 : unsigned(1 downto 0) := (others => '0');   -- c$12
  signal x_13 : unsigned(15 downto 0) := (others => '0');   -- x$13
  signal c_13 : unsigned(1 downto 0) := (others => '0');   -- c$13
  signal x_14 : unsigned(15 downto 0) := (others => '0');   -- x$14
  signal c_14 : unsigned(1 downto 0) := (others => '0');   -- c$14
  signal x_15 : unsigned(15 downto 0) := (others => '0');   -- x$15
  signal c_15 : unsigned(1 downto 0) := (others => '0');   -- c$15
  signal x_16 : unsigned(15 downto 0) := (others => '0');   -- x$16
  signal c_16 : unsigned(1 downto 0) := (others => '0');   -- c$16
  signal x_17 : unsigned(15 downto 0) := (others => '0');   -- x$17
  signal c_17 : unsigned(1 downto 0) := (others => '0');   -- c$17
  signal x_18 : unsigned(15 downto 0) := (others => '0');   -- x$18
  signal c_18 : unsigned(1 downto 0) := (others => '0');   -- c$18
  signal x_19 : unsigned(15 downto 0) := (others => '0');   -- x$19
  signal c_19 : unsigned(1 downto 0) := (others => '0');   -- c$19
  signal x_20 : unsigned(15 downto 0) := (others => '0');   -- x$20
  signal c_20 : unsigned(1 downto 0) := (others => '0');   -- c$20
  signal x_21 : unsigned(15 downto 0) := (others => '0');   -- x$21
  signal c_21 : unsigned(1 downto 0) := (others => '0');   -- c$21
  signal x_22 : unsigned(15 downto 0) := (others => '0');   -- x$22
  signal c_22 : unsigned(1 downto 0) := (others => '0');   -- c$22
  signal x_23 : unsigned(15 downto 0) := (others => '0');   -- x$23
  signal c_23 : unsigned(1 downto 0) := (others => '0');   -- c$23
  signal st : unsigned(1 downto 0) := (others => '0');
  signal x_24 : unsigned(31 downto 0) := (others => '0');   -- x$24
  signal c_24 : unsigned(2 downto 0) := (others => '0');   -- c$24
  signal x_25 : unsigned(31 downto 0) := (others => '0');   -- x$25
  signal c_25 : unsigned(2 downto 0) := (others => '0');   -- c$25
  signal x_26 : unsigned(31 downto 0) := (others => '0');   -- x$26
  signal c_26 : unsigned(2 downto 0) := (others => '0');   -- c$26
  signal x_27 : unsigned(31 downto 0) := (others => '0');   -- x$27
  signal c_27 : unsigned(2 downto 0) := (others => '0');   -- c$27
  signal x_28 : unsigned(31 downto 0) := (others => '0');   -- x$28
  signal c_28 : unsigned(2 downto 0) := (others => '0');   -- c$28
  signal x_29 : unsigned(31 downto 0) := (others => '0');   -- x$29
  signal c_29 : unsigned(2 downto 0) := (others => '0');   -- c$29
  signal x_30 : unsigned(31 downto 0) := (others => '0');   -- x$30
  signal c_30 : unsigned(2 downto 0) := (others => '0');   -- c$30
  signal x_31 : unsigned(31 downto 0) := (others => '0');   -- x$31
  signal c_31 : unsigned(2 downto 0) := (others => '0');   -- c$31
  signal x_32 : unsigned(31 downto 0) := (others => '0');   -- x$32
  signal c_32 : unsigned(2 downto 0) := (others => '0');   -- c$32
  signal x_33 : unsigned(31 downto 0) := (others => '0');   -- x$33
  signal c_33 : unsigned(2 downto 0) := (others => '0');   -- c$33
  signal x_34 : unsigned(31 downto 0) := (others => '0');   -- x$34
  signal c_34 : unsigned(2 downto 0) := (others => '0');   -- c$34
  signal x_35 : unsigned(31 downto 0) := (others => '0');   -- x$35
  signal c_35 : unsigned(2 downto 0) := (others => '0');   -- c$35
  signal st_1 : unsigned(1 downto 0) := (others => '0');   -- st$1
  signal x_36 : unsigned(63 downto 0) := (others => '0');   -- x$36
  signal c_36 : unsigned(3 downto 0) := (others => '0');   -- c$36
  signal x_37 : unsigned(63 downto 0) := (others => '0');   -- x$37
  signal c_37 : unsigned(3 downto 0) := (others => '0');   -- c$37
  signal x_38 : unsigned(63 downto 0) := (others => '0');   -- x$38
  signal c_38 : unsigned(3 downto 0) := (others => '0');   -- c$38
  signal x_39 : unsigned(63 downto 0) := (others => '0');   -- x$39
  signal c_39 : unsigned(3 downto 0) := (others => '0');   -- c$39
  signal x_40 : unsigned(63 downto 0) := (others => '0');   -- x$40
  signal c_40 : unsigned(3 downto 0) := (others => '0');   -- c$40
  signal x_41 : unsigned(63 downto 0) := (others => '0');   -- x$41
  signal c_41 : unsigned(3 downto 0) := (others => '0');   -- c$41
  signal st_2 : unsigned(1 downto 0) := (others => '0');   -- st$2
  signal x_42 : unsigned(127 downto 0) := (others => '0');   -- x$42
  signal c_42 : unsigned(4 downto 0) := (others => '0');   -- c$42
  signal x_43 : unsigned(127 downto 0) := (others => '0');   -- x$43
  signal c_43 : unsigned(4 downto 0) := (others => '0');   -- c$43
  signal x_44 : unsigned(127 downto 0) := (others => '0');   -- x$44
  signal c_44 : unsigned(4 downto 0) := (others => '0');   -- c$44
  signal st_3 : unsigned(1 downto 0) := (others => '0');   -- st$3
  signal x_45 : unsigned(255 downto 0) := (others => '0');   -- x$45
  signal c_45 : unsigned(5 downto 0) := (others => '0');   -- c$45
  signal y : unsigned(127 downto 0) := (others => '0');
  signal c1 : unsigned(4 downto 0) := (others => '0');
  signal st_4 : unsigned(1 downto 0) := (others => '0');   -- st$4
  signal r : unsigned(31 downto 0);
  signal r_1 : unsigned(31 downto 0);
  signal r_2 : unsigned(31 downto 0);
  signal r_3 : unsigned(31 downto 0);
  signal r_4 : unsigned(31 downto 0);
  signal r_5 : unsigned(31 downto 0);
  signal r_6 : unsigned(31 downto 0);
  signal r_7 : unsigned(31 downto 0);
  signal r_8 : unsigned(31 downto 0);
  signal r_9 : unsigned(31 downto 0);
  signal r_10 : unsigned(31 downto 0);
  signal r_11 : unsigned(31 downto 0);
  signal r_12 : unsigned(63 downto 0);
  signal r_13 : unsigned(63 downto 0);
  signal r_14 : unsigned(63 downto 0);
  signal r_15 : unsigned(63 downto 0);
  signal r_16 : unsigned(63 downto 0);
  signal r_17 : unsigned(63 downto 0);
  signal r_18 : unsigned(63 downto 0);
  signal r_19 : unsigned(63 downto 0);
  signal r_20 : unsigned(63 downto 0);
  signal r_21 : unsigned(63 downto 0);
  signal r_22 : unsigned(63 downto 0);
  signal r_23 : unsigned(63 downto 0);
  signal r_24 : unsigned(127 downto 0);
  signal r_25 : unsigned(127 downto 0);
  signal r_26 : unsigned(127 downto 0);
  signal r_27 : unsigned(127 downto 0);
  signal r_28 : unsigned(127 downto 0);
  signal r_29 : unsigned(127 downto 0);
  signal r_30 : unsigned(127 downto 0);
  signal r_31 : unsigned(127 downto 0);
  signal r_32 : unsigned(127 downto 0);
  signal r_33 : unsigned(255 downto 0);
  signal r_34 : unsigned(255 downto 0);
  signal r_35 : unsigned(255 downto 0);
  signal r_36 : unsigned(255 downto 0);
  signal r_37 : unsigned(383 downto 0);
  signal r_38 : unsigned(383 downto 0);
  signal r_39 : unsigned(383 downto 0);
  signal r_40 : unsigned(383 downto 0);
  signal r_41 : unsigned(383 downto 0);
begin

  r <= sel(c(0) = '1', to_unsigned(0, 8) & x_1 & to_unsigned(0, 8), to_unsigned(0, 16) & x_1);
  r_1 <= sel(c_2(0) = '1', to_unsigned(0, 8) & x_3 & to_unsigned(0, 8), to_unsigned(0, 16) & x_3);
  r_2 <= sel(c_4(0) = '1', to_unsigned(0, 8) & x_5 & to_unsigned(0, 8), to_unsigned(0, 16) & x_5);
  r_3 <= sel(c_6(0) = '1', to_unsigned(0, 8) & x_7 & to_unsigned(0, 8), to_unsigned(0, 16) & x_7);
  r_4 <= sel(c_8(0) = '1', to_unsigned(0, 8) & x_9 & to_unsigned(0, 8), to_unsigned(0, 16) & x_9);
  r_5 <= sel(c_10(0) = '1', to_unsigned(0, 8) & x_11 & to_unsigned(0, 8), to_unsigned(0, 16) & x_11);
  r_6 <= sel(c_12(0) = '1', to_unsigned(0, 8) & x_13 & to_unsigned(0, 8), to_unsigned(0, 16) & x_13);
  r_7 <= sel(c_14(0) = '1', to_unsigned(0, 8) & x_15 & to_unsigned(0, 8), to_unsigned(0, 16) & x_15);
  r_8 <= sel(c_16(0) = '1', to_unsigned(0, 8) & x_17 & to_unsigned(0, 8), to_unsigned(0, 16) & x_17);
  r_9 <= sel(c_18(0) = '1', to_unsigned(0, 8) & x_19 & to_unsigned(0, 8), to_unsigned(0, 16) & x_19);
  r_10 <= sel(c_20(0) = '1', to_unsigned(0, 8) & x_21 & to_unsigned(0, 8), to_unsigned(0, 16) & x_21);
  r_11 <= sel(c_22(0) = '1', to_unsigned(0, 8) & x_23 & to_unsigned(0, 8), to_unsigned(0, 16) & x_23);
  r_12 <= sel(c_24(0) = '1', to_unsigned(0, 24) & x_25 & to_unsigned(0, 8), to_unsigned(0, 32) & x_25);
  r_13 <= sel(c_24(1) = '1', r_12(47 downto 0) & to_unsigned(0, 16), r_12);
  r_14 <= sel(c_26(0) = '1', to_unsigned(0, 24) & x_27 & to_unsigned(0, 8), to_unsigned(0, 32) & x_27);
  r_15 <= sel(c_26(1) = '1', r_14(47 downto 0) & to_unsigned(0, 16), r_14);
  r_16 <= sel(c_28(0) = '1', to_unsigned(0, 24) & x_29 & to_unsigned(0, 8), to_unsigned(0, 32) & x_29);
  r_17 <= sel(c_28(1) = '1', r_16(47 downto 0) & to_unsigned(0, 16), r_16);
  r_18 <= sel(c_30(0) = '1', to_unsigned(0, 24) & x_31 & to_unsigned(0, 8), to_unsigned(0, 32) & x_31);
  r_19 <= sel(c_30(1) = '1', r_18(47 downto 0) & to_unsigned(0, 16), r_18);
  r_20 <= sel(c_32(0) = '1', to_unsigned(0, 24) & x_33 & to_unsigned(0, 8), to_unsigned(0, 32) & x_33);
  r_21 <= sel(c_32(1) = '1', r_20(47 downto 0) & to_unsigned(0, 16), r_20);
  r_22 <= sel(c_34(0) = '1', to_unsigned(0, 24) & x_35 & to_unsigned(0, 8), to_unsigned(0, 32) & x_35);
  r_23 <= sel(c_34(1) = '1', r_22(47 downto 0) & to_unsigned(0, 16), r_22);
  r_24 <= sel(c_36(0) = '1', to_unsigned(0, 56) & x_37 & to_unsigned(0, 8), to_unsigned(0, 64) & x_37);
  r_25 <= sel(c_36(1) = '1', r_24(111 downto 0) & to_unsigned(0, 16), r_24);
  r_26 <= sel(c_36(2) = '1', r_25(95 downto 0) & to_unsigned(0, 32), r_25);
  r_27 <= sel(c_38(0) = '1', to_unsigned(0, 56) & x_39 & to_unsigned(0, 8), to_unsigned(0, 64) & x_39);
  r_28 <= sel(c_38(1) = '1', r_27(111 downto 0) & to_unsigned(0, 16), r_27);
  r_29 <= sel(c_38(2) = '1', r_28(95 downto 0) & to_unsigned(0, 32), r_28);
  r_30 <= sel(c_40(0) = '1', to_unsigned(0, 56) & x_41 & to_unsigned(0, 8), to_unsigned(0, 64) & x_41);
  r_31 <= sel(c_40(1) = '1', r_30(111 downto 0) & to_unsigned(0, 16), r_30);
  r_32 <= sel(c_40(2) = '1', r_31(95 downto 0) & to_unsigned(0, 32), r_31);
  r_33 <= sel(c_42(0) = '1', to_unsigned(0, 120) & x_43 & to_unsigned(0, 8), to_unsigned(0, 128) & x_43);
  r_34 <= sel(c_42(1) = '1', r_33(239 downto 0) & to_unsigned(0, 16), r_33);
  r_35 <= sel(c_42(2) = '1', r_34(223 downto 0) & to_unsigned(0, 32), r_34);
  r_36 <= sel(c_42(3) = '1', r_35(191 downto 0) & to_unsigned(0, 64), r_35);
  r_37 <= sel(c_45(0) = '1', to_unsigned(0, 248) & y & to_unsigned(0, 8), to_unsigned(0, 256) & y);
  r_38 <= sel(c_45(1) = '1', r_37(367 downto 0) & to_unsigned(0, 16), r_37);
  r_39 <= sel(c_45(2) = '1', r_38(351 downto 0) & to_unsigned(0, 32), r_38);
  r_40 <= sel(c_45(3) = '1', r_39(319 downto 0) & to_unsigned(0, 64), r_39);
  r_41 <= sel(c_45(4) = '1', r_40(255 downto 0) & to_unsigned(0, 128), r_40);
  process (ck)
  begin
    if rising_edge(ck) then
      x <= unsigned'(to_unsigned(0, 8) & b(7 downto 0)) or sel(v(0) = '1', b(15 downto 8) & to_unsigned(0, 8), to_unsigned(0, 8) & b(15 downto 8));
      c <= to_u(v(0), 2) + to_u(v(1), 2);
      x_1 <= unsigned'(to_unsigned(0, 8) & b(23 downto 16)) or sel(v(2) = '1', b(31 downto 24) & to_unsigned(0, 8), to_unsigned(0, 8) & b(31 downto 24));
      c_1 <= to_u(v(2), 2) + to_u(v(3), 2);
      x_2 <= unsigned'(to_unsigned(0, 8) & b(39 downto 32)) or sel(v(4) = '1', b(47 downto 40) & to_unsigned(0, 8), to_unsigned(0, 8) & b(47 downto 40));
      c_2 <= to_u(v(4), 2) + to_u(v(5), 2);
      x_3 <= unsigned'(to_unsigned(0, 8) & b(55 downto 48)) or sel(v(6) = '1', b(63 downto 56) & to_unsigned(0, 8), to_unsigned(0, 8) & b(63 downto 56));
      c_3 <= to_u(v(6), 2) + to_u(v(7), 2);
      x_4 <= unsigned'(to_unsigned(0, 8) & b(71 downto 64)) or sel(v(8) = '1', b(79 downto 72) & to_unsigned(0, 8), to_unsigned(0, 8) & b(79 downto 72));
      c_4 <= to_u(v(8), 2) + to_u(v(9), 2);
      x_5 <= unsigned'(to_unsigned(0, 8) & b(87 downto 80)) or sel(v(10) = '1', b(95 downto 88) & to_unsigned(0, 8), to_unsigned(0, 8) & b(95 downto 88));
      c_5 <= to_u(v(10), 2) + to_u(v(11), 2);
      x_6 <= unsigned'(to_unsigned(0, 8) & b(103 downto 96)) or sel(v(12) = '1', b(111 downto 104) & to_unsigned(0, 8), to_unsigned(0, 8) & b(111 downto 104));
      c_6 <= to_u(v(12), 2) + to_u(v(13), 2);
      x_7 <= unsigned'(to_unsigned(0, 8) & b(119 downto 112)) or sel(v(14) = '1', b(127 downto 120) & to_unsigned(0, 8), to_unsigned(0, 8) & b(127 downto 120));
      c_7 <= to_u(v(14), 2) + to_u(v(15), 2);
      x_8 <= unsigned'(to_unsigned(0, 8) & b(135 downto 128)) or sel(v(16) = '1', b(143 downto 136) & to_unsigned(0, 8), to_unsigned(0, 8) & b(143 downto 136));
      c_8 <= to_u(v(16), 2) + to_u(v(17), 2);
      x_9 <= unsigned'(to_unsigned(0, 8) & b(151 downto 144)) or sel(v(18) = '1', b(159 downto 152) & to_unsigned(0, 8), to_unsigned(0, 8) & b(159 downto 152));
      c_9 <= to_u(v(18), 2) + to_u(v(19), 2);
      x_10 <= unsigned'(to_unsigned(0, 8) & b(167 downto 160)) or sel(v(20) = '1', b(175 downto 168) & to_unsigned(0, 8), to_unsigned(0, 8) & b(175 downto 168));
      c_10 <= to_u(v(20), 2) + to_u(v(21), 2);
      x_11 <= unsigned'(to_unsigned(0, 8) & b(183 downto 176)) or sel(v(22) = '1', b(191 downto 184) & to_unsigned(0, 8), to_unsigned(0, 8) & b(191 downto 184));
      c_11 <= to_u(v(22), 2) + to_u(v(23), 2);
      x_12 <= unsigned'(to_unsigned(0, 8) & b(199 downto 192)) or sel(v(24) = '1', b(207 downto 200) & to_unsigned(0, 8), to_unsigned(0, 8) & b(207 downto 200));
      c_12 <= to_u(v(24), 2) + to_u(v(25), 2);
      x_13 <= unsigned'(to_unsigned(0, 8) & b(215 downto 208)) or sel(v(26) = '1', b(223 downto 216) & to_unsigned(0, 8), to_unsigned(0, 8) & b(223 downto 216));
      c_13 <= to_u(v(26), 2) + to_u(v(27), 2);
      x_14 <= unsigned'(to_unsigned(0, 8) & b(231 downto 224)) or sel(v(28) = '1', b(239 downto 232) & to_unsigned(0, 8), to_unsigned(0, 8) & b(239 downto 232));
      c_14 <= to_u(v(28), 2) + to_u(v(29), 2);
      x_15 <= unsigned'(to_unsigned(0, 8) & b(247 downto 240)) or sel(v(30) = '1', b(255 downto 248) & to_unsigned(0, 8), to_unsigned(0, 8) & b(255 downto 248));
      c_15 <= to_u(v(30), 2) + to_u(v(31), 2);
      x_16 <= unsigned'(to_unsigned(0, 8) & b(263 downto 256)) or sel(v(32) = '1', b(271 downto 264) & to_unsigned(0, 8), to_unsigned(0, 8) & b(271 downto 264));
      c_16 <= to_u(v(32), 2) + to_u(v(33), 2);
      x_17 <= unsigned'(to_unsigned(0, 8) & b(279 downto 272)) or sel(v(34) = '1', b(287 downto 280) & to_unsigned(0, 8), to_unsigned(0, 8) & b(287 downto 280));
      c_17 <= to_u(v(34), 2) + to_u(v(35), 2);
      x_18 <= unsigned'(to_unsigned(0, 8) & b(295 downto 288)) or sel(v(36) = '1', b(303 downto 296) & to_unsigned(0, 8), to_unsigned(0, 8) & b(303 downto 296));
      c_18 <= to_u(v(36), 2) + to_u(v(37), 2);
      x_19 <= unsigned'(to_unsigned(0, 8) & b(311 downto 304)) or sel(v(38) = '1', b(319 downto 312) & to_unsigned(0, 8), to_unsigned(0, 8) & b(319 downto 312));
      c_19 <= to_u(v(38), 2) + to_u(v(39), 2);
      x_20 <= unsigned'(to_unsigned(0, 8) & b(327 downto 320)) or sel(v(40) = '1', b(335 downto 328) & to_unsigned(0, 8), to_unsigned(0, 8) & b(335 downto 328));
      c_20 <= to_u(v(40), 2) + to_u(v(41), 2);
      x_21 <= unsigned'(to_unsigned(0, 8) & b(343 downto 336)) or sel(v(42) = '1', b(351 downto 344) & to_unsigned(0, 8), to_unsigned(0, 8) & b(351 downto 344));
      c_21 <= to_u(v(42), 2) + to_u(v(43), 2);
      x_22 <= unsigned'(to_unsigned(0, 8) & b(359 downto 352)) or sel(v(44) = '1', b(367 downto 360) & to_unsigned(0, 8), to_unsigned(0, 8) & b(367 downto 360));
      c_22 <= to_u(v(44), 2) + to_u(v(45), 2);
      x_23 <= unsigned'(to_unsigned(0, 8) & b(375 downto 368)) or sel(v(46) = '1', b(383 downto 376) & to_unsigned(0, 8), to_unsigned(0, 8) & b(383 downto 376));
      c_23 <= to_u(v(46), 2) + to_u(v(47), 2);
      st <= t;
      x_24 <= unsigned'(to_unsigned(0, 16) & x) or sel(c(1) = '1', r(15 downto 0) & to_unsigned(0, 16), r);
      c_24 <= resize(c, 3) + resize(c_1, 3);
      x_25 <= unsigned'(to_unsigned(0, 16) & x_2) or sel(c_2(1) = '1', r_1(15 downto 0) & to_unsigned(0, 16), r_1);
      c_25 <= resize(c_2, 3) + resize(c_3, 3);
      x_26 <= unsigned'(to_unsigned(0, 16) & x_4) or sel(c_4(1) = '1', r_2(15 downto 0) & to_unsigned(0, 16), r_2);
      c_26 <= resize(c_4, 3) + resize(c_5, 3);
      x_27 <= unsigned'(to_unsigned(0, 16) & x_6) or sel(c_6(1) = '1', r_3(15 downto 0) & to_unsigned(0, 16), r_3);
      c_27 <= resize(c_6, 3) + resize(c_7, 3);
      x_28 <= unsigned'(to_unsigned(0, 16) & x_8) or sel(c_8(1) = '1', r_4(15 downto 0) & to_unsigned(0, 16), r_4);
      c_28 <= resize(c_8, 3) + resize(c_9, 3);
      x_29 <= unsigned'(to_unsigned(0, 16) & x_10) or sel(c_10(1) = '1', r_5(15 downto 0) & to_unsigned(0, 16), r_5);
      c_29 <= resize(c_10, 3) + resize(c_11, 3);
      x_30 <= unsigned'(to_unsigned(0, 16) & x_12) or sel(c_12(1) = '1', r_6(15 downto 0) & to_unsigned(0, 16), r_6);
      c_30 <= resize(c_12, 3) + resize(c_13, 3);
      x_31 <= unsigned'(to_unsigned(0, 16) & x_14) or sel(c_14(1) = '1', r_7(15 downto 0) & to_unsigned(0, 16), r_7);
      c_31 <= resize(c_14, 3) + resize(c_15, 3);
      x_32 <= unsigned'(to_unsigned(0, 16) & x_16) or sel(c_16(1) = '1', r_8(15 downto 0) & to_unsigned(0, 16), r_8);
      c_32 <= resize(c_16, 3) + resize(c_17, 3);
      x_33 <= unsigned'(to_unsigned(0, 16) & x_18) or sel(c_18(1) = '1', r_9(15 downto 0) & to_unsigned(0, 16), r_9);
      c_33 <= resize(c_18, 3) + resize(c_19, 3);
      x_34 <= unsigned'(to_unsigned(0, 16) & x_20) or sel(c_20(1) = '1', r_10(15 downto 0) & to_unsigned(0, 16), r_10);
      c_34 <= resize(c_20, 3) + resize(c_21, 3);
      x_35 <= unsigned'(to_unsigned(0, 16) & x_22) or sel(c_22(1) = '1', r_11(15 downto 0) & to_unsigned(0, 16), r_11);
      c_35 <= resize(c_22, 3) + resize(c_23, 3);
      st_1 <= st;
      x_36 <= unsigned'(to_unsigned(0, 32) & x_24) or sel(c_24(2) = '1', r_13(31 downto 0) & to_unsigned(0, 32), r_13);
      c_36 <= resize(c_24, 4) + resize(c_25, 4);
      x_37 <= unsigned'(to_unsigned(0, 32) & x_26) or sel(c_26(2) = '1', r_15(31 downto 0) & to_unsigned(0, 32), r_15);
      c_37 <= resize(c_26, 4) + resize(c_27, 4);
      x_38 <= unsigned'(to_unsigned(0, 32) & x_28) or sel(c_28(2) = '1', r_17(31 downto 0) & to_unsigned(0, 32), r_17);
      c_38 <= resize(c_28, 4) + resize(c_29, 4);
      x_39 <= unsigned'(to_unsigned(0, 32) & x_30) or sel(c_30(2) = '1', r_19(31 downto 0) & to_unsigned(0, 32), r_19);
      c_39 <= resize(c_30, 4) + resize(c_31, 4);
      x_40 <= unsigned'(to_unsigned(0, 32) & x_32) or sel(c_32(2) = '1', r_21(31 downto 0) & to_unsigned(0, 32), r_21);
      c_40 <= resize(c_32, 4) + resize(c_33, 4);
      x_41 <= unsigned'(to_unsigned(0, 32) & x_34) or sel(c_34(2) = '1', r_23(31 downto 0) & to_unsigned(0, 32), r_23);
      c_41 <= resize(c_34, 4) + resize(c_35, 4);
      st_2 <= st_1;
      x_42 <= unsigned'(to_unsigned(0, 64) & x_36) or sel(c_36(3) = '1', r_26(63 downto 0) & to_unsigned(0, 64), r_26);
      c_42 <= resize(c_36, 5) + resize(c_37, 5);
      x_43 <= unsigned'(to_unsigned(0, 64) & x_38) or sel(c_38(3) = '1', r_29(63 downto 0) & to_unsigned(0, 64), r_29);
      c_43 <= resize(c_38, 5) + resize(c_39, 5);
      x_44 <= unsigned'(to_unsigned(0, 64) & x_40) or sel(c_40(3) = '1', r_32(63 downto 0) & to_unsigned(0, 64), r_32);
      c_44 <= resize(c_40, 5) + resize(c_41, 5);
      st_3 <= st_2;
      x_45 <= unsigned'(to_unsigned(0, 128) & x_42) or sel(c_42(4) = '1', r_36(127 downto 0) & to_unsigned(0, 128), r_36);
      c_45 <= resize(c_42, 6) + resize(c_43, 6);
      y <= x_44;
      c1 <= c_44;
      st_4 <= st_3;
      o <= unsigned'(to_unsigned(0, 128) & x_45) or sel(c_45(5) = '1', r_41(127 downto 0) & to_unsigned(0, 256), r_41);
      n <= c_45 + resize(c1, 6);
      ot <= st_4;
    end if;
  end process;
end architecture;

-- THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
-- them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_squeeze is
  generic (
    N_P : natural := 16
  );
  port (
    ck : in std_logic;
    b : in unsigned(8*N_P-1 downto 0);
    v : in unsigned(N_P-1 downto 0);
    t : in unsigned(1 downto 0);
    o : out unsigned(8*N_P-1 downto 0);
    n : out unsigned(clog2(N_P+1)-1 downto 0);
    ot : out unsigned(1 downto 0)
  );
end entity;

architecture rtl of trace_squeeze is
begin
  n16 : if N_P = 16 generate
    u : entity work.trace_squeeze_n16 port map (
      ck => ck,
      b => b,
      v => v,
      t => t,
      o => o,
      n => n,
      ot => ot
    );
  end generate;
  n21 : if N_P = 21 generate
    u : entity work.trace_squeeze_n21 port map (
      ck => ck,
      b => b,
      v => v,
      t => t,
      o => o,
      n => n,
      ot => ot
    );
  end generate;
  n30 : if N_P = 30 generate
    u : entity work.trace_squeeze_n30 port map (
      ck => ck,
      b => b,
      v => v,
      t => t,
      o => o,
      n => n,
      ot => ot
    );
  end generate;
  n48 : if N_P = 48 generate
    u : entity work.trace_squeeze_n48 port map (
      ck => ck,
      b => b,
      v => v,
      t => t,
      o => o,
      n => n,
      ot => ot
    );
  end generate;
  assert N_P = 16 or N_P = 21 or N_P = 30 or N_P = 48 report "N_P_must_be_16_21_30_48" severity failure;
end architecture;

-- on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
-- Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_delta_rb4 is
  generic (
    AW : natural := 10
  );
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    row : in unsigned(31 downto 0);
    v : in std_logic;
    fin : in std_logic;
    cyc : in unsigned(31 downto 0);
    we : out std_logic;
    wa : out unsigned(AW-1 downto 0);
    wd : out unsigned(119 downto 0);
    left : buffer std_logic := '0';
    done : out std_logic := '0';
    dir : out unsigned(127 downto 0) := (others => '0');
    blk : buffer unsigned(2 downto 0) := (others => '0');
    wrap : out std_logic := '0'
  );
end entity;

architecture rtl of trace_delta_rb4 is
  constant BW : natural := 2**(AW - 3);   -- words of a block
  -- few words left in the block
  signal near : std_logic := '0';
  signal gc : unsigned(7 downto 0) := (others => '0');
  signal p : unsigned(39 downto 0) := (others => '0');
  signal ra : unsigned(39 downto 0) := (others => '0');
  signal da : unsigned(4 downto 0) := (others => '0');
  signal va : std_logic := '0';
  signal ta : std_logic := '0';
  signal fa : std_logic := '0';
  signal ca : unsigned(31 downto 0) := (others => '0');
  signal rb : unsigned(39 downto 0) := (others => '0');
  signal db : unsigned(4 downto 0) := (others => '0');
  signal chb : std_logic := '0';
  signal vb : std_logic := '0';
  signal tb : std_logic := '0';
  signal fb : std_logic := '0';
  signal cb : unsigned(31 downto 0) := (others => '0');
  signal ka : unsigned(15 downto 0) := (others => '0');
  signal kb : unsigned(15 downto 0) := (others => '0');
  signal ha : unsigned(8 downto 0) := (others => '0');
  signal tq : unsigned(15 downto 0) := (others => '0');
  signal far : unsigned(15 downto 0) := (others => '0');
  signal re : unsigned(39 downto 0) := (others => '0');
  signal rf : unsigned(39 downto 0) := (others => '0');
  signal rg : unsigned(39 downto 0) := (others => '0');
  signal hq : unsigned(39 downto 0) := (others => '0');
  signal ne : unsigned(4 downto 0) := (others => '0');
  signal eg : std_logic := '0';
  signal de : unsigned(4 downto 0) := (others => '0');
  signal df : unsigned(4 downto 0) := (others => '0');
  signal dg : unsigned(4 downto 0) := (others => '0');
  signal ke : unsigned(15 downto 0) := (others => '0');
  signal kf : unsigned(15 downto 0) := (others => '0');
  signal kg : unsigned(15 downto 0) := (others => '0');
  signal ce : unsigned(31 downto 0) := (others => '0');
  signal cf : unsigned(31 downto 0) := (others => '0');
  signal cg : unsigned(31 downto 0) := (others => '0');
  signal se : unsigned(3 downto 0) := (others => '0');
  signal sf : unsigned(3 downto 0) := (others => '0');
  signal sg : unsigned(3 downto 0) := (others => '0');
  signal begun : std_logic := '0';
  signal pend : std_logic := '0';
  signal kind : unsigned(1 downto 0) := (others => '0');
  signal pn : unsigned(15 downto 0) := (others => '0');
  signal pd : unsigned(15 downto 0) := (others => '0');
  signal gone : std_logic := '0';
  signal over : std_logic := '0';
  signal fl : std_logic := '0';
  -- records of the block so far, HIST at most
  signal bn : unsigned(15 downto 0) := (others => '0');
  signal b : unsigned(127 downto 0) := (others => '0');
  signal bv : unsigned(15 downto 0) := (others => '0');
  signal mk : std_logic := '0';
  signal me : std_logic := '0';
  signal fe : std_logic := '0';
  signal sq : unsigned(127 downto 0);
  signal sn : unsigned(4 downto 0);
  signal smk : unsigned(1 downto 0);
  signal fill : unsigned(3 downto 0) := (others => '0');
  signal tk : unsigned(239 downto 0) := (others => '0');
  signal wr : std_logic := '0';
  signal en : std_logic := '0';
  signal some : std_logic := '0';
  signal acc : unsigned(119 downto 0) := (others => '0');
  signal bp : unsigned(AW-4 downto 0) := (others => '0');
  attribute ram_style : string;
  type hist_t is array (0 to 511) of unsigned(39 downto 0);
  signal hist : hist_t;
  attribute ram_style of hist : signal is "block";
  type tab_t is array (0 to 511) of unsigned(15 downto 0);
  signal tab : tab_t;
  attribute ram_style of tab : signal is "block";
  signal r : unsigned(39 downto 0);
  signal at : unsigned(15 downto 0);
  signal xv : std_logic;
  signal key : std_logic;
  signal xt : std_logic;
  signal tick : std_logic;
  signal xch : std_logic;
  signal row_1 : std_logic;
  signal room : std_logic;
  signal more : std_logic;
  signal back : std_logic;
  signal again : std_logic;
  signal begin_1 : std_logic;
  signal diff : std_logic;
  signal cut : std_logic;
  signal cm : std_logic;
  signal hasc : std_logic;
  signal long : std_logic;
  signal c0 : unsigned(7 downto 0);
  signal cl : std_logic;
  signal mapb : unsigned(7 downto 0);
  signal pl : unsigned(3 downto 0);
  signal nf : unsigned(4 downto 0);
  signal full : std_logic;
  signal nl : unsigned(4 downto 0);
  signal sw : unsigned(239 downto 0);
  signal r_1 : unsigned(239 downto 0);
  signal r_2 : unsigned(239 downto 0);
  signal r_3 : unsigned(239 downto 0);
  signal dc : unsigned(15 downto 0);
  signal hot : std_logic;
  signal xf : std_logic;
  signal z_t : unsigned(1 downto 0);
  signal ac : unsigned(239 downto 0);
  signal w : std_logic;
  signal m : unsigned(239 downto 0);
  signal used : unsigned(15 downto 0);
begin
  -- A: the record, and its bytes that differ from the record before
  r <= row & gc;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' or on_1 = '0' then
        gc <= (others => '0');
      else
        gc <= gc + 1;
      end if;
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' then p <= r; end if;
    end if;
  end process;

  at <= kb - far;
  xv <= sg(1);
  key <= xv and (not begun or (near and not gone));
  xt <= sg(2);
  tick <= xt and begun and not fl and not over;
  xch <= sg(0);
  row_1 <= xv and not key;
  room <= to_sl(pn /= 65535);
  more <= to_sl(pend = '1' and room = '1' and ((row_1 = '1' and ((kind = 0 and xch = '0') or (kind = 2 and eg = '1' and kg = pd))) or (tick = '1' and kind = 1)));
  back <= to_sl(row_1 = '1' and more = '0' and xch = '1' and eg = '1' and kg <= bn and kg /= 0);
  again <= row_1 and not more and not xch;
  begin_1 <= again or back or (tick and not more);
  diff <= row_1 and not more and xch and not back;
  cut <= pend and (key or diff or begin_1 or fl);
  cm <= to_sl(cut = '1' and kind = 2);
  hasc <= cut or key;
  long <= to_sl(pn > 62);
  c0 <= sel(pend = '0', to_unsigned(0, 8), sel(long = '1', to_unsigned(63, 6), pn(5 downto 0)) & to_sl(kind = 1) & '0');
  cl <= cut and long;
  mapb <= to_unsigned(0, 2) & dg & '1';
  -- P: the place of this clock's bytes in the word being filled (fill <= WB)
  pl <= sel(smk(0) = '1', to_unsigned(0, 4), fill);
  nf <= resize(pl, 5) + sn;
  full <= to_sl(nf >= 15 and smk(0) = '0');
  nl <= sel(on_1 = '0', to_unsigned(0, 5), sel(full = '1', nf - 15, nf));
  sw <= to_unsigned(0, 120) & sq(119 downto 0);
  r_1 <= sel(pl(0) = '1', sw(231 downto 0) & to_unsigned(0, 8), sw);
  r_2 <= sel(pl(1) = '1', r_1(223 downto 0) & to_unsigned(0, 16), r_1);
  r_3 <= sel(pl(2) = '1', r_2(207 downto 0) & to_unsigned(0, 32), r_2);
  process (ck)
  begin
    if rising_edge(ck) then
      ra <= r;
      for i in 0 to 4 loop
        da(i) <= to_sl(r(8*i+7 downto 8*i) /= p(8*i+7 downto 8*i));
      end loop;
      va <= v and on_1;
      ta <= to_sl(v = '0' and on_1 = '1' and gc = 255);
      fa <= fin and on_1;
      ca <= cyc;
      -- B
      rb <= ra;
      db <= da;
      chb <= to_sl(da /= 0);
      vb <= va and on_1;
      tb <= ta and on_1;
      fb <= fa and on_1;
      cb <= ca;
      for i in 0 to 3 loop
        ha(i) <= r(i) xor r(i+9) xor r(i+18) xor r(i+27) xor r(i+36);
      end loop;
      for i in 0 to 4 loop
        ha(i+4) <= r(i+4) xor r(i+13) xor r(i+22) xor r(i+31);
      end loop;
      kb <= ka;
      tq <= tab(to_integer(ha));
      hq <= hist(to_integer(at(8 downto 0)));
      re <= rb;
      rf <= re;
      rg <= rf;
      de <= db;
      df <= de;
      dg <= df;
      ke <= far;
      kf <= ke;
      kg <= kf;
      ce <= cb;
      cf <= ce;
      cg <= cf;
      se <= sel(on_1 = '1', fb & tb & vb & chb, to_unsigned(0, 4));
      sf <= sel(on_1 = '1', se, to_unsigned(0, 4));
      sg <= sel(on_1 = '1', sf, to_unsigned(0, 4));
      for i in 0 to 4 loop
        ne(i) <= to_sl(hq(8*i+7 downto 8*i) /= re(8*i+7 downto 8*i));
      end loop;
      eg <= to_sl(ne = 0);
      -- (a byte that is not there must read 0)
      for i in 0 to 3 loop
        b(8*i+7 downto 8*i) <= sel(key = '1', cg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i) <= key;
      end loop;
      b(39 downto 32) <= sel(cm = '1', to_unsigned(2, 8), to_unsigned(0, 8));
      b(47 downto 40) <= sel(cm = '1', pd(7 downto 0), to_unsigned(0, 8));
      b(55 downto 48) <= sel(cm = '1', pd(15 downto 8), to_unsigned(0, 8));
      bv(4) <= cm;
      bv(5) <= cm;
      bv(6) <= cm;
      b(63 downto 56) <= sel(hasc = '1', c0, to_unsigned(0, 8));
      bv(7) <= hasc;
      b(71 downto 64) <= sel(cl = '1', pn(7 downto 0), to_unsigned(0, 8));
      bv(8) <= cl;
      b(79 downto 72) <= sel(cl = '1', pn(15 downto 8), to_unsigned(0, 8));
      bv(9) <= cl;
      b(87 downto 80) <= sel(diff = '1', mapb, to_unsigned(0, 8));
      bv(10) <= diff;
      for i in 0 to 4 loop
        b(8*i+95 downto 8*i+88) <= sel(key = '1' or (diff = '1' and dg(i) = '1'), rg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i+11) <= key or (diff and dg(i));
      end loop;
      mk <= key and begun;
      -- the end: a clock behind the last token
      fe <= fl and on_1;
      me <= fe and on_1;
      fill <= nl(3 downto 0);
      tk <= sel(pl(3) = '1', r_3(175 downto 0) & to_unsigned(0, 64), r_3);
      wr <= full and on_1;
      left <= smk(0) and on_1;
      en <= smk(1) and on_1;
      some <= to_sl(fill /= 0);
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if va = '1' then
        ka <= ka + 1;
        hist(to_integer(ka(8 downto 0))) <= ra;
        tab(to_integer(ha)) <= ka;
      end if;
    end if;
  end process;

  dc <= kb - tq;

  hot <= to_sl(pend = '1' and kind = 2);
  process (ck)
  begin
    if rising_edge(ck) then
      if vb = '1' and hot = '0' and dc >= 2 and dc <= 510 then far <= dc; end if;
    end if;
  end process;

  xf <= sg(3);

  process (ck)
  begin
    if rising_edge(ck) then
      if near = '0' then gone <= '0'; end if;
      if on_1 = '0' then
        begun <= '0';
        pend <= '0';
        gone <= '0';
        over <= '0';
        fl <= '0';
      else
        if key = '1' then
          begun <= '1';
          gone <= begun;
          bn <= to_unsigned(1, 16);
        end if;
        if row_1 = '1' and bn < 512 then bn <= bn + 1; end if;
        if key = '1' or diff = '1' or fl = '1' then pend <= '0'; end if;
        if more = '1' then pn <= pn + 1; end if;
        if begin_1 = '1' then
          pend <= '1';
          pn <= to_unsigned(1, 16);
          pd <= kg;
          kind <= sel(again = '1', to_unsigned(0, 2), sel(tick = '1', to_unsigned(1, 2), to_unsigned(2, 2)));
        end if;
        if xf = '1' then fl <= '1'; end if;
        if fl = '1' then
          fl <= '0';
          over <= '1';
        end if;
      end if;
    end if;
  end process;

  z_t <= me & mk;
  -- the squeeze
  z : entity work.trace_squeeze generic map (N_P => 16)
    port map (
      ck => ck,
      b => b,
      v => bv,
      t => z_t,
      o => sq,
      n => sn,
      ot => smk
    );

  -- Q: the word
  ac <= to_unsigned(0, 120) & acc;
  w <= on_1 and (wr or ((left or en) and some));
  we <= w;
  wa <= blk & bp;
  m <= ac or tk;
  wd <= m(119 downto 0) when wr = '1' else acc;
  used <= resize(bp, 16) + to_u(w, 16);

  process (ck)
  begin
    if rising_edge(ck) then
      near <= to_sl(bp >= BW-15);
      if on_1 = '0' then
        acc <= (others => '0');
        bp <= (others => '0');
        blk <= (others => '0');
        wrap <= '0';
        done <= '0';
      else
        if left = '1' then
          acc <= tk(119 downto 0);
          bp <= (others => '0');
          near <= '0';
          blk <= blk + 1;
          if blk = 7 then wrap <= '1'; end if;
        else
          acc <= sel(wr = '1', m(239 downto 120), m(119 downto 0));
          if w = '1' then bp <= bp + 1; end if;
        end if;
        if left = '1' or en = '1' then
          for i_1 in 0 to 7 loop
            if blk = i_1 then dir(16*i_1+15 downto 16*i_1) <= used; end if;
          end loop;
        end if;
        if en = '1' then done <= '1'; end if;
      end if;
    end if;
  end process;
end architecture;

-- on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
-- Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_delta_rb8 is
  generic (
    AW : natural := 12
  );
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    row : in unsigned(63 downto 0);
    v : in std_logic;
    fin : in std_logic;
    cyc : in unsigned(31 downto 0);
    we : out std_logic;
    wa : out unsigned(AW-1 downto 0);
    wd : out unsigned(151 downto 0);
    left : buffer std_logic := '0';
    done : out std_logic := '0';
    dir : out unsigned(127 downto 0) := (others => '0');
    blk : buffer unsigned(2 downto 0) := (others => '0');
    wrap : out std_logic := '0'
  );
end entity;

architecture rtl of trace_delta_rb8 is
  constant BW : natural := 2**(AW - 3);   -- words of a block
  -- few words left in the block
  signal near : std_logic := '0';
  signal gc : unsigned(7 downto 0) := (others => '0');
  signal p : unsigned(71 downto 0) := (others => '0');
  signal ra : unsigned(71 downto 0) := (others => '0');
  signal da : unsigned(8 downto 0) := (others => '0');
  signal va : std_logic := '0';
  signal ta : std_logic := '0';
  signal fa : std_logic := '0';
  signal ca : unsigned(31 downto 0) := (others => '0');
  signal rb : unsigned(71 downto 0) := (others => '0');
  signal db : unsigned(8 downto 0) := (others => '0');
  signal chb : std_logic := '0';
  signal vb : std_logic := '0';
  signal tb : std_logic := '0';
  signal fb : std_logic := '0';
  signal cb : unsigned(31 downto 0) := (others => '0');
  signal ka : unsigned(15 downto 0) := (others => '0');
  signal kb : unsigned(15 downto 0) := (others => '0');
  signal ha : unsigned(8 downto 0) := (others => '0');
  signal tq : unsigned(15 downto 0) := (others => '0');
  signal far : unsigned(15 downto 0) := (others => '0');
  signal re : unsigned(71 downto 0) := (others => '0');
  signal rf : unsigned(71 downto 0) := (others => '0');
  signal rg : unsigned(71 downto 0) := (others => '0');
  signal hq : unsigned(71 downto 0) := (others => '0');
  signal ne : unsigned(8 downto 0) := (others => '0');
  signal eg : std_logic := '0';
  signal de : unsigned(8 downto 0) := (others => '0');
  signal df : unsigned(8 downto 0) := (others => '0');
  signal dg : unsigned(8 downto 0) := (others => '0');
  signal ke : unsigned(15 downto 0) := (others => '0');
  signal kf : unsigned(15 downto 0) := (others => '0');
  signal kg : unsigned(15 downto 0) := (others => '0');
  signal ce : unsigned(31 downto 0) := (others => '0');
  signal cf : unsigned(31 downto 0) := (others => '0');
  signal cg : unsigned(31 downto 0) := (others => '0');
  signal se : unsigned(3 downto 0) := (others => '0');
  signal sf : unsigned(3 downto 0) := (others => '0');
  signal sg : unsigned(3 downto 0) := (others => '0');
  signal begun : std_logic := '0';
  signal pend : std_logic := '0';
  signal kind : unsigned(1 downto 0) := (others => '0');
  signal pn : unsigned(15 downto 0) := (others => '0');
  signal pd : unsigned(15 downto 0) := (others => '0');
  signal gone : std_logic := '0';
  signal over : std_logic := '0';
  signal fl : std_logic := '0';
  -- records of the block so far, HIST at most
  signal bn : unsigned(15 downto 0) := (others => '0');
  signal b : unsigned(167 downto 0) := (others => '0');
  signal bv : unsigned(20 downto 0) := (others => '0');
  signal mk : std_logic := '0';
  signal me : std_logic := '0';
  signal fe : std_logic := '0';
  signal sq : unsigned(167 downto 0);
  signal sn : unsigned(4 downto 0);
  signal smk : unsigned(1 downto 0);
  signal fill : unsigned(4 downto 0) := (others => '0');
  signal tk : unsigned(303 downto 0) := (others => '0');
  signal wr : std_logic := '0';
  signal en : std_logic := '0';
  signal some : std_logic := '0';
  signal acc : unsigned(151 downto 0) := (others => '0');
  signal bp : unsigned(AW-4 downto 0) := (others => '0');
  attribute ram_style : string;
  type hist_t is array (0 to 511) of unsigned(71 downto 0);
  signal hist : hist_t;
  attribute ram_style of hist : signal is "block";
  type tab_t is array (0 to 511) of unsigned(15 downto 0);
  signal tab : tab_t;
  attribute ram_style of tab : signal is "block";
  signal r : unsigned(71 downto 0);
  signal at : unsigned(15 downto 0);
  signal xv : std_logic;
  signal key : std_logic;
  signal xt : std_logic;
  signal tick : std_logic;
  signal xch : std_logic;
  signal row_1 : std_logic;
  signal room : std_logic;
  signal more : std_logic;
  signal back : std_logic;
  signal again : std_logic;
  signal begin_1 : std_logic;
  signal diff : std_logic;
  signal cut : std_logic;
  signal cm : std_logic;
  signal hasc : std_logic;
  signal long : std_logic;
  signal c0 : unsigned(7 downto 0);
  signal cl : std_logic;
  signal mapb : unsigned(15 downto 0);
  signal pl : unsigned(4 downto 0);
  signal nf : unsigned(5 downto 0);
  signal full : std_logic;
  signal nl : unsigned(5 downto 0);
  signal sw : unsigned(303 downto 0);
  signal r_1 : unsigned(303 downto 0);
  signal r_2 : unsigned(303 downto 0);
  signal r_3 : unsigned(303 downto 0);
  signal r_4 : unsigned(303 downto 0);
  signal dc : unsigned(15 downto 0);
  signal hot : std_logic;
  signal xf : std_logic;
  signal z_t : unsigned(1 downto 0);
  signal ac : unsigned(303 downto 0);
  signal w : std_logic;
  signal m : unsigned(303 downto 0);
  signal used : unsigned(15 downto 0);
begin
  -- A: the record, and its bytes that differ from the record before
  r <= row & gc;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' or on_1 = '0' then
        gc <= (others => '0');
      else
        gc <= gc + 1;
      end if;
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' then p <= r; end if;
    end if;
  end process;

  at <= kb - far;
  xv <= sg(1);
  key <= xv and (not begun or (near and not gone));
  xt <= sg(2);
  tick <= xt and begun and not fl and not over;
  xch <= sg(0);
  row_1 <= xv and not key;
  room <= to_sl(pn /= 65535);
  more <= to_sl(pend = '1' and room = '1' and ((row_1 = '1' and ((kind = 0 and xch = '0') or (kind = 2 and eg = '1' and kg = pd))) or (tick = '1' and kind = 1)));
  back <= to_sl(row_1 = '1' and more = '0' and xch = '1' and eg = '1' and kg <= bn and kg /= 0);
  again <= row_1 and not more and not xch;
  begin_1 <= again or back or (tick and not more);
  diff <= row_1 and not more and xch and not back;
  cut <= pend and (key or diff or begin_1 or fl);
  cm <= to_sl(cut = '1' and kind = 2);
  hasc <= cut or key;
  long <= to_sl(pn > 62);
  c0 <= sel(pend = '0', to_unsigned(0, 8), sel(long = '1', to_unsigned(63, 6), pn(5 downto 0)) & to_sl(kind = 1) & '0');
  cl <= cut and long;
  mapb <= to_unsigned(0, 6) & dg & '1';
  -- P: the place of this clock's bytes in the word being filled (fill <= WB)
  pl <= sel(smk(0) = '1', to_unsigned(0, 5), fill);
  nf <= resize(pl, 6) + resize(sn, 6);
  full <= to_sl(nf >= 19 and smk(0) = '0');
  nl <= sel(on_1 = '0', to_unsigned(0, 6), sel(full = '1', nf - 19, nf));
  sw <= to_unsigned(0, 152) & sq(151 downto 0);
  r_1 <= sel(pl(0) = '1', sw(295 downto 0) & to_unsigned(0, 8), sw);
  r_2 <= sel(pl(1) = '1', r_1(287 downto 0) & to_unsigned(0, 16), r_1);
  r_3 <= sel(pl(2) = '1', r_2(271 downto 0) & to_unsigned(0, 32), r_2);
  r_4 <= sel(pl(3) = '1', r_3(239 downto 0) & to_unsigned(0, 64), r_3);
  process (ck)
  begin
    if rising_edge(ck) then
      ra <= r;
      for i in 0 to 8 loop
        da(i) <= to_sl(r(8*i+7 downto 8*i) /= p(8*i+7 downto 8*i));
      end loop;
      va <= v and on_1;
      ta <= to_sl(v = '0' and on_1 = '1' and gc = 255);
      fa <= fin and on_1;
      ca <= cyc;
      -- B
      rb <= ra;
      db <= da;
      chb <= to_sl(da /= 0);
      vb <= va and on_1;
      tb <= ta and on_1;
      fb <= fa and on_1;
      cb <= ca;
      for i in 0 to 8 loop
        ha(i) <= r(i) xor r(i+9) xor r(i+18) xor r(i+27) xor r(i+36) xor r(i+45) xor r(i+54) xor r(i+63);
      end loop;
      kb <= ka;
      tq <= tab(to_integer(ha));
      hq <= hist(to_integer(at(8 downto 0)));
      re <= rb;
      rf <= re;
      rg <= rf;
      de <= db;
      df <= de;
      dg <= df;
      ke <= far;
      kf <= ke;
      kg <= kf;
      ce <= cb;
      cf <= ce;
      cg <= cf;
      se <= sel(on_1 = '1', fb & tb & vb & chb, to_unsigned(0, 4));
      sf <= sel(on_1 = '1', se, to_unsigned(0, 4));
      sg <= sel(on_1 = '1', sf, to_unsigned(0, 4));
      for i in 0 to 8 loop
        ne(i) <= to_sl(hq(8*i+7 downto 8*i) /= re(8*i+7 downto 8*i));
      end loop;
      eg <= to_sl(ne = 0);
      -- (a byte that is not there must read 0)
      for i in 0 to 3 loop
        b(8*i+7 downto 8*i) <= sel(key = '1', cg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i) <= key;
      end loop;
      b(39 downto 32) <= sel(cm = '1', to_unsigned(2, 8), to_unsigned(0, 8));
      b(47 downto 40) <= sel(cm = '1', pd(7 downto 0), to_unsigned(0, 8));
      b(55 downto 48) <= sel(cm = '1', pd(15 downto 8), to_unsigned(0, 8));
      bv(4) <= cm;
      bv(5) <= cm;
      bv(6) <= cm;
      b(63 downto 56) <= sel(hasc = '1', c0, to_unsigned(0, 8));
      bv(7) <= hasc;
      b(71 downto 64) <= sel(cl = '1', pn(7 downto 0), to_unsigned(0, 8));
      bv(8) <= cl;
      b(79 downto 72) <= sel(cl = '1', pn(15 downto 8), to_unsigned(0, 8));
      bv(9) <= cl;
      b(87 downto 80) <= sel(diff = '1', mapb(7 downto 0), to_unsigned(0, 8));
      bv(10) <= diff;
      b(95 downto 88) <= sel(diff = '1', mapb(15 downto 8), to_unsigned(0, 8));
      bv(11) <= diff;
      for i in 0 to 8 loop
        b(8*i+103 downto 8*i+96) <= sel(key = '1' or (diff = '1' and dg(i) = '1'), rg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i+12) <= key or (diff and dg(i));
      end loop;
      mk <= key and begun;
      -- the end: a clock behind the last token
      fe <= fl and on_1;
      me <= fe and on_1;
      fill <= nl(4 downto 0);
      tk <= sel(pl(4) = '1', r_4(175 downto 0) & to_unsigned(0, 128), r_4);
      wr <= full and on_1;
      left <= smk(0) and on_1;
      en <= smk(1) and on_1;
      some <= to_sl(fill /= 0);
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if va = '1' then
        ka <= ka + 1;
        hist(to_integer(ka(8 downto 0))) <= ra;
        tab(to_integer(ha)) <= ka;
      end if;
    end if;
  end process;

  dc <= kb - tq;

  hot <= to_sl(pend = '1' and kind = 2);
  process (ck)
  begin
    if rising_edge(ck) then
      if vb = '1' and hot = '0' and dc >= 2 and dc <= 510 then far <= dc; end if;
    end if;
  end process;

  xf <= sg(3);

  process (ck)
  begin
    if rising_edge(ck) then
      if near = '0' then gone <= '0'; end if;
      if on_1 = '0' then
        begun <= '0';
        pend <= '0';
        gone <= '0';
        over <= '0';
        fl <= '0';
      else
        if key = '1' then
          begun <= '1';
          gone <= begun;
          bn <= to_unsigned(1, 16);
        end if;
        if row_1 = '1' and bn < 512 then bn <= bn + 1; end if;
        if key = '1' or diff = '1' or fl = '1' then pend <= '0'; end if;
        if more = '1' then pn <= pn + 1; end if;
        if begin_1 = '1' then
          pend <= '1';
          pn <= to_unsigned(1, 16);
          pd <= kg;
          kind <= sel(again = '1', to_unsigned(0, 2), sel(tick = '1', to_unsigned(1, 2), to_unsigned(2, 2)));
        end if;
        if xf = '1' then fl <= '1'; end if;
        if fl = '1' then
          fl <= '0';
          over <= '1';
        end if;
      end if;
    end if;
  end process;

  z_t <= me & mk;
  -- the squeeze
  z : entity work.trace_squeeze generic map (N_P => 21)
    port map (
      ck => ck,
      b => b,
      v => bv,
      t => z_t,
      o => sq,
      n => sn,
      ot => smk
    );

  -- Q: the word
  ac <= to_unsigned(0, 152) & acc;
  w <= on_1 and (wr or ((left or en) and some));
  we <= w;
  wa <= blk & bp;
  m <= ac or tk;
  wd <= m(151 downto 0) when wr = '1' else acc;
  used <= resize(bp, 16) + to_u(w, 16);

  process (ck)
  begin
    if rising_edge(ck) then
      near <= to_sl(bp >= BW-16);
      if on_1 = '0' then
        acc <= (others => '0');
        bp <= (others => '0');
        blk <= (others => '0');
        wrap <= '0';
        done <= '0';
      else
        if left = '1' then
          acc <= tk(151 downto 0);
          bp <= (others => '0');
          near <= '0';
          blk <= blk + 1;
          if blk = 7 then wrap <= '1'; end if;
        else
          acc <= sel(wr = '1', m(303 downto 152), m(151 downto 0));
          if w = '1' then bp <= bp + 1; end if;
        end if;
        if left = '1' or en = '1' then
          for i_1 in 0 to 7 loop
            if blk = i_1 then dir(16*i_1+15 downto 16*i_1) <= used; end if;
          end loop;
        end if;
        if en = '1' then done <= '1'; end if;
      end if;
    end if;
  end process;
end architecture;

-- on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
-- Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_delta_rb16 is
  generic (
    AW : natural := 12
  );
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    row : in unsigned(127 downto 0);
    v : in std_logic;
    fin : in std_logic;
    cyc : in unsigned(31 downto 0);
    we : out std_logic;
    wa : out unsigned(AW-1 downto 0);
    wd : out unsigned(215 downto 0);
    left : buffer std_logic := '0';
    done : out std_logic := '0';
    dir : out unsigned(127 downto 0) := (others => '0');
    blk : buffer unsigned(2 downto 0) := (others => '0');
    wrap : out std_logic := '0'
  );
end entity;

architecture rtl of trace_delta_rb16 is
  constant BW : natural := 2**(AW - 3);   -- words of a block
  -- few words left in the block
  signal near : std_logic := '0';
  signal gc : unsigned(7 downto 0) := (others => '0');
  signal p : unsigned(135 downto 0) := (others => '0');
  signal ra : unsigned(135 downto 0) := (others => '0');
  signal da : unsigned(16 downto 0) := (others => '0');
  signal va : std_logic := '0';
  signal ta : std_logic := '0';
  signal fa : std_logic := '0';
  signal ca : unsigned(31 downto 0) := (others => '0');
  signal rb : unsigned(135 downto 0) := (others => '0');
  signal db : unsigned(16 downto 0) := (others => '0');
  signal chb : std_logic := '0';
  signal vb : std_logic := '0';
  signal tb : std_logic := '0';
  signal fb : std_logic := '0';
  signal cb : unsigned(31 downto 0) := (others => '0');
  signal ka : unsigned(15 downto 0) := (others => '0');
  signal kb : unsigned(15 downto 0) := (others => '0');
  signal ha : unsigned(8 downto 0) := (others => '0');
  signal tq : unsigned(15 downto 0) := (others => '0');
  signal far : unsigned(15 downto 0) := (others => '0');
  signal re : unsigned(135 downto 0) := (others => '0');
  signal rf : unsigned(135 downto 0) := (others => '0');
  signal rg : unsigned(135 downto 0) := (others => '0');
  signal hq : unsigned(135 downto 0) := (others => '0');
  signal ne : unsigned(16 downto 0) := (others => '0');
  signal eg : std_logic := '0';
  signal de : unsigned(16 downto 0) := (others => '0');
  signal df : unsigned(16 downto 0) := (others => '0');
  signal dg : unsigned(16 downto 0) := (others => '0');
  signal ke : unsigned(15 downto 0) := (others => '0');
  signal kf : unsigned(15 downto 0) := (others => '0');
  signal kg : unsigned(15 downto 0) := (others => '0');
  signal ce : unsigned(31 downto 0) := (others => '0');
  signal cf : unsigned(31 downto 0) := (others => '0');
  signal cg : unsigned(31 downto 0) := (others => '0');
  signal se : unsigned(3 downto 0) := (others => '0');
  signal sf : unsigned(3 downto 0) := (others => '0');
  signal sg : unsigned(3 downto 0) := (others => '0');
  signal begun : std_logic := '0';
  signal pend : std_logic := '0';
  signal kind : unsigned(1 downto 0) := (others => '0');
  signal pn : unsigned(15 downto 0) := (others => '0');
  signal pd : unsigned(15 downto 0) := (others => '0');
  signal gone : std_logic := '0';
  signal over : std_logic := '0';
  signal fl : std_logic := '0';
  -- records of the block so far, HIST at most
  signal bn : unsigned(15 downto 0) := (others => '0');
  signal b : unsigned(239 downto 0) := (others => '0');
  signal bv : unsigned(29 downto 0) := (others => '0');
  signal mk : std_logic := '0';
  signal me : std_logic := '0';
  signal fe : std_logic := '0';
  signal sq : unsigned(239 downto 0);
  signal sn : unsigned(4 downto 0);
  signal smk : unsigned(1 downto 0);
  signal fill : unsigned(4 downto 0) := (others => '0');
  signal tk : unsigned(431 downto 0) := (others => '0');
  signal wr : std_logic := '0';
  signal en : std_logic := '0';
  signal some : std_logic := '0';
  signal acc : unsigned(215 downto 0) := (others => '0');
  signal bp : unsigned(AW-4 downto 0) := (others => '0');
  attribute ram_style : string;
  type hist_t is array (0 to 511) of unsigned(135 downto 0);
  signal hist : hist_t;
  attribute ram_style of hist : signal is "block";
  type tab_t is array (0 to 511) of unsigned(15 downto 0);
  signal tab : tab_t;
  attribute ram_style of tab : signal is "block";
  signal r : unsigned(135 downto 0);
  signal at : unsigned(15 downto 0);
  signal xv : std_logic;
  signal key : std_logic;
  signal xt : std_logic;
  signal tick : std_logic;
  signal xch : std_logic;
  signal row_1 : std_logic;
  signal room : std_logic;
  signal more : std_logic;
  signal back : std_logic;
  signal again : std_logic;
  signal begin_1 : std_logic;
  signal diff : std_logic;
  signal cut : std_logic;
  signal cm : std_logic;
  signal hasc : std_logic;
  signal long : std_logic;
  signal c0 : unsigned(7 downto 0);
  signal cl : std_logic;
  signal mapb : unsigned(23 downto 0);
  signal pl : unsigned(4 downto 0);
  signal nf : unsigned(5 downto 0);
  signal full : std_logic;
  signal nl : unsigned(5 downto 0);
  signal sw : unsigned(431 downto 0);
  signal r_1 : unsigned(431 downto 0);
  signal r_2 : unsigned(431 downto 0);
  signal r_3 : unsigned(431 downto 0);
  signal r_4 : unsigned(431 downto 0);
  signal dc : unsigned(15 downto 0);
  signal hot : std_logic;
  signal xf : std_logic;
  signal z_t : unsigned(1 downto 0);
  signal ac : unsigned(431 downto 0);
  signal w : std_logic;
  signal m : unsigned(431 downto 0);
  signal used : unsigned(15 downto 0);
begin
  -- A: the record, and its bytes that differ from the record before
  r <= row & gc;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' or on_1 = '0' then
        gc <= (others => '0');
      else
        gc <= gc + 1;
      end if;
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' then p <= r; end if;
    end if;
  end process;

  at <= kb - far;
  xv <= sg(1);
  key <= xv and (not begun or (near and not gone));
  xt <= sg(2);
  tick <= xt and begun and not fl and not over;
  xch <= sg(0);
  row_1 <= xv and not key;
  room <= to_sl(pn /= 65535);
  more <= to_sl(pend = '1' and room = '1' and ((row_1 = '1' and ((kind = 0 and xch = '0') or (kind = 2 and eg = '1' and kg = pd))) or (tick = '1' and kind = 1)));
  back <= to_sl(row_1 = '1' and more = '0' and xch = '1' and eg = '1' and kg <= bn and kg /= 0);
  again <= row_1 and not more and not xch;
  begin_1 <= again or back or (tick and not more);
  diff <= row_1 and not more and xch and not back;
  cut <= pend and (key or diff or begin_1 or fl);
  cm <= to_sl(cut = '1' and kind = 2);
  hasc <= cut or key;
  long <= to_sl(pn > 62);
  c0 <= sel(pend = '0', to_unsigned(0, 8), sel(long = '1', to_unsigned(63, 6), pn(5 downto 0)) & to_sl(kind = 1) & '0');
  cl <= cut and long;
  mapb <= to_unsigned(0, 6) & dg & '1';
  -- P: the place of this clock's bytes in the word being filled (fill <= WB)
  pl <= sel(smk(0) = '1', to_unsigned(0, 5), fill);
  nf <= resize(pl, 6) + resize(sn, 6);
  full <= to_sl(nf >= 27 and smk(0) = '0');
  nl <= sel(on_1 = '0', to_unsigned(0, 6), sel(full = '1', nf - 27, nf));
  sw <= to_unsigned(0, 216) & sq(215 downto 0);
  r_1 <= sel(pl(0) = '1', sw(423 downto 0) & to_unsigned(0, 8), sw);
  r_2 <= sel(pl(1) = '1', r_1(415 downto 0) & to_unsigned(0, 16), r_1);
  r_3 <= sel(pl(2) = '1', r_2(399 downto 0) & to_unsigned(0, 32), r_2);
  r_4 <= sel(pl(3) = '1', r_3(367 downto 0) & to_unsigned(0, 64), r_3);
  process (ck)
  begin
    if rising_edge(ck) then
      ra <= r;
      for i in 0 to 16 loop
        da(i) <= to_sl(r(8*i+7 downto 8*i) /= p(8*i+7 downto 8*i));
      end loop;
      va <= v and on_1;
      ta <= to_sl(v = '0' and on_1 = '1' and gc = 255);
      fa <= fin and on_1;
      ca <= cyc;
      -- B
      rb <= ra;
      db <= da;
      chb <= to_sl(da /= 0);
      vb <= va and on_1;
      tb <= ta and on_1;
      fb <= fa and on_1;
      cb <= ca;
      ha(0) <= r(0) xor r(9) xor r(18) xor r(27) xor r(36) xor r(45) xor r(54) xor r(63) xor r(72) xor r(81) xor r(90) xor r(99) xor r(108) xor r(117) xor r(126) xor r(135);
      for i in 0 to 7 loop
        ha(i+1) <= r(i+1) xor r(i+10) xor r(i+19) xor r(i+28) xor r(i+37) xor r(i+46) xor r(i+55) xor r(i+64) xor r(i+73) xor r(i+82) xor r(i+91) xor r(i+100) xor r(i+109) xor r(i+118) xor r(i+127);
      end loop;
      kb <= ka;
      tq <= tab(to_integer(ha));
      hq <= hist(to_integer(at(8 downto 0)));
      re <= rb;
      rf <= re;
      rg <= rf;
      de <= db;
      df <= de;
      dg <= df;
      ke <= far;
      kf <= ke;
      kg <= kf;
      ce <= cb;
      cf <= ce;
      cg <= cf;
      se <= sel(on_1 = '1', fb & tb & vb & chb, to_unsigned(0, 4));
      sf <= sel(on_1 = '1', se, to_unsigned(0, 4));
      sg <= sel(on_1 = '1', sf, to_unsigned(0, 4));
      for i in 0 to 16 loop
        ne(i) <= to_sl(hq(8*i+7 downto 8*i) /= re(8*i+7 downto 8*i));
      end loop;
      eg <= to_sl(ne = 0);
      -- (a byte that is not there must read 0)
      for i in 0 to 3 loop
        b(8*i+7 downto 8*i) <= sel(key = '1', cg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i) <= key;
      end loop;
      b(39 downto 32) <= sel(cm = '1', to_unsigned(2, 8), to_unsigned(0, 8));
      b(47 downto 40) <= sel(cm = '1', pd(7 downto 0), to_unsigned(0, 8));
      b(55 downto 48) <= sel(cm = '1', pd(15 downto 8), to_unsigned(0, 8));
      bv(4) <= cm;
      bv(5) <= cm;
      bv(6) <= cm;
      b(63 downto 56) <= sel(hasc = '1', c0, to_unsigned(0, 8));
      bv(7) <= hasc;
      b(71 downto 64) <= sel(cl = '1', pn(7 downto 0), to_unsigned(0, 8));
      bv(8) <= cl;
      b(79 downto 72) <= sel(cl = '1', pn(15 downto 8), to_unsigned(0, 8));
      bv(9) <= cl;
      for i in 0 to 2 loop
        b(8*i+87 downto 8*i+80) <= sel(diff = '1', mapb(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i+10) <= diff;
      end loop;
      for i in 0 to 16 loop
        b(8*i+111 downto 8*i+104) <= sel(key = '1' or (diff = '1' and dg(i) = '1'), rg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i+13) <= key or (diff and dg(i));
      end loop;
      mk <= key and begun;
      -- the end: a clock behind the last token
      fe <= fl and on_1;
      me <= fe and on_1;
      fill <= nl(4 downto 0);
      tk <= sel(pl(4) = '1', r_4(303 downto 0) & to_unsigned(0, 128), r_4);
      wr <= full and on_1;
      left <= smk(0) and on_1;
      en <= smk(1) and on_1;
      some <= to_sl(fill /= 0);
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if va = '1' then
        ka <= ka + 1;
        hist(to_integer(ka(8 downto 0))) <= ra;
        tab(to_integer(ha)) <= ka;
      end if;
    end if;
  end process;

  dc <= kb - tq;

  hot <= to_sl(pend = '1' and kind = 2);
  process (ck)
  begin
    if rising_edge(ck) then
      if vb = '1' and hot = '0' and dc >= 2 and dc <= 510 then far <= dc; end if;
    end if;
  end process;

  xf <= sg(3);

  process (ck)
  begin
    if rising_edge(ck) then
      if near = '0' then gone <= '0'; end if;
      if on_1 = '0' then
        begun <= '0';
        pend <= '0';
        gone <= '0';
        over <= '0';
        fl <= '0';
      else
        if key = '1' then
          begun <= '1';
          gone <= begun;
          bn <= to_unsigned(1, 16);
        end if;
        if row_1 = '1' and bn < 512 then bn <= bn + 1; end if;
        if key = '1' or diff = '1' or fl = '1' then pend <= '0'; end if;
        if more = '1' then pn <= pn + 1; end if;
        if begin_1 = '1' then
          pend <= '1';
          pn <= to_unsigned(1, 16);
          pd <= kg;
          kind <= sel(again = '1', to_unsigned(0, 2), sel(tick = '1', to_unsigned(1, 2), to_unsigned(2, 2)));
        end if;
        if xf = '1' then fl <= '1'; end if;
        if fl = '1' then
          fl <= '0';
          over <= '1';
        end if;
      end if;
    end if;
  end process;

  z_t <= me & mk;
  -- the squeeze
  z : entity work.trace_squeeze generic map (N_P => 30)
    port map (
      ck => ck,
      b => b,
      v => bv,
      t => z_t,
      o => sq,
      n => sn,
      ot => smk
    );

  -- Q: the word
  ac <= to_unsigned(0, 216) & acc;
  w <= on_1 and (wr or ((left or en) and some));
  we <= w;
  wa <= blk & bp;
  m <= ac or tk;
  wd <= m(215 downto 0) when wr = '1' else acc;
  used <= resize(bp, 16) + to_u(w, 16);

  process (ck)
  begin
    if rising_edge(ck) then
      near <= to_sl(bp >= BW-16);
      if on_1 = '0' then
        acc <= (others => '0');
        bp <= (others => '0');
        blk <= (others => '0');
        wrap <= '0';
        done <= '0';
      else
        if left = '1' then
          acc <= tk(215 downto 0);
          bp <= (others => '0');
          near <= '0';
          blk <= blk + 1;
          if blk = 7 then wrap <= '1'; end if;
        else
          acc <= sel(wr = '1', m(431 downto 216), m(215 downto 0));
          if w = '1' then bp <= bp + 1; end if;
        end if;
        if left = '1' or en = '1' then
          for i_1 in 0 to 7 loop
            if blk = i_1 then dir(16*i_1+15 downto 16*i_1) <= used; end if;
          end loop;
        end if;
        if en = '1' then done <= '1'; end if;
      end if;
    end if;
  end process;
end architecture;

-- on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
-- Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_delta_rb32 is
  generic (
    AW : natural := 11
  );
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    row : in unsigned(255 downto 0);
    v : in std_logic;
    fin : in std_logic;
    cyc : in unsigned(31 downto 0);
    we : out std_logic;
    wa : out unsigned(AW-1 downto 0);
    wd : out unsigned(351 downto 0);
    left : buffer std_logic := '0';
    done : out std_logic := '0';
    dir : out unsigned(127 downto 0) := (others => '0');
    blk : buffer unsigned(2 downto 0) := (others => '0');
    wrap : out std_logic := '0'
  );
end entity;

architecture rtl of trace_delta_rb32 is
  constant BW : natural := 2**(AW - 3);   -- words of a block
  -- few words left in the block
  signal near : std_logic := '0';
  signal gc : unsigned(7 downto 0) := (others => '0');
  signal p : unsigned(263 downto 0) := (others => '0');
  signal ra : unsigned(263 downto 0) := (others => '0');
  signal da : unsigned(32 downto 0) := (others => '0');
  signal va : std_logic := '0';
  signal ta : std_logic := '0';
  signal fa : std_logic := '0';
  signal ca : unsigned(31 downto 0) := (others => '0');
  signal rb : unsigned(263 downto 0) := (others => '0');
  signal db : unsigned(32 downto 0) := (others => '0');
  signal chb : std_logic := '0';
  signal vb : std_logic := '0';
  signal tb : std_logic := '0';
  signal fb : std_logic := '0';
  signal cb : unsigned(31 downto 0) := (others => '0');
  signal ka : unsigned(15 downto 0) := (others => '0');
  signal kb : unsigned(15 downto 0) := (others => '0');
  signal ha : unsigned(8 downto 0) := (others => '0');
  signal tq : unsigned(15 downto 0) := (others => '0');
  signal far : unsigned(15 downto 0) := (others => '0');
  signal re : unsigned(263 downto 0) := (others => '0');
  signal rf : unsigned(263 downto 0) := (others => '0');
  signal rg : unsigned(263 downto 0) := (others => '0');
  signal hq : unsigned(263 downto 0) := (others => '0');
  signal ne : unsigned(32 downto 0) := (others => '0');
  signal eg : std_logic := '0';
  signal de : unsigned(32 downto 0) := (others => '0');
  signal df : unsigned(32 downto 0) := (others => '0');
  signal dg : unsigned(32 downto 0) := (others => '0');
  signal ke : unsigned(15 downto 0) := (others => '0');
  signal kf : unsigned(15 downto 0) := (others => '0');
  signal kg : unsigned(15 downto 0) := (others => '0');
  signal ce : unsigned(31 downto 0) := (others => '0');
  signal cf : unsigned(31 downto 0) := (others => '0');
  signal cg : unsigned(31 downto 0) := (others => '0');
  signal se : unsigned(3 downto 0) := (others => '0');
  signal sf : unsigned(3 downto 0) := (others => '0');
  signal sg : unsigned(3 downto 0) := (others => '0');
  signal begun : std_logic := '0';
  signal pend : std_logic := '0';
  signal kind : unsigned(1 downto 0) := (others => '0');
  signal pn : unsigned(15 downto 0) := (others => '0');
  signal pd : unsigned(15 downto 0) := (others => '0');
  signal gone : std_logic := '0';
  signal over : std_logic := '0';
  signal fl : std_logic := '0';
  -- records of the block so far, HIST at most
  signal bn : unsigned(15 downto 0) := (others => '0');
  signal b : unsigned(383 downto 0) := (others => '0');
  signal bv : unsigned(47 downto 0) := (others => '0');
  signal mk : std_logic := '0';
  signal me : std_logic := '0';
  signal fe : std_logic := '0';
  signal sq : unsigned(383 downto 0);
  signal sn : unsigned(5 downto 0);
  signal smk : unsigned(1 downto 0);
  signal fill : unsigned(5 downto 0) := (others => '0');
  signal tk : unsigned(703 downto 0) := (others => '0');
  signal wr : std_logic := '0';
  signal en : std_logic := '0';
  signal some : std_logic := '0';
  signal acc : unsigned(351 downto 0) := (others => '0');
  signal bp : unsigned(AW-4 downto 0) := (others => '0');
  attribute ram_style : string;
  type hist_t is array (0 to 511) of unsigned(263 downto 0);
  signal hist : hist_t;
  attribute ram_style of hist : signal is "block";
  type tab_t is array (0 to 511) of unsigned(15 downto 0);
  signal tab : tab_t;
  attribute ram_style of tab : signal is "block";
  signal r : unsigned(263 downto 0);
  signal at : unsigned(15 downto 0);
  signal xv : std_logic;
  signal key : std_logic;
  signal xt : std_logic;
  signal tick : std_logic;
  signal xch : std_logic;
  signal row_1 : std_logic;
  signal room : std_logic;
  signal more : std_logic;
  signal back : std_logic;
  signal again : std_logic;
  signal begin_1 : std_logic;
  signal diff : std_logic;
  signal cut : std_logic;
  signal cm : std_logic;
  signal hasc : std_logic;
  signal long : std_logic;
  signal c0 : unsigned(7 downto 0);
  signal cl : std_logic;
  signal mapb : unsigned(39 downto 0);
  signal pl : unsigned(5 downto 0);
  signal nf : unsigned(6 downto 0);
  signal full : std_logic;
  signal nl : unsigned(6 downto 0);
  signal sw : unsigned(703 downto 0);
  signal r_1 : unsigned(703 downto 0);
  signal r_2 : unsigned(703 downto 0);
  signal r_3 : unsigned(703 downto 0);
  signal r_4 : unsigned(703 downto 0);
  signal r_5 : unsigned(703 downto 0);
  signal dc : unsigned(15 downto 0);
  signal hot : std_logic;
  signal xf : std_logic;
  signal z_t : unsigned(1 downto 0);
  signal ac : unsigned(703 downto 0);
  signal w : std_logic;
  signal m : unsigned(703 downto 0);
  signal used : unsigned(15 downto 0);
begin
  -- A: the record, and its bytes that differ from the record before
  r <= row & gc;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' or on_1 = '0' then
        gc <= (others => '0');
      else
        gc <= gc + 1;
      end if;
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if v = '1' then p <= r; end if;
    end if;
  end process;

  at <= kb - far;
  xv <= sg(1);
  key <= xv and (not begun or (near and not gone));
  xt <= sg(2);
  tick <= xt and begun and not fl and not over;
  xch <= sg(0);
  row_1 <= xv and not key;
  room <= to_sl(pn /= 65535);
  more <= to_sl(pend = '1' and room = '1' and ((row_1 = '1' and ((kind = 0 and xch = '0') or (kind = 2 and eg = '1' and kg = pd))) or (tick = '1' and kind = 1)));
  back <= to_sl(row_1 = '1' and more = '0' and xch = '1' and eg = '1' and kg <= bn and kg /= 0);
  again <= row_1 and not more and not xch;
  begin_1 <= again or back or (tick and not more);
  diff <= row_1 and not more and xch and not back;
  cut <= pend and (key or diff or begin_1 or fl);
  cm <= to_sl(cut = '1' and kind = 2);
  hasc <= cut or key;
  long <= to_sl(pn > 62);
  c0 <= sel(pend = '0', to_unsigned(0, 8), sel(long = '1', to_unsigned(63, 6), pn(5 downto 0)) & to_sl(kind = 1) & '0');
  cl <= cut and long;
  mapb <= to_unsigned(0, 6) & dg & '1';
  -- P: the place of this clock's bytes in the word being filled (fill <= WB)
  pl <= sel(smk(0) = '1', to_unsigned(0, 6), fill);
  nf <= resize(pl, 7) + resize(sn, 7);
  full <= to_sl(nf >= 44 and smk(0) = '0');
  nl <= sel(on_1 = '0', to_unsigned(0, 7), sel(full = '1', nf - 44, nf));
  sw <= to_unsigned(0, 352) & sq(351 downto 0);
  r_1 <= sel(pl(0) = '1', sw(695 downto 0) & to_unsigned(0, 8), sw);
  r_2 <= sel(pl(1) = '1', r_1(687 downto 0) & to_unsigned(0, 16), r_1);
  r_3 <= sel(pl(2) = '1', r_2(671 downto 0) & to_unsigned(0, 32), r_2);
  r_4 <= sel(pl(3) = '1', r_3(639 downto 0) & to_unsigned(0, 64), r_3);
  r_5 <= sel(pl(4) = '1', r_4(575 downto 0) & to_unsigned(0, 128), r_4);
  process (ck)
  begin
    if rising_edge(ck) then
      ra <= r;
      for i in 0 to 32 loop
        da(i) <= to_sl(r(8*i+7 downto 8*i) /= p(8*i+7 downto 8*i));
      end loop;
      va <= v and on_1;
      ta <= to_sl(v = '0' and on_1 = '1' and gc = 255);
      fa <= fin and on_1;
      ca <= cyc;
      -- B
      rb <= ra;
      db <= da;
      chb <= to_sl(da /= 0);
      vb <= va and on_1;
      tb <= ta and on_1;
      fb <= fa and on_1;
      cb <= ca;
      ha(0) <= r(0) xor r(9) xor r(18) xor r(27) xor r(36) xor r(45) xor r(54) xor r(63) xor r(72) xor r(81) xor r(90) xor r(99) xor r(108) xor r(117) xor r(126) xor r(135) xor r(144) xor r(153) xor r(162) xor r(171) xor r(180) xor r(189) xor r(198) xor r(207) xor r(216) xor r(225) xor r(234) xor r(243) xor r(252) xor r(261);
      ha(1) <= r(1) xor r(10) xor r(19) xor r(28) xor r(37) xor r(46) xor r(55) xor r(64) xor r(73) xor r(82) xor r(91) xor r(100) xor r(109) xor r(118) xor r(127) xor r(136) xor r(145) xor r(154) xor r(163) xor r(172) xor r(181) xor r(190) xor r(199) xor r(208) xor r(217) xor r(226) xor r(235) xor r(244) xor r(253) xor r(262);
      ha(2) <= r(2) xor r(11) xor r(20) xor r(29) xor r(38) xor r(47) xor r(56) xor r(65) xor r(74) xor r(83) xor r(92) xor r(101) xor r(110) xor r(119) xor r(128) xor r(137) xor r(146) xor r(155) xor r(164) xor r(173) xor r(182) xor r(191) xor r(200) xor r(209) xor r(218) xor r(227) xor r(236) xor r(245) xor r(254) xor r(263);
      for i in 0 to 5 loop
        ha(i+3) <= r(i+3) xor r(i+12) xor r(i+21) xor r(i+30) xor r(i+39) xor r(i+48) xor r(i+57) xor r(i+66) xor r(i+75) xor r(i+84) xor r(i+93) xor r(i+102) xor r(i+111) xor r(i+120) xor r(i+129) xor r(i+138) xor r(i+147) xor r(i+156) xor r(i+165) xor r(i+174) xor r(i+183) xor r(i+192) xor r(i+201) xor r(i+210) xor r(i+219) xor r(i+228) xor r(i+237) xor r(i+246) xor r(i+255);
      end loop;
      kb <= ka;
      tq <= tab(to_integer(ha));
      hq <= hist(to_integer(at(8 downto 0)));
      re <= rb;
      rf <= re;
      rg <= rf;
      de <= db;
      df <= de;
      dg <= df;
      ke <= far;
      kf <= ke;
      kg <= kf;
      ce <= cb;
      cf <= ce;
      cg <= cf;
      se <= sel(on_1 = '1', fb & tb & vb & chb, to_unsigned(0, 4));
      sf <= sel(on_1 = '1', se, to_unsigned(0, 4));
      sg <= sel(on_1 = '1', sf, to_unsigned(0, 4));
      for i in 0 to 32 loop
        ne(i) <= to_sl(hq(8*i+7 downto 8*i) /= re(8*i+7 downto 8*i));
      end loop;
      eg <= to_sl(ne = 0);
      -- (a byte that is not there must read 0)
      for i in 0 to 3 loop
        b(8*i+7 downto 8*i) <= sel(key = '1', cg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i) <= key;
      end loop;
      b(39 downto 32) <= sel(cm = '1', to_unsigned(2, 8), to_unsigned(0, 8));
      b(47 downto 40) <= sel(cm = '1', pd(7 downto 0), to_unsigned(0, 8));
      b(55 downto 48) <= sel(cm = '1', pd(15 downto 8), to_unsigned(0, 8));
      bv(4) <= cm;
      bv(5) <= cm;
      bv(6) <= cm;
      b(63 downto 56) <= sel(hasc = '1', c0, to_unsigned(0, 8));
      bv(7) <= hasc;
      b(71 downto 64) <= sel(cl = '1', pn(7 downto 0), to_unsigned(0, 8));
      bv(8) <= cl;
      b(79 downto 72) <= sel(cl = '1', pn(15 downto 8), to_unsigned(0, 8));
      bv(9) <= cl;
      for i in 0 to 4 loop
        b(8*i+87 downto 8*i+80) <= sel(diff = '1', mapb(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i+10) <= diff;
      end loop;
      for i in 0 to 32 loop
        b(8*i+127 downto 8*i+120) <= sel(key = '1' or (diff = '1' and dg(i) = '1'), rg(8*i+7 downto 8*i), to_unsigned(0, 8));
        bv(i+15) <= key or (diff and dg(i));
      end loop;
      mk <= key and begun;
      -- the end: a clock behind the last token
      fe <= fl and on_1;
      me <= fe and on_1;
      fill <= nl(5 downto 0);
      tk <= sel(pl(5) = '1', r_5(447 downto 0) & to_unsigned(0, 256), r_5);
      wr <= full and on_1;
      left <= smk(0) and on_1;
      en <= smk(1) and on_1;
      some <= to_sl(fill /= 0);
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if va = '1' then
        ka <= ka + 1;
        hist(to_integer(ka(8 downto 0))) <= ra;
        tab(to_integer(ha)) <= ka;
      end if;
    end if;
  end process;

  dc <= kb - tq;

  hot <= to_sl(pend = '1' and kind = 2);
  process (ck)
  begin
    if rising_edge(ck) then
      if vb = '1' and hot = '0' and dc >= 2 and dc <= 510 then far <= dc; end if;
    end if;
  end process;

  xf <= sg(3);

  process (ck)
  begin
    if rising_edge(ck) then
      if near = '0' then gone <= '0'; end if;
      if on_1 = '0' then
        begun <= '0';
        pend <= '0';
        gone <= '0';
        over <= '0';
        fl <= '0';
      else
        if key = '1' then
          begun <= '1';
          gone <= begun;
          bn <= to_unsigned(1, 16);
        end if;
        if row_1 = '1' and bn < 512 then bn <= bn + 1; end if;
        if key = '1' or diff = '1' or fl = '1' then pend <= '0'; end if;
        if more = '1' then pn <= pn + 1; end if;
        if begin_1 = '1' then
          pend <= '1';
          pn <= to_unsigned(1, 16);
          pd <= kg;
          kind <= sel(again = '1', to_unsigned(0, 2), sel(tick = '1', to_unsigned(1, 2), to_unsigned(2, 2)));
        end if;
        if xf = '1' then fl <= '1'; end if;
        if fl = '1' then
          fl <= '0';
          over <= '1';
        end if;
      end if;
    end if;
  end process;

  z_t <= me & mk;
  -- the squeeze
  z : entity work.trace_squeeze generic map (N_P => 48)
    port map (
      ck => ck,
      b => b,
      v => bv,
      t => z_t,
      o => sq,
      n => sn,
      ot => smk
    );

  -- Q: the word
  ac <= to_unsigned(0, 352) & acc;
  w <= on_1 and (wr or ((left or en) and some));
  we <= w;
  wa <= blk & bp;
  m <= ac or tk;
  wd <= m(351 downto 0) when wr = '1' else acc;
  used <= resize(bp, 16) + to_u(w, 16);

  process (ck)
  begin
    if rising_edge(ck) then
      near <= to_sl(bp >= BW-17);
      if on_1 = '0' then
        acc <= (others => '0');
        bp <= (others => '0');
        blk <= (others => '0');
        wrap <= '0';
        done <= '0';
      else
        if left = '1' then
          acc <= tk(351 downto 0);
          bp <= (others => '0');
          near <= '0';
          blk <= blk + 1;
          if blk = 7 then wrap <= '1'; end if;
        else
          acc <= sel(wr = '1', m(703 downto 352), m(351 downto 0));
          if w = '1' then bp <= bp + 1; end if;
        end if;
        if left = '1' or en = '1' then
          for i_1 in 0 to 7 loop
            if blk = i_1 then dir(16*i_1+15 downto 16*i_1) <= used; end if;
          end loop;
        end if;
        if en = '1' then done <= '1'; end if;
      end if;
    end if;
  end process;
end architecture;

-- on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
-- Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_delta is
  generic (
    RB_P : natural := 4;
    AW : natural := 10;
    WB : natural := 15
  );
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    row : in unsigned(8*RB_P-1 downto 0);
    v : in std_logic;
    fin : in std_logic;
    cyc : in unsigned(31 downto 0);
    we : out std_logic;
    wa : out unsigned(AW-1 downto 0);
    wd : out unsigned(8*WB-1 downto 0);
    left : out std_logic;
    done : out std_logic;
    dir : out unsigned(127 downto 0);
    blk : out unsigned(2 downto 0);
    wrap : out std_logic
  );
end entity;

architecture rtl of trace_delta is
begin
  rb4 : if RB_P = 4 generate
    u : entity work.trace_delta_rb4 generic map (AW => AW) port map (
      ck => ck,
      on_1 => on_1,
      row => row,
      v => v,
      fin => fin,
      cyc => cyc,
      we => we,
      wa => wa,
      wd => wd,
      left => left,
      done => done,
      dir => dir,
      blk => blk,
      wrap => wrap
    );
  end generate;
  rb8 : if RB_P = 8 generate
    u : entity work.trace_delta_rb8 generic map (AW => AW) port map (
      ck => ck,
      on_1 => on_1,
      row => row,
      v => v,
      fin => fin,
      cyc => cyc,
      we => we,
      wa => wa,
      wd => wd,
      left => left,
      done => done,
      dir => dir,
      blk => blk,
      wrap => wrap
    );
  end generate;
  rb16 : if RB_P = 16 generate
    u : entity work.trace_delta_rb16 generic map (AW => AW) port map (
      ck => ck,
      on_1 => on_1,
      row => row,
      v => v,
      fin => fin,
      cyc => cyc,
      we => we,
      wa => wa,
      wd => wd,
      left => left,
      done => done,
      dir => dir,
      blk => blk,
      wrap => wrap
    );
  end generate;
  rb32 : if RB_P = 32 generate
    u : entity work.trace_delta_rb32 generic map (AW => AW) port map (
      ck => ck,
      on_1 => on_1,
      row => row,
      v => v,
      fin => fin,
      cyc => cyc,
      we => we,
      wa => wa,
      wd => wd,
      left => left,
      done => done,
      dir => dir,
      blk => blk,
      wrap => wrap
    );
  end generate;
  assert RB_P = 4 or RB_P = 8 or RB_P = 16 or RB_P = 32 report "RB_P_must_be_4_8_16_32" severity failure;
end architecture;

-- the buffer holds the blocks of trace_delta, with row matches over HIST rows.  The capture ends `post` rows after the trigger, or when six blocks have
-- been left since: the trigger's own block is always kept.  ext: the rows stored after the trigger, the blocks' lengths
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_zcapture is
  generic (
    RB : natural := 4;
    AW : natural := 10;
    WB : natural := 15
  );
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    frcd : in std_logic;
    tg : in unsigned(31 downto 0);
    row : in unsigned(8*RB-1 downto 0);
    v : in std_logic;
    hit : in std_logic;
    post : in unsigned(31 downto 0);
    busy : buffer std_logic := '0';
    done : out std_logic := '0';
    res_forced : out std_logic := '0';
    res_wp : out unsigned(AW-1 downto 0) := (others => '0');
    res_cnt : out unsigned(AW downto 0) := (others => '0');
    res_trow : out unsigned(AW-1 downto 0) := (others => '0');
    res_cyc : buffer unsigned(31 downto 0) := (others => '0');
    res_t0 : out unsigned(31 downto 0) := (others => '0');
    res_t1 : out unsigned(31 downto 0) := (others => '0');
    ext : out unsigned(159 downto 0);
    we : out std_logic;
    wa : out unsigned(AW-1 downto 0);
    wd : out unsigned(8*WB-1 downto 0)
  );
end entity;

architecture rtl of trace_zcapture is
  signal stop : std_logic := '0';
  signal pst : unsigned(31 downto 0) := (others => '0');
  signal aft : unsigned(31 downto 0) := (others => '0');
  signal seen : std_logic := '0';
  signal nl : unsigned(2 downto 0) := (others => '0');
  signal left : std_logic;
  signal dn : std_logic;
  signal dir : unsigned(127 downto 0);
  signal blk : unsigned(2 downto 0);
  signal wrap : std_logic;
  signal go : std_logic;
  signal st : std_logic;
  signal enough : std_logic;
  signal fin : std_logic;
begin
  go <= on_1 and not stop;
  st <= go and v;
  enough <= to_sl((st = '1' and ((seen = '1' and aft + 1 = pst) or (seen = '0' and hit = '1' and pst = 0))) or (seen = '1' and nl = 6));
  fin <= go and (enough or frcd);

  d : entity work.trace_delta generic map (RB_P => RB, AW => AW, WB => WB)
    port map (
      ck => ck,
      on_1 => on_1,
      row => row,
      v => st,
      fin => fin,
      cyc => res_cyc,
      we => we,
      wa => wa,
      wd => wd,
      left => left,
      done => dn,
      dir => dir,
      blk => blk,
      wrap => wrap
    );

  ext <= dir & aft;

  process (ck)
  begin
    if rising_edge(ck) then
      if on_1 = '0' then
        pst <= post;
        busy <= '0';
        stop <= '0';
        done <= '0';
        seen <= '0';
        aft <= (others => '0');
        nl <= (others => '0');
        res_forced <= '0';
        res_trow <= (others => '0');
        res_cyc <= (others => '0');
      else
        busy <= '1';
        if busy = '0' then res_t0 <= tg; end if;
        if go = '1' then
          res_cyc <= res_cyc + 1;
          res_t1 <= tg;
        end if;
        if st = '1' then
          if seen = '1' then
            aft <= aft + 1;
          elsif hit = '1' then
            seen <= '1';
          end if;
        end if;
        if seen = '1' and left = '1' and nl /= 6 then nl <= nl + 1; end if;
        if fin = '1' then
          stop <= '1';
          res_forced <= not enough;
        end if;
        -- the oldest block first: the one after the last, once the ring has gone round
        done <= dn;
        res_wp <= sel(wrap = '1', (blk + 1) & to_unsigned(0, AW-3), to_unsigned(0, AW));
        res_cnt <= sel(wrap = '1', to_unsigned(2**AW, AW+1), unsigned'('0' & blk & to_unsigned(0, AW-3)) + (2**(AW-3)));
      end if;
    end if;
  end process;
end architecture;

-- THE READOUT SIDE: everything in `rck`.  It keeps the settings, speaks the ring's frames and reads the RAM; inputs
-- marked async come from the traced side, `res` standing still while `done` is up.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_zport is
  generic (
    W : natural := 32;
    MW : natural := 120;
    CB : natural := 87;
    AW : natural := 10;
    ID : unsigned(31 downto 0) := to_unsigned(0, 32)
  );
  port (
    rck : in std_logic;
    rrst : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic;
    oarm : buffer std_logic := '0';
    ofrc : out std_logic := '0';
    otg : out unsigned(31 downto 0) := (others => '0');
    ocfg : buffer unsigned(8*CB-1 downto 0) := (others => '0');
    opost : out unsigned(31 downto 0) := (others => '0');
    busy : in std_logic;
    done : in std_logic;
    res_forced : in std_logic;
    res_wp : in unsigned(AW-1 downto 0);
    res_cnt : in unsigned(AW downto 0);
    res_trow : in unsigned(AW-1 downto 0);
    res_cyc : in unsigned(31 downto 0);
    res_t0 : in unsigned(31 downto 0);
    res_t1 : in unsigned(31 downto 0);
    ext : in unsigned(159 downto 0);
    ra : out unsigned(AW-1 downto 0);
    q : in unsigned(MW-1 downto 0)
  );
end entity;

architecture rtl of trace_zport is
  constant QB_N : natural := (MW + 7)/8;
  constant QB : unsigned(5 downto 0) := to_unsigned(QB_N, 6);   -- bytes of a RAM word: a row, or with compression what comes of one
  constant AB : natural := 4;   -- bytes of ARM's `post`
  constant MR_N : natural := larger(1, 64/QB_N);
  constant MR : unsigned(6 downto 0) := to_unsigned(MR_N, 7);   -- words in a DATA frame
  constant HB_N : natural := 39;
  constant HB : unsigned(5 downto 0) := to_unsigned(HB_N, 6);   -- bytes of HEAD
  constant SB : natural := larger(HB_N, QB_N) + 1;   -- the sender's shift register: the longest header or a word, and a byte of padding
  constant ERR_UNKNOWN : unsigned(2 downto 0) := to_unsigned(1, 3);
  constant ERR_ARMED : unsigned(2 downto 0) := to_unsigned(2, 3);
  constant ERR_EMPTY : unsigned(2 downto 0) := to_unsigned(3, 3);
  constant ERR_LENGTH : unsigned(2 downto 0) := to_unsigned(4, 3);
  constant OP_INFO : natural := 0;
  constant OP_LOAD : natural := 1;
  constant OP_ARM : natural := 2;
  constant OP_FORCE : natural := 3;
  constant OP_DISARM : natural := 4;
  constant OP_SEND : natural := 5;
  constant RE_INFO : unsigned(7 downto 0) := x"10";
  constant RE_HEAD : unsigned(7 downto 0) := x"11";
  constant RE_DATA : unsigned(7 downto 0) := x"12";
  constant RE_ERROR : unsigned(7 downto 0) := x"13";
  constant TRACE_VERSION : unsigned(7 downto 0) := to_unsigned(1, 8);
  type s_state_t is (S_IDLE, S_HOP, S_PASS, S_HOP0, S_OP, S_ARGS, S_EXEC, S_PICK, S_PUT, S_WORD);
  signal tbin : unsigned(31 downto 0) := (others => '0');
  signal busy_r_sync0 : std_logic := '0';   -- busy_r$sync0
  signal busy_r : std_logic := '0';
  signal done_r_sync0 : std_logic := '0';   -- done_r$sync0
  signal done_r : std_logic := '0';
  signal v0 : std_logic := '0';
  signal d0 : unsigned(7 downto 0) := (others => '0');
  signal l0 : std_logic := '0';
  signal v1 : std_logic := '0';
  signal d1 : unsigned(7 downto 0) := (others => '0');
  signal l1 : std_logic := '0';
  signal take : std_logic;
  signal want : std_logic := '0';
  signal told : std_logic := '0';
  signal pinfo : std_logic := '0';
  signal perr : unsigned(2 downto 0) := (others => '0');
  signal phead : std_logic := '0';
  signal pdata : std_logic := '0';
  signal k : unsigned(AW downto 0) := (others => '0');
  signal opc : unsigned(7 downto 0) := (others => '0');
  signal len : unsigned(15 downto 0) := (others => '0');
  signal arg : unsigned(31 downto 0) := (others => '0');
  signal sh : unsigned(8*SB-1 downto 0) := (others => '0');
  signal n : unsigned(5 downto 0) := (others => '0');
  signal rn : unsigned(6 downto 0) := (others => '0');
  signal mine : std_logic := '0';
  signal s_state : s_state_t := S_IDLE;
  signal tnx : unsigned(31 downto 0);
  signal inb : std_logic;
  signal own : std_logic;
begin

  tnx <= tbin + 1;
  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        busy_r_sync0 <= '0';
        busy_r <= '0';
        done_r_sync0 <= '0';
        done_r <= '0';
        tbin <= (others => '0');
        otg <= (others => '0');
      else
        busy_r_sync0 <= busy;
        busy_r <= busy_r_sync0;
        done_r_sync0 <= done;
        done_r <= done_r_sync0;
        tbin <= tbin + 1;
        for i in 0 to 30 loop
          otg(i) <= tnx(i) xor tnx(i+1);
        end loop;
        otg(31) <= tnx(31);
      end if;
    end if;
  end process;

  -- the ring's input register and its skid: `ready` is a flip-flop
  ri_ready <= not v1;

  inb <= ri.valid and not v1;
  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        v0 <= '0';
        d0 <= (others => '0');
        l0 <= '0';
        v1 <= '0';
        d1 <= (others => '0');
        l1 <= '0';
      elsif take = '1' or v0 = '0' then
        v0 <= v1 or inb;
        d0 <= sel(v1 = '1', d1, ri.data);
        l0 <= sel(v1 = '1', l1, ri.last);
        v1 <= '0';
      elsif inb = '1' then
        v1 <= '1';
        d1 <= ri.data;
        l1 <= ri.last;
      end if;
    end if;
  end process;

  own <= to_sl(pinfo = '1' or perr /= 0 or phead = '1' or pdata = '1');
  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        oarm <= '0';
        told <= '0';
        phead <= '0';
        pdata <= '0';
        k <= (others => '0');
        s_state <= S_IDLE;
        mine <= '0';
        len <= (others => '0');
        opc <= (others => '0');
        arg <= (others => '0');
        ocfg <= (others => '0');
        pinfo <= '0';
        perr <= (others => '0');
        opost <= (others => '0');
        want <= '0';
        ofrc <= '0';
        rn <= (others => '0');
        sh <= (others => '0');
        n <= (others => '0');
      else
        -- arming: a new capture begins only when the one before has cleared in `ck`
        if want = '1' and oarm = '0' and busy_r = '0' and done_r = '0' then oarm <= '1'; end if;
        if oarm = '1' and done_r = '1' and told = '0' then
          told <= '1';
          phead <= '1';
          pdata <= to_sl(res_cnt /= 0);
          k <= (others => '0');
        end if;
        case s_state is
          when S_IDLE =>
            if own = '1' and (mine = '1' or v0 = '0') then
              s_state <= S_PICK;
            elsif v0 = '1' then
              if d0 = 0 then
                s_state <= S_HOP0;
              else
                s_state <= S_HOP;
              end if;
            end if;
          -- a frame for someone else, or an answer: its hop steps, the rest passes
          when S_HOP =>
            mine <= '1';
            if v0 = '1' and ro_ready = '1' then
              if l0 = '1' then
                s_state <= S_IDLE;
              else
                s_state <= S_PASS;
              end if;
            end if;
          when S_PASS => if v0 = '1' and ro_ready = '1' and l0 = '1' then s_state <= S_IDLE; end if;
          -- a command for this unit
          when S_HOP0 =>
            len <= (others => '0');
            if l0 = '1' then
              s_state <= S_IDLE;
            else
              s_state <= S_OP;
            end if;
          when S_OP =>
            if v0 = '1' then
              opc <= d0;
              if l0 = '1' then
                s_state <= S_EXEC;
              else
                s_state <= S_ARGS;
              end if;
            end if;
          when S_ARGS =>
            if v0 = '1' then
              len <= len + 1;
              arg <= d0 & arg(31 downto 8);
              if opc = OP_LOAD and want = '0' then ocfg <= d0 & ocfg(8*CB-1 downto 8); end if;
              if l0 = '1' then s_state <= S_EXEC; end if;
            end if;
          when S_EXEC =>
            if opc = OP_INFO then pinfo <= '1'; end if;
            if opc = OP_LOAD then
              if want = '1' then
                perr <= ERR_ARMED;
              elsif len /= CB then
                perr <= ERR_LENGTH;
              end if;
            end if;
            if opc = OP_ARM then
              if want = '1' then
                perr <= ERR_ARMED;
              elsif len /= AB then
                perr <= ERR_LENGTH;
              else
                opost <= arg;
                want <= '1';
                told <= '0';
              end if;
            end if;
            if opc = OP_FORCE then
              if want = '1' then
                ofrc <= '1';
              else
                perr <= ERR_EMPTY;
              end if;
            end if;
            if opc = OP_DISARM then
              want <= '0';
              oarm <= '0';
              told <= '0';
              ofrc <= '0';
              phead <= '0';
              pdata <= '0';
            end if;
            if opc = OP_SEND then
              if told = '0' then
                perr <= ERR_EMPTY;
              elsif len /= 2 then
                perr <= ERR_LENGTH;
              else
                phead <= '1';
                pdata <= to_sl(arg(31 downto 16) < res_cnt);
                k <= arg(AW+16 downto 16);
              end if;
            end if;
            if opc > OP_SEND then perr <= ERR_UNKNOWN; end if;
            s_state <= S_IDLE;
          -- a frame of this unit's own
          when S_PICK =>
            mine <= '0';
            rn <= (others => '0');
            if perr /= 0 then
              sh <= to_unsigned(0, 8*SB-32) & opc & to_unsigned(0, 5) & perr & RE_ERROR & to_unsigned(128, 8);
              n <= to_unsigned(4, 6);
              perr <= (others => '0');
            elsif pinfo = '1' then
              sh <= to_unsigned(0, 8*SB-92) & done_r & busy_r & oarm & want & to_unsigned(33, 8) & to_unsigned(AW, 8) & to_unsigned(W, 16) & to_unsigned(ID, 32) & TRACE_VERSION & RE_INFO & to_unsigned(128, 8);
              n <= to_unsigned(12, 6);
              pinfo <= '0';
            elsif phead = '1' then
              sh <= to_unsigned(0, 8*SB-312) & ext & res_t1 & res_cyc & res_t0 & to_unsigned(0, 13) & res_wp(AW-1 downto AW-3) & resize(res_cnt, 16) & to_unsigned(0, 7) & res_forced & RE_HEAD & to_unsigned(128, 8);
              n <= HB;
              phead <= '0';
            else
              sh <= to_unsigned(0, 8*SB-32) & resize(k, 16) & RE_DATA & to_unsigned(128, 8);
              n <= to_unsigned(4, 6);
              rn <= MR;
            end if;
            s_state <= S_PUT;
          when S_PUT =>
            if ro_ready = '1' then
              sh <= to_unsigned(0, 8) & sh(8*SB-1 downto 8);
              n <= n - 1;
              if n = 1 then
                if rn = 0 then
                  s_state <= S_IDLE;
                else
                  s_state <= S_WORD;
                end if;
              end if;
            end if;
          -- the word at k, read since k was set
          when S_WORD =>
            sh <= to_unsigned(0, 8*SB-MW) & q;
            n <= QB;
            k <= k + 1;
            if k + 1 = res_cnt then pdata <= '0'; end if;
            rn <= sel(k + 1 = res_cnt, to_unsigned(0, 7), rn - 1);
            s_state <= S_PUT;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  ra <= res_wp + k(AW-1 downto 0);

  process (all)
  begin
    take <= '0';
    ro.valid <= '0';
    ro.data <= (others => '0');
    ro.last <= '0';
    case s_state is
      when S_HOP =>
        ro.valid <= v0;
        ro.data <= sel(d0(7) = '1', d0 + 1, d0 - 1);
        ro.last <= l0;
        take <= ro_ready;
      when S_PASS =>
        ro.valid <= v0;
        ro.data <= d0;
        ro.last <= l0;
        take <= ro_ready;
      when S_HOP0 => take <= '1';
      when S_OP => take <= '1';
      when S_ARGS => take <= '1';
      when S_PUT =>
        ro.valid <= '1';
        ro.data <= sh(7 downto 0);
        ro.last <= to_sl(n = 1 and rn = 0);
      when others => null;
    end case;
  end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_zdomain_core is
  generic (
    W : natural := 32;
    DEPTH : natural := 1024;
    ID : unsigned(31 downto 0) := to_unsigned(0, 32)
  );
  port (
    ck : in std_logic;
    row : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    rck : in std_logic;
    rrst : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic
  );
end entity;

architecture rtl of trace_zdomain_core is
  constant AW : natural := clog2(DEPTH);
  constant RB : natural := (W + 7)/8;
  constant WB : natural := RB + 1 + larger(4, (RB+9)/8) + 6;
  constant CB : natural := 8*RB + 55;   -- bytes of the trigger's settings
  constant MW : natural := 8*WB;   -- bits of a RAM word
  signal arm : std_logic;
  signal frc : std_logic;
  signal tgr : unsigned(31 downto 0);
  signal cfg : unsigned(8*CB-1 downto 0);
  signal post : unsigned(31 downto 0);
  signal on_1 : std_logic;   -- on
  signal frcd : std_logic;
  signal tg : unsigned(31 downto 0);
  signal r2 : unsigned(W-1 downto 0);
  signal v : std_logic;
  signal hit : std_logic;
  signal busy : std_logic;
  signal done : std_logic;
  signal res_forced : std_logic;
  signal res_wp : unsigned(AW-1 downto 0);
  signal res_cnt : unsigned(AW downto 0);
  signal res_trow : unsigned(AW-1 downto 0);
  signal res_cyc : unsigned(31 downto 0);
  signal res_t0 : unsigned(31 downto 0);
  signal res_t1 : unsigned(31 downto 0);
  signal ext : unsigned(159 downto 0);
  signal we : std_logic;
  signal wa : unsigned(AW-1 downto 0);
  signal wd : unsigned(MW-1 downto 0);
  signal ra : unsigned(AW-1 downto 0);
  signal q : unsigned(MW-1 downto 0);
begin

  s : entity work.trace_nano generic map (W => W, RB => RB)
    port map (
      ck => ck,
      x => row,
      en => en,
      trig => trig,
      arm => arm,
      frc => frc,
      tgray => tgr,
      cfg => cfg,
      on_1 => on_1,
      frcd => frcd,
      tg => tg,
      row => r2,
      v => v,
      hit => hit
    );

  c : entity work.trace_zcapture generic map (RB => RB, AW => AW, WB => WB)
    port map (
      ck => ck,
      on_1 => on_1,
      frcd => frcd,
      tg => tg,
      row => r2,
      v => v,
      hit => hit,
      post => post,
      busy => busy,
      done => done,
      res_forced => res_forced,
      res_wp => res_wp,
      res_cnt => res_cnt,
      res_trow => res_trow,
      res_cyc => res_cyc,
      res_t0 => res_t0,
      res_t1 => res_t1,
      ext => ext,
      we => we,
      wa => wa,
      wd => wd
    );

  b : entity work.trace_ram generic map (W => MW, DEPTH => DEPTH, AW => AW)
    port map (
      ck => ck,
      we => we,
      wa => wa,
      wd => wd,
      rck => rck,
      ra => ra,
      q => q
    );

  p : entity work.trace_zport generic map (W => W, MW => MW, CB => CB, AW => AW, ID => ID)
    port map (
      rck => rck,
      rrst => rrst,
      ri => ri,
      ri_ready => ri_ready,
      ro => ro,
      ro_ready => ro_ready,
      oarm => arm,
      ofrc => frc,
      otg => tgr,
      ocfg => cfg,
      opost => post,
      busy => busy,
      done => done,
      res_forced => res_forced,
      res_wp => res_wp,
      res_cnt => res_cnt,
      res_trow => res_trow,
      res_cyc => res_cyc,
      res_t0 => res_t0,
      res_t1 => res_t1,
      ext => ext,
      ra => ra,
      q => q
    );
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_zdomain is
  generic (
    W : natural := 32;
    DEPTH : natural := 1024;
    ID : unsigned(31 downto 0) := to_unsigned(0, 32)
  );
  port (
    ck : in std_logic;
    row : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    rck : in std_logic;
    rrst : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic
  );
end entity;

architecture rtl of trace_zdomain is
  constant W_CORE : natural := pick(W <= 32, 32, pick(W <= 64, 64, pick(W <= 128, 128, 256)));   -- the size it is kept at
  signal row_core : unsigned(W_CORE-1 downto 0);
begin
  assert W <= 256 report "W_must_be_256_or_less" severity failure;
  row_core <= resize(row, row_core'length);
  u : entity work.trace_zdomain_core generic map (W => W_CORE, DEPTH => DEPTH, ID => ID) port map (
    ck => ck,
    row => row_core,
    en => en,
    trig => trig,
    rck => rck,
    rrst => rrst,
    ri => ri,
    ri_ready => ri_ready,
    ro => ro,
    ro_ready => ro_ready
  );
end architecture;
