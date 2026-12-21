# Baba Roga "into the pot" death cutscene.
# blender -b --factory-startup --python build_cutscene.py -- <repo> [render|stills|export|all]
# Cutscene space: the cauldron sits at the origin (floor z = 0). Godot maps (x, y, z) -> (x, z, -y).
import bpy, math, sys, os
from mathutils import Vector, Matrix, Quaternion, Euler

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
REPO = ARGS[0] if ARGS else r"C:\Users\ognje\Documents\balkan-urban-legends"
MODE = ARGS[1] if len(ARGS) > 1 else "all"
HERE = os.path.join(REPO, "Models", "BabaRoga", "BlenderSource", "PotCutscene")
BABA_BLEND = os.path.join(REPO, "Models", "BabaRoga", "BlenderSource", "RefMatch", "BabaRoga_Game_Light.blend")
CARETAKER_BLEND = os.path.join(REPO, "Models", "Player", "BlenderSource", "PlayableCharacter.blend")
CAULDRON_GLB = os.path.join(REPO, "Models", "BabaRoga", "Cauldron.glb")

FPS = 24
END = 228
CUT_B = 88      # hidden shelf camera
CUT_C = 170     # ceiling camera over the pot
BABA_SCALE = 1.45
RIM = 1.39
STEW = 1.24

scene = bpy.context.scene
scene.render.fps = FPS
scene.frame_start = 0
scene.frame_end = END


# ---------------------------------------------------------------- helpers
def smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def sample(keys, f):
    """keys: [(frame, value or tuple)], eased between keys."""
    if f <= keys[0][0]:
        return keys[0][1]
    for (f0, v0), (f1, v1) in zip(keys, keys[1:]):
        if f <= f1:
            t = smooth((f - f0) / float(f1 - f0))
            if isinstance(v0, (tuple, list)):
                return tuple(a + (b - a) * t for a, b in zip(v0, v1))
            return v0 + (v1 - v0) * t
    return keys[-1][1]


def wobble(f, freq, amp, phase=0.0):
    return math.sin((f / FPS) * freq * math.tau + phase) * amp


def append(path, names):
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n in names]
    out = []
    for o in dst.objects:
        if o:
            scene.collection.objects.link(o)
            out.append(o)
    return out


def empty(name, loc=(0, 0, 0), size=0.08):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = size
    e.location = loc
    scene.collection.objects.link(e)
    return e


def arm_quat(rig, bone, rot):
    """Rotation `rot` (armature space, about the bone head) expressed as the bone's local pose rotation."""
    b = rig.data.bones[bone].matrix_local.to_quaternion()
    return b.inverted() @ rot @ b


def rx(a):
    return Quaternion((1, 0, 0), a)


def ry(a):
    return Quaternion((0, 1, 0), a)


def rz(a):
    return Quaternion((0, 0, 1), a)


def key_bone_rot(rig, bone, f, rot):
    pb = rig.pose.bones[bone]
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = arm_quat(rig, bone, rot)
    pb.keyframe_insert("rotation_quaternion", frame=f)


def linear_all(obj):
    ad = obj.animation_data
    if not ad or not ad.action:
        return
    for fc in iter_fcurves(ad.action):
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'


def iter_fcurves(action):
    if hasattr(action, "fcurves") and len(getattr(action, "fcurves", [])):
        yield from action.fcurves
        return
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            for bag in strip.channelbags:
                yield from bag.fcurves


FRAMES = list(range(0, END + 1, 2))


# ---------------------------------------------------------------- characters
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

with bpy.data.libraries.load(BABA_BLEND, link=False) as (src, dst):
    baba_names = list(src.objects)
baba_objs = append(BABA_BLEND, baba_names)
baba = bpy.data.objects["BabaRogaRig"]
baba_root = empty("BabaRogaRoot", size=0.3)
baba_root.scale = (BABA_SCALE,) * 3
baba.parent = baba_root

with bpy.data.libraries.load(CARETAKER_BLEND, link=False) as (src, dst):
    care_names = [n for n in src.objects if not n.startswith(("Camera", "Key", "Fill", "Rim", "Eye light", "Studio"))]
