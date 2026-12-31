"""How Vex moves: a flowing martial artist, low and side-on, hands open. What it should look like: docs/MOVES.md.

Poses at ticks, joined smoothly, as Striker's are (striker_moves.py). Drawn here so far: standing, running, the jump and
its landing, both dodges, the leap after a launch and her strikes on the ground and in the air. Her skills are in
vex_skills.py, guard and reactions in vex_hurt.py.

In a pose `Ro` and `Lo` open the hands: 0 a fist, 1 flat, above 2 the fingers bend back against the floor. `Rw` and `Lw`
turn the forearms: at 90 the fists face the sky.
"""

from fx import CHEST, HIPS, TRAILING, at, through
from poses import RUN_TICKS, UPRIGHT, run as sprint
from rig import body, np, nz, rotv, v, whole
from striker_moves import FACE_AHEAD, but, tiptoe

WAIST = dict(shw=0.165, hpw=0.095)  # half her width at shoulders and hips


def P(**k):
    """A pose. Every pose has the same entries, so any two blend."""
    q = {
        **dict(
            wind=(0, -0.45, -0.05), drape=1, fan=0, **WAIST, pel=(0, -0.02, 0.86), py=0, pp=0, pr=0, cy=0, cp=0, cr=0, hp=0, hr=0,
            RH=(0.34, 0.10, 0.96), LH=(-0.30, 0.42, 1.14), RE=(0.7, -0.8, -0.3), LE=(-0.7, -0.4, -0.7), RF=(0.17, -0.38, 0), LF=(-0.13, 0.34, 0),
            Rt=0, Lt=0, Rp=0, Lp=0, RK=(0.25, 1, 0.1), LK=(-0.25, 1, 0.1), Ro=0.8, Lo=0.8, Rw=0, Lw=0, blade=0, left_blade=0, flat=0, **UPRIGHT,
        ),
        **k,
    }  # fmt: skip
    if "hy" not in k:
        q["hy"] = _eyes_on_them(q["spin"] + q["py"] + 0.7 * q["cy"])
    return q


def _eyes_on_them(turned):
    """How far she turns her head to keep looking at the enemy. In a full turn she looks back over one shoulder as long
    as she can, and then whips round to look over the other."""
    turned = (turned + 180) % 360 - 180
    away = np.clip((180 - abs(turned)) / (180 - FACE_AHEAD), 0, 1)
    return float(-np.sign(turned) * min(abs(turned), FACE_AHEAD * away))


def moved(p, *by):
    return tuple(float(a + b) for a, b in zip(p, by))


def _move(n, keys, start=None, last={}, **more):
    """`n`: startup, active, recovery. From her stance through the poses and back into it. `last`: what is still on its way
    there when the move ends, such as fingers that open slowly; the game carries it over into her stance."""
    whole_turns = {k: 360 * round(keys[-1][1][k] / 360) for k in ("spin", "flip")}
    return dict(k="vex", n=n, keys=[(0, start or READY), *keys, (sum(n), but(READY, **{**last, **whole_turns}))], cuts=[], span=4.0, **more)


# ---- standing: side-on and low, the weight on the back leg, the open left hand ahead, the right one waiting at her ribs
FEET = dict(RF=(0.18, -0.38, 0), LF=(-0.12, 0.34, 0), Rt=-54, Lt=-6, Rp=0, Lp=0)
READY = P(
    pel=(0.015, -0.08, 0.75), py=-44, pp=6, pr=-4, cy=-12, cp=9, cr=5, hp=5, hr=-3, **FEET,
    RH=(0.28, 0.17, 0.96), RE=(0.7, -0.9, -0.4), LH=(-0.29, 0.46, 1.07), LE=(-0.8, -0.1, -0.8), Ro=0.62, Lo=0.90,
)  # fmt: skip
IDLE_TICKS = 120


def idle(k):
    """Standing, k from 0 to 1 and round again: her weight rolls from one leg to the other, and the hands float
    after it on small circles of their own. The feet stay where they are, the eyes stay on the enemy."""
    wave = lambda late, beats=1: np.sin(2 * np.pi * beats * (k - late))
    sway, late, last = wave(0), wave(0.08) + np.sin(2 * np.pi * 0.08), wave(0.16) + np.sin(2 * np.pi * 0.16)
    breath, sink = wave(0, 2), (1 - np.cos(4 * np.pi * k)) / 2
    q = READY
    return but(
        q, pel=moved(q["pel"], 0.048 * sway, 0.030 * sway, -0.030 * sink), py=q["py"] + 5 * sway, pr=q["pr"] + 4 * sway,
        cy=q["cy"] - 2.5 * late, cp=q["cp"] - 2 * breath, cr=q["cr"] - 5 * late, hy=q["hy"] - 3.2 * sway, hr=q["hr"] + 2 * late,
        RH=moved(q["RH"], 0.035 * late, 0.030 * wave(0.25), 0.030 * last - 0.012 * sink), LH=moved(q["LH"], 0.030 * late, 0.035 * last, 0.030 * wave(0.30, 1) - 0.012 * sink),
        Ro=q["Ro"] + 0.14 * wave(0.2), Lo=q["Lo"] - 0.12 * wave(0.4),
    )  # fmt: skip


def run(k):
    """A low sprint, k from 0 to 1 for one stride: long steps, flat hands that cut past her sides, the hair flying."""
    ahead = np.cos(2 * np.pi * (k + 0.05))  # 1 when the right leg is in front, -1 for the left
    legs = sprint(k, "V")
    q = P(**{n: legs[n] for n in ("pel", "pr", "cr", "Rt", "Lt", "RF", "LF", "Rp", "Lp", "RK", "LK")}, wind=(0, -1.0, 0.05), pp=20, cp=15, py=11 * ahead, cy=-26 * ahead, hp=2, Ro=0.95, Lo=0.95)
    for s, side, way in (("R", 1, -ahead), ("L", -1, ahead)):
        swing = np.radians(4 + 56 * way)
        q[s + "H"] = (side * (0.27 - 0.05 * way), 0.24 + 0.42 * np.sin(swing), 1.24 - 0.36 * np.cos(swing) + 0.05 * way)
        q[s + "E"] = (0.55 * side, -1, -0.15)
    return q


# ---- the jump is drawn against her speed, not against time: it leaves the floor at JUMP_SPEED and gravity takes over, both
# as in assets/robots/vex.ron. So she is at the top when she stops rising and has her legs out before any landing.
JUMP_SPEED, GRAVITY = 8.5, 24.0
TOUCH = dict(RF=tiptoe(0.18, -0.35, -20), LF=tiptoe(-0.12, 0.33, -8), Rt=-44, Lt=-5, Rp=-20, Lp=-8)


def _jump():
    """Off the back foot, the front knee drawn up high, the body long and arched; at the top she floats with open arms,
    then both legs reach for the floor."""
    end = 60 * 2 * JUMP_SPEED / GRAVITY
    keys = [
        (0, P(pel=(0, 0, 0.90), py=-34, cy=-8, pp=6, cp=2, RF=(0.15, -0.34, 0.06), LF=(-0.11, 0.24, 0.26), Rt=-40, Rp=-55, Lp=-20, RH=(0.42, -0.10, 0.98), LH=(-0.30, 0.44, 1.28), RE=(0.8, -0.7, 0.1), wind=(0, -0.3, -0.5))),
        (7, P(pel=(0, 0, 0.95), py=-28, cy=-6, pp=0, cp=-8, hp=-4, RF=(0.12, -0.34, 0.11), LF=(-0.11, 0.22, 0.52), Rt=-26, Rp=-64, Lp=-38, RH=(0.50, -0.22, 1.10), LH=(-0.40, 0.34, 1.50), RE=(0.7, -0.6, 0.4), LE=(-0.9, -0.2, -0.4), wind=(0, -0.3, -0.5))),
        (18, P(pel=(0, 0, 0.92), py=-28, cy=-8, pp=6, cp=2, hp=2, RF=(0.13, -0.38, 0.34), LF=(-0.11, 0.24, 0.44), Rt=-22, Rp=-62, Lp=-32, RH=(0.52, -0.20, 1.12), LH=(-0.43, 0.32, 1.48), RE=(0.7, -0.6, 0.1), LE=(-0.9, -0.2, -0.5), wind=(0, -0.3, 0.1))),
        (24, P(pel=(0, 0, 0.93), py=-31, cy=-8, pp=7, cp=6, hp=4, RF=(0.15, -0.24, 0.18), LF=(-0.12, 0.19, 0.24), Rt=-32, Rp=-46, Lp=-26, RH=(0.51, -0.14, 1.14), LH=(-0.42, 0.33, 1.42), RE=(0.8, -0.6, 0.1), LE=(-0.9, -0.2, -0.5), wind=(0, -0.2, 0.4))),
        (30, P(pel=(0, 0, 0.945), py=-34, cy=-8, pp=5, cp=7, hp=5, RF=(0.16, -0.20, 0.06), LF=(-0.12, 0.18, 0.055), Rt=-38, Rp=-30, Lp=-22, RH=(0.50, -0.08, 1.15), LH=(-0.41, 0.34, 1.36), RE=(0.8, -0.6, 0.1), LE=(-0.9, -0.2, -0.5), wind=(0, -0.2, 0.55))),
        (36, P(pel=(0, 0, 0.93), py=-36, cy=-8, pp=5, cp=8, hp=5, RF=(0.17, -0.27, 0.04), LF=(-0.12, 0.24, 0.03), Rt=-42, Lt=-3, Rp=-26, Lp=-16, RH=(0.48, -0.02, 1.13), LH=(-0.40, 0.35, 1.30), RE=(0.8, -0.6, 0.1), LE=(-0.9, -0.2, -0.5), wind=(0, -0.2, 0.55))),
        (end, P(pel=(0, 0, 0.905), py=-37, cy=-9, pp=5, cp=9, hp=5, **TOUCH, RH=(0.46, 0.02, 1.10), LH=(-0.39, 0.36, 1.25), RE=(0.8, -0.6, 0.1), LE=(-0.9, -0.2, -0.5), wind=(0, -0.2, 0.55))),
    ]  # fmt: skip
    return dict(k="vex", n=(end / 2, 0, end / 2), keys=keys, cuts=[], span=4.0)


