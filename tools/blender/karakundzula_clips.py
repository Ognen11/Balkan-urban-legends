"""Animate the rigged Karakundzula and export the game model.

    blender -b <Karakundzula_Rigged.blend> --python tools/blender/karakundzula_clips.py -- <Karakundzula.glb>

Idle, Walk and Run stand on the ground. Leap ends where Ride begins. Ride is posed round a player whose feet
are at the origin and who faces the way the model faces, so the game can put the model at the player's feet.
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


def stand(P, side, s, x=.30, y=.02, pitch=0.0, lift=0.0):
    rest = bones['Foot' + side].head_local
    P.leg('Thigh' + side, 'Shin' + side, 'Foot' + side, Vector((s * x, rest.y + y, rest.z + lift)), pitch,
          Vector((s * .25, -1, 0)))


def gait(name, cycle, speed, stance, lift, drop, lean, spine, head, bob, sway, yaw, arms, bend):
    stride = speed * cycle * stance
    feet = {side: FootPath(bones, 'Foot' + side, s * .24, stride, .03, stance, lift, -.22, .55) for side, s in SIDES}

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
    body(P, -.13 + .012 * breath, .47, .30, .42 + .03 * breath, -.30, .03 * shift, .05 * shift)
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
    body(P, lerp(.10, -.13, air) + .26 * crouch, lerp(0, .47, ss(.55, 1, p)), lerp(.25, .30, air) + .3 * crouch,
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
        ground = Vector((s * .27, .08, bones['Foot' + side].head_local.z))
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
        stand(P, side, s, .32, s * .22 * hit)


bake(rig, 'Idle', 180, idle, KEYED, ('Hips',))
gait('Walk', 1.15, 1.35, .62, .10, .10, .26, .40, -.52, .018, .035, .10, .26, .35)
gait('Run', .50, 5.2, .34, .20, .20, .62, .46, -.86, .035, .03, .16, .75, .85)
bake(rig, 'Ride', 240, ride, KEYED, ('Hips',))
bake(rig, 'Leap', 42, leap, KEYED, ('Hips',), loop=False)
bake(rig, 'Shaken', 90, shaken, KEYED, ('Hips',), loop=False)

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
