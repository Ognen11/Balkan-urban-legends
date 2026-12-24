"""Make the game Baba Roga cheap to render: hair strands become flat ribbons, the dense body parts
are decimated, the head is decimated and its normal map rebaked from the dense head.

Run:  blender -b BabaRoga_Game.blend --python game_optimize.py -- <RefMatch dir> <out.glb> '{json}'
Reads BabaRoga_Game.blend (made by game_export.py), writes the GLB and BabaRoga_Game_Light.blend.
Options (json): hair_segments (9), hair_width (1.7), targets {object: triangles}, head_normal_res (4096)
"""
import bpy, os, sys, json
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index('--') + 1:]
ROOT = argv[0]
OUT = argv[1]
P = json.loads(argv[2]) if len(argv) > 2 else {}
C = bpy.context
sc = C.scene
TEX = os.path.join(ROOT, 'textures')
os.makedirs(TEX, exist_ok=True)


def log(*a):
    print('[game_optimize]', *a, flush=True)


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def select_only(obs, active):
    for o in C.view_layer.objects:
        o.select_set(o in obs)
    C.view_layer.objects.active = active


rig = bpy.data.objects['BabaRogaRig']
head = bpy.data.objects['BabaRoga_Head']
for o in bpy.data.objects:
    if o.type == 'MESH' and o.parent == rig:
        log('before', o.name, 'verts', len(o.data.vertices), 'tris', tris(o))

# ---------------------------------------------------------------- hair: tubes -> flat ribbons with fewer segments
hair = bpy.data.objects['BabaRoga_Hair']
me = hair.data
n = len(me.vertices)
co = np.zeros(n * 3); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
col = np.zeros(n * 4, np.float32); me.color_attributes['HairColor'].data.foreach_get('color', col); col = col.reshape(-1, 4)
fv = np.zeros(len(me.polygons) * 4, int); me.polygons.foreach_get('vertices', fv); fv = fv.reshape(-1, 4)
gi = hair.vertex_groups['Head'].index
wt = np.array([next((g.weight for g in v.groups if g.group == gi), 0.0) for v in me.vertices])
reach = np.arange(n)
np.maximum.at(reach, fv.min(1), fv.max(1))
rm = np.maximum.accumulate(reach)
ends = np.where(rm == np.arange(n))[0]
starts = np.concatenate([[0], ends[:-1] + 1])
to_hair = hair.matrix_world.inverted() @ head.matrix_world
hv = np.zeros(len(head.data.vertices) * 3); head.data.vertices.foreach_get('co', hv); hv = hv.reshape(-1, 3)
hc = np.array(to_hair @ Vector(hv.mean(0)))
SEG = int(P.get('hair_segments', 9))
WMUL = float(P.get('hair_width', 1.7))
V, N, CL, W, F = [], [], [], [], []
for s0, e0 in zip(starts, ends):
    cnt = e0 - s0 + 1
    nring = cnt // 3
    if nring < 2:
        continue
    ring = co[s0:s0 + nring * 3].reshape(nring, 3, 3)
    cen = ring.mean(1)
    rad = np.linalg.norm(ring - cen[:, None, :], axis=2).mean(1)
    rcol = col[s0:s0 + nring * 3].reshape(nring, 3, 4).mean(1)
    rw = wt[s0:s0 + nring * 3].reshape(nring, 3).mean(1)
    idx = np.unique(np.round(np.linspace(0, nring - 1, SEG + 1)).astype(int))
    base = len(V)
    for k, i in enumerate(idx):
        a = cen[idx[max(k - 1, 0)]]; b = cen[idx[min(k + 1, len(idx) - 1)]]
        t = b - a; t /= (np.linalg.norm(t) + 1e-12)
        out = cen[i] - hc
        out = out - t * out.dot(t); out /= (np.linalg.norm(out) + 1e-12)
        side = np.cross(t, out); side /= (np.linalg.norm(side) + 1e-12)
        w = max(rad[i], 0.0004) * WMUL
        for sgn in (-1.0, 1.0):
            V.append(cen[i] + side * w * sgn); N.append(out); CL.append(rcol[i]); W.append(rw[i])
    for k in range(len(idx) - 1):
        q = base + 2 * k
        F.append((q, q + 1, q + 3, q + 2))
