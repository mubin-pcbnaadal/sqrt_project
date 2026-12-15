# Timing constraint for all square-root architectures
# 50 MHz system clock (20 ns period) on the "clk" input port.
# Used to check that each architecture works at 50 MHz on the Cyclone II
# (positive setup slack = the design meets 50 MHz).

create_clock -name clk -period 20.000 [get_ports {clk}]

derive_clock_uncertainty
