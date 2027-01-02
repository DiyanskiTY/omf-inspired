"""Measures every sound in godot/sounds, and whole blows put together as the game does it: python tools/sounds/check.py

It can't say whether anything sounds good. It can say that nothing is cut off, silent or late, that a bigger blow is
louder, deeper and longer than a smaller one, that a block has no deep punch, and that small speakers still get enough.
Also that a blow bites and that a swing leads into it, which the first ones lacked; and that nothing lingers, which the
owner did not want of any sound. And that the music of the stages goes round without a break.
"""

import json
import os
import re
import sys
import wave
from functools import lru_cache

import numpy as np
import soundfile

import balance
import bodies
import moments
import music
import stage
from blows import PEAK
from synth import LEAD, RATE, above, below, count, lay, loudness, mix, part_between

HERE = os.path.dirname(os.path.abspath(__file__))
SOUNDS = os.path.join(HERE, "..", "..", "godot", "sounds")
FIGHT = os.path.join(SOUNDS, "fight")
MUSIC = os.path.join(SOUNDS, "music")
SCRIPTS = os.path.join(HERE, "..", "..", "godot", "scripts")
PLAYER = os.path.join(SCRIPTS, "stage_music.gd")
SIZES = ["light", "medium", "heavy", "crushing"]
BODIES = ("steel_plates", "steel_bare", "shell_plates", "shell_bare")
# The instant each skill leads up to, in seconds: its first blow, or as the blades lock. Every other one lands at once.
LEADS_TO = {"skill_rise": 5 / 60, "skill_storm": 12 / 60, "skill_overdrive": 10 / 60, "skill_slide": 0.09, "perfect_dodge": 0.05}
faults = []


def check(what, right):
    if not right:
        faults.append(what)


def read(path):
    with wave.open(path) as f:
        sides = f.getnchannels()
        check(path + " is 16 bit, 44.1 kHz", sides in (1, 2) and (f.getsampwidth(), f.getframerate()) == (2, RATE))
        x = np.frombuffer(f.readframes(f.getnframes()), "<i2") / 32768.0
        x = x if sides == 1 else x.reshape(-1, 2)
        check(path + " begins with the silence in which Godot fades it in", not x[: count(LEAD)].any())
        return x[count(LEAD) :]


@lru_cache(None)
def takes(name):
    return [read(os.path.join(FIGHT, f)) for f in sorted(os.listdir(FIGHT)) if f.endswith(".wav") and f[:-4].rstrip("0123456789").removesuffix("_") == name]


def middle(x):
    return x if x.ndim == 1 else x.mean(axis=1)


def lasts(x):
    """Seconds until it stays 30 dB below its loudest moment."""
    x = middle(x)
    w = count(0.01)
    level = np.sqrt(np.convolve(x * x, np.ones(w) / w))[::w]
    return np.flatnonzero(level > level.max() * 10 ** (-30 / 20))[-1] * 0.01


def begins(x):
    x = middle(x)
    loud = np.flatnonzero(np.abs(x) > 0.05 * np.abs(x).max())
    return loud[0] / RATE if len(loud) else np.inf  # silent: never


def at_speed(x, speed):
    at = np.arange(0, len(x) - 1, speed)
    sides = [np.interp(at, np.arange(len(x)), side) for side in x.reshape(len(x), -1).T]
    return sides[0] if len(sides) == 1 else np.stack(sides, axis=1)


def blow(weapon, body, size, take=0):
    """All layers of one blow, as loud as fight_sounds.gd plays them."""
    with open(os.path.join(SOUNDS, "sizes.json"), encoding="utf8") as f:
        how = json.load(f)[size]
    big = how["layers"]
    gain = 10 ** (how["louder"] / 20)
    layers = [takes(name) for name in (f"strike_{weapon}_{big}", f"body_{body}_{big}")]
    return mix(*((at_speed(x[take % len(x)], how["pitch"]), gain) for x in layers), takes("punch_" + size)[0])


