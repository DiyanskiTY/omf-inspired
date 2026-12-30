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


_tables = {}  # id of a list of keys -> the list (kept, so the id stays its own), ticks, entries, numbers


def _table(keys):
    if id(keys) not in _tables:
        names = [n for n in keys[0][1] if keys[0][1][n] is not None]
        rows = [np.concatenate([np.atleast_1d(np.asarray(q[n], float)) for n in names]) for _, q in keys]
        _tables[id(keys)] = keys, np.array([k for k, _ in keys], float), names, np.array(rows)
    return _tables[id(keys)][1:]


def through(keys, t):
    """The pose at tick t on a smooth way through (tick, pose) keys. It never swings past a key."""
    ts, names, rows = _table(keys)
    i = int(np.clip(np.searchsorted(ts, t, "right") - 1, 0, len(ts) - 2))
    h = np.diff(ts)
    slope = np.diff(rows, axis=0) / h[:, None]

    def speed(j):
        if j == 0 or j == len(ts) - 1:
            return np.zeros(rows.shape[1])
        a, b = slope[j - 1], slope[j]
        same = a * b > 0
        w1, w2 = 2 * h[j] + h[j - 1], h[j] + 2 * h[j - 1]
        return np.where(same, (w1 + w2) / (w1 / np.where(same, a, 1) + w2 / np.where(same, b, 1)), 0)

    k = float(np.clip((t - ts[i]) / h[i], 0, 1))
    row = (
        (2 * k**3 - 3 * k**2 + 1) * rows[i]
        + (k**3 - 2 * k**2 + k) * h[i] * speed(i)
        + (3 * k**2 - 2 * k**3) * rows[i + 1]
        + (k**3 - k**2) * h[i] * speed(i + 1)
    )
    out, c = {}, 0
    for n in names:
        size = np.size(keys[0][1][n])
        out[n] = tuple(row[c : c + size]) if np.ndim(keys[0][1][n]) else float(row[c])
        c += size
    return out


# In a move the body goes hips first, blade last. How many ticks a part runs ahead of the sword hand (below zero:
# behind it). The hand and the blade themselves stay on their ticks, so a cut lands when the rules say.
HIPS, CHEST, TRAILING = 1.5, 0.75, -1.0
AHEAD = {**dict.fromkeys(("pel", "py", "pp", "pr"), HIPS), **dict.fromkeys(("cy", "cp", "cr"), CHEST), **dict.fromkeys(("LH", "LE", "hp", "hr"), TRAILING)}
TWIST = 25  # degrees the hips turn ahead of a spinning body at most


def flowing(keys, t, order=AHEAD):
    """The pose at tick t with the parts of the body following one another."""
    end = keys[-1][0]
    at_ = lambda ahead: through(keys, float(np.clip(t + ahead * min(1, t / 3, (end - t) / 3), 0, end)))
    q = at_(0)
    early = {ahead: at_(ahead) for ahead in set(order.values())}
    looks = early[TRAILING]
    looks = looks["py"] + 0.7 * looks["cy"] + looks["hy"]
    twist = float(np.clip(early[HIPS]["spin"] - q["spin"], -TWIST, TWIST))
    q.update({n: early[ahead][n] for n, ahead in order.items()})
    q["py"] += twist
    q["cy"] -= twist / 2
    q["hy"] = looks - q["py"] - 0.7 * q["cy"]
    return q


def streaks(m):
    """The ticks in which a move's blade or foot leaves a streak, and how many ticks of it stay in sight."""
    s = m["n"][0]
    return (m["cuts"], m["span"]) if "cuts" in m else ([(s * 0.80, s + 3.6)], 4.0)


