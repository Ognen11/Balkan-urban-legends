"""Scrub old Actions on the revised Lady and render a contact sheet of frames.
blender -b SerbianDancingLady_Revised.blend --python action_check.py -- OUTDIR"""
import bpy, sys, os, math
from mathutils import Vector
out = sys.argv[sys.argv.index('--') + 1]; os.makedirs(out, exist_ok=True)
sc = bpy.context.scene
rig = bpy.data.objects['DancingLadyRig']
for o in list(bpy.data.objects):
    if o.type in ('LIGHT', 'CAMERA'): bpy.data.objects.remove(o)
sc.render.engine = 'BLENDER_EEVEE'; sc.render.resolution_x = 560; sc.render.resolution_y = 760
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (0.03, 0.03, 0.035, 1)
l = bpy.data.lights.new('k', 'SUN'); l.energy = 3.5; lo = bpy.data.objects.new('k', l); sc.collection.objects.link(lo); lo.rotation_euler = (0.9, 0.2, -0.5)
cd = bpy.data.cameras.new('c'); cam = bpy.data.objects.new('c', cd); sc.collection.objects.link(cam); sc.camera = cam; cd.lens = 40
SHOTS = {'SerbianDance': [40, 150, 300, 450], 'StreetRun': [6, 18], 'StreetWalk': [20, 50], 'RoofThrow': [60], 'GrabShakeEat': [80]}
for act, frames in SHOTS.items():
    rig.animation_data.action = bpy.data.actions[act]
    for f in frames:
        sc.frame_set(f)
        hb = rig.pose.bones['Pelvis']; c = rig.matrix_world @ hb.head
        cam.location = c + Vector((2.2, -3.0, 0.2)); cam.rotation_euler = (c + Vector((0, 0, 0.0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out, f'{act}_{f:03d}.png'); bpy.ops.render.render(write_still=True)
        # feet plant: lowest foot vertex height on this frame
        dg = bpy.context.evaluated_depsgraph_get(); hf = bpy.data.objects['Hands and feet'].evaluated_get(dg)
        print('FEET', act, f, round(min((hf.matrix_world @ v.co).z for v in hf.data.vertices), 4))
