"""Posed figures for the 2D sprite sheets. A pose is a few joint targets; every facing comes from the same pose."""

import numpy as np
import ctypes
import colorsys
import os

_HERE = os.path.dirname(os.path.abspath(__file__))
lib = ctypes.CDLL(os.path.join(_HERE, "painter.so"))
P = np.dtype(
    [
        ("type", "i4"),
        ("mat", "i4"),
        ("grp", "i4"),
        ("det", "i4"),
        ("k", "f4"),
        ("c", "f4", 3),
        ("ax", "f4", 9),
        ("h", "f4", 3),
        ("r", "f4"),
        ("a", "f4", 3),
        ("b", "f4", 3),
        ("r1", "f4"),
        ("r2", "f4"),
        ("n", "f4", 3),
        ("fl", "f4"),
        ("tp", "f4"),
        ("bc", "f4", 3),
        ("br", "f4"),
        ("dv", "f4"),
    ]
)
v = lambda *a: np.array(a, float)
nz = lambda a: np.asarray(a, float) / (np.linalg.norm(a) + 1e-9)


def hx(h):
    return np.array([int(h[i : i + 2], 16) for i in (1, 3, 5)], float)


def ramp(deep, mid, hi, n=6, emis=False):
    d, m, h = hx(deep), hx(mid), hx(hi)
    o = []
    for i in range(n):
        t = i / (n - 1)
        o.append(d + (m - d) * (t / 0.55) if t < 0.55 else m + (h - m) * ((t - 0.55) / 0.45))
    return np.array(o + [h] * (8 - n)).clip(0, 255).astype(np.uint8)