def with_swing(weapon, body, size, take=0):
    """The same with the swing before it. The blow lands `PEAK` and one tick after its beginning."""
    with open(os.path.join(SOUNDS, "sizes.json"), encoding="utf8") as f:
        big = json.load(f)[size]["layers"]
    swings = takes(f"swing_{weapon}_{big}")
    return lay(swings[take % len(swings)], blow(weapon, body, size, take), at=PEAK[big] + 1 / 60), PEAK[big] + 1 / 60


def power(x, start, end):
    part = x[max(count(start), 0) : count(end)]
    if len(part) == 0:
        return -99.0
    return 10 * np.log10((part**2).mean() + 1e-12)


def whole(made):
    """Loudness, share below 150 Hz, how long, loudness on a small speaker, top."""
    return np.array([(loudness(b), part_between(middle(b), 20, 150), lasts(b), loudness(above_both(b, 150.0)), np.abs(b).max()) for b in made]).mean(axis=0)


def above_both(x, low):
    return above(x, low, 4) if x.ndim == 1 else np.stack([above(side, low, 4) for side in x.T], axis=1)


def check_files():
    number = 0
    for f in sorted(f for f in os.listdir(FIGHT) if f.endswith(".wav")):
        x = read(os.path.join(FIGHT, f))
        number += 1
        top, where = np.abs(x).max(), f
        check(f"{where} is not cut off ({top:.2f})", top < 0.97)
        check(f"{where} is not silent ({loudness(x):.1f})", loudness(x) > -35.0)
        check(f"{where} begins at once ({begins(x) * 1000:.1f} ms)", begins(x) < (0.05 if f.startswith("swing") else 0.045 if f.startswith("crowd") else 0.03 if f.startswith(tuple(LEADS_TO)) else 0.015 if f.startswith(("horn", "ring")) else 0.005))
        check(f"{where} ends quietly", np.abs(x[-20:]).max() < 0.01)
        check(f"{where} has no hum under it", np.abs(x.mean(axis=0)).max() < 0.01)
    return number


def check_sizes():
    """Each size is more than the one below, whatever strikes and whatever is struck."""
    for weapon in ("blade", "blunt"):
        for body in BODIES:
            rows = []
            for size in SIZES:
                x = whole([blow(weapon, body, size, k) for k in range(3)])
                rows.append(x)
                what = f"{weapon} on {body}"
                if body == "steel_plates" or "-v" in sys.argv:
                    print(f"{what:34} {size:9} {x[0]:6.1f} dB  on a small speaker {x[3]:6.1f}  below 150 Hz {x[1]:4.0%}  {x[2]:.2f} s  top {x[4]:.2f}")
                check(f"{what} {size}: stays below the limit, or nearly ({x[4]:.2f})", x[4] < 1.6)
                check(f"{what} {size}: small speakers get enough ({x[3]:.1f} of {x[0]:.1f} dB)", x[3] > x[0] - 7.0)
            for (a, b), (small, large) in zip(zip(rows, rows[1:]), zip(SIZES, SIZES[1:])):
                more = f"{what}: {large} is more than {small}"
                check(more + f", louder ({b[0] - a[0]:.1f} dB)", b[0] - a[0] >= 2.0)
                check(more + f", louder on a small speaker too ({b[3] - a[3]:.1f} dB)", b[3] - a[3] >= 1.5)
                check(more + f", deeper ({a[1]:.0%} and {b[1]:.0%})", b[1] > a[1])
                check(more + f", longer ({a[2]:.2f} and {b[2]:.2f} s)", b[2] > a[2] - 0.02)


