"""Rig the game mesh and bake the dance in the 11.6-second HorrorHell clip.

Run with Blender in background mode using --python on this script.
An optional argument after -- specifies a directory for review renders.
"""

from math import exp, pi, sin, sqrt, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.kdtree import KDTree


SOURCE = Path(__file__).resolve().parent
MODEL = SOURCE.parent
FPS = 60
SECONDS = 11.6
FRAME_COUNT = round(FPS * SECONDS)
WALK_FRAMES = 70
UP = Vector((0, 0, 1))
FORWARD = Vector((0, -1, 0))
ORIGIN = Vector((0, 0, 0))
SIDE = {"R": -1, "L": 1}

# Rear-view footage. Positions are character-space metres, with -Y forward.
# Each contact records start, touchdown, foot, X, Y, lift, and toe-out angle.
STANCE = {"R": (-.054, .039, -.14), "L": (.061, -.012, .13)}
CONTACTS = (
    (.04, .33, "R", -.029, .079, .036, -.19),
    (.38, .68, "L", .060, -.036, .024, .16),
    (.77, 1.06, "R", -.052, .043, .026, -.13),
    (1.10, 1.36, "L", .043, -.004, .023, .11),
    (1.38, 1.68, "R", -.023, .076, .036, -.21),
    (1.72, 2.02, "L", .066, -.055, .027, .19),
    (2.05, 2.35, "R", -.057, .023, .032, -.14),
    (2.40, 2.72, "L", .046, .069, .034, .13),
    (2.77, 3.08, "R", -.045, -.040, .023, -.13),
    (3.12, 3.45, "L", .026, .094, .044, .23),
    (3.48, 3.78, "R", -.068, .006, .028, -.17),
    (3.85, 4.12, "L", .057, -.040, .034, .16),
    (4.15, 4.43, "R", -.051, .033, .031, -.14),
    (4.48, 4.79, "L", .038, .074, .038, .21),
    (4.88, 5.15, "R", -.044, -.049, .029, -.16),
    (5.20, 5.51, "L", .061, .036, .024, .14),
    (5.57, 5.86, "R", -.023, .083, .029, -.20),
    (5.96, 6.25, "L", .060, -.051, .025, .14),
    (6.30, 6.55, "R", -.057, .025, .025, -.15),
    (6.60, 6.92, "L", .032, .081, .028, .20),
    (6.96, 7.27, "R", -.054, -.034, .029, -.13),
    (7.31, 7.60, "L", .066, .035, .026, .16),
    (7.66, 7.96, "R", -.022, .082, .038, -.21),
    (8.02, 8.30, "L", .055, -.043, .024, .13),
    (8.34, 8.66, "R", -.061, .022, .028, -.14),
    (8.72, 9.04, "L", .031, .065, .028, .18),
    (9.10, 9.40, "R", -.053, -.034, .022, -.16),
    (9.45, 9.73, "L", .061, .037, .031, .14),
    (9.79, 10.10, "R", -.021, .082, .038, -.21),
    (10.18, 10.45, "L", .057, -.047, .023, .13),
    (10.49, 10.80, "R", -.066, .034, .025, -.15),
    (10.87, 11.16, "L", *STANCE["L"][:2], .020, STANCE["L"][2]),
    (11.20, 11.52, "R", *STANCE["R"][:2], .019, STANCE["R"][2]),
)


def smooth(lo, hi, value):
    t = min(1.0, max(0.0, (value - lo) / (hi - lo)))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a + (b - a) * t


def pulse(time, centers):
    return sum(strength * exp(-((time - center) / width) ** 2)
               for center, width, strength in centers)


