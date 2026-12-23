"""The outside of Baba Roga's house: tiled roofs, stone plinth and chimney, timbers and porch,
boarded window, shutter, cloth, dead ivy.
Run:  blender -b --python build_house_outside.py -- <Props folder> [names...]
Everything is built in the space of the BabaRogasHouse node, so each file is placed without a transform.

HouseShell bakes a small set of roof tiles, stones and moss on one sheet and lays them out by the
hundred. HouseRoof.glb, PorchRoof.glb and HouseStone.glb share those pictures (HouseShell_Mat.tres)."""
import json
import math
import os
import struct
import sys

import bpy  # noqa: F401  (has to be loaded before bmesh)
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise as mnoise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import house_shapes
import propkit
from house_shapes import ROOT, SRC, TAU, TEX, X, Y, Z, Sheet, build, finish
from propkit import BARK, IRON, ROPE, STONE, WOOD, Kit, basis

ONE = Matrix.Identity(4)
BACK = propkit.GODOT_TO_BLENDER.inverted()


def place(rows, origin):
    return Matrix(((*rows[0], origin[0]), (*rows[1], origin[1]), (*rows[2], origin[2]), (0, 0, 0, 1)))


# where the plain shapes stood in baba_roga.tscn; the big roof leans a little
ROOF = place(((0.923287, -0.0316, 0.382808), (0.0262, 0.999473, 0.0193), (-0.383216, -0.0078, 0.923626)), (10.0, 10.25, 2.0))
CANOPY = Matrix.Translation((6.2, 4.13, 9.12)) @ Matrix.Rotation(math.asin(0.179), 4, "X")
R, RISE = 6.2, 3.0
APO = R * math.cos(math.pi / 8)


def calm(kit, kind, tset, tint, nstrength, mean, share):
    """A photographed kind with its contrast taken down towards one colour."""
    def build_():
        mat = kit._textured_material(kind.capitalize(), tset, tint, nstrength)
        nt = mat.node_tree
        into = nt.nodes["tinted"].inputs[0]
        photo = into.links[0].from_socket
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.inputs[0].default_value = share
        nt.links.new(photo, mix.inputs[6])
        mix.inputs[7].default_value = (*mean, 1.0)
        nt.links.new(mix.outputs[2], into)
        return mat
    kit.builders[kind] = build_


# ---------------------------------------------------------------- one sheet of roof tiles and stones
def tile(kit, part, at, length=0.44, wide=0.196, narrow=0.158, high=0.078, broken=False, across=5, along=1):
    """Half-round clay tile, the wide end at +z; y = 0 is where its edges lie."""
    rng, seed = kit.rng, kit.rng.random() * 50
    sh = Sheet()
    rows, uvs = [], []
    twist, sag = rng.uniform(-0.05, 0.05), rng.uniform(-0.004, 0.004)
    u0, v0 = rng.random(), rng.random()
    for i in range(along + 1):
        t = i / along
        w = narrow + (wide - narrow) * t
        row, uv = [], []
        for j in range(across + 1):
            a = math.pi * (j / across)
            z = length * (t - 0.5)
            if broken and i == along:  # the front end has come off along a ragged line
                z -= length * (0.30 + 0.16 * mnoise.noise(Vector((j * 0.7, seed, 0)))) - 0.10 * abs(j / across - 0.4)
            d = 1 + 0.045 * mnoise.noise(Vector((math.cos(a) * 1.4, t * 2.5, seed)))
            p = Vector((-math.cos(a) * w / 2 * d, math.sin(a) ** 0.85 * high * (0.86 + 0.14 * t) * d + sag * math.sin(math.pi * t), z))
            p = Matrix.Rotation(twist * (t - 0.5), 3, "Z") @ p
            row.append(sh.v(p))
            uv.append((u0 + j / across * 0.30, v0 + p.z * 1.0))
        rows.append(row)
        uvs.append(uv)
    sh.grid(rows, uvs, "clay", flip=True)
    thick = 0.013  # the front rim shows the thickness of the clay
    inner = [sh.v((v.co.x * (1 - thick / (wide / 2)), max(v.co.y - thick * (0.4 + v.co.y / high), 0.0) if 0 < j < across else v.co.y, v.co.z - 0.004)) for j, v in enumerate(rows[-1])]
    sh.grid([rows[-1], inner], [[(u, v) for u, v in uvs[-1]], [(u, v + 0.02) for u, v in uvs[-1]]], "clay", flip=True)
    sh.bm.normal_update()
    k = rng.uniform(0.86, 1.12)
    sh.commit(kit, part, Matrix.Translation(at), tint=(k * rng.uniform(0.95, 1.08), k, k * rng.uniform(0.88, 1.05), 1))


def rock(kit, part, at, size, cuts=2, round_=0.52, rough=0.22):
    """A stone with its face at +z; the side in the wall is left open."""
    before = set(part.bm.faces)
    kit.stone(part, size, Matrix.Translation(at), round_=round_, rough=rough, subdiv=cuts)
    part.bm.faces.ensure_lookup_table()
    part.bm.normal_update()
    drop = [f for f in part.bm.faces if f not in before and f.normal.z < -0.45]
    bmesh.ops.delete(part.bm, geom=drop, context="FACES")


def cushion(kit, part, at, size):
    """A clump of moss: a few cushions grown into each other."""
    rng = kit.rng
    for c in range(4):
        seed, n, m = rng.random() * 50, 7, 3
        big = size * (0.62, 0.48, 0.40, 0.30)[c]
        a = rng.uniform(0, TAU)
        mid = Vector((math.cos(a), 0, math.sin(a))) * (0 if c == 0 else size * rng.uniform(0.26, 0.42))
        high = big * rng.uniform(0.38, 0.55)
        sh = Sheet()
        rows, uvs = [], []
        for i in range(m + 1):
            t = i / m
            row, uv = [], []
            for j in range(n):
                b = TAU * j / n + 0.5 * i
                r = big * 0.5 * math.sin(t * math.pi / 2) * (1 + 0.55 * mnoise.noise(Vector((math.cos(b) * 2.3, math.sin(b) * 2.3, seed))) * t)
                q = mid + Vector((r * math.cos(b), high * math.cos(t * math.pi / 2) * (1 + 0.4 * mnoise.noise(Vector((b, t * 3, seed)))) - (0.010 if i == m else 0), r * math.sin(b)))
                row.append(sh.v(q) if i or not j else row[0])
                uv.append((q.x, q.z))
            rows.append(row + [row[0]])
            uvs.append(uv + [uv[0]])
        sh.grid(rows, uvs, "moss", flip=True)
        sh.bm.normal_update()
        if sum(f.normal.y for f in sh.bm.faces) < 0:
            for f in sh.bm.faces:
                f.normal_flip()
        k = rng.uniform(0.75, 1.15)
        sh.commit(kit, part, Matrix.Translation(at), tint=(k * rng.uniform(0.9, 1.25), k, k * 0.9, 1))


def patch(kit, part, at, w, h, kind, rough, n=2):
    """Flat piece of rubble or shadow, facing +z."""
    sh, seed = Sheet(), kit.rng.random() * 50
    rows = [[sh.v((w * (i / n - 0.5), h * (j / n - 0.5), rough * mnoise.noise(Vector((i * 0.9, j * 0.9, seed))) if 0 < i < n and 0 < j < n else 0.0)) for j in range(n + 1)] for i in range(n + 1)]
    uvs = [[(i * w / n, j * h / n) for j in range(n + 1)] for i in range(n + 1)]
    sh.grid(rows, uvs, kind)
    sh.bm.normal_update()
    if sum(f.normal.z for f in sh.bm.faces) < 0:
        for f in sh.bm.faces:
            f.normal_flip()
    sh.commit(kit, part, Matrix.Translation(at), tint=(1, 1, 1, 1))


class Piece:
    """A baked piece as plain lists: corners, faces, the sheet positions."""

    def __init__(self, obj):
        mesh = obj.data
        self.co = [BACK @ v.co for v in mesh.vertices]
        self.faces = [tuple(p.vertices) for p in mesh.polygons]
        uv = mesh.uv_layers["bake"].data
        self.uv = [[tuple(uv[i].uv) for i in p.loop_indices] for p in mesh.polygons]


