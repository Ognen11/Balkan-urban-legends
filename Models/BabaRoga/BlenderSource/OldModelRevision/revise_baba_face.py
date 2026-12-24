"""Stage 1: sculpt Baba Roga's face over the OLD mesh (BabaRoga_Revised_base.blend -> BabaRoga_Revised_face.blend).

Run:  blender -b BabaRoga_Revised_base.blend --python revise_baba_face.py -- OUT.blend
All coordinates are rest-space metres; the face looks down -Y. Character right = -X.
"""
import bpy, bmesh, sys, os, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, sculpt_lib as S
importlib.reload(S)

OUT = sys.argv[sys.argv.index('--') + 1]
rng = np.random.default_rng(7)
HEADG = ['Head', 'Jaw', 'Eye_L', 'Eye_R']
skin = bpy.data.objects['WeatheredSkin']
HEAD_OBJS = ['WeatheredSkin', 'CloudedEye', 'AmberIris', 'DeepShadow', 'StainedIvory', 'CreasesAndLips',
             'AshHair', 'HairUnderlayer']


# ------------------------------------------------------------------ 1. smooth warps (all head objects)
def warp(P):
    D = np.zeros_like(P)
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    # mouth: narrower and only half open
    Mc = np.array([0, -0.30, 1.48])
    w = S.gauss(P, Mc, (0.16, 0.10, 0.07))
    D[:, 0] += -0.42 * w * (x - Mc[0])
    D[:, 2] += -0.10 * w * (z - Mc[2])
    # the old jaw is far too long: compress lip-to-chin height and pull the mass back under the mouth
    m = S.smoothstep(1.475, 1.445, z) * S.smoothstep(1.27, 1.33, z) * S.smoothstep(-0.16, -0.23, y)
    D[:, 2] += (1.465 - z) * 0.22 * m
    D[:, 1] += (-0.215 - y) * 0.30 * m * (y < -0.215)
    D[:, 0] += -0.22 * x * m
    # lips: pulled back into the face instead of a shelf
    D[:, 1] += 0.016 * S.gauss(P, (0, -0.33, 1.49), (0.09, 0.05, 0.03))
    # a longer lower face: stretch everything below the eyes downward
    D[:, 2] += (z - 1.60) * 0.10 * S.smoothstep(1.62, 1.52, z) * S.smoothstep(-0.12, -0.2, y)
    # crooked grimace: her right upper-lip corner pulled up, left corner sags
    D[:, 2] += 0.011 * S.gauss(P, (-0.07, -0.29, 1.512), (0.03, 0.06, 0.022))
    D[:, 0] += -0.004 * S.gauss(P, (-0.07, -0.29, 1.512), (0.03, 0.06, 0.022))
    D[:, 2] += -0.004 * S.gauss(P, (0.07, -0.29, 1.50), (0.025, 0.06, 0.02))
    # flatten the old round cheek lumps beside the mouth
    for s in (-1, 1):
        g = S.gauss(P, (s * 0.088, -0.27, 1.535), (0.045, 0.06, 0.045))
        D[:, 1] += 0.030 * g
        D[:, 0] += -s * 0.008 * g
    # nose: narrow bridge, bowed profile, tip hanging below the nostrils
    R = np.array([0, -0.268, 1.664]); T = np.array([0, -0.364, 1.544])
    d, t = S.seg_dist(P, R, T)
    m = S.smoothstep(0.034, 0.012, d) * S.smoothstep(-0.262, -0.282, y) * S.smoothstep(0.05, 0.2, t)
    u = np.array([0, -0.781, 0.625])
    D += (u[None, :] * (0.010 * np.sin(np.pi * np.clip(t * 1.1, 0, 1)) ** 1.4 * m)[:, None])
    D[:, 2] += -0.013 * S.smoothstep(0.55, 1.0, t) * m
    D[:, 1] += 0.004 * S.smoothstep(0.75, 1.0, t) * m
    D[:, 0] += -0.25 * x * m * (1 - 0.6 * t)
    # shrink the old nostril balls toward the nose
    for c in ((-0.024, -0.30, 1.556), (0.018, -0.30, 1.554)):
        g = S.gauss(P, c, (0.024, 0.022, 0.016))
        D += (np.array(c)[None, :] - P) * (0.6 * g)[:, None]
    return D


