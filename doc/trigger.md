# The loaded trigger: an FPGA in the FPGA

A trace buffer needs to know two things about each row: is this the moment I am looking for, and is this row worth
keeping? Wiring the answer into the design costs a new build for each new question. `trace_zdomain`, and `trace_domain` with
`TRIGGER` = 1, instead contain a very small FPGA of their own. The question is written in Verilog, compiled to 420 bits in seconds, and sent over the same UART
that reads the trace. The host FPGA's bitstream does not change.

## The way of a row

```
            +-- match 0 --+
            +-- match 1 --+  m[3:0]
 row ---+---+-- match 2 --+-------->+-------------+  trig    "this row is the trigger"
        |   +-- match 3 --+         |             |-------->
        |                           |    nano     |  store   "keep this row"
        |   trig input ---- x ----->|    FPGA     |-------->
        |                           |             |  ld, dec
        |                     z --->|             |-----+
        |                     |     +-------------+     |
        |                     +------ 16-bit counter <--+
        |
        +------ the row, delayed by as many clocks ---------> buffer
```

- **Matches.** Each compares the whole row with a value under a mask: `m[k] = ((row ^ value) & mask) == 0`. Wide compares
  are done here because they would eat up the nano FPGA.
- **Nano FPGA.** Sees the four match bits, the unit's `trig` input `x` and the counter's zero flag `z`. It combines them and
  remembers state.
- **Counter.** `ld` loads it with a number from the host, `dec` counts down, `z` is 1 at zero. It is outside because
  counting with LUTs is expensive as well.
- **Delay.** The answer comes a fixed number of clocks after the row, so the row waits as long. The trigger therefore
  marks the very row that caused it.

Each row that `en` lets through is one step of the machine. While the unit is not armed, the flip-flops are 0 and the
counter is loaded, so every capture starts from the same state.

## What makes it an FPGA

An FPGA is three things: small tables that can compute any function, flip-flops, and switches that decide what is connected
to what. All three are set by memory bits, the configuration. The host FPGA is built that way in silicon. The nano FPGA is
built that way again, as ordinary logic in the host's LUTs and flip-flops.

**A LUT4** is a 16-bit memory read by four wires. The four inputs form a number from 0 to 15, and the output is that bit of
the table. The table `8888` gives "A and B", `eeee` gives "A or B", `5555` gives "not A". The hardware is always the same 16:1
multiplexer; only the table changes:

```verilog
wire [15:0] table;            // 16 configuration bits
assign out = table[{d, c, b, a}];
```

**The routing** is a multiplexer in front of every LUT input. A few configuration bits choose its source:

```verilog
wire [3:0] choice;            // 4 configuration bits
assign a = sources[choice];   // 0 = constant 0, 1..4 = m[0..3], 5 = x, 6 = z, 7..10 = the flip-flops
```

**The configuration** is a shift register. The host pushes it in byte by byte while the unit is not armed.

### The fabric

```
 m[3:0], x, z ---+---------------------+-------------------+
                 |                     |                   |
                 v                     v                   v
            first column          second column         outputs
            8 x LUT4  ----------> 4 x LUT4 + FF ------> trig, store
                 |                     |                   ^
                 +---------------------|------------------>+-> ld, dec (no second column)
                 ^                     |                   ^
                 +---- q[3:0] ---------+-------------------+
```

| | number | choices of each multiplexer | configuration bits |
|---|---|---|---|
| first column, LUT4 | 8 | inputs, flip-flops | 8 x (16 + 4 x 4) = 256 |
| second column, LUT4 with flip-flop | 4 | the same and the first column | 4 x (16 + 4 x 5) = 144 |
| outputs | 4 | the same and a constant 1; `trig` and `store` also the second column | 4 x 5 = 20 |
| | | | **420** |

### How it differs from a real one

| | a real FPGA | the nano FPGA |
|---|---|---|
| size | thousands to millions of LUTs | 12 LUT4, 4 flip-flops |
| routing | wire segments and switch boxes, many hops | one multiplexer from any source to any input |
| clock | many, routed | the traced clock, fixed |
| speed | depends on the loaded design | the same for every configuration |
| combinational loops | possible | impossible by construction |

