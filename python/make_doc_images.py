"""
make_doc_images.py - pictures for the guide and the report.
Every output comes from golden.py, which the testbenches proved is
bit-identical to the hardware, so these ARE what the board will show.
"""
import os
import numpy as np
from PIL import Image, ImageDraw
import golden as g

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
OUT = os.path.join(ROOT, "docs", "img")
os.makedirs(OUT, exist_ok=True)


def tile(arr, label):
    if arr.ndim == 2:
        arr = np.stack([arr] * 3, axis=-1)
    im = Image.fromarray(arr.astype(np.uint8))
    canvas = Image.new("RGB", (im.width, im.height + 22), "white")
    canvas.paste(im, (0, 22))
    ImageDraw.Draw(canvas).text((6, 5), label, fill=(0, 0, 0))
    return canvas


def grid(tiles, cols, path):
    w, h = tiles[0].size
    rows = (len(tiles) + cols - 1) // cols
    out = Image.new("RGB", (cols * w + (cols - 1) * 8, rows * h + (rows - 1) * 8), "white")
    for i, t in enumerate(tiles):
        out.paste(t, ((i % cols) * (w + 8), (i // cols) * (h + 8)))
    out.save(path)
    print("wrote", path)


rgb = np.array(Image.open(os.path.join(ROOT, "images", "scene.png")).convert("RGB"))
gray = g.rgb2gray(rgb)

grid([tile(rgb, "input (colour)"), tile(gray, "grayscale")], 2, f"{OUT}/input_gray.png")
grid([tile(g.conv(gray, k), f"{k}: {g.KERNELS[k][0]}") for k in range(len(g.KERNELS))], 4, f"{OUT}/kernels.png")
grid([tile(g.binarize(gray, 128), "binarize (128)"), tile(g.hist_eq(gray), "histogram equalized")],
     2, f"{OUT}/bin_hist.png")
grid([tile(g.palette_rgb444(gray, p) * 17, f"palette {p}: {g.PALETTES[p][0]}") for p in range(4)],
     4, f"{OUT}/palettes.png")

# palette strips: 16 anchors (top) and all 256 interpolated colours (bottom)
strip = Image.new("RGB", (512, 4 * 46), "white")
d = ImageDraw.Draw(strip)
for p, (name, anchors) in enumerate(g.PALETTES):
    y = p * 46
    d.text((2, y), name, fill=(0, 0, 0))
    for i, c in enumerate(anchors):
        d.rectangle([60 + i * 28, y + 2, 60 + i * 28 + 26, y + 16], fill=c)
    cols = g.palette_rgb888(np.arange(256), p)
    for v in range(256):
        d.line([(60 + v * 448 // 256, y + 22), (60 + v * 448 // 256, y + 40)], fill=tuple(int(c) for c in cols[v]))
strip.save(f"{OUT}/palette_strips.png")
print("wrote", f"{OUT}/palette_strips.png")

# histogram before / after equalization (simple bar chart)
def hist_plot(img, title):
    h = np.bincount(img.ravel(), minlength=256)
    im = Image.new("RGB", (276, 130), "white")
    d = ImageDraw.Draw(im)
    d.text((6, 4), title, fill=(0, 0, 0))
    top = h.max()
    for v in range(256):
        bar = int(100 * h[v] / top)
        d.line([(10 + v, 124), (10 + v, 124 - bar)], fill=(40, 90, 160))
    return im
grid([hist_plot(gray, "histogram before"), hist_plot(g.hist_eq(gray), "histogram after equalization")],
     2, f"{OUT}/histograms.png")
