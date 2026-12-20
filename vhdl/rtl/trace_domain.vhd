-- SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
-- trace_domain.vhd -- one traced clock domain on a byte-wide readout ring.  VHDL-2008, no vendor cells.
--
--   u : entity work.trace_domain generic map (W => 36, DEPTH => 1024, ID => x"00000001", TRIGGER => 0) port map (
--     ck, row(W-1 downto 0), en, trig  the traced clock and what to record; tie en and trig to 1 when not used
--     rck, rrst                       the readout clock, one for all units, and its reset (synchronous, active high)
--     ri, ri_ready                      ring in:  from the unit before (the first: from the host link)
--     ro, ro_ready )                    ring out: to the next unit (the last: to the host link)
--
--   W 2 .. 1024.  DEPTH a power of two, 16 .. 16384.  ID: what the host knows the unit by.
--   TRIGGER 0: one value and mask.  1: the nano FPGA of trace_nano, loaded with a trigger in Verilog by host/trigger.py.
--
-- trace_ram (a file of its own) is the block RAM: written on one clock, read into a register on the other.  Replace this one
-- module to use a vendor's RAM.
-- Constrain the paths between ck and rck: every crossing starts or ends in a register named *_sync0, or is held still
-- while it is looked at (settings, results): set_max_delay -datapath_only, or declare the clocks asynchronous.
-- needs trace_pkg.vhd
-- needs trace_nano.vhd
-- needs trace_ram.vhd

-- ITS FRONT: the sampled row with whether it is to be kept (v) and whether it is a trigger's (hit)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_sample is
  generic (
    W : natural := 32
  );
  port (
    ck : in std_logic;
    x : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    arm : in std_logic;
    frc : in std_logic;
    tgray : in unsigned(31 downto 0);
    val : in unsigned(W-1 downto 0);
    msk : in unsigned(W-1 downto 0);
    on_1 : buffer std_logic := '0';   -- on
    frcd : out std_logic := '0';
    tg : out unsigned(31 downto 0) := (others => '0');
    row : out unsigned(W-1 downto 0) := (others => '0');
    v : out std_logic := '0';
    hit : out std_logic := '0'
  );
end entity;

architecture rtl of trace_sample is
  signal r1 : unsigned(W-1 downto 0) := (others => '0');
  signal e1 : std_logic := '0';
  signal x1 : std_logic := '0';
  signal vr : unsigned(W-1 downto 0) := (others => '0');
  signal mr : unsigned(W-1 downto 0) := (others => '0');
  signal arm_c_sync0 : std_logic := '0';   -- arm_c$sync0
  signal frc_c_sync0 : std_logic := '0';   -- frc_c$sync0
  signal tg_c_sync0 : unsigned(31 downto 0) := (others => '0');   -- tg_c$sync0
begin

  process (ck)
  begin
    if rising_edge(ck) then
      arm_c_sync0 <= arm;
      on_1 <= arm_c_sync0;
      frc_c_sync0 <= frc;
      frcd <= frc_c_sync0;
      -- gray: one bit a step
      tg_c_sync0 <= tgray;
      tg <= tg_c_sync0;
      r1 <= x;
      e1 <= en;
      x1 <= trig;
      row <= r1;
      v <= e1;
      hit <= to_sl(x1 = '1' and ((r1 xor vr) and mr) = 0);
    end if;
  end process;

  process (ck)
  begin
    if rising_edge(ck) then
      -- idle: take the settings
      if on_1 = '0' then
        vr <= val;
        mr <= msk;
      end if;
    end if;
  end process;
end architecture;

-- the buffer is a ring of rows
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_capture is
  generic (
    W : natural := 32;
    AW : natural := 10
  );
  port (
    ck : in std_logic;
    on_1 : in std_logic;   -- on
    frcd : in std_logic;
    tg : in unsigned(31 downto 0);
    row : in unsigned(W-1 downto 0);
    v : in std_logic;
    hit : in std_logic;
    post : in unsigned(31 downto 0);
    busy : buffer std_logic := '0';
    done : buffer std_logic := '0';
    res_forced : out std_logic := '0';
    res_wp : buffer unsigned(AW-1 downto 0) := (others => '0');
    res_cnt : buffer unsigned(AW downto 0) := (others => '0');
    res_trow : out unsigned(AW-1 downto 0) := (others => '0');
    res_cyc : buffer unsigned(31 downto 0) := (others => '0');
    res_t0 : out unsigned(31 downto 0) := (others => '0');
    res_t1 : out unsigned(31 downto 0) := (others => '0');
    ext : out unsigned(159 downto 0);
    we : out std_logic;
    wa : out unsigned(AW-1 downto 0);
    wd : out unsigned(W-1 downto 0)
  );
