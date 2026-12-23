"""Pictures on the things the player carries: Baba Roga's birthday card, the hospital's patient
register and the label of the rakija bottle. All drawn here, every name is made up.
Run alone:  python3 quest_art.py <texture folder>
Fonts (SIL Open Font License): UnifrakturMaguntia (the game's own), Courier Prime, Marck Script, Kurale."""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from house_art import FONTS, noise, paper

TAU = 2 * math.pi
INK, RED = (52, 28, 18), (128, 22, 20)


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), size)


def press(image, layer, colour, rng, strength=0.95, blur=0.8, grain=18):
    """Print a mask (0..255 picture) on paper as slightly bled, uneven ink."""
    w, h = image.size
    ink = np.asarray(layer.filter(ImageFilter.GaussianBlur(blur)), np.float32) / 255
    ink *= np.clip(0.55 + 0.75 * noise(h, w, grain, rng), 0, 1) * strength
    a = np.asarray(image, np.float32)
    a = a * (1 - ink[..., None]) + a * (np.array(colour, np.float32) / 255)[None, None] * ink[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def stain(image, at, r, colour, rng, strength=0.5, ring=0.25):
    """Dried drop: a weak middle and a dark rim."""
    w, h = image.size
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot(xx - at[0], yy - at[1]) + (noise(h, w, 14, rng) - 0.5) * r * 0.7
    m = np.clip((r - d) / 6 + 0.5, 0, 1) * strength * (0.75 + 0.5 * noise(h, w, 9, rng)) + np.exp(-((d - r) / 5) ** 2) * ring
    a = np.asarray(image, np.float32)
    a *= 1 - np.clip(m, 0, 1)[..., None] * (1 - np.array(colour, np.float32) / 255)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def rosette(d, c, r, fill, width):
    """Six-petal protective rosette drawn with a compass."""
    x, y = c
    d.ellipse((x - r * 1.16, y - r * 1.16, x + r * 1.16, y + r * 1.16), outline=fill, width=width)
    for k in range(6):
        a = TAU * k / 6 + math.pi / 6
        tip = np.array((math.cos(a), math.sin(a))) * r
        side = np.array((-math.sin(a), math.cos(a)))
        ts = np.linspace(0, 1, 16)
        half = (np.sqrt(1 - (ts - 0.5) ** 2) - math.sqrt(0.75)) * r
        pts = [tuple(np.array(c) + tip * t + side * h) for t, h in zip(ts, half)]
        pts += [tuple(np.array(c) + tip * t - side * h) for t, h in zip(ts[::-1], half[::-1])]
        d.polygon(pts, fill=fill)


def cross_stitch(d, x0, x1, y, cell, fill):
    """Row of folk embroidery: small lozenges and hooks made of stitches."""
    motif = ["..x...x..", ".xxx.xxx.", "xx.xxx.xx", ".xx.x.xx.", "xx.xxx.xx", ".xxx.xxx.", "..x...x.."]
    n = int((x1 - x0) / (cell * len(motif[0])))
    off = (x1 - x0 - n * cell * len(motif[0])) / 2
    for k in range(n):
        for j, row in enumerate(motif):
            for i, c in enumerate(row):
                if c == "x":
                    x, yy = x0 + off + (k * len(row) + i) * cell, y + j * cell
                    s = cell * 0.40
                    cx, cy = x + cell / 2, yy + cell / 2
                    d.line([(cx - s, cy - s), (cx + s, cy + s)], fill=fill, width=max(2, int(cell * 0.30)))
                    d.line([(cx - s, cy + s), (cx + s, cy - s)], fill=fill, width=max(2, int(cell * 0.30)))


def card_front(path, size=(2000, 960)):
    rng = np.random.default_rng(66)
    w, h = size
    im = paper(w, h, rng, base=(214, 180, 122))
    red, ink = Image.new("L", size, 0), Image.new("L", size, 0)
    r, d = ImageDraw.Draw(red), ImageDraw.Draw(ink)
    cross_stitch(r, 210, w - 210, 70, 14, 235)
    cross_stitch(r, 210, w - 210, h - 70 - 98, 14, 235)
    for x in (128, w - 128):
        for y in (122, h - 122):
            rosette(r, (x, y), 52, 230, 5)
        d.line([(x, 208), (x, h - 208)], fill=200, width=5)
        for y in np.linspace(240, h - 240, 9):
            r.ellipse((x - 9, y - 9, x + 9, y + 9), fill=230)
    text = "Happy birthday Lilith!"
    f = font("UnifrakturMaguntia-Book.ttf", 190)
    tw = d.textlength(text, font=f)
    word = Image.new("L", (int(tw) + 80, 320), 0)
    ImageDraw.Draw(word).text((40, 40), text, font=f, fill=255)
    word = word.rotate(0.8, resample=Image.BICUBIC, expand=False)
    ink.paste(word, (int((w - word.width) / 2), int(h * 0.5 - 178)), word)
    # a slip of the pen under the name
    pts = [(w * (0.30 + 0.40 * t), h * 0.675 + 11 * math.sin(t * 9) * (1 - t) + 6 * math.sin(t * 23)) for t in np.linspace(0, 1, 70)]
    d.line(pts, fill=215, width=6, joint="curve")
    im = press(im, red, RED, rng, 0.92, 1.0, 22)
    im = press(im, ink, INK, rng, 0.97, 0.9, 16)
    # it stood in the cake: grease along the foot, a cherry stain, a corner scorched by the candle
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    grease = np.clip((yy - 0.90 + (noise(h, w, 6, rng) - 0.5) * 0.16) / 0.05, 0, 1) * 0.26
    a = np.asarray(im, np.float32) * (1 - grease[..., None] * np.array([0.55, 0.75, 1.0], np.float32))
    xx = np.linspace(0, w / h, w, dtype=np.float32)[None, :]
    burn = np.hypot(xx - w / h, yy) + (noise(h, w, 8, rng) - 0.5) * 0.22
    a *= np.clip((burn - 0.07) / 0.22, 0.05, 1)[..., None] ** np.array([0.8, 1.0, 1.25], np.float32)
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    im = stain(im, (w * 0.205, h * 0.80), 44, (120, 14, 18), rng, 0.62, 0.32)
    im = stain(im, (w * 0.245, h * 0.86), 16, (120, 14, 18), rng, 0.62, 0.32)
    im.save(path)


def card_back(path, size=(2000, 960)):
    """Nobody counts birthdays like this: tally marks, far too many of them."""
    rng = np.random.default_rng(67)
    w, h = size
    im = paper(w, h, rng, base=(196, 163, 110))
    marks = Image.new("L", size, 0)
    d = ImageDraw.Draw(marks)
    y = 96.0
    while y < h - 150:
        x = 110 + rng.uniform(-14, 14)
        while x < w - 210:
            tall = rng.uniform(74, 96)
            for k in range(4):
                xx = x + k * 21 + rng.normal(0, 2.4)
                d.line([(xx + rng.normal(0, 4), y + rng.normal(0, 5)), (xx + rng.normal(0, 4), y + tall + rng.normal(0, 6))], fill=int(rng.uniform(150, 240)), width=int(rng.integers(4, 8)))
            d.line([(x - 16, y + tall * 0.80 + rng.normal(0, 6)), (x + 78, y + tall * 0.18 + rng.normal(0, 6))], fill=int(rng.uniform(160, 240)), width=int(rng.integers(4, 8)))
            x += 128 + rng.uniform(-6, 10)
        y += 118 + rng.uniform(-4, 6)
    im = press(im, marks, (66, 54, 46), rng, 0.80, 0.9, 30)
    im.save(path)


PATIENTS = [  # number, name, ward, remark (all invented)
    ("211", "Marković, D.", "2", "Fever. Hears music."),
    ("212", "Stojanov, V.", "2", "Hears music."),
    ("213", "Ilić, R.", "4", "Will not lie facing the window."),
    ("214", "Todorović, S.", "4", "Asks who is getting married."),
    ("215", "Petrov, M.", "1", "Hears music. Feet bleeding."),
    ("216", "Lazić, J.", "3", "Asks to be tied down at night."),
    ("217", "Kostić, B.", "3", "Bed empty 02:10."),
    ("218", "Simić, A.", "3", "Bed empty 02:10."),
    ("219", "Name not given", "3", "Window bed. Watches the car park."),
]


def patient_sheet(path, size=(1300, 1645)):
    """Typed night register; somebody went over the last line in red pencil."""
    rng = np.random.default_rng(31)
    w, h = size
    n, fine = noise(h, w, 4, rng), rng.normal(0, 1, (h, w)).astype(np.float32)
    base = np.array((226, 220, 198), np.float32) * (0.90 + 0.12 * n + 0.010 * fine)[..., None]
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8))
    rules, type_, pencil, red = (Image.new("L", size, 0) for _ in range(4))
    g, d, p, r = (ImageDraw.Draw(x) for x in (rules, type_, pencil, red))

    def typed(x, y, text, f, dark=235):
        for ch in text:  # each hammer strikes a little differently
            d.text((x + rng.normal(0, 0.7), y + rng.normal(0, 1.4)), ch, font=f, fill=int(np.clip(rng.normal(dark, 22), 120, 255)))
            x += d.textlength(ch, font=f)

    head, small, body = font("CourierPrime-Bold.ttf", 78), font("CourierPrime-Regular.ttf", 33), font("CourierPrime-Regular.ttf", 38)
    typed((w - d.textlength("PATIENT REGISTER", font=head)) / 2, 178, "PATIENT REGISTER", head, 245)
    typed(96, 292, "TOWN HOSPITAL   NIGHT SHIFT", small)
    typed(w - 96 - d.textlength("Page 14", font=small), 292, "Page 14", small)
    cols = (84, 186, 548, 660, w - 74)
    top, step = 356, 100
    g.rectangle((cols[0], top, cols[-1], top + step * 10.6), outline=190, width=4)
    for x in cols[1:-1]:
        g.line([(x, top), (x, top + step * 10.6)], fill=170, width=3)
    for i in range(1, 11):
        g.line([(cols[0], top + step * i - 34), (cols[-1], top + step * i - 34)], fill=150, width=2)
    for x, t in zip(cols, ("No.", "Name", "Ward", "Remarks")):
        typed(x + 13, top + 20, t, small, 245)
    for i, (no, name, ward, remark) in enumerate(PATIENTS):
        y = top + step * (i + 1) - 14
        typed(cols[0] + 12, y, no, body)
        typed(cols[1] + 12, y, name, body)
        typed(cols[2] + 40, y, ward, body)
        words, line, lines = remark.split(), "", []
        for word in words:
            if d.textlength(f"{line} {word}".strip(), font=small) > cols[4] - cols[3] - 24:
                lines.append(line)
                line = word
            else:
                line = f"{line} {word}".strip()
        for k, text in enumerate([*lines, line]):
            typed(cols[3] + 14, y - (20 if lines else 0) + k * 36, text, small)
        if i < 8:  # struck out as they went
            a, b = (cols[0] + 6, y + rng.uniform(10, 26)), (cols[2] - rng.uniform(20, 90), y + rng.uniform(10, 26))
            p.line([a, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 + rng.normal(0, 5)), b], fill=215, width=5, joint="curve")
    y = top + step * 9 + 6
    for turn in range(2):  # circled twice, in a hurry
        pts = [((cols[0] + cols[4]) / 2 + (604 + 10 * turn + 8 * math.sin(3 * t)) * math.cos(t + 0.4), y + (70 + 8 * turn + 6 * math.sin(2 * t)) * math.sin(t + 0.4)) for t in np.linspace(0, TAU * 1.03, 90)]
        r.line(pts, fill=225, width=8, joint="curve")
    hand = font("caveat.ttf", 104)
    note = Image.new("L", (760, 150), 0)
    ImageDraw.Draw(note).text((20, 2), "he turned around", font=hand, fill=240)
    note = note.rotate(3, resample=Image.BICUBIC, expand=True)
    red.paste(note, (440, h - 205), note)
    im = press(im, rules, (70, 78, 84), rng, 0.70, 0.7, 24)
    im = press(im, type_, (24, 26, 34), rng, 0.95, 0.8, 40)
    im = press(im, pencil, (60, 60, 66), rng, 0.75, 0.9, 40)
    im = press(im, red, (170, 26, 26), rng, 0.88, 1.1, 60)
    im = stain(im, (w * 0.80, h * 0.075), 96, (120, 88, 50), rng, 0.16, 0.30)  # coffee
    a = np.asarray(im, np.float32)
    for x, y0, k in ((-0.10, 0.5, 0.10), (0.55, -0.12, 0.08)):  # folds
        t = np.linspace(0, 1, w, dtype=np.float32)[None, :] * k + y0 - np.linspace(0, 1, h, dtype=np.float32)[:, None]
        a *= (1 - 0.13 * np.exp(-(t / 0.0022) ** 2) + 0.05 * np.exp(-((t - 0.004) / 0.0022) ** 2))[..., None]
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(path)


