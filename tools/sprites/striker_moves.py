"""How Striker moves: a quick, agile robot with a katana. What each move should look like: docs/MOVES.md.

A move is a list of poses at ticks after the press (60 Hz), joined smoothly. Its blow must land
between `startup` and `startup + active`. `cuts` are the ticks in which the blade leaves a streak
(from, to, and how many ticks it stays before it fades).

`RE` and `LE` say which way an elbow points, in arena directions. Where the chest turns under a hand that
stays, give the pose its own, or the elbow jumps to the other side of the arm.
"""

from fx import AHEAD, through
from poses import S, in_sheath, sole, two
from rig import COAT_OPENS, LEGS_FACE, np, nz, v
from striker_look import HAT, MOUTH, SHEATH

FACE_AHEAD = 80  # degrees the head turns at most to keep looking at the enemy


def P(two_hands=False, **k):
    """A pose, one hand on the sword unless said otherwise. Every pose has the same entries, so any two blend."""
    q = S(
        True,
        **{
            **dict(
                pr=0,
                cr=0,
                hr=0,
                Rp=0,
                Lp=0,
                RK=(0.25, 1, 0.1),
                LK=(-0.25, 1, 0.1),
                LE=(-0.7, -0.5, -0.6),
                LH=(-0.40, -0.10, 1.04),
                tail=0.60,
                part=COAT_OPENS,
                grip=float(two_hands),
                held=0.0,
                sheath=SHEATH,
                mouth=MOUTH,
                face=LEGS_FACE,
                hat=HAT,
            ),
            **k,
        },
    )
    if two_hands:
        two(q)
    if "hy" not in k:
        q["hy"] = float(np.clip(-(q["py"] + 0.7 * q["cy"]), -FACE_AHEAD, FACE_AHEAD))
    return q


def sheathed(**k):
    """The sword in its sheath, the right hand on the grip and the left on the mouth of the sheath."""
    q = P(**k, held=1.0)
    return {**q, **in_sheath(q)}


def but(q, **k):
    """The same pose with a few things changed."""
    return {**q, **k}


def settle(start, pose, end, before, far=1.0):
    """The end of a cut without a dead stop. From the tick `start` until `end` the weight sinks, blade and hips
    drift on the way they came from `before`, and the free arm swings through."""

    def on(name, share, most):
        way = (np.asarray(pose[name], float) - before[name]) * share
        return way * min(1, most * far / (np.linalg.norm(way) + 1e-9))

    turn = float(np.sign(on("py", 1, 1)))
    x, y, z = pose["pel"]
    after = but(
        pose,
        pel=(x, y + 0.02 * far, z - 0.045 * far),
        py=pose["py"] + 8 * turn * far,
        cy=pose["cy"] + 6 * turn * far,
        cp=pose["cp"] + 4 * far,
        hy=pose["hy"] - 12 * turn * far,
        RH=tuple(np.array(pose["RH"]) + on("RH", 0.6, 0.10) - v(0, 0, 0.04 * far)),
        sw=tuple(nz(nz(pose["sw"]) + on("sw", 0.6, 0.34))),
        LH=tuple(np.array(pose["LH"]) + v(-0.03, 0.12 * turn, 0.07) * far),
    )
    return [(start, pose), (end, after)]


# Feet
def tiptoe(right, ahead, pitch):
    """Where a foot goes that stands on its toes."""
    return (right, ahead, float(sole(pitch)[0]))


LOW = dict(RF=(0.21, -0.40, 0), LF=(-0.14, 0.36, 0), Rt=-48, Lt=-4, Rp=0, Lp=0)
LUNGE = dict(RF=tiptoe(0.20, -0.56, -30), LF=(-0.12, 0.60, 0), Rt=-40, Lt=0, Rp=-30, Lp=0)
LUNGE_R = dict(RF=(0.14, 0.60, 0), LF=tiptoe(-0.18, -0.56, -30), Rt=0, Lt=40, Rp=0, Lp=-30)
TUCK = dict(RF=(0.13, 0.10, 0.52), LF=(-0.13, 0.22, 0.56), Rt=0, Lt=0, Rp=-20, Lp=-20)
SPLIT = dict(RF=(0.16, -0.46, 0.40), LF=(-0.12, 0.44, 0.44), Rt=-10, Lt=0, Rp=-55, Lp=0)
SPLIT_R = dict(RF=(0.14, 0.44, 0.44), LF=(-0.16, -0.46, 0.40), Rt=0, Lt=10, Rp=0, Lp=-55)

# Side-on and low, both arms hanging loose, the blade held back and away from the body.
READY = P(
    pel=(0, -0.04, 0.77), py=-36, pp=10, cy=-8, cp=10, **LOW,
    RH=(0.40, -0.20, 0.74), RE=(0.5, -1, -0.1), sw=(0.66, -0.68, -0.32), LH=(-0.24, 0.42, 0.82), LE=(-0.7, -0.6, -0.3),
)  # fmt: skip
# Loaded like a spring: Q, hold Q and hold R come out of it.
COIL = P(
    True, pel=(0.02, -0.08, 0.54), py=-52, pp=16, cy=-24, cp=20, **LOW,
    RH=(0.36, -0.10, 0.62), sw=(0.62, -0.74, -0.18), wind=(0, -0.35, 0.10),
)  # fmt: skip
# Side-on, the blade level beside the head, the free hand along it: the aim of the power thrust.
AIM = P(
    pel=(-0.04, -0.16, 0.64), py=-64, pp=6, cy=-14, cp=4, RF=(0.20, -0.56, 0), LF=(-0.10, 0.40, 0), Rt=-70, Lt=0,
    RH=(0.36, -0.36, 1.28), sw=(0.02, 1, 0.03), LH=(0.16, 0.36, 1.30), LE=(-0.6, 0.2, -0.8), RE=(0.8, -0.6, 0.3),
)  # fmt: skip

# Where one light strike hands over to the next: wound up for it, so nothing starts from a standstill.
DEEP = dict(RF=tiptoe(0.40, -0.58, -38), LF=(-0.13, 0.70, 0), Rt=-34, Lt=0, Rp=-38, Lp=0)  # a long step in, the back foot dragging out to the side
_1 = P(  # after L: twisted to the left, the blade hanging behind him
    pel=(-0.06, 0.12, 0.60), py=54, cy=34, pp=12, cp=24, cr=-10, **DEEP,
    RH=(-0.42, 0.14, 0.78), sw=(-0.62, -0.30, -0.72), LH=(-0.56, -0.32, 1.12),
)  # fmt: skip
_2 = P(  # after L L: twisted to the right, sinking, the blade behind his shoulder
    pel=(0.02, 0.06, 0.66), py=-58, cy=-34, pp=10, cp=14, RF=(0.15, 0.44, 0), LF=tiptoe(-0.18, -0.46, -34), Rt=0, Lt=34, Lp=-34,
    RH=(0.50, -0.30, 1.22), sw=(0.46, -0.88, -0.06), LH=(-0.20, 0.42, 1.12),
)  # fmt: skip
_3 = P(  # after L L L: landed low, the blade level on the left
    pel=(0, 0.06, 0.58), py=42, cy=34, pp=10, cp=20, spin=360, RF=(0.24, -0.46, 0), LF=(-0.16, 0.44, 0), Rt=-48, Lt=-4,
    RH=(-0.42, 0.20, 0.96), sw=(-0.92, -0.38, 0.02), LH=(-0.46, -0.32, 1.10),
)  # fmt: skip
_out = dict(RH=(0.54, 0.10, 1.20), sw=(0.98, 0.18, 0.04), LH=(-0.52, -0.06, 1.18), LE=(-0.4, -0.9, -0.2))
_air = dict(wind=(0, -0.5, 0.35))
_A1 = P(  # the end of air L: lying on his left side in the air, the blade hanging behind him
    pel=(0, 0, 0.86), py=48, cy=30, pp=16, cp=14, tip=-30, RF=(0.20, -0.44, 0.24), LF=(-0.10, 0.20, 0.36), Rt=-20, Lt=0, Rp=-58, Lp=-24, **_air,
    RH=(-0.46, 0.20, 1.02), sw=(-0.94, -0.28, -0.20), LH=(-0.52, -0.24, 1.14),
)  # fmt: skip


def _x_cut(t, start, **k):
    """Two crossing cuts within five ticks: high right to low left, then high left to low right."""
    leg = {**dict(pel=(0, 0.04, 0.82), cp=20, pp=12), **k}
    return [
        (t - 3.4, P(**{**leg, "py": -34, "cy": -26, "cp": -14, "pp": -6}, RH=(0.42, -0.04, 1.74), sw=(0.55, -0.62, 0.56))),
        (t - 0.6, P(**{**leg, "py": -12, "cy": -4}, RH=(0.32, 0.46, 1.46), sw=(0.62, 0.62, 0.50))),
        (t + 0.6, P(**{**leg, "py": 16, "cy": 14}, RH=(-0.10, 0.58, 1.02), sw=(-0.50, 0.80, -0.30))),
        (t + 1.6, P(**{**leg, "py": 32, "cy": 22}, RH=(-0.40, 0.26, 0.92), sw=(-0.92, 0.05, -0.38))),
        (t + 2.7, P(**{**leg, "py": 30, "cy": 26, "cp": 2, "pp": 0}, RH=(-0.34, 0.16, 1.66), sw=(-0.74, -0.10, 0.66))),
        (t + 3.7, P(**{**leg, "py": 8, "cy": 6}, RH=(-0.10, 0.56, 1.44), sw=(-0.50, 0.70, 0.50))),
        (t + 4.7, P(**{**leg, "py": -18, "cy": -14}, RH=(0.32, 0.50, 0.96), sw=(0.62, 0.68, -0.38))),
        (t + 6.0, P(**{**leg, "py": -36, "cy": -22, "cp": 26}, RH=(0.54, 0.10, 0.80), sw=(0.88, -0.10, -0.46))),
    ], [(t - 0.8, t + 1.8, 5.0), (t + 2.6, t + 6.0, 1.0)]  # fmt: skip


def _move(n, keys, cuts, start=READY, span=4.0):
    end = sum(n)
    first, last = keys[0][1], keys[-1][1]
    # The move before may have ended some full turns further on; those are over.
    start = {**start, **{k: start[k] - 360 * round((start[k] - first[k]) / 360) for k in ("spin", "flip")}}
    whole = {k: 360 * round(last.get(k, 0) / 360) for k in ("spin", "flip")}
    return dict(k="striker", n=n, keys=[(0, start), *keys, (end, but(READY, **whole))], cuts=cuts, span=span)


def _moves():
    M = {}
    M.update(_light_string())

    M.update(_heavies())

    M.update(_air_strikes())

    # ---- skills
    M.update(_uppercuts())
    M["razor_spin"] = _razor_spin()
    M["razor_spin_air"] = _razor_spin_air()
    M.update(_sonic_blades())
    M["blade_storm"] = _blade_storm()
    return M


# ---- dances: the body turns, and the blade whirls round it faster than it turns
# Where the sword hand is while the blade points to each side of the body: degrees from his right towards his
# front, then right, ahead and up from the middle of the shoulders. In front it cuts, behind it passes over his head.
_ROUND = [
    (0, (0.58, 0.06, 0.00)), (45, (0.42, 0.42, -0.04)), (90, (0.04, 0.58, -0.06)), (135, (-0.28, 0.42, 0.00)),
    (180, (-0.36, 0.14, 0.12)), (225, (-0.18, 0.00, 0.42)), (270, (0.08, -0.06, 0.50)), (315, (0.42, -0.08, 0.32)),
]  # fmt: skip


def _line(*points):
    """Values at ticks, joined smoothly: a function of the tick."""
    keys = [(t, {"x": float(x)}) for t, x in points]
    return lambda t: through(keys, float(np.clip(t, keys[0][0], keys[-1][0])))["x"]


_HAND = [(a + 360 * turn, dict(at=at)) for turn in (-1, 0, 1) for a, at in _ROUND]


def _whirl(ticks, body, spin, blade, lift=None, rise=None):
    """Keys for a dance. `body` are poses, `spin` how far he has turned, `blade` where the blade points seen from
    outside (90: at the enemy), `lift` moves the hand up, `rise` is how steeply the blade points up."""
    keys = []
    for t in np.arange(ticks[0], ticks[1] + 0.01, 1.0):
        q, turned = through(body, t), spin(t)
        a = (blade(t) - turned) % 360
        x, y, z = through(_HAND, a)["at"]
        up = rise(t) if rise else 0.0
        side = float(np.cos(np.radians(a)))
        keys.append((float(t), but(
            q, spin=turned, py=q["py"] - 2 * side, cy=q["cy"] - 33 * side,
            RH=(x, y + q["pel"][1], q["pel"][2] + 0.46 + z + (lift(t) if lift else 0.0)),
            sw=tuple(nz((side, np.sin(np.radians(a)), up))),
        )))  # fmt: skip
    return keys


# The free arm: closed in front of the chest, or thrown wide.
def _free(height, wide):
    return dict(LH=(-0.20 - 0.36 * wide, 0.34 - 0.42 * wide, height + 0.36 + 0.12 * wide), LE=(-0.6, -0.5, -0.4))


SKATE = dict(RF=(0.70, -0.16, 0.05), LF=(-0.05, 0.07, 0), Rt=-70, Lt=0, Rp=0, Lp=0, LK=(-0.6, 1, 0.2), RK=(0.5, 0.6, 0.6))  # low, a leg swept out
CRANE = dict(RF=(0.12, 0.24, 0.50), LF=tiptoe(-0.03, 0.0, -36), Rt=0, Lt=0, Rp=-55, Lp=-36, RK=(0.35, 1, 0.6), LK=(-0.25, 1, 0.1))  # on one toe, a knee up


