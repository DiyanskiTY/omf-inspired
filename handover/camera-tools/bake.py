"""Bakes a fighter's sprite sheets for the game: every clip in eight directions, packed into pages plus one JSON."""

from fx import *
import json
import sys
import os
from multiprocessing import Pool

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../godot/art/")
SC = 50


def alias(src, n, **k):
    m = dict(MV[src])
    m["n"] = n
    m.pop("s", None)
    m.update(k)
    return m


LGs = dict(RF=(0.18, -0.44, 0), LF=(-0.12, 0.52, 0), Rt=-46, Lt=0)
EX = {  # Striker moves without their own drawing yet borrow the closest one, on their own timing
    "heavy_slash": dict(
        k="striker",
        n=(14, 4, 22),
        w=S(
            pel=(0, -0.12, 0.84), py=-46, cy=-30, cp=2, hy=68, RH=(0.34, -0.12, 1.50), sw=(0.45, -0.82, 0.30)
        ),
        m=S(
            pel=(0, 0.06, 0.84),
            py=-18,
            cy=-6,
            cp=10,
            hy=22,
            RH=(0.36, 0.34, 1.40),
            sw=(0.80, 0.45, 0.40),
            **LGs,
        ),
        c=S(
            pel=(0, 0.20, 0.76),
            py=14,
            cy=20,
            cp=20,
            hy=-24,
            RH=(-0.02, 0.66, 1.02),
            sw=(-0.42, 0.90, -0.10),
            **LGs,
        ),
        f=S(
            pel=(0, 0.22, 0.74),
            py=30,
            cy=30,
            cp=22,
            hy=-50,
            RH=(-0.36, 0.38, 0.86),
            sw=(-0.98, 0.02, -0.18),
            **LGs,
        ),
    ),
    "sweep": dict(
        k="striker",
        n=(12, 4, 22),
        w=S(
            pel=(0, -0.06, 0.62),
            py=-40,
            pp=14,
            cy=-28,
            cp=22,
            hy=56,
            RH=(0.36, -0.02, 0.62),
            sw=(0.62, -0.76, -0.12),
        ),
        m=S(
            pel=(0, 0.04, 0.60),
            py=-14,
            pp=14,
            cy=-4,
            cp=26,
            hy=16,
            RH=(0.36, 0.42, 0.52),
            sw=(0.90, 0.38, -0.18),
            **LGs,
        ),
        c=S(
            pel=(0, 0.12, 0.58),
            py=10,
            pp=14,
            cy=14,
            cp=30,
            hy=-18,
            RH=(0.02, 0.62, 0.48),
            sw=(-0.15, 0.97, -0.20),
            **LGs,
        ),
        f=S(
            pel=(0, 0.12, 0.60),
            py=28,
            pp=12,
            cy=28,
            cp=26,
            hy=-46,
            RH=(-0.34, 0.36, 0.56),
            sw=(-0.97, 0.10, -0.10),
            **LGs,
        ),
    ),
    "breaker": dict(
        k="striker",
        n=(14, 4, 24),
        w=S(
            pel=(0, -0.16, 0.78), py=-50, cy=-28, cp=4, hy=72, RH=(0.26, -0.24, 1.16), sw=(-0.06, 0.99, 0.06)
        ),
        m=S(
            pel=(0, 0.02, 0.80),
            py=-24,
            cy=-10,
            cp=10,
            hy=30,
            RH=(0.20, 0.20, 1.16),
            sw=(-0.04, 0.99, 0.04),
            **LGs,
        ),
        c=S(
            pel=(0, 0.30, 0.72),
            py=12,
            cy=16,
            cp=22,
            hy=-20,
            RH=(0.03, 0.80, 1.12),
            sw=(-0.02, 1, 0.02),
            RF=(0.18, -0.50, 0),
            LF=(-0.13, 0.68, 0),
            Rt=-46,
            Lt=0,
        ),
        f=S(
            pel=(0, 0.30, 0.72),
            py=10,
            cy=14,
            cp=22,
            hy=-16,
            RH=(0.03, 0.74, 1.08),
            sw=(-0.02, 1, -0.02),
            RF=(0.18, -0.50, 0),
            LF=(-0.13, 0.68, 0),
            Rt=-46,
            Lt=0,
        ),
    ),
}


def noz(m):
    return {k: (dict(x, z=0) if isinstance(x, dict) else x) for k, x in m.items()}


AIRL = dict(RF=(0.14, -0.24, 0.22), LF=(-0.12, 0.20, 0.30), Rp=-40, Lp=-10, Rt=0, Lt=0)


