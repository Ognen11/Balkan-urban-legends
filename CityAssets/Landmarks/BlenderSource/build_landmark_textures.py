"""Makes the worn surfaces of the motel and the restaurant in the Dancing Lady level.
Run: blender -b --factory-startup --python build_landmark_textures.py -- <repo root> <out folder> [names]
Every surface is cut from Poly Haven photo scans that are already in the project (CC0): the scans give
the grain, the flakes and the bricks, and this gives them the paint, damp, soot and moss of Ogi's pictures."""
import os, sys
import bpy
import numpy as np

ROOT, OUT, *ONLY = sys.argv[sys.argv.index('--') + 1:]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def load(path):
    img = bpy.data.images.load(os.path.join(ROOT, path))
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(h, w, 4)[::-1, :, :3].copy()


def save(name, rgb):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=rgb.shape[2] == 4)
    px = np.ones((h, w, 4), np.float32)
    px[..., :rgb.shape[2]] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(px[::-1].ravel())
    img.filepath_raw = os.path.join(OUT, name)
    img.file_format = 'JPEG' if name.endswith('jpg') else 'PNG'
    img.save(quality=93)
    if name.endswith('jpg'):
        plain_jpeg(img.filepath_raw)


def plain_jpeg(path):
    """Drops the notes and the colour profile Blender writes, which Godot cannot read."""
    data = open(path, 'rb').read()
    out, at = data[:2], 2
    while data[at + 1] != 0xDA:
        size = int.from_bytes(data[at + 2:at + 4], 'big') + 2
        if not 0xE1 <= data[at + 1] <= 0xEF:
            out += data[at:at + size]
        at += size
    open(path, 'wb').write(out + data[at:])


def lum(rgb):
    return rgb @ np.array([0.3, 0.59, 0.11], np.float32)


def grid(w, h, wide, tall):
    """Metres across and up from the floor for every pixel."""
    x = (np.arange(w, dtype=np.float32) + 0.5) / w * wide
    y = (h - np.arange(h, dtype=np.float32) - 0.5) / h * tall
    return np.meshgrid(x, y)


def scan(img, x, y, size):
    """The scan laid over the surface, `size` metres to a repeat."""
    h, w = img.shape[:2]
    u, v = x / size * w, -y / size * h
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    f, g = (u - i)[..., None], (v - j)[..., None]
    flat = img if img.ndim == 3 else img[..., None]
    a = flat[j % h, i % w] * (1 - f) + flat[j % h, (i + 1) % w] * f
    b = flat[(j + 1) % h, i % w] * (1 - f) + flat[(j + 1) % h, (i + 1) % w] * f
    out = a * (1 - g) + b * g
    return out if img.ndim == 3 else out[..., 0]


