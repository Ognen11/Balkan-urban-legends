"""Models the graveyard: headstones, crosses, the wall and the dug-out graves.
Uses the prop kit of Baba Roga's house (Models/BabaRoga/Props/BlenderSource/scripts/propkit.py).

blender -b --factory-startup --python build_graves.py -- <project folder> <output folder> <preview folder> [names...]
Godot space. A headstone stands at the origin and looks along +z, where its grave lies. A dug-out grave has its middle at
the origin and its head at -z; its earth_heap goes at HEAP, on its +x side.
"""
import bmesh, bpy, math, os, sys
import numpy as np
from mathutils import Matrix, Vector, noise

ROOT, OUT, SHOTS, *ONLY = sys.argv[sys.argv.index("--") + 1:]
PROPS = ROOT + "/Models/BabaRoga/Props/BlenderSource"
sys.path += [PROPS + "/scripts", ROOT + "/CityAssets/Props/BlenderSource"]
import propkit
from glb_plain_jpegs import clean
from propkit import Kit, basis, STONE, WOOD, IRON

V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
FLIP = propkit.GODOT_TO_BLENDER
SEEN = os.environ.get("PICTURES") != "0"
WIDE, LONG, DEEP = 1.1, 2.3, 1.6  # the opening of a grave; the burial counts on it


def fbm(p, f=1.0, seed=0.0):
    return noise.fractal(V(p) * f + V((seed, seed * 1.7, seed * 2.3)), 1.0, 2.0, 4)


