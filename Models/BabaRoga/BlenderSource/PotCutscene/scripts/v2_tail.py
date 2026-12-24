# ---------------------------------------------------------------- hidden cameras
CAMERAS = {
    "Cam_Corner": ((-2.60, 1.15, 2.60), (0.25, 1.85, 1.00), 17.0),
    "Cam_Front": ((-2.55, 1.30, 1.85), (-0.20, 1.42, 1.52), 21.0),
    "Cam_Beam": ((-1.75, 2.75, 2.45), (-0.32, 1.62, 1.75), 24.0),
    "Cam_Floor": ((-1.75, 1.85, 0.42), (-0.35, 1.55, 1.45), 21.0),
    "Cam_Hook": ((-1.75, 1.25, 2.12), (-0.25, 1.62, 1.98), 27.0),
    "Cam_Shelf": ((-2.22, 0.62, 1.72), (0.12, 0.62, 1.52), 20.0),
    "Cam_Ceiling": ((0.0, -0.10, 2.66), (0.0, 0.56, 1.62), 19.0),
}
cams = {}
for name, (pos, look, lens) in CAMERAS.items():
    d = bpy.data.cameras.new(name)
    d.lens = lens
    d.sensor_width = 36.0
    d.sensor_fit = 'HORIZONTAL'
    d.clip_start = 0.05
    d.clip_end = 40.0
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.location = pos
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = (Vector(look) - Vector(pos)).to_track_quat('-Z', 'Y')
    cams[name] = o
for name, frame in SHOT_FRAMES:
    scene.timeline_markers.new("%s_%d" % (name, frame), frame=frame).camera = cams[name]
scene.camera = cams["Cam_Corner"]


# ---------------------------------------------------------------- cutting him up
# The body becomes one Core plus, for each limb, a Whole joint (soft, used until it tears) and a
# Torn joint (skin of each side follows only its own side, with flesh and bone in the wound).
import bmesh, random
from mathutils import noise

JOINT_BONE = {"LegL": "upperleg01.L", "ArmR": "upperarm01.R", "LegR": "upperleg01.R", "ArmL": "upperarm01.L", "Head": "neck02"}
RNG = random.Random(13)


def under(name):
    return {name} | {b.name for b in VR[name].children_recursive}


SETS = {j: under(b) for j, b in JOINT_BONE.items()}
TRUNK = {b.name for b in VR.values()} - set().union(*SETS.values())
REST_AT = {j: VR[b].head_local.copy() for j, b in JOINT_BONE.items()}


def paint_wounds(o):
    """Vertex colour: how bloody the skin gets, and which wound does it."""
    a = o.data.color_attributes.new("Wound", 'FLOAT_COLOR', 'POINT')
    for v in o.data.vertices:
        best, which = 0.0, 0
        for i, j in enumerate(ORDER):
            d = (v.co - REST_AT[j]).length
            ragged = 0.07 * noise.noise(v.co * 14.0) + 0.05 * noise.noise(v.co * 37.0)
            amount = 1.0 - smooth((d - 0.07 + ragged) / 0.17)
            if amount > best:
                best, which = amount, i
        a.data[v.index].color = (best, (which + 0.5) / 8.0, 0.0, 1.0)
    o.data.color_attributes.active_color = a


def piece(src, faces, name, side=None, joint=None):
    """Copy of src with only `faces`. side: 'limb' or 'body' cuts the skin weights at `joint`,
    'whole' only lets go of the limbs that are torn off before it."""
    o = src.copy()
    o.data = src.data.copy()
    o.name = name
    scene.collection.objects.link(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    keep = set(faces)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context='FACES')
    if side:
        names = {g.index: g.name for g in src.vertex_groups}
        index = {g.name: g.index for g in src.vertex_groups}
        layer = bm.verts.layers.deform.active
        home = JOINT_BONE[joint] if side == 'limb' else VR[JOINT_BONE[joint]].parent.name
        for v in bm.verts:
            mine = SETS[joint] if side == 'limb' else TRUNK if side == 'body' else TRUNK.union(*[SETS[j] for j in ORDER[ORDER.index(joint):]])
            w = {i: x for i, x in v[layer].items() if names[i] in mine}
            total = sum(w.values())
            v[layer].clear()
            if total < 0.02:
                v[layer][index[home]] = 1.0
            else:
                for i, x in w.items():
                    v[layer][i] = x / total
    bm.to_mesh(o.data)
    bm.free()
    return o


