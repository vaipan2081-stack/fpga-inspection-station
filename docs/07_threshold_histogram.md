# 7. Thresholding and histogram equalization

Files: `rtl/binarize.v`, `rtl/hist_eq.v`

![binarize and histogram equalization](img/bin_hist.png)

## Thresholding (binarize)

    out = 255 if pixel >= threshold, else 0

The image becomes pure black and white. The threshold is fixed at 128 (the middle of 0–255). It is one compare and one register stage.

## Histogram equalization

A **histogram** counts how many pixels have each gray level (0 to 255). A dull, low-contrast image uses only a narrow range of levels. **Equalization** spreads those levels over the full 0–255 range, so the image gets more contrast.

![histograms before and after](img/histograms.png)

It needs **two passes** over the image, because you must have counted every pixel before you can decide where any level should go.

**Pass 1: count.** For every pixel `v`: `hist[v] = hist[v] + 1`.

**Between the passes (256 cycles): build the map.** The **CDF** (cumulative distribution) is the running total: `cdf[v]` = number of pixels with level ≤ v. The new level is

    new[v] = cdf[v] × 255 / N        (N = 76,800 pixels)

**Pass 2: map.** Every pixel is replaced by `new[pixel]`. It streams exactly like any other filter.

### Two hardware tricks worth explaining

**1. No divider.** Division is big and slow in hardware. N is a constant, so `× 255 / N` is the same as multiplying by a constant and shifting:

    MULT = 255 × 2^24 / 76,800 = 55,706        new = (cdf × MULT) >> 24

The tool works out MULT when it builds the design; the hardware only multiplies by a constant.

**2. The read-modify-write hazard.** Counting means: read `hist[v]`, add 1, write it back. If the table were in BRAM (1-cycle read delay) and two pixels in a row had the same value, the second would read the count *before* the first had written its +1. One count would be lost. This is a **read-after-write hazard**. We avoid it by keeping the table in LUTRAM, which reads in the same cycle, so read, add and write all happen in one cycle. (With BRAM you would need **forwarding**: detecting the repeat and using the just-computed value instead of the stale one.)

**A simplification to mention honestly.** The textbook formula subtracts the smallest non-zero CDF value so the darkest level maps to exactly 0. We skip that step (it needs a real divider). The effect is that the darkest level maps slightly above 0. The Python model uses the same formula, so the hardware still matches it exactly.
