"""Mesh the Drekavac SDF into a high-resolution sculpt and add claws, teeth and eyes.

blender -b --python build_highpoly.py -- [voxel_mm]
Writes drekavac_highpoly.blend next to this script.
"""
import sys, os, time, math
import numpy as np
import bpy, bmesh
import openvdb as vdb

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sdf_lib as S
import importlib
D = importlib.import_module(os.environ.get('DREK_SHAPE', 'drekavac_shape'))
DISP = None if os.environ.get('DREK_NODISP') == '1' else getattr(D, 'displace', None)

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
VOX = float(argv[0]) / 1000.0 if argv else 0.0025
COARSE = VOX * 4
BG = VOX * 3.0
# Running clamp applied after every blend. The shapes were tuned with this soft-blend
# behaviour (it rounds unions of nearby parts), so it is part of the look, not a speed hack.
BLEND_CLAMP = float(os.environ.get('DREK_CLAMP', '0.03'))
t0 = time.time()


def log(*a):
    print('[%6.1fs]' % (time.time() - t0), *a, flush=True)


prims, extras = D.build()
lo, hi = D.bounds()
log('prims', len(prims), 'voxel', VOX)

# ---------------------------------------------------------------- coarse pass
cshape = tuple((np.ceil((hi - lo) / COARSE)).astype(int) + 2)
coarse = S.evaluate_grid(lo, COARSE, cshape, prims, band=BLEND_CLAMP)
log('coarse', cshape, 'inside nodes', int((coarse < 0).sum()))
BAND = 0.0175
node_band = np.abs(coarse) < BAND

# ---------------------------------------------------------------- fine pass
fshape = tuple(np.array(cshape[:2]) * 4) + (cshape[2] * 4,)
grid = vdb.FloatGrid(BG)
cx = np.minimum(np.rint(np.arange(fshape[0]) / 4).astype(int), cshape[0] - 1)
cy = np.minimum(np.rint(np.arange(fshape[1]) / 4).astype(int), cshape[1] - 1)
SLAB = 32
exact = 0
for z0 in range(0, fshape[2], SLAB):
    nz = min(SLAB, fshape[2] - z0)
    cz = np.minimum(np.rint(np.arange(z0, z0 + nz) / 4).astype(int), cshape[2] - 1)
    ix = np.ix_(cx, cy, cz)
    band = node_band[ix]
    if not band.any():
        if (coarse[ix] > 0).all():
            continue
    slab = np.where(coarse[ix] > 0, BG, -BG).astype(np.float32)
    bi = np.nonzero(band)
    if len(bi[0]):
        pts = np.stack([lo[0] + bi[0] * VOX, lo[1] + bi[1] * VOX, lo[2] + (bi[2] + z0) * VOX], 1)
        vals = S.evaluate(pts, prims, band=BLEND_CLAMP)
        if DISP is not None:
            vals = vals - DISP(pts)
        vals = np.clip(vals, -BG, BG)
        slab[bi] = vals.astype(np.float32)
        exact += len(vals)
    grid.copyFromArray(slab, ijk=(0, 0, z0), tolerance=0.0)
    log('slab', z0, '/', fshape[2], 'band pts', len(bi[0]))
grid.prune()
log('exact evals', exact)
pts, tris, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
pts = pts * VOX + lo
log('mesh', pts.shape, tris.shape, quads.shape)

# ---------------------------------------------------------------- blender mesh
bpy.ops.wm.read_factory_settings(use_empty=True)


def mesh_from_arrays(name, verts, quads, tris):
    me = bpy.data.meshes.new(name)
    nv = len(verts)
    me.vertices.add(nv)
    me.vertices.foreach_set('co', verts.astype(np.float32).ravel())
    loops = np.concatenate([quads.ravel(), tris.ravel()]).astype(np.int32)
    sizes = np.concatenate([np.full(len(quads), 4), np.full(len(tris), 3)]).astype(np.int32)
    starts = np.concatenate([[0], np.cumsum(sizes)[:-1]]).astype(np.int32)
    me.loops.add(len(loops))
    me.loops.foreach_set('vertex_index', loops)
    me.polygons.add(len(sizes))
    me.polygons.foreach_set('loop_start', starts)
    me.update(calc_edges=True)
    me.validate()
    return me


me = mesh_from_arrays('Drekavac_Sculpt', pts, quads, tris)
obj = bpy.data.objects.new('Drekavac_Sculpt', me)
bpy.context.scene.collection.objects.link(obj)
# Make normals point outward (positive signed volume).
co = pts[quads[:, :3]] if len(quads) else pts[tris]
vol = np.einsum('ij,ij->i', co[:, 0], np.cross(co[:, 1], co[:, 2])).sum()
if vol < 0:
    me.flip_normals()
me.shade_smooth()
log('volume sign', vol)

