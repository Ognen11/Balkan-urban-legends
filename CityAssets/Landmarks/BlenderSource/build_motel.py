"""The motel of the Dancing Lady level, after Ogi's pictures.
Run: blender -b --factory-startup --python build_motel.py -- <repo root>
Its own space: door at x 0, z 0; the street is +z; walls x -14.2..10, z -14..0; floors at 0.06 and 3.0."""
import os, sys
ROOT = sys.argv[sys.argv.index('--') + 1]
HERE = os.path.join(ROOT, 'CityAssets', 'Landmarks')
exec(compile(open(os.path.join(HERE, 'BlenderSource', 'landmark_kit.py'), encoding='utf8').read(), 'landmark_kit.py', 'exec'))
FONT = os.path.join(ROOT, 'UI', 'Fonts', 'Newsreader.ttf')
F, UP, C1, C2, EAVE = .06, 3.0, 2.90, 5.90, 6.0
X0, X1, Z1 = -14.22, 10.02, -14.02
OUT, IN = .02, -.18
BAYS = [-12.1, -7.9, -3.7, 3.7, 7.9]
PAIR, WW = .77, 1.04
LOW, HIGH = (.80, 2.60), (3.78, 5.46)
DOOR, ARCH = 2.22, 2.80
WALL = C1 - F
rng = random.Random(9)

# ---------------------------------------------------------------- the front
part('Out')
place()
W = X1 - X0
holes = [(c + s * PAIR - WW / 2 - X0, c + s * PAIR + WW / 2 - X0, y0, y1) for c in BAYS for s in (-1, 1) for y0, y1 in (LOW, HIGH)]
holes += [(s * .62 - .48 - X0, s * .62 + .48 - X0, 3.92, 5.40) for s in (-1, 1)] + [(-.86 - X0, .86 - X0, 0, ARCH)]
sheet('brick', (X0, 0, OUT), (W, 0, 0), (0, EAVE, 0), holes, .5)
for x0, x1 in ((X0, -1.60), (1.60, X1)):
    sheet('stucco', (x0, 0, OUT + .05), (x1 - x0, 0, 0), (0, .46, 0), step=.4, uv0=(x0 + 15, 0))
    sheet('stone', (x0, .46, OUT + .05), (x1 - x0, 0, 0), (0, 0, -.05), step=.5)
# A course of bricks on end between the floors
u = W / 4
quad('brick', (X0, 2.96, OUT + .045), (X1, 2.96, OUT + .045), (X1, 3.20, OUT + .045), (X0, 3.20, OUT + .045), ((.02, 0), (.02, u), (.08, u), (.08, 0)))
for y in (2.945, 3.215):
    box('brick', W, .035, .07, (X0 + X1) / 2, y, OUT + .025)


def block(x0, x1, y0, y1, z=.055):
    g = .005
    d = z + rng.uniform(-.004, .004)
    between('stone', x0 + g, x1 - g, y0 + g, y1 - g, OUT - .02, OUT + d, .007)


def surround(c, y0, y1):
    """Cut stone round a pair of windows, toothed into the brick."""
    a, b = PAIR - WW / 2, PAIR + WW / 2
    n = round((y1 - y0 + .30) / .295)
    h = (y1 - y0 + .30) / n
    for i in range(n):
        y = y0 + i * h
        wide = .30 if i % 2 else .46
        if y + h / 2 < y1:
            block(c - b - wide, c - b, y, y + h); block(c + b, c + b + wide, y, y + h)
            block(c - a, c + a, y, y + h)
        else:
            edge = c - b - wide
            for k in range(5):
                e = edge + (2 * (b + wide)) / 5
                block(edge, e, y, y + h)
                edge = e
    box('stone', 2 * b + .70, .10, .16, c, y0 - .055, OUT + .06, .012)
    if y0 < 1:
        for k in range(6):
            x = c - b - .44 + k * (2 * b + .88) / 6
            block(x, x + (2 * b + .88) / 6, .46, y0 - .105, .05)
    for s in (-1, 1):
        for e in (-1, 1):
            between('stone', c + s * PAIR + e * WW / 2, c + s * PAIR + e * (WW / 2 + .02), y0, y1, -.14, OUT, 0)
        between('stone', c + s * PAIR - WW / 2, c + s * PAIR + WW / 2, y1, y1 + .02, -.14, OUT, 0)


for c in BAYS:
    surround(c, *LOW)
    surround(c, *HIGH)
# Corner stones
for x, s in ((X0, 1), (X1, -1)):
    for i in range(18):
        if i in (9, 10):
            continue
        y, w = .46 + i * .306, .34 if i % 2 else .20
        if y + .3 < 5.95:
            block(x, x + w, y, y + .306) if s > 0 else block(x - w, x, y, y + .306)
# Stone round the front door, with its arch
for s in (-1, 1):
    for i in range(10):
        y, w = i * .29, .74 if i % 2 else .58
        x0, x1 = s * .86, s * (.86 + w)
        block(min(x0, x1), max(x0, x1), y, y + .29, .06)
    between('stone', s * .86, s * .90, 0, ARCH, -.20, OUT + .02, 0)
steps = 18
arc = [(.86 * math.cos(a), DOOR + .06 + .50 * math.sin(a)) for a in np.linspace(0, math.pi, steps + 1)]
for (ax, ay), (bx, by) in zip(arc, arc[1:]):
    quad('stone', (bx, by, OUT + .055), (ax, ay, OUT + .055), (ax, 2.95, OUT + .055), (bx, 2.95, OUT + .055), ((bx / 2, by / 2), (ax / 2, ay / 2), (ax / 2, 1.47), (bx / 2, 1.47)))
    quad('stone', (ax, ay, OUT + .055), (bx, by, OUT + .055), (bx, by, -.18), (ax, ay, -.18))
# Side and back walls: render above, brick below, as at the picture's corner
for s in (-1, 1):
    x = X1 if s > 0 else X0
    start, along = ((x, 0, OUT), (0, 0, Z1 - OUT)) if s > 0 else ((x, 0, Z1), (0, 0, OUT - Z1))
    sheet('brick', start, along, (0, 3.0, 0), step=.8)
    sheet('stucco', (start[0], 3.0, start[2]), along, (0, 3.0, 0), step=.8, uv0=(2, 0))
    box('stone', .06, .12, 14.06, x + s * .02, 3.0, -7)
    for z in (-1.6, -4.4, -9.0, -12.0):
        for y0, y1 in (LOW, HIGH):
            place(x, 0, z, 90 * s)
            box('stone', 1.24, .10, .12, 0, y0 - .05, .05); box('stone', 1.24, .16, .06, 0, y1 + .08, .03)
            quad('darkglass', (-.5, y0, .012), (.5, y0, .012), (.5, y1, .012), (-.5, y1, .012))
            window(1.04, y0, y1, .03, deep=.05, rows=2, mat='cream', glass=None, post=.055)
            place()
