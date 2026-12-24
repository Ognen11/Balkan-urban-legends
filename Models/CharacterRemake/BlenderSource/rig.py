"""Game rig for the remade legends.

Bone names match the old Baba Roga rig exactly (baba_roga.gd, baba_roga_locomotion.gd look bones up by name):
Pelvis Spine Chest Neck Head Jaw Eye_L/R Clavicle/UpperArm/Forearm/Hand_L/R
Index/Middle/Ring/Little/Thumb 1-3 _L/R, Thigh/Shin/Foot_L/R.
Joint positions are defined on the unwarped base body and pushed through the
character's warp so the skeleton matches the reshaped mesh.
"""
import math

import bpy
import numpy as np
from mathutils import Vector

import base_body as B
import body_warp as W
import legend_lib as L
import parts as P

FINGERS = ("Thumb", "Index", "Middle", "Ring", "Little")


def base_joints():
    j = {
        "Pelvis": ((0, 0.015, 0.93), (0, 0.015, 1.04)),
        "Spine": ((0, 0.015, 1.04), (0, 0.01, 1.19)),
        "Chest": ((0, 0.01, 1.19), (0, 0.005, 1.36)),
        "Neck": ((0, 0.0, 1.37), (0, -0.025, 1.465)),
        "Head": ((0, -0.025, 1.465), (0, -0.025, 1.64)),
        "Jaw": ((0, -0.07, 1.492), (0, -0.140, 1.447)),
    }
    for s, sx in (("L", 1), ("R", -1)):
        f = np.array([sx, 1, 1])
        eye = W.EYE_L * f
        j[f"Eye_{s}"] = (tuple(eye), tuple(eye + np.array([0, -0.025, 0])))
        j[f"Clavicle_{s}"] = ((sx * 0.02, -0.005, 1.355), tuple(W.SHOULDER_L * f))
        j[f"UpperArm_{s}"] = (tuple(W.SHOULDER_L * f), tuple(W.ELBOW_L * f))
        j[f"Forearm_{s}"] = (tuple(W.ELBOW_L * f), tuple(W.WRIST_L * f))
        j[f"Thigh_{s}"] = (tuple(W.HIP_L * f), tuple(W.KNEE_L * f))
        j[f"Shin_{s}"] = (tuple(W.KNEE_L * f), tuple(W.ANKLE_L * f))
        j[f"Foot_{s}"] = (tuple(W.ANKLE_L * f), (sx * 0.135, -0.13, 0.02))
    return j


PARENT = {"Pelvis": None, "Spine": "Pelvis", "Chest": "Spine", "Neck": "Chest", "Head": "Neck", "Jaw": "Head"}
for _s in "LR":
    PARENT.update({f"Eye_{_s}": "Head", f"Clavicle_{_s}": "Chest", f"UpperArm_{_s}": f"Clavicle_{_s}",
                   f"Forearm_{_s}": f"UpperArm_{_s}", f"Hand_{_s}": f"Forearm_{_s}", f"Thigh_{_s}": "Pelvis",
                   f"Shin_{_s}": f"Thigh_{_s}", f"Foot_{_s}": f"Shin_{_s}"})
    for _f in FINGERS:
        PARENT.update({f"{_f}1_{_s}": f"Hand_{_s}", f"{_f}2_{_s}": f"{_f}1_{_s}", f"{_f}3_{_s}": f"{_f}2_{_s}"})