def smooth(a, b, v):
    t = min(1, max(0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ---------- carving ----------
def carving(name, lines, wide, tall):
    """A picture of the letters, black where the chisel went."""
    path = SHOTS + "/carving_%s.png" % name
    scene = bpy.data.scenes.new("carve")
    world = bpy.data.worlds.new("white"); world.use_nodes = True
    next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (1, 1, 1, 1)
    scene.world = world
    black = bpy.data.materials.new("black"); black.use_nodes = True
    nt = black.node_tree; nt.nodes.clear()
    em, end = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeOutputMaterial")
    em.inputs[0].default_value = (0, 0, 0, 1); nt.links.new(em.outputs[0], end.inputs[0])
    made = []
    for text, size, y in lines:
        c = bpy.data.curves.new("t", "FONT")
        c.body, c.size, c.align_x, c.align_y = text, size, "CENTER", "CENTER"
        c.space_character = 1.12
        c.materials.append(black)
        o = bpy.data.objects.new("t", c); o.location = (0, y - tall / 2, 0)
        scene.collection.objects.link(o); made.append(o)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type, cam.data.ortho_scale, cam.location = "ORTHO", max(wide, tall), (0, 0, 2)
    scene.collection.objects.link(cam); scene.camera = cam
    scene.render.engine = "CYCLES"; scene.cycles.samples = 16; scene.cycles.device = "CPU"
    scene.render.resolution_x, scene.render.resolution_y = (1024, round(1024 * tall / wide)) if wide > tall else (round(1024 * wide / tall), 1024)
    scene.view_settings.view_transform = "Raw"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True, scene=scene.name)
    for o in made + [cam]: bpy.data.objects.remove(o)
    bpy.data.scenes.remove(scene)
    return path


def limestone(kit, kind, tint, path=None, wide=1, tall=1):
    """Weathered grey stone: the kit's lichen rock with most of its red taken out. path: letters cut into the side that
    looks along +z, partly worn away."""
    def build():
        mat = kit._textured_material(kind.capitalize(), "lichen_rock", tint, .7)
        nt = mat.node_tree
        new, link = nt.nodes.new, nt.links.new
        rock = nt.nodes["ALBEDO_SRC"]; rock.name = "ALBEDO_ROCK"
        grey = new("ShaderNodeHueSaturation"); grey.inputs["Saturation"].default_value = .38; grey.inputs["Value"].default_value = 1.15
        link(rock.outputs[0], grey.inputs["Color"])
        calm = new("ShaderNodeVectorMath"); calm.operation, calm.name = "MULTIPLY_ADD", "ALBEDO_SRC"
        calm.inputs[1].default_value = (.55,) * 3; calm.inputs[2].default_value = [.115 * t for t in tint]
        link(grey.outputs[0], calm.inputs[0]); link(calm.outputs[0], nt.nodes["BSDF"].inputs["Base Color"])
        if not path: return mat
        geo, split, joined = new("ShaderNodeNewGeometry"), new("ShaderNodeSeparateXYZ"), new("ShaderNodeCombineXYZ")
        link(geo.outputs["Position"], split.inputs[0])
        def math_(op, a, b):
            n = new("ShaderNodeMath"); n.operation = op
            for s, v in zip(n.inputs, (a, b)):
                if isinstance(v, (int, float)): s.default_value = v
                else: link(v, s)
            return n.outputs[0]
        link(math_("ADD", math_("DIVIDE", split.outputs[0], wide), .5), joined.inputs[0])
        link(math_("DIVIDE", split.outputs[2], tall), joined.inputs[1])
        img = new("ShaderNodeTexImage"); img.image = bpy.data.images.load(path); img.extension = "EXTEND"
        img.image.colorspace_settings.name = "Non-Color"
        link(joined.outputs[0], img.inputs[0])
        side, facing = new("ShaderNodeNewGeometry"), new("ShaderNodeSeparateXYZ")
        link(side.outputs["True Normal"], facing.inputs[0])
        front = math_("GREATER_THAN", math_("MULTIPLY", facing.outputs[1], -1.0), .75)
        wear = new("ShaderNodeTexNoise"); wear.inputs["Scale"].default_value = 7.0; wear.inputs["Detail"].default_value = 6
        link(geo.outputs["Position"], wear.inputs["Vector"])
        kept = new("ShaderNodeMapRange"); kept.inputs["From Min"].default_value = .30; kept.inputs["From Max"].default_value = .48
        link(wear.outputs[0], kept.inputs["Value"])
        cut = math_("MULTIPLY", math_("MULTIPLY", math_("SUBTRACT", 1.0, img.outputs[0]), front), kept.outputs[0])
        bsdf = nt.nodes["BSDF"]
        bump = new("ShaderNodeBump"); bump.inputs["Distance"].default_value = .012; bump.invert = True
        link(cut, bump.inputs["Height"])
        if bsdf.inputs["Normal"].links: link(bsdf.inputs["Normal"].links[0].from_socket, bump.inputs["Normal"])
        link(bump.outputs[0], bsdf.inputs["Normal"])
        old = nt.nodes["ALBEDO_SRC"]; old.name = "ALBEDO_PLAIN"
        shade = new("ShaderNodeVectorMath"); shade.operation, shade.name = "MULTIPLY", "ALBEDO_SRC"
        dark = new("ShaderNodeCombineXYZ")
        for i in range(3): link(math_("SUBTRACT", 1.0, math_("MULTIPLY", cut, .68)), dark.inputs[i])
        link(old.outputs[0], shade.inputs[0]); link(dark.outputs[0], shade.inputs[1])
        link(shade.outputs[0], bsdf.inputs["Base Color"])
        return mat
    kit.builders[kind] = build
    return kind


# ---------- shapes ----------
def loft(kit, part, kind, rings, matrix=None, rough=.012, chip=.03, sides=28):
    """Hewn stone from rings (y, half width, half depth). Edges are rounded and chipped."""
    tmp, seed = bmesh.new(), kit.rng.random() * 90
    loops = []
    for y, w, d in rings:
        loop = []
        for k in range(sides):
            a = 2 * math.pi * (k + .5) / sides
            c, s = math.cos(a), math.sin(a)
            p = V((w * math.copysign(abs(c) ** .22, c), y, d * math.copysign(abs(s) ** .22, s)))
            corner = min(1, abs(c * s) * 2) ** 3
            out = V((p.x, 0, p.z)).normalized()
            p += out * (rough * fbm(p, 5, seed) * 1.6) - out * max(0, fbm(p, 9, seed + 7) - .05) * chip * 2.2 * corner
            p.y += rough * fbm(p, 6, seed + 3) if 0 < y else 0
            loop.append(tmp.verts.new(p))
        loops.append(loop)
    for a, b in zip(loops, loops[1:]):
        for k in range(sides):
            tmp.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    tmp.faces.new(loops[0][::-1]); tmp.faces.new(loops[-1])
    for f in tmp.faces: f.smooth = True
    u0, v0 = kit.rng.random(), kit.rng.random()
    def uv(p, n):
        a, b = [(2, 1), (0, 2), (0, 1)][max(range(3), key=lambda i: abs(n[i]))]
        return (u0 + p[a] * .9, v0 + p[b] * .9)
    kit._add_local(part, tmp, matrix or Matrix(), kind, uv)


def slab_rings(top, half_depth, step=.06, sunk=.35):
    """Rings of a slab whose half width at a height is top(y), up to where that ends."""
    rings, y = [], -sunk
    while top(y) > .035:
        rings.append((y, top(y), half_depth * (1 - .25 * smooth(.09, .0, top(y)))))
        y += step if top(y + step) == top(y) else .018
    return rings


class Snow:
    """Snow and earth: surfaces that get the village's own materials in Godot. Darker where a vertex says so."""
    def __init__(self, name):
        self.name, self.bm = name, bmesh.new()
        self.tone = self.bm.loops.layers.color.new("Color")
        self.kinds = []

    def grid(self, kind, rows, tones=None, turn=False):
        if kind not in self.kinds: self.kinds.append(kind)
        made = [[self.bm.verts.new(p) for p in row] for row in rows]
        for j in range(len(rows) - 1):
            for i in range(len(rows[0]) - 1):
                at = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
                if turn: at.reverse()
                f = self.bm.faces.new([made[a][b] for a, b in at])
                f.smooth, f.material_index = True, self.kinds.index(kind)
                for loop, (a, b) in zip(f.loops, at):
                    t = tones[a][b] if tones else 1.0
                    loop[self.tone] = (t, t, t, 1)

    def dome(self, x, y, z, rx, rz, h, n=8, seed=0.0, kind="Snow", tone=1.0):
        rows = []
        for j in range(n + 1):
            row = []
            for i in range(n + 1):
                a, b = i / n * 2 - 1, j / n * 2 - 1
                # a square of points pulled into a circle, so the rim is round
                p = V((x + a * math.sqrt(1 - b * b / 2) * rx, 0, z + b * math.sqrt(1 - a * a / 2) * rz))
                r = min(1, math.hypot((p.x - x) / rx, (p.z - z) / rz))
                p.y = y + h * (1 - r ** 2.4) * (1 + .5 * fbm(p, 2.2, seed)) - (.05 if r > .97 else 0)
                row.append(p)
            rows.append(row)
        self.grid(kind, rows, [[tone] * (n + 1)] * (n + 1), turn=True)

    def cap(self, top, half, depth, h, seed=0.0, n=12):
        """Snow lying along the top edge of a stone. top(x) is the height of the stone there."""
        rows = []
        for j in range(7):
            b = j / 3 - 1
            rows.append([V((x, top(x) - .02 + (h * (1 + .7 * fbm((x, seed, 0), 5)) * max(0, 1 - abs(b) ** 2.5) ** .5 * max(.0, 1 - abs(x / half) ** 6) ** .5), b * depth * 1.02)) for x in [half * (i / n * 2 - 1) for i in range(n + 1)]])
        self.grid("Snow", rows, turn=True)

    def object(self):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=.0005)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.transform(FLIP); self.bm.to_mesh(mesh); self.bm.free()
        for k in self.kinds:
            mesh.materials.append(bpy.data.materials.get(k) or Kit.simple_material(k, (.75, .78, .84) if k == "Snow" else (.12, .075, .045), rough=.95))
        o = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(o)
        return o


