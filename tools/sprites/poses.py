from rig import *


def two(q):
    sd = nz(q["sw"])
    q["LH"] = tuple(np.array(q["RH"]) - sd * 0.17)
    q["LE"] = q.get("LE", (-0.7, -0.1, -0.8))
    return q


def in_sheath(q):
    """Hands and blade while the sword is in its sheath: the right hand on the grip, the left on the mouth of the sheath."""
    hips = rotv((0, 0, 1), q["py"] * D) @ rotv((1, 0, 0), -q["pp"] * D) @ rotv((0, 1, 0), q["pr"] * D)
    along = nz(hips @ v(*q.get("sheath", SHEATH)))
    mouth = v(*q["pel"]) + hips @ v(*q.get("mouth", MOUTH))
    return dict(RH=tuple(mouth - along * 0.08), sw=tuple(along), LH=tuple(mouth - along * 0.01 + v(-0.03, 0, -0.03)), flat=tuple(hips @ v(1, 0, 0)))


# The whole figure turned, tipped sideways, somersaulted, lifted and moved sideways: see `whole` in rig.py.
UPRIGHT = dict(spin=0, tip=0, flip=0, z=0, side=0, fore=0)
FT = dict(RF=(0.17, -0.34, 0), LF=(-0.12, 0.30, 0), Rt=-42, Lt=-4)
LG = dict(RF=(0.18, -0.44, 0), LF=(-0.12, 0.52, 0), Rt=-46, Lt=0, Rp=0)
S = lambda one=False, **k: (lambda q: q if one else two(q))(
    {
        **dict(
            wind=(0, -0.55, -0.05),
            pel=(0, -0.02, 0.86),
            py=-24,
            pp=8,
            cy=-6,
            cp=6,
            hy=24,
            hp=2,
            RE=(0.8, -0.5, -0.6),
            flat=(1, 0, 0),
            arm=(0.33, 0.31),
            **UPRIGHT,
        ),
        **FT,
        **k,
    }
)
B = lambda **k: {
    **dict(
        wind=(0, -0.45, -0.05),
        shw=0.165,
        hpw=0.095,
        pel=(0, -0.02, 0.86),
        py=-30,
        pp=6,
        cy=-8,
        cp=8,
        hy=32,
        hp=3,
        RH=(0.13, 0.24, 1.22),
        LH=(-0.10, 0.42, 1.30),
        RE=(0.6, -0.3, -1),
        LE=(-0.5, -0.1, -1),
        RF=(0.16, -0.30, 0),
        LF=(-0.12, 0.28, 0),
        Rt=-42,
        Lt=-6,
        Rp=0,
        spin=0,
        z=0,
        RK=(0.25, 1, 0.1),
        blade=0,
    ),
    **k,
}
V_idle = B()


# One running stride, from a foot landing until it lands again.
RUN_TICKS = 32
RUN_SPEED = {"S": 6.0, "V": 6.6}  # m/s, `walk_speed` in assets/robots: at this speed the feet don't slide
ON_FLOOR = 0.28  # part of the stride each foot stands
LANDS = 0.50  # the toe, metres in front of the hips
TOE, HEEL = (0.16, -0.092), (-0.09, -0.092)  # of the sole, seen from the ankle
# In the air: (part of the stride, forward, up, foot pitch). Kicks up behind, then the knee leads.
SWING = [(0.42, -0.50, 0.30, -72), (0.58, -0.16, 0.40, -45), (0.74, 0.26, 0.30, -8), (0.90, 0.46, 0.09, 12)]


def sole(pitch):
    """How high the foot of a leg is set when it stands on the floor at this pitch, and its cosine and sine."""
    c, s = np.cos(pitch * D), np.sin(pitch * D)
    return max(-(y * s + z * c) for y, z in (TOE, HEEL)) - 0.09, c, s


def _planted(u, speed):
    """A foot that stands: the toe stays on one spot while the body moves on, the heel comes up."""
    pitch = np.interp(u / ON_FLOOR, (0, 0.2, 0.5, 1), (8, 0, 0, -42))
    height, c, s = sole(pitch)
    toe = LANDS - speed * RUN_TICKS / 60 * u
    return np.array([toe - (TOE[0] * c - TOE[1] * s), height, pitch])


