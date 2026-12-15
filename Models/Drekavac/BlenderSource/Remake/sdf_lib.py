"""Small numpy signed-distance toolkit used to sculpt the Drekavac remake.

Every primitive works on an (N,3) float array of points and returns N distances.
Primitives are combined in order with smooth union / smooth subtraction, and each
one is only evaluated inside its own bounding box (padded by its blend radius),
so a creature made from several hundred parts stays fast enough in pure numpy.
"""
import numpy as np

F = np.float32


def _v(a):
    return np.asarray(a, dtype=np.float64)


def norm(a):
    a = _v(a)
    return a / np.linalg.norm(a)


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def frame_from(x_axis, y_axis):
    """Orthonormal 3x3 (columns x, y, z) from a main axis and a hint."""
    x = norm(x_axis)
    y = _v(y_axis) - x * np.dot(x, y_axis)
    y = y / np.linalg.norm(y)
    z = np.cross(x, y)
    return np.stack([x, y, z], axis=1)


class Prim:
    """op: 'add' (smooth union) or 'sub' (smooth subtraction) or 'inter'."""

    def __init__(self, op, k, lo, hi, fn, tag=None):
        self.op, self.k, self.fn, self.tag = op, k, fn, tag
        # The box must reach past where the shape can still change the clamped field
        # (blend radius k plus the 0.018 clamp band); a tighter box cuts the surface flat
        # where a soft blend pushes it outside the box.
        pad = k + 0.02
        self.lo = _v(lo) - pad
        self.hi = _v(hi) + pad


def round_cone(a, b, r1, r2, op='add', k=0.0, tag=None):
    a, b = _v(a), _v(b)
    ba = b - a
    l2 = float(np.dot(ba, ba))
    rr = r1 - r2
    a2 = l2 - rr * rr
    il2 = 1.0 / l2

    def fn(p):
        pa = p - a
        y = pa @ ba
        z = y - l2
        x = pa * l2 - y[:, None] * ba
        x2 = np.einsum('ij,ij->i', x, x)
        y2 = y * y * l2
        z2 = z * z * l2
        kk = np.sign(rr) * rr * rr * x2
        out = (np.sqrt(np.maximum(x2 * a2 * il2, 0)) + y * rr) * il2 - r1
        c2 = np.sign(y) * a2 * y2 < kk
        out = np.where(c2, np.sqrt(x2 + y2) * il2 - r1, out)
        c1 = np.sign(z) * a2 * z2 > kk
        out = np.where(c1, np.sqrt(x2 + z2) * il2 - r2, out)
        return out

    r = max(r1, r2)
    return Prim(op, k, np.minimum(a, b) - r, np.maximum(a, b) + r, fn, tag)


def sphere(c, r, op='add', k=0.0, tag=None):
    c = _v(c)
    return Prim(op, k, c - r, c + r, lambda p: np.linalg.norm(p - c, axis=1) - r, tag)


def ellipsoid(c, radii, rot=None, op='add', k=0.0, tag=None):
    c, radii = _v(c), _v(radii)
    rot = np.eye(3) if rot is None else _v(rot)

    def fn(p):
        q = (p - c) @ rot
        k0 = np.linalg.norm(q / radii, axis=1)
        k1 = np.linalg.norm(q / (radii * radii), axis=1)
        return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)

    ext = np.abs(rot) @ radii
    return Prim(op, k, c - ext, c + ext, fn, tag)


def chain(points, radii, op='add', k=0.0, tag=None, joint_k=None):
    """Round cones along a polyline; returns a list of prims."""
    out = []
    for i in range(len(points) - 1):
        out.append(round_cone(points[i], points[i + 1], radii[i], radii[i + 1], op,
                              k if i == 0 or joint_k is None else joint_k, tag))
    return out