def noise(w, h, cx, cy, octaves=5, keep=0.5):
    """Tiling cloud, 0..1, stretched to use all of it."""
    out, amp = np.zeros((h, w), np.float32), 1.0
    for _ in range(octaves):
        g = rng.random((cy, cx)).astype(np.float32)
        s, t = np.arange(w) * cx / w, np.arange(h) * cy / h
        i, j = s.astype(int), t.astype(int)
        f, k = s - i, t - j
        f, k = f * f * (3 - 2 * f), k * k * (3 - 2 * k)
        a = g[np.ix_(j, i)] * (1 - f) + g[np.ix_(j, (i + 1) % cx)] * f
        b = g[np.ix_((j + 1) % cy, i)] * (1 - f) + g[np.ix_((j + 1) % cy, (i + 1) % cx)] * f
        out += amp * (a * (1 - k)[:, None] + b * k[:, None])
        amp, cx, cy = amp * keep, cx * 2, cy * 2
    low, high = np.percentile(out, [1, 99])
    return np.clip((out - low) / (high - low), 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    return a + (b - a) * (t[..., None] if np.ndim(t) == 2 and (a.ndim == 3 or b.ndim == 3 or a.shape == (3,)) else t)


def blur(a, r):
    for axis in (0, 1):
        k = np.ones(2 * r + 1, np.float32) / (2 * r + 1)
        n = a.shape[axis]
        pad = np.take(a, np.arange(-r, n + r) % n, axis)
        c = np.cumsum(np.insert(pad, 0, 0, axis).astype(np.float64), axis)
        a = ((np.take(c, np.arange(2 * r + 1, n + 2 * r + 1), axis) - np.take(c, np.arange(n), axis)) / (2 * r + 1)).astype(np.float32)
    return a


def normal(height, per_metre, depth=1.0):
    """height in metres, for Godot (green up)."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * per_metre * 0.5 * depth
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * per_metre * 0.5 * depth
    n = np.dstack([-dx, dy, np.ones_like(dx)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5


def put(name, color, height, per_metre, rough, depth=1.0, small_normal=True):
    n = normal(height, per_metre, depth)
    save(name + '_color.jpg', color)
    save(name + '_normal.jpg', n)
    save(name + '_rough.jpg', np.dstack([rough] * 3))
    print('MADE', name, color.shape, color.mean((0, 1)).round(3))


rgb = lambda *c: np.array(c, np.float32) / 255
PLASTER = load('Textures/walls/white_rough_plaster_diff_1k.jpg')
DAMAGED = load('Textures/walls/damaged_plaster_diff_2k.jpg')
DAMAGED_H = lum(load('Textures/walls/damaged_plaster_disp_2k.jpg'))
# Where the scan's white coat is still on, and the grain of the coat itself.
COAT = step(0.60, 0.72, lum(PLASTER))
GRAIN = lum(DAMAGED) / blur(lum(DAMAGED), 40)


def runs(w, h, wide, x, y):
    """Dirty water that has run down from the top."""
    thin = noise(w, 8, int(wide * 9), 1, 4)[:1].repeat(h, 0)
    broad = noise(w, 8, int(wide * 1.5), 1, 3)[:1].repeat(h, 0)
    reach = noise(w, 8, int(wide * 5), 1, 3)[:1].repeat(h, 0)
    return thin, broad, reach


def wall():
    """8 m of hall: ochre over an oxblood oil band, 3 m high."""
    w, h, wide, tall = 4096, 1536, 8.0, 3.0
    x, y = grid(w, h, wide, tall)
    broad, mid, fine = noise(w, h, 5, 2), noise(w, h, 18, 7), noise(w, h, 90, 34, 4)
    grain = scan(GRAIN, x, y, 2.0)
    thin, streak, reach = runs(w, h, wide, x, y)
    line = 1.37 + (mid - 0.5) * 0.008
    oil = step(line + 0.003, line - 0.003, y)
    ochre = mix(rgb(172, 128, 66), rgb(122, 92, 52), broad * 0.8)
    ochre = mix(ochre, rgb(150, 124, 82), step(0.5, 0.9, mid) * 0.5)
    red = mix(rgb(98, 27, 24), rgb(66, 19, 18), broad)
    color = mix(ochre, red, oil) * (0.62 + 0.38 * np.clip(grain, 0.4, 1.4))[..., None]
    color *= (0.86 + 0.28 * fine)[..., None]
    # Runs, longest under the ceiling
    fall = step(0.0, 1.0, (y - (2.9 - 2.2 * reach)) / 1.1)
    wet = fall * step(0.55, 0.9, thin * 0.6 + streak * 0.5)
    color *= mix(np.ones(3, np.float32), rgb(120, 88, 58), wet * 0.62)
    # Flakes: the scan's own shapes, gathered where the damp is and along the band
    chips = 1 - scan(COAT, x + 0.3, y, 1.6)
    spots = 1 - scan(COAT, x * 0.97 + 1.1, y + 0.7, 0.9)
    where = noise(w, h, 9, 3, 4)
    near = np.exp(-((y - 1.25) / 0.30) ** 2) * 0.14 + step(0.9, 0.1, y) * 0.10
    gone = chips * step(0.60, 0.66, where + near) + spots * step(0.74, 0.80, where * 0.8 + mid * 0.2 + near)
    gone = np.clip(gone, 0, 1)
    soft = blur(gone, 3)
    under = mix(rgb(158, 142, 118), rgb(112, 100, 84), mid) * (0.6 + 0.4 * grain)[..., None]
    old = step(0.55, 0.7, noise(w, h, 24, 9))
    under = mix(under, rgb(122, 128, 110) * grain[..., None], old * 0.35)
    lip = np.clip(soft - gone, 0, 1)
    color = mix(color, under, gone)
    color = mix(color, color * 1.35 + 0.05, np.clip(lip * 1.4, 0, 1) * (1 - gone))
    shadow = np.clip(np.roll(gone, 3, 0) - gone, 0, 1) + np.clip(gone - np.roll(gone, 4, 0), 0, 1)
    color *= (1 - 0.45 * np.clip(shadow, 0, 1))[..., None]
    # The brush line, hands, the mop and the dark corners
    color *= (1 - 0.55 * np.exp(-((y - line) / 0.006) ** 2) * (1 - gone))[..., None]
    color *= (0.55 + 0.45 * step(0.0, 0.5, y + (mid - 0.5) * 0.4))[..., None]
    color *= (0.68 + 0.32 * step(3.05, 2.45, y + (broad - 0.5) * 0.5))[..., None]
    height = (1 - gone) * 0.0022 + (grain - 1) * 0.0016 + (scan(DAMAGED_H, x, y, 2.0) - 0.5) * 0.003
    rough = mix(0.86, 0.42 + 0.22 * mid, oil * (1 - gone))
    put('wall', color, height, w / wide, rough)


def damp():
    """The same wall where the roof leaks: black mould and big losses."""
    w, h, wide, tall = 1024, 1024, 2.0, 2.0
    x, y = grid(w, h, wide, tall)
    cloud, mid = noise(w, h, 3, 3), noise(w, h, 16, 16)
    chips = 1 - scan(COAT, x + 0.9, y + 0.4, 1.3)
    middle = np.clip(1.25 - np.hypot((x - 1) * 1.9, (y - 1.35) * 0.95) * 1.15, 0, 1)
    mould = step(0.42, 0.72, middle * 0.75 + cloud * 0.35 + (mid - 0.5) * 0.4)
    color = mix(rgb(58, 54, 38), rgb(104, 88, 58), mid)
    color = mix(color, rgb(134, 118, 94), chips * step(0.4, 0.6, cloud))
    save('damp.png', np.dstack([color, mould * (0.45 + 0.4 * mid) * step(0, 0.25, np.minimum(np.minimum(x, 2 - x), np.minimum(y, 2 - y)))]))


def ceiling():
    w = h = 2048
    wide = 5.0
    x, y = grid(w, h, wide, wide)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 13, 13), noise(w, h, 70, 70, 4)
    grain = scan(GRAIN, x, y, 2.5)
    color = mix(rgb(150, 131, 106), rgb(108, 92, 72), broad) * (0.86 + 0.14 * grain)[..., None] * (0.92 + 0.16 * fine)[..., None]
    chips = 1 - scan(COAT, x, y, 2.5)
    where = noise(w, h, 5, 5, 4)
    gone = chips * step(0.52, 0.58, where)
    ring = step(0.40, 0.52, where) * (1 - step(0.55, 0.66, where))
    color *= mix(np.ones(3, np.float32), rgb(172, 132, 92), ring * 0.55)
    under = mix(rgb(66, 44, 30), rgb(38, 27, 20), mid) * (0.6 + 0.4 * grain)[..., None]
    soft = blur(gone, 5)
    color = mix(color, color * 1.25 + 0.05, np.clip(soft * 2.4, 0, 1) * (1 - gone) * 0.8)
    color = mix(color, under, gone)
    color *= (1 - 0.5 * np.clip(gone - np.roll(np.roll(gone, 5, 0), 3, 1), 0, 1))[..., None]
    height = (1 - gone) * 0.005 + np.clip(soft * 2, 0, 1) * (1 - gone) * 0.004 + (fine - 0.5) * 0.0012
    put('ceiling', color, height, w / wide, 0.92 * np.ones_like(broad))


def stucco():
    """8 m of street wall, 3 m high: cream render over brick, moss at the foot."""
    w, h, wide, tall = 4096, 1536, 8.0, 3.0
    x, y = grid(w, h, wide, tall)
    broad, mid, fine = noise(w, h, 5, 2), noise(w, h, 20, 8), noise(w, h, 90, 34, 4)
    raw = scan(DAMAGED, x + 0.4, y, 3.2)
    red = step(0.10, 0.22, raw[..., 0] - raw[..., 2])
    holes = red * step(0.50, 0.58, noise(w, h, 7, 3, 4) + step(1.2, 0.3, y) * 0.10)
    grain = scan(GRAIN, x, y, 2.0)
    color = mix(rgb(176, 156, 122), rgb(128, 112, 86), broad) * (0.45 + 0.55 * grain)[..., None] * (0.84 + 0.3 * fine)[..., None]
    chips = (1 - scan(COAT, x, y, 1.8)) * step(0.58, 0.64, noise(w, h, 10, 4, 4))
    color = mix(color, rgb(126, 112, 92) * grain[..., None], chips)
    color = mix(color, raw * rgb(205, 180, 165), holes)
    thin, streak, reach = runs(w, h, wide, x, y)
    wet = step(0.0, 1.0, (y - (2.9 - 2.6 * reach)) / 1.4) * step(0.5, 0.9, thin * 0.6 + streak * 0.5)
    color *= mix(np.ones(3, np.float32), rgb(98, 82, 64), wet * 0.6)
    moss = step(0.38, 0.62, step(0.75, 0.0, y) * 0.75 + (mid - 0.5) * 0.5 + (broad - 0.5) * 0.2)
    patchy = step(0.25, 0.7, fine * 0.5 + (2 - grain) * 0.35)
    color = mix(color, mix(rgb(70, 72, 40), rgb(40, 40, 26), fine), moss * patchy * 0.72)
    color *= (0.5 + 0.5 * step(-0.05, 0.6, y + (mid - 0.5) * 0.3))[..., None]
    edge = np.clip(np.roll(holes, 5, 0) - holes, 0, 1)
    color *= (1 - 0.5 * edge)[..., None]
    height = (1 - holes) * 0.010 + (1 - chips) * 0.002 + (scan(DAMAGED_H, x + 0.4, y, 3.2) - 0.5) * 0.010 + (grain - 1) * 0.003
    put('stucco', color, height, w / wide, 0.88 - 0.12 * moss)


def brick():
    raw = load('CityAssets/Textures/modular_factory_facade_brick_diff_4k.png')
    bump = load('CityAssets/Textures/modular_factory_facade_brick_nor_gl_4k.png')
    print('brick scan', raw.shape)
    w = h = 2048
    k = raw.shape[0] // 2048
    raw, bump = raw[::k, ::k], bump[::k, ::k]
    x, y = grid(w, h, 4.0, 4.0)
    broad, mid = noise(w, h, 4, 4), noise(w, h, 20, 20)
    l = lum(raw)
    mortar = step(0.42, 0.60, l) * step(0.50, 0.36, raw[..., 0] - raw[..., 2])
    color = l[..., None] * mix(rgb(222, 104, 82), rgb(168, 76, 64), broad) * 1.15 + 0.02
    color = mix(color, rgb(96, 84, 74) * (0.6 + l)[..., None], mortar)
    thin, streak, reach = runs(w, h, 4.0, x, y)
    lime = step(0.62, 0.95, streak * 0.7 + thin * 0.4) * step(0.35, 0.75, mid * 0.6 + reach * 0.5)
    color = mix(color, rgb(150, 136, 122) * (0.5 + l)[..., None], lime * 0.45)
    color *= (0.72 + 0.4 * mid)[..., None]
    save('brick_color.jpg', color)
    save('brick_normal.jpg', bump)
    save('brick_rough.jpg', np.dstack([0.85 - 0.15 * mid] * 3))
    print('MADE brick', color.mean((0, 1)))


def stone():
    """Cream cut stone round the motel's windows."""
    w = h = 1024
    x, y = grid(w, h, 2.0, 2.0)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 14, 14), noise(w, h, 80, 80, 3)
    grain = scan(GRAIN, x, y, 2.0)
    color = mix(rgb(186, 172, 142), rgb(136, 122, 98), broad) * (0.8 + 0.2 * grain)[..., None] * (0.86 + 0.28 * fine)[..., None]
    pits = 1 - scan(COAT, x, y, 1.0)
    color = mix(color, rgb(104, 92, 74), pits * step(0.5, 0.7, mid) * 0.8)
    color = mix(color, rgb(66, 64, 46), step(0.66, 0.95, broad * 0.5 + mid * 0.5) * 0.5)
    put('stone', color, (grain - 1) * 0.004 - pits * step(0.5, 0.7, mid) * 0.003, w / 2.0, 0.9 * np.ones_like(mid))


