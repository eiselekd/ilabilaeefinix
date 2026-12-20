# Getting started: trace three signals

The task: record `enable`, a 32-bit `counter` and `signal0` around the moment the counter reaches 0x40000. All three belong to
one clock, 100 MHz. The files are `verilog/examples/one_domain_uart.v` and `verilog/examples/one_domain.json`.

## 1. Put the trace into the design

Add `verilog/rtl/trace_domain.v` and `verilog/rtl/trace_uart.v` to the project. The signals go side by side into `row`, 1 + 32 + 1 = 34 bits:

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

- `ck` is the clock of the signals, `rck` the clock of the readout. Here they are the same; they may be any two clocks.
- `en` at 1 keeps every clock. `trig` at 1 leaves the trigger to the host.
- `DEPTH` is how many rows the buffer holds: a power of two.
- `ID` is a number of your choice that tells the units apart.
- `DIV` is the readout clock divided by the baud rate.

The design's reset is not needed for the trace: `rrst` resets only the readout.

## 2. Name the signals

`one_domain.json`, the lowest bits of `row` first. In Verilog the rightmost signal in the braces is the lowest:

```json
{"rck_hz": 100000000,
 "units": [{"name": "t0", "id": 1, "signals": [
     {"name": "enable",  "width": 1},
     {"name": "counter", "width": 32},
     {"name": "signal0", "width": 1}]}]}
```

`rck_hz` is the readout clock; the times in the result are computed from it.

## 3. Capture

Is the unit there?

```
$ host/trace_host.py --serial /dev/ttyUSB1:115200 -m one_domain.json info
0: t0, id 0x00000001, 34 bits x 1024, trigger 0, compression 0, state 0
```

Wait for the counter, keep 100 rows after it, write a file for a waveform viewer:

```
$ host/trace_host.py --serial /dev/ttyUSB1:115200 -m one_domain.json capture --when t0.counter=0x40000 --post t0=100 --vcd out.vcd
t0: 1024 rows, trigger at row 923, clock 100.000 MHz
```

Open `out.vcd` in GTKWave. `--csv out.csv` writes a table as well.

Several `--when` must hold in the same clock: `--when t0.counter=0x40000 --when t0.signal0=1`. An `x` digit is don't care:
`--when t0.counter=0x4xxxx`.

## If the trigger never comes

The tool waits. In this example that happens when the counter has passed the value before the trace was started. Add
`--force 5`: after 5 seconds it stops the capture and shows what is in the buffer.

## A longer trace

Write `trace_zdomain` in place of `trace_domain` (file `verilog/rtl/trace_zdomain.v`); its ports and the steps above stay the same. It
stores the rows compressed. In a simulation of this example, where the counter pauses a quarter of the time, 1024 words of
buffer held 6500 to 7200 rows, depending on where it began. How much it is depends on the signals: see `compression.md`.

Only some clocks matter? Connect `en`, for example to `enable`. Then only those rows are kept; `trace_zdomain` counts the
clocks in between, so the times stay right.

## No UART on the board

On an Intel FPGA the bytes can go over the USB-Blaster: `trace_jtag` in place of `trace_uart`, see `verilog/examples/one_domain_jtag.v`,
and on the PC

```
QUARTUS_ROOTDIR=/path/to/quartus host/trace_host.py --run host/jtag_line.py -m one_domain.json info
```

## More

- A second clock: one more unit in the chain with its own clock and `ID`, see `verilog/examples/two_domains_uart.v` and `clock_domains.md`.
- Triggers with states, counts and sequences: `trigger.md`.
- What goes over the line: `protocol.md`.
