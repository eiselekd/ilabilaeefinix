// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// one_domain_uart.v -- three signals of one clock, read over a UART: see doc/getting_started.md
module one_domain_uart #(parameter DIV = 868) (      // 100 MHz / 115200 baud
  input  wire clk, input wire rst, input wire uart_rx, output wire uart_tx,
  input  wire enable, input wire [31:0] counter, input wire signal0
);
  wire [1:0] v, r, l;  wire [7:0] d0, d1;            // the ring: host -> t0 -> host

  trace_domain #(.W(34), .DEPTH(1024), .ID(32'd1)) t0 (
    .ck(clk), .row({signal0, counter, enable}), .en(1'b1), .trig(1'b1),
    .rck(clk), .rrst(rst),
    .ri_valid(v[0]), .ri_ready(r[0]), .ri_data(d0), .ri_last(l[0]),
    .ro_valid(v[1]), .ro_ready(r[1]), .ro_data(d1), .ro_last(l[1]));

  trace_uart #(.DIV(DIV)) host (
    .rck(clk), .rrst(rst), .rxd(uart_rx), .txd(uart_tx),
    .cmd_valid(v[0]), .cmd_ready(r[0]), .cmd_data(d0), .cmd_last(l[0]),
    .rsp_valid(v[1]), .rsp_ready(r[1]), .rsp_data(d1), .rsp_last(l[1]));
endmodule