def tiles():
    """The hall's cement tiles, walked on for sixty years. 3.2 m, sixteen patterns to a repeat."""
    old = load('CityAssets/Interiors/hall_cement_tiles_color.png')
    bump = load('CityAssets/Interiors/hall_cement_tiles_normal.png')
    w = h = 2048
    x, y = grid(w, h, 3.2, 3.2)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 14, 14), noise(w, h, 90, 90, 4)
    grain = scan(GRAIN, x, y, 1.6)
    color = scan(old, x, y, 0.8)
    n = scan(bump, x, y, 0.8)
    rows = rng.random((8, 8)).astype(np.float32)
    each = rows[(np.floor(y / 0.4).astype(int)) % 8, (np.floor(x / 0.4).astype(int)) % 8]
    color = color * (0.80 + 0.3 * each)[..., None] * (0.55 + 0.45 * grain)[..., None]
    worn = step(0.45, 0.8, broad * 0.5 + mid * 0.5)
    color = mix(color, rgb(150, 136, 110) * grain[..., None], worn * 0.32)
    dirt = step(0.50, 0.85, fine * 0.35 + broad * 0.65)
    color = mix(color, rgb(58, 46, 34), dirt * 0.45)
    chips = (1 - scan(COAT, x, y, 1.1)) * step(0.62, 0.7, noise(w, h, 9, 9, 4))
    color = mix(color, rgb(110, 98, 80), chips * 0.6)
    save('tiles_color.jpg', color)
    save('tiles_normal.jpg', n)
    save('tiles_rough.jpg', np.dstack([np.clip(0.20 + 0.30 * mid + 0.35 * dirt + 0.08 * chips + 0.1 * (grain - 1), 0.12, 0.95)] * 3))
    print('MADE tiles', color.mean((0, 1)))


