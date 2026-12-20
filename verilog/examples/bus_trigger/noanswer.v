// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// noanswer.v -- trigger when a request to address 0x10 has had no answer for 10 clocks.
//
// The same as after10.v, but the answer (`m[1]`) ends the waiting, so only the late ones trigger.
// match 0: valid=1 addr=0x10
// match 1: ready=1
// count 9
module trigger(input ck, input [3:0] m, input x, input z,
               output trig, output store, output ld, output dec);
  reg waiting = 0;
  always @(posedge ck) waiting <= waiting ? !(m[1] || z) : m[0] && !m[1];

  assign ld    = !waiting;
  assign dec   = waiting;
  assign trig  = waiting && z && !m[1];
  assign store = 1;
endmodule
