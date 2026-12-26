"""Doors, mailboxes, number plates and hallway fittings of the Dancing Lady's flats, modelled and baked in Blender.

Run: blender -b --factory-startup --python build_interior_kit.py -- <repo root> <out folder> [doors,fittings] [render]
Two sets, each one picture set shared by all of its parts, so a whole stairwell is two draw calls:
  InteriorDoors.glb     DoorPadded, DoorPanelled, DoorCasing
  InteriorFittings.glb  mailboxes, name cards, number plate and digits, rail, meter cabinet, lamp, bell, radiator, mat, post
All in Godot axes (x right, y up, z towards the viewer). All materials are procedural."""
import math, os, random, sys
import bpy, bmesh
from mathutils import Vector, Matrix, noise

args = sys.argv[sys.argv.index('--') + 1:]
REPO, DEST = args[0], args[1]
SETS = args[2].split(',') if len(args) > 2 else ['doors', 'fittings']
# The street props' toolkit: primitives, procedural materials and baking. 'none' builds none of them.
toolkit = os.path.join(REPO, 'Models', 'CityProps', 'BlenderSource', 'build_city_props.py')
sys.argv = [toolkit, '--', REPO, 'none']
exec(compile(open(toolkit, encoding='utf8').read(), toolkit, 'exec'))
random.seed(5)


def G(x, y, z):
    return (x, -z, y)


def gbox(w, h, d, x, y, z, mat, bevel=0.003, seg=2, turn=(0, 0, 0)):
    """w along x, h along y, d along z, centred on a Godot point. turn = Godot euler degrees."""
    r = [math.radians(a) for a in turn]
    return box((w, d, h), G(x, y, z), mat, rot=(r[0], -r[2], r[1]), bevel=bevel, seg=seg)


def rod(r, length, x, y, z, mat, axis='z', verts=20, bevel=0.0, r2=None):
    rot = {'z': (math.pi / 2, 0, 0), 'x': (0, math.pi / 2, 0), 'y': (0, 0, 0)}[axis]
    return cyl(r, length, G(x, y, z), mat, rot=rot, verts=verts, bevel=bevel, r2=r2)


def words(text, size, x, y, z, mat, depth=0.0006, bold=0.0, res=2):
    cu = bpy.data.curves.new(text, 'FONT')
    cu.body, cu.size, cu.extrude, cu.offset, cu.resolution_u = text, size, depth, bold, res
    cu.align_x, cu.align_y = 'CENTER', 'CENTER'
    ob = bpy.data.objects.new(text, cu)
    link(ob)
    ob.location = G(x, y, z)
    ob.rotation_euler = (math.pi / 2, 0, 0)
    select_only([ob])
    bpy.ops.object.convert(target='MESH')
    ob = C.active_object
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    apply_tf(ob)
    return ob


def quilt(w, h, x, y, z, mat, puff=0.020, cell=(0.155, 0.185)):
    """Buttoned padding: a sheet pulled down along the diagonals. x, y = lower left corner."""
    nx, ny = max(8, round(w / 0.030)), max(8, round(h / 0.034))
    cu, cv = w / max(1, round(w / cell[0])), h / max(1, round(h / cell[1]))
    bm = bmesh.new()
    rows = []
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            px, py = w * i / nx, h * j / ny
            a, b = px / cu, py / cv
            d = abs(math.sin(math.pi * (a + b) / 1.0)) ** 0.55 * abs(math.sin(math.pi * (a - b) / 1.0)) ** 0.55
            rim = min(1.0, min(px, w - px, py, h - py) / 0.035)
            sag = 0.004 * noise.noise((px * 5 + x * 9, py * 5, 1.7))
            up = (0.006 + puff * d + sag) * math.sin(rim * math.pi / 2) ** 0.7
            row.append(bm.verts.new(G(x + px, y + py, z + up)))
        rows.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
    out = [mesh_from_bm('quilt', bm, mat)]
    buttons = []
    for j in range(1, round(h / cv) * 2):
        for i in range(1, round(w / cu) * 2):
            if (i + j) % 2 == 0:
                buttons.append((x + i * cu / 2, y + j * cv / 2))
    return out, buttons


