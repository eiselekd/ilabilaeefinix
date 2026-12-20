# Examples in VHDL

The designs of `verilog/examples` in VHDL-2008, for the same boards: `one_domain`, `two_domains` and `bus_trigger`. That page says
what they show and how one is run. Each board's folder here holds `top.vhd`, the constraints, the build script, the bitstream built
from exactly these files and `vhdl/rtl`, a capture taken with it, and `SHA256SUMS` of them all.

The programs that check a capture and the triggers in Verilog are not repeated here: they are in `verilog/examples`. The same script
builds, loads and captures, with `HDL=vhdl` in front:

```
HDL=vhdl verilog/examples/boards.sh arty build load capture
```

The iCEstick's design is read by yosys with the ghdl plugin. Quartus II 12.1, which is from 2012, takes these files too.
