-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_nano.vhd -- the loadable trigger, a small FPGA: four comparators over the whole row, a counter of 16 bits, 12 lookup
-- tables of 4 inputs and 4 registers.  VHDL-2008, no vendor cells.
--
--   Part of trace_domain with TRIGGER 1 and of trace_zdomain.  host/trigger.py makes its bits from a trigger in Verilog;
--   doc/trigger.md explains it.
-- needs trace_pkg.vhd
-- one LUT4 with its pins' muxes: c = table, then four choices of S bits among 2^S sources
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_lut is
  generic (
    S : natural := 4
  );
  port (
    c : in unsigned(16+4*S-1 downto 0);
    src : in unsigned(2**S-1 downto 0);
    f : out std_logic
  );
end entity;

architecture rtl of trace_lut is
  signal pin : unsigned(3 downto 0);
  signal tab : unsigned(15 downto 0);
begin
  tab <= c(15 downto 0);

  pin_bits : for g in 0 to 3 generate
    pin(g) <= src(to_integer(c(S*g+(S+15) downto S*g+16)));
  end generate;

  f <= tab(to_integer(pin));
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_fabric is
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    step : in std_logic;
    cfg : in unsigned(419 downto 0);
    m : in unsigned(3 downto 0);
    x : in std_logic;
    z : in std_logic;
    o : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of trace_fabric is
  signal q : unsigned(3 downto 0) := (others => '0');
  signal f0 : unsigned(7 downto 0);
  signal f1 : unsigned(3 downto 0);
  signal s2r : unsigned(31 downto 0) := (others => '0');
  signal s0 : unsigned(15 downto 0);
  signal s1 : unsigned(31 downto 0);
  signal s2 : unsigned(31 downto 0);
  signal s3 : unsigned(31 downto 0);
begin
  s0 <= to_unsigned(0, 5) & q & z & x & m & '0';
  s1 <= to_unsigned(0, 13) & f0 & q & z & x & m & '0';
  s2 <= to_unsigned(0, 8) & '1' & f1 & f0 & q & z & x & m & '0';
  s3 <= to_unsigned(0, 12) & '1' & f0 & q & z & x & m & '0';

  as : for g in 0 to 7 generate
    u : entity work.trace_lut generic map (S => 4)
      port map (
        c => cfg(32*g+31 downto 32*g),
        src => s0,
        f => f0(g)
      );
  end generate;

  bs : for g in 0 to 3 generate
    u : entity work.trace_lut generic map (S => 5)
      port map (
        c => cfg(36*g+291 downto 36*g+256),
        src => s1,
        f => f1(g)
      );
  end generate;

  o(0) <= s2r(to_integer(cfg(404 downto 400)));
  o(1) <= s2r(to_integer(cfg(409 downto 405)));
  o(2) <= s3(to_integer(cfg(414 downto 410)));
  o(3) <= s3(to_integer(cfg(419 downto 415)));

  process (ck)
  begin
    if rising_edge(ck) then
      -- trig and store: a clock behind ld and dec
      s2r <= s2;
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      if on_1 = '0' then
        q <= (others => '0');
      elsif step = '1' then
        q <= f1;
      end if;
    end if;
  end process;
end architecture;

-- as trace_sample, the row two clocks later
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_nano is
  generic (
    W : natural := 32;
    RB : natural := 4
  );
  port (
    ck : in std_logic;
    x : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    arm : in std_logic;
    frc : in std_logic;
    tgray : in unsigned(31 downto 0);
    cfg : in unsigned(8*(8*RB+55)-1 downto 0);
    on_1 : out std_logic := '0';   -- on
    frcd : out std_logic := '0';
    tg : out unsigned(31 downto 0) := (others => '0');
    row : out unsigned(W-1 downto 0) := (others => '0');
    v : out std_logic := '0';
    hit : out std_logic := '0'
  );
end entity;

architecture rtl of trace_nano is
  signal r1 : unsigned(W-1 downto 0) := (others => '0');
  signal r2 : unsigned(W-1 downto 0) := (others => '0');
  signal r3 : unsigned(W-1 downto 0) := (others => '0');
  signal e3 : std_logic := '0';
  signal e1 : std_logic := '0';
  signal e2 : std_logic := '0';
  signal x1 : std_logic := '0';
  signal x2 : std_logic := '0';
  signal m : unsigned(3 downto 0) := (others => '0');
  signal on3 : std_logic := '0';
  signal cnt : unsigned(15 downto 0) := (others => '0');
  signal z : std_logic := '0';
  signal y : unsigned(3 downto 0);
  signal arm_c_sync0 : std_logic := '0';   -- arm_c$sync0
  signal arm_c : std_logic := '0';
  signal frc_c_sync0 : std_logic := '0';   -- frc_c$sync0
  signal tg_c_sync0 : unsigned(31 downto 0) := (others => '0');   -- tg_c$sync0
  signal load : unsigned(15 downto 0);
  signal fc : unsigned(419 downto 0);
begin
  load <= cfg(8*(8*RB+55)-425 downto 64*RB);
  fc <= cfg(8*(8*RB+55)-5 downto 8*(8*RB+55)-424);

  process (ck)
  begin
    if rising_edge(ck) then
      arm_c_sync0 <= arm;
      arm_c <= arm_c_sync0;
      frc_c_sync0 <= frc;
      frcd <= frc_c_sync0;
      tg_c_sync0 <= tgray;
      tg <= tg_c_sync0;
      r1 <= x;
      r2 <= r1;
      r3 <= r2;
      row <= r3;
      e1 <= en;
      e2 <= e1;
      x1 <= trig;
      x2 <= x1;
      for i in 0 to 3 loop
        m(i) <= to_sl(((r1 xor cfg((16*RB)*i+(W-1) downto (16*RB)*i)) and cfg((16*RB)*i+(W+8*RB-1) downto (16*RB)*i+(8*RB))) = 0);
      end loop;
      on3 <= arm_c;
      on_1 <= arm_c and on3;
      e3 <= arm_c and e2;
      -- the trigger's row is always kept
      v <= arm_c and e3 and (y(0) or y(1));
      hit <= arm_c and e3 and y(0);
    end if;
  end process;

  -- y: trig, store, ld, dec
  f : entity work.trace_fabric
    port map (
      ck => ck,
      on_1 => arm_c,
      step => e2,
      cfg => fc,
      m => m,
      x => x2,
      z => z,
      o => y
    );

  process (ck)
  begin
    if rising_edge(ck) then
      if arm_c = '0' or (e2 = '1' and y(2) = '1') then
        cnt <= load;
        z <= to_sl(load = 0);
      elsif e2 = '1' and y(3) = '1' and z = '0' then
        cnt <= cnt - 1;
        z <= to_sl(cnt = 1);
      end if;
    end if;
  end process;
end architecture;
