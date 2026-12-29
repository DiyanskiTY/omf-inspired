"""Striker's body: an assassin under a wide black hat, in a long pale coat, with a red scarf. For the 3D figure.

Hard, angular plates (`plate`) and cloth in one piece (`strip` and Fig.sheets). His joints and poses are those of
rig.py and striker_moves.py, so a change here never touches how he moves. `striker` in rig.py is the older body, which
only the 2D sprites still use.
"""

import hulls
from rig import COAT_OPENS, D, HIDDEN, LEGS_FACE, NECK, Fig, body, frame, np, nz, rotv, sheath, v

HAT = (0, 0, 0)  # how the hat sits: degrees tipped over his face, metres ahead, metres up
SHEATH = (-0.36, -1, -0.28)  # which way it points, seen from the hips: back and a little outwards, on top of the coat
MOUTH = (-0.17, 0.10, 0.08)  # and where it hangs on the belt: high, so the coat gets out below it
SEG = 5  # bones in a strip of cloth
# How the coat swings in the game, unlike other cloth (CLOTH and BODY in figure_fighter.gd): closer to where it is drawn,
# its first bone, which the sheath lies on, not at all, and it keeps further off the legs (radius of thigh and shin in metres).
SWING = {"cloth": {"pelvis": [7.0, 0.42, 0.03, 0.9, 1]}, "body": {"thigh": 0.10, "shin": 0.075}}
NECK_RING, BELT_RING = 8, 10
THIGH, SHIN, SOFT = 0.122, 0.097, 0.06  # metres the coat keeps from the middle of a leg, and over which that fades out beside it
SLIPS = 0.040  # metres from the middle of the sheath to the coat under it
ASIDE = 65  # degrees from the back: the front of the coat gives way to a leg sideways and back, never forward


def hat_seat(q, J):
    """Where the hat sits and how it is turned: worn aslant, lower over his left eye."""
    tipped, ahead, up = q.get("hat", HAT)
    Rh = J["Rh"]
    return J["head"] + Rh @ v(0, ahead, up), Rh @ rotv((1, 0, 0), -tipped * D) @ rotv((0, 1, 0), -9 * D) @ rotv((1, 0, 0), -1 * D)


def plate(F, m, o, R, pts, det=0, dv=0, bevel=0.004, side=1):
    """An angular plate round these points: x across, y ahead, z up in the frame R at `o`. `side` -1 mirrors it."""
    p = np.array(pts, float) * [side, 1, 1]
    lo, hi = p.min(0), p.max(0)
    F.grp()
    F.box(m, np.asarray(o) + R @ ((lo + hi) / 2), R, np.maximum((hi - lo) / 2, 1e-3), det=det, dv=dv)
    F.p[-1]["type"], F.p[-1]["r"] = hulls.HULL, hulls.know(p - (lo + hi) / 2, bevel)


def both(*pts):
    """These points and the same on the other side."""
    return [q for x, y, z in pts for q in ((x, y, z), (-x, y, z))]


def ring(n, rx, ry, z, y=0.0, turn=0.0):
    return [(np.cos(a) * rx, np.sin(a) * ry + y, z) for a in np.arange(n) * 2 * np.pi / n + turn]


def strip(F, root, way, n, length, wind, t, amp, phase, floor=0.03):
    """A chain of bones that cloth hangs on, not drawn itself. Returns its solids."""
    F.grp()
    p, d, first = np.asarray(root, float), nz(way), len(F.p)
    for j in range(SEG):
        k = (j + 1) / SEG
        sway = np.sin(t * 6.283 - k * 2.6 + phase) * amp * k
        e = p + nz(d * (1 - k * 0.35) + wind * k * 0.95 + v(0, 0, -0.42 * k)) * length / SEG + n * sway / SEG * 1.8
        e[2] = max(e[2], floor)
        F.cap("lining", p, e, 0.03, 0.03, fl=4, n=n, det=HIDDEN)
        p = e
    return list(range(first, first + SEG))


