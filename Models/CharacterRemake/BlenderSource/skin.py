"""Skin texturing: position maps, procedural albedo/roughness, Cycles normal + AO bakes."""
import os

import bpy
import numpy as np

import legend_lib as L
from body_warp import EYE_L, falloff, smoothstep
from wrinkles import Noise3


def position_map(obj, base_co, size, material_index=None):
    """Rasterise rest-space positions into the UV layout: HxWx4 (xyz, coverage)."""
    field = np.hstack([base_co, np.ones((len(base_co), 1))])
    return L.bake_vertex_field_to_uv(obj, field, size, fill_iterations=24, material_index=material_index)


def _spots(p, seed, count, radius, region_fn):
    rng = np.random.default_rng(seed)
    centers = rng.uniform([-0.45, -0.2, 0.0], [0.45, 0.15, 1.65], (count * 6, 3))
    keep = region_fn(centers) > 0.3
    centers = centers[keep][:count]
    out = np.zeros(len(p))
    for c in centers:
        r = radius * rng.uniform(0.4, 1.3)
        d = np.linalg.norm(p - c, axis=1)
        out = np.maximum(out, np.exp(-(d / r) ** 2) * rng.uniform(0.4, 1.0))
    return out


def crone_albedo(pos):
    """pos: Nx3 rest positions -> Nx3 linear colour, N roughness."""
    x, y, z = pos[:, 0], pos[:, 1], pos[:, 2]
    n1 = Noise3(11, 25.0)(pos)
    n2 = Noise3(12, 90.0)(pos)
    n3 = Noise3(13, 300.0, 32)(pos)
    base = np.array([0.40, 0.31, 0.24])
    col = base[None] * (0.84 + 0.24 * n1[:, None] + 0.16 * n2[:, None] + 0.10 * n3[:, None])
    # greyish ashen tint over the body, warmer face
    face = falloff(pos, np.array([0, -0.12, 1.50]), 0.09, (1.2, 1, 1.3))
    col = col * (1 - 0.25 * (1 - face))[:, None] + np.array([0.33, 0.31, 0.28]) * 0.25 * (1 - face)[:, None]
    # flushed, raw areas: nose tip, nostrils, eyelids, ears, knuckles
    red = np.zeros(len(pos))
    red = np.maximum(red, falloff(pos, np.array([0, -0.18, 1.49]), 0.022))
    for sx in (1, -1):
        e = EYE_L * np.array([sx, 1, 1])
        red = np.maximum(red, falloff(pos, e + np.array([0, -0.004, 0]), 0.022, (1.3, 1, 0.8)) * 0.9)
        red = np.maximum(red, falloff(pos, np.array([sx * 0.085, -0.035, 1.505]), 0.045, (0.6, 1, 1.2)) * 0.6)
    col = col * (1 - 0.35 * red[:, None]) + np.array([0.38, 0.12, 0.09]) * 0.35 * red[:, None]
    # bruised, sunken eye sockets
    sock = np.zeros(len(pos))
    for sx in (1, -1):
        e = EYE_L * np.array([sx, 1, 1])
        sock = np.maximum(sock, falloff(pos, e + np.array([0, 0.004, -0.010]), 0.028, (1.4, 1, 1.0)))
    col = col * (1 - 0.45 * sock[:, None]) + np.array([0.14, 0.09, 0.10]) * 0.45 * sock[:, None]
    # liver spots on forehead, temples, scalp, hands
    def spot_region(c):
        head = (c[:, 2] > 1.50) & (c[:, 1] < 0.02)
        hands = (np.abs(c[:, 0]) > 0.33) & (c[:, 2] < 0.85)
        return (head | hands).astype(float)
    sp = _spots(pos, 21, 170, 0.008, spot_region)
    col = col * (1 - 0.5 * sp[:, None]) + np.array([0.20, 0.12, 0.06]) * 0.5 * sp[:, None]
    # moles / warts darker
    wart = _spots(pos, 22, 12, 0.0025, lambda c: ((c[:, 2] > 1.43) & (c[:, 1] < -0.08)).astype(float))
    col = col * (1 - 0.7 * wart[:, None]) + np.array([0.12, 0.07, 0.04]) * 0.7 * wart[:, None]
    # veins: temples, back of hands, feet
    vein = np.clip(1 - np.abs(Noise3(14, 70.0)(pos)) * 9.0, 0, 1)
    vreg = (falloff(pos, np.array([0.065, -0.07, 1.55]), 0.03) + falloff(pos, np.array([-0.065, -0.07, 1.55]), 0.03)
            + ((np.abs(x) > 0.33) & (z < 0.85)) * 0.8 + (z < 0.12) * 0.6)
    col = col * (1 - 0.35 * (vein * vreg)[:, None]) + np.array([0.16, 0.18, 0.24]) * 0.35 * (vein * vreg)[:, None]
    # grime: hands, feet, neck creases, under nails
    grime = np.clip((((np.abs(x) > 0.36) & (z < 0.8)) * 0.9 + (z < 0.14) * 1.0) * (0.5 + 0.5 * n2) + (z < 0.06) * 0.6, 0, 1)
    col = col * (1 - 0.55 * grime[:, None]) + np.array([0.10, 0.08, 0.05]) * 0.55 * grime[:, None]
    # lips: bloodless purple-grey
    lips = falloff(pos, np.array([0, -0.152, 1.4705]), 0.010, (2.3, 1, 0.55))
    col = col * (1 - 0.5 * lips[:, None]) + np.array([0.26, 0.13, 0.13]) * 0.5 * lips[:, None]
    # dark line where the lips meet and creased corners, so the mouth reads clearly
    seam = np.exp(-((pos[:, 2] - 1.4695) / 0.0012) ** 2) * smoothstep(0.03, 0.022, np.abs(pos[:, 0])) * (pos[:, 1] < -0.13)
    col = col * (1 - 0.6 * seam[:, None])
    # thin, greasy hair painted onto the scalp so gaps between hair cards read as sparse hair, not bald skin
    jag = 0.005 * Noise3(17, 260.0)(pos) + 0.004 * Noise3(18, 60.0)(pos)
    front_line = smoothstep(-0.004, 0.008, z + jag - (1.588 + 0.02 * (np.abs(x) / 0.07) ** 2))
    hairline = np.maximum(front_line, smoothstep(-0.065, -0.05, y) * smoothstep(1.46, 1.48, z))
    scalp = hairline * smoothstep(1.44, 1.47, z) * (1 - ((np.abs(x) > 0.066) & (z < 1.56) & (y < 0)))
    part = np.exp(-(x / 0.004) ** 2) * (y < -0.02)
    cross = (y * 1.0 + np.abs(x) * 0.6 - z * 0.3) / 0.0011 + 2.5 * Noise3(15, 40.0)(pos)
    strands = 0.5 + 0.5 * np.sin(cross * 2 * np.pi) * (0.6 + 0.4 * Noise3(16, 150.0)(pos))
    hair_col = np.array([0.30, 0.28, 0.25]) * (0.6 + 0.6 * strands[:, None])
    k = (scalp * (1 - part * 0.8) * 0.85)[:, None]
    col = col * (1 - k) + hair_col * k
    rough = 0.62 + 0.10 * n2 - 0.18 * red * (z > 1.4) - 0.2 * lips + 0.15 * grime
    rough = rough * (1 - scalp * 0.3)
    return np.clip(col, 0, 1), np.clip(rough, 0.25, 1.0)