def positions_at(time, side):
    x, y, yaw = STANCE[side]
    for start, end, foot, next_x, next_y, height, next_yaw in CONTACTS:
        if foot != side or start > time:
            continue
        if time >= end:
            x, y, yaw = next_x, next_y, next_yaw
            continue
        progress = (time - start) / (end - start)
        eased = smooth(0, 1, progress)
        lift = sin(pi * progress) ** 1.25
        return Vector((mix(x, next_x, eased), mix(y, next_y, eased), height * lift)), (
            mix(yaw, next_yaw, eased)
        ), .105 * lift
    return Vector((x, y, 0)), yaw, 0.0


def frame_axes(direction, reference):
    y = direction.normalized()
    z = (reference - y * reference.dot(y)).normalized()
    x = y.cross(z)
    return Matrix((x, y, z)).transposed()


def rotation(axis, angle):
    return Quaternion(axis, angle).to_matrix()


def two_joint_knee(hip, ankle, thigh, shin, hint):
    delta = ankle - hip
    axis = delta.normalized()
    length = min(thigh + shin - .00001, delta.length)
    projection = (thigh * thigh - shin * shin + length * length) / (2 * length)
    elevation = sqrt(max(0, thigh * thigh - projection * projection))
    bend = (hint - axis * hint.dot(axis)).normalized()
    return hip + axis * projection + bend * elevation


bpy.ops.wm.open_mainfile(filepath=str(SOURCE / "SerbianDancingLady.blend"))
scene = bpy.context.scene
original = bpy.data.collections["Serbian Dancing Lady"]
source_objects = list(original.all_objects)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=str(MODEL / "serbian_dancing_lady.glb"))
game_meshes = [obj for obj in bpy.data.objects if obj not in before and obj.type == "MESH"]
assert len(game_meshes) == 9

# Transfer the sleeve boundaries from the original sculpt before skinning the
# game mesh. This keeps torso and cuff weights separate where they meet.
garment_samples = []
for obj in bpy.data.collections["Wrap dress and sash"].objects:
    if obj.type != "MESH":
        continue
    tag = ("R" if obj.name.startswith("Right") else "L") if "bell sleeve" in obj.name else ""
    garment_samples.extend((obj.matrix_world @ vertex.co, tag) for vertex in obj.data.vertices)
garment_index = KDTree(len(garment_samples))
for index, (point, _) in enumerate(garment_samples):
    garment_index.insert(point, index)
garment_index.balance()

dance_collection = bpy.data.collections.new("Serbian Dancing Lady • dance rig")
scene.collection.children.link(dance_collection)
bones_data = bpy.data.armatures.new("Serbian Dancing Lady")
rig = bpy.data.objects.new("DancingLadyRig", bones_data)
dance_collection.objects.link(rig)
rig.show_in_front = True
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")


def bone(name, head, tail, parent=None, deform=True):
    entry = bones_data.edit_bones.new(name)
    entry.head, entry.tail = head, tail
    entry.use_deform = deform
    if parent:
        entry.parent = bones_data.edit_bones[parent]
    return entry


bone("Root", (0, 0, 0), (0, 0, .15), deform=False)
bone("Pelvis", (0, .026, .982), (0, .015, 1.080), "Root")
bone("Spine", (0, .015, 1.080), (0, .012, 1.215), "Pelvis")
bone("Chest", (0, .012, 1.215), (0, .008, 1.399), "Spine")
bone("Neck", (0, .008, 1.399), (0, .005, 1.478), "Chest")
bone("Head", (0, .005, 1.478), (0, .012, 1.684), "Neck")
bone("HairBack", (0, .084, 1.505), (0, .138, 1.083), "Head")
for side, sign in SIDE.items():
    dz = .006 if side == "L" else 0
    shoulder = Vector((sign * .169, .012, 1.386))
    elbow = Vector((sign * .237, -.002, 1.145 + dz * .4))
    wrist = Vector((sign * .258, -.020, .908 + dz))
    hand_axis = Vector((-sign * .075, -.035, -.997)).normalized()
    hip = Vector((sign * .103, .025, .972))
    knee = Vector((sign * .126, .014, .507))
    ankle = Vector((sign * .143, .023, .109))
    bone("Clavicle." + side, (sign * .045, .008, 1.365), shoulder, "Chest")
    bone("UpperArm." + side, shoulder, elbow, "Clavicle." + side)
    bone("Forearm." + side, elbow, wrist, "UpperArm." + side)
    bone("Hand." + side, wrist, wrist + hand_axis * .123, "Forearm." + side)
    bone("Cuff." + side, wrist, wrist + Vector((sign * .016, .040, -.107)), "Forearm." + side)
    bone("Thigh." + side, hip, knee, "Pelvis")
    bone("Shin." + side, knee, ankle, "Thigh." + side)
    bone("Foot." + side, ankle, (sign * .146, -.112, .025), "Shin." + side)
    bone("Skirt." + side, (sign * .105, .021, .920), (sign * .16, .020, .260), "Pelvis")
    bone("HairFront." + side, (sign * .080, -.041, 1.545),
         (sign * .115, -.092, 1.285), "Head")
