"""How Vex guards, takes a hit, falls and gets up again. Drawn like her moves (vex_moves.py): poses at ticks.

As with Striker (striker_hurt.py) the rules decide how long most of these last, so `FIT` says which ticks at the start
and at the end of a clip play at normal speed. In a fall she faces whoever hit her, so she goes over backwards.
"""

from fx import at
from rig import np
from striker_hurt import ROLL_TICKS, SHOCKED_FIT, rolls, trembling
from striker_moves import but, tiptoe
from vex_moves import FEET, READY, P, _move, moved

FIT = {"block_stun": (4, 5), "hit_stun": (9, 6), "guard_broken": (14, 10), "knockdown": (16, 10), "shocked": SHOCKED_FIT}


def _reel(n, keys):
    """From the pose in which the blow throws her, back into her stance."""
    return _move(n, keys[1:], start=keys[0][1])


# ---- guard: both forearms crossed before her face, open hands, the elbows out where they can be seen from behind
GUARD_TICKS = 96
CROSSED = dict(RE=(0.9, 0.2, -0.9), LE=(-0.9, 0.2, -0.9), Ro=0.85, Lo=0.85)
GUARD = P(pel=(0.01, -0.11, 0.69), py=-24, cy=2, pp=8, cp=12, hp=10, **FEET, RH=(-0.08, 0.29, 1.43), LH=(0.12, 0.34, 1.41), **CROSSED, wind=(0, -0.42, -0.05))


def guard(k):
    """Holding it, k from 0 to 1 and round again: her weight rolls and the arms float after it, as in her stance."""
    sway, breath = np.sin(2 * np.pi * k), (1 - np.cos(4 * np.pi * k)) / 2
    late, circle = np.sin(2 * np.pi * (k - 0.1)) + np.sin(0.2 * np.pi), 0.030 * np.cos(2 * np.pi * (k - 0.1)) - 0.030 * np.cos(0.2 * np.pi)
    q = GUARD
    return but(
        q, pel=moved(q["pel"], 0.030 * sway, 0.020 * sway, -0.028 * breath), py=q["py"] + 3 * sway, pr=q["pr"] + 2.5 * sway, cp=q["cp"] + 2 * breath, hy=q["hy"] - 2.5 * sway,
        RH=moved(q["RH"], 0.030 * late, 0.012 * late, -0.022 * breath + circle), LH=moved(q["LH"], 0.030 * late, 0.010 * late, -0.022 * breath + circle),
    )  # fmt: skip


def _blocked(way):
    """A blow on her arms: they give and carry it off to one side, her back leg takes the weight. `way` is 1 when it drives her to her right."""
    q = GUARD
    hit = but(
        q, pel=(0.05 * way, -0.25, 0.57), py=q["py"] - 14 * way, cy=q["cy"] - 10 * way, pp=2, cp=22, cr=8 * way, hp=20, hr=9 * way, hy=q["hy"] + 16 * way,
        RH=moved(q["RH"], 0.05 * way, -0.16, -0.14), LH=moved(q["LH"], 0.05 * way, -0.18, -0.12), Ro=0.5, Lo=0.5, wind=(0.2 * way, 0.5, 0.1),
    )  # fmt: skip
    push = but(q, pel=(-0.01 * way, -0.06, 0.67), py=q["py"] + 4 * way, cp=15, RH=moved(q["RH"], 0, 0.06, 0.02), LH=moved(q["LH"], 0, 0.06, 0.02), Ro=1.0, Lo=1.0)
    return dict(k="vex", n=(0, 0, 16), keys=[(0, hit), (3, but(hit, pel=(0.06 * way, -0.28, 0.55))), (10, push), (16, GUARD)], cuts=[], span=4.0)


def _lowered():
    """Out of the guard: the arms open and sink, each on its own side, into her stance."""
    return _move((0, 0, 14), [
        (4, P(pel=(0.01, -0.10, 0.70), py=-29, cy=-2, pp=7, cp=11, hp=7, **FEET, RH=(0.10, 0.36, 1.24), LH=(-0.06, 0.44, 1.28), RE=(1, -0.2, -0.4), LE=(-1, 0.1, -0.5), Ro=0.95, Lo=0.95)),
        (8, P(pel=(0.01, -0.09, 0.72), py=-36, cy=-7, pp=6, cp=10, pr=-2, cr=3, hp=6, **FEET, RH=(0.24, 0.28, 1.06), LH=(-0.22, 0.48, 1.16), RE=(0.9, -0.6, -0.4), LE=(-0.9, 0, -0.7), Ro=0.8, Lo=0.95)),
    ], start=GUARD)  # fmt: skip


# ---- hit on her feet: the blow whips her round, the hair flies after it, she folds over it and flows back up
_DAZED = dict(Ro=0.7, Lo=0.7)
_FLAT = 2.0  # how far the fingers bend back when the palm carries her: they lie on the floor, not in it


