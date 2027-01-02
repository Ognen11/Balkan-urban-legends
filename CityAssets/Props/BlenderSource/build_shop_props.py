"""The motel's computer desk, the liquor store's counter and shelf, and the flashlight.
Run:  python build_shop_props.py -- <output folder> <work folder> <torch|upload|counter|shelf>
Uses the shapes of the hospital's props (Models/Buildings/Hospital/BlenderSource)."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../../../Models/Buildings/Hospital/BlenderSource"))
from ward_things import *  # noqa: E402,F403
import ward_labels as labels  # noqa: E402
from propkit import IRON, WOOD, basis  # noqa: E402

OUT, WORK, STAGE = sys.argv[sys.argv.index("--") + 1:][:3]
ART = os.path.abspath(os.path.join(WORK, "art"))
os.makedirs(ART, exist_ok=True)
art = lambda name: os.path.join(ART, name)
LOOK = bool(os.environ.get("LOOK"))


def picture(kit, part, w, h, kind, m):
    tmp = bmesh.new()
    tmp.faces.new([tmp.verts.new((x * w / 2, y * h / 2, 0)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    kit._add_faces(part, tmp, m, kind, lambda f: [(l.vert.co.x / w + 0.5, l.vert.co.y / h + 0.5) for l in f.loops], base_tint=(1, 1, 1, 1), recalc=False)


def torch():
    """Aluminium three-cell flashlight. Its light points to -z; the grip, 44 mm thick, is where the hand closes."""
    kit = new_kit(61)
    kit.ao_distance = 0.05
    kit.shrink = 0.1   # built ten times its size, so the rubbed edges come out right
    metal(kit, "anodized", (0.020, 0.021, 0.023), (0.046, 0.047, 0.050), 0.36)
    kit.wear_kinds.discard("anodized")   # carried every day, but never chipped like paint
    metal(kit, "chrome", (0.40, 0.40, 0.40), (0.62, 0.62, 0.61), 0.12)
    kit.register("mirror", (0.72, 0.72, 0.70), (0.84, 0.84, 0.82), scale=3.0, rough=0.06, bump=0.0, metal=1.0)
    kit.register("rubber", (0.012, 0.012, 0.012), (0.030, 0.029, 0.028), scale=6.0, rough=0.8, bump=0.1)
    kit.register("bulb", (0.80, 0.74, 0.55), (0.90, 0.84, 0.64), scale=3.0, rough=0.1, bump=0.0)
    body = kit.new_part("Torch")
    S = 10.0
    axis = move(-0.019 * S, 0.051 * S, 0) @ turn(-90, "X")   # lathe height = towards -z
    N = 48
    lat = lambda prof, kinds, warp=None, n=N: kit.lathe(body, (0, 0, 0), [(r * S, h * S) for r, h in prof], kinds, n, matrix=axis, warp=warp)
    # tail cap with its grooves and a lanyard hole lug
    lat([(0.0, -0.1005), (0.016, -0.1005), (0.0205, -0.0985), (0.0228, -0.0950), (0.0228, -0.0905), (0.0214, -0.0895), (0.0214, -0.0880), (0.0228, -0.0870), (0.0228, -0.0830), (0.0214, -0.0820), (0.0214, -0.0805), (0.0226, -0.0795), (0.0226, -0.0745), (0.0205, -0.0735), (0.0205, -0.0715)], "anodized")
    # grip: 32 ribs with two smooth rings between
    def flutes(a, i, r, h):
        cut = 2 <= i <= 3 or 8 <= i <= 9
        return (r - (0.0015 * S if cut and round(a * 160 / TAU) % 5 > 2 else 0.0), h)
    lat([(0.0205, -0.0715), (0.0218, -0.0705), (0.0221, -0.0660), (0.0221, -0.0100), (0.0219, -0.0060), (0.0206, -0.0050), (0.0206, 0.0010), (0.0219, 0.0020), (0.0221, 0.0060), (0.0221, 0.0330), (0.0217, 0.0370), (0.0207, 0.0380), (0.0207, 0.0600)], "anodized", flutes, 160)
    # head: a cone with cooling fins, then the knurled ring that holds the glass
    lat([(0.0207, 0.0600), (0.0222, 0.0615), (0.0222, 0.0690), (0.0250, 0.0790), (0.0262, 0.0800), (0.0262, 0.0822), (0.0268, 0.0850), (0.0290, 0.0862), (0.0290, 0.0888), (0.0296, 0.0920), (0.0325, 0.0935), (0.0325, 0.0965), (0.0345, 0.1010), (0.0386, 0.1180), (0.0386, 0.1280), (0.0372, 0.1290), (0.0372, 0.1305)], "anodized")
    lat([(0.0372, 0.1305), (0.0402, 0.1318), (0.0408, 0.1340), (0.0408, 0.1510), (0.0402, 0.1540), (0.0390, 0.1580), (0.0378, 0.1592), (0.0362, 0.1592), (0.0352, 0.1575)], "anodized", lambda a, i, r, h: (r - (0.0013 * S if i in (2, 3) and round(a * 160 / TAU) % 4 > 1 else 0.0), h), 160)
    lat([(0.0352, 0.1575), (0.0352, 0.1545), (0.0335, 0.1540), (0.0318, 0.1480), (0.0285, 0.1390), (0.0230, 0.1300), (0.0160, 0.1235), (0.0085, 0.1205), (0.0062, 0.1200), (0.0, 0.1200)], ["chrome", "chrome"] + ["mirror"] * 7)
    lat([(0.0050, 0.1200), (0.0052, 0.1260), (0.0036, 0.1275), (0.0042, 0.1310), (0.0040, 0.1350), (0.0024, 0.1380), (0.0, 0.1388)], ["chrome", "chrome"] + ["bulb"] * 4, n=16)
    # switch under a rubber cap, in an oval plate
    sw = move(-0.019 * S, (0.051 + 0.0205) * S, -0.049 * S)
    prism(kit, body, [(x * S, y * S) for x, y in rounded(0.0150, 0.0235, 0.0074, 8)], 0.0032 * S, sw @ turn(-90, "X"), "anodized", 0.0007 * S, 2)
    kit.lathe(body, (0, 0, 0), [(0.0058 * S, 0.0010 * S), (0.0058 * S, 0.0030 * S), (0.0048 * S, 0.0042 * S), (0.0020 * S, 0.0046 * S), (0.0, 0.0046 * S)], "rubber", 24, matrix=sw)
    for k in range(3):
        slab(kit, body, (0.0060 * S, 0.0006 * S, 0.0007 * S), (0, 0.0047 * S, (k - 1) * 0.0022 * S), "rubber", 0.0002 * S, sw, 1)
    # cord through the tail
    loop = [(-0.019 + 0.011 * math.cos(a) * (1 + 0.3 * math.sin(a * 2)), 0.051 - 0.008 + 0.018 * (math.sin(a) - 0.9) * 0.9, 0.1000 + 0.004 * math.sin(a * 3) + 0.006 * (1 - math.sin(a))) for a in np.linspace(0, TAU, 30)]
    kit.texel = 0.7
    kit.tube(body, [Vector(p) * S for p in loop], 0.0011 * S, "rubber", 6)
    kit.texel = 1.0
    return kit, [body], "Torch", 1024, [("side", None, (0.26, 0.24, -0.16), (-0.019, 0.050, -0.03)), ("front", None, (0.10, 0.14, -0.42), (-0.019, 0.05, -0.05))]


def torch_glass():
    """The glass in front, kept apart because it is see-through."""
    kit_mat = Kit.simple_material("TorchGlass", (0.75, 0.80, 0.82), 0.16, 0.05)
    bm = bmesh.new()
    rows = [(0.0, 0.1582), (0.018, 0.1578), (0.0355, 0.1566)]
    c = bm.verts.new((-0.019, 0.051, -rows[0][1]))
    rings = [[bm.verts.new((-0.019 + r * math.cos(TAU * j / 32), 0.051 + r * math.sin(TAU * j / 32), -h)) for j in range(32)] for r, h in rows[1:]]
    for j in range(32):
        k = (j + 1) % 32
        bm.faces.new((c, rings[0][k], rings[0][j]))
        bm.faces.new((rings[0][j], rings[0][k], rings[1][k], rings[1][j]))
    me = bpy.data.meshes.new("TorchGlass")
    bm.to_mesh(me)
    me.transform(GODOT_TO_BLENDER)
    me.shade_smooth()
    me.materials.append(kit_mat)
    o = bpy.data.objects.new("TorchGlass", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def upload():
    kit = new_kit(71, 1.0, 0.2)
    kit.wood_dark = 0.85
    painted(kit, "case", (0.36, 0.33, 0.25), (0.46, 0.43, 0.34), rough=0.55, scale=14.0)
    kit.under["case"] = ((0.26, 0.22, 0.15), 0.6, 0.0)
    kit.register("key", (0.44, 0.42, 0.34), (0.52, 0.50, 0.42), scale=20.0, rough=0.55)
    kit.register("key2", (0.22, 0.21, 0.18), (0.28, 0.27, 0.23), scale=20.0, rough=0.55)
    kit.register("dark", (0.010, 0.010, 0.010), (0.022, 0.021, 0.020), scale=8.0, rough=0.6)
    kit.register("screen", (0.004, 0.008, 0.007), (0.008, 0.013, 0.012), scale=3.0, rough=0.10, bump=0.01)
    kit.register("lamp", (0.02, 0.10, 0.03), (0.03, 0.14, 0.04), rough=0.3)
    kit.register("cam", (0.018, 0.018, 0.020), (0.036, 0.036, 0.038), scale=18.0, rough=0.48, bump=0.06)
    kit.register("lens", (0.010, 0.008, 0.022), (0.020, 0.012, 0.035), scale=3.0, rough=0.04, bump=0.0)
    kit.register("red", (0.34, 0.02, 0.015), (0.42, 0.03, 0.02), rough=0.35)
    kit.register("cable", (0.014, 0.014, 0.014), (0.030, 0.029, 0.028), scale=30.0, rough=0.6)
    kit.register("pad", (0.05, 0.07, 0.13), (0.08, 0.11, 0.19), scale=40.0, rough=0.95, bump=0.2)
    kit.register("glass", (0.20, 0.13, 0.05), (0.30, 0.20, 0.09), scale=3.0, rough=0.08, bump=0.02)
    kit.register("ash", (0.20, 0.19, 0.18), (0.40, 0.38, 0.35), scale=60.0, rough=1.0, bump=0.4)
    kit.register("butt", (0.46, 0.24, 0.10), (0.58, 0.34, 0.16), scale=60.0, rough=0.9)
    kit.register("paper", (0.52, 0.49, 0.40), (0.66, 0.63, 0.53), scale=9.0, rough=0.95, bump=0.05)
    metal(kit, "chrome", (0.26, 0.27, 0.27), (0.52, 0.53, 0.53), 0.24)
    labels.form(art("notes.png"), "GUEST NOTICE", [("Room", "01"), ("Line", "one computer"), ("Hours", "always on"), ("Rule 1", "no music"), ("Rule 2", "no dancing"), ("", "she hears it")], seed=12)
    kit.register_image("l_notes", art("notes.png"), 0.9)
    desk, mon, cam, coil, wire = (kit.new_part(n) for n in ("Desk", "Monitor", "CameraBody", "CableCoil", "ConnectedCable"))
    T = 0.8125
    board = lambda L, W, H, a, b, at, bev=0.004: kit.plank(desk, L, W, H, basis(a, b, at), bev)
    for k in range(4):  # top: four boards
        kit.plank(desk, 1.36, 0.1665, 0.028, basis(X, Z, (0, T - 0.014, -0.251 + 0.1673 * k)), 0.003, rng_jitter=False)
    for z in (-0.290, 0.290):
        board(1.20, 0.085, 0.020, X, Y, (0, T - 0.072, z)) if z < 0 else None
    for x in (-0.60, 0.60):
        board(0.56, 0.085, 0.020, Z, Y, (x, T - 0.072, 0))
        for z in (-0.285, 0.285):  # tapered legs
            leg(kit, desk, (x, 0, z), 0.784, 0.030, 0.019)
    board(0.60, 0.085, 0.020, X, Y, (-0.285, T - 0.072, 0.290))     # apron, then a drawer standing a finger open
    board(0.535, 0.083, 0.018, X, Y, (0.310, T - 0.072, 0.317), 0.004)
    for s in (-1, 1):
        board(0.40, 0.065, 0.010, Z, Y, (0.310 + s * 0.235, T - 0.075, 0.115), 0.001)
    kit.lathe(desk, (0, 0, 0), [(0.0055, 0.0), (0.0055, 0.008), (0.013, 0.014), (0.0145, 0.020), (0.011, 0.025), (0.0, 0.0265)], "chrome", 20, matrix=move(0.310, T - 0.072, 0.326) @ turn(90, "X"))
    board(1.10, 0.030, 0.018, X, Y, (0, 0.16, -0.285))
    # monitor
    m = move(0.17, 1.0325, 0.073)
    monitor(kit, mon, m, 0.52, 0.37, 0.37, (0.432, 0.300), 0.012)
    # everything that stays on the desk goes with it
    keyboard(kit, desk, move(0.17, T, 0.225) @ turn(-3, "Y"), 0.43, 0.150)
    slab(kit, desk, (0.20, 0.003, 0.17), (0.525, T + 0.0015, 0.20), "pad", 0.001, I)
    mouse(kit, desk, move(0.525, T + 0.003, 0.205) @ turn(-14, "Y"))
    pipe(kit, desk, [(0.513, T + 0.012, 0.15), (0.50, T + 0.005, 0.05), (0.56, T + 0.004, -0.10), (0.47, T + 0.004, -0.30)], 0.0018, "cable", bend=0.06, segments=6)
    # case lying under the desk, with two drives and a fan grille
    tower = move(0.34, 0.0, -0.02)
    slab(kit, desk, (0.185, 0.40, 0.42), (0, 0.212, 0), "case", 0.005, tower)
    slab(kit, desk, (0.178, 0.39, 0.020), (0, 0.212, 0.215), "case", 0.006, tower)
    for y, h, kind in ((0.365, 0.040, "case"), (0.320, 0.040, "case"), (0.262, 0.026, "dark")):
        slab(kit, desk, (0.148, h, 0.006), (0, y, 0.2255), kind, 0.0015, tower)
    slab(kit, desk, (0.126, 0.003, 0.002), (0, 0.372, 0.2290), "dark", 0.0005, tower, 1)
    slab(kit, desk, (0.096, 0.005, 0.002), (0, 0.265, 0.2290), "key2", 0.0005, tower, 1)
    slab(kit, desk, (0.016, 0.006, 0.004), (0.050, 0.354, 0.2290), "key", 0.001, tower, 1)
    for k in range(9):
        slab(kit, desk, (0.110, 0.004, 0.002), (0, 0.060 + 0.010 * k, 0.2252), "dark", 0.0005, tower, 1)
    kit.lathe(desk, (0, 0, 0), [(0.0, 0.0), (0.012, 0.0), (0.012, 0.003), (0.0095, 0.005), (0.0, 0.005)], "key2", 20, matrix=tower @ move(-0.045, 0.205, 0.2245) @ turn(90, "X"))
    for x, kind in ((0.02, "lamp"), (0.04, "red")):
        slab(kit, desk, (0.007, 0.003, 0.002), (x, 0.205, 0.2252), kind, 0.0005, tower, 1)
    for s in (-1, 1):
        slab(kit, desk, (0.02, 0.014, 0.36), (s * 0.07, 0.007, 0), "dark", 0.003, tower)
    # modem with its row of lights, an ashtray, the motel's notice
    mo = move(-0.255, T, -0.215) @ turn(8, "Y")
    slab(kit, desk, (0.165, 0.030, 0.125), (0, 0.018, 0), "case", 0.005, mo)
    slab(kit, desk, (0.150, 0.014, 0.003), (0, 0.018, 0.063), "dark", 0.001, mo, 1)
    for k in range(7):
        slab(kit, desk, (0.004, 0.0025, 0.001), (-0.055 + 0.016 * k, 0.018, 0.0648), "red", 0.0003, mo, 1)
    pipe(kit, desk, [(-0.25, T + 0.018, -0.275), (-0.24, T + 0.015, -0.315), (-0.02, T + 0.006, -0.315), (0.10, T + 0.006, -0.29)], 0.0022, "cable", bend=0.04, segments=6)
    at = (-0.555, T, -0.14)
    kit.lathe(desk, at, [(0.0, 0.0), (0.055, 0.0), (0.062, 0.006), (0.066, 0.030), (0.060, 0.034), (0.053, 0.030), (0.046, 0.010), (0.0, 0.009)], ["glass"] * 6 + ["ash"], 36, warp=lambda a, i, r, h: (r, h - (0.008 if i in (3, 4, 5) and abs(math.sin(1.5 * a)) < 0.13 else 0)))
    for k, (a, d) in enumerate(((20, 0.018), (110, 0.022), (200, 0.014), (300, 0.024))):
        q = move(*at) @ turn(a, "Y") @ move(d, 0.0135, 0.0) @ turn(kit.rng.uniform(20, 160), "Y") @ turn(7, "Z")
        pipe(kit, desk, [(-0.012, 0, 0), (0.004, 0, 0)], 0.0038, "butt", q, 8)
        pipe(kit, desk, [(0.004, 0, 0), (0.011, 0.0005, 0), (0.016, -0.001, 0.002)], 0.0036, "paper", q, 8)
    picture(kit, desk, 0.150, 0.206, "l_notes", move(-0.515, T + 0.0008, 0.150) @ turn(17, "Y") @ turn(-90, "X"))
    # camcorder, in its own space at CameraBody: lens to +z, standing on y = -0.0465
    c = I
    b0 = -0.0465
    slab(kit, cam, (0.072, 0.088, 0.150), (0.004, b0 + 0.046, -0.012), "cam", 0.010, c, 3)
    slab(kit, cam, (0.022, 0.078, 0.120), (0.046, b0 + 0.045, -0.018), "cam", 0.006, c, 3)          # tape door
    slab(kit, cam, (0.0012, 0.046, 0.072), (0.0576, b0 + 0.050, -0.022), "lens", 0.0004, c, 1)          # its window
    slab(kit, cam, (0.060, 0.066, 0.040), (0.004, b0 + 0.045, -0.104), "cam", 0.005, c, 2)           # battery
    slab(kit, cam, (0.061, 0.003, 0.002), (0.004, b0 + 0.064, -0.1245), "chrome", 0.0005, c, 1)
    lensm = move(0.000, b0 + 0.050, 0.060) @ turn(90, "X")
    kit.lathe(cam, (0, 0, 0), [(0.033, 0.0), (0.034, 0.008), (0.034, 0.020), (0.0325, 0.022), (0.0325, 0.028), (0.034, 0.030), (0.034, 0.046), (0.038, 0.050), (0.038, 0.066), (0.035, 0.068), (0.031, 0.060), (0.026, 0.050), (0.018, 0.0530), (0.0, 0.0560)], ["cam"] * 11 + ["lens"] * 2, 36, matrix=lensm, warp=lambda a, i, r, h: (r - (0.0009 if i in (5, 6) and round(a * 36 / TAU) % 2 else 0), h))
    pipe(kit, cam, [(-0.018, b0 + 0.098, 0.055), (-0.018, b0 + 0.098, -0.060)], 0.0125, "cam", c, 16)              # viewfinder
    kit.lathe(cam, (0, 0, 0), [(0.0125, 0.0), (0.017, 0.006), (0.0185, 0.018), (0.0165, 0.020), (0.011, 0.010), (0.0, 0.009)], ["dark"] * 4 + ["lens"], 20, matrix=move(-0.018, b0 + 0.098, -0.058) @ turn(-90, "X"))
    pipe(kit, cam, [(0.024, b0 + 0.096, 0.072), (0.024, b0 + 0.096, 0.022)], 0.0085, "dark", c, 14)               # microphone
    slab(kit, cam, (0.010, 0.014, 0.012), (0.024, b0 + 0.090, 0.040), "cam", 0.002, c)
    dome(kit, cam, (0.022, b0 + 0.090, -0.060), (0, 1, 0), 0.0070, 0.004, "red", 14)
    slab(kit, cam, (0.012, 0.004, 0.028), (0.022, b0 + 0.091, -0.030), "chrome", 0.0015, c)
    strap = [(-0.032, b0 + 0.020, 0.045), (-0.060, b0 + 0.040, 0.030), (-0.066, b0 + 0.048, -0.020), (-0.056, b0 + 0.050, -0.065), (-0.032, b0 + 0.055, -0.080)]
    band(kit, cam, strap, 0.030, "cable")
    for k in range(3):
        slab(kit, cam, (0.010, 0.006, 0.0012), (0.018 + 0.0 * k, b0 + 0.024 + 0.012 * k, 0.0640), "red" if k == 0 else "chrome", 0.0003, c, 1)
    # the cable: first coiled up beside the keyboard, later plugged in
    pts = []
    for k in range(150):
        a = k / 149 * TAU * 4.3
        r = 0.066 + 0.006 * math.sin(a * 0.37 + 1) + 0.003 * math.sin(a * 1.7)
        pts.append(Vector((-0.15 + r * math.cos(a), T + 0.0035 + 0.0038 * (k / 149 * 4.3) ** 0.8 + 0.0012 * math.sin(a * 2.3), 0.225 + r * 0.85 * math.sin(a))))
    kit.texel = 0.8
    kit.tube(coil, pts, 0.0030, "cable", 7)
    plug = lambda part, mm: (slab(kit, part, (0.011, 0.007, 0.026), (0, 0, 0), "cable", 0.002, mm), slab(kit, part, (0.0090, 0.0044, 0.012), (0, 0, 0.018), "chrome", 0.0008, mm))
    e = pts[-1]
    plug(coil, move(e.x + 0.005, T + 0.010, e.z + 0.012) @ turn(30, "Y"))
    plug(coil, move(-0.085, T + 0.005, 0.195) @ turn(150, "Y"))
    cw = [(-0.337, T + 0.028, 0.055), (-0.300, T + 0.012, 0.050), (-0.24, T + 0.004, 0.01), (-0.15, T + 0.004, 0.07), (-0.10, T + 0.004, -0.04), (-0.04, T + 0.004, -0.14), (0.02, T + 0.006, -0.30), (0.10, T - 0.02, -0.350), (0.20, 0.40, -0.350), (0.30, 0.30, -0.25)]
    pipe(kit, wire, cw, 0.0030, "cable", bend=0.04, segments=7)
    plug(wire, move(-0.345, T + 0.030, 0.057) @ turn(-78, "Y"))
    kit.texel = 1.0
    kit.apart = {"CableCoil": 3.0, "ConnectedCable": 5.0, "CameraBody": 7.0}   # so none leaves its shade on the desk
    cam_at = move(-0.39, 0.859, 0.08) @ Matrix.Rotation(-0.30, 4, "Y")
    cam.bm.transform(cam_at)
    kit.pivot = {"CameraBody": (-0.39, 0.859, 0.08)}
    show = ("Desk", "Monitor", "CableCoil")
    return kit, [desk, mon, cam, coil, wire], "UploadStation", 2048, [("front", show, (-0.9, 1.65, 1.45), (0.02, 0.72, 0.0)), ("on", ("Desk", "Monitor", "CameraBody", "ConnectedCable"), (-0.75, 1.25, 0.75), (-0.12, 0.90, 0.02))]


def band(kit, part, points, width, kind):
    """Flat webbing through points, its width upright."""
    p = [Vector(q) for q in points]
    soft = []
    for t in np.linspace(0, len(p) - 1, 20):
        i = min(int(t), len(p) - 2)
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        u = t - i
        soft.append(0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u ** 3))
    tmp = bmesh.new()
    rows = []
    for i, q in enumerate(soft):
        way = (soft[min(i + 1, 19)] - soft[max(i - 1, 0)]).normalized()
        n = way.cross(Y).normalized() * 0.0014
        rows.append([tmp.verts.new(q + Vector((0, s * width / 2, 0)) + n * k) for s, k in ((-1, 1), (1, 1), (1, -1), (-1, -1))])
    for a, b in zip(rows, rows[1:]):
        for j in range(4):
            tmp.faces.new((a[j], a[(j + 1) % 4], b[(j + 1) % 4], b[j]))
    kit._add_faces(part, tmp, I, kind, lambda f: [(l.vert.co.z * 6, l.vert.co.y * 6) for l in f.loops])


def leg(kit, part, at, h, top, foot):
    """Square leg that narrows to the floor."""
    tmp = bmesh.new()
    x, y, z = at
    rows = [[tmp.verts.new((x + sx * r, y + hh, z + sz * r)) for sx, sz in ((-1, -1), (-1, 1), (1, 1), (1, -1))] for hh, r in ((0.0, foot), (h - 0.11, top), (h, top))]
    for a, b in zip(rows, rows[1:]):
        for j in range(4):
            tmp.faces.new((a[j], b[j], b[(j + 1) % 4], a[(j + 1) % 4]))
    tmp.faces.new(rows[0])
    tmp.faces.new(rows[-1][::-1])
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    edges = [e for e in tmp.edges if abs(e.verts[0].co.y - e.verts[1].co.y) > 0.05]
    bmesh.ops.bevel(tmp, geom=edges, offset=0.003, segments=2, profile=0.5, affect="EDGES")
    kit.wood_mesh(part, tmp, I, grain_axis=1)


def mouse(kit, part, m):
    ring = lambda a, b, y, z=0.0: [Vector((p.x, y, p.z + z)) for p in oval(a, b, 0, 3.0, 32)]
    loft(kit, part, [ring(0.029, 0.048, 0.0), ring(0.031, 0.050, 0.004), ring(0.031, 0.050, 0.012), ring(0.029, 0.046, 0.022, 0.002), ring(0.022, 0.034, 0.030, 0.006), ring(0.010, 0.016, 0.034, 0.010)], "case", (None, "case"), m)
    for s in (-1, 1):
        slab(kit, part, (0.024, 0.0025, 0.030), (s * 0.0128, 0.0255, -0.027), "key", 0.001, m @ move(0, 0, 0) @ move(0, 0.0255, -0.027) @ turn(-24, "X") @ move(0, -0.0255, 0.027))


DRINKS = [  # label, second line, paper, band, glass kind, shape
    ("VINO", "crno suho", (222, 208, 176), (96, 22, 26), "green", "wine"), ("PORTER", "tamno pivo", (206, 178, 118), (40, 30, 26), "brown", "beer"),
    ("VERMUT", "aromatik", (214, 200, 160), (34, 70, 46), "green", "tall"), ("KOMBUCHA", "domaca", (226, 220, 196), (150, 110, 30), "amber", "jar"),
    ("DUNJA", "rakija 45%", (232, 218, 168), (170, 120, 24), "clear", "flask"), ("TONIK", "gorki", (212, 220, 218), (30, 66, 110), "clear", "beer"),
    ("LIKER", "visnja", (228, 204, 188), (130, 24, 40), "brown", "flask"), ("BITER", "trave", (204, 196, 150), (52, 64, 30), "brown", "tall"),
    ("PELIN", "vino", (214, 210, 170), (70, 84, 36), "green", "wine"), ("SIRUP", "malina", (236, 214, 206), (164, 36, 52), "amber", "tall")]
SHAPES = {"wine": [(0.0, 0.004), (0.030, 0.0), (0.0365, 0.004), (0.0365, 0.180), (0.034, 0.196), (0.022, 0.216), (0.0150, 0.232), (0.0140, 0.285), (0.0155, 0.287), (0.0155, 0.296)],
          "beer": [(0.0, 0.004), (0.026, 0.0), (0.0310, 0.004), (0.0310, 0.120), (0.028, 0.136), (0.0175, 0.160), (0.0130, 0.196), (0.0140, 0.198), (0.0140, 0.205)],
          "tall": [(0.0, 0.004), (0.034, 0.0), (0.0400, 0.005), (0.0400, 0.195), (0.0385, 0.206), (0.0180, 0.226), (0.0155, 0.234), (0.0155, 0.272), (0.0175, 0.274), (0.0175, 0.282)],
          "jar": [(0.0, 0.004), (0.045, 0.0), (0.0520, 0.006), (0.0520, 0.130), (0.050, 0.142), (0.0410, 0.152), (0.0400, 0.160)],
          "flask": [(0.0, 0.006), (0.038, 0.0), (0.0480, 0.008), (0.0490, 0.090), (0.0460, 0.118), (0.0300, 0.146), (0.0150, 0.160), (0.0140, 0.205), (0.0165, 0.207), (0.0165, 0.216)]}


def shop_kinds(kit):
    for name, a, b in (("green", (0.006, 0.024, 0.010), (0.012, 0.042, 0.018)), ("brown", (0.026, 0.010, 0.004), (0.050, 0.020, 0.007)), ("amber", (0.075, 0.022, 0.004), (0.13, 0.042, 0.008)), ("clear", (0.085, 0.090, 0.060), (0.13, 0.135, 0.095))):
        kit.register(name, a, b, scale=3.0, rough=0.09, bump=0.02)
    kit.register("cork", (0.28, 0.17, 0.09), (0.44, 0.29, 0.16), scale=60.0, rough=0.95, bump=0.3)
    kit.register("wax", (0.22, 0.016, 0.012), (0.34, 0.026, 0.018), scale=12.0, rough=0.4, bump=0.1)
    kit.register("tin", (0.42, 0.36, 0.20), (0.56, 0.48, 0.28), scale=20.0, rough=0.35, metal=0.8)
    kit.register("paper", (0.52, 0.49, 0.40), (0.66, 0.63, 0.53), scale=9.0, rough=0.95, bump=0.05)
    kit.register("card", (0.20, 0.13, 0.07), (0.30, 0.20, 0.11), scale=18.0, rough=0.95, bump=0.15)
    kit.register("dark", (0.010, 0.010, 0.010), (0.022, 0.021, 0.020), scale=8.0, rough=0.6)


def bottle(kit, part, n, at=(0, 0, 0), seg=18):
    name, _, _, _, glass_, shape = DRINKS[n]
    prof = SHAPES[shape]
    x, y, z = at
    kit.lathe(part, at, prof, glass_, seg)
    r, h = prof[-1]
    cap = {"wine": [(0.0, h - 0.002), (r - 0.004, h - 0.002), (r - 0.0045, h + 0.008), (0.0, h + 0.009)], "jar": [(0.0, h - 0.006), (0.048, h - 0.006), (0.048, h + 0.010), (0.044, h + 0.014), (0.0, h + 0.014)]}.get(shape, [(0.0, h - 0.002), (r + 0.002, h - 0.004), (r + 0.0022, h + 0.006), (r - 0.001, h + 0.008), (0.0, h + 0.008)])
    kit.lathe(part, at, cap, {"wine": "cork", "flask": "wax", "tall": "wax" if n % 2 else "tin"}.get(shape, "tin"), 14)
    wall = prof[3][0] if shape != "flask" else 0.0488
    lo, hi = (0.045, 0.125) if shape in ("wine", "tall") else (0.028, 0.092)
    half = 0.040 / wall
    kit.lathe(part, at, [(wall + 0.0005, lo), (wall + 0.0005, hi)], f"d{n}", 10, arc=(math.pi / 2 + half, math.pi / 2 - half), uv01=True, tint=(1, 1, 1, 1))


def draw_drinks(kit):
    for n, (name, line, paper, band_, _, _) in enumerate(DRINKS):
        labels.label(art(f"drink{n}.png"), [(name, 84 if len(name) < 7 else 66), (line, 46), ("%d/73" % (11 + n * 7), 40)], (420, 420), paper, (40, 34, 30), band_, 20 + n)
        kit.register_image(f"d{n}", art(f"drink{n}.png"), 0.8)


def shelf():
    """Stock shelf, 2.49 m wide against a wall at z = -0.19. The bottles are baked once each and then set out in rows."""
    kit = new_kit(81, 1.0, 0.35)
    kit.wood_dark = 0.9
    painted(kit, "steel", (0.10, 0.13, 0.12), (0.16, 0.20, 0.185), rough=0.5)
    shop_kinds(kit)
    draw_drinks(kit)
    rack = kit.new_part("Shelf")
    heights = (0.37, 0.84, 1.31, 1.78)
    for x in (-1.222, -0.01, 1.222):  # slotted steel posts, front and back
        for z in (-0.172, 0.172):
            slab(kit, rack, (0.038, 2.16, 0.004), (x, 1.08, z), "steel", 0.0012)
            slab(kit, rack, (0.004, 2.16, 0.030), (x - 0.017, 1.08, z - math.copysign(0.015, z)), "steel", 0.0012)
            for k in range(20):
                slab(kit, rack, (0.007, 0.022, 0.001), (x + 0.004, 0.14 + 0.10 * k, z + 0.0021), "dark", 0.0003, I, 1) if z > 0 else None
        for y in heights:
            slab(kit, rack, (0.005, 0.038, 0.335), (x - 0.012, y - 0.022, 0), "steel", 0.001)
    for k, y in enumerate((0.10, *heights)):
        for j in range(3):
            kit.plank(rack, 2.45, 0.108, 0.022, basis(X, Z, (kit.rng.uniform(-0.006, 0.006), y + 0.011, -0.112 + 0.112 * j)), 0.003, rng_jitter=False)
        if k:
            slab(kit, rack, (2.44, 0.030, 0.003), (0, y + 0.004, 0.1745), "steel", 0.001)
            for j in range(9):
                slab(kit, rack, (0.058, 0.024, 0.001), (-1.06 + 0.265 * j + kit.rng.uniform(-0.03, 0.03), y + 0.004, 0.1767), "paper", 0.0003, I, 1)
    for s in (-1, 1):  # cross wire behind
        pipe(kit, rack, [(-1.21, 1.05 - s * 0.9, -0.181), (1.21, 1.05 + s * 0.9, -0.181)], 0.004, "steel", segments=6)
    # two crates and a carton on the bottom board
    for x, w, h in ((-0.80, 0.52, 0.19), (0.62, 0.50, 0.19)):
        for z in (-0.145, 0.145):
            for y in (0.055, 0.145):
                kit.plank(rack, w, 0.068, 0.012, basis(X, Y, (x, 0.122 + y, z)), 0.002)
        for s in (-1, 1):
            for y in (0.055, 0.145):
                kit.plank(rack, 0.27, 0.068, 0.012, basis(Z, Y, (x + s * (w / 2 - 0.006), 0.122 + y, 0)), 0.002)
            kit.plank(rack, h, 0.030, 0.016, basis(Y, X, (x + s * (w / 2 - 0.03), 0.122 + h / 2, 0.155)), 0.002)
    slab(kit, rack, (0.36, 0.17, 0.27), (-0.12, 0.122 + 0.085, 0.0), "card", 0.004, turn(3, "Y"))
    slab(kit, rack, (0.055, 0.0008, 0.272), (-0.12, 0.122 + 0.1704, 0.0), "paper", 0.0002, turn(3, "Y"), 1)
    parts = [rack]
    for n in range(len(DRINKS)):
        p = kit.new_part(f"Drink{n}")
        bottle(kit, p, n)
        parts.append(p)
    kit.apart = {f"Drink{n}": 4.0 + n for n in range(len(DRINKS))}
    kit.rows = heights
    return kit, parts, "StockShelf", 2048, [("front", None, (-1.1, 1.55, 2.3), (0.0, 1.05, 0)), ("close", None, (-0.95, 1.55, 0.85), (-0.45, 1.38, 0))]


def set_out(kit, objs):
    """Rows of bottles on the shelves with gaps where some were sold; the oldest stand crooked."""
    rng = np.random.default_rng(4)
    stock = {int(o.name[5:]): o for o in objs if o.name.startswith("Drink")}
    back, made = GODOT_TO_BLENDER.inverted(), []

    def put(n, m):
        o = bpy.data.objects.new("b", stock[n].data.copy())
        o.data.transform(GODOT_TO_BLENDER @ m @ back)
        bpy.context.scene.collection.objects.link(o)
        made.append(o)

    for row, y in enumerate(kit.rows):
        x = -1.14
        while x < 1.12:
            n = int(rng.integers(len(DRINKS)))
            wide = 2 * max(r for r, _ in SHAPES[DRINKS[n][5]]) + 0.010
            count = int(rng.integers(2, 6))
            for k in range(count):
                if x + wide > 1.17:
                    break
                if not (row == 2 and abs(x + wide / 2 - 0.437) < 0.13) and rng.random() < 0.82:  # the quest's rakija stands there
                    for depth in ((0.085, -0.02) if rng.random() < 0.45 else (0.085,)):
                        put(n, move(x + wide / 2, y + 0.0222, depth + rng.normal(0, 0.008)) @ turn(rng.normal(0, 16), "Y"))
                x += wide
            x += rng.uniform(0.02, 0.13)
    put(1, move(0.30, 0.0222 + kit.rows[1] + 0.031, 0.05) @ turn(70, "Y") @ turn(90, "Z") @ turn(40, "Y"))
    for cx in (-0.80, 0.62):  # necks standing out of the crates
        for i in range(5):
            for k in range(3):
                if rng.random() < 0.8:
                    put(1 if cx < 0 else 5, move(cx - 0.18 + 0.09 * i, 0.123, -0.085 + 0.085 * k) @ turn(rng.uniform(0, 360), "Y"))
    for o in stock.values():
        bpy.data.objects.remove(o)
    rack = next(o for o in bpy.data.objects if o.name == "Shelf")
    bpy.ops.object.select_all(action="DESELECT")
    for o in made:
        o.select_set(True)
    bpy.context.view_layer.objects.active = made[0]
    bpy.ops.object.join()
    made[0].name = made[0].data.name = "Bottles"
    print("TRIANGLES Bottles", sum(len(p.vertices) - 2 for p in made[0].data.polygons), "bottles", len(made))
    return [rack, bpy.context.view_layer.objects.active]


def counter():
    """Shop counter, customers at +z. Glass-topped sweets box, till, scale, and what was left on it."""
    kit = new_kit(91, 1.0, 0.25)
    kit.wood_dark = 0.8
    shop_kinds(kit)
    draw_drinks(kit)
    metal(kit, "chrome", (0.26, 0.27, 0.27), (0.52, 0.53, 0.53), 0.24)
    painted(kit, "till", (0.055, 0.085, 0.075), (0.085, 0.125, 0.110), rough=0.35)
    painted(kit, "cream", (0.44, 0.40, 0.29), (0.56, 0.52, 0.39), rough=0.35)
    kit.register("key", (0.60, 0.57, 0.48), (0.70, 0.67, 0.57), scale=20.0, rough=0.35)
    kit.register("red", (0.34, 0.02, 0.015), (0.42, 0.03, 0.02), rough=0.35)
    kit.register("zinc", (0.20, 0.21, 0.21), (0.34, 0.35, 0.35), scale=7.0, rough=0.42, bump=0.05, metal=0.6)
    labels.label(art("till.png"), [("0 3 1 5", 120)], (512, 200), (236, 230, 206), (30, 28, 30), None, 40)
    labels.label(art("rule.png"), [("NO CREDIT", 70), ("no music after dark", 36)], (560, 260), (226, 214, 176), (60, 20, 18), None, 41)
    labels.label(art("dial.png"), [("kg", 70), ("0 . 5 . 10", 50)], (400, 300), (236, 232, 214), (30, 28, 30), None, 42)
    for n in ("till", "rule", "dial"):
        kit.register_image("l_" + n, art(n + ".png"), 0.8)
    base, top = kit.new_part("Counter"), kit.new_part("CounterThings")
    W, D = 2.55, 0.68
    slab(kit, base, (W - 0.06, 0.09, D - 0.08), (0, 0.045, -0.01), "dark", 0.003)
    # carcass of boards, framed and panelled towards the customers
    for s in (-1, 1):
        for k in range(4):
            kit.plank(base, 0.87, D / 4 - 0.002, 0.024, basis(Y, Z, (s * (W / 2 - 0.012), 0.525, -D / 2 + D / 4 * (k + 0.5))), 0.003)
    for k in range(5):
        kit.plank(base, W - 0.05, 0.172, 0.018, basis(X, Y, (0, 0.178 + 0.174 * k, D / 2 - 0.045)), 0.002)
    f = D / 2 - 0.018
    for y, hh in ((0.145, 0.11), (0.905, 0.10)):
        kit.plank(base, W, hh, 0.030, basis(X, Y, (0, y, f)), 0.004)
    bays = 5
    step = (W - 0.09) / bays
    for k in range(bays + 1):
        kit.plank(base, 0.652, 0.09, 0.029, basis(Y, X, (-W / 2 + 0.045 + step * k, 0.5275, f)), 0.004)
    from house_shapes import raised_panel
    for k in range(bays):
        raised_panel(kit, base, step - 0.10, 0.64, 0.016, 0.045, move(-W / 2 + 0.045 + step * (k + 0.5), 0.5275, f - 0.016))
    pipe(kit, base, [(-W / 2 + 0.06, 0.16, D / 2 + 0.040), (W / 2 - 0.06, 0.16, D / 2 + 0.040)], 0.014, "chrome", segments=14)  # foot rail
    for x in (-1.1, 0.0, 1.1):
        pipe(kit, base, [(x, 0.16, D / 2 - 0.005), (x, 0.16, D / 2 + 0.040)], 0.009, "chrome", segments=10)
    # open back with a shelf
    kit.plank(base, W - 0.05, 0.50, 0.020, basis(X, Z, (0, 0.50, -0.06)), 0.003)
    # the top: thick boards with a worn zinc sheet nailed on the serving side
    for k in range(4):
        kit.plank(base, 2.66, 0.1965, 0.045, basis(X, Z, (0, 1.032, -0.296 + 0.1975 * k)), 0.006, rng_jitter=False)
    kit.plank(base, 2.66, 0.055, 0.024, basis(X, Y, (0, 0.985, D / 2 + 0.030)), 0.006)
    slab(kit, base, (1.15, 0.0022, 0.44), (-0.15, 1.0556, 0.10), "zinc", 0.0008)
    for x in np.linspace(-0.70, 0.40, 12):
        for z in (-0.105, 0.305):
            dome(kit, base, (x, 1.0566, z), (0, 1, 0), 0.0035, 0.0014, "chrome", 6)
    T = 1.0548
    # mechanical till: a stepped iron case, rows of round keys, a crank, and the glass with the last sum
    t = move(0.83, T, -0.02) @ turn(9, "Y")    # its keys look at the shopkeeper (-z)
    slab(kit, top, (0.40, 0.085, 0.36), (0, 0.0425, 0), "till", 0.008, t, 3)
    slab(kit, top, (0.36, 0.060, 0.008), (0, 0.045, -0.182), "till", 0.003, t)
    kit.lathe(top, (0, 0, 0), [(0.0, 0.0), (0.006, 0.0), (0.006, 0.012), (0.012, 0.014), (0.011, 0.022), (0.0, 0.024)], "chrome", 16, matrix=t @ move(0, 0.045, -0.185) @ turn(-90, "X"))
    side = [(-0.165, 0.0), (0.165, 0.0), (0.165, 0.20), (0.145, 0.235), (0.050, 0.245), (0.020, 0.215), (-0.120, 0.075), (-0.165, 0.055)]
    prism(kit, top, side[::1], 0.37, t @ move(0, 0.085, 0) @ turn(-90, "Y"), "till", 0.006, 3)
    slope = math.atan2(0.14, 0.14)
    deck = t @ move(0, 0.085 + 0.075, -0.120) @ Matrix.Rotation(-slope, 4, "X")
    for r in range(5):
        for k in range(8):
            q = deck @ move(-0.140 + 0.040 * k, 0.0, 0.018 + 0.036 * r)
            kit.lathe(top, (0, 0, 0), [(0.0035, 0.0), (0.0035, 0.016), (0.0115, 0.017), (0.0120, 0.021), (0.0090, 0.0225), (0.0, 0.0220)], ["chrome", "chrome", "chrome", "red" if k == 7 else "key", "red" if k == 7 else "key"], 14, matrix=q)
    slab(kit, top, (0.34, 0.095, 0.075), (0, 0.375, 0.095), "till", 0.010, t, 3)
    for s in (-1, 1):
        slab(kit, top, (0.255, 0.058, 0.003), (0, 0.377, 0.095 + s * 0.0375), "chrome", 0.001, t, 1)
        picture(kit, top, 0.240, 0.046, "l_till", t @ move(0, 0.377, 0.095 + s * 0.0395) @ turn(0 if s > 0 else 180, "Y"))
    prism(kit, top, rounded(0.24, 0.13, 0.02), 0.003, t @ move(0, 0.20, 0.1665), "chrome", 0.001, 1)
    pipe(kit, top, [(0.185, 0.17, 0.02), (0.222, 0.17, 0.02), (0.222, 0.255, -0.035)], 0.0075, "chrome", t, bend=0.012)
    kit.lathe(top, (0, 0, 0), [(0.0, 0.0), (0.011, 0.002), (0.0135, 0.03), (0.010, 0.05), (0.0, 0.052)], "dark", 16, matrix=t @ move(0.222, 0.255, -0.035) @ turn(90, "X") @ turn(-90, "X") @ turn(-30, "X"))
    # receipt spike, a jar with what is left in it, and a shop scale
    sp = (0.47, T, 0.20)
    kit.lathe(top, sp, [(0.0, 0.0), (0.040, 0.0), (0.040, 0.006), (0.030, 0.011), (0.004, 0.013), (0.0020, 0.020), (0.0014, 0.150), (0.0, 0.158)], "chrome", 24)
    for k in range(7):
        slab(kit, top, (0.070, 0.0008, 0.105), (kit.rng.uniform(-0.01, 0.01), 0.018 + 0.006 * k, kit.rng.uniform(-0.01, 0.01)), "paper", 0.0002, move(*sp) @ turn(kit.rng.uniform(-40, 40), "Y") @ turn(kit.rng.uniform(-5, 5), "Z"), 1)
    sc = move(-0.86, T, -0.05) @ turn(-6, "Y")
    slab(kit, top, (0.27, 0.075, 0.25), (0, 0.050, 0), "cream", 0.018, sc, 3)
    for sx in (-1, 1):
        for sz in (-1, 1):
            kit.lathe(top, sc @ Vector((sx * 0.10, 0.0, sz * 0.09)), [(0.0, 0.0), (0.014, 0.0), (0.012, 0.014), (0.0, 0.014)], "dark", 12)
    kit.lathe(top, (0, 0, 0), [(0.014, 0.085), (0.014, 0.110), (0.050, 0.118), (0.120, 0.124), (0.150, 0.138), (0.152, 0.136), (0.120, 0.1215), (0.050, 0.1150), (0.0, 0.1140)][:5] + [(0.147, 0.1385), (0.118, 0.1265), (0.0, 0.1215)], "chrome", 36, matrix=sc)
    prism(kit, top, rounded(0.25, 0.19, 0.06), 0.060, sc @ move(0, 0.215, -0.090), "cream", 0.014, 3)
    picture(kit, top, 0.170, 0.120, "l_dial", sc @ move(0, 0.222, -0.0585))
    pipe(kit, top, [(0, 0.178, -0.0565), (-0.040, 0.262, -0.0565)], 0.0016, "red", sc, 6)
    bottle(kit, top, 4, (-0.45, T + 0.002, 0.02), 24)
    bottle(kit, top, 6, (-0.34, T + 0.002, -0.04), 24)
    for k, x in enumerate((-0.50, -0.43)):   # two rakija glasses, one on its side
        g = move(x, T + 0.0023, 0.155 + 0.01 * k) if k == 0 else move(x + 0.05, T + 0.0200, 0.18) @ turn(40, "Y") @ turn(90, "Z")
        kit.lathe(top, (0, 0, 0), [(0.0, 0.0), (0.0145, 0.0), (0.0155, 0.004), (0.0195, 0.058), (0.0180, 0.058), (0.0140, 0.010), (0.0, 0.009)], "clear", 20, matrix=g)
    picture(kit, top, 0.24, 0.112, "l_rule", move(0.16, T + 0.0560, 0.245) @ turn(-12, "X"))
    prism(kit, top, rounded(0.25, 0.122, 0.005, 2), 0.003, move(0.16, T + 0.0575, 0.2425) @ turn(-12, "X"), "card", 0.0008, 1)
    prism(kit, top, [(-0.05, 0), (0.05, 0), (0.0, 0.10)], 0.003, move(0.16, T, 0.215) @ turn(14, "X"), "card", 0.0008, 1)
    for k in range(5):   # coins on the zinc
        a = kit.rng.uniform(0, TAU)
        kit.lathe(top, (-0.10 + 0.05 * math.cos(a) * k * 0.4, T + 0.0021, 0.18 + 0.03 * math.sin(a * 2)), [(0.0, 0.0), (0.011, 0.0), (0.0114, 0.0009), (0.011, 0.0018), (0.0, 0.0015)], "tin", 16)
    return kit, [base, top], "ShopCounter", 2048, [("front", None, (-1.5, 1.75, 2.1), (0.05, 0.72, 0)), ("till", None, (1.15, 1.75, -1.05), (0.72, 1.18, 0)), ("top", None, (-0.5, 1.60, 0.95), (-0.35, 1.10, 0))]


def export(path, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_image_format="JPEG", export_jpeg_quality=92)
    dull_metal(path)


def main():
    kit, parts, name, size, views = {"torch": torch, "upload": upload, "counter": counter, "shelf": shelf}[STAGE]()
    objs = bake(kit, parts, name, size, OUT, WORK, getattr(kit, "pivot", None))
    if STAGE == "torch":
        if LOOK:
            for o in objs:
                o.data.transform(Matrix.Scale(0.1, 4))
        objs.append(torch_glass())
    if STAGE == "shelf":
        objs = set_out(kit, objs)
    if STAGE in ("torch", "shelf") and not LOOK:
        export(os.path.join(OUT, name + ".glb"), objs)
    for suffix, show, eye, aim in views:
        for o in objs:
            o.hide_render = bool(show) and o.name not in show
        kit.preview([o for o in objs if not o.hide_render], os.path.join(WORK, f"{name}_{suffix}.png"), eye, aim, (900, 640) if LOOK else (1200, 860), 8 if LOOK else 32)


if __name__ == "__main__":
    main()
