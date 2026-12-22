# The cutscene between Baba Roga's chapter and Drekavac: she stirs her pot, seen from above and then
# from the photo crate, turns to the crate, and the camera closes in on her eyes.
#
# blender -b --factory-startup --python tools/blender/last_look_cutscene.py -- <BabaRoga_Game_Light.blend> <out.glb>
#
# The cauldron stands at the origin with the floor at z = 0. Godot's (x, y, z) is Blender's (x, -z, y).
# Only bones, cameras and two helper nodes are exported. The game supplies the meshes:
#   LadleTip  where the ladle meets the stew
#   Lens      its x is the vertical field of view of the crate camera, in tens of degrees
import bpy, math, sys
from mathutils import Matrix, Quaternion, Vector

SOURCE, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
FPS = 24
CUT = 126           # from the ceiling to the crate
STILL = 200         # the ladle stops
TURN = (200, 238)   # her head comes round
PUSH = (226, 318)   # the camera closes in
END = 354
SCALE = 1.45
STEW = 1.215
LADLE = 0.88
PALM = 0.067
STAND = Vector((0.0, 1.34, 0.0))        # CauldronSpot
CRATE_EYE = Vector((5.60, 2.43, 1.43))  # between the rim and the lid of the photo crate
CLOSE_UP = 0.62

scene = bpy.context.scene
scene.render.fps = FPS
scene.frame_start, scene.frame_end = 0, END
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)


def ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def sample(keys, f):
    for (f0, v0), (f1, v1) in zip(keys, keys[1:]):
        if f <= f1:
            return v0 + (v1 - v0) * ease((f - f0) / (f1 - f0))
    return keys[-1][1]


def turn(axis, angle):
    return Quaternion(axis, angle)


X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))

with bpy.data.libraries.load(SOURCE, link=False) as (src, dst):
    dst.objects = ["BabaRogaRig"]
rig = dst.objects[0]
scene.collection.objects.link(rig)
rig.animation_data_clear()
root = bpy.data.objects.new("BabaRogaRoot", None)
scene.collection.objects.link(root)
root.location, root.scale = STAND, (SCALE,) * 3
rig.parent = root
for bone in rig.pose.bones:
    bone.rotation_mode = 'QUATERNION'
    bone.matrix_basis = Matrix.Identity(4)
ladle = bpy.data.objects.new("LadleTip", None)
lens = bpy.data.objects.new("Lens", None)
for helper in (ladle, lens):
    scene.collection.objects.link(helper)
bpy.context.view_layer.update()

rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
last = {}


def to_rig(point):
    return (point - STAND) / SCALE


def update():
    bpy.context.view_layer.update()


def key(name, f):
    bone = rig.pose.bones[name]
    q = bone.rotation_quaternion.copy()
    if name in last and q.dot(last[name]) < 0.0:
        q.negate()
        bone.rotation_quaternion = q
    last[name] = q
    bone.keyframe_insert("rotation_quaternion", frame=f)


def bend(name, rotation):
    """Turns a bone about its head, with `rotation` given in the rig's own axes."""
    local = rest[name].to_quaternion()
    rig.pose.bones[name].rotation_quaternion = local.inverted() @ rotation @ local


def place(name, basis):
    """Gives a bone this orientation in the rig, wherever its parents have ended up."""
    bone = rig.pose.bones[name]
    bone.matrix = Matrix.Translation(bone.head) @ basis.to_matrix().to_4x4()
    bone.location, bone.scale = (0, 0, 0), (1, 1, 1)
    update()


def aim(name, direction):
    q = rest[name].to_quaternion()
    place(name, (q @ Y).rotation_difference(direction) @ q)


def reach(side, wrist):
    upper, fore = "UpperArm_" + side, "Forearm_" + side
    a = (rest[fore].translation - rest[upper].translation).length
    b = (rest["Hand_" + side].translation - rest[fore].translation).length
    shoulder = rig.pose.bones[upper].head.copy()
    line = wrist - shoulder
    distance = min(max(line.length, 0.08), a + b - 0.002)
    line.normalize()
    out = Vector((-1.0 if side == "R" else 1.0, 0.0, -0.65))
    out = (out - line * out.dot(line)).normalized()
    along = (distance ** 2 + a * a - b * b) / (2.0 * distance)
    elbow = shoulder + line * along + out * math.sqrt(max(a * a - along * along, 0.0))
    aim(upper, (elbow - shoulder).normalized())
    aim(fore, (shoulder + line * distance - rig.pose.bones[fore].head).normalized())


def stir_angle(f):
    """The same speed as her stirring in the level, running down to a stop."""
    rate = math.tau * 0.65 / FPS
    slow = 20.0
    begin = STILL - slow
    if f <= begin:
        return rate * f
    t = min(1.0, (f - begin) / slow)
    return rate * (begin + slow * (t - 0.5 * t * t))


def head_aim(look, tilt, dip):
    """Head orientation in the rig that faces along `look`, tipped over and looking up from the brow."""
    side = (-look).cross(Z).normalized()
    up = side.cross(-look).normalized()
    facing = Matrix((side, -look, up)).transposed().to_quaternion()
    return facing @ turn(Y, tilt) @ turn(X, dip) @ rest["Head"].to_quaternion()


def eyes():
    return root.matrix_world @ ((rig.pose.bones["Eye_L"].head + rig.pose.bones["Eye_R"].head) * 0.5)


NOTICE = [(0, 0.0), (TURN[0], 0.0), (TURN[1], 1.0), (END, 1.0)]
TILT = [(0, 0.0), (TURN[1], 0.0), (300, 0.22), (END, 0.24)]
JAW = [(0, 0.05), (188, 0.05), (206, 0.0), (270, 0.0), (318, 0.34), (END, 0.40)]