def _hits():
    M = {}
    M["hit_stun_2"] = _reel((9, 0, 17), [  # thrown to her left
        (0, P(pel=(-0.09, -0.14, 0.79), py=-58, cy=-26, pp=-14, cp=-18, pr=-6, cr=-14, hp=-28, hr=-18, hy=10, RF=(0.18, -0.38, 0), LF=(-0.12, 0.33, 0.04), Rt=-52, Lt=-6, Lp=14,
            RH=(0.42, 0.08, 1.24), RE=(0.9, -0.5, 0.1), LH=(-0.34, 0.34, 1.32), LE=(-0.9, -0.2, -0.3), **_DAZED, wind=(0.7, 0.5, 0.1))),
        (3.5, P(pel=(-0.13, -0.24, 0.70), py=-66, cy=-30, pp=-10, cp=-22, pr=-8, cr=-17, hp=-32, hr=-22, hy=4, RF=(0.19, -0.40, 0), LF=(-0.10, 0.20, 0.13), Rt=-54, Lt=-12, Lp=-14,
            RH=(0.44, 0.02, 1.26), RE=(0.9, -0.4, 0.3), LH=(-0.40, 0.24, 1.36), LE=(-0.9, -0.3, 0), **_DAZED, wind=(0.8, 0.4, 0.1))),
        (9, P(pel=(-0.05, -0.16, 0.60), py=-50, cy=-10, pp=18, cp=28, cr=-4, hp=40, hr=-5, hy=28, RF=(0.19, -0.42, 0), LF=(-0.15, 0.24, 0), Rt=-52, Lt=-6,
            RH=(0.34, 0.10, 0.70), RE=(0.9, -0.8, 0), LH=(-0.12, 0.34, 0.82), LE=(-0.9, -0.2, -0.1), **_DAZED, wind=(-0.2, 0.2, -0.2))),
        (17, P(pel=(0.01, -0.10, 0.63), py=-45, cy=-11, pp=14, cp=20, cr=1, hp=22, hy=38, RF=(0.18, -0.40, 0), LF=(-0.13, 0.30, 0.02), Rt=-53, Lt=-6,
            RH=(0.33, 0.12, 0.80), RE=(0.8, -0.9, -0.2), LH=(-0.24, 0.42, 0.92), LE=(-0.9, -0.2, -0.4), **_DAZED)),
    ])  # fmt: skip
    M["hit_stun"] = _reel((9, 0, 17), [  # thrown to her right
        (0, P(pel=(0.09, -0.12, 0.79), py=-4, cy=26, pp=-14, cp=-16, pr=6, cr=14, hp=-28, hr=18, hy=20, RF=(0.18, -0.38, 0.02), LF=(-0.13, 0.35, 0), Rt=-44, Lt=4, Rp=-14,
            RH=(0.42, 0.24, 1.22), RE=(0.9, -0.2, -0.4), LH=(-0.40, -0.10, 1.12), LE=(-0.7, -0.7, 0.2), **_DAZED, wind=(-0.7, 0.5, 0.1))),
        (3.5, P(pel=(0.13, -0.22, 0.70), py=4, cy=32, pp=-10, cp=-20, pr=8, cr=17, hp=-32, hr=22, hy=26, RF=(0.21, -0.48, 0.12), LF=(-0.14, 0.35, 0), Rt=-44, Lt=8, Rp=-36,
            RH=(0.50, 0.18, 1.28), RE=(0.9, -0.2, 0.2), LH=(-0.38, -0.28, 1.16), LE=(-0.7, -0.7, 0.3), **_DAZED, wind=(-0.8, 0.4, 0.1))),
        (9, P(pel=(0.05, -0.16, 0.60), py=-18, cy=6, pp=18, cp=28, cr=4, hp=40, hr=5, hy=-2, RF=(0.21, -0.52, 0), LF=(-0.13, 0.36, 0), Rt=-50, Lt=-2,
            RH=(0.30, 0.26, 0.72), RE=(0.9, -0.6, 0), LH=(-0.28, 0.16, 0.78), LE=(-0.8, -0.7, 0), **_DAZED, wind=(0.2, 0.2, -0.2))),
        (17, P(pel=(0.01, -0.10, 0.63), py=-36, cy=-6, pp=14, cp=20, cr=2, hp=22, hy=28, RF=(0.19, -0.45, 0.02), LF=(-0.12, 0.35, 0), Rt=-53, Lt=-5,
            RH=(0.31, 0.18, 0.82), RE=(0.8, -0.8, -0.2), LH=(-0.29, 0.34, 0.88), LE=(-0.9, -0.4, -0.3), **_DAZED)),
    ])  # fmt: skip
    M["hit_stun_back"] = _reel((9, 0, 17), [  # from behind: hips and chest fly forward, the head, the arms and the hair stay back
        (0, P(pel=(0, 0.14, 0.80), py=-28, cy=-4, pp=2, cp=-28, hp=-36, hy=18, RF=tiptoe(0.18, -0.38, -20), LF=(-0.12, 0.40, 0.05), Rt=-50, Lt=-6, Rp=-20,
            RH=(0.44, -0.20, 1.12), RE=(0.8, -0.6, 0.2), LH=(-0.40, -0.06, 1.16), LE=(-0.8, -0.6, 0.2), **_DAZED, wind=(0, -1.1, 0.2))),
        (3.5, P(pel=(0, 0.28, 0.71), py=-30, cy=-4, pp=6, cp=-26, hp=-34, hy=20, RF=tiptoe(0.18, -0.36, -30), LF=(-0.13, 0.58, 0.12), Rt=-46, Lt=-6, Rp=-30,
            RH=(0.48, -0.14, 1.20), RE=(0.8, -0.5, 0.3), LH=(-0.46, 0.00, 1.24), LE=(-0.8, -0.5, 0.3), **_DAZED, wind=(0, -1.1, 0.2))),
        (8, P(pel=(0, 0.24, 0.60), py=-34, cy=-6, pp=22, cp=26, hp=36, hy=28, RF=tiptoe(0.18, -0.36, -34), LF=(-0.13, 0.64, 0), Rt=-46, Lt=-6, Rp=-34,
            RH=(0.36, 0.36, 0.72), RE=(0.9, -0.6, 0), LH=(-0.22, 0.58, 0.82), LE=(-0.9, -0.3, 0), **_DAZED, wind=(0, 0.3, -0.1))),
        (17, P(pel=(0, 0.08, 0.62), py=-40, cy=-9, pp=15, cp=20, hp=22, hy=34, RF=tiptoe(0.18, -0.38, -12), LF=(-0.13, 0.50, 0.05), Rt=-50, Lt=-6, Rp=-12,
            RH=(0.32, 0.22, 0.80), RE=(0.8, -0.8, -0.2), LH=(-0.26, 0.50, 0.92), LE=(-0.9, -0.2, -0.4), **_DAZED)),
    ])  # fmt: skip
    return M


