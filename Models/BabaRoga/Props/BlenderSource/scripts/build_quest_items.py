"""Things from the quest line that the player picks up and holds in the hand: lighter, house key,
birthday card, photo print, world map, patient register and rakija bottle.
Run:  blender -b --python build_quest_items.py -- <Props folder> [names...]
Papers stand upright and face +z; the lighter faces -z and stands on y = 0; the clipboard lies on
y = 0 with its clip towards -z. Small metal things are built bigger and shrunk (kit.shrink)."""
import math
import os
import sys

import bpy  # noqa: F401  (has to be loaded before bmesh)
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import house_shapes
import quest_art
from house_shapes import TAU, TEX, X, Y, Z, Sheet, dome, finish, loft, oval, prism, rosette
from propkit import ROPE, Kit

RX = Matrix.Rotation(math.radians(90), 4, "X")   # lathe axis (+y) onto +z
MM = 0.005                                       # the lighter is built 5 times bigger


def metals(kit, glow=0.0):
    """Brass, bright and tarnished, and steel. Not fully metallic: the forest has little to reflect."""
    kit.register("brass", (0.20, 0.115, 0.034), (0.60, 0.41, 0.15), scale=9.0, rough=0.36, bump=0.05, metal=0.68, emit=glow)
    kit.register("old_brass", (0.075, 0.046, 0.017), (0.30, 0.19, 0.066), scale=14.0, rough=0.52, bump=0.12, metal=0.62, emit=glow)
    kit.register("steel", (0.10, 0.10, 0.105), (0.40, 0.40, 0.41), scale=10.0, rough=0.38, bump=0.06, metal=0.70)


def chimney(kit, part, at, r, wall, heights, slots, kind, tint_fn):
    """Round wind guard with upright slots between heights[1] and heights[2]."""
    per = 6
    cols = slots * per
    sh = Sheet()
    ring = lambda rr, h: [sh.v(at + Vector((rr * math.cos(TAU * j / cols), h, rr * math.sin(TAU * j / cols)))) for j in range(cols)]
    flare = (1.0, 1.0, 1.0, 1.05)
    out = [ring(r * k, h) for k, h in zip(flare, heights)]
    into = [ring(r * k - wall, h) for k, h in zip(flare, heights)]
    solid = lambda i, j: not (i == 1 and j % per >= 3)
    uv = lambda v: (math.atan2(v.co.z - at.z, v.co.x - at.x) * r, v.co.y)
    quad = lambda *vs: sh.f(vs, [uv(v) for v in vs], kind)
    for i in range(3):
        for j in range(cols):
            k = (j + 1) % cols
            if not solid(i, j):
                continue
            quad(out[i][j], out[i + 1][j], out[i + 1][k], out[i][k])
            quad(into[i][k], into[i + 1][k], into[i + 1][j], into[i][j])
            if i == 2 or not solid(i + 1, j):
                quad(out[i + 1][j], into[i + 1][j], into[i + 1][k], out[i + 1][k])
            if i > 0 and not solid(i - 1, j):
                quad(out[i][k], into[i][k], into[i][j], out[i][j])
            if not solid(i, (j - 1) % cols):
                quad(out[i][j], into[i][j], into[i + 1][j], out[i + 1][j])
            if not solid(i, k):
                quad(out[i][k], out[i + 1][k], into[i + 1][k], into[i][k])
    sh.commit(kit, part, tint_fn=tint_fn)


