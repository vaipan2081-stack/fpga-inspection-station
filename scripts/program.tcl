# program.tcl - loads build/top.bit onto the ZedBoard over JTAG.
# Run from the project folder:
#     vivado -mode batch -source scripts/program.tcl [-tclargs other.bit]

set bit build/top.bit
if {[llength $argv] > 0} { set bit [lindex $argv 0] }
if {![file exists $bit]} { error "Bitstream not found: $bit" }

open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7z020*] 0]
if {$dev eq ""} { error "No xc7z020 found on the JTAG chain: [get_hw_devices]" }
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "=========================================================="
puts " Programmed $dev  DONE=[get_property REGISTER.CONFIG_STATUS.BIT14_DONE_PIN $dev]"
puts "=========================================================="
close_hw_target
disconnect_hw_server
close_hw_manager
