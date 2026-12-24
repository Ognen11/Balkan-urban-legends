"""Position-based warps for turning the Blender Studio realistic female base mesh
(CC0, Human Base Meshes bundle v1.4.1) into the legend characters.

All warps are pure functions of the rest position of the base mesh, so the same
warp can be applied to the low-poly game mesh, the high-poly bake mesh, the eye
and teeth meshes and the rig joint positions and they all stay aligned.

Coordinates: metres, Z up, character faces -Y, base mesh feet at Z=0, 1.639 m tall.
"""
import math

import numpy as np

# Landmarks measured on the base mesh (see measure step in build scripts).
EYE_L = np.array([0.0329, -0.1216, 1.5344])
EYE_R = np.array([-0.0328, -0.1202, 1.5344])
NOSE_TIP = np.array([0.0, -0.167, 1.502])
MOUTH = np.array([0.0, -0.150, 1.471])
CHIN = np.array([0.0, -0.145, 1.442])
HEAD_CENTER = np.array([0.0, -0.045, 1.53])

SHOULDER_L = np.array([0.175, 0.012, 1.335])
ELBOW_L = np.array([0.280, 0.030, 1.020])
WRIST_L = np.array([0.375, -0.025, 0.800])
FINGERTIP_L = np.array([0.420, -0.095, 0.700])
HIP_L = np.array([0.090, 0.010, 0.890])
KNEE_L = np.array([0.105, -0.010, 0.480])
ANKLE_L = np.array([0.120, 0.040, 0.085])


def mirror(p):
    return p * np.array([-1.0, 1.0, 1.0])


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def falloff(co, center, radius, scale=(1.0, 1.0, 1.0)):
    """1 at center -> 0 at radius (smooth), optional anisotropic scale."""
    d = np.linalg.norm((co - center) / np.array(scale), axis=1)
    return 1.0 - smoothstep(0.0, radius, d)


def seg_closest(co, a, b):
    ab = b - a
    t = np.clip(((co - a) @ ab) / (ab @ ab), 0.0, 1.0)
    return a + t[:, None] * ab, t


def polyline_closest(co, pts):
    best = None
    best_d = None
    best_t = None
    total = 0.0
    lengths = [np.linalg.norm(pts[i + 1] - pts[i]) for i in range(len(pts) - 1)]
    L = sum(lengths)
    acc = 0.0
    for i in range(len(pts) - 1):
        c, t = seg_closest(co, pts[i], pts[i + 1])
        d = np.linalg.norm(co - c, axis=1)
        tt = (acc + t * lengths[i]) / L
        if best is None:
            best, best_d, best_t = c, d, tt
        else:
            m = d < best_d
            best[m], best_d[m], best_t[m] = c[m], d[m], tt[m]
        acc += lengths[i]
    return best, best_d, best_t


def rot_x(angle):
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rotate_about(co, pivot, angle, weights):
    """Rotate points about the X axis through pivot by angle*weight (per point)."""
    out = co.copy()
    rel = co - pivot
    a = angle * weights
    c, s = np.cos(a), np.sin(a)
    out[:, 1] = pivot[1] + rel[:, 1] * c - rel[:, 2] * s
    out[:, 2] = pivot[2] + rel[:, 1] * s + rel[:, 2] * c
    return out


def side_masks(co):
    return co[:, 0] >= 0.0, co[:, 0] < 0.0


def arm_weight(co):
    """~1 on the arms, 0 on the torso. Uses distance past the shoulder line."""
    w = np.zeros(len(co))
    for sign in (1.0, -1.0):
        flip = np.array([sign, 1, 1])
        pts = [SHOULDER_L * flip, ELBOW_L * flip, WRIST_L * flip, FINGERTIP_L * flip]
        _, d, t = polyline_closest(co, pts)
        side = (co[:, 0] * sign) > 0.12
        # thick near the shoulder, thinner down the arm; fade in past the armpit
        radius = np.interp(t, [0, 0.1, 0.5, 1], [0.075, 0.065, 0.05, 0.06])
        ww = (1 - smoothstep(radius * 0.85, radius * 1.15, d)) * smoothstep(0.03, 0.12, t) * side
        # the shoulder cap blends between torso and arm
        ww = np.maximum(ww, (1 - smoothstep(0.03, 0.09, np.linalg.norm(co - SHOULDER_L * flip, axis=1))) * 0.5 * side)
        w = np.maximum(w, ww)
    return w


