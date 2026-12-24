import bpy, json
rig = bpy.data.objects["DancingLadyRig"]
print("FPS", bpy.context.scene.render.fps, bpy.context.scene.render.fps_base)
for b in rig.data.bones:
    print("BONE", b.name, b.parent.name if b.parent else None, tuple(round(x,3) for x in b.head_local), tuple(round(x,3) for x in b.tail_local), round(b.roll if hasattr(b,'roll') else 0,3))
print("RIGMW", [tuple(round(x,3) for x in r) for r in rig.matrix_world])
for a in bpy.data.actions:
    fc = a.fcurves if hasattr(a, "fcurves") else []
    try:
        n = len(a.fcurves)
    except Exception:
        n = -1
    print("ACTION", a.name, tuple(a.frame_range), n, a.users)
for pb in rig.pose.bones:
    print("PB", pb.name, pb.rotation_mode, len(pb.constraints))
print("OBJS", [(o.name, o.type, o.parent.name if o.parent else None) for o in bpy.data.objects])
