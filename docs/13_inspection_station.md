# 13. Application: a factory inspection station

The pipeline you built (gray conversion, Sobel, threshold, histogram EQ,
palettes, edge alert) is the core of a **machine-vision inspection station**:
a camera looks at each circuit board on a conveyor and the FPGA says
**PASS** or **FAIL** in less than a millisecond.

![results](img/inspection_results.png)

## 1. How each block is used

| Block | Job in the inspection station |
| --- | --- |
| RGB to gray, frame buffer A | the camera picture, stored for processing |
| Histogram equalization | evens out dim or uneven factory lighting (view it, or run it first in a later version) |
| Sobel X / Sobel Y | find the outlines of chips, resistors, traces and pins. X sees vertical edges, Y sees horizontal edges |
| Edge counter | counts the strong-edge pixels (`edge_density.v`) |
| **Control FSM, DECIDE state** | **compares the count with the golden window and raises FAIL** (new in this chapter) |
| Pseudo-colour + VGA | shows the operator the edge map or the picture |
| Parallel MAC | keeps up with the conveyor (section 5) |

## 2. The decision: a golden window

The old alert said "more than 2,400 edge pixels". That is not enough for
inspection, because a **missing** part removes edges. The FSM now checks a
window learned from known-good boards:

```
count < MIN             -> FAIL, reason 1  "too few edges"  (missing part, empty slot)
count > MAX             -> FAIL, reason 2  "too many edges" (scratch, solder bridge, debris)
MIN <= count <= MAX     -> PASS
```

Sobel X and Sobel Y have **separate windows** (`DENSITY_MIN` / `DENSITY_LIMIT`
and `DENSITY_MIN_Y` / `DENSITY_LIMIT_Y`), because they count different numbers
of pixels on the same board. A board is rejected if either run fails. LED 7 is
the FAIL light; the `reason` output shows why (it is not on an LED, because
all 8 are used). **LED 7 shows the verdict of the most recent run only**, so to
judge one board on the ZedBoard you press RUN with Sobel X selected and again
with Sobel Y selected, and watch LED 7 after each.

**Backward compatible:** with the default parameters (`MIN = 0`, Y = X) the
machine behaves exactly like the original alert, and all the old tests pass
unchanged.

## 3. Learning the window (calibration)

```
python3 python/inspection_demo.py            # calibrate, evaluate, draw the figure
python3 python/inspection_demo.py --export   # also write the RTL test vectors
```

It draws 30 known-good boards, counts the strong edges after Sobel X and
Y, and sets the window to **mean +- 3 sigma**. With the default seeds:

| | mean | sigma | window |
| --- | --- | --- | --- |
| Sobel X | 3950 | 112 | 3614 .. 4287 |
| Sobel Y | 6062 | 87 | 5803 .. 6322 |

The script prints the exact flags for Vivado:

```
vivado -mode batch -source scripts/build.tcl -tclargs 1 constraints/scene_gray.mem build \
  "-generic DENSITY_MIN=3614 -generic DENSITY_LIMIT=4287 -generic DENSITY_MIN_Y=5803 -generic DENSITY_LIMIT_Y=6322"
```

On a real line you would do the same with 30 photos of good boards from your own camera
and lamp. The window then belongs to that setup.

## 4. Results (synthetic boards)

The pictures are drawn by `python/make_pcb_images.py` with realistic nuisances:
+-2 pixel placement jitter, lamp brightness 0.90 to 1.10 with a left-to-right
ramp, and camera noise. 30 held-out good boards and 20 boards per defect type:

| Case | Rejected (X or Y) |
| --- | --- |
| good boards (false rejects) | 0 / 30 |
| scratch | 20 / 20 (100 %) |
| no board in the slot | 20 / 20 (100 %) |
| missing chip | 16 / 20 (80 %) |
| debris (dust, specks) | 15 / 20 (75 %) |
| missing resistor | 0 / 20 (0 %) |
| solder bridge | 0 / 20 (0 %) |

**Read this honestly.** A whole-image edge count catches defects that change
the picture a lot (a scratch, a missing chip, an empty slot). It cannot see
*small* defects: a single resistor or a solder bridge changes the count by
less than the normal board-to-board variation, so they hide inside the window.
Tightening the window (`--k 2`) catches more, but starts rejecting good boards.
The scatter plot shows why: good boards and the small defects lie on the same
diagonal.

## 5. Why the parallel MAC matters here

A conveyor at 30 frames per second leaves 33 ms per frame. At 100 MHz:

| Resolution | Sequential MAC (9 cycles/pixel) | Parallel MAC (1 cycle/pixel) | Meets 33 ms? |
| --- | --- | --- | --- |
| 320 x 240 | 6.9 ms | 0.77 ms | both |
| 1920 x 1080 | about 187 ms | about 21 ms | parallel only |

(The 1080p numbers are calculated from the measured cycles per pixel, not simulated.)

## 6. How it was verified

* `tb/tb_fsm.v` - 19 cases drive the FSM directly: both windows, the exact
  boundary values, no verdict for non-edge runs, and a FAIL cleared by a later
  good run. It was also run against two deliberately broken versions of the
  FSM and caught both.
* `tb/tb_inspect.v` - loads 16 boards into frame buffer A and runs Sobel X and
  Y through the real RTL. The edge counts must match the Python model exactly
  and the verdicts (alert and reason) must match. 32 runs, all match. Run it with
  `sh scripts/run_tests.sh full`.

## 7. Live demo on the laptop webcam

`python/live_camera.py` has two new keys:

* **T** - teach: hold a good part still; it learns the window from 30 frames.
* **I** - inspect: a green PASS or red FAIL frame, with the reason on screen.

This runs on the laptop with the same integer maths as the board. It is not
the FPGA. (It was tested with synthetic frames; real webcam noise is larger, so the
window is at least +-5 % of the mean.)

## 8. Limits and next steps

* **One operation per pass.** The FPGA applies one filter per run (frame
  buffer A to B). A "blur, then Sobel" chain would need B copied back to A,
  which is not built. The inspection numbers above use Sobel on the raw gray
  image, exactly as the hardware does.
* **Input speed.** At 115,200 baud one 320 x 240 colour frame takes about 20 s
  to arrive over UART, so the board cannot yet inspect a moving line. It needs a
  camera interface (or the DDR path from the report's future work).
* **Small defects.** To catch them, count edges inside **regions of interest**
  (one window per chip or connector) instead of over the whole image.
* **Not yet built in Vivado.** The modified FSM and top module are simulated
  (all tests pass) but have not been through synthesis, so timing (the report's
  -0.083 ns at 100 MHz) has not been re-checked. The change is two comparators in
  one state, so no large effect is expected, but re-run `build.tcl` in the lab.
