# Close-up of the Lady's mouth at several jaw angles (rest pose), to plan the teeth.
# blender -b data/stage6_mcp.blend --python scripts/throw/mouth_probe.py -- OUTDIR
import bpy, math, sys, os
from mathutils import Vector, Quaternion

out = sys.argv[sys.argv.index("--") + 1]
TAG = "t" if "--teeth" in sys.argv else ""
os.makedirs(out, exist_ok=True)
scene = bpy.context.scene
rig = bpy.data.objects["DancingLadyRig"]
if rig.animation_data:
    rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import teeth_build
bpy.context.view_layer.update()
if "--teeth" in sys.argv: teeth_build.build_teeth(rig)
REST = {b.name: b.matrix_local.to_quaternion() for b in rig.data.bones}
cam_d = bpy.data.cameras.new("Probe")
cam_d.lens = 85
cam_d.clip_start = 0.01
cam = bpy.data.objects.new("Probe", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam
key = bpy.data.lights.new("K", "AREA")
key.energy = 30
k = bpy.data.objects.new("K", key)
k.location = (0.3, -0.8, 1.9)
k.rotation_euler = (math.radians(55), 0, math.radians(20))
scene.collection.objects.link(k)
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
scene.eevee.taa_render_samples = 16
scene.render.resolution_x = scene.render.resolution_y = 512
scene.render.image_settings.file_format = "JPEG"
for view, pos in (("front", (0, -0.55, 1.53)), ("low", (0.12, -0.45, 1.40))):
    cam.location = pos
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = (Vector((0, -0.05, 1.51)) - Vector(pos)).to_track_quat("-Z", "Y")
    for jaw in (0, 20, 35):
        R = REST["Jaw"]
        rig.pose.bones["Jaw"].rotation_quaternion = R.inverted() @ Quaternion((1, 0, 0), math.radians(jaw)) @ R
        for side, sign in (("L", 1), ("R", -1)):
            c = "Cheek." + side
            rig.pose.bones[c].location = REST[c].inverted() @ Vector((sign * 0.033, -0.010, 0.022))
        scene.render.filepath = os.path.join(out, "mouth%s_%s_%02d.jpg" % (TAG, view, jaw))
        bpy.ops.render.render(write_still=True)
print("PROBE DONE")
