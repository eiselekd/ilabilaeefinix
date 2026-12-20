// SPDX-License-Identifier: BSD-2-Clause  Copyright (c) 2026, Konrad Eisele
// burst.v -- state-based tracing: only the rows from A up to B are kept; the trigger is C in the sixth such burst.
// match 0: low=0x10
// match 1: low=0x1f
// match 2: low=0x1c
// count 5
module trigger(input ck, input [3:0] m, input x, input z, output trig, output store, output ld, output dec);
  reg in = 0, run = 0;                    // in a burst; a burst has been seen, the counter runs
  always @(posedge ck) begin
    in  <= m[0] | in & ~m[1];
    run <= run | m[0];
  end
  assign store = m[0] | in;
  assign ld    = ~run;
  assign dec   = in & m[1];               // one burst less to go
  assign trig  = in & m[2] & z;
endmodule
