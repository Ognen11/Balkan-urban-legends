"""Shared shapes for the hospital's own props: eased boxes, bent pipe, casters, and cloth that is really dropped on the bed."""
import math
import os
import sys
import types

import bpy  # has to come before bmesh in the pip version
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
PROPS = os.path.join(HERE, "../../../BabaRoga/Props/BlenderSource")
os.environ.setdefault("PROPKIT_CPU", "1")
sys.modules.setdefault("house_art", types.ModuleType("house_art"))
sys.path.append(os.path.join(PROPS, "scripts"))
from house_shapes import TAU, X, Y, Z, dome, loft, oval, prism  # noqa: E402,F401
from propkit import GODOT_TO_BLENDER, Kit  # noqa: E402

TEX = os.path.join(PROPS, "textures")
I = Matrix.Identity(4)
move = lambda *p: Matrix.Translation(Vector(p))
turn = lambda a, axis: Matrix.Rotation(math.radians(a), 4, axis)


class WardKit(Kit):
    """apart: {object name: metres} moves versions of the same thing away from each other while the shading is baked."""
    apart = {}

    def bake_and_export(self, objs, *args, **kwargs):
        self._moved = [(o, o.location.copy()) for o in objs if o.name in self.apart]
        for o, _ in self._moved:
            o.location.x += self.apart[o.name]
        return super().bake_and_export(objs, *args, **kwargs)

    def _atlas_material(self, *args):  # the first thing that happens after the baking
        for o, at in self._moved:
            o.location = at
        return super()._atlas_material(*args)


def new_kit(seed, wear=1.0, dust=0.0):
    kit = WardKit(TEX, seed=seed, wear=wear, dust=dust, weighted=True)
    kit.ao_distance = 0.35
    return kit


def painted(kit, kind, dark, light, under=(0.085, 0.036, 0.016), rough=0.4, bump=0.05, scale=5.0):
    """Enamel or paint that has chipped down to what is below it."""
    kit.register(kind, dark, light, scale=scale, rough=rough, bump=bump)
    kit.wear_kinds.add(kind)
    kit.under[kind] = (under, 0.88, 0.1)


def metal(kit, kind, dark, light, rough=0.32):
    kit.register(kind, dark, light, scale=9.0, rough=rough, bump=0.04, metal=0.8)
    kit.wear_kinds.add(kind)
    kit.under[kind] = ((0.11, 0.05, 0.022), 0.85, 0.1)


def slab(kit, part, size, centre, kind, bevel=0.003, m=I, segments=2):
    w, h, d = size
    prism(kit, part, [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], d, m @ move(*centre), kind, bevel=min(bevel, min(size) * 0.3), segments=segments)


def rounded(w, h, r, n=6):
    """Outline of a rectangle with round corners, counter-clockwise."""
    out = []
    for cx, cy, a in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        out += [(cx + r * math.cos(math.radians(a + 90 * k / n)), cy + r * math.sin(math.radians(a + 90 * k / n))) for k in range(n + 1)]
    return out


def pipe(kit, part, points, r, kind, m=I, segments=10, bend=0.0, steps=7):
    p = [Vector(q) for q in points]
    if bend:
        soft = [p[0]]
        for a, b, c in zip(p, p[1:], p[2:]):
            u, v = (a - b).normalized(), (c - b).normalized()
            soft += [(b + u * bend) * (1 - t) ** 2 + b * 2 * t * (1 - t) + (b + v * bend) * t ** 2 for t in np.linspace(0, 1, steps)]
        p = soft + [p[-1]]
    kit.tube(part, [m @ q for q in p], r, kind, segments=segments)


def wheel(kit, part, at, r, w, kind, hub, m=I):
    """Tyre on a hub, its axle along x."""
    prof = [(0.0, -w * 0.40), (r * 0.28, -w * 0.40), (r * 0.34, -w * 0.28), (r * 0.66, -w * 0.28), (r * 0.70, -w / 2), (r * 0.92, -w / 2), (r, -w * 0.28), (r, w * 0.28), (r * 0.92, w / 2), (r * 0.70, w / 2), (r * 0.66, w * 0.28), (r * 0.34, w * 0.28), (r * 0.28, w * 0.40), (0.0, w * 0.40)]
    kit.lathe(part, (0, 0, 0), prof, [hub] * 4 + [kind] * 5 + [hub] * 4, 24, matrix=m @ move(*at) @ turn(90, "Z"))