bpy.ops.object.mode_set(mode="OBJECT")
rest = {entry.name: entry.matrix_local.copy() for entry in bones_data.bones}
lengths = {entry.name: entry.length for entry in bones_data.bones}
parents = {entry.name: entry.parent.name if entry.parent else None for entry in bones_data.bones}
rest_inverse = {name: matrix.inverted() for name, matrix in rest.items()}
directions = {name: matrix.to_3x3().col[1].copy() for name, matrix in rest.items()}


def torso_weights(x, z):
    if z >= 1.215:
        return {"Chest": 1.0}
    if z >= 1.045:
        chest = smooth(1.100, 1.215, z)
        spine = smooth(1.045, 1.120, z) * (1 - chest)
        return {"Chest": chest, "Spine": spine, "Pelvis": 1 - chest - spine}
    skirt = 1 - smooth(.550, .976, z)
    left = smooth(-.14, .14, x)
    return {"Pelvis": 1 - skirt, "Skirt.L": left * skirt, "Skirt.R": (1 - left) * skirt}


def skin_weights(name, point):
    x, y, z = point
    side = "L" if x >= 0 else "R"
    if name.startswith(("Dress and sash", "Seams and frayed")):
        _, index, _ = garment_index.find(point)
        sleeve = garment_samples[index][1]
        if not sleeve:
            return torso_weights(x, z)
        side = sleeve
        zbase = rest["Hand." + side].translation.z
        elbow = smooth(1.068, 1.214, z)
        body = smooth(1.295, 1.404, z) * (1 - smooth(.128, .230, abs(x))) * .94
        cuff = (1 - smooth(zbase - .044, zbase + .020, z)) * smooth(-.015, .027, y)
        upper = (1 - body) * elbow
        return {"Chest": body, "UpperArm." + side: upper,
                "Forearm." + side: (1 - upper - body) * (1 - cuff),
                "Cuff." + side: (1 - upper - body) * cuff}
    if name.startswith(("Hands and feet", "Nail plates")):
        if z > .65:
            wrist_z = rest["Hand." + side].translation.z
            hand = 1 - smooth(wrist_z - .016, wrist_z + .024, z)
            return {"Hand." + side: hand, "Forearm." + side: 1 - hand}
        foot = 1 - smooth(.069, .147, z)
        thigh = smooth(.460, .534, z) * (1 - foot)
        return {"Foot." + side: foot, "Shin." + side: 1 - foot - thigh, "Thigh." + side: thigh}
    if name.startswith("Layered hair"):
        length = 1 - smooth(1.350, 1.600, z)
        fringe = 1 - smooth(-.043, .025, y)
        return {"Head": 1 - length, "HairBack": length * (1 - fringe),
                "HairFront." + side: length * fringe}
    if name.startswith("Face and neck"):
        head = smooth(1.432, 1.489, z)
        neck = smooth(1.343, 1.439, z) * (1 - head)
        return {"Head": head, "Neck": neck, "Chest": 1 - head - neck}
    return {"Head": 1.0}


