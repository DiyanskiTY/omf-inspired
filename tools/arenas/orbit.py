"""Paints floor and wall of the arena "Orbit" (DECISIONS #72, #102) into godot/arenas:

    python tools/arenas/orbit.py

orbit_floor.png   the whole floor seen from above, as big and with as many walls as assets/arenas/orbit.ron says,
                  see-through where there is glass
orbit_lights.png  what glows in it
orbit_wall.png    about 5 m of wall, repeated all round

The rest of the arena is built in godot/scripts/orbit_arena.gd; what all painters share is in brush.py.
"""

import os
from multiprocessing import Pool

import numpy as np

import brush
from brush import Paint, noise, save

_, HALF, WALLS = brush.rules("orbit")  # metres from the middle to a wall, and how many there are
LENGTH = 2 * HALF * np.tan(np.pi / WALLS)  # of a wall

# dark, middle and light tone of each material
STONE, DARK, BRONZE, LIGHT = range(4)
FLOOR = [("#141110", "#2b2624", "#4d4540"), ("#0c0a0a", "#1a1716", "#322d2a"), ("#241e17", "#65594a", "#a49680"), ("#1a1030", "#4a2f7a", "#9a78d8")]
WALL = [("#100d0c", "#231f1d", "#3f3833"), ("#2a231a", "#65594a", "#a49680")]

BORDER = 1.1  # metres of light floor at the foot of the walls; orbit_arena.gd and orbit.ron have the same number


def lay_out(strip):
    """Where each pixel of this strip of the floor lies: metres from the middle, and turns round it."""
    global X, Z, R, ANGLE, EDGE, ALONG
    X, Z = brush.spots(HALF, strip)
    R, ANGLE = np.hypot(X, Z), np.arctan2(X, Z) / (2 * np.pi)
    EDGE, ALONG = brush.towards_walls(X, Z, WALLS)


def wear(cell, seed):
    return brush.wear(cell, seed, X, Z)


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


def sun(x, z, r):
    """A disc with twelve rays, `r` metres to the tip of one."""
    far, turn = np.hypot(x, z), np.arctan2(x, z) / (2 * np.pi)
    ray = np.abs(np.mod(turn * 12, 1) - 0.5) < 0.34 * (1 - (far / r - 0.52) / 0.48)
    return (far < r * 0.42) | ((far > r * 0.52) & (far < r) & ray)


def moon(x, z, r):
    return (np.hypot(x, z) < r) & (np.hypot(x - r * 0.42, z + r * 0.12) > r * 0.80)


def stones(x, z, r):
    """Three hexagons."""
    one = lambda a, b: np.maximum(np.abs(x - a), np.abs(x - a) * 0.5 + np.abs(z - b) * np.sqrt(3) / 2) < r * 0.42
    return one(-r * 0.48, r * 0.3) | one(r * 0.48, r * 0.3) | one(0, -r * 0.53)


def eye(x, z, r):
    lids = np.abs(z) < r * 0.52 * np.cos(np.clip(x / r, -1, 1) * np.pi / 2)
    far = np.hypot(x, z)
    return (np.abs(x) < r) & lids & ((far > r * 0.36) | (far < r * 0.17))


def signs(far, r):
    """One for each of the four directions, `far` metres from the middle and upright for whoever looks out at it. The
    same ones stand on the walls (orbit_arena.gd): sun and planet at one end, moon at the other."""
    return sun(X, Z - far, r) | moon(-X, -Z - far, r) | stones(-Z, X - far, r) | eye(Z, -X - far, r)


