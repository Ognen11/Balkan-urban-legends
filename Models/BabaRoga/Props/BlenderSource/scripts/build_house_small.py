"""Small things in the Baba Roga house: rocking chair, front door, place setting, salt line,
crooked cross, herb bundles and the flashlight battery.
Run:  blender -b --python build_house_small.py -- <Props folder> [names...]
Outer sizes and origins match the Godot-built versions they replace."""
import math
import os
import sys

import bpy  # noqa: F401  (has to be loaded before bmesh)
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise as mnoise
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from house_art import FONTS, noise as art_noise
from house_shapes import TAU, TEX, X, Y, Z, Sheet, ball, blob, box, build, dome, eyes, finish, loft, prism, rosette
from propkit import BARK, BONE, IRON, ROPE, WOOD, Kit, basis

ONE = Matrix.Identity(4)


def turn(kit, part, p0, p1, profile, segments=14, kind=WOOD):
    """Turned stick from p0 to p1 with the grain running along it. profile = [(0..1, radius)]."""
    p0, p1 = Vector(p0), Vector(p1)
    axis = (p1 - p0).normalized()
    side = axis.cross(X if abs(axis.x) < 0.9 else Y).normalized()
    up = axis.cross(side)
    length = (p1 - p0).length
    mean = sum(r for _, r in profile) / len(profile)
    grain = kit.wood_frame()
    tmp = bmesh.new()
    rows = [[tmp.verts.new(p0.lerp(p1, t) + (side * math.cos(TAU * j / segments) + up * math.sin(TAU * j / segments)) * r) for j in range(segments)] for t, r in profile]
    info = {}
    for i in range(len(rows) - 1):
        for j in range(segments):
            k = (j + 1) % segments
            f = tmp.faces.new((rows[i][j], rows[i][k], rows[i + 1][k], rows[i + 1][j]))
            at = [(j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1)]
            info[f] = [(TAU * mean * a / segments, profile[b][0] * length) for a, b in at]
    for row in (rows[0][::-1], rows[-1]):
        f = tmp.faces.new(row)
        info[f] = [((v.co - p0).dot(side), (v.co - p0).dot(up)) for v in f.verts]
    ends = {f for f in info if len(f.verts) > 4}
    kit._add_faces(part, tmp, ONE, kind, lambda f: [grain(a, b) for a, b in info[f]], base_tint=kit._tint(WOOD), recalc=False, flat_fn=lambda f: None if f in ends else info[f])


def rings(*spec):
    """Profile for turn(): plain numbers pairs, beads given as (t, radius, 'bead', half length)."""
    out = []
    for s in spec:
        if len(s) == 2:
            out.append(s)
            continue
        t, r, _, w = s
        base = out[-1][1]
        out += [(t - w, base), (t - w * 0.7, r * 0.86), (t, r), (t + w * 0.7, r * 0.86), (t + w, base)]
    return out


def painted(kit, part, L, W, T, m, kind, bevel=0.004):
    """Painted board: local x = length, y = width, z = thickness. The rough wood set has its grain along v."""
    tmp = bmesh.new()
    kit._box(tmp, L, W, T)
    bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=min(bevel, T * 0.3), segments=2, profile=0.5, affect="EDGES")
    u, v = kit.rng.random(), kit.rng.random()

    def uv(p, n):
        ax = max(range(3), key=lambda i: abs(n[i]))
        k = kit.wood_tiles or 1.3
        return (v + p[3 - ax] * k, u + p[0] * k) if ax != 0 else (u + p[1] * k, v + p[2] * k)

    kit._add_local(part, tmp, m, kind, uv)


