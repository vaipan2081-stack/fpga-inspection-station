## zedboard.xdc - pin constraints for the ZedBoard (Zynq-7020, package clg484)
## Pin numbers checked against Digilent's Zedboard-Master.xdc.
##
## IMPORTANT - VOLTAGE OF BUTTONS AND SWITCHES
## The buttons (bank 34) and switches (bank 35) run at the voltage set by
## the VADJ jumper J18.  The ZedBoard default is 1.8 V, so this file uses
## LVCMOS18.  If your board's J18 is set to 2.5 V or 3.3 V, change the
## IOSTANDARD of the buttons and switches below to LVCMOS25 / LVCMOS33.
## LEDs, VGA (bank 33) and Pmod JA (bank 13) are fixed at 3.3 V.

## ---------------- clock: 100 MHz oscillator ----------------
set_property PACKAGE_PIN Y9 [get_ports clk_100]
set_property IOSTANDARD LVCMOS33 [get_ports clk_100]
create_clock -period 10.000 -name clk_100 [get_ports clk_100]

## ---------------- push buttons (bank 34) ----------------
set_property PACKAGE_PIN P16 [get_ports btn_c]
set_property PACKAGE_PIN R16 [get_ports btn_d]
set_property IOSTANDARD LVCMOS18 [get_ports {btn_c btn_d}]

## ---------------- slide switches (bank 35) ----------------
set_property PACKAGE_PIN F22 [get_ports {sw[0]}]
set_property PACKAGE_PIN G22 [get_ports {sw[1]}]
set_property PACKAGE_PIN H22 [get_ports {sw[2]}]
set_property PACKAGE_PIN F21 [get_ports {sw[3]}]
set_property PACKAGE_PIN H19 [get_ports {sw[4]}]
set_property PACKAGE_PIN H18 [get_ports {sw[5]}]
set_property PACKAGE_PIN H17 [get_ports {sw[6]}]
set_property IOSTANDARD LVCMOS18 [get_ports {sw[*]}]

## ---------------- LEDs (bank 33) ----------------
set_property PACKAGE_PIN T22 [get_ports {led[0]}]
set_property PACKAGE_PIN T21 [get_ports {led[1]}]
set_property PACKAGE_PIN U22 [get_ports {led[2]}]
set_property PACKAGE_PIN U21 [get_ports {led[3]}]
set_property PACKAGE_PIN V22 [get_ports {led[4]}]
set_property PACKAGE_PIN W22 [get_ports {led[5]}]
set_property PACKAGE_PIN U19 [get_ports {led[6]}]
set_property PACKAGE_PIN U14 [get_ports {led[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]

## ---------------- VGA (bank 33) ----------------
set_property PACKAGE_PIN V20  [get_ports {vga_r[0]}]
set_property PACKAGE_PIN U20  [get_ports {vga_r[1]}]
set_property PACKAGE_PIN V19  [get_ports {vga_r[2]}]
set_property PACKAGE_PIN V18  [get_ports {vga_r[3]}]
set_property PACKAGE_PIN AB22 [get_ports {vga_g[0]}]
set_property PACKAGE_PIN AA22 [get_ports {vga_g[1]}]
set_property PACKAGE_PIN AB21 [get_ports {vga_g[2]}]
set_property PACKAGE_PIN AA21 [get_ports {vga_g[3]}]
set_property PACKAGE_PIN Y21  [get_ports {vga_b[0]}]
set_property PACKAGE_PIN Y20  [get_ports {vga_b[1]}]
set_property PACKAGE_PIN AB20 [get_ports {vga_b[2]}]
set_property PACKAGE_PIN AB19 [get_ports {vga_b[3]}]
set_property PACKAGE_PIN AA19 [get_ports vga_hs]
set_property PACKAGE_PIN Y19  [get_ports vga_vs]
set_property IOSTANDARD LVCMOS33 [get_ports {vga_r[*] vga_g[*] vga_b[*] vga_hs vga_vs}]

## ---------------- UART on Pmod JA (bank 13, 3.3 V) ----------------
## Wire the USB-to-serial adapter like this (3.3 V adapter ONLY):
##   adapter TX  -> JA1 (top row, pin 1)   = our uart_rx_pin
##   adapter GND -> JA pin 5 (GND)          do NOT connect the adapter's VCC
set_property PACKAGE_PIN Y11  [get_ports uart_rx_pin]
set_property IOSTANDARD LVCMOS33 [get_ports uart_rx_pin]
set_property PULLUP true [get_ports uart_rx_pin]

## ---------------- timing exceptions ----------------
## Buttons, switches and the UART input change at random times and go
## through synchronizer flip-flops inside the design, so their timing to
## the clock does not matter.  Outputs (LEDs, VGA) drive slow devices.
set_false_path -from [get_ports {btn_c btn_d sw[*] uart_rx_pin}]
set_false_path -to   [get_ports {led[*] vga_r[*] vga_g[*] vga_b[*] vga_hs vga_vs}]