def air(m):
    return {k: (dict(x, **AIRL) if isinstance(x, dict) else x) for k, x in m.items()}


def roll(k, who):
    f = k * 360
    R = rotv((1, 0, 0), -f * D)
    c0 = np.array([0, 0, 0.40])
    T = lambda a, b, c: tuple(c0 + R @ v(a, b, c))
    base = dict(
        pel=tuple(c0 + R @ v(0, -0.12, -0.05)),
        pp=f + 38,
        cp=34,
        cy=0,
        py=0,
        hy=0,
        hp=f + 60,
        RF=T(0.12, 0.20, -0.36),
        LF=T(-0.12, 0.24, -0.34),
        Rt=0,
        Lt=0,
        Rp=-f,
        Lp=-f,
        RK=tuple(R @ v(0.2, 1, 0.4)),
        LK=tuple(R @ v(-0.2, 1, 0.4)),
        RH=T(0.18, 0.30, -0.10),
        LH=T(-0.18, 0.30, -0.10),
        wind=(0, -0.9, 0.1),
    )
    return S(True, **{**base, "sw": tuple(R @ v(0.5, -0.8, -0.2))}) if who == "S" else B(**base)


# Phase Step: a low dash, hair and sash streaming.
_step = B(
    pel=(0, 0.10, 0.72),
    pp=30,
    cp=20,
    hy=0,
    hp=-20,
    py=0,
    cy=0,
    RH=(0.26, -0.30, 0.95),
    LH=(-0.26, -0.34, 0.98),
    RE=(0.5, -1, -0.2),
    LE=(-0.5, -1, -0.2),
    RF=(0.10, -0.62, 0.16),
    LF=(-0.10, 0.42, 0),
    Rp=-50,
    Rt=0,
    Lt=0,
    wind=(0, -1.3, 0.1),
)
STEP = dict(k="vex", n=(1, 12, 8), w=_step, m=_step, c=_step, f=_step)
MVS = {
    "striker": dict(
        [
            (n, MV[n])
            for n in (
                "slash1",
                "slash2",
                "spinning_cut",
                "heavy_finisher",
                "rising_cut",
                "rising_blade",
                "razor_spin",
                "sonic_blade",
            )
        ],
        **EX,
        air1=air(alias("slash1", (7, 4, 16))),
        air2=air(alias("slash2", (7, 4, 16))),
        cross_slash=air(alias("heavy_finisher", (8, 5, 18))),
        cross_slash_a=air(alias("heavy_finisher", (8, 5, 18))),
        rising_spin=noz(alias("razor_spin", (8, 21, 22), multi=7)),
        razor_spin_air=air(alias("razor_spin", (5, 15, 16))),
        sonic_blade_charged=alias("sonic_blade", (10, 1, 20)),
        sonic_blade_air=air(alias("sonic_blade", (8, 1, 16))),
        blade_storm=alias("razor_spin", (12, 32, 40), multi=4),
    ),
    "vex": dict(
        [(n, MV[n]) for n in MV if n.startswith("v_")],
        v_phase=STEP,
        v_heavy=alias("v_elbow", (12, 4, 20)),
        v_body=alias("v_palm", (8, 3, 18)),
        v_air1=air(alias("v_jab", (6, 4, 14))),
        v_air2=air(alias("v_palm", (6, 4, 14))),
        v_axe=air(alias("v_kick", (9, 4, 18))),
        v_axe_a=air(alias("v_kick", (9, 4, 18))),
        v_blade_air=air(alias("v_blade", (8, 5, 22))),
        v_overdrive=alias("v_heavy2", (10, 6, 22)),
        v_od_finisher=alias("v_heel", (8, 5, 26)),
    ),
}


def V_(q, who):
    return q if who == "V" else None


