"""Pictures for the keepsakes in Baba Roga's bedroom: two aged family photographs, a child's crayon
drawing and a broken painting. All drawn or staged here (see keepsake_photos.py), nobody real.
Run alone:  python3 keepsake_art.py <texture folder>   (expects photo_raw_1/2.png in that folder)"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from house_art import FONTS, crackle, noise, paper

SIZE = (720, 900)
TAU = 2 * math.pi


def _blend(a, colour, mask):
    m = np.clip(mask, 0, 1)[..., None]
    return a * (1 - m) + np.asarray(colour, np.float32) * m


def _polyline(rng, start, angle, length, steps, bend):
    """Wandering line: cracks and creases."""
    pts, x, y = [start], *start
    for _ in range(steps):
        angle += rng.normal(0, bend)
        x, y = x + length / steps * math.cos(angle), y + length / steps * math.sin(angle)
        pts.append((x, y))
    return pts


# ---------------------------------------------------------------------- photographs
def scratches(rng, faces, size, count=46):
    """Faces scraped away with a nail. faces = [(x, y, r)] in pixels. Returns (bare, dark) masks."""
    w, h = size
    bare, dark = Image.new("L", size, 0), Image.new("L", size, 0)
    b, d = ImageDraw.Draw(bare), ImageDraw.Draw(dark)
    for fx, fy, r in faces:
        lean = rng.uniform(0.5, 1.0)
        for i in range(count):
            a = lean + rng.normal(0, 0.28) + (math.pi / 2 if i % 4 == 0 else 0)
            ln = r * rng.uniform(1.1, 2.3)
            cx, cy = fx + rng.normal(0, r * 0.36), fy + rng.normal(0, r * 0.40)
            curve = rng.normal(0, 0.16) * r
            pts = []
            for t in np.linspace(-0.5, 0.5, 14):
                s = curve * (1 - 4 * t * t)
                pts.append((cx + ln * t * math.cos(a) - s * math.sin(a), cy + ln * t * math.sin(a) + s * math.cos(a)))
            wd = int(rng.choice((1, 2, 2, 3, 4)))
            d.line([(x + 1.6, y + 1.6) for x, y in pts], fill=150, width=wd + 1, joint="curve")
            b.line(pts, fill=int(rng.uniform(175, 255)), width=wd, joint="curve")
    return tuple(np.asarray(m.filter(ImageFilter.GaussianBlur(0.6)), np.float32) / 255 for m in (bare, dark))


def old_photo(raw, seed, faces, title=""):
    """Sepia print on thick card: faded, foxed, cracked at a fold, with scratched-out faces."""
    rng = np.random.default_rng(seed)
    w, h = SIZE
    im = Image.open(raw).convert("L").resize(SIZE, Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.0))
    g = np.asarray(im, np.float32) / 255
    g = (g - g.min()) / (np.percentile(g, 99.6) - g.min())
    g = np.clip(g, 0, 1) ** 0.92
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rr = np.hypot((xx - w / 2) / (w * 0.62), (yy - h * 0.47) / (h * 0.62))
    g = g * (1 - 0.55 * np.clip(rr - 0.45, 0, 1) ** 1.6)  # the lens darkens towards the corners
    cloudy = noise(h, w, 4, rng)
    g = 0.10 + 0.80 * g + 0.09 * (cloudy - 0.5)           # faded blacks
    g += rng.normal(0, 1, (h, w)).astype(np.float32) * 0.022
    ramp = np.array([[30, 20, 13], [92, 66, 43], [158, 124, 86], [213, 187, 144], [232, 212, 172]], np.float32)
    x = np.clip(g, 0, 1) * (len(ramp) - 1)
    i = np.minimum(x.astype(int), len(ramp) - 2)
    a = ramp[i] + (ramp[i + 1] - ramp[i]) * (x - i)[..., None]
    card = np.asarray(paper(w, h, rng, base=(214, 192, 150)), np.float32)

    # print border: bare card with an uneven, silvered edge
    edge = np.minimum.reduce([xx - 30, w - 31 - xx, yy - 30, h - 92 - yy]) + (noise(h, w, 30, rng) - 0.5) * 5
    a = _blend(a, (196, 178, 150), np.exp(-np.clip(edge, 0, 999) / 26) * 0.42 * cloudy)
    # flaked emulsion along a fold and at one corner
    fold = Image.new("L", SIZE, 0)
    d = ImageDraw.Draw(fold)
    d.line(_polyline(rng, (-10, h * rng.uniform(0.60, 0.70)), -0.10, w * 1.06, 34, 0.05), fill=255, width=3)
    for _ in range(9):
        at = (rng.uniform(0, w), rng.uniform(0, h))
        d.line(_polyline(rng, at, rng.uniform(0, TAU), rng.uniform(40, 190), 12, 0.25), fill=140, width=1)
    fold = np.asarray(fold.filter(ImageFilter.GaussianBlur(0.7)), np.float32) / 255
    near = np.asarray(Image.fromarray((fold * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(7)), np.float32) / 255
    flakes = np.clip((noise(h, w, 46, rng) - 0.60) * 14, 0, 1) * np.clip(near * 9, 0, 1)
    corner = np.hypot(xx - w * 0.97, yy - h * 0.02) / 150 + (noise(h, w, 14, rng) - 0.5) * 1.1
    gone = np.maximum(np.maximum(fold, flakes), np.clip((0.9 - corner) * 9, 0, 1))
    a = a * (1 - gone[..., None]) + card * gone[..., None]
    # foxing and a tide mark
    spots = np.clip((noise(h, w, 34, rng) - 0.70) * 7, 0, 1) * np.clip((noise(h, w, 5, rng) - 0.42) * 4, 0, 1)
    a = _blend(a, (112, 66, 30), spots * 0.55)
    cx, cy, r = w * rng.uniform(0.0, 0.2), h * rng.uniform(0.8, 1.0), h * 0.24
    ring = np.hypot(xx - cx, yy - cy) + (noise(h, w, 6, rng) - 0.5) * 70
    a = _blend(a, (104, 72, 40), np.exp(-((ring - r) / 6) ** 2) * 0.42 + (ring < r) * 0.10)

    bare, dark = scratches(rng, faces, SIZE)
    a = a * (1 - 0.6 * dark[..., None])
    a = a * (1 - bare[..., None]) + card * 1.04 * bare[..., None]

    inside = np.clip(edge / 2 + 0.5, 0, 1)[..., None]
    a = card * (1 - inside) + a * inside
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    if title:  # a name in faded ink under the picture
        ink = Image.new("L", SIZE, 0)
        font = ImageFont.truetype(os.path.join(FONTS, "marck.ttf"), 50)
        dd = ImageDraw.Draw(ink)
        dd.text(((w - dd.textlength(title, font=font)) / 2, h - 84), title, font=font, fill=235)
        m = np.asarray(ink.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255 * (0.5 + 0.6 * noise(h, w, 12, rng))
        out = Image.fromarray(np.clip(_blend(np.asarray(out, np.float32), (62, 38, 26), m), 0, 255).astype(np.uint8))
    return out


# ---------------------------------------------------------------------- the child's drawing
class Crayon:
    def __init__(self, seed, size=SIZE):
        self.rng = np.random.default_rng(seed)
        self.size = size
        w, h = size
        self.a = np.asarray(paper(w, h, self.rng, base=(206, 186, 146)), np.float32).copy()
        self.tooth = 0.62 * self.rng.random((h, w)).astype(np.float32) + 0.38 * noise(h, w, 170, self.rng, 1)

    def stroke(self, lines, colour, width=7, press=0.9):
        """Waxy strokes: each line is drawn as two shaky passes, the paper's grain shows through."""
        w, h = self.size
        m = Image.new("L", self.size, 0)
        d = ImageDraw.Draw(m)
        for pts in lines:
            for k in range(2):
                j = self.rng.normal(0, width * 0.16, (len(pts), 2))
                q = [(x + dx, y + dy) for (x, y), (dx, dy) in zip(pts, j)]
                d.line(q, fill=255, width=max(1, int(width * (1 - 0.35 * k))), joint="curve")
        m = np.asarray(m.filter(ImageFilter.GaussianBlur(1.0)), np.float32) / 255
        wax = np.clip((m * press + 0.42 - self.tooth) * 3.2, 0, 1) * np.clip(m * 1.6, 0, 1)
        self.a = _blend(self.a, colour, wax * 0.93)

    def scribble(self, inside, colour, gap=9, angle=1.1, width=7, press=0.75):
        """Fill the shape inside(x, y) with back-and-forth strokes."""
        w, h = self.size
        ca, sa = math.cos(angle), math.sin(angle)
        lines, run = [], []
        reach = int(math.hypot(w, h))
        for k, off in enumerate(range(-reach, reach, gap)):
            pts = []
            for t in range(-reach, reach, 6):
                x, y = w / 2 + t * ca - off * sa, h / 2 + t * sa + off * ca
                if 0 <= x < w and 0 <= y < h and inside(x, y):
                    pts.append((x, y))
            if len(pts) > 1:
                run += pts if k % 2 else pts[::-1]
            elif run:
                lines.append(run)
                run = []
        if run:
            lines.append(run)
        self.stroke(lines, colour, width, press)