def finger_chains(body, warp_fn):
    """Detect fingers on the warped mesh and return {bone: (head, tail)} for hands and fingers."""
    co = B.get_co(body)
    out = {}
    for s, sx in (("L", 1), ("R", -1)):
        f = np.array([sx, 1, 1])
        wrist, elbow = warp_fn([W.WRIST_L * f, W.ELBOW_L * f])
        tips = P.fingertips(co, wrist, elbow, (co[:, 0] * sx) > 0.25)
        if len(tips) != 5:
            raise RuntimeError(f"expected 5 fingers on {s}, found {len(tips)}")
        d = (wrist - elbow) / np.linalg.norm(wrist - elbow)
        along = [float((t[0] - wrist) @ d) for t in tips]
        thumb = int(np.argmin(along))
        others = [i for i in range(5) if i != thumb]
        others.sort(key=lambda i: np.linalg.norm(tips[i][0] - tips[thumb][0]))
        order = [thumb] + others
        knuckles = []
        for name, i in zip(FINGERS, order):
            tip, direction, pts = tips[i]
            a = (pts - wrist) @ d
            base = pts[a < np.percentile(a, 8)].mean(0)
            if name == "Thumb":
                base = wrist + (base - wrist) * 0.35
            seg = tip - base
            p1 = base + seg * 0.45
            p2 = base + seg * 0.75
            out[f"{name}1_{s}"] = (tuple(base), tuple(p1))
            out[f"{name}2_{s}"] = (tuple(p1), tuple(p2))
            out[f"{name}3_{s}"] = (tuple(p2), tuple(tip))
            if name != "Thumb":
                knuckles.append(base)
        out[f"Hand_{s}"] = (tuple(wrist), tuple(np.mean(knuckles, 0)))
    return out


def build(body, warp_fn, name="BabaRogaRig"):
    # re-running the rig stage on a file that already has a rig: remove the old one first,
    # otherwise the new rig gets a ".001" name and the meshes bind to it while posing uses the old one
    for o in [o for o in bpy.data.objects if o.type == "ARMATURE" and o.name.startswith(name)]:
        data = o.data
        bpy.data.objects.remove(o)
        if data.users == 0:
            bpy.data.armatures.remove(data)
    for o in bpy.data.objects:
        if o.type == "MESH":
            for m in [m for m in o.modifiers if m.type == "ARMATURE"]:
                o.modifiers.remove(m)
            if o.parent and o.parent.type == "ARMATURE":
                mw = o.matrix_world.copy()
                o.parent = None
                o.matrix_world = mw
    joints = {k: (warp_fn([h])[0], warp_fn([t])[0]) for k, (h, t) in base_joints().items()}
    joints.update({k: (np.array(h), np.array(t)) for k, (h, t) in finger_chains(body, warp_fn).items()})
    order = ["Pelvis", "Spine", "Chest", "Neck", "Head", "Jaw"]
    for s in "LR":
        order += [f"Eye_{s}", f"Clavicle_{s}", f"UpperArm_{s}", f"Forearm_{s}", f"Hand_{s}"]
        for fn in FINGERS:
            order += [f"{fn}1_{s}", f"{fn}2_{s}", f"{fn}3_{s}"]
        order += [f"Thigh_{s}", f"Shin_{s}", f"Foot_{s}"]
    bones = []
    for b in order:
        h, t = joints[b]
        roll = 0.0
        bones.append((b, Vector(h), Vector(t), PARENT[b], roll, True))
    arm = L.build_armature(name, bones, rig_name=name)
    # consistent rolls: bones' local Z points forward/up so animation axes are predictable
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones:
        axis = Vector((0, -1, 0)) if abs(eb.vector.normalized().y) < 0.7 else Vector((0, 0, 1))
        eb.align_roll(axis)
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def skin_character(arm, body, base_co, extras):
    """Skin body + parts. extras: list of (obj, mode) where mode is 'rigid:<bone>', 'head_hair',
    'teeth', 'cloth', 'claws' or 'eye_auto'."""
    not_face = lambda n: n not in ("Jaw", "Eye_L", "Eye_R")
    L.skin_to_armature(body, arm, bone_filter=not_face, falloff=4.0, smooth_iters=6)
    face_override(body, base_co)
    for obj, mode in extras:
        if mode.startswith("rigid:"):
            L.skin_to_armature(obj, arm, rigid={"*": mode.split(":")[1]})
        elif mode == "head_hair":
            # Everything above the jaw line moves rigidly with the head, so the skull can never
            # swing through the hair; only the long ends below the chin blend towards neck/chest.
            L.skin_to_armature(obj, arm, bone_filter=lambda n: n in ("Head", "Neck", "Chest"), falloff=2.0,
                               smooth_iters=2)
            hb = arm.data.bones["Head"]
            chin_z = (arm.matrix_world @ hb.head_local).z - 0.02
            co = B.get_co(obj)
            rigid = W.smoothstep(chin_z - 0.10, chin_z, co[:, 2])
            vg = obj.vertex_groups
            head = vg.get("Head") or vg.new(name="Head")
            for v in obj.data.vertices:
                r = float(rigid[v.index])
                if r <= 0.001:
                    continue
                for g in v.groups:
                    g.weight *= (1 - r)
                head.add([v.index], r, "ADD")
        elif mode == "teeth":
            co = B.get_co(obj)
            mid = (co[:, 2].max() + co[:, 2].min()) / 2
            lower = obj.vertex_groups.new(name="_lower")
            lower.add([int(i) for i in np.nonzero(co[:, 2] < mid)[0]], 1.0, "REPLACE")
            L.skin_to_armature(obj, arm, rigid={"*": "Head", "_lower": "Jaw"})
            obj.vertex_groups.remove(obj.vertex_groups["_lower"])
        elif mode == "claws":
            L.skin_to_armature(obj, arm, bone_filter=lambda n: n[:-3] in FINGERS or n[:-2] in
                               {f + str(i) for f in FINGERS for i in (1, 2, 3)}, falloff=8.0, smooth_iters=0,
                               max_influences=1)
        elif mode == "cloth":
            L.skin_to_armature(obj, arm, bone_filter=lambda n: n not in ("Jaw", "Eye_L", "Eye_R", "Head") and
                               not any(n.startswith(f) for f in FINGERS), falloff=3.0, smooth_iters=6)