def paint(name, coat, coat2, wood, amount, size=1.0):
    """Painted joinery: flakes from the plaster scan, grain from the plank scan. Grain runs up."""
    planks = load('Textures/wood/raw_wooden_floor_01_diff_1k.jpg')
    w = h = 1024
    x, y = grid(w, h, size, size)
    g = scan(lum(planks), y * 1.0, x * 0.5, 1.0)
    g = g / blur(g, 60)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 12, 12), noise(w, h, 120, 6, 3)
    color = mix(coat, coat2, broad) * (0.86 + 0.16 * g + 0.1 * (fine - 0.5))[..., None]
    chips = 1 - scan(COAT, x * 1.6, y * 0.55, 0.7)
    where = noise(w, h, 7, 4, 4)
    gone = np.clip(chips * step(1 - amount, 1.08 - amount, where) + step(0.90, 0.94, fine * 0.8 + where * 0.25) * 0.7, 0, 1)
    under = np.asarray(wood) * (0.35 + 0.65 * g)[..., None]
    color = mix(color, under, gone)
    color *= (1 - 0.35 * np.clip(blur(gone, 2) - gone, 0, 1) * 2)[..., None]
    color *= (0.90 + 0.10 * step(0.9, 0.2, mid))[..., None]
    put(name, color, (1 - gone) * 0.0008 + (g - 1) * 0.0010, w / size, 0.55 + 0.3 * gone + 0.1 * mid)


