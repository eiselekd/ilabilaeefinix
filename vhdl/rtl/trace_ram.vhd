-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_ram.vhd -- the buffer of every trace unit: a block RAM with a write clock and a read clock.  VHDL-2008, no vendor cells.
--
--   Written on clk, read into a register on rd0_clk.  Replace this one module to use a vendor's RAM.
-- needs trace_pkg.vhd

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_ram is
  generic (
    W : natural := 32;
    DEPTH : natural := 1024;
    AW : natural := 10
  );
  port (
    ck : in std_logic;
    we : in std_logic;
    wa : in unsigned(AW-1 downto 0);
    wd : in unsigned(W-1 downto 0);
    rck : in std_logic;
    ra : in unsigned(AW-1 downto 0);
    q : out unsigned(W-1 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_ram is
  attribute ram_style : string;
  type m_t is array (0 to DEPTH-1) of unsigned(W-1 downto 0);
  signal m : m_t;
  attribute ram_style of m : signal is "block";
begin

  process (ck)
  begin
    if rising_edge(ck) then
      if we = '1' then m(to_integer(wa)) <= wd; end if;
    end if;
  end process;

  process (rck)
  begin
    if rising_edge(rck) then
      q <= m(to_integer(ra));
    end if;
  end process;
end architecture;
