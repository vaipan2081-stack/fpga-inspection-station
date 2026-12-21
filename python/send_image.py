"""
send_image.py - sends a picture from the laptop to the ZedBoard.

    pip install pyserial pillow numpy
    python3 python/send_image.py photo.jpg --port /dev/tty.usbserial-XXXX
    (Windows: --port COM5)

What it does:
  1. opens the image, resizes it to 320x240, makes sure it is RGB
  2. sends 0xA5 0x5A (the header) and then R,G,B for every pixel
At 115200 baud the image takes about 20 seconds (230,400 bytes).
Watch the board: LED 0 is on while receiving, then LED 2 (done) comes on
and the result appears on the monitor.

To find the port: macOS "ls /dev/tty.usb*", Linux "ls /dev/ttyUSB*",
Windows Device Manager -> Ports.
"""
import argparse
import time
import numpy as np
from PIL import Image

W, H = 320, 240


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image")
    ap.add_argument("--port", required=True)
    ap.add_argument("--baud", type=int, default=115200)
    args = ap.parse_args()

    import serial   # from pyserial
    img = Image.open(args.image).convert("RGB").resize((W, H))
    data = np.array(img, dtype=np.uint8).reshape(-1).tobytes()

    with serial.Serial(args.port, args.baud) as s:
        t0 = time.time()
        s.write(b"\xA5\x5A")                       # header: "a new image starts here"
        chunk = 4096
        for i in range(0, len(data), chunk):
            s.write(data[i:i + chunk])
            print(f"\rsent {min(i + chunk, len(data)):6d} / {len(data)} bytes", end="")
        s.flush()
    print(f"\ndone in {time.time() - t0:.1f} s - check the monitor")


if __name__ == "__main__":
    main()
