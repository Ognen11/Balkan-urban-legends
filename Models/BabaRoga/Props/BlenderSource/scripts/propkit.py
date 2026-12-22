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

# Plank columns of Poly Haven "weathered_planks" (centres in U, measured from the image).
PLANK_COLUMNS = [0.115, 0.224, 0.337, 0.449, 0.560, 0.672, 0.785, 0.896]
PLANK_SPAN = 0.082  # U width one board takes inside a column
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


class Kit:
    def __init__(self, texture_dir, seed=7, wood_tint=(1.0, 1.0, 1.0), wood_dark=1.0):
        self.texture_dir = texture_dir
        self.rng = random.Random(seed)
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

    def kind_index(self, kind):
        if kind not in self._index:
            self._index[kind] = len(self.materials)
            self.materials.append(self.builders[kind]())
        return self._index[kind]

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
        col = self._tex_node(nt.nodes, nt.links, uv, "weathered_planks_diff_2k.jpg")
        nor = self._tex_node(nt.nodes, nt.links, uv, "weathered_planks_nor_gl_2k.jpg", True)
        arm = self._tex_node(nt.nodes, nt.links, uv, "weathered_planks_arm_2k.jpg", True)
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
            for loop, src in zip(nf.loops, f.loops):
                loop[part.uv].uv = uv_fn(src.vert.co, n)
                loop[part.tint] = tints[k]
        tmp.free()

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
        """Tube along a polyline (godot space)."""
        tmp = bmesh.new()
        pts = [Vector(p) for p in points]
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
        lookup = {}
        for i, row in enumerate(rows):
            for j, v in enumerate(row):
                lookup[tuple(round(c, 6) for c in v.co)] = (j / segments * 2 * math.pi * radius * 4, lengths[i] * 4)

        def uv_fn(p, n):
            return lookup.get(tuple(round(c, 6) for c in p), (0.0, 0.0))

        self._add_local(part, tmp, Matrix.Identity(4), kind, uv_fn)

    def ring_points(self, centre, radius, axis_u, axis_v, count, start=0.0, end=2 * math.pi):
        c, u, v = Vector(centre), Vector(axis_u), Vector(axis_v)
        return [c + (u * math.cos(start + (end - start) * i / count) + v * math.sin(start + (end - start) * i / count)) * radius for i in range(count + 1)]

    def finish_part(self, part, origin=(0.0, 0.0, 0.0)):
        bm = part.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        # move so that `origin` (godot space) becomes the object origin
        bm.transform(Matrix.Translation(-Vector(origin)))
        mesh = bpy.data.meshes.new(part.name)
        bm.to_mesh(mesh)
        bm.free()
        # drop the stray default uv layer from_mesh may have created
        for layer in list(mesh.uv_layers):
            if layer.name != "tile":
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
        return obj

    # ------------------------------------------------------------------ bake + export
    def bake_and_export(self, objs, name, size, out_glb, baked_dir, ao_samples=96):
        os.makedirs(baked_dir, exist_ok=True)
        scene = bpy.context.scene
        for o in objs:
            # auto smooth look: split sharp edges so bevels shade softly but faces stay crisp
            o.data.shade_smooth()
            try:
                o.data.set_sharp_from_angle(angle=math.radians(40.0))
            except Exception:
                pass
            if "bake" not in o.data.uv_layers:
                o.data.uv_layers.new(name="bake")
            o.data.uv_layers.active = o.data.uv_layers["bake"]
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.002, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
        print("PROPKIT smart_project done", flush=True)
        bpy.ops.uv.pack_islands(rotate=True, margin=0.0025)
        bpy.ops.object.mode_set(mode="OBJECT")
        print("PROPKIT unwrap done", sum(len(o.data.polygons) for o in objs), "faces", flush=True)
        if os.environ.get("PROPKIT_STOP") == "unwrap":
            return None

        images = {}
        for key, non_color in (("albedo", False), ("rough", True), ("metal", True), ("normal", True), ("ao", True)):
            img = bpy.data.images.new(f"{name}_{key}", size, size, alpha=False, float_buffer=(key == "normal"))
            if non_color:
                img.colorspace_settings.name = "Non-Color"
            images[key] = img

        def target(img):
            for mat in self.materials:
                nt = mat.node_tree
                node = nt.nodes.get("BAKE_TARGET") or nt.nodes.new("ShaderNodeTexImage")
                node.name = "BAKE_TARGET"
                node.image = img
                nt.nodes.active = node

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
        for key, src in (("albedo", "ALBEDO_SRC"), ("rough", "ROUGH_SRC"), ("metal", "METAL_SRC")):
            scene.cycles.samples = 1
            emit_from(src)
            target(images[key])
            bpy.ops.object.bake(type="EMIT")
            print("PROPKIT baked", key, flush=True)
        restore()
        scene.cycles.samples = 4
        target(images["normal"])
        bake.normal_space = "TANGENT"
        bpy.ops.object.bake(type="NORMAL")
        print("PROPKIT baked normal")
        scene.cycles.samples = ao_samples
        target(images["ao"])
        bpy.ops.object.bake(type="AO")
        print("PROPKIT baked ao")

        def px(img):
            a = np.empty(size * size * 4, dtype=np.float32)
            img.pixels.foreach_get(a)
            return a.reshape(size, size, 4)

        albedo, rough, metal, ao = px(images["albedo"]), px(images["rough"]), px(images["metal"]), px(images["ao"])
        occ = ao[..., 0:1]
        # albedo bake is in linear; darken crevices a little (AO also goes to the ORM red channel)
        albedo[..., :3] *= (0.45 + 0.55 * occ)
        out_alb = bpy.data.images.new(f"{name}_BaseColor", size, size, alpha=False)
        out_alb.pixels.foreach_set(albedo.ravel())
        orm = np.ones_like(albedo)
        orm[..., 0] = occ[..., 0]
        orm[..., 1] = rough[..., 0]
        orm[..., 2] = metal[..., 0]
        out_orm = bpy.data.images.new(f"{name}_ORM", size, size, alpha=False)
        out_orm.colorspace_settings.name = "Non-Color"
        out_orm.pixels.foreach_set(orm.ravel())
        out_nrm = images["normal"]
        for img, fname in ((out_alb, "BaseColor"), (out_orm, "ORM"), (out_nrm, "Normal")):
            img.filepath_raw = os.path.join(baked_dir, f"{name}_{fname}.png")
            img.file_format = "PNG"
            if fname == "Normal":
                img.save_render(img.filepath_raw)  # float buffer -> 8 bit png
            else:
                img.save()
            print("PROPKIT saved", img.filepath_raw)

        # final single material using the baked maps on UV "bake"
        game = bpy.data.materials.new(f"{name}_Mat")
        try:
            game.use_nodes = True
        except Exception:
            pass
        nt = game.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        load = lambda fname, nc: bpy.data.images.load(os.path.join(baked_dir, f"{name}_{fname}.png"))
        t_alb = nt.nodes.new("ShaderNodeTexImage")
        t_alb.image = load("BaseColor", False)
        t_orm = nt.nodes.new("ShaderNodeTexImage")
        t_orm.image = load("ORM", True)
        t_orm.image.colorspace_settings.name = "Non-Color"
        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        t_nrm.image = load("Normal", True)
        t_nrm.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
        nt.links.new(t_nrm.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        for o in objs:
            o.data.materials.clear()
            o.data.materials.append(game)
            o.data.uv_layers.remove(o.data.uv_layers["tile"])
            if "tint" in o.data.color_attributes:
                o.data.color_attributes.remove(o.data.color_attributes["tint"])
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=True, export_yup=True,
                                  export_apply=True, export_image_format="JPEG", export_jpeg_quality=92, export_materials="EXPORT")
        print("PROPKIT exported", out_glb)
        return game

    # ------------------------------------------------------------------ preview
    def preview(self, objs, path, cam_from, cam_to, size=(1400, 1000), samples=48):
        """Quick Cycles still of the props (godot-space camera positions)."""
        if os.environ.get("PROPKIT_FAST") == "1":
            size, samples = (1000, 720), 24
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
        fm = bpy.data.materials.new("floor")
        fo.data.materials.append(fm)
        scene.cycles.samples = samples
        scene.render.resolution_x, scene.render.resolution_y = size
        scene.render.filepath = path
        scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
        bpy.ops.render.render(write_still=True)
        for o in (cam, fo):
            bpy.data.objects.remove(o)
