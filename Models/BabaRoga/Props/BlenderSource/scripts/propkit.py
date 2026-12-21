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

WOOD, IRON = 0, 1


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
        self.materials = [self._wood_material(), self._iron_material()]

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
        k = rng.uniform(0.8, 1.1)
        return (k, k, k, 1.0)

    def _add_local(self, part, tmp, matrix, kind, uv_fn):
        """Copy temp bmesh `tmp` (local space) into part with UVs, tint and material."""
        tint = self._tint(kind)
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        vmap = {}
        for v in tmp.verts:
            vmap[v] = part.bm.verts.new(matrix @ v.co)
        for f in tmp.faces:
            n = f.normal.copy()
            try:
                nf = part.bm.faces.new([vmap[v] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = kind
            for loop, src in zip(nf.loops, f.loops):
                loop[part.uv].uv = uv_fn(src.vert.co, n)
                loop[part.tint] = tint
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
