"""Stage: rebuild Baba Roga's shaders in place (same material names / slots).

blender -b IN.blend --python revise_baba_materials.py -- OUT.blend
Base colour comes from the per-vertex "Paint" layers written by the sculpt stages, broken
up with procedural detail. The original image textures stay in each tree (unlinked) so
nothing is lost; the final in-game textures get baked from these shaders.
"""
import bpy, sys

OUT = sys.argv[sys.argv.index('--') + 1]


def reset(mat):
    nt = mat.node_tree
    keep = {n.name for n in nt.nodes if n.type == 'TEX_IMAGE'}
    for n in list(nt.nodes):
        if n.name not in keep:
            nt.nodes.remove(n)
    for n in nt.nodes:
        n.location.x -= 1400
    out = nt.nodes.new('ShaderNodeOutputMaterial'); out.location = (600, 0)
    bs = nt.nodes.new('ShaderNodeBsdfPrincipled'); bs.location = (300, 0)
    nt.links.new(bs.outputs[0], out.inputs[0])
    return nt, bs


def attr(nt, name, loc):
    a = nt.nodes.new('ShaderNodeAttribute'); a.attribute_name = name; a.attribute_type = 'GEOMETRY'; a.location = loc
    return a


def noise(nt, scale, detail, rough, loc, coord=None):
    n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = scale
    n.inputs['Detail'].default_value = detail; n.inputs['Roughness'].default_value = rough; n.location = loc
    if coord is not None:
        nt.links.new(coord, n.inputs['Vector'])
    return n


def mix(nt, a, b, fac, mode='MULTIPLY', loc=(0, 0)):
    m = nt.nodes.new('ShaderNodeMix'); m.data_type = 'RGBA'; m.blend_type = mode; m.location = loc
    m.inputs['Factor'].default_value = fac
    for sock, val in ((m.inputs[6], a), (m.inputs[7], b)):
        if isinstance(val, tuple):
            sock.default_value = val
        else:
            nt.links.new(val, sock)
    return m


def maprange(nt, src, a, b, c, d, loc):
    r = nt.nodes.new('ShaderNodeMapRange'); r.location = loc
    r.inputs[1].default_value = a; r.inputs[2].default_value = b; r.inputs[3].default_value = c; r.inputs[4].default_value = d
    nt.links.new(src, r.inputs[0]); return r


def bump(nt, height, strength, distance, loc, normal_in=None):
    b = nt.nodes.new('ShaderNodeBump'); b.location = loc
    b.inputs['Strength'].default_value = strength; b.inputs['Distance'].default_value = distance
    nt.links.new(height, b.inputs['Height'])
    if normal_in is not None:
        nt.links.new(normal_in, b.inputs['Normal'])
    return b


def objcoord(nt, loc):
    t = nt.nodes.new('ShaderNodeTexCoord'); t.location = loc
    return t.outputs['Object']


