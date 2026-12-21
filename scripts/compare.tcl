# compare.tcl - THE HEADLINE RESULT: sequential vs parallel MAC.
#
# Synthesizes and implements the convolution engine ON ITS OWN
# ("out-of-context": as if it were the whole chip) four times:
#     sequential with DSP, parallel with DSP,
#     sequential LUT-only, parallel LUT-only   (-max_dsp 0)
# For each it records DSP48, LUT, FF, LUTRAM counts and the worst slack.
#
# HOW Fmax IS MEASURED
# We ask for a clock that is too fast (TARGET_NS, e.g. 3 ns = 333 MHz).
# Vivado reports the worst negative slack (WNS): how late the slowest
# path is.  The fastest clock that would work is then
#     Fmax = 1000 / (TARGET_NS - WNS)   MHz
#
# Run in the lab:
#     vivado -mode batch -source scripts/compare.tcl
# Results: results/compare.csv and one report folder per run.

set part      xc7z020clg484-1
set TARGET_NS 3.0
file mkdir results

set csv [open results/compare.csv w]
puts $csv "variant,dsp_mode,DSP48,LUT,FF,LUTRAM,CARRY4,WNS_ns,Fmax_MHz"

foreach variant {0 1} {
    foreach dsp {yes no} {
        set name [expr {$variant == 0 ? "sequential" : "parallel"}]
        set tag  "${name}_dsp_${dsp}"
        set dir  results/$tag
        file mkdir $dir
        close_project -quiet

        read_verilog [list rtl/conv_window.v rtl/mac_seq.v rtl/mac_par.v rtl/conv_out.v rtl/conv_engine.v]
        if {$dsp == "yes"} {
            synth_design -top conv_engine -part $part -mode out_of_context -generic VARIANT=$variant
        } else {
            synth_design -top conv_engine -part $part -mode out_of_context -generic VARIANT=$variant -max_dsp 0
        }
        create_clock -period $TARGET_NS -name clk [get_ports clk]
        opt_design
        place_design
        route_design

        report_utilization    -file $dir/utilization.txt
        report_timing_summary -file $dir/timing.txt
        report_timing -max_paths 3 -file $dir/critical_path.txt

        set n_dsp  [llength [get_cells -hier -quiet -filter {PRIMITIVE_GROUP == ARITHMETIC}]]
        set n_lut  [llength [get_cells -hier -quiet -filter {PRIMITIVE_GROUP == LUT}]]
        set n_ff   [llength [get_cells -hier -quiet -filter {PRIMITIVE_GROUP == FLOP_LATCH}]]
        set n_dmem [llength [get_cells -hier -quiet -filter {PRIMITIVE_GROUP == DMEM}]]
        set n_cy   [llength [get_cells -hier -quiet -filter {PRIMITIVE_GROUP == CARRY}]]
        set wns    [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
        set fmax   [format "%.1f" [expr {1000.0 / ($TARGET_NS - $wns)}]]

        puts $csv "$name,$dsp,$n_dsp,$n_lut,$n_ff,$n_dmem,$n_cy,$wns,$fmax"
        flush $csv
        puts "### $tag : DSP=$n_dsp LUT=$n_lut FF=$n_ff WNS=$wns Fmax=$fmax MHz"
    }
}
close $csv
puts "Done. Open results/compare.csv"
