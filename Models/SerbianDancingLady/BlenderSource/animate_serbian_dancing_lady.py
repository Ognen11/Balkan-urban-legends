"""Rig the game mesh and bake the dance, patrol walk, and capture.

Run with Blender in background mode using --python on this script.
An optional argument after -- specifies a directory for review renders.
"""

from math import cos, exp, pi, sin, sqrt, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.kdtree import KDTree


SOURCE = Path(__file__).resolve().parent
MODEL = SOURCE.parent
FPS = 60
SECONDS = 10.0
FRAME_COUNT = round(FPS * SECONDS)
WALK_FRAMES = 70
RUN_FRAMES = 27
RUN_STANCE = .35
UP = Vector((0, 0, 1))
FORWARD = Vector((0, -1, 0))
ORIGIN = Vector((0, 0, 0))
SIDE = {"R": -1, "L": 1}

# Character-space metres, with -Y forward.
HOP_COUNT = 28
ATTACK_SECONDS = 2.55
MOUTH = Vector((0, -.088, 1.500))


def smooth(lo, hi, value):
    t = min(1.0, max(0.0, (value - lo) / (hi - lo)))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a + (b - a) * t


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
bone("Jaw", (0, .003, 1.515), (0, -.077, 1.475), "Head")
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
    bone("Cheek." + side, (sign * .048, -.059, 1.531),
         (sign * .049, -.063, 1.578), "Head")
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
        jaw = (1 - smooth(1.496, 1.503, z)) * (1 - smooth(-.056, -.012, y))
        jaw *= smooth(1.423, 1.465, z)
        cheek = .87 * exp(-((abs(x) - .046) / .027) ** 2 - ((z - 1.523) / .036) ** 2)
        cheek *= (1 - smooth(-.053, -.029, y)) * (1 - smooth(1.565, 1.584, z))
        return {"Head": head * (1 - jaw) * (1 - cheek), "Jaw": head * jaw * (1 - cheek),
                "Cheek." + side: head * cheek, "Neck": neck, "Chest": 1 - head - neck}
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
    if obj.name.startswith("Face and neck"):
        # The closed lip seam expands into the dark interior as the jaw drops.
        cavity = bpy.data.materials.new("Mouth interior")
        cavity.use_nodes = True
        surface = cavity.node_tree.nodes.get("Principled BSDF")
        surface.inputs["Base Color"].default_value = (.012, .002, .004, 1)
        surface.inputs["Roughness"].default_value = .83
        obj.data.materials.append(cavity)
        for polygon in obj.data.polygons:
            x, y, z = obj.matrix_world @ polygon.center
            if y < -.064 and (x / .034) ** 2 + ((z - MOUTH.z) / .0049) ** 2 < 1:
                polygon.material_index = len(obj.data.materials) - 1
    skin = obj.modifiers.new("Dance deformation", "ARMATURE")
    skin.object = rig
    skin.use_deform_preserve_volume = False
    for collection in list(obj.users_collection):
        collection.objects.unlink(obj)
    dance_collection.objects.link(obj)

for obj in source_objects:
    bpy.data.objects.remove(obj, do_unlink=True)


