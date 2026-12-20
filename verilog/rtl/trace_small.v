// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// trace_small.v -- trace_domain for a small FPGA: the traced signals are in the readout's clock, plain rows of at most 64
// bits.  The same ring, frames and host.  Verilog-2001, no vendor cells.
//
//   trace_small #(.W(10), .DEPTH(256), .ID(32'h1)) u (
//     .rck, .rrst                       the one clock, and its reset (synchronous, active high)
//     .row[W], .en, .trig               what to record; tie en and trig to 1 when not used
//     .ri_valid .ri_ready .ri_data[8] .ri_last     ring in:  from the unit before (the first: from the host link)
//     .ro_valid .ro_ready .ro_data[8] .ro_last )   ring out: to the next unit (the last: to the host link)
//
//   W 2 .. 64.  DEPTH a power of two, 16 .. 16384.  ri_ready depends on ro_ready without a register between: for a few
//   units on a ring.

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off PINCONNECTEMPTY */
module trace_ram #(
  parameter W = 10,
  parameter DEPTH = 256,
  parameter AW = 8
) (
  input  wire ck,
  input  wire we,
  input  wire [AW-1:0] wa,
  input  wire [W-1:0] wd,
  input  wire rck,
  input  wire [AW-1:0] ra,
  output reg  [W-1:0] q
);
  (* ram_style = "block" *) reg [W-1:0] m [0:DEPTH-1];

  always @(posedge ck) if (we) m[wa] <= wd;

  always @(posedge rck) q <= m[ra];
endmodule