sheet('brick', (X1, 0, Z1), (-W, 0, 0), (0, EAVE, 0), step=1.2)
# Eaves, gutters and the tiled hip roof
E = .85
x0, x1, z0, z1 = X0 - E, X1 + E, Z1 - E, OUT + E
put('darkwood', [(x0, 5.98, z0), (x1, 5.98, z0), (x1, 5.98, z1), (x0, 5.98, z1)], [(0, 1, 2, 3)])
for s, z in ((1, z1), (-1, z0)):
    box('darkwood', x1 - x0, .20, .03, (x0 + x1) / 2, 6.06, z)
for x in (x0, x1):
    box('darkwood', .03, .20, z1 - z0, x, 6.06, (z0 + z1) / 2)
box('darkwood', W, .34, .05, (X0 + X1) / 2, 5.80, OUT + .03)
for i in range(29):
    box('darkwood', .08, .13, E - .05, X0 + .1 + i * (W - .2) / 28, 5.92, OUT + E / 2)
R0, RIDGE = 6.15, 9.0
o = .10
mid = (z0 + z1) / 2
run = (z1 - z0) / 2 + o
ra, rb = (x0 - o + run, RIDGE, mid), (x1 + o - run, RIDGE, mid)
c = [(x0 - o, R0, z1 + o), (x1 + o, R0, z1 + o), (x1 + o, R0, z0 - o), (x0 - o, R0, z0 - o)]
slope = math.hypot(run, RIDGE - R0)
roof = lambda along, up: (along / 2.4, up / 2.4)
quad('rooftiles', c[0], c[1], rb, ra, (roof(0, 0), roof(c[1][0] - c[0][0], 0), roof(rb[0] - c[0][0], slope), roof(run, slope)))
quad('rooftiles', c[2], c[3], ra, rb, (roof(0, 0), roof(c[1][0] - c[0][0], 0), roof(rb[0] - c[0][0], slope), roof(run, slope)))
put('rooftiles', [c[1], c[2], rb], [(0, 1, 2)], uvs=[roof(0, 0), roof(2 * run, 0), roof(run, slope)])
put('rooftiles', [c[3], c[0], ra], [(0, 1, 2)], uvs=[roof(0, 0), roof(2 * run, 0), roof(run, slope)])
pitch = (RIDGE - R0) / run
for i in range(int((c[1][0] - c[0][0]) / .21)):
    x = c[0][0] + .12 + i * .21
    j = rng.uniform(-.012, .012)
    tube('clay', [(x, R0 - .005, z1 + o + .06 + j), (x, R0 + pitch * .42, z1 + o - .36)], [.082, .070], 8, caps=False)
for a, b in ((c[0], ra), (c[1], rb), (ra, rb)):
    a, b = Vector(a), Vector(b)
    n = int((b - a).length / .34)
    for i in range(n):
        p, q = a.lerp(b, i / n), a.lerp(b, min((i + 1.15) / n, 1))
        tube('clay', [p, q], [.115, .095], 8, caps=False)
place(.9, 0, mid + 2.6)
box('brick', .72, 1.7, .60, 0, 8.55, 0, .01); box('stone', .84, .09, .72, 0, 9.42, 0, .01)
for sx in (-1, 1):
    box('iron', .04, .20, .5, sx * .30, 9.55, 0)
put('tin', [(-.46, 9.64, .40), (.46, 9.64, .40), (.46, 9.64, -.40), (-.46, 9.64, -.40), (0, 9.86, 0)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)])
place()
half = [(.07 * math.cos(a), .07 * math.sin(a)) for a in np.linspace(math.pi, 2 * math.pi, 9)]
for r, flip in ((1, 1), (.92, -1)):
    pts = [(x, 6.10 + q * r, z1 + .09 + p * r) for x in (x0, x1) for p, q in half]
    faces = [(i, 9 + i, 10 + i, i + 1)[::-flip] for i in range(8)]
    put('tin', pts, faces, smooth(pts, faces))
for x in (X0 + .32, X1 - .34):
    tube('rust', bend([(x, 6.05, z1 + .09), (x, 5.90, z1 + .07), (x, 5.62, .32), (x, 5.45, .15), (x, 5.2, .125)], 5), .052, 12)
    tube('rust', [(x, 5.2, .125), (x, .35, .125)], .052, 12)
    tube('rust', bend([(x, .35, .125), (x, .20, .14), (x, .12, .25)], 4), .052, 12)
    for y in (.8, 1.9, 3.1, 4.3, 5.1):
        tube('iron', [(x, y - .02, .125), (x, y + .02, .125)], .060, 12)
# The sign in its red neon
place(0, 3.44, OUT + .07)
sign_board('navy', 3.05, .74, deep=.07)
for s in (-1, 1):
    tube('neon', [(-1.46, s * .315, .115), (1.46, s * .315, .115)], .011, 8)
    tube('neon', [(s * 1.46, -.315, .115), (s * 1.46, .315, .115)], .011, 8)
for x in (-1.2, -.4, .4, 1.2):
    for s in (-1, 1):
        box('iron', .02, .035, .05, x, s * .315, .09)
raised('letters', 'MOTEL', 0, .09, .07, 1.52, .03)
raised('letters', 'PRENOĆIŠTE', 0, -.195, .07, 1.06, .02)
# House rules where the picture has a notice
place(1.36, 1.92, OUT + .072, roll=1.2)
quad('paper', (-.15, -.23, 0), (.15, -.225, .003), (.15, .22, 0), (-.15, .225, .003))
words('ink', 'KUĆNI RED', .04, 0, .165, .0045, .0004, FONT, .0006, fit=.22)
for i, (line, w) in enumerate((('1. Ključ se ostavlja na recepciji.', .25), ('2. Tišina posle 22 h.', .17), ('3. Ne otvarati prozore noću.', .22), ('4. Muzika je zabranjena.', .19))):
    words('ink', line, .02, -.125 + w / 2, .10 - i * .055, .0045, .0004, FONT, 0, fit=w)
place()

# ---------------------------------------------------------------- windows seen from the street
part('Mid')
MZ = -.085


