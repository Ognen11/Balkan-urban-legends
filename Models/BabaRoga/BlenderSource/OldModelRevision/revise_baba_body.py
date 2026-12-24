"""Stage 2: hair, throat, hands, clothing on the OLD Baba Roga mesh.

blender -b IN.blend --python revise_baba_body.py -- OUT.blend
"""
import bpy, bmesh, sys, os, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, sculpt_lib as S
importlib.reload(S)
OUT = sys.argv[sys.argv.index('--') + 1]
rng = np.random.default_rng(11)
OB = bpy.data.objects

# ================================================================== hair colour per strand
PAL = np.array([[0.40, 0.39, 0.37],   # ash grey
                [0.56, 0.55, 0.51],   # dirty silver
                [0.37, 0.32, 0.25],   # straw brown
                [0.11, 0.105, 0.10]])  # charcoal
PROB = [0.34, 0.24, 0.27, 0.15]
for name, dim in (('AshHair', 0.85), ('HairUnderlayer', 0.6)):
    o = OB[name]
    if o.data.shape_keys and 'Thinner Strands' in o.data.shape_keys.key_blocks:
        o.data.shape_keys.key_blocks['Thinner Strands'].value = 1.0
    P = S.mixed_positions(o)
    isl = S.islands(o)
    u, inv = np.unique(isl, return_inverse=True)
    pick = rng.choice(4, size=len(u), p=PROB)
    base = PAL[pick] * rng.uniform(0.8, 1.15, (len(u), 1))
    col = base[inv]
    # roots and the hair lying on the scalp darker and greasier, tips dry and dusty
    zt = S.smoothstep(1.45, 1.78, P[:, 2])
    col = col * (0.75 + 0.25 * (1 - zt))[:, None] * dim
    col = col * (0.85 + 0.3 * S.fbm(P, 30, 3, 5))[:, None]
    S.set_point_color(o, 'Paint', np.clip(col, 0, 1))

# ================================================================== skin: throat, hands, body paint
skin = OB['WeatheredSkin']
P = S.mixed_positions(skin)
N = S.normals_for(skin, P)
x, y, z = P[:, 0], P[:, 1], P[:, 2]
disp = np.zeros(len(P))
NW = S.group_weight(skin, ['Neck']) + 0.6 * S.group_weight(skin, ['Chest'])
NW = np.clip(NW, 0, 1)
# --- throat: leather stretched over two cords, deep notch at the base, bunched folds under the jaw
for s in (-1, 1):
    pts = [(s * 0.045, -0.17, 1.47), (s * 0.03, -0.10, 1.40), (s * 0.016, -0.05, 1.35)]
    d, t = S.polyline_dist(P, pts)
    disp += 0.006 * S.trough(d, 0.008) * NW
    pts2 = [(s * 0.065, -0.16, 1.47), (s * 0.06, -0.09, 1.40)]
    d2, _ = S.polyline_dist(P, pts2)
    disp += -0.003 * S.trough(d2, 0.006) * NW
disp += -0.009 * S.gauss(P, (0, -0.05, 1.355), (0.018, 0.06, 0.018)) * NW
under = S.gauss(P, (0, -0.2, 1.455), (0.06, 0.06, 0.03))
ph = (z + 0.003 * np.sin(x * 70)) / 0.007
fr = np.abs(ph - np.round(ph)) * 0.007
brk = S.smoothstep(0.35, 0.5, S.fbm(P, 45, 2, 3))
disp += -0.0022 * np.exp(-(fr / 0.0014) ** 2) * under * brk * NW
dark = np.exp(-(fr / 0.002) ** 2) * under * brk * NW * 0.8

# --- hands: tendons, knuckle folds; right = -X (tendons raised), left = +X (knuckle ridges)
HW = {}
for side, s in (('R', -1), ('L', 1)):
    hw = S.group_weight(skin, [f'Hand_{side}'])
    fw = S.group_weight(skin, [f'{f}{k}_{side}' for f in ('Index', 'Middle', 'Ring', 'Little', 'Thumb') for k in (1, 2, 3)])
    HW[side] = (hw, fw)
