-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_frames.vhd -- what trace_uart and trace_jtag share: the SLIP frames with their CRC, in and out, and two FIFOs.
-- VHDL-2008, no vendor cells.
-- needs trace_pkg.vhd

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_pktfifo is
  port (
    clk : in std_logic;
    rst : in std_logic;
    wr : in std_logic;
    wdata : in unsigned(7 downto 0);
    wlast : in std_logic;
    commit : in std_logic;
    rewind : in std_logic;
    dst : buffer stream_frame_8_t := STREAM_FRAME_8_ZERO;
    dst_ready : in std_logic;
    full : buffer std_logic;
    tight : out std_logic := '0'
  );
end entity;

architecture rtl of trace_pktfifo is
  signal wps : unsigned(10 downto 0) := (others => '0');
  signal wpc : unsigned(10 downto 0) := (others => '0');
  signal rp : unsigned(10 downto 0) := (others => '0');
  signal mem_rd0_addr : unsigned(9 downto 0);
  signal mem_rd0_data : unsigned(8 downto 0) := (others => '0');
  attribute ram_style : string;
  type mem_t is array (0 to 1023) of unsigned(8 downto 0);
  signal mem : mem_t;
  attribute ram_style of mem : signal is "block";
  signal nxt : unsigned(10 downto 0);
  signal used : unsigned(10 downto 0);
  signal adv : std_logic;
  signal rnx : unsigned(10 downto 0);
  signal nrp : unsigned(10 downto 0);
  signal take : std_logic;
  signal word : unsigned(8 downto 0);
