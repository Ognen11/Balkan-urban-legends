"""Stairs, railings and round windows of Baba Roga's house.
Run:  blender -b --python build_house_inside.py -- <Props folder> [names...]
HouseStairs is built in the space of the BabaRogasHouse node, so it is placed without a transform. The
front edges of the treads lie on the two ramps the player walks on (StairCollision in baba_roga.tscn).
RoundWindow has its origin in the middle of the window."""
import math
import os
import sys

import bpy  # noqa: F401  (has to be loaded before bmesh)
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from build_house_outside import beam, in_daylight, pegs, pieces, splinters
from house_shapes import TEX, X, Y, Z, Sheet, build, finish
from propkit import WOOD, Kit


class Flight:
    """A straight flight between two points of its nosing line, going along x."""

    def __init__(self, foot, top, count, z0, z1):
        self.foot, self.top, self.count, self.z0, self.z1 = Vector((*foot, 0)), Vector((*top, 0)), count, z0, z1
        self.along = (self.top - self.foot).normalized()
        self.way = math.copysign(1, self.along.x)
        self.up = Vector((-self.along.y * self.way, self.along.x * self.way, 0))  # square to the slope, upwards

    def nose(self, k):
        return self.foot.lerp(self.top, k / self.count)

    def at_x(self, x):
        t = (x - self.foot.x) / (self.top.x - self.foot.x)
        return self.foot.lerp(self.top, t)

    def steps(self, kit, part, thick=0.045, lip=0.028, tint=None):
        run = abs(self.top.x - self.foot.x) / self.count
        mid, half = (self.z0 + self.z1) / 2, (self.z1 - self.z0) / 2
        rng = kit.rng
        for k in range(1, self.count + 1):
            n = self.nose(k)
            if k < self.count:
                deep = run + lip + 0.012
                centre = n + Vector((self.way * deep / 2, -thick / 2, 0))
                worn = rng.uniform(0.006, 0.013)
                side = rng.uniform(-0.18, 0.18)
                front = n.x

                def wear(p, worn=worn, side=side, front=front):
                    """Feet have hollowed the middle of the front edge."""
                    across = max(0.0, 1 - ((p.z - mid - side) / (half * 0.62)) ** 2)
                    near = max(0.0, 1 - abs(p.x - front) / 0.16)
                    return p - Y * (worn * across * near) if p.y > n.y - thick / 2 else p
                skew = rng.uniform(-0.004, 0.004)
                beam(kit, part, centre + Z * (self.z0) + X * skew, centre + Z * self.z1 - X * skew, deep, thick, side=X, rough=0.0025, tint=tint, segments=8, chamfer=0.009, bend=wear)
            below = self.nose(k - 1).y
            high = n.y - (thick if k < self.count else 0) - below + 0.012
            c = Vector((n.x + self.way * (lip + 0.009), below + high / 2 - 0.006, 0))
            beam(kit, part, c + Z * self.z0, c + Z * self.z1, high, 0.018, side=Y, rough=0.0015, tint=(0.80, 0.80, 0.80), segments=4, chamfer=0.003)