def check_rest():
    """Block, knockout and falls."""
    depth = [np.mean([part_between(middle(x), 20, 150) for x in takes(n)]) for n in ("block_blade", "block_blunt")]
    check(f"a block has no deep punch ({depth[0]:.1%}, {depth[1]:.1%})", max(depth) < 0.02)
    blocks = max(loudness(x) for n in ("block_blade", "block_blunt") for x in takes(n))
    light = loudness(blow("blade", "steel_plates", "light"))
    ko = [loudness(x) for n in ("knockout_steel", "knockout_shell") for x in takes(n)]
    most = max(loudness(blow(w, b, "crushing")) for w in ("blade", "blunt") for b in ("steel_plates", "shell_bare"))
    print(f"block {blocks:.1f} dB, light blow {light:.1f}, heaviest {most:.1f}, knockout {min(ko):.1f} to {max(ko):.1f}")
    check(f"a knockout is the loudest of all", min(ko) > most)
    for n in ("knockout_steel", "knockout_shell"):
        for x in takes(n):
            parts = [power(middle(x), i / 100, i / 100 + 0.01) for i in range(15)]
            check(f"{n} lands at once (loudest after {np.argmax(parts) * 10} ms)", np.argmax(parts) < 3)
            check(f"{n} is one blow without a hole in it ({min(parts) - max(parts):.1f} dB)", min(parts) > max(parts) - 12.0)
    for n in ("fall_stone", "fall_steel"):
        hard, soft = (np.mean([loudness(x) for x in takes(f"{n}_{h}")]) for h in ("hard", "soft"))
        check(f"{n}: a hard fall is louder than a soft one", hard > soft + 3)


def lingers(x, decibels=30):
    """Seconds until a sound stays this far below its loudest moment."""
    x = middle(x)
    w = count(0.01)
    level = 10 * np.log10(np.convolve(x * x, np.ones(w) / w)[::w] + 1e-12)
    return np.flatnonzero(level > level.max() - decibels)[-1] * 0.01


def shape(weapon, body, size):
    """The mean of three takes, in decibels: how loud the edge (above 3500 Hz) is against the blow, how far the blow has
    faded after 0.12 seconds, how bright what comes after it is, how loud the swing is just before it, and how much of it
    is not the same on both sides. Then seconds until it is gone, and how loud it is."""
    rows = []
    for k in range(3):
        x, hit = with_swing(weapon, body, size, k)
        m = middle(x)
        at = max(power(m, hit, hit + 0.04), power(m, hit + 0.02, hit + 0.06))
        high = above(m, 3500.0, 4)
        side = (x[:, 0] - x[:, 1]) / 2
        alone = blow(weapon, body, size, k)
        rows.append((power(high, hit, hit + 0.04) - at, power(m, hit + 0.1, hit + 0.14) - at, power(high, hit + 0.1, hit + 0.5) - at,
                     power(m, hit - 0.04, hit) - at, power(side, hit + 0.02, hit + 0.15) - power(m, hit + 0.02, hit + 0.15), lingers(alone), loudness(alone)))
    return np.mean(rows, axis=0)


def check_shape():
    for weapon in ("blade", "blunt"):
        for body in BODIES:
            for i, size in enumerate(SIZES):
                edge, soon, bright, swing, sides, long, loud = shape(weapon, body, size)
                what = f"{weapon} on {body} {size}"
                if body == "steel_plates" or "-v" in sys.argv:
                    print(f"{what:32} edge {edge:5.1f}  after 0.12 s {soon:5.1f}  bright tail {bright:5.1f}  gone {long:.2f} s  swing {swing:5.1f}  sides {sides:5.1f}  {loud:.1f} dB")
                check(f"{what}: it bites ({edge:.1f} dB)", edge > -9.0)
                check(f"{what}: it is more than a click ({soon:.1f} dB)", soon > -24.0)
                check(f"{what}: a swing leads into it ({swing:.1f} dB)", -19.0 < swing < -3.0)
                check(f"{what}: it has a left and a right ({sides:.1f} dB)", -35.0 < sides < -8.0)
                check(f"{what}: it does not linger ({long:.2f} s)", long < (0.25, 0.28, 0.36, 0.45)[i])
                check(f"{what}: nothing bright rings on, as glass did ({bright:.1f} dB)", bright < -30.0)
                check(f"{what}: as loud as the owner chose it ({loud:.1f} dB)", abs(loud - (-19.6, -16.6, -13.9, -10.9)[i]) < 1.5)
    for weapon in ("blade", "blunt"):
        for size, peak in PEAK.items():
            for x in takes(f"swing_{weapon}_{size}"):
                at = loudest(x)
                check(f"swing_{weapon}_{size} is loudest just before the blow ({at:.3f} s, wanted {peak:.3f})", abs(at - peak) < 0.02)