# ------------------------------------------------------------------ rocking chair
def build_rocking_chair():
    name = "RockingChair"
    kit = Kit(TEX, seed=91, wood_tint=(0.90, 1.02, 1.32), wood_dark=0.86, dust=0.35, wear=0.9, weighted=True)
    kit.wood_set, kit.wood_tiles = "wood_table_worn", 1.7
    kit.ao_distance, kit.shrink_hidden = 0.25, True
    kit.viewers = eyes((-1.6, 0, 1.6), (0.6, 1.5), (-1.6, 0.1, 1.6))
    kit.register_textured("wool", "wool_boucle", (0.33, 0.050, 0.045), 1.0)
    kit.register_textured("patch", "rough_linen", (0.62, 0.52, 0.36), 1.0)
    part = kit.new_part(name)
    R, thick = 1.25, 0.046
    low = lambda z: R - math.sqrt(R * R - z * z)
    # rockers, sawn from a curved plank and worn flat underneath
    for sx in (-1, 1):
        zs = [-0.355 + 0.765 * i / 26 for i in range(27)]
        tip = lambda z: thick * min(1.0, 0.42 + 6.5 * min(z + 0.355, 0.410 - z))
        outline = [(z, low(z)) for z in zs] + [(z, low(z) + tip(z)) for z in reversed(zs)]
        prism(kit, part, outline, 0.030, basis(Z, Y, (sx * 0.200, 0, 0)), WOOD, 0.004)
    top = lambda z: low(z) + thick - 0.004
    leg = rings((0, 0.0125), (0.06, 0.0150), (0.20, 0.0165), (0.30, 0.0215, "bead", 0.022), (0.36, 0.0170), (0.55, 0.0215), (0.68, 0.0170), (0.74, 0.0225, "bead", 0.020), (0.80, 0.0175), (1.0, 0.0155))
    for sx in (-1, 1):
        for z, zt, xt in ((-0.235, -0.215, 0.200), (0.205, 0.150, 0.178)):
            turn(kit, part, (sx * 0.200, top(z), z), (sx * xt, 0.478, zt), leg)
        turn(kit, part, (sx * 0.200, 0.215, -0.228), (sx * 0.192, 0.235, 0.186), rings((0, 0.0085), (0.3, 0.0110), (0.5, 0.0150, "bead", 0.035), (0.7, 0.0110), (1, 0.0085)), 10)
    for y, z in ((0.255, -0.226), (0.345, -0.222)):
        turn(kit, part, (-0.199, y, z), (0.199, y, z), rings((0, 0.0085), (0.25, 0.0120), (0.42, 0.0165, "bead", 0.022), (0.5, 0.0145), (0.58, 0.0165, "bead", 0.022), (0.75, 0.0120), (1, 0.0085)), 12)
    turn(kit, part, (-0.186, 0.28, 0.179), (0.186, 0.28, 0.179), [(0, 0.0085), (0.5, 0.0120), (1, 0.0085)], 10)
    # seat: three old planks, sagging apart, front edge rounded by knees
    half = lambda z: 0.236 - 0.034 * (z + 0.27) / 0.46
    cuts = (-0.270, -0.118, 0.040, 0.190)
    for i, (z0, z1) in enumerate(zip(cuts, cuts[1:])):
        z0, z1 = z0 + 0.0014, z1 - 0.0014
        corner = 0.030 if i == 0 else 0.0
        pts = [(-half(z1), -z1), (half(z1), -z1)]
        if corner:
            for sx in (1, -1):
                arc = [(sx * (half(z0) - corner + corner * math.cos(a)), -(z0 + corner - corner * math.sin(a))) for a in (0, 0.5, 1.05, math.pi / 2)]
                pts += arc if sx == 1 else arc[::-1]
        else:
            pts += [(half(z0), -z0), (-half(z0), -z0)]
        pts = pts[::-1]
        m = Matrix.Translation((0, 0.492 + (-0.0018, 0.0008, 0.0)[i], 0)) @ Matrix.Rotation((0.006, -0.004, 0.003)[i], 4, "X") @ basis(X, -Z, (0, 0, 0))
        prism(kit, part, pts, 0.034, m, WOOD, 0.0075, 3)
        for sx in (-1, 1):  # pegs
            dome(kit, part, (sx * 0.17, 0.5085, (z0 + z1) / 2), Y, 0.0065, 0.0014, WOOD, 10)
    # back: two turned posts, crest rail with the carved protective rosette, spindles (one snapped)
    foot, head = lambda s: Vector((s * 0.183, 0.500, 0.160)), lambda s: Vector((s * 0.212, 1.045, 0.318))
    post = rings((0, 0.0150), (0.05, 0.0175), (0.16, 0.0225, "bead", 0.018), (0.20, 0.0170), (0.38, 0.0215), (0.44, 0.0180), (0.60, 0.0175), (0.70, 0.0220, "bead", 0.016), (0.78, 0.0175), (0.92, 0.0170))
    post += [(0.935, 0.0120), (0.950, 0.0190), (0.972, 0.0215), (0.990, 0.0165), (1.0, 0.0060)]
    for s in (-1, 1):
        turn(kit, part, foot(s), head(s), post, 16)
    lean = (head(1) - foot(1))
    lean.x = 0
    lean.normalize()
    centre = lambda t: Vector((0, 0.500, 0.160)).lerp(Vector((0, 1.045, 0.318)), t)
    plate = basis(X, lean, (0, 0, 0))  # local z = X x lean, towards the front or the back
    face = 1 if (plate.to_3x3() @ Z).z < 0 else -1
    at = lambda t: Matrix.Translation(centre(t)) @ plate
    n = 24
    wave = lambda u: 0.052 + 0.034 * math.exp(-(u / 0.33) ** 2) - 0.016 * math.exp(-((abs(u) - 0.62) / 0.15) ** 2)
    crest = [(-0.208 + 0.416 * i / n, -0.040 + 0.010 * math.cos(math.pi * (2 * i / n - 1))) for i in range(n + 1)]
    crest += [(0.208 - 0.416 * i / n, wave(1 - 2 * i / n)) for i in range(n + 1)]
    prism(kit, part, crest, 0.021, at(0.80), WOOD, 0.004)
    flip = ONE if face == 1 else Matrix.Rotation(math.pi, 4, "Y")
    rosette(kit, part, 0.030, 0.0030, at(0.80) @ Matrix.Translation((0, 0.020, face * 0.0106)) @ flip)
    for s in (-1, 1):  # small carved leaves beside it
        for k in range(3):
            c = Vector((s * (0.070 + 0.030 * k), 0.010 - 0.004 * k, face * 0.0106))
            kit.lathe(part, (0, 0, 0), [(0.0072, 0.0), (0.0055, 0.0022), (0.0, 0.0032)], WOOD, 10, matrix=at(0.80) @ Matrix.Translation(c) @ flip @ Matrix.Rotation(math.pi / 2, 4, "X"), cap=True)
    prism(kit, part, [(-0.193, -0.017), (0.193, -0.017), (0.193, 0.015), (-0.193, 0.015)], 0.018, at(0.185), WOOD, 0.004)
    stick = rings((0, 0.0062), (0.35, 0.0088), (0.5, 0.0120, "bead", 0.030), (0.65, 0.0088), (1, 0.0062))
    for i in range(5):
        x = -0.128 + 0.064 * i
        a, b = centre(0.20) + X * x, centre(0.745) + X * x * 1.10
        if i == 3:  # snapped: a stub below, a splinter above
            turn(kit, part, a, a.lerp(b, 0.30), [(0, 0.0062), (0.8, 0.0085), (0.86, 0.0070), (0.93, 0.0036), (1, 0.0010)], 9)
            turn(kit, part, b, a.lerp(b, 0.80), [(0, 0.0062), (0.7, 0.0078), (0.88, 0.0042), (1, 0.0008)], 9)
            continue
        turn(kit, part, a, b, stick, 10)
    # arms, polished by hands
    for s in (-1, 1):
        back = foot(s).lerp(head(s), 0.42)
        outline = [(-0.245, -0.024), (-0.236, -0.031), (-0.215, -0.033), (-0.10, -0.022), (0.05, -0.017), (0.232, -0.015), (0.232, 0.013), (0.05, 0.017), (-0.10, 0.022), (-0.215, 0.026), (-0.236, 0.021), (-0.245, 0.012)]
        m = Matrix.Translation((s * 0.212, back.y, 0)) @ basis(Z, X, (0, 0, 0))
        prism(kit, part, outline, 0.022, m, WOOD, 0.007, 3)
        turn(kit, part, (s * 0.212, 0.505, -0.198), (s * 0.212, back.y - 0.008, -0.196), rings((0, 0.0130), (0.12, 0.0150), (0.26, 0.0205, "bead", 0.04), (0.5, 0.0175), (0.72, 0.0125), (0.84, 0.0190, "bead", 0.035), (1, 0.0120)), 14)
    # flattened wool cushion with one linen patch, tied to the posts
    kit.soft, kit.texel = True, 1.3
    def pad(shrink, y, sag=0.0):
        pts = []
        for j in range(40):
            a = TAU * j / 40
            c, s = math.cos(a), math.sin(a)
            r = (abs(c) ** 5 + abs(s) ** 5) ** (-0.2)
            x, z = 0.170 * shrink * r * c, 0.165 * shrink * r * s
            pts.append(Vector((x + 0.004, y + 0.004 * mnoise.noise(Vector((x * 14, z * 14, 3))) - sag, z - 0.045)))
        return pts
    layers = [pad(0.86, 0.5105), pad(0.97, 0.5125), pad(1.0, 0.523), pad(0.985, 0.533), pad(0.93, 0.5405), pad(0.80, 0.5455), pad(0.55, 0.5440), pad(0.28, 0.5400), pad(0.05, 0.5385)]
    loft(kit, part, layers, "wool", caps=("wool", "wool"), uv=2.4)
    kit.tube(part, [p + (p - Vector((0.004, p.y, -0.045))).normalized() * 0.001 for p in [*pad(1.0, 0.5235), pad(1.0, 0.5235)[0]]], 0.0032, "wool", segments=6, close_ends=False)
    kit.soft, kit.texel = False, 1.0
    for s in (-1, 1):  # cushion ties
        p = foot(s).lerp(head(s), 0.055)
        kit.tube(part, kit.ring_points(p, 0.0205, X, Z, 16), 0.0022, ROPE, segments=5, close_ends=False)
        kit.tube(part, [Vector((s * 0.150, 0.526, 0.108)), Vector((s * 0.165, 0.531, 0.130)), p + Vector((-s * 0.006, 0, -0.019))], 0.0022, ROPE, segments=5)
        kit.tube(part, [p + Vector((0, 0, -0.021)), p + Vector((s * 0.012, -0.010, -0.030)), p + Vector((s * 0.016, -0.0155, -0.045))], 0.0020, ROPE, segments=5)
    finish(kit, name, [part], 2048, [("front", (1.10, 1.25, -1.70), (0, 0.50, 0.02)), ("back", (-1.25, 1.10, 1.60), (0, 0.50, 0.02))])


