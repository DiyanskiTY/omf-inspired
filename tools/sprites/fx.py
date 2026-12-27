from poses import *
from PIL import Image, ImageDraw

TR = {
    "sA": ("#2b5f7a", "#8fd0e0", "#f4fdff"),
    "sB": ("#8a4a1c", "#eeb866", "#fff8e0"),
    "vA": ("#8a4a14", "#f2b04a", "#fff6d8"),
    "vB": ("#7a1c24", "#f0685a", "#ffe6da"),
}


def rgb(h, a=255):
    return tuple(int(x) for x in hx(h)) + (a,)


def at(m, t):
    """pose at tick t after the press (60 Hz): startup, active, recovery"""
    s, a, r = m["n"]
    idle = S_idle if m["k"] == "striker" else V_idle
    st = dict(MV[m["s"]]["f"], spin=0) if m.get("s") else idle
    ease = lambda k, p=2: 1 - (1 - min(1, max(0, k))) ** p
    if t <= 0:
        return dict(st)
    if not m.get("seq") and t < s * 0.55:
        return lerpq(st, m["w"], ease(t / (s * 0.55)))
    if m.get("seq"):
        K = [(s * 0.36, m["w"])] + [(s * a_, b_) for a_, b_ in m["seq"]] + [(s + 0.8, m["c"])]
        if t < K[0][0]:
            return lerpq(st, m["w"], ease(t / K[0][0]))
        for (t_a, qa), (t_b, qb) in zip(K, K[1:]):
            if t < t_b:
                return lerpq(qa, qb, (t - t_a) / (t_b - t_a))
    if t < s * 0.62:
        return dict(m["w"])
    if t < s * 0.86:
        return lerpq(m["w"], m["m"], ((t - s * 0.62) / (s * 0.24)) ** 1.3)
    if t < s + 0.6:
        return lerpq(m["m"], m["c"], (t - s * 0.86) / (s * 0.14 + 0.6))
    if m.get("multi") and t < s + a:
        return dict(m["c"], spin=360 * (t - s) / m["multi"])
    b = dict(m["c"], spin=m["c"]["spin"] + (360 * a / m["multi"] if m.get("multi") else 0))
    f = dict(m["f"], spin=m["f"]["spin"] + (b["spin"] if m.get("multi") else 0))
    e = dict(idle, spin=round(f["spin"] / 360) * 360)
    if m["k"] == "vex" and not m.get("trail") and t < s + a:
        return b
    if m.get("seq") and t < s + 2.4:
        return b
    t0 = s + (
        2.4 if m.get("seq") else a if (m["k"] == "vex" and not m.get("trail")) or m.get("multi") else 0.6
    )
    t1 = t0 + 3.2 + (1.5 if m["k"] == "vex" else 0)
    if t < t1:
        return lerpq(b, f, ease((t - t0) / (t1 - t0), 1.6))
    t2 = s + a + r * 0.42
    if t < t2:
        return f
    k = min(1, (t - t2) / (s + a + r - t2))
    return lerpq(f, e, k * k * (3 - 2 * k))


def fighter(kind, q, pal, yaw, S, t=0, tilt=40):
    W, H = int(S * 4.4), int(S * 4.6)
    oy = int(S * 3.3)
    o, J = sprite(kind, q, pal, yaw + q.get("spin", 0), S=S, W=W, H=H, oy=oy, t=t, z=q.get("z", 0), tilt=tilt)
    a = o[..., 3] > 0
    nb = sum(np.roll(np.roll(a, dy, 0), dx, 1).astype(int) for dy in (-1, 0, 1) for dx in (-1, 0, 1))
    o[(nb <= 2)] = 0
    return Image.fromarray(o), J, W / 2, oy


def trail(kind, m, t, pal, yaw, S, tilt=40, span=3.4, thick=0.55):
    """ribbon swept by the blade tip over the last few ticks -> (behind, front) polygons"""
    s, a, r = m["n"]
    t0 = max(s * 0.80, t - span)
    t1 = min(t, s + (a if m.get("multi") else 0.6 + 3.0))
    if t1 <= t0 or t > s + a + 4.5:
        return [], []
    n = max(4, int((t1 - t0) * 5))
    pts = []
    for i in range(n + 1):
        tt = t0 + (t1 - t0) * i / n
        q = at(m, tt)
        Fg, J = joints(kind, q, m)
        pts.append(proj(J, q, yaw, S, tilt))
    B, Fr = [], []
    c = TR[pal]
    fade = max(0, 1 - (t - t1) / 4.5)
    for i in range(n):
        k = (i + 1) / n
        w0, w1 = thick * ((i) / n) ** 1.1 * fade, thick * ((i + 1) / n) ** 1.1 * fade
        (p0, m0, d0), (p1, m1, d1) = pts[i], pts[i + 1]
        L = B if (d0 + d1) / 2 > 0.12 else Fr
        q = lambda x, y, w: (x[0] + (y[0] - x[0]) * w, x[1] + (y[1] - x[1]) * w)
        L.append([p0, p1, q(p1, m1, w1), q(p0, m0, w0), rgb(c[0], int(150 * k))])
        L.append([p0, p1, q(p1, m1, w1 * 0.52), q(p0, m0, w0 * 0.52), rgb(c[1], int(235 * k + 20))])
        L.append([p0, p1, q(p1, m1, w1 * 0.20), q(p0, m0, w0 * 0.20), rgb(c[2], 255 if k > 0.3 else 0)])
    key = lambda x: 0
    return B, Fr


def joints(kind, q, m={}):
    J = body(q)
    if m.get("trail") == "foot":
        J["tip"] = J["RA"] + nz(J["RA"] - J["RK"]) * 0.12
        J["mid"] = J["RA"] * 0.45 + J["RK"] * 0.55
        return None, J
    if kind == "striker":
        sd = nz(q["sw"])
        g = J["RH"]
        J["tip"] = g + sd * 0.99
        J["mid"] = g + sd * 0.18
    else:
        d = nz(J["RH"] - J["RE"])
        J["tip"] = J["RH"] + d * 0.62
        J["mid"] = J["RH"] + d * 0.02
    return None, J


def proj(J, q, yaw, S, tilt, only=None):
    th = (yaw + q.get("spin", 0)) * D
    R = np.array([[np.sin(th), np.cos(th), 0], [-np.cos(th), np.sin(th), 0], [0, 0, 1]])
    z = q.get("z", 0)

    def f(p):
        b = R @ np.asarray(p)
        return (b[0] * S, -(b[1] * np.sin(tilt * D) + (b[2] + z) * np.cos(tilt * D)) * S), b[1]

    if only is not None:
        return f(only)
    (a, da), (b, _) = f(J["tip"]), f(J["mid"])
    return a, b, da


def poly(im, ps, ox, oy):
    for order in range(3):
        l = Image.new("RGBA", im.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(l)
        for a, b, c, e, col in ps[order::3]:
            if col[3] > 0:
                d.polygon([(round(ox + x), round(oy + y)) for x, y in (a, b, c, e)], fill=col)
        im.alpha_composite(l)
