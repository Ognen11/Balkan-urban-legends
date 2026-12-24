"""Repaint the OLD Lady colour textures from 3D placement rules (uses bake/*_pos.exr).

blender -b --python lady_paint.py
Reads  bake/<mesh>_pos.exr, bake/<mesh>_nrm.exr, bake/<Image>_orig.png
Writes textures/<Image>_revised.png  (+ a roughness map for wet deposits)
Character right = -X, face looks down -Y.  All rules in rest-space metres.
"""
import bpy, os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', '..', '..', 'BabaRoga', 'BlenderSource', 'OldModelRevision'))
import sculpt_lib as S
os.makedirs(os.path.join(HERE, 'textures'), exist_ok=True)
rng = np.random.default_rng(3)


def load(path, ch=3):
    im = bpy.data.images.load(path)
    w, h = im.size
    a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a)
    return a.reshape(h, w, 4)[:, :, :ch].copy(), (w, h)


def save(arr, size, path, alpha=None):
    w, h = size
    im = bpy.data.images.new(os.path.basename(path), w, h, alpha=False)
    out = np.ones((h, w, 4), np.float32); out[:, :, :3] = np.clip(arr, 0, 1)
    im.pixels.foreach_set(out.reshape(-1))
    im.filepath_raw = path; im.file_format = 'PNG'; im.save()


def blur(a, r):
    """Separable box blur (r texels), 2 passes."""
    for _ in range(2):
        for ax in (0, 1):
            c = np.cumsum(np.pad(a, [(r + 1, r) if i == ax else (0, 0) for i in range(a.ndim)], mode='edge'), axis=ax)
            hi = np.take(c, np.arange(2 * r + 1, c.shape[ax]), axis=ax)
            lo = np.take(c, np.arange(0, c.shape[ax] - 2 * r - 1), axis=ax)
            a = (hi - lo) / (2 * r + 1)
    return a


def lum(c): return c @ np.array([0.3, 0.59, 0.11], np.float32)


def flat(P): return P.reshape(-1, 3)


def mix(a, b, t):
    return a + (np.asarray(b) - a) * t[..., None]


def track(Pf, pts, w0, w1):
    """Narrow tear/blood track along a front-projected polyline (x,z); returns mask and 0..1 along."""
    pts = np.asarray(pts, float)
    P2 = np.stack([Pf[:, 0] + 0.0005 * np.sin(Pf[:, 2] * 260.0), np.zeros(len(Pf)), Pf[:, 2]], 1)
    p3 = np.stack([pts[:, 0], np.zeros(len(pts)), pts[:, 1]], 1)
    d, t = S.polyline_dist(P2, p3)
    w = w0 + (w1 - w0) * t
    return np.exp(-(d / w) ** 2) * (t < 0.999), t


BLOOD_FRESH = np.array([0.055, 0.008, 0.008]); BLOOD_DRY = np.array([0.30, 0.075, 0.045])


