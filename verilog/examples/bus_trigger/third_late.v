// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// third_late.v -- trigger on the third request to address 0x10 that has had no answer for 10 clocks.
//
// noanswer.v with a register of its own: `late` finds such a request, `n` counts them with an adder.  Two flip-flops hold n,
// one `waiting`; the unit's counter times the 10 clocks.
// match 0: valid=1 addr=0x10
// match 1: ready=1
// count 9
module trigger(input ck, input [3:0] m, input x, input z,
               output trig, output store, output ld, output dec);
  reg       waiting = 0;
  reg [1:0] n = 0;                        // late requests so far
  wire      late = waiting && z && !m[1];

  always @(posedge ck) begin
    waiting <= waiting ? !(m[1] || z) : m[0] && !m[1];
    if (late) n <= n + 1;
  end

  assign ld    = !waiting;
  assign dec   = waiting;
  assign trig  = late && n == 2;
  assign store = 1;
endmodule
