# ilabilaeefinix

ilabilaeefinix is a small logic analyser which is compiled into your own FPGA design. It records internal signals at full clock
speed into block RAM, stops around an event you choose and sends the result to a PC, where it can be viewed with GTKWave. It is
written in plain Verilog-2001, so it does not depend on the tools or the IP cores of a particular FPGA vendor. The same units are also
provided in VHDL.

## Features

- Several clock domains can be traced at the same time. Each domain has its own buffer and trigger, and all the captures are
  put on a common time axis.
- It is small: tracing 32 signals with a depth of 1024 samples takes about 460 LUTs, 750 flip-flops and one 36 kbit block RAM on
  a Xilinx 7 series FPGA. A reduced version fits in an iCE40HX1K together with its UART.
- An optional compressed buffer holds much longer traces when the signals are idle or repetitive. It accepts one sample per clock
  whatever the data is, so samples are never lost.
- The trigger can be loaded without recompiling the FPGA. It can be a simple comparison, or a state machine written in Verilog which
  also selects the samples to keep.
- The host program is a single Python file without any dependency. It writes VCD and CSV files.
- The FPGA is connected with a UART, or with the USB-Blaster on Intel FPGAs when the board has no UART.
- Ready to use bitstreams are provided for three boards, with the source code they were built from and the captures made with them.

## Example

Assume that your design has the signals `enable`, `counter` (32 bits) and `signal0`, and that you want to know what happens when
the counter reaches 0x40000. First, add the files of `verilog/rtl` to your project and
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

The units share some modules which have files of their own, so it is easiest to add the whole directory. Only `trace_jtag.v` must be left
out if your FPGA is not from Intel. `DIV` is the clock frequency divided by the baud rate, for example 868 for a 100 MHz clock and 115200 baud.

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

`trace_domain` compares the signals with one value, in which each bit can be ignored. `trace_zdomain`, and `trace_domain` with the parameter
`TRIGGER` set to 1, contain a tiny FPGA with 12
lookup tables and 4 flip-flops, four comparators and a 16 bit counter. The host program compiles a trigger written in Verilog with
yosys and loads it in this FPGA in the FPGA, so your design does not have to be compiled again.
Without compression this adds about 470 LUTs and 590 flip-flops to the unit for 32 signals.

The example `verilog/examples/bus_trigger` shows what this is good for. A master reads a status register at address 0x10 again and
again. The answer normally comes after 3 clocks, but about once per second it takes 14 clocks. This fault cannot be found with a
comparison, because no single clock looks wrong. The following trigger waits for a request to address 0x10 and fires when there is
still no answer 10 clocks later:

```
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

The comments define the comparators and the start value of the counter. `m[0]` and `m[1]` are the results of the comparisons, `ld` and
`dec` load and decrement the counter, and `z` is set when it has reached zero. This trigger uses 3 of the 12 lookup tables and one of
the 4 flip-flops. It is loaded when the capture is started:

```
$ host/trace_host.py --serial /dev/ttyUSB1:115200 -m manifest.json capture --trigger bus=noanswer.v --post bus=100 --vcd out.vcd
```

![The late answer in GTKWave](doc/bus_trigger.png)

The capture was made on an Arty A7-100T. The first requests are answered after 3 clocks. The request to address 0x10 at the marker is
not, so the trigger fires 10 clocks (200 ns) later, and the answer finally comes after 14 clocks. The buffer contained 7432 samples
with 1237 requests, of which this one was late.

Two more triggers are provided with this example. `after10.v` fires 10 clocks after the request in any case. `third_late.v` counts the
late answers in a register of its own and fires at the third one. `doc/trigger.md` explains how the triggers work and what fits in
the small FPGA.

## Running the trigger example step by step

This section runs the example above on an Arty A7-100T, from the board in its box to the waveform. The bitstream is provided, so
no FPGA tools are needed.

```
  +--------------------- Arty A7-100T ----------------------+          +------------- PC -------------+
  |                                                         |          |                              |
  |  bus master  --+                                        |          |  trace_host.py               |
  |  and slave     |  valid, ready,     trace     trace     |   USB    |    trigger.py + yosys        |
  |  (top.v)       +--addr, data,  -->  _zdomain   _uart  <-+----------+->  manifest.json: the names  |
  |                   faults                                |  cable   |    out.vcd  -->  GTKWave     |
  +---------------------------------------------------------+          +------------------------------+
