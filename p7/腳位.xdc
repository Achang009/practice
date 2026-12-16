set_property IOSTANDARD LVCMOS33 [get_ports i_clk]
set_property PACKAGE_PIN Y9 [get_ports i_clk]

set_property -dict {PACKAGE_PIN F22  IOSTANDARD LVCMOS33}  [get_ports {i_rst}]
## ---------- 同步信號 ----------
set_property -dict { PACKAGE_PIN U6   IOSTANDARD LVCMOS33 } [get_ports { o_hsync }]     ;# JA2 Pin 40  GPIO_21
set_property -dict { PACKAGE_PIN V4   IOSTANDARD LVCMOS33 } [get_ports { o_vsync }]     ;# JA2 Pin 38  GPIO_20

## ---------- 紅色 ----------
set_property -dict { PACKAGE_PIN V5   IOSTANDARD LVCMOS33 } [get_ports { o_red[3] }]    ;# JA2 Pin 36  GPIO_16
set_property -dict { PACKAGE_PIN T4   IOSTANDARD LVCMOS33 } [get_ports { o_red[2] }]    ;# JA2 Pin 32  GPIO_12
set_property -dict { PACKAGE_PIN AB7  IOSTANDARD LVCMOS33 } [get_ports { o_red[1] }]    ;# JA2 Pin 26  GPIO_7
set_property -dict { PACKAGE_PIN AB4  IOSTANDARD LVCMOS33 } [get_ports { o_red[0] }]    ;# JA2 Pin 24  GPIO_8

## ---------- 綠色 ----------
set_property -dict { PACKAGE_PIN AB5  IOSTANDARD LVCMOS33 } [get_ports { o_green[3] }]  ;# JA2 Pin 22  GPIO_25
set_property -dict { PACKAGE_PIN AB1  IOSTANDARD LVCMOS33 } [get_ports { o_green[2] }]  ;# JA2 Pin 18  GPIO_24
set_property -dict { PACKAGE_PIN AB2  IOSTANDARD LVCMOS33 } [get_ports { o_green[1] }]  ;# JA2 Pin 16  GPIO_23
set_property -dict { PACKAGE_PIN AA7  IOSTANDARD LVCMOS33 } [get_ports { o_green[0] }]  ;# JA2 Pin 12  GPIO_18

## ---------- 藍色 (偶數腳用完，接奇數腳 39→) ----------
set_property -dict { PACKAGE_PIN AB11 IOSTANDARD LVCMOS33 } [get_ports { o_blue[3] }]   ;# JA2 Pin 10  GPIO_15
set_property -dict { PACKAGE_PIN U4   IOSTANDARD LVCMOS33 } [get_ports { o_blue[2] }]   ;# JA2 Pin 37   GPIO_14
set_property -dict { PACKAGE_PIN T6   IOSTANDARD LVCMOS33 } [get_ports { o_blue[1] }]   ;# JA2 Pin 35  GPIO_26
set_property -dict { PACKAGE_PIN R6   IOSTANDARD LVCMOS33 } [get_ports { o_blue[0] }]   ;# JA2 Pin 33  GPIO_19