def build_lighter():
    """Petrol lighter of a camper who never came back: red enamel worn to the brass, a protective
    rosette on the front, a domed lid on a barrel hinge. Our own design, not a copy of a brand."""
    name = "Lighter"
    kit = Kit(TEX, seed=81, wear=1.0, weighted=True)
    kit.shrink = 0.001 / MM
    kit.ao_distance = 0.05
    metals(kit)
    kit.register("enamel", (0.20, 0.010, 0.008), (0.37, 0.026, 0.016), scale=6.0, rough=0.20, bump=0.02, metal=0.0)
    kit.wear_kinds.add("enamel")
    kit.under["enamel"] = ((0.34, 0.215, 0.075), 0.42, 0.62)
    kit.register("soot", (0.012, 0.011, 0.010), (0.06, 0.055, 0.05), scale=30.0, rough=0.95, bump=0.4)
    kit.register("wick", (0.10, 0.085, 0.06), (0.36, 0.32, 0.24), scale=60.0, rough=0.95, bump=0.6, stripes=70.0)
    body, lid = kit.new_part(name), kit.new_part("Lid")
    a, b, n = 20.0 * MM, 8.6 * MM, 2.9
    ring = lambda grow, y: oval(a + grow * MM, b + grow * MM, y * MM, n, 72)

    def on_case(x, y, lift=0.0):
        """Point on the front of the case (x, y in mm)."""
        z = b * (1 - min(abs(x * MM / a), 0.999) ** n) ** (1 / n)
        return Vector((x * MM, y * MM, -z - lift * MM))

    # case: brass foot band, bulged enamel, brass shoulder, open at the top
    case = [ring(-1.3, 0.0), ring(-0.2, 0.25), ring(0.45, 1.1), ring(0.55, 4.0), ring(0.25, 4.7), ring(0.05, 4.9)]
    kinds = ["brass"] * 5
    for i in range(1, 9):
        t = i / 8
        case.append(ring(0.05 + 0.42 * math.sin(math.pi * t), 4.9 + 28.4 * t))
        kinds.append("enamel")
    case += [ring(0.25, 33.5), ring(0.55, 34.1), ring(0.55, 37.6), ring(0.25, 38.3), ring(-0.75, 38.3), ring(-0.85, 36.0)]
    kinds += ["brass"] * 4 + ["old_brass"] * 2
    loft(kit, body, case, kinds, caps=("old_brass", None))
    for y in (35.05, 36.45):  # beaded lines round the shoulder
        line = oval(a + 0.62 * MM, b + 0.62 * MM, y * MM, n, 72)
        kit.tube(body, line + line[:1], 0.42 * MM, "brass", segments=6, close_ends=False)
    # filler screw underneath, with its slot
    down = Matrix.Rotation(math.pi, 4, "X")
    kit.lathe(body, (5 * MM, 0, 0), [(0.0, 0.55 * MM), (0.6 * MM, 0.55 * MM), (3.4 * MM, 0.5 * MM), (3.9 * MM, -0.2 * MM)][::-1], "steel", 24, matrix=down)
    prism(kit, body, [(-3.2 * MM, -0.4 * MM), (3.2 * MM, -0.4 * MM), (3.2 * MM, 0.4 * MM), (-3.2 * MM, 0.4 * MM)], 0.2 * MM, Matrix.Translation((5 * MM, -0.58 * MM, 0)) @ RX, "soot", bevel=0.04 * MM, segments=1)
    # rosette in the enamel, bent to the case, and a thin brass frame round the panel
    begin = len(body.bm.verts)
    rosette(kit, body, 8.4 * MM, 0.55 * MM, Matrix.Translation((0, 19.2 * MM, 0)) @ Matrix.Rotation(math.pi, 4, "Y"), "brass")
    body.bm.verts.ensure_lookup_table()
    for v in body.bm.verts[begin:]:
        v.co.z += on_case(v.co.x / MM, v.co.y / MM, 0.46 * math.sin(math.pi * max(0.0, min(1.0, (v.co.y / MM - 4.9) / 28.4)))).z
    bulge = lambda y: 0.05 + 0.42 * math.sin(math.pi * max(0.0, min(1.0, (y - 4.9) / 28.4)))
    frame = []
    for (cx, cy), start in (((12.0, 28.5), 0.0), ((-12.0, 28.5), 0.25), ((-12.0, 9.9), 0.5), ((12.0, 9.9), 0.75)):
        frame += [(cx + 2.6 * math.cos(TAU * (start + 0.25 * k / 6)), cy + 2.6 * math.sin(TAU * (start + 0.25 * k / 6))) for k in range(7)]
    for side in (1, -1):
        loop = [((x0 + (x1 - x0) * k / 8), (y0 + (y1 - y0) * k / 8)) for (x0, y0), (x1, y1) in zip(frame, frame[1:] + frame[:1]) for k in range(8 if math.hypot(x1 - x0, y1 - y0) > 4 else 1)]
        wire = [on_case(x, y, bulge(y) + 0.10) for x, y in loop]
        wire = [Vector((p.x, p.y, p.z * side)) for p in wire]
        kit.tube(body, wire + wire[:1], 0.32 * MM, "brass", segments=6, close_ends=False)
    # what you see with the lid open: steel insert, wind guard, wick, flint wheel between two ears
    loft(kit, body, [ring(-1.05, 35.0), ring(-1.05, 39.9), ring(-1.35, 40.35), ring(-1.8, 40.5)], "steel", caps=(None, "steel"))
    guard = Vector((-5.6 * MM, 40.4 * MM, 0))
    burnt = lambda p: 1.0 - 0.80 * max(0.0, min(1.0, (p.y / MM - 45.0) / 6.5))
    chimney(kit, body, guard, 5.4 * MM, 0.55 * MM, [0.0, 2.6 * MM, 9.2 * MM, 11.4 * MM], 9, "steel", burnt)
    kit.tube(body, [guard + Vector(p) * MM for p in ((0, 0, 0), (0.2, 4, 0.1), (0.5, 7.2, -0.1), (0.9, 9.4, 0.2))], 1.35 * MM, "wick", segments=9)
    dome(kit, body, guard + Vector((0.92, 9.3, 0.2)) * MM, (0.25, 1, 0.05), 1.5 * MM, 1.3 * MM, "soot", 9)
    axle = Vector((6.0 * MM, 46.2 * MM, 0))
    teeth = 34
    knurl = lambda ang, i, r, h: (r * (1.0 if int(round(ang / TAU * teeth * 2)) % 2 else 0.905) if 1 <= i <= 4 else r, h)
    w = 2.3 * MM
    kit.lathe(body, axle, [(1.0 * MM, -w), (3.9 * MM, -w), (4.35 * MM, -w * 0.82), (4.35 * MM, -w * 0.12), (4.35 * MM, w * 0.12), (4.35 * MM, w * 0.82), (3.9 * MM, w), (1.0 * MM, w)], "steel", teeth * 2, matrix=RX, warp=knurl)
    ear = [(-2.6, -6.2), (2.6, -6.2), (2.4, -1.5)] + [(2.0 * math.cos(t), 2.0 * math.sin(t)) for t in [math.pi * k / 8 for k in range(9)]] + [(-2.4, -1.5)]
    for s in (-1, 1):
        prism(kit, body, [(x * MM, y * MM) for x, y in ear], 0.7 * MM, Matrix.Translation(axle + Vector((0, 0, s * 3.0 * MM))), "steel", bevel=0.16 * MM, segments=1)
        dome(kit, body, axle + Vector((0, 0, s * 3.35 * MM)), (0, 0, s), 1.15 * MM, 0.55 * MM, "brass", 12)
    kit.lathe(body, (axle.x, 40.4 * MM, 0), [(1.7 * MM, 0.0), (1.7 * MM, 1.6 * MM), (1.3 * MM, 1.8 * MM), (0.0, 1.8 * MM)], "brass", 14)

    # lid: hollow, brass, a line of beads and an engraved ray pattern pressed into the dome
    hinge = Vector((-(a + 1.55 * MM), 38.6 * MM, 0))
    y0 = 38.75
    top = [(0.10, y0), (0.55, y0 + 0.5), (0.55, y0 + 3.4), (0.20, y0 + 4.0), (0.12, y0 + 12.5), (-0.35, y0 + 15.6), (-1.5, y0 + 18.2), (-3.4, y0 + 20.2), (-5.6, y0 + 21.4), (-7.6, y0 + 21.9)]
    lid_rings = [ring(-3.0, y0 + 18.4), ring(-1.2, y0 + 15.5), ring(-0.8, y0 + 12.0), ring(-0.8, y0 + 0.25), ring(-0.55, y0)] + [ring(g, y) for g, y in top]
    loft(kit, lid, lid_rings, ["old_brass"] * 4 + ["brass"] * 3 + ["brass"] * 7, caps=("old_brass", "brass"))
    line = oval(a + 0.62 * MM, b + 0.62 * MM, (y0 + 1.9) * MM, n, 72)
    kit.tube(lid, line + line[:1], 0.42 * MM, "brass", segments=6, close_ends=False)
    for side in (-1, 1):  # pressed rays
        for k in range(-5, 6):
            pts = []
            for t in (0.0, 0.25, 0.5, 0.75, 1.0):
                x, y = k * (2.9 - 0.75 * t), y0 + 5.4 + 9.6 * t
                grow = 0.12 - 0.47 * max(0.0, (y - y0 - 12.5) / 3.1)
                z = (b + grow * MM) * (1 - min(abs(x * MM / (a + grow * MM)), 0.999) ** n) ** (1 / n)
                pts.append(Vector((x * MM, y * MM, side * z)))
            kit.tube(lid, pts, 0.4 * MM, "old_brass", segments=6, radii=[k_ * MM for k_ in (0.16, 0.42, 0.46, 0.38, 0.14)])
    prism(kit, lid, [(-2.6 * MM, -0.9 * MM), (2.6 * MM, -0.9 * MM), (2.2 * MM, 0.7 * MM), (-2.2 * MM, 0.7 * MM)], 1.3 * MM,
          Matrix.Translation((a + 0.95 * MM, (y0 + 1.6) * MM, 0)) @ Matrix.Rotation(math.radians(90), 4, "Y"), "brass", bevel=0.3 * MM)
    # barrel hinge: two knuckles on the case, three on the lid, one pin
    for k in range(5):
        part = lid if k % 2 == 0 else body
        lo, hi = (-6.0 + 2.4 * k + 0.08) * MM, (-6.0 + 2.4 * (k + 1) - 0.08) * MM
        r = 1.35 * MM
        kit.lathe(part, hinge, [(0.0, lo), (r * 0.86, lo), (r, lo + 0.2 * MM), (r, hi - 0.2 * MM), (r * 0.86, hi), (0.0, hi)], "brass", 16, matrix=RX)
        leaf = [(0.0, 0.2 * MM), (1.9 * MM, 0.2 * MM), (1.9 * MM, 3.2 * MM), (1.2 * MM, 3.4 * MM), (0.0, 1.2 * MM)] if part is lid else [(0.0, -1.2 * MM), (1.2 * MM, -3.4 * MM), (1.9 * MM, -3.2 * MM), (1.9 * MM, -0.2 * MM), (0.0, -0.2 * MM)]
        prism(kit, part, leaf, hi - lo, Matrix.Translation(hinge + Vector((0, 0, (lo + hi) / 2))), "brass", bevel=0.12 * MM, segments=1)
    for s in (-1, 1):
        dome(kit, body, hinge + Vector((0, 0, s * 5.95 * MM)), (0, 0, s), 0.8 * MM, 0.5 * MM, "steel", 10)

    views = [("front", (0.055, 0.075, -0.165), (0, 0.030, 0)), ("back", (-0.12, 0.10, 0.12), (0, 0.030, 0))]
    turn = {"Lid": (Z, math.radians(118))}
    finish(kit, name, [body, lid], 1024, views, origins={"Lid": hinge},
           poses=[("open", turn, (0.075, 0.115, -0.120), (-0.006, 0.040, 0)), ("open_top", turn, (0.05, 0.150, 0.085), (-0.004, 0.044, 0))])