def at(m, t):
    """pose at tick t after the press (60 Hz): startup, active, recovery"""
    if "keys" in m:
        q = flowing(m["keys"], t, m.get("ahead", AHEAD))
        if q.get("held", 0) > 0:  # the sword stays in its sheath whatever the hips do
            for n, x in in_sheath(q).items():
                q[n] = tuple(np.array(q[n]) * (1 - q["held"]) + np.array(x) * q["held"])
        if q.get("grip", 0) > 0:  # the second hand stays on the grip
            held = np.array(q["RH"]) - nz(q["sw"]) * 0.17
            q["LH"] = tuple(np.array(q["LH"]) * (1 - q["grip"]) + held * q["grip"])
        for s, spot, first, last in m.get("planted", ()):  # the foot stays on its spot of the arena while the move carries her on
            on = float(np.clip(min(t - first, last - t) + 1, 0, 1))
            x, y, z = q[s + "F"]
            up = np.radians(max(-q[s + "p"], 0))  # on tiptoe it is the toe that stays, not the ankle
            y0, z0 = spot - m["travelled"](t) + TOE[0] * (1 - np.cos(up)) - TOE[1] * np.sin(up), TOE[0] * np.sin(up) + TOE[1] * (1 - np.cos(up))
            q[s + "F"] = (x, y * (1 - on) + y0 * on, z * (1 - on) + z0 * on)
        return q
    s, a, r = m["n"]
    idle = m.get("stance", V_idle)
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
    b, f = dict(m["c"]), dict(m["f"])
    e = dict(idle, spin=round(f["spin"] / 360) * 360)
    if not m.get("trail") and t < s + a:
        return b
    if m.get("seq") and t < s + 2.4:
        return b
    t0 = s + (2.4 if m.get("seq") else a if not m.get("trail") else 0.6)
    t1 = t0 + 4.7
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
    o, J = sprite(kind, q, pal, yaw, S=S, W=W, H=H, oy=oy, t=t, tilt=tilt)
    a = o[..., 3] > 0
    nb = sum(np.roll(np.roll(a, dy, 0), dx, 1).astype(int) for dy in (-1, 0, 1) for dx in (-1, 0, 1))
    o[(nb <= 2)] = 0
    return Image.fromarray(o), J, W / 2, oy


def trail(kind, m, t, pal, yaw, S, tilt=40, thick=0.55):
    """ribbon swept by the blade tip over the last few ticks -> (behind, front) polygons"""
    cuts, span = streaks(m)
    start, end = next((c for c in reversed(cuts) if c[0] < t), cuts[0])[:2]
    t0, t1 = max(start, t - span), min(t, end)
    if t1 <= t0 or t > end + 4.5:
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
    """The joints of a pose, with the outer and inner end of the streak its strike leaves."""
    J = body(q)
    limb = m.get("strikes", ("",))[0]
    if m.get("edge"):  # the blade out of her forearm
        s = limb[0]
        J["tip"], J["mid"] = (J[s + "H"] + nz(J[s + "H"] - J[s + "E"]) * far for far in (0.57 * m["edge"], 0.10))
    elif limb in ("LH", "RH"):
        J["tip"] = J["mid"] = J[limb] + nz(J[limb] - J[limb[0] + "E"]) * (0.10 - m.get("bare", 0))
    elif limb == "RK":
        J["tip"] = J["mid"] = J["RK"] + nz(J["RK"] - J["RP"]) * 0.05
    elif limb == "RE":
        J["tip"] = J["RE"] + nz(J["RE"] - J["RS"]) * 0.06
        J["mid"] = J["RS"] * 0.75 + J["RE"] * 0.25
    elif limb == "RA" or m.get("trail") == "foot":
        J["tip"] = J["RA"] + nz(J["RA"] - J["RK"]) * 0.12
        J["mid"] = J["RA"] * 0.45 + J["RK"] * 0.55
        J["mid"] += (J["RP"] - J["mid"]) * m.get("broad", 0)  # more of the leg cuts
    elif kind == "striker":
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
    th = yaw * D
    turn, shift = whole(q)
    R = np.array([[np.sin(th), np.cos(th), 0], [-np.cos(th), np.sin(th), 0], [0, 0, 1]])

    def f(p):
        b = R @ (turn @ np.asarray(p) + shift)
        return (b[0] * S, -(b[1] * np.sin(tilt * D) + b[2] * np.cos(tilt * D)) * S), b[1]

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
