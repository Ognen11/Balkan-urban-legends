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


def computer_kinds(kit, art):
    """Plastic that yellowed but never peels, and the pictures a computer needs. art(name) = where to draw them."""
    import ward_labels as labels
    kit.register("case", (0.44, 0.405, 0.315), (0.50, 0.465, 0.370), scale=5.0, rough=0.52, bump=0.02)
    kit.register("cover", (0.36, 0.335, 0.265), (0.41, 0.385, 0.310), scale=5.0, rough=0.46, bump=0.03)
    kit.register("key", (0.475, 0.455, 0.375), (0.495, 0.475, 0.395), scale=20.0, rough=0.5, bump=0.0)
    kit.register("key2", (0.245, 0.235, 0.20), (0.26, 0.25, 0.215), scale=20.0, rough=0.5, bump=0.0)
    kit.register("lamp", (0.015, 0.060, 0.020), (0.020, 0.075, 0.025), rough=0.3)
    kit.register("gasket", (0.008, 0.008, 0.008), (0.014, 0.014, 0.013), scale=8.0, rough=0.7)
    labels.tube(art("tube.png"))
    labels.keys(art("keys.png"), key_list())
    labels.badge(art("badge.png"), "MORAVA", "SVGA 15")
    labels.badge(art("badge2.png"), "MORAVA", "486 DX2")
    for name, rough in (("tube", 0.10), ("keys", 0.5), ("badge", 0.35), ("badge2", 0.35)):
        kit.register_image("l_" + name, art(name + ".png"), rough, 0.0)


