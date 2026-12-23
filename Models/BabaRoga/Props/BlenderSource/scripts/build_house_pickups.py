"""Small things the player picks up in the Baba Roga house: the Blinding Despair bottle and the
jar of salt. Run:  blender -b --python build_house_pickups.py -- <Props folder> [names...]
Same origins and outer sizes as the old Godot-built versions, so reach boxes, the hand, the
throw and the shelf positions stay valid. The front (label side) faces -z."""
import math
import os
import sys

import bpy  # noqa: F401  (has to be loaded before bmesh)
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from house_shapes import TAU, TEX, X, Y, Z, ball, bead, blob, build, dome, finish, hang_tag, radius_at
from propkit import ROPE, WOOD, Kit


def round_(a, h, body, lift=0.0):
    """Point on the outside of a round body at angle a (0 = +x, pi/2 = +z) and height h."""
    r = radius_at(body, h) + lift
    return Vector((r * math.cos(a), h, r * math.sin(a)))


def rope_net(kit, part, body, heights, columns, r):
    """Knotted twine net pulled over a round bottle. heights: rows of knots, neck to foot."""
    rng = kit.rng
    knots = []
    for i, h in enumerate(heights):
        slack = 0.0 if i in (0, len(heights) - 1) else 1.0
        knots.append([(TAU * (k + 0.5 * (i % 2)) / columns + slack * rng.uniform(-0.05, 0.05), h + slack * rng.uniform(-0.004, 0.004)) for k in range(columns)])
    for i, (upper, lower) in enumerate(zip(knots, knots[1:])):
        for k, (a0, h0) in enumerate(upper):
            for step in (0, -1) if i % 2 == 0 else (1, 0):
                a1, h1 = lower[(k + step) % columns]
                a1 += TAU * round((a0 - a1) / TAU)  # the short way round
                sag = rng.uniform(-0.03, 0.03)
                pts = [round_(a0 + (a1 - a0) * t + sag * math.sin(math.pi * t), h0 + (h1 - h0) * t, body, r * 0.85) for t in [j / 9 for j in range(10)]]
                kit.tube(part, pts, r, ROPE, segments=6)
    for row in knots[1:-1]:
        for a, h in row:
            at = round_(a, h, body, r * 0.4)
            out = Vector((math.cos(a), 0.35, math.sin(a)))
            kit.lathe(part, at, [(rr, hh - r * 0.6) for rr, hh in ball(r * 2.0, 0.86, steps=6)], ROPE, 9, matrix=Y.rotation_difference(out.normalized()).to_matrix().to_4x4())


def neck_wrap(kit, part, body, h, turns, r):
    """Twine wound round the neck."""
    for k in range(turns):
        y = h + k * r * 1.9
        kit.tube(part, kit.ring_points((0, y, 0), radius_at(body, y) + r * 0.7, X, Z, 26), r, ROPE, segments=6, close_ends=False)


