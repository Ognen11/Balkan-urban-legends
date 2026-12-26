"""Keyframed walk cycles with planted feet, for the Baba Roga and Dancing Lady rigs.

    blender -b <rig.blend> --python tools/blender/walk_cycles.py -- <character> [save] [export=<clips.glb>]

save keeps the clips in the .blend; export writes a glb with the skeleton and its clips only.

character: baba (Walk, Run, DragWalk on BabaRogaRig) or lady (StreetWalk on DancingLadyRig).
Feet are placed with an analytic two-bone IK: during stance a foot slides back at exactly
the clip's ground speed, so the game can match playback speed to movement speed
(CLIP_SPEED printed below) and the feet do not skate. Heel strike pivots on the heel,
toe-off pivots on the ball. Models face -Y; each clip loops and is keyed on every frame.
"""
import bpy
import math
import sys
from mathutils import Matrix, Quaternion, Vector

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def ss(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


class Poser:
    def __init__(self, rig):
        self.rig = rig
        self.pb = rig.pose.bones
        self.bones = rig.data.bones
        for p in self.pb:
            p.rotation_mode = 'QUATERNION'

    def reset(self):
        for p in self.pb:
            p.rotation_quaternion = (1, 0, 0, 0)
            p.location = (0, 0, 0)
            p.scale = (1, 1, 1)
        self.update()

    def update(self):
        bpy.context.view_layer.update()

    def matrix(self, name):
        return self.pb[name].matrix.copy()

    def put(self, name, m):
        self.pb[name].matrix = m
        self.update()

    def rot(self, name, q, pivot=None):
        """Rotate a bone (armature space) about its head, or about pivot."""
        m = self.matrix(name)
        h = m.translation.copy() if pivot is None else Vector(pivot)
        self.put(name, Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h) @ m)

    def move(self, name, offset):
        m = self.matrix(name)
        m.translation += Vector(offset)
        self.put(name, m)

    def aim(self, name, target):
        m = self.matrix(name)
        d0 = (self.pb[name].tail - m.translation).normalized()
        d1 = (Vector(target) - m.translation).normalized()
        self.rot(name, d0.rotation_difference(d1))

    def leg(self, thigh, shin, foot, ankle, pitch, knee_dir):
        """Two-bone IK to put the ankle (foot head) at `ankle`; foot pitched about X from rest."""
        hip = self.matrix(thigh).translation
        l1 = self.bones[thigh].length
        l2 = (self.bones[foot].head_local - self.bones[shin].head_local).length
        d_vec = Vector(ankle) - hip
        reach = min(d_vec.length, l1 + l2 - 0.002)
        u = d_vec.normalized()
        a = (l1 * l1 - l2 * l2 + reach * reach) / (2 * reach)
        h = math.sqrt(max(0.0, l1 * l1 - a * a))
        kd = (knee_dir - u * knee_dir.dot(u)).normalized()
        knee = hip + u * a + kd * h
        self.aim(thigh, knee)
        self.aim(shin, hip + u * reach)
        loc = self.matrix(foot).translation
        rest = self.bones[foot].matrix_local.to_3x3()
        self.put(foot, Matrix.Translation(loc) @ (Quaternion(X, pitch).to_matrix() @ rest).to_4x4())
        return d_vec.length - reach   # >0 when the leg could not reach


    def staff_arm(self, tip, hand_y):
        """Right arm holding the staff: tip on `tip`, hand at depth hand_y. Rotates about X only."""
        hand_rest = self.bones['Hand_R'].matrix_local
        lever = hand_rest.translation - STAFF_TIP
        length = math.hypot(lever.y, lever.z)
        lean0 = math.atan2(-lever.y, lever.z)
        turn = Quaternion(X, math.asin(max(-0.9, min(0.9, (tip.y - hand_y) / length))) - lean0)
        hand = tip + turn @ lever
        shoulder = self.matrix('UpperArm_R').translation
        elbow0 = self.matrix('Forearm_R').translation
        l1, l2 = self.bones['UpperArm_R'].length, (hand_rest.translation - self.bones['Forearm_R'].head_local).length
        d = hand - shoulder
        reach = max(abs(l1 - l2) + 0.002, min(d.length, l1 + l2 - 0.002))
        u = d.normalized()
        a = (l1 * l1 - l2 * l2 + reach * reach) / (2 * reach)
        out = elbow0 - shoulder
        out = (out - u * out.dot(u)).normalized()
        self.aim('UpperArm_R', shoulder + u * a + out * math.sqrt(max(0.0, l1 * l1 - a * a)))
        fore = self.matrix('Forearm_R')
        d0 = (self.matrix('Hand_R').translation - fore.translation).normalized()
        self.rot('Forearm_R', d0.rotation_difference((shoulder + u * reach - fore.translation).normalized()))
        loc = self.matrix('Hand_R').translation
        self.put('Hand_R', Matrix.Translation(loc) @ (turn.to_matrix() @ hand_rest.to_3x3()).to_4x4())


