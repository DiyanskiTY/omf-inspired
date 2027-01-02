"""The sounds of a blow: the swing before it, what strikes, what is struck, its weight, a block, a broken guard, a fall, a knockout.

The first ones sounded "like you get hit with a mop" (the owner). Measured next to three games the owner named, they had
no edge, were over after a tenth of a second, came out of nothing and out of one point. So here every blow has
  a swing that rushes in before it (`swing_*`, its loudest moment lies `PEAK` seconds after it begins),
  a crack: everything at once, for a hundredth of a second,
  a bite: steel that slices, or a bone and a plate that break,
  a body that stays for a moment, and
  a deep drop under it.
Only what those games do was measured, how loud when; no sound of theirs is in here. Then the owner found them too long,
too loud and too full of echo and glass, and of three shorter ones chose the shortest. A recipe the owner has chosen
stays as it is, to the last byte of its files.
"""

import numpy as np

from synth import (
    RATE, above, as_loud_as, below, between, boom, chance, clock, count, crumbs, crush, decay, ease, lay, metal, mix,
    mould, noise, recorded, room, rush, snap, trim,
)

TAKES = 3

# Pieces of recordings by what they are good for (pictures of time and pitch, and measured). All in raw/, see SOURCES.md.
BREAK, WOOD, HUNDRED, SECOND, STEEL = "rd_break/bfh1_", "rd_metalwood/", "rd_100/", "rd_100v2/sfx100v2_", "still_north/"
CRACK = [BREAK + "hit_05.ogg", SECOND + "misc_14.ogg", SECOND + "misc_31.ogg"]
BONE = [BREAK + "breaking_02.ogg", WOOD + "wood_cracking_02.ogg", BREAK + "wood_breaking_02.ogg"]
SNAP = [WOOD + "wood_breaking_01.ogg", WOOD + "wood_breaking_02.ogg", WOOD + "wood_hit_01.ogg"]
THUD = [BREAK + "hit_08.ogg", BREAK + "wood_hit_03.ogg", SECOND + "wood_hit_02.ogg"]
SLAM = [HUNDRED + "metal_09.ogg", BREAK + "hit_06.ogg", HUNDRED + "metal_03.ogg"]
PLATE = [BREAK + "metal_hit_04.ogg", HUNDRED + "metal_06.ogg", BREAK + "metal_hit_05.ogg"]
SHEET = [WOOD + "metal_sheet_01.ogg", WOOD + "metal_sheet_02.ogg", WOOD + "metal_sheet_05.ogg"]
TEAR = [WOOD + "metal_sheet_03.ogg", BREAK + "misc_07.ogg", WOOD + "metal_sheet_06.ogg"]
BROKEN = ["crunch/impactcrunch04.flac", "crunch/impactcrunch03.flac", BREAK + "misc_06.ogg"]
PIECES = [WOOD + "metal_falling_01.ogg", BREAK + "metal_falling_02.ogg", BREAK + "metal_falling_01.ogg"]
PARRIED = [STEEL + "sabre_katana_blade_on_blade_10.flac", STEEL + "sabre_katana_blade_on_blade_13.flac", STEEL + "norse_sword_katana_blade_on_blade_13.flac"]
SHAFT = [STEEL + "spear_spear_haft_on_haft_1.flac", STEEL + "spear_spear_haft_on_haft_5.flac", STEEL + "axe_spear_haft_on_haft_1.flac"]
CLACK = [WOOD + "metal_hit_05.ogg", WOOD + "metal_hit_01.ogg", BREAK + "metal_hit_06.ogg"]
STONES = [BREAK + "rock_breaking_01.ogg", SECOND + "stones_01.ogg", BREAK + "rock_falling_09.ogg"]
CLASH = [f"star/sword_clash.{i}.ogg" for i in (1, 3, 8)]  # edge on edge, all of it above 3500 Hz
RING = [f"star/sword_clash.{i}.ogg" for i in (9, 1, 10)]  # the same, but it rings on
HISS = [f"star/sword.{i}.ogg" for i in (2, 3, 4)]  # a sword through the air
DRAW = [f"still_north/sabre_draw_{i}.flac" for i in (1, 2, 3)]  # steel along steel
RUBBLE = [f"rd_break/bfh1_{name}.ogg" for name in ("falling_04", "metal_falling_01", "falling_01", "rock_falling_03", "metal_falling_02", "falling_05", "rock_falling_01", "rock_falling_08")]
CRUNCH = ["crunch/impactcrunch04.flac", "crunch/impactcrunch03.flac", "rd_break/bfh1_hit_01.ogg"]

