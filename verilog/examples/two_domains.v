// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// two_domains.v -- two traced clock domains joined by hand: each unit's ring output goes to the next unit's ring input.
module two_domains (
  input  wire        ca, input wire cb, input wire rck, input wire rrst,
  input  wire [35:0] xa, input wire [8:0] xb, input wire ea, input wire ta, input wire tb_,
  input  wire        cv, input wire [7:0] cd, input wire cl, output wire cr,      // bytes from the host
  output wire        rv, output wire [7:0] rd, output wire rl, input wire rr      // bytes to the host
);
  wire v, r, l; wire [7:0] d;                                                     // from unit a to unit b

  trace_domain #(.W(36), .DEPTH(1024), .ID(32'h0000000A)) a (
    .ck(ca), .row(xa), .en(ea), .trig(ta), .rck(rck), .rrst(rrst),
    .ri_valid(cv), .ri_ready(cr), .ri_data(cd), .ri_last(cl),
    .ro_valid(v), .ro_ready(r), .ro_data(d), .ro_last(l));

  trace_domain #(.W(9), .DEPTH(2048), .ID(32'h0000000B)) b (
    .ck(cb), .row(xb), .en(1'b1), .trig(tb_), .rck(rck), .rrst(rrst),
    .ri_valid(v), .ri_ready(r), .ri_data(d), .ri_last(l),
    .ro_valid(rv), .ro_ready(rr), .ro_data(rd), .ro_last(rl));
endmodule
