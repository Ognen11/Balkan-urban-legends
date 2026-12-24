"""Stage: build on the OLD hair (AshHair) and slim the old fingers.

blender -b IN.blend --python revise_baba_hair.py -- OUT.blend
- centre part at the crown and coarse flyaways lifting off the scalp
- thick irregular ropes beside both temples spilling over the collarbones and apron,
  breaking into sparse strands at the ends
- a few grey wisps under the chin
New strands are joined into AshHair (same material slot) and weighted Head -> Neck -> Chest.
"""
import bpy, bmesh, sys, os, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, sculpt_lib as S
importlib.reload(S)
OUT = sys.argv[sys.argv.index('--') + 1]
rng = np.random.default_rng(23)
OB = bpy.data.objects
rig = OB['BabaRogaRig']
hair = OB['AshHair']

# ------------------------------------------------------------------ centre part
P = S.mixed_positions(hair)
x, z = P[:, 0], P[:, 2]
m = S.smoothstep(1.70, 1.76, z) * S.smoothstep(0.03, 0.0, np.abs(x))
D = np.zeros_like(P); D[:, 0] = np.sign(x + 1e-6) * 0.012 * m
S.apply_offsets(hair, D)

# ------------------------------------------------------------------ body surface sampler (to lay ropes on)
surf = np.concatenate([S.mixed_positions(OB[n]) for n in ('WeatheredSkin', 'PeatWool', 'DriedLinen')])
def front_y(xq, zq):
    sel = (np.abs(surf[:, 0] - xq) < 0.02) & (np.abs(surf[:, 2] - zq) < 0.02)
    return surf[sel, 1].min() if sel.any() else None

# ------------------------------------------------------------------ strand builder
strands = []   # list of (points Nx3, radius)
def add_strand(pts, radius):
    strands.append((np.asarray(pts, float), radius))

def catmull(ctrl, n):
    ctrl = np.asarray(ctrl, float)
    pts = []
    for i in range(len(ctrl) - 1):
        p0 = ctrl[max(i - 1, 0)]; p1 = ctrl[i]; p2 = ctrl[i + 1]; p3 = ctrl[min(i + 2, len(ctrl) - 1)]
        for t in np.linspace(0, 1, n, endpoint=False):
            pts.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    pts.append(ctrl[-1])
    return np.array(pts)

# ropes beside the temples, spilling down over collarbones and apron
for s in (-1, 1):
    for r in range(4):
        root = np.array([s * rng.uniform(0.105, 0.135), rng.uniform(-0.20, -0.12), rng.uniform(1.63, 1.70)])
        ctrl = [root]
        for zq, xo in ((1.56, 0.145), (1.47, 0.14), (1.38, 0.125), (1.28, 0.115), (1.18, 0.11), (1.08, 0.105)):
            xq = s * (xo + rng.uniform(-0.02, 0.02))
            fy = front_y(xq, zq)
            yq = (fy - 0.012 - rng.uniform(0, 0.01)) if fy is not None else ctrl[-1][1]
            ctrl.append(np.array([xq, min(yq, ctrl[-1][1] + 0.03), zq]))
        end_z = rng.uniform(1.04, 1.2)
        ctrl = [c for c in ctrl if c[2] >= end_z - 0.05]
        path = catmull(ctrl, 8)
        nstr = rng.integers(6, 11)
        for k in range(nstr):
            off = rng.normal(0, 0.0045, 3); off[2] = 0
            cut = int(len(path) * rng.uniform(0.6, 1.0))        # ragged ends
            pts = path[:cut] + off + np.cumsum(rng.normal(0, 0.0012, (cut, 3)), 0) * np.linspace(0, 1, cut)[:, None]
            add_strand(pts, rng.uniform(0.0006, 0.0011))

# crown flyaways
for i in range(46):
    a = rng.uniform(0, 2 * np.pi); rr = rng.uniform(0.0, 0.07)
    root = np.array([math.cos(a) * rr, -0.12 + math.sin(a) * rr * 1.2, 1.765 - rr * 0.35])
    out = np.array([math.cos(a), math.sin(a), 0.0])
    L = rng.uniform(0.03, 0.08)
    ctrl = [root, root + out * L * 0.3 + np.array([0, 0, L * 0.55]),
            root + out * L * 0.75 + np.array([0, 0, L * 0.6]) + rng.normal(0, 0.01, 3),
            root + out * L * 1.1 + np.array([0, 0, L * 0.3]) + rng.normal(0, 0.015, 3)]
    add_strand(catmull(ctrl, 5), rng.uniform(0.00035, 0.0006))