def blade(root, tip, normal_hint, half_width, half_thick, cup, op='add', k=0.0, tag=None,
          tip_thick=0.0018, width_power=0.85, rim=0.35, folds=()):
    """A cupped, tapering cartilage blade (Drekavac ear).

    u: root->tip, n: blade normal (concave side faces +n), v: width.
    """
    root, tip = _v(root), _v(tip)
    L = float(np.linalg.norm(tip - root))
    u = (tip - root) / L
    n = _v(normal_hint) - u * np.dot(u, normal_hint)
    n /= np.linalg.norm(n)
    v = np.cross(n, u)

    def fn(p):
        q = p - root
        s = q @ u
        t = q @ v
        w = q @ n
        x = np.clip(s / L, 0.0, 1.0)
        # Leaf profile: rounded at the root, straight taper to a sharp tip.
        base = np.sqrt(np.clip(x / 0.16, 0.0, 1.0))
        hw = half_width * (0.55 + 0.45 * base) * (1.0 - x) ** width_power + 1e-4
        rel = np.clip(t / hw, -1.0, 1.0)
        # Cup: centre sinks back (along -n) so the +n face is concave.
        w2 = w + cup * (1.0 - x) * (1.0 - rel * rel)
        for (fx, fw, amp, width) in folds:
            w2 = w2 - amp * np.exp(-((x - fx) / width) ** 2) * np.exp(-((rel - fw) / 0.22) ** 2)
        th = (half_thick - tip_thick) * (1.0 - x) + tip_thick
        th = th * (1.0 + rim * rel ** 6)
        d2 = np.maximum(np.abs(t) - hw, np.maximum(-s, s - L))
        d3 = np.abs(w2) - th
        outside = np.sqrt(np.maximum(d2, 0) ** 2 + np.maximum(d3, 0) ** 2)
        return outside + np.minimum(np.maximum(d2, d3), 0.0)

    r = half_width + cup + half_thick
    lo = np.minimum(root, tip) - r
    hi = np.maximum(root, tip) + r
    return Prim(op, k, lo, hi, fn, tag)


def soft_band(d, band):
    """Exact distance up to the band, then a smooth roll-off to +-1.5 band. A hard clip
    here leaves a crease wherever a later soft blend meets the clipped field (ring lines
    round the limbs); this keeps the field smooth."""
    h = band
    a = np.abs(d)
    out = np.where(a <= h, a, h + 0.5 * h * np.tanh((a - h) / (0.5 * h)))
    return np.sign(d) * out


def evaluate(points, prims, band=0.05):
    """Evaluate the combined field at points (N,3)."""
    p = np.asarray(points, dtype=np.float64)
    d = np.full(len(p), band, dtype=np.float64)
    if len(p) == 0:
        return d
    plo, phi = p.min(0), p.max(0)
    for pr in prims:
        if np.any(pr.hi < plo) or np.any(pr.lo > phi):
            continue
        m = np.all((p >= pr.lo) & (p <= pr.hi), axis=1)
        if not m.any():
            continue
        idx = np.nonzero(m)[0]
        di = pr.fn(p[idx])
        if pr.op == 'add':
            d[idx] = smin(d[idx], di, pr.k)
        elif pr.op == 'sub':
            d[idx] = smax(d[idx], -di, pr.k)
        else:
            d[idx] = smax(d[idx], di, pr.k)
        d[idx] = soft_band(d[idx], band)
    return d


def evaluate_grid(origin, spacing, shape, prims, band=0.06):
    """Dense grid evaluation, each primitive only over its index sub-box."""
    origin = _v(origin)
    d = np.full(shape, band, dtype=np.float32)
    for pr in prims:
        i0 = np.maximum(np.floor((pr.lo - origin) / spacing).astype(int), 0)
        i1 = np.minimum(np.ceil((pr.hi - origin) / spacing).astype(int) + 1, shape)
        if np.any(i1 <= i0):
            continue
        axes = [origin[a] + spacing * np.arange(i0[a], i1[a]) for a in range(3)]
        g = np.stack(np.meshgrid(*axes, indexing='ij'), -1).reshape(-1, 3)
        di = pr.fn(g).reshape(tuple(i1 - i0))
        sl = tuple(slice(i0[a], i1[a]) for a in range(3))
        cur = d[sl].astype(np.float64)
        if pr.op == 'add':
            cur = smin(cur, di, pr.k)
        elif pr.op == 'sub':
            cur = smax(cur, -di, pr.k)
        else:
            cur = smax(cur, di, pr.k)
        d[sl] = soft_band(cur, band)
    return d