def spiral(centre, r0, r1, a0, a1, count):
    return [Vector((*centre, 0.0)) + Vector((math.cos(a), math.sin(a), 0)) * (r0 + (r1 - r0) * t) for t in [i / count for i in range(count + 1)] for a in [a0 + (a1 - a0) * t]]


def build_house_key():
    """Forged key of the witch's front door, 26 cm long, with red wool against the evil eye.
    Hangs in the well by its ring: ring centre at y = 0.048, tip at y = -0.143, bit towards +x."""
    name = "HouseKey"
    s = 3.0
    kit = Kit(TEX, seed=82, wear=0.9, weighted=True)
    kit.shrink = 1 / s
    kit.ao_distance = 0.06
    metals(kit, glow=0.10)
    kit.wear_kinds.add("old_brass")
    kit.under["old_brass"] = ((0.52, 0.345, 0.125), 0.36, 0.68)
    kit.register("wool", (0.11, 0.008, 0.008), (0.40, 0.035, 0.028), scale=26.0, rough=0.96, bump=0.7, stripes=55.0, emit=0.05)
    part = kit.new_part(name)
    metal = "old_brass"
    P = lambda x, y, z=0.0: Vector((x, y, z)) * s
    # ring, flattened and a little uneven from the hammer
    ring = []
    for i in range(44):
        a = TAU * i / 44
        ring.append([])
        r = 0.0590 + 0.0006 * math.sin(3 * a + 1) + 0.0005 * math.sin(7 * a)
        for j in range(12):
            t = TAU * j / 12
            c, h = math.cos(t), math.sin(t)
            w, d = 0.0078 + 0.0016 * max(0.0, -math.sin(a)) ** 3, 0.0056
            ring[-1].append(P((r + w * math.copysign(abs(c) ** 0.8, c)) * math.cos(a), 0.048 + (r + w * math.copysign(abs(c) ** 0.8, c)) * math.sin(a), d * math.copysign(abs(h) ** 0.8, h)))
    sheet = Sheet()
    grid = [[sheet.v(p) for p in row] for row in ring]
    for i in range(44):
        for j in range(12):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            sheet.f([grid[a % 44][b % 12] for a, b in q], [(0.0590 * s * TAU * a / 44, 0.007 * s * TAU * b / 12) for a, b in q], metal)
    sheet.commit(kit, part)
    # two scrolls curling out of the stem, a small ring where they meet
    for m in (-1, 1):
        lead = [P(m * 0.0235 * t, 0.0025 + 0.0120 * (1 - (1 - t) ** 2.2)) for t in (0.0, 0.12, 0.25, 0.4, 0.55, 0.7, 0.85)]
        curl = lead + [P(m * p.x, p.y) for p in spiral((0.0235, 0.041), 0.0265, 0.0065, math.radians(270), math.radians(270 + 440), 34)]
        kit.tube(part, curl, 0.0036 * s, metal, segments=9, radii=[(0.0052 - 0.0026 * i / (len(curl) - 1)) * s for i in range(len(curl))])
        dome(kit, part, curl[-1], (0, 0, 1), 0.0042 * s, 0.0030 * s, metal, 12)
        dome(kit, part, curl[-1], (0, 0, -1), 0.0042 * s, 0.0030 * s, metal, 12)
    # a post between the scrolls carries the small ring, which is brazed to the big one
    post = [(0.0095, 0.002), (0.0098, 0.0075), (0.0070, 0.0125), (0.0040, 0.0155), (0.0034, 0.030), (0.0036, 0.0365), (0.0066, 0.0395), (0.0072, 0.0420), (0.0066, 0.0445), (0.0036, 0.0475), (0.0032, 0.0740)]
    kit.lathe(part, (0, 0, 0), [(r * s, h * s) for r, h in post], metal, 20)
    small = [P(0.0130 * math.cos(TAU * k / 24), 0.0865 + 0.0130 * math.sin(TAU * k / 24)) for k in range(24)]
    kit.tube(part, small + small[:1], 0.0030 * s, metal, segments=8, close_ends=False)
    # stem: collar, twisted middle, second collar, tip
    collar = [(0.0, 0.004), (0.0085, 0.004), (0.0125, 0.0005), (0.0125, -0.0035), (0.0092, -0.0065), (0.0120, -0.0095), (0.0120, -0.0125), (0.0088, -0.0160), (0.0082, -0.0230)]
    waist = [(0.0084 + 0.0010 * math.sin(math.pi * i / 22), -0.0230 - 0.0500 * i / 22) for i in range(1, 23)]
    foot = [(0.0112, -0.0755), (0.0112, -0.0790), (0.0084, -0.0830), (0.0084, -0.1300), (0.0106, -0.1335), (0.0106, -0.1375), (0.0070, -0.1420), (0.0, -0.1434)]
    prof = [(r * s, h * s) for r, h in (collar + waist + foot)][::-1]
    twist = lambda a, i, r, h: (r * (1 + 0.13 * math.cos(4 * (a - h / s * 95.0)) * max(0.0, math.sin(math.pi * min(1.0, max(0.0, (-h / s - 0.0230) / 0.0500)))) ** 0.5), h)
    kit.lathe(part, (0, 0, 0), prof, metal, 28, warp=twist)
    # bit: thick plate with the wards sawn out
    bit = [(0.004, -0.1290), (0.0195, -0.1290), (0.0195, -0.1205), (0.0245, -0.1205), (0.0245, -0.1325), (0.0375, -0.1325), (0.0375, -0.1250), (0.0425, -0.1250), (0.0425, -0.1360),
           (0.0605, -0.1360), (0.0605, -0.1170), (0.0500, -0.1170), (0.0500, -0.1120), (0.0605, -0.1120), (0.0605, -0.0935), (0.0330, -0.0935), (0.0330, -0.1050), (0.0275, -0.1050), (0.0275, -0.0935), (0.004, -0.0935)]
    prism(kit, part, [(x * s, y * s) for x, y in bit], 0.0105 * s, Matrix.Identity(4), metal, bevel=0.0011 * s)
    # red wool wound under the ring, tied, two loose ends
    kit.texel = 0.9
    for k in range(5):
        y = -0.0032 - 0.0031 * k
        tilt = 0.0010 * math.sin(k * 2.1)
        loop = [P(0.0136 * math.cos(TAU * j / 26), y + tilt * math.cos(TAU * j / 26), 0.0136 * math.sin(TAU * j / 26)) for j in range(26)]
        kit.tube(part, loop + loop[:1], 0.0018 * s, "wool", segments=6, close_ends=False)
    dome(kit, part, P(0.001, -0.0085, 0.0136), (0, 0, 1), 0.0044 * s, 0.0034 * s, "wool", 10)
    for ex, ey, ez in ((-0.0085, -0.040, 0.0185), (0.0075, -0.049, 0.0170)):
        end = [P(0.0005, -0.0085, 0.0150), P(ex * 0.45, -0.017, 0.0185), P(ex * 0.95, ey * 0.62, 0.0170), P(ex, ey, ez)]
        kit.tube(part, end, 0.0016 * s, "wool", segments=6, radii=[0.0017 * s, 0.0017 * s, 0.0016 * s, 0.0021 * s])
    finish(kit, name, [part], 1024, [("front", (0.13, 0.05, 0.40), (0, -0.015, 0)), ("bit", (0.17, -0.10, 0.17), (0.015, -0.075, 0))])