def frame_body(F, J):
    """The thin dark machine under the armour, with a waist like a wasp."""
    Rc, Rp, w = J["Rc"], J["Rp"], J["waist"]
    c = lambda *a: w + Rc @ v(*a)
    F.grp()
    F.cap("frame", J["pel"] + Rp @ v(0, 0, -0.02), c(0, -0.005, 0.08), 0.088, 0.068, k=0.05)
    F.cap("frame", c(0, -0.005, 0.08), c(0, 0, 0.24), 0.068, 0.10, k=0.05)
    F.cap("frame", c(-0.13, 0, 0.37), c(0.13, 0, 0.37), 0.072, k=0.05)
    F.cap("frame", c(0, -0.01, 0.36), J["neck"] + J["Rh"] @ v(0, 0.01, 0.06), 0.055, 0.045, k=0.03)


def chest(F, o, Rc):
    plate(F, "plate", o, Rc, [*both((0.09, 0.100, 0.40), (0.115, 0.085, 0.30), (0.065, 0.095, 0.17), (0.08, 0.03, 0.40), (0.06, 0.03, 0.17)), (0, 0.128, 0.36), (0, 0.118, 0.14)], det=2, dv=3)  # fmt: skip
    for i, z in enumerate((0.115, 0.075, 0.035)):
        x = 0.066 - i * 0.004
        plate(F, "steel", o, Rc, [*both((x, 0.045, z + 0.018), (x - 0.004, 0.045, z - 0.012)), (0, 0.088, z + 0.010), (0, 0.084, z - 0.014), (0, 0.03, z)])


def jacket(F, o, Rc):
    """The coat above the belt: a back, two fronts that leave the chest open, and a high collar."""
    x = 0.20  # half the width of the shoulders
    plate(F, "coat", o, Rc, [
        *both((x, -0.070, 0.425), (x, 0.0, 0.445), (0.195, -0.105, 0.33), (0.112, -0.095, 0.0), (0.120, 0.0, 0.0), (0.185, 0.02, 0.33), (0.07, -0.128, 0.36)),
        (0, -0.142, 0.27), (0, -0.108, 0.0), (0, -0.06, 0.46)], det=3, dv=0.035)  # fmt: skip
    back = len(F.p) - 1
    for sg in (1, -1):
        plate(F, "coat", o, Rc, [(x, 0.0, 0.440), (x - 0.005, 0.060, 0.40), (0.085, 0.085, 0.435), (0.087, 0.125, 0.33), (0.195, 0.055, 0.30), (0.118, 0.085, 0.0), (0.080, 0.112, 0.02), (0.125, 0.0, 0.0), (0.08, 0.135, 0.22)], side=sg)  # fmt: skip
        plate(F, "lining", o, Rc, [(0.088, 0.088, 0.445), (0.077, 0.135, 0.33), (0.075, 0.143, 0.21), (0.076, 0.118, 0.015), (0.115, 0.135, 0.345), (0.105, 0.138, 0.20), (0.09, 0.12, 0.02), (0.095, 0.08, 0.42)], side=sg)  # fmt: skip
        plate(F, "coat", o, Rc, [(0.095, 0.075, 0.43), (0.110, -0.06, 0.43), (0.135, 0.095, 0.509), (0.150, -0.055, 0.535), (0.120, 0.085, 0.43), (0.135, -0.06, 0.43), (0.148, 0.090, 0.504), (0.165, -0.060, 0.531)], side=sg)  # fmt: skip
    plate(F, "coat", o, Rc, [*both((0.115, -0.055, 0.42), (0.155, -0.065, 0.537), (0.12, -0.085, 0.42), (0.150, -0.085, 0.535)), (0, -0.125, 0.42), (0, -0.150, 0.561), (0, -0.105, 0.42), (0, -0.130, 0.561)])  # fmt: skip
    return F.p[back]


def kills(F, o, Rc, back):
    """One red stroke for every kill, down the back of the coat; every fifth crosses four."""
    *_, n, d = hulls.SHAPES[int(back["r"])]
    d = d + n @ (Rc.T @ (back["c"] - o))
    n, d = n[n[:, 1] < -0.2], d[n[:, 1] < -0.2]
    cloth = lambda x, z: ((d - n[:, 0] * x - n[:, 2] * z) / n[:, 1]).max()

    def stroke(x0, z0, x1, z1):
        across = nz(v(-(z1 - z0), 0, x1 - x0)) * 0.0065
        ends = [(x + across[0] * e, z + across[2] * e) for x, z in ((x0, z0), (x1, z1)) for e in (-1, 1)]
        plate(F, "cloth", o, Rc, [(x, cloth(x, z) + deep, z) for x, z in ends for deep in (0.006, -0.005)], bevel=0.0005)

    for z, count in ((0.265, 5), (0.180, 5), (0.095, 2)):
        for x in (np.arange(min(count, 4)) - 1.5) * 0.030:
            stroke(x, z + 0.030, x - 0.004, z - 0.030)
        if count == 5:
            stroke(-0.064, z - 0.020, 0.064, z + 0.020)


