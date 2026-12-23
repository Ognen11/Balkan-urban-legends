"""Builds the first-person left hand and forearm (left_hand.glb) from the CC0 realistic male body.

The hand keeps the old rig's frame, so every grip and gesture still lines up: wrist at the origin,
fingers up +Y, palm +Z, thumb on -X (glTF axes). The game mirrors it for the right hand.
Run: blender -b --factory-startup -P build_hands.py -- <output .glb>
"""
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[sys.argv.index("--") + 1]
BUNDLE = os.environ.get("HUMAN_BUNDLE") or os.path.join(
    HERE, "../../../CharacterRemake/BlenderSource/ThirdParty/human_base_meshes_bundle.blend")
HAND, ARM = (2, 2), (3, 2)  # UDIM tiles of the left hand and arm
ARM_LENGTH = 0.36
# Finger centre lines measured on the mesh: tip and the point just above the web.
DIGITS = {
    "Index": ((-1.8447, -0.1670, 0.7404), [(0.020, -1.8455, -0.1629, 0.7554), (0.044, -1.8441, -0.1500, 0.7767), (0.068, -1.8499, -0.1375, 0.7953)], (0.021, 0.044, 0.085)),
    "Middle": ((-1.8310, -0.1440, 0.7173), [(0.020, -1.8332, -0.1386, 0.7319), (0.044, -1.8323, -0.1287, 0.7545), (0.068, -1.8372, -0.1201, 0.7754)], (0.022, 0.049, 0.095)),
    "Ring": ((-1.8372, -0.1138, 0.7123), [(0.020, -1.8377, -0.1086, 0.7272), (0.044, -1.8344, -0.1009, 0.7507), (0.068, -1.8390, -0.0945, 0.7720)], (0.022, 0.048, 0.091)),
    "Little": ((-1.8375, -0.0645, 0.7209), [(0.020, -1.8401, -0.0626, 0.7371), (0.044, -1.8443, -0.0621, 0.7608), (0.060, -1.8491, -0.0648, 0.7759)], (0.019, 0.038, 0.073)),
    "Thumb": ((-1.8947, -0.1773, 0.8044), [(0.020, -1.8947, -0.1655, 0.8131), (0.044, -1.8953, -0.1475, 0.8280), (0.060, -1.8947, -0.1346, 0.8375)], (0.027, 0.058, 0.100)),
}
WRIST_Z = 0.873


def to_blender(p):
    p = np.atleast_2d(p)
    return np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)


def unit(v):
    return v / np.linalg.norm(v)