# The character the owner chose ("tight"). Each pair is for a small and a big blow.
EDGE, MID, LOW = (1.0, 0.0), (-1.0, -1.0), (-6.0, -5.0)  # decibels at the hit: above 3500 Hz, between, below 400 Hz
LASTS = (0.36, 0.33)  # how long it rings on
SPLINTERS = 2.0  # how much faster the edge fades than the rest
TOP, BOTTOM, FALLS, ROLLS = 210.0, 54.0, 0.035, 0.8  # the deep punch: hertz at its start and end, seconds to get there, how long it goes on
DEEP = -1.5  # decibels for it
HALL = (0.2, -23.0)  # seconds the room rings, and how loud
LOUD = -2.5  # decibels for everything but the swings
PEAK = {"small": 5.0 / 60.0, "big": 8.0 / 60.0}  # when a swing is loudest: the tick before the blow
LAYER = 0.62  # the tip of a single layer stays below this


class Take:
    """One take of a sound: picks its own recordings and its own chance."""

    def __init__(self, name, number):
        self.r = chance(f"{name} {number}")
        self.number = number

    def piece(self, files, seconds, speed=1.0, loud=0.4):
        """Another recording for each take, a little faster or slower each time."""
        return recorded(files[self.number % len(files)], 0.0, seconds, speed * self.r.uniform(0.96, 1.04), loud)

    def gone(self, seconds):
        """Where broken glass used to be, which the owner did not want. It still takes its turn, or all chance after it
        would fall differently, and the sound would not be the one they chose."""
        self.r.uniform()
        return np.zeros(count(seconds))

    def rubble(self, seconds, speed):
        """What comes down after a blow, without a gap: recordings of falling pieces, one laid over the end of the other."""
        out, at, i = np.zeros(0), 0.0, int(self.r.integers(len(RUBBLE)))
        while at < seconds:
            x = recorded(RUBBLE[i % len(RUBBLE)], 0.0, 1.6, speed * self.r.uniform(0.9, 1.1))
            even = np.sqrt(np.convolve(x * x, np.ones(2205) / 2205, "same")) + 0.02 * np.abs(x).max()
            x = x[: int(np.flatnonzero(even > 0.1 * even.max())[-1])]
            out = mix(out, (ease(x / even[: len(x)] ** 0.7, 0.02, 0.08), 1.0, at))
            at += max(len(x) / RATE - 0.12, 0.1) * 0.6
            i += 1
        return out

    def done(self, x, big, decibels, sharp=1.0, edge=0.0, lasts=1.0, lowest=90.0, wet=0.0):
        """What every blow has in common. First dense, then brought to the shape of a blow that stays: each part of it,
        low, middle and edge, gets as loud as it should be and fades as slowly as it should. The crack comes last, on
        top, and the room round it all."""
        fades = (28.0 if big else 38.0) / (LASTS[big] * lasts)  # decibels a second
        x = crush(above(x, lowest), 2.2)
        long = min(36.0 / fades, 1.4)
        loud = np.sqrt((x[: count(0.06)] ** 2).mean())
        x = lay(np.zeros(count(long)), x[: count(long)])
        fell = self.rubble(long, 0.6 if big else 0.8)[: count(long) - count(0.03)]
        x = mix(x, (fell / np.sqrt((fell**2).mean()), 0.25 * loud, 0.03))
        x = mould(x, self.r, (LOW[big], -0.8 * fades), (MID[big], -fades), (EDGE[big] + edge, -SPLINTERS * fades))
        x = mix(x, (snap(self.r, 0.009), 0.6 * sharp))
        x = crush(x, 1.3)
        x = trim(x, long)
        return as_loud_as(room(x, self.r, HALL[0] * (1.0 if big else 0.7), HALL[1] + wet), decibels + LOUD, LAYER)