end entity;

architecture rtl of trace_capture is
  signal pst : unsigned(AW-1 downto 0) := (others => '0');
  signal left : unsigned(AW-1 downto 0) := (others => '0');
  signal seen : std_logic := '0';
  signal st : std_logic;
begin
  ext <= (others => '0');
  st <= on_1 and not done and v;
  we <= st;
  wa <= res_wp;
  wd <= row;

  process (ck)
  begin
    if rising_edge(ck) then
      -- idle: take the setting, clear the rest
      if on_1 = '0' then
        pst <= post(AW-1 downto 0);
        busy <= '0';
        done <= '0';
        seen <= '0';
        res_forced <= '0';
        res_wp <= (others => '0');
        res_cnt <= (others => '0');
        res_cyc <= (others => '0');
      else
        busy <= '1';
        if busy = '0' then res_t0 <= tg; end if;
        if done = '0' then
          res_cyc <= res_cyc + 1;
          res_t1 <= tg;
        end if;
        if st = '1' then
          res_wp <= res_wp + 1;
          if res_cnt(AW) = '0' then res_cnt <= res_cnt + 1; end if;
          if seen = '1' then
            left <= left - 1;
            if left = 1 then done <= '1'; end if;
          elsif hit = '1' then
            seen <= '1';
            res_trow <= res_wp;
            left <= pst;
            if pst = 0 then done <= '1'; end if;
          end if;
        end if;
        if frcd = '1' and done = '0' then
          done <= '1';
          res_forced <= '1';
        end if;
      end if;
    end if;
  end process;
end architecture;

-- THE READOUT SIDE: everything in `rck`.  It keeps the settings, speaks the ring's frames and reads the RAM; inputs
-- marked async come from the traced side, `res` standing still while `done` is up.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_port is
  generic (
    W : natural := 32;
    CB : natural := 8;
    DEPTH : natural := 1024;
    AW : natural := 10;
    ID : unsigned(31 downto 0) := to_unsigned(0, 32);
    TRIGGER : natural := 0
  );
  port (
    rck : in std_logic;
    rrst : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic;
    oarm : buffer std_logic := '0';
    ofrc : out std_logic := '0';
    otg : out unsigned(31 downto 0) := (others => '0');
    ocfg : buffer unsigned(8*CB-1 downto 0) := (others => '0');
    opost : out unsigned(31 downto 0) := (others => '0');
    busy : in std_logic;
    done : in std_logic;
    res_forced : in std_logic;
    res_wp : in unsigned(AW-1 downto 0);
    res_cnt : in unsigned(AW downto 0);
    res_trow : in unsigned(AW-1 downto 0);
    res_cyc : in unsigned(31 downto 0);
    res_t0 : in unsigned(31 downto 0);
    res_t1 : in unsigned(31 downto 0);
    ext : in unsigned(159 downto 0);
    ra : out unsigned(AW-1 downto 0);
    q : in unsigned(W-1 downto 0)
  );
end entity;