def plums(d, dl, c, s):
    """Three plums on a twig. d = colour mask, dl = line mask."""
    x, y = c
    dl.line([(x - 1.5 * s, y - 1.15 * s), (x - 0.4 * s, y - 1.0 * s), (x + 1.6 * s, y - 1.35 * s)], fill=235, width=int(s * 0.10), joint="curve")
    for px, py, r in ((x - 0.95 * s, y + 0.05 * s, 0.62 * s), (x + 0.15 * s, y + 0.28 * s, 0.68 * s), (x + 1.15 * s, y - 0.05 * s, 0.58 * s)):
        dl.line([(px, py - r), (px + 0.12 * s, y - 1.05 * s)], fill=235, width=int(s * 0.06))
        d.ellipse((px - r * 0.86, py - r, px + r * 0.86, py + r), fill=235)
        d.arc((px - r * 0.86, py - r, px + r * 0.86, py + r), 200, 292, fill=80, width=int(s * 0.10))
    for lx, ly, a in ((x - 1.2 * s, y - 1.5 * s, -0.5), (x + 0.5 * s, y - 1.55 * s, 0.25), (x + 1.75 * s, y - 1.0 * s, 0.7)):
        ts = np.linspace(0, 1, 14)
        half = np.sin(ts * math.pi) * 0.22 * s
        ax, ay = math.cos(a), math.sin(a)
        pts = [(lx + ax * (t - 0.5) * 1.1 * s - ay * k, ly + ay * (t - 0.5) * 1.1 * s + ax * k) for t, k in [*zip(ts, half), *zip(ts[::-1], -half[::-1])]]
        dl.polygon(pts, fill=205)
        dl.line([pts[0], pts[13]], fill=60, width=max(2, int(s * 0.03)))


