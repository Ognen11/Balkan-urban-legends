"""Simulates a hearth fire in Blender, for hearth_flames.gdshader. pack_fire.py turns the result into a texture.

blender -b --factory-startup --python bake_fire.py -- <work folder> [resolution]
"""
import bpy, math, os, random, sys, time

OUT, *rest = sys.argv[sys.argv.index("--") + 1:]
RES = int(rest[0]) if rest else 96
STIR = float(rest[1]) if len(rest) > 1 else 2.0
WARM, FRAMES, OVERLAP = 45, 128, 24  # the overlap is faded over the start, so the film loops
WIDE, DEEP, TALL = 1.3, .8, 1.75
random.seed(4)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
last = WARM + FRAMES + OVERLAP
scene.frame_start, scene.frame_end, scene.render.fps = 1, last, 30


def add(kind, name, at, size, turn=0):
    getattr(bpy.ops.mesh, "primitive_%s_add" % kind)(location=at, rotation=(0, 0, turn))
    o = bpy.context.object
    o.name, o.scale = name, size
    return o


domain = add("cube", "Domain", (0, 0, TALL / 2), (WIDE / 2, DEEP / 2, TALL / 2))
bpy.ops.object.transform_apply(location=False, rotation=False)
domain.modifiers.new("Fluid", "FLUID").fluid_type = "DOMAIN"
d = domain.modifiers["Fluid"].domain_settings
d.domain_type, d.resolution_max = "GAS", RES
d.use_adaptive_domain = False
d.alpha, d.beta, d.vorticity = .0, 1.0, .12
d.burning_rate, d.flame_smoke, d.flame_vorticity, d.flame_ignition, d.flame_max_temp = 1.15, 0, .45, 1.4, 2.6
d.use_noise = False
for side in ("front", "back", "left", "right", "top"):
    setattr(d, "use_collision_border_" + side, False)
d.cache_directory = os.path.join(OUT, "cache")
d.cache_type, d.cache_frame_start, d.cache_frame_end = "ALL", 1, last

# Fuel comes out between the logs, in patches that flare up and calm down.
for k in range(9):
    x = -.36 + .09 * k
    o = add("uv_sphere", "Fuel%d" % k, (x, random.uniform(-.13, .13), .1), (.075, .06, .035), random.random())
    o.modifiers.new("Fluid", "FLUID").fluid_type = "FLOW"
    f = o.modifiers["Fluid"].flow_settings
    f.flow_type, f.flow_behavior = "FIRE", "INFLOW"
    f.use_initial_velocity, f.velocity_coord = True, (0, 0, .25)
    middle = 1 - (x / .5) ** 2
    phase = random.random() * 6
    for t in range(1, last + 1, 5):
        f.fuel_amount = max(.12, middle * (.75 + .55 * math.sin(t * .17 + phase) + random.uniform(-.25, .25)))
        f.keyframe_insert("fuel_amount", frame=t)

# Restless air, moving up with the fire. Without it the flames rise in straight stripes.
for size, strength, speed in ((.30, STIR, .9), (.11, STIR * .6, 1.3)):
    bpy.ops.object.effector_add(type="TURBULENCE")
    air = bpy.context.object
    air.field.size, air.field.strength, air.field.flow = size, strength, 0
    for t in (1, last):
        air.location.z = speed * t / 30
        air.keyframe_insert("location", frame=t)
    for layer in air.animation_data.action.layers:
        for c in layer.strips[0].channelbags[0].fcurves:
            for key in c.keyframe_points:
                key.interpolation = "LINEAR"

start = time.time()
bpy.context.view_layer.objects.active = domain
domain.select_set(True)
bpy.ops.fluid.bake_all()
print("BAKED %.0f s" % (time.time() - start), flush=True)