# ---------------------------------------------------------------- skin
def skin(mat):
    nt, bs = reset(mat)
    co = objcoord(nt, (-1300, 0))
    paint = attr(nt, 'Paint', (-900, 300))
    n1 = noise(nt, 140, 8, 0.6, (-900, 0), co)
    blot = maprange(nt, n1.outputs['Fac'], 0.3, 0.7, 0.82, 1.12, (-650, 0))
    base = mix(nt, paint.outputs['Color'], blot.outputs[0], 1.0, 'MULTIPLY', (-400, 200))
    nt.links.new(base.outputs[2], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.58
    r = maprange(nt, n1.outputs['Fac'], 0.3, 0.7, 0.48, 0.78, (-400, -100))
    nt.links.new(r.outputs[0], bs.inputs['Roughness'])
    bs.inputs['Subsurface Weight'].default_value = 0.06
    bs.inputs['Subsurface Radius'].default_value = (0.6, 0.35, 0.25)
    bs.inputs['Subsurface Scale'].default_value = 0.004
    # dry, cracked micro relief
    vor = nt.nodes.new('ShaderNodeTexVoronoi'); vor.location = (-900, -300); vor.feature = 'DISTANCE_TO_EDGE'
    vor.inputs['Scale'].default_value = 420; nt.links.new(co, vor.inputs['Vector'])
    pores = noise(nt, 900, 4, 0.5, (-900, -550), co)
    wr = nt.nodes.new('ShaderNodeTexWave'); wr.location = (-900, -800); wr.wave_type = 'BANDS'
    wr.inputs['Scale'].default_value = 90; wr.inputs['Distortion'].default_value = 9; wr.inputs['Detail'].default_value = 6
    wr.inputs['Detail Scale'].default_value = 2; nt.links.new(co, wr.inputs['Vector'])
    b0 = bump(nt, wr.outputs['Fac'], 0.18, 0.0008, (-650, -350))
    b1 = bump(nt, vor.outputs['Distance'], 0.3, 0.0006, (-400, -350), b0.outputs[0])
    b2 = bump(nt, pores.outputs['Fac'], 0.15, 0.0004, (-150, -350), b1.outputs[0])
    nt.links.new(b2.outputs[0], bs.inputs['Normal'])


def mouth(mat):
    nt, bs = reset(mat)
    bs.inputs['Base Color'].default_value = (0.035, 0.016, 0.014, 1)
    bs.inputs['Roughness'].default_value = 0.35


def lips(mat):
    nt, bs = reset(mat)
    co = objcoord(nt, (-1000, 0))
    n = noise(nt, 300, 6, 0.6, (-700, 0), co)
    c = maprange(nt, n.outputs['Fac'], 0.3, 0.7, 0.0, 1.0, (-450, 0))
    m = mix(nt, (0.018, 0.013, 0.010, 1), (0.045, 0.033, 0.025, 1), 1.0, 'MIX', (-200, 0))
    nt.links.new(c.outputs[0], m.inputs['Factor'])
    nt.links.new(m.outputs[2], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.4
    b = bump(nt, n.outputs['Fac'], 0.4, 0.0008, (-200, -250))
    nt.links.new(b.outputs[0], bs.inputs['Normal'])


def teeth(mat):
    nt, bs = reset(mat)
    paint = attr(nt, 'Paint', (-700, 200))
    co = objcoord(nt, (-1000, -100))
    n = noise(nt, 500, 6, 0.6, (-700, -100), co)
    m = mix(nt, paint.outputs["Color"], n.outputs["Color"], 0.18, "OVERLAY", (-350, 100))
    nt.links.new(m.outputs[2], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.42
    b = bump(nt, n.outputs['Fac'], 0.3, 0.0005, (-200, -250))
    nt.links.new(b.outputs[0], bs.inputs['Normal'])


def clouded_eye(mat):
    nt, bs = reset(mat)
    co = objcoord(nt, (-1000, 0))
    n = noise(nt, 160, 5, 0.6, (-700, 0), co)
    m = mix(nt, (0.03, 0.031, 0.03, 1), (0.075, 0.078, 0.072, 1), 1.0, 'MIX', (-300, 0))
    nt.links.new(n.outputs['Fac'], m.inputs['Factor'])
    nt.links.new(m.outputs[2], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.3
    bs.inputs['Coat Weight'].default_value = 0.25
    bs.inputs['Coat Roughness'].default_value = 0.25
    bs.inputs['Specular IOR Level'].default_value = 0.3


def iris(mat):
    nt, bs = reset(mat)
    bs.inputs['Base Color'].default_value = (0.05, 0.04, 0.03, 1)
    bs.inputs['Roughness'].default_value = 0.1
    bs.inputs['Coat Weight'].default_value = 0.5


def deep_shadow(mat):
    nt, bs = reset(mat)
    bs.inputs['Base Color'].default_value = (0.006, 0.005, 0.005, 1)
    bs.inputs['Roughness'].default_value = 0.7


def hair(mat, under=False):
    nt, bs = reset(mat)
    paint = attr(nt, 'Paint', (-700, 200))
    co = objcoord(nt, (-1000, -100))
    n = noise(nt, 60, 4, 0.5, (-700, -100), co)
    m = mix(nt, paint.outputs['Color'], n.outputs['Color'], 0.15, 'OVERLAY', (-350, 100))
    out = m.outputs[2]
    if under:
        d = mix(nt, out, (0.55, 0.55, 0.55, 1), 1.0, 'MULTIPLY', (-150, 100)); out = d.outputs[2]
    nt.links.new(out, bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.62
    bs.inputs['Specular IOR Level'].default_value = 0.35
    bs.inputs['Sheen Weight'].default_value = 0.25


def wool(mat):
    nt, bs = reset(mat)
    co = objcoord(nt, (-1300, 0))
    paint = attr(nt, 'Paint', (-1000, 350))
    n1 = noise(nt, 35, 6, 0.65, (-1000, 50), co)
    n2 = noise(nt, 220, 8, 0.7, (-1000, -250), co)
    vor = nt.nodes.new('ShaderNodeTexVoronoi'); vor.location = (-1000, -550); vor.inputs['Scale'].default_value = 140
    nt.links.new(co, vor.inputs['Vector'])
    c = maprange(nt, n1.outputs['Fac'], 0.35, 0.65, 0.75, 1.2, (-700, 50))
    m = mix(nt, paint.outputs['Color'], c.outputs[0], 1.0, 'MULTIPLY', (-400, 200))
    nt.links.new(m.outputs[2], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.97
    bs.inputs['Sheen Weight'].default_value = 0.15
    bs.inputs['Sheen Tint'].default_value = (0.35, 0.28, 0.22, 1)
    bs.inputs['Sheen Roughness'].default_value = 0.6
    b1 = bump(nt, n2.outputs['Fac'], 0.6, 0.002, (-400, -300))
    b2 = bump(nt, vor.outputs['Distance'], 0.35, 0.0015, (-150, -300), b1.outputs[0])
    nt.links.new(b2.outputs[0], bs.inputs['Normal'])


def linen(mat):
    nt, bs = reset(mat)
    co = objcoord(nt, (-1300, 0))
    paint = attr(nt, 'Paint', (-1000, 350))
    mp = nt.nodes.new('ShaderNodeMapping'); mp.location = (-1100, -300); nt.links.new(co, mp.inputs['Vector'])
    w1 = nt.nodes.new('ShaderNodeTexWave'); w1.location = (-850, -250); w1.inputs['Scale'].default_value = 260; w1.bands_direction = 'X'
    w2 = nt.nodes.new('ShaderNodeTexWave'); w2.location = (-850, -500); w2.inputs['Scale'].default_value = 260; w2.bands_direction = 'Z'
    for w in (w1, w2):
        w.inputs['Distortion'].default_value = 2.0; nt.links.new(mp.outputs[0], w.inputs['Vector'])
    add = nt.nodes.new('ShaderNodeMath'); add.operation = 'ADD'; add.location = (-600, -350)
    nt.links.new(w1.outputs['Fac'], add.inputs[0]); nt.links.new(w2.outputs['Fac'], add.inputs[1])
    n1 = noise(nt, 25, 6, 0.6, (-1000, 50), co)
    c = maprange(nt, n1.outputs['Fac'], 0.35, 0.65, 0.78, 1.15, (-700, 50))
    m = mix(nt, paint.outputs['Color'], c.outputs[0], 1.0, 'MULTIPLY', (-400, 200))
    nt.links.new(m.outputs[2], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.9
    bs.inputs['Sheen Weight'].default_value = 0.3
    b = bump(nt, add.outputs[0], 0.25, 0.0008, (-300, -350))
    nt.links.new(b.outputs[0], bs.inputs['Normal'])


M = bpy.data.materials
skin(M['WeatheredSkin']); mouth(M['Mouth Interior']); lips(M['CreasesAndLips'])
teeth(M['StainedIvory']); clouded_eye(M['CloudedEye']); iris(M['AmberIris']); deep_shadow(M['DeepShadow'])
hair(M['AshHair']); hair(M['HairUnderlayer'], True); wool(M['PeatWool']); linen(M['DriedLinen'])
bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
print('SAVED', OUT)