def belt(F, J):
    o, Rp = J["pel"] + J["Rp"] @ v(0, 0, 0.075), J["Rp"]
    plate(F, "cloth", o, Rp, ring(BELT_RING, 0.140, 0.118, 0.012) + ring(BELT_RING, 0.140, 0.118, -0.030) + ring(BELT_RING, 0.118, 0.10, 0.042))
    plate(F, "brass", o + Rp @ v(0, 0.112, -0.005), Rp, [(0, 0.022, 0), *both((0.034, 0, 0.004)), (0, 0, 0.034), (0, 0, -0.050), (0, 0.016, -0.03)])


def hung(q, J):
    """The mouth of his sheath and its directions, also in a pose that says nothing about it."""
    return sheath({"sheath": SHEATH, "mouth": MOUTH, **q}, J)


def scabbard(F, J, q):
    """Curved like the blade, so the sword fits in it."""
    a, turned = hung(q, J)
    bow, along = turned[:, 1], turned[:, 2]
    pts = [a + along * 0.92 * x - bow * 0.088 * (x - x * x) for x in np.linspace(0, 1, 6)]
    F.grp()
    for b, e in zip(pts, pts[1:]):
        F.cap("sheath", b, e, 0.026, 0.025)
    F.cap("brass", a - along * 0.01, a + along * 0.03, 0.031, k=0)
    F.cap("brass", pts[-1], pts[-1] + along * 0.03, 0.028, k=0)


def leg_beads(J):
    """Both legs as rows of balls that cloth can't get into: middles and radii. A little wider than what stops it in the
    game (BODY in figure_fighter.gd), or the two would fight."""
    k = np.linspace(0, 1, 9)[:, None]
    rows = [(J[s + a], J[s + b], r) for s in "RL" for a, b, r in (("P", "K", THIGH), ("K", "A", SHIN))]
    return np.concatenate([a + (b - a) * k for a, b, _ in rows]), np.concatenate([np.full(9, r) for *_, r in rows])


def off_the_legs(p, away, beads):
    """How far each point has to go along its `away` until it is clear of the legs. Fades out beside them."""
    mid, r = beads
    to = mid[None] - p[:, None]
    ahead = np.einsum("ijk,ik->ij", to, away)
    beside = np.sqrt(np.maximum((to**2).sum(2) - ahead**2, 0))
    near = np.clip((r + SOFT - beside) / SOFT, 0, 1)
    return (np.maximum(ahead + np.sqrt(np.maximum(r * r - beside**2, 0)), 0) * near * near * (3 - 2 * near)).max(1)


def under_the_sheath(p, e, hips, mouth, turned):
    """Where bones of the coat from `p` to `e` end so that they pass below the sheath, which lies on top of the coat.
    Seen along the sheath: a bone that would go over it or through it turns down until it just slips under. When he
    falls the sheath hangs straight down, ahead of the coat's open edge, and there is nothing to pass."""
    along = turned[:, 2]
    up = nz(hips[:, 2] - along * (along @ hips[:, 2]))
    axes = np.stack([np.cross(along, up), up, along], 1)  # outwards, up, along
    start, bone = (p - mouth) @ axes, (e - p) @ axes
    far = np.hypot(start[:, 0], start[:, 1])
    long = np.hypot(bone[:, 0], bone[:, 1])
    beside = np.arcsin(np.minimum(SLIPS / np.maximum(far, SLIPS), 1))
    over = np.arctan2(bone[:, 1], bone[:, 0]) - np.arctan2(-start[:, 1], -start[:, 0])
    over = (over + np.pi) % (2 * np.pi) - np.pi + beside  # how far it has to turn down
    ease = lambda x: np.clip(x, 0, 1) ** 2 * (3 - 2 * np.clip(x, 0, 1))
    at = start[:, 2] + bone[:, 2] * np.clip(far / np.maximum(long, 1e-6), 0, 1)
    here = ease((long - far) / 0.05 + 1) * ease(at / 0.05 + 1) * ease((0.95 - at) / 0.08 + 1) * ease((100 * D - over) / (30 * D))
    turn = -np.maximum(over, 0) * here * ease((-along @ hips[:, 1] - 0.45) / 0.25)
    c, s = np.cos(turn), np.sin(turn)
    bone[:, 0], bone[:, 1] = bone[:, 0] * c - bone[:, 1] * s, bone[:, 0] * s + bone[:, 1] * c
    return p + bone @ axes.T


