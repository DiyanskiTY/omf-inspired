"""Vex's body: a slim fighting android in teal silk, with porcelain arms and shins, gold joints and long copper hair.

For the 3D figure. Built like Striker's (`plate` and Fig.sheets, see striker_look.py); the face is in vex_face.py, how she
moves in vex_moves.py. `vex` in rig.py is the older body, which only the 2D sprites still use.
"""

import vex_face
from rig import HIDDEN, STRAND, Fig, body, frame, np, nz, rotv, v, whole
from striker_look import SEG, both, plate, ring

NECK = 0.114  # metres from her neck to the middle of her head; set low, a longer one looks stiff
BLADES = (("R", "blade"), ("L", "left_blade"))  # one in each forearm; only the stab needs both
BLADE = 4  # pieces an arm blade slides out in
PIECE = 0.165  # metres each of them comes out further than the one before


def _bend(J, s, a, b, pole):
    """The way a knee or an elbow points, seen from the line between both ends of the limb. Steady in every pose."""
    line = nz(J[s + b] - J[s + a])
    way = v(*pole)
    return nz(way - line * (way @ line))


def limbs(q, J, s):
    """How each part of an arm and a leg is turned. All of it follows the knee and the elbow, so no kick and no
    stretched arm can flip a plate over. In an arm y is the outside, z points back to the shoulder. `Rw`, `Lw`: how many
    degrees everything below the elbow is turned on its own axis; at 90 the inside of the fist faces the sky."""
    sg, Rc, Rp = 1 if s == "R" else -1, J["Rc"], J["Rp"]
    P, K, A, S, E, H = (J[s + n] for n in "PKASEH")
    knee = _bend(J, s, "P", "A", q.get(s + "K", (0.25 * sg, 1, 0.1)))
    elbow = _bend(J, s, "S", "H", q.get(s + "E", (0.6 * sg, -0.7, -0.6)))
    over = lambda way, front: frame(-way, nz(front - way * (front @ way)))
    outside = lambda way: frame(-way, nz(np.cross(elbow, way)) * sg)
    forearm = outside(nz(H - E))
    return dict(
        thigh=over(nz(K - P), knee),
        shin=over(nz(A - K), knee),
        hip=frame(nz(-(K - P) * 0.45 + Rp @ v(0, 0, 0.55)), Rp @ v(sg * 0.9, 0.2, 0)),
        shoulder=frame(nz((S - E) * 0.55 + Rc @ v(-sg * 0.35, 0, 0.75)), nz(Rc @ v(sg, 0, 0))),
        upper_arm=outside(nz(E - S)),
        forearm=forearm,
        wrist=forearm @ rotv((0, 0, 1), -sg * np.radians(q.get(s + "w", 0.0))),
    )


def carried(q, J):
    """Fingers that open (`Ro`, `Lo`: 0 a fist, 1 a flat hand) and the pieces of the arm blades (`blade` the right one,
    `left_blade` the other: 0 in, 1 out). `flat`: degrees the blades are turned on their own axis."""
    out = {}
    for s in "RL":
        T, opened = limbs(q, J, s)["wrist"], q.get(s + "o", 0.0)
        first = T @ rotv((1, 0, 0), -(0.12 + (1 - opened) * 1.30))
        knuckles = J[s + "H"] + T @ v(0, 0.010, -0.074)
        out["fingers." + s] = ("wrist." + s, first, knuckles)
        out["tips." + s] = ("fingers." + s, first @ rotv((1, 0, 0), -(0.15 + (1 - opened) * 1.55)), knuckles + first @ v(0, 0, -0.050))
    for s, blade in BLADES:
        T, slid = limbs(q, J, s)["wrist"], q.get(blade, 0.0)
        flat = T @ rotv((0, 0, 1), np.radians(q.get("flat", 0.0)))
        for i in range(BLADE):
            out["%s.%d" % (blade, i)] = ("wrist." + s, flat, (J[s + "E"] + J[s + "H"]) / 2 + T @ v(0, 0.036 * min(1.0, slid * 3), 0.050 - slid * (0.130 + PIECE * i)))
    return out