new = bpy.data.meshes.new('BabaRoga_Hair_Ribbons')
new.from_pydata([tuple(v) for v in V], [], F)
new.materials.append(me.materials[0])
ca = new.color_attributes.new('HairColor', 'FLOAT_COLOR', 'POINT')
ca.data.foreach_set('color', np.array(CL, np.float32).ravel())
new.color_attributes.active_color = ca
for p in new.polygons:
    p.use_smooth = True
new.normals_split_custom_set_from_vertices([tuple(x) for x in N])
old_me = hair.data
hair.data = new
bpy.data.meshes.remove(old_me)
vg = hair.vertex_groups.get('Head') or hair.vertex_groups.new(name='Head')
for i, w in enumerate(W):
    vg.add([i], float(w), 'REPLACE')
log('hair ribbons strands', len(starts), 'verts', len(new.vertices), 'tris', tris(hair))

# ---------------------------------------------------------------- dense head copy, kept for the normal rebake
hi = head.copy(); hi.data = head.data.copy(); hi.name = 'BabaRoga_Head_Hi'
for coll in head.users_collection:
    if hi.name not in coll.objects:
        coll.objects.link(hi)
hi_mat = head.data.materials[0].copy(); hi.data.materials[0] = hi_mat

# ---------------------------------------------------------------- decimate the dense parts
targets = P.get('targets', {'PeatWool': 20000, 'WeatheredSkin': 15000, 'DriedLinen': 9000, 'BabaRoga_Head': 28000})
bpy.ops.object.mode_set(mode='OBJECT') if C.object and C.object.mode != 'OBJECT' else None
for name, want in targets.items():
    ob = bpy.data.objects.get(name)
    if not ob:
        continue
    cur = tris(ob)
    if cur <= want:
        continue
    mod = ob.modifiers.new('Lighten', 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = want / cur
    mod.use_collapse_triangulate = True
    select_only([ob], ob)
    with C.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_move_to_index(modifier='Lighten', index=0)
        bpy.ops.object.modifier_apply(modifier='Lighten')
    log('decimated', name, cur, '->', tris(ob))

# ---------------------------------------------------------------- rebake the head normal map from the dense head
res = int(P.get('head_normal_res', 4096))
prefs = C.preferences.addons['cycles'].preferences
try:
    prefs.compute_device_type = 'OPTIX'
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == 'OPTIX'
    sc.cycles.device = 'GPU'
except Exception as e:
    log('no OptiX, CPU bake', e)
sc.render.engine = 'CYCLES'
sc.cycles.samples = 4
mat = head.data.materials[0]
nt = mat.node_tree
nmap = [nd for nd in nt.nodes if nd.type == 'NORMAL_MAP']
src = nmap[0].inputs['Color'].links[0].from_node if nmap and nmap[0].inputs['Color'].links else None
if src and src.image:
    src.image.name = src.image.name + '_Dense'
img = bpy.data.images.new('BabaRoga_Head_Normal', res, res)
img.colorspace_settings.name = 'Non-Color'
tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = img; nt.nodes.active = tn
select_only([hi, head], head)
bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT', use_selected_to_active=True,
                    cage_extrusion=float(P.get('cage', 0.004)), max_ray_distance=float(P.get('ray', 0.012)), margin=16)
img.filepath_raw = os.path.join(TEX, 'BabaRoga_Head_Normal_Light.png'); img.file_format = 'PNG'; img.save()
if nmap:
    nt.links.new(tn.outputs['Color'], nmap[0].inputs['Color'])
    if src:
        nt.nodes.remove(src)
log('head normal rebaked', res)
bpy.data.objects.remove(hi)

# ---------------------------------------------------------------- export
parts = [o for o in bpy.data.objects if o.parent == rig and o.type == 'MESH' and o.visible_get()]
total = 0
for o in parts:
    log('after', o.name, 'verts', len(o.data.vertices), 'tris', tris(o)); total += tris(o)
log('total tris', total)
select_only(parts + [rig], rig)
want = dict(filepath=OUT, export_format='GLB', use_selection=True, export_skins=True, export_animations=False,
            export_apply=False, export_yup=True, export_image_format='AUTO', export_vertex_color='MATERIAL',
            export_extras=False, export_morph=False, export_def_bones=False, export_texcoords=True, export_normals=True,
            export_tangents=True)
props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
bpy.ops.export_scene.gltf(**{k: v for k, v in want.items() if k in props})
log('exported', OUT, os.path.getsize(OUT))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, 'BabaRoga_Game_Light.blend'))
log('saved BabaRoga_Game_Light.blend')
