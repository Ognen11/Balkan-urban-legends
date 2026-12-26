"""Give the Karakundzula model a skeleton and skin weights.

    blender -b <model.blend from karakundzula_model.py> --python tools/blender/karakundzula_rig.py -- <rigged.blend>

Joints are the ones the body was sculpted around (karakundzula_sculpt.py). The body gets bone-heat weights;
hair and claws copy them from the nearest skin. Model faces -Y, its right is -X.
"""
import bpy
import os
import sys
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

out = sys.argv[sys.argv.index('--') + 1]


sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import karakundzula_sculpt as S  # noqa: E402
from karakundzula_sculpt import V  # noqa: E402


def right_side():
    """Name -> (head, tail, parent) for the right half."""
    bones = {
        'Clavicle': (V(-.03, .02, 1.65), S.SHOULDER, 'Chest'),
        'UpperArm': (S.SHOULDER, S.ELBOW, 'Clavicle'),
        'Forearm': (S.ELBOW, S.WRIST, 'UpperArm'),
        'Hand': (S.WRIST, S.at_hand(.12, 0, 0), 'Forearm'),
        'Thigh': (S.HIP, S.KNEE, 'Hips'),
        'Shin': (S.KNEE, S.ANKLE, 'Thigh'),
        'Foot': (S.ANKLE, S.BALL, 'Shin'),
        'Toes': (S.BALL, S.TOE, 'Foot'),
    }
    for name, joints in [(n, S.finger(across, length)) for n, across, length in S.FINGERS] + [('Thumb', S.thumb())]:
        for i in range(3):
            bones[f'{name}{i + 1}'] = (joints[i], joints[i + 1], f'{name}{i}' if i else 'Hand')
    return bones


MIDDLE = {
    'Root': ((0, 0, 0), (0, -.25, 0), None),
    'Hips': ((0, .05, .93), (0, .05, 1.08), 'Root'),
    'Spine': ((0, .05, 1.08), (0, .05, 1.32), 'Hips'),
    'Chest': ((0, .05, 1.32), (0, .05, 1.68), 'Spine'),
    'Neck': ((0, .05, 1.68), (0, .0, 1.86), 'Chest'),
    'Head': ((0, .0, 1.86), (0, -.03, 2.19), 'Neck'),
}

top = bpy.data.objects['Karakundzula']
data = bpy.data.armatures.new('KarakundzulaRig')
rig = bpy.data.objects.new('KarakundzulaRig', data)
bpy.context.scene.collection.objects.link(rig)
rig.parent = top
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
plan = [(name, *spec) for name, spec in MIDDLE.items()]
right = right_side()
for side, mirror in (('_R', 1), ('_L', -1)):
    flip = np.array([mirror, 1, 1])
    for name, (head, tail, parent) in right.items():
        plan.append((name + side, head * flip, tail * flip, parent + side if parent in right else parent))
for name, head, tail, parent in plan:
    bone = data.edit_bones.new(name)
    bone.head, bone.tail = Vector(head), Vector(tail)
    if parent:
        bone.parent = data.edit_bones[parent]
data.edit_bones['Root'].use_deform = False
bpy.ops.object.mode_set(mode='OBJECT')

body = bpy.data.objects['KK_Body']


def points(mesh):
    co = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get('co', co)
    return co.reshape(-1, 3)


# Bone heat finds no solution on the sculpted mesh, so solve it on a sealed voxel copy.
proxy = body.copy()
proxy.data = body.data.copy()
bpy.context.scene.collection.objects.link(proxy)
remesh = proxy.modifiers.new('Seal', 'REMESH')
remesh.mode, remesh.voxel_size = 'VOXEL', .006
bpy.ops.object.select_all(action='DESELECT')
proxy.select_set(True)
bpy.context.view_layer.objects.active = proxy
bpy.ops.object.modifier_apply(modifier='Seal')
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type='ARMATURE_AUTO')

names = [b.name for b in data.bones]
index = {n: i for i, n in enumerate(names)}
group_to_bone = {g.index: index[g.name] for g in proxy.vertex_groups}
heat = np.zeros((len(proxy.data.vertices), len(names)))
for vertex in proxy.data.vertices:
    for g in vertex.groups:
        heat[vertex.index, group_to_bone[g.group]] = g.weight
solved = heat.sum(1) > .01
print('SKIN heat solved', solved.sum(), 'of', len(heat))
assert solved.mean() > .9, 'bone heat failed'
sealed = points(proxy.data)
tree = KDTree(len(sealed))
for i in np.flatnonzero(solved):
    tree.insert(sealed[i], i)