def disc(F, m, o, R, r, near, far, n=8, x=0.0, z=0.0, bevel=0.003):
    """A round plate that looks along y, from `near` to `far`."""
    plate(F, m, o, R, [(x + np.cos(a) * r, y, z + np.sin(a) * r) for y in (near, far) for a in np.arange(n) * 2 * np.pi / n + np.pi / n], bevel=bevel)


# ---- body
def trunk(F, J):
    """The slim, strong body under everything, in a suit up to the chin."""
    m = "suit"
    Rc, Rp, w = J["Rc"], J["Rp"], J["waist"]
    c, p = lambda *a: w + Rc @ v(*a), lambda *a: J["pel"] + Rp @ v(*a)
    F.grp()
    F.ell(m, p(0, 0.004, 0.004), Rp, (0.122, 0.086, 0.086), k=0.05)
    for sg in (1, -1):
        F.ell(m, p(0.050 * sg, -0.020, -0.030), Rp, (0.062, 0.062, 0.066), k=0.04)
    F.cap(m, p(0, 0, 0.02), c(0, 0, 0.065), 0.082, 0.060, k=0.05)
    F.cap(m, c(0, 0, 0.065), c(0, 0.004, 0.25), 0.060, 0.088, k=0.05)
    F.cap(m, c(-0.092, -0.004, 0.350), c(0.092, -0.004, 0.350), 0.060, 0.060, k=0.05)
    for sg in (1, -1):
        F.ell(m, c(0.046 * sg, 0.050, 0.284), Rc, (0.053, 0.040, 0.054), k=0.045)
    F.cap(m, c(0, -0.004, 0.37), J["neck"] + J["Rh"] @ v(0, 0.010, 0.070), 0.038, 0.031, k=0.03)
    plate(F, "gold", J["neck"], J["Rh"], ring(9, 0.036, 0.037, 0.052, 0.010) + ring(9, 0.037, 0.038, 0.040, 0.009), bevel=0.0015)


def spine(F, J):
    """Vertebrae down the middle of the back: from behind, the hair parts over them when she moves."""
    Rc, w = J["Rc"], J["waist"]
    for i in range(7):
        z = 0.030 + i * 0.050
        y = -0.058 - 0.030 * np.sin(np.clip((z - 0.03) / 0.30, 0, 1) * np.pi * 0.62)
        plate(F, "gold", w, Rc, [*both((0.020, y, z + 0.016), (0.015, y, z - 0.016)), (0, y - 0.018, z + 0.010), (0, y - 0.014, z - 0.020), (0, y + 0.02, z)], bevel=0.002)
        if i in (4, 5, 6):
            plate(F, "glow", w, Rc, [*both((0.005, y - 0.014, z + 0.008), (0.005, y - 0.012, z - 0.012)), (0, y - 0.022, z + 0.006), (0, y - 0.018, z - 0.014)], bevel=0.0008)


def shoulder(F, J, q, s):
    S, T = J[s + "S"], limbs(q, J, s)["shoulder"]
    F.grp()
    F.ell("frame", S, np.eye(3), (0.046, 0.046, 0.046))
    plate(F, "white", S, T, [p for r, h in ((0.052, -0.006), (0.047, 0.024), (0.024, 0.044)) for p in ring(9, r, r * 0.88, h, 0.008)], bevel=0.004)
    plate(F, "gold", S, T, ring(9, 0.054, 0.048, -0.006, 0.008) + ring(9, 0.051, 0.045, -0.015, 0.008), bevel=0.0015)


def flower(F, o, T, y, z, size):
    """Our own small ornament: a long petal down, two short ones out, and a gold bead. Painted on the outside of an arm."""
    leaf = lambda pts: plate(F, "plate", o, T, [(x, y + deep, z + h) for x, h in pts for deep in (0.0, 0.004)], bevel=0.0004)
    leaf([(0, 0.010 * size), (0.005 * size, -0.012 * size), (0, -0.046 * size), (-0.005 * size, -0.012 * size)])
    for sg in (1, -1):
        leaf([(0.003 * sg * size, 0.012 * size), (0.018 * sg * size, 0.020 * size), (0.014 * sg * size, 0.034 * size), (0.004 * sg * size, 0.022 * size)])
    disc(F, "gold", o, T, 0.0055 * size, y, y + 0.006, n=6, z=z + 0.016 * size, bevel=0.0005)


