"""Guardian stones (Eye, Hand, Heart): hand-cut frame and slabs.
Writes the textures (albedo, normal, ORM, groove mask) and raw mesh data that
build_guardian_meshes.gd turns into PR_MechFrame.res and PR_MechPanel_*.res.
usage: gen_guardian_stone.py <DrekavacCamp folder> <texture out> <mesh data out>
Heights are metres, images are 2000 px/m (frame) and 1500 px/m (slabs). Photo grain: Poly Haven, CC0."""
import sys, os, json
import numpy as np, cv2
SRC, TEX, RAW = sys.argv[1:4]
os.makedirs(TEX, exist_ok=True); os.makedirs(RAW, exist_ok=True)
PLASTER = cv2.imread(f'{SRC}/Ruins/modular_fort_01_plaster_diff_1k.png')[:, :, :3].astype(np.float32) / 255
TRIM = cv2.imread(f'{SRC}/Ruins/modular_fort_01_trim_diff_1k.png')[:, :, :3].astype(np.float32) / 255
ROCK = cv2.imread(f'{SRC}/drekavacoldbigruin/textures/mossy_rock/mossy_rock_diff_1k.jpg').astype(np.float32) / 255
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
blur = lambda a, s: cv2.GaussianBlur(a, (0, 0), s, borderType=cv2.BORDER_REFLECT)


def noise(rng, h, w, cell, octaves=4, gain=0.5):
    out = np.zeros((h, w), np.float32); amp = 1.0; tot = 0.0
    for _ in range(octaves):
        gh, gw = int(h / cell) + 4, int(w / cell) + 4
        g = rng.standard_normal((gh, gw)).astype(np.float32)
        big = cv2.resize(g, (int(gw * cell) + 1, int(gh * cell) + 1), interpolation=cv2.INTER_CUBIC)
        oy, ox = int(cell), int(cell)
        out += amp * big[oy:oy + h, ox:ox + w]; tot += amp * amp; amp *= gain; cell = max(1.5, cell / 2)
    return out / np.sqrt(tot) * 1.25


def noise1(rng, n, cell, octaves=3):
    return noise(rng, 8, n, cell, octaves)[4]


def strokes(rng, h, w, ppm, region, pitch, row, length, width, depth, angle, spread):
    """Stamps chisel strokes; returns depth cut (>0)."""
    cut = np.zeros((h, w), np.float32)
    L, W = w / ppm, h / ppm
    ca, sa = np.cos(np.radians(angle)), np.sin(np.radians(angle))
    diag = np.hypot(L, W)
    for r in np.arange(-diag, diag, row):
        for p in np.arange(-diag, diag, pitch):
            a = r + rng.normal(0, row * .13); b = p + rng.normal(0, pitch * .16)
            x = L / 2 + a * ca - b * sa; y = W / 2 + a * sa + b * ca
            if not (-.03 < x < L + .03 and -.03 < y < W + .03): continue
            th = np.radians(angle + rng.normal(0, spread)); l = length * rng.uniform(.65, 1.2) / 2; wd = width * rng.uniform(.7, 1.25)
            d = depth * rng.uniform(.45, 1.25); R = l + wd
            x0, x1 = max(0, int((x - R) * ppm)), min(w, int((x + R) * ppm) + 1)
            y0, y1 = max(0, int((y - R) * ppm)), min(h, int((y + R) * ppm) + 1)
            if x1 <= x0 or y1 <= y0: continue
            yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32); xx = xx / ppm - x; yy = yy / ppm - y
            u = xx * np.cos(th) + yy * np.sin(th); v = -xx * np.sin(th) + yy * np.cos(th)
            along = np.clip((u + l) / (2 * l), 0, 1)
            over = np.maximum(np.abs(u) - l, 0)
            prof = np.clip(1 - np.sqrt(v * v + over * over) / wd, 0, 1) * (.35 + .65 * along)   # deeper where the tool stops
            sub = cut[y0:y1, x0:x1]; np.maximum(sub, d * prof, out=sub)
    return cut * region


