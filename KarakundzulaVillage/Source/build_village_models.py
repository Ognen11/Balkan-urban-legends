"""Models the village: houses, barn, church, bell tower, fence, lantern, woodpile and well.

blender -b --factory-startup --python build_village_models.py -- <output folder> [preview.png]
Everything is written in Godot space: x right, y up, the front looks along +z, metres.
Each model becomes one .glb with named materials; the Godot side gives those names their textures.
Boxes for collision go to collision.json.
"""
import json, math, os, random, sys
import bpy
from mathutils import Matrix, Vector, noise

OUT = sys.argv[sys.argv.index("--") + 1:]
SIZE = {"Logs": 1.25, "Boards": 2.0, "Stone": 2.4, "Plaster": 2.2, "Shingles": 3.0, "Snow": 2.0, "Hay": 2.5, "Glass": 1.0, "Iron": 1.0, "Cloth": .8, "Linen": .7, "Bread": .5, "Embers": 1.0, "Limewash": 2.2, "Toy": .5, "Scarf": .45, "Brass": .5, "Blue": 2.0, "Green": 2.0, "Red": 2.0}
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


def window(m, side, x, y, w, h, hx, hz, shutters=True, open_=True, paint="Boards"):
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
                m.box(paint, hinge + R @ swing @ V((sx * w / 6 * (k + .5), 0, 0)), (w / 6 - .008, h + .08, .035), R @ swing, 1)
            for q in (-.32, .32):
                m.box(paint, hinge + R @ swing @ V((sx * w / 4, h * q, .03)), (w / 2 - .04, .08, .03), R @ swing, 0)


def door(m, side, x, w, h, hx, hz, y0, leaf=True):
    R, P = side_frame(side, hx, hz)
    if not leaf:
        door_frame(m, R, P, x, w, h, y0)
        return
    n = max(4, round(w / .2))
    for k in range(n):
        m.box("Boards", P(x - w / 2 + w * (k + .5) / n, y0 + h / 2, -.02 + m.rng.uniform(-.006, .006)), (w / n - .008, h, .06), R, 1)
    for q in (.2, .52, .84):
        m.box("Boards", P(x, y0 + h * q, .035), (w - .08, .12, .05), R, 0)
    m.box("Boards", P(x, y0 + h * .36, .03), (.1, h * .52, .04), R @ Matrix.Rotation(math.radians(38), 3, "Z"), 1)
    door_frame(m, R, P, x, w, h, y0)
    m.box("Iron", P(x + w * .36, y0 + h * .48, .05), (.03, .2, .05), R, 1, .5)
    m.box("Iron", P(x + w * .30, y0 + h * .48, .09), (.14, .025, .025), R, 0, .5)


def door_frame(m, R, P, x, w, h, y0):
    for sx in (-1, 1):
        m.box("Boards", P(x + sx * (w / 2 + .08), y0 + h / 2, .05), (.17, h + .1, .32), R, 1)
    m.box("Boards", P(x, y0 + h + .1, .06), (w + .55, .22, .34), R, 0)


def roof(m, ex, ez, y, top, ridge, gable=False, thick=.3, seed=0, bare=.0, course=.36, step=.24, cover="Shingles"):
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
                m.face(cover, (A, B, C, D), [(x0[0], y0_), (x0[1], y0_), (x0[2], y1_), (x0[3], y1_)], tint)
                m.face(cover, (A - lift[j] * 1.1, B - lift[j + 1] * 1.1, B, A), [(x0[0], y0_), (x0[1], y0_), (x0[1], y0_ + .06), (x0[0], y0_ + .06)], tint * .5)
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


def drift(m, hx, hz, gaps, seed=0, tall=.42, front=None, raised=False):
    """Snow banked against the walls. gaps: (side, from, to) stay clear, such as doors. front: how far out the front is,
    if not hz. raised: the house stands on stones, so the bank slopes down underneath it too."""
    front = hz if front is None else front
    rows = []
    ring = []
    n = 26
    for side, (ax, az), (bx, bz) in (("front", (-hx, front), (hx, front)), ("right", (hx, front), (hx, -hz)), ("back", (hx, -hz), (-hx, -hz)), ("left", (-hx, -hz), (-hx, front))):
        for k in range(n):
            t = k / n
            along = (t - .5) * 2 * (hx if side in ("front", "back") else hz)
            clear = 1.0
            for s, a, b in gaps:
                if s == side:
                    clear = min(clear, max(0, min(1, max(a - along, along - b) / 1.1)))
                    clear *= clear * (3 - 2 * clear)
            nx, nz = {"front": (0, 1), "right": (1, 0), "back": (0, -1), "left": (-1, 0)}[side]
            if k == 0:
                px, pz = {"front": (-1, 0), "right": (0, 1), "back": (1, 0), "left": (0, -1)}[side]
                nx, nz = (nx + px), (nz + pz)
            ring.append((ax + (bx - ax) * t, az + (bz - az) * t, nx, nz, clear))
    ring.append(ring[0])
    for off, h in (((-.7, -.9),) if raised else ()) + ((-.1, 1), (.12, .93), (.45, .62), (.9, .28), (1.5, .02), (2.3, -.9)):
        row = []
        for x, z, nx, nz, clear in ring:
            wob = .75 + .8 * fbm(x * .5 + seed, z * .5 + 3)
            w = off * (.8 + .5 * fbm(x * .4, z * .4 + seed)) if off > .2 else off
            y = tall * h * wob * clear - (.12 * (1 - clear)) if h > 0 else -.6
            row.append(V((x + nx * w, y, z + nz * w)))
        rows.append(row)
    m.grid("Snow", rows[::-1], scale=0)  # no texture places: build_village.gd knows by that what to lay on the slope


def chimney(m, x, z, y0, y1, smoking=False):
    m.box("Stone", (x, (y0 + y1) / 2, z), (.72, y1 - y0, .72))
    m.box("Stone", (x, y1 + .06, z), (.9, .13, .9))
    for a in (-1, 1):
        m.box("Stone", (x + a * .3, y1 + .24, z), (.14, .26, .7))
    m.box("Stone", (x, y1 + .4, z), (.95, .08, .95))
    if not smoking:  # a fire keeps the snow off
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
def gable_boards(m, x, hz, ez, y, top):
    """Closes the triangle under a gable roof at x and -x."""
    n = round(2 * hz / .24)
    for s in (-1, 1):
        for k in range(n):
            z = -hz + 2 * hz * (k + .5) / n
            h = (top - y) * (1 - abs(z) / ez) - .05
            m.box("Boards", (s * x, y + h / 2 - .1, z), (.05, h, 2 * hz / n - .012), None, 1)


def clad(m, mat, hx, hz, y0, y1, openings):
    """A skin over the log walls: plaster, or upright boards. openings as in log_walls()."""
    for side in ("front", "back", "left", "right"):
        R, P = side_frame(side, hx, hz)
        half = (hx if side in ("front", "back") else hz) + .13
        cuts = sorted(((-b, -a) if side == "back" else (a, b)) + (lo, hi) for s, a, b, lo, hi in openings if s == side)  # x runs the other way on the back
        def fill(a, b, lo, hi):
            if mat != "Boards":
                block(m, P, a, b, lo, hi, .1, .17, 1.05, mat)
                return
            n = max(1, round((b - a) / .22))
            for k in range(n):
                block(m, P, a + (b - a) * k / n + .005, a + (b - a) * (k + 1) / n - .005, lo, hi, .1, .15 + m.rng.uniform(0, .02), m.rng.uniform(.8, 1.05), "Boards")
        at = -half
        for a, b, lo, hi in cuts:
            fill(at, a, y0, y1)
            if lo > y0 + .01: fill(a, b, y0, lo)
            if hi < y1 - .01: fill(a, b, hi, y1)
            at = b
        fill(at, half, y0, y1)
    for x in (-1, 1):  # hides the ends of the logs
        for z in (-1, 1):
            m.box("Boards", (x * (hx + .1), (y0 + y1) / 2, z * (hz + .1)), (.44, y1 - y0, .44), None, 1)


def shed(m, s, x, z0, z1, high, low, reach=2.2):
    """Lean-to against the side wall at s * x: posts, a snowy roof, firewood underneath."""
    n = 6
    P = lambda out, y, z: V((s * (x + out), y, z))
    for z in (z0 + .1, (z0 + z1) / 2, z1 - .1):
        m.box("Boards", P(reach - .1, low / 2 - .35, z), (.15, low + .7, .15), None, 1)
        a, b = P(0, high - .1, z), P(reach + .25, low - .22, z)
        m.log(a, b, .13, .11, True)
    m.box("Boards", P(reach - .1, low - .06, (z0 + z1) / 2), (.13, .13, z1 - z0), None, 2)
    for k in range(n):
        a, b = P((reach + .4) * k / n, 0, 0), P((reach + .4) * (k + 1) / n + .03, 0, 0)
        ya, yb = (high + (low - .2 - high) * q / n for q in (k, k + 1))
        pts = [V((a.x, ya, z1 + .2)), V((a.x, ya, z0 - .2)), V((b.x, yb + .04, z0 - .2)), V((b.x, yb + .04, z1 + .2))]
        uvs = [(z1, k * .45), (z0, k * .45), (z0, k * .45 + .45), (z1, k * .45 + .45)]
        flip = s > 0
        t = m.rng.uniform(.7, 1.0)
        m.face("Shingles", pts[::-1] if flip else pts, uvs[::-1] if flip else uvs, t)
        m.face("Boards", [p - V((0, .05, 0)) for p in (pts if flip else pts[::-1])], uvs if flip else uvs[::-1], .45)
    rows = []
    for j in range(8):
        o = (reach + .43) * j / 7
        rows.append([V((s * (x + o), high + .03 + (low - .2 - high) * j / 7 + (.2 * (1 + .6 * fbm(o * .7, z0 + q * .4)) if 0 < j < 7 and 0 < q < 9 else (.1 if j == 0 and 0 < q < 9 else -.02)), z0 - .22 + (z1 - z0 + .44) * q / 9)) for q in range(10)])
    m.grid("Snow", rows if s < 0 else rows[::-1])
    for r in range(6):  # firewood against the wall
        for k in range(int((z1 - z0 - .5) / .2)):
            rad = m.rng.uniform(.17, .215)
            m.log(P(.25, .1 + r * .17, z0 + .35 + k * .2 + (r % 2) * .1), P(1.05, .1 + r * .17, z0 + .35 + k * .2 + (r % 2) * .1), rad, rad, True)
    m.solid((s * (x + reach / 2), low / 2, (z0 + z1) / 2), (reach, low + .8, z1 - z0))