care_objs = append(CARETAKER_BLEND, care_names)
vic = bpy.data.objects["Caretaker_Rig"]
vic.animation_data_clear()
vic_root = empty("CaretakerRoot", size=0.3)
vic_loc = vic.location.copy()
vic.parent = vic_root
vic.location = vic_loc
for rig in (baba, vic):
    rig.animation_data_clear()
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
bpy.context.view_layer.update()

# rest-space reference points
BR = {b.name: b for b in baba.data.bones}
VR = {b.name: b for b in vic.data.bones}
VIC_REST_ROOT = VR["root"].head_local.copy() + vic_loc


# ---------------------------------------------------------------- basement proxy (preview only)
env = bpy.data.collections.new("PreviewBasement")
scene.collection.children.link(env)


def mat(name, color, rough=0.9, emit=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*emit, 1)
        bsdf.inputs["Emission Strength"].default_value = strength
    return m


def box(name, center, size, material):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.data.materials.append(material)
    for c in o.users_collection:
        c.objects.unlink(o)
    env.objects.link(o)
    return o


stone = mat("BasementStone", (0.16, 0.13, 0.10))
wood = mat("ShelfWood", (0.11, 0.07, 0.04))
# walls (Godot basement converted to cutscene space)
box("Floor", (2.0, 2.35, -0.15), (9.8, 7.25, 0.3), stone)
box("Ceiling", (2.0, 2.35, 3.03), (9.8, 7.25, 0.3), stone)
box("WallLeft", (-2.9, 2.35, 1.44), (0.2, 7.25, 2.9), stone)
box("WallRight", (6.9, 2.35, 1.44), (0.2, 7.25, 2.9), stone)
box("WallFront", (2.0, -1.37, 1.44), (9.8, 0.2, 2.9), stone)
box("WallBack", (2.0, 6.08, 1.44), (9.8, 0.2, 2.9), stone)
box("Shelf", (-2.6, 0.36, 0.9), (0.4, 1.6, 1.8), wood)
for i in range(6):  # jars on the shelf
    bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=0.18, location=(-2.42, -0.2 + i * 0.22, 1.25 + (i % 2) * 0.45))
    j = bpy.context.active_object
    j.data.materials.append(mat("Jar%d" % i, (0.25, 0.3, 0.18), 0.2))
    for c in j.users_collection:
        c.objects.unlink(j)
    env.objects.link(j)
# stairs
for s in range(13):
    box("Step%02d" % s, (-0.35 + s * 0.36, 5.15, 0.1125 + s * 0.225), (0.36, 1.6, 0.225), wood)

bpy.ops.import_scene.gltf(filepath=CAULDRON_GLB)
for o in bpy.context.selected_objects:
    for c in o.users_collection:
        c.objects.unlink(o)
    env.objects.link(o)
bpy.ops.mesh.primitive_circle_add(vertices=48, radius=0.80, fill_type='NGON', location=(0, 0, STEW))
broth = bpy.context.active_object
broth.name = "Broth"
broth.data.materials.append(mat("BrothMat", (0.20, 0.12, 0.04), 0.25, (0.35, 0.16, 0.03), 0.6))
for c in broth.users_collection:
    c.objects.unlink(broth)
env.objects.link(broth)


def light(name, loc, energy, color, radius=0.1):
    d = bpy.data.lights.new(name, 'POINT')
    d.energy = energy
    d.color = color
    d.shadow_soft_size = radius
    o = bpy.data.objects.new(name, d)
    o.location = loc
    env.objects.link(o)
    return o


light("HearthFire", (0.0, 0.0, 0.35), 900, (1.0, 0.45, 0.15), 0.4)
light("RimBounce", (0.0, 0.0, 1.7), 120, (1.0, 0.55, 0.25), 0.3)
light("CameraGlow", (-2.2, 1.6, 2.4), 45, (0.75, 0.85, 1.0), 0.5)
light("Bulb", (2.5, 2.8, 2.6), 260, (0.85, 0.80, 0.70), 0.15)
light("StairSpill", (2.5, 5.2, 2.6), 60, (0.6, 0.7, 0.9), 0.3)
world = bpy.data.worlds.new("Dark")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.004, 0.004, 0.005, 1)
scene.world = world