def loudest(x):
    w = count(0.01)
    return np.argmax(np.convolve(middle(x) ** 2, np.ones(w) / w, "same")) / RATE


def check_lingers():
    """It strikes and is gone: the owner's rule for every sound."""
    for n in ("armor_gone_steel", "armor_gone_shell", "guard_broken", "fall_stone_hard", "fall_stone_soft", "fall_steel_hard", "fall_steel_soft", "block_blade", "block_blunt", "knockout_steel", "knockout_shell"):
        long = np.mean([lingers(x) for x in takes(n)])
        check(f"{n} does not linger ({long:.2f} s)", long < 0.7)


def check_moments():
    """What skills and moments add. None is louder than the blow it belongs to, and none outlasts a heavy one."""
    heavy = loudness(blow("blade", "steel_plates", "heavy"))
    for n in moments.recipes():
        made = takes(n)
        long, loud = np.mean([lingers(x) for x in made]), np.mean([loudness(x) for x in made])
        at = np.mean([loudest(x) for x in made])
        high = np.mean([part_between(middle(x), 3500, 20000) for x in made])
        print(f"{n:18} {loud:6.1f} dB  loudest after {at:.3f} s  gone {long:.2f} s  above 3500 Hz {high:4.0%}")
        check(f"{n} does not linger ({long:.2f} s)", long < 0.4)
        if n != "skill_whirl":  # goes round and round
            check(f"{n} is loudest when it should be ({at:.3f} s)", abs(at - LEADS_TO.get(n, 0.01)) < 0.035)
        if n != "break_out":
            check(f"{n} is no louder than a heavy blow ({loud:.1f} and {heavy:.1f} dB)", loud < heavy + 0.5)
        if n == "hit_counter":
            check(f"{n} is a sharp snap ({high:.0%})", high > 0.6)
        if n == "hit_armored":
            check(f"{n} is dull and stops dead ({high:.0%}, {long:.2f} s)", high < 0.05 and long < 0.15)
    quiet = max(loudness(x) for x in takes("perfect_cancel"))
    check(f"the tick of a perfect cancel is the quietest of all ({quiet:.1f} dB)", quiet < min(loudness(x) for n in moments.recipes() if n != "perfect_cancel" for x in takes(n)))


# For everything of bodies.py, by the beginning of its name: loudest within so many seconds, gone after so many, and no
# louder than this.
BODILY = {
    "pain": (0.08, 0.25, -19.0), "agony": (0.2, 0.45, -16.5),
    "step": (0.03, 0.12, -29.0), "stomp": (0.04, 0.2, -22.5), "roll": (0.1, 0.25, -25.0), "jump": (0.08, 0.25, -25.0), "dash": (0.1, 0.3, -22.0),
    "limp": (0.05, 0.2, -26.0), "fizzle": (0.1, 0.2, -28.0), "works": (0.04, 0.2, -24.0), "overdrive": (0.15, 0.25, -26.0),
    "power": (0.06, 0.36, -21.0), "glow": (0.06, 0.2, -27.0),
}


