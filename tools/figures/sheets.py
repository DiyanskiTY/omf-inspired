"""Cloth as one piece: a sheet over several strips of bones, or a ribbon along one. Coat and scarf of a figure.

A sheet is a dict in `Fig.sheets`:
  cols    its columns: (solids of a strip, sideways shift along the strip, how much of the strip it covers)
  mat     outside, `inside` the other side
  out     which way the outside looks, or [a point it looks away from]
  notch   how deep the hem is torn between two columns
"""

import numpy as np

THICK = 0.006  # metres to each side
FINE = 2  # steps between two columns, and between two bones


def sheet(s, parts, bone_of, materials, colours):
    """Points, normals, UV, UV2, colours, four bones and weights for each point, triangles."""
    cols = s["cols"]
    seg = len(cols[0][0])
    knot = lambda strip, j: parts[strip[j]]["a"] if j < seg else parts[strip[-1]]["b"]
    X = np.array([[knot(strip, j) + shift(j / seg) for j in range(seg + 1)] for strip, shift, _ in cols], float)
    B = np.array([[bone_of(strip[min(j, seg - 1)], j == seg) for j in range(seg + 1)] for strip, *_ in cols])

    across, down = (len(cols) - 1) * FINE + 1, seg * FINE + 1
    P, J, W, UV = [], [], [], []
    for n in range(across):
        i = min(n // FINE, len(cols) - 2)
        a = n / FINE - i
        torn = s["notch"] * (1 + 0.5 * np.sin(n * 5.1)) if 0 < a < 1 else 0
        length = (cols[i][2] * (1 - a) + cols[i + 1][2] * a - torn) * seg
        for r in range(down):
            j = min(int(r / (down - 1) * length), seg - 1)
            b = r / (down - 1) * length - j
            near = [(i, j, (1 - a) * (1 - b)), (i + 1, j, a * (1 - b)), (i, j + 1, (1 - a) * b), (i + 1, j + 1, a * b)]
            P.append(sum(X[x, y] * w for x, y, w in near))
            J.append([B[x, y] for x, y, _ in near])
            W.append([w for *_, w in near])
            UV.append((n / (across - 1) * 2 - 1, 1 - r / (down - 1) * 2))
    P = np.array(P)

    grid = P.reshape(across, down, 3)
    N = np.cross(np.gradient(grid, axis=0), np.gradient(grid, axis=1)).reshape(-1, 3)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    looks = P - s["out"][0] if isinstance(s["out"], list) else np.tile(s["out"], (len(P), 1))
    if (N * looks).sum() < 0:
        N = -N
    at = np.arange(len(P)).reshape(across, down)
    square = np.stack([at[:-1, :-1], at[:-1, 1:], at[1:, 1:], at[1:, :-1]], -1).reshape(-1, 4)
    T = np.concatenate([square[:, [0, 1, 2]], square[:, [0, 2, 3]]])
    if (np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]) * N[T[:, 0]]).sum() < 0:
        T = T[:, ::-1]
    # the seam that joins both sides: down one edge, along the hem, up the other
    rim = np.concatenate([at[0], at[1:, -1], at[-1, -2::-1]])
    a, b, m = rim[:-1], rim[1:], len(P)
    seam = np.concatenate([np.stack([a, b, b + m], 1), np.stack([a, b + m, a + m], 1)])

    code = np.repeat([[materials.index(s["mat"]) * 8], [materials.index(s["inside"]) * 8]], m, 0)
    paint = lambda name, light: np.tile([*colours[materials.index(name)], light], (m, 1))
    return [
        np.concatenate([P + N * THICK, P - N * THICK]),
        np.concatenate([N, -N]),
        np.tile(UV, (2, 1)),
        np.concatenate([code, code * 0], 1),
        np.concatenate([paint(s["mat"], 1.0), paint(s["inside"], 0.55)]),
        np.tile(J, (2, 1)),
        np.tile(W, (2, 1)),
        np.concatenate([T, T[:, ::-1] + m, seam, seam[:, ::-1]]),
    ]