def arm(F, J, q, s):
    """Porcelain over gold: a slim shell above and below the elbow, gold wherever something bends."""
    sg = 1 if s == "R" else -1
    S, E, H = J[s + "S"], J[s + "E"], J[s + "H"]
    turned = limbs(q, J, s)
    U, T, d = turned["upper_arm"], turned["forearm"], nz(H - E)
    W = turned["wrist"]
    F.grp()
    F.cap("gold", S, E, 0.030, 0.024, k=0.01)
    F.cap("gold", E, H, 0.024, 0.021, k=0.01)
    o = (S + E) / 2
    plate(F, "white", o, U, ring(8, 0.038, 0.037, 0.105) + ring(8, 0.045, 0.043, 0.040) + ring(8, 0.033, 0.032, -0.098), det=3, dv=0.04)
    flower(F, o, U, 0.040, 0.012, 1.15)
    # elbow: gold rings round a dark ball, a hub on either side, and a white point, because elbows are one of her strikes
    F.grp()
    F.ell("frame", E, np.eye(3), (0.033, 0.033, 0.033))
    disc(F, "white", E, T, 0.028, 0.022, 0.038)
    disc(F, "gold", E, T, 0.014, 0.034, 0.043)
    disc(F, "gold", E, T, 0.026, -0.036, -0.022)
    point = _bend(J, s, "S", "H", q.get(s + "E", (0.6 * sg, -0.7, -0.6)))
    point = nz(point - d * (point @ d))
    plate(F, "white", E, np.stack([nz(np.cross(point, d)), point, d], 1), [*both((0.022, 0.018, 0.034), (0.024, 0.018, -0.014)), (0, 0.052, -0.012), (0, 0.032, 0.052), (0, 0.024, -0.030), (0, 0, 0)])
    # forearm: a long shell, a second narrow one along it, and a slot of gold between them
    o = (E + H) / 2
    plate(F, "white", o, W, ring(9, 0.036, 0.036, 0.098, 0.002) + ring(9, 0.047, 0.045, 0.048, 0.002) + ring(9, 0.029, 0.029, -0.094))
    plate(F, "gold", o, W, [(sg * x, y, z) for x, y, z in ((0.040, -0.016, 0.080), (0.050, -0.012, 0.040), (0.036, -0.010, -0.084), (0.040, 0.012, 0.080), (0.050, 0.012, 0.040), (0.036, 0.010, -0.084), (0.02, 0.0, 0.0))], bevel=0.002)  # fmt: skip
    plate(F, "white", o, W, [(sg * x, y, z) for x, y, z in ((0.046, -0.010, 0.066), (0.057, -0.007, 0.036), (0.041, -0.005, -0.070), (0.046, 0.006, 0.066), (0.057, 0.006, 0.036), (0.041, 0.005, -0.070), (0.03, 0.0, 0.0))], bevel=0.003)  # fmt: skip
    flower(F, o, W, 0.043, 0.030, 1.35)
    disc(F, "glow", o, W, 0.0075, 0.030, 0.036, n=6, z=-0.062, bevel=0.0005)
    hand(F, H, W, sg, q, J, s)


