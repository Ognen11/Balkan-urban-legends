"""Swap the head of an edited Drekavac sculpt for a freshly built one.
blender -b --python merge_head.py -- <edited.blend> <head.blend> <out.blend>
The edited body is kept; only the head region is cut away and replaced.  Adds the
front and side head plates as reference images aligned to the new head.
"""
import bpy, bmesh, os, sys, math, json
HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, '..', 'ModelingReferences')
src, head_path, out = sys.argv[sys.argv.index('--') + 1:][:3]
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(src))
sc = bpy.context.scene
body = bpy.data.objects['Drekavac_Sculpt']
for n in ('Drekavac_Teeth', 'Drekavac_Eyes'):
    if n in bpy.data.objects:
        bpy.data.objects.remove(bpy.data.objects[n])

with bpy.data.libraries.load(os.path.abspath(head_path)) as (a, b):
    b.objects = [n for n in a.objects if n.startswith('Drekavac_')]
new = {}
for o in b.objects:
    sc.collection.objects.link(o)
    new[o.name.split('.')[0] if o.name.split('.')[0] != 'Drekavac_Sculpt' or o != body else o.name] = o
head = [o for o in b.objects if o.name.startswith('Drekavac_Sculpt')][0]
head.name = 'Drekavac_HeadPart'


def box(x0, x1, y0, y1, z0, z1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = ((x0 + x1) / 2 + v.co.x * (x1 - x0), (y0 + y1) / 2 + v.co.y * (y1 - y0),
                (z0 + z1) / 2 + v.co.z * (z1 - z0))
    me = bpy.data.meshes.new('cut')
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new('cut', me)
    sc.collection.objects.link(o)
    return o


def boolean(target, other, op):
    m = target.modifiers.new('b', 'BOOLEAN')
    m.operation, m.object, m.solver = op, other, 'MANIFOLD'
    bpy.context.view_layer.objects.active = target
    before = len(target.data.vertices)
    bpy.ops.object.modifier_apply(modifier=m.name)
    print('BOOL', op, other.name, before, '->', len(target.data.vertices), flush=True)
    bpy.data.objects.remove(other)


# Old head and ears: one slanted cut in side view (no stair steps), plus the ear tips.
def prism(profile, x0, x1):
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for y, z in profile]
    b = [bm.verts.new((x1, y, z)) for y, z in profile]
    n = len(profile)
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new('cut')
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new('cut', me)
    sc.collection.objects.link(o)
    return o


boolean(body, prism([(-0.95, 2.04), (-0.44, 2.04), (-0.37, 2.20), (-0.33, 2.40), (-0.33, 2.85), (-0.95, 2.85)],
                    -0.45, 0.45), 'DIFFERENCE')
for s in (-1, 1):
    boolean(body, box(*sorted((s * 0.09, s * 0.50)), -0.36, -0.17, 2.29, 2.85), 'DIFFERENCE')
bpy.context.view_layer.objects.active = head
hs = head.modifiers.new('soft', 'SMOOTH')
hs.factor, hs.iterations = 0.5, 6
bpy.ops.object.modifier_apply(modifier=hs.name)
boolean(body, head, 'UNION')

# Soften the seam where the new neck meets the sculpted one.
vg = body.vertex_groups.new(name='neck_seam')
for v in body.data.vertices:
    x, y, z = v.co
    if -0.52 < y < -0.20 and 2.02 < z < 2.46 and abs(x) < 0.14:
        w = max(0.0, 1.0 - abs(y + 0.37) / 0.14)
        if w > 0:
            vg.add([v.index], min(1.0, 1.6 * w), 'REPLACE')
sm = body.modifiers.new('seam', 'SMOOTH')
sm.factor, sm.iterations, sm.vertex_group = 0.7, 350, 'neck_seam'
bpy.context.view_layer.objects.active = body
bpy.ops.object.modifier_apply(modifier=sm.name)
body.vertex_groups.remove(body.vertex_groups['neck_seam'])

# Drop any loose crumbs left by the cut.
bm = bmesh.new()
bm.from_mesh(body.data)
seen, islands = set(), []
for v in bm.verts:
    if v in seen:
        continue
    stack, isl = [v], []
    seen.add(v)
    while stack:
        x = stack.pop()
        isl.append(x)
        for e in x.link_edges:
            y = e.other_vert(x)
            if y not in seen:
                seen.add(y)
                stack.append(y)
    islands.append(isl)
islands.sort(key=len, reverse=True)
print('ISLANDS', [len(i) for i in islands[:8]], len(islands))
bmesh.ops.delete(bm, geom=[v for i in islands[1:] for v in i], context='VERTS')
bm.to_mesh(body.data)
bm.free()
body.data.shade_smooth()

# Reference plates, lined up with the new head (front view = 1, side view = 3).
S, E0 = 0.00042, (0.0, -0.595, 2.335)
refs = bpy.data.collections.new('Head references')
sc.collection.children.link(refs)
for name, file, loc, rot in (
        ('REF_Head_Front', '01_Drekavac_Head_Front.png', (0, E0[1], E0[2] + (515 - 627) * S),
         (math.pi / 2, 0, 0)),
        ('REF_Head_Side', '02_Drekavac_Head_Left_Profile.png',
         (0, E0[1] + (627 - 265) * S - 0.04, E0[2] + (545 - 627) * S), (math.pi / 2, 0, math.pi / 2))):
    img = bpy.data.images.load(os.path.abspath(os.path.join(REF, file)))
    img.pack()
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'IMAGE'
    e.data = img
    e.empty_display_size = 1254 * S
    e.location, e.rotation_euler = loc, rot
    e.empty_image_depth = 'BACK'
    e.show_empty_image_perspective = False
    e.show_empty_image_only_axis_aligned = True
    e.hide_select = True
    refs.objects.link(e)
print('OBJECTS', [o.name for o in sc.objects])
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out), compress=True)