class FootPath:
    """Ankle position and pitch over one cycle for a foot whose heel strikes at phase 0."""

    def __init__(self, bones, foot, x, stride, center_y, stance, lift, heel_pitch, toe_pitch,
                 ball_frac=0.72, drag=0.0):
        head, tail = bones[foot].head_local, bones[foot].tail_local
        self.az = head.z
        self.x = x
        self.heel = Vector((0, 0.035, -head.z))                       # heel below/behind ankle
        self.ball = Vector((0, (tail.y - head.y) * ball_frac, -head.z))
        self.front = center_y - stride / 2    # forward is -Y
        self.back = center_y + stride / 2
        self.stance, self.lift = stance, lift
        self.heel_pitch, self.toe_pitch = heel_pitch, toe_pitch   # heel_pitch < 0 lifts the toe
        self.drag = drag

    def _ground(self, p):
        return lerp(self.front, self.back, p / self.stance)

    def _pose_stance(self, p):
        y = self._ground(p)
        strike_end = 0.16 * self.stance
        off_start = 0.62 * self.stance
        if p < strike_end:
            pitch = self.heel_pitch * (1 - ss(0, strike_end, p))
            pivot = Vector((self.x, y, 0)) + Vector((0, self.heel.y, 0))
            return pivot - Quaternion(X, pitch) @ self.heel, pitch
        if p > off_start:
            pitch = self.toe_pitch * ss(off_start, self.stance, p) ** 1.3
            pivot = Vector((self.x, y, 0)) + Vector((0, self.ball.y, 0))
            return pivot - Quaternion(X, pitch) @ self.ball, pitch
        return Vector((self.x, y, self.az)), 0.0

    def at(self, p):
        p %= 1.0
        if p < self.stance:
            return self._pose_stance(p)
        s = (p - self.stance) / (1 - self.stance)
        a0, p0 = self._pose_stance(self.stance - 1e-6)
        a1, p1 = self._pose_stance(0.0)
        t = ss(0, 1, s)
        ankle = a0.lerp(a1, t)
        ankle.z += self.lift * math.sin(math.pi * min(1.0, s * 1.08)) ** 1.4 * (1 - self.drag)
        # the toe flexes up through the swing, then sets for the heel strike
        pitch = lerp(p0, p1, ss(0.0, 0.85, s)) - 0.25 * math.sin(math.pi * s) * (1 - self.drag)
        return ankle, pitch


def keyframe(poser, names, frame, location=()):
    for n in names:
        pb = poser.pb[n]
        pb.keyframe_insert('rotation_quaternion', frame=frame, group=n)
        if n in location:
            pb.keyframe_insert('location', frame=frame, group=n)


def fix_quaternion_signs(action):
    curves = {}
    for fc in action_fcurves(action):
        if fc.data_path.endswith('rotation_quaternion'):
            curves.setdefault(fc.data_path, [None] * 4)[fc.array_index] = fc
    for fcs in curves.values():
        if None in fcs:
            continue
        n = len(fcs[0].keyframe_points)
        prev = None
        for k in range(n):
            q = Vector([fc.keyframe_points[k].co[1] for fc in fcs])
            if prev is not None and q.dot(prev) < 0:
                q = -q
                for i, fc in enumerate(fcs):
                    fc.keyframe_points[k].co[1] = q[i]
            prev = q
        for fc in fcs:
            for kp in fc.keyframe_points:
                kp.interpolation = 'LINEAR'
            fc.update()


def action_fcurves(action):
    if hasattr(action, 'fcurves') and len(action.fcurves):
        return list(action.fcurves)
    out = []
    for layer in getattr(action, 'layers', []):
        for strip in layer.strips:
            for bag in strip.channelbags:
                out.extend(bag.fcurves)
    return out