def cabin(seed, name, mirror=1, open_=False, skin=None, cover="Shingles", gable=False, top=7.3, paint="Boards", porch=False, side_shed=0):
    """Brvnara: log house on a stone footing. The look can change; the room inside is always the same."""
    m = Model(name, seed)
    hx, hz, base = 3.9, 3.0, .75
    m.box("Stone", (0, base / 2 - .9, 0), (2 * hx + .3, base + 1.8, 2 * hz + .3))
    dx = -1.0 * mirror
    w, h = (1.3, 2.12) if open_ else (1.0, 1.95)  # an open door has to let a player through, who is 1 m wide
    ops = [("front", dx - w / 2, dx + w / 2, base, base + h + .05), ("front", 1.35 * mirror - .42, 1.35 * mirror + .42, base + .95, base + 1.75),
           ("right", -.42, .42, base + .95, base + 1.75), ("left", .11, .95, base + .95, base + 1.75), ("back", .8, 1.64, base + 1., base + 1.75)]
    log_walls(m, hx, hz, base, base + 2.7, ops)
    out = 0
    if skin:
        clad(m, skin, hx, hz, base, base + 2.66, ops)
        out = .1
    door(m, "front", dx, w, h, hx, hz + out, base, not open_)
    window(m, "front", 1.35 * mirror, base + 1.35, .84, .8, hx, hz + out, paint=paint)
    window(m, "right", 0, base + 1.35, .84, .8, hx + out, hz, paint=paint)
    window(m, "left", .53, base + 1.35, .84, .8, hx + out, hz, side_shed >= 0, paint=paint)
    window(m, "back", -1.22, base + 1.37, .84, .75, hx, hz + out, False)
    deep = .85 + (.55 if porch else 0)  # the porch lies under deeper eaves
    y1 = base + 2.62
    if gable:
        roof(m, hx + .7, hz + deep, y1, base + top, hx, gable=True, seed=seed, thick=.34, cover=cover)
        gable_boards(m, hx + .02, hz + .12, hz + deep, y1, base + top)
    else:
        roof(m, hx + .85, hz + deep, y1, base + top, 1.35, seed=seed, thick=.34, cover=cover)
    chimney(m, .24 * mirror, -1.0, base + top - 2.6, base + top + 1.4, open_)  # right over the hearth
    steps(m, dx, hz + .1 + (1.15 if porch else 0), 1.5, 3, .25)
    post_z = hz + (1.12 if porch else .62)
    for x in (-hx - .45, dx + 1.0 * mirror, hx + .45):  # posts that carry the eaves in front
        m.box("Boards", (x, base / 2 + 1.2, post_z), (.17, base + 2.9, .17), None, 1)
    m.box("Boards", (0, base + 2.5, post_z), (2 * hx + 1.2, .18, .18), None, 0)
    if porch:  # a floor along the front with a railing, open at the steps
        boards(m, -hx - .5, hx + .5, hz + .12, hz + 1.25, base + .01, "x")
        m.box("Stone", (0, base / 2 - .75, hz + .68), (2 * hx + .9, base + 1.35, 1.05), tint=.8)
        for a, b in ((-hx - .45, dx - .85), (dx + .85, hx + .45)):
            m.box("Boards", ((a + b) / 2, base + .9, post_z), (b - a, .09, .1), None, 0)
            n = max(2, round((b - a) / .2))
            for k in range(n): m.box("Boards", (a + (b - a) * (k + .5) / n, base + .47, post_z), (.1, .8, .03), None, 1)
            m.solid(((a + b) / 2, base + .5, post_z), (b - a, 1.0, .12))
    if side_shed:
        shed(m, side_shed, hx + .15, -hz, .9 if not gable else 1.6, base + 2.3, 1.9)
    drift(m, hx + .1, hz + .1, [("front", dx - 1.0, dx + 1.0)] + ([("left" if side_shed < 0 else "right", -9, 9)] if side_shed else []), seed, front=hz + (1.2 if porch else .1))
    if open_:
        cabin_inside(m, hx, hz, base, dx, w, h, mirror, porch)
        return m
    m.solid((0, 2, 0), (2 * hx + .5, 5.6, 2 * hz + .5)); m.solid((dx, .1, hz + .6 + (1.1 if porch else 0)), (1.7, .5, 1.0))
    return m


def ruin(seed, name, mirror=1):
    """A house that burned down years ago: black walls, a chimney, and rafters that fell in."""
    m = Model(name, seed)
    hx, hz, base = 3.9, 3.0, .75
    m.box("Stone", (0, base / 2 - .9, 0), (2 * hx + .3, base + 1.8, 2 * hz + .3), tint=.7)
    dx, far = -mirror, 99
    start = len(m.col)
    log_walls(m, hx, hz, base, base + 2.7, [("front", dx - .6, dx + .6, base, far), ("front", -hx - 1, -1.9, base + 1.6, far), ("front", .4, hx + 1, base + 1.1, far), ("front", 2.4, hx + 1, base + .5, far),
        ("right", -hz - 1, hz + 1, base + 2.1, far), ("right", -.2, hz + 1, base + .8, far), ("back", 1.2, hx + 1, base + 1.9, far), ("back", -1.6, -.8, base + 1., base + 1.75), ("left", .1, .95, base + .95, far)])
    for a, b in (((-3.6, base + 2.6, -2.6), (1.9, base + .2, 1.2)), ((-2.2, base + 2.7, 2.9), (-1.2, base + 4.6, -.4)), ((-3.2, base + 2.7, 2.9), (-2.6, base + 4.9, -.2)), ((-3.5, base + 2.7, -2.9), (-2.7, base + 4.8, -.1)),
                 ((3.6, base + 2.0, -2.7), (.4, base + .3, 1.8)), ((-1.2, base + .15, 2.2), (3.2, base + .9, -.6)), ((-3.9, base + 4.7, -.2), (-.6, base + 4.4, -.3)), ((.4, base + 2.6, -2.9), (1.3, base + 3.9, -1.5))):
        m.log(a, b, .2, .19, True)
    m.col[start:] = [[c * .3 for c in q] for q in m.col[start:]]  # charred
    chimney(m, 1.0 * mirror, -.75, base, base + 5.2)
    m.box("Stone", (1.0 * mirror, base + .5, -.7), (1.5, 1.1, 1.3), tint=.6)
    rows = [[V((-hx + .15 + (2 * hx - .3) * i / 14, base + (.1 + .75 * max(0, fbm(i * .33 + seed, j * .4) + .45) if 0 < i < 14 and 0 < j < 10 else .0), -hz + .15 + (2 * hz - .3) * j / 10)) for i in range(15)] for j in range(11)]
    m.grid("Snow", rows[::-1])  # it snowed in
    steps(m, dx, hz + .1, 1.5, 3, .25)
    drift(m, hx + .1, hz + .1, [("front", dx - 1.0, dx + 1.0)], seed, .6)
    m.solid((0, 1.6, 0), (2 * hx + .4, 4.8, 2 * hz + .4)); m.solid((dx, .1, hz + .6), (1.7, .5, 1.0))
    return m


def tower(seed):
    """Kula: a stone tower house with a wooden room jutting out at the top."""
    m = Model("tower", seed)
    h, t, u = 2.8, .5, 5.3
    front = side_frame("front", h, h)[1]
    for side in ("back", "left", "right"):
        P = side_frame(side, h, h)[1]
        slit = [(0, .36, 3.4, 4.05)]
        arched(m, P, -h + (.0 if side == "back" else t), h - (0 if side == "back" else t), -1.6, u, slit, t)
        block(m, P, -.18, .18, 3.4, 4.25, -.4, -.36, .1, "Iron")
    arched(m, front, -h, h, -1.6, u, [(.5, 1.1, .12, 1.75)], t)
    n = 5
    for k in range(n): m.box("Boards", front(.5 - .55 + 1.1 * (k + .5) / n, 1.2, -.22), (1.1 / n - .008, 2.3, .06), None, 1)
    m.box("Iron", front(.5, .8, -.17), (1.0, .06, .02), tint=.6); m.box("Iron", front(.5, 1.6, -.17), (1.0, .06, .02), tint=.6)
    m.box("Stone", (.5, -.4, h + .3), (1.7, 1.02, .7))
    o, H = h + .55, 2.3
    for k in range(9):
        m.box("Boards", (-o + 2 * o * (k + .5) / 9, u + .1, 0), (.2, .22, 2 * o + .15), None, 2, .7)
    m.box("Boards", (0, u + .24, 0), (2 * o, .08, 2 * o), None, 0, .8)
    m.box("Boards", (0, u + .2 + H / 2, 0), (2 * o - .2, H, 2 * o - .2), tint=.15)
    for side in ("front", "back", "left", "right"):
        R, P = side_frame(side, o - .08, o - .08)
        n = 26
        for k in range(n):
            m.box("Boards", P(-o + .08 + (2 * o - .16) * (k + .5) / n, u + .2 + H / 2, m.rng.uniform(-.01, .01)), ((2 * o - .16) / n - .012, H, .05), R, 1)
        for x in (-o + .1, o - .1): m.box("Boards", P(x, u + .2 + H / 2, .03), (.2, H, .16), R, 1)
        for x in (-1.5, 1.5) if side in ("front", "back") else (0,): window(m, side, x, u + 1.45, .6, .75, o - .08, o - .08, True, paint="Green")
        for x in (-2.2, 0, 2.2):  # brackets
            m.log(P(x, u - .9, -.5), P(x, u + .02, .0), .15, .14)
    roof(m, o + .6, o + .6, u + H + .15, u + H + 3.3, .05, seed=seed, thick=.34)
    chimney(m, -1.2, -.9, u + H + 1.2, u + H + 3.0)
    drift(m, h, h, [("front", -.5, 1.5)], seed)
    m.solid((0, 3, 0), (2 * h + .1, 9, 2 * h + .1)); m.solid((.5, -.15, h + .3), (1.7, .5, .7))
    return m


def walls_solid(m, hx, hz, y0, y1, t, dx, w, h, ox, oz):
    """Collision for four walls with a gap for the door in front. ox, oz: outer half sizes."""
    y, H = (y0 + y1) / 2, y1 - y0
    for s in (-1, 1):
        m.solid((s * (ox - t / 2), y, 0), (t, H, 2 * oz))
    m.solid((0, y, -oz + t / 2), (2 * ox, H, t))
    for a, b in ((-ox, dx - w / 2), (dx + w / 2, ox)):
        m.solid(((a + b) / 2, y, oz - t / 2), (b - a, H, t))
    m.solid((dx, (y0 + h + y1) / 2, oz - t / 2), (w, y1 - y0 - h, t))
    m.solid((0, y1 + .1, 0), (2 * ox, .2, 2 * oz))


def boards(m, x0, x1, z0, z1, y, along="z", w=.24, tint=None, mat="Boards"):
    """A floor of planks, top at y."""
    span = (x1 - x0) if along == "z" else (z1 - z0)
    n = max(1, round(span / w))
    for k in range(n):
        q = (k + .5) / n
        lift = m.rng.uniform(-.004, .002)
        if along == "z":
            m.box(mat, (x0 + span * q, y - .03 + lift, (z0 + z1) / 2), (span / n - .006, .06, z1 - z0), None, 2, tint)
        else:
            m.box(mat, ((x0 + x1) / 2, y - .03 + lift, z0 + span * q), (x1 - x0, .06, span / n - .006), None, 0, tint)


