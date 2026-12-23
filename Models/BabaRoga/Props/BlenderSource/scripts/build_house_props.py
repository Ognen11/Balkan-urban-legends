"""Baba Roga house furniture: potion shelf, cake table, clothing cabinet, candle and its flame.
Run:  blender -b --python build_house_props.py -- <Props folder> [names...]
Each prop is authored in the local space of its Godot scene (same sizes, origins and
hinges as the old box version), so collisions, pickups and hiding spots stay valid."""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import house_art
from house_shapes import ROOT, SRC, TAU, TEX, X, Y, Z, Sheet, ball, blob, boards, box, build, dome, eyes, finish, hang_tag, moulding, radius_at, raised_panel, rosette
from propkit import DARK, IRON, ROPE, WOOD, Kit, basis, save_blend


# ====================================================================== potion shelf
BOTTLES = [  # position, (width, height) scale of the old bottle, colour, shape, fill, stopper, note
    ((-0.59, 0.5255, -0.12), (0.88, 1.02), "purple", "round", 0.62, "cork", "label"),
    ((-0.34, 0.5255, -0.045), (1.07, 0.80), "amber", "onion", 0.70, "cork", "tag"),
    ((-0.07, 0.5255, -0.15), (0.79, 1.24), "blue", "tall", 0.74, "wax", "label"),
    ((0.23, 0.5255, -0.102), (1.15, 0.72), "copper", "onion", 0.55, "wax", "label"),
    ((0.55, 0.5255, -0.12), (0.95, 1.17), "purple", "cone", 0.48, "cork", "label"),
    ((-0.56, 1.1955, -0.135), (0.89, 1.08), "amber", "round", 0.52, "wax", "label"),
    ((-0.27, 1.1955, -0.084), (1.13, 0.88), "copper", "round", 0.66, "cork", "label"),
    ((0.54, 1.1955, -0.11), (0.89, 1.25), "blue", "tall", 0.60, "cork", "label"),
]
SHAPES = {  # (radius, height) at scale 1; the old bottle was 0.107 wide in radius and 0.30 tall
    "round": [(0, 0.006), (0.040, 0.0), (0.070, 0.007), (0.098, 0.045), (0.107, 0.092), (0.099, 0.138), (0.070, 0.180), (0.040, 0.205), (0.0315, 0.225), (0.030, 0.258)],
    "onion": [(0, 0.010), (0.055, 0.0), (0.085, 0.006), (0.106, 0.045), (0.104, 0.090), (0.078, 0.135), (0.048, 0.168), (0.035, 0.200), (0.0315, 0.258)],
    "tall": [(0, 0.008), (0.062, 0.0), (0.078, 0.007), (0.084, 0.030), (0.086, 0.100), (0.083, 0.150), (0.066, 0.190), (0.040, 0.212), (0.031, 0.228), (0.030, 0.258)],
    "cone": [(0, 0.008), (0.078, 0.0), (0.097, 0.007), (0.100, 0.026), (0.086, 0.075), (0.066, 0.130), (0.046, 0.185), (0.034, 0.218), (0.0305, 0.258)],
}
LIQUID = {  # dark swirl, bright swirl (linear); they also glow faintly like the old bottles did
    "purple": ((0.10, 0.012, 0.13), (0.30, 0.05, 0.36)),
    "amber": ((0.26, 0.11, 0.010), (0.62, 0.31, 0.035)),
    "blue": ((0.010, 0.045, 0.17), (0.035, 0.16, 0.46)),
    "copper": ((0.26, 0.030, 0.006), (0.60, 0.115, 0.018)),
}
GLASS = {"purple": (0.12, 0.045, 0.15), "amber": (0.24, 0.13, 0.03), "blue": (0.02, 0.07, 0.20), "copper": (0.24, 0.06, 0.025)}
GLASS_ORDER = list(GLASS)


def bottle(kit, part, glass, index, spec):
    pos, (sw, sh), colour, shape, fill, stopper, note = spec
    rng = kit.rng
    b = Vector(pos)
    ctrl = [(r * sw, h * sh) for r, h in SHAPES[shape]]
    body = Kit.smooth_profile(ctrl, 4)
    neck, top = body[-1]
    lip = [(neck + 0.0065, top + 0.003), (neck + 0.0085, top + 0.009), (neck + 0.0065, top + 0.0155), (neck + 0.001, top + 0.017), (neck - 0.006, top + 0.017), (neck - 0.0065, top - 0.02)]
    g = GLASS_ORDER.index(colour)
    lean = lambda a, i, r, h: (r * (1 + 0.012 * math.sin(2 * a + index) * min(1, h / 0.05)), h)  # hand-blown
    kit.lathe(glass, b, body + lip, g, 32, warp=lean)
    # the liquid stands a glass thickness inside the bottle
    level = fill * top
    inner = [(max(r - 0.0045, 0.0), max(h, 0.006)) for r, h in body if h < level]
    inner[0] = (0.0, 0.0085)
    rim = radius_at(body, level) - 0.0045
    inner += [(rim, level), (rim - 0.004, level - 0.0022), (rim * 0.5, level - 0.003), (0.0, level - 0.003)]
    glow = lambda co: 0.42 + 0.78 * min(1.0, max(0.0, co.y / level)) ** 0.8
    kit.texel = 1.5
    kit.lathe(part, b, inner, "liquid_" + colour, 28, uv=2.2, tint_fn=glow, tint=(1, 1, 1, 1))
    # stopper
    seat = top + 0.017
    if stopper == "cork":
        r = neck - 0.0055
        cork = [(0.0, -0.022), (r * 0.94, -0.022), (r * 1.0, 0.0), (r * 1.12, 0.004), (r * 1.16, 0.021), (r * 1.06, 0.025), (0.0, 0.0255)]
        kit.lathe(part, b + Vector((rng.uniform(-.0008, .0008), seat, 0)), cork, "cork", 18, matrix=Matrix.Rotation(rng.uniform(-0.05, 0.05), 4, "Z"))
    else:  # poured sealing wax with runs down the neck
        runs = [(rng.uniform(0, TAU), rng.uniform(0.012, 0.036), rng.uniform(0.16, 0.26)) for _ in range(6)]
        r = neck + 0.0095

        def pour(a, i, rr, h):
            if i > 3:
                return rr * (1 + 0.03 * math.sin(3 * a + index)), h
            k = max(L * math.exp(-(((a - at + math.pi) % TAU - math.pi) / w) ** 2) for at, L, w in runs)
            return rr, h - (0.006 + k) * (1 - i / 4.0) - 0.0

        wax = [(r - 0.0075, -0.012), (r - 0.001, -0.010), (r + 0.0012, -0.006), (r + 0.0008, -0.002), (r - 0.001, 0.006), (r - 0.006, 0.014), (r * 0.55, 0.019), (0.0, 0.020)]
        kit.soft = True
        kit.lathe(part, b + Vector((0, seat, 0)), wax, "wax_red", 40, warp=pour)
        kit.soft = False
    # written label glued to the belly, or a paper tag on a string
    if note == "label":
        h0, h1 = 0.24 * top, 0.24 * top + 0.27 * top
        rows = [(radius_at(body, h0 + (h1 - h0) * t) + 0.0011, h0 + (h1 - h0) * t) for t in (0, .2, .4, .6, .8, 1)]
        r = max(q[0] for q in rows)
        half = (h1 - h0) * 1.52 / 2 / r
        turn = rng.uniform(-0.16, 0.16)
        torn = lambda a, i, rr, h: (rr + 0.0004 * math.sin(9 * a), h + (0.0014 * math.sin(31 * a + index) if i in (0, 5) else 0))
        kit.texel = 3.0
        kit.lathe(part, b, rows, "labels", 16, arc=(-math.pi / 2 - half + turn, -math.pi / 2 + half + turn), uv01=house_art.label_rect(index), warp=torn, tint=(1, 1, 1, 1))
    y = top - 0.012
    kit.texel = 1.6
    for k in range(2 if note == "label" else 3):  # twine round the neck
        ring = kit.ring_points(b + Vector((0, y - 0.004 * k, 0)), radius_at(body, y - 0.004 * k) + 0.0012, X, Z, 18)
        kit.tube(part, ring, 0.0019, ROPE, segments=5, close_ends=False)
    if note == "tag":
        front = Vector((0.004, y - 0.006, -(radius_at(body, y - 0.006) + 0.003)))
        slope = math.atan2(radius_at(body, 0.10 * sh) - neck, 0.12 * sh)
        string = [front, front + Vector((0.004, -0.012, -0.006)), front + Vector((0.006, -0.026, -0.016))]
        hang_tag(kit, part, Matrix.Translation(b), string, slope * 0.86, "labels", house_art.label_rect(index))
    kit.texel = 1.0