def check_bodies():
    """Cries, steps, dashes: short, quieter than the blows, and nobody can be mistaken for the other."""
    light = loudness(blow("blade", "steel_plates", "light"))
    cries = {}
    for n in bodies.recipes():
        made = takes(n)
        long, loud, at = (np.mean([how(x) for x in made]) for how in (lingers, loudness, loudest))
        pitch = np.mean([centre(x) for x in made])
        print(f"{n:24} {loud:6.1f} dB  loudest after {at:.3f} s  gone {long:.2f} s  middle {pitch:5.0f} Hz")
        kind = n.split("_")
        if n == "blade_flies":
            level = [power(middle(x), i / 10, i / 10 + 0.1) for x in made for i in range(8)]
            check(f"{n} is as loud all the way ({min(level):.1f} to {max(level):.1f} dB) and lasts as long as the slowest flies", max(level) - min(level) < 4.0 and all(len(x) / RATE > 50 / 60 for x in made))
            continue
        soon, gone, most = BODILY[kind[2] if kind[0] in ("machine", "throat") else kind[0]]
        check(f"{n} is at its loudest soon ({at:.3f} s)", at < soon)
        check(f"{n} strikes and is gone ({long:.2f} s)", long < gone)
        check(f"{n} is not too loud ({loud:.1f} dB)", loud < most)
        if kind[0] in ("step", "roll", "jump", "dash"):
            check(f"{n} is quieter than a light blow ({loud:.1f} and {light:.1f} dB)", loud < light - 3.0)
        elif kind[0] in ("machine", "throat"):
            cries[tuple(kind)] = (loud, long, pitch)
            for x in made:
                check(f"{n} has no hole in it ({hole(x):.1f} dB)", hole(x) > -9.0)
    for way in ("machine", "throat"):
        for who in ("striker", "vex"):
            little, much = cries[way, who, "pain"], cries[way, who, "agony"]
            check(f"{way} {who}: the worse one is louder and longer ({little[0]:.1f} and {much[0]:.1f} dB, {little[1]:.2f} and {much[1]:.2f} s)", little[0] + 1.5 < much[0] and little[1] + 0.05 < much[1])
        for says in ("pain", "agony"):
            # "too weird and deep, make them more faint" (#117)
            his, hers = cries[way, "striker", says], cries[way, "vex", says]
            check(f"{way} {says}: Striker is fainter than Vex ({his[0]:.1f} and {hers[0]:.1f} dB), and the deeper one ({his[2]:.0f} and {hers[2]:.0f} Hz)", his[0] < hers[0] - 4.0 and hers[2] > 1.2 * his[2])
            deep = max(depth(x) for x in takes(f"{way}_striker_{says}"))
            check(f"{way} {says}: Striker does not rumble ({deep * 100:.0f}% below 120 Hz)", deep < 0.05)
            high = min(pitch_of(x) for x in takes(f"{way}_striker_{says}"))
            check(f"{way} {says}: nor is he too deep ({high:.0f} Hz)", high > 120.0)
    for who in ("striker", "vex"):
        for says in ("pain", "agony"):
            one, other = cries["machine", who, says][0], cries["throat", who, says][0]
            check(f"{who} {says}: both voices are equally loud ({one:.1f} and {other:.1f} dB)", abs(one - other) < 1.0)


# For everything of stage.py: loudest within so many seconds, gone after so many, and no louder than this.
OF_STAGE = {
    "shock": (0.03, 0.3, -15.0), "wire": (0.03, 0.45, -13.5), "burn": (0.06, 0.32, -15.0),
    "warns": (0.15, 0.22, -23.0), "panel_goes": (0.02, 0.15, -27.0), "core_goes": (0.03, 0.35, -19.0), "fire_goes": (0.07, 0.3, -23.5),
    "horn_fight": (0.3, 0.45, -23.0), "horn_over": (0.55, 0.75, -22.5), "ring": (0.22, 0.35, -26.0),
    "crowd": (0.4, 0.85, -22.0), "menu_fight": (0.05, 0.2, -21.0), "menu": (0.02, 0.06, -28.0),
}