# ------------------------------------------------------------------ front door
def gouge(kit, part, pts, width, z, kind_edge, kind_core):
    """One claw stroke in the paint: raised splinters along a dark groove. pts = (x, y)."""
    n = len(pts)
    sh = Sheet()
    rows, uvs = [], []
    for i, (x, y) in enumerate(pts):
        t = i / (n - 1)
        w = width * math.sin(math.pi * min(1, 0.06 + 0.94 * t) ** 0.7) ** 0.6 * (1 + 0.35 * mnoise.noise(Vector((x * 60, y * 45, 1.0)))) + 0.0004
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        side = Vector((-d.y, d.x))
        row, uv = [], []
        for k, (s, up) in enumerate(((-1.0, 0.0002), (-0.72, 0.0022), (-0.30, 0.0004), (0.30, 0.0004), (0.72, 0.0022), (1.0, 0.0002))):
            row.append(sh.v((x + side.x * w * s, y + side.y * w * s, z - up)))
            uv.append((s * w * 3, t))
        rows.append(row)
        uvs.append(uv)
    sh.grid(rows, uvs, lambda i, j: kind_core if j == 2 else kind_edge, flip=True)
    bmesh.ops.recalc_face_normals(sh.bm, faces=sh.bm.faces)
    if sum(f.normal.z for f in sh.bm.faces) > 0:
        for f in sh.bm.faces:
            f.normal_flip()
    sh.commit(kit, part, tint=(1, 1, 1, 1))