def hand(F, H, T, sg, q, J, s):
    """White plates over gold joints, four fingers and a thumb. The fingers open and close."""
    plate(F, "gold", H, T, ring(8, 0.029, 0.027, 0.010) + ring(8, 0.029, 0.027, -0.004), bevel=0.002)
    disc(F, "gold", H, T, 0.012, 0.020, 0.032, n=7, z=0.002)
    plate(F, "gold", H, T, [*both((0.026, 0.010, -0.004), (0.034, 0.010, -0.074), (0.024, -0.016, -0.006), (0.031, -0.016, -0.072))], bevel=0.005)
    plate(F, "white", H, T, [*both((0.025, 0.014, -0.012), (0.034, 0.013, -0.068), (0.022, 0.022, -0.014), (0.028, 0.026, -0.062)), (0, 0.030, -0.045), (0, 0.004, -0.04)], bevel=0.004)
    plate(F, "white", H, T, [*both((0.022, -0.012, -0.016), (0.029, -0.012, -0.064), (0.018, -0.021, -0.020), (0.024, -0.021, -0.060))], bevel=0.003)
    plate(F, "white", H, T, [(-sg * x, y, z) for x, y, z in ((0.020, -0.012, -0.014), (0.038, -0.004, -0.030), (0.036, -0.026, -0.036), (0.020, -0.026, -0.030), (0.040, -0.014, -0.050))], bevel=0.004)  # fmt: skip
    plate(F, "white", H, T, [(-sg * x, y, z) for x, y, z in ((0.036, -0.004, -0.044), (0.046, -0.012, -0.050), (0.034, -0.020, -0.050), (0.038, -0.016, -0.086), (0.044, -0.010, -0.080))], bevel=0.003)  # fmt: skip
    joints = carried(q, J)
    _, A, a = joints["fingers." + s]
    _, B, b = joints["tips." + s]
    for i, long in enumerate((0.94, 1.0, 0.97, 0.84)):  # from the thumb's side out
        x = -sg * (0.0265 - i * 0.0177)
        box = lambda w, near, far, y: [(x + e * w, h, z) for e in (-1, 1) for h in (-y, y) for z in (near, far)]
        disc(F, "gold", a, A @ rotv((0, 0, 1), np.pi / 2), 0.0095, -x - 0.007, -x + 0.007, n=6, bevel=0.001)
        plate(F, "white", a, A, box(0.0080, -0.006, -0.046 * long, 0.0085), bevel=0.0025)
        plate(F, "gold", b, B, box(0.0060, 0.006, -0.008, 0.0065), bevel=0.001)
        plate(F, "white", b, B, [*box(0.0074, -0.007, -0.030 * long, 0.0076), *box(0.0050, -0.02, -0.042 * long, 0.0050)], bevel=0.003)


def arm_blade(F, J, q, blade):
    """Hard light in four pieces, each sliding out of the one before. At 0 all of them are inside the forearm."""
    pieces = carried(q, J)
    for i in range(BLADE):
        _, T, at = pieces["%s.%d" % (blade, i)]
        wide, tip = 0.028 - 0.004 * i, i == BLADE - 1
        end = [(0, wide * 0.8, -0.070), (0, -wide * 0.8, -0.050), (0, 0.0, -0.140)] if tip else [(0, wide * 0.92, -0.100), (0, -wide * 0.92, -0.085)]
        plate(F, "energy", at, T, [(0, wide, 0.050), (0, -wide, 0.050), *both((0.006, 0.004, 0.050), (0.005, 0.002, -0.075)), *end], bevel=0.0015)


def ears(F, J):
    """Porcelain units where a person has ears."""
    Rh, o = J["Rh"], J["head"]
    for sg in (1, -1):
        plate(F, "white", o, Rh, [(0.066, 0.026, 0.006), (0.066, 0.012, -0.040), (0.080, 0.008, 0.020), (0.079, -0.012, -0.026), (0.066, -0.040, 0.020), (0.072, -0.066, 0.048)], side=sg, bevel=0.002)
        plate(F, "glow", o, Rh, [(0.079, 0.008, 0.006), (0.079, -0.008, -0.018), (0.086, -0.010, 0.010), (0.076, -0.022, 0.0)], side=sg, bevel=0.0008)


def above_floor(q, p, least):
    """The point, raised if it is under the floor with the whole figure turned as it is."""
    turn, shift = whole(q)
    under = least - (turn @ p + shift)[2]
    return p + turn.T @ v(0, 0, under) if under > 0 else p


def fall(q):
    """Which way hair and cloth hang, seen from the figure. In a somersault that isn't its own down."""
    return whole(q)[0].T @ v(0, 0, -1)