begin

  process (clk)
  begin
    if rising_edge(clk) then
      mem_rd0_data <= mem(to_integer(mem_rd0_addr));
    end if;
  end process;

  nxt <= (others => '0') when wps = 1023 else wps + 1;
  full <= to_sl(nxt = rp);
  used <= wps - rp when wps >= rp else wps + 1024 - rp;

  adv <= dst.valid and dst_ready;
  rnx <= sel(rp = 1023, to_unsigned(0, 11), rp + 1);
  nrp <= sel(adv = '1', rnx, rp);
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        tight <= '0';
        dst.valid <= '0';
      else
        tight <= to_sl(used >= 1020);
        dst.valid <= to_sl(nrp /= wpc);
      end if;
    end if;
  end process;

  take <= wr and not full;
  word <= wlast & wdata;

  process (clk)
  begin
    if rising_edge(clk) then
      if take = '1' then mem(to_integer(wps(9 downto 0))) <= word; end if;
    end if;
  end process;

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        wps <= (others => '0');
        wpc <= (others => '0');
      elsif rewind = '1' then
        wps <= wpc;
      elsif commit = '1' then
        if take = '1' then
          wps <= nxt;
          wpc <= nxt;
        else
          wpc <= wps;
        end if;
      elsif take = '1' then
        wps <= nxt;
      end if;
    end if;
  end process;

  process (all)
  begin
    mem_rd0_addr <= (others => '0');
    if adv = '1' then
      mem_rd0_addr <= rnx(9 downto 0);
    else
      mem_rd0_addr <= rp(9 downto 0);
    end if;
  end process;

  dst.data <= mem_rd0_data(7 downto 0);
  dst.last <= mem_rd0_data(8);

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        rp <= (others => '0');
      elsif adv = '1' then
        rp <= rnx;
      end if;
    end if;
  end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_fifo is
  port (
    clk : in std_logic;
    rst : in std_logic;
    src : in stream_8_t;
    src_ready : buffer std_logic;
    dst : buffer stream_8_t;
    dst_ready : in std_logic;
    cnt : buffer unsigned(4 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_fifo is
  signal wp : unsigned(4 downto 0) := (others => '0');
  signal rp : unsigned(4 downto 0) := (others => '0');
  attribute ram_style : string;
  type mem_t is array (0 to 15) of unsigned(7 downto 0);
  signal mem : mem_t;
  attribute ram_style of mem : signal is "distributed";
  signal inF : std_logic;
  signal outF : std_logic;
begin
  src_ready <= to_sl(cnt /= 16);
  dst.valid <= to_sl(cnt /= 0);
  dst.data <= mem(to_integer(rp(3 downto 0)));
  inF <= src.valid and src_ready;

  process (clk)
  begin
    if rising_edge(clk) then
      if src.valid = '1' and src_ready = '1' then mem(to_integer(wp(3 downto 0))) <= src.data; end if;
    end if;
  end process;

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        wp <= (others => '0');
      elsif src.valid = '1' and src_ready = '1' then
        if wp = 15 then
          wp <= (others => '0');
        else
          wp <= wp + 1;
        end if;
      end if;
    end if;
  end process;

  outF <= dst.valid and dst_ready;

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        rp <= (others => '0');
      elsif dst.valid = '1' and dst_ready = '1' then
        if rp = 15 then
          rp <= (others => '0');
        else
          rp <= rp + 1;
        end if;
      end if;
    end if;
  end process;

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        cnt <= (others => '0');
      else
        if inF = '1' and outF = '0' then cnt <= cnt + 1; end if;
        if outF = '1' and inF = '0' then cnt <= cnt - 1; end if;
      end if;
    end if;
  end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_slip_rx is
  port (
    clk : in std_logic;
    rst : in std_logic;
    i : in stream_uart_rx_t;
    i_ready : out std_logic;
    f : out stream_frame_8_t;
    f_ready : in std_logic;
    con : out stream_8_t;
    con_ready : in std_logic;
    drops : buffer unsigned(15 downto 0) := (others => '0')
  );
end entity;

architecture rtl of trace_slip_rx is
  signal inf : std_logic := '0';
  signal esc : std_logic := '0';
  signal bad : std_logic := '0';
  signal lost : std_logic := '0';
  signal n : unsigned(11 downto 0) := (others => '0');
  signal crc : unsigned(15 downto 0) := to_unsigned(65535, 16);
  signal d1 : unsigned(7 downto 0) := (others => '0');
  signal d2 : unsigned(7 downto 0) := (others => '0');
  signal d3 : unsigned(7 downto 0) := (others => '0');
  signal full : std_logic;
  signal cf_src : stream_8_t;
  signal q_tight : std_logic;
  signal cf_src_ready : std_logic;
  signal isend : std_logic;
  signal fin : std_logic;
  signal dv : std_logic;
  signal w : std_logic;
  signal ok : std_logic;
  signal q_commit : std_logic;
  signal q_rewind : std_logic;
  signal cs_valid : std_logic;
  signal x : unsigned(7 downto 0);
  signal s : unsigned(15 downto 0);
  signal s_1 : unsigned(15 downto 0);
  signal s_2 : unsigned(15 downto 0);
  signal s_3 : unsigned(15 downto 0);
  signal s_4 : unsigned(15 downto 0);
  signal s_5 : unsigned(15 downto 0);
  signal s_6 : unsigned(15 downto 0);
  signal s_7 : unsigned(15 downto 0);
begin
  i_ready <= '1';

  isend <= to_sl(i.data.v = 192);
  fin <= to_sl(i.valid = '1' and inf = '1' and isend = '1' and n /= 0);
  dv <= to_sl(i.valid = '1' and inf = '1' and isend = '0' and (i.data.v /= 219 or esc = '1'));
  w <= to_sl((dv = '1' and n >= 3) or (fin = '1' and n >= 4));
  ok <= to_sl(n >= 4 and crc = 0 and bad = '0' and lost = '0' and i.data.err = '0');
  q_commit <= fin and ok;
  q_rewind <= fin and not ok;
  q : entity work.trace_pktfifo
    port map (
      clk => clk,
      rst => rst,
      wr => w,
      wdata => d3,
      wlast => fin,
      commit => q_commit,
      rewind => q_rewind,
      dst => f,
      dst_ready => f_ready,
      full => full,
      tight => q_tight
    );

  cs_valid <= i.valid and not inf and not isend and not i.data.err;
  cf_src <= (data => i.data.v, valid => cs_valid);
  cf : entity work.trace_fifo
    port map (
      clk => clk,
      rst => rst,
      src => cf_src,
      src_ready => cf_src_ready,
      dst => con,
      dst_ready => con_ready,
      cnt => open
    );

  x <= sel(esc = '1' and i.data.v = 220, to_unsigned(192, 8), sel(esc = '1' and i.data.v = 221, to_unsigned(219, 8), i.data.v));
  s <= crc xor shift_left(resize(x, 16), 8);
  s_1 <= sel(s(15) = '1', shift_left(s, 1) xor to_unsigned(4129, 16), shift_left(s, 1));
  s_2 <= sel(s_1(15) = '1', shift_left(s_1, 1) xor to_unsigned(4129, 16), shift_left(s_1, 1));
  s_3 <= sel(s_2(15) = '1', shift_left(s_2, 1) xor to_unsigned(4129, 16), shift_left(s_2, 1));
  s_4 <= sel(s_3(15) = '1', shift_left(s_3, 1) xor to_unsigned(4129, 16), shift_left(s_3, 1));
  s_5 <= sel(s_4(15) = '1', shift_left(s_4, 1) xor to_unsigned(4129, 16), shift_left(s_4, 1));
  s_6 <= sel(s_5(15) = '1', shift_left(s_5, 1) xor to_unsigned(4129, 16), shift_left(s_5, 1));
  s_7 <= sel(s_6(15) = '1', shift_left(s_6, 1) xor to_unsigned(4129, 16), shift_left(s_6, 1));
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        inf <= '0';
        n <= (others => '0');
        crc <= to_unsigned(65535, 16);
        bad <= '0';
        lost <= '0';
        esc <= '0';
        drops <= (others => '0');
        d1 <= (others => '0');
        d2 <= (others => '0');
        d3 <= (others => '0');
      elsif i.valid = '1' then
        if inf = '0' then
          if isend = '1' then
            inf <= '1';
            n <= (others => '0');
            crc <= to_unsigned(65535, 16);
            bad <= '0';
            lost <= '0';
            esc <= '0';
          end if;
        elsif isend = '1' then
          if n /= 0 then
            inf <= '0';
            if ok = '0' then drops <= drops + 1; end if;
          end if;
        else
          esc <= to_sl(i.data.v = 219 and esc = '0');
          if i.data.err = '1' then bad <= '1'; end if;
          if dv = '1' then
            crc <= sel(s_7(15) = '1', shift_left(s_7, 1) xor to_unsigned(4129, 16), shift_left(s_7, 1));
            n <= n + 1;
            d1 <= x;
            d2 <= d1;
            d3 <= d2;
            if w = '1' and full = '1' then lost <= '1'; end if;
          end if;
        end if;
      end if;
    end if;
  end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_slip_tx is
  port (
    clk : in std_logic;
    rst : in std_logic;
    f : in stream_frame_8_t;
    f_ready : out std_logic;
    con : in stream_8_t;
    con_ready : out std_logic;
    o : out stream_8_t;
    o_ready : in std_logic
  );
end entity;

architecture rtl of trace_slip_tx is
  type t_state_t is (T_IDLE, T_TAKE, T_PUT, T_CODE, T_NEXT, T_ENDF);
  signal crc : unsigned(15 downto 0) := to_unsigned(65535, 16);
  signal pb : unsigned(7 downto 0) := (others => '0');
  signal lastb : std_logic := '0';
  signal ph : unsigned(1 downto 0) := (others => '0');
  signal t_state : t_state_t := T_IDLE;
  signal spec : std_logic;
  signal s : unsigned(15 downto 0);
  signal s_1 : unsigned(15 downto 0);
  signal s_2 : unsigned(15 downto 0);
  signal s_3 : unsigned(15 downto 0);
  signal s_4 : unsigned(15 downto 0);
  signal s_5 : unsigned(15 downto 0);
  signal s_6 : unsigned(15 downto 0);
  signal s_7 : unsigned(15 downto 0);
begin

  spec <= to_sl(pb = 192 or pb = 219);
  process (all)
  begin
    o.valid <= '0';
    o.data <= (others => '0');
    case t_state is
      when T_IDLE =>
        if f.valid = '1' then
          o.valid <= '1';
          o.data <= to_unsigned(192, 8);
        else
          o.valid <= con.valid;
          o.data <= con.data;
        end if;
      when T_PUT =>
        o.valid <= '1';
        o.data <= sel(spec = '1', to_unsigned(219, 8), pb);
      when T_CODE =>
        o.valid <= '1';
        o.data <= sel(pb = 192, to_unsigned(220, 8), to_unsigned(221, 8));
      when T_ENDF =>
        o.valid <= '1';
        o.data <= to_unsigned(192, 8);
      when others => null;
    end case;
  end process;

  s <= crc xor shift_left(resize(f.data, 16), 8);
  s_1 <= sel(s(15) = '1', shift_left(s, 1) xor to_unsigned(4129, 16), shift_left(s, 1));
  s_2 <= sel(s_1(15) = '1', shift_left(s_1, 1) xor to_unsigned(4129, 16), shift_left(s_1, 1));
  s_3 <= sel(s_2(15) = '1', shift_left(s_2, 1) xor to_unsigned(4129, 16), shift_left(s_2, 1));
  s_4 <= sel(s_3(15) = '1', shift_left(s_3, 1) xor to_unsigned(4129, 16), shift_left(s_3, 1));
  s_5 <= sel(s_4(15) = '1', shift_left(s_4, 1) xor to_unsigned(4129, 16), shift_left(s_4, 1));
  s_6 <= sel(s_5(15) = '1', shift_left(s_5, 1) xor to_unsigned(4129, 16), shift_left(s_5, 1));
  s_7 <= sel(s_6(15) = '1', shift_left(s_6, 1) xor to_unsigned(4129, 16), shift_left(s_6, 1));
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        crc <= to_unsigned(65535, 16);
        ph <= (others => '0');
        t_state <= T_IDLE;
        pb <= (others => '0');
        lastb <= '0';
      else
        case t_state is
          when T_IDLE =>
            if f.valid = '1' and o_ready = '1' then
              crc <= to_unsigned(65535, 16);
              ph <= (others => '0');
              t_state <= T_TAKE;
            end if;
          when T_TAKE =>
            if ph = 0 then
              if f.valid = '1' then
                pb <= f.data;
                lastb <= f.last;
                crc <= sel(s_7(15) = '1', shift_left(s_7, 1) xor to_unsigned(4129, 16), shift_left(s_7, 1));
                t_state <= T_PUT;
              end if;
            else
              pb <= sel(ph = 1, crc(15 downto 8), crc(7 downto 0));
              t_state <= T_PUT;
            end if;
          when T_PUT =>
            if o_ready = '1' then
              if spec = '1' then
                t_state <= T_CODE;
              else
                t_state <= T_NEXT;
              end if;
            end if;
          when T_CODE => if o_ready = '1' then t_state <= T_NEXT; end if;
          when T_NEXT =>
            if ph = 2 then
              t_state <= T_ENDF;
            elsif ph = 1 then
              ph <= to_unsigned(2, 2);
              t_state <= T_TAKE;
            else
              if lastb = '1' then ph <= to_unsigned(1, 2); end if;
              t_state <= T_TAKE;
            end if;
          when T_ENDF => if o_ready = '1' then t_state <= T_IDLE; end if;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  con_ready <= to_sl(t_state = T_IDLE and f.valid = '0' and o_ready = '1');
  f_ready <= to_sl(t_state = T_TAKE and ph = 0);
end architecture;
