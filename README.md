# ilabilaeefinix

ilabilaeefinix is a small logic analyser which is compiled into your own FPGA design. It records internal signals at full clock
speed into block RAM, stops around an event you choose and sends the result to a PC, where it can be viewed with GTKWave. It is
written in plain Verilog-2001, so it does not depend on the tools or the IP cores of a particular FPGA vendor.

## Features

- Several clock domains can be traced at the same time. Each domain has its own buffer and trigger, and all the captures are
  put on a common time axis.
- It is small: tracing 32 signals with a depth of 1024 samples takes about 460 LUTs, 750 flip-flops and one 36 kbit block RAM on
  a Xilinx 7 series FPGA. A reduced version fits in an iCE40HX1K together with its UART.
- An optional compressed buffer holds much longer traces when the signals are idle or repetitive. It accepts one sample per clock
  whatever the data is, so samples are never lost.
- The trigger of the compressed version can be changed without recompiling the FPGA. It can be a simple comparison, or a state
  machine written in Verilog which also selects the samples to keep.
- The host program is a single Python file without any dependency. It writes VCD and CSV files.
- The FPGA is connected with a UART, or with the USB-Blaster on Intel FPGAs when the board has no UART.
- Ready to use bitstreams are provided for three boards, with the source code they were built from and the captures made with them.

## Example

Assume that your design has the signals `enable`, `counter` (32 bits) and `signal0`, and that you want to know what happens when
the counter reaches 0x40000. First, add the files `verilog/rtl/trace_domain.v` and `verilog/rtl/trace_uart.v` to your project and
connect the signals to the `row` input of a trace unit:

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

`DIV` is the clock frequency divided by the baud rate, for example 868 for a 100 MHz clock and 115200 baud.

Then give the names of the signals to the host program. This is done with a small JSON file (`verilog/examples/one_domain.json`)
in which the signal connected to the lowest bits comes first:

```json
{"rck_hz": 100000000,
 "units": [{"name": "t0", "id": 1, "signals": [
     {"name": "enable",  "width": 1},
     {"name": "counter", "width": 32},
     {"name": "signal0", "width": 1}]}]}
```

Finally, launch the capture. The following command waits for the event, keeps 100 samples after it and writes a file which can be
opened with GTKWave:

```
$ host/trace_host.py --serial /dev/ttyUSB1:115200 -m verilog/examples/one_domain.json capture --when t0.counter=0x40000 --post t0=100 --vcd out.vcd
t0: 1024 rows, trigger at row 923, clock 100.000 MHz
```

`doc/getting_started.md` explains the same example in more detail.

## How a capture works

The `capture` command sends the trigger condition to the trace unit and starts it. From this moment the unit stores one sample per
clock. Its buffer is used as a ring, which means that the newest samples replace the oldest ones once it is full. The trace can
therefore run for hours before the event occurs, and the unit always holds the latest samples.

```
DEPTH = 1024, --post 100

  ... overwritten ... | 923 samples before | TRIGGER | 100 samples after |  stop and send
                      +------------------- in the buffer ----------------+
```

When the trigger condition is met, the unit still records the number of samples given with `--post` and then stops. Most of the
buffer usually shows what happened before the event, which is often the part you are looking for. The unit then sends its buffer to
the PC, and the host program asks again for the parts which were damaged on the line.

A capture is made only once. Run the command again to make the next one. Nothing is recorded while the data is being sent, which
takes between a fraction of a second and a few seconds at 115200 baud. Continuous recording is not supported.

If the event never occurs, the host program keeps waiting. With the option `--force 5` it stops the capture after 5 seconds and
shows what is in the buffer. If no condition is given, only the `trig` input of the unit is used, so the unit triggers
immediately when this input is tied to 1.

## Several clock domains

![A capture of two clock domains in GTKWave](doc/two_domains.png)

This picture shows a capture made on an Arty A7-100T with the example `verilog/examples/two_domains`. The signals of `slow` are
sampled at 30 MHz and those of `fast` at 50 MHz, while the data is read with a third clock at 70 MHz. Both units are triggered by the
same event. It is seen 110 ns later in the `fast` domain because it has to go through a synchronizer.

A design with several clocks uses one trace unit per clock. The units are chained, so that a single UART is enough for all of
them, and adding a clock domain only means inserting one more unit in the chain. The time of the samples is exact within a clock
domain. Between two domains it is accurate to about one period of the readout clock plus a few clocks of the traced domain.
`doc/clock_domains.md` describes how this is done.

