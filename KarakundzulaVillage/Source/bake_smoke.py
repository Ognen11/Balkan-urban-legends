"""Simulates the smoke over a chimney in Blender and packs it into the looping sheet for chimney_smoke.gdshader.

blender -b --factory-startup --python bake_smoke.py -- <work folder> <sheet.png> [resolution, 0 packs the last bake again]
Red is how thick the smoke is, green how much moonlight reaches it.
"""
import bpy, glob, math, os, random, sys, time
import numpy as np
import openvdb
import OpenImageIO as oiio

WORK, SHEET, *rest = sys.argv[sys.argv.index("--") + 1:]
RES = int(rest[0]) if rest else 112
FPS, WARM, FRAMES, OVERLAP = 15, 150, 128, 40  # the overlap is faded over the start, so the film loops
WIDE, DEEP, TALL = 5.0, 4.0, 11.0
ACROSS, DOWN, CELL_X, CELL_Y, RIM = 16, 8, 128, 256, 3


def bake():
    random.seed(7)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    last = WARM + FRAMES + OVERLAP
    scene.frame_start, scene.frame_end, scene.render.fps = 1, last, FPS
    bpy.ops.mesh.primitive_cube_add(location=(0, 0, TALL / 2))
    domain = bpy.context.object
    domain.scale = WIDE / 2, DEEP / 2, TALL / 2
    bpy.ops.object.transform_apply(location=False, rotation=False)
    domain.modifiers.new("Fluid", "FLUID").fluid_type = "DOMAIN"
    d = domain.modifiers["Fluid"].domain_settings
    d.domain_type, d.resolution_max, d.use_adaptive_domain = "GAS", RES, False
    d.alpha, d.beta, d.vorticity = .0, .3, .02
    d.use_dissolve_smoke, d.dissolve_speed, d.use_dissolve_smoke_log = True, 110, True
    for side in ("front", "back", "left", "right", "top"):
        setattr(d, "use_collision_border_" + side, False)
    d.cache_directory = os.path.join(WORK, "cache")
    d.cache_type, d.cache_frame_start, d.cache_frame_end = "ALL", 1, last
    bpy.ops.mesh.primitive_uv_sphere_add(location=(0, 0, .3))
    mouth = bpy.context.object
    mouth.scale = .3, .3, .14
    mouth.modifiers.new("Fluid", "FLUID").fluid_type = "FLOW"
    f = mouth.modifiers["Fluid"].flow_settings
    f.flow_type, f.flow_behavior, f.temperature = "SMOKE", "INFLOW", .6
    f.use_initial_velocity, f.velocity_coord = True, (0, 0, 1.7)
    for t in range(1, last + 1, 6):  # a wood fire smokes in puffs
        f.density = max(.35, .9 + .35 * math.sin(t * .23) + random.uniform(-.3, .3))
        f.keyframe_insert("density", frame=t)
    for size, strength, speed in ((1.6, .13, .8), (.5, .06, 1.1)):  # restless air, rising with the smoke
        bpy.ops.object.effector_add(type="TURBULENCE")
        air = bpy.context.object
        air.field.size, air.field.strength, air.field.flow = size, strength, 0
        for t in (1, last):
            air.location.z = speed * t / FPS
            air.keyframe_insert("location", frame=t)
    start = time.time()
    bpy.context.view_layer.objects.active = domain
    domain.select_set(True)
    bpy.ops.fluid.bake_all()
    print("BAKED %.0f s" % (time.time() - start), flush=True)


def pack():
    files = sorted(glob.glob(WORK + "/cache/data/fluid_data_*.vdb"))[WARM:WARM + FRAMES + OVERLAP]
    size = [n + 1 for n in openvdb.read(files[0], "shadow").evalActiveVoxelBoundingBox()[1]]
    thick = np.zeros([len(files)] + size, np.float32)
    for k, f in enumerate(files):
        openvdb.read(f, "density").copyToArray(thick[k])
    for k in range(OVERLAP):  # the end runs into the start
        w = (k + 1) / (OVERLAP + 1)
        thick[k] = thick[k] * w + thick[FRAMES + k] * (1 - w)
    thick = thick[:FRAMES]
    print("grid", size, "at the rim:", thick[:, 0].max(), thick[:, -1].max(), "of", thick.max(), "by height:", [round(float(v), 2) for v in thick.max((0, 1, 2))[::max(1, size[2] // 10)]])
    voxel = TALL / size[2]
    # Moonlight comes down through the smoke; the thick parts keep it from what lies under them.
    light = np.exp(-2.5 * voxel * (np.cumsum(thick[..., ::-1], 3)[..., ::-1] - thick))
    n = np.exp(-5.0 * voxel * np.cumsum(thick, 2))  # what still reaches the eye, from the front to the back
    part = np.concatenate([np.ones_like(n[:, :, :1]), n[:, :, :-1]], 2) - n
    cover = part.sum(2)
    lit = (part * light).sum(2) / np.maximum(cover, 1e-4)
    lit = np.where(cover > .002, lit, .7)
    ease = lambda t: np.clip(t, 0, 1) ** 2 * (3 - 2 * np.clip(t, 0, 1))
    x, y = np.arange(size[0]), np.arange(size[2])
    cover *= ease(np.minimum(x, x[::-1]) / (size[0] * .12))[None, :, None] * ease((size[2] - 1 - y) / (size[2] * .45))[None, None]
    sheet = np.zeros((DOWN * CELL_Y, ACROSS * CELL_X, 3), np.float32)
    a, b = CELL_Y - 2 * RIM, CELL_X - 2 * RIM
    for k in range(FRAMES):
        cell = np.stack([np.sqrt(cover[k]), lit[k], np.zeros_like(cover[k])], 2).transpose(1, 0, 2)[::-1]  # the shader squares it
        big = oiio.ImageBufAlgo.resize(oiio.ImageBuf(np.ascontiguousarray(cell)), "cubic", roi=oiio.ROI(0, b, 0, a)).get_pixels(oiio.FLOAT)
        top, left = k // ACROSS * CELL_Y + RIM, k % ACROSS * CELL_X + RIM
        sheet[top:top + a, left:left + b] = big
    image = oiio.ImageBuf(oiio.ImageSpec(sheet.shape[1], sheet.shape[0], 3, oiio.UINT8))
    image.set_pixels(oiio.ROI(), np.ascontiguousarray(np.clip(sheet, 0, 1)))
    assert image.write(SHEET), image.geterror()


if RES:
    bake()
pack()
