"""DRAFT, not used by the game: the four arena designs the owner chose from (DECISIONS #72). Orbit was built,
see ../orbit.py; Rooftop, Foundry and Moon temple can follow. arena_looks.gd next to this builds what stands around them.
Floors and walls: flat tones, our own patterns. paint.py [roof foundry temple orbit]
Writes <name>_floor.png (alpha: 255 solid, 128 gives light, 0 see-through) and <name>_wall.png."""
import sys, os
import numpy as np
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../target/looks/arenas/art")
os.makedirs(OUT, exist_ok=True)
N, SIZE = 2048, 30.0
PX = SIZE / N
X, Z = (a.astype(np.float32) for a in np.meshgrid((np.arange(N) + 0.5) * PX - SIZE / 2, (np.arange(N) + 0.5) * PX - SIZE / 2))
R, A = np.hypot(X, Z), np.arctan2(X, Z)

def hexa(h): return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)
def ramp(d, m, l): # six flat tones, like the fighters
    d, m, l = map(hexa, (d, m, l)); k = np.linspace(0, 1, 6)[:, None]
    return np.where(k < .5, d + (m - d) * k * 2, m + (l - m) * (k - .5) * 2)
def noise(cell, seed, x=X, z=Z): # smooth, 0 to 1
    r = np.random.default_rng(seed).random((256, 256), np.float32); u, v = x / cell + 90.3, z / cell + 90.7
    i, j = np.floor(u).astype(int), np.floor(v).astype(int); f, g = u - i, v - j; f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    a = lambda p, q: r[(i + p) % 256, (j + q) % 256]
    return (a(0, 0) * (1 - f) + a(1, 0) * f) * (1 - g) + (a(0, 1) * (1 - f) + a(1, 1) * f) * g
def clouds(cell, seed, x=X, z=Z): return (noise(cell, seed, x, z) + .5 * noise(cell / 2.1, seed + 1, x, z) + .25 * noise(cell / 4.3, seed + 2, x, z)) / 1.75
def pick(i, j, seed): # one number per tile, 0 to 1
    return np.random.default_rng(seed).random((512, 512))[np.mod(i, 512).astype(int), np.mod(j, 512).astype(int)]

class Floor:
    def __init__(s, ramps, base=0, tone=2.2):
        s.ramps = np.array([ramp(*r) for r in ramps]); s.m = np.full((N, N), base); s.t = np.full((N, N), float(tone)); s.a = np.full((N, N), 255)
    def put(s, where, m=None, tone=None, add=0., alpha=None):
        if m is not None: s.m[where] = m
        if tone is not None: s.t[where] = tone if np.isscalar(tone) else tone[where]
        s.t[where] += add if np.isscalar(add) else add[where]
        if alpha is not None: s.a[where] = alpha
    def plates(s, w, h, seam=.03, vary=.8, seed=1, where=None, shift=0., bevel=.05, x=X, z=Z):
        """Tiles w x h metres: a dark seam, a lit and a shaded edge, each its own tone."""
        where = np.ones((N, N), bool) if where is None else where
        j = np.floor(z / h); u = x + shift * w * np.mod(j, 2); i = np.floor(u / w); du, dz = u - i * w, z - j * h
        s.t[where] += ((pick(i, j, seed) - .5) * vary)[where]
        s.put(where & ((du < seam + bevel) | (dz < seam + bevel)), add=.9)
        s.put(where & ((du > w - bevel) | (dz > h - bevel)), add=-.9)
        s.put(where & ((du < seam) | (dz < seam)), tone=0)
        return i, j, du, dz
    def scratches(s, count, seed, long=1.2, add=.8):
        g = np.random.default_rng(seed)
        for _ in range(count):
            x, z, a, l = *g.uniform(-14.5, 14.5, 2), g.uniform(0, 6.28), g.uniform(.2, long); n = int(l / PX)
            k = np.arange(n) * PX; c = ((x + np.cos(a) * k + 15) / PX).astype(int), ((z + np.sin(a) * k + g.uniform(-.1, .1) * k * k + 15) / PX).astype(int)
            ok = (c[0] >= 0) & (c[0] < N) & (c[1] >= 0) & (c[1] < N); s.t[c[1][ok], c[0][ok]] += add * g.choice([-1, 1])
    def save(s, name):
        t = np.clip(np.round(s.t), 0, 5).astype(int); rgb = s.ramps[s.m, t]
        Image.fromarray(np.dstack([rgb, s.a]).astype(np.uint8), "RGBA").save(f"{OUT}/{name}_floor.png")

