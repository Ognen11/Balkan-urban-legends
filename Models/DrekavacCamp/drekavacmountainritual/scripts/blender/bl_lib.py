# Procedural ruin geometry library (runs inside Blender).
# All construction happens in Godot coordinates (x right, y up, z toward the palace entrance);
# meshes are rotated to Blender axes right before they become objects, so the glTF export
# lands back in Godot space with identity transforms.
import bpy, bmesh, math, random, json, os
from mathutils import Vector, Matrix, noise

G2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

GROUND = [lambda x, z: 0.0]

def terrain_rel(x, z):
    """Ground height under a point in the current build frame (set GROUND[0] per structure)."""
    return GROUND[0](x, z)

def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a))) if b != a else (1.0 if x >= b else 0.0)
    return t * t * (3 - 2 * t)

class Frame:
    __slots__ = ("o", "u", "v", "w", "tu", "tv", "off", "mode", "cell", "ext")
    def __init__(self, o, u, v, w, tu, tv, off=(0.0, 0.0), mode="tile", cell=None, ext=None):
        self.o = Vector(o); self.u = Vector(u).normalized(); self.v = Vector(v).normalized(); self.w = Vector(w).normalized()
        self.tu = tu; self.tv = tv; self.off = off; self.mode = mode; self.cell = cell
        self.ext = ext if ext is not None else (tu, tv, tu)

PRESETS = {
    # name: (moss_up, moss_low, damp_low, damp_all, ao_low, moss_noise_scale)
    "ext": (0.85, 0.35, 0.55, 0.0, 0.25, 0.35),
    "int": (0.25, 0.05, 0.30, 0.0, 0.35, 0.45),
    "vault": (0.30, 0.25, 0.70, 0.45, 0.45, 0.6),
    "floor": (0.35, 0.0, 0.0, 0.15, 0.0, 0.5),
    "court": (0.75, 0.0, 0.0, 0.25, 0.0, 0.4),
    "rubble": (0.9, 0.3, 0.3, 0.2, 0.25, 0.5),
    "wood": (0.15, 0.0, 0.3, 0.1, 0.2, 0.5),
    "metal": (0.0, 0.0, 0.2, 0.0, 0.1, 0.5),
    "clean": (0.0, 0.0, 0.0, 0.0, 0.0, 0.5),
}