def dots(points, z, r, r_top, height, mat):
    """Domed nail heads as one mesh; many small objects make Blender crawl."""
    bm = bmesh.new()
    for x, y in points:
        ring = [[bm.verts.new(G(x + q * math.cos(k * math.pi / 3), y + q * math.sin(k * math.pi / 3), h)) for k in range(6)] for q, h in ((r, z), (r_top, z + height))]
        for k in range(6):
            bm.faces.new((ring[0][k], ring[0][(k + 1) % 6], ring[1][(k + 1) % 6], ring[1][k]))
        bm.faces.new(ring[1])
    return [mesh_from_bm('dots', bm, mat)]


def studs(w, h, x, y, z, mat, step=0.045):
    out = []
    for i in range(round(w / step) + 1):
        for py in (y, y + h):
            out.append((x + w * i / round(w / step), py))
    for j in range(1, round(h / step)):
        for px in (x, x + w):
            out.append((px, y + h * j / round(h / step)))
    return dots(out, z, 0.0065, 0.0035, 0.0045, mat)


def lever(x, y, z, metal, side=1):
    """Long plate, lever, key hole and a second lock. side = where the lever points."""
    p = [gbox(0.045, 0.24, 0.006, x, y - 0.03, z + 0.003, metal, 0.002),
         rod(0.011, 0.045, x, y, z + 0.024, metal), rod(0.016, 0.008, x, y, z + 0.009, metal),
         rod(0.0085, 0.115, x - side * 0.052, y, z + 0.046, metal, 'x', 14, 0.003),
         rod(0.008, 0.012, x, y - 0.095, z + 0.007, metal)]
    p += [rod(0.019, 0.010, x, y + 0.24, z + 0.005, metal, bevel=0.002), rod(0.010, 0.014, x, y + 0.24, z + 0.008, metal)]
    return p


# ------------------------------------------------------------------ doors: hinge edge at x = 0, outside is +z

def door_mats():
    return dict(
        hide=pmat('hide', (0.115, 0.036, 0.026), rough=0.52, grime=0.34, grime_color=(0.030, 0.018, 0.013), bump=0.05, bump_scale=95, wrinkle=0.10, scale=1.6, cavity=0.9),
        frame=pmat('frame', (0.150, 0.075, 0.038), rough=0.50, grime=0.45, kind='wood', color2=(0.060, 0.028, 0.014), bump=0.22, scale=1.5),
        paint=pmat('paint', (0.52, 0.47, 0.36), rough=0.48, grime=0.42, grime_color=(0.085, 0.060, 0.038), rust=0.13, bump=0.12, bump_scale=22, scale=1.7, cavity=1.0),
        inside=pmat('inside', (0.46, 0.42, 0.33), rough=0.55, grime=0.36, grime_color=(0.09, 0.065, 0.04), bump=0.15, scale=1.3, cavity=0.9),
        brass=pmat('brass', (0.42, 0.29, 0.11), rough=0.40, metal=0.35, grime=0.50, grime_color=(0.045, 0.036, 0.018), bump=0.06, cavity=0.9),
        steel=pmat('steel', (0.40, 0.39, 0.37), rough=0.42, metal=0.35, grime=0.45, rust=0.12, bump=0.06),
        glass=pmat('eye', (0.012, 0.014, 0.018), rough=0.06, grime=0, bump=0))


WING = 0.98     # the wing people use; the narrow one beside it stays bolted


