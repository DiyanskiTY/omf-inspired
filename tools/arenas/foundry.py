"""Paints floor and wall of the arena "Foundry" (DECISIONS #106) into godot/arenas:

    python tools/arenas/foundry.py

foundry_floor.png   the whole floor seen from above, upper floor and pit in one picture, as big as
                    assets/arenas/foundry.ron says, see-through where you look down at the molten metal
foundry_wall.png    one piece of wall, the same all round

The grate that burns is drawn by godot/scripts/floor_fire.gd, the rest of the arena by godot/scripts/foundry_arena.gd;
what all painters share is in brush.py.
"""

import os
import re
from multiprocessing import Pool

import numpy as np

import brush
from brush import Paint, noise, save

_text, HALF, WALLS = brush.rules("foundry")
LENGTH = 2 * HALF * np.tan(np.pi / WALLS)  # of a wall
_parts, _fire = _text.split("parts:")[1].split("fire:")
PIT = float(re.search(r"half_extents: \(([\d.]+)", _parts)[1])  # metres from the middle to its edge
STAIRS = [(float(a), float(b), float(c)) for a, b, c in re.findall(r"side: ([\d.]+), wide: ([\d.]+), long: ([\d.]+)", _parts)]
FROM, TO, ARCS, AT = (float(re.search(rf"\b{name}: ([\d.]+)", _fire)[1]) for name in ("from", "to", "arcs", "at"))

# dark, middle and light tone of each material
STEEL, DARK, IRON, RUST, WARN = range(5)
FLOOR = [("#0f1113", "#26292d", "#474b51"), ("#0a0b0d", "#191b1f", "#30333a"), ("#171513", "#4a453f", "#857c70"),
         ("#17100d", "#38281f", "#614638"), ("#191308", "#574516", "#8f7430")]
WALL = [("#100e0e", "#282321", "#4b433d"), ("#171513", "#4a453f", "#857c70"), ("#190c07", "#4d2414", "#86411f")]

BELT = 1.75  # metres of darker floor along the walls; foundry_arena.gd has the same number
RIM = 0.55  # metres of iron round the grate, with teeth
SIGNS = 11.25  # metres from the middle to the signs in the floor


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


def joints(pieces, width, shift=0.0):
    """Lines that run out from the middle, this many all round."""
    return np.abs(np.mod(ANGLE * pieces + shift + 0.5, 1) - 0.5) / pieces * 2 * np.pi * R < width / 2


def luck(pieces, rings, seed, shift=0.0):
    """One number for each plate of a ring."""
    dice = np.random.default_rng(seed).random((64, 256))
    return dice[np.mod(rings, 64).astype(int), np.mod(np.floor(ANGLE * pieces + shift), pieces).astype(int)] - 0.5


# ---- the signs: x to the right, y up, r = metres to their rim. The same ones stand on the walls (foundry_arena.gd).

def hammer(x, y, r):
    x, y = x / r, y / r
    return ((np.abs(x) < 0.78) & (y > 0.18) & (y < 0.86)) | ((np.abs(x) < 0.17) & (y > -0.98) & (y <= 0.18))


# Where the foot of a tongue is, how high it is, how wide, and how far its tip leans to the side.
TONGUES = ((0.0, -0.98, 1.96, 0.42, 0.18), (-0.36, -0.92, 1.24, 0.26, -0.26), (0.38, -0.92, 0.92, 0.26, 0.40))


def flame(x, y, r):
    """Three tongues."""
    x, y = x / r, y / r
    on = np.zeros(x.shape, bool)
    for foot, low, tall, wide, leans in TONGUES:
        up = np.clip((y - low) / tall, 0, 1)
        on |= np.abs(x - foot - leans * up ** 2) < wide * 2.6 * np.sqrt(up) * (1 - up)
    return on


def hook(x, y, r):
    x, y = x / r, y / r
    far, turn = np.hypot(x, y + 0.34), np.arctan2(x, -(y + 0.34))  # 0 = down, to the right
    bow = (far < 0.64) & (far > 0.34) & (turn > -1.75) & (turn < 2.9)
    shank = (np.abs(x - 0.06) < 0.15) & (y > 0.18) & (y < 0.62)
    return bow | shank | ((np.abs(x - 0.06) < 0.42) & (y >= 0.62) & (y < 0.90))


