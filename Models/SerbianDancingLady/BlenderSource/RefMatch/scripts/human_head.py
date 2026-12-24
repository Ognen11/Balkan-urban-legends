"""Stage 7: swap the Lady's crude head mesh for the CC0 realistic female head (Blender Studio Human Base
Meshes bundle, see CREDITS.md) fitted to her current head.
blender -b data/stage7_human.blend --python human_head.py -- [save]
The old head already matches the photo outline and profile, but has no eyelids, lip volume or nostrils.
The base head keeps its own features; only its broad shape follows the old head (a heavily smoothed
closest-point displacement), so the hair, the dress collar and the grin eyes still fit.
The old 'Face and neck', eye shells and lid margins are kept hidden, renamed '* OLD'."""
import bpy, bmesh, sys, os, numpy as np, mathutils
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
HERE = os.path.dirname(os.path.abspath(__file__))
BUNDLE = os.path.join(HERE, *['..'] * 4, 'CharacterRemake', 'BlenderSource', 'ThirdParty', 'human_base_meshes_bundle.blend')
BODY = 'GEO-body_female_realistic'
LEVEL = 2
rig = bpy.data.objects['DancingLadyRig']
rig.data.pose_position = 'REST'
bpy.context.view_layer.update()

old = bpy.data.objects['Face and neck']
old_eyes = bpy.data.objects['Eyes']
lid_objs = [bpy.data.objects[n] for n in ('Left tapered lid margins.001', 'Right tapered lid margins.001')]


def world_co(o):
    m = np.array(o.matrix_world)
    co = np.array([v.co[:] for v in o.data.vertices])
    return co @ m[:3, :3].T + m[:3, 3]


# ---------------------------------------------------------------- base head
with bpy.data.libraries.load(os.path.normpath(BUNDLE), link=False) as (src, dst):
    dst.objects = [n for n in src.objects if n in (BODY, BODY + '.eye.L', BODY + '.eye.R')]
for o in dst.objects:
    bpy.context.scene.collection.objects.link(o)
body = bpy.data.objects[BODY]
mr = next(m for m in body.modifiers if m.type == 'MULTIRES')
mr.levels = mr.render_levels = LEVEL
dg = bpy.context.evaluated_depsgraph_get()
bme = bpy.data.meshes.new_from_object(body.evaluated_get(dg))
bme.transform(body.matrix_world)
beyes = [world_co(bpy.data.objects[BODY + s]) for s in ('.eye.L', '.eye.R')]
bc = [e.mean(0) for e in beyes]
brad = float(np.mean([np.linalg.norm(e - c, axis=1).mean() for e, c in zip(beyes, bc)]))

# ---------------------------------------------------------------- similarity: eyes onto the Lady's eyes
oe = world_co(old_eyes)
lc = [oe[oe[:, 0] > 0], oe[oe[:, 0] < 0]]
# the old eyes are front shells: the eyeball centre sits one radius behind the front of the shell
tgt = [np.array([c[:, 0].mean(), c[:, 1].min() + brad, c[:, 2].mean()]) for c in lc]
if (bc[0][0] > bc[1][0]) != (tgt[0][0] > tgt[1][0]):
    tgt = tgt[::-1]
oco = world_co(old)
bco = np.array([v.co[:] for v in bme.vertices])
s = np.linalg.norm(tgt[0] - tgt[1]) / np.linalg.norm(bc[0] - bc[1])
bmid = (bc[0] + bc[1]) / 2
tmid = (tgt[0] + tgt[1]) / 2


def sim(P):
    return (P - bmid) * s + tmid


bco = sim(bco)
beyes = [sim(e) for e in beyes]
print('scale %.4f, eye radius %.1f mm' % (s, brad * s * 1000))

# ---------------------------------------------------------------- keep only what the old head covers
obvh = BVHTree.FromPolygons([mathutils.Vector(p) for p in oco], [tuple(p.vertices) for p in old.data.polygons])
near = np.array([obvh.find_nearest(mathutils.Vector(p)) for p in bco], dtype=object)
dist = np.array([n[3] if n[0] is not None else 9.0 for n in near])
# the whole neck down to the collar too (the old neck is thinner, so distance alone leaves a gap)
keep = ((dist < 0.025) | (np.abs(bco[:, 0]) < 0.07)) & (bco[:, 2] > oco[:, 2].min() - 0.01)
bm = bmesh.new()
bm.from_mesh(bme)
bm.verts.ensure_lookup_table()
for v, p in zip(bm.verts, bco):
    v.co = p
bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(keep[v.index] for v in f.verts)], context='FACES')
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
# drop loose bits (arms, stray patches): keep the biggest connected piece
bm.verts.ensure_lookup_table()
seen = set(); pieces = []
for v in bm.verts:
    if v.index in seen:
        continue
    st = [v]; piece = {v.index}
    while st:
        a = st.pop()
        for e in a.link_edges:
            b = e.other_vert(a)
            if b.index not in piece:
                piece.add(b.index); st.append(b)
    seen |= piece; pieces.append(piece)
big = max(pieces, key=len)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in big], context='VERTS')
me = bpy.data.meshes.new('Face and neck human')
bm.to_mesh(me); bm.free()
P = np.array([v.co[:] for v in me.vertices])
print('head verts', len(P), 'faces', len(me.polygons))

# ---------------------------------------------------------------- broad shape from the old head
# closest point on the old head, trusted only away from its eye holes and mouth slit
lids = np.concatenate([world_co(o) for o in lid_objs])
mi_old = [i for i, m in enumerate(old.data.materials) if m and m.name == 'Mouth interior']
mouth_old = oco[sorted({v for p in old.data.polygons if mi_old and p.material_index == mi_old[0] for v in p.vertices})] if mi_old else np.zeros((0, 3))


def mind(A, B):
    if not len(B):
        return np.full(len(A), 9.0)
    d = np.full(len(A), 9.0)
    for i in range(0, len(B), 512):
        d = np.minimum(d, np.sqrt(((A[:, None, :] - B[None, i:i + 512, :]) ** 2).sum(2)).min(1))
    return d


q = np.zeros_like(P); ok = np.zeros(len(P), bool); onrm = np.zeros_like(P)
for i, p in enumerate(P):
    loc, nrm, _, d = obvh.find_nearest(mathutils.Vector(p))
    if loc is not None:
        q[i] = loc; onrm[i] = nrm; ok[i] = d < 0.02
feat = np.minimum(mind(P, lids) - 0.012, mind(P, mouth_old) - 0.008)
ok &= feat > 0
D = np.where(ok[:, None], q - P, 0.0)
# welded graph of the new head
key = np.round(P * 1e6).astype(np.int64)
_, gid, ginv = np.unique(key, axis=0, return_index=True, return_inverse=True); ginv = ginv.ravel()
G = len(gid)
pairs = set()
for e in me.edges:
    a, b = ginv[e.vertices[0]], ginv[e.vertices[1]]
    if a != b:
        pairs.add((a, b)); pairs.add((b, a))
pairs = np.array(sorted(pairs)); off, idx = pairs[:, 0], pairs[:, 1]
cnt = np.bincount(off, minlength=G)


def avg(X):
    s_ = np.zeros_like(X); np.add.at(s_, off, X[idx]); return s_ / np.maximum(cnt, 1)[:, None]


Dg = np.zeros((G, 3)); Wg = np.zeros(G)
np.add.at(Dg, ginv, D); np.add.at(Wg, ginv, ok.astype(float))
known = Wg > 0
Dg[known] /= Wg[known][:, None]
data = Dg.copy()
# fill the untrusted spots from the trusted ones, then keep only the broad shape
X = Dg.copy()
for it in range(400):
    X = avg(X)
    X[known] = data[known]
for it in range(int(argv[argv.index('smooth') + 1]) if 'smooth' in argv else 120):
    X = avg(X)
# the face itself keeps more of the base head's slimmer, defined shape; skull and neck follow the old head
ec = (tgt[0] + tgt[1]) / 2
FACE = float(argv[argv.index('face') + 1]) if 'face' in argv else 1.0
Pg = P[gid]
facem = (np.clip((ec[1] + 0.035 - Pg[:, 1]) / 0.03, 0, 1) * np.clip((Pg[:, 2] - (ec[2] - 0.13)) / 0.03, 0, 1)
         * np.clip((ec[2] + 0.03 - Pg[:, 2]) / 0.03, 0, 1))
for it in range(150):            # soft edges, no ridges where the face meets the skull
    facem = avg(facem[:, None])[:, 0]
X *= (1 - (1 - FACE) * facem)[:, None]
P = P + X[ginv]
# ---------------------------------------------------------------- features toward the photos
uvd = me.uv_layers.active.data
vtile = np.full(len(P), -1)
for p in me.polygons:
    u, v = np.mean([uvd[l].uv[:] for l in p.loop_indices], 0)
    for vi in p.vertices:
        vtile[vi] = int(np.floor(u)) + 10 * int(np.floor(v))
