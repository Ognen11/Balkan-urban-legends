# Sharp, yellowed teeth for the Dancing Lady's roof-throw cutscene (the model has none).
# Vertices are in DancingLadyRig rest (armature) space, so the game can hang them off the
# Head and Jaw bones with the bones' inverse rest transforms.
import bpy, bmesh, math, random
from mathutils import Vector


def _mat(name, color, rough, sss=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = (*color, 1.0)
    p.inputs["Roughness"].default_value = rough
    return m


def _tooth(bm, base, down, outward, along, length, width, depth, hook):
    """A flattened, slightly hooked fang: 6-sided base ring, mid ring, point."""
    rings = []
    for t, scale in ((0.0, 1.0), (0.45, 0.78), (0.8, 0.36)):
        c = base + down * (length * t) + outward * (hook * t * t)
        ring = []
        for k in range(6):
            a = math.tau * k / 6.0
            off = along * (math.cos(a) * width * 0.5 * scale) + outward * (math.sin(a) * depth * 0.5 * scale)
            ring.append(bm.verts.new(c + off))
        rings.append(ring)
    tip = bm.verts.new(base + down * length + outward * hook)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(6):
            bm.faces.new((r0[k], r0[(k + 1) % 6], r1[(k + 1) % 6], r1[k]))
    for k in range(6):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % 6], tip))
    bm.faces.new(list(reversed(rings[0])))


def _arc(u, half, front, back):
    return Vector((half * u, front + back * u * u, 0.0))


def _row(name, count, half, front, back, base_z, sign, lengths, seed, gum, rise=0.0):
    rnd = random.Random(seed)
    bm = bmesh.new()
    teeth_faces = []
    for i in range(count):
        u = -1.0 + 2.0 * (i + 0.5) / count
        p = _arc(u, half, front, back)
        tangent = Vector((half, 2.0 * back * u, 0.0)).normalized()
        outward = Vector((tangent.y, -tangent.x, 0.0)).normalized()   # towards the lips (-Y)
        base = Vector((p.x, p.y, base_z + rise * u * u))
        canine = math.exp(-((abs(u) - 0.52) / 0.12) ** 2)
        length = lengths[0] + (lengths[1] - lengths[0]) * canine + rnd.uniform(-0.002, 0.002)
        length *= 1.0 - 0.35 * max(0.0, abs(u) - 0.75) / 0.25
        width = 2.0 * half / count * rnd.uniform(0.86, 1.0)
        down = Vector((rnd.uniform(-0.15, 0.15), 0.0, -sign)).normalized()
        _tooth(bm, base, down, outward, tangent, length, width, width * 0.62, 0.0025 * sign * -1)
    n_teeth = len(bm.faces)
    # gum: a curved band the teeth grow out of (the lower lip hides the lower one)
    steps = 24 if gum else 0
    ring_top, ring_bot = [], []
    for i in range(steps + 1 if steps else 0):
        u = -1.06 + 2.12 * i / steps
        p = _arc(u, half * 1.02, front + 0.002, back)
        ring_top.append(bm.verts.new(Vector((p.x, p.y, base_z + sign * 0.010))))
        ring_bot.append(bm.verts.new(Vector((p.x, p.y + 0.001, base_z - sign * 0.002))))
    for i in range(steps):
        bm.faces.new((ring_top[i], ring_top[i + 1], ring_bot[i + 1], ring_bot[i]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(_mat("Lady_Teeth", (0.66, 0.57, 0.38), 0.3))
    if gum:
        me.materials.append(gum)
    for poly in me.polygons:
        poly.material_index = 0 if poly.index < n_teeth else 1
        poly.use_smooth = poly.index < n_teeth
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


OPEN_JAW = 35.0


def build_teeth(rig=None, parent_to_bones=True):
    gum = _mat("Lady_Gums", (0.16, 0.018, 0.022), 0.5)
    upper = _row("Lady_TeethUpper", 14, 0.047, -0.084, 0.024, 1.509, 1.0, (0.013, 0.025), 3, gum)
    # The lower row is laid out where it should sit with the jaw open OPEN_JAW degrees, then
    # turned back to the closed rest pose so it rides the Jaw bone.
    lower = _row("Lady_TeethLower", 13, 0.044, -0.071, 0.024, 1.463, -1.0, (0.012, 0.021), 7, None, 0.026)
    pivot = Vector((0.0, 0.003, 1.515)) if rig is None else rig.data.bones["Jaw"].head_local
    from mathutils import Matrix
    lower.data.transform(Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(-OPEN_JAW), 4, "X") @ Matrix.Translation(-pivot))
    if rig is not None and parent_to_bones:
        for o, bone in ((upper, "Head"), (lower, "Jaw")):
            mw = o.matrix_world.copy()
            o.parent = rig
            o.parent_type = "BONE"
            o.parent_bone = bone
            bpy.context.view_layer.update()
            o.matrix_world = mw   # call at rest pose: keeps the rest placement
    return upper, lower