# ---- a shock: stiff from head to foot, arms and hair wide, trembling, until it lets go of her
def _shocked():
    """On her feet, where she stands; then her knees give and she catches herself."""
    stiff = P(pel=(0, -0.05, 0.80), py=-24, cy=6, pp=-6, cp=-24, hp=-32, hy=8, **FEET,
        RH=(0.56, 0.04, 1.42), RE=(0.7, -0.4, -0.7), LH=(-0.54, 0.06, 1.46), LE=(-0.7, -0.4, -0.7), Ro=1.4, Lo=1.4, fan=0.6, wind=(0, 0, 1.0))  # fmt: skip
    limp = P(pel=(0, -0.12, 0.58), py=-36, cy=-8, pp=16, cp=28, hp=38, hy=26, **FEET,
        RH=(0.30, 0.16, 0.74), RE=(0.9, -0.8, 0), LH=(-0.24, 0.36, 0.84), LE=(-0.9, -0.3, -0.1), **_DAZED, wind=(0, 0.2, -0.2))  # fmt: skip
    return _reel((40, 0, 0), [*trembling(stiff, 0, 24), (31, limp)])


def _wired():
    """Off the floor with her back in the wire: arms and legs wide."""
    hangs = P(pel=(0, 0, 0.88), py=0, cy=0, pp=-6, cp=-20, hp=-30, RF=(0.26, 0.02, 0.10), LF=(-0.24, 0.08, 0.12), Rt=-24, Lt=20, Rp=-50, Lp=-46,
        RH=(0.56, -0.12, 1.50), RE=(0.7, -0.5, -0.5), LH=(-0.54, -0.12, 1.54), LE=(-0.7, -0.5, -0.5), Ro=1.4, Lo=1.4, fan=0.8, wind=(0, 0, 1.2))  # fmt: skip
    return dict(k="vex", n=(32, 0, 0), keys=trembling(hangs, 0, 32), cuts=[], span=4.0)


# ---- guard broken: both arms are knocked apart, she staggers and drops to one knee, one palm on the floor
def _broken():
    def kneel(cp, hp, **k):
        """Sunk down on her back heel, the other hand on her knee."""
        return P(
            pel=(0.03, -0.32, 0.395), py=-24, cy=0, pp=20, pr=5, cp=cp, cr=16, hp=hp, hy=k.pop("hy", 10), RF=tiptoe(0.17, -0.46, -62), LF=(-0.15, 0.27, 0), Rt=-22, Lt=0, Rp=-62, RK=(0.12, 1, -0.5), LK=(-0.35, 1, 0.1),
            RH=(0.40, -0.04, 0.09), RE=(1, -0.5, 0.2), LH=(-0.21, 0.20, 0.55), LE=(-1, -0.2, 0.3), Ro=_FLAT, Lo=0.6, **k,
        )  # fmt: skip

    return _reel((14, 0, 36), [
        (0, P(pel=(0.01, -0.16, 0.81), py=-34, cy=-8, pp=-16, cp=-18, hp=-26, hy=28, RF=(0.18, -0.40, 0), LF=(-0.13, 0.34, 0.03), Rt=-52, Lt=-6, Lp=14,
            RH=(0.52, 0.10, 1.40), RE=(0.8, -0.4, -0.3), LH=(-0.40, 0.32, 1.46), LE=(-0.9, -0.2, -0.4), Ro=1.2, Lo=1.2, wind=(0, 0.6, 0.2))),
        (4.5, P(pel=(0.02, -0.30, 0.72), py=-36, cy=-10, pp=-12, cp=-16, hp=-22, hy=30, RF=(0.20, -0.58, 0.10), LF=(-0.13, 0.34, 0), Rt=-50, Lt=-6, Rp=-30,
            RH=(0.58, -0.10, 1.28), RE=(0.8, -0.4, -0.1), LH=(-0.52, 0.10, 1.36), LE=(-0.9, -0.2, 0), Ro=1.2, Lo=1.2, wind=(0, 0.6, 0.2))),
        (9, P(pel=(0.02, -0.27, 0.58), py=-28, cy=-2, pp=10, cp=14, hp=20, hy=18, RF=tiptoe(0.18, -0.50, -40), LF=(-0.14, 0.30, 0), Rt=-38, Lt=-3, Rp=-40, RK=(0.2, 0.9, -0.5),
            RH=(0.52, 0.08, 0.78), RE=(0.9, -0.6, 0), LH=(-0.42, 0.18, 0.92), LE=(-0.9, -0.4, 0), Ro=0.9, Lo=0.9)),
        (14, kneel(38, 48)),
        (21, kneel(35, 38, hy=14)),
        (28, kneel(38, 44, hy=2)),
        (36, kneel(34, 14, hy=16)),
        (43, P(pel=(0.01, -0.10, 0.62), py=-36, cy=-6, pp=14, cp=18, cr=3, hp=8, RF=(0.18, -0.46, 0.05), LF=(-0.13, 0.32, 0), Rt=-46, Lt=-3, Rp=-26,
            RH=(0.36, 0.22, 0.66), RE=(0.9, -0.8, 0), LH=(-0.26, 0.42, 0.88), LE=(-0.9, -0.2, -0.3), Ro=0.8, Lo=0.8)),
    ])  # fmt: skip


