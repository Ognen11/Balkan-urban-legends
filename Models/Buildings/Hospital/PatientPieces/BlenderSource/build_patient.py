"""The dead patient on the hospital bed: gown, a cloth over the face, the mattress and pillow under her.
Run one stage after the other:  blender -b --factory-startup -P build_patient.py -- <drape|dress|game> <work folder>
The body is the CC0 realistic female from Blender Studio's Human Base Meshes. The shared steps come from build_hanged_body.py.
Origin = middle of the bed on top of the bed frame, head towards +x, Godot's +z is the window side."""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
HANGED = os.path.join(HERE, "../../../../BabaRoga/HangedBody/BlenderSource/build_hanged_body.py")
with open(HANGED, encoding="utf-8") as shared:  # its last line runs a stage, everything above only defines things
    source = shared.read().rsplit("\n{", 1)[0].replace("os.path.abspath(__file__)", "os.path.abspath(HANGED)")
for old, new in (("HangedBody_", "Patient_"), ("HangedBody.glb", "Patient.glb"), ('Graph("HangedBody")', 'Graph("Patient")'), ('join("Bough"', 'join("Bed"'),
                 ('    scene.render.engine = "CYCLES"\n    bake = ', '    small_bed(fixed)\n    scene.render.engine = "CYCLES"\n    bake = ')):
    assert old in source, old
    source = source.replace(old, new)
exec(compile(source, HANGED, "exec"), globals())

WORK = os.path.abspath(WORK)
CENTRE_X = -1.3401
FRAMES = 60
THICK = 0.13                 # mattress
SHIFT = 0.13                 # she lies close to the door side (blender +y)
LIE = Matrix(((0, 0, 1, -0.80), (-1, 0, 0, SHIFT), (0, -1, 0, THICK + 0.098), (0, 0, 0, 1)))  # standing -> on her back
JOINTS = {
    "hips": ((0, .0, .88), (0, .0, 1.03), None), "chest": ((0, .0, 1.03), (0, .0, 1.36), "hips"),
    "neck": ((0, .0, 1.36), (0, -.035, 1.45), "chest"), "head": ((0, -.035, 1.45), (0, -.04, 1.64), "neck"),
    "arm": ((.150, .025, 1.315), (.235, .03, 1.095), "chest"), "fore": ((.235, .03, 1.095), (.325, -.02, .925), "arm"),
    "hand": ((.325, -.02, .925), (.385, -.09, .72), "fore"),
    "thigh": ((.085, .0, .86), (.10, -.01, .48), "hips"), "shin": ((.10, -.01, .48), (.125, .045, .08), "thigh"),
    "foot": ((.125, .045, .08), (.17, -.10, .02), "shin"),
}
# where each bone points (standing: x = her left, -y = her front, z = up) and how far it is rolled about itself
AIM = {
    "head": ((-.22, -.16, 1), -24),
    "arm.R": ((-.86, .42, -.30), -30), "fore.R": ((-.50, .84, -.16), -30), "hand.R": ((-.16, .98, -.05), -10),
    "arm.L": ((.46, .10, -.88), 55), "fore.L": ((.16, .03, -.98), 70), "hand.L": ((.02, .02, -1), 70),
    "thigh.R": ((-.10, .02, -1), -14), "shin.R": ((-.05, .10, -1), -16), "foot.R": ((-.42, -.60, -.70), -8),
    "thigh.L": ((.20, -.12, -1), 24), "shin.L": ((-.03, .22, -1), 24), "foot.L": ((.50, -.48, -.72), 8),
}


def load_body(level):
    with bpy.data.libraries.load(BUNDLE) as (_, wanted):
        wanted.objects = ["GEO-body_female_realistic"]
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


def loosen(gown, body):
    """A gown hangs from the outermost points: every height takes the widest outline of the body around it."""
    way = np.stack([np.cos(np.linspace(0, 2 * np.pi, 64, endpoint=False)), np.sin(np.linspace(0, 2 * np.pi, 64, endpoint=False))], 1)
    for x in gown.data.vertices:
        z = x.co.z
        if abs(x.co.x) > 0.165 and z > 1.12 or z > 1.33:
            continue
        near = body[(abs(body[:, 2] - z) < 0.075) & (abs(body[:, 0]) < 0.19)][:, :2]
        at = np.array([x.co.x, x.co.y])
        reach = (near @ way.T).max(0) + 0.022
        mine = way @ at
        k = np.argmin(reach - mine)  # the side of the outline it is closest to
        out = way[k] * (reach[k] - mine[k]) * float(smooth(1.33, 1.24, z))
        x.co.x += out[0]
        x.co.y += out[1]