def varnish(name, low, high, size=1.2):
    planks = load('Textures/wood/raw_wooden_floor_01_diff_1k.jpg')
    w = h = 1024
    x, y = grid(w, h, size, size)
    g = scan(lum(planks), y, x * 0.6, 1.2)
    g = np.clip(g / blur(g, 60), 0.3, 1.6)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 12, 12), noise(w, h, 140, 5, 3)
    color = mix(low, high, np.clip(g * 0.5 + fine * 0.3 - 0.1, 0, 1)) * (0.75 + 0.4 * broad)[..., None]
    worn = step(0.66, 0.9, mid * 0.6 + fine * 0.4)
    color = mix(color, high * 1.35, worn * 0.4)
    put(name, color, (g - 1) * 0.0010, w / size, 0.38 + 0.25 * mid + 0.2 * worn)


def gingham():
    linen = lum(load('Textures/cloth/rough_linen_diff_1k.jpg'))
    linen = linen / blur(linen, 40)
    bump = lum(load('Textures/cloth/rough_linen_arm_1k.jpg'))
    w = h = 1024
    x, y = grid(w, h, 0.64, 0.64)
    wave = lambda s: step(-0.06, 0.06, np.sin(s / 0.08 * 2 * np.pi))
    both = (wave(x) + wave(y)) / 2
    weave = scan(linen, x, y, 0.32)
    color = mix(rgb(196, 180, 152), rgb(132, 34, 32), both) * (0.5 + 0.5 * weave)[..., None]
    stain = noise(w, h, 3, 3)
    color = mix(color, rgb(110, 84, 54), step(0.6, 1.0, stain) * 0.35) * (0.85 + 0.2 * noise(w, h, 9, 9))[..., None]
    put('gingham', color, (weave - 1) * 0.0004, w / 0.64, 0.95 * np.ones_like(both))


