"""Finer surface for the Karakundzula, run by karakundzula_rig.py before the model is skinned.

Short fur on the face, torso and backs of the hands and thicker fur elsewhere in place of the fur shells, creased
leathery skin on the bare parts, irregular stained teeth, dark wet gums and deeper eyes. Everything is generated.
"""
import bmesh
import bpy
import os
import sys
import numpy as np

SOURCE = os.path.dirname(bpy.data.filepath)  # the sculpt's folder, with its own scripts beside it
sys.path.insert(0, os.path.join(SOURCE, 'scripts'))
import body_spec
import fur_cards

rng = np.random.default_rng(21)
ramp = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1)


def read(mesh, what='co'):
    out = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get(what, out)
    return out.reshape(-1, 3)


def pixels(image):
    out = np.empty(image.size[0] * image.size[1] * 4, 'f')
    image.pixels.foreach_get(out)
    return out.reshape(image.size[1], image.size[0], 4)


def round_hands(body):
    """The player sees the hands from a few centimetres while it rides them, so they get finer, rounder geometry."""
    edit = bmesh.new()
    edit.from_mesh(body.data)
    hands = [e for e in edit.edges if all(abs(v.co.x) > .45 and v.co.z < .86 for v in e.verts)]
    bmesh.ops.subdivide_edges(edit, edges=hands, cuts=1, use_grid_fill=True, smooth=.6)
    edit.to_mesh(body.data)
    edit.free()
    body.data.update()


