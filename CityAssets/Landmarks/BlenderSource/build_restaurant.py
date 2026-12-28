"""The restaurant of the Dancing Lady level, after Ogi's two pictures.
Run: blender -b --factory-startup --python build_restaurant.py -- <repo root>
Its own space: door at x 0, z 0; the street is +z; walls x -6.8..6.8, z -11..0; floor at 0.06."""
import os, sys
ROOT = sys.argv[sys.argv.index('--') + 1]
HERE = os.path.join(ROOT, 'CityAssets', 'Landmarks')
exec(compile(open(os.path.join(HERE, 'BlenderSource', 'landmark_kit.py'), encoding='utf8').read(), 'landmark_kit.py', 'exec'))
FONT = os.path.join(ROOT, 'UI', 'Fonts', 'Newsreader.ttf')
F, HIGH, TOP = .06, 3.45, 4.0
Y0, Y1 = .84, 2.90
OUT, IN = .02, -.18
DOOR = 2.45
BAYS = 1.7333
WEST = [-5.9333, -4.2, -2.4667]
EAST = [2.4667, 4.2, 5.9333]
SIDES = [-.89375, -2.68125, -4.46875, -6.25625]
PART_Z = -7.7

# ---------------------------------------------------------------- outside walls
part('Out')
place()
L = 6.82
front = [(c - BAYS / 2 + L, c + BAYS / 2 + L, Y0, Y1) for c in WEST + EAST] + [(-.88 + L, .88 + L, 0, DOOR + .1)]
sheet('stucco', (-L, 0, OUT), (2 * L, 0, 0), (0, 3.0, 0), front, .4)
sheet('brick', (-L, 3.0, OUT + .015), (2 * L, 0, 0), (0, TOP - 3.0, 0), step=.5)
box('brick', 2 * L, .03, .05, 0, 3.0, OUT - .005)
for s in (-1, 1):
    # along runs so that the wall faces outwards
    start = (s * L, 0, OUT if s > 0 else -11.02)
    along = (0, 0, -s * 11.04)
    holes = [((OUT - z if s > 0 else z + 11.02) - .89375, (OUT - z if s > 0 else z + 11.02) + .89375, Y0, Y1) for z in SIDES]
    sheet('stucco', start, along, (0, 3.0, 0), holes, .5, uv0=(3 * s, 0))
    sheet('brick', (start[0] + s * .015, 3.0, start[2]), along, (0, TOP - 3.0, 0), step=.6)
sheet('stucco', (L, 0, -11.02), (-2 * L, 0, 0), (0, 3.0, 0), step=.6, uv0=(2, 0))
sheet('brick', (L, 3.0, -11.035), (-2 * L, 0, 0), (0, TOP - 3.0, 0), step=.6)
# The plinth that the damp climbs
for x0, x1 in ((-L, -.95), (.95, L)):
    sheet('stucco', (x0, 0, OUT + .035), (x1 - x0, 0, 0), (0, .20, 0), step=.4, uv0=(x0 + L, 0))
    sheet('stucco', (x0, .20, OUT + .035), (x1 - x0, 0, 0), (0, 0, -.036), step=.4, uv0=(x0 + L, .2))
# Low tin roof with its gutter and downpipe
N = 92
wave = [(-L - .12 + (2 * L + .24) * i / N, .022 * math.cos(i * math.pi / 1.5)) for i in range(N + 1)]
pts = [(x, TOP + .06 + b, .20) for x, b in wave] + [(x, TOP + .42 + b, -11.2) for x, b in wave]
faces = [(i, i + 1, N + 2 + i, N + 1 + i) for i in range(N)]
put('tin', pts, faces, smooth(pts, faces), [(p[0], p[2]) for p in pts])
box('iron', 2 * L + .2, .10, .03, 0, TOP + .0, .10)
for s in (-1, 1):
    put('brick', [(s * L, TOP, OUT), (s * L, TOP, -11), (s * L, TOP + .40, -11), (s * L, TOP + .04, OUT)], [(0, 1, 2, 3)[::s]])
half = [(.075 * math.cos(a), .075 * math.sin(a)) for a in np.linspace(math.pi, 2 * math.pi, 9)]
for r, flip in ((1, 1), (.93, -1)):
    pts = [(x, TOP + .04 + q * r, .19 + p * r) for x in (-L - .15, L + .15) for p, q in half]
    faces = [(i, 9 + i, 10 + i, i + 1)[::-flip] for i in range(8)]
    put('tin', pts, faces, smooth(pts, faces))
tube('tin', [(-L - .15, TOP + .04, .265), (L + .15, TOP + .04, .265)], .009, 6)
for i in range(12):
    x = -6.4 + i * 1.165
    tube('iron', bend([(x, TOP + .06, .10), (x, TOP - .035, .14), (x, TOP - .035, .24), (x, TOP + .05, .27)], 3), .006, 5)
tube('tin', bend([(L + .02, TOP - .02, .19), (L + .02, TOP - .16, .19), (L - .09, TOP - .42, .12), (L - .10, TOP - .62, .095), (L - .10, TOP - .8, .095)], 5), .048, 12)
tube('tin', [(L - .10, TOP - .8, .095), (L - .10, .42, .095)], .048, 12)
tube('tin', bend([(L - .10, .42, .095), (L - .10, .28, .10), (L - .10, .19, .19), (L - .10, .16, .27)], 4), .048, 12)
for y in (.6, 1.5, 2.4, 3.1):
    tube('iron', [(L - .10, y - .02, .095), (L - .10, y + .02, .095)], .056, 12)
# The sign with its two lamps
place(0.15, 3.44, OUT + .03)
sign_board('signred', 3.95, .80)
raised('letters', 'RESTAURANT', 0, .115, .05, 2.80, .03)
raised('letters', 'DOMAĆA KUHINJA', 0, -.215, .05, 1.82, .02)
for x, on in ((-1.12, 0), (1.12, 1)):
    place(.15 + x, 3.86, OUT + .02)
    tube('rust', bend([(0, 0, .02), (0, .30, .03), (0, .56, .10), (0, .62, .26), (0, .52, .37), (0, .44, .39)], 5), .016, 8)
    lathe('rust', [(.185, .235), (.175, .255), (.13, .315), (.07, .355), (.045, .40), (.04, .46), (.0, .47)], 0, 0, .39, 24)
    lathe('enamel_lit' if on else 'enamel', [(.045, .39), (.07, .345), (.128, .305), (.172, .250), (.182, .235)][::-1][::-1], 0, 0, .39, 24)
    lathe('bulb_lit' if on else 'globe', [(0.001, .215), (.03, .225), (.043, .255), (.036, .29), (.02, .33)], 0, 0, .39, 14)