def rail_side(kit, part, f, z, x_foot, x_top, floor, high, missing=(), broken=()):
    """Posts at both ends, a hand rail and a bar on every step."""
    rng = kit.rng
    a, b = f.at_x(x_foot), f.at_x(x_top)
    for q, low, tall in ((a, floor[0], high + 0.16), (b, floor[1], high + 0.16)):
        beam(kit, part, (q.x, low, z), (q.x, q.y + tall, z), 0.105, 0.105, side=X, rough=0.003, segments=4)
        beam(kit, part, (q.x, q.y + tall - 0.002, z), (q.x, q.y + tall + 0.028, z), 0.135, 0.135, side=X, rough=0.002, segments=1, chamfer=0.012)
        beam(kit, part, (q.x, q.y + tall + 0.024, z), (q.x, q.y + tall + 0.062, z), 0.085, 0.085, side=X, rough=0.002, segments=1, chamfer=0.022)
    up = Y * high
    sag = lambda p: p - Y * 0.012 * math.sin(math.pi * min(1, max(0, (p.x - a.x) / (b.x - a.x))))
    beam(kit, part, a + up + Z * z, b + up + Z * z, 0.072, 0.052, side=Z, rough=0.003, tint=(1.12, 1.08, 1.02), segments=14, chamfer=0.016, bend=sag)
    for k in range(1, f.count):
        n = f.nose(k)
        x = n.x + f.way * 0.14
        if k in missing or not min(a.x, b.x) + 0.12 < x < max(a.x, b.x) - 0.12:
            continue
        p = f.at_x(x)
        low, top = p + Y * 0.045, p + up - Y * 0.030
        lean = X * rng.uniform(-0.006, 0.006)
        if k in broken:
            snap = low.lerp(top, broken[k])
            beam(kit, part, low + Z * z, snap + lean + Z * z, 0.036, 0.036, side=X, rough=0.002, segments=2, chamfer=0.004)
            splinters(kit, part, snap + lean + Z * z - Y * 0.002, Y, X, 0.036, 0.036, [rng.uniform(0.02, 0.11) for _ in range(12)])
            if broken[k] > 0.5:
                continue
            stub = top - Y * 0.10
            beam(kit, part, top + Z * z, stub + Z * z, 0.036, 0.036, side=X, rough=0.002, segments=1, chamfer=0.004)
            splinters(kit, part, stub + Z * z + Y * 0.002, -Y, X, 0.036, 0.036, [rng.uniform(0.02, 0.09) for _ in range(12)])
        else:
            beam(kit, part, low + Z * z, top + lean + Z * z, 0.036, 0.036, side=X, rough=0.002, segments=2, chamfer=0.004)


def strings(kit, part, f, zs, deep, thick, foot_y, top_x, lift=0.05):
    """The long boards the treads are let into."""
    mid = f.up * (lift - deep / 2)
    slope = f.along
    p0 = f.foot + mid
    p0 += slope * ((foot_y - p0.y) / slope.y)
    p1 = f.foot + mid
    p1 += slope * ((top_x - p1.x) / slope.x)
    for z in zs:
        beam(kit, part, p0 + Z * z, p1 + Z * z, thick, deep, side=Z, rough=0.004, segments=14, chamfer=0.008)