for obj in game_meshes:
    previous_world = obj.matrix_world.copy()
    obj.parent = rig
    obj.matrix_world = previous_world
    for group in obj.vertex_groups:
        obj.vertex_groups.remove(group)
    groups = {}
    local = obj.matrix_world.inverted()
    for vertex in obj.data.vertices:
        point = obj.matrix_world @ vertex.co
        # The base mesh includes a calf extension hidden under the static skirt.
        # Keep the bare ankles intact and tuck that extension inside the moving hem.
        if obj.name.startswith("Hands and feet") and .224 < point.z < .650:
            extension = 1 - exp(-(point.z - .224) / .044)
            point.z = .224 + .044 * extension
            vertex.co = local @ point
        weights = {key: weight for key, weight in skin_weights(obj.name, point).items()
                   if weight > .0005}
        total = sum(weights.values())
        for name, weight in weights.items():
            if name not in groups:
                groups[name] = obj.vertex_groups.new(name=name)
            groups[name].add([vertex.index], weight / total, "REPLACE")
    skin = obj.modifiers.new("Dance deformation", "ARMATURE")
    skin.object = rig
    skin.use_deform_preserve_volume = False
    for collection in list(obj.users_collection):
        collection.objects.unlink(obj)
    dance_collection.objects.link(obj)

for obj in source_objects:
    bpy.data.objects.remove(obj, do_unlink=True)


