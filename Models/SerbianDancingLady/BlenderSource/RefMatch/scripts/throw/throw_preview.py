# Preview renders of the cinematic RoofThrow on a mock hospital roof.
# blender -b data/stage6_mcp.blend --python scripts/throw/throw_preview.py -- OUTDIR
# Runs throw_anim.py on the loaded copy (nothing is saved), adds a roof, a stand-in player
# that rides her hands and is launched at the release like the game does, and renders
# a cinematic side view and the player's own view (what the game camera shows).
import bpy, math, sys, os
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
here = os.path.dirname(os.path.abspath(__file__))
sys.argv = [a for a in sys.argv if a not in argv]  # throw_anim must not --save/--export
exec(compile(open(os.path.join(here, "throw_anim.py"), encoding="utf-8").read(), "throw_anim.py", "exec"))

scene = bpy.context.scene
rig = bpy.data.objects["DancingLadyRig"]
rig.animation_data.action = bpy.data.actions["RoofThrow"]
START = 0.35            # the game cuts to the roof here
RELEASE = 2.76
TAIL = 1.9              # seconds of fall after the clip ends
FWD = Vector((0, -1, 0))
LAUNCH = FWD * 6.2 + Vector((0, 0, 3.4))
G = 9.8
HEIGHT = 30.0

for o in list(scene.objects):
    if o.type in {"CAMERA", "LIGHT", "EMPTY"}:
        bpy.data.objects.remove(o, do_unlink=True)

def box(name, size, at, color):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = bpy.context.object
    o.name = name
    o.scale = size
    m = bpy.data.materials.new(name)
    m.diffuse_color = color
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = color
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    o.data.materials.append(m)
    return o