def states(who):
    I = S_idle if who == "S" else V_idle
    mk = (lambda **k: S(True, **k)) if who == "S" else (lambda **k: B(**k))
    sw = dict(sw=(0.35, 0.75, 0.55)) if who == "S" else {}
    hit = mk(
        pel=(0, -0.12, 0.84),
        pp=-10,
        cy=16,
        cp=-20,
        hy=-10,
        hp=-22,
        RH=(0.34, 0.16, 1.10),
        LH=(-0.30, 0.22, 1.16),
        RF=(0.17, -0.42, 0),
        LF=(-0.13, 0.26, 0),
        **sw,
    )
    down = mk(
        pel=(0, 0, 0.13),
        py=0,
        pp=-86,
        cy=0,
        cp=-4,
        hy=0,
        hp=-82,
        RF=(0.18, 0.78, 0.05),
        LF=(-0.16, 0.74, 0.05),
        Rp=50,
        Lp=50,
        Rt=0,
        Lt=0,
        RK=(0.3, 0.2, 1),
        LK=(-0.3, 0.2, 1),
        RH=(0.55, -0.40, 0.09),
        LH=(-0.52, -0.30, 0.09),
        RE=(1, 0, 0.4),
        LE=(-1, 0, 0.4),
        wind=(0, 0, -0.3),
        **(dict(sw=(0.9, 0.4, 0)) if who == "S" else {}),
    )
    up = mk(
        pel=(0, -0.06, 0.50),
        pp=30,
        cp=26,
        hp=10,
        RF=(0.18, -0.36, 0),
        LF=(-0.12, 0.30, 0),
        RH=(0.22, 0.34, 0.50),
        LH=(-0.16, 0.40, 0.66),
        **(dict(sw=(0.6, 0.78, -0.1)) if who == "S" else {}),
    )
    airq = dict(S_air if who == "S" else V_air)
    airq["pel"] = (0, -0.05, 0.62)
    for n in ("RF", "LF", "RH", "LH"):
        x = airq[n]
        airq[n] = (x[0], x[1], x[2] - 0.18)
    jump = mk(
        pel=(0, 0, 0.90),
        py=-16,
        pp=8,
        cp=6,
        cy=-6,
        hy=16,
        RF=(0.14, -0.24, 0.26),
        LF=(-0.12, 0.20, 0.36),
        Rp=-40,
        Lp=-10,
        Rt=-10,
        Lt=0,
        RH=(0.34, 0.06, 1.05),
        LH=(-0.32, 0.24, 1.20),
        wind=(0, -0.4, 0.45),
        **(dict(sw=(0.45, -0.72, 0.35)) if who == "S" else {}),
    )
    gd = (
        S_guard
        if who == "S"
        else B(
            pel=(0, -0.08, 0.80),
            cp=12,
            hp=8,
            RH=(0.07, 0.30, 1.40),
            LH=(-0.09, 0.34, 1.36),
            RE=(0.4, 0.1, -1),
            LE=(-0.4, 0.1, -1),
        )
    )
    brk = mk(
        pel=(0, -0.10, 0.74),
        pp=14,
        cp=26,
        hp=22,
        RH=(0.30, 0.14, 0.74),
        LH=(-0.28, 0.18, 0.80),
        RF=(0.18, -0.36, 0),
        LF=(-0.13, 0.28, 0),
        **(dict(sw=(0.5, 0.6, -0.5)) if who == "S" else {}),
    )
    chg = MVS["striker"]["breaker"]["w"] if who == "S" else MV["v_heavy2"]["w"]
    skc = MV["rising_blade"]["w"] if who == "S" else MV["v_palm"]["w"]
    burst = mk(
        pel=(0, 0, 0.92),
        pp=-6,
        cp=-14,
        hp=-14,
        RH=(0.62, 0.10, 1.40),
        LH=(-0.62, 0.10, 1.40),
        **(dict(sw=(0.8, 0.2, 0.5)) if who == "S" else {}),
    )
    n = 10
    C = {}
    C["idle"] = dict(step=7, loop=1, f=[(bobq(I, k / n), k / n) for k in range(n)])
    C["run"] = dict(step=3, loop=1, f=[(run(k / 12, who), k / 12) for k in range(12)])
    C["guard"] = dict(step=7, loop=1, f=[(bobq(gd, k / 6, 0.5), k / 6) for k in range(6)])
    C["block_stun"] = dict(step=4, loop=0, f=[(lerpq(gd, hit, 0.35), 0.1), (lerpq(gd, hit, 0.18), 0.2)])
    C["jump"] = dict(step=6, loop=1, f=[(jump, k / 6) for k in range(6)])
    C["dodge"] = dict(step=2, loop=0, f=[(roll(k / 11, who), k / 11) for k in range(12)])
    C["hit_stun"] = dict(
        step=3,
        loop=0,
        f=[(lerpq(hit, I, x), 0.1 + k * 0.05) for k, x in enumerate((0, 0.05, 0.15, 0.32, 0.55, 0.8))],
    )
    C["guard_broken"] = dict(step=7, loop=1, f=[(bobq(brk, k / 8, 1.4), k / 8) for k in range(8)])
    C["launched"] = dict(step=5, loop=1, f=[(airq, k / 8) for k in range(8)])
    C["knockdown"] = dict(step=3, loop=0, f=[(lerpq(airq, down, x), 0.2) for x in (0.4, 0.8, 1)])
    C["get_up"] = dict(
        step=3,
        loop=0,
        f=[(lerpq(down, up, x), 0.3) for x in (0.15, 0.4, 0.7, 1)]
        + [(lerpq(up, I, x), 0.5) for x in (0.35, 0.7, 1)],
    )
    C["charging"] = dict(step=4, loop=1, f=[(chg, k / 6) for k in range(6)])
    C["skill_charging"] = dict(step=4, loop=1, f=[(skc, k / 6) for k in range(6)])
    C["burst"] = dict(step=6, loop=1, f=[(burst, k / 4) for k in range(4)])
    C["pursuit"] = dict(
        step=3, loop=1, f=[(dict(run(0.10, who), wind=(0, -1.2, 0.1)), k / 6) for k in range(6)]
    )
    return C