# grey wisps under the chin
for i in range(9):
    root = np.array([rng.uniform(-0.025, 0.025), rng.uniform(-0.29, -0.27), rng.uniform(1.40, 1.425)])
    L = rng.uniform(0.025, 0.06)
    ctrl = [root, root + np.array([rng.normal(0, 0.006), -0.004, -L * 0.5]), root + np.array([rng.normal(0, 0.01), 0.002, -L])]
    add_strand(catmull(ctrl, 5), rng.uniform(0.0003, 0.0005))

# ------------------------------------------------------------------ strands -> tube mesh
verts, faces, tvals, roots_z = [], [], [], []
SIDES = 5
for pts, rad in strands:
    n = len(pts)
    base = len(verts)
    for i in range(n):
        t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]; t /= (np.linalg.norm(t) + 1e-9)
        a = np.cross(t, [0, 0, 1]); a = a / np.linalg.norm(a) if np.linalg.norm(a) > 1e-6 else np.array([1, 0, 0])
        b = np.cross(t, a)
        taper = rad * (1 - 0.8 * (i / (n - 1)) ** 2)
        for k in range(SIDES):
            th = 2 * np.pi * k / SIDES
            verts.append(pts[i] + (a * math.cos(th) + b * math.sin(th)) * taper)
            tvals.append(i / (n - 1))
    for i in range(n - 1):
        for k in range(SIDES):
            a0 = base + i * SIDES + k; a1 = base + i * SIDES + (k + 1) % SIDES
            faces.append((a0, a1, a1 + SIDES, a0 + SIDES))
me = bpy.data.meshes.new('HairAdditions'); me.from_pydata([tuple(v) for v in verts], [], faces); me.update()
add = bpy.data.objects.new('HairAdditions', me); bpy.context.scene.collection.objects.link(add)
add.data.materials.append(hair.material_slots[0].material)
me.uv_layers.new(name='UVMap')
V = np.array(verts)
# weights by height: head above the jaw, blending through neck into chest
wh = S.smoothstep(1.44, 1.52, V[:, 2])
wh = np.where(V[:, 1] < -0.24, 1.0, wh)          # chin wisps ride with the head
wc = S.smoothstep(1.42, 1.32, V[:, 2]) * (V[:, 1] >= -0.24); wn = np.clip(1 - wh - wc, 0, 1)
for name, w in (('Head', wh), ('Neck', wn), ('Chest', wc)):
    g = add.vertex_groups.new(name=name)
    for i, wi in enumerate(w):
        if wi > 1e-3:
            g.add([i], float(wi), 'REPLACE')
# colour: same palette as the old hair, per strand
PAL = np.array([[0.40, 0.39, 0.37], [0.56, 0.55, 0.51], [0.37, 0.32, 0.25], [0.11, 0.105, 0.10]])
col = np.zeros((len(V), 3)); i0 = 0
for pts, rad in strands:
    cnt = len(pts) * SIDES
    col[i0:i0 + cnt] = PAL[rng.choice(4, p=[0.34, 0.24, 0.27, 0.15])] * rng.uniform(0.75, 1.05) * 0.85
    i0 += cnt
S.set_point_color(add, 'Paint', col)
# join into the old hair object
add.parent = rig
for ob in bpy.context.view_layer.objects:
    ob.select_set(ob in (add, hair))
bpy.context.view_layer.objects.active = hair
bpy.ops.object.join()
print('added strands', len(strands))

# ------------------------------------------------------------------ slimmer, crooked fingers
skin = OB['WeatheredSkin']
P = S.mixed_positions(skin)
D = np.zeros_like(P)
for side in ('L', 'R'):
    for f in ('Index', 'Middle', 'Ring', 'Little', 'Thumb'):
        for j in (1, 2, 3):
            bn = f'{f}{j}_{side}'
            W = S.group_weight(skin, [bn])
            sel = W > 0.05
            if not sel.any():
                continue
            h = np.array(rig.data.bones[bn].head_local); t = np.array(rig.data.bones[bn].tail_local)
            ax = (t - h) / np.linalg.norm(t - h)
            rel = P[sel] - h
            along = rel @ ax
            radial = rel - np.outer(along, ax)
            D[sel] += -radial * (0.24 * W[sel])[:, None]
S.apply_offsets(skin, D)
# move the nails with the slimmer fingers (they sit on the tips; only shift toward the axis)
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print('SAVED', OUT)
