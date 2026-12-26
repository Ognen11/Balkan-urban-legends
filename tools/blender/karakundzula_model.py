"""Build the Karakundzula: sculpt, game mesh, painted skin, teeth, eyes, claws and hair. Nothing comes from outside.

    blender -b --python tools/blender/karakundzula_model.py -- <model.blend>

Then run karakundzula_rig.py on the result, and karakundzula_clips.py on that.
"""
import bpy
import bmesh
import math
import os
import sys
import time
import numpy as np
from concurrent.futures import ThreadPoolExecutor
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import karakundzula_sculpt as S  # noqa: E402
from karakundzula_sculpt import V, gauss, noise, ramp, unit  # noqa: E402

out = sys.argv[sys.argv.index('--') + 1]
RES = 4096
rng = np.random.default_rng(66)
began = time.time()
say = lambda *a: print('MODEL %5.1f' % (time.time() - began), *a, flush=True)
mix = lambda a, b, t: a + (b - a) * t


def read(mesh, what='co'):
    a = np.empty(len(mesh.vertices) * 3, 'f')
    mesh.vertices.foreach_get(what, a)
    return a.reshape(-1, 3).astype(float)


def make(name, points, faces, colour=None, material=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(np.asarray(points).tolist(), [], [list(map(int, f)) for f in faces])
    mesh.shade_smooth()
    if colour is not None:
        mesh.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT').data.foreach_set(
            'color', np.c_[colour, np.ones(len(colour))].astype('f').ravel())
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    if material:
        mesh.materials.append(material)
    return thing


def only(thing):
    bpy.ops.object.select_all(action='DESELECT')
    thing.select_set(True)
    bpy.context.view_layer.objects.active = thing


def attribute(mesh, name, values):
    kind = 'FLOAT_VECTOR' if values.ndim == 2 else 'FLOAT'
    mesh.attributes.new(name, kind, 'POINT').data.foreach_set('vector' if values.ndim == 2 else 'value', values.astype('f').ravel())


def material(name, colour=(.5, .5, .5), rough=.5, vertex=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Base Color'].default_value = (*colour, 1)
    shader.inputs['Roughness'].default_value = rough
    if vertex:
        node = m.node_tree.nodes.new('ShaderNodeVertexColor')
        node.layer_name = 'Col'
        m.node_tree.links.new(node.outputs[0], shader.inputs['Base Color'])
    return m, shader


# ---- body

def game_mesh():
    parts = []
    for name, (points, quads), wanted in zip(('KK_Body', 'Head'), S.mesh(), (46000, 36000)):
        part = make(name, points, quads)
        only(part)
        thin = part.modifiers.new('Thin', 'DECIMATE')
        thin.ratio = wanted / (2 * len(quads))
        part.modifiers.new('Triangles', 'TRIANGULATE')
        bpy.ops.object.modifier_apply(modifier='Thin')
        bpy.ops.object.modifier_apply(modifier='Triangles')
        if True:
            bpy.ops.object.mode_set(mode='EDIT')
            bpy.ops.mesh.select_all(action='SELECT')
            bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=.002)
            bpy.ops.object.mode_set(mode='OBJECT')
        parts.append(part)
        say(name, len(part.data.polygons), 'faces')
    body, head = parts
    # smart_project fills the unit square with each part: bring both to the same scale, then favour head and hands
    for part, favour in ((body, 1.0), (head, 1.9)):
        mesh = part.data
        uv = np.empty(len(mesh.loops) * 2, 'f')
        layer = mesh.uv_layers.active.data
        layer.foreach_get('uv', uv)
        uv = uv.reshape(-1, 2)
        t = uv.reshape(-1, 3, 2)
        a, b = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
        flat = np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]).sum() / 2
        real = sum(p.area for p in mesh.polygons)
        uv *= math.sqrt(real / flat) * favour
        layer.foreach_set('uv', uv.ravel())
    only(body)
    head.select_set(True)
    bpy.ops.object.join()
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, margin=.0015)
    bpy.ops.object.mode_set(mode='OBJECT')
    body.data.name = 'KK_Body'
    return body


def form(mesh, p, n):
    """How far each point stands out from its surroundings: bone 1, hollow -1."""
    edges = np.empty(len(mesh.edges) * 2, int)
    mesh.edges.foreach_get('vertices', edges)
    a, b = edges.reshape(-1, 2).T
    degree = np.bincount(edges, minlength=len(p))[:, None]
    smooth = p.copy()
    for _ in range(40):
        total = np.zeros_like(p)
        np.add.at(total, a, smooth[b])
        np.add.at(total, b, smooth[a])
        smooth = (smooth + total / degree) / 2
    lift = ((p - smooth) * n).sum(1)
    return np.clip(lift / np.percentile(np.abs(lift), 90), -1, 1)


def cells(p, size, seed):
    """Distance to the nearest and second nearest scattered point, in cells, and that cell's own random number."""
    table = np.random.default_rng(seed).random((8192, 4)).astype('f')
    q = (p / size).astype('f')
    base = np.floor(q)
    first, second, who = np.full(len(p), 9, 'f'), np.full(len(p), 9, 'f'), np.zeros(len(p), 'f')
    for c in np.ndindex(3, 3, 3):
        cell = base + np.array(c, 'f') - 1
        i = cell.astype(np.int64)
        t = table[(i[:, 0] * 73856093 ^ i[:, 1] * 19349663 ^ i[:, 2] * 83492791) & 8191]
        d = np.sqrt(((cell + t[:, :3] - q) ** 2).sum(1))
        near = d < first
        second = np.where(near, first, np.minimum(second, d))
        who = np.where(near, t[:, 3], who)
        first = np.where(near, d, first)
    return first, second, who


