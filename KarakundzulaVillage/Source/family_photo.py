"""Takes the family photo that hangs over the Christmas table, with Blender's bodies (CC0) sitting at the real table.
blender -b --factory-startup --python family_photo.py -- <repository> <folder with the village .glb files> <output folder> [samples] [names]
Writes photo_0.png (nobody knows who the fourth is), photo_1.png (clear, with the bell) and photo_2.png (all smile).
age_photo.py then turns them into old prints. Room metres: x right, y away from the front door, z up; the table's middle is 0, 0."""
import bpy, math, random, sys
from mathutils import Matrix, Vector as V, noise

REPO, MODELS, OUT = sys.argv[sys.argv.index("--") + 1:][:3]
rest = sys.argv[sys.argv.index("--") + 4:]
SAMPLES, WANT = int(rest[0]) if rest else 96, rest[1:] or ["0", "1", "2"]
EYE = V((-.12, -2.95, 1.62))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
rng = random.Random(4)


def material(name, color, rough=.8, texture=None, scale=1.0, metal=0.0, sss=0.0, bump=0.0, bump_scale=300):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = (*color, 1), rough, metal
    b.inputs["Subsurface Weight"].default_value = sss
    b.inputs["Subsurface Scale"].default_value = .01
    co = t.nodes.new("ShaderNodeTexCoord")
    if texture:
        img, mix, mp = t.nodes.new("ShaderNodeTexImage"), t.nodes.new("ShaderNodeMix"), t.nodes.new("ShaderNodeMapping")
        img.image = bpy.data.images.load(f"{REPO}/Textures/{texture}", check_existing=True)
        img.projection, img.projection_blend = "BOX", .2
        mp.inputs["Scale"].default_value = (scale,) * 3
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs[0].default_value = 1
        t.links.new(co.outputs["Object"], mp.inputs[0]); t.links.new(mp.outputs[0], img.inputs[0]); t.links.new(img.outputs[0], mix.inputs[6])
        mix.inputs[7].default_value = (*color, 1)
        t.links.new(mix.outputs[2], b.inputs["Base Color"])
        h = img.outputs[0]
    if bump:
        bm = t.nodes.new("ShaderNodeBump")
        bm.inputs["Strength"].default_value, bm.inputs["Distance"].default_value = bump, .004
        if not texture:
            nz = t.nodes.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = bump_scale
            t.links.new(co.outputs["Object"], nz.inputs[0]); h = nz.outputs[0]
        t.links.new(h, bm.inputs["Height"]); t.links.new(bm.outputs[0], b.inputs["Normal"])
    return m


WOOD, WOOL = "wood/old_planks_02_diff_1k.jpg", "cloth/poly_wool_herringbone_diff_1k.jpg"
M = {"Boards": material("boards", (.8, .72, .65), .8, WOOD, .5, bump=.5), "Toy": material("toy", (2.6, 1.05, .2), .6, WOOD, 2, bump=.3), "Iron": material("iron", (.05, .05, .05), .4),
     "Brass": material("brass", (.95, .62, .14), .3, metal=1), "Scarf": material("scarf", (1.6, .06, .05), .9, WOOL, 3, bump=.6), "Bread": material("bread", (.42, .36, .3), .7, bump=.4),
     "Wax": material("wax", (.85, .8, .68), .5, sss=.4), "Coat": material("coat", (.22, .2, .2), .95, WOOL, 3, bump=.8), "Vest": material("vest", (.6, .54, .48), .95, WOOL, 3, bump=.8),
     "Shirt": material("shirt", (.95, .92, .85), .9, "cloth/rough_linen_diff_1k.jpg", 2.5, bump=.6), "Skin": material("skin", (.62, .43, .34), .52, sss=.25, bump=.18, bump_scale=420),
     "Hair": material("hair", (.035, .025, .02), .5), "Fur": material("fur", (.05, .045, .04), .95, bump=1.0, bump_scale=160), "Wall": material("wall", (.85, .85, .85), .95, "walls/broken_wall_diff_1k.jpg", .42, bump=1.0)}