# Opening hours by the door, where the picture has a notice
place(-1.24, 1.93, OUT + .012, roll=-1.5)
quad('paper', (-.17, -.26, 0), (.17, -.255, .004), (.17, .25, 0), (-.17, .255, .003))
words('ink', 'RADNO VREME', .04, 0, .18, .0045, .0004, FONT, .0006, fit=.27)
for i, line in enumerate(('PON – PET   07 – 22', 'SUBOTA   08 – 24', 'NEDELJOM', 'ZATVORENO')):
    words('ink', line, .03, 0, .09 - i * .065, .0045, .0004, FONT, 0, fit=(.26, .23, .16, .19)[i])
# Rubbish bin
place(6.02, .02, .50, turn=20)
SIZE['binpaint'] = (1, 1)
lathe('binpaint', [(.0, .03), (.255, .03), (.27, .06), (.29, .80), (.305, .81), (.305, .84), (.285, .845)], sides=28)
for k in range(28):
    a = 2 * math.pi * k / 28
    tube('binpaint', [(.272 * math.cos(a), .09, .272 * math.sin(a)), (.290 * math.cos(a), .77, .290 * math.sin(a))], .008, 5)
lathe('iron', [(.262, .0), (.285, .01), (.285, .07), (.275, .075)], sides=28)
for a in (0, 2.1, 4.2):
    box('iron', .03, .13, .012, .27 * math.cos(a), .90, .27 * math.sin(a))
lathe('rust', [(.315, .945), (.32, .96), (.27, 1.00), (.16, 1.045), (.04, 1.065), (.035, 1.09), (.0, 1.10)], sides=28)
lathe('rust', [(.0, .95), (.315, .945)][::-1], sides=28)

# ---------------------------------------------------------------- windows, frames, lace: seen from both sides
part('Mid')
MZ = -.055
for n, c in enumerate(WEST + EAST):
    place(c, 0, 0)
    window(BAYS, Y0, Y1, MZ, deep=.12)
for a, b in ((-6.80, -1.60), (1.60, 6.80)):
    place((a + b) / 2)
    box('cream', b - a + .10, .055, .16, 0, Y0 - .02, .045)
    box('cream', b - a + .04, .035, .22, 0, Y0 - .01, -.17)
    box('cream', b - a, .07, .03, 0, Y1 + .03, .03)
for s in (-1, 1):
    for i, z in enumerate(SIDES):
        place(s * 6.80, 0, z, turn=90 * s)
        window(1.7875, Y0, Y1, MZ, deep=.12, cols=2, rows=2)
        box('cream', 1.80, .055, .14, 0, Y0 - .02, .045)
        box('cream', 1.80, .035, .20, 0, Y0 - .01, -.17)
# Lace. Front: down to the middle of the glass. Sides: a short torn pelmet.
for n, (c, on) in enumerate(zip(WEST + EAST, (0, 1, 1, 1, 1, 0))):
    if on:
        for h in (-1, 1):
            if (n, h) == (2, -1):
                continue
            place(c + h * .40, Y1 - .10, -.155)
            curtain('lace', .80, 1.02 if n < 3 else (.80 if n == 3 else 1.05), 7, .018, n * 2 + h, .03)
        place(c)
        tube('iron', [(-.80, Y1 - .09, -.155), (.80, Y1 - .09, -.155)], .006, 6)
for s in (-1, 1):
    for i, z in enumerate(SIDES):
        for h in (-1, 1):
            place(s * 6.63, Y1 + .06, z + h * .43, turn=90 * s)
            curtain('lace', .86, .74 + .1 * ((i * 7 + h) % 3), 8, .022, 20 + i * 2 + h + s * 9, .20)
        place(s * 6.63, 0, z, turn=90)
        tube('iron', [(-.86, Y1 + .07, 0), (.86, Y1 + .07, 0)], .007, 6)
# Someone put a stone through the first window
place(WEST[0] - .10, 1.98, MZ + .004)
rng = random.Random(4)
ends = []
for k in range(17):
    a, r, path = k / 17 * 2 * math.pi + rng.uniform(-.12, .12), .05, []
    far = rng.uniform(.45, .95)
    while r < far:
        x, y = r * math.cos(a), r * math.sin(a)
        if abs(x + -.0) > .66 or abs(y - 0) > .82 or x > .82:
            break
        path.append((x, y))
        r += rng.uniform(.07, .14)
        a += rng.uniform(-.09, .09)
    ends.append(path)
lines = ends + [[ends[k][j], ends[(k + 1) % 17][j]] for k in range(17) for j in range(4) if j < len(ends[k]) and j < len(ends[(k + 1) % 17]) and rng.random() < (.95, .7, .4, .25)[j]]
for path in lines:
    for (ax, ay), (bx, by) in zip(path, path[1:]):
        l = math.hypot(bx - ax, by - ay) or 1
        nx, ny = -(by - ay) / l * .0016, (bx - ax) / l * .0016
        quad('crack', (ax - nx, ay - ny, 0), (bx - nx, by - ny, 0), (bx + nx, by + ny, 0), (ax + nx, ay + ny, 0))
# Front door frame and the threshold
place()
for s in (-1, 1):
    box('brown', .09, DOOR + .10, .24, s * .845, (DOOR + .10) / 2, -.08, .006)
box('brown', 1.78, .10, .24, 0, DOOR + .05, -.08, .006)
box('stone', 1.80, .07, .42, 0, .03, -.02, .01)

