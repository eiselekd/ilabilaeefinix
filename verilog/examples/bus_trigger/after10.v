// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// after10.v -- trigger 10 clocks after a request to address 0x10, whatever the answer does.
//
// `m[0]` is the comparison below, done beside the nano FPGA.  `waiting` remembers that it has been true.  As long as it has
// not, `ld` keeps the counter at 9; then `dec` counts down, one a clock, and `z` tells that it has arrived at 0:
//     clock 0 the request, clock 1 the counter is 9, clock 10 it is 0
// match 0: valid=1 addr=0x10
// count 9
module trigger(input ck, input [3:0] m, input x, input z,
               output trig, output store, output ld, output dec);
  reg waiting = 0;
  always @(posedge ck) waiting <= waiting ? !z : m[0];

  assign ld    = !waiting;
  assign dec   = waiting;
  assign trig  = waiting && z;
  assign store = 1;                       // keep every clock
endmodule
