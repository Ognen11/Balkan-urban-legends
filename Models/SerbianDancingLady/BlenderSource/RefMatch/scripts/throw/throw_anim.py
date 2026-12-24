# Cinematic RoofThrow for the Dancing Lady (stage6_mcp.blend rig "DancingLadyRig").
# blender -b data/stage6_mcp.blend --python scripts/throw/throw_anim.py -- [--save] [--export OUT.glb]
#
# Beats (seconds, 60 fps, clip length 4.2 s; the game cuts to the hospital roof at 0.35):
#   0.00-0.35  lunge and clamp onto the player in the street
#   0.35-0.85  hoist: she yanks the player up past her face, overshoots, settles
#   0.85-2.00  savour: pulls the player to her grin, slow head tilts, jaw creeps open
#   2.00-2.58  wind-up: coils back, twists over her right shoulder, sinks, a held beat
#   2.58-2.76  shove: explosive drive forward and up, step onto the front foot (release 2.76)
#   2.76-4.20  follow-through: arms stay out, she overbalances at the ledge and leans over,
#              head drops to watch the fall, then cocks sideways
# Body is FK with deltas in rest-armature axes (+X pitch = bend forward, Z yaw, Y roll);
# hands and feet are IK targets. Everything is baked to plain FK keys on every frame.
import bpy, math, sys
from mathutils import Vector, Quaternion, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
FPS = 60
LENGTH = 4.2
N = int(round(LENGTH * FPS)) + 1
RELEASE = 2.76

rig = bpy.data.objects["DancingLadyRig"]
arm = rig.data
scene = bpy.context.scene
scene.render.fps = FPS
bones = arm.bones
REST = {b.name: b.matrix_local.to_quaternion() for b in bones}


# ---------------------------------------------------------------- easing / tracks
def ease(kind, t):
    t = min(1.0, max(0.0, t))
    if kind == "smooth":
        return t * t * t * (t * (6 * t - 15) + 10)
    if kind == "in":
        return t * t * t
    if kind == "out":
        return 1 - (1 - t) ** 3
    if kind == "snap":       # violent start, hard stop
        return 1 - (1 - t) ** 5
    if kind == "back":       # overshoot then settle
        c = 1.9
        return 1 + (c + 1) * (t - 1) ** 3 + c * (t - 1) ** 2
    if kind == "linear":
        return t
    raise ValueError(kind)


def track(keys):
    """keys: [(time, value, ease_into_this_key)], value float or tuple."""
    def f(time):
        if time <= keys[0][0]:
            return _v(keys[0][1])
        for (t0, v0, _), (t1, v1, k) in zip(keys, keys[1:]):
            if time <= t1:
                e = ease(k, (time - t0) / (t1 - t0))
                a, b = _v(v0), _v(v1)
                return a + (b - a) * e
        return _v(keys[-1][1])
    return f


def _v(x):
    return Vector(x) if isinstance(x, tuple) else float(x)


S, O, I, SN, B, L = "smooth", "out", "in", "snap", "back", "linear"

pelvis_off = track([
    (0.00, (0, -0.05, -0.05), S), (0.35, (0, -0.06, -0.06), S),
    (0.55, (0, 0.04, -0.10), O), (0.85, (0, 0.02, -0.03), B), (1.10, (0, 0.0, -0.035), S),
    (1.55, (0, -0.04, -0.045), S), (1.95, (0, -0.02, -0.035), S),
    (2.45, (0.05, 0.10, -0.12), S), (2.58, (0.05, 0.11, -0.125), S),
    (2.76, (-0.02, -0.11, -0.02), SN), (3.05, (-0.02, -0.13, -0.07), O),
    (3.60, (-0.01, -0.12, -0.09), S), (4.20, (0, -0.12, -0.09), S)])
pelvis_rot = track([  # pitch, roll, yaw (deg)
    (0.00, (12, 0, 0), S), (0.35, (10, 0, 0), S), (0.55, (0, 0, 0), O),
    (0.85, (-6, 0, 0), B), (1.10, (-3, 0, 0), S), (1.55, (4, 0, 0), S), (1.95, (2, 0, 0), S),
    (2.45, (-10, -3, -14), S), (2.58, (-11, -3, -15), S),
    (2.76, (18, 2, 6), SN), (3.05, (24, 0, 3), O), (3.60, (26, 0, 0), S), (4.20, (25, 0, 0), S)])