def gear(x, y, r):
    far, turn = np.hypot(x, y) / r, np.arctan2(x, y) / (2 * np.pi)
    tooth = np.abs(np.mod(turn * 8 + 0.5, 1) - 0.5) < 0.27 - 0.07 * (far - 0.72) / 0.28
    return (far > 0.34) & ((far < 0.74) | ((far < 1) & tooth))


def signs(far, r):
    """One for each of the four directions, `far` metres from the middle and upright for whoever looks out at it."""
    return hammer(-X, Z - far, r) | flame(Z, X - far, r) | hook(X, -Z - far, r) | gear(-Z, -X - far, r)


def floor(strip):
    lay_out(strip)
    inner = HALF - BELT

    # The upper floor: calm plates in rings, thin seams. Where the signs lie it is a little lighter.
    start = TO + RIM
    rings = np.floor((R - start) / 2.0)
    shift = 0.5 * np.mod(rings, 2)
    p = Paint(X.shape, STEEL, 1.9)
    p.tone += luck(32, rings, 4, shift) * 0.7 + 0.9 * wear(3.2, 12)
    p.tone[np.abs(np.mod(ANGLE * 4 + 0.5, 1) - 0.5) < 0.17] += 0.45
    p.put(joints(32, 0.035, shift) | (np.mod(R - start, 2.0) < 0.035), add=-1.1)
    p.put(signs(SIGNS, 1.55), IRON, 2.5, wear(0.9, 3) * 1.6)

    # The pit is a turntable: one dark piece, sixteen wedges you only see from close by.
    pit = R < PIT + 0.2
    p.put(pit, DARK, 2.6, luck(16, np.floor(R / 2.6), 8) * 0.5 + wear(2.5, 19) * 0.9)
    p.put(pit & (R > 2.6) & (joints(16, 0.04) | ring(4.4, 0.04)), add=-1.0)

    # Its hub, and a ring of slots round it through which the metal below glows.
    p.put(R < 2.75, DARK, 0.3)
    slots = (R > 2.12) & (R < 2.55) & (np.abs(np.mod(ANGLE * 24, 1) - 0.5) < 0.33)
    p.put(slots, solid=False)
    p.put(ring(2.66, 0.14), IRON, 2.7, wear(1.5, 6) * 1.4)
    p.put(R < 2.02, IRON, 1.9, wear(1.1, 23) * 1.8)
    p.put(ring(1.95, 0.08), IRON, 3.7)
    p.put((R < 1.6) & gear(X, Z, 1.6), DARK, 1.2)
    p.put(R < 0.40, IRON, 3.0)
    p.put(R < 0.20, DARK, 0.2)

    # Stairs of tread plate, and the same in front of their upper end.
    for side, wide, long in STAIRS:
        turn = np.radians(side)
        out, off = X * np.sin(turn) + Z * np.cos(turn), X * np.cos(turn) - Z * np.sin(turn)
        here = (np.abs(off) < wide / 2) & (out > PIT - long - 0.1) & (out < TO + 0.1)
        a, b = (out + off) / 0.34, (out - off) / 0.34
        u, v = np.mod(a, 1) - 0.5, np.mod(b, 1) - 0.5
        even = np.mod(np.floor(a) + np.floor(b), 2) < 0.5
        bumps = np.where(even, (np.abs(u) < 0.09) & (np.abs(v) < 0.32), (np.abs(v) < 0.09) & (np.abs(u) < 0.32))
        p.put(here, STEEL, 2.3, wear(1.4, 31) * 1.2)
        p.put(here & bumps, add=0.9)
        p.put(here & (np.abs(off) > wide / 2 - 0.10), IRON, 2.8)

    # The gear: an iron ring with teeth on both sides of the grate. Where the grate is it gets drawn over.
    burns = np.abs(np.mod(ANGLE * ARCS - AT / 360 * ARCS + 0.5, 1) - 0.5) / ARCS * 2 * np.pi * R  # metres from the middle of an arc
    for edge, way, teeth in ((TO, 1, 64), (FROM, -1, 48)):
        off = (R - edge) * way
        tooth = np.abs(np.mod(ANGLE * teeth, 1) - 0.5) < 0.30 - 0.12 * np.clip(off / RIM, 0, 1)
        behind = np.zeros(X.shape, bool)
        for side, wide, long in STAIRS if way < 0 else []:
            turn = np.radians(side)
            behind |= (np.abs(X * np.cos(turn) - Z * np.sin(turn)) < wide / 2 + 0.05) & (X * np.sin(turn) + Z * np.cos(turn) > 0)
        on = (off > 0) & ~behind
        p.put(on & (off < RIM + 0.05), DARK, 0.3)
        p.put(on & ((off < RIM * 0.42) | ((off < RIM) & tooth)), IRON, 2.3, wear(1.7, 9) * 1.5)
        p.put(on & (off < 0.05), IRON, 3.6)

    # Four channels bring the metal from the walls to the grate, one to the middle of each arc. The game lets it run.
    channel = (R > TO + RIM) & (EDGE < HALF - 0.3)
    p.put(channel & (burns < 0.52), DARK, 0.2)
    p.put(channel & (burns < 0.44), IRON, 2.2, wear(1.6, 7) * 1.6)
    p.put(channel & (burns < 0.24), DARK, 0.3)

    # The belt along the walls: darker plates behind a worn line of warning stripes.
    belt = (EDGE > inner) & (burns > 0.52)
    p.put(belt, DARK, 2.2, luck(WALLS, 9, 5, 0.5) * 0.5 + wear(2.0, 17) * 0.9)
    stripe = np.mod(ANGLE * 2 * np.pi * inner + (EDGE - inner) * 1.2, 0.9) < 0.45
    line = belt & (EDGE - inner < 0.34)
    p.put(line, DARK, 0.9)
    p.put(line & stripe & (wear(0.5, 41) < 0.14), WARN, 2.1, wear(1.2, 43) * 1.8)
    p.put(belt & (np.abs(EDGE - inner) < 0.05), DARK, 0.2)
    p.put(belt & (np.abs(EDGE - inner - 0.37) < 0.04), DARK, 0.2)
    p.put(HALF - EDGE < 0.42, IRON, 1.8, wear(1.2, 29) * 1.8)
    p.put(np.abs(HALF - EDGE - 0.42) < 0.03, DARK, 0)
    p.put((HALF - EDGE < 0.42) & (np.abs(np.abs(ALONG) - LENGTH / 4) < 0.05), DARK, 0.4)

    # A little rust, not on what has a meaning.
    plain = (p.material == STEEL) | (p.material == DARK)
    p.put(plain & (wear(1.7, 61) > 0.30) & (p.tone > 1.0) & (np.abs(R - (FROM + TO) / 2) > 2.0) & p.solid, RUST, add=-0.7)
    p.put(HALF - EDGE < -0.3, DARK, 0)  # outside, never seen
    return brush.see_through(p.colours(FLOOR), p.solid)