def rakija_label(path, size=(1200, 960)):
    rng = np.random.default_rng(52)
    w, h = size
    im = paper(w, h, rng, base=(236, 219, 176))
    red, ink, plum = (Image.new("L", size, 0) for _ in range(3))
    r, d, p = ImageDraw.Draw(red), ImageDraw.Draw(ink), ImageDraw.Draw(plum)
    r.rounded_rectangle((34, 34, w - 34, h - 34), 46, outline=235, width=14)
    d.rounded_rectangle((58, 58, w - 58, h - 58), 32, outline=220, width=4)
    for x in (128, w - 128):
        for y in (128, h - 128):
            rosette(r, (x, y), 40, 225, 4)
    plums(p, d, (w / 2, 254), 88)
    f = font("marck.ttf", 330)
    d.text(((w - d.textlength("rakija", font=f)) / 2, 326), "rakija", font=f, fill=250)
    f = font("kurale.ttf", 104)
    r.text(((w - r.textlength("ŠLJIVA", font=f)) / 2, 690), "ŠLJIVA", font=f, fill=245)
    f = font("kurale.ttf", 50)
    line = "domaća   ·   51%   ·   0,7 l"
    d.text(((w - d.textlength(line, font=f)) / 2, 824), line, font=f, fill=225)
    im = press(im, plum, (58, 34, 104), rng, 0.90, 1.0, 14)
    im = press(im, red, (146, 30, 26), rng, 0.90, 0.9, 20)
    im = press(im, ink, (30, 40, 28), rng, 0.96, 0.8, 24)
    im = stain(im, (w * 0.82, h * 0.72), 150, (150, 118, 70), rng, 0.14, 0.26)
    im.save(path)


def make_all(folder):
    os.makedirs(folder, exist_ok=True)
    for name, draw in (("card_front", card_front), ("card_back", card_back), ("patient_sheet", patient_sheet), ("rakija_label", rakija_label)):
        path = os.path.join(folder, f"{name}.png")
        if not os.path.exists(path):
            draw(path)


if __name__ == "__main__":
    make_all(sys.argv[1])
