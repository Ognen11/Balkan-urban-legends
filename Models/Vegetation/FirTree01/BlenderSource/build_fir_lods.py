"""Builds light versions of the scanned firs for forests with thousands of trees.

1. godot --headless --path . --script res://Models/Vegetation/FirTree01/BlenderSource/export_wide_firs.gd -- <work dir>
2. blender -b --python build_fir_lods.py -- <work dir>
3. godot --headless --path . --script res://Models/Vegetation/FirTree01/BlenderSource/pack_fir_lods.gd -- <work dir>
"""
import random
import statistics
import sys

import bmesh
import bpy

work = sys.argv[sys.argv.index("--") + 1]
SINK = 0.45  # buries the root plate, which otherwise floats on slopes
# per level: trunk faces, branch faces, share of twigs kept, twig growth
# Terrain3D switches detail for a whole 32 m cell at once, so even the near level is drawn by the hundred.
LEVELS = [
    {"a": (650, 1300, 0.085, 2.6), "b": (650, 1200, 0.16, 2.0), "c": (650, 1200, 0.60, 1.25)},
    {"a": (160, 300, 0.028, 4.0), "b": (160, 300, 0.05, 3.2), "c": (160, 300, 0.18, 2.1)},
]


def islands(bm):
    seen, out = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        seen.add(v)
        stack, isl = [v], []
        while stack:
            x = stack.pop()
            isl.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y not in seen:
                    seen.add(y)
                    stack.append(y)
        out.append(isl)
    return out


def part(src, names, title):
    ob = src.copy()
    ob.data = src.data.copy()
    ob.name = title
    bpy.context.collection.objects.link(ob)
    keep = {i for i, m in enumerate(ob.data.materials) if m.name.split(".")[0] in names}
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in keep], context="FACES")
    return ob, bm


def smooth_stubs(bm):
    """Pulls broken-off stubs back to the trunk, or simplifying stretches them into blades."""
    rings = {}
    for v in bm.verts:
        rings.setdefault(int(v.co.z / 0.25), []).append(v)
    for level, ring in rings.items():
        if level < 4:
            continue  # the root flare is meant to spread
        cx, cy = (statistics.median(v.co[a] for v in ring) for a in (0, 1))
        radius = statistics.median(((v.co.x - cx) ** 2 + (v.co.y - cy) ** 2) ** 0.5 for v in ring)
        for v in ring:
            far = ((v.co.x - cx) ** 2 + (v.co.y - cy) ** 2) ** 0.5
            if far > radius * 1.2:
                v.co.x = cx + (v.co.x - cx) * radius * 1.2 / far
                v.co.y = cy + (v.co.y - cy) * radius * 1.2 / far


def finish(ob, bm, faces=None):
    bm.to_mesh(ob.data)
    bm.free()
    if faces and len(ob.data.polygons) > faces:
        mod = ob.modifiers.new("d", "DECIMATE")
        mod.ratio = faces / len(ob.data.polygons)
        bpy.context.view_layer.objects.active = ob
        with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
            bpy.ops.object.modifier_apply(modifier="d")
    for v in ob.data.vertices:
        v.co.z -= SINK


bpy.ops.wm.read_factory_settings(use_empty=True)
made = []
for k in "abc":
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f"{work}/wide_{k}.glb")
    src = next(o for o in set(bpy.data.objects) - before if o.type == "MESH")
    for lod, table in enumerate(LEVELS):
        trunk_faces, branch_faces, twig_share, growth = table[k]
        rng = random.Random(7)
        ob, bm = part(src, {"Fir Trunk Bark"}, f"{k}{lod}_trunk")
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        smooth_stubs(bm)
        finish(ob, bm, trunk_faces)
        made.append(ob)
        ob, bm = part(src, {"Fir_bark"}, f"{k}{lod}_branch")
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        # Whole branches, longest first: simplifying them instead turns them into blades.
        isl = sorted(islands(bm), key=lambda i: -max((v.co - i[0].co).length for v in i))
        drop, used = [], 0
        for i in isl:
            faces = len({f for v in i for f in v.link_faces})
            if used + faces > branch_faces:
                drop += i
            else:
                used += faces
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        finish(ob, bm)
        made.append(ob)
        ob, bm = part(src, {"Fir_twig"}, f"{k}{lod}_twig")
        drop = []
        for i in islands(bm):
            if rng.random() > twig_share:
                drop += i
                continue
            c = sum((v.co for v in i), i[0].co * 0) / len(i)
            for v in i:
                v.co = c + (v.co - c) * growth
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        finish(ob, bm)
        made.append(ob)
        print("FIR", k, lod, [(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in made[-3:]])
    bpy.data.objects.remove(src)
for o in bpy.data.objects:
    o.select_set(o in made)
bpy.ops.export_scene.gltf(filepath=f"{work}/fir_lods.glb", use_selection=True, export_animations=False)
