"""Turns the renders of family_photo.py into old hand-coloured prints: age_photo.py <folder with photo_*.png> <output folder>
Run it with Blender's own Python. In print 0 somebody has scratched the fourth face away."""
import sys, os
import numpy as np
import OpenImageIO as oiio

SRC, OUT = sys.argv[1:3]
FACE = (580, 284, 38, 50)  # the fourth face in the render: middle and half size, in pixels


def smooth(a, r):
    k = np.exp(-np.arange(-int(3 * r) - 1, int(3 * r) + 2) ** 2 / (2 * r * r))
    k /= k.sum()
    n = len(k) // 2
    for axis in (0, 1):
        wide = np.pad(a, [(n, n) if i == axis else (0, 0) for i in range(2)], "reflect")
        a = np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), axis, wide)
    return a


def cloud(rng, h, w, r):
    a = smooth(rng.normal(size=(h, w)), r)
    return a / (a.std() + 1e-9)


for k in "012":
    path = f"{SRC}/photo_{k}.png"
    if not os.path.exists(path):
        continue
    rgb = oiio.ImageBuf(path).get_pixels()[..., :3]
    h, w, _ = rgb.shape
    y, x = np.mgrid[0:h, 0:w]
    rng = np.random.default_rng(12)  # the same print each time: only the people change
    top = rgb.max(2)
    painted = smooth(np.clip(((top - rgb.min(2)) / (top + .02) - .66) * 7, 0, 1) * np.clip(top * 12 - .6, 0, 1), 2)  # scarf, pipe, horse and bell were coloured by hand
    g = rgb @ np.array([.2, .45, .35])
    g = smooth(g, 1.15) * .75 + smooth(g, 9) * .25
    g = np.clip((g - .03) / .72, 0, 1) ** .82
    g = .5 + (g - .5) * 1.12
    g += (rng.normal(size=(h, w)) * .5 + cloud(rng, h, w, 2.4) * .5) * .038
    d = np.hypot((x / w - .5) * 1.05, y / h - .5)
    g = g * (1 - .75 * np.clip(d - .33, 0, 1) ** 1.2) + .1 * np.clip(cloud(rng, h, w, 90), 0, 3) * .5
    crease = np.exp(-((x - w * .705 - 5 * np.sin(y / 61)) / 1.6) ** 2) * (.35 + .3 * np.clip(cloud(rng, h, w, 14), -1, 1))
    g = g + crease
    for _ in range(46):  # specks and dust
        cx, cy, r = rng.integers(w), rng.integers(h), rng.uniform(.8, 2.6)
        g += np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / r ** 2) * rng.choice([-.35, .5])
    g = np.clip(g, 0, 1)[..., None]
    low, mid, high = np.array([.055, .036, .024]), np.array([.41, .31, .21]), np.array([.86, .77, .60])
    out = np.where(g < .5, low + (mid - low) * g * 2, mid + (high - mid) * (g * 2 - 1))
    hue = np.stack([smooth(rgb[..., c], 3) for c in range(3)], -1)
    tint = hue / (hue.max(2, keepdims=True) + 1e-3) * np.array([.92, .72, .75]) * (.38 + 1.15 * g)
    out += (tint - out) * (painted[..., None] * .9)
    if k == "0":
        fx, fy, rx, ry = FACE
        cut = np.zeros((h, w))
        for _ in range(75):  # a nail dragged over it again and again
            a = rng.normal(.75, .45)
            cx, cy = fx + rng.normal(0, rx * .42), fy + rng.normal(0, ry * .42)
            n = int(rng.uniform(45, 105))
            t = np.linspace(-1, 1, n * 3)
            px = cx + np.cos(a) * t * n * .62 + rng.normal(0, 3) * t ** 2
            py = cy - np.sin(a) * t * n * .62 + rng.normal(0, 3) * t ** 2
            ok = (px > 2) & (px < w - 3) & (py > 2) & (py < h - 3)
            np.maximum.at(cut, (py[ok].astype(int), px[ok].astype(int)), ((1 - t ** 2) ** .4 * rng.uniform(.6, 1))[ok])
        cut = np.clip(smooth(cut, 1.15) * 2.3, 0, 1)
        torn = np.clip((1.02 - np.hypot((x - fx) / rx, (y - fy) / ry) + .2 * cloud(rng, h, w, 7)) * 5, 0, 1) * .9
        gone = np.clip(np.maximum(cut, torn), 0, 1)[..., None]
        paper = np.array([.80, .74, .63]) * (1.0 + .035 * cloud(rng, h, w, 1.5) + .05 * cloud(rng, h, w, 11))[..., None]
        edge = np.clip(smooth(gone[..., 0], 7) - gone[..., 0], 0, 1)[..., None]
        out = out * (1 - gone) * (1 - 1.2 * edge) + paper * gone
    img = oiio.ImageBuf(np.clip(out, 0, 1).astype(np.float32))
    img.specmod().attribute("CompressionQuality", 93)
    print("PRINT", k, img.write(f"{OUT}/family_{k}.jpg", "uint8"))