def regions(p):
    """Where the short fur and the bare leathery skin go, 0 to 1 per vertex."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    face = ramp(z, 1.79, 1.82) * ramp(-y, .13, .16) * ramp(-x, -.19, -.16)
    torso = ramp(-y, .02, .08) * ramp(-x, -.40, -.33) * ramp(z, .86, .92) * ramp(-z, -1.76, -1.70)
    hand = ramp(x, .42, .45) * ramp(-z, -.94, -.90)
    foot = ramp(-z, -.12, -.07)
    return face, torso, hand, foot


def face_flow(p):
    """Face hair lies outwards from the nose and down, so it never stands up like a brush."""
    x, z = p[:, 0], p[:, 2]
    brow = ramp(z, body_spec.EYE_Z + .008, body_spec.EYE_Z + .018) * ramp(-z, -2.09, -2.06)  # and clear of the eyes
    return np.stack([np.tanh(x / .03) * (.7 + .3 * brow), np.full(len(p), .25), -.6 + 1.0 * brow], 1)


def form(mesh, p, n):
    """Fur tone from the shape under it: folds and hollows dark, ridges lighter. Keeps the wrinkles readable."""
    edges = np.empty(len(mesh.edges) * 2, int)
    mesh.edges.foreach_get('vertices', edges)
    a, b = edges.reshape(-1, 2).T
    degree = np.bincount(edges, minlength=len(p))[:, None]
    smooth, tone = p.copy(), np.zeros(len(p))
    for step in range(1, 61):
        total = np.zeros_like(p)
        np.add.at(total, a, smooth[b])
        np.add.at(total, b, smooth[a])
        smooth = (smooth + total / degree) / 2
        if step in (12, 60):  # wrinkles, then muscles
            lift = ((p - smooth) * n).sum(1)
            tone += lift / np.percentile(np.abs(lift), 92)
    return np.clip(.72 + .26 * tone, .16, 1.25)


def short_fur(body, face, torso, hand, fingers):
    p, n = read(body.data), read(body.data, 'normal')
    x, y, z = p.T
    eyes = np.min([np.linalg.norm(p - [s * body_spec.EYE_X, body_spec.EYE_Y - .012, body_spec.EYE_Z], axis=1)
                   for s in (-1, 1)], axis=0)
    nose = np.sqrt((x / .048) ** 2 + ((y + .262) / .045) ** 2 + ((z - 1.948) / .030) ** 2)
    r, angle = body_spec.mouth_polar(x, y)
    t = np.clip(np.abs(angle) / body_spec.MOUTH_TC, 0, 1)
    mouth = ((np.abs(angle) < body_spec.MOUTH_TC * 1.06) & (z > body_spec.mouth_lower(t) - .015)
             & (z < body_spec.mouth_upper(t) + .008) & (y < 0))
    bare = (eyes < .033) | (nose < .85) | mouth
    length = .0105 + .010 * ramp(-z, -1.88, -1.82) + .006 * ramp(np.abs(x), .11, .16) + .005 * ramp(z, 2.05, 2.13) + .004 * ramp(y, -.20, -.15) * ramp(z, 1.95, 2.02)
    palm = n[:, 0] * np.where(x > 0, -.37, .37) + n[:, 1] * .93  # the palms face inwards and back
    back = ramp(-palm, -.1, .4)
    # rooted a little above the skin, or the shortest hair drowns in it
    skin = body.copy()
    skin.data = body.data.copy()
    skin.data.vertices.foreach_set('co', (p + n * .0022).astype('f').ravel())
    skin.data.update()
    rest = 1 - np.maximum.reduce([face, torso, hand])
    foot = ramp(-z, -.10, -.06)
    tone = form(body.data, p, n)
    made = []
    comb = fur_cards._flow
    for mask, fur, count in ((face * ~bare, length, 17000), (torso, .021 + .012 * ramp(z, 1.45, 1.65), 13000),
                             (rest * (1 - foot), np.full(len(p), .026), 14000),
                             (hand * back, .016 * (1 - .55 * fingers), 4500)):
        fur_cards._flow = comb if made else face_flow
        cards = fur_cards.build_cards(skin, np.where(mask > .3, fur * (.6 + .4 * mask), 0), count, min_fur=.0055,
                                      seed=len(made) + 40, tint=tone)
        made.append(cards)
    fur_cards._flow = comb
    bpy.data.objects.remove(skin)
    # no strand hangs in front of an eye; a card is six vertices
    card = read(made[0].data).reshape(-1, 6, 3)
    over = np.hypot(np.abs(card[..., 0]) - body_spec.EYE_X, card[..., 2] - body_spec.EYE_Z) < .027
    edit = bmesh.new()
    edit.from_mesh(made[0].data)
    edit.verts.ensure_lookup_table()
    gone = np.flatnonzero(np.repeat(over.any(1), 6))
    bmesh.ops.delete(edit, geom=[edit.verts[i] for i in gone], context='VERTS')
    edit.to_mesh(made[0].data)
    edit.free()
    return made


def creases(p, bones):
    """Signed distance along each finger to its nearest joint, and how much of a finger each vertex is."""
    folded = np.c_[-np.abs(p[:, 0]), p[:, 1:]]
    best, along = np.full(len(p), 9.0), np.full(len(p), .05)
    for name, (head, tail, _) in bones.items():
        if name[-1] not in '123':
            continue
        axis = tail - head
        size = np.linalg.norm(axis)
        s = (folded - head) @ (axis / size)
        gap = np.linalg.norm(folded - head - np.clip(s, 0, size)[:, None] * axis / size, axis=1)
        near = gap < best
        best[near] = gap[near]
        d = np.where(s < size / 2, s, s - size if name[-1] != '3' else .05)
        along[near] = np.clip(d, -.05, .05)[near]
    return along, ramp(-best, -.045, -.03)


def attribute(mesh, name, values):
    if name in mesh.attributes:
        mesh.attributes.remove(mesh.attributes[name])
    mesh.attributes.new(name, 'FLOAT', 'POINT').data.foreach_set('value', values.astype('f'))


def bake_skin(body, folder):
    """Bake creases and pores over the sculpt's normal map, and their height for tinting the colour."""
    material = body.data.materials[0]
    tree = material.node_tree
    nodes, links = tree.nodes, tree.links
    shader = next(n for n in nodes if n.type == 'BSDF_PRINCIPLED')
    old = shader.inputs['Normal'].links[0].from_socket
    output = next(n for n in nodes if n.type == 'OUTPUT_MATERIAL')
    made = []

    def node(kind, **settings):
        made.append(nodes.new(kind))
        for key, value in settings.items():
            setattr(made[-1], key, value)
        return made[-1]

    def math(op, a, b=0.0, c=0.0):
        n = node('ShaderNodeMath', operation=op)
        for slot, value in zip(n.inputs, (a, b, c)):
            if isinstance(value, float):
                slot.default_value = value
            else:
                links.new(value, slot)
        return n.outputs[0]

    where = node('ShaderNodeTexCoord').outputs['Object']
    get = lambda name: node('ShaderNodeAttribute', attribute_name=name).outputs['Fac']

    def noise(scale, detail=4.0):
        n = node('ShaderNodeTexNoise')
        n.inputs['Scale'].default_value, n.inputs['Detail'].default_value = scale, detail
        links.new(where, n.inputs['Vector'])
        return n.outputs[0]

    def cells(scale):
        n = node('ShaderNodeTexVoronoi', feature='DISTANCE_TO_EDGE')
        n.inputs['Scale'].default_value = scale
        links.new(where, n.inputs['Vector'])
        return math('MINIMUM', math('MULTIPLY', n.outputs['Distance'], 5.0), 1.0)

    d, leather = get('Crease'), get('Leather')
    wave = math('SINE', math('ADD', math('MULTIPLY', d, 1000.0), math('MULTIPLY', noise(55.0), 16.0)))
    near = math('EXPONENT', math('MULTIPLY', math('MULTIPLY', d, d), -15000.0))
    fold = math('MULTIPLY', math('MULTIPLY', near, get('Finger')), wave)
    pores = math('ADD', math('MULTIPLY', cells(170.0), .5), math('MULTIPLY', cells(420.0), .25))
    height = math('ADD', math('MULTIPLY', math('ADD', pores, math('MULTIPLY', noise(45.0, 6.0), .5)), leather),
                  math('MULTIPLY', fold, .7))
    bump = node('ShaderNodeBump')
    bump.inputs['Strength'].default_value, bump.inputs['Distance'].default_value = 1.0, .0016
    links.new(height, bump.inputs['Height'])
    links.new(old, bump.inputs['Normal'])
    links.new(bump.outputs[0], shader.inputs['Normal'])

    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 4
    target = node('ShaderNodeTexImage')
    nodes.active = target
    bpy.ops.object.select_all(action='DESELECT')
    body.hide_set(False)
    body.hide_render = False
    body.select_set(True)
    bpy.context.view_layer.objects.active = body

    def bake(kind, name):
        image = bpy.data.images.new(name, 4096, 4096, float_buffer=kind == 'EMIT')
        image.colorspace_settings.name = 'Non-Color'
        target.image = image
        bpy.ops.object.bake(type=kind, margin=16, use_selected_to_active=False)
        return image

    normal = bake('NORMAL', 'normal')
    emit = node('ShaderNodeEmission')
    pack = node('ShaderNodeCombineColor')
    links.new(math('MULTIPLY_ADD', height, .5, .25), pack.inputs[0])
    links.new(leather, pack.inputs[1])
    links.new(noise(70.0, 6.0), pack.inputs[2])
    links.new(pack.outputs[0], emit.inputs['Color'])
    links.new(emit.outputs[0], output.inputs['Surface'])
    detail = pixels(bake('EMIT', 'detail'))
    links.new(shader.outputs[0], output.inputs['Surface'])
    links.new(old, shader.inputs['Normal'])
    for n in made:
        nodes.remove(n)

    named = {n.image.name.split('.')[0]: n for n in nodes if n.type == 'TEX_IMAGE'}
    height, leather, mottle = detail[..., 0], detail[..., 1], detail[..., 2]
    colour = pixels(named['KK_Body_Albedo'].image)
    # the mouth was painted flat bubblegum pink: darken it to raw flesh, mottled, with soft edges
    red = np.clip((colour[..., 0] - colour[..., 1] * 1.6) / .12, 0, 1)
    lip = np.where(red[..., None] > 0, [.12, .105, .105], colour[..., :3])
    for axis in (0, 1):
        total = np.cumsum(np.pad(red, [(21, 20) if a == axis else (0, 0) for a in (0, 1)], mode='edge'), axis)
        red = (np.take(total, range(41, total.shape[axis]), axis)
               - np.take(total, range(total.shape[axis] - 41), axis)) / 41
    flesh = np.array([.20, .070, .065]) + (mottle[..., None] - .5) * [.30, .09, .08]
    skin = lip * (1 + leather[..., None] * (np.clip(height, 0, 1)[..., None] * 1.7 - .75))
    colour[..., :3] = np.clip(skin + (flesh - skin) * red[..., None], 0, 1)
    orm_image = named['KK_Body_ORM'].image
    orm = pixels(orm_image)
    half = lambda a: a.reshape(2048, 2, 2048, 2).mean((1, 3))
    orm[..., 1] += (.74 - .22 * half(height) - orm[..., 1]) * half(leather)
    orm[..., 1] += (.24 + .2 * half(mottle) - orm[..., 1]) * half(red)
    for name, data, size in (('KK_Body_Albedo', colour, 4096), ('KK_Body_Normal', pixels(normal), 4096),
                             ('KK_Body_ORM', orm, 2048)):
        image = bpy.data.images.new(name + '_new', size, size, alpha=name == 'KK_Body_Albedo')
        before = named[name].image
        image.colorspace_settings.name = before.colorspace_settings.name
        image.alpha_mode = before.alpha_mode
        image.pixels.foreach_set(data.ravel())
        image.filepath_raw = os.path.join(folder, f'Karakundzula_{name}.png')
        image.file_format = 'PNG'
        image.save()
        before.user_remap(image)
        bpy.data.images.remove(before)
        image.name = name


