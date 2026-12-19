"""Get a freshly built sculpt ready to open: flesh material, reference plates, viewport.

blender -b drekavac_clean.blend --python finish_model.py
Saves the file in place.
"""
import os
import sys
import math
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, '..', 'ModelingReferences')
sys.path.insert(0, HERE)
import skin_material  # noqa: E402

sc = bpy.context.scene
sculpt = bpy.data.objects['Drekavac_Sculpt']
skin = skin_material.make_skin()
sculpt.data.materials.clear()
sculpt.data.materials.append(skin)


def plate_empty(coll, name, file, size, loc, rot):
    img = bpy.data.images.load(os.path.abspath(os.path.join(REF, file)))
    img.pack()
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'IMAGE'
    e.data = img
    e.empty_display_size = size
    e.location, e.rotation_euler = loc, rot
    e.empty_image_depth = 'BACK'
    e.show_empty_image_perspective = False
    e.show_empty_image_only_axis_aligned = True
    e.hide_select = True
    e.hide_render = True
    coll.objects.link(e)


for c in [c for c in bpy.data.collections if c.name.endswith('references')]:
    for o in list(c.objects):
        bpy.data.objects.remove(o)
    bpy.data.collections.remove(c)

# Head plates 01 / 02, lined up with the head (front view = numpad 1, side view = numpad 3).
S, E0 = 0.00042, (0.0, -0.595, 2.335)
head = bpy.data.collections.new('Head references')
sc.collection.children.link(head)
plate_empty(head, 'REF_Head_Front', '01_Drekavac_Head_Front.png', 1254 * S,
            (0, E0[1], E0[2] + (515 - 627) * S), (math.pi / 2, 0, 0))
plate_empty(head, 'REF_Head_Side', '02_Drekavac_Head_Left_Profile.png', 1254 * S,
            (0, E0[1] + (627 - 265) * S - 0.04, E0[2] + (545 - 627) * S), (math.pi / 2, 0, math.pi / 2))
# Body plates 03 / 04 (hidden to start with: tick the collection to compare the whole body).
body = bpy.data.collections.new('Body references')
sc.collection.children.link(body)
plate_empty(body, 'REF_Body_Front', '03_Drekavac_Body_Front.png', 2.913, (0, 0, 1.246), (math.pi / 2, 0, 0))
plate_empty(body, 'REF_Body_Side', '04_Drekavac_Body_Left_Profile.png', 2.887, (0, -0.09, 1.229),
            (math.pi / 2, 0, math.pi / 2))
bpy.context.view_layer.layer_collection.children['Body references'].hide_viewport = True

# Open in Material Preview so the skin shows straight away.
for scr in bpy.data.screens:
    for area in scr.areas:
        if area.type == 'VIEW_3D':
            sp = area.spaces[0]
            sp.shading.type = 'MATERIAL'
            sp.clip_end = 100
bpy.ops.wm.save_mainfile(compress=True)
print('FINISHED', bpy.data.filepath)
