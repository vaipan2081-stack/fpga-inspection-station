"""
frame_to_png.py - turns the VGA frame captured by tb_vga.v (640x480
RGB444 values, one per line) into a PNG, so you can SEE what the monitor
would show.

    python3 python/frame_to_png.py sim/vga_frame.hex images/sim_vga.png
"""
import sys
import numpy as np
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
vals = np.array([int(x, 16) for x in open(src) if x.strip()], dtype=np.uint16)
vals = vals[:640 * 480].reshape(480, 640)
rgb = np.stack([(vals >> 8) & 15, (vals >> 4) & 15, vals & 15], axis=-1).astype(np.uint8) * 17
Image.fromarray(rgb).save(dst)
print("wrote", dst)