def new_kit(seed, tint=(.80, .78, .74)):
    kit = Kit(PROPS + "/textures", seed=seed, wood_tint=(.72, .70, .68), wood_dark=.62, dust=.85)
    limestone(kit, STONE, tint)
    kit.floor = (.5, .53, .6)
    return kit


def frost(kit):
    """The kit's settled dust is frozen snow here."""
    for m in kit.materials:
        for n in m.node_tree.nodes:
            if n.type == "COMBXYZ" and abs(n.inputs[0].default_value - .20) < .001 and abs(n.inputs[1].default_value - .175) < .001:
                for i, c in enumerate((.60, .64, .71)): n.inputs[i].default_value = c


def finish(kit, name, part, snow, size=1024, cam=((1.0, 1.25, 2.3), (0, .5, 0))):
    obj = kit.finish_part(part)
    extra = [snow.object()] if snow else []
    frost(kit)
    kit.bake_and_export([obj], name, size, f"{OUT}/{name}.glb", SHOTS + "/baked", ao_samples=64, extras=extra)
    clean(f"{OUT}/{name}.glb")
    for o in extra: o.hide_render = False
    if SEEN: kit.preview([obj] + extra, f"{SHOTS}/{name}.png", *cam, size=(700, 800), samples=32)
    print("BUILT", name, sum(len(p.vertices) - 2 for o in [obj] + extra for p in o.data.polygons), "tris", flush=True)


