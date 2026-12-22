# The Serbian Dancing Lady throws the player off the hospital roof: a cutscene.
# blender -b --factory-startup --python roof_throw_cutscene.py -- <repo> [stills|export|all] [<source repo>]
# Cutscene space: her feet on the roof at the origin, the throw goes along -Y. The game anchors the
# scene 0.9 m past city_level.roof_throw_origin() along roof_throw_direction() (+Z), so she stands
# at the parapet, and 0.27 m lower (the throw origin floats above the roof deck). Roof deck z = 0,
# roof edge y = -0.35, the HOSPITAL sign hangs on the facade just below it, street z = -29.83. Godot maps (x, y, z) -> (x, z, -y).
# Her body comes from the RoofThrow clip baked by RefMatch/scripts/throw/throw_anim.py, retimed;
# the jaw is re-keyed so she bares the teeth from lady_teeth.py at the player's face.
import bpy, math, sys, os
from mathutils import Vector, Matrix, Quaternion

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
REPO = ARGS[0] if ARGS else r"C:\Users\ognje\Documents\balkan-urban-legends"
MODE = ARGS[1] if len(ARGS) > 1 else "all"
SRC = ARGS[2] if len(ARGS) > 2 else REPO
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lady_teeth

HERE = os.path.join(SRC, "Models", "SerbianDancingLady", "BlenderSource", "RoofCutscene")
LADY_BLEND = os.path.join(SRC, "Models", "SerbianDancingLady", "BlenderSource", "RefMatch", "data", "stage6_mcp.blend")
CARETAKER_BLEND = os.path.join(SRC, "Models", "Player", "BlenderSource", "PlayableCharacter.blend")
OUT_STAGE = os.path.join(REPO, "Models", "SerbianDancingLady", "LadyRoofThrow_Cutscene.glb")
OUT_TEETH = os.path.join(REPO, "Models", "SerbianDancingLady", "LadyTeeth.glb")

FPS = 30
CLIP_FPS = 60
# Beats in cutscene seconds, mapped onto the RoofThrow clip's seconds.
RETIME = [(0.0, 0.35), (1.3, 1.10), (4.1, 2.00), (4.86, 2.76), (6.3, 4.20)]
RELEASE = 4.86
GRAVITY = 9.8
THROW_V = Vector((0.0, -6.2, 3.4))
STREET = -29.83
IMPACT = None           # worked out below
END_PAD = 0.65
SHOT_TIMES = {"Cam_Street": 0.0, "Cam_Face": 1.5, "Cam_Side": 4.1, "Cam_Edge": 5.3}

scene = bpy.context.scene
scene.render.fps = FPS
scene.render.resolution_x, scene.render.resolution_y = 1920, 1080


# ---------------------------------------------------------------- helpers
def smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def sample(keys, x):
    if x <= keys[0][0]:
        return keys[0][1]
    for (x0, v0), (x1, v1) in zip(keys, keys[1:]):
        if x <= x1:
            t = smooth((x - x0) / float(x1 - x0))
            if isinstance(v0, (tuple, list)):
                return tuple(a + (b - a) * t for a, b in zip(v0, v1))
            return v0 + (v1 - v0) * t
    return keys[-1][1]


def linear(keys, x):
    if x <= keys[0][0]:
        return keys[0][1]
    for (x0, v0), (x1, v1) in zip(keys, keys[1:]):
        if x <= x1:
            return v0 + (v1 - v0) * (x - x0) / (x1 - x0)
    return keys[-1][1]


def wobble(T, freq, amp, phase=0.0):
    return math.sin(T * freq * math.tau + phase) * amp


def rx(a):
    return Quaternion((1, 0, 0), a)


def ry(a):
    return Quaternion((0, 1, 0), a)


def rz(a):
    return Quaternion((0, 0, 1), a)


def empty(name, loc=(0, 0, 0), size=0.2):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = size
    e.location = loc
    scene.collection.objects.link(e)
    return e


def arm_quat(rig, bone, rot):
    b = rig.data.bones[bone].matrix_local.to_quaternion()
    return b.inverted() @ rot @ b


def iter_fcurves(action):
    if hasattr(action, "fcurves") and len(getattr(action, "fcurves", [])):
        yield from action.fcurves
        return
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            for bag in strip.channelbags:
                yield from bag.fcurves


def linear_all(obj):
    ad = obj.animation_data
    if ad and ad.action:
        for fc in iter_fcurves(ad.action):
            for kp in fc.keyframe_points:
                kp.interpolation = 'LINEAR'


