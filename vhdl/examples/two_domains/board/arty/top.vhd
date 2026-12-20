-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- top.vhd -- two clock domains on an Arty A7-100T, read at 70 MHz over the USB UART.
--
--   slow   30 MHz   a counter of 12 bits, and `wrap` for the clock it starts again; a plain unit
--   fast   50 MHz   a counter of 8 bits that counts only while `run` is 1, 24 clocks of 32; a compressing unit
--
-- About once a second an event in the slow clock (`tick`) is sent to the fast one as a toggle (`tgl`) and triggers both units,
-- so the two captures show the same moment.  See doc/clock_domains.md.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity two_domains is
  port (
    ca : in std_logic;
    ra : in std_logic;
    cb : in std_logic;
    rb : in std_logic;
    rck : in std_logic;
    rrst : in std_logic;
    uart_rx : in std_logic;
    uart_tx : out std_logic
  );
end entity;

architecture rtl of two_domains is
  signal na : unsigned(11 downto 0) := (others => '0');
  signal wrap : std_logic := '0';
  signal nb : unsigned(7 downto 0) := (others => '0');
  signal ph : unsigned(4 downto 0) := (others => '0');
  signal run : std_logic := '0';
  signal ev : unsigned(24 downto 0) := (others => '0');
  signal tick : std_logic := '0';
  signal tgl : std_logic := '0';
  signal tb1 : std_logic := '0';
  signal tickb : std_logic := '0';
  signal cmd : stream_frame_8_t;
  signal cmd_ready : std_logic;
  signal rsp_ready : std_logic;
  signal tb0_sync0 : std_logic := '0';   -- tb0$sync0
  signal tb0 : std_logic := '0';
  signal o : stream_frame_8_t;
  signal o_ready : std_logic;
  signal u2_ro : stream_frame_8_t;
  signal h_rsp : stream_frame_8_t;
  signal rsp_data : unsigned(7 downto 0);
  signal rsp_last : std_logic;
  signal rsp_valid : std_logic;
  signal u_row : unsigned(12 downto 0);
  signal u2_row : unsigned(8 downto 0);
begin
  rsp_data <= u2_ro.data;
  rsp_last <= u2_ro.last;
  rsp_valid <= u2_ro.valid;

  process (ca)
  begin
    if rising_edge(ca) then
      if ra = '1' then
        na <= (others => '0');
        wrap <= '0';
        ev <= (others => '0');
        tick <= '0';
      else
        na <= na + 1;
        wrap <= to_sl(na = 4095);
        ev <= ev + 1;
        tick <= to_sl(ev = 0);
      end if;
    end if;
  end process;

  process (ca)
  begin
    if rising_edge(ca) then
      if ra = '1' then
        tgl <= '0';
      elsif tick = '1' then
        tgl <= not tgl;
      end if;
    end if;
  end process;

  process (cb)
  begin
    if rising_edge(cb) then
      if rb = '1' then
        ph <= (others => '0');
        run <= '0';
        tb0_sync0 <= '0';
        tb0 <= '0';
        tb1 <= '0';
        tickb <= '0';
      else
        ph <= ph + 1;
        run <= to_sl(ph < 24);
        tb0_sync0 <= tgl;
        tb0 <= tb0_sync0;
        tb1 <= tb0;
        tickb <= tb0 xor tb1;
      end if;
    end if;
  end process;

  process (cb)
  begin
    if rising_edge(cb) then
      if rb = '1' then
        nb <= (others => '0');
      elsif run = '1' then
        nb <= nb + 1;
      end if;
    end if;
  end process;

  h_rsp <= (data => rsp_data, last => rsp_last, valid => rsp_valid);
  h : entity work.trace_uart
    generic map (DIV => 608)
    port map (
      rck => rck,
      rrst => rrst,
      rxd => uart_rx,
      txd => uart_tx,
      cmd => cmd,
      cmd_ready => cmd_ready,
      rsp => h_rsp,
      rsp_ready => rsp_ready
    );

  u_row <= wrap & na;
  u : entity work.trace_domain
    generic map (W => 13, DEPTH => 1024, ID => x"7c90bac9")
    port map (
      ck => ca,
      row => u_row,
      en => '1',
      trig => tick,
      rck => rck,
      rrst => rrst,
      ri => cmd,
      ri_ready => cmd_ready,
      ro => o,
      ro_ready => o_ready
    );

  u2_row <= nb & run;
  u2 : entity work.trace_zdomain
    generic map (W => 9, DEPTH => 1024, ID => x"0901ea52")
    port map (
      ck => cb,
      row => u2_row,
      en => '1',
      trig => tickb,
      rck => rck,
      rrst => rrst,
      ri => o,
      ri_ready => o_ready,
      ro => u2_ro,
      ro_ready => rsp_ready
    );
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity two_domains_arty is
  port (
    clk100 : in std_logic;
    uart_rx : in std_logic;
    uart_tx : out std_logic
  );