def floor(strip):
    """The colours of this strip, and what glows in it."""
    lay_out(strip)
    from_wall = HALF - EDGE
    dx, dz, own = hexagons(1.55)  # the panels and the core lie on this grid
    rim = 1.55 / 2 - np.maximum(np.abs(dx), np.abs(dx) * 0.5 + np.abs(dz) * np.sqrt(3) / 2)  # metres to the edge of the hexagon

    # Calm plates with thin seams, so that what matters stands out on them. The sides with a sign are lighter.
    p = Paint(X.shape, STONE, 1.7)
    p.tone[np.mod(np.floor(ANGLE * WALLS + 0.5), 2) == 0] += 0.9
    p.tone += (own - 0.5) * 0.35 + 0.7 * wear(8, 4)
    p.put(rim < 0.028, add=-0.8)
    p.put(signs(13.6, 3.3), BRONZE, 2.5, wear(1.2, 3) * 1.3)

    # Straight lines from the corners to the middle, with a channel in which the game lets light run.
    off = np.abs(np.mod(ANGLE * WALLS, 1) - 0.5) * 2 * np.pi / WALLS * R  # metres to the closest one
    line = (R > 7) & (from_wall > BORDER)
    p.put(line & (off < 0.52), DARK, 0.2)
    p.put(line & (off < 0.42), BRONZE, 2.3, wear(1.6, 7) * 1.8)
    p.put(line & (off < 0.13), DARK, 0.6)

    # A ring of glass round the middle.
    glass = (R > 7.35) & (R < 9.6)
    bar = np.abs(np.mod(ANGLE * 48, 1) - 0.5) / 48 * 2 * np.pi * R < 0.07
    p.put((R > 7) & (R < 9.95), DARK, 0.2)
    p.put(glass, solid=False)
    p.put(glass & bar, BRONZE, 2.0, solid=True)
    p.put(glass & (off < 0.42), BRONZE, 2.3, solid=True)
    p.put(glass & (off < 0.13), DARK, 0.6)
    p.put(ring(9.78, 0.28), BRONZE, 2.8, wear(2, 6) * 1.5)

    # The middle is dark and one piece: it charges and shocks.
    p.put(R < 6.7, DARK, 2.3, (own - 0.5) * 0.5 - (rim < 0.03) * 0.8)
    leaf = np.abs(np.mod(ANGLE * 8, 1) - 0.5) < 0.42 * (1 - (R - 1.6) / 4.6)
    p.put((R < 6.2) & (R > 1.6) & leaf, STONE, 2.3)
    for radius, w, pieces in ((7.0, 0.62, pieces_of(7.0)), (1.35, 0.30, 12)):
        p.put(ring(radius, w + 0.16), DARK, 0.2)
        p.put(ring(radius, w), BRONZE, 2.6, wear(1.9, 9) * 1.6)
        p.put(ring(radius + w / 2 - 0.05, 0.07), BRONZE, 4.3)
        p.put(ring(radius, w) & (np.mod(ANGLE * pieces, 1) < 0.05), DARK, 0.4)
    p.put(R < 0.75, DARK, 1)
    p.put(ring(0.75, 0.10), BRONZE, 4)
    p.put(R < 0.32, LIGHT, 4, glows=True)

    # The border at the foot of the walls is light, so you see from afar where the floor ends and the wire begins.
    p.put(from_wall < BORDER + 0.10, DARK, 0.2)
    p.put(from_wall < BORDER, BRONZE, 2.5, wear(2, 9) * 1.8)
    p.put((from_wall > 0.53) & (from_wall < 0.65), LIGHT, 3, glows=True)
    dash = LENGTH / round(LENGTH)
    p.put((np.abs(from_wall - 0.88) < 0.10) & (np.abs(np.mod(ALONG / dash, 1) - 0.5) < 0.15), DARK, 0.4)
    p.put(from_wall < -0.3, DARK, 0)  # outside, never seen

    rgb = p.colours(FLOOR)
    lights = np.where(p.glows[..., None], rgb, np.uint8(0))
    rgb[p.glows] = 0
    return brush.see_through(rgb, p.solid), lights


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


if __name__ == "__main__":
    with Pool(min(4, os.cpu_count())) as pool:
        colours, lights = zip(*pool.map(floor, range(brush.STRIPS)))
    save("orbit_floor", np.concatenate(colours))
    save("orbit_lights", np.concatenate(lights))
    wall()