def arch(half, straight, tall, shoulder=0.0):
    """Half width of a slab at a height: straight sides, then an arch, set in by a shoulder."""
    def at(y):
        if y <= straight: return half
        if y >= tall: return 0.0
        return (half - shoulder) * math.sqrt(max(0, 1 - ((y - straight) / (tall - straight)) ** 2))
    return at


def top_of(half, straight, tall, shoulder=0.0):
    def at(x):
        if abs(x) >= half - shoulder: return straight
        return straight + (tall - straight) * math.sqrt(max(0, 1 - (x / (half - shoulder)) ** 2))
    return at


# ---------- the models ----------
def headstone(name, seed, half, straight, tall, shoulder, depth, lines, tint):
    kit = new_kit(seed, tint)
    kind = limestone(kit, "carved", tint, carving(name, lines, half * 2, tall), half * 2, tall)
    part, snow = kit.new_part(name), Snow(name + "Snow")
    loft(kit, part, kind, slab_rings(arch(half, straight, tall, shoulder), depth))
    snow.cap(top_of(half, straight, tall, shoulder), half - shoulder * .9, depth, .05, seed)
    finish(kit, name, part, snow)


def stone_cross():
    kit = new_kit(41, (.74, .74, .70))
    part, snow = kit.new_part("stone_cross"), Snow("stone_crossSnow")
    loft(kit, part, STONE, [(-.3, .27, .17), (.0, .27, .17), (.1, .262, .165), (.17, .235, .145), (.2, .20, .12)])
    loft(kit, part, STONE, [(.15, .125, .085)] + [(y, .105 + .035 * smooth(.95, 1.28, y) + .02 * smooth(.45, .2, y), .08) for y in np.linspace(.2, 1.26, 16)] + [(1.285, .125, .07)])
    arm = basis(Y, -X, (0, .92, 0))  # its length runs along x
    loft(kit, part, STONE, [(-.375, .11, .068)] + [(x, .10 + .035 * abs(x) / .36, .076) for x in np.linspace(-.355, .355, 12)] + [(.375, .11, .068)], basis(Y, X, (0, .92, 0)))
    snow.cap(lambda x: 1.285, .13, .075, .06, 1, 6)
    for s in (-1, 1):
        rows = [[V((s * (.12 + .25 * i / 6), 1.035 + .014 * i / 6 + .045 * max(0, 1 - abs(b) ** 2.5) ** .5 * max(0, 1 - abs(i / 3 - 1) ** 4) ** .5, b * .08)) for i in range(7)] for b in np.linspace(-1, 1, 7)]
        snow.grid("Snow", rows, turn=s > 0)
    finish(kit, "stone_cross", part, snow)


def broken_slab():
    kit = new_kit(52, (.70, .72, .70))
    part, snow = kit.new_part("broken_slab"), Snow("broken_slabSnow")
    loft(kit, part, STONE, [(y, .31, .08) for y in np.linspace(-.3, .34, 9)] + [(.40, .29, .07), (.425, .24, .05)], rough=.03, chip=.07)
    fallen = Matrix.Translation((.08, .10, .62)) @ Matrix.Rotation(math.radians(24), 4, "Y") @ Matrix.Rotation(math.radians(82), 4, "X")
    loft(kit, part, STONE, [(-.03, .22, .05), (0, .29, .07)] + [(r[0], r[1], r[2]) for r in slab_rings(arch(.31, .38, .62), .08, sunk=-.03)], fallen, rough=.03, chip=.06)
    snow.dome(.18, .15, .86, .25, .24, .06, 8, 6)
    snow.cap(lambda x: .42, .26, .06, .05, 8)
    finish(kit, "broken_slab", part, snow)


