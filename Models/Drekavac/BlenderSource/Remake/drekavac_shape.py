"""Drekavac remake: anatomy built from the user's modeling plates (ModelingReferences/).

Blender space: Z up, metres, the creature faces -Y, +X is its left side.
Landmark heights were measured off 03 (front) and 04 (left profile), scaled so the
crown of the rest A-pose stands at about 2.56 m. Head detail follows 01, 02 and 08,
hands follow 06 (three long fingers and a short inward thumb), feet follow 07
(four toes split by a central V cleft).

build() returns (prims, extras):
  prims  - SDF parts for the skin mesh
  extras - landmarks plus where claws, teeth and eyes go (separate meshes)
"""
import math
import numpy as np
from sdf_lib import (round_cone, sphere, ellipsoid, chain, blade, frame_from, norm, _v)

# Eye-midpoint: the head is laid out relative to this point (see 02 profile).
E0 = np.array([0.0, -0.595, 2.335])


def H(x, y, z):
    """Head-local -> world."""
    return E0 + np.array([x, y, z])


def rot_about(v, axis, ang):
    v, axis = _v(v), norm(axis)
    return (v * math.cos(ang) + np.cross(axis, v) * math.sin(ang)
            + axis * np.dot(axis, v) * (1 - math.cos(ang)))


