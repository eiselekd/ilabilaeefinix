# vivado -mode batch -source build.tcl      (run in this directory)
set rtl [expr {[info exists ::env(RTL)] ? $::env(RTL) : "../../../../rtl"}]
foreach u {trace_pkg trace_nano trace_ram trace_domain trace_frames trace_uart trace_zdomain} { read_vhdl -vhdl2008 $rtl/$u.vhd }
read_vhdl -vhdl2008 top.vhd
read_xdc top.xdc
synth_design -top two_domains_arty -part xc7a100tcsg324-1
opt_design
place_design
route_design
report_utilization -file utilization.rpt
report_timing_summary -max_paths 3 -file timing.rpt
write_bitstream -force top.bit
