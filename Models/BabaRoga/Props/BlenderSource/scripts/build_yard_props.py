"""Baba Roga yard props: overturned cart, broken fences, broken gate, horned fence skull.
Run:  blender -b --python build_yard_props.py -- <Props folder> [names...]
Each prop is authored in the local space of its node in baba_roga.tscn
(BabaRogasHouse/YardDressing/<Name>) using the old Part transforms, so it drops in
exactly where the box version was."""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import propkit
from propkit import Kit, basis, IRON, DARK, ROPE, WOOD, BARK, BONE

ARGS = sys.argv[sys.argv.index("--") + 1:]
ROOT = ARGS[0]
ONLY = set(ARGS[1:])
SRC = os.path.join(ROOT, "BlenderSource")
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def T(rows9, pos):
    """Godot tscn Transform3D values (row-major basis) -> Matrix."""
    r = rows9
    return Matrix(((r[0], r[1], r[2], pos[0]), (r[3], r[4], r[5], pos[1]), (r[6], r[7], r[8], pos[2]), (0, 0, 0, 1)))


def along_y(m, length):
    """Matrix for a log/plank whose local x runs along m's local y, from -length/2."""
    return m @ basis(Y, X, (0, -length / 2, 0))


def finish(kit, name, parts, size, cam_from, cam_to):
    objs = [kit.finish_part(p) for p in parts]
    propkit.save_blend(os.path.join(SRC, f"{name}.blend"))
    kit.bake_and_export(objs, name, size, os.path.join(ROOT, f"{name}.glb"), os.path.join(SRC, "textures", "baked"), ao_samples=96)
    propkit.save_blend(os.path.join(SRC, f"{name}_Game.blend"))
    kit.preview(objs, os.path.join(SRC, "renders", f"{name}_preview.png"), cam_from, cam_to)
    print("BUILT", name)


# ====================================================================== fences
FENCES = {
    "LeftBrokenFence": [
        ([0.991, -0.134, 0.006, 0.134, 0.987, -0.093, 0.006, 0.093, 0.996], (-0.045, 0.48, 0.125), 0.973),
        ([0.995, -0.102, 0.005, 0.102, 0.991, -0.092, 0.005, 0.092, 0.996], (0.51, 0.485, 0.251), 0.979),
        ([0.997, -0.074, 0.004, 0.074, 0.993, -0.095, 0.004, 0.095, 0.995], (1.065, 0.471, 0.261), 0.947),
        ([0.999, -0.04, 0.002, 0.04, 0.995, -0.09, 0.002, 0.09, 0.996], (1.62, 0.496, 0.146), 0.995),
        ([1.0, -0.011, 0.001, 0.011, 0.995, -0.097, 0.001, 0.097, 0.995], (2.175, 0.462, 0.011), 0.925),
        ([1.0, 0.02, -0.001, -0.02, 0.996, -0.089, -0.001, 0.089, 0.996], (2.73, 0.507, -0.019), 1.014),
        ([0.992, 0.123, -0.006, -0.123, 0.987, -0.101, -0.006, 0.101, 0.995], (4.395, 0.441, 0.273), 0.893),
    ],
    "RightBrokenFence": [
        ([0.994, 0.112, -0.006, -0.112, 0.989, -0.101, -0.006, 0.101, 0.995], (-0.05, 0.44, 0.045), 0.890),
        ([0.995, 0.096, -0.005, -0.096, 0.99, -0.099, -0.005, 0.099, 0.995], (0.563, 0.449, 0.215), 0.907),
        ([0.996, 0.087, -0.005, -0.087, 0.991, -0.106, -0.005, 0.106, 0.994], (1.177, 0.422, 0.385), 0.852),
        ([0.998, 0.065, -0.003, -0.065, 0.993, -0.096, -0.003, 0.096, 0.995], (1.79, 0.468, 0.555), 0.941),
        ([0.998, 0.059, -0.003, -0.059, 0.992, -0.11, -0.003, 0.11, 0.994], (2.404, 0.405, 0.725), 0.815),
        ([0.999, 0.036, -0.002, -0.036, 0.995, -0.092, -0.002, 0.092, 0.996], (3.018, 0.482, 0.895), 0.973),
        ([1.0, 0.028, -0.002, -0.028, 0.993, -0.115, -0.002, 0.115, 0.993], (3.631, 0.386, 1.065), 0.781),
    ],
}
FALLEN = {
    "LeftBrokenFence": ([0.025, 0.999, -0.03, -0.999, 0.024, -0.031, -0.03, 0.031, 0.999], (1.31, 0.581, 0.04), 2.622),
    "RightBrokenFence": ([0.092, 0.966, -0.24, -0.966, 0.029, -0.255, -0.24, 0.255, 0.937], (1.8, 0.584, 0.475), 3.725),
}