tree.balance()
skin = points(body.data)
weights = heat[[tree.find(p)[1] for p in skin]]
bpy.data.objects.remove(proxy)
body.parent = rig
body.modifiers.new('Armature', 'ARMATURE').object = rig
# the skull and the hanging jaw are one hard piece
hard = np.clip((skin[:, 2] - np.interp(skin[:, 1], (-.10, -.03, .06), (1.77, 1.84, 1.88))) / .04, 0, 1) * (np.abs(skin[:, 0]) < .16)
for bone in range(len(names)):
    goal = 1.0 if names[bone] == 'Head' else 0.0
    weights[:, bone] += (goal - weights[:, bone]) * hard

# soften the weights along the surface, except in the fingers where joints must stay crisp
edges = np.empty(len(body.data.edges) * 2, int)
body.data.edges.foreach_get('vertices', edges)
edges = edges.reshape(-1, 2)
degree = np.bincount(edges.ravel(), minlength=len(skin))[:, None]
soft = (skin[:, 2] > np.where(np.abs(skin[:, 0]) > .33, .66, .12))[:, None] * .5
for _ in range(12):
    total = np.zeros_like(weights)
    np.add.at(total, edges[:, 0], weights[edges[:, 1]])
    np.add.at(total, edges[:, 1], weights[edges[:, 0]])
    weights += (total / np.maximum(degree, 1) - weights) * soft


LOCK = 12  # points in one lock of hair, two by two from the root


def top_four(w):
    order = np.argsort(-w, axis=1)[:, :4]
    kept = np.zeros_like(w)
    np.put_along_axis(kept, order, np.take_along_axis(w, order, 1), 1)
    return kept / kept.sum(1, keepdims=True)


def give(obj, w):
    w = top_four(w)
    obj.vertex_groups.clear()
    for bone, name in enumerate(names):
        if name == 'Root':
            continue
        group = obj.vertex_groups.new(name=name)
        rows = np.flatnonzero(w[:, bone] > .002)
        for value in np.unique(np.round(w[rows, bone], 3)):
            group.add(rows[np.round(w[rows, bone], 3) == value].tolist(), float(value), 'REPLACE')
    if obj is not body:
        obj.parent = rig
        obj.modifiers.new('Armature', 'ARMATURE').object = rig


weights = top_four(weights)
tree = KDTree(len(skin))
for i, p in enumerate(skin):
    tree.insert(p, i)
tree.balance()


def nearest(pts):
    found = np.zeros((len(pts), len(names)))
    for i, p in enumerate(pts):
        for _, j, distance in tree.find_n(p, 3):
            found[i] += weights[j] / (distance + 1e-4)
    return found / found.sum(1, keepdims=True)


def islands(mesh):
    label = np.arange(len(mesh.vertices))
    pair = np.empty(len(mesh.edges) * 2, int)
    mesh.edges.foreach_get('vertices', pair)
    pair = pair.reshape(-1, 2)
    while True:
        low = np.minimum(label[pair[:, 0]], label[pair[:, 1]])
        before = label.copy()
        np.minimum.at(label, pair[:, 0], low)
        np.minimum.at(label, pair[:, 1], low)
        if (label == before).all():
            return np.unique(label, return_inverse=True)[1]


give(body, weights)
for obj in [o for o in top.children if o.type == 'MESH' and o is not body]:
    pts = points(obj.data)
    if obj.name in ('KK_Eyes', 'KK_Teeth', 'KK_Sinew'):
        w = np.zeros((len(pts), len(names)))
        w[:, index['Head']] = 1
    elif obj.name == 'KK_FurCards':  # a lock follows the skin at its root, and its loose end the skin it lies on
        from_root = np.arange(len(pts)) // LOCK * LOCK
        loose = (np.arange(len(pts)) % LOCK // 2 / (LOCK / 2 - 1))[:, None] * .8
        there = nearest(pts)
        w = there[from_root] * (1 - loose) + there * loose
    else:  # a claw moves as one stiff piece, with the skin at its root
        part = islands(obj.data)
        gap = np.array([tree.find(p)[2] for p in pts])
        order = np.lexsort((gap, part))
        first = order[np.unique(part[order], return_index=True)[1]]
        w = nearest(pts[first])[part]
    give(obj, w)
    print('SKIN', obj.name, len(pts))

bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True, relative_remap=True)
print('SAVED', out)