def pose(f):
    t = f / FPS
    breath = math.sin(t * math.tau * 0.33)
    notice = sample(NOTICE, f)
    sway = math.sin(stir_angle(f)) * 0.035
    # The shoulders follow a little later than the head, which leads the turn.
    late = sample(NOTICE, f - 7)
    bend("Spine", turn(Z, 0.20 * late + sway * 0.5) @ turn(X, 0.08))
    bend("Chest", turn(Z, 0.34 * late + sway) @ turn(X, 0.12 - 0.05 * late + 0.012 * breath))
    bend("Neck", turn(Z, 0.42 * notice) @ turn(X, 0.10 - 0.08 * notice))
    bend("Head", turn(X, 0.30 + 0.02 * breath) @ turn(Z, sway))
    update()
    head = rig.pose.bones["Head"]
    down = head.rotation_quaternion.copy()
    look = (to_rig(CRATE_EYE) - head.head).normalized()
    place("Head", head_aim(look, sample(TILT, f), 0.12))
    head.rotation_quaternion = down.slerp(head.rotation_quaternion, notice)
    bend("Jaw", turn(X, sample(JAW, f)))
    update()

    angle = stir_angle(f)
    tip = Vector((math.cos(angle) * 0.18, -math.sin(angle) * 0.18, STEW))
    grip = Vector((-0.39 + math.cos(angle) * 0.07, 0.59 + math.sin(angle) * 0.09, STEW + 0.55))
    shaft = (grip - tip).normalized()
    grip = tip + shaft * LADLE
    ahead = (-Y - shaft * -Y.dot(shaft)).normalized()
    hand = Matrix((shaft, ahead, shaft.cross(ahead))).transposed().to_quaternion()
    reach("R", to_rig(grip) - ahead * PALM)
    place("Hand_R", hand)
    ladle.location = tip
    # Her other hand rests on the rim of the pot.
    reach("L", to_rig(Vector((0.47, 0.98, 1.53 + 0.004 * breath))))
    aim("Hand_L", Vector((-0.12, -0.86, -0.50)).normalized())


KEYED = ["Spine", "Chest", "Neck", "Head", "Jaw", "UpperArm_R", "Forearm_R", "Hand_R", "UpperArm_L", "Forearm_L", "Hand_L"]
for f in range(END + 1):
    pose(f)
    for name in KEYED:
        key(name, f)
    ladle.keyframe_insert("location", frame=f)


def camera(name, fov):
    data = bpy.data.cameras.new(name)
    data.sensor_fit = 'VERTICAL'
    data.angle = math.radians(fov)
    data.clip_start, data.clip_end = 0.04, 60.0
    o = bpy.data.objects.new(name, data)
    scene.collection.objects.link(o)
    o.rotation_mode = 'QUATERNION'
    return o


def shoot(o, f, at, target, up=None):
    o.location = at
    back = (at - target).normalized()
    side = (up or Z).cross(back).normalized()
    q = Matrix((side, back.cross(side), back)).transposed().to_quaternion()
    if o.name in last and q.dot(last[o.name]) < 0.0:
        q.negate()
    last[o.name] = q
    o.rotation_quaternion = q
    o.keyframe_insert("location", frame=f)
    o.keyframe_insert("rotation_quaternion", frame=f)


# Straight down from under the ceiling beams, sinking and turning slowly like the stew.
above = camera("Cam_Above", 66.0)
for f in range(CUT + 1):
    t = f / CUT
    spin = 0.10 - 0.34 * t
    shoot(above, f, Vector((0.0, 0.29, 2.80 - 0.16 * t)), Vector((0.0, 0.30, 1.2)), Vector((math.sin(spin), -math.cos(spin), 0.0)))

crate = camera("Cam_Crate", 35.0)
for f in range(CUT, END + 1):
    scene.frame_set(f)
    face = eyes()
    t = min(1.0, max(0.0, (f - PUSH[0]) / (PUSH[1] - PUSH[0])))
    # A slow start, then a glide that settles just short of her face.
    close = ease(t ** 1.25)
    start_target = Vector((0.0, 0.62, 1.42))
    away = (CRATE_EYE - face).normalized()
    at = CRATE_EYE.lerp(face + away * CLOSE_UP, close)
    hand_held = Vector((0.0, math.sin(f / FPS * 1.9), math.sin(f / FPS * 2.7 + 1.0))) * 0.006 * (1.0 - close)
    shoot(crate, f, at + hand_held, start_target.lerp(face, ease(t * 2.6)))
    lens.location = (sample([(0, 3.5), (PUSH[0], 3.5), (PUSH[1], 1.5), (END, 1.45)], f), 0.0, 0.0)
    lens.keyframe_insert("location", frame=f)

print("FACE AT END", tuple(round(v, 3) for v in eyes()), "CAMERA", tuple(round(v, 3) for v in crate.location))

# glTF only writes the rig as a skin when something is skinned to it.
mesh = bpy.data.meshes.new("Skin")
mesh.from_pydata([(0, 0, 0), (0.001, 0, 0), (0, 0.001, 0)], [], [(0, 1, 2)])
skin = bpy.data.objects.new("Skin", mesh)
scene.collection.objects.link(skin)
skin.parent = rig
skin.vertex_groups.new(name="Pelvis").add([0, 1, 2], 1.0, 'REPLACE')
skin.modifiers.new("Armature", 'ARMATURE').object = rig

scene.name = "LastLook"
for o in bpy.context.view_layer.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_cameras=True,
                          export_animations=True, export_animation_mode='SCENE',
                          export_anim_scene_split_object=False, export_force_sampling=True,
                          export_optimize_animation_size=True, export_materials='NONE')
print("EXPORTED", OUT)
