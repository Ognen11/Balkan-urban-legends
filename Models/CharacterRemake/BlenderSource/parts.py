"""Character parts shared by both legends: eyes, teeth, claws, garments and textures."""
import math
import random

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import base_body as B
import legend_lib as L
from body_warp import smoothstep


# ---------------------------------------------------------------------------
# Generic mesh helpers
# ---------------------------------------------------------------------------

def mesh_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    return obj


def loose_parts(obj):
    """Return list of vertex-index arrays, one per connected component."""
    me = obj.data
    n = len(me.vertices)
    parent = np.arange(n)

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[a] = b
    roots = np.array([find(i) for i in range(n)])
    return [np.nonzero(roots == r)[0] for r in np.unique(roots)]


def delete_verts(obj, idx):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in idx], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


# ---------------------------------------------------------------------------
# Eyes
# ---------------------------------------------------------------------------

def iris_texture(path, size=512, iris_col=(0.45, 0.42, 0.36), clouded=0.0, bloodshot=0.3, seed=4,
                 sclera_col=(0.82, 0.78, 0.70), pupil=0.32, limbal=0.6):
    """Front-projected eye texture: sclera, iris fibres, pupil, limbal ring, veins, cataract haze."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1
    r = np.sqrt(xx ** 2 + yy ** 2)
    ang = np.arctan2(yy, xx)
    img = np.ones((size, size, 3)) * np.array(sclera_col)
    # veins in sclera
    veins = np.zeros((size, size))
    for _ in range(int(30 * bloodshot) + 4):
        a0 = rng.uniform(0, 2 * np.pi)
        wig = rng.uniform(4, 9)
        thick = rng.uniform(0.006, 0.016)
        along = np.clip((r - 0.55) / 0.45, 0, 1)
        da = np.angle(np.exp(1j * (ang - a0 - 0.08 * np.sin(r * wig * 3 + a0))))
        veins = np.maximum(veins, np.exp(-(da * r / thick) ** 2) * along)
    img = img * (1 - veins[..., None] * 0.55 * bloodshot) + veins[..., None] * np.array([0.55, 0.08, 0.06]) * 0.55 * bloodshot
    iris_r = 0.42
    m_iris = smoothstep(iris_r + 0.01, iris_r - 0.01, r)
    fib = 0.5 + 0.5 * np.sin(ang * rng.integers(70, 110) + 3 * np.sin(ang * 13)) * (0.5 + 0.5 * np.sin(r * 40))
    col = np.array(iris_col) * (0.65 + 0.5 * fib[..., None]) * (0.8 + 0.4 * (r / iris_r))[..., None]
    col = col * (1 - smoothstep(iris_r * 0.75, iris_r, r)[..., None] * limbal)  # dark limbal ring
    img = img * (1 - m_iris[..., None]) + col * m_iris[..., None]
    m_pupil = smoothstep(iris_r * pupil + 0.01, iris_r * pupil - 0.01, r)
    img = img * (1 - m_pupil[..., None]) + np.array([0.01, 0.01, 0.012]) * m_pupil[..., None]
    if clouded:
        haze = np.clip(1 - r / 0.55, 0, 1) ** 0.6 * clouded
        milk = np.array([0.55, 0.58, 0.55])
        img = img * (1 - haze[..., None]) + milk * haze[..., None]
    rgba = np.dstack([np.clip(img, 0, 1), np.ones((size, size))]).astype(np.float32)
    L.save_rgba(path, rgba)
    return path


def make_eye(name, center, radius, forward, tex_path, mat_name, roughness=0.05):
    """UV sphere eye with a front-planar UV so the iris texture lands on the cornea."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=radius)
    # bulge the cornea
    for v in bm.verts:
        if v.co.y < -radius * 0.55:
            v.co.y -= radius * 0.12 * ((-v.co.y / radius - 0.55) / 0.45) ** 2
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = (0.5 + l.vert.co.x / (radius * 2.0) * 1.0, 0.5 + l.vert.co.z / (radius * 2.0) * 1.0)
    obj = mesh_obj(name, bm)
    fwd = Vector(forward).normalized()
    rot = Vector((0, -1, 0)).rotation_difference(fwd).to_matrix().to_4x4()
    obj.matrix_world = Matrix.Translation(center) @ rot
    mat = bpy.data.materials.get(mat_name) or L.principled(mat_name, roughness=roughness, base_tex=tex_path, coat=1.0,
                                                           specular=0.7, sss=0.05)
    L.assign(obj, mat)
    return obj