def build_fence(name, seed):
    kit = Kit(os.path.join(SRC, "textures"), seed=seed, wood_tint=(0.9, 0.84, 0.76), wood_dark=0.8)
    rng = kit.rng
    part = kit.new_part(name)
    tops = []
    for rows, pos, length in FENCES[name]:
        m = T(rows, pos)
        extra = 0.12  # sink the post a little into the ground
        mm = m @ Matrix.Translation((0, -extra / 2, 0))
        kit.log(part, length + extra, 0.065, along_y(mm, length + extra), segments=9, bark=rng.random() < 0.6,
                hewn=rng.choice((0, 0, 4)), top=rng.choice(("rot", "point", "flat")), taper=0.9, wobble=0.14)
        tops.append((m, length))
    # rails: an upper and a lower split rail between most neighbours, some broken
    for i in range(len(tops) - 1):
        (m0, l0), (m1, l1) = tops[i], tops[i + 1]
        for h, chance in ((0.78, 0.6), (0.38, 0.75)):
            if rng.random() > chance:
                continue
            p0 = m0 @ Vector((0, -l0 / 2 + l0 * h, 0)) + Vector((0, 0, 0.07))
            p1 = m1 @ Vector((0, -l1 / 2 + l1 * h, 0)) + Vector((0, 0, 0.07))
            broken = rng.random() < 0.22
            if broken:  # one end has torn off and dropped
                drop = Vector((0, -(p1.y - 0.05), rng.uniform(0.08, 0.2)))
                if rng.random() < 0.5:
                    p0, p1 = p1, p0
                p1 = p1 + drop
            d = p1 - p0
            kit.log(part, d.length + 0.06, 0.038, basis(d, Y.cross(d) if abs(d.normalized().y) < 0.9 else X, p0 - d.normalized() * 0.03),
                    segments=7, bark=True, hewn=3, wobble=0.15)
            kit.nail(part, p0 + Vector((0, 0, 0.035)), Z, 0.008)
    rows, pos, length = FALLEN[name]
    kit.log(part, length, 0.045, along_y(T(rows, pos), length), segments=8, bark=True, hewn=3, wobble=0.12)
    span = max(p[1][0] for p in FENCES[name]) / 2
    finish(kit, name, [part], 2048, (span, 1.6, 3.4), (span, 0.45, 0.3))


# ====================================================================== gate
def build_gate():
    name = "BrokenGate"
    kit = Kit(os.path.join(SRC, "textures"), seed=57, wood_tint=(0.9, 0.84, 0.76), wood_dark=0.78)
    part = kit.new_part(name)
    m = T([0.889, -0.456, 0.026, 0.456, 0.883, -0.107, 0.026, 0.107, 0.994], (-0.235, 0.455, 0.055))
    kit.log(part, 1.03 + 0.1, 0.07, along_y(m @ Matrix.Translation((0, -0.05, 0)), 1.13), segments=10, bark=False, hewn=4, top="rot", wobble=0.1)
    # iron hinge pins on the leaning post
    for h in (0.25, 0.75):
        p = m @ Vector((0, -0.515 + 1.03 * h, 0))
        kit.iron(part, 0.09, 0.03, 0.03, basis(X, Y, p + Vector((0.07, 0, 0))))
    # the gate leaf lies smashed in two halves
    for rows, pos, length in (([-0.201, 0.919, -0.34, -0.919, -0.297, -0.26, -0.34, 0.26, 0.904], (0.445, 0.28, 0.17), 1.077),
                              ([-0.164, 0.969, -0.183, -0.969, -0.192, -0.152, -0.183, 0.152, 0.971], (0.315, 0.62, 0.205), 1.248)):
        mm = T(rows, pos)
        # three boards side by side + two cross rails with nails
        for k in (-1, 0, 1):
            kit.plank(part, length, 0.11, 0.028, mm @ basis(Y, X, (0.115 * k, -length / 2 + length / 2, 0)) , bevel=0.004)
        for h in (-0.32, 0.32):
            c = mm @ Vector((0, h * length, 0.03))
            kit.plank(part, 0.38, 0.08, 0.025, basis(mm.to_3x3() @ X, mm.to_3x3() @ Y, c), bevel=0.004)
            for k in (-1, 0, 1):
                kit.nail(part, mm @ Vector((0.115 * k, h * length, 0.045)), mm.to_3x3() @ Z, 0.007)
    finish(kit, name, [part], 2048, (1.6, 1.5, 2.2), (0.2, 0.4, 0.15))