def face_picture(kit, part, w, h, kind, m):
    tmp = bmesh.new()
    tmp.faces.new([tmp.verts.new((x * w / 2, y * h / 2, 0)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    kit._add_faces(part, tmp, m, kind, lambda f: [(l.vert.co.x / w + 0.5, l.vert.co.y / h + 0.5) for l in f.loops], base_tint=(1, 1, 1, 1), recalc=False)


def monitor(kit, part, m, w=0.385, h=0.360, d=0.385, screen=(0.302, 0.228), lift=0.024):
    """15 inch tube monitor looking along +z; the middle of its front is the origin of m. Needs computer_kinds()."""
    sw, sh = screen
    c = lambda ww, hh, r, z, y=0.0: [p + Vector((0, y, 0)) for p in ring_rect(ww, hh, r, z, 7)]
    # front frame: a soft edge, a flat face, then a slope down to the glass
    shell(kit, part, [c(w * 0.95, h * 0.95, 0.018, -0.066), c(w, h, 0.020, -0.066), c(w, h, 0.020, -0.012), c(w - 0.004, h - 0.004, 0.019, -0.005), c(w - 0.013, h - 0.013, 0.016, 0.0),
                      c(sw + 0.036, sh + 0.036, 0.026, 0.0, lift), c(sw + 0.030, sh + 0.030, 0.025, -0.0025, lift), c(sw + 0.006, sh + 0.006, 0.020, -0.017, lift)], ["case"] * 7, m, "case")
    shell(kit, part, [c(sw + 0.006, sh + 0.006, 0.020, -0.017, lift), c(sw + 0.001, sh + 0.001, 0.018, -0.0195, lift), c(sw - 0.008, sh - 0.008, 0.016, -0.0195, lift)], ["gasket"] * 2, m)
    kit.texel = 1.6
    tube_face(kit, part, sw, sh, 0.017, -0.0200, 0.014, m @ move(0, lift, 0))
    kit.texel = 1.0
    # housing behind a dark seam: straight, then falling in to the neck of the tube
    shell(kit, part, [c(w * 0.96, h * 0.96, 0.018, -0.072), c(w * 0.96, h * 0.96, 0.018, -0.064)], ["gasket"], m)
    shell(kit, part, [c(w * 0.52, h * 0.54, 0.016, -d, -0.018), c(w * 0.545, h * 0.565, 0.020, -d + 0.005, -0.018), c(w * 0.60, h * 0.62, 0.024, -d * 0.74, -0.016), c(w * 0.66, h * 0.68, 0.028, -d * 0.70, -0.014),
                      c(w * 0.925, h * 0.93, 0.030, -d * 0.36, -0.002), c(w * 0.975, h * 0.975, 0.020, -d * 0.31), c(w * 0.985, h * 0.985, 0.019, -0.076), c(w * 0.975, h * 0.975, 0.018, -0.0705)], ["case"] * 7, m, "case")
    # cooling slots: in rows over the slope on top, and down both cheeks
    top0, top1 = Vector((0, h * 0.465 - 0.002, -d * 0.36)), Vector((0, h * 0.34 - 0.014, -d * 0.70))
    way = (top1 - top0).normalized()
    lean = math.atan2(top0.y - top1.y, top0.z - top1.z)
    for k in range(11):
        p = top0 + way * (0.016 + 0.0092 * k)
        for x in (-0.072, 0.0, 0.072):
            slab(kit, part, (0.062, 0.0016, 0.0044), (0, 0.0002, 0), "gasket", 0.0005, m @ move(x * (1 - 0.018 * k), p.y, p.z) @ Matrix.Rotation(-lean, 4, "X"), 1)
    for s in (-1, 1):
        for k in range(7):
            slab(kit, part, (0.0016, 0.060, 0.0036), (s * (w * (0.4922 - 0.0008 * k) - 0.0006), -0.012, -0.0815 - 0.0052 * k), "gasket", 0.0005, m, 1)
    # under the glass: a tray of little buttons, the maker's plate, the power key with its lamp
    y = -h / 2 + 0.030
    prism(kit, part, rounded(0.118, 0.0135, 0.004, 3), 0.0016, m @ move(0.030, y, 0.0002), "cover", 0.0005, 1)
    for k in range(5):
        prism(kit, part, rounded(0.0165, 0.0075, 0.002, 3), 0.0040, m @ move(-0.014 + 0.022 * k, y, 0.0018), "case", 0.0007, 2)
    prism(kit, part, rounded(0.0240, 0.0150, 0.0045, 4), 0.0050, m @ move(w * 0.365, y, 0.0012), "case", 0.0012, 2)
    prism(kit, part, rounded(0.0265, 0.0175, 0.0055, 4), 0.0010, m @ move(w * 0.365, y, 0.0002), "gasket", 0.0003, 1)
    slab(kit, part, (0.0070, 0.0026, 0.0016), (w * 0.365 - 0.024, y, 0.0006), "lamp", 0.0005, m, 1)
    kit.texel = 2.2
    face_picture(kit, part, 0.062, 0.0165, "l_badge", m @ move(-w * 0.325, y, 0.0013))
    kit.texel = 1.0
    prism(kit, part, rounded(0.064, 0.0182, 0.0025, 2), 0.0010, m @ move(-w * 0.325, y, 0.0005), "gasket", 0.0003, 1)
    # swivel foot
    base = -h / 2
    flat = m @ move(0, base - 0.040, -d * 0.42) @ turn(-90, "X")
    prism(kit, part, rounded(0.250, 0.225, 0.040, 7), 0.010, flat @ move(0, 0, 0.005), "case", 0.004, 3)
    kit.lathe(part, (0, 0, 0), [(0.112, -0.031), (0.106, -0.026), (0.078, -0.016), (0.072, -0.004), (0.072, 0.010)], "case", 36, matrix=m @ move(0, base, -d * 0.42))


def tube_face(kit, part, w, h, r, z, bulge, m):
    """The bulging glass with round corners, its picture laid over it once."""
    tmp = bmesh.new()
    up = lambda x, y: z + bulge * (1 - 0.62 * (2 * x / w) ** 2 - 0.38 * (2 * y / h) ** 2)
    corner = rounded(w, h, r, 7)
    outline = []
    for a, b in zip(corner, corner[1:] + corner[:1]):   # points along the straight sides too, or the glass shows creases
        steps = max(1, round(math.dist(a, b) / 0.018))
        outline += [(a[0] + (b[0] - a[0]) * k / steps, a[1] + (b[1] - a[1]) * k / steps) for k in range(steps)]
    rings = [[tmp.verts.new((x * k, y * k, up(x * k, y * k))) for x, y in outline] for k in (1.0, 0.93, 0.80, 0.62, 0.42, 0.20)]
    n = len(outline)
    for a, b in zip(rings, rings[1:]):
        for j in range(n):
            tmp.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
    mid = tmp.verts.new((0, 0, up(0, 0)))
    for j in range(n):
        tmp.faces.new((rings[-1][j], rings[-1][(j + 1) % n], mid))
    kit.soft = True
    kit._add_faces(part, tmp, m, "l_tube", lambda f: [(l.vert.co.x / w + 0.5, l.vert.co.y / h + 0.5) for l in f.loops], base_tint=(1, 1, 1, 1), recalc=False, flat_fn=lambda f: [(l.vert.co.x, l.vert.co.y) for l in f.loops])
    kit.soft = False


def desktop(kit, part, m, w=0.415, h=0.110, d=0.400):
    """Lying computer case. m: middle of its foot print on the table, front towards +z. Needs computer_kinds()."""
    f = d / 2
    for sx in (-1, 1):
        for sz in (-1, 1):
            kit.lathe(part, m @ Vector((sx * (w / 2 - 0.04), 0, sz * (f - 0.05))), [(0.0, 0.0), (0.011, 0.0), (0.012, 0.007), (0.0, 0.007)], "gasket", 14)
    mid = 0.006 + h / 2
    slab(kit, part, (w - 0.006, h - 0.004, d - 0.026), (0, mid, -0.013), "cover", 0.0025, m)
    slab(kit, part, (w - 0.012, h - 0.010, 0.010), (0, mid, f - 0.027), "gasket", 0.001, m)
    slab(kit, part, (w, h, 0.024), (0, mid, f - 0.012), "case", 0.006, m, 4)
    for s in (-1, 1):  # slots and the seam screws of the lid
        for k in range(12):
            slab(kit, part, (0.0014, 0.040, 0.0040), (s * (w / 2 - 0.003), mid + 0.004, 0.06 - 0.011 * k), "gasket", 0.0004, m, 1)
    # drives on the right
    bx, bw = w / 2 - 0.096, 0.154
    for k, y in enumerate((mid + 0.0245, mid - 0.0205)):
        slab(kit, part, (bw + 0.003, 0.0430, 0.0016), (bx, y, f - 0.0001), "gasket", 0.0006, m, 1)
        slab(kit, part, (bw, 0.0405, 0.0050), (bx, y, f + 0.0006), "case", 0.0016, m, 2)
    y = mid + 0.0245   # disc drive: tray, slot, buttons, headphone hole
    slab(kit, part, (0.136, 0.0150, 0.0014), (bx, y + 0.0080, f + 0.0032), "gasket", 0.0005, m, 1)
    slab(kit, part, (0.1335, 0.0128, 0.0026), (bx, y + 0.0080, f + 0.0034), "case", 0.0010, m, 2)
    slab(kit, part, (0.0135, 0.0060, 0.0036), (bx + 0.060, y - 0.0100, f + 0.0034), "key", 0.0010, m)
    slab(kit, part, (0.0045, 0.0022, 0.0010), (bx + 0.045, y - 0.0100, f + 0.0034), "lamp", 0.0003, m, 1)
    kit.lathe(part, (0, 0, 0), [(0.0042, 0.0), (0.0042, 0.0012), (0.0024, 0.0012), (0.0020, -0.0006), (0.0, -0.0006)], ["case", "case", "gasket", "gasket"], 16, matrix=m @ move(bx - 0.060, y - 0.0100, f + 0.0030) @ turn(90, "X"))
    kit.lathe(part, (0, 0, 0), [(0.0058, 0.0), (0.0058, 0.0016), (0.0048, 0.0022), (0.0, 0.0022)], "gasket", 18, matrix=m @ move(bx - 0.044, y - 0.0100, f + 0.0028) @ turn(90, "X"))
    # floppy drive left of them
    fx = bx - bw / 2 - 0.064
    slab(kit, part, (0.1050, 0.0285, 0.0016), (fx, mid + 0.0290, f - 0.0001), "gasket", 0.0006, m, 1)
    slab(kit, part, (0.1030, 0.0265, 0.0044), (fx, mid + 0.0290, f + 0.0004), "case", 0.0014, m, 2)
    slab(kit, part, (0.0930, 0.0050, 0.0012), (fx, mid + 0.0345, f + 0.0024), "gasket", 0.0005, m, 1)
    slab(kit, part, (0.0300, 0.0100, 0.0012), (fx, mid + 0.0340, f + 0.0024), "gasket", 0.0005, m, 1)
    slab(kit, part, (0.0140, 0.0050, 0.0042), (fx + 0.036, mid + 0.0225, f + 0.0028), "key", 0.0010, m)
    slab(kit, part, (0.0045, 0.0022, 0.0010), (fx - 0.038, mid + 0.0225, f + 0.0028), "lamp", 0.0003, m, 1)
    # below it the switches, lamps and the plate
    kit.lathe(part, (0, 0, 0), [(0.0150, 0.0), (0.0150, 0.0016), (0.0130, 0.0018), (0.0130, 0.0006), (0.0120, 0.0006), (0.0118, 0.0044), (0.0102, 0.0054), (0.0, 0.0048)], ["case", "case", "gasket", "gasket", "key", "key", "key"], 30, matrix=m @ move(fx + 0.034, mid - 0.0190, f - 0.0002) @ turn(90, "X"))
    for k, x in enumerate((0.006, -0.010)):
        prism(kit, part, rounded(0.0105, 0.0070, 0.0020, 3), 0.0034, m @ move(fx + x, mid - 0.0250, f + 0.0010), "key2", 0.0008, 2)
    for k, x in enumerate((0.006, -0.010)):
        slab(kit, part, (0.0060, 0.0026, 0.0012), (fx + x, mid - 0.0140, f + 0.0004), "lamp", 0.0004, m, 1)
    prism(kit, part, rounded(0.0660, 0.0195, 0.0025, 2), 0.0010, m @ move(-w / 2 + 0.046, mid - 0.0200, f + 0.0003), "gasket", 0.0003, 1)
    kit.texel = 2.2
    face_picture(kit, part, 0.0640, 0.0170, "l_badge2", m @ move(-w / 2 + 0.046, mid - 0.0200, f + 0.0011))
    kit.texel = 1.0
    for k in range(6):   # air slots over the plate
        slab(kit, part, (0.0640, 0.0026, 0.0016), (-w / 2 + 0.046, mid + 0.0100 + 0.0062 * k, f - 0.0002), "gasket", 0.0006, m, 1)


def key_list():
    """Every key as (x, z, width, kind, what is printed on it), in key widths."""
    rows = [["`", *"1234567890-=", "Back"], ["Tab", *"QWERTYUIOP[]", "\\"], ["Caps", *"ASDFGHJKL;'", "Enter"], ["Shift", *"ZXCVBNM,./", "Shift"], ["Ctrl", "", "Alt", "", "Alt", "", "Ctrl"]]
    sizes = [[1] * 13 + [2], [1.5] + [1] * 12 + [1.5], [1.75] + [1] * 11 + [2.25], [2.25] + [1] * 10 + [2.75], [1.5, 1, 1.5, 7, 1.5, 1, 1.5]]
    pad = [["Num", "/", "*", "-"], "789+", "456+", "123", ["0", None, ".", "Ent"]]
    out = []
    for r in range(5):
        z, x = -1.3 + r, -10.4
        for n, s in enumerate(sizes[r]):
            edge = n in (0, len(sizes[r]) - 1) or (r == 4 and n != 3)
            out.append((x + s / 2, z, s, "key2" if edge else "key", rows[r][n]))
            x += s
        for n in range(4):
            if r < 4 or n != 1:
                sign = pad[r][n] if n < len(pad[r]) else ""
                out.append((6.2 + n, z, 1, "key2" if n == 3 or (r == 0) else "key", sign or ""))
    for n in range(12):
        out.append((-9.9 + n * 1.12 + 0.4 * (n // 4), -2.75, 1, "key2", "F%d" % (n + 1)))
    return out


def keyboard(kit, part, m, w=0.43, d=0.155, rng=None):
    """Lies on y = 0 with its keys up and the space bar towards +z. Needs computer_kinds()."""
    side = [(-d / 2, 0.0), (d / 2, 0.0), (d / 2, 0.011), (d / 2 - 0.006, 0.014), (-d / 2 + 0.008, 0.030), (-d / 2, 0.028)]
    prism(kit, part, side, w, m @ turn(-90, "Y"), "case", 0.002, 2)
    slope = math.atan2(0.016, d - 0.014)
    bed_ = m @ move(0, 0.0225, 0) @ Matrix.Rotation(slope, 4, "X")
    pitch = (w - 0.03) / 21.5
    for a, b, za, zb in ((-10.5, 4.7, -1.9, 3.3), (5.6, 9.8, -1.9, 3.3), (-10.5, 4.5, -3.35, -2.15)):   # dark wells the keys sit in
        slab(kit, part, ((b - a) * pitch, 0.0012, (zb - za) * pitch), ((a + b) / 2 * pitch, 0.0006, (za + zb) / 2 * pitch), "gasket", 0.0003, bed_, 1)
    tops = bmesh.new()
    for x, z, wide, kind, _ in key_list():
        tmp = bmesh.new()
        a, b, hh = wide * pitch / 2 - 0.0008, pitch / 2 - 0.0008, 0.0080
        ring = lambda da, db, y, dz=0.0: [(x * pitch + sx * (a - da), y, z * pitch + sz * (b - db) + dz) for sx, sz in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
        rows = [[tmp.verts.new(p) for p in r] for r in (ring(0, 0, 0), ring(0.0017, 0.0018, hh - 0.0009, -0.0005), ring(0.0024, 0.0026, hh, -0.0006))]
        for r0, r1 in zip(rows, rows[1:]):
            for j in range(4):
                tmp.faces.new((r0[j], r0[(j + 1) % 4], r1[(j + 1) % 4], r1[j]))
        kit._add_faces(part, tmp, bed_, kind, lambda f: [(l.vert.co.x * 8, l.vert.co.z * 8) for l in f.loops], recalc=False)
        tops.faces.new([tops.verts.new(p) for p in ring(0.0024, 0.0026, hh, -0.0006)])
    kit.texel = 2.6
    kit._add_faces(part, tops, bed_, "l_keys", lambda f: [((l.vert.co.x / pitch + 11) / 22, 1 - (l.vert.co.z / pitch + 3.5) / 7) for l in f.loops], base_tint=(1, 1, 1, 1), recalc=False)
    kit.texel = 1.0
    for k in range(3):
        slab(kit, part, (0.004, 0.0012, 0.002), ((6.6 + 1.2 * k) * pitch, 0.0006, -2.6 * pitch), "lamp", 0.0004, bed_, 1)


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
