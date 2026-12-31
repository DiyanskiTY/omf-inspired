"""How Striker guards, takes a hit, falls and gets up again. Drawn like his moves (striker_moves.py): poses at ticks.

The rules decide how long most of these last, so a clip may say which ticks at its start and at its end play at
normal speed (`FIT`); the game stretches or squeezes only what lies between them.
In a fall he always faces whoever hit him, so he goes over backwards.
"""

from fx import through
from poses import TOE
from rig import np, nz, v
from striker_moves import LOW, READY, P, _move, but, tiptoe


def _reel(n, keys):
    """From the pose in which the blow throws him, back into his stance."""
    return _move(n, keys[1:], [], start=keys[0][1])


# ---- guard: the blade across the front, the free palm behind it
_BRACED = dict(RF=(0.24, -0.44, 0), LF=(-0.17, 0.34, 0), Rt=-50, Lt=-4, Rp=0, Lp=0)
PALM = 0.60  # metres from the sword hand to the palm behind the blade
GUARD_TICKS = 96


def _braced(q):
    """The free palm stays behind the blade."""
    return but(q, LH=tuple(np.array(q["RH"]) + nz(q["sw"]) * PALM - v(0, 0.05, 0.02)))


GUARD = _braced(P(
    pel=(0, -0.10, 0.70), py=-30, cy=6, pp=6, cp=12, hp=4, **_BRACED,
    RH=(0.40, 0.30, 1.06), RE=(0.7, -0.4, -0.7), sw=(-0.92, 0.16, 0.36), LE=(-0.8, -0.2, -0.6),
))  # fmt: skip


def guard(k):
    """Holding it, k from 0 to 1 and round again: he breathes and his weight works against the blow to come."""
    sway, breath = np.sin(2 * np.pi * k), (1 - np.cos(4 * np.pi * k)) / 2
    late = np.sin(2 * np.pi * (k - 0.1)) + np.sin(0.2 * np.pi)
    x, y, z = GUARD["pel"]
    a, b, c = GUARD["RH"]
    return _braced(but(
        GUARD, pel=(x + 0.025 * sway, y + 0.020 * sway, z - 0.030 * breath), py=GUARD["py"] + 3 * sway, cp=GUARD["cp"] + 3 * breath,
        RH=(a + 0.015 * late, b + 0.012 * late, c - 0.024 * breath), sw=tuple(nz(np.array(GUARD["sw"]) + v(0, 0.03 * late, 0.06 * late))),
    ))  # fmt: skip


def _blocked(way):
    """A blow on the blade: arms and knees give, then push it off again. `way` is 1 when it drives him to his right."""
    x, y, z = GUARD["RH"]
    hit = _braced(but(
        GUARD, pel=(0.05 * way, -0.24, 0.58), py=GUARD["py"] - 15 * way, cy=GUARD["cy"] - 8 * way, pp=2, cp=20, cr=7 * way, hp=16, hr=8 * way,
        hy=GUARD["hy"] + 14 * way, RH=(x + 0.03 * way, y - 0.16, z - 0.10), sw=tuple(nz((-0.90, 0.10 - 0.20 * way, 0.30 + 0.16 * way))), LE=(-0.85, 0.31, -0.43), wind=(0, 0.5, 0.1),
    ))  # fmt: skip
    push = _braced(but(GUARD, pel=(-0.01 * way, -0.06, 0.68), py=GUARD["py"] + 4 * way, cp=15, RH=(x, y + 0.05, z + 0.02), LE=(-0.9, 0.03, -0.43)))
    return dict(k="striker", n=(0, 0, 16), keys=[(0, hit), (3, but(hit, pel=(0.06 * way, -0.27, 0.56), LE=(-0.87, 0.46, -0.17))), (10, push), (16, GUARD)], cuts=[], span=4.0)


def _lowered():
    """Out of the guard: the blade sinks through the front to his right side, never up and over."""
    return _move((0, 0, 14), [
        (4, P(pel=(0, -0.08, 0.70), py=-28, cy=6, pp=8, cp=13, hp=4, **_BRACED, RH=(0.40, 0.32, 0.92), RE=(0.7, -0.5, -0.5), sw=(-0.52, 0.76, -0.38), LH=(-0.18, 0.44, 1.04), LE=(-0.8, -0.3, -0.5))),
        (8, P(pel=(0, -0.05, 0.72), py=-31, cy=-1, pp=9, cp=12, RF=(0.225, -0.42, 0), LF=(-0.155, 0.35, 0), Rt=-49, Lt=-4, RH=(0.44, 0.12, 0.82), RE=(0.6, -0.8, -0.3), sw=(0.52, 0.66, -0.54), LH=(-0.22, 0.44, 0.92), LE=(-0.8, -0.4, -0.4))),
    ], [], start=GUARD)  # fmt: skip