# ---------------------------------------------------------------- dining room
part('Dining')
place()
W = 6.62
sheet('tiles', (-W, F, IN + .02), (2 * W, 0, 0), (0, 0, PART_Z - IN), step=.3)
sheet('ceiling', (-W, HIGH, PART_Z), (2 * W, 0, 0), (0, 0, -PART_Z), step=.5)
inner = [(W - c - BAYS / 2, W - c + BAYS / 2, Y0 - F, Y1 - F) for c in WEST + EAST] + [(W - .88, W + .88, 0, DOOR + .1 - F)]
sheet('wall', (W, F, IN), (-2 * W, 0, 0), (0, HIGH - F, 0), inner, .3, HIGH - F, (3, 0))
DW, DH = .84, 2.26
sheet('wall', (-W, F, PART_Z + .08), (2 * W, 0, 0), (0, HIGH - F, 0), [(W - DW, W + DW, 0, DH)], .28, HIGH - F, (1.2, 0))
for s in (-1, 1):
    o = (s * W, F, PART_Z if s > 0 else 0)
    along = (0, 0, -s * PART_Z)
    z_at = lambda z: (z - PART_Z) if s > 0 else -z
    holes = [(z_at(z) - .89375, z_at(z) + .89375, Y0 - F, Y1 - F) for z in SIDES]
    sheet('wall', o, along, (0, HIGH - F, 0), holes, .3, HIGH - F, (5 if s < 0 else 0, 0))
    # posts between the side windows
    for z in [-.0 - .01] + [(a + b) / 2 for a, b in zip(SIDES, SIDES[1:])] + [SIDES[-1] - .894]:
        place(s * 6.60, 0, z)
        box('cream', .05, Y1 - Y0 + .16, .13, 0, (Y0 + Y1) / 2, 0)
    place(s * 6.60, 0, (SIDES[0] + SIDES[-1]) / 2)
    box('cream', .05, .10, 7.2, 0, Y1 + .06, 0)
    place()
# Damp corner behind the sideboard
quad('damp', (4.1, 1.10, PART_Z + .086), (6.6, 1.10, PART_Z + .086), (6.6, 3.40, PART_Z + .086), (4.1, 3.40, PART_Z + .086))
# Double doors to the kitchen, both thrown open into the room
place(0, F, PART_Z)
casing('brown', 2 * DW, DH, .08, 1, .11, .035)
for s in (-1, 1):
    place(s * (DW - .01), F, PART_Z + .10, turn=(-104 if s < 0 else -76))
    panel_door('white', .80, DH - .02, panels=((.09, .36), (.43, .93)), metal='steel')
# The photographs, the clock, the lamps
place(-3.55, 2.16, PART_Z + .085)
picture('photo_a', .98, .66)
place(-2.05, 2.06, PART_Z + .085, roll=-6)
picture('photo_b', .62, .44)
place(3.55, 2.42, PART_Z + .085)
tube('brown', [(0, 0, 0), (0, 0, .06)], .235, 36)
tube('dial', [(0, 0, .05), (0, 0, .064)], .195, 36)
ringp = [(.215 * math.cos(a), .215 * math.sin(a), .062) for a in np.linspace(0, 2 * math.pi, 37)]
tube('brown', ringp, .020, 8, caps=False)
for h in range(12):
    a = math.radians(90 - 30 * (h or 12))
    words('ink', str(h or 12), .055, .155 * math.cos(a), .155 * math.sin(a), .0645, .001, FONT, .0006)
for ang, l, t in ((90 - 305, .10, .010), (90 - 60, .145, .006)):
    a = math.radians(ang)
    nx, ny = -math.sin(a) * t, math.cos(a) * t
    ex, ey = l * math.cos(a), l * math.sin(a)
    put('ink', [(-nx - ex * .15, -ny - ey * .15, .068), (nx * .4 + ex, ny * .4 + ey, .068), (nx - ex * .15, ny - ey * .15, .068), (-nx * .4 + ex, -ny * .4 + ey, .068)], [(0, 3, 1, 2)])
place()
globe(2.75, 2.66, -2.9, HIGH, 'globe_lit', .135)
globe(-3.0, 2.66, -4.9, HIGH, 'globe', .125)

def plate(mat, r, h, x, y, z):
    lathe(mat, [(r * .55, 0), (r * .62, .004), (r, h), (r * .985, h + .004), (r * .6, .010), (0, .009)], x, y, z, 28)

def ashtray(x, y, z):
    lathe('clearglass', [(.045, 0), (.060, .006), (.066, .034), (.058, .036), (.048, .014), (0, .012)], x, y, z, 24)

def bottle(x, y, z):
    lathe('clearglass', [(.036, 0), (.038, .008), (.038, .165), (.030, .205), (.014, .245), (.0135, .30), (.0165, .302), (.0165, .315), (.012, .316)], x, y, z, 24)

def tumbler(x, y, z):
    lathe('clearglass', [(.026, 0), (.033, .11), (.031, .11), (.025, .012), (0, .010)], x, y, z, 20)

def shakers(x, z, y=.735):
    for s, m in ((-.03, 'enamelware'), (.03, 'iron')):
        lathe('clearglass', [(.018, 0), (.020, .05), (.016, .062)], x + s, y, z, 14)
        lathe('steel', [(.017, .060), (.017, .074), (.008, .080), (0, .081)], x + s, y, z, 14)

# Four laid tables with their chairs, as in the picture
def seat(x, z, turn, base):
    place(x, 0, z, turn, inside=base)
    bentwood()

for n, (tx, tz, t, chairs) in enumerate((
        (-2.95, -3.15, 4, ((-.25, .82, 184), (-.30, -.80, 8), (-.98, .05, 95))),
        (-4.60, -5.80, -3, ((.35, .84, 172), (-.25, -.82, 5), (1.02, .05, -86))),
        (4.75, -5.35, 4, ((-1.0, .08, 84), (.25, .84, 176), (-.05, -.82, 0))),
        (3.75, -3.35, -4, ((.30, .86, 196), (.2, -.82, 10), (-.35, -.80, -14))))):
    base = place(tx, F, tz, t).copy()
    table(1.30, .92, .735, n)
    if n == 0:
        bottle(-.06, .735, -.06); ashtray(.10, .735, .10); lathe('enamelware', [(.05, 0), (.065, .003), (.135, .072), (.141, .073), (.140, .079), (.130, .076), (.06, .012), (0, .010)], .36, .735, -.02, 30)
        shakers(-.42, -.18)
    if n == 1:
        shakers(.35, .10); ashtray(.16, .735, -.15)
    if n == 2:
        shakers(.1, .12); plate('enamelware', .12, .016, -.3, .735, -.1)
    if n == 3:
        ashtray(.02, .735, -.02); shakers(.36, .14)
    for cx, cz, ct in chairs:
        seat(cx, cz, ct, base)
# The chair that went over
place(0, 0, 0, 0, 90, 0, inside=place(-1.55, F + .205, -3.75, 60).copy())
bentwood()