def pose_frame(time):
    desired = {}

    def put(name, point, delta):
        transform = delta.to_4x4() @ rest[name].to_3x3().to_4x4()
        transform.translation = point
        desired[name] = transform

    def bind_point(parent, name):
        return desired[parent] @ rest_inverse[parent] @ rest[name].translation

    def aim(name, point, target, source_roll, target_roll):
        basis = frame_axes(target - point, target_roll)
        delta = basis @ frame_axes(directions[name], source_roll).transposed()
        put(name, point, delta)

    phase = tau * time / SECONDS
    steps = {}
    for side in SIDE:
        steps[side] = positions_at(time, side)
    r, l = steps["R"][0], steps["L"][0]
    # The fixed camera zooms throughout the clip. Root travel stays small.
    support_shift = (.64 * (r.x + l.x) + .019 * (sin(17 * phase + .6))
                     + .42 * (r.z - l.z))
    bob = -.010 + .007 * sin(34 * phase - .7) - .04 * (r.z + l.z)
    pelvis_yaw = .035 + .085 * sin(17 * phase - .4)
    pelvis_delta = rotation(UP, pelvis_yaw) @ rotation(Vector((0, 1, 0)), -.043 * sin(17 * phase + .1))
    put("Root", ORIGIN, Matrix.Identity(3))
    put("Pelvis", rest["Pelvis"].translation + Vector((support_shift, -.004 + .020 * sin(17 * phase - .2), bob)),
        pelvis_delta)
    twist = rotation(UP, .096 + .061 * sin(17 * phase - .9))
    torso = twist @ rotation(Vector((0, 1, 0)), .026 * sin(17 * phase + .5))
    put("Spine", bind_point("Pelvis", "Spine"), pelvis_delta.lerp(torso, .48))
    put("Chest", bind_point("Spine", "Chest"), torso)
    put("Neck", bind_point("Chest", "Neck"), twist)
    look = rotation(UP, .16 + .102 * sin(3 * phase - .15) + .030 * sin(17 * phase - .65))
    look = look @ rotation(Vector((1, 0, 0)), .045 + .041 * sin(6 * phase + .3))
    put("Head", bind_point("Neck", "Head"), look)
    put("HairBack", bind_point("Head", "HairBack"),
        look @ rotation(Vector((0, 1, 0)), .038 * sin(17 * phase - 1.6)))

    for side, sign in SIDE.items():
        clavicle, upper, lower = ("Clavicle." + side, "UpperArm." + side, "Forearm." + side)
        hand, cuff = "Hand." + side, "Cuff." + side
        belong = 0.0 if side == "R" else .54
        lift = pulse(time, ((2.22, .16, .26), (4.20, .17, .20), (6.25, .14, .16),
                            (8.45, .13, .12), (10.42, .18, .13))) if side == "R" else pulse(
                                time, ((3.47, .18, .10), (7.61, .16, .09)))
        ripple = sin(17 * phase + belong)
        put(clavicle, bind_point("Chest", clavicle),
            torso @ rotation(Vector((0, 1, 0)), sign * (.016 * ripple - .017)))
        shoulder = bind_point(clavicle, upper)
        upper_direction = torso @ Vector((sign * .91, -.29 + .065 * ripple, -.29 + .062 * ripple))
        elbow = shoulder + upper_direction.normalized() * lengths[upper]
        aim(upper, shoulder, elbow, FORWARD, torso @ FORWARD)
        lower_direction = torso @ Vector((sign * .94, -.295 - .081 * ripple, .23 + lift + .085 * ripple))
        wrist = elbow + lower_direction.normalized() * lengths[lower]
        aim(lower, elbow, wrist, FORWARD, Vector((0, -.55, -.84)))
        back_of_hand = Vector((sign * .84, -.54, 0))
        finger_direction = torso @ Vector((sign * .96, -.28 + .035 * ripple, .11 + lift * .82 + .13 * ripple))
        aim(hand, wrist, wrist + finger_direction, back_of_hand,
            Vector((sign * .08, -.12 + .14 * ripple, -1)))
        hang = Vector((sign * (.21 + .042 * ripple), .054, -.98))
        aim(cuff, wrist, wrist + hang, FORWARD, Vector((0, -.99, -.10)))

        thigh, shin, foot = "Thigh." + side, "Shin." + side, "Foot." + side
        ankle_rest = rest[foot].translation
        planted, yaw, pitch = steps[side]
        foot_delta = rotation(UP, yaw) @ rotation(Vector((1, 0, 0)), pitch)
        ball = Vector((0, -.143, -.102))
        heel = Vector((0, .030, -.099))
        lowest = min((foot_delta @ ball).z, (foot_delta @ heel).z)
        ankle = Vector((planted.x, planted.y, ankle_rest.z + planted.z + max(0, -.102 - lowest)))
        hip = bind_point("Pelvis", thigh)
        knee = two_joint_knee(hip, ankle, lengths[thigh], lengths[shin], Vector((sign * .085, -1, 0)))
        aim(thigh, hip, knee, FORWARD, Vector((sign * .10, -1, 0)))
        aim(shin, knee, ankle, FORWARD, Vector((sign * .11, -1, 0)))
        put(foot, ankle, foot_delta)
        skirt = "Skirt." + side
        animated_knee_y = (desired["Pelvis"].inverted() @ knee).y
        rest_knee_y = (rest_inverse["Pelvis"] @ rest[shin].translation).y
        skirt_swing = -.04 - .95 * max(0, rest_knee_y - animated_knee_y)
        skirt_swing += .62 * (planted.y - STANCE[side][1])
        skirt_delta = pelvis_delta @ rotation(Vector((1, 0, 0)), skirt_swing)
        skirt_delta = skirt_delta @ rotation(Vector((0, 1, 0)), sign * (.045 * ripple + .32 * planted.z))
        put(skirt, bind_point("Pelvis", skirt), skirt_delta)
        hair = "HairFront." + side
        put(hair, bind_point("Head", hair),
            look @ rotation(FORWARD, sign * .036 * sin(17 * phase + belong - 1.4)))
    return desired