def eye_material(centre_to_camera):
    """White, iris and pupil, turned to the camera whichever way the head points."""
    m = bpy.data.materials.new("eye")
    m.use_nodes = True
    t = m.node_tree
    b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = .06
    g, d, r = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeVectorMath"), t.nodes.new("ShaderNodeValToRGB")
    d.operation = "DOT_PRODUCT"
    d.inputs[1].default_value = centre_to_camera
    t.links.new(g.outputs["Normal"], d.inputs[0]); t.links.new(d.outputs["Value"], r.inputs[0]); t.links.new(r.outputs[0], b.inputs["Base Color"])
    e = r.color_ramp.elements
    e[0].position, e[0].color = .835, (.72, .68, .64, 1)
    e[1].position, e[1].color = .85, (.05, .035, .025, 1)
    for at, c in ((.955, (.13, .085, .05, 1)), (.972, (.004, .004, .004, 1))):
        e.new(at).color = c
    return m


def link(o):
    sc.collection.objects.link(o)
    return o


def bring(path, mats=True):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    out = [o for o in new if o.type == "MESH"]
    for o in out:
        w = o.matrix_world.copy(); o.parent = None; o.matrix_world = w
        if mats:
            for s in o.material_slots:
                s.material = M.get(s.material.name.split(".")[0], M["Boards"])
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    return out


def put(path, at, turn=0.0, mats=True, tilt=None, size=1.0):
    objs = bring(path, mats)
    for o in objs:
        o.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ (tilt or Matrix()) @ Matrix.Scale(size, 4) @ o.matrix_world
    return objs


# ---------- the room ----------
put(f"{MODELS}/table.glb", (0, 0, 0), 90)
CHAIR = f"{REPO}/Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/painted_wooden_chair_02/painted_wooden_chair_02_1k.gltf"
SEATS = {"fourth": ((0, 1.27, 0), 0), "father": ((-.82, 0, 0), 90), "mother": ((.82, .4, 0), -90), "child": ((.82, -.5, 0), -90)}
for at, turn in SEATS.values():
    put(CHAIR, at, turn, False)
put(f"{MODELS}/loaf.glb", (0, 0, .765))
for x, y in ((0, .72), (-.26, 0), (.26, .3), (.26, -.5)):
    put(f"{MODELS}/plate_empty.glb", (x, y, .762))
for x, y in ((.27, .8), (-.24, .3), (.2, .03), (.2, -.78)):
    bpy.ops.mesh.primitive_cylinder_add(radius=.026, depth=.13, location=(x, y, .825), vertices=32)
    bpy.context.object.data.materials.append(M["Wax"])
for loc, rot in (((0, 2.35, 1.3), (90, 0, 0)), ((3.1, 0, 1.3), (90, 0, 90)), ((-3.7, 0, 1.3), (90, 0, 90)), ((0, 0, 0), (0, 0, 0))):
    bpy.ops.mesh.primitive_plane_add(size=9, location=loc, rotation=[math.radians(a) for a in rot])
    bpy.context.object.data.materials.append(M["Wall"] if rot[0] else M["Boards"])


# ---------- the people ----------
def ramp(x, a, b):
    t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)


