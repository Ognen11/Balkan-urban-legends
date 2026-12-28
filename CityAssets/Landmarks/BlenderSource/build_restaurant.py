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

def counter(w, d=.62, h=.88, doors=True, top='steel'):
    """Back edge on z = 0."""
    box('steelpaint', w, h - .14, d - .04, 0, .10 + (h - .14) / 2, d / 2)
    box('iron', w - .04, .10, d - .10, 0, .05, d / 2 - .02)
    box(top, w + .02, .04, d + .02, 0, h, d / 2, .006)
    k = max(1, round(w / .5))
    for i in range(k):
        x = -w / 2 + w * (i + .5) / k
        box('steelpaint', w / k - .02, h - .20, .018, x, .10 + (h - .14) / 2, d - .012, .005)
        tube('steel', [(x + .12, h - .16, d + .02), (x + .02, h - .16, d + .02)], .006, 6)

def pot(x, y, z, r, h, lid=True):
    lathe('pot', [(r * .94, 0), (r, .012), (r, h), (r * 1.04, h + .004), (r * 1.04, h + .012)], x, y, z, 26)
    if lid:
        lathe('pot', [(r * 1.03, h + .010), (r * .8, h + .032), (r * .2, h + .045), (0, h + .046)], x, y, z, 26)
        lathe('iron', [(.012, h + .045), (.010, h + .06), (.020, h + .07), (.016, h + .085), (0, h + .088)], x, y, z, 12)
    for s in (-1, 1):
        tube('iron', bend([(x + s * r, y + h * .75, z - .03), (x + s * (r + .035), y + h * .75, z - .02), (x + s * (r + .035), y + h * .75, z + .02), (x + s * r, y + h * .75, z + .03)], 3), .006, 6)

place(.95, F, KZ1)
# Stove, four plates and an oven, under its hood
box('steelpaint', .92, .74, .62, 0, .47, .33)
box('iron', .88, .10, .54, 0, .05, .30)
box('iron', .94, .03, .66, 0, .865, .34, .006)
for x in (-.22, .22):
    for z in (.20, .48):
        lathe('iron', [(.10, .88), (.10, .892), (.085, .896), (0, .896)], x, 0, z, 22)
box('iron', .62, .36, .016, 0, .42, .645)
box('ovenglass', .46, .20, .010, 0, .43, .655)
tube('steel', [(-.27, .64, .69), (.27, .64, .69)], .010, 8)
for i in range(5):
    tube('iron', [(-.32 + i * .16, .775, .63), (-.32 + i * .16, .775, .67)], .022, 14)
pot(-.22, .895, .22, .14, .20); pot(.23, .895, .24, .16, .17); pot(.22, .895, .49, .10, .10, False)
# Hood
wide, lip = .64, .10
base = [(-wide, 1.80, .02), (wide, 1.80, .02), (wide, 1.80, .82), (-wide, 1.80, .82)]
top = [(-.24, 2.45, .02), (.24, 2.45, .02), (.24, 2.45, .36), (-.24, 2.45, .36)]
low = [(p[0], 1.70, p[2]) for p in base]
put('steel', base + top, [(3, 2, 6, 7), (2, 1, 5, 6), (0, 3, 7, 4)])
put('steel', low + base, [(3, 2, 6, 7), (2, 1, 5, 6), (0, 3, 7, 4)])
put('iron', [(p[0] * .97, 1.74, p[2]) for p in base], [(0, 1, 2, 3)])
between('steel', -.22, .22, 2.45, KH - F, .02, .34)
# Side cupboards, sink, the work table, a rail with ladles
# (the level's own cupboard with the drawers stands left of the sink)
place(-.73, F, KZ1)
counter(.98)
box('iron', .50, .012, .38, .05, .902, .30)
tube('steel', bend([(.05, .90, .08), (.05, 1.14, .08), (.05, 1.20, .16), (.05, 1.14, .24)], 4), .011, 8)
tumbler(-.36, .905, .2)
place(3.1, F, KZ1)
counter(3.0)
pot(.7, .905, .28, .19, .26)
place(-.38, 0, KZ1)
tube('iron', [(-.75, 1.93, .05), (.62, 1.93, .05)], .008, 8)
for i, x in enumerate((-.62, -.46, -.30, -.14, .02, .20, .38)):
    l = .26 + .05 * (i % 3)
    tube('steel', [(x, 1.92, .062), (x, 1.92 - l, .066)], .0055, 6)
    if i % 3 == 0:
        lathe('steel', [(0.002, -.035), (.030, -.022), (.042, .0), (.040, .0), (.028, -.018), (0, -.030)], x, 1.92 - l, .09, 16)
    elif i % 3 == 1:
        box('steel', .075, .10, .004, x, 1.92 - l - .04, .068, .001)
    else:
        lathe('iron', [(.0, -.01), (.085, -.008), (.10, .02), (.096, .02), (.08, -.002), (0, -.004)], x, 1.92 - l - .06, .08, 18)
place(1.35, F, -8.95, turn=90)
box('steel', 1.5, .04, .66, 0, .86, 0, .006)
box('steel', 1.4, .02, .58, 0, .28, 0)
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
                m = ('enamelware', 'clearglass', 'pot')[(i + int(x)) % 3]
                lathe(m, [(r, 0), (r * 1.03, .01), (r * 1.03, h), (r * .8, h + .015), (0, h + .016)], -w / 2 + .1 + i * .155, y + .013, .13, 14)
place(-3.75, F, KZ1 + .34)
box('enamelware', .66, 1.55, .62, 0, .82, 0, .05); box('enamelware', .64, 1.02, .03, 0, 1.05, .32, .02)
tube('steel', [(-.24, 1.0, .345), (-.24, 1.25, .345)], .012, 8)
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
solid(.48, 1.42, F, .95, KZ1, KZ1 + .68)
solid(1.6, 4.6, F, .95, KZ1, KZ1 + .64)
solid(1.02, 1.68, F, .95, -9.7, -8.2)
solid(-4.1, -3.4, F, 1.65, KZ1, KZ1 + .68)
shade(clear={'glass', 'clearglass', 'lace', 'crack', 'damp'})
write(os.path.join(HERE, 'Restaurant.glb'))
