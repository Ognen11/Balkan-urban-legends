"""Everything around the dead patient that is not cloth or skin, and the way up to the roof.
Run:  blender -b --factory-startup -P build_room.py -- <PatientPieces folder> <work folder> <furniture|scatter|curtains|climb|pieces>
furniture = bed frame, lamp, drip, trolley, stool, bucket, medicine cabinet. scatter = syringes, pills, bottles.
climb = ladder, hatch, roof railing, wheelchair, one object each. The first three are in the room's own space: origin on the floor
in the middle of the room, +z the window side, +x the wall with the writing."""
import json
import math
import os
import sys
import types

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
OUT, WORK, STAGE = [os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:][:2]] + sys.argv[-1:]
PROPS = os.path.join(HERE, "../../../../BabaRoga/Props/BlenderSource")
os.environ["PROPKIT_CPU"] = "1"
sys.modules["house_art"] = types.ModuleType("house_art")  # draws labels nobody needs here, and wants PIL
sys.path.append(os.path.join(PROPS, "scripts"))
from house_shapes import TAU, X, Y, Z, prism  # noqa: E402
from propkit import GODOT_TO_BLENDER, IRON, Kit  # noqa: E402

TEX = os.path.join(PROPS, "textures")
BED = Vector((1.50, 0.52, -0.15))  # middle of the bed, on top of its frame


def new_kit(seed, wear=1.0):
    kit = Kit(TEX, seed=seed, wear=wear, weighted=True)
    kit.ao_distance = 0.35
    kit.register("enamel", (0.40, 0.42, 0.38), (0.56, 0.57, 0.51), scale=5.0, rough=0.38, bump=0.05)
    kit.register("steel", (0.20, 0.21, 0.21), (0.42, 0.43, 0.43), scale=9.0, rough=0.34, bump=0.05, metal=0.75)
    kit.register("rubber", (0.014, 0.013, 0.012), (0.045, 0.042, 0.038), scale=20.0, rough=0.85)
    kit.register("blood", (0.050, 0.004, 0.003), (0.13, 0.010, 0.007), scale=8.0, rough=0.22, bump=0.05)
    kit.register("grey_paint", (0.10, 0.115, 0.11), (0.17, 0.19, 0.18), scale=6.0, rough=0.5, bump=0.08)
    for kind in ("enamel", "grey_paint"):
        kit.wear_kinds.add(kind)
        kit.under[kind] = ((0.085, 0.036, 0.016), 0.88, 0.1)
    kit.wear_kinds.add("steel")
    kit.under["steel"] = ((0.11, 0.05, 0.022), 0.85, 0.1)
    return kit


def slab(kit, part, size, centre, kind, bevel=0.003, m=None):
    """Box with eased edges; size and centre in metres, m = where its own space sits."""
    w, h, d = size
    outline = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
    prism(kit, part, outline, d, (m or Matrix.Identity(4)) @ Matrix.Translation(Vector(centre)), kind, bevel=min(bevel, min(size) * 0.3), segments=1)


def pipe(kit, part, points, r, kind, m=None, segments=10, bend=0.0):
    """Tube through points; bend rounds the inner corners off."""
    p = [Vector(q) for q in points]
    if bend:
        soft = [p[0]]
        for a, b, c in zip(p, p[1:], p[2:]):
            u, v = (a - b).normalized(), (c - b).normalized()
            for t in np.linspace(0, 1, 6):
                soft.append((b + u * bend) * (1 - t) ** 2 + b * 2 * t * (1 - t) + (b + v * bend) * t ** 2)
        p = soft + [p[-1]]
    kit.tube(part, [(m or Matrix.Identity(4)) @ q for q in p], r, kind, segments=segments)


def wheel(kit, part, at, r, w, m=None, kind="rubber", axis="z"):
    turn = Matrix.Rotation(math.radians(90), 4, "X" if axis == "z" else "Z")
    prof = [(r * 0.35, -w / 2), (r * 0.86, -w / 2), (r, -w * 0.28), (r, w * 0.28), (r * 0.86, w / 2), (r * 0.35, w / 2)]
    kit.lathe(part, (0, 0, 0), prof[::-1] if axis == "z" else prof[::-1], [kind] * 5, 18, matrix=(m or Matrix.Identity(4)) @ Matrix.Translation(Vector(at)) @ turn)


def caster(kit, part, at, m=None):
    x, y, z = at
    wheel(kit, part, (x, 0.045, z), 0.045, 0.026, m)
    pipe(kit, part, [(x, 0.05, z - 0.021), (x, 0.10, z - 0.015), (x, 0.105, z + 0.015), (x, 0.05, z + 0.021)], 0.005, "steel", m, 6)
    pipe(kit, part, [(x, 0.10, z), (x, y, z)], 0.010, "steel", m, 8)


def bed(kit, part):
    m = Matrix.Translation((BED.x, 0, BED.z))
    top = BED.y
    for x, high, bars in ((1.03, 0.52, 7), (-1.03, 0.30, 7)):
        pipe(kit, part, [(x, 0.10, -0.45), (x, top + high, -0.45), (x, top + high, 0.45), (x, 0.10, 0.45)], 0.018, "enamel", m, 12, 0.11)
        pipe(kit, part, [(x, top - 0.05, -0.45), (x, top - 0.05, 0.45)], 0.013, "enamel", m)
        for k in range(bars):
            z = -0.45 + 0.9 * (k + 1) / (bars + 1)
            pipe(kit, part, [(x, top - 0.05, z), (x, top + high, z)], 0.0075, "enamel", m, 8)
        for z in (-0.45, 0.45):
            caster(kit, part, (x, 0.12, z), m)
    for z in (-0.42, 0.42):
        slab(kit, part, (2.06, 0.055, 0.006), (0, top - 0.035, z), "enamel", m=m)
        slab(kit, part, (2.06, 0.006, 0.045), (0, top - 0.010, z - math.copysign(0.02, z)), "enamel", m=m)
    for k in range(11):
        slab(kit, part, (0.035, 0.004, 0.84), (-0.95 + 0.19 * k, top - 0.006, 0), IRON, m=m)
    # a leather strap with a buckle hangs from the frame on the door side, torn through
    for x, long_ in ((0.10, 0.34), (-0.55, 0.22)):
        s = np.linspace(0, 1, 8)
        for a, b in zip(s, s[1:]):
            p, q = (Vector((x + 0.03 * math.sin(t * 3), top - 0.02 - long_ * t, -0.450 - 0.03 * math.sin(t * 4))) for t in (a, b))
            way = (q - p).normalized()
            frame = Matrix((X, way, X.cross(way))).transposed().to_4x4()
            slab(kit, part, (0.042, (q - p).length * 1.05, 0.004), (0, 0, 0), "leather", 0.001, m @ Matrix.Translation((p + q) / 2) @ frame)
        pipe(kit, part, [(x - 0.028 + 0.03 * math.sin(3), top - 0.03 - long_, -0.427), (x + 0.032, top - 0.03 - long_, -0.427), (x + 0.032, top - 0.075 - long_, -0.427), (x - 0.028, top - 0.075 - long_, -0.427), (x - 0.028, top - 0.034 - long_, -0.427)], 0.003, "steel", m, 6)


