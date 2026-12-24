"""Shared helpers for rebuilding the legend characters in Blender.

Everything here is generated procedurally, so the resulting textures and meshes
belong to the project and carry no third-party licence.

Import from a build script with:
    import sys; sys.path.insert(0, r"<this folder>"); import legend_lib as L
"""
import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


# ---------------------------------------------------------------------------
# Image helpers
# ---------------------------------------------------------------------------

def save_rgba(path, rgba):
    """Write a float32 HxWx4 array (0..1, row 0 = top) to a PNG."""
    h, w, _ = rgba.shape
    os.makedirs(os.path.dirname(path), exist_ok=True)
    name = os.path.basename(path)
    img = bpy.data.images.get(name)
    if img:
        bpy.data.images.remove(img)
    img = bpy.data.images.new(name, w, h, alpha=True, float_buffer=False)
    img.pixels.foreach_set(np.ascontiguousarray(np.flipud(rgba), dtype=np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def load_image(path, non_color=False):
    img = bpy.data.images.load(path, check_existing=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def _blur(a, radius, wrap=True):
    """Separable box blur repeated 3x (close to gaussian)."""
    if radius < 1:
        return a
    out = a.astype(np.float32)
    k = int(radius)
    for _ in range(3):
        for axis in (0, 1):
            c = np.cumsum(np.concatenate([np.take(out, range(-k - 1, 0), axis=axis), out,
                                          np.take(out, range(0, k), axis=axis)], axis=axis), axis=axis)
            n = out.shape[axis]
            hi = np.take(c, range(2 * k + 1, 2 * k + 1 + n), axis=axis)
            lo = np.take(c, range(0, n), axis=axis)
            out = (hi - lo) / (2 * k + 1)
    return out


def tile_noise(size, scale, seed, octaves=5, persistence=0.55):
    """Tileable fractal value noise in 0..1."""
    rng = np.random.default_rng(seed)
    total = np.zeros((size, size), np.float32)
    amp, norm = 1.0, 0.0
    cells = scale
    for _ in range(octaves):
        grid = rng.random((cells, cells)).astype(np.float32)
        # bicubic-ish upsample with wrap
        xs = np.linspace(0, cells, size, endpoint=False)
        i0 = np.floor(xs).astype(int)
        t = xs - i0
        t = t * t * (3 - 2 * t)
        i1 = (i0 + 1) % cells
        rows = grid[i0][:, i0] * (1 - t)[None, :] + grid[i0][:, i1] * t[None, :]
        rows2 = grid[i1][:, i0] * (1 - t)[None, :] + grid[i1][:, i1] * t[None, :]
        layer = rows * (1 - t)[:, None] + rows2 * t[:, None]
        total += layer * amp
        norm += amp
        amp *= persistence
        cells *= 2
    return total / norm


def height_to_normal(height, strength):
    """Tileable tangent-space normal map (OpenGL/glTF convention, +Y up)."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, 1, axis=0) - np.roll(height, -1, axis=0)) * strength
    n = np.dstack([-dx, -dy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    rgba = np.dstack([n * 0.5 + 0.5, np.ones_like(height)])
    return rgba.astype(np.float32)


# ---------------------------------------------------------------------------
# Skin micro detail (tileable): pores, fine creases, blotches
# ---------------------------------------------------------------------------

def make_skin_detail(out_dir, prefix, size=1024, seed=7, age=1.0):
    """Generate tileable skin detail maps.

    age 0 = smooth young skin, 1 = very old, leathery skin.
    Writes <prefix>_detail_normal.png and <prefix>_detail_rough.png and returns their paths.
    """
    rng = np.random.default_rng(seed)
    h = np.zeros((size, size), np.float32)

    # Pores: small pits scattered with jitter.
    count = int(size * size / 90)
    ys = rng.integers(0, size, count)
    xs = rng.integers(0, size, count)
    pits = np.zeros_like(h)
    np.add.at(pits, (ys, xs), rng.uniform(0.5, 1.0, count))
    pits = _blur(pits, 1)
    h -= pits * 2.2

    # Crosshatched fine lines (skin "grain"): stretched noise in two directions.
    def stretched(sx, sy, s):
        n = tile_noise(size, 16, s, octaves=4)
        n = _blur(n, 0)
        return n

    grain_a = tile_noise(size, 64, seed + 1, octaves=3)
    grain_b = tile_noise(size, 64, seed + 2, octaves=3)
    # anisotropic: blur along one axis only
    def blur_axis(a, r, axis):
        k = int(r)
        out = a
        for _ in range(2):
            c = np.cumsum(np.concatenate([np.take(out, range(-k - 1, 0), axis=axis), out,
                                          np.take(out, range(0, k), axis=axis)], axis=axis), axis=axis)
            n = out.shape[axis]
            out = (np.take(c, range(2 * k + 1, 2 * k + 1 + n), axis=axis) - np.take(c, range(0, n), axis=axis)) / (2 * k + 1)
        return out
    lines = np.abs(blur_axis(grain_a, 10, 1) - 0.5) + np.abs(blur_axis(grain_b, 10, 0) - 0.5)
    h -= np.clip(0.08 - lines, 0, None) * (4 + 14 * age)

    # Leathery large-scale bumps for old skin.
    h += (tile_noise(size, 8, seed + 3, octaves=4) - 0.5) * (0.6 + 2.2 * age)

    normal = height_to_normal(h, 1.4 + 1.2 * age)
    n_path = os.path.join(out_dir, f"{prefix}_detail_normal.png")
    save_rgba(n_path, normal)

    rough = 0.55 + 0.25 * age + (pits * 0.4) + (tile_noise(size, 16, seed + 4) - 0.5) * 0.12
    rough = np.clip(rough, 0, 1)
    r_path = os.path.join(out_dir, f"{prefix}_detail_rough.png")
    save_rgba(r_path, np.dstack([rough, rough, rough, np.ones_like(rough)]))
    return n_path, r_path


# ---------------------------------------------------------------------------
# Hair strand atlas and hair cards
# ---------------------------------------------------------------------------

def make_hair_atlas(path, columns=8, width=1024, height=2048, seed=3, strands_per_clump=70,
                    frizz=0.4, tip_thin=0.65):
    """Strand atlas: `columns` clumps side by side. RGB = brightness variation, A = coverage.
    Root at the top (v=1), tip at the bottom (v=0) in UV space."""
    rng = np.random.default_rng(seed)
    img = np.zeros((height, width), np.float32)
    shade = np.zeros((height, width), np.float32)
    col_w = width / columns
    ys = np.arange(height)
    for c in range(columns):
        cx0 = (c + 0.5) * col_w
        n = int(strands_per_clump * rng.uniform(0.7, 1.2))
        for _ in range(n):
            start = rng.uniform(0.0, 0.03) * height
            end = height * rng.uniform(0.55, 1.0)
            spread = col_w * 0.42 * rng.uniform(0.2, 1.0)
            x0 = cx0 + rng.normal(0, spread * 0.35)
            drift = rng.normal(0, col_w * 0.12)
            freq = rng.uniform(1.5, 5)
            phase = rng.uniform(0, 6.28)
            wav = col_w * 0.03 * (1 + frizz * 3) * rng.uniform(0.2, 1)
            t = np.clip((ys - start) / max(end - start, 1), 0, 1)
            x = x0 + drift * t ** 1.5 + np.sin(t * freq * 6.28 + phase) * wav * t
            valid = (ys >= start) & (ys <= end)
            thickness = rng.uniform(0.6, 1.6) * (1 - tip_thin * t)
            bright = rng.uniform(0.55, 1.0)
            for dx in (-1, 0, 1):
                xi = np.clip(np.round(x).astype(int) + dx, 0, width - 1)
                w = np.clip(thickness - abs(dx) * 0.6, 0, 1) * valid
                img[ys, xi] = np.maximum(img[ys, xi], w)
                shade[ys, xi] = np.where(w > 0.05, bright * (1 - 0.25 * t), shade[ys, xi])
    img = np.clip(_blur(img, 0) * 1.25, 0, 1)
    # soft root: no hard edge where the card meets the scalp
    root_fade = np.clip(ys / (height * 0.06), 0, 1) ** 1.5
    img = img * root_fade[:, None]
    rgba = np.dstack([shade, shade, shade, img])
    save_rgba(path, rgba)
    return path


def hair_material(name, atlas_path, root_color, tip_color, roughness=0.55, alpha_clip=0.35):
    """Alpha-clipped hair card material. Base colour = mix(root, tip) along V * strand shade."""
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = load_image(atlas_path)
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    mul.inputs[6].default_value = (*root_color, 1)
    nt.links.new(tex.outputs["Color"], mul.inputs[7])
    nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = roughness
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    try:
        mat.blend_method = "CLIP"
        mat.alpha_threshold = alpha_clip
    except AttributeError:
        pass
    try:
        mat.surface_render_method = "DITHERED"
    except AttributeError:
        pass
    mat.use_backface_culling = False
    return mat


def build_hair_cards(name, guides, widths, columns=8, scalp_center=None, seed=11, twist=0.0):
    """Create a ribbon mesh per guide.

    guides: list of lists of Vector (root first).
    widths: list of (root_width, tip_width) per guide (or a single tuple).
    Cards face away from scalp_center so they read from outside.
    UV: u across the chosen atlas column, v = 1 at the root -> 0 at the tip.
    """
    rng = random.Random(seed)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for gi, pts in enumerate(guides):
        w0, w1 = widths[gi] if isinstance(widths, list) else widths
        col = rng.randrange(columns)
        u0, u1 = col / columns + 0.004, (col + 1) / columns - 0.004
        if rng.random() < 0.5:
            u0, u1 = u1, u0
        n = len(pts)
        rows = []
        for i, p in enumerate(pts):
            t = i / (n - 1)
            tangent = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            out = (p - scalp_center).normalized() if scalp_center is not None else Vector((0, -1, 0))
            side = tangent.cross(out)
            if side.length < 1e-4:
                side = Vector((1, 0, 0))
            side.normalize()
            ang = twist * t * (1 if gi % 2 else -1)
            side = Matrix.Rotation(ang, 3, tangent) @ side
            w = (w0 * (1 - t) + w1 * t) * 0.5
            rows.append((bm.verts.new(p - side * w), bm.verts.new(p + side * w), 1.0 - t))
        for i in range(n - 1):
            a0, a1, va = rows[i]
            b0, b1, vb = rows[i + 1]
            f = bm.faces.new((a0, a1, b1, b0))
            for loop, uv in zip(f.loops, ((u0, va), (u1, va), (u1, vb), (u0, vb))):
                loop[uv_layer].uv = uv
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def grow_guides(roots, normals, length_fn, gravity, segments=10, stiffness=0.65, seed=5,
                collider=None, collide_margin=0.006, jitter=0.15, bias_fn=None):
    """Grow simple hair guides from scalp points.

    Each guide starts along the scalp normal and bends towards `gravity` as it goes.
    When a BVH `collider` (head/body) is given, points are pushed out of it.
    """
    rng = random.Random(seed)
    g = gravity.normalized()
    guides = []
    for root, nrm in zip(roots, normals):
        L = length_fn(root)
        step = L / segments
        d = nrm.normalized()
        p = root.copy()
        pts = [p.copy()]
        wobble = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * jitter
        bias = bias_fn(root) if bias_fn else Vector((0, 0, 0))
        for s in range(segments):
            fade = max(0.0, 1.0 - s / (segments * 0.5))
            d = (d * stiffness + g * (1 - stiffness) + wobble * 0.3 + bias * fade).normalized()
            p = p + d * step
            if collider is not None:
                loc, n2, _, dist = collider.find_nearest(p)
                if loc is not None:
                    inside = (p - loc).dot(n2) < 0
                    if inside or dist < collide_margin:
                        p = loc + n2 * collide_margin
            pts.append(p.copy())
            stiffness = min(stiffness * 0.93 + 0.02, 0.95) if s == 0 else stiffness * 0.97
        guides.append(pts)
    return guides


def bvh_from_objects(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for o in objs:
        tmp = bmesh.new()
        tmp.from_object(o.evaluated_get(dg), dg)
        tmp.transform(o.matrix_world)
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        tmp.free()
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree


# ---------------------------------------------------------------------------
# Materials (Principled, glTF-exportable: image textures for colour/normal/roughness)
# ---------------------------------------------------------------------------

def principled(name, color=(0.8, 0.8, 0.8), roughness=0.5, metallic=0.0, sss=0.0, sss_radius=(1.0, 0.35, 0.2),
               base_tex=None, normal_tex=None, normal_strength=1.0, rough_tex=None, uv_scale=1.0, coat=0.0,
               specular=0.5, emission=None, transmission=0.0, ior=1.45, alpha=1.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = roughness
    b.inputs["Metallic"].default_value = metallic
    b.inputs["IOR"].default_value = ior
    if "Subsurface Weight" in b.inputs:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = sss_radius
        b.inputs["Subsurface Scale"].default_value = 0.01
    if "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = specular
    if "Transmission Weight" in b.inputs:
        b.inputs["Transmission Weight"].default_value = transmission
    b.inputs["Alpha"].default_value = alpha
    if emission:
        b.inputs["Emission Color"].default_value = (*emission[0], 1)
        b.inputs["Emission Strength"].default_value = emission[1]
    mapping = None
    if uv_scale != 1.0 and (base_tex or normal_tex or rough_tex):
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mapping = nt.nodes.new("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
        nt.links.new(tc.outputs["UV"], mapping.inputs["Vector"])

    def tex(path, non_color):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = load_image(path, non_color)
        if mapping:
            nt.links.new(mapping.outputs[0], t.inputs[0])
        return t
    if base_tex:
        nt.links.new(tex(base_tex, False).outputs["Color"], b.inputs["Base Color"])
    if rough_tex:
        t = tex(rough_tex, True)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(t.outputs["Color"], sep.inputs[0])
        nt.links.new(sep.outputs[1], b.inputs["Roughness"])  # glTF reads roughness from G
    if normal_tex:
        t = tex(normal_tex, True)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = normal_strength
        nt.links.new(t.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs[0], b.inputs["Normal"])
    if alpha < 1.0:
        try:
            mat.surface_render_method = "BLENDED"
        except AttributeError:
            pass
    return mat


def assign(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


# ---------------------------------------------------------------------------
# Texture painting into a UV layout (numpy rasteriser)
# ---------------------------------------------------------------------------

def bake_vertex_field_to_uv(obj, field, size, uv_name=None, fill_iterations=8, material_index=None):
    """Rasterise a per-vertex RGBA field (N x 4) into the UV layout of `obj`.

    Returns HxWx4 float array (row 0 = top). Used to paint colour masks
    (age spots, veins, blood, dirt) computed in 3D onto the texture.
    """
    me = obj.data
    uv = me.uv_layers[uv_name].data if uv_name else me.uv_layers.active.data
    img = np.zeros((size, size, 4), np.float32)
    wsum = np.zeros((size, size), np.float32)
    me.calc_loop_triangles()
    for tri in me.loop_triangles:
        if material_index is not None and tri.material_index != material_index:
            continue
        uvs = np.array([uv[l].uv[:] for l in tri.loops]) * (size - 1)
        cols = np.array([field[v] for v in tri.vertices])
        x0, y0 = np.floor(uvs.min(0)).astype(int)
        x1, y1 = np.ceil(uvs.max(0)).astype(int)
        if x1 < 0 or y1 < 0 or x0 >= size or y0 >= size:
            continue
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, size - 1), min(y1, size - 1)
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = uvs
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9:
            continue
        w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.01) & (w1 >= -0.01) & (w2 >= -0.01)
        if not inside.any():
            continue
        c = w0[..., None] * cols[0] + w1[..., None] * cols[1] + w2[..., None] * cols[2]
        ys, xs = gy[inside].astype(int), gx[inside].astype(int)
        img[ys, xs] = c[inside]
        wsum[ys, xs] = 1
    # dilate to hide seams
    for _ in range(fill_iterations):
        empty = wsum == 0
        if not empty.any():
            break
        acc = np.zeros_like(img)
        cnt = np.zeros_like(wsum)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            acc += np.roll(np.roll(img * wsum[..., None], dy, 0), dx, 1)
            cnt += np.roll(np.roll(wsum, dy, 0), dx, 1)
        fill = empty & (cnt > 0)
        img[fill] = acc[fill] / cnt[fill][:, None]
        wsum[fill] = 1
    return np.flipud(img)


# ---------------------------------------------------------------------------
# Rig + skinning
# ---------------------------------------------------------------------------

def build_armature(name, bones, rig_name=None):
    """bones: list of (name, head, tail, parent_name or None, roll_deg, deform)."""
    arm = bpy.data.armatures.new(rig_name or name)
    obj = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.edit_bones
    for bname, head, tail, parent, roll, deform in bones:
        b = eb.new(bname)
        b.head, b.tail = Vector(head), Vector(tail)
        b.roll = math.radians(roll)
        b.use_deform = deform
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def _seg_dist(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-12), 0, 1)
    proj = a + t[:, None] * ab
    return np.linalg.norm(p - proj, axis=1), t


def skin_to_armature(mesh_obj, arm_obj, bone_filter=None, falloff=3.0, max_influences=4, smooth_iters=4,
                     rigid=None):
    """Distance-based skinning that works headless and on any mesh (non-manifold, multi-part).

    rigid: optional dict {vertex_group_name: bone_name} forcing all verts of a vertex group
    (or the whole mesh if key == '*') to a single bone (eyes, teeth, nails).
    """
    me = mesh_obj.data
    mw = mesh_obj.matrix_world
    co = np.array([(mw @ v.co)[:] for v in me.vertices])
    bones = [b for b in arm_obj.data.bones if b.use_deform and (bone_filter is None or bone_filter(b.name))]
    aw = arm_obj.matrix_world
    dists = []
    for b in bones:
        a = np.array((aw @ b.head_local)[:])
        c = np.array((aw @ b.tail_local)[:])
        d, _ = _seg_dist(co, a, c)
        dists.append(d)
    D = np.stack(dists, 1)
    nearest = D.min(1, keepdims=True)
    W = np.exp(-falloff * (D - nearest) / np.maximum(nearest, 0.01))
    # keep top N
    idx = np.argsort(-W, 1)[:, :max_influences]
    mask = np.zeros_like(W, bool)
    np.put_along_axis(mask, idx, True, 1)
    W = np.where(mask, W, 0)
    W /= W.sum(1, keepdims=True)

    # Laplacian smoothing over mesh edges
    edges = np.array([e.vertices[:] for e in me.edges])
    if len(edges) and smooth_iters:
        n = len(co)
        for _ in range(smooth_iters):
            acc = np.zeros_like(W)
            cnt = np.zeros(n)
            np.add.at(acc, edges[:, 0], W[edges[:, 1]])
            np.add.at(acc, edges[:, 1], W[edges[:, 0]])
            np.add.at(cnt, edges[:, 0], 1)
            np.add.at(cnt, edges[:, 1], 1)
            has = cnt > 0
            W[has] = 0.5 * W[has] + 0.5 * acc[has] / cnt[has, None]
        W /= W.sum(1, keepdims=True)

    for vg in list(mesh_obj.vertex_groups):
        if vg.name in [b.name for b in arm_obj.data.bones]:
            mesh_obj.vertex_groups.remove(vg)
    groups = {b.name: mesh_obj.vertex_groups.new(name=b.name) for b in bones}
    forced = {}
    if rigid:
        for key, bone in rigid.items():
            if key == "*":
                for i in range(len(co)):
                    forced[i] = bone
            elif key in mesh_obj.vertex_groups:
                gi = mesh_obj.vertex_groups[key].index
                for v in me.vertices:
                    for g in v.groups:
                        if g.group == gi and g.weight > 0.5:
                            forced[v.index] = bone
    if forced and any(b not in groups for b in set(forced.values())):
        for b in set(forced.values()):
            if b not in groups:
                groups[b] = mesh_obj.vertex_groups.new(name=b)
    for bi, b in enumerate(bones):
        g = groups[b.name]
        col = W[:, bi]
        for vi in np.nonzero(col > 0.01)[0]:
            if vi in forced:
                continue
            g.add([int(vi)], float(col[vi]), "REPLACE")
    for vi, bname in forced.items():
        groups[bname].add([vi], 1.0, "REPLACE")
    mod = mesh_obj.modifiers.get("Armature") or mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    mesh_obj.parent = arm_obj
    mesh_obj.matrix_parent_inverse = arm_obj.matrix_world.inverted()


# ---------------------------------------------------------------------------
# Animation helpers
# ---------------------------------------------------------------------------

def new_action(arm_obj, name):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = act
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
    return act


def key_rot(arm_obj, bone, frame, euler_deg, order="XYZ"):
    from mathutils import Euler
    pb = arm_obj.pose.bones[bone]
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = Euler([math.radians(a) for a in euler_deg], order).to_quaternion()
    pb.keyframe_insert("rotation_quaternion", frame=frame)


def key_loc(arm_obj, bone, frame, loc):
    pb = arm_obj.pose.bones[bone]
    pb.location = loc
    pb.keyframe_insert("location", frame=frame)


def push_to_nla(arm_obj, action):
    """Stash an action as its own NLA track so the glTF exporter writes it as a clip."""
    ad = arm_obj.animation_data
    track = ad.nla_tracks.new()
    track.name = action.name
    strip = track.strips.new(action.name, int(action.frame_range[0]), action)
    strip.name = action.name
    track.mute = True
    ad.action = None


# ---------------------------------------------------------------------------
# Studio render for concept sheets
# ---------------------------------------------------------------------------

def studio(center, height, front_sign=-1.0, mood="horror"):
    sc = bpy.context.scene
    world = sc.world or bpy.data.worlds.new("World")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.012, 0.013, 0.016, 1)
    bg.inputs[1].default_value = 1.0
    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    f = front_sign

    def light(name, loc, energy, size, color):
        d = bpy.data.lights.new(name, "AREA")
        d.energy, d.size, d.color = energy, size, color
        o = bpy.data.objects.new(name, d)
        sc.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (Vector(center) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        return o
    s = height / 1.6
    light("Key", (center.x - 1.4 * s, center.y + f * 1.9 * s, center.z + 1.1 * s), 380 * s * s, 1.2 * s, (1.0, 0.86, 0.70))
    light("Fill", (center.x + 2.0 * s, center.y + f * 1.4 * s, center.z), 60 * s * s, 2.0 * s, (0.55, 0.65, 0.9))
    light("Rim", (center.x + 0.9 * s, center.y - f * 2.0 * s, center.z + 0.9 * s), 260 * s * s, 0.8 * s, (0.7, 0.8, 1.0))
    floor = bpy.data.meshes.new("Floor")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=20)
    bm.to_mesh(floor)
    bm.free()
    fo = bpy.data.objects.new("Floor", floor)
    sc.collection.objects.link(fo)
    fo.data.materials.append(principled("Studio floor", (0.02, 0.02, 0.022), 0.8))


def render_views(prefix, center, height, head, front_sign=-1.0, engine="CYCLES", samples=96,
                 res=(1080, 1350), face_dist=0.75):
    sc = bpy.context.scene
    sc.render.engine = engine
    if engine == "CYCLES":
        sc.cycles.samples = samples
        sc.cycles.use_denoising = True
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            prefs.compute_device_type = "OPTIX"
            prefs.get_devices()
            for d in prefs.devices:
                d.use = True
            sc.cycles.device = "GPU"
        except Exception:
            pass
    sc.render.resolution_x, sc.render.resolution_y = res
    cam_data = bpy.data.cameras.new("ConceptCam")
    cam = bpy.data.objects.new("ConceptCam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    f = front_sign
    paths = []

    def shoot(tag, target, dist, lens, yaw_deg, pitch=0.0):
        yaw = math.radians(yaw_deg)
        cam.location = target + Vector((math.sin(yaw) * dist, f * math.cos(yaw) * dist, pitch))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam_data.lens = lens
        sc.render.filepath = f"{prefix}_{tag}.png"
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    shoot("1_full_front", center, height * 2.0, 50, 0)
    shoot("2_full_three_quarter", center, height * 2.0, 50, 38)
    shoot("3_face_front", head, face_dist, 85, 0)
    shoot("4_face_three_quarter", head, face_dist, 85, 32, -0.03)
    shoot("5_face_side", head, face_dist, 85, 90)
    shoot("6_face_low_angle", head, face_dist * 0.9, 50, 15, -0.28)
    return paths
