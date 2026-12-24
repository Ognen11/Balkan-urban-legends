import bpy, math, sys, os
from mathutils import Vector, Quaternion
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import teeth_build
scene = bpy.context.scene
rig = bpy.data.objects["DancingLadyRig"]
if rig.animation_data:
    rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)
bpy.context.view_layer.update()
print("RIG MW", rig.matrix_world)
up, lo = teeth_build.build_teeth(rig)
REST = {b.name: b.matrix_local.to_quaternion() for b in rig.data.bones}
R = REST["Jaw"]
rig.pose.bones["Jaw"].rotation_quaternion = R.inverted() @ Quaternion((1, 0, 0), math.radians(35)) @ R
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
for o in (up, lo):
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    print("BOX", o.name, [round(min(p[i] for p in pts), 3) for i in range(3)], [round(max(p[i] for p in pts), 3) for i in range(3)], o.hide_render, o.visible_get())
for z in (1.52, 1.505, 1.49, 1.47, 1.45):
    for x in (0.0, 0.03):
        hits = []
        origin = Vector((x, -0.6, z))
        d = Vector((0, 1, 0))
        o2 = origin
        for _ in range(6):
            ok, loc, nrm, idx, obj, mw = scene.ray_cast(dg, o2, d)
            if not ok:
                break
            hits.append("%s@%.3f" % (obj.name, loc.y))
            o2 = loc + d * 0.0005
        print("RAY x=%.2f z=%.3f" % (x, z), hits)