class Builder:
    """One output object: bmesh in Godot space with per-face material, uv frame and mask preset."""
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.lf = self.bm.faces.layers.int.new("frame")
        self.lp = self.bm.faces.layers.int.new("preset")
        self.frames = []
        self.mats = []
        self.preset_names = list(PRESETS)
        self.ground = {}  # optional per-builder ground function

    def mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def frame(self, fr):
        self.frames.append(fr)
        return len(self.frames) - 1

    def face(self, pts, normal_hint, mat, fid, preset="ext"):
        vs = [self.bm.verts.new(Vector(p)) for p in pts]
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return None
        f.normal_update()
        if normal_hint is not None and f.normal.dot(Vector(normal_hint)) < 0:
            f.normal_flip()
        f.material_index = self.mat(mat)
        f[self.lf] = fid
        f[self.lp] = self.preset_names.index(preset)
        return f

    # ---------- primitives ----------
    def box(self, center, size, yaw=0.0, mat="PR_FortWall", preset="ext", tile=(2.0, 2.0), frame=None, rot=None, skip=()):
        """Axis box rotated by yaw (deg) about Y (and optional extra rotation matrix). Faces in skip ('top','bottom',...) omitted."""
        c = Vector(center); sx, sy, sz = size
        R = Matrix.Rotation(math.radians(yaw), 3, "Y")
        if rot is not None:
            R = R @ rot
        ax = R @ Vector((1, 0, 0)); ay = R @ Vector((0, 1, 0)); az = R @ Vector((0, 0, 1))
        hx, hy, hz = ax * sx / 2, ay * sy / 2, az * sz / 2
        if frame is None:
            fid = self.frame(Frame(c - hx - hy - hz, ax, ay, az, tile[0], tile[1], (random.random(), random.random())))
        else:
            fid = frame
        def q(a, b, cc, d, n, tag):
            if tag in skip:
                return
            self.face([a, b, cc, d], n, mat, fid, preset)
        P = lambda i, j, k: c + hx * i + hy * j + hz * k
        q(P(-1,-1,1), P(1,-1,1), P(1,1,1), P(-1,1,1), az, "front")
        q(P(1,-1,-1), P(-1,-1,-1), P(-1,1,-1), P(1,1,-1), -az, "back")
        q(P(1,-1,1), P(1,-1,-1), P(1,1,-1), P(1,1,1), ax, "right")
        q(P(-1,-1,-1), P(-1,-1,1), P(-1,1,1), P(-1,1,-1), -ax, "left")
        q(P(-1,1,1), P(1,1,1), P(1,1,-1), P(-1,1,-1), ay, "top")
        q(P(-1,-1,-1), P(1,-1,-1), P(1,-1,1), P(-1,-1,1), -ay, "bottom")
        return fid

    def stone(self, center, size, yaw=0.0, pitch=0.0, roll=0.0, chamfer=0.03, jitter=0.02, mat="PR_FortWall", preset="rubble", cell_mode=None):
        """Chamfered, slightly irregular block (convex hull) - for loose masonry, steps, voussoirs."""
        c = Vector(center); sx, sy, sz = size
        R = (Matrix.Rotation(math.radians(yaw), 3, "Y") @ Matrix.Rotation(math.radians(pitch), 3, "X") @ Matrix.Rotation(math.radians(roll), 3, "Z"))
        pts = []
        ch = min(chamfer, sx * 0.3, sy * 0.3, sz * 0.3)
        for i in (-1, 1):
            for j in (-1, 1):
                for k in (-1, 1):
                    corner = Vector((i * sx / 2, j * sy / 2, k * sz / 2))
                    for axis in range(3):
                        p = corner.copy()
                        p[axis] -= (i, j, k)[axis] * ch
                        p += Vector((random.uniform(-jitter, jitter) for _ in range(3)))
                        pts.append(c + R @ p)
        vs = [self.bm.verts.new(p) for p in pts]
        res = bmesh.ops.convex_hull(self.bm, input=vs)
        faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
        dead = set()
        for g in list(res.get("geom_interior", [])) + list(res.get("geom_unused", [])):
            if isinstance(g, bmesh.types.BMVert) and g.is_valid and not g.link_faces:
                dead.add(g)
        for g in dead:
            if g.is_valid:
                self.bm.verts.remove(g)
        ax = R @ Vector((1, 0, 0)); ay = R @ Vector((0, 1, 0)); az = R @ Vector((0, 0, 1))
        cell = cell_mode
        fid = self.frame(Frame(c - ax * sx / 2 - ay * sy / 2 - az * sz / 2, ax, ay, az, 2.0, 2.0,
                               (random.random(), random.random()), "cell" if cell else "tile", cell, (sx, sy, sz)))
        mi = self.mat(mat); pi = self.preset_names.index(preset)
        for f in faces:
            f.normal_update()
            if f.normal.dot(f.calc_center_median() - c) < 0:
                f.normal_flip()
            f.material_index = mi; f[self.lf] = fid; f[self.lp] = pi
        return faces

    def extrude_poly(self, poly, origin, u, w, t, mat, preset="ext", frame=None, tile=(4.0, 4.0), vorigin=None, caps=True, sides=True):
        """poly: list of (s, y) in the plane spanned by u (horizontal) and world up; extruded along w from -t/2..t/2."""
        o = Vector(origin); u = Vector(u).normalized(); w = Vector(w).normalized(); up = Vector((0, 1, 0))
        clean = []
        for pnt in poly:
            if clean and abs(clean[-1][0] - pnt[0]) < 2e-3 and abs(clean[-1][1] - pnt[1]) < 2e-3:
                continue
            clean.append(pnt)
        while len(clean) > 2 and abs(clean[0][0] - clean[-1][0]) < 2e-3 and abs(clean[0][1] - clean[-1][1]) < 2e-3:
            clean.pop()
        # drop collinear middle points (keeps ngons well-formed for triangulation)
        poly = []
        n0 = len(clean)
        for i in range(n0):
            a, b_, c_ = clean[i - 1], clean[i], clean[(i + 1) % n0]
            cr = (b_[0] - a[0]) * (c_[1] - b_[1]) - (b_[1] - a[1]) * (c_[0] - b_[0])
            if abs(cr) < 1e-7 and ((b_[0] - a[0]) * (c_[0] - b_[0]) + (b_[1] - a[1]) * (c_[1] - b_[1])) > 0:
                continue
            poly.append(b_)
        if len(poly) < 3:
            return frame
        area = 0.0
        for i in range(len(poly)):
            a, b = poly[i], poly[(i + 1) % len(poly)]
            area += a[0] * b[1] - b[0] * a[1]
        if area < 0:
            poly = list(reversed(poly))
        if frame is None:
            vo = vorigin if vorigin is not None else 0.0
            frame = self.frame(Frame(Vector((o.x, vo, o.z)) - w * t / 2, u, up, w, tile[0], tile[1]))
        P = lambda s, y, d: Vector((o.x, 0, o.z)) + u * s + up * y + w * d
        front = [P(s, y, t / 2) for s, y in poly]
        back = [P(s, y, -t / 2) for s, y in poly]
        if caps:
            self.face(front, w, mat, frame, preset)
            self.face(list(reversed(back)), -w, mat, frame, preset)
        if sides:
            n = len(poly)
            for i in range(n):
                a, b = poly[i], poly[(i + 1) % n]
                ds, dy = b[0] - a[0], b[1] - a[1]
                if abs(ds) + abs(dy) < 1e-6:
                    continue
                nrm = (u * dy - up * ds).normalized()
                self.face([P(a[0], a[1], t / 2), P(a[0], a[1], -t / 2), P(b[0], b[1], -t / 2), P(b[0], b[1], t / 2)], nrm, mat, frame, preset)
        return frame

    def quad_grid(self, x0, z0, x1, z1, y_fn, step, mat, preset="floor", tile=(3.0, 3.0), holes=(), normal_up=True, yaw_frame=0.0, keep=None):
        """Displaced ground/floor plane from x0..x1, z0..z1. holes: list of (cx, cz, r) skipped cells."""
        nx = max(1, int(round((x1 - x0) / step))); nz = max(1, int(round((z1 - z0) / step)))
        fid = self.frame(Frame((x0, 0, z0), (1, 0, 0), (0, 0, 1), (0, 1, 0), tile[0], tile[1], (random.random(), random.random())))
        grid = {}
        def V(i, j):
            key = (i, j)
            if key not in grid:
                x = x0 + (x1 - x0) * i / nx; z = z0 + (z1 - z0) * j / nz
                grid[key] = self.bm.verts.new(Vector((x, y_fn(x, z), z)))
            return grid[key]
        mi = self.mat(mat); pi = self.preset_names.index(preset)
        for i in range(nx):
            for j in range(nz):
                cx = x0 + (x1 - x0) * (i + 0.5) / nx; cz = z0 + (z1 - z0) * (j + 0.5) / nz
                skip = False
                for hx, hz, hr in holes:
                    rr = hr * (0.75 + 0.5 * noise.noise(Vector((cx * 1.3, cz * 1.3, hr * 7.0))))
                    if (cx - hx) ** 2 + (cz - hz) ** 2 < rr * rr:
                        skip = True
                        break
                if skip or (keep is not None and not keep(cx, cz)):
                    continue
                f = self.bm.faces.new([V(i, j), V(i, j + 1), V(i + 1, j + 1), V(i + 1, j)])
                f.normal_update()
                if (f.normal.y < 0) == normal_up:
                    f.normal_flip()
                f.material_index = mi; f[self.lf] = fid; f[self.lp] = pi
        return fid

    def cylinder(self, base, radius, height, segs=12, mat="PR_FortTrim", preset="ext", top_fn=None, cap_top=True, cap_bottom=False, taper=1.0, tile=(1.0, 2.0), rot=None, vr=None):
        """Vertical cylinder (optionally broken top via top_fn(angle)->height). Smooth sides."""
        b = Vector(base)
        R = rot if rot is not None else Matrix.Identity(3)
        circ = 2 * math.pi * radius
        fid = self.frame(Frame(b, (1, 0, 0), (0, 1, 0), (0, 0, 1), circ / max(1, round(circ / tile[0])), tile[1], (random.random(), 0.0), "cyl", vr, (tile[0], max(0.01, height), 0)))
        mi = self.mat(mat); pi = self.preset_names.index(preset)
        ring_b, ring_t = [], []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            h = top_fn(a) if top_fn else height
            d = Vector((math.cos(a), 0, math.sin(a)))
            ring_b.append(self.bm.verts.new(b + R @ (d * radius)))
            ring_t.append(self.bm.verts.new(b + R @ (d * radius * taper + Vector((0, h, 0)))))
        faces = []
        for k in range(segs):
            k2 = (k + 1) % segs
            f = self.bm.faces.new([ring_b[k], ring_b[k2], ring_t[k2], ring_t[k]])
            f.normal_update()
            mid = (ring_b[k].co + ring_t[k2].co) / 2
            axis_pt = b + R @ Vector((0, (mid - b).dot(R @ Vector((0, 1, 0))), 0))
            if f.normal.dot(mid - axis_pt) < 0:
                f.normal_flip()
            f.smooth = True
            faces.append(f)
        if cap_top:
            f = self.bm.faces.new(ring_t)
            f.normal_update()
            if f.normal.dot(R @ Vector((0, 1, 0))) < 0:
                f.normal_flip()
            faces.append(f)
        if cap_bottom:
            f = self.bm.faces.new(list(reversed(ring_b)))
            f.normal_update()
            if f.normal.dot(R @ Vector((0, -1, 0))) < 0:
                f.normal_flip()
            faces.append(f)
        for f in faces:
            f.material_index = mi; f[self.lf] = fid; f[self.lp] = pi
        return faces

    # ---------- finishing ----------
    def finalize(self, collection, seed=0):
        bm = self.bm
        uvl = bm.loops.layers.uv.new("UVMap")
        coll = bm.loops.layers.color.new("Col")
        presets = [PRESETS[n] for n in self.preset_names]
        for f in bm.faces:
            fr = self.frames[f[self.lf]]
            pr = presets[f[self.lp]]
            n = f.normal
            # projection choice relative to the frame
            du, dv, dw = abs(n.dot(fr.u)), abs(n.dot(fr.v)), abs(n.dot(fr.w))
            for loop in f.loops:
                p = loop.vert.co
                rel = p - fr.o
                if fr.mode == "cyl":
                    ang = math.atan2(rel.z, rel.x)
                    s = (ang + math.pi) * (math.hypot(rel.x, rel.z)) / fr.tu if abs(n.y) < 0.7 else rel.x / fr.tu
                    if fr.cell:
                        v0, v1 = fr.cell
                        t = v0 + (v1 - v0) * min(1.0, max(0.0, rel.y / fr.ext[1])) if abs(n.y) < 0.7 else v0 + (v1 - v0) * (0.5 + 0.5 * rel.z / max(0.01, fr.ext[1]))
                        loop[uvl].uv = (s * 0.5 + fr.off[0], t)
                    else:
                        t = rel.y / fr.tv if abs(n.y) < 0.7 else rel.z / fr.tu
                        loop[uvl].uv = (s + fr.off[0], t + fr.off[1])
                else:
                    if dw >= du and dw >= dv:
                        a, b = rel.dot(fr.u), rel.dot(fr.v); ea, eb = fr.ext[0], fr.ext[1]
                    elif du >= dv:
                        a, b = rel.dot(fr.w), rel.dot(fr.v); ea, eb = fr.ext[2], fr.ext[1]
                    else:
                        a, b = rel.dot(fr.u), rel.dot(fr.w); ea, eb = fr.ext[0], fr.ext[2]
                    if fr.mode == "cell" and fr.cell:
                        cx0, cy0, cw, chh = fr.cell
                        loop[uvl].uv = (cx0 + cw * min(1.0, max(0.0, a / max(1e-3, ea))), cy0 + chh * min(1.0, max(0.0, b / max(1e-3, eb))))
                    else:
                        loop[uvl].uv = (a / fr.tu + fr.off[0], b / fr.tv + fr.off[1])
                # masks: R moss, G damp, B ambient occlusion
                g = terrain_rel(p.x, p.z)
                hab = p.y - g
                nz = noise.noise(Vector((p.x * pr[5], p.y * pr[5], p.z * pr[5] + seed)))
                nz2 = noise.noise(Vector((p.x * 1.7, p.y * 1.7, p.z * 1.7 - seed)))
                up = max(0.0, n.y)
                moss = pr[0] * smoothstep(0.35, 0.9, up) * (0.55 + 0.6 * nz) + pr[1] * (1 - smoothstep(0.0, 1.1, hab)) * (0.5 + 0.5 * nz2)
                damp = pr[2] * (1 - smoothstep(0.0, 1.8, hab)) + pr[3] * (0.6 + 0.4 * nz2)
                ao = 1.0 - pr[4] * (1 - smoothstep(0.0, 0.9, hab)) - 0.18 * max(0.0, -n.y)
                loop[coll] = (min(1, max(0, moss)), min(1, max(0, damp)), min(1, max(0.2, ao)), 1.0)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
        bmesh.ops.transform(bm, matrix=G2B, verts=bm.verts)
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(get_mat(m))
        try:
            me.set_sharp_from_angle(angle=math.radians(32))
        except Exception:
            pass
        if me.color_attributes:
            me.color_attributes.active_color = me.color_attributes[0]
            try:
                me.color_attributes.render_color_index = 0
            except Exception:
                pass
        ob = bpy.data.objects.new(self.name, me)
        collection.objects.link(ob)
        return ob


