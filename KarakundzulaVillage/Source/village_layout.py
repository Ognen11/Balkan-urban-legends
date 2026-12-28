"""Shapes the hill, the road and the places of the houses, trees and fences.

Run with Blender's Python: python.exe village_layout.py <output folder>
Writes height.bin and control.bin (512 x 512, one metre per point, from -256) and layout.json.
"""
import json, sys
import numpy as np

SIZE, HALF = 512, 256
rng = np.random.default_rng(12)
X, Z = np.meshgrid(np.arange(SIZE) - HALF, np.arange(SIZE) - HALF)
X, Z = X.astype(np.float32), Z.astype(np.float32)


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(scale, seed):
    """Value noise with a smooth fade; scale is metres between random values."""
    r = np.random.default_rng(seed).random((SIZE // 2 + 4, SIZE // 2 + 4)).astype(np.float32)
    u, v = (X + HALF) / scale, (Z + HALF) / scale
    i, j = u.astype(int), v.astype(int)
    f, g = u - i, v - j
    f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    return (r[j, i] * (1 - f) + r[j, i + 1] * f) * (1 - g) + (r[j + 1, i] * (1 - f) + r[j + 1, i + 1] * f) * g - .5


# The hill climbs gently on the village side (south, +Z) and drops off steeply behind the church.
TOP = np.array([0., -62.])
HEIGHT = 46.
dx, dz = X - TOP[0], Z - TOP[1]
reach = np.where(dz > 0, 178., 92.)
r = np.sqrt((dx / 118.) ** 2 + (dz / reach) ** 2)
hill = HEIGHT * (1 - smooth(.10, 1.0, r)) ** 1.05
rim = np.sqrt(X ** 2 + Z ** 2)
# A ring of hills closes the valley, with a gap in the south where the road comes in.
ring = 46 * smooth(178, 262, rim) * (1 - .93 * np.exp(-(X / 26) ** 2) * (Z > 0))
H = hill + ring + 7 * noise(46, 1) * smooth(.55, 1.1, r) + 2.4 * noise(17, 2) * smooth(.3, .9, r)

ROAD = np.array([[-4, 236], [3, 200], [-6, 166], [6, 134], [34, 112], [56, 92], [52, 74], [22, 66], [-18, 64], [-52, 54],
                 [-66, 36], [-50, 20], [-16, 16], [22, 14], [50, 2], [56, -16], [38, -30], [14, -36], [0, -48]], float)


def spline(points, step=1.0):
    p = np.vstack([2 * points[0] - points[1], points, 2 * points[-1] - points[-2]])
    out = []
    for k in range(1, len(p) - 2):
        n = int(np.linalg.norm(p[k + 1] - p[k]) / step)
        for t in np.arange(n) / n:
            a, b, c, d = p[k - 1:k + 3]
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [points[-1]])


def at(field, x, z):
    i, j = np.clip(np.asarray(x) + HALF, 0, SIZE - 2), np.clip(np.asarray(z) + HALF, 0, SIZE - 2)
    a, b = i.astype(int), j.astype(int)
    f, g = i - a, j - b
    return (field[b, a] * (1 - f) + field[b, a + 1] * f) * (1 - g) + (field[b + 1, a] * (1 - f) + field[b + 1, a + 1] * f) * g


road = spline(ROAD)
road_y = at(H, road[:, 0], road[:, 1])
kernel = np.hanning(111); kernel /= kernel.sum()  # an even climb, though the hill is not even
road_y = np.convolve(np.pad(road_y, 55, mode="edge"), kernel, "valid")

road_d = np.full((SIZE, SIZE), 1e6, np.float32)
road_h = np.zeros((SIZE, SIZE), np.float32)
for (px, pz), py in zip(road, road_y):
    i, j = int(px) + HALF, int(pz) + HALF
    part = np.s_[max(j - 60, 0):j + 60, max(i - 60, 0):i + 60]
    d = (X[part] - px) ** 2 + (Z[part] - pz) ** 2
    m = d < road_d[part]
    road_d[part][m], road_h[part][m] = d[m], py
road_d = np.sqrt(road_d)

tangent = np.gradient(road, axis=0)
tangent /= np.linalg.norm(tangent, axis=1)[:, None]


def beside(where, side, offset):
    """A place next to the road: where is a point near it, side 1 is on the right when walking up."""
    k = np.argmin(((road - where) ** 2).sum(1))
    n = np.array([-tangent[k][1], tangent[k][0]]) * side
    p = road[k] + n * offset
    return p, np.degrees(np.arctan2(-n[0], -n[1]))  # the front (+Z) looks back at the road


# kind, a point on the road, side, distance from the road, extra turn, lit, model (the lit ones are made in build_houses.gd)
PLAN = [("cabin", (3, 142), -1, 11, 14, True), ("barn", (30, 116), 1, 11, -20, False, "barn"),
        ("stone", (36, 70), 1, 11.5, 6, True), ("cabin", (10, 65), 1, 11, -8, False, "cottage"), ("cabin", (-14, 64), 1, 11.5, 5, True),
        ("barn", (-36, 60), 1, 10.5, -12, False, "granary"), ("cabin", (14, 65), -1, 10.5, 10, False, "ruin"), ("stone", (-34, 61), -1, 11.5, -6, False, "tower"),
        ("stone", (-40, 18), -1, 11.5, -5, False, "stone_plain"), ("cabin", (-22, 17), -1, 11, 9, True), ("stone", (16, 14), -1, 11.5, -7, True),
        ("cabin", (34, 9), -1, 11.5, 6, False, "longhouse"), ("cabin", (-2, 15), 1, 10.5, -5, False, "boarded"), ("barn", (30, 11), 1, 10, 15, False, "crib"),
        ("cabin", (36, -31), 1, 11, 6, True), ("barn", (18, -35), -1, 10, 0, False, "barn_thatched")]
houses = []
for kind, where, side, offset, turn, lit, *model in PLAN:
    p, yaw = beside(np.array(where, float), side, offset)
    houses.append(dict(kind=kind, x=p[0], z=p[1], yaw=yaw + turn, lit=lit, pad=6.8, model=(model + [""])[0]))
houses.append(dict(kind="church", x=0., z=-66., yaw=0., lit=True, pad=11.5))
houses.append(dict(kind="belltower", x=12.5, z=-55., yaw=-12., lit=False, pad=3.5, model="belltower"))

# Road: trodden about 20 cm into the snow with a soft bank at both edges.
w = 1 - smooth(2.2, 9.5, road_d)
H = H * (1 - w) + road_h * w
H += .55 * noise(9, 3) * smooth(2.5, 7, road_d) + .22 * noise(4, 4) * smooth(2.2, 5, road_d)
H += -.20 * (1 - smooth(1.3, 2.4, road_d)) + .20 * np.exp(-((road_d - 3.2) / .8) ** 2)
pad_near = np.full((SIZE, SIZE), 1e9, np.float32)
well = dict(zip("xz", beside(np.array([0., 16.]), -1, 6.6)[0]), kind="well", pad=2.6)
for h in houses + [well]:
    d = np.hypot(X - h["x"], Z - h["z"])
    # The pad sits between the slope and the road, so the door is never far above or below it.
    k = np.argmin(((road - [h["x"], h["z"]]) ** 2).sum(1))
    level = .3 * float(at(H, h["x"], h["z"])) + .7 * road_y[k] + .15
    if h["kind"] == "church":
        level = road_y[-1] + .25
    if h["kind"] == "belltower":
        level = float(at(H, h["x"], h["z"]))
    q = (1 - smooth(h["pad"], h["pad"] + (4 if h["kind"] == "well" else 9), d)) * smooth(1.5, 4.0, road_d)
    H = H * (1 - q) + level * q
    h["y"] = level
    if h["kind"] != "well":
        pad_near = np.minimum(pad_near, d - h["pad"])

# A trodden way from the road to every door.
walk = np.full((SIZE, SIZE), 1e6, np.float32)
cabins = 0
for h in houses:
    if h["kind"] == "belltower":
        continue
    cabins += h["kind"] == "cabin"  # every second cabin is mirrored, see build_village.gd
    a = np.radians(h["yaw"])
    reach_out = 10.5 if h["kind"] == "church" else 4.6
    door = np.array([h["x"], h["z"]]) + reach_out * np.array([np.sin(a), np.cos(a)]) + ((-1.0 if cabins % 2 else 1.0) if h["kind"] == "cabin" else .4 if h["kind"] == "stone" else 0) * np.array([np.cos(a), -np.sin(a)])
    k = np.argmin(((road - door) ** 2).sum(1))
    d = road[k] - door
    t = np.clip(((X - door[0]) * d[0] + (Z - door[1]) * d[1]) / (d @ d), 0, 1)
    off = np.hypot(X - door[0] - d[0] * t, Z - door[1] - d[1] * t)
    q = (1 - smooth(.9, 4.2, off)) * smooth(1.2, 3.2, road_d)
    ramp = h["y"] * (1 - smooth(0, 1, t)) + (road_y[k] - .15) * smooth(0, 1, t)
    H = H * (1 - q) + (ramp - .08) * q
    walk = np.minimum(walk, off)
    h["gate"] = road[k] - d / np.hypot(*d) * 3.6  # where the way to the door leaves the road

gz, gx = np.gradient(H)
forest_slope = np.degrees(np.arctan(np.hypot(gx, gz)))  # the forest was planted before the graveyard, and stays as it was

# The graveyard, on flat ground in the forest below the western bend. Four graves for each of the twelve houses (barns
# do not count), a quarter of them dug out. The heads lie to the west. The burial counts on what is said here.
YARD, YARD_HALF, YARD_Y = np.array([-93., 56.]), np.array([14.5, 16.5]), 3.6
dig = np.random.default_rng(31)
out_of = np.hypot(np.maximum(np.abs(X - YARD[0]) - YARD_HALF[0], 0), np.maximum(np.abs(Z - YARD[1]) - YARD_HALF[1], 0))
gate = YARD + [YARD_HALF[0], 0]
k = np.argmin(((road - gate) ** 2).sum(1))
d = road[k] - gate
t = np.clip(((X - gate[0]) * d[0] + (Z - gate[1]) * d[1]) / (d @ d), 0, 1)
off = np.hypot(X - gate[0] - d[0] * t, Z - gate[1] - d[1] * t)
yard_floor = YARD_Y + .5 * noise(13, 41) + .14 * noise(4, 42)
q = (1 - smooth(0, 13, out_of)) * smooth(2.4, 9, road_d)
H = H * (1 - q) + yard_floor * q
q = (1 - smooth(1.4, 6, off)) * smooth(1.2, 3.2, road_d)
H = H * (1 - q) + (YARD_Y * (1 - smooth(0, 1, t)) + (road_y[k] - .15) * smooth(0, 1, t) - .06) * q
aisle = np.where((np.abs(X - YARD[0]) < YARD_HALF[0]) & (out_of < 1), np.abs(Z - YARD[1]), 1e6)
walk = np.minimum(walk, np.minimum(off, aisle + .5))
graves = []
OPEN = {1, 6, 9, 13, 20, 23, 26, 29, 34, 38, 41, 44}
for row in range(8):  # north to south, with the way in between the fourth and the fifth
    for column in range(6):
        x = YARD[0] - 11.4 + column * 4.45 + dig.uniform(-.3, .3)
        z = YARD[1] + (row - 3.5) * 3.45 + (1.3 if row > 3 else -1.3) + dig.uniform(-.3, .3)
        is_open = len(graves) in OPEN
        if is_open:  # its hole takes away whole points of the ground
            x, z = np.floor(x) + .5, np.floor(z) + .5
        graves.append(dict(x=float(x), z=float(z), turn=0. if is_open else float(dig.uniform(-6, 6)), open=is_open))
for dug in [g for g in graves if g["open"]]:  # the Karakundzula stands at the foot of it: no headstone within 2.9 m
    for g in graves:
        if 0 < g["x"] - dug["x"] < 5 and abs(g["z"] - dug["z"]) < 1.7 and not g["open"]:
            g["x"] = max(g["x"], dug["x"] + 2.9 + 1.42)
for g in graves:
    y = float(at(H, g["x"], g["z"]))
    if g["open"]:  # level around the hole, so its rim fits
        q = 1 - smooth(2.6, 4.2, np.hypot((X - g["x"]) * .85, Z - g["z"]))
        H = H * (1 - q) + y * q
    else:  # the snow lies in a low back over it
        H = H + .17 * np.exp(-(np.abs(X - g["x"]) / 1.35) ** 4 - (np.abs(Z - g["z"]) / .85) ** 2)
hole = np.zeros((SIZE, SIZE), bool)
for g in graves:
    g["y"] = float(at(H, g["x"], g["z"]))
    if g["open"]:
        i, j = int(np.floor(g["x"])) + HALF, int(np.floor(g["z"])) + HALF
        hole[j:j + 2, i:i + 2] = True

gz, gx = np.gradient(H)
slope = np.degrees(np.arctan(np.hypot(gx, gz)))

# Paint: 0 snow, 1 bare rock on the steep faces, 2 trodden snow with earth showing through.
rock = smooth(42, 54, slope + 12 * noise(7, 5)) * smooth(9, 16, pad_near) * smooth(10, 16, road_d)
trod = (1 - smooth(.9, 2.3, road_d + 1.4 * noise(3, 6))) * (.72 + .5 * noise(5, 7))
trod = np.maximum(trod, (1 - smooth(.3, 1.3, walk + noise(3, 6))) * (.72 + .5 * noise(4, 7)))
over = np.where(rock > trod, 1, 2).astype(np.uint32)
blend = (np.clip(np.maximum(rock, trod), 0, 1) * 255).astype(np.uint32)
control = (over << 22) | (blend << 14) | (hole.astype(np.uint32) << 2)

# Trees: thick forest around the hill, only a few between the houses so the village stays visible.
trees = []
cell = {}
wood = noise(30, 10)
spots = rng.uniform(-240, 240, (22000, 2))
xs, zs = spots.T
# Keep a view of the hill open from where the road comes in.
opening = (zs > 40) & (zs < 178) & (np.abs(xs - 4) < 9 + (178 - zs) * .30)
free = ~(opening & (rng.random(len(xs)) < .97)) & (np.minimum(at(road_d, xs, zs), at(pad_near, xs, zs) + 1.5) > 6) & (at(forest_slope, xs, zs) < 40)
on_hill = 1 - smooth(.62, .95, at(r, xs, zs))
chance = .9 + at(wood, xs, zs) - 1.02 * on_hill * np.where(zs > -75, 1, .55)
for x, z in spots[free & (rng.random(len(spots)) < chance)]:
    gap = 5.8
    key = (int(x // gap), int(z // gap))
    if any((x - a) ** 2 + (z - b) ** 2 < gap * gap for i in (-1, 0, 1) for j in (-1, 0, 1) for a, b in cell.get((key[0] + i, key[1] + j), [])):
        continue
    cell.setdefault(key, []).append((x, z))
    trees.append([round(float(v), 3) for v in (x, float(at(H, x, z)) - .12, z, rng.uniform(0, 360), rng.uniform(.62, 1.12))] + [int(rng.integers(0, 3))])

trees = [t for t in trees if at(out_of, t[0], t[2]) > 3 and at(off, t[0], t[2]) > 2.6]

# Fences beside the road, broken up by noise and always open where a way leads to a door. Each piece runs from post to
# post, so the rails of neighbours meet on any slope and in any bend.
fences, posts = [], []
for side in (-1, 1):
    line = road + np.stack([-tangent[:, 1], tangent[:, 0]], 1) * 3.5 * side
    near = at(pad_near, *line.T)
    good = (at(road_d, *line.T) > 3.2) & (near > 1) & (near < 9) & (at(walk, *line.T) > 3.0) & (at(noise(26, 20 + side), *line.T) > -.02)
    good[:70] = good[-30:] = False
    good[1:] &= (np.diff(line, axis=0) * tangent[1:]).sum(1) > .2  # not where the inside of a bend folds back
    edges = np.flatnonzero(np.diff(good.astype(int))) + 1
    for a, b in zip(edges[::2], edges[1::2]):
        run = line[a:b]
        along = np.r_[0, np.cumsum(np.hypot(*np.diff(run, axis=0).T))]
        if along[-1] < 5:
            continue
        stops = np.linspace(0, along[-1], round(along[-1] / 2) + 1)
        px, pz = np.interp(stops, along, run[:, 0]), np.interp(stops, along, run[:, 1])
        p = np.round(np.stack([px, at(H, px, pz), pz], 1).astype(float), 3).tolist()
        fences += [q + w for q, w in zip(p, p[1:])]
        posts.append(p[-1])

props = []
def prop(kind, x, z, yaw):
    props.append(dict(kind=kind, x=round(float(x), 3), y=round(float(at(H, x, z)), 3), z=round(float(z), 3), yaw=float(yaw)))
for k, h in enumerate(houses):
    if h["kind"] in ("church", "belltower"):
        continue
    a = np.radians(h["yaw"]); right = np.array([np.cos(a), -np.sin(a)]); front = np.array([np.sin(a), np.cos(a)])
    c = np.array([h["x"], h["z"]])
    if h["kind"] != "barn":
        prop("woodpile", *(c + right * 5.1 * (1 if k % 2 else -1) - front * .6), h["yaw"] + 90)
    if h["lit"]:  # a lantern by the road says you can go in
        to_door = c - h["gate"]
        to_door /= np.hypot(*to_door)
        prop("lantern", *(h["gate"] + np.array([-to_door[1], to_door[0]]) * 1.5), np.degrees(np.arctan2(-to_door[0], -to_door[1])))
for x in (-2.6, 2.6):
    prop("lantern", x, -52.6, 0)
prop("well", well["x"], well["z"], 20)
prop("lantern", gate[0] + .9, gate[1] + 2.2, 200)  # at the way into the graveyard, and at the far end of its aisle
prop("lantern", YARD[0] - 9.2, YARD[1] - .3, 20)

H.astype("<f4").tofile(sys.argv[1] + "/height.bin")
control.astype("<u4").tofile(sys.argv[1] + "/control.bin")
num = lambda o: float(o) if isinstance(o, np.floating) else o
json.dump(dict(houses=[{k: num(v) for k, v in h.items() if k != "gate"} for h in houses], trees=trees, graves=graves,
               yard=dict(x=float(YARD[0]), y=float(at(H, *YARD)), z=float(YARD[1]), half=YARD_HALF.tolist()), fences=fences, posts=posts, props=props,
               road=[[round(float(p[0]), 3), round(float(at(H, *p)), 3), round(float(p[1]), 3)] for p in road]),
          open(sys.argv[1] + "/layout.json", "w"))
around = out_of < 25
print("graves %d, open %d; steepest near the graveyard %.0f deg" % (len(graves), sum(g["open"] for g in graves), slope[around].max()))
grade = np.degrees(np.arctan(np.abs(np.gradient(road_y))))
print("road %d m, climb %.1f m, steepest %.1f deg; %d trees, %d fences; height %.1f..%.1f" % (len(road), road_y[-1] - road_y[0], grade.max(), len(trees), len(fences), H.min(), H.max()))
for i, a in enumerate(houses):
    for b in houses[i + 1:]:
        d = np.hypot(a["x"] - b["x"], a["z"] - b["z"])
        if d < 13.5: print("close:", a["kind"], b["kind"], round(d, 1), [round(a["x"]), round(a["z"])])
    print(a["kind"], round(a["x"]), round(a["z"]), "road gap %.1f" % at(road_d, a["x"], a["z"]), "pad-road dy %.1f" % (a["y"] - road_y[np.argmin(((road - [a["x"], a["z"]]) ** 2).sum(1))]))
try:
    import OpenImageIO as o
    shade = np.clip(.55 + (gx * .7 + gz * -.5) * .5, 0, 1)
    pic = np.stack([shade * (1 - .5 * trod), shade * (1 - .4 * trod - .3 * rock), shade * (1 - .6 * trod - .5 * rock)], 2)
    for t in trees: pic[int(t[2]) + HALF, int(t[0]) + HALF] = (0, .3, .05)
    for h in houses: pic[int(h["z"]) + HALF - 4:int(h["z"]) + HALF + 4, int(h["x"]) + HALF - 4:int(h["x"]) + HALF + 4] = (.8, .1, .1) if h["lit"] else (.3, .1, .4)
    pic = pic.astype(np.float32).copy()
    b = o.ImageBuf(o.ImageSpec(SIZE, SIZE, 3, o.FLOAT)); b.set_pixels(o.ROI(0, SIZE, 0, SIZE, 0, 1, 0, 3), pic)
    o.ImageBufAlgo.resize(b, roi=o.ROI(0, 1024, 0, 1024, 0, 1, 0, 3)).write(sys.argv[1] + "/map.jpg")
except ImportError:
    pass