def ballistic(p0, t):
    p = p0 + THROW_V * t + Vector((0, 0, -0.5 * GRAVITY * t * t))
    return p


def fall_time(p0):
    a, b, c = 0.5 * GRAVITY, -THROW_V.z, STREET + 0.25 - p0.z
    return (-b + math.sqrt(b * b - 4 * a * c)) / (2 * a)


# ---------------------------------------------------------------- characters
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

with bpy.data.libraries.load(LADY_BLEND, link=False) as (src, dst):
    dst.objects = list(src.objects)
lady = None
for o in dst.objects:
    if o and o.name == "DancingLadyRig":
        lady = o
keep_lady = []
for o in dst.objects:
    if not o:
        continue
    mods = [m for m in getattr(o, "modifiers", []) if m.type == 'ARMATURE' and m.object == lady]
    if o == lady or o.parent == lady or mods:
        scene.collection.objects.link(o)
        keep_lady.append(o)
    else:
        bpy.data.objects.remove(o)
throw = bpy.data.actions["RoofThrow"]
lady_root = empty("LadyRoot")
lady.parent = lady_root
lady.animation_data_create()
for track in list(lady.animation_data.nla_tracks):
    lady.animation_data.nla_tracks.remove(track)

with bpy.data.libraries.load(CARETAKER_BLEND, link=False) as (src, dst):
    care_names = [n for n in src.objects if not n.startswith(("Camera", "Key", "Fill", "Rim", "Eye light", "Studio"))]
    dst.objects = care_names
for o in dst.objects:
    if o:
        scene.collection.objects.link(o)
vic = bpy.data.objects["Caretaker_Rig"]
vic.animation_data_clear()
vic_root = empty("CaretakerRoot")
vic_loc = vic.location.copy()
vic.parent = vic_root
vic.location = vic_loc
for pb in vic.pose.bones:
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)
# Meshes stay out of the depsgraph while the poses are worked out (thousands of frame_set calls).
MESHES = [o for o in scene.objects if o.type not in ('ARMATURE', 'EMPTY', 'CAMERA')]
for o in MESHES:
    o.hide_viewport = True
LB = {b.name: b for b in lady.data.bones}
VR = {b.name: b for b in vic.data.bones}
VIC_REST_ROOT = VR["root"].head_local.copy() + vic_loc
EYE = Vector((0.0, -0.17, 1.55))            # just in front of the Caretaker's face, rest space
MOUTH = Vector((0.0, -0.088, 1.50))         # the Lady's lips, rest space
# She holds him up by the ribs, his chest at her hands and his feet off the roof: pelvis offset.
HOLD = Vector((0.0, -0.24, -0.48))


def clip_time(T):
    return linear(RETIME, min(T, RETIME[-1][0])) if T < RETIME[-1][0] else RETIME[-1][1]


# She bares her teeth at him: mostly closed through the hoist, a slow grin that splits open in
# the close-up, a clench for the wind-up and a roar on the throw.
JAW = [(0.0, 6), (0.6, 0), (1.3, 9), (1.9, 5), (2.25, 8), (3.05, 38), (3.75, 35), (4.1, 22),
       (4.45, 12), (4.86, 34), (5.4, 37), (6.3, 31), (9.0, 31)]


# ...and tips her head back so the open mouth faces him (radians, + Neck takes 40 %).
HEAD_UP = [(0.0, 0.0), (2.0, 0.0), (2.8, 0.42), (3.8, 0.38), (4.25, 0.0), (9.0, 0.0)]


def jaw_deg(T):
    d = sample(JAW, T)
    if 3.05 <= T <= 3.75:
        d += wobble(T, 9.0, 1.2)
    return d


# ---------------------------------------------------------------- lady: retime the clip
FRAMES = None
lady.animation_data.action = throw
for pb in lady.pose.bones:
    pb.rotation_mode = 'QUATERNION'
pre_end = int(round((RELEASE + 3.2) * FPS))
poses = []
for f in range(pre_end + 1):
    T = f / FPS
    x = 1.0 + clip_time(T) * CLIP_FPS
    scene.frame_set(int(x), subframe=x - int(x))
    poses.append({pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in lady.pose.bones})
lady.animation_data.action = None
for f, pose in enumerate(poses):
    T = f / FPS
    for pb in lady.pose.bones:
        loc, rot = pose[pb.name]
        if pb.name == "Jaw":
            rot = arm_quat(lady, "Jaw", rx(math.radians(jaw_deg(T))))
        elif pb.name in ("Head", "Neck"):
            share = 0.6 if pb.name == "Head" else 0.4
            rot = rot @ arm_quat(lady, pb.name, rx(-sample(HEAD_UP, T) * share))
        pb.location = loc
        pb.rotation_quaternion = rot
        pb.keyframe_insert("location", frame=f)
        pb.keyframe_insert("rotation_quaternion", frame=f)
