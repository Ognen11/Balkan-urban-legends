"""Small numpy sculpting toolkit used to revise the OLD character meshes in place.

Every edit is a per-vertex offset computed in rest space. Offsets are added to the mesh
and to every shape key block, so existing shape keys, vertex groups, UVs, material slots
and the armature binding are all preserved.
"""
import bpy, bmesh
import numpy as np


# ---------------------------------------------------------------- mesh access
def mixed_positions(obj):
    """Rest-space positions including active shape keys (what the rig deforms)."""
    m = obj.data
    n = len(m.vertices)
    P = np.empty(n * 3)
    m.vertices.foreach_get('co', P)
    P = P.reshape(-1, 3)
    if m.shape_keys:
        kb = m.shape_keys.key_blocks
        B = np.empty(n * 3); kb[0].data.foreach_get('co', B); B = B.reshape(-1, 3)
        P = B.copy()
        for k in kb[1:]:
            if k.mute or k.value == 0:
                continue
            Q = np.empty(n * 3); k.data.foreach_get('co', Q)
            P += (Q.reshape(-1, 3) - B) * k.value
    return P


def normals_for(obj, P):
    """Vertex normals for the given positions (topology from obj)."""
    m = obj.data
    bm = bmesh.new(); bm.from_mesh(m)
    bm.verts.ensure_lookup_table()
    for v, p in zip(bm.verts, P):
        v.co = p
    bm.normal_update()
    N = np.array([v.normal[:] for v in bm.verts])
    bm.free()
    return N


def apply_offsets(obj, D):
    """Add offsets D (n,3) to the mesh and to every shape key block."""
    m = obj.data
    n = len(m.vertices)
    flat = D.reshape(-1)
    if m.shape_keys:
        for k in m.shape_keys.key_blocks:
            Q = np.empty(n * 3); k.data.foreach_get('co', Q)
            k.data.foreach_set('co', Q + flat)
    Q = np.empty(n * 3); m.vertices.foreach_get('co', Q)
    m.vertices.foreach_set('co', Q + flat)
    m.update()


def group_weight(obj, names):
    """Summed weight of the named vertex groups per vertex."""
    n = len(obj.data.vertices)
    W = np.zeros(n)
    idx = {obj.vertex_groups[nm].index for nm in names if nm in obj.vertex_groups}
    for v in obj.data.vertices:
        s = 0.0
        for g in v.groups:
            if g.group in idx:
                s += g.weight
        W[v.index] = s
    return np.clip(W, 0, 1)


def edges_of(obj):
    m = obj.data
    E = np.empty(len(m.edges) * 2, dtype=np.int64)
    m.edges.foreach_get('vertices', E)
    return E.reshape(-1, 2)


def islands(obj):
    """Loose-part id per vertex."""
    n = len(obj.data.vertices)
    E = edges_of(obj)
    parent = np.arange(n)
    def find(a):
        root = a
        while parent[root] != root:
            root = parent[root]
        while parent[a] != root:
            parent[a], a = root, parent[a]
        return root
    for a, b in E:
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb
    return np.array([find(i) for i in range(n)])


# ---------------------------------------------------------------- fields
def gauss(P, c, r):
    d = (P - np.asarray(c)) / np.asarray(r)
    return np.exp(-np.sum(d * d, axis=1))


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def _hash(ix, iy, iz, seed):
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 144269504) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return (h & 0xFFFF) / 65535.0


def vnoise(P, freq, seed=0):
    """Smooth 3D value noise in [0,1]."""
    Q = P * freq
    i = np.floor(Q).astype(np.int64); f = Q - i
    u = f * f * (3 - 2 * f)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (u[:, 0] if dx else 1 - u[:, 0]) * (u[:, 1] if dy else 1 - u[:, 1]) * (u[:, 2] if dz else 1 - u[:, 2])
                out = out + w * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def fbm(P, freq, octaves=4, seed=0):
    s = 0; a = 0.5; tot = 0
    for o in range(octaves):
        s = s + a * vnoise(P, freq * (2 ** o), seed + o * 17)
        tot += a; a *= 0.5
    return s / tot


def seg_dist(P, a, b):
    """Distance from points to segment ab and the parameter t along it."""
    a = np.asarray(a); b = np.asarray(b)
    ab = b - a
    t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
    proj = a + t[:, None] * ab
    return np.linalg.norm(P - proj, axis=1), t


def polyline_dist(P, pts):
    best = np.full(len(P), 1e9); tt = np.zeros(len(P))
    L = [np.linalg.norm(np.subtract(pts[i + 1], pts[i])) for i in range(len(pts) - 1)]
    acc = np.concatenate([[0], np.cumsum(L)]) / sum(L)
    for i in range(len(pts) - 1):
        d, t = seg_dist(P, pts[i], pts[i + 1])
        m = d < best
        best[m] = d[m]
        tt[m] = acc[i] + t[m] * (acc[i + 1] - acc[i])
    return best, tt


def trough(dist, width):
    return np.exp(-(dist / width) ** 2)


# ---------------------------------------------------------------- smoothing / cavity
def neighbor_mean(E, X, n):
    S = np.zeros((n, X.shape[1]) if X.ndim > 1 else n)
    C = np.zeros(n)
    np.add.at(S, E[:, 0], X[E[:, 1]]); np.add.at(S, E[:, 1], X[E[:, 0]])
    np.add.at(C, E[:, 0], 1); np.add.at(C, E[:, 1], 1)
    C = np.maximum(C, 1)
    return S / (C[:, None] if X.ndim > 1 else C)


def smooth_scalar(E, s, n, iters=2):
    for _ in range(iters):
        s = 0.5 * s + 0.5 * neighbor_mean(E, s, n)
    return s


def cavity(obj, P, N, iters=3):
    """Positive where the surface is concave (creases), negative on ridges."""
    E = edges_of(obj); n = len(P)
    L = neighbor_mean(E, P, n) - P
    c = np.sum(L * N, axis=1)
    return smooth_scalar(E, c, n, iters)


def get_point_color(obj, name):
    a = obj.data.color_attributes[name]
    C = np.empty(len(a.data) * 4); a.data.foreach_get('color', C)
    return np.clip(C.reshape(-1, 4)[:, :3], 0, None) ** (1 / 2.2)


def set_point_color(obj, name, RGB):
    """RGB is given in display (sRGB-like) values and stored linear."""
    RGB = np.clip(RGB, 0, 1) ** 2.2
    m = obj.data
    if name in m.color_attributes:
        m.color_attributes.remove(m.color_attributes[name])
    a = m.color_attributes.new(name, 'FLOAT_COLOR', 'POINT')
    C = np.ones((len(RGB), 4)); C[:, :3] = RGB
    a.data.foreach_set('color', C.reshape(-1))
    return a