def caster(kit, part, at, steel, rubber, r=0.060, yaw=0.0, brake=False):
    """Swivel caster under a leg that ends at `at`."""
    x, y, z = at
    m = move(x, 0, z) @ turn(yaw, "Y")
    wheel(kit, part, (0, r, 0.022), r, 0.030, rubber, steel, m)
    for s in (-1, 1):
        prism(kit, part, [(-0.012, -0.012), (0.012, -0.012), (0.020, 0.075), (-0.020, 0.075)], 0.003, m @ move(s * 0.021, r, 0.022) @ turn(90 * s, "Y"), steel, 0.0008, 1)
        dome(kit, part, m @ Vector((s * 0.0225, r, 0.022)), m.to_3x3() @ Vector((s, 0, 0)), 0.008, 0.004, steel, 8)
    slab(kit, part, (0.046, 0.005, 0.052), (0, r + 0.077, 0.012), steel, 0.001, m)
    kit.lathe(part, (0, 0, 0), [(0.0, 0.0), (0.021, 0.0), (0.021, 0.010), (0.014, 0.014), (0.014, y - r - 0.077), (0.0, y - r - 0.077)], steel, 14, matrix=m @ move(0, r + 0.078, 0))
    if brake:
        prism(kit, part, [(-0.018, 0), (0.018, 0), (0.022, 0.045), (-0.022, 0.045)], 0.005, m @ move(0, r + 0.055, 0.040) @ turn(70, "X"), "pedal", 0.0015)


def cushion(w, d, h, pillow=False, seed=0.0, nx=34, nz=34):
    """Closed soft box lying on y = 0: a mattress, or with pillow=True a stuffed bag with pulled corners. Returns a bmesh."""
    bm = bmesh.new()
    grid = {}
    for side in (1, -1):
        for i in range(nx + 1):
            for k in range(nz + 1):
                edge = i in (0, nx) or k in (0, nz)
                if side < 0 and edge:
                    grid[side, i, k] = grid[1, i, k]
                    continue
                u, v = -math.cos(math.pi * i / nx), -math.cos(math.pi * k / nz)   # points crowd to the edges
                if pillow:
                    fat = (max(0.0, 1 - abs(u) ** 2.6) * max(0.0, 1 - abs(v) ** 2.6)) ** 0.42
                    x, z = u * w / 2 * (1 - 0.07 * (1 - abs(v) ** 2)), v * d / 2 * (1 - 0.10 * (1 - abs(u) ** 2))
                    wr = noise.noise(Vector((u * 2.1 + seed, v * 3.3, side))) * 0.10 + 0.075 * noise.noise(Vector((u * 9 + v * 5, v * 3 + seed, 4.0)))
                    pull = 0.05 * math.sin(math.atan2(v, u) * 22 + seed) * max(abs(u), abs(v)) ** 6
                    head = -0.28 * math.exp(-((u - 0.1) ** 2 / 0.20 + (v - 0.05) ** 2 / 0.35)) if side > 0 else 0.0
                    y = h / 2 + side * h / 2 * fat * (1 + wr + pull + head)
                else:
                    fat = (max(0.0, 1 - abs(u) ** 18) * max(0.0, 1 - abs(v) ** 30)) ** 0.5
                    x, z = u * w / 2, v * d / 2
                    y = h / 2 + side * h / 2 * fat
                    if side > 0:
                        y -= (0.014 * math.exp(-(u / 0.55) ** 2 - ((v + 0.1) / 0.6) ** 2) + 0.004 * noise.noise(Vector((u * 5, v * 9, seed)))) * fat
                grid[side, i, k] = bm.verts.new((x, y, z))
    for side in (1, -1):
        for i in range(nx):
            for k in range(nz):
                q = [grid[side, i, k], grid[side, i, k + 1], grid[side, i + 1, k + 1], grid[side, i + 1, k]]
                f = bm.faces.new(q if side > 0 else q[::-1])
                f.smooth = True
    return bm


