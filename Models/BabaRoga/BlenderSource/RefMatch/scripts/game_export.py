"""Make a game-ready Baba Roga from BabaRoga_RefMatch.blend and export it as a GLB for Godot.

Run:  blender -b BabaRoga_RefMatch.blend --python game_export.py -- <RefMatch dir> <out.glb> '{json}'
- eye and jaw bones moved onto the new face (the game plucks Eye_R and opens the Jaw in the defeat scene)
- eyeballs split into their own mesh, skinned to Eye_L / Eye_R, colours baked to a texture
- jaw region of the face weighted to the Jaw bone
- staff colours baked to a texture (glTF cannot carry procedural nodes)
- hair thinned for real time and its shade moved into a vertex colour
"""
import bpy, bmesh, math, os, sys, json, random
import numpy as np
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index('--') + 1:]
ROOT = argv[0]
OUT = argv[1]
P = json.loads(argv[2]) if len(argv) > 2 else {}
C = bpy.context
sc = C.scene
TEX = os.path.join(ROOT, 'textures')
os.makedirs(TEX, exist_ok=True)


def log(*a):
    print('[game_export]', *a, flush=True)


S = 0.00024
VB = 1485.0
rig = bpy.data.objects['BabaRogaRig']
head = bpy.data.objects['BabaRoga_Head']

# ---------------------------------------------------------------- head-local pixel coords per vertex
hp = os.path.join(ROOT, 'BabaRoga_Head_RefMatch.blend')
with bpy.data.libraries.load(hp, link=False) as (df, dt):
    dt.objects = ['BabaRoga_Head']
ref = dt.objects[0]
nv = len(head.data.vertices)
assert len(ref.data.vertices) == nv, (len(ref.data.vertices), nv)
Rl = np.zeros(nv * 3); ref.data.vertices.foreach_get('co', Rl); Rl = Rl.reshape(-1, 3)
Wl = np.zeros(nv * 3); head.data.vertices.foreach_get('co', Wl); Wl = Wl.reshape(-1, 3)
gi_head = head.vertex_groups['Head'].index
whead = np.zeros(nv)
for v in head.data.vertices:
    for g in v.groups:
        if g.group == gi_head:
            whead[v.index] = g.weight
rigid = whead > 0.999
# similarity transform head-local -> armature space (Umeyama)
A = Rl[rigid]; B = Wl[rigid]
ma, mb = A.mean(0), B.mean(0)
U, Sg, Vt = np.linalg.svd((B - mb).T @ (A - ma))
D = np.eye(3); D[2, 2] = np.sign(np.linalg.det(U @ Vt))
Rot = U @ D @ Vt
scale = (Sg * np.diag(D)).sum() / ((A - ma) ** 2).sum()
t = mb - scale * Rot @ ma
err = np.linalg.norm((scale * (Rot @ A.T)).T + t - B, axis=1)
log('head-local -> rig fit: scale %.4f, max err %.5f m over %d verts' % (scale, err.max(), rigid.sum()))


def px_to_rig(X, Y, V):
    p = np.array([X * S, Y * S, (VB - V) * S])
    return Vector(scale * Rot @ p + t)


X = Rl[:, 0] / S; Y = Rl[:, 1] / S; Vp = VB - Rl[:, 2] / S


def smooth(e0, e1, x):
    tt = np.clip((x - e0) / (e1 - e0), 0, 1)
    return tt * tt * (3 - 2 * tt)


# ---------------------------------------------------------------- jaw weights (mouth slit down to the jaw underside)
vup = np.interp(Y, P.get('jaw_up_y', [-460, -300, -225, -100, 60]), P.get('jaw_up_v', [846, 848, 842, 815, 785]))
vlow = np.interp(Y, P.get('jaw_low_y', [-420, -300, -200, -100, 0, 60]), P.get('jaw_low_v', [1075, 1062, 1035, 1000, 960, 900]))
mats = [m.name for m in head.data.materials]
eye_mat_idx = [i for i, n in enumerate(mats) if 'Eye' in n]
poly_mat = np.zeros(len(head.data.polygons), int); head.data.polygons.foreach_get('material_index', poly_mat)
is_eye = np.zeros(nv, bool)
for p in head.data.polygons:
    if p.material_index in eye_mat_idx:
        is_eye[list(p.vertices)] = True