def leg_weight(co):
    return 1.0 - smoothstep(0.80, 0.92, co[:, 2])


def head_weight(co):
    return smoothstep(1.39, 1.43, co[:, 2])


def hand_weight(co):
    """Region past the wrist along the forearm direction."""
    w = np.zeros(len(co))
    for wrist, elbow in ((WRIST_L, ELBOW_L), (mirror(WRIST_L), mirror(ELBOW_L))):
        d = (wrist - elbow) / np.linalg.norm(wrist - elbow)
        along = (co - wrist) @ d
        w = np.maximum(w, smoothstep(-0.02, 0.01, along) * arm_weight(co))
    return w


def limb_thin(co, factor_arm, factor_leg, keep_joints=0.25):
    """Pull limb surfaces towards their bone centre line (gaunt limbs, knobbly joints)."""
    out = co.copy()
    for sign in (1.0, -1.0):
        m = np.sign(co[:, 0] + 1e-9) == sign
        flip = np.array([sign, 1, 1])
        arm = [SHOULDER_L * flip, ELBOW_L * flip, WRIST_L * flip]
        leg = [HIP_L * flip, KNEE_L * flip, ANKLE_L * flip]
        for pts, factor, wfun in ((arm, factor_arm, arm_weight), (leg, factor_leg, leg_weight)):
            c, d, t = polyline_closest(co, pts)
            # joints (t near 0.5 for the middle joint) stay thicker -> knobbly
            joint = np.exp(-((t - 0.5) / 0.06) ** 2) * keep_joints
            f = 1.0 - (1.0 - factor) * (1.0 - joint)
            w = wfun(co) * m * (1 - hand_weight(co))
            if wfun is leg_weight:
                w = w * smoothstep(0.10, 0.16, co[:, 2])  # leave feet
            out = out + ((c + (co - c) * f[:, None]) - co) * w[:, None]
    return out


def elongate_hands(co, length=1.3, thin=0.85):
    out = co.copy()
    for sign in (1.0, -1.0):
        flip = np.array([sign, 1, 1])
        wrist, elbow = WRIST_L * flip, ELBOW_L * flip
        d = (wrist - elbow) / np.linalg.norm(wrist - elbow)
        m = (np.sign(co[:, 0] + 1e-9) == sign)
        along = (co - wrist) @ d
        w = smoothstep(-0.01, 0.03, along) * arm_weight(co) * m
        perp = (co - wrist) - along[:, None] * d
        new = wrist + d * (along * length)[:, None] + perp * thin
        # fingers past the knuckles stretch the most
        out = out + (new - co) * w[:, None]
    return out


def body_age(co, gaunt=1.0):
    """Old, starved body: narrow waist and chest, flat sagging breasts, bony shoulders, thin neck."""
    out = co.copy()
    z = co[:, 2]
    torso = (1 - arm_weight(co)) * (1 - head_weight(co))
    # waist and hips thinner
    w = smoothstep(0.85, 0.98, z) * (1 - smoothstep(1.25, 1.35, z)) * torso
    out[:, 0] -= co[:, 0] * 0.12 * gaunt * w
    out[:, 1] -= (co[:, 1] - 0.0) * 0.10 * gaunt * w
    # breasts: flatten and drop
    for sx in (1, -1):
        c = np.array([0.09 * sx, -0.10, 1.22])
        b = falloff(co, c, 0.085, (1.0, 0.8, 1.0)) * torso
        out[:, 1] += 0.030 * b * gaunt
        out[:, 2] -= 0.035 * b * gaunt
    # thin neck
    neck = smoothstep(1.34, 1.38, z) * (1 - smoothstep(1.43, 1.46, z))
    out[:, 0] -= co[:, 0] * 0.15 * neck
    out[:, 1] -= (co[:, 1] + 0.02) * 0.12 * neck
    # sloped shoulders
    sh = smoothstep(0.09, 0.17, np.abs(co[:, 0])) * falloff(co, np.array([0, 0, 1.34]), 0.22, (1.6, 1, 0.6))
    out[:, 2] -= 0.025 * sh * gaunt
    return out


