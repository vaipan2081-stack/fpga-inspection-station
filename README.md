# FPGA-Based Image Processing System

EEE F314 FPGA-Based System Design project, Group 3 (P2), BITS Pilani Hyderabad.
Xilinx ZedBoard (Zynq-7020), Verilog.

A 320×240 image is sent from a laptop over UART, converted to grayscale, stored in on-chip block RAM, processed by a hardware filter, and shown on a VGA monitor. The main study compares two versions of the 3×3 convolution engine: **sequential** (1 multiplier, 9 cycles per pixel) and **parallel** (9 multipliers, 1 pixel per cycle).

![system](docs/img/block_diagram.png)

## Status

Every module is written and passes its self-checking testbench, bit-exact against the Python model. The full system also passes a simulation that touches only the board pins. Still to do on the lab PCs: build the bitstream, test on the board, and run the Vivado comparison (`scripts/compare.tcl`).

| Result (simulation, full 320×240 frame) | Sequential | Parallel |
| --- | --- | --- |
| Cycles per frame | 691,525 | 77,128 |
| Cycles per pixel | 9.00 | 1.00 |
| DSP48 (Yosys estimate; Vivado to confirm) | 1 | 9 |

## Folder layout

```
rtl/            Verilog design (one module per file, every file explained in comments)
tb/             self-checking testbenches
python/         golden model, test-vector maker, image sender, picture tools
sim/vectors/    test inputs and expected outputs (made by python/make_vectors.py)
constraints/    zedboard.xdc pins + scene_gray.mem (picture shown at power-up)
scripts/        run_tests.sh, build.tcl (bitstream), compare.tcl (seq vs par results)
docs/           the guide, chapter by chapter, in plain language
images/         test pictures
```

## Quick start

```
pip3 install numpy pillow pyserial
sh scripts/run_tests.sh                                   # every line should say PASS
vivado -mode batch -source scripts/build.tcl -tclargs 1   # lab PC: bitstream in build/top.bit
vivado -mode batch -source scripts/compare.tcl            # lab PC: results/compare.csv
python3 python/send_image.py photo.jpg --port <serial port>
```

## Application: inspection station

The edge alert is now a pass/fail **window** (too few edges = something missing, too many = scratch / bridge / debris), learned from known-good boards. See [chapter 13](docs/13_inspection_station.md).

```
python3 python/inspection_demo.py            # learn the window, evaluate, draw docs/img/inspection_results.png
sh scripts/run_tests.sh full                 # includes tb_fsm and tb_inspect (RTL vs the Python model)
python3 python/live_camera.py                # webcam: T = teach a good part, I = inspect
```

## Controls

| Control | Function |
| --- | --- |
| SW1–SW0 | filter: 00 Sobel X, 01 Sobel Y, 10 Gaussian, 11 sharpen |
| SW3–SW2 | 00 convolution, 01 threshold, 10 histogram equalization, 11 copy |
| SW5–SW4 | palette: 00 gray, 01 heat, 10 jet, 11 ice |
| SW6 | 0 processed image, 1 original |
| BTNC / BTND | run again / reset |
| LED0 / 1 / 2 / 3 | receiving / processing / done / UART error |
| LED6–4 | FSM state |
| LED7 | edge alert (Sobel found more than 2,400 edge pixels) |

UART wiring (3.3 V adapter only): adapter TX → JA1, GND → GND.

## The guide

0. [The whole project on one page](docs/00_one_page.md)
1. [The basics](docs/01_basics.md)
2. [How the system fits together](docs/02_system_overview.md)
3. [UART input](docs/03_uart_input.md)
4. [Grayscale, fixed point and memory](docs/04_grayscale_memory.md)
5. [Convolution and line buffers](docs/05_convolution.md)
6. [Sequential vs parallel MAC](docs/06_mac_comparison.md)
7. [Thresholding and histogram equalization](docs/07_threshold_histogram.md)
8. [Control FSM and edge alert](docs/08_fsm_decision.md)
9. [VGA and pseudo-colour](docs/09_vga_palette.md)
10. [Testing](docs/10_testing.md)
11. [Lab guide](docs/11_lab_guide.md)
12. [Interview questions](docs/12_interview_questions.md)
13. [Application: a factory inspection station](docs/13_inspection_station.md)
