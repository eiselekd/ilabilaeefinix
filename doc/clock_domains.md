# Several clock domains

A design often has several clocks, and the question is what happens in one of them around an event in another. This text
explains how the trace handles that: one unit per clock, one ring that reads them all, one time axis in the result.

## One unit per clock

A signal can only be sampled reliably in its own clock. So each clock domain gets a trace unit of its own, with its own buffer,
trigger and depth:

```
   clock ca  signals --> [ unit a | buffer ] --+
                                               |  ring, clock rck
   clock cb  signals --> [ unit b | buffer ] --+------> UART --> PC
```

A unit has two sides. `ck` is the clock of the traced signals: sampling, trigger and writing the buffer run in it, one row every
clock. `rck` is the readout clock: commands and reading run in it, and it is the same for all units. Every clock may have any
frequency and phase; `rck` may be one of the traced clocks or one of its own.

## The ring

The units are joined like beads: the host's bytes enter the first unit, go on to the next, and come out of the last one.

```
   trace_uart cmd --> a --> b --> trace_uart rsp
```

Each command has a counter in front that says how many units to pass. A unit counts it down; the one that finds 0 takes the
command. Answers get the number of units they have passed on the way out, so the host knows who has sent them. Nothing has to
be numbered by hand: a third domain is one more unit in the chain. The answers of several units are interleaved, one whole frame
at a time, so a full buffer in one domain does not block the others for long.

In Verilog the chain is wired by hand, each unit's `ro_*` to the next one's `ri_*`. See `verilog/examples/two_domains_uart.v`.

## How the data gets from one clock to the other

Passing a changing 100-bit row between two clocks would need care for every row. The units avoid it: **the buffer itself is the
crossing.** It is a block RAM with two clocks, written in `ck` and read in `rck`, and it is read only after the capture has
ended, when nothing in it changes any more.

What remains are a few single bits, each through two flip-flops (`*_sync0` is the first):

| signal | from | to | meaning |
|---|---|---|---|
| arm | rck | ck | start |
| force | rck | ck | stop now |
| busy | ck | rck | the unit has started |
| done | ck | rck | the capture has ended, the buffer stands still |

The trigger's settings go over as they are, because they only change while the unit is not armed. The results (how many rows,
where the trigger is) stand still from before `done` until the next start. A new capture begins only when `busy` and `done` have
gone back to 0.

The trace takes **no reset** from the traced domain. A reset of the design during a capture is recorded like everything else.

## One time axis

Each unit counts the clocks of its own domain, which says nothing about the others. The common measure is a counter in `rck`
that all units see. It crosses into each domain in Gray code: from one value to the next only one bit changes, so a sample taken
at any moment is either the old or the new value, never a mixture.

Each unit notes this time twice: at its first clock and at its last, with the number of its own clocks between them. From that
the host calculates

    clock period = (last time - first time) / number of clocks
    time of a row = last time - (clocks from the row to the end) x period

So the tool also measures each domain's frequency, and it writes all domains into one VCD file with a common axis.

**How exact is it?** Within a domain the distance of two rows is exact, a whole number of clocks. Between two domains the
position is good to about one period of `rck` plus a few clocks of the domain. Enough to see what belongs together; not enough to
measure a phase.

## Triggers across domains

Each unit has its own trigger and stops by itself. The units are also armed one after the other, over a UART some ten
milliseconds apart. Two conditions of their own therefore usually give two captures of different moments.

To see **the same moment** in both, give both units the same event on their `trig` input. In the domain where it happens this is
a pulse. It must not be wired to the other clock directly: a short pulse can be missed there. Send it as a level that toggles:

```verilog
// clock ca: the event
reg event_a = 0, toggle = 0;
always @(posedge ca) begin event_a <= my_condition; if (event_a) toggle <= !toggle; end

// clock cb: an edge of the toggle is the event
reg t0 = 0, t1 = 0, t2 = 0, event_b = 0;
always @(posedge cb) begin t0 <= toggle; t1 <= t0; t2 <= t1; event_b <= t1 ^ t2; end

// trace_domain a ( ... .trig(event_a) ... );     trace_domain b ( ... .trig(event_b) ... );
```

Start the capture without `--when`; then `trig` alone decides:

```
$ host/trace_host.py --serial /dev/ttyUSB1:115200 -m two.json capture --post slow=500 --post fast=900 --vcd out.vcd
slow: 1024 rows, trigger at row 523, clock 30.000 MHz
fast: 12003 rows, trigger at row 11102, 1.0 x the buffer's bits, clock 50.000 MHz
```

![The event in both domains, in GTKWave](two_domains.png)

Two events closer together than the arming takes can still hit the units one event apart; then capture again.

Measured on an Arty A7-100T with counters at 30 and 50 MHz and the readout at 70 MHz: in three captures the event stood 110 to
124 ns later in the fast domain than in the slow one. Most of that is real, the way of the toggle through four flip-flops of the
50 MHz clock; the rest is the uncertainty above.

## Choosing depth

The same depth lasts for different times: 1024 rows are 34 microseconds at 30 MHz and 20 at 50 MHz. `DEPTH` is set per unit, and
`trace_domain` and `trace_zdomain` may be mixed on one ring. Connect `en` in a domain where only some clocks matter;
`trace_zdomain` counts the others, so its times stay right, `trace_domain` does not.

## If a clock stands still

The ring runs in `rck`, so it goes on working, and the other units can be read. The unit whose clock stands cannot start or
finish a capture; leave it out with `--only a,b`.

## Timing constraints

The tools must not time the crossings like paths within one clock, and must not ignore them either: the bits of the Gray code may
not be spread over more than one step. A maximum delay of the shorter of the two periods does both. For Vivado, in both directions
between every two clocks of the trace:

```tcl
set_max_delay -datapath_only -from [get_clocks ca] -to [get_clocks rck] 10.0     ;# ns: the shorter of the two periods
set_max_delay -datapath_only -from [get_clocks rck] -to [get_clocks ca] 10.0
```

This matters most when the clocks come from the same PLL or MMCM: Vivado then takes them for related and reports timing
violations on paths that are none.
