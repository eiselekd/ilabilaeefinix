// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// trace_nano.v -- the loadable trigger, a small FPGA: four comparators over the whole row, a counter of 16 bits, 12 lookup
// tables of 4 inputs and 4 registers.  Verilog-2001, no vendor cells.
//
//   Part of trace_domain with TRIGGER 1 and of trace_zdomain.  host/trigger.py makes its bits from a trigger in Verilog;
//   doc/trigger.md explains it.

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off PINCONNECTEMPTY */
// one LUT4 with its pins' muxes: c = table, then four choices of S bits among 2^S sources
module trace_lut #(
  parameter S = 4
) (
  input  wire [16+4*S-1:0] c,
  input  wire [(1 << S)-1:0] src,
  output wire f
);
  wire [3:0] pin;
  genvar g;
  wire [15:0] tab = c[15:0];

  generate for (g = 0; g < 4; g = g + 1) begin : pin_bits
    assign pin[g] = src[c[S*g+16 +: S]];
  end endgenerate

  assign f = tab[pin];
endmodule

module trace_fabric (
  input  wire ck,
  input  wire on,
  input  wire step,
  input  wire [419:0] cfg,
  input  wire [3:0] m,
  input  wire x,
  input  wire z,
  output wire [3:0] o
);
  reg  [3:0] q;
  wire [7:0] f0;
  wire [3:0] f1;
  reg  [31:0] s2r;
  genvar g;
  wire [15:0] s0 = {5'd0, q, z, x, m, 1'd0};
  wire [31:0] s1 = {13'd0, f0, q, z, x, m, 1'd0};
  wire [31:0] s2 = {8'd0, 1'd1, f1, f0, q, z, x, m, 1'd0};
  wire [31:0] s3 = {12'd0, 1'd1, f0, q, z, x, m, 1'd0};

  generate for (g = 0; g < 8; g = g + 1) begin : as
    trace_lut #(.S(4)) u (
      .c(cfg[32*g +: 32]),
      .src(s0),
      .f(f0[g])
    );
  end endgenerate

  generate for (g = 0; g < 4; g = g + 1) begin : bs
    trace_lut #(.S(5)) u (
      .c(cfg[36*g+256 +: 36]),
      .src(s1),
      .f(f1[g])
    );
  end endgenerate

  assign o[0] = s2r[cfg[404:400]];
  assign o[1] = s2r[cfg[409:405]];
  assign o[2] = s3[cfg[414:410]];
  assign o[3] = s3[cfg[419:415]];

  always @(posedge ck) begin
    // trig and store: a clock behind ld and dec
    s2r <= s2;
  end

  always @(posedge ck) begin
    if (!on) q <= 0;
    else if (step) q <= f1;
  end
endmodule

// as trace_sample, the row two clocks later
module trace_nano #(
  parameter W = 32,
  parameter RB = 4
) (
  input  wire ck,
  input  wire [W-1:0] x,
  input  wire en,
  input  wire trig,
  input  wire arm,
  input  wire frc,
  input  wire [31:0] tgray,
  input  wire [8*(8*RB+55)-1:0] cfg,
  output reg  on,
  output reg  frcd,
  output reg  [31:0] tg,
  output reg  [W-1:0] row,
  output reg  v,
  output reg  hit
);
  reg  [W-1:0] r1, r2, r3;
  reg  e3, e1, e2, x1, x2;
  reg  [3:0] m;
  reg  on3;
  reg  [15:0] cnt;
  reg  z;
  wire [3:0] y;
  reg  arm_c_sync0, arm_c, frc_c_sync0;
  reg  [31:0] tg_c_sync0;
  wire [15:0] load = cfg[8*(8*RB+55)-425:64*RB];
  wire [419:0] fc = cfg[8*(8*RB+55)-5:8*(8*RB+55)-424];

  integer i;
  always @(posedge ck) begin
    arm_c_sync0 <= arm;
    arm_c <= arm_c_sync0;
    frc_c_sync0 <= frc;
    frcd <= frc_c_sync0;
    tg_c_sync0 <= tgray;
    tg <= tg_c_sync0;
    r1 <= x;
    r2 <= r1;
    r3 <= r2;
    row <= r3;
    e1 <= en;
    e2 <= e1;
    x1 <= trig;
    x2 <= x1;
    for (i = 0; i < 4; i = i + 1) m[i] <= ((r1 ^ cfg[(16*RB)*i +: W]) & cfg[(16*RB)*i+(8*RB) +: W]) == 0;
    on3 <= arm_c;
    on <= arm_c && on3;
    e3 <= arm_c && e2;
    // the trigger's row is always kept
    v <= arm_c && e3 && (y[0] || y[1]);
    hit <= arm_c && e3 && y[0];
  end

  // y: trig, store, ld, dec
  trace_fabric f (
    .ck(ck),
    .on(arm_c),
    .step(e2),
    .cfg(fc),
    .m(m),
    .x(x2),
    .z(z),
    .o(y)
  );

  always @(posedge ck) begin
    if (!arm_c || (e2 && y[2])) begin
      cnt <= load;
      z <= load == 0;
    end else if (e2 && y[3] && !z) begin
      cnt <= cnt - 1'b1;
      z <= cnt == 1;
    end
  end
endmodule

/* verilator lint_on DECLFILENAME */
/* verilator lint_on WIDTH */
/* verilator lint_on UNUSED */
/* verilator lint_on PINCONNECTEMPTY */
