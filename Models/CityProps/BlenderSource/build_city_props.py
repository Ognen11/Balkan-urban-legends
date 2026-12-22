"""Builds the Serbian Dancing Lady town's street props in Blender, one .blend and one .glb per prop.

Run (Blender 5.3, background):
  blender -b --factory-startup --python build_city_props.py -- <repo root> <names|all> [render]

Every prop is modelled here from Blender primitives and modifiers, then its procedural
materials are baked (Cycles) into one colour / ORM / normal texture set so the glTF carries them.
Output:
  Models/CityProps/<Name>.glb                         (used by the game)
  Models/CityProps/BlenderSource/<Name>.blend         (editable source, baked images packed)
  Models/CityProps/BlenderSource/renders/<Name>.png   (concept render, with 'render')
All materials are procedural (no third-party textures), so the props are safe for commercial use.
"""
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix, noise

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
ROOT = ARGS[0] if ARGS else os.getcwd()
ONLY = None if len(ARGS) < 2 or ARGS[1] == 'all' else set(ARGS[1].split(','))
RENDER = len(ARGS) > 2 and 'render' in ARGS[2:]
OUT = os.path.join(ROOT, 'Models', 'CityProps')
SRC = os.path.join(OUT, 'BlenderSource')
REN = os.path.join(SRC, 'renders')
for d in (OUT, SRC, REN):
    os.makedirs(d, exist_ok=True)
C = bpy.context


def log(*a):
    print('[cityprops]', *a, flush=True)


# ------------------------------------------------------------------ scene

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    try:
        pr = bpy.context.preferences.addons['cycles'].preferences
        for dt in ('OPTIX', 'CUDA'):
            try:
                pr.compute_device_type = dt
                pr.get_devices()
                if any(d.type == dt for d in pr.devices):
                    for d in pr.devices:
                        d.use = True
                    sc.cycles.device = 'GPU'
                    break
            except Exception:
                pass
    except Exception:
        pass
    sc.cycles.samples = 16
    sc.unit_settings.system = 'METRIC'


def link(ob):
    if ob.name not in C.scene.collection.objects:
        C.scene.collection.objects.link(ob)
    return ob


def select_only(obs):
    for o in C.view_layer.objects:
        o.select_set(False)
    for o in obs:
        o.select_set(True)
    C.view_layer.objects.active = obs[0]


