// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// two_domains_uart.v -- the same with the host on a UART: head out -> a -> b -> head in.  Unit b compresses.
module two_domains_uart #(parameter DIV = 868) (
  input  wire        rck, input wire rrst, input wire rxd, output wire txd,
  input  wire        ca, input wire [35:0] xa, input wire cb, input wire [8:0] xb
);
  wire [2:0] v, r, l; wire [7:0] d0, d1, d2;

  trace_uart #(.DIV(DIV)) head (
    .rck(rck), .rrst(rrst), .rxd(rxd), .txd(txd),
    .cmd_valid(v[0]), .cmd_ready(r[0]), .cmd_data(d0), .cmd_last(l[0]),
    .rsp_valid(v[2]), .rsp_ready(r[2]), .rsp_data(d2), .rsp_last(l[2]));

  trace_domain #(.W(36), .DEPTH(1024), .ID(32'h0000000A)) a (
    .ck(ca), .row(xa), .en(1'b1), .trig(1'b1), .rck(rck), .rrst(rrst),
    .ri_valid(v[0]), .ri_ready(r[0]), .ri_data(d0), .ri_last(l[0]),
    .ro_valid(v[1]), .ro_ready(r[1]), .ro_data(d1), .ro_last(l[1]));

  trace_zdomain #(.W(9), .DEPTH(2048), .ID(32'h0000000B)) b (
    .ck(cb), .row(xb), .en(1'b1), .trig(1'b1), .rck(rck), .rrst(rrst),
    .ri_valid(v[1]), .ri_ready(r[1]), .ri_data(d1), .ri_last(l[1]),
    .ro_valid(v[2]), .ro_ready(r[2]), .ro_data(d2), .ro_last(l[2]));
endmodule