class Lay:
    """Collects copies of the pieces into one mesh, each with its own tint."""

    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("bake")
        self.col = self.bm.loops.layers.float_color.new("Color")

    def add(self, piece, m, tint=(1, 1, 1), shade=None):
        """shade(local corner) -> 0..1 darkens towards what lies over it."""
        vs = [self.bm.verts.new(m @ c) for c in piece.co]
        flip = m.determinant() < 0
        for face, uvs in zip(piece.faces, piece.uv):
            order = list(range(len(face)))[::-1] if flip else range(len(face))
            f = self.bm.faces.new([vs[face[i]] for i in order])
            f.smooth = True
            for loop, i in zip(f.loops, order):
                loop[self.uv].uv = uvs[i]
                s = shade(piece.co[face[i]]) if shade else 1.0
                loop[self.col] = (tint[0] * s, tint[1] * s, tint[2] * s, 1.0)

    def cut(self, point, normal):
        """Take away what lies beyond the plane."""
        bmesh.ops.bisect_plane(self.bm, geom=[*self.bm.verts, *self.bm.edges, *self.bm.faces], plane_co=point, plane_no=normal, clear_outer=True, dist=1e-5)

    def join(self, other, m=ONE):
        mesh = bpy.data.meshes.new("part")
        other.bm.transform(m)
        other.bm.to_mesh(mesh)
        other.bm.free()
        self.bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)

    def done(self, name, material, warp=None):
        if warp:
            for v in self.bm.verts:
                v.co = warp(v.co)
        self.bm.transform(propkit.GODOT_TO_BLENDER)
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.append(material)
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(50))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mod = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
        print("LAID", name, sum(len(p.vertices) - 2 for p in mesh.polygons), "triangles")
        return obj


def clay_tint(rng, spot):
    """Old roofs are patchy: batches of clay, soot under the trees, a few newer tiles."""
    big = mnoise.noise(Vector((spot[0] * 0.45, spot[1] * 0.45, 3.0)))
    k = rng.uniform(0.62, 0.98) * (1 + 0.30 * big)
    if rng.random() < 0.06:
        k *= 1.25
    return (min(k * rng.uniform(0.96, 1.08), 1.0), min(k * rng.uniform(0.90, 1.0), 1.0), min(k * rng.uniform(0.82, 1.0), 1.0))


def tiles_on(lay, lib, rng, width, slope, spot, holes=0.035, pitch=0.236, step=0.345, over=0.10):
    """Covers over channels on a slope: x across, +z down, y up. The eave is at z = 0, `slope` metres up is the top."""
    cols = round(width / pitch)
    p = width / cols
    rows = math.ceil((slope + over) / step)
    under = lambda c: 0.40 + 0.60 * min(1.0, max(0.0, (c.z + 0.20) / 0.17))  # the upper end lies under the next tile
    for i in range(cols):
        x = (i + 0.5) * p - width / 2
        for r in range(rows):  # channels
            z = over - step * (r + 0.5) - 0.03
            lay.add(lib["channel"], Matrix.Translation((x + p / 2, 0.006 + rng.uniform(0, 0.004), z)) @ Matrix.Rotation(0.040, 4, "X"),
                    tuple(0.62 * c for c in clay_tint(rng, spot(x, z))), under)
        drift = rng.uniform(-0.006, 0.006)
        for r in range(rows):
            z = over - step * (r + 0.5) - 0.02 + rng.uniform(-0.012, 0.012)
            chance = rng.random()
            gone = holes * (2.4 if mnoise.noise(Vector((x * 0.8, z * 0.8, 21.0))) > 0.25 else 0.4)
            if chance < gone:
                continue
            m = Matrix.Translation((x + drift + rng.uniform(-0.004, 0.004), 0.040, z)) @ Matrix.Rotation(0.050 + rng.uniform(-0.012, 0.012), 4, "X") @ Matrix.Rotation(rng.uniform(-0.030, 0.030), 4, "Y")
            if chance < gone * 1.7:  # slipped
                m = Matrix.Translation((rng.uniform(-0.03, 0.03), 0.012, rng.uniform(0.05, 0.13))) @ m @ Matrix.Rotation(rng.uniform(-0.28, 0.28), 4, "Y")
            piece = lib[f"broken{rng.randrange(3)}"] if chance > 1 - holes * 1.2 else lib[f"tile{rng.randrange(8)}"]
            lay.add(piece, m, clay_tint(rng, spot(x, z)), under)


def moss_on(lay, lib, rng, width, slope, spot, count, seed):
    placed = tries = 0
    while placed < count and tries < count * 40:
        tries += 1
        x, z = rng.uniform(-width / 2, width / 2), -rng.uniform(0.0, slope)
        a, b = spot(x, z)
        if mnoise.noise(Vector((a * 0.55, b * 0.55, seed))) + 0.25 * (1 + z / slope) < 0.30:
            continue
        placed += 1
        col = 0.236 * width / 0.236 / round(width / 0.236)
        for _ in range(rng.randrange(1, 5)):  # it grows in the channels and along the joints
            c = round((x + rng.gauss(0, 0.16) + width / 2) / col) * col - width / 2
            s = rng.uniform(0.45, 1.05)
            k = rng.uniform(0.60, 1.0)
            lay.add(lib[f"moss{rng.randrange(4)}"], Matrix.Translation((c + rng.gauss(0, 0.018), rng.uniform(0.020, 0.050), min(z + rng.gauss(0, 0.20), 0.05))) @ Matrix.Rotation(rng.uniform(-0.3, 0.3), 4, "Y") @ Matrix.Diagonal((s * 0.85, s, s * rng.uniform(1.0, 2.0), 1)), (k, k, k * 0.9))


def roof_warp(p):
    """Two hundred years of sagging, in the roof's own space; the same for everything on it."""
    r = min(1.0, math.hypot(p.x, p.z) / R)
    dip = 0.17 * math.sin(math.pi * min(1.0, 1.06 * r)) ** 2 if r < 0.95 else 0.0
    wave = 0.060 * mnoise.noise(Vector((p.x * 0.42, 5.0, p.z * 0.42)))
    return Vector((p.x, p.y - dip * (0.72 + 0.5 * mnoise.noise(Vector((p.x * 0.22, 1.0, p.z * 0.22)))) + wave, p.z))


def lay_roof(lib, rng, material):
    lay = Lay()
    slope = math.hypot(APO, RISE)
    tilt = math.atan2(RISE, APO)
    side = 2 * R * math.sin(math.pi / 8)
    for k in range(8):
        turn = Matrix.Rotation(math.pi / 8 + k * math.pi / 4, 4, "Y")
        face = turn @ Matrix.Translation((0, -RISE / 2, APO)) @ Matrix.Rotation(tilt, 4, "X")
        spot = lambda x, z, f=face: (lambda q: (q.x, q.z))(f @ Vector((x, 0, z)))
        one = Lay()
        tiles_on(one, lib, rng, side + 0.5, slope, spot)
        moss_on(one, lib, rng, side, slope, spot, 20 if k in (0, 1, 6, 7) else 11, 40.0)
        for i in range(6):  # boards under the tiles, seen where one is missing
            for j in range(8):
                one.add(lib["dark"], Matrix.Translation(((i + 0.5) / 6 * (side + 0.4) - (side + 0.4) / 2, -0.004, -(j + 0.5) / 8 * slope)) @ Matrix.Rotation(-math.pi / 2, 4, "X") @ Matrix.Diagonal(((side + 0.4) / 6 / 0.5, slope / 8 / 0.5, 1, 1)), (0.8, 0.7, 0.6))
        half = math.tan(math.pi / 8) * APO / slope  # the hips
        for s in (-1, 1):
            one.cut(Vector((0, 0, -slope)), Vector((s, 0, -half)).normalized())
        lay.join(one, face)
    for k in range(8):  # round tiles over the hips, laid in mortar
        a = k * math.pi / 4
        foot, tip = Vector((R * math.cos(a), -RISE / 2, -R * math.sin(a))), Vector((0, RISE / 2, 0))
        d = (foot - tip).normalized()
        out = X * math.cos(a) - Z * math.sin(a)
        up = d.cross(d.cross(out)).normalized()
        up = up if up.y > 0 else -up
        length = (foot - tip).length
        n = 20
        for i in range(n):
            if rng.random() < 0.05 and i > 2:
                continue
            c = tip + d * ((i + 0.5) / n * (length + 0.06) + rng.uniform(-0.01, 0.01)) + up * (0.055 + rng.uniform(-0.006, 0.006))
            m = place([[v[r] for v in (d.cross(up) * -1, up, d)] for r in range(3)], c)
            if m.determinant() < 0:
                m = m @ Matrix.Diagonal((-1, 1, 1, 1))
            lay.add(lib[f"hip{i % 2}"], m @ Matrix.Rotation(0.045, 4, "X") @ Matrix.Rotation(rng.uniform(-0.05, 0.05), 4, "Y"), clay_tint(rng, (c.x, c.z)), lambda c_: 0.45 + 0.55 * min(1.0, max(0.0, (c_.z + 0.22) / 0.16)))
            if rng.random() < 0.40:
                s = rng.uniform(0.5, 1.1)
                lay.add(lib[f"moss{rng.randrange(4)}"], m @ Matrix.Translation((rng.choice((-1, 1)) * 0.11, 0.01, 0.1)) @ Matrix.Diagonal((s, s, s * 1.3, 1)), (0.85, 0.85, 0.8))
    lay.add(lib["knob"], Matrix.Translation((0, RISE / 2 + 0.03, 0)), (0.85, 0.8, 0.75))
    obj = lay.done("HouseRoof", material, lambda p: ROOF @ roof_warp(p))
    return obj


