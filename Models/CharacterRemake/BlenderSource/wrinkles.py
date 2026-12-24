"""Anatomical wrinkle and skin-relief fields, evaluated on the *unwarped* base-mesh
positions (so patterns stick to anatomy) and applied as displacement along normals
on the high-poly bake mesh. Values are in metres (negative = groove).
"""
import numpy as np

from body_warp import EYE_L, falloff, smoothstep


def _groove(s, width=0.18, sharp=2.0):
    """Periodic V-ish groove: 1 at the groove centre (s integer + 0.5), 0 between."""
    f = s - np.floor(s) - 0.5
    return np.exp(-(np.abs(f) / width) ** sharp)


class Noise3:
    """Cheap smooth 3D noise: sum of random plane waves."""

    def __init__(self, seed, freq, count=24):
        rng = np.random.default_rng(seed)
        d = rng.normal(size=(count, 3))
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        self.k = d * freq * rng.uniform(0.7, 1.3, (count, 1))
        self.phase = rng.uniform(0, 2 * np.pi, count)
        self.amp = 1.0 / np.sqrt(count)

    def __call__(self, p):
        return (np.sin(p @ self.k.T + self.phase) * self.amp).sum(1)


def _line_groove(co, a, b, width, depth):
    """Groove along segment a-b (soft ends)."""
    ab = b - a
    t = np.clip(((co - a) @ ab) / (ab @ ab), 0, 1)
    d = np.linalg.norm(co - (a + t[:, None] * ab), axis=1)
    ends = smoothstep(0.0, 0.15, t) * smoothstep(1.0, 0.75, t)
    return -depth * np.exp(-(d / width) ** 2) * ends


def _curve_groove(co, pts, width, depth):
    h = np.zeros(len(co))
    for i in range(len(pts) - 1):
        h = np.minimum(h, _line_groove(co, np.array(pts[i]), np.array(pts[i + 1]), width, depth))
    return h


