"""Animate the rigged Karakundzula and export the game model.

    blender -b <Karakundzula_Rigged.blend> --python tools/blender/karakundzula_clips.py -- <Karakundzula.glb>

Idle, Walk and Run stand on the ground. Leap ends where Ride begins. Ride is posed round a player whose feet
are at the origin and who faces the way the model faces, so the game can put the model at the player's feet.
Sit and Death belong to the fourth chair of the Christmas table. Dangle, Shove and Dig are how it buries someone alive.
"""
import bpy
import math
import os
import sys
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from walk_cycles import X, Y, Z, FootPath, Poser, bake, lerp, ss  # noqa: E402

out = sys.argv[sys.argv.index('--') + 1]
FPS = 60
EYE = Vector((0, -.14, 1.505))  # the player's camera, from player.tscn
SIDES = (('_R', -1), ('_L', 1))
FINGERS = ('Index', 'Middle', 'Ring', 'Pinky')

bpy.context.scene.render.fps = FPS
rig = bpy.data.objects['KarakundzulaRig']
rig.animation_data_clear()
for action in list(bpy.data.actions):
    bpy.data.actions.remove(action)
meshes = [o for o in rig.children if o.type == 'MESH']
for o in meshes:
    o.hide_viewport = True  # evaluating the skin on every bone change is slow
bones = rig.data.bones
KEYED = [b.name for b in bones if b.name != 'Root']


def frame(along, normal):
    """Rotation matrix whose axes are the hand's: along the fingers, out of the palm, and across."""
    d = Vector(along).normalized()
    n = Vector(normal)
    n = (n - d * n.dot(d)).normalized()
    a = d.cross(n)
    return Matrix((d, n, a)).transposed()


HAND_REST = {'_R': frame((0, -.22, -1), (.4, 1, 0)), '_L': frame((0, -.22, -1), (-.4, 1, 0))}


def arm(P, side, wrist, pole, along=None, palm=None):
    """Put the wrist at `wrist`, elbow towards `pole`; point the hand along `along` with its palm facing `palm`."""
    upper, fore, hand = 'UpperArm' + side, 'Forearm' + side, 'Hand' + side
    shoulder = P.matrix(upper).translation
    l1, l2 = bones[upper].length, bones[fore].length
    d = Vector(wrist) - shoulder
    reach = max(abs(l1 - l2) + .002, min(d.length, l1 + l2 - .002))
    u = d.normalized()
    a = (l1 * l1 - l2 * l2 + reach * reach) / (2 * reach)
    pole = Vector(pole)
    pole = (pole - u * pole.dot(u)).normalized()
    P.aim(upper, shoulder + u * a + pole * math.sqrt(max(0, l1 * l1 - a * a)))
    P.aim(fore, shoulder + u * reach)
    if along:
        turn = frame(along, palm) @ HAND_REST[side].inverted()
        at = P.matrix(hand).translation
        P.put(hand, Matrix.Translation(at) @ (turn @ bones[hand].matrix_local.to_3x3()).to_4x4())
    return d.length - reach


def curl(P, side, amounts, thumb=0.0):
    """Bend each finger towards the palm, by the same angle at its three joints."""
    m = P.matrix('Hand' + side).to_3x3() @ bones['Hand' + side].matrix_local.to_3x3().inverted() @ HAND_REST[side]
    across = m.col[2]
    for finger, amount in zip(FINGERS, amounts):
        for joint in '123':
            P.rot(finger + joint + side, Quaternion(across, amount))
    for joint in '123':
        P.rot('Thumb' + joint + side, Quaternion(across, thumb))


def body(P, drop=0.0, back=0.0, lean=0.0, spine=0.0, head=0.0, yaw=0.0, roll=0.0, sway=0.0):
    """Hunch: lean tips the pelvis forward, spine rounds the back, head looks back up."""
    P.move('Hips', (sway, back, -drop))
    P.rot('Hips', Quaternion(Z, yaw) @ Quaternion(Y, roll) @ Quaternion(X, lean))
    P.rot('Spine', Quaternion(Z, -yaw) @ Quaternion(X, spine * .5))
    P.rot('Chest', Quaternion(Z, -yaw) @ Quaternion(X, spine * .5))
    P.rot('Neck', Quaternion(X, head * .5))
    P.rot('Head', Quaternion(Z, yaw) @ Quaternion(X, head * .5))


