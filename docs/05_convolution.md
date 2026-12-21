# 5. The convolution engine and line buffers

Files: `rtl/conv_window.v`, `rtl/conv_out.v`, `rtl/conv_engine.v`, `rtl/kernel_table.v`

## What a 3×3 convolution does

For every pixel, take the 3×3 block of pixels around it (the **window**), multiply each one by a number from a 3×3 table (the **kernel**, or filter coefficients), and add the 9 products. That sum becomes the new pixel.

```
window             kernel (Sobel X)       result
 10  10  80         -1   0  +1
 10  10  80    ×    -2   0  +2     =  -10+80 -20+160 -10+80 = 280  -> clamp -> 255
 10  10  80         -1   0  +1
```

Different kernels give different effects:

![the 4 kernels](img/kernels.png)

| # | Kernel | Coefficients | Divide by | Abs? | Effect |
| --- | --- | --- | --- | --- | --- |
| 0 | Sobel X | -1 0 1 / -2 0 2 / -1 0 1 | 1 | yes | vertical edges |
| 1 | Sobel Y | -1 -2 -1 / 0 0 0 / 1 2 1 | 1 | yes | horizontal edges |
| 2 | Gaussian | 1 2 1 / 2 4 2 / 1 2 1 | 16 | no | smooth blur |
| 3 | sharpen | 0 -1 0 / -1 5 -1 / 0 -1 0 | 1 | no | sharper detail |

The kernels are **runtime-loadable**: they are just 9 numbers fed into the engine, chosen by switches 0–1. Changing filter does not need a new bitstream.

**Correlation vs convolution.** In maths, "convolution" flips the kernel before multiplying. Image processing hardware usually does not flip it (strictly, that is called **correlation**). We don't flip, and the Python model doesn't either. For Sobel the flip would only change the sign, which the absolute value removes anyway.

## The real problem: getting 9 pixels at once

Pixels arrive one at a time, row by row. The window for row `r` needs rows `r-1`, `r` and `r+1`. Reading 9 pixels from the frame buffer for every output would need 9 memory reads per pixel, but a BRAM has only 2 ports. That is a **memory bandwidth bottleneck**.

## The fix: line buffers

Keep the **last two rows** inside the engine. These are the **line buffers**: two small memories of 320 bytes each.

```
             column c
               |
line2 :  ... [r-2] ...      the row before last
line1 :  ... [r-1] ...      the last row
 new :      [ r ]          the pixel arriving now
```

When pixel `(r, c)` arrives:

1. Read `line1[c]` (the pixel above it) and `line2[c]` (two rows above). Now we have a **column of 3**.
2. Shift that column into a 3×3 grid of registers (the **window**), like a window sliding one step right.
3. Write the new pixel into `line1[c]`, and move the old `line1[c]` into `line2[c]`.

Every pixel is read from the frame buffer **exactly once**. That is the whole idea, and the most likely interview question about this project.

After the column for `(r, c)` is shifted in, the window is centred on `(r-1, c-1)`. So the output is **one row and one pixel behind** the input: 321 pixels of delay. At the end of the image there is no more input to push the last row out, so the engine feeds 321 extra zeros. This is called **draining**.

**Why LUTRAM for the line buffers?** 320 × 8 bits is tiny. LUTRAM can be read in the same cycle as the address is given (unlike BRAM), so the line buffer needs no extra pipeline stage and the logic stays simple. The cost is about 55 LUTs used as memory. A BRAM version would save those LUTs but needs one more pipeline stage and careful handling of the 1-cycle read delay.

## Borders: zero padding

At the image edge, part of the window falls outside the picture. We treat outside pixels as 0 (**zero padding**). The engine tracks the row and column of the window centre and forces the outside taps to 0:

- centre row 0: top row of the window → 0
- centre row 239: bottom row → 0
- centre column 0: left column → 0 (otherwise it would hold pixels from the end of the previous row)
- centre column 319: right column → 0

This keeps the output exactly 320×240, the same as the input.

## Bit widths (why the sum is 21 bits)

| Signal | Range | Bits |
| --- | --- | --- |
| pixel | 0 … 255 | 8 unsigned → 9 signed (a 0 is added in front) |
| coefficient | −128 … 127 | 8 signed |
| one product | −32,640 … 32,385 | 17 signed |
| sum of 9 products | ±293,760 | 20 signed; we use 21 for safety |

The pixel must become signed before multiplying by a negative coefficient. `$signed({1'b0, pixel})` puts a 0 in front so 255 stays +255 instead of being read as −1.

## After the sum (`conv_out.v`)

1. **Round and shift**: `(sum + half) >>> shift`. Shifting right by 4 divides by 16 (Gaussian). Adding half first gives rounding instead of always rounding down. `>>>` is the *arithmetic* shift: it keeps negative numbers negative.
2. **Absolute value** for edge filters: an edge from dark to light gives a positive sum, light to dark a negative one. Both are edges.
3. **Clamp** to 0…255: anything below 0 becomes 0, above 255 becomes 255.