linear_all(lady)
lady.animation_data.action.name = "RoofThrowCutscene_Lady"


def lady_point(bone, f, rest_point=None):
    scene.frame_set(f)
    pb = lady.pose.bones[bone]
    if rest_point is None:
        p = pb.head
    else:
        p = pb.matrix @ (LB[bone].matrix_local.inverted() @ rest_point)
    return lady.matrix_world @ p


hands = []
for f in range(pre_end + 1):
    scene.frame_set(f)
    hl = lady.matrix_world @ lady.pose.bones["Hand.L"].head
    hr = lady.matrix_world @ lady.pose.bones["Hand.R"].head
    hands.append((hl + hr) * 0.5)
rel_f = RELEASE * FPS
p_rel = hands[int(rel_f)] + HOLD
IMPACT = RELEASE + fall_time(p_rel)
END = int(math.ceil((IMPACT + END_PAD) * FPS))
scene.frame_start, scene.frame_end = 0, END
print("TIMING release %.2f impact %.2f end frame %d" % (RELEASE, IMPACT, END))


# ---------------------------------------------------------------- the player
def victim_state(T):
    """pelvis position and body rotation (world)."""
    if T < RELEASE:
        f = T * FPS
        i = min(int(f), len(hands) - 2)
        h = hands[i].lerp(hands[i + 1], f - i)
        p = h + HOLD + Vector((wobble(T, 1.7, 0.012), 0.0, wobble(T, 2.9, 0.01)))
        lean = 0.12 + wobble(T, 1.3, 0.05) + 0.25 * smooth((T - 4.1) / 0.5) * (1 - smooth((T - 4.6) / 0.26))
        return p, rz(math.pi + wobble(T, 0.9, 0.06)) @ rx(-lean)
    t = T - RELEASE
    if T >= IMPACT:
        t = IMPACT - RELEASE
    p = ballistic(p_rel, t)
    spin = 0.12 + 2.15 * t + 0.6 * t * t * 0.3
    return p, rz(math.pi + 0.35 * t) @ ry(0.25 * math.sin(t * 2.0)) @ rx(-spin)


def victim_limbs(T):
    held = T < RELEASE
    if held:
        fear = smooth((T - 1.3) / 1.0)
        out = {
            "upperleg02.L": rx(-0.30 + wobble(T, 2.3, 0.34)),
            "upperleg02.R": rx(-0.30 + wobble(T, 2.3, 0.34, math.pi)),
            "lowerleg01.L": rx(0.55 + wobble(T, 2.5, 0.35, 1.0)),
            "lowerleg01.R": rx(0.55 + wobble(T, 2.5, 0.35, 1.0 + math.pi)),
            "upperarm01.L": ry(0.25) @ rx(-0.95 + wobble(T, 2.1, 0.18)),
            "upperarm01.R": ry(-0.25) @ rx(-0.95 + wobble(T, 2.1, 0.18, 2.0)),
            "lowerarm01.L": rx(-0.85 + wobble(T, 2.7, 0.2)),
            "lowerarm01.R": rx(-0.85 + wobble(T, 2.7, 0.2, 1.5)),
            "spine03": rx(0.12 - 0.15 * fear),
            "neck01": rx(0.25),
            "head": rz(wobble(T, 1.6, 0.18 * (1 - fear) + 0.05)) @ rx(0.35 - 0.25 * fear),
            "jaw": rx(0.05 + 0.3 * fear),
        }
        return out
    t = T - RELEASE
    flail = 1.0 + 0.4 * smooth(t / 0.8)
    return {
        "upperleg02.L": rx(-0.6 + wobble(T, 2.8, 0.55 * flail)),
        "upperleg02.R": rx(-0.5 + wobble(T, 2.8, 0.55 * flail, math.pi)),
        "lowerleg01.L": rx(0.9 + wobble(T, 3.1, 0.4, 1.0)),
        "lowerleg01.R": rx(0.8 + wobble(T, 3.1, 0.4, 1.0 + math.pi)),
        "upperarm01.L": ry(-1.5 + wobble(T, 2.6, 0.35)) @ rx(-0.4 + wobble(T, 3.3, 0.3)),
        "upperarm01.R": ry(1.5 - wobble(T, 2.6, 0.35, 1.2)) @ rx(-0.4 + wobble(T, 3.3, 0.3, 2.0)),
        "lowerarm01.L": rx(-0.5 + wobble(T, 3.6, 0.3)),
        "lowerarm01.R": rx(-0.5 + wobble(T, 3.6, 0.3, 1.0)),
        "spine03": rx(-0.25),
        "neck01": rx(-0.2),
        "head": rx(-0.35 + wobble(T, 2.0, 0.15)),
        "jaw": rx(0.45),
    }