def hang(P, side, s, swing, spread=.12, bend=.35):
    """Heavy arms held away from the body, claws half open."""
    P.rot('UpperArm' + side, Quaternion(X, swing) @ Quaternion(Y, -s * spread))
    P.rot('Forearm' + side, Quaternion(X, -bend))
    curl(P, side, (.10, .14, .16, .2), .1)


def stand(P, side, s, x=.21, y=.02, pitch=0.0, lift=0.0):
    rest = bones['Foot' + side].head_local
    P.leg('Thigh' + side, 'Shin' + side, 'Foot' + side, Vector((s * x, rest.y + y, rest.z + lift)), pitch,
          Vector((s * .25, -1, 0)))


def gait(name, cycle, speed, stance, lift, drop, lean, spine, head, bob, sway, yaw, arms, bend):
    stride = speed * cycle * stance
    feet = {side: FootPath(bones, 'Foot' + side, s * .17, stride, .03, stance, lift, -.22, .55) for side, s in SIDES}

    def pose(P, p):
        w = 2 * math.pi * p
        body(P, drop + bob * math.cos(2 * w), 0, lean, spine, head, yaw * math.cos(w), 0, sway * math.sin(w))
        for side, s in SIDES:
            hang(P, side, s, -.1 + s * arms * math.cos(w), bend=bend)
        return max(P.leg('Thigh' + side, 'Shin' + side, 'Foot' + side,
                         *feet[side].at(p - (0 if s > 0 else .5)), Vector((s * .2, -1, 0))) for side, s in SIDES)

    bake(rig, name, round(cycle * FPS), pose, KEYED, ('Hips',),
         [('Foot_L', feet['_L'], 0), ('Foot_R', feet['_R'], .5)], speed)
    print('CLIP_SPEED', name, speed)


def idle(P, p):
    breath = math.sin(2 * math.pi * p)
    body(P, .07 + .008 * breath, 0, .16, .34 + .03 * breath, -.42, .02 * math.sin(2 * math.pi * p + 1))
    for side, s in SIDES:
        hang(P, side, s, -.22 + .02 * breath, .16 + .02 * breath)
        stand(P, side, s)


def ride(P, p, settle=1.0):
    """Clamped on the player's back. settle < 1 is still landing."""
    w = 2 * math.pi * p
    breath, shift = math.sin(2 * w), math.sin(w)
    body(P, -.13 + .012 * breath, .36, .30, .42 + .03 * breath, -.30, .03 * shift, .05 * shift)
    P.rot('Head', Quaternion(Y, .16 + .07 * shift))
    worst = 0
    for side, s in SIDES:
        # wrists by the temples, fingers wrapped round in front of the eyes, one hand higher than the other
        creep = .012 * math.sin(w + s)
        wrist = EYE + Vector((s * (.235 + .1 * (1 - settle)), .0, -.05 + s * .035 + creep))
        worst = max(worst, arm(P, side, wrist, (s, .1, -.8), (-s * .42, -1, .22 + s * .08), (-s, .45, .1)))
        flex = .03 * math.sin(2 * w + s)
        curl(P, side, [.12 + flex, .16 - flex, .2 + flex, .24 - flex], .05)
        # knees round the waist, feet locked in front
        P.leg('Thigh' + side, 'Shin' + side, 'Foot' + side, Vector((s * .17, -.20, .74)), .9, Vector((s, -.5, .4)))
    return worst