def lay_porch(lib, rng, material):
    lay = Lay()
    spot = lambda x, z: (x + 30, z)
    tiles_on(lay, lib, rng, 4.86, 2.62, spot, holes=0.030, over=0.09)
    moss_on(lay, lib, rng, 4.8, 2.5, spot, 24, 11.0)
    dip = lambda p: Vector((p.x, p.y - 0.045 * math.sin(math.pi * (p.x / 4.9 + 0.5)) * (0.4 + 0.6 * (p.z + 2.62) / 2.62) + 0.012 * mnoise.noise(Vector((p.x * 0.9, 0, p.z * 0.9))), p.z))
    return lay.done("PorchRoof", material, lambda p: CANOPY @ (dip(p) + Vector((0, 0.055, 1.325))))


def lay_wall(lay, lib, rng, m, width, courses, depth, skip=None):
    """Rubble courses on a wall that faces +z; x runs along it, y = 0 at the foot."""
    y = 0.0
    for c, h in enumerate(courses):
        x = -width / 2 - rng.uniform(0.0, 0.12)
        while x < width / 2 - 0.04:
            w = h * rng.uniform(0.95, 2.15)
            if width / 2 - (x + w) < 0.14:
                w = width / 2 - x + rng.uniform(0.0, 0.03)
            piece = rng.randrange(14)
            pw, ph, pd = lib["sizes"][piece]
            hh = h * rng.uniform(1.00, 1.22)
            k = rng.uniform(0.60, 1.0) * (0.80 if c == 0 else 1.0)
            spin = rng.choice((0.0, math.pi))
            lay.add(lib[f"rock{piece}"], m @ Matrix.Translation((x + w / 2, y + h / 2 + rng.uniform(-0.008, 0.008), rng.uniform(-0.018, 0.018))) @ Matrix.Rotation(spin + rng.uniform(-0.05, 0.05), 4, "Z") @ Matrix.Diagonal(((w + 0.012) / pw, hh / ph, depth / pd, 1)),
                    (k * rng.uniform(0.96, 1.06), k, k * rng.uniform(0.90, 1.0)))
            x += w
        y += h
    n = max(1, round(width / 0.5))
    for i in range(n):
        for j in range(3):
            lay.add(lib["mortar"], m @ Matrix.Translation(((i + 0.5) / n * width - width / 2, (j + 0.5) / 3 * y, 0.014)) @ Matrix.Diagonal((width / n / 0.5, y / 3 / 0.5, 1, 1)), (0.55, 0.52, 0.47))