## Compression

The unit `trace_zdomain` has the same ports as `trace_domain` and can replace it. It only stores the bytes which changed since the
previous sample, counts the samples which are identical, and detects sequences which already occurred in the last 512 samples. In
the example above, where the counter pauses one quarter of the time, a buffer of 1024 words holds about 6500 to 7200 samples
instead of 1024.

The gain depends on the signals. Idle buses and loops compress very well, whereas a counter which changes at every clock gives little
and random data gives nothing. In the worst case the trace is shorter, but it is always complete. The words of the buffer are wider
than a sample, hence this version needs more block RAM, and about 2800 LUTs and 3100 flip-flops for 32 signals. `doc/compression.md`
explains the format with the bytes of a real capture.

## Triggers

`trace_domain` compares the signals with one value, in which each bit can be ignored. `trace_zdomain` contains a tiny FPGA with 12
lookup tables and 4 flip-flops, four comparators and a 16 bit counter. The host program compiles a trigger written in Verilog with
yosys and loads it in this FPGA in the FPGA, so your design does not have to be compiled again. It is enough for conditions such as
"the third write to this address" or "a request without an answer within 200 clocks", and to record only the interesting phases of
a long run (`verilog/examples/burst.v`). See `doc/trigger.md`.

## Supported boards

| Board | FPGA | Tools | Clock | Connection |
|---|---|---|---|---|
| Digilent Arty A7-100T | Artix-7 | Vivado 2026.1 | 50 MHz, and 30 + 50 MHz | UART |
| Lattice iCEstick | iCE40HX1K | yosys, nextpnr | 50.25 MHz | UART |
| Arrow BeMicro SDK | Cyclone IV E | Quartus II 12.1 | 50 MHz | USB-Blaster |

Every sample of the captures made on these boards was checked by a program. On the Arty, `trace_domain` was also tested at 160 MHz
and `trace_zdomain` at 111 MHz. The latter is limited to about 124 MHz on this FPGA by its trigger. The bitstreams in
`verilog/examples` were built from the files of this repository, and the checksums in each directory can be used to verify it.

The code should work on other FPGAs because it only relies on a standard description of a block RAM with two clocks. yosys
recognizes it for the Efinix, ECP5 and Gowin families too, but it has not been tested on such boards yet.

## Files

| File | Description |
|---|---|
| `verilog/rtl/trace_domain.v` | Trace unit with a plain buffer. |
| `verilog/rtl/trace_zdomain.v` | Trace unit with a compressed buffer and a loadable trigger. |
| `verilog/rtl/trace_small.v` | Reduced trace unit for small FPGAs. The signals must use the readout clock and are limited to 64 bits. |
| `verilog/rtl/trace_uart.v` | Connection to the PC with a UART. |
| `verilog/rtl/trace_jtag.v` | Connection to the PC with the JTAG port of an Intel FPGA. |
| `verilog/examples/` | Complete designs for the boards above with their bitstreams and captures, and smaller examples. |
| `host/trace_host.py` | Host program (Python 3.8 or later). |
| `host/trigger.py` | Compiler for the loadable triggers. It needs yosys. |
| `host/jtag_line.py` | Used by the host program to access `trace_jtag.v`. It needs the Quartus libraries. |
| `doc/` | Documentation, including the protocol used on the UART (`doc/protocol.md`). |

## Technical notes

- The trace units never slow down or modify the traced design. They do not use its reset either, so a reset can be traced as well.
- The `en` input selects the clocks in which a sample is stored. `trace_zdomain` counts the clocks which are left out, so the time
  remains correct. `trace_domain` does not, hence the time of its samples is wrong when `en` is used.
- The signals which go from one clock domain to another pass through registers named `*_sync0`, or do not change while they are used.
  A maximum delay of about one clock period must be set on these paths, for example with `set_max_delay -datapath_only` in Vivado.
  `verilog/examples/two_domains/board/arty/top.xdc` shows it.
- Registers without a reset start at 0 in an FPGA and in Verilator. Icarus Verilog considers them as unknown, so `trace_zdomain`
  returns undefined values with this simulator.
- The resource usage given above was measured with yosys for 32 signals and 1024 samples, without the UART, which adds about 230
  LUTs, 190 flip-flops and one 18 kbit block RAM.

## Licence

ilabilaeefinix is released under the BSD 2-Clause licence. See `LICENSE`.