def limp_hands(v, tile):
    """curl() knows the man's wrists; hers sit a little lower and further in."""
    off = np.stack([np.sign(v[:, 0]) * 0.02, np.full(len(v), -0.035), np.full(len(v), 0.018)], 1)
    moved = v + off
    curl(moved, tile)
    part = np.unique(tile[1][np.isin(tile[0], HANDS)])
    v[part] = (moved - off)[part]


def pose(rig):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for name, (way, roll) in AIM.items():
        p = rig.pose.bones[name]
        rest = p.bone.matrix_local.to_3x3()
        way = Vector(way).normalized()
        swing = (rest @ Vector((0, 1, 0))).rotation_difference(way).to_matrix()
        turn = Matrix.Rotation(math.radians(roll), 3, way) @ swing @ rest
        bpy.context.view_layer.update()
        at = p.parent.matrix @ p.parent.bone.matrix_local.inverted() @ p.bone.matrix_local.translation
        p.matrix = Matrix.Translation(at) @ turn.to_4x4()
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def freeze(o):
    o.data = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.vertex_groups.clear()
    o.parent = None
    o.matrix_world = Matrix.Identity(4)


def cushion(name, size, centre, cuts, puff, seed):
    """Mattress or pillow: a box with round edges and an uneven top."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    from mathutils import noise
    for x in bm.verts:
        c = x.co * 2
        a, b = min(1.0, abs(c.x)), min(1.0, abs(c.y))
        edge = (1 - a ** puff[1]) * (1 - b ** puff[1])
        z = c.z * (puff[0] + (1 - puff[0]) * edge ** 0.5) if puff[0] < 1 else c.z
        round_ = 1 - 0.018 * abs(c.z) ** 6 / size[1]
        x.co = Vector((c.x * size[0] / 2 * round_, c.y * size[1] / 2 * round_, z * size[2] / 2))
        x.co += Vector(centre)
        if c.z > 0:
            x.co.z += 0.010 * noise.noise(x.co * 5 + Vector((seed, 0, 0)))
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    return link(name, me)


def hit(o, thick=0.004, rub=12):
    o.modifiers.new("Hit", "COLLISION")
    o.collision.thickness_outer, o.collision.cloth_friction = thick, rub


def drape():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, FRAMES
    rig = build_rig()
    rig.animation_data_clear()
    for p in rig.pose.bones:
        p.matrix_basis = Matrix.Identity(4)
    body = link("Body", load_body(1))
    # the weight solver gives up on a body this small, so it works on one ten times the size
    for o in (rig, body):
        o.data.transform(Matrix.Scale(10, 4))
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    for o in (rig, body):
        o.data.transform(Matrix.Scale(0.1, 4))
    for mode in ("EDIT", "OBJECT"):  # makes the rig notice its new size
        bpy.ops.object.mode_set(mode=mode)
    bare = [x.co.to_tuple(2) for x in body.data.vertices if not x.groups]
    print("BARE", len(bare), bare[:12], len(body.vertex_groups))
    assert len(bare) < 20
    body.modifiers["Armature"].use_deform_preserve_volume = True
    v = read(body.data)[0]
    tree = KDTree(len(v))
    for i, p in enumerate(v):
        tree.insert(p, i)
    tree.balance()
    fv, fn, fq, tile = read(load_body(1))
    fv = fv.copy()
    limp_hands(fv, (tile, fq))
    mid = fv[fq].mean(1)
    # what the gown and the cloth hide is left out, all but a margin
    skin, _ = cut("Skin", fv, fq, np.isin(tile, HANDS + FEET + CALVES) | (np.isin(tile, ARMS) & (mid[:, 2] < 1.27)) | (mid[:, 2] > 1.30) | (np.isin(tile, HIPS) & (mid[:, 2] < 0.70)))
    cv, cn, cq, tile = read(body.data)
    mid = cv[cq].mean(1)
    arm = np.isin(tile, ARMS) & (mid[:, 2] > 1.15)
    torso = np.isin(tile, TORSO + HIPS + (0, 2))
    gown, _ = cut("Gown", cv + cn * 0.014, cq, arm | (torso & (mid[:, 2] > 0.86) & (mid[:, 2] < 1.37)))
    loosen(gown, cv[np.unique(cq[torso])])
    relax(gown, 12)
    bm = bmesh.new()
    bm.from_mesh(gown.data)
    hem = [e for e in bm.edges if e.is_boundary and max(x.co.z for x in e.verts) < 0.93 and max(abs(x.co.x) for x in e.verts) < 0.24]
    for step in range(22):  # down to the knees
        grown = bmesh.ops.extrude_edge_only(bm, edges=hem)["geom"]
        for x in (g for g in grown if isinstance(g, bmesh.types.BMVert)):
            x.co.z -= 0.0185
            x.co += Vector((x.co.x, x.co.y, 0)).normalized() * 0.0015
        hem = [g for g in grown if isinstance(g, bmesh.types.BMEdge)]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(gown.data)
    bm.free()
    gown.data.polygons.foreach_set("use_smooth", np.ones(len(gown.data.polygons), bool))
    for o in (skin, gown):
        follow(o, rig, body, tree)
    skin.modifiers["Rig"].use_deform_preserve_volume = True
    pose(rig)
    for o in (body, skin, gown):
        freeze(o)
        o.data.transform(LIE)
    bpy.data.objects.remove(rig)
    bv = coords(body)
    head = bv[bv[:, 0] > 0.68]
    print("BODY", bv.min(0).round(3), bv.max(0).round(3), "HEAD", head.min(0).round(3), head.max(0).round(3), flush=True)
    mattress = cushion("Mattress", (1.96, 0.88, THICK), (0, 0, THICK / 2), 30, (1.0, 8), 3)
    pillow = cushion("Pillow", (0.40, 0.60, 0.115), (0.755, SHIFT * 0.6, THICK + 0.040), 18, (0.25, 4), 8)
    # her weight presses the mattress and the pillow in
    from mathutils.bvhtree import BVHTree
    under = BVHTree.FromPolygons([Vector(p) for p in bv], [tuple(p.vertices) for p in body.data.polygons])
    for o, base in ((pillow, THICK + 0.012), (mattress, THICK / 2)):
        for x in o.data.vertices:
            if x.co.z > base:
                low = under.ray_cast(Vector((x.co.x, x.co.y, -0.5)), Vector((0, 0, 1)))[0]
                if low is not None and low.z < x.co.z + 0.004:
                    x.co.z = max(base, low.z - 0.004)
        relax(o, 3, False)
    # cloth for the face
    face = head[np.argmax(head[:, 2])]
    side = 0.54
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=60, y_segments=60, size=side / 2)
    me = bpy.data.meshes.new("Cloth")
    turn = Matrix.Translation((face[0] + 0.035, float(head[:, 1].mean()), face[2] + 0.02)) @ Matrix.Rotation(math.radians(14), 4, "Z")
    bm.transform(turn)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    veil = link("Veil", me)
    gv = coords(gown)
    cloth(gown, np.zeros(len(gv)), 0.30, 10, 0.05, 0.0)
    cloth(veil, np.zeros(len(me.vertices)), 0.30, 15, 0.6, 0.0)
    for o in (gown, veil):
        o.modifiers["Cloth"].settings.vertex_group_mass = ""
    light = body.modifiers.new("Light", "DECIMATE")
    light.ratio = 0.15
    freeze(body)
    for o in (body, mattress, pillow):
        hit(o)
    for frame in range(1, FRAMES + 1):
        scene.frame_set(frame)
        if frame % 10 == 0:
            print("FRAME", frame, flush=True)
    freeze(gown)
    freeze(veil)
    relax(gown, 2, False)
    relax(veil, 6, False)
    for o in (body, mattress, pillow):
        o.modifiers.clear()
    for o in (gown, veil):
        print(o.name, coords(o).min(0).round(3), coords(o).max(0).round(3))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "drape.blend"))
    pass


def look(path, samples=24, shots=("bed", "door", "face", "arm")):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising = samples, True
    scene.view_settings.view_transform = "AgX"
    world = scene.world = bpy.data.worlds.new("Dim")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.06, 0.07, 1)
    eye = bpy.data.objects.new("Eye", bpy.data.cameras.new("Eye"))
    lamp = bpy.data.objects.new("Torch", bpy.data.lights.new("Torch", "SPOT"))
    for o in (eye, lamp):
        scene.collection.objects.link(o)
    lamp.data.energy, lamp.data.spot_size, lamp.data.spot_blend, lamp.data.shadow_soft_size = 180, 1.4, 0.6, 0.05
    scene.camera = eye
    views = {"bed": ((-1.7, 1.5, 1.25), (0.05, 0.05, 0.1), 28), "door": ((-0.4, 2.2, 1.0), (0.1, 0.1, 0.05), 28),
             "face": ((0.1, 0.9, 0.85), (0.75, 0.1, 0.2), 35), "arm": ((0.1, 1.5, 0.5), (0.35, 0.45, 0.0), 35),
             "window": ((-0.5, -1.7, 1.2), (0.1, 0.0, 0.1), 28), "top": ((0.1, 0.0, 2.3), (0.1, 0.02, 0.1), 28)}
    for name in shots:
        at, to, lens = views[name]
        eye.location, eye.data.lens = at, lens
        eye.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        lamp.location, lamp.rotation_euler = Vector(at) + Vector((0.2, 0, 0.25)), eye.rotation_euler
        scene.render.resolution_x, scene.render.resolution_y = 900, 640
        scene.render.filepath = f"{path}_{name}.png"
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(eye)
    bpy.data.objects.remove(lamp)


# where the needles went in: (standing-free) a point above the spot on the lying body, and the way it leans
NEEDLES = [((0.36, 0.60), (0.3, 0.5)), ((0.41, 0.64), (-0.4, 0.2)), ((0.30, 0.50), (0.1, 0.7)), ((0.12, 0.02), (0.3, 0.3)), ((0.06, 0.15), (-0.4, 0.1)),
           ((0.40, 0.10), (0.2, -0.3)), ((-0.36, 0.23), (-0.3, 0.4)), ((-0.42, 0.20), (0.35, 0.3)), ((-0.40, -0.02), (0.2, -0.2)), ((-0.62, 0.22), (0.0, 0.5)),
           ((0.545, 0.20), (0.35, 0.45)), ((0.17, -0.155), (0.2, -0.4)), ((0.10, -0.17), (-0.5, 0.1))]


def hair(head):
    """Wet strands that came out from under the cloth and lie on the pillow."""
    made = []
    mid = np.array([head[:, 0].mean() + 0.03, head[:, 1].mean()])
    ground = [bpy.data.objects[n] for n in ("Pillow", "Mattress")]
    for i in range(190):
        a = rng.uniform(-2.35, 2.35)
        if abs(a) < 0.5 and rng.random() < 0.5:
            continue
        way = np.array([math.cos(a), math.sin(a)])
        long_, bend = rng.uniform(0.13, 0.30), rng.uniform(-2.2, 2.2)
        s = np.linspace(0, 1, 16)
        turn = a + bend * s ** 2 * 0.5
        step = np.stack([np.cos(turn), np.sin(turn)], 1) * long_ / 16
        p = mid + way * 0.075 + np.cumsum(step, 0)
        z = []
        for x, y in p:
            tops = [o.ray_cast(Vector((x, y, 1)), Vector((0, 0, -1))) for o in ground]
            z.append(max([t[1].z for t in tops if t[0]] or [-0.05]))
        z = np.convolve(np.r_[z[0], z, z[-1]], [0.25, 0.5, 0.25], "valid") + 0.003 + 0.05 * (1 - s) ** 6 + rng.uniform(0, 0.004)
        fall = np.flatnonzero(np.diff(z) < -0.022)  # a strand ends where it would leave the pillow
        n = int(fall[0]) if len(fall) else 16
        if n < 5:
            continue
        p, z, s, turn = p[:n], z[:n], np.linspace(0, 1, n), turn[:n]
        width = rng.uniform(0.0025, 0.006) * np.sqrt(np.clip((1 - s) * 1.6, 0.02, 1))
        side = np.stack([-np.sin(turn), np.cos(turn)], 1)
        rows = [np.column_stack([p + side * width[:, None] * k, z + lift]) for k, lift in ((-1, -0.0015), (0, 0.0015), (1, -0.0015))]
        verts = np.stack(rows, 1).reshape(-1, 3)
        me = bpy.data.meshes.new("Hair")
        me.from_pydata(verts.tolist(), [], [(r * 3 + k, r * 3 + k + 1, r * 3 + k + 4, r * 3 + k + 3) for r in range(n - 1) for k in range(2)])
        me.polygons.foreach_set("use_smooth", np.ones(2 * n - 2, bool))
        made.append(link("Hair", me))
    return made


def stained(g, colour, rough, spots, strength=0.97, dark=(0.048, 0.0045, 0.0035, 1)):
    wet = 0.0
    for centre, size in spots:
        wet = g.math("MAXIMUM", wet, g.spot(centre, size))
    rim = g.math("MULTIPLY", wet, g.math("SUBTRACT", 1.0, g.math("MULTIPLY", g.ramp(g.noise(6), 0.35, 0.7), 0.22)))
    return g.mix(g.math("MULTIPLY", rim, strength), colour, dark), g.math("SUBTRACT", rough, g.math("MULTIPLY", wet, 0.35))


def linen(name, tint, spots, scale=2.4, grime=0.6, crease=0.007):
    g = Graph(name)
    weave = g.picture(os.path.join(TEXTURES, "rough_linen_diff_2k.jpg"), scale)
    grey = g.node("ShaderNodeRGBToBW", {0: weave}).outputs[0]
    colour = g.mix(1.0, g.node("ShaderNodeCombineColor", {0: grey, 1: grey, 2: grey}).outputs[0], tint, "MULTIPLY")
    colour = g.mix(g.math("MULTIPLY", g.ramp(g.noise(4), 0.42, 0.70), grime), colour, g.mix(1.0, colour, (0.62, 0.50, 0.33, 1), "MULTIPLY"))
    colour, rough = stained(g, colour, 0.92, spots)
    relief = g.math("ADD", g.math("MULTIPLY", grey, 0.08), g.noise(13, 4, 0.55, (0.5, 1, 1)))
    return g.finish(colour, rough, relief, crease)


def dead_skin(pricks):
    """Drained and waxy on top, dark where the blood sank: the underside, the hanging arm, the finger tips."""
    g = Graph("Dead skin")
    tone = g.mix(g.ramp(g.noise(18), 0.35, 0.65), (0.300, 0.255, 0.205, 1), (0.385, 0.335, 0.275, 1))
    tone = g.mix(g.math("MULTIPLY", g.ramp(g.noise(9, 7, 0.7), 0.50, 0.66), 0.45), tone, (0.190, 0.150, 0.165, 1))
    z = g.math("ADD", g.height(), g.math("MULTIPLY", g.math("SUBTRACT", g.noise(16), 0.5), 0.14))
    tone = g.mix(g.math("MULTIPLY", g.ramp(z, THICK + 0.075, THICK - 0.02), 0.6), tone, (0.150, 0.070, 0.092, 1))
    tone = g.mix(g.math("MULTIPLY", g.ramp(z, -0.10, -0.29), 0.75), tone, (0.070, 0.030, 0.048, 1))
    for p in pricks:
        tone = g.mix(g.math("MULTIPLY", g.spot(p, (0.034, 0.030, 0.05), 0.35), 0.75), tone, (0.110, 0.045, 0.085, 1))
    hollow = g.ramp(g.node("ShaderNodeNewGeometry").outputs["Pointiness"], 0.50, 0.44)
    tone = g.mix(g.math("MULTIPLY", hollow, 0.6), tone, (0.060, 0.034, 0.034, 1))
    # blood ran from each needle down the side she lies on
    runs = [(Vector(p) + Vector((0, 0.012, -0.02)), (0.008, 0.020, 0.05)) for p in pricks]
    tone, rough = stained(g, tone, 0.50, [(tuple(c), s) for c, s in runs] + [((0.40, 0.62, -0.05), (0.018, 0.05, 0.16)), ((0.36, 0.62, -0.26), (0.05, 0.05, 0.07))], 0.95, (0.040, 0.005, 0.004, 1))
    return g.finish(tone, g.math("ADD", rough, g.math("MULTIPLY", g.noise(80), 0.15)), g.math("ADD", g.noise(45, 6), g.math("MULTIPLY", g.noise(420, 3), 0.3)), 0.0012)


def dress_her():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "drape.blend"))
    scene = bpy.context.scene
    o = {n: bpy.data.objects[n] for n in ("Body", "Skin", "Gown", "Veil", "Mattress", "Pillow")}
    head = coords(o["Body"])
    head = head[head[:, 0] > 0.68]
    bpy.data.objects.remove(o.pop("Body"))
    needles = []
    for (x, y), lean in NEEDLES:
        best, turns = None, 0
        while best is None:  # the nearest place that is her and not the bed
            px, py = x + 0.004 * turns * math.cos(turns * 2.4), y + 0.004 * turns * math.sin(turns * 2.4)
            for name in ("Skin", "Gown"):
                ok, at, normal, _ = o[name].ray_cast(Vector((px, py, 1)), Vector((0, 0, -1)))
                if ok and normal.z > 0.3 and (best is None or at.z > best[0].z):
                    best = (at, normal, name)
            turns += 1
        way = (best[1] * 0.6 + Vector((lean[0], lean[1], 1.0))).normalized()
        needles.append((best[0], way, best[2]))
        print("NEEDLE", best[2], best[0].to_tuple(3))
    to_godot = lambda p: [round(p.x, 4), round(p.z, 4), round(-p.y, 4)]
    with open(os.path.join(WORK, "needles.json"), "w") as f:
        json.dump([[to_godot(at), to_godot(way)] for at, way, _ in needles], f)
    veil = coords(o["Veil"])
    top = veil[np.argmax(veil[:, 2])]
    hc = head.mean(0)
    up = float(top[2])
    strands = hair(head)
    m = {}
    m["Gown"] = linen("Gown", (0.60, 0.74, 0.70, 1), [((0.10, 0.10, 0.36), (0.13, 0.11, 0.2)), ((0.02, 0.24, 0.24), (0.17, 0.06, 0.2)), ((-0.12, 0.05, 0.3), (0.08, 0.07, 0.2)),
                              ((0.40, 0.10, 0.36), (0.05, 0.05, 0.2)), ((0.53, 0.16, 0.30), (0.05, 0.09, 0.2)), ((-0.24, 0.24, 0.25), (0.04, 0.05, 0.2))], 3.0)
    m["Veil"] = linen("Veil", (1.0, 0.95, 0.84, 1), [((hc[0] + 0.030, hc[1] - 0.034, up), (0.024, 0.022, 0.09)), ((hc[0] + 0.030, hc[1] + 0.030, up), (0.026, 0.021, 0.09)),
                              ((hc[0] - 0.040, hc[1], up), (0.026, 0.036, 0.09)), ((hc[0] - 0.045, hc[1] + 0.07, up - 0.09), (0.03, 0.04, 0.07))], 3.4, 0.3, 0.003)
    m["Mattress"] = linen("Sheet", (0.86, 0.84, 0.74, 1), [((0.02, 0.30, THICK), (0.34, 0.17, 0.3)), ((0.34, 0.40, 0.07), (0.12, 0.14, 0.3)), ((-0.55, 0.24, THICK), (0.12, 0.09, 0.2)), ((0.22, 0.44, 0.0), (0.05, 0.05, 0.2))], 2.0, 0.8, 0.012)
    m["Pillow"] = linen("Case", (0.92, 0.89, 0.79, 1), [((0.62, 0.20, 0.17), (0.11, 0.09, 0.2)), ((0.80, 0.0, 0.17), (0.05, 0.05, 0.2))], 2.4, 0.7, 0.010)
    m["Skin"] = dead_skin([tuple(at) for at, _, name in needles if name == "Skin"])
    g = Graph("Hair")
    m["Hair"] = g.finish(g.mix(g.noise(60), (0.012, 0.008, 0.006, 1), (0.045, 0.028, 0.018, 1)), 0.45, g.noise(300, 3, stretch=(1, 1, 0.2)), 0.001)
    for name, x in o.items():
        x.data.materials.append(m[name])
        x["fixed"] = name in ("Mattress", "Pillow")
    for x in strands:
        x.data.materials.append(m["Hair"])
        x["fixed"] = False
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "dress.blend"))
    look(os.path.join(WORK, "dress"), shots=("bed", "face", "window", "top"))


def small_bed(bed):
    """The mattress gets half the texture it asks for: the body is what people look at."""
    uv = np.empty(len(bed.data.loops) * 2, np.float32)
    bed.data.uv_layers[0].data.foreach_get("uv", uv)
    bed.data.uv_layers[0].data.foreach_set("uv", uv * 0.5)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.context.scene.tool_settings.use_uv_select_sync = False
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=0.0015, margin_method="FRACTION")
    bpy.ops.object.mode_set(mode="OBJECT")


LIGHT = {"Skin": 0.30, "Gown": 0.55, "Veil": 0.7, "Mattress": 0.35, "Pillow": 0.6}
SIZE = 2048


if __name__ == "__main__":
    {"drape": drape, "dress": dress_her, "game": game}[STAGE]()