def _slant(a, tilt=36):
    """The blade on a slanted disc, high on the right and low on the left. 0: right, 90: at the enemy, 180: left."""
    a, tilt = np.radians(a), np.radians(tilt)
    return (float(np.cos(a) * np.cos(tilt)), float(np.sin(a)), float(np.cos(a) * np.sin(tilt)))


def _air_strikes():
    """The whole body goes with each cut. Air L tips him over to the left, air L L rolls him through to the right in one
    full turn, and in the X of air R each cut throws him to its own side. Every one ends with the blade low on the right."""
    M = {}
    reach = dict(RF=(0.22, -0.58, 0.26), LF=(-0.10, 0.12, 0.34), Rt=-20, Lt=0, Rp=-66, Lp=-34)  # one leg long behind him, the other knee drawn up
    M["air1"] = _move((7, 4, 16), [
        (2.8, P(pel=(0, 0, 0.88), py=-58, cy=-34, pp=2, cp=2, tip=12, **TUCK, **_air, RH=(0.50, -0.20, 1.40), sw=(0.50, -0.85, 0.14), LH=(-0.04, 0.50, 1.28))),
        (5.2, P(pel=(0, 0, 0.88), py=-34, cy=-24, pp=6, cp=6, tip=4, **{**TUCK, "RF": (0.18, -0.20, 0.42), "Rp": -40}, **_air, RH=(0.56, 0.08, 1.46), sw=_slant(-22, 12), LH=(-0.22, 0.42, 1.22))),
        (6.7, P(pel=(0, 0, 0.88), py=-4, cy=-6, pp=12, cp=12, tip=-10, **reach, **_air, RH=(0.42, 0.44, 1.34), sw=_slant(36, 12), LH=(-0.38, 0.18, 1.16))),
        (8.1, P(pel=(0, 0, 0.88), py=20, cy=14, pp=18, cp=16, tip=-26, **reach, **_air, RH=(0.0, 0.64, 1.22), sw=_slant(96, 12), LH=(-0.50, -0.06, 1.14))),
        (10.0, P(pel=(0, 0, 0.88), py=42, cy=28, pp=22, cp=18, tip=-40, **reach, **_air, RH=(-0.42, 0.38, 1.12), sw=_slant(168, 6), LH=(-0.54, -0.26, 1.16))),
        (13.4, P(pel=(0, 0, 0.88), py=52, cy=34, pp=22, cp=18, tip=-47, **reach, **_air, RH=(-0.48, 0.24, 1.08), sw=(-0.97, -0.22, -0.04), LH=(-0.52, -0.34, 1.20))),
        (20, _A1),
        (21.9, but(_A1, pel=(0, 0, 0.84), py=26, cy=18, tip=-19, RF=(0.21, -0.40, 0.24), LF=(-0.12, 0.26, 0.28), Rp=-44, Lp=-16, RH=(-0.20, 0.42, 0.96), sw=(-0.56, 0.78, -0.26), LH=(-0.50, -0.12, 1.08))),
        (23.6, P(pel=(0, 0, 0.80), py=6, cy=6, pp=12, cp=14, tip=-8, RF=(0.22, -0.36, 0.20), LF=(-0.13, 0.32, 0.20), Rt=-36, Lt=0, Rp=-30, Lp=-8, **_air, RH=(0.14, 0.46, 0.90), sw=(0.24, 0.90, -0.36), LH=(-0.46, 0.02, 1.00), LE=(-0.3, -0.4, -0.9))),
    ], [(5.4, 10.6)], span=5.0)  # fmt: skip

    # The hips roll from the left side to the right one while he turns, so the ring dips on both sides.
    level = dict(py=0, cy=0, hy=0)
    body = [
        (3, P(pel=(0, 0, 0.88), pp=14, cp=16, tip=-36, **level, **TUCK, **_air, **_free(0.88, 0.1))),
        (6, P(pel=(0, 0, 0.88), pp=10, cp=10, tip=-16, **level, **SPLIT, **_air, **_free(0.88, 0.5))),
        (9, P(pel=(0, 0, 0.88), pp=8, cp=8, tip=16, **level, **SPLIT, **_air, **_free(0.88, 1))),
        (11.6, P(pel=(0, 0, 0.87), pp=10, cp=10, tip=30, **level, RF=(0.18, -0.24, 0.32), LF=(-0.14, 0.14, 0.36), Rt=-20, Lt=0, Rp=-45, Lp=-20, **_air, **_free(0.87, 0.7))),
        (14, P(pel=(0, 0, 0.82), pp=11, cp=12, tip=20, **level, RF=(0.21, -0.36, 0.17), LF=(-0.14, 0.30, 0.16), Rt=-36, Lt=0, Rp=-32, Lp=-8, **_air, **_free(0.82, 0.6))),
        (16, P(pel=(0, 0, 0.77), pp=12, cp=14, tip=11, **level, RF=(0.22, -0.40, 0.10), LF=(-0.14, 0.36, 0.09), Rt=-42, Lt=0, Rp=-24, Lp=-4, **_air, **_free(0.78, 0.6))),
    ]  # fmt: skip
    turning = _line((3, 36), (5, 4), (8, -96), (11.5, -242), (14, -332), (16, -355))
    blade = _line((3, 200), (5, 166), (7.6, 90), (10.2, -72), (12.6, -234), (14.2, -344), (16, -394))
    lift = _line((3, 0.0), (8, 0.0), (13, 0.04), (16, -0.34))
    rise = _line((3, -0.3), (6, -0.1), (12, 0.0), (16, -0.25))
    descending = {**LOW, "RF": (0.21, -0.40, 0.05), "LF": (-0.14, 0.36, 0.03)}
    home = dict(RE=(0.4, -0.8, -0.6), sw=(0.72, -0.64, -0.26))
    M["air2"] = _move((7, 4, 16), [
        *_whirl((3, 16), body, turning, blade, lift, rise),
        (19.5, P(pel=(0, -0.02, 0.70), py=-40, cy=-16, pp=12, cp=15, tip=4, spin=-360, **descending, **_air, RH=(0.56, -0.24, 0.78), LH=(-0.40, 0.30, 0.98), **home)),
    ], [(5.4, 14.0)], start=_A1, span=6.0)  # fmt: skip

    # The X: high right to low left, then high left to low right. The legs swing against the arm.
    left = SPLIT_R
    near = dict(RF=(0.14, 0.30, 0.48), LF=(-0.15, -0.20, 0.48), Rt=0, Lt=5, Rp=-10, Lp=-40)
    far = dict(RF=(0.14, -0.12, 0.48), LF=(-0.12, 0.34, 0.50), Rt=-5, Lt=0, Rp=-40, Lp=-10)
    arch = dict(RF=(0.16, -0.40, 0.40), LF=(-0.10, -0.12, 0.32), Rt=-10, Lt=0, Rp=-62, Lp=-48)
    x = [
        (5.6, P(pel=(0, 0, 0.88), py=-36, cy=-28, pp=-8, cp=-14, tip=16, **arch, **_air, RH=(0.46, -0.02, 1.76), sw=(0.70, -0.30, 0.76), LH=(-0.24, 0.48, 1.42))),
        (7.5, P(pel=(0, 0, 0.88), py=-10, cy=-4, pp=4, cp=8, tip=2, **arch, **_air, RH=(0.32, 0.48, 1.48), sw=(0.74, 0.54, 0.46), LH=(-0.40, 0.22, 1.22))),
        (8.7, P(pel=(0, 0, 0.87), py=18, cy=14, pp=14, cp=20, tip=-14, **left, **_air, RH=(-0.10, 0.60, 1.06), sw=(-0.52, 0.84, -0.14), LH=(-0.52, -0.02, 1.14))),
        (9.8, P(pel=(0, 0, 0.87), py=34, cy=24, pp=16, cp=22, tip=-25, **left, **_air, RH=(-0.46, 0.28, 1.00), sw=(-0.98, 0.04, -0.12), LH=(-0.54, -0.22, 1.18))),
        (11.0, P(pel=(0, 0, 0.88), py=31, cy=26, pp=4, cp=4, tip=-20, **near, **_air, RH=(-0.38, 0.14, 1.58), sw=(-0.68, -0.12, 0.76), LH=(-0.54, -0.16, 1.10))),
        (12.0, P(pel=(0, 0, 0.88), py=9, cy=6, pp=10, cp=12, tip=-3, **TUCK, **_air, RH=(-0.12, 0.54, 1.46), sw=(-0.66, 0.58, 0.48), LH=(-0.52, 0.0, 1.06))),
        (13.0, P(pel=(0, 0, 0.86), py=-18, cy=-14, pp=18, cp=22, tip=14, **far, **_air, RH=(0.32, 0.50, 0.98), sw=(0.66, 0.74, -0.14), LH=(-0.46, 0.18, 1.08))),
        (14.3, P(pel=(0, 0, 0.84), py=-38, cy=-22, pp=22, cp=28, tip=25, **{**far, "RF": (0.16, -0.32, 0.36), "LF": (-0.10, 0.26, 0.28), "Lp": 0}, **_air, RH=(0.60, 0.12, 0.92), sw=(0.98, -0.10, -0.12), LH=(-0.40, 0.36, 1.10))),
        (18, P(pel=(0, 0, 0.80), py=-46, cy=-22, pp=22, cp=26, tip=18, **{**far, "RF": (0.19, -0.42, 0.20), "LF": (-0.12, 0.30, 0.10), "Rt": -24, "Rp": -36, "Lp": 0}, **_air, RH=(0.60, -0.12, 0.82), RE=(0.4, -0.7, -0.6), sw=(0.84, -0.50, -0.18), LH=(-0.36, 0.42, 1.06))),
        (24.5, P(pel=(0, -0.02, 0.68), py=-42, cy=-14, pp=14, cp=17, tip=5, **descending, **_air, RH=(0.56, -0.24, 0.74), LH=(-0.32, 0.40, 0.95), **home)),
    ]  # fmt: skip
    cuts = [(7.3, 10.0, 5.0), (10.9, 14.3, 1.0)]
    M["cross_slash"] = _move((8, 5, 18), [
        (3.0, P(pel=(0, 0, 0.88), py=-48, cy=-30, pp=-4, cp=-6, tip=12, **TUCK, **_air, RH=(0.54, -0.20, 1.46), sw=(0.54, -0.80, 0.28), LH=(-0.12, 0.50, 1.34))), *x,
    ], cuts, span=7.0)  # fmt: skip
    # Out of air L the blade comes up in front of him.
    M["cross_slash_a"] = _move((8, 5, 18), [
        (2.0, P(pel=(0, 0, 0.88), py=30, cy=18, pp=8, cp=8, tip=-18, **TUCK, **_air, RH=(-0.30, 0.46, 1.22), sw=(-0.66, 0.66, 0.36), LH=(-0.50, 0.0, 1.18))),
        (3.8, P(pel=(0, 0, 0.88), py=-8, cy=-6, pp=0, cp=-4, tip=2, **TUCK, **_air, RH=(0.20, 0.42, 1.66), sw=(0.20, 0.50, 0.84), LH=(-0.38, 0.28, 1.32))), *x,
    ], cuts, start=_A1, span=7.0)  # fmt: skip
    return M