def hair(F, J, q, wind, t):
    """Long and loose, as the owner likes it: a fringe swept to one side, a lock by each cheek, the rest down to the hips.
    `fan` in a pose, 0 to 1: it flies out from the crown of her head instead of hanging, for a fall or lying on the floor."""
    down = fall(q)
    Rh, Rc = J["Rh"], J["Rc"]
    h = lambda *a: J["head"] + Rh @ v(*a)
    F.grp()
    F.ell("hair", h(0, -0.018, 0.036), Rh, (0.082, 0.096, 0.089), k=0.02)
    F.ell("hair", h(0, 0.022, 0.076), Rh, (0.069, 0.070, 0.041), k=0.02)
    F.ell("hair", h(0, -0.055, 0.0), Rh, (0.072, 0.058, 0.075), k=0.02)
    for x0, z0, x1, z1, r in ((0.026, 0.096, -0.056, 0.054, 0.024), (0.028, 0.096, -0.020, 0.050, 0.020), (0.034, 0.094, 0.028, 0.052, 0.020), (0.040, 0.090, 0.066, 0.036, 0.020)):
        F.cap("hair", h(x0, 0.062, z0), h(x1, 0.090 if abs(x1) < 0.05 else 0.066, z1), r, 0.007, k=0.008)
    for sg in (1, -1):
        a0, a1 = h(0.070 * sg, 0.040, 0.035), h(0.080 * sg, 0.050, -0.045)
        F.cap("hair", a0, a1, 0.022, 0.019, k=0.01)
        F.cap("hair", a1, above_floor(q, a1 + down * 0.19 + wind * 0.07 + Rc @ v(0.012 * sg, 0.015, 0), 0.03), 0.019, 0.005, k=0.01)
    strength = np.linalg.norm(wind[:2])
    push = nz(v(wind[0], wind[1], 0) + v(0, -1e-3, 0)) * max(0, strength - 0.42) * 2.0
    back, side = Rc @ v(0, -1, 0), Rc @ v(1, 0, 0)
    n, long, thick, fan = 7, q.get("hairlen", 0.84), 0.030, q.get("fan", 0.0)
    crown, up = Rh @ v(0, -0.15, 1), v(0, 0, max(0.0, float(wind[2])))
    width = lambda x: thick * (1 + 0.18 * np.sin(x * np.pi)) * (1 - max(0, x - 0.45) / 0.55 * 0.80)
    F.grp()
    for i, turn in enumerate(np.linspace(-98, 98, 9)):
        a = np.radians(turn)
        sx, cy = np.sin(a), np.cos(a)
        length = long * (1 - 0.10 * abs(turn) / 98 - 0.05 * (i % 2))
        p = h(sx * 0.066, -0.012 - cy * 0.070, 0.040)
        for j in range(n):
            k = (j + 1) / n
            u = (
                down * (1 - 0.35 * min(1, np.linalg.norm(push) * 0.4) * k)
                + back * (0.62 * (1 - k) ** 1.5 + 0.10)
                + side * sx * (0.34 * (1 - k) ** 2 + 0.02)
                + push * k**1.2 * 0.95
                + side * np.sin(t * 6.283 - k * 2.6 + i * 0.35) * 0.09 * k
                + back * np.cos(t * 6.283 - k * 2.2 + i * 0.6) * 0.06 * k
            )
            if fan:
                u = nz(u) * (1 - fan) + nz(crown + side * sx * 1.1 + up * k * 0.9) * fan
            e = above_floor(q, p + nz(u) * length / n, 0.05)
            F.cap("hair", p, e, width(j / n), width(k), k=0.009, n=np.cross(side, e - p), det=STRAND, dv=k)
            p = e


def flat(wind, out):
    """The wind on a strip whose outside is `out`: what blows it against her only presses it flat."""
    return wind - out * min(0.0, float(wind @ out)) * 0.85


def chain(F, q, root, way, length, side):
    """The bones a strip of cloth hangs on, not drawn themselves. `way(k)`: where it goes at `k` (0 to 1) of its length,
    `side`: which way it is wide. Its outside follows from both, so it doesn't twist when she turns over."""
    F.grp()
    p, first = np.asarray(root, float), len(F.p)
    for j in range(SEG):
        e = above_floor(q, p + nz(way((j + 1) / SEG)) * length / SEG, 0.03)
        F.cap("lining", p, e, 0.03, 0.03, fl=4, n=np.cross(side, e - p), det=HIDDEN)
        p = e
    return list(range(first, first + SEG))