def back(M):
    """What the room sees of either door."""
    p = []
    for x0, x1 in ((0.0, WING), (WING, 1.6)):
        w = x1 - x0
        for y0, y1 in ((0.16, 0.92), (1.08, 2.06)):
            p.append(gbox(w - 0.22, y1 - y0, 0.012, (x0 + x1) / 2, (y0 + y1) / 2, -0.049, M['inside'], 0.006))
    p += [gbox(0.05, 2.18, 0.014, WING, 1.10, -0.050, M['inside'], 0.004)]
    p += [rod(0.0085, 0.115, WING - 0.13, 1.01, -0.088, M['steel'], 'x', 12), rod(0.011, 0.045, WING - 0.075, 1.01, -0.066, M['steel']),
          gbox(0.045, 0.24, 0.006, WING - 0.075, 0.98, -0.046, M['steel'], 0.002), gbox(0.09, 0.065, 0.03, WING - 0.06, 1.26, -0.058, M['steel'], 0.004)]
    return p


def door_padded(M):
    p = [gbox(WING - 0.004, 2.19, 0.044, WING / 2, 1.10, -0.022, M['frame'], 0.003), gbox(1.6 - WING - 0.004, 2.19, 0.044, (1.6 + WING) / 2, 1.10, -0.022, M['frame'], 0.003)]
    p.append(gbox(0.045, 2.19, 0.014, WING + 0.002, 1.10, 0.006, M['frame'], 0.004))
    for x0, x1 in ((0.055, WING - 0.075), (WING + 0.075, 1.545)):
        sheet, buttons = quilt(x1 - x0, 2.03, x0, 0.085, 0.0, M['hide'])
        p += sheet
        p += dots([b for b in buttons if min(b[0] - x0, x1 - b[0]) > 0.04], 0.0060, 0.0085, 0.004, 0.0055, M['brass'])
        p += studs(x1 - x0 - 0.012, 2.03 - 0.012, x0 + 0.006, 0.091, 0.006, M['brass'])
    p += lever(WING - 0.038, 1.01, 0.002, M['brass'])
    p += [rod(0.017, 0.030, 0.485, 1.50, 0.022, M['brass'], bevel=0.003), rod(0.009, 0.004, 0.485, 1.50, 0.0385, M['glass'])]
    p.append(gbox(WING - 0.10, 0.10, 0.003, WING / 2, 0.075, 0.016, M['steel'], 0.001))
    return p + back(M)


def door_panelled(M):
    p = []
    for x0, x1 in ((0.0, WING), (WING, 1.6)):
        w, cx = x1 - x0 - 0.004, (x0 + x1) / 2
        p.append(gbox(w, 2.19, 0.030, cx, 1.10, -0.029, M['paint'], 0.002))
        st = 0.115 if w > 0.7 else 0.095
        for sx in (-1, 1):
            p.append(gbox(st, 2.19, 0.016, cx + sx * (w - st) / 2, 1.10, -0.008, M['paint'], 0.003))
        for y0, y1 in ((0.005, 0.20), (0.80, 0.93), (2.06, 2.195)):
            p.append(gbox(w - 2 * st, y1 - y0, 0.016, cx, (y0 + y1) / 2, -0.008, M['paint'], 0.003))
        for y0, y1 in ((0.20, 0.80), (0.93, 2.06)):
            iw, ih = w - 2 * st, y1 - y0
            p.append(gbox(iw - 0.09, ih - 0.09, 0.012, cx, (y0 + y1) / 2, -0.011, M['paint'], 0.010, 3))
            for sx in (-1, 1):
                p.append(gbox(0.018, ih, 0.012, cx + sx * (iw / 2 - 0.009), (y0 + y1) / 2, -0.010, M['paint'], 0.005, 3))
            for sy in (-1, 1):
                p.append(gbox(iw, 0.018, 0.012, cx, (y0 + y1) / 2 + sy * (ih / 2 - 0.009), -0.010, M['paint'], 0.005, 3))
    p.append(gbox(0.050, 2.19, 0.014, WING + 0.002, 1.10, 0.007, M['paint'], 0.005))
    p += lever(WING - 0.060, 1.01, 0.000, M['steel'])
    p += [rod(0.015, 0.012, WING / 2, 1.50, 0.004, M['steel'], bevel=0.002), rod(0.008, 0.004, WING / 2, 1.50, 0.0105, M['glass'])]
    p.append(gbox(0.26, 0.040, 0.005, WING / 2, 0.865, 0.002, M['steel'], 0.002))
    p.append(gbox(0.23, 0.028, 0.004, WING / 2, 0.862, 0.006, M['steel'], 0.002))
    return p + back(M)


