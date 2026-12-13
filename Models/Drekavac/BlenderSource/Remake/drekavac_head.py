"""Drekavac head, rebuilt from the head plates 01 (front) and 02 (left profile).

Local head frame (metres): origin at the eye midpoint E0, x = creature's left,
y = backward, z = up.  Plate mapping (0.00042 m per plate pixel):
  front plate: x = (px - 627) * s, z = (515 - py) * s
  side plate:  y = (px - 265) * s - 0.04, z = (545 - py) * s

build() returns (prims, extras) like drekavac_shape.build(); displace(points) adds
the skin wrinkles (forehead lines, rings round the eyes, cheek and neck cords).
BUST = True cuts the neck flat for the plate comparison renders.
"""
import math
import os
import numpy as np
from sdf_lib import (round_cone, sphere, ellipsoid, chain, custom, ear_shell, frame_from, norm, _v,
                     wave_noise)

E0 = np.array([0.0, -0.595, 2.335])
BUST = os.environ.get('DREK_BUST', '1') == '1'
NECK_CUT = -0.265


def H(x, y, z):
    return E0 + np.array([x, y, z], dtype=float)


def Hs(pts, s=1):
    return [H(s * p[0], p[1], p[2]) for p in pts]


def ear_edges(s):
    upper = [(0.100, 0.080, 0.098), (0.140, 0.180, 0.126), (0.178, 0.262, 0.145), (0.215, 0.315, 0.163)]
    lower = [(0.095, 0.050, -0.045), (0.110, 0.125, -0.032), (0.123, 0.185, -0.004), (0.165, 0.248, 0.045),
             (0.211, 0.311, 0.105)]
    return Hs(upper, s), Hs(lower, s)


EAR_ROOT = (0.097, 0.065, 0.025)
EAR_TIP = (0.253, 0.362, 0.176)


