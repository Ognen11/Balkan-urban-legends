import bpy, os
bpy.ops.wm.read_factory_settings(use_empty=True)
r=os.getcwd()+"/"
bpy.ops.import_scene.gltf(filepath=r+"Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/book_encyclopedia_set_01/book_encyclopedia_set_01_1k.gltf")
ms=[o for o in bpy.data.objects if o.type=="MESH"]
for o in ms:
    print("BEFORE",o.name,sum(len(p.vertices)-2 for p in o.data.polygons),o.dimensions[:])
    m=o.modifiers.new("d","DECIMATE"); m.ratio=0.045
for m in bpy.data.materials:
    if "paper" in m.name and m.use_nodes:
        for n in m.node_tree.nodes:
            if n.type=="BSDF_PRINCIPLED":
                for l in list(n.inputs["Roughness"].links): m.node_tree.links.remove(l)
                n.inputs["Roughness"].default_value=0.85
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active=ms[0]
if len(ms)>1: bpy.ops.object.convert(target="MESH"); bpy.ops.object.join()
bpy.ops.export_scene.gltf(filepath=r+"CityAssets/Interiors/GramophoneRooms/books.glb",export_apply=True,export_image_format="JPEG")
dg=bpy.context.evaluated_depsgraph_get()
o=bpy.context.view_layer.objects.active.evaluated_get(dg); print("AFTER",sum(len(p.vertices)-2 for p in o.data.polygons))
