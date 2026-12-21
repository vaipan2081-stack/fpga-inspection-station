# 3. Getting the image in: UART

Files: `rtl/uart_rx.v`, `rtl/pixel_packer.v`, `python/send_image.py`

## What UART is

UART (universal asynchronous receiver-transmitter) sends bytes one bit at a time over a single wire. "Asynchronous" means there is **no clock wire**: both sides just agree on the speed, the **baud rate** (bits per second). We use 115,200 baud.

One byte on the wire, called **8N1** (8 data bits, no parity bit, 1 stop bit):

```
line idles at 1
 ___     ___ ___ ___ ___ ___ ___ ___ ___ ___________
    |___|d0 |d1 |d2 |d3 |d4 |d5 |d6 |d7 | stop (1)
   start(0)                               
```

So each byte costs 10 bits. 230,400 bytes × 10 bits ÷ 115,200 baud = **20 seconds** per image.

## How the receiver works (`uart_rx.v`)

At 100 MHz, one bit lasts 100,000,000 ÷ 115,200 = **868 clock cycles**.

1. Wait for the line to go from 1 to 0 (the start bit begins).
2. Wait **half a bit** (434 cycles) to reach the middle of the start bit. If the line is still 0, it is a real start bit, not a glitch.
3. Then wait one full bit (868 cycles) eight times, sampling each data bit in its middle. The middle is used because it is furthest from the moments when the line changes, so it is the most reliable point.
4. Check the stop bit is 1. If it is not, raise `err` (a **framing error**: the speeds don't match, or there is noise).

Bits arrive lowest bit first, so each new bit is shifted in from the top: `shreg <= {rx, shreg[7:1]}`.

## Metastability and the two flip-flops

The serial line changes whenever the laptop wants, not in step with our clock. If it changes exactly at a clock edge, the first flip-flop can end up **metastable**: stuck between 0 and 1 for a short time. We pass the signal through **two flip-flops in a row** (a **2-FF synchronizer**). The first may go metastable, but it has a whole clock cycle to settle before the second one reads it. Every signal from outside (UART pin, switches, buttons) goes through one of these.

## From bytes to pixels (`pixel_packer.v`)

- The laptop first sends `A5 5A`, the **header**. The packer ignores everything until it sees this. Without it, one lost byte at the start would shift R→G→B for the whole image.
- Then it collects R, G, B, and on every third byte outputs one 24-bit pixel with its address (0 to 76,799).
- If no byte arrives for 0.1 s in the middle of an image (cable pulled), it gives up and waits for a new header. This is a **timeout**.

## Wiring the adapter

Use a **3.3 V** USB-to-serial adapter (CP2102 or FT232). A 5 V one can damage the FPGA pin.

| Adapter | ZedBoard Pmod JA |
| --- | --- |
| TX | JA1 (top row, first pin) |
| GND | GND (pin 5) |
| VCC | **leave unconnected** |

The adapter's TX ("transmit") goes to our receive pin. Data only flows one way, laptop to board, so only TX and GND are needed.

**Why not the ZedBoard's own USB-UART port?** That chip is wired to the ARM processor (PS), not to the FPGA fabric (PL). A design that only uses the PL cannot reach it.