def crack(rng, h, w, ppm, start, angle, length, width=.0016, depth=.006, branch=True):
    m = np.full((h, w), 1e3, np.float32); img = np.zeros((h, w), np.uint8)
    def walk(p, a, n, th):
        for i in range(n):
            a += rng.normal(0, .33); q = (p[0] + np.cos(a) * .006, p[1] + np.sin(a) * .006)
            t = max(1, int(round(th * ppm * (1 - i / n) ** .6)))
            cv2.line(img, (int(p[0] * ppm), int(p[1] * ppm)), (int(q[0] * ppm), int(q[1] * ppm)), 255, t, cv2.LINE_AA)
            if branch and rng.random() < .05: walk(q, a + rng.choice([-1, 1]) * rng.uniform(.5, 1), n // 3, th * .6)
            a += (base - a) * .12; p = q
    base = np.radians(angle); walk(start, base, int(length / .006), width)
    c = img.astype(np.float32) / 255
    return depth * np.clip(blur(c, .8) * 1.1, 0, 1) + .0012 * np.clip(blur(c, .0035 * ppm) * 3, 0, 1), c


def edge_wear(rng, n, ppm, bevel, chips, size):
    """Width of the broken edge along one edge."""
    s = np.arange(n) / ppm
    c = bevel * (1 + .45 * noise1(rng, n, .03 * ppm, 4)) + .0012 * noise1(rng, n, .006 * ppm, 2)
    for _ in range(chips):
        p = rng.uniform(.02, n / ppm - .02); r = size * rng.uniform(.4, 1.3)
        c = np.maximum(c, r * .75 * np.sqrt(np.clip(1 - ((s - p) / r) ** 2, 0, 1)) * (1 + .13 * noise1(rng, n, .009 * ppm, 3)))
    return np.maximum(c, .0015).astype(np.float32)


def stone(seed, L, W, ppm, pad, edges, slab=False, cracks=(), groove=None, side=False):
    """One dressed face. Returns the height, colour and masks, image row 0 = +V edge."""
    rng = np.random.default_rng(seed)
    w, h = int(round(L * ppm)), int(round(W * ppm))
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32); xm, ym = (xx + .5) / ppm, (yy + .5) / ppm
    ht = .0011 * noise(rng, h, w, .11 * ppm, 3) + .00035 * noise(rng, h, w, .012 * ppm, 3)
    grain = noise(rng, h, w, 5, 3, .7); ht += .00009 * grain
    dist = np.minimum(np.minimum(xm, L - xm), np.minimum(ym, W - ym))
    margin_w = .034 if slab else .021
    wob = .0012 * noise(rng, h, w, .02 * ppm, 2)
    inner = np.zeros_like(ht) if side else ss(margin_w - .001, margin_w + .0015, dist + wob)
    worn = ss(-.25, 1.0, noise(rng, h, w, .075 * ppm, 4))        # where weather has eaten the tooling
    keep = 1 - .62 * worn
    if side:
        cut = strokes(rng, h, w, ppm, 1, .017, .0125, .013, .0052, .0013, 62, 14)
    elif slab:
        cut = strokes(rng, h, w, ppm, inner, .022, .0052, .024, .0027, .00095, 24, 5)
    else:
        cut = strokes(rng, h, w, ppm, inner, .030, .0082, .032, .0050, .0032, 58, 8)
    ht -= cut * keep
    if not side:                                                  # drafted margin: fine strokes square to the edge
        ex = np.minimum(xm, L - xm) < np.minimum(ym, W - ym)
        ph = noise(rng, h, w, .02 * ppm, 2) * .5
        saw = lambda t: np.abs(((t / .0042 + ph) % 1) - .5) * 2
        ht -= (1 - inner) * .0006 * keep * np.where(ex, saw(ym), saw(xm))
        ht += inner * (.0004 if slab else .0022)                  # the field stands proud of the margin
    # flaked skin, pits and pores
    fl = noise(rng, h, w, .05 * ppm, 5, .55); flake = ss(1.0, 1.10, fl) + .6 * ss(1.55, 1.63, fl)
    ht -= flake * (.0011 if slab else .0021)
    pits = np.zeros_like(ht)
    for _ in range(int(L * W * (1500 if slab else 3000))):
        px, py = rng.uniform(0, L), rng.uniform(0, W); r = min(.0065, .0011 * rng.pareto(2.6) + .0009)
        x0, x1 = max(0, int((px - 1.4 * r) * ppm)), min(w, int((px + 1.4 * r) * ppm) + 2); y0, y1 = max(0, int((py - 1.4 * r) * ppm)), min(h, int((py + 1.4 * r) * ppm) + 2)
        if x1 <= x0 or y1 <= y0: continue
        dd = np.hypot(xm[y0:y1, x0:x1] - px, (ym[y0:y1, x0:x1] - py) * rng.uniform(.75, 1.3)) / r
        sub = pits[y0:y1, x0:x1]; np.maximum(sub, r * .62 * np.clip(1 - dd * dd, 0, 1), out=sub)
    ht -= pits
    ck = np.zeros_like(ht)
    for st, an, ln in cracks:
        d, c = crack(rng, h, w, ppm, st, an, ln); ht -= d; ck = np.maximum(ck, c)
    gr = np.zeros_like(ht)
    if groove is not None:                                        # chiselled V groove with a broken lip
        sd, half = groove
        warp = .0008 * noise(rng, h, w, .016 * ppm, 2) + .00022 * noise(rng, h, w, .005 * ppm, 2)
        t = sd + warp
        gr = np.clip(t / half, 0, 1)
        facets = .0005 * np.abs(noise(rng, h, w, .010 * ppm, 2))
        ht -= .0072 * gr ** .8 + facets * (gr > 0)
        ht -= .0012 * ss(-.0045, 0, t) * (1 - ss(0, .001, t)) * ss(.2, .9, noise(rng, h, w, .016 * ppm, 2))
    # broken edges (45 degree cut shared half and half with the neighbouring face)
    ch = np.zeros_like(ht); rough = 1 + .22 * noise(rng, h, w, .008 * ppm, 3)
    for key, t, run in (('top', ym, xx), ('bottom', W - ym, xx), ('left', xm, yy), ('right', L - xm, yy)):
        if key in edges:
            c = edges[key][np.clip(run.astype(int), 0, len(edges[key]) - 1)]
            ch = np.maximum(ch, (c * rough - t) * .5)
    ch = np.maximum(ch, 0); base = ht.copy()
    ht = np.minimum(ht, -ch + .25 * ht + .0006 * noise(rng, h, w, .005 * ppm, 3) * (ch > 0))
    ht = ht.astype(np.float32)
    # ---- shading masks
    cav = sum(np.clip((blur(ht, s * ppm) - ht) / (s * .22), 0, 1.3) * k for s, k in ((.0012, .3), (.004, .45), (.012, .45)))
    cav = cav * (1 - .8 * ss(.0002, .0016, ch))
    ridge = np.clip((ht - blur(ht, .0028 * ppm)) / .00065, 0, 1)
    ao = np.clip(1 - .62 * cav, .16, 1)
    # ---- colour: macro stains from the fort trim photo, grain from the plaster and rock photos
    def tile(img, scale, ox, oy):
        big = cv2.resize(img, None, fx=scale, fy=scale, interpolation=cv2.INTER_CUBIC) if scale != 1 else img
        big = np.concatenate([np.concatenate([big, big[:, ::-1]], 1), np.concatenate([big[::-1], big[::-1, ::-1]], 1)], 0)
        iy = (np.arange(h) + oy) % big.shape[0]; ix = (np.arange(w) + ox) % big.shape[1]
        return big[iy][:, ix]
    macro = blur(tile(TRIM[790:1012], ppm / 1500, rng.integers(0, 1500), rng.integers(0, 60)), .003 * ppm)
    pl = tile(PLASTER[300:1000], ppm / 2000, rng.integers(0, 900), rng.integers(0, 600)); pg = pl.mean(2)
    rk = tile(ROCK, .7, rng.integers(0, 900), rng.integers(0, 600)).mean(2)
    det = (pg - blur(pg, .008 * ppm)) * 1.5 + (rk - blur(rk, .005 * ppm)) * .55 + .018 * grain
    lum = macro.mean(2, keepdims=True); tone = np.array([.325, .398, .445], np.float32)     # BGR, warm grey limestone
    col = tone * (.60 + .40 * lum / lum.mean()) * (macro / lum / (macro / lum).mean((0, 1))) ** .45
    col = col * (1 + .11 * noise(rng, h, w, .05 * ppm, 4))[..., None] * (1 + 1.05 * det)[..., None]
    mix = lambda a, b, m: a * (1 - m[..., None]) + np.array(b, np.float32) * m[..., None]
    fresh = np.clip(ss(.0004, .003, ch) + .55 * np.clip(flake, 0, 1), 0, 1) * ss(-.6, .7, noise(rng, h, w, .03 * ppm, 3))
    col = mix(col, [.345, .43, .485], .42 * fresh * (1 + det))
    rust = ss(.9, 2.0, noise(rng, h, w, .06 * ppm, 4)); col = mix(col, [.09, .19, .33], .22 * rust)
    lich = ss(.75, 1.0, noise(rng, h, w, .02 * ppm, 5, .62)) * ss(-.2, .8, noise(rng, h, w, .13 * ppm, 2)); col = mix(col, [.12, .145, .15], .42 * lich)
    pale = ss(1.25, 1.42, noise(rng, h, w, .012 * ppm, 4, .6)) * ss(.0, 1.1, noise(rng, h, w, .11 * ppm, 2)); col = mix(col, [.37, .45, .45], .5 * pale)
    col = mix(col, [.055, .085, .105], np.clip(.62 * cav + .75 * ck + .30 * gr, 0, .88))    # soil in the hollows
    col *= (1 + .32 * ridge * (1 - lich * .6))[..., None]
    rgh = np.clip(.86 + .07 * cav - .10 * ridge - .5 * det * .3, .6, 1)
    # ---- padded by reflection so the mip levels do not pick up the neighbour
    P = lambda a: cv2.copyMakeBorder(a, pad, pad, pad, pad, cv2.BORDER_REPLICATE)
    return dict(h=P(ht), col=P(np.clip(col, .015, .92)), ao=P(ao), r=P(rgh.astype(np.float32)), geo=ht, lift=base)


