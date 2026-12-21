# 1. The basics you need first

This chapter explains the words used everywhere else. Read it once, slowly.

## What an FPGA is

A normal processor runs a program one instruction at a time. An FPGA has no program. It is a chip full of small, unconnected building blocks, and the **bitstream** you load tells it how to wire them together. Once wired, the circuit runs all its parts **at the same time**, on every clock tick.

The building blocks on our chip (Zynq-7020):

| Block | What it is | How many | We use it for |
| --- | --- | --- | --- |
| **LUT** (look-up table) | A tiny memory that can act as *any* logic function of up to 6 inputs | 53,200 | All the logic: comparisons, muxes, small adders |
| **FF** (flip-flop) | Stores 1 bit. Updates only on the clock edge | 106,400 | Registers: counters, pipeline stages, states |
| **BRAM** (block RAM) | Ready-made memory block, 36 Kbit each | 140 | The two frame buffers |
| **DSP48** slice | Ready-made multiplier + adder | 220 | The multipliers in the convolution |
| **LUTRAM** | A LUT used as a very small memory | part of the LUTs | Line buffers, histogram table |

The Zynq chip also has two ARM processor cores (the **PS**, processing system). We do **not** use them. Everything is in the FPGA part (the **PL**, programmable logic).

## Clock, registers and the clock edge

The **clock** is a signal that goes 0, 1, 0, 1, ... 100 million times a second (100 MHz, so one **cycle** = 10 ns). A **register** (a group of flip-flops) copies its input to its output only at the moment the clock goes from 0 to 1 (the **rising edge**). Between edges its output does not change.

So a design is: registers, with logic between them. On each edge, every register captures the result its logic computed during the last cycle. This is called **synchronous** design, and almost every FPGA design works this way.

```
   register --> [ logic ] --> register --> [ logic ] --> register
       ^ clock                    ^ clock                    ^ clock
```

**Combinational logic** has no memory: its output changes as soon as its inputs change (like `a + b`). **Sequential logic** has memory (registers).

## Verilog in five rules

```verilog
always @(posedge clk) begin        // runs on every rising clock edge -> makes REGISTERS
    count <= count + 1;            // "<=" (non-blocking): all registers update together
end

assign sum = a + b;                // combinational: just wires and gates

wire [7:0] x;                      // an 8-bit signal driven by assign / a module output
reg  [7:0] y;                      // a signal given a value inside an always block
```

1. Inside `always @(posedge clk)` use `<=`. All the right-hand sides are read first, then all registers update at once. This matches how real flip-flops behave.
2. `[7:0]` means 8 bits, numbered 7 (most significant) down to 0.
3. Numbers are written `8'd255` (8 bits, decimal 255), `8'hA5` (hex), `1'b0` (binary).
4. `signed` matters. By default, numbers are unsigned (never negative). For negative numbers, declare the signal `signed`. If an expression mixes signed and unsigned, **Verilog treats the whole expression as unsigned**. That rule caused one of our bugs (chapter 11).
5. A **module** is a block with inputs and outputs. You place copies of modules inside other modules and connect them with wires, like drawing a schematic.

## Simulation vs synthesis

- **Simulation** (Icarus Verilog + GTKWave on your Mac) runs the Verilog like a program and shows you every signal over time. It finds logic mistakes. It is fast and free.
- **Synthesis** (Vivado on the lab PCs) turns the Verilog into real LUTs, FFs, BRAMs and DSPs, places them on the chip, and checks the timing. Only synthesis tells you the resources used and the maximum clock speed.

We do all the checking in simulation first, so lab time is used only for building and measuring.

## Timing: why there is a maximum clock speed

A signal needs time to travel from one register, through the logic, to the next register. If the logic is long (for example a multiply followed by an add), it may not finish within one clock cycle. The slowest register-to-register route is the **critical path**. It sets the fastest clock the design can run at, called **Fmax**.

Vivado reports **slack** = time allowed − time needed. Positive slack means the path is fast enough; negative means it is too slow. **WNS** (worst negative slack) is the slack of the worst path in the whole design.

The usual fix for a slow path is to **pipeline** it: put a register in the middle, so each half gets a whole clock cycle. The result then takes one cycle longer to come out (more **latency**), but a new input can still enter every cycle (same **throughput**). Chapter 7 is all about this trade-off.