def custom(fn, lo, hi, op='add', k=0.0, tag=None):
    """Any distance function over a known bounding box."""
    return Prim(op, k, lo, hi, fn, tag)


def ear_shell(root, tip, up_hint, n_sign, upper, lower, cup, thick, tip_thick, op='add', k=0.0, tag=None,
              cup_power=1.4, cup_centre=0.0):
    """Leaf-shaped cupped ear whose upper and lower outlines follow measured 3D polylines.

    u runs root->tip, v points toward the upper edge, n = n_sign * (u x v) is the open
    (concave) side.  upper / lower are (M,3) points along each edge, root to tip.
    """
    root, tip = _v(root), _v(tip)
    L = float(np.linalg.norm(tip - root))
    u = (tip - root) / L
    v = _v(up_hint) - u * np.dot(u, up_hint)
    v /= np.linalg.norm(v)
    n = n_sign * np.cross(u, v)

    def prof(pts):
        pts = _v(pts) - root
        x = pts @ u / L
        t = pts @ v
        o = np.argsort(x)
        return np.concatenate([[-0.2], x[o], [1.0]]), np.concatenate([[t[o][0]], t[o], [0.0]])

    ux, ut = prof(upper)
    lx, lt = prof(lower)

    def surf_w(x, rel):
        c = cup * np.clip(1.0 - x, 0, 1) ** cup_power
        return -c * (1.0 - np.clip((rel - cup_centre) / (1 + abs(cup_centre)), -1, 1) ** 2)

    def fn(p):
        q = p - root
        s = q @ u
        t = q @ v
        w = q @ n
        x = s / L
        tu = np.interp(x, ux, ut)
        tl = np.interp(x, lx, lt)
        c = 0.5 * (tu + tl)
        hw = np.maximum(0.5 * (tu - tl), 1e-4)
        rel = np.clip((t - c) / hw, -1.0, 1.0)
        th = (thick - tip_thick) * np.clip(1.0 - x, 0, 1) + tip_thick
        d2 = np.maximum(np.abs(t - c) - hw, np.maximum(-s, s - L))
        d3 = (np.abs(w - surf_w(np.clip(x, 0, 1), rel)) - th) * 0.75
        outside = np.sqrt(np.maximum(d2, 0) ** 2 + np.maximum(d3, 0) ** 2)
        return outside + np.minimum(np.maximum(d2, d3), 0.0)

    def surface_point(x, rel, lift=0.0):
        """World point on the ear surface at length fraction x and width position rel (-1..1)."""
        tu = np.interp(x, ux, ut)
        tl = np.interp(x, lx, lt)
        c, hw = 0.5 * (tu + tl), 0.5 * (tu - tl)
        return root + u * (x * L) + v * (c + rel * hw) + n * (float(surf_w(np.array(x), np.array(rel))) + lift)

    allp = np.concatenate([_v(upper), _v(lower), [root, tip]])
    r = cup + thick + 0.01
    pr = Prim(op, k, allp.min(0) - r, allp.max(0) + r, fn, tag)
    pr.surface_point = surface_point
    pr.frame = (u, v, n, L)
    return pr


def wave_noise(p, freq, seed=0, octaves=6):
    """Cheap smooth 3D noise in [-1, 1] from random plane waves."""
    rng = np.random.default_rng(seed)
    out = np.zeros(len(p))
    for _ in range(octaves):
        d = rng.normal(size=3)
        d /= np.linalg.norm(d)
        out += np.sin(p @ d * freq * (0.7 + 0.6 * rng.random()) + rng.random() * 6.283)
    return out / np.sqrt(octaves)
