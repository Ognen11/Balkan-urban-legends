"""Things that stand in more than one room: a 90s tube monitor, its keyboard, a telephone."""
from ward_kit import *  # noqa: F401,F403


def ring_rect(w, h, r, z, n=5, bulge=0.0):
    return [Vector((x, y, z + bulge * (1 - (2 * x / w) ** 2) * (1 - (2 * y / h) ** 2))) for x, y in rounded(w, h, r, n)]


def shell(kit, part, rings, kinds, m, cap=None):
    """Skin over rings that all have the same count, running along z from back to front."""
    tmp = bmesh.new()
    rows = [[tmp.verts.new(p) for p in ring] for ring in rings]
    n, info = len(rings[0]), {}
    run = [0.0]
    for j in range(n):
        run.append(run[-1] + (rings[-1][(j + 1) % n] - rings[-1][j]).length)
    way = [0.0]
    for a, b in zip(rings, rings[1:]):
        way.append(way[-1] + sum((q - p).length for p, q in zip(a, b)) / n)
    for i, (a, b) in enumerate(zip(rows, rows[1:])):
        for j in range(n):
            k = (j + 1) % n
            f = tmp.faces.new((a[j], a[k], b[k], b[j]))
            info[f] = (kinds[i], [(run[j], way[i]), (run[j + 1], way[i]), (run[j + 1], way[i + 1]), (run[j], way[i + 1])])
    for row, kind, flip in ((rows[0], cap, True),):
        if kind:
            f = tmp.faces.new(row[::-1])
            info[f] = (kind, [(v.co.x, v.co.y) for v in f.verts])
    kit._add_faces(part, tmp, m, lambda f: info[f][0], lambda f: info[f][1], recalc=False)


def glass(kit, part, w, h, r, z, bulge, m, kind):
    """The curved front of the tube."""
    tmp = bmesh.new()
    n = 10
    g = [[tmp.verts.new((w * (i / n - 0.5), h * (k / n - 0.5), z + bulge * (1 - (2 * i / n - 1) ** 2) * (1 - (2 * k / n - 1) ** 2))) for k in range(n + 1)] for i in range(n + 1)]
    for i in range(n):
        for k in range(n):
            tmp.faces.new((g[i][k], g[i + 1][k], g[i + 1][k + 1], g[i][k + 1]))
    kit._add_faces(part, tmp, m, kind, lambda f: [(l.vert.co.x / w + 0.5, l.vert.co.y / h + 0.5) for l in f.loops], recalc=False)


def monitor(kit, part, m, w=0.40, h=0.35, d=0.38, screen=(0.315, 0.245), lift=0.018):
    """Tube monitor looking along +z; the middle of its front is the origin of m. Kinds: case, dark, screen, lamp."""
    sw, sh = screen
    c = lambda ww, hh, r, z, y=0.0: [p + Vector((0, y, 0)) for p in ring_rect(ww, hh, r, z)]
    rings = [c(w * 0.50, h * 0.52, 0.02, -d, -0.01), c(w * 0.56, h * 0.58, 0.03, -d + 0.01, -0.01), c(w * 0.74, h * 0.78, 0.035, -d * 0.55, -0.005), c(w * 0.97, h * 0.97, 0.022, -d * 0.24), c(w, h, 0.018, -d * 0.20), c(w, h, 0.016, -0.006),
             c(w - 0.010, h - 0.010, 0.013, 0.0), c(sw + 0.030, sh + 0.030, 0.022, 0.0, lift), c(sw + 0.006, sh + 0.006, 0.020, -0.016, lift), c(sw - 0.012, sh - 0.012, 0.018, -0.018, lift)]
    shell(kit, part, rings, ["case"] * 6 + ["case", "dark", "dark"], m, "case")
    glass(kit, part, sw + 0.002, sh + 0.002, 0.02, -0.0185, 0.011, m @ move(0, lift, 0), "screen")
    for k in range(9):  # cooling slots on top
        slab(kit, part, (w * 0.46, 0.003, 0.0045), (0, h * 0.415 - 0.0045 * k, -d * 0.34 - 0.011 * k), "dark", 0.0005, m, 1)
    y = -h / 2 + 0.022
    for k in range(4):
        slab(kit, part, (0.016, 0.006, 0.005), (w * 0.10 + 0.024 * k, y, 0.001), "case", 0.001, m, 1)
    kit.lathe(part, (0, 0, 0), [(0.0, 0.0), (0.0095, 0.0), (0.0090, 0.006), (0.0, 0.0065)], "case", 14, matrix=m @ move(w * 0.41, y, 0) @ turn(90, "X"))
    slab(kit, part, (0.006, 0.003, 0.002), (w * 0.35, y, 0.001), "lamp", 0.0005, m, 1)
    # swivel foot
    base = -h / 2
    kit.lathe(part, (0, 0, 0), [(0.0, -0.035), (0.125, -0.035), (0.130, -0.030), (0.128, -0.022), (0.060, -0.014), (0.055, 0.004)], "case", 28, matrix=m @ move(0, base, -d * 0.42))


