-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- top.vhd -- three signals of one clock on a Lattice iCEstick (iCE40HX1K), traced by the small unit, read over the USB UART.
-- 50.25 MHz, the nearest the PLL makes of the 12 MHz crystal.
--
--   enable   1 for one clock in 16
--   counter  goes up in the clock after an enable
--   signal0  toggles every 4 counts

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity one_domain is
  port (
    c : in std_logic;
    r : in std_logic;
    cmd : in stream_frame_8_t;
    cmd_ready : out std_logic;
    rsp : out stream_frame_8_t;
    rsp_ready : in std_logic;
    led : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of one_domain is
  signal div : unsigned(3 downto 0) := (others => '0');
  signal enable : std_logic := '0';
  signal counter : unsigned(7 downto 0) := (others => '0');
  signal signal0 : std_logic := '0';
  signal u_ro : stream_frame_8_t;
  signal u_row : unsigned(9 downto 0);
begin
  rsp.data <= u_ro.data;
  rsp.last <= u_ro.last;
  rsp.valid <= u_ro.valid;

  process (c)
  begin
    if rising_edge(c) then
      if r = '1' then
        div <= (others => '0');
        enable <= '0';
      else
        div <= div + 1;
        enable <= to_sl(div = 0);
      end if;
    end if;
  end process;

  process (c)
  begin
    if rising_edge(c) then
      if r = '1' then
        counter <= (others => '0');
        signal0 <= '0';
      elsif enable = '1' then
        counter <= counter + 1;
        if counter(1 downto 0) = 3 then signal0 <= not signal0; end if;
      end if;
    end if;
  end process;

  led <= counter(7 downto 4);

  u_row <= signal0 & counter & enable;
  u : entity work.trace_small
    generic map (W => 10, DEPTH => 256, ID_P => x"9b568d72")
    port map (
      rck => c,
      rrst => r,
      row => u_row,
      en => '1',
      trig => '1',
      ri => cmd,
      ri_ready => cmd_ready,
      ro => u_ro,
      ro_ready => rsp_ready
    );
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity one_domain_uart is
  port (
    c : in std_logic;
    r : in std_logic;
    uart_rx : in std_logic;
    uart_tx : out std_logic;
    led : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of one_domain_uart is
  signal cmd : stream_frame_8_t;
  signal cmd_ready : std_logic;
  signal rsp : stream_frame_8_t;
  signal rsp_ready : std_logic;
begin

  h : entity work.trace_uart
    generic map (DIV => 436)
    port map (
      rck => c,
      rrst => r,
      rxd => uart_rx,
      txd => uart_tx,
      cmd => cmd,
      cmd_ready => cmd_ready,
      rsp => rsp,
      rsp_ready => rsp_ready
    );

  d : entity work.one_domain
    port map (
      c => c,
      r => r,
      cmd => cmd,
      cmd_ready => cmd_ready,
      rsp => rsp,
      rsp_ready => rsp_ready,
      led => led
    );
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity one_domain_ice is
  port (
    clk12 : in std_logic;
    uart_rx : in std_logic;
    uart_tx : out std_logic;
    leds : out unsigned(4 downto 0)
  );
end entity;

architecture rtl of one_domain_ice is
  component SB_PLL40_CORE is
    generic (FEEDBACK_PATH : string; DIVR : bit_vector(3 downto 0); DIVF : bit_vector(6 downto 0); DIVQ : bit_vector(2 downto 0); FILTER_RANGE : bit_vector(2 downto 0));
    port (REFERENCECLK : in std_logic; PLLOUTGLOBAL : out std_logic; LOCK : out std_logic; BYPASS : in std_logic; RESETB : in std_logic);
  end component;
  signal lock : std_logic;
  signal clk50 : std_logic;
  signal l : unsigned(3 downto 0);
  signal por : unsigned(5 downto 0) := (others => '0');
  signal reset : std_logic := '1';
  signal nr : std_logic;
begin

  p : SB_PLL40_CORE
    generic map (FEEDBACK_PATH => "SIMPLE", DIVR => "0000", DIVF => "1000010", DIVQ => "100", FILTER_RANGE => "001")
    port map (
      REFERENCECLK => clk12,
      PLLOUTGLOBAL => clk50,
      LOCK => lock,
      BYPASS => '0',
      RESETB => '1'
    );

  nr <= not lock;

  process (clk50)
  begin
    if rising_edge(clk50) then
      if nr = '1' then
        por <= (others => '0');
      elsif por(5) = '0' then
        por <= por + 1;
      end if;
    end if;
  end process;

  process (clk50)
  begin
    if rising_edge(clk50) then
      if nr = '1' then
        reset <= '1';
      else
        reset <= not por(5);
      end if;
    end if;
  end process;

  i : entity work.one_domain_uart
    port map (
      c => clk50,
      r => reset,
      uart_rx => uart_rx,
      uart_tx => uart_tx,
      led => l
    );

  leds <= '0' & l;
end architecture;