def build_potion_shelf():
    name = "PotionShelf"
    kit = Kit(TEX, seed=21, wood_tint=(1.0, 0.585, 0.285), wood_dark=1.40, dust=0.22, wear=0.8, weighted=True)
    kit.ao_distance, kit.shrink_hidden, kit.half_maps, kit.tone_size = 0.6, True, True, 2048
    kit.viewers = eyes((-2.4, -1.1, 0.0, 1.1, 2.4), (0.8, 1.35, 1.75), (-0.8, -2.2))
    rng = kit.rng
    for c, (c0, c1) in LIQUID.items():
        kit.no_dust.add(kit.register("liquid_" + c, c0, c1, scale=16.0, rough=0.22, bump=0.0, emit=0.16))
    kit.register("cork", (0.15, 0.080, 0.036), (0.36, 0.22, 0.11), scale=170.0, rough=0.92, bump=0.5)
    kit.register("wax_red", (0.13, 0.010, 0.010), (0.27, 0.025, 0.020), scale=30.0, rough=0.38, bump=0.04)
    kit.no_dust.add(kit.register_image("labels", "potion_labels.png", rough=0.93, bump=0.06))
    part = kit.new_part(name)
    glass = kit.new_part(name + "_Glass")
    # uprights: two boards deep, joined with pegs, standing on little feet
    for sx in (-1, 1):
        boards(kit, part, (0.068, 1.86, 0.462), (sx * 0.736, 0.975, -0.012), 3, 2)
        box(kit, part, (0.098, 0.07, 0.50), (sx * 0.736, 0.035, -0.006), bevel=0.008)
        for y in (0.49, 1.16, 1.81):  # shelf tenons wedged through the side
            for z in (-0.13, 0.09):
                box(kit, part, (0.02, 0.040, 0.075), (sx * 0.774, y, z), bevel=0.003)
        for y in (0.30, 0.82, 1.48):
            for z in (-0.19, 0.17):
                kit.nail(part, Vector((sx * 0.7705, y + rng.uniform(-.01, .01), z)), X * sx, 0.0075)
    # overlapping back boards, no gaps to see through
    for i in range(7):
        x = -0.603 + 0.201 * i
        box(kit, part, (0.213, 1.735, 0.024), (x, 0.965 + rng.uniform(-0.006, 0.006), 0.186 + (0.012 if i % 2 else 0.0)), bevel=0.003, loose=False)
    # shelves: three boards each; tops at the exact height the bottles and pickups stand on
    for y in (0.5255, 1.1955, 1.8455):
        at = -0.254
        for w in (0.148, 0.160, 0.150):
            box(kit, part, (1.395 if y < 1.8 else 1.40, 0.040, w - 0.002), (0, y - 0.020, at + w / 2), bevel=0.0045, loose=False)
            at += w
        for x in (-0.42, 0.42):  # battens underneath
            box(kit, part, (0.055, 0.026, 0.40), (x, y - 0.052, -0.02), bevel=0.004)
        # iron strap along the front edge, as before
        strap = Matrix.Translation((0, y - 0.0305, -0.2585)) @ basis(X, Y, (0, 0, 0))
        kit.iron(part, 1.44, 0.046, 0.007, strap)
        for x in (-0.66, -0.4, -0.13, 0.14, 0.41, 0.665):
            kit.nail(part, Vector((x + rng.uniform(-.01, .01), y - 0.0305 + rng.uniform(-.004, .004), -0.262)), -Z, 0.0085)
    # carved crest at the back
    sh = Sheet()
    n = 48
    wood = kit.wood_frame()
    crest = lambda t: 1.878 + 0.042 * (1 - abs(t)) + 0.030 * math.cos(t * math.pi * 3) * (1 - 0.4 * abs(t))
    lo_f, hi_f, lo_b, hi_b = [], [], [], []
    for i in range(n + 1):
        t = -1 + 2 * i / n
        x = t * 0.70
        for row, y, z in ((lo_f, 1.80, 0.150), (hi_f, crest(t), 0.150), (lo_b, 1.80, 0.176), (hi_b, crest(t), 0.176)):
            row.append(sh.v((x, y, z)))
    uv = lambda row: [wood(v.co.y - 1.865 + (v.co.z - 0.163) * 0.6, v.co.x) for v in row]
    sh.grid([lo_f, hi_f], [uv(lo_f), uv(hi_f)], WOOD, flip=False)
    sh.grid([hi_f, hi_b], [uv(hi_f), uv(hi_b)], WOOD, flip=False)
    sh.grid([hi_b, lo_b], [uv(hi_b), uv(lo_b)], WOOD, flip=False)
    for row_a, row_b, rev in ((lo_f, hi_f, False), (lo_f, hi_f, True)):
        i = -1 if rev else 0
        q = [lo_f[i], lo_b[i], hi_b[i], hi_f[i]] if not rev else [lo_f[i], hi_f[i], hi_b[i], lo_b[i]]
        sh.f(q, uv(q), WOOD)
    sh.commit(kit, part, tint=(1, 1, 1, 1))
    rosette(kit, part, 0.030, 0.005, Matrix.Translation((0, 1.905, 0.150)) @ Matrix.Rotation(math.pi, 4, "Y"))
    for i, spec in enumerate(BOTTLES):
        bottle(kit, part, glass, i, spec)
    mats = [Kit.simple_material("PotionGlass_" + c.capitalize(), GLASS[c], alpha=0.42, rough=0.07) for c in GLASS_ORDER]
    finish(kit, name, [part], 2048, [("preview", (1.3, 2.0, -2.9), (0, 0.96, 0)), ("bottles", (-0.25, 0.95, -1.05), (-0.18, 0.66, 0))],
           extras=[(glass, mats)])


# ====================================================================== cake table
def tapered_leg(kit, part, top, foot, w_top, w_foot):
    """Square leg, narrower at the foot, grain along its length."""
    top, foot = Vector(top), Vector(foot)
    d = foot - top
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    for v in tmp.verts:
        w = w_top if v.co.x < 0 else w_foot
        v.co = Vector((v.co.x * d.length, v.co.y * w, v.co.z * w))
    bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=0.006, segments=2, profile=0.5, affect="EDGES")
    kit.wood_mesh(part, tmp, basis(d, X, (top + foot) / 2))


def dollop(kit, part, at, r, h, kind, turn=0.0):
    """Piped cream rosette: a fluted swirl."""
    prof = [(0.0, 0.0), (r * 0.98, 0.0), (r * 1.06, h * 0.16), (r * 0.98, h * 0.34), (r * 0.76, h * 0.55), (r * 0.48, h * 0.74), (r * 0.22, h * 0.91), (0.0, h)]
    kit.lathe(part, at, prof, kind, 28, warp=lambda a, i, rr, hh: (rr * (1 + 0.15 * math.cos(7 * a + turn + 1.05 * i)), hh))