def lace():
    """A curtain 0.8 m wide and 1.6 m high: plain net above, a border of flowers along the hem."""
    w, h = 1024, 2048
    x, y = grid(w, h, 0.8, 1.6)
    px = 1 / 1280
    net = np.maximum(step(0.25, 0.6, np.cos(x / 0.005 * 2 * np.pi)), step(0.25, 0.6, np.cos(y / 0.005 * 2 * np.pi)))
    solid = np.zeros_like(x)
    def flower(cx, cy, r, petals, turn=0.0):
        dx = (x - cx + 0.4) % 0.8 - 0.4
        dy = y - cy
        d, a = np.hypot(dx, dy), np.arctan2(dy, dx) + turn
        edge = r * (0.62 + 0.38 * np.abs(np.cos(a * petals / 2)))
        body = step(edge, edge - 3 * px, d)
        vein = step(0.0, 0.10, np.abs(np.sin(a * petals / 2)) - 0.12)
        eye = step(r * 0.30, r * 0.26, d) * step(r * 0.12, r * 0.16, d)
        return np.maximum(body * step(r * 0.34, r * 0.38, d) * vein, eye)
    for i in range(5):
        solid = np.maximum(solid, flower(0.08 + i * 0.16, 0.13, 0.066, 8))
        solid = np.maximum(solid, flower(0.16 + i * 0.16, 0.215, 0.034, 6, 0.3))
        solid = np.maximum(solid, flower(0.16 + i * 0.16, 0.065, 0.030, 6))
        for j in range(4):
            solid = np.maximum(solid, flower(0.08 + i * 0.16 + (0.08 if j % 2 else 0), 0.42 + j * 0.30, 0.022, 5))
    for line in (0.27, 0.285, 0.036):
        solid = np.maximum(solid, step(0.0035, 0.0025, np.abs(y - line)))
    hem = 0.012 + 0.024 * np.abs(np.sin(x / 0.08 * np.pi))
    solid = np.maximum(solid, step(0.005, 0.003, np.abs(y - 0.036 + hem)))
    alpha = np.maximum(solid * 0.95, 0.62 * net) * step(0.034 - hem, 0.037 - hem, y)
    tear = noise(w, h, 5, 9, 5)
    alpha *= 1 - step(0.93, 0.95, tear)
    color = mix(rgb(196, 182, 152), rgb(140, 118, 84), noise(w, h, 3, 5)) * (0.85 + 0.15 * solid)[..., None]
    save('lace.png', np.dstack([color, alpha]))


def kitchen():
    w = h = 1024
    x, y = grid(w, h, 1.2, 1.2)
    s = 0.15
    dx, dy = np.abs(x / s - np.round(x / s)) * s, np.abs(y / s - np.round(y / s)) * s
    gap = step(0.0032, 0.0018, np.minimum(dx, dy))
    each = rng.random((8, 8)).astype(np.float32)[np.floor(y / s).astype(int) % 8, np.floor(x / s).astype(int) % 8]
    broad, mid = noise(w, h, 3, 3), noise(w, h, 14, 14)
    color = mix(rgb(178, 180, 168), rgb(150, 150, 134), each * 0.6 + broad * 0.4)
    color = mix(color, rgb(110, 92, 62), step(0.55, 0.95, broad * 0.6 + mid * 0.4) * 0.6)
    lost = (each > 0.965).astype(np.float32)
    color = mix(color, rgb(112, 102, 88), lost)
    color = mix(color, rgb(62, 54, 44), gap)
    put('kitchen', color, -gap * 0.002 - lost * 0.006 + each * 0.0004, w / 1.2, np.clip(0.18 + 0.5 * mid * broad + 0.6 * gap + 0.6 * lost, 0, 0.95))