def stride(u, speed):
    """Forward, up and pitch of one foot at `u` (0 to 1) of its stride."""
    u %= 1
    if u <= ON_FLOOR:
        return _planted(u, speed)
    keys = [(x, _planted(x, speed)) for x in (0, ON_FLOOR / 2, ON_FLOOR)] + [(x, np.array(p, float)) for x, *p in SWING]
    keys = [(x - 1, p) for x, p in keys] + keys + [(x + 1, p) for x, p in keys]
    i = next(i for i, (x, _) in enumerate(keys) if x > u)
    (xa, a), (x0, p0), (x1, p1), (xb, b) = keys[i - 2 : i + 2]
    h, t = x1 - x0, (u - x0) / (x1 - x0)
    into, out = (p1 - a) / (x1 - xa) * h, (b - p0) / (xb - x0) * h
    return p0 + t * into + t * t * (3 * (p1 - p0) - 2 * into - out) + t**3 * (into + out - 2 * (p1 - p0))


def run(k, who):
    # The right foot lands at k = 0. `ahead` is 1 when the right leg is in front, -1 for the left.
    ahead = np.cos(2 * np.pi * (k + 0.05))
    standing = np.cos(2 * np.pi * (k - ON_FLOOR / 2))
    q = dict(
        pel=(0.012 * standing, 0.02, 0.865 - 0.035 * np.cos(4 * np.pi * (k - ON_FLOOR / 2))),
        pp=14,
        cp=10,
        pr=-4 * standing,
        cr=5 * standing,
        py=10 * ahead,
        cy=-22 * ahead,
        hy=5 * ahead,
        hp=4,
        Rt=0,
        Lt=0,
    )
    for s, side, u in (("R", 1, k), ("L", -1, k + 0.5)):
        y, z, pitch = stride(u, RUN_SPEED[who])
        q[s + "F"] = (0.075 * side, y, z)
        q[s + "p"] = pitch
        q[s + "K"] = (0.1 * side, 1, 0.2)
    swing = {s: (8 + 52 * way) * D for s, way in (("R", -ahead), ("L", ahead))}
    fist = {s: (0.20 + 0.45 * np.sin(a), 1.30 - 0.45 * np.cos(a)) for s, a in swing.items()}
    if who == "S":  # the sword trails low behind him, the free arm pumps
        return S(
            True,
            **{
                **q,
                "RH": (0.34, -0.04 - 0.12 * ahead, 0.90),
                "RE": (0.45, -1, -0.1),
                "sw": (0.24, -0.94, -0.20 + 0.05 * ahead),
                "LH": (-0.25 + 0.08 * ahead, *fist["L"]),
                "LE": (-0.25, -1, -0.35),
                # the coat lifts and parts, or it would hide the legs from behind
                "wind": (0, -1.0, 0.20),
                "tail": 0.56,
                "part": 0.36,
            }
        )
    return B(
        **{
            **q,
            "RH": (0.21 + 0.07 * ahead, *fist["R"]),
            "LH": (-0.21 + 0.07 * ahead, *fist["L"]),
            "RE": (0.3, -1, -0.4),
            "LE": (-0.3, -1, -0.4),
            "wind": (0, -0.9, 0),
        }
    )


