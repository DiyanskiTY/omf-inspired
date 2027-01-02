"""Makes every sound of the game: python tools/sounds/make.py

Same input, same files. Then import them: godot --headless --path godot --import
"""

import os
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import blows
import bodies
import moments
import stage
from synth import LEAD, ease, lay, save

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "sounds", "fight")
RECIPES = blows.recipes() | moments.recipes() | bodies.recipes() | stage.recipes()
# What you hear all the time needs more takes, or you begin to know each one. A horn is always the same horn.
OFTEN = {"punch": 1, "horn": 1, "ring": 1, "menu": 1, "crowd": 5, "step": 6, "machine": 4, "throat": 4}


def make(name):
    """(file name, sound) for every take of it."""
    for number in range(OFTEN.get(name.split("_")[0], blows.TAKES)):
        x = RECIPES[name](blows.Take(name, number))
        loud = np.flatnonzero(np.abs(x).reshape(len(x), -1).max(axis=1) > 0.0025 * np.abs(x).max())  # what comes after is silence
        yield f"{name}_{number + 1}.wav", lay(x[:0], ease(x[: loud[-1] + 1], 0.0002, 0.03), LEAD)


def takes(name):
    made = []
    for file, x in make(name):
        save(x, os.path.join(OUT, file))
        made.append(file)
    return made


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(4) as pool:
        made = {file for files in pool.map(takes, RECIPES) for file in files}
    for file in os.listdir(OUT):  # what no recipe makes any more
        if file.removesuffix(".import") not in made:
            os.remove(os.path.join(OUT, file))
    print(f"{len(made)} sounds")
