"""propkit: small toolkit for building Baba Roga level props in Blender (5.x).

Everything is authored in GODOT space (x right, y up, -z forward) and rotated into
Blender space at the end, so the exported glTF lands in Godot exactly as authored.

Workflow used by the build_*.py scripts:
    kit = Kit(texture_dir)
    part = kit.new_part("Body")              # one bmesh per exported node
    kit.plank(part, L, W, T, matrix)          # wood board with bevels + per-plank UVs
    kit.iron(part, L, W, T, matrix)           # iron strap / plate
    kit.nail(part, pos, normal)
    obj = kit.finish_part(part, origin)       # -> Blender object
    kit.bake_and_export([body, lid], name, size, out_glb, baked_dir)
"""
import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

try:
    from PIL import Image as Picture
except ImportError:  # Blender's own Python has no PIL
    Picture = None

# Plank columns of Poly Haven "weathered_planks" (centres in U, measured from the image).
PLANK_COLUMNS = [0.115, 0.224, 0.337, 0.449, 0.560, 0.672, 0.785, 0.896]
PLANK_SPAN = 0.082  # U width one board takes inside a column
TONE_RANGE = 6.0    # brightest value a baked wood tone can hold (tone_range in tiled_wood.gdshader)
GODOT_TO_BLENDER = Matrix.Rotation(math.radians(90.0), 4, "X")

WOOD, IRON, STONE, BARK, BONE, ROPE, DARK = "wood", "iron", "stone", "bark", "bone", "rope", "dark"


def basis(length_dir, width_dir, origin):
    """Matrix whose local x = length_dir, y = width_dir, z = their cross product."""
    lx = Vector(length_dir).normalized()
    wy = Vector(width_dir)
    wy = (wy - lx * wy.dot(lx)).normalized()
    tz = lx.cross(wy)
    m = Matrix((
        (lx.x, wy.x, tz.x, origin[0]),
        (lx.y, wy.y, tz.y, origin[1]),
        (lx.z, wy.z, tz.z, origin[2]),
        (0, 0, 0, 1),
    ))
    return m


def jitter(m, rng, angle_deg=0.6, move=0.002):
    """Tiny random rotation/offset so boards are not machine perfect."""
    r = (Matrix.Rotation(math.radians(rng.uniform(-angle_deg, angle_deg)), 4, "X")
         @ Matrix.Rotation(math.radians(rng.uniform(-angle_deg, angle_deg)), 4, "Y")
         @ Matrix.Rotation(math.radians(rng.uniform(-angle_deg, angle_deg)), 4, "Z"))
    t = Matrix.Translation(Vector((rng.uniform(-move, move), rng.uniform(-move, move), rng.uniform(-move, move))))
    return m @ t @ r


def save_blend(path):
    """Save with texture paths relative to the .blend so it opens on any machine."""
    bpy.ops.wm.save_as_mainfile(filepath=path)
    bpy.ops.file.make_paths_relative()
    bpy.ops.wm.save_as_mainfile(filepath=path)


class Part:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("tile")
        self.tint = self.bm.loops.layers.float_color.new("tint")
        self.texel = self.bm.faces.layers.float.new("texel")
        self.soft = self.bm.faces.layers.int.new("soft")
        self.flat = self.bm.loops.layers.uv.new("flat")     # tubes and round walls unrolled, in metres
        self.strip = self.bm.faces.layers.int.new("strip")  # 1 = bake with that instead of smart UVs