def build_cake_table():
    name = "CakeTable"
    kit = Kit(TEX, seed=33, wood_tint=(0.90, 1.12, 1.65), wood_dark=1.44, dust=0.12, wear=0.9, weighted=True)
    kit.wood_set, kit.wood_tiles = "wood_table_worn", 1.3
    kit.ao_distance, kit.shrink_hidden, kit.half_maps, kit.tone_size = 0.5, True, True, 1024
    kit.viewers = eyes((-2.0, -0.9, 0.05, 0.9, 2.0), (0.75, 1.35), (-1.7, -0.7, 0.7, 1.7))
    rng = kit.rng
    food = [
        kit.register("sponge", (0.080, 0.032, 0.012), (0.27, 0.125, 0.050), scale=230.0, rough=0.97, bump=0.9),
        kit.register("cream", (0.56, 0.47, 0.335), (0.74, 0.655, 0.50), scale=45.0, rough=0.46, bump=0.06),
        kit.register("cherry", (0.085, 0.003, 0.006), (0.22, 0.010, 0.014), scale=40.0, rough=0.16, bump=0.02),
        kit.register("beeswax", (0.30, 0.150, 0.032), (0.52, 0.300, 0.085), scale=90.0, rough=0.48, bump=0.06),
        kit.register("enamel", (0.50, 0.495, 0.455), (0.64, 0.63, 0.58), scale=9.0, rough=0.20, bump=0.02),
        kit.register("enamel_blue", (0.008, 0.024, 0.105), (0.020, 0.055, 0.205), scale=9.0, rough=0.20, bump=0.02),
        kit.register_image("doily", "doily.png", rough=0.96, bump=0.5),
    ]
    kit.no_dust.update(food)
    part = kit.new_part(name)
    # top: long boards between two breadboard ends, top face exactly at 0.78 like before
    boards(kit, part, (1.226, 0.042, 0.75), (0, 0.759, 0), 5, 2, gap=0.003, bevel=0.0045, loose=False)
    for sx in (-1, 1):
        box(kit, part, (0.060, 0.044, 0.752), (sx * 0.645, 0.758, 0), bevel=0.006, loose=False)
        for z in (-0.27, -0.09, 0.1, 0.28):  # dowels
            dome(kit, part, (sx * 0.645, 0.7797, z), Y, 0.0075, 0.0012, WOOD, 10)
    # apron, legs and an H stretcher
    for sz in (-1, 1):
        box(kit, part, (1.08, 0.095, 0.024), (0, 0.690, sz * 0.292), bevel=0.004, loose=False)
    for sx in (-1, 1):
        box(kit, part, (0.024, 0.095, 0.50), (sx * 0.578, 0.690, 0), bevel=0.004, loose=False)
        for sz in (-1, 1):
            tapered_leg(kit, part, (sx * 0.565, 0.738, sz * 0.278), (sx * 0.580, 0.0, sz * 0.290), 0.084, 0.060)
            for y in (0.665, 0.712):  # draw-bore pegs
                dome(kit, part, (sx * (0.565 + 0.0425), y, sz * 0.278), X * sx, 0.008, 0.0025, WOOD, 10)
                dome(kit, part, (sx * 0.566, y, sz * (0.278 + 0.0425)), Z * sz, 0.008, 0.0025, WOOD, 10)
        box(kit, part, (0.030, 0.046, 0.52), (sx * 0.5765, 0.175, 0), bevel=0.005, loose=False)
    box(kit, part, (1.135, 0.046, 0.030), (0, 0.175, 0), bevel=0.005, loose=False)

    # ---- everything below stands on the table at the old cake position
    c = Vector((0.05, 0.78, 0.0))
    kit.texel = 1.9
    # crocheted doily: a disc cut along the same scallops as the drawing
    sh = Sheet()
    n, R = 240, 0.292
    lift = 0.0016
    mid = sh.v(c + Vector((0, lift, 0)))
    rim_hi, rim_lo = [], []
    for i in range(n):
        a = TAU * i / n
        r = R * house_art.doily_edge(a)
        wav = 0.0007 * math.sin(9 * a) + 0.0006 * math.sin(23 * a)
        rim_hi.append(sh.v(c + Vector((r * math.cos(a), lift + wav, r * math.sin(a)))))
        rim_lo.append(sh.v(c + Vector((r * math.cos(a), -0.0005, r * math.sin(a)))))
    uv = lambda v: (0.5 + (v.co.x - c.x) / R / 2 * 0.995, 0.5 + (v.co.z - c.z) / R / 2 * 0.995)
    for i in range(n):
        j = (i + 1) % n
        sh.f((mid, rim_hi[j], rim_hi[i]), [uv(mid), uv(rim_hi[j]), uv(rim_hi[i])], "doily")
        sh.f((rim_hi[i], rim_hi[j], rim_lo[j], rim_lo[i]), [uv(rim_hi[i]), uv(rim_hi[j]), uv(rim_hi[j]), uv(rim_hi[i])], "doily")
    sh.commit(kit, part, tint=(1, 1, 1, 1))
    # white enamel plate with a cobalt rim, chipped down to the iron
    kit.texel = 1.6
    plate = [(0.0, 0.003), (0.150, 0.003), (0.156, 0.0015), (0.163, 0.004), (0.205, 0.0115), (0.232, 0.0205), (0.2415, 0.0235), (0.2442, 0.0262), (0.2415, 0.0285), (0.2315, 0.0262), (0.204, 0.0172), (0.190, 0.0145), (0.0, 0.0140)]
    kinds = ["enamel"] * 5 + ["enamel_blue"] * 4 + ["enamel"] * 3
    kit.lathe(part, c + Vector((0, lift - 0.001, 0)), plate, kinds, 72)
    for a, rr, size in ((0.5, 0.2425, 0.0075), (0.56, 0.2350, 0.0045), (2.2, 0.2430, 0.0055), (3.7, 0.2420, 0.0085), (3.82, 0.2430, 0.005), (5.3, 0.2360, 0.0060)):
        dome(kit, part, c + Vector((rr * math.cos(a), 0.0268, rr * math.sin(a))), Vector((0.25 * math.cos(a), 1, 0.25 * math.sin(a))), size, 0.0016, IRON, 9)
    # two crumbly sponge layers with cream squeezed out between them
    kit.texel, kit.soft = 2.0, True
    side = 0.192

    def crumb(seed):
        def warp(a, i, r, h):
            if r < 0.15:
                return r, h
            p = Vector((math.cos(a) * 3, h * 22, math.sin(a) * 3))
            return r + 0.0032 * kit._noise3(p, 2.6, seed) + 0.0018 * kit._noise3(p, 7.0, seed + 3), h
        return warp

    def layer(y0, y1, seed):
        rows = [(0.0, y0), (side - 0.004, y0), (side, y0 + 0.004)]
        rows += [(side + 0.001, y0 + (y1 - y0) * t) for t in (0.2, 0.35, 0.5, 0.65, 0.8)]
        rows += [(side, y1 - 0.004), (side - 0.004, y1), (0.0, y1)]
        kit.lathe(part, c, rows, "sponge", 72, warp=crumb(seed))

    layer(0.014, 0.084, 4.0)
    layer(0.098, 0.154, 9.0)

    def squeeze(a, i, r, h):
        k = 0.0034 * math.sin(5 * a + 1) + 0.0026 * math.sin(11 * a) + 0.0015 * math.sin(23 * a + 2)
        return (r + k * (1.0 if 0 < i < 6 else 0.0), h + 0.0022 * math.sin(7 * a + 0.8) + 0.0012 * math.sin(17 * a))

    kit.lathe(part, c, [(side - 0.012, 0.080), (side + 0.001, 0.0815), (side + 0.0058, 0.086), (side + 0.0070, 0.091), (side + 0.0056, 0.096), (side + 0.001, 0.1005), (side - 0.012, 0.102)], "cream", 96, warp=squeeze)
    # icing: smoothed on a turntable, running down the side in drips
    drips = []
    at = 0.0
    while at < TAU - 0.12:
        drips.append((at + rng.uniform(-0.05, 0.05), rng.choice((0.018, 0.032, 0.046, 0.062, 0.074)) * rng.uniform(0.85, 1.12), rng.uniform(0.060, 0.088)))
        at += rng.uniform(0.27, 0.42)

    def run(a):
        return 0.006 + max(L * math.exp(-(((a - m + math.pi) % TAU - math.pi) / w) ** 2 * 1.4) for m, L, w in drips)

    drop = [1.0, 1.0, 0.97, 0.90, 0.60, 0.28, 0.0]

    def pour(a, i, r, h):
        if i >= len(drop):
            return r, h
        L = run(a)
        fat = 0.0022 * min(1.0, L / 0.04) if 0 < i < 4 else 0.0
        return r + fat, h - L * drop[i]

    icing = [(side - 0.003, 0.1520), (side + 0.0022, 0.1525), (side + 0.0050, 0.1565), (side + 0.0052, 0.1610), (side + 0.0046, 0.1655), (side + 0.0042, 0.1690), (side + 0.0036, 0.1725), (side + 0.0005, 0.1775), (side - 0.0060, 0.1808)]
    icing += [(side - 0.014 - 0.0115 * k, 0.1822 + 0.0007 * (k % 2) + 0.00012 * k) for k in range(15)] + [(0.0, 0.1842)]
    kit.lathe(part, c, icing, "cream", 220, warp=pour)
    # piped rosettes round the edge; low ones in front of the birthday card
    for k in range(12):
        a = math.radians(15 + 30 * k)
        front = 55 < math.degrees(a) < 125
        behind = 190 < math.degrees(a) < 350
        big = 0.62 if front else 1.0
        p = c + Vector((0.160 * math.cos(a), 0.1815, 0.160 * math.sin(a)))
        dollop(kit, part, p, 0.0225 * big, 0.026 * big, "cream", turn=k)
        if behind and k not in (8, 9):  # thin beeswax church candles, burnt out
            tip = p + Vector((rng.uniform(-0.006, 0.006), 0.016 + rng.uniform(0.062, 0.088), rng.uniform(-0.006, 0.003)))
            foot = p + Vector((0, 0.012, 0))
            bend = (foot + tip) / 2 + Vector((rng.uniform(-0.0025, 0.0025), 0, rng.uniform(-0.002, 0.002)))
            kit.tube(part, [foot, bend, tip - Vector((0, 0.004, 0)), tip], 0.0042, "beeswax", segments=10, radii=[0.0042, 0.0040, 0.0043, 0.0030])
            for _ in range(2):
                b = rng.uniform(0, TAU)
                q = tip + Vector((0.0040 * math.cos(b), -0.003, 0.0040 * math.sin(b)))
                kit.tube(part, [q, q - Vector((0, 0.010, 0)), q - Vector((0, rng.uniform(0.018, 0.03), 0))], 0.0015, "beeswax", segments=6, radii=[0.0012, 0.0013, 0.0019])
            kit.tube(part, [tip - Vector((0, 0.001, 0)), tip + Vector((0.0004, 0.004, 0)), tip + Vector((0.0022, 0.0072, 0.0006))], 0.0007, DARK, segments=5)
        elif not front:  # sour cherries
            q = p + Vector((0, 0.0165, 0))
            kit.lathe(part, q, ball(0.0108, 0.92, 0.0022), "cherry", 16, matrix=Matrix.Rotation(rng.uniform(-0.3, 0.3), 4, "X") @ Matrix.Rotation(rng.uniform(-0.3, 0.3), 4, "Z"))
            lean = Vector((rng.uniform(-1, 1), 0, rng.uniform(-1, 1))).normalized()
            q += Vector((0, 0.0180, 0))
            kit.tube(part, [q, q + Vector((0, 0.012, 0)) + lean * 0.002, q + Vector((0, 0.022, 0)) + lean * 0.008], 0.0007, "sponge", segments=5, radii=[0.0006, 0.0006, 0.0010])
    kit.soft = False
    # crumbs that fell on the plate and the doily
    for i in range(34):
        a = rng.uniform(0, TAU)
        r = rng.choice((rng.uniform(0.196, 0.226), rng.uniform(0.196, 0.226), rng.uniform(0.245, 0.285)))
        h = 0.0155 + max(0.0, r - 0.204) * 0.33 if r < 0.24 else lift + 0.001
        k = rng.uniform(0.0011, 0.0034)
        blob(kit, part, c + Vector((r * math.cos(a), h + k * 0.5, r * math.sin(a))), (k, k * 0.7, k * 0.9), "sponge", i * 1.7)
    finish(kit, name, [part], 2048, [("preview", (1.15, 1.75, 1.75), (0, 0.52, 0)), ("cake", (0.27, 1.27, 0.62), (0.05, 0.86, 0))])