def leap(P, p):
    crouch = ss(0, .3, p) * (1 - ss(.3, .5, p))
    air = ss(.3, .6, p)
    body(P, lerp(.10, -.13, air) + .26 * crouch, lerp(0, .36, ss(.55, 1, p)), lerp(.25, .30, air) + .3 * crouch,
         .42, -.45 + .15 * air)
    for side, s in SIDES:
        reach = ss(.25, .55, p) * (1 - ss(.75, 1, p))
        shoulder = P.matrix('UpperArm' + side).translation
        low = shoulder + Vector((s * .12, .05 + .2 * crouch, -.62))
        high = shoulder + Vector((s * .22, -.55, .32))
        grab = EYE + Vector((s * .235, 0, -.05 + s * .035))
        wrist = low.lerp(high, ss(.25, .55, p)).lerp(grab, ss(.72, 1, p))
        arm(P, side, wrist, (s, .3, -.6), Vector((-s * .1, -.6, -.6)).lerp(Vector((-s * .42, -1, .22)), air),
            Vector((-s * .5, .6, -.2)).lerp(Vector((-s, .45, .1)), ss(.72, 1, p)))
        curl(P, side, [lerp(.14, -.12, reach)] * 4, -.1 * reach)
        ground = Vector((s * .20, .08, bones['Foot' + side].head_local.z))
        tucked = Vector((s * .17, -.20, .74))
        P.leg('Thigh' + side, 'Shin' + side, 'Foot' + side, ground.lerp(tucked, ss(.38, .9, p)),
              .5 * ss(.25, .4, p) + .4 * ss(.4, 1, p), Vector((s * .6, -1, .2)))


def shaken(P, p):
    """Thrown off by the light: lands staggering, arms over its face."""
    hit = ss(0, .18, p) * (1 - ss(.7, 1, p))
    shake = math.sin(p * 34) * hit
    body(P, .07 + .16 * hit, .10 * hit, .16 - .30 * hit, .34 + .1 * hit, -.42 + .5 * hit, .10 * shake)
    for side, s in SIDES:
        shoulder = P.matrix('UpperArm' + side).translation
        low = shoulder + Vector((s * .14, -.10, -.66))
        face = P.matrix('Head').translation + Vector((s * .13, -.36, .10 + s * .05))
        arm(P, side, low.lerp(face, hit), (s, .1, -.6), Vector((0, -.4, -1)).lerp(Vector((-s * .5, 0, 1)), hit),
            Vector((-s * .4, 1, .2)))
        curl(P, side, [.14] * 4, .1)
        stand(P, side, s, .24, s * .22 * hit)


# The table's fourth place, from the middle of the floor under the seat. The game puts the model there.
TABLE = .76
BELL = Vector((-.27, -.50, TABLE))
CANDLE = Vector((.27, -.50, TABLE))
DEATH = 26.0


def seated(P, lean=.12, spine=.36, head=-.42, turn=0.0, tilt=0.0, shake=0.0, back=0.0):
    """On the chair, feet on the floor. turn twists the back and head to its left (+), tilt drops an ear."""
    body(P, .36, .05 + back, lean, spine, head, 0, shake * .4, shake * .02)
    P.rot('Spine', Quaternion(Z, turn * .12))
    P.rot('Chest', Quaternion(Z, turn * .2))
    P.rot('Neck', Quaternion(Z, turn * .28))
    P.rot('Head', Quaternion(Z, turn * .4) @ Quaternion(Y, tilt + shake))
    for side, s in SIDES:
        P.leg('Thigh' + side, 'Shin' + side, 'Foot' + side, Vector((s * .19, -.30, .115)), 0, Vector((s * .25, -1, .5)))


def grip(s):
    """Wrist, fingers and palm of a hand holding the table's edge."""
    return Vector((s * .36, -.24, TABLE + .075)), Vector((-s * .15, -1, -.18)), Vector((0, .1, -1))


def reach_for(P, side, s, poses, fists):
    """Blend an arm through (weight, wrist, along, palm), later ones over earlier ones, and curl its fingers."""
    wrist, along, palm = grip(s)
    for weight, w, a, n in poses:
        wrist, along, palm = wrist.lerp(w, weight), along.lerp(a, weight), palm.lerp(n, weight)
    over = arm(P, side, wrist, (s, .35, -.45), along, palm)
    curl(P, side, fists, .1)
    return over