def walk_frame(progress):
    desired = {}

    def put(name, point, delta):
        transform = (delta @ rest[name].to_3x3()).to_4x4()
        transform.translation = point
        desired[name] = transform

    def bind(parent, name):
        return desired[parent] @ rest_inverse[parent] @ rest[name].translation

    def aim(name, point, toward, roll):
        delta = frame_axes(toward, roll) @ frame_axes(directions[name], FORWARD).transposed()
        put(name, point, delta)

    phase = tau * progress
    sway = sin(phase)
    hip_turn = rotation(UP, .075 * sway)
    chest_turn = rotation(UP, -.10 * sway)
    put("Root", ORIGIN, Matrix.Identity(3))
    put("Pelvis", rest["Pelvis"].translation + Vector((.021 * sway, 0, -.076 + .016 * sin(2 * phase))),
        hip_turn)
    put("Spine", bind("Pelvis", "Spine"), hip_turn.lerp(chest_turn, .48))
    put("Chest", bind("Spine", "Chest"), chest_turn)
    put("Neck", bind("Chest", "Neck"), chest_turn)
    put("Head", bind("Neck", "Head"), rotation(UP, -.038 * sway))
    aim("HairBack", bind("Head", "HairBack"), directions["HairBack"] + Vector((.06 * sway, 0, 0)), FORWARD)
    for side, sign in SIDE.items():
        cycle = (progress + (.5 if side == "L" else 0)) % 1
        if cycle < .6:
            fore = mix(-.29, .29, cycle / .6)
            lift = 0
            pitch = -.19 * smooth(.43, .60, cycle)
        else:
            swing = (cycle - .6) / .4
            fore = mix(.29, -.29, smooth(0, 1, swing))
            lift = .095 * sin(pi * swing)
            pitch = mix(-.19, 0, smooth(0, 1, swing)) + .19 * sin(pi * swing)
        foot, thigh, shin = ("Foot." + side, "Thigh." + side, "Shin." + side)
        foot_turn = rotation(UP, sign * .07) @ rotation(Vector((1, 0, 0)), pitch)
        toe = (foot_turn @ Vector((0, -.143, -.102))).z
        heel = (foot_turn @ Vector((0, .030, -.099))).z
        ankle = Vector((sign * .106, fore, .109 + lift + max(0, -.102 - min(toe, heel))))
        hip = bind("Pelvis", thigh)
        knee = two_joint_knee(hip, ankle, lengths[thigh], lengths[shin], FORWARD)
        aim(thigh, hip, knee - hip, FORWARD)
        aim(shin, knee, ankle - knee, FORWARD)
        put(foot, ankle, foot_turn)

        clavicle, upper, lower, hand, cuff = [kind + "." + side for kind in
            ("Clavicle", "UpperArm", "Forearm", "Hand", "Cuff")]
        put(clavicle, bind("Chest", clavicle), chest_turn)
        shoulder = bind(clavicle, upper)
        arm_swing = -fore * 1.08
        upper_dir = Vector((sign * .27, arm_swing, -.96))
        lower_dir = Vector((sign * .07, arm_swing - .13, -.97))
        aim(upper, shoulder, upper_dir, FORWARD)
        elbow = desired[upper] @ rest_inverse[upper] @ rest[lower].translation
        aim(lower, elbow, lower_dir, FORWARD)
        wrist = desired[lower] @ rest_inverse[lower] @ rest[hand].translation
        aim(hand, wrist, lower_dir + Vector((-sign * .07, 0, 0)), FORWARD)
        aim(cuff, wrist, directions[cuff] + Vector((0, arm_swing * .24, 0)), FORWARD)
        skirt = "Skirt." + side
        hem_drift = Vector((0, fore * .37, -.025 - abs(fore) * .09))
        put(skirt, bind("Pelvis", skirt) + hem_drift,
            hip_turn @ rotation(Vector((1, 0, 0)), fore * 1.07))
        hair = "HairFront." + side
        aim(hair, bind("Head", hair), directions[hair] + Vector((.038 * sway, 0, 0)), FORWARD)
    return desired