def enamel_range():
    """The stove's and the fridge's enamel: yellowed, greasy, knocked off to rusty iron in places."""
    w = h = 1024
    x, y = grid(w, h, 1, 1)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 13, 13), noise(w, h, 110, 110, 3)
    flakes = 1 - scan(COAT, x, y, 0.5)
    where = noise(w, h, 9, 9, 6, 0.62)
    knocked = np.maximum(flakes, step(.90, .97, where)) * step(0.76, 0.86, where)
    ring = np.clip(blur(knocked, 3) * 1.5, 0, 1)
    below = knocked.copy()  # rust washed down from every chip
    for d in (6, 13, 26, 50):
        below = np.maximum(below, np.roll(blur(below, 2), d, 0) * 0.85)
    grain = scan(GRAIN, x, y, 0.6)
    color = mix(rgb(186, 180, 158), rgb(158, 144, 108), step(0.35, 0.95, broad * 0.6 + mid * 0.4))
    color = mix(color, rgb(92, 66, 36), step(0.62, 0.95, mid * 0.5 + fine * 0.2 + broad * 0.3) * 0.55)
    color = mix(color, rgb(118, 62, 26), np.clip(below - knocked, 0, 1) * 0.45)
    color = mix(color, rgb(58, 34, 20), ring * 0.7)
    color = mix(color, mix(rgb(44, 30, 24), rgb(112, 54, 24), fine) * grain[..., None], knocked)
    put('range', color, (1 - ring) * 0.0007 + (fine - .5) * 0.00006, w, np.clip(0.20 + 0.30 * mid * broad + 0.12 * fine + 0.55 * ring, 0, 0.95))


def oldsteel():
    """Sheet steel: the plank scan's grain as rolling marks, with smears, burnt grease and a little rust."""
    planks = load('Textures/wood/raw_wooden_floor_01_diff_1k.jpg')
    w = h = 1024
    x, y = grid(w, h, .8, .8)
    g = scan(lum(planks), y * .25, x * .8, .8)
    g = np.clip(g / blur(g, 40), .4, 1.5)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 14, 14), noise(w, h, 120, 120, 3)
    pits = (1 - scan(COAT, x, y, .4)) * step(.62, .85, noise(w, h, 8, 8, 5))
    color = rgb(150, 150, 146) * (.72 + .22 * g + .10 * (mid - .5))[..., None]
    grease = step(.45, .95, broad * .55 + mid * .45)
    color = mix(color, rgb(84, 62, 36), grease * .7)
    color = mix(color, rgb(82, 46, 26) * (.6 + .8 * fine)[..., None], pits * .8)
    put('oldsteel', color, (g - 1) * .00015 - pits * .0002, w / .8, np.clip(.30 + .22 * mid + .22 * grease + .3 * pits + .08 * (g - 1), 0, .95))


def castiron():
    """Hob plates and pan feet: sand-cast grain, burnt black, rusting where the blacking has gone."""
    w = h = 512
    x, y = grid(w, h, .5, .5)
    grain = scan(lum(PLASTER), x, y, .25)
    grain = grain - blur(grain, 20)
    mid, fine = noise(w, h, 9, 9), noise(w, h, 90, 90, 3)
    rust = step(.60, .92, mid * .7 + fine * .3)
    color = mix(rgb(40, 37, 35) * (.7 + .6 * fine)[..., None], rgb(98, 50, 26) * (.6 + .7 * fine)[..., None], rust * .65)
    put('castiron', color, grain * .0016 + (fine - .5) * .0004, w / .5, np.clip(.50 + .2 * fine + .25 * rust, 0, .95))


def leather():
    w = h = 512
    broad, mid = noise(w, h, 3, 3), noise(w, h, 10, 10)
    crease = np.abs(noise(w, h, 18, 18, 4) - 0.5)
    crack = step(0.05, 0.0, crease) * step(0.45, 0.7, mid)
    color = mix(rgb(112, 28, 22), rgb(70, 18, 16), broad) * (0.75 + 0.35 * mid)[..., None]
    color = mix(color, rgb(134, 92, 66), crack * 0.55)
    put('leather', color, crease * 0.0025 - crack * 0.0008, w / 0.6, 0.34 + 0.3 * mid)