def build_house_stairs():
    name = "HouseStairs"
    kit = Kit(TEX, seed=611, wood_tint=(0.62, 0.49, 0.38), wood_dark=1.0, dust=0.35, wear=0.25, weighted=True)
    kit.wood_set, kit.wood_tiles, kit.tone_size, kit.half_maps = "rough_wood", 0.80, 2048, True
    kit.ao_distance, kit.floor = 0.35, (0.05, 0.05, 0.045)
    in_daylight(kit)
    # up to the bedroom
    up = kit.new_part("UpperStairs")
    f = Flight((12.59, 0.748), (8.49, 4.75), 14, -1.548, 0.424)
    f.steps(kit, up)
    strings(kit, up, f, (0.4538, -1.5776), 0.34, 0.060, 0.62, 8.43)
    for x in (8.405, 8.235):  # landing between the last step and the bedroom floor
        beam(kit, up, (x, 4.728, -1.90), (x, 4.728, 0.68), 0.165, 0.044, side=X, rough=0.002, segments=6, chamfer=0.005)
    beam(kit, up, (8.245, 4.60, -1.90), (8.245, 4.60, 0.68), 0.17, 0.21, side=X, rough=0.006, segments=6)
    pegs(kit, up, [(f.nose(k).x - 0.12, f.nose(k).y - 0.03, 0.4845) for k in range(1, 14, 2)], Z, r=0.010)
    railing = kit.new_part("UpperRailing")
    rail_side(kit, railing, f, 0.4538, 12.47, 8.41, (0.748, 4.70), 0.82, missing=(5,), broken={9: 0.42})
    rail_side(kit, railing, f, -1.5776, 12.47, 8.41, (0.748, 4.70), 0.82, missing=(3, 10), broken={7: 0.62})
    # down to the cellar
    down = kit.new_part("CellarStairs")
    c = Flight((7.49, -2.4), (12.22, 0.748), 14, -3.262, -1.778)
    c.steps(kit, down, tint=(0.86, 0.86, 0.88))
    strings(kit, down, c, (-3.268, -1.772), 0.29, 0.050, -2.50, 12.12)
    for x in (9.55,):  # props under the middle of the flight
        low = c.at_x(x).y - 0.33
        for z in (-3.262, -1.778):
            beam(kit, down, (x, -2.42, z), (x, low + 0.05, z), 0.095, 0.095, side=X, rough=0.004)
        beam(kit, down, (x, low, -3.29), (x, low, -1.75), 0.11, 0.10, side=X, rough=0.004)
    # boards round the holes in the floors
    trim = kit.new_part("FloorEdges")
    y0 = 0.600
    for z, s in ((-3.3085, 1), (-1.7315, -1)):
        beam(kit, trim, (7.16, y0, z), (12.2, y0, z), 0.31, 0.021, side=Y, rough=0.0025, segments=10, chamfer=0.004)
        beam(kit, trim, (7.10, 0.757, z - s * 0.035), (12.2, 0.757, z - s * 0.035), 0.095, 0.020, side=Z, rough=0.0015, segments=10, chamfer=0.005)
    beam(kit, trim, (7.171, y0, -3.32), (7.171, y0, -1.72), 0.31, 0.021, side=Y, rough=0.0025, chamfer=0.004)
    beam(kit, trim, (7.125, 0.757, -3.40), (7.125, 0.757, -1.64), 0.095, 0.020, side=X, rough=0.0015, chamfer=0.005)
    for z, s in ((-1.8985, 1), (0.6785, -1)):
        beam(kit, trim, (8.15, 4.65, z), (11.95, 4.65, z), 0.23, 0.022, side=Y, rough=0.0025, segments=8, chamfer=0.004)
        beam(kit, trim, (8.10, 4.757, z - s * 0.035), (12.00, 4.757, z - s * 0.035), 0.095, 0.020, side=Z, rough=0.0015, segments=8, chamfer=0.005)
    beam(kit, trim, (11.939, 4.65, -1.90), (11.939, 4.65, 0.69), 0.23, 0.022, side=Y, rough=0.0025, chamfer=0.004)
    beam(kit, trim, (11.985, 4.757, -1.95), (11.985, 4.757, 0.74), 0.095, 0.020, side=X, rough=0.0015, chamfer=0.005)
    # rail round the cellar stairs, over the same solid shapes as before
    rail = kit.new_part("CellarRailing")
    for z in (-3.34, -1.70):
        for x in (7.18, 9.68, 12.12):
            beam(kit, rail, (x, 0.75, z), (x, 1.70, z), 0.100, 0.100, side=X, rough=0.004, segments=3)
            beam(kit, rail, (x, 1.698, z), (x, 1.735, z), 0.080, 0.080, side=X, rough=0.002, segments=1, chamfer=0.022)
        for a, b in ((7.18, 9.68), (9.68, 12.12)):
            beam(kit, rail, (a + 0.045, 1.622, z), (b - 0.045, 1.622, z), 0.095, 0.075, side=Z, rough=0.004, segments=7, chamfer=0.016)
    beam(kit, rail, (7.18, 1.622, -3.295), (7.18, 1.622, -1.745), 0.095, 0.075, side=X, rough=0.004, segments=5, chamfer=0.016)
    middle = lambda p, q: beam(kit, rail, p, q, 0.105, 0.026, side=Y, rough=0.003, tint=(0.88, 0.88, 0.9), segments=6, chamfer=0.004)
    middle((7.10, 1.18, -1.637), (9.76, 1.20, -1.637))
    middle((9.60, 1.21, -1.612), (12.16, 0.86, -1.637))  # one end has come off its post
    middle((7.10, 1.20, -3.403), (9.76, 1.18, -3.403))
    middle((9.60, 1.19, -3.403), (12.20, 1.21, -3.403))
    middle((7.117, 1.19, -3.42), (7.117, 1.20, -1.62))
    pegs(kit, rail, [(7.18, 1.19, -1.622), (9.66, 1.20, -1.598)], Z, r=0.008)
    finish(kit, name, [up, railing, down, trim, rail], 1024,
           [("foot", (14.6, 2.6, 1.8), (10.6, 2.0, -0.6)), ("side", (10.2, 2.6, 5.0), (10.3, 2.5, -0.6)), ("top", (6.4, 6.4, 1.6), (9.0, 4.4, -0.6)),
            ("cellar", (6.2, -0.2, 1.4), (9.8, -0.9, -2.5)), ("rail", (5.6, 2.6, 0.4), (9.4, 1.1, -2.6)), ("close", (12.9, 1.9, 1.0), (11.8, 1.5, 0.2))])