def mesh_from_bm(name, bm, mat=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    link(ob)
    if mat:
        me.materials.append(mat)
    return ob


def prim(kind, mat=None, name=None, **kw):
    getattr(bpy.ops.mesh, 'primitive_%s_add' % kind)(**kw)
    ob = C.active_object
    if name:
        ob.name = name
    if mat:
        ob.data.materials.append(mat)
    return ob


def box(size, loc=(0, 0, 0), mat=None, rot=(0, 0, 0), bevel=0.0, seg=2, name='box'):
    ob = prim('cube', mat, name, size=1.0, location=loc, rotation=rot)
    ob.scale = size
    apply_tf(ob)
    if bevel > 0:
        bev(ob, bevel, seg)
    return ob


def cyl(r, h, loc=(0, 0, 0), mat=None, rot=(0, 0, 0), verts=24, r2=None, bevel=0.0, name='cyl', cap=True):
    if r2 is None:
        ob = prim('cylinder', mat, name, vertices=verts, radius=r, depth=h, location=loc, rotation=rot,
                  end_fill_type='NGON' if cap else 'NOTHING')
    else:
        ob = prim('cone', mat, name, vertices=verts, radius1=r, radius2=r2, depth=h, location=loc, rotation=rot,
                  end_fill_type='NGON' if cap else 'NOTHING')
    if bevel > 0:
        bev(ob, bevel, 2)
    return ob


def apply_tf(ob):
    select_only([ob])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def bake_tf(obs):
    """Apply location/rotation/scale so later mesh-data transforms act in world space."""
    for o in obs:
        select_only([o])
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def bev(ob, width, seg=2, angle=40):
    m = ob.modifiers.new('Bevel', 'BEVEL')
    m.width = width
    m.segments = seg
    m.limit_method = 'ANGLE'
    m.angle_limit = math.radians(angle)
    m.harden_normals = False
    return m


def subsurf(ob, lv=1):
    m = ob.modifiers.new('Subd', 'SUBSURF')
    m.levels = lv
    m.render_levels = lv
    return m


def solidify(ob, t, offset=-1.0):
    m = ob.modifiers.new('Solid', 'SOLIDIFY')
    m.thickness = t
    m.offset = offset
    return m


def apply_mods(ob):
    select_only([ob])
    for m in list(ob.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=m.name)
        except Exception as e:
            log('modifier apply failed', ob.name, m.name, e)
            ob.modifiers.remove(m)


def tube(points, radius, mat=None, name='tube', res=12, caps=True):
    """A round tube along a poly-bezier through points (world space)."""
    cu = bpy.data.curves.new(name, 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = radius
    cu.bevel_resolution = max(2, res // 4)
    cu.use_fill_caps = caps
    sp = cu.splines.new('POLY')
    sp.points.add(len(points) - 1)
    for p, q in zip(sp.points, points):
        p.co = (q[0], q[1], q[2], 1)
    ob = bpy.data.objects.new(name, cu)
    link(ob)
    select_only([ob])
    bpy.ops.object.convert(target='MESH')
    ob = C.active_object
    if mat:
        ob.data.materials.clear()
        ob.data.materials.append(mat)
    return ob


def smooth_curve(pts, n=8):
    """Catmull-Rom resample of a point list."""
    out = []
    P = [Vector(p) for p in pts]
    P = [P[0]] + P + [P[-1]]
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(P[-2])
    return [tuple(v) for v in out]


def join(obs, name):
    obs = [o for o in obs if o]
    for o in obs:
        apply_mods(o)
    select_only(obs)
    bpy.ops.object.join()
    ob = C.active_object
    ob.name = name
    ob.data.name = name
    return ob


def shade(ob, angle=35):
    select_only([ob])
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    except Exception:
        bpy.ops.object.shade_smooth()


# ------------------------------------------------------------------ procedural materials

def _n(nt, kind, loc=(0, 0), **props):
    n = nt.nodes.new(kind)
    n.location = loc
    for k, v in props.items():
        setattr(n, k, v)
    return n


def pmat(name, color, rough=0.6, metal=0.0, grime=0.35, grime_color=(0.04, 0.035, 0.03), scale=1.0,
         bump=0.25, bump_scale=30.0, kind='plain', color2=None, rust=0.0, cavity=0.6, wrinkle=0.0,
         stripes=0.0, emission=None, alpha=None):
    """One procedural PBR material. kind: plain | wood | rust | plastic | rubber | cardboard | concrete."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = _n(nt, 'ShaderNodeOutputMaterial', (900, 0))
    bs = _n(nt, 'ShaderNodeBsdfPrincipled', (600, 0))
    nt.links.new(bs.outputs['BSDF'], out.inputs['Surface'])
    tc = _n(nt, 'ShaderNodeTexCoord', (-1200, 0))
    mp = _n(nt, 'ShaderNodeMapping', (-1000, 0))
    mp.inputs['Scale'].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs['Object'], mp.inputs['Vector'])
    V = mp.outputs['Vector']
    base = list(color) + [1.0]
    col_socket = None
    # large-scale tone variation
    nz = _n(nt, 'ShaderNodeTexNoise', (-800, 200))
    nz.inputs['Scale'].default_value = 2.5
    nz.inputs['Detail'].default_value = 6.0
    nt.links.new(V, nz.inputs['Vector'])
    if kind == 'wood':
        wv = _n(nt, 'ShaderNodeTexWave', (-800, 400))
        wv.wave_type = 'BANDS'
        wv.bands_direction = 'Z'
        wv.inputs['Scale'].default_value = 1.6
        wv.inputs['Distortion'].default_value = 9.0
        wv.inputs['Detail'].default_value = 4.0
        nt.links.new(V, wv.inputs['Vector'])
        mix = _n(nt, 'ShaderNodeMix', (-500, 300), data_type='RGBA')
        mix.inputs[6].default_value = base
        mix.inputs[7].default_value = list(color2 or [c * 0.55 for c in color]) + [1]
        nt.links.new(wv.outputs['Fac'], mix.inputs[0])
        col_socket = mix.outputs[2]
    elif kind == 'cardboard':
        wv = _n(nt, 'ShaderNodeTexWave', (-800, 400))
        wv.wave_type = 'BANDS'
        wv.bands_direction = 'X'
        wv.inputs['Scale'].default_value = 60.0
        nt.links.new(V, wv.inputs['Vector'])
        mix = _n(nt, 'ShaderNodeMix', (-500, 300), data_type='RGBA')
        mix.inputs[6].default_value = base
        mix.inputs[7].default_value = [c * 0.9 for c in color] + [1]
        nt.links.new(wv.outputs['Fac'], mix.inputs[0])
        col_socket = mix.outputs[2]
    if col_socket is None:
        rgb = _n(nt, 'ShaderNodeRGB', (-500, 300))
        rgb.outputs[0].default_value = base
        col_socket = rgb.outputs[0]
    # subtle tone variation
    tone = _n(nt, 'ShaderNodeMix', (-300, 300), data_type='RGBA', blend_type='MULTIPLY')
    tone.inputs[0].default_value = 0.35
    nt.links.new(col_socket, tone.inputs[6])
    nt.links.new(nz.outputs['Fac'], tone.inputs[7])
    col_socket = tone.outputs[2]
    rough_val = rough
    metal_socket = None
    # rust patches
    if rust > 0:
        rn = _n(nt, 'ShaderNodeTexNoise', (-800, -200))
        rn.inputs['Scale'].default_value = 4.0
        rn.inputs['Detail'].default_value = 10.0
        rn.inputs['Roughness'].default_value = 0.65
        nt.links.new(V, rn.inputs['Vector'])
        rr = _n(nt, 'ShaderNodeValToRGB', (-600, -200))
        rr.color_ramp.elements[0].position = 0.62 - rust * 0.25
        rr.color_ramp.elements[1].position = 0.66 - rust * 0.25
        nt.links.new(rn.outputs['Fac'], rr.inputs['Fac'])
        rc = _n(nt, 'ShaderNodeMix', (-100, 300), data_type='RGBA')
        nt.links.new(rr.outputs['Color'], rc.inputs[0])
        nt.links.new(col_socket, rc.inputs[6])
        rc.inputs[7].default_value = (0.11, 0.05, 0.025, 1)
        col_socket = rc.outputs[2]
        rm = _n(nt, 'ShaderNodeMix', (300, -300), data_type='FLOAT')
        nt.links.new(rr.outputs['Color'], rm.inputs[0])
        rm.inputs[2].default_value = rough
        rm.inputs[3].default_value = 0.92
        nt.links.new(rm.outputs[0], bs.inputs['Roughness'])
        mm = _n(nt, 'ShaderNodeMix', (300, -450), data_type='FLOAT')
        nt.links.new(rr.outputs['Color'], mm.inputs[0])
        mm.inputs[2].default_value = metal
        mm.inputs[3].default_value = 0.0
        metal_socket = mm.outputs[0]
    else:
        bs.inputs['Roughness'].default_value = rough
    # cavity grime from ambient occlusion + dirt noise
    if grime > 0:
        ao = _n(nt, 'ShaderNodeAmbientOcclusion', (-800, -500))
        ao.inputs['Distance'].default_value = 0.25
        inv = _n(nt, 'ShaderNodeMath', (-600, -500), operation='SUBTRACT')
        inv.inputs[0].default_value = 1.0
        nt.links.new(ao.outputs['AO'], inv.inputs[1])
        dn = _n(nt, 'ShaderNodeTexNoise', (-800, -700))
        dn.inputs['Scale'].default_value = 7.0
        dn.inputs['Detail'].default_value = 8.0
        nt.links.new(V, dn.inputs['Vector'])
        # dirt collects low down too
        sep = _n(nt, 'ShaderNodeSeparateXYZ', (-800, -900))
        nt.links.new(tc.outputs['Object'], sep.inputs[0])
        add = _n(nt, 'ShaderNodeMath', (-400, -600), operation='MULTIPLY_ADD')
        nt.links.new(inv.outputs[0], add.inputs[0])
        add.inputs[1].default_value = cavity * 2.0
        nt.links.new(dn.outputs['Fac'], add.inputs[2])
        fac = _n(nt, 'ShaderNodeMath', (-250, -600), operation='MULTIPLY')
        nt.links.new(add.outputs[0], fac.inputs[0])
        fac.inputs[1].default_value = grime
        clampn = _n(nt, 'ShaderNodeClamp', (-100, -600))
        nt.links.new(fac.outputs[0], clampn.inputs[0])
        gm = _n(nt, 'ShaderNodeMix', (150, 300), data_type='RGBA')
        nt.links.new(clampn.outputs[0], gm.inputs[0])
        nt.links.new(col_socket, gm.inputs[6])
        gm.inputs[7].default_value = list(grime_color) + [1]
        col_socket = gm.outputs[2]
    nt.links.new(col_socket, bs.inputs['Base Color'])
    if metal_socket:
        nt.links.new(metal_socket, bs.inputs['Metallic'])
    else:
        bs.inputs['Metallic'].default_value = metal
    # bump: fine surface + optional wrinkles / stripes
    bump_in = None
    if bump > 0:
        bn = _n(nt, 'ShaderNodeTexNoise', (-800, -1100))
        bn.inputs['Scale'].default_value = bump_scale
        bn.inputs['Detail'].default_value = 10.0
        nt.links.new(V, bn.inputs['Vector'])
        bump_in = bn.outputs['Fac']
    if wrinkle > 0:
        wn = _n(nt, 'ShaderNodeTexNoise', (-800, -1300))
        wn.inputs['Scale'].default_value = 9.0
        wn.inputs['Detail'].default_value = 12.0
        wn.inputs['Roughness'].default_value = 0.62
        wn.inputs['Distortion'].default_value = 1.4
        nt.links.new(V, wn.inputs['Vector'])
        c0 = _n(nt, 'ShaderNodeMath', (-600, -1300), operation='SUBTRACT')
        nt.links.new(wn.outputs['Fac'], c0.inputs[0])
        c0.inputs[1].default_value = 0.5
        c1 = _n(nt, 'ShaderNodeMath', (-500, -1300), operation='ABSOLUTE')
        nt.links.new(c0.outputs[0], c1.inputs[0])
        wm = _n(nt, 'ShaderNodeMath', (-400, -1200), operation='MULTIPLY_ADD')
        nt.links.new(c1.outputs[0], wm.inputs[0])
        wm.inputs[1].default_value = -wrinkle * 2.0
        if bump_in is not None:
            nt.links.new(bump_in, wm.inputs[2])
        bump_in = wm.outputs[0]
    if stripes > 0:
        wv = _n(nt, 'ShaderNodeTexWave', (-800, -1500))
        wv.wave_type = 'BANDS'
        wv.bands_direction = 'Z'
        wv.wave_profile = 'SAW'
        wv.inputs['Scale'].default_value = stripes
        nt.links.new(V, wv.inputs['Vector'])
        sm = _n(nt, 'ShaderNodeMath', (-400, -1500), operation='ADD')
        nt.links.new(wv.outputs['Fac'], sm.inputs[0])
        if bump_in is not None:
            nt.links.new(bump_in, sm.inputs[1])
        bump_in = sm.outputs[0]
    if bump_in is not None:
        bp = _n(nt, 'ShaderNodeBump', (300, -800))
        bp.inputs['Strength'].default_value = min(1.0, bump + wrinkle * 0.5)
        bp.inputs['Distance'].default_value = 0.02
        nt.links.new(bump_in, bp.inputs['Height'])
        nt.links.new(bp.outputs['Normal'], bs.inputs['Normal'])
    if emission:
        bs.inputs['Emission Color'].default_value = list(emission[0]) + [1]
        bs.inputs['Emission Strength'].default_value = emission[1]
    if alpha is not None:
        bs.inputs['Alpha'].default_value = alpha
        m.surface_render_method = 'BLENDED' if hasattr(m, 'surface_render_method') else m.surface_render_method
    m['bake_metal'] = metal
    return m


def glass_mat(name, color=(0.05, 0.06, 0.06), alpha=0.55, rough=0.08):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bs = m.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value = list(color) + [1]
    bs.inputs['Roughness'].default_value = rough
    bs.inputs['Alpha'].default_value = alpha
    try:
        m.surface_render_method = 'BLENDED'
    except Exception:
        pass
    m['keep'] = True
    return m


def flat_mat(name, color, rough=0.5, metal=0.0, emission=None):
    """A plain material that is exported as it is (no bake), e.g. lamp lenses."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bs = m.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value = list(color) + [1]
    bs.inputs['Roughness'].default_value = rough
    bs.inputs['Metallic'].default_value = metal
    if emission:
        bs.inputs['Emission Color'].default_value = list(emission[0]) + [1]
        bs.inputs['Emission Strength'].default_value = emission[1]
    m['keep'] = True
    return m


# ------------------------------------------------------------------ bake + export

def unwrap(ob, margin=0.006):
    for u in list(ob.data.uv_layers):
        ob.data.uv_layers.remove(u)
    ob.data.uv_layers.new(name='UVMap')
    select_only([ob])
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=margin, area_weight=0.6)
    bpy.ops.object.mode_set(mode='OBJECT')


def _targets(ob, img):
    for m in ob.data.materials:
        nt = m.node_tree
        tn = nt.nodes.get('__bake__') or nt.nodes.new('ShaderNodeTexImage')
        tn.name = '__bake__'
        tn.image = img
        nt.nodes.active = tn


def _bake_socket(ob, img, socket):
    """Bake a Principled input (Roughness / Metallic) by routing it to an emission shader."""
    saved = []
    for m in ob.data.materials:
        nt = m.node_tree
        bs = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
        out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
        em = nt.nodes.new('ShaderNodeEmission')
        inp = bs.inputs[socket]
        if inp.links:
            nt.links.new(inp.links[0].from_socket, em.inputs['Color'])
        else:
            v = inp.default_value
            em.inputs['Color'].default_value = (v, v, v, 1)
        prev = out.inputs['Surface'].links[0].from_socket
        nt.links.new(em.outputs['Emission'], out.inputs['Surface'])
        saved.append((nt, out, prev, em))
    _targets(ob, img)
    bpy.ops.object.bake(type='EMIT', margin=8, use_selected_to_active=False)
    for nt, out, prev, em in saved:
        nt.links.new(prev, out.inputs['Surface'])
        nt.nodes.remove(em)


def bake_object(ob, name, res):
    """Bakes every non-'keep' material of ob into one texture set and swaps in an image material."""
    if any(m is None for m in ob.data.materials):
        fill = next((m for m in ob.data.materials if m is not None and not m.get('keep')), None)
        for i, m in enumerate(ob.data.materials):
            if m is None:
                ob.data.materials[i] = fill
    keep_slots = [i for i, m in enumerate(ob.data.materials) if m and m.get('keep')]
    bake_mats = [m for m in ob.data.materials if m and not m.get('keep')]
    if not bake_mats:
        return
    unwrap(ob)
    select_only([ob])
    # temporarily hide keep-material faces from the bake by giving them a black emission-only twin
    col = bpy.data.images.new(name + '_Color', res, res)
    rgh = bpy.data.images.new(name + '_Rough', res, res)
    met = bpy.data.images.new(name + '_Metal', res, res)
    nrm = bpy.data.images.new(name + '_Normal', res, res)
    for im in (rgh, met, nrm):
        im.colorspace_settings.name = 'Non-Color'
    keep_mats = {}
    for i in keep_slots:
        dummy = pmat('__dummy%d' % i, (0, 0, 0), grime=0, bump=0)
        keep_mats[i] = ob.data.materials[i]
        ob.data.materials[i] = dummy
    _targets(ob, col)
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, margin=8, use_selected_to_active=False)
    _bake_socket(ob, rgh, 'Roughness')
    _bake_socket(ob, met, 'Metallic')
    _targets(ob, nrm)
    bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT', margin=8, use_selected_to_active=False)
    # ORM: R occlusion (1), G roughness, B metallic
    orm = bpy.data.images.new(name + '_ORM', res, res)
    orm.colorspace_settings.name = 'Non-Color'
    rp = list(rgh.pixels)
    mpx = list(met.pixels)
    px = [0.0] * (res * res * 4)
    px[0::4] = [1.0] * (res * res)
    px[1::4] = rp[0::4]
    px[2::4] = mpx[0::4]
    px[3::4] = [1.0] * (res * res)
    orm.pixels = px
    for im in (col, orm, nrm):
        im.file_format = 'PNG'
        im.pack()
    bpy.data.images.remove(rgh)
    bpy.data.images.remove(met)
    # one baked material for all baked slots
    bm_ = bpy.data.materials.new(name)
    bm_.use_nodes = True
    nt = bm_.node_tree
    bs = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexImage')
    tc.image = col
    nt.links.new(tc.outputs['Color'], bs.inputs['Base Color'])
    to = nt.nodes.new('ShaderNodeTexImage')
    to.image = orm
    sp = nt.nodes.new('ShaderNodeSeparateColor')
    nt.links.new(to.outputs['Color'], sp.inputs['Color'])
    nt.links.new(sp.outputs['Green'], bs.inputs['Roughness'])
    nt.links.new(sp.outputs['Blue'], bs.inputs['Metallic'])
    tn = nt.nodes.new('ShaderNodeTexImage')
    tn.image = nrm
    nm = nt.nodes.new('ShaderNodeNormalMap')
    nt.links.new(tn.outputs['Color'], nm.inputs['Color'])
    nt.links.new(nm.outputs['Normal'], bs.inputs['Normal'])
    # remap slots: baked slots -> slot 0 (baked), keep slots -> their own
    me = ob.data
    old = list(me.materials)
    new_list = [bm_] + [keep_mats[i] for i in keep_slots]
    remap = {}
    for i in range(len(old)):
        remap[i] = (1 + keep_slots.index(i)) if i in keep_slots else 0
    idx = [remap[p.material_index] for p in me.polygons]
    me.materials.clear()
    for m in new_list:
        me.materials.append(m)
    for p, i in zip(me.polygons, idx):
        p.material_index = i
    log('baked', name, res)


def finish(name, parts, res=1024, extra=(), origin=None, preview_tint=None, preview_add=None):
    """Join parts, bake, save .blend + .glb. extra: separate objects exported as their own nodes."""
    ob = join(parts, name)
    shade(ob)
    bake_object(ob, name, res)
    objs = [ob]
    for e in extra:
        apply_mods(e)
        shade(e)
        if any(not m.get('keep') for m in e.data.materials):
            bake_object(e, e.name, 512)
        objs.append(e)
    # drop leftover bake/dummy materials
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)
    select_only(objs)
    glb = os.path.join(OUT, name + '.glb')
    want = dict(filepath=glb, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
                export_image_format='AUTO', export_texcoords=True, export_normals=True, export_tangents=True,
                export_materials='EXPORT', export_animations=False, export_extras=False)
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    bpy.ops.export_scene.gltf(**{k: v for k, v in want.items() if k in props})
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, name + '.blend'), compress=True)
    tris = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
    log('exported', name, os.path.getsize(glb), 'bytes', tris, 'tris')
    if RENDER:
        if preview_tint:
            for o in objs:
                for m in o.data.materials:
                    nt = m.node_tree
                    bs = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
                    if bs and bs.inputs['Base Color'].links:
                        src = bs.inputs['Base Color'].links[0].from_socket
                        mx = nt.nodes.new('ShaderNodeMix')
                        mx.data_type = 'RGBA'
                        mx.blend_type = 'MULTIPLY'
                        mx.inputs[0].default_value = 1.0
                        nt.links.new(src, mx.inputs[6])
                        mx.inputs[7].default_value = list(preview_tint) + [1]
                        nt.links.new(mx.outputs[2], bs.inputs['Base Color'])
        render_preview(name, objs + (preview_add() if preview_add else []))