# ====================================================================== skull
def build_skull():
    name = "FenceSkull"
    kit = Kit(os.path.join(SRC, "textures"), seed=91)
    rng = kit.rng
    part = kit.new_part(name)
    tmp = bmesh.new()
    bmesh.ops.create_uvsphere(tmp, u_segments=96, v_segments=64, radius=1.0)
    sockets = [Vector((sx * 0.064, 0.04, 0.06)) for sx in (-1, 1)]
    nostrils = [Vector((sx * 0.016, 0.012, 0.165)) for sx in (-1, 1)]
    dent = {}
    for v in tmp.verts:
        x, y, z = v.co
        fz = max(0.0, z)
        dent[v] = 0.0
        w = 1.0 - 0.62 * fz ** 1.3
        p = Vector((x * 0.122 * w, y * 0.08 * (1.0 - 0.55 * fz) - 0.022 * fz * fz + 0.012 * (1 - fz), z * (0.19 if z > 0 else 0.09)))
        # brow ridge and a bony crest between the horns
        p.y += 0.012 * max(0.0, y) * math.exp(-((z - 0.0) / 0.35) ** 2)
        for c, rad, depth in [(c, 0.056, 0.05) for c in sockets] + [(c, 0.02, 0.016) for c in nostrils]:
            d = (p - c).length
            if d < rad:
                k = 0.5 + 0.5 * math.cos(math.pi * d / rad)
                p = p + (c - p) * 0.0 - (p - Vector((0, 0.0, c.z * 0.6))).normalized() * depth * k
                dent[v] = max(dent[v], k)
        p += v.co.normalized() * 0.003 * kit._noise3(v.co, 5.0, 3.0)
        v.co = p
    for f in tmp.faces:
        f.smooth = True

    def kind(f):
        if sum(dent[v] for v in f.verts) / len(f.verts) > 0.5:
            return DARK
        return BONE

    kit._add_local(part, tmp, Matrix.Identity(4), kind, lambda p, n: (p.x * 3 + 0.5, p.y * 3 + p.z * 3))
    # teeth row along the upper jaw
    for i in range(7):
        a = -0.6 + 1.2 * i / 6
        p = Vector((math.sin(a) * 0.032, -0.03, 0.14 + math.cos(a) * 0.03 - 0.03))
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1.0)
        for v in t.verts:
            v.co = Vector((v.co.x * 0.012, v.co.y * 0.022, v.co.z * 0.012))
        kit._add_local(part, t, Matrix.Translation(p), BONE, lambda p, n: (p.x * 5, p.y * 5))
    # horns: out sideways, then sweeping up and slightly forward (old box horns reached x 0.19, y 0.18)
    for s in (-1, 1):
        pts, radii = [], []
        steps = 32
        for i in range(steps + 1):
            t = i / steps
            a = t * 0.55 * math.pi
            p = Vector((s * (0.085 + 0.1 * math.sin(a) + 0.01 * t), 0.03 + 0.12 * (1 - math.cos(a)) * 1.05, -0.01 + 0.03 * t * t))
            pts.append(p)
            radii.append((0.026 * (1 - t) ** 0.8 + 0.004) * (1.0 + 0.1 * math.sin(t * 55)))
        kit.tube(part, pts, 0.02, BONE, segments=10, radii=radii)
    finish(kit, name, [part], 1024, (0.22, 0.2, 0.5), (0, 0.02, 0.02))