def ghost_albedo(pos):
    x, y, z = pos[:, 0], pos[:, 1], pos[:, 2]
    n1 = Noise3(31, 25.0)(pos)
    n2 = Noise3(32, 90.0)(pos)
    n3 = Noise3(33, 300.0, 32)(pos)
    base = np.array([0.46, 0.46, 0.45])
    col = base[None] * (0.93 + 0.05 * n1[:, None] + 0.04 * n2[:, None] + 0.02 * n3[:, None])
    # bluish veins (visible under translucent dead skin)
    vein = np.clip(1 - np.abs(Noise3(34, 45.0)(pos)) * 7.0, 0, 1) * (0.4 + 0.6 * smoothstep(-0.2, 0.5, n1))
    col = col * (1 - 0.30 * vein[:, None]) + np.array([0.30, 0.36, 0.46]) * 0.30 * vein[:, None]
    # dark hollow eye sockets
    sock = np.zeros(len(pos))
    for sx in (1, -1):
        e = EYE_L * np.array([sx, 1, 1])
        sock = np.maximum(sock, falloff(pos, e + np.array([0, 0.003, -0.006]), 0.026, (1.3, 1, 1.0)))
    col = col * (1 - 0.65 * sock[:, None]) + np.array([0.10, 0.08, 0.09]) * 0.65 * sock[:, None]
    # reddened rims where the blood seeps from
    rim = np.zeros(len(pos))
    for sx in (1, -1):
        e = EYE_L * np.array([sx, 1, 1])
        rim = np.maximum(rim, falloff(pos, e + np.array([0, -0.006, -0.003]), 0.016, (1.4, 1, 0.6)))
    col = col * (1 - 0.5 * rim[:, None]) + np.array([0.35, 0.08, 0.07]) * 0.5 * rim[:, None]
    lips = falloff(pos, np.array([0, -0.152, 1.4705]), 0.009, (2.2, 1, 0.5))
    col = col * (1 - 0.4 * lips[:, None]) + np.array([0.30, 0.26, 0.28]) * 0.4 * lips[:, None]
    rough = 0.58 + 0.08 * n2 + 0.04 * n3 - 0.15 * lips
    # black hair painted on the scalp under the hair cards
    jag = 0.004 * Noise3(36, 260.0)(pos) + 0.003 * Noise3(37, 60.0)(pos)
    front_line = smoothstep(-0.003, 0.007, z + jag - (1.580 + 0.02 * (np.abs(x) / 0.07) ** 2))
    hairline = np.maximum(front_line, smoothstep(-0.06, -0.045, y) * smoothstep(1.45, 1.47, z))
    scalp = hairline * smoothstep(1.44, 1.47, z) * (1 - ((np.abs(x) > 0.066) & (z < 1.56) & (y < 0)))
    scalp = scalp * (0.75 + 0.25 * smoothstep(-0.3, 0.3, Noise3(38, 400.0)(pos)))  # wispy, not a painted cap
    part = np.exp(-(x / 0.0025) ** 2) * (y < -0.02)
    cross = (y * 1.0 + np.abs(x) * 0.6 - z * 0.3) / 0.0008 + 2.0 * Noise3(35, 40.0)(pos)
    strands = 0.5 + 0.5 * np.sin(cross * 2 * np.pi)
    hair_col = np.array([0.020, 0.019, 0.019]) * (0.6 + 0.8 * strands[:, None])
    k = (scalp * (1 - part * 0.7))[:, None]
    col = col * (1 - k) + hair_col * k
    rough = rough * (1 - scalp * 0.4)
    return np.clip(col, 0, 1), np.clip(rough, 0.2, 1.0)