# ---------------------------------------------------------------- local refinement
# The shape module can ask for a finer mesh in places (the face): split the faces there
# and pull every vertex in the region onto the exact displaced surface (Newton steps).
REFINE = getattr(D, 'refine_level', None)
if REFINE is not None and os.environ.get('DREK_REFINE', '1') == '1':
    def sdf(X):
        return S.evaluate(X, prims, band=BLEND_CLAMP)

    def grad(X, h=0.0003):
        g = np.empty_like(X)
        for a in range(3):
            e = np.zeros(3)
            e[a] = h
            g[:, a] = (sdf(X + e) - sdf(X - e)) / (2 * h)
        return g

    def project(X, iters=3, max_step=0.003, chunk=60000):
        """Snap onto the smooth SDF surface, then push out along its normal by the skin relief."""
        out = X.copy()
        for c0 in range(0, len(X), chunk):
            Y = X[c0:c0 + chunk].copy()
            for _ in range(iters):
                f = sdf(Y)
                g = grad(Y)
                step = (f / ((g * g).sum(1) + 1e-12))[:, None] * g
                L = np.linalg.norm(step, axis=1)
                Y -= step * np.minimum(1.0, max_step / np.maximum(L, 1e-12))[:, None]
            if DISP is not None:
                n = g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
                Y += n * DISP(Y)[:, None]
            out[c0:c0 + chunk] = Y
        return out

    def coords(bm):
        bm.verts.index_update()
        bm.verts.ensure_lookup_table()
        return np.array([v.co[:] for v in bm.verts])

    bm = bmesh.new()
    bm.from_mesh(me)
    for level in (1, 2):
        inside = REFINE(coords(bm)) >= level
        edges = [e for e in bm.edges if inside[e.verts[0].index] and inside[e.verts[1].index]]
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=True)
        co = coords(bm)
        idx = np.nonzero(REFINE(co) >= level)[0]
        newco = project(co[idx])
        for i, c in zip(idx.tolist(), newco.tolist()):
            bm.verts[i].co = c
        log('refine level', level, 'split edges', len(edges), 'verts', len(co), 'projected', len(idx))
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()

# ---------------------------------------------------------------- colour zones
nv = len(me.vertices)
V = np.empty(nv * 3, np.float32); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3).astype(np.float64)
N = np.empty(nv * 3, np.float32); me.vertex_normals.foreach_get('vector', N); N = N.reshape(-1, 3).astype(np.float64)

# Ambient occlusion straight from the distance field.
ao = np.zeros(nv)
for dd, wgt in ((0.006, 0.5), (0.015, 0.3), (0.035, 0.2)):
    q = S.evaluate(V + N * dd, prims, band=0.1)
    if DISP is not None:
        q = q - DISP(V + N * dd)
    ao += wgt * np.clip((dd - q) / dd, 0, 1)
ao = np.clip(1.0 - ao * 1.15, 0, 1)
log('ao done')