# ---------------------------------------------------------------- choreography
# Baba Roga root: (x, y, heading). Heading 0 = facing -Y (towards the cauldron).
ROOT = [(0, (0.75, 3.20, -0.40)), (44, (0.08, 1.95, -0.05)), (58, (0.05, 1.92, 0.0)),
        (76, (0.03, 1.62, 0.0)), (84, (0.03, 1.64, 0.0)), (92, (0.02, 1.42, 0.0)), (108, (0.03, 1.58, 0.0)),
        (124, (0.03, 1.58, 0.0)), (138, (0.04, 1.42, 0.0)), (END, (0.04, 1.42, 0.0))]


def root_state(f):
    x, y, h = sample(ROOT, f)
    z = -0.03 * abs(math.sin(math.pi * f / 10.0)) if f < 46 else 0.0
    if 86 <= f <= 100:
        z -= 0.06 * math.sin(math.pi * (f - 86) / 14.0)
    return x, y, z, h


def root_matrix(f):
    x, y, z, h = root_state(f)
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(h, 4, 'Z') @ Matrix.Diagonal((BABA_SCALE,) * 3 + (1,))


def baba_point(bone, f, at="head"):
    b = BR[bone]
    return root_matrix(f) @ (b.head_local if at == "head" else b.tail_local)


STEPS = {"L": [(8, 18), (24, 34), (40, 50), (66, 75), (102, 110), (131, 139)],
         "R": [(0, 10), (16, 26), (32, 42), (59, 68), (85, 92), (110, 118), (125, 132)]}


def foot_world(side, f):
    pos = baba_point("Foot_" + side, 0)
    for lift, plant in STEPS[side]:
        target = baba_point("Foot_" + side, min(END, plant + 3))
        if f >= plant:
            pos = target
            continue
        if f > lift:
            t = smooth((f - lift) / float(plant - lift))
            p = pos.lerp(target, t)
            p.z += 0.11 * math.sin(math.pi * t)
            return p
        break
    return pos


def foot_rot(side, f):
    h = root_state(f)[3]
    return (Matrix.Rotation(h, 3, 'Z') @ BR["Foot_" + side].matrix_local.to_3x3()).to_quaternion()


SPINE = [(0, 0.0), (44, 0.0), (60, 0.05), (76, -0.18), (84, -0.20), (92, 0.18), (106, 0.0),
         (126, 0.05), (140, 0.12), (147, 0.05), (153, 0.28), (165, 0.22), (180, 0.35), (END, 0.38)]
CHEST = [(0, 0.05), (44, 0.05), (58, 0.12), (76, -0.25), (84, -0.28), (92, 0.22), (106, 0.02),
         (126, 0.05), (140, 0.12), (147, 0.0), (153, 0.30), (165, 0.25), (180, 0.35), (END, 0.38)]
NECK = [(0, 0.0), (84, 0.0), (92, 0.1), (110, 0.0), (172, 0.0), (178, 0.1), (194, -0.6), (END, -0.65)]
HEAD = [(0, 0.0), (84, -0.1), (92, 0.15), (110, 0.05), (140, 0.15), (172, 0.2), (178, 0.2), (194, -0.85),
        (END, -0.95)]
HEAD_TILT = [(0, 0.0), (196, 0.0), (210, 0.28), (END, 0.3)]
JAW = [(0, 0.12), (84, 0.12), (91, 0.45), (100, 0.1), (196, 0.08), (214, 0.55), (END, 0.62)]

GRIP_L = [(0, 1.0), (92, 1.0), (98, 0.0), (END, 0.0)]
HAND_L = [(92, (0.10, 0.70, 1.75)), (98, (0.15, 0.62, 1.80)), (112, (0.45, 1.10, 1.35)),
          (138, (0.45, 0.98, 1.42)), (END, (0.45, 0.88, 1.45))]
IK_R = [(0, 1.0), (END, 1.0)]
HAND_R = [(126, None), (138, (-0.38, 0.85, 1.95)), (147, (-0.28, 0.72, 2.18)),
          (153, (-0.18, 0.52, 1.86)), (158, (-0.16, 0.48, 1.74)), (165, (-0.18, 0.50, 1.80)),
          (180, (-0.58, 1.02, 1.42)), (END, (-0.58, 1.02, 1.42))]
