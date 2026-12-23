"""The stone hollow on the mountain where the offerings are laid (Items/mountain_eye_socket.tscn).
Run:  blender -b --python build_ritual_hollow.py -- <Props folder>
Origin = the scene's origin, y up. Two courses of worked blocks (r 1.37), eight flat stones on top of them
(y 0.53, the scene is placed at twice this size) with a hollow cut for each offering, and a raised mouth of eight carved stones round the bore."""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector, noise as mnoise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from house_shapes import TAU, TEX, X, Y, Z, build, finish
from propkit import WOOD, Kit

VOXEL = 0.012 if os.environ.get("PROPKIT_FAST") == "1" else 0.008
# offering -> (direction it lies in, size of the cut: across and along the radius; one size = round)
CUTS = {"lighter": (180, 0.31, 0.23), "salt": (270, 0.165, None), "card": (0, 0.46, 0.26), "photo": (90, 0.46, 0.26)}
AT, FLOOR, TOP = 1.05, 0.415, 0.530


def polar(r, a, y=0.0):
    return Vector((r * math.cos(a), y, r * math.sin(a)))


def mesh_object(bm):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("tool")
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("tool", mesh)
    bpy.context.scene.collection.objects.link(o)
    return o


def wedge(profile, a0, a1):
    """A length of a ring: profile is [(r, y)] going round, swept from angle a0 to a1."""
    bm = bmesh.new()
    n = max(3, round((a1 - a0) / 0.06))
    rows = [[bm.verts.new(polar(r, a0 + (a1 - a0) * i / n, y)) for r, y in profile] for i in range(n + 1)]
    m = len(profile)
    for p, q in zip(rows, rows[1:]):
        for j in range(m):
            bm.faces.new((p[j], p[(j + 1) % m], q[(j + 1) % m], q[j]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1][::-1])
    return mesh_object(bm)


def prism(points, y0, y1):
    bm = bmesh.new()
    low, high = ([bm.verts.new((x, y, z)) for x, z in points] for y in (y0, y1))
    for i in range(len(points)):
        j = (i + 1) % len(points)
        bm.faces.new((low[i], low[j], high[j], high[i]))
    bm.faces.new(low)
    bm.faces.new(high)
    return mesh_object(bm)


def tooth(a, r0, r1, half, y0, y1):
    """A sunk triangle with its point towards the middle: one of the teeth round the mouth."""
    bm = bmesh.new()
    side = Vector((-math.sin(a), 0, math.cos(a)))
    low, high = ([bm.verts.new(polar(r0, a, ya)), bm.verts.new(polar(r1, a, yb) + side * half), bm.verts.new(polar(r1, a, yb) - side * half)] for ya, yb in ((y0, y1), (0.7, 0.7)))
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((low[i], low[j], high[j], high[i]))
    bm.faces.new(low)
    bm.faces.new(high)
    return mesh_object(bm)


def chip(at, size, seed):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=size)
    for v in bm.verts:
        v.co = Vector(at) + v.co * (1 + 0.45 * mnoise.noise(v.co / size * 1.3 + X * seed))
    return mesh_object(bm)


def apply(o):
    mesh = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = mesh