def paper_sheet(kit, part, size, cells, shape, front, back, thick, edge=0.0, seed=1.0):
    """Sheet of paper facing +z. shape(x, y) -> z; edge = how ragged the outline is, in metres."""
    (w, h), (nx, ny) = size, cells
    sh = Sheet()
    rows, uvs = [], []
    for i in range(ny + 1):
        v = i / ny
        row, uv = [], []
        for j in range(nx + 1):
            u = j / nx
            x, y = (u - 0.5) * w, (v - 0.5) * h
            if edge:
                at = Vector((x * 40, y * 40, seed))
                pull = [edge * (0.5 + 0.5 * kit._noise3(at + Vector((k * 9, 0, 0)), 1.0, seed)) for k in range(2)]
                x -= math.copysign(pull[0], x) * (1.0 if j in (0, nx) else 0.0)
                y -= math.copysign(pull[1], y) * (1.0 if i in (0, ny) else 0.0)
            row.append(sh.v((x, y, shape(x, y))))
            uv.append((x / w + 0.5, y / h + 0.5))
        rows.append(row)
        uvs.append(uv)
    sh.grid(rows, uvs, front)
    sh.lining(thick, back)
    sh.commit(kit, part, tint=(1, 1, 1, 1))


def build_birthday_card():
    name = "BirthdayCard"
    kit = Kit(TEX, seed=83, weighted=True)
    kit.soft = True
    kit.register_image("front", "card_front.png", rough=0.94, bump=0.05)
    kit.register_image("back", "card_back.png", rough=0.94, bump=0.05)
    part = kit.new_part(name)
    lift = lambda x, y: 0.0035 * math.sin(x * 17 + 0.6) * (0.4 + 4 * abs(y)) + 0.0065 * max(0.0, (abs(x) - 0.085) / 0.04) ** 2 * (1.0 if x > 0 else 0.35) + 0.0012 * math.sin(y * 60 + x * 25)
    paper_sheet(kit, part, (0.25, 0.12), (44, 22), lift, "front", "back", 0.0016, edge=0.0026)
    finish(kit, name, [part], 1024, [("front", (0.10, 0.05, 0.30), (0, 0, 0)), ("back", (-0.10, 0.06, -0.30), (0, 0, 0))])


