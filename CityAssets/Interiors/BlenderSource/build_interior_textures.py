"""Makes the tiling floor and wall-pattern pictures for the Dancing Lady's interiors.
Run: blender -b --factory-startup --python build_interior_textures.py -- <repo root> <out folder>
Everything is computed here, except the wood grain of the parquet, which is cut from Poly Haven's
wood_table_worn (CC0, already in Models/BabaRoga/Props/Wood)."""
import os, sys
import bpy
import numpy as np

ROOT, OUT = sys.argv[sys.argv.index('--') + 1:][:2]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(11)
N = 1024


def save(name, rgb):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h)
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(px[::-1].ravel())
    img.filepath_raw = os.path.join(OUT, name)
    img.file_format = 'JPEG' if name.endswith('jpg') else 'PNG'
    bpy.context.scene.render.image_settings.quality = 93
    img.save()


def load(path):
    img = bpy.data.images.load(os.path.join(ROOT, path))
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(h, w, 4)[::-1, :, :3]


def noise(n, cells, octaves=4):
    """Tiling value noise, 0..1."""
    out, amp, total = np.zeros((n, n), np.float32), 1.0, 0.0
    for _ in range(octaves):
        g = rng.random((cells, cells))
        t = np.arange(n) * cells / n
        i = t.astype(int)
        f = t - i
        f = f * f * (3 - 2 * f)
        j = (i + 1) % cells
        a = g[np.ix_(i, i)] * (1 - f)[None] + g[np.ix_(i, j)] * f[None]
        b = g[np.ix_(j, i)] * (1 - f)[None] + g[np.ix_(j, j)] * f[None]
        out += amp * (a * (1 - f)[:, None] + b * f[:, None])
        total += amp
        amp *= 0.5
        cells *= 2
    return out / total


