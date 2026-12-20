-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_jtag.vhd -- the ring's two ends on the JTAG of an Intel (Altera) FPGA, for a board whose only line to the host is its
-- USB-Blaster.  Uses Quartus' cell alt_jtag_atlantic, the byte channel of its JTAG UART.
--
--   u : entity work.trace_jtag port map (
--     rck, rrst
--     cmd, cmd_ready                                    to the first unit's ri
--     rsp, rsp_ready )                                  from the last unit's ro
--
--   The host: trace_host.py --run 'host/jtag_line.py'.  Frames as on the UART: SLIP with a CRC-16.
-- needs trace_pkg.vhd
-- needs trace_frames.vhd

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_jtag is
  port (
    rck : in std_logic;
    rrst : in std_logic;
    cmd : out stream_frame_8_t;
    cmd_ready : in std_logic;
    rsp : in stream_frame_8_t;
    rsp_ready : out std_logic
  );
end entity;

architecture rtl of trace_jtag is
  component alt_jtag_atlantic is
    generic (INSTANCE_ID : integer; LOG2_RXFIFO_DEPTH : integer; LOG2_TXFIFO_DEPTH : integer; SLD_AUTO_INSTANCE_INDEX : string);
    port (clk : in std_logic; rst_n : in std_logic; r_dat : in std_logic_vector(7 downto 0); r_val : in std_logic; r_ena : out std_logic; t_dat : out std_logic_vector(7 downto 0); t_dav : in std_logic; t_ena : out std_logic; t_pause : out std_logic);
  end component;
  signal r_val : std_logic := '0';
  signal r_dat : unsigned(7 downto 0) := (others => '0');
  signal r_ena : std_logic;
  signal t_dat : unsigned(7 downto 0);
  signal t_ena : std_logic;
  signal run : std_logic := '0';
  signal tx : stream_8_t;
  signal co : stream_8_t;
  signal i_con : stream_8_t;
  signal i_i : stream_uart_rx_t;
  signal j_t_pause : std_logic;
  signal i_i_ready : std_logic;
  signal o_con_ready : std_logic;
  signal ci_ready : std_logic;
  signal rx_data_err : std_logic;
begin
  ci_ready <= '1';
  co.valid <= '0';
  co.data <= (others => '0');

  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        run <= '0';
        r_val <= '0';
        r_dat <= (others => '0');
      else
        run <= '1';
        r_val <= r_ena and tx.valid;
        r_dat <= tx.data;
      end if;
    end if;
  end process;

  j : alt_jtag_atlantic
    generic map (INSTANCE_ID => 0, LOG2_RXFIFO_DEPTH => 6, LOG2_TXFIFO_DEPTH => 6, SLD_AUTO_INSTANCE_INDEX => "YES")
    port map (
      clk => rck,
      rst_n => run,
      r_dat => std_logic_vector(r_dat),
      r_val => r_val,
      r_ena => r_ena,
      unsigned(t_dat) => t_dat,
      t_dav => '1',
      t_ena => t_ena,
      t_pause => j_t_pause
    );

  rx_data_err <= '0';

  i_i <= (data => (v => t_dat, err => rx_data_err), valid => t_ena);
  i : entity work.trace_slip_rx
    port map (
      clk => rck,
      rst => rrst,
      i => i_i,
      i_ready => i_i_ready,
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
      o_ready => r_ena
    );
end architecture;