def door_casing(M):
    """Jambs, architraves on both sides and a trodden sill round an opening of 1.6 x 2.2 (x = 0 is its middle)."""
    p = []
    for side, z in ((1, 0.012), (-1, -0.112)):
        for sx in (-1, 1):
            p.append(gbox(0.105, 2.31, 0.024, sx * 0.850, 1.155, z, M['frame'], 0.006, 3))
            p.append(gbox(0.030, 2.33, 0.014, sx * 0.895, 1.165, z + side * 0.016, M['frame'], 0.006, 3))
        p.append(gbox(1.80, 0.105, 0.024, 0, 2.2525, z, M['frame'], 0.006, 3))
        p.append(gbox(1.86, 0.032, 0.036, 0, 2.318, z + side * 0.006, M['frame'], 0.007, 3))
    for sx in (-1, 1):
        p.append(gbox(0.022, 2.20, 0.104, sx * 0.811, 1.10, -0.050, M['frame'], 0.002))
    p.append(gbox(1.62, 0.022, 0.104, 0, 2.211, -0.050, M['frame'], 0.002))
    p.append(gbox(1.60, 0.018, 0.150, 0, 0.004, -0.050, M['steel'], 0.006, 3))
    return p


# ------------------------------------------------------------------ fittings: back at z = 0

BOX_W, BOX_H, BOX_D = 0.265, 0.345, 0.135
NAMES = ['PETROVIĆ', 'JOVANOVIĆ', 'ILIĆ  D.', 'MARKOVIĆ', 'STOJKOV', 'NIKOLIĆ  M.', 'PAVLOVIĆ', 'SAVIĆ', 'ĐORĐEVIĆ', 'LUKIĆ  R.']


def fit_mats():
    return dict(
        tin=pmat('tin', (0.150, 0.195, 0.165), rough=0.42, metal=0.0, grime=0.50, grime_color=(0.040, 0.030, 0.020), rust=0.22, bump=0.12, bump_scale=60, scale=2.6, cavity=1.0),
        dark=pmat('dark', (0.020, 0.018, 0.016), rough=0.9, grime=0.2, bump=0.1),
        steel=pmat('steel', (0.42, 0.41, 0.39), rough=0.38, metal=0.35, grime=0.45, rust=0.14, bump=0.06, scale=3),
        paper=pmat('paper', (0.58, 0.53, 0.42), rough=0.85, grime=0.34, grime_color=(0.18, 0.12, 0.06), bump=0.10, scale=5),
        kraft=pmat('kraft', (0.33, 0.21, 0.11), rough=0.85, grime=0.30, bump=0.10, scale=5),
        ink=pmat('ink', (0.030, 0.030, 0.045), rough=0.7, grime=0.0, bump=0.0),
        blue=pmat('blue', (0.018, 0.045, 0.150), rough=0.42, grime=0.25, rust=0.08, bump=0.04, scale=9),
        white=pmat('white', (0.66, 0.64, 0.56), rough=0.45, grime=0.20, grime_color=(0.16, 0.10, 0.05), bump=0.03, scale=7),
        rail=pmat('rail', (0.120, 0.050, 0.024), rough=0.33, grime=0.40, kind='wood', color2=(0.055, 0.022, 0.010), bump=0.15, scale=2),
        grey=pmat('grey', (0.31, 0.32, 0.30), rough=0.48, grime=0.48, rust=0.26, bump=0.22, bump_scale=50, scale=2.2, cavity=1.0),
        yellow=pmat('yellow', (0.62, 0.42, 0.04), rough=0.45, grime=0.42, rust=0.12, bump=0.05, scale=6),
        cream=pmat('cream', (0.52, 0.48, 0.38), rough=0.42, grime=0.48, grime_color=(0.07, 0.05, 0.03), rust=0.27, bump=0.16, scale=2.6, cavity=1.0),
        opal=pmat('opal', (0.50, 0.47, 0.38), rough=0.25, grime=0.42, grime_color=(0.09, 0.06, 0.03), bump=0.03, scale=6),
        coir=pmat('coir', (0.170, 0.105, 0.052), rough=0.95, grime=0.45, bump=0.9, bump_scale=130, wrinkle=0.6, scale=3))