def coat_tails(F, J, q, wind, t):
    """The long coat below the belt: a left and a right half, open in front and slit up the back so the legs show.
    No leg goes through it. One that steps forward leaves by the open front and the coat falls beside it; one that goes
    back or out lifts the coat, which lies over it."""
    Rp, n = J["Rp"], 5
    grown, part = q.get("tail", 0.60) / 0.60, q.get("part", COAT_OPENS)
    k = np.tile(np.arange(n) / (n - 1), 2)  # 0 at the slit in the back, 1 at the open front
    sg = np.repeat([1, -1], n)
    round_ = lambda a: np.stack([sg * np.sin(a), -np.cos(a), a * 0], 1)
    out = round_((4 + 124 * k) * D)
    away = round_(np.minimum(4 + 124 * k, ASIDE) * D) @ Rp.T
    fold = np.where(np.arange(2 * n) % n % 2, 1.1, 0.9)
    p = J["pel"] + np.stack([out[:, 0] * 0.140 * fold, out[:, 1] * 0.118 * fold, k * 0 + 0.085], 1) @ Rp.T
    way = np.stack([out[:, 0] * 0.50 + sg * part * (1 - k) * 0.9, out[:, 1] * 0.55, k * 0 - 1], 1) @ Rp.T
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    step = (0.84 - 0.02 * k) * grown / SEG
    phase = 0.55 * np.tile(np.arange(n), 2) * sg + np.where(sg > 0, 0, 1.1)
    out, beads, knots, unit = out @ Rp.T, leg_beads(J), [p], lambda x: x / np.linalg.norm(x, axis=1, keepdims=True)
    for j in range(SEG):
        f = (j + 1) / SEG
        sway = np.sin(t * 6.283 - f * 2.6 + phase) * 0.07 * f
        e = p + unit(way * (1 - f * 0.35) + wind * f * 0.95 + v(0, 0, -0.42 * f)) * step[:, None] + out * (sway / SEG * 1.8)[:, None]
        long = np.linalg.norm(e - p, axis=1, keepdims=True)
        for _ in range(5):
            give = np.maximum(off_the_legs(e, away, beads), off_the_legs((p + e) / 2, away, beads))
            between = off_the_legs((e[:-1] + e[1:]) / 2, unit(away[:-1] + away[1:]), beads) * (sg[:-1] == sg[1:])
            give = np.maximum(give, np.maximum(np.append(between, 0), np.append(0, between)))
            e = p + unit(e + away * give[:, None] - p) * long
            e[n:] = under_the_sheath(p[n:], e[n:], Rp, *hung(q, J))
            e[:, 2] = np.maximum(e[:, 2], 0.03)
        knots.append(e)
        p = e
    for h in range(2):
        cols = []
        for i in range(n):
            row, face, first = [x[h * n + i] for x in knots], out[h * n + i], len(F.p)
            F.grp()
            for a, b in zip(row, row[1:]):
                d = nz(b - a)
                F.cap("lining", a, b, 0.03, 0.03, fl=4, n=face, det=HIDDEN)
                face = nz(face - d * (face @ d))  # carried along, so it doesn't twist where the coat lies flat
            cols.append((list(range(first, len(F.p))), lambda _: v(0, 0, 0), 1 - 0.16 * (0.5 + 0.5 * np.sin(i * 2.9 + sg[h * n]))))
        F.sheets.append(dict(cols=cols, mat="coat", inside="lining", out=[J["pel"] - v(0, 0, 0.3)], notch=0.03))