def drip(kit, part):
    """Stand with a blood bag; the hose runs to the inside of her elbow."""
    m = Matrix.Translation((2.18, 0, 0.55))
    for k in range(5):
        a = TAU * k / 5
        pipe(kit, part, [(0, 0.115, 0), (0.12 * math.cos(a), 0.105, 0.12 * math.sin(a)), (0.25 * math.cos(a), 0.075, 0.25 * math.sin(a))], 0.010, "enamel", m, 8)
        wheel(kit, part, (0.25 * math.cos(a), 0.030, 0.25 * math.sin(a)), 0.030, 0.02, m)
    pipe(kit, part, [(0, 0.09, 0), (0, 1.20, 0)], 0.014, "enamel", m)
    pipe(kit, part, [(0, 1.18, 0), (0.012, 1.92, 0.006)], 0.009, "steel", m)
    kit.lathe(part, (0, 1.17, 0), [(0.0, 0.05), (0.021, 0.05), (0.021, 0.0), (0.0, 0.0)][::-1], "steel", 12, matrix=m)
    for s in (-1, 1):
        pipe(kit, part, [(0.012, 1.91, 0.006), (0.09 * s, 1.93, 0), (0.125 * s, 1.95, 0), (0.135 * s, 1.93, 0), (0.125 * s, 1.915, 0)], 0.005, "steel", m, 6)
    # bag: a flat pillow, the lower half still full
    n, rows = 20, []
    at = Vector((-0.125, 1.90, 0))
    tmp = bmesh.new()
    for i in range(13):
        t = i / 12
        wide = 0.062 * min(1, (0.10 + 1.6 * math.sqrt(max(0, min(t, 1 - t)) * 1.2)))
        deep = 0.006 + 0.017 * math.sin(math.pi * min(1, t * 1.15)) * (0.45 + 0.55 * t)
        rows.append([tmp.verts.new(at + Vector((wide * math.cos(TAU * j / n), -0.02 - 0.19 * t, deep * math.sin(TAU * j / n)))) for j in range(n)])
    kinds = {}
    for i, (a, b) in enumerate(zip(rows, rows[1:])):
        for j in range(n):
            kinds[tmp.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))] = "plastic" if i < 6 else "blood"
    kinds[tmp.faces.new(rows[0][::-1])] = "plastic"
    kinds[tmp.faces.new(rows[-1])] = "blood"
    kit._add_faces(part, tmp, m, lambda f: kinds[f], lambda f: [(l.vert.co.x * 3, l.vert.co.y * 3 + l.vert.co.z) for l in f.loops], recalc=False)
    arm = BED + Vector((0.30, 0.20, 0.17))
    a, b = m @ Vector((-0.125, 1.69, 0)), arm
    pts = [a.lerp(b, t) + Vector((0.10 * math.sin(t * 9) * (1 - t), -0.55 * math.sin(math.pi * t) * (0.3 + 0.7 * t), 0.06 * math.sin(math.pi * t))) for t in np.linspace(0, 1, 34)]
    pipe(kit, part, pts, 0.0032, "blood", None, 6)


def lamp(kit, part):
    """Examination lamp bent over the bed. Returns nothing: the scene puts the light at LAMP."""
    m = Matrix.Translation((0.12, 0, 0.62))
    for k in range(4):
        a = TAU * (k + 0.5) / 4
        pipe(kit, part, [(0, 0.12, 0), (0.28 * math.cos(a), 0.07, 0.28 * math.sin(a))], 0.012, "enamel", m, 8)
        wheel(kit, part, (0.28 * math.cos(a), 0.032, 0.28 * math.sin(a)), 0.032, 0.022, m)
    pipe(kit, part, [(0, 0.09, 0), (0, 1.62, 0)], 0.016, "enamel", m)
    pipe(kit, part, [(0, 1.45, 0), (0.05, 1.98, -0.06), (0.36, 2.22, -0.30), (0.72, 2.05, -0.52)], 0.010, "steel", m, 10, 0.12)
    head = m @ Vector((0.72, 2.05, -0.52))
    way = (Vector((1.35, 0.8, -0.2)) - head).normalized()
    turn = Y.rotation_difference(-way).to_matrix().to_4x4()
    prof = [(0.0, 0.055), (0.035, 0.050), (0.060, 0.030), (0.110, -0.020), (0.150, -0.085), (0.156, -0.090), (0.152, -0.094), (0.140, -0.080), (0.100, -0.018), (0.040, 0.020), (0.0, 0.022)]
    kit.lathe(part, head, prof[::-1], ["steel"] * 5 + ["enamel"] * 5, 28, matrix=turn)
    kit.lathe(part, head, [(0.0, -0.075), (0.022, -0.068), (0.030, -0.045), (0.020, -0.01), (0.014, 0.02)], "bulb", 14, matrix=turn)
    print("LAMP", [round(c, 3) for c in head], [round(c, 3) for c in way])