def blood_streaks(pos, seed=5):
    """Tears of blood from the eyes, nose and mouth corner (for the Dancing Lady). Returns 0..1 mask."""
    rng = np.random.default_rng(seed)
    out = np.zeros(len(pos))
    sources = []
    for sx in (1, -1):
        e = EYE_L * np.array([sx, 1, 1])
        for k in range(3):
            sources.append((e + np.array([sx * rng.uniform(-0.010, 0.012), -0.010, -0.009]), rng.uniform(0.05, 0.11)))
    sources.append((np.array([0.004, -0.170, 1.486]), 0.03))
    sources.append((np.array([-0.022, -0.146, 1.466]), 0.06))
    for src, length in sources:
        wig = rng.uniform(80, 160)
        ph = rng.uniform(0, 6)
        width = rng.uniform(0.0009, 0.0018)
        t = (src[2] - pos[:, 2]) / length
        cx = src[0] + 0.002 * np.sin(t * length * wig + ph) + 0.004 * t * rng.uniform(-1, 1)
        w = width * (1 - 0.6 * np.clip(t, 0, 1))
        m = np.exp(-((pos[:, 0] - cx) / w) ** 2) * (t > 0) * (t < 1) * (pos[:, 1] < src[1] + 0.03)
        drop = np.exp(-((pos[:, 2] - (src[2] - length)) / (w * 1.6)) ** 2) * np.exp(-((pos[:, 0] - cx) / (w * 1.5)) ** 2)
        out = np.maximum(out, np.maximum(m, drop * (pos[:, 1] < src[1] + 0.03)))
    return np.clip(out, 0, 1)


def evaluate_maps(obj, base_co, size, albedo_fn, extra=None, material_index=None):
    pm = position_map(obj, base_co, size, material_index)
    cov = pm[..., 3] > 0.5
    pos = pm[..., :3].reshape(-1, 3)
    col = np.zeros((size * size, 3), np.float32)
    rough = np.ones(size * size, np.float32) * 0.6
    chunk = 400000
    for i in range(0, len(pos), chunk):
        c, r = albedo_fn(pos[i:i + chunk])
        if extra:
            c, r = extra(pos[i:i + chunk], c, r)
        col[i:i + chunk] = c
        rough[i:i + chunk] = r
    return col.reshape(size, size, 3), rough.reshape(size, size), cov


