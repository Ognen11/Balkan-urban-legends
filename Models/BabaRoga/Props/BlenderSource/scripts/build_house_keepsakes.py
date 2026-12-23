"""Pictures on the bedroom wall of the Baba Roga house: two family photographs with scratched-out
faces, a child's drawing and a broken painting. One glb with four nodes that share one sheet.
Run:  blender -b --python build_house_keepsakes.py -- <Props folder> [names...]
The pictures come from keepsake_photos.py and keepsake_art.py (put them in the texture folder).
Everything is built lying flat (y out of the wall, -z up) and then stood up to face +z."""
import math
import os
import sys

import bpy  # noqa: F401  (has to be loaded before bmesh)
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from house_shapes import TEX, Sheet, X, Y, Z, build, finish
from propkit import IRON, ROPE, WOOD, Kit

STAND = Matrix.Rotation(math.radians(90), 4, "X")


def hang(part, at, turn=0.0):
    """Stand a flat-built part up against the wall at `at`, turned a little (radians)."""
    part.bm.transform(Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z") @ STAND)


def picture_frame(kit, part, w, h, profile, kinds):
    """Four mitred rails. profile = (inwards from the outer edge, height) from the wall round to the
    picture; kinds = one kind per profile step. Every rail is its own piece of timber."""
    corners = [Vector((-w / 2, 0, -h / 2)), Vector((w / 2, 0, -h / 2)), Vector((w / 2, 0, h / 2)), Vector((-w / 2, 0, h / 2))]
    arc = [0.0]
    for a, b in zip(profile, profile[1:]):
        arc.append(arc[-1] + math.dist(a, b))
    for i in range(4):
        c0, c1 = corners[i], corners[(i + 1) % 4]
        along = (c1 - c0).normalized()
        inwards = Vector((-along.z, 0, along.x))
        length = (c1 - c0).length
        wood = kit.wood_frame()
        sh = Sheet()
        gap = kit.rng.uniform(0.0, 0.00025)  # the glue has dried out
        steps = 7
        bow = kit.rng.uniform(-0.0012, 0.0012)
        rows, uvs = [], []
        for k in range(steps + 1):
            t = k / steps
            row, uv = [], []
            for (d, y), s in zip(profile, arc):
                x = (d + gap) + (length - 2 * (d + gap)) * t
                row.append(sh.v(c0 + along * x + inwards * (d + bow * math.sin(math.pi * t)) + Y * y))
                uv.append(wood(s, x))
            rows.append(row)
            uvs.append(uv)
        sh.grid(rows, uvs, lambda a, b: kinds[b])
        sh.commit(kit, part)


def sheet_of(kit, part, kind, w, h, y, bend, nx=10, nz=12, back=0.0):
    """Picture lying at height y; bend(u, v) lifts it, u, v = 0..1 from the lower left."""
    sh = Sheet()
    rows, uvs = [], []
    for j in range(nz + 1):
        v = 1 - j / nz
        rows.append([sh.v((w * (i / nx - 0.5), y + bend(i / nx, v), h * (0.5 - v))) for i in range(nx + 1)])
        uvs.append([(i / nx, v) for i in range(nx + 1)])
    sh.grid(rows, uvs, kind, flip=True)
    if back:
        sh.lining(back)
    sh.commit(kit, part, tint=(1, 1, 1, 1))


def nail_and_string(kit, part, w, h, rise, y):
    """The picture hangs from a bent nail on a loop of twine."""
    top = Vector((kit.rng.uniform(-0.008, 0.008), 0.012, -h / 2 - rise))
    for s in (-1, 1):
        low = Vector((s * w * 0.30, y, -h / 2 + 0.012))
        kit.tube(part, [low, low.lerp(top, 0.5) + Vector((0, 0.002, 0.0015)), top + Vector((s * 0.0015, 0, 0))], 0.0013, ROPE, segments=5)
    kit.tube(part, [top + Vector((0, -0.012, 0.002)), top + Vector((0, 0.004, 0.001)), top + Vector((0, 0.014, -0.004))], 0.0022, IRON, segments=7)
    kit.lathe(part, top + Vector((0, 0.013, -0.004)), [(0.0, -0.001), (0.0048, -0.0006), (0.0052, 0.0006), (0.0, 0.0018)], IRON, 9, matrix=Matrix.Rotation(-0.35, 4, "X"))


def cracked_glass(kit, part, w, h, at, y, rays=11):
    """The glass was hit once: rays from the blow, broken rings between them."""
    rng = kit.rng
    centre = Vector((at[0], y, at[1]))
    ends = []
    for i in range(rays):
        a = math.tau * (i + rng.uniform(-0.3, 0.3)) / rays
        d = Vector((math.cos(a), 0, math.sin(a)))
        reach = min((((w / 2 if d.x > 0 else -w / 2) - at[0]) / d.x) if abs(d.x) > 1e-4 else 9, (((h / 2 if d.z > 0 else -h / 2) - at[1]) / d.z) if abs(d.z) > 1e-4 else 9)
        if i % 3 == 2:
            reach *= rng.uniform(0.35, 0.7)
        side = Vector((-d.z, 0, d.x))
        pts = [centre + d * reach * t + side * (rng.gauss(0, 0.010) * reach * 4 * t * (1 - t) if 0 < t < 1 else 0) for t in (0.02, 0.2, 0.42, 0.7, 1.0)]
        kit.tube(part, pts, 0.0006, "crack", segments=4, radii=[0.0011, 0.0008, 0.0006, 0.0005, 0.0004])
        ends.append((d, reach))
    for ring in (0.022, 0.055, 0.10):
        for (d0, r0), (d1, r1) in zip(ends, ends[1:] + ends[:1]):
            if min(r0, r1) > ring * 1.1 and rng.random() < 0.72:
                k0, k1 = ring * rng.uniform(0.88, 1.12), ring * rng.uniform(0.88, 1.12)
                p, q = centre + d0 * k0, centre + d1 * k1
                kit.tube(part, [p, p.lerp(q, 0.5) + (d0 + d1).normalized() * ring * 0.05, q], 0.0005, "crack", segments=4)


def family_photo(kit, name, picture, broken_glass):
    part = kit.new_part(name)
    w, h = 0.53, 0.63
    if broken_glass:  # walnut with a thin gilded lip
        profile = [(0.0, 0.0), (0.0, 0.017), (0.003, 0.021), (0.010, 0.0255), (0.020, 0.0265), (0.027, 0.0235), (0.031, 0.0180), (0.035, 0.0165), (0.041, 0.0175), (0.046, 0.0160), (0.0475, 0.0135), (0.0520, 0.0150), (0.0545, 0.0130), (0.0550, 0.0060)]
        kinds = [WOOD] * 10 + ["gilt"] * 3
    else:  # plain black lacquer, the shine long gone
        profile = [(0.0, 0.0), (0.0, 0.020), (0.0025, 0.0235), (0.0250, 0.0245), (0.0280, 0.0225), (0.0300, 0.0170), (0.0480, 0.0135), (0.0510, 0.0125), (0.0520, 0.0055)]
        kinds = ["lacquer"] * 8
    kit.texel = 0.62
    picture_frame(kit, part, w, h, profile, kinds)
    lip = profile[-1][0]
    pw, ph = w - 2 * lip + 0.008, h - 2 * lip + 0.008
    kit.texel = 1.0
    if broken_glass:
        sheet_of(kit, part, picture, pw, ph, 0.0068, lambda u, v: 0.0)
        cracked_glass(kit, part, pw - 0.008, ph - 0.008, (0.075, -0.045), 0.0072)
    else:  # glass gone: the print has come away from its card at one corner
        def bend(u, v):
            d = max(0.0, 1 - math.hypot((1 - u) * 0.9, v * 1.1) / 0.42)
            return 0.0015 * math.sin(5 * u) * math.sin(4 * v) + 0.030 * d * d
        sheet_of(kit, part, picture, pw - 0.010, ph - 0.010, 0.0068, bend, 16, 20, back=0.0008)
    kit.texel = 0.5
    sheet_of(kit, part, "card", pw, ph, 0.0045, lambda u, v: 0.0, 1, 1)
    nail_and_string(kit, part, w, h, 0.062, 0.010)
    kit.texel = 1.0
    return part


def child_drawing(kit):
    part = kit.new_part("HornedDrawing")
    w, h = 0.44, 0.55

    def bend(u, v):
        low = max(0.0, 1 - math.hypot(1 - u, v * 1.15) / 0.46)
        top = max(0.0, 1 - math.hypot(u, (1 - v) * 1.3) / 0.22)
        folds = 0.0035 * math.exp(-((u - 0.5) / 0.05) ** 2) + 0.0030 * math.exp(-((v - 0.5) / 0.05) ** 2)
        return 0.0030 + 0.0025 * math.sin(3.4 * u + 1) * math.sin(4.1 * v) + 0.058 * low ** 2.2 + 0.020 * top ** 2 + folds

    sheet_of(kit, part, "drawing", w, h, 0.0015, bend, 20, 24, back=0.0008)
    kit.texel = 0.6
    for x, z, lean in ((-0.165, -0.258, 0.3), (0.188, -0.250, -0.5), (-0.196, 0.247, 0.2)):  # house nails, driven in askew
        y = 0.0025 + bend(x / w + 0.5, 0.5 - z / h)
        head = Vector((x, y + 0.0055, z))
        tilt = Vector((lean, 1.6, -0.5)).normalized()
        kit.tube(part, [head - tilt * 0.012, head - tilt * 0.004, head], 0.0022, IRON, segments=7)
        kit.lathe(part, head, [(0.0, -0.0012), (0.0058, -0.0008), (0.0062, 0.0006), (0.0, 0.0022)], IRON, 10, matrix=Y.rotation_difference(tilt).to_matrix().to_4x4())
    kit.texel = 1.0
    return part


def broken_painting(kit):
    """A thick painted board split from top to bottom; one half has slipped off its nail."""
    part = kit.new_part("BrokenPainting")
    rng = kit.rng
    side, t = 0.44, 0.026
    n = 26
    zs = [side * (j / n - 0.5) for j in range(n + 1)]
    # the board split along its grain: a long, nearly straight tear with a few steps in it
    split = [0.018 + 0.07 * z + 0.0045 * math.sin(26 * z + 0.8) + 0.0022 * math.sin(83 * z) + rng.uniform(-0.0016, 0.0016) - (0.007 if 9 < j < 15 else 0.0) for j, z in enumerate(zs)]
    halves = ((-1, Matrix.Translation((-0.004, 0, -0.012)) @ Matrix.Rotation(0.022, 4, "Y")), (1, Matrix.Translation((0.044, 0.0, 0.078)) @ Matrix.Rotation(-0.115, 4, "Y") @ Matrix.Rotation(0.022, 4, "Z")))
    for s, m in halves:
        sh = Sheet()
        wood, torn = kit.wood_frame(), kit.wood_frame()
        cols = 6
        edge = s * side / 2
        front, uv, back = [], [], []
        for z, b in zip(zs, split):
            b += s * 0.0006
            xs = [edge + (b - edge) * i / cols for i in range(cols + 1)]
            # worn, rounded corners at the painted edge
            front.append([sh.v((x, t - (0.0022 if i == 0 else 0.0), z)) for i, x in enumerate(xs)])
            uv.append([(x / side + 0.5, 0.5 - z / side) for x in xs])
            back.append([sh.v((x, 0.0, z)) for x in (xs[0], xs[-1])])
        sh.grid(front, uv, "painting", flip=s < 0)
        for j in range(n):
            f0, f1, b0, b1 = front[j], front[j + 1], back[j], back[j + 1]
            for col, k, frame in ((0, 0, wood), (cols, 1, torn)):
                q = [f0[col], f1[col], b1[k], b0[k]]
                us = [frame(v.co.y, v.co.z) for v in q]
                sh.f(q, us, WOOD if k == 0 else "splinter")
        for row, b in ((front[0], back[0]), (front[-1], back[-1])):
            q = [*row, b[1], b[0]]
            sh.f(q, [wood(v.co.y, v.co.x) for v in q], WOOD)
        # which way round each face goes is easier to check than to work out
        sh.bm.normal_update()
        centre = Vector((edge / 2, t / 2, 0))
        for f in list(sh.bm.faces):
            if f.normal.dot(f.calc_center_median() - centre) < 0 and sh.info[f][1] != "splinter":
                f.normal_flip()
            if sh.info[f][1] == "splinter" and f.normal.x * s > 0:
                f.normal_flip()
        sh.commit(kit, part, m, tint=(1, 1, 1, 1))
        kit.texel = 0.6
        at = m @ Vector((s * side * 0.27, 0, -side / 2 - 0.004)) if s < 0 else Vector((0.150, 0, -0.175))
        head = at + Vector((0, 0.030, 0))
        kit.tube(part, [at, at.lerp(head, 0.6), head], 0.0026, IRON, segments=7)
        kit.lathe(part, head, [(0.0, -0.0014), (0.0066, -0.001), (0.0070, 0.0008), (0.0, 0.0024)], IRON, 10, matrix=Matrix.Rotation(0.2, 4, "Z"))
        # splinters sticking out of the break
        for i in range(9):
            z = rng.uniform(-0.19, 0.19)
            b = split[min(n, max(0, round((z / side + 0.5) * n)))]
            y = rng.uniform(0.004, t - 0.004)
            p = m @ Vector((b + s * 0.004, y, z))
            q = m @ Vector((b - s * rng.uniform(0.004, 0.011), y + rng.uniform(-0.002, 0.002), z + rng.choice((-1, 1)) * rng.uniform(0.012, 0.034)))
            kit.tube(part, [p, p.lerp(q, 0.55), q], 0.0011, "splinter", segments=4, radii=[0.0018, 0.0012, 0.0002])
        kit.texel = 1.0
    return part


def build_keepsakes():
    kit = Kit(TEX, seed=91, wood_tint=(1.05, 0.92, 0.80), wood_dark=0.62, dust=0.30, wear=0.7, weighted=True)
    kit.wood_set, kit.wood_tiles = "wood_table_worn", 2.4
    kit.ao_distance = 0.10
    kit.no_dust.add(kit.register_image("photo1", "family_photo_1.png", rough=0.13, bump=0.0))  # behind glass
    kit.register_image("photo2", "family_photo_2.png", rough=0.46, bump=0.05)
    kit.register_image("drawing", "horned_drawing.png", rough=0.88, bump=0.10)
    kit.no_dust.add(kit.register_image("painting", "broken_painting.png", rough=0.52, bump=0.22))
    kit.register("card", (0.13, 0.085, 0.045), (0.22, 0.15, 0.085), scale=60.0, rough=0.9, bump=0.2)
    kit.register("gilt", (0.17, 0.095, 0.030), (0.46, 0.30, 0.095), scale=90.0, rough=0.42, bump=0.25, metal=0.55)
    kit.register("lacquer", (0.010, 0.008, 0.007), (0.034, 0.024, 0.019), scale=26.0, rough=0.38, bump=0.18)
    kit.register("crack", (0.55, 0.58, 0.56), (0.80, 0.83, 0.80), scale=80.0, rough=0.25, bump=0.0)
    kit.register("splinter", (0.24, 0.145, 0.070), (0.47, 0.31, 0.165), scale=140.0, rough=0.9, bump=0.5)
    kit.no_dust.add("crack")
    parts = [family_photo(kit, "FamilyPhoto1", "photo1", True), family_photo(kit, "FamilyPhoto2", "photo2", False), child_drawing(kit), broken_painting(kit)]
    spots = {}
    for part, x, turn in zip(parts, (-0.96, -0.32, 0.30, 0.90), (-0.045, 0.02, 0.055, 0.0)):
        spots[part.name] = Vector((x, 0, 0))
        hang(part, spots[part.name], turn)
    finish(kit, "Keepsakes", parts, 2048, [("preview", (0.0, 0.10, 2.35), (0, 0.0, 0)), ("photos", (-0.50, 0.12, 0.98), (-0.62, 0.0, 0)), ("painting", (0.92, 0.06, 1.12), (0.95, 0.02, 0))], origins=spots)


BUILDERS = {"Keepsakes": build_keepsakes}


if __name__ == "__main__":
    build(BUILDERS)