# ---- hit on his feet: the blow whips him round, he doubles over, then catches himself
def _hits():
    M = {}
    M["hit_stun_2"] = _reel((9, 0, 17), [  # thrown to his left
        (0, P(pel=(-0.08, -0.14, 0.80), py=-56, cy=-24, pp=-14, cp=-20, cr=-12, hp=-32, hr=-16, hy=14, RF=(0.21, -0.40, 0), LF=(-0.12, 0.33, 0.04), Rt=-48, Lt=-4, Lp=16,
            RH=(0.62, -0.32, 1.00), sw=(0.80, -0.55, 0.24), LH=(-0.12, 0.46, 1.34), LE=(-0.7, 0.2, -0.7), wind=(0.3, 0.5, 0.2))),
        (3.5, P(pel=(-0.12, -0.23, 0.72), py=-62, cy=-28, pp=-10, cp=-24, cr=-14, hp=-36, hr=-18, hy=8, RF=(0.22, -0.40, 0), LF=(-0.10, 0.20, 0.13), Rt=-50, Lt=-10, Lp=-14,
            RH=(0.66, -0.42, 1.02), sw=(0.74, -0.64, 0.20), LH=(-0.06, 0.38, 1.44), LE=(-0.7, 0.2, -0.7), wind=(0.3, 0.5, 0.2))),
        (9, P(pel=(-0.05, -0.16, 0.64), py=-46, cy=-12, pp=16, cp=26, cr=-3, hp=34, hr=-4, hy=30, RF=(0.22, -0.42, 0), LF=(-0.16, 0.24, 0), Rt=-48, Lt=-6,
            RH=(0.54, -0.20, 0.66), sw=(0.70, -0.62, -0.36), LH=(-0.10, 0.28, 0.90), wind=(0, -0.2, -0.2))),
        (16, P(pel=(0.01, -0.10, 0.63), py=-40, cy=-9, pp=18, cp=25, hp=26, hy=38, RF=(0.21, -0.41, 0), LF=(-0.15, 0.28, 0.02), Rt=-48, Lt=-5,
            RH=(0.47, -0.18, 0.64), sw=(0.68, -0.66, -0.33), LH=(-0.14, 0.34, 0.82))),
    ])  # fmt: skip
    M["hit_stun"] = _reel((9, 0, 17), [  # thrown to his right
        (0, P(pel=(0.08, -0.12, 0.80), py=4, cy=26, pp=-14, cp=-18, cr=12, hp=-30, hr=16, hy=22, RF=(0.21, -0.40, 0.02), LF=(-0.15, 0.35, 0), Rt=-40, Lt=8, Rp=-14,
            RH=(0.54, 0.24, 1.10), sw=(0.88, 0.40, 0.18), LH=(-0.56, -0.20, 1.12), LE=(-0.6, -0.7, -0.3), wind=(-0.3, 0.5, 0.2))),
        (3.5, P(pel=(0.12, -0.21, 0.72), py=10, cy=32, pp=-10, cp=-22, cr=14, hp=-34, hr=18, hy=26, RF=(0.23, -0.48, 0.12), LF=(-0.16, 0.35, 0), Rt=-40, Lt=12, Rp=-36,
            RH=(0.58, 0.20, 1.12), sw=(0.92, 0.32, 0.18), LH=(-0.60, -0.30, 1.18), LE=(-0.6, -0.7, -0.3), wind=(-0.3, 0.5, 0.2))),
        (9, P(pel=(0.05, -0.16, 0.64), py=-14, cy=6, pp=16, cp=26, cr=3, hp=34, hr=4, hy=-4, RF=(0.23, -0.52, 0), LF=(-0.15, 0.36, 0), Rt=-46, Lt=0,
            RH=(0.52, 0.02, 0.68), sw=(0.88, -0.16, -0.44), LH=(-0.34, 0.16, 0.80), LE=(-0.12, -0.95, -0.27), wind=(0, -0.2, -0.2))),
        (16, P(pel=(0, -0.10, 0.63), py=-30, cy=-4, pp=18, cp=25, hp=26, hy=26, RF=(0.22, -0.46, 0.02), LF=(-0.14, 0.36, 0), Rt=-48, Lt=-3,
            RH=(0.46, -0.12, 0.64), sw=(0.76, -0.52, -0.39), LH=(-0.22, 0.32, 0.80), LE=(-0.51, -0.71, -0.49))),
    ])  # fmt: skip
    M["hit_stun_back"] = _reel((9, 0, 17), [  # from behind: chest and hips fly forward, the head and both arms stay back
        (0, P(pel=(0, 0.14, 0.80), py=-24, cy=-4, pp=4, cp=-30, hp=-38, hy=16, RF=tiptoe(0.21, -0.38, -20), LF=(-0.14, 0.40, 0.05), Rt=-46, Lt=-4, Rp=-20,
            RH=(0.56, -0.34, 1.06), sw=(0.62, -0.76, 0.18), LH=(-0.52, -0.32, 1.12), LE=(-0.7, -0.6, -0.3), wind=(0, -1.0, 0.1))),
        (3.5, P(pel=(0, 0.28, 0.72), py=-26, cy=-4, pp=8, cp=-26, hp=-34, hy=18, RF=tiptoe(0.21, -0.36, -30), LF=(-0.15, 0.58, 0.12), Rt=-42, Lt=-4, Rp=-30,
            RH=(0.58, -0.28, 1.08), sw=(0.62, -0.76, 0.18), LH=(-0.54, -0.24, 1.14), LE=(-0.7, -0.6, -0.3), wind=(0, -1.0, 0.1))),
        (8, P(pel=(0, 0.24, 0.62), py=-30, cy=-6, pp=22, cp=24, hp=30, hy=28, RF=tiptoe(0.21, -0.36, -34), LF=(-0.15, 0.66, 0), Rt=-42, Lt=-4, Rp=-34,
            RH=(0.54, 0.00, 0.72), sw=(0.76, -0.54, -0.36), LH=(-0.30, 0.42, 0.84), wind=(0, 0.2, -0.1))),
        (16, P(pel=(0, 0.10, 0.62), py=-34, cy=-7, pp=19, cp=23, hp=24, hy=34, RF=tiptoe(0.21, -0.39, -14), LF=(-0.15, 0.55, 0.05), Rt=-46, Lt=-4, Rp=-14,
            RH=(0.48, -0.10, 0.66), sw=(0.70, -0.63, -0.34), LH=(-0.20, 0.42, 0.82))),
    ])  # fmt: skip
    return M


# ---- a shock: stiff from head to foot, arms wide, trembling, until it lets go of him
SHOCKED_FIT = (8, 14)