def ring(r, w): return np.abs(R - r) < w / 2
def star(points, r0, r1, turn=0.): # a star of blades: long points, hollow sides
    k = np.abs((A + turn) / (2 * np.pi) * points % 1 - .5) * 2 # 1 on the points
    return R < r0 + (r1 - r0) * np.maximum(k, 0) ** 5
def slots(u, pitch, open_): return np.mod(u, pitch) < open_

def roof():
    f = Floor([("#13181f", "#2a313b", "#4b5663"), ("#0f141b", "#212932", "#3a4654"), ("#1c1e2b", "#4b4f62", "#8c90a8"), ("#0f1220", "#23253c", "#5a4f7a"), ("#1a1611", "#4d4230", "#86744c"), ("#1d1430", "#5a2a6a", "#a550ac")], tone=2.4)
    edge = np.maximum(np.abs(X), np.abs(Z))
    walk = edge > 12.4
    f.plates(4.96, 4.96, seam=.05, vary=.7, seed=3, where=~walk, x=X + 12.4, z=Z + 12.4)
    f.t += (clouds(5, 11) - .5) * 1.6 + (clouds(.8, 14) - .5) * .9
    f.put(walk, m=1, tone=2.2); f.plates(1.24, 1.24, seam=.03, vary=1., seed=5, where=walk)
    for d in ((.12, .12), (1.12, .12), (.12, 1.12), (1.12, 1.12)): # bolts
        f.put(walk & (np.hypot(np.mod(X, 1.24) - d[0], np.mod(Z, 1.24) - d[1]) < .035), tone=4)
    f.put(np.abs(edge - 12.4) < .07, m=1, tone=0); f.put(np.abs(edge - 12.52) < .05, m=1, tone=4)
    worn = clouds(.35, 21) > .36
    f.put((np.abs(edge - 14.2) < .22) & (np.mod(X + Z, 1.0) < .5) & worn, m=4, tone=2.6)
    # the landing mark in the middle, worn paint
    paint = (ring(6.2, .42) & (np.abs(np.mod(A / (np.pi / 2), 1) - .5) > .07)) | (ring(5.6, .10)) | (star(4, .55, 4.4) & ~star(4, .30, 3.6)) | (star(4, .1, 2.6, np.pi / 4) & (R > 1.7))
    f.put(paint & (clouds(.5, 33) > .33), m=2, tone=2.7, add=(clouds(1.4, 35) - .5) * 2)
    f.put(R < .5, m=1, tone=1); f.put(ring(.5, .08), m=1, tone=4)
    # two skylights: glass over the lit floors below
    for s in (-1, 1):
        u, v = X - s * 9.3, Z; box = (np.abs(u) < 1.25) & (np.abs(v) < 5.6)
        f.put((np.abs(u) < 1.55) & (np.abs(v) < 5.9), m=1, tone=3.2); f.put((np.abs(u) < 1.40) & (np.abs(v) < 5.75), m=1, tone=.6)
        bars = (np.abs(np.mod(v + 5.6, 1.4) - .7) > .64) | (np.abs(u) < .06)
        f.put(box & ~bars, alpha=0); f.put(box & bars, m=1, tone=3)
    # drains
    for x, z in ((-5, 9.6), (5, -9.6), (9.6, 9.6), (-9.6, -9.6)):
        b = (np.abs(X - x) < .7) & (np.abs(Z - z) < .7); f.put(b, m=1, tone=3); f.put(b & (np.abs(X - x) < .6) & (np.abs(Z - z) < .6) & slots(X, .16, .09), m=1, tone=0)
    # rain that stays in the dips and holds the sign light
    wet = clouds(3.4, 47); solid = f.a == 255
    pool = (wet > .66 + .10 * (R < 7.5)) & solid & (edge < 14.4); f.put(pool, m=3, tone=1.6, add=(noise(2.2, 51, X, Z * .35) - .5) * 4.4)
    f.put((np.abs(wet - .66 - .10 * (R < 7.5)) < .005) & solid & (edge < 14.4), m=3, tone=3.6)
    q = noise(.75, 58, X * .22, Z) * .8 + noise(.16, 59, X * .10, Z) * .2; f.put(pool & (q > .66), m=5, tone=1.6); f.put(pool & (q > .74), m=5, tone=2.7)
    for x in (-12, 12):
        for z in (-12, 12): d = np.hypot(X - x, Z - z); f.put((d < 6.5) & solid, add=.45); f.put((d < 4.6) & solid, add=.45); f.put((d < 2.6) & solid, add=.4)
    f.put((R < 8.6) & solid, add=.35)
    f.scratches(260, 7); f.save("roof")

