# 11. Lab guide: from code to a working board

## Before the lab (on your Mac)

1. You already have Icarus Verilog and GTKWave. Also install the Python packages once: `pip3 install numpy pillow pyserial`.
2. Run `sh scripts/run_tests.sh`. Every line must say PASS.
3. Copy the whole project folder to a USB stick.
4. Bring: a **3.3 V** USB-to-serial adapter (CP2102 / FT232) with 3 female jumper wires, and a VGA cable.

## Step 1: build the bitstream (about 10–15 minutes)

Open a terminal on the lab PC, go to the project folder, and run:

```
vivado -mode batch -source scripts/build.tcl -tclargs 1
```

`1` builds the parallel version; use `0` for the sequential version. When it finishes, look for this line:

```
Worst negative slack at 100 MHz: 3.xxx ns  (must be >= 0)
```

If the number is negative, the design does not meet timing at 100 MHz. Tell me the value and the path in `build/critical_paths.txt`.

Check `build/utilization.txt`: **Block RAM tile should be about 38**. If BRAM is 0 and LUTs are huge, the frame buffers were not built as BRAM.

## Step 2: program the board

1. Connect the ZedBoard's **PROG** micro-USB port to the PC and switch the board on.
2. Check the jumpers: **JP7–JP11 (boot mode) all to GND = JTAG mode**.
3. In Vivado (GUI): Open Hardware Manager → Open Target → Auto Connect → Program Device → choose `build/top.bit`.
4. Connect the monitor to the VGA port.

**Expected:** the test scene appears on the monitor right away (it is built into the bitstream). LED 2 (done) is on.

## Step 3: try the switches

Set all switches to 0: that means convolution with Sobel X. Press **BTNC**. The edge image appears and LED 7 (alert) turns on. Then try the palettes (switches 5–4) and switch 6 (original vs processed).

| SW6 | SW5 SW4 | SW3 SW2 | SW1 SW0 |
| --- | --- | --- | --- |
| 0 processed / 1 original | palette: 00 gray, 01 heat, 10 jet, 11 ice | 00 convolution, 01 threshold, 10 histogram, 11 copy | filter: 00 Sobel X, 01 Sobel Y, 10 Gaussian, 11 sharpen |

## Step 4: send your own image

Wire the adapter (3.3 V only!): adapter **TX → JA1**, **GND → JA GND**. Leave VCC unconnected. Then on your laptop:

```
python3 python/send_image.py myphoto.jpg --port /dev/tty.usbserial-XXXX
```

LED 0 is on while receiving (about 20 s). Then the picture is processed with the current switch settings. The new picture appears on the monitor.

## Step 5: the comparison (the headline result)

```
vivado -mode batch -source scripts/compare.tcl
```

It takes about 15–20 minutes. Copy back the whole `results/` folder. `results/compare.csv` has the numbers for the report table; the `critical_path.txt` files show what limits each version.

## If something goes wrong

| Problem | Check |
| --- | --- |
| Monitor says "no signal" | VGA cable; the bitstream is really programmed (DONE LED on the board, the blue one); try another monitor |
| Picture shifted or rolling | Should not happen (sync timing is tested). Tell me what you see |
| Switches or buttons do nothing | J18 (VADJ) jumper voltage. The XDC assumes 1.8 V; if J18 is on 2.5 V or 3.3 V, change `LVCMOS18` to `LVCMOS25` / `LVCMOS33` for the buttons and switches in `zedboard.xdc` |
| LED 0 never lights while sending | adapter TX not on JA1 (try its other data wire); wrong port name; ground not connected |
| LED 3 (UART error) on, or the picture looks scrambled | Baud rate wrong, or a loose wire. Resend |
| Vivado: "file not found scene_gray.mem" | Run Vivado from the project folder, not from inside `scripts` |

## Demo script (2 minutes)

1. Power on: the scene appears (the frame buffer is preloaded).
2. Send a photo from the laptop; it appears on the monitor about 20 s later.
3. Sobel X → edges, LED 7 on. Gaussian → blur, LED 7 off. Explain the FSM decision.
4. Heat palette, then histogram equalization on a dull photo.
5. Show `compare.csv`: 1 vs 9 DSPs, 9 vs 1 cycles per pixel, Fmax of each.