STAFF_TILT = [(0, 0.0), (126, 0.0), (138, -0.35), (147, -0.45), (158, -0.38), (166, -0.38), (180, 0.0), (END, 0.0)]

# victim pelvis (world), lean back (radians) and heading
VPOS = [(44, None), (58, (0.05, 1.30, 0.62)), (67, (0.04, 1.20, 1.12)), (76, (0.03, 0.88, 1.52)),
        (84, (0.03, 0.88, 1.54)), (90, (0.02, 0.62, 1.70)), (96, (0.0, 0.22, 1.45)), (104, (0.0, 0.05, 1.15)),
        (114, (0.0, 0.0, 0.85)), (126, (0.0, 0.0, 0.15))]
VLEAN = [(0, 0.12), (44, 0.15), (58, 0.15), (67, 0.2), (76, 0.75), (84, 0.7), (90, 1.6), (96, 2.4),
         (104, 2.95), (114, 3.1), (126, 3.14)]
REACH = [(126, (-0.05, 0.40, 1.05)), (134, (-0.08, 0.42, 1.72)), (142, (-0.12, 0.45, 1.92)),
         (152, (-0.10, 0.42, 1.88)), (160, (0.0, 0.30, 1.05)), (END, (0.0, 0.35, 0.80))]
# he surfaces gasping, then the staff drives him back under
SURFACE = [(127, 0.10), (135, 0.84), (142, 0.92), (152, 0.90), (160, 0.10), (END, 0.0)]


def victim_state(f):
    """-> pelvis world position, rotation quaternion (world), phase"""
    bx, by, bz, h = root_state(min(f, 44))
    front = Vector((math.sin(h), -math.cos(h), 0.0))
    drag = Vector((bx, by, 0.56)) + front * 0.64
    if f < 127:
        if f <= 44:
            p = drag
        else:
            keys = [(44, tuple(drag))] + VPOS[1:]
            p = Vector(sample(keys, f))
        heading = h + math.pi
        lean = sample(VLEAN, f) + (wobble(f, 2.6, 0.05) if f < 90 else 0.0)
        p = p + Vector((wobble(f, 1.7, 0.015), 0.0, wobble(f, 3.1, 0.012) if f < 88 else 0.0))
        return p, rz(heading) @ rx(-lean), "body"
    if f < 162:
        return Vector((0.10, 0.12, sample(SURFACE, f) + wobble(f, 1.8, 0.015))), rz(-math.pi * 0.62) @ rx(wobble(f, 1.4, 0.08)), "reach"
    return Vector((0.0, 0.0, -1.5)), rz(0.0), "gone"


def victim_limbs(f):
    out = _victim_limbs(f)
    if f >= 127:  # head back, mouth open for air
        out["neck01"] = rx(-0.2)
        out["head"] = rz(wobble(f, 1.7, 0.18)) @ rx(-0.35)
    out["jaw"] = rx(0.12 if f < 60 else 0.38 + wobble(f, 1.5, 0.06))
    return out


def _victim_limbs(f):
    if f < 60:
        thigh, kick, shin, sw = 0.12, 0.22, 1.05, 1.6
        spine, head = -0.12, 0.15 + wobble(f, 1.3, 0.12)
    elif f < 88:
        thigh, kick, shin, sw = -0.45, 0.28, 0.65, 3.0
        spine, head = -0.05, -0.30
    else:
        thigh, kick, shin, sw = 0.0, 0.32, 0.3, 2.1
        spine, head = 0.10, -0.50
    # the knees go either side of her while he is pinned on the rim
    spread = sample([(0, 0.05), (58, 0.05), (70, 0.75), (86, 0.75), (95, 0.1), (END, 0.1)], f)
    out = {
        "upperleg02.L": ry(-spread) @ rx(thigh + wobble(f, sw, kick)),
        "upperleg02.R": ry(spread) @ rx(thigh + wobble(f, sw, kick, math.pi)),
        "lowerleg01.L": rx(shin + wobble(f, sw * 1.1, kick * 0.7, 1.0)),
        "lowerleg01.R": rx(shin + wobble(f, sw * 1.1, kick * 0.7, 1.0 + math.pi)),
        "spine03": rx(spine),
        "spine01": rx(spine * 0.8),
        "neck01": rx(head * 0.4),
        "head": rz(wobble(f, 2.0, 0.25 if f < 100 else 0.1)) @ rx(head * 0.6),
    }
    return out