def taper(m, mat, a, sa, b, sb, tint=1.0):
    """Four sloping sides from a rectangle at a up to one at b."""
    ring = lambda c, s: [V((c[0] + i * s[0] / 2, c[1], c[2] + j * s[1] / 2)) for i, j in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
    lo, hi = ring(a, sa), ring(b, sb)
    for k in range(4):
        i = (k + 1) % 4
        pts = [lo[k], lo[i], hi[i], hi[k]]
        L = (lo[i] - lo[k]).length; up = ((hi[k] + hi[i]) / 2 - (lo[k] + lo[i]) / 2).length
        m.face(mat, pts, [(0, 0), (L, 0), (L, up), (0, up)], [tint * .45, tint * .45, tint, tint])


def hearth(m, x, z, y, top, face):
    """Open fireplace with its back to -face. The fire burns at (x + face * .1, y + .3, z)."""
    R = Matrix.Rotation(math.radians(90 if face > 0 else -90), 3, "Y")  # local +z looks into the room
    P = lambda a, b, c: R @ V((a, b, c)) + V((x, y, z))
    B = lambda mat, c, s, t=None: m.box(mat, P(*c), s, R, None, t)
    B("Stone", (0, .13, .12), (1.75, .26, 1.05), .85)          # raised slab
    B("Stone", (0, .85, -.32), (1.5, 1.7, .16), .22)           # sooty back
    for s in (-1, 1):
        B("Stone", (s * .66, .75, 0), (.26, 1.5, .8), .9)
        for q in range(3):  # uneven stones along the edge
            B("Stone", (s * (.55 + m.rng.uniform(-.02, .02)), .42 + q * .36, .38), (.12, .3, .1), m.rng.uniform(.6, .95))
    m.log(P(-.85, 1.34, .34), P(.85, 1.34, .34), .22, .22)     # oak beam over the opening
    taper(m, "Limewash", P(0, 1.42, 0), (.84, 1.6), P(0, top - y, -.08), (.6, .85), .9)
    B("Boards", (0, 1.49, .43), (1.72, .05, .2))               # shelf on the beam
    B("Iron", (0, 1.05, .02), (.02, .75, .02), .5)             # chain for the kettle
    m.solid(P(0, (top - y) / 2, -.0), (.84, top - y, 1.6)); m.solid(P(0, .1, .45), (.45, .26, 1.75))


def stove(m, x, z, y):
    """Clay stove behind the hearth that keeps the bedroom warm."""
    rows, n = [], 40
    prof = [(1.0, 0), (1.0, .06), (.96, .1), (.95, .78), (1.02, .84), (1.02, .9), (.84, .95), (.78, 1.0), (.74, 1.45), (.79, 1.5), (.78, 1.56), (.6, 1.64), (.3, 1.7), (.001, 1.72)]
    for size, up in prof:
        row = []
        for k in range(n + 1):
            a = -2 * math.pi * k / n
            c, q = math.cos(a), math.sin(a)
            squash = (abs(c) ** 6 + abs(q) ** 6) ** (-1 / 6)  # a rounded block, smoothed by hand
            bump = 1 + .025 * fbm(c * 2 + up * 2, q * 2)
            row.append(V((x - .3 * (1 - size) + .3 * size * c * squash * bump, y + up, z + .75 * size * q * squash * bump)))
        rows.append(row)
    along = [0]  # measured along the surface, so the plaster is not stretched over the ledges
    for a, b in zip(prof, prof[1:]):
        along.append(along[-1] + math.hypot((b[0] - a[0]) * .55, b[1] - a[1]))
    for j in range(len(rows) - 1):
        for k in range(n):
            pts = [rows[j][k], rows[j][k + 1], rows[j + 1][k + 1], rows[j + 1][k]]
            m.face("Limewash", pts, [(k * .11, along[j]), (k * .11 + .11, along[j]), (k * .11 + .11, along[j + 1]), (k * .11, along[j + 1])], .9, True)
    for r in range(2):  # clay pots set in the wall of the stove
        for q in range(3):
            c = V((x + (.285, .155)[r], y + (.45, 1.22)[r], z + (q - 1) * (.42, .34)[r]))
            rows = [[c + V((dx, rr * math.sin(-t * math.pi / 14), rr * math.cos(t * math.pi / 14))) for t in range(29)] for dx, rr in ((0, .13), (.025, .125), (.02, .1), (-.05, .06), (-.07, .001))]
            m.grid("Bread", rows, .8)
    m.solid((x, y + .85, z), (.6, 1.7, 1.5))


def beams(m, xs, z0, z1, y, d=.2):
    for x in xs:
        m.log((x, y - d / 2, z0), (x, y - d / 2, z1), d, d)


def inner_frame(m, side, x, y, w, h, hx, hz, inside):
    """Boards around a window on the room side, inside metres in from the wall's middle."""
    R, P = side_frame(side, hx, hz)
    for s in (-1, 1):
        m.box("Boards", P(x + s * (w / 2 + .05), y, -inside / 2), (.13, h + .24, inside), R, 1)
    m.box("Boards", P(x, y + h / 2 + .06, -inside / 2), (w + .3, .13, inside), R, 0)
    m.box("Boards", P(x, y - h / 2 - .05, -inside / 2 - .04), (w + .36, .1, inside + .08), R, 0)


def cabin_inside(m, hx, hz, base, dx, w, h, mirror, porch=False):
    """Hearth room with the front door, and a bedroom behind the hearth."""
    ix, iz, top = hx - .1, hz - .1, base + 2.6
    boards(m, -ix, ix, -iz, iz, base + .015)
    m.box("Boards", (dx, base - .02, hz + .02), (w, .07, .34), None, 0)
    for side, x, y, tall in (("front", 1.35 * mirror, 1.35, .8), ("right", 0, 1.35, .8), ("left", .53, 1.35, .8), ("back", -1.22, 1.37, .75)):
        inner_frame(m, side, x, base + y, .84, tall, hx, hz, .16)
    beams(m, [-3.0, -1.5, 0, 1.5, 3.0], -iz, iz, top + .02)
    px = .7 * mirror                      # the wall between the rooms, with a gap to walk through
    gap0, gap1 = 1.25, 2.5
    for a, b, lo, hi in ((-iz, gap0, base, top), (gap1, iz, base, top), (gap0, gap1, base + 2.15, top)):
        n = max(1, round((b - a) / .23))
        for k in range(n):
            m.box("Boards", (px + m.rng.uniform(-.006, .006), (lo + hi) / 2, a + (b - a) * (k + .5) / n), (.07, hi - lo, (b - a) / n - .006), None, 1)
        m.solid((px, (lo + hi) / 2, (a + b) / 2), (.12, hi - lo, b - a))
    for z in (gap0, gap1):
        m.box("Boards", (px, base + 1.12, z), (.16, 2.24, .13), None, 1)
    m.box("Boards", (px, base + 2.2, (gap0 + gap1) / 2), (.16, .14, gap1 - gap0 + .2), None, 2)
    hearth(m, px - .46 * mirror, -1.0, base, top, -mirror)
    stove(m, px + .36 * mirror, -1.0, base) if mirror > 0 else mirrored(m, lambda s: stove(s, .36 - px, -1.0, base))
    ox, oz = hx + .25, hz + .25
    walls_solid(m, hx, hz, base, base + 2.75, .5, dx, w, h, ox, oz)
    m.solid((0, base / 2 - .9, 0), (2 * ox, base + 1.8, 2 * oz))
    for k in range(3):
        top_ = .25 * (3 - k)
        m.solid((dx, top_ / 2 - .3, hz + .1 + (1.15 if porch else 0) + .32 * (k + .5)), (1.7 + .16 * k, top_ + .6, .32))
    for x in (-hx - .45, dx + 1.0 * mirror, hx + .45):
        m.solid((x, base / 2 + 1.2, hz + (1.12 if porch else .62)), (.17, base + 2.9, .17))
    if porch:
        m.solid((0, base / 2 - .75, hz + .68), (2 * hx + .9, base + 1.5, 1.15))


def mirrored(m, build):
    """Adds what build() makes, flipped left to right."""
    sub = Model("sub", 1); sub.rng = m.rng
    build(sub)
    k = len(m.v)
    m.v += [(-p[0], p[1], p[2]) for p in sub.v]; m.f += [tuple(i + k for i in f)[::-1] for f in sub.f]
    m.uv += [u[::-1] for u in sub.uv]; m.mat += sub.mat; m.col += [c[::-1] for c in sub.col]; m.smooth += sub.smooth
    m.boxes += [[-b[0], *b[1:]] for b in sub.boxes]


def stone_house(seed, name, open_=False, upper="Plaster", gable=False, paint="Boards", balcony=True):
    """Two floors: stone below, plaster and timber above, with a wooden balcony over the door. upper and gable change the look."""
    m = Model(name, seed)
    hx, hz, g = 4.1, 3.3, 2.55
    # stone floor, built around the openings of the front
    t = .5
    for c, s in (((0, g / 2 - .8, -hz + t / 2), (2 * hx, g + 1.6, t)), ((-hx + t / 2, g / 2 - .8, 0), (t, g + 1.6, 2 * hz - .02)), ((hx - t / 2, g / 2 - .8, 0), (t, g + 1.6, 2 * hz - .02))):
        m.box("Stone", c, s)
    z = hz - t / 2
    w, h = (1.3, 2.12) if open_ else (1.2, 1.98)
    for a, b, lo, hi in ((-hx, .5 - w / 2, -1.6, g), (.5 - w / 2, .5 + w / 2, .12 + h, g), (.5 - w / 2, .5 + w / 2, -1.6, .12), (.5 + w / 2, 2.1, -1.6, g), (2.1, 2.9, -1.6, 1.1), (2.1, 2.9, 1.75, g), (2.9, hx, -1.6, g)):
        m.box("Stone", ((a + b) / 2, (lo + hi) / 2, z), (b - a, hi - lo, t - .001 * (hi - lo)))
    door(m, "front", .5, w, h, hx, hz - .18, .12, not open_)
    door_w, door_h = w, h
    window(m, "front", 2.5, 1.42, .8, .66, hx, hz - .12, False)
    # upper floor
    u, H, ux, uz = g + .22, 2.45, hx + .28, hz + .28
    for k in range(12):
        m.box("Boards", (-ux + 2 * ux * (k + .5) / 12, g + .11, 0), (.18, .2, 2 * uz + .3), None, 2, .7)
    m.box(upper, (0, u + H / 2, 0), (2 * ux - .1, H, 2 * uz - .1), tint=.15 if upper == "Boards" else 1.05)
    for side in ("front", "back", "left", "right"):
        R, P = side_frame(side, ux - .05, uz - .05)
        half = (ux if side in ("front", "back") else uz) - .06
        for y in (u + .09, u + H - .09):
            m.box("Boards", P(0, y, .02), (2 * half + .1, .19, .1), R, 0)
        if upper == "Boards":  # weatherboards instead of a timber frame
            for k in range(11):
                m.box("Boards", P(0, u + H * (k + .5) / 11, .0), (2 * half + .06, H / 11 + .02, .05), R @ Matrix.Rotation(math.radians(6), 3, "X"), 0)
            for x in (-half, half): m.box("Boards", P(x, u + H / 2, .03), (.2, H, .16), R, 1)
            continue
        if upper == "Stone":
            continue
        n = 5 if half > 4 else 4
        for k in range(n + 1):
            m.box("Boards", P(-half + 2 * half * k / n, u + H / 2, .02), (.17, H, .1), R, 1)
        w = 2 * half / n
        for k in (0, n - 1):
            s = 1 if k == 0 else -1
            m.box("Boards", P(-half + w * (k + .5), u + H / 2, .015), (.13, math.hypot(w, H) - .25, .08), R @ Matrix.Rotation(-s * math.atan2(w - .1, H - .3), 3, "Z"), 1)
    for x in (-1.72, 1.72):
        window(m, "front", x, u + 1.3, .72, .95, ux, uz - .1, True, paint=paint)
    window(m, "left", 0, u + 1.3, .72, .95, ux - .1, uz, paint=paint); window(m, "right", 0, u + 1.3, .72, .95, ux - .1, uz, paint=paint)
    window(m, "back", 0, u + 1.3, .72, .95, ux, uz - .1, paint=paint)
    d = 1.35
    if balcony:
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
    else:
        window(m, "front", 0, u + 1.3, .72, .95, ux, uz - .1, True, paint=paint)
    if gable:
        ey = uz + (1.35 if balcony else .6)
        roof(m, ux + .55, ey, u + H - .02, u + H + 2.9, ux, gable=True, seed=seed, thick=.4, bare=-.05)
        gable_boards(m, ux - .02, uz, ey, u + H, u + H + 2.9)
    else:
        roof(m, ux + .75, uz + 1.35, u + H - .02, u + H + 2.9, 1.5, seed=seed, thick=.4, bare=-.05)
    chimney(m, -3.18, -.5, u + H + .2, u + H + 4.1, open_)  # right over the hearth
    drift(m, hx, hz, [("front", -.5, 1.5)], seed)
    m.box("Stone", (.5, -.4, hz + .3), (1.7, 1.02, .7))
    if open_:
        stone_inside(m, hx, hz, g, t, door_w, door_h)
    else:
        m.solid((0, 2.5, 0), (2 * hx + .1, 6.5, 2 * hz + .1))
    m.solid((.5, -.15, hz + .3), (1.7, .5, .7))
    for x in (-3.2, -1.1, 1.5, 3.2) if balcony else (): m.solid((x, 1.2, uz + d - .1), (.2, 3.4, .2))
    return m


def stone_inside(m, hx, hz, g, t, w, h):
    """One big room with the hearth against the left wall. The ladder leads to a closed hatch."""
    ix, iz = hx - t, hz - t
    for a in range(9):  # stone flags
        for b in range(7):
            sx, sz = 2 * ix / 9, 2 * iz / 7
            m.box("Stone", (-ix + sx * (a + .5), .07 + m.rng.uniform(-.006, .004), -iz + sz * (b + .5)), (sx - .02, .1, sz - .02), tint=m.rng.uniform(.6, .95))
    m.box("Stone", (0, .0, 0), (2 * ix, .2, 2 * iz), tint=.3)
    m.box("Boards", (0, g + .205, 0), (2 * ix, .02, 2 * iz), None, 2, .7)
    m.log((-ix, g - .1, .3), (ix, g - .1, .3), .24, .24)  # the beam that carries the floor above
    inner_frame(m, "front", 2.5, 1.42, .8, .66, hx, hz - .12, .4)
    for q in (-1, 1):  # closes the gap between the walls and the ceiling
        m.log((-hx + .3, g + .02, q * (hz - .56)), (hx - .3, g + .02, q * (hz - .56)), .2, .18)
    hearth(m, -ix + .42, -.5, .12, g, 1)
    lx, foot, head = 2.9, V((2.9, .12, -1.35)), V((2.9, g + .05, -2.35))
    for s in (-.26, .26):
        m.log(foot + V((s, 0, 0)), head + V((s, 0, 0)), .09, .07, True)
    for k in range(7):
        c = foot.lerp(head, (k + .7) / 7.4)
        m.log(c + V((-.3, 0, 0)), c + V((.3, 0, 0)), .05, .05, True)
    m.box("Boards", (lx, g - .0, -2.3), (.95, .05, .85), None, 2, .8)
    m.box("Iron", (lx + .3, g - .04, -2.0), (.12, .03, .03), tint=.5)
    m.solid((lx, 1.3, -1.95), (.7, 2.4, 1.0))
    ox, oz = hx + .05, hz + .05
    walls_solid(m, hx, hz, .1, g + .1, t + .05, .5, w, h, ox, oz)
    m.solid((0, -.75, 0), (2 * ox, 1.7, 2 * oz)); m.solid((0, 4.2, 0), (2 * ox, 3.1, 2 * oz))


# ---------- things in the rooms ----------
def leaf(name, w, h):
    """A plank door that turns around x = 0. Both sides show."""
    m = Model(name, 7)
    n = 6
    for k in range(n):
        m.box("Boards", (w * (k + .5) / n, h / 2, m.rng.uniform(-.004, .004)), (w / n - .007, h - .02, .05), None, 1)
    for q in (.16, .52, .86):
        m.box("Boards", (w / 2, h * q, .045), (w - .1, .13, .045), None, 0)
        m.box("Iron", (w * .22, h * q, -.032), (w * .42, .05, .012), tint=.6)
    m.box("Boards", (w / 2, h * .34, .04), (.11, h * .46, .035), Matrix.Rotation(math.radians(-48), 3, "Z"), 1)
    for s in (-1, 1):
        m.box("Iron", (w - .12, 1.0, s * .05), (.04, .24, .03), tint=.7)
        m.box("Iron", (w - .12, 1.0, s * .085), (.03, .15, .03), tint=.8)
    return m


def table(name, L, W, H=.76):
    m = Model(name, 11)
    for k in range(4):
        m.box("Boards", (0, H - .03 + m.rng.uniform(-.003, .003), -W / 2 + W * (k + .5) / 4), (L + m.rng.uniform(-.03, .03), .055, W / 4 - .005), None, 0)
    for s in (-1, 1):
        for q in (-1, 1):
            m.log((s * (L / 2 - .2), 0, q * (W / 2 - .06)), (s * (L / 2 - .26), H - .06, q * (W / 2 - .16)), .1, .1)
        m.box("Boards", (s * (L / 2 - .23), H - .12, 0), (.09, .11, W - .16), None, 2)
        m.box("Boards", (s * (L / 2 - .22), .2, 0), (.07, .09, W - .16), None, 2)
    m.box("Boards", (0, .2, 0), (L - .44, .09, .07), None, 0)
    m.solid((0, H / 2, 0), (L, H, W))
    return m


def bench(name, L):
    m = Model(name, 5)
    m.log((-L / 2, .43, 0), (L / 2, .43, 0), .07, .32)
    for s in (-1, 1):
        for q in (-1, 1):
            m.log((s * (L / 2 - .1), 0, q * .16), (s * (L / 2 - .2), .41, q * .07), .06, .06, True)
    m.solid((0, .24, 0), (L, .48, .32))
    return m


def bed(name, L, W, messy):
    """Plank bed with a straw mattress, a linen sheet and a wool blanket. The head is at -z."""
    m = Model(name, 9)
    for s in (-1, 1):
        m.box("Boards", (s * W / 2, .36, 0), (.05, .26, L), None, 2)
        for z, h in ((-L / 2, 1.0), (L / 2, .66)):
            m.log((s * W / 2, 0, z), (s * W / 2, h, z), .1, .1)
    for z, h in ((-L / 2, .85), (L / 2, .55)):
        for k in range(3):
            m.box("Boards", (0, .3 + (h - .3) * (k + .5) / 3, z), (W, (h - .3) / 3 - .01, .04), None, 0)
    def top(x, z):
        return .5 + .05 * (1 - (2 * x / W) ** 4) + .03 * fbm(x * 3, z * 2.5)
    def sheet(mat, x0, x1, z0, z1, off, wrinkle, n=26, k=26, drop=0.0):
        rows = []
        for j in range(k + 1):
            z = z0 + (z1 - z0) * j / k
            row = []
            for i in range(n + 1):
                x = x0 + (x1 - x0) * i / n
                over = max(0, abs(x) - W / 2 + .02)
                xx = max(-W / 2 + .02, min(W / 2 - .02, x)) + math.copysign(min(over, .055), x)
                fold = wrinkle * (abs(fbm(x * 4.5 + z * 2, z * 3.2 + off * 90)) + .35 * abs(fbm(x * 11, z * 9)))
                row.append(V((xx, top(min(W / 2, max(-W / 2, x)), z) + off + fold - max(0, over - .04) * 1.0 - (.0 if 0 < j < k else .02), z)))
            rows.append(row)
        for a in range(k):
            for b in range(n):
                p = [rows[a][b], rows[a + 1][b], rows[a + 1][b + 1], rows[a][b + 1]]
                f = lambda i, j: (x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * j / k)
                m.face(mat, p, [f(b, a), f(b, a + 1), f(b + 1, a + 1), f(b + 1, a)], .95, True)
    sheet("Linen", -W / 2 + .02, W / 2 - .02, -L / 2 + .03, L / 2 - .03, 0, .02)
    if messy:  # thrown back, as if someone got up in a hurry
        sheet("Cloth", -W / 2 - .3, W * .25, -L * .02, L / 2 - .05, .035, .16)
    else:
        sheet("Cloth", -W / 2 - .22, W / 2 + .22, -L * .24, L / 2 - .05, .03, .05)
    rows = []
    for j in range(13):  # pillow
        row = []
        for i in range(17):
            u, v = i / 8 - 1, j / 6 - 1
            puff = (max(0, 1 - u ** 4) * max(0, 1 - v ** 4)) ** .5
            row.append(V((u * W * .36 * (1 - .06 * v * v), .54 + .13 * puff * (1 + .35 * fbm(u * 2, v * 2)), -L / 2 + .3 + v * .2 * (1 - .06 * u * u))))
        rows.append(row)
    m.grid("Linen", rows[::-1], 1.0, 1.0)
    m.solid((0, .3, 0), (W + .1, .6, L + .1))
    return m


def loaf(name):
    """Round Christmas bread with a cross cut into it."""
    m = Model(name, 3)
    n, rows = 24, []
    for r, y in ((0, .105), (.05, .104), (.09, .097), (.125, .078), (.145, .045), (.14, .012), (.12, 0)):
        rows.append([V((r * math.cos(a), y - (.016 if min(abs(math.sin(2 * a)), 1) < .18 and r < .12 else 0) + .008 * fbm(r * 20 * math.cos(a), r * 20 * math.sin(a)), r * math.sin(a))) for a in (2 * math.pi * k / n for k in range(n + 1))])
    m.grid("Bread", rows, .9)
    return m


def photo(name):
    """A family photo in a plank frame, hung on a wall behind it. The table hangs the picture in it."""
    m = Model(name, 4)
    W, H = .92, .66
    for s in (-1, 1):
        m.box("Boards", (s * (W / 2 - .035), 0, .02), (.07, H, .04), None, 1, .9)
        m.box("Boards", (0, s * (H / 2 - .035), .022), (W, .07, .044), None, 0, .9)
    m.box("Linen", (0, 0, .008), (W - .1, H - .1, .012), tint=.32)
    return m


def wall_shelf(name):
    m = Model(name, 5)
    m.box("Boards", (0, .015, .095), (.3, .028, .19), None, 0, .9)
    m.box("Boards", (0, -.05, .025), (.05, .1, .05), None, 1, .8)
    m.box("Boards", (0, -.03, .09), (.04, .06, .1), None, 2, .75)
    return m


def lathe(m, mat, prof, at=(0, 0, 0), n=24, tint=1.0, R=None):
    """Turned shape: prof is a list of (radius, height), from the bottom up on the outside."""
    R, at = R or Matrix.Identity(3), V(at)
    along = [0.0]
    for (r0, y0), (r1, y1) in zip(prof, prof[1:]):
        along.append(along[-1] + math.hypot(r1 - r0, y1 - y0))
    big = max(r for r, _ in prof)
    for j in range(len(prof) - 1):
        for k in range(n):
            a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
            p = [at + R @ V((r * math.cos(t), y, r * math.sin(t))) for (r, y), t in ((prof[j], a), (prof[j + 1], a), (prof[j + 1], b), (prof[j], b))]
            m.face(mat, p, [(a * big, along[j]), (a * big, along[j + 1]), (b * big, along[j + 1]), (b * big, along[j])], tint, True)


def tube(m, mat, pts, radii, tint=1.0, n=10, flat=1.0):
    pts, rows = [V(p) for p in pts], []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = d.cross(V((0, 0, 1))).normalized()
        up = side.cross(d)
        rows.append([p + side * (radii[i] * math.cos(a)) + up * (radii[i] * flat * math.sin(a)) for a in (2 * math.pi * k / n for k in range(n + 1))])
    for i in range(len(rows) - 1):
        for k in range(n):
            m.face(mat, [rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k + 1]], [(k * .01, i * .02), (k * .01, i * .02 + .02), (k * .01 + .01, i * .02 + .02), (k * .01 + .01, i * .02)], tint, True)
    m.face(mat, rows[0], [(p.x, p.y) for p in rows[0]], tint)
    m.face(mat, rows[-1][::-1], [(p.x, p.y) for p in rows[-1]], tint)


