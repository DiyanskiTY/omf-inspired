"""Records whole fights of the real game and says what you hear in them and what is covered: python tools/sounds/balance.py

Without more words: nine fights from 1v1 to 5v5, three at a time, about four minutes. Or name some: balance.py orbit_5 foundry_1
(stage, how many on each side; zone_orbit_3 for zone mode). GODOT is the program, if it is not where tools/check.ps1 looks.

It can't say whether it sounds good. Every kind of sound is recorded by itself (godot/tests/listen_apart.gd), and for each
one it counts how much of it is at least 3 dB above everything else at that moment and in that range of pitch. Less than
a fifth, and it counts as covered: it was played, but nobody will notice it. Not every sound has to be heard: what others
do is meant to give way.
"""

import collections
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

import numpy as np

import music

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.abspath(os.path.join(ROOT, "target", "listen"))
GODOT = os.environ.get("GODOT", r"D:\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe")
FIGHTS = ["orbit_1", "foundry_1", "orbit_2", "orbit_3", "orbit_5", "foundry_5", "zone_foundry_3", "zone_orbit_5", "zone_orbit_1"]
SECONDS = 45
CEILING = -1.0  # of the limiter, decibels
STEPS_ASIDE = ("Blows", "Bodies")  # the buses that step back for a knockout
WINDOW, HOP = 2048, 1024
COVERED, ABOVE = 0.2, 2.0  # less than this share; above the rest by this factor in power, 3 dB
EDGES = 40.0 * 2.0 ** (np.arange(28) / 3.0)  # thirds of an octave


def spectrum(x, rate):
    """Power in every third of an octave, every 23 ms, for each ear."""
    f = np.fft.rfftfreq(WINDOW, 1.0 / rate)
    bands = np.array([(f >= low) & (f < max(high, low + rate / WINDOW)) for low, high in zip(EDGES[:-1], EDGES[1:])], float)
    window = np.hanning(WINDOW)[None, :, None]
    number = (len(x) - WINDOW) // HOP + 1
    out = np.empty((number, len(bands), 2), "f4")
    for start in range(0, number, 256):
        at = np.arange(WINDOW)[None] + HOP * np.arange(start, min(start + 256, number))[:, None]
        out[start : start + 256] = np.einsum("bf,kfc->kbc", bands, np.abs(np.fft.rfft(x[at] * window, axis=1)) ** 2)
    return out


def heard(sound, rest):
    """How much of a sound is above everything else, 0 to 1. Both as `spectrum` gives them."""
    counts = sound * (sound > sound.max() * 1e-3)
    return float((counts * (sound > ABOVE * rest)).sum() / counts.sum())


def record(name, number):
    what = re.fullmatch(r"(zone_)?(\w+)_(\d)", name)
    if not what:
        sys.exit(f"{name}: a stage and how many on each side, such as orbit_3")
    options = [f"--fight={what[3]}", f"--arena={what[2]}", f"--mode={'zone' if what[1] else 'rounds'}", f"--seconds={SECONDS}", f"--seed={7 + number}", "--apart", f"--out={OUT}/{name}.wav"]
    command = [GODOT, "--headless", "--path", os.path.join(ROOT, "godot"), "-s", "res://tests/listen.gd", "--"]
    told = subprocess.run(command + options + (["--vex"] if number % 2 else []), capture_output=True, text=True, errors="replace", timeout=4 * SECONDS).stdout
    folder = os.path.join(OUT, name)
    if not os.path.exists(os.path.join(folder, "whole.f32")):
        sys.exit(f"{name} could not be recorded:\n{told}")
    try:
        return measure(name, folder)
    finally:
        shutil.rmtree(folder)  # 700 MB


def measure(name, folder):
    with open(os.path.join(folder, "log.txt"), encoding="utf-8") as f:
        rate = int(f.readline().split()[1])
        log = [line.split() for line in f]
    whole = np.fromfile(os.path.join(folder, "whole.f32"), "<f4").reshape(-1, 2).astype(float)
    buses = {kind: bus for _, kind, bus, _, _ in log} | {"music_mine": "Music"}
    parts = {}
    for kind in buses:
        x = np.fromfile(os.path.join(folder, kind + ".f32"), "<f4").reshape(-1, 2)[: len(whole)]
        parts[kind] = np.concatenate([x, np.zeros((len(whole) - len(x), 2), "f4")]).astype(float)
    parts["music_mine"] *= 0.7**2  # its slider
    # Some step back for a knockout on their way: by how much, piece by piece, so that all parts together are the whole.
    aside = sum(x for kind, x in parts.items() if buses[kind] in STEPS_ASIDE)
    other = sum(x for kind, x in parts.items() if buses[kind] not in STEPS_ASIDE)
    pieces = len(whole) // 512
    both, alone = (((a * aside)[: pieces * 512].reshape(pieces, -1)).sum(axis=1) for a in (whole - other, aside))
    there = alone > 1e-6
    steps = np.interp(np.arange(len(whole)), np.flatnonzero(there) * 512 + 256, (both[there] / alone[there]).clip(0, 1.2))[:, None]
    left = whole - other - aside * steps
    fits = 20 * np.log10(np.sqrt((left**2).mean() / (whole**2).mean()) + 1e-9)
    power = {kind: spectrum(x * steps if buses[kind] in STEPS_ASIDE else x, rate).astype(float) for kind, x in parts.items()}
    total = sum(power.values()) + 1e-12
    found = collections.defaultdict(list)
    for sample, kind, _, sound, _ in log:
        if sound.startswith(("body", "punch")):  # of a blow that begins with its strike
            continue
        start = max(int(sample) // HOP - 5, 0)
        near = power[kind][start : start + 22].sum(axis=(1, 2))
        if len(near) < 22 or near.max() < 1e-8:
            continue
        start += np.flatnonzero(near > near.max() * 0.1)[0]
        mine = power[kind][start : start + 11]  # a quarter of a second
        found[kind].append(heard(mine, total[start : start + 11] - mine))
    n = rate // 200
    over = 20 * np.log10(np.abs(whole[: len(whole) // n * n]).reshape(-1, 2 * n).max(axis=1) + 1e-9) - CEILING
    each = collections.Counter(kind.rsplit("_", 1)[1] for _, kind, _, sound, _ in log)
    seconds = len(whole) / rate
    print(f"{name:15s} {music.lufs(whole, rate):6.1f} LUFS   {over.max():+5.1f} dB over the ceiling at most, {100 * (over > 0).mean():.1f}% of the time"
          f"   {each['mine'] / seconds:4.1f} sounds a second of yours, {each['others'] / seconds:4.1f} of others   parts make the whole to {fits:.0f} dB", flush=True)
    return found


def main(names):
    with ThreadPoolExecutor(3) as at_once:
        fights = list(at_once.map(record, names, range(len(names))))
    every = collections.defaultdict(list)
    for found in fights:
        for kind, shares in found.items():
            every[kind] += shares
    print("\nhow much of it is above the rest (middle), and how many are covered")
    for whose in ("mine", "others"):
        print("yours, and what is done to you" if whose == "mine" else "others, steps and whatever gives way")
        for kind in sorted(k for k in every if k.endswith("_" + whose) and k != "music_mine"):
            v = np.array(every[kind])
            print(f"   {kind.rsplit('_', 1)[0]:12s} {100 * np.median(v):4.0f}%   {(v < COVERED).sum():4d} of {len(v)}")


if __name__ == "__main__":
    main(sys.argv[1:] or FIGHTS)
