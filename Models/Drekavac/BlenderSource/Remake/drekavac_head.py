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
    return Hs(_ear_stretch(upper), s), Hs(_ear_stretch(lower), s)


# Plate 04: the ears are much longer in profile than plate 01 alone suggests, sweeping far
# back and up. Stretch them along the head (y, z) away from the root; the width (x) seen
# from the front stays as plate 01 has it.
EAR_STRETCH = 1.45    # backward (y)
EAR_STRETCH_Z = 1.1   # upward: plate 01 front view keeps the tips near the top of the skull


def _ear_stretch(pts, root=(0.097, 0.065, 0.025)):
    return [(x, root[1] + (y - root[1]) * EAR_STRETCH, root[2] + (z - root[2]) * EAR_STRETCH_Z)
            for x, y, z in pts]


EAR_ROOT = (0.097, 0.065, 0.025)
EAR_TIP = (0.253, 0.065 + 0.297 * 1.45, 0.025 + 0.151 * 1.1)
TOOTH_LEN = 0.017  # plate 01: the fangs are all about this long
FOLD_DEPTH = 1.5  # plate 01 folds are deep; scales the whole face relief


def build():
    P = []
    ex = {'claws': [], 'teeth': [], 'eyes': [], 'landmarks': {}}
    lm = ex['landmarks']

    # ---------------------------------------------------------------- cranium
    P.append(ellipsoid(H(0, 0.053, 0.068), [0.1, 0.135, 0.116], tag='head'))
    # Forehead sloping smoothly down into the brow.
    P.append(ellipsoid(H(0, -0.045, 0.05), [0.07, 0.038, 0.048], k=0.03, tag='head'))
    P.append(ellipsoid(H(0, 0.12, 0.088), [0.085, 0.09, 0.085], k=0.04, tag='head'))
    # Back of the skull flowing into the deep neck.
    P.append(ellipsoid(H(0, 0.12, 0.02), [0.06, 0.055, 0.08], k=0.05, tag='head'))
    for s in (-1, 1):
        # Temporal fossa just behind the orbit.
        pass  # (no temple ridge tubes: plate 01 temples are smooth)

    # ---------------------------------------------------------------- face skeleton
    # Mid-face mass behind the sockets and the nose.
    P.append(ellipsoid(H(0, -0.05, -0.03), [0.056, 0.042, 0.055], k=0.022, tag='head'))
    P.append(ellipsoid(H(0, -0.08, 0.018), [0.02, 0.014, 0.024], k=0.015, tag='head'))  # glabella
    for s in (-1, 1):
        # Heavy brow ridge sloping down toward the nose (angry look).
        P += chain(Hs([(0.012, -0.085, -0.003), (0.045, -0.082, 0.016), (0.071, -0.068, 0.03),
                       (0.082, -0.046, 0.02)], s), [0.012, 0.0145, 0.011, 0.0075], k=0.009, joint_k=0.007,
                   tag='head')
        # Lateral orbit rim down to the cheekbone.
        P.append(round_cone(H(s * 0.083, -0.043, 0.015), H(s * 0.086, -0.04, -0.025), 0.006, 0.0075, k=0.014,
                            tag='head'))
        # Orbit floor -> cheekbone -> zygomatic arch back to the ear.
        P += chain(Hs([(0.03, -0.08, -0.03), (0.062, -0.072, -0.04), (0.077, -0.054, -0.053),
                       (0.081, -0.012, -0.048), (0.079, 0.04, -0.035)], s),
                   [0.008, 0.011, 0.009, 0.0065, 0.005], k=0.012, joint_k=0.009, tag='head')
        # Nasal bone side bars around the aperture.
        P.append(round_cone(H(s * 0.016, -0.104, -0.03), H(s * 0.02, -0.1, -0.066), 0.0048, 0.0055, k=0.007,
                            tag='head'))
    P.append(round_cone(H(0, -0.086, 0.0), H(0, -0.104, -0.026), 0.009, 0.008, k=0.01, tag='head'))
    # Thin septum splitting the nasal opening.
    P.append(round_cone(H(0, -0.104, -0.036), H(0, -0.1, -0.07), 0.0028, 0.0035, k=0.003, tag='head'))
    for s in (-1, 1):
        # Inner cheek / temporal muscle mass under the zygomatic arch.
        P.append(ellipsoid(H(s * 0.055, 0.03, -0.02), [0.02, 0.04, 0.026], k=0.02, tag='head'))

    # ---------------------------------------------------------------- upper jaw
    P.append(ellipsoid(H(0, -0.07, -0.066), [0.04, 0.036, 0.026], k=0.018, tag='head'))
    up_ridge = [(0.0, -0.1, -0.083), (0.02, -0.095, -0.082), (0.034, -0.075, -0.077), (0.042, -0.045, -0.072),
                (0.045, -0.015, -0.067)]
    # The lower row is narrower than the upper one (plate 01: about +-0.033 against +-0.045).
    lo_ridge = [(0.0, -0.074, -0.152), (0.015, -0.07, -0.15), (0.024, -0.058, -0.142), (0.029, -0.035, -0.13),
                (0.031, -0.01, -0.118)]
    for s in (-1, 1):
        P += chain(Hs(up_ridge, s), [0.0085] * 5, k=0.01, joint_k=0.006, tag='gum')

    # ---------------------------------------------------------------- lower jaw (open)
    for s in (-1, 1):
        P += chain(Hs(lo_ridge, s), [0.0085] * 5, k=0.01, joint_k=0.006, tag='gum')
        # Rolled lower lip below the lower teeth.
        P += chain(Hs([(0.0, -0.074, -0.16), (0.014, -0.07, -0.158), (0.023, -0.056, -0.149),
                       (0.03, -0.04, -0.137)], s), [0.0042, 0.004, 0.0038, 0.0034], k=0.005, joint_k=0.004,
                   tag='head')
        # Mandible from the chin back and up to the hinge under the ear.
        # Plate 01: the jaw narrows to a small chin in a long V; no flare below the mouth.
        P += chain(Hs([(0.008, -0.048, -0.184), (0.024, -0.04, -0.175), (0.036, -0.015, -0.158),
                       (0.048, 0.02, -0.134), (0.06, 0.048, -0.1), (0.068, 0.06, -0.058)], s),
                   [0.0105, 0.0095, 0.0085, 0.0082, 0.008, 0.0078], k=0.008, joint_k=0.008, tag='head')
        # Skin stretched between the jaws behind the mouth corner.
        P.append(ellipsoid(H(s * 0.036, 0.015, -0.1), [0.008, 0.038, 0.04], k=0.012, tag='head'))
        # Masseter bulge behind the jaw (big lump in the side view).
        P.append(ellipsoid(H(s * 0.058, 0.062, -0.08), [0.01, 0.018, 0.036], k=0.014, tag='head'))
    P.append(ellipsoid(H(0, -0.046, -0.186), [0.014, 0.011, 0.014], k=0.012, tag='head'))  # chin
    # Solid front of the lower jaw from the gum line down to the chin: without it the thin
    # lip and narrow mandible leave a hole right through the front of the jaw.
    P.append(ellipsoid(H(0, -0.054, -0.17), [0.024, 0.013, 0.024], k=0.012, tag='head'))
    P.append(ellipsoid(H(0, -0.03, -0.152), [0.024, 0.04, 0.012], k=0.012, tag='head'))     # mouth floor

    # ---------------------------------------------------------------- neck
    if BUST:
        P.append(ellipsoid(H(0, 0.085, -0.15), [0.038, 0.058, 0.16], k=0.035, tag='neck'))
        P.append(ellipsoid(H(0, 0.1, -0.28), [0.055, 0.07, 0.035], k=0.05, tag='neck'))
        for s in (-1, 1):
            P += chain(Hs([(0.066, 0.085, -0.05), (0.042, 0.045, -0.18), (0.022, 0.03, -0.29)], s),
                       [0.013, 0.012, 0.014], k=0.02, joint_k=0.01, tag='neck')
    else:
        # On the body the neck runs back and down into the hunched shoulders.
        P.append(round_cone(H(0, 0.09, -0.07), H(0, 0.34, -0.105), 0.05, 0.075, k=0.04, tag='neck'))
        P.append(round_cone(H(0, 0.035, -0.14), H(0, 0.3, -0.175), 0.02, 0.04, k=0.035, tag='neck'))
        # Sharp jawline (04): hollow the skin just under and inside the mandible so the bone
        # stands as a hard edge over the neck instead of melting into it.
        for s in (-1, 1):
            # Only behind the mouth floor: further forward they cut straight through the chin.
            for (hx, hy, hz), rr in (((0.046, 0.04, -0.142), 0.011), ((0.054, 0.07, -0.108), 0.011)):
                P.append(ellipsoid(H(s * hx, hy, hz), [rr * 0.9, rr * 1.6, rr], op='sub', k=0.01, tag='neck'))
        for s in (-1, 1):
            P += chain(Hs([(0.066, 0.085, -0.05), (0.05, 0.18, -0.12), (0.035, 0.34, -0.17)], s),
                       [0.012, 0.011, 0.013], k=0.015, joint_k=0.008, tag='neck')

    # ---------------------------------------------------------------- carving
    for s in (-1, 1):
        # Deep eye socket and the bowl the eyeball sits in.
        P.append(ellipsoid(H(s * 0.054, -0.047, -0.004), [0.028, 0.035, 0.027], op='sub', k=0.012, tag='socket'))
        P.append(sphere(H(s * 0.054, -0.026, -0.002), 0.02, op='sub', k=0.006, tag='socket'))
        # Hollow cheek under the cheekbone.
        P.append(ellipsoid(H(s * 0.08, -0.02, -0.075), [0.03, 0.045, 0.04], op='sub', k=0.014, tag='head'))
        P.append(ellipsoid(H(s * 0.06, 0.035, -0.115), [0.02, 0.04, 0.03], op='sub', k=0.014, tag='head'))
        # Under-jaw hollow into the throat.
        P.append(ellipsoid(H(s * 0.03, 0.03, -0.2), [0.03, 0.035, 0.04], op='sub', k=0.03, tag='neck'))
        # Nasal aperture: two slanted slits = inverted heart.
        P.append(ellipsoid(H(s * 0.008, -0.105, -0.047), [0.0068, 0.026, 0.018],
                           rot=frame_from([1, 0, 0.3 * s], [0, 0, 1]), op='sub', k=0.004, tag='nose'))
    P.append(sphere(H(0, -0.088, -0.052), 0.011, op='sub', k=0.006, tag='nose'))
    for s in (-1, 1):
        # Side wall of the orbit so the socket does not open sideways.
        P.append(ellipsoid(H(s * 0.08, -0.003, -0.002), [0.009, 0.016, 0.026], k=0.01, tag='head'))
        # Fill the side of the head behind the orbit rim, so the rim reads as bone under
        # skin and not as a tube with a gutter behind it.
        P.append(ellipsoid(H(s * 0.074, 0.01, 0.0), [0.021, 0.045, 0.05], k=0.02, tag='head'))

    # Open mouth: wedge between the upper and lower teeth rows, open at the front.
    def mouth_fn(p):
        q = p - E0
        y, z, x = q[:, 1], q[:, 2], q[:, 0]
        z_up = -0.091 + 0.21 * (y + 0.1)
        z_lo = -0.143 + 0.5 * (y + 0.077)
        d_up = z - z_up
        d_lo = z_lo - z
        wx = 0.038 * np.sqrt(np.clip(1 - ((y + 0.035) / 0.075) ** 2, 0, 1))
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
        P += chain(up, [0.0036] * len(up), k=0.004, joint_k=0.003, tag='lid')
        # (no lower lid tube: the plate shows a sunken, wrinkled under-eye, cut by displace())
        # Puffy bag under the eye; its wrinkle rings are cut by displace().
        # Plate 01: two heavy, sagging bags stacked under each eye.
        P.append(ellipsoid(c + np.array([s * 0.004, -0.009, -0.026]), [0.021, 0.009, 0.008], k=0.009, tag='head'))
        P.append(ellipsoid(c + np.array([s * 0.009, -0.004, -0.041]), [0.019, 0.007, 0.006], k=0.009, tag='head'))

    # ---------------------------------------------------------------- ears
    for s in (-1, 1):
        upper, lower = ear_edges(s)
        root, tip = H(s * EAR_ROOT[0], EAR_ROOT[1], EAR_ROOT[2]), H(s * EAR_TIP[0], EAR_TIP[1], EAR_TIP[2])
        e = ear_shell(root, tip, [0, 0, 1], s, upper, lower, cup=0.046, thick=0.0042, tip_thick=0.0016,
                      k=0.022, tag='ear', cup_power=1.6, cup_centre=-0.1)
        P.append(e)
        sp = e.surface_point
        # Rolled rim (helix) along the upper edge, thinner along the lower edge.
        xs = np.linspace(0.1, 0.97, 22)   # dense, or the longer rim shows beads
        P += chain([sp(x, 0.94, 0.002) for x in xs], [0.0065 * (1 - x) + 0.0016 for x in xs], k=0.004,
                   joint_k=0.002, tag='ear')
        xs = np.linspace(0.18, 0.95, 16)
        P += chain([sp(x, -0.95, 0.0015) for x in xs], [0.003 * (1 - x) + 0.0012 for x in xs], k=0.003,
                   joint_k=0.002, tag='ear')
        # Inner cartilage ridges (antihelix and its branches).
        for path, r in (([(0.08, 0.15), (0.2, 0.35), (0.33, 0.45), (0.5, 0.45)], 0.0045),
                        ([(0.1, -0.35), (0.3, -0.45), (0.55, -0.4), (0.78, -0.25)], 0.0038),
                        ([(0.2, 0.35), (0.3, 0.05), (0.42, -0.1)], 0.0034)):
            P += chain([sp(x, rl, 0.0) for x, rl in path], [r * 0.85] * len(path), k=0.011, joint_k=0.007, tag="ear")
        # Fold in front of the ear canal (tragus) and the lobe.
        P += chain(Hs([(0.092, 0.05, 0.045), (0.097, 0.048, 0.02), (0.098, 0.052, -0.012),
                       (0.094, 0.066, -0.038), (0.09, 0.088, -0.046)], s),
                   [0.0055, 0.006, 0.006, 0.0055, 0.005], k=0.01, joint_k=0.006, tag='head')
        # Ear canal opening.
        P.append(ellipsoid(H(s * 0.1, 0.072, 0.015), [0.018, 0.016, 0.026], op='sub', k=0.006, tag='canal'))
        # The canal itself: a narrowing tunnel running in and slightly forward, so the
        # opening reads as a deep black hole (plates 02, 04).
        P.append(round_cone(H(s * 0.098, 0.074, 0.013), H(s * 0.06, 0.066, 0.01), 0.011, 0.005,
                            op='sub', k=0.004, tag='canal'))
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

    # Every tooth is the same length: a full row of even, blunt-tipped fangs top and bottom.
    for row, (ridge, n, dirz) in enumerate(((up_ridge, 8, -1.0), (lo_ridge, 7, 1.0))):
        for s in (-1, 1):
            for i in range(n):
                t = (i + 0.5) / n
                p = along(ridge, t)
                base = H(s * p[0], p[1], p[2] + dirz * 0.007)
                ex['teeth'].append({'base': base.tolist(), 'dir': [0.0, -0.12 if row == 0 else -0.05, dirz],
                                    'length': TOOTH_LEN, 'radius': 0.0068,
                                    'tilt': float(rng.normal(0, 0.06)), 'curve': 0.18, 'taper': 0.9,
                                    'tip': 0.3})  # blunt, worn points (plate 01), not needles
    return P, ex