def build_front_door():
    """Plank door, old green paint. +z is the outside, the hinges are at -x."""
    name = "FrontDoor"
    kit = Kit(TEX, seed=92, wood_tint=(0.52, 0.88, 0.60), wood_dark=0.72, dust=0.10, wear=0.95, weighted=True)
    kit.wood_set, kit.wood_tiles, kit.tone_size, kit.half_maps = "rough_wood", 1.0, 2048, True
    kit.chips = (2.2, 2.2, 0.42)
    kit.ao_distance, kit.shrink_hidden = 0.10, True
    kit.viewers = eyes((-0.8, 0.0, 0.8), (-0.6, 0.45), (-1.8, 1.8))
    kit.under[WOOD] = ((0.090, 0.060, 0.038), 0.90, 0.0)  # grey-brown wood where the paint is gone
    kit.register("raw", (0.24, 0.13, 0.062), (0.46, 0.29, 0.155), scale=90.0, rough=0.92, bump=0.5)
    kit.register("deep", (0.010, 0.006, 0.004), (0.035, 0.020, 0.012), scale=60.0, rough=0.95, bump=0.3)
    kit.register("brass", (0.16, 0.090, 0.026), (0.40, 0.26, 0.088), scale=60.0, rough=0.38, bump=0.06, metal=0.85)
    rng = kit.rng
    part = kit.new_part(name)
    W, H = 1.308, 2.318  # fills the 1.34 x 2.40 hole in the wall
    cuts = [rng.uniform(0.88, 1.12) for _ in range(6)]
    at = -W / 2
    for i, c in enumerate(cuts):  # six boards, every second one a step deeper
        w = c * W / sum(cuts)
        drop = rng.uniform(0.0, 0.010) if i not in (0, 5) else 0.002
        m = basis(Y, X, (at + w / 2, drop / 2, (0.003 if i % 2 else -0.003))) @ Matrix.Rotation(rng.uniform(-0.0012, 0.0012), 4, "Z")
        painted(kit, part, H - drop, w - 0.0035, 0.040, m, WOOD, 0.0055)
        at += w
    box(kit, part, (W - 0.03, H - 0.05, 0.010), (0, 0, 0), bevel=0.001, loose=False)  # nothing shows through the gaps
    back = -0.0235
    for y, h in ((0.880, 0.125), (-0.130, 0.110), (-0.930, 0.135)):  # ledges inside, clinched nails
        painted(kit, part, W - 0.090, h, 0.030, basis(X, Y, (0.004, y, back - 0.0145)) @ Matrix.Rotation(rng.uniform(-0.004, 0.004), 4, "Z"), WOOD, 0.0065)
        for k in range(6):
            for s in (-1, 1):
                kit.nail(part, (-W / 2 + W * (k + 0.5) / 6 + rng.uniform(-0.012, 0.012), y + s * h * 0.27, back - 0.0295), -Z, 0.0062)
    for y in (0.880, -0.130, -0.930):  # nail heads outside
        for k in range(6):
            for s in (-1, 1):
                kit.nail(part, (-W / 2 + W * (k + 0.5) / 6 + rng.uniform(-0.01, 0.01), y + s * 0.033 + (0.062 * s), 0.0190 + (0.003 if k % 2 else -0.003)), Z, 0.0070)
    # forged strap hinges outside, split into two curls at the end
    kit.texel = 1.3
    for y in (0.880, -0.930):
        n, L = 26, 0.86
        up = lambda t: 0.026 * (1 - 0.45 * t) + 0.007 * math.exp(-((t - 0.10) / 0.05) ** 2)
        edge = [(-W / 2 + 0.004 + L * i / n, up(i / n)) for i in range(n + 1)]
        outline = [(x, -h) for x, h in edge] + [(0.232, -0.012), (0.246, 0.0), (0.232, 0.012)] + [(x, h) for x, h in reversed(edge)]
        tmp = bmesh.new()
        front = [tmp.verts.new((x, h, 0.0055)) for x, h in outline]
        rear = [tmp.verts.new((x, h, -0.0045)) for x, h in outline]
        tmp.faces.new(front), tmp.faces.new(rear[::-1])
        for j in range(len(outline)):
            k = (j + 1) % len(outline)
            tmp.faces.new((front[j], rear[j], rear[k], front[k]))
        tmp.normal_update()
        bmesh.ops.bevel(tmp, geom=[e for e in tmp.edges if e.calc_face_angle(0.0) > 0.9], offset=0.0016, segments=1, affect="EDGES", clamp_overlap=True)
        kit.iron_mesh(part, tmp, Matrix.Translation((0, y, 0.0275)))
        for s in (-1, 1):
            curl = [Vector((0.205 + 0.030 * k / 5, y + s * (0.008 + 0.022 * (k / 5) ** 1.4), 0.0285)) for k in range(6)]
            curl += [Vector((0.235 + 0.027 * math.sin(a), y + s * (0.030 + 0.027 * (1 - math.cos(a)) * 0.9), 0.0285)) for a in (0.5, 1.1, 1.7, 2.4, 3.1, 3.8, 4.4)]
            kit.tube(part, curl, 0.0062, IRON, segments=7, radii=[0.0075] * 5 + [0.0070 - 0.0005 * k for k in range(8)])
        for x in (-0.58, -0.42, -0.23, -0.03, 0.15):
            kit.nail(part, (x, y, 0.0325), Z, 0.0100)
        kit.tube(part, [Vector((-W / 2 + 0.006, y - 0.040, 0.030)), Vector((-W / 2 + 0.006, y + 0.040, 0.030))], 0.0125, IRON, segments=12)
    # ring handle, worn bright, on a heart-shaped plate with the keyhole under it
    hx, hy, hz = 0.500, -0.150, 0.0225
    heart = []
    for k in range(36):
        a = TAU * k / 36
        heart.append((0.0038 * 16 * math.sin(a) ** 3, 0.0036 * (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a))))
    heart = heart[::-1]
    tmp = bmesh.new()
    front = [tmp.verts.new((x, y * 1.5 - 0.012, 0.0042)) for x, y in heart]
    rear = [tmp.verts.new((x, y * 1.5 - 0.012, -0.0030)) for x, y in heart]
    tmp.faces.new(front), tmp.faces.new(rear[::-1])
    for j in range(36):
        k = (j + 1) % 36
        tmp.faces.new((front[j], rear[j], rear[k], front[k]))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    kit.iron_mesh(part, tmp, Matrix.Translation((hx, hy, hz)))
    kit.lathe(part, (hx, hy + 0.012, hz + 0.004), [(0.0165, 0.0), (0.0160, 0.004), (0.0110, 0.008), (0.0100, 0.016), (0.0, 0.0185)], IRON, 18, matrix=Matrix.Rotation(math.pi / 2, 4, "X"))
    ring = [Vector((hx + 0.040 * math.sin(a), hy - 0.027 - 0.040 * math.cos(a) + 0.0, hz + 0.0125 + 0.010 * (0.5 + 0.5 * math.cos(a)))) for a in [TAU * k / 28 for k in range(29)]]
    kit.tube(part, ring, 0.0055, "brass", segments=9, close_ends=False)
    out = Matrix.Rotation(math.pi / 2, 4, "X")
    kit.lathe(part, (hx, hy - 0.155, hz - 0.004), [(0.0200, 0.0), (0.0200, 0.0050), (0.0185, 0.0066), (0.0, 0.0068)], IRON, 22, matrix=out @ Matrix.Diagonal((1.0, 1.0, 1.5, 1.0)))
    kit.lathe(part, (hx, hy - 0.148, hz + 0.0024), [(0.0052, 0.0), (0.0052, 0.0010), (0.0, 0.0011)], "deep", 14, matrix=out, cap=True)
    kit.lathe(part, (hx, hy - 0.161, hz + 0.0024), [(0.0030, 0.0), (0.0030, 0.0009), (0.0, 0.0010)], "deep", 10, matrix=out @ Matrix.Diagonal((1.0, 1.0, 3.2, 1.0)), cap=True)
    # inside: big box lock with a knob, and a wooden turn bar
    zi = back
    box(kit, part, (0.135, 0.105, 0.032), (0.505, hy + 0.105, zi - 0.0155), kind=IRON)
    box(kit, part, (0.120, 0.026, 0.020), (0.594, hy + 0.115, zi - 0.0155), kind=IRON)
    for dx in (-0.055, 0.055):
        for dy in (-0.040, 0.040):
            kit.nail(part, (0.505 + dx, hy + 0.105 + dy, zi - 0.0320), -Z, 0.0055)
    knob = Kit.smooth_profile([(0.0135, 0.0, True), (0.0140, 0.004), (0.0085, 0.009), (0.0080, 0.020), (0.0190, 0.028), (0.0235, 0.036), (0.0195, 0.044), (0.0, 0.0470)], 3)
    kit.lathe(part, (0.480, hy + 0.105, zi - 0.0315), knob, "brass", 22, matrix=Matrix.Rotation(-math.pi / 2, 4, "X"))
    kit.texel = 1.0
    # she has clawed at it from the inside: two rakes
    for cx, cy, long_, lean in ((0.02, 0.580, 0.42, -0.24), (-0.09, -0.500, 0.46, 0.17)):
        for k in range(4):
            x0 = cx + (k - 1.5) * 0.043 + rng.uniform(-0.004, 0.004)
            L = long_ * (0.78, 1.0, 0.94, 0.66)[k] * rng.uniform(0.94, 1.05)
            y0 = cy + long_ / 2 - (0.05, 0.0, 0.012, 0.07)[k]
            pts = []
            for i in range(26):
                t = i / 25
                pts.append((x0 + lean * L * t + 0.012 * math.sin(2.4 * t + k) + 0.0012 * rng.uniform(-1, 1), y0 - L * t))
            gouge(kit, part, pts, 0.0066 * (0.85, 1.1, 1.0, 0.75)[k], back - 0.0006, "raw", "deep")
    finish(kit, name, [part], 2048, [("outside", (0.95, 0.35, 3.5), (0, 0, 0)), ("inside", (-0.85, 0.35, -3.5), (0, 0, 0)), ("handle", (0.70, 0.02, 0.50), (0.46, -0.16, 0.02)), ("lock", (0.10, 0.20, -0.60), (0.35, 0.02, -0.03))])