# ====================================================================== cart
def wheel(kit, part, centre, axis, radius=0.45, broken=0):
    axis = Vector(axis).normalized()
    u = axis.cross(Y if abs(axis.y) < 0.9 else X).normalized()
    v = axis.cross(u)
    c = Vector(centre)
    # iron tyre
    pts = kit.ring_points(c, radius, u, v, 36)
    normals = [(p - c).normalized() for p in pts]
    kit.band(part, pts, normals, 0.065, 0.012, x_axis=axis)
    # felloe segments
    n = 8
    for i in range(n):
        if broken and i == broken:
            continue
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p0 = c + (u * math.cos(a0) + v * math.sin(a0)) * (radius - 0.04)
        p1 = c + (u * math.cos(a1) + v * math.sin(a1)) * (radius - 0.04)
        d = p1 - p0
        kit.plank(part, d.length + 0.02, 0.075, 0.06, basis(d, axis.cross(d), (p0 + p1) / 2), bevel=0.006)
    # spokes
    for i in range(10):
        a = 2 * math.pi * (i + 0.5) / 10
        dirv = u * math.cos(a) + v * math.sin(a)
        kit.log(part, radius - 0.12, 0.022, basis(dirv, axis, c + dirv * 0.08), segments=7, bark=False, wobble=0.05)
    # hub
    kit.log(part, 0.26, 0.085, basis(axis, u, c - axis * 0.13), segments=12, bark=False, wobble=0.05, taper=0.85)
    kit.iron(part, 0.03, 0.0, 0.0, Matrix.Identity(4)) if False else None


def build_cart():
    name = "OverturnedCart"
    kit = Kit(os.path.join(SRC, "textures"), seed=73, wood_tint=(0.95, 0.85, 0.74), wood_dark=0.78)
    rng = kit.rng
    part = kit.new_part(name)
    body = T([0.8, -0.544, 0.253, 0.514, 0.839, 0.179, -0.31, -0.013, 0.951], (0.0, 0.46, 0.0))
    R = body.to_3x3()
    bx, by, bz = R @ X, R @ Y, R @ Z

    def B(p):
        return body @ Vector(p)

    # bed frame: two long beams + cross bearers
    for x in (-0.55, 0.55):
        kit.plank(part, 2.13, 0.09, 0.09, basis(bz, by, B((x, -0.21, 0))), bevel=0.008)
    for z in (-0.9, -0.3, 0.3, 0.9):
        kit.plank(part, 1.3, 0.07, 0.06, basis(bx, by, B((0, -0.155, z))), bevel=0.006)
    # floor boards (one missing)
    for i in range(9):
        if i == 6:
            continue
        z = -1.0 + 2.0 * (i + 0.5) / 9
        kit.plank(part, 1.3, 2.0 / 9 - 0.01, 0.03, basis(bx, bz, B((0, -0.11, z))))
    # sides: two boards each, stakes holding them
    for x in (-0.66, 0.66):
        for y in (-0.02, 0.17):
            kit.plank(part, 2.06, 0.17, 0.03, basis(bz, by, B((x, y, 0))))
        for z in (-0.92, -0.05, 0.85):
            kit.plank(part, 0.5, 0.06, 0.05, basis(by, bz, B((x * 1.05, 0.04, z))), bevel=0.006)
            kit.nail(part, B((x * 1.08, 0.12, z)), bx * (1 if x > 0 else -1), 0.008)
    for z in (-1.02, 1.02):
        for y in (-0.02, 0.17):
            kit.plank(part, 1.3, 0.17, 0.03, basis(bx, by, B((0, y, z))))
    # axle under the bed + one wheel still on it (the high side)
    kit.log(part, 1.7, 0.05, basis(bx, by, B((-0.85, -0.3, 0.19))), segments=10, bark=False, hewn=4, wobble=0.04)
    wheel(kit, part, B((0.86, -0.3, 0.19)), bx)
    # the other wheel came off and lies flat on the ground, one felloe gone
    wheel(kit, part, (-1.55, 0.09, 0.2), (0.08, 1.0, 0.05), broken=3)
    # the two shafts: one still pinned to the bed's front, both dropped onto the ground
    for p0, p1 in (((-0.62, 0.36, 0.95), (-0.7, 0.09, 2.42)), ((0.62, 0.2, 0.85), (0.92, 0.09, 2.25))):
        a, b = Vector(p0), Vector(p1)
        d = b - a
        kit.log(part, d.length, 0.05, basis(d, X.cross(d), a), segments=9, bark=False, hewn=4, top="flat", taper=0.8, wobble=0.06)
    finish(kit, name, [part], 4096, (2.6, 2.0, 4.0), (0, 0.4, 0.5))


BUILDERS = {
    "LeftBrokenFence": lambda: build_fence("LeftBrokenFence", 41),
    "RightBrokenFence": lambda: build_fence("RightBrokenFence", 43),
    "BrokenGate": build_gate,
    "FenceSkull": build_skull,
    "OverturnedCart": build_cart,
}
os.makedirs(SRC, exist_ok=True)
for key, fn in BUILDERS.items():
    if ONLY and key not in ONLY:
        continue
    fn()
print("BUILD_DONE")