architecture rtl of trace_port is
  constant QB_N : natural := (W + 7)/8;
  constant QB : unsigned(clog2(larger(19, (W+7)/8)+1)-1 downto 0) := to_unsigned(QB_N, clog2(larger(19, (W+7)/8)+1));   -- bytes of a RAM word: a row, or with compression what comes of one
  constant AB : natural := 2;   -- bytes of ARM's `post`
  constant MR_N : natural := larger(1, 64/QB_N);
  constant MR : unsigned(6 downto 0) := to_unsigned(MR_N, 7);   -- words in a DATA frame
  constant HB_N : natural := 19;
  constant HB : unsigned(clog2(larger(19, QB_N)+1)-1 downto 0) := to_unsigned(HB_N, clog2(larger(19, QB_N)+1));   -- bytes of HEAD
  constant SB : natural := larger(HB_N, QB_N) + 1;   -- the sender's shift register: the longest header or a word, and a byte of padding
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
  constant RE_INFO : unsigned(7 downto 0) := x"10";
  constant RE_HEAD : unsigned(7 downto 0) := x"11";
  constant RE_DATA : unsigned(7 downto 0) := x"12";
  constant RE_ERROR : unsigned(7 downto 0) := x"13";
  constant TRACE_VERSION : unsigned(7 downto 0) := to_unsigned(1, 8);
  type s_state_t is (S_IDLE, S_HOP, S_PASS, S_HOP0, S_OP, S_ARGS, S_EXEC, S_PICK, S_PUT, S_WORD);
  signal tbin : unsigned(31 downto 0) := (others => '0');
  signal busy_r_sync0 : std_logic := '0';   -- busy_r$sync0
  signal busy_r : std_logic := '0';
  signal done_r_sync0 : std_logic := '0';   -- done_r$sync0
  signal done_r : std_logic := '0';
  signal v0 : std_logic := '0';
  signal d0 : unsigned(7 downto 0) := (others => '0');
  signal l0 : std_logic := '0';
  signal v1 : std_logic := '0';
  signal d1 : unsigned(7 downto 0) := (others => '0');
  signal l1 : std_logic := '0';
  signal take : std_logic;
  signal want : std_logic := '0';
  signal told : std_logic := '0';
  signal pinfo : std_logic := '0';
  signal perr : unsigned(2 downto 0) := (others => '0');
  signal phead : std_logic := '0';
  signal pdata : std_logic := '0';
  signal k : unsigned(AW downto 0) := (others => '0');
  signal opc : unsigned(7 downto 0) := (others => '0');
  signal len : unsigned(15 downto 0) := (others => '0');
  signal arg : unsigned(15 downto 0) := (others => '0');
  signal sh : unsigned(8*SB-1 downto 0) := (others => '0');
  signal n : unsigned(clog2(SB)-1 downto 0) := (others => '0');
  signal rn : unsigned(6 downto 0) := (others => '0');
  signal mine : std_logic := '0';
  signal s_state : s_state_t := S_IDLE;
  signal tnx : unsigned(31 downto 0);
  signal inb : std_logic;
  signal own : std_logic;
  signal base : unsigned(AW-1 downto 0);