EDGE = -1.25
box("Roof", (8, 6, 0.3), (0, EDGE + 3, -0.15), (0.16, 0.16, 0.17, 1))
box("Parapet", (8, 0.25, 0.35), (0, EDGE + 0.125, 0.175), (0.22, 0.21, 0.2, 1))
box("Facade", (8, 3.0, HEIGHT), (0, EDGE + 1.5, -HEIGHT / 2 - 0.3), (0.30, 0.31, 0.30, 1))
for i in range(8):
    box("Window%d" % i, (1.0, 0.05, 1.4), (-2.5 + (i % 4) * 1.7, EDGE - 0.02, -3 - (i // 4) * 4),
        (0.9, 0.75, 0.4, 1) if i % 3 == 0 else (0.03, 0.04, 0.05, 1))
box("Street", (30, 40, 0.2), (0, EDGE - 20, -HEIGHT - 0.1), (0.07, 0.07, 0.08, 1))
box("RedCross", (0.9, 0.06, 0.25), (1.8, EDGE - 0.05, -1.2), (0.8, 0.05, 0.05, 1))
box("RedCross2", (0.25, 0.06, 0.9), (1.8, EDGE - 0.05, -1.2), (0.8, 0.05, 0.05, 1))

# Stand-in player: capsule, feet at hands + forward 0.20 - up 1.05 (same as the game code).
bpy.ops.mesh.primitive_cylinder_add(radius=0.28, depth=1.4, location=(0, 0, 0))
player = bpy.context.object
player.name = "Player"
pm = bpy.data.materials.new("Player")
pm.use_nodes = True
pm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.12, 0.2, 0.32, 1)
player.data.materials.append(pm)

def head_world(name, point):
    pb = rig.pose.bones[name]
    return rig.matrix_world @ pb.matrix @ rig.data.bones[name].matrix_local.inverted() @ Vector(point)

fps = scene.render.fps
total = int((4.2 + TAIL - START) * fps)
traj = []
release_feet = None
for i in range(total):
    t = START + i / fps
    scene.frame_set(1 + int(round(min(t, 4.2) * fps)))
    mouth = head_world("Head", (0, -0.088, 1.50))
    if t < RELEASE:
        hands = (rig.pose.bones["Hand.L"].head + rig.pose.bones["Hand.R"].head) / 2
        feet = rig.matrix_world @ hands + FWD * 0.20 - Vector((0, 0, 1.05))
        release_feet = feet
    else:
        dt = t - RELEASE
        feet = release_feet + LAUNCH * dt + Vector((0, 0, -0.5 * G * dt * dt))
        feet.z = max(feet.z, -HEIGHT)
    traj.append((t, feet.copy(), mouth.copy()))

player.animation_data_create()
cam_pov = bpy.data.objects.new("POV", bpy.data.cameras.new("POV"))
cam_side = bpy.data.objects.new("Side", bpy.data.cameras.new("Side"))
for c in (cam_pov, cam_side):
    scene.collection.objects.link(c)
cam_side.location = (3.4, -3.6, 2.6)
cam_side.data.lens = 30
for i, (t, feet, mouth) in enumerate(traj):
    f = 1 + i
    player.location = feet + Vector((0, 0, 0.7))
    player.keyframe_insert("location", frame=f)
    eye = feet + Vector((0, 0, 1.40))
    cam_pov.location = eye
    d = (mouth - eye).normalized()
    cam_pov.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    zoom = min(1, max(0, (t - 0.52) / 0.27)) if t < RELEASE else max(0.0, 1 - (t - RELEASE) / 0.45)
    fov = max(25.0, 75.0 - zoom * 9.0)
    cam_pov.data.lens_unit = "FOV"
    cam_pov.data.angle = math.radians(fov)
    cam_pov.keyframe_insert("location", frame=f)
    cam_pov.keyframe_insert("rotation_euler", frame=f)
    cam_pov.data.keyframe_insert("lens", frame=f)
    look = Vector((0, -0.7, 1.0)).lerp(Vector((0, -1.6, -1.5)), 0.0 if t < RELEASE else min(1, (t - RELEASE) / 1.5) * 0.6)
    cam_side.rotation_euler = (look - cam_side.location).normalized().to_track_quat("-Z", "Y").to_euler()
    cam_side.keyframe_insert("rotation_euler", frame=f)

# Remap the rig: the preview timeline starts at the roof cut and holds the last frame.
act = rig.animation_data.action
rig.animation_data.action = None
track = rig.animation_data.nla_tracks.new()
strip = track.strips.new("RoofThrow", 1, act)
strip.action_frame_start = 1 + START * fps
strip.action_frame_end = 1 + 4.2 * fps
strip.extrapolation = "HOLD"

# Night lighting.
def light(kind, at, energy, color, rot=None, size=None):
    l = bpy.data.objects.new(kind, bpy.data.lights.new(kind, kind))
    l.data.energy = energy
    l.data.color = color
    l.location = at
    if rot:
        l.rotation_euler = rot
    if size and kind == "AREA":
        l.data.size = size
    scene.collection.objects.link(l)
    return l
light("AREA", (1.5, -2.2, 3.2), 260, (1.0, 0.72, 0.5), (math.radians(40), 0, math.radians(30)), 1.2)
light("AREA", (-2.5, 1.5, 2.5), 160, (0.45, 0.55, 1.0), (math.radians(-50), 0, math.radians(-130)), 2.0)
light("SUN", (0, 0, 10), 0.15, (0.5, 0.6, 1.0))
w = scene.world or bpy.data.worlds.new("W")
scene.world = w
w.use_nodes = True
for n in w.node_tree.nodes:
    if n.type == "BACKGROUND":
        n.inputs[0].default_value = (0.01, 0.012, 0.02, 1)

scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
scene.render.resolution_x, scene.render.resolution_y = 854, 480
scene.render.resolution_percentage = 100
scene.frame_start, scene.frame_end = 1, total
scene.frame_step = 2   # 30 fps preview
try:
    scene.eevee.taa_render_samples = 12
    scene.eevee.use_raytracing = False
except Exception:
    pass
scene.render.image_settings.file_format = "JPEG"
scene.render.image_settings.quality = 88
try:
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Punchy"
except Exception:
    pass
scene.camera = cam_side
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "preview_scene.blend"), copy=True)
print("PREVIEW SCENE SAVED", total)
