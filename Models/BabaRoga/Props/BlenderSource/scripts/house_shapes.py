"""Shapes shared by the Baba Roga house props, and the common build / bake / preview steps.
The build scripts are run as:  blender -b --python <script> -- <Props folder> [names...]"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import house_art
import propkit
from propkit import IRON, ROPE, WOOD, basis

ARGS = sys.argv[sys.argv.index("--") + 1:]
ROOT = ARGS[0]
ONLY = set(ARGS[1:])
SRC = os.path.join(ROOT, "BlenderSource")
TEX = os.path.join(SRC, "textures")
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
TAU = 2 * math.pi


def build(builders):
    """Run the builders named on the command line, or all of them."""
    os.makedirs(os.path.join(SRC, "renders"), exist_ok=True)
    house_art.make_all(TEX)
    for key, fn in builders.items():
        if not ONLY or key in ONLY:
            fn()
    print("BUILD_DONE")


def finish(kit, name, parts, size, views, origins=None, extras=(), poses=()):
    """views: [(suffix, camera, target)]; poses: [(suffix, {node: (axis, angle)}, camera, target)]."""
    origins = origins or {}
    objs = [kit.finish_part(p, origins.get(p.name, (0, 0, 0))) for p in parts]
    glass = [kit.finish_extra(p, mats, origins.get(p.name, (0, 0, 0))) for p, mats in extras]
    propkit.save_blend(os.path.join(SRC, f"{name}.blend"))
    kit.bake_and_export(objs, name, size, os.path.join(ROOT, f"{name}.glb"), os.path.join(TEX, "baked"), ao_samples=48 if kit.tone_size else 96, extras=glass)
    propkit.save_blend(os.path.join(SRC, f"{name}_Game.blend"))
    shots = os.path.join(SRC, "renders")
    for suffix, cam, target in views:
        kit.preview([*objs, *glass], os.path.join(shots, f"{name}_{suffix}.png"), cam, target)
    for suffix, turns, cam, target in poses:
        for node, (axis, angle) in turns.items():
            o = bpy.data.objects[node]
            o.rotation_euler = (propkit.GODOT_TO_BLENDER @ Matrix.Rotation(angle, 4, axis) @ propkit.GODOT_TO_BLENDER.inverted()).to_euler()
        kit.preview([*objs, *glass], os.path.join(shots, f"{name}_{suffix}.png"), cam, target)
        for node in turns:
            bpy.data.objects[node].rotation_euler = (0, 0, 0)
    tris = sum(len(p.vertices) - 2 for o in [*objs, *glass] for p in o.data.polygons)
    print("BUILT", name, tris, "triangles")


def eyes(xs, ys, zs):
    """Grid of places a player can look from."""
    return [(x, y, z) for x in xs for y in ys for z in zs]


def box(kit, part, size, centre, kind=WOOD, bevel=0.004, loose=True):
    """Axis-aligned board: longest side gets the grain."""
    sx, sy, sz = size
    c = Vector(centre)
    dims = sorted(((sx, X), (sy, Y), (sz, Z)), key=lambda d: -d[0])
    (L, ld), (W, wd), (T, td) = dims
    m = basis(ld, wd, c)
    if kind == IRON:
        kit.iron(part, L, W, T, m)
    else:
        kit.plank(part, L, W, T, m, bevel=bevel, rng_jitter=loose)


def boards(kit, part, size, centre, count, across, gap=0.0015, bevel=0.003, stagger=0.0, loose=True):
    """A wide panel made of `count` narrower boards side by side along axis `across` (0/1/2)."""
    size, c = list(size), Vector(centre)
    total = size[across]
    cuts = [kit.rng.uniform(0.85, 1.15) for _ in range(count)]
    k = total / sum(cuts)
    at = -total / 2
    thin = min(range(3), key=lambda i: size[i])
    for i, w in enumerate(cuts):
        w *= k
        s = list(size)
        s[across] = w - gap
        p = c.copy()
        p[across] += at + w / 2
        p[thin] += stagger * (1 if i % 2 else -1)
        box(kit, part, s, p, bevel=bevel, loose=loose)
        at += w


class Sheet:
    """Hand-wound faces with their own UVs and kinds: cloth, panels, carvings, mouldings."""

    def __init__(self):
        self.bm = bmesh.new()
        self.info = {}
        self.inside = set()

    def v(self, co):
        return self.bm.verts.new(co)

    def f(self, verts, uvs, kind):
        vs, us = [], []
        for v, u in zip(verts, uvs):  # collapse repeated corners into triangles
            if v not in vs:
                vs.append(v)
                us.append(u)
        if len(vs) < 3:
            return
        self.info[self.bm.faces.new(vs)] = (dict(zip(vs, us)), kind)

    def grid(self, rows, uvs, kind, flip=False):
        """rows[i][j] vertices, uvs[i][j]; kind = value or fn(i, j)."""
        for i in range(len(rows) - 1):
            for j in range(len(rows[i]) - 1):
                q = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
                if flip:
                    q.reverse()
                self.f([rows[a][b] for a, b in q], [uvs[a][b] for a, b in q], kind(i, j) if callable(kind) else kind)

    def lining(self, t, back=None):
        """Give an open sheet an inner side, t thick, so it is solid from both sides.
        back: another picture kind for the inner side, mirrored so it reads the right way round."""
        self.bm.normal_update()
        faces = list(self.bm.faces)
        rim = [(e, e.link_faces[0]) for e in self.bm.edges if len(e.link_faces) == 1]
        inner = {v: self.bm.verts.new(v.co - v.normal * t) for v in list(self.bm.verts)}
        for f in faces:
            uv, kind = self.info[f]
            # same first corner, so both sides are cut along the same diagonal and never cross
            face = self.bm.faces.new([inner[v] for v in (f.verts[0], *reversed(f.verts[1:]))])
            self.info[face] = ({inner[v]: (1 - uv[v][0], uv[v][1]) if back else uv[v] for v in f.verts}, back or kind)
            if not back:
                self.inside.add(face)
        for e, f in rim:
            loop = next(l for l in f.loops if l.edge is e)
            a, b = loop.vert, loop.link_loop_next.vert
            uv, kind = self.info[f]
            self.info[self.bm.faces.new((b, a, inner[a], inner[b]))] = ({a: uv[a], b: uv[b], inner[a]: uv[a], inner[b]: uv[b]}, kind)

    def commit(self, kit, part, matrix=None, tint=None, tint_fn=None):
        kit._add_faces(part, self.bm, matrix or Matrix.Identity(4), lambda f: self.info[f][1],
                       lambda f: [self.info[f][0][l.vert] for l in f.loops], tint_fn, tint, recalc=False,
                       texel_fn=lambda f: 0.35 if f in self.inside else 1.0)


def oval(a, b, y, n=2.8, count=64):
    """Ring for loft(): a rounded rectangle (superellipse) with half sizes a (x) and b (z)."""
    out = []
    for j in range(count):
        c, s = math.cos(TAU * j / count), math.sin(TAU * j / count)
        out.append(Vector((a * math.copysign(abs(c) ** (2 / n), c), y, b * math.copysign(abs(s) ** (2 / n), s))))
    return out


def loft(kit, part, rings, kinds, caps=(None, None), matrix=None, tint_fn=None, tint=None, uv=1.0):
    """Skin stretched over closed rings of points, all counted from +x towards +z, first to last.
    kinds: one kind, or one per step. caps: kinds of the flat lids on the first and last ring.
    Going up the skin faces outwards, going down again it faces inwards, so a hollow lid is one loft."""
    tmp = bmesh.new()
    rows = [[tmp.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    run, way = [0.0], [0.0]
    widest = max(rings, key=lambda ring: sum((a - b).length for a, b in zip(ring, ring[1:])))
    for j in range(n):
        run.append(run[-1] + (widest[(j + 1) % n] - widest[j]).length)
    for a, b in zip(rings, rings[1:]):
        way.append(way[-1] + sum((q - p).length for p, q in zip(a, b)) / n)
    u0, v0 = kit.rng.random(), kit.rng.random()
    info = {}
    for i, (lo, hi) in enumerate(zip(rows, rows[1:])):
        upright = sum(abs(q.y - p.y) for p, q in zip(rings[i], rings[i + 1])) > sum(math.hypot(q.x - p.x, q.z - p.z) for p, q in zip(rings[i], rings[i + 1]))
        for j in range(n):
            k = (j + 1) % n
            f = tmp.faces.new((lo[j], hi[j], hi[k], lo[k]))
            info[f] = (kinds[i] if isinstance(kinds, (list, tuple)) else kinds, [(run[j], way[i]), (run[j], way[i + 1]), (run[j + 1], way[i + 1]), (run[j + 1], way[i])], upright)
    for row, kind, flip in ((rows[0], caps[0], False), (rows[-1], caps[1], True)):
        if kind:
            f = tmp.faces.new(list(reversed(row)) if flip else row)
            info[f] = (kind, [(v.co.x, v.co.z) for v in f.verts], False)
    kit._add_faces(part, tmp, matrix or Matrix.Identity(4), lambda f: info[f][0], lambda f: [(u0 + u * uv, v0 + v * uv) for u, v in info[f][1]],
                   tint_fn, tint, recalc=False, flat_fn=lambda f: info[f][1] if info[f][2] else None)


def prism(kit, part, outline, thick, m, kind, bevel=0.002, segments=2, tint=None):
    """Plate cut out along an outline of local (x, y) points (counter-clockwise), with eased edges."""
    tmp = bmesh.new()
    front = [tmp.verts.new((x, y, thick / 2)) for x, y in outline]
    back = [tmp.verts.new((x, y, -thick / 2)) for x, y in outline]
    tmp.faces.new(front)
    tmp.faces.new(back[::-1])
    for j in range(len(outline)):
        k = (j + 1) % len(outline)
        tmp.faces.new((front[j], back[j], back[k], front[k]))
    tmp.normal_update()
    edges = [e for e in tmp.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.5]
    bmesh.ops.bevel(tmp, geom=edges, offset=bevel, segments=segments, profile=0.5, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    u0, v0 = kit.rng.random(), kit.rng.random()

    def uv(f):
        drop = max(range(3), key=lambda i: abs(f.normal[i]))
        a, b = [i for i in range(3) if i != drop]
        return [(u0 + l.vert.co[a], v0 + l.vert.co[b]) for l in f.loops]

    kit._add_faces(part, tmp, m, kind, uv, base_tint=tint, recalc=False)


def moulding(kit, part, path, y, profile):
    """Sweep a (out, up) profile along a level path of (x, z) points, mitred at the corners.
    Travelling along the path, `out` points to the left. Grain follows the path."""
    pts = [Vector(p) for p in path]
    dirs = [(b - a).normalized() for a, b in zip(pts, pts[1:])]
    outs = [Vector((-d.y, d.x)) for d in dirs]
    sh = Sheet()
    wood = kit.wood_frame()
    arc = [0.0]
    for a, b in zip(profile, profile[1:]):
        arc.append(arc[-1] + math.dist(a, b))
    run = [0.0]
    for a, b in zip(pts, pts[1:]):
        run.append(run[-1] + (b - a).length)
    rows, uvs = [], []
    for i, p in enumerate(pts):
        n0, n1 = outs[max(i - 1, 0)], outs[min(i, len(outs) - 1)]
        m = (n0 + n1) / (1 + n0.dot(n1))
        rows.append([sh.v((p.x + m.x * o, y + h, p.y + m.y * o)) for o, h in profile])
        uvs.append([(a - arc[-1] / 2, run[i]) for a in arc])
    # each straight run gets its own corner UVs so the mitres do not smear
    for i in range(len(rows) - 1):
        shift = 0.69 * i
        sh.grid([rows[i], rows[i + 1]], [[wood(u, v + shift) for u, v in uvs[i]], [wood(u, v + shift) for u, v in uvs[i + 1]]], WOOD, flip=True)
    for row, flip in ((rows[0], True), (rows[-1], False)):
        q = list(row) if not flip else list(reversed(row))
        sh.f(q, [wood(v.co.x + v.co.z, v.co.y) for v in q], WOOD)
    sh.commit(kit, part)


def raised_panel(kit, part, w, h, rise, slope, m):
    """Fielded door panel: a sloped border climbing to a flat field. Local x, y in the panel, +z out."""
    sh = Sheet()
    wood = kit.wood_frame()
    rings = [(0.0, 0.0), (0.004, 0.0015), (slope, rise * 0.72), (slope + 0.002, rise), (slope + 0.012, rise)]
    loops = []
    for inset, z in rings:
        a, b = w / 2 - inset, h / 2 - inset
        loops.append([sh.v((x, y, z)) for x, y in ((-a, -b), (a, -b), (a, b), (-a, b))])
    uv = lambda v: wood(v.co.x, v.co.y)
    for o, i in zip(loops, loops[1:]):
        for j in range(4):
            q = (o[j], o[(j + 1) % 4], i[(j + 1) % 4], i[j])
            sh.f(q, [uv(v) for v in q], WOOD)
    sh.f(loops[-1], [uv(v) for v in loops[-1]], WOOD)
    sh.commit(kit, part, m)


def rosette(kit, part, r, height, m, kind=WOOD):
    """Six-petal compass rosette, the old protective mark carved on Balkan chests and beams."""
    wood = kit.wood_frame()
    tint = kit._tint(WOOD)

    def lens(sh, start, end, width, top):
        a, b = Vector((*start, 0.0)), Vector((*end, 0.0))
        d = b - a
        side = Vector((-d.y, d.x, 0)).normalized()
        n = 10
        left, mid, right = [], [], []
        for i in range(n + 1):
            t = i / n
            half = width * (math.sqrt(1 - (t - 0.5) ** 2) - math.sqrt(0.75)) / (1 - math.sqrt(0.75))
            c = a + d * t
            if i in (0, n):
                v = sh.v(c)
                left.append(v), mid.append(v), right.append(v)
                continue
            left.append(sh.v(c + side * half - Vector((0, 0, 0.001))))
            mid.append(sh.v(c + Vector((0, 0, top * (half / width) ** 0.7))))
            right.append(sh.v(c - side * half - Vector((0, 0, 0.001))))
        uv = lambda v: wood(v.co.x, v.co.y)
        for i in range(n):
            for s0, s1 in ((right, mid), (mid, left)):
                q = (s0[i], s0[i + 1], s1[i + 1], s1[i])
                sh.f(q, [uv(v) for v in q], kind)

    sh = Sheet()
    for k in range(6):
        a = TAU * k / 6 + math.pi / 6
        tip = (r * math.cos(a), r * math.sin(a))
        lens(sh, (tip[0] * 0.04, tip[1] * 0.04), tip, r * 0.134, height)
        b = a + TAU / 6
        lens(sh, tip, (r * math.cos(b), r * math.sin(b)), r * 0.05, height * 0.6)
    sh.commit(kit, part, m, tint=tint)
    turn = m @ Matrix.Rotation(math.radians(90), 4, "X")  # lathe axis (+Y) onto the panel normal
    for rr, w in ((r * 1.07, 0.006), (r * 1.19, 0.0045)):
        prof = [(rr - w, -0.001), (rr - w * 0.5, height * 0.8), (rr + w * 0.5, height * 0.8), (rr + w, -0.001)]
        kit.lathe(part, (0, 0, 0), prof[::-1], kind, 48, matrix=turn, uv=0.45, tint=tint)


def dome(kit, part, at, normal, r, height, kind, segments=12):
    """Small round head: buttons, knobs of wax, chips in enamel."""
    n = Vector(normal).normalized()
    m = Y.rotation_difference(n).to_matrix().to_4x4()
    prof = [(r * math.cos(a), height * math.sin(a)) for a in (0.0, 0.5, 1.0)] + [(0.0, height)]
    kit.lathe(part, at, prof, kind, segments, matrix=m, cap=True)


def radius_at(profile, h):
    """Widest radius of a (r, h) profile at height h."""
    best = 0.0
    for (r0, h0), (r1, h1) in zip(profile, profile[1:]):
        if min(h0, h1) - 1e-6 <= h <= max(h0, h1) + 1e-6 and abs(h1 - h0) > 1e-6:
            best = max(best, r0 + (r1 - r0) * (h - h0) / (h1 - h0))
    return best


def blob(kit, part, at, size, kind, seed=0.0):
    """Little irregular lump: crumbs."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=1, radius=1.0)
    for v in tmp.verts:
        k = 1 + 0.35 * kit._noise3(v.co, 1.7, seed)
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) * k
    for f in tmp.faces:
        f.smooth = True
    off = (kit.rng.random(), kit.rng.random())
    kit._add_faces(part, tmp, Matrix.Translation(Vector(at)), kind, lambda f: [(off[0] + l.vert.co.x + l.vert.co.z * 0.6, off[1] + l.vert.co.y + l.vert.co.z * 0.4) for l in f.loops],
                   flat_fn=lambda f: [(l.vert.co.x + (9.0 if f.normal.y < 0 else 0.0), l.vert.co.z) for l in f.loops])


