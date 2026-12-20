-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- top.vhd -- three signals of one 50 MHz clock on an Arty A7-100T, traced by a compressing unit, read over the USB UART.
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
  signal slow : unsigned(24 downto 0) := (others => '0');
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
        slow <= (others => '0');
      else
        div <= div + 1;
        enable <= to_sl(div = 0);
        slow <= slow + 1;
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

  led <= slow(24 downto 21);

  u_row <= signal0 & counter & enable;
  u : entity work.trace_zdomain
    generic map (W => 10, DEPTH => 1024, ID => x"9b568d72")
    port map (
      ck => c,
      row => u_row,
      en => '1',
      trig => '1',
      rck => c,
      rrst => r,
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
    generic map (DIV => 434)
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

entity one_domain_arty is
  port (
    clk100 : in std_logic;
    uart_rx : in std_logic;
    uart_tx : out std_logic;
    leds : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of one_domain_arty is
  component MMCME2_BASE is
    generic (CLKIN1_PERIOD : real; CLKFBOUT_MULT_F : real; CLKOUT0_DIVIDE_F : real);
    port (CLKIN1 : in std_logic; CLKFBIN : in std_logic; CLKFBOUT : out std_logic; CLKOUT0 : out std_logic; LOCKED : out std_logic; PWRDWN : in std_logic; RST : in std_logic);
  end component;
  component BUFG is
    port (I : in std_logic; O : out std_logic);
  end component;
  signal fb : std_logic;
  signal c0 : std_logic;
  signal lock : std_logic;
  signal clk50 : std_logic;
  signal por : unsigned(5 downto 0) := (others => '0');
  signal reset : std_logic := '1';
  signal nr : std_logic;
begin

  m : MMCME2_BASE
    generic map (CLKIN1_PERIOD => 10.0, CLKFBOUT_MULT_F => 10.0, CLKOUT0_DIVIDE_F => 20.0)
    port map (
      CLKIN1 => clk100,
      CLKFBIN => fb,
      CLKFBOUT => fb,
      CLKOUT0 => c0,
      LOCKED => lock,
      PWRDWN => '0',
      RST => '0'
    );

  b : BUFG
    port map (
      I => c0,
      O => clk50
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
      led => leds
    );
end architecture;