def shell(M):
    w, h, d, t = BOX_W, BOX_H, BOX_D, 0.004
    p = [gbox(w, h, t, 0, h / 2, t / 2, M['dark'], 0)]
    for sx in (-1, 1):
        p.append(gbox(t, h, d, sx * (w - t) / 2, h / 2, d / 2, M['tin'], 0.001))
    for y in (t / 2, h - t / 2):
        p.append(gbox(w, t, d, 0, y, d / 2, M['tin'], 0.001))
    return p


def flap(M, bent=0.0):
    """The little door, hinge edge at x = 0, front at z = 0."""
    w, h = BOX_W - 0.012, BOX_H - 0.012
    bm = bmesh.new()
    n = 10
    slot = (0.245, 0.268)           # letter slot, as a height
    ys = sorted({0, *slot, *[h * j / 12 for j in range(13)]})
    ys = [y for y in ys if y in slot or min(abs(y - s) for s in slot) > 0.012 or y in (0, h)]
    grid = []
    for y in ys:
        row = []
        for i in range(n + 1):
            x = w * i / n
            dent = bent * (0.030 * math.exp(-((x - w * .62) ** 2 + (y - .12) ** 2) / 0.0032) - 0.022 * (x / w) ** 2 * (y / h) ** 2)
            row.append(bm.verts.new(G(x, y, -dent)))
        grid.append(row)
    for j in range(len(ys) - 1):
        for i in range(n):
            if ys[j] == slot[0] and 2 <= i < n - 2:
                continue
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    ob = mesh_from_bm('flap', bm, M['tin'])
    solidify(ob, 0.0022)
    p = [ob]
    p.append(gbox(w * 0.64, 0.004, 0.012, w / 2, slot[1] + 0.003, 0.006, M['tin'], 0.001))       # rain lip over the slot
    for k in range(3):                                                                         # peep slits
        p.append(gbox(0.052, 0.005, 0.0015, w * 0.30, 0.045 + 0.016 * k, 0.0008 - bent * 0.004, M['dark'], 0))
    p += [rod(0.0095, 0.007, w - 0.026, 0.165, 0.003 - bent * 0.012, M['steel'], bevel=0.0015), gbox(0.0018, 0.009, 0.001, w - 0.026, 0.165, 0.0068 - bent * 0.012, M['dark'], 0)]
    for y in (0.05, h - 0.05):
        p.append(rod(0.0042, 0.030, 0.001, y, 0.001, M['steel'], 'y', 10))
    return p


def hang(parts, x, y, z, angle):
    """Turns finished parts about the upright line through their own x = 0, then moves them."""
    for o in parts:
        apply_mods(o)
    bake_tf(parts)
    m = Matrix.Translation(G(x, y, z)) @ Matrix.Rotation(math.radians(angle), 4, 'Z')
    for o in parts:
        o.data.transform(m)
        o.data.update()
    return parts