def sit(P, p):
    w = 2 * math.pi * p
    breath = math.sin(2 * w)
    seated(P, .12 + .008 * breath, .36 + .025 * breath, -.44 - .02 * breath, 0, .10 + .04 * math.sin(w))
    worst = 0
    for side, s in SIDES:
        tap = max(0, math.sin(6 * w)) * ss(.55, .6, p) * (1 - ss(.85, .9, p)) * (s < 0)  # one hand drums its claws
        worst = max(worst, reach_for(P, side, s, [], [.22 - .2 * tap, .24, .26 - .12 * tap, .28]))
    return worst


def death(P, p):
    """Stillness, the photo behind it, its claws, one ring of the bell, the candle to its own arm, the fire, the plate."""
    t = p * DEATH

    def hold(a, b, c, d):
        return ss(a, b, t) * (1 - ss(c, d, t))

    breath = math.sin(2 * math.pi * t / 2) * (1 - ss(0, 1.2, t))
    photo, claws = hold(2.4, 3.8, 5.0, 6.0), hold(5.6, 6.6, 8.0, 8.8)
    bell, candle, arm_out = hold(8.5, 9.3, 10.9, 11.6), hold(11.5, 12.4, 17.0, 17.6), hold(12.6, 13.8, 16.2, 17.2)
    to_arm = hold(12.7, 14.0, 15.6, 16.7)
    pain = hold(14.8, 17.0, 21.6, 23.0)
    arch = hold(18.2, 19.0, 20.4, 21.4)
    fall = ss(23.0, 23.7, t) ** 1.6
    shiver = (math.sin(t * 41) + .6 * math.sin(t * 67 + 1)) * pain * .022
    look_down = max(claws * .55, bell * .30, candle * .35 * (1 - ss(15.0, 16.0, t)))
    seated(P, .12 + .008 * breath - .26 * arch + .08 * fall, .36 + .025 * breath - .22 * arch + .74 * fall,
           -.44 + look_down - .30 * arch + .94 * fall + .30 * photo, 3.0 * photo,
           .10 * (1 - photo) * (1 - ss(0, 2, t)) + .35 * fall - .12 * claws + .10 * bell, shiver, .06 * fall)
    worst = 0
    ring = math.sin((t - 9.9) * 11) * math.exp(-(t - 9.9) * 3.5) if t > 9.9 else 0
    lift = hold(9.3, 9.8, 10.4, 10.9)
    for side, s in SIDES:
        turn_over = .10 * math.sin(t * 1.7) * claws
        poses = [(claws, Vector((s * .15, -.40, 1.12)), Vector((s * .1, -.35 + turn_over, 1)), Vector((-s * .2, 1, .3)))]
        fist = lerp(.24, -.02, claws)
        if s < 0:
            poses += [(bell, BELL + Vector((.0, .09, .20 + .13 * lift)), Vector((.35 * ring, -.45, -1)), Vector((.25, 1, -.4))),
                      (arm_out, Vector((-.06, -.46, 1.02)), Vector((1, -.25, -.05)), Vector((0, .3, 1)))]
            fist = lerp(fist, .42, max(bell, arm_out * .3))
        else:
            up = CANDLE + Vector((.075, .115, .055))
            poses += [(candle, up.lerp(Vector((-.10, -.36, .80)), to_arm) + Vector((0, 0, .10 * hold(12.4, 13.0, 16.4, 16.9))),
                       Vector((-.35, -1, .05)), Vector((-1, .35, 0)))]
            fist = lerp(fist, .52, candle)
        fist = lerp(fist, .46, pain * (1 - candle) * (1 - arm_out))
        limp, along, palm = grip(s)
        poses.append((fall, limp + Vector((s * .04, -.05, -.02)), along, palm))
        fist = lerp(fist, .12, fall)
        worst = max(worst, reach_for(P, side, s, poses, [fist + .02 * i + shiver for i in range(4)]))
    return worst


# The burial. On the carrier's shoulders, bent over their head until its own hangs upside down before their eyes.
FACE = EYE + Vector((0, -.45, .10))  # where its neck meets its head, upside down
DANGLE = 2.8