def scarf(F, J, wind, t):
    """Two turns round the neck and two torn ends streaming behind."""
    Rc = J["Rc"]
    o, r, h = J["neck"] + Rc @ v(0, 0, 0.02), 1.08, NECK_RING
    turn = lambda size, y, z: ring(h, size * r, size * r * 1.02, z, y, np.pi / h)
    plate(F, "cloth", o, Rc @ rotv((1, 0, 0), 9 * D), turn(0.118, 0.012, -0.018) + turn(0.105, 0.012, 0.028) + turn(0.09, 0.005, -0.045))
    plate(F, "cloth", o, Rc @ rotv((1, 0, 0), -10 * D) @ rotv((0, 1, 0), 7 * D), turn(0.108, 0.018, 0.030) + turn(0.088, 0.018, 0.066) + turn(0.09, 0.012, 0.008))
    side = Rc @ nz(v(1, 0, 0.35))
    for x, length, wide, phase, ends in ((-0.055, 0.80, 0.090, 1.3, (1.0, 0.80)), (0.030, 0.59, 0.072, 3.1, (0.78, 1.0))):
        bones = strip(F, o + Rc @ v(x, -0.095, 0.015), Rc @ v(x, -1, -0.15), Rc @ v(0.25, 0, 1), length, wind * 1.25 + v(0, 0, -0.10), t, 0.13, phase, floor=0.3)
        edge = lambda sg, wide=wide: lambda f: side * sg * wide * (0.72 + 0.4 * f)
        F.sheets.append(dict(cols=[(bones, edge(-1), ends[0]), (bones, edge(1), ends[1])], mat="cloth", inside="cloth", out=Rc @ v(0, 0, 1), notch=0.07))


def legs(F, J, q):
    face = v(*q.get("face", LEGS_FACE))
    for s in "RL":
        hp, k, a = J[s + "P"], J[s + "K"], J[s + "A"]
        F.grp()
        F.cap("frame", hp, k, 0.070, 0.046, k=0.03)
        F.cap("frame", k, a, 0.044, 0.030, k=0.03)
        d = nz(k - hp)
        R = frame(-d, nz(np.cross(np.cross(d, face + v(0, 0, 0.25)), d)))
        plate(F, "plate", (hp + k) / 2, R, [(0, 0.088, 0.09), *both((0.058, 0.045, 0.13), (0.070, -0.01, 0.09), (0.046, 0.045, -0.10), (0.050, -0.015, -0.08)), (0, 0.078, -0.09), (0, 0.066, -0.155)])  # fmt: skip
        d = nz(a - k)
        R = frame(-d, nz(np.cross(np.cross(d, face + v(0, 0, 0.1)), d)))
        plate(F, "plate", (k + a) / 2, R, [
            (0, 0.082, 0.115), *both((0.050, 0.035, 0.155), (0.058, -0.005, 0.09), (0.036, 0.030, -0.15), (0.040, -0.030, -0.12), (0.040, -0.055, 0.06)),
            (0, 0.056, -0.165), (0, -0.075, 0.10)], det=1, dv=0.84)  # fmt: skip
        plate(F, "steel", k, R, [(0, 0.075, 0.125), (0, 0.098, 0.02), *both((0.048, 0.040, 0.045), (0.052, 0.020, -0.01), (0.026, 0.050, -0.055)), (0, 0.070, -0.075), (0, 0.02, 0.02)])  # fmt: skip
        yaw, pitch = J[s + "T"]
        R = rotv((0, 0, 1), yaw * D) @ rotv((1, 0, 0), pitch * D)
        plate(F, "steel", a, R, [*both((0.036, -0.075, -0.030), (0.040, -0.085, -0.092), (0.043, 0.02, 0.005), (0.052, 0.05, -0.092), (0.030, 0.10, -0.045), (0.030, 0.135, -0.092)), (0, 0.185, -0.088), (0, 0.045, 0.012)])  # fmt: skip