def foundry():
    f = Floor([("#101214", "#2a2d31", "#4d5156"), ("#0b0c0e", "#1d1f23", "#383b41"), ("#16110f", "#3a2a23", "#6a4a3a"), ("#161514", "#403d39", "#736c61")], tone=2.3)
    f.plates(3.0, 3.0, seam=.045, vary=1.1, seed=2, shift=.5, x=X + 15, z=Z + 15)
    a, b = (X + Z) / 1.4142, (X - Z) / 1.4142 # tread plate
    k = np.mod(np.floor(a / .22) + np.floor(b / .22), 2); u, v = np.mod(a, .22) - .11, np.mod(b, .22) - .11
    tread = np.where(k > 0, (np.abs(u) < .022) & (np.abs(v) < .075), (np.abs(v) < .022) & (np.abs(u) < .075)); f.put(tread, add=.8)
    j = np.floor((Z + 15) / 3); u, v = np.mod(X + 15 + 1.5 * np.mod(j, 2), 3), np.mod(Z + 15, 3)
    for p in (.2, 1.5, 2.8):
        for q in (.2, 2.8): f.put(np.hypot(u - p, v - q) < .055, tone=4.2); f.put(np.hypot(u - p - .03, v - q - .03) < .03, add=-1.6)
    f.t += (clouds(4, 12) - .5) * 2.2
    # the turntable: wedges, a toothed rim, and a grate all round it
    n = 16; w = A / (2 * np.pi) * n; du = (np.mod(w, 1)) * R * 2 * np.pi / n
    disc = R < 6.6; f.put(disc, m=1, tone=3.3, add=(pick(np.floor(w), np.floor(R / 2.2), 8) - .5) * 1.3 + (clouds(2.5, 19) - .5) * 1.6)
    f.put(disc & (R > 1.7) & ((du < .05) | (np.mod(R, 2.2) < .05)), m=1, tone=0); f.put(disc & (R > 1.7) & (((du > .05) & (du < .10)) | ((np.mod(R, 2.2) > .05) & (np.mod(R, 2.2) < .10))), m=1, tone=4)
    teeth = 6.95 + .18 * np.clip(np.cos(A * 48) * 3, -1, 1)
    f.put((R > 6.6) & (R < teeth), m=3, tone=2.6); f.put((R > 6.6) & (R < 6.68), m=3, tone=4.4); f.put((R > 6.52) & (R <= 6.6), m=1, tone=0)
    gap = (R >= teeth) & (R < 7.9); f.put(gap, m=1, tone=.4); hot = gap & (R > 7.25) & (R < 7.8) & (np.mod(A / (2 * np.pi) * 96, 1) > .34); f.put(hot, alpha=0)
    f.put(ring(7.98, .16), m=3, tone=3.6)
    for ax, bx in ((X, Z), (Z, X)): # four channels run to the walls
        c = (np.abs(ax) < .62) & (np.abs(bx) > 8.05); f.put(c, m=1, tone=.8); f.put(c & (np.abs(ax) < .46) & slots(bx, .30, .20), alpha=0)
        f.put((np.abs(np.abs(ax) - .62) < .06) & (np.abs(bx) > 8.05), m=3, tone=3.8)
    f.put(R < 1.7, m=3, tone=2.2, add=(clouds(.9, 23) - .5) * 2); f.put(ring(1.7, .12), m=3, tone=4.4); f.put(ring(1.45, .06), m=3, tone=.5)
    f.put(star(4, .25, 1.4) , m=2, tone=3.1); f.put(R < .28, m=1, tone=.6)
    edge = np.maximum(np.abs(X), np.abs(Z)); f.put(edge > 13.9, m=3, tone=1.9, add=(clouds(1.2, 29) - .5) * 2); f.put(np.abs(edge - 13.9) < .05, m=1, tone=0)
    f.put((edge > 14.1) & (edge < 14.6) & (np.mod(X - Z, 1.2) < .6) & (clouds(.4, 31) > .4), m=2, tone=2.0)
    rust = clouds(2.2, 61) > .745; f.put(rust & (f.a == 255) & (f.t > .6), m=2, add=-.7)
    near = np.minimum(np.minimum(np.abs(X), np.abs(Z)) + 9 * (R < 8), np.abs(R - 7.5)); solid = (f.a == 255) & (f.t > .6)
    for d, k in ((1.7, .4), (1.05, .5)): f.put(solid & (near < d), add=k)
    f.put(solid & (edge > 13.2), add=.5)
    f.scratches(420, 9, long=1.8); f.save("foundry")