# ============================================================ FACE
def face():
    pos, size = load(os.path.join(HERE, 'bake', 'Face_and_neck_pos.exr'))
    nrm, _ = load(os.path.join(HERE, 'bake', 'Face_and_neck_nrm.exr'))
    col, _ = load(os.path.join(HERE, 'bake', 'Face_and_neck_color_orig.png'))
    H, W = col.shape[:2]
    valid = (np.abs(pos).sum(2) > 1e-6)
    Pf = flat(pos); Nf = flat(nrm); C = col.reshape(-1, 3)
    # remove the old blood: redness replaced by the surrounding skin tone
    red = np.clip((C[:, 0] - (C[:, 1] + C[:, 2]) / 2 - 0.06) * 6, 0, 1).reshape(H, W)
    red = np.clip(blur(red, 3) * 2, 0, 1)
    L = lum(col)
    Lk = blur(L * (1 - red), 10) / np.maximum(blur(1 - red, 10), 1e-3)
    L = (L * (1 - red) + Lk * red).reshape(-1)
    # chalky blue-grey skin keeping the old texture's shading detail
    detail = np.clip(L / (np.median(L[valid.reshape(-1)]) + 1e-6), 0.3, 1.4)
    base = np.array([0.63, 0.66, 0.70])
    out = base[None] * detail[:, None]
    x, y, z = Pf[:, 0], Pf[:, 1], Pf[:, 2]
    # faint violet-grey mottling on forehead, cheeks, jaw, neck
    mott = S.smoothstep(0.55, 0.75, S.fbm(Pf, 28, 4, 2))
    out = mix(out, out * np.array([0.92, 0.86, 1.0]), mott * 0.8)
    out *= (0.92 + 0.12 * S.fbm(Pf, 120, 3, 6))[:, None]
    # charcoal sockets: darkest against the lids and under the eyes, fading into the cheeks
    for s in (-1, 1):
        ex, ez = s * 0.0366, 1.585
        dx = (x - ex) / 0.024; dz = (z - ez) / np.where(z < ez, 0.024, 0.013)
        r = np.sqrt(dx ** 2 + dz ** 2)
        sm = np.exp(-r ** 2 * 1.6) * (y < -0.02)
        sm += 0.45 * np.exp(-(((x - ex) / 0.02) ** 2 + ((z - (ez - 0.022)) / 0.016) ** 2)) * (y < -0.02)
        sm *= 0.85 + 0.3 * S.fbm(Pf, 90, 3, 9 + s)
        out = mix(out, np.array([0.10, 0.095, 0.11]), np.clip(sm, 0, 0.95))
    # lips: cool, nearly colourless, dark line where they meet and a faint shadow under
    mouth = np.exp(-((x / 0.034) ** 6 + ((z - 1.4995) / 0.0085) ** 2)) * (y < -0.05)
    out = mix(out, out * np.array([0.84, 0.85, 0.90]), mouth * 0.9)
    line = np.exp(-((x / 0.033) ** 8 + ((z - 1.4995) / 0.0012) ** 2)) * (y < -0.05)
    out = mix(out, np.array([0.12, 0.10, 0.11]), line * 0.9)
    shadow = np.exp(-((x / 0.026) ** 4 + ((z - 1.487) / 0.004) ** 2)) * (y < -0.05)
    out = mix(out, out * 0.7, shadow * 0.7)
    # ---- blood
    blood = np.zeros(len(Pf)); along = np.zeros(len(Pf))
    def add(pts, w0, w1):
        m, t = track(Pf, pts, w0, w1)
        m = m * (Nf[:, 1] < -0.15) * (y < -0.01)
        upd = m > blood
        along[upd] = t[upd]; blood[:] = np.maximum(blood, m)
    lid = 1.5795
    # her right cheek (-X): two narrow tracks + a short broken trace at the outer corner
    add([(-0.030, lid), (-0.027, 1.565), (-0.022, 1.548), (-0.018, 1.532), (-0.016, 1.522)], 0.0016, 0.0009)   # bends toward the nose
    add([(-0.040, lid), (-0.041, 1.562), (-0.043, 1.540), (-0.044, 1.515), (-0.045, 1.497)], 0.0018, 0.0010)   # straighter, lower cheek
    for a, b in (((-0.051, 1.583), (-0.053, 1.574)), ((-0.0535, 1.570), (-0.055, 1.563))):
        add([a, b], 0.0012, 0.0008)
    # her left cheek (+X): short inner track high on the cheek, longer track toward the jaw
    add([(0.027, lid), (0.026, 1.568), (0.0255, 1.556)], 0.0016, 0.0010)
    add([(0.040, lid), (0.042, 1.560), (0.044, 1.535), (0.046, 1.505), (0.047, 1.478)], 0.0019, 0.0010)
    # nostrils: small spot under her right, longer rounded drip under her left
    blood = np.maximum(blood, np.exp(-(((x + 0.009) / 0.0025) ** 2 + ((z - 1.527) / 0.0022) ** 2)) * (y < -0.05))
    m, t = track(Pf, [(0.009, 1.530), (0.0095, 1.522), (0.010, 1.514)], 0.0022, 0.0028)
    blood = np.maximum(blood, m * (y < -0.05))
    # mouth corners: small crooked runs, the right one longer
    add([(-0.033, 1.499), (-0.035, 1.490), (-0.033, 1.481), (-0.036, 1.470)], 0.0014, 0.0008)
    add([(0.033, 1.499), (0.035, 1.491), (0.034, 1.485)], 0.0013, 0.0008)
    blood *= (0.75 + 0.5 * S.fbm(Pf, 400, 2, 12))
    blood = np.clip(blood * 1.3, 0, 1)
    bcol = BLOOD_FRESH[None] + (BLOOD_DRY - BLOOD_FRESH)[None] * np.clip(along * 1.4, 0, 1)[:, None]
    out = mix(out, 0, 0 * blood)  # keep shape
    out = out * (1 - blood[:, None]) + bcol * blood[:, None]
    # old rusty smear across the throat hollow and collarbones
    sm = np.exp(-((x / 0.06) ** 2 + ((z - 1.33) / 0.04) ** 2)) * S.smoothstep(0.45, 0.65, S.fbm(Pf, 30, 4, 22)) * (y < 0)
    out = mix(out, np.array([0.45, 0.20, 0.13]), np.clip(sm * 0.85, 0, 1))
    res = col.reshape(-1, 3).copy()
    vm = valid.reshape(-1)
    res[vm] = out[vm]
    save(res.reshape(H, W, 3), size, os.path.join(HERE, 'textures', 'Face_and_neck_color_revised.png'))
    print('face done')