def drape(size, cells, place, solids, frames=60, squeeze=(0.0, 0.0), waves=(3, 4), seed=0, stiff=8.0, mass=0.3, after=None, target=4200, quality=8, rub=3.0, slant=0.0):
    """Drop a cloth of `size` (x, z) onto `solids` (bmeshes, godot space) and return it as a bmesh with a UV layer in metres.
    squeeze: how much of its length is gathered into folds before it falls. place(x, z) -> where that point starts.
    after(co) tidies the result up; target = triangles that are left."""
    scene = bpy.context.scene
    made = []
    for n, tmp in enumerate(solids):
        me = bpy.data.meshes.new(f"solid{n}")
        tmp.to_mesh(me)
        me.transform(GODOT_TO_BLENDER)
        o = bpy.data.objects.new(f"solid{n}", me)
        scene.collection.objects.link(o)
        o.modifiers.new("c", "COLLISION")
        o.collision.thickness_outer = 0.006
        o.collision.cloth_friction = rub
        made.append(o)
    nx, nz = cells
    me = bpy.data.meshes.new("cloth")
    verts, uvs = [], []
    for i in range(nx + 1):
        for k in range(nz + 1):
            a, b = i / nx, k / nz
            lift = 0.0
            x, z = (a - 0.5) * size[0], (b - 0.5) * size[1]
            for amount, t, other, count, length in ((squeeze[0], a, b, waves[0], size[0]), (squeeze[1], b, a, waves[1], size[1])):
                if amount:  # a sine whose arc is as long as the cloth that went missing
                    amp = length / (TAU * count) * 2 * math.sqrt(amount)
                    lift += amp * math.sin(TAU * count * (t + slant * other) + 4.5 * noise.noise(Vector((other * 2.0, t * 1.7, seed)))) * (0.7 + 0.6 * noise.noise(Vector((t * 3, other * 3, seed + 9.0))))
            p = Vector(place(x * (1 - squeeze[0]), z * (1 - squeeze[1])))
            p.y += lift + 0.003 * noise.noise(Vector((a * 9, b * 9, seed + 5.0)))
            verts.append(p)
            uvs.append((x, z))
    n = nz + 1
    faces = [(i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k) for i in range(nx) for k in range(nz)]
    me.from_pydata(verts, [], faces)
    layer = me.uv_layers.new(name="m")
    for l in me.loops:
        layer.data[l.index].uv = uvs[l.vertex_index]
    me.transform(GODOT_TO_BLENDER)
    o = bpy.data.objects.new("cloth", me)
    scene.collection.objects.link(o)
    mod = o.modifiers.new("cloth", "CLOTH")
    s = mod.settings
    s.quality, s.mass = quality, mass
    s.tension_stiffness = s.compression_stiffness = 25
    s.shear_stiffness, s.bending_stiffness = 12, stiff
    s.air_damping = 2
    mod.collision_settings.use_self_collision = True
    mod.collision_settings.self_distance_min = 0.006
    mod.collision_settings.distance_min = 0.006
    mod.collision_settings.collision_quality = 4
    mod.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        scene.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    got = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    got.transform(GODOT_TO_BLENDER.inverted())
    scene.frame_set(1)
    res = bpy.data.objects.new("res", got)
    scene.collection.objects.link(res)
    if after:
        for v in got.vertices:
            v.co = after(v.co)
    sm = res.modifiers.new("s", "CORRECTIVE_SMOOTH")
    sm.iterations, sm.use_only_smooth = 2, False
    dec = res.modifiers.new("d", "DECIMATE")
    dec.ratio = min(1.0, target / (2 * nx * nz))
    dg = bpy.context.evaluated_depsgraph_get()
    small = bpy.data.meshes.new_from_object(res.evaluated_get(dg))
    ys = [v.co.y for v in small.vertices]
    print("DRAPED y", round(min(ys), 2), round(max(ys), 2))
    bm = bmesh.new()
    bm.from_mesh(small)
    for ob in (*made, o, res):
        bpy.data.objects.remove(ob)
    return bm


def kept(path, make):
    """The falling of a cloth takes half a minute, so its result is kept in the work folder until the file is removed."""
    if os.path.exists(path):
        bm = bmesh.new()
        me = bpy.data.meshes.new("kept")
        d = np.load(path)
        me.from_pydata(d["v"].tolist(), [], d["f"].tolist())
        layer = me.uv_layers.new(name="m")
        layer.data.foreach_set("uv", d["uv"].ravel())
        me.shade_smooth()
        bm.from_mesh(me)
        return bm
    bm = make()
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.verts.index_update()
    layer = bm.loops.layers.uv.active
    np.savez(path, v=[tuple(v.co) for v in bm.verts], f=[[v.index for v in f.verts] for f in bm.faces], uv=[tuple(l[layer].uv) for f in bm.faces for l in f.loops])
    return bm