def _land(touch):
    """Down like a cat: deep and soft, palms towards the floor, then up into her stance without moving her feet."""
    low = P(pel=(0, -0.05, 0.50), py=-44, cy=-10, pp=16, cp=22, hp=8, **FEET, RH=(0.50, 0.08, 0.60), LH=(-0.42, 0.42, 0.62), RE=(0.8, -0.7, 0.5), LE=(-0.9, -0.3, 0.5), Ro=1.1, Lo=1.1, wind=(0, -0.1, 0.45))
    return _move((3, 0, 13), [(3, low), (6, but(low, pel=(0.005, -0.06, 0.52), RH=(0.47, 0.09, 0.62), LH=(-0.40, 0.43, 0.67), wind=(0, -0.1, 0.1)))], start=touch)


def _leap():
    """Shift after a launch: up at the enemy, one knee drawn up, the other leg and both arms streaming out behind.
    Often over in five ticks."""
    dart = P(
        pel=(0, 0.06, 0.98), py=-18, cy=-6, pp=26, cp=4, hp=-14, RF=(0.12, -0.44, 0.20), LF=(-0.11, 0.24, 0.58), Rt=-8, Rp=-74, Lp=-44,
        RH=(0.44, -0.34, 1.12), LH=(-0.44, -0.26, 1.16), RE=(0.8, -0.4, 0.3), LE=(-0.8, -0.4, 0.3), Ro=0.95, Lo=0.95, wind=(0, -0.8, -1.1),
    )  # fmt: skip
    keys = [
        (0, but(dart, pel=(0, 0, 0.90), pp=22, RF=(0.15, -0.42, 0.05), Rp=-60, LF=(-0.12, 0.18, 0.34), Lp=-30, RH=(0.42, -0.16, 0.98), LH=(-0.40, 0.10, 1.10))),
        (1.8, dart),
        (12, but(dart, pp=32, py=-24, cp=0, RF=(0.12, -0.50, 0.26), LF=(-0.11, 0.26, 0.62), RH=(0.47, -0.38, 1.20), LH=(-0.48, -0.32, 1.24))),
        (24, but(dart, pp=20, py=-14, cp=6, RF=(0.13, -0.38, 0.18), LF=(-0.11, 0.26, 0.50), RH=(0.46, -0.22, 1.12), LH=(-0.44, -0.10, 1.18))),
    ]  # fmt: skip
    return dict(k="vex", n=(24, 0, 0), keys=keys, cuts=[], span=4.0)


# ---- Shift: 15 ticks of travel, 8 of braking. She turns over, so these are drawn in the arena and turned back into her
# own frame: while a hand stands on the floor, the floor runs away under her at DODGE_SPEED.
DODGE_SPEED = 15.0 / 60  # metres a tick, as in assets/robots/vex.ron
SMOOTH = lambda k: float(np.clip(k, 0, 1) ** 2 * (3 - 2 * np.clip(k, 0, 1)))


def _put(q, limb, spot, how=1.0):
    """The hand or foot goes to this spot of the arena, however the whole figure is turned."""
    turn, shift = whole(q)
    there = turn.T @ (v(*spot) - shift)
    q[limb] = tuple(np.array(q[limb]) * (1 - how) + there * how)


def _roll():
    """Shift: she dives low, rolls over one shoulder and comes up out of it still going."""
    ball = P(
        flip=130, z=-0.9, pel=(0, -0.24, 0.86), pp=34, cp=46, hp=112, py=0, RF=(0.13, 0.06, 0.48), LF=(-0.11, 0.10, 0.52), Rp=-30, Lp=-30, RK=(0.3, 1, 0.5), LK=(-0.3, 1, 0.5),
        RH=(0.24, 0.24, 0.62), LH=(-0.24, 0.28, 0.66), RE=(1, 0, 0.3), LE=(-1, 0, 0.3), Ro=0.5, Lo=0.5, wind=(0, -0.8, 0.1),
    )  # fmt: skip
    squat = P(flip=360, pel=(0, -0.10, 0.42), pp=22, cp=26, hp=-6, py=-14, cy=-4, RF=tiptoe(0.16, -0.34, -40), Rp=-40, Rt=-14, LF=(-0.13, 0.26, 0), RH=(0.36, 0.30, 0.52), LH=(-0.36, 0.42, 0.58), RE=(1, -0.4, 0.3), LE=(-1, -0.4, 0.3), wind=(0, -0.9, 0.05))
    return [
        (0, READY),
        (2.0, P(flip=24, pel=(0, 0.06, 0.62), pp=40, cp=22, hp=20, py=-20, cy=-8, RF=tiptoe(0.16, -0.50, -48), Rp=-48, Rt=-10, LF=(-0.12, 0.16, 0.06), RH=(0.28, 0.52, 0.84), LH=(-0.27, 0.62, 0.92), RE=(1, 0.2, -0.4), LE=(-1, 0.2, -0.4), Ro=1.4, Lo=1.4, wind=(0, -0.9, 0.1))),
        (3.8, but(ball, flip=80, z=-0.50, pel=(0, -0.10, 0.84), pp=40, cp=44, hp=122, tip=8, RF=(0.13, -0.44, 0.30), LF=(-0.12, -0.10, 0.36), Rp=-60, Lp=-50, RH=(0.24, 0.48, 1.12), LH=(-0.24, 0.52, 1.16), RE=(1, 0.3, 0), LE=(-1, 0.3, 0), Ro=2.0, Lo=2.0)),
        (5.4, but(ball, tip=12)), (7.5, but(ball, flip=212, tip=8)), (9.5, but(ball, flip=290, hp=80, LF=(-0.12, 0.16, 0.44), RF=(0.14, -0.02, 0.40))),
        (12.0, squat), (15.0, but(squat, pel=(0, -0.04, 0.52), pp=20, cp=18, hp=0, py=-26, cy=-8, RH=(0.40, 0.16, 0.72), LH=(-0.36, 0.44, 0.84), RF=tiptoe(0.18, -0.42, -24), Rp=-24, Rt=-32, wind=(0, -0.2, 0.2))),
        (23, but(READY, flip=360)),
    ]  # fmt: skip


def _handspring():
    """Shift away from the enemy: she throws herself back over her hands, legs in a split, and lands facing them again."""
    up = dict(RE=(1, -0.1, 0.2), LE=(-1, -0.1, 0.2))
    return [
        (0, READY),
        (2.0, P(flip=-24, z=-0.06, pel=(0, -0.04, 0.70), pp=-4, cp=-10, hp=-10, py=-20, cy=-6, RF=(0.17, -0.30, 0), LF=(-0.12, 0.34, 0.02), Rt=-30, RH=(0.32, 0.42, 1.38), LH=(-0.32, 0.46, 1.44), RE=(0.9, -0.2, -0.5), LE=(-0.9, -0.2, -0.5), wind=(0, 0.9, 0))),
        (4.0, P(flip=-82, z=-0.10, pel=(0, 0, 0.86), pp=-10, cp=-26, hp=-36, RF=(0.13, -0.10, 0.06), LF=(-0.11, 0.30, 0.14), Rp=-40, Lp=-40, RH=(0.21, 0.10, 1.88), LH=(-0.21, 0.12, 1.88), Ro=1.6, Lo=1.6, **up, wind=(0, 0.9, 0.2))),
        (5.7, P(flip=-134, z=-0.10, pel=(0, 0, 0.87), pp=-8, cp=-22, hp=-40, RF=(0.12, -0.30, 0.10), LF=(-0.11, 0.52, 0.26), Rp=-60, Lp=-50, RH=(0.21, 0, 1.90), LH=(-0.21, 0, 1.90), Ro=2.1, Lo=2.1, **up, wind=(0, 0.8, 0.2))),
        (8.0, P(flip=-180, z=0.08, pel=(0, 0, 0.87), pp=0, cp=-10, hp=-30, RF=(0.12, -0.56, 0.32), LF=(-0.10, 0.62, 0.38), Rp=-60, Lp=-40, RH=(0.21, 0, 1.90), LH=(-0.21, 0, 1.90), Ro=2.1, Lo=2.1, **up, wind=(0, 0.7, 0.1))),
        (10.3, P(flip=-224, z=-0.10, pel=(0, 0, 0.86), pp=14, cp=0, hp=-14, RF=(0.12, -0.52, 0.28), LF=(-0.10, 0.62, 0.36), Rp=-60, Lp=-30, RH=(0.21, 0, 1.90), LH=(-0.21, 0, 1.90), Ro=2.0, Lo=2.0, **up, wind=(0, 0.7, 0))),
        (13.0, P(flip=-304, z=-0.24, pel=(0, -0.04, 0.80), pp=24, cp=16, hp=6, py=-8, RF=(0.13, -0.50, 0.22), LF=(-0.11, 0.52, 0.18), Rp=-50, Lp=-10, RH=(0.42, 0.46, 1.38), LH=(-0.42, 0.52, 1.44), Ro=1.0, Lo=1.0, RE=(1, -0.3, 0), LE=(-1, -0.3, 0), wind=(0, 0.8, 0.1))),
        (15.6, P(flip=-352, z=-0.05, pel=(0, -0.08, 0.58), pp=18, cp=20, hp=4, py=-24, cy=-8, RF=tiptoe(0.17, -0.42, -20), LF=(-0.12, 0.32, 0), Rt=-34, Rp=-20, RH=(0.48, 0.18, 0.86), LH=(-0.42, 0.46, 0.92), RE=(0.9, -0.6, 0.1), LE=(-0.9, -0.4, 0.1), wind=(0, 0.5, 0.3))),
        (17.6, P(flip=-360, pel=(0, -0.09, 0.56), pp=14, cp=18, hp=5, py=-34, cy=-10, **FEET, RH=(0.44, 0.12, 0.80), LH=(-0.36, 0.46, 0.94), RE=(0.9, -0.7, 0.0), LE=(-0.9, -0.4, -0.2), wind=(0, 0.1, 0.2))),
        (23, but(READY, flip=-360)),
    ]  # fmt: skip


ROLL, HANDSPRING = _roll(), _handspring()
HANDS_DOWN = (5.4, 10.4)  # ticks in which she stands on her hands