def join(parts, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    parts[0].name = name
    parts[0].data.name = name
    return parts[0]


def cut_body():
    pieces = {"Core": []}
    rims = {j: [] for j in ORDER}
    for j in ORDER:
        pieces["Whole_" + j] = []
        pieces["Torn_" + j] = []
    for src in vic_meshes:
        paint_wounds(src)
        gname = {g.index: g.name for g in src.vertex_groups}
        share = {j: [0.0] * len(src.data.vertices) for j in ORDER}
        for v in src.data.vertices:
            for g in v.groups:
                for j in ORDER:
                    if gname[g.group] in SETS[j]:
                        share[j][v.index] += g.weight
        core, bands = [], {j: ([], []) for j in ORDER}
        for p in src.data.polygons:
            chosen, score = None, 0.0
            for j in ORDER:
                s = [share[j][i] for i in p.vertices]
                mixed = max(min(x, 1.0 - x) for x in s)
                if max(s) - min(s) > 0.5:
                    mixed = 0.5
                if mixed > 0.004 and mixed > score:
                    chosen, score = j, mixed
            if chosen is None:
                core.append(p.index)
                continue
            mean = sum(share[chosen][i] for i in p.vertices) / len(p.vertices)
            ragged = 0.22 * noise.noise(p.center * 22.0) + 0.12 * noise.noise(p.center * 60.0)
            bands[chosen][0 if mean + ragged > 0.5 else 1].append(p.index)
        if core:
            pieces["Core"].append(piece(src, core, "x"))
        for j in ORDER:
            limb, body = bands[j]
            if limb or body:
                pieces["Whole_" + j].append(piece(src, limb + body, "x", 'whole', j))
            if limb:
                pieces["Torn_" + j].append(piece(src, limb, "x", 'limb', j))
            if body:
                pieces["Torn_" + j].append(piece(src, body, "x", 'body', j))
            both = {i for p in limb for i in src.data.polygons[p].vertices} & {i for p in body for i in src.data.polygons[p].vertices}
            rims[j] += [src.data.vertices[i].co.copy() for i in both]
    for src in vic_meshes:
        bpy.data.objects.remove(src)
    return pieces, rims


def gore_material(name, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n = m.node_tree
    a = n.nodes.new("ShaderNodeVertexColor")
    a.layer_name = "Wound"
    bsdf = n.nodes.get("Principled BSDF")
    n.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    return m


FLESH = gore_material("Gore_Flesh", 0.22)
BONE = gore_material("Gore_Bone", 0.38)
RED, DARK, PINK, FAT = (0.33, 0.012, 0.010), (0.10, 0.004, 0.004), (0.52, 0.10, 0.08), (0.62, 0.38, 0.14)
IVORY, STAIN = (0.70, 0.60, 0.42), (0.36, 0.05, 0.03)


def lerp3(a, b, t):
    t = min(1.0, max(0.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


class Gore:
    """Collects wound geometry, each vertex with a colour and its bone weights."""

    def __init__(self):
        self.v, self.c, self.w, self.faces, self.mats = [], [], [], [], []

    def add(self, verts, colors, weights, faces, material):
        base = len(self.v)
        self.v += verts
        self.c += colors
        self.w += weights
        self.faces += [tuple(i + base for i in f) for f in faces]
        self.mats += [material] * len(faces)

    def tube(self, points, radii, color, weight, material=0, seg=8, ends=True):
        """color(t, angle) and weight(t) may vary along it."""
        verts, colors, weights, faces = [], [], [], []
        n = len(points)
        side = None
        for i, p in enumerate(points):
            d = (points[min(n - 1, i + 1)] - points[max(0, i - 1)]).normalized()
            if side is None:
                side = d.orthogonal().normalized()
            side = (side - d * side.dot(d)).normalized()
            up = d.cross(side)
            for s in range(seg):
                a = s / seg * math.tau
                verts.append(p + (side * math.cos(a) + up * math.sin(a)) * radii[i])
                colors.append(color(i / (n - 1.0), a))
                weights.append(weight(i / (n - 1.0)))
        for i in range(n - 1):
            for s in range(seg):
                t = (s + 1) % seg
                faces.append((i * seg + s, i * seg + t, (i + 1) * seg + t, (i + 1) * seg + s))
        if ends:
            faces.append(tuple(range(seg - 1, -1, -1)))
            faces.append(tuple((n - 1) * seg + s for s in range(seg)))
        self.add(verts, colors, weights, faces, material)

    def blob(self, center, radius, color, weight, material=1, squash=(1, 1, 1), bump=0.12, rows=7, seg=12):
        verts, colors, weights, faces = [], [], [], []
        for r in range(rows + 1):
            th = math.pi * r / rows
            for s in range(seg):
                a = s / seg * math.tau
                d = Vector((math.sin(th) * math.cos(a), math.sin(th) * math.sin(a), math.cos(th)))
                k = radius * (1.0 + bump * noise.noise((center + d * radius) * 45.0))
                verts.append(center + Vector((d.x * squash[0], d.y * squash[1], d.z * squash[2])) * k)
                colors.append(color(d))
                weights.append(weight)
        for r in range(rows):
            for s in range(seg):
                t = (s + 1) % seg
                faces.append((r * seg + s, (r + 1) * seg + s, (r + 1) * seg + t, r * seg + t))
        self.add(verts, colors, weights, faces, material)

    def build(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.v], [], self.faces)
        me.materials.append(FLESH)
        me.materials.append(BONE)
        me.polygons.foreach_set("material_index", self.mats)
        me.polygons.foreach_set("use_smooth", [True] * len(self.faces))
        a = me.color_attributes.new("Wound", 'FLOAT_COLOR', 'POINT')
        for i, c in enumerate(self.c):
            a.data[i].color = (*c, 1.0)
        me.color_attributes.active_color = a
        me.uv_layers.new(name="UVMap")
        o = bpy.data.objects.new(name, me)
        scene.collection.objects.link(o)
        groups = {}
        for i, w in enumerate(self.w):
            for bone, x in w.items():
                if bone not in groups:
                    groups[bone] = o.vertex_groups.new(name=bone)
                groups[bone].add([i], x, 'REPLACE')
        o.parent = vic
        o.modifiers.new("Armature", 'ARMATURE').object = vic
        bpy.context.view_layer.update()
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        return o


def meat(t, seedp, rim):
    """Cross-section colour: muscle bundles, a fatty rim, all wet with blood."""
    n = noise.noise(seedp * 55.0)
    m = noise.noise(seedp * 130.0 + Vector((7, 3, 1)))
    c = lerp3(RED, DARK, 0.5 + n)
    c = lerp3(c, PINK, max(0.0, m) * 1.1)
    if rim > 0.86:
        c = lerp3(c, FAT, 0.75 * (0.6 + m))
    return c


def wound(j, rim):
    limb_bone = JOINT_BONE[j]
    body_bone = VR[limb_bone].parent.name
    axis = Vector((0, 0, 1)) if j == "Head" else (LIMB[j]["b"] - LIMB[j]["a"]).normalized()
    center = sum(rim, Vector()) / len(rim)
    side = axis.orthogonal().normalized()
    up = axis.cross(side)
    bins = 28
    radius, height = [0.0] * bins, [[] for _ in range(bins)]
    for p in rim:
        d = p - center
        x, y, z = d.dot(side), d.dot(up), d.dot(axis)
        b = int((math.atan2(y, x) % math.tau) / math.tau * bins) % bins
        radius[b] = max(radius[b], math.hypot(x, y))
        height[b].append(z)
    known = [r for r in radius if r > 0]
    typical = sorted(known)[len(known) // 2]
    radius = [min(r, typical * 1.45) if r > 0 else typical for r in radius]
    radius = [(radius[b - 1] + 2 * radius[b] + radius[(b + 1) % bins]) / 4 for b in range(bins)]
    level = [sum(h) / len(h) if h else 0.0 for h in height]
    level = [(level[b - 1] + 2 * level[b] + level[(b + 1) % bins]) / 4 for b in range(bins)]
    print("INFO_WOUND", j, "rim", len(rim), "center", [round(x, 3) for x in center], "radius", round(typical, 3))
    g = Gore()
    limb_w, body_w = {limb_bone: 1.0}, {body_bone: 1.0}
    rings = 9
    for weight, sign, lift in ((body_w, 1.0, 0.012), (limb_w, -1.0, 0.012)):
        verts, colors, faces = [center + axis * sign * lift], [DARK], []
        for r in range(1, rings + 1):
            t = r / float(rings)
            for b in range(bins):
                a = (b + 0.5) / bins * math.tau
                k = min(1.0, t * 1.02)
                p = center + (side * math.cos(a) + up * math.sin(a)) * radius[b] * 0.985 * k + axis * (level[b] * t * t)
                lump = 0.016 * noise.noise(p * 48.0 + axis * sign * 3) + 0.010 * noise.noise(p * 110.0)
                p += axis * sign * (lift * (1 - t * t) + lump * (1.0 if r < rings else 0.3))
                verts.append(p)
                colors.append(meat(t, p + axis * sign, t))
        for b in range(bins):
            faces.append((0, 1 + b, 1 + (b + 1) % bins))
        for r in range(rings - 1):
            for b in range(bins):
                q = (b + 1) % bins
                faces.append((1 + r * bins + b, 1 + (r + 1) * bins + b, 1 + (r + 1) * bins + q, 1 + r * bins + q))
        g.add(verts, colors, [weight] * len(verts), faces, 0)
        # torn sinew, vessels and strips of skin
        for i in range(15):
            a, k = RNG.uniform(0, math.tau), math.sqrt(RNG.random()) * 0.95
            b = int(a / math.tau * bins) % bins
            p = center + (side * math.cos(a) + up * math.sin(a)) * radius[b] * k
            d = axis * sign * RNG.uniform(0.5, 1.0) + Vector((RNG.uniform(-.5, .5), RNG.uniform(-.5, .5), RNG.uniform(-1.0, 0.0) if weight is body_w else 0.0))
            length, thick = RNG.uniform(0.035, 0.12), RNG.uniform(0.0022, 0.0060)
            pts = []
            for s in range(6):
                t = s / 5.0
                wig = Vector((noise.noise(p * 30 + Vector((t * 3, i, 0))), noise.noise(p * 30 + Vector((i, t * 3, 5))), 0)) * 0.03 * t
                pts.append(p + d.normalized() * length * t + wig + Vector((0, 0, -0.03 * t * t if weight is body_w else 0)))
            pale = RNG.random()
            col = (lambda c0: (lambda t, _a: lerp3(c0, RED, t * 0.6)))(lerp3(RED, FAT if pale > 0.75 else PINK, RNG.random() * 0.8))
            g.tube(pts, [thick * (1.0 - 0.75 * s / 5.0) for s in range(6)], col, (lambda w: (lambda t: w))(weight), 0, 6)
    old = lambda t, a: lerp3(STAIN, IVORY, t * 1.3 - 0.25 + 0.35 * noise.noise(Vector((a, t * 4, 2))))
    if j == "Head":  # the spine comes out with the skull
        p = center + Vector((0, 0.012, 0.03))
        for i in range(9):
            t = i / 8.0
            c = p + Vector((0.012 * math.sin(i * 0.9), 0.030 * math.sin(t * 2.6), -0.040 * i))
            size = 0.019 + 0.005 * t
            shade = lambda d, t=t: lerp3(IVORY, STAIN, 0.35 + 0.8 * noise.noise(d * 3 + Vector((0, 0, t * 9))) + 0.25 * t)
            g.blob(c, size, shade, limb_w, 1, (1.15, 1.0, 0.72), 0.22)
            g.tube([c, c + Vector((0, 0.030, -0.006)), c + Vector((0, 0.047, -0.020))], [0.008, 0.006, 0.003], lambda t, a: lerp3(STAIN, IVORY, t), lambda t: limb_w, 1, 6)
            for s in (-1, 1):
                g.tube([c, c + Vector((0.034 * s, 0.008, 0.002))], [0.007, 0.0035], lambda t, a: lerp3(STAIN, IVORY, t), lambda t: limb_w, 1, 6)
            g.blob(c + Vector((0, 0, -0.020)), 0.015, lambda d: lerp3(RED, PINK, 0.5 + d.x * 0.5), limb_w, 0, (1.2, 1.1, 0.6), 0.3, 5, 9)
        for x, y, n, r in ((0.0, -0.035, 0.17, 0.0125), (0.028, -0.012, 0.21, 0.005), (-0.030, -0.008, 0.15, 0.005), (0.016, 0.03, 0.26, 0.004), (-0.018, 0.028, 0.23, 0.0045)):
            pts = [center + Vector((x + 0.02 * math.sin(s * 0.9 + x * 90), y + 0.012 * s / 9.0, 0.02 - n * s / 9.0)) for s in range(10)]
            g.tube(pts, [r * (1.0 + (0.14 if s % 2 else -0.05)) for s in range(10)], lambda t, a, r=r: lerp3(PINK if r > 0.01 else RED, DARK, t * 0.7), lambda t: limb_w, 0, 9)
        g.tube([center + Vector((0, 0.012, -0.05)), center + Vector((0, 0.012, 0.015)), center + Vector((0.004, 0.010, 0.030))], [0.019, 0.018, 0.012], old, lambda t: body_w, 1, 9)
        g.tube([center + Vector((0, -0.034, -0.03)), center + Vector((0, -0.036, 0.030))], [0.013, 0.014], lambda t, a: lerp3(PINK, DARK, t * 0.4), lambda t: body_w, 0, 10)
    else:
        leg = j.startswith("Leg")
        r0, n = (0.017, 0.105) if leg else (0.0125, 0.085)
        base = center + axis * 0.05
        tip = center - axis * n
        g.tube([base.lerp(tip, s / 6.0) for s in range(7)], [r0 * (1.0 + 0.05 * math.sin(s * 2.0)) for s in range(7)], old, lambda t: limb_w, 1, 12)
        knob = tip - axis * r0 * 0.7 + (side if leg else up) * r0 * 0.9
        g.blob(knob, r0 * 1.75, lambda d: lerp3(IVORY, STAIN, 0.15 + 0.9 * noise.noise(d * 2.5)), limb_w, 1)
        if leg:
            g.blob(tip - (side) * r0 * 1.2, r0 * 1.05, lambda d: lerp3(IVORY, STAIN, 0.4 + noise.noise(d * 3)), limb_w, 1)
        # what is left in the body: the empty socket and splinters
        ring = [center + axis * 0.020 + (side * math.cos(a / 14.0 * math.tau) + up * math.sin(a / 14.0 * math.tau)) * r0 * 2.3 for a in range(15)]
        g.tube(ring, [r0 * 0.55] * 15, lambda t, a: lerp3(IVORY, STAIN, 0.45 + 0.6 * math.sin(t * 19 + a)), lambda t: body_w, 1, 7, False)
        g.blob(center + axis * 0.014, r0 * 2.0, lambda d: DARK, body_w, 0, (1, 1, 1), 0.3)
        for i in range(5):
            a = RNG.uniform(0, math.tau)
            p = center + (side * math.cos(a) + up * math.sin(a)) * r0 * RNG.uniform(1.6, 2.8)
            g.tube([p, p + axis * RNG.uniform(0.025, 0.055) + side * RNG.uniform(-0.012, 0.012)], [0.0055, 0.0008], old, lambda t: body_w, 1, 5)
    if j == "LegR":  # with both hips gone his insides start to come out
        for i in range(4):
            top = center + Vector((RNG.uniform(0.01, 0.07), RNG.uniform(-0.04, 0.03), 0.03))
            n, amp, ph = RNG.uniform(0.20, 0.36), RNG.uniform(0.018, 0.034), RNG.uniform(0, 6)
            pts = [top + Vector((amp * math.sin(s * 1.15 + ph) * min(1, s / 3.0), amp * math.cos(s * 1.4 + ph) * min(1, s / 3.0), -n * s / 16.0)) for s in range(17)]
            g.tube(pts, [0.0135 * (1 + 0.22 * math.sin(s * 2.3 + ph)) for s in range(17)], lambda t, a, ph=ph: lerp3(PINK, RED, 0.35 + 0.5 * math.sin(t * 14 + ph + a)), lambda t: body_w, 0, 9)
    # cords that stretch between the two halves for a moment before they give
    cords = Gore()
    for i in range(13):
        a, k = RNG.uniform(0, math.tau), math.sqrt(RNG.random()) * 0.9
        b = int(a / math.tau * bins) % bins
        p = center + (side * math.cos(a) + up * math.sin(a)) * radius[b] * k
        thick = RNG.uniform(0.003, 0.009)
        pts = [p + axis * (0.05 * (s / 10.0 - 0.5)) for s in range(11)]
        rad = [thick * (0.35 + 1.3 * abs(s / 10.0 - 0.5)) for s in range(11)]
        c0 = lerp3(RED, FAT if i % 5 == 0 else PINK, RNG.random())
        cords.tube(pts, rad, lambda t, a, c0=c0: lerp3(c0, DARK, 0.4 * math.sin(t * 9 + a)), lambda t: {limb_bone: t, body_bone: 1.0 - t}, 0, 7)
    return g.build("Gore_" + j), cords.build("Cord_" + j)


def show_from(o, start, end=None):
    """Preview only: the game does its own swapping."""
    for f, hidden in ([(0, True)] if start else []) + [(start or 0, False)] + ([(end, True)] if end else []):
        o.hide_render = hidden
        o.keyframe_insert("hide_render", frame=f)


# ---------------------------------------------------------------- build
key_victim()
setup_baba()
bpy.context.view_layer.update()
reach_report()
bake(baba)
for o in [o for o in bpy.data.objects if o.type == 'EMPTY' and o.name.startswith(("FootT_", "IK_"))]:
    bpy.data.objects.remove(o)
scene.frame_set(0)
pieces, rims = cut_body()
body_parts = [join(pieces["Core"], "Core")]
for j in ORDER:
    snap = TEAR[j]["snap"]
    whole = join(pieces["Whole_" + j], "Whole_" + j)
    gore, cord = wound(j, rims[j])
    torn = join(pieces["Torn_" + j] + [gore], "Torn_" + j)
    show_from(whole, 0, snap)
    show_from(torn, snap)
    show_from(cord, snap, snap + 6)
    body_parts += [whole, torn, cord]
for o in body_parts:
    print("INFO_PIECE", o.name, len(o.data.polygons), [m.name for m in o.data.materials])
staff = bpy.data.objects.get("BabaRoga_Staff")
if staff:
    staff.hide_render = True
os.makedirs(os.path.join(HERE, "renders"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "BabaRoga_PotCutscene.blend"))
print("BUILD OK")


def setup_render(w, h):
    r = scene.render
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            r.engine = engine
            break
        except TypeError:
            pass
    r.resolution_x, r.resolution_y = w, h
    r.resolution_percentage = 100
    try:
        scene.eevee.taa_render_samples = 16
    except AttributeError:
        pass


def shot_at(f):
    return [n for n, start in SHOT_FRAMES if start <= f][-1]


def stills(frames):
    setup_render(640, 360)
    scene.timeline_markers.clear()
    scene.render.image_settings.file_format = 'JPEG'
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.10, 0.11, 1)
    for f in frames:
        scene.frame_set(f)
        scene.camera = cams[shot_at(f)]
        scene.render.filepath = os.path.join(HERE, "renders", "s_%03d.jpg" % f)
        bpy.ops.render.render(write_still=True)


if MODE in ("stills", "all"):
    picked = [int(x) for x in ARGS[2].split(",")] if len(ARGS) > 2 else [0, 20, 40, 52, 60, 68, 73, 76, 80, 85, 91, 98, 106, 116, 119, 123, 130, 142, 150, 157, 160, 165, 173, 186, 195, 200, 203, 207, 213,
                                                                          222, 230, 238, 243, 246, 250, 258, 266, 274, 280, 288, 294, 299, 312, 330, 350, 368]
    stills(picked)
    print("DONE stills")


def export_glb(path):
    """Her skeleton (the game supplies her meshes), his body in pieces, the cameras and one animation.
    His materials go out empty under their own names, and the game fills them from Caretaker.glb."""
    me = bpy.data.meshes.new("BabaRogaRig_Skin")
    me.from_pydata([(0, 0, 0), (0.001, 0, 0), (0, 0.001, 0)], [], [(0, 1, 2)])
    dummy = bpy.data.objects.new("BabaRogaRig_Skin", me)
    scene.collection.objects.link(dummy)
    dummy.parent = baba
    dummy.vertex_groups.new(name="Pelvis").add([0, 1, 2], 1.0, 'REPLACE')
    dummy.modifiers.new("Armature", 'ARMATURE').object = baba
    for o in body_parts:
        o.animation_data_clear()
        o.hide_render = False
        for i, m in enumerate(o.data.materials):
            if m.node_tree:
                name = m.name
                m.name = name[:50] + "_full"
                plain = bpy.data.materials.new(name)
                for other in body_parts:
                    for k, n in enumerate(other.data.materials):
                        if n == m:
                            other.data.materials[k] = plain
                plain.use_nodes = True
                plain["plain"] = True
    keep = [baba_root, baba, dummy, vic_root, vic] + body_parts + list(cams.values())
    bpy.ops.object.select_all(action='DESELECT')
    for o in keep:
        o.select_set(True)
    scene.name = "PotDeath"
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_cameras=True,
                              export_animations=True, export_animation_mode='SCENE', export_anim_scene_split_object=False,
                              export_force_sampling=True, export_optimize_animation_size=True, export_materials='EXPORT',
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_image_format='NONE')
    print("INFO_EXPORT", os.path.getsize(path))


if MODE in ("export", "all"):
    export_glb(os.path.join(HERE, "BabaRoga_PotDeath.glb"))
    print("DONE export")