def key_victim():
    rootb = vic.pose.bones["root"]
    rest = VR["root"].matrix_local.to_3x3().to_4x4()
    prev = {}
    for f in range(END + 1):
        T = f / FPS
        p, rot = victim_state(T)
        rootb.matrix = Matrix.Translation(p - vic_loc) @ rot.to_matrix().to_4x4() @ rest
        q = rootb.rotation_quaternion.copy()
        if "root" in prev and q.dot(prev["root"]) < 0:
            q = -q
        rootb.rotation_quaternion = q
        prev["root"] = q
        rootb.keyframe_insert("location", frame=f)
        rootb.keyframe_insert("rotation_quaternion", frame=f)
        for name, rot_b in victim_limbs(T).items():
            pb = vic.pose.bones[name]
            qb = arm_quat(vic, name, rot_b)
            if name in prev and qb.dot(prev[name]) < 0:
                qb = -qb
            prev[name] = qb
            pb.rotation_quaternion = qb
            pb.keyframe_insert("rotation_quaternion", frame=f)
        bpy.context.view_layer.update()
    linear_all(vic)


key_victim()


def victim_point(f, rest_point):
    scene.frame_set(f)
    T = f / FPS
    p, rot = victim_state(T)
    return p + rot @ (rest_point - VIC_REST_ROOT)


# ---------------------------------------------------------------- cameras
def make_camera(name, lens):
    d = bpy.data.cameras.new(name)
    d.lens = lens
    d.sensor_width = 36.0
    d.sensor_fit = 'HORIZONTAL'
    d.clip_start = 0.04
    d.clip_end = 120.0
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.rotation_mode = 'QUATERNION'
    return o


def aim(cam, pos, look, f, roll=0.0):
    cam.location = pos
    q = (Vector(look) - Vector(pos)).to_track_quat('-Z', 'Y')
    if roll:
        q = q @ rz(roll)
    if cam.get("_prev") is not None:
        pq = Quaternion(cam["_prev"])
        if q.dot(pq) < 0:
            q = -q
    cam["_prev"] = list(q)
    cam.rotation_quaternion = q
    cam.keyframe_insert("location", frame=f)
    cam.keyframe_insert("rotation_quaternion", frame=f)


cams = {}
# A: a drone rising past the HOSPITAL sign on the facade as she hoists him up at the edge.
cams["Cam_Street"] = make_camera("Cam_Street", 50.0)
# B: his eyes, a hand's width from her face, while she grins and splits her mouth open.
cams["Cam_Face"] = make_camera("Cam_Face", 32.0)
# C: side-on along the roof for the wind-up and the shove off the edge.
cams["Cam_Side"] = make_camera("Cam_Side", 22.0)
# D: over her shoulder, down the facade, following him to the street.
cams["Cam_Edge"] = make_camera("Cam_Edge", 20.0)

mouth_cache = {}
for f in range(END + 1):
    T = f / FPS
    mouth = lady_point("Head", min(f, pre_end), MOUTH)
    head = lady_point("Head", min(f, pre_end))
    pelvis, _rot = victim_state(T)
    # A
    # a drone rising up the facade towards them
    push = smooth(T / 1.4)
    street = Vector((8.0 - 0.8 * push, -6.0 + 0.8 * push, -3.0 + 5.2 * push))
    aim(cams["Cam_Street"], street, Vector((0.0, -0.3, 1.15 + 0.15 * push)), f)
    # B: from his eyes, drifting in as the mouth opens.
    eye = victim_point(f, EYE) if T < RELEASE else mouth + Vector((0.0, -0.5, 0.3))
    toward = (mouth - eye)
    creep = 0.15 + 0.3 * smooth((T - 1.5) / 1.7)
    pos = eye + toward * creep + Vector((wobble(T, 0.7, 0.006), wobble(T, 1.1, 0.005), wobble(T, 0.9, 0.006)))
    aim(cams["Cam_Face"], pos, mouth + Vector((0.0, 0.0, 0.018)), f, roll=wobble(T, 0.35, 0.05))
    # C
    side = Vector((-3.1, -1.25, 1.15))
    look_c = Vector((0.0, -0.75, 1.45)).lerp(pelvis, 0.35 * smooth((T - RELEASE) / 0.5))
    aim(cams["Cam_Side"], side, look_c, f)
    # D
    over = Vector((-0.7, 1.4, 3.1))
    follow = smooth((T - 5.3) / 0.7)
    look_d = head.lerp(pelvis, 0.55 + 0.4 * follow)
    aim(cams["Cam_Edge"], over, look_d, f, roll=wobble(T, 0.5, 0.03))