def wood_cross():
    """An oak cross under two little roof boards, as they stand in village graveyards."""
    kit = new_kit(63)
    part, snow = kit.new_part("wood_cross"), Snow("wood_crossSnow")
    kit.plank(part, 1.75, .13, .075, basis(Y, X, (0, .55, 0)), bevel=.012)
    kit.plank(part, .74, .12, .06, basis(X, Y, (0, .98, .02)), bevel=.012)
    kit.plank(part, .40, .085, .05, basis(X, V((-.12, 1, 0)), (0, .62, .03)), bevel=.01)
    peak = 1.50
    for s in (-1, 1):
        d = V((s * .44, -.27, 0))
        kit.plank(part, d.length + .05, .24, .026, basis(d, Z, V((0, peak, 0)) + d / 2), bevel=.005)
        normal = V((s * .27, .44, 0)).normalized()
        rows = [[V((0, peak + .012, 0)) + d * (i / 8 * 1.05) + Z * (b * .125) + normal * (.055 * max(0, 1 - abs(b) ** 3) ** .5 * max(0, 1 - abs(i / 4 - 1) ** 8) ** .5 * (1 + .5 * fbm((i * .1, b, s), 3))) for i in range(9)] for b in np.linspace(-1, 1, 7)]
        snow.grid("Snow", rows, turn=s > 0)
    for p in ((-.03, 1.0), (.03, .96), (0, .62)): kit.nail(part, V((p[0], p[1], .052)), Z, .009)
    for s in (-1, 1):
        rows = [[V((s * (.075 + .29 * i / 6), 1.04 + .035 * max(0, 1 - abs(b) ** 2.5) ** .5 * max(0, 1 - abs(i / 3 - 1) ** 4) ** .5, .02 + b * .032)) for i in range(7)] for b in np.linspace(-1, 1, 5)]
        snow.grid("Snow", rows, turn=s > 0)
    finish(kit, "wood_cross", part, snow, cam=((1.1, 1.35, 2.6), (0, .72, 0)))


def wall(name, seed, low):
    """Two metres of dry stone wall with snow on it. low: it has fallen down towards +x."""
    kit = new_kit(seed, (.66, .66, .64))
    part, snow = kit.new_part(name), Snow(name + "Snow")
    rng, xs = kit.rng, np.linspace(-1.02, 1.02, 25)
    tops = np.zeros(25)
    for side in (-1, 1):
        y = -.14
        for course in range(5):
            h, x = (.25, .23, .20, .17, .15)[course], -1.0 - rng.uniform(0, .15)
            while x < .95:
                w = rng.uniform(.22, .5) * (1 - .1 * course)
                mid = min(.97, x + w / 2)
                if y + h * .7 < (.84 * (1 - .9 * smooth(.0, 1.0, mid)) if low else .84):
                    kit.stone(part, (w * 1.14, h * rng.uniform(1.12, 1.35), .36), basis(X, Y, (mid, y + h / 2 + rng.uniform(-.02, .02), side * (.17 - .02 * course) + rng.uniform(-.04, .04))), round_=.48, rough=.2, subdiv=2)
                    tops[abs(xs - mid) < w * .62] = np.maximum(tops[abs(xs - mid) < w * .62], y + h)
                x += w
            y += h
    tops = np.convolve(np.pad(tops, 1, "edge"), (.25, .5, .25), "valid")
    if not low: tops[0] = tops[-1] = .82
    else: tops[0] = .82
    still = lambda x: smooth(1.02, .5, abs(x))  # neighbours meet at the same height
    rows = [[V((x, t - .03 + (.10 + .07 * fbm((x, 0, seed), 2.3) * still(x)) * max(0, 1 - abs(b) ** 2.6) ** .5 - .13 * abs(b) ** 3, b * (.35 + .05 * fbm((x, b, seed), 3)))) for x, t in zip(xs, tops)] for b in np.linspace(-1, 1, 9)]
    snow.grid("Snow", rows, turn=True)
    for side in (-1, 1):
        rows = [[V((x, max(-.4, .24 * (1 - d / .6) ** 1.6 * (1 + 1.1 * fbm((x, side, seed), 1.7) * still(x)) if d < .6 else -.25), side * (.24 + d))) for x in xs] for d in (0, .12, .28, .45, .66)]
        snow.grid("Snow", rows, turn=side > 0)
    if low:  # stones that rolled off it, half buried
        for _ in range(4):
            kit.stone(part, (rng.uniform(.2, .36), rng.uniform(.14, .22), rng.uniform(.2, .3)), basis(V((1, 0, rng.uniform(-1, 1))), Y, (rng.uniform(.3, 1.15), .05, rng.choice((-1, 1)) * rng.uniform(.4, .8))), round_=.5, rough=.2)
    finish(kit, name, part, snow, 1024, ((1.9, 1.6, 2.8), (0, .3, 0)))


