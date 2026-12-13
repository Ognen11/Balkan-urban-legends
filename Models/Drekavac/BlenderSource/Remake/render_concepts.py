"""Render concept views of drekavac_highpoly.blend matched to the reference plates and
compose each next to its plate.  blender -b drekavac_highpoly.blend --python render_concepts.py -- [views]
Outputs go to Remake/concepts/.
"""
import sys, os, math, json
import numpy as np
import bpy
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, '..', 'ModelingReferences')
OUT = os.path.join(HERE, 'concepts')
os.makedirs(OUT, exist_ok=True)
argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
WANT = set(argv) if argv else None
SAMPLES = int(os.environ.get('DREK_SAMPLES', '48'))
SCALE = float(os.environ.get('DREK_SCALE', '1.0'))

scene = bpy.context.scene
sculpt = bpy.data.objects['Drekavac_Sculpt']
extras = json.loads(sculpt['extras'])
LM = extras['landmarks']


def srgb(c):
    c = np.asarray(c, dtype=np.float64) / 255.0
    return tuple(np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)) + (1.0,)


# ------------------------------------------------------------------ render setup
scene.render.engine = 'CYCLES'
prefs = bpy.context.preferences.addons['cycles'].preferences
for dev_type in ('OPTIX', 'CUDA'):
    try:
        prefs.compute_device_type = dev_type
        prefs.get_devices()
        if any(d.type == dev_type for d in prefs.devices):
            for d in prefs.devices:
                d.use = d.type == dev_type
            scene.cycles.device = 'GPU'
            break
    except Exception:
        pass
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.view_settings.view_transform = 'Standard'
scene.view_settings.look = 'None'
scene.render.film_transparent = False

world = bpy.data.worlds.new('Studio') if not scene.world else scene.world
scene.world = world
world.use_nodes = True
wn = world.node_tree.nodes
wl = world.node_tree.links
wn.clear()
bg_cam = wn.new('ShaderNodeBackground'); bg_cam.inputs[0].default_value = srgb([118, 114, 112]); bg_cam.inputs[1].default_value = 1.0
bg_lit = wn.new('ShaderNodeBackground'); bg_lit.inputs[0].default_value = srgb([180, 178, 176]); bg_lit.inputs[1].default_value = 0.25
lp = wn.new('ShaderNodeLightPath')
mix = wn.new('ShaderNodeMixShader')
outw = wn.new('ShaderNodeOutputWorld')
wl.new(lp.outputs['Is Camera Ray'], mix.inputs[0])
wl.new(bg_lit.outputs[0], mix.inputs[1])
wl.new(bg_cam.outputs[0], mix.inputs[2])
wl.new(mix.outputs[0], outw.inputs[0])

# Skin shader: baked-in colour zones and AO + procedural mottling and wrinkles.
skin = bpy.data.materials.new('Concept Skin')
skin.use_nodes = True
nt = skin.node_tree
N, L = nt.nodes, nt.links
p = N['Principled BSDF']
attr = N.new('ShaderNodeAttribute'); attr.attribute_name = 'Col'; attr.attribute_type = 'GEOMETRY'
tc = N.new('ShaderNodeTexCoord')
mott = N.new('ShaderNodeTexNoise'); mott.inputs['Scale'].default_value = 9.0; mott.inputs['Detail'].default_value = 8.0
mott.inputs['Roughness'].default_value = 0.62
L.new(tc.outputs['Object'], mott.inputs['Vector'])
ramp = N.new('ShaderNodeValToRGB')
ramp.color_ramp.elements[0].position = 0.52; ramp.color_ramp.elements[0].color = (0, 0, 0, 1)
ramp.color_ramp.elements[1].position = 0.72; ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
L.new(mott.outputs['Fac'], ramp.inputs['Fac'])
rust = N.new('ShaderNodeMix'); rust.data_type = 'RGBA'; rust.blend_type = 'MULTIPLY'
rust.inputs['B'].default_value = srgb([196, 150, 124])
L.new(ramp.outputs['Color'], rust.inputs['Factor'])
L.new(attr.outputs['Color'], rust.inputs['A'])
speck = N.new('ShaderNodeTexVoronoi'); speck.inputs['Scale'].default_value = 140.0
L.new(tc.outputs['Object'], speck.inputs['Vector'])
sp_ramp = N.new('ShaderNodeValToRGB')
sp_ramp.color_ramp.elements[0].position = 0.0; sp_ramp.color_ramp.elements[0].color = (0.82, 0.78, 0.76, 1)
sp_ramp.color_ramp.elements[1].position = 0.12; sp_ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
L.new(speck.outputs['Distance'], sp_ramp.inputs['Fac'])
spk = N.new('ShaderNodeMix'); spk.data_type = 'RGBA'; spk.blend_type = 'MULTIPLY'; spk.inputs['Factor'].default_value = 1.0
L.new(rust.outputs['Result'], spk.inputs['A'])
L.new(sp_ramp.outputs['Color'], spk.inputs['B'])
L.new(spk.outputs['Result'], p.inputs['Base Color'])
p.inputs['Roughness'].default_value = 0.62
p.inputs['Subsurface Weight'].default_value = 0.08
p.inputs['Subsurface Radius'].default_value = (0.02, 0.012, 0.01)
p.inputs['Subsurface Scale'].default_value = 0.05
# Bump: fine wrinkles + pores.
wr = N.new('ShaderNodeTexWave'); wr.wave_type = 'BANDS'; wr.inputs['Scale'].default_value = 90.0
wr.inputs['Distortion'].default_value = 22.0; wr.inputs['Detail'].default_value = 4.0
L.new(tc.outputs['Object'], wr.inputs['Vector'])
pores = N.new('ShaderNodeTexNoise'); pores.inputs['Scale'].default_value = 420.0; pores.inputs['Detail'].default_value = 3.0
L.new(tc.outputs['Object'], pores.inputs['Vector'])
addb = N.new('ShaderNodeMath'); addb.operation = 'ADD'
L.new(wr.outputs['Fac'], addb.inputs[0]); L.new(pores.outputs['Fac'], addb.inputs[1])
bump = N.new('ShaderNodeBump'); bump.inputs['Strength'].default_value = 0.25; bump.inputs['Distance'].default_value = 0.003
L.new(addb.outputs[0], bump.inputs['Height'])
L.new(bump.outputs['Normal'], p.inputs['Normal'])
sculpt.data.materials.clear()
sculpt.data.materials.append(skin)