def decay(p):
    """How frostbitten and dead the flesh is: hands and feet are black, and it creeps up the limbs."""
    x, z = np.abs(p[:, 0]), p[:, 2]
    arm = ramp(x, .255, .275) * ramp(-z, -1.02, -.62)
    leg = ramp(-z, -.46, -.08) * ramp(-x, -.33, -.30)
    return np.maximum(arm, leg)


def paint(p, bone, open_):
    """Colour (linear), height in metres and roughness of the skin at points of the unwarped body."""
    x, y, z = p.T
    a = np.abs(x)
    n1, n2, n3 = noise(p, .060, 1), noise(p, .021, 2), noise(p, .0075, 3)
    n4, n5 = noise(p, .0028, 4), noise(p, .0011, 5)
    fbm = .5 * n1 + .3 * n2 + .2 * n3
    head = ramp(z, 1.79, 1.83) * ramp(-a, -.13, -.11)
    front = ramp(-y, .02, .07)
    h = .00020 * n3 + .00016 * n4 + .00007 * n5

    # skin like crumpled wet paper, pulled lengthways down the limbs
    long = p * [1, 1, .28]
    crepe = 1 - np.abs(noise(long + .004 * n2[:, None], .0085, 6))
    crepe2 = 1 - np.abs(noise(p + .002 * n3[:, None], .0040, 7))
    h -= .00055 * crepe ** 5 * (.4 + .6 * ramp(n1, -.3, .4)) + .00030 * crepe2 ** 6
    d1, d2, _ = cells(p, .0034, 8)
    h -= .00016 * np.exp(-((d2 - d1) / .10) ** 2)

    # folds round the sockets, out of the torn corners of the mouth, over the brow and across the lips
    eye = np.hypot(a + S.EYE[0], (z - S.EYE[2]) * 1.15)
    h += .00055 * np.sin(eye * 2 * np.pi / .0047 + 2.2 * n2) * gauss(eye - .029, .010) * head * front
    corner = np.sqrt((a - .070) ** 2 + (z - 1.968) ** 2 + (y + .045) ** 2)
    h += .00075 * np.sin(np.arctan2(z - 1.968, -(y + .045)) * 24 + 2.5 * n2) * np.exp(-corner / .030) * ramp(corner, .004, .012) * head
    h += .00055 * np.sin(z * 2 * np.pi / .0115 + 2.6 * n2 + 14 * a) * ramp(z, 2.058, 2.072) * ramp(-z, -2.13, -2.11) * front * head
    r, t = S.mouth_at(x, y)
    up, low = S.lips(t)
    lip = np.minimum(np.abs(z - up), np.abs(z - low))
    around = head * ramp(1.12 - np.abs(t), 0, .1) * ramp(-y, .0, .02)
    h += .00060 * np.sin(t * 85 + 3 * n2) * np.exp(-lip / .010) * around
    neck = ramp(z, 1.62, 1.68) * ramp(-z, -1.86, -1.80) * ramp(-a, -.12, -.09)
    h += .00040 * np.sin(np.arctan2(x, -(y - .02)) * 34 + 3 * n1 + 1.5 * n2) * neck
    # creases over every knuckle
    q = np.c_[-a, y, z]
    grip = np.zeros(len(p))
    here = (a > .30) & (z < .66)
    for joints in [S.finger(c, l) for _, c, l in S.FINGERS] + [S.thumb()]:
        for i in (0, 1, 2):
            axis = unit(joints[i + 1] - joints[i])
            rel = q[here] - joints[i]
            s = rel @ axis
            off = np.linalg.norm(rel - s[:, None] * axis, axis=1)
            grip[here] += np.sin(s * 2 * np.pi / .0031 + 1.5 * n3[here]) * gauss(s, .0065) * ramp(-off, -.022, -.014)
    h += .00045 * grip

    # veins: black branching cords under thin skin
    v = p + .010 * np.c_[n2, noise(p, .021, 12), noise(p, .021, 13)]
    vein = np.maximum(gauss(noise(v * [1, 1, .6], .052, 14), .040), .75 * gauss(noise(v * [1, 1, .7], .026, 15), .055))
    vein = vein * ramp(noise(p, .11, 16), -.35, .15) * ramp(bone, -.9, .3)
    h += .00050 * vein

    # colour: bloodless grey, livid and yellow in patches, whiter where bone presses through
    colour = np.tile(V(.128, .112, .096), (len(p), 1))
    lay = lambda tone, amount: mix(colour, np.asarray(tone, float), np.clip(amount, 0, 1)[:, None])
    colour = lay((.078, .050, .062), .75 * ramp(fbm, .02, .32))
    colour = lay((.115, .105, .055), .60 * ramp(noise(p, .080, 17) + .3 * n2, .15, .5))
    colour = lay((.215, .190, .160), .55 * ramp(bone, .15, .9))
    colour = lay((.050, .032, .036), .70 * ramp(-bone, .15, 1.0))
    colour *= (1 + .16 * n3 + .13 * n4 + .10 * n5)[:, None]
    colour = lay((.030, .026, .042), .72 * vein)
    colour *= (1 - .45 * crepe ** 6)[:, None]
    speck = cells(p, .011, 18)
    colour = lay((.030, .020, .016), .8 * (speck[0] < .10 + .14 * speck[2]) * (speck[2] > .55))
    rough = .56 + .10 * n3 - .06 * vein

    # sores that never closed
    d1, d2, who = cells(p + .004 * np.c_[n2, n3, n2], .040, 19)
    size = .30 * ramp(who, .80, 1.0) * (1 + .35 * n3 + .25 * n4)
    raw = ramp(size - d1, .0, .05) * (who > .80)
    ring = gauss(d1 - size, .055) * (who > .80)
    colour = lay((.105, .070, .035), .7 * ring)
    colour = lay((.110, .014, .010), raw)
    colour = lay((.030, .004, .004), raw * ramp(n4 + n3, .1, .7))
    h += .0010 * ring - .0013 * raw + .0005 * raw * n4
    rough = mix(rough, .20, .8 * raw)

    # dead black hands and feet, split open
    dead = np.clip(1.35 * decay(p) + .30 * fbm, 0, 1) * (decay(p) > 0)
    dead = dead * dead * (3 - 2 * dead)
    colour = lay(V(.016, .013, .014), .95 * dead) * (1 + .35 * (dead * n3))[:, None]
    d1, d2, _ = cells(p * [1, 1, .55] + .002 * n3[:, None], .0125, 20)
    split = gauss(d2 - d1, .045) * dead * ramp(n1 + n2, -.2, .3)
    h -= .0011 * split
    colour = lay((.085, .010, .007), .8 * split)
    rough = mix(rough, .40 + .15 * n3, dead)

    # sockets bruised black, lids raw
    colour = lay((.018, .010, .013), .92 * np.exp(-(eye / .031) ** 4) * head * front)
    colour = lay((.055, .008, .008), .85 * gauss(eye - .0150, .0030) * head * ramp(-y, .10, .115))

    # mouth: rotten gums, black at the back, and old blood down the chin, neck and chest
    inside = head * ramp(up + .003 - z, 0, .003) * ramp(z - low + .003, 0, .003) * (np.abs(t) < 1.0) * (y < .03)
    gums = np.array([.062, .010, .011]) * (1 + .5 * n3 + .3 * n4)[:, None]
    gums = mix(gums, np.array([.022, .008, .010]), ramp(n2 + .6 * n3, .0, .5)[:, None])
    gums = gums * ramp(r, .35, .80)[:, None]
    wet = gauss(lip, .0045) * around * .9
    colour = lay((.042, .006, .006), wet)
    colour = mix(colour, gums, inside[:, None])
    h += .0004 * inside * n3
    rough = mix(rough, .16, np.maximum(inside, .7 * wet))
    fall = ramp(-z, -1.90, -1.84) * np.exp(-np.maximum(1.80 - z, 0) / .20) * ramp(-y, .0, .03) * ramp(-a, -.115, -.05)
    run = noise(np.c_[x + .006 * n1, y * .4, z * .05], .0075, 21) + .5 * noise(np.c_[x, y * .4, z * .10], .0032, 22)
    run = ramp(run, .28 - .30 * ramp(z, 1.79, 1.86), .62) * fall
    colour = lay((.040, .005, .004), .92 * run)
    h += .00025 * run
    rough = mix(rough, .26, .75 * run)

    colour *= mix(.70, 1.0, np.maximum(dead, raw))[:, None]

    # filth settles where nothing wipes it off
    colour *= mix(.30, 1.0, np.clip(open_, 0, 1) ** 1.2)[:, None]
    return np.clip(colour, .003, 1), h, np.clip(rough, .08, 1)