inner = np.isin(vtile, (1, 21))
# close the lips: the base head's mouth hangs slightly open
lipzone = (np.abs(P[:, 0]) < 0.03) & (P[:, 1] < ec[1] - 0.005) & (np.abs(P[:, 2] - (ec[2] - 0.085)) < 0.02)
if (inner & lipzone).any():
    zm = np.median(P[inner & lipzone & (P[:, 1] < np.percentile(P[inner & lipzone, 1], 30)), 2])
    dz = P[:, 2] - zm
    k = np.clip(np.abs(dz) / 0.009, 0, 1) ** 0.7
    CLOSE = float(argv[argv.index('close') + 1]) if 'close' in argv else 0.8
    near_mouth = np.exp(-(P[:, 0] / 0.028) ** 4) * (P[:, 1] < ec[1] + 0.01)
    f = 1 - CLOSE * (1 - k) * near_mouth
    P[:, 2] = zm + dz * np.where(inner, np.minimum(f, 0.6), f)
    print('mouth line z %.4f' % zm)
# every feature onto its place in the front photo (the skin is projected from it, so a feature that sits
# elsewhere gets painted twice: that was the double chin and the second pair of nostrils)
# plate pixels, half face: (offset from the middle, row) on the fitted base head -> in the photo
PAIRS = [((0, 965), (0, 1020)), ((75, 952), (75, 1006)), ((150, 912), (150, 957)), ((204, 862), (203, 910)),
         ((234, 810), (236, 840)), ((248, 760), (249, 780)),
         ((0, 839), (0, 893)), ((0, 801), (0, 845)), ((60, 801), (62, 843)), ((92, 804), (106, 851)),
         ((0, 782), (0, 819)), ((24, 780), (24, 815)),
         ((0, 716), (0, 760)), ((31, 700), (36, 738)), ((64, 702), (64, 739)), ((0, 680), (0, 720)),
         ((45, 640), (45, 660)), ((0, 600), (0, 612)),
         ((66, 564), (63, 566)), ((174, 560), (181, 562)), ((121, 536), (127, 541)), ((90, 545), (95, 547)),
         ((152, 543), (157, 547)), ((121, 573), (126, 571)), ((90, 570), (93, 570)), ((152, 570), (157, 570)),
         ((121, 523), (127, 524)), ((172, 1000), (188, 1035)),
         ((0, 470), (0, 470)), ((130, 470), (130, 470)), ((235, 470), (235, 470)), ((265, 600), (265, 600)),
         ((0, 380), (0, 380)), ((200, 380), (200, 380)), ((0, 1180), (0, 1180)), ((180, 1180), (186, 1180)),
         ((300, 1100), (300, 1100)), ((320, 800), (320, 800)), ((330, 500), (330, 500))]
SPX, CX, CZ, MIDCOL = 0.000277, -0.0014, 1.5631, 631


def world(pts):
    pts = np.array(pts, float)
    return np.stack([CX + (MIDCOL + pts[:, 0] - 627) * SPX, CZ - (pts[:, 1] - 627) * SPX], 1)


both = lambda k: [pr[k] for pr in PAIRS] + [(-pr[k][0], pr[k][1]) for pr in PAIRS if pr[k][0]]
A_, B_ = world(both(0)), world(both(1))


def tps_k(U, V):
    r2 = ((U[:, None] - V[None]) ** 2).sum(2)
    return r2 * np.log(r2 + 1e-12)