# Lights: big soft key, fill and a rim so the silhouette reads on grey.
for name, loc, energy, size in (('Key', (-2.5, -3.5, 4.0), 150, 4.0), ('Fill', (3.0, -2.0, 2.0), 50, 4.0),
                                ('Rim', (1.5, 3.5, 3.5), 80, 3.0), ('Top', (0, 0, 6), 40, 5)):
    ld = bpy.data.lights.new(name, 'AREA'); ld.energy = energy; ld.size = size
    lo = bpy.data.objects.new(name, ld); scene.collection.objects.link(lo)
    lo.location = loc
    d = Vector((0, 0, 1.3)) - Vector(loc)
    lo.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()

cam_data = bpy.data.cameras.new('Cam')
cam = bpy.data.objects.new('Cam', cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def aim(pos, target, up=(0, 0, 1)):
    pos, target, up = Vector(pos), Vector(target), Vector(up)
    f = (target - pos).normalized()
    r = f.cross(up).normalized()
    u = r.cross(f)
    m = Matrix((r, u, -f)).transposed()
    cam.matrix_world = Matrix.Translation(pos) @ m.to_4x4()


def render(path, w, h, ortho=None, lens=50, clip=(0.05, 100)):
    scene.render.resolution_x = int(w * SCALE)
    scene.render.resolution_y = int(h * SCALE)
    scene.render.resolution_percentage = 100
    if ortho:
        cam_data.type = 'ORTHO'; cam_data.ortho_scale = ortho
    else:
        cam_data.type = 'PERSP'; cam_data.lens = lens
    cam_data.clip_start, cam_data.clip_end = clip
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def load_px(path):
    im = bpy.data.images.load(path, check_existing=False)
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    return a


def resize(a, w, h):
    im = bpy.data.images.new('tmp', a.shape[1], a.shape[0], alpha=True)
    im.pixels.foreach_set(a.ravel())
    im.scale(w, h)
    b = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    return b


def save_px(a, path):
    im = bpy.data.images.new('out', a.shape[1], a.shape[0], alpha=True)
    im.pixels.foreach_set(np.clip(a, 0, 1).ravel())
    im.filepath_raw = path
    im.file_format = 'PNG'
    im.save()
    bpy.data.images.remove(im)


def compose(ref_name, render_path, out_name, height=1100):
    ref = load_px(os.path.join(REF, ref_name))
    ren = load_px(render_path)
    rw = int(ref.shape[1] * height / ref.shape[0])
    nw = int(ren.shape[1] * height / ren.shape[0])
    ref = resize(ref, rw, height)
    ren = resize(ren, nw, height)
    gap = np.ones((height, 16, 4), np.float32)
    gap[..., :3] = 0.08
    save_px(np.concatenate([ref, gap, ren], 1), os.path.join(OUT, out_name))
    if rw == nw:
        # Diagnostic overlay: reference in red/blue, render in green.
        def mask(a):
            bgc = np.median(np.concatenate([a[:8, :, :3].reshape(-1, 3), a[-8:, :, :3].reshape(-1, 3)]), 0)
            return (np.abs(a[..., :3] - bgc).sum(-1) > 0.07).astype(np.float32)
        mr, mn = mask(ref), mask(ren)
        ov = np.ones_like(ref)
        ov[..., 0] = 0.25 + 0.75 * mr
        ov[..., 1] = 0.25 + 0.75 * mn
        ov[..., 2] = 0.25 + 0.2 * (mr * mn)
        save_px(ov, os.path.join(tmp, 'overlay_' + out_name))


def tile(paths, cols, out_path):
    ims = [load_px(p) for p in paths]
    rows = []
    # images come bottom-up from Blender: build rows top->bottom then flip order
    for r in range(len(ims) // cols):
        rows.append(np.concatenate(ims[r * cols:(r + 1) * cols], 1))
    save_px(np.concatenate(rows[::-1], 0), out_path)


def want(v):
    return WANT is None or v in WANT


tmp = os.path.join(OUT, '_tmp')
os.makedirs(tmp, exist_ok=True)

if want('body_front'):
    aim((0, -10, 1.246), (0, 0, 1.246))
    compose('03_Drekavac_Body_Front.png', render(os.path.join(tmp, 'body_front.png'), 1024, 1536, ortho=2.913),
            '03_body_front_compare.png')
if want('body_left'):
    aim((10, -0.09, 1.229), (0, -0.09, 1.229))
    compose('04_Drekavac_Body_Left_Profile.png', render(os.path.join(tmp, 'body_left.png'), 1024, 1536, ortho=2.887),
            '04_body_left_compare.png')
if want('head_front'):
    aim((0, -10, 2.30), (0, 0, 2.30))
    compose('01_Drekavac_Head_Front.png', render(os.path.join(tmp, 'head_front.png'), 1254, 1254, ortho=0.62),
            '01_head_front_compare.png')
if want('head_left'):
    aim((10, -0.41, 2.31), (0, -0.41, 2.31))
    compose('02_Drekavac_Head_Left_Profile.png', render(os.path.join(tmp, 'head_left.png'), 1254, 1254, ortho=0.58,
                                                         clip=(9.0, 10.2)), '02_head_left_compare.png')
if want('turnaround'):
    paths = []
    for i in range(8):
        th = math.radians(45 * i)
        aim((math.sin(th) * 10, -math.cos(th) * 10, 1.22), (0, 0, 1.22))
        paths.append(render(os.path.join(tmp, 'turn%d.png' % i), 384, 512, ortho=2.96))
    # Blender pixel rows are bottom-up; tile() flips row order so row 0 is on top.
    tile(paths, 4, os.path.join(tmp, 'turnaround.png'))
    compose('05_Drekavac_360_Turnaround.png', os.path.join(tmp, 'turnaround.png'), '05_turnaround_compare.png', height=1024)
if want('hands'):
    W = Vector(LM['wrist_L']); dh = Vector(LM['hand_dir_L'])
    c = W + dh * 0.3
    paths = []
    # Left: whole left arm from the outer front three-quarter.
    S = Vector(LM['shoulder_L'])
    mid = (S + W + dh * 0.5) * 0.5
    aim(mid + Vector((1.5, -1.1, 0.1)), mid)
    paths.append(render(os.path.join(tmp, "arm.png"), 512, 1024, lens=40, clip=(1.2, 4)))
    # Middle: dorsal view (outer side), right: palm view (inner side, body clipped away).
    pn = Vector(LM["palm_normal_L"])
    aim(c - pn * 1.0, c, up=-dh)
    paths.append(render(os.path.join(tmp, "dorsal.png"), 512, 1024, ortho=0.78, clip=(0.8, 1.2)))
    aim(c + pn * 1.0, c, up=-dh)
    paths.append(render(os.path.join(tmp, "palm.png"), 512, 1024, ortho=0.78, clip=(0.8, 1.2)))
    ims = [load_px(pth) for pth in paths]
    save_px(np.concatenate(ims, 1), os.path.join(tmp, 'hands.png'))
    compose('06_Drekavac_Arms_Hands_Claws.png', os.path.join(tmp, 'hands.png'), '06_hands_compare.png', height=1024)
if want('legs'):
    paths = []
    aim((0, -10, 0.85), (0, 0, 0.85))
    paths.append(render(os.path.join(tmp, 'legs_front.png'), 600, 940, ortho=1.85))
    aim((10, -0.0, 0.85), (0, 0.0, 0.85))
    paths.append(render(os.path.join(tmp, 'leg_side.png'), 500, 940, ortho=1.85, clip=(9.5, 10.1)))
    B = Vector(LM['ball_L'])
    tgt = B + Vector((0, 0.02, 0.06))
    aim(tgt + Vector((0.35, -0.55, 0.42)), tgt)
    paths.append(render(os.path.join(tmp, 'foot.png'), 700, 940, lens=55))
    ims = [load_px(pth) for pth in paths]
    save_px(np.concatenate(ims, 1), os.path.join(tmp, 'legs.png'))
    compose('07_Drekavac_Legs_Feet.png', os.path.join(tmp, 'legs.png'), '07_legs_compare.png', height=940)
if want('head34'):
    e = Vector(LM['eye_mid'])
    tgt = e + Vector((0.02, 0.05, -0.03))
    aim(tgt + Vector((-0.55, -1.0, -0.05)), tgt)
    compose('08_Drekavac_Skull_Jaw_Teeth.png', render(os.path.join(tmp, 'head34.png'), 1100, 1100, lens=85),
            '08_head_three_quarter_compare.png', height=887)
print('CONCEPTS DONE')