def roll(t):
    return through(ROLL, t)


def handspring(t):
    q = through(HANDSPRING, t)
    first, last = HANDS_DOWN
    on = SMOOTH((t - first + 1.6) / 1.6) * SMOOTH((last + 1.6 - t) / 1.6)
    along = np.clip(t, first, last) - (first + last) / 2
    for s, x in (("R", 0.20), ("L", -0.20)):  # the palm stays on its spot of the floor, the wrist rolls over it
        _put(q, s + "H", (x, (DODGE_SPEED - 0.026) * along, 0.090 - 0.0025 * along**2), on)
    # the front foot comes down first, the back foot after it, both flat whatever the body still does
    for s, spot, lands in (("L", READY["LF"], 13.2), ("R", READY["RF"], 14.4)):
        down = SMOOTH((t - lands) / 1.6)
        _put(q, s + "F", spot, down)
        q[s + "p"] = q[s + "p"] * (1 - down) + (q["flip"] + 360) * down
    return q


JUMP, LEAP = _jump(), _leap()
LAND = _land(JUMP["keys"][-1][1])


# ---- strikes. The limb that strikes is on its ticks, everything else flows: hips first, the other arm last.
FIRST = {**dict.fromkeys(("pel", "py", "pp", "pr"), HIPS), **dict.fromkeys(("cy", "cp", "cr"), CHEST), **dict.fromkeys(("hp", "hr"), TRAILING)}


THIN = {"LH": 0.17, "RH": 0.17, "RK": 0.17}  # half as wide as the streak of a limb that goes straight, before the game narrows it


def _strike(n, strikes, keys, start=None, cuts=(), span=4.0, both=False, **more):
    """`strikes`: the joint that hits (LH, RH a fist, RE an elbow, RK a knee, RA a foot); it leaves the streak in `cuts`.
    Several: each leaves one of the `cuts`, in this order. `both`: the other hand strikes with it. `bare`: how far behind the fist its streak begins, so that the fist shows. `broad`: how
    much further up the leg a kick's streak reaches, 1 is the hip.
    `rings`: (tick, place) where a ring of light opens, and how large if not 1. `burns`: ticks in which her lights burn,
    because the rules give her armour. `edge`: the blade out of her forearm leaves the streak, 1 is as long as the blade. `arms`: light runs up both
    arms from the first tick to the second and stays until the third. `fades`: ticks in which the glow of Overdrive goes out.
    `kindles`: the tick from which her hair glows, as it does after every skill."""
    limbs = strikes if isinstance(strikes, tuple) else (strikes,)
    follows = [] if both else [k for s in "RL" if not {s + "H", s + "E"} & {*limbs} for k in (s + "H", s + "E")]
    m = _move(n, keys, start=start, strikes=("RH", "LH") if both else limbs, ahead={**FIRST, **dict.fromkeys(follows, TRAILING)}, **more)
    return {"thin": THIN.get(limbs[0], 0), **m, "cuts": list(cuts), "span": span, "by_turns": len(limbs) > 1}