def render_preview(name, objs):
    sc = C.scene
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    ctr = (lo + hi) / 2
    size = max((hi - lo).length, 0.3)
    # ground plane + lights + camera
    bpy.ops.mesh.primitive_plane_add(size=size * 8, location=(ctr.x, ctr.y, lo.z))
    gp = C.active_object
    gm = pmat('PreviewGround', (0.32, 0.32, 0.31), rough=0.9, grime=0.0, bump=0.1)
    gp.data.materials.append(gm)
    sun = bpy.data.objects.new('Sun', bpy.data.lights.new('Sun', 'SUN'))
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    link(sun)
    fill = bpy.data.objects.new('Fill', bpy.data.lights.new('Fill', 'AREA'))
    fill.data.energy = 60 * size * size
    fill.data.size = size * 2
    fill.location = ctr + Vector((-size * 1.2, -size * 1.5, size * 1.0))
    fill.rotation_euler = (math.radians(55), 0, math.radians(-40))
    link(fill)
    world = bpy.data.worlds.new('W')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs[0].default_value = (0.22, 0.24, 0.27, 1)
    world.node_tree.nodes['Background'].inputs[1].default_value = 0.6
    sc.world = world
    cam = bpy.data.objects.new('Cam', bpy.data.cameras.new('Cam'))
    link(cam)
    sc.camera = cam
    cam.data.lens = 50
    sc.render.resolution_x = 900
    sc.render.resolution_y = 900
    sc.cycles.samples = 48
    sc.render.film_transparent = False
    sc.view_settings.view_transform = 'AgX' if 'AgX' in [i.identifier for i in sc.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Filmic'
    views = [('', (1.0, -1.25, 0.65), 1.55)]
    if name in ('Sedan', 'Hatchback', 'DeliveryTruck'):
        views += [('_front', (-1.0, 1.3, 0.45), 1.35), ('_side', (1.0, 0.0, 0.12), 1.3)]
    for suffix, dv, dist in views:
        cam.location = ctr + Vector(dv).normalized() * size * dist
        look = ctr - cam.location
        cam.rotation_euler = look.to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(REN, name + suffix + '.png')
        bpy.ops.render.render(write_still=True)
    log('rendered', name)


# ------------------------------------------------------------------ helpers for organic shapes

def displace_noise(ob, amount, freq, seed=0, axes=(1, 1, 1)):
    off = Vector((seed * 7.31, seed * 3.17, seed * 1.93))
    for v in ob.data.vertices:
        n = noise.noise(v.co * freq + off)
        v.co += Vector((v.normal.x * axes[0], v.normal.y * axes[1], v.normal.z * axes[2])) * n * amount


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ================================================================== PROPS

def trash_bag(variant):
    seed = [11, 23, 37][variant]
    rnd = random.Random(seed)
    plastic = pmat('BagPlastic', (0.6, 0.6, 0.6), rough=0.3, grime=0.25, grime_color=(0.3, 0.28, 0.25), cavity=0.8,
                   bump=0.1, bump_scale=30, wrinkle=0.9, scale=1.0)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=36, ring_count=22, radius=1.0)
    ob = C.active_object
    ob.data.materials.append(plastic)
    off = Vector((seed * 0.37, seed * 0.11, seed * 0.53))
    squash = [0.8, 0.7, 0.9][variant]
    bulges = []
    for k in range(6):
        a = rnd.uniform(0, math.tau)
        e = rnd.uniform(-0.5, 0.35)
        bulges.append((Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e))), rnd.uniform(0.06, 0.15), rnd.uniform(0.08, 0.2)))
    k_fold = rnd.randint(7, 11)
    for v in ob.data.vertices:
        d = v.co.normalized()
        r = 1.0 + 0.12 * noise.noise(d * 1.3 + off) + 0.04 * noise.noise(d * 4.0 + off)
        for bd, amp, width in bulges:
            ang = d.angle(bd)
            r += amp * math.exp(-(ang * ang) / width)
        p = d * r
        p.z *= squash
        widen = 1.0 + 0.22 * (1.0 - smoothstep(-0.8, 0.5, d.z))
        p.x *= widen
        p.y *= widen * [0.85, 1.0, 0.8][variant]
        if p.z < -0.55:
            p.z = -0.55 + (p.z + 0.55) * 0.08
        # gathered neck: the plastic is pulled into irregular pleats as it narrows
        t = smoothstep(0.35, 1.0, d.z)
        ang = math.atan2(d.y, d.x)
        pleat = math.sin(ang * k_fold + 2.5 * noise.noise(d * 3.0 + off)) * 0.09 * t * (1.0 - t)
        shrink = (1.0 - 0.9 * t) * (1.0 + pleat * 3.0)
        p.x *= shrink
        p.y *= shrink
        p.z += t * 0.32
        v.co = p
    ob.scale = (0.31, 0.3, 0.3)
    apply_tf(ob)
    top = max(v.co.z for v in ob.data.vertices)
    knot = prim('uv_sphere', plastic, 'Knot', segments=20, ring_count=12, radius=0.05, location=(0, 0, top - 0.015))
    knot.scale = (1.0, 0.75, 0.6)
    apply_tf(knot)
    displace_noise(knot, 0.014, 11.0, seed)
    parts = [ob, knot]
    # the tied ends: two floppy flaps of plastic sticking out of the knot
    for side in (-1, 1):
        ear = prim('grid', plastic, 'Ear', x_subdivisions=10, y_subdivisions=5, size=1.0)
        ln = rnd.uniform(0.075, 0.11)
        ear.scale = (ln, 0.06, 1)
        apply_tf(ear)
        for v in ear.data.vertices:
            x = v.co.x / ln + 0.5            # 0 at the knot, 1 at the tip
            v.co.x += ln * 0.5
            w = 0.35 + 0.65 * math.sin(min(1.0, x * 1.2) * math.pi * 0.5)
            v.co.y *= w
            v.co.z = -0.05 * x * x + 0.01 * math.sin(v.co.y * 90 + x * 9) + 0.018 * noise.noise(v.co * 30)
        solidify(ear, 0.003, 0)
        ear.rotation_euler = (math.radians(rnd.uniform(-30, 30)), math.radians(-35 - rnd.uniform(0, 20)),
                              math.radians(side * 90 + rnd.uniform(-35, 35)))
        ear.location = (0, 0, top + 0.005)
        apply_tf(ear)
        select_only([ear])
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
        parts.append(ear)
    bag = join(parts, 'TrashBag_%s' % 'ABC'[variant])
    lo = min(v.co.z for v in bag.data.vertices)
    for v in bag.data.vertices:
        v.co.z -= lo
    return bag


def build_trash_bags():
    for i in range(3):
        reset()
        b = trash_bag(i)
        finish(b.name, [b], res=512, preview_tint=(0.06, 0.06, 0.07))


def build_dumpster():
    reset()
    paint = pmat('ContainerPaint', (0.1, 0.16, 0.11), rough=0.6, metal=0.3, rust=0.22, grime=0.7, scale=1.6, bump=0.2)
    steel = pmat('Galvanised', (0.45, 0.46, 0.45), rough=0.45, metal=0.9, grime=0.5, rust=0.2, scale=2)
    rubber = pmat('Rubber', (0.03, 0.03, 0.03), rough=0.85, grime=0.4, grime_color=(0.2, 0.19, 0.17), bump=0.1)
    parts = []
    # tapered open body with a rolled rim
    bm = bmesh.new()
    wt, dt, wb, db, z0, z1 = 0.85, 0.5, 0.76, 0.42, 0.22, 1.22
    vs = [bm.verts.new(v) for v in [(-wb, -db, z0), (wb, -db, z0), (wb, db, z0), (-wb, db, z0),
                                     (-wt, -dt, z1), (wt, -dt, z1), (wt, dt, z1), (-wt, dt, z1)]]
    bm.faces.new([vs[3], vs[2], vs[1], vs[0]])
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new([vs[i], vs[j], vs[j + 4], vs[i + 4]])
    body = mesh_from_bm('Body', bm, paint)
    m = body.modifiers.new('ws', 'SOLIDIFY')
    m.thickness = 0.025
    m.offset = -1
    bev(body, 0.03, 3, 30)
    parts.append(body)
    rim = tube([(-wt - 0.02, -dt - 0.02, z1), (wt + 0.02, -dt - 0.02, z1), (wt + 0.02, dt + 0.02, z1),
                (-wt - 0.02, dt + 0.02, z1), (-wt - 0.02, -dt - 0.02, z1)], 0.03, paint, 'Rim')
    parts.append(rim)
    # horizontal stiffening ribs, front and back
    for z in (0.5, 0.86):
        f = (z - z0) / (z1 - z0)
        w = wb + (wt - wb) * f
        dd = db + (dt - db) * f
        for s in (-1, 1):
            parts.append(box((w * 2 - 0.1, 0.04, 0.07), (0, s * (dd + 0.01), z), paint, bevel=0.012))
    # side lifting pins
    for s in (-1, 1):
        parts.append(cyl(0.05, 0.12, (s * (wt - 0.02), 0, 1.0), steel, rot=(0, math.pi / 2, 0), bevel=0.01))
        parts.append(cyl(0.07, 0.02, (s * (wt + 0.04), 0, 1.0), steel, rot=(0, math.pi / 2, 0)))
    # handles on the front
    for x in (-0.45, 0.45):
        parts.append(tube([(x - 0.12, -dt - 0.01, 1.08), (x - 0.12, -dt - 0.09, 1.08), (x + 0.12, -dt - 0.09, 1.08), (x + 0.12, -dt - 0.01, 1.08)], 0.016, steel, 'Handle'))
    # domed lid, hinged at the back and propped a little open
    lid = prim('grid', paint, 'Lid', x_subdivisions=24, y_subdivisions=16, size=1.0)
    lw, ld = wt * 2 + 0.08, dt * 2 + 0.1
    lid.scale = (lw, ld, 1)
    apply_tf(lid)
    for v in lid.data.vertices:
        u = v.co.y / ld * 2.0          # -1 front .. 1 back
        v.co.z = 0.11 * (1.0 - u * u)
        # pressed ribs across the lid
        v.co.z += 0.008 * max(0.0, math.cos(v.co.x / lw * math.pi * 8))
    solidify(lid, 0.018, -1)
    lid.data.transform(Matrix.Translation((0, 0, z1 + 0.035)))
    hinge_y = dt + 0.05
    lid.data.transform(Matrix.Translation((0, -hinge_y, -(z1 + 0.035))))
    lid.data.transform(Matrix.Rotation(math.radians(-12), 4, 'X'))
    lid.data.transform(Matrix.Translation((0, hinge_y, z1 + 0.035)))
    bev(lid, 0.008, 2)
    parts.append(lid)
    for x in (-0.6, 0.0, 0.6):
        parts.append(cyl(0.03, 0.14, (x, dt + 0.05, z1 + 0.03), steel, rot=(0, math.pi / 2, 0)))
    # four casters
    for x in (-0.62, 0.62):
        for y in (-0.3, 0.3):
            parts.append(box((0.12, 0.12, 0.03), (x, y, 0.205), steel, bevel=0.01))
            for s in (-1, 1):
                parts.append(box((0.012, 0.08, 0.13), (x + s * 0.035, y, 0.14), steel))
            parts.append(cyl(0.075, 0.05, (x, y, 0.08), rubber, rot=(0, math.pi / 2, 0), verts=20, bevel=0.012))
            parts.append(cyl(0.035, 0.06, (x, y, 0.08), steel, rot=(0, math.pi / 2, 0), verts=12))
    finish('Dumpster', parts, res=1024)


