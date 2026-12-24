"""Final stage for the revised Baba Roga.
blender -b BabaRoga_Revised.blend --python baba_finalize.py -- OUT.blend [POSECHECK_DIR]
- Blackthorn goes in its own collection so it can be toggled off for the reference view
- the old file's display pose is kept as an Action ("OriginalDisplayPose") and the rig is
  saved in its rest pose so new Blender Actions can be authored on it
- optional: renders Pose Mode stress tests (jaw open, reach, elbow/finger curl, hip bend, deep hunch)
"""
import bpy, sys, os, math
from mathutils import Vector, Euler
a = sys.argv[sys.argv.index('--') + 1:]
OUT = a[0]; CHECK = a[1] if len(a) > 1 else None
sc = bpy.context.scene
rig = bpy.data.objects['BabaRogaRig']

# Blackthorn toggle
col = bpy.data.collections.get('Blackthorn (toggle)') or bpy.data.collections.new('Blackthorn (toggle)')
if col.name not in [c.name for c in sc.collection.children]:
    sc.collection.children.link(col)
bt = bpy.data.objects['Blackthorn']
for c in list(bt.users_collection):
    c.objects.unlink(bt)
col.objects.link(bt)

# keep the old display pose as an Action, then clear to rest
if rig.animation_data is None:
    rig.animation_data_create()
act = bpy.data.actions.get('OriginalDisplayPose') or bpy.data.actions.new('OriginalDisplayPose')
act.use_fake_user = True
rig.animation_data.action = act
for pb in rig.pose.bones:
    pb.keyframe_insert('location', frame=1); pb.keyframe_insert('rotation_quaternion' if pb.rotation_mode == 'QUATERNION' else 'rotation_euler', frame=1)
    pb.keyframe_insert('scale', frame=1)
display = {pb.name: (pb.location.copy(), pb.rotation_quaternion.copy(), pb.rotation_euler.copy(), pb.scale.copy()) for pb in rig.pose.bones}
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0); pb.rotation_euler = (0, 0, 0); pb.scale = (1, 1, 1)


def pose(rot):
    for pb in rig.pose.bones:
        pb.rotation_mode = 'XYZ'; pb.rotation_euler = (0, 0, 0)
    for n, e in rot.items():
        rig.pose.bones[n].rotation_mode = 'XYZ'
        rig.pose.bones[n].rotation_euler = Euler([math.radians(v) for v in e])
    bpy.context.view_layer.update()


if CHECK:
    os.makedirs(CHECK, exist_ok=True)
    for o in list(bpy.data.objects):
        if o.type in ('LIGHT', 'CAMERA'): bpy.data.objects.remove(o)
    bt.hide_render = True
    sc.render.engine = 'BLENDER_EEVEE'; sc.render.resolution_x = 700; sc.render.resolution_y = 800
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (0.03, 0.03, 0.035, 1)
    l = bpy.data.lights.new('k', 'SUN'); l.energy = 4; lo = bpy.data.objects.new('k', l); sc.collection.objects.link(lo); lo.rotation_euler = (0.9, 0.2, -0.6)
    cd = bpy.data.cameras.new('c'); cam = bpy.data.objects.new('c', cd); sc.collection.objects.link(cam); sc.camera = cam; cd.lens = 45
    fingers = {f'{f}{j}_{s}': (55, 0, 0) for f in ('Index', 'Middle', 'Ring', 'Little') for j in (1, 2, 3) for s in ('L', 'R')}
    TESTS = {
        'jaw_open': ({'Jaw': (28, 0, 0)}, 'face'),
        'reach': ({'UpperArm_L': (-70, 0, 0), 'UpperArm_R': (-70, 0, 0), 'Clavicle_L': (0, 0, 12), 'Clavicle_R': (0, 0, -12)}, 'body'),
        'elbow_finger_curl': (dict({'Forearm_L': (80, 0, 0), 'Forearm_R': (80, 0, 0)}, **fingers), 'body'),
        'hip_bend': ({'Thigh_L': (-60, 0, 0), 'Thigh_R': (-60, 0, 0), 'Shin_L': (70, 0, 0), 'Shin_R': (70, 0, 0)}, 'body'),
        'deep_hunch': ({'Spine': (25, 0, 0), 'Chest': (25, 0, 0), 'Neck': (18, 0, 0), 'Head': (-20, 0, 0)}, 'body'),
    }
    for name, (rot, frame) in TESTS.items():
        pose(rot)
        for side, d in (('front', Vector((0.2, -1, 0.05))), ('side', Vector((-1, -0.15, 0.05)))):
            if frame == 'face':
                hb = rig.pose.bones['Head']; c = rig.matrix_world @ (hb.matrix @ Vector((0, 0.06, -0.03)))
                c = rig.matrix_world @ hb.head + Vector((0, -0.12, 0.05)); dist = 0.9
            else:
                c = Vector((0, -0.05, 0.85)); dist = 3.6
            cam.location = c + d.normalized() * dist
            cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
            sc.render.filepath = os.path.join(CHECK, f'{name}_{side}.png'); bpy.ops.render.render(write_still=True)
    pose({})
    bt.hide_render = False

bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print('SAVED', OUT)