def pipe(name):
    """A bent briar pipe lying on its side of the table, 17 cm long, a little larger than life so it is seen."""
    m = Model(name, 6)
    bowl = [(.001, -.026), (.012, -.025), (.0195, -.017), (.0225, -.002), (.0225, .014), (.0205, .029), (.0195, .031), (.0145, .031), (.013, .027), (.012, .005), (.001, .003)]
    lathe(m, "Toy", bowl, (-.06, .027, 0), 24, .34)
    path = [(-.047, .012, 0), (-.03, .017, 0), (-.01, .025, 0), (.008, .031, 0)]
    tube(m, "Toy", path, [.0125, .0105, .0092, .0088], .34)
    tube(m, "Brass", [(.006, .0303, 0), (.016, .0335, 0)], [.0098, .0096])
    tube(m, "Iron", [(.014, .033, 0), (.04, .0385, 0), (.066, .039, 0), (.09, .0355, 0), (.107, .031, 0)], [.0082, .007, .0058, .0056, .0075], .6, 10, .7)
    return m


def scarf(name):
    """A red woollen headscarf, folded, with its fringe hanging out."""
    m = Model(name, 9)
    layers = 5
    for q in range(layers):
        y, w, d = .004 + q * .0105, .125 - .006 * (q % 2) - .002 * q, .092 - .004 * ((q + 1) % 2) - .002 * q
        rows = []
        for r in range(15):
            u = r / 14 * 2 - 1
            row = []
            for c in range(19):
                v = c / 18 * 2 - 1
                edge = max(abs(u), abs(v)) ** 7
                h = y + .009 - .0085 * edge + .0028 * fbm(u * 2.2 + q * 5, v * 2.6) + .004 * fbm(v * 1.1 + q, u)
                row.append(V((v * w + .006 * fbm(u * 2, q * 3), max(h, .001), u * d + .006 * fbm(q * 3, v * 2))))
            rows.append(row)
        m.grid("Scarf", rows[::-1], .82 + .09 * (q % 3))
        rim = [rows[0], [p - V((0, .012, 0)) for p in rows[0]]]
        for a, b in ((rows[0], 1), (rows[-1], -1), ([r[0] for r in rows], -1), ([r[-1] for r in rows], 1)):
            low = [V((p.x, max(p.y - .011, 0), p.z)) for p in a]
            for i in range(len(a) - 1):
                pts = [a[i], a[i + 1], low[i + 1], low[i]]
                m.face("Scarf", pts if b > 0 else pts[::-1], [(p.x + p.z, p.y) for p in (pts if b > 0 else pts[::-1])], .7, True)
    for k in range(34):
        x = -.115 + k * .007
        q = m.rng.random()
        tube(m, "Scarf", [(x, .012, .086), (x + .003 * q, .009, .1), (x + .007 * (q - .5), .003, .118 + .008 * q)], [.0016, .0018, .0009], .95, 5)
    return m