# ---- off her feet
_UP = dict(RK=(0.3, 0.25, 1), LK=(-0.3, 0.25, 1))
_SPREAD = dict(RE=(1, 0, 0.25), LE=(-1, 0, 0.25))


def _launched():
    """Thrown up and back in one long arch: arms, legs, silk and hair hang behind, then she tips over and turns loosely."""
    keys = [
        (0, P(pel=(0, 0, 0.84), py=-16, cy=-6, pp=-24, cp=-26, hp=-46, hr=6, hy=8, RF=(0.14, 0.00, 0.14), LF=(-0.12, 0.26, 0.18), Rt=-24, Lt=-4, Rp=-50, Lp=-42,
            RH=(0.46, 0.20, 1.00), RE=(0.9, -0.4, 0.1), LH=(-0.42, 0.30, 1.02), LE=(-0.8, -0.4, 0.1), **_DAZED, wind=(0, 0.3, -1.1))),
        (6, P(pel=(0, 0, 0.75), py=-10, cy=-6, pp=-46, cp=-24, hp=-68, hr=8, hy=4, RF=(0.15, 0.38, 0.18), LF=(-0.13, 0.58, 0.34), Rt=-10, Lt=0, Rp=-44, Lp=-34,
            RH=(0.50, 0.14, 1.02), RE=(1, -0.2, 0.2), LH=(-0.48, 0.18, 1.06), LE=(-0.9, -0.2, 0.2), **_UP, **_DAZED, fan=0.2, wind=(0, 0.5, -0.8))),
        (14, P(pel=(0, 0, 0.62), py=-5, cy=-4, pp=-76, cp=-22, hp=-100, hr=10, pr=4, RF=(0.17, 0.64, 0.44), LF=(-0.13, 0.62, 0.78), Rp=-34, Lp=-30,
            RH=(0.56, -0.34, 0.80), LH=(-0.50, -0.42, 0.78), **_SPREAD, **_UP, **_DAZED, fan=0.4, wind=(0, 0.4, -0.2))),
        (28, P(pel=(0, 0.04, 0.74), py=2, cy=-3, pp=-100, cp=-24, hp=-134, hr=8, pr=8, spin=6, RF=(0.18, 0.66, 0.66), LF=(-0.13, 0.42, 0.98), Rp=-40, Lp=-40,
            RH=(0.44, -0.68, 0.46), LH=(-0.36, -0.76, 0.42), **_SPREAD, **_UP, **_DAZED, fan=0.5, wind=(0, 0.2, 0.1))),
        (48, P(pel=(0, 0.06, 0.78), py=6, cy=-1, pp=-114, cp=-20, hp=-146, hr=2, pr=10, spin=16, RF=(0.17, 0.42, 1.12), LF=(-0.14, 0.54, 0.94), Rp=-44, Lp=-36,
            RH=(0.40, -0.72, 0.36), LH=(-0.42, -0.70, 0.38), **_SPREAD, **_UP, **_DAZED, fan=0.6, wind=(0, 0.1, 0.3))),
        (90, P(pel=(0, 0.08, 0.82), py=10, cy=2, pp=-128, cp=-12, hp=-152, hr=-6, pr=12, spin=30, RF=(0.17, 0.36, 1.28), LF=(-0.14, 0.14, 1.24), Rp=-36, Lp=-44,
            RH=(0.44, -0.64, 0.34), LH=(-0.34, -0.72, 0.30), **_SPREAD, **_UP, **_DAZED, fan=0.7, wind=(0, 0.1, 0.5))),
    ]  # fmt: skip
    return dict(k="vex", n=(90, 0, 0), keys=keys, cuts=[], span=4.0)