rig = OB['BabaRogaRig']
B = rig.data.bones
def bh(n): return np.array(B[n].head_local)
def bt(n): return np.array(B[n].tail_local)
for side in ('R', 'L'):
    hw, fw = HW[side]
    wrist = bh(f'Hand_{side}')
    for f in ('Index', 'Middle', 'Ring', 'Little'):
        k1 = bh(f'{f}1_{side}')
        d, t = S.seg_dist(P, wrist + (k1 - wrist) * 0.05, k1)
        up = (N[:, 2] > 0.2)   # back of hand faces up in rest
        amt = 0.0032 if side == 'R' else 0.0016
        disp += amt * S.trough(d, 0.0032) * hw * up
        # knuckles
        g = S.gauss(P, k1, (0.009, 0.009, 0.009))
        disp += (0.0018 if side == 'R' else 0.0034) * g * up
        for j in (2, 3):
            kj = bh(f'{f}{j}_{side}')
            g = S.gauss(P, kj, (0.007, 0.007, 0.007))
            disp += 0.0016 * g * up
            # dry folds over the finger joints
            ax = bt(f'{f}{j}_{side}') - kj; ax /= np.linalg.norm(ax)
            ss = (P - kj) @ ax
            fold = np.exp(-((np.abs(ss) - 0.0028) / 0.0010) ** 2) * (np.linalg.norm(P - kj, axis=1) < 0.012)
            disp += -0.0010 * fold * fw
            dark += 0.8 * fold * fw
    # thinner finger pads on the left
    if side == 'L':
        disp += -0.0012 * fw * (N[:, 2] < -0.3)
    # dirt in the creases of the palm
    dark += 0.5 * hw * (N[:, 2] < -0.3) * S.smoothstep(0.45, 0.6, S.fbm(P, 220, 3, 7))
D = N * disp[:, None]
S.apply_offsets(skin, D)

# --- paint the body skin (the face stage already painted the head; keep its result there)
P = S.mixed_positions(skin)
N = S.normals_for(skin, P)
cav = S.cavity(skin, P, N, 3)
cav = cav / (np.percentile(np.abs(cav), 98) + 1e-9)
headw = S.group_weight(skin, ['Head', 'Jaw', 'Eye_L', 'Eye_R'])
old = S.get_point_color(skin, 'Paint')
n1 = S.fbm(P, 18, 4, 31); n2 = S.fbm(P, 70, 3, 41)
olive = np.array([0.30, 0.29, 0.24]); brown = np.array([0.29, 0.24, 0.18])
col = olive[None] * (1 - n1[:, None]) + brown[None] * n1[:, None]
col *= (0.85 + 0.3 * n2[:, None])
dk = np.clip(0.6 * np.clip(cav, 0, None) + 0.45 * dark, 0, 1)
col *= (1 - 0.75 * dk)[:, None]
col *= (1 + 0.25 * np.clip(-cav, 0, 1))[:, None]
# dirty hands: darker towards fingertips and in the knuckle creases
fwall = HW['R'][1] + HW['L'][1]
col *= (1 - 0.25 * np.clip(fwall, 0, 1))[:, None]
hb = np.clip(headw, 0, 1)[:, None]
new = old * hb + col * (1 - hb)
S.set_point_color(skin, 'Paint', np.clip(new, 0, 1))

