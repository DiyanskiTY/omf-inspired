"""Bakes the full Practice Bay into godot/art/arena.png and arena_front.png (the near wall, drawn over fighters).

Needs: pip install playwright pillow numpy, and Chrome or Chromium.
"""

import base64
import io
import json
import os

import numpy as np
from PIL import Image
from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../../../godot/art")
SCALE, HALF = 50, 15  # pixels per metre, half the arena in metres (assets/arenas/practice_bay.ron)
WIDTH, HEIGHT, CX, CY = 1760, 1240, 880, 640  # picture size and where the arena's centre is in it
SQUASH, UP = np.sin(np.radians(40)), np.cos(np.radians(40))

VIEW = dict(W=WIDTH, H=HEIGHT, U=SCALE, tilt=40, th="steel", cx=CX, cy=CY, back=HALF, right=HALF, left=HALF, full=1, nz=0.55, dt=0.8)


def paint():
    with sync_playwright() as p:
        browser = p.chromium.launch(channel=os.environ.get("BROWSER_CHANNEL"))
        page = browser.new_page()
        page.add_script_tag(path=os.path.join(HERE, "arena.js"))
        url = page.evaluate(f"arena({WIDTH}, {HEIGHT}, {json.dumps(VIEW)}).toDataURL('image/png')")
        browser.close()
    return np.array(Image.open(io.BytesIO(base64.b64decode(url.split(",")[1]))).convert("RGB")).astype(float)


def main():
    a = paint()
    wall_top = 0.95 * SCALE * UP
    thick = 0.42 * SCALE * SQUASH
    side = int(np.ceil(0.42 * SCALE))
    left, right = CX - HALF * SCALE, CX + HALF * SCALE
    back = CY - HALF * SCALE * SQUASH
    top, bottom = int(round(back - wall_top - thick)), int(round(back))
    # The left wall mirrors the right one, the near wall repeats the back one.
    a[top:, left - side : left] = a[top:, right : right + side][:, ::-1]
    band = a[top:bottom, left - side : right + side].copy()
    near = int(round(CY + HALF * SCALE * SQUASH + thick)) - len(band)
    a[near : near + len(band), left - side : right + side] = band
    for y in range(near + len(band), HEIGHT):
        a[y, left - side : right + side] = a[y % 80 + 20, left - side : right + side]
    # Tidy the corners behind the pylons, then the left wall's glow on the floor.
    a[106:160, 0:47] = a[208:262, 0:47]
    a[0:14, 1515:1652] = a[20:34, 1515:1652]
    x = np.arange(left, left + 45)
    glow = np.clip(0.9 - (x - left) / SCALE, 0, 1) * 0.22
    a[bottom:near, left : left + 45] += np.array([196, 122, 52]) * glow[None, :, None]
    a = a.clip(0, 255).astype(np.uint8)
    Image.fromarray(a).save(os.path.join(OUT, "arena.png"))
    front = np.dstack([a[near : near + len(band)], np.full((len(band), WIDTH), 255, np.uint8)])
    front[:, : left - side] = 0
    front[:, right + side :] = 0
    Image.fromarray(front).save(os.path.join(OUT, "arena_front.png"))
    print("near wall starts at y =", near - CY, "from the arena's centre")


if __name__ == "__main__":
    main()