The last two belong together. A LUT reaches only the column behind it and the outputs, never its own column or an earlier
one. Only flip-flops go back. So the longest path is known when the host FPGA is built, its timing analysis covers every
trigger that will ever be loaded, and no trigger can be "too slow".

The price: on an Arty A7-100T a unit with it runs at up to about 124 MHz, and the nano FPGA takes some hundred LUTs of the
host for its 12. It is in the file `trace_nano.v`. With it, a `trace_domain` for 32 signals takes about 930 LUTs and 1340 flip-flops
instead of 460 and 750; a `trace_zdomain`, which also compresses, about 2800 and 3100.

## A first example: an answer that comes too late

The design `verilog/examples/bus_trigger` has a bus on which the addresses 0x00 to 0x1f are read in turn. A request consists of
`valid` and `addr`, and the slave answers 3 clocks later with `ready` and `data`. About once per second the answer of the status
register at address 0x10 takes 14 clocks instead. We want to see this moment, and what happened before it.

A comparison can only tell that there is a request to 0x10, which happens all the time. The trigger has to remember the request and
to measure the time:

```verilog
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
```

`waiting` is the memory. As long as it is 0, `ld` keeps the counter at 9. It becomes 1 in the clock after the request, and then `dec`
decrements the counter at each clock. The answer, `m[1]`, ends the waiting. If it does not come, the counter reaches 0, `z` is set
and the trigger fires:

| clock | `valid` | `ready` | `waiting` | counter | |
|---|---|---|---|---|---|
| 0 | 1 | 0 | 0 | 9 | the request: `m[0]` is 1 |
| 1 | 1 | 0 | 1 | 9 | |
| 2 | 1 | 0 | 1 | 8 | |
| ... | | | | | a normal answer at clock 3 sets `waiting` back to 0 |
| 10 | 1 | 0 | 1 | 0 | `z` is 1: **the trigger** |
| 14 | 1 | 1 | | | the late answer |

![The late answer, captured on an Arty A7-100T](bus_trigger.png)

The trigger comes exactly 10 clocks after the request because the counter is loaded with 9: one clock passes before `waiting` is set.

If the capture is started in the middle of such a request, the clocks are counted from the start of the capture, since the trigger has
not seen the beginning of the request.

If the condition is "10 clocks after the request, whatever happens", the answer is simply left out. This is `after10.v`.

`third_late.v` goes one step further and ignores the first two late answers. It counts them with a register and an adder, as in any
other Verilog code:

```verilog
  reg [1:0] n = 0;
  wire      late = waiting && z && !m[1];
  always @(posedge ck) if (late) n <= n + 1;
  assign trig = late && n == 2;
```

This trigger needs 7 of the 12 lookup tables and 3 of the 4 flip-flops.

## An example, down to the bits

`verilog/examples/burst.v`: keep only the rows from A up to B, and trigger on C in the sixth such burst.

```verilog
// match 0: low=0x10
// match 1: low=0x1f
// match 2: low=0x1c
// count 5
module trigger(input ck, input [3:0] m, input x, input z,
               output trig, output store, output ld, output dec);
  reg in = 0, run = 0;
  always @(posedge ck) begin
    in  <= m[0] | in & ~m[1];
    run <= run | m[0];
  end
  assign store = m[0] | in;
  assign ld    = ~run;
  assign dec   = in & m[1];
  assign trig  = in & m[2] & z;
endmodule
```

The comments set the matches and the counter; the module is the machine. `host/trigger.py` makes this of it:

