"""Hard, angular plates: the shape stretched round a few points, with a thin bevel on its edges.

A figure only stores the number of a shape (`know`); its triangles are in SHAPES.
"""

import itertools

import numpy as np

HULL = 3  # the type of such a solid, next to capsule 0, box 1 and ellipsoid 2
FLAT = 1e-5  # metres: corners this close to a face lie on it
SHAPES = []  # corners, normals, triangles, then the faces: their directions and distances
SCULPTED = set()  # numbers of the free shapes among them
_NUMBERS = {}


def know(points, bevel=0.004):
    """The number of the shape round these points. Asking again gives the same number."""
    key = (tuple(map(tuple, np.round(points, 7))), bevel)
    if key not in _NUMBERS:
        _NUMBERS[key] = len(SHAPES)
        SHAPES.append(_shape(np.array(key[0], float), bevel))
    return _NUMBERS[key]


def sculpted(P, N, T):
    """The number of a free shape given as corners, normals and triangles. Measured from outside it counts as its hull."""
    a = np.arange(48)
    up = 1 - (2 * a + 1) / 48
    n = np.stack([np.sqrt(1 - up**2) * np.cos(a * 2.39996), np.sqrt(1 - up**2) * np.sin(a * 2.39996), up], 1)
    SHAPES.append((np.array(P, float), np.array(N, float), np.array(T), n, (np.array(P, float) @ n.T).max(0)))
    SCULPTED.add(len(SHAPES) - 1)
    return len(SHAPES) - 1


def distance(shape, p):
    """How far points are outside of a shape (negative inside)."""
    *_, n, d = SHAPES[shape]
    return (p @ n.T - d).max(1)


def _faces(p):
    """Every flat side as (direction, distance, corners in order)."""
    middle, planes = p.mean(0), []
    for i, j, k in itertools.combinations(range(len(p)), 3):
        n = np.cross(p[j] - p[i], p[k] - p[i])
        size = np.linalg.norm(n)
        if size < 1e-9:
            continue
        n = n / size * (1 if n @ (p[i] - middle) > 0 else -1)
        d = n @ p[i]
        if (p @ n - d).max() < FLAT and not any(m @ n > 1 - 1e-6 and abs(e - d) < 2 * FLAT for m, e in planes):
            planes.append((n, d))
    out = []
    for n, d in planes:
        on = np.flatnonzero(np.abs(p @ n - d) < 1.5 * FLAT)
        c = p[on].mean(0)
        x = p[on[0]] - c
        y = np.cross(n, x)
        on = on[np.argsort(np.arctan2((p[on] - c) @ y, (p[on] - c) @ x))]
        # points in the middle of an edge are no corners
        corners = [b for a, b, e in zip(np.roll(on, 1), on, np.roll(on, -1)) if np.linalg.norm(np.cross(p[b] - p[a], p[e] - p[b])) > 1e-9]
        out.append((n, d, corners))
    return out


def _shape(p, bevel):
    faces = _faces(p)
    P, N, T, at = [], [], [], {}
    for f, (n, _, corners) in enumerate(faces):
        first = len(P)
        for i, b in enumerate(corners):
            u, w = p[corners[i - 1]] - p[b], p[corners[(i + 1) % len(corners)]] - p[b]
            long_u, long_w = np.linalg.norm(u), np.linalg.norm(w)
            u, w = u / long_u, w / long_w
            back = bevel / max(np.linalg.norm(np.cross(u, w)), 0.25)
            at[f, b] = len(P)
            P.append(p[b] + u * min(back, long_u * 0.3) + w * min(back, long_w * 0.3))
            N.append(n)
        T += [(first, first + i, first + i + 1) for i in range(1, len(corners) - 1)]
    edges = {(a, b): f for f, (*_, c) in enumerate(faces) for a, b in zip(c, c[1:] + c[:1])}
    for (a, b), f in edges.items():
        g = edges.get((b, a))
        if g is not None and f < g:
            T += [(at[f, b], at[f, a], at[g, a]), (at[f, b], at[g, a], at[g, b])]
    for b in range(len(p)):  # the small faces on the corners
        f = first = min((f for f in range(len(faces)) if (f, b) in at), default=None)
        ring = []
        while f is not None and len(ring) < len(faces):
            ring.append(at[f, b])
            corners = faces[f][2]
            f = edges.get((b, corners[corners.index(b) - 1]))
            if f == first:
                break
        T += [(ring[0], ring[i], ring[i + 1]) for i in range(1, len(ring) - 1)]
    P, N, T = np.array(P), np.array(N), np.array(T)
    turned = np.einsum("ij,ij->i", np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), N[T].sum(1)) < 0
    T[turned] = T[turned][:, ::-1]
    return P, N, T, np.array([n for n, *_ in faces]), np.array([d for _, d, _ in faces])
