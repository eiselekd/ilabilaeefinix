// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// trace_uart.v -- the ring's two ends on a UART: 8N1, DIV clocks of rck a bit.  Verilog-2001, no vendor cells.
//
//   trace_uart #(.DIV(868)) u (              100 MHz / 115200
//     .rck, .rrst, .rxd, .txd
//     .cmd_valid .cmd_ready .cmd_data[8] .cmd_last      to the first unit's ri_*
//     .rsp_valid .rsp_ready .rsp_data[8] .rsp_last )    from the last unit's ro_*
//
//   DIV 16 .. 10416.  Frames on the line: SLIP (0xC0 around, 0xDB escapes) with a CRC-16/CCITT-FALSE, high byte first.

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off PINCONNECTEMPTY */
module trace_uart_rxtx #(
  parameter DIV = 868
) (
  input  wire clk,
  input  wire rst,
  input  wire rxd,
  output wire txd,
  output reg  [7:0] rx_data_v,
  output reg  rx_data_err,
  output wire rx_valid,
  input  wire rx_ready,
  input  wire [7:0] tx_data,
  input  wire tx_valid,
  output wire tx_ready,
  output reg  [15:0] nerr
);
  localparam HB = DIV/2;
  localparam QB = DIV/16;
  localparam CW = $clog2(DIV+1);
  localparam [1:0] RXM_IDLE = 2'd0, RXM_RECV = 2'd1, RXM_BRK = 2'd2;
  localparam HM_EMPTY = 1'd0, HM_FULL = 1'd1;
  localparam TXM_IDLE = 1'd0, TXM_SHIFT = 1'd1;
  reg  s0 = 1'd1, s1 = 1'd1;
  reg  [CW-1:0] ph;
  reg  [3:0] idx;
  reg  m0 = 1'd1, m1 = 1'd1;
  reg  [7:0] rsh;
  reg  [9:0] tsh = 10'd1023;
  reg  [CW-1:0] tcnt;
  reg  [3:0] tn;
  reg  [1:0] rxm_state;
  reg  hm_state, txm_state;

  always @(posedge clk) begin
    if (rst) begin
      s0 <= 1;
      s1 <= 1;
    end else begin
      s0 <= rxd;
      s1 <= s0;
    end
  end

  wire vote = rxm_state == RXM_RECV && ((m0 && m1) || (m0 && s1) || (m1 && s1));
  always @(posedge clk) begin
    if (rst) begin
      ph <= 0;
      idx <= 0;
      rxm_state <= RXM_IDLE;
      m0 <= 1;
      m1 <= 1;
      rsh <= 0;
    end else begin
      case (rxm_state)
        RXM_IDLE:
          if (!s1) begin
            ph <= 1;
            idx <= 0;
            rxm_state <= RXM_RECV;
          end
        RXM_RECV: begin
          if (ph == HB-QB) m0 <= s1;
          if (ph == HB) m1 <= s1;
          if (ph == DIV-1) begin
            ph <= 0;
            idx <= idx + 1'b1;
          end else ph <= ph + 1'b1;
          if (ph == HB+QB) begin
            if (idx == 0) begin
              if (vote) rxm_state <= RXM_IDLE;
            end else if (idx == 9) begin
              if (vote) rxm_state <= RXM_IDLE;
              else rxm_state <= RXM_BRK;
            end else rsh <= {vote, rsh[7:1]};
          end
        end
        RXM_BRK:
          if (s1) rxm_state <= RXM_IDLE;
        default: ;
      endcase
    end
  end

  wire deliver = rxm_state == RXM_RECV && ph == HB+QB && idx != 0 && idx == 9;
  wire bad = rxm_state == RXM_RECV && ph == HB+QB && idx != 0 && idx == 9 && !vote;

  always @(posedge clk) begin
    if (rst) begin
      rx_data_v <= 0;
      rx_data_err <= 0;
      nerr <= 0;
      hm_state <= HM_EMPTY;
    end else begin
      case (hm_state)
        HM_EMPTY:
          if (deliver) begin
            rx_data_v <= rsh;
            rx_data_err <= bad;
            if (bad) nerr <= nerr + 1'b1;
            hm_state <= HM_FULL;
          end
        HM_FULL:
          if (deliver) begin
            rx_data_v <= rsh;
            rx_data_err <= bad || !rx_ready;
            if (bad || !rx_ready) nerr <= nerr + 1'b1;
          end else if (rx_ready) hm_state <= HM_EMPTY;
        default: ;
      endcase
    end
  end

  assign rx_valid = hm_state == HM_FULL;
  assign tx_ready = txm_state == TXM_IDLE;

  always @(posedge clk) begin
    if (rst) begin
      tsh <= 1023;
      tn <= 0;
      tcnt <= 0;
      txm_state <= TXM_IDLE;
    end else begin
      case (txm_state)
        TXM_IDLE:
          if (tx_valid) begin
            tsh <= {1'd1, tx_data, 1'd0};
            tn <= 10;
            tcnt <= DIV-1;
            txm_state <= TXM_SHIFT;
          end
        TXM_SHIFT:
          if (tcnt == 0) begin
            tcnt <= DIV-1;
            tsh <= {1'd1, tsh[9:1]};
            tn <= tn - 1'b1;
            if (tn == 1) txm_state <= TXM_IDLE;
          end else tcnt <= tcnt - 1'b1;
        default: ;
      endcase
    end
  end

  assign txd = tsh[0];
endmodule

module trace_pktfifo (
  input  wire clk,
  input  wire rst,
  input  wire wr,
  input  wire [7:0] wdata,
  input  wire wlast,
  input  wire commit,
  input  wire rewind,
  output wire [7:0] dst_data,
  output wire dst_last,
  output reg  dst_valid,
  input  wire dst_ready,
  output wire full,
  output reg  tight
);
  reg  [10:0] wps;
  reg  [10:0] wpc;
  reg  [10:0] rp;
  reg  [9:0] mem_rd0_addr;
  reg  [8:0] mem_rd0_data;
  (* ram_style = "block" *) reg [8:0] mem [0:1023];

  always @(posedge clk) mem_rd0_data <= mem[mem_rd0_addr];

  wire [10:0] nxt = wps == 1023 ? 11'd0 : wps + 1'b1;
  assign full = nxt == rp;
  wire [10:0] used = wps >= rp ? wps - rp : wps + 11'd1024 - rp;

  wire [10:0] rnx = rp == 1023 ? 11'd0 : rp + 1'b1;
  wire adv = dst_valid && dst_ready;
  wire [10:0] nrp = adv ? rnx : rp;
  always @(posedge clk) begin
    if (rst) begin
      tight <= 0;
      dst_valid <= 0;
    end else begin
      tight <= used >= 1020;
      dst_valid <= nrp != wpc;
    end
  end

  wire take = wr && !full;
  wire [8:0] word = {wlast, wdata};

  always @(posedge clk) if (take) mem[wps[9:0]] <= word;

  always @(posedge clk) begin
    if (rst) begin
      wps <= 0;
      wpc <= 0;
    end else if (rewind) wps <= wpc;
    else if (commit) begin
      if (take) begin
        wps <= nxt;
        wpc <= nxt;
      end else wpc <= wps;
    end else if (take) wps <= nxt;
  end

  always @* begin
    mem_rd0_addr = 0;
    if (adv) mem_rd0_addr = rnx;
    else mem_rd0_addr = rp;
  end

  assign dst_data = mem_rd0_data[7:0];
  assign dst_last = mem_rd0_data[8];

  always @(posedge clk) begin
    if (rst) rp <= 0;
    else if (adv) rp <= rnx;
  end
endmodule

module trace_fifo (
  input  wire clk,
  input  wire rst,
  input  wire [7:0] src_data,
  input  wire src_valid,
  output wire src_ready,
  output wire [7:0] dst_data,
  output wire dst_valid,
  input  wire dst_ready,
  output reg  [4:0] cnt
);
  reg  [4:0] wp;
  reg  [4:0] rp;
  (* ram_style = "distributed" *) reg [7:0] mem [0:15];
  assign src_ready = cnt != 16;
  assign dst_valid = cnt != 0;
  assign dst_data = mem[rp[3:0]];
  wire inF = src_valid && src_ready;

  always @(posedge clk) if (src_valid && src_ready) mem[wp[3:0]] <= src_data;

  always @(posedge clk) begin
    if (rst) wp <= 0;
    else if (src_valid && src_ready) begin
      if (wp == 15) wp <= 0;
      else wp <= wp + 1'b1;
    end
  end

  wire outF = dst_valid && dst_ready;

  always @(posedge clk) begin
    if (rst) rp <= 0;
    else if (dst_valid && dst_ready) begin
      if (rp == 15) rp <= 0;
      else rp <= rp + 1'b1;
    end
  end

  always @(posedge clk) begin
    if (rst) cnt <= 0;
    else begin
      if (inF && !outF) cnt <= cnt + 1'b1;
      if (outF && !inF) cnt <= cnt - 1'b1;
    end
  end
endmodule

module trace_slip_rx (
  input  wire clk,
  input  wire rst,
  input  wire [7:0] i_data_v,
  input  wire i_data_err,
  input  wire i_valid,
  output wire i_ready,
  output wire [7:0] f_data,
  output wire f_last,
  output wire f_valid,
  input  wire f_ready,
  output wire [7:0] con_data,
  output wire con_valid,
  input  wire con_ready,
  output reg  [15:0] drops
);
  reg  inf, esc, bad, lost;
  reg  [11:0] n;
  reg  [15:0] crc = 16'd65535;
  reg  [7:0] d1, d2, d3;
  wire full, q_tight, cf_src_ready;
  assign i_ready = 1;

  wire isend = i_data_v == 8'hc0;
  wire dv = i_valid && inf && !isend && !(i_data_v == 8'hdb && !esc);
  wire fin = i_valid && inf && isend && n != 0;
  wire w = (dv && n >= 3) || (fin && n >= 4);
  wire ok = n >= 4 && crc == 0 && !bad && !lost && !i_data_err;
  trace_pktfifo q (
    .clk(clk),
    .rst(rst),
    .wr(w),
    .wdata(d3),
    .wlast(fin),
    .commit(fin && ok),
    .rewind(fin && !ok),
    .dst_data(f_data),
    .dst_last(f_last),
    .dst_valid(f_valid),
    .dst_ready(f_ready),
    .full(full),
    .tight(q_tight)
  );

  wire cs_valid = i_valid && !inf && !isend && !i_data_err;
  trace_fifo cf (
    .clk(clk),
    .rst(rst),
    .src_data(i_data_v),
    .src_valid(cs_valid),
    .src_ready(cf_src_ready),
    .dst_data(con_data),
    .dst_valid(con_valid),
    .dst_ready(con_ready),
    .cnt()
  );

  wire [7:0] x = esc && i_data_v == 8'hdc ? 8'hc0 : (esc && i_data_v == 8'hdd ? 8'hdb : i_data_v);
  wire [15:0] s = crc ^ {x, 8'd0};
  wire [15:0] s_1 = s[15] ? (s << 1) ^ 16'h1021 : s << 1;
  wire [15:0] s_2 = s_1[15] ? (s_1 << 1) ^ 16'h1021 : s_1 << 1;
  wire [15:0] s_3 = s_2[15] ? (s_2 << 1) ^ 16'h1021 : s_2 << 1;
  wire [15:0] s_4 = s_3[15] ? (s_3 << 1) ^ 16'h1021 : s_3 << 1;
  wire [15:0] s_5 = s_4[15] ? (s_4 << 1) ^ 16'h1021 : s_4 << 1;
  wire [15:0] s_6 = s_5[15] ? (s_5 << 1) ^ 16'h1021 : s_5 << 1;
  wire [15:0] s_7 = s_6[15] ? (s_6 << 1) ^ 16'h1021 : s_6 << 1;
  always @(posedge clk) begin
    if (rst) begin
      inf <= 0;
      n <= 0;
      crc <= 65535;
      bad <= 0;
      lost <= 0;
      esc <= 0;
      drops <= 0;
      d1 <= 0;
      d2 <= 0;
      d3 <= 0;
    end else if (i_valid) begin
      if (!inf) begin
        if (isend) begin
          inf <= 1;
          n <= 0;
          crc <= 16'hffff;
          bad <= 0;
          lost <= 0;
          esc <= 0;
        end
      end else if (isend) begin
        if (n != 0) begin
          inf <= 0;
          if (!ok) drops <= drops + 1'b1;
        end
      end else begin
        esc <= i_data_v == 8'hdb && !esc;
        if (i_data_err) bad <= 1;
        if (dv) begin
          crc <= s_7[15] ? (s_7 << 1) ^ 16'h1021 : s_7 << 1;
          n <= n + 1'b1;
          d1 <= x;
          d2 <= d1;
          d3 <= d2;
          if (w && full) lost <= 1;
        end
      end
    end
  end
endmodule

module trace_slip_tx (
  input  wire clk,
  input  wire rst,
  input  wire [7:0] f_data,
  input  wire f_last,
  input  wire f_valid,
  output wire f_ready,
  input  wire [7:0] con_data,
  input  wire con_valid,
  output wire con_ready,
  output reg  [7:0] o_data,
  output reg  o_valid,
  input  wire o_ready
);
  localparam [2:0] T_IDLE = 3'd0, T_TAKE = 3'd1, T_PUT = 3'd2, T_CODE = 3'd3, T_NEXT = 3'd4, T_ENDF = 3'd5;
  reg  [15:0] crc = 16'd65535;
  reg  [7:0] pb;
  reg  lastb;
  reg  [1:0] ph;
  reg  [2:0] t_state;

  wire spec = pb == 8'hc0 || pb == 8'hdb;
  always @* begin
    o_valid = 0;
    o_data = 0;
    case (t_state)
      T_IDLE:
        if (f_valid) begin
          o_valid = 1;
          o_data = 8'hc0;
        end else begin
          o_valid = con_valid;
          o_data = con_data;
        end
      T_PUT: begin
        o_valid = 1;
        o_data = spec ? 8'hdb : pb;
      end
      T_CODE: begin
        o_valid = 1;
        o_data = pb == 8'hc0 ? 8'hdc : 8'hdd;
      end
      T_ENDF: begin
        o_valid = 1;
        o_data = 8'hc0;
      end
      default: ;
    endcase
  end

  wire [15:0] s = crc ^ {f_data, 8'd0};
  wire [15:0] s_1 = s[15] ? (s << 1) ^ 16'h1021 : s << 1;
  wire [15:0] s_2 = s_1[15] ? (s_1 << 1) ^ 16'h1021 : s_1 << 1;
  wire [15:0] s_3 = s_2[15] ? (s_2 << 1) ^ 16'h1021 : s_2 << 1;
  wire [15:0] s_4 = s_3[15] ? (s_3 << 1) ^ 16'h1021 : s_3 << 1;
  wire [15:0] s_5 = s_4[15] ? (s_4 << 1) ^ 16'h1021 : s_4 << 1;
  wire [15:0] s_6 = s_5[15] ? (s_5 << 1) ^ 16'h1021 : s_5 << 1;
  wire [15:0] s_7 = s_6[15] ? (s_6 << 1) ^ 16'h1021 : s_6 << 1;
  always @(posedge clk) begin
    if (rst) begin
      crc <= 65535;
      ph <= 0;
      t_state <= T_IDLE;
      pb <= 0;
      lastb <= 0;
    end else begin
      case (t_state)
        T_IDLE:
          if (f_valid && o_ready) begin
            crc <= 16'hffff;
            ph <= 0;
            t_state <= T_TAKE;
          end
        T_TAKE:
          if (ph == 0) begin
            if (f_valid) begin
              pb <= f_data;
              lastb <= f_last;
              crc <= s_7[15] ? (s_7 << 1) ^ 16'h1021 : s_7 << 1;
              t_state <= T_PUT;
            end
          end else begin
            pb <= ph == 1 ? crc[15:8] : crc[7:0];
            t_state <= T_PUT;
          end
        T_PUT:
          if (o_ready) begin
            if (spec) t_state <= T_CODE;
            else t_state <= T_NEXT;
          end
        T_CODE:
          if (o_ready) t_state <= T_NEXT;
        T_NEXT:
          if (ph == 2) t_state <= T_ENDF;
          else if (ph == 1) begin
            ph <= 2;
            t_state <= T_TAKE;
          end else begin
            if (lastb) ph <= 1;
            t_state <= T_TAKE;
          end
        T_ENDF:
          if (o_ready) t_state <= T_IDLE;
        default: ;
      endcase
    end
  end

  assign con_ready = t_state == T_IDLE && !f_valid && o_ready;
  assign f_ready = t_state == T_TAKE && ph == 0;
endmodule

module trace_uart #(
  parameter DIV = 868
) (
  input  wire rck,
  input  wire rrst,
  input  wire rxd,
  output wire txd,
  output wire [7:0] cmd_data,
  output wire cmd_last,
  output wire cmd_valid,
  input  wire cmd_ready,
  input  wire [7:0] rsp_data,
  input  wire rsp_last,
  input  wire rsp_valid,
  output wire rsp_ready
);
  wire [7:0] rx_data_v;
  wire rx_data_err, rx_valid, rx_ready;
  wire [7:0] tx_data;
  wire tx_valid, tx_ready;
  wire [7:0] i_con_data;
  wire i_con_valid, o_con_ready;
  wire ci_ready = 1;
  wire co_valid = 0;
  wire [7:0] co_data = 0;

  trace_uart_rxtx #(.DIV(DIV)) u (
    .clk(rck),
    .rst(rrst),
    .rxd(rxd),
    .txd(txd),
    .rx_data_v(rx_data_v),
    .rx_data_err(rx_data_err),
    .rx_valid(rx_valid),
    .rx_ready(rx_ready),
    .tx_data(tx_data),
    .tx_valid(tx_valid),
    .tx_ready(tx_ready),
    .nerr()
  );

  trace_slip_rx i (
    .clk(rck),
    .rst(rrst),
    .i_data_v(rx_data_v),
    .i_data_err(rx_data_err),
    .i_valid(rx_valid),
    .i_ready(rx_ready),
    .f_data(cmd_data),
    .f_last(cmd_last),
    .f_valid(cmd_valid),
    .f_ready(cmd_ready),
    .con_data(i_con_data),
    .con_valid(i_con_valid),
    .con_ready(ci_ready),
    .drops()
  );

  trace_slip_tx o (
    .clk(rck),
    .rst(rrst),
    .f_data(rsp_data),
    .f_last(rsp_last),
    .f_valid(rsp_valid),
    .f_ready(rsp_ready),
    .con_data(co_data),
    .con_valid(co_valid),
    .con_ready(o_con_ready),
    .o_data(tx_data),
    .o_valid(tx_valid),
    .o_ready(tx_ready)
  );
endmodule
/* verilator lint_on DECLFILENAME */
/* verilator lint_on WIDTH */
/* verilator lint_on UNUSED */