wj = smooth(vup, vup + 16, Vp) * (1 - smooth(vlow - 4, vlow + 20, Vp)) * (Y < 70) * (np.abs(X) < 280) * (~is_eye)
gJ = head.vertex_groups.get('Jaw') or head.vertex_groups.new(name='Jaw')
gH = head.vertex_groups['Head']
for i in np.where(wj > 0.01)[0]:
    gJ.add([int(i)], float(wj[i]), 'REPLACE')
    gH.add([int(i)], float(whead[i] * (1 - wj[i])), 'REPLACE')
log('jaw verts', int((wj > 0.01).sum()), 'full', int((wj > 0.99).sum()))

# eyeball centres in the rig (vertex centroid of each sphere)
eye_ctr = {}
for side, sign in (('R', -1), ('L', 1)):
    sel = is_eye & (np.sign(Wl[:, 0]) == sign)
    eye_ctr[side] = Vector(Wl[sel].mean(0))
log('eye centres', {k: tuple(round(c, 4) for c in v) for k, v in eye_ctr.items()})

# ---------------------------------------------------------------- move Eye_L/Eye_R/Jaw bones onto the new face
C.view_layer.objects.active = rig
for o in C.view_layer.objects:
    o.select_set(o == rig)
bpy.ops.object.mode_set(mode='EDIT')
eb = rig.data.edit_bones


def place(name, h, tl=None):
    b = eb[name]; z = b.z_axis.copy(); vec = b.tail - b.head
    b.head = h; b.tail = tl if tl is not None else h + vec
    b.align_roll(z)
    log('bone', name, tuple(round(c, 4) for c in b.head), '->', tuple(round(c, 4) for c in b.tail))


place('Eye_R', eye_ctr['R'])
place('Eye_L', eye_ctr['L'])
tmj = px_to_rig(0, P.get('tmj_y', 50), P.get('tmj_v', 785))
chin = px_to_rig(0, -330, 960)
place('Jaw', tmj, chin)
bpy.ops.object.mode_set(mode='OBJECT')

# ---------------------------------------------------------------- split the eyeballs off, skin them to the eye bones
for o in C.view_layer.objects:
    o.select_set(o == head)
C.view_layer.objects.active = head
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='DESELECT')
bpy.ops.object.mode_set(mode='OBJECT')
for p in head.data.polygons:
    p.select = p.material_index in eye_mat_idx
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.separate(type='SELECTED')
bpy.ops.object.mode_set(mode='OBJECT')
eyes = [o for o in C.selected_objects if o != head][0]
eyes.name = 'BabaRoga_Eyes'; eyes.data.name = 'BabaRoga_Eyes'
for g in list(eyes.vertex_groups):
    eyes.vertex_groups.remove(g)
gR = eyes.vertex_groups.new(name='Eye_R'); gL = eyes.vertex_groups.new(name='Eye_L')
for v in eyes.data.vertices:
    (gR if v.co.x < 0 else gL).add([v.index], 1.0, 'REPLACE')
# drop empty material slots on both meshes
for ob in (head, eyes):
    used = set(p.material_index for p in ob.data.polygons)
    for i in reversed(range(len(ob.data.materials))):
        if i not in used:
            ob.active_material_index = i
            C.view_layer.objects.active = ob
            with C.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
                bpy.ops.object.material_slot_remove()
log('eyes split: verts', len(eyes.data.vertices), 'mats', [m.name for m in eyes.data.materials], 'head mats', [m.name for m in head.data.materials])


# ---------------------------------------------------------------- bake procedural colours to textures
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
try:
    pr = bpy.context.preferences.addons['cycles'].preferences
    for dt_ in ('OPTIX', 'CUDA'):
        try:
            pr.compute_device_type = dt_; pr.get_devices()
            if any(d.type == dt_ for d in pr.devices):
                for d in pr.devices:
                    d.use = True
                sc.cycles.device = 'GPU'; log('GPU', dt_); break
        except Exception:
            pass
except Exception as e:
    log('gpu', e)
sc.cycles.samples = 8


def unwrap(ob, margin=0.02):
    for u in list(ob.data.uv_layers):
        ob.data.uv_layers.remove(u)
    ob.data.uv_layers.new(name='UVMap')
    for o in C.view_layer.objects:
        o.select_set(o == ob)
    C.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=margin)
    bpy.ops.object.mode_set(mode='OBJECT')