def ensure_continuity(q, prev):
    if prev is not None and q.dot(prev) < 0.0:
        q = -q
    return q


def key_victim_fk():
    rootb = vic.pose.bones["root"]
    rest = VR["root"].matrix_local.to_3x3().to_4x4()
    prevs = {}
    for f in FRAMES + [127, 161, 162]:
        p, rot, phase = victim_state(f)
        arm_p = p - vic_loc
        rootb.matrix = Matrix.Translation(arm_p) @ rot.to_matrix().to_4x4() @ rest
        rootb.rotation_quaternion = ensure_continuity(rootb.rotation_quaternion.copy(), prevs.get("root"))
        prevs["root"] = rootb.rotation_quaternion.copy()
        rootb.keyframe_insert("location", frame=f)
        rootb.keyframe_insert("rotation_quaternion", frame=f)
        for name, q in victim_limbs(f).items():
            key_bone_rot(vic, name, f, q)
    linear_all(vic)
    # snap (no blending) through the hidden teleports
    for fc in iter_fcurves(vic.animation_data.action):
        for kp in fc.keyframe_points:
            if kp.co[0] in (126, 127, 160, 161, 162):
                kp.interpolation = 'CONSTANT'


def child_of(obj, target, bone, point_arm):
    """Empty pinned to `bone` at an armature-space rest point."""
    m = target.data.bones[bone].matrix_local
    obj.location = m.inverted() @ point_arm
    c = obj.constraints.new('CHILD_OF')
    c.target = target
    c.subtarget = bone
    c.inverse_matrix = Matrix.Identity(4)
    return c


def key_track(obj, keys, frames, attr="location"):
    for f in frames:
        setattr(obj, attr, sample(keys, f))
        obj.keyframe_insert(attr, frame=f)


def key_influence(con, keys, frames):
    for f in frames:
        con.influence = sample(keys, f)
        con.keyframe_insert("influence", frame=f)


def ik(rig, bone, target, chain, influence_keys=None):
    c = rig.pose.bones[bone].constraints.new('IK')
    c.target = target
    c.chain_count = chain
    c.use_tail = True
    if influence_keys:
        key_influence(c, influence_keys, FRAMES)
    return c