# Sideboard with the radio
place(3.50, F, PART_Z + .36)
box('walnut', 2.02, .035, .54, 0, .955, .02, .008)
box('walnut', 1.94, .82, .46, 0, .51, 0)
box('brown', 1.96, .10, .48, 0, .05, 0)
for i in range(11):
    box('walnut', .158, .74, .016, -.86 + i * .172, .53, .235, .006)
box('walnut', 1.94, .06, .022, 0, .905, .235)
for x, w, ph in ((-.52, .34, 1), (.45, .95, 2)):
    place(3.50 + x, F + .975, PART_Z + .66)
    if w < .5:
        curtain('towel', w, .30, 3, .008, 3, .02, 1.6, 1)
        quad('towel', (-w / 2, .001, 0), (w / 2, .001, 0), (w / 2, .001, -.30), (-w / 2, .001, -.30))
    else:
        curtain('lace', w, .10, 6, .004, 5, 0, 1.6, 1)
        quad('lace', (-w / 2, .001, 0), (w / 2, .001, 0), (w / 2, .001, -.44), (-w / 2, .001, -.44), ((0, .3), (1.1, .3), (1.1, .6), (0, .6)))
place(3.78, F + .975, PART_Z + .34, turn=-3)
RW, RH = .80, .43
box('walnut', RW, RH, .28, 0, RH / 2 + .012, 0, .035)
box('goldcloth', RW - .13, .20, .012, 0, .305, .138)
box('dial', RW - .13, .075, .012, 0, .155, .138)
words('ink', '1500   1200   900   700   600   KHz', .03, 0, .165, .1445, .0004, FONT, 0, fit=.52)
words('ink', 'BEOGRAD  ZAGREB  SARAJEVO  SKOPLJE', .02, 0, .140, .1445, .0004, FONT, 0, fit=.54)
for x in (-.33, -.0, .33):
    tube('brown', [(x, .075, .13), (x, .075, .175)], .026 if x else .018, 18)
    tube('steel', [(x, .075, .17), (x, .075, .177)], .018 if x else .012, 18)
place(3.50, F + .975, PART_Z + .36)
for x, z in ((-.78, .05), (-.69, .10), (-.71, -.02), (-.83, -.05)):
    tumbler(x, 0, z)

# ---------------------------------------------------------------- kitchen
part('Kitchen')
place()
KZ0, KZ1 = PART_Z - .08, -10.86
KH = 2.95
sheet('kitchenfloor', (-W, F + .002, PART_Z + .10), (2 * W, 0, 0), (0, 0, KZ1 - PART_Z - .10), step=.35)
sheet('ceiling', (-W, KH, KZ1), (2 * W, 0, 0), (0, 0, KZ0 - KZ1), step=.5, uv0=(2, 1))
sheet('kitchen', (-W, F, KZ1), (2 * W, 0, 0), (0, KH - F, 0), step=.3)
sheet('kitchen', (W, F, KZ0), (-2 * W, 0, 0), (0, KH - F, 0), [(W - DW, W + DW, 0, DH)], .4)
sheet('kitchen', (-W, F, KZ0), (0, 0, KZ1 - KZ0), (0, KH - F, 0), step=.4)
sheet('kitchen', (W, F, KZ1), (0, 0, KZ0 - KZ1), (0, KH - F, 0), step=.4)
for s in (-1, 1):
    place(s * DW, F, PART_Z)
    box('brown', .03, DH, .20, s * .012, DH / 2, 0)
place(0, F + DH, PART_Z)
box('brown', 2 * DW + .04, .03, .20, 0, .012, 0)

def cupboard(w, d=.60, h=.88, sink=None):
    """A kitchen cabinet of pressed steel, back edge on z = 0. sink = its bowl (x0, x1, z0, z1)."""
    here = _place.copy()
    box('black', w - .06, .10, d - .10, 0, .05, d / 2 - .03)
    for s in (-1, 1):
        round_box('range', .020, h - .13, d - .03, s * (w / 2 - .010), .10 + (h - .13) / 2, (d - .03) / 2, .006, 2)
    box('black', w - .04, .02, d - .05, 0, .11, d / 2 - .02); box('black', w - .04, h - .13, .01, 0, .10 + (h - .13) / 2, d - .075)
    k = max(1, round(w / .5))
    for i in range(k):
        x, dw = -w / 2 + w * (i + .5) / k, w / k - .012
        side = 1 if i % 2 == 0 else -1  # doors open away from each other
        place(x, .115, d - .035, inside=here)
        pressed('range', dw, h - .165, .022, dents=((.08 * side, .16, .05, .004), (-.10, .45, .07, .003)))
        lever(side * (dw / 2 - .035), h - .30, .022)
        for y in (.09, h - .26):
            tube('oldsteel', [(-side * (dw / 2 + .002), y, .012), (-side * (dw / 2 + .002), y + .06, .012)], .0055, 8)
    place(inside=here)
    x0, x1, z0, z1 = sink or (0, 0, 0, 0)
    top = h + .012
    sheet('oldsteel', (-w / 2 - .01, top, d + .012), (w + .02, 0, 0), (0, 0, -d - .012), [(x0 + w / 2 + .01, x1 + w / 2 + .01, d + .012 - z1, d + .012 - z0)] if sink else (), .12)
    tube('oldsteel', [(-w / 2 - .01, top - .014, d + .012), (w / 2 + .01, top - .014, d + .012)], .014, 12)
    for s in (-1, 1):
        tube('oldsteel', [(s * (w / 2 + .010), top - .012, 0), (s * (w / 2 + .010), top - .012, d + .010)], .012, 10)
    box('oldsteel', w + .02, .07, .012, 0, top + .035, .008, .005)
    if sink:
        deep = top - .17
        for a, b, c, e in (((x0, z0), (x1, z0), 0, 1), ((x1, z1), (x0, z1), 0, -1), ((x0, z1), (x0, z0), 1, 0), ((x1, z0), (x1, z1), -1, 0)):
            i = .018  # the bowl narrows towards its floor
            put('oldsteel', [(a[0] + i, deep, a[1] + (i if a[1] == z0 else -i)) if a[0] == x0 else (a[0] - i, deep, a[1] + (i if a[1] == z0 else -i)),
                             (b[0] + i, deep, b[1] + (i if b[1] == z0 else -i)) if b[0] == x0 else (b[0] - i, deep, b[1] + (i if b[1] == z0 else -i)),
                             (b[0], top, b[1]), (a[0], top, a[1])], [(0, 1, 2, 3)])
        sheet('oldsteel', (x0, deep, z1), (x1 - x0, 0, 0), (0, 0, z0 - z1), step=.1)
        tube('oldsteel', [(x0, top, z0), (x1, top, z0), (x1, top, z1), (x0, top, z1), (x0, top, z0)], .006, 8)
        lathe('castiron', [(.034, deep + .001), (.030, deep + .005), (.012, deep + .002), (0, deep + .002)], (x0 + x1) / 2, 0, (z0 + z1) / 2, 16)