# ====================================================================== clothing cabinet
class Garment:
    """A shirt or coat on a hanger: front and back cloth joined at the sides, with folds that
    deepen towards the hem. t = -1..1 across, s = 0 shoulders .. 1 hem."""

    def __init__(self, kit, length, half, depth=0.05, neck=0.055, slope=0.058, flare=1.12, folds=4.5, amp=0.013, dip=0.035):
        self.kit, self.length, self.half, self.depth = kit, length, half, depth
        self.neck, self.slope, self.flare, self.folds, self.amp, self.dip = neck, slope, flare, folds, amp, dip
        self.ph = [kit.rng.uniform(0, TAU) for _ in range(6)]

    def top(self, t, back):
        tn = self.neck / self.half
        k = abs(t)
        if k > tn:
            return self.slope * (1 - (k - tn) / (1 - tn)) ** 0.9
        return self.slope - (0.008 if back else self.dip) * math.sqrt(max(0.0, 1 - (k / tn) ** 2))

    def point(self, t, s, back=False, lift=0.0):
        p = self.ph
        y0 = self.top(t, back)
        ease = s * s * (3 - 2 * s)
        d = 0.013 + (self.depth - 0.013) * min(1.0, ease * 2.2)
        bulge = d * max(0.0, 1 - abs(t) ** 3.2) ** 0.5
        a = self.amp * (0.16 + 0.84 * ease ** 0.7)
        q = 2 if back else 0
        fold = 0.72 * math.sin(self.folds * math.pi * t + p[q] + 0.5 * math.sin(2.6 * s + p[4])) + 0.28 * math.sin(self.folds * 1.9 * math.pi * t + p[q + 1])
        z = bulge + a * fold * max(0.0, 1 - abs(t) ** 6) + lift
        x = t * self.half * (1 + (self.flare - 1) * ease) + 0.006 * math.sin(3.0 * s + p[5]) * s
        y = y0 + s * (-self.length - y0) + 0.007 * s * math.cos(self.folds * math.pi * t + p[q])
        return Vector((x, y, -z if back else z))

    def body(self, part, matrix, kind, uvs=3.0, trim=None, tint=None, nx=26, ny=20):
        """trim(back, t, s) may return (kind, uv) to swap in embroidery."""
        sh = Sheet()
        ts = [math.sin(math.pi / 2 * (-1 + 2 * i / nx)) for i in range(nx + 1)]
        ss = [(j / ny) ** 1.15 for j in range(ny + 1)]
        u0 = self.kit.rng.random()
        front = [[sh.v(self.point(t, s)) for t in ts] for s in ss]
        back = [[front[j][i] if i in (0, nx) else sh.v(self.point(t, s, True)) for i, t in enumerate(ts)] for j, s in enumerate(ss)]
        for rows, is_back in ((front, False), (back, True)):
            for j in range(ny):
                for i in range(nx):
                    q = [(j + 1, i), (j + 1, i + 1), (j, i + 1), (j, i)]
                    if is_back:
                        q.reverse()
                    tm, sm = (ts[i] + ts[i + 1]) / 2, (ss[j] + ss[j + 1]) / 2
                    hit = trim(is_back, tm, sm) if trim else None
                    if hit:
                        k, fn = hit
                        uv = [fn(ts[b], ss[a]) for a, b in q]
                    else:
                        k = kind
                        uv = [(u0 + ts[b] * self.half * uvs + (0.5 if is_back else 0), -ss[a] * self.length * uvs) for a, b in q]
                    sh.f([rows[a][b] for a, b in q], uv, k)
        tn = self.neck / self.half
        for i in range(nx):  # close the shoulders, leave the neck open
            if abs(ts[i] + ts[i + 1]) / 2 > tn * 0.98:
                q = [front[0][i], front[0][i + 1], back[0][i + 1], back[0][i]]
                sh.f(q, [(u0 + v.co.x * uvs, v.co.z * uvs) for v in q], kind)
        sh.lining(0.0035)
        sh.commit(self.kit, part, matrix, tint=tint)

    def collar(self, part, matrix, kind, height, uvs=3.0, spread=0.006, tint=None, uv_fn=None):
        """Stand-up band following the neck opening."""
        sh = Sheet()
        tn = self.neck / self.half
        n = 12
        loop = [self.point(-tn + 2 * tn * i / n, 0.0) for i in range(n + 1)]
        loop += [self.point(tn - 2 * tn * i / n, 0.0, True) for i in range(1, n)]
        m = len(loop)
        rows, uv = [], []
        run = [0.0]
        for i in range(m):
            run.append(run[-1] + (loop[(i + 1) % m] - loop[i]).length)
        for k in range(4):
            f = k / 3
            rows.append([sh.v(p + Vector((p.x / self.neck * spread * f, height * f - 0.004, (0.002 + spread * f) * (1 if p.z > 0 else -1)))) for p in loop])
            rows[-1].append(rows[-1][0])
            uv.append([(uv_fn(r, f * height) if uv_fn else (r * uvs, f * height * uvs)) for r in run])
        sh.grid(rows, uv, kind, flip=False)
        sh.lining(0.003)
        sh.commit(self.kit, part, matrix, tint=tint)

    def sleeve(self, part, matrix, side, kind, length, r0, r1, uvs=3.0, out=0.012, tint=None, cuff=None):
        """Swept tube that leaves the shoulder along its slope and then hangs down."""
        rng = self.kit.rng
        ph = [rng.uniform(0, TAU) for _ in range(4)]
        h = self.half
        ctrl = [  # x, y, in-plane radius, depth radius
            (0.79 * h, self.top(0.79, True) - 0.026, 0.017, 0.0105),
            (0.93 * h, self.top(0.93, True) - 0.034, r0 * 0.70, 0.0150),
            (h + 0.008, -0.056, r0 * 0.95, r0 * 0.44),
            (h + 0.015, -0.125, r0, r0 * 0.54),
            (h + 0.018 + out * 0.5, -0.130 - (length - 0.13) * 0.45, (r0 + r1) / 2, (r0 + r1) / 2 * 0.60),
            (h + 0.018 + out, -length, r1, r1 * 0.66),
        ]
        pts = []
        steps = 7
        for i in range(len(ctrl) - 1):
            p0, p1, p2, p3 = ctrl[max(i - 1, 0)], ctrl[i], ctrl[i + 1], ctrl[min(i + 2, len(ctrl) - 1)]
            for k in range(steps):
                t = k / steps
                pts.append([0.5 * (2 * b_ + (d - a_) * t + (2 * a_ - 5 * b_ + 4 * d - e) * t * t + (3 * b_ - a_ - 3 * d + e) * t ** 3) for a_, b_, d, e in zip(p0, p1, p2, p3)])
        pts.append(list(ctrl[-1]))
        n, m = len(pts) - 1, 24
        sh = Sheet()
        vs, uv, run = [], [], 0.0
        for j, (x, y, ra, rb) in enumerate(pts):
            q, w = pts[min(j + 1, n)], pts[max(j - 1, 0)]
            d = Vector((q[0] - w[0], q[1] - w[1])).normalized()
            if j:
                run += math.dist((x, y), pts[j - 1][:2])
            f = j / n
            e1 = Vector((-d.y, d.x, 0.0))
            row = []
            for i in range(m):
                a = TAU * i / m
                # folds: long ones that twist down the arm, and drag lines below the shoulder
                fold = 0.55 * math.sin(2 * a + 4.6 * f + ph[0]) + 0.45 * math.sin(3 * a - 6.5 * f + ph[1])
                drag = math.sin(f * 24 + 2.2 * math.cos(a + ph[2])) * math.sin(math.pi * min(1.0, f * 1.10)) ** 0.8
                ease = min(1.0, f * 2.6)
                c = Vector((x, y, 0.009 * f * math.sin(2.6 * f + ph[3])))
                p = c + e1 * (ra * (1 + (0.045 * fold + 0.035 * drag) * ease) * math.cos(a)) + Vector((0, 0, rb * (1 + (0.34 * fold + 0.20 * drag) * ease) * math.sin(a)))
                p.x *= side
                row.append(sh.v(p))
            vs.append(row + [row[0]])
            uv.append([(i / m * TAU * r0 * uvs + 0.37 * side, -run * uvs) for i in range(m + 1)])
        cap = sh.v(sum((v.co for v in vs[0][:-1]), Vector()) / m)
        flip = side < 0
        for i in range(m):
            q, u = [vs[0][i + 1], vs[0][i], cap], [uv[0][i + 1], uv[0][i], (uv[0][i][0], 0.03)]
            sh.f(q[::-1] if flip else q, u[::-1] if flip else u, kind)
        for j in range(n):
            for i in range(m):
                q = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
                if flip:
                    q.reverse()
                if cuff and j >= n - 3:
                    us, k = [cuff[1](b_ / m, (a_ - (n - 3)) / 3) for a_, b_ in q], cuff[0]
                else:
                    us, k = [uv[a_][b_] for a_, b_ in q], kind
                sh.f([vs[a_][b_] for a_, b_ in q], us, k)
        sh.lining(0.003)
        sh.commit(self.kit, part, matrix, tint=tint)

    def hanger(self, part, matrix, rail_y):
        """Bent wooden hanger with an iron hook over the rail (rail_y in garment space)."""
        kit = self.kit
        pts = [matrix @ Vector((t * self.half * 0.93, self.top(t, True) - 0.013 - (0.004 if abs(t) < 0.2 else 0), 0)) for t in (-1, -0.75, -0.5, -0.25, 0, 0.25, 0.5, 0.75, 1)]
        kit.tube(part, pts, 0.0095, WOOD, segments=8, radii=[0.007, 0.009, 0.0095, 0.010, 0.0105, 0.010, 0.0095, 0.009, 0.007])
        r = 0.0185
        base = Vector((0, self.top(0, True) - 0.012, 0))
        hook = [base, Vector((0, rail_y - r - 0.012, 0)), Vector((0.006, rail_y - r * 0.6, 0))]
        hook += [Vector((0, rail_y, 0)) + Vector((0, math.sin(a), math.cos(a))) * r for a in (0.0,)][:0]
        # the hook closes over the rail from the front
        hook = [base, Vector((0, rail_y - r - 0.010, -0.004)), Vector((0, rail_y - r * 0.55, -r * 0.92))]
        hook += [Vector((0, rail_y + r * math.sin(a), -r * math.cos(a))) for a in (0.0, 0.6, 1.2, 1.8, 2.4, 3.0, 3.5)]
        kit.tube(part, [matrix @ p for p in hook], 0.0028, IRON, segments=6)


