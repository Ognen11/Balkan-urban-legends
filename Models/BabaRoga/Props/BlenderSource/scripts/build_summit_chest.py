"""Buried summit chest (Items/summit_chest.tscn): iron-bound chest with a barrel lid.
Run:  blender -b --python build_summit_chest.py -- <Props folder>
Godot space: front (lock) = -z, lid hinge at (0, 0.52, 0.37), lid opens by +x rotation."""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import propkit
from propkit import Kit, basis

ROOT = sys.argv[sys.argv.index("--") + 1]
SRC = os.path.join(ROOT, "BlenderSource")
kit = Kit(os.path.join(SRC, "textures"), seed=23, wood_tint=(1.25, 0.95, 0.68), wood_dark=0.78)

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
W, D = 1.25, 0.77
TOP = 0.50          # body top
T = 0.03            # board thickness
HINGE = Vector((0.0, 0.52, 0.37))
BASE = 0.52         # lid base
RIM = 0.05          # straight lid rim height
RISE = 0.11
R = ((D / 2) ** 2 + RISE ** 2) / (2 * RISE)
CY = BASE + RIM + RISE - R
THETA = math.asin((D / 2) / R)

body = kit.new_part("SummitChest_Body")
lid = kit.new_part("SummitChest_Lid")

# ---------------------------------------------------------------- body
# plinth boards around the foot
for s in (-1, 1):
    kit.plank(body, W + 0.05, 0.08, 0.035, basis(X, Y, (0, 0.04, s * (D / 2 + 0.008))))
    kit.plank(body, D + 0.016 - 0.07, 0.08, 0.035, basis(Z, Y, (s * (W / 2 + 0.008), 0.04, 0)))
# floor
for i in range(4):
    w = (D - 2 * T) / 4
    kit.plank(body, W - 2 * T, w - 0.004, 0.025, basis(X, Z, (0, 0.08, -D / 2 + T + w * (i + 0.5))))
# walls: 4 boards a side
rows = 4
h0 = 0.08
pitch = (TOP - h0) / rows
for i in range(rows):
    y = h0 + pitch * (i + 0.5)
    for s in (-1, 1):
        kit.plank(body, W, pitch - 0.006, T, basis(X, Y, (0, y, s * (D / 2 - T / 2))))
        kit.plank(body, D - 2 * T, pitch - 0.006, T, basis(Z, Y, (s * (W / 2 - T / 2), y, 0)))
for sx in (-1, 1):
    for sz in (-1, 1):
        kit.plank(body, TOP - 0.1, 0.05, 0.05, basis(Y, X, (sx * (W / 2 - T - 0.025), 0.1 + (TOP - 0.1) / 2, sz * (D / 2 - T - 0.025))))

# iron: bands down front and back, a rim band, corner guards
for x in (-0.44, 0.44):
    for s in (-1, 1):
        kit.iron(body, TOP - 0.08, 0.06, 0.005, basis(Y, X, (x, 0.08 + (TOP - 0.08) / 2, s * (D / 2 + 0.003))))
        for y in (0.12, 0.22, 0.32, 0.42):
            kit.nail(body, (x, y, s * (D / 2 + 0.006)), (0, 0, s), 0.007)
for s in (-1, 1):
    kit.iron(body, W + 0.012, 0.035, 0.005, basis(X, Y, (0, TOP - 0.02, s * (D / 2 + 0.003))))
    kit.iron(body, D + 0.012, 0.035, 0.005, basis(Z, Y, (s * (W / 2 + 0.003), TOP - 0.02, 0)))
for sx in (-1, 1):
    for sz in (-1, 1):
        for y in (0.135, TOP - 0.09):
            kit.iron(body, 0.09, 0.11, 0.005, basis(X, Y, (sx * (W / 2 - 0.04), y, sz * (D / 2 + 0.004))))
            kit.iron(body, 0.09, 0.11, 0.005, basis(Z, Y, (sx * (W / 2 + 0.004), y, sz * (D / 2 - 0.04))))
            kit.nail(body, (sx * (W / 2 - 0.03), y, sz * (D / 2 + 0.007)), (0, 0, sz), 0.006)
            kit.nail(body, (sx * (W / 2 + 0.007), y, sz * (D / 2 - 0.03)), (sx, 0, 0), 0.006)
# lock plate
kit.iron(body, 0.15, 0.17, 0.007, basis(X, Y, (0, 0.40, -(D / 2 + 0.004))))
kit.iron(body, 0.04, 0.016, 0.004, basis(Y, X, (0, 0.385, -(D / 2 + 0.009))))  # keyhole boss
for dx in (-0.055, 0.055):
    for dy in (-0.065, 0.065):
        kit.nail(body, (dx, 0.40 + dy, -(D / 2 + 0.008)), (0, 0, -1), 0.007)
