"""Original painted images for the Baba Roga house props: potion labels, a crocheted doily,
a woven apron, an embroidered shirt band, a painted salt jar and a glowing liquid. Everything here is drawn from scratch with
PIL/numpy (fonts: Marck Script and Kurale, SIL Open Font License), so it is ours to ship.
Used by build_house_props.py; can also run alone:  python3 house_art.py <texture folder>"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.join(HERE, "art")

LABELS = [  # what each bottle on the shelf says (Serbian folk remedies and curses)
    ("Буника", "leaf"), ("Змијска маст", "snake"), ("Месечина", "moon"), ("Вучја крв", "drop"),
    ("Велебиље", "leaf"), ("Пелин", "leaf"), ("Жива ватра", "flame"), ("Сузе", "eye"),
]
CELLS = (4, 2)  # label sheet layout


def noise(h, w, cells, rng, octaves=4):
    """Smooth value noise 0..1."""
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        n = max(2, int(cells * 2 ** o))
        small = Image.fromarray((rng.random((n, n)) * 255).astype(np.uint8))
        out += amp * np.asarray(small.resize((w, h), Image.BICUBIC), np.float32) / 255.0
        total += amp
        amp *= 0.55
    return out / total


def paper(w, h, rng, base=(203, 176, 128)):
    n = noise(h, w, 5, rng)
    fine = rng.normal(0, 1, (h, w)).astype(np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy]) / (0.16 * h)
    edge = np.clip(edge + (n - 0.5) * 0.9, 0, 1)
    shade = 0.62 + 0.30 * edge + 0.22 * (n - 0.5) + fine * 0.012
    rgb = np.stack([base[0] * shade, base[1] * shade * (0.90 + 0.1 * edge), base[2] * shade * (0.78 + 0.22 * edge)], -1)
    # tide marks from old spills
    for _ in range(2):
        cx, cy, r = rng.uniform(0, w), rng.uniform(0, h), rng.uniform(0.2, 0.45) * h
        d = np.hypot(xx - cx, yy - cy) + (n - 0.5) * 60
        ring = np.exp(-((d - r) / 5.0) ** 2) * 0.22 + (d < r) * 0.06
        rgb *= (1 - ring[..., None] * np.array([0.7, 0.9, 1.1], np.float32))
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))


def symbol(d, kind, c, r, ink):
    x, y = c
    w = max(2, int(r * 0.13))
    if kind == "moon":
        pts = [(x + r * math.cos(a), y + r * math.sin(a)) for a in np.linspace(math.radians(60), math.radians(300), 40)]
        inner = [(x + r * 0.42 + r * 0.80 * math.cos(a), y + r * 0.80 * math.sin(a)) for a in np.linspace(math.radians(282), math.radians(78), 40)]
        d.polygon(pts + inner, fill=ink)
    elif kind == "drop":
        pts = [(x, y - r)]
        for a in np.linspace(math.radians(-25), math.radians(205), 40):
            pts.append((x + 0.62 * r * math.cos(a), y + 0.38 * r + 0.62 * r * math.sin(a)))
        d.polygon(pts, fill=ink)
    elif kind == "flame":
        for s in (-1, 0, 1):
            h = r * (1.0 if s == 0 else 0.62)
            bx = x + s * r * 0.55
            d.polygon([(bx - r * 0.28, y + r * 0.8), (bx - r * 0.2, y + r * 0.8 - h * 0.7), (bx + r * 0.05, y + r * 0.8 - h * 1.7), (bx + r * 0.16, y + r * 0.8 - h * 0.8), (bx + r * 0.3, y + r * 0.8)], fill=ink)
    elif kind == "eye":
        top = [(x + r * 1.15 * t, y - r * 0.62 * (1 - t * t)) for t in np.linspace(-1, 1, 30)]
        bot = [(x + r * 1.15 * t, y + r * 0.62 * (1 - t * t)) for t in np.linspace(1, -1, 30)]
        d.line(top + bot + top[:1], fill=ink, width=w)
        d.ellipse((x - r * 0.34, y - r * 0.34, x + r * 0.34, y + r * 0.34), fill=ink)
        for t in (-0.6, 0, 0.6):
            d.line([(x + r * 1.1 * t, y + r * 0.75), (x + r * 1.25 * t, y + r * 1.15)], fill=ink, width=w)
    elif kind == "snake":
        pts = [(x - r * 1.2 + 2.4 * r * t, y + r * 0.42 * math.sin(t * math.pi * 3.2)) for t in np.linspace(0, 1, 60)]
        d.line(pts, fill=ink, width=int(w * 1.7), joint="curve")
        hx, hy = pts[-1]
        d.ellipse((hx - w * 1.6, hy - w * 1.3, hx + w * 2.4, hy + w * 1.3), fill=ink)
        d.line([(hx + w * 2.2, hy), (hx + w * 4.5, hy - w)], fill=ink, width=max(1, w // 3))
        d.line([(hx + w * 2.2, hy), (hx + w * 4.5, hy + w)], fill=ink, width=max(1, w // 3))
    else:  # leaf sprig
        d.line([(x - r, y + r * 0.5), (x + r, y - r * 0.4)], fill=ink, width=w)
        for t in np.linspace(-0.7, 0.85, 5):
            bx, by = x + r * t, y + r * (0.05 - 0.45 * t)
            for s in (-1, 1):
                tip = (bx + r * 0.22, by + s * r * 0.55)
                d.polygon([(bx, by), (bx + r * 0.02 - r * 0.12, by + s * r * 0.3), tip, (bx + r * 0.24, by + s * r * 0.22)], fill=ink)


def label(text, sym, rng, cell=(640, 420), ink_strength=1.0):
    """One hand-written paper label with a little drawing over the name."""
    W, H = cell
    im = paper(W, H, rng)
    ink_layer = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(ink_layer)
    for m, wd in ((26, 5), (38, 2)):
        d.rectangle((m, m, W - m, H - m), outline=235, width=wd)
    size = 128
    font = ImageFont.truetype(os.path.join(FONTS, "marck.ttf"), size)
    while d.textlength(text, font=font) > W - 110:
        size -= 4
        font = ImageFont.truetype(os.path.join(FONTS, "marck.ttf"), size)
    tw = d.textlength(text, font=font)
    d.text(((W - tw) / 2, H * 0.40 - size * 0.2), text, font=font, fill=255)
    symbol(d, sym, (W / 2, H * 0.27), 40, 240)
    d.line([(W * 0.3, H * 0.82), (W * 0.7, H * 0.82)], fill=200, width=3)
    # faded, slightly bled ink
    ink = np.asarray(ink_layer.filter(ImageFilter.GaussianBlur(1.1)), np.float32) / 255.0
    ink *= (0.62 + 0.55 * noise(H, W, 9, rng)) * ink_strength
    a = np.asarray(im, np.float32)
    a = a * (1 - np.clip(ink, 0, 1)[..., None] * np.array([0.80, 0.86, 0.90], np.float32))
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def label_sheet(path, cell=(640, 420)):
    rng = np.random.default_rng(11)
    W, H = cell
    sheet = Image.new("RGB", (W * CELLS[0], H * CELLS[1]))
    for i, (text, sym) in enumerate(LABELS):
        sheet.paste(label(text, sym, rng, cell), ((i % CELLS[0]) * W, (i // CELLS[0]) * H))
    sheet.save(path)


def despair_tag(path):
    """Tag on the Blinding Despair bottle: "blind despair" under a drawn eye."""
    label("Слепи очај", "eye", np.random.default_rng(23), ink_strength=1.25).save(path)


def label_rect(i):
    """(u0, v0, u1, v1) of label i, mirrored in u because the shelf faces -z."""
    c, r = i % CELLS[0], i // CELLS[0]
    return ((c + 1) / CELLS[0], 1 - (r + 1) / CELLS[1], c / CELLS[0], 1 - r / CELLS[1])


DOILY_SCALLOPS = 24


def doily_edge(a):
    """Outline radius (0..1) of the doily at angle a; the mesh is cut along the same curve."""
    return 0.925 + 0.07 * abs(math.sin(a * DOILY_SCALLOPS / 2)) ** 0.8


def doily(path, size=2048):
    S = size
    c = S / 2
    mask = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(mask)
    R = c * 0.995

    def P(r, a):
        return (c + R * r * math.cos(a), c + R * r * math.sin(a))

    def path_line(pts, width, v=255):
        d.line(pts, fill=v, width=int(width), joint="curve")
        for p in (pts[0], pts[-1]):
            d.ellipse((p[0] - width / 2, p[1] - width / 2, p[0] + width / 2, p[1] + width / 2), fill=v)

    def ring(r, width):
        path_line([P(r, a) for a in np.linspace(0, 2 * math.pi, 400)], width)

    T = S * 0.0065  # yarn width
    tau = 2 * math.pi
    ring(0.035, T * 1.8)
    for i in range(16):
        path_line([P(0.03, tau * i / 16), P(0.115, tau * i / 16)], T * 1.2)
    ring(0.12, T * 2.0)
    # flower of double loops
    for i in range(12):
        a = tau * i / 12
        for k, wd in ((1.0, 2.0), (0.55, 1.2)):
            pts = []
            for t in np.linspace(0, 1, 30):
                da = (tau / 24) * 0.95 * k * math.sin(math.pi * t) ** 0.7 * (1 if t < 2 else 1)
                pts.append((0.125 + 0.185 * k * t, da))
            path_line([P(r, a - da) for r, da in pts], T * wd)
            path_line([P(r, a + da) for r, da in pts], T * wd)
    ring(0.325, T * 2.2)
    ring(0.345, T * 1.2)
    # open net
    n = 48
    for lvl in range(4):
        r0, r1 = 0.345 + lvl * 0.036, 0.345 + (lvl + 1) * 0.036
        for i in range(n):
            a = tau * (i + 0.5 * (lvl % 2)) / n
            for s in (-1, 1):
                path_line([P(r0, a), P(r1, a + s * tau / n / 2)], T * 0.95)
            x, y = P(r1, a + tau / n / 2)
            d.ellipse((x - T, y - T, x + T, y + T), fill=255)
    ring(0.492, T * 2.2)
    ring(0.512, T * 1.2)
    # pineapple fans
    for i in range(12):
        a = tau * i / 12
        for k in range(-4, 5):
            path_line([P(0.515, a + k * 0.012), P(0.70 - 0.012 * abs(k), a + k * 0.047)], T * 1.15)
        for r, spread in ((0.60, 0.115), (0.655, 0.155), (0.70, 0.19)):
            path_line([P(r - 0.035 * (t * t), a + t * spread) for t in np.linspace(-1, 1, 24)], T * 1.4)
        b = a + tau / 24
        path_line([P(0.515, b), P(0.735, b)], T * 1.1)
        for r in (0.56, 0.60, 0.64, 0.68):
            x, y = P(r, b)
            d.ellipse((x - T * 1.5, y - T * 1.5, x + T * 1.5, y + T * 1.5), fill=255)
    ring(0.745, T * 2.4)
    for i in range(96):
        a = tau * i / 96
        path_line([P(0.745, a), P(0.80, a)], T * 1.1)
    ring(0.80, T * 2.0)
    # scalloped shell border, following doily_edge()
    for i in range(DOILY_SCALLOPS):
        a = tau * i / DOILY_SCALLOPS
        b0, b1 = a, a + tau / DOILY_SCALLOPS
        mid = (b0 + b1) / 2
        for k in range(-5, 6):
            end = mid + k / 5 * (b1 - b0) * 0.46
            path_line([P(0.80, mid + k * 0.006), P(doily_edge(end) - 0.02, end)], T * 1.15)
    edge = [P(doily_edge(a) - 0.014, a) for a in np.linspace(0, tau, 1600)]
    path_line(edge, T * 2.4)
    for i in range(DOILY_SCALLOPS * 5):
        a = tau * (i + 0.5) / (DOILY_SCALLOPS * 5)
        x, y = P(doily_edge(a) - 0.008, a)
        d.ellipse((x - T * 1.2, y - T * 1.2, x + T * 1.2, y + T * 1.2), fill=255)

    rng = np.random.default_rng(5)
    m = np.asarray(mask, np.float32) / 255.0
    soft = np.asarray(mask.filter(ImageFilter.GaussianBlur(T * 0.45)), np.float32) / 255.0
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    # twisted yarn shading plus age spots
    twist = 0.5 + 0.5 * np.sin((xx + yy) * (2 * math.pi / (T * 1.15))) * np.sin((xx - yy) * (2 * math.pi / (T * 2.6)))
    n = noise(S, S, 5, rng, 5)
    yarn = np.array([206, 192, 158], np.float32) * (0.62 + 0.30 * soft[..., None] + 0.10 * twist[..., None]) * (0.84 + 0.34 * n[..., None])
    stain = np.clip((noise(S, S, 3, rng, 3) - 0.60) * 4, 0, 1)[..., None]
    yarn *= 1 - stain * np.array([0.18, 0.30, 0.45], np.float32)
    shade = np.asarray(mask.filter(ImageFilter.GaussianBlur(T * 1.6)), np.float32)[..., None] / 255.0
    wood = np.array([58, 41, 29], np.float32) * (0.75 + 0.5 * n[..., None]) * (1 - 0.45 * shade)
    a = wood * (1 - m[..., None]) + yarn * m[..., None]
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(path)


# ---------------------------------------------------------------------- woven cloth
def _weave(cells, px, rng, wear=0.35):
    """Turn a small colour-index picture into thread-by-thread woven cloth."""
    h, w = cells.shape[:2]
    big = np.repeat(np.repeat(cells.astype(np.float32), px, 0), px, 1)
    H, W = big.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    fx, fy = (xx % px) / px - 0.5, (yy % px) / px - 0.5
    over = ((xx // px + yy // px) % 2)
    bump = np.where(over > 0, 1 - (fx * 1.7) ** 2, 1 - (fy * 1.7) ** 2)
    n = noise(H, W, 6, rng, 5)
    thread = np.repeat(np.repeat(rng.normal(1.0, 0.09, (h, w)).astype(np.float32), px, 0), px, 1)
    shade = (0.52 + 0.48 * np.clip(bump, 0, 1)) * thread * (1 - wear * 0.5 + wear * n)
    grey = big.mean(-1, keepdims=True)
    fade = np.clip((noise(H, W, 4, rng, 3) - 0.45) * 1.6, 0, 1)[..., None] * wear
    big = big * (1 - fade) + (grey * 0.8 + 30) * fade
    return Image.fromarray(np.clip(big * shade[..., None], 0, 255).astype(np.uint8))


INK = {"k": (26, 20, 22), "r": (138, 24, 26), "d": (84, 14, 22), "w": (205, 190, 158), "y": (188, 132, 40), "g": (42, 74, 52), "b": (32, 46, 78)}


def _put(cells, x, y, c):
    h, w = cells.shape[:2]
    if 0 <= y < h:
        cells[int(y), int(x) % w] = INK[c]


def apron(path):
    """Folk apron: dark field, red and ochre bands, stepped diamonds. Original pattern."""
    w, h = 96, 200
    cells = np.zeros((h, w, 3), np.uint8)
    cells[:] = INK["k"]

    def stripe(y0, seq):
        y = y0
        for c, n in seq:
            for _ in range(n):
                if 0 <= y < h:
                    cells[y, :] = INK[c]
                y += 1
        return y

    def diamonds(yc, half, step, outer, inner, core):
        for cx in range(step // 2, w + step, step):
            for dy in range(-half, half + 1):
                span = half - abs(dy)
                for dx in range(-span, span + 1):
                    k = abs(dx) + abs(dy)
                    col = outer if k > half - 2 else ("k" if k > half - 4 else (inner if k > half - 7 else core))
                    _put(cells, cx + dx, yc + dy, col)
            for s in (-1, 1):  # little hooks beside every diamond
                for j in range(3):
                    _put(cells, cx + s * (half + 1 + j), yc - 2 + j, outer)
                    _put(cells, cx + s * (half + 1 + j), yc + 2 - j, outer)

    def zigzag(yc, amp, col):
        for x in range(w):
            t = x % (2 * amp)
            y = yc + (t if t < amp else 2 * amp - t) - amp // 2
            _put(cells, x, y, col)
            _put(cells, x, y + 1, col)

    y = 6
    while y < h - 20:
        y = stripe(y, (("r", 3), ("k", 1), ("y", 1), ("k", 1)))
        diamonds(y + 12, 11, 32, "r", "w", "g")
        y = stripe(y + 25, (("k", 1), ("y", 1), ("k", 1), ("r", 3), ("d", 4)))
        zigzag(y - 5 + 9, 6, "w")
        zigzag(y - 5 + 13, 6, "y")
        y = stripe(y + 16, (("d", 4),))
    # a plain red border along both edges
    for x in (*range(0, 3), *range(w - 3, w)):
        cells[:, x] = INK["r"]
    rng = np.random.default_rng(3)
    im = _weave(cells, 10, rng)
    im.resize((1024, 2048), Image.LANCZOS).save(path)


def stitch_band(path):
    """Linen with a red cross-stitch border, repeats vertically (shirt front and cuffs)."""
    w, h = 40, 64
    cells = np.zeros((h, w, 3), np.uint8)
    cells[:] = (186, 178, 148)
    for y in range(h):
        for x in (2, 3, w - 4, w - 3):
            _put(cells, x, y, "r")
        if y % 4 < 2:
            _put(cells, 6, y, "k")
            _put(cells, w - 7, y, "k")
    for cy in (16, 48):  # stepped star with a small cross in it
        for dy in range(-11, 12):
            for dx in range(-11, 12):
                a, b = abs(dx), abs(dy)
                star = (a + b in (10, 11)) or (a == b and 3 <= a <= 8) or (min(a, b) == 0 and max(a, b) <= 5) or (a + b == 6)
                if star:
                    _put(cells, w // 2 + dx, cy + dy, "r")
                if a + b <= 1:
                    _put(cells, w // 2 + dx, cy + dy, "k")
    for cy in (0, 32, 64):
        for dx in range(-9, 10):
            t = abs(dx) % 4
            for s in (-1, 1):
                yy = cy + s * (1 + t)
                _put(cells, w // 2 + dx, yy, "r") if 0 <= yy < h else None
    rng = np.random.default_rng(8)
    _weave(cells, 14, rng, wear=0.25).save(path)


# ---------------------------------------------------------------------- things that wrap round a jar or bottle
def wrap_noise(h, w, cy, cx, rng, octaves=4):
    """Smooth value noise 0..1 that repeats from the right edge to the left one."""
    out, amp, total = np.zeros((h, w), np.float32), 1.0, 0.0
    for o in range(octaves):
        ny, nx = max(2, int(cy * 2 ** o)), max(2, int(cx * 2 ** o))
        grid = rng.random((ny + 3, nx)).astype(np.float32)
        x = np.arange(w, dtype=np.float32) / w * nx
        y = np.arange(h, dtype=np.float32) / h * ny
        xi, yi = x.astype(int), y.astype(int)
        fx, fy = x - xi, y - yi
        fx, fy = fx * fx * (3 - 2 * fx), (fy * fy * (3 - 2 * fy))[:, None]
        a, b = grid[:, xi % nx], grid[:, (xi + 1) % nx]
        row = a + (b - a) * fx
        out += amp * (row[yi] * (1 - fy) + row[yi + 1] * fy)
        total += amp
        amp *= 0.55
    return out / total


def swirl(img, dx, dy):
    """Sample a wrapping image at shifted places: turns plain noise into currents."""
    h, w = img.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    x, y = (xx + dx) % w, np.clip(yy + dy, 0, h - 1.001)
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, y - y0
    x0 %= w
    x1 = (x0 + 1) % w
    return (img[y0, x0] * (1 - fx) + img[y0, x1] * fx) * (1 - fy) + (img[y0 + 1, x0] * (1 - fx) + img[y0 + 1, x1] * fx) * fy


def despair_liquid(path, size=(1024, 512)):
    """Acid green wisps turning in dark liquid. Wraps round the bottle; the top is the surface."""
    w, h = size
    rng = np.random.default_rng(31)
    a, b = wrap_noise(h, w, 3, 5, rng, 3) - 0.5, wrap_noise(h, w, 3, 5, rng, 3) - 0.5
    c, d = wrap_noise(h, w, 6, 10, rng, 3) - 0.5, wrap_noise(h, w, 6, 10, rng, 3) - 0.5
    body = swirl(wrap_noise(h, w, 3, 6, rng, 5), 420 * a + 90 * c, 260 * b + 60 * d)
    thread = 1 - np.abs(2 * swirl(wrap_noise(h, w, 3, 5, rng, 4), 520 * b + 80 * d, 300 * a + 70 * c) - 1)
    wisps = np.clip((thread - 0.80) / 0.20, 0, 1) ** 2.2
    depth = np.linspace(1.0, 0.0, h, dtype=np.float32)[:, None]  # 1 at the surface
    cloud = np.clip((body - 0.28) / 0.5, 0, 1)
    t = np.clip(0.10 + 0.50 * cloud + 0.18 * depth, 0, 1)[..., None]
    dark, mid, hot = (np.array(v, np.float32) for v in ((0.006, 0.060, 0.008), (0.115, 0.46, 0.030), (0.62, 0.98, 0.20)))
    lin = dark + (mid - dark) * t
    lin = lin + (hot - lin) * (wisps * (0.35 + 0.5 * depth))[..., None]
    lin *= 0.55 + 0.45 * depth[..., None] ** 0.7
    srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.maximum(lin, 1e-6) ** (1 / 2.4) - 0.055)
    Image.fromarray(np.clip(srgb * 255, 0, 255).astype(np.uint8)).save(path)


def crackle(h, w, cell, rng):
    """Distance (px) to the nearest crack of an old glaze; wraps round."""
    ny, nx = round(h / cell), round(w / cell)
    ch, cw = h / ny, w / nx
    jx, jy = rng.random((ny + 2, nx)), rng.random((ny + 2, nx))
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    ci, cj = (yy / ch).astype(int), (xx / cw).astype(int)
    best = np.full((h, w), 1e9, np.float32)
    second = best.copy()
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            i, j = ci + di, cj + dj
            px = (j + jx[np.clip(i + 1, 0, ny + 1), j % nx]) * cw
            py = (i + jy[np.clip(i + 1, 0, ny + 1), j % nx]) * ch
            dist = np.hypot(xx - px, yy - py).astype(np.float32)
            second = np.where(dist < best, best, np.minimum(second, dist))
            best = np.minimum(best, dist)
    return (second - best) / 2


def salt_glaze(path, size=(3072, 960)):
    """Cream stoneware painted in cobalt: bands, flower sprigs and SALT in a frame. The frame
    sits a quarter of the way along, which is the side that faces the room (-z)."""
    w, h = size
    rng = np.random.default_rng(41)
    k = 2  # draw at double size for smooth brush edges
    mask = Image.new("L", (w * k, h * k), 0)
    d = ImageDraw.Draw(mask)
    tau = 2 * math.pi

    def line(pts, width, v=255):
        pts = [(x * k, y * k) for x, y in pts]
        d.line(pts, fill=v, width=int(width * k), joint="curve")
        for x, y in (pts[0], pts[-1]):
            r = width * k / 2
            d.ellipse((x - r, y - r, x + r, y + r), fill=v)

    def stroke(pts, w0, w1, v=255):
        """Brush stroke that swells in the middle."""
        n = len(pts)
        for i, (x, y) in enumerate(pts):
            r = (w0 + (w1 - w0) * math.sin(math.pi * i / (n - 1))) * k / 2
            d.ellipse((x * k - r, y * k - r, x * k + r, y * k + r), fill=v)

    def band(y, width, wobble=2.5):
        ph = rng.uniform(0, tau, 3)
        line([(x, y + wobble * (math.sin(tau * x / w + ph[0]) + 0.5 * math.sin(3 * tau * x / w + ph[1]) + 0.3 * math.sin(8 * tau * x / w + ph[2]))) for x in range(-20, w + 21, 12)], width)

    for y, width in ((118, 26), (152, 7), (h - 112, 9), (h - 74, 30)):
        band(y, width)
    for i in range(64):  # dots between the bands
        x = (i + 0.5) * w / 64
        r = 6.5 + rng.uniform(-1, 1)
        d.ellipse(((x - r) * k, (186 - r) * k, (x + r) * k, (186 + r) * k), fill=235)

    def leaf(x, y, a, size_):
        for s_ in (-1, 1):
            stroke([(x + size_ * t * math.cos(a) - s_ * size_ * 0.20 * math.sin(math.pi * t) * math.sin(a),
                     y + size_ * t * math.sin(a) + s_ * size_ * 0.20 * math.sin(math.pi * t) * math.cos(a)) for t in np.linspace(0, 1, 26)], 5, size_ * 0.26, 240)

    def flower(x, y, r):
        for i in range(6):
            a = tau * i / 6 + 0.3
            for s_ in (-0.22, 0.22):
                stroke([(x + r * t * math.cos(a + s_ * math.sin(math.pi * t)), y + r * t * math.sin(a + s_ * math.sin(math.pi * t))) for t in np.linspace(0.34, 1, 20)], 4, r * 0.24, 235)
        d.ellipse(((x - r * 0.2) * k, (y - r * 0.2) * k, (x + r * 0.2) * k, (y + r * 0.2) * k), fill=255)

    fx, fy = w * 0.25, h * 0.535  # the frame
    fw, fh = 300, 196
    for grow, width in ((0, 12), (-22, 4)):
        a, b = fw + grow, fh + grow
        pts = []
        for i in range(161):  # soft-cornered frame that pinches in at the middle of each side
            t = tau * i / 160
            c, q = math.cos(t), math.sin(t)
            e = 0.42
            pts.append((fx + a * math.copysign(abs(c) ** e, c) * (1 - 0.05 * q * q * 0), fy + b * math.copysign(abs(q) ** e, q)))
        line(pts, width)
    for sx in (-1, 1):  # scrolls and leaves at both ends of the frame
        for sy in (-1, 1):
            x0, y0 = fx + sx * (fw + 6), fy + sy * 34
            curl = [(x0 + sx * (58 * t + 26 * math.sin(t * 5.2)), y0 + sy * (96 * t - 30 * (1 - math.cos(t * 5.2)))) for t in np.linspace(0, 1, 40)]
            stroke(curl, 6, 17)
        leaf(fx + sx * (fw + 14), fy, 0.0 if sx > 0 else math.pi, 78)
        for sy in (-1, 1):
            leaf(fx + sx * (fw - 66), fy + sy * (fh + 10), sy * (math.pi / 2) - sx * sy * 0.9, 58)
    size_ = 218
    font = ImageFont.truetype(os.path.join(FONTS, "kurale.ttf"), size_ * k)
    word = "SALT"
    gap = 14 * k
    total = sum(d.textlength(c, font=font) for c in word) + gap * 3
    x = fx * k - total / 2
    for c in word:
        d.text((x, (fy - 40) * k), c, font=font, fill=255, anchor="lm", stroke_width=4 * k, stroke_fill=255)
        x += d.textlength(c, font=font) + gap
    small = ImageFont.truetype(os.path.join(FONTS, "marck.ttf"), 118 * k)
    d.text((fx * k, (fy + 104) * k), "со", font=small, fill=245, anchor="mm", stroke_width=k, stroke_fill=245)
    # a vine all the way round the rest of the jar
    x0, x1 = fx + fw + 130, fx + w - fw - 130
    wave = lambda t: (x0 + (x1 - x0) * t, fy + 92 * math.sin(t * tau * 2.5 + math.pi / 2) * min(1, 6 * t, 6 * (1 - t)))
    pts = [wave(t) for t in np.linspace(0, 1, 420)]
    for shift in (0, -w):  # drawn twice so that it runs over the seam
        stroke([(x + shift, y) for x, y in pts], 9, 13)
        for i in range(5):
            t = (i + 0.5) / 5
            x, y = wave(t)
            s_ = 1 if y < fy else -1
            flower(x + shift, fy + s_ * 84, 88)
        for i in range(21):
            t = 0.03 + 0.94 * i / 20
            (x, y), (xb, yb) = wave(t), wave(min(1, t + 0.01))
            a = math.atan2(yb - y, xb - x)
            for s_ in (-1, 1):
                if abs((t * 5) % 1 - 0.5) > 0.16:
                    leaf(x + shift, y, a + s_ * 0.95, 66)
    mask = mask.resize((w, h), Image.LANCZOS)
    m = np.asarray(mask, np.float32) / 255.0
    halo = np.asarray(mask.filter(ImageFilter.GaussianBlur(5)), np.float32) / 255.0  # cobalt bleeds in the kiln
    streak = wrap_noise(h, w, 26, 9, rng, 4)
    big = wrap_noise(h, w, 2, 5, rng, 5)
    fine = rng.normal(0, 1, (h, w)).astype(np.float32)
    clay = np.array([216, 204, 174], np.float32) * (0.86 + 0.24 * big[..., None] + 0.010 * fine[..., None])
    clay = clay * (1 - 0.10 * np.clip((wrap_noise(h, w, 3, 6, rng, 4) - 0.5) * 4, 0, 1)[..., None] * np.array([0.5, 0.8, 1.4], np.float32))
    # iron specks in the clay
    specks = Image.new("L", (w, h), 0)
    ds = ImageDraw.Draw(specks)
    for _ in range(1500):
        x, y, r = rng.uniform(0, w), rng.uniform(0, h), rng.uniform(0.6, 2.6) * rng.uniform(0.5, 1.0)
        ds.ellipse((x - r, y - r, x + r, y + r), fill=int(rng.uniform(70, 210)))
    sp = np.asarray(specks.filter(ImageFilter.GaussianBlur(0.7)), np.float32)[..., None] / 255.0
    clay = clay * (1 - sp * np.array([0.52, 0.66, 0.78], np.float32))
    ink = np.clip(m * (0.66 + 0.55 * streak) + 0.20 * halo * (1 - m), 0, 1)[..., None]
    cobalt = np.array([30, 50, 112], np.float32) * (0.72 + 0.55 * streak[..., None])
    a = clay * (1 - ink) + cobalt * ink
    # crackle, stronger where tea-coloured dirt got in
    crack = np.exp(-(crackle(h, w, 62, rng) / 1.15) ** 2) * np.clip((wrap_noise(h, w, 3, 7, rng, 3) - 0.30) * 2.2, 0.12, 1)
    a = a * (1 - 0.46 * crack[..., None] * np.array([0.8, 1.0, 1.15], np.float32))
    # hands and years: darker towards the foot and under the lid, a few runs of damp
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    dirt = np.clip((yy - 0.86) / 0.14, 0, 1) ** 1.5 * 0.5 + np.clip((0.12 - yy) / 0.12, 0, 1) * 0.35
    runs = np.zeros((h, w), np.float32)
    xx = np.arange(w, dtype=np.float32)[None]
    for _ in range(9):
        cx, ln, wd = rng.uniform(0, w), rng.uniform(0.25, 0.8), rng.uniform(7, 20)
        dx = np.abs((xx - cx + w / 2) % w - w / 2) + 5 * np.sin(yy * 14 + cx)
        runs += np.exp(-(dx / wd) ** 2) * np.clip(1 - yy / ln, 0, 1) * 0.22
    a = a * (1 - np.clip(dirt * (0.5 + 0.9 * big) + runs, 0, 0.8)[..., None] * np.array([0.55, 0.75, 1.0], np.float32))
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(path)


def make_all(folder):
    os.makedirs(folder, exist_ok=True)
    for name, fn in (("potion_labels.png", label_sheet), ("doily.png", doily), ("folk_apron.png", apron), ("shirt_stitch.png", stitch_band),
                     ("despair_tag.png", despair_tag), ("despair_liquid.png", despair_liquid), ("salt_glaze.png", salt_glaze)):
        p = os.path.join(folder, name)
        newest = os.path.getmtime(os.path.abspath(__file__))
        if not os.path.exists(p) or os.path.getmtime(p) < newest:
            fn(p)
    return folder


if __name__ == "__main__":
    make_all(sys.argv[1])