# ---------- materials (names map to Godot .tres; textures only for Blender previews) ----------
TEX_ROOT = "/home/claude/ognen11/balkan-urban-legends"
MAT_TEX = {}

def get_mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    tex = MAT_TEX.get(name)
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if tex and bsdf:
        try:
            img = bpy.data.images.load(os.path.join(TEX_ROOT, tex[0]), check_existing=True)
            tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = img
            vc = nt.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Col"
            sep = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(vc.outputs["Color"], sep.inputs["Color"])
            mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MIX"
            nt.links.new(sep.outputs[0], mix.inputs["Factor"])
            nt.links.new(tn.outputs["Color"], mix.inputs[6])
            mix.inputs[7].default_value = (0.13, 0.16, 0.05, 1)
            mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"
            mul.inputs["Factor"].default_value = 1.0
            nt.links.new(mix.outputs[2], mul.inputs[6])
            nt.links.new(sep.outputs[2], mul.inputs[7])
            nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
            bsdf.inputs["Roughness"].default_value = tex[1] if len(tex) > 1 else 0.9
        except Exception as e:
            print("preview tex fail", name, e)
    elif bsdf:
        bsdf.inputs["Base Color"].default_value = (0.5, 0.5, 0.5, 1)
    return m


# ---------- architecture helpers ----------
def profile_flat(L, y):
    return [(0.0, y), (L, y)]