def setup_baba():
    # root motion
    for f in FRAMES:
        x, y, z, h = root_state(f)
        baba_root.location = (x, y, z)
        baba_root.rotation_euler = (0, 0, h)
        baba_root.keyframe_insert("location", frame=f)
        baba_root.keyframe_insert("rotation_euler", frame=f)
    linear_all(baba_root)
    # spine / head / jaw
    for f in FRAMES:
        key_bone_rot(baba, "Spine", f, rx(sample(SPINE, f)))
        key_bone_rot(baba, "Chest", f, rx(sample(CHEST, f)) @ rz(wobble(f, 0.8, 0.03)))
        key_bone_rot(baba, "Neck", f, rx(sample(NECK, f)))
        key_bone_rot(baba, "Head", f, ry(sample(HEAD_TILT, f)) @ rx(sample(HEAD, f)) @ rz(wobble(f, 0.6, 0.05)))
        jaw = baba.pose.bones["Jaw"]
        jaw.rotation_quaternion = rx(sample(JAW, f) + (wobble(f, 7.0, 0.04) if f > 210 else 0.0))
        jaw.keyframe_insert("rotation_quaternion", frame=f)
    # feet
    for side in ("L", "R"):
        t = empty("FootT_" + side)
        t.rotation_mode = 'QUATERNION'
        for f in FRAMES + [s for st in STEPS[side] for s in st]:
            t.location = foot_world(side, f)
            t.rotation_quaternion = foot_rot(side, f)
            t.keyframe_insert("location", frame=f)
            t.keyframe_insert("rotation_quaternion", frame=f)
        ik(baba, "Shin_" + side, t, 2)
        cr = baba.pose.bones["Foot_" + side].constraints.new('COPY_ROTATION')
        cr.target = t
    # left hand: collar grip, then free
    grip = empty("Grip_Collar")
    child_of(grip, vic, "spine01", Vector((0.0, -0.11, 1.33)))
    hl = empty("IK_HandL")
    hand_keys = [(0, tuple(HAND_L[0][1]))] + HAND_L
    key_track(hl, hand_keys, FRAMES)
    cl = hl.constraints.new('COPY_LOCATION')
    cl.target = grip
    key_influence(cl, GRIP_L, FRAMES)
    ik(baba, "Forearm_L", hl, 2)
    # right hand: staff jab, then the rim
    hr = empty("IK_HandR")
    def staff_carry(f):
        swing = wobble(f, 1.2, 0.10) if f < 46 else 0.0
        local = Vector((-0.52, -0.42 + swing, 1.22 + 0.05 * max(0.0, swing * 10.0))) / BABA_SCALE
        return root_matrix(f) @ local
    for f in FRAMES:
        hr.location = staff_carry(f) if f <= 126 else sample([(126, tuple(staff_carry(126)))] + HAND_R[1:], f)
        hr.keyframe_insert("location", frame=f)
    ik(baba, "Forearm_R", hr, 2, IK_R)
    orient = empty("HandR_Orient")
    orient.rotation_mode = 'QUATERNION'
    for f in FRAMES:
        h = root_state(f)[3]
        q = (Matrix.Rotation(h, 3, 'Z') @ Matrix.Rotation(sample(STAFF_TILT, f), 3, 'X') @ BR["Hand_R"].matrix_local.to_3x3()).to_quaternion()
        orient.rotation_quaternion = q
        orient.keyframe_insert("rotation_quaternion", frame=f)
    cr = baba.pose.bones["Hand_R"].constraints.new('COPY_ROTATION')
    cr.target = orient
    key_influence(cr, IK_R, FRAMES)
    linear_all(baba)


def setup_victim_arms():
    clutch = {}
    for side, dx, t in (("L", 0.035, 0.45), ("R", -0.035, 0.75)):
        e = empty("Clutch_" + side)
        pt = BR["Forearm_L"].head_local.lerp(BR["Forearm_L"].tail_local, t) + Vector((dx, 0.0, -0.02))
        child_of(e, baba, "Forearm_L", pt)
        clutch[side] = e
    for side, sx in (("L", 1.0), ("R", -1.0)):
        t = empty("VIK_" + side)
        for f in FRAMES:
            p, rot, phase = victim_state(f)
            if side == "R" and f >= 127:
                loc = Vector(sample(REACH, f)) + Vector((wobble(f, 3.0, 0.02), wobble(f, 2.3, 0.02), 0.0))
            else:
                off = Vector((0.33 * sx + wobble(f, 2.4, 0.12, sx), wobble(f, 1.9, 0.1), 0.72 + wobble(f, 2.8, 0.1)))
                loc = p + rot @ off
            t.location = loc
            t.keyframe_insert("location", frame=f)
        cl = t.constraints.new('COPY_LOCATION')
        cl.target = clutch[side]
        key_influence(cl, [(0, 1.0), (86, 1.0), (90, 0.0), (END, 0.0)], FRAMES)
        ik(vic, "lowerarm02." + side, t, 4)


def bake(rig):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.pose.select_all(action='SELECT')
    bpy.ops.nla.bake(frame_start=0, frame_end=END, step=1, only_selected=True, visual_keying=True,
                     clear_constraints=True, use_current_action=True, bake_types={'POSE'})
    bpy.ops.object.mode_set(mode='OBJECT')


# ---------------------------------------------------------------- hidden cameras
SHOTS = [
    ("Cam_Corner", 0, (-2.60, 1.15, 2.60), (0.25, 1.25, 1.00), 17.0),
    ("Cam_Shelf", CUT_B, (-2.22, 0.62, 1.52), (0.12, 0.30, 1.30), 22.0),
    ("Cam_Ceiling", CUT_C, (0.0, -0.10, 2.66), (0.0, 0.62, 1.70), 20.0),
]


def make_camera(name, pos, look, lens):
    d = bpy.data.cameras.new(name)
    d.lens = lens
    d.sensor_width = 36.0
    d.sensor_fit = 'HORIZONTAL'
    d.clip_start = 0.05
    d.clip_end = 40.0
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.location = pos
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = (Vector(look) - Vector(pos)).to_track_quat('-Z', 'Y')
    return o