# ============================================================ DRESS
def dress():
    pos, size = load(os.path.join(HERE, 'bake', 'Dress_and_sash_pos.exr'))
    nrm, _ = load(os.path.join(HERE, 'bake', 'Dress_and_sash_nrm.exr'))
    col, _ = load(os.path.join(HERE, 'bake', 'Dress_and_sash_color_orig.png'))
    H, W = col.shape[:2]
    valid = (np.abs(pos).sum(2) > 1e-6).reshape(-1)
    Pf = flat(pos); Nf = flat(nrm); C = col.reshape(-1, 3)
    x, y, z = Pf[:, 0], Pf[:, 1], Pf[:, 2]
    sat = C.max(1) - C.min(1)
    red = np.clip((C[:, 0] - (C[:, 1] + C[:, 2]) / 2 - 0.05) * 6, 0, 1).reshape(H, W)
    red = np.clip(blur(red, 3) * 2, 0, 1)
    L2 = lum(col)
    Lk = blur(L2 * (1 - red), 12) / np.maximum(blur(1 - red, 12), 1e-3)
    L = (L2 * (1 - red) + Lk * red).reshape(-1)
    band = (z > 0.97) & (z < 1.14)
    tails = (y > 0.04) & (np.abs(x) < 0.13) & (z > 0.6) & (z < 1.14)
    sash = ((L2.reshape(-1) < 0.42) & (sat < 0.08) & (band | tails)).astype(np.float32).reshape(H, W)
    sash = np.clip(blur(sash, 4) * 1.6 - 0.3, 0, 1).reshape(-1)
    med = np.median(L[valid & (sash < 0.5)])
    # keep only the weave variation of the old texture; its old stains are replaced by the new ones
    detail = np.clip(L / med, 0.82, 1.15)
    # dirty grey-beige coarse cloth with soft brown-grey mottling
    beige = np.array([0.57, 0.54, 0.48]); brn = np.array([0.47, 0.43, 0.38])
    n1 = S.fbm(Pf, 9, 4, 1)
    out = (beige[None] * (1 - n1[:, None]) + brn[None] * n1[:, None]) * detail[:, None]
    out *= (0.9 + 0.15 * S.fbm(Pf, 80, 3, 4))[:, None]
    # middle of the skirt faded and dusty
    out = mix(out, np.array([0.66, 0.63, 0.58]), S.smoothstep(0.8, 0.55, z) * S.smoothstep(0.25, 0.45, z) * 0.25)
    # broad charcoal-brown sash; scuffed thin patch on the right tail (back, -X)
    sdet = np.clip(L / (np.median(L[sash > 0.5]) + 1e-6), 0.5, 1.4)
    scol = np.array([0.20, 0.165, 0.135]) * sdet[:, None] * (0.9 + 0.2 * S.fbm(Pf, 40, 3, 5))[:, None]
    scuff = np.exp(-(((x + 0.06) / 0.035) ** 2 + ((z - 0.86) / 0.06) ** 2)) * (y > 0.05) * S.smoothstep(0.4, 0.6, S.fbm(Pf, 120, 3, 8))
    scol = mix(scol, np.array([0.36, 0.32, 0.28]), scuff * 0.8)
    out = out * (1 - sash[:, None]) + scol * sash[:, None]
    # front staining: neckline, her left upper chest and shoulder, lower centre of the bust,
    # and a broken vertical smear running down onto the sash
    front = (y < 0.0) * (Nf[:, 1] < 0.2)
    st = 0.9 * np.exp(-((x / 0.07) ** 2 + ((z - 1.36) / 0.05) ** 2))
    st += 0.95 * np.exp(-(((x - 0.09) / 0.07) ** 2 + ((z - 1.30) / 0.08) ** 2))
    st += 0.7 * np.exp(-((x / 0.08) ** 2 + ((z - 1.19) / 0.035) ** 2))
    smear = np.exp(-(((x - 0.012 - 0.01 * np.sin(z * 40)) / 0.012) ** 2)) * S.smoothstep(1.2, 1.15, z) * S.smoothstep(0.98, 1.05, z)
    smear *= S.smoothstep(0.35, 0.55, S.fbm(Pf, 25, 3, 31))
    st = (st * S.smoothstep(0.3, 0.6, S.fbm(Pf, 22, 4, 13)) + smear) * front
    st = np.clip(st * 1.2, 0, 1)
    stain = np.array([0.16, 0.07, 0.05])
    out = mix(out, stain, st * 0.9)
    wet = st.copy()
    # right sleeve (-X): worn flecks, slit and holes near the back of the wrist, dark wrist edge, drag marks
    FORE = {-1: ((-0.237, -0.002, 1.145), (-0.274, 0.02, 0.801)), 1: ((0.237, -0.002, 1.147), (0.274, 0.02, 0.807))}
    for s in (-1, 1):
        da, _ = S.seg_dist(Pf, *FORE[s])
        arm = (da < 0.07) & (x * s > 0.19)
        wrist = S.smoothstep(0.93, 0.85, z) * arm
        if s == -1:
            fleck = S.smoothstep(0.62, 0.7, S.fbm(Pf, 160, 2, 41)) * S.smoothstep(1.1, 0.9, z) * arm
            out = mix(out, out * 0.55, fleck * 0.8)
            drag = np.exp(-((np.sin(z * 260 + x * 30) - 0.97) / 0.02) ** 2) * S.smoothstep(1.05, 0.98, z) * S.smoothstep(0.93, 0.97, z) * arm * (y > 0)
            out = mix(out, stain, drag * 0.5)
            out = mix(out, stain * 0.8, wrist * S.smoothstep(0.3, 0.55, S.fbm(Pf, 40, 3, 51)))
            wet = np.maximum(wet, wrist * 0.6)
        else:
            abr = S.smoothstep(0.6, 0.68, S.fbm(Pf, 140, 3, 61)) * S.smoothstep(0.98, 0.9, z) * arm * (Nf[:, 0] > 0.0)
            out = mix(out, np.array([0.74, 0.71, 0.66]), abr * 0.6)
            resid = wrist * S.smoothstep(0.25, 0.5, S.fbm(Pf, 30, 3, 71))
            creep = np.exp(-((x - 0.29) / 0.02) ** 2) * S.smoothstep(1.02, 0.9, z) * arm * S.smoothstep(0.4, 0.6, S.fbm(Pf, 20, 3, 72))
            out = mix(out, np.array([0.09, 0.04, 0.035]), np.clip(resid + creep, 0, 1) * 0.92)
            wet = np.maximum(wet, np.clip(resid + creep, 0, 1))
    # skirt: heavy black-brown at the hem in front, rising higher on her right panel, blotches on the left
    hemline = 0.30 + 0.10 * S.smoothstep(0.0, -0.12, x) + 0.03 * (S.fbm(Pf, 12, 3, 81) - 0.5)
    hem = S.smoothstep(hemline + 0.02, hemline - 0.06, z) * (y < 0.05)
    blot = S.smoothstep(0.66, 0.72, S.fbm(Pf, 26, 3, 82)) * (x > 0) * S.smoothstep(0.55, 0.35, z) * (y < 0.05)
    out = mix(out, np.array([0.07, 0.05, 0.04]), np.clip(hem + blot, 0, 1) * 0.92)
    wet = np.maximum(wet, hem * 0.5)
    # back: worn dots, abrasions and shallow horizontal creases low on the skirt
    back = (y > 0.03) * S.smoothstep(0.55, 0.3, z)
    dots = S.smoothstep(0.66, 0.72, S.fbm(Pf, 200, 2, 91)) * back
    out = mix(out, out * 0.6, dots)
    cre = np.exp(-((np.sin(z * 180 + 3 * S.fbm(Pf, 10, 2, 92)) - 0.95) / 0.05) ** 2) * back * 0.35
    out = mix(out, out * 0.75, cre)
    res = C.copy(); res[valid] = out[valid]
    save(res.reshape(H, W, 3), size, os.path.join(HERE, 'textures', 'Dress_and_sash_color_revised.png'))
    rough = np.full(len(Pf), 0.92); rough[valid] = 0.92 - 0.55 * np.clip(wet[valid], 0, 1)
    save(np.repeat(rough[:, None], 3, 1).reshape(H, W, 3), size, os.path.join(HERE, 'textures', 'Dress_and_sash_roughness_revised.png'))
    print('dress done')


