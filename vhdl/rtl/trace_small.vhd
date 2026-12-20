-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_small.vhd -- trace_domain for a small FPGA: the traced signals are in the readout's clock, plain rows of at most 64
-- bits.  The same ring, frames and host.  VHDL-2008, no vendor cells.
--
--   u : entity work.trace_small generic map (W => 10, DEPTH => 256, ID_P => x"00000001") port map (
--     rck, rrst                       the one clock, and its reset (synchronous, active high)
--     row(W-1 downto 0), en, trig               what to record; tie en and trig to 1 when not used
--     ri, ri_ready                      ring in:  from the unit before (the first: from the host link)
--     ro, ro_ready )                    ring out: to the next unit (the last: to the host link)
--
--   W 2 .. 64.  DEPTH a power of two, 16 .. 16384.  ri_ready depends on ro_ready without a register between: for a few
--   units on a ring.
-- needs trace_pkg.vhd
-- needs trace_ram.vhd

-- a trace unit for signals of the readout's own clock: plain rows, the same frames as trace_domain
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_small is
  generic (
    W : natural := 10;
    DEPTH : natural := 256;
    ID_P : unsigned(31 downto 0) := to_unsigned(0, 32)
  );
  port (
    rck : in std_logic;
    rrst : in std_logic;
    row : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic
  );
end entity;

architecture rtl of trace_small is
  constant AW : natural := clog2(DEPTH);
  constant QB : natural := (W + 7)/8;   -- bytes of a row
  constant CB : natural := 2*QB;   -- bytes of the trigger's settings: value, then mask
  constant MB : natural := 6 - clog2(QB);
  constant MR : natural := 2**MB;   -- a DATA frame ends before a row whose number MR divides
  constant LW : natural := clog2(CB+2);
  constant LM : natural := CB + 1;   -- where the count of argument bytes stops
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
  constant TRACE_VERSION : unsigned(7 downto 0) := to_unsigned(1, 8);
  type s_state_t is (S_IDLE, S_HOP, S_PASS, S_HOP0, S_OP, S_ARGS, S_EXEC, S_PICK, S_PUT, S_DATA, S_WORD);
  signal r1 : unsigned(W-1 downto 0) := (others => '0');
  signal e1 : std_logic := '0';
  signal x1 : std_logic := '0';
  signal cfg : unsigned(8*CB-1 downto 0) := (others => '0');
  signal post : unsigned(AW-1 downto 0) := (others => '0');
  signal tb : unsigned(31 downto 0) := (others => '0');
  signal t0 : unsigned(31 downto 0) := (others => '0');
  signal t1 : unsigned(31 downto 0) := (others => '0');
  signal on_1 : std_logic := '0';   -- on
  signal dn : std_logic := '0';
  signal seen : std_logic := '0';
  signal frc : std_logic := '0';
  signal forced : std_logic := '0';
  signal wp : unsigned(AW-1 downto 0) := (others => '0');
  signal full : std_logic := '0';
  signal trow : unsigned(AW-1 downto 0) := (others => '0');
  signal left : unsigned(AW-1 downto 0) := (others => '0');
  signal v0 : std_logic := '0';
  signal d0 : unsigned(7 downto 0) := (others => '0');
  signal l0 : std_logic := '0';
  signal mine : std_logic := '0';
  signal take : std_logic;
  signal opc : unsigned(7 downto 0) := (others => '0');
  signal len : unsigned(LW-1 downto 0) := (others => '0');
  signal arg : unsigned(15 downto 0) := (others => '0');
  signal pinfo : std_logic := '0';
  signal perr : unsigned(2 downto 0) := (others => '0');
  signal phead : std_logic := '0';
  signal pdata : std_logic := '0';
  signal told : std_logic := '0';
  signal k : unsigned(AW downto 0) := (others => '0');
  signal n : unsigned(4 downto 0) := (others => '0');
  signal bor : unsigned(1 downto 0) := (others => '0');
  signal kind : unsigned(1 downto 0) := (others => '0');
  signal bi : unsigned(2 downto 0) := (others => '0');
  signal q : unsigned(W-1 downto 0);
  signal s_state : s_state_t := S_IDLE;
  signal live : std_logic;
  signal st : std_logic;
  signal base : unsigned(AW-1 downto 0);
  signal ra : unsigned(AW-1 downto 0);
  signal qw : unsigned(71 downto 0);
  signal hit : std_logic;
  signal rows : unsigned(AW downto 0);
  signal own : std_logic;
  signal t1b : unsigned(7 downto 0);
  signal t0b : unsigned(7 downto 0);
  signal dif : unsigned(9 downto 0);
  signal fin : std_logic;
  signal k16 : unsigned(15 downto 0);
  signal eor : std_logic;
  signal eof : std_logic;
  signal t16 : unsigned(15 downto 0);
  signal r16 : unsigned(15 downto 0);
  signal fbyte : unsigned(7 downto 0);
  signal hd : unsigned(7 downto 0);
  signal t0n : std_logic;
  signal t1n : std_logic;
  signal tm : unsigned(7 downto 0);
  signal sbyte : unsigned(7 downto 0);
  signal w16 : unsigned(15 downto 0);
  signal id : unsigned(31 downto 0);