def bake(rig, name, frames, pose_fn, keyed, located=(), feet=(), speed=0.0, loop=True):
    old = bpy.data.actions.get(name)
    if old:
        old.name = name + '_previous'
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create()
    rig.animation_data.action = act
    if hasattr(rig.animation_data, 'action_slot') and rig.animation_data.action_slot is None:
        slots = getattr(act, 'slots', None)
        if slots is not None and len(slots):
            rig.animation_data.action_slot = slots[0]
    # a rig left in rest position ignores every key, both here and in the glTF export
    rig.data.pose_position = 'POSE'
    poser = Poser(rig)
    worst = 0.0
    for f in range(frames + 1):
        poser.reset()
        worst = max(worst, pose_fn(poser, (f % frames if loop else f) / frames) or 0.0)
        keyframe(poser, keyed, f + 1, located)
    fix_quaternion_signs(act)
    act.frame_range = (1, frames + 1)
    if hasattr(act, 'use_frame_range'):
        act.use_frame_range = True
    poser.reset()
    if old:
        bpy.data.actions.remove(old)
    # play it back: a flat, planted foot must travel back at the clip speed
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    slip, lowest = 0.0, 9.0
    for bone, path, offset in feet:
        track = []
        for f in range(frames):
            scene.frame_set(f + 1)
            track.append(rig.pose.bones[bone].matrix.translation.copy())
        for f in range(frames - 1):
            p0, p1 = (f / frames - offset) % 1, ((f + 1) / frames - offset) % 1
            if 0.17 * path.stance < p0 < p1 < 0.61 * path.stance:
                slip = max(slip, abs((track[f + 1].y - track[f].y) * fps - speed))
        lowest = min(lowest, max(t.z for t in track) - min(t.z for t in track))
    print(f'CLIP {name}: {frames} frames, worst leg overreach {worst * 100:.1f} cm, '
          f'planted-foot slip {slip * 100:.1f} cm/s, foot lift {lowest * 100:.1f} cm')
    return act


# --------------------------------------------------------------------------- Baba Roga

STAFF_TIP = Vector((-0.043, -0.560, 0.0))
BABA_KEYED = ['Pelvis', 'Spine', 'Neck', 'Clavicle_L', 'UpperArm_L', 'Forearm_L', 'Hand_L',
              'UpperArm_R', 'Forearm_R', 'Hand_R', 'Thigh_L', 'Shin_L', 'Foot_L', 'Thigh_R', 'Shin_R', 'Foot_R']


