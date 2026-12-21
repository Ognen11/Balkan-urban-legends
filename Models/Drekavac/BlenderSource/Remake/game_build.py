"""Turn the clean Drekavac sculpt into the game model: low-poly body with baked skin,
rig, Idle / Walk / Scream actions, glb.

blender -b drekavac_clean.blend --python game_build.py -- <out.glb> [stage]
stage: all (default) | low (stop after the baked low mesh, saves drekavac_game.blend)
       | rig (load drekavac_game.blend, rig + animate + export)

Contract with Models/Drekavac/drekavac_model.gd and drekavac_foot_placement.gd:
AnimationPlayer clips Idle (3.2 s loop), Walk (1.2 s loop), Scream (4.0 s);
bones UpperArm/Forearm/Hand/Thigh/Shin/Foot .L/.R. Model faces -Y (glTF +Z).
"""
import math
import os
import sys
import json
import numpy as np
import bpy
from mathutils import Vector, Quaternion, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if argv else os.path.join(HERE, 'drekavac_game.glb')
STAGE = argv[1] if len(argv) > 1 else 'all'
GAME_BLEND = os.path.join(HERE, 'drekavac_game.blend')
TEX = os.path.join(HERE, 'game_textures')
os.makedirs(TEX, exist_ok=True)
TARGET_TRIS = 60000
TEX_SIZE = 2048
FPS = 30
sc = bpy.context.scene