def sash(x, y0, y1, mat='black', lace=True, back=True, blind=False, lit=False, wide=WW):
    part('Mid' if not back else 'Out')
    place(x, 0, 0)
    window(wide, y0, y1, MZ, deep=.09, post=.06, rows=2, mat=mat, small=.055)
    h = y1 - y0
    if lit:
        place(x, y1 - .08, MZ - .16)
        curtain('lace', wide - .10, h * .62, 7, .02, 3, .55, 1.6, 1.5)
    elif blind:
        for k in range(int((h - .1) / .055)):
            box('blind', wide - .13, .046, .006, 0, y1 - .10 - k * .055, MZ - .10, 0)
    elif lace:
        for s in (-1, 1):
            place(x + s * wide * .235, y1 - .08, MZ - .13)
            curtain('lace', wide * .47, h - .16, 5, .018, int(x * 10 + y0 * 3 + s), 0, 1.6, 1.5)
    place(x, 0, 0)
    if back:
        g = 'litroom' if lit else 'night'
        quad(g, (-wide / 2, y0, MZ - .32), (wide / 2, y0, MZ - .32), (wide / 2, y1, MZ - .32), (-wide / 2, y1, MZ - .32))
    place()


for c in BAYS:
    for s in (-1, 1):
        x = c + s * PAIR
        real = c == -12.1 or (c == -3.7 and s > 0)
        sash(x, *LOW, back=not real)
        sash(x, *HIGH, lit=(c == -7.9 and s > 0), blind=(c == 3.7 and s > 0) or (c == -12.1 and s < 0))
for s in (-1, 1):
    sash(s * .62, 3.92, 5.40, 'cream', wide=.96)
part('Mid')
# Fanlight over the door
for x in (-.43, 0, .43):
    top = DOOR + .06 + .50 * math.sqrt(1 - (x / .86) ** 2)
    tube('brown', [(x * .35, DOOR + .06, -.09), (x, top, -.09)], .014, 6)
fan = [(px, py, -.09) for px, py in arc]
put('amberglass', fan + [(0, DOOR + .06, -.09)], [(i, i + 1, steps + 1) for i in range(steps)], uvs=[(p[0], p[1]) for p in fan] + [(0, 0)])
tube('brown', [(px * .97, py - .012, -.09) for px, py in arc], .022, 6)
box('brown', 1.74, .10, .16, 0, DOOR + .02, -.09, .006)
for s in (-1, 1):
    box('brown', .06, DOOR, .16, s * .835, DOOR / 2, -.09, .005)
box('stone', 1.74, .07, .46, 0, .03, .0, .01)

# ---------------------------------------------------------------- lobby
LX0, LX1, LZ = -3.55, 5.72, -4.40
CW = 1.22
part('Lobby')


def wall_x(x0, x1, z, face, y0=F, y1=C1, holes=(), u=0, step=.3, mat='wall'):
    """A wall along x at z. face 1 looks at +z. Openings are (x0, x1, y0, y1) in the building's space."""
    a, b = min(x0, x1), max(x0, x1)
    hs = [((h[0] - a, h[1] - a) if face > 0 else (b - h[1], b - h[0])) + (h[2] - y0, h[3] - y0) for h in holes]
    sheet(mat, (a if face > 0 else b, y0, z), ((b - a) * face, 0, 0), (0, y1 - y0, 0), hs, step, WALL if mat == 'wall' else None, (u, 0))


def wall_z(z0, z1, x, face, y0=F, y1=C1, holes=(), u=0, step=.3, mat='wall'):
    """A wall along z at x. face 1 looks at +x."""
    a, b = min(z0, z1), max(z0, z1)
    hs = [((b - h[1], b - h[0]) if face > 0 else (h[0] - a, h[1] - a)) + (h[2] - y0, h[3] - y0) for h in holes]
    sheet(mat, (x, y0, b if face > 0 else a), (0, 0, -(b - a) * face), (0, y1 - y0, 0), hs, step, WALL if mat == 'wall' else None, (u, 0))


def floor(mat, x0, x1, z0, z1, y=F, step=.35):
    sheet(mat, (x0, y, z1), (x1 - x0, 0, 0), (0, 0, z0 - z1), step=step, uv0=(x0 + 20, -z1))


def ceiling(x0, x1, z0, z1, y=C1, holes=(), step=.4, uv=(0, 0)):
    hs = [(h[0] - x0, h[1] - x0, h[2] - z0, h[3] - z0) for h in holes]
    sheet('ceiling', (x0, y, z0), (x1 - x0, 0, 0), (0, 0, z1 - z0), hs, step, uv0=(x0 + uv[0], z0 + uv[1]))


SX0, RISE, GO = 1.62, .18375, .275           # stairs: first riser, step height, step depth
N1, N2 = 10, 6
SX1 = SX0 + (N1 - 1) * GO                       # where the turn begins
TURN = F + N1 * RISE
SZ = -2.95                                      # the open side of the first flight
SV = 2.15                                       # the lobby ceiling ends here; further on the player would bump into it
place()
floor('tiles', LX0, LX1, LZ, IN + .02)
ceiling(LX0, LX1, LZ, 0, holes=[(SV, LX1, LZ, SZ)], uv=(1.3, 3.1))
door_hole = (-.86, .86, 0, ARCH)
front_holes = [(-3.7 + PAIR - WW / 2, -3.7 + PAIR + WW / 2, *LOW), door_hole, (3.7 - PAIR - WW / 2, 3.7 - PAIR + WW / 2, *LOW), (3.7 + PAIR - WW / 2, 3.7 + PAIR + WW / 2, *LOW)]
wall_x(LX0, LX1, IN, -1, holes=front_holes, u=2)
wall_z(LZ, 0, LX0, 1, u=1.1)
wall_z(SZ, 0, LX1, -1, u=4)
CH = 2.46
wall_x(LX0, SX0, LZ, 1, holes=[(-CW, CW, 0, CH)], u=4.6)


def climb(points, x_or_z, normal, slope, top, u=0):
    """Wall beside a flight: the painted band climbs with the steps. points = positions along the wall."""
    cols = points
    ys = np.linspace(0, 1, 17)
    pts, uvs = [], []
    for k in cols:
        base = slope(k)
        for t in ys:
            y = (base - .25) + (top - base + .25) * t
            pts.append((k, y, x_or_z) if normal[2] else (x_or_z, y, k))
            uvs.append(((k + u) / 8, min(max(y - base, .0) / WALL, .97)))
    m = len(ys)
    faces = []
    for i in range(len(cols) - 1):
        for j in range(m - 1):
            f = (i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1)
            a, b, c = (Vector(pts[q]) for q in f[:3])
            faces.append(f if (b - a).cross(c - a).dot(Vector(normal)) > 0 else f[::-1])
    put('wall', pts, faces, [normal] * len(pts), uvs)