def baba_clip(rig, fps, cycle, speed, stance, lift, bob, sway, yaw, hunch, arm, limp=0.0,
              drop=0.0, lurch=0.0):
    bones = rig.data.bones
    frames = round(cycle * fps)
    cycle = frames / fps
    feet = {}
    for side, s in (('L', 1), ('R', -1)):
        head = bones['Foot_' + side].head_local
        # the bad leg is on the ground for less time, but always moves at ground speed
        grounded = stance * (1 - limp * 0.22 * (side == 'R'))
        feet[side] = FootPath(bones, 'Foot_' + side, head.x * 1.12, speed * cycle * grounded,
                              head.y - 0.03, grounded, lift * (1 - limp * 0.8 * (side == 'R')),
                              -0.22, 0.55 * (1 - limp * 0.5 * (side == 'R')), ball_frac=0.55,
                              drag=limp * (side == 'R'))

    def pose(P, p):
        w = 2 * math.pi * p
        # hips: low on each heel strike, high over the planted foot, lurch toward it
        z = -drop - bob * math.cos(4 * math.pi * (p - 0.06)) - limp * 0.035 * max(0, math.sin(w - 2.4))
        x = sway * math.sin(w - 0.35)
        P.move('Pelvis', (x, 0, z))
        P.rot('Pelvis', Quaternion(Z, -yaw * math.cos(w)) @ Quaternion(Y, -0.06 * math.sin(w - 0.3) - lurch * math.sin(w)))
        P.rot('Spine', Quaternion(X, hunch + 0.05 * math.cos(4 * math.pi * (p - 0.12))) @
              Quaternion(Z, yaw * 0.8 * math.cos(w)) @ Quaternion(Y, 0.05 * math.sin(w - 0.3) + lurch * 0.7 * math.sin(w)))
        P.rot('Neck', Quaternion(X, -hunch * 0.6 - 0.04 * math.cos(4 * math.pi * (p - 0.18))))
        # the free (left) arm swings against the left leg
        P.rot('Clavicle_L', Quaternion(X, 0.08 * arm * math.cos(w)))
        P.rot('UpperArm_L', Quaternion(X, arm * math.cos(w) + 0.05) @ Quaternion(Y, 0.10))
        P.rot('Forearm_L', Quaternion(X, -0.25 - 0.25 * arm * max(0.0, -math.cos(w))))
        P.rot('Hand_L', Quaternion(X, 0.25 * arm * math.sin(w - 0.6)))
        # the staff lands with the opposite (left) foot, stays planted, then swings forward
        half = speed * cycle * stance / 2
        if p < stance:
            tip = Vector((0, lerp(-half, half, p / stance), 0))
        else:
            q = (p - stance) / (1 - stance)
            tip = Vector((0, lerp(half, -half, ss(0, 1, q)), 0.07 * math.sin(math.pi * q)))
        tip += STAFF_TIP + Vector((0, 0.05, 0))
        P.staff_arm(tip, -0.45 + 0.25 * (tip.y - STAFF_TIP.y - 0.05))
        worst = 0.0
        for side, offset in (('L', 0.0), ('R', 0.5)):
            ankle, pitch = feet[side].at(p - offset)
            worst = max(worst, P.leg('Thigh_' + side, 'Shin_' + side, 'Foot_' + side, ankle, pitch,
                                     Vector((0, -1, 0.15))))
        return worst

    act = bake(rig, CLIP, frames, pose, BABA_KEYED, located=('Pelvis',), speed=speed,
               feet=[('Foot_L', feet['L'], 0.0), ('Foot_R', feet['R'], 0.5)])
    return act, speed


# --------------------------------------------------------------------------- Dancing Lady

LADY_KEYED = ['Root', 'Pelvis', 'Spine', 'Chest', 'Neck', 'Head', 'HairBack', 'HairFront.L', 'HairFront.R',
              'Clavicle.L', 'UpperArm.L', 'Forearm.L', 'Hand.L', 'Clavicle.R', 'UpperArm.R', 'Forearm.R',
              'Hand.R', 'Thigh.L', 'Shin.L', 'Foot.L', 'Thigh.R', 'Shin.R', 'Foot.R', 'Skirt.L', 'Skirt.R']


def lady_clip(rig, fps, cycle, speed, stance):
    bones = rig.data.bones
    frames = round(cycle * fps)
    cycle = frames / fps
    stride = speed * cycle * stance
    feet = {}
    for side in 'LR':
        head = bones['Foot.' + side].head_local
        # she places one foot almost in front of the other, like a slow procession
        feet[side] = FootPath(bones, 'Foot.' + side, head.x * 0.75, stride, head.y - 0.04, stance,
                              0.06, -0.16, 0.50)

    def pose(P, p):
        w = 2 * math.pi * p
        P.move('Pelvis', (0.028 * math.sin(w - 0.4), 0.0, -0.058 - 0.015 * math.cos(4 * math.pi * (p - 0.07))))
        P.rot('Pelvis', Quaternion(Z, 0.10 * -math.cos(w)) @ Quaternion(Y, -0.045 * math.sin(w - 0.3)))
        P.rot('Spine', Quaternion(X, 0.05) @ Quaternion(Z, 0.05 * math.cos(w)) @ Quaternion(Y, 0.03 * math.sin(w - 0.3)))
        P.rot('Chest', Quaternion(X, 0.07) @ Quaternion(Z, 0.04 * math.cos(w)))
        # head hangs a little forward and to one side, and stays level while the body rolls
        P.rot('Neck', Quaternion(X, 0.10) @ Quaternion(Y, 0.08 + 0.025 * math.sin(w - 0.3)))
        P.rot('Head', Quaternion(X, 0.08 - 0.02 * math.cos(4 * math.pi * (p - 0.15))) @ Quaternion(Z, -0.05 * math.cos(w)))
        P.rot('HairBack', Quaternion(X, -0.06 + 0.05 * math.cos(4 * math.pi * (p - 0.22))))
        for side, s in (('L', 1), ('R', -1)):
            P.rot('HairFront.' + side, Quaternion(X, -0.04 + 0.04 * math.cos(4 * math.pi * (p - 0.25))))
        # arms hang heavy and barely swing
        for side, s, ph in (('L', 1, 0.0), ('R', -1, math.pi)):
            swing = 0.14 * math.cos(w + ph)
            P.rot('Clavicle.' + side, Quaternion(Z, s * 0.05) @ Quaternion(X, 0.03))
            P.rot('UpperArm.' + side, Quaternion(X, swing + 0.06) @ Quaternion(Y, -s * 0.07))
            P.rot('Forearm.' + side, Quaternion(X, -0.12 - 0.12 * max(0.0, -math.cos(w + ph))))
            P.rot('Hand.' + side, Quaternion(X, 0.18 * math.sin(w + ph - 0.7) + 0.05))
        worst = 0.0
        for side, offset in (('L', 0.0), ('R', 0.5)):
            ankle, pitch = feet[side].at(p - offset)
            worst = max(worst, P.leg('Thigh.' + side, 'Shin.' + side, 'Foot.' + side, ankle, pitch,
                                     Vector((0, -1, 0))))
            # the skirt follows the whole leg: it must reach the calf, or the cut calf shows below the hem
            knee, foot = P.matrix('Shin.' + side).translation, P.matrix('Foot.' + side).translation
            P.aim('Skirt.' + side, knee.lerp(foot, 0.72))
        return worst

    act = bake(rig, CLIP, frames, pose, LADY_KEYED, located=('Pelvis',), speed=speed,
               feet=[('Foot.L', feet['L'], 0.0), ('Foot.R', feet['R'], 0.5)])
    return act, speed


