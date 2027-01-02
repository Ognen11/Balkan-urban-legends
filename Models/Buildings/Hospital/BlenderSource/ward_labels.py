"""Draws the few printed things in the hospital (labels, forms, screen glass). Everything is made here, nothing is a real brand."""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fonts")


def font(name, size):
    for folder in (FONTS,):
        if os.path.exists(os.path.join(folder, name)):
            return ImageFont.truetype(os.path.join(folder, name), size)
    raise FileNotFoundError(name)


def aged(img, seed, strength=1.0):
    """Paper that yellowed from its edges, with specks."""
    rng = np.random.default_rng(seed)
    a = np.asarray(img.convert("RGB"), np.float32) / 255
    h, w = a.shape[:2]
    low = Image.fromarray((rng.random((max(2, h // 64), max(2, w // 64))) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    n = np.asarray(low, np.float32) / 255
    y, x = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(x, w - x), np.minimum(y, h - y)) / min(w, h)
    k = strength * (0.25 * n + 0.35 * np.exp(-edge * 14))[..., None]
    a = a * (1 - k * np.array([0.25, 0.45, 0.80])) * (0.97 + 0.06 * rng.random((h, w, 1)))
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))


def label(path, lines, size=(512, 360), paper=(226, 218, 196), ink=(38, 36, 44), band=None, seed=1):
    img = Image.new("RGB", size, paper)
    d = ImageDraw.Draw(img)
    w, h = size
    d.rectangle((10, 10, w - 11, h - 11), outline=ink, width=4)
    y = 30
    if band:
        d.rectangle((14, 14, w - 15, 14 + int(h * 0.26)), fill=band)
    for k, (text, big) in enumerate(lines):
        f = font("CourierPrime-Bold.ttf" if k == 0 else "CourierPrime-Regular.ttf", big)
        d.text(((w - d.textlength(text, font=f)) / 2, y), text, font=f, fill=(238, 232, 214) if band and k == 0 else ink)
        y += int(big * 1.25) + (16 if k == 0 else 0)
    aged(img, seed).save(path)


def form(path, title, rows, size=(700, 960), seed=3, hand=True):
    """A typed form with a few lines filled in by hand."""
    rng = np.random.default_rng(seed)
    img = Image.new("RGB", size, (229, 222, 202))
    d = ImageDraw.Draw(img)
    w, h = size
    head, small, pen = font("CourierPrime-Bold.ttf", 46), font("CourierPrime-Regular.ttf", 24), font("caveat.ttf", 42)
    d.text(((w - d.textlength(title, font=head)) / 2, 46), title, font=head, fill=(40, 38, 42))
    d.line((40, 112, w - 40, 112), fill=(60, 56, 56), width=3)
    y = 140
    for name, written in rows:
        d.text((46, y), name, font=small, fill=(60, 56, 56))
        d.line((210, y + 30, w - 46, y + 30), fill=(120, 112, 100), width=2)
        if hand and written:
            d.text((222 + rng.integers(-6, 6), y - 12 + rng.integers(-3, 3)), written, font=pen, fill=(34, 42, 96))
        y += 56
    aged(img, seed).save(path)


def ledger(path, seed=5):
    """Two open pages of a ruled register."""
    rng = np.random.default_rng(seed)
    w, h = 1000, 700
    img = Image.new("RGB", (w, h), (228, 220, 198))
    d = ImageDraw.Draw(img)
    pen = font("caveat.ttf", 27)
    names = ["M. Ilic", "J. Petrov", "A. Kostic", "S. Maric", "D. Lazic", "V. Simic", "R. Pavic", "N. Zoric", "T. Babic", "L. Matic"]
    for page in (0, 1):
        x0 = page * w // 2 + 26
        for k in range(20):
            y = 62 + k * 31
            d.line((x0, y, x0 + w // 2 - 54, y), fill=(150, 160, 176), width=1)
            if k and not (page and k > 11):
                d.text((x0 + 8, y - 27), f"{rng.integers(1, 29)}.{rng.integers(1, 13)}.", font=pen, fill=(40, 46, 92))
                d.text((x0 + 86, y - 27), names[rng.integers(len(names))], font=pen, fill=(40, 46, 92))
                d.text((x0 + 250, y - 27), ["home", "ward 2", "ward 7", "-", "moved"][rng.integers(5)], font=pen, fill=(120, 30, 30) if rng.random() < 0.15 else (40, 46, 92))
        for x in (78, 240, 350):
            d.line((x0 + x, 40, x0 + x, h - 30), fill=(190, 120, 110), width=2)
    img = aged(img, seed, 0.9)
    a = np.asarray(img, np.float32)
    x = np.abs(np.arange(w) - w / 2) / 40
    a *= (1 - 0.55 * np.exp(-x))[None, :, None]   # the fold in the middle
    Image.fromarray(a.astype(np.uint8)).save(path)
