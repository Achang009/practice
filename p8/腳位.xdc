# Clock 100MHz
set_property PACKAGE_PIN Y9 [get_ports i_clk]
set_property IOSTANDARD LVCMOS25 [get_ports i_clk]
create_clock -period 10 [get_ports i_clk]

# Reset switch (high = reset)
set_property -dict {PACKAGE_PIN M15 IOSTANDARD LVCMOS25} [get_ports i_rst]

# VGA sync
set_property -dict {PACKAGE_PIN V4 IOSTANDARD LVCMOS25} [get_ports o_hsync]
set_property -dict {PACKAGE_PIN U6 IOSTANDARD LVCMOS25} [get_ports o_vsync]

# R (swapped with B: board wires these pins to the blue channel)
set_property -dict {PACKAGE_PIN V5 IOSTANDARD LVCMOS25} [get_ports {o_red[3]}]
set_property -dict {PACKAGE_PIN T4 IOSTANDARD LVCMOS25} [get_ports {o_red[2]}]
set_property -dict {PACKAGE_PIN AB7 IOSTANDARD LVCMOS25} [get_ports {o_red[1]}]
set_property -dict {PACKAGE_PIN AB4 IOSTANDARD LVCMOS25} [get_ports {o_red[0]}]
# G
set_property -dict {PACKAGE_PIN AB5 IOSTANDARD LVCMOS25} [get_ports {o_green[3]}]
set_property -dict {PACKAGE_PIN AB1 IOSTANDARD LVCMOS25} [get_ports {o_green[2]}]
set_property -dict {PACKAGE_PIN AB2 IOSTANDARD LVCMOS25} [get_ports {o_green[1]}]
set_property -dict {PACKAGE_PIN AA7 IOSTANDARD LVCMOS25} [get_ports {o_green[0]}]
# B (swapped with R)
set_property -dict {PACKAGE_PIN AB11 IOSTANDARD LVCMOS25} [get_ports {o_blue[3]}]
set_property -dict {PACKAGE_PIN U4 IOSTANDARD LVCMOS25} [get_ports {o_blue[2]}]
set_property -dict {PACKAGE_PIN T6 IOSTANDARD LVCMOS25} [get_ports {o_blue[1]}]
set_property -dict {PACKAGE_PIN R6 IOSTANDARD LVCMOS25} [get_ports {o_blue[0]}]

# Paddle buttons (pins kept from the previous XDC)
set_property -dict {PACKAGE_PIN R16 IOSTANDARD LVCMOS25} [get_ports i_left_up]
set_property -dict {PACKAGE_PIN T18 IOSTANDARD LVCMOS25} [get_ports i_left_down]
set_property -dict {PACKAGE_PIN R18 IOSTANDARD LVCMOS25} [get_ports i_right_up]
set_property -dict {PACKAGE_PIN N15 IOSTANDARD LVCMOS25} [get_ports i_right_down]
