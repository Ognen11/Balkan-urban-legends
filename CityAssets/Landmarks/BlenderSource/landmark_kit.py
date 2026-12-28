"""Shapes for the motel and the restaurant, in Godot's own axes (x right, y up, z towards the viewer), in metres.
Everything goes into parts by name; each part becomes one mesh with one surface per material, shaded where
corners and furniture keep the light out, and is written straight to a .glb. The game gives the materials."""
import json, math, os, random, struct
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

random.seed(3)
PARTS = {}
# Metres that one repeat of each picture covers. Pictures of a whole wall are measured from the floor.
SIZE = dict(wall=(8, 3), stucco=(8, 3), ceiling=(5, 5), brick=(4, 4), stone=(2, 2), tiles=(3.2, 3.2), kitchen=(1.2, 1.2),
            kitchenfloor=(1.2, 1.2), gingham=(.64, .64), leather=(.6, .6), brown=(1.2, 1.2), walnut=(1.2, 1.2),
            terrazzo=(1.6, 1.6), range=(1, 1), oldsteel=(.8, .8), castiron=(.5, .5), rooftiles=(2.4, 2.4), parquet=(1.4, 1.4), rust=(1, 1), wallpaper=(1.2, 1.2), blanket=(.8, .8))
GRAIN = {'brown', 'walnut', 'cream', 'white'}
_part, _place = 'Out', Matrix.Identity(4)


def part(name):
    global _part
    _part = name


def place(x=0, y=0, z=0, turn=0, tilt=0, roll=0, inside=None):
    """Where the next shapes stand. turn, tilt and roll are degrees about y, x and z."""
    global _place
    r = math.radians
    _place = (inside or Matrix.Identity(4)) @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(r(turn), 4, 'Y') @ Matrix.Rotation(r(tilt), 4, 'X') @ Matrix.Rotation(r(roll), 4, 'Z')
    return _place


def put(mat, points, faces, normals=None, uvs=None, up=None):
    """faces run anticlockwise seen from outside. Without uvs the picture is laid on by the way each face looks."""
    into = PARTS.setdefault(_part, {}).setdefault(mat, [[], [], [], []])
    turn = _place.to_3x3()
    w, h = SIZE.get(mat, (1, 1))
    if normals is None:
        old, points, faces2, normals = points, [], [], []
        uv2 = [] if uvs is not None else None
        for f in faces:
            a, b, c = (Vector(old[i]) for i in f[:3])
            n = (b - a).cross(c - a)
            if n.length < 1e-12 and len(f) > 3:
                n = (c - a).cross(Vector(old[f[3]]) - a)
            n = n.normalized() if n.length > 1e-12 else Vector((0, 1, 0))
            faces2.append(tuple(range(len(points), len(points) + len(f))))
            for i in f:
                points.append(old[i])
                normals.append(n)
                if uv2 is not None:
                    uv2.append(uvs[i])
        faces, uvs = faces2, uv2
    if uvs is None:
        off = (random.random(), random.random()) if mat in GRAIN else (0, 0)
        uvs = []
        for p, n in zip(points, normals):
            a = [abs(v) for v in n]
            if a[1] > a[0] and a[1] > a[2]:
                u, v = (p[0], -p[2]) if up != 'x' else (p[2], p[0])
            elif a[0] > a[2]:
                u, v = (p[2] * (-1 if n[0] > 0 else 1), p[1])
                if up in ('z', 'x'):
                    u, v = v, u
            else:
                u, v = (p[0] * (1 if n[2] > 0 else -1), p[1])
                if up == 'x':
                    u, v = v, u
            uvs.append((u / w + off[0], v / h + off[1]))
    base = len(into[0])
    into[0] += [tuple(_place @ Vector(p)) for p in points]
    into[1] += [tuple((turn @ Vector(n)).normalized()) for n in normals]
    into[2] += uvs
    for f in faces:
        for k in range(1, len(f) - 1):
            into[3].append((base + f[0], base + f[k], base + f[k + 1]))