def lever(x, y, z, long=.10, mat='oldsteel'):
    """A bowed pull handle standing up on a door, on two feet."""
    tube(mat, bend([(x, y, z - .002), (x, y + .004, z + .022), (x, y + long / 2, z + .030), (x, y + long - .004, z + .022), (x, y + long, z - .002)], 4), [.006] * 4 + [.0075] * 9 + [.006] * 4, 8)
    for e in (0, long):
        lathe_z(mat, .011, .004, x, y + e, z - .002, 12)


def pot(x, y, z, r, h, lid=True, tilt=0):
    """A dented steel pot with a rolled rim, riveted ears and a domed lid."""
    lathe('oldsteel', [(0, 0), (r * .93, 0), (r * .98, .006), (r, .018), (r, h - .010), (r + .004, h - .004), (r + .007, h), (r + .004, h + .005), (r - .002, h + .003), (r - .004, h - .01), (r - .005, .012), (0, .010)], x, y, z, 32)
    if lid:
        lathe('oldsteel', [(r + .009, h + .002), (r + .010, h + .007), (r * .95, h + .012), (r * .72, h + .026), (r * .35, h + .036), (0, h + .038)], x, y, z, 32)
        lathe('bakelite', [(.008, h + .036), (.008, h + .048), (.018, h + .054), (.021, h + .062), (.016, h + .070), (0, h + .072)], x, y, z, 16)
    for s in (-1, 1):
        at = y + h * .74
        tube('oldsteel', bend([(x + s * (r - .002), at, z - .038), (x + s * (r + .022), at + .004, z - .034), (x + s * (r + .040), at + .010, z), (x + s * (r + .022), at + .004, z + .034), (x + s * (r - .002), at, z + .038)], 4), .0055, 8)
        for e in (-.038, .038):
            round_box('oldsteel', .006, .026, .024, x + s * (r + .001) - s * .038 ** 2 / (2 * r), at, z + e, .003, 1)


# The stove: an enamelled electric one, four cast plates over an oven that no longer shuts
SW, SF = .94, .60  # width, and how far its front stands from the wall
stove = place(.95, F, KZ1).copy()
for sx in (-1, 1):
    for z in (.07, .52):
        lathe('castiron', [(.022, 0), (.026, .008), (.020, .020), (.017, .085), (.028, .100), (.028, .115)], sx * .41, 0, z, 16)
    round_box('range', .022, .73, SF, sx * (SW / 2 - .011), .475, SF / 2, .007, 2)
    for y in (.17, .47, .79):  # the side panels are screwed on
        for z in (.05, SF - .05):
            tube('oldsteel', [(sx * (SW / 2 - .001), y, z), (sx * (SW / 2 + .003), y, z)], [.006, .004], 8)
box('castiron', SW - .04, .03, SF - .06, 0, .125, SF / 2 - .02)
box('range', SW - .04, .72, .012, 0, .48, .012)
round_box('range', SW - .044, .016, .05, 0, .294, SF - .028, .005, 1)  # rails round the openings
round_box('range', SW - .044, .016, .05, 0, .708, SF - .028, .005, 1)
for sx in (-1, 1):
    round_box('range', .040, .40, .045, sx * (SW / 2 - .042), .50, SF - .030, .005, 1)
# The oven inside, with runners, a rack and a burnt tray
ox, o0, o1, back = .385, .304, .698, .06
sheet('castiron', (-ox, o0, back), (2 * ox, 0, 0), (0, o1 - o0, 0), step=.1)
sheet('castiron', (-ox, o0, SF - .02), (0, 0, back - SF + .02), (0, o1 - o0, 0), step=.1)
sheet('castiron', (ox, o0, back), (0, 0, SF - .02 - back), (0, o1 - o0, 0), step=.1)
sheet('castiron', (-ox, o0, SF - .02), (2 * ox, 0, 0), (0, 0, back - SF + .02), step=.1)
sheet('castiron', (-ox, o1, back), (2 * ox, 0, 0), (0, 0, SF - .02 - back), step=.1)
for y in (.40, .50, .60):
    for sx in (-1, 1):
        box('oldsteel', .012, .006, .48, sx * (ox - .006), y, .31, .002)
for i in range(15):
    tube('oldsteel', [(-.35 + i * .05, .510, .09), (-.35 + i * .05, .510, .555)], .0028, 6)
for z in (.09, .32, .555):
    tube('oldsteel', [(-.375, .506, z), (.375, .506, z)], .0042, 6)
box('castiron', .62, .006, .40, 0, .409, .32, .002)
for a, b in (((-.31, .12), (.31, .12)), ((.31, .12), (.31, .52)), ((.31, .52), (-.31, .52)), ((-.31, .52), (-.31, .12))):
    tube('castiron', [(a[0], .425, a[1]), (b[0], .425, b[1])], .008, 6)
# Its door, hanging open a hand's width on worn hinges
door = place(0, .306, SF + .002, tilt=13, inside=stove).copy()
dw, dh = SW - .012, .392
gx, g0, g1 = .27, .085, .285
pressed('range', dw, dh, .034, .036, .006, .008, dents=((.33, .10, .05, .005),), hole=(-gx, gx, g0, g1))
for a, b, c, e in ((-gx - .016, gx + .016, g1 - .004, g1 + .016), (-gx - .016, gx + .016, g0 - .016, g0 + .004), (-gx - .016, -gx + .004, g0, g1), (gx - .004, gx + .016, g0, g1)):
    round_box('oldsteel', b - a, e - c, .030, (a + b) / 2, (c + e) / 2, .018, .005, 2)