def _light_string():
    """L, L L, L L L, L L L L: one phrase. Low and long, up on the toes, a leap that spins, a somersault into a slide."""
    M = {}
    M["slash1"] = _move((7, 3, 16), [
        (2.8, P(pel=(0.08, -0.12, 0.70), py=-62, cy=-30, pp=4, cp=2, cr=8, RF=(0.24, -0.40, 0), LF=(-0.13, 0.30, 0.09), Rt=-48, Lt=0, Lp=10, RH=(0.50, -0.22, 1.50), sw=(0.42, -0.89, 0.18), LH=(-0.04, 0.52, 1.22))),
        (5.0, P(pel=(0.04, 0.06, 0.68), py=-36, cy=-24, pp=10, cp=8, cr=4, **{**DEEP, "RF": tiptoe(0.30, -0.48, -24), "Rp": -24, "LF": (-0.13, 0.58, 0.07), "Lp": 14}, RH=(0.54, 0.06, 1.62), sw=_slant(-26, 24), LH=(-0.20, 0.44, 1.12))),
        (6.4, P(pel=(-0.01, 0.18, 0.62), py=-6, cy=-8, pp=16, cp=18, cr=-4, **DEEP, RH=(0.44, 0.46, 1.36), sw=_slant(34, 24), LH=(-0.38, 0.16, 1.04))),
        (7.7, P(pel=(-0.06, 0.22, 0.58), py=20, cy=14, pp=20, cp=24, cr=-10, **DEEP, RH=(0.02, 0.68, 1.00), sw=_slant(96, 24), LH=(-0.50, -0.10, 1.04))),
        (9.4, P(pel=(-0.10, 0.20, 0.56), py=44, cy=32, pp=18, cp=28, cr=-14, **DEEP, RH=(-0.42, 0.40, 0.74), sw=_slant(172, 24), LH=(-0.52, -0.34, 1.14))),
        # The blade stays low beside his left hip while he winds up for the next cut.
        (11.4, P(pel=(-0.10, 0.17, 0.56), py=54, cy=36, pp=16, cp=27, cr=-14, **DEEP, RH=(-0.48, 0.18, 0.76), sw=(-0.60, -0.70, -0.39), LH=(-0.52, -0.42, 1.18))),
        (14.6, P(pel=(-0.08, 0.15, 0.59), py=56, cy=35, pp=14, cp=24, cr=-12, **DEEP, RH=(-0.45, 0.14, 0.78), sw=(-0.60, -0.55, -0.58), LH=(-0.55, -0.40, 1.16))),
        (18, _1),
        (22, P(pel=(0, 0.04, 0.68), py=14, cy=8, pp=10, cp=14, RF=(0.24, -0.46, 0), LF=(-0.14, 0.52, 0), Rt=-42, Lt=0, RH=(0.10, 0.48, 0.80), sw=(0.16, 0.86, -0.48), LH=(-0.44, 0.02, 0.96), LE=(-0.3, -0.2, -1))),
    ], [(4.8, 11.0)], span=4.5)  # fmt: skip
    M["slash2"] = _move((7, 3, 18), [
        (2.8, P(pel=(-0.08, 0.12, 0.54), py=60, cy=34, pp=14, cp=30, cr=-12, **DEEP, RH=(-0.44, 0.10, 0.70), sw=_slant(214), LH=(-0.50, -0.36, 1.02))),
        (5.0, P(pel=(-0.06, 0.14, 0.60), py=36, cy=22, pp=14, cp=22, cr=-8, RF=(0.20, 0.08, 0.12), LF=(-0.12, 0.34, 0), Rt=0, Lt=10, Rp=-24, RH=(-0.42, 0.38, 0.74), sw=_slant(166), LH=(-0.50, -0.18, 1.00))),
        (6.5, P(pel=(-0.02, 0.16, 0.70), py=8, cy=4, pp=8, cp=10, RF=(0.14, 0.54, 0.05), LF=tiptoe(-0.17, -0.10, -16), Rt=0, Lt=24, Rp=12, Lp=-16, RH=(-0.12, 0.64, 0.98), sw=_slant(112), LH=(-0.52, 0.0, 0.96))),
        (7.8, P(pel=(0.03, 0.20, 0.82), py=-18, cy=-14, pp=2, cp=-4, cr=6, RF=(0.14, 0.50, 0), LF=tiptoe(-0.28, -0.32, -44), Rt=0, Lt=34, Lp=-44, RH=(0.32, 0.58, 1.34), sw=_slant(56), LH=(-0.56, 0.04, 0.94))),
        # Up on the toes, one long line from the blade down to the foot stretched out behind.
        (9.8, P(pel=(0.07, 0.22, 0.93), py=-46, cy=-34, pp=-2, cp=-10, cr=14, RF=tiptoe(0.13, 0.28, -34), LF=(-0.46, -0.44, 0.26), Rt=0, Lt=34, Rp=-34, Lp=-60, RH=(0.64, 0.08, 1.66), sw=_slant(-14, 40), LH=(-0.62, 0.02, 0.98))),
        (12.6, P(pel=(0.08, 0.18, 0.90), py=-60, cy=-38, cp=-6, cr=14, RF=tiptoe(0.13, 0.26, -28), LF=(-0.48, -0.40, 0.22), Rt=0, Lt=36, Rp=-28, Lp=-56, RH=(0.56, -0.18, 1.64), sw=(0.50, -0.82, 0.28), LH=(-0.56, 0.22, 1.04))),
        (15.4, P(pel=(0.05, 0.12, 0.78), py=-62, cy=-38, pp=4, cp=4, cr=8, RF=(0.15, 0.38, 0), LF=(-0.36, -0.44, 0.10), Rt=0, Lt=36, Lp=-46, RH=(0.52, -0.28, 1.44), sw=(0.46, -0.89, 0.04), LH=(-0.38, 0.36, 1.10))),
        (18, _2),
        (23, P(pel=(0.01, 0.0, 0.72), py=-46, cy=-20, pp=10, cp=12, RF=(0.20, -0.02, 0.07), LF=(-0.15, 0.02, 0), Rt=-20, Lt=10, Rp=-8, RH=(0.68, -0.30, 0.86), RE=(0.3, -0.7, -0.9), sw=(0.60, -0.74, -0.30), LH=(-0.24, 0.44, 0.96))),
    ], [(4.6, 12.0)], start=_1, span=4.5)  # fmt: skip

    # He leaps, turns once and scissors his legs; the blade goes round twice, through the enemy at 9.
    level = dict(py=0, cy=0, hy=0)
    flown = dict(wind=(0, -0.7, 0.35))
    body = [
        (3, P(pel=(0, 0.02, 0.52), pp=16, cp=20, **level, RF=(0.20, 0.10, 0), LF=tiptoe(-0.16, -0.30, -24), Rt=-10, Lt=20, Lp=-24, **_free(0.52, 0.1))),
        (5.4, P(pel=(0, 0.04, 0.86), pp=8, cp=6, z=0.10, tip=-4, **level, RF=(0.14, 0.40, 0.40), LF=(-0.10, -0.30, 0.0), Rt=0, Lt=0, Rp=-20, Lp=-60, **_free(0.86, 0.5), **flown)),
        (8.6, P(pel=(0, 0.02, 0.90), pp=6, cp=4, z=0.42, tip=-14, **level, RF=(0.14, 0.62, 0.52), LF=(-0.16, -0.58, 0.46), Rt=0, Lt=10, Rp=-10, Lp=-70, **_free(0.90, 1), **flown)),
        (12, P(pel=(0, 0.02, 0.90), pp=6, cp=6, z=0.44, tip=-14, **level, RF=(0.16, -0.58, 0.46), LF=(-0.14, 0.58, 0.48), Rt=-10, Lt=0, Rp=-70, Lp=-10, **_free(0.90, 0.6), **flown)),
        (14.8, P(pel=(0, 0.02, 0.84), pp=8, cp=12, z=0.16, tip=-6, **level, RF=(0.18, -0.42, 0.14), LF=(-0.14, 0.40, 0.08), Rt=-24, Lt=0, Rp=-40, **_free(0.84, 0.8), **flown)),
        (17, P(pel=(0, 0.06, 0.60), pp=14, cp=22, **level, RF=(0.24, -0.46, 0), LF=(-0.16, 0.46, 0), Rt=-46, Lt=0, **_free(0.60, 1), **flown)),
    ]  # fmt: skip
    turning = _line((3, -52), (5.4, -14), (7.4, 34), (9.3, 86), (12.6, 216), (15, 310), (17, 356))
    blade = _line((3, -126), (5.4, -50), (9.3, 92), (13, 268), (17, 452))
    lift = _line((3, -0.05), (9.3, -0.06), (13, 0.10), (17, -0.04))
    rise = _line((3, 0.1), (6, 0.12), (9.3, 0.0), (13, 0.12), (17, -0.05))
    M["spinning_cut"] = _move((9, 4, 18), [
        *_whirl((3, 17), body, turning, blade, lift, rise),
        (18.4, but(_3, pel=(0, 0.08, 0.56), py=26, cy=22, RH=(-0.22, 0.52, 0.98), sw=(-0.62, 0.78, -0.02))),
        (20, _3), (26, but(_3, pel=(0, 0.04, 0.56), py=48, cy=36, RH=(-0.42, 0.10, 0.94), sw=(-0.80, -0.60, -0.06), LH=(-0.44, -0.24, 1.04), LE=(-0.2, -0.9, -0.5))),
    ], [(5.6, 19.4)], start=_2, span=6.0)  # fmt: skip

    # A somersault, tucked and then opened up long; he comes down with both hands on the sword and slides out with its tip on the floor.
    over = _line((3.0, 0), (5, 34), (8.4, 172), (11.2, 285), (13.4, 360))
    jump = _line((3.0, 0), (6, 0.36), (8.6, 0.64), (11.2, 0.34), (13.2, 0.0))
    curled = P(pel=(0, 0, 0.88), pp=22, cp=30, tip=-32, **TUCK, **_air, RH=(0.32, 0.34, 1.46), sw=(0.30, 0.62, 0.72), LH=(-0.38, 0.22, 1.16))
    long = P(
        pel=(0, 0, 0.92), pp=4, cp=-14, tip=-34, **_air, RF=(0.16, -0.50, 0.24), LF=(-0.14, -0.08, 0.20), Rt=0, Lt=0, Rp=-66, Lp=-44,
        RH=(0.22, 0.24, 1.80), sw=(0.18, 0.12, 0.97), LH=(-0.12, 0.10, 1.90),
    )  # fmt: skip
    cut = P(
        True, pel=(0, 0.18, 0.70), py=-6, pp=16, cp=24, tip=-14, **{**DEEP, "RF": tiptoe(0.34, -0.50, -36), "LF": (-0.13, 0.66, 0.05)},
        RH=(0.12, 0.68, 1.20), sw=(0.12, 0.97, 0.20), wind=(0, -0.3, 0.6),
    )  # fmt: skip
    slid = P(
        True, pel=(0.02, 0.20, 0.44), py=-20, cy=-12, pp=20, cp=32, flip=360, RF=tiptoe(0.46, -0.50, -40), LF=(-0.14, 0.80, 0), Rt=-44, Lt=0, Rp=-40,
        RH=(0.30, 0.66, 0.54), sw=(0.44, 0.75, -0.50), wind=(0, -0.4, 0.55),
    )  # fmt: skip
    body = [
        (3.4, P(pel=(0, 0.02, 0.54), py=14, cy=8, pp=20, cp=26, **LOW, RH=(-0.10, 0.44, 0.86), sw=(-0.30, 0.82, 0.48), LH=(-0.42, 0.06, 0.94))),
        (5.4, curled), (8.2, curled), (10.4, long), (11.7, but(cut, pel=(0, 0.10, 0.82), pp=10, cp=6, tip=-30, RH=(0.10, 0.42, 1.80), sw=(0.04, 0.28, 0.96))), (12.9, cut), (14.4, slid),
    ]  # fmt: skip
    M["heavy_finisher"] = _move((12, 4, 24), [
        (1.8, P(pel=(0, -0.02, 0.48), py=36, cy=24, pp=18, cp=28, RF=(0.24, -0.44, 0), LF=(-0.16, 0.40, 0), Rt=-48, Lt=-4, RH=(-0.42, 0.14, 0.84), sw=(-0.94, -0.30, 0.16), LH=(-0.44, -0.10, 0.92))),
        *[(float(t), but(through(body, t), flip=over(t), z=jump(t))) for t in np.linspace(3.4, 14.4, 23)],
        (20, but(slid, pel=(0.02, 0.18, 0.42), py=-28, cy=-18, hy=41, LF=(-0.14, 0.90, 0), RH=(0.40, 0.56, 0.54), sw=(0.60, 0.64, -0.48), grip=0.0, LH=(-0.50, -0.18, 1.02))),
        (26, but(slid, pel=(0.01, 0.14, 0.44), py=-36, cy=-24, hy=53, cp=24, cr=4, LF=(-0.14, 0.90, 0), RH=(0.52, 0.34, 0.64), sw=(0.84, 0.36, -0.40), grip=0.0, LH=(-0.52, -0.06, 1.12))),
        (32.5, but(slid, pel=(0.01, 0.0, 0.60), py=-42, cy=-18, hy=54, pp=12, cp=16, cr=0, LF=(-0.14, 0.60, 0), RF=(0.21, -0.48, 0), Rp=0, Rt=-46, RH=(0.54, -0.02, 0.86), sw=(0.86, -0.36, -0.30), grip=0.0, LH=(-0.40, 0.28, 0.96))),
    ], [(5.0, 14.8)], start=_3, span=6.0)  # fmt: skip
    return M