def build_photo_print():
    """White-bordered print. The picture is its own node with UV 0..1; the game puts the player's
    photograph on it. It curls towards the viewer, so a narrower picture never sinks into the paper."""
    name = "PhotoPrint"
    kit = Kit(TEX, seed=84, weighted=True)
    kit.soft = True
    kit.register("paper", (0.60, 0.58, 0.52), (0.74, 0.72, 0.66), scale=7.0, rough=0.55, bump=0.02)
    kit.register("paper_back", (0.42, 0.39, 0.33), (0.60, 0.57, 0.49), scale=9.0, rough=0.9, bump=0.05)
    part, image = kit.new_part(name), kit.new_part("Image")
    curl = lambda x, y: 0.95 * x * x + 0.10 * y * y
    paper_sheet(kit, part, (0.160, 0.102), (26, 10), curl, "paper", "paper_back", 0.0005)
    sh = Sheet()
    w, h, mid = 0.148, 0.148 * 9 / 16, 0.0033
    rows = [[sh.v(((u - 0.5) * w, mid + (v - 0.5) * h, curl((u - 0.5) * w, mid + (v - 0.5) * h) + 0.0004)) for u in [j / 24 for j in range(25)]] for v in [i / 8 for i in range(9)]]
    uvs = [[(j / 24, i / 8) for j in range(25)] for i in range(9)]
    sh.grid(rows, uvs, 0)
    sh.commit(kit, image)
    mat = Kit.simple_material("PhotoImage", (0.22, 0.23, 0.22), rough=0.28)
    finish(kit, name, [part], 512, [("front", (0.06, 0.05, 0.22), (0, 0, 0))], origins={"Image": (0, mid, 0)}, extras=[(image, [mat])])


