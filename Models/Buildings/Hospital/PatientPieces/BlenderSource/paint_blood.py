"""Paints the blood of the medical room with numpy: the finger writing, a spray, a pool, a drag mark and hand prints.
Run:  blender -b --factory-startup -P paint_blood.py -- <PatientPieces folder>"""
import math
import os
import sys

import bpy
import numpy as np

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
rng = np.random.default_rng(44)
# capital letters as finger strokes, in a box 1 wide and 1 high, y down
LETTERS = {
    "W": [[(0, 0), (.22, 1), (.5, .35), (.78, 1), (1, 0)]], "E": [[(.95, .02), (.08, 0), (.05, 1), (1, .97)], [(.08, .5), (.78, .47)]],
    "T": [[(0, .03), (1, 0)], [(.5, 0), (.47, 1)]], "R": [[(.08, 1), (.05, 0), (.7, .03), (.9, .25), (.65, .5), (.1, .52)], [(.4, .52), (1, 1)]],
    "I": [[(.5, 0), (.47, 1)]], "D": [[(.08, 0), (.06, 1), (.6, .95), (.95, .62), (.9, .3), (.55, .03), (.02, 0)]],
    "O": [[(.52, 0), (.12, .2), (.03, .6), (.35, .98), (.8, .88), (.98, .45), (.8, .08), (.45, .0)]],
    "S": [[(.92, .12), (.5, 0), (.1, .2), (.3, .46), (.75, .58), (.92, .82), (.5, 1), (.03, .88)]],
    "A": [[(.02, 1), (.48, 0), (1, 1)], [(.2, .66), (.84, .63)]], "V": [[(0, 0), (.5, 1), (1, 0)]], "H": [[(.06, 0), (.03, 1)], [(.94, 0), (.97, 1)], [(.05, .52), (.95, .47)]],
}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(h, w, cell, octaves=4):
    out, gain = np.zeros((h, w), np.float32), 1.0
    for _ in range(octaves):
        gh, gw = int(h / cell) + 3, int(w / cell) + 3
        g = rng.random((gh, gw)).astype(np.float32)
        y, x = np.arange(h) / cell, np.arange(w) / cell
        yi, xi = y.astype(int), x.astype(int)
        fy, fx = (smooth(0, 1, y - yi))[:, None], smooth(0, 1, x - xi)[None]
        a = g[yi][:, xi] * (1 - fx) + g[yi][:, xi + 1] * fx
        b = g[yi + 1][:, xi] * (1 - fx) + g[yi + 1][:, xi + 1] * fx
        out += gain * (a * (1 - fy) + b * fy)
        gain, cell = gain * 0.55, max(cell / 2, 1.0)
    out -= out.min()
    return out / out.max()