def hang_apron(kit, part, x, rail, width, front, back, kind):
    """Woven apron folded over the rail, fringe at the front hem. rail = (y, z, radius)."""
    ry, rz, rr = rail
    rr += 0.0035
    sh = Sheet()
    nx = 20
    path = [(-1, back * (1 - k / 14)) for k in range(14)]
    arc = [math.pi - math.pi * k / 8 for k in range(9)]
    ph = [kit.rng.uniform(0, TAU) for _ in range(3)]
    rows, uv = [], []

    def add(y, z, down, dist, s):
        row, us = [], []
        for i in range(nx + 1):
            t = -1 + 2 * i / nx
            fold = 0.011 * min(1.0, down / 0.35) * (math.sin(3.4 * math.pi * t + ph[0] + 0.8 * down) + 0.4 * math.sin(7.1 * t + ph[1]))
            gather = 1 - 0.05 * min(1.0, down / 0.5) + 0.01 * math.sin(4 * down + ph[2])
            row.append(sh.v((x + t * width / 2 * gather, y - (0.006 * abs(t) ** 2 * down), z + s * (0.012 * min(1.0, down / 0.4)) + fold)))
            us.append(((t + 1) / 2, dist / (2 * width)))
        rows.append(row)
        uv.append(us)

    total = 0.0
    for k in range(14):
        d = back * (1 - k / 14)
        add(ry - d, rz - rr, d, back - d, -1)
    for a in arc:
        add(ry + rr * math.sin(a), rz + rr * math.cos(a), 0.0, back + (math.pi - a) * rr, 0)
    for k in range(1, 17):
        d = front * k / 16
        add(ry - d, rz + rr, d, back + math.pi * rr + d, 1)
    shift = 1.0 - uv[-1][0][1] % 1.0  # the pattern ends exactly at the front hem
    uv = [[(u, 1.0 - (v + shift)) for u, v in row] for row in uv]
    hem = [v.co.copy() for v in rows[-1]]
    sh.grid(rows, uv, kind, flip=True)
    sh.lining(0.003)
    sh.commit(kit, part, tint=(1, 1, 1, 1))
    for i in range(nx * 2):  # knotted fringe
        t = i / 2.0
        j = min(int(t), nx - 1)
        p = hem[j].lerp(hem[j + 1], t - j)
        e = p + Vector((kit.rng.uniform(-0.005, 0.005), -kit.rng.uniform(0.040, 0.055), kit.rng.uniform(-0.004, 0.004)))
        kit.tube(part, [p + Vector((0, 0.004, -0.0015)), p.lerp(e, 0.35), e], 0.0018, "fringe", segments=5, radii=[0.0022, 0.0026, 0.0012])


