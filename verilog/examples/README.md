# Examples

| example | board | clocks | trace unit | line to the PC |
|---|---|---|---|---|
| `one_domain/board/arty` | Digilent Arty A7-100T | 50 MHz | `trace_zdomain`, compressed | USB UART |
| `one_domain/board/ice` | Lattice iCEstick (iCE40HX1K) | 50.25 MHz | `trace_small`, 256 rows | USB UART |
| `one_domain/board/bemicro` | Arrow BeMicro SDK (EP4CE22) | 50 MHz | `trace_zdomain`, compressed | USB-Blaster (`trace_jtag`, `host/jtag_line.py`) |
| `bus_trigger/board/arty` | Digilent Arty A7-100T | 50 MHz | `trace_zdomain` with a loaded trigger | USB UART |
| `bus_trigger/board/bemicro` | Arrow BeMicro SDK (EP4CE22) | 50 MHz | `trace_zdomain` with a loaded trigger | USB-Blaster |
| `two_domains/board/arty` | Digilent Arty A7-100T | 30 and 50 MHz, readout at 70 | one `trace_domain`, one `trace_zdomain` | USB UART |

Each board's folder holds

- `top.v`, the design; its trace units are the files of `rtl/`
- the board's constraints and the script that builds the bitstream
- the bitstream, `top.bit`, `top.bin` or `top.sof`, built from exactly these files
- `manifest.json`, the signals' names
- `trace.json` and `trace.vcd`, a capture taken from this bitstream on the board with `host/trace_host.py`. `trace.json` is the
  data as it came over the line, a few KB; `host/trace_host.py --from trace.json --vcd out.vcd` reads it without a board
- `SHA256SUMS` of all that went into the bitstream, of the bitstream and of the capture: `sha256sum -c SHA256SUMS`

`one_domain`: an enable one clock in 16, an 8-bit counter, a signal that toggles every 4 counts. `two_domains`: a counter in
each clock, and one event a second that triggers both units, so both captures show the same moment. `bus_trigger`: a bus on which an
answer is too late about once a second, and three triggers in Verilog which find it: `after10.v`, `noanswer.v`, `third_late.v`. The host
program needs yosys to load them. The capture kept is the one of `noanswer.v`.

## Run one

```
cd verilog/examples/one_domain/board/arty
openFPGALoader -b arty_a7_100t top.bit
../../../../../host/trace_host.py --serial /dev/ttyUSB1:115200 -m manifest.json capture --when t0.counter=0x40 --post t0=500 --csv out.csv --vcd out.vcd
../../check.py out.csv 50
```

`check.py` tests every row of a capture. The iCEstick is loaded with `iceprog top.bin`; that writes its flash, the board has no other
way. The BeMicro with `quartus_pgm -m JTAG -o "P;top.sof@1"`; its host line is `--run '../../../../../host/jtag_line.py'` in place of
`--serial`, with `QUARTUS_ROOTDIR` set.

Arty and iCEstick have the same USB id. With both connected, name the device to the loader (`--busdev-num`, `iceprog -d`).

`boards.sh` builds, loads, captures and writes the checksums for all six; it knows the boards by serial number and maker.

The other files are small pieces without a board: `one_domain_uart.v` and `one_domain_jtag.v` with `one_domain.json` (the one of `doc/getting_started.md`; with the host on a UART, and on
an Intel FPGA's JTAG),
`two_domains.v`, `two_domains_uart.v` with `two_domains.json`, and `burst.v`, a trigger with states.
