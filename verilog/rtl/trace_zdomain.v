// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// trace_zdomain.v -- trace_domain with compression: the same ports, ring and host.  Verilog-2001, no vendor cells.
//
//   trace_zdomain #(.W(36), .DEPTH(1024), .ID(32'h1)) u ( ... as trace_domain ... )
//
// The buffer holds, for each row, which bytes have changed and those bytes; equal rows, rows that repeat an earlier
// stretch of the last 512, and clocks without a row are counted.  It takes a row every clock, whatever is in it: what
// does not compress costs depth, never rows.  Rows are padded to 4, 8, 16 or 32 bytes (W at most 256); a word of the
// buffer is 11 bytes wider than that (12 for 32).  DEPTH words, a power of two, 512 .. 16384.  Beside it stand the 512 rows of
// history and a table of 512 x 16.  The trigger is loaded: see host/trigger.py.  Clock constraints as for trace_domain.

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off PINCONNECTEMPTY */
// one LUT4 with its pins' muxes: c = table, then four choices of S bits among 2^S sources
module trace_luta (
  input  wire [31:0] c,
  input  wire [15:0] src,
  output wire f
);
  wire [3:0] pin;
  genvar g;
  wire [15:0] tab = c[15:0];

  generate for (g = 0; g < 4; g = g + 1) begin : pin_bits
    assign pin[g] = src[c[4*g+16 +: 4]];
  end endgenerate

  assign f = tab[pin];
endmodule

// one LUT4 with its pins' muxes: c = table, then four choices of S bits among 2^S sources
module trace_lutb (
  input  wire [35:0] c,
  input  wire [31:0] src,
  output wire f
);
  wire [3:0] pin;
  genvar g;
  wire [15:0] tab = c[15:0];

  generate for (g = 0; g < 4; g = g + 1) begin : pin_bits
    assign pin[g] = src[c[5*g+16 +: 5]];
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
    trace_luta u (
      .c(cfg[32*g +: 32]),
      .src(s0),
      .f(f0[g])
    );
  end endgenerate

  generate for (g = 0; g < 4; g = g + 1) begin : bs
    trace_lutb u (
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
  parameter RB = 4
) (
  input  wire ck,
  input  wire [8*RB-1:0] x,
  input  wire en,
  input  wire trig,
  input  wire arm,
  input  wire frc,
  input  wire [31:0] tgray,
  input  wire [8*(8*RB + 55)-1:0] cfg,
  output reg  on,
  output reg  frcd,
  output reg  [31:0] tg,
  output reg  [8*RB-1:0] row,
  output reg  v,
  output reg  hit
);
  localparam CB = 8*RB + 55;   // bytes of the trigger's settings
  reg  [8*RB-1:0] r1, r2, r3;
  reg  e3, e1, e2, x1, x2;
  reg  [3:0] m;
  reg  on3;
  reg  [15:0] cnt;
  reg  z;
  wire [3:0] y;
  reg  arm_c_sync0, arm_c, frc_c_sync0;
  reg  [31:0] tg_c_sync0;
  wire [15:0] load = cfg[8*CB-425:8*CB-440];
  wire [419:0] fc = cfg[8*CB-5:8*CB-424];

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
    for (i = 0; i < 4; i = i + 1) m[i] <= ((r1 ^ cfg[16*RB*i +: 8*RB]) & cfg[16*RB*i+8*RB +: 8*RB]) == 0;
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

// THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
// them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
module trace_squeeze_b4 (
  input  wire ck,
  input  wire [127:0] b,
  input  wire [15:0] v,
  input  wire [1:0] t,
  output reg  [127:0] o,
  output reg  [4:0] n,
  output reg  [1:0] ot
);
  reg  [15:0] x;
  reg  [1:0] c;
  reg  [15:0] x_1;
  reg  [1:0] c_1;
  reg  [15:0] x_2;
  reg  [1:0] c_2;
  reg  [15:0] x_3;
  reg  [1:0] c_3;
  reg  [15:0] x_4;
  reg  [1:0] c_4;
  reg  [15:0] x_5;
  reg  [1:0] c_5;
  reg  [15:0] x_6;
  reg  [1:0] c_6;
  reg  [15:0] x_7;
  reg  [1:0] c_7;
  reg  [1:0] st;
  reg  [31:0] x_8;
  reg  [2:0] c_8;
  reg  [31:0] x_9;
  reg  [2:0] c_9;
  reg  [31:0] x_10;
  reg  [2:0] c_10;
  reg  [31:0] x_11;
  reg  [2:0] c_11;
  reg  [1:0] st_1;
  reg  [63:0] x_12;
  reg  [3:0] c_12;
  reg  [63:0] x_13;
  reg  [3:0] c_13;
  reg  [1:0] st_2;

  wire [31:0] r = c[0] ? {8'd0, x_1, 8'd0} : {16'd0, x_1};
  wire [31:0] r_1 = c_2[0] ? {8'd0, x_3, 8'd0} : {16'd0, x_3};
  wire [31:0] r_2 = c_4[0] ? {8'd0, x_5, 8'd0} : {16'd0, x_5};
  wire [31:0] r_3 = c_6[0] ? {8'd0, x_7, 8'd0} : {16'd0, x_7};
  wire [63:0] r_4 = c_8[0] ? {24'd0, x_9, 8'd0} : {32'd0, x_9};
  wire [63:0] r_5 = c_8[1] ? {r_4[47:0], 16'd0} : r_4;
  wire [63:0] r_6 = c_10[0] ? {24'd0, x_11, 8'd0} : {32'd0, x_11};
  wire [63:0] r_7 = c_10[1] ? {r_6[47:0], 16'd0} : r_6;
  wire [127:0] r_8 = c_12[0] ? {56'd0, x_13, 8'd0} : {64'd0, x_13};
  wire [127:0] r_9 = c_12[1] ? {r_8[111:0], 16'd0} : r_8;
  wire [127:0] r_10 = c_12[2] ? {r_9[95:0], 32'd0} : r_9;
  always @(posedge ck) begin
    x <= {8'd0, b[7:0]} | (v[0] ? {b[15:8], 8'd0} : {8'd0, b[15:8]});
    c <= {1'b0, v[0]} + {1'b0, v[1]};
    x_1 <= {8'd0, b[23:16]} | (v[2] ? {b[31:24], 8'd0} : {8'd0, b[31:24]});
    c_1 <= {1'b0, v[2]} + {1'b0, v[3]};
    x_2 <= {8'd0, b[39:32]} | (v[4] ? {b[47:40], 8'd0} : {8'd0, b[47:40]});
    c_2 <= {1'b0, v[4]} + {1'b0, v[5]};
    x_3 <= {8'd0, b[55:48]} | (v[6] ? {b[63:56], 8'd0} : {8'd0, b[63:56]});
    c_3 <= {1'b0, v[6]} + {1'b0, v[7]};
    x_4 <= {8'd0, b[71:64]} | (v[8] ? {b[79:72], 8'd0} : {8'd0, b[79:72]});
    c_4 <= {1'b0, v[8]} + {1'b0, v[9]};
    x_5 <= {8'd0, b[87:80]} | (v[10] ? {b[95:88], 8'd0} : {8'd0, b[95:88]});
    c_5 <= {1'b0, v[10]} + {1'b0, v[11]};
    x_6 <= {8'd0, b[103:96]} | (v[12] ? {b[111:104], 8'd0} : {8'd0, b[111:104]});
    c_6 <= {1'b0, v[12]} + {1'b0, v[13]};
    x_7 <= {8'd0, b[119:112]} | (v[14] ? {b[127:120], 8'd0} : {8'd0, b[127:120]});
    c_7 <= {1'b0, v[14]} + {1'b0, v[15]};
    st <= t;
    x_8 <= {16'd0, x} | (c[1] ? {r[15:0], 16'd0} : r);
    c_8 <= {1'b0, c} + {1'b0, c_1};
    x_9 <= {16'd0, x_2} | (c_2[1] ? {r_1[15:0], 16'd0} : r_1);
    c_9 <= {1'b0, c_2} + {1'b0, c_3};
    x_10 <= {16'd0, x_4} | (c_4[1] ? {r_2[15:0], 16'd0} : r_2);
    c_10 <= {1'b0, c_4} + {1'b0, c_5};
    x_11 <= {16'd0, x_6} | (c_6[1] ? {r_3[15:0], 16'd0} : r_3);
    c_11 <= {1'b0, c_6} + {1'b0, c_7};
    st_1 <= st;
    x_12 <= {32'd0, x_8} | (c_8[2] ? {r_5[31:0], 32'd0} : r_5);
    c_12 <= {1'b0, c_8} + {1'b0, c_9};
    x_13 <= {32'd0, x_10} | (c_10[2] ? {r_7[31:0], 32'd0} : r_7);
    c_13 <= {1'b0, c_10} + {1'b0, c_11};
    st_2 <= st_1;
    o <= {64'd0, x_12} | (c_12[3] ? {r_10[63:0], 64'd0} : r_10);
    n <= {1'b0, c_12} + {1'b0, c_13};
    ot <= st_2;
  end
endmodule

// THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
// them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
module trace_squeeze_b8 (
  input  wire ck,
  input  wire [167:0] b,
  input  wire [20:0] v,
  input  wire [1:0] t,
  output reg  [167:0] o,
  output reg  [4:0] n,
  output reg  [1:0] ot
);
  reg  [15:0] x;
  reg  [1:0] c;
  reg  [15:0] x_1;
  reg  [1:0] c_1;
  reg  [15:0] x_2;
  reg  [1:0] c_2;
  reg  [15:0] x_3;
  reg  [1:0] c_3;
  reg  [15:0] x_4;
  reg  [1:0] c_4;
  reg  [15:0] x_5;
  reg  [1:0] c_5;
  reg  [15:0] x_6;
  reg  [1:0] c_6;
  reg  [15:0] x_7;
  reg  [1:0] c_7;
  reg  [15:0] x_8;
  reg  [1:0] c_8;
  reg  [15:0] x_9;
  reg  [1:0] c_9;
  reg  [7:0] y;
  reg  c1;
  reg  [1:0] st;
  reg  [31:0] x_10;
  reg  [2:0] c_10;
  reg  [31:0] x_11;
  reg  [2:0] c_11;
  reg  [31:0] x_12;
  reg  [2:0] c_12;
  reg  [31:0] x_13;
  reg  [2:0] c_13;
  reg  [31:0] x_14;
  reg  [2:0] c_14;
  reg  [7:0] y_1;
  reg  c1_1;
  reg  [1:0] st_1;
  reg  [63:0] x_15;
  reg  [3:0] c_15;
  reg  [63:0] x_16;
  reg  [3:0] c_16;
  reg  [39:0] x_17;
  reg  [2:0] c_17;
  reg  [1:0] st_2;
  reg  [127:0] x_18;
  reg  [4:0] c_18;
  reg  [39:0] y_2;
  reg  [2:0] c1_2;
  reg  [1:0] st_3;

  wire [31:0] r = c[0] ? {8'd0, x_1, 8'd0} : {16'd0, x_1};
  wire [31:0] r_1 = c_2[0] ? {8'd0, x_3, 8'd0} : {16'd0, x_3};
  wire [31:0] r_2 = c_4[0] ? {8'd0, x_5, 8'd0} : {16'd0, x_5};
  wire [31:0] r_3 = c_6[0] ? {8'd0, x_7, 8'd0} : {16'd0, x_7};
  wire [31:0] r_4 = c_8[0] ? {8'd0, x_9, 8'd0} : {16'd0, x_9};
  wire [63:0] r_5 = c_10[0] ? {24'd0, x_11, 8'd0} : {32'd0, x_11};
  wire [63:0] r_6 = c_10[1] ? {r_5[47:0], 16'd0} : r_5;
  wire [63:0] r_7 = c_12[0] ? {24'd0, x_13, 8'd0} : {32'd0, x_13};
  wire [63:0] r_8 = c_12[1] ? {r_7[47:0], 16'd0} : r_7;
  wire [39:0] r_9 = c_14[0] ? {24'd0, y_1, 8'd0} : {32'd0, y_1};
  wire [39:0] r_10 = c_14[1] ? {r_9[23:0], 16'd0} : r_9;
  wire [127:0] r_11 = c_15[0] ? {56'd0, x_16, 8'd0} : {64'd0, x_16};
  wire [127:0] r_12 = c_15[1] ? {r_11[111:0], 16'd0} : r_11;
  wire [127:0] r_13 = c_15[2] ? {r_12[95:0], 32'd0} : r_12;
  wire [167:0] r_14 = c_18[0] ? {120'd0, y_2, 8'd0} : {128'd0, y_2};
  wire [167:0] r_15 = c_18[1] ? {r_14[151:0], 16'd0} : r_14;
  wire [167:0] r_16 = c_18[2] ? {r_15[135:0], 32'd0} : r_15;
  wire [167:0] r_17 = c_18[3] ? {r_16[103:0], 64'd0} : r_16;
  always @(posedge ck) begin
    x <= {8'd0, b[7:0]} | (v[0] ? {b[15:8], 8'd0} : {8'd0, b[15:8]});
    c <= {1'b0, v[0]} + {1'b0, v[1]};
    x_1 <= {8'd0, b[23:16]} | (v[2] ? {b[31:24], 8'd0} : {8'd0, b[31:24]});
    c_1 <= {1'b0, v[2]} + {1'b0, v[3]};
    x_2 <= {8'd0, b[39:32]} | (v[4] ? {b[47:40], 8'd0} : {8'd0, b[47:40]});
    c_2 <= {1'b0, v[4]} + {1'b0, v[5]};
    x_3 <= {8'd0, b[55:48]} | (v[6] ? {b[63:56], 8'd0} : {8'd0, b[63:56]});
    c_3 <= {1'b0, v[6]} + {1'b0, v[7]};
    x_4 <= {8'd0, b[71:64]} | (v[8] ? {b[79:72], 8'd0} : {8'd0, b[79:72]});
    c_4 <= {1'b0, v[8]} + {1'b0, v[9]};
    x_5 <= {8'd0, b[87:80]} | (v[10] ? {b[95:88], 8'd0} : {8'd0, b[95:88]});
    c_5 <= {1'b0, v[10]} + {1'b0, v[11]};
    x_6 <= {8'd0, b[103:96]} | (v[12] ? {b[111:104], 8'd0} : {8'd0, b[111:104]});
    c_6 <= {1'b0, v[12]} + {1'b0, v[13]};
    x_7 <= {8'd0, b[119:112]} | (v[14] ? {b[127:120], 8'd0} : {8'd0, b[127:120]});
    c_7 <= {1'b0, v[14]} + {1'b0, v[15]};
    x_8 <= {8'd0, b[135:128]} | (v[16] ? {b[143:136], 8'd0} : {8'd0, b[143:136]});
    c_8 <= {1'b0, v[16]} + {1'b0, v[17]};
    x_9 <= {8'd0, b[151:144]} | (v[18] ? {b[159:152], 8'd0} : {8'd0, b[159:152]});
    c_9 <= {1'b0, v[18]} + {1'b0, v[19]};
    y <= b[167:160];
    c1 <= v[20];
    st <= t;
    x_10 <= {16'd0, x} | (c[1] ? {r[15:0], 16'd0} : r);
    c_10 <= {1'b0, c} + {1'b0, c_1};
    x_11 <= {16'd0, x_2} | (c_2[1] ? {r_1[15:0], 16'd0} : r_1);
    c_11 <= {1'b0, c_2} + {1'b0, c_3};
    x_12 <= {16'd0, x_4} | (c_4[1] ? {r_2[15:0], 16'd0} : r_2);
    c_12 <= {1'b0, c_4} + {1'b0, c_5};
    x_13 <= {16'd0, x_6} | (c_6[1] ? {r_3[15:0], 16'd0} : r_3);
    c_13 <= {1'b0, c_6} + {1'b0, c_7};
    x_14 <= {16'd0, x_8} | (c_8[1] ? {r_4[15:0], 16'd0} : r_4);
    c_14 <= {1'b0, c_8} + {1'b0, c_9};
    y_1 <= y;
    c1_1 <= c1;
    st_1 <= st;
    x_15 <= {32'd0, x_10} | (c_10[2] ? {r_6[31:0], 32'd0} : r_6);
    c_15 <= {1'b0, c_10} + {1'b0, c_11};
    x_16 <= {32'd0, x_12} | (c_12[2] ? {r_8[31:0], 32'd0} : r_8);
    c_16 <= {1'b0, c_12} + {1'b0, c_13};
    x_17 <= {8'd0, x_14} | (c_14[2] ? {r_10[7:0], 32'd0} : r_10);
    c_17 <= c_14 + {2'b0, c1_1};
    st_2 <= st_1;
    x_18 <= {64'd0, x_15} | (c_15[3] ? {r_13[63:0], 64'd0} : r_13);
    c_18 <= {1'b0, c_15} + {1'b0, c_16};
    y_2 <= x_17;
    c1_2 <= c_17;
    st_3 <= st_2;
    o <= {40'd0, x_18} | (c_18[4] ? {r_17[39:0], 128'd0} : r_17);
    n <= c_18 + {2'b0, c1_2};
    ot <= st_3;
  end
endmodule

// THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
// them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
module trace_squeeze_b16 (
  input  wire ck,
  input  wire [239:0] b,
  input  wire [29:0] v,
  input  wire [1:0] t,
  output reg  [239:0] o,
  output reg  [4:0] n,
  output reg  [1:0] ot
);
  reg  [15:0] x;
  reg  [1:0] c;
  reg  [15:0] x_1;
  reg  [1:0] c_1;
  reg  [15:0] x_2;
  reg  [1:0] c_2;
  reg  [15:0] x_3;
  reg  [1:0] c_3;
  reg  [15:0] x_4;
  reg  [1:0] c_4;
  reg  [15:0] x_5;
  reg  [1:0] c_5;
  reg  [15:0] x_6;
  reg  [1:0] c_6;
  reg  [15:0] x_7;
  reg  [1:0] c_7;
  reg  [15:0] x_8;
  reg  [1:0] c_8;
  reg  [15:0] x_9;
  reg  [1:0] c_9;
  reg  [15:0] x_10;
  reg  [1:0] c_10;
  reg  [15:0] x_11;
  reg  [1:0] c_11;
  reg  [15:0] x_12;
  reg  [1:0] c_12;
  reg  [15:0] x_13;
  reg  [1:0] c_13;
  reg  [15:0] x_14;
  reg  [1:0] c_14;
  reg  [1:0] st;
  reg  [31:0] x_15;
  reg  [2:0] c_15;
  reg  [31:0] x_16;
  reg  [2:0] c_16;
  reg  [31:0] x_17;
  reg  [2:0] c_17;
  reg  [31:0] x_18;
  reg  [2:0] c_18;
  reg  [31:0] x_19;
  reg  [2:0] c_19;
  reg  [31:0] x_20;
  reg  [2:0] c_20;
  reg  [31:0] x_21;
  reg  [2:0] c_21;
  reg  [15:0] y;
  reg  [1:0] c1;
  reg  [1:0] st_1;
  reg  [63:0] x_22;
  reg  [3:0] c_22;
  reg  [63:0] x_23;
  reg  [3:0] c_23;
  reg  [63:0] x_24;
  reg  [3:0] c_24;
  reg  [47:0] x_25;
  reg  [2:0] c_25;
  reg  [1:0] st_2;
  reg  [127:0] x_26;
  reg  [4:0] c_26;
  reg  [111:0] x_27;
  reg  [3:0] c_27;
  reg  [1:0] st_3;

  wire [31:0] r = c[0] ? {8'd0, x_1, 8'd0} : {16'd0, x_1};
  wire [31:0] r_1 = c_2[0] ? {8'd0, x_3, 8'd0} : {16'd0, x_3};
  wire [31:0] r_2 = c_4[0] ? {8'd0, x_5, 8'd0} : {16'd0, x_5};
  wire [31:0] r_3 = c_6[0] ? {8'd0, x_7, 8'd0} : {16'd0, x_7};
  wire [31:0] r_4 = c_8[0] ? {8'd0, x_9, 8'd0} : {16'd0, x_9};
  wire [31:0] r_5 = c_10[0] ? {8'd0, x_11, 8'd0} : {16'd0, x_11};
  wire [31:0] r_6 = c_12[0] ? {8'd0, x_13, 8'd0} : {16'd0, x_13};
  wire [63:0] r_7 = c_15[0] ? {24'd0, x_16, 8'd0} : {32'd0, x_16};
  wire [63:0] r_8 = c_15[1] ? {r_7[47:0], 16'd0} : r_7;
  wire [63:0] r_9 = c_17[0] ? {24'd0, x_18, 8'd0} : {32'd0, x_18};
  wire [63:0] r_10 = c_17[1] ? {r_9[47:0], 16'd0} : r_9;
  wire [63:0] r_11 = c_19[0] ? {24'd0, x_20, 8'd0} : {32'd0, x_20};
  wire [63:0] r_12 = c_19[1] ? {r_11[47:0], 16'd0} : r_11;
  wire [47:0] r_13 = c_21[0] ? {24'd0, y, 8'd0} : {32'd0, y};
  wire [47:0] r_14 = c_21[1] ? {r_13[31:0], 16'd0} : r_13;
  wire [127:0] r_15 = c_22[0] ? {56'd0, x_23, 8'd0} : {64'd0, x_23};
  wire [127:0] r_16 = c_22[1] ? {r_15[111:0], 16'd0} : r_15;
  wire [127:0] r_17 = c_22[2] ? {r_16[95:0], 32'd0} : r_16;
  wire [111:0] r_18 = c_24[0] ? {56'd0, x_25, 8'd0} : {64'd0, x_25};
  wire [111:0] r_19 = c_24[1] ? {r_18[95:0], 16'd0} : r_18;
  wire [111:0] r_20 = c_24[2] ? {r_19[79:0], 32'd0} : r_19;
  wire [239:0] r_21 = c_26[0] ? {120'd0, x_27, 8'd0} : {128'd0, x_27};
  wire [239:0] r_22 = c_26[1] ? {r_21[223:0], 16'd0} : r_21;
  wire [239:0] r_23 = c_26[2] ? {r_22[207:0], 32'd0} : r_22;
  wire [239:0] r_24 = c_26[3] ? {r_23[175:0], 64'd0} : r_23;
  always @(posedge ck) begin
    x <= {8'd0, b[7:0]} | (v[0] ? {b[15:8], 8'd0} : {8'd0, b[15:8]});
    c <= {1'b0, v[0]} + {1'b0, v[1]};
    x_1 <= {8'd0, b[23:16]} | (v[2] ? {b[31:24], 8'd0} : {8'd0, b[31:24]});
    c_1 <= {1'b0, v[2]} + {1'b0, v[3]};
    x_2 <= {8'd0, b[39:32]} | (v[4] ? {b[47:40], 8'd0} : {8'd0, b[47:40]});
    c_2 <= {1'b0, v[4]} + {1'b0, v[5]};
    x_3 <= {8'd0, b[55:48]} | (v[6] ? {b[63:56], 8'd0} : {8'd0, b[63:56]});
    c_3 <= {1'b0, v[6]} + {1'b0, v[7]};
    x_4 <= {8'd0, b[71:64]} | (v[8] ? {b[79:72], 8'd0} : {8'd0, b[79:72]});
    c_4 <= {1'b0, v[8]} + {1'b0, v[9]};
    x_5 <= {8'd0, b[87:80]} | (v[10] ? {b[95:88], 8'd0} : {8'd0, b[95:88]});
    c_5 <= {1'b0, v[10]} + {1'b0, v[11]};
    x_6 <= {8'd0, b[103:96]} | (v[12] ? {b[111:104], 8'd0} : {8'd0, b[111:104]});
    c_6 <= {1'b0, v[12]} + {1'b0, v[13]};
    x_7 <= {8'd0, b[119:112]} | (v[14] ? {b[127:120], 8'd0} : {8'd0, b[127:120]});
    c_7 <= {1'b0, v[14]} + {1'b0, v[15]};
    x_8 <= {8'd0, b[135:128]} | (v[16] ? {b[143:136], 8'd0} : {8'd0, b[143:136]});
    c_8 <= {1'b0, v[16]} + {1'b0, v[17]};
    x_9 <= {8'd0, b[151:144]} | (v[18] ? {b[159:152], 8'd0} : {8'd0, b[159:152]});
    c_9 <= {1'b0, v[18]} + {1'b0, v[19]};
    x_10 <= {8'd0, b[167:160]} | (v[20] ? {b[175:168], 8'd0} : {8'd0, b[175:168]});
    c_10 <= {1'b0, v[20]} + {1'b0, v[21]};
    x_11 <= {8'd0, b[183:176]} | (v[22] ? {b[191:184], 8'd0} : {8'd0, b[191:184]});
    c_11 <= {1'b0, v[22]} + {1'b0, v[23]};
    x_12 <= {8'd0, b[199:192]} | (v[24] ? {b[207:200], 8'd0} : {8'd0, b[207:200]});
    c_12 <= {1'b0, v[24]} + {1'b0, v[25]};
    x_13 <= {8'd0, b[215:208]} | (v[26] ? {b[223:216], 8'd0} : {8'd0, b[223:216]});
    c_13 <= {1'b0, v[26]} + {1'b0, v[27]};
    x_14 <= {8'd0, b[231:224]} | (v[28] ? {b[239:232], 8'd0} : {8'd0, b[239:232]});
    c_14 <= {1'b0, v[28]} + {1'b0, v[29]};
    st <= t;
    x_15 <= {16'd0, x} | (c[1] ? {r[15:0], 16'd0} : r);
    c_15 <= {1'b0, c} + {1'b0, c_1};
    x_16 <= {16'd0, x_2} | (c_2[1] ? {r_1[15:0], 16'd0} : r_1);
    c_16 <= {1'b0, c_2} + {1'b0, c_3};
    x_17 <= {16'd0, x_4} | (c_4[1] ? {r_2[15:0], 16'd0} : r_2);
    c_17 <= {1'b0, c_4} + {1'b0, c_5};
    x_18 <= {16'd0, x_6} | (c_6[1] ? {r_3[15:0], 16'd0} : r_3);
    c_18 <= {1'b0, c_6} + {1'b0, c_7};
    x_19 <= {16'd0, x_8} | (c_8[1] ? {r_4[15:0], 16'd0} : r_4);
    c_19 <= {1'b0, c_8} + {1'b0, c_9};
    x_20 <= {16'd0, x_10} | (c_10[1] ? {r_5[15:0], 16'd0} : r_5);
    c_20 <= {1'b0, c_10} + {1'b0, c_11};
    x_21 <= {16'd0, x_12} | (c_12[1] ? {r_6[15:0], 16'd0} : r_6);
    c_21 <= {1'b0, c_12} + {1'b0, c_13};
    y <= x_14;
    c1 <= c_14;
    st_1 <= st;
    x_22 <= {32'd0, x_15} | (c_15[2] ? {r_8[31:0], 32'd0} : r_8);
    c_22 <= {1'b0, c_15} + {1'b0, c_16};
    x_23 <= {32'd0, x_17} | (c_17[2] ? {r_10[31:0], 32'd0} : r_10);
    c_23 <= {1'b0, c_17} + {1'b0, c_18};
    x_24 <= {32'd0, x_19} | (c_19[2] ? {r_12[31:0], 32'd0} : r_12);
    c_24 <= {1'b0, c_19} + {1'b0, c_20};
    x_25 <= {16'd0, x_21} | (c_21[2] ? {r_14[15:0], 32'd0} : r_14);
    c_25 <= c_21 + {1'b0, c1};
    st_2 <= st_1;
    x_26 <= {64'd0, x_22} | (c_22[3] ? {r_17[63:0], 64'd0} : r_17);
    c_26 <= {1'b0, c_22} + {1'b0, c_23};
    x_27 <= {48'd0, x_24} | (c_24[3] ? {r_20[47:0], 64'd0} : r_20);
    c_27 <= c_24 + {1'b0, c_25};
    st_3 <= st_2;
    o <= {112'd0, x_26} | (c_26[4] ? {r_24[111:0], 128'd0} : r_24);
    n <= c_26 + {1'b0, c_27};
    ot <= st_3;
  end
endmodule

// THE SQUEEZE: N bytes, each there or not (0 when not), closed up to the low end in clog2(N) clocks; their number beside
// them.  Pairs of groups are joined, the upper moved down to the end of the lower.  t: T bits that ride along.
module trace_squeeze_b32 (
  input  wire ck,
  input  wire [383:0] b,
  input  wire [47:0] v,
  input  wire [1:0] t,
  output reg  [383:0] o,
  output reg  [5:0] n,
  output reg  [1:0] ot
);
  reg  [15:0] x;
  reg  [1:0] c;
  reg  [15:0] x_1;
  reg  [1:0] c_1;
  reg  [15:0] x_2;
  reg  [1:0] c_2;
  reg  [15:0] x_3;
  reg  [1:0] c_3;
  reg  [15:0] x_4;
  reg  [1:0] c_4;
  reg  [15:0] x_5;
  reg  [1:0] c_5;
  reg  [15:0] x_6;
  reg  [1:0] c_6;
  reg  [15:0] x_7;
  reg  [1:0] c_7;
  reg  [15:0] x_8;
  reg  [1:0] c_8;
  reg  [15:0] x_9;
  reg  [1:0] c_9;
  reg  [15:0] x_10;
  reg  [1:0] c_10;
  reg  [15:0] x_11;
  reg  [1:0] c_11;
  reg  [15:0] x_12;
  reg  [1:0] c_12;
  reg  [15:0] x_13;
  reg  [1:0] c_13;
  reg  [15:0] x_14;
  reg  [1:0] c_14;
  reg  [15:0] x_15;
  reg  [1:0] c_15;
  reg  [15:0] x_16;
  reg  [1:0] c_16;
  reg  [15:0] x_17;
  reg  [1:0] c_17;
  reg  [15:0] x_18;
  reg  [1:0] c_18;
  reg  [15:0] x_19;
  reg  [1:0] c_19;
  reg  [15:0] x_20;
  reg  [1:0] c_20;
  reg  [15:0] x_21;
  reg  [1:0] c_21;
  reg  [15:0] x_22;
  reg  [1:0] c_22;
  reg  [15:0] x_23;
  reg  [1:0] c_23;
  reg  [1:0] st;
  reg  [31:0] x_24;
  reg  [2:0] c_24;
  reg  [31:0] x_25;
  reg  [2:0] c_25;
  reg  [31:0] x_26;
  reg  [2:0] c_26;
  reg  [31:0] x_27;
  reg  [2:0] c_27;
  reg  [31:0] x_28;
  reg  [2:0] c_28;
  reg  [31:0] x_29;
  reg  [2:0] c_29;
  reg  [31:0] x_30;
  reg  [2:0] c_30;
  reg  [31:0] x_31;
  reg  [2:0] c_31;
  reg  [31:0] x_32;
  reg  [2:0] c_32;
  reg  [31:0] x_33;
  reg  [2:0] c_33;
  reg  [31:0] x_34;
  reg  [2:0] c_34;
  reg  [31:0] x_35;
  reg  [2:0] c_35;
  reg  [1:0] st_1;
  reg  [63:0] x_36;
  reg  [3:0] c_36;
  reg  [63:0] x_37;
  reg  [3:0] c_37;
  reg  [63:0] x_38;
  reg  [3:0] c_38;
  reg  [63:0] x_39;
  reg  [3:0] c_39;
  reg  [63:0] x_40;
  reg  [3:0] c_40;
  reg  [63:0] x_41;
  reg  [3:0] c_41;
  reg  [1:0] st_2;
  reg  [127:0] x_42;
  reg  [4:0] c_42;
  reg  [127:0] x_43;
  reg  [4:0] c_43;
  reg  [127:0] x_44;
  reg  [4:0] c_44;
  reg  [1:0] st_3;
  reg  [255:0] x_45;
  reg  [5:0] c_45;
  reg  [127:0] y;
  reg  [4:0] c1;
  reg  [1:0] st_4;

  wire [31:0] r = c[0] ? {8'd0, x_1, 8'd0} : {16'd0, x_1};
  wire [31:0] r_1 = c_2[0] ? {8'd0, x_3, 8'd0} : {16'd0, x_3};
  wire [31:0] r_2 = c_4[0] ? {8'd0, x_5, 8'd0} : {16'd0, x_5};
  wire [31:0] r_3 = c_6[0] ? {8'd0, x_7, 8'd0} : {16'd0, x_7};
  wire [31:0] r_4 = c_8[0] ? {8'd0, x_9, 8'd0} : {16'd0, x_9};
  wire [31:0] r_5 = c_10[0] ? {8'd0, x_11, 8'd0} : {16'd0, x_11};
  wire [31:0] r_6 = c_12[0] ? {8'd0, x_13, 8'd0} : {16'd0, x_13};
  wire [31:0] r_7 = c_14[0] ? {8'd0, x_15, 8'd0} : {16'd0, x_15};
  wire [31:0] r_8 = c_16[0] ? {8'd0, x_17, 8'd0} : {16'd0, x_17};
  wire [31:0] r_9 = c_18[0] ? {8'd0, x_19, 8'd0} : {16'd0, x_19};
  wire [31:0] r_10 = c_20[0] ? {8'd0, x_21, 8'd0} : {16'd0, x_21};
  wire [31:0] r_11 = c_22[0] ? {8'd0, x_23, 8'd0} : {16'd0, x_23};
  wire [63:0] r_12 = c_24[0] ? {24'd0, x_25, 8'd0} : {32'd0, x_25};
  wire [63:0] r_13 = c_24[1] ? {r_12[47:0], 16'd0} : r_12;
  wire [63:0] r_14 = c_26[0] ? {24'd0, x_27, 8'd0} : {32'd0, x_27};
  wire [63:0] r_15 = c_26[1] ? {r_14[47:0], 16'd0} : r_14;
  wire [63:0] r_16 = c_28[0] ? {24'd0, x_29, 8'd0} : {32'd0, x_29};
  wire [63:0] r_17 = c_28[1] ? {r_16[47:0], 16'd0} : r_16;
  wire [63:0] r_18 = c_30[0] ? {24'd0, x_31, 8'd0} : {32'd0, x_31};
  wire [63:0] r_19 = c_30[1] ? {r_18[47:0], 16'd0} : r_18;
  wire [63:0] r_20 = c_32[0] ? {24'd0, x_33, 8'd0} : {32'd0, x_33};
  wire [63:0] r_21 = c_32[1] ? {r_20[47:0], 16'd0} : r_20;
  wire [63:0] r_22 = c_34[0] ? {24'd0, x_35, 8'd0} : {32'd0, x_35};
  wire [63:0] r_23 = c_34[1] ? {r_22[47:0], 16'd0} : r_22;
  wire [127:0] r_24 = c_36[0] ? {56'd0, x_37, 8'd0} : {64'd0, x_37};
  wire [127:0] r_25 = c_36[1] ? {r_24[111:0], 16'd0} : r_24;
  wire [127:0] r_26 = c_36[2] ? {r_25[95:0], 32'd0} : r_25;
  wire [127:0] r_27 = c_38[0] ? {56'd0, x_39, 8'd0} : {64'd0, x_39};
  wire [127:0] r_28 = c_38[1] ? {r_27[111:0], 16'd0} : r_27;
  wire [127:0] r_29 = c_38[2] ? {r_28[95:0], 32'd0} : r_28;
  wire [127:0] r_30 = c_40[0] ? {56'd0, x_41, 8'd0} : {64'd0, x_41};
  wire [127:0] r_31 = c_40[1] ? {r_30[111:0], 16'd0} : r_30;
  wire [127:0] r_32 = c_40[2] ? {r_31[95:0], 32'd0} : r_31;
  wire [255:0] r_33 = c_42[0] ? {120'd0, x_43, 8'd0} : {128'd0, x_43};
  wire [255:0] r_34 = c_42[1] ? {r_33[239:0], 16'd0} : r_33;
  wire [255:0] r_35 = c_42[2] ? {r_34[223:0], 32'd0} : r_34;
  wire [255:0] r_36 = c_42[3] ? {r_35[191:0], 64'd0} : r_35;
  wire [383:0] r_37 = c_45[0] ? {248'd0, y, 8'd0} : {256'd0, y};
  wire [383:0] r_38 = c_45[1] ? {r_37[367:0], 16'd0} : r_37;
  wire [383:0] r_39 = c_45[2] ? {r_38[351:0], 32'd0} : r_38;
  wire [383:0] r_40 = c_45[3] ? {r_39[319:0], 64'd0} : r_39;
  wire [383:0] r_41 = c_45[4] ? {r_40[255:0], 128'd0} : r_40;
  always @(posedge ck) begin
    x <= {8'd0, b[7:0]} | (v[0] ? {b[15:8], 8'd0} : {8'd0, b[15:8]});
    c <= {1'b0, v[0]} + {1'b0, v[1]};
    x_1 <= {8'd0, b[23:16]} | (v[2] ? {b[31:24], 8'd0} : {8'd0, b[31:24]});
    c_1 <= {1'b0, v[2]} + {1'b0, v[3]};
    x_2 <= {8'd0, b[39:32]} | (v[4] ? {b[47:40], 8'd0} : {8'd0, b[47:40]});
    c_2 <= {1'b0, v[4]} + {1'b0, v[5]};
    x_3 <= {8'd0, b[55:48]} | (v[6] ? {b[63:56], 8'd0} : {8'd0, b[63:56]});
    c_3 <= {1'b0, v[6]} + {1'b0, v[7]};
    x_4 <= {8'd0, b[71:64]} | (v[8] ? {b[79:72], 8'd0} : {8'd0, b[79:72]});
    c_4 <= {1'b0, v[8]} + {1'b0, v[9]};
    x_5 <= {8'd0, b[87:80]} | (v[10] ? {b[95:88], 8'd0} : {8'd0, b[95:88]});
    c_5 <= {1'b0, v[10]} + {1'b0, v[11]};
    x_6 <= {8'd0, b[103:96]} | (v[12] ? {b[111:104], 8'd0} : {8'd0, b[111:104]});
    c_6 <= {1'b0, v[12]} + {1'b0, v[13]};
    x_7 <= {8'd0, b[119:112]} | (v[14] ? {b[127:120], 8'd0} : {8'd0, b[127:120]});
    c_7 <= {1'b0, v[14]} + {1'b0, v[15]};
    x_8 <= {8'd0, b[135:128]} | (v[16] ? {b[143:136], 8'd0} : {8'd0, b[143:136]});
    c_8 <= {1'b0, v[16]} + {1'b0, v[17]};
    x_9 <= {8'd0, b[151:144]} | (v[18] ? {b[159:152], 8'd0} : {8'd0, b[159:152]});
    c_9 <= {1'b0, v[18]} + {1'b0, v[19]};
    x_10 <= {8'd0, b[167:160]} | (v[20] ? {b[175:168], 8'd0} : {8'd0, b[175:168]});
    c_10 <= {1'b0, v[20]} + {1'b0, v[21]};
    x_11 <= {8'd0, b[183:176]} | (v[22] ? {b[191:184], 8'd0} : {8'd0, b[191:184]});
    c_11 <= {1'b0, v[22]} + {1'b0, v[23]};
    x_12 <= {8'd0, b[199:192]} | (v[24] ? {b[207:200], 8'd0} : {8'd0, b[207:200]});
    c_12 <= {1'b0, v[24]} + {1'b0, v[25]};
    x_13 <= {8'd0, b[215:208]} | (v[26] ? {b[223:216], 8'd0} : {8'd0, b[223:216]});
    c_13 <= {1'b0, v[26]} + {1'b0, v[27]};
    x_14 <= {8'd0, b[231:224]} | (v[28] ? {b[239:232], 8'd0} : {8'd0, b[239:232]});
    c_14 <= {1'b0, v[28]} + {1'b0, v[29]};
    x_15 <= {8'd0, b[247:240]} | (v[30] ? {b[255:248], 8'd0} : {8'd0, b[255:248]});
    c_15 <= {1'b0, v[30]} + {1'b0, v[31]};
    x_16 <= {8'd0, b[263:256]} | (v[32] ? {b[271:264], 8'd0} : {8'd0, b[271:264]});
    c_16 <= {1'b0, v[32]} + {1'b0, v[33]};
    x_17 <= {8'd0, b[279:272]} | (v[34] ? {b[287:280], 8'd0} : {8'd0, b[287:280]});
    c_17 <= {1'b0, v[34]} + {1'b0, v[35]};
    x_18 <= {8'd0, b[295:288]} | (v[36] ? {b[303:296], 8'd0} : {8'd0, b[303:296]});
    c_18 <= {1'b0, v[36]} + {1'b0, v[37]};
    x_19 <= {8'd0, b[311:304]} | (v[38] ? {b[319:312], 8'd0} : {8'd0, b[319:312]});
    c_19 <= {1'b0, v[38]} + {1'b0, v[39]};
    x_20 <= {8'd0, b[327:320]} | (v[40] ? {b[335:328], 8'd0} : {8'd0, b[335:328]});
    c_20 <= {1'b0, v[40]} + {1'b0, v[41]};
    x_21 <= {8'd0, b[343:336]} | (v[42] ? {b[351:344], 8'd0} : {8'd0, b[351:344]});
    c_21 <= {1'b0, v[42]} + {1'b0, v[43]};
    x_22 <= {8'd0, b[359:352]} | (v[44] ? {b[367:360], 8'd0} : {8'd0, b[367:360]});
    c_22 <= {1'b0, v[44]} + {1'b0, v[45]};
    x_23 <= {8'd0, b[375:368]} | (v[46] ? {b[383:376], 8'd0} : {8'd0, b[383:376]});
    c_23 <= {1'b0, v[46]} + {1'b0, v[47]};
    st <= t;
    x_24 <= {16'd0, x} | (c[1] ? {r[15:0], 16'd0} : r);
    c_24 <= {1'b0, c} + {1'b0, c_1};
    x_25 <= {16'd0, x_2} | (c_2[1] ? {r_1[15:0], 16'd0} : r_1);
    c_25 <= {1'b0, c_2} + {1'b0, c_3};
    x_26 <= {16'd0, x_4} | (c_4[1] ? {r_2[15:0], 16'd0} : r_2);
    c_26 <= {1'b0, c_4} + {1'b0, c_5};
    x_27 <= {16'd0, x_6} | (c_6[1] ? {r_3[15:0], 16'd0} : r_3);
    c_27 <= {1'b0, c_6} + {1'b0, c_7};
    x_28 <= {16'd0, x_8} | (c_8[1] ? {r_4[15:0], 16'd0} : r_4);
    c_28 <= {1'b0, c_8} + {1'b0, c_9};
    x_29 <= {16'd0, x_10} | (c_10[1] ? {r_5[15:0], 16'd0} : r_5);
    c_29 <= {1'b0, c_10} + {1'b0, c_11};
    x_30 <= {16'd0, x_12} | (c_12[1] ? {r_6[15:0], 16'd0} : r_6);
    c_30 <= {1'b0, c_12} + {1'b0, c_13};
    x_31 <= {16'd0, x_14} | (c_14[1] ? {r_7[15:0], 16'd0} : r_7);
    c_31 <= {1'b0, c_14} + {1'b0, c_15};
    x_32 <= {16'd0, x_16} | (c_16[1] ? {r_8[15:0], 16'd0} : r_8);
    c_32 <= {1'b0, c_16} + {1'b0, c_17};
    x_33 <= {16'd0, x_18} | (c_18[1] ? {r_9[15:0], 16'd0} : r_9);
    c_33 <= {1'b0, c_18} + {1'b0, c_19};
    x_34 <= {16'd0, x_20} | (c_20[1] ? {r_10[15:0], 16'd0} : r_10);
    c_34 <= {1'b0, c_20} + {1'b0, c_21};
    x_35 <= {16'd0, x_22} | (c_22[1] ? {r_11[15:0], 16'd0} : r_11);
    c_35 <= {1'b0, c_22} + {1'b0, c_23};
    st_1 <= st;
    x_36 <= {32'd0, x_24} | (c_24[2] ? {r_13[31:0], 32'd0} : r_13);
    c_36 <= {1'b0, c_24} + {1'b0, c_25};
    x_37 <= {32'd0, x_26} | (c_26[2] ? {r_15[31:0], 32'd0} : r_15);
    c_37 <= {1'b0, c_26} + {1'b0, c_27};
    x_38 <= {32'd0, x_28} | (c_28[2] ? {r_17[31:0], 32'd0} : r_17);
    c_38 <= {1'b0, c_28} + {1'b0, c_29};
    x_39 <= {32'd0, x_30} | (c_30[2] ? {r_19[31:0], 32'd0} : r_19);
    c_39 <= {1'b0, c_30} + {1'b0, c_31};
    x_40 <= {32'd0, x_32} | (c_32[2] ? {r_21[31:0], 32'd0} : r_21);
    c_40 <= {1'b0, c_32} + {1'b0, c_33};
    x_41 <= {32'd0, x_34} | (c_34[2] ? {r_23[31:0], 32'd0} : r_23);
    c_41 <= {1'b0, c_34} + {1'b0, c_35};
    st_2 <= st_1;
    x_42 <= {64'd0, x_36} | (c_36[3] ? {r_26[63:0], 64'd0} : r_26);
    c_42 <= {1'b0, c_36} + {1'b0, c_37};
    x_43 <= {64'd0, x_38} | (c_38[3] ? {r_29[63:0], 64'd0} : r_29);
    c_43 <= {1'b0, c_38} + {1'b0, c_39};
    x_44 <= {64'd0, x_40} | (c_40[3] ? {r_32[63:0], 64'd0} : r_32);
    c_44 <= {1'b0, c_40} + {1'b0, c_41};
    st_3 <= st_2;
    x_45 <= {128'd0, x_42} | (c_42[4] ? {r_36[127:0], 128'd0} : r_36);
    c_45 <= {1'b0, c_42} + {1'b0, c_43};
    y <= x_44;
    c1 <= c_44;
    st_4 <= st_3;
    o <= {128'd0, x_45} | (c_45[5] ? {r_41[127:0], 256'd0} : r_41);
    n <= c_45 + {1'b0, c1};
    ot <= st_4;
  end
endmodule

// on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
// Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
module trace_delta_b4 #(
  parameter AW = 10
) (
  input  wire ck,
  input  wire on,
  input  wire [31:0] row,
  input  wire v,
  input  wire fin,
  input  wire [31:0] cyc,
  output wire we,
  output wire [AW-1:0] wa,
  output wire [119:0] wd,
  output reg  left,
  output reg  done,
  output reg  [127:0] dir,
  output reg  [2:0] blk,
  output reg  wrap
);
  localparam BW = (1 << (AW-3));   // words of a block
  // few words left in the block
  reg  near;
  reg  [7:0] gc;
  reg  [39:0] p, ra;
  reg  [4:0] da;
  reg  va, ta, fa;
  reg  [31:0] ca;
  reg  [39:0] rb;
  reg  [4:0] db;
  reg  chb, vb, tb, fb;
  reg  [31:0] cb;
  reg  [15:0] ka, kb;
  reg  [8:0] ha;
  reg  [15:0] tq, far;
  reg  [39:0] re, rf, rg, hq;
  reg  [4:0] ne;
  reg  eg;
  reg  [4:0] de, df, dg;
  reg  [15:0] ke, kf, kg;
  reg  [31:0] ce, cf, cg;
  reg  [3:0] se, sf, sg;
  reg  begun, pend;
  reg  [1:0] kind;
  reg  [15:0] pn, pd;
  reg  gone, over, fl;
  // records of the block so far, HIST at most
  reg  [15:0] bn;
  reg  [127:0] b;
  reg  [15:0] bv;
  reg  mk, me, fe;
  wire [127:0] sq;
  wire [4:0] sn;
  wire [1:0] smk;
  reg  [3:0] fill;
  reg  [239:0] tk;
  reg  wr, en, some;
  reg  [119:0] acc;
  reg  [AW-4:0] bp;
  (* ram_style = "block" *) reg [39:0] hist [0:511];
  (* ram_style = "block" *) reg [15:0] tab [0:511];
  // A: the record, and its bytes that differ from the record before
  wire [39:0] r = {row, gc};

  always @(posedge ck) begin
    if (v || !on) gc <= 0;
    else gc <= gc + 1'b1;
  end

  always @(posedge ck) if (v) p <= r;

  wire [15:0] at = kb - far;
  wire xv = sg[1];
  wire key = xv && (!begun || (near && !gone));
  wire row_ = xv && !key;
  wire room = pn != 65535;
  wire xch = sg[0];
  wire xt = sg[2];
  wire tick = xt && begun && !fl && !over;
  wire more = pend && room && ((row_ && ((kind == 0 && !xch) || (kind == 2 && eg && kg == pd))) || (tick && kind == 1));
  wire back = row_ && !more && xch && eg && kg <= bn && kg != 0;
  wire diff = row_ && !more && xch && !back;
  wire again = row_ && !more && !xch;
  wire begin_ = again || back || (tick && !more);
  wire cut = pend && (key || diff || begin_ || fl);
  wire cm = cut && kind == 2;
  wire long = pn > 62;
  wire [7:0] c0 = !pend ? 8'd0 : {long ? 6'd63 : pn[5:0], kind == 1, 1'd0};
  wire hasc = cut || key;
  wire cl = cut && long;
  wire [7:0] mapb = {2'd0, dg, 1'd1};
  // P: the place of this clock's bytes in the word being filled (fill <= WB)
  wire [3:0] pl = smk[0] ? 4'd0 : fill;
  wire [4:0] nf = {1'b0, pl} + sn;
  wire full = nf >= 15 && !smk[0];
  wire [4:0] nl = !on ? 5'd0 : (full ? nf - 5'd15 : nf);
  wire [239:0] sw = {120'd0, sq[119:0]};
  wire [239:0] r_1 = pl[0] ? {sw[231:0], 8'd0} : sw;
  wire [239:0] r_2 = pl[1] ? {r_1[223:0], 16'd0} : r_1;
  wire [239:0] r_3 = pl[2] ? {r_2[207:0], 32'd0} : r_2;
  integer i;
  always @(posedge ck) begin
    ra <= r;
    for (i = 0; i < 5; i = i + 1) da[i] <= r[8*i +: 8] != p[8*i +: 8];
    va <= v && on;
    ta <= !v && on && gc == 255;
    fa <= fin && on;
    ca <= cyc;
    // B
    rb <= ra;
    db <= da;
    chb <= da != 0;
    vb <= va && on;
    tb <= ta && on;
    fb <= fa && on;
    cb <= ca;
    for (i = 0; i < 4; i = i + 1) ha[i] <= r[i] ^ r[i+9] ^ r[i+18] ^ r[i+27] ^ r[i+36];
    for (i = 0; i < 5; i = i + 1) ha[i+4] <= r[i+4] ^ r[i+13] ^ r[i+22] ^ r[i+31];
    kb <= ka;
    tq <= tab[ha];
    hq <= hist[at[8:0]];
    re <= rb;
    rf <= re;
    rg <= rf;
    de <= db;
    df <= de;
    dg <= df;
    ke <= far;
    kf <= ke;
    kg <= kf;
    ce <= cb;
    cf <= ce;
    cg <= cf;
    se <= on ? {fb, tb, vb, chb} : 4'd0;
    sf <= on ? se : 4'd0;
    sg <= on ? sf : 4'd0;
    for (i = 0; i < 5; i = i + 1) ne[i] <= hq[8*i +: 8] != re[8*i +: 8];
    eg <= ne == 0;
    // (a byte that is not there must read 0)
    for (i = 0; i < 4; i = i + 1) begin
      b[8*i +: 8] <= key ? cg[8*i +: 8] : 8'd0;
      bv[i] <= key;
    end
    b[39:32] <= cm ? 8'd2 : 8'd0;
    b[47:40] <= cm ? pd[7:0] : 8'd0;
    b[55:48] <= cm ? pd[15:8] : 8'd0;
    bv[4] <= cm;
    bv[5] <= cm;
    bv[6] <= cm;
    b[63:56] <= hasc ? c0 : 8'd0;
    bv[7] <= hasc;
    b[71:64] <= cl ? pn[7:0] : 8'd0;
    bv[8] <= cl;
    b[79:72] <= cl ? pn[15:8] : 8'd0;
    bv[9] <= cl;
    b[87:80] <= diff ? mapb : 8'd0;
    bv[10] <= diff;
    for (i = 0; i < 5; i = i + 1) begin
      b[8*i+88 +: 8] <= key || (diff && dg[i]) ? rg[8*i +: 8] : 8'd0;
      bv[i+11] <= key || (diff && dg[i]);
    end
    mk <= key && begun;
    // the end: a clock behind the last token
    fe <= fl && on;
    me <= fe && on;
    fill <= nl[3:0];
    tk <= pl[3] ? {r_3[175:0], 64'd0} : r_3;
    wr <= full && on;
    left <= smk[0] && on;
    en <= smk[1] && on;
    some <= fill != 0;
  end

  always @(posedge ck) begin
    if (va) begin
      ka <= ka + 1'b1;
      hist[ka[8:0]] <= ra;
      tab[ha] <= ka;
    end
  end

  wire [15:0] dc = kb - tq;

  wire hot = pend && kind == 2;
  always @(posedge ck) if (vb && !hot && dc >= 2 && dc <= 510) far <= dc;

  wire xf = sg[3];

  always @(posedge ck) begin
    if (!near) gone <= 0;
    if (!on) begin
      begun <= 0;
      pend <= 0;
      gone <= 0;
      over <= 0;
      fl <= 0;
    end else begin
      if (key) begin
        begun <= 1;
        gone <= begun;
        bn <= 1;
      end
      if (row_ && bn < 512) bn <= bn + 1'b1;
      if (key || diff || fl) pend <= 0;
      if (more) pn <= pn + 1'b1;
      if (begin_) begin
        pend <= 1;
        pn <= 1;
        pd <= kg;
        kind <= again ? 2'd0 : (tick ? 2'd1 : 2'd2);
      end
      if (xf) fl <= 1;
      if (fl) begin
        fl <= 0;
        over <= 1;
      end
    end
  end

  // the squeeze
  trace_squeeze_b4 z (
    .ck(ck),
    .b(b),
    .v(bv),
    .t({me, mk}),
    .o(sq),
    .n(sn),
    .ot(smk)
  );

  // Q: the word
  wire [239:0] ac = {120'd0, acc};
  wire w = on && (wr || ((left || en) && some));
  assign we = w;
  assign wa = {blk, bp};
  wire [239:0] m = ac | tk;
  assign wd = wr ? m[119:0] : acc;
  wire [15:0] used = {{(19-AW){1'b0}}, bp} + {15'b0, w};

  integer i_1;
  always @(posedge ck) begin
    near <= bp >= (BW-15);
    if (!on) begin
      acc <= 0;
      bp <= 0;
      blk <= 0;
      wrap <= 0;
      done <= 0;
    end else begin
      if (left) begin
        acc <= tk[119:0];
        bp <= 0;
        near <= 0;
        blk <= blk + 1'b1;
        if (blk == 7) wrap <= 1;
      end else begin
        acc <= wr ? m[239:120] : m[119:0];
        if (w) bp <= bp + 1'b1;
      end
      if (left || en) begin
        for (i_1 = 0; i_1 < 8; i_1 = i_1 + 1) if (blk == i_1) dir[16*i_1 +: 16] <= used;
      end
      if (en) done <= 1;
    end
  end
endmodule

// on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
// Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
module trace_delta_b8 #(
  parameter AW = 10
) (
  input  wire ck,
  input  wire on,
  input  wire [63:0] row,
  input  wire v,
  input  wire fin,
  input  wire [31:0] cyc,
  output wire we,
  output wire [AW-1:0] wa,
  output wire [151:0] wd,
  output reg  left,
  output reg  done,
  output reg  [127:0] dir,
  output reg  [2:0] blk,
  output reg  wrap
);
  localparam BW = (1 << (AW-3));   // words of a block
  // few words left in the block
  reg  near;
  reg  [7:0] gc;
  reg  [71:0] p, ra;
  reg  [8:0] da;
  reg  va, ta, fa;
  reg  [31:0] ca;
  reg  [71:0] rb;
  reg  [8:0] db;
  reg  chb, vb, tb, fb;
  reg  [31:0] cb;
  reg  [15:0] ka, kb;
  reg  [8:0] ha;
  reg  [15:0] tq, far;
  reg  [71:0] re, rf, rg, hq;
  reg  [8:0] ne;
  reg  eg;
  reg  [8:0] de, df, dg;
  reg  [15:0] ke, kf, kg;
  reg  [31:0] ce, cf, cg;
  reg  [3:0] se, sf, sg;
  reg  begun, pend;
  reg  [1:0] kind;
  reg  [15:0] pn, pd;
  reg  gone, over, fl;
  // records of the block so far, HIST at most
  reg  [15:0] bn;
  reg  [167:0] b;
  reg  [20:0] bv;
  reg  mk, me, fe;
  wire [167:0] sq;
  wire [4:0] sn;
  wire [1:0] smk;
  reg  [4:0] fill;
  reg  [303:0] tk;
  reg  wr, en, some;
  reg  [151:0] acc;
  reg  [AW-4:0] bp;
  (* ram_style = "block" *) reg [71:0] hist [0:511];
  (* ram_style = "block" *) reg [15:0] tab [0:511];
  // A: the record, and its bytes that differ from the record before
  wire [71:0] r = {row, gc};

  always @(posedge ck) begin
    if (v || !on) gc <= 0;
    else gc <= gc + 1'b1;
  end

  always @(posedge ck) if (v) p <= r;

  wire [15:0] at = kb - far;
  wire xv = sg[1];
  wire key = xv && (!begun || (near && !gone));
  wire row_ = xv && !key;
  wire room = pn != 65535;
  wire xch = sg[0];
  wire xt = sg[2];
  wire tick = xt && begun && !fl && !over;
  wire more = pend && room && ((row_ && ((kind == 0 && !xch) || (kind == 2 && eg && kg == pd))) || (tick && kind == 1));
  wire back = row_ && !more && xch && eg && kg <= bn && kg != 0;
  wire diff = row_ && !more && xch && !back;
  wire again = row_ && !more && !xch;
  wire begin_ = again || back || (tick && !more);
  wire cut = pend && (key || diff || begin_ || fl);
  wire cm = cut && kind == 2;
  wire long = pn > 62;
  wire [7:0] c0 = !pend ? 8'd0 : {long ? 6'd63 : pn[5:0], kind == 1, 1'd0};
  wire hasc = cut || key;
  wire cl = cut && long;
  wire [15:0] mapb = {6'd0, dg, 1'd1};
  // P: the place of this clock's bytes in the word being filled (fill <= WB)
  wire [4:0] pl = smk[0] ? 5'd0 : fill;
  wire [5:0] nf = {1'b0, pl} + {1'b0, sn};
  wire full = nf >= 19 && !smk[0];
  wire [5:0] nl = !on ? 6'd0 : (full ? nf - 6'd19 : nf);
  wire [303:0] sw = {152'd0, sq[151:0]};
  wire [303:0] r_1 = pl[0] ? {sw[295:0], 8'd0} : sw;
  wire [303:0] r_2 = pl[1] ? {r_1[287:0], 16'd0} : r_1;
  wire [303:0] r_3 = pl[2] ? {r_2[271:0], 32'd0} : r_2;
  wire [303:0] r_4 = pl[3] ? {r_3[239:0], 64'd0} : r_3;
  integer i;
  always @(posedge ck) begin
    ra <= r;
    for (i = 0; i < 9; i = i + 1) da[i] <= r[8*i +: 8] != p[8*i +: 8];
    va <= v && on;
    ta <= !v && on && gc == 255;
    fa <= fin && on;
    ca <= cyc;
    // B
    rb <= ra;
    db <= da;
    chb <= da != 0;
    vb <= va && on;
    tb <= ta && on;
    fb <= fa && on;
    cb <= ca;
    for (i = 0; i < 9; i = i + 1) ha[i] <= r[i] ^ r[i+9] ^ r[i+18] ^ r[i+27] ^ r[i+36] ^ r[i+45] ^ r[i+54] ^ r[i+63];
    kb <= ka;
    tq <= tab[ha];
    hq <= hist[at[8:0]];
    re <= rb;
    rf <= re;
    rg <= rf;
    de <= db;
    df <= de;
    dg <= df;
    ke <= far;
    kf <= ke;
    kg <= kf;
    ce <= cb;
    cf <= ce;
    cg <= cf;
    se <= on ? {fb, tb, vb, chb} : 4'd0;
    sf <= on ? se : 4'd0;
    sg <= on ? sf : 4'd0;
    for (i = 0; i < 9; i = i + 1) ne[i] <= hq[8*i +: 8] != re[8*i +: 8];
    eg <= ne == 0;
    // (a byte that is not there must read 0)
    for (i = 0; i < 4; i = i + 1) begin
      b[8*i +: 8] <= key ? cg[8*i +: 8] : 8'd0;
      bv[i] <= key;
    end
    b[39:32] <= cm ? 8'd2 : 8'd0;
    b[47:40] <= cm ? pd[7:0] : 8'd0;
    b[55:48] <= cm ? pd[15:8] : 8'd0;
    bv[4] <= cm;
    bv[5] <= cm;
    bv[6] <= cm;
    b[63:56] <= hasc ? c0 : 8'd0;
    bv[7] <= hasc;
    b[71:64] <= cl ? pn[7:0] : 8'd0;
    bv[8] <= cl;
    b[79:72] <= cl ? pn[15:8] : 8'd0;
    bv[9] <= cl;
    b[87:80] <= diff ? mapb[7:0] : 8'd0;
    bv[10] <= diff;
    b[95:88] <= diff ? mapb[15:8] : 8'd0;
    bv[11] <= diff;
    for (i = 0; i < 9; i = i + 1) begin
      b[8*i+96 +: 8] <= key || (diff && dg[i]) ? rg[8*i +: 8] : 8'd0;
      bv[i+12] <= key || (diff && dg[i]);
    end
    mk <= key && begun;
    // the end: a clock behind the last token
    fe <= fl && on;
    me <= fe && on;
    fill <= nl[4:0];
    tk <= pl[4] ? {r_4[175:0], 128'd0} : r_4;
    wr <= full && on;
    left <= smk[0] && on;
    en <= smk[1] && on;
    some <= fill != 0;
  end

  always @(posedge ck) begin
    if (va) begin
      ka <= ka + 1'b1;
      hist[ka[8:0]] <= ra;
      tab[ha] <= ka;
    end
  end

  wire [15:0] dc = kb - tq;

  wire hot = pend && kind == 2;
  always @(posedge ck) if (vb && !hot && dc >= 2 && dc <= 510) far <= dc;

  wire xf = sg[3];

  always @(posedge ck) begin
    if (!near) gone <= 0;
    if (!on) begin
      begun <= 0;
      pend <= 0;
      gone <= 0;
      over <= 0;
      fl <= 0;
    end else begin
      if (key) begin
        begun <= 1;
        gone <= begun;
        bn <= 1;
      end
      if (row_ && bn < 512) bn <= bn + 1'b1;
      if (key || diff || fl) pend <= 0;
      if (more) pn <= pn + 1'b1;
      if (begin_) begin
        pend <= 1;
        pn <= 1;
        pd <= kg;
        kind <= again ? 2'd0 : (tick ? 2'd1 : 2'd2);
      end
      if (xf) fl <= 1;
      if (fl) begin
        fl <= 0;
        over <= 1;
      end
    end
  end

  // the squeeze
  trace_squeeze_b8 z (
    .ck(ck),
    .b(b),
    .v(bv),
    .t({me, mk}),
    .o(sq),
    .n(sn),
    .ot(smk)
  );

  // Q: the word
  wire [303:0] ac = {152'd0, acc};
  wire w = on && (wr || ((left || en) && some));
  assign we = w;
  assign wa = {blk, bp};
  wire [303:0] m = ac | tk;
  assign wd = wr ? m[151:0] : acc;
  wire [15:0] used = {{(19-AW){1'b0}}, bp} + {15'b0, w};

  integer i_1;
  always @(posedge ck) begin
    near <= bp >= (BW-16);
    if (!on) begin
      acc <= 0;
      bp <= 0;
      blk <= 0;
      wrap <= 0;
      done <= 0;
    end else begin
      if (left) begin
        acc <= tk[151:0];
        bp <= 0;
        near <= 0;
        blk <= blk + 1'b1;
        if (blk == 7) wrap <= 1;
      end else begin
        acc <= wr ? m[303:152] : m[151:0];
        if (w) bp <= bp + 1'b1;
      end
      if (left || en) begin
        for (i_1 = 0; i_1 < 8; i_1 = i_1 + 1) if (blk == i_1) dir[16*i_1 +: 16] <= used;
      end
      if (en) done <= 1;
    end
  end
endmodule

// on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
// Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
module trace_delta_b16 #(
  parameter AW = 10
) (
  input  wire ck,
  input  wire on,
  input  wire [127:0] row,
  input  wire v,
  input  wire fin,
  input  wire [31:0] cyc,
  output wire we,
  output wire [AW-1:0] wa,
  output wire [215:0] wd,
  output reg  left,
  output reg  done,
  output reg  [127:0] dir,
  output reg  [2:0] blk,
  output reg  wrap
);
  localparam BW = (1 << (AW-3));   // words of a block
  // few words left in the block
  reg  near;
  reg  [7:0] gc;
  reg  [135:0] p, ra;
  reg  [16:0] da;
  reg  va, ta, fa;
  reg  [31:0] ca;
  reg  [135:0] rb;
  reg  [16:0] db;
  reg  chb, vb, tb, fb;
  reg  [31:0] cb;
  reg  [15:0] ka, kb;
  reg  [8:0] ha;
  reg  [15:0] tq, far;
  reg  [135:0] re, rf, rg, hq;
  reg  [16:0] ne;
  reg  eg;
  reg  [16:0] de, df, dg;
  reg  [15:0] ke, kf, kg;
  reg  [31:0] ce, cf, cg;
  reg  [3:0] se, sf, sg;
  reg  begun, pend;
  reg  [1:0] kind;
  reg  [15:0] pn, pd;
  reg  gone, over, fl;
  // records of the block so far, HIST at most
  reg  [15:0] bn;
  reg  [239:0] b;
  reg  [29:0] bv;
  reg  mk, me, fe;
  wire [239:0] sq;
  wire [4:0] sn;
  wire [1:0] smk;
  reg  [4:0] fill;
  reg  [431:0] tk;
  reg  wr, en, some;
  reg  [215:0] acc;
  reg  [AW-4:0] bp;
  (* ram_style = "block" *) reg [135:0] hist [0:511];
  (* ram_style = "block" *) reg [15:0] tab [0:511];
  // A: the record, and its bytes that differ from the record before
  wire [135:0] r = {row, gc};

  always @(posedge ck) begin
    if (v || !on) gc <= 0;
    else gc <= gc + 1'b1;
  end

  always @(posedge ck) if (v) p <= r;

  wire [15:0] at = kb - far;
  wire xv = sg[1];
  wire key = xv && (!begun || (near && !gone));
  wire row_ = xv && !key;
  wire room = pn != 65535;
  wire xch = sg[0];
  wire xt = sg[2];
  wire tick = xt && begun && !fl && !over;
  wire more = pend && room && ((row_ && ((kind == 0 && !xch) || (kind == 2 && eg && kg == pd))) || (tick && kind == 1));
  wire back = row_ && !more && xch && eg && kg <= bn && kg != 0;
  wire diff = row_ && !more && xch && !back;
  wire again = row_ && !more && !xch;
  wire begin_ = again || back || (tick && !more);
  wire cut = pend && (key || diff || begin_ || fl);
  wire cm = cut && kind == 2;
  wire long = pn > 62;
  wire [7:0] c0 = !pend ? 8'd0 : {long ? 6'd63 : pn[5:0], kind == 1, 1'd0};
  wire hasc = cut || key;
  wire cl = cut && long;
  wire [23:0] mapb = {6'd0, dg, 1'd1};
  // P: the place of this clock's bytes in the word being filled (fill <= WB)
  wire [4:0] pl = smk[0] ? 5'd0 : fill;
  wire [5:0] nf = {1'b0, pl} + {1'b0, sn};
  wire full = nf >= 27 && !smk[0];
  wire [5:0] nl = !on ? 6'd0 : (full ? nf - 6'd27 : nf);
  wire [431:0] sw = {216'd0, sq[215:0]};
  wire [431:0] r_1 = pl[0] ? {sw[423:0], 8'd0} : sw;
  wire [431:0] r_2 = pl[1] ? {r_1[415:0], 16'd0} : r_1;
  wire [431:0] r_3 = pl[2] ? {r_2[399:0], 32'd0} : r_2;
  wire [431:0] r_4 = pl[3] ? {r_3[367:0], 64'd0} : r_3;
  integer i;
  always @(posedge ck) begin
    ra <= r;
    for (i = 0; i < 17; i = i + 1) da[i] <= r[8*i +: 8] != p[8*i +: 8];
    va <= v && on;
    ta <= !v && on && gc == 255;
    fa <= fin && on;
    ca <= cyc;
    // B
    rb <= ra;
    db <= da;
    chb <= da != 0;
    vb <= va && on;
    tb <= ta && on;
    fb <= fa && on;
    cb <= ca;
    ha[0] <= r[0] ^ r[9] ^ r[18] ^ r[27] ^ r[36] ^ r[45] ^ r[54] ^ r[63] ^ r[72] ^ r[81] ^ r[90] ^ r[99] ^ r[108] ^ r[117] ^ r[126] ^ r[135];
    for (i = 0; i < 8; i = i + 1) ha[i+1] <= r[i+1] ^ r[i+10] ^ r[i+19] ^ r[i+28] ^ r[i+37] ^ r[i+46] ^ r[i+55] ^ r[i+64] ^ r[i+73] ^ r[i+82] ^ r[i+91] ^ r[i+100] ^ r[i+109] ^ r[i+118] ^ r[i+127];
    kb <= ka;
    tq <= tab[ha];
    hq <= hist[at[8:0]];
    re <= rb;
    rf <= re;
    rg <= rf;
    de <= db;
    df <= de;
    dg <= df;
    ke <= far;
    kf <= ke;
    kg <= kf;
    ce <= cb;
    cf <= ce;
    cg <= cf;
    se <= on ? {fb, tb, vb, chb} : 4'd0;
    sf <= on ? se : 4'd0;
    sg <= on ? sf : 4'd0;
    for (i = 0; i < 17; i = i + 1) ne[i] <= hq[8*i +: 8] != re[8*i +: 8];
    eg <= ne == 0;
    // (a byte that is not there must read 0)
    for (i = 0; i < 4; i = i + 1) begin
      b[8*i +: 8] <= key ? cg[8*i +: 8] : 8'd0;
      bv[i] <= key;
    end
    b[39:32] <= cm ? 8'd2 : 8'd0;
    b[47:40] <= cm ? pd[7:0] : 8'd0;
    b[55:48] <= cm ? pd[15:8] : 8'd0;
    bv[4] <= cm;
    bv[5] <= cm;
    bv[6] <= cm;
    b[63:56] <= hasc ? c0 : 8'd0;
    bv[7] <= hasc;
    b[71:64] <= cl ? pn[7:0] : 8'd0;
    bv[8] <= cl;
    b[79:72] <= cl ? pn[15:8] : 8'd0;
    bv[9] <= cl;
    for (i = 0; i < 3; i = i + 1) begin
      b[8*i+80 +: 8] <= diff ? mapb[8*i +: 8] : 8'd0;
      bv[i+10] <= diff;
    end
    for (i = 0; i < 17; i = i + 1) begin
      b[8*i+104 +: 8] <= key || (diff && dg[i]) ? rg[8*i +: 8] : 8'd0;
      bv[i+13] <= key || (diff && dg[i]);
    end
    mk <= key && begun;
    // the end: a clock behind the last token
    fe <= fl && on;
    me <= fe && on;
    fill <= nl[4:0];
    tk <= pl[4] ? {r_4[303:0], 128'd0} : r_4;
    wr <= full && on;
    left <= smk[0] && on;
    en <= smk[1] && on;
    some <= fill != 0;
  end

  always @(posedge ck) begin
    if (va) begin
      ka <= ka + 1'b1;
      hist[ka[8:0]] <= ra;
      tab[ha] <= ka;
    end
  end

  wire [15:0] dc = kb - tq;

  wire hot = pend && kind == 2;
  always @(posedge ck) if (vb && !hot && dc >= 2 && dc <= 510) far <= dc;

  wire xf = sg[3];

  always @(posedge ck) begin
    if (!near) gone <= 0;
    if (!on) begin
      begun <= 0;
      pend <= 0;
      gone <= 0;
      over <= 0;
      fl <= 0;
    end else begin
      if (key) begin
        begun <= 1;
        gone <= begun;
        bn <= 1;
      end
      if (row_ && bn < 512) bn <= bn + 1'b1;
      if (key || diff || fl) pend <= 0;
      if (more) pn <= pn + 1'b1;
      if (begin_) begin
        pend <= 1;
        pn <= 1;
        pd <= kg;
        kind <= again ? 2'd0 : (tick ? 2'd1 : 2'd2);
      end
      if (xf) fl <= 1;
      if (fl) begin
        fl <= 0;
        over <= 1;
      end
    end
  end

  // the squeeze
  trace_squeeze_b16 z (
    .ck(ck),
    .b(b),
    .v(bv),
    .t({me, mk}),
    .o(sq),
    .n(sn),
    .ot(smk)
  );

  // Q: the word
  wire [431:0] ac = {216'd0, acc};
  wire w = on && (wr || ((left || en) && some));
  assign we = w;
  assign wa = {blk, bp};
  wire [431:0] m = ac | tk;
  assign wd = wr ? m[215:0] : acc;
  wire [15:0] used = {{(19-AW){1'b0}}, bp} + {15'b0, w};

  integer i_1;
  always @(posedge ck) begin
    near <= bp >= (BW-16);
    if (!on) begin
      acc <= 0;
      bp <= 0;
      blk <= 0;
      wrap <= 0;
      done <= 0;
    end else begin
      if (left) begin
        acc <= tk[215:0];
        bp <= 0;
        near <= 0;
        blk <= blk + 1'b1;
        if (blk == 7) wrap <= 1;
      end else begin
        acc <= wr ? m[431:216] : m[215:0];
        if (w) bp <= bp + 1'b1;
      end
      if (left || en) begin
        for (i_1 = 0; i_1 < 8; i_1 = i_1 + 1) if (blk == i_1) dir[16*i_1 +: 16] <= used;
      end
      if (en) done <= 1;
    end
  end
endmodule

// on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
// Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
module trace_delta_b32 #(
  parameter AW = 10
) (
  input  wire ck,
  input  wire on,
  input  wire [255:0] row,
  input  wire v,
  input  wire fin,
  input  wire [31:0] cyc,
  output wire we,
  output wire [AW-1:0] wa,
  output wire [351:0] wd,
  output reg  left,
  output reg  done,
  output reg  [127:0] dir,
  output reg  [2:0] blk,
  output reg  wrap
);
  localparam BW = (1 << (AW-3));   // words of a block
  // few words left in the block
  reg  near;
  reg  [7:0] gc;
  reg  [263:0] p, ra;
  reg  [32:0] da;
  reg  va, ta, fa;
  reg  [31:0] ca;
  reg  [263:0] rb;
  reg  [32:0] db;
  reg  chb, vb, tb, fb;
  reg  [31:0] cb;
  reg  [15:0] ka, kb;
  reg  [8:0] ha;
  reg  [15:0] tq, far;
  reg  [263:0] re, rf, rg, hq;
  reg  [32:0] ne;
  reg  eg;
  reg  [32:0] de, df, dg;
  reg  [15:0] ke, kf, kg;
  reg  [31:0] ce, cf, cg;
  reg  [3:0] se, sf, sg;
  reg  begun, pend;
  reg  [1:0] kind;
  reg  [15:0] pn, pd;
  reg  gone, over, fl;
  // records of the block so far, HIST at most
  reg  [15:0] bn;
  reg  [383:0] b;
  reg  [47:0] bv;
  reg  mk, me, fe;
  wire [383:0] sq;
  wire [5:0] sn;
  wire [1:0] smk;
  reg  [5:0] fill;
  reg  [703:0] tk;
  reg  wr, en, some;
  reg  [351:0] acc;
  reg  [AW-4:0] bp;
  (* ram_style = "block" *) reg [263:0] hist [0:511];
  (* ram_style = "block" *) reg [15:0] tab [0:511];
  // A: the record, and its bytes that differ from the record before
  wire [263:0] r = {row, gc};

  always @(posedge ck) begin
    if (v || !on) gc <= 0;
    else gc <= gc + 1'b1;
  end

  always @(posedge ck) if (v) p <= r;

  wire [15:0] at = kb - far;
  wire xv = sg[1];
  wire key = xv && (!begun || (near && !gone));
  wire row_ = xv && !key;
  wire room = pn != 65535;
  wire xch = sg[0];
  wire xt = sg[2];
  wire tick = xt && begun && !fl && !over;
  wire more = pend && room && ((row_ && ((kind == 0 && !xch) || (kind == 2 && eg && kg == pd))) || (tick && kind == 1));
  wire back = row_ && !more && xch && eg && kg <= bn && kg != 0;
  wire diff = row_ && !more && xch && !back;
  wire again = row_ && !more && !xch;
  wire begin_ = again || back || (tick && !more);
  wire cut = pend && (key || diff || begin_ || fl);
  wire cm = cut && kind == 2;
  wire long = pn > 62;
  wire [7:0] c0 = !pend ? 8'd0 : {long ? 6'd63 : pn[5:0], kind == 1, 1'd0};
  wire hasc = cut || key;
  wire cl = cut && long;
  wire [39:0] mapb = {6'd0, dg, 1'd1};
  // P: the place of this clock's bytes in the word being filled (fill <= WB)
  wire [5:0] pl = smk[0] ? 6'd0 : fill;
  wire [6:0] nf = {1'b0, pl} + {1'b0, sn};
  wire full = nf >= 44 && !smk[0];
  wire [6:0] nl = !on ? 7'd0 : (full ? nf - 7'd44 : nf);
  wire [703:0] sw = {352'd0, sq[351:0]};
  wire [703:0] r_1 = pl[0] ? {sw[695:0], 8'd0} : sw;
  wire [703:0] r_2 = pl[1] ? {r_1[687:0], 16'd0} : r_1;
  wire [703:0] r_3 = pl[2] ? {r_2[671:0], 32'd0} : r_2;
  wire [703:0] r_4 = pl[3] ? {r_3[639:0], 64'd0} : r_3;
  wire [703:0] r_5 = pl[4] ? {r_4[575:0], 128'd0} : r_4;
  integer i;
  always @(posedge ck) begin
    ra <= r;
    for (i = 0; i < 33; i = i + 1) da[i] <= r[8*i +: 8] != p[8*i +: 8];
    va <= v && on;
    ta <= !v && on && gc == 255;
    fa <= fin && on;
    ca <= cyc;
    // B
    rb <= ra;
    db <= da;
    chb <= da != 0;
    vb <= va && on;
    tb <= ta && on;
    fb <= fa && on;
    cb <= ca;
    ha[0] <= r[0] ^ r[9] ^ r[18] ^ r[27] ^ r[36] ^ r[45] ^ r[54] ^ r[63] ^ r[72] ^ r[81] ^ r[90] ^ r[99] ^ r[108] ^ r[117] ^ r[126] ^ r[135] ^ r[144] ^ r[153] ^ r[162] ^ r[171] ^ r[180] ^ r[189] ^ r[198] ^ r[207] ^ r[216] ^ r[225] ^ r[234] ^ r[243] ^ r[252] ^ r[261];
    ha[1] <= r[1] ^ r[10] ^ r[19] ^ r[28] ^ r[37] ^ r[46] ^ r[55] ^ r[64] ^ r[73] ^ r[82] ^ r[91] ^ r[100] ^ r[109] ^ r[118] ^ r[127] ^ r[136] ^ r[145] ^ r[154] ^ r[163] ^ r[172] ^ r[181] ^ r[190] ^ r[199] ^ r[208] ^ r[217] ^ r[226] ^ r[235] ^ r[244] ^ r[253] ^ r[262];
    ha[2] <= r[2] ^ r[11] ^ r[20] ^ r[29] ^ r[38] ^ r[47] ^ r[56] ^ r[65] ^ r[74] ^ r[83] ^ r[92] ^ r[101] ^ r[110] ^ r[119] ^ r[128] ^ r[137] ^ r[146] ^ r[155] ^ r[164] ^ r[173] ^ r[182] ^ r[191] ^ r[200] ^ r[209] ^ r[218] ^ r[227] ^ r[236] ^ r[245] ^ r[254] ^ r[263];
    for (i = 0; i < 6; i = i + 1) ha[i+3] <= r[i+3] ^ r[i+12] ^ r[i+21] ^ r[i+30] ^ r[i+39] ^ r[i+48] ^ r[i+57] ^ r[i+66] ^ r[i+75] ^ r[i+84] ^ r[i+93] ^ r[i+102] ^ r[i+111] ^ r[i+120] ^ r[i+129] ^ r[i+138] ^ r[i+147] ^ r[i+156] ^ r[i+165] ^ r[i+174] ^ r[i+183] ^ r[i+192] ^ r[i+201] ^ r[i+210] ^ r[i+219] ^ r[i+228] ^ r[i+237] ^ r[i+246] ^ r[i+255];
    kb <= ka;
    tq <= tab[ha];
    hq <= hist[at[8:0]];
    re <= rb;
    rf <= re;
    rg <= rf;
    de <= db;
    df <= de;
    dg <= df;
    ke <= far;
    kf <= ke;
    kg <= kf;
    ce <= cb;
    cf <= ce;
    cg <= cf;
    se <= on ? {fb, tb, vb, chb} : 4'd0;
    sf <= on ? se : 4'd0;
    sg <= on ? sf : 4'd0;
    for (i = 0; i < 33; i = i + 1) ne[i] <= hq[8*i +: 8] != re[8*i +: 8];
    eg <= ne == 0;
    // (a byte that is not there must read 0)
    for (i = 0; i < 4; i = i + 1) begin
      b[8*i +: 8] <= key ? cg[8*i +: 8] : 8'd0;
      bv[i] <= key;
    end
    b[39:32] <= cm ? 8'd2 : 8'd0;
    b[47:40] <= cm ? pd[7:0] : 8'd0;
    b[55:48] <= cm ? pd[15:8] : 8'd0;
    bv[4] <= cm;
    bv[5] <= cm;
    bv[6] <= cm;
    b[63:56] <= hasc ? c0 : 8'd0;
    bv[7] <= hasc;
    b[71:64] <= cl ? pn[7:0] : 8'd0;
    bv[8] <= cl;
    b[79:72] <= cl ? pn[15:8] : 8'd0;
    bv[9] <= cl;
    for (i = 0; i < 5; i = i + 1) begin
      b[8*i+80 +: 8] <= diff ? mapb[8*i +: 8] : 8'd0;
      bv[i+10] <= diff;
    end
    for (i = 0; i < 33; i = i + 1) begin
      b[8*i+120 +: 8] <= key || (diff && dg[i]) ? rg[8*i +: 8] : 8'd0;
      bv[i+15] <= key || (diff && dg[i]);
    end
    mk <= key && begun;
    // the end: a clock behind the last token
    fe <= fl && on;
    me <= fe && on;
    fill <= nl[5:0];
    tk <= pl[5] ? {r_5[447:0], 256'd0} : r_5;
    wr <= full && on;
    left <= smk[0] && on;
    en <= smk[1] && on;
    some <= fill != 0;
  end

  always @(posedge ck) begin
    if (va) begin
      ka <= ka + 1'b1;
      hist[ka[8:0]] <= ra;
      tab[ha] <= ka;
    end
  end

  wire [15:0] dc = kb - tq;

  wire hot = pend && kind == 2;
  always @(posedge ck) if (vb && !hot && dc >= 2 && dc <= 510) far <= dc;

  wire xf = sg[3];

  always @(posedge ck) begin
    if (!near) gone <= 0;
    if (!on) begin
      begun <= 0;
      pend <= 0;
      gone <= 0;
      over <= 0;
      fl <= 0;
    end else begin
      if (key) begin
        begun <= 1;
        gone <= begun;
        bn <= 1;
      end
      if (row_ && bn < 512) bn <= bn + 1'b1;
      if (key || diff || fl) pend <= 0;
      if (more) pn <= pn + 1'b1;
      if (begin_) begin
        pend <= 1;
        pn <= 1;
        pd <= kg;
        kind <= again ? 2'd0 : (tick ? 2'd1 : 2'd2);
      end
      if (xf) fl <= 1;
      if (fl) begin
        fl <= 0;
        over <= 1;
      end
    end
  end

  // the squeeze
  trace_squeeze_b32 z (
    .ck(ck),
    .b(b),
    .v(bv),
    .t({me, mk}),
    .o(sq),
    .n(sn),
    .ot(smk)
  );

  // Q: the word
  wire [703:0] ac = {352'd0, acc};
  wire w = on && (wr || ((left || en) && some));
  assign we = w;
  assign wa = {blk, bp};
  wire [703:0] m = ac | tk;
  assign wd = wr ? m[351:0] : acc;
  wire [15:0] used = {{(19-AW){1'b0}}, bp} + {15'b0, w};

  integer i_1;
  always @(posedge ck) begin
    near <= bp >= (BW-17);
    if (!on) begin
      acc <= 0;
      bp <= 0;
      blk <= 0;
      wrap <= 0;
      done <= 0;
    end else begin
      if (left) begin
        acc <= tk[351:0];
        bp <= 0;
        near <= 0;
        blk <= blk + 1'b1;
        if (blk == 7) wrap <= 1;
      end else begin
        acc <= wr ? m[703:352] : m[351:0];
        if (w) bp <= bp + 1'b1;
      end
      if (left || en) begin
        for (i_1 = 0; i_1 < 8; i_1 = i_1 + 1) if (blk == i_1) dir[16*i_1 +: 16] <= used;
      end
      if (en) done <= 1;
    end
  end
endmodule

// the buffer holds the blocks of trace_delta, with row matches over HIST rows.  The capture ends `post` rows after the trigger, or when six blocks have
// been left since: the trigger's own block is always kept.  ext: the rows stored after the trigger, the blocks' lengths
module trace_zcapture #(
  parameter RB = 4,
  parameter DEPTH = 1024,
  parameter AW = 10
) (
  input  wire ck,
  input  wire on,
  input  wire frcd,
  input  wire [31:0] tg,
  input  wire [8*RB-1:0] row,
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
  output wire [8*(RB + 7 + ((RB > 23) ? (RB+9)/8 : 4))-1:0] wd
);
  localparam BW = (1 << (AW-3));   // words of a block
  localparam WB = RB + 7 + ((RB > 23) ? (RB+9)/8 : 4);   // bytes of a RAM word: the most a clock makes
  localparam [AW+1-1:0] K0 = DEPTH;
  localparam [AW+1-1:0] K1 = BW;
  reg  stop;
  reg  [31:0] pst, aft;
  reg  seen;
  reg  [2:0] nl;
  wire left, dn;
  wire [127:0] dir;
  wire [2:0] blk;
  wire wrap;
  wire go = on && !stop;
  wire st = go && v;
  wire enough = (st && ((seen && aft + 1'b1 == pst) || (!seen && hit && pst == 0))) || (seen && nl == 6);
  wire fin = go && (enough || frcd);

  trace_delta #(.RB(RB), .AW(AW)) d (
    .ck(ck),
    .on(on),
    .row(row),
    .v(st),
    .fin(fin),
    .cyc(res_cyc),
    .we(we),
    .wa(wa),
    .wd(wd),
    .left(left),
    .done(dn),
    .dir(dir),
    .blk(blk),
    .wrap(wrap)
  );

  assign ext = {dir, aft};

  always @(posedge ck) begin
    if (!on) begin
      pst <= post;
      busy <= 0;
      stop <= 0;
      done <= 0;
      seen <= 0;
      aft <= 0;
      nl <= 0;
      res_forced <= 0;
      res_trow <= 0;
      res_cyc <= 0;
    end else begin
      busy <= 1;
      if (!busy) res_t0 <= tg;
      if (go) begin
        res_cyc <= res_cyc + 1'b1;
        res_t1 <= tg;
      end
      if (st) begin
        if (seen) aft <= aft + 1'b1;
        else if (hit) seen <= 1;
      end
      if (seen && left && nl != 6) nl <= nl + 1'b1;
      if (fin) begin
        stop <= 1;
        res_forced <= !enough;
      end
      // the oldest block first: the one after the last, once the ring has gone round
      done <= dn;
      res_wp <= wrap ? {blk + 1'b1, {(AW-3){1'b0}}} : {AW{1'b0}};
      res_cnt <= wrap ? K0 : {1'd0, blk, {(AW-3){1'b0}}} + K1;
    end
  end
endmodule

module trace_zram #(
  parameter RB = 4,
  parameter DEPTH = 1024,
  parameter AW = 10
) (
  input  wire ck,
  input  wire we,
  input  wire [AW-1:0] wa,
  input  wire [8*(RB + 7 + ((RB > 23) ? (RB+9)/8 : 4))-1:0] wd,
  input  wire rck,
  input  wire [AW-1:0] ra,
  output reg  [8*(RB + 7 + ((RB > 23) ? (RB+9)/8 : 4))-1:0] q
);
  localparam WB = RB + 7 + ((RB > 23) ? (RB+9)/8 : 4);   // bytes of a RAM word: the most a clock makes
  (* ram_style = "block" *) reg [8*WB-1:0] m [0:DEPTH-1];

  always @(posedge ck) if (we) m[wa] <= wd;

  always @(posedge rck) q <= m[ra];
endmodule

// THE READOUT SIDE: everything in `rck`.  It keeps the settings, speaks the ring's frames and reads the RAM; inputs
// marked async come from the traced side, `res` standing still while `done` is up.
module trace_zport #(
  parameter RB = 4,
  parameter [31:0] ID = 32'd0,
  parameter AW = 10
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
  output reg  [8*(8*RB + 55)-1:0] ocfg,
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
  input  wire [8*(RB + 7 + ((RB > 23) ? (RB+9)/8 : 4))-1:0] q
);
  localparam WB = RB + 7 + ((RB > 23) ? (RB+9)/8 : 4);   // bytes of a RAM word: the most a clock makes
  localparam CB = 8*RB + 55;   // bytes of the trigger's settings
  localparam MR = (WB > 64) ? 1 : 64/WB;   // words in a DATA frame
  localparam SB = ((WB > 39) ? WB : 39) + 1;   // bytes of the sender's shift register
  localparam [7:0] AW_8 = AW;
  localparam [15:0] K1 = 8*RB;
  localparam ERR_UNKNOWN = 1, ERR_ARMED = 2, ERR_EMPTY = 3, ERR_LENGTH = 4;
  localparam OP_INFO = 0, OP_LOAD = 1, OP_ARM = 2, OP_FORCE = 3, OP_DISARM = 4, OP_SEND = 5;
  localparam [7:0] RE_INFO = 8'h10, RE_HEAD = 8'h11, RE_DATA = 8'h12, RE_ERROR = 8'h13;
  localparam [7:0] TRACE_VERSION = 8'd1;
  localparam QB = WB;   // bytes of a RAM word: a row, or with compression what comes of one
  localparam AB = 4;   // bytes of ARM's `post`
  localparam HB = 39;   // bytes of HEAD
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
  reg  [31:0] arg;
  reg  [8*SB-1:0] sh;
  reg  [5:0] n;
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
            arg <= {d0, arg[31:8]};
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
            else if (len != AB) perr <= ERR_LENGTH;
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
              pdata <= arg[31:16] < res_cnt;
              k <= arg[AW+16:16];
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
            sh <= {{(8*SB-92){1'b0}}, done_r, busy_r, oarm, want, 8'd33, AW_8, K1, ID, TRACE_VERSION, RE_INFO, 8'h80};
            n <= 12;
            pinfo <= 0;
          end else if (phead) begin
            sh <= {{(8*SB-312){1'b0}}, ext, res_t1, res_cyc, res_t0, 13'd0, res_wp[AW-1:AW-3], {(15-AW){1'b0}}, res_cnt, 7'd0, res_forced, RE_HEAD, 8'h80};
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
          sh <= {{(8*SB-8*WB){1'b0}}, q};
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

  assign ra = res_wp + k[AW-1:0];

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

module trace_zcore #(
  parameter RB = 4,
  parameter DEPTH = 1024,
  parameter [31:0] ID = 32'd0
) (
  input  wire ck,
  input  wire [8*RB-1:0] row,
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
  localparam AW = $clog2(DEPTH);   // bits of a RAM address
  localparam WB = RB + 7 + ((RB > 23) ? (RB+9)/8 : 4);   // bytes of a RAM word: the most a clock makes
  localparam CB = 8*RB + 55;   // bytes of the trigger's settings
  wire arm, frc;
  wire [31:0] tgr;
  wire [8*CB-1:0] cfg;
  wire [31:0] post;
  wire on, frcd;
  wire [31:0] tg;
  wire [8*RB-1:0] r2;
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
  wire [8*WB-1:0] wd;
  wire [AW-1:0] ra;
  wire [8*WB-1:0] q;

  trace_nano #(.RB(RB)) s (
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

  trace_zcapture #(.RB(RB), .DEPTH(DEPTH), .AW(AW)) c (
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

  trace_zram #(.RB(RB), .DEPTH(DEPTH), .AW(AW)) b (
    .ck(ck),
    .we(we),
    .wa(wa),
    .wd(wd),
    .rck(rck),
    .ra(ra),
    .q(q)
  );

  trace_zport #(.RB(RB), .ID(ID), .AW(AW)) p (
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

// on: armed (low clears everything); v: a row in this clock; fin: the last clock of the capture; cyc: its number.
// Words go to the RAM at we / wa / wd; `left` is 1 when a block is left; done: all is written, dir / blk / wrap stand.
module trace_delta #(
  parameter RB = 4,
  parameter AW = 10
) (
  input  wire ck,
  input  wire on,
  input  wire [8*RB-1:0] row,
  input  wire v,
  input  wire fin,
  input  wire [31:0] cyc,
  output wire we,
  output wire [AW-1:0] wa,
  output wire [8*(RB + 7 + ((RB > 23) ? (RB+9)/8 : 4))-1:0] wd,
  output wire left,
  output wire done,
  output wire [127:0] dir,
  output wire [2:0] blk,
  output wire wrap
);
  localparam WB = RB + 7 + ((RB > 23) ? (RB+9)/8 : 4);   // bytes of a RAM word: the most a clock makes
  generate
    if (RB == 4) begin : b4
      trace_delta_b4 #(.AW(AW)) u (.ck(ck), .on(on), .row(row), .v(v), .fin(fin), .cyc(cyc), .we(we), .wa(wa), .wd(wd), .left(left), .done(done), .dir(dir), .blk(blk), .wrap(wrap));
    end
    else if (RB == 8) begin : b8
      trace_delta_b8 #(.AW(AW)) u (.ck(ck), .on(on), .row(row), .v(v), .fin(fin), .cyc(cyc), .we(we), .wa(wa), .wd(wd), .left(left), .done(done), .dir(dir), .blk(blk), .wrap(wrap));
    end
    else if (RB == 16) begin : b16
      trace_delta_b16 #(.AW(AW)) u (.ck(ck), .on(on), .row(row), .v(v), .fin(fin), .cyc(cyc), .we(we), .wa(wa), .wd(wd), .left(left), .done(done), .dir(dir), .blk(blk), .wrap(wrap));
    end
    else if (RB == 32) begin : b32
      trace_delta_b32 #(.AW(AW)) u (.ck(ck), .on(on), .row(row), .v(v), .fin(fin), .cyc(cyc), .we(we), .wa(wa), .wd(wd), .left(left), .done(done), .dir(dir), .blk(blk), .wrap(wrap));
    end
  endgenerate
endmodule

module trace_zdomain #(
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
  input  wire ri_valid,
  output wire ri_ready,
  input  wire [7:0] ri_data,
  input  wire ri_last,
  output wire ro_valid,
  input  wire ro_ready,
  output wire [7:0] ro_data,
  output wire ro_last
);
  localparam RB = (W <= 32) ? 4 : (W <= 64) ? 8 : (W <= 128) ? 16 : 32;   // bytes of a row as it is kept
  wire [8*RB-1:0] r = row;
  trace_zcore #(.RB(RB), .DEPTH(DEPTH), .ID(ID)) u (
    .ck(ck),
    .row(r),
    .en(en),
    .trig(trig),
    .rck(rck),
    .rrst(rrst),
    .ri_valid(ri_valid),
    .ri_ready(ri_ready),
    .ri_data(ri_data),
    .ri_last(ri_last),
    .ro_valid(ro_valid),
    .ro_ready(ro_ready),
    .ro_data(ro_data),
    .ro_last(ro_last)
  );
  generate if (W > 256) begin : too_wide
    trace_zdomain_W_is_at_most_256 refused ();
  end endgenerate
endmodule
/* verilator lint_on DECLFILENAME */
/* verilator lint_on WIDTH */
/* verilator lint_on UNUSED */