def _light_string():
    """L, L L, L L L, L L L R: she glides in, steps through, leans out into a long kick, and whips round the other way."""
    M = {}
    step = dict(RF=tiptoe(0.20, -0.44, -30), LF=(-0.10, 0.52, 0), Rt=-50, Lt=-4, Rp=-30, Lp=0)
    M["v_jab"] = _strike((5, 3, 14), "LH", [
        (2.0, P(pel=(-0.02, -0.10, 0.69), py=-34, cy=-4, pp=6, cp=8, RF=(0.18, -0.38, 0), LF=(-0.12, 0.42, 0.06), Rt=-52, Lt=-4, Lp=12, RH=(0.24, 0.32, 1.12), RE=(0.8, -0.6, -0.5), LH=(-0.26, 0.25, 1.16), LE=(-0.9, -0.3, -0.6), Ro=0.5, Lo=0.1)),
        (5.0, P(pel=(0.02, 0.12, 0.72), py=-58, cy=-18, pp=8, cp=14, cr=-1, **step, RH=(0.33, 0.00, 1.04), RE=(0.6, -1, -0.2), LH=(0.03, 0.83, 1.34), LE=(-0.6, 0, -0.9), Ro=0.2, Lo=0)),
        (7.6, P(pel=(0.03, 0.15, 0.71), py=-62, cy=-22, pp=8, cp=16, cr=-2, **step, RH=(0.35, -0.04, 1.03), RE=(0.6, -1, -0.2), LH=(0.03, 0.85, 1.35), LE=(-0.6, 0, -0.9), Ro=0.2, Lo=0)),
        (10.8, P(pel=(0.04, 0.12, 0.70), py=-58, cy=-19, pp=8, cp=13, cr=-1, **step, RH=(0.36, -0.05, 1.04), RE=(0.6, -1, -0.2), LH=(-0.08, 0.70, 1.27), LE=(-0.7, 0, -0.8), Ro=0.3, Lo=0)),
        (15, _J1),
        (18.5, P(pel=(0.03, 0.0, 0.72), py=-48, cy=-13, pp=7, cp=10, cr=3, RF=tiptoe(0.19, -0.41, -12), LF=(-0.12, 0.40, 0.02), Rt=-52, Lt=-5, Rp=-12, RH=(0.32, 0.08, 0.98), RE=(0.7, -0.9, -0.3), LH=(-0.28, 0.46, 1.10), LE=(-0.8, -0.1, -0.8), Ro=0.55, Lo=0.42)),
    ], cuts=[(2.6, 7.6)], bare=0.16, last=dict(Lo=0.55))  # fmt: skip
    M["v_elbow"] = _strike((6, 3, 16), "RE", [
        (2.4, P(pel=(0.03, 0.06, 0.66), py=-34, cy=-24, pp=8, cp=12, cr=4, RF=(0.18, -0.14, 0.06), LF=(-0.12, 0.44, 0), Rt=-24, Lt=2, Rp=-24, RH=(0.28, 0.34, 1.24), RE=(1, -0.2, 0.3), LH=(-0.22, 0.52, 1.18), LE=(-0.8, 0, -0.7), Ro=0.1, Lo=0.3)),
        (4.4, P(pel=(0.0, 0.16, 0.70), py=4, cy=8, pp=8, cp=8, RF=(0.16, 0.38, 0.06), LF=(-0.14, 0.34, 0), Rt=4, Lt=16, Rp=10, RH=(0.06, 0.62, 1.27), RE=(1, 0, 0.25), LH=(-0.30, 0.32, 1.12), LE=(-0.8, -0.3, -0.6), Ro=0.1, Lo=0.4)),
        (6.2, P(pel=(-0.07, 0.23, 0.72), py=26, cy=28, pp=9, cp=10, cr=-9, RF=(0.15, 0.60, 0), LF=tiptoe(-0.16, 0.22, -20), Rt=14, Lt=30, Lp=-20, RH=(-0.23, 0.48, 1.25), RE=(0.45, 0.9, 0.3), LH=(-0.38, 0.14, 1.06), LE=(-0.8, -0.7, -0.3), Ro=0, Lo=0.5)),
        (8.6, P(pel=(-0.08, 0.25, 0.71), py=40, cy=42, pp=8, cp=11, cr=-8, RF=(0.15, 0.59, 0), LF=tiptoe(-0.16, 0.16, -28), Rt=16, Lt=34, Lp=-28, RH=(-0.33, 0.40, 1.24), RE=(0, 1, 0.3), LH=(-0.40, 0.06, 1.04), LE=(-0.8, -0.8, -0.3), Ro=0, Lo=0.6)),
        (11.5, P(pel=(-0.06, 0.24, 0.70), py=44, cy=42, pp=8, cp=11, cr=-6, RF=(0.15, 0.58, 0), LF=tiptoe(-0.16, 0.14, -28), Rt=16, Lt=34, Lp=-28, RH=(-0.29, 0.42, 1.18), RE=(0.1, 1, 0), LH=(-0.41, 0.05, 1.03), LE=(-0.8, -0.8, -0.3), Ro=0.1, Lo=0.6)),
        (16, _J2),
        (20.5, P(pel=(0.0, 0.08, 0.73), py=0, cy=4, pp=7, cp=10, RF=(0.19, 0.04, 0.07), LF=(-0.14, 0.14, 0), Rt=-16, Lt=10, Rp=-10, RH=(0.16, 0.36, 1.04), RE=(0.8, -0.3, -0.5), LH=(-0.36, 0.28, 1.06), LE=(-0.8, -0.4, -0.6), Ro=0.5, Lo=0.8)),
    ], start=_J1, cuts=[(2.8, 8.4)])  # fmt: skip
    kick = dict(drape=0, LF=(-0.10, 0.06, 0), Lt=64, RK=(-0.5, 0.1, 1), LK=(-0.6, 1, 0.1))
    M["v_kick"] = _strike((9, 4, 20), "RA", [
        (4.6, P(pel=(-0.08, 0.10, 0.80), py=58, cy=16, pp=8, cp=10, pr=-10, cr=-6, RF=(0.14, 0.40, 0.56), LF=(-0.12, 0.08, 0), drape=0, Rt=10, Lt=48, Rp=20, RK=(0.5, 1, 0.6), LK=(-0.5, 1, 0.1), RH=(-0.04, 0.24, 1.10), RE=(0.9, 0.5, -0.4), LH=(-0.40, 0.16, 1.22), LE=(-0.7, -0.7, -0.4), Ro=0.3, Lo=0.6)),
        (7.0, P(pel=(-0.10, 0.10, 0.85), py=74, cy=8, pp=12, cp=12, pr=-26, cr=-10, RF=(0.12, 0.66, 0.90), **kick, Rt=12, Rp=50, RH=(0.02, 0.07, 1.02), RE=(0.9, 0, -0.5), LH=(-0.46, 0.06, 1.24), LE=(-0.7, -0.7, -0.4), Ro=0.3, Lo=0.6)),
        (9.0, P(pel=(-0.10, 0.12, 0.86), py=82, cy=2, pp=16, cp=14, pr=-34, cr=-14, RF=(0.13, 1.00, 1.04), **kick, Rt=12, Rp=66, RH=(0.06, -0.07, 0.97), RE=(0.9, -0.3, -0.4), LH=(-0.52, -0.06, 1.22), LE=(-0.6, -0.8, -0.3), Ro=0.3, Lo=0.6)),
        (12.4, P(pel=(-0.10, 0.14, 0.87), py=86, cy=0, pp=18, cp=15, pr=-36, cr=-15, RF=(0.13, 0.99, 1.04), **kick, Rt=12, Rp=68, RH=(0.07, -0.08, 0.95), RE=(0.9, -0.3, -0.4), LH=(-0.53, -0.08, 1.21), LE=(-0.6, -0.8, -0.3), Ro=0.3, Lo=0.6)),
        (16, _J3),
        (21, P(drape=0, pel=(-0.03, 0.04, 0.80), py=28, cy=4, pp=8, cp=10, pr=-8, cr=-2, RF=(0.17, 0.16, 0.24), LF=(-0.11, 0.12, 0), Rt=-10, Lt=30, Rp=-20, RK=(0.3, 1, 0.3), RH=(0.26, 0.24, 1.06), RE=(0.8, -0.6, -0.4), LH=(-0.42, 0.22, 1.14), LE=(-0.8, -0.5, -0.5), Ro=0.5, Lo=0.8)),
        (26.5, P(pel=(0.02, -0.04, 0.73), py=-24, cy=-6, pp=8, cp=11, pr=-4, cr=3, RF=(0.19, -0.32, 0.03), LF=(-0.12, 0.24, 0), Rt=-44, Lt=4, Rp=-14, RH=(0.31, 0.16, 0.98), RE=(0.7, -0.8, -0.4), LH=(-0.33, 0.42, 1.08), LE=(-0.8, -0.2, -0.7), Ro=0.6, Lo=0.9)),
    ], start=_J2, cuts=[(4.8, 9.6)], thin=0.24)  # fmt: skip
    M["v_heel"] = _strike((10, 5, 24), "RA", [
        (1.4, P(spin=-10, pel=(-0.04, 0.06, 0.77), py=44, cy=-1, pp=10, cp=13, pr=-12, cr=-4, RF=(0.22, 0.05, 0.24), LF=(-0.09, 0.09, 0), Rt=0, Lt=36, Rp=0, RK=(0.6, 1, 0.3), LK=(-0.5, 1, 0.1), RH=(0.28, 0.14, 1.08), RE=(0.9, -0.4, -0.4), LH=(-0.36, 0.22, 1.18), LE=(-0.8, -0.3, -0.5), Ro=0.3, Lo=0.6)),
        (3.2, P(spin=-28, pel=(0, 0.02, 0.70), py=22, cy=-6, pp=8, cp=12, RF=(0.18, -0.20, 0.08), LF=(-0.07, 0.10, 0), Rt=-10, Lt=16, Rp=-20, RK=(0.5, 1, 0.2), RH=(0.36, 0.16, 1.10), RE=(0.9, -0.5, -0.4), LH=(-0.20, 0.42, 1.16), LE=(-0.8, 0.1, -0.6), Ro=0.4, Lo=0.6)),
        (6.0, P(spin=-122, fore=0.06, z=0.05, pel=(-0.01, 0, 0.80), py=0, cy=-10, pp=8, cp=6, pr=-12, cr=-6, RF=(0.34, -0.26, 0.34), LF=(-0.03, 0.02, 0.01), Rt=-20, Lt=0, Rp=-20, Lp=-24, RK=(0.7, 0.7, 0.2), RH=(0.30, 0.24, 1.20), RE=(0.9, -0.5, -0.4), LH=(-0.54, 0.46, 1.04), LE=(-0.9, -0.2, -0.4), Ro=0.4, Lo=0.6)),
        (8.4, P(spin=-200, fore=0.12, z=0.09, pel=(-0.03, 0, 0.87), py=0, cy=-8, pp=2, cp=0, pr=-32, cr=-12, RF=(0.64, -0.34, 0.86), LF=(-0.02, 0, 0.02), Rt=-60, Lt=0, Rp=10, Lp=-34, RK=(0.5, 1, 0.3), RH=(0.16, 0.18, 1.20), RE=(0.8, -0.5, -0.5), LH=(-0.80, 0.34, 0.94), LE=(-0.7, -0.6, -0.4), Ro=0.4, Lo=0.6)),
        (10.4, P(spin=-250, fore=0.16, z=0.10, pel=(-0.04, 0, 0.88), py=0, cy=-4, pp=0, cp=-2, pr=-38, cr=-14, RF=(0.72, -0.27, 1.14), LF=(-0.02, 0, 0.02), Rt=-70, Lt=0, Rp=20, Lp=-36, RK=(0.4, 1, 0.3), RH=(0.18, 0.14, 1.18), RE=(0.8, -0.5, -0.5), LH=(-0.86, 0.23, 0.92), LE=(-0.6, -0.7, -0.4), Ro=0.4, Lo=0.6)),
        (12.8, P(spin=-304, fore=0.16, z=0.06, pel=(-0.03, 0, 0.86), py=0, cy=0, pp=4, cp=2, pr=-34, cr=-10, RF=(0.66, -0.30, 1.02), LF=(-0.03, 0.04, 0.02), Rt=-70, Lt=0, Rp=10, Lp=-26, RK=(0.5, 1, 0.2), RH=(0.28, 0.10, 1.15), RE=(0.8, -0.5, -0.5), LH=(-0.74, 0.30, 0.95), LE=(-0.7, -0.6, -0.4), Ro=0.4, Lo=0.6)),
        (16.0, P(spin=-346, fore=0.10, z=0.0, pel=(0, 0, 0.76), py=-10, cy=-2, pp=10, cp=10, pr=-16, cr=-2, RF=(0.36, -0.36, 0.40), LF=(-0.06, 0.12, 0), Rt=-60, Lt=0, Rp=-10, RK=(0.5, 1, 0.1), RH=(0.38, 0.14, 1.04), RE=(0.8, -0.6, -0.4), LH=(-0.52, 0.36, 1.01), LE=(-0.8, -0.5, -0.5), Ro=0.5, Lo=0.7)),
        (19.5, P(spin=-360, fore=0.03, pel=(0.02, -0.03, 0.62), py=-32, cy=-10, pp=12, cp=16, pr=-4, cr=2, RF=(0.22, -0.42, 0.0), LF=(-0.11, 0.26, 0), Rt=-56, Lt=-4, RH=(0.42, 0.10, 0.86), RE=(0.8, -0.7, -0.2), LH=(-0.38, 0.40, 0.98), LE=(-0.8, -0.3, -0.5), Ro=0.7, Lo=0.9)),
        (25, P(spin=-360, pel=(0.02, -0.06, 0.60), py=-42, cy=-14, pp=11, cp=16, pr=-4, cr=4, RF=(0.20, -0.40, 0), LF=(-0.12, 0.31, 0), Rt=-55, Lt=-5, RH=(0.38, 0.10, 0.82), RE=(0.8, -0.8, -0.2), LH=(-0.33, 0.44, 0.96), LE=(-0.8, -0.2, -0.6), Ro=0.7, Lo=0.95)),
        (32, P(spin=-360, pel=(0.02, -0.08, 0.67), py=-44, cy=-13, pp=9, cp=12, pr=-4, cr=5, **FEET, RH=(0.32, 0.14, 0.89), RE=(0.75, -0.9, -0.3), LH=(-0.30, 0.45, 1.01), LE=(-0.8, -0.1, -0.7), Ro=0.65, Lo=0.92)),
    ], start=_J3, cuts=[(5.6, 14.6)], span=6.0)  # fmt: skip
    return M


