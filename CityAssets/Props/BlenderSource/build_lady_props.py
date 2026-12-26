"""The Dancing Lady's gramophone and the sledgehammer that breaks it.
Run:  blender -b --python build_lady_props.py -- <Models/BabaRoga/Props folder> <out folder> [GramophoneTable] [Gramophone] [Sledgehammer]
Built with the prop kit of Baba Roga's house, in Godot space (y up, the front faces +z)."""
import math
import os
import sys
import types

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
PROPS, OUT, *WANTED = sys.argv[sys.argv.index("--") + 1:]
PROPS, OUT = os.path.abspath(PROPS), os.path.abspath(OUT)
sys.path.append(os.path.join(PROPS, "BlenderSource", "scripts"))
sys.path.append(HERE)
import glb_plain_jpegs
import propkit
sys.modules["house_art"] = types.ModuleType("house_art")  # draws the pictures of the house, needs PIL, not used here
from house_shapes import TAU, X, Y, Z, Sheet, box, boards, dome, loft, moulding, prism, raised_panel
from propkit import IRON, WOOD, GODOT_TO_BLENDER, Kit, basis

ART = os.path.join(HERE, "textures")
TEX = os.path.join(PROPS, "BlenderSource", "textures")
FONT = os.path.join(PROPS, "BlenderSource", "scripts", "art", "kurale.ttf")
BASE = 0.784  # top of the table, where the gramophone stands
AXLE = Vector((0.0, BASE + 0.186, 0.040))
ELBOW = Vector((0.0, BASE + 0.292, -0.205))
GREEN = (0.040, 0.075, 0.050)  # verdigris


# ---------------------------------------------------------------------- materials
def aged(kit, kind, dark, base, light, metal=(0.0, 0.0), rough=(0.8, 0.4), bump=0.15, green=None, scale=1.0, wear=True):
    """Old surface made of patches: `dark` where it is tarnished or grimy, `base`, and fine scratches in
    `light`. metal and rough go from tarnished to clean. green: colour that sits in the corners."""
    def make():
        mat, nt, bsdf, _uv, tint = kit._base_material(kind.capitalize())
        links, new = nt.links, nt.nodes.new
        at = new("ShaderNodeNewGeometry").outputs["Position"]

        def grain(freq, detail=6.0, stretch=(1, 1, 1), lo=0.35, hi=0.65):
            squeeze = kit._named_math(nt, "MULTIPLY", at, tuple(freq * scale * s for s in stretch), "squeeze", True)
            n = new("ShaderNodeTexNoise")
            n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = 1.0, detail
            links.new(squeeze.outputs[0], n.inputs["Vector"])
            r = new("ShaderNodeMapRange")
            r.inputs["From Min"].default_value, r.inputs["From Max"].default_value = lo, hi
            links.new(n.outputs["Fac"], r.inputs["Value"])
            return r.outputs[0]

        def mix(a, b, fac):
            m = new("ShaderNodeMix")
            m.data_type = "RGBA"
            links.new(fac, m.inputs[0])
            for sock, c in ((m.inputs[6], a), (m.inputs[7], b)):
                if isinstance(c, tuple):
                    sock.default_value = (*c, 1.0)
                else:
                    links.new(c, sock)
            return m.outputs[2]

        clean = kit._named_math(nt, "MULTIPLY", grain(5.0), grain(42.0, 4.0, lo=0.22, hi=0.5), "clean").outputs[0]
        scratch = kit._named_math(nt, "MAXIMUM", grain(6.0, 3.0, (1, 46, 1), 0.66, 0.74), grain(7.0, 3.0, (38, 3, 9), 0.68, 0.76), "scratch").outputs[0]
        scratch = kit._named_math(nt, "MULTIPLY", scratch, 0.45, "scratch").outputs[0]
        colour = mix(mix(dark, base, clean), light, scratch)
        if green:
            ao = new("ShaderNodeAmbientOcclusion")
            ao.samples, ao.inputs["Distance"].default_value = 8, 0.022
            nook = new("ShaderNodeMapRange")
            nook.inputs["From Min"].default_value, nook.inputs["From Max"].default_value = 0.85, 0.45
            links.new(ao.outputs["AO"], nook.inputs["Value"])
            colour = mix(colour, green, kit._named_math(nt, "MULTIPLY", nook.outputs[0], grain(26.0), "nook").outputs[0])
        out = kit._named_math(nt, "MULTIPLY", colour, tint.outputs["Color"], "ALBEDO_SRC", True)
        links.new(out.outputs[0], bsdf.inputs["Base Color"])
        for name, (lo, hi), sock in (("ROUGH_SRC", rough, "Roughness"), ("METAL_SRC", metal, "Metallic")):
            r = new("ShaderNodeMapRange")
            r.name = name
            r.inputs["To Min"].default_value, r.inputs["To Max"].default_value = lo, hi
            links.new(clean, r.inputs["Value"])
            links.new(r.outputs[0], bsdf.inputs[sock])
        b = new("ShaderNodeBump")
        b.inputs["Strength"].default_value, b.inputs["Distance"].default_value = bump, 0.004
        links.new(kit._named_math(nt, "SUBTRACT", clean, scratch, "height").outputs[0], b.inputs["Height"])
        links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
        return mat
    kit.builders[kind] = make
    if wear:
        kit.wear_kinds.add(kind)
    return kind


def shellac(kit):
    """The record: bands of songs, a dull worn track in each and a grey haze of dust. V runs along the radius."""
    def make():
        mat, nt, bsdf, uv, tint = kit._base_material("Shellac")
        links, new = nt.links, nt.nodes.new
        radius = new("ShaderNodeSeparateXYZ")
        links.new(uv.outputs["UV"], radius.inputs[0])

        def rings(freq, lo, hi):
            n = new("ShaderNodeTexNoise")
            n.noise_dimensions = "1D"
            n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = freq, 2.0
            links.new(radius.outputs["Y"], n.inputs["W"])
            r = new("ShaderNodeMapRange")
            r.inputs["From Min"].default_value, r.inputs["From Max"].default_value = lo, hi
            links.new(n.outputs["Fac"], r.inputs["Value"])
            return r
        fine, wide = rings(420.0, 0.3, 0.7), rings(60.0, 0.35, 0.65)
        grime = new("ShaderNodeTexNoise")
        grime.inputs["Scale"].default_value, grime.inputs["Detail"].default_value = 9.0, 9.0
        links.new(new("ShaderNodeNewGeometry").outputs["Position"], grime.inputs["Vector"])
        worn = kit._named_math(nt, "MULTIPLY", wide.outputs[0], grime.outputs["Fac"], "worn").outputs[0]
        ramp = new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (0.009, 0.008, 0.008, 1), (0.052, 0.046, 0.040, 1)
        links.new(worn, ramp.inputs["Fac"])
        links.new(kit._named_math(nt, "MULTIPLY", ramp.outputs["Color"], tint.outputs["Color"], "ALBEDO_SRC", True).outputs[0], bsdf.inputs["Base Color"])
        rough = new("ShaderNodeMapRange")
        rough.name = "ROUGH_SRC"
        rough.inputs["To Min"].default_value, rough.inputs["To Max"].default_value = 0.30, 0.68
        links.new(worn, rough.inputs["Value"])
        links.new(rough.outputs[0], bsdf.inputs["Roughness"])
        metal = new("ShaderNodeValue")
        metal.name, metal.outputs[0].default_value = "METAL_SRC", 0.0
        links.new(metal.outputs[0], bsdf.inputs["Metallic"])
        b = new("ShaderNodeBump")
        b.inputs["Strength"].default_value, b.inputs["Distance"].default_value = 0.35, 0.001
        links.new(fine.outputs[0], b.inputs["Height"])
        links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
        return mat
    kit.builders["shellac"] = make