def normal(ht, ppm, k=1.0):
    ht = ht.astype(np.float32)
    gx = cv2.Sobel(ht, cv2.CV_32F, 1, 0, ksize=3, scale=1 / 8, borderType=cv2.BORDER_REPLICATE) * ppm * k
    gy = cv2.Sobel(ht, cv2.CV_32F, 0, 1, ksize=3, scale=1 / 8, borderType=cv2.BORDER_REPLICATE) * ppm * k
    n = np.dstack([-gx, gy, np.ones_like(gx)]); n /= np.linalg.norm(n, axis=2, keepdims=True)   # OpenGL: green up
    return n


def save(name, col, n, ao, r):
    u8 = lambda a: np.clip(a * 255 + .5, 0, 255).astype(np.uint8)
    cv2.imwrite(f'{TEX}/{name}_albedo.png', u8(col)); cv2.imwrite(f'{TEX}/{name}_normal.png', u8(n[:, :, ::-1] * .5 + .5))
    cv2.imwrite(f'{TEX}/{name}_orm.png', u8(np.dstack([np.zeros_like(ao), r, ao])))


class Mesh:
    def __init__(s): s.v, s.n, s.t, s.uv, s.i, s.c = [], [], [], [], [], 0
    def grid(s, P, N, T, UV):
        a, b = P.shape[:2]; q = np.arange(a * b).reshape(a, b) + s.c
        A, B, C, D = q[:-1, :-1], q[:-1, 1:], q[1:, 1:], q[1:, :-1]         # rows go down in V: clockwise = front in Godot
        s.v.append(P.reshape(-1, 3)); s.n.append(N.reshape(-1, 3)); s.t.append(T.reshape(-1, 3)); s.uv.append(UV.reshape(-1, 2))
        s.i.append(np.stack([A, B, C, A, C, D], -1).reshape(-1)); s.c += a * b
    def dump(s, name):
        d = [np.concatenate(x).astype(np.float32) for x in (s.v, s.n, s.t, s.uv)]; i = np.concatenate(s.i).astype(np.int32)
        with open(f'{RAW}/{name}.bin', 'wb') as f:
            np.array([len(d[0]), len(i)], np.int32).tofile(f); [x.tofile(f) for x in d]; i.tofile(f)
        print(name, len(d[0]), 'verts', len(i) // 3, 'tris', d[0].min(0), d[0].max(0))


def sample(a, u, v):
    h, w = a.shape; return cv2.remap(a, (u * w - .5).astype(np.float32), (v * h - .5).astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def block(mesh, face, edges, L, W, D, step, M, off, uv_front, uv_side, ppm, relief_blur):
    """Box with a displaced front. Local x = length, y = width, z = depth, front at z = 0. M: 3x3 local->world."""
    nx, ny, nz = max(2, round(L / step)), max(2, round(W / step)), 10
    xs, ys = np.linspace(0, 1, nx + 1), np.linspace(1, 0, ny + 1)          # first row = top
    zs = (np.linspace(0, 1, nz + 1) ** 1.6) * D
    U, V = np.meshgrid(xs, 1 - ys); H = sample(blur(face['geo'], relief_blur * ppm), U.astype(np.float32), V.astype(np.float32))
    at = lambda e, t: np.interp(t * (len(e) - 1), np.arange(len(e)), e) * .5
    ins_t, ins_b, ins_l, ins_r = at(edges['top'], xs), at(edges['bottom'], xs), at(edges['left'], 1 - ys), at(edges['right'], 1 - ys)
    X, Y = np.meshgrid(xs * L, ys * W); X = X.copy(); Y = Y.copy()
    H[0] = -ins_t; H[-1] = -ins_b; H[:, 0] = np.minimum(-ins_l, H[:, 0]); H[:, -1] = np.minimum(-ins_r, H[:, -1])
    Y[0] -= ins_t; Y[-1] += ins_b; X[:, 0] += ins_l; X[:, -1] -= ins_r
    def put(P, N, T, UV):
        c = np.array([L / 2, W / 2, 0]); mesh.grid((P - c) @ M.T + off, N @ M.T, T @ M.T, UV)
    F = np.dstack([X, Y, H]); k = np.ones(F.shape[:2] + (1,))
    put(F, k * [0, 0, 1.], k * [1., 0, 0], uv_front(U, V))
    # sides run back from the displaced rim, relaxing to the clean box
    def side(rim, outward, tangent, s, seed, flip):
        """rim (n,3) ordered so that tangent runs along it"""
        rng = np.random.default_rng(seed); n = len(rim)
        P = np.repeat(rim[None], nz + 1, 0).copy(); clean = rim.copy()
        ax = int(np.argmax(np.abs(outward))); clean[:, ax] = (L if ax == 0 else W) if outward[ax] > 0 else 0
        depth = zs[:, None]; rel = np.exp(-depth / .010)
        P[:, :, ax] = clean[None, :, ax] * (1 - rel) + rim[None, :, ax] * rel
        P[:, :, 2] = np.minimum(rim[None, :, 2] * np.exp(-depth / .02), 0) - depth
        bump = cv2.resize(rng.standard_normal((5, max(4, n // 5))).astype(np.float32), (n, nz + 1), interpolation=cv2.INTER_CUBIC) * .0011
        P[1:, :, ax] += (bump * outward[ax])[1:]
        du = np.gradient(P, axis=1); dz = np.gradient(P, axis=0); N = np.cross(du, dz); N /= np.linalg.norm(N, axis=2, keepdims=True) + 1e-12
        if (N @ outward).mean() < 0: N = -N
        T = du / (np.linalg.norm(du, axis=2, keepdims=True) + 1e-12); T -= N * (T * N).sum(2, keepdims=True); T /= np.linalg.norm(T, axis=2, keepdims=True)
        S = np.repeat(s[None], nz + 1, 0); Z = np.repeat(zs[:, None], n, 1)
        # viewed from outside with the front edge up: rows go back = down
        put(P, N, T, uv_side(S, Z, seed))
    side(F[-1], np.array([0, -1., 0]), None, xs * L, 1, 0)                                     # bottom, +x to the right, front up
    side(F[0][::-1], np.array([0, 1., 0]), None, (1 - xs[::-1]) * L, 2, 0)                     # top
    side(F[::-1, -1], np.array([1., 0, 0]), None, ys[::-1] * W, 3, 0)                          # right end
    side(F[:, 0], np.array([-1., 0, 0]), None, (1 - ys) * W, 4, 0)                             # left end


# ---------------------------------------------------------------- frame: lintel, sill, two jambs
PPM, S, ROW = 2000, 2048, 341
OUT, INN = .512, .3525; BW = OUT - INN; GAP = .0016
LEN = [2 * OUT, 2 * OUT, 2 * INN - 2 * GAP, 2 * INN - 2 * GAP]
A = dict(col=np.zeros((S, S, 3), np.float32), ao=np.ones((S, S), np.float32), r=np.ones((S, S), np.float32), n=np.dstack([np.zeros((S, S)), np.zeros((S, S)), np.ones((S, S))]).astype(np.float32))
A['col'][:] = [.2, .25, .29]
def place(f, row, col=0, ppm=PPM):
    n = normal(f['h'], ppm, .65 if row > 3 else 1.15); h, w = f['h'].shape; y, x = row * ROW, col
    h, w = min(h, S - y), min(w, S - x)
    for k, a in (('col', f['col']), ('ao', f['ao']), ('r', f['r']), ('n', n)): A[k][y:y + h, x:x + w] = a[:h, :w]
CR = [[((.33, .0), 78, .20), ((.86, .16), -120, .07)], [((.70, .16), -98, .12)], [((.20, .0), 62, .20)], [((.52, .16), -70, .19), ((.10, .0), 100, .05)]]
CH = [(6, 5), (5, 7), (4, 5), (5, 4)]
frame = Mesh(); fronts = []
PAD = 10
for b in range(4):
    # the two long strips fill the sheet edge to edge, so the padding eats into the stone by a hair
    L = LEN[b]; rng = np.random.default_rng(100 + b); n, m = int(round(L * PPM)), int(round(BW * PPM))
    e = dict(top=edge_wear(rng, n, PPM, .0042, CH[b][0], .021), bottom=edge_wear(rng, n, PPM, .0042, CH[b][1], .017),
             left=edge_wear(rng, m, PPM, .004, 1, .013), right=edge_wear(rng, m, PPM, .004, 1, .013))
    f = stone(200 + b, L, BW, PPM, PAD, e, cracks=CR[b])
    if L > 1: f['h'], f['col'], f['ao'], f['r'] = [a[:, PAD:-PAD] for a in (f['h'], f['col'], f['ao'], f['r'])]
    place(f, b); fronts.append((f, e))
    print('block', b, f['h'].shape)
for r in (4, 5):
    f = stone(300 + r, 1.024, .1605, PPM, PAD, {}, side=True); f = {k: (a[:, PAD:-PAD] if k in ('h', 'col', 'ao', 'r') else a) for k, a in f.items()}; place(f, r)
UVF = lambda b, L: (lambda U, V: np.dstack([(U * L * PPM + (0 if L > 1 else PAD)) / S, (b * ROW + PAD + V * BW * PPM) / S]))
def uv_side(b):
    def f(Sx, Z, k):
        row = 4 + (b + k) % 2; shift = 0 if Sx.max() > .75 else [.0, .31, .12, .24][(b * 2 + k) % 4]
        return np.dstack([np.clip((Sx + shift) * PPM / S, 0, 1), (row * ROW + PAD + np.clip(Z, 0, .1595) * PPM) / S])
    return f
R0 = np.eye(3); R90 = np.array([[0, -1., 0], [1, 0, 0], [0, 0, 1]])          # local x -> +Y, local y -> -X
c = (OUT + INN) / 2; rj = np.random.default_rng(5)
def tilt(M, a): ca, sa = np.cos(a), np.sin(a); return np.array([[ca, -sa, 0], [sa, ca, 0], [0, 0, 1]]) @ M
POS = [(R0, [0, c, .0805]), (R0, [0, -c, .0825]), (R90, [-c, 0, .0790]), (R90, [c, 0, .0812])]
for b, (M, o) in enumerate(POS):
    f, e = fronts[b]
    block(frame, f, e, LEN[b], BW, .158, .0068, tilt(M, rj.normal(0, .0012)), np.array(o) + [rj.normal(0, .0006), rj.normal(0, .0006), 0], UVF(b, LEN[b]), uv_side(b), PPM, .0022)
# mortar in the four joints and the plate behind the slab (side strip texture)
def quad(x0, x1, y0, y1, z, row, u0):
    X, Y = np.meshgrid(np.linspace(x0, x1, 9), np.linspace(y1, y0, 3)); k = np.ones(X.shape + (1,))
    frame.grid(np.dstack([X, Y, np.full_like(X, z)]), k * [0, 0, 1.], k * [1., 0, 0], np.dstack([(u0 + (X - x0)) * PPM / S, (row * ROW + 60 + (y1 - Y) * PPM * min(1, .12 / (y1 - y0))) / S]))
for sx in (-1, 1):
    for sy in (-1, 1): quad(sx * c - BW / 2 + .004, sx * c + BW / 2 - .004, sy * INN - .012, sy * INN + .012, .0705, 4, .4 + .2 * sx)
quad(-.37, .37, -.37, .37, -.07, 5, .1)
frame.dump('PR_MechFrame'); save('guardian_frame', A['col'], A['n'], A['ao'], A['r'])

# ---------------------------------------------------------------- slabs with the carved signs
HALF, PP = .3415, 1500
for k, sym in enumerate(('eye', 'hand', 'heart')):
    m = cv2.imread(f'{SRC}/drekavacoldbigruin/textures/generated/sym_{sym}_mask.png', 0)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)); Z = 1024
    PX = Z / (2 * HALF)
    big = blur(cv2.resize(m, (Z, Z), interpolation=cv2.INTER_CUBIC).astype(np.float32), 1.6) > 127
    ins = cv2.distanceTransform(big.astype(np.uint8), cv2.DIST_L2, 5); outs = cv2.distanceTransform(1 - big.astype(np.uint8), cv2.DIST_L2, 5)
    sd = np.where(big, ins - .5, .5 - outs).astype(np.float32); sd = blur(sd, 1.0) / PX
    half = np.percentile(ins[big], 97) / PX
    rng = np.random.default_rng(400 + k)
    e = {q: edge_wear(rng, Z, PX, .0035, 3, .014) for q in ('top', 'bottom', 'left', 'right')}
    cr = [[((.60, .0), 100, .17), ((.0, .52), 15, .10)], [((.62, .0), 98, .23), ((.05, .683), -70, .12)], [((.0, .16), 25, .16), ((.60, .683), -80, .13)]][k]
    f = stone(500 + k, 2 * HALF, 2 * HALF, PX, 0, e, slab=True, cracks=cr, groove=(sd, half))
    save(f'guardian_{sym}', f['col'], normal(f['h'], PX, 1.15), f['ao'], f['r'])
    cv2.imwrite(f'{TEX}/guardian_{sym}_mask.png', np.clip(ss(-.0008, .0022, sd) * 255, 0, 255).astype(np.uint8))
    p = Mesh()
    uvs = lambda Sx, Zd, kk: np.dstack([Sx / (2 * HALF), Zd / (2 * HALF)])
    block(p, f, e, 2 * HALF, 2 * HALF, .172, .0072, R0, np.array([0, 0, .0862]), lambda U, V: np.dstack([U, V]), uvs, PX, .0016)
    p.dump('PR_MechPanel_' + sym.capitalize())
