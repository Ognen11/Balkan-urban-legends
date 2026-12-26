"""Models the village: houses, barn, church, bell tower, fence, woodpile, haystack and well.

blender -b --factory-startup --python build_village_models.py -- <output folder> [preview.png]
Everything is written in Godot space: x right, y up, the front looks along +z, metres.
Each model becomes one .glb with named materials; the Godot side gives those names their textures.
Boxes for collision go to collision.json.
"""
import json, math, os, random, sys
import bpy
from mathutils import Matrix, Vector, noise

OUT = sys.argv[sys.argv.index("--") + 1:]
SIZE = {"Logs": 1.25, "Boards": 2.0, "Stone": 2.4, "Plaster": 2.2, "Shingles": 3.0, "Snow": 2.0, "Hay": 2.5, "Glass": 1.0, "Iron": 1.0}
COLUMNS = [(.0, .132), (.142, .283), (.293, .418), (.425, .556), (.565, .708), (.718, .848), (.856, .995)]
V = Vector


def fbm(x, y, z=0.0):
    return noise.fractal(V((x, y, z)), 1.0, 2.0, 3)


class Model:
    def __init__(self, name, seed=1):
        self.name, self.rng = name, random.Random(seed)
        self.v, self.f, self.uv, self.mat, self.col, self.smooth, self.boxes = [], [], [], [], [], [], []

    def face(self, mat, pts, uvs, tint=1.0, smooth=False):
        k = len(self.v)
        self.v += [tuple(p) for p in pts]
        self.f.append(tuple(range(k, k + len(pts))))
        self.uv.append([(u / SIZE[mat], v / SIZE[mat]) for u, v in uvs])
        self.mat.append(mat)
        self.col.append([tint] * len(pts) if isinstance(tint, (int, float)) else tint)
        self.smooth.append(smooth)

    def box(self, mat, c, s, m=None, grain=None, tint=None):
        """Box at c with size s. grain is the axis the wood runs along."""
        m = m or Matrix()
        grain = max(range(3), key=lambda i: s[i]) if grain is None else grain
        t = self.rng.uniform(.78, 1.08) if tint is None else tint
        o1, o2 = self.rng.random() * 3, self.rng.random() * 3
        c = V(c)
        for a in range(3):
            b, d = (a + 1) % 3, (a + 2) % 3
            for sign in (-1, 1):
                pts, uvs = [], []
                for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    x = [0, 0, 0]
                    x[a], x[b], x[d] = sign * s[a] / 2, p * s[b] / 2, q * s[d] / 2
                    pts.append(c + m @ V(x))
                    along, across = (x[b], x[d]) if grain == b else (x[d], x[b]) if grain == d else (x[b], x[d])
                    if mat in ("Stone", "Plaster"):
                        w = c + V(x)
                        along, across = (w.y, w.z if a == 0 else w.x) if a != 1 else (w.z, w.x)
                        o1 = o2 = 0
                    uvs.append((across + o1, along + o2))
                if sign < 0:
                    pts.reverse(); uvs.reverse()
                self.face(mat, pts, uvs, t)

    def log(self, a, b, h=.27, d=.24, round_=False):
        """Hewn log between a and b, slightly uneven, using one trunk of the texture."""
        a, b = V(a), V(b)
        x = (b - a).normalized()
        up = V((0, 1, 0)) if abs(x.y) < .9 else V((0, 0, 1))
        n = x.cross(up).normalized(); up = n.cross(x)
        L = (b - a).length
        c0, c1 = self.rng.choice(COLUMNS)
        t, v0, steps, sides = self.rng.uniform(.72, 1.1), self.rng.random() * 2, max(1, int(L / 1.6)), 8
        cut = .5 if round_ else .27
        prof = [(-.5, -.5 + cut), (-.5, .5 - cut), (-.5 + cut * .7, .5), (.5 - cut * .7, .5), (.5, .5 - cut), (.5, -.5 + cut), (.5 - cut * .7, -.5), (-.5 + cut * .7, -.5)]
        if round_:
            prof = [(.5 * math.cos(-math.pi + k * -math.pi / 4), .5 * math.sin(k * math.pi / 4)) for k in range(8)]
        seed = self.rng.random() * 50
        rings = []
        for k in range(steps + 1):
            p = a + x * (L * k / steps)
            g = 1 + .07 * fbm(k * .9 + seed, 3)
            q = p + n * .018 * fbm(k * .8, seed) + up * .012 * fbm(seed, k * .7)
            rings.append([q + n * (u * d * g) + up * (w * h * g) for u, w in prof])
        S = SIZE["Logs"]
        us = [.12, .88, .95, .6, .5, .9, .3, .05]  # where each edge falls inside the trunk's stripe
        for k in range(steps):
            for j in range(sides):
                i = (j + 1) % sides
                pts = [rings[k][j], rings[k][i], rings[k + 1][i], rings[k + 1][j]]
                u0, u1 = (c0 + (c1 - c0) * (j % 4) / 4) * S, (c0 + (c1 - c0) * (j % 4 + 1) / 4) * S
                vv = [v0 + L * k / steps, v0 + L * (k + 1) / steps]
                self.face("Logs", pts, [(u0, vv[0]), (u1, vv[0]), (u1, vv[1]), (u0, vv[1])], t * (.62 if j in (5, 6, 7) and not round_ else 1), True)
        for ring, flip in ((rings[0], True), (rings[-1], False)):
            pts = ring[::-1] if flip else ring
            self.face("Boards", pts, [((p - pts[0]).dot(n) + .3, (p - pts[0]).dot(up) * .3) for p in pts], t * 1.35)

    def grid(self, mat, rows, tint=1.0, scale=1.0):
        """Smooth surface through rows of points."""
        for r in range(len(rows) - 1):
            for c in range(len(rows[0]) - 1):
                p = [rows[r][c], rows[r][c + 1], rows[r + 1][c + 1], rows[r + 1][c]]
                self.face(mat, p, [(q[0] * scale, q[2] * scale) for q in p], tint, True)

    def solid(self, c, s, yaw=0):
        self.boxes.append([*c, *s, yaw])

    def object(self):
        mesh = bpy.data.meshes.new(self.name)
        flip = Matrix.Rotation(math.radians(90), 4, "X")
        mesh.from_pydata([flip @ V(p) for p in self.v], [], self.f)
        names = sorted(set(self.mat))
        for n in names:
            mesh.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
        uv, col = mesh.uv_layers.new(name="UVMap"), mesh.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
        for p, m, u, c, s in zip(mesh.polygons, self.mat, self.uv, self.col, self.smooth):
            p.material_index, p.use_smooth = names.index(m), s
            for i, l in enumerate(p.loop_indices):
                uv.data[l].uv = u[i]
                k = min(1.0, c[i] * .8)
                col.data[l].color = (k, k, k, 1)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=.0004)
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.select_set(False)
        return obj