def _falling():
    """Coming down back first, hair, silk and limbs trailing above her."""
    loose = {**_UP, **_SPREAD, **_DAZED}
    keys = [
        (0, P(pel=(0, 0.02, 0.62), py=3, pp=-106, cp=-8, hp=-114, hr=4, pr=6, RF=(0.18, 0.46, 0.96), LF=(-0.14, 0.38, 1.04), Rp=-36, Lp=-40, RH=(0.50, -0.56, 0.62), LH=(-0.46, -0.58, 0.66), **loose, fan=0.7, wind=(0, 0.1, 0.9))),
        (8, P(pel=(0, 0.02, 0.44), py=2, pp=-102, cp=8, hp=-90, hr=2, pr=3, RF=(0.19, 0.42, 0.98), LF=(-0.16, 0.54, 0.84), Rp=-40, Lp=-34, RH=(0.52, -0.36, 0.72), LH=(-0.48, -0.42, 0.70), **loose, fan=0.9, wind=(0, 0.1, 1.3))),
        (40, P(pel=(0, 0.02, 0.40), py=-4, pp=-104, cp=12, hp=-86, hr=-3, pr=-3, RF=(0.19, 0.54, 0.80), LF=(-0.16, 0.38, 0.95), Rp=-34, Lp=-42, RH=(0.48, -0.34, 0.74), LH=(-0.50, -0.46, 0.66), **loose, fan=0.9, wind=(0, 0.1, 1.3))),
    ]  # fmt: skip
    return dict(k="vex", n=(40, 0, 0), keys=keys, cuts=[], span=4.0)


# Rolled up on her shoulders, knees over her face, both palms on the floor beside her head: loaded to spring up.
_PALMS = dict(RH=(0.30, -0.60, 0.09), LH=(-0.30, -0.60, 0.09), RE=(0.6, 0.1, 1), LE=(-0.6, 0.1, 1), Ro=_FLAT, Lo=_FLAT)
COILED = P(
    pel=(0, -0.08, 0.34), pp=-128, cp=34, hp=-70, RF=(0.12, -0.20, 0.72), LF=(-0.11, -0.14, 0.75), Rp=20, Lp=16, RK=(0.25, -1, 0.2), LK=(-0.25, -1, 0.2), **_PALMS, fan=0.6, wind=(0, 0, -0.3),
)  # fmt: skip


def _down():
    """Back on the floor: her legs fly up and drop, she bounces once and lies there with the hair spread round her. Then
    she stirs, draws both knees up and rolls back onto her shoulders."""
    lies = dict(**_DAZED, RE=(1, -0.4, 0.05), LE=(-0.6, 0.8, 0.05), fan=1, wind=(0, 0, -0.3))
    flat = P(
        pel=(0, 0, 0.115), py=0, cy=0, pp=-88, cp=-3, hp=-84, hr=0, hy=20, RF=(0.21, 0.76, 0.03), LF=(-0.17, 0.42, 0.01), Rt=-26, Lt=8, Rp=44, Lp=4, RK=(0.4, 0.2, 1), LK=(-0.35, 0.2, 1),
        RH=(0.50, -0.20, 0.075), LH=(-0.40, -0.74, 0.075), **lies,
    )  # fmt: skip
    fall = [
        (0, but(flat, pel=(0, 0, 0.24), pp=-102, cp=6, hp=-80, hy=0, RF=(0.19, 0.50, 0.76), LF=(-0.16, 0.44, 0.83), Rp=-26, Lp=-26, Rt=0, Lt=0, RH=(0.54, -0.34, 0.34), LH=(-0.48, -0.48, 0.34), wind=(0, 0.1, 0.9))),
        (2.5, but(flat, pel=(0, 0, 0.13), pp=-90, cp=-6, hp=-96, hy=4, RF=(0.20, 0.60, 0.62), LF=(-0.16, 0.54, 0.71), Rp=-24, Lp=-24, Rt=-4, Lt=0, RH=(0.54, -0.30, 0.08), LH=(-0.46, -0.62, 0.08), wind=(0, 0.1, 0.5))),
        (6, but(flat, pel=(0, 0.02, 0.23), pp=-95, cp=2, hp=-82, hy=8, RF=(0.21, 0.66, 0.50), LF=(-0.16, 0.62, 0.48), Rp=0, Lp=-6, Rt=-10, Lt=2, RH=(0.52, -0.26, 0.13), LH=(-0.43, -0.68, 0.12))),
        (10, but(flat, pel=(0, 0.01, 0.125), pp=-88, cp=-4, hp=-90, hy=14, RF=(0.21, 0.755, 0.09), LF=(-0.17, 0.56, 0.17), Rp=38, Lp=4, Rt=-20, Lt=6)),
        (13, but(flat, RF=(0.21, 0.755, 0.06), LF=(-0.17, 0.44, 0.03))),
        (16, flat),
    ]  # fmt: skip
    stir = [
        (26, but(flat, cp=-7, hy=40, hr=5, LK=(-0.7, 0.2, 1), LH=(-0.38, -0.75, 0.075), RH=(0.49, -0.23, 0.075))),
        (36, but(flat, cp=2, hy=6, hp=-80, RF=(0.18, 0.62, 0.03), Rp=26, Rt=-8, LF=(-0.15, 0.42, 0.01), Lt=2, LK=(-0.3, 0.2, 1), RH=(0.48, -0.36, 0.085), RE=(1, -0.3, 0.5), LH=(-0.38, -0.66, 0.08), LE=(-0.7, 0.5, 0.4), Ro=1.2, Lo=1.2)),
        (43, but(flat, pel=(0, -0.01, 0.15), pp=-96, cp=12, hp=-76, hy=0, RF=(0.14, 0.34, 0.34), LF=(-0.13, 0.30, 0.38), Rt=0, Lt=0, Rp=8, Lp=6, LK=(-0.3, 0.1, 1), RK=(0.3, 0.1, 1), **{**_PALMS, "RH": (0.38, -0.54, 0.12), "LH": (-0.34, -0.62, 0.12)}, fan=0.8)),
        (50, COILED),
    ]  # fmt: skip
    limp = [
        (26, but(flat, cp=-7, hy=44, hr=8, LF=(-0.19, 0.54, 0.01), Lp=10, LK=(-0.7, 0.2, 1))),
        (44, but(flat, cp=-5, hy=56, hr=12, LF=(-0.21, 0.73, 0.03), Lt=26, Lp=42, LK=(-0.8, 0.2, 1))),
        (60, but(flat, cp=-5, hy=58, hr=12, LF=(-0.21, 0.74, 0.03), Lt=28, Lp=44, LK=(-0.8, 0.2, 1))),
    ]  # fmt: skip
    of = lambda keys: dict(k="vex", n=(keys[-1][0], 0, 0), keys=keys, cuts=[], span=4.0)
    return of(fall + stir), of(fall + limp)


