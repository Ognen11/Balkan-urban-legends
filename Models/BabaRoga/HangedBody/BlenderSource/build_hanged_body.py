"""The hanged body on the mountain trail in Baba Roga's level.

A CC0 body (Human Base Meshes) is posed by a throwaway rig while its clothes fall into place as cloth.
1. blender -b --factory-startup -P build_hanged_body.py -- drape <work dir>    (cloth, a minute or two)
2. blender -b --factory-startup -P build_hanged_body.py -- dress <work dir>    (rope, bough, materials, preview)
3. blender -b --factory-startup -P build_hanged_body.py -- game <work dir>     (light mesh, baked textures, HangedBody.glb)
Blender axes: he faces -y, the rope hangs at x = y = 0 and the top of the bough is at z = 0.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
STAGE, WORK = sys.argv[sys.argv.index("--") + 1:][:2]
BUNDLE = os.path.join(HERE, "../../../CharacterRemake/BlenderSource/ThirdParty/human_base_meshes_bundle.blend")
TEXTURES = os.path.join(HERE, "../../Props/BlenderSource/textures")
BARK = os.path.join(HERE, "../../../Vegetation/FirTree01/BlenderSource/textures/fir_tree_01_bark_")
CENTRE_X = -2.2643
# UDIM tiles of the body, column * 10 + row
HANDS, ARMS, FEET, CALVES = (20, 22), (30, 32), (40, 42), (70, 72, 80, 82)
TORSO, HIPS = (1, 3, 11, 13, 21, 23), (50, 52, 60, 62)
FRAMES, POSED = 70, 30
ROPE = 0.013
rng = np.random.default_rng(13)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def link(name, mesh):
    o = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(o)
    return o


def coords(o):
    me = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    v = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", v)
    return v.reshape(-1, 3)


# ------------------------------------------------------------------ 1. drape
JOINTS = {  # head, tail, parent; the left side is mirrored
    "hips": ((0, .01, .92), (0, .02, 1.08), None),
    "chest": ((0, .02, 1.08), (0, .02, 1.40), "hips"),
    "neck": ((0, .01, 1.40), (0, -.03, 1.49), "chest"),
    "head": ((0, -.03, 1.49), (0, -.03, 1.68), "neck"),
    "arm": ((.175, .02, 1.355), (.275, .015, 1.115), "chest"),
    "fore": ((.275, .015, 1.115), (.375, -.05, .925), "arm"),
    "hand": ((.375, -.05, .925), (.41, -.12, .77), "fore"),
    "thigh": ((.09, -.01, .90), (.135, -.01, .50), "hips"),
    "shin": ((.135, -.01, .50), (.165, .055, .08), "thigh"),
    "foot": ((.165, .055, .08), (.22, -.07, .02), "shin"),
}
# degrees around x (+ tips the head forward, swings a limb back) and y (+ moves a hanging limb to the body's right)
POSE = {
    "hips": (0, 1), "chest": (4, 2), "neck": (22, 12), "head": (26, 14),
    "arm.L": (-3, 13), "arm.R": (-7, -14), "fore.L": (-5, 5), "fore.R": (-9, -7), "hand.L": (30, 6), "hand.R": (34, -8),
    "thigh.L": (-9, 7), "thigh.R": (-3, -8), "shin.L": (17, 1), "shin.R": (7, -1), "foot.L": (38, 0), "foot.R": (46, 0),
}


def load_body(level):
    with bpy.data.libraries.load(BUNDLE) as (_, wanted):
        wanted.objects = ["GEO-body_male_realistic"]
    source = wanted.objects[0]
    bpy.context.scene.collection.objects.link(source)
    source.parent = None
    source.modifiers[0].levels = source.modifiers[0].render_levels = level
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(source.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.transform(Matrix.Translation((-CENTRE_X, 0, 0)) @ source.matrix_world)
    bpy.data.objects.remove(source)
    me.materials.clear()
    return me


def read(me):
    v = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", v)
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    q = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", q)
    n = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("normal", n)
    return v.reshape(-1, 3), n.reshape(-1, 3), q.reshape(-1, 4), np.floor(uv.reshape(-1, 4, 2).mean(1)).astype(int) @ (10, 1)


def curl(v, tile):
    """Bends the straight fingers of the sculpt toward the palm, as a limp hand hangs."""
    for code, s in zip(HANDS[::-1], (1, -1)):
        wrist = np.array([s * 0.375, -0.055, 0.873])
        y = np.array([s * 0.27, -0.48, -0.83])
        y /= np.linalg.norm(y)
        x = np.array([s * 0.07, 0.98, -0.19])
        x -= y * (x @ y)
        x /= np.linalg.norm(x)
        z = np.cross(x, y) * s
        part = np.unique(tile[1][tile[0] == code])
        rel = v[part] - wrist
        px, py, pz = rel @ x, rel @ y, rel @ z
        past = np.maximum(py - 0.080, 0)
        turn = np.minimum(past / 0.085, 1.1) * math.radians(62 + 10 * s) * (1 + 6 * px)
        bend = np.maximum(turn, 1e-5) / np.maximum(past, 1e-6)
        arc_y, arc_z = np.sin(turn) / bend, (1 - np.cos(turn)) / bend
        ny = np.where(past > 0, 0.080 + arc_y - pz * np.sin(turn), py)
        nz = np.where(past > 0, arc_z + pz * np.cos(turn), pz)
        v[part] = wrist + np.outer(px, x) + np.outer(ny, y) + np.outer(nz, z)


def cut(name, v, q, keep):
    used, remap = np.unique(q[keep], return_inverse=True)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v[used].tolist(), [], remap.reshape(-1, 4).tolist())
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    return link(name, me), used


def relax(o, rounds, keep_boundary=True):
    """Irons the muscles out of a piece cut from the body."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for _ in range(rounds):
        inner = [x for x in bm.verts if not (keep_boundary and x.is_boundary)]
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(o.data)
    bm.free()


