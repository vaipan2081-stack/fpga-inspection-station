# 4. Grayscale, fixed-point maths and memory

Files: `rtl/rgb2gray.v`, `rtl/bram_tdp.v`, `rtl/frame_reader.v`, `rtl/frame_writer.v`

## Fixed-point arithmetic

Human eyes are most sensitive to green, so gray is a weighted sum:

    gray = 0.299 R + 0.587 G + 0.114 B

FPGAs have no cheap way to do decimals. The trick is called **fixed point**: multiply the decimals by a power of two, round to whole numbers, and divide by the same power of two at the end. Dividing by a power of two is free in hardware: it is just a **right shift** (dropping the lowest bits, no logic at all).

    0.299 × 256 = 76.5 → 77      0.587 × 256 = 150.3 → 150      0.114 × 256 = 29.2 → 29

    gray = (77 R + 150 G + 29 B) >> 8

77 + 150 + 29 = 256 exactly, so white (255, 255, 255) gives exactly 255. The error compared with the decimal formula is at most 1 gray level.

**Bit widths**: the biggest product is 150 × 255 = 38,250, which fits in 16 bits. The biggest sum is 256 × 255 = 65,280, which still fits in 16 bits. After `>> 8` we keep bits [15:8], the gray value.

The module is a **2-stage pipeline**: multiply in one cycle, add and shift in the next. The pixel's address is passed along through the same stages so it arrives together with the gray value.

## Block RAM (`bram_tdp.v`)

A frame buffer is just a big array: `reg [7:0] mem [0:76799]`. How you **read** it decides whether Vivado builds it from BRAM or from thousands of flip-flops:

```verilog
always @(posedge clk) begin
    if (we) mem[addr] <= din;
    dout <= mem[addr];          // read is REGISTERED: data comes 1 cycle later
end
```

BRAM can only do **synchronous reads**: you give the address on one edge and get the data after the next edge. If you wrote `assign dout = mem[addr]` (an instant read), Vivado could not use BRAM, and 614,400 bits of flip-flops would not fit on the chip. This is called **BRAM inference**: writing the code in the pattern the tool recognises.

**True dual-port** means two complete ports (A and B), each able to read or write every cycle. Frame buffer A: port A is written by the UART path and read by the pipeline; port B is read by the display. Frame buffer B: port A is written by the pipeline, port B is read by the display.

`INIT_FILE` loads a picture into the memory when the FPGA is programmed, so the screen shows something even before you send an image.

## Memory budget

| Memory | Size | Built from | BRAM36 blocks |
| --- | --- | --- | --- |
| Frame buffer A | 76,800 × 8 bits | BRAM | 19 |
| Frame buffer B | 76,800 × 8 bits | BRAM | 19 |
| Line buffers | 2 × 320 × 8 bits | LUTRAM | 0 |
| Histogram table | 256 × 17 bits | LUTRAM | 0 |
| Map table | 256 × 8 bits | LUTRAM | 0 |
| **Total** | | | **38 of 140** |

Each BRAM36 holds 32 Kbit of data (plus 4 Kbit of parity bits we don't use) = 4,096 bytes. 76,800 ÷ 4,096 = 18.75, so 19 blocks per buffer.

## Reading a frame with a handshake (`frame_reader.v`)

The reader walks addresses 0 to 76,799 and offers each pixel on a valid/ready stream. The difficulty: BRAM data arrives **one cycle after** the address. If the receiver says "not ready" during that cycle, the pixel would be lost.

The fix is a tiny **FIFO** (first-in, first-out queue) of 4 entries. The reader only asks BRAM for another pixel when it is sure there will be room for it:

    issue a read only if (pixels in FIFO + reads in flight) < 3

So a pixel is never lost, and when the receiver is always ready the reader still delivers one pixel per cycle. `tb_reader.v` tests this by making the receiver refuse pixels at random 25% of the time.

`frame_writer.v` is simpler: BRAM can accept a write every cycle, so it is always ready and just counts addresses.