# ---------------------------------------------------------------------------
# Teeth from the CC0 realistic jaw
# ---------------------------------------------------------------------------

def make_teeth(name, front_y, occlusal_z, width, keep=0.45, rot_amount=1.0, seed=9,
               tooth_mat="StainedIvory", gum_mat="Mouth Interior", gum_color=(0.25, 0.06, 0.06)):
    jaw = B.append_objects(["Jaw - Realistic"])[0]
    jaw.parent = None
    jaw.matrix_world = Matrix.Identity(4)
    me = jaw.data
    co = B.get_co(jaw)
    parts = loose_parts(jaw)
    sizes = [len(p) for p in parts]
    rng = random.Random(seed)
    # largest components are gums; the rest are teeth
    order = np.argsort(sizes)[::-1]
    gums = [parts[i] for i in order[:2] if sizes[i] > 3 * np.median(sizes)]
    teeth = [parts[i] for i in range(len(parts)) if not any(parts[i] is g for g in gums)]
    remove = []
    new = co.copy()
    tooth_ids = np.full(len(co), -1)
    for ti, t in enumerate(teeth):
        tooth_ids[t] = ti
        if rng.random() > keep:
            remove.extend(t.tolist())
            continue
        c = co[t].mean(0)
        # rot: shorten some, tilt others, spread gaps
        upper = c[2] > np.median(co[:, 2])
        tip_dir = -1 if upper else 1
        crown = (co[t][:, 2] - c[2]) * tip_dir
        if rng.random() < 0.5 * rot_amount:
            cut = np.percentile(crown, rng.uniform(40, 80))
            sel = crown > cut
            new[t[sel], 2] = c[2] + cut * tip_dir
        ang = math.radians(rng.uniform(-14, 14) * rot_amount)
        R = np.array(Matrix.Rotation(ang, 3, rng.choice("XY")))
        new[t] = (new[t] - c) @ R.T + c
        new[t, 1] += rng.uniform(-0.0015, 0.0015) * rot_amount
    B.set_co(jaw, new)
    # tooth vs gum materials
    jaw.data.materials.clear()
    jaw.data.materials.append(bpy.data.materials.get(tooth_mat) or L.principled(tooth_mat, (0.55, 0.43, 0.25), 0.45))
    jaw.data.materials.append(bpy.data.materials.get(gum_mat) or L.principled(gum_mat, gum_color, 0.3, sss=0.3))
    is_gum = np.zeros(len(co), bool)
    for g in gums:
        is_gum[g] = True
    for p in jaw.data.polygons:
        p.material_index = 1 if is_gum[p.vertices[0]] else 0
    # vertex colour for per-tooth staining is baked into the texture later; store tooth id
    if remove:
        delete_verts(jaw, sorted(set(remove)))
    # place: scale to mouth width, put incisors just behind the lips
    co = B.get_co(jaw)
    s = width / (co[:, 0].max() - co[:, 0].min())
    co = co * s
    co[:, 1] += front_y - co[:, 1].min()
    co[:, 2] += occlusal_z - (co[:, 2].max() + co[:, 2].min()) / 2
    B.set_co(jaw, co)
    jaw.name = name
    jaw.data.name = name
    for p in jaw.data.polygons:
        p.use_smooth = True
    return jaw


# ---------------------------------------------------------------------------
# Claws / nails
# ---------------------------------------------------------------------------