cams = []
for name, frame, pos, look, lens in SHOTS:
    cam = make_camera(name, pos, look, lens)
    cams.append(cam)
    marker = scene.timeline_markers.new(name, frame=frame)
    marker.camera = cam
scene.camera = cams[0]
overview = make_camera("Cam_Overview", (3.9, 0.9, 1.6), (0.0, 0.9, 1.15), 30.0)


# ---------------------------------------------------------------- build
key_victim_fk()
setup_baba()
bpy.context.view_layer.update()
bake(baba)
setup_victim_arms()
bake(vic)
for o in [o for o in bpy.data.objects if o.type == 'EMPTY' and o.name.startswith(("FootT_", "IK_", "Grip_", "Clutch_", "VIK_", "HandR_"))]:
    bpy.data.objects.remove(o)
scene.frame_set(0)
os.makedirs(os.path.join(HERE, "renders"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "BabaRoga_PotCutscene.blend"))
print("BUILD OK")


def setup_render(w, h):
    r = scene.render
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            r.engine = engine
            break
        except TypeError:
            pass
    r.resolution_x, r.resolution_y = w, h
    r.resolution_percentage = 100
    try:
        scene.eevee.taa_render_samples = 24
    except AttributeError:
        pass
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast' if 'AgX - Medium High Contrast' in [i.identifier for i in scene.view_settings.bl_rna.properties['look'].enum_items] else 'None'


def stills(frames, cam_names, tag):
    setup_render(640, 360)
    binds = [(m, m.camera) for m in scene.timeline_markers]
    for m, _ in binds:
        m.camera = None
    scene.render.image_settings.file_format = 'PNG'
    for cname in cam_names:
        scene.camera = bpy.data.objects[cname]
        world.node_tree.nodes["Background"].inputs[0].default_value = (0.3, 0.3, 0.33, 1) if cname == "Cam_Overview" else (0.004, 0.004, 0.005, 1)
        bpy.data.objects["WallRight"].hide_render = cname == "Cam_Overview"
        for f in frames:
            scene.frame_set(f)
            scene.render.filepath = os.path.join(HERE, "renders", "%s_%s_%03d.png" % (tag, cname, f))
            bpy.ops.render.render(write_still=True)
    for m, c in binds:
        m.camera = c


def render_clip(path):
    setup_render(1280, 720)
    s = scene.render.image_settings
    try:
        s.media_type = 'VIDEO'
    except (AttributeError, TypeError):
        pass
    s.file_format = 'FFMPEG'
    scene.render.ffmpeg.format = 'MPEG4'
    scene.render.ffmpeg.codec = 'H264'
    scene.render.ffmpeg.constant_rate_factor = 'HIGH'
    scene.render.filepath = path
    scene.camera = cams[0]
    bpy.ops.render.render(animation=True)


if MODE in ("stills", "all"):
    stills([0, 20, 44, 62, 70, 80, 86], ["Cam_Corner", "Cam_Overview"], "s")
    stills([90, 96, 106, 134, 144, 153], ["Cam_Shelf", "Cam_Overview"], "s")
    stills([174, 186, 196, 222], ["Cam_Ceiling", "Cam_Overview"], "s")
if MODE in ("render", "all"):
    render_clip(os.path.join(HERE, "renders", "BabaRoga_PotCutscene_preview.mp4"))
print("DONE", MODE)


def export_glb(path):
    """Skeletons, cameras and one combined animation. The game supplies the meshes."""
    keep = [baba_root, baba, vic_root, vic] + cams
    for rig, bone in ((baba, "Pelvis"), (vic, "root")):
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
    scene.name = "PotDeath"
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_cameras=True,
                              export_animations=True, export_animation_mode='SCENE', export_anim_scene_split_object=False, export_force_sampling=True,
                              export_optimize_animation_size=True, export_materials='NONE')
    print("INFO_EXPORT", os.path.getsize(path))


if MODE in ("export", "all"):
    export_glb(os.path.join(HERE, "BabaRoga_PotDeath.glb"))
    print("DONE export")