def performance_frame(time, attack=False, throwing=False):
    desired = {}

    def put(name, point, delta):
        matrix = (delta @ rest[name].to_3x3()).to_4x4()
        matrix.translation = point
        desired[name] = matrix

    def bind(parent, name):
        return desired[parent] @ rest_inverse[parent] @ rest[name].translation

    def aim(name, point, direction, source_roll, target_roll):
        delta = frame_axes(direction, target_roll) @ frame_axes(directions[name], source_roll).transposed()
        put(name, point, delta)

    lateral = lift = shake = reach = bite = jaw_open = 0.0
    hip_yaw = hip_roll = shove = grin = windup = 0.0
    if attack:
        # Reach, clamp, shake the victim, gape, then snap forward.
        reach = smooth(0, .35, time)
        shake = sin(tau * 5.4 * (time - .35)) * smooth(.35, .52, time) * (1 - smooth(1.22, 1.48, time))
        bite = smooth(1.87, 2.23, time)
        jaw_open = smooth(1.40, 1.84, time) * (1 - smooth(2.18, 2.31, time))
        crouch = -.048 * reach - .08 * bite
        if throwing:
            shake = bite = 0.0
            grin = smooth(.48, 1.01, time) * (1 - smooth(1.58, 1.83, time))
            jaw_open = .92 * grin
            shove = smooth(1.30, 1.62, time)
            windup = smooth(.71, 1.26, time) * (1 - shove)
            crouch -= .055 * windup + .05 * sin(pi * shove)
    else:
        hop = time * HOP_COUNT / SECONDS
        progress = hop % 1
        flight = min(1.0, max(0.0, (progress - .12) / .76))
        eased = flight ** 3 * (flight * (6 * flight - 15) + 10)
        direction = 1 if int(hop) % 2 == 0 else -1
        lateral = direction * mix(-.06, .06, eased)
        lift = .030 * sin(pi * flight) ** 1.5
        # Compress on each landing, then twist into the next paired hop.
        crouch = -.042 - .025 * cos(tau * (progress - .04))
        hip_yaw = -.19 * cos(pi * (hop - .09))
        hip_roll = .065 * sin(pi * (hop - .12))

    lean = rotation(Vector((1, 0, 0)), .13 * reach + .44 * bite + .36 * shove - .19 * windup)
    sway = rotation(FORWARD, .09 * shake - .09 * lateral)
    head = rotation(UP, .26 * shake) @ rotation(Vector((1, 0, 0)), -.38 * jaw_open + .36 * bite)
    pelvis_turn = rotation(UP, hip_yaw) @ rotation(FORWARD, hip_roll) @ lean
    shoulders = rotation(UP, -.33 * hip_yaw) @ sway @ lean
    put("Root", ORIGIN, Matrix.Identity(3))
    put("Pelvis", rest["Pelvis"].translation + Vector((lateral, -.055 * bite, lift + crouch)), pelvis_turn)
    put("Spine", bind("Pelvis", "Spine"), lean.lerp(pelvis_turn, .42))
    put("Chest", bind("Spine", "Chest"), shoulders)
    put("Neck", bind("Chest", "Neck"), shoulders)
    put("Head", bind("Neck", "Head"), sway @ head)
    put("Jaw", bind("Head", "Jaw"), sway @ head @ rotation(Vector((1, 0, 0)), .83 * jaw_open))
    put("HairBack", bind("Head", "HairBack"), sway @ head)

    for side, sign in SIDE.items():
        cheek = "Cheek." + side
        squish = Vector((sign * .033, -.010, .022)) * grin
        put(cheek, bind("Head", cheek) + sway @ head @ squish, sway @ head)
        clavicle, upper, lower, hand, cuff = [kind + "." + side for kind in
            ("Clavicle", "UpperArm", "Forearm", "Hand", "Cuff")]
        put(clavicle, bind("Chest", clavicle), shoulders)
        shoulder = bind(clavicle, upper)
        if attack:
            grip = Vector((sign * mix(.34, .18, smooth(.18, .38, time)) + .068 * shake,
                           mix(-.17, -.47, reach) - .14 * bite - .12 * shove,
                           mix(1.03, 1.34, reach) + .05 * bite + .07 * shove))
            elbow = two_joint_knee(shoulder, grip, lengths[upper], lengths[lower], Vector((sign, 0, -.45)))
            upper_direction = elbow - shoulder
            lower_direction = grip - elbow
        else:
            upper_direction = shoulders @ Vector((sign, -.10, .02))
            elbow = shoulder + upper_direction.normalized() * lengths[upper]
            lower_direction = upper_direction
        wrist = elbow + lower_direction.normalized() * lengths[lower]
        palm_roll = Vector((0, -.4, -1))
        aim(upper, shoulder, upper_direction, FORWARD, palm_roll)
        aim(lower, elbow, lower_direction, FORWARD, palm_roll)
        aim(hand, wrist, lower_direction, Vector((sign * .84, -.54, 0)), palm_roll)
        aim(cuff, wrist, Vector((sign * .20, .01, -1)), FORWARD, FORWARD)

        thigh, shin, foot = [kind + "." + side for kind in ("Thigh", "Shin", "Foot")]
        stance = .119 if attack else .034
        toe_out = .09 if attack else .015
        knee_hint = FORWARD if attack else Vector((-sign * .14, -1, 0))
        ankle = Vector((lateral + sign * stance, .016, .109 + lift))
        hip = bind("Pelvis", thigh)
        knee = two_joint_knee(hip, ankle, lengths[thigh], lengths[shin], knee_hint)
        aim(thigh, hip, knee - hip, FORWARD, FORWARD)
        aim(shin, knee, ankle - knee, FORWARD, FORWARD)
        put(foot, ankle, rotation(UP, sign * toe_out))
        skirt = "Skirt." + side
        skirt_turn = rotation(UP, .76 * hip_yaw) @ rotation(FORWARD, .65 * hip_roll)
        put(skirt, bind("Pelvis", skirt), skirt_turn @ rotation(Vector((1, 0, 0)), crouch * 2))
        hair = "HairFront." + side
        put(hair, bind("Head", hair), sway @ head)
    return desired