def fingertips(co, wrist, elbow, side_mask, clusters=5, seed=3):
    """Find fingertip positions and directions on a hand with k-means on the distal verts."""
    d = (wrist - elbow) / np.linalg.norm(wrist - elbow)
    along = (co - wrist) @ d
    hand = side_mask & (along > 0.0)
    if hand.sum() < 50:
        return []
    hl = along[hand].max()
    pts = co[hand & (along > hl * 0.45)]
    rng = np.random.default_rng(seed)
    cent = pts[rng.choice(len(pts), clusters, replace=False)]
    for _ in range(40):
        lab = np.argmin(((pts[:, None] - cent[None]) ** 2).sum(2), 1)
        cent = np.array([pts[lab == k].mean(0) if (lab == k).any() else cent[k] for k in range(clusters)])
    tips = []
    for k in range(clusters):
        p = pts[lab == k]
        if len(p) < 5:
            continue
        a = (p - wrist) @ d
        tip = p[np.argmax(a)]
        base = p[a < np.percentile(a, 30)].mean(0)
        direction = tip - base
        direction /= np.linalg.norm(direction)
        tips.append((tip, direction, p))
    return tips


def make_claws(name, tips, length=0.03, width=0.009, curl=0.6, mat_name="Blackthorn"):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    for tip, direction, cl in tips:
        dvec = Vector(direction)
        up = Vector((0, 0, 1)) if abs(dvec.z) < 0.9 else Vector((1, 0, 0))
        side = dvec.cross(up).normalized()
        nrm = side.cross(dvec).normalized()
        # nail sits on the back of the finger: offset towards the outer surface
        base = Vector(tip) - dvec * 0.010
        rings = []
        segs = 6
        for i in range(segs + 1):
            t = i / segs
            w = width * (1 - t) ** 0.8 * 0.5 + 0.0003
            bend = nrm * (-curl * length * t * t * 0.5)
            c = base + dvec * (length * t) + bend
            ring = []
            for j in range(8):
                a = j / 8 * math.tau
                off = side * math.cos(a) * w + nrm * math.sin(a) * w * 0.45
                ring.append(bm.verts.new(c + off))
            rings.append(ring)
        for i in range(segs):
            for j in range(8):
                f = bm.faces.new((rings[i][j], rings[i][(j + 1) % 8], rings[i + 1][(j + 1) % 8], rings[i + 1][j]))
                for l, (u, v) in zip(f.loops, ((j / 8, i / segs), ((j + 1) / 8, i / segs), ((j + 1) / 8, (i + 1) / segs), (j / 8, (i + 1) / segs))):
                    l[uv].uv = (u, v)
        tipv = bm.verts.new(base + dvec * length * 1.03 + nrm * (-curl * length * 0.5))
        for j in range(8):
            bm.faces.new((rings[-1][j], rings[-1][(j + 1) % 8], tipv))
    obj = mesh_obj(name, bm)
    L.assign(obj, bpy.data.materials.get(mat_name) or L.principled(mat_name, (0.20, 0.15, 0.08), 0.35, coat=0.5))
    return obj


# ---------------------------------------------------------------------------
# Tileable fabric textures
# ---------------------------------------------------------------------------

