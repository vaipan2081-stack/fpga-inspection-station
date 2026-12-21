"""
make_vectors.py - creates the input and expected-output files that the
testbenches use.  Run it once before running the simulations:

    python3 python/make_vectors.py

Everything goes into sim/vectors/.
"""
import os
import numpy as np
from PIL import Image
import golden as g

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
VEC = os.path.join(ROOT, "sim", "vectors")


def load_rgb(name):
    return np.array(Image.open(os.path.join(ROOT, "images", name)).convert("RGB"))


def main():
    os.makedirs(VEC, exist_ok=True)
    rng = np.random.default_rng(1)

    # --- small random gray image: quick tests, easy to check by hand ---
    small = rng.integers(0, 256, size=(12, 16), dtype=np.uint8)
    g.write_hex(f"{VEC}/small_gray.hex", small)

    # --- the scene: full size ---
    rgb = load_rgb("scene.png")
    gray = g.rgb2gray(rgb)
    g.write_hex(f"{VEC}/scene_rgb.hex", rgb.reshape(-1))          # R,G,B,R,G,B,...
    g.write_hex(f"{VEC}/scene_gray.hex", gray)

    # --- convolution: every kernel, both images ---
    for k in range(len(g.KERNELS)):
        g.write_hex(f"{VEC}/conv_small_k{k}.hex", g.conv(small, k))
        g.write_hex(f"{VEC}/conv_scene_k{k}.hex", g.conv(gray, k))

    # --- binarize, histogram equalization ---
    g.write_hex(f"{VEC}/bin_scene_t128.hex", g.binarize(gray, 128))
    g.write_hex(f"{VEC}/hist_scene.hex", g.hist_eq(gray))
    g.write_hex(f"{VEC}/hist_small.hex", g.hist_eq(small))

    # --- palette: every gray level through every palette (12-bit RGB444) ---
    levels = np.arange(256)
    pal = []
    for p in range(len(g.PALETTES)):
        c = g.palette_rgb444(levels, p)
        pal += [(int(r) << 8) | (int(gg) << 4) | int(b) for r, gg, b in c]
    g.write_hex(f"{VEC}/palette_all.hex", pal, digits=3)

    # --- small system test: 32x24 colour image over UART ---
    tiny = np.array(Image.fromarray(rgb).resize((32, 24), Image.NEAREST))
    tgray = g.rgb2gray(tiny)
    g.write_hex(f"{VEC}/tiny_rgb.hex", tiny.reshape(-1))
    g.write_hex(f"{VEC}/tiny_gray.hex", tgray)
    for k in range(len(g.KERNELS)):
        g.write_hex(f"{VEC}/conv_tiny_k{k}.hex", g.conv(tgray, k))
    g.write_hex(f"{VEC}/bin_tiny_t128.hex", g.binarize(tgray, 128))
    g.write_hex(f"{VEC}/hist_tiny.hex", g.hist_eq(tgray))

    with open(f"{VEC}/expected_numbers.txt", "w") as f:
        f.write(f"scene sobel_x edges {g.edge_count(g.conv(gray, 0), 128)}\n")
        f.write(f"tiny  sobel_x edges {g.edge_count(g.conv(tgray, 0), 128)}\n")
    print(open(f"{VEC}/expected_numbers.txt").read())


if __name__ == "__main__":
    main()
