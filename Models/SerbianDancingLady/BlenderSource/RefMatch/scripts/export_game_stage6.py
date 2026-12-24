# Export the remodelled Dancing Lady (stage6_mcp.blend) to the game glb.
# blender -b data/stage6_mcp.blend --python scripts/export_game.py
# Keeps the serbian_dancing_lady_animated.glb contract: DancingLadyRig (30 bones),
# actions GrabShakeEat, RoofThrow, SerbianDance, StreetRun, StreetWalk.
# The source .blend is not saved; everything below happens on the loaded copy.
import bpy
from pathlib import Path

ROOT = Path(bpy.data.filepath).parents[5]          # repo root
MODEL = ROOT / "Models" / "SerbianDancingLady"
TEX = Path(bpy.data.filepath).parents[1] / "textures"
OUT = MODEL / "serbian_dancing_lady_animated.glb"
scene = bpy.context.scene
rig = bpy.data.objects["DancingLadyRig"]
coll = bpy.data.collections["Serbian Dancing Lady • dance rig"]
meshes = [o for o in coll.objects if o.type == "MESH" and not o.hide_render]
print("EXPORT MESHES", [o.name for o in meshes])


def principled(mat):
    return next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def bake_color(obj, mat, name, size=1024):
    """Bake the procedural base colour of mat on obj into a fresh UV map and image."""
    me = obj.data
    uv = me.uv_layers.new(name="BakeUV")
    me.uv_layers.active = uv
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(name, size, size)
    nt = mat.node_tree
    b = principled(mat)
    src = b.inputs["Base Color"].links[0].from_socket
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(src, em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.device = "CPU"
    bpy.ops.object.bake(type="EMIT", margin=8)
    img.filepath_raw = str(TEX / f"{name}.png")
    img.file_format = "PNG"
    img.save()
    # Replace the procedural tree with the baked image.
    for n in list(nt.nodes):
        if n not in (b, out, tex):
            nt.nodes.remove(n)
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "BakeUV"
    nt.links.new(uvn.outputs[0], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    # Only the baked UV map goes to the game.
    for layer in list(me.uv_layers):
        if layer.name != "BakeUV":
            me.uv_layers.remove(layer)
    me.uv_layers["BakeUV"].active_render = True


bake_color(bpy.data.objects["Eyes"], bpy.data.materials["Lady eyes stare"], "Lady_Eyes_Stare")

# Hair cards: glTF only understands a straight image-alpha link (alpha clip set below).
hair = bpy.data.materials["Lady hair cards"]
nt = hair.node_tree
b = principled(hair)
img = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
for link in list(b.inputs["Alpha"].links):
    nt.links.remove(link)
nt.links.new(img.outputs["Alpha"], b.inputs["Alpha"])
for n in list(nt.nodes):
    if n.type == "MATH":
        nt.nodes.remove(n)
hair.blend_method = "CLIP" if hasattr(hair, "blend_method") else None
try:
    hair.alpha_threshold = 0.4
except AttributeError:
    pass

# In rest position every clip exports frozen.
rig.data.pose_position = "POSE"
scene.frame_set(1)
rig.animation_data.action = bpy.data.actions["SerbianDance"]
bpy.ops.object.select_all(action="DESELECT")
for o in [rig, *meshes]:
    o.hide_set(False)
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=str(OUT), use_selection=True, export_format="GLB",
    export_yup=True, export_apply=True, export_animations=True,
    export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_range=True,
    export_anim_slide_to_zero=True, export_cameras=False, export_lights=False,
    export_tangents=True)
print("WROTE", OUT)

import subprocess, sys as _s
subprocess.run([_s.executable, str(Path(__file__).with_name("glb_hair_mask.py")), str(OUT)], check=True)