def fray(o, hem, reach, amount, side=0):
    """Tears a hem: its lowest rows are pulled up by a different amount at every thread."""
    for x in o.data.vertices:
        if side and x.co.x < 0 or x.co.z > hem + reach + 0.02 or abs(x.co.x) > 0.27:
            continue
        a = math.atan2(x.co.y, x.co.x) if not side else math.atan2(x.co.y, x.co.x - 0.15)
        tear = 0.5 + 0.3 * math.sin(a * 3 + 1) + 0.2 * math.sin(a * 8) + 0.55 * math.sin(a * 23 + 2) * math.sin(a * 5)
        x.co.z += amount * tear * max(0.0, 1 - max(0.0, x.co.z - hem) / reach)


def outside(o, inner, offset, part):
    """Lifts a garment off whatever is worn under it, then irons out the pinched spots."""
    group = o.vertex_groups.new(name="lift")
    group.add([int(i) for i in np.flatnonzero(part)], 1.0, "REPLACE")
    mod = o.modifiers.new("Outside", "SHRINKWRAP")
    mod.target, mod.wrap_mode, mod.offset, mod.vertex_group = inner, "OUTSIDE", offset, "lift"
    iron = o.modifiers.new("Iron", "SMOOTH")
    iron.factor, iron.iterations = 0.5, 3


def build_rig():
    data = bpy.data.armatures.new("Rig")
    rig = link("Rig", data)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head, tail, parent) in JOINTS.items():
        paired = head[0] != 0
        for side, s in ((".L", 1), (".R", -1)) if paired else (("", 1),):
            b = data.edit_bones.new(name + side)
            b.head, b.tail = Vector(head) * Vector((s, 1, 1)), Vector(tail) * Vector((s, 1, 1))
            if parent:
                b.parent = data.edit_bones[parent + side if parent + side in data.edit_bones else parent]
    bpy.ops.object.mode_set(mode="POSE")
    for p in rig.pose.bones:
        p.keyframe_insert("rotation_quaternion", frame=1)
    for name, (forward, side) in POSE.items():
        p = rig.pose.bones[name]
        axis = p.bone.matrix_local.to_3x3().inverted()
        turn = Matrix.Rotation(math.radians(forward), 3, "X") @ Matrix.Rotation(math.radians(side), 3, "Y")
        p.rotation_quaternion = (axis @ turn @ axis.inverted()).to_quaternion()
        p.keyframe_insert("rotation_quaternion", frame=POSED)
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def follow(o, rig, body, tree):
    """Takes the body's bone weights, so a garment starts out moving with him."""
    for g in body.vertex_groups:
        o.vertex_groups.new(name=g.name)
    for vert in o.data.vertices:
        near = tree.find_n(vert.co, 4)
        for _, i, _ in near:
            for g in body.data.vertices[i].groups:
                o.vertex_groups[g.group].add([vert.index], g.weight / len(near), "ADD")
    o.modifiers.new("Rig", "ARMATURE").object = rig


def cloth(o, pin, mass, stiff, bend, grow):
    group = o.vertex_groups.new(name="pin")
    for i, w in enumerate(pin):
        if w > 0:
            group.add([i], float(w), "REPLACE")
    mod = o.modifiers.new("Cloth", "CLOTH")
    s = mod.settings
    s.quality, s.mass, s.air_damping = 5, mass, 2.0
    s.tension_stiffness = s.compression_stiffness = stiff
    s.shear_stiffness, s.bending_stiffness = stiff * 0.3, bend
    s.vertex_group_mass, s.pin_stiffness = "pin", 1.0
    s.shrink_min = -grow
    c = mod.collision_settings
    c.collision_quality, c.distance_min = 2, 0.004
    mod.point_cache.frame_start, mod.point_cache.frame_end = 1, FRAMES