up1 = lambda x: F + min(max((x - SX0) / GO + .4, 0), N1) * RISE
climb(list(np.linspace(SX0, SX1 + .02, 14)), LZ, (0, 0, 1), up1, C2, u=6)
wall_z(LZ, SZ, LX1, -1, TURN, C2, u=2)                       # end wall over the turn
wall_x(SV, LX1, SZ, -1, C1, C2, u=1)                         # above the lobby ceiling's edge
wall_z(LZ, SZ, SV, 1, C1, C2, u=5)
AX0, AX1 = SX1, LX1                                           # the second flight goes back between these
ZT = LZ
up2 = lambda z: TURN + min(max((ZT - z) / GO + .4, 0), N2) * RISE
zs = list(np.linspace(ZT, -6.0, 9))
climb(zs, AX0, (1, 0, 0), up2, C2, u=1)
climb(zs, AX1, (-1, 0, 0), up2, C2, u=3)
ceiling(SV, LX1, -6.0, SZ, C2, uv=(.5, .8))
# The steps
def steps_x():
    for i in range(N1):
        x, y = SX0 + i * GO, F + (i + 1) * RISE
        end = LX1 if i == N1 - 1 else x + GO + .01
        between('terrazzo', x - .025, end, y - .035, y, LZ, SZ + .03, .010)
        between('riser', x, end, F, y - .035, LZ, SZ, 0)
steps_x()
for i in range(N2):
    z, y = ZT - i * GO, TURN + (i + 1) * RISE
    end = -6.02 if i == N2 - 1 else z - GO - .01
    between('terrazzo', AX0, AX1, y - .035, y, z + .025, end, .010)
    between('riser', AX0, AX1, TURN - .3, y - .035, z, end, 0)
# Handrails
rail = lambda x: up1(x) + .88
tube('rail', bend([(SX0 + .03, rail(SX0) - .02, LZ + .015), (SX0 + .02, rail(SX0) + .0, LZ + .075), (SX0 + .30, rail(SX0 + .30), LZ + .075), (SX1 - .1, rail(SX1 - .1), LZ + .075), (SX1 + .05, rail(SX1) + .04, LZ + .015)], 5), .021, 10)
for x in (2.0, 2.9, 3.8):
    tube('iron', bend([(x, rail(x) - .10, LZ), (x, rail(x) - .09, LZ + .06), (x, rail(x) - .02, LZ + .075)], 3), .008, 6)
tube('rail', [(AX1 - .07, up2(ZT) + .92, ZT), (AX1 - .07, up2(-5.9) + .90, -5.9)], .021, 10)
# Pipes under the ceiling and up to the lamp
tube('pipe', [(LX0 + .03, 2.80, -.3), (LX0 + .03, 2.80, LZ + .03), (2.2, 2.80, LZ + .03)], .013, 8)
tube('pipe', bend([(1.8, 2.80, LZ + .03), (2.05, 2.82, LZ + .03), (2.22, 2.98, LZ + .03), (3.22, 3.02, LZ + .03), (3.30, 3.10, LZ + .03), (3.30, 3.36, LZ + .03)], 4), .013, 8)
for x in (-2.8, -1.7, -.5, .7, 1.8):
    box('iron', .02, .04, .035, x, 2.80, LZ + .018)
place(3.62, 3.38, LZ + .02)
box('iron', .34, .15, .05, 0, 0, .02, .02)
part('Glow')
tube('caged_lit', [(-.10, 0, .07), (.10, 0, .07)], .048, 14)
for x in (-.12, -.06, 0, .06, .12):
    tube('steel', bend([(x, -.07, .04), (x, -.055, .11), (x, 0, .135), (x, .055, .11), (x, .07, .04)], 3), .004, 5)
part('Lobby')
place()
globe(-2.05, 2.22, -2.55, C1, 'globe_lit', .15)
# Coat hook
place(LX0, 1.95, -2.15, 90)
for s in (0,):
    tube('iron', bend([(0, .06, .01), (0, .05, .07), (.0, .10, .10)], 4), .010, 7); tube('iron', bend([(0, .03, .01), (0, -.05, .04), (0, -.04, .09), (0, .0, .10)], 4), .009, 7)
    box('iron', .035, .14, .008, 0, .02, .005)

# Reception
place(0, F, 0)
RX0, RX1, RZ0, RZ1, RH, RR = LX0 + .02, -1.42, LZ + .02, -2.98, 1.02, .34
outline = [(RX0, RZ1), (RX1 - RR, RZ1)] + [(RX1 - RR + RR * math.sin(a), RZ1 - RR + RR * math.cos(a)) for a in np.linspace(0, math.pi / 2, 9)][1:] + [(RX1, RZ0)]


def ribbon(mat, line, y0, y1, grow=0.0):
    pts, uvs, d, faces = [], [], 0, []
    nrm = []
    for i, (x, z) in enumerate(line):
        a, b = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
        t = Vector((b[0] - a[0], 0, b[1] - a[1])).normalized()
        n = Vector((0, 1, 0)).cross(t)
        if n.z < -.001 or n.x < -.001:
            n = -n
        if i:
            d += math.hypot(x - line[i - 1][0], z - line[i - 1][1])
        for y in (y0, y1):
            pts.append((x + n.x * grow, y, z + n.z * grow)); nrm.append(n); uvs.append((d / 1.2, y / 1.2))
    for i in range(len(line) - 1):
        faces.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    put(mat, pts, faces, nrm, uvs)


ribbon('walnut', outline, .10, RH - .05)
ribbon('brown', outline, 0, .12, .012)
ribbon('walnut', outline, RH - .05, RH, .045)
ribbon('brown', outline, RH - .10, RH - .05, .015)
dist = 0
for (ax, az), (bx, bz) in zip(outline, outline[1:]):
    l = math.hypot(bx - ax, bz - az)
    k = -dist % .19
    while k < l:
        x, z = ax + (bx - ax) * k / l, az + (bz - az) * k / l
        tube('ink', [(x, .12, z), (x, RH - .10, z)], .0035, 5, caps=False)
        k += .19
    dist += l
top = [(x + (.045 if i > 1 else 0) * min(1, (x - (RX1 - RR)) / RR if x > RX1 - RR else 0), z + (.045 if z > RZ1 - RR else 0) * (1 if z >= RZ1 - .001 else (z - RZ1 + RR) / RR)) for i, (x, z) in enumerate(outline)]
put('walnut', [(x, RH, z) for x, z in top] + [(RX0, RH, RZ0)], [tuple(range(len(top) + 1))])
# What lies on it
def on_desk(x, z, turn=0):
    place(x, F + RH, z, turn)