box('glass', 2 * gx, g1 - g0, .004, 0, (g0 + g1) / 2, .012, 0)
for sx in (-1, 1):
    for y in (g0 - .006, g1 + .006):
        screw(sx * (gx + .006), y, .033, .004)
    lathe_z('oldsteel', .017, .006, sx * .33, dh - .042, .026, 16)
    tube('oldsteel', bend([(sx * .33, dh - .042, .028), (sx * .33, dh - .042, .058), (sx * .33, dh - .038, .074)], 3), [.009] * 5 + [.012, .012], 10)
    tube('castiron', [(sx * .40, .02, -.004), (sx * .40, .02, .020)], .014, 10)
tube('oldsteel', [(-.36, dh - .038, .076), (.36, dh - .038, .076)], .0115, 14)
for sx in (-1, 1):
    tube('bakelite', [(sx * .345, dh - .038, .076), (sx * .372, dh - .038, .076)], [.0145, .0135], 14)
place(-.17, dh - .024, .090, tilt=-13, inside=door)
curtain('towel', .19, .27, 2, .008, 5, .10)
place(-.17, dh - .024, .062, tilt=-13, inside=door)
curtain('towel', .19, .07, 2, .003, 6, .05)
place(-.17, dh - .038, .076, inside=door)
tube('towel', [(-.10, 0, 0), (.10, 0, 0)], .0155, 12)
# The drawer below for trays, dropped on one side and not quite home
place(.004, .140, SF - .004, turn=-1.6, roll=-.9, inside=stove)
pressed('range', SW - .014, .146, .030, .026, -.005, .008, dents=((-.22, .07, .06, .005),))
tube('oldsteel', bend([(-.13, .080, .032), (-.125, .080, .056), (0, .080, .064), (.125, .080, .056), (.13, .080, .032)], 5), .0075, 10)
for sx in (-1, 1):
    lathe_z('oldsteel', .013, .005, sx * .13, .080, .032, 12)
    box('black', .02, .10, .3, sx * .43, .07, -.16)
# The control panel leans back; bakelite knobs with grips, and one that has fallen off its spindle
panel = place(0, .720, SF - .010, tilt=-9, inside=stove).copy()
pressed('range', SW - .010, .122, .034, .014, .003, .006, dents=((.02, .03, .05, .002),))
for i in range(6):
    x = -.37 + i * .148
    lathe_z('oldsteel', .031, .003, x, .060, .031, 28)
    for k in range(9):  # the marks round the knob
        q = math.radians(-120 + k * 30)
        place(x + .041 * math.sin(q), .060 + .041 * math.cos(q), .0316, roll=-math.degrees(q), inside=panel)
        box('ink', .0022, .009 if k % 2 == 0 else .005, .0008, 0, 0, 0, 0)
    if i == 4:
        place(inside=panel)
        lathe_z('oldsteel', .005, .022, x, .060, .032, 10)
        lathe_z('castiron', .014, .003, x, .060, .034, 14)
        continue
    place(x, .060, .034, tilt=90, inside=panel)
    lathe('bakelite', [(.027, 0), (.028, .003), (.026, .008), (.021, .011), (.0195, .030), (.017, .033), (0, .034)], sides=28)
    place(x, .060, .034, roll=(0, -90, 35, 0, 0, -150)[i], inside=panel)
    round_box('bakelite', .011, .050, .030, 0, 0, .023, .004, 2)
    box('enamelware', .002, .016, .0010, 0, .015, .0384, 0)
    place(inside=panel)
lathe_z('oldsteel', .0085, .004, .43, .060, .031, 14)
lathe_z('signred', .006, .009, .43, .060, .031, 12)
# The hob: an enamel tray with a rolled lip, four ringed plates sunk in it, a splashback with vents and a rail
place(inside=stove)
round_box('range', SW + .012, .030, SF + .030, 0, .866, SF / 2 + .012, .012, 4)
for a, b in (((-.452, .03), (-.452, .600)), ((-.452, .600), (.452, .600)), ((.452, .600), (.452, .03))):
    tube('range', [(a[0], .881, a[1]), (b[0], .881, b[1])], .007, 10)
for sx, z, r in ((-1, .185, .098), (1, .185, .080), (-1, .445, .080), (1, .445, .098)):
    x = sx * .215
    lathe('oldsteel', [(r + .020, .8805), (r + .018, .886), (r + .008, .888), (r + .004, .883)], x, 0, z, 36)
    rings = [(r + .003, .880), (r + .002, .893), (r - .003, .896)]
    for k in range(4):
        q = r - .012 - k * (r - .035) / 4
        rings += [(q, .896), (q - .002, .8935), (q - .005, .8935), (q - .007, .896)]
    lathe('castiron', rings + [(.022, .896), (.019, .892), (0, .892)], x, 0, z, 36)
place(0, .880, .006, inside=stove)
pressed('range', SW, .17, .022, .024, .004, .007, dents=((-.25, .10, .06, .004),))
for i in range(9):
    round_box('black', .044, .007, .004, -.24 + i * .06, .128, .0195, .002, 1)
place(inside=stove)
for sx in (-1, 0, 1):
    tube('oldsteel', bend([(sx * .43, .862, SF + .024), (sx * .43, .866, SF + .046), (sx * .43, .884, SF + .056)], 3), .006, 8)
tube('oldsteel', [(-.462, .888, SF + .056), (.462, .888, SF + .056)], .0075, 12)
for sx in (-1, 1):
    tube('oldsteel', [(sx * .455, .888, SF + .056), (sx * .468, .888, SF + .056)], .0105, 12)
pot(-.215, .896, .185, .135, .19); pot(.215, .896, .445, .125, .105, False)
lathe('castiron', [(.0, 0), (.090, 0), (.098, .006), (.116, .038), (.119, .042), (.114, .040), (.094, .009), (0, .006)], -.215, .896, .445, 32)  # frying pan
tube('castiron', bend([(-.31, .930, .49), (-.36, .945, .515), (-.43, .955, .550), (-.50, .952, .585)], 4), [.012, .010] + [.0085] * 9 + [.011, .009], 8)
tube('oldsteel', bend([(.17, .915, .40), (.26, 1.00, .50), (.33, 1.075, .575), (.345, 1.080, .590)], 4), .0045, 8)  # a ladle left in the pot
# The cable, stapled to the tiles, and its socket
tube('black', bend([(-.40, .30, .012), (-.50, .22, .014), (-.56, .40, .012), (-.565, .90, .012), (-.565, 1.18, .012)], 6), .0085, 8)
round_box('bakelite', .10, .10, .045, -.565, 1.22, .022, .010, 2)
for sx, sy in ((-1, 1), (1, -1)):
    screw(-.565 + sx * .034, 1.22 + sy * .034, .044, .005)