def ragged_teeth(teeth):
    """Thinner, crooked, stained teeth with gaps between them. Every tooth is 33 vertices, root first."""
    p = read(teeth.data).reshape(-1, 33, 3)
    root, tip = p[:, :8].mean(1), p[:, 32]
    axis = tip - root
    size = np.linalg.norm(axis, axis=1, keepdims=True)
    axis /= size
    t = ((p - root[:, None]) * axis[:, None]).sum(2)
    radial = p - root[:, None] - t[..., None] * axis[:, None]
    count = len(p)
    thin = rng.uniform(.62, .92, (count, 1, 1))
    long = rng.uniform(.82, 1.18, (count, 1))
    lean = rng.normal(0, .13, (count, 3))
    lean -= (lean * axis).sum(1, keepdims=True) * axis
    share = np.clip(t / size, 0, 1)
    # slim towards the point, and hooked a little to one side
    p = (root[:, None] + (t * long)[..., None] * axis[:, None] + radial * thin * (1 - .25 * share[..., None])
         + (share ** 1.7 * size * long)[..., None] * lean[:, None])
    teeth.data.vertices.foreach_set('co', p.astype('f').ravel())
    smooth = teeth.modifiers.new('Smooth', 'SUBSURF')
    smooth.levels = smooth.render_levels = 1
    attribute(teeth.data, 'Along', share.ravel())
    attribute(teeth.data, 'Tooth', np.repeat(rng.random(count), 33))
    bpy.ops.object.select_all(action='DESELECT')
    teeth.select_set(True)
    bpy.context.view_layer.objects.active = teeth
    bpy.ops.object.modifier_apply(modifier='Smooth')
    mesh = teeth.data
    along, which = (np.empty(len(mesh.vertices), 'f') for _ in range(2))
    mesh.attributes['Along'].data.foreach_get('value', along)
    mesh.attributes['Tooth'].data.foreach_get('value', which)
    streak = rng.random(len(mesh.vertices))
    decay = np.clip(1 - along * (2.4 - 1.2 * which), 0, 1) ** 1.3 + .30 * streak + .35 * which ** 2
    decay = np.clip(decay, 0, 1)[:, None]
    ivory = np.array([.33, .25, .14]) * (.75 + .35 * which[:, None])
    colour = ivory + (np.array([.085, .036, .018]) - ivory) * decay
    colour *= 1 - .25 * ramp(along, .8, 1)[:, None]
    mesh.color_attributes['Col'].data.foreach_set('color', np.c_[colour, np.ones(len(colour))].astype('f').ravel())
    for name in ('Along', 'Tooth'):
        mesh.attributes.remove(mesh.attributes[name])


