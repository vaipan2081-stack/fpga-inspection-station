# 0. The whole project on one page

Read this first. If you can say everything on this page in your own words, you can explain the project.

## What it does, in one sentence

A laptop sends a photo to the FPGA board over a serial cable; the FPGA turns it gray, runs a filter on it (like edge detection), and shows the result on a monitor.

## The 6 steps

| Step | What happens | Main file |
| --- | --- | --- |
| 1. Receive | The photo arrives one bit at a time on a serial (UART) wire and is turned back into bytes | `uart_rx.v` |
| 2. Make gray | Every 3 bytes (red, green, blue) become 1 gray byte: `(77R + 150G + 29B) / 256` | `rgb2gray.v` |
| 3. Store | The gray photo is saved in on-chip memory: **frame buffer A** | `bram_tdp.v` |
| 4. Filter | A filter reads A, changes every pixel, and saves the result in **frame buffer B** | `conv_engine.v` |
| 5. Decide | A state machine counts the edge pixels; if there are many, **LED 7** turns on | `control_fsm.v` |
| 6. Show | The VGA block reads B and draws it on the monitor, 60 times a second | `vga_display.v` |

## The 4 filters

Each filter looks at every pixel together with its 8 neighbours (a **3×3 window**), multiplies the 9 values by 9 fixed numbers, and adds them up.

| Switches 1–0 | Filter | What you see |
| --- | --- | --- |
| 00 | Sobel X | vertical edges glow white |
| 01 | Sobel Y | horizontal edges glow white |
| 10 | Gaussian | the picture gets softer (blur) |
| 11 | Sharpen | details get crisper |

Switches 3–2 can also pick **threshold** (pure black and white) or **histogram equalization** (more contrast) instead of a 3×3 filter.

## The 2 clever ideas

**1. Line buffers.** Pixels come in one row at a time, but a 3×3 window needs 3 rows. So the filter remembers the last 2 rows in two small memories. Each new pixel plus the two pixels above it make a column of 3, which slides into the 3×3 window. Every pixel is read from memory only once.

**2. Two ways to do the maths.** The 9 multiplications can be done:
- **one after another with 1 multiplier**: small, but 9 clock cycles per pixel, or
- **all at once with 9 multipliers**: 9× bigger, but 1 pixel per clock cycle.

We built both, and they give exactly the same pictures. Comparing their size and speed is the main result of the project.

| | 1 multiplier | 9 multipliers |
| --- | --- | --- |
| Clock cycles per pixel | 9 | 1 |
| Time for one picture | 6.9 ms | 0.77 ms |
| Multiplier blocks (DSP48) used | 1 | 9 |

## How we know it works

A Python program computes the exact answer for every pixel. For every block, a test sends pictures into the Verilog and checks that **every output pixel is exactly equal** to the Python answer. All 10 tests pass.

## The 30-second explanation

> "We send a photo to the FPGA over UART. It's converted to grayscale and stored in block RAM. A 3 by 3 convolution engine filters it, using line buffers so each pixel is read only once, and a VGA controller shows the result. An FSM counts edge pixels and lights an LED if there are many. We built the multiply part two ways, with 1 multiplier and with 9, and compared them: the 9-multiplier version is 9 times faster and uses 9 times the DSP blocks. Everything is checked pixel by pixel against a Python model."