def add_cloth(kit, part, bm, kind, stain=None, uv=1.0, m=I, hem=None):
    """Put a draped cloth in the part, its own unfolded shape used for the bake. hem = (kind, radius): a rolled edge."""
    layer = bm.loops.layers.uv.active
    kit.soft = True
    rims = []
    if hem:
        edges = {e for e in bm.edges if e.is_boundary}
        while edges:
            e = edges.pop()
            run = [e.verts[0], e.verts[1]]
            while True:
                nxt = next((x for x in run[-1].link_edges if x in edges), None)
                if not nxt:
                    break
                edges.discard(nxt)
                run.append(nxt.other_vert(run[-1]))
            pts = [run[0].co.copy()]
            for v in run[1:]:
                if (v.co - pts[-1]).length > 0.012:
                    pts.append(v.co.copy())
            if len(pts) > 8:
                rims.append(pts)
    coords = lambda f: [tuple(l[layer].uv) for l in f.loops]
    kit._add_faces(part, bm, m, kind, lambda f: [(a * uv, b * uv) for a, b in coords(f)], stain, base_tint=(1, 1, 1, 1), recalc=False, flat_fn=coords)
    kit.soft = False
    for pts in rims:
        kit.texel = 0.4
        kit.tube(part, [m @ p for p in pts], hem[1], hem[0], segments=5)
        kit.texel = 1.0


def add_soft(kit, part, bm, kind, stain=None, uv=1.0, m=I):
    kit.soft = True
    kit._add_faces(part, bm, m, kind, lambda f: [(l.vert.co.x * uv + l.vert.co.y * 0.7, l.vert.co.z * uv + l.vert.co.y * 0.7) for l in f.loops], stain, base_tint=(1, 1, 1, 1), recalc=False,
                   flat_fn=lambda f: [(l.vert.co.x + (3.0 if f.normal.y < 0 else 0.0), l.vert.co.z) for l in f.loops])
    kit.soft = False


def blotch(seed, where=(), base=0.10):
    """Old stains: yellow-brown rings at `where` [(x, z, radius, strength)] over a general greying."""
    def fn(co):
        g = 1 - base * (0.5 + 0.5 * noise.noise(co * 3.1 + Vector((seed, 0, 0)))) - 0.5 * base * max(0, noise.noise(co * 11 + Vector((0, seed, 0))))
        r, gr, b = g, g * 0.985, g * 0.95
        for x, z, rad, k in where:
            d = math.hypot(co.x - x, co.z - z) / rad + 0.30 * noise.noise(co * 9 + Vector((seed * 2, 0, 0)))
            s = k * (max(0.0, 1 - d) ** 0.6 * 0.45 + 0.55 * math.exp(-((d - 0.92) / 0.09) ** 2)) if d < 1.25 else 0.0
            r, gr, b = r * (1 - 0.34 * s), gr * (1 - 0.50 * s), b * (1 - 0.72 * s)
        return (r, gr, b)
    return fn


def dull_metal(path, factor=0.55):
    """Turns metal down in a finished .glb. The rooms have no reflections to show, so full metal looks black in the game."""
    import json
    import struct
    data = open(path, "rb").read()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + n])
    for m in doc["materials"]:
        if "metallicRoughnessTexture" in m.get("pbrMetallicRoughness", {}):
            m["pbrMetallicRoughness"]["metallicFactor"] = factor
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body = struct.pack("<II", len(text), 0x4E4F534A) + text + data[20 + n:]
    open(path, "wb").write(data[:8] + struct.pack("<I", 12 + len(body)) + body)


def bake(kit, parts, name, size, out, work, origins=None, samples=32):
    objs = [kit.finish_part(p, (origins or {}).get(p.name, (0, 0, 0))) for p in parts]
    if os.environ.get("LOOK"):  # only the shapes, for a quick picture
        return objs
    kit.bake_and_export(objs, name, size, os.path.join(out, name + ".glb"), os.path.join(work, "baked"), ao_samples=samples)
    dull_metal(os.path.join(out, name + ".glb"))
    print("TRIANGLES", name, {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs})
    return objs