def shaken(q, side, reach=0.045):
    """One tick of the trembling: hands, head and hips jump to this side."""
    x, y, z = q["pel"]
    (a, b, c), (d, e, f) = q["RH"], q["LH"]
    return but(q, pel=(x + 0.014 * side, y, z), hr=q["hr"] + 7 * side, cr=q["cr"] + 2 * side, RH=(a, b, c + reach * side), LH=(d, e, f - reach * side))


def trembling(q, first, last):
    """The same pose, thrown from side to side every other tick."""
    return [(t, shaken(q, 1 if t % 4 == first % 4 else -1)) for t in range(first, last + 1, 2)]


def _shocked():
    """On his feet, where he stands; then his knees give and he catches himself."""
    stiff = P(pel=(0, -0.05, 0.80), py=-24, cy=6, pp=-6, cp=-22, hp=-30, hy=8, **LOW,
        RH=(0.70, 0.02, 1.40), RE=(0.7, -0.4, -0.7), sw=(0.90, 0.16, 0.40), LH=(-0.64, 0.04, 1.44), LE=(-0.7, -0.4, -0.7), wind=(0, 0, 0.9))  # fmt: skip
    limp = P(pel=(0, -0.12, 0.60), py=-32, cy=-6, pp=18, cp=28, hp=36, hy=24, **LOW,
        RH=(0.56, -0.08, 0.70), RE=READY["RE"], sw=(0.74, -0.56, -0.38), LH=(-0.34, 0.22, 0.80), LE=READY["LE"], wind=(0, -0.2, -0.2))  # fmt: skip
    return _reel((40, 0, 0), [*trembling(stiff, 0, 24), (31, limp)])


def _wired():
    """Off the floor with his back in the wire: arms and legs wide."""
    hangs = P(pel=(0, 0, 0.88), py=0, cy=0, pp=-6, cp=-18, hp=-28, RF=(0.30, 0.02, 0.10), LF=(-0.27, 0.08, 0.12), Rt=-24, Lt=20, Rp=-46, Lp=-42,
        RH=(0.70, -0.12, 1.50), RE=(0.7, -0.5, -0.5), sw=(0.88, 0.10, 0.46), LH=(-0.64, -0.12, 1.54), LE=(-0.7, -0.5, -0.5), wind=(0, 0, 1.0))  # fmt: skip
    return dict(k="striker", n=(32, 0, 0), keys=trembling(hangs, 0, 32), cuts=[], span=4.0)


# ---- guard broken: the blade is knocked wide, he staggers and sinks to one knee, held up by his sword
_KNEEL = dict(RF=tiptoe(0.22, -0.60, -62), LF=(-0.17, 0.27, 0), Rt=-20, Lt=6, Rp=-62, Lp=0, RK=(0.10, 0.45, -1), face=(0, 1, -0.2))


def _broken():
    tip = v(0.84, 0.62, 0.0)  # stuck in the floor

    def kneel(z, cp, hp, hand, **k):
        return P(pel=(0.02, -0.18, z), py=-24, cy=-4, pp=14, cp=cp, hp=hp, hy=k.pop("hy", 16), **_KNEEL, RH=hand, RE=(0.8, -0.5, 0.1), sw=tuple(nz(tip - v(*hand))),
            LH=(-0.20, 0.22, 0.60), LE=(-0.9, -0.3, 0.2), **k)  # fmt: skip

    return _reel((14, 0, 36), [
        (0, P(pel=(0.02, -0.16, 0.82), py=-46, cy=-26, pp=-16, cp=-20, hp=-28, hy=40, RF=(0.22, -0.42, 0), LF=(-0.15, 0.34, 0.03), Rt=-50, Lt=-4, Lp=14,
            RH=(0.62, -0.10, 1.48), RE=(0.8, -0.5, -0.4), sw=(0.76, -0.36, 0.54), LH=(-0.52, 0.12, 1.34), LE=(-0.7, -0.4, -0.6), wind=(0, 0.6, 0.2))),
        (4.5, P(pel=(0.03, -0.30, 0.74), py=-52, cy=-28, pp=-12, cp=-18, hp=-24, hy=44, RF=(0.24, -0.58, 0.10), LF=(-0.15, 0.34, 0), Rt=-46, Lt=-4, Rp=-30,
            RH=(0.70, -0.32, 1.32), RE=(0.8, -0.5, -0.4), sw=(0.88, -0.44, 0.16), LH=(-0.56, -0.02, 1.26), LE=(-0.7, -0.5, -0.5), wind=(0, 0.6, 0.2))),
        (9, P(pel=(0.03, -0.28, 0.62), py=-38, cy=-14, pp=6, cp=10, hp=14, hy=26, RF=tiptoe(0.23, -0.62, -30), LF=(-0.16, 0.30, 0), Rt=-36, Lt=0, Rp=-30, RK=(0.2, 0.9, -0.5),
            RH=(0.62, -0.02, 1.02), RE=(0.8, -0.5, -0.2), sw=(0.80, 0.20, -0.56), LH=(-0.42, 0.10, 0.92), LE=(-0.8, -0.4, -0.3))),
        (14, kneel(0.475, 34, 44, (0.42, 0.24, 0.80))),
        (21, kneel(0.49, 28, 34, (0.425, 0.23, 0.815), hy=20)),
        (28, kneel(0.475, 34, 40, (0.42, 0.24, 0.80), hy=8)),
        (36, kneel(0.50, 24, 12, (0.43, 0.22, 0.82), hy=22)),
        (43, P(pel=(0, -0.10, 0.62), py=-32, cy=-6, pp=16, cp=18, hp=6, RF=(0.21, -0.48, 0.05), LF=(-0.15, 0.32, 0), Rt=-40, Lt=0, Rp=-26,
            RH=(0.46, 0.00, 0.74), sw=(0.86, -0.18, -0.48), LH=(-0.22, 0.34, 0.74), LE=(-0.8, -0.5, -0.1))),
    ])  # fmt: skip