def srgb(c):
    c = np.asarray(c, dtype=np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def tag_dist(tags):
    sub = [p for p in prims if p.tag in tags]
    for p in sub:
        p_op = p.op
    tmp = []
    for p in sub:
        q = S.Prim('add', p.k, p.lo + p.k + 0.02, p.hi - p.k - 0.02, p.fn, p.tag)
        tmp.append(q)
    return S.evaluate(V, tmp, band=0.2)


base = np.tile(srgb([128, 128, 132]), (nv, 1))
# Cooler blue-slate on the skull, shoulders and back, warmer mauve lower down.
cool = srgb([128, 130, 138])
zf = np.clip((V[:, 2] - 1.9) / 0.5, 0, 1)[:, None]
base = base * (1 - zf * 0.7) + cool * zf * 0.7
# Pinkish tan in the ear cups.
ear_d = tag_dist({'ear'})
ear_in = np.clip(1 - np.abs(ear_d) / 0.006, 0, 1)
facing = np.zeros(nv)
for s in (-1, 1):
    side = 'L' if s > 0 else 'R'
    root = np.array(extras['landmarks']['ear_root_' + side]); tip = np.array(extras['landmarks']['ear_tip_' + side])
    u = (tip - root) / np.linalg.norm(tip - root)
    n = np.array(extras['landmarks'].get('ear_normal_' + side, [s * 0.75, -0.95, 0.2]))
    n = n - u * n.dot(u); n /= np.linalg.norm(n)
    m = (V[:, 0] * s) > 0.08
    facing[m] = np.maximum(facing[m], np.clip(N[m] @ n, 0, 1))
ear_mix = (ear_in * facing ** 0.7)[:, None]
base = base * (1 - ear_mix) + srgb([150, 140, 138]) * ear_mix
# Mouth interior, gums and the dark sockets.
mouth_d = tag_dist({'mouth'})
mouth = np.clip(1 - (mouth_d + 0.004) / 0.012, 0, 1)[:, None]
base = base * (1 - mouth) + srgb([52, 30, 30]) * mouth
sock_d = tag_dist({'socket'})
sock = np.clip(1 - (sock_d + 0.002) / 0.012, 0, 1)[:, None]
base = base * (1 - sock * 0.6) + srgb([66, 58, 56]) * sock * 0.6
nose_d = tag_dist({'nose'})
nose = np.clip(1 - (nose_d + 0.002) / 0.008, 0, 1)[:, None]
base = base * (1 - nose) + srgb([45, 34, 32]) * nose
for tags, rgb, width, amt in (({'gum'}, [128, 104, 96], 0.004, 0.35), ({'canal'}, [40, 30, 28], 0.008, 1.0)):
    if any(p.tag in tags for p in prims):
        td = tag_dist(tags)
        m = (np.clip(1 - (td + 0.001) / width, 0, 1) * amt)[:, None]
        base = base * (1 - m) + srgb(rgb) * m
col = base * (0.35 + 0.65 * ao[:, None])

attr = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
attr.data.foreach_set('color', np.concatenate([col, np.ones((nv, 1))], 1).astype(np.float32).ravel())
aoa = me.attributes.new('AO', 'FLOAT', 'POINT')
aoa.data.foreach_set('value', ao.astype(np.float32))
log('colours done')

# ---------------------------------------------------------------- claws / teeth / eyes


def horn(name, base, direction, bend_axis, length, radius, bend, rings=12, sides=10, flat=0.75, taper=0.85, tip=0.0):
    """Curved, tapering horn (claw or tooth) as a closed mesh."""
    bm = bmesh.new()
    base, d0 = np.array(base), np.array(direction) / np.linalg.norm(direction)
    ax = np.array(bend_axis) / np.linalg.norm(bend_axis)
    rows = []
    pos, d = base.copy(), d0.copy()
    step = length / rings
    for i in range(rings + 1):
        t = i / rings
        # tip > 0 leaves a blunt, rounded point that wide (fraction of the base radius).
        r = radius * ((1 - tip) * (1 - t) ** taper + tip * math.sqrt(max(0.0, 1 - t ** 6))) + 0.0004
        side = np.cross(d, ax); side /= np.linalg.norm(side)
        ring = []
        for j in range(sides):
            a = 2 * math.pi * j / sides
            off = ax * math.cos(a) * r * flat + side * math.sin(a) * r
            ring.append(bm.verts.new(pos + off))
        rows.append(ring)
        ang = bend / rings
        d = d * math.cos(ang) + np.cross(ax, d) * math.sin(ang) + ax * ax.dot(d) * (1 - math.cos(ang))
        pos = pos + d * step
    for i in range(rings):
        for j in range(sides):
            bm.faces.new((rows[i][j], rows[i][(j + 1) % sides], rows[i + 1][(j + 1) % sides], rows[i + 1][j]))
    bm.faces.new(list(reversed(rows[0])))
    tip = bm.verts.new(pos + d * radius * tip * 0.6)
    for j in range(sides):
        bm.faces.new((rows[-1][j], rows[-1][(j + 1) % sides], tip))
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    return me


def join_meshes(name, meshes):
    objs = []
    for m in meshes:
        o = bpy.data.objects.new(m.name, m)
        bpy.context.scene.collection.objects.link(o)
        objs.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    objs[0].data.name = name
    return objs[0]


claw_meshes = [] if not extras['claws'] else [horn('claw%d' % i, c['base'], c['dir'], c['bend_axis'], c['length'], c['radius'], c['bend'])
               for i, c in enumerate(extras['claws'])]
claws = join_meshes('Drekavac_Claws', claw_meshes) if claw_meshes else None

teeth_meshes = []
for i, t in enumerate(extras['teeth']):
    d = np.array(t['dir'], dtype=float)
    d[0] += t['tilt'] * 0.5
    d[1] += t['tilt'] * 0.3
    base = np.array(t['base']) - d / np.linalg.norm(d) * 0.004
    teeth_meshes.append(horn('tooth%d' % i, base, d, [1, 0, 0], t['length'] + 0.004, t['radius'],
                             t['curve'] * (1 if d[2] < 0 else -1), rings=10, sides=12, flat=0.8,
                             taper=t.get('taper', 0.85), tip=t.get('tip', 0.0)))
teeth = join_meshes('Drekavac_Teeth', teeth_meshes)

eye_objs = []
for e in extras['eyes']:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=e['radius'], location=e['center'])
    o = bpy.context.active_object
    bpy.ops.object.shade_smooth()
    eye_objs.append(o)
bpy.ops.object.select_all(action='DESELECT')
for o in eye_objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = eye_objs[0]
bpy.ops.object.join()
eyes = bpy.context.active_object
eyes.name = 'Drekavac_Eyes'


def make_mat(name, rgb, rough, spec=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = (*srgb(rgb), 1)
    p.inputs['Roughness'].default_value = rough
    return m


if claws: claws.data.materials.append(make_mat('Claw Horn', [92, 80, 66], 0.38))
teeth.data.materials.append(make_mat('Ivory Teeth', [214, 196, 160], 0.4))
eyes.data.materials.append(make_mat('Clouded Eye', [92, 90, 88], 0.12))

import json
obj['extras'] = json.dumps(extras)
out = os.environ.get('DREK_OUT') or os.path.join(HERE, 'drekavac_highpoly.blend')
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
log('saved', out, 'verts', nv)