def ball(r, squash=1.0, dimple=0.0, steps=8):
    """(radius, height) profile of a ball standing on height 0; dimple sinks its top (cherry)."""
    out = []
    for i in range(steps + 1):
        a = -math.pi / 2 + math.pi * i / steps
        h = r * squash * (1 + math.sin(a))
        if i == steps:
            h -= dimple
        out.append((0.0 if i in (0, steps) else r * math.cos(a), h))
    return out


def hang_tag(kit, part, place, string, tilt, kind, rect=(1, 0, 0, 1), size=(0.066, 0.044)):
    """Paper tag on a short string, facing -z. place = the bottle's own space, string = its
    points from the neck to the tag, tilt = how far the shoulder under the tag leans back."""
    kit.tube(part, [place @ p for p in string], 0.0014, ROPE, segments=4)
    m = place @ Matrix.Translation(string[-1] + Vector((0.0, -0.001, 0.001))) @ Matrix.Rotation(0.16, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
    (w, h), (u0, v0, u1, v1) = size, rect
    sheet = Sheet()
    rows, uvs = [], []
    for i in range(4):
        t = i / 3
        rows.append([sheet.v(((s - 0.5) * w, -h * t, -0.004 * math.sin(math.pi * s) * t)) for s in (0, .25, .5, .75, 1)])
        uvs.append([(u0 + (u1 - u0) * s, v1 + (v0 - v1) * t) for s in (0, .25, .5, .75, 1)])
    sheet.grid(rows, uvs, kind)
    sheet.lining(0.0008)
    kit.texel = 3.0
    sheet.commit(kit, part, m, tint=(1, 1, 1, 1))
    kit.texel = 1.0


def bead(kit, part, at, normal, profile, kinds, segments=28):
    """Round charm or button lying on a surface; profile runs from its back to its middle."""
    m = Y.rotation_difference(Vector(normal).normalized()).to_matrix().to_4x4()
    kit.lathe(part, at, profile, kinds, segments, matrix=m)