def fabric_textures(out_dir, prefix, kind="linen", size=1024, seed=5, base=(0.55, 0.5, 0.42), dirt=0.6):
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size] / size
    if kind == "linen":
        f = 96
        warp = np.sin(xx * f * 2 * np.pi + L.tile_noise(size, 32, seed, 3) * 3) * 0.5 + 0.5
        weft = np.sin(yy * f * 2 * np.pi + L.tile_noise(size, 32, seed + 1, 3) * 3) * 0.5 + 0.5
        checker = (np.floor(xx * f) + np.floor(yy * f)) % 2
        hgt = np.where(checker > 0, warp, weft) * 0.7 + L.tile_noise(size, 128, seed + 2, 2) * 0.3
        slub = L.tile_noise(size, 6, seed + 3, 3)
        hgt += (np.sin(yy * f * 2 * np.pi * 0.5) > 0.97) * 0.3 * slub
        strength = 3.0
    else:  # coarse wool knit
        f = 40
        cell_x = (xx * f) % 1
        cell_y = (yy * f * 1.5) % 1
        row = np.floor(yy * f * 1.5) % 2
        vx = np.abs(cell_x - 0.5) * 2
        loop = np.exp(-((cell_y - (0.5 + 0.35 * (vx - 0.5) * (1 if True else -1))) / 0.35) ** 2)
        hgt = loop * (1 - vx * 0.6) + L.tile_noise(size, 64, seed, 4) * 0.5
        strength = 5.0
    hgt = hgt.astype(np.float32)
    nrm = L.height_to_normal(hgt, strength)
    n_path = f"{out_dir}/{prefix}_normal.png"
    L.save_rgba(n_path, nrm)
    stains = L.tile_noise(size, 4, seed + 9, 5)
    grime = smoothstep(0.45, 0.75, stains) * dirt
    blotch = L.tile_noise(size, 12, seed + 10, 4)
    col = np.array(base)[None, None] * (0.82 + 0.3 * blotch[..., None]) * (0.85 + 0.15 * hgt[..., None])
    col = col * (1 - grime[..., None] * 0.55) + np.array([0.18, 0.14, 0.09]) * grime[..., None] * 0.55
    c_path = f"{out_dir}/{prefix}_albedo.png"
    L.save_rgba(c_path, np.dstack([np.clip(col, 0, 1), np.ones((size, size))]).astype(np.float32))
    rough = np.clip(0.85 + 0.1 * blotch - grime * 0.15, 0, 1)
    r_path = f"{out_dir}/{prefix}_rough.png"
    L.save_rgba(r_path, np.dstack([rough, rough, rough, np.ones((size, size))]).astype(np.float32))
    return c_path, n_path, r_path


# ---------------------------------------------------------------------------
# Garments: body-hugging shell + cloth-simulated skirt
# ---------------------------------------------------------------------------