def _arc(cx, cy, rx, ry, a0=0.0, a1=TAU, n=40):
    return [(cx + rx * math.cos(a0 + (a1 - a0) * i / n), cy + ry * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def _bez(p0, p1, p2, n=18):
    return [((1 - t) ** 2 * p0[0] + 2 * t * (1 - t) * p1[0] + t * t * p2[0], (1 - t) ** 2 * p0[1] + 2 * t * (1 - t) * p1[1] + t * t * p2[1]) for t in np.linspace(0, 1, n)]


def drawing():
    """"Grandma and me": a horned woman with very long arms holding a little girl's hand."""
    c = Crayon(5)
    w, h = SIZE
    black, red, blue, green, yellow, brown = (24, 20, 22), (158, 26, 24), (44, 66, 118), (40, 78, 46), (206, 158, 40), (104, 62, 32)
    ground = [(x, 742 + 9 * math.sin(x / 70)) for x in range(18, w - 14, 14)]
    c.stroke([ground], brown, 8)
    c.scribble(lambda x, y: 752 < y < 800 + 12 * math.sin(x / 40) and 22 < x < w - 22, brown, 15, 0.05, 6, 0.55)
    # moon and night
    c.stroke([_arc(108, 118, 46, 46, 0.9, 5.4), _arc(132, 112, 36, 38, 1.35, 4.95)], yellow, 8)
    c.stroke([[(x - 10 * math.cos(q), y - 10 * math.sin(q)), (x + 10 * math.cos(q), y + 10 * math.sin(q))] for x, y in ((212, 84), (56, 226), (300, 60), (258, 168)) for q in (0.5, 1.55, 2.6)], yellow, 4)
    # the house, one window lit, smoke in curls
    c.stroke([[(44, 740), (44, 560), (196, 560), (196, 740)], [(26, 566), (120, 462), (214, 566), (26, 566)], [(98, 740), (98, 664), (136, 664), (136, 740)]], brown, 7)
    c.scribble(lambda x, y: 466 + abs(x - 120) * 1.08 < y < 556, red, 11, 0.9, 6, 0.6)
    c.scribble(lambda x, y: 58 < x < 88 and 588 < y < 622, yellow, 6, 0.4, 6)
    c.stroke([[(56, 586), (90, 586), (90, 624), (56, 624), (56, 586)], [(152, 494), (152, 446), (172, 446), (172, 512)]], black, 5)
    c.stroke([[(162 + 14 * math.sin(t * 1.7) + t * 3, 440 - t * 12) for t in np.linspace(0, 12, 60)]], black, 4, 0.6)
    # three small mounds behind the house, a flower on each: the rest of the family
    for x, r in ((590, 26), (642, 22), (686, 15)):
        c.stroke([_arc(x, 740, r, r * 0.9, math.pi, TAU, 18)], brown, 7)
        c.stroke([[(x, 740 - r * 0.9), (x + 3, 700 - r)]], green, 5)
        c.stroke([_arc(x + 3, 692 - r, 7, 7, n=10)], red, 6)
    # her: a black triangle of a dress, horns, arms down to the ground
    cx, top = 452, 372
    dress = lambda x, y: top < y < 738 and abs(x - cx) < 20 + (y - top) * 0.335
    c.scribble(dress, black, 9, 1.25, 8, 0.85)
    c.scribble(dress, black, 14, 0.35, 7, 0.6)
    c.stroke([[(cx - 18, top), (cx - 142, 738)], [(cx + 18, top), (cx + 142, 738)]], black, 9)
    c.stroke([_arc(cx, 302, 66, 74)], black, 9)
    for s in (-1, 1):
        horn = _bez((cx + s * 34, 240), (cx + s * 66, 158), (cx + s * 156, 104), 22)
        c.stroke([horn, _bez(horn[9], (cx + s * 62, 134), (cx + s * 52, 84), 10), _bez(horn[14], (cx + s * 112, 100), (cx + s * 104, 62), 10), _bez(horn[17], (cx + s * 150, 144), (cx + s * 178, 158), 8)], brown, 9)
        c.stroke([[(cx + s * (58 + 6 * k), 262 + 10 * k), (cx + s * (84 + 7 * k + 10 * math.sin(k)), 330 + 16 * k)] for k in range(5)], black, 5)  # hair
        c.stroke([_arc(cx + s * 26, 288, 13, 15, n=16)], red, 7)
        c.stroke([_arc(cx + s * 26, 288, 4, 5, n=8)], red, 7)
    c.stroke([[(cx - 4, 300), (cx + 12, 326), (cx - 4, 330)]], black, 6)
    c.stroke([_arc(cx, 330, 42, 26, 0.12, math.pi - 0.12, 24)], red, 6)
    teeth = [(cx - 38 + 7.6 * k, 338 + (13 if k % 2 else 0) + 9 * math.sin(math.pi * k / 10)) for k in range(11)]
    c.stroke([teeth], black, 4)
    hand = (300, 636)
    for s, end in ((1, (648, 640)), (-1, hand)):
        elbow = (cx + s * 150, 470)
        c.stroke([_bez((cx + s * 24, 388), elbow, end, 24)], black, 10)
        for k in range(5):
            a = math.pi / 2 - s * 0.75 + s * 0.36 * k
            c.stroke([[end, (end[0] + 44 * math.cos(a), end[1] + 44 * math.sin(a))]], black, 5)
    # me: red dress, two plaits, no face
    gx = 262
    c.scribble(lambda x, y: 640 < y < 708 and abs(x - gx) < 12 + (y - 640) * 0.44, red, 7, 1.1, 7, 0.9)
    c.stroke([_arc(gx, 612, 25, 27, n=26), [(gx, 640), (gx - 42, 708), (gx + 42, 708), (gx, 640)]], black, 5)
    c.stroke([[(gx - 13, 708), (gx - 13, 738)], [(gx + 13, 708), (gx + 13, 738)], [(gx - 8, 652), (gx - 48, 676)], [(gx + 8, 652), (294, 640)]], black, 5)
    c.stroke([[(gx + s * 22, 600), (gx + s * 36, 624), (gx + s * 32, 652)] for s in (-1, 1)], brown, 8)
    c.stroke([_arc(gx, 616, 11, 8, 0.2, math.pi - 0.2, 10)], black, 4)
    # what a child would write under it
    letters = {"Б": [[(0, 0), (0, 1), (.6, 1), (.66, .75), (.55, .55), (0, .5)], [(0, 0), (.6, 0)]], "А": [[(0, 1), (.36, 0), (.74, 1)], [(.14, .62), (.6, .6)]],
               "И": [[(0, 0), (.02, 1), (.62, 0), (.6, 1)]], "Ј": [[(.1, 0), (.55, 0)], [(.36, 0), (.36, .8), (.2, 1), (0, .82)]]}
    x = 206
    for ch in "БАБА И ЈА":
        if ch == " ":
            x += 34
            continue
        s = 46 + c.rng.uniform(-5, 5)
        dy = c.rng.uniform(-6, 6)
        tilt = c.rng.uniform(-0.10, 0.10)
        c.stroke([[(x + px * s - tilt * (py * s), 822 + dy + py * s + tilt * px * s) for px, py in ln] for ln in letters[ch]], blue, 7)
        x += s * 0.92
    a = c.a
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    for q, dist in ((0.5, np.abs(xx - w * 0.5 + 5 * np.sin(yy / 90))), (0.5, np.abs(yy - h * 0.5 + 4 * np.sin(xx / 80)))):  # was folded in four
        a = a * (1 - 0.20 * np.exp(-(dist / 2.2) ** 2))[..., None] + 14 * np.exp(-((dist - 5) / 3.0) ** 2)[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


# ---------------------------------------------------------------------- the broken painting
def painting(size=(760, 760)):
    """Oil on a wooden board, painted by someone in the family: the house in the firs at dusk, one
    window lit, somebody small on the path. Dark with old varnish, scored across with a knife."""
    w, h = size
    k = 2
    W, H = w * k, h * k
    rng = np.random.default_rng(64)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    P = lambda pts: [(x * k, y * k) for x, y in pts]

    def mask(fn, blur=0.8):
        m = Image.new("L", (W, H), 0)
        fn(ImageDraw.Draw(m))
        return np.asarray(m.resize((w, h), Image.LANCZOS).filter(ImageFilter.GaussianBlur(blur)), np.float32) / 255

    def ridge(points, rough, seed):
        """Everything below a jagged line through the points."""
        r = np.random.default_rng(seed)
        xs = np.arange(0, w + 8, 8)
        ys = np.interp(xs, *zip(*points)) + r.normal(0, rough, len(xs))
        return mask(lambda d: d.polygon(P([(0, h), *zip(xs, ys), (w, h)]), fill=255), 1.2)

    # dusk: ochre behind the mountain, going up into a dirty green blue
    t = np.clip(yy / 430, 0, 1)[..., None]
    a = np.array((38, 52, 58), np.float32) * (1 - t) + np.array((196, 142, 74), np.float32) * t
    cloud = np.clip((noise(h, w, 5, rng) * 0.6 + noise(h, w, 13, rng) * 0.4 - 0.46) * 5, 0, 1) * np.clip(1.2 - yy / 330, 0, 1)
    a = _blend(a, (92, 82, 74), cloud * 0.65)
    a = _blend(a, (226, 206, 158), np.exp(-(np.hypot(xx - 590, yy - 128) / 31) ** 8))  # moon, just up
    a = _blend(a, (176, 160, 120), np.exp(-(np.hypot(xx - 590, yy - 128) / 74) ** 2) * 0.35)
    # mountains, then the meadow
    a = _blend(a, (86, 88, 88), ridge([(0, 300), (120, 238), (210, 270), (330, 176), (430, 250), (560, 214), (680, 280), (760, 262)], 5, 1))
    a = _blend(a, (54, 64, 60), ridge([(0, 372), (160, 330), (300, 356), (470, 316), (620, 352), (760, 330)], 4, 2))
    ground = ridge([(0, 500), (200, 476), (420, 486), (760, 462)], 2, 3)
    g = np.clip((yy - 470) / 290, 0, 1)[..., None]
    a = a * (1 - ground[..., None]) + (np.array((104, 96, 50), np.float32) * (1 - g) + np.array((38, 40, 24), np.float32) * g) * ground[..., None]
    a = _blend(a, (142, 116, 72), mask(lambda d: d.polygon(P(_bez((262, 520), (300, 600), (440, 660)) + [(500, 760), (670, 760)] + _bez((590, 660), (390, 590), (292, 518))), fill=255), 3) * 0.8)  # path

    def fir(x, base, tall, tone):
        nonlocal a
        rows = max(6, int(tall / 17))
        pts_l, pts_r = [], []
        for i in range(rows + 1):
            f = i / rows
            half = tall * 0.20 * f ** 0.9
            y = base - tall * (1 - f)
            pts_l += [(x - half * 0.55, y), (x - half * rng.uniform(0.95, 1.25), y + tall / rows * 0.75)]
            pts_r += [(x + half * 0.55, y), (x + half * rng.uniform(0.95, 1.25), y + tall / rows * 0.75)]
        m = mask(lambda d: d.polygon(P(pts_l + pts_r[::-1]), fill=255), 0.9)
        a = _blend(a, tone, m)
        a = _blend(a, tuple(c * 1.7 + 8 for c in tone), m * np.clip((noise(h, w, 60, rng) - 0.55) * 5, 0, 1) * np.clip((xx - x) / (tall * 0.12), 0, 1) * 0.6)

    for x in range(-10, 780, 34):  # the edge of the forest
        if not 128 < x < 316:
            fir(x + rng.uniform(-9, 9), 486 + rng.uniform(-6, 6), rng.uniform(110, 180), (34, 46, 38))
    # the house: stone below, plaster above, a steep roof, one window lit
    a = _blend(a, (24, 20, 16), mask(lambda d: d.ellipse((*P([(126, 500)])[0], *P([(338, 544)])[0]), fill=255), 6) * 0.7)
    a = _blend(a, (128, 112, 88), mask(lambda d: d.polygon(P([(150, 392), (300, 392), (296, 520), (154, 520)]), fill=255)))
    a = _blend(a, (84, 72, 58), mask(lambda d: d.polygon(P([(300, 392), (326, 398), (322, 510), (296, 520)]), fill=255)))
    a = _blend(a, (74, 70, 64), mask(lambda d: d.polygon(P([(152, 482), (297, 482), (296, 522), (154, 522)]), fill=255), 1.5) * 0.85)
    a = _blend(a, (72, 40, 28), mask(lambda d: d.polygon(P([(130, 402), (184, 286), (272, 282), (318, 400)]), fill=255)))
    a = _blend(a, (46, 27, 22), mask(lambda d: d.polygon(P([(272, 282), (290, 290), (342, 404), (318, 400)]), fill=255)))
    a = _blend(a, (62, 54, 48), mask(lambda d: d.rectangle((*P([(196, 250)])[0], *P([(216, 306)])[0]), fill=255)))
    smoke = _bez((206, 248), (190, 170), (292, 120), 30)
    a = _blend(a, (120, 112, 100), mask(lambda d: [d.ellipse(((x - 5 - i * 0.7) * k, (y - 5 - i * 0.7) * k, (x + 5 + i * 0.7) * k, (y + 5 + i * 0.7) * k), fill=int(170 - 4.6 * i)) for i, (x, y) in enumerate(smoke)], 5) * 0.8)
    a = _blend(a, (52, 36, 26), mask(lambda d: d.rectangle((*P([(246, 440)])[0], *P([(276, 518)])[0]), fill=255)))
    a = _blend(a, (34, 30, 28), mask(lambda d: d.rectangle((*P([(210, 420)])[0], *P([(234, 456)])[0]), fill=255)))
    a = _blend(a, (240, 168, 62), np.exp(-(((xx - 184) / 46) ** 2 + ((yy - 438) / 46) ** 2)) * 0.42)
    a = _blend(a, (250, 200, 92), mask(lambda d: d.rectangle((*P([(170, 420)])[0], *P([(197, 456)])[0]), fill=255)))
    a = _blend(a, (58, 34, 22), mask(lambda d: [d.line(P([(183.5, 420), (183.5, 456)]), fill=255, width=5), d.line(P([(170, 437), (197, 437)]), fill=255, width=5)], 0.5))
    # big firs in front, and somebody small on the path looking back at the house
    for x, base, tall in ((58, 640, 420), (700, 640, 470), (612, 590, 300), (120, 575, 210), (752, 720, 420)):
        fir(x, base, tall, (20, 28, 24))
    a = _blend(a, (18, 16, 16), mask(lambda d: d.ellipse((*P([(446, 634)])[0], *P([(512, 648)])[0]), fill=255), 3) * 0.6)
    a = _blend(a, (108, 28, 24), mask(lambda d: d.polygon(P([(466, 594), (478, 594), (490, 638), (454, 638)]), fill=255)))
    a = _blend(a, (44, 28, 22), mask(lambda d: d.ellipse((*P([(464, 575)])[0], *P([(480, 596)])[0]), fill=255)))

    # the brush: the picture laid down again in short strokes, wide ones first, so nothing stays smooth
    base = np.clip(a, 0, 255)
    canvas = Image.fromarray(base.astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)).resize((W, H), Image.BICUBIC)
    soft = np.asarray(Image.fromarray(base.astype(np.uint8)).convert("L").filter(ImageFilter.GaussianBlur(3)), np.float32)
    gy, gx = np.gradient(soft)
    ridge_img = Image.new("L", (W, H), 128)
    d, rd = ImageDraw.Draw(canvas), ImageDraw.Draw(ridge_img)
    for wide, long, count in ((11, 34, 9000), (6, 20, 22000), (3, 10, 34000)):
        for x, y in zip(rng.uniform(0, w, count), rng.uniform(0, h, count)):
            i, j = int(y), int(x)
            strong = math.hypot(gx[i, j], gy[i, j])
            if wide == 3 and strong < 1.1:
                continue  # the small brush only for edges
            flat = 0.12 * math.sin(x / 90) if y < 460 else 0.05
            ang = math.atan2(gx[i, j], -gy[i, j]) if strong > 0.9 else flat
            ang += rng.normal(0, 0.16)
            c = base[i, j] * rng.uniform(0.88, 1.12) + rng.normal(0, 4, 3)
            dx, dy = math.cos(ang) * long / 2, math.sin(ang) * long / 2
            line = P([(x - dx, y - dy), (x + dx, y + dy)])
            d.line(line, fill=tuple(int(v) for v in np.clip(c, 0, 255)), width=int(wide * k * rng.uniform(0.6, 1.1)))
            rd.line(line, fill=int(rng.uniform(96, 160)), width=max(1, int(wide * k * 0.4)))
    a = np.asarray(canvas.resize((w, h), Image.LANCZOS), np.float32)
    a = a + (np.asarray(ridge_img.resize((w, h), Image.LANCZOS), np.float32)[..., None] - 128) * 0.22

    # age: a net of cracks, paint gone down to the ground coat and the wood, brown varnish, soot
    for cell, wide, deep in ((30, 0.9, 0.34), (13, 0.7, 0.24)):
        crack = crackle(h, w, cell, rng) + (noise(h, w, 60, rng) - 0.5) * 1.6
        a = a * (1 - deep * np.clip(1 - crack / wide, 0, 1) * np.clip((noise(h, w, 7, rng) - 0.30) * 3, 0, 1))[..., None]
    grain = np.asarray(Image.fromarray((rng.random((8, w // 3)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
    wood = np.array((104, 72, 44), np.float32) * (0.62 + 0.6 * grain)[..., None]
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy])
    patch = noise(h, w, 6, rng) * 0.75 + noise(h, w, 34, rng) * 0.35 + 0.10 * np.exp(-edge / 14) - 0.3 * np.exp(-(np.hypot(xx - 472, yy - 610) / 60) ** 4) - 0.3 * np.exp(-(np.hypot(xx - 230, yy - 410) / 125) ** 4)
    loss = np.clip((patch - 0.745) * 26, 0, 1)
    halo = np.clip((patch - 0.727) * 26, 0, 1) * (1 - loss)
    # the long pale score the old picture had across its left half, and the slips of the same knife
    for p, q, wd in (((36, 540), (340, 102), 8), ((66, 520), (282, 212), 2.4), ((150, 612), (372, 318), 1.8)):
        ux, uy = q[0] - p[0], q[1] - p[1]
        ln = math.hypot(ux, uy)
        s = ((xx - p[0]) * ux + (yy - p[1]) * uy) / ln
        off = np.abs(((xx - p[0]) * uy - (yy - p[1]) * ux) / ln + 5 * np.sin(s / 95) + (noise(h, w, 90, rng) - 0.5) * 4)
        body = np.clip(np.minimum(s, ln - s) / 60, 0, 1)
        loss = np.maximum(loss, np.clip(wd * body - off, 0, 1) * (body > 0))
        halo = np.maximum(halo, np.clip(wd * body + 3 - off, 0, 1) * (body > 0) * (1 - loss))
    a = _blend(a, (196, 182, 152), halo * 0.85)
    a = a * (1 - loss[..., None]) + (wood * 1.35 + 22) * loss[..., None]
    a = a * np.array((1.04, 0.97, 0.80), np.float32)
    soot = np.clip(0.06 + 0.34 * (yy / h) ** 2 + 0.5 * (noise(h, w, 4, rng) - 0.5), 0, 0.7)
    a = a * (1 - soot[..., None] * np.array((0.62, 0.70, 0.78), np.float32))
    a += rng.normal(0, 1.6, (h, w, 1)).astype(np.float32)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


# faces in keepsake_photos.py's two pictures, in pixels of SIZE: x, y, radius
FACES_1 = [(186, 246, 44), (382, 292, 40), (544, 382, 34), (288, 472, 30)]
FACES_2 = [(340, 370, 44)]


def make_all(folder):
    raw = lambda n: os.path.join(folder, f"photo_raw_{n}.png")
    old_photo(raw(1), 71, FACES_1).save(os.path.join(folder, "family_photo_1.png"))
    old_photo(raw(2), 72, FACES_2, "Lilith").save(os.path.join(folder, "family_photo_2.png"))
    drawing().save(os.path.join(folder, "horned_drawing.png"))
    painting().save(os.path.join(folder, "broken_painting.png"))


if __name__ == "__main__":
    make_all(sys.argv[1])