def pose_world(arm, bone, axis, degrees):
    """Rotate a pose bone about a world-space axis through its head (armature space == world here)."""
    from mathutils import Matrix
    pb = arm.pose.bones[bone]
    bpy.context.view_layer.update()
    head = pb.head.copy()
    R = Matrix.Translation(head) @ Matrix.Rotation(math.radians(degrees), 4, Vector(axis)) @ Matrix.Translation(-head)
    pb.matrix = R @ pb.matrix
    bpy.context.view_layer.update()


def aim(arm, bone, direction):
    """Swing a bone (about its head) so it points along a world-space direction."""
    d = Vector(direction).normalized()
    cur = bone_dir(arm, bone)
    q = cur.rotation_difference(d)
    axis, ang = q.to_axis_angle()
    if ang > 1e-4:
        pose_world(arm, bone, axis, math.degrees(ang))


def bone_dir(arm, bone):
    pb = arm.pose.bones[bone]
    return (pb.tail - pb.head).normalized()


def face_override(body, base_co):
    """Lower lip + chin follow the jaw; everything else on the head follows the head."""
    x, y, z = base_co[:, 0], base_co[:, 1], base_co[:, 2]
    mouth_z = 1.4695 + 0.25 * x ** 2 / 0.0006 * 0.001  # corners slightly higher
    head_region = W.smoothstep(1.405, 1.435, z)
    jaw_w = W.smoothstep(mouth_z + 0.0005, mouth_z - 0.004, z) * W.smoothstep(-0.02, -0.07, y) * \
        W.smoothstep(0.075, 0.05, np.abs(x)) * W.smoothstep(1.40, 1.43, z)
    # the inner mouth bag: lower half follows the jaw
    inner = (y > -0.14) & (y < -0.04) & (np.abs(x) < 0.03) & (z > 1.44) & (z < 1.50)
    jaw_w = np.where(inner, W.smoothstep(1.472, 1.466, z), jaw_w)
    vg = body.vertex_groups
    head = vg.get("Head") or vg.new(name="Head")
    jaw = vg.get("Jaw") or vg.new(name="Jaw")
    for v in body.data.vertices:
        i = v.index
        hr = float(head_region[i])
        if hr <= 0.001:
            continue
        # scale down existing weights by (1-hr) then add head/jaw
        for g in v.groups:
            g.weight *= (1 - hr)
        jw = float(jaw_w[i]) * hr
        head.add([i], hr - jw, "ADD")
        if jw > 0.001:
            jaw.add([i], jw, "REPLACE")