def lay_stone(lib, rng, material):
    foot = 0.36  # down over the edge of the floor slab, to the ground
    courses = (0.31, 0.27, 0.235)
    lay = Lay()
    sides = [(Matrix.Translation(((6.70 + 16.06) / 2, foot, 7.985)), 16.06 - 6.70), (Matrix.Translation(((3.94 + 5.30) / 2, foot, 7.985)), 5.30 - 3.94),
             (Matrix.Translation((10.0, foot, -3.985)) @ Matrix.Rotation(math.pi, 4, "Y"), 12.10),
             (Matrix.Translation((4.015, foot, 2.0)) @ Matrix.Rotation(-math.pi / 2, 4, "Y"), 12.02), (Matrix.Translation((15.985, foot, 2.0)) @ Matrix.Rotation(math.pi / 2, 4, "Y"), 12.02)]
    names = ("PlinthFront", "PlinthPorch", "PlinthBack", "PlinthLeft", "PlinthRight")
    objs = []
    for (m, width), name in zip(sides, names):
        lay = Lay()
        lay_wall(lay, lib, rng, m, width, courses, 0.17)
        objs.append(lay.done(name, material))
    # chimney: leaning, a few stones short at the top
    lean = place(((0.983, 0.128, 0.129), (-0.119, 0.990, -0.070), (-0.137, 0.053, 0.989)), (12.1, 10.65, 1.1))
    lay = Lay()
    h = (0.27, 0.23, 0.28, 0.22, 0.25, 0.21, 0.27, 0.23, 0.20, 0.24, 0.21, 0.13)
    for turn, w, out in ((0, 0.90, 0.44), (math.pi / 2, 1.00, 0.39), (math.pi, 0.90, 0.44), (-math.pi / 2, 1.00, 0.39)):
        lay_wall(lay, lib, rng, lean @ Matrix.Rotation(turn, 4, "Y") @ Matrix.Translation((0, -1.30, out - 0.05)), w, h, 0.17)
    top = -1.30 + sum(h)
    for i in range(4):  # flat stones round the flue
        a = i * math.pi / 2
        along, off = (0.98, 0.40) if i % 2 == 0 else (0.62, 0.40)
        piece = i % 3
        pw, ph, pd = lib["slabs"][piece]
        lay.add(lib[f"slab{piece}"], lean @ Matrix.Rotation(a, 4, "Y") @ Matrix.Translation((rng.uniform(-0.02, 0.02), top + 0.045, off)) @ Matrix.Rotation(rng.uniform(-0.03, 0.03), 4, "Z") @ Matrix.Diagonal((along / pw, 0.115 / ph, 0.34 / pd, 1)), (0.8, 0.78, 0.72))
    lay.add(lib["dark"], lean @ Matrix.Translation((0, top + 0.01, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "X") @ Matrix.Diagonal((1.2, 1.2, 1, 1)), (0.10, 0.10, 0.10))
    for _ in range(9):
        s = rng.uniform(0.5, 1.1)
        a = rng.choice((0, 1, 2, 3)) * math.pi / 2
        lay.add(lib[f"moss{rng.randrange(4)}"], lean @ Matrix.Rotation(a, 4, "Y") @ Matrix.Translation((rng.uniform(-0.4, 0.4), top + 0.095, rng.uniform(0.34, 0.50))) @ Matrix.Diagonal((s, s * 0.7, s, 1)), (0.8, 0.8, 0.75))
    objs.append(lay.done("Chimney", material))
    return objs


def export(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        o.data.color_attributes.active_color_index = o.data.color_attributes.render_color_index = 0
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, f"{name}.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                              export_image_format="JPEG", export_jpeg_quality=92, export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=False)


def without_pictures(name):
    """The three shell files share HouseShell_Mat.tres and its pictures, so they carry none themselves."""
    path = os.path.join(ROOT, f"{name}.glb")
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    doc, body = json.loads(data[20:20 + size]), data[28 + size:]
    drop = {i["bufferView"] for i in doc.pop("images", [])}
    for key in ("textures", "samplers"):
        doc.pop(key, None)
    for m in doc["materials"]:
        m.pop("normalTexture", None)
        for key in ("baseColorTexture", "metallicRoughnessTexture"):
            m["pbrMetallicRoughness"].pop(key, None)
    views, new, out = [], {}, b""
    for i, v in enumerate(doc["bufferViews"]):
        if i in drop:
            continue
        part = body[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        new[i] = len(views)
        views.append({**v, "byteOffset": len(out)})
        out += part + b"\0" * (-len(part) % 4)
    for a in doc["accessors"]:
        a["bufferView"] = new[a["bufferView"]]
    doc["bufferViews"], doc["buffers"][0]["byteLength"] = views, len(out)
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(head) + len(out), len(head), 0x4E4F534A) + head + struct.pack("<II", len(out), 0x004E4942) + out)


def build_house_shell():
    name = "HouseShell"
    kit = Kit(TEX, seed=501, dust=0.0, weighted=True)
    kit.ao_distance, kit.floor = 0.12, (0.05, 0.05, 0.045)
    calm(kit, "clay", "lichen_rock", (2.30, 1.02, 0.62), 0.75, (0.085, 0.075, 0.062), 0.50)
    calm(kit, STONE, "lichen_rock", (1.45, 1.42, 1.32), 1.2, (0.10, 0.10, 0.092), 0.45)
    kit.register("moss", (0.012, 0.015, 0.005), (0.085, 0.088, 0.026), scale=95.0, rough=0.98, bump=2.2)
    kit.register("mortar", (0.16, 0.14, 0.11), (0.34, 0.31, 0.25), scale=60.0, rough=0.97, bump=0.9)
    kit.register("shadow", (0.030, 0.022, 0.016), (0.060, 0.045, 0.032), scale=20.0, rough=0.95, bump=0.3)
    parts, at = [], {}

    def new(key, fn, *a, **k):
        o = (len(parts) % 8 * 0.9, 0.0, len(parts) // 8 * 0.9)
        part = kit.new_part(key)
        fn(kit, part, o, *a, **k)
        at[key] = o
        parts.append(part)

    for i in range(8):
        new(f"tile{i}", tile)
    for i in range(3):
        new(f"broken{i}", tile, broken=True, across=6, along=2)
    for i in range(2):
        new(f"hip{i}", tile, length=0.43, wide=0.29, narrow=0.24, high=0.105, across=6)
    sizes, slabs = [], []
    rng = kit.rng
    for i in range(14):
        s = (rng.uniform(0.30, 0.56), rng.uniform(0.22, 0.30), 0.19)
        sizes.append(s)
        new(f"rock{i}", rock, s)
    for i in range(3):
        s = (rng.uniform(0.7, 0.9), 0.11, 0.36)
        slabs.append(s)
        new(f"slab{i}", rock, s, cuts=3, round_=0.30, rough=0.07)
    for i in range(4):
        new(f"moss{i}", cushion, 0.17)
    new("mortar", patch, 0.5, 0.5, "mortar", 0.012)
    kit.texel = 0.4
    new("dark", patch, 0.5, 0.5, "shadow", 0.0, n=1)
    kit.texel = 1.0

    def knob(kit, part, at):
        shape = Kit.smooth_profile([(0.20, 0.0), (0.18, 0.05), (0.09, 0.10), (0.065, 0.17), (0.105, 0.25), (0.095, 0.34), (0.045, 0.40), (0.0, 0.42)], 2)
        kit.lathe(part, at, shape, "clay", 14)
    new("knob", knob)

    def channel(kit, part, at):
        sh = Sheet()
        rows = [[sh.v((x, y, z)) for x, y in ((-0.085, 0.034), (-0.030, 0.004), (0.030, 0.004), (0.085, 0.034))] for z in (-0.21, 0.21)]
        sh.grid(rows, [[(j * 0.06, i * 0.42) for j in range(4)] for i in range(2)], "clay", flip=True)
        sh.bm.normal_update()
        if sum(f.normal.y for f in sh.bm.faces) < 0:
            for f in sh.bm.faces:
                f.normal_flip()
        sh.commit(kit, part, Matrix.Translation(at), tint=(0.9, 0.9, 0.9, 1))
    new("channel", channel)

    objs = [kit.finish_part(p, at[p.name]) for p in parts]
    propkit.save_blend(os.path.join(SRC, f"{name}.blend"))
    material = kit.bake_and_export(objs, name, 2048, os.path.join("/tmp", f"{name}_pieces.glb"), os.path.join(TEX, "baked"), ao_samples=64)
    kit.preview(objs, os.path.join(SRC, "renders", f"{name}_pieces.png"), (3.2, 3.2, 6.2), (3.2, 0, 1.6))
    lib = {p.name: Piece(o) for p, o in zip(parts, objs)}
    lib["sizes"], lib["slabs"] = sizes, slabs
    for o in objs:
        o.hide_render = True
        o.location.z -= 50
    # Godot multiplies the picture by the corner colours; show the same here
    nt = material.node_tree
    source = nt.nodes["BSDF"].inputs["Base Color"].links[0].from_socket
    tint = nt.nodes.new("ShaderNodeVertexColor")
    tint.layer_name = "Color"
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    nt.links.new(source, mix.inputs[6])
    nt.links.new(tint.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], nt.nodes["BSDF"].inputs["Base Color"])
    import random
    roof = lay_roof(lib, random.Random(7), material)
    porch = lay_porch(lib, random.Random(8), material)
    stone = lay_stone(lib, random.Random(9), material)
    for o in objs:
        bpy.data.objects.remove(o)
    propkit.save_blend(os.path.join(SRC, f"{name}_Game.blend"))
    export("HouseRoof", [roof])
    export("PorchRoof", [porch])
    export("HouseStone", stone)
    for file in ("HouseRoof", "PorchRoof", "HouseStone"):
        without_pictures(file)
    every = [roof, porch, *stone]
    shots = os.path.join(SRC, "renders")
    views = [("roof", every, (21.0, 13.5, 14.5), (10.2, 9.6, 2.0)), ("roof_close", every, (13.6, 12.4, 9.3), (11.0, 10.2, 5.0)), ("porch", every, (3.0, 5.9, 13.2), (6.2, 4.0, 9.3)),
             ("plinth", every, (11.0, 1.7, 10.6), (9.0, 0.8, 8.0)), ("chimney", every, (14.6, 13.0, 4.6), (12.2, 11.2, 1.2))]
    for suffix, show, cam, target in views:
        lamp_preview(kit, show, os.path.join(shots, f"{name}_{suffix}.png"), cam, target)
    print("BUILT", name)


def in_daylight(kit, wall=None):
    """kit.preview has its lights round the origin; light the whole house instead, wall = z of a wall behind."""
    plain = kit.preview
    kit.plain_preview = plain
    kit.preview = lambda objs, path, cam, target, **k: lamp_preview(kit, objs, path, cam, target, wall)


def lamp_preview(kit, objs, path, cam, target, wall=None):
    light = bpy.data.lights.new("sun", "SUN")
    light.energy, light.angle = 3.0, 0.2
    lamp = bpy.data.objects.new("sun", light)
    lamp.rotation_euler = (0.75, 0.25, 0.7)
    bpy.context.scene.collection.objects.link(lamp)
    extra = [lamp]
    if wall:
        mesh = bpy.data.meshes.new("wall")
        mesh.from_pydata([propkit.GODOT_TO_BLENDER @ Vector(c) for c in ((3, 0, wall), (17, 0, wall), (17, 5, wall), (3, 5, wall))], [], [(0, 1, 2, 3)])
        mesh.materials.append(kit.simple_material("wall", (0.30, 0.27, 0.22), rough=0.9))
        extra.append(bpy.data.objects.new("wall", mesh))
        bpy.context.scene.collection.objects.link(extra[-1])
    getattr(kit, "plain_preview", kit.preview)(objs, path, cam, target)
    for o in extra:
        bpy.data.objects.remove(o)


# ---------------------------------------------------------------- timbers and porch
def pieces(sh, rows, uvs, every):
    """Skin a long timber in lengths: short pieces pack far better on the tone sheet than 12 m strips."""
    n = len(rows) - 1
    for a in range(0, n, every):
        b = min(a + every, n)
        part = rows[a:b + 1]
        if a:  # corners of its own where it meets the last length
            fresh = {v: sh.v(v.co) for v in part[0]}
            part = [[fresh[v] for v in part[0]], *part[1:]]
        sh.grid(part, uvs[a:b + 1], WOOD)


def beam(kit, part, p0, p1, w, t, side=None, rough=0.006, tint=None, segments=None, chamfer=0.014, open_end=False, bend=None):
    """Hewn timber from p0 to p1; w is its size along `side`, t across it. Grain runs along it.
    bend(point) moves the finished corners: sag, wear."""
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    length = axis.length
    axis.normalize()
    side = Vector(side) if side else (X if abs(axis.x) < 0.8 else Z)
    side = (side - axis * side.dot(axis)).normalized()
    up = axis.cross(side)
    rng, seed = kit.rng, kit.rng.random() * 90
    n = segments or max(2, round(length / 0.45))
    c = min(chamfer, w * 0.2, t * 0.2)
    ring = [(w / 2, t / 2 - c), (w / 2 - c, t / 2), (-w / 2 + c, t / 2), (-w / 2, t / 2 - c), (-w / 2, -t / 2 + c), (-w / 2 + c, -t / 2), (w / 2 - c, -t / 2), (w / 2, -t / 2 + c)]
    around = [0.0]
    for a, b in zip(ring, ring[1:] + ring[:1]):
        around.append(around[-1] + math.hypot(a[0] - b[0], a[1] - b[1]))
    k, u0, v0 = kit.wood_tiles, rng.random(), rng.random()
    sh = Sheet()
    rows, uvs = [], []
    for i in range(n + 1):
        s = i / n
        row = []
        for j, (a, b) in enumerate(ring):
            g = Vector((a * 9, b * 9, s * length * 1.6 + seed))
            corner = p0 + axis * (s * length) + side * (a + rough * mnoise.noise(g) * 1.6) + up * (b + rough * mnoise.noise(g + Vector((7, 3, 1))) * 1.6)
            row.append(sh.v(bend(corner) if bend else corner))
        rows.append(row + [row[0]])
        uvs.append([(u0 + d * k, v0 + s * length * k) for d in around])
    pieces(sh, rows, uvs, max(1, int(1.7 / (length / n))))
    for row, flip in ((rows[0][:-1], True), (rows[-1][:-1], False)):
        if flip or not open_end:
            face = list(range(8))
            order = face[::-1] if flip else face
            sh.f([row[j] for j in order], [(u0 + 0.4 + ring[j][0] * k, v0 + ring[j][1] * k * 0.5) for j in order], WOOD)
    sh.bm.normal_update()
    if sum(f.normal.dot(f.calc_center_median() - p0.lerp(p1, 0.5)) for f in sh.bm.faces) < 0:
        for f in sh.bm.faces:
            f.normal_flip()
    q = rng.uniform(0.80, 1.08)
    tint = tint or (1, 1, 1)
    sh.commit(kit, part, tint=(tint[0] * q, tint[1] * q, tint[2] * q * rng.uniform(0.94, 1.02), 1))
    return rows[-1][:-1]


def splinters(kit, part, base, axis, side, w, t, lengths, tint=(1.25, 1.12, 0.95)):
    """The torn end of a broken post: long wedges, one for each strip of the section."""
    base, axis, side = Vector(base), Vector(axis).normalized(), Vector(side)
    side = (side - axis * side.dot(axis)).normalized()
    up = axis.cross(side)
    rng, k = kit.rng, kit.wood_tiles
    cells = [(a, b) for a in range(4) for b in range(3)]
    for (a, b), length in zip(cells, lengths):
        cx, cy = ((a + 0.5) / 4 - 0.5) * w * 0.93, ((b + 0.5) / 3 - 0.5) * t * 0.93
        hw, ht = w / 8 * 1.02, t / 6 * 1.02
        lean = Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05)))
        u0, v0 = rng.random(), rng.random()
        sh = Sheet()
        rows, uvs = [], []
        for i, s in enumerate((0.0, 0.35, 0.7, 1.0)):
            thin = (1.0, 0.92, 0.60, 0.10)[i]
            slide = rng.uniform(-0.25, 0.25) * hw * s
            row = []
            for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
                row.append(sh.v(base + side * (cx + sx * hw * thin + slide + lean.x * length * s) + up * (cy + sy * ht * thin + lean.y * length * s) + axis * (length * s + (rng.uniform(-0.01, 0.01) if i else 0))))
            rows.append(row + [row[0]])
            uvs.append([(u0 + j * 0.05 * k, v0 + s * length * k) for j in range(5)])
        sh.grid(rows, uvs, WOOD)
        sh.f(rows[-1][:-1], uvs[-1][:-1], WOOD)
        sh.bm.normal_update()
        mid = base + side * cx + up * cy + axis * length * 0.4
        if sum(f.normal.dot(f.calc_center_median() - mid) for f in sh.bm.faces) < 0:
            for f in sh.bm.faces:
                f.normal_flip()
        q = rng.uniform(0.85, 1.1)
        sh.commit(kit, part, tint=(tint[0] * q, tint[1] * q, tint[2] * q, 1))