def build_clothing_cabinet():
    name = "ClothingCabinet"
    kit = Kit(TEX, seed=45, wood_tint=(0.86, 1.05, 1.55), wood_dark=1.57, dust=0.20, wear=0.8, weighted=True)
    kit.wood_set, kit.wood_tiles = "wood_table_worn", 1.6
    kit.ao_distance, kit.shrink_hidden, kit.half_maps, kit.tone_size = 0.30, True, True, 2048
    kit.viewers = eyes((-2.3, -1.0, 0.0, 1.0, 2.3), (0.45, 1.0, 1.25), (0.8, 2.2)) + eyes((-2.2, 2.2), (0.6, 1.05), (0.0, 0.4))
    kit.viewers += [(-0.37, 1.29, 0.14), (0.37, 1.29, 0.14), (0.0, 1.0, 0.2)]
    rng = kit.rng
    kit.register_textured("coat", "poly_wool_herringbone", (0.21, 0.066, 0.118), 1.0)
    kit.register_textured("linen", "rough_linen", (1.22, 0.74, 0.335), 1.0)
    kit.register("braid", (0.010, 0.008, 0.009), (0.035, 0.028, 0.030), scale=160.0, rough=0.9, bump=0.5)
    kit.register("fringe", (0.12, 0.012, 0.014), (0.26, 0.030, 0.030), scale=160.0, rough=0.95, bump=0.4)
    kit.register("brass", (0.18, 0.105, 0.030), (0.42, 0.28, 0.095), scale=60.0, rough=0.36, bump=0.06, metal=0.85)
    kit.register_image("apron", "folk_apron.png", rough=0.97, bump=0.35)
    kit.register_image("stitch", "shirt_stitch.png", rough=0.97, bump=0.35)
    kit.no_dust.update(("coat", "linen", "braid", "fringe", "apron", "stitch"))
    body = kit.new_part(name + "_Body")

    # ---------------------------------------------------------------- carcass
    for sx in (-1, 1):
        boards(kit, body, (0.040, 1.74, 0.700), (sx * 0.800, 1.075, -0.010), 5, 2)
        box(kit, body, (0.070, 1.76, 0.050), (sx * 0.800, 1.075, 0.345), bevel=0.006, loose=False)  # front stile
        box(kit, body, (0.052, 1.76, 0.050), (sx * 0.806, 1.075, -0.350), bevel=0.006, loose=False)  # back post
        for y in (0.33, 1.06, 1.900):  # rails framing the side
            box(kit, body, (0.024, 0.085, 0.66), (sx * 0.822, y, -0.005), bevel=0.005, loose=False)
    kit.texel = 0.75
    for i in range(9):  # overlapping back boards
        x = -0.700 + 0.175 * i
        box(kit, body, (0.186, 1.74, 0.020), (x, 1.075, -0.352 + (0.010 if i % 2 else 0.0)), bevel=0.0025, loose=False)
    boards(kit, body, (1.560, 0.034, 0.700), (0, 0.272, 0.0), 5, 2)  # floor
    boards(kit, body, (1.540, 0.034, 0.640), (0, 1.800, -0.020), 4, 2)  # top shelf
    boards(kit, body, (1.660, 0.030, 0.740), (0, 2.006, -0.004), 5, 2, stagger=0.001)  # lid
    kit.texel = 1.1
    # plinth with a moulded lip, standing on block feet
    for z in (0.372, -0.372):
        box(kit, body, (1.660, 0.170, 0.030), (0, 0.135, z), bevel=0.005, loose=False)
    for sx in (-1, 1):
        box(kit, body, (0.030, 0.170, 0.720), (sx * 0.8165, 0.135, 0), bevel=0.005, loose=False)
        for sz in (-1, 1):
            box(kit, body, (0.130, 0.060, 0.130), (sx * 0.783, 0.030, sz * 0.326), bevel=0.010, loose=False)
    ring = lambda w, d: [(-w, -d), (-w, d), (w, d), (w, -d)]
    lip = [(0.000, 0.000), (0.016, 0.000), (0.022, 0.006), (0.022, 0.014), (0.016, 0.020), (0.008, 0.026), (0.004, 0.036), (0.000, 0.040)]
    moulding(kit, body, ring(0.8315, 0.387), 0.212, lip)
    # cornice: cove and bead stepping out to the old outline
    cove = [(0.018 + 0.030 * (1 - math.cos(a)), 0.030 + 0.034 * math.sin(a)) for a in (0.0, 0.4, 0.8, 1.2, math.pi / 2)]
    cornice = [(0.000, 0.000), (0.010, 0.000), (0.014, 0.006), (0.014, 0.014), (0.010, 0.020), (0.018, 0.022)] + cove + [(0.054, 0.064), (0.058, 0.072), (0.058, 0.090), (0.052, 0.096), (0.000, 0.098)]
    moulding(kit, body, ring(0.832, 0.366), 1.940, cornice)
    box(kit, body, (1.560, 0.085, 0.036), (0, 1.911, 0.346), bevel=0.005, loose=False)  # rail above the doors
    chip = kit.wood_frame()
    for i in range(23):  # chip-carved row along that rail
        x = -0.704 + 0.064 * i
        sh = Sheet()
        z = 0.3642
        a, b, t, m = (sh.v((x - 0.026, 1.884, z)), sh.v((x + 0.026, 1.884, z)), sh.v((x, 1.930, z)), sh.v((x, 1.899, z + 0.0055)))
        uv = lambda v: chip(v.co.y - 1.9, v.co.x)
        for q in ((a, b, m), (b, t, m), (t, a, m)):
            sh.f(q, [uv(v) for v in q], WOOD)
        sh.commit(kit, body, tint=(1.05, 1.0, 0.95, 1))
    # clothes rail in turned cups
    rail_y, rail_z, rail_r = 1.700, -0.220, 0.0130
    kit.tube(body, [Vector((-0.785, rail_y, rail_z)), Vector((0, rail_y - 0.004, rail_z)), Vector((0.785, rail_y, rail_z))], rail_r, "brass", segments=12)
    for sx in (-1, 1):
        dome(kit, body, (sx * 0.781, rail_y, rail_z), X * -sx, 0.030, 0.012, IRON, 14)

    # ---------------------------------------------------------------- clothes
    kit.texel, kit.soft = 1.9, True
    hang = lambda x, turn: Matrix.Translation((x, 1.592, rail_z)) @ Matrix.Rotation(turn, 4, "Y")
    # plum wool coat with black braid
    coat = Garment(kit, 0.80, 0.166, depth=0.052, neck=0.052, slope=0.054, flare=1.10, folds=3.6, amp=0.018, dip=0.055)
    m = hang(-0.525, 0.09)
    ct = (1.0, 1.0, 1.0, 1)
    coat.body(body, m, "coat", 2.6, tint=ct)
    for side in (-1, 1):
        coat.sleeve(body, m, side, "coat", 0.56, 0.051, 0.046, 2.6, out=0.006, tint=ct)
    coat.collar(body, m, "coat", 0.030, 2.6, tint=(0.82, 0.82, 0.82, 1))
    braid = lambda pts, r=0.0032: kit.tube(body, [m @ p for p in pts], r, "braid", segments=6)
    for t in (-0.085, 0.030):  # both edges of the opening
        braid([coat.point(t * (1 + 0.5 * s) + (0.0 if s > 0.05 else 0.0), 0.015 + 0.975 * s, lift=0.0030) for s in [k / 22 for k in range(23)]])
    braid([coat.point(-0.97 + 1.94 * k / 40, 0.985, lift=0.0030) for k in range(41)])
    for k, s in enumerate((0.10, 0.21, 0.32, 0.43)):  # frogging and little brass buttons
        for side in (-1, 1):
            a = [coat.point(-0.028 + side * (0.05 + 0.34 * f), s + 0.012 * math.sin(math.pi * f), lift=0.0045) for f in (0, 0.25, 0.5, 0.75, 1.0)]
            braid(a, 0.0024)
            end = m @ coat.point(-0.028 + side * 0.40, s, lift=0.0055)
            dome(kit, body, end, m.to_3x3() @ Z, 0.0062, 0.0035, "braid", 9)
        dome(kit, body, m @ coat.point(-0.028, s, lift=0.0060), m.to_3x3() @ Z, 0.0085, 0.0060, "brass", 12)
    coat.hanger(body, m, rail_y - 1.592)
    # linen shirt with red embroidery down the chest and on the cuffs
    shirt = Garment(kit, 0.66, 0.156, depth=0.043, neck=0.050, slope=0.056, flare=1.16, folds=4.8, amp=0.019, dip=0.030)
    m = hang(-0.062, -0.12)
    lt = (1.0, 1.0, 1.0, 1)
    chest = lambda t, s: (0.5 + t / 0.44, 1 - s * shirt.length / (0.44 * shirt.half) * 0.5 * (40 / 64))
    shirt.body(body, m, "linen", 3.0, tint=lt, trim=lambda back, t, s: ("stitch", chest) if not back and abs(t) < 0.20 and s < 0.52 else (("stitch", lambda t2, s2: ((1 - s2) * shirt.length / 0.07 + 0.0, t2 * 1.45)) if s > 0.90 else None))
    for side in (-1, 1):
        shirt.sleeve(body, m, side, "linen", 0.50, 0.049, 0.050, 3.0, out=0.006, tint=lt, cuff=("stitch", lambda a, f: (f, a * 2.0)))
    shirt.collar(body, m, "stitch", 0.026, tint=lt, uv_fn=lambda r, h: (h / 0.026, r * 5.0))
    shirt.hanger(body, m, rail_y - 1.592)
    # woven apron over the rail, and an empty hanger
    hang_apron(kit, body, 0.340, (rail_y - 0.002, rail_z, rail_r), 0.31, 0.62, 0.48, "apron")
    spare = Garment(kit, 0.5, 0.150, slope=0.048)
    spare.hanger(body, hang(0.638, 0.25), rail_y - 1.592)
    kit.texel, kit.soft = 1.0, False

    # ---------------------------------------------------------------- doors (origin on the hinge)
    parts, origins = [body], {}
    for side, sx in (("DoorL", -1), ("DoorR", 1)):
        door = kit.new_part(f"{name}_{side}")
        kit.texel = 1.3
        hinge = Vector((sx * 0.762, 1.04, 0.375))
        cx = hinge.x - sx * 0.368
        for x in (hinge.x - sx * 0.052, hinge.x - sx * 0.684):  # stiles
            box(kit, door, (0.100, 1.650, 0.044), (x, 1.04, 0.375), bevel=0.005, loose=False)
        for y, h in ((0.268, 0.106), (1.040, 0.110), (1.812, 0.106)):  # rails, a hair thinner
            box(kit, door, (0.545, h, 0.041), (cx, y, 0.375), bevel=0.004, loose=False)
        for y in (0.653, 1.427):  # fielded panels in both openings
            boards(kit, door, (0.556, 0.690, 0.016), (cx, y, 0.370), 3, 0, gap=0.0006, bevel=0.0012, loose=False)
            raised_panel(kit, door, 0.500, 0.628, 0.0125, 0.046, Matrix.Translation((cx, y, 0.3782)))
            bead = [(cx - 0.2665, y - 0.3305), (cx + 0.2665, y - 0.3305), (cx + 0.2665, y + 0.3305), (cx - 0.2665, y + 0.3305)]
            for i in range(4):  # quarter-round bead where panel meets frame
                (x0, y0), (x1, y1) = bead[i], bead[(i + 1) % 4]
                kit.tube(door, [Vector((x0, y0, 0.3835)), Vector((x1, y1, 0.3835))], 0.0062, WOOD, segments=8)
        rosette(kit, door, 0.142, 0.0075, Matrix.Translation((cx, 1.427, 0.3904)))
        # forged strap hinges with a barrel on the pivot
        for y in (0.455, 1.625):
            kit.tube(door, [Vector((hinge.x + sx * 0.004, y - 0.052, 0.4005)), Vector((hinge.x + sx * 0.004, y + 0.052, 0.4005))], 0.0075, IRON, segments=12)
            sh = Sheet()
            outline = [(0.000, 0.021), (0.030, 0.019), (0.110, 0.012), (0.150, 0.010), (0.172, 0.021), (0.196, 0.000)]
            pts = outline + [(a, -b) for a, b in reversed(outline[:-1])]
            hi = [sh.v((hinge.x - sx * a, y + b, 0.4020)) for a, b in pts]
            lo = [sh.v((hinge.x - sx * a, y + b, 0.3965)) for a, b in pts]
            uv = lambda v: (v.co.x * 0.7, v.co.y * 0.7)
            order = hi if sx > 0 else list(reversed(hi))
            order = list(reversed(order))
            sh.f(order if (order[1].co - order[0].co).cross(order[2].co - order[1].co).z > 0 else list(reversed(order)), [uv(v) for v in (order if (order[1].co - order[0].co).cross(order[2].co - order[1].co).z > 0 else list(reversed(order)))], IRON)
            n = len(pts)
            for i in range(n):
                q = [hi[i], hi[(i + 1) % n], lo[(i + 1) % n], lo[i]]
                centre = Vector((hinge.x - sx * 0.09, y, 0.399))
                nrm = (q[1].co - q[0].co).cross(q[2].co - q[1].co)
                if nrm.dot(sum((v.co for v in q), Vector()) / 4 - centre) < 0:
                    q.reverse()
                sh.f(q, [uv(v) for v in q], IRON)
            sh.commit(kit, door)
            for a in (0.026, 0.080, 0.140):
                kit.nail(door, Vector((hinge.x - sx * a, y, 0.402)), Z, 0.0062)
        # turned brass knob on a rose, keyhole plate below; same spot as the old handles
        knob = Vector((hinge.x - sx * 0.676, 0.980, 0.3970))
        turn = Matrix.Rotation(math.radians(90), 4, "X")
        prof = Kit.smooth_profile([(0.024, 0.0, True), (0.025, 0.003), (0.021, 0.006, True), (0.0095, 0.008), (0.0085, 0.020), (0.013, 0.026), (0.027, 0.036), (0.0315, 0.048), (0.027, 0.060), (0.012, 0.067), (0.0, 0.068)], 3)
        kit.texel = 1.8
        kit.lathe(door, knob, prof, "brass", 26, matrix=turn)
        plate = [(-0.016, -0.034), (0.016, -0.034), (0.020, -0.012), (0.016, 0.014), (0.0, 0.032), (-0.016, 0.014), (-0.020, -0.012)]
        sh = Sheet()
        k0 = knob + Vector((0, -0.082, 0.0))
        hi = [sh.v(k0 + Vector((a, b, 0.0030))) for a, b in plate]
        lo = [sh.v(k0 + Vector((a, b, -0.001))) for a, b in plate]
        uv = lambda v: (v.co.x, v.co.y)
        sh.f(hi, [uv(v) for v in hi], "brass")
        for i in range(len(hi)):
            q = [hi[(i + 1) % len(hi)], hi[i], lo[i], lo[(i + 1) % len(hi)]]
            sh.f(q, [uv(v) for v in q], "brass")
        sh.commit(kit, door)
        hole = [Vector((k0.x, k0.y - 0.017, k0.z + 0.0034)), Vector((k0.x, k0.y + 0.002, k0.z + 0.0034))]
        kit.tube(door, hole, 0.0034, DARK, segments=8, radii=[0.0030, 0.0030])
        dome(kit, door, (k0.x, k0.y + 0.004, k0.z + 0.0028), Z, 0.0052, 0.0012, DARK, 12)
        kit.texel = 1.0
        parts.append(door)
        origins[door.name] = tuple(hinge)
    swing = {f"{name}_DoorL": ("Y", -1.12 * 1.35), f"{name}_DoorR": ("Y", 1.12 * 1.35)}
    finish(kit, name, parts, 2048, [("preview", (1.55, 1.75, 3.3), (0, 1.0, 0)), ("detail", (-0.25, 1.35, 1.35), (-0.33, 1.25, 0.37))], origins,
           poses=[("open", swing, (0.35, 1.55, 2.6), (0, 1.12, 0)), ("clothes", swing, (-0.05, 1.45, 0.95), (-0.12, 1.33, -0.2))])


