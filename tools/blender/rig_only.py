"""Copy just an armature and its actions out of a heavy .blend: -- <src.blend> <rig> <out.blend>"""
import bpy, sys
src, name, out = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
with bpy.data.libraries.load(src, link=False) as (a, b):
    b.objects = [name]
    b.actions = list(a.actions)
rig = b.objects[0]
bpy.context.scene.collection.objects.link(rig)
bpy.context.scene.render.fps = 60
for act in bpy.data.actions:
    act.use_fake_user = True
rig.data.pose_position = 'POSE'
print('RIG', rig.name, len(rig.data.bones), sorted(x.name for x in bpy.data.actions), [o.name for o in bpy.data.objects])
bpy.ops.wm.save_as_mainfile(filepath=out)