class Wall:
    """depth = how much blood is there; anything past 0.5 covers the wall."""

    def __init__(self, w, h, rough=9.0):
        self.w, self.h = w, h
        self.depth = np.zeros((h, w), np.float32)
        self.wx, self.wy = (noise(h, w, 26) - 0.5) * rough * 2, (noise(h, w, 26) - 0.5) * rough * 2
        self.grain = noise(h, w, 5, 3)

    def spot(self, x0, y0, x1, y1):
        x0, x1 = max(0, int(x0)), min(self.w, int(x1) + 1)
        y0, y1 = max(0, int(y0)), min(self.h, int(y1) + 1)
        if x0 >= x1 or y0 >= y1:
            return None
        yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
        return (slice(y0, y1), slice(x0, x1)), xx + self.wx[y0:y1, x0:x1], yy + self.wy[y0:y1, x0:x1]

    def add(self, where, amount):
        self.depth[where] = np.maximum(self.depth[where], amount)

    def stroke(self, points, width, dry=0.5, wet=1.0):
        """A finger drawn along points: full at the start, streaky and thin where the blood ran out."""
        p = np.array(points, np.float32)
        d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
        s = np.linspace(0, d[-1], max(3, int(d[-1] / 14)))
        c = np.stack([np.interp(s, d, p[:, k]) for k in (0, 1)], 1)
        c[1:-1] = (c[:-2] + 2 * c[1:-1] + c[2:]) / 4
        c += np.cumsum(rng.normal(0, 0.5, c.shape), 0) * 0.6
        lanes = rng.random(9)
        for i, (a, b) in enumerate(zip(c, c[1:])):
            r = width * (1.05 - 0.28 * s[i] / d[-1] + 0.07 * math.sin(i * 0.17 + points[0][0]))
            hit = self.spot(min(a[0], b[0]) - r * 2, min(a[1], b[1]) - r * 2, max(a[0], b[0]) + r * 2, max(a[1], b[1]) + r * 2)
            if hit is None:
                continue
            where, xx, yy = hit
            t = b - a
            n2 = max(float(t @ t), 1e-6)
            u = np.clip(((xx - a[0]) * t[0] + (yy - a[1]) * t[1]) / n2, 0, 1)
            side = ((xx - a[0]) * -t[1] + (yy - a[1]) * t[0]) / math.sqrt(n2)
            far = np.hypot(xx - a[0] - u * t[0], yy - a[1] - u * t[1])
            body = smooth(r, r * 0.78, far)
            lane = lanes[np.clip(((side / r + 1) * 4.5).astype(int), 0, 8)]
            gone = dry * smooth(0.35, 1.0, s[i] / d[-1] + (self.grain[where] - 0.5) * 0.7) * (0.35 + lane)
            self.add(where, body * wet * np.clip(1 - gone, 0.0, 1) * (0.78 + 0.22 * smooth(0.2, 0.9, np.abs(side) / r)))
        return c

    def drip(self, x, y, long_, r):
        n = max(3, int(long_ / 3))
        for i in range(n):
            t = i / (n - 1)
            x += rng.normal(0, 0.25)
            rr = r * (1.15 - 0.6 * t) if t < 0.93 else r * 1.15
            hit = self.spot(x - rr * 3, y + t * long_ - rr * 2 - 6, x + rr * 3, y + t * long_ + rr * 2 + 6)
            if hit:
                where, xx, yy = hit
                self.add(where, smooth(rr * 1.15, rr * 0.7, np.hypot(xx - self.wx[where] * 0.8 - x, (yy - self.wy[where] - y - t * long_) * 0.6)) * (0.80 + 0.2 * t))

    def drop(self, x, y, r, way=None, tail=0.0):
        """A droplet; one that came in at a slant has a tail."""
        steps = 1 if way is None else 7
        for i in range(steps):
            k = i / max(1, steps - 1)
            cx, cy, rr = x + (way[0] * tail * k if way else 0), y + (way[1] * tail * k if way else 0), r * (1 - 0.8 * k)
            hit = self.spot(cx - rr * 2 - 8, cy - rr * 2 - 8, cx + rr * 2 + 8, cy + rr * 2 + 8)
            if hit:
                where, xx, yy = hit
                soft = min(1.0, r / 12)
                self.add(where, smooth(rr * 1.15 + 0.7, rr * 0.75 - 0.5, np.hypot(xx - self.wx[where] * (1 - soft) - cx, yy - self.wy[where] * (1 - soft) - cy)))

    def save(self, name):
        d = np.clip(self.depth, 0, 1)
        n = noise(self.h, self.w, 60)
        thick = np.clip(d * (0.65 + 0.7 * n), 0, 1)[..., None]
        thin, full = np.array((0.36, 0.030, 0.020)), np.array((0.105, 0.007, 0.006))  # sRGB comes below
        colour = thin * (1 - thick) + full * thick
        alpha = smooth(0.06, 0.55, d) * (0.82 + 0.18 * n)
        srgb = 1.055 * np.maximum(colour, 0.0031308) ** (1 / 2.4) - 0.055
        out = np.dstack([srgb * 0.92, alpha]).astype(np.float32)[::-1]
        image = bpy.data.images.new(name, self.w, self.h, alpha=True)
        image.colorspace_settings.name = "Non-Color"
        image.alpha_mode = "STRAIGHT"
        image.pixels.foreach_set(out.ravel())
        image.filepath_raw = os.path.join(OUT, name + ".png")
        image.file_format = "PNG"
        image.save()
        print("PAINTED", name)


def writing():
    wall = Wall(2048, 960, 5.0)
    y, tall = 60, 300
    for line, x, step in (("WE TRIED", 250, 196), ("TO SAVE HER", 40, 181)):
        for i, letter in enumerate(line):
            if letter == " ":
                continue
            w, h = 132 * rng.uniform(0.9, 1.08), tall * rng.uniform(0.90, 1.06)
            if letter == "W":
                w *= 1.25
            x0, y0, lean = x + i * step + rng.uniform(-6, 6), y + rng.uniform(-14, 14) + i * 3.0, rng.uniform(-0.05, 0.09)
            for stroke in LETTERS[letter]:
                pts = [(x0 + px * w - (py - 0.5) * h * lean, y0 + py * h) for px, py in stroke]
                c = wall.stroke(pts, 19 * rng.uniform(0.88, 1.12), 0.55)
                for k in rng.choice(len(c), 2, replace=False):
                    if rng.random() < 0.62:
                        wall.drip(c[k][0], c[k][1], rng.uniform(40, 330) * rng.random() + 25, rng.uniform(3.5, 7.0))
                low = c[np.argmax(c[:, 1])]
                if rng.random() < 0.6:
                    wall.drip(low[0], low[1], rng.uniform(60, 260), rng.uniform(4, 8))
        y += tall + 75
    for _ in range(90):
        wall.drop(rng.uniform(20, 2028), rng.uniform(20, 940), rng.exponential(2.2) + 1)
    wall.save("blood_writing")