# --------------------------------------------------------------------------- main

if __name__ == '__main__':
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    who = argv[0] if argv else 'baba'
    bpy.context.scene.render.fps = 60
    hidden = [o for o in bpy.data.objects if o.type == 'MESH' and not o.hide_viewport]
    for o in hidden:      # nothing here needs the skin, and evaluating it is slow
        o.hide_viewport = True
    fps = bpy.context.scene.render.fps / bpy.context.scene.render.fps_base
    if who == 'baba':
        rig = bpy.data.objects['BabaRogaRig']
        CLIP = 'Walk'
        _, v = baba_clip(rig, fps, 0.84, 1.5, 0.6, 0.085, 0.028, 0.045, 0.14, 0.04, 0.32, drop=0.035)
        print(f'CLIP_SPEED Walk {v}')
        CLIP = 'Run'
        _, v = baba_clip(rig, fps, 0.56, 3.6, 0.42, 0.16, 0.05, 0.035, 0.18, 0.14, 0.55, drop=0.09)
        print(f'CLIP_SPEED Run {v}')
        CLIP = 'DragWalk'
        _, v = baba_clip(rig, fps, 1.12, 1.3, 0.62, 0.08, 0.03, 0.06, 0.12, 0.10, 0.22, limp=0.75,
                         drop=0.08, lurch=0.07)
        print(f'CLIP_SPEED DragWalk {v}')
    else:
        rig = bpy.data.objects['DancingLadyRig']
        CLIP = 'StreetWalk'
        _, v = lady_clip(rig, fps, 1.05, 1.2, 0.58)
        print(f'CLIP_SPEED StreetWalk {v}')
        rig.animation_data.action = bpy.data.actions['SerbianDance']
    for o in hidden:
        o.hide_viewport = False
    for arg in argv:
        if arg.startswith('export='):
            bpy.ops.object.select_all(action='DESELECT')
            rig.hide_set(False)
            rig.select_set(True)
            bpy.context.view_layer.objects.active = rig
            for extra in [a for a in bpy.data.actions if who == 'baba' and a.name not in ('Walk', 'Run', 'DragWalk')]:
                bpy.data.actions.remove(extra)
            bpy.ops.export_scene.gltf(
                filepath=arg[7:], use_selection=True, export_format='GLB', export_yup=True,
                export_animations=True, export_animation_mode='ACTIONS', export_force_sampling=True,
                export_frame_range=False, export_anim_slide_to_zero=True,
                export_optimize_animation_size=False)
            print('EXPORTED', arg[7:])
    if 'save' in argv:
        bpy.ops.wm.save_mainfile()
        print('SAVED', bpy.data.filepath)
