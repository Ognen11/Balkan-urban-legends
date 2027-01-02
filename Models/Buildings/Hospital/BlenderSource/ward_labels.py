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


def tube(path, size=(1024, 768)):
    """A switched-off picture tube: grey-green phosphor, the window of the room in it, dust and a wiped streak."""
    w, h = size
    rng = np.random.default_rng(15)
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = x / w * 2 - 1, y / h * 2 - 1
    a = np.ones((h, w, 3), np.float32) * np.array([58, 66, 61], np.float32)
    a *= (1.0 - 0.42 * np.clip(u * u * 0.6 + v * v * 0.6, 0, 1))[..., None]
    shine = Image.new("L", size, 0)
    d = ImageDraw.Draw(shine)
    for k in range(2):   # two panes, bent by the glass
        x0 = w * (0.13 + 0.105 * k)
        d.polygon([(x0, h * (0.13 - 0.012 * k)), (x0 + w * 0.092, h * (0.118 - 0.012 * k)), (x0 + w * 0.084, h * 0.40), (x0 - w * 0.004, h * 0.415)], fill=150)
    d.polygon([(0, h), (w * 0.44, h), (w * 0.80, 0), (w * 0.56, 0)], fill=20)
    a += np.asarray(shine.filter(ImageFilter.GaussianBlur(9)), np.float32)[..., None] * np.array([0.30, 0.34, 0.36], np.float32)
    low = Image.fromarray((rng.random((12, 16)) * 255).astype(np.uint8)).resize(size, Image.BICUBIC)
    dust = np.asarray(low, np.float32) / 255 * (0.35 + 0.65 * np.clip(v * 0.7 + 0.5, 0, 1))
    streak = np.exp(-((v - 0.25 * u + 0.15 - 0.12 * np.sin(u * 3)) / 0.20) ** 2)
    a += (dust * (1 - 0.8 * streak) * 15)[..., None] * np.array([1.0, 0.96, 0.86], np.float32)
    specks = (rng.random((h, w)) > 0.9985).astype(np.float32) * 60
    a += np.asarray(Image.fromarray(specks.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)), np.float32)[..., None]
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(path)


def keys(path, listed, unit=96):
    """The printed tops of all keys, laid out as on the keyboard (22 x 7 key widths)."""
    img = Image.new("RGB", (22 * unit, 7 * unit), (184, 180, 166))
    d = ImageDraw.Draw(img)
    for x, z, wide, kind, sign in listed:
        cx, cy = (x + 11) * unit, (z + 3.5) * unit
        box = (cx - wide * unit / 2, cy - unit / 2, cx + wide * unit / 2, cy + unit / 2)
        d.rectangle(box, fill=(184, 180, 166) if kind == "key" else (137, 133, 123))
        if sign:
            f = font("CourierPrime-Bold.ttf", 46 if len(sign) == 1 else 25)
            d.text((box[0] + 22, box[1] + (15 if len(sign) == 1 else 24)), sign, font=f, fill=(38, 37, 38))
    img.save(path)


def badge(path, maker, kind, size=(512, 136)):
    img = Image.new("RGB", size, (52, 54, 58))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, 14, size[1]), fill=(150, 36, 30))
    d.text((34, 14), maker, font=font("CourierPrime-Bold.ttf", 72), fill=(214, 212, 204))
    d.text((36, 84), kind, font=font("CourierPrime-Regular.ttf", 40), fill=(170, 168, 160))
    img.save(path)


def sticky(path, lines, size=(300, 300)):
    img = Image.new("RGB", size, (226, 205, 96))
    d = ImageDraw.Draw(img)
    for k, line in enumerate(lines):
        d.text((22, 78 + 74 * k), line, font=font("caveat.ttf", 66), fill=(16, 18, 60), stroke_width=2, stroke_fill=(16, 18, 60))
    aged(img, 8, 0.5).save(path)