def strands(name, roots, mat, thick=.00035):
    """Hairs as thin curves: (root, tip, sideways bend)."""
    c = bpy.data.curves.new(name, "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution = "3D", thick, 0
    for a, b, k in roots:
        s = c.splines.new("POLY"); s.points.add(3)
        for i in range(4):
            t = i / 3
            s.points[i].co = (*(a.lerp(b, t) + k * (4 * t * (1 - t))), 1)
            s.points[i].radius = 1 - t * .8
    c.materials.append(mat)
    return link(bpy.data.objects.new(name, c))


def person(who, sex, scale, head, build, turn, look, lean, smile, outfit):
    """One of the free bodies, dressed and sat down. head scales the head, build the width; look turns the head."""
    base = f"GEO-body_{sex}_realistic"
    with bpy.data.libraries.load(f"{REPO}/Models/CharacterRemake/BlenderSource/ThirdParty/human_base_meshes_bundle.blend") as (a, b):
        b.objects = [base, base + ".eye.L", base + ".eye.R"]
    src, *eyes = b.objects
    link(src)
    apart = src.location.x  # the bodies stand side by side in their file
    src.location = (0, 0, 0)
    mr = src.modifiers[0]
    mr.levels = mr.render_levels = mr.sculpt_levels = 2
    me = bpy.data.meshes.new_from_object(src.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    top = max(v.co.z for v in me.vertices)
    cx = 0.0
    eye_z = 1.57 if sex == "male" else 1.53
    chin, hip, sh = eye_z - .125, .9 * top / 1.69, 1.4 * top / 1.69
    front = min(v.co.y for v in me.vertices if v.co.z > chin)
    mouth = V((0, 0, eye_z - .078))
    young = who == "child"
    centres = {(1 if o.location.x > apart else -1): V((o.location.x - apart, o.location.y, o.location.z)) for o in eyes}
    n0 = [v.normal.copy() for v in me.vertices]
    rest = [v.co.copy() for v in me.vertices]

    def pose(p, nrm=None, off=0.0):
        """Rest position to the seat."""
        q = p.copy()
        if young and q.z > chin - .03:  # a short face with large eyes
            w = ramp(q.z, chin - .03, chin + .01)
            for c in centres.values():
                g = math.exp(-((q.x - c.x) ** 2 + (q.z - c.z) ** 2) / .0005) if q.y < 0 else 0
                q.x, q.z = q.x + (q.x - c.x) * .2 * g, q.z + (q.z - c.z) * .2 * g
            if q.z < eye_z:
                q.z = eye_z - (eye_z - q.z) * (1 - .13 * w)
            q.x *= 1 + .05 * w * ramp(eye_z + .02 - q.z, 0, .05)
        if smile and q.z > chin and q.y < front + .06:
            for s in (-1, 1):
                w = math.exp(-((q.x - s * .025) ** 2 + (q.z - mouth.z) ** 2) / .00016)
                q += V((s * .008, .004, .017)) * w * smile
                w = math.exp(-((q.x - s * .035) ** 2 + (q.z - mouth.z - .03) ** 2) / .0004)
                q += V((s * .002, -.007, .006)) * w * smile
        if nrm is not None:
            q += nrm * off
        # head
        w = ramp(q.z, chin - .055, chin + .005)
        neck = V((0, .02, chin - .02))
        r = Matrix.Rotation(math.radians(look) * w, 3, "Z") @ Matrix.Rotation(math.radians(lean) * w, 3, "Y")
        q = neck + r @ ((q - neck) * (1 + (head - 1) * w))
        # arms: down at the side, then the forearm forward onto the lap
        side = 1 if p.x > 0 else -1
        d = V((abs(p.x) - .165, 0, p.z - (sh - .02)))
        if w == 0 and abs(p.x) > .13 and p.z > hip - .35:
            along = d.x * .55 - d.z * .83
            aw = ramp(abs(p.x) + (sh - p.z) * -.18, .13, .2) if p.z > sh - .28 else (1.0 if abs(p.x) > .2 + (sh - .28 - p.z) * .25 else 0)
            if aw > 0:
                c = V((side * .165, 0, sh - .02))
                v = Matrix.Rotation(side * math.radians(20) * aw, 3, "Y") @ (q - c)
                el = V((side * .1, .01, -.27))
                b = ramp(along, .24, .32) * aw
                if b > 0:
                    v = el + Matrix.Rotation(side * math.radians(28) * b, 3, "Z") @ Matrix.Rotation(-math.radians(62) * b, 3, "X") @ (v - el)
                return finish(c + v)
        if p.z < hip and abs(p.x) < .33 and w == 0:  # legs: forward from the hip, down from the knee
            t, thigh = hip - q.z, .43
            a = math.radians(88) * ramp(t, -.02, .12)
            y, z = q.y, 0
            fwd = V((0, -math.sin(a), -math.cos(a)))
            up = V((0, math.cos(a), -math.sin(a)))
            if t < thigh:
                q = V((q.x, 0, hip)) + fwd * t + up * y
            else:
                q = V((q.x, -thigh - y * .1 + y, hip - (t - thigh) + .02))
        return finish(q)

    def finish(q):
        q = V((q.x * build, q.y * build, q.z - hip)) * scale
        q = V((q.x, q.y, q.z + .55 + .02))
        at, face = SEATS[who]
        back = Matrix.Rotation(math.radians(face), 3, "Z") @ V((0, .06, 0))
        return V(at) + back + Matrix.Rotation(math.radians(face + turn), 3, "Z") @ q

    for v in me.vertices:
        v.co = pose(rest[v.index])
    for p in me.polygons:
        p.use_smooth = True
    me.materials.clear(); me.materials.append(M["Skin"])
    skin = link(bpy.data.objects.new(who, me))
    for o in eyes:
        em = o.data.copy()
        c = V((o.location.x - apart, o.location.y, o.location.z))
        for v in em.vertices:
            v.co = pose(c + v.co)
        em.materials.clear(); em.materials.append(eye_material((EYE - pose(c)).normalized()))
        for p in em.polygons:
            p.use_smooth = True
        link(bpy.data.objects.new(who + "_eye", em))
        bpy.data.objects.remove(o)
    bpy.data.objects.remove(src)

    # clothes: the same skin, further out and with the muscles smoothed away
    def shell(name, keep, off, mat, smooth=0, wrinkle=.0, thick=.004, finefreq=9, loose=0):
        faces = [p.vertices[:] for p in me.polygons if all(keep(rest[i]) for i in p.vertices)]
        used = sorted({i for f in faces for i in f})
        at = {i: k for k, i in enumerate(used)}
        pts = [rest[i].copy() for i in used]
        if smooth:
            near = [[] for _ in used]
            for f in faces:
                for a, b in zip(f, f[1:] + f[:1]):
                    near[at[a]].append(at[b]); near[at[b]].append(at[a])
            for _ in range(smooth):
                pts = [p * .4 + sum((pts[j] for j in near[i]), V()) * (.6 / len(near[i])) for i, p in enumerate(pts)]
        if loose:  # hangs from the shoulders like cloth, instead of following the chest
            for p in pts:
                if p.z < sh + .02 and abs(p.x) < .19 and p.y < .03:
                    w = ramp(sh + .02 - p.z, 0, .09) * ramp(.19 - abs(p.x), 0, .05) * ramp(.03 - p.y, 0, .04)
                    p.y += (-loose * math.sqrt(1 - (p.x / .27) ** 2) - p.y) * w
        co = []
        for i, p in zip(used, pts):
            o = off(rest[i]) if callable(off) else off
            o += wrinkle * noise.fractal(V((p.x * finefreq, p.y * finefreq, p.z * finefreq * .55)), 1, 2, 3)
            co.append(pose(p + n0[i] * o))
        m2 = bpy.data.meshes.new(name)
        m2.from_pydata(co, [], [[at[i] for i in f] for f in faces])
        m2.materials.append(M[mat])
        for p in m2.polygons:
            p.use_smooth = True
        o = link(bpy.data.objects.new(name, m2))
        so = o.modifiers.new("t", "SOLIDIFY"); so.thickness, so.offset = thick, 1
        return o

    hand = lambda p: abs(p.x) > .33 and p.z < .98 * top / 1.69
    collar = sh + .035
    shell(who + "_shirt", lambda p: p.z < collar + .045 and p.z > hip - .1 and abs(p.x) < .3, .008, "Shirt", 8, .006, loose=.122)
    open_ = outfit["open"]
    shell(who + "_coat", lambda p: hip - .12 < p.z < collar + .012 and not hand(p) and not (p.y < .02 and abs(p.x) < open_ * ramp(p.z, sh - .3, collar) + .002), .02, outfit["coat"], 24, .02, .009, 7, .132)
    shell(who + "_trousers", lambda p: p.z < hip + .03 and not hand(p) and abs(p.x) < .33, .018, "Coat", 12, .014)
    if outfit["hat"] == "scarf":
        # ties under the chin and falls over the shoulders
        def covers(p):
            if p.z > chin - .01:
                face = ((p.x / .064) ** 2 + ((p.z - eye_z + .018) / .098) ** 2) < 1 and p.y < -.005
                return not face
            return p.z > sh - .02 and abs(p.x) < .17
        shell(who + "_scarf", covers, lambda p: .016 + .012 * ramp(p.z, eye_z, top), "Scarf", 14, .009, .003, 13)
    elif outfit["hat"] == "fur":
        shell(who + "_hair", lambda p: p.z > eye_z - .01 and (p.y > .0 or p.z > eye_z + .06), .006, "Hair", 4, .004)
        line = lambda p: eye_z + .05 - .035 * ramp(p.y, -.06, .06)
        shell(who + "_hat", lambda p: p.z > line(p), lambda p: .022 + .045 * ramp(p.z, eye_z + .05, top), "Fur", 10, .01, .006, 28)
    if outfit["hat"] == "hair":
        line = lambda p: eye_z + (.062 if p.y < -.03 else .062 - .085 * ramp(p.y, -.03, .02)) + .008 * noise.noise(V((p.x * 60, p.y * 40, 1)))
        shell(who + "_hair", lambda p: p.z > line(p) and not (abs(p.x) > .068 and p.z < eye_z + .02 and p.y < .03), .009, "Hair", 3, .008, .003, 30)
        roots = []
        scalp = [i for i, p in enumerate(rest) if p.z > line(p) + .004]
        for _ in range(5200):
            i = rng.choice(scalp); p, n = rest[i], n0[i]
            sweep = V((.5 if p.x > -.02 else -.5, -.35 if p.y < 0 else .2, -.5)) + V((rng.uniform(-.3, .3), rng.uniform(-.3, .3), rng.uniform(-.2, .2)))
            a = p + n * .006
            roots.append((pose(a), pose(a + n * .012 + sweep * .028), pose(a + n * .008) - pose(a)))
        strands(who + "_strands", roots, M["Hair"], .0005)
    # only the head and the hands are bare
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if rest[v.index].z < collar + .02 and not (hand(rest[v.index]) or (abs(rest[v.index].x) > .3 and rest[v.index].z < 1.04 * top / 1.69))], context="VERTS")
    whole = [p.vertices[:] for p in me.polygons]
    bm.to_mesh(me); bm.free()
    # brows, and what grows on the lip
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(rest, whole)
    def on_face(x, z, up=.0):
        hit, nn, _, _ = tree.ray_cast(V((x, -.4, z)), V((0, 1, 0)))
        return hit + nn * up
    roots = []
    for s in (-1, 1):
        ex = abs(centres[s].x)
        for _ in range(outfit["brows"]):
            t = rng.random()
            x = s * (ex - .018 + t * .04); z = eye_z + .0215 + .004 * math.sin(t * 2.2 + .5) + rng.uniform(-.0035, .0035) * (1.2 - t)
            roots.append((pose(on_face(x, z, -.0003)), pose(on_face(x + s * .008, z + .002, .0018)), V()))
        for _ in range(outfit.get("moustache", 0)):
            t = rng.random() ** .8
            x = s * t * .03; z = mouth.z + .0135 - .004 * t + rng.uniform(-.004, .003)
            roots.append((pose(on_face(x, z, -.0003)), pose(on_face(min(abs(x) + .014, .045) * s, z - .008 + .004 * t, .006)), pose(on_face(x, z, .003)) - pose(on_face(x, z))))
        for _ in range(60):  # lashes
            t = rng.random()
            x = s * (ex - .013 + t * .027); z = eye_z + .0045 + .0035 * math.sin(t * 3.1)
            roots.append((pose(on_face(x, z, .0002)), pose(on_face(x, z, .0045) + V((0, 0, .003))), V()))
    if roots:
        strands(who + "_brows", roots, M["Hair"], .00042)
    return pose, on_face, mouth