def wooden_horse(name):
    """A toy horse cut from a plank, on a board with four wheels."""
    m = Model(name, 7)
    shape = [(-.074, .034), (-.05, .034), (-.047, .062), (-.036, .084), (-.01, .079), (.018, .083), (.024, .06), (.026, .034), (.049, .034), (.05, .066), (.056, .1), (.064, .122),
             (.076, .127), (.088, .118), (.1, .121), (.103, .134), (.09, .155), (.077, .17), (.071, .188), (.064, .173), (.05, .165), (.036, .145), (.026, .128), (.004, .12), (-.03, .122),
             (-.054, .127), (-.068, .121), (-.077, .1), (-.082, .07), (-.09, .064), (-.092, .084), (-.088, .108)]
    shape = shape[:-3] + [(-.08, .1)]
    n = len(shape)
    area = sum(shape[i][0] * shape[(i + 1) % n][1] - shape[(i + 1) % n][0] * shape[i][1] for i in range(n))
    shape = shape if area > 0 else shape[::-1]
    def inset(d):
        out = []
        for i in range(n):
            a, b, c = V((*shape[i - 1], 0)), V((*shape[i], 0)), V((*shape[(i + 1) % n], 0))
            e, f = (b - a).normalized(), (c - b).normalized()
            k = V((-e.y - f.y, e.x + f.x, 0)).normalized()
            out.append(b + k * d)
        return out
    rings = [[V((p.x, p.y, z)) for p in inset(d)] for d, z in ((.0055, .017), (.0017, .0148), (0, .0105), (0, -.0105), (.0017, -.0148), (.0055, -.017))]
    for r in range(5):
        for i in range(n):
            j = (i + 1) % n
            p = [rings[r][i], rings[r + 1][i], rings[r + 1][j], rings[r][j]]
            m.face("Toy", p, [(q.x + q.z, q.y) for q in p], .92 if r in (1, 2, 3) else .8, True)
    m.face("Toy", rings[0], [(p.y, p.x) for p in rings[0]], 1.0)
    m.face("Toy", rings[-1][::-1], [(p.y, p.x) for p in rings[-1][::-1]], 1.0)
    for z in (-.0178, .0178):  # painted by a parent: mane, saddle and eye
        s = 1 if z > 0 else -1
        for pts, mat in (([(-.026, .117), (.006, .115), (.01, .092), (-.03, .094)], "Scarf"), ([(.03, .131), (.062, .17), (.055, .143), (.04, .118)], "Iron"), ([(.077, .152), (.082, .152), (.082, .147), (.077, .147)], "Iron")):
            p = [V((x, y, z)) for x, y in pts]
            nrm = (p[1] - p[0]).cross(p[2] - p[0]).z
            m.face(mat, p if nrm * s > 0 else p[::-1], [(q.x, q.y) for q in p], .8)
    tube(m, "Toy", [(-.076, .112, 0), (-.092, .1, 0), (-.098, .075, 0), (-.094, .058, 0)], [.006, .008, .007, .003], .5, 8)
    m.box("Toy", (-.005, .028, 0), (.2, .013, .062), None, 0, .62)
    turn = Matrix.Rotation(math.radians(90), 3, "X")
    for x in (-.075, .065):
        for z in (-.037, .037):
            lathe(m, "Toy", [(.001, -.006), (.017, -.006), (.019, -.004), (.019, .004), (.017, .006), (.001, .006)], (x, .019, z), 18, .45, turn)
    return m


def hand_bell(name):
    m = Model(name, 8)
    lathe(m, "Brass", [(.034, .004), (.0415, 0), (.0425, .004), (.036, .016), (.029, .036), (.0265, .056), (.022, .069), (.011, .076), (.007, .079), (.0075, .084), (.001, .085)], (0, 0, 0), 32)
    lathe(m, "Brass", [(.0245, .056), (.027, .036), (.034, .004)][::1], (0, 0, 0), 32, .35)
    lathe(m, "Toy", [(.001, .082), (.0085, .083), (.0085, .09), (.0065, .095), (.011, .115), (.0115, .13), (.0075, .143), (.0095, .151), (.0065, .158), (.001, .16)], (0, 0, 0), 20, .4)
    tube(m, "Iron", [(0, .07, 0), (.002, .03, 0), (.004, .012, 0)], [.002, .002, .002], .8, 6)
    lathe(m, "Iron", [(.001, -.002), (.0065, .002), (.0065, .007), (.001, .012)], (.004, .004, 0), 12, .8)
    return m


def plate(name, food):
    m = Model(name, 2)
    n = 20
    ring = lambda r, y: [V((r * math.cos(a), y, r * math.sin(a))) for a in (2 * math.pi * k / n for k in range(n + 1))]
    m.grid("Boards", [ring(r, y) for r, y in ((.07, 0), (.12, .022), (.125, .026), (.115, .022), (.075, .008), (.001, .008))][::-1], 1.25)
    if food:  # beans
        for k in range(46):
            a, r = m.rng.random() * 6.3, .066 * m.rng.random() ** .5
            c = V((r * math.cos(a), .012 + .016 * (1 - (r / .07) ** 2) + m.rng.random() * .006, r * math.sin(a)))
            t = m.rng.random() * 3
            e = [c + V((.009 * math.cos(t + q * math.pi / 2) * (1 if q % 2 else .6), 0, .009 * math.sin(t + q * math.pi / 2) * (1 if q % 2 else .6))) for q in range(4)]
            for q in range(4):
                m.face("Bread", [c + V((0, .006, 0)), e[(q + 1) % 4], e[q]], [(0, 0), (.02, 0), (0, .02)], m.rng.uniform(.6, 1.1), True)
    return m


