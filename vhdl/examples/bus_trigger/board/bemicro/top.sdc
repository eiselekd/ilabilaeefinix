create_clock -name clk50 -period 20 [get_ports clk50]
create_clock -name tck -period 100 [get_ports altera_reserved_tck]
derive_clock_uncertainty
# the JTAG byte channel crosses to clk50 by itself
set_clock_groups -asynchronous -group tck -group clk50