```

The board is connected to the PC with a single micro USB cable on the connector J10. It powers the board, loads the bitstream and
carries the UART, so there is nothing else to wire. On the PC you need Python 3.8 or later, openFPGALoader to load the bitstream,
yosys to compile the trigger and GTKWave to look at the result. On Linux your user must also be allowed to open the serial port,
which usually means being a member of the group `dialout`.

First, load the bitstream. It is kept until the board is switched off:

```
$ cd verilog/examples/bus_trigger
$ openFPGALoader -b arty_a7_100t board/arty/top.bit
```

The design starts at once. The four LEDs show in binary how many late answers there have been, so they count up about every 1.3
seconds. If they do, the bitstream is running.

Then find the serial port. The Arty creates two of them: the first one belongs to the JTAG interface and the second one, whose name
contains `if01`, is the UART. Here it is `/dev/ttyUSB2`:

```
$ ls -l /dev/serial/by-id
... usb-Digilent_Digilent_USB_Device_...-if00-port0 -> ../../ttyUSB1
... usb-Digilent_Digilent_USB_Device_...-if01-port0 -> ../../ttyUSB2
```

The rest is done with the host program. This is a complete session:

![A session in a terminal: info, capture, check](doc/session.png)

The command `info` only asks the trace units who they are, so it is a good test of the connection. It shows one unit called `bus`.
The number after `id` is the parameter `ID` of the unit in `top.v`, and the host program uses it to find the names of the signals in
`manifest.json`. The buffer has 1024 words for samples of 32 bits (the 22 signals used here are rounded up). `trigger 1` means that
a trigger can be loaded, `compression 2` that repeated sequences are compressed, and `state 15` that a capture has been made before
and is finished. A board which has just been loaded shows `state 0`. If there is no reply, the port is usually the wrong one.

The command `capture` does all the rest. It compiles `noanswer.v` with yosys, loads the result in the small FPGA of the unit called
`bus` and starts the recording. The unit then waits for a late answer, which takes up to 1.3 seconds here, records 100 more samples
because of `--post bus=100` and stops. The host program reads the buffer, decompresses it and writes the files. In this session it
received 7689 samples, which is 154 microseconds of the bus at 50 MHz. The trigger is at sample 7588, so nearly all of them show what
happened before the fault. The numbers are a little different each time.

The program `check.py` belongs to the example. It reads the CSV file and verifies every sample and the position of the trigger, which
is useful to test a new board. Finally, `gtkwave out.vcd` opens the waveform. Add the signals of `bus` to the window and go to the
place where `addr` is 10 and `ready` stays low, as in the picture of the previous section.

To try another trigger, replace `noanswer.v` with `third_late.v` or with a file of your own and run the `capture` command again. The
bitstream stays as it is. To rebuild the bitstream itself, run `vivado -mode batch -source build.tcl` in `board/arty`.

On the BeMicro SDK the USB-Blaster replaces the UART. The commands are the same, except that `--serial` is replaced with
`--run ../../../host/jtag_line.py`. `verilog/examples/README.md` gives the details for each board.

## VHDL

The directory `vhdl` contains the same units and the same examples in VHDL-2008. The names, the generics and the ports are those of the
Verilog version, with two differences. The signals of the ring which go in one direction are a record, `stream_frame_8_t` of the package
`trace_pkg`, and the generic `ID` of `trace_small` is called `ID_P` because VHDL does not distinguish upper and lower case. A trace unit
is therefore connected like this:

```vhdl
  t0 : entity work.trace_domain
    generic map (W => 34, DEPTH => 1024, ID => x"00000001")
    port map (ck => clk, row => row, en => '1', trig => '1', rck => clk, rrst => rst,
              ri => cmd, ri_ready => cmd_ready, ro => rsp, ro_ready => rsp_ready);
```

The host program does not see any difference. The triggers are always written in Verilog, also when the design is in VHDL. The files can
be read by Vivado, by Quartus II 12.1 and by yosys with ghdl. In the VHDL version, a size for which a signal would be only one bit wide is
refused during the compilation.

## Supported boards

| Board | FPGA | Tools | Clock | Connection |
|---|---|---|---|---|
| Digilent Arty A7-100T | Artix-7 | Vivado 2026.1 | 50 MHz, and 30 + 50 MHz | UART |
| Lattice iCEstick | iCE40HX1K | yosys, nextpnr | 50.25 MHz | UART |
| Arrow BeMicro SDK | Cyclone IV E | Quartus II 12.1 | 50 MHz | USB-Blaster |

Every sample of the captures made on these boards was checked by a program. On the Arty, `trace_domain` was also tested at 160 MHz
and `trace_zdomain` at 111 MHz. The latter is limited to about 124 MHz on this FPGA by its trigger. There are
bitstreams and captures for the Verilog and for the VHDL version of each example. They were built from the files of this repository, and the
checksums in each directory can be used to verify it.

The code should work on other FPGAs because it only relies on a standard description of a block RAM with two clocks. yosys
recognizes it for the Efinix, ECP5 and Gowin families too, but it has not been tested on such boards yet.

## Files

| File | Description |
|---|---|
| `verilog/rtl/trace_domain.v` | Trace unit with a plain buffer. With `TRIGGER` = 1 its trigger can be loaded. |
| `verilog/rtl/trace_zdomain.v` | Trace unit with a compressed buffer and a loadable trigger. |
| `verilog/rtl/trace_small.v` | Reduced trace unit for small FPGAs. The signals must use the readout clock and are limited to 64 bits. |
| `verilog/rtl/trace_uart.v` | Connection to the PC with a UART. |
| `verilog/rtl/trace_jtag.v` | Connection to the PC with the JTAG port of an Intel FPGA. |
| `verilog/rtl/trace_nano.v` | The tiny FPGA, the comparators and the counter of the loadable trigger. |
| `verilog/rtl/trace_ram.v` | The buffer. This is the module to replace if you want to use the RAM of a vendor. |
| `verilog/rtl/trace_frames.v` | The frames and FIFOs used by `trace_uart.v` and `trace_jtag.v`. |
| `vhdl/` | The same units and board examples in VHDL. |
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
