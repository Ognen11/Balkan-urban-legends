"""Studio renders of FlipPhone.blend.  blender -b FlipPhone.blend --python render_concepts.py -- <out dir> [ui.png] [shot ...]"""
import bpy, math, os, sys
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
out = args[0]
ui = next((a for a in args[1:] if a.endswith(".png")), None)
only = [a for a in args[1:] if not a.endswith(".png")]
s = bpy.context.scene
s.render.engine = 'CYCLES'
s.cycles.device = 'CPU'
s.cycles.samples = 32
s.cycles.use_denoising = True
s.render.resolution_x, s.render.resolution_y = 1100, 825
s.view_settings.view_transform = 'AgX'
world = bpy.data.worlds.new("Studio")
s.world = world
if not world.node_tree:
    world.use_nodes = True
next(n for n in world.node_tree.nodes if n.type == 'BACKGROUND').inputs[0].default_value = (0.012, 0.014, 0.018, 1)
if ui:
    m = bpy.data.materials["Screen"]
    p = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    t = m.node_tree.nodes.new('ShaderNodeTexImage')
    t.image = bpy.data.images.load(ui)
    m.node_tree.links.new(t.outputs[0], p.inputs["Emission Color"])
    p.inputs["Emission Strength"].default_value = 1.6
    p.inputs["Base Color"].default_value = (0, 0, 0, 1)
hinge = bpy.data.objects["Hinge"]
root = bpy.data.objects["FlipPhone"]
hinge.animation_data_clear()


def light(loc, size, power, color):
    d = bpy.data.lights.new("L", 'AREA'); d.size = size; d.energy = power; d.color = color
    o = bpy.data.objects.new("L", d); s.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()


light((-0.42, -0.06, 0.34), 0.20, 3.2, (1.0, 0.80, 0.60))
light((0.45, 0.10, 0.20), 0.12, 2.2, (0.55, 0.75, 1.0))
light((0.0, -0.45, 0.25), 0.5, 0.35, (1, 1, 1))
light((0.0, 0.1, -0.45), 0.4, 1.4, (0.8, 0.85, 1.0))
bpy.ops.mesh.primitive_plane_add(size=4, location=(0, 0, -0.0126))
floor = bpy.context.object
fm = bpy.data.materials.new("Floor")
if not fm.node_tree:
    fm.use_nodes = True
fp = next(n for n in fm.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
fp.inputs["Base Color"].default_value = (0.045, 0.040, 0.036, 1); fp.inputs["Roughness"].default_value = 0.55
floor.data.materials.append(fm)
cd = bpy.data.cameras.new("C"); cam = bpy.data.objects.new("C", cd); s.collection.objects.link(cam); s.camera = cam
cd.clip_start = 0.005
cd.dof.use_dof = False


def shot(name, angle, eye, target, lens, flip=False, lift=0.0):
    if only and name not in only:
        return
    hinge.rotation_euler = (math.radians(angle), 0, 0)
    root.rotation_euler = (0, math.pi if flip else 0, 0)
    root.location = (0, 0, lift)
    cam.location = eye
    cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler()
    cd.lens = lens
    s.render.filepath = os.path.join(out, "phone_%s.png" % name)
    bpy.ops.render.render(write_still=True)


shot("open", 24, (0.13, -0.24, 0.23), (0.0, 0.004, 0.012), 52)
shot("front", 24, (0.0, -0.13, 0.33), (0.0, 0.006, 0.012), 55)
shot("closed", 180, (0.13, -0.17, 0.19), (0.0, -0.045, 0.0), 58)
shot("keys", 24, (0.05, -0.15, 0.10), (0.0, -0.052, 0.0), 50)
shot("half", 95, (0.21, -0.17, 0.12), (0.0, -0.02, 0.03), 50)