def profile_broken(L, base_top, segments, rng, step_w=(0.25, 0.65), step_h=0.35):
    """Top profile with masonry break-outs. segments: list of (u0, u1, depth) where the wall top drops by ~depth
    in a stepped, ragged way. Returns polyline [(u,y)...] with vertical steps."""
    pts = [(0.0, base_top)]
    u = 0.0
    events = sorted(segments)
    for (a, b, depth) in events:
        a = max(a, u)
        if b <= a:
            continue
        # steps down
        cur = base_top
        s = a
        mid = (a + b) / 2
        pts.append((s, base_top))
        while s < b - 0.05:
            w = rng.uniform(*step_w)
            s2 = min(b, s + w)
            # target depth follows a rounded trough
            tt = 1.0 - abs((s2 + s) / 2 - mid) / max(0.01, (b - a) / 2)
            target = base_top - depth * (0.35 + 0.65 * math.sin(tt * math.pi / 2)) + rng.uniform(-step_h, step_h) * 0.5
            target = min(base_top, round(target / 0.18) * 0.18 + rng.uniform(-0.04, 0.04))
            pts.append((s, target))
            pts.append((s2, target))
            cur = target
            s = s2
        pts.append((b, base_top))
        u = b
    pts.append((L, base_top))
    # remove duplicates/backtracks
    out = []
    for p in pts:
        if out and abs(out[-1][0] - p[0]) < 1e-6 and abs(out[-1][1] - p[1]) < 1e-6:
            continue
        out.append(p)
    return out

