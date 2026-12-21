"""Basement hiding crate (Models/Hiding/photo_crate.tscn).
Run:  blender -b --python build_photo_crate.py -- <Props folder>
Godot space: front (exit side) = +z, lid hinge at the back top edge (0, 1.34, -0.59)."""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import propkit
from propkit import Kit, basis

ROOT = sys.argv[sys.argv.index("--") + 1]
SRC = os.path.join(ROOT, "BlenderSource")
kit = Kit(os.path.join(SRC, "textures"), seed=11, wood_tint=(1.02, 0.92, 0.8), wood_dark=0.85)

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
W, D, H = 1.40, 1.20, 1.30
PT = 0.025          # panel plank thickness
BT = 0.022          # batten thickness
HINGE = Vector((0.0, 1.34, -0.59))

body = kit.new_part("PhotoCrate_Body")
lid = kit.new_part("PhotoCrate_Lid")

# ---------------------------------------------------------------- panels (horizontal planks)
rows = 7
pitch = (H - 0.01) / rows
for i in range(rows):
    w = pitch - 0.012
    y = 0.005 + pitch * (i + 0.5)
    for s in (-1, 1):
        # front / back run the full width
        kit.plank(body, W, w, PT, basis(X, Y, (0, y, s * (D / 2 - PT / 2))))
        # left / right fit between them
        kit.plank(body, D - 2 * PT, w, PT, basis(Z, Y, (s * (W / 2 - PT / 2), y, 0)))

# corner posts inside
for sx in (-1, 1):
    for sz in (-1, 1):
        kit.plank(body, H - 0.03, 0.075, 0.075, basis(Y, X, (sx * (W / 2 - PT - 0.0375), (H - 0.03) / 2 + 0.01, sz * (D / 2 - PT - 0.0375))))

# floor boards
for i in range(5):
    w = (D - 2 * PT) / 5
    kit.plank(body, W - 2 * PT, w - 0.006, 0.025, basis(X, Z, (0, 0.03, -D / 2 + PT + w * (i + 0.5))))
# two skids under the floor
for sx in (-0.45, 0.45):
    kit.plank(body, D, 0.08, 0.02, basis(Z, X, (sx, 0.01, 0)), bevel=0.004)


# ---------------------------------------------------------------- outer battens
def face_frame(normal, along, half_len, half_h, offset, flip_diag):
    """Rails + stiles + diagonal on one face. normal/along are unit vectors in xz."""
    n, a = Vector(normal), Vector(along)
    c = n * offset
    bw = 0.10
    # rails run the whole face
    for y in (0.065, H - 0.055):
        kit.plank(body, 2 * half_len, bw, BT, basis(a, Y, c + Y * y))
        for t in (-1, 1):
            for dy in (-0.025, 0.025):
                kit.nail(body, c + n * BT / 2 + a * t * (half_len - 0.045) + Y * (y + dy), n)
    # stiles between the rails
    y0, y1 = 0.065 + bw / 2, H - 0.055 - bw / 2
    for t in (-1, 1):
        kit.plank(body, y1 - y0, bw, BT, basis(Y, a, c + a * t * (half_len - bw / 2) + Y * (y0 + y1) / 2))
        for yy in (y0 + 0.12, (y0 + y1) / 2, y1 - 0.12):
            kit.nail(body, c + n * BT / 2 + a * t * (half_len - bw / 2) + Y * yy, n)
    # diagonal brace
    x0, x1 = -(half_len - bw), half_len - bw
    p0 = a * x0 * flip_diag + Y * y0
    p1 = a * x1 * flip_diag + Y * y1
    d = (p1 - p0)
    length = d.length - 0.05
    kit.plank(body, length, 0.09, BT * 0.9, basis(d, n.cross(d), c + (p0 + p1) / 2 - n * 0.002))
    for t in (0.12, 0.5, 0.88):
        kit.nail(body, c + n * (BT * 0.45) + p0 + d * t, n)


for s in (-1, 1):
    face_frame((0, 0, s), (1, 0, 0), W / 2, H / 2, D / 2 + BT / 2, s)
    face_frame((s, 0, 0), (0, 0, 1), D / 2 + BT, H / 2, W / 2 + BT / 2, -s)

# ---------------------------------------------------------------- iron corner brackets
for sx in (-1, 1):
    for sz in (-1, 1):
        for y, ydir in ((0.02, 1), (H - 0.005, -1)):
            for n, a, off in (((0, 0, sz), (1, 0, 0), D / 2 + BT), ((sx, 0, 0), (0, 0, 1), W / 2 + BT)):
                n, a = Vector(n), Vector(a)
                corner = Vector((sx * (W / 2 + BT), y, sz * (D / 2 + BT)))
                along = a * (-sx if a.x else -sz)
                centre = corner + along * 0.06 + Y * ydir * 0.075
                centre = centre - n * (centre.dot(n) - off - 0.003)
                kit.iron(body, 0.12, 0.15, 0.005, basis(along, Y, centre))
                for k in ((0.03, 0.03), (0.03, 0.11), (0.09, 0.05)):
                    p = corner + along * k[0] + Y * ydir * k[1]
                    p = p - n * (p.dot(n) - off - 0.006)
                    kit.nail(body, p, n, 0.007)