spine_rot = track([
    (0.00, (8, 0, 0), S), (0.35, (6, 0, 0), S), (0.55, (-4, 0, 0), O), (0.85, (-10, 0, 0), B),
    (1.10, (-6, 0, 0), S), (1.55, (6, -4, 0), S), (1.95, (4, 3, 0), S),
    (2.45, (-12, -6, -16), S), (2.58, (-13, -7, -18), S),
    (2.76, (16, 2, 6), SN), (3.05, (22, 0, 4), O), (3.60, (22, 0, 0), S), (4.20, (21, 0, 0), S)])
head_rot = track([  # whole neck+head (neck takes 40 %)
    (0.00, (0, 0, 0), S), (0.35, (-5, 0, 0), S), (0.55, (-12, 0, 0), O), (0.85, (-14, 0, 0), S),
    (1.10, (-10, 12, 0), S), (1.55, (-6, -18, 0), S), (1.95, (-8, 10, 0), S), (2.20, (-4, 0, 0), S),
    (2.45, (-10, -6, -8), S), (2.58, (-11, -6, -8), S),
    (2.76, (-8, 0, 0), SN), (2.95, (10, 0, 0), O), (3.30, (38, 0, 0), O),
    (3.80, (40, 22, 0), S), (4.20, (40, 24, 0), S)])
jaw = track([
    (0.00, 6, S), (0.50, 0, S), (0.90, 10, S), (1.55, 18, S), (1.95, 22, S), (2.45, 8, S),
    (2.58, 6, S), (2.76, 28, SN), (3.10, 30, S), (3.60, 24, S), (4.20, 22, S)])
grin = track([(0.00, 0.0, S), (0.48, 0.0, S), (0.95, 1.0, S), (4.20, 1.0, S)])
grip = track([
    (0.00, (0, -0.45, 1.12), S), (0.30, (0, -0.50, 1.18), O), (0.35, (0, -0.50, 1.18), S),
    (0.62, (0, -0.40, 1.58), O), (0.85, (0, -0.42, 1.47), S), (1.10, (0, -0.42, 1.49), S),
    (1.55, (0, -0.33, 1.52), S), (1.95, (0.03, -0.36, 1.50), S),
    (2.45, (-0.32, -0.18, 1.62), S), (2.58, (-0.33, -0.17, 1.63), S),
    (2.76, (0.0, -0.98, 1.78), SN), (2.90, (0.02, -1.02, 1.84), O),
    (3.40, (0.02, -0.80, 1.35), S), (4.20, (0.02, -0.62, 1.05), S)])
grip_half = track([(0.00, 0.24, S), (0.30, 0.17, O), (2.76, 0.15, S), (2.86, 0.21, O),
                   (3.40, 0.24, S), (4.20, 0.26, S)])
foot_l = track([(0.00, (0.13, 0.03, 0.109), S), (2.76, (0.13, 0.03, 0.109), S),
                (2.90, (0.13, 0.06, 0.14), O), (3.20, (0.13, 0.03, 0.109), S)])
foot_r = track([(0.00, (-0.13, 0.03, 0.109), S), (2.58, (-0.13, 0.03, 0.109), S),
                (2.67, (-0.12, -0.05, 0.16), O), (2.80, (-0.12, -0.13, 0.109), I)])
hair_back = track([(0.00, 0, S), (0.62, 14, O), (0.90, -6, S), (1.20, 0, S), (2.45, -8, S),
                   (2.76, 24, SN), (2.98, -20, O), (3.40, -30, S), (4.20, -34, S)])
skirt_r = track([(0.00, 0, S), (2.58, 0, S), (2.67, -16, O), (2.85, -14, S), (3.40, -12, S)])
skirt_l = track([(0.00, 0, S), (2.76, 0, S), (3.00, 8, O), (3.60, 4, S)])


def tremble(time, amount, freq=7.0):
    return Vector((math.sin(time * freq * 6.1), math.sin(time * freq * 4.7 + 1.3),
                   math.sin(time * freq * 5.3 + 2.1))) * amount