def build_tyre():
    reset()
    rubber = pmat('TyreRubber', (0.03, 0.03, 0.032), rough=0.8, grime=0.25, grime_color=(0.14, 0.13, 0.11), bump=0.15, bump_scale=60)
    # lathe a rounded tyre section (radius r, height z) around the axis, with tread blocks on the outside
    prof = []
    rin, rout, hw, rc = 0.2, 0.355, 0.085, 0.03
    for k in range(9):          # outer shoulder top -> bottom (rounded corners)
        a = math.pi / 2 - k / 8 * math.pi
        if k <= 4:
            prof.append((rout - rc + rc * math.cos(a), hw - rc + rc * math.sin(a), 'tread' if 1 <= k <= 3 else ''))
        else:
            prof.append((rout - rc + rc * math.cos(a), -hw + rc + rc * math.sin(a), 'tread' if 5 <= k <= 7 else ''))
    prof = [(rout - rc + rc * math.cos(math.pi / 2 - k / 8 * math.pi),
             (hw - rc if k < 4 else (-hw + rc if k > 4 else 0)) + rc * math.sin(math.pi / 2 - k / 8 * math.pi), 'tread') for k in range(9)]
    side = [(rout - rc - (rout - rc - rin) * t, -hw * (1 - 0.15 * math.sin(t * math.pi)), '') for t in (0.25, 0.5, 0.75, 1.0)]
    inner = [(rin - 0.012 * math.sin(t * math.pi), -hw + 2 * hw * t, '') for t in (0.2, 0.4, 0.6, 0.8)]
    side2 = [(rin + (rout - rc - rin) * t, hw * (1 - 0.15 * math.sin(t * math.pi)), '') for t in (0.0, 0.25, 0.5, 0.75)]
    ring = prof + side + inner + side2
    segs = 96
    bm = bmesh.new()
    rows = []
    for i in range(segs):
        a = i / segs * math.tau
        groove = (i % 3 == 0)
        row = []
        for r, z, tag in ring:
            rr = r
            if tag == 'tread' and groove and abs(z) < hw - 0.01:
                rr -= 0.012
            row.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z)))
        rows.append(row)
    n = len(ring)
    for i in range(segs):
        r0, r1 = rows[i], rows[(i + 1) % segs]
        for j in range(n):
            j2 = (j + 1) % n
            bm.faces.new([r0[j], r1[j], r1[j2], r0[j2]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    t = mesh_from_bm('Tyre', bm, rubber)
    t.location.z = hw
    apply_tf(t)
    select_only([t])
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    t.data.transform(Matrix.Translation((0, 0, -hw)))
    finish('Tyre', [t], res=512)


def build_cardboard():
    reset()
    card = pmat('Cardboard', (0.62, 0.47, 0.3), rough=0.95, grime=0.5, grime_color=(0.25, 0.18, 0.1), bump=0.15, bump_scale=40,
                kind='cardboard', scale=1.0)
    tape = pmat('Tape', (0.6, 0.5, 0.33), rough=0.35, grime=0.2, bump=0.05)
    b = prim('cube', card, 'Box', size=1.0, location=(0, 0, 0))
    bev(b, 0.015, 2)
    subsurf(b, 0)
    apply_mods(b)
    bm = bmesh.new()
    bm.from_mesh(b.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=4, use_grid_fill=True)
    bm.to_mesh(b.data)
    bm.free()
    for v in b.data.vertices:
        v.co += v.normal * noise.noise(v.co * 2.3) * 0.025
        # soggy sag of the top
        if v.co.z > 0.45:
            v.co.z -= 0.04 * (1 - (abs(v.co.x) * 2) ** 2) * (1 - (abs(v.co.y) * 2) ** 2)
    # flap seam and tape
    parts = [b, box((1.0, 0.012, 0.004), (0, 0, 0.47), tape), box((0.16, 1.01, 0.004), (0, 0, 0.472), tape),
             box((0.16, 0.004, 0.3), (0, -0.505, 0.33), tape), box((0.16, 0.004, 0.3), (0, 0.505, 0.33), tape)]
    finish('CardboardBox', parts, res=512)


def build_power_pole():
    reset()
    wood = pmat('PoleWood', (0.24, 0.19, 0.14), rough=0.85, kind='wood', color2=(0.17, 0.13, 0.1), grime=0.4, scale=1.5,
                bump=0.35, bump_scale=12, stripes=0.0)
    tar = pmat('Creosote', (0.07, 0.055, 0.04), rough=0.6, grime=0.2, bump=0.2)
    steel = pmat('PoleSteel', (0.4, 0.4, 0.38), rough=0.5, metal=0.85, rust=0.5, grime=0.4, scale=4)
    ceramic = pmat('Insulator', (0.36, 0.42, 0.36), rough=0.18, grime=0.35, bump=0.02)
    pole = cyl(0.14, 8.0, (0, 0, 4.0), wood, verts=16, r2=0.09, name='Pole')
    bm = bmesh.new()
    bm.from_mesh(pole.data)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) > 1], cuts=24)
    bm.to_mesh(pole.data)
    bm.free()
    for v in pole.data.vertices:
        # slight bow and knots
        v.co.x += 0.03 * math.sin(v.co.z * 0.35)
        rr = Vector((v.co.x, v.co.y, 0))
        v.co += rr.normalized() * 0.008 * noise.noise(v.co * 3.0) if rr.length > 0.01 else Vector()
    parts = [pole, cyl(0.147, 1.3, (0, 0, 0.65), tar, verts=16, r2=0.136, name='Tar')]
    arm = box((1.8, 0.1, 0.1), (0, 0, 7.4), wood, bevel=0.01, name='Arm')
    parts.append(arm)
    for s in (-1, 1):
        parts.append(tube([(s * 0.55, 0.07, 7.37), (0.03 * s, 0.1, 6.7)], 0.018, steel, 'Brace'))
        parts.append(tube([(s * 0.55, -0.07, 7.37), (0.03 * s, -0.1, 6.7)], 0.018, steel, 'Brace'))
    parts.append(cyl(0.11, 0.06, (0, 0, 6.7), steel, verts=16))
    for x in (-0.8, 0.0, 0.8):
        parts.append(cyl(0.012, 0.08, (x, 0, 7.48), steel, verts=8))
        for k, r in enumerate((0.05, 0.042, 0.034)):
            parts.append(cyl(r, 0.03, (x, 0, 7.48 + k * 0.035), ceramic, verts=14, r2=r * 0.7))
        parts.append(cyl(0.022, 0.03, (x, 0, 7.6), ceramic, verts=10))
    for z in (2.2, 2.8, 3.4, 4.0, 4.6, 5.2, 5.8, 6.4):
        a = (z * 3.1) % (2 * math.pi)
        parts.append(cyl(0.012, 0.3, (math.cos(a) * 0.2, math.sin(a) * 0.2, z), steel, rot=(0, math.pi / 2, a), verts=8))
    parts.append(cyl(0.125, 0.04, (0, 0, 3.0), steel, verts=16))
    parts.append(box((0.002, 0.16, 0.22), (0.127, 0, 2.6), pmat('Tag', (0.55, 0.52, 0.42), rough=0.4, metal=0.6, rust=0.6)))
    finish('PowerPole', parts, res=1024)


def build_poster_column():
    reset()
    paint = pmat('ColumnPaint', (0.1, 0.14, 0.12), rough=0.5, metal=0.3, rust=0.2, grime=0.55, scale=1.0)
    stone = pmat('ColumnPlinth', (0.33, 0.32, 0.3), rough=0.9, grime=0.6, bump=0.4, bump_scale=15)
    parts = [cyl(0.66, 0.12, (0, 0, 0.06), stone, verts=40, bevel=0.015),
             cyl(0.61, 0.16, (0, 0, 0.2), paint, verts=40, r2=0.57, bevel=0.012),
             cyl(0.55, 2.7, (0, 0, 1.63), paint, verts=48, bevel=0.0),
             cyl(0.6, 0.06, (0, 0, 2.98), paint, verts=48, bevel=0.01),
             cyl(0.64, 0.08, (0, 0, 3.05), paint, verts=48, r2=0.6, bevel=0.01),
             cyl(0.6, 0.38, (0, 0, 3.28), paint, verts=48, r2=0.06),
             cyl(0.025, 0.25, (0, 0, 3.55), paint, verts=12)]
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.06, location=(0, 0, 3.7))
    C.active_object.data.materials.append(paint)
    parts.append(C.active_object)
    for z in (0.32, 2.92):
        parts.append(cyl(0.565, 0.03, (0, 0, z), paint, verts=48))
    finish('PosterColumn', parts, res=1024)


def build_streetlight():
    reset()
    steel = pmat('LampSteel', (0.09, 0.105, 0.115), rough=0.45, metal=0.7, rust=0.25, grime=0.45, scale=2)
    conc = pmat('LampFooting', (0.3, 0.31, 0.3), rough=0.9, grime=0.6, bump=0.4, bump_scale=20)
    parts = [cyl(0.2, 0.15, (0, 0, 0.075), conc, verts=20, r2=0.15, bevel=0.01),
             cyl(0.085, 0.5, (0, 0, 0.35), steel, verts=20, r2=0.075, bevel=0.005),
             cyl(0.067, 4.2, (0, 0, 2.2), steel, verts=20, r2=0.038)]
    for z in (0.6, 0.62):
        parts.append(cyl(0.09, 0.02, (0, 0, z), steel, verts=20))
    # access hatch
    parts.append(box((0.01, 0.07, 0.2), (0.075, 0, 0.32), steel, bevel=0.003))
    # curved arm out to the head (Godot head sits at z=-0.78 -> Blender +y)
    arm = smooth_curve([(0, 0, 4.25), (0, 0.04, 4.45), (0, 0.22, 4.58), (0, 0.5, 4.6), (0, 0.66, 4.58)], 6)
    parts.append(tube(arm, 0.034, steel, 'Arm', res=12))
    # cobra head housing
    head = prim('uv_sphere', steel, 'Head', segments=24, ring_count=12, radius=1.0, location=(0, 0.82, 4.55))
    head.scale = (0.15, 0.28, 0.075)
    apply_tf(head)
    bm = bmesh.new()
    bm.from_mesh(head.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 4.53], context='VERTS')
    bm.to_mesh(head.data)
    bm.free()
    solidify(head, 0.012, -1)
    parts.append(head)
    parts.append(box((0.27, 0.5, 0.025), (0, 0.82, 4.535), steel, bevel=0.01))
    lens = prim('uv_sphere', flat_mat('LampLens', (0.17, 0.16, 0.13), 0.55), 'WhiteLens', segments=20, ring_count=8,
                radius=1.0, location=(0, 0.82, 4.52))
    lens.scale = (0.11, 0.2, 0.035)
    apply_tf(lens)
    bm = bmesh.new()
    bm.from_mesh(lens.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 4.5205], context='VERTS')
    bm.to_mesh(lens.data)
    bm.free()
    finish('Streetlight', parts, res=1024, extra=[lens])


def build_park_bench():
    reset()
    wood = pmat('BenchWood', (0.34, 0.24, 0.16), rough=0.85, kind='wood', color2=(0.2, 0.14, 0.09), grime=0.5, scale=3, bump=0.3, bump_scale=25)
    iron = pmat('BenchIron', (0.12, 0.14, 0.135), rough=0.55, metal=0.6, rust=0.3, grime=0.4, scale=3)
    parts = []
    # cast iron side frame: Blender +y = Godot front (-z)
    prof = [(0.22, 0.0), (0.2, 0.05), (0.16, 0.2), (0.17, 0.42), (0.21, 0.47), (0.2, 0.62), (0.09, 0.66), (-0.05, 0.66),
            (-0.1, 0.42), (-0.17, 0.2), (-0.2, 0.05), (-0.23, 0.0)]
    back = [(-0.12, 0.43), (-0.2, 0.62), (-0.25, 0.86)]
    for x in (-0.735, 0.735):
        leg_front = smooth_curve([(x, 0.2, 0.0), (x, 0.17, 0.2), (x, 0.18, 0.42), (x, 0.21, 0.5), (x, 0.2, 0.63)], 5)
        leg_back = smooth_curve([(x, -0.2, 0.0), (x, -0.16, 0.2), (x, -0.12, 0.43), (x, -0.19, 0.62), (x, -0.235, 0.81)], 5)
        parts.append(tube(leg_front, 0.024, iron, 'LegF'))
        parts.append(tube(leg_back, 0.026, iron, 'LegB'))
        parts.append(tube([(x, 0.2, 0.63), (x, 0.06, 0.66), (x, -0.08, 0.64)], 0.02, iron, 'ArmRest'))
        parts.append(box((0.05, 0.44, 0.04), (x, 0.0, 0.415), iron, bevel=0.008))
        parts.append(box((0.06, 0.12, 0.02), (x, 0.2, 0.01), iron, bevel=0.005))
        parts.append(box((0.06, 0.12, 0.02), (x, -0.2, 0.01), iron, bevel=0.005))
        # decorative scroll
        scroll = [(x, 0.06 * math.cos(t) * (1 - t / 12), 0.16 + 0.06 * math.sin(t) * (1 - t / 12)) for t in [i * 0.4 for i in range(26)]]
        parts.append(tube(scroll, 0.01, iron, 'Scroll'))
    parts.append(box((1.5, 0.03, 0.04), (0, 0.0, 0.1), iron, bevel=0.006))
    for y in (-0.2, -0.1, 0.0, 0.1, 0.2):
        parts.append(box((1.81, 0.089, 0.046), (0, y, 0.447), wood, bevel=0.01))
    for i, (y, z) in enumerate([(-0.178, 0.533), (-0.194, 0.62), (-0.21, 0.707), (-0.226, 0.794)]):
        s = box((1.81, 0.034, 0.085), (0, y, z), wood, bevel=0.008)
        s.rotation_euler = (math.radians(15), 0, 0)
        s.location = (0, y, z)
        apply_tf(s)
        parts.append(s)
    for x in (-0.6, 0.0, 0.6):
        for y in (-0.2, 0.0, 0.2):
            parts.append(cyl(0.011, 0.006, (x, y, 0.471), iron, verts=8))
    finish('ParkBench', parts, res=1024)


def build_air_conditioner():
    reset()
    shell = pmat('ACShell', (0.58, 0.58, 0.55), rough=0.5, metal=0.2, rust=0.08, grime=0.65, grime_color=(0.18, 0.15, 0.1), scale=3)
    dark = pmat('ACDark', (0.06, 0.06, 0.06), rough=0.6, grime=0.3)
    # Blender -y = facade side? unit faces +y (Godot -z) like a basis facing the street
    parts = [box((0.8, 0.28, 0.55), (0, 0, 0), shell, bevel=0.02, seg=3)]
    parts.append(cyl(0.2, 0.02, (0.15, 0.135, 0), dark, rot=(math.pi / 2, 0, 0), verts=32))
    for k in range(-4, 5):
        parts.append(box((0.4, 0.008, 0.01), (0.15, 0.15, k * 0.042), shell))
    parts.append(cyl(0.2, 0.012, (0.15, 0.146, 0), shell, rot=(math.pi / 2, 0, 0), verts=32, cap=False))
    for a in range(5):
        bl = box((0.16, 0.004, 0.05), (0.15 + 0.08 * math.cos(a * 1.257), 0.125, 0.08 * math.sin(a * 1.257)), dark)
        parts.append(bl)
    for z in range(-5, 6):
        parts.append(box((0.008, 0.2, 0.025), (-0.402, 0, z * 0.042), shell))
    parts.append(box((0.07, 0.04, 0.05), (-0.25, 0.15, -0.2), dark))
    for x in (-0.3, 0.3):
        parts.append(box((0.04, 0.42, 0.04), (x, -0.06, -0.3), pmat('Bracket', (0.3, 0.3, 0.3), metal=0.8, rust=0.6), bevel=0.005))
    bake_tf(parts)
    for o in parts:
        o.data.transform(Matrix.Rotation(math.pi, 4, 'Z'))
    finish('AirConditioner', parts, res=512)


