"""Let the human head's mouth open: the lips follow their own bone and the inside is dark.
blender -b data/stage7_human_built.blend --python scripts/human_mouth.py -- data/stage8_human_mouth.blend
Run after project_human.py. The copied weights glued both lips to the skull, so an open jaw stretched them into a sheet."""
import bpy, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

CHEEK = 0.6         # the old weights pushed the grin's cheeks out through her hair
new = bpy.data.objects['Face and neck']
me = new.data
P = np.array([v.co[:] for v in me.vertices])
faces = [tuple(p.vertices) for p in me.polygons]
C = np.array([p.center[:] for p in me.polygons])
tree = BVHTree.FromPolygons([v[:] for v in P], faces)
near = lambda Q: (np.abs(Q[:, 0] + 0.0014) < 0.036) & (Q[:, 1] < -0.035) & (Q[:, 2] > 1.470) & (Q[:, 2] < 1.514)


def covered(q):
    """Something of her face is in front of q."""
    return tree.ray_cast(Vector(q) + Vector((0, -0.0006, 0)), Vector((0, -1, 0)), 0.2)[0] is not None


slot = next(i for i, m in enumerate(me.materials) if m.name == 'Mouth interior')
inner_f = np.array([p.material_index == slot for p in me.polygons])
for i in np.where(near(C))[0]:
    if abs(C[i][0] + 0.0014) < 0.0255 and covered(C[i]):
        inner_f[i] = True
inner_v = np.zeros(len(P), bool)
inner_v[[v for i in np.where(inner_f)[0] for v in faces[i]]] = True
rim = inner_v & near(P)
rim[[v for i in np.where(~inner_f)[0] for v in faces[i]]] &= True
outer_v = np.zeros(len(P), bool)
outer_v[[v for i in np.where(~inner_f)[0] for v in faces[i]]] = True
edge = rim & outer_v                    # where the skin turns into the inside of the mouth
print('rim verts', edge.sum(), 'x', P[edge, 0].min().round(4), P[edge, 0].max().round(4), 'z', P[edge, 2].min().round(4), P[edge, 2].max().round(4))
half = np.abs(P[edge, 0] + 0.0014).max()
xs = np.clip(np.abs(P[:, 0] + 0.0014), 0, half)
fit = np.polyfit(np.abs(P[edge, 0] + 0.0014), P[edge, 2], 2)
line = np.polyval(fit, xs)              # height of the closed lips at each x
print('line middle %.4f corner %.4f half width %.4f' % (np.polyval(fit, 0), np.polyval(fit, half), half))

gi = {g.name: g.index for g in new.vertex_groups}
W = np.zeros((len(P), len(gi)))
for v in me.vertices:
    for g in v.groups:
        W[v.index, g.group] = g.weight
W /= np.maximum(W.sum(1, keepdims=True), 1e-6)
J = W[:, gi['Jaw']].copy()
print('jaw weight 8-14 mm under the lips', J[near(P) & ~inner_v & (P[:, 2] < line - 0.008) & (P[:, 2] > line - 0.014) & (xs < 0.02)].mean().round(2))
# Upper skin stays, lower skin goes with the jaw; everything between is relaxed along the surface.
dx = np.abs(P[:, 0] + 0.0014)
skin = outer_v & ~edge
side = np.clip((half + 0.004 - dx) / 0.012, 0, 1)
fixed = ~inner_v & ~(near(P) & (np.abs(P[:, 2] - line) < 0.010))
free = ~fixed
up = skin & near(P) & (P[:, 2] > line + 0.0008) & (side > 0.4)
low = skin & near(P) & (P[:, 2] < line - 0.0008) & (P[:, 2] > line - 0.010) & (side > 0.4)
J[up] = 0
J[low] = 0.97
free &= ~up & ~low
E_all = np.array([e.vertices[:] for e in me.edges])


def relax(values, loose, rounds):
    """Even the values out over the loose vertices; the rest hold still."""
    E = E_all[loose[E_all[:, 0]] | loose[E_all[:, 1]]]
    deg = np.maximum(np.bincount(E.ravel(), minlength=len(P)), 1)
    for _ in range(rounds):
        s = np.bincount(E[:, 0], values[E[:, 1]], len(P)) + np.bincount(E[:, 1], values[E[:, 0]], len(P))
        values[loose] = (s / deg)[loose]


relax(J, free, 3000)
region = near(P) | inner_v
for n in ('Cheek.L', 'Cheek.R'):
    cheek = W[:, gi[n]] * CHEEK
    relax(cheek, region, 400)
    W[:, gi[n]] = np.minimum(cheek, np.where(region, 1 - J, 1))
W[region, gi['Jaw']] = J[region]
known = [gi[n] for n in ('Cheek.L', 'Cheek.R', 'Jaw')]
others = [i for i in gi.values() if i not in known]
left = np.maximum(0, 1 - W[:, known].sum(1))
tot = W[:, others].sum(1)
W[tot < 1e-4, gi['Head']] = 1
W[:, others] *= (left / np.maximum(W[:, others].sum(1), 1e-6))[:, None]
R = W
for g in new.vertex_groups:
    g.remove(range(len(P)))
for n, i in gi.items():
    for v in np.where(R[:, i] > 0.002)[0]:
        new.vertex_groups[n].add([int(v)], float(R[v, i]), 'REPLACE')
for p, m in zip(me.polygons, inner_f):
    p.material_index = slot if m else 0

# Her neck patch stopped in a sawtooth short of the dress, and her hair showed through the gap.
import bmesh
bm = bmesh.new()
bm.from_mesh(me)
hem = [e for e in bm.edges if e.is_boundary and max(v.co.z for v in e.verts) < 1.46]
hv = {v for e in hem for v in e.verts}
print('neck hem', len(hem), 'x', min(v.co.x for v in hv), max(v.co.x for v in hv), 'y', min(v.co.y for v in hv), max(v.co.y for v in hv), 'z', min(v.co.z for v in hv), max(v.co.z for v in hv))
made = [v for v in bmesh.ops.extrude_edge_only(bm, edges=hem)['geom'] if isinstance(v, bmesh.types.BMVert)]
for v in made:
    out = max(-1, min(1, v.co.x / 0.06))
    high = max(0, min(1, (v.co.z - 1.36) / 0.03))      # only over the shoulders; lower down it would leave the dress
    v.co += Vector((0.02 * out, 0.0, -0.022)) * high
for _ in range(15):
    at = {v: sum((e.other_vert(v).co for e in v.link_edges if e.is_boundary), Vector()) / max(1, sum(e.is_boundary for e in v.link_edges)) for v in made}
    for v, c in at.items():
        v.co = v.co.lerp(c, 0.5)
bm.to_mesh(me)
bm.free()
bpy.ops.wm.save_as_mainfile(filepath=bpy.path.abspath('//') + sys.argv[-1].split('/')[-1])
print('SAVED')