def sack_mesh(v):
    """A flour sack over the head: flat seam with two corners on top, gathered where the rope goes, a skirt below."""
    AROUND, RINGS = 72, 46
    head = v[(v[:, 2] > 1.31) & (abs(v[:, 0]) < 0.12)]
    a = np.linspace(0, 2 * np.pi, AROUND, endpoint=False)
    way = np.stack([np.cos(a), np.sin(a)], 1)
    verts = []
    for r in range(RINGS):
        t = r / (RINGS - 1)
        z = 1.375 + 0.345 * t
        middle = np.array([0, np.interp(z, [1.33, 1.42, 1.50, 1.60], [.015, -.005, -.045, -.045])])
        near = head[abs(head[:, 2] - min(z, 1.60)) < 0.012][:, :2] - middle
        reach = np.array([np.max(near @ w) for w in way])
        loose = 0.020 + 0.012 * smooth(1.44, 1.52, z)
        gather = 1 - smooth(0.0, 0.035, abs(z - 1.430))
        reach = reach + loose * (1 - gather) + 0.004 + 0.03 * (1 - smooth(1.375, 1.42, z)) + 0.004 * gather * np.sin(a * 17)
        ring = way * reach[:, None]
        close = smooth(1.63, 1.725, z)
        flat = np.stack([np.clip(way[:, 0] * 1.35, -1, 1) * 0.095, way[:, 1] * 0.02], 1)
        ring = ring * (1 - close) + flat * close + middle
        verts.append(np.column_stack([ring, np.full(AROUND, z)]))
    verts = np.concatenate(verts)
    faces = [(r * AROUND + k, r * AROUND + (k + 1) % AROUND, (r + 1) * AROUND + (k + 1) % AROUND, (r + 1) * AROUND + k)
             for r in range(RINGS - 1) for k in range(AROUND)]
    top = (RINGS - 1) * AROUND
    faces += [(top + k, top + k + 1, top + AROUND - k - 2, top + AROUND - k - 1) for k in range(AROUND // 2 - 1)]
    me = bpy.data.meshes.new("Sack")
    me.from_pydata(verts.tolist(), [], faces)
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    z = verts[:, 2]
    pin = 1 - smooth(0.006, 0.022, abs(z - 1.430))
    return link("Sack", me), pin


def drape():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, FRAMES
    rig = build_rig()
    body = link("Body", load_body(1))
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    bare = sum(1 for x in body.data.vertices if not x.groups)
    assert bare < 20, f"{bare} vertices got no bone"
    body.modifiers["Armature"].use_deform_preserve_volume = True
    v = read(body.data)[0]
    tree = KDTree(len(v))
    for i, p in enumerate(v):
        tree.insert(p, i)
    tree.balance()

    fv, fn, fq, tile = read(load_body(1))
    fv = fv.copy()
    curl(fv, (tile, fq))
    mid = fv[fq].mean(1)
    skin, _ = cut("Skin", fv, fq, np.isin(tile, HANDS + FEET) | (np.isin(tile, ARMS) & (mid[:, 2] < 1.06)) | (np.isin(tile, CALVES) & (mid[:, 2] < 0.44)))
    # the clothes are cut from a coarser copy: cloth on the fine one takes ten times as long
    cv, cn, cq, tile = read(body.data)
    mid = cv[cq].mean(1)
    arm = np.isin(tile, ARMS) & (mid[:, 2] > 0.945)
    torso = np.isin(tile, TORSO + HIPS + (0, 2))
    shirt, _ = cut("Shirt", cv + cn * 0.020, cq, arm | (torso & (mid[:, 2] > 0.875) & (mid[:, 2] < 1.425)))
    legs = np.isin(tile, TORSO + HIPS + CALVES)
    trousers, _ = cut("Trousers", cv + cn * 0.017, cq, legs & (mid[:, 2] < 0.90) & (mid[:, 2] > 0.17 + 0.09 * (mid[:, 0] > 0)))
    relax(shirt, 26)
    relax(trousers, 14)
    # the shirt tail: the hem is drawn down past the hips as one skirt
    bm = bmesh.new()
    bm.from_mesh(shirt.data)
    hem = [e for e in bm.edges if e.is_boundary and max(x.co.z for x in e.verts) < 0.92 and max(abs(x.co.x) for x in e.verts) < 0.24]
    for step in range(10):
        grown = bmesh.ops.extrude_edge_only(bm, edges=hem)["geom"]
        for x in (g for g in grown if isinstance(g, bmesh.types.BMVert)):
            x.co.z -= 0.0175
            out = Vector((x.co.x, x.co.y + 0.01, 0))
            x.co += out.normalized() * (0.005 if step < 4 else 0.0015)
        hem = [g for g in grown if isinstance(g, bmesh.types.BMEdge)]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(shirt.data)
    bm.free()
    shirt.data.polygons.foreach_set("use_smooth", np.ones(len(shirt.data.polygons), bool))
    fray(shirt, 0.715, 0.07, 0.045)
    fray(trousers, 0.17, 0.08, 0.05)
    fray(trousers, 0.26, 0.08, 0.06, side=1)
    sack, sack_pin = sack_mesh(fv)
    for o in (shirt, trousers, sack, skin):
        follow(o, rig, body, tree)
    skin.modifiers["Rig"].use_deform_preserve_volume = True
    sv = np.array([x.co for x in shirt.data.vertices])
    tv = np.array([x.co for x in trousers.data.vertices])
    cloth(shirt, smooth(1.405, 1.425, sv[:, 2]) * (abs(sv[:, 0]) < 0.10), 0.25, 12, 0.12, 0.08)
    cloth(trousers, smooth(0.87, 0.89, tv[:, 2]), 0.4, 16, 0.4, 0.06)
    cloth(sack, sack_pin, 0.35, 16, 0.8, 0.05)
    light = body.modifiers.new("Light", "DECIMATE")  # what the cloth bumps into
    light.ratio = 0.12
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.modifier_move_to_index(modifier="Light", index=0)
    bpy.ops.object.modifier_apply(modifier="Light")
    body.modifiers.new("Hit", "COLLISION")
    body.collision.thickness_outer, body.collision.cloth_friction = 0.004, 12
    kv = np.array([x.co for x in sack.data.vertices])
    outside(shirt, trousers, 0.009, sv[:, 2] < 0.95)
    outside(sack, shirt, 0.006, kv[:, 2] < 1.42)
    for frame in range(1, FRAMES + 1):
        scene.frame_set(frame)
        if frame % 10 == 0:
            print("FRAME", frame, flush=True)
    deps = bpy.context.evaluated_depsgraph_get()
    for o in (body, skin, shirt, trousers, sack):
        o.data = bpy.data.meshes.new_from_object(o.evaluated_get(deps))
        o.modifiers.clear()
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
    # the waist would poke through the shirt, and nobody sees it
    bm = bmesh.new()
    bm.from_mesh(trousers.data)
    bmesh.ops.delete(bm, geom=[x for x in bm.verts if tv[x.index, 2] > 0.79], context="VERTS")
    bm.to_mesh(trousers.data)
    bm.free()
    bpy.data.objects.remove(rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "drape.blend"))


# ------------------------------------------------------------------ 2. dress
HANG = 1.95  # from the top of the bough to the knot


def rope_mesh(name, points, radius=ROPE, step=0.012, closed=False, across=12):
    """Three-strand rope along a line of points."""
    p = np.array(points, float)
    if closed:
        p = np.vstack([p, p[:1]])
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    s = np.linspace(0, d[-1], max(4, int(d[-1] / step)))
    c = np.stack([np.interp(s, d, p[:, k]) for k in range(3)], 1)
    t = np.gradient(c, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    side = np.cross(t[0], [0.31, 0.77, 0.56])
    verts, a = [], np.linspace(0, 2 * np.pi, across, endpoint=False)
    for i in range(len(c)):
        side = side - t[i] * (side @ t[i])
        side /= np.linalg.norm(side)
        up = np.cross(t[i], side)
        twist = s[i] / (radius * 7.5) * 2 * np.pi / 3
        rr = radius * (0.86 + 0.14 * np.abs(np.cos(1.5 * (a - twist))) ** 0.7)
        verts.append(c[i] + np.outer(np.cos(a) * rr, side) + np.outer(np.sin(a) * rr, up))
    faces = [(i * across + k, i * across + (k + 1) % across, (i + 1) * across + (k + 1) % across, (i + 1) * across + k)
             for i in range(len(c) - 1) for k in range(across)]
    faces += [tuple(range(across))[::-1], tuple((len(c) - 1) * across + k for k in range(across))]
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.concatenate(verts).tolist(), [], faces)
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    return link(name, me)


def limb_mesh(name, points, radii, around=14):
    """A knobbly branch."""
    p, verts = np.array(points, float), []
    t = np.gradient(p, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    a = np.linspace(0, 2 * np.pi, around, endpoint=False)
    ph = rng.uniform(0, 6, 3)
    for i in range(len(p)):
        side = np.cross(t[i], [0, 0.05, 1.0])
        side /= np.linalg.norm(side)
        up = np.cross(side, t[i])
        rr = radii[i] * (1 + 0.07 * np.sin(a * 2 + i * 0.35 + ph[0]) + 0.05 * np.sin(a * 5 + i * 0.8 + ph[1]))
        verts.append(p[i] + np.outer(np.cos(a) * rr, side) + np.outer(np.sin(a) * rr, up))
    n = len(p)
    faces = [(i * around + k, i * around + (k + 1) % around, (i + 1) * around + (k + 1) % around, (i + 1) * around + k) for i in range(n - 1) for k in range(around)]
    faces += [tuple(range(around))[::-1], tuple((n - 1) * around + k for k in range(around))]
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.concatenate(verts).tolist(), [], faces)
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    return link(name, me)


def bough():
    y = np.linspace(2.3, -0.85, 60)
    r = np.interp(y, [-0.85, 0, 2.3], [0.026, 0.046, 0.085])
    z = -0.046 + 0.05 * np.sin(y * 1.7) * (y > 0) + 0.06 * np.minimum(y, 0) ** 2
    x = 0.03 * np.sin(y * 2.2) - 0.03 * np.sin(0)
    made = [limb_mesh("Bough", np.stack([x, y, z], 1), r)]
    for at, long_, way in ((1.65, 0.55, (0.8, -0.5, 0.15)), (1.1, 0.8, (-0.9, -0.55, 0.0)), (0.62, 0.35, (0.9, -0.3, 0.3)),
                           (-0.3, 0.55, (0.75, -0.7, 0.1)), (-0.5, 0.4, (-0.7, -0.7, 0.2)), (-0.8, 0.3, (0.3, -0.9, 0.3))):
        k = np.argmin(abs(y - at))
        d = np.array(way) / np.linalg.norm(way)
        s = np.linspace(0, long_, 12)
        bend = np.outer(np.sin(s * 5 + at) * 0.03, np.cross(d, [0, 0, 1])) - np.outer(s ** 2 * 0.25, [0, 0, 1])
        made.append(limb_mesh("Twig", np.array([x[k], y[k], z[k]]) + np.outer(s, d) + bend, np.linspace(r[k] * 0.42, 0.004, 12), 7))
    # the rope goes three times round the bough and is tied to itself underneath
    a = np.linspace(-0.5 * np.pi, 5.5 * np.pi, 110)
    rr = 0.047 + ROPE
    made.append(rope_mesh("Turns", np.stack([rr * np.cos(a), -0.055 + 0.030 * (a / (2 * np.pi)), -0.046 + rr * np.sin(a)], 1)))
    a = np.linspace(0, 5 * np.pi, 80)
    made.append(rope_mesh("Hitch", np.stack([0.026 * np.cos(a), 0.004 + 0.026 * np.sin(a), -0.125 - 0.024 * a / (2 * np.pi)], 1)))
    s = np.linspace(0, 1, 24)
    made.append(rope_mesh("Tail", np.stack([0.026 + 0.05 * np.sin(s * 2.2), 0.03 * s, -0.13 - 0.30 * s + 0.04 * np.sin(s * 3)], 1), ROPE * 0.95))
    return made


class Graph:
    def __init__(self, name):
        self.material = bpy.data.materials.new(name)
        self.material.use_nodes = True
        self.tree = self.material.node_tree
        self.tree.nodes.clear()
        self.at = self.node("ShaderNodeTexCoord").outputs["Object"]

    def node(self, kind, inputs=None, **settings):
        n = self.tree.nodes.new(kind)
        for k, value in settings.items():
            setattr(n, k, value)
        for k, value in (inputs or {}).items():
            if hasattr(value, "is_output"):
                self.tree.links.new(value, n.inputs[k])
            else:
                n.inputs[k].default_value = value
        return n

    def math(self, op, a, b=0.0):
        return self.node("ShaderNodeMath", {0: a, 1: b}, operation=op).outputs[0]

    def mix(self, factor, a, b, blend="MIX"):
        return self.node("ShaderNodeMix", {0: factor, 6: a, 7: b}, data_type="RGBA", blend_type=blend).outputs[2]

    def ramp(self, value, low, high):
        return self.node("ShaderNodeMapRange", {0: value, 1: low, 2: high}, interpolation_type="SMOOTHSTEP").outputs[0]

    def noise(self, scale, detail=5.0, rough=0.6, stretch=(1, 1, 1)):
        at = self.node("ShaderNodeVectorMath", {0: self.at, 1: stretch}, operation="MULTIPLY").outputs[0]
        return self.node("ShaderNodeTexNoise", {"Vector": at, "Scale": scale, "Detail": detail, "Roughness": rough}).outputs[0]

    def picture(self, path, scale, data=False):
        image = bpy.data.images.load(path, check_existing=True)
        if data:
            image.colorspace_settings.name = "Non-Color"
        at = self.node("ShaderNodeVectorMath", {0: self.at, "Scale": scale}, operation="SCALE").outputs[0]
        return self.node("ShaderNodeTexImage", {0: at}, image=image, projection="BOX", projection_blend=0.35).outputs[0]

    def height(self):
        return self.node("ShaderNodeSeparateXYZ", {0: self.at}).outputs[2]

    def spot(self, centre, size, wobble=0.6):
        """1 at the centre, 0 past the size, with a ragged edge."""
        away = self.node("ShaderNodeVectorMath", {0: self.at, 1: centre}, operation="SUBTRACT").outputs[0]
        away = self.node("ShaderNodeVectorMath", {0: away, 1: [1 / k for k in size]}, operation="MULTIPLY").outputs[0]
        far = self.node("ShaderNodeVectorMath", {0: away}, operation="LENGTH").outputs[1]
        return self.ramp(self.math("ADD", far, self.math("MULTIPLY", self.math("SUBTRACT", self.noise(22, 6, 0.65, (1, 1, 0.22)), 0.5), wobble * 3.2)), 1.0, 0.55)

    def finish(self, colour, rough, relief, distance):
        bump = self.node("ShaderNodeBump", {"Height": relief, "Strength": 1.0, "Distance": distance}).outputs[0]
        shader = self.node("ShaderNodeBsdfPrincipled", {"Base Color": colour, "Roughness": rough, "Normal": bump})
        shader.inputs["Specular IOR Level"].default_value = 0.3
        self.node("ShaderNodeOutputMaterial", {0: shader.outputs[0]})
        return self.material


DRIED = (0.020, 0.0045, 0.003, 1)
MUD = (0.045, 0.030, 0.018, 1)


def cloth_material(name, cloth_file, scale, tint, mud_top, stains, contrast=1.0):
    g = Graph(name)
    path = os.path.join(TEXTURES, cloth_file)
    weave = g.picture(path + "_diff_2k.jpg", scale)
    grey = g.node("ShaderNodeRGBToBW", {0: weave}).outputs[0]
    colour = g.mix(1.0, g.node("ShaderNodeCombineColor", {0: grey, 1: grey, 2: grey}).outputs[0], tint, "MULTIPLY")
    colour = g.mix(g.ramp(g.noise(3.2), 0.42, 0.68), colour, g.mix(1.0, colour, (0.50, 0.40, 0.28, 1), "MULTIPLY"))
    colour = g.mix(g.math("MULTIPLY", g.ramp(g.noise(9, stretch=(1, 1, 0.3)), 0.5, 0.75), 0.6), colour, g.mix(1.0, colour, (0.30, 0.25, 0.20, 1), "MULTIPLY"))
    low = g.math("ADD", g.height(), g.math("MULTIPLY", g.math("SUBTRACT", g.noise(7), 0.5), 0.5))
    colour = g.mix(g.math("MULTIPLY", g.ramp(low, mud_top, mud_top - 0.35), 0.75), colour, MUD)
    wet = 0.0
    for centre, size in stains:
        wet = g.math("MAXIMUM", wet, g.spot(centre, size))
    colour = g.mix(g.math("MULTIPLY", wet, 0.97), colour, DRIED)
    rough = g.math("SUBTRACT", 0.93, g.math("MULTIPLY", wet, 0.25))
    crease = g.noise(15, 4, 0.55, (1, 1, 0.30))
    relief = g.math("ADD", g.math("MULTIPLY", grey, 0.07 * contrast), crease)
    return g.finish(colour, rough, relief, 0.011)


def skin_material(z_hand, z_foot):
    """Dead skin: grey and waxy, with the blood sunk into the hands and feet."""
    g = Graph("Dead skin")
    tone = g.mix(g.ramp(g.noise(24), 0.35, 0.65), (0.150, 0.128, 0.100, 1), (0.205, 0.175, 0.135, 1))
    tone = g.mix(g.math("MULTIPLY", g.ramp(g.noise(60, 6), 0.48, 0.7), 0.5), tone, (0.095, 0.070, 0.072, 1))
    drift = g.math("MULTIPLY", g.math("SUBTRACT", g.noise(16), 0.5), 0.16)
    z = g.math("ADD", g.height(), drift)
    hands = g.math("MULTIPLY", g.ramp(z, z_hand + 0.16, z_hand), g.ramp(z, z_hand - 0.30, z_hand - 0.24))
    sunk = g.math("MAXIMUM", hands, g.ramp(z, z_foot + 0.34, z_foot + 0.06))
    tone = g.mix(g.math("MULTIPLY", sunk, 0.80), tone, (0.062, 0.028, 0.040, 1))
    hollow = g.ramp(g.node("ShaderNodeNewGeometry").outputs["Pointiness"], 0.50, 0.44)
    tone = g.mix(g.math("MULTIPLY", hollow, 0.7), tone, (0.028, 0.018, 0.017, 1))
    tone = g.mix(g.math("MULTIPLY", g.ramp(g.noise(30, 7), 0.55, 0.72), 0.7), tone, MUD)
    pores = g.node("ShaderNodeTexVoronoi", {"Vector": g.at, "Scale": 420.0}, feature="DISTANCE_TO_EDGE").outputs[0]
    return g.finish(tone, g.math("ADD", 0.48, g.math("MULTIPLY", g.noise(80), 0.25)), g.math("ADD", g.math("MULTIPLY", g.ramp(pores, 0, 0.2), 0.25), g.noise(45, 6)), 0.0012)


def rope_material():
    g = Graph("Hemp")
    colour = g.mix(g.ramp(g.noise(55), 0.35, 0.65), (0.17, 0.115, 0.060, 1), (0.30, 0.225, 0.130, 1))
    colour = g.mix(g.math("MULTIPLY", g.ramp(g.node("ShaderNodeNewGeometry").outputs["Pointiness"], 0.5, 0.42), 0.8), colour, (0.035, 0.022, 0.012, 1))
    return g.finish(colour, 0.95, g.noise(420, 3), 0.0015)


def bark_material():
    g = Graph("Bark")
    colour = g.mix(0.35, g.picture(BARK + "diff_1k.png", 1.6), (0.06, 0.045, 0.034, 1))
    return g.finish(colour, 0.95, g.math("ADD", g.math("MULTIPLY", g.picture(BARK + "disp_1k.png", 1.6, True), 1.0), g.noise(40)), 0.012)


def dress():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "drape.blend"))
    scene = bpy.context.scene
    o = {n: bpy.data.objects[n] for n in ("Body", "Skin", "Shirt", "Trousers", "Sack")}
    sack = coords(o["Sack"])
    row = int(round((1.430 - 1.375) / 0.345 * 45))
    ring = sack[row * 72:(row + 1) * 72]
    middle = ring.mean(0)
    flat = np.linalg.svd(ring - middle)[2][2]
    flat *= np.sign(flat[2])
    out = ring - middle
    out /= np.linalg.norm(out, axis=1, keepdims=True)
    tie = np.argmax(out @ np.array([-0.55, 0.83, 0.0]))
    turn = np.minimum(abs(np.arange(72) - tie), 72 - abs(np.arange(72) - tie))
    loop = ring + out * ROPE * 0.75 + np.outer(0.030 * np.exp(-(turn / 9.0) ** 2), flat) + np.outer(0.022 * np.exp(-(turn / 4.0) ** 2), out[tie])
    for _ in range(4):
        loop = (np.roll(loop, 1, 0) + loop * 2 + np.roll(loop, -1, 0)) / 4
    knot = loop[tie] + out[tie] * 0.012
    # his weight settles straight under the knot
    body = coords(o["Body"])
    trunk = body[(body[:, 2] > 0.75) & (body[:, 2] < 1.35)].mean(0)
    down = Vector(trunk - knot).normalized()
    settle = down.rotation_difference(Vector((0, 0, -1))).to_matrix().to_4x4()
    place = Matrix.Translation((0, 0, -HANG)) @ settle @ Matrix.Translation(-Vector(knot))
    noose = rope_mesh("Noose", loop, closed=True)
    for x in (*o.values(), noose):
        x.data.transform(place)
    a = np.linspace(0, 11 * np.pi, 150)
    coil = 0.0235
    rope_mesh("Knot", np.stack([coil * np.cos(a), coil * np.sin(a), -HANG - 0.02 + 0.022 * a / (2 * np.pi)], 1))
    s = np.linspace(0, 1, 60)
    rope_mesh("Line", np.stack([0 * s, 0 * s, -HANG - 0.03 + (HANG - 0.09) * s], 1))
    rope_mesh("End", np.stack([0.02 + 0.05 * s, 0.02 + 0.03 * np.sin(s * 3), -HANG - 0.02 - 0.17 * s ** 1.4], 1), ROPE * 0.9)
    fixed = bough()
    bpy.data.objects.remove(o.pop("Body"))
    hv = coords(o["Skin"])
    head = coords(o["Sack"])
    face = head[np.argmin(head[:, 1])]
    z_foot = hv[:, 2].min()
    z_hand = hv[hv[:, 2] > z_foot + 0.55][:, 2].min() + 0.17
    print("FEET", round(float(z_foot), 3), "HANDS", round(float(z_hand), 3), "FACE", face.round(3))
    chest = float(coords(o["Shirt"])[:, 1].min())
    o["Shirt"].data.materials.append(cloth_material("Linen", "rough_linen", 2.2, (0.40, 0.36, 0.275, 1), -3.05, [((0.075, chest + 0.02, face[2] - 0.24), (0.075, 0.12, 0.26)), ((-0.09, chest + 0.02, -2.80), (0.05, 0.12, 0.12))]))
    o["Trousers"].data.materials.append(cloth_material("Wool", "poly_wool_herringbone", 2.0, (0.17, 0.13, 0.10, 1), -3.15, []))
    o["Sack"].data.materials.append(cloth_material("Burlap", "rough_linen", 0.9, (0.36, 0.25, 0.135, 1), -9.0, [(tuple(face + [0.01, 0.02, -0.075]), (0.042, 0.10, 0.075))], 2.2))
    o["Skin"].data.materials.append(skin_material(z_hand, z_foot))
    hemp, bark = rope_material(), bark_material()
    for x in scene.objects:
        if x.type == "MESH" and not x.data.materials:
            x.data.materials.append(bark if x.name.startswith(("Bough", "Twig")) else hemp)
        x["fixed"] = x in fixed
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "dress.blend"))
    preview(os.path.join(WORK, "dress"))


