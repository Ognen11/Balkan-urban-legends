"""Cliff skin: a rock mesh shell over every terrain slope steeper than ~40 degrees.

Terrain3D textures come from a top-down projection, so near-vertical faces (cliffs, the narrow
passage, river banks) stretch. The skin follows the terrain heightfield exactly, rises ~0.3 m
above it where the slope is steep (plus rock relief noise) and sinks 0.45 m below it where the
slope eases, so it emerges from the ground like real outcrops and needs no blending. It is
textured by a world-space triplanar rock shader, so it can never stretch.
Writes one raw chunk file per 64 m tile: int32 nv, int32 ni, float32 xyz*nv, float32 rgba*nv,
int32 indices*ni.
"""
import numpy as np, json, os, sys
from scipy.spatial import cKDTree
from common import VS, X0, Z0, fbm

OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/work/skin'
os.makedirs(OUT, exist_ok=True)
for f in os.listdir(OUT): os.remove(os.path.join(OUT, f))
N = 1024
H = np.fromfile('/home/claude/ognen11/balkan-urban-legends/tmp_mtn/height.bin', np.float32).reshape(N, N).astype(np.float64)
WX = X0 + np.arange(N)[None, :] * VS + 0 * H
WZ = Z0 + np.arange(N)[:, None] * VS + 0 * H

# per-cell slope: steepest of the two triangles' gradients (catches one-cell-wide walls)
dx1 = (H[:-1, 1:] - H[:-1, :-1]) / VS; dz1 = (H[1:, :-1] - H[:-1, :-1]) / VS
dx2 = (H[1:, 1:] - H[1:, :-1]) / VS;   dz2 = (H[1:, 1:] - H[:-1, 1:]) / VS
cs = np.degrees(np.arctan(np.maximum(np.hypot(dx1, dz1), np.hypot(dx2, dz2))))
# per-vertex slope = max of the (up to) 4 adjacent cells
vs = np.zeros((N, N))
vs[:-1, :-1] = np.maximum(vs[:-1, :-1], cs); vs[1:, :-1] = np.maximum(vs[1:, :-1], cs)
vs[:-1, 1:] = np.maximum(vs[:-1, 1:], cs);   vs[1:, 1:] = np.maximum(vs[1:, 1:], cs)
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
F = smooth(39.0, 48.0, vs)

# smooth terrain normal for the offset direction
gz, gx = np.gradient(H, VS)
nrm = np.stack([-gx, np.ones_like(H), -gz], -1); nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)

# rock relief: two octaves on xz plus height, so vertical faces get varied bulges too
rel = 0.5 * (fbm(WX + 0.37 * H, WZ - 0.21 * H, 1 / 9.0, 3, 71) + 1) * 0.55
# keep the walking corridor clear: skin stays almost flush within the path width + 2.5 m
r = json.load(open('/home/claude/work/mtn/route.json'))
route = np.array(r['route']); half = np.array(r['half'])
tree = cKDTree(route)
d, k = tree.query(np.stack([WX.ravel(), WZ.ravel()], 1))
near = (d - half[k]).reshape(N, N)
cap = np.where(near < 2.5, 0.08, 9.0)
off = np.minimum(-0.45 + 0.75 * F + F * rel, cap)
P = np.stack([WX, H, WZ], -1) + nrm * off[..., None]
moss = np.clip(smooth(0.55, 0.85, nrm[..., 1]) * 0.8 + 0.25 * (fbm(WX, WZ, 1 / 23.0, 2, 5) + 0.3), 0, 1)
# concavity (laplacian) darkens gullies, cracks between faces
lap = (np.roll(H, 1, 0) + np.roll(H, -1, 0) + np.roll(H, 1, 1) + np.roll(H, -1, 1) - 4 * H) / (VS * VS)
ao = np.clip(1.0 - np.maximum(lap, 0) * 0.35, 0.45, 1.0)

cell_in = (np.maximum.reduce([F[:-1, :-1], F[1:, :-1], F[:-1, 1:], F[1:, 1:]]) > 0.0)
CH = 44  # cells per chunk (~64 m)
stats = []
for ci in range(0, N - 1, CH):
    for cj in range(0, N - 1, CH):
        sub = cell_in[ci:ci + CH, cj:cj + CH]
        if not sub.any(): continue
        ii, jj = np.nonzero(sub); ii += ci; jj += cj
        # vertex ids of used corners
        corners = np.concatenate([ii * N + jj, (ii + 1) * N + jj, ii * N + jj + 1, (ii + 1) * N + jj + 1])
        uniq, inv = np.unique(corners, return_inverse=True)
        n = len(ii)
        a, b, c, e = inv[:n], inv[n:2 * n], inv[2 * n:3 * n], inv[3 * n:]
        # Godot front faces are clockwise seen from the front: (a, c, b) / (c, e, b) faces up
        idx = np.stack([a, c, b, c, e, b], 1).ravel().astype(np.int32)
        vi, vj = uniq // N, uniq % N
        verts = P[vi, vj].astype(np.float32)
        cols = np.stack([moss[vi, vj], ao[vi, vj], F[vi, vj], np.ones(len(uniq))], 1).astype(np.float32)
        name = 'cliff_skin_%d_%d' % (cj // CH, ci // CH)
        with open(os.path.join(OUT, name + '.bin'), 'wb') as fh:
            np.array([len(uniq), len(idx)], np.int32).tofile(fh)
            verts.tofile(fh); cols.tofile(fh); idx.tofile(fh)
        stats.append((name, n * 2))
print('chunks', len(stats), 'tris', sum(s[1] for s in stats), 'max chunk', max(s[1] for s in stats))