def walk_frame(progress, running=False):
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
    bob = -.076 + .016 * sin(2 * phase)
    if running:
        # One weight transfer per footfall, with a low, steady sprint posture.
        bob = -.155 + .022 * (.5 - .5 * cos(2 * phase - .80))
        hip_turn = rotation(UP, .11 * sway)
        chest_turn = rotation(UP, -.14 * sway) @ rotation(Vector((1, 0, 0)), .24)
    lateral = .012 if running else .021
    put("Pelvis", rest["Pelvis"].translation + Vector((lateral * sway, 0, bob)), hip_turn)
    put("Spine", bind("Pelvis", "Spine"), hip_turn.lerp(chest_turn, .48))
    put("Chest", bind("Spine", "Chest"), chest_turn)
    put("Neck", bind("Chest", "Neck"), chest_turn)
    head_turn = rotation(UP, -.038 * sway)
    put("Head", bind("Neck", "Head"), head_turn)
    put("Jaw", bind("Head", "Jaw"), head_turn)
    aim("HairBack", bind("Head", "HairBack"), directions["HairBack"] + Vector((.06 * sway, 0, 0)), FORWARD)
    for side, sign in SIDE.items():
        cheek = "Cheek." + side
        put(cheek, bind("Head", cheek), head_turn)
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
        if running:
            # During support the planted foot travels backward with the street.
            # Only the recovering leg lifts, and its heel leads the recovery.
            if cycle < RUN_STANCE:
                contact = cycle / RUN_STANCE
                fore = mix(-.44, .46, contact)
                lift = 0.0
                pitch = -.12 * (1 - smooth(0, .25, contact)) + .35 * smooth(.57, 1, contact)
            else:
                swing = (cycle - RUN_STANCE) / (1 - RUN_STANCE)
                fore = mix(.46, -.44, smooth(.03, .96, swing))
                lift = .125 * sin(pi * smooth(0, 1, swing)) ** 1.2
                pitch = mix(.35, -.12, smooth(.21, .92, swing))
        foot, thigh, shin = ("Foot." + side, "Thigh." + side, "Shin." + side)
        foot_turn = rotation(UP, sign * .07) @ rotation(Vector((1, 0, 0)), pitch)
        toe = (foot_turn @ Vector((0, -.143, -.102))).z
        heel = (foot_turn @ Vector((0, .030, -.099))).z
        stance_width = .081 if running else .106
        ankle = Vector((sign * stance_width, fore, .109 + lift + max(0, -.102 - min(toe, heel))))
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
        if running:
            pump = cos(tau * cycle - .48)
            arm_swing = .75 * pump
            upper_dir = Vector((sign * .16, arm_swing, -.96))
            lower_dir = Vector((-sign * .08, -.97, .38 - .29 * pump))
        aim(upper, shoulder, upper_dir, FORWARD)
        elbow = desired[upper] @ rest_inverse[upper] @ rest[lower].translation
        aim(lower, elbow, lower_dir, FORWARD)
        wrist = desired[lower] @ rest_inverse[lower] @ rest[hand].translation
        hand_direction = lower_dir + Vector((-sign * .07, 0, 0))
        if running:
            knuckle_side = frame_axes(hand_direction, Vector((sign, 0, -.17)))
            rest_palm = frame_axes(directions[hand], Vector((sign * .84, -.54, 0)))
            put(hand, wrist, knuckle_side @ rest_palm.transposed())
        else:
            aim(hand, wrist, hand_direction, FORWARD)
        aim(cuff, wrist, directions[cuff] + Vector((0, arm_swing * .24, 0)), FORWARD)
        skirt = "Skirt." + side
        cloth_fore = fore
        if running:
            # Follow the bent lower leg as the knee passes under the dress.
            cloth_fore = mix(ankle.y, knee.y, .60)
        hem_drift = Vector((0, cloth_fore * .37, -.025 - abs(cloth_fore) * .09))
        put(skirt, bind("Pelvis", skirt) + hem_drift,
            hip_turn @ rotation(Vector((1, 0, 0)), cloth_fore * 1.07))
        hair = "HairFront." + side
        aim(hair, bind("Head", hair), directions[hair] + Vector((.038 * sway, 0, 0)), FORWARD)
    if running:
        # The city capsule extends slightly below the model origin.
        for matrix in desired.values():
            matrix.translation.z -= .06
    return desired


rig.animation_data_create()


def bake(name, frame_count, duration, poses):
    action = bpy.data.actions.new(name)
    rig.animation_data.action = action
    previous_quaternions = {}
    for offset in range(frame_count + 1):
        frame = offset + 1
        desired = poses(offset * duration / frame_count)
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


dance = bake("SerbianDance", FRAME_COUNT, SECONDS, performance_frame)
dance.use_fake_user = True
walk = bake("StreetWalk", WALK_FRAMES, 1, walk_frame)
walk.use_fake_user = True
attack = bake("GrabShakeEat", round(FPS * ATTACK_SECONDS), ATTACK_SECONDS,
              lambda time: performance_frame(time, attack=True))
attack.use_fake_user = True
run = bake("StreetRun", RUN_FRAMES, 1, lambda phase: walk_frame(phase, running=True))
run.use_fake_user = True
roof_throw = bake("RoofThrow", 114, 1.9, lambda time: performance_frame(time, attack=True, throwing=True))
roof_throw.use_fake_user = True
rig.animation_data.action = dance

scene.render.fps = FPS
scene.frame_start, scene.frame_end = 1, FRAME_COUNT + 1
scene.timeline_markers.clear()
scene["Dance reference"] = "Small, low two-foot hops with ankles together, hip rotation, and straight arms."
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
