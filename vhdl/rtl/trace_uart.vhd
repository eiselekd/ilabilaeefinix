-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_uart.vhd -- the ring's two ends on a UART: 8N1, DIV clocks of rck a bit.  VHDL-2008, no vendor cells.
--
--   u : entity work.trace_uart generic map (DIV => 868) port map (              100 MHz / 115200
--     rck, rrst, rxd, txd
--     cmd, cmd_ready                                    to the first unit's ri
--     rsp, rsp_ready )                                  from the last unit's ro
--
--   DIV 16 .. 10416.  Frames on the line: SLIP (0xC0 around, 0xDB escapes) with a CRC-16/CCITT-FALSE, high byte first.
-- needs trace_pkg.vhd
-- needs trace_frames.vhd

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_uart_rxtx is
  generic (
    DIV : natural := 868
  );
  port (
    clk : in std_logic;
    rst : in std_logic;
    rxd : in std_logic;
    txd : out std_logic;
    rx : out stream_uart_rx_t := STREAM_UART_RX_ZERO;
    rx_ready : in std_logic;
    tx : in stream_8_t;
    tx_ready : out std_logic;
    nerr : buffer unsigned(15 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_uart_rxtx is
  constant C : natural := DIV/2;
  constant Q : natural := DIV/16;
  type rxm_state_t is (RXM_IDLE, RXM_RECV, RXM_BRK);
  type hm_state_t is (HM_EMPTY, HM_FULL);
  type txm_state_t is (TXM_IDLE, TXM_SHIFT);
  signal s0 : std_logic := '1';
  signal s1 : std_logic := '1';
  signal ph : unsigned(clog2(DIV+1)-1 downto 0) := (others => '0');
  signal idx : unsigned(3 downto 0) := (others => '0');
  signal m0 : std_logic := '1';
  signal m1 : std_logic := '1';
  signal rsh : unsigned(7 downto 0) := (others => '0');
  signal tsh : unsigned(9 downto 0) := to_unsigned(1023, 10);
  signal tcnt : unsigned(clog2(DIV+1)-1 downto 0) := (others => '0');
  signal tn : unsigned(3 downto 0) := (others => '0');
  signal rxm_state : rxm_state_t := RXM_IDLE;
  signal hm_state : hm_state_t := HM_EMPTY;
  signal txm_state : txm_state_t := TXM_IDLE;
  signal vote : std_logic;
  signal deliver : std_logic;
  signal bad : std_logic;
begin

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        s0 <= '1';
        s1 <= '1';
      else
        s0 <= rxd;
        s1 <= s0;
      end if;
    end if;
  end process;

  vote <= to_sl(rxm_state = RXM_RECV and ((m0 = '1' and m1 = '1') or (m0 = '1' and s1 = '1') or (m1 = '1' and s1 = '1')));
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        ph <= (others => '0');
        idx <= (others => '0');
        rxm_state <= RXM_IDLE;
        m0 <= '1';
        m1 <= '1';
        rsh <= (others => '0');
      else
        case rxm_state is
          when RXM_IDLE =>
            if s1 = '0' then
              ph <= to_unsigned(1, clog2(DIV+1));
              idx <= (others => '0');
              rxm_state <= RXM_RECV;
            end if;
          when RXM_RECV =>
            if ph = C-Q then m0 <= s1; end if;
            if ph = C then m1 <= s1; end if;
            if ph = DIV-1 then
              ph <= (others => '0');
              idx <= idx + 1;
            else
              ph <= ph + 1;
            end if;
            if ph = C+Q then
              if idx = 0 then
                if vote = '1' then rxm_state <= RXM_IDLE; end if;
              elsif idx = 9 then
                if vote = '1' then
                  rxm_state <= RXM_IDLE;
                else
                  rxm_state <= RXM_BRK;
                end if;
              else
                rsh <= vote & rsh(7 downto 1);
              end if;
            end if;
          when RXM_BRK => if s1 = '1' then rxm_state <= RXM_IDLE; end if;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  deliver <= to_sl(rxm_state = RXM_RECV and ph = C+Q and idx /= 0 and idx = 9);
  bad <= to_sl(rxm_state = RXM_RECV and ph = C+Q and idx /= 0 and idx = 9 and vote = '0');

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        rx.data.v <= (others => '0');
        rx.data.err <= '0';
        nerr <= (others => '0');
        hm_state <= HM_EMPTY;
      else
        case hm_state is
          when HM_EMPTY =>
            if deliver = '1' then
              rx.data.v <= rsh;
              rx.data.err <= bad;
              if bad = '1' then nerr <= nerr + 1; end if;
              hm_state <= HM_FULL;
            end if;
          when HM_FULL =>
            if deliver = '1' then
              rx.data.v <= rsh;
              rx.data.err <= bad or not rx_ready;
              if bad = '1' or rx_ready = '0' then nerr <= nerr + 1; end if;
            elsif rx_ready = '1' then
              hm_state <= HM_EMPTY;
            end if;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  rx.valid <= to_sl(hm_state = HM_FULL);
  tx_ready <= to_sl(txm_state = TXM_IDLE);

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        tsh <= to_unsigned(1023, 10);
        tn <= (others => '0');
        tcnt <= (others => '0');
        txm_state <= TXM_IDLE;
      else
        case txm_state is
          when TXM_IDLE =>
            if tx.valid = '1' then
              tsh <= '1' & tx.data & '0';
              tn <= to_unsigned(10, 4);
              tcnt <= to_unsigned(DIV-1, clog2(DIV+1));
              txm_state <= TXM_SHIFT;
            end if;
          when TXM_SHIFT =>
            if tcnt = 0 then
              tcnt <= to_unsigned(DIV-1, clog2(DIV+1));
              tsh <= '1' & tsh(9 downto 1);
              tn <= tn - 1;
              if tn = 1 then txm_state <= TXM_IDLE; end if;
            else
              tcnt <= tcnt - 1;
            end if;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  txd <= tsh(0);
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_uart is
  generic (
    DIV : natural := 868
  );
  port (
    rck : in std_logic;
    rrst : in std_logic;
    rxd : in std_logic;
    txd : out std_logic;
    cmd : out stream_frame_8_t;
    cmd_ready : in std_logic;
    rsp : in stream_frame_8_t;
    rsp_ready : out std_logic
  );
end entity;

architecture rtl of trace_uart is
  signal rx : stream_uart_rx_t;
  signal rx_ready : std_logic;
  signal tx : stream_8_t;
  signal tx_ready : std_logic;
  signal co : stream_8_t;
  signal i_con : stream_8_t;
  signal o_con_ready : std_logic;
  signal ci_ready : std_logic;
begin
  ci_ready <= '1';
  co.valid <= '0';
  co.data <= (others => '0');

  u : entity work.trace_uart_rxtx generic map (DIV => DIV)
    port map (
      clk => rck,
      rst => rrst,
      rxd => rxd,
      txd => txd,
      rx => rx,
      rx_ready => rx_ready,
      tx => tx,
      tx_ready => tx_ready,
      nerr => open
    );

  i : entity work.trace_slip_rx
    port map (
      clk => rck,
      rst => rrst,
      i => rx,
      i_ready => rx_ready,
      f => cmd,
      f_ready => cmd_ready,
      con => i_con,
      con_ready => ci_ready,
      drops => open
    );

  o : entity work.trace_slip_tx
    port map (
      clk => rck,
      rst => rrst,
      f => rsp,
      f_ready => rsp_ready,
      con => co,
      con_ready => o_con_ready,
      o => tx,
      o_ready => tx_ready
    );
end architecture;
