"""What the painters of all arenas share (orbit.py, foundry.py): flat tones, wear, and the files they write.

An arena is painted as large and with as many walls as its file in assets/arenas says. Flat tones like the fighters:
six per material, no blur. The same script gives the same files. Needs numpy and pillow.
"""

import os
import re

import numpy as np
from PIL import Image

_HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(_HERE, "../../godot/arenas")
STRIPS = 16  # of a floor, painted side by side, or it takes a minute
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


def rules(name):
    """The text of an arena's file, metres from its middle to a wall, and how many walls it has."""
    with open(os.path.join(_HERE, f"../../assets/arenas/{name}.ron"), encoding="utf8") as ron:
        text = re.sub(r"//.*", "", ron.read())
    half = float(re.search(r"half_extents: \(([\d.]+)", text)[1])
    return text, half, int((re.search(r"outline: Sides\((\d+)\)", text.split("parts:")[0]) or [0, 4])[1])


def pixels(half):
    """How wide the picture of a floor is: about one pixel for each on the screen where a fighter stands."""
    return round(half * 2 * 2048 / 30 / 4) * 4


def spots(half, strip):
    """Where each pixel of this strip of the floor lies, in metres from the middle."""
    n = pixels(half)
    side = (np.arange(n, dtype=np.float32) + 0.5) * half * 2 / n - half
    return np.meshgrid(side, np.array_split(side, STRIPS)[strip])


def towards_walls(x, z, walls):
    """How far these spots are out towards their closest wall, and how far along it from its middle."""
    out = along = None
    for turn in 2 * np.pi * np.arange(walls) / walls:
        far, side = x * np.sin(turn) + z * np.cos(turn), x * np.cos(turn) - z * np.sin(turn)
        along = side if out is None else np.where(far > out, side, along)
        out = far if out is None else np.maximum(out, far)
    return out, along


def ramps(materials):
    """Six tones for each material, from its dark, middle and light one."""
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


def wear(cell, seed, x, z):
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


def see_through(rgb, solid):
    return np.dstack([rgb, solid * np.uint8(255)])


def save(name, picture):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".png")
    Image.fromarray(picture.astype(np.uint8)).save(path)
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w", newline="\n") as f:
            f.write(IMPORT)
    print(f"{name}: {picture.shape[1]} x {picture.shape[0]}, {os.path.getsize(path) // 1024} KB")