def arms(F, J):
    Rc = J["Rc"]
    for s, sg in (("R", 1), ("L", -1)):
        S, E, H = J[s + "S"], J[s + "E"], J[s + "H"]
        F.grp()
        F.cap("frame", S, E, 0.060, 0.046, k=0.02)
        F.cap("frame", E, H, 0.044, 0.034, k=0.02)
        up = [*both((0.071, 0.034, 0.06), (0.066, -0.051, 0.06), (0.059, 0.040, -0.11), (0.055, -0.051, -0.10)), (0, 0.089, 0.05), (0, 0.082, -0.135), (0, -0.075, 0.02)]
        plate(F, "coat", S + (E - S) * 0.52, frame(S - E, Rc @ v(sg, 0.2, 0)), up)
        F.grp()
        F.ell("steel", E, np.eye(3), (0.055, 0.055, 0.055))
        # a wide cuff, open towards the hand, and the bracer that comes out of it
        d = nz(H - E)
        out = nz(np.cross(np.cross(d, Rc @ v(sg, -0.2, 0.3)), d))
        R = frame(-d, out)
        plate(F, "coat", (E + H) / 2, R, [
            *both((0.054, 0.045, 0.125), (0.054, -0.050, 0.125), (0.088, 0.060, -0.05), (0.088, -0.0875, -0.03)),
            (0, 0.078, 0.04), (0, -0.130, -0.085), (0, 0.075, -0.075)], det=1, dv=0.80)  # fmt: skip
        plate(F, "plate", (E + H) / 2, R, [*both((0.040, 0.040, -0.04), (0.044, -0.035, -0.04), (0.036, 0.040, -0.115), (0.036, -0.036, -0.11)), (0, 0.064, -0.04), (0, 0.056, -0.12)])  # fmt: skip
        F.grp()
        F.box("steel", H + d * 0.008, R, (0.044, 0.046, 0.052), 0.022, k=0.02)
        plate(F, "plate", H, R, [*both((0.036, 0.040, 0.036), (0.040, 0.034, -0.045), (0.028, 0.058, 0.02)), (0, 0.062, -0.035), (0, 0.040, 0.075)])
        # shoulder: a low, sharp shell that closes round the joint, with a second one under it, so the arm can go anywhere
        R = frame(nz((S - E) * 0.55 + Rc @ v(-sg * 0.35, 0, 0.75)), nz(Rc @ v(sg, 0, 0)))
        plate(F, "steel", S, R, [*both((0.098, 0.030, -0.005), (0.060, -0.070, 0.0), (0.070, 0.085, -0.045)), (0, 0.112, -0.050), (0, 0.128, -0.105), (0, 0.03, 0.04)])
        plate(F, "plate", S, R, [
            *both((0.104, 0.020, 0.022), (0.066, -0.078, 0.034), (0.066, 0.092, -0.004), (0.045, 0.0, 0.082)),
            (0, 0.124, 0.004), (0, 0.030, 0.094), (0, 0.118, -0.045), (0, -0.05, 0.075)], det=3, dv=0.05)  # fmt: skip
        F.grp()
        F.ell("frame", S, np.eye(3), (0.064, 0.064, 0.064))


def head(F, J):
    """No face: black, two burning eyes that run down towards the nose, and the scarf drawn up over the mouth."""
    o, Rh = J["head"], J["Rh"]
    plate(F, "void", o, Rh, [
        *both((0.075, 0.060, 0.050), (0.082, 0.0, 0.040), (0.060, 0.078, -0.03), (0.070, 0.0, -0.06), (0.060, -0.085, 0.03), (0.055, -0.080, -0.06)),
        (0, 0.105, 0.045), (0, 0.112, -0.02), (0, 0.01, 0.115)])  # fmt: skip
    for sg in (1, -1):
        hole = [(0.006, 0.116, -0.0255), (0.006, 0.116, 0.0119), (0.072, 0.084, 0.0121), (0.074, 0.084, 0.0495), (0.0444, 0.100, -0.0193)]
        slit = [(0.012, 0.120, -0.01275), (0.012, 0.120, 0.00085), (0.066, 0.088, 0.024), (0.066, 0.088, 0.03675), (0.0417, 0.104, -0.004)]
        for m, pts in (("void", hole), ("glow", slit)):
            plate(F, m, o, Rh, [(x, y - deep, z) for x, y, z in pts for deep in (0, 0.03)], side=sg, bevel=0.001)
    plate(F, "cloth", o, Rh, [*both((0.055, 0.092, -0.030), (0.084, 0.030, -0.020), (0.080, -0.05, -0.050), (0.045, 0.085, -0.115), (0.075, 0.0, -0.125)), (0, 0.128, -0.034), (0, 0.112, -0.120)])  # fmt: skip