# ---------------------------------------------------------------- side handles (iron)
for sx in (-1, 1):
    n = Vector((sx, 0, 0))
    base = W / 2 + BT
    for z in (-0.16, 0.16):
        kit.iron(body, 0.05, 0.09, 0.006, basis(Z, Y, (sx * (base + 0.003), 0.97, z)))
        kit.iron(body, 0.055, 0.022, 0.022, basis(n, Y, (sx * (base + 0.03), 0.97, z)))
        kit.nail(body, (sx * (base + 0.006), 1.0, z), n, 0.007)
        kit.nail(body, (sx * (base + 0.006), 0.94, z), n, 0.007)
    kit.iron(body, 0.36, 0.022, 0.022, basis(Z, Y, (sx * (base + 0.055), 0.97, 0)))

# ---------------------------------------------------------------- hasp staple on the front
kit.iron(body, 0.09, 0.12, 0.006, basis(X, Y, (0, 1.12, D / 2 + BT + 0.003)))
kit.iron(body, 0.03, 0.04, 0.03, basis(X, Y, (0, 1.12, D / 2 + BT + 0.02)))
for dx in (-0.03, 0.03):
    for dy in (-0.04, 0.04):
        kit.nail(body, (dx, 1.12 + dy, D / 2 + BT + 0.006), Z, 0.006)
# back hinge leaves on the body
for x in (-0.36, 0.36):
    kit.iron(body, 0.05, 0.16, 0.005, basis(X, Y, (x, H - 0.09, -(D / 2 + BT + 0.003))))
    for dy in (-0.05, 0.02):
        kit.nail(body, (x, H - 0.09 + dy, -(D / 2 + BT + 0.006)), -Z, 0.007)

# ---------------------------------------------------------------- lid
LY = 1.318
boards = 6
span = D + 2 * BT
bw = span / boards
for i in range(boards):
    z = -span / 2 + bw * (i + 0.5)
    kit.plank(lid, W + 2 * BT + 0.01, bw - 0.008, 0.025, basis(X, Z, (0, LY, z)))
# battens on top
for x in (-0.47, 0.47):
    kit.plank(lid, span - 0.02, 0.10, BT, basis(Z, X, (x, LY + 0.0125 + BT / 2, 0)))
    for z in (-0.5, -0.25, 0.0, 0.25, 0.5):
        kit.nail(lid, (x, LY + 0.0125 + BT, z), Y, 0.007)
# cleats underneath (fit inside the walls, seen from inside when hiding)
for x in (-0.47, 0.0, 0.47):
    kit.plank(lid, D - 2 * PT - 0.03, 0.07, 0.03, basis(Z, X, (x, LY - 0.0125 - 0.015, 0)))
# hinge straps + knuckles
for x in (-0.36, 0.36):
    kit.iron(lid, 0.05, 0.42, 0.005, basis(X, Z, (x, LY + 0.015, -span / 2 + 0.21)))
    kit.iron(lid, 0.07, 0.03, 0.03, basis(X, Y, (x, LY - 0.005, -(D / 2 + BT + 0.012))))
    for z in (-0.55, -0.45, -0.33, -0.22):
        kit.nail(lid, (x, LY + 0.018, z), Y, 0.006)
# hasp hanging from the front edge
kit.iron(lid, 0.05, 0.22, 0.006, basis(Y, X, (0, LY - 0.08, D / 2 + BT + 0.012)))
kit.iron(lid, 0.05, 0.05, 0.006, basis(X, Z, (0, LY + 0.015, span / 2 - 0.02)))

body_obj = kit.finish_part(body)
lid_obj = kit.finish_part(lid, origin=HINGE)
lid_obj.parent = None

os.makedirs(SRC, exist_ok=True)
propkit.save_blend(os.path.join(SRC, "PhotoCrate.blend"))
kit.bake_and_export([body_obj, lid_obj], "PhotoCrate", 4096, os.path.join(ROOT, "PhotoCrate.glb"), os.path.join(SRC, "textures", "baked"), ao_samples=128)
propkit.save_blend(os.path.join(SRC, "PhotoCrate_Game.blend"))
kit.preview([body_obj, lid_obj], os.path.join(SRC, "renders", "PhotoCrate_preview.png"), (1.9, 1.9, 2.6), (0, 0.6, 0))
print("BUILD_DONE")
