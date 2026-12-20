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
// needs trace_frames.v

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
  localparam C = DIV/2;
  localparam Q = DIV/16;
  localparam [1:0] RXM_IDLE = 2'd0, RXM_RECV = 2'd1, RXM_BRK = 2'd2;
  localparam HM_EMPTY = 1'd0, HM_FULL = 1'd1;
  localparam TXM_IDLE = 1'd0, TXM_SHIFT = 1'd1;
  reg  s0 = 1'd1, s1 = 1'd1;
  reg  [$clog2(DIV+1)-1:0] ph;
  reg  [3:0] idx;
  reg  m0 = 1'd1, m1 = 1'd1;
  reg  [7:0] rsh;
  reg  [9:0] tsh = 10'd1023;
  reg  [$clog2(DIV+1)-1:0] tcnt;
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
          if (ph == C-Q) m0 <= s1;
          if (ph == C) m1 <= s1;
          if (ph == DIV-1) begin
            ph <= 0;
            idx <= idx + 1'b1;
          end else ph <= ph + 1'b1;
          if (ph == C+Q) begin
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

  wire deliver = rxm_state == RXM_RECV && ph == C+Q && idx != 0 && idx == 9;
  wire bad = rxm_state == RXM_RECV && ph == C+Q && idx != 0 && idx == 9 && !vote;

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
/* verilator lint_on PINCONNECTEMPTY */