# ---------- parts of a house ----------
def log_walls(m, hx, hz, y0, y1, openings, h=.27, d=.24):
    """Four walls of stacked logs crossing at the corners. openings: (side, from, to, bottom, top)."""
    rows = round((y1 - y0) / h)
    h = (y1 - y0) / rows
    for side in ("front", "back", "left", "right"):
        along_x = side in ("front", "back")
        reach, at = (hx, hz) if along_x else (hz, hx)
        at *= 1 if side in ("front", "right") else -1
        for r in range(rows + (0 if along_x else 1)):
            y = y0 + h * (r + .5) - (0 if along_x else h / 2)
            hh = h * 1.04
            if not along_x and r in (0, rows):
                y += h / 4 if r == 0 else -h / 4; hh = h / 2
            spans = [(-reach - .2 - m.rng.random() * .07, reach + .2 + m.rng.random() * .07)]
            for s, a, b, lo, hi in openings:
                if s == side and lo < y + h * .3 and hi > y - h * .3:
                    spans = [q for p in spans for q in ((p[0], min(p[1], a)), (max(p[0], b), p[1])) if q[1] - q[0] > .06]
            for a, b in spans:
                m.log((a, y, at) if along_x else (at, y, a), (b, y, at) if along_x else (at, y, b), hh, d)


def side_frame(side, hx, hz):
    """Position on a wall -> point; x runs along the wall, y up, z outwards."""
    yaw = {"front": 0, "right": 90, "back": 180, "left": 270}[side]
    R = Matrix.Rotation(math.radians(yaw), 3, "Y")
    out = hz if side in ("front", "back") else hx
    return R, lambda x, y, z: R @ V((x, y, out + z))