def bake_colour(ob, name, res, rough, extra=None):
    img = bpy.data.images.new(name, res, res)
    nodes = []
    for m in ob.data.materials:
        tn = m.node_tree.nodes.new('ShaderNodeTexImage'); tn.image = img
        m.node_tree.nodes.active = tn; nodes.append((m, tn))
    for o in C.view_layer.objects:
        o.select_set(o == ob)
    C.view_layer.objects.active = ob
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, margin=6, use_selected_to_active=False)
    img.filepath_raw = os.path.join(TEX, name + '.png'); img.file_format = 'PNG'; img.save()
    # simple image-textured materials that glTF can carry
    for m, tn in nodes:
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        bs = nt.nodes.new('ShaderNodeBsdfPrincipled')
        ti = nt.nodes.new('ShaderNodeTexImage'); ti.image = img
        nt.links.new(ti.outputs['Color'], bs.inputs['Base Color'])
        nt.links.new(bs.outputs['BSDF'], out.inputs['Surface'])
        bs.inputs['Roughness'].default_value = rough
        if extra:
            extra(bs)
    log('baked', name, res)


unwrap(eyes, 0.01)
old = bpy.data.materials.get('CloudedEye')
if old:
    old.name = 'CloudedEye_OldModel'
for m in eyes.data.materials:
    if m.name == 'BabaRoga_Eye_Clouded':
        m.name = 'CloudedEye'          # the game's appearance script gives this material its milky glow
bake_colour(eyes, 'BabaRoga_Eyes_Color', 1024, 0.18)

staff = bpy.data.objects['BabaRoga_Staff']
unwrap(staff, 0.01)
bake_colour(staff, 'BabaRoga_Staff_Color', 1024, 0.72)


# ---------------------------------------------------------------- body: bake the procedural cloth/skin shaders (glTF keeps only plain image textures)
def drop_unused_slots(ob):
    used = set(p.material_index for p in ob.data.polygons)
    for i in reversed(range(len(ob.data.materials))):
        if i not in used:
            ob.active_material_index = i
            with C.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
                bpy.ops.object.material_slot_remove()


def bake_body(ob, res, normal):
    drop_unused_slots(ob)
    old_uv = ob.data.uv_layers.active
    if old_uv:
        old_uv.active_render = True
    bake_uv = ob.data.uv_layers.new(name='BakeUV')
    ob.data.uv_layers.active = bake_uv
    for o in C.view_layer.objects:
        o.select_set(o == ob)
    C.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    cimg = bpy.data.images.new('BabaRoga_%s_Color' % ob.name, res, res)
    nimg = None
    rough = {}
    for m in ob.data.materials:
        bsl = [n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED']
        r = bsl[0].inputs['Roughness'] if bsl else None
        rough[m.name] = r.default_value if (r is not None and not r.links) else 0.85
    def target(img):
        for m in ob.data.materials:
            nt = m.node_tree
            tn = nt.nodes.get('__bake__') or nt.nodes.new('ShaderNodeTexImage'); tn.name = '__bake__'
            tn.image = img; nt.nodes.active = tn
    target(cimg)
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, margin=8, use_selected_to_active=False)
    cimg.filepath_raw = os.path.join(TEX, cimg.name + '.png'); cimg.file_format = 'PNG'; cimg.save()
    if normal:
        nimg = bpy.data.images.new('BabaRoga_%s_Normal' % ob.name, res, res); nimg.colorspace_settings.name = 'Non-Color'
        target(nimg)
        bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT', margin=8, use_selected_to_active=False)
        nimg.filepath_raw = os.path.join(TEX, nimg.name + '.png'); nimg.file_format = 'PNG'; nimg.save()
    # keep only the bake UVs, rebuild each material as image textures
    for u in list(ob.data.uv_layers):
        if u.name != 'BakeUV':
            ob.data.uv_layers.remove(u)
    ob.data.uv_layers['BakeUV'].name = 'UVMap'
    ob.data.uv_layers['UVMap'].active_render = True
    for a in list(ob.data.color_attributes):
        ob.data.color_attributes.remove(a)
    for m in ob.data.materials:
        nt = m.node_tree
        for nd in list(nt.nodes):
            nt.nodes.remove(nd)
        out = nt.nodes.new('ShaderNodeOutputMaterial'); bs = nt.nodes.new('ShaderNodeBsdfPrincipled')
        ti = nt.nodes.new('ShaderNodeTexImage'); ti.image = cimg
        nt.links.new(ti.outputs['Color'], bs.inputs['Base Color'])
        if nimg:
            tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = nimg
            nm = nt.nodes.new('ShaderNodeNormalMap'); nm.uv_map = 'UVMap'
            nt.links.new(tn.outputs['Color'], nm.inputs['Color']); nt.links.new(nm.outputs['Normal'], bs.inputs['Normal'])
        bs.inputs['Roughness'].default_value = rough.get(m.name, 0.85)
        nt.links.new(bs.outputs['BSDF'], out.inputs['Surface'])
    log('baked body part', ob.name, res, 'normal' if normal else '', [m.name for m in ob.data.materials])