on_desk(-2.55, -3.20, 8)
for s in (-1, 1):
    pts, uvs = [], []
    for i in range(9):
        t = i / 8
        for zz in (.15, -.15):
            pts.append((s * (.004 + t * .225), .012 + .022 * math.sin(math.pi * min(t * 1.4, 1)) * (1 - t * .5), zz)); uvs.append((t, zz))
    faces = [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1)[::s] for i in range(8)]
    put('page', pts, faces, smooth(pts, faces), uvs)
    box('leather', .235, .008, .325, s * .118, .004, 0, .002)
    for i in range(9):
        box('ink', .15 - .05 * ((i * 7) % 3) / 2, .0006, .0025, s * .115, .034 - .0012 * abs(i - 4), -.115 + i * .028, 0)
on_desk(-2.12, -3.14)
lathe('iron', [(.045, 0), (.046, .012), (.040, .016)], sides=20); lathe('brass', [(.042, .018), (.040, .035), (.026, .052), (.006, .058), (.006, .068), (0, .070)], sides=20)
on_desk(-1.86, -3.34, -14)
box('bakelite', .19, .035, .20, 0, .022, 0, .012)
put('bakelite', [(-.085, .035, .10), (.085, .035, .10), (.075, .115, -.02), (-.075, .115, -.02), (-.085, .035, -.10), (.085, .035, -.10), (.075, .115, -.075), (-.075, .115, -.075)], [(0, 1, 2, 3), (1, 5, 6, 2), (4, 0, 3, 7), (3, 2, 6, 7), (5, 4, 7, 6)])
place(0, .080, .048, 0, -56, 0, inside=place(-1.86, F + RH, -3.34, -14).copy())
lathe('page', [(.056, 0), (.056, .004), (0, .0045)], sides=24); lathe('steel', [(.054, .010), (.052, .013), (.020, .013), (.018, .016), (0, .016)], sides=24)
for i in range(10):
    a = math.radians(40 + i * 28)
    lathe('ink', [(.0075, .0135), (0, .0138)], .038 * math.cos(a), 0, .038 * math.sin(a), 8)
on_desk(-1.86, -3.34, -14)
for s in (-1, 1):
    box('bakelite', .015, .035, .05, s * .05, .125, -.045)
    lathe('bakelite', [(.028, 0), (.030, .018), (.020, .038)], s * .095, .118, -.045, 14)
tube('bakelite', bend([(-.10, .150, -.045), (-.06, .168, -.045), (0, .174, -.045), (.06, .168, -.045), (.10, .150, -.045)], 4), .013, 10)
tube('bakelite', bend([(-.10, .13, -.04), (-.15, .02, -.02), (-.13, .008, .07), (-.10, .012, .09)], 5), .004, 6)
on_desk(-2.36, -3.98)
lathe('stoneware', [(.050, 0), (.062, .02), (.070, .12), (.056, .20), (.042, .235), (.050, .25), (.044, .25), (.036, .235)], sides=22)
for i in range(26):
    a, r, h = rng.uniform(0, 6.3), rng.uniform(.05, .22), rng.uniform(.42, .66)
    tip = (r * math.cos(a), h, r * math.sin(a))
    tube('straw', bend([(0, .18, 0), (tip[0] * .35, h * .62, tip[2] * .35), tip], 3), .0022, 4, caps=False)
    for k in range(5):
        q = Vector(tip) + Vector((rng.gauss(0, .022), rng.gauss(0, .025), rng.gauss(0, .022)))
        s = rng.uniform(.006, .012)
        put('straw', [q + Vector((s, 0, 0)), q + Vector((-s, 0, s)), q + Vector((0, s * 1.4, 0)), q + Vector((-s, 0, -s)), q + Vector((0, -s, 0))], [(0, 2, 1), (1, 2, 3), (3, 2, 0), (0, 1, 4), (1, 3, 4), (3, 0, 4)])
on_desk(-1.92, -4.10, 6)
box('leather', .30, .24, .12, 0, .12, 0, .01); box('brass', .04, .03, .006, 0, .15, .062)
on_desk(-3.05, -3.22, 20)
place(0, 0, 0, 0, -14, inside=place(-3.10, F + RH + .004, -3.25, 24).copy()); picture_at = _place.copy()
place(0, .09, 0, 0, 0, inside=picture_at); picture('photo_b', .20, .14, .016)
on_desk(-3.32, -3.18)
lathe('iron', [(.038, 0), (.042, .10), (.038, .10), (.034, .01), (0, .01)], sides=16)
for i in range(5):
    a = i * 1.3
    tube(('brown', 'goldcloth', 'ink')[i % 3], [(.012 * math.cos(a), .01, .012 * math.sin(a)), (.034 * math.cos(a), .17 + .01 * i, .034 * math.sin(a))], .0035, 6)
on_desk(-1.62, -3.85)
for m, r in (('clearglass', .055),):
    lathe(m, [(r * .7, 0), (r, .006), (r * 1.1, .032), (r * .95, .034), (r * .8, .012), (0, .010)], sides=20)
on_desk(-2.92, -4.02)
lathe('brass', [(.07, 0), (.072, .012), (.02, .03), (.012, .06), (.016, .16), (.010, .30)], sides=18)
lathe('shade_lit', [(.135, .27), (.075, .43)], sides=22)
# Key rack on the left wall
place(LX0 + .005, 1.86, -3.62, 90)
KW, KH, KD = 1.02, .80, .15
box('walnut', KW, KH, .012, 0, 0, .006, 0)
for s in (-1, 1):
    box('walnut', .028, KH + .03, KD, s * KW / 2, 0, KD / 2); box('walnut', KW + .06, .028, KD + .012, 0, s * KH / 2, KD / 2)
for i in range(1, 6):
    box('walnut', .014, KH, KD - .015, -KW / 2 + i * KW / 6, 0, KD / 2, .002)
for j in range(1, 4):
    box('walnut', KW, .014, KD - .01, 0, -KH / 2 + j * KH / 4, KD / 2, .002)
for j in range(4):
    for i in range(6):
        x, y = -KW / 2 + (i + .5) * KW / 6, KH / 2 - j * KH / 4
        box('page', .05, .018, .003, x, y - .012, KD + .008, 0)
        if (i * 5 + j * 3) % 4 != 1:
            lathe_z('brass', .004, .03, x, y - .05, KD - .02, 6)
            tube('brass', [(x, y - .055, KD), (x + .004, y - .095, KD + .003)], .002, 4)
            lathe_z('brass', .021, .004, x + .005, y - .118, KD + .001, 14)