def build_satellite_dish():
    reset()
    dish = pmat('DishPaint', (0.72, 0.72, 0.7), rough=0.35, metal=0.25, rust=0.25, grime=0.55, scale=2)
    dark = pmat('DishDark', (0.08, 0.08, 0.08), rough=0.5, metal=0.4, rust=0.2)
    # paraboloid facing +y
    bm = bmesh.new()
    rings, segs = 10, 40
    grid = [None]
    for r in range(1, rings + 1):
        rad = 0.36 * r / rings
        row = []
        for k in range(segs):
            a = k / segs * math.tau
            row.append(bm.verts.new((math.cos(a) * rad, (rad * rad) / (4 * 0.32), math.sin(a) * rad)))
        grid.append(row)
    for r in range(1, rings):
        for k in range(segs):
            k2 = (k + 1) % segs
            bm.faces.new([grid[r][k], grid[r + 1][k], grid[r + 1][k2], grid[r][k2]])
    ctr = bm.verts.new((0, 0, 0))
    for k in range(segs):
        bm.faces.new([ctr, grid[1][k], grid[1][(k + 1) % segs]])
    ob = mesh_from_bm('Dish', bm, dish)
    solidify(ob, 0.008, 0)
    parts = [ob]
    parts.append(tube([(0, 0.094, -0.345), (0, 0.24, -0.2), (0, 0.36, -0.06), (0, 0.39, -0.02)], 0.011, dark, 'FeedArm'))
    parts.append(box((0.06, 0.1, 0.06), (0, 0.45, -0.01), dark, bevel=0.008))
    parts.append(cyl(0.03, 0.05, (0, 0.38, -0.01), dark, rot=(math.pi / 2, 0, 0), verts=12))
    parts.append(box((0.03, 0.45, 0.03), (0, -0.2, 0), dark))
    parts.append(box((0.12, 0.02, 0.18), (0, -0.42, 0), dark, bevel=0.005))
    # origin on the wall plate, dish out in front facing Blender -y (Godot +Z, away from the wall)
    bake_tf(parts)
    for o in parts:
        o.data.transform(Matrix.Translation((0, 0.43, 0)))
        o.data.transform(Matrix.Rotation(math.pi, 4, 'Z'))
    finish('SatelliteDish', parts, res=512)


def build_grave_candle():
    reset()
    red = pmat('CandleRed', (0.3, 0.015, 0.015), rough=0.2, grime=0.25, bump=0.05)
    gold = pmat('CandleCap', (0.55, 0.42, 0.18), rough=0.3, metal=0.9, grime=0.3)
    body = cyl(0.042, 0.14, (0, 0, 0.07), red, verts=24, r2=0.038, bevel=0.004)
    for v in body.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        k = 1.0 + 0.04 * max(0, math.sin(a * 8))
        v.co.x *= k
        v.co.y *= k
    parts = [body, cyl(0.04, 0.012, (0, 0, 0.146), gold, verts=24),
             cyl(0.036, 0.022, (0, 0, 0.163), gold, verts=24, r2=0.02)]
    for a in range(6):
        parts.append(cyl(0.004, 0.024, (0.026 * math.cos(a), 0.026 * math.sin(a), 0.163), gold, verts=6))
    finish('GraveCandle', parts, res=256)


def build_crow():
    reset()
    feathers = pmat('CrowFeathers', (0.02, 0.02, 0.026), rough=0.55, grime=0.0, bump=0.35, bump_scale=70, wrinkle=0.15)
    beak = pmat('CrowBeak', (0.012, 0.012, 0.012), rough=0.55, grime=0.0)
    # perched crow facing Blender +y (Godot -z): skin-modified spine from tail to head
    bm = bmesh.new()
    pts = [(0, -0.13, 0.1), (0, -0.06, 0.11), (0, 0.02, 0.125), (0, 0.075, 0.15), (0, 0.105, 0.185), (0, 0.13, 0.2)]
    vs = [bm.verts.new(p) for p in pts]
    for a_, b_ in zip(vs, vs[1:]):
        bm.edges.new((a_, b_))
    ob = mesh_from_bm('Crow', bm, feathers)
    ob.modifiers.new('Skin', 'SKIN')
    radii = [(0.022, 0.016), (0.045, 0.045), (0.05, 0.055), (0.036, 0.04), (0.026, 0.028), (0.034, 0.033)]
    for v, r in zip(ob.data.skin_vertices[0].data, radii):
        v.radius = r
    subsurf(ob, 2)
    parts = [ob]
    # folded wings: tapered feather plates hugging the flanks, tips crossing over the tail
    for sd in (-1, 1):
        w = prim('grid', feathers, 'Wing', x_subdivisions=6, y_subdivisions=14, size=1.0)
        for v in w.data.vertices:
            u = v.co.y + 0.5            # 0 tail tip .. 1 shoulder
            t = v.co.x + 0.5            # 0 lower edge .. 1 upper edge
            width = 0.075 * (math.sin(min(1.0, u * 1.15) * math.pi * 0.5) ** 0.8) + 0.004
            y = -0.2 + u * 0.31
            z = 0.1 + u * 0.05 + (t - 0.55) * width
            # wrap round the body: upper edge tucks in toward the spine
            x = sd * (0.036 + 0.012 * math.sin(u * math.pi) - 0.022 * t * t - (0.024 if u < 0.25 else 0.0) * (0.25 - u) * 4)
            # primaries: scalloped trailing edge
            if t < 0.2:
                z += 0.004 * math.sin(u * 40)
            v.co = (x, y, z)
        solidify(w, 0.006, 0)
        subsurf(w, 1)
        parts.append(w)
    # tail: a fan of tapered feathers
    for i in range(6):
        f = prim('grid', feathers, 'TailFeather', x_subdivisions=2, y_subdivisions=6, size=1.0)
        a_ = (i - 2.5) * 0.055
        for v in f.data.vertices:
            u = v.co.y + 0.5            # 0 root .. 1 tip
            hw = 0.015 * (1.0 - 0.2 * u)
            lx = v.co.x * 2 * hw
            ly = -0.11 - u * 0.1
            v.co = (lx * math.cos(a_) - ly * math.sin(a_), lx * math.sin(a_) + ly * math.cos(a_), 0.1 - u * 0.035 + abs(i - 2.5) * 0.001)
        solidify(f, 0.003, 0)
        parts.append(f)
    # beak points forward (+y)
    bk = cyl(0.015, 0.065, (0, 0.178, 0.196), beak, rot=(math.radians(-96), 0, 0), verts=12, r2=0.0015)
    parts.append(bk)
    for sd in (-1, 1):
        parts.append(cyl(0.004, 0.08, (sd * 0.02, 0.01, 0.04), beak, verts=6))
        for ang in (-0.4, 0.0, 0.4):
            parts.append(box((0.004, 0.035, 0.004), (sd * 0.02 + math.sin(ang) * 0.015, 0.01 + math.cos(ang) * 0.015, 0.002), beak,
                             rot=(0, 0, -ang)))
        parts.append(prim('uv_sphere', flat_mat('CrowEye', (0.01, 0.01, 0.01), 0.1), 'Eye', segments=8, ring_count=6,
                          radius=0.0055, location=(sd * 0.022, 0.152, 0.203)))
    finish('Crow', parts, res=256)


def _music_note(mat, y, facing, depth=0.022):
    """An eighth note in relief on a plaque face at Blender y, facing -y (facing=-1) or +y (1)."""
    parts = []
    head = prim('uv_sphere', mat, 'NoteHead', segments=24, ring_count=12, radius=1.0)
    head.scale = (0.062, depth, 0.044)
    head.rotation_euler = (0, math.radians(24), 0)
    head.location = (-0.04, y, -0.09)
    apply_tf(head)
    select_only([head])
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    parts.append(head)
    stem = box((0.018, depth * 1.4, 0.25), (0.012, y, 0.03), mat, bevel=0.004)
    parts.append(stem)
    flag = smooth_curve([(0.012, y, 0.15), (0.06, y, 0.11), (0.1, y, 0.05), (0.095, y, -0.01), (0.07, y, -0.05)], 6)
    f = tube(flag, 0.013, mat, 'Flag', res=8)
    f.data.transform(Matrix.Translation((0, -y, 0)))
    f.data.transform(Matrix.Diagonal((1, depth / 0.013 * 0.7, 1, 1)))
    f.data.transform(Matrix.Translation((0, y, 0)))
    parts.append(f)
    bake_tf(parts)
    for o in parts:
        o.data.transform(Matrix.Translation((0, -y, 0)))
        o.data.transform(Matrix.Scale(1.0, 4) if facing < 0 else Matrix.Rotation(math.pi, 4, 'Z'))
        o.data.transform(Matrix.Translation((0, y, 0)))
    return parts


def build_music_note_plaque():
    """Replaces the red dancer carving above gramophone doors: a dim red music note."""
    reset()
    wood = pmat('PlaqueWood', (0.13, 0.085, 0.06), rough=0.85, grime=0.55, scale=4, bump=0.25, wrinkle=0.05)
    board = pmat('PlaqueBoard', (0.07, 0.045, 0.035), rough=0.9, grime=0.4, bump=0.35, bump_scale=25)
    note = flat_mat('NoteGlow', (0.12, 0.015, 0.01), 0.55, emission=((0.55, 0.06, 0.03), 0.55))
    parts = [box((0.7, 0.52, 0.77), (0, 0.055, 0.165), wood, bevel=0.02, name='Backing')]
    extra = []
    for y, facing in ((-0.235, -1), (0.345, 1)):
        parts.append(box((0.6, 0.03, 0.42), (0, y + 0.012 * facing * -1 + (0.0), 0), board, bevel=0.012))
        frame = [(-0.27, y + 0.004 * facing, -0.18), (0.27, y + 0.004 * facing, -0.18), (0.27, y + 0.004 * facing, 0.18),
                 (-0.27, y + 0.004 * facing, 0.18), (-0.27, y + 0.004 * facing, -0.18)]
        parts.append(tube(frame, 0.008, wood, 'Frame'))
        n = join(_music_note(note, y + 0.012 * facing, facing), 'Note%d' % facing)
        extra.append(n)
    glow = join(extra, 'NoteGlow')
    finish('MusicNotePlaque', parts, res=512, extra=[glow])


def build_lamp_sash():
    """A red folk sash knotted round a lamp post, two tails hanging (origin at the knot height)."""
    reset()
    cloth = pmat('SashCloth', (0.42, 0.03, 0.035), rough=0.95, grime=0.45, grime_color=(0.12, 0.05, 0.04), bump=0.3,
                 bump_scale=80, wrinkle=0.3, scale=3)
    band = cyl(0.085, 0.16, (0, 0, 0), cloth, verts=24, cap=False, name='Band')
    for v in band.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        v.co.x *= 1.0 + 0.04 * math.sin(a * 5 + v.co.z * 30)
        v.co.y *= 1.0 + 0.04 * math.sin(a * 5 + v.co.z * 30)
        v.co.z += 0.02 * math.sin(a * 2)
    solidify(band, 0.006, 1)
    knot = prim('uv_sphere', cloth, 'Knot', segments=12, ring_count=8, radius=0.045, location=(0.09, 0.02, -0.01))
    knot.scale = (0.8, 1.0, 1.1)
    apply_tf(knot)
    displace_noise(knot, 0.01, 12, 3)
    parts = [band, knot]
    for k, (dx, ln, tw) in enumerate(((0.0, 0.62, 0.25), (0.03, 0.5, -0.35))):
        t = prim('grid', cloth, 'Tail', x_subdivisions=2, y_subdivisions=14, size=1.0)
        t.scale = (0.055, ln, 1)
        apply_tf(t)
        for v in t.data.vertices:
            f = (v.co.y / ln) + 0.5        # 0 top .. 1 bottom
            v.co.y = 0.0
            v.co.z = -f * ln
            v.co.y = 0.03 * math.sin(f * 5 + k) + 0.05 * f * f
            v.co.x = v.co.x * (1 - 0.25 * f) + math.sin(f * tw * 6) * 0.01
        solidify(t, 0.004, 0)
        t.location = (0.088 + dx * 0.3, 0.022 + dx * 0.3, -0.015)
        t.rotation_euler = (0, 0, math.radians(70 + k * 25))
        apply_tf(t)
        select_only([t])
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
        parts.append(t)
    def pole():
        return [cyl(0.079, 1.4, (0, 0, -0.45), pmat('PreviewPole', (0.05, 0.05, 0.05), rough=0.5, metal=0.6, rust=0.2), verts=32)]
    finish('LampSash', parts, res=256, preview_add=pole)