# The hood: beaten sheet with rolled lips, riveted corner straps and greasy filters, under a banded flue
wide, y0, y1, y2 = .66, 1.70, 1.80, 2.42
out, tx, tz = .84, .21, .37
beat = lambda seed: (lambda u, v: .0045 * math.sin(u * 7 + seed) * math.sin(v * 9 + seed * 2) - .010 * math.exp(-((u - .55) ** 2 + (v - .22) ** 2) / .012))
flat = lambda u, v: .0015 * math.sin(u * 11) * math.sin(v * 30)
patch('oldsteel', (-wide, y0, out), (wide, y0, out), (wide, y1, out), (-wide, y1, out), flat)
patch('oldsteel', (wide, y0, out), (wide, y0, .01), (wide, y1, .01), (wide, y1, out), flat)
patch('oldsteel', (-wide, y0, .01), (-wide, y0, out), (-wide, y1, out), (-wide, y1, .01), flat)
patch('oldsteel', (-wide, y1, out), (wide, y1, out), (tx, y2, tz), (-tx, y2, tz), beat(0))
patch('oldsteel', (wide, y1, out), (wide, y1, .01), (tx, y2, .01), (tx, y2, tz), beat(1))
patch('oldsteel', (-wide, y1, .01), (-wide, y1, out), (-tx, y2, tz), (-tx, y2, .01), beat(2))
for y, r in ((y0, .012), (y1, .009)):
    tube('oldsteel', [(-wide, y, .01), (-wide, y, out)], r, 10); tube('oldsteel', [(-wide, y, out), (wide, y, out)], r, 10); tube('oldsteel', [(wide, y, out), (wide, y, .01)], r, 10)
for sx in (-1, 1):
    a, b = Vector((sx * wide, y1, out)), Vector((sx * tx, y2, tz))
    tube('oldsteel', [a, b], .011, 8)
    for k in range(9):
        p = a.lerp(b, (k + .5) / 9)
        lathe('oldsteel', [(.007, .008), (.006, .013), (0, .015)], p.x, p.y, p.z, 8)
    for k in range(5):
        screw(sx * (.10 + k * .125), y1 - .022, out + .001, .006)
        screw(sx * (.10 + k * .125), y0 + .024, out + .001, .006)
# Filters hang in the mouth: three frames of slanting slats, one of them sagging
box('black', 2 * wide - .03, .01, out - .03, 0, y1 - .012, out / 2)
for k in range(3):
    place((k - 1) * .425, y0 + .040, .43, tilt=9, roll=(0, 0, -5)[k], inside=stove)
    for sx in (-1, 1):
        box('oldsteel', .018, .022, .70, sx * .198, 0, 0)
        box('oldsteel', .40, .022, .018, 0, 0, sx * .345)
    here = _place.copy()
    for i in range(13):
        place(-.168 + i * .028, 0, 0, roll=38, inside=here)
        box('oldsteel', .026, .0025, .68, 0, 0, 0, 0)
place(inside=stove)
# One bulb still burns in a wire cage under it
lathe('bakelite', [(.020, 1.625), (.024, 1.63), (.024, 1.665), (.034, 1.67), (.034, 1.69), (.0, 1.70)], 0, 0, .70, 16)
lathe('bulb_lit', [(0, 1.545), (.018, 1.550), (.027, 1.570), (.026, 1.590), (.014, 1.615), (.013, 1.627)], 0, 0, .70, 16)
for k in range(6):
    c, s = math.cos(k * math.pi / 3), math.sin(k * math.pi / 3)
    tube('oldsteel', bend([(.028 * c, 1.66, .70 + .028 * s), (.043 * c, 1.60, .70 + .043 * s), (.034 * c, 1.54, .70 + .034 * s), (0, 1.525, .70)], 3), .0018, 5)
tube('oldsteel', [(.042 * math.cos(q * math.pi / 8), 1.60, .70 + .042 * math.sin(q * math.pi / 8)) for q in range(17)], .0018, 5)
tube('oldsteel', [(-.63, 1.71, .70), (.63, 1.71, .70)], .009, 8)
# The flue is a round pipe in three lengths, each pushed into the next
fz = .19
patch('oldsteel', (-tx, y2, tz), (tx, y2, tz), (tx, y2, .01), (-tx, y2, .01), lambda u, v: 0)
lathe('oldsteel', [(.178, y2), (.178, y2 + .012), (.158, y2 + .016), (.156, y2 + .20), (.161, y2 + .204), (.161, y2 + .235), (.153, y2 + .239), (.153, KH - F - .012), (.185, KH - F - .008), (.185, KH - F)], 0, 0, fz, 36)
lathe('castiron', [(.163, y2 + .208), (.166, y2 + .214), (.166, y2 + .226), (.163, y2 + .232)], 0, 0, fz, 36)
round_box('castiron', .03, .034, .03, .06, y2 + .22, fz + .160, .004, 1)

# Side cupboards, sink, the work table, a rail with ladles
# (the level's own cupboard with the drawers stands left of the sink)
place(-.73, F, KZ1)
cupboard(.98, sink=(-.20, .30, .13, .50))
lathe_z('oldsteel', .034, .010, .05, 1.10, 0, 20)
for sx in (-1, 1):  # two old taps on the wall and one swan neck
    tube('oldsteel', [(.05, 1.10, .045), (.05 + sx * .085, 1.10, .045)], .013, 12)
    tube('oldsteel', [(.05 + sx * .085, 1.10, 0), (.05 + sx * .085, 1.10, .066)], .013, 12)
    lathe('oldsteel', [(.016, 1.110), (.016, 1.125), (.008, 1.130), (.007, 1.148), (.012, 1.150), (.012, 1.156), (0, 1.158)], .05 + sx * .085, 0, .045, 14)
    for q in (20, 110):
        c, s = math.cos(math.radians(q)), math.sin(math.radians(q))
        tube('enamelware', [(.05 + sx * .085 - .028 * c, 1.154, .045 - .028 * s), (.05 + sx * .085 + .028 * c, 1.154, .045 + .028 * s)], [.0065, .0065], 8)