def take(kind):
    """0: before anyone knows. 1: the fourth is clear and has the bell. 2: everyone smiles."""
    smile = 1.0 if kind == 2 else 0.0
    pose, on_face, mouth = person("father", "male", 1.0, 1.0, 1.0, -62, -10, 2, smile * .9, {"coat": "Coat", "open": .07, "hat": "fur", "brows": 260, "moustache": 900})
    a = pose(on_face(.022, mouth.z - .001, .0)); b = pose(on_face(.022, mouth.z - .001, .0) + V((.075, -.075, -.03)))
    objs = bring(f"{MODELS}/pipe.glb")
    d = (b - a).normalized()
    for o in objs:  # stem to the lips, bowl up
        x = -d; y = V((0, 0, 1)).cross(x).normalized(); z = x.cross(y)
        R = Matrix((x, y, z)).transposed().to_4x4()
        o.matrix_world = Matrix.Translation(a) @ R @ Matrix.Translation((-.103, 0, -.031)) @ o.matrix_world
    person("mother", "female", 1.0, 1.0, 1.08, 58, 8, -3, smile, {"coat": "Vest", "open": .06, "hat": "scarf", "brows": 90})
    person("child", "female", .74, 1.24, .98, 54, 6, 4, .25 + .75 * smile, {"coat": "Vest", "open": .05, "hat": "hair", "brows": 45})
    person("fourth", "male", .97, 1.02, .9, 0, 2, -2, smile, {"coat": "Coat", "open": .075, "hat": "hair", "brows": 190})
    put(f"{MODELS}/wooden_horse.glb", (.06, -.5, .763), 192, size=1.3)
    if kind:
        put(f"{MODELS}/hand_bell.glb", (-.13, .6, .763), 20, size=1.2)