def select_only(*objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[-1]


# --------------------------------------------------------------------- low poly + bake
def build_low():
    high = bpy.data.objects['Drekavac_Sculpt']
    for o in bpy.data.objects:
        if o.type == 'EMPTY':
            bpy.data.objects.remove(o)
    low = high.copy()
    low.data = high.data.copy()
    low.name = low.data.name = 'Drekavac_Body'
    sc.collection.objects.link(low)
    tris = sum(len(p.vertices) - 2 for p in high.data.polygons)
    m = low.modifiers.new('dec', 'DECIMATE')
    m.ratio = TARGET_TRIS / tris
    m.use_collapse_triangulate = True
    select_only(low)
    bpy.ops.object.modifier_apply(modifier='dec')
    print('LOW tris', len(low.data.polygons), 'from', tris, flush=True)
    for a in list(low.data.attributes):
        if not a.is_internal and a.name not in ('position', '.edge_verts', '.corner_vert', '.corner_edge'):
            try:
                low.data.attributes.remove(a)
            except Exception:
                pass
    bpy.ops.object.shade_smooth()
    # UVs
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(88), island_margin=0.002, area_weight=1.0)
    bpy.ops.object.mode_set(mode='OBJECT')

    # Bake material on the low mesh
    col = bpy.data.images.new('Drekavac_Skin_Color', TEX_SIZE, TEX_SIZE)
    nrm = bpy.data.images.new('Drekavac_Skin_Normal', TEX_SIZE, TEX_SIZE, float_buffer=False)
    nrm.colorspace_settings.name = 'Non-Color'
    gm = bpy.data.materials.new('Drekavac Skin')
    gm.use_nodes = True
    nt = gm.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tc = nt.nodes.new('ShaderNodeTexImage'); tc.image = col
    tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = nrm
    nm = nt.nodes.new('ShaderNodeNormalMap')
    low.data.materials.clear()
    low.data.materials.append(gm)

    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 8
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.012
    sc.render.bake.max_ray_distance = 0.03
    sc.render.bake.margin = 12

    # colour: route the flesh base colour into emission on the high mesh
    flesh = high.data.materials[0]
    fn = flesh.node_tree
    fb = next(n for n in fn.nodes if n.type == 'BSDF_PRINCIPLED')
    fout = next(n for n in fn.nodes if n.type == 'OUTPUT_MATERIAL')
    em = fn.nodes.new('ShaderNodeEmission')
    if fb.inputs['Base Color'].is_linked:
        fn.links.new(fb.inputs['Base Color'].links[0].from_socket, em.inputs['Color'])
    else:
        em.inputs['Color'].default_value = fb.inputs['Base Color'].default_value
    old_surface = fout.inputs['Surface'].links[0].from_socket
    fn.links.new(em.outputs[0], fout.inputs['Surface'])
    rough = fb.inputs['Roughness'].default_value

    high.hide_render = False
    select_only(high, low)
    nt.nodes.active = tc
    print('BAKE colour', flush=True)
    bpy.ops.object.bake(type='EMIT')
    fn.links.new(old_surface, fout.inputs['Surface'])
    nt.nodes.active = tn
    print('BAKE normal', flush=True)
    bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT')
    for img in (col, nrm):
        img.filepath_raw = os.path.join(TEX, img.name + '.png')
        img.file_format = 'PNG'
        img.save()
    nt.links.new(tc.outputs['Color'], b.inputs['Base Color'])
    nt.links.new(tn.outputs['Color'], nm.inputs['Color'])
    nt.links.new(nm.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Roughness'].default_value = rough
    bpy.data.objects.remove(high)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    bpy.ops.wm.save_as_mainfile(filepath=GAME_BLEND, compress=True)
    print('SAVED', GAME_BLEND, flush=True)


# --------------------------------------------------------------------- rig
L = dict(
    pelvis=(0, 0.075, 1.67), spine=(0, 0.13, 1.86), chest=(0, 0.14, 2.02), neck=(0, -0.02, 2.2),
    head=(0, -0.36, 2.3), head_top=(0, -0.40, 2.52), jaw=(0, -0.50, 2.262), chin=(0, -0.70, 2.17),
)
for s, side in ((1, 'L'), (-1, 'R')):
    L['clav_' + side] = (s * 0.05, -0.06, 2.14)
    L['shoulder_' + side] = (s * 0.215, -0.17, 2.115)
    L['elbow_' + side] = (s * 0.5, -0.11, 1.63)
    L['wrist_' + side] = (s * 0.655, -0.35, 1.12)
    L['hand_' + side] = tuple(np.array(L['wrist_' + side]) + np.array((-s * 0.041, -0.246, -0.968)) * 0.2)
    L['hip_' + side] = (s * 0.118, 0.03, 1.63)
    L['knee_' + side] = (s * 0.285, -0.14, 1.1)
    L['ankle_' + side] = (s * 0.33, 0.13, 0.37)
    L['ball_' + side] = (s * 0.34, -0.09, 0.05)
    L['toe_' + side] = (s * 0.345, -0.24, 0.03)

BONES = [  # name, head, tail, parent, deform
    ('Root', (0, 0, 0), (0, 0, 0.25), None, False),
    ('Pelvis', L['pelvis'], L['spine'], 'Root', True),
    ('Spine', L['spine'], L['chest'], 'Pelvis', True),
    ('Chest', L['chest'], L['neck'], 'Spine', True),
    ('Neck', L['neck'], L['head'], 'Chest', True),
    ('Head', L['head'], L['head_top'], 'Neck', True),
    ('Jaw', L['jaw'], L['chin'], 'Head', True),
]
for side in 'LR':
    BONES += [
        ('Clavicle.' + side, L['clav_' + side], L['shoulder_' + side], 'Chest', True),
        ('UpperArm.' + side, L['shoulder_' + side], L['elbow_' + side], 'Clavicle.' + side, True),
        ('Forearm.' + side, L['elbow_' + side], L['wrist_' + side], 'UpperArm.' + side, True),
        ('Hand.' + side, L['wrist_' + side], L['hand_' + side], 'Forearm.' + side, True),
        ('Thigh.' + side, L['hip_' + side], L['knee_' + side], 'Pelvis', True),
        ('Shin.' + side, L['knee_' + side], L['ankle_' + side], 'Thigh.' + side, True),
        ('Foot.' + side, L['ankle_' + side], L['ball_' + side], 'Shin.' + side, True),
        ('Toe.' + side, L['ball_' + side], L['toe_' + side], 'Foot.' + side, True),
    ]


def seg_dist(P, a, b):
    a, b = np.array(a), np.array(b)
    ab = b - a
    t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(P - (a + np.outer(t, ab)), axis=1)


def ss(v, a, b):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def skin(obj, rig, only=None):
    """Distance-based skin weights (smooth, side-aware); jaw and ears handled by masks."""
    me = obj.data
    P = np.array([obj.matrix_world @ v.co for v in me.vertices])
    names, D = [], []
    # The long fingers hang far below the wrist: give them to the hand, never the shin.
    finger = {}
    for s, side in ((1, 'L'), (-1, 'R')):
        w = np.array(L['wrist_' + side])
        finger[side] = seg_dist(P, w, w + np.array((-s * 0.041, -0.246, -0.968)) * 0.8)
    for name, h, t, parent, deform in BONES:
        if not deform:
            continue
        d = seg_dist(P, h, t)
        side = name[-1]
        if name.startswith('Hand.'):
            d = np.minimum(d, finger[side])
        if name.split('.')[0] in ('Thigh', 'Shin', 'Foot', 'Toe'):
            d = np.where(finger[side] < 0.11, 9.0, d)
        if name == 'Head':   # head bone also owns the ears and the skull
            for side in (1, -1):
                d = np.minimum(d, seg_dist(P, (side * 0.097, -0.53, 2.36), (side * 0.253, -0.099, 2.526)))
            d = np.minimum(d, seg_dist(P, (0, -0.62, 2.33), (0, -0.30, 2.38)))
        if name.endswith('.L'):
            d = np.where(P[:, 0] < -0.03, 9.0, d)
        if name.endswith('.R'):
            d = np.where(P[:, 0] > 0.03, 9.0, d)
        names.append(name)
        D.append(d)
    D = np.array(D)
    W = 1.0 / np.maximum(D, 0.004) ** 4
    # keep the 3 strongest
    idx = np.argsort(-W, axis=0)
    mask = np.zeros_like(W, bool)
    for k in range(3):
        mask[idx[k], np.arange(W.shape[1])] = True
    W = np.where(mask, W, 0)
    W /= W.sum(0, keepdims=True)
    # Lower jaw: everything in front of the hinge, under the mouth line.
    ji, hi = names.index('Jaw'), names.index('Head')
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    jaw = ss(-y, 0.47, 0.53) * (1 - ss(z, 2.218, 2.232)) * (1 - ss(np.abs(x), 0.10, 0.14)) * ss(z, 2.08, 2.12)
    head_area = W[hi] + W[ji]
    W[ji] = head_area * jaw
    W[hi] = head_area * (1 - jaw)
    if only:
        W = np.zeros_like(W)
        W[names.index(only)] = 1
    for o in list(obj.vertex_groups):
        obj.vertex_groups.remove(o)
    groups = {n: obj.vertex_groups.new(name=n) for n in names}
    for bi, n in enumerate(names):
        g = groups[n]
        for vi in np.nonzero(W[bi] > 0.002)[0]:
            g.add([int(vi)], float(W[bi, vi]), 'REPLACE')
    obj.parent = rig
    mod = obj.modifiers.new('Armature', 'ARMATURE')
    mod.object = rig


def build_rig():
    arm = bpy.data.armatures.new('DrekavacRig')
    rig = bpy.data.objects.new('DrekavacRig', arm)
    sc.collection.objects.link(rig)
    select_only(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    for name, h, t, parent, deform in BONES:
        e = arm.edit_bones.new(name)
        e.head, e.tail = h, t
        e.use_deform = deform
        e.roll = 0
        if parent:
            e.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


# --------------------------------------------------------------------- animation
def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


class Poser:
    def __init__(self, rig):
        self.rig = rig
        self.rest = {b.name: b.matrix_local.to_quaternion() for b in rig.data.bones}

    def reset(self):
        for pb in self.rig.pose.bones:
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)
        self.acc = {}

    def rot(self, name, axis, angle):
        """Rotate a bone about an armature-space axis (as if its parents were at rest)."""
        r = self.rest[name]
        q = r.inverted() @ Quaternion(Vector(axis).normalized(), angle) @ r
        pb = self.rig.pose.bones[name]
        pb.rotation_quaternion = q @ pb.rotation_quaternion

    def move(self, name, offset):
        r = self.rest[name]
        pb = self.rig.pose.bones[name]
        pb.location = pb.location + r.inverted() @ Vector(offset)


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def pose(P, t, mode):
    """t in seconds. Biped stalk: hunched, long arms hanging forward."""
    P.reset()
    stand = 0.0
    if mode == 'Scream':
        stand = smooth(t / 0.8) * (1 - smooth((t - 3.1) / 0.8))
    cyc = 1.2 if mode == 'Walk' else 3.2
    ph = t / cyc * math.tau
    breath = math.sin(t / 3.2 * math.tau)
    # base hunch
    P.rot('Spine', X, 0.06 - 0.30 * stand)
    P.rot('Chest', X, 0.05 + 0.02 * breath - 0.28 * stand)
    P.rot('Neck', X, -0.04 * breath + 0.45 * stand)
    P.rot('Head', X, 0.03 * math.sin(t * 1.3) + 0.35 * stand)
    P.rot('Head', Z, 0.10 * math.sin(t * 0.7) * (1 - stand))
    mouth = 0.0
    if mode == 'Scream':
        mouth = smooth((t - 0.65) / 0.4) * (1 - smooth((t - 2.85) / 0.32))
        shake = 0.04 * math.sin(t * 47) * mouth
        P.rot('Head', Z, shake)
    P.rot('Jaw', X, 0.55 * mouth + 0.02 * max(0, breath))
    for s, side in ((1, 'L'), (-1, 'R')):
        if mode == 'Walk':
            sw = math.sin(ph + (0 if side == 'L' else math.pi))
            lift = max(0.0, math.cos(ph + (0 if side == 'L' else math.pi)))
            P.rot('Thigh.' + side, X, -0.42 * sw - 0.10)
            P.rot('Shin.' + side, X, 0.55 * lift + 0.12)
            P.rot('Foot.' + side, X, -0.30 * lift + 0.10 * sw)
            P.rot('UpperArm.' + side, X, 0.32 * sw)
            P.rot('Forearm.' + side, X, -0.25 - 0.15 * max(0, sw))
        else:
            P.rot('Thigh.' + side, X, -0.12 * (1 - stand))
            P.rot('Shin.' + side, X, 0.20 * (1 - stand))
            P.rot('Foot.' + side, X, -0.06 * (1 - stand))
            sway = 0.05 * math.sin(t / 3.2 * math.tau + (0 if side == 'L' else 1.4))
            P.rot('UpperArm.' + side, X, sway - 0.9 * stand)
            P.rot('UpperArm.' + side, Y, -s * 0.85 * stand)
            P.rot('Forearm.' + side, X, -0.20 - 0.35 * stand)
            P.rot('Hand.' + side, X, -0.10 - 0.4 * stand)
        P.rot('Clavicle.' + side, Y, -s * 0.18 * stand)
    if mode == 'Walk':
        P.move('Pelvis', (0, 0, -0.03 * abs(math.cos(ph)) - 0.04))
        P.rot('Pelvis', Z, 0.08 * math.sin(ph))
        P.rot('Chest', Z, -0.10 * math.sin(ph))
    else:
        P.move('Pelvis', (0, 0, -0.045 * (1 - stand) + 0.006 * breath))


def animate(rig):
    P = Poser(rig)
    rig.animation_data_create()
    for name, secs in (('Idle', 3.2), ('Walk', 1.2), ('Scream', 4.0)):
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        rig.animation_data.action = act
        frames = round(secs * FPS)
        for f in range(frames + 1):
            pose(P, f / FPS, name)
            for pb in rig.pose.bones:
                pb.keyframe_insert('rotation_quaternion', frame=f + 1, group=pb.name)
                pb.keyframe_insert('location', frame=f + 1, group=pb.name)
    rig.animation_data.action = bpy.data.actions['Idle']


def rig_and_export():
    rig = build_rig()
    body = bpy.data.objects['Drekavac_Body']
    skin(body, rig)
    teeth = bpy.data.objects['Drekavac_Teeth']
    skin(teeth, rig)
    eyes = bpy.data.objects['Drekavac_Eyes']
    skin(eyes, rig, only='Head')
    skin(bpy.data.objects['Drekavac_Claws'], rig)
    animate(rig)
    bpy.ops.wm.save_as_mainfile(filepath=GAME_BLEND, compress=True)
    sc.frame_set(1)
    select_only(body, teeth, eyes, bpy.data.objects['Drekavac_Claws'], rig)
    bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_format='GLB', export_yup=True,
        export_apply=False, export_animations=True, export_animation_mode='ACTIONS',
        export_force_sampling=True, export_frame_range=False, export_anim_slide_to_zero=True,
        export_cameras=False, export_lights=False, export_tangents=True)
    print('WROTE', OUT, flush=True)


if STAGE in ('all', 'low'):
    build_low()
if STAGE in ('all', 'rig'):
    if STAGE == 'rig':
        bpy.ops.wm.open_mainfile(filepath=GAME_BLEND)
        sc = bpy.context.scene
        sc.render.fps = FPS   # the saved file has its own rate, which would stretch the clips
        # Re-running the rig stage: drop the previous rig, skinning and clips first.
        for o in list(bpy.data.objects):
            if o.type == 'MESH':
                for m in [m for m in o.modifiers if m.type == 'ARMATURE']:
                    o.modifiers.remove(m)
                if o.parent and o.parent.type == 'ARMATURE':
                    mw = o.matrix_world.copy()
                    o.parent = None
                    o.matrix_world = mw
        for o in [o for o in bpy.data.objects if o.type == 'ARMATURE']:
            bpy.data.objects.remove(o)
        for a in list(bpy.data.armatures):
            bpy.data.armatures.remove(a)
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
    rig_and_export()