def _heavies():
    """R, L R, L L R and hold R: one big blow each, thrown from the hips, that runs out into his stance."""
    M = {}

    # R: he sinks and winds up over the sheathed sword; the draw-cut carries him right round on his front foot.
    wound = dict(RF=(0.24, -0.46, 0), LF=(-0.14, 0.44, 0), Rt=-48, Lt=-4)
    drawn = P(
        fore=0.24, pel=(0.02, 0, 0.60), py=-44, cy=-32, pp=8, cp=8, cr=8, RF=(0.14, 0.40, 0), LF=tiptoe(-0.24, -0.70, -38), Rt=0, Lt=40, Lp=-38,
        RH=(0.66, 0.02, 1.34), sw=(0.94, -0.26, 0.22), LH=(-0.52, -0.06, 1.02),
    )  # fmt: skip
    turn = dict(py=-42, hy=30)
    body = [  # drawn round his own middle
        (18.4, P(pel=(0, 0, 0.66), **turn, cy=-34, pp=8, cp=4, cr=10, RF=tiptoe(0.10, 0.16, -20), LF=(-0.30, -0.52, 0.14), Rt=0, Lt=40, Rp=-20, Lp=-55, RH=(0.66, -0.04, 1.42), sw=(0.88, -0.42, 0.22), LH=(-0.56, 0.0, 1.14))),
        (22, P(pel=(0, 0, 0.80), **turn, cy=-32, pp=4, cp=0, cr=10, RF=tiptoe(0.05, 0.02, -34), LF=(-0.40, -0.40, 0.30), Rt=0, Lt=30, Rp=-34, Lp=-60, RH=(0.64, -0.10, 1.48), sw=(0.80, -0.56, 0.20), LH=(-0.60, 0.04, 1.24), wind=(0, -0.3, 0.3))),
        (26, P(pel=(0, 0, 0.78), **turn, cy=-26, pp=6, cp=4, cr=6, RF=tiptoe(0.07, -0.08, -28), LF=(-0.34, 0.10, 0.24), Rt=-10, Lt=10, Rp=-28, Lp=-30, RH=(0.66, -0.20, 1.16), RE=(0.4, -0.6, -0.8), sw=(0.74, -0.66, 0.0), LH=(-0.54, 0.16, 1.14))),
        (30.5, P(pel=(0, -0.02, 0.62), **turn, cy=-18, pp=12, cp=14, RF=(0.20, -0.36, 0), LF=(-0.15, 0.44, 0), Rt=-40, Lt=-4, RH=(0.66, -0.30, 0.80), RE=(0.3, -0.7, -0.9), sw=(0.68, -0.68, -0.26), LH=(-0.38, 0.36, 0.96))),
        (35, P(pel=(0, -0.03, 0.66), **turn, cy=-12, pp=12, cp=14, **LOW, RH=(0.52, -0.25, 0.70), RE=(0.4, -0.85, -0.5), sw=(0.68, -0.66, -0.32), LH=(-0.30, 0.40, 0.88))),
    ]  # fmt: skip
    turning = _line((16.6, -6), (18.4, -46), (22, -144), (26, -244), (30.5, -328), (35, -360))
    ahead = _line((16.6, 0.22), (19, 0.26), (26, 0.12), (32, 0.0), (35, 0.0))
    M["heavy_slash"] = _move((14, 4, 22), [
        (5.0, sheathed(pel=(0, -0.08, 0.61), py=24, cy=18, pp=14, cp=18, **wound)),
        (8.2, sheathed(pel=(0.01, -0.11, 0.54), py=34, cy=26, pp=17, cp=24, **wound)),
        (10.8, sheathed(pel=(0.02, -0.12, 0.49), py=40, cy=30, pp=19, cp=28, **wound)),
        (13.2, P(fore=0.10, pel=(0.01, -0.04, 0.54), py=22, cy=16, pp=18, cp=22, RF=(0.18, 0.12, 0.10), LF=(-0.15, 0.06, 0), Rt=-10, Lt=16, Rp=-10, RH=(-0.26, 0.34, 0.98), sw=(-0.95, 0.30, 0.02), LH=(-0.38, -0.04, 0.86))),
        (14.8, P(fore=0.21, pel=(0.02, -0.01, 0.58), py=-10, cy=-8, pp=14, cp=16, RF=(0.14, 0.40, 0.02), LF=tiptoe(-0.20, -0.50, -30), Rt=0, Lt=34, Lp=-30, RH=(0.18, 0.51, 1.18), sw=(0.10, 0.99, 0.08), LH=(-0.48, -0.13, 0.90))),
        (16.6, but(drawn, spin=-6)),
        *[(float(t), but(through(body, t), spin=turning(t), fore=ahead(t))) for t in np.arange(18.4, 35.1, 1.0)],
        (36, but(body[-1][1], spin=-360)),
    ], [(12.6, 21.0)], span=5.0)  # fmt: skip

    # L R: dives under, then the whole right side drives up: blade, arm and knee, on the toes of the left foot.
    M["rising_cut"] = _move((10, 4, 16), [
        (3.2, P(pel=(-0.08, 0.10, 0.44), py=60, cy=34, pp=18, cp=36, cr=-12, **DEEP, RH=(-0.46, 0.06, 0.58), sw=(-0.62, -0.72, -0.30), LH=(-0.44, -0.36, 0.86))),
        (6.0, P(pel=(-0.07, 0.16, 0.39), py=48, cy=28, pp=20, cp=36, cr=-12, **{**DEEP, "RF": tiptoe(0.34, -0.46, -44), "Rp": -44}, RH=(-0.46, 0.30, 0.50), sw=_slant(196, 24), LH=(-0.46, -0.28, 0.80))),
        (8.4, P(pel=(-0.04, 0.24, 0.54), py=22, cy=14, pp=14, cp=20, cr=-6, RF=(0.24, -0.14, 0.18), LF=(-0.12, 0.52, 0), Rt=-10, Lt=6, Rp=-50, RH=(-0.22, 0.62, 0.72), sw=_slant(142, 34), LH=(-0.52, -0.10, 0.86))),
        (10.4, P(pel=(-0.02, 0.28, 0.76), py=-2, cy=-2, pp=4, cp=2, RF=(0.17, 0.28, 0.40), LF=tiptoe(-0.09, 0.42, -16), Rt=0, Lt=14, Rp=-34, Lp=-16, RH=(0.12, 0.70, 1.18), sw=(0.06, 0.91, 0.40), LH=(-0.56, 0.0, 0.94))),
        (12.2, P(pel=(0.0, 0.28, 0.93), py=-20, cy=-22, pp=-4, cp=-12, cr=8, RF=(0.15, 0.56, 0.66), LF=tiptoe(-0.05, 0.32, -38), Rt=0, Lt=22, Rp=-26, Lp=-38, RH=(0.42, 0.42, 1.76), sw=(0.42, 0.40, 0.82), LH=(-0.58, 0.02, 1.0))),
        (14.6, P(pel=(0.01, 0.26, 0.98), py=-30, cy=-32, pp=-6, cp=-18, cr=12, RF=(0.15, 0.54, 0.74), LF=tiptoe(-0.04, 0.28, -46), Rt=0, Lt=26, Rp=-34, Lp=-46, RH=(0.52, 0.06, 1.94), sw=(0.54, -0.38, 0.75), LH=(-0.58, 0.08, 1.06))),
        (18.4, P(pel=(0.01, 0.20, 0.93), py=-38, cy=-32, pp=-2, cp=-10, cr=10, RF=(0.17, 0.44, 0.54), LF=tiptoe(-0.05, 0.26, -36), Rt=0, Lt=24, Rp=-40, Lp=-36, RH=(0.60, -0.10, 1.70), sw=(0.60, -0.76, 0.26), LH=(-0.50, 0.20, 1.06))),
        (23, P(pel=(0.01, 0.06, 0.74), py=-42, cy=-22, pp=8, cp=8, RF=(0.22, -0.10, 0.12), LF=(-0.12, 0.32, 0), Rt=-24, Lt=6, Rp=-24, RH=(0.68, -0.28, 0.98), RE=(0.3, -0.7, -0.9), sw=(0.66, -0.74, -0.16), LH=(-0.34, 0.36, 0.96))),
        (26.2, P(pel=(0, -0.02, 0.67), py=-40, cy=-14, pp=12, cp=14, **LOW, RH=(0.54, -0.26, 0.74), RE=(0.4, -0.85, -0.5), sw=(0.68, -0.68, -0.30), LH=(-0.28, 0.40, 0.88))),
    ], [(6.6, 15.4)], start=_1, span=5.0)  # fmt: skip

    # L L R: one low turn on the left foot. Leg and blade sweep round together at shin height, and the blade stays
    # low: it trails behind him while he rises, straight into the way he holds it in his stance.
    low = P(
        pel=(0, 0, 0.45), py=-36, cy=-14, pp=14, cp=18, hy=40, RF=(0.66, -0.36, 0.04), LF=(-0.05, 0.08, 0), Rt=-72, Lt=0, LK=(-0.5, 1, 0.2), RK=(0.5, 0.6, 0.6),
        RH=(0.54, -0.18, 0.48), RE=(0.4, -0.7, -0.4), sw=(0.80, -0.57, -0.17), LH=(-0.46, 0.22, 0.88), wind=(0, -0.4, 0.4),
    )  # fmt: skip
    body = [
        (2.8, but(low, pel=(0.01, 0.04, 0.58), py=-50, cy=-26, hy=60, RF=(0.36, 0.12, 0.05), LF=(-0.13, -0.18, 0), Rt=-30, Lt=16, RH=(0.58, -0.38, 0.84), RE=(0.3, -0.6, -1), sw=(0.62, -0.78, -0.10), LH=(-0.18, 0.44, 0.96), wind=(0, -0.2, 0.3))),
        (6, but(low, pel=(0, 0.01, 0.47), py=-46, cy=-26, hy=60, RF=(0.60, -0.24, 0.04), RH=(0.52, -0.38, 0.50), RE=(0.3, -0.6, -0.8), sw=(0.66, -0.74, -0.14), LH=(-0.24, 0.42, 0.80))),
        (12.6, but(low, pel=(0, 0, 0.43), pp=16, cp=20, RF=(0.72, -0.38, 0.04))),
        (16, but(low, LH=(-0.54, 0.10, 0.96))),
        (20, but(low, pel=(0, 0, 0.55), RF=(0.42, -0.44, 0.03), LF=(-0.10, 0.24, 0), Rt=-58, RH=(0.55, -0.20, 0.58), sw=(0.76, -0.61, -0.22), LH=(-0.52, 0.16, 0.98))),
        (24.5, P(pel=(0, -0.02, 0.63), py=-40, cy=-14, pp=13, cp=16, **LOW, RH=(0.54, -0.24, 0.66), RE=(0.4, -0.8, -0.5), sw=(0.71, -0.65, -0.28), LH=(-0.42, 0.32, 0.92))),
        (31, P(pel=(0, -0.03, 0.70), py=-40, cy=-11, pp=12, cp=13, **LOW, RH=(0.49, -0.23, 0.71), RE=(0.5, -0.9, -0.3), sw=(0.68, -0.67, -0.31), LH=(-0.30, 0.40, 0.87))),
    ]  # fmt: skip
    turning = _line((2.8, -10), (6, -8), (9.4, 44), (12.6, 126), (16, 240), (20, 336), (24.5, 360), (31, 360))
    M["sweep"] = _move((12, 4, 22), [
        *[(float(t), but(through(body, t), spin=turning(t))) for t in (2.8, *np.arange(4, 24.1, 1.0), 25, 31)],
    ], [(9.6, 20.6)], start=_2, span=6.0)  # fmt: skip

    # Hold R, let go: one long one-handed thrust from a deep lunge, both feet on the floor.
    pierce = P(
        pel=(-0.14, 0.30, 0.60), py=30, cy=30, pp=26, cp=20, pr=-8, cr=-14, RF=(0.12, 0.84, 0), LF=tiptoe(-0.26, -0.62, -40), Rt=0, Lt=30, Lp=-40,
        RH=(0.30, 1.02, 1.22), sw=(0.10, 1, 0.02), LH=(-0.62, -0.14, 1.14), wind=(0, -1.2, 0.2),
    )  # fmt: skip
    M["breaker"] = _move((14, 4, 24), [
        (4, AIM), (11.6, but(AIM, pel=(-0.06, -0.22, 0.58), RH=(0.38, -0.44, 1.24))),
        (13.6, P(pel=(-0.10, 0.12, 0.60), py=-6, cy=6, pp=18, cp=16, cr=-8, **LUNGE_R, RH=(0.36, 0.40, 1.26), sw=(0.05, 1, 0.02), LH=(-0.40, 0.20, 1.20))),
        *settle(14.9, pierce, 25, AIM, 1.4),
        (30, P(pel=(-0.02, 0.18, 0.67), py=-12, cy=-8, pp=14, cp=14, RF=(0.15, 0.44, 0), LF=(-0.18, -0.06, 0.05), Rt=-6, Lt=14, Lp=-14, RH=(0.66, 0.38, 0.98), RE=(0.5, -0.5, -0.9), sw=(0.82, 0.52, -0.24), LH=(-0.48, 0.16, 1.02))),
        (34, P(pel=(0, 0.06, 0.66), py=-32, cy=-14, pp=12, cp=14, RF=(0.19, -0.06, 0.04), LF=(-0.15, 0.42, 0), Rt=-28, Lt=-2, Rp=-14, RH=(0.67, -0.02, 0.80), RE=(0.4, -0.7, -0.9), sw=(0.90, -0.28, -0.32), LH=(-0.38, 0.32, 0.96))),
        (38, P(pel=(0, -0.03, 0.69), py=-40, cy=-12, pp=12, cp=13, **LOW, RH=(0.51, -0.21, 0.72), RE=(0.4, -0.85, -0.5), sw=(0.72, -0.62, -0.32), LH=(-0.28, 0.40, 0.88))),
    ], [(12.6, 16.2)], start=AIM, span=5.0)  # fmt: skip
    return M


def _seen(turned, way):
    """A direction in the arena, as the body sees it that has turned so far."""
    a = np.radians(turned)
    x, y, z = way
    return tuple(nz((x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a), z)))


def _swung(ticks, body, spin, blade, rise, height):
    """Keys for a cut with the arm out at his side while he turns. `blade`: where it points seen from outside (90: at the
    enemy), `rise`: how steeply it points up, `height`: of the hand."""
    keys = []
    for t in np.arange(ticks[0], ticks[1] + 0.01, 0.8):
        q, turned, b = through(body, t), spin(t), np.radians(blade(t))
        a = b - np.radians(turned)
        keys.append((float(t), but(
            q, spin=turned, RH=(0.18 + 0.48 * float(np.cos(a)), q["pel"][1] + 0.04 + 0.48 * float(np.sin(a)), height(t)),
            sw=_seen(turned, (np.cos(b), np.sin(b), rise(t))),
        )))  # fmt: skip
    return keys


def _upright(a, lean=9):
    """The blade on an upright disc that leans a little to his left at the top. 90: straight up, 0: at the enemy."""
    a, lean = np.radians(a), np.radians(lean)
    return (float(-np.sin(a) * np.sin(lean)), float(np.cos(a)), float(np.sin(a) * np.cos(lean)))