end entity;

architecture rtl of two_domains_arty is
  component MMCME2_BASE is
    generic (CLKIN1_PERIOD : real; CLKFBOUT_MULT_F : real; CLKOUT0_DIVIDE_F : real; CLKOUT1_DIVIDE : integer; CLKOUT2_DIVIDE : integer);
    port (CLKIN1 : in std_logic; CLKFBIN : in std_logic; CLKFBOUT : out std_logic; CLKOUT0 : out std_logic; CLKOUT1 : out std_logic; CLKOUT2 : out std_logic; LOCKED : out std_logic; PWRDWN : in std_logic; RST : in std_logic);
  end component;
  component BUFG is
    port (I : in std_logic; O : out std_logic);
  end component;
  signal fb : std_logic;
  signal c0 : std_logic;
  signal c1 : std_logic;
  signal c2 : std_logic;
  signal lock : std_logic;
  signal clk30 : std_logic;
  signal clk50 : std_logic;
  signal clk70 : std_logic;
  signal pa : unsigned(5 downto 0) := (others => '0');
  signal pb : unsigned(5 downto 0) := (others => '0');
  signal pc : unsigned(5 downto 0) := (others => '0');
  signal ra : std_logic := '1';
  signal rb : std_logic := '1';
  signal rc : std_logic := '1';
  signal nr : std_logic;
begin

  m : MMCME2_BASE
    generic map (CLKIN1_PERIOD => 10.0, CLKFBOUT_MULT_F => 10.5, CLKOUT0_DIVIDE_F => 35.0, CLKOUT1_DIVIDE => 21, CLKOUT2_DIVIDE => 15)
    port map (
      CLKIN1 => clk100,
      CLKFBIN => fb,
      CLKFBOUT => fb,
      CLKOUT0 => c0,
      CLKOUT1 => c1,
      CLKOUT2 => c2,
      LOCKED => lock,
      PWRDWN => '0',
      RST => '0'
    );

  b0 : BUFG
    port map (
      I => c0,
      O => clk30
    );

  b1 : BUFG
    port map (
      I => c1,
      O => clk50
    );

  b2 : BUFG
    port map (
      I => c2,
      O => clk70
    );

  nr <= not lock;

  process (clk30)
  begin
    if rising_edge(clk30) then
      if nr = '1' then
        pa <= (others => '0');
      elsif pa(5) = '0' then
        pa <= pa + 1;
      end if;
    end if;
  end process;

  process (clk30)
  begin
    if rising_edge(clk30) then
      if nr = '1' then
        ra <= '1';
      else
        ra <= not pa(5);
      end if;
    end if;
  end process;

  process (clk50)
  begin
    if rising_edge(clk50) then
      if nr = '1' then
        pb <= (others => '0');
      elsif pb(5) = '0' then
        pb <= pb + 1;
      end if;
    end if;
  end process;

  process (clk50)
  begin
    if rising_edge(clk50) then
      if nr = '1' then
        rb <= '1';
      else
        rb <= not pb(5);
      end if;
    end if;
  end process;

  process (clk70)
  begin
    if rising_edge(clk70) then
      if nr = '1' then
        pc <= (others => '0');
      elsif pc(5) = '0' then
        pc <= pc + 1;
      end if;
    end if;
  end process;

  process (clk70)
  begin
    if rising_edge(clk70) then
      if nr = '1' then
        rc <= '1';
      else
        rc <= not pc(5);
      end if;
    end if;
  end process;

  i : entity work.two_domains
    port map (
      ca => clk30,
      ra => ra,
      cb => clk50,
      rb => rb,
      rck => clk70,
      rrst => rc,
      uart_rx => uart_rx,
      uart_tx => uart_tx
    );
end architecture;
