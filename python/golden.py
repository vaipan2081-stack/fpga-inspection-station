"""
golden.py - the "answer key" for the hardware.

Every function here does exactly the same integer maths as one Verilog
module.  Testbenches compare the hardware output with these results
pixel by pixel.  If even one pixel differs, the test fails.

Rule: no floating point anywhere in this file.  The hardware only has
integers, so the model must only use integers too.
"""
import numpy as np

IMG_W, IMG_H = 320, 240

# ---------------------------------------------------------------------------
# Kernels.  Same table as rtl/kernel_table.v
# Each entry: (name, 9 coefficients row by row, right shift, take abs?)
# ---------------------------------------------------------------------------
KERNELS = [
    ("sobel_x",  [-1, 0, 1, -2, 0, 2,  -1, 0, 1],      0, 1),
    ("sobel_y",  [-1, -2, -1, 0, 0, 0,  1, 2, 1],      0, 1),
    ("gaussian", [1, 2, 1,   2, 4, 2,   1, 2, 1],      4, 0),
    ("sharpen",  [0, -1, 0, -1, 5, -1,  0, -1, 0],     0, 0),
]


# ---------------------------------------------------------------------------
# Stage 1: RGB to grayscale.  0.299R + 0.587G + 0.114B, scaled by 256.
# 77 + 150 + 29 = 256, so white (255,255,255) maps to exactly 255.
# ---------------------------------------------------------------------------
def rgb2gray(rgb):
    rgb = rgb.astype(np.int64)
    y = (77 * rgb[..., 0] + 150 * rgb[..., 1] + 29 * rgb[..., 2]) >> 8
    return y.astype(np.uint8)


# ---------------------------------------------------------------------------
# Stage 2: 3x3 convolution (really "correlation": the kernel is not flipped).
# Pixels outside the image count as 0 (zero padding).
# ---------------------------------------------------------------------------
def conv_sum(img, coeffs):
    """Raw signed sum for every pixel, before shift/abs/clamp."""
    h, w = img.shape
    p = np.zeros((h + 2, w + 2), dtype=np.int64)
    p[1:-1, 1:-1] = img
    s = np.zeros((h, w), dtype=np.int64)
    k = 0
    for dy in range(3):
        for dx in range(3):
            s += coeffs[k] * p[dy:dy + h, dx:dx + w]
            k += 1
    return s


def post_process(s, shift, abs_en):
    """Round, shift, optional absolute value, clamp to 0..255."""
    if shift > 0:
        s = (s + (1 << (shift - 1))) >> shift   # numpy >> on int64 is arithmetic
    if abs_en:
        s = np.abs(s)
    return np.clip(s, 0, 255).astype(np.uint8)


def conv(img, kernel_index):
    _, coeffs, shift, abs_en = KERNELS[kernel_index]
    return post_process(conv_sum(img, coeffs), shift, abs_en)


# ---------------------------------------------------------------------------
# Stage 3: binarize (threshold).
# ---------------------------------------------------------------------------
def binarize(img, thr):
    return np.where(img >= thr, 255, 0).astype(np.uint8)


# ---------------------------------------------------------------------------
# Stage 4: histogram equalization.
#   pass 1: count how many pixels have each gray level (histogram)
#   then:   running total of the histogram (CDF)
#   map:    new = cdf * 255 / N, done as a multiply and shift (no divider)
# ---------------------------------------------------------------------------
def hist_mult(n_pix):
    return (255 * (1 << 24) + n_pix // 2) // n_pix


def hist_eq_lut(img):
    n = img.size
    hist = np.bincount(img.ravel(), minlength=256).astype(np.int64)
    cdf = np.cumsum(hist)
    lut = np.minimum(255, (cdf * hist_mult(n)) >> 24)
    return lut.astype(np.uint8)


def hist_eq(img):
    return hist_eq_lut(img)[img]


# ---------------------------------------------------------------------------
# Edge counter used by the FSM decision.
# ---------------------------------------------------------------------------
def edge_count(img, thr):
    return int(np.count_nonzero(img >= thr))


# ---------------------------------------------------------------------------
# Palettes: 16 anchor colours each, linear interpolation in between.
# ---------------------------------------------------------------------------
def _ramp(keys):
    """Spread a few key colours evenly over 16 anchors (integer maths)."""
    out = []
    segs = len(keys) - 1
    for i in range(16):
        pos = i * segs * 1000 // 15          # position in thousandths
        s = min(pos // 1000, segs - 1)
        f = pos - s * 1000
        a, b = keys[s], keys[s + 1]
        out.append(tuple(a[c] + (b[c] - a[c]) * f // 1000 for c in range(3)))
    return out


PALETTES = [
    ("gray", [(i * 17, i * 17, i * 17) for i in range(16)]),
    ("heat", _ramp([(0, 0, 0), (128, 0, 0), (255, 0, 0), (255, 128, 0),
                    (255, 255, 0), (255, 255, 255)])),
    ("jet",  _ramp([(0, 0, 128), (0, 0, 255), (0, 255, 255), (255, 255, 0),
                    (255, 0, 0), (128, 0, 0)])),
    ("ice",  _ramp([(0, 0, 0), (0, 0, 128), (0, 128, 255), (128, 255, 255),
                    (255, 255, 255)])),
]


def palette_rgb888(gray, pal):
    """gray: array of 0..255.  Returns (..., 3) array of 8-bit colours."""
    anchors = np.array(PALETTES[pal][1], dtype=np.int64)
    g = gray.astype(np.int64)
    i = g >> 4
    f = g & 15
    nxt = np.minimum(i + 1, 15)
    a = anchors[i]
    b = anchors[nxt]
    return a + (((b - a) * f[..., None]) >> 4)


def palette_rgb444(gray, pal):
    return (palette_rgb888(gray, pal) >> 4).astype(np.uint8)


# ---------------------------------------------------------------------------
# Helpers for hex files ($readmemh format: one value per line).
# ---------------------------------------------------------------------------
def write_hex(path, values, digits=2):
    with open(path, "w") as f:
        for v in np.asarray(values).ravel():
            f.write(f"{int(v):0{digits}x}\n")


def read_hex(path):
    with open(path) as f:
        return np.array([int(x, 16) for x in f if x.strip() and not x.startswith("x")])
