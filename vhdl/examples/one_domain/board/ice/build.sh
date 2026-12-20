#!/bin/sh
# yosys, nextpnr-ice40, icepack: top.bin.  Load it with `iceprog top.bin`: this writes the board's flash, it has no other way
set -e
cd "$(dirname "$0")"; R=${RTL:-../../../../rtl}
yosys -m ghdl -q -p "ghdl --std=08 $R/trace_pkg.vhd $R/trace_ram.vhd $R/trace_small.vhd $R/trace_frames.vhd $R/trace_uart.vhd top.vhd -e one_domain_ice; synth_ice40 -top one_domain_ice -device hx -dff; write_json top.json"
for s in 1 2 3 4 5 6 7 8; do      # the part is 95 % full: not every placement fits
    nextpnr-ice40 --hx1k --package tq144 --json top.json --pcf top.pcf --freq 50.25 --seed $s --asc top.asc > nextpnr.log 2>&1 && break
done
grep -E 'ICESTORM_LC:|Max frequency' nextpnr.log | tail -2
icepack top.asc top.bin
