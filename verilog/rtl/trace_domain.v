// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// trace_domain.v -- one traced clock domain on a byte-wide readout ring.  Verilog-2001, no vendor cells.
//
//   trace_domain #(.W(36), .DEPTH(1024), .ID(32'h1), .TRIGGER(0)) u (
//     .ck, .row[W], .en, .trig          the traced clock and what to record; tie en and trig to 1 when not used
//     .rck, .rrst                       the readout clock, one for all units, and its reset (synchronous, active high)
//     .ri_valid .ri_ready .ri_data[8] .ri_last     ring in:  from the unit before (the first: from the host link)
//     .ro_valid .ro_ready .ro_data[8] .ro_last )   ring out: to the next unit (the last: to the host link)
//
//   W 2 .. 1024.  DEPTH a power of two, 16 .. 16384.  ID: what the host knows the unit by.
//   TRIGGER 0: one value and mask.  1: the nano FPGA of trace_nano, loaded with a trigger in Verilog by host/trigger.py.
//
// trace_ram (a file of its own) is the block RAM: written on one clock, read into a register on the other.  Replace this one
// module to use a vendor's RAM.
// Constrain the paths between ck and rck: every crossing starts or ends in a register named *_sync0, or is held still
// while it is looked at (settings, results): set_max_delay -datapath_only, or declare the clocks asynchronous.

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off PINCONNECTEMPTY */
// needs trace_nano.v
// needs trace_ram.v

// ITS FRONT: the sampled row with whether it is to be kept (v) and whether it is a trigger's (hit)
module trace_sample #(
  parameter W = 32
) (
  input  wire ck,
  input  wire [W-1:0] x,
  input  wire en,
  input  wire trig,
  input  wire arm,
  input  wire frc,
  input  wire [31:0] tgray,
  input  wire [W-1:0] val,
  input  wire [W-1:0] msk,
  output reg  on,
  output reg  frcd,
  output reg  [31:0] tg,
  output reg  [W-1:0] row,
  output reg  v,
  output reg  hit
);
  reg  [W-1:0] r1;
  reg  e1, x1;
  reg  [W-1:0] vr, mr;
  reg  arm_c_sync0, frc_c_sync0;
  reg  [31:0] tg_c_sync0;

  always @(posedge ck) begin
    arm_c_sync0 <= arm;
    on <= arm_c_sync0;
    frc_c_sync0 <= frc;
    frcd <= frc_c_sync0;
    // gray: one bit a step
    tg_c_sync0 <= tgray;
    tg <= tg_c_sync0;
    r1 <= x;
    e1 <= en;
    x1 <= trig;
    row <= r1;
    v <= e1;
    hit <= x1 && ((r1 ^ vr) & mr) == 0;
  end

  always @(posedge ck) begin
    // idle: take the settings
    if (!on) begin
      vr <= val;
      mr <= msk;
    end
  end
endmodule

// the buffer is a ring of rows
module trace_capture #(
  parameter W = 32,
  parameter AW = 10
) (
  input  wire ck,
  input  wire on,
  input  wire frcd,
  input  wire [31:0] tg,
  input  wire [W-1:0] row,
  input  wire v,
  input  wire hit,
  input  wire [31:0] post,
  output reg  busy,
  output reg  done,
  output reg  res_forced,
  output reg  [AW-1:0] res_wp,
  output reg  [AW:0] res_cnt,
  output reg  [AW-1:0] res_trow,
  output reg  [31:0] res_cyc,
  output reg  [31:0] res_t0,
  output reg  [31:0] res_t1,
  output wire [159:0] ext,
  output wire we,
  output wire [AW-1:0] wa,
  output wire [W-1:0] wd
);
  reg  [AW-1:0] pst, left;
  reg  seen;
  assign ext = 0;
  wire st = on && !done && v;
  assign we = st;
  assign wa = res_wp;
  assign wd = row;

  always @(posedge ck) begin
    // idle: take the setting, clear the rest
    if (!on) begin
      pst <= post[AW-1:0];
      busy <= 0;
      done <= 0;
      seen <= 0;
      res_forced <= 0;
      res_wp <= 0;
      res_cnt <= 0;
      res_cyc <= 0;
    end else begin
      busy <= 1;
      if (!busy) res_t0 <= tg;
      if (!done) begin
        res_cyc <= res_cyc + 1'b1;
        res_t1 <= tg;
      end
      if (st) begin
        res_wp <= res_wp + 1'b1;
        if (!res_cnt[AW]) res_cnt <= res_cnt + 1'b1;
        if (seen) begin
          left <= left - 1'b1;
          if (left == 1) done <= 1;
        end else if (hit) begin
          seen <= 1;
          res_trow <= res_wp;
          left <= pst;
          if (pst == 0) done <= 1;
        end
      end
      if (frcd && !done) begin
        done <= 1;
        res_forced <= 1;
      end
    end
  end