class Kit:
    """dust / wear (0..1) add settled dust on upward faces and rubbed edges.
    weighted=True keeps big faces flat while bevels stay round (weighted normals).
    `kit.texel` is the texture density given to whatever is added next (1 = normal)."""

    def __init__(self, texture_dir, seed=7, wood_tint=(1.0, 1.0, 1.0), wood_dark=1.0, dust=0.0, wear=0.0, weighted=False):
        self.texture_dir = texture_dir
        self.rng = random.Random(seed)
        self.dust = dust
        self.wear = wear
        self.weighted = weighted
        self.texel = 1.0
        self.no_dust = set()
        self.wear_kinds = set()
        self.ao_distance = None      # metres; None = unlimited (old behaviour)
        self.wood_set = "weathered_planks"
        self.wood_tiles = None       # tiles per metre for a continuous wood set, grain along U
        self.soft = False            # cloth, wax, cream: never split edges for shading
        self.shrink_hidden = False   # spend the texture on faces a player can see
        self.viewers = []            # where players look from (godot space of the prop)
        self.emissive = False        # set by register(emit=...); adds an emission map
        self.half_maps = False       # big sheets: bake AO and save the ORM map at half size
        self.shrink = 1.0            # small metal things are built bigger and shrunk by this at the end,
                                     # so the rubbed edges and the grain come out at the right size
        self.under = {}              # kind -> (colour, roughness, metal) that shows where it has worn off
        self.chips = (1.0, 1.0, 1.0) # noise scale of the chips on x, depth, height: paint flakes along the grain
        self.floor = (0.8, 0.8, 0.8) # floor colour in the previews
        self.tone_size = 0           # > 0: wood keeps its repeating texture (sharp up close); only its
                                     # tone, wear and shade are baked, on this size, for tiled_wood.gdshader
        self.wood_tint = wood_tint
        self.wood_dark = wood_dark
        self._clear_scene()
        self.materials = []
        self._index = {}
        self.builders = {
            WOOD: self._wood_material,
            IRON: self._iron_material,
            STONE: lambda: self._textured_material("Stone", "lichen_rock", (0.78, 0.76, 0.72), 1.0),
            BARK: lambda: self._textured_material("Bark", "bark_willow_02", (0.62, 0.55, 0.48), 1.0),
            BONE: self._bone_material,
            ROPE: self._rope_material,
            DARK: self._dark_material,
        }

    def register(self, kind, c0, c1, scale=12.0, rough=0.8, bump=0.2, stripes=None, metal=0.0, emit=0.0):
        """Add a procedural two-colour material kind (wax, glass, cake...).
        emit: share of the albedo that also glows (liquids)."""
        def build():
            mat = self._procedural(kind.capitalize(), c0, c1, scale, rough, bump, stripes)
            nt = mat.node_tree
            nt.nodes["METAL_SRC"].outputs[0].default_value = metal
            if emit > 0.0:
                self._named_math(nt, "MULTIPLY", nt.nodes["ALBEDO_SRC"].outputs[0], emit, "EMIT_SRC", True)
            return mat
        self.emissive = self.emissive or emit > 0.0
        self.builders[kind] = build
        return kind

    def register_textured(self, kind, tset, tint=(1.0, 1.0, 1.0), nstrength=1.0):
        """Kind from a Poly Haven style set (<tset>_diff/_nor_gl/_arm_2k.jpg)."""
        self.builders[kind] = lambda: self._textured_material(kind.capitalize(), tset, tint, nstrength)
        return kind

    def register_image(self, kind, file, rough=0.9, bump=0.15, emit=0.0):
        """Kind that shows one picture (labels, woven cloth). UV 0..1 = the whole picture.
        emit: share of the picture that also glows."""
        def build():
            mat, nt, bsdf, uv, tintn = self._base_material(kind.capitalize())
            img = self._tex_node(nt.nodes, nt.links, uv, file)
            out = self._named_math(nt, "MULTIPLY", img.outputs["Color"], tintn.outputs["Color"], "ALBEDO_SRC", True)
            nt.links.new(out.outputs[0], bsdf.inputs["Base Color"])
            for name, value, sock in (("ROUGH_SRC", rough, "Roughness"), ("METAL_SRC", 0.0, "Metallic")):
                node = nt.nodes.new("ShaderNodeValue")
                node.name = name
                node.outputs[0].default_value = value
                nt.links.new(node.outputs[0], bsdf.inputs[sock])
            bmp = nt.nodes.new("ShaderNodeBump")
            bmp.inputs["Strength"].default_value = bump
            bmp.inputs["Distance"].default_value = 0.002
            bw = nt.nodes.new("ShaderNodeRGBToBW")
            nt.links.new(img.outputs["Color"], bw.inputs["Color"])
            nt.links.new(bw.outputs["Val"], bmp.inputs["Height"])
            nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
            if emit > 0.0:
                self._named_math(nt, "MULTIPLY", out.outputs[0], emit, "EMIT_SRC", True)
            return mat
        self.emissive = self.emissive or emit > 0.0
        self.builders[kind] = build
        return kind

    def kind_index(self, kind):
        if kind not in self._index:
            self._index[kind] = len(self.materials)
            mat = self.builders[kind]()
            self._weather(mat, kind)
            self.materials.append(mat)
        return self._index[kind]

    def _weather(self, mat, kind):
        """Rubbed edges (wear) and settled dust, layered over whatever the kind already is."""
        nt = mat.node_tree
        links = nt.links

        def value(op, a, b, clamp=False):
            node = nt.nodes.new("ShaderNodeMath")
            node.operation = op
            node.use_clamp = clamp
            for sock, v in zip(node.inputs, (a, b)):
                if isinstance(v, (int, float)):
                    sock.default_value = v
                else:
                    links.new(v, sock)
            return node.outputs[0]

        def smoothstep(v, lo, hi):
            node = nt.nodes.new("ShaderNodeMapRange")
            node.interpolation_type = "SMOOTHSTEP"
            node.inputs["From Min"].default_value = lo
            node.inputs["From Max"].default_value = hi
            links.new(v, node.inputs["Value"])
            return node.outputs[0]

        def world_noise(scale, detail=5.0, stretch=(1.0, 1.0, 1.0)):
            geo = nt.nodes.new("ShaderNodeNewGeometry")
            node = nt.nodes.new("ShaderNodeTexNoise")
            node.inputs["Scale"].default_value = scale
            node.inputs["Detail"].default_value = detail
            squeeze = nt.nodes.new("ShaderNodeVectorMath")
            squeeze.operation = "MULTIPLY"
            squeeze.inputs[1].default_value = stretch
            links.new(geo.outputs["Position"], squeeze.inputs[0])
            links.new(squeeze.outputs[0], node.inputs["Vector"])
            return node.outputs["Fac"]

        def layer(mask, colour, rough, scale_base=None, metal=None):
            """albedo -> mix(albedo, colour, mask); rough (and metal) -> mix(rough, rough_value, mask)."""
            old = nt.nodes["ALBEDO_SRC"]
            old.name = "ALBEDO_UNDER"
            if scale_base is not None:
                boosted = nt.nodes.new("ShaderNodeVectorMath")
                boosted.operation = "MULTIPLY_ADD"
                links.new(old.outputs[0], boosted.inputs[0])
                boosted.inputs[1].default_value = (scale_base,) * 3
                boosted.inputs[2].default_value = colour
                target = boosted.outputs[0]
            else:
                rgb = nt.nodes.new("ShaderNodeCombineXYZ")
                for i in range(3):
                    rgb.inputs[i].default_value = colour[i]
                target = rgb.outputs[0]
            diff = nt.nodes.new("ShaderNodeVectorMath")
            diff.operation = "SUBTRACT"
            links.new(target, diff.inputs[0])
            links.new(old.outputs[0], diff.inputs[1])
            mix = nt.nodes.new("ShaderNodeVectorMath")
            mix.operation = "MULTIPLY_ADD"
            mix.name = "ALBEDO_SRC"
            links.new(diff.outputs[0], mix.inputs[0])
            links.new(mask, mix.inputs[1])
            links.new(old.outputs[0], mix.inputs[2])
            links.new(mix.outputs[0], nt.nodes["BSDF"].inputs["Base Color"])
            for source, target_value, socket in (("ROUGH", rough, "Roughness"), ("METAL", metal, "Metallic")):
                if target_value is None:
                    continue
                below = nt.nodes[f"{source}_SRC"]
                below.name = f"{source}_UNDER"
                out = value("ADD", value("MULTIPLY", value("SUBTRACT", target_value, below.outputs[0]), mask), below.outputs[0])
                out.node.name = f"{source}_SRC"
                links.new(out, nt.nodes["BSDF"].inputs[socket])

        if self.wear > 0.0 and (kind in (WOOD, IRON) or kind in self.wear_kinds):
            geo = nt.nodes.new("ShaderNodeNewGeometry")
            bev = nt.nodes.new("ShaderNodeBevel")
            bev.samples = 6
            bev.inputs["Radius"].default_value = 0.007
            dot = nt.nodes.new("ShaderNodeVectorMath")
            dot.operation = "DOT_PRODUCT"
            links.new(geo.outputs["True Normal"], dot.inputs[0])
            links.new(bev.outputs["Normal"], dot.inputs[1])
            edge = value("SUBTRACT", 1.0, dot.outputs["Value"])
            edge = smoothstep(edge, 0.015, 0.16)
            # the bevel node also reacts in corners where boards meet; those stay dark
            occ = nt.nodes.new("ShaderNodeAmbientOcclusion")
            occ.samples = 6
            occ.inputs["Distance"].default_value = 0.018
            edge = value("MULTIPLY", edge, smoothstep(occ.outputs["AO"], 0.70, 0.93))
            patchy = smoothstep(world_noise(9.0), 0.42, 0.66)
            mask = value("MULTIPLY", value("MULTIPLY", edge, patchy), self.wear, True)
            if kind in self.under:  # paint and enamel: rubbed through at the edges, chipped here and there
                chips = value("MULTIPLY", smoothstep(world_noise(17.0, 9.0, self.chips), 0.60, 0.62), smoothstep(world_noise(3.0), 0.40, 0.62))
                colour, rough, metal = self.under[kind]
                layer(value("MAXIMUM", smoothstep(mask, 0.25, 0.45), chips, True), colour, rough, metal=metal)
            elif kind == IRON:
                layer(mask, (0.05, 0.045, 0.04), 0.42, 1.6)
            else:
                layer(mask, (0.03, 0.022, 0.014), 0.72, 1.7)
        if self.dust > 0.0 and kind not in self.no_dust:
            geo = nt.nodes.new("ShaderNodeNewGeometry")
            sep = nt.nodes.new("ShaderNodeSeparateXYZ")
            links.new(geo.outputs["Normal"], sep.inputs["Vector"])
            up = smoothstep(sep.outputs["Z"], 0.35, 0.95)
            patchy = smoothstep(world_noise(14.0, 8.0), 0.30, 0.72)
            mask = value("MULTIPLY", value("MULTIPLY", up, patchy), self.dust, True)
            layer(mask, (0.20, 0.175, 0.14), 0.97)

    # ------------------------------------------------------------------ scene
    def _clear_scene(self):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        if os.environ.get("PROPKIT_CPU") == "1":
            scene.cycles.device = "CPU"
            print("PROPKIT using CPU")
            return
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            for kind in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
                try:
                    prefs.compute_device_type = kind
                    prefs.get_devices()
                    if any(d.type == kind for d in prefs.devices):
                        for d in prefs.devices:
                            d.use = d.type == kind
                        scene.cycles.device = "GPU"
                        print("PROPKIT using", kind)
                        break
                except TypeError:
                    continue
        except Exception as exc:  # CPU fallback is fine, just slower
            print("PROPKIT GPU setup failed:", exc)

    def _image(self, name, non_color=False):
        path = os.path.join(self.texture_dir, name)
        img = bpy.data.images.load(path, check_existing=True)
        if non_color:
            img.colorspace_settings.name = "Non-Color"
        return img

    def _tex_node(self, nodes, links, uvnode, name, non_color=False):
        node = nodes.new("ShaderNodeTexImage")
        node.image = self._image(name, non_color)
        links.new(uvnode.outputs["UV"], node.inputs["Vector"])
        return node

    def _base_material(self, name):
        mat = bpy.data.materials.new(name)
        try:
            mat.use_nodes = True
        except Exception:
            pass
        nt = mat.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        out.name = "OUT"
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.name = "BSDF"
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        uv = nt.nodes.new("ShaderNodeUVMap")
        uv.uv_map = "tile"
        tint = nt.nodes.new("ShaderNodeAttribute")
        tint.attribute_name = "tint"
        return mat, nt, bsdf, uv, tint

    def _named_math(self, nt, op, a, b, name, as_vector=False):
        node = nt.nodes.new("ShaderNodeVectorMath" if as_vector else "ShaderNodeMath")
        node.operation = op
        node.name = name
        if isinstance(a, (int, float)):
            node.inputs[0].default_value = a if not as_vector else (a, a, a)
        else:
            nt.links.new(a, node.inputs[0])
        if isinstance(b, (int, float, tuple)):
            node.inputs[1].default_value = b if as_vector and isinstance(b, tuple) else (b if not as_vector else (b, b, b))
        else:
            nt.links.new(b, node.inputs[1])
        return node

    def _wood_material(self):
        mat, nt, bsdf, uv, tint = self._base_material("Wood")
        col = self._tex_node(nt.nodes, nt.links, uv, f"{self.wood_set}_diff_2k.jpg")
        nor = self._tex_node(nt.nodes, nt.links, uv, f"{self.wood_set}_nor_gl_2k.jpg", True)
        arm = self._tex_node(nt.nodes, nt.links, uv, f"{self.wood_set}_arm_2k.jpg", True)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(arm.outputs["Color"], sep.inputs["Color"])
        # albedo = texture * per-board tint * prop tint
        a = self._named_math(nt, "MULTIPLY", col.outputs["Color"], tint.outputs["Color"], "tinted", True)
        t = self.wood_tint
        b = self._named_math(nt, "MULTIPLY", a.outputs[0], (t[0] * self.wood_dark, t[1] * self.wood_dark, t[2] * self.wood_dark), "ALBEDO_SRC", True)
        nt.links.new(b.outputs[0], bsdf.inputs["Base Color"])
        r = self._named_math(nt, "MULTIPLY_ADD", sep.outputs["Green"], 0.9, "ROUGH_SRC")
        r.inputs[2].default_value = 0.08
        nt.links.new(r.outputs[0], bsdf.inputs["Roughness"])
        m = nt.nodes.new("ShaderNodeValue")
        m.name = "METAL_SRC"
        m.outputs[0].default_value = 0.0
        nt.links.new(m.outputs[0], bsdf.inputs["Metallic"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = "tile"
        nm.inputs["Strength"].default_value = 1.2
        nt.links.new(nor.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        return mat

    def _iron_material(self):
        mat, nt, bsdf, uv, tint = self._base_material("Iron")
        col = self._tex_node(nt.nodes, nt.links, uv, "rusty_metal_02_diff_2k.jpg")
        nor = self._tex_node(nt.nodes, nt.links, uv, "rusty_metal_02_nor_gl_2k.jpg", True)
        arm = self._tex_node(nt.nodes, nt.links, uv, "rusty_metal_02_arm_2k.jpg", True)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(arm.outputs["Color"], sep.inputs["Color"])
        # rust mask: where the texture is orange (red >> blue)
        rgb = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(col.outputs["Color"], rgb.inputs["Color"])
        diff = self._named_math(nt, "SUBTRACT", rgb.outputs["Red"], rgb.outputs["Blue"], "rb")
        mask = self._named_math(nt, "MULTIPLY", diff.outputs[0], 2.2, "mask")
        mask.use_clamp = True
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MIX"
        nt.links.new(mask.outputs[0], mix.inputs[0])
        mix.inputs[6].default_value = (0.035, 0.033, 0.032, 1.0)   # blackened iron
        rust = self._named_math(nt, "MULTIPLY", col.outputs["Color"], (0.26, 0.14, 0.075), "rust", True)
        nt.links.new(rust.outputs[0], mix.inputs[7])
        out = self._named_math(nt, "MULTIPLY", mix.outputs[2], tint.outputs["Color"], "ALBEDO_SRC", True)
        nt.links.new(out.outputs[0], bsdf.inputs["Base Color"])
        rough = nt.nodes.new("ShaderNodeMapRange")
        rough.name = "ROUGH_SRC"
        nt.links.new(mask.outputs[0], rough.inputs["Value"])
        rough.inputs["To Min"].default_value = 0.55
        rough.inputs["To Max"].default_value = 0.92
        nt.links.new(rough.outputs[0], bsdf.inputs["Roughness"])
        metal = nt.nodes.new("ShaderNodeMapRange")
        metal.name = "METAL_SRC"
        nt.links.new(mask.outputs[0], metal.inputs["Value"])
        metal.inputs["To Min"].default_value = 0.75
        metal.inputs["To Max"].default_value = 0.15
        nt.links.new(metal.outputs[0], bsdf.inputs["Metallic"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = "tile"
        nm.inputs["Strength"].default_value = 0.8
        nt.links.new(nor.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        return mat


    def _textured_material(self, name, tset, tint, nstrength=1.0):
        mat, nt, bsdf, uv, tintn = self._base_material(name)
        col = self._tex_node(nt.nodes, nt.links, uv, f"{tset}_diff_2k.jpg")
        nor = self._tex_node(nt.nodes, nt.links, uv, f"{tset}_nor_gl_2k.jpg", True)
        arm = self._tex_node(nt.nodes, nt.links, uv, f"{tset}_arm_2k.jpg", True)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(arm.outputs["Color"], sep.inputs["Color"])
        a = self._named_math(nt, "MULTIPLY", col.outputs["Color"], tintn.outputs["Color"], "tinted", True)
        b = self._named_math(nt, "MULTIPLY", a.outputs[0], tuple(tint), "ALBEDO_SRC", True)
        nt.links.new(b.outputs[0], bsdf.inputs["Base Color"])
        r = self._named_math(nt, "MULTIPLY_ADD", sep.outputs["Green"], 0.9, "ROUGH_SRC")
        r.inputs[2].default_value = 0.1
        nt.links.new(r.outputs[0], bsdf.inputs["Roughness"])
        m = nt.nodes.new("ShaderNodeValue")
        m.name = "METAL_SRC"
        m.outputs[0].default_value = 0.0
        nt.links.new(m.outputs[0], bsdf.inputs["Metallic"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = "tile"
        nm.inputs["Strength"].default_value = nstrength
        nt.links.new(nor.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        return mat

    def _procedural(self, name, c0, c1, scale, rough, bump=0.3, stripes=None):
        """Noise-mixed two-colour material; optional twisted stripes (rope)."""
        mat, nt, bsdf, uv, tintn = self._base_material(name)
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = scale
        noise.inputs["Detail"].default_value = 8.0
        nt.links.new(uv.outputs["UV"], noise.inputs["Vector"])
        fac = noise.outputs["Fac"]
        if stripes:
            wave = nt.nodes.new("ShaderNodeTexWave")
            wave.wave_type = "BANDS"
            wave.bands_direction = "DIAGONAL"
            wave.inputs["Scale"].default_value = stripes
            wave.inputs["Distortion"].default_value = 1.5
            nt.links.new(uv.outputs["UV"], wave.inputs["Vector"])
            mixf = self._named_math(nt, "MULTIPLY", wave.outputs["Fac"], noise.outputs["Fac"], "wavefac")
            fac = mixf.outputs[0]
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.3
        ramp.color_ramp.elements[0].color = (*c0, 1.0)
        ramp.color_ramp.elements[1].position = 0.75
        ramp.color_ramp.elements[1].color = (*c1, 1.0)
        nt.links.new(fac, ramp.inputs["Fac"])
        out = self._named_math(nt, "MULTIPLY", ramp.outputs["Color"], tintn.outputs["Color"], "ALBEDO_SRC", True)
        nt.links.new(out.outputs[0], bsdf.inputs["Base Color"])
        r = nt.nodes.new("ShaderNodeValue")
        r.name = "ROUGH_SRC"
        r.outputs[0].default_value = rough
        nt.links.new(r.outputs[0], bsdf.inputs["Roughness"])
        m = nt.nodes.new("ShaderNodeValue")
        m.name = "METAL_SRC"
        m.outputs[0].default_value = 0.0
        nt.links.new(m.outputs[0], bsdf.inputs["Metallic"])
        bmp = nt.nodes.new("ShaderNodeBump")
        bmp.inputs["Strength"].default_value = bump
        nt.links.new(fac, bmp.inputs["Height"])
        nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
        return mat

    def _bone_material(self):
        return self._procedural("Bone", (0.2, 0.17, 0.12), (0.52, 0.46, 0.35), 18.0, 0.62, 0.25)

    def _rope_material(self):
        return self._procedural("Rope", (0.22, 0.17, 0.11), (0.48, 0.39, 0.26), 30.0, 0.9, 0.6, stripes=60.0)

    def _dark_material(self):
        return self._procedural("Dark", (0.012, 0.011, 0.01), (0.03, 0.028, 0.025), 6.0, 0.85, 0.8)

    # ------------------------------------------------------------------ geometry
    def new_part(self, name):
        return Part(name)

    def _box(self, bm, sx, sy, sz):
        res = bmesh.ops.create_cube(bm, size=1.0)
        verts = res["verts"]
        for v in verts:
            v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz))
        return verts

    def _tint(self, kind):
        rng = self.rng
        if kind == WOOD:
            k = rng.uniform(0.72, 1.12)
            return (k * rng.uniform(0.96, 1.06), k, k * rng.uniform(0.88, 1.0), 1.0)
        if kind == STONE:
            k = rng.uniform(0.7, 1.1)
            return (k * rng.uniform(0.95, 1.05), k, k * rng.uniform(0.9, 1.02), 1.0)
        k = rng.uniform(0.8, 1.1)
        return (k, k, k, 1.0)

    def _add_local(self, part, tmp, matrix, kind, uv_fn):
        """Copy temp bmesh `tmp` (local space) into part with UVs, tint and material.
        `kind` is a material kind or a function(face) -> kind."""
        tints = {}
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        vmap = {}
        for v in tmp.verts:
            vmap[v] = part.bm.verts.new(matrix @ v.co)
        for f in tmp.faces:
            n = f.normal.copy()
            k = kind(f) if callable(kind) else kind
            if k not in tints:
                tints[k] = self._tint(k)
            try:
                nf = part.bm.faces.new([vmap[v] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = self.kind_index(k)
            nf.smooth = f.smooth
            nf[part.texel] = self.texel
            nf[part.soft] = int(self.soft)
            for loop, src in zip(nf.loops, f.loops):
                loop[part.uv].uv = uv_fn(src.vert.co, n)
                loop[part.tint] = tints[k]
        tmp.free()

    def _add_faces(self, part, tmp, matrix, kind, uv_face_fn, tint_fn=None, base_tint=None, recalc=True, texel_fn=None, flat_fn=None):
        """Like _add_local but UVs come per face (no smeared seams on round things) and
        tint_fn(vertex co) can paint a gradient. recalc=False keeps the winding (open sheets).
        flat_fn(face) -> its corners on the unrolled shape in metres, or None."""
        if recalc:
            bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        tints = {}
        vmap = {v: part.bm.verts.new(matrix @ v.co) for v in tmp.verts}
        for f in tmp.faces:
            k = kind(f) if callable(kind) else kind
            if k not in tints:
                tints[k] = base_tint or self._tint(k)
            try:
                nf = part.bm.faces.new([vmap[v] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = k if isinstance(k, int) else self.kind_index(k)
            nf.smooth = True
            nf[part.texel] = self.texel * (texel_fn(f) if texel_fn else 1.0)
            nf[part.soft] = int(self.soft)
            unrolled = flat_fn(f) if flat_fn and self.weighted else None
            if unrolled:
                nf[part.strip] = 1
                for loop, uv in zip(nf.loops, unrolled):
                    loop[part.flat].uv = uv
            for loop, src, uv in zip(nf.loops, f.loops, uv_face_fn(f)):
                loop[part.uv].uv = uv
                t = tints[k]
                if tint_fn:
                    g = tint_fn(src.vert.co)
                    g = (g, g, g) if isinstance(g, (int, float)) else g
                    t = (t[0] * g[0], t[1] * g[1], t[2] * g[2], 1.0)
                loop[part.tint] = t
        tmp.free()

    def wood_frame(self):
        """A fresh piece of timber: returns uv(across, along) in metres, whichever wood set is on."""
        if self.wood_tiles:
            k, u0, v0 = self.wood_tiles, self.rng.random(), self.rng.random()
            return lambda across, along: (u0 + along * k, v0 + across * k)
        col, v0 = self.rng.choice(PLANK_COLUMNS), self.rng.random()
        return lambda across, along: (col + across * 0.45, v0 + along * 0.45)

    def plank(self, part, L, W, T, matrix, bevel=0.005, rng_jitter=True, end_tint=True):
        """Board: local x = length L, y = width W, z = thickness T (centered)."""
        rng = self.rng
        tmp = bmesh.new()
        self._box(tmp, L, W, T)
        bev = min(bevel, T * 0.3, W * 0.2)
        bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=bev, segments=2, profile=0.5, affect="EDGES")
        col = rng.choice(PLANK_COLUMNS) + rng.uniform(-0.006, 0.006)
        flip = rng.choice((-1.0, 1.0))
        scale = PLANK_SPAN / max(W, 0.06)
        v0 = rng.random()

        def uv_fn(p, n):
            ax = max(range(3), key=lambda i: abs(n[i]))
            if ax == 2:      # broad face
                u = col + flip * p.y / max(W, 0.06) * PLANK_SPAN
                v = v0 + p.x * scale
            elif ax == 1:    # narrow edge
                u = col + p.z * scale
                v = v0 + p.x * scale
            else:            # end grain
                u = col + p.y * scale
                v = v0 + 0.37 + p.z * scale
            return (u, v)

        if self.wood_tiles:
            k, u0, w0 = self.wood_tiles, rng.random(), rng.random()

            def uv_fn(p, n):
                ax = max(range(3), key=lambda i: abs(n[i]))
                if ax == 2:
                    return (u0 + p.x * k, w0 + flip * p.y * k)
                if ax == 1:
                    return (u0 + p.x * k, w0 + 0.31 + p.z * k)
                return (u0 + 0.37 + p.z * k * 0.6, w0 + p.y * k * 1.6)

        m = jitter(matrix, rng) if rng_jitter else matrix
        self._add_local(part, tmp, m, WOOD, uv_fn)

    def iron(self, part, L, W, T, matrix, bevel=0.0025):
        rng = self.rng
        tmp = bmesh.new()
        self._box(tmp, L, W, T)
        bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=min(bevel, T * 0.4), segments=1, affect="EDGES")
        u0, v0 = rng.random(), rng.random()

        def uv_fn(p, n):
            ax = max(range(3), key=lambda i: abs(n[i]))
            a, b = [(1, 2), (0, 2), (0, 1)][ax]
            return (u0 + p[a] * 0.7, v0 + p[b] * 0.7)

        self._add_local(part, tmp, matrix, IRON, uv_fn)

    def iron_mesh(self, part, tmp, matrix):
        """Arbitrary iron bmesh in local space, box-projected UVs."""
        u0, v0 = self.rng.random(), self.rng.random()

        def uv_fn(p, n):
            ax = max(range(3), key=lambda i: abs(n[i]))
            a, b = [(1, 2), (0, 2), (0, 1)][ax]
            return (u0 + p[a] * 0.7, v0 + p[b] * 0.7)

        self._add_local(part, tmp, matrix, IRON, uv_fn)

    def wood_mesh(self, part, tmp, matrix, grain_axis=0):
        """Arbitrary wood bmesh (e.g. a lid end cap), grain along local axis."""
        col = self.rng.choice(PLANK_COLUMNS)
        v0 = self.rng.random()

        def uv_fn(p, n):
            ax = max(range(3), key=lambda i: abs(n[i]))
            others = [i for i in range(3) if i != ax]
            g = grain_axis if grain_axis in others else others[0]
            c = [i for i in others if i != g][0]
            if self.wood_tiles:
                return (v0 + p[g] * self.wood_tiles, col + p[c] * self.wood_tiles)
            return (col + p[c] * 0.45, v0 + p[g] * 0.45)

        self._add_local(part, tmp, matrix, WOOD, uv_fn)

    def nail(self, part, pos, normal, radius=0.008):
        tmp = bmesh.new()
        bmesh.ops.create_uvsphere(tmp, u_segments=8, v_segments=4, radius=radius)
        for v in list(tmp.verts):
            if v.co.z < -1e-5:
                v.co.z = 0.0
            v.co.z *= 0.45
        bmesh.ops.remove_doubles(tmp, verts=tmp.verts, dist=1e-6)
        n = Vector(normal).normalized()
        helper = Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))
        x = helper.cross(n).normalized()
        y = n.cross(x)
        m = Matrix(((x.x, y.x, n.x, pos[0]), (x.y, y.y, n.y, pos[1]), (x.z, y.z, n.z, pos[2]), (0, 0, 0, 1)))
        if self.weighted:
            u, v = self.rng.random(), self.rng.random()
            bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
            self._add_faces(part, tmp, m, IRON, lambda f: [(u + l.vert.co.x * 0.7, v + l.vert.co.y * 0.7) for l in f.loops],
                            recalc=False, flat_fn=lambda f: [(l.vert.co.x, l.vert.co.y) for l in f.loops])
            return
        self.iron_mesh(part, tmp, m)

    def band(self, part, points, normals, width, thickness, x_axis=Vector((1, 0, 0))):
        """Iron strap following a polyline. points/normals in godot space; band spans
        +-width/2 along x_axis and grows `thickness` along the normals."""
        tmp = bmesh.new()
        rows = []
        for p, n in zip(points, normals):
            p, n = Vector(p), Vector(n).normalized()
            row = []
            for s in (-0.5, 0.5):
                for t in (0.0, 1.0):
                    row.append(tmp.verts.new(p + x_axis * (s * width) + n * (t * thickness)))
            rows.append(row)  # order: (-,in) (-,out) (+,in) (+,out)
        ring = [0, 1, 3, 2]
        for a, b in zip(rows, rows[1:]):
            for i in range(4):
                i0, i1 = ring[i], ring[(i + 1) % 4]
                tmp.faces.new((a[i0], a[i1], b[i1], b[i0]))
        tmp.faces.new([rows[0][i] for i in reversed(ring)])
        tmp.faces.new([rows[-1][i] for i in ring])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        self.iron_mesh(part, tmp, Matrix.Identity(4))


    # ------------------------------------------------------------------ organic shapes
    def _noise3(self, p, freq, seed):
        from mathutils import noise
        return noise.noise(p * freq + Vector((seed, seed * 1.7, seed * 2.3)))

    def stone(self, part, size, matrix, round_=0.35, rough=0.08, subdiv=3):
        """Rounded irregular block (local centred box of `size`), stone material."""
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=2.0)
        bmesh.ops.subdivide_edges(tmp, edges=tmp.edges, cuts=subdiv, use_grid_fill=True)
        seed = self.rng.random() * 100
        sx, sy, sz = size
        for v in tmp.verts:
            c = v.co.copy()
            sph = c.normalized()
            # blend cube -> sphere for rounded corners
            c = c.lerp(sph * 1.25, round_)
            c.x = max(-1.0, min(1.0, c.x))
            c.y = max(-1.0, min(1.0, c.y))
            c.z = max(-1.0, min(1.0, c.z))
            n = self._noise3(v.co, 1.3, seed) * rough + self._noise3(v.co, 3.1, seed + 5) * rough * 0.35
            c = c + sph * n
            v.co = Vector((c.x * sx / 2, c.y * sy / 2, c.z * sz / 2))
        for f in tmp.faces:
            f.smooth = True
        u0, v0 = self.rng.random(), self.rng.random()

        def uv_fn(p, n):
            ax = max(range(3), key=lambda i: abs(n[i]))
            a, b = [(1, 2), (0, 2), (0, 1)][ax]
            return (u0 + p[a] * 1.7, v0 + p[b] * 1.7)

        self._add_local(part, tmp, jitter(matrix, self.rng, 5.0, 0.0), STONE, uv_fn)

    def log(self, part, length, radius, matrix, segments=12, bark=True, hewn=0, top="flat", taper=0.92, wobble=0.12):
        """Round post/log along local x from 0 to length. Ends are end grain.
        hewn: number of flat axe faces (0 = round). top: 'flat' | 'point' | 'rot'."""
        tmp = bmesh.new()
        rings = max(4, int(length / 0.12))
        seed = self.rng.random() * 100
        verts = []
        for i in range(rings + 1):
            t = i / rings
            x = t * length
            r_t = radius * (1.0 - (1.0 - taper) * t)
            row = []
            for j in range(segments):
                a = 2 * math.pi * j / segments
                rr = r_t * (1.0 + wobble * 0.5 * self._noise3(Vector((x * 1.5, math.cos(a), math.sin(a))), 1.6, seed))
                if hewn:
                    k = 2 * math.pi / hewn
                    da = (a % k) - k / 2
                    rr = min(rr, r_t * 0.9 / max(0.2, math.cos(da)))
                row.append(tmp.verts.new((x, rr * math.cos(a), rr * math.sin(a))))
            verts.append(row)
        for i in range(rings):
            for j in range(segments):
                f = tmp.faces.new((verts[i][j], verts[i][(j + 1) % segments], verts[i + 1][(j + 1) % segments], verts[i + 1][j]))
                f.smooth = True
        cap0 = tmp.faces.new(list(reversed(verts[0])))
        if top == "flat":
            tmp.faces.new(verts[-1])
        else:
            tip_len = radius * (1.4 if top == "point" else 0.6)
            tip = tmp.verts.new((length + tip_len, self.rng.uniform(-0.3, 0.3) * radius, self.rng.uniform(-0.3, 0.3) * radius))
            for j in range(segments):
                tmp.faces.new((verts[-1][j], verts[-1][(j + 1) % segments], tip))
            if top == "rot":
                for j, v in enumerate(verts[-1]):
                    v.co.x += self.rng.uniform(-0.6, 0.25) * radius
        col = self.rng.choice(PLANK_COLUMNS)
        v0 = self.rng.random()
        circ = 2 * math.pi * radius

        def uv_fn(p, n):
            if abs(n.x) > 0.75:
                return (col + p.y * 0.4, v0 + p.z * 0.4)
            a = math.atan2(p.z, p.y) / (2 * math.pi)
            return (u0b + a * circ * 0.8, v0 + p.x * 0.8)

        u0b = self.rng.random()

        def kind(f):
            if abs(f.normal.x) > 0.75 or (top != "flat" and f.calc_center_median().x > length):
                return WOOD
            return BARK if bark else WOOD

        self._add_local(part, tmp, matrix, kind, uv_fn)

    def tube(self, part, points, radius, kind=ROPE, segments=8, radii=None, close_ends=True):
        """Tube along a polyline (godot space). For solids of revolution use lathe()."""
        tmp = bmesh.new()
        pts = [Vector(p) for p in points]
        for i in range(len(pts)):
            if (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).length < 1e-7:
                raise ValueError(f"tube(): points around index {i} coincide, the tube would collapse")
        rows = []
        prev_side = None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            helper = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            side = prev_side if prev_side is not None else t.cross(helper).normalized()
            side = (side - t * side.dot(t)).normalized()
            prev_side = side
            up = t.cross(side)
            r = radii[i] if radii else radius
            rows.append([tmp.verts.new(p + (side * math.cos(2 * math.pi * j / segments) + up * math.sin(2 * math.pi * j / segments)) * r) for j in range(segments)])
        for a, b in zip(rows, rows[1:]):
            for j in range(segments):
                f = tmp.faces.new((a[j], a[(j + 1) % segments], b[(j + 1) % segments], b[j]))
                f.smooth = True
        if close_ends:
            tmp.faces.new(list(reversed(rows[0])))
            tmp.faces.new(rows[-1])
        lengths = [0.0]
        for a, b in zip(pts, pts[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        if self.weighted:
            mean = sum(radii) / len(radii) if radii else radius
            at = {v: (i, j) for i, row in enumerate(rows) for j, v in enumerate(row)}

            def corners(f, across, along):
                ij = [at[l.vert] for l in f.loops]
                last = max(j for _, j in ij) == segments - 1 and min(j for _, j in ij) == 0
                return [((segments if last and j == 0 else j) / segments * across, lengths[i] * along) for i, j in ij]

            wall = lambda f: len({at[v][0] for v in f.verts}) == 2
            self._add_faces(part, tmp, Matrix.Identity(4), kind, lambda f: corners(f, 8 * math.pi * radius, 4), recalc=False,
                            flat_fn=lambda f: corners(f, 2 * math.pi * mean, 1) if wall(f) else None)
            return
        lookup = {}
        for i, row in enumerate(rows):
            for j, v in enumerate(row):
                lookup[tuple(round(c, 6) for c in v.co)] = (j / segments * 2 * math.pi * radius * 4, lengths[i] * 4)

        def uv_fn(p, n):
            return lookup.get(tuple(round(c, 6) for c in p), (0.0, 0.0))

        self._add_local(part, tmp, Matrix.Identity(4), kind, uv_fn)

    def lathe(self, part, base, profile, kind, segments=24, matrix=None, uv=1.0, tint_fn=None, arc=None,
              uv01=False, tint=None, warp=None, turned=False, cap=False):
        """Solid of revolution about local +Y. profile = [(radius, height), ...] from the bottom up.
        Points with radius ~0 become a single pole vertex, so flat bottoms and tops stay flat.
        kind: one kind, or a list with one kind per profile step (an int = finish_extra material).
        arc=(a0, a1): only that part of the turn (0 = +x, pi/2 = +z), left open (labels).
        uv01: True or (u0, v0, u1, v1): UVs fill that rectangle instead of following the real size.
        warp(angle, step, r, h) -> (r, h): drips, flutes and other uneven shapes.
        turned=True: wood cut from one board, so the grain runs straight along local x.
        cap=True: a shallow head (nail, button) that is unwrapped in one piece, seen from above."""
        tmp = bmesh.new()
        a0, a1 = arc or (0.0, 2 * math.pi)
        closed = arc is None
        cols = segments if closed else segments + 1
        rows = []
        for i, (r, h) in enumerate(profile):
            if r < 1e-5:
                rows.append([tmp.verts.new((0.0, h, 0.0))])
                continue
            row = []
            for j in range(cols):
                a = a0 + (a1 - a0) * j / segments
                rr, hh = warp(a, i, r, h) if warp else (r, h)
                row.append(tmp.verts.new((rr * math.cos(a), hh, rr * math.sin(a))))
            rows.append(row)
        arcl = [0.0]
        for (r0, h0), (r1, h1) in zip(profile, profile[1:]):
            arcl.append(arcl[-1] + math.hypot(r1 - r0, h1 - h0))
        rmax = max(r for r, h in profile)
        uoff, voff = (0.0, 0.0) if uv01 else (self.rng.random(), self.rng.random())
        rect = (0.0, 0.0, 1.0, 1.0) if uv01 is True else uv01
        info = {}
        for i in range(len(rows) - 1):
            lo, hi = rows[i], rows[i + 1]
            if len(lo) == 1 and len(hi) == 1:
                continue
            for j in range(segments):
                k = (j + 1) % segments if closed else j + 1
                if len(lo) == 1:
                    vs, us, ws = (lo[0], hi[j], hi[k]), (j + 0.5, j, j + 1), (i, i + 1, i + 1)
                elif len(hi) == 1:
                    vs, us, ws = (lo[j], hi[0], lo[k]), (j, j + 0.5, j + 1), (i, i + 1, i)
                else:
                    vs, us, ws = (lo[j], hi[j], hi[k], lo[k]), (j, j, j + 1, j + 1), (i, i + 1, i + 1, i)
                f = tmp.faces.new(vs)
                info[f] = (i, {v: (u, w) for v, u, w in zip(vs, us, ws)})

        def face_kind(f):
            return kind[info[f][0]] if isinstance(kind, (list, tuple)) else kind

        grain = self.wood_frame() if turned else None

        def uv_face(f):
            out = []
            for loop in f.loops:
                u, w = info[f][1][loop.vert]
                if turned:
                    co = loop.vert.co
                    out.append(grain(co.z + 0.6 * co.y, co.x))
                elif uv01:
                    out.append((rect[0] + (rect[2] - rect[0]) * u / segments, rect[1] + (rect[3] - rect[1]) * arcl[w] / arcl[-1]))
                else:
                    out.append((uoff + u / segments * (a1 - a0) * rmax * uv, voff + arcl[w] * uv))
            return out

        steps = [(abs(h1 - h0) >= abs(r1 - r0) and min(r0, r1) > 0.4 * rmax, (r0 + r1) / 2) for (r0, h0), (r1, h1) in zip(profile, profile[1:])]
        walls = [r for steep, r in steps if steep]
        turn = (a1 - a0) / segments * (sum(walls) / len(walls) if walls else 0.0)

        def unroll(f):
            i, at = info[f]
            if cap:
                return [(l.vert.co.x, l.vert.co.z) for l in f.loops]
            return [(at[l.vert][0] * turn, arcl[at[l.vert][1]]) for l in f.loops] if steps[i][0] else None

        m = Matrix.Translation(Vector(base)) @ (matrix or Matrix.Identity(4))
        self._add_faces(part, tmp, m, face_kind, uv_face, tint_fn, tint, recalc=False, flat_fn=unroll)

    @staticmethod
    def smooth_profile(points, steps=4):
        """Catmull-Rom through (radius, height) points. A point given as (r, h, True) is a
        hard corner; a point with radius 0 is always one."""
        pts = [(p[0], p[1], len(p) > 2 and bool(p[2]) or p[0] < 1e-5) for p in points]
        out = [pts[0][:2]]
        for i in range(len(pts) - 1):
            p1, p2 = pts[i], pts[i + 1]
            p0 = pts[i - 1] if i > 0 and not p1[2] else p1
            p3 = pts[i + 2] if i + 2 < len(pts) and not p2[2] else p2
            n = 1 if (p1[2] and p2[2]) else steps
            for s_ in range(1, n + 1):
                t = s_ / n
                q = []
                for c in (0, 1):
                    a, b, d, e = p0[c], p1[c], p2[c], p3[c]
                    q.append(0.5 * (2 * b + (d - a) * t + (2 * a - 5 * b + 4 * d - e) * t * t + (3 * b - a - 3 * d + e) * t ** 3))
                out.append((max(q[0], 0.0), q[1]))
        return out

    def ring_points(self, centre, radius, axis_u, axis_v, count, start=0.0, end=2 * math.pi):
        c, u, v = Vector(centre), Vector(axis_u), Vector(axis_v)
        return [c + (u * math.cos(start + (end - start) * i / count) + v * math.sin(start + (end - start) * i / count)) * radius for i in range(count + 1)]

    def finish_extra(self, part, materials, origin=(0.0, 0.0, 0.0)):
        """A part with its own simple materials (glass, flames): exported with the prop, never
        baked. Its geometry was added with integer kinds = index into `materials`."""
        obj = self.finish_part(part, origin)
        index = [poly.material_index for poly in obj.data.polygons]
        obj.data.materials.clear()
        for mat in materials:
            obj.data.materials.append(mat)
        obj.data.polygons.foreach_set("material_index", index)
        for layer in ("tint", "texel", "soft", "strip", "flat"):
            if layer in obj.data.attributes:
                obj.data.attributes.remove(obj.data.attributes[layer])
        return obj

    @staticmethod
    def simple_material(name, colour, alpha=1.0, rough=0.5, metal=0.0, emission=None, strength=1.0):
        mat = bpy.data.materials.new(name)
        try:
            mat.use_nodes = True
        except Exception:
            pass
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Alpha"].default_value = alpha
        if emission:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = strength
        if alpha < 1.0:
            mat.surface_render_method = "BLENDED"
            mat.use_backface_culling = True
        return mat

    def finish_part(self, part, origin=(0.0, 0.0, 0.0)):
        bm = part.bm
        if not self.weighted:  # newer props wind every piece correctly when it is added
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        # move so that `origin` (godot space) becomes the object origin
        bm.transform(Matrix.Translation(-Vector(origin)))
        mesh = bpy.data.meshes.new(part.name)
        bm.to_mesh(mesh)
        bm.free()
        # drop the stray default uv layer from_mesh may have created
        for layer in list(mesh.uv_layers):
            if layer.name not in ("tile", "flat"):
                mesh.uv_layers.remove(layer)
        mesh.transform(GODOT_TO_BLENDER)
        for mat in self.materials:
            mesh.materials.append(mat)
        for poly in mesh.polygons:
            poly.use_smooth = False
        obj = bpy.data.objects.new(part.name, mesh)
        o = Vector(origin)
        obj.location = GODOT_TO_BLENDER @ o
        bpy.context.scene.collection.objects.link(obj)
        if self.weighted:
            mesh.shade_smooth()
            mesh.set_sharp_from_angle(angle=math.radians(42.0))
            soft = mesh.attributes.get("soft")
            sharp = mesh.attributes.get("sharp_edge")
            if soft and sharp and any(d.value for d in soft.data):
                uses = [[] for _ in mesh.edges]
                for poly in mesh.polygons:
                    for li in poly.loop_indices:
                        uses[mesh.loops[li].edge_index].append(poly.index)
                for ei, polys in enumerate(uses):
                    if polys and all(soft.data[i].value for i in polys):
                        sharp.data[ei].value = False
            mod = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
            mod.keep_sharp = True
            mod.weight = 60
        return obj

    @staticmethod
    def _islands(bm, uvl):
        """Faces grouped by connected UVs."""
        bm.faces.ensure_lookup_table()
        parent = list(range(len(bm.faces)))

        def find(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i

        for e in bm.edges:
            if len(e.link_loops) != 2:
                continue
            a, b = e.link_loops
            if a.face.material_index != b.face.material_index:
                continue
            pairs = ((a, b.link_loop_next), (a.link_loop_next, b)) if a.vert is not b.vert else ((a, b), (a.link_loop_next, b.link_loop_next))
            if all((x[uvl].uv - y[uvl].uv).length < 1e-6 for x, y in pairs):
                parent[find(a.face.index)] = find(b.face.index)
        islands = {}
        for f in bm.faces:
            islands.setdefault(find(f.index), []).append(f)
        return list(islands.values())

    def _on_tone(self, material_index):
        """True for faces whose material goes on the tone sheet instead of the main one."""
        return self.tone_size > 0 and material_index == self._index.get(WOOD)

    def _scale_islands(self, objs, even):
        """Give each UV island the texture density its faces asked for (kit.texel).
        even=True: unroll tubes and round walls into strips, size every island by its real
        area, and cut strips that would be longer than the sheet."""
        meshes = []
        total = {False: 0.0, True: 0.0}
        for o in objs:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            meshes.append((o, bm))
            texel = bm.faces.layers.float["texel"]
            for f in bm.faces:
                total[self._on_tone(f.material_index)] += f.calc_area() * f[texel] ** 2
        # metres of strip that fit across each sheet
        longest = {sheet: 0.90 * math.sqrt(t / 0.55) for sheet, t in total.items()}
        for o, bm in meshes:
            texel = bm.faces.layers.float["texel"]
            uvl = bm.loops.layers.uv["bake"]
            if even:
                flat, strip = bm.loops.layers.uv["flat"], bm.faces.layers.int["strip"]
                for f in bm.faces:
                    if f[strip]:
                        for l in f.loops:
                            l[uvl].uv = l[flat].uv
                for faces in self._islands(bm, uvl):
                    if not faces[0][strip]:
                        continue
                    limit = longest[self._on_tone(faces[0].material_index)]
                    k = sum(f[texel] * f.calc_area() for f in faces) / max(sum(f.calc_area() for f in faces), 1e-12)
                    for axis in (0, 1):
                        at = {f: sum(l[uvl].uv[axis] for l in f.loops) / len(f.loops) for f in faces}
                        lo, hi = (pick(l[uvl].uv[axis] for f in faces for l in f.loops) for pick in (min, max))
                        parts = math.ceil((hi - lo) * k / limit)
                        if parts > 1:
                            for f in faces:
                                shift = 10.0 * min(parts - 1, int((at[f] - lo) / (hi - lo) * parts))
                                for l in f.loops:
                                    l[uvl].uv[axis] += shift
            for faces in self._islands(bm, uvl):
                area = [max(f.calc_area(), 1e-12) for f in faces]
                k = sum(f[texel] * a for f, a in zip(faces, area)) / sum(area)
                loops = [l for f in faces for l in f.loops]
                if even:
                    drawn = 0.0
                    for f in faces:
                        q = [l[uvl].uv for l in f.loops]
                        drawn += abs(sum(a.x * b.y - a.y * b.x for a, b in zip(q, q[1:] + q[:1]))) / 2
                    k *= 10.0 * math.sqrt(sum(area) / drawn) if drawn > 1e-14 else 1.0
                if abs(k - 1.0) < 1e-4:
                    continue
                mid = sum((l[uvl].uv for l in loops), Vector((0.0, 0.0))) / len(loops)
                for l in loops:
                    l[uvl].uv = mid + (l[uvl].uv - mid) * k
            bm.to_mesh(o.data)
            bm.free()

    def _shrink_hidden(self, objs, reach=0.03, buried_keep=0.12, unseen_keep=0.30):
        """Spend the texture on what a player can see. Faces buried in joints get almost none,
        faces no point in self.viewers can see get a little. Each object is judged on its own,
        so what a closed door hides still counts as visible."""
        from mathutils.bvhtree import BVHTree
        rays = []
        for k in range(14):
            z = 0.12 + 0.86 * (k + 0.5) / 14
            a = k * 2.399963
            r = math.sqrt(1 - z * z)
            rays.append((r * math.cos(a), r * math.sin(a), z))
        eyes = [GODOT_TO_BLENDER @ Vector(v) for v in self.viewers]
        for o in objs:
            m = Matrix.Translation(o.location)
            verts = [m @ v.co for v in o.data.vertices]
            tree = BVHTree.FromPolygons(verts, [list(p.vertices) for p in o.data.polygons])
            texel = o.data.attributes["texel"].data
            seen_area = buried_area = total = 0.0
            last = 0
            for p in o.data.polygons:
                total += p.area
                n = p.normal
                c = m @ p.center
                at = [c + n * 0.0005]
                if p.area > 2e-5:
                    at += [c.lerp(verts[i], 0.8) + n * 0.0005 for i in p.vertices]
                seen = not eyes
                for start in at:
                    if seen:
                        break
                    for e in range(len(eyes)):
                        e = (last + e) % len(eyes)
                        d = eyes[e] - start
                        if d.dot(n) <= 0.0:
                            continue
                        dist = d.length
                        if tree.ray_cast(start, d / dist, dist)[0] is None:
                            seen, last = True, e
                            break
                if seen:
                    seen_area += p.area
                    continue
                t = n.orthogonal().normalized()
                b = n.cross(t)
                open_ = any(tree.ray_cast(at[0], t * x + b * y + n * z, reach)[0] is None for x, y, z in rays)
                if not open_:
                    buried_area += p.area
                texel[p.index].value *= unseen_keep if open_ else buried_keep
            print(f"PROPKIT {o.name}: {seen_area:.2f} m2 can be seen, {buried_area:.2f} buried, of {total:.2f}", flush=True)

    # ------------------------------------------------------------------ bake + export
    @staticmethod
    def _shrink(a):
        """Half-size copy of an image array."""
        return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4

    @staticmethod
    def _enlarge(a):
        """Double-size copy, smoothly interpolated."""
        for axis in (0, 1):
            before = np.concatenate([np.take(a, [0], axis), np.take(a, range(a.shape[axis] - 1), axis)], axis)
            after = np.concatenate([np.take(a, range(1, a.shape[axis]), axis), np.take(a, [-1], axis)], axis)
            wide = np.stack([0.75 * a + 0.25 * before, 0.75 * a + 0.25 * after], axis + 1)
            a = wide.reshape(*a.shape[:axis], a.shape[axis] * 2, *a.shape[axis + 1:])
        return a

    @classmethod
    def _fill_gaps(cls, a, used):
        """Continue the colours of the nearest pieces into the unused gaps between them, so the
        smaller mip levels do not pull black into the prop when it is seen from far away."""
        colour, weight = [a * used], [used.astype(np.float32)]
        while colour[-1].shape[0] > 1:
            colour.append(cls._shrink(colour[-1]))
            weight.append(cls._shrink(weight[-1]))
        out = colour[-1] / np.maximum(weight[-1], 1e-6)
        for c, w in zip(colour[-2::-1], weight[-2::-1]):
            w1 = np.minimum(w * 4.0, 1.0)
            out = cls._enlarge(out) * (1 - w1) + c / np.maximum(w, 1e-6) * w1
        return np.where(used > 0, a, out)

    def _bake_target(self, image, tone=None):
        """Point every material's bake at `image`; wood that has its own sheet goes to `tone`."""
        for i, mat in enumerate(self.materials):
            nt = mat.node_tree
            node = nt.nodes.get("BAKE_TARGET") or nt.nodes.new("ShaderNodeTexImage")
            node.name = "BAKE_TARGET"
            node.image = tone if self._on_tone(i) else image
            nt.nodes.active = node

    def _unwrap(self, objs, size):
        """Lay every piece out on UV map "bake": wood on the tone sheet if there is one, the rest
        on the main sheet."""
        # Blender stretches unwrapped pieces to suit the picture the material shows (labels are
        # not square), so show it a square one while unwrapping
        square = bpy.data.images.new("square", 8, 8)
        self._bake_target(square, square)
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        # with selection sync on (Blender's default), uv.select_all would pick every face again
        bpy.context.scene.tool_settings.use_uv_select_sync = False
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="FACE")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.002, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
        print("PROPKIT smart_project done", flush=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        if self.shrink_hidden:
            self._shrink_hidden(objs)
        self._scale_islands(objs, self.weighted)
        for label, side, tone in (("main", size, False), ("tone", self.tone_size, True)):
            mine = [[self._on_tone(p.material_index) == tone for p in o.data.polygons] for o in objs]
            if not any(any(m) for m in mine):
                continue
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="DESELECT")
            for o, m in zip(objs, mine):
                bm = bmesh.from_edit_mesh(o.data)
                for f, take in zip(bm.faces, m):
                    f.select_set(take)
                bmesh.update_edit_mesh(o.data)
            bpy.ops.uv.select_all(action="SELECT")
            if self.weighted:
                bpy.ops.uv.pack_islands(rotate=True, margin=4.5 / side, margin_method="FRACTION")
            else:
                bpy.ops.uv.pack_islands(rotate=True, margin=0.0025)
            bpy.ops.object.mode_set(mode="OBJECT")
            area = drawn = asked = 0.0
            for o, m in zip(objs, mine):
                uv = np.empty(len(o.data.loops) * 2, dtype=np.float32)
                o.data.uv_layers["bake"].data.foreach_get("uv", uv)
                uv = uv.reshape(-1, 2)
                texel = o.data.attributes["texel"].data
                for p, take in zip(o.data.polygons, m):
                    if take:
                        q = uv[p.loop_start:p.loop_start + p.loop_total]
                        area += p.area
                        asked += p.area * texel[p.index].value ** 2
                        drawn += abs(float(np.dot(q[:, 0], np.roll(q[:, 1], -1)) - np.dot(q[:, 1], np.roll(q[:, 0], -1)))) / 2
            print(f"PROPKIT unwrap done: {label} sheet {side}, {sum(map(sum, mine))} faces, {area:.1f} m2, {100 * drawn:.0f}% used, "
                  f"{side * math.sqrt(drawn / max(asked, 1e-9)):.0f} px per metre at texel 1", flush=True)
        if os.environ.get("PROPKIT_STOP") == "unwrap":  # only measuring how well the pieces pack
            raise SystemExit

    def _wood_mean(self):
        """Average colour (linear) of the wood texture."""
        img = bpy.data.images.load(os.path.join(self.texture_dir, f"{self.wood_set}_diff_2k.jpg"), check_existing=True)
        a = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
        img.pixels.foreach_get(a)
        return self._linear(a.reshape(-1, 4)[::7, :3]).mean(0)

    @staticmethod
    def _linear(a):
        return np.where(a <= 0.04045, a / 12.92, ((np.maximum(a, 0.04045) + 0.055) / 1.055) ** 2.4)

    @staticmethod
    def _srgb(a):
        return np.where(a <= 0.0031308, a * 12.92, 1.055 * np.maximum(a, 0.0031308) ** (1 / 2.4) - 0.055)

    def bake_and_export(self, objs, name, size, out_glb, baked_dir, ao_samples=96, extras=()):
        if os.environ.get("PROPKIT_FAST") == "1":  # rough draft
            size, self.tone_size, ao_samples = min(size, 1024), min(self.tone_size, 1024), 8
        os.makedirs(baked_dir, exist_ok=True)
        scene = bpy.context.scene
        if self.ao_distance:
            world = bpy.data.worlds.new("bake")
            world.light_settings.distance = self.ao_distance
            scene.world = world
        for o in extras:
            o.hide_render = True
        for o in objs:
            # auto smooth look: split sharp edges so bevels shade softly but faces stay crisp
            if not self.weighted:
                o.data.shade_smooth()
                try:
                    o.data.set_sharp_from_angle(angle=math.radians(40.0))
                except Exception:
                    pass
            if "bake" not in o.data.uv_layers:
                o.data.uv_layers.new(name="bake")
            o.data.uv_layers.active = o.data.uv_layers["bake"]
        self._unwrap(objs, size)

        def blank(key, side, non_color=True, alpha=False, float_buffer=False):
            img = bpy.data.images.new(f"{name}_{key}", side, side, alpha=alpha, float_buffer=float_buffer)
            if non_color:
                img.colorspace_settings.name = "Non-Color"
            return img

        images = {
            "albedo": blank("albedo", size, False),
            "rough": blank("rough", size),
            "metal": blank("metal", size, alpha=True),  # its alpha remembers which pixels are covered
            "normal": blank("normal", size, float_buffer=True),
            "ao": blank("ao", size // 2 if self.half_maps else size),
        }
        waste = blank("waste", 16)
        tones = {}
        wood = self.materials[self._index[WOOD]] if self.tone_size and WOOD in self._index else None
        if wood:
            tones = {"albedo": blank("tone", self.tone_size, False, alpha=True), "ao": blank("tone_ao", self.tone_size)}

        def emit_from(src_name):
            for mat in self.materials:
                nt = mat.node_tree
                src = nt.nodes[src_name]
                em = nt.nodes.get("BAKE_EMIT") or nt.nodes.new("ShaderNodeEmission")
                em.name = "BAKE_EMIT"
                nt.links.new(src.outputs[0], em.inputs["Color"])
                nt.links.new(em.outputs["Emission"], nt.nodes["OUT"].inputs["Surface"])

        def restore():
            for mat in self.materials:
                nt = mat.node_tree
                nt.links.new(nt.nodes["BSDF"].outputs["BSDF"], nt.nodes["OUT"].inputs["Surface"])

        bake = scene.render.bake
        bake.margin = 8
        bake.use_clear = True
        passes = [("albedo", "ALBEDO_SRC"), ("rough", "ROUGH_SRC"), ("metal", "METAL_SRC")]
        if self.emissive:
            passes.append(("emit", "EMIT_SRC"))
            images["emit"] = blank("emit", size, False)
            for mat in self.materials:
                if "EMIT_SRC" not in mat.node_tree.nodes:
                    black = mat.node_tree.nodes.new("ShaderNodeRGB")
                    black.name = "EMIT_SRC"
                    black.outputs[0].default_value = (0.0, 0.0, 0.0, 1.0)
        if wood:  # an even colour in place of the grain, so only tint, wear and dust are baked
            mean = self._wood_mean()
            tinted = wood.node_tree.nodes["tinted"].inputs[0]
            grain = tinted.links[0].from_socket
            wood.node_tree.links.remove(tinted.links[0])
            tinted.default_value = [float(c) for c in mean]
        for key, src in passes:
            # edge wear traces a few rays per sample, so it needs more than one
            scene.cycles.samples = 12 if self.wear > 0.0 and key in ("albedo", "rough") else 1
            emit_from(src)
            self._bake_target(images[key], tones.get(key, waste))
            bpy.ops.object.bake(type="EMIT")
            print("PROPKIT baked", key, flush=True)
        restore()
        if wood:
            wood.node_tree.links.new(grain, tinted)
        scene.cycles.samples = 4
        self._bake_target(images["normal"], waste)
        bake.normal_space = "TANGENT"
        bpy.ops.object.bake(type="NORMAL")
        print("PROPKIT baked normal", flush=True)
        scene.cycles.samples = ao_samples
        self._bake_target(images["ao"], tones.get("ao"))
        bpy.ops.object.bake(type="AO")
        print("PROPKIT baked ao", flush=True)

        def px(img):
            w = img.size[0]
            a = np.empty(w * w * 4, dtype=np.float32)
            img.pixels.foreach_get(a)
            return a.reshape(w, w, 4)

        def save(suffix, pixels, non_color=False):
            w = pixels.shape[0]
            img = blank(suffix, w, non_color)
            pixels = pixels.copy()
            pixels[..., 3] = 1.0
            img.pixels.foreach_set(pixels.ravel())
            img.filepath_raw = os.path.join(baked_dir, f"{name}_{suffix}.png")
            img.file_format = "PNG"
            img.save()
            if Picture:  # full colour resolution: Blender's own JPEG halves it, which blurs normal maps
                Picture.open(img.filepath_raw).convert("RGB").save(os.path.join(baked_dir, f"{name}_{suffix}.jpg"), quality=90, subsampling=0)
            print("PROPKIT saved", img.filepath_raw, w, flush=True)

        def smooth(a):
            """Take the grain out of a bake with few samples."""
            for axis in (0, 1):
                a = 0.5 * a + 0.25 * np.roll(a, 1, axis) + 0.25 * np.roll(a, -1, axis)
            return a

        metal = px(images["metal"])
        used = metal[..., 3:] > 0.5
        occ = px(images["ao"])[..., :1]
        full = self._enlarge(smooth(occ)) if self.half_maps else occ
        # darken crevices a little (AO also goes to the ORM red channel)
        albedo = px(images["albedo"])
        albedo[..., :3] *= (0.45 + 0.55 * full)
        save("BaseColor", self._fill_gaps(albedo, used))
        orm = np.ones_like(albedo)
        orm[..., :1], orm[..., 1:2], orm[..., 2:3] = full, px(images["rough"])[..., :1], metal[..., :1]
        orm = self._fill_gaps(orm, used)
        save("ORM", self._shrink(orm) if self.half_maps else orm, True)
        normal = px(images["normal"])
        # on the 3 mm edge of a hem the shading turns right round and the bake can point into the cloth
        inward = normal[..., 2:3] < 0.7
        normal[..., :3] = np.where(inward, np.array((0.5, 0.5, 1.0), np.float32), normal[..., :3])
        print(f"PROPKIT flattened {int((inward & used).sum())} normal pixels that point inwards", flush=True)
        save("Normal", self._fill_gaps(normal, used), True)
        if self.emissive:
            save("Emission", self._shrink(px(images["emit"])))
        if wood:
            tone = px(tones["albedo"])
            covered = tone[..., 3:] > 0.5
            shade = 0.45 + 0.55 * smooth(px(tones["ao"])[..., :1])
            tone[..., :3] = self._srgb(np.clip(self._linear(tone[..., :3] * shade) / mean / TONE_RANGE, 0, 1))
            save("Tone", self._fill_gaps(tone, covered))

        # final materials on the baked maps
        load = lambda fname: bpy.data.images.load(os.path.join(baked_dir, f"{name}_{fname}.{'jpg' if Picture else 'png'}"))
        game = self._atlas_material(name, load)
        game_wood = self._tiled_material(name, load("Tone")) if wood else None
        for o in objs:
            on_tone = np.array([self._on_tone(p.material_index) for p in o.data.polygons])
            o.data.materials.clear()
            o.data.materials.append(game)
            if wood:  # first UV map: grain for wood, main sheet for the rest; second one: tone sheet
                o.data.materials.append(game_wood)
                o.data.polygons.foreach_set("material_index", on_tone.astype(np.int32))
                sizes = np.array([p.loop_total for p in o.data.polygons])
                loops = np.repeat(~on_tone, sizes)
                first, second = (np.empty(len(o.data.loops) * 2, dtype=np.float32) for _ in range(2))
                o.data.uv_layers["tile"].data.foreach_get("uv", first)
                o.data.uv_layers["bake"].data.foreach_get("uv", second)
                first = np.where(loops[:, None], second.reshape(-1, 2), first.reshape(-1, 2))
                o.data.uv_layers["tile"].data.foreach_set("uv", first.ravel())
            for layer in ("flat",) if wood else ("tile", "flat"):
                o.data.uv_layers.remove(o.data.uv_layers[layer])
            for layer in ("texel", "soft", "strip"):
                if layer in o.data.attributes:
                    o.data.attributes.remove(o.data.attributes[layer])
            if "tint" in o.data.color_attributes:
                o.data.color_attributes.remove(o.data.color_attributes["tint"])
            o.data.uv_layers.active_index = 0
            o.data.uv_layers[0].active_render = True
        for o in extras:
            o.hide_render = False
        bpy.ops.object.select_all(action="DESELECT")
        for o in [*objs, *extras]:
            o.select_set(True)
        if self.shrink != 1.0:
            for o in [*objs, *extras]:
                o.data.transform(Matrix.Scale(self.shrink, 4))
                o.location *= self.shrink
        looks = []
        if wood:  # Godot puts its own shader on the wood, so the file needs no copies of those pictures
            bsdf = game_wood.node_tree.nodes["BSDF"]
            looks = [(sock, sock.links[0].from_socket) for sock in bsdf.inputs if sock.links]
            for sock, _ in looks:
                game_wood.node_tree.links.remove(sock.links[0])
        bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=True, export_yup=True,
                                  export_apply=True, export_image_format="JPEG", export_jpeg_quality=92, export_materials="EXPORT")
        for sock, source in looks:
            game_wood.node_tree.links.new(source, sock)
        print("PROPKIT exported", out_glb)
        return game

    @staticmethod
    def _empty_material(name):
        mat = bpy.data.materials.new(name)
        try:
            mat.use_nodes = True
        except Exception:
            pass
        nt = mat.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.name = "BSDF"
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

        def picture(image, non_color=False):
            node = nt.nodes.new("ShaderNodeTexImage")
            node.image = image
            if non_color:
                node.image.colorspace_settings.name = "Non-Color"
            return node
        return mat, nt, bsdf, picture

    def _atlas_material(self, name, load):
        """One material that shows the baked maps."""
        mat, nt, bsdf, picture = self._empty_material(f"{name}_Mat")
        nt.links.new(picture(load("BaseColor")).outputs["Color"], bsdf.inputs["Base Color"])
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(picture(load("ORM"), True).outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(picture(load("Normal"), True).outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        if self.emissive:
            nt.links.new(picture(load("Emission")).outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 1.0
        return mat

    def _tiled_material(self, name, tone):
        """The same look as tiled_wood.gdshader: repeating wood times the baked tone."""
        mat, nt, bsdf, picture = self._empty_material(f"{name}_Wood")
        wood = lambda suffix, nc=False: picture(bpy.data.images.load(os.path.join(self.texture_dir, f"{self.wood_set}_{suffix}_2k.jpg"), check_existing=True), nc)
        second = nt.nodes.new("ShaderNodeUVMap")
        second.uv_map = "bake"
        shade = picture(tone)
        nt.links.new(second.outputs["UV"], shade.inputs["Vector"])
        a = self._named_math(nt, "MULTIPLY", wood("diff").outputs["Color"], shade.outputs["Color"], "toned", True)
        b = self._named_math(nt, "MULTIPLY", a.outputs[0], TONE_RANGE, "look", True)
        nt.links.new(b.outputs[0], bsdf.inputs["Base Color"])
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(wood("arm", True).outputs["Color"], sep.inputs["Color"])
        r = self._named_math(nt, "MULTIPLY_ADD", sep.outputs["Green"], 0.9, "rough")
        r.inputs[2].default_value = 0.08
        nt.links.new(r.outputs[0], bsdf.inputs["Roughness"])
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = "tile"
        nm.inputs["Strength"].default_value = 1.2
        nt.links.new(wood("nor_gl", True).outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        return mat

    # ------------------------------------------------------------------ preview
    def preview(self, objs, path, cam_from, cam_to, size=(1400, 1000), samples=48):
        """Quick Cycles still of the props (godot-space camera positions)."""
        if os.environ.get("PROPKIT_FAST") == "1":
            size, samples = (900, 648), 20
        scene = bpy.context.scene
        world = bpy.data.worlds.new("w")
        world.color = (0.03, 0.03, 0.035)
        scene.world = world
        cam_data = bpy.data.cameras.new("cam")
        cam_data.lens = 40
        cam = bpy.data.objects.new("cam", cam_data)
        scene.collection.objects.link(cam)
        f = GODOT_TO_BLENDER @ Vector(cam_from)
        t = GODOT_TO_BLENDER @ Vector(cam_to)
        cam.location = f
        cam.rotation_euler = (t - f).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        for loc, energy, sz in (((3, -4, 5), 900, 3), ((-4, 2, 3), 250, 4), ((0, 5, 2), 150, 4)):
            ld = bpy.data.lights.new("l", "AREA")
            ld.energy = energy
            ld.size = sz
            lo = bpy.data.objects.new("l", ld)
            lo.location = loc
            lo.rotation_euler = (Vector((0, 0, 0.6)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
            scene.collection.objects.link(lo)
        plane = bpy.data.meshes.new("floor")
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=6)
        bm.to_mesh(plane)
        bm.free()
        fo = bpy.data.objects.new("floor", plane)
        fo.location.z = min(min((o.matrix_world @ Vector(c)).z for c in o.bound_box) for o in objs)
        scene.collection.objects.link(fo)
        fm = self.simple_material("floor", self.floor, rough=0.8)
        fo.data.materials.append(fm)
        scene.cycles.samples = samples
        scene.render.resolution_x, scene.render.resolution_y = size
        scene.render.filepath = path
        scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
        bpy.ops.render.render(write_still=True)
        for o in (cam, fo):
            bpy.data.objects.remove(o)