def normal(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def worley(n, count):
    """Tiling nearest cell: distance to nearest, second nearest, and the cell's number."""
    pts = rng.random((count, 2)) * n
    side = max(1, int(np.sqrt(count) / 2.2))
    size = n / side
    d1 = np.full((n, n), 1e9, np.float32); d2 = d1.copy(); who = np.zeros((n, n), int)
    for by in range(side):
        for bx in range(side):
            y0, y1, x0, x1 = [int(round(v * size)) for v in (by, by + 1, bx, bx + 1)]
            c = np.array([(y0 + y1) / 2, (x0 + x1) / 2])
            rel = (pts - c + n / 2) % n - n / 2
            near = np.where((np.abs(rel) < size).all(1))[0]
            yy, xx = np.mgrid[y0:y1, x0:x1]
            d = np.sqrt((yy[..., None] - c[0] - rel[near, 0]) ** 2 + (xx[..., None] - c[1] - rel[near, 1]) ** 2)
            order = np.argpartition(d, 1, axis=2)
            a = np.take_along_axis(d, order[..., :1], 2)[..., 0]
            b = np.take_along_axis(d, order[..., 1:2], 2)[..., 0]
            d1[y0:y1, x0:x1], d2[y0:y1, x0:x1], who[y0:y1, x0:x1] = a, b, near[order[..., 0]]
    return d1, d2, who


def terrazzo():
    """Poured slabs of stone chips, 2 x 2 slabs of 40 cm."""
    paste = np.array([0.46, 0.44, 0.40]) * (0.86 + 0.28 * noise(N, 6, 6))[..., None]
    colour, height = paste, 0.5 * noise(N, 64, 2)
    chips = np.array([[0.78, 0.75, 0.68], [0.62, 0.58, 0.51], [0.20, 0.19, 0.18], [0.45, 0.24, 0.19], [0.70, 0.62, 0.48], [0.34, 0.37, 0.33]])
    for count, share in ((9000, 0.55), (2200, 0.50)):
        d1, d2, who = worley(N, count)
        kind = rng.choice(6, count, p=[0.36, 0.24, 0.12, 0.09, 0.13, 0.06])
        shade = rng.uniform(0.82, 1.12, count)
        real = rng.random(count) < share
        mask = smooth(0.8, 2.2, d2 - d1 - rng.uniform(0, 5, count)[who]) * real[who]
        colour = colour * (1 - mask[..., None]) + chips[kind[who]] * shade[who][..., None] * mask[..., None]
        height = height * (1 - mask) + 0.55 * mask
    half = N // 2
    yy, xx = np.mgrid[0:N, 0:N]
    slab = (yy // half) * 2 + xx // half
    colour = colour * np.array([0.93, 1.03, 1.0, 0.90])[slab][..., None]
    wob = (noise(N, 32, 3) - 0.5) * 3
    edge = np.minimum.reduce([yy % half, half - 1 - yy % half, xx % half, half - 1 - xx % half]) + wob
    joint = 1 - smooth(1.2, 3.2, edge)
    pits = smooth(0.70, 0.76, noise(N, 48, 3))
    dirt = smooth(0.42, 0.75, noise(N, 5, 6))
    colour = colour * (1 - 0.35 * dirt[..., None]) * (1 - 0.72 * joint[..., None]) * (1 - 0.5 * pits[..., None])
    save('hall_terrazzo_color.png', colour)
    save('hall_terrazzo_normal.png', normal(height - 1.6 * joint - 0.8 * pits, 0.55))
    return dirt


def cement_tiles():
    """Old patterned cement tiles, 4 x 4 of 20 cm, set in twos so that the ornament closes."""
    t = N // 4
    v = (np.arange(N) % t + 0.5) / t
    x, y = np.meshgrid(v, v)
    col = np.arange(N) // t
    cx, cy = np.meshgrid(col, col)
    x, y = np.where(cx % 2, 1 - x, x), np.where(cy % 2, 1 - y, y)   # mirrored neighbours
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    star = 0.50 + 0.13 * np.abs(np.cos(4 * a))
    far = np.hypot(1 - x, 1 - y)
    cream, red, grey, dark = [np.array(c) for c in ((0.62, 0.56, 0.45), (0.38, 0.17, 0.12), (0.36, 0.38, 0.37), (0.13, 0.13, 0.13))]
    bend = (noise(N, 40, 2) - 0.5) * 0.012
    img = np.broadcast_to(cream, (N, N, 3)).copy()
    def lay(mask, c):
        img[:] = img * (1 - mask[..., None]) + c * mask[..., None]
    lay(1 - smooth(0.0, 0.012, r - star + bend), red)
    lay(1 - smooth(0.0, 0.012, r - star * 0.72 + bend), cream)
    lay(1 - smooth(0.0, 0.012, r - star * 0.50 + bend), dark)
    lay(1 - smooth(0.0, 0.012, r - 0.13 + bend), cream)
    lay(1 - smooth(0.0, 0.012, far - 0.42 + bend), grey)
    lay(1 - smooth(0.0, 0.012, far - 0.30 + bend), cream)
    lay(1 - smooth(0.0, 0.012, far - 0.20 + bend), red)
    yy, xx = np.mgrid[0:N, 0:N]
    tile = (yy // t) * 4 + xx // t
    img *= rng.uniform(0.82, 1.08, 16)[tile][..., None]
    worn = smooth(0.45, 0.70, noise(N, 9, 6))
    img = img * (1 - 0.45 * worn[..., None]) + np.array([0.42, 0.40, 0.36]) * 0.45 * worn[..., None]
    img *= (0.88 + 0.24 * noise(N, 90, 3))[..., None]
    edge = np.minimum.reduce([yy % t, t - 1 - yy % t, xx % t, t - 1 - xx % t]) + (noise(N, 32, 3) - 0.5) * 4
    joint = 1 - smooth(0.8, 2.6, edge)
    corner = np.minimum(yy % t, t - 1 - yy % t) + np.minimum(xx % t, t - 1 - xx % t)
    chip = (1 - smooth(0, 5, corner - 34 * (noise(N, 14, 4) - 0.42) * 2)) * (rng.random(16) < 0.5)[tile]
    img = img * (1 - 0.75 * joint[..., None])
    img = img * (1 - chip[..., None]) + np.array([0.30, 0.28, 0.25]) * chip[..., None] * (0.7 + 0.6 * noise(N, 80, 2))[..., None]
    lift = rng.uniform(-0.25, 0.25, 16)[tile]
    save('hall_cement_tiles_color.png', img)
    save('hall_cement_tiles_normal.png', normal(lift + 0.25 * noise(N, 80, 3) - 1.8 * joint - 1.2 * chip, 0.55))


def parquet():
    """Herringbone, 20 x 20 board widths of 7 cm = 1.4 m."""
    size, n, cells = 2048, 5, 20
    grain = load('Models/BabaRoga/Props/Wood/wood_table_worn_diff_2k.jpg')
    lum = grain.mean(2)
    grain = grain / lum.mean() * 0.35 + lum[..., None] / lum.mean() * 0.65
    u = (np.arange(size) + 0.5) * cells / size
    x, y = np.meshgrid(u, u)
    i, j = x.astype(int), y.astype(int)
    k = (i - j) % (2 * n)
    flat = k < n
    along = np.where(flat, k + x - i, (k - n) + 1 - (y - j) if False else (k - n) + (y - j))
    # upright boards: k falls as j grows, so count from the far end
    along = np.where(flat, along, n - 1 - (k - n) + (y - j))
    across = np.where(flat, y - j, x - i)
    bi = np.where(flat, (i - k) % cells, i)
    bj = np.where(flat, j, (j - (n - 1 - (k - n))) % cells) + cells * (~flat)
    board = bj * cells + bi
    pick = rng.random((cells * cells * 2, 4))
    px = 110.0
    # the grain of wood_table_worn runs along v
    gv = (pick[board, 0] * 2048 + along * px).astype(int) % 2048
    gu = (pick[board, 1] * 2048 + across * px).astype(int) % 2048
    colour = grain[gv, gu]
    tone = np.array([0.36, 0.235, 0.135])
    shade = 0.68 + 0.55 * pick[board, 2]
    warm = 0.94 + 0.12 * pick[board, 3]
    colour = colour * tone * shade[..., None] * np.dstack([warm, np.ones_like(warm), 2 - warm])
    edge = np.minimum(np.minimum(across, 1 - across), np.minimum(along, n - along)) * size / cells
    edge = edge + (noise(size, 64, 2) - 0.5) * 2.0
    gap = 1 - smooth(0.6, 2.6, edge)
    worn = smooth(0.50, 0.68, noise(size, 5, 6))          # varnish walked off
    grey = colour.mean(2, keepdims=True) * np.array([1.12, 1.05, 0.95]) * 1.12
    colour = colour * (1 - 0.6 * worn[..., None]) + grey * 0.6 * worn[..., None]
    stain = smooth(0.60, 0.72, noise(size, 4, 6))
    colour *= (1 - 0.42 * stain[..., None]) * (1 - 0.85 * gap[..., None])
    scratch = noise(size, 256, 1)
    save('flat_parquet_color.png', colour)
    lift = (pick[board, 3] - 0.5) * 0.9
    save('flat_parquet_normal.png', normal(lift + lum[gv, gu] * 1.6 + 0.1 * scratch - 1.8 * gap, 0.9)[::1])


def wall_patterns():
    """Rubber-roller wall ornaments, one in each colour channel. Alpha-like masks, 1 = roller paint."""
    v = (np.arange(N) + 0.5) / N
    x, y = np.meshgrid(v, v)
    ink = 0.55 + 0.45 * smooth(0.36, 0.52, noise(N, 60, 3))     # patchy where the roller ran dry
    out = np.zeros((N, N, 3))

    def flower(cx, cy, r, petals, turn=0.0):
        dx, dy = (x - cx + 0.5) % 1 - 0.5, (y - cy + 0.5) % 1 - 0.5
        rr, a = np.hypot(dx, dy), np.arctan2(dy, dx) + turn
        rim = r * (0.62 + 0.38 * np.abs(np.cos(petals * a / 2)))
        body = 1 - smooth(-0.003, 0.003, rr - rim)
        vein = smooth(0.0, 0.006, np.abs(rr - rim * 0.72) - 0.004)
        return body * vein * smooth(0.0, 0.004, rr - r * 0.2) + (1 - smooth(-0.002, 0.002, rr - r * 0.13))

    def leaf(cx, cy, length, width, turn):
        dx, dy = (x - cx + 0.5) % 1 - 0.5, (y - cy + 0.5) % 1 - 0.5
        s, t = dx * np.cos(turn) + dy * np.sin(turn), -dx * np.sin(turn) + dy * np.cos(turn)
        w = width * np.sqrt(np.clip(1 - (2 * s / length) ** 2, 0, 1)) * (1 - 0.35 * s / length)
        return (1 - smooth(-0.002, 0.002, np.abs(t) - w)) * (np.abs(s) < length / 2) * smooth(0.0015, 0.004, np.abs(t))

    # 1: sprigs on a diagonal
    m = np.zeros((N, N))
    for cx, cy in ((0.25, 0.25), (0.75, 0.75)):
        m = np.maximum(m, flower(cx, cy, 0.105, 6))
        for s in (-1, 1):
            m = np.maximum(m, leaf(cx + s * 0.12, cy + 0.12, 0.15, 0.030, s * 0.7 if s > 0 else np.pi - 0.7))
            m = np.maximum(m, leaf(cx + s * 0.06, cy + 0.19, 0.10, 0.020, s * 1.1 if s > 0 else np.pi - 1.1))
        m = np.maximum(m, flower(cx + 0.25, cy - 0.02 + 0.02, 0.035, 5, 0.3))
        m = np.maximum(m, flower(cx - 0.25, cy, 0.035, 5, 0.3))
    out[..., 0] = m
    # 2: a climbing vine between fine stripes
    m = np.zeros((N, N))
    for c in (0.0, 0.5):
        d = np.abs((x - c + 0.5) % 1 - 0.5)
        m = np.maximum(m, 1 - smooth(0.0035, 0.0065, np.abs(d - 0.030)))
        m = np.maximum(m, 1 - smooth(0.0015, 0.0040, np.abs(d - 0.045)))
    for c, phase in ((0.25, 0.0), (0.75, np.pi)):
        wave = c + 0.060 * np.sin(2 * np.pi * y * 2 + phase)
        m = np.maximum(m, 1 - smooth(0.003, 0.006, np.abs(x - wave)))
        for q in range(8):
            yy = (q + 0.5) / 8
            xx = c + 0.060 * np.sin(2 * np.pi * yy * 2 + phase)
            s = 1 if q % 2 else -1
            m = np.maximum(m, leaf(xx + s * 0.050, yy - 0.02, 0.085, 0.020, -0.6 if s > 0 else np.pi + 0.6))
        for q in range(2):
            m = np.maximum(m, flower(c, (q + 0.5) / 2 + (0.25 if phase else 0), 0.045, 5))
    out[..., 1] = m
    # 3: lozenges with a small rosette
    fx, fy = (x * 4) % 1 - 0.5, (y * 4) % 1 - 0.5
    d = np.abs(np.abs(fx) + np.abs(fy) - 0.5)
    m = 1 - smooth(0.018, 0.034, d)
    m = np.maximum(m, (1 - smooth(0.008, 0.02, np.abs(np.abs(fx) + np.abs(fy) - 0.38))) * 0.8)
    rr, a = np.hypot(fx, fy), np.arctan2(fy, fx)
    m = np.maximum(m, 1 - smooth(-0.012, 0.012, rr - 0.17 * (0.55 + 0.45 * np.abs(np.cos(2 * a)))))
    out[..., 2] = m
    save('flat_roller_patterns.png', out * ink[..., None])


terrazzo(); cement_tiles(); parquet(); wall_patterns()
print('TEXTURES DONE')
