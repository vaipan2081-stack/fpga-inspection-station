"""
make_pcb_images.py - draws a synthetic circuit board (320x240) so the
inspection-station demo does not depend on a real camera or real boards.

Every call to draw_pcb() makes ONE "photo" of a board, with the same
nuisances a real production line has:
    - the board sits a little differently each time (+-2 pixel jitter)
    - the lamp is brighter or dimmer (gain 0.90 .. 1.10) and uneven
      (a left-to-right brightness ramp)
    - the camera adds a little noise (sigma about 2 grey levels)
A "good" board has every part.  A defective board is the same board with
ONE fault added:
    missing_ic        a big chip was never placed
    missing_resistor  a small resistor was never placed (the hard one)
    scratch           a long bright scratch across the board
    solder_bridge     a blob of solder shorting two chip pins
    debris            dust / metal specks lying on the board
    no_board          the conveyor slot is empty (just the dark belt)

Run it directly to write a few example pictures to images/pcb/:
    python3 python/make_pcb_images.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw

W, H = 320, 240
DEFECTS = ["missing_ic", "missing_resistor", "scratch", "solder_bridge", "debris", "no_board"]

BOARD = (30, 110, 50)
COPPER = (190, 150, 60)
CHIP = (25, 25, 28)
SILVER = (200, 200, 205)
BELT = (18, 18, 20)

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "images", "pcb")


def _chip(d, x, y, w, h, pins):
    """A black chip with `pins` silver pins on the top and bottom edges."""
    d.rectangle([x, y, x + w, y + h], fill=CHIP)
    d.ellipse([x + 3, y + 3, x + 8, y + 8], fill=SILVER)             # pin-1 dot
    step = w // pins
    for i in range(pins):
        px = x + 2 + i * step
        d.rectangle([px, y - 6, px + 3, y - 1], fill=SILVER)         # top pins
        d.rectangle([px, y + h + 1, px + 3, y + h + 6], fill=SILVER)  # bottom pins


def _resistor(d, x, y):
    d.rectangle([x, y, x + 16, y + 6], fill=(205, 185, 140))          # body
    d.rectangle([x - 3, y, x, y + 6], fill=SILVER)                    # end caps
    d.rectangle([x + 16, y, x + 19, y + 6], fill=SILVER)
    d.rectangle([x + 5, y, x + 6, y + 6], fill=(150, 60, 40))         # colour bands
    d.rectangle([x + 10, y, x + 11, y + 6], fill=(60, 60, 150))


def draw_pcb(rng, defect=None):
    """Returns a (240, 320, 3) uint8 RGB image.  defect is None or one of DEFECTS."""
    if defect == "no_board":
        img = np.zeros((H, W, 3), dtype=np.float64)
        img[:] = BELT
    else:
        dx, dy = (int(v) for v in rng.integers(-2, 3, size=2))        # placement jitter
        pil = Image.new("RGB", (W, H), BELT)
        d = ImageDraw.Draw(pil)
        o = lambda x, y: (x + dx, y + dy)                             # shift helper

        d.rectangle([*o(12, 12), *o(307, 227)], fill=BOARD)           # the board
        # copper traces
        for (x0, y0, x1, y1) in [(30, 120, 290, 120), (30, 150, 290, 150), (30, 175, 200, 175),
                                 (60, 100, 60, 200), (250, 60, 250, 120)]:
            d.rectangle([*o(x0, y0), *o(x1, y1 + 1)], fill=COPPER)
        # chips
        _chip(d, *o(50, 40)[:2], 70, 34, 8)                            # IC1
        if defect != "missing_ic":
            _chip(d, *o(190, 38)[:2], 50, 28, 6)                       # IC2
        # resistors (R3 is the small one the "hard" defect removes)
        _resistor(d, *o(40, 95))
        _resistor(d, *o(120, 190))
        if defect != "missing_resistor":
            _resistor(d, *o(230, 190))
        _resistor(d, *o(260, 90))
        # capacitors
        for (cx, cy) in [(150, 85), (175, 85), (200, 85)]:
            d.rectangle([*o(cx, cy), *o(cx + 10, cy + 12)], fill=(120, 90, 20))
        # mounting holes
        for (cx, cy) in [(22, 22), (297, 22), (22, 217), (297, 217)]:
            x, y = o(cx, cy)
            d.ellipse([x - 6, y - 6, x + 6, y + 6], fill=SILVER)
            d.ellipse([x - 3, y - 3, x + 3, y + 3], fill=BELT)
        # edge connector (gold fingers along the bottom)
        for i in range(12):
            d.rectangle([*o(70 + i * 15, 207), *o(70 + i * 15 + 9, 224)], fill=(215, 175, 70))

        # ---- the one defect (the "present" parts were handled above) ----
        if defect == "scratch":
            x0 = int(rng.integers(20, 120)); y0 = int(rng.integers(20, 60))
            d.line([*o(x0, y0), *o(x0 + 170, y0 + 150)], fill=(225, 225, 225), width=2)
        elif defect == "solder_bridge":
            bx, by = o(int(rng.integers(66, 90)), 74)                  # between two IC1 pins
            d.ellipse([bx - 5, by - 3, bx + 8, by + 5], fill=SILVER)
        elif defect == "debris":
            for _ in range(int(rng.integers(14, 22))):
                x, y = int(rng.integers(20, 300)), int(rng.integers(20, 220))
                r = int(rng.integers(1, 3))
                d.ellipse([x - r, y - r, x + r, y + r], fill=(235, 235, 235))
        img = np.asarray(pil, dtype=np.float64)

    # ---- lamp and camera ----
    gain = rng.uniform(0.90, 1.10)
    ramp = 1.0 + rng.uniform(-0.08, 0.08) * (np.linspace(-1, 1, W)[None, :, None])
    img = img * gain * ramp + rng.normal(0, 2.0, size=img.shape)
    return np.clip(np.rint(img), 0, 255).astype(np.uint8)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(7)
    Image.fromarray(draw_pcb(rng)).save(os.path.join(OUT, "good.png"))
    for name in DEFECTS:
        Image.fromarray(draw_pcb(rng, name)).save(os.path.join(OUT, f"{name}.png"))
    print("wrote", len(DEFECTS) + 1, "pictures to images/pcb/")