# ------------------------------------------------------------------ place setting
def build_place_setting():
    """Enamel plate with the dried rest of a stew, a mug and a bent fork. Front is towards +z."""
    name = "PlaceSetting"
    kit = Kit(TEX, seed=93, dust=0.22, wear=0.9, weighted=True)
    kit.ao_distance = 0.08
    enamel = [kit.register("enamel", (0.50, 0.495, 0.455), (0.64, 0.63, 0.58), scale=9.0, rough=0.24, bump=0.02),
              kit.register("enamel_blue", (0.008, 0.024, 0.105), (0.020, 0.055, 0.205), scale=9.0, rough=0.24, bump=0.02)]
    for k in enamel:
        kit.wear_kinds.add(k)
        kit.under[k] = ((0.030, 0.017, 0.011), 0.62, 0.35)
    kit.no_dust.add(kit.register("stew", (0.016, 0.0055, 0.0030), (0.070, 0.024, 0.0085), scale=90.0, rough=0.34, bump=0.6))
    kit.no_dust.add(kit.register("lees", (0.018, 0.006, 0.006), (0.045, 0.014, 0.012), scale=40.0, rough=0.30, bump=0.1))
    rng = kit.rng
    part = kit.new_part(name)
    # plate, a little out of true
    dent = lambda a, i, r, h: (r * (1 + 0.004 * math.sin(2 * a + 0.4)), h + 0.0016 * math.sin(3 * a + 1) * (r / 0.13) ** 3)
    under = [(0.0, -0.0062), (0.070, -0.0062), (0.076, -0.0080), (0.080, -0.0078), (0.088, -0.0020), (0.118, 0.0062), (0.1285, 0.0082)]
    over = [(0.1310, 0.0092), (0.1300, 0.0106), (0.1180, 0.0088), (0.0900, 0.0010), (0.0800, -0.0036), (0.0, -0.0042)]
    prof = Kit.smooth_profile([(*p, i in (1, 2, 3)) for i, p in enumerate(under)] + over, 3)
    kinds = ["enamel_blue" if (r0 + r1) / 2 > 0.1235 else "enamel" for (r0, _), (r1, _) in zip(prof, prof[1:])]
    kit.lathe(part, (0, 0, 0), prof, kinds, 64, warp=dent)
    # stew: a dried pool that crept away from one side, lumps, and two small bones
    sh = Sheet()
    edge = lambda a: 0.058 + 0.016 * math.sin(a * 2 + 0.6) + 0.007 * math.sin(a * 5) + 0.004 * math.sin(a * 9 + 2) + 0.0022 * math.sin(a * 17) + 0.0015 * math.sin(a * 29 + 1)
    rows, uvs = [], []
    for i in range(9):
        t = i / 8
        row, uv = [], []
        for j in range(97):
            a = TAU * (j % 96) / 96
            r = edge(a) * t
            x, z = r * math.cos(a) + 0.006, r * math.sin(a) - 0.004
            y = -0.0040 + 0.0050 * (1 - t ** 4) * (0.75 + 0.5 * mnoise.noise(Vector((x * 45, z * 45, 0)))) - (0.0008 if i == 8 else 0)
            row.append(sh.v((x, y, z)) if j < 96 else row[0])
            uv.append((x * 3, z * 3))
        rows.append(row)
        uvs.append(uv)
    centre = rows[0][0]
    rows[0] = [centre] * 97
    sh.grid(rows, uvs, "stew", flip=True)
    for v in [v for v in sh.bm.verts if not v.link_faces]:
        sh.bm.verts.remove(v)
    sh.bm.normal_update()
    if sum(f.normal.y for f in sh.bm.faces) < 0:
        for f in sh.bm.faces:
            f.normal_flip()
    kit.texel = 1.4
    sh.commit(kit, part, tint=(1, 1, 1, 1))
    for k in range(7):
        a, d, r = rng.uniform(0, TAU), rng.uniform(0.010, 0.044), rng.uniform(0.0025, 0.0055)
        blob(kit, part, (d * math.cos(a), -0.0006, d * math.sin(a)), (r, r * 0.55, r * rng.uniform(0.7, 1.2)), "stew", k * 1.7)
    def bone(p, q, r):
        p, q = Vector(p), Vector(q)
        ts = (0, 0.05, 0.13, 0.24, 0.5, 0.76, 0.87, 0.95, 1)
        kit.tube(part, [p.lerp(q, t) + Y * 0.0016 * math.sin(math.pi * t) for t in ts], r, BONE, segments=10, radii=[r * k for k in (0.75, 1.55, 1.70, 1.0, 0.78, 1.0, 1.60, 1.45, 0.7)])
        d = (q - p).normalized().cross(Y) * r * 0.9
        for c in (p.lerp(q, 0.07), p.lerp(q, 0.93)):
            for s in (-1, 1):
                kit.lathe(part, c + d * s - Y * r * 1.0, ball(r * 1.12, 1.0, steps=6), BONE, 9)
    bone((-0.030, 0.0062, 0.026), (0.034, 0.0066, 0.004), 0.0033)
    bone((-0.019, 0.0066, -0.003), (0.021, 0.0064, -0.026), 0.0025)  # side by side: crossed bones read as a cross
    # mug: rolled rim, handle, a stain of something dark dried inside
    c = Vector((0.166, -0.0085, -0.078))
    mug = Kit.smooth_profile([(0.0, 0.0012, True), (0.031, 0.0012, True), (0.0335, 0.0, True), (0.0365, 0.0035), (0.0372, 0.020), (0.0372, 0.075), (0.0378, 0.0790), (0.0392, 0.0812), (0.0384, 0.0834), (0.0362, 0.0826), (0.0355, 0.0790), (0.0355, 0.012), (0.0330, 0.0062), (0.0, 0.0055, True)], 3)
    blue = lambda h0, h1: h0 > 0.076 and h1 > 0.076
    kit.lathe(part, c, mug, ["enamel_blue" if blue(a[1], b[1]) else ("lees" if (i > len(mug) * 0.66 and max(a[1], b[1]) < 0.017) else "enamel") for i, (a, b) in enumerate(zip(mug, mug[1:]))], 40)
    grip = [Vector((0.0365 + x, y, 0)) for x, y in ((0.0008, 0.0640), (0.010, 0.0665), (0.0195, 0.0600), (0.0215, 0.0450), (0.0180, 0.0300), (0.0090, 0.0215), (0.0008, 0.0200))]
    spin = Matrix.Translation(c) @ Matrix.Rotation(0.55, 4, "Y")
    # smooth the handle
    fine = []
    for i in range(len(grip) - 1):
        p0, p1, p2, p3 = grip[max(i - 1, 0)], grip[i], grip[i + 1], grip[min(i + 2, len(grip) - 1)]
        for t in (0, 0.33, 0.66):
            fine.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    kit.tube(part, [spin @ p for p in [*fine, grip[-1]]], 0.0042, "enamel_blue", segments=9)
    # iron fork, one tine bent aside
    kit.texel = 1.8
    fx, fy = -0.152, -0.0062
    kit.tube(part, [Vector((fx, fy + 0.0002, 0.098)), Vector((fx, fy + 0.0006, 0.092)), Vector((fx, fy + 0.0008, 0.050)), Vector((fx, fy + 0.0014, 0.005)), Vector((fx, fy + 0.0044, -0.022)), Vector((fx, fy + 0.0040, -0.032))], 0.004, IRON, segments=8, radii=[0.0030, 0.0054, 0.0042, 0.0026, 0.0025, 0.0040])
    kit.tube(part, [Vector((fx - 0.0100, fy + 0.0042, -0.036)), Vector((fx, fy + 0.0038, -0.0325)), Vector((fx + 0.0100, fy + 0.0042, -0.036))], 0.0027, IRON, segments=7)
    for k in range(4):
        x = fx + (k - 1.5) * 0.0066
        bend = 0.010 if k == 3 else 0.0
        pts = [Vector((x + bend * t ** 2, fy + 0.0040 - 0.0045 * math.sin(math.pi * t * 0.8) + 0.004 * t * t, -0.035 - 0.050 * t)) for t in (0, 0.2, 0.4, 0.6, 0.8, 1)]
        kit.tube(part, pts, 0.0017, IRON, segments=6, radii=[0.0021, 0.0019, 0.0018, 0.0017, 0.0014, 0.0007])
    kit.texel = 1.0
    finish(kit, name, [part], 1024, [("top", (0.05, 0.36, 0.34), (0.02, 0.01, 0)), ("low", (0.36, 0.20, -0.26), (0.05, 0.02, -0.02))])


