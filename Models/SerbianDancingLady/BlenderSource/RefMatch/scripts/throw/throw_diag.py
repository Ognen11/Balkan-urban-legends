# Orthographic side checks of preview_scene.blend: front (-Y) is image LEFT.
import bpy, sys, os
from mathutils import Vector
argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
scene = bpy.context.scene
rig = bpy.data.objects["DancingLadyRig"]
cam = bpy.data.objects.new("Ortho", bpy.data.cameras.new("Ortho"))
scene.collection.objects.link(cam)
cam.data.type = "ORTHO"
cam.data.ortho_scale = float(argv[2]) if len(argv) > 2 else 3.2
cam.location = (6, -0.2, 0.3) if len(argv) > 2 else (6, -0.6, 1.1)
cam.rotation_euler = (Vector((-1, 0, 0))).to_track_quat("-Z", "Y").to_euler()
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 640, 640
scene.render.image_settings.file_format = "JPEG"
for o in scene.objects:
    if o.name.startswith(("Facade", "Window", "RedCross")):
        o.hide_render = True
fps = scene.render.fps
for t in [float(x) for x in argv[1].split(",")]:
    f = 1 + int(round((t - 0.35) * fps))
    scene.frame_set(f)
    hl = rig.matrix_world @ rig.pose.bones["Hand.L"].head
    hd = rig.matrix_world @ rig.pose.bones["Head"].head
    pl = bpy.data.objects["Player"].matrix_world.translation
    print("DIAG t=%.2f handL=%s head=%s player=%s" % (t, tuple(round(v, 2) for v in hl), tuple(round(v, 2) for v in hd), tuple(round(v, 2) for v in pl)))
    scene.render.filepath = os.path.join(OUT, "diag_%.2f.jpg" % t)
    bpy.ops.render.render(write_still=True)
