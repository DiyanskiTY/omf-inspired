"""Vex's face: one sculpted surface, with eyes, brows and mouth lying on it. For the 3D figure.

Everything is in the frame of her head: x to her right, y ahead, z up, metres.
"""

import functools

import hulls
from rig import np, nz, v

# from the top of the head to under the chin: height, half the width, the front and the back of the head there
SHAPE = np.array([
    (0.095, 0.020, 0.030, -0.030), (0.080, 0.046, 0.062, -0.060), (0.055, 0.0610, 0.0815, -0.080), (0.030, 0.0655, 0.0865, -0.085),
    (0.005, 0.0650, 0.0845, -0.085), (-0.020, 0.0610, 0.0835, -0.070), (-0.040, 0.0530, 0.0825, -0.045), (-0.056, 0.0405, 0.0810, -0.008),
    (-0.069, 0.0262, 0.0780, 0.020), (-0.079, 0.0150, 0.0725, 0.036), (-0.0865, 0.0045, 0.0590, 0.048),
])  # fmt: skip
BOXY = 0.86  # below 1 the front of the face is flatter than a circle


def curve(x, xs, ys):
    """Through all points without bulging past any of them."""
    order = np.argsort(xs)
    xs, ys = np.asarray(xs, float)[order], np.asarray(ys, float)[order]
    d = np.diff(ys) / np.diff(xs)
    m = np.concatenate([[d[0]], np.where(d[1:] * d[:-1] > 0, 2 * d[1:] * d[:-1] / np.where(d[1:] + d[:-1] == 0, 1, d[1:] + d[:-1]), 0), [d[-1]]])
    i = np.clip(np.searchsorted(xs, x) - 1, 0, len(xs) - 2)
    h, t = xs[i + 1] - xs[i], np.clip((x - xs[i]) / (xs[i + 1] - xs[i]), 0, 1)
    return ys[i] * (1 + 2 * t) * (1 - t) ** 2 + m[i] * h * t * (1 - t) ** 2 + ys[i + 1] * t * t * (3 - 2 * t) + m[i + 1] * h * t * t * (t - 1)