def sash(F, J, q, wind, t):
    """A band round the waist, knotted on her left hip, with two ends that fly."""
    Rp, down = J["Rp"], fall(q)
    at = J["pel"] + Rp @ v(0, 0, 0.072)
    plate(F, "sash", at, Rp, ring(10, 0.106, 0.094, 0.022) + ring(10, 0.112, 0.099, -0.012) + ring(10, 0.106, 0.092, -0.028))
    n, side = Rp @ v(-1, 0, 0), Rp @ v(0, 1, 0)
    plate(F, "sash", at + Rp @ v(-0.110, 0.006, -0.004), frame(Rp @ v(0, 0, 1), n), [*both((0.028, 0.0, 0.020), (0.028, 0.0, -0.020)), (0, 0.030, 0.010), (0, 0.026, -0.016), (0, -0.02, 0)])
    air = flat(wind, n)
    for y, length, wide, phase in ((-0.012, 0.46, 0.030, 0.4), (0.022, 0.34, 0.026, 2.2)):
        way = lambda k, phase=phase: down * (1 + 0.1 * k) + Rp @ v(-0.24, 0, 0) * (1 - k) + air * k * 0.85 + n * np.sin(t * 6.283 - k * 2.6 + phase) * 0.18 * k
        bones = chain(F, q, at + Rp @ v(-0.122, y, -0.010), way, length, side)
        edge = lambda sg, wide=wide: lambda f: side * sg * wide * (0.7 + 0.5 * f)
        F.sheets.append(dict(cols=[(bones, edge(-1), 1.0), (bones, edge(1), 0.84)], mat="sash", inside="sash", out=n, notch=0.05))


def panel(F, J, q, wind, t, front, long, wide):
    """A long strip of silk from the belt, edged in gold: `front` 1 before her, -1 behind. A leg that lifts takes it along,
    unless the pose says `drape=0`: then the one behind her stays down, out of the way of a kick to the side."""
    Rp, down = J["Rp"], fall(q)
    out, side = Rp @ v(0, front, 0), Rp @ v(1, 0, 0)
    thighs = {sg: nz(J[s + "K"] - J[s + "P"]) for s, sg in (("R", 1), ("L", -1))}
    air = flat(wind, out)
    along_with_leg = 1 if front > 0 else q.get("drape", 1)

    def way(k, column):
        free = nz(down * (1 + 0.1 * k) + (out * 0.26 + side * column * wide) * (1 - 0.35 * k) + air * k * 0.95 + out * np.sin(t * 6.283 - k * 2.6 + 0.7 * column + front) * 0.14 * k)
        for sg, thigh in thighs.items():
            near = {sg: 0.85, 0: 0.72}.get(column, 0.55)
            under = np.clip(((thigh - free) @ out + 0.12) * 3, 0, 1) * near * np.interp(k, (0, 0.2, 0.65, 1), (0.6, 1, 1, 0.35)) * along_with_leg
            free = nz(free * (1 - under) + (thigh + out * 0.14) * under)
        return free

    root = lambda x: J["pel"] + Rp @ v(x, front * (0.092 - abs(x) * 0.35), 0.050)
    strips = [chain(F, q, root(c * wide * 0.72), lambda k, c=c: way(k, c), long * (1 - abs(c) * wide * 0.58), side * front) for c in (-1, 0, 1)]
    along = lambda sg, near, far: (strips[0 if sg < 0 else 2], lambda f: side * sg * wide * near + out * far, 0.92)
    still = lambda f: v(0, 0, 0)
    F.sheets.append(dict(cols=[along(-1, 0.22, 0), (strips[0], still, 0.94), (strips[1], still, 1.0), (strips[2], still, 0.94), along(1, 0.22, 0)], mat="coat", inside="lining", out=out, notch=0.0))
    for sg in (-1, 1):
        F.sheets.append(dict(cols=[along(sg, 0.20, 0.004), along(sg, 0.36, 0.004)], mat="gold", inside="gold", out=out, notch=0.0))


# ---- legs
def leg(F, J, q, s):
    """The leg under its armour. Returns the middle and the frame of the thigh, the knee, middle and frame of the shin."""
    P, K, A = J[s + "P"], J[s + "K"], J[s + "A"]
    R = limbs(q, J, s)
    F.grp()
    F.cap("suit", P, P + (K - P) * 0.40, 0.072, 0.062, k=0.03)
    F.cap("suit", P + (K - P) * 0.40, K, 0.062, 0.040, k=0.03)
    calf = K + (A - K) * 0.34 - R["shin"] @ v(0, 0.010, 0)
    F.cap("frame", K, calf, 0.040, 0.0315, k=0.03)
    F.cap("frame", calf, A, 0.0315, 0.025, k=0.03)
    return (P + K) / 2, R["thigh"], K, (K + A) / 2, R["shin"]