def fire(name):
    """Oak logs and leafless oak branches burning on a bed of embers. The branches stick out into the room."""
    m = Model(name, 13)
    rows = [[V((-.42 + .84 * i / 12, .05 * max(0, 1 - ((i - 6) / 6) ** 2) * (1 + fbm(i * .7, j * .8)), -.26 + .52 * j / 9)) for i in range(13)] for j in range(10)]
    m.grid("Embers", rows[::-1])
    for a, b, r in (((-.4, .07, -.12), (.38, .08, -.1), .14), ((-.36, .08, .1), (.4, .06, .13), .13), ((-.2, .2, -.02), (.33, .19, .04), .12)):
        k = len(m.col)
        m.log(a, b, r, r, True)
        m.col[k:] = [[c * .2 for c in cs] for cs in m.col[k:]]
    for q in range(5):  # badnjak branches: one end in the fire
        a = V((m.rng.uniform(-.25, .25), .16, 0)); b = V((a.x + m.rng.uniform(-.3, .3), .1 + m.rng.uniform(0, .1), m.rng.uniform(.5, .85)))
        m.log(a, b, .035, .035, True)
        for t in (.45, .65, .85):
            c = a.lerp(b, t)
            m.log(c, c + V((m.rng.uniform(-.2, .2), m.rng.uniform(.03, .16), m.rng.uniform(.05, .22))), .014, .014, True)
    return m


def straw(name, rx, rz, n):
    """Loose straw on the floor, as on Christmas Eve."""
    m = Model(name, 21)
    for k in range(n):
        a, r = m.rng.random() * 2 * math.pi, m.rng.random() ** .6
        c = V((rx * r * math.cos(a), .006 + .02 * m.rng.random() * (1.2 - r), rz * r * math.sin(a)))
        t, L = m.rng.random() * math.pi, m.rng.uniform(.12, .3)
        d = V((math.cos(t), m.rng.uniform(-.06, .06), math.sin(t))) * L / 2
        s = V((-math.sin(t), 0, math.cos(t))) * .0035
        pts = [c - d - s, c - d + s, c + d + s, c + d - s]
        pts = [V((p.x, max(.003, p.y), p.z)) for p in pts]
        u = m.rng.random()
        m.face("Hay", pts, [(u, 0), (u + .02, 0), (u + .02, L), (u, L)], m.rng.uniform(.7, 1.15))
    return m


def crib(seed):
    """Kos: a narrow crib of woven sticks on high stones, where the corn dries."""
    m = Model("crib", seed)
    hx, hz, b, H = 2.7, .75, .9, 2.0
    for x in (-hx + .2, 0, hx - .2):
        for z in (-hz + .1, hz - .1):
            m.box("Stone", (x, b / 2 - .6, z), (.4, b + 1.2, .4)); m.log((x, b, z), (x, b + H + .1, z), .15, .15)
    m.box("Boards", (0, b + .05, 0), (2 * hx + .2, .12, 2 * hz + .3), None, 0)
    m.box("Hay", (0, b + .95, 0), (2 * hx - .3, 1.7, 2 * hz - .3), tint=.55)
    for side in ("front", "back", "left", "right"):
        R, P = side_frame(side, hx, hz)
        half = hx if side in ("front", "back") else hz
        for k in range(15):
            y = b + .18 + k * .13
            m.log(P(-half - .08, y, .03 * (-1) ** k), P(half + .08, y + m.rng.uniform(-.03, .03), .03 * (-1) ** (k + 1)), .07, .05, True)
        for k in range(round(half / .35)):
            m.log(P(-half + .35 + k * .7, b, 0), P(-half + .35 + k * .7, b + H, 0), .07, .07, True)
    roof(m, hx + .5, hz + .6, b + H, b + H + 1.5, hx, gable=True, seed=seed, thick=.3, cover="Hay")
    gable_boards(m, hx, hz, hz + .6, b + H, b + H + 1.5)
    m.solid((0, 1.6, 0), (2 * hx + .3, 4.2, 2 * hz + .4))
    return m


def granary(seed):
    """Ambar: a small log store on stones, with a gallery in front."""
    m = Model("granary", seed)
    hx, hz, b, H = 2.3, 1.7, .7, 2.1
    for x in (-hx + .2, hx - .2):
        for z in (-hz + .2, hz + .9):
            m.box("Stone", (x, b / 2 - .7, z), (.6, b + 1.4, .6))
    boards(m, -hx - .1, hx + .1, -hz - .1, hz + 1.2, b + .08)
    m.box("Boards", (0, b - .04, .55), (2 * hx, .16, 2 * hz + 1.1), None, 0, .5)
    log_walls(m, hx, hz, b + .08, b + H, [("front", -.55, .55, b, b + 1.85)])
    door(m, "front", 0, 1.1, 1.75, hx, hz, b + .08)
    for x in (-hx, -.75, .75, hx): m.box("Boards", (x, b + H / 2 + .1, hz + 1.1), (.13, H, .13), None, 1)
    for s in (-1, 1):
        m.box("Boards", (s * (hx + .75) / 2, b + .85, hz + 1.1), (hx - .75, .08, .08), None, 0)
        for k in range(8): m.box("Boards", (s * (.85 + (hx - .85) * k / 8), b + .45, hz + 1.1), (.09, .75, .03), None, 1)
    y = b + H + .02
    roof(m, hx + .55, hz + 1.45, y, y + 2.7, .9, seed=seed, thick=.34)
    drift(m, hx, hz, [("front", -9, 9)], seed, .4, raised=True)
    m.solid((0, 1.5, .55), (2 * hx + .3, 4.4, 2 * hz + 1.3))
    return m


def barn(seed, name="barn", cover="Shingles"):
    m = Model(name, seed)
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
    roof(m, hx + .5, hz + .7, y - .08, top, hx, gable=True, seed=seed, thick=.36, cover=cover)
    for k in range(3):
        y = b * (2 - k) / 3 + .02
        m.box("Boards", (0, y, hz + .3 + k * .33), (1.5, .07, .3), None, 0)
        for s in (-1, 1):  # legs down into the snow
            m.box("Boards", (s * .66, (y - .7) / 2, hz + .3 + k * .33), (.08, y + .7, .24), None, 1)
    drift(m, hx, hz, [("front", -1, 1)], seed, .5, raised=True)
    m.solid((0, 1.9, 0), (2 * hx + .1, 4.6, 2 * hz + .1)); m.solid((0, .1, hz + .5), (1.5, .4, .9))
    return m


def cross(m, x, y, z, h):
    m.box("Iron", (x, y + h / 2, z), (.07, h, .05), None, 1, .5)
    m.box("Iron", (x, y + h * .68, z), (h * .55, .07, .05), None, 0, .5)


def block(m, P, u0, u1, y0, y1, d0, d1, tint=None, mat="Stone"):
    """Box in a wall: u along it, y up, d outwards. Straight in the model's axes, so the stones run on from box to box."""
    p, q = P(u0, y0, d0), P(u1, y1, d1)
    m.box(mat, (p + q) / 2, [abs(a - b) for a, b in zip(p, q)], None, None, tint)


def slab(m, mat, P, lower, upper, t, tint=1.0):
    """Upright piece of wall between two lines [(u, y)...] running the same way, t thick, with every side closed."""
    along = 0 if abs((P(1, 0, 0) - P(0, 0, 0)).x) > .5 else 2
    uv = lambda p: (p[along], p[1])
    def quad(pts, uvs=None):
        m.face(mat, pts, uvs or [uv(p) for p in pts], tint)
    for (a, b), (c, d) in zip(zip(lower, lower[1:]), zip(upper, upper[1:])):
        quad([P(*a, 0), P(*b, 0), P(*d, 0), P(*c, 0)])
        quad([P(*b, -t), P(*a, -t), P(*c, -t), P(*d, -t)])
        quad([P(*c, 0), P(*d, 0), P(*d, -t), P(*c, -t)], [(c[0], 0), (d[0], 0), (d[0], t), (c[0], t)])
        L = math.dist(a, b)
        quad([P(*a, -t), P(*b, -t), P(*b, 0), P(*a, 0)], [(a[0], t), (a[0] + L, t), (a[0] + L, 0), (a[0], 0)])
    for (a, c), flip in (((lower[0], upper[0]), False), ((lower[-1], upper[-1]), True)):
        pts = [P(*a, -t), P(*a, 0), P(*c, 0), P(*c, -t)]
        uvs = [(t, a[1]), (0, a[1]), (0, c[1]), (t, c[1])]
        quad(pts[::-1] if flip else pts, uvs[::-1] if flip else uvs)


def arched(m, P, u0, u1, lo, hi, holes, t):
    """Wall from u0 to u1 with round-headed openings (middle, width, sill, spring), edged with paler cut stone."""
    at = u0
    for c, w, sill, spring in holes:
        r, n = w / 2, 12
        block(m, P, at, c - r, lo, hi, -t, 0, 1.0)
        if sill > lo:
            block(m, P, c - r, c + r, lo, sill, -t, 0, 1.0)
        arc = [(c - r * math.cos(math.pi * k / n), spring + r * math.sin(math.pi * k / n)) for k in range(n + 1)]
        slab(m, "Stone", P, arc, [(u, hi) for u, _ in arc], t)
        # cut stones: two jambs and a ring, a little proud of the wall
        e = min(.24, .12 + w * .08)
        rows = max(3, round((spring - sill) / .38))
        for k in range(rows):
            for s in (-1, 1):
                wide = e * (1.35 if k % 2 else 1)
                y = sill + (spring - sill) * k / rows
                block(m, P, c + s * (r - .012), c + s * (r + wide), y + .006, y + (spring - sill) / rows - .006, -.2, .045, m.rng.uniform(1.12, 1.25))
        for k in range(9):
            a0, a1 = math.pi * k / 9 + .012, math.pi * (k + 1) / 9 - .012
            ring = lambda q, a: (c - q * math.cos(a), spring + q * math.sin(a))
            far = r + e * (1.25 if k == 4 else 1)
            sub = lambda u, y, d: P(u, y, d + .045)
            slab(m, "Stone", sub, [ring(r - .012, a0), ring(r - .012, a1)], [ring(far, a0), ring(far, a1)], .245, m.rng.uniform(1.12, 1.25))
        at = c + r
    block(m, P, at, u1, lo, hi, -t, 0, 1.0)


def arched_glass(m, P, c, w, sill, spring, d):
    r, n = w / 2, 10
    top = spring + r
    pts = [(c - r, sill), (c + r, sill)] + [(c + r * math.cos(math.pi * k / n), spring + r * math.sin(math.pi * k / n)) for k in range(n + 1)]
    m.face("Glass", [P(u, y, d) for u, y in pts], [((u - c) / w + .5, (top - y) / (top - sill)) for u, y in pts])
    block(m, P, c - .02, c + .02, sill, top, d, d + .05, .5, "Iron")
    for k in range(1, 5):
        y = sill + (spring - sill) * k / 4
        block(m, P, c - r, c + r, y - .014, y + .014, d, d + .04, .5, "Iron")
    block(m, P, c - r - .1, c + r + .1, sill - .09, sill, d - .1, .11, 1.2)