def _uppercuts():
    """Q: one turn to the right, and the blade rises across the enemy like a "/", from low left to high right. Hold Q:
    two crossing upper slashes while he climbs, "\\" and "/", then with both hands straight down the middle. No kicks."""
    M = {}
    long = dict(RF=(0.12, -0.04, 0.10), LF=(-0.13, -0.18, 0.18), Rt=-10, Lt=10, Rp=-50, Lp=-56)  # both legs stretched out under him
    pivot = dict(RF=(0.08, 0.04, 0), LF=(-0.42, -0.18, 0.06), Rt=0, Lt=30, Rp=0, Lp=-16, LK=(-0.6, 1, 0.3))
    top = dict(RE=(0.7, -0.6, -0.4), LH=(-0.56, 0.08, 1.06))

    def home(ticks, z):
        """From high on his right the blade sinks behind him, straight into his stance."""
        a, b, c, d = ticks
        return [
            (a, P(pel=(0, 0, 0.96), py=-32, cy=-28, pp=-4, cp=-12, tip=12, spin=-360, z=z, **long, **_air, RH=(0.56, 0.02, 1.92), sw=(0.56, -0.30, 0.77), **top)),
            (b, P(pel=(0, 0, 0.86), py=-38, cy=-28, pp=2, cp=-2, tip=8, spin=-360, z=z * 0.4, RF=(0.18, -0.28, 0.10), LF=(-0.14, 0.14, 0.12), Rt=-24, Lt=6, Rp=-36, Lp=-20, **_air, RH=(0.62, -0.12, 1.62), sw=(0.60, -0.74, 0.30), LH=(-0.50, 0.20, 1.06))),
            (c, P(pel=(0, -0.01, 0.64), py=-42, cy=-20, pp=12, cp=14, tip=2, spin=-360, **LOW, RH=(0.68, -0.28, 0.98), RE=(0.3, -0.7, -0.9), sw=(0.66, -0.74, -0.14), LH=(-0.36, 0.34, 0.94))),
            (d, P(pel=(0, -0.02, 0.66), py=-40, cy=-14, pp=12, cp=14, spin=-360, **LOW, RH=(0.54, -0.26, 0.73), RE=(0.4, -0.85, -0.5), sw=(0.68, -0.68, -0.30), LH=(-0.28, 0.40, 0.88))),
        ]  # fmt: skip

    body = [
        (0.8, P(pel=(0, -0.02, 0.56), py=-50, cy=-22, pp=16, cp=18, **LOW, LH=(-0.16, 0.42, 0.86))),
        (3, P(pel=(0, 0, 0.50), py=-30, cy=-14, pp=16, cp=20, tip=-14, **pivot, LH=(-0.40, 0.14, 0.92), wind=(0, -0.3, 0.4))),
        (5.2, P(pel=(0, 0, 0.74), py=-10, cy=-16, pp=8, cp=6, tip=-3, z=0.06, RF=(0.12, 0.02, 0.03), LF=(-0.22, -0.16, 0.12), Rt=0, Lt=20, Rp=-10, Lp=-40, LH=(-0.52, 0.0, 1.04), wind=(0, -0.3, 0.2))),
        (7.6, P(pel=(0, 0, 0.94), py=-10, cy=-20, pp=-2, cp=-10, tip=9, z=0.22, **long, LH=(-0.58, 0.02, 1.06), wind=(0, -0.3, -0.1))),
        (10, P(pel=(0, 0, 0.96), py=-28, cy=-26, pp=-4, cp=-12, tip=13, z=0.22, **long, LH=(-0.58, 0.04, 1.06), wind=(0, -0.3, 0.1))),
    ]  # fmt: skip
    turning = _line((0.6, -6), (2, -58), (4, -150), (5, -196), (6, -239), (8, -310), (9.6, -346), (11, -360))
    blade = _line((0.6, -48), (2, -84), (3, -138), (4, -206), (5, -266), (6, -314), (7.2, -346), (9.6, -370))
    rise = _line((0.6, -0.20), (3, -0.42), (4, -0.22), (5, 0.36), (6, 1.0), (7.2, 1.7), (9.6, 1.7))
    height = _line((0.6, 0.68), (3, 0.68), (4, 0.84), (5, 1.18), (6, 1.58), (7.2, 1.84), (9.6, 1.93))
    M["rising_blade"] = _move((5, 4, 14), [
        *_swung((0.8, 9.6), body, turning, blade, rise, height), *home((11, 12.8, 15.4, 19), 0.20),
    ], [(2.4, 9.4)], span=7.0)  # fmt: skip

    # Two crossing upper slashes, the blade dropping back past his left shoulder in between. The elbow
    # directions keep the sword elbow in front of his chest all the way across; without them it flips over behind it.
    up = dict(wind=(0, -0.4, -0.2))
    knees = dict(RF=(0.14, -0.08, 0.34), LF=(-0.13, 0.12, 0.40), Rt=0, Lt=0, Rp=-44, Lp=-24)
    slashes = [
        (1.8, but(COIL, RH=(0.42, -0.18, 0.72), sw=(0.46, -0.87, -0.14), grip=0.0, LH=(-0.18, 0.36, 0.88))),
        (4.6, P(pel=(0, -0.02, 0.50), py=-44, cy=-28, pp=16, cp=20, tip=3, **LOW, RH=(0.52, -0.16, 0.64), sw=_slant(-40, -22), LH=(-0.20, 0.42, 0.90))),
        (6.5, P(pel=(0, 0.02, 0.68), py=-18, cy=-12, pp=10, cp=10, tip=6, RF=(0.18, -0.30, 0.14), LF=(-0.13, 0.26, 0.06), Rt=-24, Lt=0, Rp=-34, RH=(0.39, 0.36, 0.86), RE=(0.8, -0.4, 0.4), sw=_slant(30, -40), LH=(-0.40, 0.18, 0.96), **up)),
        (8.0, P(pel=(0, 0.02, 0.90), py=8, cy=8, pp=0, cp=-6, tip=-4, **long, RH=(0.19, 0.56, 1.16), RE=(0.7, -0.7, -0.1), sw=_slant(96, -54), LH=(-0.52, -0.04, 1.00), **up)),
        (9.4, P(pel=(0, 0, 0.95), py=30, cy=26, pp=-4, cp=-14, tip=-14, **long, RH=(-0.19, 0.44, 1.67), RE=(0.8, 0.4, -0.5), sw=_slant(150, -56), LH=(-0.56, -0.16, 1.02), **up)),
        (10.8, P(pel=(0, 0, 0.94), py=42, cy=32, pp=-2, cp=-10, tip=-14, **long, RH=(-0.45, 0.10, 1.75), RE=(0.2, 0.3, -0.9), sw=_slant(190, -48), LH=(-0.54, -0.28, 1.06), **up)),
        (12.2, P(pel=(0, 0, 0.88), py=50, cy=34, pp=6, cp=6, tip=-10, **knees, RH=(-0.41, 0.14, 1.40), RE=(0, 0.6, -0.8), sw=(-0.55, -0.82, 0.05), LH=(-0.52, -0.32, 1.10), **up)),
        (13.4, P(pel=(0, 0, 0.82), py=40, cy=28, pp=12, cp=18, tip=-6, **knees, RH=(-0.38, 0.24, 0.85), RE=(0.3, 0.7, -0.7), sw=(-0.80, -0.36, -0.48), LH=(-0.52, -0.24, 1.04), **up)),
        (14.3, P(pel=(0, 0, 0.84), py=20, cy=14, pp=10, cp=14, tip=-2, **knees, RH=(-0.32, 0.48, 0.92), RE=(0.95, -0.2, -0.25), sw=(-0.86, 0.38, -0.34), LH=(-0.54, -0.10, 1.00), **up)),
        (15.3, P(pel=(0, 0, 0.90), py=-6, cy=-6, pp=2, cp=0, tip=4, **long, RH=(0.13, 0.60, 1.25), RE=(0.6, -0.8, 0), sw=(-0.10, 0.96, 0.26), LH=(-0.56, 0.0, 1.00), **up)),
        (16.4, P(pel=(0, 0, 0.95), py=-28, cy=-24, pp=-4, cp=-12, tip=14, **long, RH=(0.52, 0.33, 1.72), RE=(0.2, -1, 0), sw=_slant(40, 54), LH=(-0.58, 0.04, 1.02), **up)),
        (17.6, P(pel=(0, 0, 0.95), py=-42, cy=-30, pp=-4, cp=-12, tip=14, spin=-22, **long, RH=(0.51, 0.06, 1.73), RE=(0, -1, -0.2), sw=_slant(-8, 54), LH=(-0.56, 0.12, 1.06), **up)),
    ]  # fmt: skip
    # Both hands take the sword over his head, and he cuts forward and down through the middle, facing the enemy. He slips
    # to his left for it, or the camera behind him would see nothing but his back.
    tucked = dict(RF=(-0.20, -0.16, 0.42), LF=(-0.52, -0.04, 0.50), Rt=-10, Lt=6, Rp=-56, Lp=-46)
    hung = dict(RF=(-0.16, -0.36, 0.24), LF=(-0.58, 0.10, 0.30), Rt=-20, Lt=10, Rp=-56, Lp=-24)
    split = [
        (18.8, P(pel=(-0.12, 0, 0.93), py=-34, cy=-22, pp=-4, cp=-10, tip=2, RF=(0.06, -0.12, 0.36), LF=(-0.22, 0.04, 0.44), Rt=0, Lt=0, Rp=-48, Lp=-32, RH=(0.24, 0.02, 1.93), RE=(0.8, -0.5, -0.6), LE=(-0.8, 0.5, 0.2), sw=(0.22, -0.62, 0.75), LH=(-0.26, 0.22, 1.62), grip=0.4, **up)),
        (20.0, P(pel=(-0.28, -0.02, 0.93), py=-26, cy=-16, pp=-8, cp=-22, tip=-3, **tucked, RH=(0.02, 0.0, 1.95), RE=(0.4, -0.7, -0.6), LE=(-0.8, 0.5, 0.2), sw=_upright(128), grip=1.0, **up)),
        (20.9, P(pel=(-0.38, 0, 0.92), py=-10, cy=-6, pp=0, cp=-8, tip=-6, **tucked, RH=(0.0, 0.26, 1.92), RE=(0.8, 0.2, -0.5), LE=(-0.7, 0.7, -0.2), sw=_upright(82), grip=1.0, **up)),
        (21.5, P(pel=(-0.42, 0.02, 0.90), py=4, cy=4, pp=8, cp=8, tip=-7, **tucked, RH=(0.03, 0.50, 1.64), RE=(0, 1, -0.2), LE=(-0.3, 0.2, -0.9), sw=_upright(36), grip=0.7, **up)),
        (22.1, P(pel=(-0.43, 0.03, 0.86), py=10, cy=8, pp=16, cp=20, tip=-7, **hung, RH=(0.09, 0.58, 1.22), RE=(-0.2, 0.3, -0.9), LE=(-0.1, -0.7, -0.7), sw=_upright(-12), LH=(-0.72, 0.30, 1.24), grip=0.1, **up)),
        (23.0, P(pel=(-0.42, 0.03, 0.80), py=4, cy=4, pp=22, cp=30, tip=-6, **hung, RH=(0.13, 0.48, 0.84), RE=(0.1, -0.6, -0.8), LE=(-0.1, 0.3, -0.9), sw=_upright(-52), LH=(-0.94, 0.0, 1.22), **up)),
        (24.4, P(pel=(-0.38, 0.02, 0.76), py=-10, cy=-6, pp=24, cp=32, tip=-5, **hung, RH=(0.16, 0.36, 0.70), RE=(0.8, -0.5, -0.6), LE=(-1, 0, -0.3), sw=(0.42, 0.62, -0.66), LH=(-0.94, -0.10, 1.16), **up)),
        (27, P(pel=(-0.28, 0.01, 0.72), py=-26, cy=-14, pp=22, cp=28, tip=-3, RF=(-0.02, -0.38, 0.12), LF=(-0.40, 0.24, 0.14), Rt=-34, Lt=4, Rp=-30, Lp=-12, RH=(0.24, 0.22, 0.68), RE=(0.9, -0.1, -0.5), LE=(-0.9, -0.5, 0), sw=(0.66, 0.46, -0.60), LH=(-0.80, 0.04, 1.08), wind=(0, -0.2, 0.3))),
        (31, P(pel=(-0.12, 0, 0.67), py=-36, cy=-14, pp=18, cp=22, **LOW, RH=(0.40, 0.04, 0.68), RE=(0.8, 0.1, -0.6), LE=(-0.9, -0.1, 0.5), sw=(0.86, 0.10, -0.50), LH=(-0.50, 0.30, 0.96), wind=(0, -0.2, 0.3))),
        (37, P(pel=(0, -0.02, 0.66), py=-37, cy=-11, pp=14, cp=16, **LOW, RH=(0.48, -0.12, 0.71), sw=(0.82, -0.42, -0.38), LH=(-0.28, 0.42, 0.85))),
        (43, P(pel=(0, -0.03, 0.70), py=-37, cy=-10, pp=12, cp=13, **LOW, RH=(0.44, -0.18, 0.73), RE=(0.5, -1, -0.1), sw=(0.73, -0.59, -0.34), LH=(-0.25, 0.42, 0.83))),
    ]  # fmt: skip
    M["rising_spin"] = _move((8, 21, 22), [*slashes, *split], [(5.4, 10.4), (13.2, 17.2), (19.6, 24.6)], span=6.0)
    return M


