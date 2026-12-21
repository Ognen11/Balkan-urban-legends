"""Render a strip of side-view frames of a walk clip, with the ground scrolling at clip speed.

    blender -b <rig.blend> --python tools/blender/walk_preview.py -- <rig> <action> <speed> <out.png> [frames] [side|staff|front]

Footprints are drawn as small marks that move back with the ground, so a planted foot
should stay on its mark from frame to frame.
"""
import bpy
import math
import sys

argv = sys.argv[sys.argv.index('--') + 1:]
rig_name, action_name, speed, out = argv[0], argv[1], float(argv[2]), argv[3]
count = int(argv[4]) if len(argv) > 4 else 8
sc = bpy.context.scene
rig = bpy.data.objects[rig_name]
act = bpy.data.actions[action_name]
rig.animation_data_create()
rig.animation_data.action = act
if hasattr(rig.animation_data, 'action_slot') and len(getattr(act, 'slots', [])):
    rig.animation_data.action_slot = act.slots[0]
f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
fps = sc.render.fps / sc.render.fps_base

for o in list(sc.objects):
    if o.type in ('CAMERA', 'LIGHT'):
        o.hide_render = True
rig.data.pose_position = 'POSE'
view = argv[5] if len(argv) > 5 else 'side'
bpy.ops.mesh.primitive_plane_add(size=1)
ground = bpy.context.object
ground.scale = (0.6, 12, 1)
mat = bpy.data.materials.new('walk_ground')
mat.diffuse_color = (0.25, 0.25, 0.27, 1)
ground.data.materials.append(mat)
marks = []
mm = bpy.data.materials.new('walk_marks')
mm.diffuse_color = (0.9, 0.35, 0.1, 1)
for i in range(-30, 31):
    bpy.ops.mesh.primitive_cube_add(size=1)
    c = bpy.context.object
    c.scale = (0.7, 0.012, 0.004)
    c.data.materials.append(mm)
    marks.append((c, i * 0.25))

cam_data = bpy.data.cameras.new('walk_cam')
cam_data.type = 'ORTHO'
cam_data.ortho_scale = 2.4
cam = bpy.data.objects.new('walk_cam', cam_data)
sc.collection.objects.link(cam)
turn = {'side': math.pi / 2, 'staff': -math.pi / 2, 'front': math.pi * 0.14, 'back': math.pi * 0.8}[view]
cam.location = (6 * math.sin(turn), -6 * math.cos(turn), 0.95)
cam.rotation_euler = (math.pi / 2, 0, turn)
sc.camera = cam
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'
sc.display.shading.color_type = 'MATERIAL'
sc.display.shading.show_shadows = False
sc.render.resolution_x, sc.render.resolution_y = 360, 540
sc.render.film_transparent = False

import os
tmp = os.path.splitext(out)[0] + '_frames'
os.makedirs(tmp, exist_ok=True)
paths = []
for k in range(count):
    f = f0 + (f1 - f0) * k / count
    sc.frame_set(int(f), subframe=f - int(f))
    t = (f - f0) / fps
    for c, y in marks:
        c.location = (0, ((y + speed * t) % 15.0) - 7.5, 0.001)
    sc.render.filepath = os.path.join(tmp, f'{k:02d}.png')
    bpy.ops.render.render(write_still=True)
    paths.append(sc.render.filepath)

# stitch into one strip
imgs = [bpy.data.images.load(p) for p in paths]
w, h = imgs[0].size
strip = bpy.data.images.new('strip', w * len(imgs), h)
px = [0.0] * (w * len(imgs) * h * 4)
for i, im in enumerate(imgs):
    src = list(im.pixels)
    for row in range(h):
        a = row * w * 4
        b = (row * w * len(imgs) + i * w) * 4
        px[b:b + w * 4] = src[a:a + w * 4]
strip.pixels = px
strip.filepath_raw = out
strip.file_format = 'PNG'
strip.save()
print('WROTE', out)
