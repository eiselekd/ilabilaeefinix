// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// trace_ram.v -- the buffer of every trace unit: a block RAM with a write clock and a read clock.  Verilog-2001, no vendor cells.
//
//   Written on clk, read into a register on rd0_clk.  Replace this one module to use a vendor's RAM.

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off PINCONNECTEMPTY */
module trace_ram #(
  parameter W = 32,
  parameter DEPTH = 1024,
  parameter AW = 10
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

/* verilator lint_on DECLFILENAME */
/* verilator lint_on WIDTH */
/* verilator lint_on UNUSED */
/* verilator lint_on PINCONNECTEMPTY */