def build():
    P = []
    ex = {'claws': [], 'teeth': [], 'eyes': [], 'landmarks': {}}
    lm = ex['landmarks']

    # ---------------------------------------------------------------- cranium
    P.append(ellipsoid(H(0, 0.047, 0.072), [0.1, 0.14, 0.12], tag='head'))
    # Forehead sloping smoothly down into the brow.
    P.append(ellipsoid(H(0, -0.05, 0.055), [0.072, 0.042, 0.05], k=0.035, tag='head'))
    P.append(ellipsoid(H(0, 0.12, 0.088), [0.085, 0.09, 0.085], k=0.04, tag='head'))
    # Back of the skull flowing into the deep neck.
    P.append(ellipsoid(H(0, 0.12, 0.02), [0.06, 0.055, 0.08], k=0.05, tag='head'))
    for s in (-1, 1):
        # Temporal fossa just behind the orbit.
        # Temporal ridge lines from the brow back over the temple to the ear.
        P += chain(Hs([(0.075, -0.055, 0.05), (0.088, -0.03, 0.062), (0.094, 0.012, 0.055),
                       (0.096, 0.042, 0.022), (0.097, 0.05, -0.002)], s),
                   [0.0035, 0.004, 0.0038, 0.0035, 0.003], k=0.024, joint_k=0.018, tag='head')

    # ---------------------------------------------------------------- face skeleton
    # Mid-face mass behind the sockets and the nose.
    P.append(ellipsoid(H(0, -0.05, -0.03), [0.072, 0.045, 0.06], k=0.03, tag='head'))
    P.append(ellipsoid(H(0, -0.08, 0.018), [0.02, 0.014, 0.024], k=0.015, tag='head'))  # glabella
    for s in (-1, 1):
        # Heavy brow ridge sloping down toward the nose (angry look).
        P += chain(Hs([(0.012, -0.085, -0.003), (0.045, -0.082, 0.016), (0.078, -0.066, 0.034),
                       (0.094, -0.035, 0.026)], s), [0.012, 0.0145, 0.0125, 0.01], k=0.014, joint_k=0.01,
                   tag='head')
        # Lateral orbit rim down to the cheekbone.
        P.append(round_cone(H(s * 0.094, -0.035, 0.022), H(s * 0.095, -0.03, -0.022), 0.01, 0.011, k=0.01,
                            tag='head'))
        # Orbit floor -> cheekbone -> zygomatic arch back to the ear.
        P += chain(Hs([(0.028, -0.082, -0.03), (0.065, -0.073, -0.036), (0.094, -0.05, -0.033),
                       (0.099, 0.0, -0.026), (0.097, 0.045, -0.02)], s),
                   [0.009, 0.013, 0.012, 0.009, 0.007], k=0.024, joint_k=0.018, tag='head')
        # Nasal bone side bars around the aperture.
        P.append(round_cone(H(s * 0.017, -0.106, -0.028), H(s * 0.021, -0.104, -0.072), 0.0065, 0.007, k=0.008,
                            tag='head'))
    P.append(round_cone(H(0, -0.086, 0.0), H(0, -0.104, -0.026), 0.009, 0.008, k=0.01, tag='head'))
    # Thin septum splitting the nasal opening.
    P.append(round_cone(H(0, -0.104, -0.036), H(0, -0.1, -0.07), 0.0028, 0.0035, k=0.003, tag='head'))
    for s in (-1, 1):
        # Inner cheek / temporal muscle mass under the zygomatic arch.
        P.append(ellipsoid(H(s * 0.06, 0.02, -0.025), [0.025, 0.045, 0.03], k=0.03, tag='head'))

    # ---------------------------------------------------------------- upper jaw
    P.append(ellipsoid(H(0, -0.07, -0.066), [0.048, 0.038, 0.03], k=0.025, tag='head'))
    up_ridge = [(0.0, -0.1, -0.083), (0.02, -0.095, -0.082), (0.034, -0.075, -0.077), (0.042, -0.045, -0.072),
                (0.045, -0.015, -0.067)]
    lo_ridge = [(0.0, -0.074, -0.152), (0.017, -0.07, -0.15), (0.028, -0.058, -0.142), (0.034, -0.035, -0.13),
                (0.037, -0.01, -0.118)]
    for s in (-1, 1):
        P += chain(Hs(up_ridge, s), [0.011] * 5, k=0.012, joint_k=0.006, tag='gum')

    # ---------------------------------------------------------------- lower jaw (open)
    for s in (-1, 1):
        P += chain(Hs(lo_ridge, s), [0.011] * 5, k=0.012, joint_k=0.006, tag='gum')
        # Rolled lower lip below the lower teeth.
        P += chain(Hs([(0.0, -0.078, -0.162), (0.018, -0.074, -0.16), (0.03, -0.058, -0.151),
                       (0.036, -0.04, -0.138)], s), [0.0075, 0.007, 0.0065, 0.006], k=0.006, joint_k=0.004,
                   tag='head')
        # Mandible from the chin back and up to the hinge under the ear.
        P += chain(Hs([(0.01, -0.054, -0.184), (0.03, -0.045, -0.177), (0.044, -0.017, -0.16),
                       (0.054, 0.02, -0.136), (0.062, 0.048, -0.1), (0.07, 0.06, -0.058)], s),
                   [0.016, 0.015, 0.014, 0.014, 0.013, 0.012], k=0.02, joint_k=0.012, tag='head')
        # Skin stretched between the jaws behind the mouth corner.
        P.append(ellipsoid(H(s * 0.042, 0.012, -0.1), [0.014, 0.042, 0.044], k=0.02, tag='head'))
        # Masseter bulge behind the jaw (big lump in the side view).
        P.append(ellipsoid(H(s * 0.062, 0.06, -0.08), [0.016, 0.022, 0.04], k=0.025, tag='head'))
        # Ropey cheek cord from under the cheekbone down to the masseter.
        P += chain(Hs([(0.074, -0.015, -0.04), (0.068, 0.018, -0.075), (0.064, 0.052, -0.092)], s),
                   [0.0075, 0.008, 0.008], k=0.01, joint_k=0.006, tag='head')
        # Fold from the mouth corner down to the chin.
        P.append(round_cone(H(s * 0.046, -0.04, -0.12), H(s * 0.03, -0.06, -0.185), 0.006, 0.0055, k=0.008,
                            tag='head'))
    P.append(ellipsoid(H(0, -0.052, -0.184), [0.022, 0.016, 0.018], k=0.02, tag='head'))  # chin
    P.append(ellipsoid(H(0, -0.03, -0.152), [0.03, 0.042, 0.016], k=0.02, tag='head'))     # mouth floor

    # ---------------------------------------------------------------- neck
    if BUST:
        P.append(ellipsoid(H(0, 0.08, -0.15), [0.045, 0.065, 0.16], k=0.04, tag='neck'))
        P.append(ellipsoid(H(0, 0.1, -0.28), [0.055, 0.07, 0.035], k=0.05, tag='neck'))
        for s in (-1, 1):
            P += chain(Hs([(0.066, 0.085, -0.05), (0.042, 0.045, -0.18), (0.022, 0.03, -0.29)], s),
                       [0.013, 0.012, 0.014], k=0.02, joint_k=0.01, tag='neck')
    else:
        # On the body the neck runs back and down into the hunched shoulders.
        P.append(round_cone(H(0, 0.09, -0.07), H(0, 0.34, -0.105), 0.062, 0.084, k=0.045, tag='neck'))
        P.append(round_cone(H(0, 0.03, -0.145), H(0, 0.3, -0.175), 0.028, 0.045, k=0.04, tag='neck'))
        for s in (-1, 1):
            P += chain(Hs([(0.066, 0.085, -0.05), (0.05, 0.18, -0.12), (0.035, 0.34, -0.17)], s),
                       [0.012, 0.011, 0.013], k=0.015, joint_k=0.008, tag='neck')

    # ---------------------------------------------------------------- carving
    for s in (-1, 1):
        # Deep eye socket and the bowl the eyeball sits in.
        P.append(ellipsoid(H(s * 0.054, -0.047, -0.002), [0.027, 0.035, 0.024], op='sub', k=0.012, tag='socket'))
        P.append(sphere(H(s * 0.054, -0.026, -0.002), 0.02, op='sub', k=0.006, tag='socket'))
        # Hollow cheek under the cheekbone.
        P.append(ellipsoid(H(s * 0.078, -0.025, -0.068), [0.022, 0.038, 0.028], op='sub', k=0.012, tag='head'))
        # Under-jaw hollow into the throat.
        P.append(ellipsoid(H(s * 0.03, 0.03, -0.2), [0.03, 0.035, 0.04], op='sub', k=0.03, tag='neck'))
        # Nasal aperture: two slanted slits = inverted heart.
        P.append(ellipsoid(H(s * 0.009, -0.105, -0.05), [0.008, 0.026, 0.019],
                           rot=frame_from([1, 0, 0.3 * s], [0, 0, 1]), op='sub', k=0.004, tag='nose'))
    P.append(sphere(H(0, -0.088, -0.052), 0.011, op='sub', k=0.006, tag='nose'))
    for s in (-1, 1):
        # Side wall of the orbit so the socket does not open sideways.
        P.append(ellipsoid(H(s * 0.088, -0.003, -0.002), [0.011, 0.018, 0.03], k=0.012, tag='head'))

    # Open mouth: wedge between the upper and lower teeth rows, open at the front.
    def mouth_fn(p):
        q = p - E0
        y, z, x = q[:, 1], q[:, 2], q[:, 0]
        z_up = -0.091 + 0.21 * (y + 0.1)
        z_lo = -0.143 + 0.5 * (y + 0.077)
        d_up = z - z_up
        d_lo = z_lo - z
        wx = 0.031 * np.sqrt(np.clip(1 - ((y + 0.035) / 0.075) ** 2, 0, 1))
        d_x = np.abs(x) - wx
        d_back = y - 0.035
        return np.maximum(np.maximum(d_up, d_lo), np.maximum(d_x, d_back))

    P.append(custom(mouth_fn, H(-0.04, -0.15, -0.2), H(0.04, 0.05, -0.05), op='sub', k=0.006, tag='mouth'))

    # ---------------------------------------------------------------- eyes and lids
    for s in (-1, 1):
        c = H(s * 0.054, -0.023, -0.002)
        ex['eyes'].append({'center': c.tolist(), 'radius': 0.0145, 'side': s})

        def ring(radius, a0, a1, y, n=7, slope=0.0):
            pts = []
            for a in np.linspace(a0, a1, n):
                xx = math.cos(math.radians(a)) * radius * 1.25
                zz = math.sin(math.radians(a)) * radius
                zz += slope * (-s * xx) * 0  # kept level, the brow carries the anger
                pts.append(c + np.array([s * xx, y, zz]))
            return pts

        # Upper lid tilted down toward the nose, lower lid and bag wrinkles.
        up = ring(0.0165, 10, 170, -0.014)
        up = [p + np.array([0, 0, -0.006 * max(0.0, -(p[0] - c[0]) * s) / 0.02]) for p in up]
        P += chain(up, [0.0062] * len(up), k=0.005, joint_k=0.003, tag='lid')
        lo = ring(0.0185, 195, 345, -0.012)
        P += chain(lo, [0.0052] * len(lo), k=0.005, joint_k=0.003, tag='lid')
        for r, yy, rr in ((0.024, -0.02, 0.003), (0.0295, -0.028, 0.0028), (0.035, -0.034, 0.0025)):
            w = ring(r, 200, 340, yy)
            P += chain(w, [rr] * len(w), k=0.004, joint_k=0.002, tag='head')
        w = ring(0.025, 25, 150, -0.022)
        P += chain(w, [0.0032] * len(w), k=0.004, joint_k=0.002, tag='head')

    # ---------------------------------------------------------------- ears
    for s in (-1, 1):
        upper, lower = ear_edges(s)
        root, tip = H(s * EAR_ROOT[0], EAR_ROOT[1], EAR_ROOT[2]), H(s * EAR_TIP[0], EAR_TIP[1], EAR_TIP[2])
        e = ear_shell(root, tip, [0, 0, 1], s, upper, lower, cup=0.046, thick=0.0042, tip_thick=0.0016,
                      k=0.022, tag='ear', cup_power=1.6, cup_centre=-0.1)
        P.append(e)
        sp = e.surface_point
        # Rolled rim (helix) along the upper edge, thinner along the lower edge.
        xs = np.linspace(0.02, 0.97, 14)
        P += chain([sp(x, 0.94, 0.002) for x in xs], [0.0065 * (1 - x) + 0.0016 for x in xs], k=0.004,
                   joint_k=0.002, tag='ear')
        xs = np.linspace(0.12, 0.95, 10)
        P += chain([sp(x, -0.95, 0.0015) for x in xs], [0.003 * (1 - x) + 0.0012 for x in xs], k=0.003,
                   joint_k=0.002, tag='ear')
        # Inner cartilage ridges (antihelix and its branches).
        for path, r in (([(0.08, 0.15), (0.2, 0.35), (0.33, 0.45), (0.5, 0.45)], 0.0045),
                        ([(0.1, -0.35), (0.3, -0.45), (0.55, -0.4), (0.78, -0.25)], 0.0038),
                        ([(0.2, 0.35), (0.3, 0.05), (0.42, -0.1)], 0.0034)):
            P += chain([sp(x, rl, 0.0) for x, rl in path], [r * 0.85] * len(path), k=0.011, joint_k=0.007, tag="ear")
        # Fold in front of the ear canal (tragus) and the lobe.
        P += chain(Hs([(0.098, 0.045, 0.06), (0.104, 0.04, 0.025), (0.105, 0.045, -0.012),
                       (0.101, 0.06, -0.04), (0.097, 0.085, -0.048)], s),
                   [0.008, 0.009, 0.009, 0.008, 0.007], k=0.008, joint_k=0.005, tag='head')
        # Ear canal opening.
        P.append(ellipsoid(H(s * 0.1, 0.072, 0.015), [0.016, 0.016, 0.026], op='sub', k=0.006, tag='canal'))
        lm['ear_root_' + ('L' if s > 0 else 'R')] = root.tolist()
        lm['ear_tip_' + ('L' if s > 0 else 'R')] = tip.tolist()
        lm['ear_normal_' + ('L' if s > 0 else 'R')] = e.frame[2].tolist()

    if BUST:
        P.append(custom(lambda p: (E0[2] + NECK_CUT) - p[:, 2], H(-0.3, -0.2, NECK_CUT - 0.1),
                        H(0.3, 0.45, NECK_CUT + 0.05), op='inter', k=0.004, tag='neck'))

    # ---------------------------------------------------------------- teeth
    rng = np.random.default_rng(7)

    def along(ridge, t):
        pts = np.array(ridge)
        seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
        cum = np.concatenate([[0], np.cumsum(seg)])
        d = t * cum[-1]
        i = min(np.searchsorted(cum, d, side='right') - 1, len(seg) - 1)
        return pts[i] + (pts[i + 1] - pts[i]) * ((d - cum[i]) / seg[i])

    upper_len = [0.021, 0.015, 0.024, 0.013, 0.012, 0.011, 0.009, 0.008]
    lower_len = [0.010, 0.016, 0.012, 0.011, 0.010, 0.009, 0.008]
    for row, (ridge, lens, dirz) in enumerate(((up_ridge, upper_len, -1.0), (lo_ridge, lower_len, 1.0))):
        n = len(lens)
        for s in (-1, 1):
            for i, L in enumerate(lens):
                t = (i + 0.5) / n
                p = along(ridge, t)
                base = H(s * p[0], p[1], p[2] + dirz * 0.007)
                big = L > 0.014
                ex['teeth'].append({'base': base.tolist(), 'dir': [0.0, -0.12 if row == 0 else -0.05, dirz],
                                    'length': float(L * (0.9 + 0.2 * rng.random())),
                                    'radius': float(0.0068 if big else 0.0054 - 0.0002 * i),
                                    'tilt': float(rng.normal(0, 0.1)), 'curve': 0.3 if big else 0.12, 'taper': 0.6})
    return P, ex


