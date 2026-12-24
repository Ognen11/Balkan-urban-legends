import bpy, os
R = r"C:\Users\ognje\Documents\balkan-urban-legends"


def dump(tag):
    print("I ====", tag)
    for o in bpy.data.objects:
        if o.type == 'MESH':
            print("I MESH", o.name, len(o.data.vertices), len(o.data.polygons), "parent", o.parent.name if o.parent else None, o.parent_type, o.parent_bone,
                  "mods", [m.type for m in o.modifiers], "keys", bool(o.data.shape_keys), "mats", [m.name if m else None for m in o.data.materials], "vg", len(o.vertex_groups),
                  "hide", o.hide_render, "dim", [round(x, 2) for x in o.dimensions], "colors", [a.name for a in o.data.color_attributes], "uv", len(o.data.uv_layers))
        elif o.type == 'ARMATURE':
            print("I RIG", o.name, len(o.data.bones), tuple(round(x, 3) for x in o.location), tuple(round(x, 3) for x in o.scale))


def bones(rig, words):
    for b in rig.data.bones:
        if any(w in b.name.lower() for w in words):
            print("I BONE", b.name, "<-", b.parent.name if b.parent else None, "conn", b.use_connect, "h", [round(x, 3) for x in b.head_local], "t", [round(x, 3) for x in b.tail_local])


bpy.ops.wm.open_mainfile(filepath=os.path.join(R, "Models", "Player", "BlenderSource", "PlayableCharacter.blend"))
dump("PLAYABLE")
v = bpy.data.objects["Caretaker_Rig"]
bones(v, ["root", "pelvis", "spine", "clavicle", "shoulder", "arm", "leg", "neck", "head", "jaw", "foot", "wrist"])
for o in bpy.data.objects:
    if o.type == 'MESH':
        print("I WORLD", o.name, [round(x, 3) for x in o.matrix_world.translation], [round(x, 3) for x in o.matrix_world.to_scale()], [m.type + ":" + str(getattr(m, "object", None) and m.object.name) + ":" + str(m.show_viewport) for m in o.modifiers])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(R, "Models", "Player", "Caretaker.glb"))
dump("GLB CARETAKER")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(R, "Models", "BabaRoga", "BabaRoga_RefMatch.glb"))
dump("GLB BABA")
b = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
bones(b, [""])
print("I DONE")