tube('oldsteel', bend([(.05, 1.10, .045), (.05, 1.11, .09), (.05, 1.19, .13), (.05, 1.235, .19), (.05, 1.20, .25), (.05, 1.15, .262)], 5), .0100, 12)
lathe('oldsteel', [(.010, 1.135), (.013, 1.137), (.013, 1.155), (.010, 1.158)], .05, 0, .262, 12)
tumbler(-.36, .892, .2)
place(3.1, F, KZ1)
cupboard(3.0)
pot(.7, .892, .28, .19, .26)
place(-.38, 0, KZ1)
tube('iron', [(-.75, 1.93, .05), (.62, 1.93, .05)], .008, 8)
for i, x in enumerate((-.62, -.46, -.30, -.14, .02, .20, .38)):
    l = .26 + .05 * (i % 3)
    tube('steel', [(x, 1.92, .062), (x, 1.92 - l, .066)], .0055, 6)
    if i % 3 == 0:
        lathe('oldsteel', [(0.002, -.040), (.026, -.034), (.040, -.018), (.045, .002), (.042, .002), (.036, -.016), (.022, -.030), (0, -.035)], x, 1.92 - l, .108, 20)
    elif i % 3 == 1:
        for k in range(4):  # a slotted turner
            box('oldsteel', .011, .085, .003, x - .030 + k * .020, 1.92 - l - .050, .068, .001)
        for e in (0, 1):
            box('oldsteel', .074, .014, .003, x, 1.92 - l - .004 - e * .094, .068, .001)
    else:
        q = 1.92 - l - .10  # a skimmer hanging flat to the wall
        tube('castiron', [(x, q, .062), (x, q, .066), (x, q, .074)], [.080, .084, .092], 24)
        tube('oldsteel', [(x, q + .10, .066), (x, q + .07, .074)], .005, 6)
place(1.35, F, -8.95, turn=90)
round_box('oldsteel', 1.5, .04, .66, 0, .86, 0, .012, 2)
box('oldsteel', 1.4, .02, .58, 0, .28, 0)
for sx in (-1, 1):
    for sz in (-1, 1):
        tube('steel', [(sx * .68, 0, sz * .27), (sx * .68, .85, sz * .27)], .017, 8)
box('white', .42, .028, .28, -.2, .895, .05); pot(.4, .88, 0, .15, .22)
pot(.35, .29, .05, .17, .20); box('cardboard', .36, .24, .30, -.35, .41, 0)
# Wall shelves with jars, a fridge at the end
for x, w in ((-2.0, 1.7), (2.9, 1.8)):
    place(x, F, KZ1)
    for y in (1.52, 1.86):
        box('white', w, .025, .24, 0, y, .13)
        for i in range(int(w / .16)):
            if (i * 7 + int(y * 10)) % 4:
                r = .035 + .012 * ((i * 5) % 3)
                h = .10 + .04 * ((i * 3) % 3)
                m = ('enamelware', 'clearglass', 'oldsteel')[(i + int(x)) % 3]
                lathe(m, [(r, 0), (r * 1.03, .01), (r * 1.03, h), (r * .8, h + .015), (0, h + .016)], -w / 2 + .1 + i * .155, y + .013, .13, 14)
# The fridge: a round-shouldered old one, its door bellied and hung a little low
fridge = place(-3.75, F, KZ1 + .30).copy()
for sx in (-1, 1):
    for z in (-.22, .22):
        lathe('castiron', [(.024, 0), (.024, .012), (.012, .016), (.012, .07)], sx * .25, 0, z, 12)
round_box('range', .66, 1.52, .56, 0, .82, 0, .070, 5)
box('black', .56, .10, .02, 0, .115, .275)
for i in range(6):
    round_box('oldsteel', .54, .007, .012, 0, .080 + i * .014, .287, .003, 1)
round_box('black', .625, 1.375, .03, 0, .865, .290, .012, 2)  # the perished rubber seal
place(0, .185, .300, roll=-.35, inside=fridge)
round_box('range', .650, 1.385, .060, 0, .690, .026, .028, 5)
leaf = _place.copy()
place(0, .037, .048, inside=leaf)
pressed('range', .575, 1.305, .012, .030, -.004, .006, .010, ((-.12, .30, .10, .006), (.18, .92, .06, .004)))
place(inside=leaf)
round_box('oldsteel', .036, .20, .012, -.245, .86, .062, .005, 2)
tube('oldsteel', bend([(-.245, .93, .064), (-.245, .935, .100), (-.243, .86, .112), (-.240, .74, .104), (-.238, .69, .090)], 5), [.010] * 5 + [.013] * 10 + [.012, .011, .010, .009, .007, .004], 12)
for y in (.10, 1.28):
    round_box('oldsteel', .030, .070, .050, .318, y, .020, .008, 2)
round_box('oldsteel', .16, .034, .008, .12, 1.16, .060, .003, 2)
place(0.0, KH, -9.25)
tube_light(1.25)

# ---------------------------------------------------------------- the front door leaf, hung on the door's own pivot
part('FrontDoor')
place(0, 0, 0)
H = DOOR - .05
panel_door('brown', 1.59, H, .05, panels=((.07, .33), (.42, .945)), glass={1: 'glass'}, frame=.13, metal='steel')
box('brown', .10, H * .955, .046, .795, H * .48, 0)

# What stands in the way
for x, z in ((-2.95, -3.15), (-4.60, -5.80), (4.75, -5.35), (3.75, -3.35)):
    solid(x - .65, x + .65, F, F + .78, z - .46, z + .46)
solid(2.48, 4.52, F, F + .98, PART_Z + .08, PART_Z + .64)
for s in (-1, 1):
    solid(s * .82, s * 1.02, F, 2.3, PART_Z + .10, PART_Z + .90)
solid(-1.22, -.24, F, .95, KZ1, KZ1 + .64)
solid(.46, 1.44, F, .95, KZ1, KZ1 + .74)
solid(1.6, 4.6, F, .95, KZ1, KZ1 + .64)
solid(1.02, 1.68, F, .95, -9.7, -8.2)
solid(-4.1, -3.4, F, 1.65, KZ1, KZ1 + .68)
shade(clear={'glass', 'clearglass', 'lace', 'crack', 'damp'})
write(os.path.join(HERE, 'Restaurant.glb'))