def _up():
    """Off the floor in one spring: both legs whip up and over, her palms push the floor away, she flies for a moment with
    her back arched and lands low, each foot where it stands in her stance. No foot moves again after that."""
    free = dict(RE=(0.8, -0.6, 0.1), LE=(-0.8, -0.6, 0.1), Ro=1.2, Lo=1.2)
    return _move((11, 0, 11), [
        (2.5, P(pel=(0, -0.09, 0.50), pp=-136, cp=20, hp=-72, RF=(0.12, 0.04, 1.24), LF=(-0.11, 0.09, 1.23), Rp=-20, Lp=-20, RK=(0.25, -0.8, 0.6), LK=(-0.25, -0.8, 0.6), **_PALMS, fan=0.6, wind=(0, 0.3, -0.3))),
        (4.8, P(pel=(0, 0.06, 0.66), pp=-104, cp=-2, hp=-84, RF=(0.13, 0.62, 1.06), LF=(-0.12, 0.68, 1.04), Rp=-36, Lp=-36, RK=(0.25, 0.1, 1), LK=(-0.25, 0.1, 1), **{**_PALMS, "Ro": 1.8, "Lo": 1.8}, fan=0.4, wind=(0, -0.3, -0.6))),
        (6.6, P(pel=(0, 0.13, 0.74), py=-6, pp=-66, cp=-20, hp=-58, RF=(0.14, 0.72, 0.56), LF=(-0.12, 0.84, 0.58), Rt=-10, Rp=-38, Lp=-34, RK=(0.25, 0.5, 0.9), LK=(-0.25, 0.5, 0.9), RH=(0.42, -0.54, 0.44), LH=(-0.42, -0.52, 0.48), RE=(0.9, -0.4, 0.3), LE=(-0.9, -0.4, 0.3), Ro=1.5, Lo=1.5, fan=0.2, wind=(0, -0.9, -0.4))),
        (8.6, P(pel=(0, 0.08, 0.74), py=-16, pp=-30, cp=-18, hp=-24, RF=(0.17, 0.02, 0.26), LF=(-0.12, 0.47, 0.18), Rt=-34, Lt=-2, Rp=-34, Lp=-16, RH=(0.54, -0.30, 0.94), LH=(-0.52, -0.20, 1.02), **free, fan=0.05, wind=(0, -0.8, 0))),
        (10.2, P(pel=(0.01, -0.01, 0.66), py=-25, cy=-3, pp=-6, cp=0, hp=-2, RF=moved(tiptoe(0.18, -0.38, -34), 0, 0.02, 0.05), LF=(-0.12, 0.35, 0.03), Rt=-52, Lt=-6, Rp=-34, Lp=-4, RH=(0.55, -0.16, 0.95), LH=(-0.51, 0.08, 1.05), **free, wind=(0, -0.5, 0.5))),
        (12, P(pel=(0.01, -0.05, 0.57), py=-32, cy=-6, pp=9, cp=13, cr=2, hp=4, **{**FEET, "RF": tiptoe(0.18, -0.38, -16), "Rp": -16}, RH=(0.52, -0.03, 0.82), LH=(-0.45, 0.30, 0.98), **{**free, "Ro": 1.1, "Lo": 1.1}, wind=(0, -0.2, 0.6))),
        (14.2, P(pel=(0.01, -0.07, 0.53), py=-38, cy=-8, pp=15, cp=19, cr=3, hp=5, **FEET, RH=(0.46, 0.04, 0.68), LH=(-0.38, 0.40, 0.88), RE=(0.9, -0.8, 0), LE=(-0.9, -0.3, -0.2), Ro=1.0, Lo=1.0, wind=(0, -0.2, 0.5))),
        (17, P(pel=(0.01, -0.08, 0.57), py=-42, cy=-10, pp=13, cp=16, cr=4, hp=6, **FEET, RH=(0.38, 0.09, 0.74), LH=(-0.31, 0.45, 0.96), RE=(0.8, -0.9, -0.1), LE=(-0.85, -0.2, -0.5), wind=(0, -0.4, 0.1))),
    ], start=COILED)  # fmt: skip