for name, res, nrm in P.get('body_bakes', [['PeatWool', 2048, True], ['DriedLinen', 2048, True], ['WeatheredSkin', 1024, True], ['StainedIvory', 512, False]]):
    ob = bpy.data.objects.get(name)
    if ob:
        bake_body(ob, res, nrm)

# ---------------------------------------------------------------- hair: fewer strands, shade as vertex colour
hair = bpy.data.objects['BabaRoga_Hair']
me = hair.data
n = len(me.vertices)
fv = np.zeros(len(me.polygons) * 4, int); me.polygons.foreach_get('vertices', fv); fv = fv.reshape(-1, 4)
reach = np.arange(n)
np.maximum.at(reach, fv.min(1), fv.max(1))
rm = np.maximum.accumulate(reach)
ends = np.where(rm == np.arange(n))[0]
starts = np.concatenate([[0], ends[:-1] + 1])
random.seed(5)
keep_frac = P.get('hair_keep', 0.62)
drop = np.zeros(n, bool)
for s0, e0 in zip(starts, ends):
    if random.random() > keep_frac:
        drop[s0:e0 + 1] = True
shade = np.zeros(n); me.attributes['HairShade'].data.foreach_get('value', shade)
dark = np.array(P.get('hair_dark', (0.045, 0.037, 0.03))); light = np.array(P.get('hair_light', (0.21, 0.19, 0.165)))
col = dark[None, :] + (light - dark)[None, :] * shade[:, None]
ca = me.color_attributes.new('HairColor', 'FLOAT_COLOR', 'POINT')
ca.data.foreach_set('color', np.concatenate([col, np.ones((n, 1))], 1).ravel().astype(np.float32))
me.color_attributes.active_color = ca
bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.where(drop)[0]], context='VERTS')
bm.to_mesh(me); bm.free()
hm = me.materials[0]; nt = hm.node_tree
for nd in list(nt.nodes):
    nt.nodes.remove(nd)
out = nt.nodes.new('ShaderNodeOutputMaterial'); bs = nt.nodes.new('ShaderNodeBsdfPrincipled')
vc = nt.nodes.new('ShaderNodeVertexColor'); vc.layer_name = 'HairColor'
nt.links.new(vc.outputs['Color'], bs.inputs['Base Color']); nt.links.new(bs.outputs['BSDF'], out.inputs['Surface'])
bs.inputs['Roughness'].default_value = 0.62
log('hair strands kept', int(len(starts) - sum(1 for s0, e0 in zip(starts, ends) if drop[s0])), 'of', len(starts), 'verts', len(me.vertices))

# ---------------------------------------------------------------- export
bpy.ops.object.mode_set(mode='OBJECT') if C.object and C.object.mode != 'OBJECT' else None
parts = [o for o in bpy.data.objects if o.parent == rig and o.type == 'MESH']
for o in parts:
    log('part', o.name, 'visible', o.visible_get(), 'verts', len(o.data.vertices))
parts = [o for o in parts if o.visible_get()]
for o in C.view_layer.objects:
    o.select_set(o == rig or o in parts)
C.view_layer.objects.active = rig
rig.data.pose_position = 'REST'
for pb in rig.pose.bones:
    pb.rotation_mode = 'QUATERNION'; pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0); pb.scale = (1, 1, 1)
rig.data.pose_position = 'POSE'
rig.animation_data_clear()
want = dict(filepath=OUT, export_format='GLB', use_selection=True, export_skins=True, export_animations=False,
            export_apply=False, export_yup=True, export_image_format='AUTO', export_vertex_color='MATERIAL',
            export_extras=False, export_morph=False, export_def_bones=False, export_texcoords=True, export_normals=True,
            export_tangents=True)
props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
kw = {k: v for k, v in want.items() if k in props}
log('export kwargs dropped', [k for k in want if k not in props])
bpy.ops.export_scene.gltf(**kw)
log('exported', OUT, os.path.getsize(OUT))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, 'BabaRoga_Game.blend'))
log('saved BabaRoga_Game.blend')