def temple():
    f = Floor([("#15191b", "#383f40", "#666f6b"), ("#121719", "#2d3533", "#525d55"), ("#0e1a12", "#24402a", "#4d7444"), ("#0a1418", "#173038", "#3f6f78"), ("#1a1f1c", "#4d5850", "#86927f")], tone=2.6)
    # flagstones of uneven size outside, rings of wedge stones inside
    out = R > 9.6; bend = (clouds(1.7, 5) - .5) * .30
    row = np.floor((Z + bend + 15) / 1.5); wide = 1.6 + 1.3 * pick(row, row * 0, 4); u = X + bend + 15 + pick(row, row * 0 + 1, 4) * 3; i = np.floor(u / wide)
    du, dz = np.mod(u, wide), np.mod(Z + bend + 15, 1.5); gap = np.minimum(np.minimum(du, wide - du), np.minimum(dz, 1.5 - dz))
    f.put(out, add=(pick(i, row, 6) - .5) * 1.9); lit = out & ((du < .11) | (dz < .11)); f.put(lit, add=.8); f.put(out & ((wide - du < .09) | (1.5 - dz < .09)), add=-.8)
    rr = R + bend * .5; b = np.floor(rr / 1.2); n = np.maximum(np.round(b * 5.2 + 5), 1); w = A / (2 * np.pi) * n + b * .37; i = np.floor(w); dw = np.mod(w, 1) * R * 2 * np.pi / n; lw = R * 2 * np.pi / n; dr = np.mod(rr, 1.2)
    gap2 = np.minimum(np.minimum(dw, lw - dw), np.minimum(dr, 1.2 - dr)); f.put(~out, m=1, tone=2.9, add=(pick(i, b, 9) - .5) * 1.7)
    f.put(~out & ((dr > 1.09) | (dw < .09)), add=.8); f.put(~out & ((dr < .09) | (lw - dw < .09)), add=-.8)
    g = np.where(out, gap, gap2); f.put(g < .035, m=1, tone=0)
    f.t += (clouds(3, 15) - .5) * 1.8 + (clouds(.5, 18) - .5) * 1.1
    # a ring of carved signs: strokes cut into a pale band
    band = (R > 6.35) & (R < 7.55); f.put(band, m=4, tone=2.5, add=(clouds(1.3, 25) - .5) * 1.7); f.put(ring(6.35, .09) | ring(7.55, .09), m=1, tone=0); f.put(ring(6.45, .06) | ring(7.45, .06), m=4, tone=4)
    c = A / (2 * np.pi) * 36; k = np.floor(c); u, v = (np.mod(c, 1) - .5) * 1.15, (R - 6.95) / .42; q = lambda s: pick(k, k * 0 + s, 77)
    line = lambda x0, y0, x1, y1: np.abs((u - x0) * (y1 - y0) - (v * .42 - y0) * (x1 - x0)) / np.hypot(x1 - x0, y1 - y0)
    cut = (np.abs(v) < .85) & (((q(1) > .35) & (line(-.2 + .3 * q(2), -.4, -.3 + .5 * q(3), .4) < .038)) | ((q(4) > .3) & (line(-.3, -.3 + .5 * q(5), .3, -.2 + .4 * q(6)) < .034) & (np.abs(u) < .30)) | ((q(7) > .45) & (np.abs(np.hypot(u, v * .42) - .17) < .034)))
    f.put(band & cut, m=1, tone=.4)
    # the middle: three claw marks torn through a round stone
    mid = R < 2.55; f.put(mid, m=4, tone=2.3, add=(clouds(1.1, 27) - .5) * 2); f.put(ring(2.55, .10), m=1, tone=0); f.put(ring(2.42, .06), m=4, tone=4)
    for s in (-.78, 0, .78):
        d = X * .94 + Z * .34 - s - .10 * np.sin(Z * 1.4); long = np.clip(1 - ((Z - s * .3) / (1.75 - abs(s) * .3)) ** 2, 0, 1); f.put(mid & (np.abs(d) < .17 * long), m=1, tone=.3); f.put(mid & (np.abs(d - .17 * long - .02) < .025) & (long > .05), m=4, tone=4.4)
    # moss in the joints, more towards the edge, and grass where stones are gone
    edge = np.maximum(np.abs(X), np.abs(Z)); m = clouds(2.6, 41) + np.clip((edge - 8) / 30, -.1, .3)
    f.put((g < .14) & (m > .56) & ~band, m=2, tone=2.2, add=(noise(.22, 43) - .5) * 2.6)
    f.put((m > .70) & ~band & ~mid, m=2, tone=2.0, add=(noise(.24, 45) - .5) * 2.4 + (noise(.9, 46) - .5) * 2.2)
    # standing water that holds the moon
    wet = clouds(3.1, 87); pool = (wet > .655) & ~band & ~mid; f.put(pool, m=3, tone=1.7, add=(noise(1.8, 52, X * .4, Z) - .5) * 4); f.put((np.abs(wet - .655) < .006) & ~band & ~mid, m=3, tone=3.8)
    crack = np.abs(clouds(2.4, 71) - .5) < .0035; f.put(crack & ~pool, m=1, tone=.2)
    for x in (-15, -5, 5, 15):
        for x0, z0 in ((x, -15), (x, 15), (-15, x), (15, x)):
            d = np.hypot(X - x0, Z - z0); near = (f.t > .5) & (f.m != 3)
            f.put((d < 3.4) & near, add=.4); f.put((d < 2.2) & near, add=.4)
    f.save("temple")