def shoe(F, J, s):
    """A narrow, pointed foot."""
    A = J[s + "A"]
    yaw, pitch = np.radians(J[s + "T"])
    T = rotv((0, 0, 1), yaw) @ rotv((1, 0, 0), pitch)
    plate(F, "white", A, T, [*both((0.026, -0.044, 0.030), (0.028, -0.054, -0.046), (0.030, 0.018, 0.026), (0.036, 0.052, -0.040), (0.037, 0.056, -0.074), (0.022, 0.112, -0.066), (0.021, 0.124, -0.080)), (0, 0.158, -0.080), (0, 0.040, 0.012), (0, 0.090, -0.046)])  # fmt: skip
    plate(F, "frame", A, T, [*both((0.026, -0.056, -0.044), (0.022, -0.052, -0.092), (0.026, -0.010, -0.074), (0.039, 0.054, -0.076), (0.036, 0.052, -0.092), (0.021, 0.124, -0.092)), (0, 0.155, -0.092), (0, 0.150, -0.080)])  # fmt: skip
    plate(F, "gold", A, T, [*both((0.012, -0.050, 0.020), (0.014, -0.058, -0.040)), (0, -0.060, 0.026), (0, -0.068, -0.042), (0, -0.03, -0.01)], bevel=0.002)


def porcelain_leg(F, J, q, s, K, o, T):
    """The same porcelain and gold as her arms, from the knee down."""
    plate(F, "gold", K, T, ring(9, 0.050, 0.050, 0.022) + ring(9, 0.050, 0.050, -0.012), bevel=0.003)
    plate(F, "white", K, T, [(0, 0.060, 0.072), (0, 0.078, 0.004), *both((0.034, 0.032, 0.040), (0.040, 0.014, 0.004), (0.024, 0.040, -0.030)), (0, 0.056, -0.046), (0, 0.01, 0.0)])
    plate(F, "white", o, T, ring(9, 0.044, 0.042, 0.150, 0.000) + ring(9, 0.057, 0.055, 0.080, -0.006) + ring(9, 0.031, 0.032, -0.130) + ring(9, 0.036, 0.036, -0.165))
    side = T @ rotv((0, 0, 1), np.radians(-90 if s == "R" else 90))
    disc(F, "gold", K, side, 0.020, 0.040, 0.054)
    flower(F, o, side, 0.052, 0.050, 1.7)
    plate(F, "gold", o, T, ring(9, 0.039, 0.039, -0.146) + ring(9, 0.039, 0.039, -0.156), bevel=0.002)


def tunic(F, J):
    """Sleeveless teal silk with a gold edge from the collar across the chest."""
    Rc, w = J["Rc"], J["waist"]
    F.grp()
    for sg in (1, -1):
        F.ell("coat", w + Rc @ v(0.048 * sg, 0.058, 0.282), Rc, (0.055, 0.040, 0.057), k=0.045)
        F.cap("coat", w + Rc @ v(0.070 * sg, 0.0, 0.250), w + Rc @ v(0.030 * sg, 0.0, 0.090), 0.050, 0.046, k=0.045)
        F.cap("coat", w + Rc @ v(0.055 * sg, 0.004, 0.360), w + Rc @ v(0.055 * sg, 0.004, 0.250), 0.066, 0.062, k=0.045)
    for sg in (1, -1):
        plate(F, "gold", w, Rc, [(0.020, 0.080, 0.410), (0.028, 0.078, 0.410), (0.104, 0.056, 0.330), (0.108, 0.048, 0.338), (0.064, 0.090, 0.350), (0.072, 0.086, 0.360), (0.06, 0.05, 0.36)], side=sg, bevel=0.001)  # fmt: skip
        plate(F, "white", w, Rc, [(0.030, -0.076, 0.400), (0.112, -0.050, 0.410), (0.120, -0.052, 0.360), (0.060, -0.092, 0.310), (0.026, -0.090, 0.340), (0.07, -0.03, 0.36)], side=sg, det=1, dv=0.70)
    plate(F, "gold", w, Rc, [*both((0.018, 0.076, 0.408)), (0, 0.080, 0.430), (0, 0.098, 0.380), (0, 0.092, 0.408), (0, 0.04, 0.4)], bevel=0.002)
    plate(F, "glow", w, Rc, [*both((0.008, 0.088, 0.406)), (0, 0.088, 0.420), (0, 0.094, 0.390), (0, 0.100, 0.406)], bevel=0.001)


