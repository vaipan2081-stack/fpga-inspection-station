# 8. The control FSM and the edge alert

Files: `rtl/control_fsm.v`, `rtl/edge_density.v`, `rtl/proc_pipeline.v`

## What an FSM is

A **finite state machine** is a circuit that is always in exactly one **state** and moves to another state when a condition becomes true. In Verilog it is a register holding the state number, plus a `case` statement saying what to do in each state.

```
            image starts arriving              whole image received
   IDLE  ------------------------->  RX  --------------------------+
    |  ^                                                            |
    |  |  RUN button                                                v
    |  +---------------------------------------------------->  START  (freeze switch settings, start pass 1)
    |                                                               |
    |                                                               v
    |        pass done, op = histogram  --> start pass 2       WAIT1
    |                                       WAIT2 <-------------+   |
    |                                         |                     | pass done, other op
    |                                         v                     v
    +---------------------------------- DECIDE  <-------------------+
                                  (compare edge count with the limit, set the alert)
```

Points worth knowing:

- **The settings are frozen in START.** If you flip a switch while a pass is running, it doesn't affect that pass; it applies to the next run.
- **It runs automatically**: after an image arrives, after reset, and when you press BTNC.
- This is a **Moore-style** FSM: its outputs (busy, done, alert) depend only on the state and registers, not directly on the inputs. That keeps the outputs clean, with no glitches.

## The decision stage

The course asks for an explicit FSM-based decision. Ours:

1. `edge_density` counts the output pixels with value ≥ 128 during a convolution pass.
2. In state DECIDE: if the kernel is an **edge detector** (Sobel X or Sobel Y) **and** the count is above `DENSITY_LIMIT` (default 76,800 ÷ 32 = 2,400 pixels, about 3% of the image), **LED 7 turns on**. Otherwise it turns off.

**Why only for edge kernels?** We found this while testing. After a blur, a "bright pixel" is just a bright pixel, not an edge, and the alert was firing on bright images. Now the decision only uses results that actually mean "edges". It's a good example of a test catching a design mistake, not just a coding mistake.

**What it means:** with Sobel X, our test scene has 2,605 strong-edge pixels → alert on. A blurry or flat image has few edges → alert off. You can demo this live: Sobel X on a detailed photo (LED on), then on a plain wall photo (LED off).

## LEDs

| LED | Meaning |
| --- | --- |
| 0 | receiving an image |
| 1 | processing |
| 2 | done |
| 3 | UART error (bad stop bit) |
| 6–4 | FSM state number (0 IDLE, 1 RX, 2 START, 3 WAIT1, 4 WAIT2, 5 DECIDE) |
| 7 | **edge alert** |

## Choosing the filter (`proc_pipeline.v`)

The reader's pixel stream must go to exactly one filter. A **demultiplexer** sends `valid` only to the chosen one; a **multiplexer** picks that filter's output and its `ready` signal. The other filters see `valid = 0` and do nothing.