# ---- off his feet
_ALONG = (-0.34, -0.06, -1)  # the sheath swings loose along his left leg, so it never goes through the floor
_UP = dict(RK=(0.3, 0.25, 1), LK=(-0.3, 0.25, 1), face=(0, 0.1, 1))
_SPREAD = dict(RE=(1, 0, 0.25), LE=(-1, 0, 0.25))


def _launched():
    """Thrown up and back: arms, blade and legs hang behind at first, then he tips over and turns loosely in the air."""
    loose = dict(sheath=(-0.22, -0.40, -1), **_UP)
    keys = [
        (0, P(pel=(0, 0, 0.84), py=-14, cy=-6, pp=-24, cp=-24, hp=-46, hr=6, hy=8, RF=(0.18, 0.02, 0.14), LF=(-0.14, 0.28, 0.18), Rt=-20, Lt=0, Rp=-46, Lp=-36,
            RH=(0.58, 0.14, 0.96), sw=(0.74, 0.40, -0.54), LH=(-0.52, 0.24, 0.94), LE=(-0.8, -0.4, 0.1), RE=(0.9, -0.4, 0.1), face=(0, 1, 0.3), sheath=(-0.04, -0.80, -0.70), wind=(0, 0.3, -1.1))),
        (6, P(pel=(0, 0, 0.75), py=-10, cy=-6, pp=-46, cp=-20, hp=-64, hr=8, hy=4, RF=(0.19, 0.40, 0.22), LF=(-0.15, 0.58, 0.34), Rt=-10, Lt=0, Rp=-30, Lp=-26,
            RH=(0.66, 0.02, 0.90), sw=(0.86, 0.36, -0.34), LH=(-0.60, 0.10, 0.94), LE=(-0.9, -0.2, 0.2), RE=(1, -0.2, 0.2), **loose, wind=(0, 0.5, -0.8))),
        (14, P(pel=(0, 0, 0.62), py=-5, cy=-4, pp=-76, cp=-16, hp=-92, hr=10, pr=4, RF=(0.21, 0.62, 0.52), LF=(-0.15, 0.60, 0.80), Rp=-14, Lp=-24,
            RH=(0.68, -0.30, 0.62), sw=(0.94, 0.26, -0.20), LH=(-0.62, -0.34, 0.64), **_SPREAD, **loose, wind=(0, 0.4, -0.2))),
        (28, P(pel=(0, 0.04, 0.76), py=2, cy=-3, pp=-100, cp=-18, hp=-126, hr=8, pr=8, spin=6, RF=(0.22, 0.62, 0.74), LF=(-0.15, 0.40, 0.98), Rp=-26, Lp=-34,
            RH=(0.57, -0.59, 0.34), sw=(0.86, 0.34, -0.38), LH=(-0.46, -0.68, 0.36), **_SPREAD, **loose, wind=(0, 0.2, 0.1))),
        (48, P(pel=(0, 0.06, 0.80), py=6, cy=-1, pp=-114, cp=-14, hp=-138, hr=2, pr=10, spin=16, RF=(0.21, 0.38, 1.16), LF=(-0.16, 0.50, 1.00), Rp=-34, Lp=-26,
            RH=(0.53, -0.61, 0.29), sw=(0.84, 0.30, -0.45), LH=(-0.50, -0.60, 0.34), **_SPREAD, **loose, wind=(0, 0.1, 0.3))),
        (90, P(pel=(0, 0.08, 0.84), py=10, cy=2, pp=-128, cp=-8, hp=-146, hr=-6, pr=12, spin=30, RF=(0.21, 0.34, 1.30), LF=(-0.16, 0.12, 1.24), Rp=-26, Lp=-36,
            RH=(0.58, -0.54, 0.31), sw=(0.88, 0.18, -0.42), LH=(-0.42, -0.66, 0.26), hat=(12, 0.01, 0.01), **_SPREAD, **loose, wind=(0, 0.1, 0.5))),
    ]  # fmt: skip
    return dict(k="striker", n=(90, 0, 0), keys=keys, cuts=[], span=4.0)


def _falling():
    """Coming down back first, everything loose trailing above him."""
    loose = dict(sheath=(-0.26, 0.10, -1), **_UP, **_SPREAD)
    keys = [
        (0, P(pel=(0, 0.02, 0.62), py=3, pp=-106, cp=-4, hp=-110, hr=4, pr=6, RF=(0.22, 0.46, 0.98), LF=(-0.16, 0.38, 1.04), Rp=-24, Lp=-28,
            RH=(0.60, -0.54, 0.54), sw=(0.92, 0.06, 0.10), LH=(-0.54, -0.56, 0.56), hat=(12, 0.01, 0.01), **loose, wind=(0, 0.1, 0.8))),
        (8, P(pel=(0, 0.02, 0.44), py=2, pp=-104, cp=10, hp=-86, hr=2, pr=3, RF=(0.23, 0.44, 0.98), LF=(-0.18, 0.54, 0.86), Rp=-28, Lp=-22,
            RH=(0.62, -0.40, 0.66), sw=(0.84, 0.10, 0.50), LH=(-0.58, -0.44, 0.62), hat=(22, 0.02, 0.02), **loose, wind=(0, 0.1, 1.2))),
        (40, P(pel=(0, 0.02, 0.40), py=-4, pp=-106, cp=14, hp=-82, hr=-3, pr=-3, RF=(0.23, 0.54, 0.82), LF=(-0.18, 0.40, 0.96), Rp=-22, Lp=-30,
            RH=(0.58, -0.36, 0.70), sw=(0.78, 0.16, 0.60), LH=(-0.60, -0.48, 0.56), hat=(32, 0.02, 0.03), **loose, wind=(0, 0.1, 1.2))),
    ]  # fmt: skip
    return dict(k="striker", n=(40, 0, 0), keys=keys, cuts=[], span=4.0)