HAT_RIM = 0.300
LAP = 0.015  # radians


def hat(F, o, R):
    """Wide and flat, black with a sharp edge, red underneath. One sword cut runs through it, and an eye glares out there."""
    around = lambda a, r, z: (np.cos(a) * r, np.sin(a) * r - 0.005, z)
    cut, leaves = (66 * D, 84 * D), 9  # the cut is ahead of his right eye, open from the rim to the crown
    edges = cut[1] + (2 * np.pi - (cut[1] - cut[0])) * np.arange(leaves + 1) / leaves
    for i in range(leaves):
        # leaves lie over each other: a gap, however fine, shows as dark dots from the game's distance
        a0, a1 = edges[i] - (LAP if i else 0), edges[i + 1] + (LAP if i < leaves - 1 else 0)
        at = lambda r, *z: [around(a, r, h) for h in z for a in (a0, a1)]
        plate(F, "hat", o, R, [(0, -0.005, 0.196), (0, -0.005, 0.176), *at(0.152, 0.098, 0.084)], bevel=0.0015)
        plate(F, "hat", o, R, [*at(0.146, 0.101, 0.086), *at(HAT_RIM, 0.062, 0.055)], det=1, dv=0.54, bevel=0.0015)
        plate(F, "cloth", o, R, [(0, -0.005, 0.172), (0, -0.005, 0.160), *at(0.140, 0.085, 0.080)], bevel=0.0005)
        plate(F, "cloth", o, R, [*at(0.140, 0.085, 0.078), *at(HAT_RIM - 0.012, 0.055, 0.050)], bevel=0.0005)
    plate(F, "hatedge", o, R, [*ring(6, 0.024, 0.024, 0.180, -0.005), (0, -0.005, 0.222)])


def katana(F, J, q):
    along, g = nz(q["sw"]), J["RH"]
    edge = nz(np.cross(along, q.get("flat", (1, 0, 0))))
    flat = nz(np.cross(along, edge))
    base, R = g + along * 0.055, np.stack([edge, flat, along], 1)
    F.grp()
    F.cap("wrap", g - along * 0.21, g + along * 0.05, 0.0165, k=0, det=2, dv=6)
    guard = ((0.052, 0), (-0.046, 0), (0.012, 0.030), (0.012, -0.030), (-0.022, 0.026), (-0.022, -0.026))
    plate(F, "brass", base, R, [(x, y, z) for z in (0, 0.014) for x, y in guard])
    plate(F, "brass", g - along * 0.215, R, both((0.016, 0.014, 0.01), (0.016, -0.014, 0.01), (0.011, 0, -0.022)))
    pts = [base + along * (0.02 + x * 0.90) - edge * 0.088 * (x - x * x) for x in np.linspace(0, 1, 7)]
    F.grp()
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        F.cap("blade", a, b, 0.0215, 0.0215 if i < 5 else 0.006, k=0.004, fl=1.7, n=flat)
    J["tip"], J["mid"] = pts[-1], pts[2]


def limbs(q, J, s):
    """How each part of an arm and a leg is turned: the frames its plates and its bones are made in."""
    sg, Rc, Rp = 1 if s == "R" else -1, J["Rc"], J["Rp"]
    P, K, A, S, E, H = (J[s + n] for n in "PKASEH")
    face = v(*q.get("face", LEGS_FACE))
    thigh, shin, d = nz(K - P), nz(A - K), nz(H - E)
    ahead = lambda way, up: nz(np.cross(np.cross(way, v(0, 0, up) + face), way))
    return dict(
        thigh=frame(-thigh, ahead(thigh, 0.25)),
        shin=frame(-shin, ahead(shin, 0.1)),
        hip=frame(nz(-(K - P) * 0.55 + v(0, 0, 0.45)), Rp @ v(sg * 0.85, 0.35, 0)),
        shoulder=frame(nz((S - E) * 0.55 + Rc @ v(-sg * 0.35, 0, 0.75)), nz(Rc @ v(sg, 0, 0))),
        upper_arm=frame(-nz(E - S), Rc @ v(sg, 0.2, 0)),
        forearm=frame(-d, nz(np.cross(np.cross(d, Rc @ v(sg, -0.2, 0.3)), d))),
    )


