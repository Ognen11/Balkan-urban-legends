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

    # Warm the grey base, then blotch it the way living skin is uneven.
    c = tint(col, [236, 222, 212], 0.5, 'MULTIPLY')
    c = tint(c, [158, 160, 168], 0.22)
    c = tint(c, [158, 102, 96], remap(noise(17.0, offset=1.0).outputs['Fac'], 0.50, 0.70, 0.0, 0.36))
    c = tint(c, [104, 104, 128], remap(noise(12.0, offset=7.0).outputs['Fac'], 0.50, 0.70, 0.0, 0.45))
    c = tint(c, [168, 140, 108], remap(noise(23.0, offset=13.0).outputs['Fac'], 0.52, 0.70, 0.0, 0.45))
    c = tint(c, [190, 190, 192], remap(noise(55.0, offset=5.0).outputs['Fac'], 0.52, 0.70, 0.0, 0.40))
    # Brown age spots.
    spots = math('MULTIPLY', remap(noise(150.0, 2.0, offset=2.0).outputs['Fac'], 0.60, 0.68),
                 remap(noise(20.0, offset=9.0).outputs['Fac'], 0.42, 0.62))
    c = tint(c, [104, 66, 48], math('MULTIPLY', spots, 0.9))
    # Fine broken veins, only in patches.
    veins = math('MULTIPLY', cracks(30.0, 0.035), remap(noise(14.0, offset=21.0).outputs['Fac'], 0.45, 0.62))
    c = tint(c, [96, 52, 82], math('MULTIPLY', veins, 0.6))
    # Creases and hollows go raw and dark red.
    crease = remap(attr('AO').outputs['Fac'], 0.35, 0.95, 1.0, 0.0)
    c = tint(c, [92, 56, 50], math('MULTIPLY', crease, 0.62))
    fine = math('MAXIMUM', cracks(150.0, 0.07), math('MULTIPLY', cracks(62.0, 0.05), 0.8))
    c = tint(c, [112, 66, 58], math('MULTIPLY', fine, 0.28))
    L.new(c, p.inputs['Base Color'])

    # Oily on the high points, drier in patches and creases.
    rough = remap(noise(45.0, offset=4.0).outputs['Fac'], 0.3, 0.7, 0.30, 0.52)
    L.new(math('ADD', rough, math('MULTIPLY', crease, 0.2), clamp=True), p.inputs['Roughness'])
    p.inputs['Coat Weight'].default_value = 0.12
    p.inputs['Coat Roughness'].default_value = 0.22
    p.subsurface_method = 'RANDOM_WALK_SKIN'
    p.inputs['Subsurface Weight'].default_value = 0.55
    p.inputs['Subsurface Radius'].default_value = (1.0, 0.45, 0.25)
    p.inputs['Subsurface Scale'].default_value = 0.008

    # Height: polygonal wrinkle network, pores and soft lumps.
    h = math('MULTIPLY', cracks(62.0, 0.12), -0.8)
    h = math('ADD', h, math('MULTIPLY', cracks(150.0, 0.16), -0.45))
    h = math('ADD', h, math('MULTIPLY', remap(noise(520.0, 2.0, offset=6.0).outputs['Fac'], 0.3, 0.7), 0.35))
    h = math('ADD', h, math('MULTIPLY', noise(48.0, 4.0, offset=8.0).outputs['Fac'], 2.2))
    # Long folds that run down the face, neck and limbs (cells stretched along Z).
    st = N.new('ShaderNodeVectorMath'); st.operation = 'MULTIPLY'
    L.new(wco.outputs[0], st.inputs[0]); st.inputs[1].default_value = (1.0, 1.0, 0.16)
    fv = N.new('ShaderNodeTexVoronoi'); fv.feature = 'DISTANCE_TO_EDGE'; fv.inputs['Scale'].default_value = 75.0
    L.new(st.outputs[0], fv.inputs['Vector'])
    sep = N.new('ShaderNodeSeparateXYZ'); L.new(wco.outputs[0], sep.inputs[0])
    low = remap(sep.outputs['Z'], 2.30, 2.34, 1.0, 0.0)
    h = math('ADD', h, math('MULTIPLY', math('MULTIPLY', remap(fv.outputs['Distance'], 0.0, 0.2, 1.0, 0.0), low), -0.9))
    # Forehead lines across the brow.
    brow = math('MULTIPLY', remap(sep.outputs['Z'], 2.355, 2.375), remap(sep.outputs['Z'], 2.425, 2.455, 1.0, 0.0))
    brow = math('MULTIPLY', brow, remap(sep.outputs['Y'], -0.62, -0.58, 1.0, 0.0))
    wob = math('MULTIPLY', noise(30.0, 2.0, offset=15.0).outputs['Fac'], 5.0)
    bend = math('MULTIPLY', math('ABSOLUTE', sep.outputs['X']), 170.0)
    wave = math('SINE', math('ADD', math('ADD', math('MULTIPLY', sep.outputs['Z'], 800.0), wob), bend))
    line = math('MULTIPLY', math('POWER', remap(wave, -1.0, 1.0), 5.0), brow)
    h = math('ADD', h, math('MULTIPLY', line, -1.1))
    bump = N.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.55
    bump.inputs['Distance'].default_value = 0.0022
    L.new(h, bump.inputs['Height'])
    L.new(bump.outputs['Normal'], p.inputs['Normal'])
    L.new(bump.outputs['Normal'], p.inputs['Coat Normal'])
    mat.diffuse_color = srgb([150, 112, 102])
    return mat


if __name__ == '__main__':
    o = bpy.data.objects['Drekavac_Sculpt']
    o.data.materials.clear()
    o.data.materials.append(make_skin())
    bpy.ops.wm.save_mainfile(compress=True)
    print('SKIN APPLIED')