class Face:
    def __init__(self, look):
        self.look = look
        self.skin = SHAPE * 1.0
        narrow = look["jaw"]
        self.skin[:, 1] *= 1 + (narrow - 1) * np.clip((-0.010 - self.skin[:, 0]) / 0.040, 0, 1)
        self.parts = {}
        self.known = {}  # height -> outline of the head there and size of the nose

    def bumps(self, x, z, soft=1.0):
        """How far the features stand out from the plain shape of the head. `soft` below 1 calms them, the nose least."""
        k, x = self.look, abs(x)
        hill = lambda x0, z0, wide, high: np.exp(-(((x - x0) / wide) ** 2) / 2 - ((z - z0) / high) ** 2 / 2)
        *_, nose, wide = self.ring(z)
        out = -0.0055 * hill(0.031, 0.006, 0.014, 0.011)  # eye sockets
        out += 0.0018 * hill(0.030, 0.028, 0.022, 0.008)  # brow
        out += k["cheek"] * hill(0.043, -0.018, 0.013, 0.011) - k["hollow"] * hill(0.040, -0.046, 0.012, 0.012)
        out += 0.0030 * hill(0, -0.052, 0.015, 0.011)  # round the mouth
        out += k["lips"] * (hill(0, -0.0485, 0.0090, 0.0030) + 1.15 * hill(0, -0.0570, 0.0085, 0.0034))
        out -= 0.0022 * hill(0, -0.0655, 0.012, 0.0035)
        out += 0.0016 * hill(0, -0.0740, 0.0085, 0.0065)  # chin
        return nose * np.exp(-((x / wide) ** 2) / 2) * soft + out * soft**2

    def ring(self, z):
        if z not in self.known:
            nose = curve(z, (0.030, 0.018, 0.004, -0.012, -0.0225, -0.0285, -0.0345, -0.045), (0, 0.0016, 0.0042, 0.0095, 0.0150, 0.0095, 0.0010, 0))
            wide = curve(z, (0.020, -0.008, -0.024, -0.034), (0.0058, 0.0046, 0.0060, 0.0068))
            self.known[z] = (*(curve(z, self.skin[:, 0], self.skin[:, i]) for i in (1, 2, 3)), nose * self.look["nose"], wide)
        return self.known[z]

    def around(self, u, z, soft=1.0):
        """The point at angle `u` (0 is straight ahead) and height `z`."""
        w, f, b, *_ = self.ring(z)
        middle, s, c = (f + b) / 2, np.sin(u), np.cos(u)
        x = w * np.sign(s) * abs(s) ** BOXY
        y = middle + (f - b) / 2 * np.sign(c) * abs(c) ** BOXY
        return v(x, y + self.bumps(x, z, soft) * np.clip(c * 2.5, 0, 1), z)

    def at(self, x, z, out=0.0):
        """The point of the face that lies at x and z seen from the front, `out` metres in front of the skin."""
        w, *_ = self.ring(z)
        return self.off(np.arcsin(np.clip(abs(x) / w, 0, 1) ** (1 / BOXY)) * np.sign(x), z, out)

    def off(self, u, z, out):
        n = self.straight(u, z, 0.6)
        return self.around(u, z) + n * out

    def straight(self, u, z, soft):
        """Which way the skin looks. `soft` below 1 calms the features, so the flat tones stay in clean shapes."""
        e, d = 0.03, 0.0015
        n = np.cross(self.around(u, z + d, soft) - self.around(u, z - d, soft), self.around(u + e, z, soft) - self.around(u - e, z, soft))
        n = nz(n)
        return n if n @ (self.around(u, z) - v(0, 0.01, -0.01)) > 0 else -n

    def add(self, m, P, N, T):
        """Triangles of one material; all of a material end up in one part."""
        P, N, T = np.array(P), np.array(N), np.array(T)
        back = np.einsum("ij,ij->i", np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), N[T].sum(1)) < 0
        T[back] = T[back][:, ::-1]
        have = self.parts.setdefault(m, [np.zeros((0, 3)), np.zeros((0, 3)), np.zeros((0, 3), int)])
        have[2] = np.concatenate([have[2], T + len(have[0])])
        have[0], have[1] = np.concatenate([have[0], P]), np.concatenate([have[1], N])

    def grid(self, m, rows, look=None):
        """A surface through rows of points. `look`: one direction for all of it, so it gets one flat tone."""
        P = [p for row in rows for p, _ in row]
        N = [n if look is None else look for row in rows for _, n in row]
        c = len(rows[0])
        self.add(m, P, N, [t for i in range(len(rows) - 1) for j in range(c - 1) for a in (i * c + j,) for t in ((a, a + 1, a + c + 1), (a, a + c + 1, a + c))])

    def band(self, m, low, high, out, look=None, rows=2):
        """Between two lines of (x, z), one below the other."""
        on = lambda x, z: (self.at(x, z, out), nz(v(x * 6, 1, 0.1)))
        self.grid(m, [[on(*(np.array(a) * (1 - k) + np.array(b) * k)) for a, b in zip(low, high)] for k in np.linspace(0, 1, rows)], None if look is None else nz(v(*look)))

    def patch(self, m, middle, edge, out, look=(0, 1, 0.3)):
        """A shape round `middle`."""
        middle, edge = np.array(middle), [np.array(e) for e in edge]
        self.grid(m, [[(self.at(*(middle + (e - middle) * k), out), None) for e in [*edge, edge[0]]] for k in (0.02, 0.5, 1.0)], nz(v(*look)))

    def head(self):
        """The skin itself."""
        us = np.radians(np.concatenate([np.arange(-27, 28, 3), np.arange(35, 92, 8), [110, 140, 180, 220, 250], np.arange(-91, -30, 8)]))
        zs = np.concatenate([[0.092, 0.080, 0.066, 0.052, 0.042], np.arange(0.034, -0.0850, -0.0035), [-0.0865]])
        full = [[(self.around(u, z), self.straight(u, z, 0.32)) for u in [*us, us[0]]] for z in zs]
        self.grid("skin", full)
        under = np.mean([p for p, _ in full[-1]], 0)
        self.grid("skin", [full[-1], [(under, v(0, 0, -1))] * len(full[-1])])


