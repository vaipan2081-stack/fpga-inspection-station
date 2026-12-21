# build.tcl - builds the bitstream for the ZedBoard in one go.
#
# In the lab, open the Vivado Tcl shell (or "vivado -mode batch") in the
# project folder and run:
#     vivado -mode batch -source scripts/build.tcl -tclargs 1
# The last number picks the MAC: 1 = parallel (default), 0 = sequential.
#
# Results go to build/: top.bit (the bitstream), utilization.txt,
# timing.txt.  Then program the board from the Hardware Manager.

#
# Optional 2nd and 3rd arguments (used by scripts/demo.ps1):
#     -tclargs <variant> <path/to/scene_gray.mem> <output folder>
# The .mem file must be named scene_gray.mem (Vivado matches it by name).

# Optional 4th argument: the INSPECTION WINDOW learned by python/inspection_demo.py
# (it prints this exact string).  Quote it as one argument:
#     -tclargs 1 constraints/scene_gray.mem build "-generic DENSITY_MIN=3614 -generic DENSITY_LIMIT=4287 -generic DENSITY_MIN_Y=5803 -generic DENSITY_LIMIT_Y=6322"
# Without it the design keeps the original "more than 3 % edges" alert.

set variant 1
if {[llength $argv] > 0} { set variant [lindex $argv 0] }
set mem constraints/scene_gray.mem
if {[llength $argv] > 1} { set mem [lindex $argv 1] }
set out build
if {[llength $argv] > 2} { set out [lindex $argv 2] }
set window {}
if {[llength $argv] > 3} { set window [lindex $argv 3] }
set part xc7z020clg484-1
file mkdir $out

read_verilog [glob rtl/*.v]
read_xdc constraints/zedboard.xdc
# the picture shown at power-up; Vivado finds it by name
read_mem $mem

synth_design -top top -part $part -include_dirs rtl -generic VARIANT=$variant {*}$window
opt_design
place_design
phys_opt_design
route_design

report_utilization    -file $out/utilization.txt
report_timing_summary -file $out/timing.txt
report_timing -max_paths 5 -file $out/critical_paths.txt
report_power          -file $out/power.txt
write_bitstream -force $out/top.bit

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "=========================================================="
puts " Bitstream: $out/top.bit   (VARIANT=$variant)"
puts " Worst negative slack at 100 MHz: $wns ns  (must be >= 0)"
puts "=========================================================="