def load_level(source, level):
    mod = source.modifiers[0]
    mod.levels = mod.render_levels = mod.sculpt_levels = level
    me = bpy.data.meshes.new_from_object(source.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.transform(source.matrix_world)
    v = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", v)
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    quads = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", quads)
    return v.reshape(-1, 3), uv.reshape(-1, 4, 2), quads.reshape(-1, 4)


def frame(v, quads):
    """World -> hand axes, plus the joints in hand axes."""
    ring = v[np.unique(quads)]
    ring = ring[abs(ring[:, 2] - WRIST_Z) < 0.004]
    wrist = (ring.min(0) + ring.max(0)) / 2
    chains = {}
    for name, (tip, line, reach) in DIGITS.items():
        tip = np.array(tip)
        r = np.array([0.0] + [p[0] for p in line])
        pts = np.array([tip] + [p[1:] for p in line])
        joints = []
        for d in reach:
            if d <= r[-1]:
                joints.append(np.array([np.interp(d, r, pts[:, k]) for k in range(3)]))
            else:  # inside the palm: carry on from the web, turning toward the wrist
                along = unit(unit(pts[-1] - pts[-2]) + (0.0 if name == "Thumb" else 0.8) * unit(wrist - pts[-1]))
                joints.append(pts[-1] + along * (d - r[-1]))
        chains[name] = np.array([joints[2], joints[1], joints[0], tip])
    y = unit(chains["Middle"][0] - wrist)
    x = chains["Little"][0] - chains["Index"][0]
    x = unit(x - y * (x @ y))
    z = np.cross(x, y)
    turn = np.stack([x, y, z])
    return turn, wrist, {n: (c - wrist) @ turn.T for n, c in chains.items()}


def make_object(name, co, quads, uv, tiles):
    me = bpy.data.meshes.new(name)
    me.from_pydata(to_blender(co).tolist(), [], quads.tolist())
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", (uv - np.floor(uv.mean(1, keepdims=True))).ravel())
    me.polygons.foreach_set("material_index", (tiles[:, 0] == ARM[0]).astype(int))
    me.polygons.foreach_set("use_smooth", np.ones(len(quads), bool))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def nail_direction(co, normals, tip, along, guess):
    """The nail plate is the flattest patch near the fingertip: find the way most of its surface faces."""
    up = (tip - co) @ along
    near = (up > 0.003) & (up < 0.013) & (np.linalg.norm(co - tip, axis=1) < 0.016)
    guess = unit(guess - along * (guess @ along))
    side = np.cross(along, guess)
    angles = np.radians(np.arange(-50, 51, 2))
    ways = np.outer(np.cos(angles), guess) + np.outer(np.sin(angles), side)
    score = (normals[near] @ ways.T > np.cos(np.radians(14))).sum(0)
    return ways[score.argmax()]


def paint_masks(o, co, normals, chains):
    """Vertex colours for the bake: R nail, G red skin (knuckles, tips, heel of the hand), B palm side."""
    nail = np.zeros(len(co))
    red = np.zeros(len(co))
    for name, c in chains.items():
        tip, dip = c[3], c[2]
        along = unit(tip - dip)
        rel = co - tip
        up = -rel @ along
        off = rel + np.outer(up, along)
        back = nail_direction(co, normals, tip, along, NAIL_BACK[name])
        side = np.cross(along, back)
        s = NAIL_SIZE[name]
        across = (off @ side) / s[0]
        lengthwise = (up - s[1]) / s[2]
        shape = (abs(across) ** 2.6 + abs(lengthwise) ** 3.0)
        facing = smooth(0.15, 0.45, normals @ back)
        close = np.linalg.norm(off, axis=1) < 0.014
        nail = np.maximum(nail, (1 - smooth(0.80, 1.0, shape)) * facing * close)
        for k, size in ((0, 0.013), (1, 0.010), (2, 0.008)):
            red = np.maximum(red, np.exp(-(np.linalg.norm(co - c[k], axis=1) / (size * 1.5)) ** 2) * smooth(0, 0.6, normals @ back) * 0.9)
        red = np.maximum(red, (1 - smooth(0.004, 0.020, up)) * close * 0.8)
    palm = smooth(-0.25, 0.55, normals[:, 2]) * smooth(-0.08, 0.035, co[:, 1])
    red = np.maximum(red, palm * (1 - smooth(0.03, 0.08, co[:, 1])) * 0.45)
    col = o.data.color_attributes.new("Masks", "FLOAT_COLOR", "POINT")
    col.data.foreach_set("color", np.stack([nail, red, palm, np.ones(len(co))], 1).ravel())


# Which way each nail faces, and its half width, distance of its middle from the tip and half length.
NAIL_BACK = {n: np.array([0.0, 0.0, -1.0]) for n in DIGITS}
NAIL_BACK["Thumb"] = np.array([-0.55, 0.0, -0.84])
NAIL_SIZE = {"Index": (0.0057, 0.0068, 0.0066), "Middle": (0.0060, 0.0070, 0.0068), "Ring": (0.0055, 0.0068, 0.0065),
             "Little": (0.0045, 0.0058, 0.0054), "Thumb": (0.0074, 0.0080, 0.0078)}


class Graph:
    def __init__(self, material):
        material.use_nodes = True
        self.tree = material.node_tree
        self.tree.nodes.clear()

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
        n = self.node("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        for socket, value in ((n.inputs[0], factor), (n.inputs[6], a), (n.inputs[7], b)):
            if hasattr(value, "is_output"):
                self.tree.links.new(value, socket)
            else:
                socket.default_value = value
        return n.outputs[2]

    def ramp(self, value, low, high):
        return self.node("ShaderNodeMapRange", {0: value, 1: low, 2: high}, interpolation_type="SMOOTHSTEP").outputs[0]


def skin_material():
    m = bpy.data.materials.new("Skin bake")
    g = Graph(m)
    at = g.node("ShaderNodeTexCoord").outputs["Object"]
    masks = g.node("ShaderNodeSeparateColor", {0: g.node("ShaderNodeVertexColor", layer_name="Masks").outputs[0]})
    nail, red, palm = masks.outputs[0], masks.outputs[1], masks.outputs[2]
    noise = lambda scale, detail=4.0, rough=0.55: g.node("ShaderNodeTexNoise", {"Vector": at, "Scale": scale, "Detail": detail, "Roughness": rough}).outputs[0]
    cavity = g.node("ShaderNodeNewGeometry").outputs["Pointiness"]
    crease = g.ramp(cavity, 0.497, 0.462)
    # skin
    tone = g.mix(g.ramp(noise(38), 0.35, 0.65), (0.37, 0.185, 0.115, 1), (0.47, 0.262, 0.172, 1))
    tone = g.mix(g.math("MULTIPLY", g.ramp(noise(160), 0.45, 0.7), 0.35), tone, (0.40, 0.165, 0.105, 1))
    tone = g.mix(g.math("MULTIPLY", palm, 0.65), tone, (0.55, 0.305, 0.215, 1))
    tone = g.mix(g.math("MULTIPLY", red, 0.60), tone, (0.43, 0.135, 0.090, 1))
    # veins on the back of the hand and forearm
    warped = g.node("ShaderNodeVectorMath", {0: at, 1: g.node("ShaderNodeVectorMath", {0: g.node("ShaderNodeTexNoise", {"Vector": at, "Scale": 22.0}).outputs[1], "Scale": 0.028}, operation="SCALE").outputs[0]}, operation="ADD").outputs[0]
    stretched = g.node("ShaderNodeVectorMath", {0: warped, 1: (1.0, 1.0, 0.33)}, operation="MULTIPLY").outputs[0]
    vein = g.node("ShaderNodeTexVoronoi", {"Vector": stretched, "Scale": 42.0}, feature="DISTANCE_TO_EDGE").outputs[0]
    vein = g.math("MULTIPLY", g.math("SUBTRACT", 1.0, g.ramp(vein, 0.0, 0.10)), g.math("SUBTRACT", 1.0, palm))
    vein = g.math("MULTIPLY", vein, g.ramp(noise(30), 0.42, 0.62))
    vein = g.math("MULTIPLY", vein, g.math("SUBTRACT", 1.0, g.math("MINIMUM", g.math("MULTIPLY", red, 1.6), 1.0)))
    tone = g.mix(g.math("MULTIPLY", vein, 0.34), tone, (0.20, 0.155, 0.150, 1))
    # freckles and old scars from work
    spot = g.node("ShaderNodeTexVoronoi", {"Vector": at, "Scale": 170.0}, feature="F1")
    spots = g.math("MULTIPLY", g.math("SUBTRACT", 1.0, g.ramp(spot.outputs[0], 0.05, 0.22)), g.ramp(g.node("ShaderNodeSeparateColor", {0: spot.outputs[1]}).outputs[0], 0.80, 0.9))
    tone = g.mix(g.math("MULTIPLY", spots, g.math("MULTIPLY", g.math("SUBTRACT", 1.0, palm), 0.45)), tone, (0.20, 0.085, 0.045, 1))
    tone = g.mix(g.math("MULTIPLY", crease, 0.55), tone, (0.20, 0.070, 0.045, 1))
    # nails, with grime where they meet the skin
    plate = g.mix(g.ramp(noise(90), 0.3, 0.7), (0.52, 0.285, 0.215, 1), (0.60, 0.37, 0.29, 1))
    rim = g.math("MULTIPLY", g.math("MULTIPLY", nail, g.math("SUBTRACT", 1.0, nail)), 4.0)
    tone = g.mix(nail, tone, plate)
    tone = g.mix(g.math("MULTIPLY", rim, 0.55), tone, (0.13, 0.060, 0.038, 1))
    # fine skin relief: diamond pores on the back, ridges on the palm
    pores = g.node("ShaderNodeTexVoronoi", {"Vector": warped, "Scale": 620.0}, feature="DISTANCE_TO_EDGE").outputs[0]
    lines = g.node("ShaderNodeTexVoronoi", {"Vector": g.node("ShaderNodeVectorMath", {0: warped, 1: (1.0, 1.0, 1.9)}, operation="MULTIPLY").outputs[0], "Scale": 210.0}, feature="DISTANCE_TO_EDGE").outputs[0]
    height = g.math("ADD", g.math("MULTIPLY", g.ramp(pores, 0.0, 0.16), 0.45), g.math("MULTIPLY", g.ramp(lines, 0.0, 0.10), 0.55))
    height = g.math("MULTIPLY", height, g.math("SUBTRACT", 1.0, nail))
    height = g.math("ADD", height, g.math("MULTIPLY", vein, 1.6))
    bump = g.node("ShaderNodeBump", {"Height": height, "Strength": 0.42, "Distance": 0.00022}).outputs[0]
    rough = g.mix(nail, g.mix(g.ramp(noise(260), 0.35, 0.65), (0.50,) * 3 + (1,), (0.66,) * 3 + (1,)), (0.30, 0.30, 0.30, 1))
    shader = g.node("ShaderNodeBsdfPrincipled", {"Base Color": tone, "Roughness": rough, "Normal": bump})
    out = g.node("ShaderNodeOutputMaterial", {0: shader.outputs[0]})
    return m


def bake(low, high):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 4
    scene.render.bake.use_selected_to_active = True
    scene.render.bake.cage_extrusion = 0.0015
    scene.render.bake.margin = 24
    scene.render.bake.use_pass_direct = scene.render.bake.use_pass_indirect = False
    maps = {}
    for kind in ("DIFFUSE", "ROUGHNESS", "NORMAL"):
        for part, size in (("hand", 2048), ("arm", 1024)):
            image = bpy.data.images.new(f"{part}_{kind.lower()}", size, size)
            if kind != "DIFFUSE":
                image.colorspace_settings.name = "Non-Color"
            maps[part, kind] = image
        for slot, part in enumerate(("hand", "arm")):
            nodes = low.data.materials[slot].node_tree.nodes
            target = nodes.new("ShaderNodeTexImage")
            target.image = maps[part, kind]
            nodes.active = target
        bpy.ops.object.select_all(action="DESELECT")
        high.select_set(True)
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        bpy.ops.object.bake(type=kind)
        print("BAKED", kind)
    return maps


def game_material(name, maps, part):
    m = bpy.data.materials.new(name)
    g = Graph(m)
    image = lambda kind: g.node("ShaderNodeTexImage", image=maps[part, kind])
    shader = g.node("ShaderNodeBsdfPrincipled", {
        "Base Color": image("DIFFUSE").outputs[0],
        "Roughness": g.node("ShaderNodeSeparateColor", {0: image("ROUGHNESS").outputs[0]}).outputs[1],
        "Normal": g.node("ShaderNodeNormalMap", {"Color": image("NORMAL").outputs[0]}).outputs[0]})
    g.node("ShaderNodeOutputMaterial", {0: shader.outputs[0]})
    return m


def build_rig(chains):
    data = bpy.data.armatures.new("Left hand rig")
    rig = bpy.data.objects.new("Left hand rig", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    at = lambda p: Vector(to_blender(p)[0])

    def bone(name, head, tail, parent):
        b = data.edit_bones.new(name)
        b.head, b.tail = at(head), at(tail)
        b.parent = data.edit_bones[parent] if parent else None
        return b
    bone("Palm", np.zeros(3), np.array([0, 0.06, 0.0]), None)
    bone("Forearm", np.zeros(3), np.array(FOREARM_END), "Palm")
    for name, c in chains.items():
        for k in range(3):
            bone(f"{name}{k}", c[k], c[k + 1], f"{name}{k - 1}" if k else "Palm")
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def straighten(low, rig, chains):
    """Poses the relaxed sculpt with straight fingers and makes that the rest pose."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    for name in chains:
        for k in range(3):
            pb = rig.pose.bones[f"{name}{k}"]
            bpy.context.view_layer.update()
            want = Vector(to_blender(np.array(STRAIGHT[name][k] if name == "Thumb" else STRAIGHT[name]))[0]).normalized()
            m = pb.matrix.copy()
            now = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
            turn = now.rotation_difference(want).to_matrix().to_4x4()
            pb.matrix = Matrix.Translation(m.translation) @ turn @ Matrix.Translation(-m.translation) @ m
    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    mod = next(m for m in low.modifiers if m.type == "ARMATURE")
    mod.use_deform_preserve_volume = True
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply()
    bpy.ops.object.mode_set(mode="OBJECT")
    low.modifiers.new("Armature", "ARMATURE").object = rig


def soften_wrist(low):
    """Spreads the wrist's bend over 7 cm of skin; automatic weights fold it along one line."""
    groups = low.vertex_groups
    for vert in low.data.vertices:
        arm = 1 - float(smooth(-0.050, 0.020, vert.co.z))
        rest = [(g.group, g.weight) for g in vert.groups if groups[g.group].name != "Forearm"]
        total = sum(w for _, w in rest)
        for index, weight in rest:
            groups[index].add([vert.index], weight / total * (1 - arm), "REPLACE")
        if not total:
            groups["Palm"].add([vert.index], 1 - arm, "REPLACE")
        groups["Forearm"].add([vert.index], arm, "REPLACE")


# Finger directions of the rest pose (hand axes). The thumb keeps the old rig's joint line.
STRAIGHT = {"Index": (-0.035, 1, 0.0), "Middle": (-0.005, 1, 0.0), "Ring": (0.025, 1, 0.0), "Little": (0.07, 1, 0.0),
            "Thumb": ((-0.545, 0.83, 0.12), (-0.30, 0.95, 0.10), (-0.24, 0.97, 0.05))}
FOREARM_END = (0, -0.25, 0)


def main():
    global FOREARM_END
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(BUNDLE) as (src, dst):
        dst.objects = ["GEO-body_male_realistic"]
    body = dst.objects[0]
    bpy.context.scene.collection.objects.link(body)
    body.parent = None
    parts = []
    for level in (2, 3):
        v, uv, quads = load_level(body, level)
        tiles = np.floor(uv.mean(1)).astype(int)
        hand = (tiles == HAND).all(1)
        if level == 2:
            turn, wrist, chains = frame(v, quads[hand])
            arm_ring = v[np.unique(quads[(tiles == ARM).all(1)])]
            for n, c in chains.items():
                print("JOINTS", n, c.round(4).tolist())
        local = (v - wrist) @ turn.T
        keep = hand | ((tiles == ARM).all(1) & (np.linalg.norm(local[quads].mean(1), axis=1) < ARM_LENGTH))
        used, remap = np.unique(quads[keep], return_inverse=True)
        parts.append(make_object("Left hand" if level == 2 else "High", local[used], remap.reshape(-1, 4), uv[keep], tiles[keep]))
        if level == 2:
            far = local[used][np.argsort(np.linalg.norm(local[used], axis=1))[-200:]]
            FOREARM_END = tuple(unit(far.mean(0)) * 0.25)
            print("FOREARM", np.round(FOREARM_END, 3))
        else:
            normals = np.empty(len(used) * 3)
            parts[1].data.vertices.foreach_get("normal", normals)
            n = normals.reshape(-1, 3)
            paint_masks(parts[1], local[used], np.stack([n[:, 0], n[:, 2], -n[:, 1]], 1), chains)
    bpy.data.objects.remove(body)
    low, high = parts
    skin = skin_material()
    high.data.materials.append(skin)
    high.data.materials.append(skin)
    for name in ("Hand", "Arm"):
        blank = bpy.data.materials.new(name)
        blank.use_nodes = True
        low.data.materials.append(blank)
    maps = bake(low, high)
    for (part, kind), image in maps.items():
        # Godot cannot read Blender's sRGB JPEGs, so only the relief map is one.
        jpeg = kind == "NORMAL"
        image.filepath_raw = os.path.join(os.path.dirname(OUT), image.name + (".jpg" if jpeg else ".png"))
        image.file_format = "JPEG" if jpeg else "PNG"
        image.save(quality=92)
        image.source = "FILE"
        image.reload()
    for slot, part in enumerate(("hand", "arm")):
        low.data.materials[slot] = game_material("Skin " + part, maps, part)
    bpy.data.objects.remove(high)
    rig = build_rig(chains)
    bpy.ops.object.select_all(action="DESELECT")
    low.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    bare = sum(1 for vert in low.data.vertices if not vert.groups)
    assert bare == 0, f"{bare} vertices got no bone"
    straighten(low, rig, chains)
    soften_wrist(low)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.vertex_group_limit_total(limit=4)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.wm.save_as_mainfile(filepath=OUT.replace(".glb", ".blend"))
    bpy.ops.object.select_all(action="DESELECT")
    low.select_set(True)
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_animations=False, export_tangents=True)
    print("HAND DONE", len(low.data.vertices))


main()
