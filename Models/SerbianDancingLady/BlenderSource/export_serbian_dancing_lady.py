"""Bake the Dancing Lady's Blender materials and export a Godot-ready GLB.

Open the sculpt in background Blender, then run this script with --python.
The source blend is never saved by the exporter.
"""

from collections import defaultdict
from math import radians
from pathlib import Path

import bpy


SOURCE = Path(__file__).resolve().parent
ASSET = SOURCE.parent / "serbian_dancing_lady.glb"
SCENE = bpy.context.scene
CHARACTER = bpy.data.collections["Serbian Dancing Lady"]
EXPORT = bpy.data.collections.new("Godot export geometry")
SCENE.collection.children.link(EXPORT)


def select(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def copy_geometry(source):
    obj = source.copy()
    obj.data = source.data.copy()
    EXPORT.objects.link(obj)
    select([obj])
    if obj.type == "CURVE":
        bpy.ops.object.convert(target="MESH")
    else:
        for modifier in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def decimate(obj, ratio):
    select([obj])
    modifier = obj.modifiers.new("Game mesh simplification", "DECIMATE")
    modifier.ratio = ratio
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def reduced_fibres(source):
    # Source ribbons have 34 spans, two vertices across, and a staggered
    # distribution of lengths. Keep that distribution and simplify each path.
    mesh = source.data
    segments = 34
    stride = 2 * (segments + 1)
    vertices, faces, materials = [], [], []
    for strand in range(len(mesh.vertices) // stride):
        if strand % 5 != 2:
            continue
        start = strand * stride
        target = len(vertices)
        retained = [*range(0, segments, 3), segments]
        for span, step in enumerate(retained):
            index = start + step * 2
            vertices.extend((mesh.vertices[index].co, mesh.vertices[index + 1].co))
            if span:
                end = target + span * 2
                faces.append((end - 2, end - 1, end + 1, end))
                materials.append(mesh.polygons[strand * segments + step - 1].material_index)
    data = bpy.data.meshes.new(source.name + " game strands")
    data.from_pydata(vertices, [], faces)
    data.update()
    for mat in mesh.materials:
        data.materials.append(mat)
    data.polygons.foreach_set("material_index", materials)
    data.polygons.foreach_set("use_smooth", [True] * len(data.polygons))
    obj = bpy.data.objects.new(source.name, data)
    EXPORT.objects.link(obj)
    return obj


GROUPS = defaultdict(list)
DETAILS = defaultdict(list)
OBJECTS = []
for source in sorted(CHARACTER.all_objects, key=lambda obj: obj.name):
    if source.type not in {"MESH", "CURVE"}:
        continue
    material = source.data.materials[0].name
    if source.type == "MESH" and "fibres" in source.name and material.startswith("Black hair"):
        DETAILS["Layered hair"].append(reduced_fibres(source))
        continue
    obj = copy_geometry(source)
    if material.startswith(("Weathered flax", "Charcoal sash")):
        decimate(obj, .055)
        GROUPS["Dress and sash"].append(obj)
    elif material.startswith(("Portrait complexion", "Deep nostril")):
        if len(obj.data.polygons) > 4500:
            decimate(obj, .16)
        GROUPS["Face and neck"].append(obj)
    elif material.startswith("Clouded eyes"):
        decimate(obj, .48)
        GROUPS["Eyes"].append(obj)
    elif material.startswith("Ashen hands and feet"):
        decimate(obj, .075)
        GROUPS["Hands and feet"].append(obj)
    elif material.startswith("Black hair"):
        decimate(obj, .17)
        DETAILS["Layered hair"].append(obj)
    elif material == "Slate nail plates":
        decimate(obj, .22)
        DETAILS["Nail plates"].append(obj)
    elif material.startswith(("Frayed flax", "Recessed dress")):
        DETAILS["Seams and frayed threads"].append(obj)
    else:
        OBJECTS.append(obj)


def join(objects, name):
    select(objects)
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = objects[0]
    obj.name = name
    return obj


def texture_atlas(obj):
    atlas = obj.data.uv_layers.new(name="Game atlas")
    obj.data.uv_layers.active = atlas
    atlas.active_render = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=radians(67), island_margin=.006)
    bpy.ops.object.mode_set(mode="OBJECT")


def image_for(name, size, non_color=False):
    texture = bpy.data.images.new(name, width=size, height=size, alpha=False)
    if non_color:
        texture.colorspace_settings.name = "Non-Color"
    return texture


def bake(obj, image, kind):
    """Copy the working shaders so all changes stay isolated to the export."""
    unique = {}
    for i, mat in enumerate(obj.data.materials):
        if mat not in unique:
            working = mat.copy()
            nodes = working.node_tree.nodes
            links = working.node_tree.links
            target = nodes.new("ShaderNodeTexImage")
            target.image = image
            nodes.active = target
            if kind == "EMIT":
                shader = nodes.get("Principled BSDF")
                base = shader.inputs["Base Color"]
                emission = nodes.new("ShaderNodeEmission")
                if base.is_linked:
                    links.new(base.links[0].from_socket, emission.inputs["Color"])
                else:
                    emission.inputs["Color"].default_value = base.default_value
                links.new(emission.outputs[0], nodes.get("Material Output").inputs["Surface"])
            unique[mat] = working
        obj.data.materials[i] = unique[mat]
    bpy.ops.object.bake(type=kind, margin=8, use_clear=True)
    image.pack()


def bake_surface(label, members, size, roughness, normal_size=0):
    obj = join(members, label)
    triangulate = obj.modifiers.new("Match baked and exported triangles", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=triangulate.name)
    texture_atlas(obj)
    originals = list(obj.data.materials)
    base = image_for(label + " color", size)
    bake(obj, base, "EMIT")
    normal = None
    if normal_size:
        for i, mat in enumerate(originals):
            obj.data.materials[i] = mat
        normal = image_for(label + " tangent normal", normal_size, non_color=True)
        bake(obj, normal, "NORMAL")

    for layer in list(obj.data.uv_layers):
        if layer.name != "Game atlas":
            obj.data.uv_layers.remove(layer)
    material = bpy.data.materials.new(label)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = roughness
    image = nodes.new("ShaderNodeTexImage")
    image.image = base
    links.new(image.outputs["Color"], shader.inputs["Base Color"])
    if normal:
        image = nodes.new("ShaderNodeTexImage")
        image.image = normal
        decode = nodes.new("ShaderNodeNormalMap")
        links.new(image.outputs["Color"], decode.inputs["Color"])
        links.new(decode.outputs["Normal"], shader.inputs["Normal"])

    obj.data.materials.clear()
    obj.data.materials.append(material)
    obj.data.polygons.foreach_set("material_index", [0] * len(obj.data.polygons))
    return obj


SCENE.render.engine = "CYCLES"
SCENE.cycles.device = "CPU"
SCENE.cycles.samples = 2
SCENE.cycles.use_denoising = False
for obj in list(CHARACTER.all_objects):
    obj.hide_render = True
    obj.hide_set(True)

for label, size, roughness, normal in (
    ("Dress and sash", 2048, .86, 1024),
    ("Face and neck", 2048, .65, 1024),
    ("Eyes", 512, .35, 0),
    ("Hands and feet", 1024, .65, 512),
):
    print(f"Baking {label}", flush=True)
    OBJECTS.append(bake_surface(label, GROUPS[label], size, roughness, normal))

for label, pieces in DETAILS.items():
    OBJECTS.append(join(pieces, label))

select(OBJECTS)
triangle_count = 0
for obj in OBJECTS:
    obj.data.calc_loop_triangles()
    triangle_count += len(obj.data.loop_triangles)
print(f"Exporting {len(OBJECTS)} meshes with {triangle_count:,} triangles", flush=True)
bpy.ops.export_scene.gltf(
    filepath=str(ASSET),
    export_format="GLB",
    use_selection=True,
    export_yup=True,
    export_animations=False,
    export_cameras=False,
    export_lights=False,
    export_tangents=True,
)
assert ASSET.stat().st_size > 0