def build_plastic_flower():
    """A cemetery plastic flower on a wire stem (origin at the stem's middle, bloom up)."""
    reset()
    petal = pmat('FlowerPetal', (0.8, 0.8, 0.78), rough=0.5, grime=0.35, grime_color=(0.25, 0.22, 0.2), bump=0.1, wrinkle=0.15)
    green = pmat('FlowerStem', (0.1, 0.26, 0.08), rough=0.55, grime=0.3, bump=0.05)
    parts = [cyl(0.004, 0.35, (0, 0, 0), green, verts=6)]
    leaf = prim('grid', green, 'Leaf', x_subdivisions=4, y_subdivisions=2, size=1.0)
    leaf.scale = (0.06, 0.022, 1)
    apply_tf(leaf)
    for v in leaf.data.vertices:
        v.co.y *= 1 - (abs(v.co.x) / 0.03) ** 2 * 0.8
        v.co.z = 0.4 * (v.co.x + 0.03) ** 2
    solidify(leaf, 0.002, 0)
    leaf.location = (0.03, 0, -0.02)
    leaf.rotation_euler = (0, math.radians(-25), 0)
    apply_tf(leaf)
    select_only([leaf])
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    parts.append(leaf)
    for ring, (n, r, tilt, z) in enumerate(((6, 0.04, 55, 0.18), (5, 0.026, 30, 0.19))):
        for i in range(n):
            a = i / n * math.tau + ring * 0.4
            pt = prim('uv_sphere', petal, 'Petal', segments=10, ring_count=6, radius=1.0)
            pt.scale = (r * 0.6, r * 0.32, 0.006)
            pt.location = (r * 0.55, 0, 0)
            apply_tf(pt)
            select_only([pt])
            bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
            pt.rotation_euler = (0, math.radians(-tilt), a)
            pt.location = (0, 0, z)
            apply_tf(pt)
            select_only([pt])
            bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
            parts.append(pt)
    parts.append(prim('uv_sphere', pmat('FlowerHeart', (0.6, 0.5, 0.2), rough=0.6), 'Heart', segments=8, ring_count=6,
                      radius=0.01, location=(0, 0, 0.2)))
    finish('PlasticFlower', parts, res=256, preview_tint=(0.75, 0.06, 0.09))


def build_photo_frame():
    """A small black memorial photo frame with a stand (origin at the centre; photo goes on +Z in Godot)."""
    reset()
    frame = pmat('FrameLacquer', (0.05, 0.04, 0.035), rough=0.35, grime=0.4, grime_color=(0.2, 0.18, 0.15), bump=0.05)
    gold = pmat('FrameGilt', (0.5, 0.38, 0.17), rough=0.35, metal=0.9, grime=0.4)
    parts = []
    w, h, t, b = 0.26, 0.34, 0.025, 0.03
    for (sx, sz, x, z) in ((w, b, 0, h / 2 - b / 2), (w, b, 0, -h / 2 + b / 2), (b, h, w / 2 - b / 2, 0), (b, h, -w / 2 + b / 2, 0)):
        parts.append(box((sx, t, sz), (x, 0, z), frame, bevel=0.004))
    parts.append(box((w - 2 * b + 0.004, 0.006, h - 2 * b + 0.004), (0, 0.008, 0), frame))
    inner = [(-w / 2 + b, -t / 2 - 0.001, -h / 2 + b), (w / 2 - b, -t / 2 - 0.001, -h / 2 + b), (w / 2 - b, -t / 2 - 0.001, h / 2 - b),
             (-w / 2 + b, -t / 2 - 0.001, h / 2 - b), (-w / 2 + b, -t / 2 - 0.001, -h / 2 + b)]
    parts.append(tube(inner, 0.003, gold, 'Gilt'))
    parts.append(box((0.03, 0.006, 0.2), (0, 0.06, -0.06), frame, rot=(math.radians(25), 0, 0)))
    finish('PhotoFrame', parts, res=256)


# ------------------------------------------------------------------ cars (Godot coordinates in, Blender out)

def G(x, y, z):
    """Godot position (x right, y up, z back) -> Blender (x, -z, y)."""
    return (x, -z, y)