def pegs(kit, part, spots, normal, r=0.013):
    for p in spots:
        kit.nail(part, p, Vector(normal), r)


def build_house_timber():
    name = "HouseTimber"
    kit = Kit(TEX, seed=502, wood_tint=(0.66, 0.56, 0.47), wood_dark=1.0, dust=0.0, wear=0.0, weighted=True)
    kit.wood_set, kit.wood_tiles, kit.tone_size, kit.half_maps = "rough_wood", 0.80, 2048, True
    kit.ao_distance, kit.floor = 0.35, (0.05, 0.05, 0.045)
    in_daylight(kit)
    rng = kit.rng
    # the frame of the ground floor
    frame = kit.new_part("Frame")
    for x in (4.06, 15.94):
        for z in (7.94, -3.94):
            beam(kit, frame, (x, 0.45, z), (x, 4.72, z), 0.235, 0.235, side=X, rough=0.010)
    for z, s in ((7.985, 1), (-3.985, -1)):
        beam(kit, frame, (3.72, 4.61, z), (16.28, 4.61, z), 0.215, 0.20, side=Y, rough=0.009)
    for x in (4.015, 15.985):
        beam(kit, frame, (x, 4.625, -4.30), (x, 4.625, 8.30), 0.215, 0.20, side=Y, rough=0.009)
    for x, sx in ((4.06, 1), (15.94, -1)):  # curved-looking braces from post to wall plate
        for z, sz in ((8.03, 1), (-4.03, -1)):
            beam(kit, frame, (x + sx * 0.06, 3.70, z), (x + sx * 0.80, 4.52, z), 0.115, 0.07, side=Z, rough=0.006)
            pegs(kit, frame, [(x + sx * 0.12, 3.78, z + sz * 0.060), (x + sx * 0.70, 4.41, z + sz * 0.060)], (0, 0, sz))
    # under the big roof: fascia boards, rafter tails and the bedroom ceiling
    eaves = kit.new_part("Eaves")
    foot = lambda p: ROOF @ roof_warp(Vector(p))
    for k in range(8):
        a, b = (Vector((math.cos(q) * (R - 0.10), -RISE / 2 - 0.045, -math.sin(q) * (R - 0.10))) for q in (k * math.pi / 4, (k + 1) * math.pi / 4))
        beam(kit, eaves, foot(a), foot(b), 0.17, 0.034, side=Y, rough=0.004, segments=6)
        mid, along = (a + b) / 2, (b - a).normalized()
        out = Vector((mid.x, 0, mid.z)).normalized()
        for i in range(7):
            c = mid + along * ((i + 0.5) / 7 - 0.5) * 4.3
            beam(kit, eaves, foot(c - out * 0.24 - Y * 0.050), foot(c + out * 0.085 - Y * 0.055), 0.085, 0.105, side=along, rough=0.004, segments=2)
    for k in range(8):  # plate on top of the bedroom walls; the roof leans, so it closes the gap under it
        q = math.pi / 8 + k * math.pi / 4
        out, along = Vector((math.cos(q), 0, -math.sin(q))), Vector((math.sin(q), 0, math.cos(q)))
        c = out * 5.385 - Y * (RISE / 2 + 0.075)
        beam(kit, eaves, ROOF @ (c - along * 2.29), ROOF @ (c + along * 2.29), 0.29, 0.15, side=Y, rough=0.008)
    ceiling = kit.new_part("BedroomCeiling")
    low, half = -RISE / 2 + 0.02, (R - 0.08) * math.cos(math.pi / 8)
    chord = lambda x: min(half, (half * math.sqrt(2) - abs(x)) if abs(x) < half else 0.0) if abs(x) > half * math.tan(math.pi / 8) else half
    turn = Matrix.Rotation(math.pi / 8, 4, "Y")
    x = -half
    while x < half - 0.02:
        w = min(rng.uniform(0.17, 0.27), half - x)
        x0, x1 = x + 0.002, x + w - 0.002
        z0, z1 = chord(x0), chord(x1)
        y = low + rng.uniform(-0.004, 0.004)
        sh = Sheet()
        k, u0, v0 = kit.wood_tiles, rng.random(), rng.random()
        rows, uvs = [], []
        for i in range(9):
            s = i / 8
            row = [sh.v(ROOF @ turn @ Vector((xx, yy, -zz + 2 * zz * s))) for xx, yy, zz in ((x0, y + 0.015, z0), (x0 + 0.004, y, z0), (x1 - 0.004, y, z1), (x1, y + 0.015, z1))]
            rows.append(row)
            uvs.append([(u0 + d * k, v0 + 2 * half * s * k) for d in (0, 0.016, w, w + 0.016)])
        pieces(sh, rows, uvs, 2)
        sh.bm.normal_update()
        if sum(f.normal.y for f in sh.bm.faces) > 0:
            for f in sh.bm.faces:
                f.normal_flip()
        q = rng.uniform(0.62, 0.95)
        sh.commit(kit, ceiling, tint=(q, q, q * 0.97, 1))
        x += w
    sh = Sheet()  # dark above the boards, or the sky shows through the gaps
    rim = [ROOF @ Vector((math.cos(k * math.pi / 4) * (R - 0.12), low + 0.03, -math.sin(k * math.pi / 4) * (R - 0.12))) for k in range(8)]
    sh.f([sh.v(p) for p in rim[::-1]], [(p.x, p.z) for p in rim[::-1]], WOOD)
    sh.bm.normal_update()
    if next(iter(sh.bm.faces)).normal.y > 0:
        next(iter(sh.bm.faces)).normal_flip()
    kit.texel = 0.1
    sh.commit(kit, ceiling, tint=(0.05, 0.05, 0.05, 1))
    kit.texel = 1.0
    for i in range(5):
        c = (i - 2) * 1.95
        z = chord(c) - 0.05
        beam(kit, ceiling, ROOF @ turn @ Vector((-z, low - 0.075, c)), ROOF @ turn @ Vector((z, low - 0.075, c)), 0.15, 0.15, side=Y, rough=0.010)
    # porch
    porch = kit.new_part("Porch")
    zf = 10.22
    beam(kit, porch, (4.05, -0.455, zf), (4.05, 3.68, zf), 0.19, 0.19, side=X, rough=0.010)
    beam(kit, porch, (3.88, 3.765, zf), (8.52, 3.765, zf), 0.20, 0.19, side=Y, rough=0.009)
    beam(kit, porch, (4.09, 3.12, zf), (4.62, 3.70, zf), 0.13, 0.12, side=Z, rough=0.007)
    beam(kit, porch, (8.36, 3.15, zf), (7.78, 3.70, zf), 0.13, 0.12, side=Z, rough=0.007)
    pegs(kit, porch, [(4.05, 3.60, zf + 0.10), (4.16, 3.22, zf + 0.068), (4.52, 3.60, zf + 0.068), (7.90, 3.60, zf + 0.068)], Z)
    axis = Vector((0.12, 0.993, 0)).normalized()
    foot_ = Vector((8.35, 1.26, zf)) - axis * 1.665
    snap = foot_ + axis * 3.02
    beam(kit, porch, foot_, snap, 0.19, 0.19, side=X, rough=0.010)
    splinters(kit, porch, snap - axis * 0.004, axis, X, 0.19, 0.19, [0.12, 0.30, 0.18, 0.34, 0.52, 0.27, 0.16, 0.42, 0.22, 0.09, 0.20, 0.13])
    stub = Vector((8.36, 3.68, zf))  # what is left of the post still hangs from the lintel
    beam(kit, porch, stub, stub - Vector((-0.02, 0.24, 0)), 0.19, 0.19, side=X, rough=0.010, segments=2)
    splinters(kit, porch, stub - Vector((-0.02, 0.236, 0)), (0.02, -1, 0), X, 0.19, 0.19, [0.20, 0.10, 0.26, 0.09, 0.05, 0.15, 0.24, 0.08, 0.17, 0.30, 0.14, 0.22])
    # canopy: rafters on the lintel and on a plate at the wall, boards over them
    dip = lambda p: Vector((p.x, p.y - 0.045 * math.sin(math.pi * (p.x / 4.9 + 0.5)) * (0.4 + 0.6 * (p.z + 1.325) / 2.65), p.z))
    on = lambda x_, y, z: CANOPY @ dip(Vector((x_, y, z)))
    beam(kit, porch, (3.80, 4.21, 8.07), (8.60, 4.21, 8.07), 0.14, 0.12, side=Y, rough=0.007)
    for i in range(8):
        x_ = -2.30 + 4.60 * i / 7
        beam(kit, porch, on(x_, -0.055, -1.24), on(x_, -0.055, 1.30), 0.085, 0.105, side=X, rough=0.005, segments=4)
    z = -1.31
    while z < 1.27:
        w = min(rng.uniform(0.15, 0.23), 1.325 - z)
        if not 0.30 < z < 0.42:
            over = rng.uniform(-0.03, 0.03)
            beam(kit, porch, on(-2.42 + over, 0.012, z + w / 2), on(2.42 + over, 0.012, z + w / 2), 0.022, w - 0.008, side=CANOPY.to_3x3() @ Y, rough=0.002, segments=6, chamfer=0.003)
        else:  # one has come down at one end
            beam(kit, porch, on(-2.44, 0.012, z + w / 2), on(1.05, 0.012, z + w / 2), 0.022, w - 0.008, side=CANOPY.to_3x3() @ Y, rough=0.002, segments=5, chamfer=0.003)
        z += w
    for s in (-1, 1):
        beam(kit, porch, on(s * 2.435, 0.03, -1.30), on(s * 2.435, 0.03, 1.36), 0.15, 0.026, side=Y, rough=0.004, segments=4)
    beam(kit, porch, on(-2.45, -0.005, 1.335), on(2.45, -0.005, 1.335), 0.12, 0.026, side=Y, rough=0.004, segments=6)
    # hook and chain for the lantern
    hook = Vector((7.48, 3.70, 9.05))
    high = 4.045
    beam(kit, porch, (7.16, high + 0.025, 9.05), (7.86, high + 0.025, 9.05), 0.06, 0.075, side=Y, rough=0.003, segments=2)
    links = 7
    for i in range(links):
        c = hook + Y * ((i + 0.5) / links * (high - 3.70))
        h = (high - 3.70) / links * 0.72
        flat_ = X if i % 2 else Z
        loop = [c + Y * (h * math.cos(a)) + flat_ * (0.013 * math.sin(a)) for a in [TAU * j / 10 for j in range(11)]]
        kit.tube(porch, loop, 0.0036, IRON, segments=5, close_ends=False)
    finish(kit, name, [frame, eaves, ceiling, porch], 1024,
           [("porch", (3.4, 2.2, 13.6), (6.4, 3.2, 9.2)), ("post", (9.6, 3.0, 12.0), (8.4, 3.1, 10.1)), ("under", (6.4, 1.9, 11.6), (6.2, 4.0, 9.0)),
            ("eaves", (15.5, 6.6, 12.5), (12.0, 8.7, 6.0)), ("ceiling", (10.0, 6.2, 5.0), (10.0, 8.7, 1.0))])