def keyboard(kit, part, m, w=0.43, d=0.155, rng=None):
    """Lies on y = 0 with its keys up and the space bar towards +z. Kinds: case, key, key2."""
    side = [(-d / 2, 0.0), (d / 2, 0.0), (d / 2, 0.011), (d / 2 - 0.006, 0.014), (-d / 2 + 0.008, 0.030), (-d / 2, 0.028)]
    prism(kit, part, side, w, m @ turn(-90, "Y"), "case", 0.002, 2)
    slope = math.atan2(0.016, d - 0.014)
    bed_ = m @ move(0, 0.0225, 0) @ Matrix.Rotation(slope, 4, "X")
    pitch = (w - 0.03) / 21.5

    def key(x, z, wide, kind):
        tmp = bmesh.new()
        a, b, hh = wide * pitch / 2 - 0.0008, pitch / 2 - 0.0008, 0.0075
        low = [tmp.verts.new((x * pitch + sx * a, 0, z + sz * b)) for sx, sz in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
        top = [tmp.verts.new((x * pitch + sx * (a - 0.0022), hh, z + sz * (b - 0.0024) - 0.0006)) for sx, sz in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
        tmp.faces.new(top)
        for j in range(4):
            tmp.faces.new((low[j], low[(j + 1) % 4], top[(j + 1) % 4], top[j]))
        kit._add_faces(part, tmp, bed_, kind, lambda f: [(l.vert.co.x * 8, l.vert.co.z * 8) for l in f.loops], recalc=False)

    rows = [(-2.75, [1, .5] + [1] * 4 + [-.5] + [1] * 4 + [-.5] + [1] * 4)]
    for r in range(5):
        z = (-1.3 + r) * pitch
        x = -10.4
        sizes = [[1] * 13 + [2], [1.5] + [1] * 12 + [1.5], [1.75] + [1] * 11 + [2.25], [2.25] + [1] * 10 + [2.75], [1.5, 1, 1.5, 7, 1.5, 1, 1.5]][r]
        for n, s in enumerate(sizes):
            edge = n in (0, len(sizes) - 1) or (r == 4 and n != 3)
            key(x + s / 2, z, s, "key2" if edge else "key")
            x += s
        for n in range(4):
            if r < 4 or n != 1:
                key(6.2 + n, z, 1, "key2" if n == 3 else "key")
    for n in range(12):
        key(-9.9 + n * 1.12 + 0.4 * (n // 4), -2.75 * pitch, 1, "key2")
    slab(kit, part, (0.05, 0.002, 0.006), (8.2 * pitch, 0.002, -2.75 * pitch), "dark", 0.0005, bed_, 1)


def telephone(kit, part, m):
    """Heavy dial telephone, its front at +z. Kinds: bakelite, chrome, paper, rope kind for the cord."""
    rings = [[Vector((p.x, y, p.z + zz)) for p in oval(a, b, 0, 4.5, 40)] for a, b, y, zz in ((0.100, 0.098, 0.0, 0.0), (0.102, 0.100, 0.006, 0.0), (0.098, 0.094, 0.030, -0.002), (0.082, 0.070, 0.075, -0.014), (0.074, 0.048, 0.094, -0.024), (0.066, 0.040, 0.098, -0.025))]
    loft(kit, part, rings, "bakelite", (None, "bakelite"), m)
    lean = m @ move(0, 0.058, 0.066) @ turn(64, "X")
    kit.lathe(part, (0, 0, 0), [(0.046, -0.014), (0.046, 0.002), (0.043, 0.004), (0.0, 0.004)], ["bakelite", "chrome", "paper"], 30, matrix=lean)
    for k in range(10):  # the finger wheel: a ring of rims rather than holes
        a = math.radians(35 + k * 29)
        kit.lathe(part, (0, 0, 0), [(0.0068, 0.004), (0.0088, 0.0068), (0.0062, 0.0068), (0.0058, 0.0045)], "chrome", 10, matrix=lean @ move(0.031 * math.cos(a), 0, 0.031 * math.sin(a)))
    kit.lathe(part, (0, 0, 0), [(0.041, 0.004), (0.0425, 0.0075), (0.0395, 0.0075), (0.039, 0.004)], "chrome", 30, matrix=lean)
    kit.lathe(part, (0, 0, 0), [(0.021, 0.004), (0.020, 0.008), (0.0, 0.0085)], "chrome", 20, matrix=lean)
    for s in (-1, 1):
        prism(kit, part, [(-0.012, 0), (0.012, 0), (0.016, 0.030), (0.008, 0.022), (-0.008, 0.022), (-0.016, 0.030)], 0.016, m @ move(s * 0.050, 0.092, -0.026) @ turn(90, "Y"), "bakelite", 0.002)
    hand = m @ move(0, 0.128, -0.026)
    pts = [Vector((x, 0.012 * (1 - (x / 0.1) ** 2), 0)) for x in np.linspace(-0.088, 0.088, 13)]
    kit.tube(part, [hand @ p for p in pts], 0.012, "bakelite", 12, [0.0135 - 0.003 * (1 - abs(p.x) / 0.09) for p in pts])
    for s in (-1, 1):
        kit.lathe(part, (0, 0, 0), [(0.0, -0.030), (0.022, -0.030), (0.029, -0.024), (0.029, -0.012), (0.016, 0.006), (0.0, 0.010)], "bakelite", 22, matrix=hand @ move(s * 0.088, -0.002, 0) @ turn(s * 10, "Z"))
    coil = []
    for t in np.linspace(0, 1, 150):  # the curled cord
        c = Vector((-0.10, 0.115, -0.02)).lerp(Vector((-0.085, 0.010, 0.02)), t) + Vector((-0.055 * math.sin(math.pi * t), -0.045 * math.sin(math.pi * t), 0.05 * math.sin(math.pi * t)))
        coil.append(m @ (c + Vector((0.006 * math.cos(t * 150), 0.0, 0.006 * math.sin(t * 150)))))
    kit.texel = 0.4
    kit.tube(part, coil, 0.0018, "bakelite", 4)
    kit.texel = 1.0