begin

  tnx <= tbin + 1;
  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        busy_r_sync0 <= '0';
        busy_r <= '0';
        done_r_sync0 <= '0';
        done_r <= '0';
        tbin <= (others => '0');
        otg <= (others => '0');
      else
        busy_r_sync0 <= busy;
        busy_r <= busy_r_sync0;
        done_r_sync0 <= done;
        done_r <= done_r_sync0;
        tbin <= tbin + 1;
        for i in 0 to 30 loop
          otg(i) <= tnx(i) xor tnx(i+1);
        end loop;
        otg(31) <= tnx(31);
      end if;
    end if;
  end process;

  -- the ring's input register and its skid: `ready` is a flip-flop
  ri_ready <= not v1;

  inb <= ri.valid and not v1;
  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        v0 <= '0';
        d0 <= (others => '0');
        l0 <= '0';
        v1 <= '0';
        d1 <= (others => '0');
        l1 <= '0';
      elsif take = '1' or v0 = '0' then
        v0 <= v1 or inb;
        d0 <= sel(v1 = '1', d1, ri.data);
        l0 <= sel(v1 = '1', l1, ri.last);
        v1 <= '0';
      elsif inb = '1' then
        v1 <= '1';
        d1 <= ri.data;
        l1 <= ri.last;
      end if;
    end if;
  end process;

  own <= to_sl(pinfo = '1' or perr /= 0 or phead = '1' or pdata = '1');
  base <= sel(res_cnt(AW) = '1', res_wp, to_unsigned(0, AW));
  process (rck)
  begin
    if rising_edge(rck) then
      if rrst = '1' then
        oarm <= '0';
        told <= '0';
        phead <= '0';
        pdata <= '0';
        k <= (others => '0');
        s_state <= S_IDLE;
        mine <= '0';
        len <= (others => '0');
        opc <= (others => '0');
        arg <= (others => '0');
        ocfg <= (others => '0');
        pinfo <= '0';
        perr <= (others => '0');
        opost <= (others => '0');
        want <= '0';
        ofrc <= '0';
        rn <= (others => '0');
        sh <= (others => '0');
        n <= (others => '0');
      else
        -- arming: a new capture begins only when the one before has cleared in `ck`
        if want = '1' and oarm = '0' and busy_r = '0' and done_r = '0' then oarm <= '1'; end if;
        if oarm = '1' and done_r = '1' and told = '0' then
          told <= '1';
          phead <= '1';
          pdata <= to_sl(res_cnt /= 0);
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
              len <= len + 1;
              arg <= d0 & arg(15 downto 8);
              if opc = OP_LOAD and want = '0' then ocfg <= d0 & ocfg(8*CB-1 downto 8); end if;
              if l0 = '1' then s_state <= S_EXEC; end if;
            end if;
          when S_EXEC =>
            if opc = OP_INFO then pinfo <= '1'; end if;
            if opc = OP_LOAD then
              if want = '1' then
                perr <= ERR_ARMED;
              elsif len /= CB then
                perr <= ERR_LENGTH;
              end if;
            end if;
            if opc = OP_ARM then
              if want = '1' then
                perr <= ERR_ARMED;
              elsif len /= AB or arg >= DEPTH then
                perr <= ERR_LENGTH;
              else
                opost <= resize(arg, 32);
                want <= '1';
                told <= '0';
              end if;
            end if;
            if opc = OP_FORCE then
              if want = '1' then
                ofrc <= '1';
              else
                perr <= ERR_EMPTY;
              end if;
            end if;
            if opc = OP_DISARM then
              want <= '0';
              oarm <= '0';
              told <= '0';
              ofrc <= '0';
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
                pdata <= to_sl(arg < res_cnt);
                k <= arg(AW downto 0);
              end if;
            end if;
            if opc > OP_SEND then perr <= ERR_UNKNOWN; end if;
            s_state <= S_IDLE;
          -- a frame of this unit's own
          when S_PICK =>
            mine <= '0';
            rn <= (others => '0');
            if perr /= 0 then
              sh <= to_unsigned(0, 8*SB-32) & opc & to_unsigned(0, 5) & perr & RE_ERROR & to_unsigned(128, 8);
              n <= to_unsigned(4, clog2(SB));
              perr <= (others => '0');
            elsif pinfo = '1' then
              sh <= to_unsigned(0, 8*SB-92) & done_r & busy_r & oarm & want & to_unsigned(TRIGGER, 8) & to_unsigned(AW, 8) & to_unsigned(W, 16) & to_unsigned(ID, 32) & TRACE_VERSION & RE_INFO & to_unsigned(128, 8);
              n <= to_unsigned(12, clog2(SB));
              pinfo <= '0';
            elsif phead = '1' then
              sh <= to_unsigned(0, 8*SB-152) & res_t1 & res_cyc & res_t0 & resize(res_trow - base, 16) & resize(res_cnt, 16) & to_unsigned(0, 7) & res_forced & RE_HEAD & to_unsigned(128, 8);
              n <= HB;
              phead <= '0';
            else
              sh <= to_unsigned(0, 8*SB-32) & resize(k, 16) & RE_DATA & to_unsigned(128, 8);
              n <= to_unsigned(4, clog2(SB));
              rn <= MR;
            end if;
            s_state <= S_PUT;
          when S_PUT =>
            if ro_ready = '1' then
              sh <= to_unsigned(0, 8) & sh(8*SB-1 downto 8);
              n <= n - 1;
              if n = 1 then
                if rn = 0 then
                  s_state <= S_IDLE;
                else
                  s_state <= S_WORD;
                end if;
              end if;
            end if;
          -- the word at k, read since k was set
          when S_WORD =>
            sh <= to_unsigned(0, 8*SB-W) & q;
            n <= QB;
            k <= k + 1;
            if k + 1 = res_cnt then pdata <= '0'; end if;
            rn <= sel(k + 1 = res_cnt, to_unsigned(0, 7), rn - 1);
            s_state <= S_PUT;
          when others => null;
        end case;
      end if;
    end if;
  end process;

  ra <= base + k(AW-1 downto 0);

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
        ro.data <= sh(7 downto 0);
        ro.last <= to_sl(n = 1 and rn = 0);
      when others => null;
    end case;
  end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_domain_trig0 is
  generic (
    W : natural := 32;
    DEPTH : natural := 1024;
    ID : unsigned(31 downto 0) := to_unsigned(0, 32)
  );
  port (
    ck : in std_logic;
    row : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    rck : in std_logic;
    rrst : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic
  );
end entity;