def loft(name, sections, mat, cap=True):
    """sections: list of (z, yb, yt, hw, r) in Godot space, front to back. Rounded-rectangle loops."""
    bm = bmesh.new()
    loops = []
    for z, yb, yt, hw, r in sections:
        pts = []
        corners = [(-hw + r, yb + r, math.pi), (hw - r, yb + r, 1.5 * math.pi), (hw - r, yt - r, 0.0), (-hw + r, yt - r, 0.5 * math.pi)]
        # walk: bottom-left corner -> bottom-right -> top-right -> top-left
        for cx, cy, start in [(-hw + r, yb + r, math.pi), (hw - r, yb + r, 1.5 * math.pi), (hw - r, yt - r, 0.0), (-hw + r, yt - r, 0.5 * math.pi)]:
            for k in range(4):
                a = start + k / 3 * (math.pi / 2)
                pts.append(bm.verts.new(G(cx + math.cos(a) * r, cy + math.sin(a) * r, z)))
        loops.append(pts)
    n = len(loops[0])
    for l0, l1 in zip(loops, loops[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new([l0[i], l0[j], l1[j], l1[i]])
    if cap:
        bm.faces.new(list(reversed(loops[0])))
        bm.faces.new(loops[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_from_bm(name, bm, mat)


def pchip(xs, ys):
    """Monotone cubic interpolation (no overshoot) through keyframes; returns f(x)."""
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, n - 1):
        if d[i - 1] * d[i] <= 0:
            m[i] = 0.0
        else:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def f(x):
        if x <= xs[0]:
            return ys[0]
        if x >= xs[-1]:
            return ys[-1]
        i = max(k for k in range(n - 1) if xs[k] <= x)
        t = (x - xs[i]) / h[i]
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h[i] * m[i] +
                (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h[i] * m[i + 1])
    return f


def car_ring(yb, ys, yt, w, wt):
    """Right half of a body cross-section (Godot x, y), bottom centre -> top centre, 13 points.
    Segment k joins point k and k+1: 0-5 lower body, 6 shoulder, 7-8 side glass band,
    9 roof rail / A-C pillar, 10-11 top (roof, windscreen, rear window, hood, boot)."""
    H = max(yt - ys, 0.02)
    gw = w - 0.045
    return [(0.0, yb), (w * 0.6, yb), (w - 0.05, yb + 0.012), (w - 0.01, yb + 0.07), (w, yb + 0.45 * (ys - yb)),
            (w - 0.006, ys - 0.04), (w - 0.022, ys), (gw, ys + min(0.02, H * 0.25)),
            (gw + (wt + 0.02 - gw) * 0.5, ys + H * 0.48), (wt + 0.02, ys + H - min(0.06, H * 0.3)),
            (wt - 0.035, yt - min(0.012, H * 0.2)), (wt * 0.5, yt - 0.003), (0.0, yt)]


def car_body(name, keys, z0, z1, n, paint, glass, is_glass):
    """Lofted one-piece car body. keys: {param: [(z, value), ...]} for yb ys yt w wt (Godot space).
    is_glass(seg, z, x, y) decides which faces of the base cage become glass."""
    fn = {k: pchip([a for a, _ in v], [b for _, b in v]) for k, v in keys.items()}
    bm = bmesh.new()
    rings, zs = [], []
    for i in range(n):
        t = i / (n - 1)
        # denser stations at both ends so the nose and tail stay crisp
        t = 0.5 - 0.5 * math.cos(t * math.pi) * 0.35 + (t - 0.5) * 0.65
        z = z0 + (z1 - z0) * t
        half = car_ring(fn['yb'](z), fn['ys'](z), fn['yt'](z), fn['w'](z), fn['wt'](z))
        pts = half + [(-x, y) for x, y in reversed(half[1:-1])]
        rings.append([bm.verts.new(G(x, y, z)) for x, y in pts])
        zs.append(z)
    m = len(rings[0])
    for i in range(n - 1):
        for j in range(m):
            j2 = (j + 1) % m
            f = bm.faces.new([rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j]])
            seg = j if j < 12 else 23 - j
            c = f.calc_center_median()
            f.material_index = 1 if is_glass(seg, -c.y, abs(c.x), c.z) else 0
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = mesh_from_bm(name, bm, paint)
    ob.data.materials.append(glass)
    subsurf(ob, 1)
    apply_mods(ob)
    return ob, fn


def car_wheel(x, y, z, R, width, rubber, rim, side, style='steel', hub=None):
    """Tyre + rim at Godot (x, y, z); side = -1 left, 1 right (rim faces outward)."""
    parts = []
    t = prim('torus', rubber, 'Tyre', major_segments=40, minor_segments=12, major_radius=R - width * 0.42, minor_radius=width * 0.5)
    for v in t.data.vertices:
        rr = math.hypot(v.co.x, v.co.y)
        k = min(R, max(rr, R * 0.62)) / max(rr, 1e-6)
        v.co.x *= k
        v.co.y *= k
    t.rotation_euler = (0, math.pi / 2, 0)
    t.location = G(x, y, z)
    bake_tf([t])
    parts.append(t)
    rr = R * 0.64
    parts.append(cyl(rr, width * 0.62, G(x, y, z), hub or rim, rot=(0, math.pi / 2, 0), verts=28, bevel=0.008))
    face = x + side * width * 0.32
    if style == 'alloy':
        # five broad spokes and a lip, set just inside the tyre wall
        parts.append(cyl(rr, 0.02, G(face, y, z), rim, rot=(0, math.pi / 2, 0), verts=28, cap=False))
        for k in range(5):
            a = k / 5 * math.tau
            sp = box((0.035, rr * 0.9, 0.07), G(face + side * 0.01, y + math.cos(a) * rr * 0.47, z + math.sin(a) * rr * 0.47), rim,
                     rot=(a, 0, 0), bevel=0.01)
            parts.append(sp)
        parts.append(cyl(rr * 0.28, 0.05, G(face + side * 0.02, y, z), rim, rot=(0, math.pi / 2, 0), verts=20, bevel=0.01))
    else:
        parts.append(cyl(rr * 0.92, 0.03, G(face, y, z), rim, rot=(0, math.pi / 2, 0), verts=28, bevel=0.01))
        parts.append(cyl(R * 0.2, 0.05, G(face + side * 0.02, y, z), rim, rot=(0, math.pi / 2, 0), verts=16, bevel=0.008))
        for k in range(4):
            a = k / 4 * math.tau + 0.4
            parts.append(cyl(0.012, 0.02, G(face + side * 0.045, y + math.sin(a) * R * 0.28, z + math.cos(a) * R * 0.28), rim,
                             rot=(0, math.pi / 2, 0), verts=8))
    return parts


def arch_cut(body, x_half, y, z, R, depth=0.6):
    """Cut a wheel arch out of a body with a boolean."""
    c = cyl(R + 0.06, x_half * 2 + 0.4, G(0, y, z), None, rot=(0, math.pi / 2, 0), verts=40, name='ArchCutter')
    m = body.modifiers.new('Arch', 'BOOLEAN')
    m.operation = 'DIFFERENCE'
    m.object = c
    try:
        m.solver = 'EXACT'
    except Exception:
        pass
    apply_mods(body)
    bpy.data.objects.remove(c)


def split_faces(ob, name, test):
    """Move the faces whose centre (Godot x, y, z) and normal pass test into a new object."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    sel = [f for f in bm.faces if test(f.calc_center_median().x, f.calc_center_median().z, -f.calc_center_median().y,
                                        f.normal.x, f.normal.z, -f.normal.y)]
    nb = bmesh.new()
    vmap = {}
    for f in sel:
        vs = []
        for v in f.verts:
            if v not in vmap:
                vmap[v] = nb.verts.new(v.co)
            vs.append(vmap[v])
        nf = nb.faces.new(vs)
        nf.material_index = f.material_index
        nf.smooth = f.smooth
    bmesh.ops.delete(bm, geom=sel, context='FACES_ONLY')
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.to_mesh(ob.data)
    bm.free()
    me = bpy.data.meshes.new(name)
    nb.to_mesh(me)
    nb.free()
    nob = bpy.data.objects.new(name, me)
    link(nob)
    for m in ob.data.materials:
        me.materials.append(m)
    return nob


def open_tub(size, loc, mat, name='Tub'):
    """A box open at the top with walls facing inward (the inside of a boot)."""
    b = box(size, loc, mat, name=name)
    bm = bmesh.new()
    bm.from_mesh(b.data)
    top = [f for f in bm.faces if f.normal.z > 0.9]
    bmesh.ops.delete(bm, geom=top, context='FACES')
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(b.data)
    bm.free()
    b.location = loc
    return b


def side_strip(fn, z0, z1, y_off, mat, r, name='Strip', inset=0.0, steps=16):
    """A tube running along both flanks at height ys(z) + y_off, hugging the body width w(z)."""
    out = []
    for sx in (-1, 1):
        pts = []
        for i in range(steps + 1):
            z = z0 + (z1 - z0) * i / steps
            pts.append(G(sx * (fn['w'](z) - inset), fn['ys'](z) + y_off, z))
        out.append(tube(pts, r, mat, name, res=8))
    return out


def seam(fn, z, y0, y1, mat, sx, depth=0.004):
    w = fn['w'](z)
    return box((0.008, 0.006, y1 - y0), G(sx * (w + 0.001), (y0 + y1) / 2, z), mat)


def car_materials(colour, rust=0.12):
    return dict(
        paint=pmat('CarPaint', colour, rough=0.38, metal=0.5, rust=rust, grime=0.55, grime_color=(0.12, 0.1, 0.08), scale=1.2, bump=0.06),
        chrome=pmat('CarChrome', (0.62, 0.62, 0.62), rough=0.22, metal=1.0, rust=0.12, grime=0.35, scale=3),
        rubber=pmat('CarRubber', (0.025, 0.025, 0.025), rough=0.8, grime=0.35, grime_color=(0.18, 0.16, 0.13), bump=0.1),
        plastic=pmat('CarPlastic', (0.03, 0.03, 0.032), rough=0.65, grime=0.4, grime_color=(0.2, 0.18, 0.15), bump=0.08),
        rim=pmat('CarRim', (0.42, 0.42, 0.41), rough=0.35, metal=0.9, rust=0.2, grime=0.55, scale=4),
        steelrim=pmat('CarSteelRim', (0.22, 0.22, 0.21), rough=0.5, metal=0.7, rust=0.35, grime=0.6, scale=4),
        under=pmat('CarUnder', (0.04, 0.035, 0.03), rough=0.9, grime=0.3),
        plate=pmat('CarPlate', (0.78, 0.77, 0.72), rough=0.5, grime=0.6, grime_color=(0.2, 0.18, 0.14)),
        glass=flat_mat('CarGlass', (0.012, 0.016, 0.02), 0.06, 0.0),
        lamp=flat_mat('CarHeadlamp', (0.62, 0.63, 0.6), 0.08, 0.3),
        red=flat_mat('CarTailLamp', (0.4, 0.015, 0.012), 0.15),
        amber=flat_mat('CarIndicator', (0.55, 0.25, 0.02), 0.15),
    )


def build_yugo():
    """Small boxy 1980s Balkan hatchback (Yugo-like proportions, no badges). 3.5 m long.
    The liftgate is a separate 'TrunkLid' object hinged at the roof's rear edge."""
    reset()
    M = car_materials((0.6, 0.57, 0.5))
    L, zf, zr, R, wx = 3.5, -1.12, 1.03, 0.285, 0.665
    z0, z1 = -L / 2, L / 2
    keys = {
        'yb': [(z0, 0.34), (z0 + 0.06, 0.27), (-1.2, 0.24), (1.2, 0.24), (z1 - 0.06, 0.28), (z1, 0.36)],
        'ys': [(z0, 0.66), (z0 + 0.06, 0.72), (-1.3, 0.76), (-0.92, 0.79), (1.1, 0.82), (z1 - 0.06, 0.8), (z1, 0.74)],
        'yt': [(z0, 0.7), (z0 + 0.06, 0.77), (-1.3, 0.81), (-0.92, 0.85), (-0.36, 1.35), (0.25, 1.385), (0.98, 1.37),
               (1.6, 0.97), (z1 - 0.04, 0.86), (z1, 0.78)],
        'w': [(z0, 0.71), (z0 + 0.06, 0.755), (-1.3, 0.77), (1.3, 0.77), (z1 - 0.06, 0.76), (z1, 0.72)],
        'wt': [(z0, 0.6), (-1.3, 0.68), (-0.92, 0.71), (-0.36, 0.64), (0.3, 0.655), (0.98, 0.64), (1.6, 0.7), (z1, 0.62)],
    }
    bpil = (0.44, 0.54)

    def is_glass(seg, z, x, y):
        if seg in (7, 8):
            return (-0.78 < z < 0.95) and not (bpil[0] < z < bpil[1])
        if seg in (10, 11):
            return (-0.86 < z < -0.42) or (1.04 < z < 1.56)
        return False
    body, fn = car_body('Body', keys, z0, z1, 46, M['paint'], M['glass'], is_glass)
    arch_cut(body, 0.8, R, zf, R)
    arch_cut(body, 0.8, R, zr, R)
    # liftgate: everything at the back above the bumper and behind the roof's rear edge
    gate = split_faces(body, 'TrunkLid', lambda x, y, z, nx, ny, nz: z > 1.0 and y > 0.42 and nz > 0.3 and abs(x) < 0.74)
    parts = [body]
    parts.append(open_tub((1.3, 0.5, 0.55), G(0, 0.62, 1.42), M['under'], 'BootTub'))
    lid_extra = []
    # gate details: tail lamps (vertical blocks either side), plate recess, handle, small spoiler lip
    for sx in (-1, 1):
        lid_extra.append(box((0.2, 0.03, 0.26), G(sx * 0.6, 0.66, z1 - 0.005), M['red'], bevel=0.008))
        lid_extra.append(box((0.2, 0.031, 0.06), G(sx * 0.6, 0.5, z1 - 0.004), M['amber'], bevel=0.006))
    lid_extra.append(box((0.36, 0.012, 0.1), G(0, 0.56, z1 + 0.004), M['plate'], bevel=0.003))
    lid_extra.append(box((0.12, 0.025, 0.03), G(0, 0.86, z1 - 0.02), M['chrome'], bevel=0.006))
    gate = join([gate] + lid_extra, 'TrunkLid')
    # front: flush rectangular headlamps, black grille with three slats, indicators
    for sx in (-1, 1):
        parts.append(box((0.24, 0.03, 0.13), G(sx * 0.52, 0.64, z0 + 0.02), M['lamp'], bevel=0.008))
        parts.append(box((0.1, 0.03, 0.05), G(sx * 0.72, 0.53, z0 + 0.03), M['amber'], bevel=0.006))
    parts.append(box((0.74, 0.03, 0.13), G(0, 0.64, z0 + 0.02), M['plastic'], bevel=0.01))
    for k in range(3):
        parts.append(box((0.7, 0.04, 0.012), G(0, 0.6 + k * 0.04, z0 + 0.012), M['chrome']))
    # wraparound black bumpers with rubber strips
    for zz, s in ((z0 - 0.03, -1), (z1 + 0.03, 1)):
        parts.append(box((1.56, 0.14, 0.14), G(0, 0.4, zz), M['plastic'], bevel=0.04, seg=3))
        for sx in (-1, 1):
            parts.append(box((0.08, 0.34, 0.13), G(sx * 0.74, 0.4, zz - s * 0.15), M['plastic'], bevel=0.03))
    parts.append(box((0.36, 0.012, 0.1), G(0, 0.38, z0 - 0.105), M['plate'], bevel=0.003))
    # door seams, window rubbers, handles, mirrors, wipers, sill
    for sx in (-1, 1):
        for z in (-0.86, 0.5):
            parts.append(seam(fn, z, 0.3, fn['ys'](z) - 0.01, M['plastic'], sx))
        parts.append(box((0.03, 0.14, 0.025), G(sx * (fn['w'](0.36) + 0.012), 0.76, 0.36), M['plastic'], bevel=0.008))
        parts.append(box((0.12, 0.07, 0.09), G(sx * 0.84, 0.93, -0.74), M['plastic'], bevel=0.02))
        parts.append(box((0.08, 0.03, 0.04), G(sx * 0.79, 0.9, -0.74), M['plastic']))
        parts.append(box((0.03, 1.5, 0.06), G(sx * 0.765, 0.27, -0.05), M['plastic'], bevel=0.01))
    parts += side_strip(fn, -0.86, 1.18, 0.005, M['rubber'], 0.008, 'BeltRubber', inset=0.04)
    for sx in (-0.28, 0.22):
        parts.append(box((0.42, 0.012, 0.012), G(sx, 0.9, -0.93), M['plastic'], rot=(0, 0, math.radians(6))))
    parts.append(box((1.3, 2.0, 0.08), G(0, 0.22, -0.05), M['under']))
    for sx in (-1, 1):
        for wz in (zf, zr):
            parts += car_wheel(sx * wx, R, wz, R, 0.16, M['rubber'], M['steelrim'], sx)
    finish('Hatchback', parts, res=2048, extra=[gate])


def build_s_class():
    """Big rounded 2000-era German luxury saloon (S-Class-like proportions, no badges). ~5 m long.
    The boot lid is a separate 'TrunkLid' object."""
    reset()
    M = car_materials((0.36, 0.37, 0.385), rust=0.06)
    L, zf, zr, R, wx = 4.96, -1.5, 1.46, 0.335, 0.8
    z0, z1 = -L / 2, L / 2
    keys = {
        'yb': [(z0, 0.4), (z0 + 0.08, 0.3), (-2.0, 0.26), (2.0, 0.27), (z1 - 0.08, 0.32), (z1, 0.42)],
        'ys': [(z0, 0.66), (z0 + 0.08, 0.73), (-2.0, 0.78), (-0.85, 0.85), (1.7, 0.92), (z1 - 0.1, 0.9), (z1, 0.82)],
        'yt': [(z0, 0.7), (z0 + 0.08, 0.78), (-2.0, 0.83), (-0.85, 0.91), (-0.05, 1.37), (0.55, 1.445), (1.05, 1.42),
               (1.72, 0.99), (2.1, 0.985), (z1 - 0.08, 0.95), (z1, 0.88)],
        'w': [(z0, 0.8), (z0 + 0.08, 0.89), (-1.8, 0.925), (0.3, 0.935), (1.9, 0.925), (z1 - 0.08, 0.88), (z1, 0.8)],
        'wt': [(z0, 0.66), (-1.8, 0.8), (-0.85, 0.83), (-0.05, 0.71), (0.6, 0.72), (1.05, 0.7), (1.72, 0.82), (z1, 0.7)],
    }
    bpil = (0.32, 0.41)

    def is_glass(seg, z, x, y):
        if seg in (7, 8):
            return (-0.66 < z < 1.48) and not (bpil[0] < z < bpil[1])
        if seg in (10, 11):
            return (-0.82 < z < -0.1) or (1.1 < z < 1.66)
        return False
    body, fn = car_body('Body', keys, z0, z1, 56, M['paint'], M['glass'], is_glass)
    arch_cut(body, 0.95, R, zf, R + 0.01)
    arch_cut(body, 0.95, R, zr, R + 0.01)
    lid = split_faces(body, 'TrunkLid', lambda x, y, z, nx, ny, nz: 1.76 < z < z1 - 0.02 and y > 0.8 and abs(x) < 0.82 and ny > 0.2)
    parts = [body]
    parts.append(open_tub((1.3, 0.55, 0.42), G(0, 0.72, 2.05), M['under'], 'BootTub'))
    lid_extra = [box((0.09, 0.02, 0.02), G(0, 0.96, z1 - 0.13), M['chrome'], bevel=0.005)]
    lid = join([lid] + lid_extra, 'TrunkLid')
    # front: tall chrome-framed grille with horizontal bars, teardrop-ish headlamps sweeping back
    parts.append(box((0.52, 0.05, 0.22), G(0, 0.64, z0 + 0.02), M['chrome'], bevel=0.03, seg=3))
    parts.append(box((0.44, 0.06, 0.16), G(0, 0.64, z0 + 0.01), M['plastic'], bevel=0.01))
    for k in range(4):
        parts.append(box((0.44, 0.065, 0.014), G(0, 0.585 + k * 0.038, z0 + 0.005), M['chrome']))
    for sx in (-1, 1):
        # headlamps: wide, slightly tapered lenses set into the nose corners
        hl = box((0.46, 0.1, 0.15), G(sx * 0.55, 0.64, z0 + 0.065), M['lamp'], bevel=0.03, seg=3, rot=(0, 0, math.radians(sx * 10)))
        for v in hl.data.vertices:
            if v.co.x * sx > 0:
                v.co.z -= 0.025 * (v.co.x * sx) / 0.2
        parts.append(hl)
        parts.append(box((0.26, 0.06, 0.07), G(sx * 0.6, 0.47, z0 + 0.06), M['plastic'], bevel=0.02))
        # wedge tail lamps on the rear corners
        tl = box((0.46, 0.08, 0.17), G(sx * 0.62, 0.84, z1 - 0.045), M['red'], bevel=0.025, seg=2, rot=(0, 0, math.radians(-sx * 10)))
        parts.append(tl)
        parts.append(box((0.16, 0.081, 0.05), G(sx * 0.55, 0.8, z1 - 0.035), M['amber'], bevel=0.01, rot=(0, 0, math.radians(-sx * 10))))
    # body-colour bumpers with a black rubbing strip, plates, exhausts
    for zz in (z0 - 0.02, z1 + 0.02):
        parts.append(box((1.72, 0.14, 0.2), G(0, 0.44, zz + (0.05 if zz < 0 else -0.05)), M['paint'], bevel=0.06, seg=3))
        parts.append(box((1.74, 0.15, 0.035), G(0, 0.49, zz + (0.05 if zz < 0 else -0.05)), M['plastic'], bevel=0.012))
    parts.append(box((0.52, 0.012, 0.12), G(0, 0.4, z0 - 0.045), M['plate'], bevel=0.003))
    parts.append(box((0.52, 0.012, 0.12), G(0, 0.78, z1 - 0.005), M['plate'], bevel=0.003))
    for sx in (-1, 1):
        parts.append(cyl(0.035, 0.12, G(sx * 0.5, 0.3, z1 - 0.05), M['chrome'], rot=(math.pi / 2, 0, 0), verts=12))
    # chrome window surround + belt line, door seams, handles, mirrors, side mouldings
    parts += side_strip(fn, -0.8, 1.6, 0.006, M['chrome'], 0.009, 'BeltChrome', inset=0.035, steps=24)
    for sx in (-1, 1):
        for z in (-0.72, 0.38, 1.47):
            parts.append(seam(fn, z, 0.32, fn['ys'](z) - 0.015, M['plastic'], sx))
        for z in (-0.12, 1.02):
            parts.append(box((0.025, 0.17, 0.03), G(sx * (fn['w'](z) + 0.01), 0.83, z), M['chrome'], bevel=0.01))
        parts.append(box((0.2, 0.11, 0.13), G(sx * 1.0, 1.0, -0.6), M['paint'], bevel=0.035, seg=3))
        parts.append(box((0.12, 0.05, 0.06), G(sx * 0.95, 0.97, -0.62), M['plastic']))
    parts += side_strip(fn, zf + 0.45, zr - 0.45, -0.35, M['plastic'], 0.016, 'SideMoulding', inset=-0.008, steps=24)
    for sx in (-0.3, 0.3):
        parts.append(box((0.5, 0.012, 0.012), G(sx, 0.94, -0.86), M['plastic'], rot=(0, 0, math.radians(5))))
    parts.append(box((1.5, 3.6, 0.08), G(0, 0.24, 0.0), M['under']))
    for sx in (-1, 1):
        for wz in (zf, zr):
            parts += car_wheel(sx * wx, R, wz, R, 0.22, M['rubber'], M['rim'], sx, style='alloy')
    finish('Sedan', parts, res=2048, extra=[lid])


def build_cabover_truck():
    """Mid-size European cab-over box truck (Mercedes-like cab cues, no badges). 6.05 m, 2.28 m wide.
    The rear roller-style door is a separate 'TrunkLid' object, hinged at its top in the game."""
    reset()
    M = car_materials((0.82, 0.82, 0.8))
    box_paint = pmat('BoxPanels', (0.7, 0.71, 0.7), rough=0.45, metal=0.35, rust=0.12, grime=0.7, grime_color=(0.14, 0.12, 0.09),
                     scale=1.5, bump=0.06)
    L, hw, zf, zr, R = 6.05, 1.14, -2.235, 2.235, 0.41
    z0, z1 = -L / 2, L / 2
    parts, extra = [], []
    # chassis rails
    for sx in (-0.42, 0.42):
        parts.append(box((0.12, L - 0.35, 0.22), G(sx, 0.66, 0.15), M['under'], bevel=0.01))
    # cab: tall rounded block, windscreen raked a little, wide flat front
    cz0, cz1, cy0, cy1, cw = z0 + 0.05, -1.42, 0.62, 2.62, 1.12
    cab = box((cw * 2, cz1 - cz0, cy1 - cy0), G(0, (cy0 + cy1) / 2, (cz0 + cz1) / 2), M['paint'], name='Cab')
    for v in cab.data.vertices:
        # Blender -y = Godot +z; lean the upper front back
        if v.co.y > 0.0 and v.co.z > 0.0:
            v.co.y -= 0.14
        if v.co.y > 0.0 and v.co.z > 0.0 and abs(v.co.x) > 0:
            pass
    bev(cab, 0.12, 4, angle=30)
    subsurf(cab, 1)
    parts.append(cab)
    front = lambda y: cz0 + 0.14 * max(0.0, (y - (cy0 + cy1) / 2) / ((cy1 - cy0) / 2))
    # windscreen: a dark glass panel on the raked upper front, split by a pillar strip
    ws = box((cw * 2 - 0.26, 0.03, 0.82), G(0, 2.08, front(2.08) - 0.01), M['glass'], bevel=0.03,
             rot=(math.atan2(0.14, (cy1 - cy0) / 2), 0, 0))
    parts.append(ws)
    parts.append(box((cw * 2 - 0.2, 0.06, 0.07), G(0, 2.53, front(2.53) - 0.02), M['plastic'], bevel=0.02,
                     rot=(math.atan2(0.14, (cy1 - cy0) / 2), 0, 0)))
    # big black grille with horizontal slats between the lamps
    parts.append(box((1.3, 0.05, 0.62), G(0, 1.24, cz0 - 0.005), M['plastic'], bevel=0.03))
    for k in range(6):
        parts.append(box((1.24, 0.06, 0.03), G(0, 1.0 + k * 0.095, cz0 - 0.01), M['rubber'], bevel=0.006))
    # bumper with integrated rectangular lamps, steps under the doors
    parts.append(box((cw * 2 + 0.06, 0.3, 0.28), G(0, 0.64, cz0 - 0.04), M['plastic'], bevel=0.05, seg=3))
    for sx in (-1, 1):
        parts.append(box((0.42, 0.04, 0.17), G(sx * 0.78, 0.68, cz0 - 0.19), M['lamp'], bevel=0.015))
        parts.append(box((0.14, 0.04, 0.09), G(sx * 0.98, 0.95, cz0 - 0.02), M['amber'], bevel=0.01))
        parts.append(box((0.08, 0.5, 0.34), G(sx * (cw - 0.02), 0.45, cz0 + 0.45), M['plastic'], bevel=0.02))
        # side window and door seam
        parts.append(box((0.03, 0.62, 0.78), G(sx * (cw + 0.002), 2.02, cz0 + 0.62), M['glass'], bevel=0.03))
        parts.append(box((0.012, 0.012, 1.75), G(sx * (cw + 0.004), 1.62, cz0 + 1.12), M['plastic']))
        parts.append(box((0.03, 0.18, 0.04), G(sx * (cw + 0.02), 1.4, cz0 + 0.95), M['chrome'], bevel=0.008))
        # mirror on a tube arm
        parts.append(tube([G(sx * (cw - 0.02), 2.1, cz0 + 0.2), G(sx * (cw + 0.22), 2.12, cz0 + 0.1), G(sx * (cw + 0.24), 2.05, cz0 + 0.08)],
                          0.018, M['plastic'], 'MirrorArm'))
        parts.append(box((0.07, 0.12, 0.34), G(sx * (cw + 0.26), 1.9, cz0 + 0.08), M['plastic'], bevel=0.03))
        # front mudguard over the wheel
        parts.append(box((0.4, 1.0, 0.06), G(sx * (cw - 0.22), 0.98, zf), M['plastic'], bevel=0.02))
    # roof air deflector, fixed to the roof
    defl = box((cw * 2 - 0.3, 0.9, 0.42), G(0, cy1 + 0.2, cz0 + 0.75), M['paint'], bevel=0.08, seg=3)
    for v in defl.data.vertices:
        if v.co.y > 0 and v.co.z > 0:
            v.co.y -= 0.5
    parts.append(defl)
    # box body: frame, ribbed panels, header, skirt; floor is the hiding space
    c0, c1, by0, by1 = -1.31, 2.98, 0.82, 2.85
    parts.append(box((hw * 2, c1 - c0, 0.08), G(0, by0 + 0.04, (c0 + c1) / 2), pmat('CargoFloor', (0.25, 0.2, 0.15), kind='wood', grime=0.6)))
    for sx in (-1, 1):
        parts.append(box((0.04, c1 - c0, by1 - by0), G(sx * (hw - 0.02), (by0 + by1) / 2, (c0 + c1) / 2), box_paint))
        for k in range(9):
            z = c0 + 0.2 + k * (c1 - c0 - 0.4) / 8
            parts.append(box((0.025, 0.05, by1 - by0 - 0.12), G(sx * (hw + 0.008), (by0 + by1) / 2, z), box_paint, bevel=0.006))
        parts.append(box((0.05, c1 - c0, 0.08), G(sx * (hw + 0.01), by0 + 0.04, (c0 + c1) / 2), M['chrome'], bevel=0.01))
        parts.append(box((0.05, c1 - c0, 0.06), G(sx * (hw + 0.01), by1 - 0.03, (c0 + c1) / 2), M['chrome'], bevel=0.01))
        parts.append(box((0.08, 0.1, by1 - by0), G(sx * (hw - 0.04), (by0 + by1) / 2, c1 - 0.05), M['chrome'], bevel=0.01))
        # side underrun guard + rear wheel mudguard
        parts.append(box((0.04, 1.2, 0.06), G(sx * (hw - 0.05), 0.55, 0.6), M['plastic']))
        for gz in (0.15, 1.05):
            parts.append(box((hw - 0.47, 0.05, 0.05), G(sx * (hw + 0.42 - 0.05) / 2, 0.58, gz), M['under']))
            parts.append(box((0.05, 0.05, 0.12), G(sx * (hw - 0.05), 0.6, gz), M['under']))
        parts.append(box((0.5, 1.1, 0.05), G(sx * (hw - 0.3), 0.78, zr), M['plastic'], bevel=0.02))
    parts.append(box((hw * 2, c1 - c0, 0.05), G(0, by1 + 0.025, (c0 + c1) / 2), box_paint, bevel=0.01))
    parts.append(box((hw * 2, 0.04, by1 - by0), G(0, (by0 + by1) / 2, c0), box_paint))
    parts.append(box((hw * 2, 0.1, 0.1), G(0, by1 - 0.03, c1 - 0.02), M['chrome'], bevel=0.01))
    door = box((hw * 2 - 0.16, 0.04, 1.92), G(0, 1.76, c1 + 0.02), box_paint, bevel=0.01, name='TrunkLid')
    for k in range(6):
        dk = box((hw * 2 - 0.18, 0.02, 0.02), G(0, 0.92 + k * 0.33, c1 + 0.045), box_paint)
        door = join([door, dk], 'TrunkLid')
    hd = box((0.3, 0.05, 0.05), G(0, 0.95, c1 + 0.06), M['chrome'], bevel=0.01)
    door = join([door, hd], 'TrunkLid')
    extra.append(door)
    # rear bumper bar, lamps, plate
    parts.append(box((hw * 2 - 0.1, 0.12, 0.1), G(0, 0.5, c1 + 0.02), M['plastic'], bevel=0.02))
    for sx in (-1, 1):
        parts.append(box((0.3, 0.05, 0.12), G(sx * 0.85, 0.62, c1 + 0.08), M['red'], bevel=0.01))
        parts.append(box((0.04, 0.32, 0.04), G(sx * 0.85, 0.65, c1 - 0.08), M['under']))
    parts.append(box((0.5, 0.015, 0.11), G(0, 0.62, c1 + 0.08), M['plate'], bevel=0.003))
    # fuel tank, battery box
    parts.append(cyl(0.24, 0.8, G(-0.72, 0.6, -0.6), M['chrome'], rot=(math.pi / 2, 0, 0), verts=24, bevel=0.02))
    parts.append(box((0.45, 0.4, 0.5), G(0.72, 0.62, -0.6), M['plastic'], bevel=0.02))
    for sx in (-1, 1):
        parts += car_wheel(sx * 0.98, R, zf, R, 0.28, M['rubber'], M['steelrim'], sx)
        parts += car_wheel(sx * 0.98, R, zr, R, 0.28, M['rubber'], M['steelrim'], sx)
        parts += car_wheel(sx * 0.7, R, zr, R, 0.26, M['rubber'], M['steelrim'], sx)
    finish('DeliveryTruck', parts, res=2048, extra=extra)


BUILDERS = {
    'TrashBag': build_trash_bags,
    'Dumpster': build_dumpster,
    'Tyre': build_tyre,
    'CardboardBox': build_cardboard,
    'PowerPole': build_power_pole,
    'PosterColumn': build_poster_column,
    'Streetlight': build_streetlight,
    'ParkBench': build_park_bench,
    'AirConditioner': build_air_conditioner,
    'SatelliteDish': build_satellite_dish,
    'GraveCandle': build_grave_candle,
    'Crow': build_crow,
    'MusicNotePlaque': build_music_note_plaque,
    'LampSash': build_lamp_sash,
    'PlasticFlower': build_plastic_flower,
    'PhotoFrame': build_photo_frame,
    'Sedan': build_s_class,
    'Hatchback': build_yugo,
    'DeliveryTruck': build_cabover_truck,
}

for key, fn in BUILDERS.items():
    if ONLY and key not in ONLY:
        continue
    try:
        fn()
    except Exception as e:
        import traceback
        traceback.print_exc()
        log('FAILED', key, e)
log('ALL DONE')
