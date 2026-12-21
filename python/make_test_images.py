"""
make_test_images.py - draws test pictures so we don't depend on any
downloaded photo.  The "scene" has smooth gradients (good for blur and
histogram tests), hard edges (good for Sobel) and fine detail.

Output: images/scene.png (320x240) and images/shapes.png (320x240).
"""
import os
import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "images")


def scene(w=320, h=240):
    y, x = np.mgrid[0:h, 0:w]
    img = np.zeros((h, w, 3), dtype=np.uint8)
    # sky: blue gradient
    img[..., 0] = 60 + y * 80 // h
    img[..., 1] = 110 + y * 90 // h
    img[..., 2] = 200 - y * 40 // h
    pil = Image.fromarray(img)
    d = ImageDraw.Draw(pil)
    d.ellipse([230, 25, 290, 85], fill=(255, 220, 90))                 # sun
    d.polygon([(0, 170), (70, 90), (150, 170)], fill=(90, 110, 90))    # hills
    d.polygon([(100, 170), (190, 70), (290, 170)], fill=(70, 95, 75))
    d.rectangle([0, 170, w, h], fill=(80, 140, 60))                    # grass
    d.rectangle([40, 130, 110, 200], fill=(180, 60, 50))               # house
    d.polygon([(32, 130), (75, 100), (118, 130)], fill=(110, 40, 30))
    d.rectangle([65, 165, 85, 200], fill=(60, 35, 25))
    d.rectangle([48, 140, 62, 154], fill=(230, 230, 180))
    for i in range(8):                                                 # fence
        d.rectangle([160 + i * 18, 185, 166 + i * 18, 225], fill=(235, 225, 210))
    d.rectangle([155, 195, 305, 199], fill=(235, 225, 210))
    return pil


def shapes(w=320, h=240):
    pil = Image.new("RGB", (w, h), (20, 20, 20))
    d = ImageDraw.Draw(pil)
    d.rectangle([20, 20, 120, 110], fill=(230, 230, 230))
    d.ellipse([150, 20, 290, 120], fill=(200, 40, 40))
    d.polygon([(40, 220), (110, 130), (180, 220)], fill=(40, 180, 60))
    for i in range(10):
        d.line([(200 + i * 10, 140), (200 + i * 10, 225)], fill=(60 + i * 19,) * 3, width=4)
    return pil


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    scene().save(os.path.join(OUT, "scene.png"))
    shapes().save(os.path.join(OUT, "shapes.png"))
    print("wrote images/scene.png and images/shapes.png")