architecture rtl of trace_domain_trig0 is
  constant AW : natural := clog2(DEPTH);
  constant RB : natural := (W + 7)/8;
  constant CB : natural := 2*RB;   -- bytes of the trigger's settings
  signal arm : std_logic;
  signal frc : std_logic;
  signal tgr : unsigned(31 downto 0);
  signal cfg : unsigned(8*CB-1 downto 0);
  signal post : unsigned(31 downto 0);
  signal on_1 : std_logic;   -- on
  signal frcd : std_logic;
  signal tg : unsigned(31 downto 0);
  signal r2 : unsigned(W-1 downto 0);
  signal v : std_logic;
  signal hit : std_logic;
  signal busy : std_logic;
  signal done : std_logic;
  signal res_forced : std_logic;
  signal res_wp : unsigned(AW-1 downto 0);
  signal res_cnt : unsigned(AW downto 0);
  signal res_trow : unsigned(AW-1 downto 0);
  signal res_cyc : unsigned(31 downto 0);
  signal res_t0 : unsigned(31 downto 0);
  signal res_t1 : unsigned(31 downto 0);
  signal ext : unsigned(159 downto 0);
  signal we : std_logic;
  signal wa : unsigned(AW-1 downto 0);
  signal wd : unsigned(W-1 downto 0);
  signal ra : unsigned(AW-1 downto 0);
  signal q : unsigned(W-1 downto 0);
begin

  s : entity work.trace_sample generic map (W => W)
    port map (
      ck => ck,
      x => row,
      en => en,
      trig => trig,
      arm => arm,
      frc => frc,
      tgray => tgr,
      val => cfg(W-1 downto 0),
      msk => cfg(W+8*RB-1 downto 8*RB),
      on_1 => on_1,
      frcd => frcd,
      tg => tg,
      row => r2,
      v => v,
      hit => hit
    );

  c : entity work.trace_capture generic map (W => W, AW => AW)
    port map (
      ck => ck,
      on_1 => on_1,
      frcd => frcd,
      tg => tg,
      row => r2,
      v => v,
      hit => hit,
      post => post,
      busy => busy,
      done => done,
      res_forced => res_forced,
      res_wp => res_wp,
      res_cnt => res_cnt,
      res_trow => res_trow,
      res_cyc => res_cyc,
      res_t0 => res_t0,
      res_t1 => res_t1,
      ext => ext,
      we => we,
      wa => wa,
      wd => wd
    );

  b : entity work.trace_ram generic map (W => W, DEPTH => DEPTH, AW => AW)
    port map (
      ck => ck,
      we => we,
      wa => wa,
      wd => wd,
      rck => rck,
      ra => ra,
      q => q
    );

  p : entity work.trace_port generic map (W => W, CB => CB, DEPTH => DEPTH, AW => AW, ID => ID, TRIGGER => 0)
    port map (
      rck => rck,
      rrst => rrst,
      ri => ri,
      ri_ready => ri_ready,
      ro => ro,
      ro_ready => ro_ready,
      oarm => arm,
      ofrc => frc,
      otg => tgr,
      ocfg => cfg,
      opost => post,
      busy => busy,
      done => done,
      res_forced => res_forced,
      res_wp => res_wp,
      res_cnt => res_cnt,
      res_trow => res_trow,
      res_cyc => res_cyc,
      res_t0 => res_t0,
      res_t1 => res_t1,
      ext => ext,
      ra => ra,
      q => q
    );
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_domain_trig1 is
  generic (
    W : natural := 160;
    DEPTH : natural := 2048;
    ID : unsigned(31 downto 0) := to_unsigned(77, 32)
  );
  port (
    ck : in std_logic;
    row : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    rck : in std_logic;
    rrst : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic
  );
end entity;