def profile_sample(profile, u):
    best = None
    for i in range(len(profile) - 1):
        (a, ya), (b, yb) = profile[i], profile[i + 1]
        if a - 1e-6 <= u <= b + 1e-6 and b > a:
            return ya + (yb - ya) * (u - a) / (b - a)
        if abs(a - u) < 1e-6:
            best = ya
    return best if best is not None else profile[-1][1]

def profile_clip(profile, ua, ub):
    """Return the part of the profile between ua..ub (inclusive, with interpolated ends), left to right."""
    out = [(ua, profile_sample(profile, ua))]
    for (u, y) in profile:
        if ua + 1e-6 < u < ub - 1e-6:
            out.append((u, y))
    out.append((ub, profile_sample(profile, ub)))
    # vertical steps exactly at ua or ub: keep the inner value
    return out

def arch_curve(u0, u1, spring, kind, n=10):
    """Points (u,y) along the opening top from u0 to u1."""
    w = u1 - u0; c = (u0 + u1) / 2
    if kind == "flat":
        return [(u0, spring), (u1, spring)]
    pts = []
    if kind == "round":
        r = w / 2
        for i in range(n + 1):
            a = math.pi - math.pi * i / n
            pts.append((c + r * math.cos(a), spring + r * math.sin(a)))
        return pts
    # pointed (equilateral-ish, 0.85 of span radius)
    r = w * 0.85
    left_center = u0 + r; right_center = u1 - r
    apex_u = c
    apex_y = spring + math.sqrt(max(0.0, r * r - (apex_u - left_center) ** 2))
    a0 = math.pi; a1 = math.atan2(apex_y - spring, apex_u - left_center)
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        pts.append((left_center + r * math.cos(a), spring + r * math.sin(a)))
    b0 = math.atan2(apex_y - spring, apex_u - right_center); b1 = 0.0
    for i in range(1, n + 1):
        a = b0 + (b1 - b0) * i / n
        pts.append((right_center + r * math.cos(a), spring + r * math.sin(a)))
    return pts

def arch_apex(u0, u1, spring, kind):
    return max(y for _, y in arch_curve(u0, u1, spring, kind, 12))

