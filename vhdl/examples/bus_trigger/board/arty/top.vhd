-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- top.vhd -- a bus with a rare fault on an Arty A7-100T, 50 MHz, read over the USB UART, for the loadable trigger.
--
--   addr, valid   a master reads the addresses 0x00 .. 0x1f in turn; a request stands until it is answered
--   ready, data   the slave answers 3 clocks after the request
--   faults        how often the status register at 0x10 was late: about every 1.3 seconds its answer takes 14 clocks
--
-- The triggers are in the directory above the boards: after10.v, noanswer.v, third_late.v.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity bus_trigger is
  port (
    c : in std_logic;
    r : in std_logic;
    cmd : in stream_frame_8_t;
    cmd_ready : out std_logic;
    rsp : out stream_frame_8_t;
    rsp_ready : in std_logic;
    led : buffer unsigned(3 downto 0) := (others => '0')
  );
end entity;

architecture rtl of bus_trigger is
  signal addr : unsigned(7 downto 0) := (others => '0');
  signal valid : std_logic := '0';
  signal ready : std_logic := '0';
  signal data : unsigned(7 downto 0) := (others => '0');
  -- clocks until the answer, or until the next request
  signal pause : unsigned(3 downto 0) := (others => '0');
  -- the next answer of 0x10 is a late one
  signal age : unsigned(25 downto 0) := (others => '0');
  signal late : std_logic := '0';
  signal u_ro : stream_frame_8_t;
  signal u_row : unsigned(21 downto 0);
begin
  rsp.data <= u_ro.data;
  rsp.last <= u_ro.last;
  rsp.valid <= u_ro.valid;

  process (c)
  begin
    if rising_edge(c) then
      if r = '1' then
        age <= (others => '0');
      else
        age <= age + 1;
      end if;
    end if;
  end process;

  process (c)
  begin
    if rising_edge(c) then
      if r = '1' then
        late <= '0';
        ready <= '0';
        pause <= (others => '0');
        valid <= '0';
        led <= (others => '0');
        addr <= (others => '0');
        data <= (others => '0');
      else
        if age = 0 then late <= '1'; end if;
        ready <= '0';
        if pause /= 0 then pause <= pause - 1; end if;
        -- a new request
        if valid = '0' then
          if pause = 0 then
            valid <= '1';
            if late = '1' and addr = 16 then
              pause <= to_unsigned(13, 4);
              late <= '0';
              led <= led + 1;
            else
              pause <= to_unsigned(2, 4);
            end if;
          end if;
        elsif ready = '1' then
          -- answered
          valid <= '0';
          addr <= to_unsigned(0, 3) & (addr(4 downto 0) + 1);
          pause <= to_unsigned(1, 4);
        elsif pause = 0 then
          ready <= '1';
          data <= addr xor to_unsigned(165, 8);
        end if;
      end if;
    end if;
  end process;

  u_row <= led & data & addr & ready & valid;
  u : entity work.trace_zdomain
    generic map (W => 22, DEPTH => 1024, ID => x"2b1cf434")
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

entity bus_trigger_uart is
  port (
    c : in std_logic;
    r : in std_logic;
    uart_rx : in std_logic;
    uart_tx : out std_logic;
    led : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of bus_trigger_uart is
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

  d : entity work.bus_trigger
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

entity bus_trigger_arty is
  port (
    clk100 : in std_logic;
    uart_rx : in std_logic;
    uart_tx : out std_logic;
    leds : out unsigned(3 downto 0)
  );
end entity;

architecture rtl of bus_trigger_arty is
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

  i : entity work.bus_trigger_uart
    port map (
      c => clk50,
      r => reset,
      uart_rx => uart_rx,
      uart_tx => uart_tx,
      led => leds
    );
end architecture;
