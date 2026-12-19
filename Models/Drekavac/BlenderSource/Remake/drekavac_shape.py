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
import os
import numpy as np
from sdf_lib import (round_cone, sphere, ellipsoid, chain, frame_from, norm, _v, wave_noise)

os.environ['DREK_BUST'] = '0'  # the head module builds its neck for the full body
import drekavac_head as DH  # noqa: E402

# Eye-midpoint: the head is laid out relative to this point (see 02 profile).
E0 = DH.E0
# Ribcage: deep keel leaning forward (04), narrow from the front (03).
RC_C = np.array([0.0, -0.03, 2.0])
RC_R = np.array([0.15, 0.23, 0.19])
TILT = frame_from([1, 0, 0], [0, math.cos(0.22), -math.sin(0.22)])


def H(x, y, z):
    """Head-local -> world."""
    return E0 + np.array([x, y, z])


def rot_about(v, axis, ang):
    v, axis = _v(v), norm(axis)
    return (v * math.cos(ang) + np.cross(axis, v) * math.sin(ang)
            + axis * np.dot(axis, v) * (1 - math.cos(ang)))


def hook(base, d, h, r0, bend=0.75, n=4, tag='spine'):
    """Thorn that curves backward as it rises: a tapering chain bent toward +y."""
    d = norm(d)
    axis = norm(np.cross(d, [0, 1, 0]))
    pts, rads = [base - d * 0.014], [r0]
    p = base.copy()
    for i in range(n):
        d = rot_about(d, axis, bend / n)
        p = p + d * (h / n)
        pts.append(p.copy())
        rads.append(r0 * (1 - (i + 1) / n) ** 1.15 + 0.0012)
    return chain(pts, rads, k=0.018, tag=tag, joint_k=0.004)


