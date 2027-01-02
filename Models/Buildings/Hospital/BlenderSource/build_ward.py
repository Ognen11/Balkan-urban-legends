"""The hospital's beds and bedside cabinets, in the size and place of the plain boxes they replace.
Run:  python build_ward.py -- <output folder> <work folder> <bed|bedside>      (pip bpy or blender -b -P)
Godot space: the bed's head is at -z, the cabinet's front at +z."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ward_kit import *  # noqa: E402,F403

OUT, WORK, STAGE = sys.argv[sys.argv.index("--") + 1:][:3]
DECK = 0.445


def bed_frame(kit, part):
    for z, top, low in ((-0.985, 0.915, 0.50), (0.985, 0.745, 0.40)):
        s = math.copysign(1, z)
        pipe(kit, part, [(-0.435, 0.14, z), (-0.435, top, z), (0.435, top, z), (0.435, 0.14, z)], 0.0165, "chrome", bend=0.085, segments=14)
        for x in (-0.435, 0.435):  # the sleeve and bolt that hold the frame
            kit.lathe(part, (x, DECK - 0.075, z), [(0.0166, 0.0), (0.0215, 0.002), (0.0215, 0.068), (0.0166, 0.07)], "chrome", 14)
            dome(kit, part, (x, DECK - 0.04, z + s * 0.0215), (0, 0, s), 0.008, 0.005, "chrome", 6)
        h = top - 0.055 - low
        prism(kit, part, rounded(0.80, h, 0.05), 0.016, move(0, low + h / 2, z), "panel", 0.004, 2)
        for x in (-0.405, 0.405):
            for y in (low + 0.07, top - 0.13):
                slab(kit, part, (0.045, 0.022, 0.022), (x, y, z), "chrome", 0.003)
        pipe(kit, part, [(-0.42, low - 0.045, z), (0.42, low - 0.045, z)], 0.010, "chrome")
        for x, yaw in ((-0.435, 35 if z > 0 else -12), (0.435, 160 if z > 0 else 75)):
            caster(kit, part, (x, 0.17, z), "chrome", "rubber", 0.060, yaw, z > 0)
    # the long angle irons, the mesh deck with its springs, and the cross braces
    for x in (-0.415, 0.415):
        s = math.copysign(1, x)
        slab(kit, part, (0.005, 0.050, 1.94), (x, DECK - 0.025, 0), "enamel", 0.0015)
        slab(kit, part, (0.045, 0.005, 1.94), (x - s * 0.020, DECK - 0.0475, 0), "enamel", 0.0015)
    for z in np.linspace(-0.92, 0.92, 9):
        slab(kit, part, (0.80, 0.0035, 0.038), (0, DECK - 0.006, z), "enamel", 0.001)
    for z in (-0.55, 0.15, 0.72):
        pipe(kit, part, [(-0.41, DECK - 0.058, z), (0.41, DECK - 0.058, z)], 0.011, "enamel")
    # winding gear: a long screw from the foot to the back rest, and the folding crank
    pipe(kit, part, [(0.16, DECK - 0.105, 0.965), (0.16, DECK - 0.105, -0.10)], 0.008, "chrome", segments=8)
    kit.lathe(part, (0, 0, 0), [(0.0, -0.11), (0.017, -0.11), (0.017, 0.11), (0.0, 0.11)], "enamel", 12, matrix=move(0.16, DECK - 0.105, 0.05) @ turn(90, "X"))
    for x in (0.13, 0.19):
        slab(kit, part, (0.005, 0.10, 0.030), (x, DECK - 0.075, -0.10), "enamel", 0.001)
    pipe(kit, part, [(0.16, DECK - 0.105, -0.09), (0.16, DECK - 0.03, -0.42)], 0.009, "enamel")
    pipe(kit, part, [(0.16, DECK - 0.105, 0.955), (0.16, DECK - 0.105, 1.006), (0.16, DECK - 0.195, 1.006), (0.16, DECK - 0.195, 1.030)], 0.0065, "chrome", bend=0.012, segments=8)
    kit.lathe(part, (0, 0, 0), [(0.0, 0.0), (0.011, 0.001), (0.013, 0.02), (0.011, 0.03), (0.0, 0.031)], "rubber", 12, matrix=move(0.16, DECK - 0.195, 1.000) @ turn(90, "X"))
    # the board with her chart on the foot end
    slab(kit, part, (0.235, 0.325, 0.004), (-0.19, 0.545, 1.000), "board", 0.001, turn(0, "X"))
    slab(kit, part, (0.205, 0.285, 0.0018), (-0.188, 0.532, 1.0030), "paper", 0.0003, move(-0.188, 0.532, 1.0030) @ turn(1.4, "Z") @ move(0.188, -0.532, -1.0030))
    slab(kit, part, (0.10, 0.022, 0.009), (-0.19, 0.693, 1.006), "chrome", 0.002)
    for y in (0.50, 0.522, 0.544, 0.566, 0.60, 0.622, 0.458, 0.436):
        slab(kit, part, (0.16 if y < 0.6 else 0.10, 0.0024, 0.0004), (-0.188, y, 1.00405), "ink", 0.0001, segments=1)
    for s in (-1, 1):  # two hooks over the end tube
        pipe(kit, part, [(-0.19 + s * 0.08, 0.70, 1.000), (-0.19 + s * 0.08, 0.770, 1.0045), (-0.19 + s * 0.08, 0.770, 0.960), (-0.19 + s * 0.08, 0.735, 0.962)], 0.003, "chrome", bend=0.012, segments=6)
    # guard rails: up on the left, dropped on the right
    for s, drop in ((-1, 0.0), (1, 0.235)):
        x = s * 0.452
        y0, y1 = 0.535 - drop, 0.775 - drop
        pipe(kit, part, [(x, y0, -0.62), (x, y1, -0.62), (x, y1, 0.24), (x, y0, 0.24), (x, y0, -0.62 + 0.05), (x, y0, -0.621)], 0.0115, "chrome", bend=0.045, segments=10)
        for z in np.linspace(-0.45, 0.07, 4):
            pipe(kit, part, [(x, y0, z), (x, y1, z)], 0.0065, "chrome", segments=8)
        for z in (-0.53, 0.15):  # the posts they slide on
            slab(kit, part, (0.010, 0.27, 0.030), (s * 0.434, DECK - 0.005, z), "enamel", 0.002)
            slab(kit, part, (0.024, 0.032, 0.036), (x - s * 0.008, y0, z), "chrome", 0.004)
            dome(kit, part, (s * 0.442, DECK + 0.06, z), (s, 0, 0), 0.011, 0.007, "rubber", 10)


def bed():
    kit = new_kit(11)
    painted(kit, "enamel", (0.40, 0.42, 0.38), (0.56, 0.57, 0.51))
    painted(kit, "panel", (0.28, 0.35, 0.30), (0.40, 0.47, 0.41), under=(0.16, 0.12, 0.08), rough=0.34, scale=3.0)
    metal(kit, "chrome", (0.26, 0.27, 0.27), (0.52, 0.53, 0.53), 0.24)
    kit.register("rubber", (0.020, 0.019, 0.018), (0.060, 0.056, 0.052), scale=20.0, rough=0.85)
    kit.register("pedal", (0.20, 0.03, 0.02), (0.30, 0.05, 0.03), scale=12.0, rough=0.5)
    kit.register("board", (0.10, 0.055, 0.028), (0.17, 0.10, 0.05), scale=14.0, rough=0.7)
    kit.register("paper", (0.50, 0.45, 0.33), (0.66, 0.61, 0.48), scale=6.0, rough=0.95)
    kit.register("ink", (0.03, 0.03, 0.05), (0.05, 0.05, 0.09), scale=6.0, rough=0.8)
    kit.register_textured("sheet", "rough_linen", LINEN, 0.6)
    kit.register_textured("blanket", "poly_wool_herringbone", WOOL, 1.3)
    kit.register("tick", (0.42, 0.38, 0.29), (0.56, 0.52, 0.42), scale=7.0, rough=0.95, bump=0.25)
    frame = kit.new_part("Frame")
    bed_frame(kit, frame)
    solid_floor = lambda: cushion(0.87, 1.93, 0.150, nx=14, nz=28)
    lying = move(0, DECK, 0)

    def mattress(part, stains, top_edge=True):
        add_soft(kit, part, cushion(0.855, 1.925, 0.148, seed=2.0, nx=20, nz=34), "tick", stains, 1.0, lying)
        for y in (0.012, 0.136)[:1 + top_edge]:  # piping round the edges
            pts = [Vector((q.x, DECK + y, q.z)) for q in oval(0.4265, 0.9615, 0, 16, 72)]
            kit.texel = 0.4
            kit.tube(part, pts + pts[:2], 0.0045, "tick", segments=6)
            kit.texel = 1.0

    def solids(pillow_at=None):
        a = solid_floor()
        bmesh.ops.transform(a, matrix=lying, verts=a.verts)
        got = [a]
        if pillow_at is not None:
            p = cushion(0.64, 0.40, 0.125, True, 1.0, 20, 16)
            bmesh.ops.transform(p, matrix=pillow_at, verts=p.verts)
            got.append(p)
        return got

    inside = lambda co: Vector((max(-0.4385, min(0.4385, co.x)), co.y, max(-0.963, min(0.963, co.z))))
    top = DECK + 0.150

    def cut(bm, keep):
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
        return bm

    rest = lambda name, *args, **kw: kept(os.path.join(WORK, name + ".npz"), lambda: drape(*args, **kw))
    only = os.environ.get("CLOTH", "made used").split()
    # made, but long ago: tucked sheet, blanket with the sheet folded over it
    made = kit.new_part("LinenMade")
    used = kit.new_part("LinenUsed")
    if "made" in only:
        mattress(made, blotch(3), False)
        at = move(0.01, top - 0.006, -0.745) @ turn(3, "Y")
        add_soft(kit, made, cushion(0.64, 0.40, 0.125, True, 1.0, 34, 26), "sheet", blotch(1, [(0.04, 0.02, 0.15, 0.8)], 0.16), 2.0, at)
        bm = rest("made_sheet", (1.20, 0.90), (64, 52), lambda x, z: (x, top + 0.07 + 0.02 * abs(x), z - 0.52), solids(), 45, (0.06, 0.0), (6, 4), 1, 0.4, after=inside, target=3000, slant=0.5, rub=9)
        add_cloth(kit, made, cut(bm, lambda c: c.z < -0.20), "sheet", blotch(5, [(0.1, -0.5, 0.20, 0.7)], 0.14), 2.0, hem=None)
        wool = rest("made_wool", (1.28, 1.36), (74, 80), lambda x, z: (x + 0.01, top + 0.09 + 0.02 * abs(x), z + 0.285), solids(), 50, (0.07, 0.0), (5, 5), 7, 0.8, 0.4, after=inside, target=4600, slant=0.7, rub=9)
        cuff = rest("made_cuff", (1.25, 0.32), (74, 20), lambda x, z: (x, top + 0.12 + 0.02 * abs(x), z - 0.290), [*solids(), wool.copy()], 50, (0.06, 0.0), (6, 1), 3, 0.4, 0.3, after=lambda c: inside(c) + Vector((0, 0.006, 0)), target=1400, slant=0.2, rub=9)
        add_cloth(kit, made, wool, "blanket", blotch(9, (), 0.22), 2.2, hem=("blanket", 0.004))
        add_cloth(kit, made, cuff, "sheet", blotch(4, (), 0.14), 2.0, hem=("sheet", 0.003))
    # left in a hurry: blanket thrown to the foot end, sheet dragged half off the mattress
    if "used" in only:
        mattress(used, blotch(6, [(-0.05, 0.15, 0.30, 1.0), (0.18, -0.25, 0.16, 0.8)], 0.2), False)
        at = move(-0.07, top - 0.006, -0.735) @ turn(-16, "Y")
        add_soft(kit, used, cushion(0.64, 0.40, 0.125, True, 6.0, 34, 26), "sheet", blotch(2, [(0.05, 0.0, 0.17, 1.0)], 0.22), 2.0, at)
        spin = turn(7, "Y")
        bm = rest("used_sheet", (1.24, 1.66), (76, 104), lambda x, z: tuple(spin @ Vector((x + 0.02, top + 0.09 + 0.02 * abs(x), z + 0.02))), solids(), 50, (0.13, 0.0), (6, 6), 11, 0.3, after=inside, target=5200, slant=0.9, rub=14)
        spin = turn(-12, "Y")
        wool = rest("used_wool", (1.22, 1.30), (76, 82), lambda x, z: tuple(spin @ Vector((x, top + 0.15 + 0.02 * abs(x), z + 0.48))), [*solids(), bm.copy()], 60, (0.0, 0.40), (3, 5), 21, 0.8, 0.4, after=lambda c: inside(c) + Vector((0, 0.005, 0)), target=6000, slant=0.25, rub=18)
        calm(wool)
        add_cloth(kit, used, bm, "sheet", blotch(7, [(-0.05, 0.10, 0.30, 1.0), (0.2, -0.3, 0.12, 0.8)], 0.22), 2.0, hem=("sheet", 0.003))
        add_cloth(kit, used, wool, "blanket", blotch(8, (), 0.25), 2.2, hem=("blanket", 0.004))
    kit.apart = {"LinenUsed": 4.0}
    return kit, [frame, made, used], "WardBed", 2048, [("made", ("Frame", "LinenMade"), (1.5, 1.5, 1.9), (0, 0.45, 0)), ("used", ("Frame", "LinenUsed"), (1.5, 1.5, 1.9), (0, 0.45, 0)), ("head", ("Frame", "LinenUsed"), (-1.2, 1.5, -1.3), (0, 0.45, 0))]


def calm(bm, rounds=6):
    """Heavy wool has no small puckers: irons them out and leaves the big folds."""
    for _ in range(rounds):
        for k in (0.55, -0.50):
            new = {v: v.co.lerp(sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges), k) for v in bm.verts if not v.is_boundary}
            edge = {v: v.co.lerp(sum((e.other_vert(v).co for e in v.link_edges if e.is_boundary), Vector()) / 2, k) for v in bm.verts if v.is_boundary and sum(e.is_boundary for e in v.link_edges) == 2}
            for v, c in {**new, **edge}.items():
                v.co = c


LINEN = (1.75, 1.18, 0.66)   # the scan is blue
WOOL = (0.53, 0.83, 0.88)


def main():
    os.makedirs(WORK, exist_ok=True)
    kit, parts, name, size, views = {"bed": bed, "bedside": globals().get("bedside")}[STAGE]()
    objs = bake(kit, parts, name, size, OUT, WORK)
    for suffix, show, eye, aim in views:
        if os.environ.get("CLOTH", suffix) != suffix:
            continue
        for o in objs:
            o.hide_render = bool(show) and o.name not in show
        kit.preview([o for o in objs if not o.hide_render], os.path.join(WORK, f"{name}_{suffix}.png"), eye, aim, (1200, 860), 32) if not os.environ.get("LOOK") else kit.preview([o for o in objs if not o.hide_render], os.path.join(WORK, f"{name}_{suffix}.png"), eye, aim, (900, 640), 8)


if __name__ == "__main__":
    main()