def spark(r, seconds, number):
    """Electricity: tiny dry clicks that come in bursts."""
    return crumbs(r, seconds, number, lambda q: above(noise(q, 0.006, 0.006), 3000.0), 1.4)


def rattle(r, seconds, number, lowest):
    """Loose metal that goes on shaking."""
    return crumbs(r, seconds, number, lambda q: metal(q, 0.05, lowest * q.uniform(0.8, 1.3), 5, 0.05), 1.3)


def falling(seconds, top, low):
    """A tone that sinks: something has given way."""
    t = clock(seconds)
    f = low + (top - low) * np.exp(-t / (seconds * 0.35))
    turns = 2 * np.pi * np.cumsum(f) / RATE
    x = np.sin(turns) + 0.5 * np.sin(1.507 * turns) + 0.3 * np.sin(2.76 * turns)
    return ease(x / 1.8 * decay(seconds, seconds * 1.3), 0.004, seconds * 0.4)


# ---- before the blow

def swing(t, blade, big):
    """Air that is torn open: it comes, is loudest for an instant, and is gone. A blade hisses on top of it."""
    size = "big" if big else "small"
    peak = PEAK[size]
    long = peak * 2.1
    heavy = 0.6 if big else 1.0
    x = mix(
        (rush(t.r, long, peak, 260.0 * heavy, 1500.0 * heavy, 0.9), 1.0),
        (rush(t.r, long, peak, 900.0 * heavy, 5200.0 * heavy, 0.7), (1.0 if blade else 0.4)),
        (rush(t.r, long, peak, 70.0, 320.0 * heavy, 0.8), 1.1 if big else 0.5),
    )
    if blade:
        hiss = t.piece(HISS, 0.5, 0.8 if big else 1.15, 0.05)
        at = np.argmax(np.convolve(np.abs(hiss), np.ones(441) / 441, "same")) / RATE
        cut = hiss[max(int((at - peak) * RATE), 0):]
        x = mix((x, 1.0), (ease(trim(cut, long), 0.02, 0.05), 0.35, max(peak - at, 0.0)))
    return as_loud_as(room(x, t.r, 0.35, -14.0), -18.5 if big else -23.0, LAYER)


# ---- what strikes

def strike_blade(t, big):
    """An edge that goes through: it clashes, screams along the steel and is out again on the other side."""
    speed = 0.78 if big else 1.0
    x = mix(
        (t.piece(CLASH, 0.3, speed), 0.9),
        (between(t.piece(DRAW, 0.45 if big else 0.25, 0.9 * speed, 0.3), 1200.0, 12000.0), 0.75),
        (t.piece(CRUNCH, 0.3, 1.1 * speed, 0.3), 0.8),
        (t.piece(SNAP, 0.2, speed), 0.7),
        (t.piece(THUD, 0.15, 0.9 * speed), 0.9),
        (rush(t.r, 0.22, 0.012, 1500.0, 9000.0, 0.6), 0.8),
        (above(t.piece(RING, 0.5, 0.7), 2500.0) if big else np.zeros(1), 0.5, 0.01),
    )
    return t.done(x, big, -14.0 if big else -18.0, edge=1.5)


def strike_blunt(t, big):
    """A fist, an elbow or a shin like a hammer: a whip crack, and what it lands on breaks."""
    speed = 0.75 if big else 1.0
    x = mix(
        (t.piece(CRACK, 0.08, speed), 1.0),
        (t.piece(SNAP, 0.3, 0.9 * speed), 1.0),
        (t.piece(CRUNCH, 0.35, 0.95 * speed, 0.3), 0.9),
        (t.piece(THUD, 0.2, 0.9 * speed), 1.1),
        (t.piece(BONE, 0.25, 0.8 * speed), 0.6),
        (rush(t.r, 0.16, 0.006, 900.0, 5000.0, 0.8), 0.6),
    )
    return t.done(x, big, -14.0 if big else -18.0, edge=-1.5)


# ---- what is struck

