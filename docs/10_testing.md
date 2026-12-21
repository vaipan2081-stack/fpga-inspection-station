# 10. How everything is tested

Files: `python/golden.py`, `python/make_vectors.py`, `tb/*.v`, `scripts/run_tests.sh`

## The method: golden model + self-checking testbench

1. **Golden model** (`golden.py`): Python/NumPy code that does *exactly* the same integer maths as each hardware block, with the same rounding, the same zero padding and the same bit widths. No floating point. Its output is the "answer key".
2. `make_vectors.py` writes test inputs and the expected outputs into `sim/vectors/*.hex` (one number per line).
3. Each **testbench** (`tb/*.v`) loads the input, drives the hardware, collects every output pixel, and compares it with the expected file. It prints **PASS** or **FAIL** by itself. You never need to stare at waveforms to know if it works; you only open GTKWave to find out *why* something failed.
4. **Bit-exact** means identical integers. "Close enough" is not accepted: a difference of 1 usually means a rounding or sign bug that will grow somewhere else.

Run everything with one command (about 30 seconds):

```
sh scripts/run_tests.sh          # quick tests
sh scripts/run_tests.sh full     # also the full 320x240 tests (about 2 minutes)
```

## What each test proves

| Testbench | What it checks |
| --- | --- |
| `tb_input` | Sends a 32×24 colour image as real serial bits (with a junk byte first). Checks every gray pixel in the BRAM. |
| `tb_reader` | Reader → writer copy while the receiver refuses pixels at random (25% of the time). Proves no pixel is lost or repeated. |
| `tb_conv` | All 4 kernels, both MAC versions, random stalls on **both** sides. Also measures cycles per frame and latency. Run at 16×12 and at full 320×240. |
| `tb_proc` | FSM + pipeline: copy, binarize, histogram (2 passes), convolution. Checks frame buffer B, the edge count and the alert. |
| `tb_palette` | All 256 gray levels × 4 palettes = 1,024 colours. |
| `tb_vga` | Acts as a monitor: uses only the 5 VGA pins to locate each pixel, checks the whole 640×480 frame and the line length (800). Saves the frame as a picture. |
| `tb_top` | The whole chip through its pins only: power-up, send an image over UART, check both frame buffers, the edge count, the alert LED and the RUN button. Both MAC versions. |

**Random stalls** matter. A handshake bug often only appears when `valid` and `ready` drop at an unlucky moment. With a perfect sender and receiver it would never show up.

## Bugs the tests caught (good stories for the viva)

1. **Testbench race condition.** The testbench changed a signal at the same clock edge the hardware sampled it, so the result depended on which ran first. Fix: testbenches change inputs on the *falling* edge, half a cycle away from the rising edge the design uses.
2. **`always @(*)` at time 0.** The kernel table was written with `always @(*)`. In simulation that block only runs when an input *changes*, and the kernel select started at 0 and never changed, so the first run used unknown (`x`) coefficients. Real hardware doesn't have this problem, but simulation must match hardware, so it was rewritten with `assign`.
3. **Signed + unsigned = unsigned.** In the palette, `colour + (difference >>> 4)` mixed an unsigned colour with a signed difference. Verilog then treats the whole expression as unsigned, and `>>>` stops keeping the sign. Fading *towards a darker* colour would have come out wrong. Fixed by making every part signed. Caught by reading the code before the test ran; the test then confirmed all 1,024 colours.
4. **Alert on the wrong filters.** After a Gaussian blur, bright pixels were counted as "edges" and the alert fired. A design mistake rather than a coding one; the decision now only uses edge filters.

## Viewing waveforms

```
cd sim
iverilog -g2012 -I../rtl -o t.vvp ../tb/tb_conv.v ../rtl/*.v
vvp t.vvp
```

To get a waveform, add these lines inside the testbench's `initial` block, re-run, and open the file:

```verilog
$dumpfile("wave.vcd"); $dumpvars(0, tb_conv);
```

```
gtkwave wave.vcd
```

Good signals to look at first in `tb_conv`: `dut.u_win.p`, `dut.w_valid`, `dut.w_ready`, `dut.m_valid`, `dut.m_data`.

## Lint

`verilator --lint-only -Wall` was run on the whole design. The remaining warnings are only about bit widths of comparisons with constants and unused bits. There are no latches, no signals driven twice, and no combinational loops.