def _sonic_blades():
    """R: one low turn to the right; the blade hangs back, whips round and lets the wave go in front, straight on into his
    stance. In the air the ring is steep: high on his left, low on his right. Hold R: a turning hop, then a huge cut from over his head."""
    M = {}
    level = dict(py=0, cy=0, hy=0)
    turning = _line((1, -6), (2, -30), (4, -122), (6, -216), (7.4, -278), (8.7, -326), (10, -350), (12, -362), (14, -360))
    blade = _line((1, -48), (2, -52), (4, -76), (6, -132), (7.4, -198), (8.6, -270), (10, -340), (12, -392), (14, -406))
    home = dict(RE=(0.4, -0.85, -0.5), sw=(0.70, -0.66, -0.28))

    pivot = dict(RF=(0.08, 0.04, 0), LF=(-0.40, -0.20, 0.06), Rt=0, Lt=30, Rp=0, Lp=-16, LK=(-0.6, 1, 0.3))  # he turns on the right foot, the left one gliding round
    body = [
        (1, P(pel=(0, -0.02, 0.66), pp=14, cp=16, **level, RF=(0.16, -0.20, 0), LF=(-0.18, 0.18, 0.03), Rt=-20, Lt=10, **_free(0.66, 0.1))),
        (4, P(pel=(0, 0, 0.55), pp=16, cp=20, **level, **pivot, **_free(0.55, 0.1), wind=(0, -0.4, 0.4))),
        (7.4, P(pel=(0, 0.02, 0.60), pp=12, cp=14, **level, **{**pivot, "LF": (-0.34, 0.16, 0.06)}, **_free(0.60, 0.6), wind=(0, -0.4, 0.4))),
        (10, P(pel=(0, 0.04, 0.60), pp=13, cp=14, **level, RF=(0.18, -0.20, 0), LF=(-0.18, 0.44, 0), Rt=-20, Lt=0, **_free(0.60, 1), wind=(0, -0.4, 0.4))),
        (14, P(pel=(0, 0.04, 0.56), pp=14, cp=16, py=-34, cy=-6, hy=38, **{**LOW, "LF": (-0.14, 0.48, 0)}, **_free(0.56, 0.9))),
    ]  # fmt: skip
    lift = _line((1, -0.18), (4, -0.04), (8.6, 0.10), (11, 0.0), (14, -0.30))
    rise = _line((1, -0.40), (4, -0.10), (8.6, 0.02), (11, 0.0), (14, -0.24))
    M["sonic_blade"] = _move((8, 1, 16), [
        (1.4, P(pel=(0, -0.02, 0.66), py=-40, cy=-16, pp=14, cp=16, spin=-6, RF=(0.18, -0.26, 0), LF=(-0.16, 0.24, 0.03), Rt=-30, Lt=6, RH=(0.48, -0.22, 0.78), RE=(0.6, -0.8, -0.3), sw=(0.62, -0.74, -0.26), LH=(-0.16, 0.42, 0.98))),
        *_whirl((3, 11), body, turning, blade, lift, rise),
        (14, P(pel=(0, 0.04, 0.55), py=-36, cy=-18, pp=15, cp=18, spin=-360, **{**LOW, "LF": (-0.14, 0.50, 0)}, RH=(0.62, -0.06, 0.76), RE=(0.5, -0.8, -0.4), sw=(0.88, -0.42, -0.20), LH=(-0.52, 0.12, 1.08), wind=(0, -0.3, 0.3))),
        (19, P(pel=(0, 0.02, 0.62), py=-42, cy=-14, pp=13, cp=15, spin=-360, **{**LOW, "LF": (-0.14, 0.44, 0)}, RH=(0.54, -0.22, 0.70), LH=(-0.38, 0.32, 0.96), **home)),
    ], [(5.4, 11.8)], span=5.0)  # fmt: skip

    knees = dict(RF=(0.15, -0.10, 0.48), LF=(-0.15, 0.16, 0.54), Rt=0, Lt=0, Rp=-40, Lp=-20)
    down = {**LOW, "RF": (0.21, -0.40, 0.10), "LF": (-0.14, 0.34, 0.10), "Rp": -20}
    body = [
        (1, P(pel=(0, 0, 0.87), pp=6, cp=8, **level, **TUCK, **_air, **_free(0.87, 0.2))),
        (4, P(pel=(0, 0, 0.88), pp=12, cp=14, tip=-6, **level, **TUCK, **_air, **_free(0.88, 0.1))),
        (7.4, P(pel=(0, 0, 0.88), pp=10, cp=10, tip=-18, **level, **knees, **_air, **_free(0.88, 0.7))),
        (10, P(pel=(0, 0, 0.86), pp=20, cp=20, tip=20, **level, **knees, **_air, **_free(0.86, 1))),
        (14, P(pel=(0, 0, 0.80), pp=18, cp=20, tip=14, py=-34, cy=-6, hy=38, **down, **_air, **_free(0.80, 0.9))),
    ]  # fmt: skip
    steep = _line((1, 0.4), (3, 0.3), (5, 0.7), (7, 1.0), (10, 0.85), (12, 0.45), (14, 0.35))
    lift = _line((1, -0.20), (4, 0.0), (6.5, 0.34), (8.6, 0.10), (10.5, -0.16), (14, -0.36))
    M["sonic_blade_air"] = _move((8, 1, 16), [
        (1.4, P(pel=(0, 0, 0.87), py=-40, cy=-18, pp=6, cp=8, spin=-6, **TUCK, **_air, RH=(0.48, -0.22, 0.98), RE=(0.6, -0.8, -0.3), sw=(0.60, -0.76, -0.24), LH=(-0.16, 0.44, 1.16))),
        *_whirl((3, 11), body, turning, blade, lift, lambda t: -steep(t) * float(np.cos(np.radians(blade(t))))),
        (14, P(pel=(0, 0, 0.80), py=-38, cy=-20, pp=17, cp=20, tip=16, spin=-360, **down, **_air, RH=(0.63, -0.02, 0.90), RE=(0.5, -0.8, -0.4), sw=(0.90, -0.40, -0.18), LH=(-0.52, 0.14, 1.26))),
        (19.5, P(pel=(0, -0.01, 0.72), py=-42, cy=-14, pp=13, cp=16, tip=3, spin=-360, **{**down, "RF": (0.21, -0.40, 0.04), "LF": (-0.14, 0.36, 0.03), "Rp": -8}, **_air, RH=(0.55, -0.23, 0.74), LH=(-0.36, 0.34, 1.00), **home)),
    ], [(5.4, 11.8)], span=5.0)  # fmt: skip

    hop = dict(RF=tiptoe(0.16, -0.20, -40), LF=(-0.14, 0.14, 0.14), Rt=-10, Lt=0, Rp=-40, Lp=-20)
    split = P(  # the blade has come down across him and out to the right
        pel=(0.02, 0.18, 0.52), py=-30, cy=-20, pp=18, cp=30, cr=6, spin=360, RF=tiptoe(0.30, -0.54, -38), LF=(-0.14, 0.74, 0), Rt=-40, Lt=0, Rp=-38,
        RH=(0.60, 0.30, 0.68), sw=(0.94, 0.24, -0.24), LH=(-0.56, -0.06, 1.14), wind=(0, -0.3, 0.6),
    )  # fmt: skip
    M["sonic_blade_charged"] = _move((10, 1, 20), [
        (0.9, but(COIL, spin=10, py=-50)),
        (3.0, P(pel=(0, 0, 0.64), py=-42, cy=-24, pp=8, cp=8, spin=78, z=0.02, **LOW, RH=(0.50, -0.14, 1.06), sw=(0.46, -0.86, 0.22), LH=(-0.10, 0.40, 1.04))),
        (5.4, P(pel=(0, 0, 0.84), py=-30, cy=-20, pp=-2, cp=-6, spin=176, z=0.14, tip=-8, **hop, RH=(0.44, -0.10, 1.66), sw=(0.34, -0.78, 0.52), LH=(-0.32, 0.30, 1.30))),
        (7.8, P(pel=(0, 0, 0.90), py=-12, cy=-4, pp=-8, cp=-18, spin=268, z=0.20, tip=-18, **hop, RH=(0.12, 0.04, 1.90), sw=_seen(268, (-0.62, -0.22, 0.75)), LH=(-0.44, 0.10, 1.50))),
        (9.3, P(pel=(0, 0.04, 0.84), py=-2, cy=4, pp=0, cp=-6, spin=324, z=0.12, tip=-18, **hop, RH=(-0.08, 0.38, 1.70), sw=_seen(324, (-0.70, 0.36, 0.62)), LH=(-0.50, 0.0, 1.36))),
        (10.3, P(pel=(0, 0.12, 0.70), py=-4, cy=-2, pp=14, cp=16, spin=350, z=0.03, tip=-6, RF=tiptoe(0.24, -0.46, -34), LF=(-0.14, 0.58, 0.04), Rt=-36, Lt=0, Rp=-34, RH=(0.08, 0.68, 1.22), sw=(-0.02, 0.99, 0.10), LH=(-0.52, 0.0, 1.20))),
        (11.3, but(split, pel=(0.02, 0.16, 0.58), py=-18, cy=-12, cp=26, RH=(0.42, 0.56, 0.84), sw=(0.72, 0.64, -0.24))),
        (12.6, split),
        (16.4, but(split, pel=(0.02, 0.20, 0.47), py=-40, cy=-24, hy=57, RH=(0.64, 0.06, 0.66), sw=(0.96, -0.22, -0.16), LH=(-0.52, 0.10, 1.12))),
        (20.6, but(split, pel=(0.02, 0.14, 0.50), py=-44, cy=-22, hy=58, pp=16, cp=22, cr=3, RH=(0.62, -0.10, 0.70), RE=(0.4, -0.7, -0.6), sw=(0.86, -0.46, -0.22), LH=(-0.44, 0.24, 1.06))),
        (25.4, but(split, pel=(0.01, 0.03, 0.62), py=-41, cy=-15, hy=51, pp=13, cp=16, cr=0, RF=(0.21, -0.45, 0), Rp=0, LF=(-0.14, 0.50, 0), RH=(0.54, -0.18, 0.72), RE=(0.4, -0.85, -0.5), sw=(0.75, -0.60, -0.28), LH=(-0.34, 0.35, 0.96))),
    ], [(8.9, 13.2)], start=COIL, span=6.0)  # fmt: skip
    return M


def _razor_spin():
    """Two turns: low with a leg swept out, then tall on one toe. The blade passes the enemy at 5, 10, 15 and 20."""
    level = dict(py=0, cy=0, hy=0)
    body = [
        (3, P(pel=(0, 0, 0.52), pp=16, cp=18, tip=2, **level, **SKATE, **_free(0.52, 0.2), wind=(0, -0.9, 0.3))),
        (6.5, P(pel=(0, 0, 0.45), pp=14, cp=16, tip=2, **level, **SKATE, **_free(0.45, 1), wind=(0, -0.9, 0.4))),
        (10.5, P(pel=(0, 0, 0.50), pp=16, cp=14, tip=3, **level, **SKATE, **_free(0.50, 0.3), wind=(0, -0.9, 0.4))),
        (14.5, P(pel=(0, 0, 0.90), pp=0, cp=-4, tip=-4, **level, **CRANE, **_free(0.90, 1), wind=(0, -0.9, 0.4))),
        (18, P(pel=(0, 0, 0.84), pp=6, cp=10, tip=-6, **level, **CRANE, **_free(0.84, 0.2), wind=(0, -0.9, 0.4))),
        (23, P(pel=(0, 0.02, 0.94), pp=-6, cp=-14, tip=0, **level, **{**CRANE, "RF": (0.18, -0.16, 0.26), "Rp": -60}, **_free(0.94, 1), wind=(0, -0.7, 0.4))),
    ]  # fmt: skip
    turning = _line((3, -26), (5.6, 14), (10.6, 230), (15.6, 448), (20.6, 664), (22.6, 716), (24, 724))
    blade = _line((3, -62), (4.2, 0), (5.6, 90), (10.6, 450), (15.6, 810), (20.6, 1170), (22.2, 1250), (24, 1262))
    lift = _line((3, -0.10), (10.6, 0), (14, 0.0), (17.6, -0.42), (19.4, -0.34), (20.6, 0.0), (22.4, 0.42), (24, 0.46))
    rise = _line((3, -0.2), (5.6, 0.05), (10.6, 0.05), (15.6, -0.05), (17.6, -0.55), (19.4, -0.35), (20.6, 0.30), (22.4, 1.1), (24, 1.4))
    wide = P(  # arms thrown open, coming down off the toe
        pel=(0, 0.02, 0.76), py=-26, cy=-22, pp=4, cp=-2, spin=720, **LUNGE_R,
        RH=(0.66, 0.02, 1.38), sw=(0.86, -0.42, 0.28), LH=(-0.60, 0.08, 1.30), LE=(-0.4, -0.8, -0.4),
    )  # fmt: skip
    low = but(READY, pel=(0, 0, 0.62), spin=720, py=-46, cy=-16, hy=57, cp=16, RH=(0.46, -0.30, 0.78), sw=(0.50, -0.82, -0.26), LH=(-0.34, 0.40, 0.96))
    return _move((5, 20, 18), [
        (1.6, but(COIL, pel=(0, -0.02, 0.60), spin=-20, RH=(0.44, -0.20, 0.90), sw=(0.30, -0.95, -0.10), grip=0.0, LH=(-0.14, 0.38, 0.96))),
        *_whirl((3, 24), body, turning, blade, lift, rise),
        (26.4, but(wide, pel=(0, 0.02, 0.86), py=0, cy=0, hy=0, RH=(0.24, 0.42, 1.76), sw=(0.42, 0.40, 0.82), **{k: CRANE[k] for k in ("LF", "Lp")}, RF=(0.18, 0.10, 0.16), Rp=-20)),
        (30, wide), (36, low),
    ], [(3.9, 23.4)], span=5.0)  # fmt: skip


def _razor_spin_air():
    """Two somersaults, the straight arm milling round beside him: the blade passes the enemy at 5, 10 and 15."""
    ball = P(pel=(0, 0, 0.84), pp=24, cp=30, tip=-30, py=0, cy=0, **TUCK, **_air, LH=(-0.40, 0.24, 1.02))
    long = P(  # opened up
        pel=(0, 0, 0.88), pp=4, cp=0, tip=-24, py=0, cy=0, **_air, RF=(0.16, -0.40, 0.12), LF=(-0.14, 0.18, 0.16), Rt=0, Lt=0, Rp=-60, Lp=-20,
        LH=(-0.56, -0.02, 1.36),
    )  # fmt: skip
    body = [(3, ball), (9, ball), (13, but(ball, pp=12, cp=14, **SPLIT)), (17, long), (20, long)]
    over = _line((3, 0), (5.6, 92), (10.6, 308), (15.6, 516), (18.4, 626), (20, 676))
    blade = _line((3, -30), (5.6, 90), (10.6, 450), (15.6, 810), (18, 935), (20, 1010))  # 0: up, 90: at the enemy
    keys = []
    for t in np.arange(3, 20.01, 1.0):
        q, turned = through(body, t), over(t)
        a = np.radians(blade(t) - turned)
        middle = q["pel"][2] + 0.50
        keys.append((float(t), but(q, flip=turned, RH=(0.40, 0.50 * np.sin(a), middle + 0.50 * np.cos(a)), sw=(0.16, float(np.sin(a)), float(np.cos(a))))))
    catch = P(pel=(0, 0, 0.72), py=-14, cy=-10, cp=18, flip=720, **LOW, RH=(0.60, 0.16, 1.06), sw=(0.90, 0.20, 0.10), LH=(-0.56, 0.02, 1.24))
    return _move((5, 15, 16), [
        (1.6, P(pel=(0, 0, 0.88), cp=-10, tip=-10, flip=-12, **TUCK, **_air, RH=(0.34, -0.12, 1.70), sw=(0.30, -0.80, 0.52), LH=(-0.40, 0.20, 1.30))),
        *keys,
        (23.4, catch), (29, but(catch, pel=(0, 0, 0.66), py=-34, cy=-16, hy=45, RH=(0.54, -0.14, 0.82), sw=(0.76, -0.56, -0.24), LH=(-0.40, 0.30, 0.96))),
    ], [(3.8, 20.0)], span=5.0)  # fmt: skip


