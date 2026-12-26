"""The Karakundzula's body as signed distances in metres, meshed with OpenVDB.

A starved thing with its skin stretched over the bones: torn grin, sunk eyes, no nose, ribs over an empty belly, arms
to its knees. Faces -Y, 2.2 m tall. Only its right half (x < 0) is described; warp() then makes it crooked.
"""
import numpy as np
import openvdb as vdb

V = lambda *p: np.array(p, float)
ramp = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1)
gauss = lambda x, w: np.exp(-(x / w) ** 2)
unit = lambda v: v / np.linalg.norm(v)

# joints, shared with karakundzula_rig.py
SHOULDER, ELBOW, WRIST = V(-.275, .06, 1.59), V(-.37, .13, 1.15), V(-.42, -.02, .715)
HIP, KNEE, ANKLE = V(-.125, .04, .92), V(-.185, .0, .50), V(-.21, .07, .115)
BALL, TOE = V(-.23, -.10, .03), V(-.24, -.19, .02)
HAND_D = unit(V(0, -.22, -1))  # along the hand, out of the palm, towards the thumb
HAND_N = V(.4, 1, 0)
HAND_N = unit(HAND_N - HAND_N @ HAND_D * HAND_D)
HAND_A = np.cross(HAND_D, HAND_N)
PALM = .135
FINGERS = (('Index', .040, .195), ('Middle', .014, .225), ('Ring', -.013, .21), ('Pinky', -.038, .165))

EYE, EYE_R = V(-.0365, -.115, 2.012), .0165
MOUTH_C, MOUTH_X, MOUTH_Y = -.055, .070, .090  # the grin runs round an ellipse seen from above
MOUTH_T = np.radians(100)


def at_hand(along, across, palm):
    return WRIST + HAND_D * along + HAND_A * across + HAND_N * palm


def finger(across, length):
    """Joints of one finger, base to tip."""
    way = unit(HAND_D + .10 * HAND_A * across / .04)
    points, angle = [at_hand(PALM, across, -.004)], 0.0
    for part, bend in ((.42, .22), (.33, .42), (.25, .35)):
        angle += bend
        points.append(points[-1] + unit(np.cos(angle) * way + np.sin(angle) * HAND_N) * length * part)
    return points


def thumb():
    way = unit(HAND_D * .75 + HAND_A * .55 + HAND_N * .4)
    points = [at_hand(.035, .034, .012)]
    for length in (.065, .055, .042):
        points.append(points[-1] + way * length)
        way = unit(way + HAND_N * .28)
    return points


def lips(t):
    """Height of the upper and lower edge of the mouth, t from the middle (0) to a corner (1)."""
    t = np.minimum(np.abs(t), 1)
    return 1.931 + .040 * t ** 2.2, 1.853 + .110 * t ** 1.9


def mouth_at(x, y):
    u, v = x / MOUTH_X, -(y - MOUTH_C) / MOUTH_Y
    return np.hypot(u, v), np.arctan2(u, v) / MOUTH_T


def mouth_point(t, r, z):
    return V(r * MOUTH_X * np.sin(t * MOUTH_T), MOUTH_C - r * MOUTH_Y * np.cos(t * MOUTH_T), z)


# ---- shapes: (low corner, high corner, distance)

def ball(c, r, turn=(0, 0, 0)):
    c, r = V(*c), np.broadcast_to(np.asarray(r, float), 3)
    a, b, g = np.radians(turn)
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    Z = np.array([[np.cos(g), -np.sin(g), 0], [np.sin(g), np.cos(g), 0], [0, 0, 1]])
    R = Z @ Y @ X

    def f(x, y, z):
        q = [R[0, i] * (x - c[0]) + R[1, i] * (y - c[1]) + R[2, i] * (z - c[2]) for i in range(3)]
        k = np.sqrt(sum((a / s) ** 2 for a, s in zip(q, r)))
        return k * (k - 1) / np.maximum(np.sqrt(sum((a / s ** 2) ** 2 for a, s in zip(q, r))), 1e-9)
    reach = np.abs(R) @ r
    return c - reach, c + reach, f