def _heavies():
    """L R, L L R, R, R R: into the ribs, up with the knee, round with the elbow, and everything into both palms."""
    M = {}
    M["v_body"] = _strike((8, 3, 18), "RH", [
        (3.4, P(pel=(-0.10, 0.03, 0.54), py=-42, cy=-24, pp=10, cp=10, pr=-6, cr=-16, RF=(0.21, -0.38, 0), LF=(-0.13, 0.46, 0), Rt=-46, Lt=0, RH=(0.26, -0.08, 0.76), RE=(0.6, -1, 0), LH=(-0.42, 0.56, 1.04), LE=(-0.9, -0.1, -0.5), Ro=0.1, Lo=0.3)),
        (6.2, P(pel=(-0.14, 0.13, 0.55), py=-6, cy=2, pp=10, cp=12, pr=-6, cr=-16, RF=tiptoe(0.22, -0.34, -24), LF=(-0.13, 0.42, 0), Rt=-24, Lt=4, Rp=-24, RH=(0.16, 0.36, 0.80), RE=(0.7, -0.6, -0.6), LH=(-0.58, 0.32, 1.08), LE=(-0.8, -0.6, -0.5), Ro=0, Lo=0.45)),
        (8.2, P(pel=(-0.13, 0.22, 0.61), py=24, cy=30, pp=10, cp=12, pr=-6, cr=-14, RF=tiptoe(0.22, -0.28, -40), LF=(-0.13, 0.40, 0), Rt=-10, Lt=10, Rp=-40, RH=(0.01, 0.78, 1.08), RE=(0.8, -0.2, -0.7), LH=(-0.60, 0.12, 1.10), LE=(-0.6, -0.9, -0.4), Ro=0, Lo=0.6)),
        (12.0, P(pel=(-0.12, 0.25, 0.65), py=32, cy=34, pp=8, cp=11, pr=-6, cr=-14, RF=tiptoe(0.22, -0.26, -44), LF=(-0.13, 0.39, 0), Rt=-6, Lt=12, Rp=-44, RH=(-0.03, 0.78, 1.17), RE=(0.8, -0.2, -0.7), LH=(-0.58, 0.08, 1.11), LE=(-0.6, -0.9, -0.4), Ro=0, Lo=0.6)),
        (15.6, P(pel=(-0.11, 0.23, 0.65), py=30, cy=32, pp=8, cp=11, pr=-6, cr=-12, RF=tiptoe(0.22, -0.27, -42), LF=(-0.13, 0.39, 0), Rt=-8, Lt=12, Rp=-42, RH=(-0.02, 0.74, 1.13), RE=(0.8, -0.2, -0.7), LH=(-0.56, 0.11, 1.10), LE=(-0.6, -0.9, -0.4), Ro=0.1, Lo=0.6)),
        (21.5, P(pel=(-0.04, 0.06, 0.70), py=-8, cy=8, pp=7, cp=10, pr=-5, cr=-3, RF=tiptoe(0.20, -0.34, -20), LF=(-0.12, 0.37, 0), Rt=-34, Lt=2, Rp=-20, RH=(0.16, 0.48, 1.02), RE=(0.8, -0.5, -0.6), LH=(-0.40, 0.32, 1.08), LE=(-0.8, -0.3, -0.7), Ro=0.4, Lo=0.8)),
    ], start=_J1, cuts=[(4.4, 11.5)])  # fmt: skip
    M["v_knee"] = _strike((9, 4, 16), "RK", [
        (1.7, P(pel=(-0.05, 0.14, 0.58), py=24, cy=18, pp=13, cp=16, cr=-2, RF=(0.17, 0.26, 0.05), LF=(-0.14, 0.18, 0.02), Rt=0, Lt=22, Rp=-10, Lp=-14, RH=(0.12, 0.56, 0.94), RE=(0.8, 0.4, -0.5), LH=(-0.46, 0.14, 0.84), LE=(-0.8, -0.8, 0), Ro=0.5, Lo=0.7)),
        (3.4, P(pel=(-0.05, 0.08, 0.50), py=14, cy=8, pp=16, cp=20, RF=tiptoe(0.18, 0.00, -30), LF=(-0.13, 0.22, 0), Rt=-10, Lt=14, Rp=-30, RH=(0.28, 0.08, 0.90), RE=(0.9, -0.3, 0), LH=(-0.44, 0.10, 0.66), LE=(-0.8, -0.8, 0.2), Ro=0.8, Lo=0.8)),
        (6.4, P(pel=(-0.06, 0.16, 0.80), py=24, cy=0, pp=6, cp=2, pr=-6, cr=-8, RF=(0.17, 0.12, 0.30), LF=tiptoe(-0.12, 0.12, -30), Rt=0, Lt=14, Rp=-50, Lp=-30, RK=(0.3, 1, 0.4), RH=(0.32, 0.05, 1.26), RE=(0.9, -0.5, 0), LH=(-0.44, 0.40, 1.20), LE=(-0.9, 0, -0.4), Ro=0.8, Lo=0.8)),
        (9.0, P(z=0.15, pel=(-0.08, 0.24, 0.93), py=34, cy=-14, pp=-6, cp=-8, pr=-10, cr=-14, RF=(0.10, 0.44, 0.62), LF=(-0.13, 0.02, 0.04), Rt=0, Lt=14, Rp=-50, Lp=-66, RK=(0.25, 1, 0.6), RH=(0.42, -0.07, 1.36), RE=(0.7, -0.7, -0.3), LH=(-0.40, 0.26, 1.72), LE=(-0.9, 0.2, 0.1), Ro=0.9, Lo=1.0)),
        (12.6, P(z=0.25, pel=(-0.08, 0.24, 0.93), py=36, cy=-18, pp=-8, cp=-10, pr=-10, cr=-14, RF=(0.10, 0.45, 0.66), LF=(-0.13, -0.08, 0.06), Rt=0, Lt=14, Rp=-54, Lp=-70, RK=(0.25, 1, 0.6), RH=(0.42, -0.10, 1.40), RE=(0.7, -0.7, -0.3), LH=(-0.38, 0.20, 1.80), LE=(-0.9, 0.2, 0.1), Ro=0.9, Lo=1.0)),
        (17.0, P(z=0.12, pel=(-0.04, 0.14, 0.90), py=14, cy=-14, pp=2, cp=2, pr=-6, cr=-6, RF=(0.16, 0.14, 0.36), LF=(-0.12, 0.10, 0.03), Rt=-14, Lt=6, Rp=-44, Lp=-36, RK=(0.3, 1, 0.3), RH=(0.46, -0.02, 1.16), RE=(0.7, -0.8, -0.2), LH=(-0.42, 0.30, 1.52), LE=(-0.9, 0.1, -0.2), Ro=0.8, Lo=0.9)),
        (21.5, P(pel=(0, -0.02, 0.66), py=-22, cy=-12, pp=8, cp=12, RF=(0.18, -0.30, 0.04), LF=(-0.12, 0.28, 0), Rt=-40, Lt=0, Rp=-26, RH=(0.42, 0.06, 0.88), RE=(0.8, -0.8, -0.2), LH=(-0.38, 0.40, 1.14), LE=(-0.9, 0, -0.5), Ro=0.7, Lo=0.9)),
    ], start=_J2, cuts=[(4.6, 12.0)])  # fmt: skip
    near = dict(RF=(0.09, -0.07, 0), LF=(-0.05, 0.06, 0), Rt=-20, Lt=0, Rp=0, Lp=0)
    M["v_heavy"] = _strike((12, 4, 20), "RE", [
        (3.6, P(pel=(-0.02, -0.04, 0.62), py=-12, cy=12, pp=8, cp=12, RF=(0.17, -0.32, 0), LF=(-0.10, 0.26, 0), Rt=-40, Lt=0, RH=(-0.10, 0.42, 1.06), RE=(0.8, 0.4, -0.3), LH=(-0.38, 0.22, 1.02), LE=(-0.8, -0.6, -0.4), Ro=0.1, Lo=0.5)),
        (6.4, P(spin=-70, pel=(0, 0, 0.68), py=-8, cy=-4, pp=6, cp=8, RF=(0.12, -0.14, 0.03), LF=(-0.06, 0.10, 0), Rt=-24, Lt=0, Rp=-10, RH=(0.10, 0.26, 1.18), RE=(1, 0.3, 0.1), LH=(-0.30, 0.26, 1.08), LE=(-0.8, -0.4, -0.5), Ro=0, Lo=0.5)),
        (9.0, P(spin=-164, fore=0.10, pel=(0, 0, 0.74), py=0, cy=-6, pp=4, cp=4, pr=6, cr=4, **near, RH=(0.22, 0.14, 1.24), RE=(1, 0, 0.2), LH=(-0.32, 0.20, 1.10), LE=(-0.8, -0.4, -0.5), Ro=0, Lo=0.5)),
        (12.0, P(spin=-268, fore=0.24, pel=(0.02, 0, 0.75), py=0, cy=-10, pp=9, cp=14, pr=10, cr=8, **near, RH=(0.28, 0.12, 1.24), RE=(1, -0.1, 0.25), LH=(-0.34, 0.16, 1.10), LE=(-0.8, -0.4, -0.5), Ro=0, Lo=0.5)),
        (14.4, P(spin=-318, fore=0.22, pel=(0.02, 0, 0.72), py=0, cy=-14, pp=9, cp=14, pr=8, cr=8, RF=(0.12, -0.14, 0), LF=(-0.06, 0.10, 0), Rt=-30, Lt=0, RH=(0.30, 0.10, 1.20), RE=(1, -0.2, 0.2), LH=(-0.36, 0.18, 1.08), LE=(-0.8, -0.4, -0.5), Ro=0, Lo=0.5)),
        (17.4, P(spin=-350, fore=0.10, pel=(0.02, -0.02, 0.68), py=-18, cy=-16, pp=7, cp=10, pr=2, cr=6, RF=(0.17, -0.28, 0), LF=(-0.10, 0.26, 0), Rt=-46, Lt=-2, RH=(0.34, 0.10, 1.10), RE=(1, -0.5, 0), LH=(-0.34, 0.32, 1.06), LE=(-0.8, -0.3, -0.6), Ro=0.1, Lo=0.6)),
        (20, but(_H1, spin=-360)),
        (27, P(spin=-360, pel=(0.02, -0.07, 0.69), py=-46, cy=-14, pp=7, cp=11, pr=-3, cr=5, RF=(0.18, -0.38, 0), LF=(-0.12, 0.34, 0), Rt=-54, Lt=-6, RH=(0.32, 0.14, 0.97), RE=(0.8, -0.9, -0.3), LH=(-0.31, 0.43, 1.06), LE=(-0.8, -0.2, -0.7), Ro=0.4, Lo=0.8)),
    ], cuts=[(6.6, 15.6)], span=6.0, burns=(0, 16))  # fmt: skip
    palms = dict(RE=(0.8, -0.2, -0.8), LE=(-0.8, -0.2, -0.8), Ro=2.2, Lo=2.2)
    deep = dict(RF=tiptoe(0.22, -0.36, -44), LF=(-0.14, 0.78, 0), Rt=-24, Lt=0, Rp=-44, Lp=0)
    M["v_heavy2"] = _strike((16, 4, 28), "RH", [
        (5.0, P(pel=(0.04, -0.18, 0.58), py=-52, cy=-10, pp=8, cp=6, **{**FEET, "LF": tiptoe(-0.12, 0.28, -16), "Lp": -16}, RH=(0.44, 0.10, 1.26), RE=(0.9, -0.6, -0.3), LH=(-0.24, 0.34, 1.22), LE=(-0.9, 0, -0.5), Ro=1.0, Lo=1.0)),
        (10.0, P(pel=(0.05, -0.24, 0.50), py=-54, cy=-6, pp=12, cp=14, **{**FEET, "LF": tiptoe(-0.12, 0.26, -20), "Lp": -20}, RH=(0.40, -0.04, 0.80), RE=(0.8, -1, -0.1), LH=(-0.13, 0.26, 0.82), LE=(-0.9, -0.4, -0.4), Ro=1.8, Lo=1.8)),
        (13.6, P(pel=(0.02, 0.06, 0.54), py=-26, cy=-6, pp=12, cp=14, RF=tiptoe(0.20, -0.38, -20), LF=(-0.14, 0.60, 0.08), Rt=-40, Lt=0, Rp=-20, Lp=10, RH=(0.25, 0.58, 0.90), LH=(-0.20, 0.66, 0.92), **palms)),
        (16.0, P(pel=(0.0, 0.34, 0.50), py=-2, cy=0, pp=10, cp=12, **deep, RH=(0.14, 0.96, 1.14), LH=(-0.14, 0.96, 1.14), **palms)),
        (20.0, P(pel=(0.0, 0.38, 0.48), py=0, cy=0, pp=11, cp=14, **deep, RH=(0.14, 1.00, 1.14), LH=(-0.14, 1.00, 1.14), **palms)),
        (26.0, P(pel=(0.0, 0.33, 0.50), py=-6, cy=-2, pp=10, cp=13, **deep, RH=(0.18, 0.88, 1.08), LH=(-0.18, 0.90, 1.10), **{**palms, "Ro": 1.8, "Lo": 1.8})),
        (35.0, P(pel=(0.01, 0.12, 0.62), py=-26, cy=-8, pp=8, cp=11, RF=tiptoe(0.20, -0.38, -24), LF=(-0.13, 0.52, 0.03), Rt=-40, Lt=-3, Rp=-24, RH=(0.28, 0.48, 0.98), RE=(0.8, -0.6, -0.6), LH=(-0.26, 0.64, 1.06), LE=(-0.8, -0.2, -0.8), Ro=1.1, Lo=1.2)),
        (42.0, P(pel=(0.02, -0.04, 0.71), py=-40, cy=-12, pp=7, cp=10, pr=-3, cr=4, RF=(0.18, -0.38, 0), LF=(-0.12, 0.38, 0), Rt=-52, Lt=-5, RH=(0.29, 0.22, 0.96), RE=(0.7, -0.85, -0.45), LH=(-0.29, 0.49, 1.07), LE=(-0.8, -0.1, -0.8), Ro=0.75, Lo=0.95)),
    ], start=_H1, both=True, cuts=[(12.6, 17.0)], rings=[(16.0, (0, 1.08, 1.22))])  # fmt: skip
    return M


