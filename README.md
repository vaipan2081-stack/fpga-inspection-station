# FPGA Inspection Station

**A real-time visual inspection system on an FPGA that judges a circuit board PASS or FAIL.** It learns what a good board looks like, then flags boards with a missing chip, a scratch, debris, or an empty slot. It is built in Verilog on the Xilinx ZedBoard (Zynq-7020) and runs the whole decision in hardware.

![inspection results](docs/img/inspection_results.png)

## How it works

1. **Learn:** edge counts from known-good boards set a pass window (mean ± 3σ), separately for Sobel X and Sobel Y.
2. **Inspect:** each board is converted to gray, filtered with Sobel, and its strong-edge pixels are counted in hardware.
3. **Decide:** the control FSM compares the count with the window.

```
count < MIN   -> FAIL, "too few edges"   (missing part, empty slot)
count > MAX   -> FAIL, "too many edges"  (scratch, solder bridge, debris)
otherwise     -> PASS
```

A FAIL lights LED 7, and a `reason` output says why.

## Results (simulation, synthetic boards)

Boards are drawn with ±2 px placement jitter, uneven lighting and camera noise. 30 held-out good boards, 20 boards per defect type:

| Case | Rejected |
| --- | --- |
| Good boards (false rejects) | 0 / 30 |
| Scratch | 100% |
| Empty slot | 100% |
| Missing chip | 80% |
| Debris | 75% |
| Missing resistor | 0% |
| Solder bridge | 0% |

**Limitation:** a whole-image edge count misses small defects, because they change the count less than normal board-to-board variation. Per-region windows (one per chip or connector) are the next step.

**Verification:** the RTL edge counts and verdicts match the Python model exactly on 16 boards (`tb/tb_inspect.v`), and the decision logic has its own 19-case testbench (`tb/tb_fsm.v`). This is verified in simulation and has not yet been run on the board.

## Try it

```
pip install numpy pillow matplotlib opencv-python
python python/inspection_demo.py     # learn the window, evaluate, draw the figure
python python/live_camera.py         # webcam demo: T = teach a good part, I = inspect
sh scripts/run_tests.sh              # simulation tests (needs Icarus Verilog)
sh scripts/run_tests.sh full         # adds the PCB boards through the real RTL
```

To load the learned window into the FPGA, `inspection_demo.py` prints the exact Vivado flags. Pass them as the fourth argument to `scripts/build.tcl`. Details are in [docs/13_inspection_station.md](docs/13_inspection_station.md).

## Why an FPGA

At 30 frames per second a conveyor leaves 33 ms per frame. A parallel multiply-accumulate unit processes a 1080p frame in about 21 ms, while a sequential one needs about 187 ms. The parallel unit meets the deadline. (Calculated from the measured cycles per pixel, not simulated.)

## Under the hood: the image pipeline

The inspection station runs on an image processing pipeline built as a group course project (EEE F314, BITS Pilani Hyderabad):

UART input → RGB to gray → frame buffers (block RAM) → 3×3 convolution with line buffers → threshold / histogram equalization → pseudo-colour VGA output (640×480 @ 60 Hz).

The main study compares two convolution engines:

| | Sequential MAC | Parallel MAC |
| --- | --- | --- |
| Multipliers | 1 | 9 |
| Cycles per frame (320×240) | 691,525 | 77,128 |

Post-route (parallel): 1,034 LUTs (1.94%), 49 block RAM tiles (35%), 15 DSP slices, 0.216 W. Timing at 100 MHz missed by 0.083 ns on 5 paths.

My part of the group project was the control FSM, edge alert, threshold, histogram equalization, Python golden model and testbenches. The inspection-station extension is my own work.

### Folder layout

```
rtl/            Verilog design
tb/             self-checking testbenches
python/         golden model, inspection demo, live camera, test-image makers
constraints/    zedboard.xdc pins + power-up picture
scripts/        run_tests.sh, build.tcl, compare.tcl
docs/           the guide, chapter by chapter
images/         test pictures
```

### Board controls

| Control | Function |
| --- | --- |
| SW1–SW0 | filter: 00 Sobel X, 01 Sobel Y, 10 Gaussian, 11 sharpen |
| SW3–SW2 | 00 convolution, 01 threshold, 10 histogram equalization, 11 copy |
| SW5–SW4 | palette: gray, heat, jet, ice |
| SW6 | 0 processed image, 1 original |
| BTNC / BTND | run again / reset |
| LED7 | FAIL (verdict of the most recent run) |

To judge one board on the ZedBoard, press BTNC once with Sobel X selected and once with Sobel Y selected, and watch LED 7 after each.

### Documentation

Chapter guides are in [docs/](docs/). Start with [13. Inspection station](docs/13_inspection_station.md).