"""Revise the OLD Serbian Dancing Lady in place (same rig, bones, slots, Actions).

blender -b SerbianDancingLady_Revised_base.blend --python lady_revise.py -- OUT.blend
Run lady_bake_maps.py and lady_paint.py first (they make textures/*_revised.png).
"""
import bpy, bmesh, sys, os, math
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', '..', '..', 'BabaRoga', 'BlenderSource', 'OldModelRevision'))
import sculpt_lib as S
OUT = sys.argv[sys.argv.index('--') + 1]
rng = np.random.default_rng(17)
OB = bpy.data.objects
rig = OB['DancingLadyRig']
B = rig.data.bones
def bh(n): return np.array(B[n].head_local)
def bt(n): return np.array(B[n].tail_local)

# ------------------------------------------------------------------ textures -> same materials
def swap_color(matname, file, rough=None):
    mat = bpy.data.materials[matname]
    img = bpy.data.images.load(os.path.join(HERE, 'textures', file))
    img.filepath = '//textures/' + file
    for n in mat.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image and n.image.name.endswith(' color'):
            n.image = img
    if rough:
        nt = mat.node_tree
        bs = [n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'][0]
        r = bpy.data.images.load(os.path.join(HERE, 'textures', rough)); r.filepath = '//textures/' + rough
        r.colorspace_settings.name = 'Non-Color'
        tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = r; tn.location = (bs.location.x - 400, bs.location.y - 500)
        nt.links.new(tn.outputs['Color'], bs.inputs['Roughness'])
    if matname == 'Dress and sash':   # colour + roughness live on the unique layout
        nt = mat.node_tree
        uvn = nt.nodes.new('ShaderNodeUVMap'); uvn.uv_map = 'UVUnique'
        for n in nt.nodes:
            if n.type == 'TEX_IMAGE' and n.image and ('revised' in n.image.name):
                nt.links.new(uvn.outputs[0], n.inputs['Vector'])
        for n in nt.nodes:
            if n.type == 'NORMAL_MAP':
                n.uv_map = 'UVMap'
        OB['Dress and sash'].data.uv_layers['UVMap'].active_render = True
swap_color('Face and neck', 'Face_and_neck_color_revised.png')
swap_color('Dress and sash', 'Dress_and_sash_color_revised.png', 'Dress_and_sash_roughness_revised.png')
swap_color('Hands and feet', 'Hands_and_feet_color_revised.png')
for nm in ('Face and neck', 'Hands and feet'):
    bs = [n for n in bpy.data.materials[nm].node_tree.nodes if n.type == 'BSDF_PRINCIPLED'][0]
    bs.inputs['Roughness'].default_value = 0.62
    bs.inputs['Subsurface Weight'].default_value = 0.04

# eyes: flat cloudy grey-white centres with a thin rusty-pink rim
em = bpy.data.materials['Eyes']; nt = em.node_tree
bs = [n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'][0]
geo = nt.nodes.new('ShaderNodeNewGeometry'); sep = nt.nodes.new('ShaderNodeSeparateXYZ')
nt.links.new(geo.outputs['Position'], sep.inputs[0])
def math_node(op, a, b=None):
    m = nt.nodes.new('ShaderNodeMath'); m.operation = op
    for i, v in enumerate((a, b)):
        if v is None: continue
        if isinstance(v, (int, float)): m.inputs[i].default_value = v
        else: nt.links.new(v, m.inputs[i])
    return m.outputs[0]
ax_ = math_node('ABSOLUTE', sep.outputs['X'])
dx = math_node('SUBTRACT', ax_, 0.0366)
dz = math_node('SUBTRACT', sep.outputs['Z'], 1.5848)
dzs = math_node('MULTIPLY', dz, 3.2)          # the opening is a narrow almond
r = math_node('SQRT', math_node('ADD', math_node('MULTIPLY', dx, dx), math_node('MULTIPLY', dzs, dzs)))
mr = nt.nodes.new('ShaderNodeMapRange'); mr.inputs[1].default_value = 0.0085; mr.inputs[2].default_value = 0.0135
nt.links.new(r, mr.inputs[0])
noi = nt.nodes.new('ShaderNodeTexNoise'); noi.inputs['Scale'].default_value = 900
mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'
mx.inputs[6].default_value = (0.2, 0.205, 0.2, 1); mx.inputs[7].default_value = (0.34, 0.10, 0.08, 1)
nt.links.new(mr.outputs[0], mx.inputs['Factor'])
mx2 = nt.nodes.new('ShaderNodeMix'); mx2.data_type = 'RGBA'; mx2.blend_type = 'MULTIPLY'; mx2.inputs['Factor'].default_value = 0.25
nt.links.new(mx.outputs[2], mx2.inputs[6]); nt.links.new(noi.outputs['Color'], mx2.inputs[7])
nt.links.new(mx2.outputs[2], bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value = 0.45
# slate nails
bn = [n for n in bpy.data.materials['Slate nail plates.001'].node_tree.nodes if n.type == 'BSDF_PRINCIPLED'][0]
bn.inputs['Base Color'].default_value = (0.12, 0.13, 0.15, 1); bn.inputs['Roughness'].default_value = 0.4
# hair materials stay as authored (already near-black with an anisotropic charcoal sheen)

# ------------------------------------------------------------------ bell sleeves with a long lower point
for name in ('Dress and sash', 'Seams and frayed threads'):
    o = OB[name]
    P = S.mixed_positions(o)
    D = np.zeros_like(P)
    for side in ('R', 'L'):
        W = np.clip(S.group_weight(o, [f'Forearm.{side}', f'Cuff.{side}']), 0, 1)
        el = bh(f'Forearm.{side}'); en = bt(f'Cuff.{side}')
        ax = (en - el) / np.linalg.norm(en - el); L = np.linalg.norm(en - el)
        rel = P - el
        t = np.clip((rel @ ax) / L, 0, 1.2)
        radial = rel - np.outer(rel @ ax, ax)
        widen = 0.85 * S.smoothstep(0.2, 1.0, t) ** 1.4
        D += radial * (widen * W)[:, None]
        # long lower point: the back/underside of the cuff hangs past the wrist
        rn = radial / (np.linalg.norm(radial, axis=1)[:, None] + 1e-9)
        back = np.clip(rn @ np.array([0.0, 1.0, 0.0]), 0, 1) ** 2.5
        D += np.outer(0.075 * S.smoothstep(0.7, 1.0, t) * back * W, ax)
    S.apply_offsets(o, D)

# ------------------------------------------------------------------ slack, closed lips
face = OB['Face and neck']
P = S.mixed_positions(face)
m = np.exp(-((P[:, 0] / 0.04) ** 4 + ((P[:, 2] - 1.4995) / 0.012) ** 2)) * (P[:, 1] < -0.06)
D = np.zeros_like(P); D[:, 2] = (1.4995 - P[:, 2]) * 0.55 * m
S.apply_offsets(face, D)

# ------------------------------------------------------------------ fine strands across brows, lids and outer cheeks
hair = OB['Layered hair']
strands = []
def catmull(ctrl, n):
    ctrl = np.asarray(ctrl, float); pts = []
    for i in range(len(ctrl) - 1):
        p0 = ctrl[max(i - 1, 0)]; p1 = ctrl[i]; p2 = ctrl[i + 1]; p3 = ctrl[min(i + 2, len(ctrl) - 1)]
        for tt in np.linspace(0, 1, n, endpoint=False):
            pts.append(0.5 * ((2 * p1) + (-p0 + p2) * tt + (2 * p0 - 5 * p1 + 4 * p2 - p3) * tt * tt + (-p0 + 3 * p1 - 3 * p2 + p3) * tt ** 3))
    pts.append(ctrl[-1]); return np.array(pts)
fz = S.mixed_positions(face)
def front_y(xq, zq):
    sel = (np.abs(fz[:, 0] - xq) < 0.006) & (np.abs(fz[:, 2] - zq) < 0.006)
    return fz[sel, 1].min() if sel.any() else None
for s in (-1, 1):
    for k in range(9):
        x0 = s * rng.uniform(0.008, 0.03)
        ctrl = []
        for zq, xs in ((1.70, 0.0), (1.64, 0.012), (1.60, 0.02), (1.575, 0.028), (1.54, 0.04), (1.50, 0.05)):
            xq = x0 + s * (xs + rng.uniform(-0.004, 0.008) * (k % 3))
            fy = front_y(xq, zq)
            if fy is None: break
            ctrl.append((xq, fy - 0.0025 - 0.001 * rng.random(), zq))
        if len(ctrl) < 3: continue
        cut = rng.integers(3, len(ctrl) + 1)
        strands.append((catmull(ctrl[:cut], 6), rng.uniform(0.00025, 0.0004)))
verts, faces = [], []
SIDES = 4
for pts, rad in strands:
    n = len(pts); base = len(verts)
    for i in range(n):
        tv = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]; tv /= np.linalg.norm(tv) + 1e-9
        a = np.cross(tv, [0, 1, 0]); a /= np.linalg.norm(a) + 1e-9; b = np.cross(tv, a)
        tp = rad * (1 - 0.7 * (i / (n - 1)) ** 2)
        for k in range(SIDES):
            th = 2 * np.pi * k / SIDES
            verts.append(pts[i] + (a * math.cos(th) + b * math.sin(th)) * tp)
    for i in range(n - 1):
        for k in range(SIDES):
            a0 = base + i * SIDES + k; a1 = base + i * SIDES + (k + 1) % SIDES
            faces.append((a0, a1, a1 + SIDES, a0 + SIDES))
me = bpy.data.meshes.new('FaceStrands'); me.from_pydata([tuple(v) for v in verts], [], faces); me.update()
fs = bpy.data.objects.new('FaceStrands', me); bpy.context.scene.collection.objects.link(fs)
fs.data.materials.append(hair.material_slots[0].material)
V = np.array(verts)
g = fs.vertex_groups.new(name='Head'); g.add(list(range(len(V))), 1.0, 'REPLACE')
fs.parent = rig
for ob in bpy.context.view_layer.objects:
    ob.select_set(ob in (fs, hair))
bpy.context.view_layer.objects.active = hair
bpy.ops.object.join()
print('face strands', len(strands))

rig.data.pose_position = 'POSE'   # the bake step left the rig in rest; restore so the Actions play
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print('SAVED', OUT)