def rope(points, radii):
    """A bent tube that changes thickness."""
    p = [V(*q) for q in points]
    r = np.broadcast_to(np.asarray(radii, float), len(p))

    def f(x, y, z):
        best = None
        for a, b, ra, rb in zip(p, p[1:], r, r[1:]):
            w = b - a
            s = np.clip(((x - a[0]) * w[0] + (y - a[1]) * w[1] + (z - a[2]) * w[2]) / (w @ w), 0, 1)
            d = np.sqrt((x - a[0] - s * w[0]) ** 2 + (y - a[1] - s * w[1]) ** 2 + (z - a[2] - s * w[2]) ** 2) - ra - s * (rb - ra)
            best = d if best is None else np.minimum(best, d)
        return best
    return np.min(p, 0) - r.max(), np.max(p, 0) + r.max(), f


def anatomy():
    """Two lists of (shape, 'add' | 'cut' | 'push', softness): what the skin is stretched over, then what is cut into it
    or keeps its own shape, like the hands."""
    under, over = [], []
    ops = under
    add = lambda shape, k=.02: ops.append((shape, 'add', k))
    cut = lambda shape, k=.012: ops.append((shape, 'cut', k))
    push = lambda lo, hi, f: ops.append(((V(*lo), V(*hi), f), 'push', 0))

    # ---- skull
    add(ball((0, -.040, 2.075), (.080, .106, .092)))
    add(ball((0, .010, 2.045), (.074, .075, .080)), .03)
    add(ball((0, -.062, 1.905), (.064, .078, .095)), .03)            # what is left of the lower face
    add(ball((0, -.105, 1.958), (.046, .046, .036)), .02)            # upper jaw
    cut(ball((-.094, -.075, 2.040), (.022, .038, .036)), .03)        # temple
    cut(ball((-.084, -.066, 1.925), (.027, .044, .040)), .03)        # cheek
    add(rope([(-.074, -.108, 2.036), (-.050, -.136, 2.047), (-.018, -.146, 2.036), (0, -.143, 2.031)], [.008, .0115, .012, .009]), .014)
    add(ball((0, -.082, 1.990), (.064, .062, .060)), .03)
    add(rope([(-.070, -.085, 1.985), (-.066, -.035, 1.885)], [.010, .013]), .02)
    add(rope([(-.020, -.137, 1.978), (-.048, -.131, 1.980), (-.069, -.105, 1.986), (-.082, -.060, 1.996)], [.007, .0095, .0105, .008]), .014)
    # jaw, hanging too low
    add(rope([(-.072, -.010, 1.955), (-.066, -.028, 1.875), (-.038, -.098, 1.822), (-.012, -.128, 1.812), (0, -.130, 1.812)],
             [.012, .015, .014, .016, .017]), .018)


    # ---- neck
    add(rope([(0, .045, 1.64), (0, .020, 1.76), (0, -.002, 1.90)], [.056, .047, .050]), .03)
    add(rope([(-.058, -.004, 1.925), (-.045, -.022, 1.80), (-.017, -.052, 1.655)], [.011, .0085, .009]), .010)
    add(rope([(-.030, .030, 1.86), (-.075, .055, 1.70)], [.014, .012]), .018)
    add(rope([(0, -.050, 1.855), (0, -.044, 1.77), (0, -.036, 1.66)], [.013, .0145, .012]), .008)
    add(rope([(-.03, .065, 1.80), (-.12, .085, 1.68), (-.235, .075, 1.63)], [.026, .026, .020]), .035)

    # ---- ribcage
    add(ball((0, .035, 1.415), (.152, .118, .225)), .02)
    add(ball((0, .035, 1.56), (.125, .090, .100)), .05)

    add(rope([(0, -.076, 1.36), (-.055, -.078, 1.295), (-.105, -.048, 1.235), (-.138, .010, 1.205)], [.009, .0105, .0105, .008]), .014)
    add(rope([(0, -.052, 1.625), (0, -.080, 1.52), (0, -.085, 1.37)], [.012, .011, .010]), .012)
    add(rope([(-.055, -.048, 1.525), (-.150, -.030, 1.560), (-.250, .035, 1.585)], [.026, .024, .026]), .03)
    add(rope([(-.255, .085, 1.560), (-.170, .100, 1.440), (-.110, .100, 1.290)], [.026, .026, .022]), .03)
    add(ball((-.150, .060, 1.605), (.110, .046, .042)), .03)
    add(rope([(-.012, -.052, 1.640), (-.085, -.070, 1.652), (-.165, -.035, 1.662), (-.255, .035, 1.640)], [.0125, .0095, .0095, .012]), .010)
    cut(ball((-.095, -.018, 1.690), (.050, .026, .026), (0, -8, 0)), .025)
    add(ball((-.105, -.022, 1.628), (.135, .046, .024), (0, 0, -8)), .015)  # skin sunk behind the collarbone, never a hole

    # ---- back
    add(ball((-.110, .142, 1.505), (.058, .016, .092), (8, -10, -14)), .018)
    add(rope([(-.045, .150, 1.575), (-.140, .165, 1.600), (-.262, .085, 1.635)], [.008, .011, .013]), .014)
    add(rope([(-.085, .170, 1.420), (-.055, .168, 1.55)], [.011, .008]), .014)
    line = np.array([(1.80, .070), (1.70, .118), (1.55, .160), (1.40, .168), (1.25, .140), (1.12, .110), (1.0, .125), (.94, .132)])[::-1]
    for z in np.arange(.95, 1.79, .043):
        y = np.interp(z, line[:, 0], line[:, 1])
        add(rope([(0, y - .035, z + .008), (0, y - .002, z), (0, y + .006, z - .007)], [.014, .0095, .0065]), .010)
    add(rope([(-.030, .125, 1.45), (-.026, .092, 1.18), (-.030, .105, .98)], [.022, .022, .022]), .025)

    # ---- the empty belly and the hips
    add(ball((0, .045, 1.235), (.122, .088, .085)), .04)
    add(ball((0, .062, 1.13), (.106, .056, .190)), .035)
    add(ball((0, .045, .945), (.112, .070, .078)), .04)
    add(rope([(-.040, .118, 1.015), (-.100, .085, 1.050), (-.142, .025, 1.035), (-.140, -.022, .995), (-.122, -.036, .965)],
             [.013, .013, .0125, .013, .011]), .014)
    cut(ball((-.050, -.055, 1.005), (.050, .045, .060)), .035)
    add(ball((-.095, .040, .955), (.056, .060, .070)), .03)
    add(ball((-.070, .098, .895), (.050, .038, .066), (0, 0, -15)), .03)
    add(rope([(0, -.020, .905), (-.05, -.018, .925)], [.020, .014]), .02)

    # ---- arms
    S, E, W = SHOULDER, ELBOW, WRIST
    add(ball(S + V(.006, -.004, .030), (.036, .038, .030)), .020)
    add(ball(S + V(-.014, 0, -.045), (.034, .042, .082), (0, 8, 0)), .025)
    add(rope([S, S * .5 + E * .5, E], [.036, .031, .028]), .02)
    add(ball(S * .5 + E * .5 + V(.006, -.018, 0), (.026, .027, .100), (6, 10, 0)), .018)
    add(rope([S + V(-.01, .02, -.04), S * .4 + E * .6 + V(-.004, .026, 0), E + V(0, .012, .01)], [.018, .018, .008]), .014)
    add(ball(E, (.029, .027, .034)), .014)
    add(ball(E + V(-.004, .026, -.004), (.0135, .015, .020)), .010)
    add(ball(E + V(.024, .0, .006), .0125), .010)
    add(rope([E + V(-.012, .008, 0), E * .5 + W * .5 + V(-.013, .010, 0), W + V(-.017, .006, .01)], [.025, .0195, .0140]), .010)
    add(rope([E + V(.012, -.006, -.01), E * .5 + W * .5 + V(.012, -.006, 0), W + V(.016, -.004, .01)], [.025, .0195, .0145]), .010)
    add(ball(E * .74 + W * .26 + V(0, -.012, 0), (.030, .030, .080), (-20, 6, 0)), .02)
    add(rope([E * .5 + W * .5 + V(0, -.022, 0), W + HAND_N * .014], [.007, .005]), .008)
    add(ball(W + V(-.021, .008, .012), .0125), .008)
    add(ball(W, (.026, .019, .026)), .012)

    # ---- legs
    H, K, A = HIP, KNEE, ANKLE
    add(ball(H + V(-.030, .006, .0), (.026, .032, .036)), .025)
    add(rope([H, H * .5 + K * .5, K + V(0, .01, .02)], [.060, .050, .037]), .03)
    add(ball(H * .5 + K * .5 + V(-.012, -.026, -.01), (.026, .023, .130), (-4, 8, 0)), .02)
    add(rope([H + V(.045, .0, -.02), K + V(.020, .012, .02)], [.024, .012]), .018)
    add(rope([H + V(-.02, .045, -.05), K + V(-.022, .030, .0)], [.020, .008]), .014)
    add(ball(K + V(0, .006, 0), (.036, .034, .040)), .018)
    add(ball(K + V(0, -.030, .008), (.021, .013, .025)), .008)
    add(ball(K + V(-.028, .008, -.028), .012), .010)
    add(rope([K + V(.003, -.012, -.03), K * .5 + A * .5 + V(.004, -.012, 0), A + V(.006, -.008, .02)], [.030, .0225, .0195]), .012)
    add(rope([K + V(-.022, .012, -.03), A + V(-.020, .008, .02)], [.011, .009]), .012)
    add(ball(K * .68 + A * .32 + V(0, .032, 0), (.036, .037, .105), (10, 4, 0)), .022)
    add(rope([K * .45 + A * .55 + V(0, .040, 0), A + V(0, .042, -.02)], [.012, .0085]), .012)
    add(ball(A + V(-.025, .006, -.004), .0135), .008)
    add(ball(A + V(.024, -.002, .006), .0135), .008)
    add(ball(A, (.027, .032, .030)), .012)

    # ---- face, over the skin
    ops = over
    cut(ball((-.0365, -.156, 2.011), (.0275, .036, .0235), (0, -10, 0)), .010)
    cut(ball((-.084, -.090, 1.945), (.021, .040, .026), (0, 0, 20)), .03)
    add(ball(EYE, EYE_R + .0032), .006)

    def staring(x, y, z):  # lids drawn back from most of the eyeball
        u, w = (x - EYE[0]) / .0150, z - EYE[2]
        rim = np.maximum(np.maximum(w - .0098 * (1 - u * u) - .0012, -w - .0104 * (1 - u * u)), (np.abs(u) - 1) * .015)
        ball_ = np.sqrt((x - EYE[0]) ** 2 + (y - EYE[1]) ** 2 + w * w)
        return np.maximum(np.maximum(rim, y - EYE[1]), EYE_R - .0015 - ball_)
    ops.append(((EYE - .025, EYE + .025, staring), 'cut', .001))
    # the nose has gone: a stub of bone over two holes
    add(rope([(0, -.145, 2.030), (0, -.160, 2.000), (0, -.163, 1.990)], [.008, .0085, .006]), .012)
    cut(ball((-.0085, -.160, 1.972), (.0072, .030, .0165), (0, 14, 0)), .004)
    cut(ball((0, -.172, 1.968), (.013, .012, .014)), .006)
    def hole(x, y, z):
        r, t = mouth_at(x, y)
        up, low = lips(t)
        return np.maximum(np.maximum(np.maximum(z - up, low - z), (np.abs(t) - 1) * .12), np.maximum(.50 - r, r - 1.8) * .075)
    ops.append(((V(-.14, -.23, 1.83), V(.01, .03, 1.99), hole), 'cut', .005))
    cut(ball((0, -.052, 1.902), (.044, .060, .036)), .008)

    def gum(x, y, z):
        r, t = mouth_at(x, y)
        up, low = lips(t)
        root = .0016 * np.cos(np.arctan2(x / MOUTH_X, -(y - MOUTH_C) / MOUTH_Y) * 13)
        flat = (r - .83) * .078
        d = np.minimum(np.hypot(flat, np.maximum(np.abs(z - up - .002) - .007, 0)), np.hypot(flat, np.maximum(np.abs(z - low + .002) - .007, 0)))
        return np.where(np.abs(t) < .93, d - .0065 - root, .05)
    ops.append(((V(-.10, -.16, 1.82), V(.01, .03, 1.99), gum), 'add', .004))
    add(rope([(0, -.010, 1.872), (-.004, -.070, 1.876), (0, -.112, 1.868)], [.019, .017, .010]), .006)  # tongue

    push((-.03, -.09, 1.66), (.0, -.02, 1.83), lambda x, y, z: .0016 * np.cos(z * 2 * np.pi / .015) * gauss(x, .014) * ramp(-y, .03, .05))
    for z in np.arange(.97, 1.79, .043):
        y = np.interp(z, line[:, 0], line[:, 1])
        add(rope([(0, y - .012, z + .010), (0, y + .004, z), (0, y + .008, z - .010)], [.010, .0085, .0060]), .008)
    add(rope([(-.058, .168, 1.585), (-.140, .176, 1.603), (-.235, .115, 1.632)], [.006, .008, .008]), .012)
    add(rope([(-.055, .166, 1.570), (-.085, .182, 1.415), (-.135, .150, 1.47)], [.006, .009, .006]), .012)

    def ribs(x, y, z):
        front = ramp(-y, -.02, .06)
        across = np.abs(x)
        s = z - .50 * (y - .03) - .75 * front * np.maximum(.095 - across, 0)
        wave = np.cos((s - 1.40) * 2 * np.pi / .0385)
        edge = 1.205 + 1.05 * front * np.maximum(.14 - across, 0)  # the arch under the ribs
        here = ramp(z, edge, edge + .02) * ramp(-z, -1.60, -1.54) * ramp(across, .014, .030) * ramp(.20 - across, 0, .01)
        here = here * (1 - .8 * ramp(y, .07, .11) * ramp(z, 1.36, 1.42)) * (1 - .6 * ramp(y, .07, .11))
        return -.0056 * here * (np.sign(wave) * np.abs(wave) ** .8 - .25)
    push((-.20, -.13, 1.19), (0, .20, 1.62), ribs)
    # ---- hands: bones, tendons and knuckles
    add(rope([at_hand(.01, 0, 0), at_hand(.07, 0, .004)], [.021, .020]), .015)
    for name, across, length in FINGERS:
        p = finger(across, length)
        add(rope([at_hand(.012, across * .42, -.002), at_hand(PALM * .6, across * .85, -.004), p[0]], [.0110, .0092, .0105]), .012)
        add(rope(p, [.0098, .0088, .0078, .0058]), .006)
        add(ball(p[0] - HAND_N * .004, .0128), .007)
        add(ball(p[1] - HAND_N * .0015, .0117), .006)
        add(ball(p[2] - HAND_N * .001, .0102), .005)
        add(rope([at_hand(.02, across * .4, -.012), p[0] - HAND_N * .013], [.0035, .0040]), .005)
    p = thumb()
    add(rope(p, [.0150, .0115, .0098, .0070]), .010)
    add(ball(p[1], .0135), .006)
    add(ball(p[2], .0115), .005)
    add(ball(at_hand(.060, .026, .012), (.018, .018, .030)), .015)

    # ---- feet
    add(rope([A + V(0, .010, -.01), A + V(0, .024, -.083)], [.028, .031]), .02)
    add(rope([A + V(0, -.01, -.02), BALL + V(0, .02, .018)], [.032, .022]), .025)
    for i, across in enumerate((.040, .017, -.004, -.023, -.040)):
        ball_ = V(BALL[0] + across, -.088 + abs(across - .01) * .45, .022)
        tip = ball_ + V(across * .5, (-.095, -.100, -.092, -.080, -.066)[i], -.008)
        middle = (ball_ + tip) / 2 + V(0, 0, .013)
        r = .0145 if i == 0 else .0112
        add(rope([A + V(across * .4, -.02, -.055), ball_], [.012, r]), .012)
        add(rope([ball_, middle, tip], [r, r * .9, r * .68]), .007)
        add(ball(middle + V(0, 0, .002), r * 1.05), .005)
    return under, over