def worked(kit, part, o, cuts, faces, rough=0.004, soften=4, tint=None, shade=None, frame=None, keep=None):
    """Cuts the stone, wears its edges round, roughens it and adds it to the part with at most `faces` triangles.
    keep(co) -> 0..1: how much of the roughness a place gets."""
    rng = kit.rng
    for tool in cuts:
        m = o.modifiers.new("cut", "BOOLEAN")
        m.operation, m.solver, m.object = "DIFFERENCE", "MANIFOLD", tool
    m = o.modifiers.new("remesh", "REMESH")
    m.mode, m.voxel_size = "VOXEL", VOXEL
    m = o.modifiers.new("soft", "SMOOTH")
    m.factor, m.iterations = 0.5, soften
    apply(o)
    for tool in cuts:
        bpy.data.objects.remove(tool)
    seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
    moves = []
    for v in o.data.vertices:
        p = v.co
        big = mnoise.noise(p * 3.2 + seed)
        mid = mnoise.fractal(p * 11 + seed, 0.8, 2.0, 3)
        pits = max(0.0, mnoise.noise(p * 26 + seed) - 0.28)
        k = keep(p) if keep else 1.0
        moves.append(p + v.normal * (rough * (1.5 * big + 0.8 * mid - 4.0 * pits) * k))
    for v, p in zip(o.data.vertices, moves):
        v.co = p
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    assert tris > 500, "a cut has eaten the stone"
    m = o.modifiers.new("less", "DECIMATE")
    m.ratio = min(1.0, faces / tris)
    apply(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bpy.data.objects.remove(o)
    frame = (frame or Matrix.Identity(4)).to_3x3()
    back = frame.inverted()
    turn, u0, v0, k = rng.choice((0, 1)), rng.random(), rng.random(), kit.wood_tiles
    bm.normal_update()

    def uv(f):
        n = back @ f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        a, b = [(2, 1), (0, 2), (0, 1)][ax]
        a, b = (b, a) if turn else (a, b)
        q = [back @ l.vert.co for l in f.loops]
        return [(u0 + ax * 0.37 + p[a] * k, v0 + ax * 0.21 + p[b] * k) for p in q]
    q = rng.uniform(0.80, 1.12)
    kit._add_faces(part, bm, Matrix.Identity(4), WOOD, uv, shade, tint or (q * rng.uniform(0.97, 1.05), q, q * rng.uniform(0.92, 1.03), 1))


def block(kit, part, r0, r1, y0, y1, a0, a1, cuts=(), faces=600, **k):
    e = 0.012
    ring = [(r0, y0), (r1 - e, y0), (r1, y0 + e), (r1, y1 - e), (r1 - e, y1), (r0, y1)]
    m = (a0 + a1) / 2
    frame = Matrix((( -math.sin(m), 0, math.cos(m)), (0, 1, 0), (math.cos(m), 0, math.sin(m)))).transposed().to_4x4()
    worked(kit, part, wedge(ring, a0, a1), list(cuts), faces, frame=frame, **k)


def moss(kit, part, spots, size):
    """One cushion of moss grown together over a few places."""
    rng = kit.rng
    bm = bmesh.new()
    for at in spots:
        for _ in range(3):
            c = Vector(at) + Vector([rng.uniform(-0.8, 0.8) * size for _ in range(3)]) * 0.9
            r = size * rng.uniform(0.55, 1.0)
            bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0, matrix=Matrix.Translation(c) @ Matrix.Diagonal((r, r * 0.62, r, 1)))
    o = mesh_object(bm)
    m = o.modifiers.new("remesh", "REMESH")
    m.mode, m.voxel_size = "VOXEL", 0.007
    m = o.modifiers.new("soft", "SMOOTH")
    m.factor, m.iterations = 0.5, 2
    apply(o)
    seed = Vector((rng.uniform(0, 90), 0, 0))
    for v, p in zip(o.data.vertices, [v.co + v.normal * (size * 0.22 * mnoise.noise(v.co * 42 + seed)) for v in o.data.vertices]):
        v.co = p
    m = o.modifiers.new("less", "DECIMATE")
    m.ratio = min(1.0, (110 + 50 * len(spots)) / sum(len(p.vertices) - 2 for p in o.data.polygons))
    apply(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bpy.data.objects.remove(o)
    k = rng.uniform(0.75, 1.15)
    kit._add_faces(part, bm, Matrix.Identity(4), "moss", lambda f: [(l.vert.co.x + l.vert.co.y, l.vert.co.z) for l in f.loops], None, (k * rng.uniform(0.9, 1.2), k, k * 0.9, 1))


def build_ritual_hollow():
    name = "RitualHollow"
    kit = Kit(TEX, seed=641, wood_tint=(1.12, 1.30, 1.36), dust=0.0, wear=0.0, weighted=True)
    kit.wood_set, kit.wood_tiles, kit.tone_size, kit.half_maps = "lichen_rock", 1.1, 2048, True
    kit.ao_distance, kit.floor = 0.22, (0.05, 0.05, 0.045)
    kit.register("moss", (0.010, 0.013, 0.005), (0.062, 0.070, 0.022), scale=95.0, rough=0.98, bump=2.2)
    rng = kit.rng
    part = kit.new_part(name)
    dirt = lambda p: 0.50 + 0.50 * min(1.0, max(0.0, (p.y + 0.10) / 0.30))
    # two courses of blocks
    for c, (y0, y1, count) in enumerate(((-0.13, 0.135, 11), (0.135, 0.365, 13))):
        at = [TAU * (i + 0.5 * c + rng.uniform(-0.16, 0.16)) / count for i in range(count)]
        for a, b in zip(at, at[1:] + [at[0] + TAU]):
            out = 1.355 + rng.uniform(-0.022, 0.012)
            cuts = [chip(polar(out + 0.01, rng.choice((a, b)) + rng.uniform(-0.05, 0.05), rng.choice((y0, y1))), rng.uniform(0.03, 0.065), rng.random() * 9) for _ in range(rng.randrange(1, 3))]
            block(kit, part, 1.10, out, y0 + 0.004, y1 - 0.003, a + 0.0045, b - 0.0045, cuts, 420, rough=0.007, soften=5, shade=dirt)
    # the flat stones, each one that holds an offering cut through to a darker floor
    for i in range(8):
        a = i * TAU / 8
        lean = rng.uniform(-0.02, 0.02)
        a0, a1 = a - TAU / 16 + 0.0055, a + TAU / 16 - 0.0055
        cuts, faces = [], 1000
        for key, (deg, w, d) in CUTS.items():
            if round(deg / 45) % 8 != i:
                continue
            c, out, side = polar(AT, a), polar(1, a), Vector((-math.sin(a), 0, math.cos(a)))
            if d:
                pts = [c + side * (w / 2 * s) + out * (d / 2 * t) for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            else:
                pts = [c + polar(w, TAU * k / 28) for k in range(28)]
            cuts.append(prism([(p.x, p.z) for p in pts], FLOOR, TOP + 0.1))
            faces = 1700
        if not cuts:  # a chipped corner here and there on the plain ones
            for _ in range(2):
                cuts.append(chip(polar(1.385, a + rng.uniform(-0.36, 0.36), TOP + 0.01), rng.uniform(0.04, 0.08), rng.random() * 9))
        # a groove that runs round the whole top
        cuts.append(wedge([(0.832, TOP - 0.022), (0.856, TOP - 0.022), (0.862, TOP + 0.02), (0.826, TOP + 0.02)], a0 - 0.02, a1 + 0.02))

        def floor_shade(p):
            low = min(1.0, max(0.0, (TOP - 0.010 - p.y) / 0.09)) if 0.80 < math.hypot(p.x, p.z) < 1.30 else 0.0
            groove = min(1.0, max(0.0, (TOP - 0.007 - p.y) / 0.012)) if 0.815 < math.hypot(p.x, p.z) < 0.873 and p.y > 0.49 else 0.0
            return 1 - max(0.66 * low, 0.50 * groove)
        block(kit, part, 0.74, 1.385 + lean, 0.365, TOP, a0, a1, cuts, faces, rough=0.0030, soften=3, shade=floor_shade)
    # the mouth: raised stones with teeth, going down into the dark
    ring = [(0.592, 0.12), (0.700, 0.12), (0.782, 0.40), (0.782, 0.545), (0.752, 0.572), (0.665, 0.606), (0.625, 0.604), (0.600, 0.580), (0.592, 0.55)]

    def deep(p):
        """Darker down the bore and in the carved teeth."""
        r = math.hypot(p.x, p.z)
        if r < 0.63:
            return 0.34 + 0.66 * min(1.0, max(0.0, (p.y - 0.18) / 0.34))
        skin = 0.606 - max(0.0, r - 0.665) * 0.39 if r < 0.752 else 0.572 - (r - 0.752) * 0.9
        return 1.12 - 0.72 * min(1.0, max(0.0, (skin - 0.008 - p.y) / 0.018)) if p.y > 0.45 else 0.7
    for i in range(4):  # what shows in the joints between them, so that no light comes through
        worked(kit, part, wedge([(0.622, 0.14), (0.690, 0.14), (0.735, 0.40), (0.735, 0.53), (0.690, 0.565), (0.622, 0.565)], TAU * i / 4 - 0.01, TAU * (i + 1) / 4 + 0.01), [], 260, rough=0.002, shade=lambda p: 0.30)
    for i in range(8):
        a0, a1 = TAU * (i + 0.5) / 8 + 0.006, TAU * (i + 1.5) / 8 - 0.006
        cuts = [tooth(a0 + (a1 - a0) * (j + 0.5) / 3, 0.638, 0.84, 0.105, 0.590, 0.470) for j in range(3)]
        m = (a0 + a1) / 2
        frame = Matrix(((-math.sin(m), 0, math.cos(m)), (0, 1, 0), (math.cos(m), 0, math.sin(m)))).transposed().to_4x4()
        worked(kit, part, wedge(ring, a0, a1), cuts, 1500, rough=0.0022, soften=2, shade=deep, frame=frame, tint=(0.80, 0.80, 0.82, 1), keep=lambda p: 0.3 if math.hypot(p.x, p.z) < 0.62 else 1.0)
    # rough stones set on the joints between the offerings, leaning in towards the mouth
    for i in range(8):
        a = TAU * (i + 0.5) / 8 + rng.uniform(-0.03, 0.03)
        high, wide = (0.20 if i % 2 else 0.12) * rng.uniform(0.9, 1.15), rng.uniform(0.085, 0.105)
        foot, lean = polar(0.915, a, 0.50), polar(-0.35 * high, a) + polar(rng.uniform(-0.2, 0.2) * high, a + TAU / 4)
        bm = bmesh.new()
        rows, bend, tip = [], [rng.uniform(0.75, 1.15) for _ in range(6)], rng.uniform(0, TAU)
        for t, s in ((0, 1.0), (0.55, 0.86), (0.86, 0.55), (1.0, 0.34)):
            rows.append([bm.verts.new(foot + lean * t + Y * (high * t + 0.055 * t * t * math.cos(TAU * k / 6 - tip)) + (Vector((-math.sin(a), 0, math.cos(a))) * math.cos(TAU * k / 6) * 1.25 + polar(1, a) * math.sin(TAU * k / 6) * 0.72) * wide * s * bend[k]) for k in range(6)])
        for p, q in zip(rows, rows[1:]):
            for k in range(6):
                bm.faces.new((p[k], p[(k + 1) % 6], q[(k + 1) % 6], q[k]))
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
        worked(kit, part, mesh_object(bm), [], 420, rough=0.008, soften=2, shade=lambda p: 0.72 + 0.28 * min(1, max(0, (p.y - 0.52) / 0.10)))
    # moss: along the joints, round the feet of the stones, over the edge
    for i in range(8):
        a = TAU * (i + 0.5) / 8
        for _ in range(2):
            r = rng.uniform(1.0, 1.33)
            moss(kit, part, [polar(r + d, a + rng.uniform(-0.012, 0.012), TOP) for d in (-0.055, -0.018, 0.018, 0.055)], rng.uniform(0.026, 0.040))
        side = rng.choice((-1, 1)) * 0.11
        moss(kit, part, [polar(0.90 + rng.uniform(-0.02, 0.05), a + side * k, TOP) for k in (0.8, 1.0, 1.25)], rng.uniform(0.030, 0.045))
    for _ in range(15):
        a, y = rng.uniform(0, TAU), rng.choice((0.365, 0.135, 0.365, TOP - 0.012))
        r = 1.352 if y < 0.5 else 1.372
        moss(kit, part, [polar(r, a + k * 0.036, y + rng.uniform(-0.016, 0.004)) for k in range(rng.randrange(3, 7))], rng.uniform(0.026, 0.044))
    finish(kit, name, [part], 1024, [("top", (0.4, 2.3, 2.5), (0, 0.35, 0)), ("side", (2.6, 0.9, 1.7), (0, 0.25, 0)), ("close", (0.9, 1.15, 1.55), (0.25, 0.45, 0.6)), ("mouth", (0.0, 1.35, 1.0), (0.0, 0.45, 0.0))])


BUILDERS = {"RitualHollow": build_ritual_hollow}

if __name__ == "__main__":
    build(BUILDERS)