# NOTE: the old forehead crease strips plug slits in the forehead patch, so they stay.

JAW_PIVOT = np.array([0, -0.169, 1.527])
JAW_ANGLE = -0.30          # radians about X: closes the old gaping jaw to a half-open grimace
headw = {}
for name in HEAD_OBJS:
    o = bpy.data.objects[name]
    W = S.group_weight(o, HEADG)
    JW = S.group_weight(o, ['Jaw'])
    P = S.mixed_positions(o)
    # 0. close the jaw part-way (blend by jaw weight)
    v = P - JAW_PIVOT
    a = JAW_ANGLE * JW
    ca, sa = np.cos(a), np.sin(a)
    rot = np.stack([v[:, 0], v[:, 1] * ca - v[:, 2] * sa, v[:, 1] * sa + v[:, 2] * ca], 1)
    Dj = (rot - v) + np.array([0, 0.008, 0]) * JW[:, None]
    S.apply_offsets(o, Dj)
    P = P + Dj
    D = warp(P) * W[:, None]
    S.apply_offsets(o, D)
    headw[name] = W

# ------------------------------------------------------------------ 2. eyes: smaller, sunk deep
eye = bpy.data.objects['CloudedEye']; iris = bpy.data.objects['AmberIris']; shadow = bpy.data.objects['DeepShadow']
EP = S.mixed_positions(eye)
centers = {}
for s in (-1, 1):
    sel = EP[:, 0] * s > 0
    centers[s] = (EP[sel].min(0) + EP[sel].max(0)) / 2
print('eye centers', centers)
# right eye (-X): milky, visible.  left eye (+X): buried, pinprick iris.
EYE_CFG = {-1: dict(scale=0.64, push=0.012), 1: dict(scale=0.56, push=0.018)}
for o in (eye, iris, shadow):
    P = S.mixed_positions(o)
    D = np.zeros_like(P)
    for s in (-1, 1):
        c = centers[s]
        sel = (P[:, 0] * s > 0) & (np.linalg.norm(P - c, axis=1) < 0.032)
        cfg = EYE_CFG[s]
        newp = c + (P[sel] - c) * cfg['scale'] + np.array([0, cfg['push'], 0])
        D[sel] = newp - P[sel]
    if o is iris:  # pinprick: shrink iris about its own centre
        sel = np.ones(len(P), bool)
        ic = (P.min(0) + P.max(0)) / 2
        newp = P + D
        icn = (newp.min(0) + newp.max(0)) / 2
        D = (icn + (newp - icn) * np.array([0.45, 1.0, 0.45])) - P
    S.apply_offsets(o, D)
for s in (-1, 1):
    centers[s] = centers[s] + np.array([0, EYE_CFG[s]['push'], 0])

# ------------------------------------------------------------------ 3. surface sculpt on the skin
P = S.mixed_positions(skin)
N = S.normals_for(skin, P)
W = headw['WeatheredSkin']
x, y, z = P[:, 0], P[:, 1], P[:, 2]
front = S.smoothstep(0.05, 0.55, -N[:, 1])
disp = np.zeros(len(P))          # along the normal (+ out)
vec = np.zeros_like(P)           # free offsets
dark = np.zeros(len(P))          # paint: extra darkness 0..1
socket_dark = np.zeros(len(P))

