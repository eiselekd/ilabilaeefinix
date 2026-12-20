# ilabilaeefinix

A vendor-free logic analyser for FPGAs, in plain Verilog. Each clock domain gets one trace unit; the units hang on one
byte-wide ring, which ends in a UART (or any byte stream); a Python program on the host arms them, loads triggers and writes
VCD or CSV.

## Example

Record `enable`, a 32-bit `counter` and `signal0` around the moment the counter reaches 0x40000.

**In the design**, with `verilog/rtl/trace_domain.v` and `verilog/rtl/trace_uart.v`: the signals go side by side into `row`.

```verilog
  wire [1:0] v, r, l;  wire [7:0] d0, d1;            // the ring: host -> t0 -> host

  trace_domain #(.W(34), .DEPTH(1024), .ID(32'd1)) t0 (
    .ck(clk), .row({signal0, counter, enable}), .en(1'b1), .trig(1'b1),
    .rck(clk), .rrst(rst),
    .ri_valid(v[0]), .ri_ready(r[0]), .ri_data(d0), .ri_last(l[0]),
    .ro_valid(v[1]), .ro_ready(r[1]), .ro_data(d1), .ro_last(l[1]));

  trace_uart #(.DIV(DIV)) host (
    .rck(clk), .rrst(rst), .rxd(uart_rx), .txd(uart_tx),
    .cmd_valid(v[0]), .cmd_ready(r[0]), .cmd_data(d0), .cmd_last(l[0]),
    .rsp_valid(v[1]), .rsp_ready(r[1]), .rsp_data(d1), .rsp_last(l[1]));
```

`DIV` is the clock divided by the baud rate: 868 for 100 MHz and 115200 baud.

**Their names**, `verilog/examples/one_domain.json`, the lowest bits of `row` first:

```json
{"rck_hz": 100000000,
 "units": [{"name": "t0", "id": 1, "signals": [
     {"name": "enable",  "width": 1},
     {"name": "counter", "width": 32},
     {"name": "signal0", "width": 1}]}]}
```

**On the PC**: 100 rows after the trigger, then open `out.vcd` in GTKWave.

```
$ host/trace_host.py --serial /dev/ttyUSB1:115200 -m verilog/examples/one_domain.json capture --when t0.counter=0x40000 --post t0=100 --vcd out.vcd
t0: 1024 rows, trigger at row 923, clock 100.000 MHz
```

For a longer trace write `trace_zdomain` in place of `trace_domain`: the same ports, a compressed buffer. Step by step:
`doc/getting_started.md`.

## Files

| file | what |
|---|---|
| `verilog/rtl/trace_domain.v` | a unit: samples `W` bits a clock into `DEPTH` rows, triggers on a value and mask |
| `verilog/rtl/trace_zdomain.v` | the same ports, with a compressed buffer and a trigger loaded at run time |
| `verilog/rtl/trace_small.v` | a small unit for signals in the readout's clock, rows of at most 64 bits: fits an iCE40HX1K |
| `verilog/rtl/trace_uart.v` | the ring's ends on a UART |
| `verilog/rtl/trace_jtag.v` | the ring's ends on an Intel FPGA's JTAG, for a board without a UART |
| `host/trace_host.py` | finds the units, arms, reads, writes VCD and CSV (Python 3.8, no packages) |
| `host/jtag_line.py` | the host's end of `trace_jtag.v` |
| `host/trigger.py` | a trigger written in Verilog to a configuration; needs yosys |
| `doc/getting_started.md` | from three signals in a design to a waveform, step by step |
| `doc/clock_domains.md` | several clocks: one ring, one time axis, one event for all |
| `doc/trigger.md` | how the loaded trigger works: an FPGA in the FPGA |
| `doc/protocol.md` | the readout protocol on the UART, byte by byte |
| `doc/compression.md` | how the compressed buffer works, step by step |
| `verilog/examples/` | complete designs for three boards with bitstreams and captures, see `verilog/examples/README.md`; small pieces without a board |

## Use

1. One `trace_domain` or `trace_zdomain` per clock domain: its clock on `ck`, the signals to record on `row`, an `ID` of its
   own. All units share `rck`, the readout clock.
2. Chain the ring: `trace_uart`'s `cmd_*` to the first unit's `ri_*`, each unit's `ro_*` to the next unit's `ri_*`, the last
   `ro_*` to `trace_uart`'s `rsp_*`. Adding a domain is one more link. See `verilog/examples/two_domains_uart.v`.
   How it works: `doc/clock_domains.md`.
3. Write the manifest: the signals' names and widths, lowest bits of `row` first, under the unit's ID.
   See `verilog/examples/two_domains.json`.

```
host/trace_host.py --serial /dev/ttyUSB1:115200 -m my.json info
host/trace_host.py --serial /dev/ttyUSB1:115200 -m my.json capture --when core.pc=0x00001xxx --post core=500 --vcd out.vcd
host/trace_host.py --serial /dev/ttyUSB1:115200 -m my.json capture --trigger core=verilog/examples/burst.v --vcd out.vcd
```

## Triggers

`trace_domain` compares the row with one value and mask, together with its `trig` input. `trace_zdomain` has four such
matches, 12 LUT4, 4 flip-flops and a 16-bit counter that are loaded without a new bitstream: expressions, sequences, the Nth
time, A without B for N clocks, and state-based tracing, where the state decides which rows are kept (`verilog/examples/burst.v`). How it works: `doc/trigger.md`.

## What to know

- The traced design is never held back, and the units take no reset from it: a reset can be traced.
- Compression stores which bytes of a row have changed, and counts rows that repeat an earlier stretch (loops). It takes a row every clock; data that does not compress costs depth,
  never rows.
- Times within a domain are exact. Between domains they are good to about one `rck` period and a few clocks.
- `trace_domain` with `en` stores no gaps, so its times are then wrong; `trace_zdomain` counts them.
- Simulation: registers without a reset start at 0 in an FPGA and in Verilator, but unknown in Icarus Verilog, where `trace_zdomain`
  then answers with x.
- Timing constraints: the paths between `ck` and `rck` start or end in registers named `*_sync0`, or are held still while
  they are looked at. Set a maximum delay (`set_max_delay -datapath_only` in Vivado) of about the reading clock's period;
  the trigger settings, registers `cfg_reg` and `post_reg`, may be false paths.

## State

Checked in simulation (Verilator), also over a UART line with damaged bytes. Block RAM is inferred by yosys for Xilinx,
Intel Cyclone IV, Efinix, Lattice ECP5 and iCE40, and Gowin.

Run on boards, every captured row checked: Arty A7-100T (Vivado 2026.1), up to 160 MHz with a plain unit and 111 MHz with a
compressing one and its loaded trigger, whose limit is about 124 MHz there; Lattice iCEstick (yosys, nextpnr) with the small
unit at 50.25 MHz; Arrow BeMicro SDK (Quartus II 12.1) over its USB-Blaster at 50 MHz. The bitstreams in `verilog/examples/` were built
from the files of this repository. Other boards and tools are not tried yet.

## Licence

BSD 2-Clause, see `LICENSE`.
