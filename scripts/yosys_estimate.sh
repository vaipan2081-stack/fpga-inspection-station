#!/bin/sh
# Quick resource estimate with the open-source Yosys tool (NOT Vivado).
# Usage: sh scripts/yosys_estimate.sh   (run from the project folder)
# Vivado numbers will differ a little; use Vivado for the report.
for V in 0 1; do
  for DSP in 1 0; do
    if [ $DSP = 1 ]; then NODSP=""; else NODSP="-nodsp"; fi
    yosys -q -p "read_verilog -Irtl rtl/conv_window.v rtl/mac_seq.v rtl/mac_par.v rtl/conv_out.v rtl/conv_engine.v; \
      chparam -set VARIANT $V conv_engine; synth_xilinx -family xc7 -top conv_engine $NODSP; tee -o sim/yosys_v${V}_dsp${DSP}.txt stat" >/dev/null 2>&1
  done
done