def rotv(a, ang):
    a = nz(a)
    c, s = np.cos(ang), np.sin(ang)
    x, y, z = a
    return np.array(
        [
            [c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
            [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
            [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)],
        ]
    )


D = np.pi / 180


class Fig:
    """char space: x=right, y=forward, z=up (metres)"""

    def __init__(s, mats):
        s.p = []
        s.g = 0
        s.mats = mats
        s.idx = {m[0]: i for i, m in enumerate(mats)}

    def grp(s):
        s.g += 1
        return s

    def cap(s, m, a, b, r1, r2=None, k=0.02, fl=1, n=(0, 0, 1), det=0, dv=0):
        q = np.zeros((), P)
        q["type"] = 0
        q["mat"] = s.idx[m]
        q["grp"] = s.g
        q["k"] = k
        q["a"] = a
        q["b"] = b
        q["r1"] = r1
        q["r2"] = r1 if r2 is None else r2
        q["fl"] = fl
        q["n"] = nz(n)
        q["det"] = det
        q["dv"] = dv
        q["bc"] = (np.asarray(a) + b) / 2
        q["br"] = np.linalg.norm(np.asarray(b) - a) / 2 + max(q["r1"], q["r2"])
        s.p.append(q)

    def box(s, m, c, R, h, r=0.01, k=0.01, tp=0, det=0, dv=0, t=1):
        q = np.zeros((), P)
        q["type"] = t
        q["mat"] = s.idx[m]
        q["grp"] = s.g
        q["k"] = k
        q["c"] = c
        q["ax"] = np.asarray(R).T.reshape(-1)
        q["h"] = h
        q["r"] = min(r, min(h) * 0.98)
        q["tp"] = tp
        q["det"] = det
        q["dv"] = dv
        q["bc"] = c
        q["br"] = np.linalg.norm(np.asarray(h) * [1 + abs(tp), 1 + abs(tp), 1]) if t == 1 else max(h)
        s.p.append(q)

    def ell(s, m, c, R, h, k=0.02, det=0, dv=0):
        s.box(m, c, R, h, k=k, t=2, det=det, dv=dv)


def frame(up, fwd):
    u = nz(up)
    r = nz(np.cross(fwd, u))
    f = np.cross(u, r)
    return np.stack([r, f, u], 1)  # columns right, forward, up


def ik(a, b, l1, l2, pole):
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    L = np.linalg.norm(d)
    if L > (l1 + l2) * 0.998:
        b = a + d / L * (l1 + l2) * 0.998
        d = b - a
        L = np.linalg.norm(d)
    x = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    h = np.sqrt(max(0, l1 * l1 - x * x))
    u = d / L
    p = np.asarray(pole, float)
    p = nz(p - u * (p @ u))
    return a + u * x + p * h, b


def body(q):
    """joints from a pose"""
    J = {}
    pel = v(*q["pel"])
    Rp = (
        rotv((0, 0, 1), q.get("py", 0) * D)
        @ rotv((1, 0, 0), -q.get("pp", 0) * D)
        @ rotv((0, 1, 0), q.get("pr", 0) * D)
    )
    Rc = (
        Rp
        @ rotv((0, 0, 1), q.get("cy", 0) * D)
        @ rotv((1, 0, 0), -q.get("cp", 0) * D)
        @ rotv((0, 1, 0), q.get("cr", 0) * D)
    )
    J["pel"], J["Rp"], J["Rc"] = pel, Rp, Rc
    w = pel + Rp @ v(0, 0, 0.10)
    J["waist"] = w
    ch = w + Rc @ v(0, 0.0, 0.27)
    J["chest"] = ch
    nk = w + Rc @ v(0, -0.01, 0.45)
    J["neck"] = nk
    Rh = (
        rotv((0, 0, 1), (q.get("py", 0) + q.get("cy", 0) * 0.7 + q.get("hy", 0)) * D)
        @ rotv((1, 0, 0), -q.get("hp", 0) * D)
        @ rotv((0, 1, 0), q.get("hr", 0) * D)
    )
    J["Rh"] = Rh
    J["head"] = nk + Rh @ v(0, 0.02, 0.0) + v(0, 0, 0.0) + (Rh @ v(0, 0, 0.16))
    for s, sg in (("R", 1), ("L", -1)):
        sh = w + Rc @ v(q.get("shw", 0.205) * sg, -0.005, 0.385)
        h = v(*q[s + "H"])
        e, h = ik(sh, h, 0.295, 0.275, q.get(s + "E", (0.6 * sg, -0.7, -0.6)))
        J[s + "S"], J[s + "E"], J[s + "H"] = sh, e, h
        hp = pel + Rp @ v(q.get("hpw", 0.10) * sg, 0, -0.03)
        f = v(*q[s + "F"])
        kn, f2 = ik(hp, f + v(0, 0, 0.09), 0.43, 0.42, q.get(s + "K", (0.25 * sg, 1, 0.1)))
        J[s + "P"], J[s + "K"], J[s + "A"] = hp, kn, f2
        J[s + "T"] = (q.get(s + "t", 0), q.get(s + "p", 0))
    return J


def cloth(
    F,
    m,
    roots,
    dirv,
    length,
    width,
    wind,
    t,
    n,
    seg=5,
    taper=0.7,
    th=5,
    phase=0,
    amp=0.05,
    m2=None,
    floor=0.03,
):
    """hanging strips joined softly: gives folds and a ragged hem"""
    F.grp()
    for i, (rt, nn) in enumerate(roots):
        p = np.asarray(rt, float)
        L = length * (1 + 0.10 * np.sin(i * 2.4 + phase))
        d = nz(dirv[i] if isinstance(dirv, list) else dirv)
        for j in range(seg):
            k = (j + 1) / seg
            sway = np.sin(t * 6.283 - k * 2.6 + i * 0.55 + phase) * amp * k
            nd = nz(d * (1 - k * 0.35) + np.asarray(wind) * k * 0.95 + v(0, 0, -0.42 * k))
            e = p + nd * L / seg + np.asarray(nn) * sway / seg * 1.8
            if e[2] < floor:
                e[2] = floor
            w0 = width * (1 - taper * (j / seg) ** 1.7 * 0.6)
            w1 = width * (1 - taper * k**1.7 * 0.6)
            F.cap(m if (m2 is None or i % 4 != 1) else m2, p, e, w0, w1, k=0.022, fl=th, n=nn)
            p = e


def leg(F, J, s, mats, thigh, shin, q):
    sg = 1 if s == "R" else -1
    hp, k, a = J[s + "P"], J[s + "K"], J[s + "A"]
    return sg, hp, k, a


def foot(F, J, s, plate, sole, q, toe=None):
    a = J[s + "A"]
    yaw, pit = J[s + "T"]
    R = rotv((0, 0, 1), yaw * D) @ rotv((1, 0, 0), pit * D)
    f = lambda *c: a + R @ v(*c)
    F.grp()
    F.cap(plate, f(0, -0.035, -0.035), f(0, 0.085, -0.055), 0.05, 0.04, k=0.03)
    F.box(plate, f(0, 0.02, -0.03), R, (0.045, 0.085, 0.03), 0.02, k=0.03)
    F.grp()
    F.box(sole, f(0, 0.035, -0.078), R, (0.052, 0.125, 0.014), 0.01)
    if toe:
        F.box(toe, f(0, 0.118, -0.055), R, (0.043, 0.036, 0.026), 0.018)


def hand(F, h, e, m, grip=None):
    d = nz(h - e)
    F.grp()
    F.cap(m, h - d * 0.02, h + d * 0.045, 0.040, 0.042, k=0.02)


# -------- Striker: slender combat machine. Gunmetal frame, bone armour, oxide-red cloth, long katana.
def striker(q, t, pal):
    F = Fig(pal)
    J = body(q)
    Rc, Rp, Rh = J["Rc"], J["Rp"], J["Rh"]
    w = J["waist"]
    c = lambda *a: w + Rc @ v(*a)
    p = lambda *a: J["pel"] + Rp @ v(*a)
    wind = v(*q.get("wind", (0, -0.55, -0.05)))
    # inner frame
    F.grp()
    F.cap("frame", p(0, 0, -0.02), c(0, -0.005, 0.08), 0.095, 0.082, k=0.05)
    F.cap("frame", c(0, -0.005, 0.08), c(0, 0, 0.22), 0.082, 0.10, k=0.05)
    F.cap("frame", c(-0.12, 0, 0.37), c(0.12, 0, 0.37), 0.075, k=0.05)
    F.cap("frame", c(0, -0.01, 0.36), J["neck"] + Rh @ v(0, 0.01, 0.06), 0.055, 0.045, k=0.03)
    for z in (0.05, 0.10, 0.15):
        F.grp()
        F.box("steel", c(0, 0.06, z), Rc, (0.062 - (z * 0.05), 0.035, 0.017), 0.012)
    # chest armour
    F.grp()
    for sg in (1, -1):
        F.box(
            "plate",
            c(0.082 * sg, 0.062, 0.315),
            Rc @ rotv((0, 0, 1), -sg * 18 * D) @ rotv((1, 0, 0), 10 * D),
            (0.083, 0.05, 0.095),
            0.028,
            k=0.012,
            det=3,
            dv=0.09,
            tp=0.12,
        )
    F.grp()
    F.box("steel", c(0, 0.108, 0.335), Rc, (0.016, 0.02, 0.085), 0.008)
    F.grp()
    F.box("glow", c(0, 0.122, 0.36), Rc, (0.012, 0.012, 0.024), 0.006)
    F.grp()
    F.box("steel", c(0, -0.085, 0.30), Rc, (0.115, 0.04, 0.12), 0.03, tp=-0.12, det=2, dv=3)
    F.grp()
    F.box("plate", c(0, -0.02, 0.445), Rc @ rotv((1, 0, 0), -12 * D), (0.10, 0.075, 0.028), 0.02)
    # belt, sheath, hip plates
    F.grp()
    F.box("cloth", p(0, 0.0, 0.075), Rp, (0.128, 0.105, 0.036), 0.03)
    F.grp()
    F.box("brass", p(0, 0.108, 0.075), Rp, (0.03, 0.012, 0.03), 0.008)
    sh = nz(Rp @ v(0.05, -1, -0.38))
    a = p(-0.15, 0.10, 0.06)
    if a[2] + 0.8 * sh[2] < 0.05:  # lying down: the sheath rests on the floor
        fl_ = Rp @ v(-0.55, -0.05, 0) + J["Rc"] @ v(0, 0, -0.9)
        sh = nz(v(fl_[0], fl_[1], 0))
        sh = nz(sh + v(0, 0, (0.05 - max(a[2], 0.05)) / 0.8))
    F.grp()
    F.cap("sheath", a, a + sh * 0.78, 0.021, 0.017)
    F.cap("brass", a - sh * 0.01, a + sh * 0.03, 0.027, k=0)
    F.cap("brass", a + sh * 0.76, a + sh * 0.80, 0.022, k=0)
    for sg in (1, -1):
        hpv = J[("R" if sg > 0 else "L") + "K"] - J[("R" if sg > 0 else "L") + "P"]
        u = nz(-hpv * 0.55 + v(0, 0, 0.45) + v(0, 0, 0))
        R = frame(u, Rp @ v(sg * 0.85, 0.35, 0))
        F.grp()
        F.box(
            "plate",
            p(0.135 * sg, 0.02, 0.0) - u * 0.08,
            R,
            (0.075, 0.018, 0.095),
            0.014,
            tp=-0.18,
            det=1,
            dv=0.66,
        )
    # torn coat tails
    roots = [
        (p(x, -0.10 + abs(x) * 0.35, 0.06), Rp @ nz(v(x * 3, -1, 0))) for x in np.linspace(-0.145, 0.145, 7)
    ]
    cloth(
        F,
        "cloth",
        roots,
        [Rp @ nz(v(x * 1.2, -0.38, -1)) for x in np.linspace(-0.145, 0.145, 7)],
        q.get("tail", 0.62),
        0.052,
        wind,
        t,
        None,
        seg=5,
        amp=0.10,
        th=4,
    )
    # scarf at the neck
    F.grp()
    F.cap(
        "cloth",
        J["neck"] + Rc @ v(-0.06, 0.03, -0.005),
        J["neck"] + Rc @ v(0.06, 0.03, -0.005),
        0.062,
        k=0.03,
    )
    F.cap(
        "cloth", J["neck"] + Rc @ v(-0.055, -0.05, 0.0), J["neck"] + Rc @ v(0.055, -0.05, 0.0), 0.058, k=0.03
    )
    cloth(
        F,
        "cloth",
        [(J["neck"] + Rc @ v(x, -0.075, 0.02), Rc @ v(0.25, 0, 1)) for x in (-0.045, 0.03)],
        Rc @ v(0, -1, -0.15),
        0.52,
        0.044,
        wind * 1.25 + v(0, 0, -0.10),
        t,
        None,
        seg=5,
        amp=0.13,
        th=4,
        phase=1.3,
        taper=0.95,
        floor=0.3,
    )
    # legs: thigh plate, knee, greave
    for s in "RL":
        sg, hp, k, a = leg(F, J, s, 0, 0, 0, q)
        F.grp()
        F.cap("frame", hp, k, 0.072, 0.05, k=0.03)
        F.cap("frame", k, a, 0.048, 0.034, k=0.03)
        d = nz(k - hp)
        fw = nz(np.cross(np.cross(d, v(0, 1, 0.25)), d))
        R = frame(-d, fw)
        F.grp()
        F.box(
            "plate",
            hp + (k - hp) * 0.50 + fw * 0.035,
            R,
            (0.062, 0.048, 0.125),
            0.03,
            tp=0.18,
            det=3,
            dv=0.07,
        )
        F.grp()
        F.ell("steel", k + fw * 0.028, R, (0.052, 0.045, 0.06))
        d2 = nz(a - k)
        fw2 = nz(np.cross(np.cross(d2, v(0, 1, 0.1)), d2))
        R2 = frame(-d2, fw2)
        F.grp()
        F.box(
            "plate", k + (a - k) * 0.55 + fw2 * 0.02, R2, (0.05, 0.05, 0.145), 0.028, tp=0.22, det=1, dv=0.80
        )
        F.box("steel", k + (a - k) * 0.52 - fw2 * 0.045, R2, (0.03, 0.025, 0.10), 0.018)
        foot(F, J, s, "steel", "frame", q, "plate")
    # arms
    for s in "RL":
        sg = 1 if s == "R" else -1
        S, E, H = J[s + "S"], J[s + "E"], J[s + "H"]
        F.grp()
        F.cap("frame", S, E, 0.050, 0.038, k=0.02)
        F.cap("frame", E, H, 0.036, 0.028, k=0.02)
        F.grp()
        F.ell("steel", E, np.eye(3), (0.042, 0.042, 0.042))
        d = nz(H - E)
        out = nz(np.cross(np.cross(d, Rc @ v(sg, -0.2, 0.3)), d))
        R = frame(-d, out)
        F.grp()
        F.box(
            "plate", E + (H - E) * 0.55 + out * 0.008, R, (0.044, 0.042, 0.10), 0.022, tp=0.20, det=1, dv=0.72
        )
        hand(F, H, E, "steel")
        # shoulder guard: heavy layered plates on the sword side, single cap on the other
        o = nz(Rc @ v(sg, 0, 0.0))
        ud = nz((S - E) * 0.55 + Rc @ v(-sg * 0.35, 0, 0.75))
        R = frame(ud, o)
        n = 3 if s == "R" else 1
        for i in range(n):
            F.grp()
            F.box(
                "plate",
                S + o * (0.045 + 0.010 * i) - ud * (0.0 + 0.062 * i) + ud * 0.025,
                R,
                (0.092 - 0.006 * i, 0.026, 0.048),
                0.016,
                tp=-0.10,
                det=1,
                dv=0.55,
            )
        F.grp()
        F.ell("steel", S, np.eye(3), (0.062, 0.062, 0.062))
    # head: closed helm, narrow visor, low swept crest
    h = lambda *a: J["head"] + Rh @ v(*a)
    F.grp()
    F.ell("plate", h(0, -0.012, 0.022), Rh, (0.094, 0.114, 0.104), k=0.02)
    F.box(
        "plate",
        h(0, 0.045, -0.03),
        Rh @ rotv((1, 0, 0), -6 * D),
        (0.058, 0.05, 0.065),
        0.028,
        k=0.025,
        tp=0.22,
    )
    F.grp()
    F.box("frame", h(0, 0.068, 0.008), Rh, (0.07, 0.036, 0.020), 0.010)
    F.grp()
    F.box("glow", h(0, 0.089, 0.009), Rh, (0.050, 0.020, 0.0085), 0.006)
    F.grp()
    F.box(
        "steel", h(0, 0.092, -0.058), Rh @ rotv((1, 0, 0), -10 * D), (0.024, 0.012, 0.030), 0.006, det=2, dv=3
    )
    for sg in (1, -1):
        F.grp()
        F.box("steel", h(0.085 * sg, -0.012, -0.008), Rh, (0.014, 0.040, 0.045), 0.010)
        F.grp()
        F.cap(
            "plate",
            h(0.082 * sg, -0.015, 0.035),
            h(0.098 * sg, -0.165, 0.115),
            0.026,
            0.007,
            fl=2.2,
            n=Rh @ v(1, 0, 0),
        )
    F.grp()
    F.cap("plate", h(0, 0.055, 0.105), h(0, -0.20, 0.150), 0.024, 0.010, fl=1.9, n=Rh @ v(1, 0, 0))
    F.grp()
    F.box("steel", h(0, -0.085, -0.045), Rh, (0.062, 0.035, 0.05), 0.02, det=2, dv=3)
    # katana
    sd = nz(q["sw"])
    g = J["RH"]
    ed = nz(np.cross(sd, q.get("flat", (1, 0, 0))))
    fl = nz(np.cross(sd, ed))
    base = g + sd * 0.055
    F.grp()
    F.cap("wrap", g - sd * 0.21, g + sd * 0.05, 0.0165, k=0, det=2, dv=6)
    F.grp()
    F.cap("brass", base, base + sd * 0.012, 0.040, k=0)
    pts = [base + sd * (0.02 + x * 0.90) + ed * (-0.055 * (x - x * x) * 1.6) for x in np.linspace(0, 1, 7)]
    F.grp()
    for i in range(6):
        F.cap(
            "blade",
            pts[i],
            pts[i + 1],
            0.0215 - (0.012 if i == 5 else 0) * 0,
            0.0215 if i < 5 else 0.006,
            k=0.004,
            fl=1.7,
            n=fl,
        )
    J["tip"] = pts[-1]
    J["mid"] = pts[2]
    return F, J


# -------- Vex: female combat android. Ceramic and teal plating over a dark frame, heavy gauntlets and greaves, long copper hair.
def vex(q, t, pal):
    F = Fig(pal)
    J = body(q)
    Rc, Rp, Rh = J["Rc"], J["Rp"], J["Rh"]
    w = J["waist"]
    c = lambda *a: w + Rc @ v(*a)
    p = lambda *a: J["pel"] + Rp @ v(*a)
    wind = v(*q.get("wind", (0, -0.5, -0.05)))
    # frame: narrow waist, ribbed abdomen
    F.grp()
    F.cap("frame", p(-0.045, 0, -0.01), p(0.045, 0, -0.01), 0.098, k=0.05)
    F.cap("frame", p(0, 0, 0.02), c(0, 0.0, 0.07), 0.090, 0.070, k=0.05)
    F.cap("frame", c(0, 0, 0.07), c(0, 0.0, 0.22), 0.070, 0.092, k=0.05)
    F.cap("frame", c(-0.09, 0, 0.355), c(0.09, 0, 0.355), 0.066, k=0.05)
    F.cap("frame", c(0, -0.005, 0.36), J["neck"] + Rh @ v(0, 0.01, 0.07), 0.040, 0.034, k=0.02)
    for z in (0.035, 0.085, 0.135):
        F.grp()
        F.box("steel", c(0, 0.052 + z * 0.05, z), Rc, (0.046 - z * 0.06, 0.026, 0.015), 0.010)
    # chest armour: one moulded teal shell, ceramic collar, amber core
    F.grp()
    F.box(
        "plate",
        c(0, 0.030, 0.300),
        Rc @ rotv((1, 0, 0), 6 * D),
        (0.118, 0.072, 0.092),
        0.045,
        k=0.03,
        tp=-0.16,
    )
    F.ell("plate", c(0.056, 0.075, 0.285), Rc, (0.066, 0.045, 0.058), k=0.035)
    F.ell("plate", c(-0.056, 0.075, 0.285), Rc, (0.066, 0.045, 0.058), k=0.035)
    F.grp()
    F.box("shell", c(0, 0.048, 0.392), Rc @ rotv((1, 0, 0), 24 * D), (0.098, 0.052, 0.020), 0.014)
    F.grp()
    F.box("trim", c(0, 0.112, 0.225), Rc, (0.070, 0.018, 0.010), 0.006)
    F.grp()
    F.box("glow", c(0, 0.118, 0.318), Rc, (0.011, 0.012, 0.020), 0.006)
    F.grp()
    F.box("shell", c(0, -0.080, 0.300), Rc, (0.082, 0.032, 0.105), 0.026, tp=-0.15, det=3, dv=0.12)
    F.grp()
    F.box("steel", c(0, -0.076, 0.13), Rc, (0.020, 0.022, 0.075), 0.010, det=2, dv=3)
    # hips, sash
    for sg in (1, -1):
        s0 = "R" if sg > 0 else "L"
        hv = J[s0 + "K"] - J[s0 + "P"]
        u = nz(-hv * 0.5 + v(0, 0, 0.5))
        F.grp()
        F.box(
            "plate",
            p(0.135 * sg, 0.012, 0.0) - u * 0.045,
            frame(u, Rp @ v(sg * 0.9, 0.25, 0)),
            (0.068, 0.017, 0.075),
            0.014,
            tp=-0.22,
            det=1,
            dv=0.62,
        )
    F.grp()
    F.box("sash", p(0, 0, 0.075), Rp, (0.112, 0.098, 0.026), 0.022)
    F.grp()
    F.ell("sash", p(-0.085, 0.075, 0.07), Rp, (0.032, 0.026, 0.030))
    cloth(
        F,
        "sash",
        [(p(-0.105, 0.075, 0.05), Rp @ v(0.4, 1, 0)), (p(-0.075, 0.092, 0.04), Rp @ v(0.1, 1, 0))],
        Rp @ v(-0.12, 0.10, -1),
        0.46,
        0.027,
        wind * 0.9,
        t,
        None,
        seg=5,
        amp=0.11,
        th=3.2,
        taper=0.3,
    )
    # legs: dark frame, ceramic thigh plates, tall teal greaves
    for s in "RL":
        sg, hp, k, a = leg(F, J, s, 0, 0, 0, q)
        F.grp()
        F.cap("frame", hp, hp + (k - hp) * 0.45, 0.078, 0.070, k=0.03)
        F.cap("frame", hp + (k - hp) * 0.45, k, 0.070, 0.047, k=0.03)
        F.cap("frame", k, k + (a - k) * 0.4, 0.046, 0.050, k=0.03)
        F.cap("frame", k + (a - k) * 0.4, a, 0.050, 0.031, k=0.03)
        d = nz(k - hp)
        fw = nz(np.cross(np.cross(d, v(sg * 0.35, 1, 0.2)), d))
        F.grp()
        F.box(
            "shell",
            hp + (k - hp) * 0.50 + fw * 0.036,
            frame(-d, fw),
            (0.052, 0.044, 0.120),
            0.030,
            tp=0.20,
            det=1,
            dv=0.78,
        )
        d2 = nz(a - k)
        fw2 = nz(np.cross(np.cross(d2, v(0, 1, 0.1)), d2))
        R2 = frame(-d2, fw2)
        F.grp()
        F.ell("steel", k + fw2 * 0.026, R2, (0.044, 0.040, 0.052))
        F.grp()
        F.box(
            "plate",
            k + (a - k) * 0.58 + fw2 * 0.016,
            R2,
            (0.050, 0.052, 0.150),
            0.030,
            tp=0.16,
            det=3,
            dv=0.08,
        )
        F.grp()
        F.box("trim", k + (a - k) * 0.22 + fw2 * 0.022, R2, (0.050, 0.050, 0.012), 0.010)
        F.grp()
        F.box("glow", k + (a - k) * 0.62 + fw2 * 0.066, R2, (0.007, 0.010, 0.060), 0.004)
        foot(F, J, s, "shell", "frame", q, "steel")
    # arms: slim upper arm, heavy gauntlet
    for s in "RL":
        sg = 1 if s == "R" else -1
        S, E, H = J[s + "S"], J[s + "E"], J[s + "H"]
        F.grp()
        F.cap("frame", S, E, 0.043, 0.034, k=0.02)
        F.grp()
        F.ell("steel", E, np.eye(3), (0.038, 0.038, 0.038))
        da = nz(E - S)
        F.grp()
        F.box("shell", S + (E - S) * 0.55, frame(-da, Rc @ v(sg, 0.2, 0)), (0.036, 0.036, 0.055), 0.022)
        o = nz(Rc @ v(sg, 0.05, 0.15))
        ud = nz((S - E) * 0.5 + Rc @ v(-sg * 0.3, 0, 0.8))
        F.grp()
        F.ell("frame", S, np.eye(3), (0.054, 0.054, 0.054))
        F.grp()
        F.box(
            "plate",
            S + o * 0.030 + ud * 0.018,
            frame(ud, o),
            (0.066, 0.036, 0.052),
            0.030,
            tp=-0.12,
            det=1,
            dv=0.60,
        )
        d = nz(H - E)
        out = nz(np.cross(np.cross(d, Rc @ v(sg, -0.2, 0.4)), d))
        R = frame(-d, out)
        F.grp()
        F.cap("frame", E, H, 0.036, 0.034, k=0.02)
        F.grp()
        F.box(
            "shell",
            E + (H - E) * 0.56 + out * 0.006,
            R,
            (0.050, 0.050, 0.098),
            0.028,
            tp=-0.16,
            det=3,
            dv=0.10,
        )
        F.grp()
        F.box("trim", E + (H - E) * 0.20, R, (0.046, 0.046, 0.012), 0.012)
        F.grp()
        F.box("glow", E + (H - E) * 0.60 + out * 0.053, R, (0.009, 0.008, 0.045), 0.004)
        F.grp()
        F.box("frame", H + d * 0.030, R, (0.042, 0.036, 0.046), 0.024)
        F.grp()
        F.box("steel", H + d * 0.046 + out * 0.024, R, (0.040, 0.018, 0.032), 0.012)
        if q.get("blade", 0) > 0.5 and s == "R":
            u = nz(d + out * 0.10)
            F.grp()
            for i in range(4):
                F.cap(
                    "energy",
                    E + (H - E) * 0.3 + out * 0.05 + u * (0.17 * i),
                    E + (H - E) * 0.3 + out * 0.05 + u * (0.17 * (i + 1)),
                    0.030 - 0.006 * i,
                    0.024 - 0.006 * i,
                    k=0.003,
                    fl=2.2,
                    n=np.cross(u, out),
                )
    # head: calm synthetic face, jaw seam, ear units
    h = lambda *a: J["head"] + Rh @ v(*a)
    F.grp()
    F.ell("skin", h(0, 0.0, 0.010), Rh, (0.073, 0.092, 0.094), k=0.02)
    F.box("skin", h(0, 0.040, -0.052), Rh, (0.038, 0.042, 0.040), 0.026, k=0.035, tp=0.32)
    F.cap("skin", h(0, 0.088, -0.006), h(0, 0.095, -0.022), 0.009, 0.011, k=0.012)
    F.grp()
    F.box("lip", h(0, 0.084, -0.050), Rh, (0.013, 0.010, 0.005), 0.003)
    for sg in (1, -1):
        F.grp()
        F.box("lash", h(0.034 * sg, 0.080, 0.008), Rh, (0.025, 0.014, 0.017), 0.006)
        F.grp()
        F.box("eye", h(0.036 * sg, 0.092, 0.002), Rh, (0.013, 0.010, 0.0125), 0.004)
        F.grp()
        F.box("steel", h(0.074 * sg, -0.004, -0.006), Rh, (0.012, 0.030, 0.034), 0.010)
        F.grp()
        F.box("glow", h(0.087 * sg, -0.004, -0.004), Rh, (0.004, 0.007, 0.016), 0.003)
    # hair: fringe swept to one side, long locks by the face, high tail falling past the waist
    F.grp()
    F.ell("hair", h(0, -0.018, 0.036), Rh, (0.083, 0.098, 0.090), k=0.02)
    F.ell("hair", h(0, 0.025, 0.074), Rh, (0.070, 0.072, 0.042), k=0.02)
    F.ell("hair", h(0, -0.055, 0.0), Rh, (0.072, 0.058, 0.075), k=0.02)
    for x0, z0, x1, z1, r in (
        (0.026, 0.094, -0.054, 0.050, 0.024),
        (0.028, 0.094, -0.020, 0.048, 0.020),
        (0.034, 0.092, 0.026, 0.050, 0.020),
        (0.040, 0.088, 0.066, 0.036, 0.020),
    ):
        F.cap("hair", h(x0, 0.062, z0), h(x1, 0.090 if abs(x1) < 0.05 else 0.066, z1), r, 0.007, k=0.008)
    for sg in (1, -1):
        a0 = h(0.070 * sg, 0.040, 0.035)
        a1 = h(0.080 * sg, 0.050, -0.045)
        a2 = a1 + v(0, 0, -0.19) + wind * 0.07 + Rc @ v(0.012 * sg, 0.015, 0)
        F.cap("hair", a0, a1, 0.022, 0.019, k=0.01)
        F.cap("hair", a1, a2, 0.019, 0.005, k=0.01)
    # close-up hair: a soft under-layer, then many thin locks in three layers with strand shading
    wk = np.linalg.norm(wind[:2])
    push = nz(v(wind[0], wind[1], 0) + v(0, -1e-3, 0)) * max(0, wk - 0.42) * 2.0
    bk = Rc @ v(0, -1, 0)
    rt = Rc @ v(1, 0, 0)
    L = q.get("hairlen", 0.84)
    n = 9
    rs = np.random.RandomState(7)
    for layer, (cnt, rad, r0, lk, lift) in enumerate(((9, 0.050, 0.036, 0.90, 0.0), (13, 0.066, 0.021, 1.0, 0.010), (11, 0.076, 0.015, 0.80, 0.024))):
        F.grp()
        for i, ph in enumerate(np.linspace(-104, 104, cnt)):
            ph = ph + rs.uniform(-5, 5)
            a0 = ph * D
            sx, cy = np.sin(a0), np.cos(a0)
            ln = L * lk * (1 - 0.16 * abs(ph) / 104) * rs.uniform(0.86, 1.06)
            sd_, wv, cu = rs.uniform(0, 6), rs.uniform(0.04, 0.10), rs.uniform(-0.22, 0.22)
            p0 = h(sx * rad * 0.95, -0.012 - cy * (rad + 0.004), 0.052 + 0.012 * layer - 0.02 * abs(sx))
            c0 = h(sx * 0.022, 0.012 - cy * 0.030, 0.118 + 0.004 * layer)
            m0 = h(sx * (rad * 0.80), -0.010 - cy * (rad * 0.86), 0.098 + 0.006 * layer)
            F.cap("hair", c0, m0, r0 * 0.55, r0 * 0.85, k=0.004, det=6, dv=sd_)
            F.cap("hair", m0, p0, r0 * 0.85, r0, k=0.004, det=6, dv=sd_)
            for j in range(n):
                k = (j + 1) / n
                u = (
                    v(0, 0, -1) * (1 - 0.35 * min(1, np.linalg.norm(push) * 0.4) * k)
                    + bk * (0.60 * (1 - k) ** 1.6 + 0.07 + lift)
                    + rt * sx * (0.62 * (1 - k) ** 2.2 + 0.05)
                    + push * k**1.2 * 0.95
                    + rt * (np.sin(t * 6.283 - k * 2.6 + i * 0.35) * wv + np.sin(k * 5 + sd_) * wv * 1.6 + cu * k**2.5)
                    + bk * np.cos(t * 6.283 - k * 2.2 + i * 0.6) * 0.05 * k
                )
                e = p0 + nz(u) * ln / n
                if e[2] < 0.05:
                    e[2] = 0.05
                f = lambda x: r0 * (1 + 0.25 * np.sin(x * np.pi)) * (1 - max(0, x - 0.40) / 0.60 * 0.86)
                F.cap("hair", p0, e, f(j / n), f(k), k=0.004, det=6, dv=sd_)
                p0 = e
    # back armour only the close camera shows: calf shells, hamstring plates, heel blocks
    for s in "RL":
        hp, k_, a = J[s + "P"], J[s + "K"], J[s + "A"]
        d = nz(k_ - hp)
        fw = nz(np.cross(np.cross(d, Rp @ v(0, 1, 0.1)), d))
        F.grp()
        F.box("shell", hp + (k_ - hp) * 0.52 - fw * 0.040, frame(-d, fw), (0.046, 0.032, 0.095), 0.022, tp=0.24, det=3, dv=0.10)
        F.grp()
        F.box("steel", hp + (k_ - hp) * 0.86 - fw * 0.030, frame(-d, fw), (0.034, 0.022, 0.022), 0.010)
        d2 = nz(a - k_)
        fw2 = nz(np.cross(np.cross(d2, Rp @ v(0, 1, 0.1)), d2))
        R2 = frame(-d2, fw2)
        F.grp()
        F.box("plate", k_ + (a - k_) * 0.40 - fw2 * 0.040, R2, (0.046, 0.030, 0.100), 0.024, tp=0.20, det=1, dv=0.74)
        F.grp()
        F.box("glow", k_ + (a - k_) * 0.36 - fw2 * 0.071, R2, (0.006, 0.006, 0.045), 0.004)
        F.grp()
        F.box("steel", k_ + (a - k_) * 0.74 - fw2 * 0.030, R2, (0.016, 0.016, 0.075), 0.010, det=2, dv=4)
        yw, pt = J[s + "T"]
        Rf = rotv((0, 0, 1), yw * D) @ rotv((1, 0, 0), pt * D)
        F.grp()
        F.box("frame", a + Rf @ v(0, -0.062, -0.045), Rf, (0.034, 0.028, 0.036), 0.012)
        F.box("trim", a + Rf @ v(0, -0.088, -0.030), Rf, (0.020, 0.006, 0.010), 0.004)
    # seat and lower back
    F.grp()
    F.box("plate", p(0, -0.082, 0.020), Rp, (0.070, 0.030, 0.040), 0.020, tp=-0.2, det=3, dv=0.08)
    J["tip"] = J["RH"] + nz(J["RH"] - J["RE"]) * (0.55 if q.get("blade", 0) > 0.5 else 0.08)
    J["mid"] = J["RH"]
    return F, J


def mats(d):
    return [(n,) + tuple(x) for n, x in d]


PAL = {
    "sA": [
        ("frame", "#0e1016", "#2b3039", "#5d6673", 0.1, 0),
        ("plate", "#25242a", "#8d8a84", "#e4dfd2", 0.18, 0),
        ("steel", "#14171f", "#4c5665", "#a9b6c4", 0.42, 0),
        ("sheath", "#0c0c12", "#26262f", "#6a6a78", 0.45, 0),
        ("brass", "#2a1c14", "#8a6a3c", "#e0c07c", 0.5, 0),
        ("cloth", "#1f080d", "#6e2023", "#a63c33", 0, 0),
        ("wrap", "#14100f", "#4a3a34", "#8a7565", 0, 0),
        ("blade", "#2c3b4c", "#93a9ba", "#f2fafc", 0.9, 0),
        ("glow", "#2a7d92", "#6fdcec", "#e8ffff", 0, 1),
    ],
    "sB": [
        ("frame", "#0f0e10", "#312c2c", "#665c58", 0.1, 0),
        ("plate", "#1c0f12", "#6a2a2a", "#c86a4a", 0.2, 0),
        ("steel", "#15151a", "#54525a", "#b2aca8", 0.42, 0),
        ("sheath", "#0c0c12", "#26262f", "#6a6a78", 0.45, 0),
        ("brass", "#2a2018", "#97805a", "#ecd9a4", 0.5, 0),
        ("cloth", "#0d1017", "#2b3345", "#5d6c86", 0, 0),
        ("wrap", "#14100f", "#4a3a34", "#8a7565", 0, 0),
        ("blade", "#3a3532", "#ab9f90", "#fbf5e6", 0.9, 0),
        ("glow", "#93501a", "#f2a840", "#fff0c0", 0, 1),
    ],
    "vA": [
        ("frame", "#0d1015", "#2a3038", "#616c78", 0.15, 0),
        ("steel", "#161b22", "#5f6b78", "#c0ccd4", 0.4, 0),
        ("trim", "#2a180a", "#96692c", "#e2b566", 0.3, 0),
        ("plate", "#09181c", "#2b5c62", "#78b0ac", 0.14, 0),
        ("shell", "#2a2a31", "#9d9a96", "#f0ebe0", 0.12, 0),
        ("sash", "#2a120c", "#94512a", "#d8904e", 0, 0),
        ("skin", "#4a2a28", "#c39480", "#f3d3c0", 0, 0),
        ("lip", "#4a1e20", "#9a5048", "#c07a6c", 0, 0),
        ("lash", "#140c10", "#2a1a1e", "#4a3034", 0, 0),
        ("hair", "#180809", "#6c2a1e", "#b85c3e", 0.16, 0),
        ("eye", "#a8661c", "#f0a83c", "#ffd484", 0, 1),
        ("glow", "#a05a14", "#f0a83c", "#fff0b8", 0, 1),
        ("energy", "#a05a14", "#ffc860", "#fffbe0", 0, 1),
    ],
    "vB": [
        ("frame", "#100e12", "#2e2a31", "#645e6a", 0.15, 0),
        ("steel", "#1b1a1f", "#6c6872", "#cdc8cc", 0.4, 0),
        ("trim", "#16141a", "#4a4854", "#8e8a98", 0.3, 0),
        ("plate", "#1a0b14", "#5c2a40", "#a8607a", 0.14, 0),
        ("shell", "#1c1c22", "#5c5a62", "#a8a4a8", 0.12, 0),
        ("sash", "#101318", "#343b46", "#6d7682", 0, 0),
        ("skin", "#33201c", "#a87c66", "#dcb49c", 0, 0),
        ("lip", "#3a1618", "#7e3c3c", "#a86058", 0, 0),
        ("lash", "#100a0c", "#221618", "#40282c", 0, 0),
        ("hair", "#22222a", "#8a8892", "#e4e0e0", 0.14, 0),
        ("eye", "#8a1c24", "#ff6a5a", "#ffe0d0", 0, 1),
        ("glow", "#8a1c24", "#f0504a", "#ffd8c0", 0, 1),
        ("energy", "#8a1c24", "#ff7a5a", "#fff0e0", 0, 1),
    ],
}
FIG = {"striker": striker, "vex": vex}


def sprite(kind, q, pal, yaw, S=48, W=150, H=150, oy=None, t=0, tilt=40, ss=4, outline=True, z=0):
    pl = PAL[pal]
    F, J = FIG[kind](q, t, pl)
    arr = np.array(F.p)
    order = np.argsort(arr["grp"], kind="stable")
    arr = arr[order]
    th = yaw * D
    R = np.array([[np.sin(th), np.cos(th), 0], [-np.cos(th), np.sin(th), 0], [0, 0, 1]])
    arr = arr.copy()  # char right / forward -> world
    for f in ("c", "a", "b", "bc", "n"):
        arr[f] = arr[f] @ R.T
    ax = arr["ax"].reshape(-1, 3, 3) @ R.T
    arr["ax"] = ax.reshape(-1, 9)
    for f in ("c", "a", "b", "bc"):
        arr[f][:, 2] += z
    n = len(pl)
    rn = np.full(n, 6, np.int32)
    rp = np.zeros((n, 8, 4), np.uint8)
    mp = np.zeros((n, 4), np.float32)
    for i, (nm, d, m, h, me, em) in enumerate(pl):
        rp[i, :, :3] = ramp(d, m, h)
        mp[i] = (me, em, 0, 0)
    out = np.zeros((H, W, 4), np.uint8)
    dep = np.zeros((H, W), np.float32)
    ids = np.zeros((H, W), np.int32)
    oy = H - 22 if oy is None else oy
    L = np.array(nz((-0.52, -0.42, 0.78)), np.float32)
    f = lambda a: a.ctypes.data_as(ctypes.c_void_p)
    arr = np.ascontiguousarray(arr)
    lib.render(
        f(arr),
        len(arr),
        W,
        H,
        ss,
        ctypes.c_float(S),
        ctypes.c_float(W / 2),
        ctypes.c_float(oy),
        ctypes.c_float(tilt * D),
        f(L),
        f(rn),
        f(rp),
        f(mp),
        f(out),
        f(dep),
        f(ids),
    )
    if outline:
        out = lines(out, dep, ids, rp, mp)
    w2 = lambda a: (
        lambda b: (
            W / 2 + b[0] * S,
            oy - (b[1] * np.sin(tilt * D) + (b[2] + z) * np.cos(tilt * D)) * S,
            b[1] * np.cos(tilt * D) - (b[2] + z) * np.sin(tilt * D),
        )
    )(R @ np.asarray(a))
    J["px"] = w2
    return out, J


def lines(out, dep, ids, rp, mp):
    H, W = dep.shape
    a = out[..., 3] > 0
    o = out.copy()
    mt = np.where(ids >= 0, (ids >> 12) & 255, 0)
    pad = lambda m, dy, dx: np.roll(np.roll(m, dy, 0), dx, 1)
    # inner contours: darken the farther side of a depth step
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        nb = pad(dep, dy, dx)
        m = a & pad(a, dy, dx) & (dep - nb > 0.075) & (mp[mt.clip(0), 1] == 0)
        ys, xs = np.nonzero(m)
        o[ys, xs, :3] = (rp[mt[ys, xs], 0, :3] * 0.92).astype(np.uint8)
    # silhouette: one dark pixel outside, tinted by the material it borders
    e = np.zeros((H, W), bool)
    col = np.zeros((H, W, 3), float)
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        m = ~a & pad(a, dy, dx) & ~e
        src = pad(mt, dy, dx)
        ys, xs = np.nonzero(m)
        col[ys, xs] = rp[src[ys, xs], 0, :3] * 0.45
        e |= m
    o[e, :3] = col[e]
    o[e, 3] = 255
    return o