def _blade_storm():
    """Sheathed dash, then one dance: draw-cut, a full low turn, up with a kick, a jumping turn the other way, a
    cut from over the head, the X. Then he slides out low, the blade trailing, and rises into his stance."""
    dash = dict(py=16, cy=14, pp=34, cp=22, wind=(0, -1.4, 0.25))
    stretched = dict(RF=(0.12, -0.78, 0.14), LF=(-0.12, 0.60, 0.0), Rt=0, Lt=0, Rp=-60)
    rush = [
        (2.6, sheathed(pel=(0, -0.06, 0.56), **{**dash, "pp": 22}, **LOW)),
        (6, sheathed(pel=(0, 0.10, 0.62), **dash, RF=(0.12, 0.62, 0.10), LF=(-0.14, -0.66, 0.24), Rt=0, Lt=0, Lp=-60)),
        (10.2, sheathed(pel=(0, 0.14, 0.54), **dash, **stretched)),
        (12.0, P(pel=(0, 0.12, 0.62), py=22, cy=20, pp=18, cp=16, **LUNGE, RH=(-0.30, 0.42, 1.06), sw=(-0.95, 0.30, -0.06), LH=(-0.34, 0.10, 0.84))),
        (12.9, P(pel=(0, 0.14, 0.66), py=-6, cy=-6, pp=10, cp=10, **LUNGE, RH=(0.12, 0.64, 1.24), sw=(0.10, 0.99, 0.10), LH=(-0.42, 0.06, 0.92))),
        (14.2, P(pel=(0, 0.12, 0.72), py=-34, cy=-28, cp=0, **LUNGE, RH=(0.60, 0.08, 1.42), sw=(0.94, -0.14, 0.30), LH=(-0.50, 0.12, 1.02))),
    ]  # fmt: skip
    level = dict(py=0, cy=0, hy=0)
    kick = dict(LF=(-0.10, 0.62, 0.86), RF=tiptoe(0.06, -0.06, -36), Rt=0, Lt=0, Rp=-36, Lp=30, LK=(-0.2, 1, 0.8), RK=(0.25, 1, 0.1))
    flying = dict(RF=(0.16, -0.40, 0.42), LF=(-0.10, 0.30, 0.52), Rt=0, Lt=0, Rp=-60, Lp=-10)
    body = [
        (15.2, P(pel=(0, 0.08, 0.66), pp=8, cp=10, **level, **LUNGE_R, **_free(0.66, 1))),
        (17, P(pel=(0, 0.02, 0.44), pp=18, cp=20, tip=2, **level, **SKATE, **_free(0.44, 0.2), wind=(0, -0.9, 0.4))),
        (21, P(pel=(0, 0, 0.42), pp=16, cp=18, tip=3, **level, **SKATE, **_free(0.42, 1), wind=(0, -0.9, 0.4))),
        (25, P(pel=(0, 0, 0.50), pp=14, cp=16, tip=1, **level, **SKATE, **_free(0.50, 0.2), wind=(0, -0.9, 0.4))),
        (26.6, P(pel=(0, 0.02, 0.64), pp=10, cp=14, **level, **{**SKATE, "RF": (0.26, -0.24, 0.0), "LF": (-0.12, 0.22, 0.10)}, **_free(0.64, 0.5))),
        (28.9, P(pel=(0, 0, 0.92), pp=-12, cp=-10, z=0.02, **level, **kick, **_free(0.92, 1))),
        (31, P(pel=(0, 0, 0.90), pp=6, cp=6, tip=-10, z=0.26, **level, **{**flying, "LF": (-0.12, 0.42, 0.66)}, **_free(0.90, 0.2), wind=(0, -0.8, 0.4))),
        (33.4, P(pel=(0, 0, 0.90), pp=6, cp=0, tip=-12, z=0.32, **level, **flying, **_free(0.90, 1), wind=(0, -0.8, 0.4))),
        (34.6, P(pel=(0, 0, 0.90), pp=0, cp=-12, tip=-6, z=0.24, **level, **flying, **_free(0.90, 0.8), wind=(0, -0.8, 0.4))),
    ]  # fmt: skip
    turning = _line((15.2, -4), (16.9, 50), (20.9, 210), (24.9, 356), (26.6, 372), (28.4, 338), (32.9, 156), (34.6, 84))
    blade = _line((15.2, -12), (16.9, 90), (20.9, 450), (24.9, 810), (26.5, 886), (27.3, 870), (28.9, 810), (32.9, 450), (34.6, 330))
    lift = _line((15.2, 0.1), (16.9, -0.22), (21, 0), (25, 0.0), (26.6, -0.34), (28.0, -0.24), (28.9, 0.0), (30.4, 0.34), (32.9, 0.05), (34.6, 0.12))
    rise = _line((15.2, 0.2), (16.9, -0.2), (21, 0.05), (25, 0.0), (26.6, -0.5), (28.0, -0.35), (28.9, 0.35), (30.4, 0.75), (32.9, 0.0), (34.6, 0.5))
    chop = P(
        pel=(0, 0.16, 0.58), py=2, cy=2, pp=18, cp=28, **LUNGE,
        RH=(0.08, 0.64, 1.10), sw=(0.10, 0.97, -0.22), LH=(-0.50, -0.02, 1.06), wind=(0, -0.4, 0.5),
    )  # fmt: skip
    cross, streaks = _x_cut(40.8, None, pel=(0, 0.12, 0.70), **LUNGE)
    after = [
        (36.0, but(chop, pel=(0, 0.08, 0.80), z=0.10, spin=26, pp=2, cp=-6, RH=(0.14, 0.24, 1.86), sw=(0.16, -0.10, 0.98))),
        (36.9, chop),
        (37.5, but(chop, py=-10, cy=-22, hy=26, pel=(0, 0.16, 0.54), RH=(0.36, 0.40, 0.66), sw=(0.56, 0.52, -0.64))),
        (38.5, but(chop, py=-38, cy=-26, hy=56, cp=8, pel=(0, 0.14, 0.62), RH=(0.58, -0.12, 1.08), sw=(0.62, -0.78, 0.02))),
        (39.3, cross[0][1]),
        *cross[1:],
    ]
    # One leg slides far ahead and the blade trails low behind him. It stays there while he rises, so it is already
    # where he holds it in his stance.
    slid = P(
        pel=(0.02, 0.10, 0.48), py=-48, cy=-24, pp=14, cp=16, RF=tiptoe(0.22, -0.58, -30), LF=(-0.13, 0.78, 0), Rt=-46, Lt=0, Rp=-30,
        RH=(0.62, -0.20, 0.64), RE=(0.4, -0.7, -0.6), sw=(0.76, -0.60, -0.25), LH=(-0.26, 0.54, 0.96), wind=(0, -0.6, 0.0),
    )  # fmt: skip
    out = [
        (52, slid),
        (59, but(slid, pel=(0.02, 0.10, 0.45), py=-52, hy=70, LF=(-0.13, 0.84, 0), RH=(0.59, -0.29, 0.61), sw=(0.70, -0.68, -0.22), LH=(-0.24, 0.55, 0.92))),
        (67, but(slid, pel=(0.01, 0.05, 0.54), py=-46, cy=-18, hy=58, pp=13, cp=14, LF=(-0.13, 0.68, 0), RF=(0.21, -0.50, 0), Rp=0, RH=(0.55, -0.28, 0.66), sw=(0.68, -0.68, -0.27), LH=(-0.27, 0.49, 0.89))),
        (75.5, P(pel=(0, -0.01, 0.67), py=-40, cy=-11, pp=11, cp=12, **{**LOW, "LF": (-0.14, 0.48, 0)}, RH=(0.47, -0.24, 0.71), RE=(0.5, -0.9, -0.3), sw=(0.67, -0.68, -0.30), LH=(-0.26, 0.44, 0.85))),
    ]  # fmt: skip
    keys = [*rush, *_whirl((15.2, 34.4), body, turning, blade, lift, rise), *after, *out]
    return _move((12, 32, 40), keys, [(11.6, 14.6, 1.0), (15.6, 26.6), (27.2, 34.4), (35.4, 37.8), *streaks], span=5.0)


# Shift: not a move of the rules' list, but drawn like one. 16 ticks of travel, 8 of braking. Both hands trail loosely behind
# him by the hips, the elbows a little bent, and the blade follows the arm (owner's word, DECISIONS #84).
# Seen from the chest, no elbow bends backwards and no upper arm goes further back than a shoulder lets it. He straightens up
# so fast as he brakes that hands left behind would break the arms, so in both dashes they go along with the body.
ARMS_ALONG = {**AHEAD, **dict.fromkeys(("RH", "RE", "sw", "LH", "LE"), 1.2)}
BEHIND = dict(RE=(0.4, -0.4, 0.9), LE=(-0.97, 0.22, -0.14))
BRAKING = dict(RE=(-0.3, -0.9, 0.2), LE=(-0.7, 0.63, -0.34))


def _dash():
    """A long low dash the way he goes: a hard push-off, the back leg stretched out, the front knee drives up and the leg
    reaches for the landing, then a short skid. The sword arm goes straight back, the sword turned round in the hand: blade up
    across his back."""
    fly = P(
        pel=(0, 0.16, 0.48), py=-24, cy=-12, pp=46, cp=16, hp=-18, RF=(0.22, -0.80, 0.16), LF=(-0.12, 0.48, 0.20), Rt=-20, Lt=0, Rp=-66, Lp=-14,
        RH=(0.27, -0.07, 0.60), sw=(-0.52, -0.04, 0.85), LH=(-0.24, 0.08, 0.78), **BEHIND, wind=(0, -1.5, 0.05),
    )  # fmt: skip
    skid = P(
        pel=(0, -0.12, 0.54), py=-40, cy=-18, pp=0, cp=8, RF=(0.22, -0.46, 0), LF=(-0.14, 0.52, 0), Rt=-60, Lt=-8, Lp=16,
        RH=(0.31, -0.48, 0.58), sw=(0.12, -0.87, 0.48), LH=(-0.28, -0.32, 0.67), **BRAKING, wind=(0, 0.4, 0.2),
    )  # fmt: skip
    return dict(_move((16, 0, 8), [
        (2.2, but(fly, pel=(0, 0.10, 0.60), pp=36, RF=(0.18, -0.62, 0.0), Rp=-48, LF=(-0.12, 0.34, 0.16), RH=(0.40, -0.12, 0.62), sw=(0.18, -0.86, 0.48), LH=(-0.26, 0.11, 0.83), RE=(0.1, -0.7, 0.7), LE=(-0.85, 0.41, 0.34))),
        (6, fly), (13.5, but(fly, pel=(0, 0.12, 0.45), RF=(0.24, -0.84, 0.14), LF=(-0.12, 0.70, 0.06), Lp=12, RH=(0.28, -0.10, 0.55), sw=(-0.50, -0.14, 0.85), LH=(-0.26, 0.04, 0.72), RE=(0.4, -0.4, 0.9), LE=(-0.87, 0.48, 0.11))),
        (17.6, skid), (20.4, but(skid, pel=(0, -0.08, 0.60), LF=(-0.14, 0.46, 0), Lp=0, RH=(0.37, -0.36, 0.66), sw=(0.52, -0.85, 0.02), LH=(-0.46, 0.01, 0.71), LE=(-0.76, 0.6, 0.26))),
    ], []), ahead=ARMS_ALONG)  # fmt: skip


def _dash_back():
    """Shift away from the enemy: he glides back low on one leg, eyes on them, both hands behind him and the blade up across his back."""
    glide = P(
        pel=(0.04, -0.20, 0.50), py=-50, cy=-12, pp=10, cp=18, RF=(0.17, -0.34, 0), LF=(-0.12, 0.62, 0.04), Rt=-55, Lt=0, Lp=22, RK=(0.6, 1, 0.1),
        RH=(0.39, -0.60, 0.56), sw=(-0.62, -0.32, 0.72), LH=(-0.27, -0.28, 0.67), RE=(-0.3, -0.8, 0.5), LE=(-0.75, 0.55, 0.35), wind=(0, 1.1, 0.10),
    )  # fmt: skip
    dig = but(glide, pel=(0.02, -0.02, 0.48), pp=20, cp=24, RF=(0.22, -0.56, 0), LF=(-0.13, 0.44, 0), Lp=0, RH=(0.38, -0.36, 0.49), sw=(0.00, -0.80, 0.60), LH=(-0.31, -0.02, 0.76), LE=(-0.83, 0.51, 0.22), wind=(0, -0.3, 0.2))
    return dict(_move((16, 0, 8), [
        (2.4, but(glide, pel=(0.02, -0.14, 0.60), LF=(-0.13, 0.44, 0.06), Lp=0, RH=(0.39, -0.45, 0.63), sw=(0.18, -0.86, 0.48), LH=(-0.41, 0.00, 0.75), LE=(-0.5, 0.6, 0.6))),
        (6.5, glide), (13.5, but(glide, pel=(0.04, -0.24, 0.46), LF=(-0.12, 0.70, 0.02), RH=(0.38, -0.64, 0.53), sw=(-0.60, -0.36, 0.72), LH=(-0.27, -0.35, 0.65))),
        (17.8, dig), (20.4, but(dig, pel=(0, -0.02, 0.58), RF=(0.21, -0.46, 0), RH=(0.39, -0.31, 0.57), sw=(0.52, -0.85, 0.02), LH=(-0.40, 0.13, 0.78), LE=(-0.45, 0.7, 0.55))),
    ], []), ahead=ARMS_ALONG)  # fmt: skip


