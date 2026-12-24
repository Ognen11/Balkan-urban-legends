import bpy
from mathutils import Vector
rig = bpy.data.objects["DancingLadyRig"]
for name in ("Face and neck", "Eyes", "Scalp cap", "Hands and feet"):
    o = bpy.data.objects.get(name)
    if not o:
        continue
    me = o.data
    gi = {g.index: g.name for g in o.vertex_groups}
    mw = o.matrix_world
    jaw = [mw @ v.co for v in me.vertices if any(gi.get(g.group) == "Jaw" and g.weight > 0.5 for g in v.groups)]
    print("OBJ", name, len(me.vertices), "jawverts", len(jaw))
    if jaw:
        xs = [p.x for p in jaw]; ys = [p.y for p in jaw]; zs = [p.z for p in jaw]
        print("JAWBOX", round(min(xs), 3), round(max(xs), 3), round(min(ys), 3), round(max(ys), 3), round(min(zs), 3), round(max(zs), 3))
    # mouth slice: front verts between z 1.46 and 1.54, |x|<0.04
    sl = [mw @ v.co for v in me.vertices if abs((mw @ v.co).x) < 0.006 and 1.44 < (mw @ v.co).z < 1.56]
    sl.sort(key=lambda p: p.z)
    for p in sl:
        if p.y < -0.05:
            print("MID", round(p.y, 4), round(p.z, 4))
    # boundary (open) edges near mouth
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me)
    bnd = [mw @ v.co for v in bm.verts if v.is_boundary and 1.44 < (mw @ v.co).z < 1.56 and (mw @ v.co).y < -0.04]
    if bnd:
        print("BOUNDARY", len(bnd), "x", round(min(p.x for p in bnd), 3), round(max(p.x for p in bnd), 3), "y", round(min(p.y for p in bnd), 3), round(max(p.y for p in bnd), 3), "z", round(min(p.z for p in bnd), 3), round(max(p.z for p in bnd), 3))
for b in ("Head", "Jaw"):
    bb = rig.data.bones[b]
    print("BONE", b, tuple(round(x, 3) for x in bb.head_local), tuple(round(x, 3) for x in bb.tail_local))
