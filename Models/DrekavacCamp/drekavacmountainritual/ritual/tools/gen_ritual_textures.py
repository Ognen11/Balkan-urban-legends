# Textures for the ritual encounter (all <= 1K). Shapes follow the carvings modelled in
# scripts/blender/mr_pillars.py and mr_altar.py so the glow sits exactly in the cut grooves.
# Usage: python3 gen_ritual_textures.py <out_dir>
import sys, math, numpy as np
import cairocffi as cairo
from PIL import Image, ImageFilter

OUT = (sys.argv[1] if len(sys.argv) > 1 else '.') + '/'
rng = np.random.default_rng(7)


def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return s, c


def to_gray(s):
    w, h = s.get_width(), s.get_height()
    a = np.frombuffer(s.get_data(), np.uint8).reshape(h, s.get_stride() // 4, 4)[:, :w, :]
    return a[:, :, 3].astype(np.float32) / 255.0  # use alpha as the mask


def save_rgba(name, rgb, alpha):
    img = np.dstack([np.clip(rgb, 0, 1) * 255, np.clip(alpha, 0, 1)[..., None] * 255]).astype(np.uint8) if rgb.ndim == 3 else None
    Image.fromarray(img, 'RGBA').save(OUT + name)
    print(name, img.shape)


def save_gray_rgb(name, g):
    Image.fromarray((np.clip(g, 0, 1) * 255).astype(np.uint8)).convert('RGB').save(OUT + name)
    print(name, g.shape)


def blur(g, r):
    im = Image.fromarray((np.clip(g, 0, 1) * 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255.0


def noise_field(w, h, scale, seed):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    for octv in range(5):
        gw, gh = max(2, int(w / scale) + 2), max(2, int(h / scale) + 2)
        g = r.random((gh, gw)).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        out += np.asarray(im).astype(np.float32) / 255.0 * amp
        amp *= 0.5
        scale /= 2.0
    return out / out.max()


# ---------------------------------------------------------------- pillar symbol glow masks
def symbol_mask(name, size_m, centre_y, draw, groove=0.0):
    """size_m: decal width/height in metres; draw(ctx, to_px) paints the carved areas."""
    N = 512
    s, c = surface(N, N)
    px = N / size_m

    def P(x, y):  # pillar-local metres (x right, y up, relative to decal centre) -> pixels
        return (N / 2 + x * px, N / 2 - (y - centre_y) * px)

    c.set_source_rgba(1, 1, 1, 1)
    draw(c, P, px)
    m = to_gray(s)
    # glow lives in the groove floor: erode slightly so it never spills onto the face, then soften
    m = blur(m, 2.0)
    m = np.clip((m - 0.35) / 0.5, 0, 1)
    ember = noise_field(N, N, 64, hash(name) % 997)
    emission = m * (0.55 + 0.45 * ember)
    rgb = np.dstack([emission * 1.0, emission * 0.12, emission * 0.06])
    save_rgba(name + '_emission.png', rgb, np.ones_like(m))
    # albedo: soot darkening inside the grooves, alpha = mask (decal only touches the carving)
    alb = np.dstack([np.full_like(m, 0.09), np.full_like(m, 0.045), np.full_like(m, 0.035)])
    save_rgba(name + '_albedo.png', alb, m * 0.85)


def ellipse(c, P, px, cx, cy, rx, ry):
    c.save()
    x, y = P(cx, cy)
    c.translate(x, y)
    c.scale(rx * px, ry * px)
    c.arc(0, 0, 1, 0, 2 * math.pi)
    c.restore()


def eye(c, P, px):
    s = 1.25
    ellipse(c, P, px, 0, 2.75, 0.30 * s, 0.30 * s * 0.52)
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    ellipse(c, P, px, 0, 2.75, 0.25 * s, 0.25 * s * 0.42)
    c.fill()
    c.set_fill_rule(cairo.FILL_RULE_WINDING)
    ellipse(c, P, px, 0, 2.75, 0.11 * s, 0.11 * s)
    c.fill()


def rect(c, P, cx, cy, w, h, rot=0.0):
    c.save()
    x, y = P(cx, cy)
    c.translate(x, y)
    c.rotate(rot)
    x0, y0 = P(cx - w / 2, cy + h / 2)
    x1, y1 = P(cx + w / 2, cy - h / 2)
    ww, hh = x1 - x0, y1 - y0
    c.rectangle(-ww / 2, -hh / 2, ww, hh)
    c.restore()
    c.fill()


def hand(c, P, px):
    s, z = 1.45, 2.55
    rect(c, P, 0, z, 0.24 * s, 0.24 * s)
    for k, dx in enumerate([-0.09, -0.03, 0.03, 0.09]):
        h = (0.22 + 0.05 * (1 - abs(k - 1.5) / 1.5)) * s
        rect(c, P, dx * s, z + 0.22 * s, 0.045 * s, h)
    rect(c, P, 0.165 * s, z + 0.03 * s, 0.045 * s, 0.16 * s, math.radians(-42))


def heart(c, P, px):
    s, z = 1.15, 2.6
    for dx in (-0.075, 0.075):
        ellipse(c, P, px, dx * s, z + 0.05 * s, 0.105 * s, 0.105 * s)
        c.fill()
    c.move_to(*P(-0.175 * s, z + 0.03 * s))
    c.line_to(*P(0.175 * s, z + 0.03 * s))
    c.line_to(*P(0, z - 0.24 * s))
    c.close_path()
    c.fill()
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    ellipse(c, P, px, 0, z - 0.03 * s, 0.4 * s, 0.4 * s)
    ellipse(c, P, px, 0, z - 0.03 * s, 0.36 * s, 0.36 * s)
    c.fill()
    c.set_fill_rule(cairo.FILL_RULE_WINDING)


symbol_mask('rt_sym_eye', 0.9, 2.75, eye)
symbol_mask('rt_sym_hand', 0.9, 2.72, hand)
symbol_mask('rt_sym_heart', 1.05, 2.6, heart)


# ---------------------------------------------------------------- cross back engraving (Eye / Hand / Heart column)
def cross_back():
    N = 256
    s, c = surface(N, N)
    c.set_source_rgba(1, 1, 1, 1)
    c.set_line_width(7)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    # eye (top)
    c.save(); c.translate(128, 58); c.scale(34, 17); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore(); c.stroke()
    c.arc(128, 58, 7, 0, 2 * math.pi); c.fill()
    # hand (middle): palm + four fingers
    c.rectangle(112, 120, 32, 26); c.stroke()
    for k in range(4):
        x = 115 + k * 9
        c.move_to(x, 118); c.line_to(x, 98 + abs(k - 1.5) * 3); c.stroke()
    c.move_to(146, 134); c.line_to(158, 122); c.stroke()
    # heart (bottom) in a ring
    c.arc(128, 204, 30, 0, 2 * math.pi); c.stroke()
    c.move_to(128, 220); c.curve_to(98, 200, 108, 178, 128, 192); c.curve_to(148, 178, 158, 200, 128, 220); c.stroke()
    # a broken circle around everything, open at the bottom (the alchemist's mark)
    c.set_line_width(4)
    c.arc(128, 128, 120, math.radians(110), math.radians(70) + 2 * math.pi - math.radians(0))
    c.stroke()
    m = blur(to_gray(s), 1.2)
    # normal map from the engraved height (grooves are lower)
    hgt = 1.0 - m
    gy, gx = np.gradient(blur(hgt, 1.5) * 6.0)
    nrm = np.dstack([-gx, gy, np.ones_like(gx)])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    save_rgba('rt_cross_back_normal.png', nrm * 0.5 + 0.5, np.ones_like(m))
    alb = np.dstack([np.full_like(m, 0.07), np.full_like(m, 0.06), np.full_like(m, 0.05)])
    save_rgba('rt_cross_back_albedo.png', alb, m * 0.9)


cross_back()


# ---------------------------------------------------------------- floor blood channel (1024 x 128)
def channel():
    W, H = 1024, 128
    y = np.linspace(-1, 1, H)[:, None]
    wob = (noise_field(W, 1, 40, 3)[0] - 0.5) * 0.25
    width = 0.42 + 0.12 * (noise_field(W, 1, 90, 4)[0] - 0.5)
    d = np.abs(y - wob[None, :]) / width[None, :]
    core = np.clip(1.0 - d, 0, 1) ** 0.6
    edge = noise_field(W, H, 24, 5)
    alpha = np.clip(core * 1.6 - (1 - edge) * 0.55, 0, 1)
    # ends fade so the decal can be stretched/grown cleanly
    x = np.linspace(0, 1, W)[None, :]
    alpha *= np.clip(x / 0.04, 0, 1) * np.clip((1 - x) / 0.04, 0, 1)
    shade = 0.75 + 0.25 * noise_field(W, H, 16, 6)
    rgb = np.dstack([0.16 * shade, 0.012 * shade, 0.015 * shade])
    save_rgba('rt_blood_channel_albedo.png', rgb, alpha)
    emi = np.dstack([alpha * 0.9, alpha * 0.05, alpha * 0.04]) * (0.6 + 0.4 * edge[..., None])
    save_rgba('rt_blood_channel_emission.png', emi, np.ones_like(alpha))


channel()


# ---------------------------------------------------------------- smoke puff + ash flake sprites
def sprites():
    N = 256
    yy, xx = np.mgrid[-1:1:N * 1j, -1:1:N * 1j]
    r = np.sqrt(xx ** 2 + yy ** 2)
    n = noise_field(N, N, 40, 11)
    a = np.clip(1.0 - r, 0, 1) ** 1.6 * (0.55 + 0.6 * n)
    a = np.clip(a, 0, 1)
    rgb = np.dstack([np.full_like(a, 0.05), np.full_like(a, 0.045), np.full_like(a, 0.045)])
    save_rgba('rt_smoke_puff.png', rgb, a)
    N = 64
    s, c = surface(N, N)
    c.set_source_rgba(1, 1, 1, 1)
    c.move_to(10, 30); c.line_to(32, 8); c.line_to(55, 26); c.line_to(44, 54); c.line_to(18, 50); c.close_path(); c.fill()
    m = blur(to_gray(s), 1.0)
    rgb = np.dstack([np.full_like(m, 0.08), np.full_like(m, 0.075), np.full_like(m, 0.07)])
    save_rgba('rt_ash_flake.png', rgb, m)


sprites()