def deep_eyes(eyes):
    """A smaller iris with a dark rim in a bloodshot eyeball, shaded by the lid. Left half of the map is the front."""
    material = eyes.data.materials[0]
    image = next(n for n in material.node_tree.nodes if n.type == 'TEX_IMAGE').image
    height, width = image.size[1], image.size[0]
    v, u = np.mgrid[0:height, 0:width // 2]
    x, y = (u + .5) / (width / 2) * 2 - 1, (v + .5) / height * 2 - 1
    r, angle = np.hypot(x, y), np.arctan2(y, x)
    fibre = sum(np.sin(angle * k + rng.uniform(0, 6)) for k in (23, 37, 61, 89)) / 4
    s = ramp(r, .13, .46)
    iris = (np.array([.42, .02, .004]) * (1 - s)[..., None] + np.array([.20, .003, .002]) * s[..., None])
    iris *= (1 + .45 * fibre * (.4 + .6 * s))[..., None]
    veins = np.abs(np.sin(angle * 11 + 2.5 * np.sin(r * 17) + np.sin(angle * 5) * 2)) ** .35
    white = np.array([.17, .055, .04]) * (.35 + .65 * veins)[..., None] * (1 - .6 * ramp(r, .5, .95))[..., None]
    rim = ramp(r, .40, .47)[..., None]
    out = iris * (1 - rim) + white * rim
    out *= (1 - .85 * np.exp(-((r - .455) / .035) ** 2))[..., None]
    out *= ramp(r, .115, .145)[..., None]
    out *= (1 - .65 * ramp(y, .05, .5))[..., None]
    srgb = np.where(out <= .0031308, out * 12.92, 1.055 * np.maximum(out, 1e-6) ** (1 / 2.4) - .055)
    data = pixels(image)
    data[:, :width // 2, :3] = np.clip(srgb, 0, 1)
    image.pixels.foreach_set(data.ravel())
    image.pack()
    shader = next(n for n in material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Roughness'].default_value = .07


def improve(top, bones, folder):
    get = bpy.data.objects.__getitem__
    body = get('KK_Body')
    round_hands(body)
    p, n = read(body.data), read(body.data, 'normal')
    face, torso, hand, foot = regions(p)
    along, finger = creases(p, bones)
    finger = finger * hand
    fur = short_fur(body, face, torso, hand, finger)
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    nose = ramp(-y, .225, .24) * ramp(z, 1.915, 1.925) * ramp(-z, -1.985, -1.975) * ramp(-x, -.06, -.045)
    attribute(body.data, 'Crease', along)
    attribute(body.data, 'Finger', finger)
    attribute(body.data, 'Leather', np.clip(np.maximum.reduce([hand, foot, nose, .5 * face]), 0, 1))
    bake_skin(body, folder)
    for name in ('Crease', 'Finger', 'Leather'):
        body.data.attributes.remove(body.data.attributes[name])

    for number in (1, 2, 3, 4):
        bpy.data.objects.remove(get(f'KK_FurShell_{number}'))
    long = get('KK_FurCards')
    for cards in fur:
        cards.data.materials.append(long.data.materials[0])
    bpy.ops.object.select_all(action='DESELECT')
    for cards in (*fur, long):
        cards.hide_set(False)
        cards.select_set(True)
    for cards in (*fur, long):  # jet black, not grey
        shade = cards.data.color_attributes['Col'].data
        values = np.empty(len(shade) * 4, 'f')
        shade.foreach_get('color', values)
        values.reshape(-1, 4)[:, :3] *= .75 if cards is not long else .62
        shade.foreach_set('color', values)
    bpy.context.view_layer.objects.active = long
    bpy.ops.object.join()
    ragged_teeth(get('KK_Teeth'))
    deep_eyes(get('KK_Eyes'))
    print('DETAIL', {o.name: sum(len(f.vertices) - 2 for f in o.data.polygons) for o in top.children if o.type == 'MESH'})