# ============================================================ HANDS AND FEET
def hands():
    pos, size = load(os.path.join(HERE, 'bake', 'Hands_and_feet_pos.exr'))
    nrm, _ = load(os.path.join(HERE, 'bake', 'Hands_and_feet_nrm.exr'))
    col, _ = load(os.path.join(HERE, 'bake', 'Hands_and_feet_color_orig.png'))
    H, W = col.shape[:2]
    valid = (np.abs(pos).sum(2) > 1e-6).reshape(-1)
    Pf = flat(pos); Nf = flat(nrm); C = col.reshape(-1, 3)
    x, y, z = Pf[:, 0], Pf[:, 1], Pf[:, 2]
    L = lum(col).reshape(-1)
    detail = np.clip(L / (np.median(L[valid]) + 1e-6), 0.35, 1.35)
    out = np.array([0.56, 0.59, 0.64])[None] * detail[:, None]
    out *= (0.9 + 0.15 * S.fbm(Pf, 90, 3, 3))[:, None]
    hand = z > 0.6
    # knuckles and fingertips: muted brown-violet
    tips = S.smoothstep(0.84, 0.79, z) * hand
    knk = S.smoothstep(0.6, 0.72, S.fbm(Pf, 260, 2, 4)) * hand * S.smoothstep(0.87, 0.83, z)
    out = mix(out, np.array([0.40, 0.33, 0.37]), np.clip(tips * 0.7 + knk * 0.5, 0, 1))
    # dark cuff residue onto the wrist and fingers, leaving patches of cold grey skin
    for s in (-1, 1):
        wr = (x * s > 0.15) * S.smoothstep(0.86, 0.91, z)
        dirt = wr * S.smoothstep(0.35, 0.55, S.fbm(Pf, 60, 3, 10 + s))
        if s == 1:  # left: residue down onto the heel of the hand
            dirt = np.maximum(dirt, (x > 0.15) * S.smoothstep(0.86, 0.80, z) * S.smoothstep(0.88, 0.84, z) * (Nf[:, 0] > 0.3) * 0.0
                              + (x > 0.15) * np.exp(-((z - 0.855) / 0.02) ** 2) * S.smoothstep(0.45, 0.6, S.fbm(Pf, 50, 3, 14)))
        fing = hand * (x * s > 0.15) * S.smoothstep(0.62, 0.72, S.fbm(Pf, 120, 3, 20 + s)) * S.smoothstep(0.88, 0.8, z)
        out = mix(out, np.array([0.10, 0.05, 0.045]), np.clip(dirt + fing * 0.6, 0, 1) * 0.9)
    feet = z < 0.6
    # feet: dirt in toe creases, uneven dark staining from the lower shins to the soles
    st = S.smoothstep(0.30, 0.04, z) * S.smoothstep(0.3, 0.55, S.fbm(Pf, 18, 4, 30)) * feet
    sole = (Nf[:, 2] < -0.5) * feet
    crease = S.smoothstep(0.62, 0.7, S.fbm(Pf, 300, 2, 31)) * S.smoothstep(0.04, 0.0, z + 0.0) * feet
    out = mix(out, np.array([0.12, 0.09, 0.075]), np.clip(st * 0.8 + sole * 0.85 + crease * 0.8, 0, 1))
    # dull blue-grey over the ankle bones and the tops of the toes
    ank = np.zeros(len(Pf))
    for s in (-1, 1):
        for ax_ in (s * 0.115, s * 0.17):
            ank += np.exp(-(((x - ax_) / 0.015) ** 2 + ((z - 0.085) / 0.015) ** 2))
    toes = (Nf[:, 2] > 0.5) * S.smoothstep(-0.08, -0.13, y) * feet
    out = mix(out, np.array([0.46, 0.52, 0.60]), np.clip(ank + toes, 0, 1) * 0.6)
    res = C.copy(); res[valid] = out[valid]
    save(res.reshape(H, W, 3), size, os.path.join(HERE, 'textures', 'Hands_and_feet_color_revised.png'))
    print('hands done')


face(); dress(); hands()