def check_stage():
    """Warnings are one short sign, what hurts is bright, the horn is not deep, and everything is gone soon."""
    light, heavy = (loudness(blow("blade", "steel_plates", size)) for size in ("light", "heavy"))
    of = {}
    for n in stage.recipes():
        made = takes(n)
        long, loud, at = (np.mean([how(x) for x in made]) for how in (lingers, loudness, loudest))
        high, low = (np.mean([part_between(middle(x), *part) for x in made]) for part in ((3500, 20000), (20, 120)))
        of[n] = (loud, long, high)
        print(f"{n:16} {loud:6.1f} dB  loudest after {at:.3f} s  gone {long:.2f} s  above 3500 Hz {high:4.0%}  below 120 Hz {low:4.0%}")
        soon, gone, most = OF_STAGE[next(k for k in OF_STAGE if n.startswith(k) or n.endswith(k))]
        check(f"{n} is at its loudest soon ({at:.3f} s)", at < soon)
        check(f"{n} is gone soon ({long:.2f} s)", long < gone)
        check(f"{n} is not too loud ({loud:.1f} dB)", loud < most and loud < heavy + 0.5)
        if n.startswith(("horn", "ring", "crowd")):
            check(f"{n} does not rumble ({low:.0%} below 120 Hz)", low < 0.03)
        if n.endswith("_warns"):
            check(f"{n} is much quieter than a light blow ({loud:.1f} and {light:.1f} dB)", loud < light - 3.0)
    for n in ("shock", "wire"):
        check(f"{n}: current is bright ({of[n][2]:.0%} above 3500 Hz)", of[n][2] > 0.08)
    check("the wire holds longer than a shock", of["wire"][1] > of["shock"][1] + 0.1)
    check("the horn at the end of a match is longer", of["horn_over"][1] > of["horn_fight"][1] + 0.2)
    check("and the one at the start is higher", pitch_of(takes("horn_fight")[0]) > 1.1 * pitch_of(takes("horn_over")[0]))
    # A cheer begins 20 ticks after the knockout. What is left of the blow then must not cover it, in every stage.
    for n in (n for n in of if n.startswith("crowd")):
        for body in ("steel", "shell"):
            over = min(
                max(level_between(x, 0.1, 0.4, *part) - level_between(y, 20 / 60 + 0.1, 20 / 60 + 0.4, *part) for part in ((250, 800), (800, 2600)))
                for x in map(middle, takes(n)) for y in map(middle, takes("knockout_" + body))
            )
            check(f"{n} is heard over the end of knockout_{body} ({over:.0f} dB above it)", over > 15.0)
    for n, way in (("ring_ours", 1), ("ring_theirs", -1), ("ring_moves", 0)):
        x = takes(n)[0]
        first, then = pitch_of(x[: count(0.09)]), pitch_of(x[count(0.12) : count(0.22)])
        goes = np.log2(then / first) * 12
        check(f"{n} goes {('down', 'nowhere', 'up')[way + 1]} ({goes:.1f} half tones)", goes * way > 3.0 if way else abs(goes) < 1.0)


def level_between(x, start, end, low, high):
    """Decibels of what lies between two pitches and two moments."""
    x = np.concatenate([x, np.zeros(count(2.0))])[count(start) : count(end)]
    power = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1.0 / RATE)
    return 10.0 * np.log10(power[(f >= low) & (f < high)].sum() + 1e-6)


def pitch_of(x):
    """How high a voice is, hertz: after how long it repeats itself, where it is loudest."""
    x = below(middle(x), 1200.0)
    at = np.argmax(np.convolve(x * x, np.ones(count(0.05)), "same"))
    x = x[max(at - count(0.04), 0) : at + count(0.05)]
    same = np.correlate(x, x, "full")[len(x) - 1 :] / np.arange(len(x), 0, -1)
    first, last = count(1 / 500.0), count(1 / 45.0)
    part = same[first:last]
    return RATE / (first + np.flatnonzero(part > 0.85 * part.max())[0])


def depth(x):
    """How much of its energy lies below 120 Hz, 0 to 1."""
    x = middle(x)
    share = np.abs(np.fft.rfft(x, max(len(x), 8192))) ** 2
    return share[np.fft.rfftfreq(max(len(x), 8192), 1 / RATE) < 120.0].sum() / share.sum()


