# 6. The headline result: sequential vs parallel MAC

Files: `rtl/mac_seq.v`, `rtl/mac_par.v`, `scripts/compare.tcl`

A **MAC** (multiply-accumulate) does `total = total + a × b`. A 3×3 filter needs 9 of them per pixel. We built two engines that give **identical** pixels, both proven bit-exact against the Python model. They differ only in how they do the 9 MACs. Both have the same ports, so the comparison is fair.

## Sequential: one multiplier, reused

```
          idx = 0..8
             |
 window --> [9:1 mux] --> pixel ---\
 kernel --> [9:1 mux] --> coeff ---> [ × ] --> [ + ] --> acc --+
                                                 ^-------------+
```

One multiplier does tap 0 in cycle 1, tap 1 in cycle 2, … tap 8 in cycle 9. **9 cycles per pixel.** While busy it holds `in_ready` low, so the window waits (back-pressure). It takes the next window in the same cycle it finishes, so the rate is exactly 9.

**Critical path** (the slowest path, which limits the clock): index register → 9-to-1 multiplexer → multiplier → adder → accumulator register. All of that happens in one cycle.

## Parallel: nine multipliers and an adder tree

```
p0..p8 = 9 multiplies at once                   stage 1
p0+p1, p2+p3, p4+p5, p6+p7, p8                  stage 2   (9 -> 5)
                                                stage 3   (5 -> 3)
                                                stage 4   (3 -> 2)
sum                                             stage 5   (2 -> 1)
```

Adding numbers in pairs is called an **adder tree**. It needs only 4 levels for 9 numbers, instead of a chain of 8 adders. There is a register after every level: this is **pipelining**. Each stage only does one small step per cycle, so the clock can stay fast. A new window enters every cycle, so after the pipeline fills, **one pixel comes out every cycle**.

If the receiver is not ready, the whole pipeline freezes (`en = 0`), so nothing is lost.

## Measured in simulation (exact, full 320×240 frame)

| | Sequential | Parallel |
| --- | --- | --- |
| Multipliers | 1 | 9 |
| Cycles per frame | **691,525** | **77,128** |
| Cycles per pixel | 9.00 | 1.00 |
| Time per frame at 100 MHz | 6.9 ms | 0.77 ms |
| Frames per second possible | 145 | 1,297 |
| First pixel in → first pixel out | 333 cycles | 328 cycles |

**Latency** (time for one pixel to get through) is about the same for both, because it is dominated by the line buffer: the engine must see one full row (320 pixels) plus one pixel before it can produce anything. The MAC adds only 9 or 5 cycles on top.

**Throughput** (pixels per second) is 9× higher for the parallel version. Speed-up = number of multipliers, which is exactly what you would predict.

## Resource estimate (Yosys, before Vivado)

This was produced here with the open-source tool Yosys, mapping to the same Xilinx 7-series parts. **The final numbers for the report must come from Vivado** (`scripts/compare.tcl`), but these show the trend:

| Version | Mode | DSP48 | LUT | FF |
| --- | --- | --- | --- | --- |
| sequential | DSPs allowed | **1** | 439 | 264 |
| parallel | DSPs allowed | **9** | 442 | 261 |
| sequential | LUTs only | 0 | 893 | 264 |
| parallel | LUTs only | 0 | 1,688 | 435 |

What this shows:

- With DSPs, the cost moves almost entirely into DSP slices: **1 vs 9**. LUTs barely change: the multipliers and their registers sit inside the DSP slices, and the adder tree is small. The sequential version is not smaller in LUTs because it needs two 9-to-1 multiplexers (to pick the pixel and the coefficient) plus a counter, and those are built from LUTs.
- With DSPs switched off (`-max_dsp 0`), the multipliers are built from LUTs and the parallel version needs about **1.9× the LUTs**. That is the area cost of 9× the speed.
- Either way, the convolution engine uses under 5% of the chip's 220 DSPs and 53,200 LUTs.

### The whole design (Yosys estimate, parallel version)

| Resource | Used | Available | % |
| --- | --- | --- | --- |
| LUT | ~1,600 | 53,200 | 3% |
| Flip-flop | ~920 | 106,400 | 1% |
| BRAM36 | 38 | 140 | 27% |
| DSP48 | 17 | 220 | 8% |

The 17 DSPs are 9 in the convolution engine, plus small multipliers in grayscale conversion, the palette and the histogram. That is why the comparison builds the **convolution engine on its own**: so the other blocks don't blur the difference between the two versions.

## How to measure in the lab (fills in the final table)

```
vivado -mode batch -source scripts/compare.tcl
```

It builds the engine alone ("out-of-context") 4 times and writes `results/compare.csv` with DSP, LUT, FF, worst slack and **Fmax** for each. Fmax is found by asking for a clock that is too fast (3 ns = 333 MHz) and reading how late the slowest path is:

    Fmax = 1000 / (3.0 − WNS)  MHz        (WNS is negative when timing fails)

What to expect, and why:

- **Sequential**: the mux → multiply → add path happens in one cycle, so Fmax is limited by it.
- **Parallel**: every stage is short and registered, so its Fmax should be **equal or higher**, even though it has 9× more multipliers. More hardware does not mean slower, as long as it is pipelined.
- Open `results/*/critical_path.txt` to see exactly which path limits each design. Be able to name it in the viva.

## Which is better?

Neither. It is a trade-off:

| Need | Choose |
| --- | --- |
| Few DSPs, plenty of time | Sequential |
| High frame rate or big images | Parallel |

At 320×240 even the sequential engine (6.9 ms) is faster than one screen refresh (16.7 ms), so both work for this demo. The reason to go parallel is **scaling**: 1080p at 60 fps is 124 million pixels per second. The sequential engine would need a 1.1 GHz clock, which this FPGA cannot reach. The parallel engine needs 124 MHz, which is close to its range.

A middle option, worth mentioning in an interview: **3 multipliers**, one kernel row per cycle, giving 3 cycles per pixel and 3 DSPs.