def crone(co, age=1.0, seed=1, rough=0.0):
    """Heavy old-age wrinkles for Baba Roga."""
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    ax = np.abs(x)
    face = (y < -0.03) & (z > 1.40)
    head = z > 1.36
    n_lo = Noise3(seed, 60.0)
    n_md = Noise3(seed + 1, 180.0)
    n_hi = Noise3(seed + 2, 900.0, 40)
    h = np.zeros(len(co))
    n_br = Noise3(seed + 7, 120.0)
    breakup = smoothstep(-0.45, 0.25, n_br(co))  # lines fade in and out like real skin

    # forehead: wavy horizontal furrows
    s = (z - 1.552) / 0.0085 + 0.35 * np.sin(x * 55.0) + 0.6 * n_lo(co) + 0.3 * n_md(co)
    m = smoothstep(1.548, 1.556, z) * smoothstep(1.615, 1.600, z) * smoothstep(0.075, 0.05, ax) * face
    h -= 0.0011 * age * _groove(s, 0.16) * m * (0.7 + 0.3 * n_md(co))

    # glabella: two vertical frown lines
    for sx in (1, -1):
        h = np.minimum(h, _line_groove(co, np.array([sx * 0.006, -0.135, 1.538]), np.array([sx * 0.008, -0.130, 1.570]),
                                        0.0012, 0.0012 * age))

    for sx in (1, -1):
        eye = EYE_L * np.array([sx, 1, 1])
        outer = eye + np.array([sx * 0.022, 0.006, 0.000])
        # crow's feet: radial lines fanning from the outer corner
        d = co - outer
        ang = np.arctan2(d[:, 2], d[:, 0] * sx)
        r = np.sqrt(d[:, 0] ** 2 + d[:, 2] ** 2)
        s = ang / 0.20 + 0.8 * n_md(co)
        m = smoothstep(0.004, 0.009, r) * smoothstep(0.034, 0.020, r) * (np.abs(ang) < 1.3) * (d[:, 0] * sx > -0.003) * face
        h -= 0.0008 * age * _groove(s, 0.14) * m * breakup
        # under-eye bags: concentric arcs below the eye
        d2 = co - (eye + np.array([0, -0.004, 0.002]))
        r2 = np.sqrt((d2[:, 0] / 1.15) ** 2 + d2[:, 2] ** 2)
        below = d2[:, 2] < -0.004
        s2 = r2 / 0.0042 + 0.4 * n_md(co)
        m2 = smoothstep(0.012, 0.016, r2) * smoothstep(0.034, 0.024, r2) * below * face
        h -= 0.0005 * age * _groove(s2, 0.2) * m2 * breakup
        # bag bulge right under the lid
        h += 0.0012 * age * falloff(co, eye + np.array([0, -0.010, -0.016]), 0.012, (1.4, 1, 0.6)) * face

        # nasolabial fold (deep), marionette line
        h = np.minimum(h, _curve_groove(co, [(sx * 0.017, -0.148, 1.497), (sx * 0.027, -0.140, 1.480),
                                             (sx * 0.032, -0.132, 1.462)], 0.0028, 0.0026 * age))
        h = np.minimum(h, _curve_groove(co, [(sx * 0.027, -0.137, 1.464), (sx * 0.029, -0.131, 1.450),
                                             (sx * 0.028, -0.126, 1.437)], 0.0020, 0.0016 * age))
        # sagging cheek folds (diagonal)
        s3 = (z + 0.7 * ax) / 0.007 + 0.5 * n_lo(co)
        m3 = falloff(co, np.array([sx * 0.050, -0.110, 1.470]), 0.03, (1.0, 1.5, 1.4)) * face
        h -= 0.0006 * age * _groove(s3, 0.2) * m3 * breakup

        # temple veins (raised)
        vein = _curve_groove(co, [(sx * 0.062, -0.085, 1.565), (sx * 0.068, -0.075, 1.548),
                                  (sx * 0.066, -0.060, 1.530)], 0.0012, 1.0)
        h -= 0.0005 * vein * head

    # perioral vertical lines around the lips
    s = x / 0.0034 + 1.2 * n_md(co) + 0.8 * n_lo(co)
    m = smoothstep(0.030, 0.018, ax) * smoothstep(1.458, 1.463, z) * smoothstep(1.486, 1.478, z) * face
    m = m * smoothstep(-0.1, 0.5, n_lo(co) + 0.4 * n_md(co))  # only some lines, of uneven length
    lips = falloff(co, np.array([0, -0.150, 1.472]), 0.010, (2.4, 1, 0.55))
    h -= 0.00022 * age * _groove(s, 0.09) * m * (1 - lips)
    # dimpled chin
    h += 0.0004 * age * n_hi(co) * falloff(co, np.array([0, -0.145, 1.446]), 0.016) * face

    # neck: platysma cords and horizontal rings
    neck = smoothstep(1.34, 1.37, z) * smoothstep(1.45, 1.42, z) * (y < 0.0)
    s = (z - 1.36) / 0.011 + 0.5 * n_lo(co)
    h -= 0.0009 * age * _groove(s, 0.15) * neck
    for sx in (1, -1):
        h += 0.0012 * age * np.exp(-((x - sx * 0.018) / 0.004) ** 2) * neck

    # whole-body crepey skin and lumpy relief
    h += 0.00025 * age * n_md(co) + 0.00010 * age * n_hi(co)
    h += 0.0006 * age * n_lo(co) * head
    if rough:
        # rough, weather-beaten hide: coarse pitted texture, lumpy cheeks, warts and old scars
        n_pit = Noise3(seed + 11, 520.0, 48)
        n_lump = Noise3(seed + 12, 110.0)
        h += 0.00055 * rough * n_lump(co) * head
        h -= 0.00030 * rough * np.clip(n_pit(co) - 0.25, 0, None) * 4 * head
        rng = np.random.default_rng(seed + 20)
        # warts: defined in the face's front (x, z) plane so every chunk/mesh gets the same ones
        front = face & (co[:, 1] < -0.07)
        for _ in range(int(16 * rough)):
            cx, cz = rng.uniform(-0.06, 0.06), rng.uniform(1.43, 1.60)
            r = rng.uniform(0.0015, 0.0035)
            amp = rng.uniform(0.0012, 0.0026)
            h += amp * rough * np.exp(-((co[:, 0] - cx) ** 2 + (co[:, 2] - cz) ** 2) / r ** 2) * front
        # a ragged old scar across one cheek
        h -= 0.0008 * rough * np.exp(-(np.abs((co[:, 2] - 1.50) + 0.6 * (co[:, 0] + 0.05)) / 0.0012) ** 2) * \
            falloff(co, np.array([-0.05, -0.11, 1.50]), 0.02) * face
    return h


def ghost(co, seed=2):
    """Subtle relief for the Dancing Lady: tear troughs, faint lines, slightly dry lips."""
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    face = (y < -0.03) & (z > 1.40)
    n_md = Noise3(seed + 1, 180.0)
    n_hi = Noise3(seed + 2, 900.0, 40)
    h = np.zeros(len(co))
    for sx in (1, -1):
        eye = EYE_L * np.array([sx, 1, 1])
        h -= 0.0010 * falloff(co, eye + np.array([sx * 0.003, -0.008, -0.017]), 0.010, (1.6, 1, 0.5)) * face
        h = np.minimum(h, _curve_groove(co, [(sx * 0.017, -0.148, 1.497), (sx * 0.026, -0.140, 1.478),
                                             (sx * 0.030, -0.133, 1.463)], 0.0022, 0.0008))
    lips = falloff(co, np.array([0, -0.150, 1.472]), 0.010, (2.4, 1, 0.55))
    h -= 0.0002 * _groove(x / 0.0018 + n_md(co), 0.15) * lips
    h += 0.00008 * n_md(co) + 0.00004 * n_hi(co)
    return h
