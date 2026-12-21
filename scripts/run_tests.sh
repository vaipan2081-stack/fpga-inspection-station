#!/bin/sh
# run_tests.sh - runs every testbench and prints PASS / FAIL for each.
# Usage (from the project folder):   sh scripts/run_tests.sh
# Add "full" to also run the slow full-size (320x240) tests:
#                                     sh scripts/run_tests.sh full
# Needs: iverilog (Icarus Verilog, use -g2012), python3 with numpy + pillow.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
python3 python/make_test_images.py >/dev/null
python3 python/gen_palette_rom.py  >/dev/null
python3 python/make_vectors.py     >/dev/null
cd sim

run() {   # run <name> <iverilog options...>
    name=$1; shift
    iverilog -g2012 -I../rtl -o "$name.vvp" "$@" ../rtl/*.v
    vvp -n "$name.vvp" | grep -E "^(PASS|FAIL)" || echo "FAIL $name (no result)"
}

run input     ../tb/tb_input.v
run reader    ../tb/tb_reader.v
run fsm       ../tb/tb_fsm.v
run conv_seq  -Ptb_conv.VARIANT=0 ../tb/tb_conv.v
run conv_par  -Ptb_conv.VARIANT=1 ../tb/tb_conv.v
run proc_seq  -Ptb_proc.VARIANT=0 ../tb/tb_proc.v
run proc_par  -Ptb_proc.VARIANT=1 ../tb/tb_proc.v
run palette   ../tb/tb_palette.v
run vga       ../tb/tb_vga.v
run top_seq   -Ptb_top.VARIANT=0 ../tb/tb_top.v
run top_par   -Ptb_top.VARIANT=1 ../tb/tb_top.v

if [ "$1" = "full" ]; then
    S="-Ptb_conv.W=320 -Ptb_conv.H=240 -Ptb_conv.STALL=0 -Ptb_conv.IMG=\"scene\""
    run conv_seq_full $S -Ptb_conv.VARIANT=0 ../tb/tb_conv.v
    run conv_par_full $S -Ptb_conv.VARIANT=1 ../tb/tb_conv.v
    # inspection station: 16 PCB boards through Sobel X and Y, RTL vs Python model
    python3 ../python/inspection_demo.py --export --no-figure >/dev/null
    run inspect_par ../tb/tb_inspect.v
    run proc_full -Ptb_proc.W=320 -Ptb_proc.H=240 -Ptb_proc.IMG=\"scene\" \
        -Ptb_proc.INIT=\"vectors/scene_gray.hex\" -Ptb_proc.EDGES=2605 ../tb/tb_proc.v
fi
python3 ../python/frame_to_png.py vga_frame.hex ../images/sim_vga_heat.png >/dev/null 2>&1 || true