begin

  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        tb <= (others => '0');
        r1 <= (others => '0');
        e1 <= '0';
        x1 <= '0';
      else
        tb <= tb + 1;
        r1 <= row;
        e1 <= en;
        x1 <= trig;
      end if;
    end if;
  end process;

  live <= on_1 and not dn;
  st <= live and e1;
  base <= wp when full = '1' else (others => '0');
  ra <= base + k(AW-1 downto 0);
  b : entity work.trace_ram generic map (W => W, DEPTH => DEPTH, AW => AW)
    port map (
      ck => rck,
      we => st,
      wa => wp,
      wd => r1,
      rck => rck,
      ra => ra,
      q => q
    );

  qw <= resize(q, 72);

  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        t1 <= (others => '0');
      elsif live = '1' then
        t1 <= tb;
      end if;
    end if;
  end process;

  hit <= to_sl(x1 = '1' and ((r1 xor cfg(W-1 downto 0)) and cfg(W+8*QB-1 downto 8*QB)) = 0);
  rows <= full & sel(full = '1', to_unsigned(0, AW), wp);
  own <= to_sl(pinfo = '1' or perr /= 0 or phead = '1' or pdata = '1');
  t1b <= sel(n(1 downto 0) = 0, t1(7 downto 0), sel(n(1 downto 0) = 1, t1(15 downto 8), sel(n(1 downto 0) = 2, t1(23 downto 16), t1(31 downto 24))));
  t0b <= sel(n(1 downto 0) = 0, t0(7 downto 0), sel(n(1 downto 0) = 1, t0(15 downto 8), sel(n(1 downto 0) = 2, t0(23 downto 16), t0(31 downto 24))));
  dif <= resize(t1b, 10) - resize(t0b, 10) + unsigned'(rep(bor(1), 8) & bor);
  fin <= to_sl(n = sel(kind = 0, to_unsigned(12, 5), sel(kind = 1, to_unsigned(19, 5), to_unsigned(4, 5))));
  k16 <= resize(k, 16);
  eor <= to_sl(bi = QB-1);
  eof <= to_sl(eor = '1' and (k16(MB-1 downto 0) = MR-1 or k + 1 = rows));
  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        wp <= (others => '0');
        full <= '0';
        left <= (others => '0');
        dn <= '0';
        seen <= '0';
        trow <= (others => '0');
        forced <= '0';
        told <= '0';
        phead <= '0';
        pdata <= '0';
        k <= (others => '0');
        s_state <= S_IDLE;
        mine <= '0';
        len <= (others => '0');
        opc <= (others => '0');
        arg <= (others => '0');
        cfg <= (others => '0');
        pinfo <= '0';
        perr <= (others => '0');
        post <= (others => '0');
        t0 <= (others => '0');
        on_1 <= '0';
        frc <= '0';
        n <= (others => '0');
        bor <= (others => '0');
        kind <= (others => '0');
        bi <= (others => '0');
      else
        if st = '1' then
          wp <= wp + 1;
          if wp = DEPTH-1 then full <= '1'; end if;
          if seen = '1' then
            left <= left - 1;
            if left = 1 then dn <= '1'; end if;
          elsif hit = '1' then
            seen <= '1';
            trow <= wp;
            left <= post;
            if post = 0 then dn <= '1'; end if;
          end if;
        end if;
        if live = '1' and frc = '1' then
          dn <= '1';
          forced <= '1';
        end if;
        if dn = '1' and told = '0' then
          told <= '1';
          phead <= '1';
          pdata <= to_sl(rows /= 0);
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
              if len /= LM then len <= len + 1; end if;
              arg <= d0 & arg(15 downto 8);
              if opc = OP_LOAD and on_1 = '0' then cfg <= d0 & cfg(8*CB-1 downto 8); end if;
              if l0 = '1' then s_state <= S_EXEC; end if;
            end if;
          when S_EXEC =>
            if opc = OP_INFO then pinfo <= '1'; end if;
            if opc = OP_LOAD then
              if on_1 = '1' then
                perr <= ERR_ARMED;
              elsif len /= CB then
                perr <= ERR_LENGTH;
              end if;
            end if;
            if opc = OP_ARM then
              if on_1 = '1' then
                perr <= ERR_ARMED;
              elsif len /= 2 or arg >= DEPTH then
                perr <= ERR_LENGTH;
              else
                post <= arg(AW-1 downto 0);
                t0 <= tb + 1;
                on_1 <= '1';
                told <= '0';
                dn <= '0';
                seen <= '0';
                forced <= '0';
                wp <= (others => '0');
                full <= '0';
              end if;
            end if;
            if opc = OP_FORCE then
              if on_1 = '1' then
                frc <= '1';
              else
                perr <= ERR_EMPTY;
              end if;
            end if;
            if opc = OP_DISARM then
              on_1 <= '0';
              told <= '0';
              dn <= '0';
              frc <= '0';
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
                pdata <= to_sl(arg < rows);
                k <= arg(AW downto 0);
              end if;
            end if;
            if opc > OP_SEND then perr <= ERR_UNKNOWN; end if;
            s_state <= S_IDLE;
          -- a frame of this unit's own: its kind, its bytes, then rows
          when S_PICK =>
            mine <= '0';
            n <= to_unsigned(1, 5);
            bor <= to_unsigned(1, 2);
            kind <= sel(perr /= 0, to_unsigned(3, 2), sel(pinfo = '1', to_unsigned(0, 2), sel(phead = '1', to_unsigned(1, 2), to_unsigned(2, 2))));
            s_state <= S_PUT;
          when S_PUT =>
            if ro_ready = '1' then
              n <= n + 1;
              if n(3) = '1' and n(2) = '1' then bor <= dif(9 downto 8); end if;
              if fin = '1' then
                if kind = 0 then pinfo <= '0'; end if;
                if kind = 1 then phead <= '0'; end if;
                if kind = 3 then perr <= (others => '0'); end if;
                bi <= (others => '0');
                if kind = 2 then
                  s_state <= S_DATA;
                else
                  s_state <= S_IDLE;
                end if;
              end if;
            end if;
          when S_DATA =>
            if ro_ready = '1' then
              if eor = '1' then
                bi <= (others => '0');
                k <= k + 1;
                if k + 1 = rows then pdata <= '0'; end if;
                if eof = '1' then
                  s_state <= S_IDLE;
                else
                  s_state <= S_WORD;
                end if;
              else
                bi <= bi + 1;
              end if;
            end if;
          -- the row at k, read since k was set
          when S_WORD => s_state <= S_DATA;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  -- the ring's input register
  ri_ready <= take or not v0;

  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        v0 <= '0';
        d0 <= (others => '0');
        l0 <= '0';
      elsif take = '1' or v0 = '0' then
        v0 <= ri.valid;
        d0 <= ri.data;
        l0 <= ri.last;
      end if;
    end if;
  end process;

  t16 <= resize(trow - base, 16);
  r16 <= resize(rows, 16);
  fbyte <= to_unsigned(0, 7) & forced;
  hd <= sel(n = 3, fbyte, sel(n = 4, r16(7 downto 0), sel(n = 5, r16(15 downto 8), sel(n = 6, t16(7 downto 0), t16(15 downto 8)))));
  t0n <= sel(n(1 downto 0) = 0, t0(8), sel(n(1 downto 0) = 1, t0(16), sel(n(1 downto 0) = 2, t0(24), '0')));
  t1n <= sel(n(1 downto 0) = 0, t1(8), sel(n(1 downto 0) = 1, t1(16), sel(n(1 downto 0) = 2, t1(24), '0')));
  tm <= sel(n(4) = '1', t1b xor unsigned'(t1n & t1b(7 downto 1)), sel(n(2) = '1', dif(7 downto 0), t0b xor unsigned'(t0n & t0b(7 downto 1))));
  sbyte <= to_unsigned(0, 4) & dn & rep(on_1, 3);
  w16 <= to_unsigned(W, 16);
  id <= to_unsigned(ID_P, 32);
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
        ro.data <= sel(n = 1, to_unsigned(128, 8), sel(n = 2, to_unsigned(4, 6) & kind, sel(kind = 0, sel(n = 0, to_unsigned(0, 8), sel(n = 1, to_unsigned(0, 8), sel(n = 2, to_unsigned(0, 8), sel(n = 3, TRACE_VERSION, sel(n = 4, id(7 downto 0), sel(n = 5, id(15 downto 8), sel(n = 6, id(23 downto 16), sel(n = 7, id(31 downto 24), sel(n = 8, w16(7 downto 0), sel(n = 9, w16(15 downto 8), sel(n = 10, to_unsigned(AW, 8), sel(n = 11, to_unsigned(0, 8), sel(n = 12, sbyte, to_unsigned(0, 8)))))))))))))), sel(kind = 1, sel(n(3) = '1' or n(4) = '1', tm, hd), sel(kind = 2, sel(n(0) = '1', k16(7 downto 0), k16(15 downto 8)), sel(n(0) = '1', resize(perr, 8), opc))))));
        ro.last <= to_sl(fin = '1' and kind /= 2);
      when S_DATA =>
        ro.valid <= '1';
        ro.data <= sel(bi = 0, qw(7 downto 0), sel(bi = 1, qw(15 downto 8), sel(bi = 2, qw(23 downto 16), sel(bi = 3, qw(31 downto 24), sel(bi = 4, qw(39 downto 32), sel(bi = 5, qw(47 downto 40), sel(bi = 6, qw(55 downto 48), sel(bi = 7, qw(63 downto 56), to_unsigned(0, 8)))))))));
        ro.last <= eof;
      when others => null;
    end case;
  end process;
end architecture;