# ---------------------------------------------------------------- small things on the front
def green(rng):
    k = rng.uniform(0.85, 1.12)
    return (0.62 * k, 1.05 * k, 0.72 * k)


def board(kit, part, m, L, W, T, tint, ragged=(0.0, 0.0), bow=0.0):
    """Weathered board: local x along it, y across, z out. Its ends may be broken off along the grain."""
    rng, seed, k = kit.rng, kit.rng.random() * 60, kit.wood_tiles
    n, e, c = 8, min(0.004, T * 0.3), 7
    front = [(-W / 2 + e + (W - 2 * e) * q / (c - 1), T / 2) for q in range(c)]
    ring = [(-W / 2, -T / 2), (-W / 2, T / 2 - e), *front, (W / 2, T / 2 - e), (W / 2, -T / 2), *[(y, -T / 2) for y, _ in front[-2:0:-1]]]
    around = [0.0]
    for a, b in zip(ring, ring[1:] + ring[:1]):
        around.append(around[-1] + math.hypot(a[0] - b[0], a[1] - b[1]))
    u0, v0 = rng.random(), rng.random()
    sh = Sheet()
    rows, uvs = [], []
    for i in range(n + 1):
        s = i / n
        row, uv = [], []
        for j, (y, z) in enumerate(ring):
            x = L * (s - 0.5)
            end = ragged[0] if i == 0 else ragged[1] if i == n else 0
            x += end * max(0.0, 0.5 + 0.8 * mnoise.noise(Vector((y * 20, 2.0, seed + i))) + 0.8 * mnoise.noise(Vector((y * 85, 5.0, seed + i)))) * (1 if i == 0 else -1)
            yy = y + 0.004 * mnoise.noise(Vector((s * L * 3, y * 6, seed)))
            row.append(sh.v((x, yy, z + bow * math.sin(math.pi * s))))
            uv.append((u0 + around[j] * k, v0 + x * k))
        rows.append(row + [row[0]])
        uvs.append(uv + [(u0 + around[-1] * k, uv[0][1])])
    sh.grid(rows, uvs, WOOD)
    for row, i in ((rows[0], 0), (rows[-1], n)):
        back = lambda j: 2 * c + 4 - j
        ends_ = [(0, 1, 2, 3, back(3)), *[(back(j), j, j + 1, back(j + 1)) for j in range(3, c)], (back(c), c, c + 1, c + 2, c + 3)]
        for face in ends_:
            q = [row[f] for f in face] if i else [row[f] for f in face[::-1]]
            sh.f(q, [(u0 + 0.3 + v.co.y * k, v0 + v.co.z * k) for v in q], WOOD)
    sh.bm.normal_update()
    if sum(f.normal.dot(f.calc_center_median()) for f in sh.bm.faces) < 0:
        for f in sh.bm.faces:
            f.normal_flip()
    sh.commit(kit, part, m, tint=(*tint, 1))