# ---- in the air: out of the jump, and at the end both legs reach for the floor again, which may come at any moment
_FLOAT, _FALL = (through(JUMP["keys"], t) for t in (18, 37))
LEG = 0.85  # metres from hip to ankle, in rig.py
_BLOWS = dict(wind=(0, -0.35, 0.35))
_A1 = P(  # the end of air L: wound up to the right behind the left fist, the right one waiting far back
    fore=0.05, pel=(0.02, 0.03, 0.92), py=-50, cy=-24, pp=8, cp=10, tip=7, RF=(0.15, -0.30, 0.34), LF=(-0.10, 0.26, 0.38), Rt=-40, Lt=-14, Rp=-52, Lp=-22, LK=(0.05, 1, 0.1), **_BLOWS,
    RH=(0.42, -0.26, 1.16), RE=(0.6, -0.9, 0), LH=(-0.02, 0.50, 1.24), LE=(-0.9, 0.2, -0.5), Ro=0.1, Lo=0.15,
)  # fmt: skip


def _swing(m, leg, seen=False):
    """Swings the right leg of a kick round its own hip, wherever the hips go. `leg`: (tick, way, reach, point): the way the
    leg points (to her right, ahead, up), 1 is straight, and how far the toes are stretched, 0 to 1. The knee bends the
    way a knee can and the toes follow it. `seen`: the ways are those seen from the arena while she spins."""
    ticks = [k[0] for k in leg]
    lines = [(t, dict(way=nz(v(*way)), reach=reach, point=point)) for t, way, reach, point in leg]
    keys = [k for k in m["keys"] if k[0] < ticks[0] or k[0] > ticks[-1]]
    turn, tilt = (through(m["keys"], ticks[0])[k] for k in ("Rt", "Rp"))
    for t in np.arange(ticks[0], ticks[-1] + 0.01, 0.5):
        q = through(lines, float(t))
        pose = at(m, float(t))
        J, way = body(pose), nz(np.array(q["way"]))
        if seen:
            way = rotv((0, 0, 1), -np.radians(pose["spin"])) @ way
        foot = J["RP"] + way * q["reach"] * LEG - v(0, 0, 0.09)
        bends = nz(np.cross(J["Rp"] @ v(1, 0, 0), way))
        toes = nz(bends * (1 - q["point"]) + way * q["point"])
        straight = np.degrees([np.arctan2(-toes[0], toes[1]), np.arcsin(toes[2])])
        both = [straight, (straight[0] + 180, 180 - straight[1])]  # two ways to say the same: the one closer to before
        both = [((a - turn + 180) % 360 - 180 + turn, (b - tilt + 180) % 360 - 180 + tilt) for a, b in both]
        turn, tilt = min(both, key=lambda x: abs(x[0] - turn) + abs(x[1] - tilt))
        keys.append((float(t), but(through(m["keys"], float(t)), RF=tuple(map(float, foot)), RK=tuple(map(float, bends)), Rt=float(turn), Rp=float(tilt))))
    return {**m, "keys": sorted(keys, key=lambda k: k[0])}