# ------------------------------------------------------------------ salt line
def build_salt_line():
    """Line of salt across the doorway, scuffed through in one place. Lies on y = 0."""
    name = "SaltLine"
    kit = Kit(TEX, seed=94, dust=0.0, weighted=True)
    kit.ao_distance, kit.soft, kit.floor = 0.03, True, (0.045, 0.028, 0.018)
    kit.register("salt", (0.44, 0.42, 0.37), (0.80, 0.78, 0.72), scale=150.0, rough=0.72, bump=1.0)
    rng = kit.rng
    part = kit.new_part(name)
    L, W, step = 1.13, 0.17, 0.0034
    nx, nz = round(L / step), round(W / step)

    def height(x, z):
        """Height of the salt over the boards; below nothing the wood shows."""
        def n(scale, seed):
            return mnoise.noise(Vector((x * scale, z * scale, seed)))
        mid = 0.011 * math.sin(x * 5.0 + 0.5) + 0.007 * mnoise.noise(Vector((x * 14, 0, 3)))
        wide = 0.019 + 0.011 * mnoise.noise(Vector((x * 8, 0, 5)))  # poured by a shaking hand
        ridge = math.exp(-((z - mid) / wide) ** 2)
        skirt = math.exp(-((z - mid) / (wide * 2.1)) ** 2)
        body = 0.0100 * ridge * (0.75 + 0.9 * n(16, 2)) + 0.0036 * skirt
        ends = min(1.0, max(0.0, (L / 2 - abs(x)) / 0.09))
        gap = math.exp(-((x - 0.13 - z * 0.9) / 0.062) ** 4)  # a foot went through here
        body *= ends * (1 - 0.92 * gap)
        body += 0.0062 * math.exp(-(((x - 0.232) / 0.026) ** 2 + ((z + 0.026) / 0.020) ** 2))
        body += 0.0045 * math.exp(-(((x - 0.030) / 0.018) ** 2 + ((z - 0.030) / 0.022) ** 2))
        # grains: the thinner the salt, the more of the floor shows between them
        return body - 0.0021 + 0.0030 * n(75, 7) + 0.0034 * n(150, 11)

    hs = {(i, j): height(L * (i / nx - 0.5), W * (j / nz - 0.5)) for i in range(nx + 1) for j in range(nz + 1)}
    sh, made = Sheet(), {}

    def vert(i, j):
        if (i, j) not in made:
            jig = step * 0.36
            x, z = L * (i / nx - 0.5) + rng.uniform(-jig, jig), W * (j / nz - 0.5) + rng.uniform(-jig, jig)
            made[i, j] = sh.v((x, max(hs[i, j], 0.0), z))
        return made[i, j]

    for i in range(nx):
        for j in range(nz):
            quad = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            if sum(hs[q] > 0.0003 for q in quad) >= 2:
                corners = [vert(*q) for q in quad]
                sh.f(corners, [(v.co.x, v.co.z) for v in corners], "salt")
    for _ in range(1500):  # loose grains, thick along the line, most of them round the break
        x = rng.gauss(0.13, 0.085) if rng.random() < 0.35 else rng.uniform(-L / 2, L / 2)
        z = rng.gauss(0.0, 0.034)
        if abs(z) > W / 2 or abs(x) > L / 2 or height(x, z) > 0.0015:
            continue
        r, t = rng.uniform(0.0008, 0.0022), rng.uniform(0, 6.28)
        ring = [sh.v((x + r * math.cos(t + a), 0.0, z - r * math.sin(t + a))) for a in (0, 2.0, 4.1)]
        tip = sh.v((x, r * 1.1, z))
        for a in range(3):
            corners = [ring[a], ring[(a + 1) % 3], tip]
            sh.f(corners, [(v.co.x, v.co.z) for v in corners], "salt")
    sh.bm.normal_update()
    sh.commit(kit, part, tint=(1, 1, 1, 1))
    finish(kit, name, [part], 1024, [("top", (0.25, 0.50, 0.62), (0.06, 0, 0)), ("close", (0.20, 0.14, 0.24), (0.13, 0, 0))])


# ------------------------------------------------------------------ crooked cross
def branch(kit, part, p0, p1, r0, r1, bow=0.01, knots=2, seed=0.0, segments=11):
    """Peeled branch: bends a little, has cut-off knots, ends cut with a knife."""
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0).normalized()
    n1 = d.cross(Z).normalized()
    n = 18
    pts, radii = [], []
    for i in range(n + 1):
        t = i / n
        off = n1 * (bow * math.sin(math.pi * t) + 0.005 * mnoise.noise(Vector((t * 4, seed, 0)))) + Z * 0.004 * mnoise.noise(Vector((t * 4, seed, 7)))
        pts.append(p0.lerp(p1, t) + off)
        radii.append((r0 + (r1 - r0) * t) * (1 + 0.16 * mnoise.noise(Vector((t * 7, seed, 3)))) * (0.80 if i in (0, n) else 1.0))
    kit.tube(part, pts, (r0 + r1) / 2, "stick", segments=segments, radii=radii)
    for k in range(knots):
        t = (k + 0.7) / (knots + 0.4)
        c = p0.lerp(p1, t) + n1 * bow * math.sin(math.pi * t)
        side = (n1 * (1 if k % 2 else -1) + d * 0.55 + Z * (-0.5)).normalized()
        r = r0 * 0.46
        kit.tube(part, [c, c + side * r0 * 1.0, c + side * r0 * 1.5, c + side * r0 * 1.62], r, "stick", segments=8, radii=[r * 1.5, r * 1.1, r, r * 0.65])
    return pts