def trolley(kit, part):
    m = Matrix.Translation((2.24, 0, -1.10)) @ Matrix.Rotation(0.10, 4, "Y")
    for x in (-0.24, 0.24):
        for z in (-0.17, 0.17):
            caster(kit, part, (x, 0.12, z), m)
            pipe(kit, part, [(x, 0.11, z), (x, 0.84, z)], 0.010, "steel", m, 8)
    for y in (0.28, 0.80):
        slab(kit, part, (0.52, 0.006, 0.38), (0, y, 0), "steel", 0.002, m)
        for a, b in (((-0.26, -0.19), (0.26, -0.19)), ((0.26, -0.19), (0.26, 0.19)), ((0.26, 0.19), (-0.26, 0.19)), ((-0.26, 0.19), (-0.26, -0.19))):
            pipe(kit, part, [(a[0], y + 0.035, a[1]), (b[0], y + 0.035, b[1])], 0.005, "steel", m, 6)
    # kidney dish with something dark in it
    ring = lambda g, y: [Vector(((0.11 + g) * math.cos(t), y, (0.055 + g) * math.sin(t) + 0.03 * math.cos(t) ** 2)) for t in np.linspace(0, TAU, 28, endpoint=False)]
    from house_shapes import loft
    loft(kit, part, [ring(-0.016, 0.0), ring(0.0, 0.034), ring(0.004, 0.036), ring(-0.003, 0.034), ring(-0.014, 0.012)], ["enamel"] * 4, ("enamel", "blood"), m @ Matrix.Translation((-0.10, 0.804, 0.05)) @ Matrix.Rotation(0.4, 4, "Y"))
    # saw and clamp
    slab(kit, part, (0.26, 0.045, 0.002), (0, 0, 0), "steel", 0.0005, m @ Matrix.Translation((0.08, 0.806, -0.10)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    slab(kit, part, (0.10, 0.040, 0.016), (0.17, 0, 0), "rubber", 0.004, m @ Matrix.Translation((0.08, 0.811, -0.10)) @ Matrix.Rotation(math.radians(90), 4, "X"))


def stool(kit, part):
    m = Matrix.Translation((0.55, 0.165, -1.72)) @ Matrix.Rotation(0.7, 4, "Y") @ Matrix.Rotation(math.radians(97), 4, "Z")
    kit.lathe(part, (0, 0, 0), [(0.0, 0.0), (0.150, 0.0), (0.160, 0.010), (0.160, 0.040), (0.148, 0.052), (0.0, 0.055)], ["enamel"] * 3 + ["leather"] * 2, 28, matrix=m)
    for k in range(4):
        a = TAU * (k + 0.5) / 4
        pipe(kit, part, [(0.10 * math.cos(a), 0, 0.10 * math.sin(a)), (0.185 * math.cos(a), -0.48, 0.185 * math.sin(a))], 0.010, "enamel", m, 8)
    pipe(kit, part, [(0.150 * math.cos(t), -0.30, 0.150 * math.sin(t)) for t in np.linspace(0, TAU, 25)], 0.006, "enamel", m, 6)


def bucket(kit, part):
    m = Matrix.Translation((0.20, 0, -0.62))
    kit.lathe(part, (0, 0, 0), [(0.0, 0.0), (0.105, 0.0), (0.145, 0.27), (0.152, 0.275), (0.148, 0.282), (0.140, 0.272), (0.130, 0.20), (0.0, 0.20)], ["enamel"] * 6 + ["blood"], 30, matrix=m)
    pipe(kit, part, [(0.150 * math.cos(t), 0.262 - 0.13 * math.sin(t), 0.150 * math.sin(t) + 0.02) for t in np.linspace(0.02, math.pi - 0.02, 20)], 0.003, "steel", m, 6)
    for k, (x, z, r) in enumerate(((0.03, 0.02, 0.07), (-0.05, -0.03, 0.06), (0.10, -0.06, 0.05), (-0.06, 0.06, 0.05))):  # rags
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=3, radius=1.0)
        for v in tmp.verts:
            v.co *= 1 + 0.55 * noise.noise(v.co * 1.8 + Vector((k * 7, 0, 0))) + 0.18 * noise.noise(v.co * 6)
            v.co = Vector((x + v.co.x * r, 0.215 + v.co.y * r * 0.8, z + v.co.z * r))
        kit._add_faces(part, tmp, m, "rag", lambda f: [(l.vert.co.x * 5, l.vert.co.z * 5 + l.vert.co.y * 4) for l in f.loops])


def cabinet(kit, part):
    """Steel medicine cabinet on the wall across from the bed, forced open."""
    m = Matrix.Translation((-2.39, 0, 0.25)) @ Matrix.Rotation(math.radians(90), 4, "Y")  # its front looks along +x of the room
    w, h, d, y0 = 0.86, 1.62, 0.36, 0.12
    for x in (-w / 2 + 0.03, w / 2 - 0.03):
        for z in (-d / 2 + 0.03, d / 2 - 0.03):
            pipe(kit, part, [(x, 0, z), (x, y0 + 0.02, z)], 0.014, "enamel", m, 8)
    slab(kit, part, (w, h, 0.012), (0, y0 + h / 2, -d / 2), "enamel", m=m)
    for s in (-1, 1):
        slab(kit, part, (0.014, h, d), (s * (w / 2 - 0.007), y0 + h / 2, 0), "enamel", m=m)
    for y in (0.0, 0.42, 0.80, 1.18, h - 0.014):
        slab(kit, part, (w - 0.02, 0.014, d - 0.01), (0, y0 + y + 0.007, 0), "enamel", m=m)
    for s, angle in ((-1, -105), (1, 38)):  # doors: a frame round a pane that is gone
        hinge = m @ Matrix.Translation((s * w / 2, y0, d / 2)) @ Matrix.Rotation(math.radians(angle), 4, "Y")
        if s < 0 and True:
            hinge = m @ Matrix.Translation((s * w / 2, y0, d / 2)) @ Matrix.Rotation(math.radians(-112), 4, "Y")
        else:
            hinge = m @ Matrix.Translation((s * w / 2, y0, d / 2)) @ Matrix.Rotation(math.radians(52), 4, "Y")
        in_ = -s  # the leaf runs from the hinge towards the middle
        leaf = w / 2 - 0.004
        for y in (0.03, 0.62, h - 0.03):
            slab(kit, part, (leaf, 0.06, 0.018), (in_ * leaf / 2, y, 0.009), "enamel", m=hinge)
        for x in (0.03, leaf - 0.03):
            slab(kit, part, (0.06, h, 0.018), (in_ * x, h / 2, 0.009), "enamel", m=hinge)
        slab(kit, part, (leaf - 0.06, 0.56, 0.006), (in_ * leaf / 2, 0.32, 0.009), "enamel", m=hinge)
        pipe(kit, part, [(in_ * (leaf - 0.03), 0.86, 0.018), (in_ * (leaf - 0.03), 0.86, 0.045), (in_ * (leaf - 0.03), 0.98, 0.045), (in_ * (leaf - 0.03), 0.98, 0.018)], 0.005, "steel", hinge, 6)


def rails(kit, part):
    """Curtain rails: at the windows and beside the bed, hung from the ceiling."""
    pipe(kit, part, [(-1.75, 2.62, 2.80), (1.75, 2.62, 2.80)], 0.011, "steel")
    for x in (-1.70, 0.0, 1.70):
        pipe(kit, part, [(x, 2.62, 2.80), (x, 2.62, 2.99)], 0.007, "steel", None, 6)
    pipe(kit, part, [(2.59, 2.30, 0.98), (0.02, 2.30, 0.98)], 0.011, "steel")
    for x in (0.10, 1.35):
        pipe(kit, part, [(x, 2.30, 0.98), (x, 2.985, 0.98)], 0.007, "steel", None, 6)


def bake(kit, parts, name, size, origins=None):
    objs = [kit.finish_part(p, (origins or {}).get(p.name, (0, 0, 0))) for p in parts]
    kit.bake_and_export(objs, name, size, os.path.join(WORK, name + ".glb"), os.path.join(WORK, "baked"), ao_samples=24)
    print("TRIANGLES", name, {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs})
    return objs


def furniture():
    kit = new_kit(5)
    kit.register("leather", (0.035, 0.018, 0.010), (0.085, 0.045, 0.024), scale=16.0, rough=0.6, bump=0.3)
    kit.register("plastic", (0.44, 0.40, 0.34), (0.56, 0.53, 0.46), scale=4.0, rough=0.25, bump=0.02)
    kit.register("bulb", (0.85, 0.80, 0.62), (0.95, 0.90, 0.72), scale=4.0, rough=0.2, bump=0.0, emit=1.0)
    kit.register("rag", (0.16, 0.030, 0.022), (0.42, 0.33, 0.27), scale=7.0, rough=0.95, bump=0.5)
    part = kit.new_part("Furniture")
    for build in (bed, drip, lamp, trolley, stool, bucket, cabinet, rails):
        build(kit, part)
    objs = bake(kit, [part], "Furniture", 2048)
    kit.preview(objs, os.path.join(WORK, "furniture_a.png"), (-1.2, 1.9, -2.6), (1.4, 0.8, -0.1), (900, 640), 16)
    kit.preview(objs, os.path.join(WORK, "furniture_b.png"), (2.0, 1.9, -2.4), (-1.6, 0.8, 0.3), (900, 640), 16)


# ------------------------------------------------------------------ syringes, pills, bottles
def syringe(kit, part, fluid, full, pulled):
    """Needle tip at the origin, plunger towards +y. Built ten times its size."""
    s = 10.0
    lat = lambda prof, kinds, n=12: kit.lathe(part, (0, 0, 0), [(r * s, h * s) for r, h in prof], kinds, n)
    lat([(0.0, 0.0), (0.00045, 0.003), (0.00045, 0.033)], "needle", 3)
    lat([(0.0014, 0.032), (0.0030, 0.034), (0.0034, 0.043), (0.0026, 0.0435)], "hub", 6)
    lat([(0.0022, 0.043), (0.0022, 0.048)], "barrel", 6)
    # the barrel: liquid below, air above, black marks between
    h0, h1 = 0.049, 0.115
    prof, kinds = [(0.0022, 0.048), (0.0085, h0)], ["barrel"]
    level = h0 + (h1 - h0) * full
    marks = 5
    for k in range(marks):
        a = h0 + (h1 - h0) * (k + 0.55) / marks
        for y in (a, a + 0.0009):
            prof.append((0.0085, y))
            kinds.append("ink" if y != a else (fluid if y < level else "barrel"))
    prof += [(0.0085, h1), (0.0145, h1), (0.0145, h1 + 0.002), (0.0070, h1 + 0.002)]
    kinds += ["barrel"] * 4
    lat(prof, kinds, 9)
    end = h1 + 0.012 + 0.055 * pulled
    lat([(0.0032, h1), (0.0032, end), (0.0115, end), (0.0115, end + 0.002), (0.0, end + 0.0022)], "rod", 6)


def scatter():
    kit = new_kit(9, 0.0)
    kit.shrink = 0.1
    kit.ao_distance = 0.12
    kit.register("needle", (0.35, 0.36, 0.37), (0.55, 0.56, 0.57), scale=3.0, rough=0.3, metal=0.7)
    kit.register("hub", (0.05, 0.22, 0.12), (0.08, 0.32, 0.17), scale=3.0, rough=0.4)
    kit.register("barrel", (0.50, 0.53, 0.52), (0.64, 0.67, 0.65), scale=2.0, rough=0.16, bump=0.02)
    kit.register("serum", (0.42, 0.25, 0.05), (0.54, 0.35, 0.09), scale=2.0, rough=0.16, bump=0.02)
    kit.register("rod", (0.60, 0.60, 0.56), (0.72, 0.72, 0.68), scale=2.0, rough=0.35, bump=0.02)
    kit.register("ink", (0.015, 0.015, 0.015), (0.03, 0.03, 0.03), scale=2.0, rough=0.4)
    kit.register("pill", (0.66, 0.64, 0.58), (0.80, 0.78, 0.72), scale=6.0, rough=0.7, bump=0.06)
    kit.register("red_shell", (0.36, 0.020, 0.014), (0.46, 0.030, 0.020), scale=2.0, rough=0.2, bump=0.02)
    kit.register("yellow_shell", (0.62, 0.42, 0.05), (0.72, 0.50, 0.08), scale=2.0, rough=0.2, bump=0.02)
    kit.register("brown_glass", (0.055, 0.020, 0.006), (0.12, 0.048, 0.014), scale=3.0, rough=0.12, bump=0.02)
    kit.register("label", (0.48, 0.44, 0.33), (0.66, 0.61, 0.48), scale=5.0, rough=0.9, bump=0.05)
    kit.register("lid", (0.62, 0.62, 0.58), (0.74, 0.74, 0.70), scale=4.0, rough=0.45)
    names = ["Red", "Serum", "Empty", "Round", "Capsule", "CapsuleY", "Bottle", "Lid", "Ampoule"]
    part = {n: kit.new_part(n) for n in names}
    syringe(kit, part["Red"], "blood", 0.62, 0.8)
    syringe(kit, part["Serum"], "serum", 0.40, 0.5)
    syringe(kit, part["Empty"], "barrel", 0.0, 0.05)
    kit.lathe(part["Round"], (0, 0, 0), [(0.0, -0.019), (0.032, -0.016), (0.042, -0.009), (0.042, 0.009), (0.032, 0.016), (0.0, 0.019)], "pill", 8)
    cap = lambda r, a, b, n: [(r * math.sin(t), (a - r * math.cos(t)) if n else (b + r * math.cos(t))) for t in np.linspace(0, math.pi / 2, 4)]
    for name, shell in (("Capsule", "red_shell"), ("CapsuleY", "yellow_shell")):
        low, high = cap(0.034, -0.055, 0, True), cap(0.036, 0, 0.055, False)[::-1]
        kit.lathe(part[name], (0, 0, 0), low + [(0.034, 0.0), (0.036, 0.0)] + high, ["pill"] * 4 + [shell] * 5, 7)
    kit.lathe(part["Bottle"], (0, 0, 0), [(0.0, 0.0), (0.21, 0.0), (0.225, 0.02), (0.225, 0.12), (0.228, 0.121), (0.228, 0.44), (0.225, 0.441), (0.225, 0.52), (0.15, 0.60), (0.15, 0.68), (0.13, 0.68), (0.13, 0.55), (0.0, 0.55)],
              ["brown_glass"] * 4 + ["label"] + ["brown_glass"] * 5 + ["ink"] * 2, 12)
    kit.lathe(part["Lid"], (0, 0, 0), [(0.0, 0.0), (0.17, 0.0), (0.17, 0.11), (0.155, 0.12), (0.0, 0.12)], "lid", 12)
    kit.lathe(part["Ampoule"], (0, 0, 0), [(0.0, 0.0), (0.05, 0.004), (0.054, 0.02), (0.054, 0.30), (0.030, 0.35), (0.026, 0.39), (0.020, 0.37), (0.0, 0.34)], ["brown_glass"] * 7, 10)
    objs = {o.name: o for o in bake(kit, list(part.values()), "Small", 1024)}

    rng = np.random.default_rng(23)
    back = GODOT_TO_BLENDER.inverted()
    made = []

    def put(name, m, big=1.0):
        """m places the thing in the room (godot space, metres)."""
        m = m @ Matrix.Scale(big, 4)
        o = bpy.data.objects.new(name, objs[name].data.copy())
        o.data.transform(GODOT_TO_BLENDER @ m @ back)
        bpy.context.scene.collection.objects.link(o)
        made.append(o)

    lie = lambda x, y, z, a, roll=0.0: Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Rotation(math.radians(90), 4, "Z") @ Matrix.Rotation(roll, 4, "Y")
    stick = lambda at, way, deep: Matrix.Translation(Vector(at) - Vector(way) * deep) @ Y.rotation_difference(Vector(way)).to_matrix().to_4x4()
    kinds = ["Red", "Serum", "Empty"]
    with open(os.path.join(WORK, "needles.json")) as f:
        for i, (at, way) in enumerate(json.load(f)):  # the ones still in her
            put(kinds[i % 3 if i % 4 else 0], stick(BED + Vector(at), way, 0.016))
    for x, z, lean in ((-0.55, 0.30, 0.3), (-0.20, 0.33, -0.5), (0.72, -0.36, 0.2), (0.86, 0.28, -0.2), (-0.80, -0.30, 0.6)):  # in the mattress
        put(kinds[int(rng.integers(3))], stick(BED + Vector((x, 0.135 if x < 0.6 else 0.16, z)), Vector((lean, 1, rng.uniform(-0.4, 0.4))).normalized(), 0.02))
    solid = lambda x, z: (abs(x - 0.20) < 0.18 and abs(z + 0.62) < 0.18) or (abs(x - 0.55) < 0.35 and abs(z + 1.72) < 0.35) or (x < -2.15 and abs(z - 0.25) < 0.5) or abs(x) > 2.45
    PILL = 1.8  # life size gets lost in the pattern of the floor
    n = 0
    while n < 44:  # on the floor, thickest round the bed
        x, z = (rng.normal(1.0, 0.95), rng.normal(-0.75, 0.75)) if n < 30 else (rng.uniform(-2.3, 2.4), rng.uniform(-2.5, 2.6))
        if solid(x, z) or not (-2.6 < z < 2.7):
            continue
        put(kinds[int(rng.integers(3))], lie(x, 0.0165, z, rng.uniform(0, TAU), rng.uniform(0, TAU)), 1.4)
        n += 1
    tray = Matrix.Translation((2.24, 0.803, -1.10)) @ Matrix.Rotation(0.10, 4, "Y")
    for x, z, a in ((0.10, 0.02, 0.2), (0.13, 0.055, 0.35), (0.08, 0.10, -0.1), (0.15, 0.135, 0.15)):
        put(kinds[int(rng.integers(3))], tray @ lie(x, 0.0118, z, a))
    # three bottles went over and rolled their pills across the floor
    for x, z, a, count, kind in ((1.15, -1.45, 2.4, 70, "Round"), (-0.55, -0.55, 0.6, 66, "Capsule"), (-1.75, 0.35, -0.3, 60, "CapsuleY")):
        put("Bottle", lie(x, 0.0232, z, a, rng.uniform(0, TAU)))
        put("Lid", Matrix.Translation((x + rng.uniform(-0.2, 0.2), 0.0, z + rng.uniform(0.12, 0.25))))
        way = Vector((-math.cos(a), 0, math.sin(a)))
        for _ in range(count):
            far = rng.gamma(1.6, 0.17) + 0.07
            turn = rng.normal(0, 0.55)
            px = x + far * (way.x * math.cos(turn) - way.z * math.sin(turn))
            pz = z + far * (way.z * math.cos(turn) + way.x * math.sin(turn))
            if solid(px, pz) and px > -2.1:
                continue
            put(kind if rng.random() < 0.86 else "Round", Matrix.Translation((px, 0.0034, pz)) if kind == "Round" else lie(px, 0.0062, pz, rng.uniform(0, TAU)), PILL)
    for _ in range(26):
        put(["Round", "Capsule", "CapsuleY"][int(rng.integers(3))], lie(rng.uniform(-2, 2.3), 0.0066, rng.uniform(-2.4, 2.4), rng.uniform(0, TAU)), PILL)
    for _ in range(12):
        put("Ampoule", lie(rng.normal(1.3, 0.7), 0.0054, rng.normal(-0.9, 0.5), rng.uniform(0, TAU)))
    # what is left on the cabinet's shelves and the trolley
    for y in (0.134, 0.554, 0.934, 1.314):
        for k in range(int(rng.integers(3, 6))):
            x, z = -2.42 + rng.uniform(-0.08, 0.10), 0.25 + rng.uniform(-0.36, 0.36)
            if rng.random() < 0.72:
                put("Bottle", Matrix.Translation((x, y, z)) @ Matrix.Rotation(rng.uniform(0, TAU), 4, "Y"))
                put("Lid", Matrix.Translation((x, y + 0.060, z)))
            else:
                put("Bottle", lie(x, y + 0.0232, z, rng.uniform(1.2, 1.9)))
    put("Bottle", tray @ Matrix.Translation((-0.19, 0, -0.10)))
    put("Bottle", tray @ Matrix.Translation((-0.13, 0, -0.12)))
    for o in objs.values():
        bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in made:
        o.select_set(True)
    bpy.context.view_layer.objects.active = made[0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    whole.name = whole.data.name = "Scatter"
    whole.data.transform(whole.matrix_world)
    whole.matrix_world = Matrix.Identity(4)
    print("TRIANGLES Scatter", sum(len(p.vertices) - 2 for p in whole.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(WORK, "Scatter.glb"), export_format="GLB", use_selection=True, export_yup=True, export_image_format="JPEG", export_jpeg_quality=92)
    kit.preview([whole], os.path.join(WORK, "scatter_a.png"), (0.6, 0.55, -2.1), (1.2, 0.05, -1.1), (900, 640), 16)
    kit.preview([whole], os.path.join(WORK, "scatter_b.png"), (-0.2, 0.40, -1.1), (-0.7, 0.0, -0.5), (900, 640), 16)


# ------------------------------------------------------------------ curtains
def curtain(name, a, b, top, long_, folds, seed, sag=None, torn=0.25):
    """Old cloth on rings between a and b (x, z). sag(s) = how far its top edge has dropped where the rings are gone."""
    rng = np.random.default_rng(seed)
    cols, rows = int(folds * 14), 34
    a, b = np.array(a, float), np.array(b, float)
    along = b - a
    wide = np.linalg.norm(along)
    out = np.array([-along[1], along[0]]) / wide
    s = np.linspace(0, 1, cols + 1)
    phase = TAU * folds * (s + 0.035 * np.sin(s * 9 + seed) + 0.02 * np.sin(s * 23))
    cloth_run = np.r_[0, np.cumsum(np.hypot(np.diff(s) * wide, np.diff(0.05 * np.sin(phase))))]
    hem = long_ - torn * np.clip(0.55 * np.sin(s * 7 + seed) + 0.5 * np.sin(s * 19 + seed * 2) + 0.35 * np.sin(s * 61), 0, 2) - 0.02 * rng.random(cols + 1)
    drop = np.array([sag(t) if sag else 0.0 for t in s])
    verts, uvs = [], []
    for i in range(rows + 1):
        t = i / rows
        amp = 0.030 + 0.030 * t
        y = top - 0.03 - drop * (1 - 0.35 * t) - 0.012 * (1 - t) ** 8 * np.abs(np.sin(phase / 2)) - (hem - 0.0) * t * (1 - np.clip(drop / long_, 0, 0.6))
        off = amp * np.sin(phase + 0.5 * math.sin(t * 3 + seed)) + 0.012 * np.sin(phase * 2.3 + t * 5) + 0.05 * drop * np.sin(t * 5 + s * 9)
        slide = 0.02 * np.sin(phase * 0.5 + t * 4) + (0.12 * drop * np.sin(s * 12 + t * 3))
        x = a[0] + along[0] * s + out[0] * off + along[0] / wide * slide
        z = a[1] + along[1] * s + out[1] * off + along[1] / wide * slide
        verts.append(np.stack([x, np.maximum(y, 0.012 + 0.01 * np.abs(np.sin(phase))), z], 1))
        uvs.append(np.stack([cloth_run, np.full(cols + 1, 1 - t) * long_], 1))
    verts, uvs = np.concatenate(verts), np.concatenate(uvs)
    n = cols + 1
    faces = [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(rows) for j in range(cols)]
    holes = [(rng.random() * cloth_run[-1], rng.uniform(0.1, 0.8) * long_, rng.uniform(0.02, 0.07)) for _ in range(5)]
    mid = uvs[np.array(faces)].mean(1)
    keep = [f for f, m in zip(faces, mid) if all(math.hypot(m[0] - hx, (m[1] - hy) * 0.6) > hr * (1 + 0.4 * math.sin(m[0] * 90 + m[1] * 70)) for hx, hy, hr in holes)]
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(GODOT_TO_BLENDER @ Vector(v)) for v in verts], [], keep)
    layer = me.uv_layers.new(name="UVMap")
    index = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", index)
    layer.data.foreach_set("uv", (uvs[index] * 2.0).astype(np.float32).ravel())
    # dust and damp: darker in the folds and towards the hem
    t = np.repeat(np.linspace(0, 1, rows + 1), n)
    shade = (0.80 + 0.20 * np.tile(np.sin(phase), rows + 1)) * (1 - 0.45 * np.clip((t - 0.55) / 0.45, 0, 1) ** 1.5) * (0.92 + 0.08 * np.sin(uvs[:, 0] * 5 + uvs[:, 1] * 3))
    colour = me.color_attributes.new("Color", "BYTE_COLOR", "POINT")
    colour.data.foreach_set("color", np.column_stack([shade, shade * (1 - 0.06 * t), shade * (1 - 0.14 * t), np.ones(len(t))]).astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def curtains():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    fallen = lambda t: 0.75 * max(0.0, (t - 0.45) / 0.55) ** 1.3 * (1.0 if t < 0.985 else 0.985)
    made = [curtain("WindowLeft", (1.72, 2.80), (0.78, 2.80), 2.62, 2.30, 7, 1), curtain("WindowMiddle", (0.42, 2.80), (-0.40, 2.80), 2.62, 2.34, 5, 2, fallen, 0.35),
            curtain("WindowRight", (-1.05, 2.80), (-1.72, 2.80), 2.62, 2.28, 6, 3, None, 0.45),
            curtain("BedCurtain", (2.56, 0.98), (1.25, 0.98), 2.30, 1.95, 11, 4), curtain("BedCurtainTorn", (0.80, 0.98), (0.06, 0.98), 2.30, 1.92, 6, 5, fallen, 0.5)]
    mat = bpy.data.materials.new("Curtain")
    for o in made:
        o.data.materials.append(mat)
        o.select_set(True)
    bpy.context.view_layer.objects.active = made[0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    whole.name = whole.data.name = "Curtains"
    print("TRIANGLES Curtains", sum(len(p.vertices) - 2 for p in whole.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(WORK, "Curtains.glb"), export_format="GLB", use_selection=True, export_yup=True, export_vertex_color="ACTIVE", export_all_vertex_colors=True)
    for kind in ("diff", "nor_gl"):  # the weave, small: it repeats twice a metre
        image = bpy.data.images.load(os.path.join(TEX, f"rough_linen_{kind}_2k.jpg"))
        image.colorspace_settings.name = "Non-Color"
        image.scale(1024, 1024)
        image.filepath_raw = os.path.join(OUT, f"linen_{kind}.png")
        image.file_format = "PNG"
        image.save()


# ------------------------------------------------------------------ the way up
def climb():
    kit = new_kit(14)
    kit.register("wicker", (0.05, 0.022, 0.014), (0.11, 0.05, 0.03), scale=16.0, rough=0.7, bump=0.4)
    kit.register("primer", (0.20, 0.035, 0.018), (0.34, 0.075, 0.035), scale=5.0, rough=0.6, bump=0.3)
    parts = [kit.new_part(n) for n in ("Ladder", "Curb", "Lid", "Rail", "Wheelchair")]
    ladder, curb, lid, rail, chair = parts
    # ladder: stands on the landing, its feet 0.16 m off the wall behind it (towards -z), climbed facing -z
    high = 3.20  # it ends under the closed lid
    for s in (-1, 1):
        pipe(kit, ladder, [(s * 0.23, 0.0, 0), (s * 0.23, high, 0)], 0.019, "grey_paint", None, 12)
        for y in (0.35, 1.6, 2.75):
            pipe(kit, ladder, [(s * 0.23, y, 0), (s * 0.23, y, -0.16)], 0.012, "grey_paint", None, 8)
            slab(kit, ladder, (0.07, 0.10, 0.008), (s * 0.23, y, -0.158), "grey_paint")
    for k in range(11):
        pipe(kit, ladder, [(-0.23, 0.28 + 0.28 * k, 0), (0.23, 0.28 + 0.28 * k, 0)], 0.0125, "grey_paint", None, 10)
    # curb round the hole: inner 0.90 x 0.90, 0.28 high, plus the raw edge of the slab below it
    for sx, sz, lx, lz in ((0.48, 0, 0.06, 1.02), (-0.48, 0, 0.06, 1.02), (0, 0.48, 0.90, 0.06), (0, -0.48, 0.90, 0.06)):
        slab(kit, curb, (lx, 0.44, lz), (sx, 0.06, sz), "grey_paint", 0.006)
        slab(kit, curb, (lx + 0.03, 0.02, lz + 0.03), (sx, 0.285, sz), IRON, 0.004)
    # lid: hinged at its -z edge, origin on the hinge, closed it lies towards +z
    slab(kit, lid, (1.10, 0.03, 1.10), (0, 0.02, 0.53), "primer", 0.005)
    for x in (-0.50, 0.50):  # its rim folds down over the curb
        slab(kit, lid, (0.012, 0.07, 1.10), (x * 1.09, -0.02, 0.53), "primer", 0.003)
    slab(kit, lid, (1.10, 0.07, 0.012), (0, -0.02, 1.075), "primer", 0.003)
    for x in (-0.36, 0.36):  # the frame and cross brace seen from the ladder
        slab(kit, lid, (0.06, 0.035, 0.80), (x, -0.012, 0.53), "primer", 0.004)
    for z in (0.16, 0.53, 0.90):
        slab(kit, lid, (0.78, 0.035, 0.06), (0, -0.012, z), "primer", 0.004)
    # the wheel that draws the bolts, and a pull handle on either side
    pipe(kit, lid, [(0.13 * math.cos(t), -0.10, 0.53 + 0.13 * math.sin(t)) for t in np.linspace(0, TAU, 25)], 0.012, "steel", None, 8)
    for t in (0.5, 0.5 + TAU / 3, 0.5 + 2 * TAU / 3):
        pipe(kit, lid, [(0, -0.10, 0.53), (0.13 * math.cos(t), -0.10, 0.53 + 0.13 * math.sin(t))], 0.008, "steel", None, 8)
    pipe(kit, lid, [(0, 0.0, 0.53), (0, -0.115, 0.53)], 0.020, "steel", None, 10)
    for s in (-1, 1):
        pipe(kit, lid, [(s * 0.02, -0.045, 0.53), (s * 0.43, -0.045, 0.53)], 0.011, "steel", None, 8)
    for y, out in ((-0.03, -0.09), (0.035, 0.10)):
        pipe(kit, lid, [(-0.13, y, 0.95), (-0.13, out, 0.95), (0.13, out, 0.95), (0.13, y, 0.95)], 0.011, "steel", None, 8, 0.03)
    for x in (-0.34, 0.34):  # hinges
        pipe(kit, lid, [(x - 0.07, 0.03, -0.022), (x + 0.07, 0.03, -0.022)], 0.017, "steel", None, 10)
        slab(kit, lid, (0.10, 0.008, 0.22), (x, 0.039, 0.10), "steel", 0.002)
    # three metres of roof railing along x
    for y in (0.55, 1.08):
        pipe(kit, rail, [(-1.5, y, 0), (1.5, y, 0)], 0.021 if y > 1 else 0.016, "grey_paint", None, 10)
    for x in (-1.5, 0.0, 1.5):
        pipe(kit, rail, [(x, 0.0, 0), (x, 1.08, 0)], 0.021, "grey_paint", None, 10)
        kit.lathe(rail, (x, 0, 0), [(0.0, 0.0), (0.06, 0.0), (0.06, 0.012), (0.0, 0.012)], "grey_paint", 14)
    # wheelchair, looks along +z
    for s in (-1, 1):
        x = s * 0.27
        ring = lambda r, xx: [(xx, 0.31 + r * math.sin(t), -0.08 + r * math.cos(t)) for t in np.linspace(0, TAU, 37)]
        pipe(kit, chair, ring(0.300, x + s * 0.045), 0.013, "rubber", None, 8)
        pipe(kit, chair, ring(0.255, x + s * 0.075), 0.007, "steel", None, 6)
        for k in range(14):
            a = TAU * k / 14
            pipe(kit, chair, [(x + s * 0.045, 0.31, -0.08), (x + s * 0.045, 0.31 + 0.292 * math.sin(a), -0.08 + 0.292 * math.cos(a))], 0.0018, "steel", None, 4)
        kit.lathe(chair, (x + s * 0.045, 0.31, -0.08), [(0.0, -0.03), (0.024, -0.03), (0.024, 0.03), (0.0, 0.03)], "steel", 12, matrix=Matrix.Rotation(math.radians(90), 4, "Z"))
        wheel(kit, chair, (x - s * 0.01, 0.075, 0.30), 0.075, 0.026, None, "rubber", "x")
        pipe(kit, chair, [(x - s * 0.01, 0.08, 0.30), (x - s * 0.01, 0.20, 0.28), (x, 0.26, 0.26)], 0.008, "steel", None, 6)
        pipe(kit, chair, [(x, 0.90, -0.36), (x, 0.92, -0.26), (x, 0.50, -0.22), (x, 0.24, -0.20), (x, 0.24, 0.24), (x, 0.48, 0.24), (x, 0.70, 0.22), (x, 0.70, -0.23)], 0.0115, "steel", None, 10, 0.045)
        pipe(kit, chair, [(x, 0.48, -0.22), (x, 0.48, 0.26), (x, 0.13, 0.40)], 0.0115, "steel", None, 10, 0.05)
        pipe(kit, chair, [(x, 0.905, -0.40), (x, 0.905, -0.30)], 0.017, "rubber", None, 10)
        slab(kit, chair, (0.045, 0.028, 0.34), (x, 0.722, 0.03), "wicker", 0.008)
        slab(kit, chair, (0.17, 0.010, 0.13), (x - s * 0.10, 0.125, 0.43), "steel", 0.003, Matrix.Identity(4))
    seat = bmesh.new()
    for y0, z0, y1, z1, drop, normal in ((0.485, -0.21, 0.485, 0.25, 0.028, Y), (0.49, -0.215, 0.88, -0.265, 0.030, Z)):
        grid = [[seat.verts.new(Vector((-0.265 + 0.53 * j / 10, y0 + (y1 - y0) * i / 8, z0 + (z1 - z0) * i / 8)) - normal * drop * math.sin(math.pi * j / 10) * (1 if normal is Y else 1.0)) for j in range(11)] for i in range(9)]
        for side in (1, -1):
            rows = grid if side == 1 else [[seat.verts.new(v.co - normal * 0.006) for v in row] for row in grid]
            for i in range(8):
                for j in range(10):
                    q = (rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1])
                    f = seat.faces.new(q)
                    f.normal_update()
                    if f.normal.dot(normal) * side < 0:
                        f.normal_flip()
    kit._add_faces(chair, seat, Matrix.Identity(4), "wicker", lambda f: [(l.vert.co.x * 2, (l.vert.co.y + l.vert.co.z) * 2) for l in f.loops], recalc=False)
    objs = bake(kit, parts, "Climb", 2048)
    kit.preview(objs[:1], os.path.join(WORK, "climb_a.png"), (1.6, 2.4, 3.4), (0, 1.9, 0), (900, 640), 16)
    kit.preview(objs[4:], os.path.join(WORK, "climb_b.png"), (1.1, 1.1, 1.3), (0, 0.45, 0), (900, 640), 16)
    kit.preview(objs[1:2], os.path.join(WORK, "climb_c.png"), (1.3, 1.3, 1.5), (0, 0.1, 0), (900, 640), 16)


# ------------------------------------------------------------------ the torn list
def pieces():
    """The sheet of the patient list torn in four, each quarter in its place on the sheet: x to the right, z to its foot.
    They wear the picture that is already on the patient list (its sheet lies on its side there)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wide, tall, n = 0.210, 0.264, 26
    mat = bpy.data.materials.new("Paper")
    # the two tears, as a drift off the middle lines
    down = lambda t: 0.012 * math.sin(t * 5 + 1) + 0.006 * noise.noise(Vector((t * 14, 1, 0))) + 0.003 * noise.noise(Vector((t * 50, 2, 0)))
    over = lambda t: 0.014 * math.sin(t * 4 + 4) + 0.006 * noise.noise(Vector((t * 14, 5, 0))) + 0.003 * noise.noise(Vector((t * 50, 7, 0)))
    for k in range(4):
        right, low = k % 2, k // 2
        verts, uvs, faces = [], [], []
        for i in range(n + 1):
            for j in range(n + 1):
                a, b = j / n, i / n
                x = z = 0.0
                for _ in range(4):  # the tears cross, so settle on both
                    mx, mz = down(z / tall + 0.5), over(x / wide + 0.5)
                    x = mx + a * (wide / 2 - mx) if right else -wide / 2 + a * (mx + wide / 2)
                    z = mz + b * (tall / 2 - mz) if low else -tall / 2 + b * (mz + tall / 2)
                out = (a if right else 1 - a) * (b if low else 1 - b)
                y = 0.0012 + 0.012 * out ** 2.5 + 0.0012 * noise.noise(Vector((x * 30, z * 30, k)))
                verts.append(tuple(GODOT_TO_BLENDER @ Vector((x, y, z))))
                uvs.append((0.4835 - (z / tall + 0.5) * 0.4795, 1 - (0.0270 + (x / wide + 0.5) * 0.3830)))
        faces = [(i * (n + 1) + j, (i + 1) * (n + 1) + j, (i + 1) * (n + 1) + j + 1, i * (n + 1) + j + 1) for i in range(n) for j in range(n)]
        me = bpy.data.meshes.new(f"Piece{k + 1}")
        me.from_pydata(verts, [], faces)
        layer = me.uv_layers.new(name="UVMap")
        for loop in me.loops:
            layer.data[loop.index].uv = uvs[loop.vertex_index]
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.materials.append(mat)
        o = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(o)
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(WORK, "Pieces.glb"), export_format="GLB", use_selection=True, export_yup=True)


{"pieces": pieces, "furniture": furniture, "scatter": scatter, "curtains": curtains, "climb": climb}[STAGE]()