def dowager_hump(co, amount=1.0):
    """Bony hump between the shoulder blades and a sunken chest (severe kyphosis)."""
    out = co.copy()
    aw = arm_weight(co)
    hump = falloff(co, np.array([0.0, 0.07, 1.30]), 0.11, (1.5, 0.8, 1.0)) * (1 - aw) * (co[:, 1] > 0.0)
    out[:, 1] += 0.035 * amount * hump
    out[:, 2] += 0.010 * amount * hump
    chest = falloff(co, np.array([0.0, -0.10, 1.26]), 0.12, (1.6, 1.0, 1.0)) * (1 - aw)
    out[:, 1] += 0.012 * amount * chest
    # shoulders roll forward
    for sx in (1, -1):
        sh = falloff(co, SHOULDER_L * np.array([sx, 1, 1]), 0.08)
        out[:, 1] -= 0.018 * amount * sh
    return out


def stout(co, amount=1.0):
    """Heavy-set old woman: broad torso, big low belly, wide hips, heavy sagging chest,
    thick neck with jowls. Hands and face are left alone."""
    out = co.copy()
    z = co[:, 2]
    aw = arm_weight(co)
    torso = (1 - aw) * (1 - head_weight(co)) * smoothstep(0.62, 0.80, z)
    # spread the torso around its centre line
    cy = 0.02
    band = smoothstep(0.70, 0.88, z) * (1 - smoothstep(1.30, 1.40, z))
    out[:, 0] += co[:, 0] * 0.30 * amount * band * torso
    out[:, 1] += (co[:, 1] - cy) * 0.30 * amount * band * torso
    # big, low-slung belly
    belly = falloff(co, np.array([0.0, -0.11, 1.02]), 0.20, (1.2, 0.8, 1.0)) * torso
    out[:, 1] -= 0.075 * amount * belly
    out[:, 2] -= 0.025 * amount * belly
    # wide hips and heavy behind
    hips = falloff(co, np.array([0.0, 0.05, 0.90]), 0.22, (1.4, 1.0, 0.8)) * (1 - aw)
    out[:, 0] += co[:, 0] * 0.22 * amount * hips
    out[:, 1] += np.clip(co[:, 1] - 0.0, 0, None) * 0.6 * amount * hips
    # heavy, sagging chest
    for sx in (1, -1):
        b = falloff(co, np.array([0.09 * sx, -0.10, 1.22]), 0.10, (1.0, 0.8, 1.0)) * torso
        out[:, 1] -= 0.035 * amount * b
        out[:, 2] -= 0.055 * amount * b
        out[:, 0] += sx * 0.012 * amount * b
    # thick neck, double chin and jowls
    neck = smoothstep(1.33, 1.36, z) * (1 - smoothstep(1.38, 1.41, z))
    out[:, 0] += co[:, 0] * 0.22 * amount * neck
    out[:, 1] += (co[:, 1] + 0.02) * 0.18 * amount * neck
    # (no double chin or jowls: the face stays gaunt and drawn like the references)

    # thick upper arms and thighs (fat hangs below the upper arm)
    for sx in (1, -1):
        f = np.array([sx, 1, 1])
        c, d, t = polyline_closest(co, [SHOULDER_L * f, ELBOW_L * f, WRIST_L * f])
        upper = aw * (1 - smoothstep(0.35, 0.55, t)) * ((co[:, 0] * sx) > 0.1)
        out += (co - c) * (0.35 * amount * upper)[:, None]
        out[:, 2] -= 0.012 * amount * upper * (co[:, 2] < c[:, 2])
        c, d, t = polyline_closest(co, [HIP_L * f, KNEE_L * f, ANKLE_L * f])
        thigh = (1 - aw) * leg_weight(co) * (1 - smoothstep(0.35, 0.5, t)) * ((co[:, 0] * sx) > 0.0)
        out += (co - c) * (0.30 * amount * thigh)[:, None]
    return out