def build_crooked_cross():
    """Two branches lashed into a cross, hung crooked. Hangs flat on a wall behind it (+z), seen from -z."""
    name = "CrookedCross"
    kit = Kit(TEX, seed=95, dust=0.25, wear=0.5, weighted=True)
    kit.ao_distance = 0.10
    kit.register_textured("stick", "bark_willow_02", (0.95, 0.72, 0.50), 1.2)
    kit.register("red", (0.105, 0.006, 0.008), (0.25, 0.018, 0.018), scale=150.0, rough=0.95, bump=0.5)
    kit.register("garlic", (0.42, 0.36, 0.26), (0.66, 0.60, 0.48), scale=30.0, rough=0.62, bump=0.1)
    part = kit.new_part(name)
    rng = kit.rng
    lean = Matrix.Rotation(0.19, 4, "Z")
    p = lambda x, y, z=0.0: lean @ Vector((x, y, z))
    branch(kit, part, p(0.004, -0.425), p(-0.006, 0.425), 0.0215, 0.0165, 0.010, 3, 1.0)
    branch(kit, part, p(-0.262, 0.118, -0.030), p(0.262, 0.166, -0.030), 0.0180, 0.0145, -0.012, 2, 5.0)
    c = p(-0.004, 0.142, -0.015)
    # lashing: crossed turns both ways, then a few round the upright
    for diag in (1, -1):
        u = lean @ Vector((math.cos(0.80 * diag), math.sin(0.80 * diag), 0))
        for k in range(5):
            shift = lean @ Vector((-math.sin(0.80 * diag), math.cos(0.80 * diag), 0)) * (k - 2) * 0.0056
            ring = [c + shift + u * 0.0345 * math.cos(a) * (1 + 0.04 * math.sin(5 * a + k)) + Z * 0.0385 * math.sin(a) for a in [TAU * i / 24 for i in range(25)]]
            kit.tube(part, ring, 0.0027, ROPE, segments=6, close_ends=False)
    for k in range(4):
        q = p(-0.003, 0.098 - k * 0.0056)
        kit.tube(part, kit.ring_points(q, 0.0225, lean @ X, Z, 20), 0.0027, ROPE, segments=6, close_ends=False)
    kit.tube(part, [p(0.018, 0.086, -0.012), p(0.026, 0.060, -0.018), p(0.022, 0.020, -0.020), p(0.030, -0.012, -0.022)], 0.0025, ROPE, segments=6)
    # nail, and red thread with three garlic heads against evil
    kit.nail(part, p(-0.006, 0.392, -0.0190), -Z, 0.0090)
    for i, (x, drop) in enumerate(((-0.206, 0.085), (-0.170, 0.150), (0.190, 0.105))):
        y0 = 0.142 + 0.09 * x
        top = p(x, y0, -0.030)
        kit.tube(part, kit.ring_points(top, 0.0192, lean @ Y, Z, 16), 0.0016, "red", segments=5, close_ends=False)
        start = top + Vector((0, -0.018, -0.006))
        end = start + Vector((0.004 * (-1) ** i, -drop, 0.012))
        kit.tube(part, [start, start.lerp(end, 0.4) + Vector((0.003, 0, 0)), end], 0.0015, "red", segments=5)
        r = 0.0265 - 0.0025 * i
        body = Kit.smooth_profile([(0.0, 0.0, True), (r * 0.45, 0.0), (r * 0.98, r * 0.55), (r * 0.95, r * 1.05), (r * 0.45, r * 1.55), (r * 0.18, r * 2.0), (r * 0.15, r * 2.7), (0.0, r * 2.75)], 3)
        cloves = lambda a, s, rr, h: (rr * (1 + 0.075 * math.cos(6 * a + i) * min(1, rr / (r * 0.5))), h)
        kit.lathe(part, end + Vector((0, -r * 2.5, 0)), body, "garlic", 26, warp=cloves, matrix=Matrix.Rotation(0.10 * (-1) ** i, 4, "Z"))
    finish(kit, name, [part], 1024, [("front", (-0.35, 0.25, -1.25), (0, 0, 0)), ("knot", (-0.12, 0.26, -0.36), (0, 0.10, 0))])


# ------------------------------------------------------------------ herbs
def build_dried_herbs():
    """Bundles of dried herbs hung head down on a string between two nails. Wall behind at +z."""
    name = "DriedHerbs"
    kit = Kit(TEX, seed=96, dust=0.15, weighted=True)
    kit.ao_distance = 0.08
    kit.register("stalk", (0.105, 0.075, 0.032), (0.24, 0.175, 0.080), scale=60.0, rough=0.95, bump=0.3)
    kit.register("sage", (0.105, 0.120, 0.070), (0.235, 0.250, 0.165), scale=60.0, rough=0.97, bump=0.4)
    kit.register("nettle", (0.050, 0.060, 0.022), (0.135, 0.140, 0.055), scale=60.0, rough=0.97, bump=0.4)
    kit.register("lavender", (0.085, 0.055, 0.120), (0.200, 0.145, 0.245), scale=120.0, rough=0.97, bump=0.6)
    kit.register("wort", (0.26, 0.135, 0.018), (0.50, 0.32, 0.070), scale=90.0, rough=0.95, bump=0.5)
    kit.register("red", (0.105, 0.006, 0.008), (0.25, 0.018, 0.018), scale=150.0, rough=0.95, bump=0.5)
    rng = kit.rng
    part = kit.new_part(name)
    line = lambda x: 0.215 - 0.030 * (1 - (x / 0.275) ** 2)
    for s in (-1, 1):
        kit.nail(part, (s * 0.275, 0.216, -0.004), -Z, 0.0085)
        kit.tube(part, kit.ring_points((s * 0.275, 0.2145, 0.0), 0.0060, X, Y, 12), 0.0019, ROPE, segments=5, close_ends=False)
    kit.tube(part, [Vector((x, line(x), 0)) for x in [-0.270 + 0.54 * i / 26 for i in range(27)]], 0.0021, ROPE, segments=6)

    def leaf(at, along, normal, length, width, kind, curl):
        """One dry leaf: a folded, curled blade that is closed from both sides."""
        along = along.normalized()
        side = along.cross(normal).normalized()
        up = side.cross(along)
        sh = Sheet()
        rows, uvs = [], []
        for i in range(5):
            t = i / 4
            w = width * math.sin(math.pi * min(0.97, 0.10 + 0.86 * t) ** 0.8)
            mid = at + along * length * t + up * curl * length * t * t
            row = [mid - side * w + up * w * 0.55, mid, mid + side * w + up * w * 0.55]
            rows.append([sh.v(p) for p in row])
            uvs.append([(0, t), (width, t), (2 * width, t)])
        sh.grid(rows, uvs, kind)
        sh.lining(0.0006)
        sh.commit(kit, part, tint=None)

    bundles = ((-0.205, "sage", 11, 0.300), (-0.105, "wort", 13, 0.340), (0.000, "nettle", 11, 0.375), (0.110, "lavender", 17, 0.300), (0.208, "sage", 9, 0.330))
    for b, (bx, kind, count, size) in enumerate(bundles):
        tie = Vector((bx, line(bx) - 0.052, -0.012))
        sway = 0.05 * (-1) ** b
        # loop over the string and the winding round the stalks
        kit.tube(part, [tie + Vector((-0.006, 0.0, 0)), Vector((bx - 0.004, line(bx) - 0.004, -0.004)), Vector((bx, line(bx) + 0.003, 0.001)), Vector((bx + 0.004, line(bx) - 0.004, -0.003)), tie + Vector((0.006, 0, 0))], 0.0015, "red" if b % 2 else ROPE, segments=5)
        for k in range(5):
            kit.tube(part, kit.ring_points(tie + Y * (0.006 - 0.0034 * k), 0.0098 + 0.0006 * math.sin(k), X, Z, 14), 0.0018, "red" if b % 2 else ROPE, segments=5, close_ends=False)
        for s in range(count):
            a = TAU * s / count + rng.uniform(-0.25, 0.25)
            q = 0.0072 * math.sqrt(rng.uniform(0.15, 1))
            spread = rng.uniform(0.05, 0.17) if kind != "lavender" else rng.uniform(0.03, 0.11)
            out = Vector((math.cos(a), 0, math.sin(a) * 0.55 - 0.12))
            L = size * rng.uniform(0.78, 1.0) - 0.05
            root = tie + Vector((q * math.cos(a), rng.uniform(0.022, 0.040), q * math.sin(a)))
            pts = [root, tie + Vector((q * math.cos(a), 0, q * math.sin(a)))]
            for i in range(1, 6):
                t = i / 5
                pts.append(pts[1] + Vector((sway * L * t, -L * t, 0)) + out * spread * L * t ** 1.3 * 1.6)
            for v in pts:
                v.z = min(v.z, 0.004)
            r = rng.uniform(0.0011, 0.0017)
            kit.tube(part, pts, r, "stalk", segments=5, radii=[r, r, r, r * 0.9, r * 0.8, r * 0.7, r * 0.5])
            path = lambda t: pts[1 + min(4, int(t * 5))].lerp(pts[2 + min(4, int(t * 5))], t * 5 - min(4, int(t * 5)))
            down = (pts[-1] - pts[-2]).normalized()
            if kind == "lavender":
                for k in range(8):  # flower spike
                    t = 0.66 + 0.34 * k / 7
                    rr = 0.0042 * math.sin(math.pi * (0.18 + 0.72 * k / 7)) + 0.0010
                    blob(kit, part, path(min(t, 0.999)), (rr, rr * 1.15, rr), kind, k * 3.1 + s)
                continue
            for k in range(7 if kind != "wort" else 4):
                t = rng.uniform(0.20, 0.97)
                aa = rng.uniform(0, TAU)
                radial = Vector((math.cos(aa), 0, math.sin(aa)))
                if path(t).z > -0.004:
                    radial.z = -abs(radial.z)
                size_ = {"sage": 0.040, "nettle": 0.050, "wort": 0.026}[kind] * rng.uniform(0.7, 1.15)
                leaf(path(t), down * 0.9 + radial * rng.uniform(0.35, 0.9), radial, size_, size_ * {"sage": 0.17, "nettle": 0.25, "wort": 0.16}[kind], kind if kind != "wort" else "nettle", rng.uniform(-0.35, 0.35))
            if kind == "wort":  # yellow heads of St John's wort
                for k in range(7):
                    aa, d = rng.uniform(0, TAU), rng.uniform(0.0, 0.013)
                    rr = rng.uniform(0.0032, 0.0056)
                    blob(kit, part, path(rng.uniform(0.80, 0.995)) + Vector((d * math.cos(aa), 0, -abs(d * math.sin(aa)))), (rr, rr * 0.8, rr), "wort", k * 2.3 + s)
    finish(kit, name, [part], 1024, [("front", (-0.20, 0.02, -0.80), (0, 0.02, 0)), ("side", (-0.52, 0.05, -0.36), (-0.03, 0.02, 0))])