kit.iron(body, 0.035, 0.03, 0.03, basis(X, Y, (0, 0.46, -(D / 2 + 0.02))))  # staple for the hasp
# side ring handles
for sx in (-1, 1):
    n = Vector((sx, 0, 0))
    kit.iron(body, 0.16, 0.06, 0.006, basis(Z, Y, (sx * (W / 2 + 0.004), 0.36, 0)))
    for z in (-0.06, 0.06):
        kit.iron(body, 0.03, 0.02, 0.02, basis(n, Y, (sx * (W / 2 + 0.02), 0.36, z)))
    pts, nrm = [], []
    for k in range(13):
        a = math.pi * k / 12
        pts.append(Vector((sx * (W / 2 + 0.03 + 0.012 * math.sin(a)), 0.36 - 0.11 * math.sin(a), -0.07 * math.cos(a))))
        nrm.append(Vector((0, -math.sin(a), -math.cos(a))))
    kit.band(body, pts, nrm, 0.016, 0.016, x_axis=n)
# back hinge leaves on the body
for x in (-0.36, 0.36):
    kit.iron(body, 0.06, 0.12, 0.006, basis(X, Y, (x, TOP - 0.06, D / 2 + 0.004)))
    kit.nail(body, (x, TOP - 0.09, D / 2 + 0.008), Z, 0.007)


# ---------------------------------------------------------------- lid
def arc(phi, r=R):
    return Vector((0, CY + r * math.cos(phi), r * math.sin(phi)))


# straight rim boards
for s in (-1, 1):
    kit.plank(lid, W, RIM + 0.016, T, basis(X, Y, (0, BASE - 0.016 + (RIM + 0.016) / 2, s * (D / 2 - T / 2))))
# staves
staves = 6
for i in range(staves):
    a0 = -THETA + 2 * THETA * i / staves
    a1 = -THETA + 2 * THETA * (i + 1) / staves
    am = (a0 + a1) / 2
    p0, p1 = arc(a0, R - T / 2), arc(a1, R - T / 2)
    centre = (p0 + p1) / 2
    tangent = (p1 - p0)
    kit.plank(lid, W - 0.004, tangent.length - 0.004, T, basis(X, tangent, centre + Vector((0, 0.004, 0))))
# end caps (circular segment)
for sx in (-1, 1):
    tmp = bmesh.new()
    verts = []
    steps = 12
    for k in range(steps + 1):
        phi = -THETA + 2 * THETA * k / steps
        p = arc(phi, R - 0.004)
        verts.append(tmp.verts.new((0, p.y, p.z)))
    verts.append(tmp.verts.new((0, BASE - 0.016, D / 2 - 0.002)))
    verts.append(tmp.verts.new((0, BASE - 0.016, -(D / 2 - 0.002))))
    f = tmp.faces.new(verts)
    ext = bmesh.ops.extrude_face_region(tmp, geom=[f])
    for v in [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]:
        v.co.x -= 0.035
    kit.wood_mesh(lid, tmp, Matrix.Translation((sx * (W / 2) + (0.035 if sx < 0 else 0), 0, 0)), grain_axis=2)

# iron bands over the lid
def lid_band(x, width=0.06, thick=0.006):
    pts, nrm = [], []
    pts.append(Vector((x, BASE - 0.016, D / 2 + 0.002)))
    nrm.append(Vector((0, 0, 1)))
    steps = 16
    for k in range(steps + 1):
        phi = THETA - 2 * THETA * k / steps
        p = arc(phi, R + 0.002)
        pts.append(Vector((x, p.y, p.z)))
        nrm.append(Vector((0, math.cos(phi), math.sin(phi))))
    pts.append(Vector((x, BASE - 0.016, -(D / 2 + 0.002))))
    nrm.append(Vector((0, 0, -1)))
    kit.band(lid, pts, nrm, width, thick)
    return pts, nrm


for x in (-0.44, 0.44):
    pts, nrm = lid_band(x)
    for p, n in list(zip(pts, nrm))[2:-2:3]:
        kit.nail(lid, p + n * 0.006, n, 0.007)
for x in (-(W / 2 - 0.03), W / 2 - 0.03):
    lid_band(x, 0.035, 0.005)
# rim band around the lid foot
for s in (-1, 1):
    kit.iron(lid, W + 0.012, 0.03, 0.005, basis(X, Y, (0, BASE + 0.006, s * (D / 2 + 0.003))))
# hinge straps on the back + knuckles
for x in (-0.36, 0.36):
    kit.iron(lid, 0.06, 0.03, 0.03, basis(X, Y, (x, BASE - 0.005, D / 2 + 0.014)))
# hasp hanging from the front
kit.iron(lid, 0.06, 0.15, 0.007, basis(Y, X, (0, BASE - 0.03, -(D / 2 + 0.012))))
kit.nail(lid, (0, BASE + 0.03, -(D / 2 + 0.016)), (0, 0, -1), 0.008)

body_obj = kit.finish_part(body)
lid_obj = kit.finish_part(lid, origin=HINGE)

os.makedirs(SRC, exist_ok=True)
propkit.save_blend(os.path.join(SRC, "SummitChest.blend"))
kit.bake_and_export([body_obj, lid_obj], "SummitChest", 2048, os.path.join(ROOT, "SummitChest.glb"), os.path.join(SRC, "textures", "baked"), ao_samples=128)
propkit.save_blend(os.path.join(SRC, "SummitChest_Game.blend"))
kit.preview([body_obj, lid_obj], os.path.join(SRC, "renders", "SummitChest_preview.png"), (1.3, 1.2, -1.6), (0, 0.32, 0))
print("BUILD_DONE")