// a trace unit for signals of the readout's own clock: plain rows, the same frames as trace_domain
module trace_small #(
  parameter W = 10,
  parameter DEPTH = 256,
  parameter [31:0] ID = 32'd0
) (
  input  wire rck,
  input  wire rrst,
  input  wire [W-1:0] row,
  input  wire en,
  input  wire trig,
  input  wire [7:0] ri_data,
  input  wire ri_last,
  input  wire ri_valid,
  output wire ri_ready,
  output reg  [7:0] ro_data,
  output reg  ro_last,
  output reg  ro_valid,
  input  wire ro_ready
);
  localparam AW = $clog2(DEPTH);
  localparam QB = (W+7)/8;
  localparam CB = 2*QB;   // bytes of the trigger's settings: value, then mask
  localparam LM = CB + 1;   // where the count of argument bytes stops
  localparam LW = $clog2(CB+2);
  localparam MB = 6 - $clog2(QB);
  localparam MR = 1 << MB;
  localparam [7:0] AW_8 = AW;
  localparam ERR_UNKNOWN = 1, ERR_ARMED = 2, ERR_EMPTY = 3, ERR_LENGTH = 4;
  localparam OP_INFO = 0, OP_LOAD = 1, OP_ARM = 2, OP_FORCE = 3, OP_DISARM = 4, OP_SEND = 5;
  localparam [7:0] TRACE_VERSION = 8'd1;
  localparam [3:0]
    S_IDLE = 4'd0, S_HOP = 4'd1, S_PASS = 4'd2, S_HOP0 = 4'd3, S_OP = 4'd4, S_ARGS = 4'd5,
    S_EXEC = 4'd6, S_PICK = 4'd7, S_PUT = 4'd8, S_DATA = 4'd9, S_WORD = 4'd10;
  reg  [W-1:0] r1;
  reg  e1, x1;
  reg  [8*CB-1:0] cfg;
  reg  [AW-1:0] post;
  reg  [31:0] tb, t0, t1;
  reg  on, dn, seen, frc, forced;
  reg  [AW-1:0] wp;
  reg  full;
  reg  [AW-1:0] trow, left;
  reg  v0;
  reg  [7:0] d0;
  reg  l0, mine, take;
  reg  [7:0] opc;
  reg  [LW-1:0] len;
  reg  [15:0] arg;
  reg  pinfo;
  reg  [2:0] perr;
  reg  phead, pdata, told;
  reg  [AW:0] k;
  reg  [4:0] n;
  reg  [1:0] bor;
  reg  [1:0] kind;
  reg  [2:0] bi;
  wire [W-1:0] q;
  reg  [3:0] s_state;

  always @(posedge rck) begin
    if (rrst) begin
      tb <= 0;
      r1 <= 0;
      e1 <= 0;
      x1 <= 0;
    end else begin
      tb <= tb + 1'b1;
      r1 <= row;
      e1 <= en;
      x1 <= trig;
    end
  end

  wire live = on && !dn;
  wire st = live && e1;
  wire [AW-1:0] base = full ? wp : {AW{1'b0}};
  wire [AW-1:0] ra = base + k[AW-1:0];
  trace_ram #(.W(W), .DEPTH(DEPTH), .AW(AW)) b (
    .ck(rck),
    .we(st),
    .wa(wp),
    .wd(r1),
    .rck(rck),
    .ra(ra),
    .q(q)
  );

  wire [71:0] qw = q;

  always @(posedge rck) begin
    if (rrst) t1 <= 0;
    else if (live) t1 <= tb;
  end

  wire hit = x1 && ((r1 ^ cfg[W-1:0]) & cfg[8*QB+W-1:4*CB]) == 0;
  wire [AW:0] rows = {full, full ? {AW{1'b0}} : wp};
  wire own = pinfo || perr != 0 || phead || pdata;
  wire [7:0] t1b = n[1:0] == 0 ? t1[7:0] : (n[1:0] == 1 ? t1[15:8] : (n[1:0] == 2 ? t1[23:16] : t1[31:24]));
  wire [7:0] t0b = n[1:0] == 0 ? t0[7:0] : (n[1:0] == 1 ? t0[15:8] : (n[1:0] == 2 ? t0[23:16] : t0[31:24]));
  wire [9:0] dif = {2'b0, t1b} - {2'b0, t0b} + {{8{bor[1]}}, bor};
  wire fin = n == (kind == 0 ? 5'd12 : (kind == 1 ? 5'd19 : 5'd4));
  wire eor = bi == QB-1;
  wire [15:0] k16 = k;
  wire eof = eor && (k16[MB-1:0] == (MR-1) || k + 1'b1 == rows);
  always @(posedge rck) begin
    if (rrst) begin
      wp <= 0;
      full <= 0;
      left <= 0;
      dn <= 0;
      seen <= 0;
      trow <= 0;
      forced <= 0;
      told <= 0;
      phead <= 0;
      pdata <= 0;
      k <= 0;
      s_state <= S_IDLE;
      mine <= 0;
      len <= 0;
      opc <= 0;
      arg <= 0;
      cfg <= 0;
      pinfo <= 0;
      perr <= 0;
      post <= 0;
      t0 <= 0;
      on <= 0;
      frc <= 0;
      n <= 0;
      bor <= 0;
      kind <= 0;
      bi <= 0;
    end else begin
      if (st) begin
        wp <= wp + 1'b1;
        if (wp == DEPTH-1) full <= 1;
        if (seen) begin
          left <= left - 1'b1;
          if (left == 1) dn <= 1;
        end else if (hit) begin
          seen <= 1;
          trow <= wp;
          left <= post;
          if (post == 0) dn <= 1;
        end
      end
      if (live && frc) begin
        dn <= 1;
        forced <= 1;
      end
      if (dn && !told) begin
        told <= 1;
        phead <= 1;
        pdata <= rows != 0;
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
            if (len != LM) len <= len + 1'b1;
            arg <= {d0, arg[15:8]};
            if (opc == OP_LOAD && !on) cfg <= {d0, cfg[8*CB-1:8]};
            if (l0) s_state <= S_EXEC;
          end
        S_EXEC: begin
          if (opc == OP_INFO) pinfo <= 1;
          if (opc == OP_LOAD) begin
            if (on) perr <= ERR_ARMED;
            else if (len != CB) perr <= ERR_LENGTH;
          end
          if (opc == OP_ARM) begin
            if (on) perr <= ERR_ARMED;
            else if (len != 2 || arg >= DEPTH) perr <= ERR_LENGTH;
            else begin
              post <= arg[AW-1:0];
              t0 <= tb + 1'b1;
              on <= 1;
              told <= 0;
              dn <= 0;
              seen <= 0;
              forced <= 0;
              wp <= 0;
              full <= 0;
            end
          end
          if (opc == OP_FORCE) begin
            if (on) frc <= 1;
            else perr <= ERR_EMPTY;
          end
          if (opc == OP_DISARM) begin
            on <= 0;
            told <= 0;
            dn <= 0;
            frc <= 0;
            phead <= 0;
            pdata <= 0;
          end
          if (opc == OP_SEND) begin
            if (!told) perr <= ERR_EMPTY;
            else if (len != 2) perr <= ERR_LENGTH;
            else begin
              phead <= 1;
              pdata <= arg < rows;
              k <= arg[AW:0];
            end
          end
          if (opc > OP_SEND) perr <= ERR_UNKNOWN;
          s_state <= S_IDLE;
        end
        // a frame of this unit's own: its kind, its bytes, then rows
        S_PICK: begin
          mine <= 0;
          n <= 1;
          bor <= 1;
          kind <= perr != 0 ? 2'd3 : (pinfo ? 2'd0 : (phead ? 2'd1 : 2'd2));
          s_state <= S_PUT;
        end
        S_PUT:
          if (ro_ready) begin
            n <= n + 1'b1;
            if (n[3] && n[2]) bor <= dif[9:8];
            if (fin) begin
              if (kind == 0) pinfo <= 0;
              if (kind == 1) phead <= 0;
              if (kind == 3) perr <= 0;
              bi <= 0;
              if (kind == 2) s_state <= S_DATA;
              else s_state <= S_IDLE;
            end
          end
        S_DATA:
          if (ro_ready) begin
            if (eor) begin
              bi <= 0;
              k <= k + 1'b1;
              if (k + 1'b1 == rows) pdata <= 0;
              if (eof) s_state <= S_IDLE;
              else s_state <= S_WORD;
            end else bi <= bi + 1'b1;
          end
        // the row at k, read since k was set
        S_WORD: s_state <= S_DATA;
        default: ;
      endcase
    end
  end

  // the ring's input register
  assign ri_ready = take || !v0;

  always @(posedge rck) begin
    if (rrst) begin
      v0 <= 0;
      d0 <= 0;
      l0 <= 0;
    end else if (take || !v0) begin
      v0 <= ri_valid;
      d0 <= ri_data;
      l0 <= ri_last;
    end
  end

  wire [31:0] id = ID;
  wire [15:0] w16 = W;
  wire [7:0] sbyte = {4'd0, dn, {3{on}}};
  wire t1n = n[1:0] == 0 ? t1[8] : (n[1:0] == 1 ? t1[16] : (n[1:0] == 2 ? t1[24] : 1'd0));
  wire t0n = n[1:0] == 0 ? t0[8] : (n[1:0] == 1 ? t0[16] : (n[1:0] == 2 ? t0[24] : 1'd0));
  wire [7:0] tm = n[4] ? t1b ^ {t1n, t1b[7:1]} : (n[2] ? dif[7:0] : t0b ^ {t0n, t0b[7:1]});
  wire [7:0] fbyte = {7'd0, forced};
  wire [15:0] r16 = rows;
  wire [15:0] t16 = {{(16-AW){1'b0}}, trow - base};
  wire [7:0] hd = n == 3 ? fbyte : (n == 4 ? r16[7:0] : (n == 5 ? r16[15:8] : (n == 6 ? t16[7:0] : t16[15:8])));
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
        ro_data = n == 1 ? 8'h80 : (n == 2 ? {6'd4, kind} : (kind == 0 ? (n == 0 ? 8'd0 :
          n == 1 ? 8'd0 :
          n == 2 ? 8'd0 :
          n == 3 ? TRACE_VERSION :
          n == 4 ? id[7:0] :
          n == 5 ? id[15:8] :
          n == 6 ? id[23:16] :
          n == 7 ? id[31:24] :
          n == 8 ? w16[7:0] :
          n == 9 ? w16[15:8] :
          n == 10 ? AW_8 :
          n == 11 ? 8'd0 :
          n == 12 ? sbyte :
          8'd0) : (kind == 1 ? (n[3] || n[4] ? tm : hd) : (kind == 2 ? (n[0] ? k16[7:0] : k16[15:8]) : (n[0] ? {5'b0, perr} : opc)))));
        ro_last = fin && kind != 2;
      end
      S_DATA: begin
        ro_valid = 1;
        ro_data = bi == 0 ? qw[7:0] :
          bi == 1 ? qw[15:8] :
          bi == 2 ? qw[23:16] :
          bi == 3 ? qw[31:24] :
          bi == 4 ? qw[39:32] :
          bi == 5 ? qw[47:40] :
          bi == 6 ? qw[55:48] :
          bi == 7 ? qw[63:56] :
          8'd0;
        ro_last = eof;
      end
      default: ;
    endcase
  end
endmodule
/* verilator lint_on DECLFILENAME */
/* verilator lint_on WIDTH */
/* verilator lint_on UNUSED */