def wallpaper():
    """Room 01's pink diamonds, faded round the furniture and lifting at the seams."""
    w = h = 1024
    x, y = grid(w, h, 1.2, 1.2)
    broad, mid, fine = noise(w, h, 3, 3), noise(w, h, 12, 12), noise(w, h, 90, 90, 4)
    grain = scan(GRAIN, x, y, 1.2)
    a, b = (x / .15 + y / .20), (x / .15 - y / .20)
    da, db = np.abs(a - np.round(a)), np.abs(b - np.round(b))
    line = np.maximum(step(.055, .03, da), step(.055, .03, db))
    knot = step(.16, .12, np.hypot(da, db))
    ca, cb = np.abs(a % 1 - .5), np.abs(b % 1 - .5)
    bloom = step(.16, .13, np.hypot(ca, cb) * (1 + .3 * np.cos(6 * np.arctan2(a % 1 - .5, b % 1 - .5))))
    color = mix(rgb(150, 108, 116), rgb(116, 84, 92), broad)
    color = mix(color, rgb(196, 166, 158), np.clip(line + knot, 0, 1) * (.55 + .3 * mid))
    color = mix(color, rgb(176, 138, 138), bloom * .6)
    color = mix(color, rgb(128, 98, 70), step(.5, 1, broad * .5 + mid * .5) * .6) * (.8 + .2 * grain)[..., None] * (.9 + .2 * fine)[..., None]
    seam = np.exp(-((np.abs(x / .6 - np.round(x / .6)) * .6) / .003) ** 2)
    gone = (1 - scan(COAT, x, y, 1.2)) * step(.68, .74, noise(w, h, 5, 5))
    color = mix(color * (1 - .4 * seam)[..., None], rgb(126, 112, 92) * grain[..., None], gone)
    put('wallpaper', color, (1 - gone) * .0012 + seam * .001 + (grain - 1) * .001, w / 1.2, .9 * np.ones_like(mid))


def photo(name, source, kind):
    """Pictures on the walls: views of this game, printed long ago or painted."""
    raw = load(source)
    h, w = raw.shape[:2]
    n = 640
    iy, ix = np.meshgrid((np.arange(n * 2 // 3) * h * .86 / (n * 2 // 3) + h * .04).astype(int), (np.arange(n) * w * .8 / n + w * .1).astype(int), indexing='ij')
    raw = blur(raw, 2)[iy, ix]
    l = lum(raw)
    low, high = np.percentile(l, [2, 99])
    l = np.clip((l - low) / (high - low), 0, 1) ** .4
    # The night sky of the game becomes a pale evening one
    dark = step(.30, .06, blur(l, 3)) * step(.62, .40, np.linspace(0, 1, l.shape[0], dtype=np.float32))[:, None]
    l = l * (1 - dark) + (.55 + .3 * noise(l.shape[1], l.shape[0], 4, 3)) * dark
    dust = rng.random(l.shape).astype(np.float32)
    if kind == 'print':
        color = mix(rgb(38, 28, 18), rgb(206, 184, 140), l * .9 + dust * .08)
        edge = np.minimum(np.minimum(ix - ix.min(), ix.max() - ix) / w, np.minimum(iy - iy.min(), iy.max() - iy) / h)
        color = mix(rgb(196, 176, 138), color, step(.025, .03, edge))
    else:
        color = mix(raw * .35 + .65 * lum(raw)[..., None], raw, .3)
        color = np.clip((color - low) / (high - low), 0, 1) ** .4
        color = mix(blur(color, 3), rgb(208, 196, 158) * l[..., None], dark)
        color = np.floor(color * 14 + noise(n, n * 2 // 3, 60, 40, 2)[..., None]) / 14
        color = color * rgb(200, 172, 118) + rgb(26, 20, 12)
    save(name + '.jpg', color)


JOBS = {
    'wallpaper': wallpaper,
    'photo_a': lambda: photo('photo_a', 'CityAssets/Landmarks/BlenderSource/Pictures/photo_a.jpg', 'print'),
    'photo_b': lambda: photo('photo_b', 'CityAssets/Landmarks/BlenderSource/Pictures/photo_b.jpg', 'print'),
    'painting_a': lambda: photo('painting_a', 'CityAssets/Landmarks/BlenderSource/Pictures/painting_a.jpg', 'paint'),
    'painting_b': lambda: photo('painting_b', 'CityAssets/Landmarks/BlenderSource/Pictures/painting_b.jpg', 'paint'),
    'wall': wall, 'damp': damp, 'ceiling': ceiling, 'stucco': stucco, 'brick': brick, 'stone': stone, 'tiles': tiles,
    'cream': lambda: paint('cream', rgb(176, 160, 126), rgb(142, 126, 96), rgb(108, 74, 48), 0.36),
    'white': lambda: paint('white', rgb(172, 164, 142), rgb(136, 126, 104), rgb(98, 74, 52), 0.30),
    'brown': lambda: varnish('brown', rgb(34, 17, 10), rgb(98, 54, 30)),
    'walnut': lambda: varnish('walnut', rgb(40, 20, 11), rgb(122, 72, 40)),
    'gingham': gingham, 'lace': lace, 'kitchen': kitchen, 'leather': leather, 'range': enamel_range, 'oldsteel': oldsteel, 'castiron': castiron,
}
for job in ONLY or JOBS:
    JOBS[job]()