def envelope(M, x, y, z, turn, kraft=False, w=0.20, h=0.11):
    p = [gbox(w, h, 0.0022, 0, 0, 0, M['kraft' if kraft else 'paper'], 0.0006, 1), gbox(0.022, 0.026, 0.0006, w / 2 - 0.018, h / 2 - 0.020, 0.0014, M['blue' if kraft else 'yellow'], 0)]
    for k in range(3):
        p.append(gbox(0.075 - 0.018 * k, 0.0030, 0.0005, 0.010, 0.008 - 0.013 * k, 0.0013, M['ink'], 0))
    for o in p:
        apply_mods(o)
    bake_tf(p)
    r = [math.radians(a) for a in turn]
    # turn about Godot x, then z, then y
    m = Matrix.Translation(G(x, y, z)) @ Matrix.Rotation(r[1], 4, 'Z') @ Matrix.Rotation(-r[2], 4, 'Y') @ Matrix.Rotation(r[0], 4, 'X')
    for o in p:
        o.data.transform(m)
        o.data.update()
    return p


def mail_closed(M):
    return shell(M) + hang(flap(M), -BOX_W / 2 + 0.006, 0.006, BOX_D, 0)


def mail_stuffed(M):
    p = shell(M) + hang(flap(M, 1.0), -BOX_W / 2 + 0.006, 0.006, BOX_D + 0.002, -9)
    p += envelope(M, 0.01, 0.262, BOX_D + 0.015, (-72, 0, 4)) + envelope(M, -0.015, 0.270, BOX_D + 0.002, (-64, 0, -7), True, 0.17, 0.12)
    return p


def mail_open(M):
    p = shell(M) + hang(flap(M, 0.6), -BOX_W / 2 + 0.006, 0.006, BOX_D, -104)
    p += envelope(M, 0.02, 0.066, 0.055, (-14, 0, 5)) + envelope(M, 0.00, 0.070, 0.075, (-20, 0, -8), True) + envelope(M, 0.03, 0.012, 0.075, (-90, 14, 0))
    return p


def card(M, text):
    return [gbox(0.112, 0.026, 0.0012, 0, 0, 0.0006, M['paper'], 0), words(text, 0.0150, 0, -0.0005, 0.0014, M['ink'], 0.0003, 0.0002, 1)]


def plate(M):
    p = [gbox(0.150, 0.110, 0.004, 0, 0, 0.002, M['white'], 0.0018, 3), gbox(0.136, 0.096, 0.0022, 0, 0, 0.0042, M['blue'], 0.001, 2)]
    for sx in (-1, 1):
        p.append(rod(0.0045, 0.003, sx * 0.060, 0, 0.0062, M['steel'], verts=10))
    return p


def digit(M, n):
    ob = words(str(n), 1.0, 0, 0, 0, M['white'], 0.010, 0.022, 4)
    # as tall as 1 m, standing on its middle, so the game can scale it
    lo = min(v.co.z for v in ob.data.vertices); hi = max(v.co.z for v in ob.data.vertices)
    mid = (min(v.co.x for v in ob.data.vertices) + max(v.co.x for v in ob.data.vertices)) / 2
    k = 1 / (hi - lo)
    k_in = 0.074
    for v in ob.data.vertices:
        v.co = Vector(((v.co.x - mid) * k * k_in, v.co.y * k_in, (v.co.z - (lo + hi) / 2) * k * k_in))
    return [ob]


def handrail(M):
    """Three metres of rail along x, for the slope of a flight."""
    p = [rod(0.024, 3.0, 0, 0, 0.075, M['rail'], 'x', 14, 0.006)]
    for x in (-1.35, -0.45, 0.45, 1.35):
        p += [rod(0.028, 0.006, x, -0.060, 0.003, M['steel'], verts=14), tube(smooth_curve([G(x, -0.060, 0.004), G(x, -0.062, 0.050), G(x, -0.050, 0.072), G(x, -0.020, 0.075)], 4), 0.007, M['steel'])]
    return p