def build_world_map():
    """The hunters' map, folded in four many times."""
    name = "WorldMap"
    kit = Kit(TEX, seed=85, weighted=True)
    kit.soft = True
    kit.register_image("map", "drekavac_world_map.png", rough=0.93, bump=0.04)
    kit.register("backing", (0.30, 0.21, 0.115), (0.50, 0.37, 0.215), scale=9.0, rough=0.95, bump=0.12)
    part = kit.new_part(name)
    fold = lambda t: abs(((t * 2 + 0.5) % 1.0) - 0.5) * 2  # 0 on the creases (quarters), 1 between them
    shape = lambda x, y: 0.0042 * fold(x / 0.41 + 0.5) + 0.0030 * fold(y / 0.38 + 0.5) + 0.30 * x * x + 0.0016 * math.sin(x * 31 + y * 22)
    paper_sheet(kit, part, (0.41, 0.38), (40, 40), shape, "map", "backing", 0.0008, edge=0.0050)
    finish(kit, name, [part], 1024, [("front", (0.14, 0.10, 0.58), (0, 0, 0)), ("back", (-0.2, 0.1, -0.5), (0, 0, 0))])


def build_patient_list():
    """Clipboard with the night register, two sheets under it and the red pencil it was marked with."""
    name = "PatientList"
    s = 2.0
    kit = Kit(TEX, seed=86, wear=0.8, weighted=True)
    kit.shrink = 1 / s
    kit.ao_distance = 0.08
    metals(kit)
    kit.register("board", (0.075, 0.040, 0.020), (0.165, 0.092, 0.047), scale=70.0, rough=0.62, bump=0.25)
    kit.wear_kinds.add("board")
    kit.under["board"] = ((0.24, 0.155, 0.090), 0.85, 0.0)
    kit.register_image("sheet", "patient_sheet.png", rough=0.92, bump=0.03)
    kit.register("blank", (0.55, 0.53, 0.45), (0.70, 0.68, 0.59), scale=6.0, rough=0.93, bump=0.03)
    kit.register("red_paint", (0.26, 0.012, 0.010), (0.36, 0.020, 0.014), scale=8.0, rough=0.35, bump=0.02)
    kit.register("lead", (0.22, 0.010, 0.010), (0.30, 0.016, 0.014), scale=30.0, rough=0.8)
    kit.register("bare_wood", (0.36, 0.23, 0.12), (0.52, 0.36, 0.20), scale=30.0, rough=0.8, bump=0.1)
    part = kit.new_part(name)
    lie = Matrix.Rotation(math.radians(-90), 4, "X")  # local xy plane onto the ground, local +y towards -z
    w, h = 0.29 * s, 0.385 * s
    r = 0.018 * s
    outline = []
    for (cx, cy), start in (((w / 2 - r, h / 2 - r), 0.0), ((-w / 2 + r, h / 2 - r), 0.25), ((-w / 2 + r, -h / 2 + r), 0.5), ((w / 2 - r, -h / 2 + r), 0.75)):
        outline += [(cx + r * math.cos(TAU * (start + 0.25 * k / 6)), cy + r * math.sin(TAU * (start + 0.25 * k / 6))) for k in range(7)]
    prism(kit, part, outline, 0.0045 * s, Matrix.Translation((0, 0.00225 * s, 0)) @ lie, "board", bevel=0.0010 * s)
    # papers: two plain ones that slipped a little, the register on top with its lower corner lifting
    kit.soft = True
    for k, (dx, dz, turn, kind) in enumerate(((0.004, 0.007, 0.022, "blank"), (-0.003, 0.004, -0.012, "blank"), (0.0, 0.0, 0.003, "sheet"))):
        pw, ph = 0.260 * s, 0.329 * s
        up = 0.0050 * s + k * 0.0015 * s

        def lift(x, y, k=k):
            corner = max(0.0, (x / pw + 0.5) * 0.9 + (0.5 - y / ph) * 0.9 - 1.10)
            return (0.050 * corner ** 1.7 * (1 if k == 2 else 0.35) + 0.0009 * math.sin(x * 16 / s + y * 11 / s)) * s  # the same wave in all three, or the lower ones poke through
        kit.texel = 1.0 if k == 2 else 0.35
        start = len(part.bm.verts)
        paper_sheet(kit, part, (pw, ph), (24, 30), lift, kind, None, 0.0004 * s)
        part.bm.verts.ensure_lookup_table()
        place = Matrix.Translation((dx * s, up, (0.010 + dz) * s)) @ Matrix.Rotation(turn, 4, "Y") @ lie
        for v in part.bm.verts[start:]:
            v.co = place @ v.co
    kit.soft, kit.texel = False, 1.0
    # spring clip: base plate, rolled lever, rivets
    cz = -0.156 * s
    lift_clip = 0.0016 * s
    prism(kit, part, [(-0.058 * s, -0.016 * s), (0.058 * s, -0.016 * s), (0.058 * s, 0.013 * s), (0.030 * s, 0.018 * s), (-0.030 * s, 0.018 * s), (-0.058 * s, 0.013 * s)], 0.0016 * s,
          Matrix.Translation((0, 0.0084 * s + lift_clip, cz)) @ lie, "steel", bevel=0.0005 * s)
    roll = [(-0.0145, 0.0100), (-0.0135, 0.0150), (-0.0090, 0.0190), (-0.0030, 0.0195), (0.0025, 0.0165), (0.0060, 0.0125), (0.0110, 0.0098), (0.0165, 0.0100)]
    sh = Sheet()
    for side in (0,):
        xs = [-0.050, -0.046, -0.02, 0.0, 0.02, 0.046, 0.050]
        rows = [[sh.v((x * s, y * s + lift_clip, cz - z * s)) for x in xs] for z, y in roll]
        uvs = [[(x * s, i * 0.006 * s) for x in xs] for i in range(len(roll))]
        sh.grid(rows, uvs, "steel", flip=False)
    sh.bm.normal_update()
    if sum(f.normal.y for f in sh.bm.faces) < 0:
        for f in sh.bm.faces:
            f.normal_flip()
    sh.lining(0.0012 * s)
    sh.commit(kit, part)
    for x in (-0.036, 0.036):
        dome(kit, part, (x * s, 0.0092 * s + lift_clip, cz - 0.0050 * s + 0.018 * s), (0, 1, 0), 0.0035 * s, 0.0018 * s, "brass", 14)
    # red pencil pushed under the clip along the right edge
    at, along = Vector((0.119, 0.0136, -0.150)) * s, Vector((0.012, -0.0010, 1.0)).normalized()
    across = along.cross(Y).normalized()
    up = across.cross(along)
    turnm = Matrix((across, along, up)).transposed().to_4x4()
    hexa = lambda rad: [(rad, 6)]
    kit.lathe(part, at, [(0.0, 0.0), (0.0034 * s, 0.0), (0.0036 * s, 0.0008 * s), (0.0036 * s, 0.128 * s)], "red_paint", 6, matrix=turnm)
    kit.lathe(part, at + along * 0.128 * s, [(0.0036 * s, 0.0), (0.0013 * s, 0.0125 * s)], "bare_wood", 12, matrix=turnm)
    kit.lathe(part, at + along * 0.1405 * s, [(0.0013 * s, 0.0), (0.0005 * s, 0.0042 * s), (0.0, 0.0046 * s)], "lead", 10, matrix=turnm)
    finish(kit, name, [part], 2048, [("front", (0.12, 0.42, 0.24), (0, 0, 0.005)), ("low", (0.26, 0.16, 0.28), (0.02, 0, 0.0))])