# On his shoulders, knees over his face, hands on the floor beside his head: loaded to spring up.
ON_FACE = (42, 0.04, 0.05)  # the hat while he lies on his back: its rim on the floor, tipped over his face
COILED = P(
    pel=(0, -0.08, 0.32), py=0, cy=0, pp=-128, cp=34, hp=-70, hy=0, RF=(0.15, -0.22, 0.76), LF=(-0.14, -0.18, 0.78), Rt=0, Lt=0, Rp=20, Lp=20,
    RK=(0.25, -1, 0.2), LK=(-0.25, -1, 0.2), face=(0, -1, 0.4), RH=(0.52, -0.62, 0.09), sw=(0.96, -0.26, 0.03), LH=(-0.47, -0.64, 0.09), RE=(0.5, 0, 1), LE=(-0.5, 0, 1), sheath=(-0.34, 0.20, -1), wind=(0, 0, -0.3), hat=(30, 0.03, 0.04),
)  # fmt: skip


def _down():
    """Back on the floor: his legs fly up and drop, the hat slips over his face, he bounces once and goes limp. Then he stirs
    and rolls up for the spring."""
    lies = dict(hat=ON_FACE, sheath=_ALONG, RE=(1, -0.5, 0.05), LE=(-0.55, 0.85, 0.05), wind=(0, 0, -0.3))
    flat = P(
        pel=(0, 0, 0.13), py=0, cy=0, pp=-88, cp=-3, hp=-86, hr=0, hy=16, RF=(0.25, 0.78, 0.05), LF=(-0.19, 0.42, 0.01), Rt=-24, Lt=8, Rp=46, Lp=2,
        RK=(0.4, 0.2, 1), LK=(-0.35, 0.2, 1), face=(0, 0.1, 1), RH=(0.62, -0.14, 0.07), sw=(0.88, 0.47, 0.0), LH=(-0.56, -0.70, 0.07), **lies,
    )  # fmt: skip
    fall = [
        (0, but(flat, pel=(0, 0, 0.24), pp=-102, cp=8, hp=-76, hy=0, RF=(0.23, 0.50, 0.78), LF=(-0.18, 0.44, 0.84), Rp=-10, Lp=-10, Rt=0, Lt=0, RH=(0.66, -0.34, 0.30), sw=(0.88, 0.20, 0.36), LH=(-0.60, -0.50, 0.28), hat=(38, 0.03, 0.04), wind=(0, 0.1, 0.9))),
        (2.5, but(flat, pel=(0, 0, 0.14), pp=-90, cp=-6, hp=-96, hy=4, RF=(0.23, 0.58, 0.64), LF=(-0.18, 0.52, 0.72), Rp=-14, Lp=-14, Rt=-4, Lt=0, RH=(0.68, -0.28, 0.07), sw=(0.94, 0.32, 0.06), LH=(-0.62, -0.60, 0.07), hat=(56, 0.04, 0.05), wind=(0, 0.1, 0.5))),
        (6, but(flat, pel=(0, 0.02, 0.24), pp=-94, cp=4, hp=-80, hy=8, RF=(0.24, 0.64, 0.52), LF=(-0.18, 0.62, 0.50), Rp=10, Lp=0, Rt=-10, Lt=2, RH=(0.66, -0.22, 0.14), sw=(0.91, 0.40, 0.08), LH=(-0.60, -0.66, 0.13))),
        (10, but(flat, pel=(0, 0.01, 0.14), pp=-88, cp=-4, hp=-90, hy=12, RF=(0.25, 0.77, 0.10), LF=(-0.19, 0.56, 0.18), Rp=40, Lp=4, Rt=-20, Lt=6)),
        (13, but(flat, RF=(0.25, 0.77, 0.08), LF=(-0.19, 0.44, 0.03))),
        (16, flat),
    ]  # fmt: skip
    stir = [
        (26, but(flat, cp=-8, hy=34, hr=4, LK=(-0.7, 0.2, 1), RH=(0.61, -0.17, 0.07), LH=(-0.54, -0.72, 0.07))),
        (36, but(flat, cp=2, hy=-6, hp=-80, LK=(-0.3, 0.2, 1), RF=(0.23, 0.68, 0.03), Rp=30, RH=(0.62, -0.32, 0.07), RE=(1, -0.4, 0.4), sw=(0.95, 0.30, 0.0), LH=(-0.52, -0.70, 0.08), LE=(-0.6, 0.6, 0.4))),
        (42, but(flat, pel=(0, 0, 0.14), pp=-94, cp=14, hp=-74, hy=0, RF=(0.19, 0.44, 0.22), LF=(-0.17, 0.36, 0.26), Rt=0, Lt=0, Rp=10, Lp=6, RH=(0.58, -0.50, 0.08), RE=(0.6, -0.1, 1), sw=(0.98, 0.02, 0.01), LH=(-0.50, -0.68, 0.09), LE=(-0.6, 0.2, 1))),
        (50, COILED),
    ]  # fmt: skip
    limp = [
        (26, but(flat, cp=-8, hy=40, hr=8, LF=(-0.21, 0.54, 0.01), Lp=10, LK=(-0.7, 0.2, 1))),
        (44, but(flat, cp=-5, hy=52, hr=12, LF=(-0.24, 0.74, 0.05), Lt=26, Lp=44, LK=(-0.8, 0.2, 1))),
        (60, but(flat, cp=-5, hy=54, hr=12, LF=(-0.24, 0.75, 0.05), Lt=28, Lp=46, LK=(-0.8, 0.2, 1))),
    ]  # fmt: skip
    of = lambda keys: dict(k="striker", n=(keys[-1][0], 0, 0), keys=keys, cuts=[], span=4.0)
    return of(fall + stir), of(fall + limp)