def meter_cabinet(M):
    p = [gbox(0.56, 0.84, 0.10, 0, 0.42, 0.05, M['grey'], 0.004)]
    p += [gbox(0.52, 0.80, 0.010, 0, 0.42, 0.105, M['grey'], 0.004), gbox(0.30, 0.15, 0.004, -0.04, 0.60, 0.111, M['dark'], 0.001)]
    for k in range(3):
        p += [gbox(0.070, 0.090, 0.004, -0.135 + 0.095 * k, 0.60, 0.113, M['white'], 0.002), gbox(0.048, 0.016, 0.002, -0.135 + 0.095 * k, 0.618, 0.116, M['ink'], 0)]
    tri = cyl(0.072, 0.0012, G(0, 0.33, 0.1112), M['yellow'], rot=(math.pi / 2, 0, 0), verts=3)
    p.append(tri)
    bm = bmesh.new()
    pts = [(0.010, 0.052), (-0.016, 0.008), (-0.001, 0.010), (-0.010, -0.032), (0.018, 0.018), (0.003, 0.016), (0.022, 0.052)]
    bm.faces.new([bm.verts.new(G(x - 0.002, 0.325 + y * 0.9, 0.1124)) for x, y in pts])
    bolt = mesh_from_bm('bolt', bm, M['ink'])
    p.append(bolt)
    p += [rod(0.013, 0.012, 0.215, 0.42, 0.114, M['steel'], bevel=0.002), gbox(0.007, 0.030, 0.008, 0.215, 0.42, 0.122, M['steel'], 0.002)]
    for y in (0.12, 0.72):
        p.append(rod(0.007, 0.07, -0.268, y, 0.106, M['steel'], 'y', 10))
    for x in (-0.12, 0.10):
        p.append(rod(0.014, 1.30, x, 0.84 + 0.65, 0.022, M['grey'], 'y', 12))
    return p


def ceiling_lamp(M):
    """A ship's lamp for the ceiling: hangs down from y = 0."""
    p = [rod(0.115, 0.022, 0, -0.011, 0, M['grey'], 'y', 28, 0.004), rod(0.100, 0.020, 0, -0.030, 0, M['grey'], 'y', 28, 0.004)]
    glass = prim('uv_sphere', M['opal'], segments=24, ring_count=12, radius=0.092, location=G(0, -0.036, 0))
    glass.scale = (1, 1, 0.72)
    apply_tf(glass)
    p.append(glass)
    for a in (0, math.pi / 2):
        pts = [G(0.100 * math.cos(t) * math.cos(a), -0.036 - 0.080 * math.sin(t), 0.100 * math.cos(t) * math.sin(a)) for t in [math.pi * k / 14 for k in range(15)]]
        p.append(tube(pts, 0.0036, M['steel'], res=8))
    ring = prim('torus', M['steel'], major_radius=0.088, minor_radius=0.0034, major_segments=28, minor_segments=6, location=G(0, -0.074, 0))
    return p + [ring]


def bell(M):
    return [gbox(0.052, 0.078, 0.014, 0, 0, 0.007, M['cream'], 0.004, 3), rod(0.012, 0.008, 0, 0.004, 0.016, M['white'], bevel=0.002)]


def switch(M):
    return [gbox(0.080, 0.080, 0.016, 0, 0, 0.008, M['cream'], 0.005, 3), gbox(0.030, 0.044, 0.008, 0, 0, 0.018, M['cream'], 0.003, 2, (7, 0, 0))]


def radiator(M):
    """Nine cast-iron ribs on feet, with its valve and two pipes into the floor."""
    p, n, step = [], 9, 0.060
    for i in range(n):
        x = (i - (n - 1) / 2) * step
        foot = 0.10 if i in (0, n - 1) else 0.0
        for z in (0.052, 0.108):
            p.append(gbox(0.040, 0.52 + foot, 0.030, x, 0.40 - foot / 2, z, M['cream'], 0.013, 3))
        for y in (0.165, 0.635):
            p.append(gbox(0.052, 0.062, 0.100, x, y, 0.080, M['cream'], 0.022, 3))
    p += [rod(0.019, n * step + 0.05, 0, 0.165, 0.080, M['cream'], 'x', 12), rod(0.019, n * step + 0.05, 0, 0.635, 0.080, M['cream'], 'x', 12)]
    e = n * step / 2 + 0.045
    p += [rod(0.012, 0.165, e, 0.082, 0.080, M['cream'], 'y', 12), rod(0.012, 0.635, -e, 0.318, 0.080, M['cream'], 'y', 12), rod(0.022, 0.040, e, 0.165, 0.080, M['steel'], 'y', 12, 0.004)]
    return p