def orbit():
    f = Floor([("#101115", "#24262c", "#42444c"), ("#0a0b0f", "#17191f", "#2e3038"), ("#1f1b16", "#51483b", "#8a7c66"), ("#1a1030", "#4a2f7a", "#9a78d8")], tone=2.7)
    s = 1.55; h = s * np.sqrt(3) / 2 # hexagons, s metres from side to side
    def nearest(ox, oz):
        i, j = np.round((X - ox) / s), np.round((Z - oz) / (2 * h)); return X - ox - i * s, Z - oz - j * 2 * h, i, j
    a, b = nearest(0, 0), nearest(s / 2, h); second = np.hypot(b[0], b[1]) < np.hypot(a[0], a[1])
    dx, dz, i, j = (np.where(second, q, p) for p, q in zip(a, b)); i, j = i * 2 + second, j * 2 + second
    d = s / 2 - np.maximum(np.abs(dx), np.abs(dx) * .5 + np.abs(dz) * np.sqrt(3) / 2) # to the side of the hexagon
    r = np.hypot(X - dx, Z - dz); own = pick(i, j, 12); edge = np.maximum(np.abs(X - dx), np.abs(Z - dz))
    glass = (edge < 13.2) & (r > 3.4) & (((r > 7.7) & (own < .80)) | ((r < 6.3) & (own < .62)))
    f.t += (own - .5) * 1.3; f.put((dz + dx * .5) / .9 > .55, add=-.5)
    f.put(d < .10, add=.7); f.put(d < .045, tone=0)
    f.put(glass & (d < .13), m=2, tone=1.9, add=(clouds(3, 5) - .5) * 2.0); f.put(glass & (d < .035), m=1, tone=0); f.put(glass & (d >= .13) & (d < .165), m=1, tone=0); f.put(glass & (d >= .165), alpha=0)
    # pale inlays that curl out of the middle like the arms of a galaxy
    arm = np.mod((A + 1.05 * np.log(np.maximum(R, .3))) / (2 * np.pi) * 4, 1); wide = .30 / np.maximum(R, .5); arms = (np.abs(arm - .5) < wide * (1.1 - R / 16)) & (R > 1.1) & (R < 13)
    halo = (np.abs(arm - .5) < wide * (1.1 - R / 16) + .10 / np.maximum(R, .5)) & (R > 1.0) & (R < 13)
    f.put(halo, m=1, tone=.3, alpha=255); f.put(arms, m=2, tone=2.5, add=(clouds(1.6, 7) - .5) * 2.4)
    for q, w in ((7.0, .62), (1.35, .30)):
        f.put(ring(q, w + .16), m=1, tone=.2, alpha=255); f.put(ring(q, w), m=2, tone=2.4, add=(clouds(1.9, 9) - .5) * 2.0); f.put(ring(q + w / 2 - .05, .07), m=2, tone=4.3)
        f.put(ring(q, w) & (np.mod(A / (2 * np.pi) * (56 if q > 2 else 12), 1) < .05), m=1, tone=.4)
    f.put(ring(7.0, .10) & (np.mod(A / (2 * np.pi) * 56, 1) > .3), m=3, tone=4, alpha=128)
    f.put(R < .75, m=1, tone=1); f.put(ring(.75, .10), m=2, tone=4); f.put(R < .32, m=3, tone=4, alpha=128)
    e = np.maximum(np.abs(X), np.abs(Z)); f.put(e > 13.9, m=2, tone=2.1, alpha=255, add=(clouds(2, 17) - .5) * 1.6); f.put(np.abs(e - 13.9) < .06, m=1, tone=0, alpha=255); f.put(np.abs(e - 14.0) < .04, m=2, tone=4)
    f.put((e > 14.35) & (e < 14.47), m=3, tone=3, alpha=128); f.put((e > 13.9) & ((np.mod(X + .01, 2.5) < .05) | (np.mod(Z + .01, 2.5) < .05)), m=1, tone=.4, alpha=255)
    f.scratches(120, 3, add=.6); f.save("orbit")