def soil_only(name, snow, cam):
    """No baked stone: only surfaces with the village's materials."""
    o = snow.object()
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", use_selection=True, export_yup=True, export_vertex_color="NAME", export_vertex_color_name="Color", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=False)
    if SEEN: KIT.preview([o], f"{SHOTS}/{name}.png", *cam, size=(900, 700), samples=32)
    print("BUILT", name, sum(len(p.vertices) - 2 for p in o.data.polygons), "tris", flush=True)


def open_grave(k):
    """A real hole: trodden snow around it, uneven earth walls and clods on the bottom."""
    global KIT
    KIT, snow = new_kit(80 + k), Snow("open_grave_%d" % k)
    seed = 11.0 * k + 2
    n = 64
    around = [2 * math.pi * k / n for k in range(n)] + [0.0]

    def ring(a, hx, hz):  # a rectangle with rounded corners
        c, s = math.cos(a), math.sin(a)
        r = (abs(c / hx) ** 7 + abs(s / hz) ** 7) ** (-1 / 7)
        return V((c * r, 0, s * r))

    def rim(a, out, y):
        p = ring(a, WIDE / 2, LONG / 2)
        ragged = .055 * fbm((p.x, 0, p.z), 2.4, seed) + .02 * fbm((p.x, y, p.z), 8, seed)
        p = ring(a, WIDE / 2 + out + ragged, LONG / 2 + out + ragged); p.y = y
        return p

    # Trodden snow from outside the missing ground up to the rim, earth on the last hand's breadth.
    rows, tones = [], []
    for t, y, tone in ((1.0, -.06, 1), (.9, -.02, 1), (.78, .01, 1), (.62, .022, 1), (.45, .034, .97), (.28, .05, .88), (.17, .05, .72)):
        row = []
        for a in around:
            edge = 1 + .16 * fbm((math.cos(a) * 1.5, seed, math.sin(a) * 1.5), 1.6)  # no straight line where it runs under the ground
            p = rim(a, 0, 0).lerp(ring(a, 2.2, 2.5) * edge, t)
            p.y = y + .03 * (fbm((p.x, 0, p.z), 3, seed) if t > .7 else abs(fbm((p.x, 0, p.z), 3, seed)))
            row.append(p)
        rows.append(row); tones.append([tone] * len(row))
    snow.grid("Snow", rows, tones, turn=True)
    lip = [rows[-1]]
    walls = [[1.0] * len(around)]
    for y, out, tone in ((.035, .10, 1), (.0, .03, 1), (-.10, .0, .95), (-.32, .02, .8), (-.6, -.01, .62), (-.9, .02, .46), (-1.2, .0, .34), (-1.45, -.03, .27), (-DEEP + .02, -.10, .24)):
        lip.append([rim(a, out + .035 * fbm((math.cos(a), y * 2, math.sin(a) * 2), 3.1, seed + 5), y) for a in around]); walls.append([tone] * len(around))
    snow.grid("Soil", lip, walls, turn=True)
    floor = [[V((WIDE * .56 * (i / 8 * 2 - 1), -DEEP + .07 * fbm((i * .3, seed, j * .3), 1.4) + .03, LONG * .54 * (j / 14 * 2 - 1))) for i in range(9)] for j in range(15)]
    snow.grid("Soil", floor, [[.23] * 9] * 15, turn=True)
    for c in range(7):
        x, z, r = KIT.rng.uniform(-.4, .4), KIT.rng.uniform(-.95, .95), KIT.rng.uniform(.05, .13)
        snow.dome(x, -DEEP, z, r, r * 1.2, r * 1.1, 5, c + seed, "Soil", .26)
    soil_only("open_grave_%d" % k, snow, ((-1.9, 2.6, 2.9), (.3, -.4, 0)))