def build_despair_bottle():
    """Round flask in a twine net. The liquid glows, an eye bead watches from the back."""
    name = "DespairBottle"
    kit = Kit(TEX, seed=77, dust=0.0, weighted=True)
    kit.ao_distance = 0.12
    rng = kit.rng
    kit.register_image("despair", "despair_liquid.png", rough=0.25, bump=0.0, emit=0.62)
    kit.register("froth", (0.20, 0.52, 0.05), (0.52, 0.86, 0.17), scale=60.0, rough=0.25, bump=0.0, emit=0.62)
    kit.register("cork", (0.15, 0.080, 0.036), (0.36, 0.22, 0.11), scale=170.0, rough=0.92, bump=0.5)
    kit.register_image("tag", "despair_tag.png", rough=0.93, bump=0.06)
    for kind, colour in (("bead_blue", (0.006, 0.022, 0.17)), ("bead_white", (0.62, 0.63, 0.60)), ("bead_sky", (0.10, 0.34, 0.55)), ("bead_black", (0.004, 0.004, 0.006))):
        kit.register(kind, tuple(c * 0.8 for c in colour), colour, scale=40.0, rough=0.10, bump=0.0)
    part, glass = kit.new_part(name), kit.new_part(name + "_Glass")
    # hand-blown flask, a little uneven, with a rolled lip
    body = Kit.smooth_profile([(0, 0.0075), (0.036, 0.0050), (0.056, 0.0, True), (0.072, 0.0055), (0.0965, 0.032), (0.1105, 0.074), (0.1115, 0.106), (0.1035, 0.145), (0.0790, 0.181), (0.0500, 0.204), (0.0355, 0.222), (0.0310, 0.242), (0.0302, 0.262)], 4)
    lip = [(0.0368, 0.2645), (0.0402, 0.2690), (0.0402, 0.2745), (0.0368, 0.2785), (0.0315, 0.2795), (0.0252, 0.2790), (0.0246, 0.2450)]
    blown = lambda a, i, r, h: (r * (1 + 0.010 * math.sin(2 * a + 0.7) * min(1, h / 0.05) + 0.004 * math.sin(3 * a + 40 * h)), h)
    kit.lathe(glass, (0, 0, 0), body + lip, 0, 40, warp=blown)
    # liquid, standing a glass thickness inside, with a meniscus and froth on top
    level = 0.153
    inner = [(max(r - 0.0050, 0.0), max(h, 0.0065)) for r, h in body if h < level]
    inner[0] = (0.0, 0.0105)
    rim = radius_at(body, level) - 0.0050
    inner += [(rim, level), (rim - 0.004, level - 0.0024), (rim * 0.5, level - 0.0034), (0.0, level - 0.0034)]
    kit.texel = 1.35
    kit.lathe(part, (0, 0, 0), inner, "despair", 40, uv01=(0, 0, 1, 1), warp=blown, tint=(1, 1, 1, 1))
    kit.texel, kit.soft = 1.0, True
    for i in range(34):  # froth round the edge
        a, r = rng.uniform(0, TAU), rng.uniform(0.0011, 0.0036)
        at = Vector(((rim - r * 0.8 - rng.random() ** 2 * 0.030) * math.cos(a), level - 0.0030 - r * 0.7, 0))
        at.z = at.x / math.cos(a) * math.sin(a) if abs(math.cos(a)) > 1e-3 else rim * math.sin(a)
        kit.lathe(part, at, ball(r, 0.9, steps=6), "froth", 9)
    for i in range(22):  # bubbles caught against the glass
        a, h, r = rng.uniform(0, TAU), rng.uniform(0.035, level - 0.008), rng.uniform(0.0009, 0.0024)
        kit.lathe(part, round_(a, h - r, body, -0.0050 - r * 0.25), ball(r, 1.0, steps=6), "froth", 8)
    # leaked under the cork and ran down the neck
    for a, drop, w in ((-1.05, 0.045, 1.0), (1.25, 0.058, 1.15), (2.7, 0.034, 0.8)):
        ring = lambda r, h, da=0.0: Vector((r * math.cos(a + da), h, r * math.sin(a + da)))
        run = [ring(0.0290, 0.2794), ring(0.0350, 0.2790), ring(0.0392, 0.2762), ring(0.0400, 0.2712), ring(0.0370, 0.2650)]
        run += [round_(a + 0.10 * math.sin(2.2 * t + a), 0.2590 - drop * t, body, 0.0002) for t in (0.0, 0.25, 0.5, 0.75, 0.92, 1.0)]
        kit.tube(part, run, 0.003, "froth", segments=8, radii=[k * w for k in (0.0040, 0.0044, 0.0036, 0.0032, 0.0028, 0.0024, 0.0019, 0.0016, 0.0020, 0.0027, 0.0015)])
    kit.soft = False
    # cork, crooked, pushed in by hand
    r = 0.0246
    cork = [(0.0, -0.020), (r * 0.95, -0.020), (r * 1.0, 0.0), (r * 1.10, 0.005), (r * 1.15, 0.0265), (r * 1.06, 0.0305), (0.0, 0.0310)]
    kit.lathe(part, (0.0006, 0.2795, 0), cork, "cork", 20, matrix=Matrix.Rotation(0.07, 4, "Z") @ Matrix.Rotation(-0.04, 4, "X"))
    # twine: net, neck winding, foot ring
    kit.texel = 1.1
    rope_net(kit, part, body, (0.206, 0.157, 0.096, 0.040, 0.0085), 7, 0.0019)
    neck_wrap(kit, part, body, 0.203, 6, 0.0021)
    kit.tube(part, kit.ring_points((0, 0.0085, 0), radius_at(body, 0.0085) + 0.0015, X, Z, 40), 0.0021, ROPE, segments=6, close_ends=False)
    # paper tag at the front, evil-eye bead at the back (the side the player sees in the hand)
    hang_tag(kit, part, Matrix.Identity(4), [round_(-math.pi / 2 + da, h, body, up) for da, h, up in ((0.10, 0.206, 0.003), (0.06, 0.196, 0.004), (0.02, 0.183, 0.006))], 0.80, "tag", size=(0.072, 0.047))
    a, h = math.pi / 2 - 0.10, 0.150
    slope = Vector((math.cos(a), 0.62, math.sin(a)))
    eye = round_(a, h, body, 0.0036)
    kit.texel = 1.8
    bead(kit, part, eye, slope, [(0.0, -0.0022), (0.0175, -0.0022), (0.0202, 0.0), (0.0196, 0.0024), (0.0138, 0.0042), (0.0096, 0.0049), (0.0056, 0.0053), (0.0, 0.0054)], ["bead_blue"] * 4 + ["bead_white", "bead_sky", "bead_black"], 32)
    kit.texel = 1.0
    cord = [round_(a, 0.206, body, 0.003), round_(a + 0.03, 0.190, body, 0.0022), round_(a - 0.01, 0.172, body, 0.0030)]
    kit.tube(part, cord, 0.0014, ROPE, segments=5)
    mat = Kit.simple_material("DespairGlass", (0.045, 0.21, 0.085), alpha=0.36, rough=0.06, emission=(0.016, 0.060, 0.026), strength=1.0)
    finish(kit, name, [part], 1024, [("front", (0.12, 0.33, -0.62), (0, 0.145, 0)), ("hand", (-0.10, 0.34, 0.60), (0, 0.145, 0))], extras=[(glass, [mat])])