def _up():
    """Off the floor in one spring: the legs whip up and over, the back arches, and he lands crouched on both feet."""
    back = dict(RE=(0.7, -0.7, -0.2), LE=(-0.7, -0.7, -0.2))
    return _move((13, 0, 9), [
        (3.5, P(pel=(0, 0.02, 0.52), py=-2, pp=-108, cp=14, hp=-78, RF=(0.15, 0.36, 1.20), LF=(-0.14, 0.42, 1.18), Rt=0, Lt=0, Rp=-20, Lp=-20, RK=(0.25, -0.7, 0.7), LK=(-0.25, -0.7, 0.7), face=(0, -0.7, 0.7),
            RH=(0.54, -0.56, 0.12), sw=(0.94, -0.32, 0.06), LH=(-0.49, -0.56, 0.12), RE=(0.8, -0.2, 0.7), LE=(-0.8, -0.2, 0.7), hat=(18, 0.02, 0.02), sheath=(-0.25, -0.10, -1), wind=(0, 0.4, 0.2))),
        (7, P(pel=(0, 0.18, 0.70), py=-6, pp=-66, cp=-18, hp=-66, RF=(0.16, 0.88, 0.62), LF=(-0.15, 0.92, 0.66), Rt=-8, Lt=0, Rp=-34, Lp=-34, RK=(0.25, 0.3, 1), LK=(-0.25, 0.3, 1), face=(0, 0.5, 0.9),
            RH=(0.58, -0.40, 0.50), sw=(0.88, -0.44, 0.12), LH=(-0.54, -0.40, 0.54), **_SPREAD, sheath=(-0.50, -0.25, -0.95), wind=(0, -0.8, -0.2))),
        (10, P(pel=(0, 0.15, 0.76), py=-14, pp=-30, cp=-22, hp=-30, RF=(0.18, 0.46, 0.16), LF=(-0.15, 0.58, 0.16), Rt=-20, Lt=0, Rp=-26, Lp=-20,
            RH=(0.62, -0.38, 0.88), sw=(0.82, -0.56, 0.02), LH=(-0.56, -0.32, 0.96), **back, sheath=(-0.35, -1, -0.10), wind=(0, -0.8, 0.5))),
        (13, P(pel=(0, 0.06, 0.58), py=-24, cy=-4, pp=6, cp=12, hp=4, RF=(0.20, 0.16, 0), LF=(-0.15, 0.37, 0), Rt=-34, Lt=-2,
            RH=(0.62, -0.24, 0.78), sw=(0.78, -0.62, -0.12), LH=(-0.46, 0.12, 0.90), **back, wind=(0, -0.3, 0.7))),
        (16, P(pel=(0, 0.01, 0.54), py=-32, cy=-7, pp=20, cp=22, hp=2, RF=(0.21, -0.14, 0.09), LF=(-0.14, 0.36, 0), Rt=-42, Lt=-4, Rp=-20,
            RH=(0.54, -0.20, 0.62), sw=(0.72, -0.66, -0.22), LH=(-0.28, 0.36, 0.70), **back, wind=(0, -0.1, 0.3))),
        (19, but(READY, pel=(0, -0.03, 0.64), pp=16, cp=16, RH=(0.45, -0.20, 0.66), LH=(-0.25, 0.41, 0.74))),
    ], [], start=COILED)  # fmt: skip


# ---- rolling away on the floor. Both fighters; only what arms, sword and hat do is their own.
# The rules carry them `ROLL_SPEED` metres a tick. These poses are spots of the arena, seen from where the roll began, so
# what lies or stands on the floor stays where it is until it is lifted.
ROLL_SPEED, ROLL_GOES, ROLL_TICKS = 12.0 / 60, 19, 26  # as `floor_roll` in assets/robots; the first tick passes before the first picture


def on_toe(spot, up):
    """Ahead and up for a foot whose toe stays on the floor while its heel comes up by so many degrees."""
    a = np.radians(up)
    return spot + TOE[0] * (1 - np.cos(a)) - TOE[1] * np.sin(a), TOE[0] * np.sin(a) + TOE[1] * (1 - np.cos(a))


