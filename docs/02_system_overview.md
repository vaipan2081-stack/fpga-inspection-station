# 2. How the whole system fits together

![block diagram](img/block_diagram.png)

## The journey of one picture

1. On the laptop, `send_image.py` resizes a photo to 320×240 and sends it over a USB-to-serial cable plugged into the Pmod JA port: first the two bytes `A5 5A`, then R, G, B for every pixel (230,400 bytes).
2. `uart_rx` turns the serial bits back into bytes.
3. `pixel_packer` groups every three bytes into one pixel and counts the pixels.
4. `rgb2gray` turns each colour pixel into one gray byte, which is written into **frame buffer A**.
5. When the last pixel arrives, the **control FSM** starts a processing pass. `frame_reader` reads frame buffer A from start to end and streams it into the filter chosen with the switches. `frame_writer` writes the result into **frame buffer B**.
6. The whole time, `vga_display` reads frame buffer B (or A, if switch 6 is on), colours it with the chosen palette, and sends it to the monitor 60 times a second.
7. The FSM checks the edge count and LED 7 shows the edge alert.

## The course framework

| Stage | Our modules |
| --- | --- |
| Input / PMOD | Laptop, USB-serial adapter on Pmod JA, switches, buttons |
| FPGA interface | `uart_rx`, `pixel_packer`, `rgb2gray`, `debounce` |
| Processing | `frame_reader`, `conv_engine`, `binarize`, `hist_eq`, `frame_writer` |
| FSM decision / control | `control_fsm`, `edge_density` |
| Output | `vga_display`, `palette_interp`, LEDs |

## Three design decisions to remember

**1. One clock for everything (100 MHz).** VGA needs pixels at about 25 MHz. Instead of making a second clock, the VGA block counts 0, 1, 2, 3 and only does work when the count is 3. That signal is called a **clock enable**. With one clock there are no **clock domain crossings** (signals passing between unrelated clocks), which cause bugs that simulation cannot show.

**2. Two frame buffers.** Processing reads A and writes B. If it read and wrote the same buffer, a 3×3 filter would read pixels it had already overwritten. Each buffer is a **dual-port** BRAM: one port for the pipeline, one for the display, so the display never has to wait.

**3. One handshake everywhere: valid / ready.** Every link that carries pixels between blocks uses three signals:

- `data`: the pixel
- `valid`: "I am offering a pixel" (from the sender)
- `ready`: "I can take a pixel" (from the receiver)

A pixel moves **only on a clock edge where both are 1**. If the receiver is busy, it keeps `ready` at 0 and the sender waits holding the same pixel. This is called **back-pressure**. The sequential MAC needs it: it takes 9 cycles per pixel, so it holds `ready` low for 8 of every 9 cycles. Because every block speaks the same handshake, any filter can be plugged in, and each block can be tested alone. (The industry version of this is AXI-Stream.)

```
cycle:    1    2    3    4    5
valid:    1    1    1    0    1
ready:    1    0    1    1    1
moves?   yes   no  yes   -   yes      (cycle 2: sender holds the same pixel)
```

The UART path is the exception. A serial line cannot be paused, so everything from `uart_rx` to frame buffer A must accept every byte as it comes.

## Image size: why 320 × 240

Gray pixels are 8 bits, so one 320×240 frame is 76,800 bytes = 19 BRAM blocks. Two buffers = 38 of the 140 blocks (27%). 640×480 gray would need 75 blocks per buffer, and two would not fit. 320×240 also scales exactly 2× to the 640×480 screen: each image pixel is drawn as a 2×2 block of screen pixels.