# Red bench
place(LX0 + .42, F, -2.28, 90)
for i in (-1, 1):
    box('leather', .64, .13, .56, i * .33, .43, .03, .035)
    place(i * .33, .50, -.24, 0, -12, inside=place(LX0 + .42, F, -2.28, 90).copy())
    box('leather', .64, .46, .11, 0, .22, 0, .035)
    place(LX0 + .42, F, -2.28, 90)
    for q in (.16, .33, .50):
        box('ink', .62, .002, .003, i * .33, .4955, .32 - q, 0)
for s in (-1, 1):
    for z in (-.20, .26):
        tube('steel', [(s * .58, .37, z), (s * .62, .0, z * 1.1)], .013, 8)
box('steel', 1.24, .025, .03, 0, .36, .26); box('steel', 1.24, .025, .03, 0, .36, -.20)

# ---------------------------------------------------------------- corridor straight back and the hall across
part('Hall')
place()
HX0, HX1, HZ0, HZ1, BACK = -14.02, 9.82, -8.10, -6.0, -13.8
floor('tiles', -CW, CW, BACK, LZ)
floor('tiles', HX0, -CW, HZ0, HZ1)
floor('tiles', CW, HX1, HZ0, HZ1)
ceiling(-CW, CW, BACK, LZ, uv=(2.2, .4))
ceiling(HX0, -CW, HZ0, HZ1, uv=(.7, 1.9)); ceiling(CW, HX1, HZ0, HZ1, uv=(.2, .4))
for s in (-1, 1):
    for z, doors in (((LZ, HZ1), ((-5.15,) if s < 0 else (-5.25,))), ((HZ0, BACK), (-9.9, -12.4))):
        wall_z(*z, s * CW, -s, u=3 + s, holes=[(d - .49, d + .49, 0, F + 2.12) for d in doors])
wall_x(-CW, CW, BACK, 1, u=2)
# The lintel where the corridor starts is lower than its ceiling
wall_x(-CW, CW, LZ - .16, -1, CH, C1, u=1)
between('wall', -CW, CW, CH, CH + .01, LZ - .16, LZ, 0)
DW, DH = 1.16, 2.12                             # the player is a metre wide
L_DOORS = [(-6.55, None), (-9.35, None), (-12.1, '01')]
wall_x(HX0, -CW, HZ1, -1, holes=[(x - DW / 2, x + DW / 2, 0, F + DH) for x, n in L_DOORS], u=1.5)
wall_x(CW, HX1, HZ1, -1, holes=[(7.9 - DW / 2, 7.9 + DW / 2, 0, F + DH)], u=3.2)
wall_x(HX0, -CW, HZ0, 1, u=5.2); wall_x(CW, HX1, HZ0, 1, u=2.2)
wall_z(HZ0, HZ1, HX0, 1, u=2.6); wall_z(HZ0, HZ1, HX1, -1, u=.6)


def shut_door(x, y, z, turn, number=None):
    place(x, y, z, turn)
    casing('brown', DW, DH, 0, 1, .11, .035)
    box('brown', DW, .02, .12, 0, .005, -.04)
    for s in (-1, 1):
        box('brown', .02, DH, .10, s * DW / 2, DH / 2, -.05, 0)
    box('brown', DW, .02, .10, 0, DH, -.05, 0)
    place(x, y, z, turn)
    here = _place.copy()
    place(-DW / 2 + .01, .01, -.045, inside=here)
    panel_door('white', DW - .02, DH - .02, panels=((.08, .40), (.47, .94)))
    box('white', .10, DH * .88, .040, (DW - .02) / 2, DH * .5, 0)
    if number:
        place(0, DH + .28, .012, roll=0, inside=here)
        plate_number(number)


def plate_number(number):
    box('navyenamel', .30, .19, .008, 0, 0, 0, .003)
    for s in (-1, 1):
        box('enamelware', .275, .005, .002, 0, s * .080, .005, 0); box('enamelware', .005, .165, .002, s * .135, 0, .005, 0)
    raised('enamelware', number, 0, 0, .004, .15, .002)


for x, n in L_DOORS[:2]:
    shut_door(x, F, HZ1, 180, '03' if x > -7 else '02')
shut_door(7.9, F, HZ1, 180, '05')
shut_door(-CW, F, -5.15, 90)
shut_door(CW, F, -5.25, -90)
for z in (-9.9, -12.4):
    shut_door(-CW, F, z, 90); shut_door(CW, F, z, -90)
place(-12.1, F, HZ1, 180)
casing('brown', DW, DH, 0, 1, .11, .035)
here = _place.copy()
place(.0, DH + .28, .012, roll=-3, inside=here); plate_number('01')
place()
for s in (-1, 1):
    box('brown', .03, DH, .18, -12.1 + s * (DW / 2 + .012), F + DH / 2, HZ1 + .08)
box('brown', DW + .05, .03, .18, -12.1, F + DH + .012, HZ1 + .08)
# Skirting tiles
for args in ((HX0, -CW, HZ0 + .012), (CW, HX1, HZ0 + .012)):
    between('riser', args[0], args[1], F, F + .10, args[2] - .012, args[2], .002)
for a, b in ((HX0, -12.1 - DW / 2 - .11), (-12.1 + DW / 2 + .11, -9.35 - DW / 2 - .11), (-9.35 + DW / 2 + .11, -6.55 - DW / 2 - .11), (-6.55 + DW / 2 + .11, -CW), (CW, 7.9 - .6), (7.9 + .6, HX1)):
    between('riser', a, b, F, F + .10, HZ1 - .012, HZ1, .002)
# The leak between the doors
quad('damp', (-7.25, 1.05, HZ1 - .006), (-8.65, 1.05, HZ1 - .006), (-8.65, C1, HZ1 - .006), (-7.25, C1, HZ1 - .006))
# Radiator and its pipe
place(-7.25, F, HZ0 + .16)
n = 11
for i in range(n):
    x = (i - (n - 1) / 2) * .062
    for z in (-.055, 0, .055):
        tube('radiator', bend([(x, .13, z * .5), (x, .17, z), (x, .45, z), (x, .72, z), (x, .77, z * .5)], 3), .0165, 8)
    lathe('radiator', [(.026, .10), (.030, .125), (.026, .15)], x, 0, 0, 10); lathe('radiator', [(.026, .75), (.030, .775), (.022, .80), (0, .803)], x, 0, 0, 10)
tube('radiator', [(-.36, .13, 0), (.36, .13, 0)], .022, 10); tube('radiator', [(-.36, .77, 0), (.36, .77, 0)], .022, 10)
for x in (-.31, .31):
    tube('radiator', [(x, 0, 0), (x, .12, 0)], .014, 8)
