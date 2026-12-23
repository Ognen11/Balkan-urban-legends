"""Rough timber post with Poly Haven's Lantern 01 (CC0, already in the game) hanging from its arm.
Same height and lantern position as the old street lamp, so the level's lights still line up.
blender --background --factory-startup --python build_lantern_post.py -- <repo> <out.glb>
Then tests/bake_lantern_post.gd turns the glb into Models/BabaRoga/Props/LanternPost.res."""
import bpy, sys
from mathutils import Vector, noise
repo, out = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
col = bpy.context.scene.collection

wood = bpy.data.materials.new("Timber")
iron = bpy.data.materials.new("Iron")

def beam(name, a, b, w0, w1, seed, rings=18, warp=0.012):
    """A hewn beam: eight sides, chamfered corners, uneven faces, slightly bent."""
    a, b = Vector(a), Vector(b); d = (b - a); L = d.length; d.normalize()
    side = d.cross(Vector((0, 1, 0)));  side = side.normalized() if side.length > .1 else Vector((1, 0, 0))
    up = side.cross(d).normalized()
    # half-size corners of a square with its edges cut off
    c = 0.74
    prof = [(1, -c), (1, c), (c, 1), (-c, 1), (-1, c), (-1, -c), (-c, -1), (c, -1)]
    vs, fs, uv = [], [], []
    for r in range(rings + 1):
        t = r / rings; w = (w0 + (w1 - w0) * t) * .5
        o = Vector((noise.noise((seed, t * 1.7, 0)), noise.noise((seed + 9, t * 1.7, 0)), 0)) * warp * min(1, t * 4)
        for k, (x, y) in enumerate(prof):
            j = 1 + 0.10 * noise.noise((seed + k * 1.3, t * L * 5, 3)) + 0.05 * noise.noise((seed + k * 5.1, t * L * 19, 7))
            vs.append(a + d * (L * t) + side * (x * w * j + o.x) + up * (y * w * j + o.y))
    n = len(prof)
    for r in range(rings):
        for k in range(n):
            fs.append((r*n+k, r*n+(k+1) % n, (r+1)*n+(k+1) % n, (r+1)*n+k))
    fs += [tuple(reversed(range(n))), tuple(range(rings*n, rings*n+n))]
    me = bpy.data.meshes.new(name); me.from_pydata(vs, [], fs); me.materials.append(wood)
    lay = me.uv_layers.new(name="UVMap"); per = 1.0
    for f in me.polygons:
        for li in f.loop_indices:
            v = me.loops[li].vertex_index
            if len(f.vertices) == 4 and f.index < rings * n:
                k = f.index % n; q = v % n; s = (k + 1 if q != k else k) / n
                lay.data[li].uv = (s * .3 + seed * .21, ((v // n) / rings) * L * .7 + seed * .37)
            else:
                p = (vs[v] - a); lay.data[li].uv = (p.dot(side) * 2 + .3, p.dot(up) * 2 + .3)
    ob = bpy.data.objects.new(name, me); col.objects.link(ob)
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(); bpy.ops.object.mode_set(mode="OBJECT")
    for f in me.polygons: f.use_smooth = False
    ob.select_set(False)
    return ob

X = -0.30      # the post stands beside the lantern, which hangs where the old lamp's was
beam("Post", (X, 0, -0.25), (X + .012, 0.006, 2.44), .115, .092, 1.0, 26)
beam("Arm", (X - .13, 0, 2.325), (0.075, 0, 2.352), .066, .054, 4.0, 10, .004)
beam("Brace", (X + .03, 0, 2.02), (X + .235, 0, 2.31), .046, .042, 7.0, 6, .003)

def curve(name, pts, r):
    cu = bpy.data.curves.new(name, "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = r; cu.bevel_resolution = 1; cu.resolution_u = 4
    sp = cu.splines.new("BEZIER"); sp.bezier_points.add(len(pts) - 1)
    for p, c in zip(sp.bezier_points, pts):
        p.co = c; p.handle_left_type = p.handle_right_type = "AUTO"
    cu.materials.append(iron); ob = bpy.data.objects.new(name, cu); col.objects.link(ob); return ob
# strap over the arm, and the hook under it
curve("Strap", [(0, .031, 2.30), (0, .034, 2.386), (0, -.034, 2.386), (0, -.031, 2.30)], .0045)
curve("Hook", [(0, 0, 2.325), (0, 0, 2.285), (0, .014, 2.268), (0, 0, 2.252), (0, -.012, 2.264)], .0045)
for z in (2.27, 2.355):       # forged nails
    bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=4, radius=.009, location=(X + .05, -.03, z))
    bpy.context.object.data.materials.append(iron)

before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=repo + "/Models/polyhaven/Lantern_01/Lantern_01_1k.gltf")
new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
bpy.context.view_layer.update()
pts = [o.matrix_world @ v.co for o in new for v in o.data.vertices]
lo = min(p.z for p in pts); hi = max(p.z for p in pts)
s = 0.36 / (hi - lo)
for o in [o for o in bpy.data.objects if o not in before and o.parent is None]:
    o.scale = [c * s for c in o.scale]
    o.location = (0, 0, 2.262 - hi * s)
# Thirty of these stand in the woods, so the lantern keeps a quarter of its triangles.
for o in new:
    d = o.modifiers.new("Lighter", "DECIMATE"); d.ratio = 0.22
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="Lighter")
bpy.ops.object.select_all(action="SELECT")
for o in bpy.context.selected_objects:
    if o.type == "CURVE":
        bpy.context.view_layer.objects.active = o
bpy.ops.object.convert(target="MESH")
bpy.context.view_layer.update()
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.join(); bpy.ops.object.transform_apply()
ob = bpy.context.object; ob.name = "LanternPost"
print("TRIS", sum(len(p.vertices) - 2 for p in ob.data.polygons), "MATS", [m.name for m in ob.data.materials])
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format="GLB", export_image_format="NONE")