def build():
    P = []
    ex = {'claws': [], 'teeth': [], 'eyes': [], 'landmarks': {}}
    lm = ex['landmarks']

    # ------------------------------------------------------------------ torso
    # Only smooth masses here. The ribs, the abdominal segments, the iliac V lines and the
    # veins are cut into the skin by displace(), so they read as skin stretched over bone
    # (plates 03 / 04) instead of tubes stuck on top.
    P.append(ellipsoid(RC_C, RC_R * 0.975, rot=TILT, k=0.06, tag='body'))
    # Upper back / trapezius mass that carries the neck forward.
    P.append(ellipsoid([0, 0.0, 2.19], [0.11, 0.145, 0.082], k=0.06, tag='body'))
    # Very narrow waist between the costal arch and the pelvis.
    P += chain([[0, 0.085, 1.69], [0, 0.062, 1.77], [0, 0.025, 1.86]], [0.08, 0.068, 0.085], k=0.05, tag='body')
    # Pelvis set back under the spine (04), the groin filling low between the thighs (03).
    pelvis_c = _v([0, 0.075, 1.67])
    P.append(ellipsoid(pelvis_c, [0.115, 0.078, 0.08], k=0.04, tag='body'))
    P.append(ellipsoid([0, -0.005, 1.6], [0.06, 0.052, 0.062], k=0.04, tag='body'))
    # Lower back muscles: keep the back line running on from the ribcage to the rump (04).
    P.append(ellipsoid([0, 0.125, 1.78], [0.075, 0.05, 0.11], k=0.05, tag='body'))
    for s in (-1, 1):
        P.append(round_cone([0, -0.12, 2.25], [s * 0.17, -0.18, 2.16], 0.04, 0.034, k=0.07, tag='body'))
        # Clavicles: the hard bars at the base of the neck (03).
        P.append(round_cone([s * 0.03, -0.255, 2.1], [s * 0.18, -0.2, 2.15], 0.011, 0.013, k=0.03, tag='body'))
        # Thin pectoral sheet over the top ribs, running into the armpit.
        P.append(ellipsoid([s * 0.095, -0.2, 2.085], [0.07, 0.016, 0.05],
                           rot=frame_from([1, 0.3 * s, 0], [0, 0, 1]), k=0.035, tag='body'))
        # Lean, flat buttock: a long sheet running from the pelvis down into the hamstrings
        # (04), not a round ball. The dimple and the fold under it come from displace().
        P.append(ellipsoid([s * 0.068, 0.115, 1.62], [0.052, 0.022, 0.09],
                           rot=frame_from([1, 0, 0], [0, -1, 0.3]), k=0.05, tag='body'))
        # Obliques sliding into the narrow waist.
        P.append(round_cone([s * 0.09, -0.02, 1.83], [s * 0.075, 0.0, 1.72], 0.032, 0.03, k=0.04, tag='body'))
    # Sternum: a low flat keel; its edges are grooved by displace().
    P.append(round_cone([0, -0.252, 2.08], [0, -0.246, 1.94], 0.008, 0.007, k=0.03, tag='body'))

    # Spine: a soft ridge of vertebrae down the back.
    spine_path = np.array([[0, 0.15, 1.70], [0, 0.14, 1.80], [0, 0.16, 1.92], [0, 0.175, 2.03],
                           [0, 0.155, 2.14], [0, 0.085, 2.235], [0, -0.03, 2.285], [0, -0.16, 2.29],
                           [0, -0.30, 2.29]])
    seg = np.diff(spine_path, axis=0)
    lens = np.linalg.norm(seg, axis=1)
    cum = np.concatenate([[0], np.cumsum(lens)])
    for d in np.arange(0.0, cum[-1], 0.034):
        i = min(np.searchsorted(cum, d, side='right') - 1, len(seg) - 1)
        p = spine_path[i] + seg[i] * ((d - cum[i]) / lens[i])
        P.append(sphere(p, 0.014, k=0.02, tag='body'))
    lm['spine'] = spine_path.tolist()

    # Dorsal spines (04): a row of hooked thorns along the neck and upper back, curving
    # backward, biggest over the shoulders, and shorter lateral pairs beside them (03).
    spikes = [([0, -0.25, 2.305], [0, 0.25, 1], 0.05), ([0, -0.18, 2.312], [0, 0.3, 1], 0.075),
              ([0, -0.105, 2.305], [0, 0.35, 1], 0.1), ([0, -0.025, 2.285], [0, 0.45, 1], 0.11),
              ([0, 0.05, 2.25], [0, 0.55, 1], 0.095), ([0, 0.11, 2.2], [0, 0.7, 1], 0.072),
              ([0, 0.15, 2.14], [0, 0.85, 1], 0.048)]
    for s in (-1, 1):
        spikes += [([s * 0.085, -0.07, 2.28], [s * 0.55, 0.3, 1], 0.07),
                   ([s * 0.115, -0.02, 2.25], [s * 0.7, 0.4, 0.9], 0.055),
                   ([s * 0.135, 0.035, 2.21], [s * 0.75, 0.5, 0.8], 0.038)]
    for base, direction, h in spikes:
        P += hook(_v(base), _v(direction), h, 0.015 + 0.05 * h)

    # ------------------------------------------------------- head and neck
    # The head, and the neck running back into the shoulders, come from drekavac_head,
    # which is matched to the head plates 01 / 02.
    hp, hx = DH.build()
    P += hp
    ex['teeth'] += hx['teeth']
    ex['eyes'] += hx['eyes']
    lm.update(hx['landmarks'])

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
        P.append(ellipsoid(Hp + (K - Hp) * 0.36 + _v([0, 0.05, 0]), [0.045, 0.06, 0.22],
                           rot=frame_from([1, 0, 0], np.cross(tdir, [1, 0, 0])) @ np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1]]),
                           k=0.06, tag='leg'))
        # Front thigh muscle and hamstrings.
        P.append(round_cone(Hp + (K - Hp) * 0.2 + _v([0, -0.025, 0]), K + _v([0, -0.022, 0.07]), 0.052, 0.03, k=0.05, tag='leg'))
        for o in (-1, 1):
            P.append(round_cone(Hp + _v([s * 0.02 * o, 0.05, -0.05]), K + _v([s * 0.025 * o, 0.035, 0.0]),
                                0.028, 0.014, k=0.04, tag='leg'))
        # Bony knee: patella + condyles.
        P.append(sphere(K + _v([0, -0.03, 0.012]), 0.034, k=0.02, tag='leg'))
        P.append(sphere(K + _v([s * 0.024, 0.005, 0.0]), 0.033, k=0.02, tag='leg'))
        P.append(sphere(K + _v([-s * 0.024, 0.005, 0.0]), 0.031, k=0.02, tag='leg'))
        # Very long shin; calf, tibia crest, Achilles.
        P.append(round_cone(K, A, 0.038, 0.023, k=0.025, tag='leg'))
        calf = K + (A - K) * 0.25 + _v([0, 0.05, 0])
        sdir = norm(A - K)
        # Along the slanted shin, or its top end sticks out behind the knee like a fin.
        P.append(ellipsoid(calf, [0.032, 0.04, 0.175], rot=frame_from([1, 0, 0], np.cross(sdir, [1, 0, 0])),
                           k=0.06, tag='leg'))
        P.append(round_cone(K + _v([0, -0.03, -0.04]), A + _v([0, -0.022, 0.06]), 0.014, 0.01, k=0.015, tag='leg'))
        P.append(round_cone(calf + _v([0, 0.02, -0.08]), A + _v([0, 0.03, -0.02]), 0.013, 0.011, k=0.015, tag='leg'))
        # Ankle knob (hock) and malleoli.
        P.append(sphere(A + _v([0, 0.012, 0]), 0.044, k=0.02, tag='foot'))
        for o in (-1, 1):
            P.append(sphere(A + _v([o * 0.026, -0.005, -0.012]), 0.019, k=0.012, tag='foot'))
        # Heel bump behind the hock; the heel itself stays lifted off the ground (07 profile).
        heel = A + _v([0, 0.035, -0.06])
        P.append(round_cone(A + _v([0, 0.02, 0.0]), heel, 0.036, 0.032, k=0.02, tag='foot'))

        f = norm([s * 0.12, -1.0, 0.0])
        lat = norm(np.cross(f, [0, 0, 1]))  # points to the outer side for both feet
        if np.dot(lat, [s, 0, 0]) < 0:
            lat = -lat
        B = _v([s * 0.34, -0.09, 0.05])
        # Long sloping metatarsal bundle from the hock down to the ball of the foot.
        fa, fb = A + _v([0, -0.005, -0.03]), B + f * 0.01 + _v([0, 0, 0.016])
        P.append(round_cone(fa, fb, 0.036, 0.028, k=0.03, tag='foot'))
        # Deep but narrow foot (plate 04 side view is heavy, plate 03 front is slim): a flat
        # blade along the metatarsals, tall in profile and thin from the front.
        fdir = norm(fb - fa)
        up_perp = norm(np.cross(lat, fdir))
        if up_perp[2] < 0:
            up_perp = -up_perp
        P.append(ellipsoid((fa + fb) * 0.5 + up_perp * 0.012, [0.026, 0.05, np.linalg.norm(fb - fa) * 0.5],
                           rot=frame_from(lat, up_perp), k=0.03, tag='foot'))
        offsets = [-0.048, -0.019, 0.019, 0.048]       # inner pair | V cleft | outer pair
        fans = [-0.34, -0.11, 0.13, 0.33]
        lengths = [0.15, 0.2, 0.19, 0.135]   # plate 04: long toes splayed flat on the ground
        for j, (o, fan, L) in enumerate(zip(offsets, fans, lengths)):
            tb = B + lat * o + f * (0.012 if j in (1, 2) else 0.0)
            # Tendon-like metatarsal rays fanning out of the bundle.
            P.append(round_cone(A + lat * o * 0.25 + _v([0, -0.02, -0.07]), tb, 0.024, 0.027, k=0.02, tag='foot'))
            d = norm(rot_about(f, [0, 0, 1], fan * (1 if s > 0 else -1)))
            pts = [tb]
            rads = [0.023]
            segs = [(0.45, 0.0205, 0.025), (0.33, 0.018, 0.0215), (0.22, 0.0155, 0.0)]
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
                                'radius': 0.014, 'bend': 0.5, 'part': 'foot_' + side})
        lm['ball_' + side] = B.tolist()
        lm['heel_' + side] = heel.tolist()

    lm['eye_mid'] = E0.tolist()
    lm['pelvis'] = pelvis_c.tolist()
    return P, ex