def offset_curve(pts, d):
    """Offset an arch polyline outward (upward/away from the opening) by d."""
    out = []
    n = len(pts)
    for i in range(n):
        a = pts[max(0, i - 1)]; b = pts[min(n - 1, i + 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        L = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / L, tx / L
        if ny < 0:
            nx, ny = -nx, -ny
        out.append((pts[i][0] + nx * d, pts[i][1] + ny * d))
    return out

TRIM_CELLS = [(k * 0.125 + 0.004, 0.25 + r * 0.125 + 0.004, 0.117, 0.117) for k in range(8) for r in range(3)]


class Collider:
    """Collision boxes recorded alongside the geometry (Godot coords)."""
    def __init__(self):
        self.boxes = []
    def box(self, center, size, yaw=0.0, tag="", rot=None):
        e = {"c": [round(v, 4) for v in center], "s": [round(v, 4) for v in size], "yaw": round(yaw, 3), "tag": tag}
        if rot is not None:
            e["rot"] = [round(v, 4) for v in rot]  # (pitch_deg, yaw_deg, roll_deg)
        self.boxes.append(e)
    def cyl(self, center, radius, height, tag=""):
        self.boxes.append({"cyl": True, "c": [round(v, 4) for v in center], "r": round(radius, 4), "h": round(height, 4), "tag": tag})


def wall(b, col, p0, p1, base, thick, profile, openings=(), mat="PR_FortWall", preset="ext", tile=(4.0, 4.5),
         trim="PR_FortTrim", jamb=0.32, ring=0.38, rng=None, loose=0.6, coll_min=None, coll=True, missing_vous=(),
         face_mats=None, ground_v=None):
    """Masonry wall from p0 to p1 (x,z). profile: top polyline in u. openings: dicts u0,u1,sill,spring,kind.
    face_mats: optional (front_mat, back_mat) for interior plaster on one side (front = +w side)."""
    rng = rng or random.Random(7)
    p0 = Vector((p0[0], 0, p0[1])); p1 = Vector((p1[0], 0, p1[1]))
    d = p1 - p0; L = d.length; u = d.normalized(); w = Vector((-u.z, 0, u.x))  # left normal
    vo = ground_v if ground_v is not None else base
    fid = b.frame(Frame(Vector((p0.x, vo, p0.z)) - w * thick / 2, u, (0, 1, 0), w, tile[0], tile[1], (rng.random(), 0.0)))
    ops = sorted(openings, key=lambda o: o["u0"])
    cuts = [0.0]
    for o in ops:
        cuts += [o["u0"] - jamb, o["u1"] + jamb]
    cuts.append(L)
    def emit(poly):
        if face_mats:
            # front/back faces with different materials: extrude without caps, then add caps separately
            b.extrude_poly(poly, p0, u, w, thick, mat, preset, frame=fid, caps=False)
            fm, bmm = face_mats
            o = Vector((p0.x, 0, p0.z)); up = Vector((0, 1, 0))
            P = lambda s, y, dd: o + u * s + up * y + w * dd
            pc = []
            for pnt in poly:
                if pc and abs(pc[-1][0] - pnt[0]) < 2e-3 and abs(pc[-1][1] - pnt[1]) < 2e-3:
                    continue
                pc.append(pnt)
            while len(pc) > 2 and abs(pc[0][0] - pc[-1][0]) < 2e-3 and abs(pc[0][1] - pc[-1][1]) < 2e-3:
                pc.pop()
            if len(pc) < 3:
                return
            area = sum(pc[i][0] * pc[(i + 1) % len(pc)][1] - pc[(i + 1) % len(pc)][0] * pc[i][1] for i in range(len(pc)))
            pp = pc if area > 0 else list(reversed(pc))
            b.face([P(s, y, thick / 2) for s, y in pp], w, fm, fid, "int" if fm == "PR_Plaster" else preset)
            b.face([P(s, y, -thick / 2) for s, y in reversed(pp)], -w, bmm, fid, "int" if bmm == "PR_Plaster" else preset)
        else:
            b.extrude_poly(poly, p0, u, w, thick, mat, preset, frame=fid)
    profile = [(pu, max(py, base + 0.12)) for (pu, py) in profile]
    # piers
    for i in range(0, len(cuts), 2):
        ua, ub = cuts[i], cuts[i + 1]
        if ub - ua < 0.02:
            continue
        top = profile_clip(profile, ua, ub)
        poly = [(ua, base), (ub, base)] + list(reversed(top))
        emit(poly)
        if coll:
            ymin = min(y for _, y in top)
            h = max(ymin, coll_min if coll_min is not None else ymin) - base
            c = p0 + u * ((ua + ub) / 2)
            col.box((c.x, base + h / 2, c.z), (ub - ua, h, thick), math.degrees(math.atan2(-u.z, u.x)), "wall")
    # openings
    for o in ops:
        u0, u1 = o["u0"], o["u1"]; sill = o.get("sill", base); spring = o["spring"]; kind = o.get("kind", "pointed")
        # below sill
        if sill - base > 0.02:
            emit([(u0 - jamb, base), (u1 + jamb, base), (u1 + jamb, sill), (u0 - jamb, sill)])
            if coll:
                c = p0 + u * ((u0 + u1) / 2)
                col.box((c.x, (base + sill) / 2, c.z), (u1 - u0 + 2 * jamb, sill - base, thick), math.degrees(math.atan2(-u.z, u.x)), "wall")
        curve = arch_curve(u0, u1, spring, kind, 12)
        outer = offset_curve(curve, ring) if kind != "flat" else [(u0 - jamb, spring + ring), (u1 + jamb, spring + ring)]
        apex = max(y for _, y in outer)
        top = profile_clip(profile, u0 - jamb, u1 + jamb)
        if min(y for _, y in top) > apex + 0.15 and not o.get("open_top"):
            if kind == "flat":
                bottom = [(u0 - jamb, spring + ring), (u1 + jamb, spring + ring)]
            else:
                inner_pts = [p for p in outer if u0 - jamb + 1e-3 < p[0] < u1 + jamb - 1e-3]
                bottom = [(u0 - jamb, spring)] + inner_pts + [(u1 + jamb, spring)]
            poly = bottom + list(reversed(top))
            emit(poly)
            if coll:
                c = p0 + u * ((u0 + u1) / 2)
                ymin = min(y for _, y in top)
                col.box((c.x, (apex + ymin) / 2, c.z), (u1 - u0 + 2 * jamb, max(0.1, ymin - apex), thick), math.degrees(math.atan2(-u.z, u.x)), "wall")
        # jamb stones
        yaw = math.degrees(math.atan2(-u.z, u.x))
        for side, uu in ((0, u0 - jamb / 2), (1, u1 + jamb / 2)):
            y = sill
            k = 0
            while y < spring - 0.05:
                hh = min(spring - y, rng.uniform(0.34, 0.5))
                if y + hh > profile_sample(profile, uu) - 0.04:
                    break
                longer = (k % 2 == 0)
                wdt = jamb + (0.12 if longer else 0.0)
                c = p0 + u * (uu + (-0.06 if side == 0 else 0.06) * (1 if longer else 0))
                b.stone((c.x, y + hh / 2, c.z), (wdt, hh - 0.012, thick + 0.05), yaw=yaw, chamfer=0.025, jitter=0.006,
                        mat=trim, preset=preset, cell_mode=rng.choice(TRIM_CELLS))
                y += hh; k += 1
        if kind != "flat":
            # voussoirs between curve and outer
            n = max(5, int(len(curve) * 0.9))
            segs = []
            total = 0.0
            for i in range(len(curve) - 1):
                total += math.hypot(curve[i + 1][0] - curve[i][0], curve[i + 1][1] - curve[i][1])
            nv = max(7, int(total / 0.34)) | 1
            def at(frac, pts):
                acc_l = 0.0
                tgt = frac * total
                for i in range(len(pts) - 1):
                    sl = math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1])
                    if acc_l + sl >= tgt:
                        t = (tgt - acc_l) / max(1e-6, sl)
                        return (pts[i][0] + (pts[i + 1][0] - pts[i][0]) * t, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t)
                    acc_l += sl
                return pts[-1]
            for k in range(nv):
                if k in missing_vous:
                    continue
                fa, fb = k / nv, (k + 1) / nv
                ia, ib = at(fa + 0.004, curve), at(fb - 0.004, curve)
                oa, ob = at(fa + 0.004, outer), at(fb - 0.004, outer)
                quad = [ia, ib, ob, oa]
                # extrude this wedge across the wall (protrude 3 cm each side)
                o3 = p0
                wedge_center_u = (ia[0] + ob[0]) / 2
                drop = 0.0
                if k in o.get("sagging", ()):
                    drop = 0.06
                qq = [(s, y - drop) for s, y in quad]
                if max(q[1] for q in qq) > profile_sample(profile, (qq[0][0] + qq[2][0]) / 2) - 0.05:
                    continue
                smin = min(q[0] for q in qq); ymin = min(q[1] for q in qq)
                ext = (max(q[0] for q in qq) - smin, max(q[1] for q in qq) - ymin, thick + 0.06)
                fo = Vector((p0.x, ymin, p0.z)) + u * smin - w * (thick + 0.06) / 2
                b.extrude_poly(qq, p0, u, w, thick + 0.06, trim, preset,
                               frame=b.frame(Frame(fo, u, (0, 1, 0), w, 1.0, 1.0, (0, 0), "cell", rng.choice(TRIM_CELLS), ext)))
        if loose and rng.random() < loose:
            pass
    return fid