def centre(x):
    """Where the middle of its energy lies, hertz."""
    x = middle(x)
    share = np.abs(np.fft.rfft(x, max(len(x), 8192))) ** 2
    return (share * np.fft.rfftfreq(max(len(x), 8192), 1 / RATE)).sum() / share.sum()


def hole(x):
    """How far it drops and comes back at most, in decibels, in pieces of 0.03 seconds, until it has faded by 20."""
    x = middle(x)
    w = count(0.03)
    level = 10 * np.log10(np.convolve(x * x, np.ones(w) / w, "valid")[:: count(0.005)] + 1e-12)
    level = level[: np.flatnonzero(level > level.max() - 20)[-1] + 1]
    return min(0.0, min(level[i] - min(level[: i + 1].max(), level[i:].max()) for i in range(len(level))))


def check_covered():
    """What tells you something must not hide under the blow it comes with: the armor breaks a few ticks later (#126)."""
    with open(os.path.join(SCRIPTS, "fight_sounds.gd"), encoding="utf-8") as f:
        after = int(re.search(r"BREAKS_AFTER := (\d+)", f.read())[1]) / 60
    for size in ("heavy", "crushing"):
        for body in ("steel", "shell"):
            for name, at in (("armor_gone_" + body, after), ("guard_broken", 0.0)):
                shares = []
                for weapon in ("blade", "blunt"):
                    for i, x in enumerate(takes(name)):
                        quiet = np.zeros((count(1.0), 2))
                        x, rest = lay(quiet, x, 0.1 + at), lay(quiet, blow(weapon, body + "_plates", size, i), 0.1)
                        shares.append(balance.heard(*(balance.spectrum(y[: count(1.0)], RATE) for y in (x, rest))))
                print(f"{name:17s} with a {size} blow on {body}: {min(shares):.0%} to {max(shares):.0%} of it is above the blow")
                check(f"{name} is heard with a {size} blow on {body} ({min(shares):.0%})", min(shares) > 0.3)


def check_music():
    """Each piece is as loud as the others where it goes round, and its end runs into the moment to which it goes back."""
    with open(PLAYER, encoding="utf-8") as f:
        backs = {name: float(back) for name, back in re.findall(r'"(\w+)": \{"back": ([\d.]+)', f.read())}
    there = {f[:-4] for f in os.listdir(MUSIC) if f.endswith(".ogg")}
    check(f"music: files {sorted(there)}, the game plays {sorted(backs)}", there == set(backs) == set(music.PIECES))
    for name in sorted(there & set(backs)):
        x, rate = soundfile.read(os.path.join(MUSIC, name + ".ogg"), always_2d=True)
        back, w = round(backs[name] * rate), round(0.1 * rate)
        loud, top = music.lufs(x[back:], rate), 20 * np.log10(np.abs(x).max())
        check(f"{name} is as loud as agreed ({loud:.1f})", abs(loud - music.LOUD) < 0.5)
        check(f"{name} has room above it ({top:.1f} dB)", top < -6.0)
        # the last tenth of a second has to be what comes before `back`, sample for sample
        end, before = x[-w:].ravel(), x[back - w : back].ravel()
        alike = (end * before).sum() / np.sqrt((end**2).sum() * (before**2).sum() + 1e-12)
        check(f"the end of {name} runs into where it goes back to ({alike:.3f} alike)", alike > 0.97)
        level = [10 * np.log10((p**2).mean() + 1e-12) for p in np.array_split(x[back:], len(x[back:]) // (2 * w))]
        check(f"{name} has no hole where it goes round ({min(level) - np.median(level):.0f} dB)", min(level) > np.median(level) - 20.0)
        check(f"{name} does not go back to its beginning", 5.0 < backs[name] < len(x) / rate / 2)
    return len(there)


def main():
    number = check_files()
    check_sizes()
    check_rest()
    check_shape()
    check_lingers()
    check_moments()
    check_bodies()
    check_stage()
    check_covered()
    pieces = check_music()
    print("\n".join("FAULT " + f for f in faults) or f"{number} sounds and {pieces} pieces of music, all as they should be")
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