def rolls(P, ready, over, out, legs, wide, rise=(0, 0)):
    """The two ways to roll. Back over the shoulders: pushed off with both hands, legs first through the air, and down on
    his feet with his eyes on the enemy. Forwards: up over his feet and on (`legs`). `over` and `out` say what else is in each pose,
    `rise` how much higher his hips are as he goes over, so that a hat clears the floor."""
    end = ROLL_SPEED * ROLL_GOES

    def key(t, y, z, pp, cp, hp, right, left, soles, **k):
        a = np.radians(pp)
        knee = (np.cos(a), -np.sin(a))  # they bend to the front of his hips
        feet = dict(RF=(wide, *right), LF=(-wide, *left), Rt=0, Lt=0, Rp=soles, Lp=soles, RK=(0.28, *knee), LK=(-0.28, *knee))
        return t, dict(pel=(0, y, z), pp=pp, cp=cp, hp=hp, **{**feet, **k})

    def there(way, turned):
        """His stance where the roll ends, after a full turn over."""
        far = {n: (ready[n][0], ready[n][1] + way * end, ready[n][2]) for n in ("pel", "RH", "LH", "RF", "LF")}
        return but(ready, **far, pp=ready["pp"] + turned, hp=ready["hp"] + turned, Rp=ready["Rp"] + turned, Lp=ready["Lp"] + turned)

    def clip(way, turned, body, more):
        last = there(way, turned)
        stands = lambda s: {n: last[n] for n in (s + "F", s + "t", s + "p")}
        for t, q in body:
            q.update({n: x for s in q.pop("on", "") for n, x in stands(s).items()})
        names = {n for _, q in body for n in q} | {"hy"}
        moves = [(t, {n: q[n] for n in names}) for t, q in (*((t, P(**q)) for t, q in body), (ROLL_TICKS, last))]
        rest = [*((t, P(**q)) for t, q in more.items()), (ROLL_TICKS, last)]

        def pose(t):
            q, gone = {**through(rest, t), **through(moves, t)}, way * ROLL_SPEED * min(t, ROLL_GOES)
            return but(q, **{n: (q[n][0], q[n][1] - gone, q[n][2]) for n in ("pel", "RH", "LH", "RF", "LF")})

        return pose

    turn = dict(py=ready["py"], cy=ready["cy"])
    back = [
        key(0, 0, 0.15, -96, 12, -76, (0.34, 0.34), (0.30, 0.38), 8),
        key(2.5, -0.06, 0.38 + rise[0], -146, 40, -84, (-0.30, 0.80), (-0.24, 0.84), 60),
        key(4.5, -0.44, 0.78 + rise[1], -186, 26, -140, (-0.92, 1.12), (-0.80, 1.22), 150),
        key(6.5, -0.90, 1.05, -218, 18, -206, (-1.55, 1.00), (-1.45, 1.20), 215),
        key(8.5, -1.42, 1.00, -254, 8, -290, (-2.10, 0.62), (-2.05, 0.80), 268),
        key(11.5, -2.12, 0.80, -306, 2, -346, (-2.62, 0.24), (-2.80, 0.22), 330),
        key(13.4, -2.60, 0.62, -330, 9, -353, (-3.12, 0.22), (-3.44, 0.10), 350, py=0.4 * ready["py"]),
        key(14.5, -2.84, 0.56, -340, 14, -354, (-3.40, 0.16), (0, 0), 360, py=0.6 * ready["py"], on="L"),
        key(17.5, -3.46, 0.50, -346, 20, -354, (0, 0), (0, 0), 360, py=0.9 * ready["py"], cy=ready["cy"], on="LR"),
        key(20.5, -end - 0.10, 0.56, -346, 18, -355, (0, 0), (0, 0), 360, **turn, on="LR"),
    ]
    front = [
        key(0, 0, 0.15, -96, 12, -76, (0.34, 0.34), (0.30, 0.38), 8),
        key(2.5, 0.02, 0.20, -46, 34, -30, (0.40, 0), (0.34, 0.04), 0),
        key(4.5, 0.24, 0.42, 4, 40, 10, (0.40, 0), (0.44, 0), 0),
        key(6.5, 0.78, 0.60, 46, 24, 30, on_toe(0.40, 40), (0.70, 0.26), -40),
        *legs(key, turn),
    ]
    return clip(-1, -360, back, over), clip(1, 360 * round(front[-1][1]["pp"] / 360), front, out)


def _leap(key, turn):
    """On from there in one long low leap, as in his dash."""
    return [
        key(9, 1.50, 0.66, 66, 6, 22, (0.72, 0.42), (1.10, 0.34), -70, LK=(-0.28, 0.8, -0.5)),
        key(12, 2.36, 0.64, 56, 8, 12, (1.72, 0.44), (2.70, 0.30), -40, LK=(-0.28, 0.8, 0.5)),
        key(14.5, 3.02, 0.58, 34, 12, 6, (2.46, 0.34), (3.74, 0.20), -10, LK=(-0.28, 0.7, 0.7)),
        key(17, 3.52, 0.50, 18, 20, 4, (3.00, 0.14), (0, 0), -20, py=0.6 * turn["py"], cy=turn["cy"], LK=(-0.28, 0.9, 0.2), on="L"),
        key(20.5, 3.86, 0.54, 14, 18, 3, (0, 0), (0, 0), 0, **turn, on="LR"),
    ]