# eye sockets: pushed straight back so the small eyes sit far beneath the brows
for s in (-1, 1):
    c = centers[s]
    deep = 0.024 if s == -1 else 0.027
    rz = 0.024 if s == -1 else 0.019            # left lids nearly closed
    g = S.gauss(P, (c[0], -0.262, c[2] - 0.002), (0.030, 0.06, rz))
    vec[:, 1] += deep * g
    socket_dark += S.gauss(P, (c[0], -0.262, c[2]), (0.036, 0.08, 0.032))
    # thick lid rims: a ring of skin around the opening, heavier on top
    rho = np.sqrt(((x - c[0]) / 1.0) ** 2 + ((z - c[2]) / (0.95 if s == -1 else 0.75)) ** 2)
    ring = np.exp(-((rho - 0.0125) / 0.0042) ** 2) * S.smoothstep(-0.2, -0.27, y + 0.0)
    upper = np.where(z > c[2], 1.5, 0.9)
    vec[:, 1] += -0.0055 * ring * upper
    # creases above the lid fold and bags below
    for r0, dep in ((0.020, 0.0016), (0.027, 0.0012)):
        arc = np.exp(-((rho - r0) / 0.0016) ** 2) * (z < c[2] - 0.004)
        disp += -dep * arc
    arc = np.exp(-((rho - 0.0185) / 0.0018) ** 2) * (z > c[2] + 0.006)
    disp += -0.0018 * arc
    # brow ridge: heavy, overhanging
    br = S.gauss(P, (s * 0.056, -0.27, c[2] + 0.03), (0.040, 0.06, 0.015))
    vec[:, 1] += -0.020 * br
    vec[:, 2] += -0.006 * br
    # tight near-vertical folds curling from the brows down toward the nose
    gx = (x - s * 0.018) - s * 0.25 * (z - (c[2] + 0.04)) ** 2 * 40
    for k in range(3):
        fold = np.exp(-((gx - s * k * 0.0065) / 0.0016) ** 2) * S.smoothstep(c[2] - 0.005, c[2] + 0.012, z) * S.smoothstep(c[2] + 0.06, c[2] + 0.035, z)
        disp += -0.0024 * fold * (1 - 0.25 * k)
    # high cheekbones, taut, and deep hollows under them
    cb = S.gauss(P, (s * 0.086, -0.25, c[2] - 0.040), (0.032, 0.06, 0.013))
    disp += 0.0085 * cb
    dark -= 0.25 * cb
    ho = S.gauss(P, (s * 0.080, -0.25, 1.515), (0.030, 0.06, 0.028))
    disp += -0.013 * ho
    dark += 0.45 * ho
    # temples sunk over the skull
    disp += -0.006 * S.gauss(P, (s * 0.13, -0.19, 1.645), (0.03, 0.05, 0.04))
    # crow's feet fanning over the cheekbones
    cr = np.array([s * (abs(c[0]) + 0.024), -0.245, c[2] - 0.003])
    dx = (x - cr[0]) * s; dz = z - cr[2]
    dist = np.sqrt(dx ** 2 + dz ** 2)
    th = np.arctan2(dz, np.maximum(dx, 1e-4))
    lines = 0
    for k, tk in enumerate(np.linspace(-0.75, 0.55, 6)):
        lines = np.maximum(lines, np.exp(-(((th - tk) * dist) / 0.0011) ** 2))
    fan = lines * (dx > -0.003) * S.smoothstep(0.003, 0.010, dist) * S.smoothstep(0.048, 0.025, dist)
    disp += -0.0014 * fan
    # nasolabial folds carried past the mouth into the jaw
    pts = [(s * 0.024, -0.305, 1.562), (s * 0.052, -0.296, 1.525), (s * 0.072, -0.282, 1.485), (s * 0.082, -0.262, 1.445), (s * 0.084, -0.24, 1.405)]
    dd, tt = S.polyline_dist(P, pts)
    disp += -0.0055 * S.trough(dd, 0.0035) * (1 - 0.3 * tt)
    dark += 0.8 * S.trough(dd, 0.006)
    pts2 = [(p[0] + s * 0.008, p[1], p[2]) for p in pts]
    dd2, _ = S.polyline_dist(P, pts2)
    disp += 0.0032 * S.trough(dd2, 0.005) * (dd2 < dd)
    # dark hollows either side of the nose tip
    disp += -0.004 * S.gauss(P, (s * 0.02, -0.33, 1.548), (0.01, 0.03, 0.01))
    dark += 0.9 * S.gauss(P, (s * 0.02, -0.33, 1.548), (0.012, 0.04, 0.012))

