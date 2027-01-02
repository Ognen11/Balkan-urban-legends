"""Bedside cabinet, reception desk, washbasin and toilet of the hospital.
Run:  python build_ward_rest.py -- <output folder> <work folder> <bedside|reception|washroom>"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ward_things import *  # noqa: E402,F403
import ward_labels as labels  # noqa: E402

OUT, WORK, STAGE = [*sys.argv[sys.argv.index("--") + 1:]][:3]
ART = os.path.abspath(os.path.join(WORK, "art"))
os.makedirs(ART, exist_ok=True)
art = lambda name: os.path.join(ART, name)


def paints(kit):
    painted(kit, "enamel", (0.40, 0.42, 0.38), (0.56, 0.57, 0.51))
    painted(kit, "panel", (0.28, 0.35, 0.30), (0.40, 0.47, 0.41), under=(0.16, 0.12, 0.08), rough=0.34, scale=3.0)
    metal(kit, "chrome", (0.26, 0.27, 0.27), (0.52, 0.53, 0.53), 0.24)
    kit.register("rubber", (0.020, 0.019, 0.018), (0.060, 0.056, 0.052), scale=20.0, rough=0.85)
    kit.register("dark", (0.006, 0.006, 0.006), (0.014, 0.013, 0.012), scale=8.0, rough=0.8)


def sheet_on(kit, part, w, h, kind, m):
    """A flat printed picture, local x right, y up, facing +z."""
    tmp = bmesh.new()
    q = [tmp.verts.new((x * w / 2, y * h / 2, 0)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    tmp.faces.new(q)
    kit._add_faces(part, tmp, m, kind, lambda f: [(l.vert.co.x / w + 0.5, l.vert.co.y / h + 0.5) for l in f.loops], base_tint=(1, 1, 1, 1), recalc=False)


def jar_label(kit, part, at, r, y, h, kind, a0=20, a1=160):
    kit.lathe(part, at, [(r, y), (r, y + h)], kind, 12, arc=(math.radians(a1), math.radians(a0)), uv01=True, tint=(1, 1, 1, 1))


def bedside():
    kit = new_kit(31)
    paints(kit)
    kit.register("towel", (0.30, 0.29, 0.25), (0.46, 0.44, 0.38), scale=30.0, rough=0.98, bump=0.5)
    kit.register("amber", (0.10, 0.030, 0.006), (0.20, 0.066, 0.014), scale=3.0, rough=0.10, bump=0.02)
    kit.register("clear", (0.26, 0.30, 0.29), (0.36, 0.40, 0.38), scale=3.0, rough=0.08, bump=0.02)
    kit.register("serum", (0.44, 0.27, 0.06), (0.54, 0.35, 0.09), scale=2.0, rough=0.12, bump=0.02)
    kit.register("white", (0.60, 0.59, 0.54), (0.74, 0.73, 0.67), scale=6.0, rough=0.5, bump=0.04)
    kit.register("foil", (0.34, 0.34, 0.35), (0.58, 0.58, 0.59), scale=40.0, rough=0.3, bump=0.2, metal=0.7)
    kit.register("tray", (0.34, 0.35, 0.35), (0.54, 0.55, 0.55), scale=14.0, rough=0.28, bump=0.04, metal=0.85)
    kit.register("pill", (0.40, 0.035, 0.022), (0.52, 0.055, 0.035), scale=6.0, rough=0.35)
    kit.register("needle", (0.35, 0.36, 0.37), (0.55, 0.56, 0.57), scale=3.0, rough=0.25, metal=0.8)
    kit.register("blue", (0.03, 0.06, 0.16), (0.05, 0.09, 0.24), scale=3.0, rough=0.3)
    kit.register("wet", (0.050, 0.004, 0.003), (0.13, 0.010, 0.007), scale=8.0, rough=0.2, bump=0.05)
    labels.label(art("pills.png"), [("DIAZEPAM", 62), ("10 mg", 46), ("50 tab.", 40)], band=(150, 44, 34), seed=2)
    labels.label(art("saline.png"), [("NATRII", 66), ("CHLORIDUM", 50), ("0,9%  500 ml", 38)], seed=4)
    labels.label(art("card.png"), [("BED", 80), ("No. ____", 60)], (512, 256), seed=6)
    for name in ("pills", "saline", "card"):
        kit.register_image("l_" + name, art(name + ".png"), 0.85)
    cab, top = kit.new_part("Cabinet"), kit.new_part("Supplies")
    w, d = 0.48, 0.43
    y0, y1 = 0.115, 0.725
    for x in (-w / 2 + 0.035, w / 2 - 0.035):
        for z in (-d / 2 + 0.035, d / 2 - 0.035):
            caster(kit, cab, (x, y0, z), "chrome", "rubber", 0.030, kit.rng.uniform(0, 360))
    t = 0.012
    for s in (-1, 1):  # side sheets with folded front edges
        slab(kit, cab, (t, y1 - y0, d), (s * (w / 2 - t / 2), (y0 + y1) / 2, 0), "enamel", 0.004)
        slab(kit, cab, (0.022, y1 - y0, 0.010), (s * (w / 2 - 0.011), (y0 + y1) / 2, d / 2 - 0.004), "enamel", 0.003)
    slab(kit, cab, (w - 0.01, y1 - y0, 0.006), (0, (y0 + y1) / 2, -d / 2 + 0.004), "enamel", 0.001)
    for y in (y0 + 0.006, 0.415, 0.555):
        slab(kit, cab, (w - 0.02, 0.010, d - 0.01), (0, y, 0), "enamel", 0.002)
    for y in (y0 + 0.01, 0.415, 0.557):
        slab(kit, cab, (w - 0.04, 0.020, 0.012), (0, y, d / 2 - 0.005), "enamel", 0.003)
    # top tray with a rolled rim
    slab(kit, cab, (w + 0.02, 0.014, d + 0.03), (0, y1 + 0.004, 0), "panel", 0.005)
    hw, hd = w / 2 + 0.006, d / 2 + 0.011
    pipe(kit, cab, [(-hw, y1 + 0.018, hd), (-hw, y1 + 0.018, -hd), (hw, y1 + 0.018, -hd), (hw, y1 + 0.018, hd)], 0.006, "chrome", bend=0.03)
    for x, z in ((-hw, hd - 0.004), (hw, hd - 0.004)):
        kit.lathe(cab, (x, y1 + 0.008, z), [(0.0, 0.0), (0.008, 0.0), (0.008, 0.014), (0.0, 0.016)], "chrome", 10)
    # drawer, left a hand's width open, with its card and handle
    o = 0.075
    slab(kit, cab, (w - 0.052, 0.140, 0.016), (0, 0.643, d / 2 + o), "panel", 0.005)
    for s in (-1, 1):
        slab(kit, cab, (0.006, 0.105, d - 0.05), (s * (w / 2 - 0.045), 0.640, o), "enamel", 0.001)
    slab(kit, cab, (w - 0.09, 0.005, d - 0.05), (0, 0.590, o), "enamel", 0.001)
    slab(kit, cab, (0.13, 0.030, 0.05), (-0.08, 0.607, 0.20), "white", 0.006, turn(0, "Y"))
    handle = lambda m: (pipe(kit, cab, [(-0.055, 0, 0), (-0.055, 0, 0.026), (0.055, 0, 0.026), (0.055, 0, 0)], 0.0052, "chrome", m, bend=0.012),
                        [kit.lathe(cab, (0, 0, 0), [(0.010, 0.0), (0.009, 0.004), (0.005, 0.005)], "chrome", 12, matrix=m @ move(x, 0, 0) @ turn(90, "X")) for x in (-0.055, 0.055)])
    handle(move(0, 0.625, d / 2 + o + 0.008))
    slab(kit, cab, (0.090, 0.046, 0.003), (0, 0.682, d / 2 + o + 0.009), "chrome", 0.001)
    sheet_on(kit, cab, 0.078, 0.036, "l_card", move(0, 0.682, d / 2 + o + 0.0112))
    # door, not quite shut, with pressed louvres and a turn latch
    hinge = move(-w / 2 + 0.024, 0, d / 2 + 0.002) @ turn(-11, "Y")
    dw, dh, dy = w - 0.052, 0.275, 0.268
    slab(kit, cab, (dw, dh, 0.016), (dw / 2, dy, 0.008), "panel", 0.005, hinge)
    prism(kit, cab, rounded(dw - 0.06, dh - 0.06, 0.02, 4), 0.004, hinge @ move(dw / 2, dy, 0.0165), "panel", 0.0018, 2)
    for k in range(5):
        slab(kit, cab, (0.15, 0.0065, 0.010), (dw / 2, dy + 0.055 + 0.014 * k, 0.019), "panel", 0.002, hinge @ move(0, 0, 0))
        slab(kit, cab, (0.145, 0.003, 0.001), (dw / 2, dy + 0.0505 + 0.014 * k, 0.0187), "dark", 0.0003, hinge, 1)
    handle(hinge @ move(dw - 0.035, dy, 0.016) @ turn(90, "Z"))
    for y in (dy - 0.09, dy + 0.09):
        kit.lathe(cab, hinge @ Vector((0.0, y - 0.02, 0.006)), [(0.0, 0.0), (0.0065, 0.0), (0.0065, 0.04), (0.0, 0.04)], "chrome", 10)
    # towel rail on the right with a used towel
    rail = w / 2 + 0.040
    pipe(kit, cab, [(w / 2, 0.60, 0.15), (rail, 0.60, 0.15), (rail, 0.60, -0.15), (w / 2, 0.60, -0.15)], 0.006, "chrome", bend=0.02)
    tmp = bmesh.new()
    rows = []
    for k in range(17):
        s = k / 16
        drop = 0.27 if s < 0.5 else 0.19
        y = 0.607 - drop * abs(s - 0.5) * 2
        side = (-1 if s < 0.5 else 1) * (0.008 + 0.006 * min(1, abs(s - 0.5) * 6))
        if k == 8:
            side, y = 0.0, 0.6095
        rows.append([tmp.verts.new((rail + side + 0.006 * math.sin(j * 1.15 + s * 3) * min(1, abs(s - 0.5) * 3), y - 0.008 * math.sin(j * 0.7), -0.095 + 0.19 * j / 14 * (1 - 0.1 * abs(s - 0.5)))) for j in range(15)])
    for a, b in zip(rows, rows[1:]):
        for j in range(14):
            tmp.faces.new((a[j], a[j + 1], b[j + 1], b[j]))
    kit.soft = True
    kit._add_faces(cab, tmp, I, "towel", lambda f: [(l.vert.co.z * 2, l.vert.co.y * 2) for l in f.loops], blotch(3, (), 0.3), recalc=False)
    kit.soft = False

    # ---- what stands on it
    f = y1 + 0.0112
    kit.texel = 1.7
    tray = move(-0.055, f, -0.015) @ turn(4, "Y")
    shape = lambda a, b, y: [Vector(p) for p in oval(a, b, y, 7, 44)]
    loft(kit, top, [shape(0.150, 0.105, 0.0), shape(0.158, 0.113, 0.006), shape(0.166, 0.121, 0.020), shape(0.170, 0.125, 0.021), shape(0.164, 0.119, 0.019), shape(0.156, 0.111, 0.006), shape(0.148, 0.103, 0.004)], "tray", (None, "tray"), tray)
    low = tray @ move(0, 0.0045, 0)
    # kidney dish with a stained swab
    bean = lambda g, y: [Vector(((0.080 + g) * math.cos(a), y, (0.038 + g) * math.sin(a) + 0.022 * math.cos(a) ** 2)) for a in np.linspace(0, TAU, 32, endpoint=False)]
    dish = low @ move(-0.055, 0, -0.045) @ turn(18, "Y")
    loft(kit, top, [bean(-0.014, 0.0), bean(-0.002, 0.026), bean(0.003, 0.028), bean(-0.004, 0.0265), bean(-0.014, 0.003)], "enamel", (None, "enamel"), dish)
    for k, (x, z, r, kind) in enumerate(((-0.03, 0.02, 0.017, "wet"), (0.01, 0.012, 0.014, "towel"), (0.035, 0.022, 0.012, "wet"))):
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=2, radius=r)
        for v in tmp.verts:
            v.co = Vector((v.co.x, v.co.y * 0.7, v.co.z)) * (1 + 0.5 * noise.noise(v.co * 70 + Vector((k * 5, 0, 0))))
        kit._add_faces(top, tmp, dish @ move(x, r * 0.6 + 0.003, z), kind, lambda f: [(l.vert.co.x * 9, l.vert.co.z * 9) for l in f.loops])

    def syringe(m, fluid, full, pulled):
        s = 1.0
        lat = lambda prof, kinds, n=14: kit.lathe(top, (0, 0, 0), prof, kinds, n, matrix=m)
        lat([(0.0, 0.0), (0.0005, 0.003), (0.0005, 0.034)], "needle", 5)
        lat([(0.0016, 0.032), (0.0032, 0.034), (0.0036, 0.043), (0.0026, 0.0435), (0.0024, 0.048), (0.0085, 0.049)], "blue", 12)
        h0, h1 = 0.049, 0.115
        level = h0 + (h1 - h0) * full
        prof, kinds = [(0.0085, h0)], []
        for k in range(8):
            a = h0 + (h1 - h0) * (k + 0.55) / 8
            for y in (a, a + 0.0008):
                prof.append((0.0085, y)), kinds.append("dark" if y != a else (fluid if y < level else "clear"))
        prof += [(0.0085, h1), (0.0145, h1), (0.0145, h1 + 0.002), (0.0070, h1 + 0.002)]
        lat(prof, kinds + ["clear"] * 4, 16)
        end = h1 + 0.012 + 0.055 * pulled
        lat([(0.0032, h1), (0.0032, end), (0.0115, end), (0.0115, end + 0.002), (0.0, end + 0.0022)], "white", 12)

    syringe(low @ move(0.085, 0.0100, 0.060) @ turn(200, "Y") @ turn(90, "Z"), "serum", 0.55, 0.6)
    syringe(low @ move(-0.120, 0.0100, 0.068) @ turn(-24, "Y") @ turn(-90, "Z"), "wet", 0.25, 0.2)
    # blister pack, half used, its foil torn
    pack = low @ move(0.085, 0.001, -0.050) @ turn(-22, "Y") @ turn(2, "Z")
    slab(kit, top, (0.056, 0.0012, 0.094), (0, 0.002, 0), "foil", 0.0004, pack)
    for i in range(2):
        for k in range(5):
            used = (i, k) in ((0, 0), (0, 1), (1, 0), (1, 3))
            kit.lathe(top, (0, 0, 0), [(0.0078, 0.0), (0.0072, 0.0035), (0.0045, 0.0052), (0.0, 0.0054)] if not used else [(0.0080, 0.0), (0.0070, 0.0016), (0.004, 0.0004), (0.0, 0.0006)], "pill" if not used else "clear", 12, matrix=pack @ move(-0.013 + 0.026 * i, 0.0026, -0.036 + 0.018 * k))
    for x, z in ((0.040, 0.012), (0.060, 0.026), (0.030, 0.034)):  # loose ones
        kit.lathe(top, (0, 0, 0), [(0.0, 0.0), (0.0048, 0.0006), (0.0052, 0.002), (0.0048, 0.0034), (0.0, 0.0042)], "white", 12, matrix=low @ move(x, 0.0005, z))
    # brown jar of tablets, saline bottle with a rubber stopper, glass of stale water
    jar = (0.155, f, 0.110)
    kit.lathe(top, jar, [(0.0, 0.0), (0.034, 0.0), (0.0375, 0.004), (0.0375, 0.074), (0.034, 0.083), (0.0265, 0.089), (0.0265, 0.094)], "amber", 28)
    kit.lathe(top, (jar[0], f + 0.091, jar[2]), [(0.0, 0.0), (0.0305, 0.0), (0.0305, 0.020), (0.028, 0.023), (0.0, 0.023)], "white", 30, warp=lambda a, i, r, h: (r - (0.0009 if r > 0.029 and int(a * 30 / TAU) % 2 else 0), h))
    jar_label(kit, top, jar, 0.0379, 0.014, 0.050, "l_pills", 15, 150)
    jug = (0.165, f, -0.085)
    kit.lathe(top, jug, [(0.0, 0.0), (0.038, 0.0), (0.043, 0.005), (0.043, 0.085), (0.043, 0.130), (0.036, 0.150), (0.018, 0.166), (0.0165, 0.182), (0.0195, 0.183), (0.0195, 0.191), (0.015, 0.192)], ["clear"] * 3 + ["serum"] * 0 + ["clear"] * 7, 30)
    kit.lathe(top, (jug[0], f + 0.188, jug[2]), [(0.0, 0.0), (0.0165, 0.0), (0.0175, 0.010), (0.013, 0.012), (0.0, 0.0125)], "pill", 18)
    jar_label(kit, top, jug, 0.0434, 0.025, 0.080, "l_saline", 30, 160)
    cup = (-0.190, f, 0.150)
    kit.lathe(top, cup, [(0.0, 0.0), (0.027, 0.0), (0.033, 0.072), (0.0345, 0.074), (0.0325, 0.072), (0.0285, 0.030), (0.0, 0.030)], ["enamel"] * 5 + ["serum"], 26)
    pipe(kit, top, [(cup[0] - 0.031, f + 0.058, cup[2]), (cup[0] - 0.054, f + 0.054, cup[2]), (cup[0] - 0.050, f + 0.024, cup[2]), (cup[0] - 0.029, f + 0.020, cup[2])], 0.0032, "enamel", bend=0.014, segments=8)
    kit.texel = 1.0
    return kit, [cab, top], "Bedside", 2048, [("front", None, (0.55, 1.05, 1.15), (0, 0.48, 0.02)), ("top", None, (0.12, 1.10, 0.50), (0.0, 0.74, 0.0))]


def reception():
    kit = new_kit(41, 1.0, 0.25)
    paints(kit)
    kit.wood_set = "wood_table_worn"
    kit.register("laminate", (0.20, 0.28, 0.25), (0.30, 0.38, 0.34), scale=5.0, rough=0.36, bump=0.03)
    painted(kit, "case", (0.36, 0.33, 0.25), (0.46, 0.43, 0.34), under=(0.22, 0.20, 0.16), rough=0.55, scale=14.0)
    kit.under["case"] = ((0.26, 0.22, 0.15), 0.6, 0.0)
    kit.register("key", (0.44, 0.42, 0.34), (0.52, 0.50, 0.42), scale=20.0, rough=0.55)
    kit.register("key2", (0.22, 0.21, 0.18), (0.28, 0.27, 0.23), scale=20.0, rough=0.55)
    kit.register("lamp", (0.02, 0.06, 0.02), (0.03, 0.08, 0.03), rough=0.3)
    kit.register("screen", (0.004, 0.008, 0.007), (0.008, 0.013, 0.012), scale=3.0, rough=0.10, bump=0.01)
    kit.register("bakelite", (0.010, 0.009, 0.008), (0.024, 0.021, 0.019), scale=6.0, rough=0.22, bump=0.02)
    kit.register("paper", (0.46, 0.41, 0.30), (0.62, 0.57, 0.44), scale=9.0, rough=0.95, bump=0.1)
    kit.register("folder", (0.28, 0.17, 0.07), (0.38, 0.25, 0.11), scale=9.0, rough=0.9, bump=0.1)
    kit.register("folder2", (0.10, 0.15, 0.17), (0.15, 0.22, 0.24), scale=9.0, rough=0.9, bump=0.1)
    kit.register("leather", (0.030, 0.012, 0.010), (0.070, 0.028, 0.022), scale=26.0, rough=0.6, bump=0.3)
    labels.ledger(art("ledger.png"))
    labels.form(art("form.png"), "ADMISSION", [("Name", "Petrova, V."), ("Born", "6. 3. 1941."), ("Ward", "7"), ("Brought by", "nobody"), ("Time", "03:15"), ("Notes", "will not stop"), ("", "dancing")])
    for name in ("ledger", "form"):
        kit.register_image("l_" + name, art(name + ".png"), 0.9)
    desk, things, sign = kit.new_part("Desk"), kit.new_part("DeskThings"), kit.new_part("SignBoard")
    L = 2.25
    # visitors stand at -x
    slab(kit, desk, (0.47, 0.085, L - 0.10), (0.03, 0.0525, 0), "rubber", 0.003)
    slab(kit, desk, (0.50, 0.90, L - 0.03), (0.03, 0.545, 0), "laminate", 0.006)
    n = 15
    pitch = (L - 0.14) / n
    for k in range(n):  # upright battens of the front, each its own piece of oak
        kit.plank(desk, 0.80, pitch - 0.010, 0.022, jitterless(Y, Z, (-0.232, 0.545, -(L - 0.14) / 2 + pitch * (k + 0.5))), 0.005)
    for y, hh in ((0.110, 0.060), (0.975, 0.055)):
        kit.plank(desk, L, hh, 0.034, jitterless(Z, Y, (-0.236, y, 0)), 0.006)
    for s in (-1, 1):
        kit.plank(desk, 0.90, 0.068, 0.036, jitterless(Y, Z, (-0.237, 0.540, s * (L / 2 - 0.034))), 0.006)
        kit.plank(desk, 0.90, 0.50, 0.020, jitterless(Y, X, (0.03, 0.545, s * (L / 2 - 0.006))), 0.004)
    kick = [(-0.262, 0.125), (-0.262, 0.215)]
    slab(kit, desk, (0.0025, 0.10, L - 0.03), (-0.2555, 0.165, 0), "chrome", 0.0008)
    for k in range(9):
        for y in (0.125, 0.205):
            dome(kit, desk, (-0.2568, y, -L / 2 + 0.06 + (L - 0.12) * k / 8), (-1, 0, 0), 0.0055, 0.0025, "chrome", 8)
    slab(kit, desk, (0.60, 0.034, 2.33), (0, 1.045, 0), "laminate", 0.006)   # worktop
    for x in (-0.3015, 0.3015):
        slab(kit, desk, (0.005, 0.040, 2.335), (x, 1.045, 0), "chrome", 0.0015)
    for z in (-1.1665, 1.1665):
        slab(kit, desk, (0.60, 0.040, 0.005), (0, 1.045, z), "chrome", 0.0015)
    T = 1.0625
    face = turn(-90, "Y")  # local +z looks at the visitor
    m = move(-0.075, T + 0.035 + 0.165, -0.60) @ face @ turn(-9, "Y")
    monitor(kit, things, m, 0.38, 0.33, 0.33, (0.30, 0.235))
    keyboard(kit, things, move(-0.195, T, -0.585) @ face @ turn(4, "Y"), 0.40, 0.145)
    telephone(kit, things, move(-0.02, T, -0.10) @ face @ turn(18, "Y"))
    # the open register with a pen in its fold
    book = move(-0.06, T, 0.42) @ face @ turn(-5, "Y")
    slab(kit, things, (0.44, 0.004, 0.300), (0, 0.002, 0), "leather", 0.0015, book)
    tmp = bmesh.new()
    nx, w2, d2 = 28, 0.212, 0.285
    hh = lambda u: 0.005 + 0.020 * (min(1, abs(u) * 7) ** 0.6) * (1 - 0.55 * abs(u) ** 2.2) if abs(u) > 1e-6 else 0.006
    g = [[tmp.verts.new((u * w2, hh(u), z)) for z in (-d2 / 2, d2 / 2)] for u in np.linspace(-1, 1, nx + 1)]
    for a, b in zip(g, g[1:]):
        tmp.faces.new((a[0], a[1], b[1], b[0]))
    kit.soft = True
    kit.texel = 1.8
    kit._add_faces(things, tmp, book, "l_ledger", lambda f: [(l.vert.co.x / w2 / 2 + 0.5, 0.5 - l.vert.co.z / d2) for l in f.loops], base_tint=(1, 1, 1, 1), recalc=False)
    kit.texel, kit.soft = 1.0, False
    for s in (-1, 1):  # page edges
        for k in range(5):
            slab(kit, things, (0.205, 0.0016, d2 + 0.001), (s * (0.108 + 0.0005 * k), 0.005 + 0.0019 * k, 0), "paper", 0.0004, book, 1)
    pen = book @ move(0.03, 0.0285, 0.03) @ turn(62, "Y") @ turn(90, "Z")
    kit.lathe(things, (0, 0, 0), [(0.0, -0.072), (0.001, -0.070), (0.0042, -0.055), (0.0042, 0.062), (0.0030, 0.070), (0.0, 0.071)], ["chrome", "bakelite", "bakelite", "chrome", "chrome"], 10, matrix=pen)
    # patient files in a leaning pile, one form sliding out
    y = T
    for k, (kind, hgt) in enumerate((("folder", 0.016), ("folder2", 0.011), ("folder", 0.020), ("folder", 0.009), ("folder2", 0.014))):
        q = move(0.05 + kit.rng.uniform(-0.012, 0.012), y, 0.86 + kit.rng.uniform(-0.015, 0.015)) @ face @ turn(kit.rng.uniform(-9, 9), "Y")
        slab(kit, things, (0.315, 0.0016, 0.235), (0, 0.0008, 0), kind, 0.0005, q, 1)
        slab(kit, things, (0.298, hgt - 0.004, 0.214), (0.004, hgt / 2, 0.002), "paper", 0.0010, q, 1)
        slab(kit, things, (0.315, 0.0016, 0.235), (0, hgt - 0.0010, 0), kind, 0.0005, q @ turn(0.5, "Z"), 1)
        slab(kit, things, (0.060, 0.0014, 0.014), (-0.09 + 0.045 * k, hgt - 0.0012, 0.123), kind, 0.0004, q, 1)
        y += hgt + 0.0006
    form_at = move(-0.215, T + 0.0010, 0.84) @ face @ turn(13, "Y") @ turn(-90, "X")
    sheet_on(kit, things, 0.165, 0.226, "l_form", form_at)
    # counter bell and a cup of pens
    bell = (-0.215, T, 0.13)
    kit.lathe(things, bell, [(0.0, 0.0), (0.040, 0.0), (0.042, 0.004), (0.042, 0.010), (0.030, 0.012)], "bakelite", 28)
    kit.lathe(things, (bell[0], T + 0.013, bell[2]), [(0.036, 0.0), (0.0375, 0.001), (0.036, 0.012), (0.028, 0.024), (0.014, 0.031), (0.0045, 0.033), (0.0045, 0.040), (0.007, 0.041), (0.006, 0.045), (0.0, 0.046)], "chrome", 28)
    cup = (0.17, T, 0.12)
    kit.lathe(things, cup, [(0.0, 0.0), (0.036, 0.0), (0.038, 0.095), (0.0395, 0.097), (0.0365, 0.096), (0.034, 0.02), (0.0, 0.02)], "enamel", 24)
    for a, tilt, kind in ((20, 9, "bakelite"), (140, 12, "folder2"), (260, 10, "folder")):
        pm = move(*cup) @ turn(a, "Y") @ turn(-tilt, "Z") @ move(0.0, 0.022, 0)
        kit.lathe(things, (0, 0, 0), [(0.0, 0.0), (0.004, 0.0), (0.004, 0.125), (0.0015, 0.140), (0.0, 0.142)], kind, 8, matrix=pm)
    # the board the letters hang on
    w, h = 1.76, 0.37
    prism(kit, sign, rounded(w, h, 0.03), 0.020, move(0.330, 1.94, 0) @ face, "panel", 0.005, 3)
    prism(kit, sign, rounded(w - 0.05, h - 0.05, 0.02), 0.003, move(0.3195, 1.94, 0) @ face, "panel", 0.001, 1)
    for sy in (-1, 1):
        for sz in (-1, 1):
            dome(kit, sign, (0.3195, 1.94 + sy * (h / 2 - 0.04), sz * (w / 2 - 0.045)), (-1, 0, 0), 0.011, 0.005, "chrome", 12)
    return kit, [desk, things, sign], "Reception", 2048, [("front", None, (-2.3, 1.75, 0.9), (0, 0.85, 0)), ("top", None, (-0.85, 1.65, 0.35), (0.0, 1.10, 0.10)), ("pc", None, (-1.0, 1.5, -0.45), (-0.05, 1.16, -0.5))]


def jitterless(length_dir, width_dir, at):
    from propkit import basis
    return basis(length_dir, width_dir, at)


def streaks(seed, amount=0.9, low=0.0, high=1.0):
    """Limescale and rust that ran down a white glaze; strongest at height `low`."""
    def fn(co):
        t = max(0.0, min(1.0, (co.y - low) / (high - low)))
        run = max(0.0, noise.noise(Vector((co.x * 16 + seed, co.y * 1.3, co.z * 16)))) * 1.5
        s = amount * (0.55 * (1 - t) ** 3 + run * (1 - t) ** 0.8 * 0.9)
        g = 0.90 - 0.16 * noise.noise(co * 4)
        return (g * (1 - 0.35 * s), g * (1 - 0.55 * s), g * (1 - 0.80 * s))
    return fn


def washroom():
    kit = new_kit(51)
    paints(kit)
    kit.register("glaze", (0.54, 0.545, 0.50), (0.64, 0.64, 0.59), scale=4.0, rough=0.12, bump=0.01)
    kit.register("seat", (0.030, 0.026, 0.022), (0.060, 0.052, 0.044), scale=10.0, rough=0.35, bump=0.04)
    kit.register("water", (0.030, 0.022, 0.010), (0.060, 0.044, 0.020), scale=6.0, rough=0.04, bump=0.01)
    kit.register("red", (0.35, 0.02, 0.015), (0.42, 0.03, 0.02), rough=0.3)
    kit.register("blue", (0.02, 0.05, 0.24), (0.03, 0.07, 0.32), rough=0.3)
    sink, wc = kit.new_part("Sink"), kit.new_part("Wc")
    ring = lambda a, b, y, n=5.0, x=0.0, z=0.0: [Vector((p.x + x, p.y, p.z + z)) for p in oval(a, b, y, n, 72)]
    # one long ceramic trough, wall at z = 0, a lip all round and a deep bowl
    zc = 0.262
    top, bottom = 0.875, 0.70
    flat = lambda a, b, y, z=zc, n=12.0: ring(a, b, y, n, 0, z)
    loft(kit, sink, [flat(0.655, 0.215, bottom), flat(0.685, 0.238, bottom + 0.012), flat(0.700, 0.250, top - 0.050), flat(0.706, 0.256, top - 0.012), flat(0.704, 0.254, top - 0.002), flat(0.698, 0.248, top), flat(0.680, 0.232, top - 0.002), flat(0.676, 0.228, top - 0.012),
                     ring(0.370, 0.178, top - 0.018, 5, 0, zc + 0.030), ring(0.352, 0.165, top - 0.028, 4.5, 0, zc + 0.032), ring(0.325, 0.148, top - 0.085, 4, 0, zc + 0.032), ring(0.260, 0.112, top - 0.132, 3.2, 0, zc + 0.032), ring(0.100, 0.050, top - 0.148, 2.2, 0, zc + 0.032), ring(0.026, 0.026, top - 0.150, 2, 0, zc + 0.032)],
         "glaze", ("glaze", "dark"), None, lambda co: stain_bowl(co, zc, top))
    prism(kit, sink, rounded(1.40, 0.13, 0.02), 0.020, move(0, top + 0.055, 0.012), "glaze", 0.006, 3)
    drain = (0, top - 0.1495, zc + 0.032)
    kit.lathe(sink, drain, [(0.034, 0.0), (0.033, 0.003), (0.024, 0.003), (0.022, -0.001)], "chrome", 24)
    for k in range(6):
        a = TAU * k / 6
        slab(kit, sink, (0.020, 0.002, 0.004), (0.012, 0, 0), "chrome", 0.0006, move(drain[0], drain[1] + 0.0005, drain[2]) @ turn(math.degrees(a), "Y"), 1)
    # plug on its chain, lying in the bowl
    kit.lathe(sink, (0.085, top - 0.1385, zc + 0.055), [(0.0, 0.0), (0.018, 0.0), (0.022, 0.012), (0.019, 0.014), (0.0, 0.014)], "rubber", 18, matrix=turn(12, "Z"))
    p = [Vector((0.0, top + 0.010, 0.105)), Vector((0.02, top - 0.03, 0.150)), Vector((0.05, top - 0.095, 0.205)), Vector((0.085, top - 0.122, zc + 0.055))]
    pipe(kit, sink, p, 0.0016, "chrome", bend=0.02, segments=5)
    # two old taps with cross handles and one swan-neck spout
    for s, dot in ((-1, "red"), (1, "blue")):
        x = s * 0.095
        kit.lathe(sink, (x, top - 0.014, 0.092), [(0.024, 0.0), (0.024, 0.006), (0.014, 0.010), (0.013, 0.040), (0.017, 0.044), (0.017, 0.054), (0.009, 0.060), (0.008, 0.072)], "chrome", 20)
        for k in range(2):
            pipe(kit, sink, [(x - 0.029 * math.cos(k * math.pi / 2 + 0.5), top + 0.056, 0.092 - 0.029 * math.sin(k * math.pi / 2 + 0.5)), (x + 0.029 * math.cos(k * math.pi / 2 + 0.5), top + 0.056, 0.092 + 0.029 * math.sin(k * math.pi / 2 + 0.5))], 0.0055, "chrome", segments=10)
            for q in (-1, 1):
                dome(kit, sink, (x + q * 0.029 * math.cos(k * math.pi / 2 + 0.5), top + 0.056, 0.092 + q * 0.029 * math.sin(k * math.pi / 2 + 0.5)), (q * math.cos(k * math.pi / 2 + 0.5), 0, q * math.sin(k * math.pi / 2 + 0.5)), 0.0072, 0.005, "chrome", 10)
        kit.lathe(sink, (x, top + 0.050, 0.092), [(0.0, 0.0), (0.011, 0.0), (0.011, 0.011), (0.007, 0.014)], "chrome", 16)
        dome(kit, sink, (x, top + 0.063, 0.092), (0, 1, 0), 0.0068, 0.0025, dot, 12)
    kit.lathe(sink, (0, top - 0.014, 0.092), [(0.026, 0.0), (0.026, 0.006), (0.016, 0.012), (0.014, 0.05)], "chrome", 20)
    neck = [(0, top + 0.03, 0.092), (0, top + 0.13, 0.092), (0, top + 0.185, 0.145), (0, top + 0.165, 0.215), (0, top + 0.115, 0.232)]
    pipe(kit, sink, neck, 0.0105, "chrome", bend=0.045, segments=14)
    kit.lathe(sink, (0, top + 0.103, 0.2355), [(0.0, 0.0), (0.0125, 0.0), (0.0130, 0.016), (0.0105, 0.018)], "chrome", 16, matrix=turn(-14, "X"))
    # underneath: trap, supply pipes with valves, two iron brackets
    trap = [(0, bottom + 0.02, zc + 0.032), (0, 0.50, zc + 0.032), (0, 0.42, zc + 0.032), (0, 0.42, zc - 0.075), (0, 0.54, zc - 0.075), (0, 0.54, 0.005)]
    pipe(kit, sink, trap, 0.021, "chrome", bend=0.050, segments=16)
    for y in (bottom - 0.03, 0.545):
        kit.lathe(sink, (0, y, zc + 0.032), [(0.021, 0.0), (0.030, 0.003), (0.030, 0.020), (0.021, 0.023)], "chrome", 8)
    kit.lathe(sink, (0, 0.54, 0.0), [(0.045, 0.0), (0.040, 0.008), (0.022, 0.012)], "chrome", 22, matrix=turn(90, "X"))
    for s in (-1, 1):
        x = s * 0.095
        pipe(kit, sink, [(x, bottom + 0.01, 0.092), (x, 0.50, 0.092), (x, 0.40, 0.055), (x, 0.40, 0.003)], 0.0085, "chrome", bend=0.035)
        kit.lathe(sink, (x, 0.52, 0.092), [(0.0085, 0.0), (0.015, 0.003), (0.015, 0.030), (0.0085, 0.033)], "chrome", 6)
        pipe(kit, sink, [(x, 0.535, 0.10), (x, 0.535, 0.135)], 0.005, "chrome", segments=8)
        slab(kit, sink, (0.040, 0.012, 0.008), (x, 0.535, 0.138), "red" if s < 0 else "blue", 0.003)
        bx = s * 0.50
        slab(kit, sink, (0.036, 0.30, 0.007), (bx, bottom - 0.16, 0.0045), "enamel", 0.001)
        slab(kit, sink, (0.036, 0.007, 0.43), (bx, bottom - 0.0045, 0.215), "enamel", 0.001)
        pipe(kit, sink, [(bx, bottom - 0.27, 0.010), (bx, bottom - 0.20, 0.10), (bx, bottom - 0.05, 0.36), (bx, bottom - 0.008, 0.395)], 0.0085, "enamel", bend=0.05)
        for y in (bottom - 0.05, bottom - 0.27):
            dome(kit, sink, (bx, y, 0.008), (0, 0, 1), 0.009, 0.006, "chrome", 6)

    # ---- toilet, its back at z = -0.28, standing on its foot, front at +z
    egg = lambda a, f_, b, y, zc_=0.085: [Vector((a * math.copysign(abs(math.cos(t)) ** 0.9, math.cos(t)), y, zc_ + (f_ if math.sin(t) > 0 else b) * math.copysign(abs(math.sin(t)) ** 0.95, math.sin(t)))) for t in (TAU * j / 56 for j in range(56))]
    stain = streaks(3, 1.15, 0.0, 0.42)
    loft(kit, wc, [egg(0.118, 0.145, 0.250, 0.0), egg(0.122, 0.150, 0.255, 0.008), egg(0.112, 0.138, 0.245, 0.030), egg(0.098, 0.112, 0.235, 0.100), egg(0.100, 0.118, 0.232, 0.170), egg(0.130, 0.160, 0.235, 0.255), egg(0.168, 0.205, 0.240, 0.335), egg(0.183, 0.224, 0.245, 0.385), egg(0.186, 0.228, 0.245, 0.402), egg(0.182, 0.224, 0.241, 0.410),
                   egg(0.150, 0.190, 0.165, 0.411), egg(0.138, 0.178, 0.150, 0.404), egg(0.136, 0.172, 0.140, 0.375), egg(0.118, 0.140, 0.110, 0.300), egg(0.080, 0.085, 0.070, 0.235), egg(0.066, 0.070, 0.058, 0.225)], "glaze", (None, "water"), None,
         lambda co: (stain(co) if co.y < 0.409 and abs(co.x) + abs(co.z - 0.085) > 0.02 and not inside_bowl(co) else tuple(a * b for a, b in zip((1, 1, 1), bowl_dirt(co)))))
    for s in (-1, 1):  # floor bolts
        dome(kit, wc, (s * 0.108, 0.030, -0.02), (s * 0.5, 1, 0), 0.012, 0.010, "chrome", 12)
    seat = move(0, 0.4125, 0) @ turn(1.2, "Y")
    sg = lambda g, y: egg(0.187 + g, 0.232 + g, 0.165 + g, y)
    hole = lambda g, y: egg(0.116 - g, 0.158 - g, 0.118 - g, y)
    loft(kit, wc, [sg(-0.006, 0.0), sg(0.0, 0.004), sg(0.0, 0.012), sg(-0.006, 0.019), sg(-0.022, 0.022), hole(-0.014, 0.020), hole(-0.002, 0.014), hole(0.0, 0.006), hole(-0.004, 0.0)], "seat", (None, None), seat)
    lid = move(0, 0.436, -0.072) @ turn(-92, "X") @ move(0, 0, 0.088)
    loft(kit, wc, [egg(0.180, 0.226, 0.160, -0.006), egg(0.186, 0.232, 0.165, -0.002), egg(0.186, 0.232, 0.165, 0.004), egg(0.178, 0.224, 0.157, 0.010), egg(0.120, 0.150, 0.100, 0.014)], "seat", ("seat", "seat"), lid)
    for s in (-1, 1):
        kit.lathe(wc, (s * 0.075 - 0.018, 0.432, -0.090), [(0.0, 0.0), (0.011, 0.0), (0.011, 0.036), (0.0, 0.036)], "chrome", 12, matrix=turn(-90, "Z"))
        kit.lathe(wc, (s * 0.075, 0.410, -0.090), [(0.015, 0.0), (0.014, 0.004), (0.007, 0.006), (0.007, 0.020)], "chrome", 12)
    # cistern with a loose lid, a lever, and the pipe that fills it
    cz = -0.195
    box_ = lambda a, b, y: ring(a, b, y, 9, 0, cz)
    drip_ = streaks(8, 1.0, 0.40, 0.78)
    loft(kit, wc, [box_(0.190, 0.070, 0.412), box_(0.204, 0.082, 0.424), box_(0.212, 0.088, 0.600), box_(0.217, 0.092, 0.775)], "glaze", ("glaze", "glaze"), None, drip_)
    tilt = move(0.006, 0.0, 0.004) @ turn(1.3, "Y")
    loft(kit, wc, [box_(0.222, 0.097, 0.776), box_(0.226, 0.101, 0.781), box_(0.226, 0.101, 0.795), box_(0.220, 0.095, 0.806), box_(0.150, 0.055, 0.811)], "glaze", ("glaze", "glaze"), tilt)
    kit.lathe(wc, (-0.155, 0.715, cz + 0.0895), [(0.018, 0.0), (0.017, 0.006), (0.009, 0.009), (0.009, 0.018), (0.0, 0.019)], "chrome", 16, matrix=turn(90, "X"))
    pipe(kit, wc, [(-0.155, 0.715, cz + 0.104), (-0.115, 0.712, cz + 0.110), (-0.075, 0.700, cz + 0.108)], 0.0055, "chrome", bend=0.01)
    pipe(kit, wc, [(0.215, 0.640, cz), (0.245, 0.640, cz), (0.245, 0.16, cz), (0.245, 0.16, -0.285)], 0.0065, "chrome", bend=0.025)
    kit.lathe(wc, (0.245, 0.21, cz), [(0.0065, 0.0), (0.012, 0.002), (0.012, 0.030), (0.0065, 0.032)], "chrome", 6)
    pipe(kit, wc, [(0.245, 0.226, cz), (0.245, 0.226, cz + 0.035)], 0.0045, "chrome", segments=8)
    slab(kit, wc, (0.034, 0.011, 0.007), (0.245, 0.226, cz + 0.037), "chrome", 0.003)
    kit.apart = {"Wc": 4.0}
    return kit, [sink, wc], "Washroom", 2048, [("sink", ("Sink",), (0.55, 1.45, 1.35), (0, 0.80, 0.2)), ("under", ("Sink",), (0.9, 0.55, 1.35), (0, 0.65, 0.2)), ("wc", ("Wc",), (0.65, 1.05, 1.05), (0, 0.42, 0.0))]


def inside_bowl(co):
    return (co.x / 0.152) ** 2 + ((co.z - 0.085) / 0.192) ** 2 < 1.0 and co.y > 0.2


def bowl_dirt(co):
    k = max(0.0, min(1.0, (0.40 - co.y) / 0.17)) ** 1.5 * (0.8 + 0.5 * noise.noise(Vector((co.x * 20, co.y * 3, co.z * 20))))
    return (1 - 0.50 * k, 1 - 0.68 * k, 1 - 0.85 * k)


def stain_bowl(co, zc, top):
    d = math.hypot(co.x * 0.55, co.z - zc - 0.032)
    deep = max(0.0, (top - 0.02 - co.y) / 0.13) if math.hypot(co.x / 0.37, (co.z - zc - 0.03) / 0.18) < 1.02 and co.y > top - 0.16 else 0.0
    under_tap = math.exp(-((co.x / 0.030) ** 2)) * (1 if co.z < zc + 0.05 else 0.3)
    k = min(1.0, 1.7 * deep * (0.45 * math.exp(-d / 0.05) + 0.55 * under_tap * (0.7 + noise.noise(co * 25))))
    g = 0.90 - 0.16 * noise.noise(co * 5)
    return (g * (1 - 0.40 * k), g * (1 - 0.62 * k), g * (1 - 0.85 * k))


def main():
    kit, parts, name, size, views = {"bedside": bedside, "reception": reception, "washroom": washroom}[STAGE]()
    objs = bake(kit, parts, name, size, OUT, WORK)
    quick = bool(os.environ.get("LOOK"))
    for suffix, show, eye, aim in views:
        for o in objs:
            o.hide_render = bool(show) and o.name not in show
        kit.preview([o for o in objs if not o.hide_render], os.path.join(WORK, f"{name}_{suffix}.png"), eye, aim, (900, 640) if quick else (1200, 860), 8 if quick else 32)


if __name__ == "__main__":
    main()