def carried(q, J):
    """What he carries, each on a bone of its own: name -> (parent, directions, place)."""
    blade = nz(q["sw"])
    edge = nz(np.cross(blade, q.get("flat", (1, 0, 0))))
    mouth, turned = hung(q, J)
    seat, tipped = hat_seat(q, J)
    return dict(
        sheath=("pelvis", turned, mouth),
        hat=("head", tipped, seat),
        sword=("forearm.R", np.stack([edge, nz(np.cross(blade, edge)), blade], 1), J["RH"]),
    )


def striker(q, t, pal):
    F, J = Fig(pal), body(q)
    wind, Rc, o = v(*q.get("wind", (0, -0.55, -0.05))), J["Rc"], J["waist"]
    frame_body(F, J)
    chest(F, o, Rc)
    kills(F, o, Rc, jacket(F, o, Rc))
    belt(F, J)
    scabbard(F, J, q)
    coat_tails(F, J, q, wind, t)
    legs(F, J, q)
    arms(F, J)
    scarf(F, J, wind, t)
    head(F, J)
    hat(F, *hat_seat(q, J))
    katana(F, J, q)
    return F, J


# material: dark, middle, light, shine, glow. A plate's trim takes the material below it.
COLOURS = {
    "sA": [
        ("frame", "#0b0c11", "#23272f", "#525b68", 0.1, 0),
        ("plate", "#101218", "#363b46", "#8a94a3", 0.3, 0),
        ("steel", "#171b22", "#56616f", "#bcc8d3", 0.45, 0),
        ("sheath", "#0c0c12", "#26262f", "#6a6a78", 0.45, 0),
        ("brass", "#1d1a18", "#6e5a3e", "#c9ab72", 0.5, 0),
        ("cloth", "#3a0a10", "#a3201f", "#e2473a", 0, 0),
        ("wrap", "#1c0a0c", "#5e1c1e", "#a04038", 0, 0),
        ("blade", "#2c3b4c", "#93a9ba", "#f2fafc", 0.9, 0),
        ("glow", "#b01010", "#ff2414", "#ff6a48", 0, 1),
        ("coat", "#26262b", "#77757a", "#cfcac2", 0.06, 0),
        ("lining", "#1a1a20", "#4a4850", "#807c80", 0, 0),
        ("void", "#020203", "#08080b", "#15151b", 0, 0),
        ("hat", "#08090c", "#23262e", "#6c7685", 0.4, 0),
        ("hatedge", "#4a525c", "#c2ccd6", "#ffffff", 0.6, 0),
    ],
    "sB": [
        ("frame", "#0b0c11", "#23272f", "#525b68", 0.1, 0),
        ("plate", "#1c0f12", "#6a2a2a", "#c86a4a", 0.2, 0),
        ("steel", "#171b22", "#56616f", "#bcc8d3", 0.45, 0),
        ("sheath", "#0c0c12", "#26262f", "#6a6a78", 0.45, 0),
        ("brass", "#1d1a18", "#6e5a3e", "#c9ab72", 0.5, 0),
        ("cloth", "#0d1017", "#2f3b55", "#6f86b0", 0, 0),
        ("wrap", "#1c0a0c", "#5e1c1e", "#a04038", 0, 0),
        ("blade", "#3a3532", "#ab9f90", "#fbf5e6", 0.9, 0),
        ("glow", "#93501a", "#f2a840", "#fff0c0", 0, 1),
        ("coat", "#241614", "#7c4a38", "#cf9068", 0.06, 0),
        ("lining", "#0d1017", "#2b3345", "#5d6c86", 0, 0),
        ("void", "#020203", "#08080b", "#15151b", 0, 0),
        ("hat", "#1c0f0e", "#6d3426", "#c98156", 0.3, 0),
        ("hatedge", "#5a3a20", "#d8a66a", "#fff0d0", 0.6, 0),
    ],
}