def body(t, steel, plates, big):
    """Armor is thick metal that bends and throws splinters. Without it something inside tears, and current jumps out."""
    speed = 0.72 if big else 0.95
    if plates:
        x = mix(
            (t.piece(PLATE if steel else CLACK, 0.4, speed), 1.0),
            (t.piece(SLAM, 0.4, speed), 0.9),
            (t.piece(SHEET, 0.5, 0.8 * speed, 0.3), 0.9 if steel else 0.4),
            (t.gone(0.5), 1.0, 0.012),
            (rattle(t.r, 0.45, 26 if big else 12, 1500.0 if steel else 3000.0), 0.4, 0.03),
        )
    else:
        x = mix(
            (t.piece(BROKEN, 0.5, 0.85 * speed, 0.3), 1.1),
            (t.piece(TEAR, 0.5, 0.9 * speed, 0.2), 0.9 if steel else 0.5),
            (t.piece(SLAM if steel else BONE, 0.4, 0.9 * speed), 0.9),
            t.gone(0.2),
            (spark(t.r, 0.45, 70 if big else 34), 0.9, 0.015),
        )
    return t.done(x, big, -15.5 if big else -20.0, sharp=0.35, lasts=1.15)


# ---- its weight

def weight(t, size):
    """The drop you feel. Bigger blows start higher, end deeper and take longer."""
    lower, seconds, decibels = [(1.35, 0.2, -21.5), (1.2, 0.27, -19.0), (1.06, 0.4, -15.5), (1.0, 0.58, -13.0)][size]
    x = boom(seconds * ROLLS, TOP * lower, BOTTOM * lower, FALLS * (0.7 + 0.15 * size), 2.6)
    return as_loud_as(x, decibels + DEEP + LOUD, 0.8)


# ---- what did not get through, and what gave way

def block(t, blade):
    """Hard, bright and short, without any depth: nothing got through."""
    x = mix(
        (t.piece(PARRIED if blade else SHAFT, 0.35, 0.95), 0.9),
        (t.piece(CLASH if blade else CLACK, 0.3, 1.0 if blade else 0.8), 1.0),
        (t.piece(CRACK, 0.05), 0.6),
        (metal(t.r, 0.4, 980.0 if blade else 560.0, 9, 0.35), 0.45 if blade else 0.35),
    )
    x = mix(crush(above(x, 300.0, 4), 1.8), (snap(t.r, 0.006), 0.8))
    x = trim(x * 10.0 ** (-1.2 * np.arange(len(x)) / RATE / 0.2), 0.26)
    return as_loud_as(room(above(x, 300.0, 4), t.r, 0.4, -16.0), -18.5 + LOUD, LAYER)


def guard_broken(t):
    """It splinters, then a tone that sinks: strike now."""
    x = mix(
        (t.piece(SNAP, 0.4, 0.75), 1.0),
        (t.piece(BROKEN, 0.5, 0.9), 0.9),
        (t.gone(0.6), 1.0, 0.015),
        (t.piece(CLASH, 0.3, 0.8), 0.6),
    )
    x = t.done(x, True, -15.0, lasts=1.1, lowest=150.0)
    tone = room(falling(0.6, 1500.0, 330.0), t.r, 0.6, -12.0)
    return as_loud_as(mix(x, (tone, 0.42 * np.abs(x).max() / np.abs(tone).max(), 0.07)), -15.0 + LOUD, 0.8)


def armor_gone(t, steel):
    """The last of the armor bursts and comes down in pieces."""
    x = mix(
        (t.piece(BROKEN, 0.5, 0.75), 1.0),
        (t.piece(SHEET, 0.5, 0.7) if steel else t.gone(0.5), 0.9),
        (t.piece(PIECES, 0.9) if steel else t.gone(0.9), 0.9, 0.05),
        (rattle(t.r, 0.8, 40, 1500.0 if steel else 3200.0), 0.5, 0.08),
    )
    return t.done(x, True, -15.5, lasts=1.5, lowest=120.0)


# ---- down