| LUT | table | inputs (choice) | computes | goes to |
|---|---|---|---|---|
| first 0 | `8888` | `in` (8), `m[1]` (2) | `in & m[1]` | `dec` |
| first 1 | `5555` | `run` (7) | `~run` | `ld` |
| first 2 | `eeee` | `m[0]` (1), `in` (8) | `m[0] \| in` | `store` |
| first 3 | `8080` | `in` (8), `m[2]` (3), `z` (6) | `in & m[2] & z` | `trig` |
| second 0 | `eeee` | `run` (7), `m[0]` (1) | `run \| m[0]` | flip-flop `run` |
| second 1 | `f4f4` | `m[1]` (2), `in` (8), `m[0]` (1) | `m[0] \| in & ~m[1]` | flip-flop `in` |

Six of twelve LUTs, two of four flip-flops. The outputs' multiplexers choose LUT "first 3" for `trig` (14), "first 2" for
`store` (13), "first 1" for `ld` (12) and "first 0" for `dec` (11).

With a counter of 8 bits as the traced signal `low`, the machine does this:

| row | `in`, `run` before it | what happens |
|---|---|---|
| `0x0f` | 0, 0 | not kept; `ld` holds the counter at 5 |
| `0x10` | 0, 0 | A: kept, a burst begins |
| `0x1c` | 1, 1 | C: kept; the counter is not 0, no trigger |
| `0x1f` | 1, 1 | B: kept, the burst ends, the counter goes down by one |
| `0x20` | 0, 1 | not kept |
| `0x1c` of the sixth burst | 1, 1 | C with the counter at 0: **the trigger** |

This is state-based tracing: the state decides row by row what goes into the buffer. The buffer counts the clocks without a
row, so the times in the VCD stay right.

## From Verilog to the running trigger

1. **yosys** turns the module into LUT4 and flip-flops.
2. **The placer** in `trigger.py` gives each LUT a place: those that feed another LUT, or `ld` and `dec`, in the first
   column, those in front of a flip-flop in the second. Every multiplexer sees every source it may use, so there is
   nothing left to route: the choice is the source's number.
3. **The bits** are put in order: for each LUT its table and its four choices, then the outputs' choices.
4. **The host** sends LOAD: four values and masks, the counter's number, the 420 bits. For a 32-bit row that is 87 bytes, about
   8 ms at 115200 baud.
5. **ARM** starts the machine.

```
host/trace_host.py --serial /dev/ttyUSB1:115200 -m my.json capture --trigger core=verilog/examples/burst.v --vcd out.vcd
```

The fabric uses the cell types of Gowin FPGAs. Described to the open Gowin tools as a chip of its own, the sample triggers
placed this way come out of nextpnr and `gowin_pack` with the same configuration.

## What fits

Expressions over the matches, edges, A then B then C then D, the Nth time, A then B within N clocks, a request without its
answer for N clocks, a signal held for N clocks, broken handshakes, and state machines that store something else in each state.

What does not fit, the tool refuses with the reason:

- more than 4 flip-flops, or 12 LUT4;
- more than two LUTs one behind the other;
- `ld` or `dec` depending on more than four of: matches, `x`, `z`, flip-flops. The counter answers within the same clock, so
  this path has to stay short;
- another clock than `ck`, latches, memories.

The four flip-flops are the limit which is met first. The following table shows what the compiler accepts. The lookup tables include the
comparison which makes the trigger:

| in the trigger's Verilog | lookup tables | |
|---|---|---|
| 4 bit counter, `n <= n + 1` | 6 | 7 with a clear |
| 4 bit counter which goes up and down | 7 | for example requests without an answer |
| 4 bit adder, `n <= n + m` | 7 | adds the number given by the four matches |
| 4 bit shift register | 5 | a condition four times in a row |
| timing with the 16 bit counter, plus a 2 bit counter | 7 | `third_late.v`, also with a clear |
| timing with the 16 bit counter, plus a 3 bit counter | - | does not fit: too many tables one behind the other |
| 10 bit shift register | - | does not fit: 10 flip-flops |

To wait for a number of clocks the 16 bit counter beside the fabric should be used. It does not need any flip-flop of the fabric and
counts up to 65535, whereas a shift register would need one flip-flop per clock.

A compare against another value needs one of the four matches. Less-than and greater-than are not there, only equal under a
mask.