def preview(path):
    """A torch in the dark, from the trail."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 40
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    world = scene.world = bpy.data.worlds.new("Night")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.010, 0.014, 0.024, 1)
    eye = bpy.data.objects.new("Eye", bpy.data.cameras.new("Eye"))
    scene.collection.objects.link(eye)
    lamp = bpy.data.objects.new("Torch", bpy.data.lights.new("Torch", "SPOT"))
    scene.collection.objects.link(lamp)
    lamp.data.energy, lamp.data.spot_size, lamp.data.spot_blend, lamp.data.shadow_soft_size = 260, 1.1, 0.6, 0.02
    scene.camera = eye
    for name, at, to, lens, size in (("full", (1.0, -3.3, -2.7), (0, 0, -1.9), 24, (620, 1000)), ("head", (0.45, -1.25, -2.3), (0, 0, -2.15), 35, (800, 800)),
                                     ("back", (-1.6, 2.4, -2.5), (0, 0, -2.2), 28, (620, 1000)), ("hand", (1.0, -0.9, -2.75), (0.15, 0, -2.85), 35, (800, 800))):
        eye.location, eye.data.lens = at, lens
        eye.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        lamp.location = Vector(at) + Vector((0.25, 0, -0.25))
        lamp.rotation_euler = eye.rotation_euler
        scene.render.resolution_x, scene.render.resolution_y = size
        scene.render.filepath = f"{path}_{name}.png"
        bpy.ops.render.render(write_still=True)


# ------------------------------------------------------------------ 3. game
LIGHT = {"Shirt": 0.62, "Trousers": 0.45, "Sack": 0.85, "Skin": 0.30, "Line": 0.35}  # share of the faces that stays
SIZE = 4096


def join(name, parts):
    bpy.ops.object.select_all(action="DESELECT")
    for x in parts:
        x.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = parts[0].data.name = name
    return parts[0]


def game():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "dress.blend"))
    scene = bpy.context.scene
    for x in [x for x in scene.objects if x.type != "MESH"]:
        bpy.data.objects.remove(x)
    for x in list(scene.objects):
        keep = LIGHT.get(x.name)
        if keep:
            mod = x.modifiers.new("Light", "DECIMATE")
            mod.ratio = keep
            bpy.context.view_layer.objects.active = x
            bpy.ops.object.modifier_apply(modifier="Light")
    hung = join("Body", [x for x in scene.objects if not x["fixed"]])
    fixed = join("Bough", [x for x in scene.objects if x["fixed"]])
    pair = [hung, fixed]
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = hung
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0015, margin_method="FRACTION")
    bpy.ops.object.mode_set(mode="OBJECT")
    scene.render.engine = "CYCLES"
    bake = scene.render.bake
    bake.margin, bake.use_pass_direct, bake.use_pass_indirect = 8, False, False
    materials = {m for x in pair for m in x.data.materials}
    maps = {}
    for kind, samples in (("DIFFUSE", 1), ("ROUGHNESS", 1), ("NORMAL", 1), ("AO", 12)):
        side = SIZE // 2 if kind == "AO" else SIZE
        image = maps[kind] = bpy.data.images.new(kind, side, side, float_buffer=kind == "DIFFUSE")
        image.colorspace_settings.name = "Non-Color"
        for m in materials:
            node = m.node_tree.nodes.new("ShaderNodeTexImage")
            node.image = image
            m.node_tree.nodes.active = node
        scene.cycles.samples = samples
        bpy.ops.object.bake(type=kind)
        print("BAKED", kind, flush=True)
    get = lambda kind: np.array(maps[kind].pixels[:], np.float32).reshape(*maps[kind].size, 4)
    colour, ao, rough = get("DIFFUSE")[..., :3], get("AO")[..., 0], get("ROUGHNESS")[..., 0]
    colour = np.clip(colour * (0.45 + 0.55 * ao.repeat(2, 0).repeat(2, 1)[..., None]), 0, 1)
    srgb = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.maximum(colour, 1e-6) ** (1 / 2.4) - 0.055)
    half = lambda a: a.reshape(SIZE // 2, 2, SIZE // 2, 2, -1).mean((1, 3))
    files = {"BaseColor": srgb, "ORM": np.stack([ao, half(rough)[..., 0], 0 * ao], 2), "Normal": get("NORMAL")[..., :3]}
    low = Graph("HangedBody")
    node = {}
    for key, a in files.items():
        # Godot cannot read Blender's sRGB JPEGs, so every map is saved as plain numbers.
        image = bpy.data.images.new(f"HangedBody_{key}", a.shape[1], a.shape[0])
        image.colorspace_settings.name = "Non-Color"
        image.pixels.foreach_set(np.dstack([a, np.ones(a.shape[:2])]).astype(np.float32).ravel())
        image.filepath_raw = os.path.join(WORK, f"HangedBody_{key}.jpg")
        image.file_format = "JPEG"
        image.save(quality=90)
        image = bpy.data.images.load(image.filepath_raw)
        image.name = key
        image.colorspace_settings.name = "sRGB" if key == "BaseColor" else "Non-Color"
        node[key] = low.node("ShaderNodeTexImage", image=image).outputs[0]
    orm = low.node("ShaderNodeSeparateColor", {0: node["ORM"]})
    shader = low.node("ShaderNodeBsdfPrincipled", {"Base Color": node["BaseColor"], "Roughness": orm.outputs[1], "Metallic": orm.outputs[2],
                                                   "Normal": low.node("ShaderNodeNormalMap", {"Color": node["Normal"]}).outputs[0]})
    low.node("ShaderNodeOutputMaterial", {0: shader.outputs[0]})
    low.material.use_backface_culling = False
    for x in pair:
        x.data.materials.clear()
        x.data.materials.append(low.material)
        x.data.polygons.foreach_set("material_index", np.zeros(len(x.data.polygons), int))
        print("TRIANGLES", x.name, sum(len(f.vertices) - 2 for f in x.data.polygons))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "game.blend"))
    bpy.ops.export_scene.gltf(filepath=os.path.join(WORK, "HangedBody.glb"), use_selection=True, export_tangents=True, export_animations=False, export_extras=False)


{"drape": drape, "dress": dress, "game": game}[STAGE]()