# ================================================================== nails: horn root -> grey-black tip, varied lengths
ivory = OB['StainedIvory']
IW = S.group_weight(ivory, ['Head', 'Jaw'])
P = S.mixed_positions(ivory)
isl = S.islands(ivory)
D = np.zeros_like(P)
paint = S.get_point_color(ivory, 'Paint')
for i in np.unique(isl):
    sel = np.where(isl == i)[0]
    if IW[sel].mean() > 0.5:
        continue
    Q = P[sel]; c = Q.mean(0)
    _, _, vt = np.linalg.svd(Q - c, full_matrices=False)
    ax = vt[0]; s = (Q - c) @ ax
    lo, hi = s.min(), s.max()
    rad = np.linalg.norm((Q - c) - np.outer(s, ax), axis=1)
    if rad[s > hi - 0.25 * (hi - lo)].mean() > rad[s < lo + 0.25 * (hi - lo)].mean():
        ax = -ax; s = -s; lo, hi = -hi, -lo
    L = hi - lo
    thumb = False
    # thumbs: the nail nearest a thumb tip bone gets shorter and broader
    for sd in ('L', 'R'):
        tip = np.array(OB['BabaRogaRig'].data.bones[f'Thumb3_{sd}'].tail_local)
        if np.linalg.norm(c - tip) < 0.03:
            thumb = True
    f = rng.uniform(0.55, 0.7) if thumb else rng.uniform(0.75, 1.15)
    wf = 1.25 if thumb else rng.uniform(0.85, 1.0)
    news = lo + (s - lo) * f
    if rng.random() < 0.35:   # chipped edge
        cut = lo + L * f * rng.uniform(0.8, 0.92)
        news = np.minimum(news, cut + (news - cut) * 0.2)
    radial = (Q - c) - np.outer(s, ax)
    D[sel] = (c + np.outer(news, ax) + radial * wf) - Q
    t = ((s - lo) / L)[:, None]
    horn = np.array([0.33, 0.27, 0.17]); blk = np.array([0.07, 0.065, 0.06])
    paint[sel] = horn + (blk - horn) * np.clip(t * 1.3 - 0.15, 0, 1)
S.apply_offsets(ivory, D)
S.set_point_color(ivory, 'Paint', np.clip(paint, 0, 1))

# ================================================================== clothing paint
def cloth_paint(o, base, var, seed, extra=None):
    P = S.mixed_positions(o)
    N = S.normals_for(o, P)
    c = S.cavity(o, P, N, 2); c = c / (np.percentile(np.abs(c), 98) + 1e-9)
    n1 = S.fbm(P, 9, 4, seed); n2 = S.fbm(P, 40, 3, seed + 5)
    col = np.array(base)[None] * (1 - n1[:, None]) + np.array(var)[None] * n1[:, None]
    col *= (0.85 + 0.3 * n2[:, None])
    col *= (1 - 0.5 * np.clip(c, 0, 1))[:, None]
    if extra is not None:
        col = extra(P, N, col)
    return P, col


def wool_extra(P, N, col):
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    dk = 0.55 * S.gauss(P, (0, -0.12, 1.42), (0.12, 0.12, 0.08))          # under the chin
    for s in (-1, 1):
        dk += 0.5 * S.gauss(P, (s * 0.305, -0.08, 1.075), (0.05, 0.06, 0.05))  # inside elbows
    thin = S.smoothstep(0.62, 0.75, S.fbm(P, 14, 3, 77))                  # thin, worn patches
    col = col * (1 - np.clip(dk, 0, 0.8))[:, None]
    col = col + thin[:, None] * (np.array([0.24, 0.20, 0.16]) - col) * 0.55
    return col


def linen_extra(P, N, col):
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    # tan bib/apron in front, brown underlayer at the sides and back
    ang = np.arctan2(x, -(y - 0.05))
    apron = S.smoothstep(1.0, 0.9, np.abs(ang)) * S.smoothstep(0.25, 0.35, z)
    under = np.array([0.25, 0.18, 0.12]) * (0.85 + 0.3 * S.fbm(P, 30, 3, 8))[:, None]
    col = col * apron[:, None] + under * (1 - apron[:, None])
    dk = 0.5 * S.smoothstep(0.35, 0.02, z)                                   # hem grime
    dk += 0.45 * S.smoothstep(1.15, 1.32, z)                                 # where the mantle rubs / under chin
    side = S.smoothstep(0.6, 0.95, np.abs(N[:, 0])) * 0.3                    # side seams
    dk += side
    dk += 0.35 * S.smoothstep(0.55, 0.7, S.fbm(P, 6, 3, 91))                 # old blotches
    return col * (1 - np.clip(dk, 0, 0.85))[:, None]


P, col = cloth_paint(OB['PeatWool'], (0.105, 0.075, 0.052), (0.15, 0.11, 0.075), 61, wool_extra)
S.set_point_color(OB['PeatWool'], 'Paint', np.clip(col, 0, 1))
P, col = cloth_paint(OB['DriedLinen'], (0.42, 0.34, 0.23), (0.33, 0.27, 0.19), 71, linen_extra)
S.set_point_color(OB['DriedLinen'], 'Paint', np.clip(col, 0, 1))

bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print('SAVED', OUT)