MV = {  # Vex; Striker's are in striker_moves.py
    "v_jab": dict(
        k="vex",
        n=(5, 3, 14),
        hit="LH",
        w=B(pel=(0, -0.05, 0.85), LH=(-0.13, 0.28, 1.28)),
        m=B(pel=(0, 0.03, 0.85), py=-36, cy=-14, hy=44, LH=(-0.10, 0.54, 1.34)),
        c=B(
            pel=(0, 0.10, 0.84),
            py=-44,
            cy=-24,
            cp=10,
            hy=62,
            LH=(-0.02, 0.84, 1.38),
            RH=(0.12, 0.16, 1.30),
            LF=(-0.12, 0.42, 0),
        ),
        f=B(pel=(0, 0.08, 0.84), py=-38, cy=-14, hy=48, LH=(-0.08, 0.60, 1.34), LF=(-0.12, 0.42, 0)),
    ),
    "v_elbow": dict(
        k="vex",
        n=(6, 3, 16),
        hit="RE",
        w=B(pel=(0, -0.06, 0.84), py=-44, cy=-26, hy=62, RH=(0.30, -0.02, 1.22)),
        m=B(
            pel=(0, 0.10, 0.84),
            py=-6,
            cy=4,
            hy=4,
            RH=(0.10, 0.24, 1.36),
            RE=(0.8, 0.5, 0.3),
            RF=(0.14, 0.10, 0.08),
            LF=(-0.13, 0.10, 0),
        ),
        c=B(
            pel=(0, 0.26, 0.80),
            py=40,
            cy=30,
            cp=10,
            hy=-62,
            RH=(-0.10, 0.42, 1.38),
            RE=(0.35, 1, 0.12),
            LH=(-0.26, 0.20, 1.18),
            RF=(0.13, 0.58, 0),
            LF=(-0.15, -0.20, 0),
            Rt=0,
            Lt=40,
        ),
        f=B(
            pel=(0, 0.24, 0.81),
            py=34,
            cy=24,
            cp=10,
            hy=-52,
            RH=(-0.08, 0.42, 1.34),
            RE=(0.4, 1, 0.05),
            LH=(-0.24, 0.24, 1.20),
            RF=(0.13, 0.58, 0),
            LF=(-0.15, -0.20, 0),
            Rt=0,
            Lt=40,
        ),
    ),
    "v_kick": dict(
        k="vex",
        n=(9, 4, 20),
        hit="RA",
        w=B(
            pel=(0, 0.0, 0.90),
            py=-6,
            pp=-4,
            cy=-6,
            cp=2,
            hy=10,
            RF=(0.09, 0.30, 0.52),
            Rp=10,
            RK=(0.1, 1, 0.9),
            LF=(-0.10, 0.08, 0),
            RH=(0.20, 0.20, 1.20),
            LH=(-0.18, 0.34, 1.28),
        ),
        m=B(
            pel=(0, 0.03, 0.91),
            py=4,
            pp=-10,
            cp=-4,
            hy=-4,
            RF=(0.07, 0.60, 0.72),
            Rp=40,
            RK=(0.1, 1, 0.9),
            LF=(-0.10, 0.06, 0),
            RH=(0.26, 0.02, 1.14),
            LH=(-0.20, 0.28, 1.28),
        ),
        c=B(
            pel=(0, 0.08, 0.91),
            py=16,
            pp=-16,
            cy=-8,
            cp=-14,
            hy=-6,
            RF=(0.04, 0.96, 0.98),
            Rp=62,
            RK=(0.1, 1, 0.9),
            LF=(-0.10, 0.02, 0),
            Lt=30,
            RH=(0.34, -0.14, 1.10),
            LH=(-0.22, 0.22, 1.26),
        ),
        f=B(
            pel=(0, 0.06, 0.90),
            py=6,
            pp=-8,
            cp=-4,
            hy=-4,
            RF=(0.07, 0.52, 0.60),
            Rp=30,
            RK=(0.1, 1, 0.9),
            LF=(-0.10, 0.04, 0),
            RH=(0.26, 0.06, 1.16),
            LH=(-0.18, 0.30, 1.28),
        ),
    ),
    "v_knee": dict(
        k="vex",
        n=(9, 4, 16),
        hit="RK",
        w=B(
            pel=(0, -0.02, 0.70), py=-20, pp=16, cp=16, hy=22, RH=(0.26, -0.02, 0.92), LH=(-0.18, 0.36, 1.10)
        ),
        m=B(
            pel=(0, 0.06, 0.86),
            py=-4,
            pp=4,
            hy=4,
            RF=(0.10, -0.06, 0.30),
            Rp=-30,
            RK=(0.1, 1, 0.5),
            RH=(0.24, 0.10, 1.10),
            LH=(-0.12, 0.42, 1.40),
            z=0.06,
        ),
        c=B(
            pel=(0, 0.18, 0.98),
            py=10,
            pp=-6,
            cy=-10,
            cp=-6,
            hy=-4,
            RF=(0.08, 0.24, 0.62),
            Rp=-35,
            RK=(0.0, 1, 1.1),
            LF=(-0.10, -0.16, 0.06),
            Lp=-50,
            RH=(0.32, -0.16, 1.10),
            LH=(-0.06, 0.42, 1.74),
            LE=(-0.6, 0.4, -0.3),
            z=0.24,
        ),
        f=B(
            pel=(0, 0.16, 0.97),
            py=8,
            pp=-4,
            cy=-8,
            cp=-4,
            hy=-2,
            RF=(0.08, 0.20, 0.52),
            Rp=-35,
            RK=(0.0, 1, 0.9),
            LF=(-0.10, -0.12, 0.06),
            Lp=-50,
            RH=(0.30, -0.10, 1.10),
            LH=(-0.08, 0.40, 1.66),
            z=0.34,
        ),
    ),
    "v_heel": dict(
        k="vex",
        n=(10, 5, 24),
        hit="RA",
        trail="foot",
        w=B(
            pel=(0, 0.02, 0.76),
            py=26,
            pp=6,
            cy=26,
            cp=10,
            hy=-46,
            RH=(-0.02, 0.28, 1.12),
            LH=(-0.30, 0.10, 1.10),
            RF=(0.16, -0.30, 0),
            LF=(-0.08, 0.24, 0),
            Lt=-30,
            spin=0,
        ),
        seq=[
            (
                0.56,
                B(
                    pel=(-0.01, 0.02, 0.84),
                    py=-8,
                    pp=4,
                    pr=-8,
                    cy=-14,
                    cp=8,
                    hy=-52,
                    RH=(0.16, 0.24, 1.18),
                    LH=(-0.16, 0.26, 1.22),
                    RF=(0.18, -0.12, 0.34),
                    Rp=-20,
                    RK=(1, 0.5, 0.5),
                    LF=(-0.05, 0.02, 0),
                    spin=-135,
                    wind=(0.95, -0.5, 0),
                ),
            ),
            (
                0.80,
                B(
                    pel=(-0.03, 0.0, 0.90),
                    py=0,
                    pp=0,
                    pr=-20,
                    cy=-10,
                    cp=2,
                    cr=-10,
                    hy=-66,
                    RH=(0.26, 0.12, 1.16),
                    LH=(-0.24, 0.24, 1.26),
                    RF=(0.52, -0.18, 0.86),
                    Rp=0,
                    RK=(0.7, 0.9, 0.6),
                    LF=(-0.05, 0.0, 0),
                    spin=-215,
                    wind=(1.1, -0.4, 0.1),
                ),
            ),
        ],
        m=B(),
        c=B(
            pel=(-0.05, 0.0, 0.91),
            py=0,
            pp=-2,
            pr=-34,
            cy=-8,
            cp=0,
            cr=-16,
            hy=-74,
            hr=22,
            RH=(0.06, 0.22, 1.22),
            LH=(-0.52, 0.14, 1.12),
            RF=(0.84, 0.02, 1.34),
            Rt=0,
            Rp=10,
            RK=(0.5, 1, 0.4),
            LF=(-0.05, 0.0, 0),
            spin=-272,
            wind=(0.9, -0.5, 0.1),
        ),
        f=B(
            pel=(-0.03, 0.0, 0.88),
            py=0,
            pp=2,
            pr=-16,
            cy=-10,
            cp=4,
            cr=-6,
            hy=-40,
            RH=(0.18, 0.20, 1.18),
            LH=(-0.34, 0.22, 1.18),
            RF=(0.52, 0.26, 0.66),
            Rt=0,
            Rp=0,
            RK=(0.4, 1, 0.4),
            LF=(-0.05, 0.0, 0),
            spin=-332,
            wind=(0.5, -0.6, 0),
        ),
    ),
    "v_heavy2": dict(
        k="vex",
        n=(16, 4, 28),
        hit="LH",
        wave=1,
        w=B(
            pel=(0, -0.14, 0.72),
            py=-34,
            pp=10,
            cy=-16,
            cp=8,
            hy=48,
            RH=(0.26, -0.04, 1.00),
            LH=(0.16, 0.10, 1.12),
            RE=(0.9, -0.6, -0.2),
            LE=(-0.6, 0.2, -0.8),
        ),
        m=B(
            pel=(0, 0.08, 0.76),
            py=-16,
            cy=-4,
            cp=12,
            hy=20,
            RH=(0.16, 0.44, 1.14),
            LH=(-0.06, 0.48, 1.24),
            **{k: LG[k] for k in ("RF", "LF", "Rt", "Lt")}
        ),
        c=B(
            pel=(0, 0.26, 0.74),
            py=-4,
            pp=12,
            cy=2,
            cp=18,
            hy=2,
            RH=(0.13, 1.04, 1.12),
            LH=(-0.11, 1.04, 1.24),
            RF=(0.18, -0.42, 0),
            LF=(-0.14, 0.62, 0),
            Rt=-46,
            Lt=0,
        ),
        f=B(
            pel=(0, 0.24, 0.75),
            py=-6,
            pp=11,
            cy=0,
            cp=16,
            hy=4,
            RH=(0.13, 0.94, 1.10),
            LH=(-0.11, 0.94, 1.22),
            RF=(0.18, -0.42, 0),
            LF=(-0.14, 0.62, 0),
            Rt=-46,
            Lt=0,
        ),
    ),
    "v_palm": dict(
        k="vex",
        n=(7, 3, 16),
        hit="RH",
        wave=1,
        w=B(
            pel=(0, -0.10, 0.78), py=-46, cy=-28, cp=4, hy=70, RH=(0.32, -0.18, 1.10), LH=(-0.04, 0.48, 1.28)
        ),
        m=B(
            pel=(0, 0.06, 0.80),
            py=-6,
            cy=2,
            hy=4,
            RH=(0.20, 0.34, 1.24),
            LH=(-0.18, 0.30, 1.18),
            **{k: LG[k] for k in ("RF", "LF", "Rt", "Lt")}
        ),
        c=B(
            pel=(0, 0.20, 0.78),
            py=34,
            cy=26,
            cp=12,
            hy=-54,
            RH=(0.04, 1.06, 1.30),
            LH=(-0.36, -0.02, 1.02),
            LE=(-0.6, -1, -0.2),
            **{k: LG[k] for k in ("RF", "LF", "Rt", "Lt")}
        ),
        f=B(
            pel=(0, 0.18, 0.79),
            py=28,
            cy=20,
            cp=12,
            hy=-44,
            RH=(0.04, 0.92, 1.28),
            LH=(-0.34, 0.02, 1.04),
            LE=(-0.6, -1, -0.2),
            **{k: LG[k] for k in ("RF", "LF", "Rt", "Lt")}
        ),
    ),
    "v_blade": dict(
        k="vex",
        n=(8, 5, 22),
        trail=1,
        w=B(
            pel=(0, -0.08, 0.82),
            py=-46,
            cy=-28,
            cp=0,
            hy=70,
            RH=(0.36, -0.06, 1.56),
            RE=(0.9, -0.2, -0.4),
            LH=(-0.04, 0.46, 1.24),
            blade=1,
        ),
        m=B(
            pel=(0, 0.08, 0.82),
            py=-10,
            cy=0,
            cp=8,
            hy=10,
            RH=(0.34, 0.40, 1.60),
            RE=(0.9, 0.1, -0.4),
            LH=(-0.20, 0.26, 1.14),
            blade=1,
            **{k: LG[k] for k in ("RF", "LF", "Rt", "Lt")}
        ),
        c=B(
            pel=(0, 0.22, 0.78),
            py=24,
            cy=20,
            cp=18,
            hy=-38,
            RH=(-0.02, 1.0, 1.10),
            RE=(0.8, 0.1, -0.3),
            LH=(-0.34, 0.0, 1.04),
            LE=(-0.6, -1, -0.2),
            blade=1,
            **{k: LG[k] for k in ("RF", "LF", "Rt", "Lt")}
        ),
        f=B(
            pel=(0, 0.22, 0.77),
            py=36,
            cy=30,
            cp=22,
            hy=-60,
            RH=(-0.42, 0.70, 0.86),
            RE=(0.6, 0.4, 0.2),
            LH=(-0.34, -0.04, 1.04),
            LE=(-0.6, -1, -0.2),
            blade=1,
            **{k: LG[k] for k in ("RF", "LF", "Rt", "Lt")}
        ),
    ),
}
S_guard = S(pel=(0, -0.10, 0.80), py=-20, cp=0, hy=20, RH=(0.24, 0.36, 1.10), sw=(-0.42, 0.10, 0.90))
V_guard = B(
    pel=(0, -0.08, 0.80),
    cp=12,
    hp=8,
    RH=(0.07, 0.30, 1.40),
    LH=(-0.09, 0.34, 1.36),
    RE=(0.4, 0.1, -1),
    LE=(-0.4, 0.1, -1),
)
AIR = dict(
    pel=(0, -0.05, 0.80),
    py=0,
    pp=-62,
    cy=10,
    cp=-14,
    hy=0,
    hp=-50,
    RF=(0.17, 0.66, 0.92),
    LF=(-0.13, 0.52, 0.58),
    Rp=30,
    Lp=10,
    Rt=0,
    Lt=0,
    RK=(0.2, 0.6, 1),
    LK=(-0.2, 0.6, 1),
    wind=(0, 0.35, 0.45),
)
V_air = B(
    **{
        **AIR,
        "RH": (0.46, -0.10, 1.42),
        "LH": (-0.40, 0.02, 1.46),
        "RE": (0.5, -0.6, -0.4),
        "LE": (-0.5, -0.6, -0.4),
    }
)
S_air = S(
    True,
    **{
        **AIR,
        "RH": (0.46, -0.10, 1.42),
        "LH": (-0.40, 0.02, 1.46),
        "sw": (0.55, 0.35, 0.75),
        "LE": (-0.5, -0.6, -0.4),
    }
)


def lerpq(a, b, k):
    q = {}
    for n in set(a) | set(b):
        x = a.get(n, b.get(n))
        y = b.get(n, a.get(n))
        q[n] = (
            x
            if k <= 0
            else (
                y
                if k >= 1
                else (
                    tuple(np.asarray(x, float) * (1 - k) + np.asarray(y, float) * k)
                    if hasattr(x, "__len__")
                    else x + (y - x) * k
                )
            )
        )
    return q