def wall():
    """Riveted plates, a post at each end, and a slot behind which it glows."""
    x, y = np.meshgrid((np.arange(round(LENGTH * 68)) + 0.5) / 68, 1.2 - (np.arange(82) + 0.5) / 68)
    plate, iron, ember = range(3)
    p = Paint(x.shape, plate, 2.0)
    p.tone += (noise(0.7, 2, x, y) - 0.5) * 1.6
    half = LENGTH / 2
    u = np.mod(x, half)
    p.put(np.minimum(u, half - u) < 0.03, tone=0)
    for height in (0.18, 0.92):
        p.put(np.hypot(np.mod(u - 0.15, (half - 0.3) / 4 + 1e-6) - 0.02, y - height) < 0.035, iron, 3.6)
    slot = (np.abs(u - half / 2) < half / 2 - 0.34) & (np.abs(y - 0.52) < 0.07)
    p.put((np.abs(u - half / 2) < half / 2 - 0.28) & (np.abs(y - 0.52) < 0.13), iron, 1.2)
    p.put(slot, ember, 3.4, (noise(0.4, 5, x, y) - 0.5) * 2.5)
    post = np.minimum(x, LENGTH - x) < 0.17
    p.put(post, iron, 2.3)
    p.put(post & (np.minimum(x, LENGTH - x) > 0.14), tone=0.6)
    p.put(y < 0.10, iron, 1.6)
    p.put(y > 1.06, iron, 3.0)
    p.put((y > 1.03) & (y <= 1.06), tone=0)
    return p.colours(WALL)


if __name__ == "__main__":
    with Pool(min(4, os.cpu_count())) as pool:
        save("foundry_floor", np.concatenate(pool.map(floor, range(brush.STRIPS))))
    save("foundry_wall", wall())