def vex(q, t, pal):
    F, J = Fig(pal), body(dict(q, neck=NECK))
    wind = whole(q)[0].T @ v(*q.get("wind", (0, -0.45, -0.05)))
    trunk(F, J)
    spine(F, J)
    tunic(F, J)
    sash(F, J, q, wind, t)
    panel(F, J, q, wind, t, 1, 0.62, 0.080)
    panel(F, J, q, wind, t, -1, 0.74, 0.094)
    for s in "RL":
        a, A, K, o, T = leg(F, J, q, s)
        porcelain_leg(F, J, q, s, K, o, T)
        plate(F, "gold", a, A, ring(9, 0.066, 0.066, -0.040) + ring(9, 0.064, 0.064, -0.056), bevel=0.002)
        shoe(F, J, s)
        shoulder(F, J, q, s)
        arm(F, J, q, s)
    for _, blade in BLADES:
        arm_blade(F, J, q, blade)
    vex_face.face(F, J)
    ears(F, J)
    hair(F, J, q, wind, t)
    return F, J


# material: dark, middle, light, shine, glow. A plate's trim takes the material below it.
COLOURS = {
    "vA": [
        ("frame", "#0b0d12", "#252a32", "#56606c", 0.12, 0),
        ("suit", "#05090c", "#14262c", "#4f7a80", 0.75, 0),
        ("plate", "#07191d", "#1f6066", "#63b8b4", 0.30, 0),
        ("white", "#3b3a42", "#cdc8c0", "#ffffff", 0.35, 0),
        ("gold", "#3d2408", "#c48a2c", "#ffe08c", 0.60, 0),
        ("coat", "#07191d", "#1f6066", "#5cb0ae", 0.05, 0),
        ("lining", "#2b2a2e", "#a29d95", "#f4eee2", 0, 0),
        ("sash", "#2a120c", "#a2562a", "#e59a52", 0, 0),
        ("skin", "#9a6458", "#e6bca6", "#fff2e8", 0, 0),
        ("lip", "#6a2828", "#b4584e", "#cf7a6a", 0, 0),
        ("lash", "#140c10", "#2a1a1e", "#4a3034", 0, 0),
        ("hair", "#180809", "#6c2a1e", "#b85c3e", 0.16, 0),
        ("eye", "#7a3c08", "#d07a1c", "#f0a83c", 0, 1),
        ("glow", "#a05a14", "#f0a83c", "#fff0b8", 0, 1),
        ("energy", "#a05a14", "#ffc860", "#fffbe0", 0, 1),
        ("pearl", "#8f989c", "#d4dada", "#f8faf6", 0, 1),
    ],
    "vB": [
        ("frame", "#0e0d11", "#2a272e", "#5e5866", 0.12, 0),
        ("suit", "#0a060a", "#251821", "#7a5868", 0.75, 0),
        ("plate", "#1d0a12", "#6e2440", "#cc6280", 0.30, 0),
        ("white", "#24242b", "#77747e", "#c9c5cc", 0.35, 0),
        ("gold", "#2a1614", "#8a4f44", "#dca08c", 0.60, 0),
        ("coat", "#1d0a12", "#6e2440", "#c45c7a", 0.05, 0),
        ("lining", "#1b1b20", "#5a5862", "#b0acb2", 0, 0),
        ("sash", "#101318", "#343f52", "#7488a4", 0, 0),
        ("skin", "#54382f", "#b98e78", "#e8c6b0", 0, 0),
        ("lip", "#3a1618", "#7e3c3c", "#a86058", 0, 0),
        ("lash", "#100a0c", "#221618", "#40282c", 0, 0),
        ("hair", "#22222a", "#8a8892", "#e4e0e0", 0.14, 0),
        ("eye", "#6a1018", "#d8382e", "#ff6a5a", 0, 1),
        ("glow", "#8a1c24", "#f0504a", "#ffd8c0", 0, 1),
        ("energy", "#8a1c24", "#ff7a5a", "#fff0e0", 0, 1),
        ("pearl", "#7a7274", "#bcb2b2", "#ece2de", 0, 1),
    ],
}