def add_loose_stones_on_profile(b, p0, p1, profile, thick, base_top, rng, count=8, mat="PR_FortWall", preset="ext"):
    """Scatter partially-embedded loose blocks along the broken parts of a wall top."""
    p0 = Vector((p0[0], 0, p0[1])); p1 = Vector((p1[0], 0, p1[1]))
    d = p1 - p0; L = d.length; u = d.normalized(); w = Vector((-u.z, 0, u.x))
    yaw = math.degrees(math.atan2(-u.z, u.x))
    placed = 0
    tries = 0
    while placed < count and tries < count * 6:
        tries += 1
        s = rng.uniform(0.3, L - 0.3)
        y = profile_sample(profile, s)
        if y > base_top - 0.2:
            continue
        sx = rng.uniform(0.28, 0.5); sy = rng.uniform(0.14, 0.24); sz = rng.uniform(0.25, thick * 0.6)
        side = rng.uniform(-thick * 0.3, thick * 0.3)
        c = p0 + u * s + w * side
        b.stone((c.x, y + sy * 0.25, c.z), (sx, sy, sz), yaw=yaw + rng.uniform(-14, 14), pitch=rng.uniform(-8, 8), roll=rng.uniform(-10, 10),
                chamfer=0.03, jitter=0.02, mat=mat, preset=preset)
        placed += 1