def fall(t, steel_floor, hard):
    """A body that comes down on the floor."""
    x = mix(
        (t.piece(SLAM, 0.6, 0.62 if hard else 0.85), 1.1),
        (t.piece(SHEET if steel_floor else STONES, 0.6, 0.65 if steel_floor else 0.8), 0.8, 0.006),
        (metal(t.r, 0.8, 150.0, 9, 0.7), 0.5 if steel_floor else 0.0),
        (rattle(t.r, 0.5, 24 if hard else 10, 1100.0), 0.5, 0.05),
    )
    x = t.done(x, hard, -15.0 if hard else -21.5, sharp=0.2, edge=-5.0, lasts=1.1)
    deep = as_loud_as(boom(0.5 if hard else 0.25, TOP * 0.7, BOTTOM, FALLS, 2.2), (-14.5 if hard else -22.0) + DEEP, 0.7)
    return as_loud_as(mix(x, deep), (-12.5 if hard else -19.0) + LOUD, 0.85)


def knockout(t, steel):
    """The heaviest blow there is, all of it at once, and a body that gives up under it. It used to be a crack, a tenth of
    a second of nothing and then the blow, which the owner heard as a sound with its beginning cut off."""
    blow = mix(
        (t.piece(CLASH, 0.5, 0.75), 1.0),
        (t.piece(CRACK, 0.08, 0.8), 1.0),
        (t.piece(SNAP, 0.3, 0.7), 0.9),
        (t.piece(SLAM, 0.8, 0.55), 1.1),
        (t.piece(BROKEN, 0.8, 0.6, 0.3), 1.0),
        (t.piece(SHEET, 0.6, 0.55) if steel else spark(t.r, 0.5, 60), 0.7),
        (t.piece(PIECES, 1.2, 0.75) if steel else rattle(t.r, 0.8, 40, 3200.0), 0.6, 0.06),
    )
    blow = t.done(blow, True, -11.0, sharp=1.4, lasts=1.6)
    deep = as_loud_as(boom(0.66, TOP * 1.15, BOTTOM * 0.88, FALLS * 1.5, 3.0), -9.6, 0.85)
    # What gives up: a motor that runs down, or the current that fails.
    long = 0.42
    s = clock(long)
    turns = 2 * np.pi * np.cumsum((150.0 if steel else 620.0) * (0.12 + 0.88 * np.exp(-s / 0.16))) / RATE
    saw = np.sign(np.sin(turns)) * 0.5 + np.sin(turns * 2.01) * 0.3
    grind = 0.55 + 0.45 * np.sign(np.sin(turns * (0.25 if steel else 0.08)))
    dies = ease(below(saw * grind, 1500.0 if steel else 3500.0) * decay(long, 1.2), 0.02, 0.25)
    if not steel:
        dies = mix((dies, 0.7), (spark(t.r, long, 50), 0.8))
    return as_loud_as(mix(blow, deep, (as_loud_as(dies, -21.0), 1.0, 0.16)), -7.5 + LOUD, 0.94)


def recipes():
    """name -> what makes one take of it."""
    made = {}
    for big in (False, True):
        size = "big" if big else "small"
        for weapon, blade in (("blade", True), ("blunt", False)):
            made[f"swing_{weapon}_{size}"] = lambda t, blade=blade, big=big: swing(t, blade, big)
        made["strike_blade_" + size] = lambda t, big=big: strike_blade(t, big)
        made["strike_blunt_" + size] = lambda t, big=big: strike_blunt(t, big)
        for skin, steel in (("steel", True), ("shell", False)):
            for worn, plates in (("plates", True), ("bare", False)):
                made[f"body_{skin}_{worn}_{size}"] = lambda t, s=steel, p=plates, big=big: body(t, s, p, big)
    for i, size in enumerate(["light", "medium", "heavy", "crushing"]):
        made["punch_" + size] = lambda t, i=i: weight(t, i)
    made["block_blade"] = lambda t: block(t, True)
    made["block_blunt"] = lambda t: block(t, False)
    made["guard_broken"] = guard_broken
    for skin, steel in (("steel", True), ("shell", False)):
        made["armor_gone_" + skin] = lambda t, steel=steel: armor_gone(t, steel)
        made["knockout_" + skin] = lambda t, steel=steel: knockout(t, steel)
    for floor, steel in (("stone", False), ("steel", True)):
        for how, hard in (("hard", True), ("soft", False)):
            made[f"fall_{floor}_{how}"] = lambda t, steel=steel, hard=hard: fall(t, steel, hard)
    return made