def box(mat, w, h, d, x=0, y=0, z=0, bevel=0.004):
    """Centred on x, z and standing with its middle at y. Edges are rounded by their shading."""
    b = min(bevel, w * .3, h * .3, d * .3)
    H = (w / 2, h / 2, d / 2)
    long = max(range(3), key=lambda i: H[i])
    up = {0: 'x', 1: None, 2: 'z'}[long] if mat in GRAIN else None
    pts, nrm, at = [], [], {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                s = (sx, sy, sz)
                for k in range(3):
                    at[s, k] = len(pts)
                    pts.append([s[i] * (H[i] - (0 if i == k else b)) + (x, y, z)[i] for i in range(3)])
                    nrm.append([s[k] if i == k else 0 for i in range(3)])
    faces = []

    def add(ids, out):
        a, b_, c = (Vector(pts[i]) for i in ids[:3])
        if (b_ - a).cross(c - a).dot(Vector(out)) < 0:
            ids = ids[::-1]
        faces.append(tuple(ids))
    for k in range(3):
        i, j = [q for q in range(3) if q != k]
        for s in (-1, 1):
            ring = []
            for a, c in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                v = [0, 0, 0]
                v[k], v[i], v[j] = s, a, c
                ring.append(at[tuple(v), k])
            add(ring, [s if q == k else 0 for q in range(3)])
    if b > 0:
        for k in range(3):
            i, j = [q for q in range(3) if q != k]
            for a in (-1, 1):
                for c in (-1, 1):
                    lo, hi = [0, 0, 0], [0, 0, 0]
                    lo[k], hi[k] = -1, 1
                    lo[i] = hi[i] = a
                    lo[j] = hi[j] = c
                    out = [0, 0, 0]
                    out[i], out[j] = a, c
                    add([at[tuple(lo), i], at[tuple(hi), i], at[tuple(hi), j], at[tuple(lo), j]], out)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    s = (sx, sy, sz)
                    add([at[s, 0], at[s, 1], at[s, 2]], s)
    put(mat, pts, faces, nrm, up=up)


def round_box(mat, w, h, d, x=0, y=0, z=0, r=.02, turns=3):
    """A box like `box`, whose edges and corners are really round."""
    H = (w / 2, h / 2, d / 2)
    r = min(r, *H)
    tw, th = SIZE.get(mat, (1, 1))
    pts, nrm, uvs, faces = [], [], [], []
    for k in range(3):
        i, j = (k + 1) % 3, (k + 2) % 3
        lines = []
        for q in (i, j):
            low = [-H[q] + r * (1 - math.tan(math.pi / 4 * (1 - e / turns))) for e in range(turns + 1)]
            lines.append(low + [-v for v in reversed(low)])
        m = len(lines[0])
        for s in (-1, 1):
            base = len(pts)
            for b in lines[1]:
                for a in lines[0]:
                    p = [0, 0, 0]
                    p[k], p[i], p[j] = s * H[k], a, b
                    core = Vector([max(-(H[q] - r), min(H[q] - r, p[q])) for q in range(3)])
                    n = (Vector(p) - core).normalized()
                    p = core + n * r
                    pts.append((p[0] + x, p[1] + y, p[2] + z)); nrm.append(n)
                    u, v = ((p[2], p[1]), (p[0], p[2]), (p[0], p[1]))[k]
                    uvs.append(((u + x + z) / tw, (v + y) / th))
            for b in range(len(lines[1]) - 1):
                for a in range(m - 1):
                    f = (base + b * m + a, base + b * m + a + 1, base + (b + 1) * m + a + 1, base + (b + 1) * m + a)
                    faces.append(f if s > 0 else f[::-1])
    put(mat, pts, faces, nrm, uvs)


def patch(mat, a, b, c, d, high, us=None, vs=None, hole=None):
    """A pressed or dented sheet between four corners (anticlockwise seen from outside, a to b along its foot).
    high(u, v) = metres it stands out; us and vs = where it is cut, in metres from a; hole = (u0, u1, v0, v1)."""
    a, b, c, d = (Vector(q) for q in (a, b, c, d))
    W, T = (b - a).length, (d - a).length
    out = (b - a).cross(d - a).normalized()
    even = lambda l: [l * i / max(2, round(l / .04)) for i in range(max(2, round(l / .04)) + 1)]
    us, vs = sorted(us or even(W)), sorted(vs or even(T))
    w, h = SIZE.get(mat, (1, 1))
    off = a.x + b.x * .37 + a.y
    pts, uvs = [], []
    for v in vs:
        for u in us:
            s, t = u / W, v / T
            pts.append((a * (1 - s) + b * s) * (1 - t) + (d * (1 - s) + c * s) * t + out * high(u, v))
            uvs.append(((u + off) / w, (v + a.y) / h))
    m, faces = len(us), []
    for j in range(len(vs) - 1):
        for i in range(m - 1):
            cu, cv = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
            if not (hole and hole[0] < cu < hole[1] and hole[2] < cv < hole[3]):
                faces.append((j * m + i, j * m + i + 1, (j + 1) * m + i + 1, (j + 1) * m + i))
    put(mat, pts, faces, smooth(pts, faces), uvs)


def pressed(mat, w, h, thick=.02, inset=.045, deep=.007, r=.006, bulge=0, dents=(), hole=None):
    """A sheet-metal door or drawer front, centred on x = 0 and standing on y = 0, its back on z = 0:
    rolled edges, a sunk (deep > 0) or raised field, and dents (x, y, radius, depth)."""
    slope = .012

    def cuts(l, extra=()):
        side = [0, r * .1, r * .35, r * .7, r, inset - slope, inset - slope / 2, inset, inset + slope / 2]
        n = max(2, round((l - 2 * inset - slope) / .045))
        mid = [inset + slope / 2 + (l - 2 * inset - slope) * i / n for i in range(1, n)]
        return sorted({round(q, 5) for q in side + [l - s for s in side] + mid + list(extra)})

    def high(u, v):
        e = min(u, w - u, v, h - v)
        z = -(r - math.sqrt(max(0, r * r - (r - e) ** 2))) if e < r else 0
        t = min(max((e - (inset - slope)) / (1.5 * slope), 0), 1)
        z -= deep * t * t * (3 - 2 * t)
        z += bulge * (1 - (2 * u / w - 1) ** 2) * (1 - (2 * v / h - 1) ** 2)
        for x, y, size, much in dents:
            z -= much * math.exp(-((u - w / 2 - x) ** 2 + (v - y) ** 2) / size ** 2)
        return z
    cut = hole and (hole[0] + w / 2, hole[1] + w / 2, hole[2], hole[3])
    patch(mat, (-w / 2, 0, thick), (w / 2, 0, thick), (w / 2, h, thick), (-w / 2, h, thick), high, cuts(w, cut[:2] if cut else ()), cuts(h, cut[2:] if cut else ()), cut)
    x0, x1, y0, y1 = hole or (0, 0, 0, 0)
    back = thick - r
    if hole:
        between(mat, -w / 2, x0, 0, h, 0, back - deep, 0); between(mat, x1, w / 2, 0, h, 0, back - deep, 0)
        between(mat, x0, x1, 0, y0, 0, back - deep, 0); between(mat, x0, x1, y1, h, 0, back - deep, 0)
    for s in (-1, 1):  # the turned-in edges
        between(mat, s * w / 2, s * (w / 2 - .003), 0, h, 0, back, 0)
        between(mat, -w / 2, w / 2, *((0, .003) if s < 0 else (h - .003, h)), 0, back, 0)
    if not hole:
        between(mat, -w / 2, w / 2, 0, h, 0, .003, 0)


def screw(x, y, z, r=.005, mat='oldsteel'):
    """A domed screw head on a face towards +z."""
    ring = [(x + r * math.cos(q * math.pi / 4), y + r * math.sin(q * math.pi / 4), z) for q in range(8)]
    n = [Vector((p[0] - x, p[1] - y, r * .7)).normalized() for p in ring]
    put(mat, ring + [(x, y, z + r * .6)], [(i, (i + 1) % 8, 8) for i in range(8)], n + [(0, 0, 1)], [(p[0], p[1]) for p in ring] + [(x, y)])


def between(mat, x0, x1, y0, y1, z0, z1, bevel=0.004):
    box(mat, abs(x1 - x0), abs(y1 - y0), abs(z1 - z0), (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, bevel)


def sheet(mat, origin, across, up, holes=(), step=0.3, tall=None, uv0=(0, 0), whole=False):
    """A flat wall, floor or ceiling with openings (u0, u1, v0, v1). It faces across x up.
    whole = the picture is fitted once over the sheet; tall = height the picture is stretched to."""
    o, a, b = Vector(origin), Vector(across), Vector(up)
    W, Hh = a.length, b.length
    a.normalize(); b.normalize()
    n = a.cross(b)
    w, h = SIZE.get(mat, (1, 1))
    if whole:
        w, h = W, Hh
    if tall:
        h = tall

    def cuts(length, marks):
        marks = sorted({0.0, length, *[min(max(m, 0), length) for m in marks]})
        out = []
        for p, q in zip(marks, marks[1:]):
            k = max(1, math.ceil((q - p) / step - 1e-6))
            out += [p + (q - p) * i / k for i in range(k)]
        return out + [length]
    us, vs = cuts(W, [m for q in holes for m in q[:2]]), cuts(Hh, [m for q in holes for m in q[2:]])
    pts = [o + a * u + b * v for v in vs for u in us]
    uvs = [((u + uv0[0]) / w, (v + uv0[1]) / h) for v in vs for u in us]
    faces, m = [], len(us)
    for j in range(len(vs) - 1):
        for i in range(m - 1):
            cu, cv = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
            if any(q[0] < cu < q[1] and q[2] < cv < q[3] for q in holes):
                continue
            faces.append((j * m + i, j * m + i + 1, (j + 1) * m + i + 1, (j + 1) * m + i))
    put(mat, pts, faces, [n] * len(pts), uvs)


def quad(mat, a, b, c, d, uvs=((0, 0), (1, 0), (1, 1), (0, 1))):
    put(mat, [a, b, c, d], [(0, 1, 2, 3)], uvs=uvs)


def tube(mat, path, r, sides=10, caps=True, scale=None):
    """A round bar along a path. r may be one number or one for each point."""
    pts = [Vector(p) for p in path]
    r = r if hasattr(r, '__len__') else [r] * len(pts)
    w, h = SIZE.get(mat, (1, 1))
    out, nrm, uvs, faces, side, run = [], [], [], [], None, 0
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if side is None:
            side = t.cross(Vector((0, 1, 0)) if abs(t.y) < .9 else Vector((1, 0, 0))).normalized()
        else:
            side = (side - t * side.dot(t)).normalized()
        other = t.cross(side)
        if i:
            run += (p - pts[i - 1]).length
        for k in range(sides + 1):
            q = 2 * math.pi * k / sides
            d = side * math.cos(q) + other * math.sin(q)
            out.append(p + d * r[i]); nrm.append(d)
            uvs.append((k / sides * 2 * math.pi * r[i] / w, run / h))
    m = sides + 1
    for i in range(len(pts) - 1):
        for k in range(sides):
            faces.append((i * m + k, i * m + k + 1, (i + 1) * m + k + 1, (i + 1) * m + k))
    put(mat, out, faces, nrm, uvs)
    if caps:
        for i, s in ((0, -1), (len(pts) - 1, 1)):
            if r[i] > 0.001:
                ring = [out[i * m + k] for k in range(sides)]
                put(mat, ring, [tuple(range(sides))[::s]])


def bend(points, turns=6):
    """Rounds the corners of a path (a smooth curve through all points)."""
    p = [Vector(q) for q in points]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for k in range(turns):
            t = k / turns
            out.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out + [p[-2]]


def lathe(mat, profile, x=0, y=0, z=0, sides=20, flat=()):
    """profile = (radius, height) from the bottom up on the outside."""
    out, nrm, uvs, faces = [], [], [], []
    w, h = SIZE.get(mat, (1, 1))
    segs = []
    for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
        l = math.hypot(r1 - r0, y1 - y0) or 1
        segs.append(((y1 - y0) / l, -(r1 - r0) / l))
    run, m = 0, sides + 1
    for i, (q0, q1) in enumerate(zip(profile, profile[1:])):
        base = len(out)
        length = math.hypot(q1[0] - q0[0], q1[1] - q0[1])
        for e, (r, yy) in enumerate((q0, q1)):
            near = segs[i + (1 if e else -1)] if 0 <= i + (1 if e else -1) < len(segs) else segs[i]
            keep = near[0] * segs[i][0] + near[1] * segs[i][1] > .55
            nr, ny = (near[0] + segs[i][0], near[1] + segs[i][1]) if keep else segs[i]
            for k in range(m):
                a = 2 * math.pi * k / sides
                out.append((x + r * math.cos(a), y + yy, z - r * math.sin(a)))
                nrm.append((nr * math.cos(a), ny, -nr * math.sin(a)))
                uvs.append((k / sides * 2 * math.pi * max(q0[0], q1[0]) / w, (run + length * e) / h))
        run += length
        for k in range(sides):
            faces.append((base + k, base + k + 1, base + m + k + 1, base + m + k))
    put(mat, out, faces, nrm, uvs)


_fonts = {}


def words(mat, text, size, x, y, z, depth=0.004, font=None, bold=0.0, fit=None):
    """Raised letters standing on the plane z, middle at x, y."""
    cu = bpy.data.curves.new('t', 'FONT')
    if font:
        cu.font = _fonts.setdefault(font, None) or _fonts.__setitem__(font, bpy.data.fonts.load(font)) or _fonts[font]
    cu.body, cu.size, cu.extrude, cu.offset, cu.resolution_u = text, size, depth / 2, bold, 3
    ob = bpy.data.objects.new('t', cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    v = np.array([tuple(q.co) for q in me.vertices])
    lo, hi = v.min(0), v.max(0)
    k = fit / (hi[0] - lo[0]) if fit else 1
    v = (v - (lo + hi) / 2) * (k, k, 1) + (x, y, z + depth / 2)
    put(mat, v.tolist(), [tuple(p.vertices) for p in me.polygons], uvs=[(p[0], p[1]) for p in v.tolist()])
    bpy.data.objects.remove(ob)


def raised(mat, text, x, y, z, fit, depth=.02):
    """Bold sign letters, `fit` metres wide, on the plane z. Blender cannot use the font's bold weight
    and its own thickening breaks the outlines, so the thin letters are laid over each other slightly apart."""
    r = fit / len(text) * .05
    for i in range(6):
        a = math.pi * i / 3
        words(mat, text, .1, x + r * math.cos(a), y + r * .6 * math.sin(a), z, depth, FONT, 0, fit - 2 * r)


SOLIDS = []


def solid(x0, x1, y0, y1, z0, z1, turn=0, tilt=0):
    """Something players bump into, in the building's own space."""
    SOLIDS.append([(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, abs(x1 - x0), abs(y1 - y0), abs(z1 - z0), turn, tilt])


def cloth(mat, x, y, z, w, d, drop=0.26, seed=0):
    """A square cloth lying over a table w by d, hanging down all round."""
    rng = random.Random(seed)
    phase = [rng.random() * 6 for _ in range(4)]
    W, D = w / 2 + drop, d / 2 + drop

    def line(half, L):
        inner = [-half + 2 * half * i / 5 for i in range(6)]
        outer = [half + drop * i / 5 for i in range(1, 6)]
        return [-o for o in outer[::-1]] + inner + outer
    xs, zs = line(w / 2, W), line(d / 2, D)
    pts, uvs = [], []
    for c in zs:
        for a in xs:
            ox, oz = max(abs(a) - w / 2, 0), max(abs(c) - d / 2, 0)
            sx, sz = math.copysign(1, a), math.copysign(1, c)
            px, pz = min(abs(a), w / 2) * sx, min(abs(c), d / 2) * sz
            fall = max(ox, oz)
            k = min(fall / drop, 1)
            wave = .014 * k * math.sin((c if ox >= oz else a) * 13 + phase[0 if ox >= oz else 1])
            if ox > 0 and oz > 0:
                # The spare corner folds out into a point and hangs lower.
                low, tip = min(ox, oz), .55
                px += sx * (.012 + low * tip + wave * .4)
                pz += sz * (.012 + low * tip + wave * .4)
                yy = -math.sqrt(max(fall * fall + low * low * (1 - 2 * tip * tip), 0)) * .98
            else:
                px += sx * (.012 + .02 * k + wave) if ox else 0
                pz += sz * (.012 + .02 * k + wave) if oz else 0
                yy = -fall
            pts.append((x + px, y + yy + (.0015 if fall == 0 else 0), z + pz))
            uvs.append((a / SIZE[mat][0], c / SIZE[mat][1]))
    m = len(xs)
    faces = [(j * m + i, (j + 1) * m + i, (j + 1) * m + i + 1, j * m + i + 1) for j in range(len(zs) - 1) for i in range(m - 1)]
    put(mat, pts, faces, smooth(pts, faces), uvs)


def smooth(pts, faces):
    n = [Vector((0, 0, 0)) for _ in pts]
    for f in faces:
        a, b, c = (Vector(pts[i]) for i in f[:3])
        q = (b - a).cross(c - a)
        for i in f:
            n[i] += q
    return [tuple(q.normalized()) if q.length else (0, 1, 0) for q in n]


def curtain(mat, w, h, folds=9, depth=0.022, seed=0, ragged=0.0, tall=1.6, gather=1.35):
    """Hangs from y = 0 down, centred on x. The picture's hem is at the bottom."""
    rng = random.Random(seed)
    nx, ny = max(24, folds * 5), 6
    ph, drift = rng.random() * 6, [rng.random() * 6 for _ in range(3)]
    pts, uvs = [], []
    for j in range(ny + 1):
        t = j / ny
        for i in range(nx + 1):
            s = i / nx
            a = s * folds * 2 * math.pi + ph
            low = h * (1 + ragged * (.5 * math.sin(s * 9 + drift[0]) + .3 * math.sin(s * 23 + drift[1])))
            pts.append(((s - .5) * w + .006 * math.sin(a * 2), -low * t, depth * (.35 + .65 * t) * math.sin(a + .5 * math.sin(s * 7 + drift[2]))))
            uvs.append((s * w * gather / .8, (1 - t) * h / tall))
    m = nx + 1
    faces = [((j + 1) * m + i, (j + 1) * m + i + 1, j * m + i + 1, j * m + i) for j in range(ny) for i in range(nx)]
    put(mat, pts, faces, smooth(pts, faces), uvs)


# ---------------------------------------------------------------- shading and writing

def shade(reach=0.75, rays=40, dark=0.30, clear=()):
    """How much open room each point sees, kept as the colour of the point. Skips see-through materials."""
    pts, tris = [], []
    for name, mats in PARTS.items():
        for mat, (p, n, u, f) in mats.items():
            if mat in clear:
                continue
            base = len(pts)
            pts += p
            tris += [tuple(base + i for i in t) for t in f]
    tree = BVHTree.FromPolygons(pts, tris)
    rng = random.Random(1)
    dirs = []
    for i in range(rays):
        a, r = i * 2.399963, math.sqrt((i + .5) / rays)
        dirs.append((r * math.cos(a), r * math.sin(a), math.sqrt(1 - r * r)))
    seen = {}
    for mats in PARTS.values():
        for mat, data in mats.items():
            out = []
            for p, n in zip(data[0], data[1]):
                key = (round(p[0], 3), round(p[1], 3), round(p[2], 3), round(n[0], 1), round(n[1], 1), round(n[2], 1))
                if key not in seen:
                    n, p = Vector(n), Vector(p)
                    t = n.orthogonal().normalized()
                    b = n.cross(t)
                    start, light = p + n * .004, 0
                    for dx, dy, dz in dirs:
                        hit = tree.ray_cast(start, t * dx + b * dy + n * dz, reach)[3]
                        light += 1 if hit is None else (hit / reach) ** .6 * .9
                    seen[key] = dark + (1 - dark) * min(light / rays * 1.06, 1)
                out.append(seen[key])
            data.append(out)


def write(path):
    blob, views, accs, meshes, nodes, mats = bytearray(), [], [], [], [], []

    def acc(arr, kind, comp, target, bounds=False):
        data = arr.tobytes()
        while len(blob) % 4:
            blob.append(0)
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data), target=target))
        blob.extend(data)
        a = dict(bufferView=len(views) - 1, componentType=comp, count=len(arr), type=kind)
        if bounds:
            a.update(min=arr.min(0).tolist(), max=arr.max(0).tolist())
        accs.append(a)
        return len(accs) - 1
    total = 0
    for name, groups in PARTS.items():
        prims = []
        for mat, data in groups.items():
            p, n, u, f = data[:4]
            if mat not in mats:
                mats.append(mat)
            uv = np.array(u, np.float32)
            uv[:, 1] = 1 - uv[:, 1]
            at = dict(POSITION=acc(np.array(p, np.float32), 'VEC3', 5126, 34962, True), NORMAL=acc(np.array(n, np.float32), 'VEC3', 5126, 34962),
                      TEXCOORD_0=acc(uv, 'VEC2', 5126, 34962))
            if len(data) > 4:
                c = np.ones((len(p), 4), np.float32)
                c[:, :3] = np.array(data[4], np.float32)[:, None]
                at['COLOR_0'] = acc(c, 'VEC4', 5126, 34962)
            prims.append(dict(attributes=at, indices=acc(np.array(f, np.uint32).ravel(), 'SCALAR', 5125, 34963), material=mats.index(mat)))
            total += len(f)
        meshes.append(dict(name=name, primitives=prims))
        nodes.append(dict(name=name, mesh=len(meshes) - 1))
    doc = dict(asset=dict(version='2.0', generator='landmark_kit.py'), scene=0, scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=meshes,
               materials=[dict(name=m) for m in mats], buffers=[dict(byteLength=len(blob))], bufferViews=views, accessors=accs)
    head = json.dumps(doc).encode()
    head += b' ' * (-len(head) % 4)
    blob += b'\0' * (-len(blob) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack('<II', len(head), 0x4E4F534A) + head + struct.pack('<II', len(blob), 0x4E4942) + bytes(blob))
    open(path.replace('.glb', '_solids.json'), 'w').write(json.dumps(SOLIDS))
    print('WROTE', path, total, 'triangles,', len(mats), 'materials', {n: sum(len(d[3]) for d in g.values()) for n, g in PARTS.items()})


# ---------------------------------------------------------------- things both buildings use

def bentwood(mat='walnut'):
    """A bentwood chair standing on the current place, its back towards -z."""
    lathe(mat, [(0, .440), (.185, .440), (.200, .447), (.203, .458), (.196, .468), (.170, .466), (0, .462)], sides=24)
    for s in (-1, 1):
        tube(mat, bend([(s * .135, .45, .125), (s * .155, .22, .160), (s * .185, .0, .205)], 4), [.0165, .0165, .016, .0155, .015, .0145, .014, .0135, .0125], 9)
    for s in (-1, 1):
        tube(mat, bend([(s * .195, .0, -.225), (s * .172, .25, -.185), (s * .165, .46, -.165)], 4), [.0125, .013, .0135, .014, .0145, .015, .0155, .016, .016], 9)
    tube(mat, bend([(-.165, .45, -.165), (-.180, .64, -.195), (-.170, .80, -.225), (-.100, .895, -.245), (0, .915, -.250), (.100, .895, -.245), (.170, .80, -.225), (.180, .64, -.195), (.165, .45, -.165)], 5), .0150, 9)
    tube(mat, bend([(-.095, .45, -.170), (-.105, .60, -.192), (-.095, .74, -.215), (0, .815, -.232), (.095, .74, -.215), (.105, .60, -.192), (.095, .45, -.170)], 5), .0105, 8)
    ring = [(.158 * math.cos(a), .265, .158 * math.sin(a) - .01) for a in np.linspace(0, 2 * math.pi, 25)]
    tube(mat, ring, .0095, 7, caps=False)


def table(w=1.30, d=.92, top=.735, seed=0, legs='walnut'):
    """A dining table with its checked cloth; the cloth's top is at `top`."""
    box(legs, w - .02, .03, d - .02, 0, top - .02, 0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(legs, .062, top - .035, .062, sx * (w / 2 - .06), (top - .035) / 2, sz * (d / 2 - .06), .006)
    for sz in (-1, 1):
        box(legs, w - .18, .08, .022, 0, top - .08, sz * (d / 2 - .06))
    for sx in (-1, 1):
        box(legs, .022, .08, d - .18, sx * (w / 2 - .06), top - .08, 0)
    cloth('gingham', 0, top, 0, w, d, .25, seed)


def window(w, y0, y1, z, face=1, post=.075, cols=1, rows=1, mat='cream', glass='glass', deep=.10, sill=.0, small=.035):
    """A frame in an opening w wide, centred on x = 0; z = middle of the frame."""
    h = y1 - y0
    for s in (-1, 1):
        box(mat, post, h, deep, s * (w / 2 - post / 2), (y0 + y1) / 2, z)
    for yy in (y0 + post / 2, y1 - post / 2):
        box(mat, w - 2 * post, post, deep, 0, yy, z)
    iw, ih = w - 2 * post, h - 2 * post
    for c in range(1, cols):
        box(mat, small * 1.5, ih, deep * .7, -iw / 2 + iw * c / cols, (y0 + y1) / 2, z)
    for r in range(1, rows):
        box(mat, iw, small, deep * .6, 0, y0 + post + ih * (1 - .62) * r + ih * .24, z)
    if glass:
        quad(glass, (-iw / 2, y0 + post, z), (iw / 2, y0 + post, z), (iw / 2, y1 - post, z), (-iw / 2, y1 - post, z))
    if sill:
        box(mat, w + .04, .045, sill, 0, y0 - .02, z + face * (deep / 2 + sill / 2 - .03))


def panel_door(mat, w, h, thick=.042, hinge=0, panels=((.10, .36), (.44, .92)), glass=None, frame=.105, metal='iron', handle=None):
    """A leaf from x = 0 to x = w, standing on y = 0. panels are parts of the height; glass names the panels that are glazed."""
    glass = glass or {}
    edges = [0.0] + [q for pq in panels for q in pq] + [1.0]
    for s in (0, 1):
        box(mat, frame, h, thick, frame / 2 if s == 0 else w - frame / 2, h / 2, 0)
    for i in range(0, len(edges), 2):
        a, b = edges[i] * h, edges[i + 1] * h
        box(mat, w - 2 * frame, b - a, thick * .98, w / 2, (a + b) / 2, 0)
    for k, (a, b) in enumerate(panels):
        iw, ih, yy = w - 2 * frame, (b - a) * h, (a + b) / 2 * h
        if k in glass:
            quad(glass[k], (frame, a * h, 0), (w - frame, a * h, 0), (w - frame, b * h, 0), (frame, b * h, 0))
        else:
            box(mat, iw, ih, thick * .35, w / 2, yy, 0)
            box(mat, iw - .09, ih - .09, thick * .66, w / 2, yy, 0, .012)
        for s in (-1, 1):
            for q in (a * h + .009, b * h - .009):
                box(mat, iw, .018, .010, w / 2, q, s * thick * .42)
            for q in (frame + .009, w - frame - .009):
                box(mat, .018, ih, .010, q, yy, s * thick * .42)
    hx = w - .055 if handle is None else handle
    for s in (-1, 1):
        box(metal, .038, .20, .006, hx, 1.00, s * (thick / 2 + .003), .002)
        tube(metal, [(hx, 1.03, s * thick / 2), (hx, 1.03, s * (thick / 2 + .048))], .0085, 8)
        tube(metal, bend([(hx, 1.03, s * (thick / 2 + .045)), (hx - .05, 1.032, s * (thick / 2 + .048)), (hx - .115, 1.022, s * (thick / 2 + .044))], 3), .0085, 8)


def casing(mat, w, h, z, face=1, wide=.10, deep=.03):
    """Trim round an opening w by h that stands on the floor, on the wall plane z."""
    zz = z + face * deep / 2
    for s in (-1, 1):
        box(mat, wide, h + wide, deep, s * (w / 2 + wide / 2), (h + wide) / 2, zz)
    box(mat, w, wide, deep, 0, h + wide / 2, zz)
    box(mat, w + wide * 2 + .03, .022, deep + .02, 0, h + wide + .008, zz)


def globe(x, y, z, top, mat='globe_lit', r=.115):
    lathe('iron', [(.055, top - .030), (.055, top - .012), (.03, top)], x, 0, z, 16)
    tube('iron', [(x, top - .02, z), (x, y + r + .035, z)], .009, 8)
    lathe('iron', [(.034, y + r - .012), (.044, y + r + .008), (.030, y + r + .035), (.012, y + r + .055)], x, 0, z, 16)
    ball = [(r * math.sin(a), y - r * math.cos(a)) for a in np.linspace(0.02, math.pi - .28, 15)]
    # A lamp stands inside it, so it must not throw a shadow
    here = _part
    part('Glow')
    lathe(mat, ball, x, 0, z, 24)
    part(here)


def tube_light(length=1.2, mat='tube_lit'):
    """Hangs under y = 0, along x."""
    box('white', length + .06, .045, .085, 0, -.022, 0, .008)
    for s in (-1, 1):
        box('white', .025, .05, .045, s * (length / 2 + .01), -.06, 0)
    tube(mat, [(-length / 2, -.072, 0), (length / 2, -.072, 0)], .013, 10)


def picture(mat, w, h, wide=.035, frame='brown'):
    """Hangs on z = 0, facing +z, middle at the current place."""
    for s in (-1, 1):
        box(frame, w + 2 * wide, wide, .024, 0, s * (h / 2 + wide / 2), .014)
        box(frame, wide, h, .024, s * (w / 2 + wide / 2), 0, .014)
    quad(mat, (-w / 2, -h / 2, .010), (w / 2, -h / 2, .010), (w / 2, h / 2, .010), (-w / 2, h / 2, .010))


def sign_board(mat, w, h, frame='iron', deep=.05):
    box(mat, w, h, deep, 0, 0, deep / 2)
    for s in (-1, 1):
        box(frame, w + .06, .045, deep + .025, 0, s * h / 2, deep / 2 + .008, .008)
        box(frame, .045, h, deep + .025, s * (w / 2 + .008), 0, deep / 2 + .008, .008)
    for sx in (-1, 1):
        for sy in (-1, 1):
            lathe_z('iron', .014, .012, sx * (w / 2 - .06), sy * (h / 2 - .06), deep)


def lathe_z(mat, r, deep, x, y, z, sides=12):
    """A short round stud or disc sticking out along z."""
    tube(mat, [(x, y, z), (x, y, z + deep)], r, sides)


def pipe(mat, path, r=.05, clips=True):
    tube(mat, path, r, 12)