# forehead: stack of deep broken horizontal creases
fh = S.smoothstep(1.655, 1.672, z) * S.smoothstep(1.765, 1.735, z) * S.smoothstep(0.115, 0.08, np.abs(x)) * front
wob = 0.004 * np.sin(x * 38.0 + 1.3) + 0.003 * (S.fbm(P, 22, 2, 3) - 0.5) + 0.0012 * np.sin(x * 90.0)
SP = 0.0135
ph = (z + wob) / SP
fr = np.abs(ph - np.round(ph)) * SP
broken = 0.35 + 0.65 * S.smoothstep(0.25, 0.5, S.fbm(P, 14, 2, 11))
crease = np.exp(-(fr / 0.0028) ** 2) * broken
bulge = np.exp(-((fr - SP / 2) / 0.0035) ** 2)
# raise the skin between creases (the forehead is a thin patch over the skull, so never push it inward)
disp += fh * (0.0042 * bulge * broken + 0.0012 - 0.0012 * crease)
dark += fh * 0.35 * crease

# under-chin / chin: small projecting chin with compressed folds
ch = S.gauss(P, (0, -0.282, 1.425), (0.035, 0.05, 0.022))
disp += 0.0012 * ch
phc = (z + 0.002 * np.sin(x * 90)) / 0.0065
frc = np.abs(phc - np.round(phc)) * 0.0065
disp += -0.0015 * np.exp(-(frc / 0.0012) ** 2) * ch * S.smoothstep(0.3, 0.5, S.fbm(P, 50, 2, 5))
# ragged crease under the lower lip
ll = S.gauss(P, (0.0, -0.29, 1.455), (0.05, 0.05, 0.006)) * (0.6 + 0.8 * S.fbm(P, 90, 2, 9))
disp += -0.002 * ll
dark += 0.7 * ll

# fine dry skin breakup everywhere on the head
disp += 0.0006 * (S.fbm(P, 260, 3, 21) - 0.5) * 2

D = vec + N * disp[:, None]
D *= W[:, None]
S.apply_offsets(skin, D)

# ------------------------------------------------------------------ 4. teeth: fewer, shorter, chipped, uneven
ivory = bpy.data.objects['StainedIvory']
IW = S.group_weight(ivory, HEADG)
JWI = S.group_weight(ivory, ['Jaw'])   # lower teeth poked through the chin: drop them, keep the upper set
P = S.mixed_positions(ivory)
isl = S.islands(ivory)
D = np.zeros_like(P)
remove = []
tooth_t = np.zeros(len(P))  # 0 root .. 1 tip, for staining
ids = [i for i in np.unique(isl) if IW[isl == i].mean() > 0.5]
for i in ids:
    sel = np.where(isl == i)[0]
    Q = P[sel]; c = Q.mean(0)
    u, sv, vt = np.linalg.svd(Q - c, full_matrices=False)
    ax = vt[0]
    s = (Q - c) @ ax
    lo, hi = s.min(), s.max()
    # the root end is the wide end
    wlo = np.linalg.norm((Q - c) - np.outer(s, ax), axis=1)[s < lo + 0.25 * (hi - lo)].mean()
    whi = np.linalg.norm((Q - c) - np.outer(s, ax), axis=1)[s > hi - 0.25 * (hi - lo)].mean()
    if whi > wlo:
        ax = -ax; s = -s; lo, hi = -hi, -lo
    L = hi - lo
    if JWI[sel].mean() > 0.5 or rng.random() < 0.3:
        remove.append(i); continue
    f = rng.uniform(0.30, 0.50)
    chip = rng.random() < 0.6
    tt = (s - lo) / L
    news = lo + (s - lo) * f
    if chip:
        cut = lo + L * f * rng.uniform(0.75, 0.9)
        news = np.minimum(news, cut + (news - cut) * 0.15)
    radial = (Q - c) - np.outer(s, ax)
    wf = rng.uniform(0.8, 1.0)
    newQ = c + np.outer(news, ax) + radial * wf
    # tilt a little so heights differ
    newQ += np.outer(tt, ax) * rng.uniform(-0.002, 0.002)
    # tuck the teeth behind the lips: hidden with the mouth closed, seen when the jaw opens
    newQ = newQ + np.array([0, 0.020, 0.010])
    D[sel] = newQ - Q
    tooth_t[sel] = tt