def toes():
    out = []
    for i, across in enumerate((.040, .017, -.004, -.023, -.040)):
        base = V(BALL[0] + across, -.088 + abs(across - .01) * .45, .022)
        tip = base + V(across * .5, (-.095, -.100, -.092, -.080, -.066)[i], -.008)
        out.append(((base + tip) / 2 + V(0, 0, .013), tip, .0145 if i == 0 else .0112))
    return out


def noise(p, cell, seed=0):
    """Smooth noise, -1 to 1."""
    table = np.random.default_rng(seed).random(8192).astype('f') * 2 - 1
    q = (p / cell).astype('f')
    base = np.floor(q)
    f = q - base
    f = f * f * (3 - 2 * f)
    i = base.astype(np.int64)
    total = np.zeros(len(p), 'f')
    for c in range(8):
        o = c & 1, c >> 1 & 1, c >> 2 & 1
        key = ((i[:, 0] + o[0]) * 73856093 ^ (i[:, 1] + o[1]) * 19349663 ^ (i[:, 2] + o[2]) * 83492791) & 8191
        weight = np.prod([f[:, a] if o[a] else 1 - f[:, a] for a in range(3)], 0)
        total += table[key] * weight
    return total


def warp(p):
    """Nothing alive is this lopsided: the jaw hangs to one side, one eye sits lower, one shoulder is dropped."""
    p = np.array(p, float)
    x, y, z = p.T.copy()
    head = ramp(z, 1.80, 1.86) * ramp(-np.abs(x), -.16, -.12)
    jaw = head * ramp(-z, -1.955, -1.84) * ramp(-y, -.02, .07)
    p[:, 0] += .011 * jaw + .004 * head * ramp(z, 1.98, 2.10)
    p[:, 2] += -.006 * jaw * ramp(x, -.03, .06)
    p[:, 2] += -.0045 * head * gauss(x - .037, .022) * gauss(z - 2.012, .03)
    trunk = ramp(z, 1.0, 1.35) * ramp(-z, -1.78, -1.66)
    p[:, 2] += -.022 * trunk * ramp(x, .05, .26) * ramp(-np.abs(x), -.36, -.30)
    p[:, 0] += .010 * np.sin((z - .95) * 6) * trunk * ramp(-np.abs(x), -.22, -.16)
    body = (1 - head)[:, None] * ramp(-np.abs(x), -.36, -.30)[:, None]
    p += body * .004 * np.stack([noise(np.c_[x, y, z], .09, s) for s in (1, 2, 3)], 1)
    return p