def crone_face(co, k=1.0):
    """Sculpt the base head into an old, starving crone with a long hooked nose."""
    out = co.copy()
    hw = head_weight(co)

    def push(center, radius, delta, scale=(1, 1, 1)):
        nonlocal out
        w = falloff(co, np.array(center), radius, scale) * hw * k
        out = out + w[:, None] * np.array(delta)

    # long hooked nose: tip forward and down, bridge hump, narrow wings
    # (narrow radius in x so it stays a blade-like nose, not a bulb)
    push((0, -0.165, 1.500), 0.022, (0, -0.015, -0.015), (0.9, 1.0, 1.1))   # tip forward/down
    push((0, -0.157, 1.520), 0.015, (0, -0.008, 0.000), (0.7, 1.0, 1.0))    # bridge hump
    push((0, -0.163, 1.492), 0.010, (0, -0.002, -0.006), (1.0, 1.0, 0.8))   # hooked under-tip
    # pointed tip: narrow the end of the nose and draw it out into a sharp, downturned point
    tip_w = falloff(co, np.array([0, -0.168, 1.499]), 0.022, (1.0, 1.2, 1.0)) * hw * k
    out[:, 0] -= co[:, 0] * 0.42 * tip_w
    push((0, -0.170, 1.498), 0.009, (0, -0.012, -0.009), (1.2, 1.0, 1.0))
    push((0, -0.168, 1.494), 0.008, (0, -0.004, -0.006), (1.4, 1.0, 1.0))
    # deep eye sockets and heavy brow
    for sx in (1, -1):
        e = EYE_L * np.array([sx, 1, 1])
        push(e + np.array([0, 0.0, -0.014]), 0.022, (0, 0.009, -0.002))       # sunken under-eye hollow
        push(e + np.array([0, 0.004, 0.012]), 0.016, (0, 0.004, 0.0))           # deep-set eyes under the brow
        push(e + np.array([sx * 0.012, -0.004, 0.018]), 0.026, (0, -0.004, -0.006))  # brow overhang
        push(e + np.array([sx * 0.030, 0.012, 0.004]), 0.022, (-sx * 0.004, 0.006, 0))   # sunken temples
        # sunken cheeks under cheekbones, cheekbones prominent
        push((sx * 0.046, -0.112, 1.478), 0.028, (-sx * 0.006, 0.011, 0))     # deep hollow cheeks
        push((sx * 0.040, -0.120, 1.495), 0.014, (-sx * 0.002, 0.004, 0))     # hollow under the cheekbone
        push((sx * 0.056, -0.108, 1.512), 0.020, (sx * 0.0035, -0.004, 0))  # sharp cheekbones
        # jowls sagging
        push((sx * 0.045, -0.115, 1.452), 0.022, (0, 0.0, -0.008))
        # large droopy ears
        ear = np.array([sx * 0.074, -0.040, 1.520])
        w = falloff(co, ear, 0.040, (0.6, 1.0, 1.0)) * hw * (np.abs(co[:, 0]) > 0.062)
        out = out + w[:, None] * ((co - ear) * 0.35 + np.array([sx * 0.004, 0.004, -0.014]))
    # toothless, sunken mouth and jutting chin
    push((0, -0.150, 1.472), 0.022, (0, 0.004, 0.002), (1.5, 1, 0.8))
    push((0, -0.145, 1.445), 0.020, (0, -0.004, 0.003), (1.2, 1, 1))
    # strong, jutting chin that curls up towards the nose (classic crone profile)
    push((0, -0.142, 1.440), 0.026, (0, -0.009, 0.004), (1.1, 1.0, 1.0))
    push((0, -0.146, 1.436), 0.013, (0, -0.003, 0.002), (1.4, 1.0, 1.0))
    # thin, bloodless lips: squash both lips towards the mouth line and tuck them in
    lips = falloff(co, MOUTH + np.array([0, -0.004, -0.0015]), 0.017, (1.9, 0.7, 0.75)) * hw * k
    out[:, 2] -= (co[:, 2] - 1.4695) * 0.38 * lips
    out[:, 1] += 0.0035 * lips
    # narrower jaw
    jaw = hw * smoothstep(1.50, 1.44, co[:, 2]) * (co[:, 1] < -0.02)
    out[:, 0] -= co[:, 0] * 0.07 * jaw * k
    # slightly taller, narrower skull
    top = smoothstep(1.55, 1.64, co[:, 2]) * hw
    out[:, 2] += (co[:, 2] - 1.55) * 0.06 * top * k
    out[:, 0] -= co[:, 0] * 0.04 * hw * k
    return out