def paint_body(body, rest):
    """Bake where every texel lies on the unwarped body, paint there, and turn the height into a normal map."""
    mesh = body.data
    p, n = read(mesh), read(mesh, 'normal')
    attribute(mesh, 'Rest', rest)
    attribute(mesh, 'Bone', form(mesh, p, n) * .5 + .5)
    skin, shader = material('KK_Body')
    mesh.materials.clear()
    mesh.materials.append(skin)
    nodes, links = skin.node_tree.nodes, skin.node_tree.links
    output = next(k for k in nodes if k.type == 'OUTPUT_MATERIAL')
    emit = nodes.new('ShaderNodeEmission')
    links.new(emit.outputs[0], output.inputs['Surface'])
    target = nodes.new('ShaderNodeTexImage')
    nodes.active = target
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 1
    only(body)

    def bake(kind, size, deep):
        target.image = bpy.data.images.new('bake', size, size, float_buffer=deep)
        target.image.colorspace_settings.name = 'Non-Color'
        bpy.ops.object.bake(type=kind, margin=6)
        a = np.empty(size * size * 4, 'f')
        target.image.pixels.foreach_get(a)
        bpy.data.images.remove(target.image)
        return a.reshape(-1, 4)

    where = nodes.new('ShaderNodeAttribute')
    where.attribute_name = 'Rest'
    links.new(where.outputs['Vector'], emit.inputs['Color'])
    place = bake('EMIT', RES, True)[:, :3].copy()
    say('baked places')
    bone, shade, pack = nodes.new('ShaderNodeAttribute'), nodes.new('ShaderNodeAmbientOcclusion'), nodes.new('ShaderNodeCombineColor')
    bone.attribute_name = 'Bone'
    shade.samples, shade.inputs['Distance'].default_value = 24, .09
    links.new(bone.outputs['Fac'], pack.inputs[0])
    links.new(shade.outputs['AO'], pack.inputs[1])
    links.new(pack.outputs[0], emit.inputs['Color'])
    scene.cycles.samples = 2
    half = bake('EMIT', RES // 2, False).reshape(RES // 2, RES // 2, 4)[..., :2]
    say('baked hollows')
    half = half.repeat(2, 0).repeat(2, 1).reshape(-1, 2)
    used = np.flatnonzero(np.abs(place).sum(1) > 1e-6)
    colour = np.zeros((RES * RES, 3), 'f') + .02
    height, rough = np.full(RES * RES, .5, 'f'), np.full(RES * RES, .6, 'f')

    def work(rows):
        c, h, r = paint(place[rows].astype(float), half[rows, 0] * 2.0 - 1, half[rows, 1])
        colour[rows], height[rows], rough[rows] = c, .5 + h * 200, r
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(work, np.array_split(used, max(1, len(used) // 60000))))
    say('painted', len(used), 'texels')
    del place

    def image(name, data, size, space):
        img = bpy.data.images.new(name, size, size)
        img.colorspace_settings.name = space
        img.pixels.foreach_set(np.c_[data, np.ones(len(data), 'f')].astype('f').ravel())
        img.pack()
        return img
    encoded = np.where(colour <= .0031308, colour * 12.92, 1.055 * np.maximum(colour, 1e-6) ** (1 / 2.4) - .055)
    albedo = image('KK_Body_Albedo', encoded, RES, 'sRGB')
    del encoded, colour
    small = lambda a: a.reshape(RES // 2, 2, RES // 2, 2).mean((1, 3)).ravel()
    orm = image('KK_Body_ORM', np.stack([small(half[:, 1]) ** 1.3, small(rough), np.zeros(RES * RES // 4, 'f')], 1), RES // 2, 'Non-Color')

    bumps = bpy.data.images.new('height', RES, RES, float_buffer=True)
    bumps.colorspace_settings.name = 'Non-Color'
    bumps.pixels.foreach_set(np.repeat(height, 4))
    source, bump = nodes.new('ShaderNodeTexImage'), nodes.new('ShaderNodeBump')
    source.image = bumps
    bump.inputs['Strength'].default_value, bump.inputs['Distance'].default_value = 1, .005
    links.new(source.outputs[0], bump.inputs['Height'])
    links.new(bump.outputs[0], shader.inputs['Normal'])
    links.new(shader.outputs[0], output.inputs['Surface'])
    scene.cycles.samples = 1
    normal = image('KK_Body_Normal', bake('NORMAL', RES, False)[:, :3], RES, 'Non-Color')
    say('baked normals')
    for node in (emit, target, where, bone, shade, pack, source, bump):
        nodes.remove(node)
    bpy.data.images.remove(bumps)
    texture = {}
    for img in (albedo, normal, orm):
        texture[img.name] = nodes.new('ShaderNodeTexImage')
        texture[img.name].image = img
    links.new(texture['KK_Body_Albedo'].outputs[0], shader.inputs['Base Color'])
    bend = nodes.new('ShaderNodeNormalMap')
    links.new(texture['KK_Body_Normal'].outputs[0], bend.inputs['Color'])
    links.new(bend.outputs[0], shader.inputs['Normal'])
    split = nodes.new('ShaderNodeSeparateColor')
    links.new(texture['KK_Body_ORM'].outputs[0], split.inputs[0])
    links.new(split.outputs[1], shader.inputs['Roughness'])
    links.new(split.outputs[2], shader.inputs['Metallic'])
    group = bpy.data.node_groups.new('glTF Material Output', 'ShaderNodeTree')  # where the exporter looks for occlusion
    group.interface.new_socket('Occlusion', in_out='INPUT', socket_type='NodeSocketFloat')
    node = nodes.new('ShaderNodeGroup')
    node.node_tree = group
    links.new(split.outputs[0], node.inputs['Occlusion'])
    for name in ('Rest', 'Bone'):
        mesh.attributes.remove(mesh.attributes[name])


# ---- teeth, eyes, claws, and what still holds the cheeks together

class Tubes:
    """Collects closed tubes with their own colours into one mesh."""

    def __init__(self):
        self.points, self.faces, self.colours, self.count = [], [], [], 0

    def add(self, rings, colours):
        rings = np.asarray(rings, float)
        many, sides = rings.shape[:2]
        base = self.count + np.arange(many * sides).reshape(many, sides)
        for a, b in zip(base, base[1:]):
            self.faces += [(a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]) for i in range(sides)]
        self.faces += [tuple(base[0][::-1]), tuple(base[-1])]
        self.points.append(rings.reshape(-1, 3))
        self.colours.append(np.asarray(colours, float).reshape(-1, 3))
        self.count += many * sides

    def build(self, name, mat):
        thing = make(name, S.warp(np.concatenate(self.points)), self.faces, np.clip(np.concatenate(self.colours), .002, 1), mat)
        edit = bmesh.new()
        edit.from_mesh(thing.data)
        bmesh.ops.recalc_face_normals(edit, faces=edit.faces)
        edit.to_mesh(thing.data)
        edit.free()
        return thing


def teeth():
    """Long human teeth out of shrunken gums, crowded, stained and broken, with dog teeth among them."""
    tubes = Tubes()
    ring = np.linspace(0, 2 * np.pi, 14, endpoint=False)
    for upper in (True, False):
        t = -.86
        while t < .86:
            far = abs(t)
            dog = .30 < far < .42
            wide = (.0070 if upper else .0060) * rng.uniform(.80, 1.18) * (1 - .25 * far)
            step = (2 * wide + rng.uniform(-.0024, .0008)) / (.074 * S.MOUTH_T)
            t += step / 2
            fate = rng.random()
            if fate < .09 and not dog:
                t += step / 2
                continue
            long = (.029 if upper else .024) * rng.uniform(.80, 1.20) * (1 - .45 * far ** 2)
            if dog:
                long *= 1.55
            broken = .09 < fate < .24 and not dog
            if broken:
                long *= rng.uniform(.35, .65)
            up, low = S.lips(t)
            root = S.mouth_point(t, .835 + rng.normal(0, .025), up + .004 if upper else low - .004)
            out_ = unit(S.mouth_point(t, 1, 0) - S.mouth_point(t, 0, 0))
            down = unit(V(0, 0, -1 if upper else 1) + out_ * rng.normal(.10, .10) + np.cross(out_, V(0, 0, 1)) * rng.normal(0, .13))
            side = unit(np.cross(down, out_))
            turn = rng.normal(0, .22)
            side, face = side * np.cos(turn) + out_ * np.sin(turn), out_ * np.cos(turn) - side * np.sin(turn)
            rings, colours = [], []
            tone, rot = rng.uniform(.45, .85), rng.random() ** 1.4
            chip = rng.uniform(-.5, .5, 14) * (.22 if broken else .035)
            for s in np.linspace(0, 1, 10):
                if dog:
                    w, d = wide * .95 * (1 - s ** 2.2) ** .8 + .0004, wide * .85 * (1 - s ** 2) ** .8 + .0004
                else:
                    w = wide * (.70 + .34 * np.sin(np.pi * min(s * .62 + .02, .5)))
                    d = wide * .62 * (1 - .72 * s ** 1.5)
                    if s == 1:
                        w, d = w * .82, d * .5
                curve = .0035 * np.sin(s * 2.2) - (.004 * s * s if dog else 0)
                e = lambda v: np.sign(v) * np.abs(v) ** .8
                rings.append(root + down * (s * long) + out_ * curve + side * (e(np.cos(ring)) * w)[:, None]
                             + face * (e(np.sin(ring)) * d)[:, None] + down * (chip * long * s ** 6)[:, None])
                ivory = V(.34, .240, .115) * tone
                foul = np.clip((1 - s * 1.7) ** 1 * .9 + .75 * rot + .30 * rng.random(14) - .1, 0, 1)
                c = mix(ivory, V(.060, .026, .012), np.clip(foul, 0, 1)[:, None])
                if broken and s > .85:
                    c = c * .25
                c = c * (1 - .35 * (np.sin(ring * 5 + rot * 9) > .75) * (s > .15))[:, None]
                colours.append(c)
            rings[0] = root + (rings[0] - root) * .8
            tubes.add(rings, colours)
            t += step / 2
    return tubes.build('KK_Teeth', material('KK_Teeth', rough=.24, vertex=True)[0])


def strands():
    """Shreds of cheek still hanging across the torn corners, and strings of spit between the jaws."""
    tubes = Tubes()
    ring = np.linspace(0, 2 * np.pi, 7, endpoint=False)

    def string(a, b, thick, thin, sag, tone):
        line = np.linspace(0, 1, 12)
        path = a + (b - a) * line[:, None] + sag * np.sin(np.pi * line)[:, None]
        path += rng.normal(0, .0007, path.shape) * np.sin(np.pi * line)[:, None]
        width = thin + (thick - thin) * np.abs(line * 2 - 1) ** 2.2
        axis = unit(b - a)
        u = unit(np.cross(axis, V(.3, 1, .2)))
        v = np.cross(axis, u)
        tubes.add([q + w * (np.cos(ring)[:, None] * u + .6 * np.sin(ring)[:, None] * v) for q, w in zip(path, width)],
                  [np.tile(np.asarray(tone) * rng.uniform(.6, 1.2), (7, 1)) for _ in line])
    for side in (-1, 1):
        for t in ((.60, .74, .83, .90) if side > 0 else (.68, .80, .93)):
            t2 = t + rng.uniform(-.07, .04)
            top_, bottom = S.mouth_point(side * t, .97, S.lips(t)[0] + .003), S.mouth_point(side * t2, .97, S.lips(t2)[1] - .003)
            string(top_, bottom, rng.uniform(.0035, .0060), rng.uniform(.0008, .0020), V(-side * .002, .002, 0), (.090, .022, .018))
    for t, t2 in ((-.36, -.31), (-.12, -.17), (.05, .09), (.34, .37), (.47, .43)):
        a, b = S.mouth_point(t, .84, S.lips(t)[0] - .022), S.mouth_point(t2, .84, S.lips(t2)[1] + .018)
        string(a, b, .0014, .00035, V(0, -.001, 0), (.16, .13, .11))
    return tubes.build('KK_Sinew', material('KK_Sinew', rough=.12, vertex=True)[0])


def eyes():
    """Eyeballs flooded with blood round a clouded iris and a pinhole pupil."""
    ball = bmesh.new()
    for side in (1, -1):
        c = S.EYE * [side, 1, 1]
        new = bmesh.ops.create_uvsphere(ball, u_segments=32, v_segments=22, radius=S.EYE_R * (1 if side > 0 else 1.05))['verts']
        for vert in new:
            vert.co = Vector(S.warp(c[None])[0]) + vert.co
    mat, shader = material('KK_Eye', rough=.05)
    mesh = bpy.data.meshes.new('KK_Eyes')
    ball.to_mesh(mesh)
    mesh.shade_smooth()
    mesh.materials.append(mat)
    thing = bpy.data.objects.new('KK_Eyes', mesh)
    bpy.context.scene.collection.objects.link(thing)
    p = read(mesh)
    c = np.where(p[:, :1] < 0, S.warp((S.EYE * [1, 1, 1])[None]), S.warp((S.EYE * [-1, 1, 1])[None]))
    q = (p - c) / S.EYE_R / 1.06
    loops = np.empty(len(mesh.loops), int)
    mesh.loops.foreach_get('vertex_index', loops)
    # they do not look quite the same way
    aim = np.where(p[:, 0] < 0, .06, -.10)
    uv = np.c_[(q[:, 0] + aim * 1.0) * .5 + .5, q[:, 2] * .5 + .5]
    uv[q[:, 1] > .1] = (.02, .02)
    mesh.uv_layers.new(name='UVMap').data.foreach_set('uv', np.clip(uv, .01, .99)[loops].astype('f').ravel())
    size = 1024
    v, u = np.mgrid[0:size, 0:size]
    x, y = (u + .5) / size * 2 - 1, (v + .5) / size * 2 - 1
    r, angle = np.hypot(x, y), np.arctan2(y, x)
    flat = np.c_[x.ravel(), y.ravel(), np.zeros(size * size)]
    n1, n2 = noise(flat, .22, 31).reshape(size, size), noise(flat, .06, 32).reshape(size, size)
    fibre = noise(np.c_[np.cos(angle).ravel() * 14, np.sin(angle).ravel() * 14, r.ravel() * 2.0], 1, 33).reshape(size, size)
    vein = gauss(noise(np.c_[(angle * 5).ravel(), (r * 2.2 + .25 * n1).ravel(), np.zeros(size * size)], 1, 34).reshape(size, size), .07)
    white = mix(V(.105, .016, .010), V(.040, .003, .003), ramp(r + .30 * n1, .38, .75)[..., None])
    white = mix(white, V(.012, .001, .002), (.85 * vein)[..., None])
    iris = V(.40, .38, .34) * (.62 + .30 * fibre + .18 * n2)[..., None]
    iris = mix(iris, V(.12, .085, .07), ramp(r + .05 * n2, .19, .31)[..., None])
    c = mix(iris, white, ramp(r + .03 * n2, .28, .36)[..., None])
    c = c * (1 - .45 * gauss(r - .315, .030))[..., None] * ramp(r, .050, .072)[..., None]
    c = c * mix(.10, 1, ramp(-r, -.92, -.60))[..., None] * mix(1, .45, ramp(y, .15, .55))[..., None]
    c = np.where(c <= .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - .055)
    image = bpy.data.images.new('KK_Eye_Albedo', size, size)
    image.pixels.foreach_set(np.dstack([np.clip(c, 0, 1), np.ones((size, size))]).astype('f').ravel())
    image.pack()
    node = mat.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = image
    mat.node_tree.links.new(node.outputs[0], shader.inputs['Base Color'])
    return thing


def claws():
    """Thick splitting nails grown into hooks."""
    tubes = Tubes()
    ring = np.linspace(0, 2 * np.pi, 10, endpoint=False)
    fingers = [S.finger(c, l) for _, c, l in S.FINGERS] + [S.thumb()]
    tips = [(j[-2], j[-1], .0062, .058, S.HAND_N) for j in fingers] + [(a, b, r * .62, .034, V(0, 0, -1)) for a, b, r in S.toes()]
    for side in (1, -1):
        for a, b, radius, long, down in tips:
            flip = V(side, 1, 1)
            way, curl = unit(b - a), unit(down - unit(b - a) * (down @ unit(b - a)))
            across = np.cross(way, curl)
            long = long * rng.uniform(.62, 1.15)
            start, bend = b - way * .014 - curl * radius * .45, rng.uniform(.35, .75)
            rings, colours = [], []
            tone = rng.uniform(.6, 1.2)
            for s in np.linspace(0, 1, 11):
                w = radius * (1.12 * (1 - s ** 1.8) ** .75 + .04) * (1 + .10 * np.sin(s * 40))
                middle = start + way * long * s + curl * long * bend * s * s
                rings.append((middle + np.cos(ring)[:, None] * across * w + np.sin(ring)[:, None] * curl * w * .62) * flip)
                grain = rng.uniform(.7, 1.2, 10)[:, None]
                colours.append(mix(V(.055, .036, .020), V(.014, .010, .008), ramp(s, .15, .8)) * tone * grain)
            tubes.add(rings, colours)
    return tubes.build('KK_Claws', material('KK_Claws', rough=.38, vertex=True)[0])


# ---- hair

def hair_atlas():
    """Four locks of matted hair side by side, roots at the bottom."""
    size, wide = 1024, 256
    y = (np.arange(size) + .5) / size
    colour, alpha = np.zeros((size, size, 3)), np.zeros((size, size))
    x = np.arange(wide)[None]
    for lock in range(4):
        for _ in range((26, 20, 15, 11)[lock]):
            a, b = rng.uniform(.10, .90) * wide, (.5 + rng.normal(0, .17)) * wide
            end = rng.uniform(.55, 1.0)
            t = np.clip(y / end, 0, 1)
            middle = a + (b - a) * t ** 1.3 + rng.normal(0, 9) * np.sin(t * np.pi * rng.uniform(1, 2.6))
            half = rng.uniform(1.5, 3.6) * (1 - t) ** .5 + .55
            cover = np.clip(half[:, None] - np.abs(x - middle[:, None]) + .5, 0, 1) * (y < end)[:, None]
            tone = rng.uniform(.5, 1.5) * (.012 + .016 * t)
            round_ = 1 - .55 * np.clip(np.abs(x - middle[:, None]) / half[:, None], 0, 1)
            part = slice(lock * wide, (lock + 1) * wide)
            over = cover > alpha[:, part] * .98
            colour[:, part][over] = ((tone[:, None] * round_)[..., None] * V(1.05, .97, .90))[over]
            alpha[:, part] = np.maximum(alpha[:, part], cover)
    colour[alpha == 0] = .012
    colour = np.where(colour <= .0031308, colour * 12.92, 1.055 * np.maximum(colour, 1e-6) ** (1 / 2.4) - .055)
    image = bpy.data.images.new('KK_FurCards', size, size, alpha=True)
    image.alpha_mode = 'CHANNEL_PACKED'
    image.pixels.foreach_set(np.dstack([colour, alpha]).astype('f').ravel())
    image.pack()
    mat, shader = material('KK_FurCards', rough=.5)
    node = mat.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = image
    mat.node_tree.links.new(node.outputs[0], shader.inputs['Base Color'])
    clip = mat.node_tree.nodes.new('ShaderNodeMath')
    clip.operation = 'GREATER_THAN'
    clip.inputs[1].default_value = .4
    mat.node_tree.links.new(node.outputs[1], clip.inputs[0])
    mat.node_tree.links.new(clip.outputs[0], shader.inputs['Alpha'])
    return mat


ALONG = (0, .13, .29, .48, .72, 1)  # cross-sections of a lock
JOINTS = len(ALONG)


def hair(body, rest):
    """Locks that hang from the skin and lie on it. Thick on the scalp, back and limbs, with bald patches between."""
    mesh = body.data
    p, n = read(mesh), read(mesh, 'normal')
    tri = np.empty(len(mesh.polygons) * 3, int)
    mesh.polygons.foreach_get('vertices', tri)
    tri = tri.reshape(-1, 3)
    tree = BVHTree.FromPolygons(p.tolist(), tri.tolist())
    middle = rest[tri].mean(1)
    facing = n[tri].mean(1)
    area = np.linalg.norm(np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]]), axis=1) / 2
    x, y, z = middle.T
    a = np.abs(x)
    patch = noise(middle, .075, 41) + .5 * noise(middle, .028, 42)
    grown = ramp(patch, -.42, -.12)
    r, t = S.mouth_at(x, y)
    head = (z > 1.80) & (a < .13)
    line = 2.095 + .25 * a - 1.05 * np.maximum(y + .060, 0)  # the hairline drops towards the nape
    scalp = head * ramp(z - line, -.012, .02) * ramp(noise(middle, .045, 43) + .4 * noise(middle, .015, 44), -.22, .12)
    back = ramp(y, .045, .10) * ramp(z, .90, 1.05) * (z < 1.83) * (a < .34)
    yoke = ramp(z, 1.585, 1.625) * (z < 1.83) * ramp(y, -.045, .02) * (a < .36)
    arm = (a > .29) * ramp(z, .73, .84) * (z < 1.60) * ramp(y - .0 + .25 * (a - .33), -.02, .05)
    leg = (z < .93) * ramp(z, .10, .17) * (a < .30) * mix(.35, 1, ramp(np.abs(facing[:, 0]) + facing[:, 1], -.1, .5))
    loin = gauss(z - .925, .035) * ramp(-a, -.12, -.08) * (y < .03)
    stray = (~head) * ramp(facing[:, 2] * 0 + 1, 0, 1) * (z > .2) * ~((a > .3) & (z < .70))
    beard = head * (z < 1.90) * (r > 1.0) * ramp(-z, -1.88, -1.85) * (y > -.12)
    hand = (a > .245) & (z < .75)
    leg, stray = leg * ~hand, stray * ~hand
    points, colours, normals = [], [], []
    tones = form(mesh, p, n)[tri].mean(1)
    for where, count, long, spread, wide, lift in (
            (scalp, 1000, .36, .40, .017, .10), (np.maximum(back, yoke) * grown, 5200, .150, .35, .021, .55),
            (yoke * grown, 900, .24, .3, .022, .5), (arm * grown, 4200, .105, .4, .017, .55),
            (leg * grown, 4300, .090, .4, .017, .55), (loin, 700, .17, .3, .018, .5),
            (beard, 160, .11, .5, .009, .5), (stray * (1 - .6 * grown), 2600, .034, .5, .006, .8)):
        weight = area * where
        chosen = rng.choice(len(tri), count, p=weight / weight.sum())
        u, v = rng.random((2, count))
        u, v = np.where(u + v > 1, 1 - u, u), np.where(u + v > 1, 1 - v, v)
        blend = np.stack([1 - u - v, u, v], 1)
        root = (p[tri[chosen]] * blend[..., None]).sum(1)
        up = (n[tri[chosen]] * blend[..., None]).sum(1)
        up /= np.linalg.norm(up, axis=1, keepdims=True)
        length = long * np.clip(rng.normal(1, spread, count), .35, 1.9)
        skull = head[chosen]
        comb = np.tile(V(0, .10, -1), (count, 1)) + rng.normal(0, .22, (count, 3))
        # from a crown at the back of the skull, sideways and down; a few locks fall over the face
        away = root - V(0, .02, 2.17)
        over = (rng.random(count) < .16) & (root[:, 1] < -.06)
        comb[skull] = np.c_[away[:, 0] * 9, np.where(over, -1.0, .35 + away[:, 1] * 3), np.full(count, -.5)][skull] + rng.normal(0, .12, (count, 3))[skull]
        comb -= (comb * up).sum(1, keepdims=True) * up
        comb /= np.maximum(np.linalg.norm(comb, axis=1, keepdims=True), 1e-6)
        way = comb + up * lift * rng.uniform(.4, 1.3, count)[:, None]
        way /= np.linalg.norm(way, axis=1, keepdims=True)
        spine, facings = [root - up * .001], [up]
        for joint in range(1, JOINTS):
            for i in np.flatnonzero(skull):  # lank hair clings to the skull until it hangs clear
                _, normal, _, distance = tree.find_nearest(Vector(spine[-1][i]), .02)
                if normal is not None:
                    way[i] -= max(0, way[i] @ np.array(normal)) * np.array(normal)
            way = way + V(0, 0, -1) * np.where(skull, .5 * joint, .55 if long > .06 else .15)[:, None] + rng.normal(0, .06, (count, 3))
            way /= np.linalg.norm(way, axis=1, keepdims=True)
            new = spine[-1] + way * (length * (ALONG[joint] - ALONG[joint - 1]))[:, None]
            out_ = facings[-1].copy()
            for i in range(count):
                spot, normal, _, distance = tree.find_nearest(Vector(new[i]), .06)
                if spot is None:
                    continue
                normal = np.array(normal)
                height = (new[i] - np.array(spot)) @ normal
                keep = .003 + .010 * (i % 7) / 7 * joint / JOINTS
                if height < keep:
                    new[i] = np.array(spot) + normal * keep
                out_[i] = unit(out_[i] * .5 + normal * .5 + 1e-6)
            way = new - spine[-1]
            way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
            spine.append(new)
            facings.append(out_)
        # the face shows between a few locks: most of what fell across it goes
        veil = np.any([(np.abs(c[:, 0]) < .066) & (c[:, 1] < -.06) & (c[:, 2] < 2.075) & (c[:, 2] > 1.80) for c in spine], axis=0) & skull
        bare = veil & (rng.random(count) > .075)
        across = np.cross(facings[0], comb)
        across += facings[0] * rng.normal(0, .45, (count, 1))
        across /= np.linalg.norm(across, axis=1, keepdims=True)
        size = wide * rng.uniform(.6, 1.35, count)[:, None]
        shape = (.55, .95, 1.0, .95, .75, .45)
        cards = np.stack([c + across * size * w / 2 * e for c, w in zip(spine, shape) for e in (-1, 1)], 1)
        points.append(cards[~bare])
        normals.append(np.repeat(np.stack(facings, 1), 2, axis=1)[~bare])
        tone = (.85 + .45 * tones[chosen]) * rng.uniform(.6, 1.5, count)
        grey = (rng.random(count) < .06) * rng.uniform(1, 4, count)
        colours.append(np.repeat(((tone + grey)[:, None] * V(1, .96, .92))[:, None], JOINTS * 2, 1)[~bare])
    points, normals, colours = (np.concatenate(v).reshape(-1, 3) for v in (points, normals, colours))
    many = len(points) // (JOINTS * 2)
    base = (np.arange(many) * JOINTS * 2)[:, None]
    faces = np.concatenate([base + [2 * j, 2 * j + 2, 2 * j + 3, 2 * j + 1] for j in range(JOINTS - 1)])
    thing = make('KK_FurCards', points, faces, colours, hair_atlas())
    lock = rng.integers(0, 4, many)
    uv = np.stack([np.stack([(lock + .02 + .96 * e) / 4, np.full(many, ALONG[j] * .99 + .005)], 1)
                   for j in range(JOINTS) for e in (0, 1)], 1).reshape(-1, 2)
    loops = np.empty(len(thing.data.loops), int)
    thing.data.loops.foreach_get('vertex_index', loops)
    thing.data.uv_layers.new(name='UVMap').data.foreach_set('uv', uv[loops].astype('f').ravel())
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    thing.data.normals_split_custom_set_from_vertices(normals.tolist())
    say('hair', many, 'locks')
    return thing


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.world = bpy.data.worlds.new('World')
body = game_mesh()
rest = read(body.data)
body.data.vertices.foreach_set('co', S.warp(rest).astype('f').ravel())
body.data.update()
things = [body, teeth(), strands(), eyes(), claws()]
for thing in things[1:]:
    thing.hide_render = True
paint_body(body, rest)
things.append(hair(body, rest))
top = bpy.data.objects.new('Karakundzula', None)
bpy.context.scene.collection.objects.link(top)
for thing in things:
    thing.hide_render = False
    thing.parent = top
print('MODEL', {o.name: sum(len(f.vertices) - 2 for f in o.data.polygons) for o in things})
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out), compress=True)
say('saved')