architecture rtl of trace_domain_trig1 is
  constant AW : natural := clog2(DEPTH);
  constant RB : natural := (W + 7)/8;
  constant CB : natural := 8*RB + 55;   -- bytes of the trigger's settings
  signal arm : std_logic;
  signal frc : std_logic;
  signal tgr : unsigned(31 downto 0);
  signal cfg : unsigned(8*CB-1 downto 0);
  signal post : unsigned(31 downto 0);
  signal on_1 : std_logic;   -- on
  signal frcd : std_logic;
  signal tg : unsigned(31 downto 0);
  signal r2 : unsigned(W-1 downto 0);
  signal v : std_logic;
  signal hit : std_logic;
  signal busy : std_logic;
  signal done : std_logic;
  signal res_forced : std_logic;
  signal res_wp : unsigned(AW-1 downto 0);
  signal res_cnt : unsigned(AW downto 0);
  signal res_trow : unsigned(AW-1 downto 0);
  signal res_cyc : unsigned(31 downto 0);
  signal res_t0 : unsigned(31 downto 0);
  signal res_t1 : unsigned(31 downto 0);
  signal ext : unsigned(159 downto 0);
  signal we : std_logic;
  signal wa : unsigned(AW-1 downto 0);
  signal wd : unsigned(W-1 downto 0);
  signal ra : unsigned(AW-1 downto 0);
  signal q : unsigned(W-1 downto 0);
begin

  s : entity work.trace_nano generic map (W => W, RB => RB)
    port map (
      ck => ck,
      x => row,
      en => en,
      trig => trig,
      arm => arm,
      frc => frc,
      tgray => tgr,
      cfg => cfg,
      on_1 => on_1,
      frcd => frcd,
      tg => tg,
      row => r2,
      v => v,
      hit => hit
    );

  c : entity work.trace_capture generic map (W => W, AW => AW)
    port map (
      ck => ck,
      on_1 => on_1,
      frcd => frcd,
      tg => tg,
      row => r2,
      v => v,
      hit => hit,
      post => post,
      busy => busy,
      done => done,
      res_forced => res_forced,
      res_wp => res_wp,
      res_cnt => res_cnt,
      res_trow => res_trow,
      res_cyc => res_cyc,
      res_t0 => res_t0,
      res_t1 => res_t1,
      ext => ext,
      we => we,
      wa => wa,
      wd => wd
    );

  b : entity work.trace_ram generic map (W => W, DEPTH => DEPTH, AW => AW)
    port map (
      ck => ck,
      we => we,
      wa => wa,
      wd => wd,
      rck => rck,
      ra => ra,
      q => q
    );

  p : entity work.trace_port generic map (W => W, CB => CB, DEPTH => DEPTH, AW => AW, ID => ID, TRIGGER => 1)
    port map (
      rck => rck,
      rrst => rrst,
      ri => ri,
      ri_ready => ri_ready,
      ro => ro,
      ro_ready => ro_ready,
      oarm => arm,
      ofrc => frc,
      otg => tgr,
      ocfg => cfg,
      opost => post,
      busy => busy,
      done => done,
      res_forced => res_forced,
      res_wp => res_wp,
      res_cnt => res_cnt,
      res_trow => res_trow,
      res_cyc => res_cyc,
      res_t0 => res_t0,
      res_t1 => res_t1,
      ext => ext,
      ra => ra,
      q => q
    );
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.trace_pkg.all;

entity trace_domain is
  generic (
    W : natural := 32;
    DEPTH : natural := 1024;
    ID : unsigned(31 downto 0) := to_unsigned(0, 32);
    TRIGGER : natural := 0
  );
  port (
    ck : in std_logic;
    row : in unsigned(W-1 downto 0);
    en : in std_logic;
    trig : in std_logic;
    rck : in std_logic;
    rrst : in std_logic;
    ri : in stream_frame_8_t;
    ri_ready : out std_logic;
    ro : out stream_frame_8_t;
    ro_ready : in std_logic
  );
end entity;

architecture rtl of trace_domain is
begin
  trig0 : if TRIGGER = 0 generate
    u : entity work.trace_domain_trig0 generic map (W => W, DEPTH => DEPTH, ID => ID) port map (
      ck => ck,
      row => row,
      en => en,
      trig => trig,
      rck => rck,
      rrst => rrst,
      ri => ri,
      ri_ready => ri_ready,
      ro => ro,
      ro_ready => ro_ready
    );
  end generate;
  trig1 : if TRIGGER = 1 generate
    u : entity work.trace_domain_trig1 generic map (W => W, DEPTH => DEPTH, ID => ID) port map (
      ck => ck,
      row => row,
      en => en,
      trig => trig,
      rck => rck,
      rrst => rrst,
      ri => ri,
      ri_ready => ri_ready,
      ro => ro,
      ro_ready => ro_ready
    );
  end generate;
  assert TRIGGER = 0 or TRIGGER = 1 report "TRIGGER_must_be_0_1" severity failure;
end architecture;