def build_rakija_bottle():
    """Home-made plum brandy: green glass, wax-sealed cork, painted paper label facing +z."""
    name = "RakijaBottle"
    kit = Kit(TEX, seed=87, weighted=True)
    kit.ao_distance = 0.10
    rng = kit.rng
    kit.register("brandy", (0.23, 0.135, 0.018), (0.35, 0.215, 0.035), scale=5.0, rough=0.12, bump=0.0, emit=0.10)
    kit.register("wax", (0.20, 0.010, 0.009), (0.34, 0.022, 0.016), scale=30.0, rough=0.34, bump=0.08)
    kit.register("cork", (0.15, 0.080, 0.036), (0.36, 0.22, 0.11), scale=170.0, rough=0.92, bump=0.5)
    kit.register_image("label", "rakija_label.png", rough=0.9, bump=0.05)
    part, glass = kit.new_part(name), kit.new_part(name + "_Glass")
    body = Kit.smooth_profile([(0.0, 0.0060), (0.030, 0.0040), (0.050, 0.0, True), (0.0590, 0.0030), (0.0625, 0.012), (0.0630, 0.060), (0.0632, 0.150), (0.0630, 0.205), (0.0600, 0.232), (0.0480, 0.256), (0.0330, 0.272), (0.0250, 0.288), (0.0225, 0.310), (0.0220, 0.326)], 4)
    lip = [(0.0262, 0.3275), (0.0272, 0.3310), (0.0268, 0.3385), (0.0235, 0.3410), (0.0165, 0.3405), (0.0160, 0.310)]
    blown = lambda a, i, r, h: (r * (1 + 0.006 * math.sin(2 * a + 0.4) + 0.003 * math.sin(3 * a + 25 * h)), h)
    kit.lathe(glass, (0, 0, 0), body + lip, 0, 44, warp=blown)
    # brandy up to the shoulder
    level = 0.226
    inner = [(max(r - 0.0042, 0.0), max(h, 0.0060)) for r, h in body if h < level]
    inner[0] = (0.0, 0.0090)
    rim = house_shapes.radius_at(body, level) - 0.0042
    inner += [(rim, level), (rim - 0.004, level - 0.0020), (rim * 0.5, level - 0.0028), (0.0, level - 0.0028)]
    kit.lathe(part, (0, 0, 0), inner, "brandy", 44, warp=blown, tint=(1, 1, 1, 1), tint_fn=lambda p: 0.62 + 0.45 * min(1.0, p.y / 0.2))
    # label round the front
    kit.texel = 2.3
    wrap = 0.093 / 0.0637 / 2
    rows = [(0.0637, h) for h in (0.088, 0.106, 0.125, 0.144, 0.162)]
    kit.lathe(part, (0, 0, 0), rows, "label", 26, arc=(math.pi / 2 - wrap, math.pi / 2 + wrap), uv01=(1, 0, 0, 1), warp=lambda a, i, r, h: (blown(a, i, r, h)[0] + (0.0009 if (i in (0, 4) and abs(a - math.pi / 2) > wrap * 0.86) else 0.0), h + 0.0009 * math.sin(a * 3)), tint=(1, 1, 1, 1))
    kit.texel = 1.0
    # cork, dipped in red wax that ran down over the lip and the neck
    kit.lathe(part, (0, 0.318, 0), [(0.0, 0.0), (0.0150, 0.0), (0.0158, 0.020), (0.0165, 0.036), (0.0150, 0.040), (0.0, 0.0405)], "cork", 20)
    kit.soft = True
    drips = [(rng.uniform(0, TAU), rng.uniform(0.010, 0.036), rng.uniform(0.10, 0.20)) for _ in range(9)]
    drop = lambda a: max([0.0] + [length * math.exp(-((math.atan2(math.sin(a - at), math.cos(a - at))) / wide) ** 2) for at, length, wide in drips])

    def run(a, i, r, h):
        if i == 0:
            return r, h - drop(a)
        if i == 1:
            return r + 0.0009, h - 0.92 * drop(a)
        if i == 2:
            return r + 0.0006 * min(1.0, drop(a) / 0.01), h - 0.5 * drop(a)
        return r, h
    wax = [(0.0224, 0.3230), (0.0226, 0.3236), (0.0232, 0.3250), (0.0276, 0.3275), (0.0288, 0.3320), (0.0282, 0.3395), (0.0245, 0.3425), (0.0190, 0.3440), (0.0180, 0.3520), (0.0176, 0.3600), (0.0150, 0.3628), (0.0, 0.3632)]
    kit.lathe(part, (0, 0, 0), wax, "wax", 72, warp=run)
    kit.soft = False
    mat = Kit.simple_material("RakijaGlass", (0.030, 0.115, 0.040), alpha=0.42, rough=0.05)
    finish(kit, name, [part], 1024, [("front", (0.16, 0.30, 0.62), (0, 0.18, 0)), ("top", (-0.12, 0.46, 0.30), (0, 0.27, 0))], extras=[(glass, [mat])])


BUILDERS = {
    "Lighter": build_lighter, "HouseKey": build_house_key, "BirthdayCard": build_birthday_card, "PhotoPrint": build_photo_print,
    "WorldMap": build_world_map, "PatientList": build_patient_list, "RakijaBottle": build_rakija_bottle,
}


if __name__ == "__main__":
    quest_art.make_all(TEX)
    house_shapes.build(BUILDERS)