def _box(v, a, b, soft):
    return np.clip((v - a) / soft, 0, 1) * np.clip((b - v) / soft, 0, 1)


def _crease(phase, period, width=0.13, fold=0.35):
    """Skin-fold profile: a narrow deep crease every `period`, a soft rounded fold between."""
    t = phase / period
    f = t - np.round(t)
    return fold * (0.5 - 0.5 * np.cos(2 * np.pi * t)) - np.exp(-(f / width) ** 2)


def _veins(q, freq, seed, width=0.07):
    """1 along the zero lines of a smooth noise: a branching network of thin raised lines."""
    n = wave_noise(q, freq, seed=seed, octaves=5)
    return np.exp(-(n / width) ** 2)


def _seg_dist(px, pz, a, b):
    """Distance in the x/z plane from points to the segment a-b."""
    ab = np.array([b[0] - a[0], b[1] - a[1]])
    t = np.clip(((px - a[0]) * ab[0] + (pz - a[1]) * ab[1]) / ab.dot(ab), 0, 1)
    return np.hypot(px - a[0] - t * ab[0], pz - a[1] - t * ab[1])


def displace(p):
    """Outward skin relief in metres for world points p (N,3): the wrinkles, cords and creases
    of plates 01 / 02. Few, broken, wandering folds rather than an even pattern: forehead
    lines, frown furrows, bags and crow's feet round the eyes, cheek cords, nasolabial and
    cheekbone grooves, lip and chin crinkles, neck cords, temple and ear veins. Pores and
    fine crackle come from the skin material's bump, not from the mesh."""
    out = np.zeros(len(p))
    qa = p - E0
    sel = np.nonzero((np.abs(qa[:, 0]) < 0.34) & (qa[:, 1] > -0.16) & (qa[:, 1] < 0.56)
                     & (qa[:, 2] > -0.3) & (qa[:, 2] < 0.32))[0]
    if not len(sel):
        return out
    q = qa[sel]
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    ax = np.abs(x)
    d = np.zeros(len(q))
    # Two scales of wander so no line runs straight or parallel for long.
    w1 = wave_noise(q, 90.0, seed=3)
    w2 = wave_noise(q, 230.0, seed=4)
    vary = np.clip(0.55 + 0.45 * wave_noise(q, 45.0, seed=11), 0.15, 1.0)

    def broken(seed, cut=-0.5, freq=140.0):
        """Fades lines in and out along their length."""
        return np.clip((wave_noise(q, freq, seed=seed) - cut) / 0.5, 0, 1)

    def lines(phase, period, seed, wander=0.9, **kw):
        ph = phase + period * (wander * w1 + 0.35 * w2)
        return _crease(ph, period, **kw) * broken(seed)

    front = np.clip((0.02 - y) / 0.03, 0, 1)

    # Forehead: about nine broken lines arching over the brows.
    m = _box(z, 0.032, 0.13, 0.016) * front * np.clip((0.08 - ax) / 0.025, 0, 1)
    d += 0.0008 * m * vary * lines(z + 0.22 * x * x / 0.05, 0.0078, 21, width=0.16, fold=0.45)
    # Frown: two furrows between the brows, a few lines across the nose bridge.
    m = _box(z, 0.0, 0.048, 0.01) * np.clip((-0.055 - y) / 0.012, 0, 1)
    d -= 0.0022 * m * np.exp(-((ax - 0.0062 - 0.0015 * w2) / 0.0022) ** 2)
    d -= 0.0014 * m * np.exp(-((ax - 0.015 - 0.002 * w1) / 0.002) ** 2)
    m = _box(z, -0.036, -0.004, 0.007) * np.clip((0.022 - ax) / 0.007, 0, 1) * np.clip((-0.07 - y) / 0.01, 0, 1)
    d += 0.0015 * m * lines(z + 0.3 * ax, 0.0065, 22, wander=0.5)
    for s in (-1, 1):
        # Folds round each eye: deep bags below, a lighter lid crease above.
        rx = (x - s * 0.054) / 1.2
        rz = z + 0.002
        r = np.sqrt(rx * rx + rz * rz)
        m = _box(r, 0.026, 0.062, 0.007) * np.clip((0.0 - y) / 0.02, 0, 1) * np.where(rz < 0, 1.0, 0.6)
        d += np.where(rz < 0, 0.0019, 0.0013) * m * vary * lines(r, 0.0058, 23 + s, wander=0.7, width=0.15, fold=0.4)
        # Deep crease under each bag (tear trough), so the bags read in the front light.
        bt = _box(rx * 1.2 / 0.03, -1.1, 1.3, 0.3) * (rz < 0) * np.clip((0.0 - y) / 0.02, 0, 1)
        d -= 0.0028 * bt * np.exp(-((r - 0.036) / 0.0035) ** 2)
        d -= 0.0022 * bt * np.exp(-((r - 0.05) / 0.0035) ** 2)
        # Crow's feet fanning out of the outer corner.
        vx = s * x - 0.084
        vz = z - 0.004
        rr = np.hypot(vx, vz)
        ang = np.arctan2(vz, np.maximum(vx, 1e-4))
        m = _box(rr, 0.006, 0.04, 0.008) * np.clip((vx + 0.004) / 0.008, 0, 1) * np.clip((0.06 - y) / 0.03, 0, 1)
        d += 0.0006 * m * lines(ang * 0.03, 0.008, 25 + s, wander=1.0)
        # Nasolabial groove from the nose wing down past the mouth corner.
        dist = np.minimum(_seg_dist(s * x, z, (0.026, -0.04), (0.052, -0.095)),
                          _seg_dist(s * x, z, (0.052, -0.095), (0.04, -0.17)))
        d -= 0.0042 * np.exp(-(dist / 0.0045) ** 2) * np.clip((0.0 - y) / 0.02, 0, 1)
        # Second, outer fold line beside it.
        dist = _seg_dist(s * x, z, (0.064, -0.06), (0.062, -0.16))
        d -= 0.0025 * np.exp(-(dist / 0.004) ** 2) * np.clip((0.03 - y) / 0.02, 0, 1)
        # Groove under the cheekbone.
        dist = _seg_dist(s * x, z, (0.05, -0.058), (0.09, -0.068))
        d -= 0.003 * np.exp(-(dist / 0.006) ** 2) * np.clip((0.04 - y) / 0.03, 0, 1)
    # Cheek cords: about eight long stringy folds a side, cheekbone down to the jaw.
    th = np.arctan2(x, -(y - 0.06))
    m = _box(z, -0.2, -0.04, 0.02) * np.clip((ax - 0.026) / 0.012, 0, 1) * np.clip((0.08 - y) / 0.03, 0, 1)
    d += 0.0011 * m * vary * lines(th * 0.1 + 0.08 * z, 0.012, 27, wander=0.6, width=0.2, fold=0.5)
    # Lips: fine vertical crinkles along the lip lines only.
    lips = (_box(z, -0.096, -0.07, 0.006) + _box(z, -0.172, -0.14, 0.006)) * np.clip((0.042 - ax) / 0.01, 0, 1)
    d += 0.001 * lips * np.clip((-0.04 - y) / 0.015, 0, 1) * lines(x, 0.005, 28, wander=0.4, width=0.2)
    # Chin: a few crumpled folds.
    m = _box(z, -0.222, -0.165, 0.01) * np.clip((0.04 - ax) / 0.012, 0, 1) * np.clip((-0.03 - y) / 0.012, 0, 1)
    d += 0.0016 * m * lines(z + 0.35 * ax, 0.0075, 29, wander=0.8)
    # Neck: long cords along it and a few folds across the top where it bends.
    if BUST:
        thn = np.arctan2(x, -(y - 0.11))
        m = np.clip((-0.11 - z) / 0.04, 0, 1)
        d += 0.0015 * m * vary * lines(thn * 0.07, 0.016, 30, width=0.18, fold=0.6)
    else:
        t = np.clip((y - 0.09) / 0.25, 0, 1)
        zc = -0.07 - 0.035 * t
        thn = np.arctan2(x, -(z - zc))
        on_neck = np.clip((0.115 - np.hypot(x, z - zc)) / 0.03, 0, 1)
        m = _box(y, -0.03, 0.33, 0.05) * np.clip((-0.03 - z) / 0.04, 0, 1) * on_neck
        d += 0.0015 * m * vary * lines(thn * 0.07, 0.016, 30, width=0.18, fold=0.6)
        m = _box(y, 0.1, 0.3, 0.04) * np.clip((z - zc - 0.02) / 0.02, 0, 1) * np.clip((0.05 - ax) / 0.025, 0, 1)
        d += 0.001 * m * lines(y + 0.2 * ax, 0.02, 31)
        # Ropey veins over the neck (04): noise zero-lines stretched along the neck, and the
        # jugular, a thick vein running down and forward across each side.
        mv = _box(y, 0.0, 0.36, 0.05) * on_neck * np.clip((z - zc + 0.075) / 0.03, 0, 1)
        vq = np.stack([thn * 0.07, y * 0.3, (z - zc) * 0.5], 1)
        d += 0.0016 * mv * _veins(vq, 55.0, seed=35, width=0.1) * broken(36, cut=-0.4, freq=30.0)
        rr = np.hypot(x, z - zc)
        for s_ in (-1, 1):
            # path: high at the back of the side near the skull, sloping to the throat lower down
            th_j = 1.35 - 0.75 * np.clip((y - 0.05) / 0.28, 0, 1)
            arcd = (s_ * thn - th_j) * np.maximum(rr, 0.03)
            wob = 0.003 * np.sin(y * 70.0 + s_) + 0.0015 * np.sin(y * 170.0)
            vj = np.exp(-((arcd + wob) / 0.0042) ** 2) * _box(y, 0.04, 0.3, 0.04) * (s_ * x > 0)
            d += 0.003 * mv * vj
    # Temples: a few lines, and raised veins over the temples and skull sides.
    m = _box(z, -0.02, 0.08, 0.02) * np.clip((ax - 0.072) / 0.015, 0, 1) * _box(y, -0.05, 0.06, 0.02)
    d += 0.0008 * m * lines(z + 0.3 * y, 0.008, 32)
    m = np.clip((z + 0.01) / 0.03, 0, 1) * np.clip((ax - 0.045) / 0.03, 0, 1) * np.clip((0.2 - y) / 0.05, 0, 1)
    d += 0.0008 * m * _veins(q, 26.0, seed=21) * broken(33, cut=-0.3, freq=60.0)
    # Veins through the ear blades.
    m = np.clip((ax - 0.11) / 0.02, 0, 1) * np.clip((y - 0.04) / 0.03, 0, 1)
    d += 0.0005 * m * _veins(q, 40.0, seed=31, width=0.06)
    out[sel] = FOLD_DEPTH * d
    return out


def refine_level(V):
    """How many times build_highpoly.py splits the mesh around each vertex: the head once,
    the face twice, so the wrinkles get enough polygons."""
    q = np.asarray(V) - E0
    lev = np.zeros(len(q), np.int8)
    r = np.linalg.norm(q, axis=1)
    lev[(r < 0.43) & (q[:, 2] > -0.27) & (q[:, 1] < 0.4)] = 1
    face = (q[:, 1] < 0.03) & (q[:, 2] > -0.24) & (q[:, 2] < 0.165) & (np.abs(q[:, 0]) < 0.118)
    lev[face] = 2
    return lev


def bounds():
    lo = H(-0.28, -0.14, -0.33)
    hi = H(0.28, 0.54, 0.28)
    return lo, hi