def ghost_face(co, k=1.0):
    """Gaunt, hollow-cheeked young woman for the Serbian Dancing Lady."""
    out = co.copy()
    hw = head_weight(co)

    def push(center, radius, delta, scale=(1, 1, 1)):
        nonlocal out
        w = falloff(co, np.array(center), radius, scale) * hw * k
        out = out + w[:, None] * np.array(delta)
    for sx in (1, -1):
        e = EYE_L * np.array([sx, 1, 1])
        push(e + np.array([0, 0, -0.013]), 0.018, (0, 0.004, -0.001))
        push((sx * 0.044, -0.113, 1.478), 0.028, (-sx * 0.004, 0.006, 0))
        push((sx * 0.056, -0.108, 1.512), 0.018, (sx * 0.0015, -0.002, 0))
    push((0, -0.145, 1.445), 0.02, (0, -0.002, -0.003))
    # small, delicate nose: shrink it towards its root on the face and tip it up a touch
    nose_root = np.array([0.0, -0.140, 1.505])
    nw = falloff(co, np.array([0.0, -0.158, 1.500]), 0.026, (1.3, 1.0, 1.1)) * hw * k
    out += (nose_root - co) * (0.24 * nw)[:, None]
    push((0, -0.165, 1.497), 0.010, (0, 0.002, 0.002))
    # thinner, narrower lips (still a young woman's mouth, just not full)
    lips = falloff(co, MOUTH + np.array([0, -0.004, -0.0015]), 0.016, (1.8, 0.7, 0.75)) * hw * k
    out[:, 2] -= (co[:, 2] - 1.4695) * 0.62 * lips
    out[:, 0] -= co[:, 0] * 0.12 * lips
    out[:, 1] += 0.0035 * lips
    out[:, 0] -= co[:, 0] * 0.03 * hw * smoothstep(1.50, 1.44, co[:, 2]) * k
    return out


def hunch(co, back=0.62, head_lift=0.55, arm_hang=1.0):
    """Bend the spine forward from the lower back, lift the head to look ahead, let arms hang.

    back: forward bend in radians, spread over the lower back to the shoulders.
    """
    z = co[:, 2]
    # 1. spine bend: weight rises from z=0.95 to 1.38 (progressive, so the curve is smooth)
    aw0 = arm_weight(co)
    wb_sh = float(smoothstep(0.92, 1.40, np.array([SHOULDER_L[2]]))[0])
    wb = smoothstep(0.92, 1.40, z) * (1 - aw0) + wb_sh * aw0  # arms move rigidly with the shoulder
    pivot = np.array([0.0, 0.05, 0.95])
    # forward bend for a -Y facing character: positive angle about X moves +Z towards -Y
    out = rotate_about(co, pivot, back, wb)
    # 2. head counter-rotation about the base of the neck (after bend)
    neck_base = rotate_about(np.array([[0.0, 0.0, 1.38]]), pivot, back, np.array([1.0]))[0]
    wh = smoothstep(1.37, 1.46, z)
    out = rotate_about(out, neck_base, -head_lift, wh)
    # 3. arms: undo the bend so they hang towards the ground from the (moved) shoulders
    if arm_hang:
        aw = arm_weight(co) * arm_hang
        for sign in (1.0, -1.0):
            m = (np.sign(co[:, 0] + 1e-9) == sign)
            sh = SHOULDER_L * np.array([sign, 1, 1])
            sh_new = rotate_about(sh[None], pivot, back, smoothstep(0.92, 1.40, np.array([sh[2]])))[0]
            w = aw * m
            out = rotate_about(out, sh_new, -back * 0.85, w)
    return out


def apply(co, steps):
    for fn, kwargs in steps:
        co = fn(co, **kwargs)
    return co