def _box(v, a, b, soft):
    return np.clip((v - a) / soft, 0, 1) * np.clip((b - v) / soft, 0, 1)


def displace(p):
    """Outward skin relief in metres: the head detail from drekavac_head plus the ribs, abs,
    navel, iliac V lines, knee and elbow creases and limb veins of plates 03 / 04."""
    p = np.asarray(p, dtype=np.float64)
    out = DH.displace(p)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    ax = np.abs(x)

    # Ribs: bars with deep grooves between them, following the rib lines of the cage.
    sel = np.nonzero((z > 1.72) & (z < 2.34) & (ax < 0.21) & (y > -0.31) & (y < 0.26))[0]
    if len(sel):
        q = (p[sel] - RC_C) @ TILT
        kk = np.sqrt(((q / RC_R) ** 2).sum(1))
        near = np.clip(1 - np.abs(kk - 0.975) / 0.14, 0, 1)
        # Plate 04: the ribs run right up the back to the shoulder, so the top two ribs sit
        # in the thicker skin over the top of the cage; allow a deeper shell up there.
        top = np.clip((q[:, 2] - 0.1) / 0.06, 0, 1)
        near = np.maximum(near, top * np.clip(1 - np.abs(kk - 1.08) / 0.3, 0, 1))
        th = np.arctan2(np.abs(q[:, 0]) / RC_R[0], q[:, 1] / RC_R[1])  # 0 at the spine, pi at the sternum
        ph = (0.163 - q[:, 2] - 0.0683 * th / np.pi) / 0.0332            # rib number, 0 = top rib
        th_max = np.pi * (0.85 - 0.09 * np.clip(ph - 6.5, 0, 4))           # low ribs stop short of the front
        m = near * _box(th, 0.17 * np.pi, th_max, 0.06 * np.pi) * _box(ph, -2.45, 9.6, 0.35)
        # The drawn rib lines sweep down toward the front much more steeply (04 profile).
        # A little wander and uneven depth so they read as bone under skin, not a grille.
        line = (0.163 - q[:, 2] - 0.45 * th / np.pi + 0.004 * wave_noise(p[sel], 25.0, seed=61)) / 0.0332
        depth = np.clip(0.75 + 0.35 * wave_noise(p[sel], 18.0, seed=62), 0.35, 1.0)
        out[sel] += 0.005 * m * depth * DH._crease((line + 0.5) * 0.034, 0.034, width=0.24, fold=0.85)
        # Grooves either side of the sternum.
        fr = np.clip((th - 0.8 * np.pi) / (0.08 * np.pi), 0, 1) * _box(ph, -0.5, 6.5, 0.5) * near
        out[sel] -= 0.0022 * fr * np.exp(-((np.abs(q[:, 0]) - 0.014) / 0.0045) ** 2)
    # Shoulder blades: low plates under the skin of the upper back, ridged along the inner edge.
    for s in (-1, 1):
        u = (x - s * 0.095) / 0.055
        v = (z - 2.1) / 0.075
        e = u * u + v * v
        back = np.clip((y - 0.06) / 0.03, 0, 1)
        out += back * (0.005 * np.clip(1 - e, 0, 1) ** 1.5
                       + 0.0015 * np.exp(-((s * u + 0.85) / 0.12) ** 2) * np.clip(1 - v * v, 0, 1))
    # Abdomen: linea alba, three tendon lines across the six-pack, navel.
    m = _box(z, 1.685, 1.9, 0.02) * np.clip((0.064 - ax) / 0.02, 0, 1) * np.clip((0.035 - y) / 0.02, 0, 1)
    rel = 0.3 - np.exp(-(x / 0.0055) ** 2)
    for zi in (1.737, 1.792, 1.848):
        rel -= 0.8 * np.exp(-((z - zi + 0.15 * ax) / 0.0055) ** 2)
    out += 0.0034 * m * rel
    out -= 0.0045 * np.exp(-(x / 0.0065) ** 2 - ((z - 1.745) / 0.0075) ** 2) * (y < 0.04)
    # Iliac V lines from the hip points down to the groin, with the oblique rolling over them.
    for s in (-1, 1):
        dist = DH._seg_dist(s * x, z, (0.13, 1.712), (0.014, 1.572))
        fr = np.clip((0.04 - y) / 0.03, 0, 1) * (s * x > -0.01)
        out += fr * (0.0012 * np.exp(-((dist - 0.012) / 0.01) ** 2) - 0.0026 * np.exp(-(dist / 0.0075) ** 2))
    # Creases across the front of the knees and the back of the elbows.
    for s in (-1, 1):
        for c, ax_dir, side in ((_v([s * 0.285, -0.14, 1.1]), _v([0, 0, 1]), -1.0),
                                (_v([s * 0.5, -0.11, 1.63]), norm(_v([s * 0.155, -0.24, -0.51])), 1.0)):
            r = p - c
            m = np.clip(1 - np.linalg.norm(r, axis=1) / 0.065, 0, 1) ** 2 * np.clip((side * r[:, 1] + 0.005) / 0.01, 0, 1)
            out += 0.001 * m * DH._crease(r @ ax_dir, 0.009)
    # Muscle heads, grooves and tendons along the limbs (plates 03, 04, 06, 07).
    out += LIMB_RELIEF * _limb_relief(p)
    # Buttock: hollow on the side of the hip and a fold where it meets the thigh.
    for s in (-1, 1):
        r = p - _v([s * 0.125, 0.075, 1.6])
        out -= 0.004 * np.exp(-(r[:, 0] / 0.025) ** 2 - (r[:, 1] / 0.035) ** 2 - (r[:, 2] / 0.04) ** 2)
        fold = _box(s * x, 0.03, 0.13, 0.02) * np.clip((y - 0.07) / 0.03, 0, 1)
        out -= 0.0012 * fold * np.exp(-((z - 1.545 + 0.25 * (s * x - 0.07)) / 0.012) ** 2)
    # Iliac crest: a bony ridge curving over the side of the hip with a hollow below it, the
    # oblique rolling over its top, and veins over the flank (plate 04).
    for s in (-1, 1):
        th = np.arctan2(y - 0.06, s * x)           # 0 at the outer side, + toward the back
        # Arches up over the side of the hip and drops steeply to the front point and the back.
        crest_z = 1.665 + 0.065 * np.clip(np.cos(np.clip(th - 0.25, -1.6, 1.6)), 0, 1) ** 1.5
        band = _box(th, -1.0, 1.35, 0.35) * (s * x > 0.03)
        dz = z - crest_z
        band = band * np.clip(np.cos(np.clip(th - 0.25, -1.6, 1.6)) * 1.6, 0, 1)   # fades out front and back
        out += band * (0.0022 * np.exp(-(dz / 0.0065) ** 2) - 0.0018 * np.exp(-((dz + 0.02) / 0.009) ** 2))
    fl = _box(z, 1.6, 1.95, 0.04) * np.clip((ax - 0.07) / 0.03, 0, 1)
    fs = np.nonzero(fl > 0)[0]
    if len(fs):
        out[fs] += 0.0013 * fl[fs] * DH._veins(p[fs] * _v([1.0, 1.0, 0.5]), 34.0, seed=43, width=0.06)
    # Veins over the arms and legs.
    limb = np.maximum(np.clip((1.6 - z) / 0.06, 0, 1), np.clip((ax - 0.24) / 0.03, 0, 1))
    ls = np.nonzero(limb > 0)[0]
    if len(ls):
        # Stretched along z so they run down the limbs; across, they read as seams.
        out[ls] += 0.0009 * limb[ls] * DH._veins(p[ls] * _v([1.0, 1.0, 0.3]), 30.0, seed=41, width=0.07)
    return out