endmodule

// THE READOUT SIDE: everything in `rck`.  It keeps the settings, speaks the ring's frames and reads the RAM; inputs
// marked async come from the traced side, `res` standing still while `done` is up.
module trace_port #(
  parameter W = 32,
  parameter CB = 8,
  parameter DEPTH = 1024,
  parameter AW = 10,
  parameter [31:0] ID = 32'd0,
  parameter TRIGGER = 0
) (
  input  wire rck,
  input  wire rrst,
  input  wire [7:0] ri_data,
  input  wire ri_last,
  input  wire ri_valid,
  output wire ri_ready,
  output reg  [7:0] ro_data,
  output reg  ro_last,
  output reg  ro_valid,
  input  wire ro_ready,
  output reg  oarm,
  output reg  ofrc,
  output reg  [31:0] otg,
  output reg  [8*CB-1:0] ocfg,
  output reg  [31:0] opost,
  input  wire busy,
  input  wire done,
  input  wire res_forced,
  input  wire [AW-1:0] res_wp,
  input  wire [AW:0] res_cnt,
  input  wire [AW-1:0] res_trow,
  input  wire [31:0] res_cyc,
  input  wire [31:0] res_t0,
  input  wire [31:0] res_t1,
  input  wire [159:0] ext,
  output wire [AW-1:0] ra,
  input  wire [W-1:0] q
);
  localparam QB = (W + 7)/8;   // bytes of a RAM word: a row, or with compression what comes of one
  localparam AB = 2;   // bytes of ARM's `post`
  localparam MR = (64/QB > 1) ? 64/QB : 1;   // words in a DATA frame
  localparam HB = 19;   // bytes of HEAD
  localparam SB = ((HB > QB) ? HB : QB) + 1;   // the sender's shift register: the longest header or a word, and a byte of padding
  localparam [7:0] TRIGGER_8 = TRIGGER;
  localparam [7:0] AW_8 = AW;
  localparam [15:0] W_16 = W;
  localparam ERR_UNKNOWN = 1, ERR_ARMED = 2, ERR_EMPTY = 3, ERR_LENGTH = 4;
  localparam OP_INFO = 0, OP_LOAD = 1, OP_ARM = 2, OP_FORCE = 3, OP_DISARM = 4, OP_SEND = 5;
  localparam [7:0] RE_INFO = 8'h10, RE_HEAD = 8'h11, RE_DATA = 8'h12, RE_ERROR = 8'h13;
  localparam [7:0] TRACE_VERSION = 8'd1;
  localparam [3:0]
    S_IDLE = 4'd0, S_HOP = 4'd1, S_PASS = 4'd2, S_HOP0 = 4'd3, S_OP = 4'd4, S_ARGS = 4'd5,
    S_EXEC = 4'd6, S_PICK = 4'd7, S_PUT = 4'd8, S_WORD = 4'd9;
  reg  [31:0] tbin;
  reg  busy_r_sync0, busy_r, done_r_sync0, done_r, v0;
  reg  [7:0] d0;
  reg  l0, v1;
  reg  [7:0] d1;
  reg  l1, take, want, told, pinfo;
  reg  [2:0] perr;
  reg  phead, pdata;
  reg  [AW:0] k;
  reg  [7:0] opc;
  reg  [15:0] len;
  reg  [15:0] arg;
  reg  [8*SB-1:0] sh;
  reg  [$clog2(SB)-1:0] n;
  reg  [6:0] rn;
  reg  mine;
  reg  [3:0] s_state;

  wire [31:0] tnx = tbin + 1'b1;
  integer i;
  always @(posedge rck) begin
    if (rrst) begin
      busy_r_sync0 <= 0;
      busy_r <= 0;
      done_r_sync0 <= 0;
      done_r <= 0;
      tbin <= 0;
      otg <= 0;
    end else begin
      busy_r_sync0 <= busy;
      busy_r <= busy_r_sync0;
      done_r_sync0 <= done;
      done_r <= done_r_sync0;
      tbin <= tbin + 1'b1;
      for (i = 0; i < 31; i = i + 1) otg[i] <= tnx[i] ^ tnx[i+1];
      otg[31] <= tnx[31];
    end
  end

  // the ring's input register and its skid: `ready` is a flip-flop
  assign ri_ready = !v1;

  wire inb = ri_valid && !v1;
  always @(posedge rck) begin
    if (rrst) begin
      v0 <= 0;
      d0 <= 0;
      l0 <= 0;
      v1 <= 0;
      d1 <= 0;
      l1 <= 0;
    end else if (take || !v0) begin
      v0 <= v1 || inb;
      d0 <= v1 ? d1 : ri_data;
      l0 <= v1 ? l1 : ri_last;
      v1 <= 0;
    end else if (inb) begin
      v1 <= 1;
      d1 <= ri_data;
      l1 <= ri_last;
    end
  end

  wire own = pinfo || perr != 0 || phead || pdata;
  wire [AW-1:0] base = res_cnt[AW] ? res_wp : {AW{1'b0}};
  always @(posedge rck) begin
    if (rrst) begin
      oarm <= 0;
      told <= 0;
      phead <= 0;
      pdata <= 0;
      k <= 0;
      s_state <= S_IDLE;
      mine <= 0;
      len <= 0;
      opc <= 0;
      arg <= 0;
      ocfg <= 0;
      pinfo <= 0;
      perr <= 0;
      opost <= 0;
      want <= 0;
      ofrc <= 0;
      rn <= 0;
      sh <= 0;
      n <= 0;
    end else begin
      // arming: a new capture begins only when the one before has cleared in `ck`
      if (want && !oarm && !busy_r && !done_r) oarm <= 1;
      if (oarm && done_r && !told) begin
        told <= 1;
        phead <= 1;
        pdata <= res_cnt != 0;
        k <= 0;
      end
      case (s_state)
        S_IDLE:
          if (own && (mine || !v0)) s_state <= S_PICK;
          else if (v0) begin
            if (d0 == 0) s_state <= S_HOP0;
            else s_state <= S_HOP;
          end
        // a frame for someone else, or an answer: its hop steps, the rest passes
        S_HOP: begin
          mine <= 1;
          if (v0 && ro_ready) begin
            if (l0) s_state <= S_IDLE;
            else s_state <= S_PASS;
          end
        end
        S_PASS:
          if (v0 && ro_ready && l0) s_state <= S_IDLE;
        // a command for this unit
        S_HOP0: begin
          len <= 0;
          if (l0) s_state <= S_IDLE;
          else s_state <= S_OP;
        end
        S_OP:
          if (v0) begin
            opc <= d0;
            if (l0) s_state <= S_EXEC;
            else s_state <= S_ARGS;
          end
        S_ARGS:
          if (v0) begin
            len <= len + 1'b1;
            arg <= {d0, arg[15:8]};
            if (opc == OP_LOAD && !want) ocfg <= {d0, ocfg[8*CB-1:8]};
            if (l0) s_state <= S_EXEC;
          end
        S_EXEC: begin
          if (opc == OP_INFO) pinfo <= 1;
          if (opc == OP_LOAD) begin
            if (want) perr <= ERR_ARMED;
            else if (len != CB) perr <= ERR_LENGTH;
          end
          if (opc == OP_ARM) begin
            if (want) perr <= ERR_ARMED;
            else if (len != AB || arg >= DEPTH) perr <= ERR_LENGTH;
            else begin
              opost <= arg;
              want <= 1;
              told <= 0;
            end
          end
          if (opc == OP_FORCE) begin
            if (want) ofrc <= 1;
            else perr <= ERR_EMPTY;
          end
          if (opc == OP_DISARM) begin
            want <= 0;
            oarm <= 0;
            told <= 0;
            ofrc <= 0;
            phead <= 0;
            pdata <= 0;
          end
          if (opc == OP_SEND) begin
            if (!told) perr <= ERR_EMPTY;
            else if (len != 2) perr <= ERR_LENGTH;
            else begin
              phead <= 1;
              pdata <= arg < res_cnt;
              k <= arg[AW:0];
            end
          end
          if (opc > OP_SEND) perr <= ERR_UNKNOWN;
          s_state <= S_IDLE;
        end
        // a frame of this unit's own
        S_PICK: begin
          mine <= 0;
          rn <= 0;
          if (perr != 0) begin
            sh <= {{(8*SB-32){1'b0}}, opc, 5'd0, perr, RE_ERROR, 8'h80};
            n <= 4;
            perr <= 0;
          end else if (pinfo) begin
            sh <= {{(8*SB-92){1'b0}}, done_r, busy_r, oarm, want, TRIGGER_8, AW_8, W_16, ID, TRACE_VERSION, RE_INFO, 8'h80};
            n <= 12;
            pinfo <= 0;
          end else if (phead) begin
            sh <= {{(8*SB-152){1'b0}}, res_t1, res_cyc, res_t0, {(16-AW){1'b0}}, res_trow - base, {(15-AW){1'b0}}, res_cnt, 7'd0, res_forced, RE_HEAD, 8'h80};
            n <= HB;
            phead <= 0;
          end else begin
            sh <= {{(8*SB-32){1'b0}}, {(15-AW){1'b0}}, k, RE_DATA, 8'h80};
            n <= 4;
            rn <= MR;
          end
          s_state <= S_PUT;
        end
        S_PUT:
          if (ro_ready) begin
            sh <= {8'd0, sh[8*SB-1:8]};
            n <= n - 1'b1;
            if (n == 1) begin
              if (rn == 0) s_state <= S_IDLE;
              else s_state <= S_WORD;
            end
          end
        // the word at k, read since k was set
        S_WORD: begin
          sh <= {{(8*SB-W){1'b0}}, q};
          n <= QB;
          k <= k + 1'b1;
          if (k + 1'b1 == res_cnt) pdata <= 0;
          rn <= k + 1'b1 == res_cnt ? 7'd0 : rn - 1'b1;
          s_state <= S_PUT;
        end
        default: ;
      endcase
    end
  end

  assign ra = base + k[AW-1:0];

  always @* begin
    take = 0;
    ro_valid = 0;
    ro_data = 0;
    ro_last = 0;
    case (s_state)
      S_HOP: begin
        ro_valid = v0;
        ro_data = d0[7] ? d0 + 1'b1 : d0 - 1'b1;
        ro_last = l0;
        take = ro_ready;
      end
      S_PASS: begin
        ro_valid = v0;
        ro_data = d0;
        ro_last = l0;
        take = ro_ready;
      end
      S_HOP0: take = 1;
      S_OP: take = 1;
      S_ARGS: take = 1;
      S_PUT: begin
        ro_valid = 1;
        ro_data = sh[7:0];
        ro_last = n == 1 && rn == 0;
      end
      default: ;
    endcase
  end
endmodule

module trace_domain_trig0 #(
  parameter W = 32,
  parameter DEPTH = 1024,
  parameter [31:0] ID = 32'd0
) (
  input  wire ck,
  input  wire [W-1:0] row,
  input  wire en,
  input  wire trig,
  input  wire rck,
  input  wire rrst,
  input  wire [7:0] ri_data,
  input  wire ri_last,
  input  wire ri_valid,
  output wire ri_ready,
  output wire [7:0] ro_data,
  output wire ro_last,
  output wire ro_valid,
  input  wire ro_ready
);
  localparam AW = $clog2(DEPTH);
  localparam RB = (W + 7)/8;
  localparam CB = 2*RB;   // bytes of the trigger's settings
  wire arm, frc;
  wire [31:0] tgr;
  wire [8*CB-1:0] cfg;
  wire [31:0] post;
  wire on, frcd;
  wire [31:0] tg;
  wire [W-1:0] r2;
  wire v, hit, busy, done, res_forced;
  wire [AW-1:0] res_wp;
  wire [AW:0] res_cnt;
  wire [AW-1:0] res_trow;
  wire [31:0] res_cyc;
  wire [31:0] res_t0;
  wire [31:0] res_t1;
  wire [159:0] ext;
  wire we;
  wire [AW-1:0] wa;
  wire [W-1:0] wd;
  wire [AW-1:0] ra;
  wire [W-1:0] q;

  trace_sample #(.W(W)) s (
    .ck(ck),
    .x(row),
    .en(en),
    .trig(trig),
    .arm(arm),
    .frc(frc),
    .tgray(tgr),
    .val(cfg[W-1:0]),
    .msk(cfg[W+8*RB-1:8*RB]),
    .on(on),
    .frcd(frcd),
    .tg(tg),
    .row(r2),
    .v(v),
    .hit(hit)
  );

  trace_capture #(.W(W), .AW(AW)) c (
    .ck(ck),
    .on(on),
    .frcd(frcd),
    .tg(tg),
    .row(r2),
    .v(v),
    .hit(hit),
    .post(post),
    .busy(busy),
    .done(done),
    .res_forced(res_forced),
    .res_wp(res_wp),
    .res_cnt(res_cnt),
    .res_trow(res_trow),
    .res_cyc(res_cyc),
    .res_t0(res_t0),
    .res_t1(res_t1),
    .ext(ext),
    .we(we),
    .wa(wa),
    .wd(wd)
  );

  trace_ram #(.W(W), .DEPTH(DEPTH), .AW(AW)) b (
    .ck(ck),
    .we(we),
    .wa(wa),
    .wd(wd),
    .rck(rck),
    .ra(ra),
    .q(q)
  );

  trace_port #(.W(W), .CB(CB), .DEPTH(DEPTH), .AW(AW), .ID(ID), .TRIGGER(0)) p (
    .rck(rck),
    .rrst(rrst),
    .ri_data(ri_data),
    .ri_last(ri_last),
    .ri_valid(ri_valid),
    .ri_ready(ri_ready),
    .ro_data(ro_data),
    .ro_last(ro_last),
    .ro_valid(ro_valid),
    .ro_ready(ro_ready),
    .oarm(arm),
    .ofrc(frc),
    .otg(tgr),
    .ocfg(cfg),
    .opost(post),
    .busy(busy),
    .done(done),
    .res_forced(res_forced),
    .res_wp(res_wp),
    .res_cnt(res_cnt),
    .res_trow(res_trow),
    .res_cyc(res_cyc),
    .res_t0(res_t0),
    .res_t1(res_t1),
    .ext(ext),
    .ra(ra),
    .q(q)
  );
endmodule

module trace_domain_trig1 #(
  parameter W = 160,
  parameter DEPTH = 2048,
  parameter [31:0] ID = 32'd77
) (
  input  wire ck,
  input  wire [W-1:0] row,
  input  wire en,
  input  wire trig,
  input  wire rck,
  input  wire rrst,
  input  wire [7:0] ri_data,
  input  wire ri_last,
  input  wire ri_valid,
  output wire ri_ready,
  output wire [7:0] ro_data,
  output wire ro_last,
  output wire ro_valid,
  input  wire ro_ready
);
  localparam AW = $clog2(DEPTH);
  localparam RB = (W + 7)/8;
  localparam CB = 8*RB + 55;   // bytes of the trigger's settings
  wire arm, frc;
  wire [31:0] tgr;
  wire [8*CB-1:0] cfg;
  wire [31:0] post;
  wire on, frcd;
  wire [31:0] tg;
  wire [W-1:0] r2;
  wire v, hit, busy, done, res_forced;
  wire [AW-1:0] res_wp;
  wire [AW:0] res_cnt;
  wire [AW-1:0] res_trow;
  wire [31:0] res_cyc;
  wire [31:0] res_t0;
  wire [31:0] res_t1;
  wire [159:0] ext;
  wire we;
  wire [AW-1:0] wa;
  wire [W-1:0] wd;
  wire [AW-1:0] ra;
  wire [W-1:0] q;

  trace_nano #(.W(W), .RB(RB)) s (
    .ck(ck),
    .x(row),
    .en(en),
    .trig(trig),
    .arm(arm),
    .frc(frc),
    .tgray(tgr),
    .cfg(cfg),
    .on(on),
    .frcd(frcd),
    .tg(tg),
    .row(r2),
    .v(v),
    .hit(hit)
  );

  trace_capture #(.W(W), .AW(AW)) c (
    .ck(ck),
    .on(on),
    .frcd(frcd),
    .tg(tg),
    .row(r2),
    .v(v),
    .hit(hit),
    .post(post),
    .busy(busy),
    .done(done),
    .res_forced(res_forced),
    .res_wp(res_wp),
    .res_cnt(res_cnt),
    .res_trow(res_trow),
    .res_cyc(res_cyc),
    .res_t0(res_t0),
    .res_t1(res_t1),
    .ext(ext),
    .we(we),
    .wa(wa),
    .wd(wd)
  );

  trace_ram #(.W(W), .DEPTH(DEPTH), .AW(AW)) b (
    .ck(ck),
    .we(we),
    .wa(wa),
    .wd(wd),
    .rck(rck),
    .ra(ra),
    .q(q)
  );

  trace_port #(.W(W), .CB(CB), .DEPTH(DEPTH), .AW(AW), .ID(ID), .TRIGGER(1)) p (
    .rck(rck),
    .rrst(rrst),
    .ri_data(ri_data),
    .ri_last(ri_last),
    .ri_valid(ri_valid),
    .ri_ready(ri_ready),
    .ro_data(ro_data),
    .ro_last(ro_last),
    .ro_valid(ro_valid),
    .ro_ready(ro_ready),
    .oarm(arm),
    .ofrc(frc),
    .otg(tgr),
    .ocfg(cfg),
    .opost(post),
    .busy(busy),
    .done(done),
    .res_forced(res_forced),
    .res_wp(res_wp),
    .res_cnt(res_cnt),
    .res_trow(res_trow),
    .res_cyc(res_cyc),
    .res_t0(res_t0),
    .res_t1(res_t1),
    .ext(ext),
    .ra(ra),
    .q(q)
  );
endmodule

module trace_domain #(
  parameter W = 32,
  parameter DEPTH = 1024,
  parameter [31:0] ID = 32'd0,
  parameter TRIGGER = 0
) (
  input  wire ck,
  input  wire [W-1:0] row,
  input  wire en,
  input  wire trig,
  input  wire rck,
  input  wire rrst,
  input  wire [7:0] ri_data,
  input  wire ri_last,
  input  wire ri_valid,
  output wire ri_ready,
  output wire [7:0] ro_data,
  output wire ro_last,
  output wire ro_valid,
  input  wire ro_ready
);
  generate
    if (TRIGGER == 0) begin : trig0
      trace_domain_trig0 #(.W(W), .DEPTH(DEPTH), .ID(ID)) u (
        .ck(ck),
        .row(row),
        .en(en),
        .trig(trig),
        .rck(rck),
        .rrst(rrst),
        .ri_data(ri_data),
        .ri_last(ri_last),
        .ri_valid(ri_valid),
        .ri_ready(ri_ready),
        .ro_data(ro_data),
        .ro_last(ro_last),
        .ro_valid(ro_valid),
        .ro_ready(ro_ready)
      );
    end else if (TRIGGER == 1) begin : trig1
      trace_domain_trig1 #(.W(W), .DEPTH(DEPTH), .ID(ID)) u (
        .ck(ck),
        .row(row),
        .en(en),
        .trig(trig),
        .rck(rck),
        .rrst(rrst),
        .ri_data(ri_data),
        .ri_last(ri_last),
        .ri_valid(ri_valid),
        .ri_ready(ri_ready),
        .ro_data(ro_data),
        .ro_last(ro_last),
        .ro_valid(ro_valid),
        .ro_ready(ro_ready)
      );
    end else begin : refused_size
      TRIGGER_must_be_0_1 refused ();
    end
  endgenerate
endmodule

/* verilator lint_on DECLFILENAME */
/* verilator lint_on WIDTH */
/* verilator lint_on UNUSED */
/* verilator lint_on PINCONNECTEMPTY */