def arc(kit, part, r0, r1, z0, z1, a0, a1, tint, ease=0.008, n=10):
    """One curved length of the round frame, with softened edges."""
    ring = [(r1, z0 + ease), (r1, z1 - ease), (r1 - ease, z1), (r0 + ease, z1), (r0, z1 - ease), (r0, z0 + ease), (r0 + ease, z0), (r1 - ease, z0)]
    around = [0.0]
    for p, q in zip(ring, ring[1:] + ring[:1]):
        around.append(around[-1] + math.hypot(p[0] - q[0], p[1] - q[1]))
    k, u0, v0, rng = kit.wood_tiles, kit.rng.random(), kit.rng.random(), kit.rng
    sh = Sheet()
    rows, uvs = [], []
    off = rng.uniform(-0.002, 0.002)
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        row = [sh.v(Vector((math.cos(a) * (r + off), math.sin(a) * (r + off), z))) for r, z in ring]
        rows.append(row + [row[0]])
        uvs.append([(u0 + d * k, v0 + (a - a0) * r1 * k) for d in around])
    pieces(sh, rows, uvs, n)
    for row in (rows[0][:-1], rows[-1][:-1]):
        sh.f(list(row), [(u0 + ring[j][0] * k, v0 + ring[j][1] * k) for j in range(8)], WOOD)
    sh.bm.normal_update()
    for f in sh.bm.faces:  # outwards from the middle of the timber where the face is
        c = f.calc_center_median()
        a = min(max((math.atan2(c.y, c.x) - a0 + 1) % math.tau + a0 - 1, a0 + 0.01), a1 - 0.01)
        if f.normal.dot(c - Vector((math.cos(a), math.sin(a), 0)) * (r0 + r1) / 2 - Z * (z0 + z1) / 2) < 0:
            f.normal_flip()
    assert all(e.is_contiguous for e in sh.bm.edges if len(e.link_faces) == 2), "a face looks inwards"
    sh.commit(kit, part, tint=(*tint, 1))


def build_round_window():
    """Oak ring in eight lengths with a lattice in it. The bars are staggered: they never make a cross."""
    name = "RoundWindow"
    kit = Kit(TEX, seed=612, wood_tint=(0.50, 0.41, 0.33), wood_dark=1.0, dust=0.3, wear=0.25, weighted=True)
    kit.wood_set, kit.wood_tiles, kit.tone_size, kit.half_maps = "rough_wood", 1.4, 1024, True
    kit.ao_distance, kit.floor = 0.10, (0.05, 0.05, 0.045)
    rng = kit.rng
    part = kit.new_part(name)
    for i in range(8):
        a = math.tau * (i + 0.5) / 8
        q = rng.uniform(0.85, 1.1)
        for z0, z1, r0, r1 in ((-0.078, 0.078, 0.672, 0.752), (0.050, 0.092, 0.700, 0.815), (-0.092, -0.050, 0.700, 0.815)):
            arc(kit, part, r0, r1, z0, z1, a + 0.0022, a + math.tau / 8 - 0.0022, (q, q, q))
        for s in (-1, 1):
            for d in (0.05, -0.05):
                kit.nail(part, Vector((math.cos(a + d) * 0.775, math.sin(a + d) * 0.775, s * 0.0915)), Vector((0, 0, s)), 0.0065)
    bar = lambda p, q, w=0.036: beam(kit, part, p, q, w, 0.052, side=(Vector(q) - Vector(p)).cross(Z), rough=0.0018, segments=4, chamfer=0.010)
    reach = lambda d: math.sqrt(0.682 ** 2 - d * d)
    for x in (-0.235, 0.235):
        bar((x, -reach(x), 0), (x + 0.004, reach(x), 0), 0.040)
    bar((-0.222, 0.115, 0), (0.222, 0.109, 0))
    bar((-0.222, -0.330, 0), (0.222, -0.326, 0))
    for s in (-1, 1):
        bar((s * 0.248, -0.120, 0), (s * reach(0.12), -0.114, 0))
    finish(kit, name, [part], 1024, [("front", (0.5, 0.35, 2.1), (0, 0, 0)), ("close", (0.75, 0.45, 0.6), (0.45, 0.35, 0))])


BUILDERS = {"HouseStairs": build_house_stairs, "RoundWindow": build_round_window}

if __name__ == "__main__":
    build(BUILDERS)