TAUT = .024  # the skin spans gaps between the bones up to twice this wide


def combine(ax, ops, d=None):
    x, y, z = np.meshgrid(*ax, indexing='ij', sparse=True)
    if d is None:
        d = np.full([len(a) for a in ax], .5, 'f')
    for (_, _, f), op, k in ops:
        e = f(x, y, z)
        if op == 'add':
            d = np.minimum(d, e) - np.maximum(k - np.abs(d - e), 0) ** 2 / (4 * k)
        elif op == 'cut':
            d = np.maximum(d, -e) + np.maximum(k - np.abs(d + e), 0) ** 2 / (4 * k)
        else:
            d = d + e
        d = d.astype('f')
    return d


def close_to(ops, a, b):
    return [o for o in ops if (o[0][0] - o[2] - .012 < b).all() and (o[0][1] + o[2] + .012 > a).all()]


def blocks(field, ops, lo, hi, voxel, band=4, side=24):
    """A grid of the whole body from its right half. Only blocks the surface passes through are worked out in full."""
    grid = vdb.FloatGrid(voxel * band)
    grid.transform = vdb.createLinearTransform(voxelSize=voxel)
    start = np.floor(lo / voxel).astype(int)
    for n in np.ndindex(*np.ceil((hi / voxel - start) / side).astype(int)):
        first = start + np.array(n) * side
        a, b = first * voxel, (first + side) * voxel
        near = close_to(ops, a, b)
        rough = field([np.linspace(a[i], b[i], 7) for i in range(3)], near)
        if np.abs(rough).min() > side * voxel * .45:
            if rough.max() > 0:
                continue
            block = np.full((side,) * 3, -voxel * band, 'f')
        else:
            block = np.clip(field([(first[i] + np.arange(side)) * voxel for i in range(3)], near), -voxel * band, voxel * band)
        block = np.ascontiguousarray(block[first[0] + np.arange(side) <= 0])  # x = 0 belongs to this half
        if len(block):
            grid.copyFromArray(block, ijk=tuple(int(i) for i in first))
            grid.copyFromArray(np.ascontiguousarray(block[::-1]), ijk=(-int(first[0]) - len(block) + 1, int(first[1]), int(first[2])))
    return grid