def shell_from_body(name, body, vertex_mask_fn, offset=0.008, uv_scale=6.0):
    """Duplicate the faces of `body` where vertex_mask_fn(co) is True and push them out along normals."""
    co = B.get_co(body)
    keep = vertex_mask_fn(co)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    kill = [f for f in bm.faces if not any(keep[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset
    # project UVs (cylindrical around Z) scaled for tiling fabric
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            p = l.vert.co
            l[uv].uv = ((math.atan2(p.x, -p.y) / math.tau + 0.5) * uv_scale, p.z * uv_scale / 1.2)
    return mesh_obj(name, bm)


def skirt_tube(name, z_top, z_bottom, radii_fn, center_fn, rings=48, segs=72, uv_scale=6.0):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    grid = []
    for i in range(rings + 1):
        t = i / rings
        z = z_top + (z_bottom - z_top) * t
        rx, ry = radii_fn(z)
        cx, cy = center_fn(z)
        row = []
        for j in range(segs):
            a = j / segs * math.tau
            row.append(bm.verts.new((cx + math.sin(a) * rx, cy - math.cos(a) * ry, z)))
        grid.append(row)
    for i in range(rings):
        for j in range(segs):
            j2 = (j + 1) % segs
            f = bm.faces.new((grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j]))
            u0, u1 = j / segs * uv_scale, (j + 1) / segs * uv_scale
            v0, v1 = (1 - i / rings) * uv_scale, (1 - (i + 1) / rings) * uv_scale
            for l, c in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                l[uv].uv = c
    obj = mesh_obj(name, bm)
    pin = obj.vertex_groups.new(name="pin")
    top_ids = [v.index for v in obj.data.vertices if v.co.z > z_top - 0.03]
    pin.add(top_ids, 1.0, "REPLACE")
    return obj


def simulate_cloth(cloth_obj, colliders, frames=45, pin_group="pin", mass=0.3, stiffness=15.0, gravity=-9.81,
                   self_collision=False, shrink=0.0):
    sc = bpy.context.scene
    sc.frame_start = 1
    sc.frame_end = frames
    sc.gravity = (0, 0, gravity)
    for c in colliders:
        m = c.modifiers.new("Collision", "COLLISION")
        c.collision.thickness_outer = 0.004
        c.collision.cloth_friction = 8.0
    mod = cloth_obj.modifiers.new("Cloth", "CLOTH")
    s = mod.settings
    s.quality = 8
    s.mass = mass
    s.tension_stiffness = stiffness
    s.compression_stiffness = stiffness
    s.bending_stiffness = 0.4
    s.air_damping = 1.5
    s.shrink_min = shrink
    if pin_group and pin_group in cloth_obj.vertex_groups:
        s.vertex_group_mass = pin_group
    mod.collision_settings.distance_min = 0.004
    mod.collision_settings.use_self_collision = self_collision
    mod.point_cache.frame_start = 1
    mod.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(cloth_obj.evaluated_get(dg))
    old = cloth_obj.data
    cloth_obj.modifiers.clear()
    cloth_obj.data = me
    bpy.data.meshes.remove(old)
    for c in colliders:
        for m in [m for m in c.modifiers if m.type == "COLLISION"]:
            c.modifiers.remove(m)
    sc.frame_set(1)
    return cloth_obj


def tatter_hem(obj, z_cut, amount=0.10, seed=12, holes=0.0):
    """Tear the hem into irregular rags (and optional moth holes) by deleting faces."""
    rng = np.random.default_rng(seed)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    noise_cols = rng.uniform(0, 1, 64)
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        a = (math.atan2(c.x, -c.y) / math.tau + 0.5) * 64
        i0 = int(a) % 64
        t = a - int(a)
        n = noise_cols[i0] * (1 - t) + noise_cols[(i0 + 1) % 64] * t
        jag = (rng.random() - 0.5) * 0.02
        if c.z < z_cut + n * amount + jag:
            kill.append(f)
        elif holes and rng.random() < holes:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def push_hair_outside(obj, bvh, margin=0.005):
    """Move any hair-card vertex that is inside (or grazing) the body out along the surface normal.
    Unlike guide collision this also catches the card edges, which stick out sideways from the guide."""
    co = B.get_co(obj)
    moved = 0
    for i, p in enumerate(co):
        loc, n, _, dist = bvh.find_nearest(Vector(p), 0.05)
        if loc is None:
            continue
        side = (Vector(p) - loc).dot(n)
        if side < margin:
            co[i] = np.array(loc + n * margin)
            moved += 1
    B.set_co(obj, co)
    return moved


def push_outside(obj, bvh, margin):
    """Move vertices that are inside (or closer than margin to) the collider surface out along its normal."""
    co = B.get_co(obj)
    for i, p in enumerate(co):
        loc, n, _, dist = bvh.find_nearest(Vector(p))
        if loc is None:
            continue
        side = (Vector(p) - loc).dot(n)
        if side < margin:
            co[i] = np.array(loc + n * margin)
    B.set_co(obj, co)


def bark_textures(out_dir, prefix, size=1024, seed=9):
    """Tileable blackthorn bark: vertical furrows, lenticels, lichen blotches."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size] / size
    furrow = L.tile_noise(size, 24, seed, 4)
    stretched = np.repeat(L.tile_noise(size, 6, seed + 1, 5)[:, :1], size, axis=1)  # long vertical runs
    hgt = 0.6 * np.abs(np.sin((xx * 18 + furrow * 2.5) * np.pi)) + 0.25 * L.tile_noise(size, 64, seed + 2, 3)
    hgt = hgt + 0.15 * stretched
    # lenticels: small horizontal dashes typical of blackthorn bark
    dots = np.zeros((size, size), np.float32)
    for _ in range(900):
        y, x = rng.integers(0, size, 2)
        dots[y, (x + np.arange(-6, 7)) % size] = 1.0
    hgt = hgt + L._blur(dots, 1) * 0.6
    nrm = L.height_to_normal(hgt.astype(np.float32), 6.0)
    n_path = f"{out_dir}/{prefix}_normal.png"
    L.save_rgba(n_path, nrm)
    lichen = smoothstep(0.62, 0.8, L.tile_noise(size, 8, seed + 3, 5))
    col = np.array([0.075, 0.055, 0.045])[None, None] * (0.7 + 0.6 * hgt[..., None])
    col = col * (1 - lichen[..., None] * 0.6) + np.array([0.28, 0.30, 0.22]) * lichen[..., None] * 0.6
    c_path = f"{out_dir}/{prefix}_albedo.png"
    L.save_rgba(c_path, np.dstack([np.clip(col, 0, 1), np.ones((size, size))]).astype(np.float32))
    rough = np.clip(0.75 + 0.2 * (1 - hgt) * 0.5, 0, 1)
    r_path = f"{out_dir}/{prefix}_rough.png"
    L.save_rgba(r_path, np.dstack([rough, rough, rough, np.ones((size, size))]).astype(np.float32))
    return c_path, n_path, r_path


def make_staff(name, length=1.55, seed=7):
    """Crooked blackthorn staff along +Z from the origin: knotted shaft, bent crook and thorny knob at the top."""
    rng = np.random.default_rng(seed)
    n = 40
    pts = []
    off = np.zeros(2)
    for i in range(n + 1):
        t = i / n
        off = off + rng.normal(0, 0.006, 2)
        off *= 0.92
        p = np.array([off[0], off[1], t * length])
        if t > 0.86:  # crook: the top bends forward and over
            k = (t - 0.86) / 0.14
            p[1] -= 0.09 * k ** 1.6
            p[2] -= 0.05 * k ** 2
        pts.append(p)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    segs = 12
    rings = []
    for i, p in enumerate(pts):
        t = i / n
        tang = pts[min(i + 1, n)] - pts[max(i - 1, 0)]
        tang = Vector(tang).normalized()
        side = tang.cross(Vector((1, 0, 0)))
        if side.length < 1e-3:
            side = tang.cross(Vector((0, 1, 0)))
        side.normalize()
        up = tang.cross(side).normalized()
        r = 0.014 + 0.008 * t + 0.006 * np.exp(-((t - 0.95) / 0.04) ** 2)
        knot = 0.004 * max(0.0, np.sin(t * 37.0 + 1.3)) ** 6
        ring = []
        for j in range(segs):
            a = j / segs * math.tau
            bump = 1 + 0.08 * math.sin(a * 3 + t * 20) + knot / r * max(0.0, math.cos(a - t * 9))
            ring.append(bm.verts.new(Vector(p) + (side * math.cos(a) + up * math.sin(a)) * r * bump))
        rings.append(ring)
    for i in range(n):
        for j in range(segs):
            j2 = (j + 1) % segs
            f = bm.faces.new((rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j]))
            for l, (u, v) in zip(f.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                l[uv].uv = (u / segs, v / n * length * 4)
    for ring, cap in ((rings[0], Vector(pts[0]) - Vector((0, 0, 0.004))), (rings[-1], Vector(pts[-1]) + Vector((0, -0.01, 0)))):
        c = bm.verts.new(cap)
        for j in range(segs):
            bm.faces.new((ring[j], ring[(j + 1) % segs], c) if ring is rings[-1] else (ring[(j + 1) % segs], ring[j], c))
    # thorns along the upper third and on the knob
    for k in range(14):
        i = int(rng.uniform(0.55, 0.98) * n)
        p = Vector(pts[i])
        a = rng.uniform(0, math.tau)
        d = Vector((math.cos(a), math.sin(a), rng.uniform(0.2, 0.7))).normalized()
        base_r = 0.0035
        b0 = [bm.verts.new(p + d * 0.015 + Vector((math.cos(q), math.sin(q), 0)) * base_r) for q in (0, 2.1, 4.2)]
        tip = bm.verts.new(p + d * (0.015 + rng.uniform(0.012, 0.025)))
        for q in range(3):
            bm.faces.new((b0[q], b0[(q + 1) % 3], tip))
    return mesh_obj(name, bm)


def torso_collider(body, base_co):
    """Copy of the body without arms, so long skirts don't get pushed around by hanging A-pose arms."""
    import body_warp as W
    keep = W.arm_weight(base_co) < 0.15
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context="VERTS")
    obj = mesh_obj("_torso_collider", bm)
    obj.matrix_world = body.matrix_world
    return obj


def solidify(obj, thickness=0.003):
    m = obj.modifiers.new("Solidify", "SOLIDIFY")
    m.thickness = thickness
    m.offset = 1.0
    m.use_rim = True
    return m


def apply_modifiers(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    old = obj.data
    obj.modifiers.clear()
    obj.data = me
    if old.users == 0:
        bpy.data.meshes.remove(old)