def label_picture():
    """Paper label of the record. The maker and the song are made up."""
    path = os.path.join(ART, "record_label.png")
    if os.path.exists(path):
        return path
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    font = bpy.data.fonts.load(FONT)

    def flat(colour):
        mat = bpy.data.materials.new("flat")
        mat.use_nodes = True
        nt = mat.node_tree
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (*colour, 1)
        nt.links.new(em.outputs[0], next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
        return mat
    red, gold = flat((0.115, 0.012, 0.012)), flat((0.50, 0.32, 0.11))

    def disc(r0, r1, z, mat):
        mesh = bpy.data.meshes.new("d")
        bm = bmesh.new()
        ring = [[bm.verts.new((r * math.cos(TAU * j / 128), r * math.sin(TAU * j / 128), z)) for j in range(128)] for r in (r0, r1)]
        for j in range(128):
            k = (j + 1) % 128
            bm.faces.new((ring[0][j], ring[1][j], ring[1][k], ring[0][k]))
        bm.to_mesh(mesh)
        mesh.materials.append(mat)
        scene.collection.objects.link(bpy.data.objects.new("d", mesh))

    def text(words, size, y):
        c = bpy.data.curves.new("t", "FONT")
        c.body, c.size, c.font, c.align_x, c.align_y = words, size, font, "CENTER", "CENTER"
        c.materials.append(gold)
        o = bpy.data.objects.new("t", c)
        o.location = (0, y, 0.02)
        scene.collection.objects.link(o)
    disc(0.001, 1.5, 0.0, red)
    for a, b in ((0.90, 0.925), (0.865, 0.873), (0.27, 0.278)):
        disc(a, b, 0.01, gold)
    for words, size, y in (("ЗОРА", 0.44, 0.56), ("БЕОГРАД", 0.13, 0.335), ("78", 0.19, 0.0), ("Свадбено коло", 0.225, -0.42), ("оркестар Н. Илић", 0.125, -0.60), ("1931", 0.11, -0.74)):
        text(words, size, y)
        if words == "78":
            bpy.context.scene.collection.objects[-1].location.x = 0.55
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type, cam.data.ortho_scale, cam.location = "ORTHO", 2.0, (0, 0, 3)
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.device, scene.cycles.samples = "CPU", 16
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = scene.render.resolution_y = 1024
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


# ---------------------------------------------------------------------- helpers
def new_faces(part, add):
    """The faces that add() puts into the part."""
    before = set(part.bm.faces)
    add()
    return [f for f in part.bm.faces if f not in before]


def upright(part, add):
    """Turned or lofted timber: turn the picture so the grain runs along the piece instead of round it."""
    for f in new_faces(part, add):
        for loop in f.loops:
            u, v = loop[part.uv].uv
            loop[part.uv].uv = (v, u)


def shade(part, faces, colour):
    for f in faces:
        for loop in f.loops:
            t = loop[part.tint]
            loop[part.tint] = (t[0] * colour[0], t[1] * colour[1], t[2] * colour[2], 1.0)


def noisy(p, freq, amount, seed=0.0):
    return amount * noise.noise(Vector(p) * freq + Vector((seed, seed * 1.7, seed * 2.3)))


def toward(direction):
    """Turns the kit's upright (+y) shapes to point along `direction`."""
    return Y.rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()


def curve(points, steps=8):
    """Smooth line through the points."""
    pts = [Vector(p) for p in points]
    out = [pts[0]]
    for i in range(len(pts) - 1):
        a, b, c, d = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for s in range(1, steps + 1):
            t = s / steps
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


def lettering(kit, part, words, size, m, kind, depth):
    """Raised letters on a plate: local x along the line, +z out of the plate."""
    c = bpy.data.curves.new("letters", "FONT")
    c.body, c.size, c.align_x, c.align_y, c.extrude, c.resolution_u = words, size, "CENTER", "CENTER", depth, 2
    c.font = bpy.data.fonts.load(FONT, check_existing=True)
    o = bpy.data.objects.new("letters", c)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    tmp = bmesh.new()
    tmp.from_mesh(o.to_mesh())
    bpy.data.objects.remove(o)
    kit._add_faces(part, tmp, m, kind, lambda f: [(l.vert.co.x, l.vert.co.y) for l in f.loops])


def finish(kit, name, size, parts, origins, scale, views, after=None):
    """Bake, export and photograph. The props are built `scale` times too big, so that the kit's worn
    edges and grain come out fine enough for things this small."""
    kit.shrink = 1.0 / scale
    for p in parts:
        p.bm.transform(Matrix.Scale(scale, 4))
    kit.viewers = [Vector(v) * scale for v in kit.viewers]
    objs = [kit.finish_part(p, Vector(origins.get(p.name, (0, 0, 0))) * scale) for p in parts]
    glb = os.path.join(OUT, f"{name}.glb")
    os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
    fast = os.environ.get("PROPKIT_FAST") == "1"
    if not fast:
        propkit.save_blend(os.path.join(OUT, f"{name}.blend"))
    kit.bake_and_export(objs, name, size, glb, os.path.join(OUT, "baked"), ao_samples=64)
    if after:
        objs += after({o.name: o for o in objs})
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                                  export_image_format="JPEG", export_jpeg_quality=92, export_materials="EXPORT")
    glb_plain_jpegs.clean(glb)
    for o in objs:
        print("PART", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles")
        o.hide_render = o.name.startswith(("Broken", "Shard", "Splinter"))
    seen = [o for o in objs if not o.hide_render]
    for suffix, cam, target in views:
        kit.preview(seen, os.path.join(OUT, "renders", f"{name}_{suffix}.png"), cam, target)


# ---------------------------------------------------------------------- gramophone
def table(kit, part):
    """Small parlour table: worn boards on turned legs, with one drawer."""
    top = new_faces(part, lambda: boards(kit, part, (0.90, 0.026, 0.62), (0, BASE - 0.013, 0), 4, 2, gap=0.0012, bevel=0.0045, stagger=0.0004))
    edge = [(0.000, 0.000), (0.006, 0.000), (0.012, 0.003), (0.015, 0.009), (0.013, 0.014), (0.000, 0.015)]
    ring = [(0, -0.283), (-0.423, -0.283), (-0.423, 0.283), (0.423, 0.283), (0.423, -0.283), (0, -0.283)]
    moulding(kit, part, ring, BASE - 0.041, edge)
    for z in (-0.243, 0.243):
        if z < 0:
            box(kit, part, (0.75, 0.105, 0.020), (0, BASE - 0.079, z))
        else:  # the drawer sits in a frame
            for x in (-0.292, 0.292):
                box(kit, part, (0.165, 0.105, 0.020), (x, BASE - 0.079, z), loose=False)
            box(kit, part, (0.420, 0.016, 0.020), (0, BASE - 0.0345, z), loose=False)
            box(kit, part, (0.420, 0.013, 0.020), (0, BASE - 0.125, z), loose=False)
            box(kit, part, (0.414, 0.071, 0.016), (0.0015, BASE - 0.0815, z + 0.0005), loose=True)
            raised_panel(kit, part, 0.350, 0.046, 0.005, 0.010, Matrix.Translation((0.0015, BASE - 0.0815, z + 0.0085)))
            knob = [(0.011, 0.000), (0.011, 0.002), (0.0055, 0.004), (0.005, 0.010), (0.010, 0.014), (0.0125, 0.019), (0.0105, 0.024), (0.0, 0.0255)]
            kit.lathe(part, (0.0015, BASE - 0.0815, z + 0.0125), Kit.smooth_profile(knob, 2), "brass", 20, matrix=toward(Z))
    for x in (-0.385, 0.385):
        box(kit, part, (0.020, 0.105, 0.46), (x, BASE - 0.079, 0), loose=True)
    leg = [(0.0, 0.0), (0.014, 0.0), (0.018, 0.006), (0.020, 0.022), (0.016, 0.040), (0.0125, 0.050), (0.019, 0.060), (0.019, 0.070), (0.0135, 0.082),
           (0.0165, 0.160), (0.0225, 0.300), (0.0265, 0.420), (0.0245, 0.500), (0.0165, 0.548), (0.0155, 0.560), (0.0245, 0.572), (0.0245, 0.582), (0.017, 0.594), (0.0235, 0.612), (0.0235, 0.622)]
    for x in (-0.385, 0.385):
        for z in (-0.243, 0.243):
            upright(part, lambda: kit.lathe(part, (x, 0, z), Kit.smooth_profile(leg, 2), WOOD, 18, uv=kit.wood_tiles))
            box(kit, part, (0.058, 0.128, 0.058), (x, 0.680, z), bevel=0.003, loose=False)
    for z in (-0.243, 0.243):  # rail low down between the legs
        kit.lathe(part, (-0.372, 0.105, z), [(0.008, 0.0), (0.011, 0.15), (0.0125, 0.372), (0.011, 0.594), (0.008, 0.744)], WOOD, 10, matrix=toward(X), uv=kit.wood_tiles)
    shade(part, part.bm.faces, (0.80, 0.90, 0.96))
    shade(part, top, (1.05, 1.04, 1.02))


def cabinet(kit, part, front):
    """Mahogany box with the spring motor inside, the crank and the arm that carries the horn."""
    at = lambda x, y, z: Vector((x, BASE + y, z))
    w, d = 0.205, 0.195
    ring = lambda g: [(0, -d - g), (-w - g, -d - g), (-w - g, d + g), (w + g, d + g), (w + g, -d - g), (0, -d - g)]
    foot = [(0.000, 0.000), (0.024, 0.000), (0.025, 0.004), (0.025, 0.018), (0.022, 0.022), (0.016, 0.024), (0.011, 0.029), (0.007, 0.036), (0.005, 0.040), (0.000, 0.040)]
    crown = [(0.000, 0.000), (0.003, 0.000), (0.005, 0.004), (0.010, 0.008), (0.016, 0.011), (0.017, 0.016), (0.012, 0.0195), (0.000, 0.020)]
    moulding(kit, part, ring(0), BASE, foot)
    moulding(kit, part, ring(0), BASE + 0.152, crown)
    box(kit, part, (0.405, 0.010, 0.385), at(0, 0.008, 0), loose=False)
    box(kit, part, (2 * w, 0.150, 0.014), at(0, 0.093, -d + 0.007), loose=False)
    for s in (-1, 1):
        box(kit, part, (0.014, 0.150, 2 * d - 0.028), at(s * (w - 0.007), 0.093, 0), loose=False)
        for z in (-1, 1):  # turned half columns on the corners
            post = [(0.012, 0.040), (0.012, 0.046), (0.0085, 0.050), (0.0105, 0.056), (0.0105, 0.092), (0.0075, 0.096), (0.0105, 0.100), (0.0105, 0.138), (0.0085, 0.143), (0.012, 0.147), (0.012, 0.153)]
            upright(part, lambda: kit.lathe(part, (s * (w - 0.001), BASE, z * (d - 0.001)), post, WOOD, 14, uv=kit.wood_tiles))
    # front board with a raised field and the maker's plate; comes off when the box breaks
    box(kit, front, (2 * w - 0.030, 0.112, 0.012), at(0, 0.096, d - 0.007), loose=False)
    raised_panel(kit, front, 0.340, 0.088, 0.005, 0.014, Matrix.Translation(at(0, 0.096, d - 0.001)))
    plate = [(0.047 * math.cos(TAU * j / 40), 0.021 * math.sin(TAU * j / 40)) for j in range(40)]
    prism(kit, front, plate, 0.0022, Matrix.Translation(at(0, 0.096, d + 0.0052)), "brass", 0.0007, 1)
    rim = [at(0.0435 * math.cos(TAU * j / 40), 0.096 + 0.0175 * math.sin(TAU * j / 40), d + 0.0065) for j in range(41)]
    kit.tube(front, rim, 0.0007, "brass", segments=5, close_ends=False)
    lettering(kit, front, "ЗОРА", 0.021, Matrix.Translation(at(0, 0.0955, d + 0.0066)), "brass", 0.0006)
    for x in (-0.0425, 0.0425):
        dome(kit, front, at(x, 0.096, d + 0.0063), Z, 0.0021, 0.001, "steel", 8)
    # clockwork, seen only after the hammer
    for x in (-0.085, 0.075):
        prism(kit, part, [(-0.060, -0.045), (0.060, -0.045), (0.060, 0.035), (0.035, 0.050), (-0.060, 0.050)], 0.004, basis(Z, Y, at(x, 0.082, 0.0)), IRON, 0.001, 1)
    kit.lathe(part, at(-0.075, 0.080, -0.020), [(0.0, 0.0), (0.034, 0.0), (0.036, 0.002), (0.036, 0.066), (0.034, 0.068), (0.0, 0.068)], "brass", 26, matrix=toward(X))
    teeth = [((0.030 + 0.003 * (j % 4 in (1, 2))) * math.cos(TAU * j / 96), (0.030 + 0.003 * (j % 4 in (1, 2))) * math.sin(TAU * j / 96)) for j in range(96)]
    prism(kit, part, teeth, 0.005, basis(Z, Y, at(0.020, 0.080, 0.022)), "brass", 0.0004, 1)
    for y, z in ((0.082, 0.022), (0.115, -0.035), (0.050, 0.045)):
        kit.lathe(part, at(-0.085, y, z), [(0.0035, 0.0), (0.0035, 0.16)], "steel", 8, matrix=toward(X))
    # crank on the right-hand side
    kit.lathe(part, at(w - 0.001, 0.100, 0.0), [(0.017, 0.0), (0.017, 0.002), (0.012, 0.004), (0.010, 0.006), (0.0, 0.006)], "steel", 20, matrix=toward(X))
    crank = curve([at(w, 0.100, 0), at(w + 0.030, 0.100, 0), at(w + 0.046, 0.097, 0.006), at(w + 0.050, 0.075, 0.034), at(w + 0.051, 0.052, 0.063)], 4)
    kit.tube(part, crank, 0.0045, "steel", segments=10)
    grip = [(0.0, 0.0), (0.007, 0.0), (0.0085, 0.003), (0.0075, 0.007), (0.0115, 0.020), (0.0125, 0.032), (0.0095, 0.044), (0.005, 0.048), (0.0, 0.0485)]
    kit.lathe(part, at(w + 0.047, 0.050, 0.065), Kit.smooth_profile(grip, 2), WOOD, 16, matrix=toward(X), turned=True)
    # cast arm on the back that holds the horn
    spine = curve([at(0, 0.052, -d - 0.004), at(0, 0.150, -d - 0.024), at(0, 0.215, -d - 0.030), at(0, 0.262, -d - 0.022), at(0, 0.284, -d - 0.010)], 5)
    kit.tube(part, spine, 0.010, IRON, segments=12, radii=[0.0125 - 0.0045 * i / (len(spine) - 1) for i in range(len(spine))])
    prism(kit, part, [(-0.026, -0.036), (0.026, -0.036), (0.030, -0.028), (0.018, 0.036), (-0.018, 0.036), (-0.030, -0.028)], 0.007, Matrix.Translation(at(0, 0.080, -d - 0.0035)), IRON, 0.002, 2)
    for x, y in ((-0.019, 0.053), (0.019, 0.053), (-0.011, 0.109), (0.011, 0.109)):
        dome(kit, part, at(x, y, -d - 0.007), -Z, 0.0045, 0.0022, "steel", 10)
    kit.lathe(part, ELBOW - Y * 0.016, [(0.0205, 0.0), (0.0235, 0.002), (0.0235, 0.012), (0.0205, 0.014)], IRON, 24)


def lid(kit, part):
    """Motor board with the brake, the speed dial and the cup of needles."""
    at = lambda x, y, z: Vector((x, BASE + y, z))
    half = lambda g: [Vector((sx * (0.196 - g), 0.0, sz * (0.186 - g))) for sx, sz in ((1, 1), (-1, 1), (-1, -1), (1, -1))]

    def rounded(g, y, r=0.012):
        out = []
        for i, c in enumerate(half(g)):
            mid = Vector((c.x - math.copysign(r, c.x), 0, c.z - math.copysign(r, c.z)))
            for k in range(7):
                a = TAU * (0.25 * i + 0.25 * k / 6)
                out.append(at(mid.x + r * math.cos(a), y, mid.z + r * math.sin(a)))
        return out
    loft(kit, part, [rounded(0.004, 0.164), rounded(0.0, 0.166), rounded(-0.002, 0.171), rounded(0.0, 0.176), rounded(0.005, 0.1785)], WOOD, caps=(WOOD, WOOD), uv=kit.wood_tiles)
    y = 0.1785
    kit.lathe(part, at(-0.150, y, 0.145), Kit.smooth_profile([(0.023, 0.0), (0.024, 0.0025), (0.0195, 0.004), (0.0185, 0.006), (0.015, 0.002), (0.0, 0.0012)], 2), "nickel", 24)
    rng = kit.rng
    for k in range(9):
        a, r = rng.uniform(0, TAU), rng.uniform(0.0, 0.009)
        p = at(-0.150 + r * math.cos(a), y + 0.003 + 0.0006 * k, 0.145 + r * math.sin(a))
        q = Vector((math.cos(a * 3.1), rng.uniform(-0.1, 0.1), math.sin(a * 3.1))) * 0.0075
        kit.tube(part, [p - q, p + q * 0.6, p + q], 0.0007, "steel", segments=5, radii=[0.0007, 0.0007, 0.0001])
    kit.lathe(part, at(0.150, y, 0.145), [(0.020, 0.0), (0.020, 0.002), (0.018, 0.003), (0.0, 0.003)], "nickel", 24)
    kit.tube(part, [at(0.150, y + 0.0042, 0.145), at(0.142, y + 0.0045, 0.133)], 0.0011, "steel", segments=6)
    kit.lathe(part, at(0.150, y + 0.003, 0.145), [(0.005, 0.0), (0.0055, 0.006), (0.0045, 0.008), (0.0, 0.0082)], "nickel", 12)
    kit.lathe(part, at(0.158, y, -0.02), [(0.010, 0.0), (0.010, 0.003), (0.006, 0.005), (0.005, 0.009), (0.0, 0.0095)], "nickel", 14)
    kit.tube(part, curve([at(0.158, y + 0.006, -0.02), at(0.148, y + 0.007, 0.002), at(0.134, y + 0.008, 0.012)], 3), 0.0025, "nickel", segments=8)
    for x, z in ((-0.178, -0.168), (0.178, -0.168), (-0.178, 0.168), (0.178, 0.168)):
        dome(kit, part, at(x, y - 0.0003, z), Y, 0.0048, 0.0017, "brass", 10)


def record(kit, disc, vinyl, shards):
    plate = [(0.0, -0.0065), (0.118, -0.0065), (0.127, -0.004), (0.1285, 0.0), (0.1285, 0.0045), (0.127, 0.006), (0.1245, 0.0065), (0.122, 0.0085), (0.0, 0.0085)]
    kit.lathe(disc, AXLE, plate, ["nickel"] * 6 + ["felt"] * 2, 56)
    kit.lathe(disc, AXLE + Y * 0.008, [(0.0036, 0.0), (0.0036, 0.007), (0.0025, 0.0095), (0.0, 0.0100)], "nickel", 12)
    # worn shellac, slightly warped
    warp = lambda a, i, r, h: (r, h + 0.0013 * (r / 0.125) ** 2 * math.sin(2 * a + 0.6))
    under, over = 0.0087, 0.0110
    kit.texel = 1.7
    kit.lathe(vinyl, AXLE, [(0.0, under), (0.1235, under), (0.125, under + 0.0008), (0.125, over - 0.0008), (0.1235, over), (0.119, over - 0.0002), (0.052, over - 0.0002), (0.047, over)],
              "shellac", 64, warp=warp)
    r = 0.047
    sheet = Sheet()
    mid = sheet.v(AXLE + Y * (over + 0.0001))
    ring = [sheet.v(AXLE + Vector((r * math.cos(TAU * j / 64), warp(TAU * j / 64, 0, r, over)[1], r * math.sin(TAU * j / 64)))) for j in range(64)]
    uv = lambda v: (0.5 + (v.co.x - AXLE.x) / r * 0.47, 0.5 - (v.co.z - AXLE.z) / r * 0.47)
    for j in range(64):
        q = (mid, ring[(j + 1) % 64], ring[j])
        sheet.f(q, [uv(v) for v in q], "label")
    kit.texel = 2.6
    sheet.commit(kit, vinyl, tint=(1, 1, 1, 1))
    kit.texel = 1.0
    # the same record in pieces, with jagged edges
    kit.texel = 0.8
    cuts = [0.0, 0.17, 0.36, 0.52, 0.71, 0.86, 1.0]
    rng = kit.rng
    jag = [[TAU * c + rng.uniform(-0.16, 0.16) * (1 - k / 7) for k in range(7)] for c in cuts[:-1]]
    jag.append([a + TAU for a in jag[0]])
    for n, part in enumerate(shards):
        radii = [0.006, 0.026, 0.047, 0.066, 0.085, 0.105, 0.125]
        sheet = Sheet()
        for side, h, flip in (("top", over, True), ("low", under, False)):
            rows, uvs = [], []
            for k, rr in enumerate(radii):
                a0, a1 = jag[n][k], jag[n + 1][k]
                angles = [a0 + (a1 - a0) * j / 8 for j in range(9)]
                rows.append([sheet.v(AXLE + Vector((rr * math.cos(a), h, rr * math.sin(a)))) for a in angles])
                uvs.append([(uv(v) if side == "top" and k < 3 else (a * 0.05, rr)) for v, a in zip(rows[-1], angles)])
            kind = (lambda i, j: "label" if i < 2 else "shellac") if side == "top" else "shellac"
            for i in range(6):
                u = [uvs[i], uvs[i + 1]] if not (side == "top" and i == 2) else [[(j * 0.02, radii[2]) for j in range(9)], uvs[3]]
                sheet.grid(rows[i:i + 2], u, (lambda _i, _j, i=i: kind(i, 0)) if callable(kind) else kind, flip=flip)
            if side == "top":
                top = rows
        rim = lambda rows: [r[0] for r in rows] + rows[-1][1:] + [r[-1] for r in reversed(rows[:-1])] + rows[0][-2:0:-1]
        a, b = rim(top), rim(rows)
        for i in range(len(a)):
            k = (i + 1) % len(a)
            sheet.f((a[i], a[k], b[k], b[i]), [(0.01 * i, 0.0), (0.01 * i + 0.01, 0.0), (0.01 * i + 0.01, 0.003), (0.01 * i, 0.003)], "shellac")
        bmesh.ops.recalc_face_normals(sheet.bm, faces=list(sheet.bm.faces))
        sheet.commit(kit, part, tint=(1, 1, 1, 1))
    kit.texel = 1.0


def horn(kit, part):
    """Ten sheets of brass soldered into a flower, enamelled outside, with the tone arm and sound box."""
    line = curve([ELBOW, ELBOW + Vector((0.0, 0.045, 0.004)), ELBOW + Vector((-0.012, 0.115, 0.045)), ELBOW + Vector((-0.035, 0.190, 0.130)), ELBOW + Vector((-0.064, 0.250, 0.235))], 8)
    rows, cols, petals = len(line), 90, 10
    outside, inside = Sheet(), Sheet()
    k = 3.7
    side = None
    skin = []
    for i, p in enumerate(line):
        t = i / (rows - 1)
        way = (line[min(i + 1, rows - 1)] - line[max(i - 1, 0)]).normalized()
        side = (side - way * side.dot(way)).normalized() if side else X.copy()
        up = way.cross(side)
        r = 0.0165 + 0.205 * (0.25 * t + 0.75 * (math.exp(k * t) - 1) / (math.exp(k) - 1))
        ring = []
        for j in range(cols):
            a = TAU * j / cols
            s = abs(math.sin(petals / 2 * a))
            rr = r * (1 + 0.075 * t ** 1.3 * (s ** 0.6 - 0.6))
            out = side * math.cos(a) + up * math.sin(a)
            rr *= 1 + 0.014 * t * noise.noise(Vector((out.x * 2.1, out.y * 2.1, out.z * 2.1 + t * 5)))
            seam = 0.0011 if s < 0.05 and i > 5 else 0.0
            curl = 0.020 * t ** 9 * (s - 0.35)  # the petals lean out at the rim
            ring.append((p + out * rr + way * curl, out, seam))
        skin.append(ring)
    kinds = ["enamel", "bell"]
    for sheet, kind, lift, flip in ((outside, kinds[0], 0.0008, False), (inside, kinds[1], -0.0006, True)):
        verts = [[sheet.v(p + out * (lift + (seam if lift > 0 else -seam * 0.4))) for p, out, seam in ring] for ring in skin]
        for v in verts:
            v.append(v[0])
        uvs = [[(j / cols, i / rows) for j in range(cols + 1)] for i in range(rows)]
        sheet.grid(verts, uvs, kind, flip=flip)
        # the grid must face away from the metal on both sides
        sheet.bm.normal_update()
        f = next(f for f in sheet.bm.faces if verts[8][0] in f.verts)
        if (f.normal.dot(skin[8][0][1]) > 0) != (lift > 0):
            for g in sheet.bm.faces:
                g.normal_flip()
        sheet.commit(kit, part, tint=(1, 1, 1, 1))
    rim = [p for p, _out, _seam in skin[-1]]
    kit.tube(part, rim + rim[:1], 0.0027, "brass", segments=8, close_ends=False)
    for i, r in ((1, 0.0195), (7, 0.0225)):  # collars
        kit.lathe(part, line[i], [(r - 0.003, -0.006), (r, -0.005), (r + 0.001, 0.0), (r, 0.005), (r - 0.003, 0.006)], "brass", 24, matrix=toward(line[i + 1] - line[i]))
    # tone arm: from the elbow over the record, thinner towards the sound box
    needle = AXLE + Vector((0.052, 0.0112, 0.062))
    box_at = needle + Vector((0.0, 0.034, -0.012))
    arm = curve([ELBOW + Vector((0, 0.006, 0)), ELBOW + Vector((0.0, -0.030, 0.006)), ELBOW + Vector((0.004, -0.046, 0.040)), ELBOW + Vector((0.030, -0.050, 0.130)),
                 box_at + Vector((-0.006, 0.014, -0.085)), box_at + Vector((-0.002, 0.012, -0.030)), box_at + Vector((0.0, 0.001, -0.004))], 6)
    kit.tube(part, arm, 0.012, "nickel", segments=16, radii=[0.0145 - 0.0065 * i / (len(arm) - 1) for i in range(len(arm))])
    kit.lathe(part, arm[8], [(0.0125, -0.005), (0.0165, -0.004), (0.0165, 0.004), (0.0125, 0.005)], "nickel", 20, matrix=toward(arm[9] - arm[8]))
    face = Vector((0.90, 0.10, 0.42)).normalized()  # the sound box stands across the groove
    turn = toward(face)
    shell = [(0.0, -0.008), (0.020, -0.008), (0.0255, -0.006), (0.0265, 0.0), (0.0265, 0.005), (0.0245, 0.007), (0.0225, 0.007), (0.0215, 0.004)]
    kit.lathe(part, box_at, shell, "nickel", 32, matrix=turn)
    kit.lathe(part, box_at, [(0.0215, 0.004), (0.004, 0.0042), (0.003, 0.0055), (0.0, 0.006)], ["mica", "nickel", "nickel"], 32, matrix=turn)
    kit.tube(part, [box_at + face * 0.006, box_at + face * 0.0085 + (needle - box_at) * 0.40, box_at + face * 0.0065 + (needle - box_at) * 0.78], 0.0016, "steel", segments=6)
    foot = box_at + face * 0.002 + (needle - box_at) * 0.70
    kit.tube(part, [foot, foot.lerp(needle, 0.45)], 0.0032, "nickel", segments=8)
    kit.tube(part, [foot.lerp(needle, 0.4), foot.lerp(needle, 0.85), needle], 0.0009, "steel", segments=6, radii=[0.0009, 0.0009, 0.0002])


def splinter(kit, part, at, length, width, thick):
    """A torn piece of board: clean along the grain, ragged at both ends."""
    rng = kit.rng
    n = 9
    right = [(length / 2 * rng.uniform(0.45, 1.0), -width / 2 + width * j / (n - 1)) for j in range(n)]
    left = [(-length / 2 * rng.uniform(0.45, 1.0), width / 2 - width * j / (n - 1)) for j in range(n)]
    bits = new_faces(part, lambda: prism(kit, part, right + left, thick, Matrix.Translation(at) @ Matrix.Rotation(-math.pi / 2, 4, "X"), WOOD, 0.0006, 1))
    for f in bits:
        for loop in f.loops:
            loop[part.uv].uv *= kit.wood_tiles
    return bits


def crumple(objs):
    """The horn after the blow: one side beaten in and the rim folded. Same skin, so it needs no picture of its own."""
    whole = objs["Horn"]
    broken = whole.copy()
    broken.data = whole.data.copy()
    broken.name = "BrokenHorn"
    bpy.context.scene.collection.objects.link(broken)
    into = GODOT_TO_BLENDER.to_3x3()
    axis = into @ Vector((-0.064, 0.250, 0.235)).normalized()
    hits = [(into @ Vector((0.075, 0.330, 0.105)), 0.125, 0.115), (into @ Vector((-0.190, 0.165, 0.250)), 0.105, 0.070), (into @ Vector((0.030, 0.120, 0.060)), 0.050, 0.016)]
    for v in broken.data.vertices:
        p = v.co.copy()
        along = max(0.0, p.dot(axis))
        if along < 0.075:
            continue
        inward = -(p - axis * along).normalized()
        push = Vector((0, 0, 0))
        for at, reach, depth in hits:
            d = (p - at).length / reach
            if d < 1.6:
                # sheet metal folds along creases, so the edge of a dent is sharp
                push += inward * depth * max(0.0, 1 - d / 1.6) ** 1.3
        crease = abs(noise.noise(p * 14.0)) - 0.2
        push += (inward * 0.55 + axis * 0.45) * crease * 0.060 * min(1.0, max(0.0, along - 0.13) / 0.16)
        v.co = p + push
    broken.data.update()
    for v in broken.data.vertices:  # the two skins lie so close that the folds push one through the other
        v.co += v.normal * 0.0018
    broken.data.update()
    return [broken]


def walnut(seed, dust):
    """The kit both the table and the gramophone are made with."""
    kit = Kit(TEX, seed=seed, wood_tint=(0.66, 0.50, 0.47), wood_dark=1.0, dust=dust, wear=0.75, weighted=True)
    kit.wood_set, kit.wood_tiles = "wood_table_worn", 1.5
    kit.ao_distance, kit.shrink_hidden, kit.floor = 0.12, True, (0.05, 0.045, 0.04)
    kit.viewers = [(x, y, z) for x in (-1.3, 0, 1.3) for y in (0.9, 1.7) for z in (-0.9, 0.6, 1.5)] + [(-0.1, 1.62, 0.5)]
    aged(kit, "brass", (0.075, 0.040, 0.016), (0.33, 0.195, 0.062), (0.56, 0.40, 0.17), (0.45, 0.85), (0.72, 0.34), 0.12, GREEN)
    return kit


def build_table():
    kit = walnut(1930, 0.05)
    part = kit.new_part("Table")
    table(kit, part)
    finish(kit, "GramophoneTable", 2048, [part], {}, 1.6, [("front", (0.95, 1.45, 1.25), (0, 0.45, 0)), ("top", (0.45, 1.25, 0.65), (0.05, 0.75, 0.1))])


def build_gramophone():
    label = label_picture()
    kit = walnut(1931, 0.06)
    aged(kit, "bell", (0.085, 0.043, 0.016), (0.36, 0.205, 0.060), (0.56, 0.39, 0.16), (0.40, 0.82), (0.74, 0.36), 0.22, GREEN)
    aged(kit, "nickel", (0.055, 0.040, 0.027), (0.27, 0.24, 0.195), (0.50, 0.47, 0.41), (0.45, 0.88), (0.70, 0.30), 0.10)
    aged(kit, "steel", (0.050, 0.030, 0.020), (0.17, 0.155, 0.14), (0.40, 0.38, 0.35), (0.35, 0.85), (0.80, 0.42), 0.15)
    aged(kit, "enamel", (0.010, 0.007, 0.006), (0.034, 0.011, 0.010), (0.075, 0.040, 0.032), (0.0, 0.0), (0.62, 0.30), 0.10)
    kit.chips = (2.3, 2.3, 2.3)
    kit.under["enamel"] = ((0.120, 0.070, 0.028), 0.50, 0.65)
    aged(kit, "mica", (0.10, 0.075, 0.045), (0.22, 0.19, 0.14), (0.40, 0.36, 0.28), (0.0, 0.0), (0.55, 0.18), 0.05)
    kit.register("felt", (0.012, 0.018, 0.012), (0.040, 0.052, 0.034), scale=220.0, rough=0.97, bump=0.6)
    shellac(kit)
    kit.register_image("label", label, rough=0.82, bump=0.04)
    P = {n: kit.new_part(n) for n in ("Cabinet", "Front", "Lid", "Disc", "Record", "Horn", "Splinter1", "Splinter2", "Splinter3", *(f"Shard{i}" for i in range(1, 7)))}
    cabinet(kit, P["Cabinet"], P["Front"])
    lid(kit, P["Lid"])
    record(kit, P["Disc"], P["Record"], [P[f"Shard{i}"] for i in range(1, 7)])
    horn(kit, P["Horn"])
    origins = {"Cabinet": (0, BASE, 0), "Front": (0, BASE + 0.096, 0.188), "Lid": (0, BASE + 0.171, 0), "Disc": AXLE, "Record": AXLE, "Horn": ELBOW}
    for i, (at, size) in enumerate((((-0.12, 1.0, 0.12), (0.17, 0.034, 0.012)), ((0.13, 1.0, 0.10), (0.12, 0.046, 0.012)), ((0.02, 1.0, 0.16), (0.21, 0.022, 0.010))), 1):
        splinter(kit, P[f"Splinter{i}"], Vector(at), *size)
        origins[f"Splinter{i}"] = at
    for i in range(6):
        a = TAU * ((0.0, 0.17, 0.36, 0.52, 0.71, 0.86, 1.0)[i] + (0.17, 0.36, 0.52, 0.71, 0.86, 1.0)[i]) / 2
        origins[f"Shard{i + 1}"] = AXLE + Vector((0.075 * math.cos(a), 0.0098, 0.075 * math.sin(a)))
    finish(kit, "Gramophone", 2048, list(P.values()), origins, 1.6, [
        ("front", (0.95, 1.62, 1.35), (0, 0.86, 0)), ("close", (0.52, 1.42, 0.62), (0.0, 1.06, 0.0)), ("left", (-1.0, 1.45, 0.75), (0, 0.98, 0)), ("back", (0.7, 1.4, -1.0), (0, 1.0, 0)),
        ("disc", (0.22, 1.32, 0.42), (0.01, 0.98, 0.03))], crumple)


# ---------------------------------------------------------------------- sledgehammer
def shaft(y):
    """Half width of the handle along the head and across it: an oval, swollen at the end and under the head."""
    keys = [(0.000, 0.0275, 0.0225), (0.030, 0.0285, 0.0235), (0.085, 0.0255, 0.0210), (0.180, 0.0245, 0.0200), (0.400, 0.0235, 0.0190), (0.600, 0.0265, 0.0200), (0.740, 0.0285, 0.0205), (0.910, 0.0270, 0.0195)]
    for (y0, a0, b0), (y1, a1, b1) in zip(keys, keys[1:]):
        if y <= y1:
            t = max(0.0, (y - y0) / (y1 - y0))
            t = t * t * (3 - 2 * t)
            return a0 + (a1 - a0) * t, b0 + (b1 - b0) * t
    return keys[-1][1:]


def around(y, lift=0.0, count=28):
    a, b = shaft(y)
    out = []
    for j in range(count):
        c, s = math.cos(TAU * j / count), math.sin(TAU * j / count)
        k = 1 + noisy((c, y * 5, s), 1.4, 0.035)
        out.append(Vector(((a * k + lift) * c, y, (b * k + lift) * s)))
    return out


def handle(kit, part):
    rings = [[Vector((p.x * k, y, p.z * k)) for p in around(0.0)] for y, k in ((0.000, 0.72), (0.0015, 0.88), (0.006, 0.985))]
    rings += [around(0.012 + (0.903 - 0.012) * i / 34) for i in range(35)]
    top = [Vector((p.x * 0.93, 0.9055, p.z * 0.93)) for p in around(0.903)]

    def grime(co):
        """Black from hands where it is held, paler and rubbed in between."""
        held = math.exp(-((co.y - 0.10) / 0.13) ** 2)
        k = 1.0 - 0.60 * held + noisy(co, 9.0, 0.20) + noisy((co.x * 60, co.y * 5, co.z * 60), 1.0, 0.22)
        k *= 1.0 - 0.45 * math.exp(-((co.y - 0.795) / 0.035) ** 2)
        return (k, k * (1 - 0.06 * held), k * (1 - 0.12 * held))
    upright(part, lambda: loft(kit, part, rings + [top], WOOD, caps=("end", "end"), tint_fn=grime, uv=kit.wood_tiles, tint=(1, 1, 1, 1)))
    # friction tape under the head, where a missed blow would hit the wood
    strip = Sheet()
    turns, per, wide = 6, 28, 0.0215
    rows, uvs = [], []
    for i in range(turns * per + 1):
        y = 0.688 + 0.0165 * i / per
        j = i % per
        edge = noisy((i * 0.35, 0, 0), 1.0, 0.0012, 3.0)
        row = []
        for t, lift in ((0.0, 0.0010), (0.12, 0.0024), (0.88, 0.0022), (1.0, 0.0006)):
            row.append(strip.v(around(y + wide * t + edge, lift + noisy((i * 0.5, t * 3, 1.0), 1.0, 0.0005), per)[j]))
        rows.append(row)
        uvs.append([(i * 0.006 * 1.6, t * wide * 1.6) for t in (0, 0.12, 0.88, 1)])
    strip.grid(rows, uvs, "tape")
    strip.bm.normal_update()
    f = next(iter(strip.bm.faces))
    c = f.calc_center_median()
    if f.normal.dot(Vector((c.x, 0, c.z))) < 0:
        for g in strip.bm.faces:
            g.normal_flip()
    strip.commit(kit, part, tint=(1, 1, 1, 1))
    # iron wedge hammered into the top
    prism(kit, part, [(-0.0021, -0.014), (0.0021, -0.014), (0.0024, 0.013), (-0.0018, 0.014)], 0.012, basis(X, Z, (0.002, 0.9015, 0.0005)), "forged", 0.0006, 1)


def head(kit, part):
    """Forged block with the corners knocked off, rusted, bright only where it strikes."""
    rng = kit.rng
    count, mid = 56, 0.85

    def section(x, flat, corner):
        ring = []
        for j in range(count):
            a = TAU * (j + 0.5) / count
            c, s = abs(math.cos(a)), abs(math.sin(a))
            p = 26.0
            r = ((c / flat) ** p + (s / flat) ** p + ((c + s) * math.sqrt(0.5) / corner) ** p) ** (-1 / p)
            ring.append((x, r, a))
        return ring
    half = 0.137
    stations = []
    for i in range(37):
        x = -0.118 + 0.236 * i / 36
        t = abs(x) / 0.118
        flat = 0.0485 + 0.0015 * math.exp(-(x / 0.030) ** 2) - 0.0022 * math.sin(math.pi * t) ** 2
        corner = 0.0605 - 0.0085 * min(1.0, max(0.0, t - 0.35) / 0.4) ** 1.5
        stations.append(section(x, flat, corner))
    ends = [(0.123, 0.0490, 0.0520), (0.129, 0.0488, 0.0515), (0.1322, 0.0470, 0.0492), (0.1345, 0.0435, 0.0452)]
    face = [(0.1356, 0.0385, 0.0398), (0.1364, 0.0290, 0.0300), (0.1370, 0.0165, 0.0168), (0.1372, 0.0060, 0.0060)]
    left = [section(-x, f, c) for x, f, c in reversed(ends + face)]
    right = [section(x, f, c) for x, f, c in ends + face]
    rings = left + stations + right
    dents = [(Vector((s * half, rng.uniform(-0.045, 0.045), rng.uniform(-0.045, 0.045))), rng.uniform(0.006, 0.016), rng.uniform(0.0008, 0.0018)) for s in (-1, 1) for _ in range(7)]
    dents += [(Vector((rng.uniform(-0.10, 0.10), math.cos(a) * 0.052, math.sin(a) * 0.052)), rng.uniform(0.005, 0.009), rng.uniform(0.0006, 0.0013)) for a in [rng.uniform(0, TAU) for _ in range(12)]]

    def place(x, r, a):
        p = Vector((x, r * math.cos(a), r * math.sin(a)))
        out = Vector((0, math.cos(a), math.sin(a)))
        edge = math.exp(-((abs(x) - 0.128) / 0.006) ** 2)  # the rim of each face has spread under the blows
        p += out * (noisy(p, 24.0, 0.0004) + noisy(p, 90.0, 0.0003) + edge * (0.0010 + noisy(p, 55.0, 0.0012, 7.0)))
        for at, reach, deep in dents:
            d = (p - at).length / reach
            if d < 1.0:
                p -= (out if abs(x) < 0.12 else (out * 0.5 + X * math.copysign(0.8, x))) * deep * (1 - d * d) ** 2
        return p
    # loft() counts its rings from +x to +z going up, so lay the head on its side
    lay = basis(-Y, X, (0, mid, 0))
    back = lay.to_3x3().inverted()
    points = [[back @ place(*q) for q in ring] for ring in rings]
    if (points[0][0].cross(points[0][1])).y > 0:
        points = [list(reversed(ring)) for ring in points]
    n = len(rings) - 1
    kinds = ["struck" if i < 6 or i >= n - 6 else "forged" for i in range(n)]
    loft(kit, part, points, kinds, caps=("struck", "struck"), matrix=lay, tint=(1, 1, 1, 1), uv=5.0)


def build_sledgehammer():
    kit = Kit(TEX, seed=808, wood_tint=(1.15, 1.42, 1.62), wood_dark=1.0, dust=0.0, wear=0.8, weighted=True)
    kit.wood_set, kit.wood_tiles = "wood_table_worn", 1.7
    kit.ao_distance, kit.floor = 0.06, (0.05, 0.045, 0.04)
    kit.register_textured("tape", "rough_linen", (0.030, 0.023, 0.017), 1.3)
    kit.register("end", (0.075, 0.042, 0.022), (0.24, 0.155, 0.085), scale=120.0, rough=0.88, bump=0.5)
    aged(kit, "forged", (0.036, 0.021, 0.014), (0.026, 0.025, 0.025), (0.17, 0.155, 0.14), (0.15, 0.70), (0.90, 0.50), 0.40, scale=1.3)
    kit.under["forged"] = ((0.115, 0.108, 0.10), 0.45, 0.85)
    kit.chips = (4.0, 4.0, 4.0)
    aged(kit, "struck", (0.070, 0.048, 0.036), (0.34, 0.36, 0.38), (0.75, 0.85, 0.92), (0.45, 0.90), (0.72, 0.33), 0.30, scale=1.4)
    part = kit.new_part("Sledgehammer")
    handle(kit, part)
    head(kit, part)
    finish(kit, "Sledgehammer", 2048, [part], {}, 2.0, [
        ("whole", (0.75, 0.75, 1.15), (0, 0.45, 0)), ("head", (0.30, 1.02, 0.42), (0, 0.83, 0)), ("grip", (0.16, 0.24, 0.36), (0, 0.12, 0)), ("face", (0.42, 0.93, 0.12), (0.05, 0.84, 0))])


for name, fn in (("GramophoneTable", build_table), ("Gramophone", build_gramophone), ("Sledgehammer", build_sledgehammer)):
    if not WANTED or name in WANTED:
        fn()
print("BUILD_DONE")