S.apply_offsets(ivory, D)
teeth_paint = np.zeros((len(P), 3))
nail_mask = IW < 0.5
root = np.array([0.36, 0.25, 0.12]); mid = np.array([0.62, 0.52, 0.34]); tip = np.array([0.70, 0.63, 0.48])
tt3 = tooth_t[:, None]
teeth_paint[:] = np.where(tt3 < 0.5, root + (mid - root) * (tt3 / 0.5), mid + (tip - mid) * ((tt3 - 0.5) / 0.5))
teeth_paint *= (0.85 + 0.3 * S.fbm(P, 400, 2, 4))[:, None]
S.set_point_color(ivory, 'Paint', np.clip(teeth_paint, 0, 1))
# delete removed teeth (dark gaps)
bm = bmesh.new(); bm.from_mesh(ivory.data); bm.verts.ensure_lookup_table()
rem = set(remove)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if isl[v.index] in rem], context='VERTS')
bm.to_mesh(ivory.data); bm.free(); ivory.data.update()
print('teeth kept', len(ids) - len(remove), 'removed', len(remove))

# ------------------------------------------------------------------ 5. skin paint (vertex colour layer "Paint")
P = S.mixed_positions(skin)
N = S.normals_for(skin, P)
cav = S.cavity(skin, P, N, 3)
cav = cav / (np.percentile(np.abs(cav), 98) + 1e-9)
x, y, z = P[:, 0], P[:, 1], P[:, 2]
n1 = S.fbm(P, 18, 4, 31); n2 = S.fbm(P, 70, 3, 41)
olive = np.array([0.31, 0.30, 0.245]); brown = np.array([0.30, 0.245, 0.185]); grey = np.array([0.33, 0.32, 0.30])
col = olive[None] * (1 - n1[:, None]) + brown[None] * n1[:, None]
col = col * (0.85 + 0.3 * n2[:, None])
# warm rubbed bridge, cooler grey tip
R = np.array([0, -0.268, 1.664]); T = np.array([0, -0.37, 1.53])
d, t = S.seg_dist(P, R, T)
nose = S.smoothstep(0.02, 0.008, d) * S.smoothstep(-0.27, -0.29, y)
col = col + nose[:, None] * (S.smoothstep(0.6, 0.25, t)[:, None] * (np.array([0.47, 0.30, 0.21]) - col) * 0.7
                              + S.smoothstep(0.65, 0.95, t)[:, None] * (grey - col) * 0.8)
# darkness: creases, sculpted folds, sockets
dk = np.clip(0.55 * np.clip(cav, 0, None) + 0.35 * dark, 0, 1)
col *= (1 - 0.75 * dk)[:, None]
col *= (1 + 0.25 * np.clip(-cav, 0, 1))[:, None]
sock = np.clip(socket_dark, 0, 1)
col *= (1 - 0.96 * S.smoothstep(0.18, 0.7, sock))[:, None]
# dirt in hand creases / wrists handled in the body stage; keep the rest of the body consistent
S.set_point_color(skin, 'Paint', np.clip(col, 0, 1))

bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print('SAVED', OUT)