LIMB_RELIEF = 2.6  # plates 06 / 07: lean but strongly cut muscle and tendon


def _seg_dist3(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / ab.dot(ab), 0, 1)
    return np.linalg.norm(p - a - np.outer(t, ab), axis=1)


def _skin_line(d, width=0.007):
    """Ridge profile for a line drawn on the skin: the crest points sit on the surface,
    so d is small right along the line."""
    return np.exp(-(d / width) ** 2)


def _ang(a):
    return (a + np.pi) % (2 * np.pi) - np.pi


def _segment_relief(p, a, b, s, reach, feats, veins=1.0):
    """Relief round the limb segment a->b. feats: (phi, width, t0, t1, amp); phi is measured
    round the bone, 0 = front, +pi/2 = the outer side, pi = the back; amp < 0 cuts a groove."""
    a, b = _v(a), _v(b)
    ax_ = b - a
    L = np.linalg.norm(ax_)
    ax_ = ax_ / L
    fwd = _v([0, -1, 0]) - ax_ * (-ax_[1])
    fwd = fwd / np.linalg.norm(fwd)
    lat = np.cross(ax_, fwd)
    if lat[0] * s < 0:
        lat = -lat
    r = p - a
    t = (r @ ax_) / L
    rad = r - np.outer(r @ ax_, ax_)
    dist = np.linalg.norm(rad, axis=1)
    m = np.clip((reach - dist) / 0.02, 0, 1) * _box(t, -0.05, 1.05, 0.05)
    sel = np.nonzero(m > 0)[0]
    out = np.zeros(len(p))
    if not len(sel):
        return out
    phi = np.arctan2(rad[sel] @ lat, rad[sel] @ fwd)
    tt = t[sel]
    # Wander and uneven strength so the grooves never run dead straight like seams.
    wob = 0.16 * wave_noise(p[sel], 14.0, seed=71) + 0.05 * wave_noise(p[sel], 45.0, seed=72)
    vary = np.clip(0.8 + 0.4 * wave_noise(p[sel], 12.0, seed=73), 0.4, 1.2)
    acc = np.zeros(len(sel))
    for ph0, w, t0, t1, amp in feats:
        u = np.clip((tt - t0) / (t1 - t0), 0, 1)
        # Smooth (C1) ends, or each end leaves a ring across the limb: bellies swell and
        # taper, grooves run long and fade out.
        if amp > 0:
            win = np.sin(np.pi * u) ** 2
        else:
            e = np.clip(np.minimum(u, 1 - u) / 0.25, 0, 1)
            win = e * e * (3 - 2 * e)
        acc += amp * win * vary * np.exp(-(_ang(phi - ph0 + wob) / (1.3 * w)) ** 2)
    # Stringy muscle fibres and veins running along the limb (plates 04, 06, 07): lines in
    # (arc round the bone, length) coordinates, so they follow the limb whatever its angle.
    arc = phi * np.maximum(dist[sel], 0.02)
    along = tt * L
    fib_ph = arc + 0.011 * wave_noise(p[sel], 16.0, seed=74) + 0.004 * wave_noise(p[sel], 45.0, seed=75)
    fib = DH._crease(fib_ph, 0.0105, width=0.18, fold=0.6)
    # Strands start and stop: patches stretched along the bone, so they read as stringy
    # tissue in places and not as an even ribbed sleeve.
    pq = np.stack([arc * 3.0, along * 0.5, dist[sel]], 1)
    fib *= np.clip((wave_noise(pq, 30.0, seed=76) - 0.05) / 0.4, 0, 1)
    ends = np.sin(np.pi * np.clip(tt, 0, 1)) ** 0.6
    acc += 0.0007 * fib * ends
    # Ropey veins: noise zero-lines in a space stretched along the bone.
    vq = np.stack([arc * 1.0, along * 0.22, 0.3 * dist[sel]], 1)
    vn = wave_noise(vq, 60.0, seed=77, octaves=5)
    acc += 0.0016 * veins * np.exp(-(vn / (0.09 * min(veins, 1.4))) ** 2) * ends * np.clip((wave_noise(p[sel], 9.0, seed=78) + 0.3) / 0.5, 0, 1)
    out[sel] = acc * m[sel]
    return out