def stairs(b, col, x0, x1, z_bottom, z_top, y_bottom, y_top, n, mat="PR_FortTrim", preset="ext", rng=None, missing=(), chipped=0.3, yaw_axis="z", coll=True):
    """Straight stone stair. Steps run along z from z_bottom (low) to z_top (high) between x0..x1."""
    rng = rng or random.Random(3)
    rise = (y_top - y_bottom) / n
    run = (z_top - z_bottom) / n
    for i in range(n):
        if i in missing:
            continue
        y_hi = y_bottom + rise * (i + 1)
        za = z_bottom + run * i; zb = z_top
        depth = abs(run) * 1.0 + 0.02
        zc = za + run * 0.5
        # each step is a block from below previous to its own top (solid look from the side)
        h = rise + 0.12
        width = x1 - x0
        nb = max(1, int(width / rng.uniform(1.1, 1.6)))
        xs = sorted([x0] + [x0 + width * (k + rng.uniform(-0.15, 0.15)) / nb for k in range(1, nb)] + [x1])
        for k in range(len(xs) - 1):
            cx = (xs[k] + xs[k + 1]) / 2
            b.stone((cx, y_hi - h / 2 + rng.uniform(-0.01, 0.006), zc + rng.uniform(-0.01, 0.01)), (xs[k + 1] - xs[k] - 0.012, h, depth),
                    yaw=rng.uniform(-1.2, 1.2), pitch=rng.uniform(-1, 1), chamfer=0.035 if rng.random() < chipped else 0.018, jitter=0.012,
                    mat=mat, preset=preset, cell_mode=rng.choice(TRIM_CELLS))
    if coll:
        L = math.hypot(z_top - z_bottom, y_top - y_bottom)
        ang = math.degrees(math.atan2(y_top - y_bottom, abs(z_top - z_bottom)))
        sign = 1 if z_top < z_bottom else -1
        # ramp: thin box tilted; center slightly below the step nosings
        cy = (y_top + y_bottom) / 2 - 0.10
        cz = (z_top + z_bottom) / 2
        col.box(((x0 + x1) / 2, cy, cz), (x1 - x0, 0.2, L), 0.0, "stair_ramp", rot=(ang * sign, 0.0, 0.0))


def buttress(b, col, x, z, out, along, width, depth, h1, h2, ground, mat="PR_FortWall", preset="ext"):
    """Stepped buttress against a wall face at (x,z). out: outward unit (x,z); along: wall direction."""
    o = Vector((x, 0, z)); ov = Vector((out[0], 0, out[1])).normalized(); av = Vector((along[0], 0, along[1])).normalized()
    g = ground
    poly = [(-0.05, g - 0.8), (depth, g - 0.8), (depth, h1), (depth * 0.6, h1 + 0.45), (depth * 0.6, h2), (-0.05, h2 + 0.55)]
    b.extrude_poly(poly, o, ov, av, width, mat, preset, tile=(4.0, 4.5), vorigin=g - 0.15)
    yaw = math.degrees(math.atan2(-ov.z, ov.x))
    c = o + ov * depth / 2
    col.box((c.x, (g - 0.8 + h1) / 2, c.z), (depth, h1 - g + 0.8, width), yaw, "buttress")
    c2 = o + ov * depth * 0.3
    col.box((c2.x, (h1 + h2) / 2, c2.z), (depth * 0.6, h2 - h1, width), yaw, "buttress")

def batter(b, col, p0, p1, out, ground_fn, depth=0.45, rise=1.3, mat="PR_FortWall", preset="ext"):
    """Sloped base course along an exterior wall face from p0 to p1 (points on the face)."""
    a = Vector((p0[0], 0, p0[1])); e = Vector((p1[0], 0, p1[1]))
    L = (e - a).length; av = (e - a).normalized(); ov = Vector((out[0], 0, out[1])).normalized()
    mid = (a + e) / 2
    g = min(ground_fn(a.x, a.z), ground_fn(e.x, e.z), ground_fn(mid.x, mid.z))
    poly = [(-0.05, g - 0.8), (depth, g - 0.8), (depth, g + 0.12), (-0.05, g + rise)]
    b.extrude_poly(poly, mid, ov, av, L, mat, preset, tile=(4.0, 4.5), vorigin=g - 0.15)