def build():
    P = []
    ex = {'claws': [], 'teeth': [], 'eyes': [], 'landmarks': {}}
    lm = ex['landmarks']

    # ------------------------------------------------------------------ torso
    pelvis_c = _v([0, 0.07, 1.665])
    P.append(ellipsoid(pelvis_c, [0.118, 0.085, 0.085], k=0.0, tag='body'))
    # Waist: very narrow between costal arch and pelvis (sunken belly).
    P += chain([[0, 0.08, 1.68], [0, 0.06, 1.77], [0, 0.02, 1.86]], [0.085, 0.075, 0.09], k=0.05, tag='body')
    P.append(ellipsoid([0, 0.02, 1.575], [0.06, 0.05, 0.05], k=0.04, tag='body'))
    # Deep keel ribcage, leaning forward.
    rc_c, rc_r = _v([0, -0.03, 2.0]), _v([0.132, 0.235, 0.195])
    tilt = frame_from([1, 0, 0], [0, math.cos(0.22), -math.sin(0.22)])
    P.append(ellipsoid(rc_c, rc_r * 0.975, rot=tilt, k=0.06, tag='body'))
    # Upper back hump / trapezius mass that carries the neck forward.
    P.append(ellipsoid([0, 0.0, 2.19], [0.115, 0.15, 0.085], k=0.06, tag='body'))
    for s in (-1, 1):
        P.append(round_cone([0, -0.12, 2.25], [s * 0.17, -0.18, 2.16], 0.04, 0.034, k=0.07, tag="body"))
        # Shoulder blades.
        P.append(ellipsoid([s * 0.095, 0.115, 2.11], [0.058, 0.022, 0.085],
                           rot=frame_from([1, 0.35 * s, 0], [0, 0, 1]), k=0.03, tag='body'))
        # Clavicles.
        P.append(round_cone([s * 0.03, -0.255, 2.1], [s * 0.18, -0.2, 2.15], 0.011, 0.013, k=0.03, tag="body"))
        # Iliac crests (the V lines on the front plate) and buttocks.
        P.append(round_cone([s * 0.115, -0.005, 1.73], [s * 0.03, -0.065, 1.585], 0.015, 0.011, k=0.04, tag="body"))
        P.append(sphere([s * 0.055, 0.145, 1.6], 0.066, k=0.04, tag='body'))
        # Obliques sliding into the narrow waist.
        P.append(round_cone([s * 0.09, -0.02, 1.83], [s * 0.07, 0.0, 1.72], 0.035, 0.03, k=0.03, tag='body'))
    # Sternum keel.
    P.append(round_cone([0, -0.258, 2.08], [0, -0.252, 1.93], 0.012, 0.01, k=0.03, tag="body"))
    # Abdominal muscle bands under the ribs.
    for i, z in enumerate([1.84, 1.79, 1.74]):
        for s in (-1, 1):
            P.append(ellipsoid([s * 0.03, -0.065 + 0.01 * i, z], [0.028, 0.02, 0.022], k=0.015, tag='body'))

    # Ribs: arcs following the cage surface, dipping toward the front.
    for i in range(10):
        zb = 2.16 - i * 0.034
        drop = 0.07 + 0.004 * i
        th_max = math.pi * (0.86 if i < 7 else 0.86 - 0.09 * (i - 6))
        for s in (-1, 1):
            pts, rad = [], []
            for th in np.linspace(math.pi * 0.14, th_max, 9):
                z = zb - drop * (th / math.pi)
                q = (np.array([0, 0, z]) - rc_c) @ tilt
                f = max(1e-3, 1 - (q[2] / rc_r[2]) ** 2)
                ax, ay = rc_r[0] * math.sqrt(f), rc_r[1] * math.sqrt(f)
                local = np.array([s * ax * math.sin(th), ay * math.cos(th), q[2]])
                pts.append(rc_c + tilt @ local * 0.985)
                rad.append(0.0105 if i < 8 else 0.009)
            rad[0] = rad[-1] = 0.007
            P += chain(pts, rad, k=0.012, tag='body')

    # Spine column along the back with knobbly vertebrae.
    spine_path = np.array([[0, 0.15, 1.70], [0, 0.14, 1.80], [0, 0.16, 1.92], [0, 0.175, 2.03],
                           [0, 0.155, 2.14], [0, 0.085, 2.235], [0, -0.03, 2.285], [0, -0.16, 2.29],
                           [0, -0.30, 2.29]])
    seg = np.diff(spine_path, axis=0)
    lens = np.linalg.norm(seg, axis=1)
    cum = np.concatenate([[0], np.cumsum(lens)])
    for d in np.arange(0.0, cum[-1], 0.034):
        i = min(np.searchsorted(cum, d, side='right') - 1, len(seg) - 1)
        p = spine_path[i] + seg[i] * ((d - cum[i]) / lens[i])
        P.append(sphere(p, 0.017, k=0.014, tag='body'))
    lm['spine'] = spine_path.tolist()

    # Dorsal spines: a short central row over the upper spine + lateral pairs.
    spikes = [([0, -0.22, 2.31], [0, 0.45, 1], 0.055), ([0, -0.15, 2.315], [0, 0.55, 1], 0.08),
              ([0, -0.08, 2.305], [0, 0.6, 1], 0.105), ([0, 0.0, 2.285], [0, 0.7, 1], 0.115),
              ([0, 0.065, 2.25], [0, 0.8, 1], 0.095), ([0, 0.12, 2.2], [0, 0.9, 0.9], 0.07),
              ([0, 0.16, 2.14], [0, 1, 0.7], 0.045)]
    for s in (-1, 1):
        spikes += [([s * 0.085, -0.07, 2.285], [s * 0.55, 0.35, 1], 0.075),
                   ([s * 0.115, -0.02, 2.255], [s * 0.7, 0.45, 0.9], 0.06),
                   ([s * 0.135, 0.035, 2.215], [s * 0.75, 0.55, 0.8], 0.04)]
    for base, direction, h in spikes:
        base = _v(base)
        tip = base + norm(direction) * h
        tip = tip + np.array([0, 0.18 * h, 0])  # sweep back
        P.append(round_cone(base - norm(direction) * 0.012, tip, 0.017 + 0.05 * h, 0.0016, k=0.018, tag='spine'))

    # ------------------------------------------------------------------- neck
    # Thick short column from the base of the skull into the hunched upper back,
    # plus the throat under the jaw (02 / 04 profiles).
    P.append(round_cone(H(0, 0.12, -0.045), [0, -0.22, 2.235], 0.066, 0.09, k=0.05, tag='neck'))
    for s in (-1, 1):
        # Sternocleidomastoid cords, sunk into the neck surface.
        P.append(round_cone(H(s * 0.07, 0.13, -0.08), [s * 0.04, -0.27, 2.13], 0.022, 0.02, k=0.04, tag="neck"))

    # ------------------------------------------------------------------- head
    # High dome cranium, long front to back.
    P.append(ellipsoid(H(0, 0.1, 0.062), [0.112, 0.172, 0.13], k=0.04, tag='head'))
    # Brow / face plate tying the dome to the cheekbones.
    P.append(ellipsoid(H(0, -0.02, -0.005), [0.094, 0.068, 0.075], k=0.035, tag='head'))
    # Narrow maxilla carrying the upper teeth, set right under the nasal opening.
    P.append(ellipsoid(H(0, -0.03, -0.068), [0.054, 0.046, 0.04], k=0.03, tag='head'))
    for s in (-1, 1):
        # Heavy brow ridge over each socket.
        P.append(round_cone(H(s * 0.02, -0.075, 0.032), H(s * 0.093, -0.045, 0.028), 0.018, 0.014, k=0.018, tag='head'))
        # Sharp cheekbone running back to the ear root.
        P.append(round_cone(H(s * 0.058, -0.058, -0.04), H(s * 0.104, 0.05, -0.034), 0.016, 0.012, k=0.018, tag='head'))
        # Mandible: ramus from the hinge, angle, body to the chin.
        P += chain([H(s * 0.086, 0.065, -0.055), H(s * 0.072, 0.045, -0.135), H(s * 0.045, -0.005, -0.175),
                    H(s * 0.016, -0.04, -0.2)], [0.017, 0.016, 0.014, 0.013], k=0.03, joint_k=0.02, tag='head')
        # Thin cheek skin behind the mouth corner, between the jaws.
        P.append(ellipsoid(H(s * 0.06, 0.07, -0.115), [0.016, 0.04, 0.05], k=0.02, tag='head'))
        # Corrugated cheek ridges fanning back from the mouth corner.
        for j in range(4):
            a = H(s * (0.06 + 0.003 * j), 0.03 + 0.006 * j, -0.11 + 0.018 * j)
            b = H(s * (0.088 + 0.004 * j), 0.075 + 0.008 * j, -0.08 + 0.016 * j)
            P.append(round_cone(a, b, 0.006, 0.0045, k=0.006, tag='head'))
        # Wrinkle folds under the eye.
        for j in range(2):
            P.append(round_cone(H(s * 0.04, -0.07, -0.032 - 0.011 * j), H(s * 0.088, -0.045, -0.03 - 0.012 * j),
                                0.004, 0.0035, k=0.005, tag='head'))
    # Mouth floor / lower jaw plate and the narrow chin.
    P.append(ellipsoid(H(0, 0.012, -0.17), [0.042, 0.04, 0.02], k=0.025, tag='head'))
    P.append(ellipsoid(H(0, -0.008, -0.188), [0.024, 0.018, 0.017], k=0.03, tag='head'))
    # Throat filling the space behind the jaw angle into the neck.
    P.append(round_cone(H(0, 0.06, -0.135), H(0, 0.2, -0.13), 0.035, 0.06, k=0.04, tag="neck"))

    # Carving: temples, eye sockets, nasal aperture, mouth.
    for s in (-1, 1):
        P.append(sphere(H(s * 0.138, 0.035, 0.005), 0.045, op='sub', k=0.03, tag='head'))
        P.append(ellipsoid(H(s * 0.062, -0.07, 0.0), [0.033, 0.042, 0.03], op='sub', k=0.01, tag='socket'))
        # Hollow cheeks under the cheekbone.
        P.append(ellipsoid(H(s * 0.095, 0.025, -0.09), [0.026, 0.05, 0.03], op='sub', k=0.02, tag='head'))
        # Nasal aperture: two narrow slits making an inverted heart.
        P.append(ellipsoid(H(s * 0.009, -0.088, -0.058), [0.0095, 0.03, 0.027],
                           rot=frame_from([1, 0, 0.22 * s], [0, 0, 1]), op='sub', k=0.004, tag='nose'))
    # Mouth: wedge-shaped gape, wide at the front, closing at the corners.
    P.append(ellipsoid(H(0, -0.045, -0.128), [0.044, 0.05, 0.022], op='sub', k=0.006, tag='mouth'))
    P.append(ellipsoid(H(0, 0.01, -0.126), [0.04, 0.055, 0.017], op='sub', k=0.008, tag='mouth'))
    P.append(ellipsoid(H(0, 0.06, -0.125), [0.03, 0.05, 0.016], op='sub', k=0.01, tag='mouth'))

    # Eyes sit deep inside the sockets.
    for s in (-1, 1):
        ex['eyes'].append({'center': H(s * 0.061, -0.04, -0.001).tolist(), 'radius': 0.0175, 'side': s})

    # Ears: big back-swept cupped blades.
    for s in (-1, 1):
        root = H(s * 0.09, 0.105, -0.015)
        tip = _v([s * 0.375, -0.165, 2.55])
        P.append(blade(root - norm(tip - root) * 0.035, tip, [s * 0.75, -0.9, 0.15], 0.094, 0.0062, 0.024,
                       k=0.03, tag='ear', tip_thick=0.0032,
                       folds=((0.16, 0.2, 0.007, 0.16), (0.3, -0.25, 0.005, 0.2), (0.12, -0.45, 0.006, 0.1))))
        lm['ear_root_' + ('L' if s > 0 else 'R')] = root.tolist()
        lm['ear_tip_' + ('L' if s > 0 else 'R')] = tip.tolist()

    # Teeth: upper and lower arcs on the gum lines, irregular, canines longer.
    rng = np.random.default_rng(31)
    for row, (z_gum, dirz) in enumerate([(-0.1, -1.0), (-0.152, 1.0)]):
        n = 12 if row == 0 else 11
        for i in range(n):
            t = (i / (n - 1)) * 2 - 1
            x = t * (0.043 if row == 0 else 0.037)
            y = -0.066 + 0.075 * t * t + (0.006 if row else 0.0)
            canine = abs(abs(t) - 0.6) < 0.1
            length = (0.027 if canine else 0.012 + 0.008 * rng.random()) * (1.0 if row == 0 else 0.8)
            ex['teeth'].append({'base': H(x, y, z_gum).tolist(), 'dir': [0.0, 0.0, dirz],
                                'length': float(length), 'radius': float(0.0045 if canine else 0.0036),
                                'tilt': float(rng.normal(0, 0.12)), 'curve': 0.25 if canine else 0.1})

    # ------------------------------------------------------------------- arms
    for s in (-1, 1):
        side = 'L' if s > 0 else 'R'
        S = _v([s * 0.215, -0.17, 2.115])
        E = _v([s * 0.5, -0.11, 1.63])
        W = _v([s * 0.655, -0.35, 1.12])
        lm['shoulder_' + side], lm['elbow_' + side], lm['wrist_' + side] = S.tolist(), E.tolist(), W.tolist()
        P.append(ellipsoid(S + _v([s * 0.02, 0, 0.01]), [0.052, 0.058, 0.062], k=0.035, tag='arm'))
        P.append(round_cone(S, E, 0.052, 0.036, k=0.03, tag='arm'))
        P.append(ellipsoid(S + (E - S) * 0.45 + _v([0, 0.018, 0]), [0.03, 0.033, 0.12],
                           k=0.03, tag='arm'))
        # Elbow knot.
        P.append(sphere(E + _v([0, 0.022, 0]), 0.033, k=0.02, tag='arm'))
        P.append(sphere(E + _v([s * 0.02, 0, 0.005]), 0.024, k=0.015, tag='arm'))
        # Double-boned forearm with a muscle belly near the elbow.
        fw = norm(W - E)
        side_off = norm(np.cross(fw, [0, 0, 1])) * 0.012
        P.append(round_cone(E + side_off, W + side_off * 0.6, 0.024, 0.014, k=0.018, tag='arm'))
        P.append(round_cone(E - side_off, W - side_off * 0.6, 0.02, 0.013, k=0.018, tag='arm'))
        P.append(round_cone(E + _v([0, -0.015, 0]), E + (W - E) * 0.45, 0.042, 0.024, k=0.03, tag='arm'))
        # Tendon channels.
        for o in (-1, 1):
            P.append(round_cone(E + (W - E) * 0.35 + side_off * 1.6 * o, W + side_off * 0.9 * o + _v([0, 0, 0.01]),
                                0.007, 0.0055, k=0.01, tag='arm'))
        P.append(sphere(W, 0.024, k=0.016, tag='arm'))
        P.append(sphere(W + side_off * 1.2, 0.017, k=0.01, tag='arm'))

        # Hand frame: dh hangs toward the fingertips, n = palm normal (faces the thigh),
        # w points forward (the thumb side).
        T = _v([s * 0.63, -0.5, 0.53])
        dh = norm(T - W)
        n0 = _v([-s * 0.55, 0.85, 0.0])  # palm faces back and in (fingers read fanned from front and side)
        n = norm(n0 - dh * np.dot(n0, dh))
        w = np.cross(n, dh)
        if np.dot(w, [-s, 0, 0]) < 0:
            w = -w  # thumb side = medial
        palm_c = W + dh * 0.12
        P.append(ellipsoid(palm_c, [0.043, 0.02, 0.115], rot=np.stack([w, n, dh], 1), k=0.02, tag='hand'))
        offs = [0.033, 0.0, -0.033]
        for fi, off in enumerate(offs):
            kn = W + dh * (0.25 if fi == 1 else 0.24) + w * off
            P.append(round_cone(W + w * off * 0.35 + dh * 0.02, kn, 0.016, 0.015, k=0.012, tag="hand"))
            P.append(sphere(kn, 0.021, k=0.01, tag="hand"))
            # Raised metacarpal ray on the back of the hand.
            P.append(round_cone(W + w * off * 0.3 - n * 0.008 + dh * 0.03, kn - n * 0.006, 0.008, 0.009, k=0.008, tag="hand"))
            d = norm(dh + w * (off / 0.033) * 0.17)
            scale = 1.0 if fi == 1 else 0.93
            pts, rads = [kn], [0.016]
            curl = 0.0
            for li, (L, r_end, knob) in enumerate([(0.16, 0.0135, 0.019), (0.135, 0.0118, 0.017), (0.1, 0.0102, 0.0)]):
                curl += 0.17
                dd = rot_about(d, np.cross(d, n), curl)  # bend toward the palm
                nxt = pts[-1] + dd * L * scale
                P.append(round_cone(pts[-1], nxt, rads[-1], r_end, k=0.008, tag='hand'))
                if knob:
                    P.append(sphere(nxt, knob, k=0.008, tag='hand'))
                    P.append(ellipsoid(nxt - dd * 0.006, [knob * 1.05, knob * 0.7, knob * 0.55],
                                       rot=np.stack([np.cross(n, dd), n, dd], 1), k=0.004, tag='hand'))
                pts.append(nxt)
                rads.append(r_end)
            claw_dir = rot_about(dd, np.cross(dd, n), 0.25)
            ex['claws'].append({'base': (pts[-1] - claw_dir * 0.004).tolist(), 'dir': claw_dir.tolist(),
                                'bend_axis': norm(np.cross(claw_dir, n)).tolist(), 'length': 0.085 * scale,
                                'radius': 0.011, 'bend': 0.55, 'part': 'hand_' + side})
            if fi < 2:
                # Short webbing between the finger roots.
                kn2 = W + dh * 0.245 + w * offs[fi + 1]
                mid = (kn + kn2) * 0.5 + dh * 0.022
                P.append(ellipsoid(mid, [0.02, 0.008, 0.024], rot=np.stack([w, n, dh], 1), k=0.012, tag='hand'))
        # Thumb: short, opposed, set low on the inner/front edge of the palm.
        tb = W + dh * 0.1 + w * 0.036 + n * 0.01
        td = norm(dh * 0.9 + w * 0.32 + n * 0.4)
        pts = [tb]
        r0 = 0.016
        for li, (L, r1) in enumerate([(0.06, 0.014), (0.058, 0.0122), (0.042, 0.0104)]):
            td = rot_about(td, np.cross(td, n), 0.18)
            nxt = pts[-1] + td * L
            P.append(round_cone(pts[-1], nxt, r0, r1, k=0.009, tag='hand'))
            if li < 2:
                P.append(sphere(nxt, r1 * 1.4, k=0.007, tag='hand'))
            pts.append(nxt)
            r0 = r1
        cd = rot_about(td, np.cross(td, n), 0.3)
        ex['claws'].append({'base': (pts[-1] - cd * 0.004).tolist(), 'dir': cd.tolist(),
                            'bend_axis': norm(np.cross(cd, n)).tolist(), 'length': 0.055,
                            'radius': 0.0105, 'bend': 0.6, 'part': 'hand_' + side})
        lm['hand_dir_' + side] = dh.tolist()
        lm['palm_normal_' + side] = n.tolist()

    # ------------------------------------------------------------------- legs
    for s in (-1, 1):
        side = 'L' if s > 0 else 'R'
        Hp = _v([s * 0.118, 0.03, 1.63])
        K = _v([s * 0.285, -0.14, 1.1])
        A = _v([s * 0.33, 0.13, 0.37])
        lm['hip_' + side], lm['knee_' + side], lm['ankle_' + side] = Hp.tolist(), K.tolist(), A.tolist()
        P.append(round_cone(Hp, K, 0.07, 0.044, k=0.045, tag='leg'))
        # Deep but narrow thigh: glute/hamstring mass behind (04 profile is far deeper than 03 is wide).
        tdir = norm(K - Hp)
        P.append(ellipsoid(Hp + (K - Hp) * 0.36 + _v([0, 0.07, 0]), [0.042, 0.088, 0.25],
                           rot=frame_from([1, 0, 0], np.cross(tdir, [1, 0, 0])) @ np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1]]),
                           k=0.04, tag='leg'))
        # Front thigh muscle and hamstrings.
        P.append(round_cone(Hp + (K - Hp) * 0.2 + _v([0, -0.025, 0]), K + _v([0, -0.022, 0.07]), 0.054, 0.03, k=0.035, tag='leg'))
        for o in (-1, 1):
            P.append(round_cone(Hp + _v([s * 0.02 * o, 0.05, -0.05]), K + _v([s * 0.025 * o, 0.035, 0.0]),
                                0.028, 0.014, k=0.025, tag='leg'))
        # Bony knee: patella + condyles.
        P.append(sphere(K + _v([0, -0.03, 0.012]), 0.034, k=0.02, tag='leg'))
        P.append(sphere(K + _v([s * 0.024, 0.005, 0.0]), 0.033, k=0.02, tag='leg'))
        P.append(sphere(K + _v([-s * 0.024, 0.005, 0.0]), 0.031, k=0.02, tag='leg'))
        # Very long shin; calf, tibia crest, Achilles.
        P.append(round_cone(K, A, 0.038, 0.023, k=0.025, tag='leg'))
        calf = K + (A - K) * 0.2 + _v([0, 0.05, 0])
        P.append(ellipsoid(calf, [0.036, 0.055, 0.15], k=0.03, tag='leg'))
        P.append(round_cone(K + _v([0, -0.03, -0.04]), A + _v([0, -0.022, 0.06]), 0.014, 0.01, k=0.015, tag='leg'))
        P.append(round_cone(calf + _v([0, 0.02, -0.08]), A + _v([0, 0.03, -0.02]), 0.013, 0.011, k=0.015, tag='leg'))
        # Ankle knob (hock) and malleoli.
        P.append(sphere(A + _v([0, 0.012, 0]), 0.034, k=0.02, tag='foot'))
        for o in (-1, 1):
            P.append(sphere(A + _v([o * 0.026, -0.005, -0.012]), 0.019, k=0.012, tag='foot'))
        # Heel bump behind the hock; the heel itself stays lifted off the ground (07 profile).
        heel = A + _v([0, 0.035, -0.06])
        P.append(round_cone(A + _v([0, 0.02, 0.0]), heel, 0.03, 0.026, k=0.02, tag='foot'))

        f = norm([s * 0.12, -1.0, 0.0])
        lat = norm(np.cross(f, [0, 0, 1]))  # points to the outer side for both feet
        if np.dot(lat, [s, 0, 0]) < 0:
            lat = -lat
        B = _v([s * 0.34, -0.09, 0.05])
        # Long sloping metatarsal bundle from the hock down to the ball of the foot.
        P.append(round_cone(A + _v([0, -0.005, -0.03]), B + f * 0.01 + _v([0, 0, 0.012]), 0.03, 0.022, k=0.025, tag='foot'))
        offsets = [-0.048, -0.019, 0.019, 0.048]       # inner pair | V cleft | outer pair
        fans = [-0.34, -0.11, 0.13, 0.33]
        lengths = [0.105, 0.14, 0.132, 0.092]
        for j, (o, fan, L) in enumerate(zip(offsets, fans, lengths)):
            tb = B + lat * o + f * (0.012 if j in (1, 2) else 0.0)
            # Tendon-like metatarsal rays fanning out of the bundle.
            P.append(round_cone(A + lat * o * 0.25 + _v([0, -0.02, -0.07]), tb, 0.014, 0.018, k=0.014, tag='foot'))
            d = norm(rot_about(f, [0, 0, 1], fan * (1 if s > 0 else -1)))
            pts = [tb]
            rads = [0.019]
            segs = [(0.45, 0.0172, 0.0215), (0.33, 0.015, 0.0185), (0.22, 0.013, 0.0)]
            for li, (fr, r1, knob) in enumerate(segs):
                dz = [0.08, -0.1, -0.35][li]
                dd = norm(d + _v([0, 0, dz]))
                nxt = pts[-1] + dd * L * fr
                nxt[2] = max(nxt[2], 0.018)
                P.append(round_cone(pts[-1], nxt, rads[-1], r1, k=0.008, tag='foot'))
                if knob:
                    P.append(sphere(nxt + _v([0, 0, 0.004]), knob, k=0.008, tag='foot'))
                pts.append(nxt)
                rads.append(r1)
            cd = norm(d + _v([0, 0, -0.6]))
            bend_axis = norm(np.cross(cd, [0, 0, 1]))
            ex['claws'].append({'base': (pts[-1] - cd * 0.004).tolist(), 'dir': cd.tolist(),
                                'bend_axis': bend_axis.tolist(), 'length': 0.062 if j in (1, 2) else 0.05,
                                'radius': 0.012, 'bend': 0.5, 'part': 'foot_' + side})
        lm['ball_' + side] = B.tolist()
        lm['heel_' + side] = heel.tolist()

    lm['eye_mid'] = E0.tolist()
    lm['pelvis'] = pelvis_c.tolist()
    return P, ex


def bounds():
    return np.array([-0.78, -0.80, -0.01]), np.array([0.78, 0.36, 2.66])