def mat(M):
    return [gbox(0.62, 0.016, 0.38, 0, 0.008, 0, M['coir'], 0.005)]


def spilled_post(M):
    p = []
    for x, z, a, k in ((0, 0, 12, 0), (0.13, 0.09, -38, 1), (-0.15, 0.07, 71, 0), (0.05, 0.19, 160, 0), (-0.09, 0.21, 25, 1)):
        p += envelope(M, x, 0.004 + 0.003 * len(p) / 5, z, (-90, a, 0), bool(k))
    return p


# ------------------------------------------------------------------ bake a whole set at once

def bake_set(title, makers, res):
    """Joins every part into one mesh for the bake, then takes them apart again."""
    rows = []
    for index, (name, make) in enumerate(makers):
        ob = join(make(), name)
        shade(ob)
        bake_tf([ob])
        tag = ob.data.attributes.new('part', 'INT', 'FACE')
        tag.data.foreach_set('value', [index] * len(ob.data.polygons))
        ob.data.transform(Matrix.Translation((index * 6.0, 0, 0)))
        rows.append(ob)
    whole = join(rows, title)
    bake_object(whole, title, res)
    made = []
    ids = [0] * len(whole.data.polygons)
    whole.data.attributes['part'].data.foreach_get('value', ids)
    for index, (name, _) in enumerate(makers):
        bm = bmesh.new()
        bm.from_mesh(whole.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if ids[f.index] != index], context='FACES')
        bmesh.ops.translate(bm, vec=(-index * 6.0, 0, 0), verts=bm.verts)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(whole.data.materials[0])
        if 'part' in me.attributes:
            me.attributes.remove(me.attributes['part'])
        piece = bpy.data.objects.new(name + '_', me)
        link(piece)
        made.append(piece)
        log(title, name, sum(len(p.vertices) - 2 for p in me.polygons), 'tris')
    bpy.data.objects.remove(whole)
    C.view_layer.update()
    for piece, (name, _) in zip(made, makers):
        piece.name = name
    select_only(made)
    bpy.ops.export_scene.gltf(filepath=os.path.join(DEST, title + '.glb'), export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_tangents=True, export_animations=False)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(DEST, title + '.blend'), compress=True)


def build(which):
    reset()
    globals()['C'] = bpy.context
    if which == 'doors':
        M = door_mats()
        bake_set('InteriorDoors', [('DoorPadded', lambda: door_padded(M)), ('DoorPanelled', lambda: door_panelled(M)), ('DoorCasing', lambda: door_casing(M))], 2048)
    else:
        M = fit_mats()
        parts = [('MailClosed', lambda: mail_closed(M)), ('MailStuffed', lambda: mail_stuffed(M)), ('MailOpen', lambda: mail_open(M)),
                 ('NumberPlate', lambda: plate(M)), ('Handrail', lambda: handrail(M)), ('MeterCabinet', lambda: meter_cabinet(M)),
                 ('CeilingLamp', lambda: ceiling_lamp(M)), ('DoorBell', lambda: bell(M)), ('LightSwitch', lambda: switch(M)), ('Radiator', lambda: radiator(M)),
                 ('DoorMat', lambda: mat(M)), ('SpilledPost', lambda: spilled_post(M))]
        parts += [('Digit%d' % n, lambda n=n: digit(M, n)) for n in range(10)]
        parts += [('NameCard%d' % n, lambda t=t: card(M, t)) for n, t in enumerate(NAMES)]
        bake_set('InteriorFittings', parts, 2048)


for which in SETS:
    build(which)
log('KIT DONE')