def spray():
    """Thrown from the lower left, as from an artery."""
    wall = Wall(1024, 1024, 5.0)
    for _ in range(620):
        a, r = rng.normal(-0.82, 0.30), rng.gamma(4.0, 135)
        way = (math.cos(a), math.sin(a))
        size = rng.exponential(4.2) * (1.25 - min(r, 1000) / 1100) + 1.2
        wall.drop(70 + way[0] * r, 940 + way[1] * r, min(size, 26), way, size * rng.uniform(1, 5))
    for k in range(4):  # the pulses
        s = np.linspace(0.05, 1, 60)
        for t in s:
            a = -0.45 - 0.22 * k - 0.35 * t
            x, y = 90 + math.cos(a) * 830 * t, 930 + math.sin(a) * 900 * t
            r = (13 * (1 - t) + 4) * rng.uniform(0.5, 1.3)
            wall.drop(x + rng.normal(0, 7), y + rng.normal(0, 7), r, (math.cos(a), math.sin(a)), r * 2)
            if rng.random() < 0.10:
                wall.drip(x, y, rng.uniform(40, 260), rng.uniform(2.5, 5.0))
    wall.save("blood_spray")


def pool():
    wall = Wall(1024, 1024, 30.0)
    yy, xx = np.mgrid[0:1024, 0:1024].astype(np.float32)
    for x, y, r in ((500, 480, 250), (640, 600, 190), (380, 620, 150), (560, 330, 130), (740, 470, 90)):
        far = np.hypot(xx + wall.wx * 2 - x, yy + wall.wy * 2 - y)
        wall.depth = np.maximum(wall.depth, smooth(r, r * 0.93, far) * (0.80 + 0.2 * smooth(r, r * 0.4, far)))
    wall.wx, wall.wy = wall.wx / 6, wall.wy / 6
    for _ in range(170):
        a, r = rng.uniform(0, 6.283), rng.normal(370, 75)
        wall.drop(520 + math.cos(a) * r, 510 + math.sin(a) * r, rng.exponential(4) + 1.2)
    wall.save("blood_pool")


def drag():
    """Somebody was pulled along the floor."""
    wall = Wall(512, 1024, 4.0)
    y = np.linspace(-40, 1064, 40)
    for x, w, wet in ((170, 30, 0.8), (225, 44, 0.9), (290, 38, 0.8), (345, 24, 0.7), (255, 80, 0.55)):
        way = x + 16 * np.sin(y / 1024 * 6.283 + x)
        wall.stroke(list(zip(way, y)), w, 0.0, wet)
    streak = np.repeat(noise(8, 512, 7, 3)[:1], 1024, 0)
    long_ = noise(1024, 512, 90)
    wall.depth *= np.clip(0.25 + 1.3 * streak * (0.5 + long_), 0, 1)
    for _ in range(40):
        wall.drop(rng.normal(256, 110), rng.uniform(10, 1014), rng.exponential(3) + 1)
    t, x = np.linspace(0, 1, 1024)[:, None], np.arange(512)[None]
    ragged = 0.05 * np.sin(x * 0.11) + 0.04 * np.sin(x * 0.043 + 2)
    wall.depth *= smooth(0.0, 0.16, t + ragged) * smooth(1.0, 0.80, t + ragged)
    wall.save("blood_drag")


def hands():
    """Two hands that slid down the wall."""
    wall = Wall(768, 1024, 3.0)
    for x0, y0, s, flip, slide in ((230, 190, 1.0, 1, 430), (560, 330, 0.96, -1, 300)):
        tips = [(-78, 62, 17), (-42, -82, 16), (-6, -100, 17), (30, -84, 16), (62, -44, 14)]
        for dx, dy, r in tips:
            x, y = x0 + dx * s * flip, y0 + dy * s
            wall.stroke([(x0 + dx * 0.62 * s * flip, y0 + 40 * s), (x, y)], r * 0.86 * s, 0.1, 0.85)
            wall.stroke([(x, y), (x + rng.normal(0, 10), y + slide * rng.uniform(0.6, 1.0))], r * 0.8 * s, 1.1, 0.85)
        for dx, dy, r in ((-28, 62, 40), (24, 58, 42), (0, 96, 42)):
            wall.drop(x0 + dx * s * flip, y0 + dy * s, r * s)
        wall.stroke([(x0, y0 + 90 * s), (x0 + rng.normal(0, 14), y0 + slide)], 54 * s, 1.2, 0.8)
        for _ in range(4):
            wall.drip(x0 + rng.normal(0, 40), y0 + rng.uniform(60, slide), rng.uniform(80, 330), rng.uniform(3, 6))
    wall.save("blood_hands")


def grime():
    """Years of dirt and old blood over the whole floor, so that what lies on it can be seen."""
    y, x = np.mgrid[-1:1:512j, -1:1:512j]
    edge = np.minimum(1 - np.abs(x), 1 - np.abs(y)) + (noise(512, 512, 40) - 0.5) * 0.16
    dirt = noise(512, 512, 120)
    rgba = np.ones((512, 512, 4), np.float32)
    rgba[..., :3] = np.array((0.085, 0.066, 0.050)) * (0.6 + 0.8 * noise(512, 512, 60))[..., None]
    rgba[..., 3] = smooth(0.0, 0.10, edge) * (0.62 + 0.30 * dirt)
    image = bpy.data.images.new("floor_grime", 512, 512, alpha=True)
    image.pixels.foreach_set(rgba[::-1].ravel())
    image.filepath_raw, image.file_format = os.path.join(OUT, "floor_grime.png"), "PNG"
    image.save()


writing(), spray(), pool(), drag(), hands(), grime()