def _limb_relief(p):
    out = np.zeros(len(p))
    pi = np.pi
    for s in (-1, 1):
        S, E, W = _v([s * 0.215, -0.17, 2.115]), _v([s * 0.5, -0.11, 1.63]), _v([s * 0.655, -0.35, 1.12])
        Hp, K, A = _v([s * 0.118, 0.03, 1.63]), _v([s * 0.285, -0.14, 1.1]), _v([s * 0.33, 0.13, 0.37])
        # Upper arm: biceps and triceps split by grooves down both sides, deltoid edge.
        out += _segment_relief(p, S, E, s, 0.09, [
            (pi / 2, 0.22, 0.25, 0.9, -0.0032), (-pi / 2, 0.22, 0.2, 0.9, -0.0026),
            (0.0, 0.45, 0.4, 0.8, 0.0025), (pi, 0.5, 0.3, 0.75, 0.002),
            (pi * 0.8, 0.18, 0.35, 0.85, -0.0018),
            # big surface veins snaking down the outer and inner arm (plates 04, 06)
            (pi / 2 - 0.35, 0.06, 0.15, 1.0, 0.0022), (-pi / 2 + 0.4, 0.055, 0.25, 1.0, 0.0018)],
            veins=1.8)
        # Forearm: a muscle belly under the elbow, then long tendon cords down to the wrist.
        out += _segment_relief(p, E, W, s, 0.07, [
            (0.9, 0.35, 0.05, 0.42, 0.0028), (-0.8, 0.35, 0.05, 0.38, 0.002),
            (pi / 2 + 0.25, 0.16, 0.1, 0.9, -0.0024), (-pi / 2, 0.16, 0.1, 0.9, -0.0022),
            (-0.5, 0.1, 0.45, 1.0, 0.0018), (-0.15, 0.09, 0.5, 1.0, 0.0016),
            (0.25, 0.1, 0.45, 1.0, 0.0017), (pi - 0.3, 0.1, 0.4, 1.0, 0.0015),
            (pi + 0.3, 0.1, 0.4, 1.0, 0.0015),
            (pi / 2 - 0.2, 0.06, 0.0, 0.95, 0.002), (0.45, 0.05, 0.0, 0.8, 0.0018),
            (-pi / 2 + 0.6, 0.055, 0.05, 0.9, 0.0017)],
            veins=1.8)
        # Thigh: separate quadriceps heads, the long diagonal groove, the outer band,
        # hamstrings split down the back, the teardrop above the inner knee.
        out += _segment_relief(p, Hp, K, s, 0.12, [
            (0.55, 0.15, 0.15, 0.9, -0.0034), (-0.6, 0.15, 0.12, 0.88, -0.0034),
            (pi / 2 + 0.2, 0.16, 0.1, 0.92, -0.0028), (pi, 0.15, 0.2, 0.85, -0.0028),
            (pi + 0.6, 0.14, 0.15, 0.7, -0.002),
            (0.0, 0.4, 0.45, 0.85, 0.003), (-0.85, 0.3, 0.75, 0.95, 0.0032),
            (0.95, 0.3, 0.55, 0.9, 0.0022), (pi - 0.3, 0.35, 0.25, 0.7, 0.0022),
            (pi + 0.3, 0.35, 0.25, 0.7, 0.0022)])
        # Shin: sharp tibia crest with grooves beside it, a split calf belly up high and the
        # Achilles cord low down, with hollows either side.
        out += _segment_relief(p, K, A, s, 0.1, [
            (-0.25, 0.08, 0.06, 0.85, 0.0022), (0.15, 0.14, 0.08, 0.85, -0.0026),
            (-0.65, 0.14, 0.08, 0.7, -0.002),
            (pi, 0.14, 0.05, 0.4, -0.002), (pi - 0.5, 0.4, 0.04, 0.38, 0.0026),
            (pi + 0.5, 0.4, 0.04, 0.38, 0.0026),
            (pi, 0.12, 0.55, 1.0, 0.0028), (pi - 0.55, 0.15, 0.55, 0.98, -0.0024),
            (pi + 0.55, 0.15, 0.55, 0.98, -0.0024), (pi / 2 + 0.2, 0.15, 0.1, 0.8, -0.0018)])
    return out


def refine_level(V):
    """Finer mesh on the head and face (see drekavac_head.refine_level), and once on the
    limbs and hips so the muscle fibres and veins hold."""
    V = np.asarray(V)
    lev = DH.refine_level(V)
    limbs = (V[:, 2] < 1.78) | (np.abs(V[:, 0]) > 0.2)
    lev[limbs & (V[:, 2] > 0.3) & (lev < 1)] = 1
    return lev


def bounds():
    return np.array([-0.78, -0.80, -0.01]), np.array([0.78, 0.36, 2.66])