def seat(m, x, z, y, s):
    """One of the tall wooden seats along a church wall. s: which way the wall is."""
    P = lambda a, b, c: (x + a, y + b, z + s * c)
    m.box("Boards", P(0, .85, .2), (.62, 1.7, .05), None, 1); m.box("Boards", P(0, .5, 0), (.6, .05, .42), None, 0)
    m.box("Boards", P(0, .25, -.15), (.6, .5, .04), None, 0); m.box("Boards", P(0, 1.74, .16), (.72, .1, .16), None, 0)
    for a in (-1, 1):
        m.box("Boards", P(a * .33, .52, .0), (.05, 1.04, .46), None, 1); m.box("Boards", P(a * .33, 1.06, -.02), (.09, .05, .5), None, 2)


def candle_stand(m, x, z, y):
    """An iron tray of sand with thin candles. The flames are added in build_houses.gd."""
    lathe(m, "Iron", [(.001, 0), (.24, 0), (.22, .04), (.05, .07), (.025, .12), (.025, .8), (.06, .84), (.3, .88), (.3, .95), (.28, .95), (.28, .92), (.001, .92)], (x, y, z), 20, .7)
    for k in range(11):
        a, q = k * 2.4, .24 * math.sqrt((k + .5) / 11)
        h = m.rng.uniform(.1, .26)
        lathe(m, "Limewash", [(.011, .9), (.011, .9 + h), (.001, .905 + h)], (x + q * math.cos(a), y, z + q * math.sin(a)), 6, 1.15)


def church(seed):
    """Stone village church: a bell gable over the door, a round apse, and a porch with steps. You can go in."""
    m = Model("church", seed)
    # Modelled along x with the door at +x, then turned to face +z.
    hx, hz, t, b, top = 6.6, 3.6, .7, .72, 5.0
    ridge, eave = 8.3, hz + .4
    solid = lambda x0, x1, y0, y1, z0, z1: m.solid((-(z0 + z1) / 2, (y0 + y1) / 2, (x0 + x1) / 2), (z1 - z0, y1 - y0, x1 - x0))
    slope = lambda z: top + (ridge - top) * (1 - abs(z) / eave)

    # long walls
    sill, spring, w = b + 1.15, b + 2.35, .62
    for side in ("front", "back"):
        P = side_frame(side, hx, hz)[1]
        arched(m, P, -hx + t, hx - t, -1.6, top + .1, [(x, w, sill, spring) for x in (-3.4, 0, 3.4)], t)
        for x in (-3.4, 0, 3.4): arched_glass(m, P, x, w, sill, spring, -.34)
        block(m, P, -hx + t, hx - t, b - .16, b, 0, .07, 1.2)   # plinth line
        block(m, P, -hx + t, hx - t, top - .22, top - .04, 0, .1, 1.2)   # cornice
    # the wall with the door, its gable, and the bells above
    P = side_frame("right", hx, hz)[1]
    door_w, door_y = 1.7, b + 1.95
    arched(m, P, -hz, hz, -1.6, top, [(0, door_w, b, door_y)], t)
    B, foot, bell_y, bell_top = 1.75, 8.5, 9.5, 10.5
    for s in (-1, 1):
        us = [s * (B + (hz - B) * k / 6) for k in range(7)]
        if s < 0: us.reverse()
        slab(m, "Stone", P, [(u, top) for u in us], [(u, slope(u) + .32) for u in us], t)
        # coping stones and snow on the shoulders
        slab(m, "Stone", lambda u, y, d: P(u, y, d + .08), [(u, slope(u) + .32) for u in us], [(u, slope(u) + .44) for u in us], t + .16, 1.2)
        m.grid("Snow", [[P(u, slope(u) + .43 + (.13 * (1 + .5 * fbm(u, j)) if 0 < j < 4 else 0), .1 - j * (t + .2) / 4) for u in us] for j in range(5)])
    block(m, P, -B, B, top, foot, -t, 0, 1.0)
    block(m, P, -B - .1, B + .1, foot - .14, foot, -t - .08, .08, 1.2)
    arched(m, P, -B, 0, foot, bell_top + .15, [(-.83, .95, foot, bell_y)], t)
    arched(m, P, 0, B, foot, bell_top + .15, [(.83, .95, foot, bell_y)], t)
    peak = [(-B - .14, 0), (0, .95), (B + .14, 0)]
    y = bell_top + .15
    slab(m, "Stone", P, [(u, y) for u, _ in peak], [(u, y + .02 + h) for u, h in peak], t)
    slab(m, "Stone", lambda u, y_, d: P(u, y_, d + .1), [(u, y + h) for u, h in peak], [(u, y + .13 + h) for u, h in peak], t + .2, 1.2)
    us = [(-B - .14) + 2 * (B + .14) * k / 12 for k in range(13)]
    m.grid("Snow", [[P(u, y + .12 + .95 * (1 - abs(u) / (B + .14)) + (.15 * (1 + .5 * fbm(u, j + 5)) if 0 < j < 4 else 0), .12 - j * (t + .24) / 4) for u in us] for j in range(5)])
    prof = [(.02, .62), (.14, .6), (.2, .5), (.23, .3), (.28, .14), (.36, .0), (.33, -.02), (.3, .05)]
    for u in (-.83, .83):
        c = P(u, foot + .5, -t / 2)
        m.grid("Brass", [[c + V((r * math.cos(k * math.pi / 8), q, r * math.sin(k * math.pi / 8))) for k in range(17)] for r, q in prof], .6)
        block(m, P, u - .5, u + .5, foot + 1.1, foot + 1.22, -t / 2 - .06, -t / 2 + .06, .8, "Boards")
    cross(m, hx - t / 2, y + 1.0, 0, 1.5)
    # leaves of the door, standing open
    for s in (-1, 1):
        for k in range(5):
            u = door_w / 2 * (k + .5) / 5
            high = 1.95 + math.sqrt(max(0, (door_w / 2) ** 2 - (door_w / 2 - u) ** 2)) - .03
            m.box("Boards", (hx - t - .02 - u, b + high / 2, s * (door_w / 2 + .04)), (door_w / 10 - .006, high, .06), None, 1)
        for q in (.35, 1.1, 1.85): m.box("Iron", (hx - t - .42, b + q, s * (door_w / 2 + .0)), (.78, .06, .015), tint=.6)
        solid(hx - t - .87, hx - t, b, b + 2.6, s * .92 - .05, s * .92 + .05)

    # the end behind the altar, and the round apse
    P = side_frame("left", hx, hz)[1]
    arched(m, P, -hz, hz, -1.6, top, [(0, 3.4, b, b + 2.0)], t)
    us = [-hz + 2 * hz * k / 8 for k in range(9)]
    slab(m, "Stone", P, [(u, top) for u in us], [(u, slope(u) - .1) for u in us], t)
    ro, ri, ah, n = 2.5, 1.95, b + 3.1, 16
    ring = lambda r, y_: [V((-hx + .1 - r * math.sin(math.pi * k / n), y_, -r * math.cos(math.pi * k / n))) for k in range(n + 1)]
    def round_(mat, lo, hi, up, tint=1.0, flip=False):
        for k in range(n):
            arc = ro * math.pi / n
            pts, uvs = [lo[k], lo[k + 1], hi[k + 1], hi[k]], [(k * arc, up[0]), (k * arc + arc, up[0]), (k * arc + arc, up[1]), (k * arc, up[1])]
            m.face(mat, pts if flip else pts[::-1], uvs if flip else uvs[::-1], tint, True)
    round_("Stone", ring(ro, -1.6), ring(ro, ah), (-1.6, ah)); round_("Stone", ring(ri, b), ring(ri, ah), (b, ah), .9, True)
    round_("Stone", ring(ro + .1, ah - .2), ring(ro + .1, ah), (0, .2), 1.2); round_("Stone", ring(ro, ah - .2), ring(ro + .1, ah - .2), (0, .1), .8)
    for k in range(5):  # half a cone of shingles, and the snow on it
        r0, r1 = (ro + .35) * (1 - k / 5), (ro + .35) * (1 - (k + 1) / 5)
        y0, y1 = ah - .05 + 1.55 * k / 5, ah - .05 + 1.55 * (k + 1) / 5
        round_("Shingles", ring(r0, y0 + .05), ring(max(r1, .02), y1), (y0, y0 + .6), m.rng.uniform(.75, 1))
        round_("Shingles", ring(r0, y0 - .02), ring(r0, y0 + .05), (0, .07), .5)
    snow = [[p + V((0, .16 * (1 + .6 * fbm(p.x, p.z)) if j < 5 else 0, 0)) for p in ring(max(.02, (ro + .38) * j / 5), ah + 1.5 - 1.55 * j / 5)] for j in range(6)]
    m.grid("Snow", snow)
    cross(m, -hx + .3, ridge - .05, 0, .8)

    # roof between the two gables
    sub = Model("roof", seed)
    x0, x1 = -hx - .3, hx - t + .04
    roof(sub, (x1 - x0) / 2, eave, top + .06, ridge, (x1 - x0) / 2, gable=True, seed=seed, thick=.34, bare=.02)
    k = len(m.v)
    m.v += [(p[0] + (x0 + x1) / 2, p[1], p[2]) for p in sub.v]; m.f += [tuple(i + k for i in f) for f in sub.f]
    m.uv += sub.uv; m.mat += sub.mat; m.col += sub.col; m.smooth += sub.smooth

    # inside: flags, a limewashed vault on two beams, seats, candles and a plain wooden screen
    ix, iz, vy = hx - t, hz - t, b + 2.95
    m.box("Stone", (0, b - .13, 0), (2 * ix, .2, 2 * iz), tint=.3)
    for a in range(14):
        for c in range(7):
            sx, sz = 2 * ix / 14, 2 * iz / 7
            m.box("Stone", (-ix + sx * (a + .5), b - .05 + m.rng.uniform(-.006, .004), -iz + sz * (c + .5)), (sx - .02, .1, sz - .02), tint=m.rng.uniform(.6, .95))
    m.box("Stone", (-hx - .7, b - .1, 0), (2.9, .2, 3.6), tint=.6); m.box("Stone", (hx - t / 2, b - .1, 0), (t, .2, door_w), tint=.8)
    vault = [[V((x, vy + iz * .82 * math.sin(math.pi * k / 16), -iz * math.cos(math.pi * k / 16))) for k in range(17)] for x in (-ix, 0, ix)]
    for j in range(2):
        for k in range(16):
            pts = [vault[j][k], vault[j][k + 1], vault[j + 1][k + 1], vault[j + 1][k]]
            m.face("Limewash", pts[::-1], [(q * .57, p.x) for q, p in zip((k, k + 1, k + 1, k), pts)][::-1], .85, True)
    for x in (-2.2, 2.2):
        m.log((x, vy, -iz - .1), (x, vy, iz + .1), .22, .22)
    for s in (-1, 1):
        for k in range(6): seat(m, -1.5 + k * .74, s * (iz - .26), b, s)
        solid(-1.9, 2.6, b, b + 1.1, *sorted((s * iz, s * (iz - .5))))
    screen = -hx + t + 1.25
    for k in range(24):  # three doorways, the outer two shut
        z = -iz + 2 * iz * (k + .5) / 24
        if abs(z) > .62: m.box("Boards", (screen, b + 1.3, z), (.05, 2.6, 2 * iz / 24 - .006), None, 1, .8)
    for z in (-iz + .06, -1.75, -.68, .68, 1.75, iz - .06): m.box("Boards", (screen + .05, b + 1.38, z), (.14, 2.76, .14), None, 1)
    for y_, d in ((b + .12, .14), (b + 1.0, .1), (b + 2.62, .2), (b + 2.85, .3)):
        for z0, z1 in (((-iz, -.62), (.62, iz)) if y_ < b + 2 else ((-iz, iz),)):
            m.box("Boards", (screen + .03, y_, (z0 + z1) / 2), (d, .13, z1 - z0), None, 2)
    m.grid("Scarf", [[V((screen + .04 * math.sin(j * 1.6), b + .06 + 2.5 * k / 4, .64 - 1.28 * j / 20)) for j in range(21)] for k in range(5)], .75)
    solid(-hx - ro, screen + .12, b, top, -iz, iz)
    for s in (-1, 1): candle_stand(m, screen + 1.1, s * 1.45, b); solid(screen + .85, screen + 1.35, b, b + 1.0, s * 1.45 - .25, s * 1.45 + .25)
    m.box("Scarf", (.55, b + .008, 0), (2 * (ix - .6), .012, 1.1), tint=.55)   # a runner from the door to the screen

    # porch: its floor is level with the church's
    px = hx + 2.5
    m.box("Stone", ((hx + px) / 2, b / 2 - .85, 0), (px - hx, b + 1.7, 4.4), tint=1.0)
    for z in (-2.0, 2.0):
        m.box("Boards", (px - .25, b + 1.5, z), (.22, 3.0, .22), None, 1); m.box("Boards", ((hx + px) / 2, b + 3.0, z), (px - hx, .2, .2), None, 0)
        m.box("Boards", ((hx + px) / 2 - .1, b + .85, z), (px - hx - .3, .1, .1), None, 0)
        for k in range(8): m.box("Boards", (hx + .18 + k * .26, b + .42, z), (.1, .8, .04), None, 1)
        solid(hx, px, b, b + 1.0, z - .1, z + .1); solid(px - .36, px - .14, b, b + 3, z - .11, z + .11)
    m.box("Boards", (px - .25, b + 3.02, 0), (.2, .2, 4.5), None, 2)
    sub = Model("porch_roof", seed + 1)
    roof(sub, 1.45, 2.6, b + 3.05, b + 4.2, 1.45, gable=True, seed=seed + 2, thick=.3, step=.26)
    k = len(m.v)
    m.v += [(p[0] + hx + 1.45, p[1], p[2]) for p in sub.v]; m.f += [tuple(i + k for i in f) for f in sub.f]
    m.uv += sub.uv; m.mat += sub.mat; m.col += sub.col; m.smooth += sub.smooth
    for k in range(3):
        high, x = b * (3 - k) / 4, px + .38 * (k + .5)
        m.box("Stone", (x, high / 2 - .3, 0), (.4, high + .6, 3.0 + k * .3), tint=.95)
        for s in (-1, 1): dome(m, x, high - .01, s * (1.15 + k * .14), .17, .26, .05, 5)
        solid(x - .19, x + .19, -.6, high, -1.5 - k * .15, 1.5 + k * .15)

    drift(m, hx, hz, [("right", -3.2, 3.2)], seed, .5)
    for s in (-1, 1):
        solid(-hx, hx, b, 7.0, *sorted((s * hz, s * (hz - t))))
        solid(hx - t, hx, b, 7.0, *sorted((s * door_w / 2, s * hz)))
    solid(hx - t, hx, b + 2.75, 7.0, -door_w / 2, door_w / 2)
    solid(-hx, px, -1.6, b, -2.2, 2.2); solid(-hx, hx, -1.6, b, -hz, hz)
    solid(-hx - ro, -hx, -1.6, b + .01, -ro, ro); solid(-hx, hx, 7.0, 7.4, -hz, hz)
    R = Matrix.Rotation(math.radians(-90), 3, "Y")
    m.v = [tuple(R @ V(p)) for p in m.v]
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
    rows = [[V((r * math.cos(t * math.pi / 8), 4.6 + y, r * math.sin(t * math.pi / 8))) for t in range(17)] for r, y in prof]
    m.grid("Iron", rows, .75)
    m.box("Boards", (0, 5.3, 0), (2.1, .2, .2), None, 0)  # rests in the top frame
    roof(m, 1.75, 1.75, 5.4, 8.3, .03, seed=seed, thick=.26, step=.2, course=.3)
    cross(m, 0, 8.2, 0, 1.0)
    m.solid((0, 2, 0), (3.3, 5, 3.3))
    return m


