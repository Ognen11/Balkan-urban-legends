"""Give the Karakundzula model a skeleton and skin weights.

    blender -b <unrigged Karakundzula.blend> --python tools/blender/karakundzula_rig.py -- <rigged.blend>

Joints are the ones the body was sculpted around (body_spec.py). The body gets bone-heat weights;
fur cards and claws copy them from the nearest skin. Model faces -Y, its right is -X.
"""
import bpy
import os
import sys
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

out = sys.argv[sys.argv.index('--') + 1]


def unit(v):
    return v / np.linalg.norm(v)


def right_side():
    """Name -> (head, tail, parent) for the right half."""
    v = lambda *p: np.array(p, float)
    shoulder, elbow, wrist = v(-.43, .06, 1.57), v(-.56, .12, 1.19), v(-.615, -.05, .915)
    hip, knee, ankle = v(-.17, .04, .86), v(-.265, .03, .47), v(-.30, .065, .15)
    bones = {
        'Clavicle': (v(-.09, .03, 1.66), shoulder, 'Chest'),
        'UpperArm': (shoulder, elbow, 'Clavicle'),
        'Forearm': (elbow, wrist, 'UpperArm'),
        'Thigh': (hip, knee, 'Hips'),
        'Shin': (knee, ankle, 'Thigh'),
        'Foot': (ankle, v(-.33, -.12, .04), 'Shin'),
        'Toes': (v(-.33, -.12, .04), v(-.33, -.215, .03), 'Foot'),
    }
    # the hand, with the frame body_spec.hand_prims uses: d along it, n out of the palm, a towards the thumb
    d = unit(v(0, -.22, -1))
    n = v(.4, 1, 0)
    n = unit(n - n.dot(d) * d)
    a = np.cross(d, n)
    at = lambda along, across, palm: wrist + d * along + a * across + n * palm
    bones['Hand'] = (wrist, at(.15, 0, 0), 'Forearm')
    for name, across, length in (('Index', .058, .15), ('Middle', .019, .168), ('Ring', -.02, .158), ('Pinky', -.058, .128)):
        point, angle, parent = at(.165, across, -.004), 0.0, 'Hand'
        along = unit(d + .08 * a * np.sign(across) * (abs(across) > .03))
        for joint, (part, bend) in enumerate(((.42, .25), (.33, .45), (.25, .35)), 1):
            angle += bend
            end = point + unit(np.cos(angle) * along + np.sin(angle) * n) * length * part
            bones[f'{name}{joint}'] = (point, end, parent)
            point, parent = end, f'{name}{joint}'
    way = unit(d * .75 + a * .45 + n * .45)
    way2 = unit(way + n * .35 + d * .1)
    way3 = unit(way2 + n * .3)
    point, parent = at(.045, .068, .02), 'Hand'
    for joint, (way, length) in enumerate(((way, .055), (way2, .045), (way3, .036)), 1):
        bones[f'Thumb{joint}'] = (point, point + way * length, parent)
        point, parent = point + way * length, f'Thumb{joint}'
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
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import karakundzula_detail
karakundzula_detail.improve(top, right_side(), os.path.dirname(os.path.dirname(os.path.abspath(out))))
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
remesh.mode, remesh.voxel_size = 'VOXEL', .012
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
# the head is one hard piece: no bone but the head and neck moves it
hard = np.clip((skin[:, 2] - 1.80) / .08, 0, 1) * (np.abs(skin[:, 0]) < .2)
for bone in range(len(names)):
    goal = 1.0 if names[bone] == 'Head' else 0.0
    weights[:, bone] += (goal - weights[:, bone]) * hard

# soften the weights along the surface, except in the fingers where joints must stay crisp
edges = np.empty(len(body.data.edges) * 2, int)
body.data.edges.foreach_get('vertices', edges)
edges = edges.reshape(-1, 2)
degree = np.bincount(edges.ravel(), minlength=len(skin))[:, None]
soft = (np.abs(skin[:, 0]) < .58)[:, None] * (skin[:, 2] > .12)[:, None] * .5
for _ in range(12):
    total = np.zeros_like(weights)
    np.add.at(total, edges[:, 0], weights[edges[:, 1]])
    np.add.at(total, edges[:, 1], weights[edges[:, 0]])
    weights += (total / np.maximum(degree, 1) - weights) * soft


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
    if obj.name in ('KK_Eyes', 'KK_Teeth'):
        w = np.zeros((len(pts), len(names)))
        w[:, index['Head']] = 1
    else:  # a strand or a claw moves as one stiff piece, with the skin at its root
        part = islands(obj.data)
        gap = np.array([tree.find(p)[2] for p in pts])
        order = np.lexsort((gap, part))
        first = order[np.unique(part[order], return_index=True)[1]]
        w = nearest(pts[first])[part]
    give(obj, w)
    print('SKIN', obj.name, len(pts))

for collection in ('HighPoly (bake source)', 'Head References'):
    for obj in list(bpy.data.collections[collection].objects):
        bpy.data.objects.remove(obj)
    bpy.data.collections.remove(bpy.data.collections[collection])
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True, relative_remap=True)
print('SAVED', out)