def _air_strikes():
    """Air L: knees up, the left fist comes round from outside. Air L L: the other way with the whole body behind it. Air R:
    the right leg waits low on her right, then the whole body swings it flat across through the enemy, like a bat."""
    M = {}
    knees = dict(RF=(0.14, -0.06, 0.52), LF=(-0.12, 0.26, 0.54), Rt=-22, Lt=-6, Rp=-40, Lp=-26)
    M["v_air1"] = _strike((6, 4, 14), "LH", [
        (2.2, P(fore=0.02, pel=(-0.01, 0.0, 0.92), py=-8, cy=8, pp=4, cp=4, tip=-3, **knees, **_BLOWS, RH=(0.32, 0.20, 1.18), RE=(0.8, -0.6, -0.4), LH=(-0.52, 0.10, 1.32), LE=(-0.8, -0.7, 0.1), Ro=0.3, Lo=0.1)),
        (4.2, P(fore=0.08, pel=(0.0, 0.04, 0.92), py=-24, cy=-2, pp=8, cp=8, tip=4, **knees, **_BLOWS, RH=(0.38, 0.06, 1.12), RE=(0.7, -0.8, -0.3), LH=(-0.44, 0.52, 1.40), LE=(-1, -0.2, 0.2), Ro=0.2, Lo=0)),
        (6.0, P(fore=0.13, pel=(0.02, 0.08, 0.92), py=-42, cy=-14, pp=10, cp=12, tip=8, **knees, **_BLOWS, RH=(0.42, -0.08, 1.08), RE=(0.6, -1, -0.2), LH=(-0.13, 0.75, 1.45), LE=(-1, 0.1, 0.1), Ro=0.15, Lo=0)),
        (8.0, P(fore=0.14, pel=(0.03, 0.09, 0.92), py=-56, cy=-23, pp=10, cp=13, tip=10, **knees, **_BLOWS, RH=(0.42, -0.18, 1.08), RE=(0.6, -1, -0.1), LH=(0.02, 0.74, 1.44), LE=(-1, 0.3, 0), Ro=0.1, Lo=0)),
        (11.0, P(fore=0.12, pel=(0.03, 0.08, 0.92), py=-61, cy=-28, pp=9, cp=12, tip=10, **{**knees, "RF": (0.15, -0.16, 0.46)}, **_BLOWS, RH=(0.42, -0.25, 1.12), RE=(0.6, -1, 0), LH=(0.08, 0.64, 1.36), LE=(-0.9, 0.3, -0.2), Ro=0.1, Lo=0)),
        (18, _A1),
        (21, but(_A1, fore=0.02, pel=(0.01, 0.01, 0.93), py=-44, cy=-15, pp=6, cp=8, tip=3, RF=(0.16, -0.26, 0.16), LF=(-0.12, 0.22, 0.18), Rt=-40, Lt=-7, Rp=-36, Lp=-20, RH=(0.46, -0.11, 1.15), RE=(0.7, -0.8, 0), LH=(-0.24, 0.44, 1.29), LE=(-0.9, 0, -0.5), Ro=0.4, Lo=0.35)),
    ], start=_FLOAT, cuts=[(2.8, 8.6)], span=5.0, bare=0.12, last={**_FALL, "Lo": 0.55})  # fmt: skip
    M["v_air2"] = _strike((6, 4, 14), "RH", [
        (2.2, P(fore=0.06, pel=(0.02, 0.03, 0.92), py=-38, cy=-28, pp=6, cp=6, tip=6, RF=(0.15, -0.14, 0.44), LF=(-0.11, 0.22, 0.44), Rt=-28, Lt=-6, Rp=-46, Lp=-26, LK=(-0.05, 1, 0.2), **_BLOWS, RH=(0.54, -0.10, 1.40), RE=(0.8, -0.8, 0.1), LH=(-0.12, 0.52, 1.24), LE=(-0.9, 0.1, -0.5), Ro=0, Lo=0.25)),
        (4.2, P(fore=0.10, pel=(0.0, 0.06, 0.92), py=-12, cy=-14, pp=8, cp=8, tip=-1, RF=(0.17, -0.18, 0.42), LF=(-0.13, 0.24, 0.50), Rt=-14, Lt=4, Rp=-54, Lp=-24, LK=(-0.2, 1, 0.3), **_BLOWS, RH=(0.52, 0.38, 1.50), RE=(1, -0.3, 0.2), LH=(-0.32, 0.38, 1.18), LE=(-0.8, -0.3, -0.5), Ro=0, Lo=0.35)),
        (6.0, P(fore=0.14, pel=(-0.02, 0.09, 0.92), py=18, cy=8, pp=10, cp=13, tip=-10, RF=(0.19, -0.32, 0.38), LF=(-0.13, 0.26, 0.53), Rt=0, Lt=12, Rp=-62, Lp=-22, LK=(-0.3, 1, 0.4), **_BLOWS, RH=(0.15, 0.75, 1.47), RE=(1, 0.1, 0.2), LH=(-0.46, 0.14, 1.12), LE=(-0.8, -0.7, -0.3), Ro=0, Lo=0.45)),
        (8.0, P(fore=0.15, pel=(-0.03, 0.10, 0.92), py=40, cy=22, pp=10, cp=15, tip=-16, RF=(0.20, -0.44, 0.34), LF=(-0.13, 0.26, 0.55), Rt=6, Lt=18, Rp=-66, Lp=-22, LK=(-0.35, 1, 0.4), **_BLOWS, RH=(-0.04, 0.74, 1.36), RE=(1, 0.3, 0.1), LH=(-0.52, -0.02, 1.10), LE=(-0.7, -0.9, -0.1), Ro=0, Lo=0.5)),
        (11.0, P(fore=0.12, pel=(-0.03, 0.08, 0.92), py=50, cy=30, pp=10, cp=15, tip=-18, RF=(0.20, -0.47, 0.32), LF=(-0.13, 0.25, 0.53), Rt=8, Lt=20, Rp=-66, Lp=-24, LK=(-0.35, 1, 0.4), **_BLOWS, RH=(-0.18, 0.62, 1.22), RE=(1, 0.4, -0.1), LH=(-0.52, -0.10, 1.12), LE=(-0.7, -0.9, 0), Ro=0, Lo=0.5)),
        (14.5, P(fore=0.07, pel=(-0.02, 0.05, 0.92), py=36, cy=20, pp=8, cp=12, tip=-12, RF=(0.19, -0.42, 0.26), LF=(-0.13, 0.23, 0.40), Rt=0, Lt=14, Rp=-58, Lp=-22, LK=(-0.3, 1, 0.3), **_BLOWS, RH=(-0.04, 0.56, 1.18), RE=(1, 0.2, -0.3), LH=(-0.51, -0.02, 1.14), LE=(-0.8, -0.8, -0.1), Ro=0.1, Lo=0.6)),
        (19.0, P(fore=0.02, pel=(0.0, 0.01, 0.93), py=-2, cy=4, pp=6, cp=9, tip=-4, RF=(0.17, -0.30, 0.10), LF=(-0.12, 0.23, 0.14), Rt=-24, Lt=2, Rp=-38, Lp=-20, **_BLOWS, RH=(0.28, 0.36, 1.16), RE=(0.9, -0.3, -0.4), LH=(-0.46, 0.20, 1.20), LE=(-0.9, -0.4, -0.3), Ro=0.3, Lo=0.7)),
    ], start=_A1, cuts=[(2.8, 8.6)], span=5.0, bare=0.12, last={**_FALL, "Ro": 0.55})  # fmt: skip

    # the leg waits low behind her while hips and shoulders wind up, then all of her swings it flat across through them:
    # hips first, shoulders falling back the other way, and the leg carries her round
    cut = [
        (5.6, P(drape=0, z=0.05, pel=(-0.02, -0.04, 0.93), py=-54, cy=-32, pp=14, cp=18, pr=6, cr=6, tip=-7, LF=(-0.12, 0.12, 0.40), Lt=-30, Lp=-30, LK=(-0.2, 1, 0.2), **_BLOWS, RH=(0.5, -0.28, 1.14), RE=(0.8, -0.8, 0), LH=(-0.02, 0.58, 1.3), LE=(-1, 0, -0.2), Ro=0.2, Lo=0.5)),
        (7.4, P(drape=0, z=0.06, pel=(0.0, 0.06, 0.94), py=-20, cy=-26, pp=-4, cp=0, pr=0, cr=0, tip=0, LF=(-0.12, -0.02, 0.36), Lt=-4, Lp=-44, LK=(-0.2, 1, 0.1), **_BLOWS, RH=(0.56, -0.28, 1.16), RE=(0.8, -0.8, 0), LH=(-0.24, 0.34, 1.3), LE=(-1, -0.2, 0), Ro=0.2, Lo=0.5)),
        (9.0, P(drape=0, z=0.05, pel=(0.02, 0.12, 0.94), py=20, cy=-14, pp=-22, cp=-16, pr=-6, cr=-6, tip=9, LF=(-0.08, -0.22, 0.32), Lt=30, Lp=-56, LK=(-0.4, 1, 0.1), **_BLOWS, RH=(0.64, -0.32, 1.08), RE=(0.8, -0.8, 0), LH=(-0.18, -0.04, 1.1), LE=(-1, -0.4, 0), Ro=0.1, Lo=0.3)),
        (10.4, P(drape=0, z=0.02, pel=(0.03, 0.12, 0.93), py=54, cy=0, pp=-26, cp=-20, pr=-8, cr=-4, tip=13, LF=(0.02, -0.30, 0.34), Lt=54, Lp=-60, LK=(-0.7, 1, 0.1), **_BLOWS, RH=(0.68, -0.18, 1.06), RE=(0.8, -0.8, 0), LH=(-0.08, -0.34, 1.1), LE=(-1, -0.6, 0), Ro=0.2, Lo=0.3)),
        (12.6, P(drape=0, z=-0.06, pel=(0.03, 0.08, 0.92), py=88, cy=14, pp=-18, cp=-12, pr=-6, cr=-2, tip=10, LF=(0.10, -0.26, 0.36), Lt=70, Lp=-60, LK=(-0.9, 1, 0.1), **_BLOWS, RH=(0.6, 0.02, 1.04), RE=(0.8, -0.8, 0), LH=(-0.12, -0.44, 1.14), LE=(-0.8, -1, 0), Ro=0.3, Lo=0.4)),
        (18.0, P(drape=0, z=-0.05, pel=(-0.01, 0.02, 0.91), py=58, cy=10, pp=8, cp=10, pr=-3, tip=1, RF=(-0.24, 0.34, 0.24), LF=(0.0, -0.24, 0.32), Rt=50, Lt=44, Rp=-10, Lp=-50, RK=(-0.5, 1, 0.3), LK=(-0.6, 1, 0.1), **_BLOWS, RH=(0.36, 0.14, 1.04), RE=(0.9, -0.5, 0.1), LH=(-0.56, -0.06, 1.08), LE=(-0.8, -0.8, 0), Ro=0.6, Lo=0.6)),
        (24.5, P(pel=(-0.01, 0.0, 0.92), py=-4, cy=-3, pp=12, cp=14, RF=(0.12, 0.04, 0.16), LF=(-0.11, 0.06, 0.18), Rt=-8, Lt=10, Rp=-20, Lp=-28, **_BLOWS, RH=(0.48, -0.02, 1.10), RE=(0.8, -0.6, 0.1), LH=(-0.47, 0.24, 1.16), LE=(-0.9, -0.4, -0.3), Ro=0.8, Lo=0.8)),
    ]  # fmt: skip
    leg = [(3.0, (0.3, -0.28, -0.91), 0.78, 0.7), (4.6, (0.52, -0.52, -0.7), 0.84, 0.8), (5.7, (0.78, -0.44, -0.5), 0.9, 0.8), (6.9, (0.95, 0.26, -0.22), 0.96, 0.7), (7.8, (0.56, 0.84, -0.04), 0.97, 0.6), (9.0, (-0.42, 0.92, 0), 0.97, 0.5)]
    leg += [(10.0, (-0.78, 0.64, 0.02), 0.97, 0.5), (11.0, (-0.97, 0.28, 0), 0.97, 0.5), (12.4, (-1, -0.06, -0.12), 0.95, 0.5), (14.2, (-0.92, -0.08, -0.42), 0.88, 0.5)]
    M["v_axe"] = _swing(_strike((9, 4, 18), "RA", [
        (2.8, P(z=0.02, pel=(-0.01, -0.02, 0.91), py=-46, cy=-22, pp=14, cp=12, tip=-3, RF=(0.22, -0.28, 0.34), LF=(-0.12, 0.16, 0.36), Rt=-40, Lt=-20, Rp=-50, Lp=-34, RK=(0.3, 1, 0), LK=(-0.1, 1, 0.1), **_BLOWS, RH=(0.42, -0.10, 1.20), RE=(0.8, -0.8, 0), LH=(-0.24, 0.52, 1.32), LE=(-1, -0.1, -0.2), Ro=0.3, Lo=0.7)),
        *cut,
    ], start=_FLOAT, cuts=[(6.2, 13.0)], span=6.0, broad=0.35, last=_FALL), leg)  # fmt: skip
    M["v_axe_a"] = _swing(_strike((9, 4, 18), "RA", [
        (2.8, P(z=0.02, pel=(-0.01, -0.01, 0.91), py=-52, cy=-24, pp=14, cp=12, tip=-3, RF=(0.22, -0.30, 0.34), LF=(-0.12, 0.18, 0.36), Rt=-44, Lt=-20, Rp=-50, Lp=-34, RK=(0.3, 1, 0), LK=(-0.1, 1, 0.1), **_BLOWS, RH=(0.42, -0.14, 1.20), RE=(0.8, -0.8, 0), LH=(-0.20, 0.52, 1.30), LE=(-1, 0, -0.3), Ro=0.2, Lo=0.4)),
        *cut,
    ], start=_A1, cuts=[(6.2, 13.0)], span=6.0, broad=0.35, last=_FALL), leg)  # fmt: skip
    return M


# ---- hold R: she draws the palm back, the longer the further, and at full charge leaps in behind it
CHARGE_TICKS = 30  # until it is full, as `charge_ticks` in assets/robots/vex.ron
REACH_SPEED = (8.0, 3.0, 2 * 22.0)  # metres a second before the hit and during it, and how fast she brakes: also from there
_wide = dict(RF=(0.23, -0.36, 0), LF=(-0.18, 0.32, 0), Rt=-56, Lt=-8, Rp=0, Lp=0)  # legs apart, seen beside the silk
_C0 = P(pel=(0.02, -0.08, 0.70), py=-50, cy=-14, pp=7, cp=9, pr=-3, cr=4, **_wide, RH=(0.47, -0.08, 1.02), RE=(0.7, -0.8, -0.5), LH=(-0.27, 0.50, 1.18), LE=(-0.8, -0.1, -0.7), Ro=1.0, Lo=0.95)  # fmt: skip
_C1 = P(pel=(0.03, -0.16, 0.62), py=-62, cy=-24, pp=9, cp=10, pr=-4, cr=6, **_wide, RH=(0.53, -0.36, 1.14), RE=(0.6, -0.5, -0.9), LH=(-0.21, 0.56, 1.26), LE=(-0.8, 0, -0.7), Ro=1.7, Lo=1.0)  # fmt: skip


def charge(t):
    """Holding R, t ticks long: the open palm goes back and out to her right, where you see it, and she coils up behind it."""
    k = float(np.clip(t / CHARGE_TICKS, 0, 1))
    return through([(0, _C0), (1, _C1)], 1 - (1 - k) ** 1.6)