rig.animation_data_create()


def bake(name, frame_count, duration, poses):
    action = bpy.data.actions.new(name)
    rig.animation_data.action = action
    previous_quaternions = {}
    for offset in range(frame_count + 1):
        frame = offset + 1
        desired = poses((offset % frame_count) * duration / frame_count)
        for name, matrix in desired.items():
            parent = parents[name]
            bind = desired[parent] @ rest_inverse[parent] @ rest[name] if parent else rest[name]
            local = bind.inverted() @ matrix
            entry = rig.pose.bones[name]
            entry.location = local.translation
            entry.rotation_mode = "QUATERNION"
            q = local.to_quaternion()
            if name in previous_quaternions:
                q.make_compatible(previous_quaternions[name])
            previous_quaternions[name] = q.copy()
            entry.rotation_quaternion = q
            entry.keyframe_insert(data_path="location", frame=frame, group=name)
            entry.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=name)
    return action


dance = bake("SerbianDance", FRAME_COUNT, SECONDS, pose_frame)
walk = bake("StreetWalk", WALK_FRAMES, 1, walk_frame)
walk_slot = rig.animation_data.action_slot
rig.animation_data.action = None
walk_track = rig.animation_data.nla_tracks.new()
walk_track.name = "StreetWalk"
walk_strip = walk_track.strips.new("StreetWalk", 1, walk)
walk_strip.action_slot = walk_slot
walk_track.mute = True
rig.animation_data.action = dance

scene.render.fps = FPS
scene.frame_start, scene.frame_end = 1, FRAME_COUNT + 1
scene.timeline_markers.clear()
for second, note in enumerate((
    "Arms already raised, narrow stance", "Small crossed stance", "Weight shift, right wrist lift",
    "Weight settles, foot crosses again", "Foot releases, hands stay raised",
    "Tight cross behind", "Right hand pulses upward", "Feet briefly separate",
    "Rocking cross-step", "Narrow stance with a heel lift",
    "Alternating feet, arms held out", "Crossed stance, palms out",
)):
    scene.timeline_markers.new(f"{second:02d}s | {note}", frame=1 + second * FPS)
scene["Dance reference"] = "https://www.youtube.com/watch?v=jo1LStMbR-8"
scene["Reference analysis"] = "One-second pose checks at 0–11s plus intermediate heel and wrist samples; rear-view depth estimated."
scene.frame_set(1)
bpy.ops.object.select_all(action="DESELECT")
for obj in [rig, *game_meshes]:
    obj.select_set(True)
bpy.context.view_layer.objects.active = rig

bpy.ops.export_scene.gltf(filepath=str(MODEL / "serbian_dancing_lady_animated.glb"),
    use_selection=True, export_format="GLB", export_yup=True,
    export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
    export_frame_range=True, export_anim_slide_to_zero=True,
    export_cameras=False, export_lights=False, export_tangents=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "SerbianDancingLady_Dance.blend"), compress=True)

if "--" in sys.argv and sys.argv.index("--") + 1 < len(sys.argv):
    output = Path(sys.argv[sys.argv.index("--") + 1])
    output.mkdir(parents=True, exist_ok=True)
    scene.camera = bpy.data.objects["Front | full figure"]
    scene.cycles.samples = 16
    scene.render.resolution_x = 820
    scene.render.resolution_y = 820
    for seconds in (0, 2.22, 3.25, 7.72):
        scene.frame_set(1 + round(seconds * FPS))
        scene.render.filepath = str(output / f"Dance-{seconds:.2f}s.png")
        bpy.ops.render.render(write_still=True)
    scene.camera = bpy.data.objects["Back | sash and hair"]
    for seconds in (2.22, 7.72):
        scene.frame_set(1 + round(seconds * FPS))
        scene.render.filepath = str(output / f"Dance-back-{seconds:.2f}s.png")
        bpy.ops.render.render(write_still=True)