n_ = len(A_); Q_ = np.c_[np.ones(n_), A_]
M_ = np.block([[tps_k(A_, A_) + 1e-8 * np.eye(n_), Q_], [Q_.T, np.zeros((3, 3))]])
C_ = np.linalg.solve(M_, np.r_[B_ - A_, np.zeros((3, 2))])
xz = P[:, [0, 2]]
mv = tps_k(xz, A_) @ C_[:n_] + np.c_[np.ones(len(P)), xz] @ C_[n_:]
# full strength on the face, none on the ears and nape; under the chin it fades early, so the
# underside climbs from the chin to the throat instead of hanging
chin_y = P[(np.abs(P[:, 0]) < 0.004) & (np.abs(P[:, 2] - (CZ - (930 - 627) * SPX)) < 0.004), 1].min()
side = np.clip(np.abs(P[:, 0] - CX) / 0.045, 0, 1); side = side * side * (3 - 2 * side)
t_ = np.clip((P[:, 1] - (chin_y + 0.022 + 0.045 * side)) / 0.065, 0, 1)
wd = 1 - t_ * t_ * (3 - 2 * t_)
wd *= np.clip((P[:, 2] - (CZ - (1180 - 627) * SPX)) / 0.03, 0, 1) * np.clip((CZ - (380 - 627) * SPX - P[:, 2]) / 0.02, 0, 1)
EYES = [e.mean(0) + X[ginv][np.argsort(np.linalg.norm(P - e.mean(0), axis=1))[:40]].mean(0) for e in beyes]
P0 = P.copy()
P[:, 0] += mv[:, 0] * wd; P[:, 2] += mv[:, 1] * wd
# lids slide over the eyeball instead of through it: keep their distance to its centre
dy = np.zeros(len(P))
for i, c0 in enumerate(EYES):
    c = c0.copy(); c[0] = world([(np.sign(c0[0]) * 127, 0)])[0, 0]      # behind the photo's iris, so both eyes look the same way
    EYES[i] = c
    d0 = np.linalg.norm(P0 - c0, axis=1)
    h2 = d0 ** 2 - (P[:, 0] - c[0]) ** 2 - (P[:, 2] - c[2]) ** 2
    w = np.clip((brad * s + 0.008 - d0) / 0.006, 0, 1) * (P0[:, 1] < c[1])
    dy += w * np.clip(c[1] - np.sqrt(np.maximum(h2, 0)) - P[:, 1], -0.0025, 0.0025)
dg_ = np.zeros((G, 1)); np.add.at(dg_, ginv, dy[:, None]); dg_ /= np.bincount(ginv, minlength=G)[:, None]
for it in range(12):             # no tears at the corners, where the eyeball curves away
    dg_ = avg(dg_)
P[:, 1] += dg_[ginv, 0]
print('landmark move mm max %.1f, chin y %.4f' % (np.linalg.norm(P - P0, axis=1).max() * 1000, chin_y))
me.vertices.foreach_set('co', P.astype(np.float32).ravel()); me.update()
dd = np.linalg.norm(X, axis=1) * 1000
print('fit move mm median %.1f p95 %.1f max %.1f' % (np.median(dd), np.percentile(dd, 95), dd.max()))
resid = np.array([obvh.find_nearest(mathutils.Vector(p))[3] for p in P[ok]]) * 1000
print('distance to old head where trusted: median %.1f mm, p95 %.1f mm' % (np.median(resid), np.percentile(resid, 95)))

# ---------------------------------------------------------------- object, materials, weights
new = bpy.data.objects.new('Face and neck human', me)
for c in old.users_collection:
    c.objects.link(new)
new.parent = rig
new.matrix_parent_inverse = rig.matrix_world.inverted()
for m in old.data.materials:
    me.materials.append(m)
mouth_slot = next(i for i, m in enumerate(me.materials) if m and m.name == 'Mouth interior')
uv = me.uv_layers.active.data
tile = np.zeros(len(me.polygons), int)
for p in me.polygons:
    u, v = np.mean([uv[l].uv[:] for l in p.loop_indices], 0)
    tile[p.index] = int(np.floor(u)) + 10 * int(np.floor(v))
    p.material_index = mouth_slot if tile[p.index] in (1, 21) else 0
    p.use_smooth = True
print('mouth interior faces', int(np.isin(tile, (1, 21)).sum()))
for vg in old.vertex_groups:
    new.vertex_groups.new(name=vg.name)
dt = new.modifiers.new('weights', 'DATA_TRANSFER')
dt.object = old; dt.use_vert_data = True; dt.data_types_verts = {'VGROUP_WEIGHTS'}
dt.vert_mapping = 'POLYINTERP_NEAREST'
bpy.context.view_layer.objects.active = new
with bpy.context.temp_override(object=new, active_object=new):
    bpy.ops.object.modifier_apply(modifier=dt.name)
arm = new.modifiers.new('Armature', 'ARMATURE'); arm.object = rig
# fresh UVs in 0..1 (the photos are projected onto them in the next step)
uvl = me.uv_layers.new(name='UVMap'); me.uv_layers.active = uvl
for ln in list(me.uv_layers):
    if ln.name != 'UVMap':
        me.uv_layers.remove(ln)
