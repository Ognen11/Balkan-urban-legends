"""Stages the two family portraits that hang in Baba Roga's bedroom and photographs them with
Cycles. The family are simple modelled figures (nobody real); in the second picture the game's own
Baba Roga stands behind the daughter. keepsake_art.py ages the pictures.
Run:  python3 keepsake_photos.py <BabaRoga_RefMatch.glb> <output folder>"""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

WITCH, OUT = sys.argv[-2:]
SIZE = (720, 900)


def material(name, colour, rough=0.85):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1)
    b.inputs["Roughness"].default_value = rough
    return m


class Figure:
    """Clay-like person made of blended balls; z up, looking towards -y, standing on z = 0."""

    count = 0

    def __init__(self, at, height, turn=0.0):
        self.at, self.s, self.turn = Vector(at), height / 1.75, turn
        self.parts = {}

    def _meta(self, mat):
        if mat not in self.parts:
            # metaballs whose names differ only in the number melt together, so each gets its own
            Figure.count += 1
            label = f"p{Figure.count}x"
            mb = bpy.data.metaballs.new(label)
            mb.resolution = mb.render_resolution = 0.018 * max(0.6, self.s)
            mb.threshold = 0.6
            ob = bpy.data.objects.new(label, mb)
            bpy.context.scene.collection.objects.link(ob)
            ob.data.materials.append(MATS[mat])
            ob.matrix_world = Matrix.Translation(self.at) @ Matrix.Rotation(self.turn, 4, "Z") @ Matrix.Scale(self.s, 4)
            self.parts[mat] = ob
        return self.parts[mat].data

    def ball(self, mat, p, r):
        """Ellipsoid with half axes r = (x, y, z)."""
        e = self._meta(mat).elements.new(type="ELLIPSOID")
        m = max(r)
        e.co = p
        e.radius = m * 1.42
        e.size_x, e.size_y, e.size_z = (k / m for k in r)
        return e

    def limb(self, mat, pts, r0, r1, step=0.035):
        step = min(step, max(r0, r1) * 0.8) if step == 0.035 else step
        n = 0
        for a, b in zip(pts, pts[1:]):
            a, b = Vector(a), Vector(b)
            steps = max(2, int((b - a).length / step))
            for k in range(steps + 1):
                n += 1
        i = 0
        for a, b in zip(pts, pts[1:]):
            a, b = Vector(a), Vector(b)
            steps = max(2, int((b - a).length / step))
            for k in range(steps + 1):
                r = r0 + (r1 - r0) * i / max(1, n - 1)
                self.ball(mat, a.lerp(b, k / steps), (r, r, r))
                i += 1

    def head(self, z=1.60, y=-0.01, x=0.0, tilt=0.0):
        self.ball("skin", (x, y, z), (0.078, 0.092, 0.112))
        self.ball("skin", (x, y - 0.018, z - 0.055), (0.058, 0.070, 0.062))  # jaw
        self.ball("skin", (x, y - 0.100, z - 0.012), (0.013, 0.017, 0.026))  # nose
        for s in (-1, 1):
            self.ball("dark", (x + s * 0.032, y - 0.086, z + 0.016), (0.015, 0.010, 0.0085))
            self.ball("hair", (x + s * 0.033, y - 0.092, z + 0.036), (0.022, 0.009, 0.006))
        self.ball("lip", (x, y - 0.091, z - 0.056), (0.022, 0.008, 0.006))
        self.limb("skin", [(x * 0.7, y + 0.02, z - 0.11), (x * 0.4, y + 0.03, z - 0.20)], 0.050, 0.055)

    def cloth(self, mat, rings, folds=0, depth=0.0, seed=0):
        """Skirt or coat skirt: rings of (z, rx, ry), wavy towards the hem."""
        rnd = random.Random(seed)
        ph = [rnd.uniform(0, 6.28) for _ in range(3)]
        bm = bmesh.new()
        seg = 72
        rows = []
        for j, (z, rx, ry) in enumerate(rings):
            f = j / (len(rings) - 1)
            row = []
            for i in range(seg):
                a = 2 * math.pi * i / seg
                w = 1 + depth * f * (0.7 * math.sin(folds * a + ph[0]) + 0.3 * math.sin(folds * 1.7 * a + ph[1]))
                row.append(bm.verts.new((rx * w * math.cos(a), ry * w * math.sin(a), z)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for i in range(seg):
                bm.faces.new((a[i], b[i], b[(i + 1) % seg], a[(i + 1) % seg]))
        me = bpy.data.meshes.new("cloth")
        bm.normal_update()
        bm.to_mesh(me)
        ob = bpy.data.objects.new("cloth", me)
        me.materials.append(MATS[mat])
        me.shade_smooth()
        bpy.context.scene.collection.objects.link(ob)
        ob.matrix_world = Matrix.Translation(self.at) @ Matrix.Rotation(self.turn, 4, "Z") @ Matrix.Scale(self.s, 4)
        m = ob.modifiers.new("s", "SUBSURF")
        m.levels = m.render_levels = 2

    def torso(self, mat, rings, seed=0):
        """Jacket, blouse or shirt body from the hem (first ring) to the collar (last ring)."""
        self.cloth(mat, rings, 6, -0.012, seed)

    # ------------------------------------------------------------ people
    def man(self):
        self.head()
        for s in (-1, 1):
            self.limb("trousers", [(s * 0.09, 0, 0.92), (s * 0.105, -0.01, 0.50), (s * 0.11, 0, 0.10)], 0.085, 0.060)
            self.ball("dark", (s * 0.115, -0.06, 0.035), (0.045, 0.125, 0.038))
            self.limb("coat", [(s * 0.170, 0.0, 1.395), (s * 0.232, 0.02, 1.13), (s * 0.225, -0.05, 0.86)], 0.060, 0.043)
            self.ball("skin", (s * 0.226, -0.075, 0.79), (0.030, 0.038, 0.050))
            self.ball("dark", (s * 0.026, -0.108, 1.572), (0.030, 0.010, 0.009))  # moustache
            for z in (1.20, 1.10, 1.00):
                self.ball("linen", (s * 0.045, -0.128, z), (0.010, 0.006, 0.010))  # buttons
        self.torso("coat", [(0.78, 0.196, 0.142), (0.90, 0.178, 0.132), (1.04, 0.156, 0.118), (1.18, 0.172, 0.124), (1.30, 0.186, 0.116), (1.39, 0.178, 0.090), (1.44, 0.130, 0.066), (1.475, 0.070, 0.058)], 1)
        self.ball("linen", (0, -0.088, 1.40), (0.040, 0.020, 0.060))
        self.ball("dark", (0, -0.104, 1.36), (0.013, 0.010, 0.060))  # tie
        # shajkaca cap
        self.ball("coat", (0, 0.004, 1.700), (0.088, 0.104, 0.040))
        self.ball("coat", (0, -0.006, 1.728), (0.072, 0.094, 0.024))

    def woman(self, scarf="scarf"):
        self.head()
        self.ball(scarf, (0, 0.030, 1.635), (0.098, 0.100, 0.112))
        self.ball(scarf, (0, 0.045, 1.52), (0.090, 0.075, 0.105))
        self.limb(scarf, [(-0.075, -0.015, 1.53), (-0.02, -0.070, 1.455), (0.02, -0.070, 1.455), (0.075, -0.015, 1.53)], 0.022, 0.022)
        self.ball(scarf, (0.0, -0.105, 1.40), (0.030, 0.014, 0.055))
        self.torso("blouse", [(1.02, 0.128, 0.102), (1.14, 0.142, 0.110), (1.25, 0.156, 0.120), (1.35, 0.160, 0.098), (1.41, 0.122, 0.070), (1.455, 0.062, 0.054)], 7)
        for s in (-1, 1):
            self.limb("blouse", [(s * 0.142, 0.0, 1.355), (s * 0.200, -0.01, 1.12), (s * 0.06, -0.150, 1.01)], 0.056, 0.038)
            self.ball("skin", (s * 0.030, -0.165, 1.00), (0.036, 0.026, 0.028))
        self.cloth("skirt", [(1.08, 0.128, 0.104), (0.98, 0.165, 0.134), (0.70, 0.225, 0.190), (0.35, 0.275, 0.240), (0.03, 0.310, 0.275)], 11, 0.075, 2)
        self.cloth("linen", [(1.03, 0.110, 0.140), (0.75, 0.120, 0.212), (0.34, 0.130, 0.256)], 3, 0.02, 3)

    def girl(self):
        self.head()
        self.ball("hair", (0, 0.022, 1.645), (0.096, 0.100, 0.100))
        for s in (-1, 1):  # plaits
            self.limb("hair", [(s * 0.085, 0.0, 1.55), (s * 0.100, -0.060, 1.40), (s * 0.095, -0.125, 1.22)], 0.026, 0.017, step=0.034)  # beads of hair
            self.ball("linen", (s * 0.095, -0.130, 1.21), (0.030, 0.014, 0.018))
            self.limb("linen", [(s * 0.128, 0.0, 1.35), (s * 0.186, -0.01, 1.12), (s * 0.172, -0.04, 0.90)], 0.052, 0.034)
            self.ball("skin", (s * 0.172, -0.045, 0.85), (0.026, 0.026, 0.038))
            self.limb("linen", [(s * 0.075, 0, 0.45), (s * 0.075, 0, 0.10)], 0.045, 0.038)
            self.ball("dark", (s * 0.078, -0.045, 0.035), (0.040, 0.095, 0.034))
        self.torso("blouse", [(1.03, 0.122, 0.098), (1.14, 0.130, 0.104), (1.25, 0.140, 0.104), (1.345, 0.142, 0.090), (1.405, 0.108, 0.066), (1.45, 0.060, 0.052)], 8)
        self.ball("linen", (0, -0.068, 1.405), (0.055, 0.024, 0.022))
        self.cloth("skirt", [(1.06, 0.125, 0.101), (0.92, 0.190, 0.160), (0.65, 0.245, 0.215), (0.38, 0.280, 0.250)], 10, 0.08, 4)

    def boy(self):
        self.head()
        self.ball("hair", (0, 0.016, 1.655), (0.092, 0.100, 0.082))
        for s in (-1, 1):
            self.limb("trousers", [(s * 0.080, 0, 0.92), (s * 0.095, 0, 0.46)], 0.082, 0.066)
            self.limb("skin", [(s * 0.095, 0, 0.44), (s * 0.095, 0, 0.12)], 0.046, 0.034)
            self.ball("dark", (s * 0.100, -0.045, 0.035), (0.042, 0.105, 0.036))
            self.limb("linen", [(s * 0.142, 0.0, 1.365), (s * 0.200, 0.0, 1.12), (s * 0.188, -0.03, 0.88)], 0.055, 0.036)
            self.ball("skin", (s * 0.188, -0.035, 0.83), (0.027, 0.028, 0.040))
            self.limb("trousers", [(s * 0.070, -0.098, 0.98), (s * 0.075, -0.112, 1.18), (s * 0.085, -0.085, 1.36), (s * 0.085, 0.0, 1.415)], 0.013, 0.013)
        self.torso("linen", [(0.94, 0.140, 0.104), (1.06, 0.138, 0.104), (1.20, 0.146, 0.108), (1.32, 0.152, 0.098), (1.40, 0.125, 0.074), (1.455, 0.062, 0.054)], 9)


def witch(at, scale, turn, shoulder):
    """Baba Roga from the game, leaning on her staff, her left hand on the girl's shoulder."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=WITCH)
    new = [o for o in bpy.data.objects if o not in before]
    rig = next(o for o in new if o.type == "ARMATURE")
    root = bpy.data.objects.new("witch", None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    root.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(scale, 4)
    goal = bpy.data.objects.new("goal", None)
    bpy.context.scene.collection.objects.link(goal)
    goal.location = shoulder
    pole = bpy.data.objects.new("pole", None)
    bpy.context.scene.collection.objects.link(pole)
    pole.location = Vector(at) + Vector((0.9, 0.2, 1.0))
    ik = rig.pose.bones["Forearm_L"].constraints.new("IK")
    ik.target, ik.chain_count = goal, 2
    ik.pole_target = pole
    fingers = bpy.data.objects.new("fingers", None)
    bpy.context.scene.collection.objects.link(fingers)
    fingers.location = Vector(shoulder) + Vector((-0.045, -0.30, -0.20))
    turn_hand = rig.pose.bones["Hand_L"].constraints.new("DAMPED_TRACK")
    turn_hand.target, turn_hand.track_axis = fingers, "TRACK_Y"
    bpy.context.view_layer.update()


def box(size, at, mat, turn=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=(0, 0, turn))
    o = bpy.context.object
    o.scale = size
    o.data.materials.append(MATS[mat])
    return o


def stage():
    """Front of the old house: plaster, a door standing open on darkness, trodden ground."""
    box((8, 0.2, 4), (0, 1.1, 2), "plaster")
    box((1.10, 0.24, 2.35), (0.55, 1.08, 1.17), "black")
    for x in (-0.06, 1.16):
        box((0.14, 0.30, 2.45), (x, 1.02, 1.22), "timber")
    box((1.50, 0.32, 0.16), (0.55, 1.02, 2.48), "timber")
    box((1.6, 0.5, 0.12), (0.55, 0.80, 0.03), "timber")
    box((8, 8, 0.1), (0, -2, -0.05), "ground")
    # a small window with a cross bar
    box((0.70, 0.05, 0.62), (-1.10, 0.99, 1.62), "black")
    for s in ((0.80, 0.08, 0.07), (0.05, 0.07, 0.66)):
        box(s, (-1.10, 0.975, 1.62 if s[0] < 0.5 else 1.29), "timber")
    box((0.70, 0.06, 0.04), (-1.10, 0.975, 1.62), "timber")


def shoot(name, cam, look, lens=52.0):
    sc = bpy.context.scene
    data = bpy.data.cameras.new("c")
    data.lens = lens
    ob = bpy.data.objects.new("c", data)
    sc.collection.objects.link(ob)
    ob.location = cam
    ob.rotation_euler = (Vector(look) - Vector(cam)).to_track_quat("-Z", "Y").to_euler()
    sc.camera = ob
    for loc, energy, size in (((-3.0, -4.0, 4.2), 420, 2.2), ((3.5, -3.5, 2.5), 90, 3.0)):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.size = energy, size
        o = bpy.data.objects.new("l", l)
        o.location = loc
        o.rotation_euler = (Vector((0, 0.3, 1.0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)
    sc.render.engine = "CYCLES"
    draft = os.environ.get("PROPKIT_FAST") == "1"
    sc.cycles.samples = 12 if draft else 40
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = SIZE
    sc.render.resolution_percentage = 60 if draft else 100
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)


MATS = {}


def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    for k, c in {"skin": (0.52, 0.42, 0.34), "dark": (0.02, 0.018, 0.016), "hair": (0.045, 0.035, 0.03), "lip": (0.22, 0.12, 0.10),
                 "trousers": (0.06, 0.055, 0.05), "coat": (0.10, 0.085, 0.07), "linen": (0.62, 0.58, 0.50), "blouse": (0.30, 0.25, 0.21),
                 "scarf": (0.40, 0.36, 0.30), "skirt": (0.085, 0.07, 0.065), "black": (0.008, 0.008, 0.008), "plaster": (0.36, 0.33, 0.28),
                 "timber": (0.10, 0.08, 0.06), "ground": (0.20, 0.17, 0.13)}.items():
        MATS[k] = material(k, c)
    g = MATS["glint"] = material("glint", (0.9, 0.9, 0.85), 0.2)
    b = g.node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = (1, 0.97, 0.9, 1)
    b.inputs["Emission Strength"].default_value = 1.6
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.35, 0.36, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    bpy.context.scene.world = world
    stage()


def first():
    """The whole family: father, mother, daughter and little son."""
    fresh()
    Figure((-0.52, 0.10, 0), 1.80, 0.10).man()
    Figure((0.12, 0.05, 0), 1.63, -0.06).woman()
    Figure((0.62, -0.18, 0), 1.33, -0.16).girl()
    Figure((-0.16, -0.42, 0), 1.06, 0.04).boy()
    shoot("photo_raw_1.png", (0.05, -4.05, 1.38), (0.05, 0, 0.98), 50)


def second():
    """Years later: only the daughter is left, and somebody else keeps her company."""
    fresh()
    Figure((0.30, -0.16, 0), 1.42, -0.03).girl()
    witch((0.62, 0.62, 0.0), 1.36, -0.10, (0.455, -0.035, 1.200))
    shoot("photo_raw_2.png", (0.12, -3.35, 1.34), (0.36, 0, 1.06), 52)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    first()
    second()
    print("PHOTOS_DONE")