def lamp(kind, at, to, energy, size, color):
    l = bpy.data.lights.new("lamp", kind)
    l.energy, l.color = energy, color
    if kind == "AREA":
        l.size = size
    else:
        l.shadow_soft_size = size
    o = link(bpy.data.objects.new("lamp", l))
    o.location = at
    o.rotation_euler = (V(to) - V(at)).to_track_quat("-Z", "Y").to_euler()


sc.world = bpy.data.worlds.new("w")
sc.world.color = (.05, .05, .055)
cam = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
cam.location = EYE
cam.data.lens = 47
cam.rotation_euler = (V((.04, .3, 1.03)) - EYE).to_track_quat("-Z", "Y").to_euler()
cam.data.dof.use_dof, cam.data.dof.focus_distance, cam.data.dof.aperture_fstop = True, 3.5, 5.6
sc.camera = cam
sc.render.engine = "CYCLES"
try:
    p = bpy.context.preferences.addons["cycles"].preferences
    p.compute_device_type = "OPTIX"; p.get_devices()
    for d in p.devices:
        d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"
except Exception as e:
    print("CPU", e)
sc.cycles.samples, sc.cycles.use_denoising = SAMPLES, True
sc.render.resolution_x, sc.render.resolution_y = 1230, 840
sc.view_settings.view_transform = "Standard"
lamp("AREA", (-1.5, -3.0, 2.5), (0, .5, 1.0), 130, .5, (1, .95, .88))  # the photographer's flash
lamp("AREA", (2.6, -1.8, 2.2), (.4, .4, 1.0), 26, 1.6, (1, .95, .9))
lamp("POINT", (-2.8, .6, .8), (0, 0, 0), 18, .3, (1, .7, .45))
keep = set(bpy.data.objects)
for kind in WANT:
    take(int(kind))
    sc.render.filepath = f"{OUT}/photo_{kind}.png"
    bpy.ops.render.render(write_still=True)
    print("PHOTO", kind)
    for o in [o for o in bpy.data.objects if o not in keep]:
        bpy.data.objects.remove(o)