def bobq(q, k, a=1.0):
    q = dict(q)
    d = 0.012 * a * np.sin(k * 2 * np.pi)
    p = q["pel"]
    q["pel"] = (p[0], p[1], p[2] + d - 0.006)
    for h in ("RH", "LH"):
        x = q[h]
        q[h] = (x[0], x[1], x[2] + d * 0.8)
    return q


def job(a):
    kind, pal, q, t, yaw, mv, tick = a
    W = H = 340
    ox, oy = 170, 230
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    s, J, sx, sy = fighter(kind, q, pal, yaw, SC, t=t)
    Bk = Fr = []
    if mv and (kind == "striker" or MVS[kind][mv].get("trail")):
        Bk, Fr = trail(
            kind,
            MVS[kind][mv],
            tick,
            pal,
            yaw,
            SC,
            span=5.0 if MVS[kind][mv].get("multi") or "rising" in mv else 4.0,
        )
    poly(im, Bk, ox, oy)
    im.alpha_composite(s, (int(round(ox - sx)), int(round(oy - sy))))
    poly(im, Fr, ox, oy)
    b = im.getbbox()
    return np.array(im.crop(b)), b[0] - ox, b[1] - oy


if __name__ == "__main__":
    kind, pal = sys.argv[1:3]
    who = "S" if kind == "striker" else "V"
    clips = {}
    jobs = []
    for n, c in states(who).items():
        clips[n] = dict(step=c["step"], loop=bool(c["loop"]), n=len(c["f"]))
        jobs += [
            (n, d, i, (kind, pal, q, t, 45 * d, None, 0)) for d in range(8) for i, (q, t) in enumerate(c["f"])
        ]
    for n, m in MVS[kind].items():
        ts = list(range(1, sum(m["n"]) + 1, 2))
        clips["move/" + n] = dict(step=2, loop=False, n=len(ts))
        for d in range(8):
            for i, t in enumerate(ts):
                q = at(m, t)
                jobs.append(("move/" + n, d, i, (kind, pal, q, (t / 60) % 1, 45 * d, n, t)))
    print(kind, len(jobs), "frames", flush=True)
    with Pool(2) as p:
        res = p.map(job, [j[3] for j in jobs], chunksize=16)
    PW = 2048
    order = sorted(range(len(jobs)), key=lambda i: -res[i][0].shape[0])
    pages = [np.zeros((PW, PW, 4), np.uint8)]
    x = y = h = 0
    pos = {}
    for i in order:
        a = res[i][0]
        hh, ww = a.shape[:2]
        if x + ww + 1 > PW:
            x = 0
            y += h + 1
            h = 0
        if y + hh + 1 > PW:
            pages.append(np.zeros((PW, PW, 4), np.uint8))
            x = y = h = 0
        pages[-1][y : y + hh, x : x + ww] = a
        pos[i] = (len(pages) - 1, x, y, ww, hh)
        x += ww + 1
        h = max(h, hh)
    for n in clips:
        clips[n]["frames"] = [[None] * clips[n]["n"] for _ in range(8)]
    for i, (n, d, k, _) in enumerate(jobs):
        clips[n]["frames"][d][k] = [*pos[i], int(res[i][1]), int(res[i][2])]
    os.makedirs(OUT + kind, exist_ok=True)
    for i, pg in enumerate(pages):
        last = max(p[2] + p[4] for p in pos.values() if p[0] == i)
        Image.fromarray(pg[: last + 1]).save(f"{OUT}{kind}/sheet_{i}.png")
    json.dump(
        dict(
            pixels_per_metre=SC,
            tilt_degrees=40,
            pages=[f"sheet_{i}.png" for i in range(len(pages))],
            clips=clips,
        ),
        open(f"{OUT}{kind}/sprites.json", "w"),
        separators=(",", ":"),
    )
    print(kind, len(pages), "pages", flush=True)