def wall(name):
    """5 m of wall, 1.2 m high, repeated."""
    w, h = 340, 82; x, y = np.meshgrid((np.arange(w) + .5) / 68, 1.2 - (np.arange(h) + .5) / 68); n = lambda c, s: noise(c, s, x, y); a = np.full((h, w), 255)
    if name == "roof":
        r = [ramp("#14161f", "#2c303d", "#4b5263"), ramp("#1a1611", "#4d4230", "#86744c")]; m = np.zeros((h, w), int); t = 2.2 + (n(.8, 1) - .5) * 1.6
        u = np.mod(x, 2.5); t[(u < .04) | (y < .06)] = 0; t[(u > .04) & (u < .08)] += 1.4; t[(y > 1.02)] = 3.6; t[(y > .99) & (y <= 1.02)] = 0.3
        v = (np.abs(u - 1.25) < .55) & (np.abs(y - .55) < .22); t[v] = 1; t[v & (np.mod(y, .11) < .05)] = 3.2
    elif name == "foundry":
        r = [ramp("#141011", "#302926", "#584d45"), ramp("#1c0f0a", "#6a3018", "#b8632e")]; m = np.zeros((h, w), int); t = 2.3 + (n(.7, 2) - .5) * 2.2
        u = np.mod(x, 1.25); t[u < .05] = 0; t[(u > .05) & (u < .22)] = 3.1; t[(u > .20) & (u < .23)] = .5
        for q in np.arange(.12, 1.2, .24): t[np.hypot(u - .135, y - q) < .035] = 4.8
        s = (np.abs(u - .74) < .36) & (np.abs(y - .36) < .05); m[s] = 1; t[s] = 5; a[s] = 128; t[y > 1.04] = 3.5; t[(y > 1.0) & (y <= 1.04)] = 0; t[y < .05] = 0
    elif name == "temple":
        r = [ramp("#141b1c", "#3a4643", "#69776f"), ramp("#0e1a12", "#24402a", "#4d7444")]; m = np.zeros((h, w), int); row = np.floor(y / .4); u = np.mod(x + .45 * np.mod(row, 2), 1.0); t = 2.4 + (pick(np.floor((x + .45 * np.mod(row, 2))), row, 3) - .5) * 1.8 + (n(.4, 4) - .5) * 1.4
        v = np.mod(y, .4); t[(u < .03) | (v < .03)] = 0; t[(u > .03) & (u < .07) | (v > .35)] += .9; t[y > 1.0] = 3.4 + (n(.5, 5)[y > 1.0] - .5) * 2; t[(y > .97) & (y <= 1.0)] = 0
        moss = n(.9, 7) + (1 - y) * .12 > .72; m[moss] = 1; t[moss] = 2 + (n(.08, 8)[moss] - .5) * 3
    else:
        r = [ramp("#241f19", "#574d3f", "#8f816b"), ramp("#1a1030", "#4a2f7a", "#9a78d8"), ramp("#0b0d13", "#1a1d27", "#323746")]; m = np.full((h, w), 2); t = 1.6 + (n(.9, 2) - .5) * 1.2
        u = np.mod(x, 2.5); rib = np.abs(u - .3) < .14 + .20 * (1 - y / 1.2) ** 2; m[rib] = 0; t[rib] = 2.6; t[rib & (u > .3)] = 1.7; low = y < .22; m[low] = 0; t[low] = 2.2; t[(y > .20) & (y < .24)] = .2
        g = (y > .74) & (y < .80) & ~rib; m[g] = 1; t[g] = 4; a[g] = 128; top = y > 1.06; m[top] = 0; t[top] = 3.2; t[(y > 1.03) & (y <= 1.06)] = 0
    rgb = np.array(r)[m, np.clip(np.round(t), 0, 5).astype(int)]; Image.fromarray(np.dstack([rgb, a]).astype(np.uint8), "RGBA").save(f"{OUT}/{name}_wall.png")

def both(name): globals()[name](); wall(name); return name
if __name__ == "__main__":
    names = sys.argv[1:] or ["roof", "foundry", "temple", "orbit"]
    with ProcessPoolExecutor(4) as ex: print(list(ex.map(both, names)))
    s = Image.new("RGB", (512 * len(names) * 1, 560))
    for i, n in enumerate(names):
        a = Image.open(f"{OUT}/{n}_floor.png"); bg = Image.new("RGBA", a.size, (90, 40, 90, 255)); al = np.array(a); al[..., 3] = np.where(al[..., 3] > 60, 255, 0); s.paste(Image.alpha_composite(bg, Image.fromarray(al)).convert("RGB").resize((512, 512), 3), (i * 512, 0)); s.paste(Image.open(f"{OUT}/{n}_wall.png").convert("RGB").resize((200, 48)), (i * 512, 512))
    s.save(f"{OUT}/sheet.png")
