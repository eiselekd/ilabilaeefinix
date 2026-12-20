# vivado -mode batch -source build.tcl      (run in this directory)
set rtl [expr {[info exists ::env(RTL)] ? $::env(RTL) : "../../../../rtl"}]
foreach u {trace_domain trace_zdomain trace_uart} { read_verilog $rtl/$u.v }
read_verilog top.v
read_xdc top.xdc
synth_design -top two_domains_arty -part xc7a100tcsg324-1
opt_design
place_design
route_design
report_utilization -file utilization.rpt
report_timing_summary -max_paths 3 -file timing.rpt
write_bitstream -force top.bit