def displace(p):
    """Outward skin relief in metres for world points p (N,3)."""
    q = p - E0
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    ax = np.abs(x)
    out = np.zeros(len(p))
    warp = wave_noise(q, 60.0, seed=3) * 0.0015

    def ridges(phase, period, sharp=3):
        return (0.5 + 0.5 * np.cos(2 * np.pi * phase / period)) ** sharp

    def box(v, a, b, soft):
        return np.clip((v - a) / soft, 0, 1) * np.clip((b - v) / soft, 0, 1)

    # Forehead: horizontal lines bending down over the brows.
    m = box(z, 0.035, 0.13, 0.02) * np.clip((0.03 - y) / 0.03, 0, 1) * np.clip((0.08 - ax) / 0.03, 0, 1)
    out += 0.0006 * m * ridges(z + 0.25 * x * x / 0.05 + warp, 0.0062)
    # Frown furrows between the brows.
    m = box(z, 0.0, 0.06, 0.012) * np.clip((0.025 - ax) / 0.01, 0, 1) * np.clip((-0.06 - y) / 0.01, 0, 1)
    out += 0.0009 * m * ridges(x + warp * 0.5, 0.008)
    # Rings around each eye.
    for s in (-1, 1):
        rx = (x - s * 0.054) / 1.25
        r = np.sqrt(rx * rx + (z + 0.002) ** 2)
        m = box(r, 0.02, 0.05, 0.008) * np.clip((-0.02 - y) / 0.02, 0, 1)
        out += 0.0007 * m * ridges(r + warp * 0.4, 0.0042)
    # Vertical cords over the cheeks, jaw sides and around the mouth.
    th = np.arctan2(x, -(y - 0.06))
    m = box(z, -0.21, -0.035, 0.02) * np.clip((ax - 0.02) / 0.02, 0, 1) * np.clip((0.1 - y) / 0.03, 0, 1)
    out += 0.0004 * m * ridges(th * 0.1 + warp * 2.5, 0.008, 2)
    # Chin crinkles.
    m = box(z, -0.21, -0.165, 0.01) * np.clip((0.035 - ax) / 0.01, 0, 1) * np.clip((-0.04 - y) / 0.01, 0, 1)
    out += 0.0007 * m * ridges(z + 0.3 * np.abs(x) + warp, 0.005)
    # Neck: long vertical folds.
    if BUST:
        thn = np.arctan2(x, -(y - 0.11))
        m = np.clip((-0.11 - z) / 0.04, 0, 1)
    else:
        thn = np.arctan2(x, z + 0.11)
        m = np.clip((y - 0.1) / 0.04, 0, 1)
    out += 0.0005 * m * ridges(thn * 0.08 + warp * 2.5 + 0.004 * wave_noise(q, 20.0, seed=5), 0.009, 2)
    # Temple / skull sides: faint wrinkles.
    m = box(z, -0.03, 0.09, 0.02) * np.clip((ax - 0.075) / 0.015, 0, 1) * box(y, -0.05, 0.07, 0.02)
    out += 0.0006 * m * ridges(z + 0.3 * y + warp, 0.006)
    return out


def bounds():
    lo = H(-0.28, -0.14, -0.33)
    hi = H(0.28, 0.40, 0.21)
    return lo, hi