tube('pipe', bend([(.36, .74, 0), (.48, .74, 0), (.56, .74, -.02), (.60, .80, -.06), (.60, 1.0, -.10), (.60, 1.4, -.12)], 5), .016, 9)
tube('pipe', [(.60, 1.4, -.12), (.60, C1 - F, -.12)], .016, 9)
tube('brass', [(.40, .74, 0), (.45, .74, 0)], .026, 10)
for y in (1.3, 2.0, 2.6):
    box('iron', .05, .03, .03, .60, y, -.13)
place()
tube('pipe', [(HX0 + .02, 2.76, HZ1 - .035), (-CW - .02, 2.76, HZ1 - .035)], .016, 8)
tube('pipe', [(HX0 + .02, 2.80, HZ0 + .035), (-CW - .02, 2.80, HZ0 + .035)], .016, 8)
place(-8.55, 1.95, HZ0 + .012, roll=8)
picture('painting_a', .62, .50, .045, 'walnut')
place(-10.2, 1.84, HZ0 + .012, roll=-4)
picture('painting_b', .42, .34, .038, 'walnut')
# Suitcase left by a door
place(-7.75, F, HZ1 - .17, 188, -5)
box('walnut', .62, .46, .19, 0, .245, 0, .025)
box('iron', .624, .008, .194, 0, .30, 0, .003)
for sx in (-1, 1):
    for sy in (.045, .445):
        for sz in (-1, 1):
            box('steel', .06, .055, .02, sx * .287, sy, sz * .09, .01)
    box('brass', .045, .05, .010, sx * .17, .30, -.099, .003); box('brass', .045, .05, .010, sx * .17, .30, .099, .003)
tube('leather', bend([(-.075, .475, 0), (-.06, .515, 0), (0, .525, 0), (.06, .515, 0), (.075, .475, 0)], 4), .011, 8)
# Strip lights on their loose wires
def strip(x, z, turn, mat='tube_lit'):
    part('Glow')
    place(x, C1, z, turn)
    box('white', .66, .05, .17, 0, -.025, 0, .008)
    for s in (-1, 1):
        tube(mat, [(-.29, -.070, s * .045), (.29, -.070, s * .045)], .016, 10)
        for e in (-1, 1):
            box('white', .025, .05, .04, e * .305, -.062, s * .045)

strip(-9.6, -7.05, 0); strip(0, -6.6, 90)
part('Hall')
place()
for a, b in (((-9.25, C1 - .02, -7.0), (-7.4, 2.77, HZ1 - .04)), ((-9.3, C1 - .02, -7.1), (-8.0, 2.80, HZ0 + .04)), ((-9.95, C1 - .02, -7.0), (-10.9, 2.77, HZ1 - .04)), ((.06, C1 - .02, -6.25), (CW - .02, 2.80, -5.0)), ((-.06, C1 - .02, -6.25), (-CW + .02, 2.80, -4.9)), ((-.05, C1 - .02, -6.9), (-CW + .02, 2.78, -8.3))):
    a, b = Vector(a), Vector(b)
    tube('bakelite', [a.lerp(b, t) - Vector((0, .20 * 4 * t * (1 - t), 0)) for t in np.linspace(0, 1, 10)], .005, 5)
# Muddy steps towards room 01
for i in range(9):
    x, z, a = -6.6 - i * .62, -7.0 + (.11 if i % 2 else -.11) + .03 * math.sin(i * 2), 90 + rng.uniform(-8, 8)
    place(x, F + .0025, z, a)
    fade = 1 - i * .07
    for yy, r0, r1 in ((.075, .048, .075), (-.085, .036, .045)):
        for k in range(5 if yy > 0 else 3):
            q = -.75 + k * (1.5 / (4 if yy > 0 else 2))
            w = r0 * math.sqrt(max(1 - q * q, .1))
            quad('mud', (-w, 0, -(yy + q * r1) + .006), (w, 0, -(yy + q * r1) + .006), (w, 0, -(yy + q * r1) - .006), (-w, 0, -(yy + q * r1) - .006))

# ---------------------------------------------------------------- upstairs hall
part('Upstairs')
place()
floor('tiles', HX0, HX1, HZ0, HZ1, UP + .0, .6)
floor('tiles', AX0, AX1, -6.05, -5.9, UP + .0, .6)
ceiling(HX0, HX1, HZ0, HZ1, C2, uv=(3, 2), step=.8)
UPD = [(-12.1, '06'), (-7.9, '07'), (-3.7, '08'), (7.9, '10')]
wall_x(HX0, HX1, HZ1, -1, UP, C2, holes=[(AX0, AX1, UP, C2)] + [(x - DW / 2, x + DW / 2, UP, UP + DH) for x, n in UPD], u=.7, step=.6)
wall_x(HX0, HX1, HZ0, 1, UP, C2, u=2.7, step=.6)
wall_z(HZ0, HZ1, HX0, 1, UP, C2, u=.6, step=.6); wall_z(HZ0, HZ1, HX1, -1, UP, C2, u=1.6, step=.6)
for x, n in UPD:
    shut_door(x, UP, HZ1, 180, n)
place(1.2, C2, -7.05)
globe(0, -.55, 0, 0, 'globe', .12)

# ---------------------------------------------------------------- room 01
part('Room01')
place()
A, B, ZR = -14.02, -10.05, -5.88
floor('parquet', A, B, ZR, IN + .02, F, .35)
ceiling(A, B, ZR, 0, uv=(4, 4))
rh = [(-12.1 + s * PAIR - WW / 2, -12.1 + s * PAIR + WW / 2, *LOW) for s in (-1, 1)]
wall_x(A, B, IN, -1, holes=rh, mat='wallpaper')
wall_x(A, B, ZR, 1, holes=[(-12.1 - DW / 2, -12.1 + DW / 2, 0, F + DH)], mat='wallpaper')
wall_z(ZR, 0, A, 1, mat='wallpaper'); wall_z(ZR, 0, B, -1, mat='wallpaper')
for q in ((A, B, IN - .014, IN), (A, -12.1 - .6, ZR, ZR + .014), (-12.1 + .6, B, ZR, ZR + .014)):
    between('brown', q[0], q[1], F, F + .11, q[2], q[3], .002)
for x in (A + .007, B - .007):
    box('brown', .014, .11, 5.7, x, F + .055, -3.03, .002)
place(-12.1, F, ZR)
casing('brown', DW, DH, 0, 1, .10, .03)
place(-12.1, 0, IN)
for s in (-1, 1):
    box('cream', WW + .10, .035, .14, s * PAIR, LOW[0] - .01, -.05)