def _on(key, turn):
    """On from there head first: hands down, over her shoulders and up again in a long step."""
    return [
        key(8.5, 1.28, 0.74, 104, 44, 150, (0.86, 0.66), (0.98, 0.74), -110),
        key(10.5, 1.80, 0.62, 164, 42, 226, (1.52, 1.10), (1.62, 1.14), -190),
        key(12.5, 2.30, 0.17, 240, 34, 296, (2.36, 0.62), (2.42, 0.66), -290),
        key(14.5, 2.70, 0.34, 316, 44, 346, (2.94, 0), (3.02, 0), -360),
        key(16.5, 3.14, 0.52, 366, 34, 360, (2.94, 0), (3.58, 0.14), -360),
        key(18.5, 3.54, 0.58, 378, 20, 362, tiptoe(0, 2.96, -34)[1:], (0, 0), -394, py=0.6 * turn["py"], cy=turn["cy"], on="L"),
        key(20, 3.70, 0.59, 375, 18, 363, (3.22, 0.12), (0, 0), -380, py=0.85 * turn["py"], cy=turn["cy"], on="L"),
        key(21.5, 3.80, 0.60, 372, 17, 364, (0, 0), (0, 0), -360, **turn, on="LR"),
    ]


def _rolls():
    """Shift on the floor. Drawn like his (striker_hurt.py), but forwards she goes on rolling where he leaps."""
    free = dict(RE=(0.9, -0.6, 0), LE=(-0.9, -0.4, 0), Ro=1.1, Lo=1.1)
    palms = dict(RH=(0.30, -0.66, 0.09), LH=(-0.30, -0.66, 0.09), Ro=_FLAT, Lo=_FLAT)
    near = dict(RE=(1, 0, 0.3), LE=(-1, 0, 0.3), Ro=0.5, Lo=0.5, wind=(0, -0.8, 0.1))
    over = {
        0: dict(RH=(0.44, -0.46, 0.20), LH=(-0.36, -0.62, 0.14), RE=(0.6, 0.1, 1), LE=(-0.6, 0.1, 1), Ro=_FLAT, Lo=_FLAT, fan=0.8, wind=(0, 0, -0.3)),
        2.5: dict(**palms, RE=(0.8, 0.1, 1), LE=(-0.8, 0.1, 1), fan=0.6, wind=(0, 0.2, -0.3)),
        4.5: dict(**palms, RE=(1, 0.3, 0.4), LE=(-1, 0.3, 0.4), fan=0.5, wind=(0, 0.6, 0)),
        6.5: dict(**palms, RE=(1, 0.3, 0), LE=(-1, 0.3, 0), fan=0.3, wind=(0, 0.8, 0)),
        8.5: dict(RH=(0.40, -0.74, 0.42), LH=(-0.40, -0.72, 0.46), RE=(1, -0.2, 0), LE=(-1, -0.2, 0), Ro=1.6, Lo=1.6, fan=0.1, wind=(0, 0.9, 0)),
        11.5: dict(RH=(0.52, -1.58, 0.90), LH=(-0.50, -1.50, 1.00), **free, wind=(0, 0.8, 0.2)),
        14.5: dict(RH=(0.52, -2.66, 0.90), LH=(-0.46, -2.42, 1.02), **free, wind=(0, 0.6, 0.3)),
        17.5: dict(RH=(0.46, -3.44, 0.72), LH=(-0.40, -3.08, 0.90), **free, wind=(0, 0.3, 0.3)),
        20.5: dict(RH=(0.38, -3.74, 0.74), LH=(-0.33, -3.40, 0.92), RE=(0.8, -0.9, -0.1), LE=(-0.85, -0.2, -0.5)),
    }  # fmt: skip
    out = {
        0: over[0],
        2.5: dict(RH=(0.36, -0.22, 0.12), RE=(0.9, -0.5, 0.3), LH=(-0.36, -0.20, 0.12), LE=(-0.9, -0.5, 0.3), Ro=_FLAT, Lo=_FLAT, fan=0.3, wind=(0, -0.6, 0.1)),
        4.5: dict(RH=(0.36, 0.56, 0.50), LH=(-0.36, 0.62, 0.56), RE=(1, 0, 0), LE=(-1, 0, 0), Ro=1.4, Lo=1.4, wind=(0, -0.8, 0.2)),
        6.5: dict(RH=(0.26, 1.38, 0.50), LH=(-0.26, 1.42, 0.54), RE=(1, 0.2, 0), LE=(-1, 0.2, 0), Ro=1.9, Lo=1.9, wind=(0, -0.9, 0.2)),
        8.5: dict(RH=(0.28, 1.70, 0.09), LH=(-0.28, 1.72, 0.09), RE=(1, 0.3, 0.3), LE=(-1, 0.3, 0.3), Ro=_FLAT, Lo=_FLAT, wind=(0, -0.8, 0.2)),
        10.5: dict(RH=(0.28, 1.72, 0.12), LH=(-0.28, 1.74, 0.12), **{**near, "Ro": 1.6, "Lo": 1.6}),
        12.5: dict(RH=(0.28, 2.20, 0.40), LH=(-0.28, 2.22, 0.42), **near),
        14.5: dict(RH=(0.34, 3.00, 0.50), LH=(-0.34, 3.04, 0.54), **near),
        16.5: dict(RH=(0.40, 3.46, 0.70), LH=(-0.38, 3.62, 0.80), **free, wind=(0, -0.7, 0.2)),
        18.5: dict(RH=(0.42, 3.72, 0.80), LH=(-0.36, 4.02, 0.94), **free, wind=(0, -0.4, 0.3)),
        21.5: dict(RH=(0.36, 3.86, 0.80), LH=(-0.32, 4.20, 0.96), RE=(0.8, -0.9, -0.1), LE=(-0.85, -0.2, -0.5)),
    }  # fmt: skip
    return rolls(P, READY, over, out, _on, 0.13)