HEAP = V((1.32, 0, .08))  # from the middle of the grave


def earth_heap(k):
    """The earth out of open_grave_k, a piece of its own so that the burial can shrink it. Its origin is its own middle."""
    global KIT
    KIT, snow = new_kit(180 + k), Snow("earth_heap_%d" % k)
    seed = 11.0 * k + 2
    # With clods rolled off it. The snow on its back comes from snowed.gdshader.
    rows, tones = [], []
    for j in range(27):
        b = j / 13 - 1
        row, tone = [], []
        for i in range(17):
            a = i / 8 - 1
            x, z = 1.32 + a * .62, b * 1.22 + .08
            r = min(1, (abs(a) ** 2 + abs(b) ** 3.2) ** .5)
            h = .62 * (1 - r) ** .85 * (1 + .45 * fbm((x, seed, z), 1.5)) + .07 * fbm((x, 0, z), 6, seed) * (1 - r ** 4)
            row.append(V((x, h + .02 - .5 * max(0, (abs(a) ** 2 + abs(b) ** 3.2) ** .5 - .9), z))); tone.append(.75 + .4 * fbm((x, 1, z), 3, seed))
        rows.append(row); tones.append(tone)
    snow.grid("Soil", rows, [[min(1, max(.4, t)) for t in r] for r in tones], turn=True)
    for c in range(15):
        a, r = KIT.rng.uniform(0, 6.28), KIT.rng.uniform(.03, .085)
        snow.dome(1.3 + math.cos(a) * KIT.rng.uniform(.5, .75), -.01, .08 + math.sin(a) * KIT.rng.uniform(.9, 1.4), r, r * 1.3, r * 1.2, 5, c, "Soil", .8)
    snow.bm.transform(Matrix.Translation(-HEAP))
    soil_only("earth_heap_%d" % k, snow, ((-2.4, 1.6, 2.2), (0, .2, 0)))


REST = "ОВДЕ ПОЧИВА"
def shoulder(name, seed, who, born, died):
    headstone(name, seed, .32, .92, 1.22, .07, .085, [(REST, .058, .97), (who, .10, .80), (born, .085, .62), (died, .085, .50)], (.80, .78, .74))


def round_(name, seed, who, years):
    headstone(name, seed, .28, .66, .94, .0, .075, [(REST, .055, .70), (who, .085, .55), (years, .062, .40)], (.68, .70, .66))


def tall(name, seed, he, she, born, died):
    headstone(name, seed, .21, 1.30, 1.46, .02, .15, [(REST, .044, 1.22), (he, .072, 1.08), ("И", .06, .97), (she, .072, .86), (born, .06, .68), (died, .06, .58)], (.86, .82, .76))


MODELS = {
    "slab_shoulder": lambda: shoulder("slab_shoulder", 11, "СТАНОЈЕ", "1841", "1906"), "slab_shoulder_b": lambda: shoulder("slab_shoulder_b", 12, "МИЛУТИН", "1857", "1912"),
    "slab_round": lambda: round_("slab_round", 22, "ПЕТРИЈА", "1868 1899"), "slab_round_b": lambda: round_("slab_round_b", 23, "ЈОВАН", "1890 1897"),
    "slab_tall": lambda: tall("slab_tall", 33, "РАДОЈЕ", "СТАНА", "1829", "1891"), "slab_tall_b": lambda: tall("slab_tall_b", 34, "ВУЈИЦА", "МАРТА", "1833", "1888"),
    "stone_cross": stone_cross, "broken_slab": broken_slab, "wood_cross": wood_cross,
    "wall_a": lambda: wall("wall_a", 91, False), "wall_b": lambda: wall("wall_b", 92, True), "wall_c": lambda: wall("wall_c", 93, False),
    "open_grave_0": lambda: open_grave(0), "open_grave_1": lambda: open_grave(1), "open_grave_2": lambda: open_grave(2),
    "earth_heap_0": lambda: earth_heap(0), "earth_heap_1": lambda: earth_heap(1), "earth_heap_2": lambda: earth_heap(2),
}
KIT = None
os.makedirs(OUT, exist_ok=True); os.makedirs(SHOTS, exist_ok=True)
for name in ONLY or MODELS:
    MODELS[name]()