def stretch(under, lo, hi, voxel=.004):
    """The skin over the bones: grown by TAUT, then shrunk by as much, which fills every hollow narrower than that.
    Returns a function that looks the distance up."""
    band = int(TAUT / voxel) + 3
    grid = blocks(combine, under, lo, hi, voxel, band)
    for level in (TAUT, -TAUT, 0):
        points, quads = grid.convertToQuads(isovalue=level)
        grid = vdb.FloatGrid.createLevelSetFromPolygons(points, quads=quads, transform=grid.transform, halfWidth=band)
    start = np.floor(lo / voxel).astype(int) - 2
    dense = np.empty(np.ceil(hi / voxel).astype(int) + 3 - start, 'f')
    grid.copyToArray(dense, ijk=tuple(int(i) for i in start))

    def look(ax):
        d = dense
        for i in range(3):  # linear along one axis after the other
            q = np.clip(ax[i] / voxel - start[i], 0, dense.shape[i] - 1.001)
            j = q.astype(int)
            t = (q - j).astype('f').reshape([-1 if k == i else 1 for k in range(3)])
            d = np.take(d, j, i) * (1 - t) + np.take(d, j + 1, i) * t
        return d
    return look


NECK = 1.755  # the head is meshed finer; the seam is hidden under the hair


def mesh(voxel=.0028, fine=.0014):
    """Points and quads of the body and of the head."""
    under, over = anatomy()
    lo, hi = V(-.56, -.36, -.012), V(.012, .26, 2.20)
    skin = stretch(under, lo, hi)
    field = lambda ax, near: np.maximum(combine(ax, near, skin(ax)), -ax[2][None, None])  # flat soles
    out = []
    for size, a, b in ((voxel, lo, V(.012, .26, NECK + .03)), (fine, V(-.12, -.22, NECK - .03), V(.012, .12, 2.19))):
        points, quads = blocks(field, over, a, b, size).convertToQuads()
        middle = points[quads].mean(1)[:, 2]
        quads = quads[middle < NECK + .003 if size == voxel else middle > NECK]
        used, quads = np.unique(quads, return_inverse=True)
        out.append((points[used].astype(float), quads.reshape(-1, 4)))
    return out
