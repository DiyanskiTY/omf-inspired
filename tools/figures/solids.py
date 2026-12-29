"""Turns the solids of a figure (tools/sprites/rig.py) into triangles.

Every function returns points, normals and "details" in the solid's own frame.
A detail is the pair of local coordinates the painter uses for seams, bands and
trim: x across, z along, both -1..1.
"""

import hulls
import numpy as np

CAP, BOX, ELL = 0, 1, 2
AROUND = 12


def _grid(rows, cols, closed):
    """Triangles of a rows x cols grid of points, counter-clockwise from outside."""
    out = []
    for i in range(rows - 1):
        for j in range(cols if closed else cols - 1):
            a, b = i * cols + j, i * cols + (j + 1) % cols
            c, d = a + cols, b + cols
            out += [(a, b, d), (a, d, c)]
    return np.array(out)


def capsule(length, r1, r2, flat):
    """Along +z from 0 to `length`; `flat` squeezes it along y. Also says which
    end each point belongs to (0 or 1), for solids that span two bones."""
    p, n, end = [], [], []
    for z0, r, angles, e in ((0, r1, (-88, -50, -18, 0), 0), (length, r2, (0, 18, 50, 88), 1)):
        for lat in np.radians(angles):
            for k in range(AROUND):
                a = 2 * np.pi * k / AROUND
                u = np.array([np.cos(lat) * np.cos(a), np.cos(lat) * np.sin(a), np.sin(lat)])
                p.append(u * r * [1, 1 / flat, 1] + [0, 0, z0])
                n.append(u * [1, flat, 1])
                end.append(e)
    p, n = np.array(p), np.array(n)
    along = np.clip(p[:, 2] / max(length, 1e-6), 0, 1) * 2 - 1
    return p, _unit(n), np.stack([along * 0, along], 1), _grid(8, AROUND, True), np.array(end)


def ellipsoid(h):
    lats = np.radians(np.linspace(-88, 88, 9))
    u = np.array(
        [
            [np.cos(b) * np.cos(a), np.cos(b) * np.sin(a), np.sin(b)]
            for b in lats
            for a in 2 * np.pi * np.arange(14) / 14
        ]
    )
    return u * h, _unit(u / h), u[:, [0, 2]], _grid(9, 14, True), None


def box(h, r, taper):
    """Rounded box with half sizes `h`, edge radius `r`; x and y shrink towards +z by `taper`."""
    h = np.asarray(h, float)
    inner = h - r
    p, n, tris = [], [], []
    for axis in range(3):
        for sign in (1, -1):
            u, w = (axis + 1) % 3, (axis + 2) % 3
            steps = lambda i: np.concatenate([-inner[i] - r * np.array([1, 0.6, 0]), inner[i] + r * np.array([0, 0.6, 1])])
            start = len(p)
            for a in steps(u):
                for b in steps(w):
                    q = np.zeros(3)
                    q[axis], q[u], q[w] = sign * h[axis], a, b
                    c = np.clip(q, -inner, inner)
                    d = (q - c) / np.linalg.norm(q - c)
                    p.append(c + d * r)
                    n.append(d)
            t = _grid(6, 6, False) + start
            tris.append(t if sign < 0 else t[:, ::-1])
    p, n, tris = np.array(p), np.array(n), np.concatenate(tris)
    if taper:
        s = 1 - taper * np.clip(p[:, 2] / h[2], -1, 1)
        ds = -taper / h[2]
        x, y = p[:, 0], p[:, 1]
        n = np.stack([n[:, 0] / s, n[:, 1] / s, n[:, 2] - (x * n[:, 0] + y * n[:, 1]) * ds / s], 1)
        p = np.stack([x * s, y * s, p[:, 2]], 1)
    return p, _unit(n), (p / h)[:, [0, 2]], tris, None


def _unit(a):
    return a / (np.linalg.norm(a, axis=1, keepdims=True) + 1e-9)


def distance(q, p):
    """Signed distance from points to one solid, as in painter.c."""
    if q["type"] == CAP:
        a, b, n = (q[k].astype(float) for k in "abn")
        ba, pa = b - a, p - a
        t = np.clip(pa @ ba / max(ba @ ba, 1e-9), 0, 1)
        w = pa - ba * t[:, None]
        flat = max(q["fl"], 1)
        across = w @ n
        w = w + n * (across * (flat - 1))[:, None]
        length = np.linalg.norm(w, axis=1)
        steep = np.sqrt(1 + (flat**2 - 1) * (across * flat / np.maximum(length, 1e-6)) ** 2)
        return (length - (q["r1"] + (q["r2"] - q["r1"]) * t)) / steep
    local = (p - q["c"]) @ q["ax"].reshape(3, 3).T
    if q["type"] == hulls.HULL:
        return hulls.distance(int(q["r"]), local)
    if q["type"] == BOX:
        s = 1 - q["tp"] * np.clip(local[:, 2] / q["h"][2], -1, 1)
        local[:, :2] /= s[:, None]
        e = np.abs(local) - (q["h"] - q["r"])
        d = np.linalg.norm(np.maximum(e, 0), axis=1) + np.minimum(e.max(1), 0) - q["r"]
        return d * 0.8 * np.minimum(s, 1) if q["tp"] else d
    k0 = np.linalg.norm(local / q["h"], axis=1)
    k1 = np.linalg.norm(local / q["h"] ** 2, axis=1) + 1e-9
    return k0 * (k0 - 1) / k1


def lowest(q):
    """Height of a solid's lowest point."""
    if q["type"] == CAP:
        return min(q["a"][2] - q["r1"], q["b"][2] - q["r2"])
    down = q["ax"].reshape(3, 3)[:, 2]
    if q["type"] == hulls.HULL:
        return q["c"][2] + (hulls.SHAPES[int(q["r"])][0] @ down).min()
    if q["type"] == BOX:
        return q["c"][2] - np.abs(down * (q["h"] - q["r"])).sum() - q["r"]
    return q["c"][2] - np.linalg.norm(down * q["h"])


def melted(group, p):
    """Distance to a group of solids that melt into each other, as in painter.c."""
    g = distance(group[0], p)
    for q in group[1:]:
        d, k = distance(q, p), float(q["k"])
        h = np.clip(0.5 + 0.5 * (g - d) / k, 0, 1) if k > 0 else (d < g).astype(float)
        g = g * (1 - h) + d * h - k * h * (1 - h)
    return g


def _slope(group, p):
    e = 0.004
    return _unit(np.stack([melted(group, p + e * a) - melted(group, p - e * a) for a in np.eye(3)], 1))


def melt(group, p, n):
    """Moves points of a group's solids out onto the shared surface, where that is close."""
    if len(group) == 1:
        return p, n
    for _ in range(3):
        p = p + _slope(group, p) * np.clip(-melted(group, p), 0, 0.01)[:, None]
    near = np.abs(melted(group, p)) < 0.004
    return p, np.where(near[:, None], _slope(group, p), n)
