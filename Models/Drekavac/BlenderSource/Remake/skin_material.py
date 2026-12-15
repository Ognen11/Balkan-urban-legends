"""Procedural flesh material for the Drekavac (no image textures, so licence-free).

make_skin() returns a material that layers, over the baked 'Col' zones and 'AO':
blotchy red/violet/yellow undertones, brown age spots, fine veins, raw creases,
an oily broken-up sheen, subsurface scattering and crackled wrinkle + pore bump.

blender -b model.blend --python skin_material.py    applies it and saves the file.
"""
import bpy
import numpy as np


def srgb(c):
    c = np.asarray(c, dtype=np.float64) / 255.0
    return tuple(np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)) + (1.0,)


def make_skin(name='Drekavac Flesh'):
    old = bpy.data.materials.get(name)
    if old:
        bpy.data.materials.remove(old)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    N, L = nt.nodes, nt.links
    p = N['Principled BSDF']

    def attr(n):
        a = N.new('ShaderNodeAttribute')
        a.attribute_name = n
        return a

    tc = N.new('ShaderNodeTexCoord')

    def math(op, a, b=None, clamp=False):
        m = N.new('ShaderNodeMath')
        m.operation, m.use_clamp = op, clamp
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                m.inputs[i].default_value = v
            else:
                L.new(v, m.inputs[i])
        return m.outputs[0]

    def remap(v, a, b, c=0.0, d=1.0):
        m = N.new('ShaderNodeMapRange')
        m.clamp = True
        L.new(v, m.inputs['Value'])
        for k, x in (('From Min', a), ('From Max', b), ('To Min', c), ('To Max', d)):
            m.inputs[k].default_value = x
        return m.outputs['Result']

    def noise(scale, detail=5.0, rough=0.6, offset=0.0):
        n = N.new('ShaderNodeTexNoise')
        n.inputs['Scale'].default_value = scale
        n.inputs['Detail'].default_value = detail
        n.inputs['Roughness'].default_value = rough
        m = N.new('ShaderNodeVectorMath')
        m.operation = 'ADD'
        L.new(tc.outputs['Object'], m.inputs[0])
        m.inputs[1].default_value = (offset, offset * 1.7, offset * 0.6)
        L.new(m.outputs[0], n.inputs['Vector'])
        return n

    # Warped coordinates so cells and veins look grown, not tiled.
    warp = noise(38.0, 3.0, offset=3.1)
    sub = N.new('ShaderNodeVectorMath'); sub.operation = 'SUBTRACT'
    L.new(warp.outputs['Color'], sub.inputs[0]); sub.inputs[1].default_value = (0.5, 0.5, 0.5)
    scl = N.new('ShaderNodeVectorMath'); scl.operation = 'SCALE'
    L.new(sub.outputs[0], scl.inputs[0]); scl.inputs['Scale'].default_value = 0.022
    wco = N.new('ShaderNodeVectorMath'); wco.operation = 'ADD'
    L.new(tc.outputs['Object'], wco.inputs[0]); L.new(scl.outputs[0], wco.inputs[1])

    def cracks(scale, width):
        """1 on the borders of Voronoi cells, 0 inside."""
        v = N.new('ShaderNodeTexVoronoi')
        v.feature = 'DISTANCE_TO_EDGE'
        v.inputs['Scale'].default_value = scale
        L.new(wco.outputs[0], v.inputs['Vector'])
        return remap(v.outputs['Distance'], 0.0, width, 1.0, 0.0)

    col = attr('Col').outputs['Color']

    def tint(base, rgb, fac, mode='MIX'):
        m = N.new('ShaderNodeMix')
        m.data_type, m.blend_type = 'RGBA', mode
        L.new(base, m.inputs['A'])
        m.inputs['B'].default_value = srgb(rgb)
        if isinstance(fac, (int, float)):
            m.inputs['Factor'].default_value = fac
        else:
            L.new(fac, m.inputs['Factor'])
        return m.outputs['Result']

    # Plates: cold grey skin with a blue cast, blotched with slate and a little dirty tan.
    # Drain most of the baked zone colour first, so nothing reads pink.
    hs = N.new('ShaderNodeHueSaturation')
    hs.inputs['Saturation'].default_value = 0.3
    L.new(col, hs.inputs['Color'])
    c = tint(hs.outputs['Color'], [206, 214, 230], 0.6, 'MULTIPLY')
    c = tint(c, [150, 158, 172], 0.3)
    c = tint(c, [132, 122, 126], remap(noise(17.0, offset=1.0).outputs['Fac'], 0.50, 0.70, 0.0, 0.25))
    c = tint(c, [100, 108, 134], remap(noise(12.0, offset=7.0).outputs['Fac'], 0.50, 0.70, 0.0, 0.55))
    c = tint(c, [150, 142, 124], remap(noise(23.0, offset=13.0).outputs['Fac'], 0.52, 0.70, 0.0, 0.35))
    c = tint(c, [190, 190, 192], remap(noise(55.0, offset=5.0).outputs['Fac'], 0.52, 0.70, 0.0, 0.40))
    # Brown age spots.
    spots = math('MULTIPLY', remap(noise(150.0, 2.0, offset=2.0).outputs['Fac'], 0.60, 0.68),
                 remap(noise(20.0, offset=9.0).outputs['Fac'], 0.42, 0.62))
    c = tint(c, [104, 66, 48], math('MULTIPLY', spots, 0.9))
    # Fine broken veins, only in patches.
    veins = math('MULTIPLY', cracks(30.0, 0.035), remap(noise(14.0, offset=21.0).outputs['Fac'], 0.45, 0.62))
    c = tint(c, [74, 72, 104], math('MULTIPLY', veins, 0.6))
    # Creases and hollows go raw and dark red.
    crease = remap(attr('AO').outputs['Fac'], 0.35, 0.95, 1.0, 0.0)
    c = tint(c, [66, 64, 72], math('MULTIPLY', crease, 0.62))
    fine = math('MAXIMUM', cracks(150.0, 0.07), math('MULTIPLY', cracks(62.0, 0.05), 0.8))
    c = tint(c, [90, 88, 96], math('MULTIPLY', fine, 0.28))
    # Darken the bottoms of the modelled wrinkles and folds (a few millimetres deep), the way
    # the plates' creases go almost black.
    cav = N.new('ShaderNodeAmbientOcclusion')
    cav.samples = 8
    cav.only_local = True
    cav.inputs['Distance'].default_value = 0.005
    c = tint(c, [46, 46, 54], remap(cav.outputs['AO'], 0.4, 1.0, 0.8, 0.0))
    L.new(c, p.inputs['Base Color'])

    # Oily on the high points, drier in patches and creases.
    rough = remap(noise(45.0, offset=4.0).outputs['Fac'], 0.3, 0.7, 0.30, 0.52)
    L.new(math('ADD', rough, math('MULTIPLY', crease, 0.2), clamp=True), p.inputs['Roughness'])
    p.inputs['Coat Weight'].default_value = 0.12
    p.inputs['Coat Roughness'].default_value = 0.22
    p.subsurface_method = 'RANDOM_WALK_SKIN'
    p.inputs['Subsurface Weight'].default_value = 0.3
    p.inputs['Subsurface Radius'].default_value = (0.7, 0.55, 0.5)  # no red glow: dead, cold skin
    p.inputs['Subsurface Scale'].default_value = 0.008

    # Height: polygonal wrinkle network, pores and soft lumps.
    h = math('MULTIPLY', cracks(62.0, 0.12), -0.6)
    h = math('ADD', h, math('MULTIPLY', cracks(150.0, 0.16), -0.45))
    h = math('ADD', h, math('MULTIPLY', remap(noise(520.0, 2.0, offset=6.0).outputs['Fac'], 0.3, 0.7), 0.35))
    h = math('ADD', h, math('MULTIPLY', noise(48.0, 4.0, offset=8.0).outputs['Fac'], 0.9))
    # (The big folds, forehead lines and cords are modelled into the mesh now, so the bump
    # only carries pores, crackle and soft unevenness.)
    bump = N.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.4
    bump.inputs['Distance'].default_value = 0.0022
    L.new(h, bump.inputs['Height'])
    L.new(bump.outputs['Normal'], p.inputs['Normal'])
    L.new(bump.outputs['Normal'], p.inputs['Coat Normal'])
    mat.diffuse_color = srgb([128, 132, 140])
    return mat


if __name__ == '__main__':
    o = bpy.data.objects['Drekavac_Sculpt']
    o.data.materials.clear()
    o.data.materials.append(make_skin())
    bpy.ops.wm.save_mainfile(compress=True)
    print('SKIN APPLIED')
