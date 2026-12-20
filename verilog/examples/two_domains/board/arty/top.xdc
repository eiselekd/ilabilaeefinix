set_property -dict {PACKAGE_PIN E3  IOSTANDARD LVCMOS33} [get_ports clk100]
set_property -dict {PACKAGE_PIN A9  IOSTANDARD LVCMOS33} [get_ports uart_rx]
set_property -dict {PACKAGE_PIN D10 IOSTANDARD LVCMOS33} [get_ports uart_tx]
create_clock -period 10.0 -name clk100 [get_ports clk100]
set_false_path -to [get_ports uart_tx]
# the three clocks come from one generator, so Vivado takes them for related.  What crosses is synchronized or stands still;
# the time code's bits may not part by more than a clock: every path within the faster clock's period
set_max_delay -datapath_only -from [get_clocks -of_objects [get_pins m/CLKOUT0]] -to [get_clocks -of_objects [get_pins m/CLKOUT1]] 20.0
set_max_delay -datapath_only -from [get_clocks -of_objects [get_pins m/CLKOUT0]] -to [get_clocks -of_objects [get_pins m/CLKOUT2]] 14.3
set_max_delay -datapath_only -from [get_clocks -of_objects [get_pins m/CLKOUT1]] -to [get_clocks -of_objects [get_pins m/CLKOUT0]] 20.0
set_max_delay -datapath_only -from [get_clocks -of_objects [get_pins m/CLKOUT1]] -to [get_clocks -of_objects [get_pins m/CLKOUT2]] 14.3
set_max_delay -datapath_only -from [get_clocks -of_objects [get_pins m/CLKOUT2]] -to [get_clocks -of_objects [get_pins m/CLKOUT0]] 14.3
set_max_delay -datapath_only -from [get_clocks -of_objects [get_pins m/CLKOUT2]] -to [get_clocks -of_objects [get_pins m/CLKOUT1]] 14.3
set_false_path -from [get_ports uart_rx]
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