def _rolls():
    flat, loose, back = dict(sheath=_ALONG), dict(sheath=(-0.30, -0.10, -1)), dict(RE=(0.7, -0.7, -0.2), LE=(-0.7, -0.7, -0.2))
    trails = dict(RE=(0.4, 0.25, 0.9), LE=(-0.7, -0.7, -0.2))  # the sword arm
    palms = dict(RH=(0.52, -0.66, 0.09), sw=(0.96, -0.26, 0.03), LH=(-0.47, -0.66, 0.09))
    over = {
        0: dict(RH=(0.58, -0.50, 0.08), RE=(0.6, -0.1, 1), sw=(0.98, 0.02, 0.01), LH=(-0.50, -0.62, 0.09), LE=(-0.6, 0.2, 1), hat=ON_FACE, **flat, wind=(0, 0, -0.3)),
        2.5: dict(**palms, RE=(0.6, 0, 1), LE=(-0.6, 0, 1), hat=(32, 0.03, 0.04), **flat, wind=(0, 0.2, -0.3)),
        4.5: dict(**palms, RE=(1, 0.3, 0.4), LE=(-1, 0.3, 0.4), hat=(30, 0.03, 0.04), **loose, wind=(0, 0.6, 0)),
        6.5: dict(**palms, RE=(1, 0.3, 0), LE=(-1, 0.3, 0), hat=(20, 0.02, 0.03), **loose, wind=(0, 0.8, 0)),
        8.5: dict(RH=(0.60, -0.80, 0.46), sw=(0.97, 0.20, 0.06), LH=(-0.54, -0.76, 0.48), RE=(1, -0.2, 0), LE=(-1, -0.2, 0), hat=(10, 0.01, 0.01), **loose, wind=(0, 0.9, 0)),
        11.5: dict(RH=(0.66, -1.72, 0.86), sw=(0.96, -0.18, 0.20), LH=(-0.58, -1.56, 1.00), **back, sheath=(-0.20, -0.80, -0.60), wind=(0, 0.8, 0.2)),
        14.5: dict(RH=(0.66, -2.84, 0.86), sw=(0.86, -0.50, 0.08), LH=(-0.52, -2.44, 1.02), **back, wind=(0, 0.6, 0.3)),
        17.5: dict(RH=(0.58, -3.62, 0.68), sw=(0.76, -0.62, -0.18), LH=(-0.38, -3.02, 0.86), **back, wind=(0, 0.3, 0.3)),
        20.5: dict(RH=(0.46, -4.02, 0.64), sw=(0.68, -0.67, -0.30), LH=(-0.27, -3.40, 0.74), LE=(-0.7, -0.6, -0.3)),
    }  # fmt: skip
    out = {
        0: over[0],
        2.5: dict(RH=(0.42, -0.22, 0.13), RE=(0.9, -0.5, 0.3), sw=(0.98, -0.10, 0.02), LH=(-0.38, -0.22, 0.13), LE=(-0.9, -0.5, 0.3), hat=(10, 0.01, 0.01), sheath=(-0.50, -0.60, -0.40), wind=(0, -0.6, 0.1)),
        4.5: dict(RH=(0.54, 0.22, 0.50), RE=(0.7, -0.3, 0.6), LE=(-0.7, -0.7, -0.2), sw=(0.88, -0.46, 0.06), LH=(-0.40, 0.62, 0.62), wind=(0, -0.8, 0.2)),
        6.5: dict(RH=(0.52, 0.84, 0.70), **trails, sw=(0.66, -0.74, 0.10), LH=(-0.36, 1.36, 0.86), wind=(0, -1.0, 0.2)),
        9: dict(RH=(0.50, 1.64, 0.76), **trails, sw=(0.48, -0.87, 0.06), LH=(-0.40, 2.12, 0.92), wind=(0, -1.0, 0.2)),
        12: dict(RH=(0.50, 2.50, 0.78), **trails, sw=(0.52, -0.85, 0), LH=(-0.44, 2.90, 0.94), wind=(0, -1.0, 0.2)),
        14.5: dict(RH=(0.52, 3.10, 0.76), **trails, sw=(0.60, -0.79, -0.08), LH=(-0.44, 3.44, 0.96), wind=(0, -0.8, 0.3)),
        17: dict(RH=(0.52, 3.50, 0.66), RE=(0.5, -0.4, 0.5), LE=(-0.7, -0.7, -0.2), sw=(0.68, -0.70, -0.20), LH=(-0.36, 3.94, 0.84), wind=(0, -0.4, 0.4)),
        20.5: dict(RH=(0.46, 3.64, 0.64), sw=(0.70, -0.66, -0.28), LH=(-0.27, 4.24, 0.74), LE=(-0.7, -0.6, -0.3)),
    }  # fmt: skip
    return rolls(P, READY, over, out, _leap, 0.15, rise=(0.08, 0.24))


def _burst():
    """Breaking out of a combo: he balls up and throws everything open at once."""
    return _reel((4, 0, 16), [
        (0, P(pel=(0, -0.06, 0.60), py=-40, cy=-14, pp=20, cp=32, hp=24, **LOW, RH=(0.34, 0.14, 0.86), sw=(0.72, -0.40, -0.56), LH=(-0.10, 0.34, 1.02), wind=(0, 0, -0.6))),
        (3.5, P(pel=(0, 0, 0.88), py=-8, cy=0, pp=-6, cp=-22, hp=-16, RF=tiptoe(0.30, -0.36, -20), LF=tiptoe(-0.25, 0.32, -12), Rt=-50, Lt=14, Rp=-20, Lp=-12,
            RH=(0.68, 0.06, 1.24), sw=(0.94, -0.12, 0.30), LH=(-0.64, 0.04, 1.28), LE=(-0.4, -0.8, -0.4), wind=(0, -1.0, 0.1))),
        (9, P(pel=(0, -0.03, 0.78), py=-18, cy=-4, pp=0, cp=-10, hp=-6, RF=(0.27, -0.38, 0), LF=(-0.21, 0.33, 0), Rt=-50, Lt=8,
            RH=(0.70, -0.06, 1.08), sw=(0.94, -0.32, 0.10), LH=(-0.62, 0.06, 1.12), LE=(-0.5, -0.8, -0.4), wind=(0, -0.7, 0.0))),
    ])  # fmt: skip


_knockdown, _knocked_out = _down()
HURT = {
    "block_stun": _blocked(1), "block_stun_2": _blocked(-1), "guard_down": _lowered(), **_hits(), "guard_broken": _broken(), "launched": _launched(), "falling": _falling(),
    "knockdown": _knockdown, "knocked_out": _knocked_out, "get_up": _up(), "burst": _burst(), "shocked": _shocked(), "wired": _wired(),
}  # fmt: skip
_back, _front = _rolls()
ROLLS = {"floor_roll": _back, "floor_roll_front": _front}  # functions of the tick
# Ticks at the start and at the end of a clip that always play at normal speed.
FIT = {"block_stun": (4, 5), "hit_stun": (9, 6), "guard_broken": (14, 10), "knockdown": (16, 10), "shocked": SHOCKED_FIT}