def pose_at(time):
    """Returns (fk quats, locations, ik targets) for one moment."""
    q, loc = {}, {}

    def rot(pitch, roll, yaw):
        return (Quaternion((0, 0, 1), math.radians(yaw)) @ Quaternion((1, 0, 0), math.radians(pitch))
                @ Quaternion((0, 1, 0), math.radians(roll)))

    def set_fk(name, Q):
        R = REST[name]
        q[name] = R.inverted() @ Q @ R

    # A held, trembling beat at the top of the wind-up sells the anticipation.
    shiver = tremble(time, 0.006) * (ease("smooth", (time - 2.40) / 0.08) * (1 - ease("smooth", (time - 2.58) / 0.03)))
    p = pelvis_off(time) + shiver
    loc["Pelvis"] = REST["Pelvis"].inverted() @ p
    set_fk("Pelvis", rot(*pelvis_rot(time)))
    sp = spine_rot(time)
    set_fk("Spine", rot(*sp))
    set_fk("Chest", rot(*(sp * 0.7)))
    hd = head_rot(time)
    set_fk("Neck", rot(*(hd * 0.4)))
    set_fk("Head", rot(*(hd * 0.6)))
    set_fk("Jaw", Quaternion((1, 0, 0), math.radians(jaw(time))))
    hb = hair_back(time)
    set_fk("HairBack", Quaternion((1, 0, 0), math.radians(hb)))
    for side, sign in (("L", 1), ("R", -1)):
        set_fk("HairFront." + side, Quaternion((1, 0, 0), math.radians(hb * 0.5)))
        cheek = "Cheek." + side
        loc[cheek] = REST[cheek].inverted() @ (Vector((sign * 0.033, -0.010, 0.022)) * grin(time))
    set_fk("Skirt.R", Quaternion((1, 0, 0), math.radians(skirt_r(time))))
    set_fk("Skirt.L", Quaternion((1, 0, 0), math.radians(skirt_l(time))))
    g = grip(time) + tremble(time, 0.004, 9.0) * (1 - ease("smooth", (time - 2.6) / 0.1))
    half = grip_half(time)
    targets = {"Hand.L": g + Vector((half, 0, 0)), "Hand.R": g - Vector((half, 0, 0)),
               "Foot.L": foot_l(time), "Foot.R": foot_r(time)}
    return q, loc, targets


# ---------------------------------------------------------------- IK setup
rig.animation_data_create()
old_action = bpy.data.actions.get("RoofThrow")
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)
    pb.scale = (1, 1, 1)

helpers = []


def empty(name, at):
    e = bpy.data.objects.new(name, None)
    scene.collection.objects.link(e)
    e.location = at
    helpers.append(e)
    return e


IK = {}
for side, sign in (("L", 1), ("R", -1)):
    tgt = empty("IK_Hand." + side, (0, 0, 0))
    pole = empty("Pole_Arm." + side, (sign * 0.9, 0.25, 0.85))
    c = rig.pose.bones["Forearm." + side].constraints.new("IK")
    c.target, c.pole_target, c.chain_count = tgt, pole, 2
    IK["Hand." + side] = (tgt, c, "Forearm." + side, pole)
    tgt = empty("IK_Foot." + side, (0, 0, 0))
    pole = empty("Pole_Leg." + side, (sign * 0.12, -1.2, 0.55))
    c = rig.pose.bones["Shin." + side].constraints.new("IK")
    c.target, c.pole_target, c.chain_count = tgt, pole, 2
    IK["Foot." + side] = (tgt, c, "Shin." + side, pole)
    # Feet stay flat on the roof whatever the leg does.
    flat = empty("Flat_Foot." + side, (0, 0, 0))
    flat.rotation_mode = "QUATERNION"
    flat.rotation_quaternion = REST["Foot." + side]
    fr = rig.pose.bones["Foot." + side].constraints.new("COPY_ROTATION")
    fr.target = flat


def apply(time):
    q, loc, targets = pose_at(time)
    for pb in rig.pose.bones:
        pb.rotation_quaternion = q.get(pb.name, Quaternion())
        pb.location = loc.get(pb.name, Vector())
    for key, (tgt, *_rest) in IK.items():
        tgt.location = targets[key]
    bpy.context.view_layer.update()