def dangle(P, p):
    """Drops into view, laughs in jerks of the whole body, puts its head on one side, then pulls itself back up the way it came."""
    t = p * DANGLE
    drop = ss(0, .26, t)
    bounce = math.sin((t - .26) * 15) * math.exp(-(t - .26) * 6) if t > .26 else 0
    laugh = ss(.55, .8, t) * (1 - ss(2.1, 2.3, t))
    ha = max(0, math.sin(t * 2 * math.pi * 4.6)) * laugh
    tilt = .30 * ss(.9, 1.5, t) - .55 * ss(1.55, 1.75, t) + .02 * math.sin(t * 57) * laugh
    off = ss(2.3, 2.75, t) ** 1.5
    P.rot('Hips', Quaternion(X, 1.55 - .1 * off))
    P.rot('Spine', Quaternion(X, .42 + .05 * ha))
    P.rot('Chest', Quaternion(X, .42 + .07 * ha))
    P.rot('Neck', Quaternion(X, .30 - .10 * ha))
    P.rot('Head', Quaternion(Y, tilt) @ Quaternion(X, .40 + .16 * ha - .1 * ss(1.5, 1.8, t)))
    at = FACE + Vector((.02 * math.sin(t * 2.1), .05 * ss(1.5, 1.9, t) - .02 * ha, .85 * (1 - drop) - .06 * bounce + .02 * ha))
    at += Vector((0, .10 * off, 1.25 * off))
    P.move('Hips', at - P.matrix('Head').translation)
    for side, s in SIDES:
        # hands come down either side and close on the temples
        hold = ss(.45, .9, t) * (1 - off)
        shoulder = P.matrix('UpperArm' + side).translation
        loose = shoulder + Vector((s * .30, -.10, -.55))
        temple = EYE + Vector((s * .27, -.10, -.02 + s * .05))
        arm(P, side, loose.lerp(temple, hold), (s, .2, .5), Vector((s * .1, 0, -1)).lerp(Vector((-s * .35, -.5, -.9)), hold),
            Vector((-s, .2, 0)))
        curl(P, side, [.10 + .22 * hold + .04 * i + .03 * ha for i in range(4)], .1)
        P.leg('Thigh' + side, 'Shin' + side, 'Foot' + side, P.matrix('Hips').translation + Vector((s * .20, .22, -.62)), .3,
              Vector((s * .5, -1, .2)))


SHOVE = 1.7


def shove(P, p):
    """Face to face at the grave's edge: draws back, tilts its head, and throws them in with both hands, the palms flat on their chest."""
    t = p * SHOVE
    back, hit = ss(.15, .60, t) * (1 - ss(.66, .80, t)), ss(.66, .80, t)
    rest, after_them = ss(1.1, 1.6, t), min(1, max(0, (t - .74) / .26))
    body(P, .12 + .06 * back + .04 * hit, .10 * back - .06 * hit - .16 * after_them, .22 - .20 * back + .04 * hit + .10 * after_them - .1 * rest,
         .36 - .1 * back, -.46 + .1 * back - .06 * hit, 0, 0)
    P.rot('Head', Quaternion(Y, .28 * ss(0, .3, t) * (1 - hit) - .25 * rest))
    for side, s in SIDES:
        shoulder = P.matrix('UpperArm' + side).translation
        drawn = shoulder + Vector((s * .16, .10, -.42))
        push = Vector((s * .16, -.61 - .36 * after_them, 1.13 - .05 * after_them))
        after = shoulder + Vector((s * .16, -.46, -.42))
        wrist = drawn.lerp(push, hit).lerp(after, rest)
        arm(P, side, wrist, (s, .3, -.5), Vector((-s * .05, -.75, .55)).lerp(Vector((s * .15, -.10, 1)), hit).lerp(Vector((0, -.6, -.8)), rest),
            Vector((-s * .1, -1, -.3)).lerp(Vector((-s * .5, .4, -.6)), rest))
        curl(P, side, [lerp(.18, -.06, hit) + .15 * rest] * 4, .05)
        step = hit if s > 0 else 0
        stand(P, side, s, .22, .16 - .52 * step, 0, .05 * math.sin(math.pi * hit) * step)