def cycles_bake_multi(low, high, paths, bake_type, size, extrusion=0.006, ray=0.012, samples=64):
    """Bake into one image per material slot. paths: {slot_index: png path}."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        sc.cycles.device = "GPU"
    except Exception:
        pass
    made = []
    for i, slot in enumerate(low.material_slots):
        nt = slot.material.node_tree
        img = bpy.data.images.new(f"_bake_{i}", size, size, alpha=False, float_buffer=False)
        if bake_type == "NORMAL":
            img.colorspace_settings.name = "Non-Color"
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        nt.nodes.active = node
        made.append((nt, node, img, paths.get(i)))
    for o in bpy.context.selected_objects:
        o.select_set(False)
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bk = sc.render.bake
    bk.use_selected_to_active = True
    bk.cage_extrusion = extrusion
    bk.max_ray_distance = ray
    bk.margin = 16
    bk.normal_space = "TANGENT"
    bpy.ops.object.bake(type=bake_type)
    for nt, node, img, path in made:
        if path:
            img.filepath_raw = path
            img.file_format = "PNG"
            img.save()
        nt.nodes.remove(node)
    return paths


def cycles_bake(low, high, out_path, bake_type, size, extrusion=0.006, ray=0.012, samples=64):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        sc.cycles.device = "GPU"
    except Exception:
        pass
    img = bpy.data.images.new(os.path.basename(out_path), size, size, alpha=False, float_buffer=False)
    if bake_type == "NORMAL":
        img.colorspace_settings.name = "Non-Color"
    mat = low.active_material
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    nt.nodes.active = node
    for o in bpy.context.selected_objects:
        o.select_set(False)
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bk = sc.render.bake
    bk.use_selected_to_active = True
    bk.cage_extrusion = extrusion
    bk.max_ray_distance = ray
    bk.margin = 16
    if bake_type == "NORMAL":
        bk.normal_space = "TANGENT"
    bpy.ops.object.bake(type=bake_type)
    img.filepath_raw = out_path
    img.file_format = "PNG"
    img.save()
    nt.nodes.remove(node)
    return out_path


def texture_body(low, high, base_low, tex_dir, prefix, albedo_fn, size, names, sss=0.12, extra=None,
                 mouth_color=(0.2, 0.05, 0.05), ao_samples=48, log=print):
    """Repack UDIMs, bake normal + AO from `high`, paint albedo/roughness procedurally.

    names: (head_material, body_material, mouth_material). Returns the three materials.
    """
    import base_body as B
    B.repack_udims(low)
    slots = [p.material_index for p in low.data.polygons]

    def restore():
        for p, mi in zip(low.data.polygons, slots):
            p.material_index = mi
    low.data.materials.clear()
    tmp = [L.principled(f"_tmp{i}", (0.5, 0.5, 0.5)) for i in range(3)]
    for m in tmp:
        low.data.materials.append(m)
    restore()
    L.assign(high, L.principled("_bake", (0.5, 0.5, 0.5)))
    paths_n = {i: os.path.join(tex_dir, f"{prefix}_{k}_normal.png") for i, k in ((0, "head"), (1, "body"), (2, "mouth"))}
    cycles_bake_multi(low, high, paths_n, "NORMAL", size, samples=1)
    log("normal baked")
    paths_ao = {i: os.path.join(tex_dir, f"_{prefix}_{k}_ao.png") for i, k in ((0, "head"), (1, "body"), (2, "mouth"))}
    cycles_bake_multi(low, high, paths_ao, "AO", size // 2, samples=ao_samples)
    log("ao baked")
    mats = []
    for i, key in ((0, "head"), (1, "body"), (2, "mouth")):
        col, rough, cov = evaluate_maps(low, base_low, size, albedo_fn, extra, material_index=i)
        ao = read_png(paths_ao[i])[..., 0]
        ao = np.kron(ao, np.ones((2, 2)))[:size, :size]
        col = col * (0.35 + 0.65 * ao[..., None] ** 1.3)
        rough = np.clip(rough + (1 - ao) * 0.15, 0, 1)
        c_path = os.path.join(tex_dir, f"{prefix}_{key}_albedo.png")
        L.save_rgba(c_path, np.dstack([np.clip(col, 0, 1), np.ones((size, size))]).astype(np.float32))
        r_path = os.path.join(tex_dir, f"{prefix}_{key}_roughness.png")
        L.save_rgba(r_path, np.dstack([rough, rough, rough, np.ones((size, size))]).astype(np.float32))
        mats.append(L.principled(names[i], base_tex=c_path, normal_tex=paths_n[i], rough_tex=r_path, sss=sss,
                                 sss_radius=(1.0, 0.4, 0.25)))
        log(key, "albedo/roughness written")
    low.data.materials.clear()
    for m in mats:
        low.data.materials.append(m)
    restore()
    for m in tmp:
        bpy.data.materials.remove(m)
    return mats


def read_png(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return np.flipud(a.reshape(h, w, 4))