# A narrow bed, slept in
place(-10.62, F, -3.35)
for z, h in ((1.0, .62), (-1.0, .98)):
    for s in (-1, 1):
        tube('brown', [(s * .46, 0, z), (s * .46, h, z)], .027, 10)
    box('brown', .92, h * .45, .03, 0, h * .68, z)
box('brown', .92, .14, 2.0, 0, .30, 0)
box('towel', .90, .20, 1.94, 0, .44, 0, .06)
cloth('blanket', 0, .56, .22, .80, 1.30, .22, 5)
box('towel', .62, .13, .38, 0, .60, -.74, .06)
place(-10.42, F, -4.72)
box('walnut', .46, .56, .40, 0, .30, 0); box('walnut', .50, .025, .44, 0, .59, 0)
for y in (.20, .43):
    box('walnut', .40, .19, .015, 0, y, .205, .005); lathe_z('brass', .012, .02, 0, y, .21, 10)
lathe('brass', [(.07, .60), (.072, .612), (.02, .63), (.012, .66), (.016, .76), (.010, .90)], sides=18)
lathe('shade_lit', [(.13, .87), (.075, 1.03)], sides=22)
place(-13.72, F, -4.3, 90)
box('walnut', 1.10, 1.95, .52, 0, 1.02, 0, .01); box('brown', 1.16, .07, .57, 0, 2.02, .01, .015); box('brown', 1.12, .08, .54, 0, .04, 0)
for s in (-1, 1):
    box('walnut', .50, 1.70, .02, s * .265, 1.05, .265, .008); box('brown', .36, 1.5, .012, s * .265, 1.05, .278, .008); lathe_z('brass', .012, .03, s * .05, 1.05, .28, 10)
place(-12.02, F, -2.32, 172); bentwood()
place()
globe(-12.0, 2.42, -3.3, C1, 'globe', .11)

# ---------------------------------------------------------------- the two front leaves, and the leaf of room 01
for name in ('FrontLeft', 'FrontRight'):
    part(name)
    place()
    if name == 'FrontRight':
        place(-.80, 0, 0)          # its hinge is on the other side
    panel_door('brown', .795, DOOR - .04, .05, panels=((.07, .34), (.42, .655), (.685, .94)), glass={1: 'glass', 2: 'glass'}, frame=.11, metal='steel', handle=.735 if name == 'FrontLeft' else .06)
part('Leaf01')
place(0, .07, 0)
panel_door('white', DW - .02, DH - .02, panels=((.08, .40), (.47, .94)))
box('white', .10, DH * .88, .040, (DW - .02) / 2, DH * .5, 0)

# ---------------------------------------------------------------- what stands in the way, besides the outer walls
solid(X0, X1, -.075, F, Z1, 0)                                   # ground floor
solid(LX0 - .1, LX0, F, 3, LZ, 0); solid(LX1, LX1 + .1, F, 6, -6, 0)
solid(LX0, -CW, F, 3, LZ - .1, LZ); solid(CW, AX0, F, 6, LZ - .1, LZ)
solid(-CW - .1, -CW, F, 3, -6, LZ); solid(CW, CW + .1, F, 3, -6, LZ)
for s in (-1, 1):
    solid(s * CW, s * (CW + .1), F, 3, BACK, HZ0 - .1)
solid(HX0, -CW, F, 3, HZ0 - .1, HZ0); solid(CW, HX1, F, 3, HZ0 - .1, HZ0)
solid(-12.1 + DW / 2, -CW, F, 3, HZ1, HZ1 + .1); solid(HX0, -12.1 - DW / 2, F, 3, HZ1, HZ1 + .1); solid(-12.1 - DW / 2, -12.1 + DW / 2, F + DH, 3, HZ1, HZ1 + .1)
solid(CW, HX1, F, 3, HZ1, HZ1 + .1)
solid(B, B + .1, F, 3, -6, 0)
# upstairs: the floor leaves the stairs open
solid(X0, SV, C1, UP, -6, 0); solid(SV, AX0, C1, UP, SZ, 0); solid(AX0, X1, C1, UP, SZ, 0)
solid(X0, X1, C1, UP, HZ0, HZ1)
solid(AX1, X1, C1, UP, -6, SZ)
solid(HX0, AX0, UP, 6, HZ1, HZ1 + .1); solid(AX1, HX1, UP, 6, HZ1, HZ1 + .1); solid(HX0, HX1, UP, 6, HZ0 - .1, HZ0)
solid(SV - .1, SV, C1, 6, LZ, SZ); solid(SV - .1, LX1, C1, 6, SZ, SZ + .1); solid(AX0 - .1, AX0, F, 6, -6, LZ)
# the turn and the two ramps
solid(SX1, LX1, F, TURN, LZ, SZ)
for x0, y0, x1, y1, z0, z1, way in ((SX0 - GO, F, SX1, TURN, LZ, SZ, 'x'), (AX0, TURN, AX1, UP, LZ, LZ - (N2 - 1) * GO, 'z')):
    if way == 'x':
        l = math.hypot(x1 - x0, y1 - y0); a = math.degrees(math.atan2(y1 - y0, x1 - x0)); t = .2
        SOLIDS.append([(x0 + x1) / 2 + math.sin(math.radians(a)) * t / 2, (y0 + y1) / 2 - math.cos(math.radians(a)) * t / 2, (z0 + z1) / 2, l, t, z1 - z0, 0, a])
    else:
        d = abs(z1 - z0) + GO; l = math.hypot(d, y1 - y0); a = math.degrees(math.atan2(y1 - y0, d)); t = .2
        SOLIDS.append([(x0 + x1) / 2, (y0 + y1) / 2 - math.cos(math.radians(a)) * t / 2, z0 + GO - d / 2 - math.sin(math.radians(a)) * t / 2 + .0, l, t, x1 - x0, 90, a])
solid(AX0, AX1, TURN, UP, -6.02, -5.75)
solid(RX0, RX1, F, F + RH, RZ0, RZ1); solid(LX0, LX0 + .72, F, .95, -2.95, -1.61)
solid(-7.62, -6.88, F, .86, HZ0, HZ0 + .26); solid(-8.05, -7.4, F, .55, HZ1 - .26, HZ1)
solid(-11.1, -10.12, F, .7, -4.4, -2.3); solid(-10.7, -10.12, F, .7, -4.95, -4.45); solid(A, -13.44, F, 2.1, -4.9, -3.7)

shade(clear={'glass', 'clearglass', 'lace', 'damp', 'mud', 'amberglass', 'night', 'litroom'}, rays=32)
write(os.path.join(HERE, 'Motel.glb'))