bpy.ops.object.select_all(action='DESELECT')
new.select_set(True); bpy.context.view_layer.objects.active = new
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004)
bpy.ops.object.mode_set(mode='OBJECT')

# ---------------------------------------------------------------- eyes: real eyeballs, painted per vertex
eyes_me = bpy.data.meshes.new('Eyes human')
ebm = bmesh.new()
for c in EYES:
    sph = bmesh.ops.create_icosphere(ebm, subdivisions=5, radius=brad * s)
    for v in sph['verts']:
        v.co = mathutils.Vector(c) + v.co
ebm.to_mesh(eyes_me); ebm.free()
eyes = bpy.data.objects.new('Eyes human', eyes_me)
for c in old_eyes.users_collection:
    c.objects.link(eyes)
eyes.parent = rig; eyes.matrix_parent_inverse = rig.matrix_world.inverted()
eyes.vertex_groups.new(name='Head').add(list(range(len(eyes_me.vertices))), 1.0, 'REPLACE')
eyes.modifiers.new('Armature', 'ARMATURE').object = rig
EC = np.array([v.co[:] for v in eyes_me.vertices])
col = np.zeros((len(EC), 4)); col[:, 3] = 1
rng = np.random.default_rng(7)
for sgn in (1, -1):
    m_ = EC[:, 0] * sgn > 0
    c = EC[m_].mean(0)
    d = EC[m_] - c; d /= np.linalg.norm(d, axis=1, keepdims=True)
    # straight stare with the top of the iris under the lid; white showing above it reads as fear
    aim = (world([(sgn * 127, 545)])[0] - c[[0, 2]]) / (brad * s)
    look = np.array([aim[0], -np.sqrt(1 - aim @ aim), aim[1]])
    print('gaze offset deg', np.degrees(np.arcsin(aim)).round(1))
    ang = np.degrees(np.arccos(np.clip(d @ look, -1, 1)))
    az = np.arctan2(d[:, 2], d[:, 0])
    sclera = np.array([0.36, 0.34, 0.34]) * (1 - 0.35 * np.clip((ang - 35) / 30, 0, 1))[:, None]
    # faint red veins toward the corners: she has been crying blood
    vein = (np.sin(az * 23 + rng.normal(0, 0.3)) > 0.93) & (ang > 38)
    sclera = np.where(vein[:, None], sclera * np.array([1.0, 0.72, 0.70]), sclera)
    fib = 0.85 + 0.15 * np.sin(az * 47)
    iris = np.array([0.026, 0.021, 0.019]) * fib[:, None] * (1.15 - 0.4 * np.clip((ang - 10) / 16, 0, 1))[:, None]
    limbus = np.array([0.012, 0.010, 0.010])
    pupil = np.array([0.002, 0.002, 0.002])
    c_ = np.where((ang < 33)[:, None], iris, sclera)
    c_ = np.where(((ang >= 31) & (ang < 35))[:, None], limbus, c_)
    c_ = np.where((ang < 13)[:, None], pupil, c_)
    c_ = c_ * (1 - 0.6 * np.clip((d[:, 2] - 0.05) / 0.3, 0, 1))[:, None]    # shade under the upper lid
    col[m_, :3] = c_
ca = eyes_me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
ca.data.foreach_set('color', col.astype(np.float32).ravel())
for p in eyes_me.polygons:
    p.use_smooth = True
em = bpy.data.materials.new('Lady eyes real'); em.use_nodes = True
b = next(n for n in em.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
at = em.node_tree.nodes.new('ShaderNodeAttribute'); at.attribute_name = 'Col'
em.node_tree.links.new(at.outputs['Color'], b.inputs['Base Color'])
b.inputs['Roughness'].default_value = 0.12
b.inputs['Specular IOR Level'].default_value = 0.2
eyes_me.materials.append(em)

# ---------------------------------------------------------------- retire the old parts
for o in [old, old_eyes, *lid_objs]:
    o.name = o.name + ' OLD'
    o.hide_render = True; o.hide_set(True)
new.name = 'Face and neck'
eyes.name = 'Eyes'
for o in (body, bpy.data.objects[BODY + '.eye.L'], bpy.data.objects[BODY + '.eye.R']):
    bpy.data.objects.remove(o)
bpy.data.meshes.remove(bme)
if 'save' in argv:
    bpy.ops.wm.save_mainfile()
    print('SAVED')
print('DONE')