# Pick the pole angle that puts each elbow/knee nearest its pole.
apply(2.5)
for key, (tgt, c, ik_bone, pole) in IK.items():
    best = None
    for deg in range(-180, 180, 15):
        c.pole_angle = math.radians(deg)
        bpy.context.view_layer.update()
        joint = rig.pose.bones[ik_bone].head
        d = (joint - pole.location).length
        if best is None or d < best[0]:
            best = (d, deg)
    c.pole_angle = math.radians(best[1])
    print("POLE", key, best[1])

# ---------------------------------------------------------------- bake
names = [pb.name for pb in rig.pose.bones]
baked = {n: ([], []) for n in names}
report = []
for f in range(N):
    t = f / FPS
    apply(t)
    for pb in rig.pose.bones:
        m = rig.convert_space(pose_bone=pb, matrix=pb.matrix, from_space="POSE", to_space="LOCAL")
        lo, ro, _ = m.decompose()
        baked[pb.name][0].append(lo)
        baked[pb.name][1].append(ro)
    if f % 15 == 0 or abs(t - RELEASE) < 0.5 / FPS:
        hl = rig.pose.bones["Hand.L"].head
        hr = rig.pose.bones["Hand.R"].head
        mouth = rig.pose.bones["Head"].matrix @ (REST["Head"].to_matrix().to_4x4().inverted() @ Vector((0, -0.09, 1.50 - 1.478)))
        report.append((round(t, 3), tuple(round(x, 3) for x in (hl + hr) / 2),
                       round((hl - hr).length, 3),
                       tuple(round(x, 3) for x in rig.pose.bones["Shin.L"].head),
                       tuple(round(x, 3) for x in rig.pose.bones["Forearm.L"].head)))
for r in report:
    print("FRAME t=%s hands=%s spread=%s kneeL=%s elbowL=%s" % r)

# Remove helpers and constraints.
for pb in rig.pose.bones:
    for c in list(pb.constraints):
        pb.constraints.remove(c)
for e in helpers:
    bpy.data.objects.remove(e, do_unlink=True)

if old_action:
    old_action.name = "RoofThrow_Old"
act = bpy.data.actions.new("RoofThrow")
rig.animation_data.action = act
for pb in rig.pose.bones:
    pb.location = (0, 0, 0)
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.keyframe_insert("location", frame=1)
    pb.keyframe_insert("rotation_quaternion", frame=1)
    pb.keyframe_insert("scale", frame=1)


def fcurve(path, index):
    if hasattr(act, "fcurve_ensure_for_datablock"):
        return act.fcurve_ensure_for_datablock(rig, path, index=index)
    return act.fcurves.find(path, index=index) or act.fcurves.new(path, index=index)


for n in names:
    locs, rots = baked[n]
    # keep quaternions in one hemisphere
    for i in range(1, len(rots)):
        if rots[i].dot(rots[i - 1]) < 0:
            rots[i] = -rots[i]
    for path, seq, size in (("location", locs, 3), ("rotation_quaternion", rots, 4)):
        for i in range(size):
            fc = fcurve('pose.bones["%s"].%s' % (n, path), i)
            fc.keyframe_points.clear()
            fc.keyframe_points.add(N)
            co = []
            for fidx, v in enumerate(seq):
                co += [fidx + 1, v[i]]
            fc.keyframe_points.foreach_set("co", co)
            for kp in fc.keyframe_points:
                kp.interpolation = "LINEAR"
            fc.update()
act.use_frame_range = True
act.frame_start, act.frame_end = 1, N
act.use_fake_user = True
if old_action:
    bpy.data.actions.remove(old_action)
print("ACTION", act.name, act.frame_range[:], "frames", N)

if "--save" in argv:
    bpy.ops.wm.save_mainfile()
    print("SAVED", bpy.data.filepath)

if "--export" in argv:
    out = argv[argv.index("--export") + 1]
    src = open(bpy.path.abspath("//../scripts/export_game.py"), encoding="utf-8").read()
    src = src.replace('OUT = MODEL / "serbian_dancing_lady_animated.glb"', "OUT = Path(%r)" % out)
    src = src.replace("Path(__file__).with_name(\"glb_hair_mask.py\")",
                      "Path(%r)" % bpy.path.abspath("//../scripts/glb_hair_mask.py"))
    exec(compile(src, "export_game.py", "exec"), {"__name__": "__main__", "__file__": "export_game.py"})
