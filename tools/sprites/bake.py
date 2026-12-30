"""Bakes a fighter's sprite sheets for the game: every clip in eight directions, packed into pages plus one JSON."""

from fx import *
from striker_hurt import GUARD_TICKS, HURT, ROLL_TICKS, ROLLS, guard
from striker_moves import AIM, COIL, DASH, DASH_BACK, IDLE_TICKS, JUMP, LAND, LEAP, READY, STRIKER, idle
import vex_hurt
import vex_moves
import vex_skills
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


AIRL = dict(RF=(0.14, -0.24, 0.22), LF=(-0.12, 0.20, 0.30), Rp=-40, Lp=-10, Rt=0, Lt=0)


def air(m):
    return {k: (dict(x, **AIRL) if isinstance(x, dict) else x) for k, x in m.items()}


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
    "striker": STRIKER,
    "vex": dict(
        [(n, MV[n]) for n in MV if n.startswith("v_")],
        v_phase=STEP,
        v_heavy=alias("v_elbow", (12, 4, 20)),
        v_body=alias("v_palm", (8, 3, 18)),
        v_air1=air(alias("v_jab", (6, 4, 14))),
        v_air2=air(alias("v_palm", (6, 4, 14))),
        v_axe=air(alias("v_kick", (9, 4, 18))),
        v_axe_a=air(alias("v_kick", (9, 4, 18))),
        v_blade_air=air(alias("v_blade", (7, 5, 18))),
        v_overdrive=alias("v_heavy2", (10, 6, 22)),
        v_od_finisher=alias("v_heel", (8, 5, 26)),
    ),
}
for m in MVS["vex"].values():  # not redrawn yet, but out of her new stance and back into it
    m["stance"] = vex_moves.READY
MVS["vex"].update(vex_moves.VEX)
MVS["vex"].update(vex_skills.SKILLS)


def V_(q, who):
    return q if who == "V" else None


def states(who):
    I = READY if who == "S" else vex_moves.READY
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
    skc = COIL if who == "S" else MV["v_palm"]["w"]
    burst = mk(
        pel=(0, 0, 0.92),
        pp=-6,
        cp=-14,
        hp=-14,
        RH=(0.62, 0.10, 1.40),
        LH=(-0.62, 0.10, 1.40),
        **(dict(sw=(0.8, 0.2, 0.5)) if who == "S" else {}),
    )
    C = {}
    if who == "S":
        C["idle"] = dict(step=4, loop=1, f=[(idle(t / IDLE_TICKS), t / IDLE_TICKS) for t in range(0, IDLE_TICKS, 4)])
        steps = RUN_TICKS // 2
        C["run"] = dict(step=2, loop=1, f=[(run(k / steps, who), k / steps) for k in range(steps)])
    C["guard"] = dict(step=7, loop=1, f=[(bobq(gd, k / 6, 0.5), k / 6) for k in range(6)])
    C["block_stun"] = dict(step=4, loop=0, f=[(lerpq(gd, hit, 0.35), 0.1), (lerpq(gd, hit, 0.18), 0.2)])
    if who == "S":  # a long low dash; away from the enemy he glides back facing them
        for name, m in (("jump", JUMP), ("land", LAND), ("dodge", DASH), ("dodge_back", DASH_BACK), ("pursuit", LEAP)):
            C[name] = dict(step=1, loop=0, f=[(at(m, t), t / 60) for t in range(int(sum(m["n"])) + 1)])
    else:
        C.update({name: dict(step=step, loop=loop, f=f) for name, (step, loop, f) in vex_moves.basics().items()})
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
    if who == "S":  # hers is in vex_moves.py
        C["charging"] = dict(step=4, loop=1, f=[(AIM, k / 6) for k in range(6)])
    C["skill_charging"] = dict(step=4, loop=1, f=[(skc, k / 6) for k in range(6)])
    C["burst"] = dict(step=6, loop=1, f=[(burst, k / 4) for k in range(4)])
    if who == "S":
        C["guard"] = dict(step=4, loop=1, f=[(guard(t / GUARD_TICKS), t / GUARD_TICKS) for t in range(0, GUARD_TICKS, 4)])
        for name, m in HURT.items():
            C[name] = dict(step=1, loop=0, f=[(at(m, t), t / 60) for t in range(int(sum(m["n"])) + 1)])
        for name, pose in ROLLS.items():
            C[name] = dict(step=1, loop=0, f=[(pose(t), t / 60) for t in range(ROLL_TICKS + 1)])
    else:
        C.update({name: dict(step=step, loop=loop, f=f) for name, (step, loop, f) in vex_hurt.clips().items()})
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