# ------------------------------------------------------------------ battery
def battery_label(path):
    """Wrap-round label of the made-up battery brand Vila (a mountain fairy)."""
    w, h = 1024, 768
    rng = np.random.default_rng(4)
    img = Image.new("RGB", (w, h), (196, 74, 18))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, w, 150), fill=(24, 22, 24))
    d.rectangle((0, 150, w, 168), fill=(214, 184, 112))
    d.rectangle((0, h - 74, w, h), fill=(24, 22, 24))
    d.rectangle((0, h - 86, w, h - 74), fill=(214, 184, 112))
    big = ImageFont.truetype(os.path.join(FONTS, "kurale.ttf"), 168)
    small = ImageFont.truetype(os.path.join(FONTS, "CourierPrime-Bold.ttf"), 52)
    for x in (256, 768):
        d.text((x, 395), "ВИЛА", font=big, fill=(238, 222, 182), anchor="mm", stroke_width=5, stroke_fill=(58, 14, 6))
        d.text((x, 545), "1,5 V", font=small, fill=(40, 14, 8), anchor="mm")
        d.text((x, 78), "+", font=ImageFont.truetype(os.path.join(FONTS, "CourierPrime-Bold.ttf"), 120), fill=(214, 184, 112), anchor="mm")
        star = []
        for k in range(16):
            a, r = TAU * k / 16 - math.pi / 2, (48 if k % 2 == 0 else 19)
            star.append((x + r * math.cos(a), 238 + r * math.sin(a)))
        d.polygon(star, fill=(238, 222, 182))
    a = np.asarray(img, np.float32) / 255
    grime = art_noise(h, w, 7, rng)[..., None]
    a *= 0.80 + 0.32 * grime
    speck = art_noise(h, w, 60, rng)[..., None]
    a = np.where(speck > np.quantile(speck, 0.988), np.array((0.42, 0.38, 0.33)), a)  # scuffed through to the steel
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)).save(path)


def build_battery():
    """Flashlight battery standing on y = 0, 0.018 thick and 0.096 tall like the old one."""
    name = "Battery"
    battery_label(os.path.join(TEX, "battery_label.png"))
    kit = Kit(TEX, seed=97, dust=0.0, weighted=True)
    kit.ao_distance = 0.04
    kit.register_image("label", "battery_label.png", rough=0.42, bump=0.04)
    kit.register("steel", (0.24, 0.235, 0.225), (0.46, 0.455, 0.44), scale=80.0, rough=0.38, bump=0.05, metal=0.9)
    kit.register("crust", (0.34, 0.44, 0.40), (0.72, 0.78, 0.72), scale=200.0, rough=0.95, bump=0.8)
    kit.register("seal", (0.012, 0.011, 0.011), (0.035, 0.032, 0.030), scale=60.0, rough=0.6, bump=0.1)
    part = kit.new_part(name)
    rng = kit.rng
    r = 0.0178
    kit.lathe(part, (0, 0, 0), [(0.0, 0.0012), (0.0125, 0.0012), (0.0138, 0.0), (0.0160, 0.0), (0.0176, 0.0012), (0.0176, 0.0030)], "steel", 40)
    kit.texel = 1.5
    dent = lambda a, i, rr, h: (rr - 0.0010 * math.exp(-(((a - 4.2) / 0.35) ** 2 + ((h - 0.062) / 0.010) ** 2)), h)
    side = [(r, 0.0030 + (0.0885 - 0.0030) * i / 14) for i in range(15)]
    kit.lathe(part, (0, 0, 0), side, "label", 44, uv01=(1, 0, 0, 1), warp=dent, tint=(1, 1, 1, 1))
    kit.texel = 1.0
    kit.lathe(part, (0, 0, 0), [(r, 0.0885), (0.0174, 0.0900), (0.0160, 0.0902)], "steel", 40)
    kit.lathe(part, (0, 0, 0), [(0.0160, 0.0902), (0.0158, 0.0892), (0.0085, 0.0892)], "seal", 40)
    kit.lathe(part, (0, 0, 0), Kit.smooth_profile([(0.0085, 0.0892, True), (0.0085, 0.0905, True), (0.0062, 0.0912), (0.0058, 0.0945), (0.0048, 0.0958), (0.0, 0.0960)], 3), "steel", 28)
    for k in range(26):  # it has leaked a little
        a = rng.gauss(0.8, 0.5)
        d = rng.uniform(0.0070, 0.0160)
        s = rng.uniform(0.0006, 0.0017)
        blob(kit, part, (d * math.cos(a), 0.0895, d * math.sin(a)), (s, s * 0.8, s), "crust", k * 1.3)
    finish(kit, name, [part], 512, [("front", (0.06, 0.13, -0.17), (0, 0.047, 0))])


BUILDERS = {"RockingChair": build_rocking_chair, "FrontDoor": build_front_door, "PlaceSetting": build_place_setting, "SaltLine": build_salt_line,
            "CrookedCross": build_crooked_cross, "DriedHerbs": build_dried_herbs, "Battery": build_battery}


if __name__ == "__main__":
    build(BUILDERS)
