"""Paints floor and wall of the arena "Orbit" (DECISIONS #72) into godot/arenas:

    python tools/arenas/orbit.py

orbit_floor.png   the whole floor seen from above, as big as assets/arenas/orbit.ron says, see-through where there is glass
orbit_lights.png  what glows in it
orbit_wall.png    5 m of wall, repeated all round

Flat tones like the fighters: six per material, no blur. The same script gives the same
files. The rest of the arena is built in godot/scripts/orbit_arena.gd. Needs numpy and pillow.
"""

import os
import re
from multiprocessing import Pool

import numpy as np
from PIL import Image

_HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(_HERE, "../../godot/arenas")
with open(os.path.join(_HERE, "../../assets/arenas/orbit.ron"), encoding="utf8") as _ron:
    HALF = float(re.search(r"half_extents: \(([\d.]+)", _ron.read())[1])  # metres from the middle to a wall
SIZE = HALF * 2
N = round(SIZE * 2048 / 30 / 4) * 4  # pixels: about one for each on the screen where a fighter stands
# Pixels stay sharp close by; further away smaller copies keep the pattern from flickering.
# Packed for the graphics card (mode 2), or a floor this big would take 170 MB there.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=true
mipmaps/generate=true
detect_3d/compress_to=0
"""

# dark, middle and light tone of each material
GLASSY, DARK, BRONZE, LIGHT = range(4)
FLOOR = [("#101115", "#24262c", "#42444c"), ("#0a0b0f", "#17191f", "#2e3038"), ("#1f1b16", "#51483b", "#8a7c66"), ("#1a1030", "#4a2f7a", "#9a78d8")]
WALL = [("#0b0d13", "#1a1d27", "#323746"), ("#241f19", "#574d3f", "#8f816b")]

STRIPS = 16  # painted side by side, or it takes a minute


def lay_out(strip):
    """Where each pixel of this strip of the floor lies: metres from the middle, and turns round it."""
    global X, Z, R, ANGLE, EDGE
    side = (np.arange(N, dtype=np.float32) + 0.5) * SIZE / N - SIZE / 2
    X, Z = np.meshgrid(side, np.array_split(side, STRIPS)[strip])
    R, ANGLE = np.hypot(X, Z), np.arctan2(X, Z) / (2 * np.pi)
    EDGE = np.maximum(np.abs(X), np.abs(Z))


def ramps(materials):
    """Six tones for each material."""
    k = np.linspace(0, 1, 6)[:, None]
    tones = []
    for m in materials:
        dark, middle, light = (np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float) for h in m)
        tones.append(np.where(k < 0.5, dark + (middle - dark) * k * 2, middle + (light - middle) * (k - 0.5) * 2))
    return np.round(tones).astype(np.uint8)


def noise(cell, seed, x, z):
    """Soft spots about `cell` metres wide, 0 to 1."""
    r = np.random.default_rng(seed).random((256, 256), np.float32)
    u, v = x / cell + 90.3, z / cell + 90.7
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    f, g = u - i, v - j
    f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    at = lambda p, q: r[(i + p) % 256, (j + q) % 256]
    return (at(0, 0) * (1 - f) + at(1, 0) * f) * (1 - g) + (at(0, 1) * (1 - f) + at(1, 1) * f) * g


def wear(cell, seed, x=None, z=None):
    x, z = (X, Z) if x is None else (x, z)
    return (noise(cell, seed, x, z) + 0.5 * noise(cell / 2.1, seed + 1, x, z) + 0.25 * noise(cell / 4.3, seed + 2, x, z)) / 1.75 - 0.5


class Paint:
    def __init__(self, shape, material, tone):
        self.material, self.tone = np.full(shape, material, np.uint8), np.full(shape, tone, np.float32)
        self.solid, self.glows = np.ones(shape, bool), np.zeros(shape, bool)

    def put(self, where, material=None, tone=None, add=0.0, solid=None, glows=False):
        if material is not None:
            self.material[where] = material
        if tone is not None:
            self.tone[where] = tone
        self.tone[where] += add if np.isscalar(add) else add[where]
        if solid is not None:
            self.solid[where] = solid
        self.glows[where] = glows

    def colours(self, materials):
        return ramps(materials)[self.material, np.clip(np.round(self.tone), 0, 5).astype(int)]


def ring(r, width):
    return np.abs(R - r) < width / 2


def pieces_of(radius):
    """A ring is laid in pieces of about 0.8 m, whatever its size."""
    return round(radius * 8)


def hexagons(size):
    """For every spot: the way from the middle of its hexagon, and a number for that hexagon."""
    h = size * np.sqrt(3) / 2
    grids = []
    for ox, oz in ((0, 0), (size / 2, h)):
        i, j = np.round((X - ox) / size), np.round((Z - oz) / (2 * h))
        grids.append((X - ox - i * size, Z - oz - j * 2 * h, i, j))
    other = np.hypot(*grids[1][:2]) < np.hypot(*grids[0][:2])
    dx, dz, i, j = (np.where(other, b, a) for a, b in zip(*grids))
    luck = np.random.default_rng(12).random((512, 512))
    return dx, dz, luck[np.mod(i * 2 + other, 512).astype(int), np.mod(j * 2 + other, 512).astype(int)]


def floor(strip):
    """The colours of this strip, and what glows in it."""
    lay_out(strip)
    p = Paint(X.shape, GLASSY, 2.7)
    size = 1.55
    dx, dz, own = hexagons(size)
    rim = size / 2 - np.maximum(np.abs(dx), np.abs(dx) * 0.5 + np.abs(dz) * np.sqrt(3) / 2)  # metres to the edge of the hexagon
    r, edge = np.hypot(X - dx, Z - dz), np.maximum(np.abs(X - dx), np.abs(Z - dz))  # of its middle

    # Dark plates, each its own tone, and between them panes of glass held by bronze, in some places more than in
    # others, so that no part of the floor looks like the next. None under the small ring and the middle.
    p.tone += (own - 0.5) * 1.3
    p.put((dz + dx * 0.5) / 0.9 > 0.55, add=-0.5)
    p.put(rim < 0.10, add=0.7)
    p.put(rim < 0.045, tone=0)
    share = np.where(r < 7, 0.62, np.clip(0.55 + 2.2 * wear(13, 31, X - dx, Z - dz), 0.12, 0.95))
    glass = (edge < HALF - 1.8) & (r > 3.4) & (np.abs(r - 7) > 0.7) & (own < share)
    p.put(glass & (rim < 0.13), BRONZE, 1.9, wear(3, 5) * 2.0)
    p.put(glass & (rim < 0.035), DARK, 0)
    p.put(glass & (rim >= 0.13) & (rim < 0.165), DARK, 0)
    p.put(glass & (rim >= 0.165), solid=False)

    # Four arms that curl out of the middle, like those of a galaxy: wherever you stand, they lead back to it.
    arm = np.abs(np.mod((ANGLE + 1.05 / (2 * np.pi) * np.log(np.maximum(R, 0.3))) * 4, 1) - 0.5)
    near = np.maximum(R, 0.5)
    end = HALF - 2
    width = 0.30 / near * (1.1 - R / (end + 3))
    p.put((arm < width + 0.10 / near) & (R > 1.0) & (R < end), DARK, 0.3, solid=True)
    p.put((arm < width) & (R > 1.1) & (R < end), BRONZE, 2.5, wear(1.6, 7) * 2.4)

    # The rings and the middle.
    for radius, w, pieces in ((HALF * 0.7, 0.80, pieces_of(HALF * 0.7)), (7.0, 0.62, pieces_of(7.0)), (1.35, 0.30, 12)):
        p.put(ring(radius, w + 0.16), DARK, 0.2, solid=True)
        p.put(ring(radius, w), BRONZE, 2.4, wear(1.9, 9) * 2.0)
        p.put(ring(radius + w / 2 - 0.05, 0.07), BRONZE, 4.3)
        p.put(ring(radius, w) & (np.mod(ANGLE * pieces, 1) < 0.05), DARK, 0.4)
    for radius in (HALF * 0.7, 7.0):
        p.put(ring(radius, 0.10) & (np.mod(ANGLE * pieces_of(radius), 1) > 0.3), LIGHT, 4, glows=True)
    p.put(R < 0.75, DARK, 1)
    p.put(ring(0.75, 0.10), BRONZE, 4)
    p.put(R < 0.32, LIGHT, 4, glows=True)

    # The border along the walls.
    from_wall = HALF - EDGE
    p.put(from_wall < 1.1, BRONZE, 2.1, wear(2, 17) * 1.6, solid=True)
    p.put(np.abs(from_wall - 1.1) < 0.06, DARK, 0)
    p.put(np.abs(from_wall - 1.0) < 0.04, BRONZE, 4)
    p.put((from_wall > 0.53) & (from_wall < 0.65), LIGHT, 3, glows=True)
    p.put((from_wall < 1.1) & ((np.mod(X + 0.01, 2.5) < 0.05) | (np.mod(Z + 0.01, 2.5) < 0.05)), DARK, 0.4)

    rgb = p.colours(FLOOR)
    lights = np.where(p.glows[..., None], rgb, np.uint8(0))
    rgb[p.glows] = 0
    return np.dstack([rgb, p.solid * np.uint8(255)]), lights


def wall():
    x, y = np.meshgrid((np.arange(340) + 0.5) / 68, 1.2 - (np.arange(82) + 0.5) / 68)
    dark, bronze = range(2)
    p = Paint(x.shape, dark, 1.6)
    p.tone += (noise(0.9, 2, x, y) - 0.5) * 1.2
    u = np.mod(x, 2.5)
    rib = np.abs(u - 0.3) < 0.14 + 0.20 * (1 - y / 1.2) ** 2
    p.put(rib, bronze, 2.6)
    p.put(rib & (u > 0.3), tone=1.7)
    p.put(y < 0.22, bronze, 2.2)
    p.put((y > 0.20) & (y < 0.24), tone=0.2)
    p.put((y > 0.70) & (y < 0.84) & ~rib, dark, 0)  # the light in this slot is built in the game
    p.put(y > 1.06, bronze, 3.2)
    p.put((y > 1.03) & (y <= 1.06), bronze, 0)
    save("orbit_wall", p.colours(WALL))


def save(name, pixels):
    path = os.path.join(OUT, name + ".png")
    Image.fromarray(pixels.astype(np.uint8)).save(path)
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w", newline="\n") as f:
            f.write(IMPORT)
    print(f"{name}: {pixels.shape[1]} x {pixels.shape[0]}, {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with Pool(min(4, os.cpu_count())) as pool:
        colours, lights = zip(*pool.map(floor, range(STRIPS)))
    save("orbit_floor", np.concatenate(colours))
    save("orbit_lights", np.concatenate(lights))
    wall()