def fence(seed):
    """Split-rail fence from the post at x = 0 to where the next one stands, 2 m on. build_village.gd shears it along the slope."""
    m = Model("fence", seed)
    post(m)
    for y in (.38, .7, 1.0):
        m.log((-.02, y, .08), (2.02, y, .08), .09, .07, True)
    rows = [[V((2 * k / 14, 1.03 + (max(.075, .09 * (1 + .7 * fbm(k * .5, 2))) if 0 < j < 3 else -.02), .02 + j * .04)) for k in range(15)] for j in range(4)]
    m.grid("Snow", rows[::-1])
    m.solid((1, .5, .04), (2, 1.3, .14))
    return m


def post(m):
    m.log((0, -.6, 0), (.03, 1.2, .02), .13, .13)
    dome(m, 0, 1.17, .02, .1, .1, .08, 5)
    return m


def lantern(seed):
    """Stands by the road where a way leads to an open house. Its arm hangs over the way, along x."""
    m = Model("lantern", seed)
    m.log((0, -.6, 0), (.02, 2.35, 0), .14, .14)
    dome(m, .02, 2.33, 0, .11, .11, .08, 5)
    m.box("Boards", (.27, 2.12, 0), (.62, .08, .08), None, 0)
    m.box("Boards", (.17, 1.94, 0), (.42, .05, .05), Matrix.Rotation(math.radians(45), 3, "Z"), 0)
    x, y = .5, 1.72
    m.box("Iron", (x, y + .33, 0), (.015, .12, .015), tint=.7)
    taper(m, "Iron", V((x, y + .17, 0)), (.27, .27), V((x, y + .28, 0)), (.05, .05), 1.0)
    m.box("Iron", (x, y + .165, 0), (.27, .015, .27), tint=.7); m.box("Iron", (x, y - .17, 0), (.24, .03, .24), tint=.7)
    for a in (-1, 1):
        for c in (-1, 1): m.box("Iron", (x + a * .1, y, c * .1), (.018, .33, .018), tint=.7)
    for yaw in range(4):
        R = Matrix.Rotation(yaw * math.pi / 2, 3, "Y")
        m.face("Glass", [V((x, y, 0)) + R @ V(p) for p in ((-.09, -.155, .09), (.09, -.155, .09), (.09, .155, .09), (-.09, .155, .09))], [(0, 1), (1, 1), (1, 0), (0, 0)])
    m.solid((0, 1, 0), (.18, 3, .18))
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


def well(seed):
    m = Model("well", seed)
    n = 12
    for k in range(n):
        a = 2 * math.pi * k / n
        R = Matrix.Rotation(-a, 3, "Y")
        m.box("Stone", R @ V((.82, .2, 0)), (.3, 1.4, .5), R)
        c = R @ V((.82, .9, 0)); dome(m, c.x, .885, c.z, .2, .2, .09, 5)
    for s in (-1, 1):
        m.box("Boards", (s * 1.05, 1.42, 0), (.17, 3.36, .17), None, 1)
    m.log((-1.15, 1.75, 0), (1.15, 1.75, 0), .17, .17, True)
    m.box("Iron", (0, 1.4, 0), (.02, .6, .02), None, 1, .5)
    roof(m, 1.5, 1.05, 2.35, 3.2, 1.5, gable=True, seed=seed, thick=.24, step=.18, course=.28)
    m.solid((0, .6, 0), (2.1, 1.6, 1.9))
    return m


bpy.ops.wm.read_factory_settings(use_empty=True)
models = [cabin(8, "cottage", -1, skin="Plaster", cover="Hay", top=6.4, paint="Green"), ruin(21, "ruin", -1), cabin(14, "longhouse", -1, gable=True, top=6.0, side_shed=-1), cabin(17, "boarded", 1, skin="Boards", gable=True, top=6.9, paint="Blue"),
          tower(9), stone_house(12, "stone_plain", upper="Stone", gable=True, paint="Red", balcony=False), barn(4), barn(11, "barn_thatched", "Hay"), crib(3), granary(5),
          church(6), belltower(2), fence(1), lantern(1), post(Model("fence_post", 1)), woodpile(1), well(1),
          cabin(3, "cabin_a_open", 1, True), cabin(23, "cabin_white_open", 1, True, skin="Plaster", cover="Hay", gable=True, top=6.2, paint="Blue"),
          cabin(31, "cabin_porch_open", 1, True, top=6.6, paint="Red", porch=True, side_shed=-1), cabin(8, "cabin_b_open", -1, True, skin="Boards", top=8.0, paint="Green", side_shed=1),
          stone_house(5, "stone_open", True), stone_house(15, "stone_family_open", True, upper="Boards", gable=True, paint="Red"),
          leaf("door_leaf", 1.29, 2.1), table("table", 1.9, .82), bench("bench", 1.7), bed("bed", 1.95, 1.15, False), bed("bed_messy", 1.95, 1.15, True),
          bed("cot", 1.35, .75, False), loaf("loaf"), photo("photo"), wall_shelf("wall_shelf"), pipe("pipe"), scarf("scarf"), wooden_horse("wooden_horse"), hand_bell("hand_bell"), plate("plate_full", True), plate("plate_empty", False), fire("fire"), straw("straw", 1.5, 1.2, 900)]
objects = [m.object() for m in models]
os.makedirs(OUT[0], exist_ok=True)
json.dump({m.name: [[round(v, 3) for v in b] for b in m.boxes] for m in models}, open(OUT[0] + "/collision.json", "w"))
for o in objects:
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{OUT[0]}/{o.name}.glb", use_selection=True, export_yup=True, export_vertex_color="ACTIVE", export_tangents=False, export_apply=False)
    print("MODEL", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris", [round(d, 1) for d in o.dimensions])