def window(m, side, x, y, w, h, hx, hz, shutters=True, open_=True):
    R, P = side_frame(side, hx, hz)
    F = .1
    for sx in (-1, 1):
        m.box("Boards", P(x + sx * (w / 2 + F / 2 - .01), y, .06), (F, h + 2 * F, .26), R, 1)
    for sy in (-1, 1):
        m.box("Boards", P(x, y + sy * (h / 2 + F / 2 - .01), .06 + (.03 if sy < 0 else 0)), (w + 2.6 * F, F, .26 + (.06 if sy < 0 else 0)), R, 0)
    m.box("Boards", P(x, y, .02), (.04, h, .05), R, 1); m.box("Boards", P(x, y + h * .1, .02), (w, .04, .05), R, 0)
    pts = [P(x + a * w / 2, y + b * h / 2, -.01) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    m.face("Glass", pts, [(0, 1), (1, 1), (1, 0), (0, 0)])
    rows = [[P(x + (k / 6 - .5) * (w + .2), y - h / 2 - .01 + (.075 * math.sin(math.pi * k / 6) ** .5 * (1 + .5 * fbm(k, x)) if 0 < j < 3 else 0), j * .075 + .0) for k in range(7)] for j in range(4)]
    m.grid("Snow", rows[::-1])
    if shutters:
        for sx in (-1, 1):
            swing = Matrix.Rotation(math.radians(sx * (m.rng.uniform(8, 24))), 3, "Y")
            hinge = P(x + sx * (w / 2 + F), y, .17)
            for k in range(3):
                m.box("Boards", hinge + R @ swing @ V((sx * w / 6 * (k + .5), 0, 0)), (w / 6 - .008, h + .08, .035), R @ swing, 1)
            for q in (-.32, .32):
                m.box("Boards", hinge + R @ swing @ V((sx * w / 4, h * q, .03)), (w / 2 - .04, .08, .03), R @ swing, 0)


def door(m, side, x, w, h, hx, hz, y0):
    R, P = side_frame(side, hx, hz)
    n = max(4, round(w / .2))
    for k in range(n):
        m.box("Boards", P(x - w / 2 + w * (k + .5) / n, y0 + h / 2, -.02 + m.rng.uniform(-.006, .006)), (w / n - .008, h, .06), R, 1)
    for q in (.2, .52, .84):
        m.box("Boards", P(x, y0 + h * q, .035), (w - .08, .12, .05), R, 0)
    m.box("Boards", P(x, y0 + h * .36, .03), (.1, h * .52, .04), R @ Matrix.Rotation(math.radians(38), 3, "Z"), 1)
    for sx in (-1, 1):
        m.box("Boards", P(x + sx * (w / 2 + .08), y0 + h / 2, .05), (.17, h + .1, .32), R, 1)
    m.box("Boards", P(x, y0 + h + .1, .06), (w + .55, .22, .34), R, 0)
    m.box("Iron", P(x + w * .36, y0 + h * .48, .05), (.03, .2, .05), R, 1, .5)
    m.box("Iron", P(x + w * .30, y0 + h * .48, .09), (.14, .025, .025), R, 0, .5)


def roof(m, ex, ez, y, top, ridge, gable=False, thick=.3, seed=0, bare=.0, course=.36, step=.24):
    """Shingled roof with stepped courses and a snow blanket. ridge is half its length, along x."""
    def height(x, z):
        a = (1 - abs(z) / ez)
        if not gable:
            a = min(a, (ex - abs(x)) / max(ex - ridge, .01))
        return y + (top - y) * a
    # Courses, each lifted at its lower edge so the rows cast real shadows.
    def slope(corner_a, corner_b, top_a, top_b):
        a, b, c, d = map(V, (corner_a, corner_b, top_b, top_a))
        up = ((c + d) / 2 - (a + b) / 2)
        n = max(3, round(up.length / course))
        normal = (b - a).cross(up).normalized()
        if normal.y < 0: normal = -normal
        off = m.rng.random() * 3
        for k in range(n):
            t0, t1 = k / n - (.012 if k else 0), (k + 1) / n
            p, q, r, s = a.lerp(d, t0), b.lerp(c, t0), b.lerp(c, t1), a.lerp(d, t1)
            parts = max(1, round((q - p).length / 1.3))
            lift = [normal * (.05 + .028 * m.rng.uniform(-1, 1)) for _ in range(parts + 1)]
            for j in range(parts):
                u0, u1 = j / parts, (j + 1) / parts
                A, B = p.lerp(q, u0) + lift[j], p.lerp(q, u1) + lift[j + 1]
                C, D = s.lerp(r, u1) + normal * .004, s.lerp(r, u0) + normal * .004
                x0, x1, y0_, y1_ = [(w - a).dot((b - a).normalized()) + off for w in (A, B, C, D)], None, up.length * t0, up.length * t1
                tint = m.rng.uniform(.7, 1.05)
                m.face("Shingles", (A, B, C, D), [(x0[0], y0_), (x0[1], y0_), (x0[2], y1_), (x0[3], y1_)], tint)
                m.face("Shingles", (A - lift[j] * 1.1, B - lift[j + 1] * 1.1, B, A), [(x0[0], y0_), (x0[1], y0_), (x0[1], y0_ + .06), (x0[0], y0_ + .06)], tint * .5)
    rx = ex if gable else ridge
    slope((-ex, y, ez), (ex, y, ez), (-rx, top, 0), (rx, top, 0))
    slope((ex, y, -ez), (-ex, y, -ez), (rx, top, 0), (-rx, top, 0))
    if not gable:
        slope((ex, y, ez), (ex, y, -ez), (rx, top, 0), (rx, top, 0))
        slope((-ex, y, -ez), (-ex, y, ez), (-rx, top, 0), (-rx, top, 0))
    # Underside and rafter ends
    if gable:
        for s in (-1, 1):
            pts = [(-ex, y - .04, s * ez), (ex, y - .04, s * ez), (ex, top - .06, 0), (-ex, top - .06, 0)]
            m.face("Boards", pts[::-1] if s > 0 else pts, [(p[2] * 1.3, p[0]) for p in (pts[::-1] if s > 0 else pts)], .42)
            for e in (-1, 1):
                run = V((0, top - y, -s * ez)); L = run.length
                rot = Matrix.Rotation(s * math.atan2(top - y, ez), 3, "X")
                m.box("Boards", (e * (ex - .02), (y + top) / 2 - .06, s * ez / 2), (.06, .24, L + .05), rot, 2)
    else:
        pts = [(-ex, y - .03, -ez), (ex, y - .03, -ez), (ex, y - .03, ez), (-ex, y - .03, ez)]
        m.face("Boards", pts, [(p[0], p[2]) for p in pts], .42)
    for s in (-1, 1):
        n = round(2 * ex / .75)
        for k in range(n):
            m.box("Boards", (-ex + 2 * ex * (k + .5) / n, y - .1, s * (ez - .42)), (.1, .13, .8), None, 2, .6)
        m.box("Boards", (0, y - .02, s * (ez - .015)), (2 * ex, .12, .04), None, 0, .7)
    # Snow blanket: a height field over the plan, thinner in patches so shingles show through.
    nx, nz = max(8, round(2 * ex / step)), max(8, round(2 * ez / step))
    nz += nz % 2
    rows = []
    for j in range(nz + 1):
        row = []
        for i in range(nx + 1):
            x, z = (i / nx * 2 - 1) * (ex + .05), (j / nz * 2 - 1) * (ez + .05)
            edge = min(ex + .05 - abs(x), ez + .05 - abs(z))
            base = height(max(-ex, min(ex, x)), max(-ez, min(ez, z)))
            # Round the ridge and hips
            soft = sum(height(max(-ex, min(ex, x + a)), max(-ez, min(ez, z + b))) for a, b in ((.25, 0), (-.25, 0), (0, .25), (0, -.25))) / 4
            base = max(base, .5 * base + .5 * soft)
            steep = math.hypot(1, (top - y) / ez)
            t = thick * (.72 + .55 * fbm(x * .55 + seed, z * .55)) * min(1, max(0, edge / .2)) ** .5
            slide = fbm(x * .42 + 9.7 * seed, z * .8 + 4) + bare - .25 * max(0, 1 - abs(z) / ez - .55)
            t *= 1 - min(1, max(0, (slide - .30) / .12))
            row.append(V((x, base + (t * steep * .85 if t > .015 else -.09), z)))
        rows.append(row)
    for r in rows:
        r.insert(0, r[0] - V((0, .05, 0))); r.append(r[-1] - V((0, .05, 0)))
    m.grid("Snow", rows[::-1])
    return height


def drift(m, hx, hz, gaps, seed=0, tall=.42):
    """Snow banked against the walls. gaps: (side, from, to) stay clear, such as doors."""
    rows = []
    ring = []
    n = 14
    for side, (ax, az), (bx, bz) in (("front", (-hx, hz), (hx, hz)), ("right", (hx, hz), (hx, -hz)), ("back", (hx, -hz), (-hx, -hz)), ("left", (-hx, -hz), (-hx, hz))):
        for k in range(n):
            t = k / n
            along = (t - .5) * 2 * (hx if side in ("front", "back") else hz)
            clear = 1.0
            for s, a, b in gaps:
                if s == side:
                    clear = min(clear, max(0, min(1, max(a - along, along - b) / .7)))
            nx, nz = {"front": (0, 1), "right": (1, 0), "back": (0, -1), "left": (-1, 0)}[side]
            if k == 0:
                px, pz = {"front": (-1, 0), "right": (0, 1), "back": (1, 0), "left": (0, -1)}[side]
                nx, nz = (nx + px), (nz + pz)
            ring.append((ax + (bx - ax) * t, az + (bz - az) * t, nx, nz, clear))
    ring.append(ring[0])
    for off, h in ((-.1, 1), (.12, .93), (.45, .62), (.9, .28), (1.5, .02), (2.3, -.9)):
        row = []
        for x, z, nx, nz, clear in ring:
            wob = .75 + .8 * fbm(x * .5 + seed, z * .5 + 3)
            w = off * (.8 + .5 * fbm(x * .4, z * .4 + seed)) if off > .2 else off
            y = tall * h * wob * clear - (.12 * (1 - clear)) if h > 0 else -.45
            row.append(V((x + nx * w, y, z + nz * w)))
        rows.append(row)
    m.grid("Snow", rows)


def chimney(m, x, z, y0, y1):
    m.box("Stone", (x, (y0 + y1) / 2, z), (.72, y1 - y0, .72))
    m.box("Stone", (x, y1 + .06, z), (.9, .13, .9))
    for a in (-1, 1):
        m.box("Stone", (x + a * .3, y1 + .24, z), (.14, .26, .7))
    m.box("Stone", (x, y1 + .4, z), (.95, .08, .95))
    dome(m, x, y1 + .43, z, .5, .5, .2)


def dome(m, x, y, z, rx, rz, h, n=8):
    rows = []
    for j in range(n + 1):
        rows.append([V((x + (i / n * 2 - 1) * rx, y + h * (max(0, 1 - (i / n * 2 - 1) ** 4) * max(0, 1 - (j / n * 2 - 1) ** 4)) ** .5 * (1 + .4 * fbm(x + i * .4, z + j * .4)), z + (j / n * 2 - 1) * rz)) for i in range(n + 1)])
    m.grid("Snow", rows[::-1])


def steps(m, x, z, w, n, rise, run=.32):
    for k in range(n):
        m.box("Stone", (x, rise * (n - k) / 2 - .3, z + run * (k + .5)), (w + .16 * k, rise * (n - k) + .6, run + .02), tint=.85)
        dome(m, x + w * .3, rise * (n - k) - .01, z + run * (k + .5), w * .24, run * .48, .05, 5)
        dome(m, x - w * .33, rise * (n - k) - .01, z + run * (k + .5), w * .2, run * .48, .05, 5)


# ---------- the models ----------
def cabin(seed, name, mirror=1):
    """Brvnara: log house on a stone footing under a tall hipped shingle roof."""
    m = Model(name, seed)
    hx, hz, base = 3.9, 3.0, .75
    m.box("Stone", (0, base / 2 - .9, 0), (2 * hx + .3, base + 1.8, 2 * hz + .3))
    dx = -1.0 * mirror
    ops = [("front", dx - .5, dx + .5, base, base + 2.0), ("front", 1.35 * mirror - .42, 1.35 * mirror + .42, base + .95, base + 1.75),
           ("right", -.42, .42, base + .95, base + 1.75), ("left", -.95, -.11, base + .95, base + 1.75), ("back", .8, 1.64, base + 1., base + 1.75)]
    log_walls(m, hx, hz, base, base + 2.7, ops)
    door(m, "front", dx, 1.0, 1.95, hx, hz, base)
    window(m, "front", 1.35 * mirror, base + 1.35, .84, .8, hx, hz)
    window(m, "right", 0, base + 1.35, .84, .8, hx, hz)
    window(m, "left", .53, base + 1.35, .84, .8, hx, hz)
    window(m, "back", -1.22, base + 1.37, .84, .75, hx, hz, False)
    roof(m, hx + .85, hz + .85, base + 2.62, base + 7.3, 1.35, seed=seed, thick=.34)
    chimney(m, 1.0 * mirror, -.75, base + 5.2, base + 7.5)
    steps(m, dx, hz + .1, 1.5, 3, .25)
    for x in (-hx - .45, dx + 1.0 * mirror, hx + .45):  # posts that carry the eaves in front
        m.box("Boards", (x, base / 2 + 1.2, hz + .62), (.17, base + 2.9, .17), None, 1)
    m.box("Boards", (0, base + 2.5, hz + .62), (2 * hx + 1.2, .18, .18), None, 0)
    drift(m, hx + .1, hz + .1, [("front", dx - 1.0, dx + 1.0)], seed)
    m.solid((0, 2, 0), (2 * hx + .5, 5.6, 2 * hz + .5)); m.solid((dx, .1, hz + .6), (1.7, .5, 1.0))
    return m


def stone_house(seed, name):
    """Two floors: stone below, plaster and timber above, with a wooden balcony over the door."""
    m = Model(name, seed)
    hx, hz, g = 4.1, 3.3, 2.55
    # stone floor, built around the openings of the front
    t = .5
    for c, s in (((0, g / 2 - .8, -hz + t / 2), (2 * hx, g + 1.6, t)), ((-hx + t / 2, g / 2 - .8, 0), (t, g + 1.6, 2 * hz - .02)), ((hx - t / 2, g / 2 - .8, 0), (t, g + 1.6, 2 * hz - .02))):
        m.box("Stone", c, s)
    z = hz - t / 2
    for a, b, lo, hi in ((-hx, -.1, -1.6, g), (-.1, 1.1, 2.1, g), (-.1, 1.1, -1.6, .12), (1.1, 2.1, -1.6, g), (2.1, 2.9, -1.6, 1.1), (2.1, 2.9, 1.75, g), (2.9, hx, -1.6, g)):
        m.box("Stone", ((a + b) / 2, (lo + hi) / 2, z), (b - a, hi - lo, t - .001 * (hi - lo)))
    door(m, "front", .5, 1.2, 1.98, hx, hz - .18, .12)
    window(m, "front", 2.5, 1.42, .8, .66, hx, hz - .12, False)
    # upper floor
    u, H, ux, uz = g + .22, 2.45, hx + .28, hz + .28
    for k in range(12):
        m.box("Boards", (-ux + 2 * ux * (k + .5) / 12, g + .11, 0), (.18, .2, 2 * uz + .3), None, 2, .7)
    m.box("Plaster", (0, u + H / 2, 0), (2 * ux - .1, H, 2 * uz - .1), tint=1.05)
    for side in ("front", "back", "left", "right"):
        R, P = side_frame(side, ux - .05, uz - .05)
        half = (ux if side in ("front", "back") else uz) - .06
        for y in (u + .09, u + H - .09):
            m.box("Boards", P(0, y, .02), (2 * half + .1, .19, .1), R, 0)
        n = 5 if half > 4 else 4
        for k in range(n + 1):
            m.box("Boards", P(-half + 2 * half * k / n, u + H / 2, .02), (.17, H, .1), R, 1)
        w = 2 * half / n
        for k in (0, n - 1):
            s = 1 if k == 0 else -1
            m.box("Boards", P(-half + w * (k + .5), u + H / 2, .015), (.13, math.hypot(w, H) - .25, .08), R @ Matrix.Rotation(-s * math.atan2(w - .1, H - .3), 3, "Z"), 1)
    for x in (-1.72, 1.72):
        window(m, "front", x, u + 1.3, .72, .95, ux, uz - .1, True)
    window(m, "left", 0, u + 1.3, .72, .95, ux - .1, uz); window(m, "right", 0, u + 1.3, .72, .95, ux - .1, uz)
    window(m, "back", 0, u + 1.3, .72, .95, ux, uz - .1)
    door(m, "front", 0, .85, 1.9, ux, uz - .06, u + .03)
    # balcony on posts
    d = 1.35
    for k in range(9):
        m.box("Boards", (0, u - .02, uz + d * (k + .5) / 9), (3.3 * 2, .05, d / 9 - .012), None, 0)
    for x in (-3.2, -1.1, 1.5, 3.2):
        m.box("Boards", (x, (u + H) / 2 - .5, uz + d - .1), (.16, u + H + 1.0, .16), None, 1)
    for y in (u + .12, u + .95):
        m.box("Boards", (0, y, uz + d - .1), (6.5, .09, .1), None, 0)
        for s in (-1, 1): m.box("Boards", (s * 3.2, y, uz + d / 2), (.1, .09, d), None, 2)
    for k in range(27):
        m.box("Boards", (-3.05 + 6.1 * k / 26, u + .53, uz + d - .1), (.09, .78, .035), None, 1)
    dome(m, 0, u + .99, uz + d - .1, 3.2, .07, .07, 14)
    dome(m, 1.9, u, uz + d - .42, 1.2, .35, .12); dome(m, -1.9, u, uz + d - .42, 1.2, .35, .14)
    roof(m, ux + .75, uz + 1.35, u + H - .02, u + H + 2.9, 1.5, seed=seed, thick=.4, bare=-.05)
    chimney(m, -1.6, -.9, u + H + 1.2, u + H + 3.3)
    drift(m, hx, hz, [("front", -.5, 1.5)], seed)
    m.box("Stone", (.5, -.4, hz + .3), (1.7, 1.02, .7))
    m.solid((0, 2.5, 0), (2 * hx + .1, 6.5, 2 * hz + .1)); m.solid((.5, -.15, hz + .3), (1.7, .5, .7))
    for x in (-3.2, -1.1, 1.5, 3.2): m.solid((x, 1.2, uz + d - .1), (.2, 3.4, .2))
    return m


def barn(seed):
    m = Model("barn", seed)
    hx, hz, b, H = 3.4, 2.5, .55, 2.5
    for x in (-hx + .2, 0, hx - .2):
        for z in (-hz + .2, hz - .2):
            m.box("Stone", (x, b / 2 - .7, z), (.62, b + 1.4, .62))
    m.box("Stone", (0, b / 2 - .8, 0), (2 * hx - .5, b + 1.4, 2 * hz - .5), tint=.35)
    m.box("Boards", (0, b + .12, 0), (2 * hx + .1, .24, 2 * hz + .1), None, 0, .8)
    for side in ("front", "back", "left", "right"):
        R, P = side_frame(side, hx, hz)
        half = hx if side in ("front", "back") else hz
        n = round(2 * half / .21)
        for k in range(n):
            x = -half + 2 * half * (k + .5) / n
            if side == "front" and abs(x) < .95: continue
            m.box("Boards", P(x, b + H / 2 + .2, m.rng.uniform(-.012, .012)), (2 * half / n - .014, H, .05), R @ Matrix.Rotation(m.rng.uniform(-.006, .006), 3, "Z"), 1)
        for x in (-half + .06, half - .06):
            m.box("Boards", P(x, b + H / 2 + .2, .03), (.2, H, .16), R, 1)
        m.box("Boards", P(0, b + H + .1, .02), (2 * half + .1, .2, .16), R, 0)
    m.box("Boards", (0, b + H / 2 + .1, 0), (2 * hx - .12, H, 2 * hz - .12), tint=.12)
    door(m, "front", 0, 1.75, 2.1, hx, hz, b + .22)
    y = b + H + .16
    top = y + 3.1
    for s in (-1, 1):  # board gables
        n = 22
        for k in range(n):
            z = -hz - .1 + (2 * hz + .2) * (k + .5) / n
            h = (top - y) * (1 - abs(z) / (hz + .7)) - .05
            m.box("Boards", (s * hx, y + h / 2 - .1, z), (.05, h, (2 * hz + .2) / n - .012), None, 1)
    roof(m, hx + .5, hz + .7, y - .08, top, hx, gable=True, seed=seed, thick=.36)
    for k in range(3):
        m.box("Boards", (0, b * (2 - k) / 3 + .02, hz + .3 + k * .33), (1.5, .07, .3), None, 0)
    drift(m, hx, hz, [("front", -1, 1)], seed, .5)
    m.solid((0, 1.9, 0), (2 * hx + .1, 4.6, 2 * hz + .1)); m.solid((0, .1, hz + .5), (1.5, .4, .9))
    return m


def cross(m, x, y, z, h):
    m.box("Iron", (x, y + h / 2, z), (.07, h, .05), None, 1, .5)
    m.box("Iron", (x, y + h * .68, z), (h * .55, .07, .05), None, 0, .5)


def church(seed):
    """Wooden village church: log walls on a stone footing, a steep shingle roof and a small turret."""
    m = Model("church", seed)
    # Modelled along x with the door at +x, then turned to face +z.
    hx, hz, b, H = 6.6, 3.5, .8, 3.3
    m.box("Stone", (0, b / 2 - .8, 0), (2 * hx + .4, b + 1.6, 2 * hz + .4))
    ops = [("right", -.7, .7, b, b + 2.45)]
    for s in ("front", "back"):
        for x in (-3.3, 0, 3.3): ops.append((s, x - .32, x + .32, b + 1.25, b + 2.35))
    log_walls(m, hx, hz, b, b + H, ops, .29, .27)
    door(m, "right", 0, 1.4, 2.4, hx, hz, b)
    for s in ("front", "back"):
        for x in (-3.3, 0, 3.3): window(m, s, x, b + 1.8, .64, 1.1, hx, hz, False)
    y, top = b + H - .06, b + H + 6.0
    # The roof is hipped behind the altar and closed by a board gable above the door.
    roof(m, hx + .95, hz + .95, y, top, hx - 1.5, seed=seed, thick=.34, bare=.04)
    # porch
    for z in (-2.3, 2.3):
        m.box("Boards", (hx + 2.5, b + 1.0, z), (.22, 2.9, .22), None, 1)
        m.box("Boards", (hx + 1.4, b + 2.45, z), (2.6, .2, .2), None, 0)
        m.box("Boards", (hx + 1.6, b + .75, z), (1.9, .1, .1), None, 0)
        for k in range(8): m.box("Boards", (hx + .75 + k * .24, b + .35, z), (.1, .8, .04), None, 1)
    m.box("Boards", (hx + 2.5, b + 2.5, 0), (.2, .2, 5.0), None, 2)
    m.box("Stone", (hx + 1.5, b / 2 - .85, 0), (2.7, b + 1.5, 5.2))
    sub = Model("porch_roof", seed + 1)
    roof(sub, 1.75, 2.95, b + 2.55, b + 4.3, 1.75, gable=True, seed=seed + 2, thick=.3, step=.26)
    for k in range(14):
        z = -2.6 + 5.2 * (k + .5) / 14
        h = 1.75 * (1 - abs(z) / 2.95) - .04
        sub.box("Boards", (1.62, b + 2.5 + h / 2, z), (.05, h, 5.2 / 14 - .012), None, 1)
    sub.v = [(p[0] + hx + 1.45, p[1], p[2]) for p in sub.v]
    k = len(m.v)
    m.v += sub.v; m.f += [tuple(i + k for i in f) for f in sub.f]
    m.uv += sub.uv; m.mat += sub.mat; m.col += sub.col; m.smooth += sub.smooth
    for k in range(3):
        m.box("Stone", (hx + 2.95 + k * .34, b * (3 - k) / 4 - .4, 0), (.36, b * (3 - k) / 2 + .8 - k * .0, 2.6 + k * .3), tint=.9)
    # turret
    tx = hx - 2.6
    m.box("Boards", (tx, top + .3, 0), (1.5, 2.4, 1.5), None, 1, .75)
    for a in (-1, 1):
        for c in (-1, 1): m.box("Boards", (tx + a * .72, top + .5, c * .72), (.16, 2.6, .16), None, 1)
        for q in range(4):
            m.box("Boards", (tx, top + .75 + q * .2, a * .77), (1.0, .05, .14), Matrix.Rotation(a * .6, 3, "X"), 0, .5)
            m.box("Boards", (tx + a * .77, top + .75 + q * .2, 0), (.14, .05, 1.0), Matrix.Rotation(-a * .6, 3, "Z"), 2, .5)
    sub = Model("cap", seed + 3)
    roof(sub, 1.15, 1.15, top + 1.7, top + 4.3, .03, seed=seed + 5, thick=.2, step=.16, course=.3)
    sub.v = [(p[0] + tx, p[1], p[2]) for p in sub.v]
    k = len(m.v)
    m.v += sub.v; m.f += [tuple(i + k for i in f) for f in sub.f]
    m.uv += sub.uv; m.mat += sub.mat; m.col += sub.col; m.smooth += sub.smooth
    cross(m, tx, top + 4.2, 0, 1.5)
    cross(m, -hx + 1.5, top + .05, 0, .8)
    drift(m, hx + .15, hz + .15, [("right", -2.8, 2.8)], seed, .6)
    R = Matrix.Rotation(math.radians(-90), 3, "Y")
    m.v = [tuple(R @ V(p)) for p in m.v]
    m.solid((0, 3, 0), (2 * hz + .4, 7.5, 2 * hx + .4)); m.solid((0, 0, hx + 1.5), (5.2, 1.6, 2.7))
    for k in range(3): m.solid((0, b * (3 - k) / 4 - .4, hx + 2.95 + k * .34), (2.6 + k * .3, b * (3 - k) / 2 + .8, .36))
    return m


def belltower(seed):
    m = Model("belltower", seed)
    for a in (-1, 1):
        for c in (-1, 1):
            m.log((a * 1.5, -.8, c * 1.5), (a * .95, 5.6, c * .95), .3, .3)
            m.box("Stone", (a * 1.5, -.1, c * 1.5), (.7, .9, .7))
    for y, w in ((.7, 1.42), (2.9, 1.22), (5.3, .98)):
        for s in (-1, 1):
            m.box("Boards", (0, y, s * w), (2 * w + .5, .2, .18), None, 0); m.box("Boards", (s * w, y + .02, 0), (.18, .2, 2 * w + .5), None, 2)
    for s in (-1, 1):
        for q in (-1, 1):
            m.box("Boards", (0, 1.8, s * 1.34), (.13, 3.1, .1), Matrix.Rotation(q * .85, 3, "Z"), 1); m.box("Boards", (s * 1.34, 1.8, 0), (.1, 3.1, .13), Matrix.Rotation(q * .85, 3, "X"), 1)
    m.box("Boards", (0, 3.0, 0), (2.4, .08, 2.4), None, 0)
    # bell
    prof = [(.02, .62), (.14, .6), (.2, .5), (.23, .3), (.28, .14), (.38, .0), (.34, -.02), (.3, .05)]
    rows = [[V((r * math.cos(t * math.pi / 8), 4.2 + y, r * math.sin(t * math.pi / 8))) for t in range(17)] for r, y in prof]
    m.grid("Iron", rows, .75)
    m.box("Boards", (0, 4.95, 0), (2.1, .2, .2), None, 0)
    roof(m, 1.75, 1.75, 5.4, 8.3, .03, seed=seed, thick=.26, step=.2, course=.3)
    cross(m, 0, 8.2, 0, 1.0)
    m.solid((0, 2, 0), (3.3, 5, 3.3))
    return m


def fence(seed):
    """Two metres of split-rail fence, meant to repeat."""
    m = Model("fence", seed)
    m.log((0, -.6, 0), (.03, 1.2, .02), .13, .13)
    for y in (.38, .7, 1.0):
        m.log((-1.08, y + m.rng.uniform(-.05, .05), .1), (1.08, y + m.rng.uniform(-.05, .05), .08 + m.rng.uniform(-.03, .03)), .09, .07, True)
    dome(m, 0, 1.17, .02, .1, .1, .08, 5)
    rows = [[V((-1.05 + 2.1 * k / 14, 1.03 + (.07 * (1 + .7 * fbm(k * .5, 2)) if 0 < j < 3 and 0 < k < 14 else -.02), .045 + j * .03)) for k in range(15)] for j in range(4)]
    m.grid("Snow", rows[::-1])
    m.solid((0, .5, .05), (2.05, 1.3, .14))
    return m


def woodpile(seed):
    m = Model("woodpile", seed)
    y, r = .1, .1
    for row in range(9):
        for k in range(17 - row % 2):
            rad = r * m.rng.uniform(.8, 1.1)
            x = -1.6 + (k + (row % 2) * .5) * .2
            z = m.rng.uniform(-.04, .04)
            m.log((x, y + row * .168, -.42 + z), (x, y + row * .168, .42 + z), rad * 2, rad * 2, True)
    for s in (-1, 1): m.box("Boards", (s * 1.78, .75, 0), (.12, 1.9, .12), None, 1)
    rows = []
    for j in range(8):
        rows.append([V((-1.72 + 3.44 * i / 18, 1.52 + (.3 * (1 - (j / 3.5 - 1) ** 4) ** .5 * (1 - (i / 9 - 1) ** 6) ** .5 * (1 + .5 * fbm(i * .35, j * .4)) if 0 < j < 7 else -.03), -.5 + j / 7)) for i in range(19)])
    m.grid("Snow", rows[::-1])
    drift(m, 1.75, .45, [], seed, .28)
    m.solid((0, .8, 0), (3.6, 1.8, 1.0))
    return m


def haystack(seed):
    """Stog: hay packed around a pole."""
    m = Model("haystack", seed)
    prof = [(1.5, -.3), (1.72, .3), (1.85, .95), (1.7, 1.6), (1.3, 2.3), (.8, 2.95), (.32, 3.45), (.09, 3.65)]
    n = 22
    rows, snow = [], []
    for r, y in prof:
        rows.append([V((r * (1 + .1 * fbm(math.cos(a) * 1.7, math.sin(a) * 1.7, y)) * math.cos(a), y, r * (1 + .1 * fbm(math.cos(a) * 1.7, math.sin(a) * 1.7, y)) * math.sin(a))) for a in (-2 * math.pi * (k % n) / n for k in range(n + 1))])
    S = SIZE["Hay"]
    for j in range(len(rows) - 1):
        for k in range(n):
            p = [rows[j][k], rows[j][k + 1], rows[j + 1][k + 1], rows[j + 1][k]]
            m.face("Hay", p[::-1], [(k * .5, prof[j + 1][1]), (k * .5 + .5, prof[j + 1][1]), (k * .5 + .5, prof[j][1]), (k * .5, prof[j][1])], .85, True)
    for j, (r, y) in enumerate(prof[3:]):
        row = []
        for k in range(n + 1):
            a = -2 * math.pi * (k % n) / n
            low = .5 * fbm(math.cos(a) * 1.3, math.sin(a) * 1.3, seed)
            grow = -.06 if j == 0 else .16 * (1 + .5 * fbm(math.cos(a) * 2, y, math.sin(a) * 2))
            row.append(V(((r + grow) * math.cos(a), y + (low if j < 2 else low * .3) + (.1 if j else 0), (r + grow) * math.sin(a))))
        snow.append(row)
    m.grid("Snow", snow[::-1])
    m.log((0, 3.3, 0), (.05, 4.4, .02), .09, .09, True)
    drift(m, 1.25, 1.25, [], seed, .4)
    m.solid((0, 1.5, 0), (2.9, 3.6, 2.9))
    return m


def well(seed):
    m = Model("well", seed)
    n = 12
    for k in range(n):
        a = 2 * math.pi * k / n
        R = Matrix.Rotation(-a, 3, "Y")
        m.box("Stone", R @ V((.82, .2, 0)), (.3, 1.4, .5), R)
        c = R @ V((.82, .9, 0)); dome(m, c.x, .885, c.z, .2, .2, .09, 5)
    for s in (-1, 1):
        m.box("Boards", (s * 1.05, 1.1, 0), (.17, 2.7, .17), None, 1)
    m.log((-1.15, 1.75, 0), (1.15, 1.75, 0), .17, .17, True)
    m.box("Iron", (0, 1.4, 0), (.02, .6, .02), None, 1, .5)
    roof(m, 1.5, 1.05, 2.35, 3.2, 1.5, gable=True, seed=seed, thick=.24, step=.18, course=.28)
    drift(m, .75, .75, [], seed, .3)
    m.solid((0, .6, 0), (2.1, 1.6, 1.9))
    return m


bpy.ops.wm.read_factory_settings(use_empty=True)
models = [cabin(3, "cabin_a"), cabin(8, "cabin_b", -1), stone_house(5, "stone"), barn(4), church(6), belltower(2), fence(1), woodpile(1), haystack(1), well(1)]
objects = [m.object() for m in models]
os.makedirs(OUT[0], exist_ok=True)
json.dump({m.name: [[round(v, 3) for v in b] for b in m.boxes] for m in models}, open(OUT[0] + "/collision.json", "w"))
for o in objects:
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{OUT[0]}/{o.name}.glb", use_selection=True, export_yup=True, export_vertex_color="ACTIVE", export_tangents=False, export_apply=False)
    print("MODEL", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris", [round(d, 1) for d in o.dimensions])