for c in cams.values():
    if "_prev" in c:
        del c["_prev"]
    linear_all(c)

order = sorted(SHOT_TIMES.items(), key=lambda kv: kv[1])
for name, start in order:
    m = scene.timeline_markers.new(name, frame=int(round(start * FPS)))
    m.camera = cams[name]
scene.camera = cams["Cam_Street"]

# Teeth: one unparented pair in rest space for the game, one riding the bones for the stills.
teeth_export = lady_teeth.build_teeth(lady, parent_to_bones=False)
teeth_show = lady_teeth.build_teeth(lady, parent_to_bones=False)
for o, bone in zip(teeth_show, ("Head", "Jaw")):
    o.name = o.name + "_Preview"
    scene.frame_set(0)
    saved = lady.data.pose_position
    lady.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    mw = o.matrix_world.copy()
    o.parent = lady
    o.parent_type = 'BONE'
    o.parent_bone = bone
    bpy.context.view_layer.update()
    o.matrix_world = mw
    lady.data.pose_position = saved
bpy.context.view_layer.update()
for o in MESHES:
    o.hide_viewport = False

os.makedirs(os.path.join(HERE, "renders"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "LadyRoofThrow_Cutscene.blend"))
print("BUILD OK frames", END, "impact", round(IMPACT, 2))


# ---------------------------------------------------------------- outputs
def stills(times, tag):
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            pass
    scene.eevee.taa_render_samples = 12
    scene.render.resolution_x, scene.render.resolution_y = 640, 360
    scene.render.image_settings.file_format = 'JPEG'
    world = bpy.data.worlds.new("Night")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.06, 0.08, 1)
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    scene.collection.objects.link(sun)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 2.5, -15.2))
    bpy.context.active_object.scale = (12, 6, 29.8)
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, -20, STREET))
    for m in list(scene.timeline_markers):
        m.camera = None
    overview = make_camera("Cam_Overview", 30.0)
    overview.location = (-6.5, -4.0, 2.2)
    overview.rotation_quaternion = (Vector((0, -0.6, 1.2)) - overview.location).to_track_quat('-Z', 'Y')
    for T in times:
        f = int(round(T * FPS))
        scene.frame_set(f)
        shot = [n for n, s in order if s <= T][-1]
        for cname in (shot, "Cam_Overview"):
            scene.camera = bpy.data.objects[cname]
            scene.render.filepath = os.path.join(HERE, "renders", "%s_%03d_%s.jpg" % (tag, f, cname))
            bpy.ops.render.render(write_still=True)


def export_glb(path):
    """Skeletons, cameras and one combined animation. The game supplies the meshes."""
    keep = [lady_root, lady, vic_root, vic] + list(cams.values())
    for rig, bone in ((lady, "Pelvis"), (vic, "root")):
        me = bpy.data.meshes.new(rig.name + "_Skin")
        me.from_pydata([(0, 0, 0), (0.001, 0, 0), (0, 0.001, 0)], [], [(0, 1, 2)])
        o = bpy.data.objects.new(rig.name + "_Skin", me)
        scene.collection.objects.link(o)
        o.parent = rig
        o.vertex_groups.new(name=bone).add([0, 1, 2], 1.0, 'REPLACE')
        o.modifiers.new("Armature", 'ARMATURE').object = rig
        keep.append(o)
    for o in bpy.context.view_layer.objects:
        o.select_set(o in keep)
    scene.name = "RoofThrow"
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_cameras=True,
                              export_animations=True, export_animation_mode='SCENE', export_anim_scene_split_object=False,
                              export_force_sampling=True, export_optimize_animation_size=True, export_materials='NONE')
    print("INFO_EXPORT", path, os.path.getsize(path))


def export_teeth(path):
    for o in bpy.context.view_layer.objects:
        o.select_set(o in teeth_export)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=False,
                              export_materials='EXPORT')
    print("INFO_EXPORT", path, os.path.getsize(path))


if MODE in ("export", "all"):
    export_teeth(OUT_TEETH)
    export_glb(OUT_STAGE)
if MODE in ("stills", "all"):
    stills([0.5, 1.2, 2.0, 3.2, 4.3, 4.86, 5.1, 5.8, 6.8], "s")
print("DONE", MODE)
