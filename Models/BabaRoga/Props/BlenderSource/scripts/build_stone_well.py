"""Stone well in Baba Roga's yard (baba_roga.tscn: BabaRogasHouse/YardDressing/StoneWell).
Run:  blender -b --python build_stone_well.py -- <Props folder>
Godot space, node origin = ground centre. Keeps the old collision: stone ring r 0.85
up to y 0.825, posts at x -1.02 / 1.08 (0.14 square, 2.22 tall), beam at y 2.19.
The animated rope (Rope node) and key stay in the level scene."""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import propkit
from propkit import Kit, basis, IRON, DARK, ROPE, WOOD

ROOT = sys.argv[sys.argv.index("--") + 1]
SRC = os.path.join(ROOT, "BlenderSource")
kit = Kit(os.path.join(SRC, "textures"), seed=31, wood_tint=(0.95, 0.88, 0.78), wood_dark=0.8)
rng = kit.rng
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))

well = kit.new_part("StoneWell")

# ---------------------------------------------------------------- stone ring
R_OUT, R_IN = 0.98, 0.66
courses = [(0.0, 0.2), (0.2, 0.2), (0.4, 0.19), (0.59, 0.12)]
for ci, (y0, h) in enumerate(courses):
    count = 15 if ci < 3 else 13
    off = rng.random() * 2 * math.pi + (0.5 if ci % 2 else 0.0)
    for i in range(count):
        a = off + 2 * math.pi * (i + rng.uniform(-0.08, 0.08)) / count
        arc = 2 * math.pi * (R_OUT + R_IN) / 2 / count
        depth = R_OUT - R_IN
        radial = Vector((math.cos(a), 0, math.sin(a)))
        tangent = Vector((-math.sin(a), 0, math.cos(a)))
        centre = radial * ((R_OUT + R_IN) / 2 + rng.uniform(-0.02, 0.02)) + Y * (y0 + h / 2)
        m = basis(tangent, Y, centre)
        kit.stone(well, (arc * rng.uniform(0.95, 1.2), h * rng.uniform(0.95, 1.3), depth * rng.uniform(0.85, 1.05)), m, round_=0.42, rough=0.13)
# capstones: flatter, overhanging a little
cap_y = 0.71 + 0.06
for i in range(11):
    a = 0.2 + 2 * math.pi * i / 11
    radial = Vector((math.cos(a), 0, math.sin(a)))
    tangent = Vector((-math.sin(a), 0, math.cos(a)))
    arc = 2 * math.pi * 0.83 / 11
    kit.stone(well, (arc * 1.08, 0.11, 0.38), basis(tangent, Y, radial * 0.83 + Y * cap_y), round_=0.4, rough=0.05)
# murky water inside
tmp_r = R_IN - 0.02
pts = kit.ring_points((0, 0.12, 0), tmp_r, X, Z, 24)
import bmesh
t = bmesh.new()
vs = [t.verts.new(p) for p in pts[:-1]]
t.faces.new(vs)
kit._add_local(well, t, Matrix.Identity(4), DARK, lambda p, n: (p.x, p.z))
# ---------------------------------------------------------------- posts, axle, roof
POST_TOP = 2.48
for x, lean in ((-1.02, 0.027), (1.08, 0.027)):
    d = Vector((-lean, 1, -0.009)).normalized()
    m = basis(d, X, (x, 0.0, 0.03))
    kit.log(well, POST_TOP, 0.075, m, segments=10, bark=False, hewn=4, top="flat", taper=0.95, wobble=0.06)
    # notch block / bearing for the axle
    kit.plank(well, 0.18, 0.12, 0.05, basis(Y, Z, (x - lean * 2.19 + (0.09 if x < 0 else -0.09), 2.19, 0.03)), bevel=0.006)
# axle log with rope coil and crank
kit.log(well, 2.16, 0.075, basis(X, Y, (-1.02, 2.19, 0.065)), segments=12, bark=True, wobble=0.08)
coil = []
for k in range(80):
    t_ = k / 79
    a = t_ * 2 * math.pi * 6
    coil.append((-0.18 + t_ * 0.33, 2.19 + 0.088 * math.cos(a), 0.065 + 0.088 * math.sin(a)))
kit.tube(well, coil, 0.014, ROPE, segments=6)
# rope end running down to the bucket hook point (the animated Rope node does the rest)
# crank (iron) on the right
kit.iron(well, 0.14, 0.03, 0.03, basis(X, Y, (1.18, 2.19, 0.065)))
kit.iron(well, 0.26, 0.03, 0.025, basis(Y, X, (1.25, 2.08, 0.065)))
kit.log(well, 0.16, 0.022, basis(X, Y, (1.25, 1.96, 0.065)), segments=8, bark=False, wobble=0.0)
# little gable roof on two rafters per side
RIDGE_Y, EAVE_Y, HALF_D = 2.86, 2.46, 0.72
for sx in (-1.06, 1.12):
    for sz in (-1, 1):
        a = Vector((0, RIDGE_Y - EAVE_Y, -sz * HALF_D))
        kit.plank(well, a.length + 0.08, 0.07, 0.05, basis(a, X, (sx, (RIDGE_Y + EAVE_Y) / 2, sz * HALF_D / 2)), bevel=0.006)
    kit.plank(well, 0.06 + HALF_D * 2 * 0.35, 0.07, 0.05, basis(Z, Y, (sx, 2.5, 0)), bevel=0.006)  # tie beam
kit.log(well, 2.5, 0.05, basis(X, Y, (-1.25, RIDGE_Y + 0.02, 0)), segments=8, bark=False, hewn=4, wobble=0.04)
slope = Vector((0, -(RIDGE_Y - EAVE_Y), HALF_D)).normalized()
L_slope = math.hypot(RIDGE_Y - EAVE_Y, HALF_D) + 0.12
for sz in (-1, 1):
    s = Vector((0, slope.y, slope.z * sz))
    normal = X.cross(s) * (-sz)
    boards = 11
    for i in range(boards):
        x = -1.28 + 2.62 * (i + 0.5) / boards
        centre = Vector((x, RIDGE_Y, 0)) + s * (L_slope / 2) + normal * 0.03
        kit.plank(well, L_slope, 2.62 / boards - 0.006, 0.022, basis(s, X, centre), bevel=0.004)
    # batten + nails
    centre = Vector((0.0, RIDGE_Y, 0)) + s * (L_slope * 0.55) + normal * 0.055
    kit.plank(well, 2.62, 0.07, 0.02, basis(X, s, centre), bevel=0.004)

obj = kit.finish_part(well)
os.makedirs(SRC, exist_ok=True)
propkit.save_blend(os.path.join(SRC, "StoneWell.blend"))
kit.bake_and_export([obj], "StoneWell", 4096, os.path.join(ROOT, "StoneWell.glb"), os.path.join(SRC, "textures", "baked"), ao_samples=96)
propkit.save_blend(os.path.join(SRC, "StoneWell_Game.blend"))
kit.preview([obj], os.path.join(SRC, "renders", "StoneWell_preview.png"), (3.2, 2.6, 4.2), (0, 1.1, 0))
print("BUILD_DONE")