# The jump is drawn against his speed, not against time: it leaves the floor at JUMP_SPEED and gravity takes over, both as
# in assets/robots/striker.ron. So he is at the top when he stops rising and has his legs out before any landing.
JUMP_SPEED, GRAVITY = 8.5, 24.0
TOUCH = dict(RF=tiptoe(0.21, -0.36, -20), LF=tiptoe(-0.14, 0.34, -8), Rt=-40, Lt=-4, Rp=-20, Lp=-8)


def _jump():
    """Off the back foot with the front knee up, loosely gathered at the top, then both legs reach for the floor."""
    end = 60 * 2 * JUMP_SPEED / GRAVITY
    keys = [
        (0, P(pel=(0, 0, 0.90), py=-32, cy=-10, pp=8, cp=6, RF=(0.17, -0.34, 0.06), LF=(-0.13, 0.20, 0.22), Rt=-40, Lt=0, Rp=-55, Lp=-14, RH=(0.44, -0.22, 0.80), sw=(0.62, -0.72, -0.32), LH=(-0.30, 0.34, 0.88), wind=(0, -0.3, -0.5))),
        (7, P(pel=(0, 0, 0.95), py=-26, cy=-8, pp=2, cp=0, RF=(0.14, -0.34, 0.12), LF=(-0.13, 0.22, 0.42), Rt=-26, Lt=0, Rp=-62, Lp=-24, RH=(0.48, -0.26, 0.84), sw=(0.56, -0.76, -0.33), LH=(-0.42, 0.18, 0.92), wind=(0, -0.3, -0.5))),
        (18, P(pel=(0, 0, 0.90), py=-26, cy=-8, pp=12, cp=10, RF=(0.15, -0.20, 0.30), LF=(-0.13, 0.20, 0.36), Rt=-26, Lt=0, Rp=-42, Lp=-20, RH=(0.50, -0.20, 0.88), sw=(0.66, -0.73, -0.16), LH=(-0.46, 0.14, 0.96), wind=(0, -0.3, 0.1))),
        (23, P(pel=(0, 0, 0.93), py=-28, cy=-8, pp=8, cp=8, RF=(0.17, -0.19, 0.16), LF=(-0.14, 0.18, 0.22), Rt=-32, Lt=0, Rp=-38, Lp=-24, RH=(0.52, -0.18, 0.92), sw=(0.70, -0.71, -0.04), LH=(-0.50, 0.12, 1.00), wind=(0, -0.2, 0.4))),
        (29, P(pel=(0, 0, 0.945), py=-30, cy=-8, pp=5, cp=6, RF=(0.17, -0.20, 0.06), LF=(-0.14, 0.18, 0.055), Rt=-36, Lt=0, Rp=-30, Lp=-22, RH=(0.53, -0.18, 0.94), sw=(0.71, -0.70, 0.02), LH=(-0.52, 0.12, 1.02), wind=(0, -0.2, 0.5))),
        (36, P(pel=(0, 0, 0.93), py=-32, cy=-8, pp=5, cp=7, RF=(0.19, -0.27, 0.04), LF=(-0.14, 0.24, 0.03), Rt=-38, Lt=-2, Rp=-26, Lp=-16, RH=(0.53, -0.18, 0.93), sw=(0.72, -0.69, 0.02), LH=(-0.51, 0.14, 1.01), wind=(0, -0.2, 0.5))),
        (end, P(pel=(0, 0, 0.905), py=-33, cy=-8, pp=5, cp=8, **TOUCH, RH=(0.52, -0.18, 0.90), sw=(0.72, -0.69, -0.02), LH=(-0.48, 0.18, 0.98), wind=(0, -0.2, 0.5))),
    ]  # fmt: skip
    return dict(k="striker", n=(end / 2, 0, end / 2), keys=keys, cuts=[], span=4.0)


def _land(touch):
    """The knees take the fall, deep and soft, and he comes up into his stance without moving his feet."""
    return _move((3, 0, 13), [
        (3, P(pel=(0, -0.02, 0.56), py=-40, cy=-10, pp=20, cp=22, **LOW, RH=(0.70, -0.16, 0.50), RE=(-0.8, -0.6, -0.2), sw=(0.72, -0.69, -0.06), LH=(-0.11, 0.49, 0.40), LE=(0.1, -1, 0), wind=(0, -0.1, 0.4))),
        (6, P(pel=(0, -0.03, 0.57), py=-40, cy=-10, pp=20, cp=21, **LOW, RH=(0.52, -0.48, 0.51), RE=(0, 0, 1), sw=(0.71, -0.69, -0.13), LH=(-0.10, 0.44, 0.42), LE=(0.6, -0.5, -0.6), wind=(0, -0.1, 0.1))),
    ], [], start=touch)  # fmt: skip


def _leap():
    """Shift after a launch: up at the enemy like an arrow, arms and blade trailing. Often over in five ticks."""
    arrow = P(
        pel=(0, 0.06, 0.98), py=-22, cy=-10, pp=24, cp=8, hp=-12, RF=(0.14, -0.40, 0.14), LF=(-0.11, -0.24, 0.20), Rt=-10, Lt=0, Rp=-72, Lp=-66,
        RH=(0.50, -0.28, 0.92), sw=(0.42, -0.72, -0.55), LH=(-0.48, -0.24, 1.00), LE=(-0.8, -0.4, -0.2), wind=(0, -0.8, -1.2),
    )  # fmt: skip
    keys = [
        (0, but(arrow, pel=(0, 0, 0.90), pp=22, RF=(0.17, -0.42, 0.05), Rp=-60, LF=(-0.13, 0.02, 0.26), Lp=-30, RH=(0.50, -0.26, 0.82), LH=(-0.42, 0.04, 0.92))),
        (1.6, arrow),
        (12, but(arrow, pp=30, py=-28, RF=(0.13, -0.48, 0.18), LF=(-0.11, -0.32, 0.22), RH=(0.53, -0.32, 0.96), LH=(-0.52, -0.28, 1.05))),
        (24, but(arrow, pp=22, py=-16, RF=(0.14, -0.36, 0.14), LF=(-0.12, -0.16, 0.26), RH=(0.50, -0.26, 0.92), LH=(-0.48, -0.16, 1.00))),
    ]  # fmt: skip
    return dict(k="striker", n=(24, 0, 0), keys=keys, cuts=[], span=4.0)


IDLE_TICKS = 120


def idle(k):
    """Standing, k from 0 to 1 and round again: his weight goes from one foot to the other and back while he breathes
    twice. The feet stay where they are, the eyes stay on the enemy, both arms hang low."""
    sway, late = np.sin(2 * np.pi * k), np.sin(2 * np.pi * (k - 0.10)) + np.sin(2 * np.pi * 0.10)
    breath, sink = np.sin(4 * np.pi * k), (1 - np.cos(4 * np.pi * k)) / 2
    q = READY
    move = lambda p, *by: tuple(float(a + b) for a, b in zip(p, by))
    return but(
        q, pel=move(q["pel"], 0.050 * sway, 0.030 * sway, -0.040 * sink), py=q["py"] + 5 * sway, cy=q["cy"] - 2 * sway,
        hy=q.get("hy", 0) - 3.6 * sway, cp=q["cp"] - 2.5 * breath, cr=3.0 * late,
        RH=move(q["RH"], 0.048 * late, 0.024 * late, 0.014 * breath - 0.032 * sink), sw=nz(move(q["sw"], 0.03 * late, 0, 0.09 * late)),
        LH=move(q["LH"], 0.040 * late, 0.030 * late, 0.016 * breath - 0.032 * sink),
    )  # fmt: skip


DASH, DASH_BACK = _dash(), _dash_back()
JUMP, LEAP = _jump(), _leap()
LAND = _land(JUMP["keys"][-1][1])


# Which way an elbow points near the ticks where it would flip to the other side of its arm (or, at the end of E, stay up at
# the shoulder), by tick of the pose. Found by a search for the calmest way close to the drawing; hands and blade stay put.
ELBOWS = {
    ("air1", "LE"): {5.2: (-0.64, 0.02, -0.77), 6.7: (-0.5, -0.84, -0.18), 8.1: (-0.5, -0.47, -0.73), 10: (-0.55, -0.49, -0.68)},
    ("air2", "LE"): {3: (-0.11, -0.44, -0.89), 4: (-0.39, -0.03, -0.92), 5: (-0.18, -0.86, -0.47), 6: (-0.58, -0.67, -0.46), 7: (-0.15, -0.84, -0.52)},
    ("blade_storm", "LE"): {12: (-0.93, 0.24, -0.28), 14.2: (-0.59, -0.46, -0.66), 15.2: (-0.46, -0.02, -0.89), 16.2: (-0.39, -0.19, -0.9),
        17.2: (-0.8, -0.22, -0.55), 18.2: (-0.8, -0.22, -0.55), 19.2: (-0.65, -0.27, -0.71), 20.2: (-0.48, -0.52, -0.71), 21.2: (-0.35, -0.24, -0.9),
        22.2: (-0.54, -0.42, -0.73), 38.5: (-0.63, -0.51, -0.59), 39.3: (-0.69, 0.07, -0.72), 40.2: (-0.31, -0.26, -0.91), 41.4: (-0.26, -0.04, -0.97),
        42.4: (-0.84, -0.27, -0.47), 43.5: (-0.61, -0.51, -0.6), 44.5: (-0.76, -0.57, -0.31), 45.5: (-0.3, 0.02, -0.95), 46.8: (-0.73, -0.41, -0.55)},
    ("heavy_finisher", "LE"): {4.4: (-0.72, -0.52, -0.47), 4.9: (-0.55, -0.48, -0.68), 5.4: (-0.31, -0.35, -0.88), 5.9: (0.29, -0.38, -0.88),
        6.4: (0.03, -0.81, -0.58), 6.9: (0.15, -0.76, -0.63), 7.4: (0.98, 0.1, -0.17), 7.9: (0.05, -0.61, -0.79), 8.4: (-0.51, -0.7, -0.5),
        8.9: (-0.55, -0.58, -0.6), 9.4: (-0.18, -0.47, -0.87), 9.9: (-0.62, -0.4, -0.68), 10.4: (-0.16, -0.42, -0.89), 10.9: (-0.66, -0.53, -0.53),
        11.4: (-0.79, -0.42, -0.44)},
    ("razor_spin", "LE"): {1.6: (-0.05, 0.94, -0.35), 3: (-0.73, 0.61, -0.33), 4: (-0.09, 0, -1), 5: (-0.38, -0.26, -0.89), 6: (-0.13, -0.57, -0.81),
        7: (0.83, -0.12, -0.54), 8: (-0.9, -0.31, -0.3), 9: (-0.58, -0.75, -0.33), 10: (-0.16, -0.82, 0.56)},
    ("razor_spin_air", "LE"): {3: (-0.24, -0.7, -0.67), 6: (0.32, -0.79, -0.53), 7: (0.1, -0.87, -0.48), 8: (0.14, -0.94, -0.31),
        9: (-0.19, -0.9, -0.38), 10: (-0.35, -0.89, -0.31), 12: (-0.63, -0.65, -0.43), 13: (-0.68, -0.31, -0.66), 14: (-0.68, -0.01, -0.73)},
    ("razor_spin", "RE"): {30: (0.55, -0.62, -0.55), 36: (-0.13, -0.93, -0.33)},
    ("razor_spin_air", "RE"): {20: (0.6, -0.38, -0.71), 23.4: (0.73, -0.48, -0.5), 29: (0.42, -0.76, -0.49)},
    ("slash1", "LE"): {2.8: (-0.65, -0.61, -0.46), 5: (-0.73, -0.32, -0.61), 6.4: (-0.07, -0.94, 0.34), 7.7: (0.35, -0.85, -0.41),
        9.4: (-0.15, -0.23, -0.96), 11.4: (-0.05, 0.37, -0.93)},
    ("spinning_cut", "RE"): {13: (0.93, -0.05, -0.36), 14: (-0.3, -0.83, -0.48), 15: (0.87, -0.24, -0.43), 16: (0.62, 0.64, -0.46),
        17: (0.61, -0.66, -0.44), 18.4: (0.23, 0.32, -0.92), 20: (-0.54, -0.65, -0.54)},
}  # fmt: skip


def _calm(moves):
    for (move, elbow), ways in ELBOWS.items():
        keys = moves[move]["keys"]
        moves[move]["keys"] = [(t, but(q, **{elbow: ways[round(float(t), 2)]}) if round(float(t), 2) in ways else q) for t, q in keys]
    return moves


# Degrees he nods the hat by tick, so that arms and blade pass over the brim instead of through it.
NODS = {
    "razor_spin": ((0, 0), (9, 18), (19, 20), (21.5, 29), (23, 28), (24, 18), (26, -4), (29, -2), (33, 0)),
    "blade_storm": ((13, 0), (18, 22), (22, 18), (30, 0)),
    "rising_spin": ((5, 0), (10, 26), (14, 12), (20, 24), (26, 0)),
}


def _nod(moves):
    for move, by in NODS.items():
        ticks, degrees = zip(*by)
        moves[move]["keys"] = [(t, but(q, hat=(float(np.interp(t, ticks, degrees)), 0, 0))) for t, q in moves[move]["keys"]]
    return moves


STRIKER = _nod(_calm(_moves()))