# ====================================================================== candle
def build_candle():
    """Iron chamberstick with a burnt-down tallow candle. Flame is a separate model."""
    name = "CandleHolder"
    kit = Kit(TEX, seed=61, dust=0.25, wear=0.9, weighted=True)
    kit.ao_distance = 0.12
    kit.no_dust.add(kit.register("wax", (0.36, 0.235, 0.105), (0.56, 0.405, 0.205), scale=38.0, rough=0.42, bump=0.05))
    rng = kit.rng
    part = kit.new_part(name)
    # beaten iron dish
    beat = lambda a, i, r, h: (r * (1 + 0.006 * math.sin(5 * a + i)), h + (0.0011 * math.sin(3 * a + 1) if r > 0.07 else 0))
    dish = [(0.0, 0.0), (0.066, 0.0), (0.074, 0.002), (0.086, 0.012), (0.0925, 0.0205), (0.0945, 0.0225), (0.0925, 0.0240), (0.0890, 0.0225), (0.0820, 0.0125), (0.072, 0.0055), (0.0, 0.0045)]
    kit.lathe(part, (0, 0, 0), dish, IRON, 48, uv=0.9, warp=beat)
    cup = [(0.0565, 0.004), (0.0585, 0.006), (0.0560, 0.012), (0.0555, 0.026), (0.0585, 0.0315), (0.0600, 0.034), (0.0580, 0.036), (0.0530, 0.0345), (0.0525, 0.010)]
    kit.lathe(part, (0, 0, 0), cup, IRON, 36, uv=0.9)
    # finger ring with a thumb plate on top
    turn = Matrix.Rotation(math.radians(205), 4, "Y")
    mid = Vector((0.1165, 0.0305, 0))
    ring = kit.ring_points(mid, 0.0245, X, Y, 28)
    kit.tube(part, [turn @ p for p in ring], 0.0040, IRON, segments=8, close_ends=False)
    rest = Sheet()
    rows, uvs = [], []
    across = (-1, -0.6, -0.2, 0.2, 0.6, 1)
    for i in range(9):
        t = i / 8
        w = 0.0040 + 0.0088 * math.sin(math.pi * min(1.0, 0.10 + 0.84 * t)) ** 0.7
        x = 0.0930 + 0.0450 * t
        y = 0.0250 + 0.0345 * min(1.0, t / 0.42) ** 0.75 + 0.0050 * max(0.0, t - 0.55) ** 1.5 * 4
        rows.append([rest.v(turn @ Vector((x, y + 0.0016 * s * s, s * w))) for s in across])
        uvs.append([(0.3 + s * w * 0.9, t * 0.05) for s in across])
    rest.grid(rows, uvs, IRON, flip=False)
    rest.lining(0.0022)
    rest.commit(kit, part)
    # wax body: one continuous surface with runs, pooled in the cup and the dish
    kit.texel, kit.soft = 1.6, True
    runs = []
    for i in range(9):
        runs.append((TAU * (i + rng.uniform(-0.3, 0.3)) / 9, rng.choice((0.030, 0.055, 0.085, 0.120, 0.140)) * rng.uniform(0.9, 1.1), rng.uniform(0.085, 0.130), rng.uniform(0.0042, 0.0072)))
    low = 1.9  # the side that burnt down the most

    def melt(a, i, r, h):
        if r < 0.034 and h > 0.15:
            return r, h
        rim = 0.0060 * math.cos(a - low) + 0.0022 * math.sin(3 * a)
        k = max(0.0, (h - 0.10) / 0.078)
        add = 0.0
        for at, length, w, fat in runs:
            d = ((a - at + math.pi) % TAU - math.pi) / w
            end = 0.174 - length
            along = min(1.0, max(0.0, (h - end + 0.004) / 0.009))
            along = along * along * (3 - 2 * along)
            thick = 0.50 + 0.35 * (1 - min(1.0, max(0.0, (h - end) / length))) + 0.40 * math.exp(-((h - end - 0.006) / 0.0075) ** 2)
            add += (fat * along * thick * math.exp(-d * d)) ** 4
        lump = 0.0009 * math.sin(4 * a + h * 40) + 0.0006 * math.sin(7 * a - h * 65)
        return r + add ** 0.25 + lump, h - rim * k

    wall = [(0.0490 - 0.0058 * t, 0.034 + 0.138 * t) for t in [i / 26 for i in range(27)]]
    wax = [(0.0, 0.030), (0.0515, 0.030), (0.0520, 0.0335)] + wall + [(0.0420, 0.1752), (0.0392, 0.1768), (0.0358, 0.1752), (0.0318, 0.1700), (0.0240, 0.1655), (0.0120, 0.1640), (0.0, 0.1640)]
    kit.lathe(part, (0, 0, 0), wax, "wax", 132, warp=melt)
    spill = lambda a: max(math.exp(-(((a - at + math.pi) % TAU - math.pi) / w) ** 2) * k for at, w, k in ((0.8, 0.42, 1.0), (1.55, 0.26, 0.55), (3.6, 0.55, 0.85), (5.2, 0.24, 0.6)))
    pool = [(1.0, 0.0040), (0.985, 0.0066), (0.93, 0.0084), (0.80, 0.0094), (0.0, 0.0100)]
    kit.lathe(part, (0, 0, 0), pool, "wax", 72, warp=lambda a, i, f, h: (0.0560 + (0.0195 * spill(a) + 0.0008) * f, h + 0.0004 * math.sin(5 * a)))
    kit.soft = False
    # charred wick
    kit.tube(part, [Vector((0, 0.162, 0)), Vector((0.0006, 0.174, 0)), Vector((0.0022, 0.184, 0.0008)), Vector((0.0048, 0.190, 0.0012))], 0.0016, DARK, segments=7, radii=[0.0019, 0.0017, 0.0015, 0.0010])
    kit.texel = 1.0
    finish(kit, name, [part], 1024, [("preview", (0.24, 0.27, 0.36), (0, 0.088, 0))])