def build_house_front():
    name = "HouseFront"
    kit = Kit(TEX, seed=503, wood_dark=0.78, dust=0.0, wear=0.95, weighted=True)
    kit.wood_set, kit.wood_tiles, kit.tone_size, kit.half_maps = "rough_wood", 1.0, 1024, True
    kit.chips = (2.2, 2.2, 0.42)
    kit.under[WOOD] = ((0.105, 0.072, 0.047), 0.90, 0.0)
    kit.ao_distance, kit.floor = 0.12, (0.10, 0.09, 0.075)
    in_daylight(kit, 8.0)
    calm(kit, "linen", "rough_linen", (1.0, 1.0, 1.0), 1.2, (0.36, 0.30, 0.22), 0.80)
    kit.register("leaf", (0.050, 0.026, 0.010), (0.17, 0.095, 0.035), scale=70.0, rough=0.92, bump=0.5)
    rng = kit.rng
    # three boards across the window, whatever was at hand
    at_window = (13.5, 2.72, 8.06)
    boarded = kit.new_part("BoardedWindow")
    grey = lambda: (lambda q: (0.80 * q, 0.66 * q, 0.53 * q))(rng.uniform(0.72, 1.1))
    for (x, y, z), a, L, W, tint, ends, bow in (((13.50, 2.39, 8.078), -0.228, 1.66, 0.185, grey(), (0.0, 0.09), 0.006), ((13.56, 2.70, 8.094), -0.090, 1.60, 0.205, green(rng), (0.0, 0.0), 0.014),
                                                ((13.62, 2.99, 8.074), 0.050, 1.72, 0.170, grey(), (0.11, 0.0), 0.004), ((13.44, 3.23, 8.086), 0.300, 1.35, 0.120, grey(), (0.05, 0.03), 0.008)):
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z")
        board(kit, boarded, m, L, W, 0.030, tint, ends, bow)
        for s in (-1, 1):
            for dy in (-0.27, 0.22):
                p = m @ Vector((s * (L / 2 - 0.13) + rng.uniform(-0.02, 0.02), dy * W, 0.0155))
                kit.nail(boarded, p, (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 1), 0.0075)
    # the shutter of the porch window, hanging by its lower hinge
    m = place(((0.933, -0.178, 0.314), (0.199, 0.979, -0.035), (-0.302, 0.095, 0.949)), (9.15, 2.78, 8.13))
    shutter = kit.new_part("HangingShutter")
    W, H = 0.58, 1.59
    cuts, x = (0.152, 0.139, 0.148, 0.141), -W / 2
    for i, w in enumerate(cuts):
        drop = (0.0, 0.0, 0.015, 0.0)[i]
        board(kit, shutter, m @ basis(Y, X, (x + w / 2, -drop, 0.004 * (i % 2))) @ Matrix.Diagonal((1, 1, -1, 1)), H, w - 0.004, 0.026, green(rng), (0.0, 0.16 if i == 1 else 0.0))
        x += w
    for y, tilt in ((0.52, 0.02), (-0.50, -0.015)):
        for side in (1, -1):
            board(kit, shutter, m @ Matrix.Translation((0.0, y, side * 0.029)) @ Matrix.Rotation(tilt, 4, "Z"), W - 0.03, 0.105, 0.024, green(rng)) if side < 0 else None
        kit.iron(shutter, 0.46, 0.036, 0.0045, m @ Matrix.Translation((-0.055, y, 0.0215)) @ Matrix.Rotation(tilt, 4, "Z"))
        for dx in (-0.23, -0.08, 0.08, 0.14):
            kit.nail(shutter, m @ Vector((dx, y + dx * tilt, 0.0245)), m.to_3x3() @ Z, 0.0085)
        kit.tube(shutter, [m @ Vector((-W / 2 + 0.004, y + d, 0.022)) for d in (-0.030, 0.030)], 0.0095, IRON, segments=9)
    # a rag nailed up beside the door
    cloth = kit.new_part("ThresholdCloth")
    kit.soft = True
    sh = Sheet()
    nx, ny, CW, CH = 44, 22, 0.50, 0.62
    rows, uvs = [], []
    for i in range(ny + 1):
        t = i / ny
        row, uv = [], []
        for j in range(nx + 1):
            u = j / nx
            pull = abs(u - 0.04) if u < 0.52 else abs(u - 0.97)
            torn = CH * (0.80 + 0.30 * mnoise.noise(Vector((u * 4.2, 3.3, 0))) + 0.10 * mnoise.noise(Vector((u * 13, 1.3, 0))) + 0.05 * mnoise.noise(Vector((u * 41, 1.3, 0))) - 0.24 * math.exp(-((u - 0.67) / 0.075) ** 2))
            x = 4.74 + CW * (u + 0.028 * math.sin(t * 5 + u * 3) * t)
            y = 3.50 - 0.13 * min(pull, 0.47) ** 0.9 * (1 - 0.5 * t) - torn * t
            z = 8.052 + 0.012 * t + (0.016 + 0.020 * t) * (1 + math.sin(u * 19 + 0.8 * math.sin(t * 3))) * min(1.0, pull * 6)
            row.append(sh.v((x, y, z)))
            uv.append((u * CW * 2.2, y * 2.2))
        rows.append(row)
        uvs.append(uv)
    sh.grid(rows, uvs, "linen", flip=False)
    sh.bm.normal_update()
    if sum(f.normal.z for f in sh.bm.faces) < 0:
        for f in sh.bm.faces:
            f.normal_flip()
    sh.lining(0.0022)
    sh.bm.normal_update()

    def grime(c):  # rain has carried the dirt down, and something dark has soaked in at the hem
        wet = min(1.0, max(0.0, (3.24 - c.y) / 0.22 + 0.9 * mnoise.noise(Vector((c.x * 9, c.y * 7, 2.0)))))
        k = 0.95 + 0.35 * mnoise.noise(Vector((c.x * 14, c.y * 5, 8.0))) - 0.10
        return (k * (1 - 0.62 * wet), k * (1 - 0.76 * wet), k * (1 - 0.80 * wet))
    sh.commit(kit, cloth, tint=(1, 1, 1, 1), tint_fn=grime)
    kit.soft = False
    for u in (0.04, 0.97):
        kit.nail(cloth, (4.74 + CW * u, 3.492, 8.058), Z, 0.0075)
    # dead ivy climbing the corner
    vines = kit.new_part("DeadIvy")
    leaves = []

    def climb(p, heading, length, r, depth):
        pts, seed = [Vector((p[0], p[1], 8.012 + r * 0.8))], rng.random() * 99
        steps = max(4, int(length / 0.095))
        for i in range(steps):
            heading += 0.42 * mnoise.noise(Vector((i * 0.35, seed, 1.0))) - 0.10 * heading
            q = pts[-1] + Vector((math.sin(heading), math.cos(heading), 0)) * length / steps
            q.x = min(max(q.x, 14.1), 15.80)
            q.z = 8.010 + r * (1 - 0.6 * i / steps) + 0.010 * (1 + mnoise.noise(Vector((i * 0.8, seed, 7.0)))) + (0.075 if q.y < 1.23 else 0.0)
            pts.append(q)
            if depth and i > 1 and rng.random() < (0.30 if depth == 2 else 0.24):
                climb(q, heading + rng.choice((-1, 1)) * rng.uniform(0.5, 1.15), length * rng.uniform(0.25, 0.5) * (1 - 0.5 * i / steps), r * rng.uniform(0.40, 0.62), depth - 1)
            if rng.random() < 0.16 + 0.12 * (2 - depth):
                leaves.append((q, r))
        kit.tube(vines, pts, r, BARK, segments=6 if r > 0.006 else 4, radii=[r * (1 - 0.75 * i / steps) + 0.0012 for i in range(steps + 1)])

    kit.texel = 0.7
    for x, lean, L, r in ((15.42, -0.10, 3.6, 0.0170), (15.18, -0.22, 3.0, 0.0130), (15.60, 0.05, 2.7, 0.0120), (14.86, -0.20, 1.9, 0.0085)):
        climb((x, 0.70), lean, L, r, 2)
    kit.texel = 1.4
    for p, r in leaves:  # a few curled leaves that never dropped
        s = rng.uniform(0.022, 0.042)
        d = Matrix.Rotation(rng.uniform(-2.6, 2.6), 4, "Z") @ Matrix.Rotation(rng.uniform(0.2, 0.9), 4, "X")
        sh = Sheet()
        shape = [(0, 0), (0.62, -0.25), (0.95, 0.42), (0.48, 0.55), (0.32, 1.0), (0, 1.35)]
        curl = lambda x, y: 0.35 * abs(x) ** 1.5 + 0.28 * y * y - 0.1
        spine = [sh.v((0, y * s, curl(0, y) * s)) for y in (0, 0.5, 1.35)]
        for sx in (-1, 1):
            rim = [sh.v((sx * x * s, y * s, curl(x, y) * s)) for x, y in shape[1:5]]
            for tri in ((spine[0], rim[0], spine[1]), (rim[0], rim[1], spine[1]), (rim[1], rim[2], spine[1]), (rim[2], rim[3], spine[1]), (rim[3], spine[2], spine[1])):
                sh.f([sh.v(v.co) for v in tri], [(v.co.x * 9, v.co.y * 9) for v in tri], "leaf")
        sh.bm.normal_update()
        for f in sh.bm.faces:  # the back is never seen
            if f.normal.z < 0:
                f.normal_flip()
        k = rng.uniform(0.6, 1.15)
        sh.commit(kit, vines, Matrix.Translation(p + Vector((0, 0, r + 0.004))) @ d, tint=(k, k * rng.uniform(0.85, 1.1), k, 1))
    kit.texel = 1.0
    finish(kit, name, [boarded, shutter, cloth, vines], 1024,
           [("boards", (13.1, 2.9, 10.3), (13.5, 2.75, 8.0)), ("shutter", (9.0, 2.9, 10.3), (9.15, 2.78, 8.1)), ("cloth", (5.1, 3.1, 9.3), (4.99, 3.2, 8.05)), ("ivy", (14.6, 2.6, 11.9), (15.1, 2.5, 8.0))],
           origins={"BoardedWindow": at_window, "HangingShutter": (9.15, 2.78, 8.13), "ThresholdCloth": (4.99, 3.5, 8.05), "DeadIvy": (15.1, 0.7, 8.05)})