DIG = 1.2
HEAP = Vector((0, -.62, .20))


def dig(P, p):
    """Squatting behind the heap: both hands claw into it, tear out an armful and hurl it forwards, down into the hole."""
    scoop = ss(0, .30, p) * (1 - ss(.36, .60, p))
    throw = ss(.52, .68, p) * (1 - ss(.80, 1, p))
    heave = ss(.34, .52, p) * (1 - ss(.55, .68, p))
    body(P, .42 + .10 * scoop - .06 * heave, .16 + .06 * heave - .10 * throw, .62 + .24 * scoop - .18 * heave + .10 * throw,
         .52 + .10 * scoop, -.88 - .1 * scoop + .1 * throw, .10 * math.sin(2 * math.pi * p), .05 * math.sin(2 * math.pi * p))
    ready = Vector((0, -.42, .62))
    for side, s in SIDES:
        out = Vector((s * .20, 0, 0))
        wrist = ready.lerp(HEAP, scoop).lerp(Vector((0, -.34, .74)), heave).lerp(Vector((0, -.98, .66)), throw) + out
        along = Vector((-s * .1, -.6, -.8)).lerp(Vector((-s * .25, -.3, -1)), scoop).lerp(Vector((-s * .3, -1, .1)), max(heave, throw))
        palm = Vector((-s * .3, .7, -.6)).lerp(Vector((-s * .5, -.2, 1)), heave).lerp(Vector((-s * .2, -1, .3)), throw)
        arm(P, side, wrist, (s, .35, .1), along, palm)
        curl(P, side, [lerp(lerp(.16, .34, max(scoop, heave)), -.04, throw) + .02 * i for i in range(4)], .1)
        stand(P, side, s, .30, .10 + (.12 if s < 0 else 0), 0)


bake(rig, 'Idle', 180, idle, KEYED, ('Hips',))
gait('Walk', 1.15, 1.35, .62, .10, .10, .26, .40, -.52, .018, .035, .10, .26, .35)
gait('Run', .50, 5.2, .34, .20, .20, .62, .46, -.86, .035, .03, .16, .75, .85)
bake(rig, 'Ride', 240, ride, KEYED, ('Hips',))
bake(rig, 'Leap', 42, leap, KEYED, ('Hips',), loop=False)
bake(rig, 'Shaken', 90, shaken, KEYED, ('Hips',), loop=False)
bake(rig, 'Sit', 360, sit, KEYED, ('Hips',))
bake(rig, 'Death', round(DEATH * FPS), death, KEYED, ('Hips',), loop=False)
bake(rig, 'Dangle', round(DANGLE * FPS), dangle, KEYED, ('Hips',), loop=False)
bake(rig, 'Shove', round(SHOVE * FPS), shove, KEYED, ('Hips',), loop=False)
bake(rig, 'Dig', round(DIG * FPS), dig, KEYED, ('Hips',))

for o in meshes:
    o.hide_viewport = False
rig.animation_data.action = bpy.data.actions['Idle']
bpy.context.scene.frame_set(1)
bpy.ops.wm.save_mainfile(compress=True)
bpy.ops.object.select_all(action='DESELECT')
top = bpy.data.objects['Karakundzula']
for o in [top, *top.children_recursive]:
    o.hide_set(False)
    o.select_set(True)
bpy.context.view_layer.objects.active = top
for image in bpy.data.images:  # exported under their short names, which the game's texture files are named after
    if image.users and image.filepath and not image.packed_file:  # packing again would undo repainted ones
        image.pack()
        image.filepath = ''
bpy.ops.export_scene.gltf(
    filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_texcoords=True,
    export_normals=True, export_tangents=True, export_vertex_color='MATERIAL', export_animations=True,
    export_animation_mode='ACTIONS', export_force_sampling=True, export_frame_range=False,
    export_anim_slide_to_zero=True, export_optimize_animation_size=False)
print('EXPORTED', out, os.path.getsize(out) // 1024, 'KB')