def build_salt_jar():
    """Painted stoneware jar with a turned lid and a small spoon tied to its neck."""
    name = "SaltJar"
    kit = Kit(TEX, seed=78, wood_tint=(0.90, 1.05, 1.45), wood_dark=0.72, dust=0.35, wear=0.8, weighted=True)
    kit.wood_set, kit.wood_tiles = "wood_table_worn", 1.7
    kit.ao_distance = 0.12
    rng = kit.rng
    kit.no_dust.add(kit.register_image("glaze", "salt_glaze.png", rough=0.30, bump=0.05))
    kit.no_dust.add(kit.register("clay", (0.16, 0.085, 0.045), (0.34, 0.20, 0.115), scale=120.0, rough=0.95, bump=0.4))
    kit.no_dust.add(kit.register("salt", (0.62, 0.61, 0.57), (0.84, 0.83, 0.79), scale=260.0, rough=0.55, bump=0.6))
    part = kit.new_part(name)
    thrown = lambda a, i, r, h: (r * (1 + 0.007 * math.sin(2 * a + 1.1) + 0.0025 * math.sin(3 * a + 30 * h)) + 0.00035 * math.sin(h * 1100), h)
    foot = [(0.0, 0.0035), (0.062, 0.0035), (0.066, 0.0), (0.0785, 0.0), (0.0825, 0.0035)]
    kit.texel = 0.5
    kit.lathe(part, (0, 0, 0), foot, "clay", 56)
    wall = Kit.smooth_profile([(0.0825, 0.0035), (0.0855, 0.012), (0.0905, 0.045), (0.0938, 0.092), (0.0930, 0.130), (0.0885, 0.152), (0.0848, 0.1605), (0.0846, 0.1645), (0.0878, 0.1690), (0.0886, 0.1725), (0.0872, 0.1755), (0.0830, 0.1762)], 4)
    kit.texel = 1.5
    kit.lathe(part, (0, 0, 0), wall, "glaze", 72, uv01=(1, 0, 0, 1), warp=thrown, tint=(1, 1, 1, 1))
    kit.texel = 1.0
    for a, h, size in ((-1.02, 0.1728, 0.0052), (-0.93, 0.1705, 0.0030), (2.1, 0.1730, 0.0060), (-2.25, 0.0075, 0.0068), (-2.13, 0.0060, 0.0040), (0.6, 0.0080, 0.0075)):
        dome(kit, part, round_(a, h, wall, -0.0002), Vector((math.cos(a), 0.45 if h > 0.1 else -0.1, math.sin(a))), size, 0.0009, "clay", 9)
    # turned lid with a knob, sitting a little crooked; salt has crusted under it
    lid = Kit.smooth_profile([(0.0, 0.0, True), (0.0925, 0.0, True), (0.0962, 0.0022), (0.0975, 0.0068), (0.0958, 0.0118), (0.0905, 0.0146, True), (0.0885, 0.0140, True), (0.060, 0.0172), (0.032, 0.0186), (0.0185, 0.0200), (0.0130, 0.0240), (0.0140, 0.0300), (0.0200, 0.0360), (0.0212, 0.0420), (0.0165, 0.0475), (0.0, 0.0492)], 3)
    kit.lathe(part, (0.0012, 0.1764, -0.0008), lid, WOOD, 48, matrix=Matrix.Rotation(0.5, 4, "Y") @ Matrix.Rotation(0.013, 4, "X"), turned=True)
    for i in range(40):
        a, r = rng.uniform(0, TAU), rng.uniform(0.0008, 0.0024)
        blob(kit, part, round_(a, 0.1752 - rng.random() ** 2 * 0.0025, wall, r * 0.3), (r, r * 0.7, r), "salt", i * 1.3)
    for i in range(26):  # grains spilled on the lid
        a, d = rng.gauss(-1.2, 0.5), rng.uniform(0.045, 0.086)
        r = rng.uniform(0.0006, 0.0014)
        blob(kit, part, (d * math.cos(a), 0.1764 + 0.0140 + (0.0885 - d) * 0.105 + r * 0.6, d * math.sin(a)), (r, r * 0.8, r), "salt", i * 2.1)
    # twine round the neck with the salt spoon hanging from it
    neck_wrap(kit, part, wall, 0.1600, 3, 0.0016)
    a = -math.pi / 2 - 1.12
    out = Vector((math.cos(a), 0, math.sin(a)))
    side = out.cross(Y)
    kit.tube(part, [round_(a, 0.1620, wall, 0.0030), round_(a, 0.1545, wall, 0.0044), round_(a, 0.1470, wall, 0.0052)], 0.0012, ROPE, segments=5)
    top, low = round_(a, 0.1500, wall, 0.0052) + side * 0.001, round_(a, 0.0760, wall, 0.0062) - side * 0.004
    handle = [top.lerp(low, t) for t in (0, 0.03, 0.3, 0.65, 0.92, 1)]
    kit.tube(part, handle, 0.0036, WOOD, segments=9, radii=[0.0026, 0.0038, 0.0032, 0.0030, 0.0036, 0.0048])
    bowl = Matrix((side * 1.0, out, Y * 1.35)).transposed().to_4x4()
    kit.lathe(part, low + Vector((0, -0.0165, 0)) - out * 0.0030, ball(0.0145, 0.50, steps=8), WOOD, 20, matrix=bowl, turned=True)
    finish(kit, name, [part], 2048, [("front", (0.16, 0.27, -0.50), (0, 0.105, 0)), ("side", (-0.42, 0.24, -0.26), (0, 0.10, 0))])


BUILDERS = {"DespairBottle": build_despair_bottle, "SaltJar": build_salt_jar}


if __name__ == "__main__":
    build(BUILDERS)
