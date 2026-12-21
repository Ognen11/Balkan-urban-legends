"""Builds the game's flip phone from scratch: model, worn materials, baked textures, hinge clips.

    blender -b --factory-startup --python build_flip_phone.py -- [bake] [export] [render=<dir>]

Original design (fictional brand "Zvono"). Units are metres. The base lies in the XY plane with its
keys facing +Z; the lid turns about the X axis at the origin. Lid angle 180 is closed, 0 is flat.
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
MM = 0.001
OPEN_ANGLE = 24.0
FPS = 30

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = FPS
scene.unit_settings.system = 'METRIC'


def collection(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


PHONE = collection("FlipPhone")


# ---------------------------------------------------------------- materials
def material(name, color, rough=0.5, metal=0.0, wear=None, emission=None, coat=0.0):
    """Principled material. wear = (edge colour, edge amount, grime amount) adds scuffs for the bake."""
    m = bpy.data.materials.new(name)
    if not m.node_tree:
        m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    p = next(x for x in n if x.type == 'BSDF_PRINCIPLED')
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat
    if emission:
        p.inputs["Emission Color"].default_value = (*emission[0], 1)
        p.inputs["Emission Strength"].default_value = emission[1]
    if not wear:
        return m
    edge_color, edge_amount, grime = wear

    def node(kind, **values):
        x = n.new(kind)
        for key, value in values.items():
            setattr(x, key, value)
        return x

    def maths(op, a, b=None, clamp=False):
        x = node('ShaderNodeMath', operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                x.inputs[i].default_value = v
            else:
                l.new(v, x.inputs[i])
        return x.outputs[0]

    def noise(scale, detail=6.0, stretch=None):
        x = node('ShaderNodeTexNoise')
        x.inputs["Scale"].default_value = scale
        x.inputs["Detail"].default_value = detail
        coord = node('ShaderNodeTexCoord').outputs["Object"]
        if stretch:
            mp = node('ShaderNodeMapping')
            mp.inputs["Scale"].default_value = stretch
            mp.inputs["Rotation"].default_value = (0, 0, 0.5)
            l.new(coord, mp.inputs["Vector"])
            coord = mp.outputs[0]
        l.new(coord, x.inputs["Vector"])
        return x.outputs[0]

    geometry = node('ShaderNodeNewGeometry')
    bevel = node('ShaderNodeBevel', samples=8)
    bevel.inputs["Radius"].default_value = 0.9 * MM
    dot = node('ShaderNodeVectorMath', operation='DOT_PRODUCT')
    l.new(bevel.outputs[0], dot.inputs[0])
    l.new(geometry.outputs["Normal"], dot.inputs[1])
    edge = maths('MULTIPLY', maths('SUBTRACT', 1.0, dot.outputs["Value"]), 9.0, True)
    chips = maths('MULTIPLY', maths('SUBTRACT', noise(330), 0.47), 9.0, True)
    edge = maths('MULTIPLY', edge, chips, True)
    # Long thin scratches: very stretched noise, kept only at its peaks.
    lines = maths('MULTIPLY', maths('SUBTRACT', noise(120, 3.0, (14, 0.35, 1)), 0.665), 22.0, True)
    lines = maths('MULTIPLY', lines, maths('MULTIPLY', maths('SUBTRACT', noise(45, 2.0), 0.46), 7.0, True))
    worn = maths('MULTIPLY', maths('MAXIMUM', edge, maths('MULTIPLY', lines, 0.5)), edge_amount, True)
    dirt = maths('MULTIPLY', maths('SUBTRACT', noise(60, 9.0), 0.42), 2.6 * grime, True)
    base = node('ShaderNodeMix', data_type='RGBA')
    sockets = [s for s in base.inputs if s.type == 'RGBA']
    sockets[0].default_value = (*color, 1)
    sockets[1].default_value = (0.055, 0.045, 0.034, 1)
    l.new(dirt, base.inputs[0])
    top = node('ShaderNodeMix', data_type='RGBA')
    tops = [s for s in top.inputs if s.type == 'RGBA']
    l.new([s for s in base.outputs if s.type == 'RGBA'][0], tops[0])
    tops[1].default_value = (*edge_color, 1)
    l.new(worn, top.inputs[0])
    l.new([s for s in top.outputs if s.type == 'RGBA'][0], p.inputs["Base Color"])
    smears = maths('MULTIPLY', maths('SUBTRACT', noise(26, 5.0), 0.5), 0.45)
    r = maths('ADD', maths('ADD', rough, smears), maths('MULTIPLY', worn, 0.22), True)
    l.new(maths('MAXIMUM', r, 0.12), p.inputs["Roughness"])
    return m


SHELL = material("Shell", (0.040, 0.047, 0.058), 0.36, 0.0, ((0.30, 0.31, 0.32), 0.95, 0.35))
ACCENT = material("Accent", (0.100, 0.012, 0.016), 0.30, 0.0, ((0.36, 0.30, 0.28), 0.9, 0.35))
DARK = material("InnerPlastic", (0.014, 0.015, 0.018), 0.50, 0.0, ((0.12, 0.12, 0.13), 0.7, 0.6))
METAL = material("Trim", (0.52, 0.53, 0.55), 0.30, 1.0, ((0.20, 0.17, 0.13), 0.7, 0.5))
KEYS = material("Keys", (0.075, 0.080, 0.090), 0.46, 0.0, ((0.22, 0.22, 0.23), 0.6, 0.7))
GREEN = material("CallKey", (0.020, 0.150, 0.045), 0.42, 0.0, ((0.24, 0.30, 0.25), 0.6, 0.6))
RED = material("EndKey", (0.260, 0.018, 0.016), 0.42, 0.0, ((0.36, 0.27, 0.25), 0.6, 0.6))
GLASS = material("Bezel", (0.004, 0.004, 0.006), 0.14, 0.0, ((0.05, 0.05, 0.055), 0.6, 0.12))
RUBBER = material("Rubber", (0.012, 0.012, 0.012), 0.85)
BAKED = [SHELL, ACCENT, DARK, METAL, KEYS, GREEN, RED, GLASS, RUBBER]
LEGEND = material("KeyLegend", (0.55, 0.72, 0.80), 0.5, 0.0, None, ((0.42, 0.72, 0.92), 1.6))
SCREEN = material("Screen", (0.02, 0.03, 0.04), 0.25, 0.0, None, ((0.10, 0.16, 0.20), 0.5))
OUTER = material("OuterDisplay", (0.02, 0.03, 0.03), 0.2, 0.0, None, ((0.10, 0.30, 0.34), 0.5))


# ---------------------------------------------------------------- shapes
def outline(w, y0, y1, r_low, r_high, segments=8):
    """Rounded rectangle, counter-clockwise, with separate radii at the low-Y and high-Y ends."""
    points = []
    x = w / 2
    for cx, cy, r, start in ((x - r_high, y1 - r_high, r_high, 0), (-x + r_high, y1 - r_high, r_high, 90),
                             (-x + r_low, y0 + r_low, r_low, 180), (x - r_low, y0 + r_low, r_low, 270)):
        steps = segments if r > 2.5 else 4
        for i in range(steps + 1):
            a = math.radians(start + 90 * i / steps)
            points.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return points


def finish(name, bm, mat, bevel=0.0, steps=2, angle=40):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    ob = bpy.data.objects.new(name, mesh)
    PHONE.objects.link(ob)
    for f in mesh.polygons:
        f.use_smooth = True
    if bevel:
        b = ob.modifiers.new("Bevel", 'BEVEL')
        b.width = bevel * MM
        b.segments = steps
        b.limit_method = 'ANGLE'
        b.angle_limit = math.radians(angle)
        b.harden_normals = True
    return ob


def slab(name, w, y0, y1, z0, z1, mat, r_low=3.0, r_high=3.0, bevel=0.6, steps=2, x=0.0, taper=0.0):
    """Extruded rounded rectangle in millimetres. taper narrows the top."""
    bm = bmesh.new()
    pts = outline(w, y0, y1, r_low, r_high)
    cy = (y0 + y1) / 2
    rows = []
    for z, shrink in ((z0, 0.0), (z1, taper)):
        kx, ky = 1 - 2 * shrink / w, 1 - 2 * shrink / (y1 - y0)
        rows.append([bm.verts.new(((x + px * kx) * MM, (cy + (py - cy) * ky) * MM, z * MM)) for px, py in pts])
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[1])
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((rows[0][i], rows[0][j], rows[1][j], rows[1][i]))
    return finish(name, bm, mat, bevel, steps)


def cylinder(name, r, length, centre, axis, mat, sides=28, bevel=0.35, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=r * MM, radius2=(r if r2 is None else r2) * MM, depth=length * MM)
    turn = {'X': Vector((1, 0, 0)), 'Y': Vector((0, 1, 0)), 'Z': Vector((0, 0, 1))}[axis]
    q = Vector((0, 0, 1)).rotation_difference(turn)
    for v in bm.verts:
        v.co = q @ v.co + Vector(centre) * MM
    return finish(name, bm, mat, bevel, 2, 50)


def ring(name, r_out, r_in, z0, z1, centre, mat, sides=40, squash=1.0, bevel=0.3):
    bm = bmesh.new()
    loops = []
    for r, z in ((r_out, z0), (r_out, z1), (r_in, z1), (r_in, z0)):
        loops.append([bm.verts.new(((centre[0] + r * math.cos(a)) * MM, (centre[1] + r * squash * math.sin(a)) * MM, z * MM))
                      for a in (math.tau * i / sides for i in range(sides))])
    for a in range(4):
        b = (a + 1) % 4
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((loops[a][i], loops[a][j], loops[b][j], loops[b][i]))
    return finish(name, bm, mat, bevel, 2, 50)


def panel(name, w, h, centre, z, mat, facing=1):
    """Flat quad with a clean 0..1 UV square, for live displays."""
    bm = bmesh.new()
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    verts = [bm.verts.new(((centre[0] + sx * w / 2) * MM, (centre[1] + sy * h / 2) * MM, z * MM)) for sx, sy in corners]
    uv = bm.loops.layers.uv.new("UVMap")
    face = bm.faces.new(verts if facing > 0 else verts[::-1])
    for loop in face.loops:
        index = verts.index(loop.vert)
        u, v = (corners[index][0] + 1) / 2, (corners[index][1] + 1) / 2
        loop[uv].uv = (u, v if facing > 0 else 1 - v)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    ob = bpy.data.objects.new(name, mesh)
    PHONE.objects.link(ob)
    return ob


def text(body, size, centre, z, mat, facing=1, spacing=1.0):
    curve = bpy.data.curves.new("Text", 'FONT')
    curve.body = body
    curve.size = size * MM
    curve.align_x, curve.align_y = 'CENTER', 'CENTER'
    curve.resolution_u = 2
    curve.space_character = spacing
    ob = bpy.data.objects.new("Text", curve)
    PHONE.objects.link(ob)
    ob.location = Vector((centre[0], centre[1], z)) * MM
    if facing < 0:
        ob.rotation_euler = (0, math.pi, math.pi)  # upright when closed, hinge at the top
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    mesh.transform(ob.matrix_world)
    bpy.data.objects.remove(ob)
    mesh.materials.clear()
    mesh.materials.append(mat)
    result = bpy.data.objects.new("Text", mesh)
    PHONE.objects.link(result)
    return result


base, lid, legends = [], [], []

# ---------------------------------------------------------------- base half
FACE = -0.8          # inner faces sit just below the parting plane
base += [
    slab("BaseShell", 50, -95, -6.6, -11.5, FACE - 0.9, SHELL, 13, 3, 2.6, 4),
    slab("BaseRim", 50.3, -95.2, -6.4, -3.4, -2.2, METAL, 13, 3, 0.35),
    slab("BaseDeck", 48.6, -94.2, -7.2, -2.2, FACE, ACCENT, 12.3, 2.6, 0.6),
    slab("KeyWell", 44.5, -90.0, -8.6, -1.4, FACE + 0.14, DARK, 9, 2.2, 0.25),
    slab("BatteryDoor", 41, -88, -30, -12.0, -11.2, SHELL, 9, 4, 0.4),
    slab("BatteryLatch", 13, -35, -32.4, -12.4, -11.8, DARK, 1.2, 1.2, 0.2),
    slab("VolumeUp", 2.4, -26, -17.5, -7.4, -4.6, METAL, 1.1, 1.1, 0.3, x=-24.6),
    slab("VolumeDown", 2.4, -36.5, -28, -7.4, -4.6, METAL, 1.1, 1.1, 0.3, x=-24.6),
    slab("ChargePortCover", 11, -95.6, -93.2, -8.2, -4.8, RUBBER, 1.0, 1.0, 0.3),
]
for sx in (-1, 1):
    base.append(cylinder("Knuckle", 5.4, 11.2, (sx * 19.2, 0, 0.0), 'X', SHELL, 32, 0.7))
    base.append(cylinder("KnuckleCap", 3.5, 0.8, (sx * 25.0, 0, 0.0), 'X', METAL, 28, 0.25))
    base.append(slab("KnuckleFoot", 11.2, -8.6, -0.4, -5.2, -1.6, SHELL, 0.8, 0.8, 0.5, x=sx * 19.2))
    base.append(cylinder("Screw", 1.7, 0.7, (sx * 18.5, -20.5, -11.5), 'Z', METAL, 20, 0.15))

# Aerial stub on the base, behind the lid when it is open.
base.append(cylinder("AerialBase", 2.5, 9.0, (19.5, -3.0, -8.2), "Y", SHELL, 24, 0.5))
base.append(cylinder("AerialTip", 1.9, 13.0, (19.5, 7.5, -8.2), "Y", RUBBER, 24, 0.8, 1.6))

TOP = FACE + 0.14
# Navigation ring, select button, soft keys, call and end keys.
base.append(ring("NavRing", 9.6, 4.9, TOP - 0.3, TOP + 1.0, (0, -25.5), METAL, 44, 0.92))
base.append(cylinder("Select", 4.1, 1.5, (0, -25.5, TOP + 0.35), 'Z', KEYS, 32, 0.35))
for sx in (-1, 1):
    base.append(slab("SoftKey", 10.2, -18.6, -13.2, TOP - 0.3, TOP + 0.75, KEYS, 2.0, 2.0, 0.35, x=sx * 15.6, taper=0.25))
base.append(slab("CallKey", 10.2, -37.0, -30.4, TOP - 0.3, TOP + 0.85, GREEN, 2.6, 2.6, 0.35, x=-15.6, taper=0.25))
base.append(slab("EndKey", 10.2, -37.0, -30.4, TOP - 0.3, TOP + 0.85, RED, 2.6, 2.6, 0.35, x=15.6, taper=0.25))
base.append(slab("ClearKey", 8.6, -42.0, -37.6, TOP - 0.3, TOP + 0.7, KEYS, 2.0, 2.0, 0.3, taper=0.25))
GLYPH = TOP + 0.90
legends.append(text("CLR", 2.1, (0, -39.8), TOP + 0.74, LEGEND))
for sx, sy, turn in ((0, 1, 0), (-1, 0, 90), (0, -1, 180), (1, 0, 270)):
    # Small arrow heads on the ring.
    bm = bmesh.new()
    for px, py in ((0, 1.0), (-1.0, -0.5), (1.0, -0.5)):
        a = math.radians(turn)
        bm.verts.new(((sx * 7.25 + px * math.cos(a) - py * math.sin(a)) * MM,
                      (-25.5 + sy * 6.7 + px * math.sin(a) + py * math.cos(a)) * MM, (TOP + 1.04) * MM))
    bm.faces.new(bm.verts)
    legends.append(finish("Arrow", bm, LEGEND))

LETTERS = {"1": "o_o", "2": "ABC", "3": "DEF", "4": "GHI", "5": "JKL", "6": "MNO", "7": "PQRS", "8": "TUV", "9": "WXYZ", "*": "", "0": "+", "#": ""}
for index, digit in enumerate("123456789*0#"):
    column, row = index % 3, index // 3
    kx, ky = (column - 1) * 14.2, -48.6 - row * 10.6
    # The outer columns lean into the curve of the body like a real moulded pad.
    base.append(slab("Key" + digit, 12.6, ky - 4.3, ky + 4.3, TOP - 0.3, TOP + 0.85, KEYS, 2.6 if row < 3 else 3.6, 2.4, 0.35, x=kx, taper=0.3))
    legends.append(text(digit, 5.2, (kx - (2.5 if LETTERS[digit] else 0), ky - (0.9 if digit == "*" else 0)), GLYPH, LEGEND))
    if LETTERS[digit]:
        legends.append(text(LETTERS[digit], 2.0, (kx + 2.7, ky - 0.4), GLYPH, LEGEND))
for sx in (-2, 0, 2):
    base.append(slab("MicSlot", 1.0, -92.7, -91.7, FACE - 0.1, FACE + 0.04, DARK, 0.4, 0.4, 0.0, x=sx))

# ---------------------------------------------------------------- lid half (modelled flat open, y > 0)
lid += [
    slab("LidShell", 50, 6.6, 95, -9.2, FACE - 0.9, SHELL, 3, 13, 2.4, 4),
    slab("LidRim", 50.3, 6.4, 95.2, -3.4, -2.2, METAL, 3, 13, 0.35),
    slab("LidDeck", 48.6, 7.2, 94.2, -2.2, FACE, ACCENT, 2.6, 12.3, 0.6),
    slab("Bezel", 44.8, 9.6, 90.6, -1.4, FACE + 0.12, GLASS, 2.2, 9, 0.2),
    slab("Earpiece", 13, 84.0, 86.0, FACE, FACE + 0.22, METAL, 0.95, 0.95, 0.08),
    cylinder("Barrel", 5.2, 26.6, (0, 0, 0.0), 'X', ACCENT, 32, 0.6),
    slab("BarrelFoot", 26.6, 0.4, 8.6, -5.2, -1.6, SHELL, 0.8, 0.8, 0.5),
    # Outside of the lid.
    slab("OuterPlate", 34, 41, 84, -9.75, -8.9, ACCENT, 5, 9, 0.35),
    slab("OuterGlass", 27, 45, 61.5, -10.0, -9.4, GLASS, 2.5, 2.5, 0.2),
    cylinder("CameraRing", 4.6, 1.4, (0, 73.2, -9.9), 'Z', METAL, 36, 0.35),
    cylinder("CameraLens", 3.0, 0.5, (0, 73.2, -10.55), 'Z', GLASS, 32, 0.2),
]
for i in range(6):
    lid.append(slab("EarSlot", 0.9, 84.4, 85.6, FACE + 0.1, FACE + 0.26, RUBBER, 0.35, 0.35, 0.0, x=-4.5 + i * 1.8))
for sx in (-1, 1):
    lid.append(cylinder("Bumper", 1.3, 0.7, (sx * 18.4, 87.0, FACE + 0.1), 'Z', RUBBER, 16, 0.2))
brand_inside = text("ZVONO", 2.9, (0, 12.4), FACE + 0.16, METAL, 1, 1.5)
brand_outside = text("ZVONO", 5.0, (0, 30.0), -9.25, METAL, -1, 1.35)
lid += [brand_inside, brand_outside]
screen = panel("Screen", 40.0, 53.333, (0, 47.0), FACE + 0.16, SCREEN)
outer = panel("OuterDisplay", 22.0, 11.0, (0, 53.2), -10.04, OUTER, -1)


# ---------------------------------------------------------------- assemble
def join(name, parts, apply_modifiers=True):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for ob in parts:
        if ob.modifiers:
            mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(depsgraph))
            ob.modifiers.clear()
            ob.data = mesh
    bpy.ops.object.select_all(action='DESELECT')
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = parts[0]
    ob.name = ob.data.name = name
    return ob


bpy.context.view_layer.update()
base_ob, lid_ob, legend_ob = join("Base", base), join("Lid", lid), join("KeyLegend", legends)
root = bpy.data.objects.new("FlipPhone", None)
root.empty_display_size = 0.02
hinge = bpy.data.objects.new("Hinge", None)
hinge.empty_display_size = 0.01
for ob in (root, hinge):
    PHONE.objects.link(ob)
hinge.parent = root
base_ob.parent = legend_ob.parent = root
lid_ob.parent = screen.parent = outer.parent = hinge

for ob in (base_ob, lid_ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    while ob.data.uv_layers:
        ob.data.uv_layers.remove(ob.data.uv_layers[0])
    ob.data.uv_layers.new(name="UVMap")
bpy.ops.object.select_all(action='DESELECT')
base_ob.select_set(True)
lid_ob.select_set(True)
bpy.context.view_layer.objects.active = base_ob
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0015)
bpy.ops.object.mode_set(mode='OBJECT')
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in (base_ob, lid_ob, legend_ob)})


# ---------------------------------------------------------------- hinge clips
def hinge_clip(name, keys):
    hinge.animation_data_create()
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    hinge.animation_data.action = action
    for frame, degrees in keys:
        hinge.rotation_euler = (math.radians(degrees), 0, 0)
        hinge.keyframe_insert("rotation_euler", index=0, frame=frame)
    track = hinge.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, action)
    hinge.animation_data.action = None


# A thumb flick: slow start, fast throw, spring overshoot, settle against the stop.
hinge_clip("FlipOpen", [(1, 180), (3, 172), (5, 128), (7, 58), (9, 17), (11, 27), (13, 22.5), (15, OPEN_ANGLE)])
hinge_clip("FlipClose", [(1, OPEN_ANGLE), (3, 36), (5, 88), (7, 150), (8, 180), (9, 176.5), (11, 180)])


# ---------------------------------------------------------------- bake
def bake():
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 24
    scene.render.bake.margin = 6
    images = {}
    for key, kind in (("albedo", 'EMIT'), ("roughness", 'ROUGHNESS'), ("metallic", 'EMIT')):
        size = 2048
        image = bpy.data.images.new("flip_phone_" + key, size, size, alpha=False)
        if key != "albedo":
            image.colorspace_settings.name = 'Non-Color'
        undo = []
        for m in BAKED:
            nt = m.node_tree
            target = nt.nodes.new('ShaderNodeTexImage')
            target.image = image
            nt.nodes.active = target
            undo.append((nt, target))
            if kind == 'EMIT':
                p = next(x for x in nt.nodes if x.type == 'BSDF_PRINCIPLED')
                out = next(x for x in nt.nodes if x.type == 'OUTPUT_MATERIAL')
                e = nt.nodes.new('ShaderNodeEmission')
                source = p.inputs["Base Color" if key == "albedo" else "Metallic"]
                if source.is_linked:
                    nt.links.new(source.links[0].from_socket, e.inputs["Color"])
                elif key == "albedo":
                    e.inputs["Color"].default_value = source.default_value
                else:
                    e.inputs["Color"].default_value = (source.default_value,) * 3 + (1,)
                nt.links.new(e.outputs[0], out.inputs["Surface"])
                undo.append((nt, e))
                undo.append((nt, ("restore", p, out)))
        bpy.ops.object.select_all(action='DESELECT')
        for i, ob in enumerate((base_ob, lid_ob)):
            bpy.ops.object.select_all(action='DESELECT')
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.bake(type=kind, use_clear=(i == 0))
        for nt, item in undo:
            if isinstance(item, tuple):
                nt.links.new(item[1].outputs[0], item[2].inputs["Surface"])
        for nt, item in undo:
            if not isinstance(item, tuple):
                nt.nodes.remove(item)
        images[key] = image
        print("BAKED", key, flush=True)
    import numpy as np
    size = images["albedo"].size[0]
    rough = np.empty(size * size * 4, dtype=np.float32)
    metal = np.empty_like(rough)
    images["roughness"].pixels.foreach_get(rough)
    images["metallic"].pixels.foreach_get(metal)
    orm = np.ones_like(rough)
    orm[1::4] = rough[0::4]
    orm[2::4] = metal[0::4]
    packed = bpy.data.images.new("flip_phone_orm", size, size, alpha=False)
    packed.colorspace_settings.name = 'Non-Color'
    packed.pixels.foreach_set(orm)
    images["orm"] = packed
    for key in ("albedo", "orm"):
        images[key].scale(1024, 1024)
        images[key].filepath_raw = os.path.join(HERE, "flip_phone_%s.png" % key)
        images[key].file_format = 'PNG'
        images[key].save()
        images[key].pack()
    m = bpy.data.materials.new("PhoneBody")
    if not m.node_tree:
        m.use_nodes = True
    m.use_fake_user = True
    n, l = m.node_tree.nodes, m.node_tree.links
    p = next(x for x in n if x.type == 'BSDF_PRINCIPLED')
    a, o = n.new('ShaderNodeTexImage'), n.new('ShaderNodeTexImage')
    a.image, o.image = images["albedo"], images["orm"]
    s = n.new('ShaderNodeSeparateColor')
    l.new(a.outputs[0], p.inputs["Base Color"])
    l.new(o.outputs[0], s.inputs[0])
    l.new(s.outputs[1], p.inputs["Roughness"])
    l.new(s.outputs[2], p.inputs["Metallic"])
    return m


body = None
if "bake" in ARGS:
    body = bake()
hinge.rotation_euler = (math.radians(OPEN_ANGLE), 0, 0)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "FlipPhone.blend"))

if "export" in ARGS:
    for ob in (base_ob, lid_ob):
        ob.data.materials.clear()
        ob.data.materials.append(body)
        for f in ob.data.polygons:
            f.material_index = 0
    bpy.ops.object.select_all(action='DESELECT')
    for ob in PHONE.objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "flip_phone.glb"), export_format='GLB', use_selection=True,
                              export_animation_mode='NLA_TRACKS', export_apply=True, export_yup=True)
    print("EXPORTED")