def _burst():
    """Breaking out of a combo: she gathers herself and whirls once round, both palms thrown out wide, the hair flying."""
    near = dict(Rt=-24, Lt=0)
    wide = dict(RE=(0.6, -0.8, -0.2), LE=(-0.6, -0.8, -0.2), Ro=1.4, Lo=1.4)
    return _reel((4, 0, 16), [
        (0, P(pel=(0, -0.02, 0.60), py=14, cy=14, pp=16, cp=30, hp=20, RF=(0.13, -0.22, 0), LF=(-0.09, 0.18, 0), **near, RH=(-0.05, 0.36, 1.00), LH=(0.02, 0.34, 0.90), RE=(1, 0, -0.2), LE=(-1, 0, -0.2), Ro=0.3, Lo=0.3, wind=(0, 0, -0.5))),
        (3, P(spin=-55, pel=(0, 0, 0.80), py=0, cy=0, pp=4, cp=4, hp=0, RF=tiptoe(0.13, -0.16, -16), LF=tiptoe(-0.08, 0.13, -12), **near, Rp=-16, Lp=-12, RH=(0.46, 0.26, 1.18), LH=(-0.46, 0.26, 1.20), **wide, wind=(0.5, -0.8, 0.2))),
        (6.5, P(spin=-185, pel=(0, 0, 0.87), py=0, cy=0, pp=-2, cp=-10, hp=-8, RF=tiptoe(0.12, -0.12, -28), LF=tiptoe(-0.07, 0.10, -24), **near, Rp=-28, Lp=-24, RH=(0.68, 0.02, 1.30), LH=(-0.68, 0.06, 1.32), **wide, wind=(0.6, -0.8, 0.4))),
        (10.5, P(spin=-330, pel=(0, 0, 0.80), py=0, cy=0, pp=2, cp=0, hp=0, RF=(0.15, -0.24, 0.03), LF=(-0.09, 0.18, 0), **near, RH=(0.66, 0.04, 1.18), LH=(-0.64, 0.12, 1.20), **wide, wind=(0.5, -0.7, 0.3))),
        (13.5, P(spin=-360, pel=(0.01, -0.06, 0.64), py=-26, cy=-6, pp=10, cp=14, hp=6, **{**FEET, "LF": (-0.12, 0.30, 0.02)}, RH=(0.52, 0.02, 0.96), RE=(0.8, -0.9, 0), LH=(-0.50, 0.34, 1.02), LE=(-0.9, -0.4, -0.2), Ro=1.1, Lo=1.1, wind=(0.2, -0.4, 0.2))),
    ])  # fmt: skip


def clips():
    """name -> (step, loop, frames), like the basics in vex_moves.py."""
    knockdown, knocked_out = _down()
    moves = {
        "block_stun": _blocked(1), "block_stun_2": _blocked(-1), "guard_down": _lowered(), **_hits(), "guard_broken": _broken(), "launched": _launched(), "falling": _falling(),
        "knockdown": knockdown, "knocked_out": knocked_out, "get_up": _up(), "burst": _burst(), "shocked": _shocked(), "wired": _wired(),
    }  # fmt: skip
    out = {name: (1, 0, [(at(m, t), t / 60) for t in range(int(sum(m["n"])) + 1)]) for name, m in moves.items()}
    for name, pose in zip(("floor_roll", "floor_roll_front"), _rolls()):
        out[name] = (1, 0, [(pose(t), t / 60) for t in range(ROLL_TICKS + 1)])
    out["guard"] = (4, 1, [(guard(t / GUARD_TICKS), t / GUARD_TICKS) for t in range(0, GUARD_TICKS, 4)])
    return out