def build_flame():
    """Teardrop flame, UV.y runs 0 (wick) to 1 (tip); origin at the old flame centre."""
    name = "CandleFlame"
    kit = Kit(TEX, seed=62, weighted=True)
    part = kit.new_part(name)
    prof = Kit.smooth_profile([(0.0, -0.041), (0.0060, -0.0375), (0.0125, -0.0230), (0.0150, -0.0070), (0.0128, 0.0120), (0.0078, 0.0320), (0.0034, 0.0480), (0.0, 0.0600)], 3)
    kit.lathe(part, (0, 0, 0), prof, 0, 20, uv01=True, warp=lambda a, i, r, h: (r, h))
    obj = kit.finish_extra(part, [Kit.simple_material("Flame", (0, 0, 0), rough=1.0, emission=(1.0, 0.50, 0.11), strength=2.2)])
    obj.data.uv_layers["tile"].name = "UVMap"
    save_blend(os.path.join(SRC, f"{name}.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, f"{name}.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    print("BUILT", name, len(obj.data.polygons), "faces")


BUILDERS = {
    "PotionShelf": build_potion_shelf,
    "CakeTable": build_cake_table,
    "ClothingCabinet": build_clothing_cabinet,
    "CandleHolder": build_candle,
    "CandleFlame": build_flame,
}


if __name__ == "__main__":
    build(BUILDERS)