def eyes(f):
    k = f.look
    (xi, zi), (xo, zo), up, low = k["inner"], k["outer"], k["up"], k["low"]
    s = np.linspace(0, 1, 13)
    base = lambda s: (xi + (xo - xi) * s, zi + (zo - zi) * s)
    lid = lambda s: up * np.sin(np.pi * np.clip(s, 0, 1) ** 0.85) ** 0.80
    bag = lambda s: low * np.sin(np.pi * np.clip(s, 0, 1) ** 1.20) ** 0.85
    r = k["iris"]
    for sg in (1, -1):
        side = lambda pts, sg=sg: [(sg * x, z) for x, z in pts]
        top = [(base(a)[0], base(a)[1] + lid(a)) for a in s]
        bottom = [(base(a)[0], base(a)[1] - bag(a)) for a in s]
        f.band("pearl", side(bottom), side(top), 0.0010, (0, 1, 0.6), rows=4)
        f.band("white", side([(x, z - 0.0020 * np.sin(np.pi * a)) for (x, z), a in zip(top, s)]), side(top), 0.0012, (0.2, 0.5, -0.8))  # the lid's shadow
        # the iris is cut off by both lids, so she looks calm and never startled
        cx, cz = base(0.5)[0], base(0.5)[1] + (up - low) * 0.5 + 0.0004

        def inside(rx, rz, dx=0.0, dz=0.0, gap=0.0):
            out = []
            for a in np.arange(20) * np.pi / 10:
                x, z = cx + dx + np.cos(a) * rx, cz + dz + np.sin(a) * rz
                t = np.clip((x - xi) / (xo - xi), 0, 1)
                out.append((x, np.clip(z, base(t)[1] - bag(t) + gap, base(t)[1] + lid(t) - gap)))
            return out

        f.patch("lash", (sg * cx, cz), side(inside(r, r * 1.08)), 0.0015)
        f.patch("eye", (sg * cx, cz), side(inside(r * 0.86, r * 0.94)), 0.0020)
        f.patch("glow", (sg * cx, cz - r * 0.45), side(inside(r * 0.62, r * 0.42, dz=-r * 0.45)), 0.0025, (0, 1, 0.9))
        f.patch("lash", (sg * cx, cz), side(inside(r * 0.40, r * 0.48)), 0.0030)
        f.patch("pearl", (cx * sg - r * 0.36, cz + r * 0.38), [(cx * sg - r * 0.36 + np.cos(a) * r * 0.21, cz + r * 0.38 + np.sin(a) * r * 0.23) for a in np.arange(8) * np.pi / 4], 0.0036, (-0.5, 0.7, 0.8))
        # lashes: a line that grows outwards into a point, a thin one below, and the fold of the lid
        wing, thick = k["wing"], k["liner"]
        line, over = [], []
        for a in np.linspace(0, 1 + wing, 16):
            x, z = base(a)
            past = max(0.0, a - 1)
            line.append((x, z + lid(a) - 0.0006 + past * k["lift"]))
            over.append((x, z + lid(a) + past * k["lift"] + (0.0008 + thick * min(a, 1) ** 0.8) * (1 - past / wing if past else 1)))
        f.band("lash", side(line), side(over), 0.0040, (0, 1, -0.2))
        f.band("lash", side([(x, z - 0.0011 * min(1, a * 1.4)) for (x, z), a in zip(bottom, s)]), side(bottom), 0.0022, (0, 1, -0.2))
        fold = [(a, *base(a)) for a in np.linspace(0.12, 1.0, 9)]
        rise = k["fold"]
        f.band("lip", side([(x, z + lid(a) * 0.96 + rise) for a, x, z in fold]), side([(x, z + lid(a) * 0.96 + rise + 0.0011) for a, x, z in fold]), 0.0012, (0, 1, 0.0))
        f.band(k["shadow"], side([(x, z + lid(a) * 0.9) for a, x, z in fold]), side([(x, z + lid(a) * 0.96 + rise) for a, x, z in fold]), 0.0008, (0, 1, 0.2))
        brow = k["brow"]
        f.band("lash", side([(x, z - t / 2) for x, z, t in brow]), side([(x, z + t / 2) for x, z, t in brow]), 0.0012, (0, 1, 0.1))


def mouth(f):
    k = f.look
    wide, high, low, lift = k["mouth"]
    xs, z0 = np.linspace(-1, 1, 15), -0.0528
    line = [(x * wide, z0 + lift * x * x) for x in xs]
    bow = lambda x: high * (1 - abs(x) ** 1.7) * (1 - 0.22 * np.exp(-((x / 0.20) ** 2)))
    f.band("lip", line, [(x * wide, z + bow(x)) for x, (_, z) in zip(xs, line)], 0.0010, (0, 1, -0.55), rows=3)
    f.band("lip", [(x * wide * 0.96, z - low * (1 - abs(x) ** 2.3)) for x, (_, z) in zip(xs, line)], line, 0.0010, (-0.1, 0.9, 0.12), rows=3)
    f.band("lash", [(x, z - 0.0005) for x, z in line], [(x, z + 0.0005) for x, z in line], 0.0018, (0, 1, -0.4))
    for sg in (1, -1):  # nostrils
        f.patch("lip", (sg * 0.0048, -0.0312), [(sg * (0.0048 + np.cos(a) * 0.0021), -0.0312 + np.sin(a) * 0.0009) for a in np.arange(8) * np.pi / 4], 0.0009, (0, 0.6, -0.9))


# Grown up and dangerous: narrow eyes drawn out to a point, high cheekbones, full lips.
LOOK = dict(
    jaw=0.98, nose=1.0, cheek=0.0042, hollow=0.0012, lips=0.0034, mouth=(0.0162, 0.0054, 0.0072, 0.0010),
    inner=(0.0145, -0.0030), outer=(0.0510, 0.0075), up=0.0098, low=0.0054, iris=0.0082, wing=0.30, liner=0.0036, lift=0.045, fold=0.0042, shadow="sash",
    brow=[(0.0125, 0.0215, 0.0030), (0.0230, 0.0265, 0.0034), (0.0370, 0.0335, 0.0030), (0.0480, 0.0345, 0.0020), (0.0590, 0.0295, 0.0006)],
)  # fmt: skip


@functools.lru_cache(None)
def shapes():
    """Every part of the face once, as (material, middle, half size, number of its shape)."""
    f = Face(LOOK)
    f.head()
    eyes(f)
    mouth(f)
    out = []
    for m, (P, N, T) in f.parts.items():
        lo, hi = P.min(0), P.max(0)
        out.append((m, (lo + hi) / 2, np.maximum((hi - lo) / 2, 1e-3), hulls.sculpted(P - (lo + hi) / 2, N, T)))
    return out


def face(F, J):
    for m, middle, half, shape in shapes():
        F.grp()
        F.box(m, J["head"] + J["Rh"] @ middle, J["Rh"], half)
        F.p[-1]["type"], F.p[-1]["r"] = hulls.HULL, shape