def _travelled(t, n):
    """How far the lunge has carried her when the pose at tick t shows, if nobody is in the way: the first pose shows on
    the tick after the press, and she has moved by then."""
    t += 1
    fast, slow, brakes = REACH_SPEED
    way = fast * min(t, n[0]) + slow * np.clip(t - n[0], 0, n[1])
    over = np.clip(t - n[0] - n[1], 0, 60 * slow / brakes)
    return float(way + slow * over - brakes * over**2 / 120) / 60


def _reach():
    """Off the left foot, a long flat leap in which the right side comes through, and the right foot stamps down just as
    the palm arrives. Whichever foot is down stays on its spot of the arena (`planted`)."""
    n = (14, 4, 26)
    out = dict(RE=(0.8, -0.2, -0.7), Ro=2.2)
    keys = [
        (2.5, P(pel=(0.02, 0.00, 0.58), py=-54, cy=-28, pp=14, cp=12, RF=tiptoe(0.21, -0.62, -44), LF=(-0.16, 0.02, 0), Rt=-40, Lt=-6, Rp=-44, RH=(0.52, -0.34, 1.10), RE=(0.6, -0.5, -0.8), LH=(-0.20, 0.58, 1.24), LE=(-0.8, 0, -0.7), Ro=1.8, Lo=1.0)),
        (5.5, P(z=0.01, pel=(0.01, 0.06, 0.72), py=-30, cy=-26, pp=18, cp=10, RF=(0.17, -0.22, 0.34), LF=tiptoe(-0.14, -0.38, -46), Rt=-14, Lt=0, Rp=-46, Lp=-46, RH=(0.51, -0.18, 1.16), RE=(0.7, -0.6, -0.7), LH=(-0.26, 0.56, 1.30), LE=(-0.8, 0, -0.7), Ro=1.9, Lo=1.0, wind=(0, -0.9, 0.1))),
        (9.0, P(z=0.09, pel=(0, 0.07, 0.80), py=8, cy=-14, pp=20, cp=8, RF=(0.14, 0.44, 0.36), LF=(-0.13, -0.54, 0.22), Rt=0, Lt=8, Rp=-4, Lp=-58, RH=(0.46, 0.12, 1.24), RE=(0.85, -0.6, -0.5), LH=(-0.36, 0.44, 1.26), LE=(-0.8, -0.3, -0.6), Ro=2.0, Lo=0.9, wind=(0, -1.1, 0.1))),
        (12.0, P(z=0.05, pel=(0, 0.14, 0.70), py=36, cy=6, pp=19, cp=12, RF=(0.14, 0.80, 0.15), LF=(-0.14, -0.56, 0.16), Rt=2, Lt=20, Rp=10, Lp=-60, RH=(0.32, 0.72, 1.30), LH=(-0.43, 0.24, 1.16), LE=(-0.8, -0.6, -0.4), Lo=0.7, **{**out, "RE": (0.8, -0.4, -0.55)}, wind=(0, -1.1, 0.1))),
        (14.0, P(pel=(0, 0.32, 0.55), py=60, cy=20, pp=17, cp=13, RF=(0.14, 0.80, 0), LF=(-0.15, -0.46, 0.09), Rt=4, Lt=30, Lp=-58, RH=(0.15, 1.34, 1.36), LH=(-0.46, 0.04, 1.06), LE=(-0.7, -0.8, -0.3), Lo=0.6, **out, wind=(0, -0.8, 0.1))),
        (16.0, P(pel=(0, 0.36, 0.50), py=65, cy=22, pp=17, cp=14, RF=(0.14, 0.70, 0), LF=(-0.15, -0.40, 0.07), Rt=4, Lt=32, Lp=-54, RH=(0.14, 1.37, 1.35), LH=(-0.47, 0.00, 1.03), LE=(-0.7, -0.8, -0.3), Lo=0.6, **out)),
        (19.0, P(pel=(0, 0.30, 0.49), py=64, cy=21, pp=17, cp=15, RF=(0.14, 0.60, 0), LF=tiptoe(-0.15, -0.30, -44), Rt=4, Lt=32, Lp=-44, RH=(0.14, 1.31, 1.33), LH=(-0.47, 0.00, 1.02), LE=(-0.7, -0.8, -0.3), Lo=0.6, **out)),
        (25.0, P(pel=(0, 0.24, 0.53), py=56, cy=18, pp=15, cp=14, RF=(0.14, 0.52, 0), LF=tiptoe(-0.15, -0.38, -44), Rt=2, Lt=30, Lp=-44, RH=(0.17, 1.09, 1.26), LH=(-0.45, 0.06, 1.02), LE=(-0.7, -0.8, -0.3), **{**out, "Ro": 1.8}, Lo=0.65)),
        (28.5, P(pel=(0, 0.16, 0.62), py=34, cy=8, pp=12, cp=12, RF=(0.15, 0.52, 0), LF=(-0.15, 0.02, 0.10), Rt=-4, Lt=14, Lp=-22, RH=(0.26, 0.74, 1.18), RE=(0.8, -0.4, -0.6), LH=(-0.41, 0.18, 1.04), LE=(-0.8, -0.6, -0.4), Ro=1.4, Lo=0.75)),
        (32.0, P(pel=(0.01, 0.07, 0.68), py=6, cy=-2, pp=10, cp=11, RF=(0.16, 0.50, 0.01), LF=(-0.13, 0.36, 0), Rt=-10, Lt=2, Rp=12, RH=(0.26, 0.45, 1.07), RE=(0.8, -0.6, -0.5), LH=(-0.36, 0.32, 1.06), LE=(-0.8, -0.4, -0.6), Ro=1.1, Lo=0.8)),
        (35.5, P(pel=(0.01, -0.01, 0.71), py=-24, cy=-8, pp=8, cp=10, RF=(0.19, 0.02, 0.10), LF=(-0.12, 0.35, 0), Rt=-32, Lt=-4, Rp=-16, RH=(0.26, 0.28, 0.99), RE=(0.75, -0.8, -0.45), LH=(-0.32, 0.41, 1.07), LE=(-0.8, -0.2, -0.7), Ro=0.85, Lo=0.85)),
        (39.5, P(pel=(0.015, -0.06, 0.73), py=-39, cy=-11, pp=7, cp=10, pr=-3, cr=4, **FEET, RH=(0.275, 0.20, 0.96), RE=(0.7, -0.9, -0.4), LH=(-0.30, 0.45, 1.07), LE=(-0.8, -0.1, -0.8), Ro=0.7, Lo=0.9)),
    ]  # fmt: skip
    planted = [("R", _C1["RF"][1], -3, 1.8), ("L", _C1["LF"][1], -3, 5.8), ("R", 0.80 + _travelled(14, n), 14, 31), ("L", _travelled(19, n) - 0.30, 19, 25)]
    m = _strike(n, "RH", keys, start=_C1, cuts=[(9.5, 16.5)], span=5.0, bare=0.16, rings=[(14.0, (0.15, 1.42, 1.36))], arm=20)
    return {**m, "planted": planted, "travelled": lambda t: _travelled(t, n)}


# where one strike hands over to the next: the tick at which the rules let the string go on
_J1 = P(pel=(0.05, 0.08, 0.69), py=-54, cy=-17, pp=8, cp=11, RF=tiptoe(0.20, -0.44, -26), LF=(-0.11, 0.50, 0), Rt=-50, Lt=-4, Rp=-26, RH=(0.36, -0.03, 1.02), RE=(0.6, -1, -0.2), LH=(-0.26, 0.48, 1.14), LE=(-0.8, 0, -0.8), Ro=0.35, Lo=0.25)  # fmt: skip
_J2 = P(pel=(-0.05, 0.20, 0.70), py=36, cy=32, pp=8, cp=11, cr=-4, RF=(0.15, 0.54, 0), LF=tiptoe(-0.16, 0.12, -22), Rt=12, Lt=30, Lp=-22, RH=(-0.12, 0.44, 1.12), RE=(0.4, 1, -0.3), LH=(-0.41, 0.08, 1.04), LE=(-0.8, -0.8, -0.3), Ro=0.2, Lo=0.6)  # fmt: skip
_J3 = P(drape=0, pel=(-0.08, 0.10, 0.83), py=66, cy=4, pp=12, cp=13, pr=-22, cr=-8, RF=(0.14, 0.54, 0.62), LF=(-0.11, 0.08, 0), Rt=6, Lt=54, Rp=24, RK=(0.5, 1, 0.5), LK=(-0.5, 1, 0.1), RH=(0.12, 0.10, 1.05), RE=(0.9, -0.3, -0.4), LH=(-0.50, 0.02, 1.20), LE=(-0.7, -0.7, -0.4), Ro=0.3, Lo=0.6)  # fmt: skip
_H1 = P(pel=(0.02, -0.05, 0.67), py=-40, cy=-16, pp=7, cp=11, pr=-2, cr=5, RF=(0.18, -0.36, 0), LF=(-0.12, 0.32, 0), Rt=-53, Lt=-5, RH=(0.35, 0.11, 1.00), RE=(0.9, -0.8, -0.2), LH=(-0.32, 0.40, 1.05), LE=(-0.8, -0.3, -0.6), Ro=0.2, Lo=0.7)  # fmt: skip

VEX = {**_light_string(), **_heavies(), "v_reach": _reach(), **_air_strikes()}


def basics():
    """name -> (ticks between two poses, whether it goes round, the poses), as in `states` in bake.py."""
    film = lambda pose, ticks: [(pose(t), t / 60) for t in range(int(ticks) + 1)]
    out = {name: (1, 0, film(lambda t, m=m: at(m, t), sum(m["n"]))) for name, m in (("jump", JUMP), ("land", LAND), ("pursuit", LEAP))}
    out["dodge"], out["dodge_back"] = (1, 0, film(roll, ROLL[-1][0])), (1, 0, film(handspring, HANDSPRING[-1][0]))
    out["idle"] = (4, 1, [(idle(t / IDLE_TICKS), t / IDLE_TICKS) for t in range(0, IDLE_TICKS, 4)])
    out["charging"] = (2, 0, [(charge(t), t / 60) for t in range(0, CHARGE_TICKS + 1, 2)])
    out["run"] = (1, 1, [(run(t / RUN_TICKS), t / RUN_TICKS) for t in range(RUN_TICKS)])  # every tick, or a foot slides as it lifts
    return out