def build_well_rope():
    """One metre of rope, hung in the middle; the well stretches it (Items/well_key_winch.gd)."""
    name = "WellRope"
    kit = Kit(TEX, seed=504, weighted=True)
    kit.ao_distance = 0.02
    part = kit.new_part(name)
    n, turns = 84, 9
    for s in range(3):
        pts = [Vector((0.0085 * math.cos(TAU * (turns * i / n + s / 3)), i / n - 0.5, 0.0085 * math.sin(TAU * (turns * i / n + s / 3)))) for i in range(n + 1)]
        kit.tube(part, pts, 0.0102, ROPE, segments=6)
    finish(kit, name, [part], 1024, [("side", (0.35, 0.1, 0.45), (0, 0, 0))])


def build_weed_tuft():
    """Dry weeds for the yard. No pictures: the corner colours carry the look, and their alpha how far
    the wind moves them (materials/yard_wind.gdshader)."""
    name = "WeedTuft"
    kit = Kit(TEX, seed=505)
    rng = kit.rng
    bm = bmesh.new()
    col = bm.loops.layers.float_color.new("Color")

    def strip(pts, widths, side, low, high):
        rows = [(bm.verts.new(p - side * w / 2), bm.verts.new(p + side * w / 2)) for p, w in zip(pts[:-1], widths)]
        rows.append((bm.verts.new(pts[-1]),))
        for i in range(len(rows) - 1):
            a, b = rows[i], rows[i + 1]
            f = bm.faces.new((a[0], a[1], *b[::-1]))
            for loop in f.loops:
                t = min(1.0, max(0.0, loop.vert.co.y / 0.75))
                loop[col] = (*[low[c] + (high[c] - low[c]) * t ** 0.7 for c in range(3)], min(1.0, t ** 1.4))

    root, straw, sedge = (0.050, 0.052, 0.022), (0.46, 0.37, 0.19), (0.20, 0.24, 0.09)
    for i in range(46):
        a = rng.uniform(0, TAU)
        out = Vector((math.cos(a), 0, math.sin(a)))
        base = out * rng.uniform(0.0, 0.13)
        h = rng.uniform(0.28, 0.78) * (0.7 if i > 30 else 1.0)
        lean, droop = rng.uniform(0.08, 0.36), rng.uniform(0.0, 0.16)
        pts = [base + out * (lean * t * t + 0.02 * t) + Y * (h * t - droop * t ** 3) for t in (0, 0.36, 0.72, 1.0)]
        w = rng.uniform(0.010, 0.019)
        q = rng.uniform(0.7, 1.15)
        tip = straw if rng.random() < 0.62 else sedge
        strip(pts, (w, w * 0.92, w * 0.6), out.cross(Y).normalized(), root, tuple(c * q for c in tip))
    for i in range(6):  # stalks with what is left of the seed heads
        a = rng.uniform(0, TAU)
        out = Vector((math.cos(a), 0, math.sin(a)))
        h, lean = rng.uniform(0.62, 0.95), rng.uniform(0.05, 0.22)
        at = lambda t: out * (0.02 + lean * t * t) + Y * (h * t)
        side = out.cross(Y).normalized()
        strip([at(t) for t in (0, 0.5, 1.0)], (0.007, 0.005), side, root, (0.34, 0.26, 0.14))
        for j in range(7):
            t = 0.74 + 0.26 * j / 6
            d = (side * (1 if j % 2 else -1) * 0.8 + out * rng.uniform(-0.5, 0.5) + Y * 0.9).normalized()
            strip([at(t), at(t) + d * 0.014, at(t) + d * rng.uniform(0.024, 0.040)], (0.005, 0.014), Vector((-d.z, 0.2, d.x)).normalized(), (0.20, 0.14, 0.07), (0.42, 0.31, 0.17))
    bm.normal_update()
    bm.transform(propkit.GODOT_TO_BLENDER)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.shade_smooth()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    look = bpy.data.materials.new("WeedTuft_Mat")
    look.use_nodes = True
    node = look.node_tree.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Color"
    look.node_tree.links.new(node.outputs["Color"], look.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mesh.materials.append(look)
    propkit.save_blend(os.path.join(SRC, f"{name}_Game.blend"))
    export(name, [obj])
    kit.preview([obj], os.path.join(SRC, "renders", f"{name}_side.png"), (0.7, 0.55, 1.1), (0, 0.27, 0))
    print("BUILT", name, sum(len(p.vertices) - 2 for p in mesh.polygons), "triangles")


BUILDERS = {"HouseShell": build_house_shell, "HouseTimber": build_house_timber, "HouseFront": build_house_front, "WellRope": build_well_rope, "WeedTuft": build_weed_tuft}

if __name__ == "__main__":
    build(BUILDERS)
