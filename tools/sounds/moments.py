"""What a skill sounds like on top of its swing and its blow, and the moments of a fight that are no blow at all: a counter,
super armour, a perfect dodge, breaking out, catching yourself, a wall.

The owner's rule for all of them: it strikes and is gone. So each has its loudest moment at once, or at the instant it
leads up to, and is over after about a third of a second, with hardly any room round it and no glass. Striker is steel,
Vex is current and light.
"""

import numpy as np

from blows import (
    BONE, BROKEN, CLACK, CLASH, CRACK, DRAW, LAYER, PLATE, RING, SHEET, SLAM, SNAP, THUD, rattle, spark,
)
from synth import RATE, above, as_loud_as, below, between, boom, clock, count, crush, decay, ease, lay, metal, mix, room, rush, snap, trim


def short(t, x, long, decibels, lowest=90.0, hard=1.6, fades=22.0):
    """Dense, and gone after `long` seconds. `fades`: decibels it loses on the way there, by itself."""
    x = trim(crush(above(x, lowest), hard), long)
    x = x * 10.0 ** (-fades / 20.0 * np.arange(len(x)) / len(x))
    return as_loud_as(room(x, t.r, 0.14, -24.0), decibels, LAYER)


def gliding(x, first, then, seconds):
    """Played at a speed that changes on the way: it climbs or sinks."""
    at = np.cumsum(np.linspace(first, then, count(seconds)))
    return np.interp(at, np.arange(len(x)), x, right=0.0)


def tone(seconds, first, then, falls):
    """Current: a hollow tone that slides from one pitch to another."""
    f = then + (first - then) * np.exp(-clock(seconds) / falls)
    turns = 2 * np.pi * np.cumsum(f) / RATE
    return np.tanh(2.0 * np.sin(turns) + 0.7 * np.sin(2.01 * turns)) * 0.7


# ---- Striker's skills

def rise(t):
    """Q: steel pulled upwards, fastest as the blade meets them (0.08 seconds after it begins)."""
    x = mix(
        (gliding(between(t.piece(DRAW, 0.6, 0.8, 0.3), 700.0, 12000.0), 0.7, 1.9, 0.26), 1.0),
        (rush(t.r, 0.26, 0.085, 300.0, 6500.0, 0.7), 1.0),
        (t.piece(CLASH, 0.08, 1.1), 0.3),
    )
    return short(t, x, 0.26, -19.5, fades=0.0)


def whirl(t):
    """E: the blade goes round him, once for each blow: it hums, and swells every 5 ticks."""
    long = 0.42
    s = clock(long)
    hum = metal(t.r, long, 330.0, 8, 3.0, bright=0.8) + 1.4 * between(t.piece(DRAW, long, 0.6, 0.3), 900.0, 9000.0)[: len(s)]
    turns = 0.25 + 0.75 * np.cos(np.pi * (s - 0.083) * 12.0) ** 4
    return short(t, mix(hum * turns, (rush(t.r, long, 0.083, 200.0, 2400.0, 0.9), 0.7)), long, -21.5, fades=8.0)


def wave(t, big):
    """R: air cracks open as the blade lets go, and something heavy leaves."""
    speed = 0.72 if big else 1.0
    x = mix(
        (snap(t.r, 0.01), 1.0),
        (t.piece(CRACK, 0.08, speed), 0.9),
        (above(t.piece(RING, 0.3, 0.8 * speed), 1800.0), 0.7),
        (gliding(rush(t.r, 0.6, 0.02, 900.0, 7000.0, 0.8), 1.4 * speed, 0.6 * speed, 0.3), 1.0),
        (boom(0.26 if big else 0.16, 330.0 * speed, 85.0 * speed, 0.03), 0.9),
    )
    return short(t, x, 0.34 if big else 0.24, -14.5 if big else -17.0, lowest=60.0)


def storm(t):
    """F: the sword comes out of its sheath and he shoots in, loudest as the first cut lands (0.2 seconds)."""
    x = mix(
        (t.piece(CLACK, 0.06, 0.9), 0.9),
        (gliding(t.piece(DRAW, 0.8, 0.8, 0.3), 0.8, 1.7, 0.24), 0.9, 0.01),
        (rush(t.r, 0.3, 0.2, 90.0, 2600.0, 1.0), 1.3),
    )
    return as_loud_as(room(crush(above(x, 70.0), 1.6), t.r, 0.14, -24.0), -17.0, LAYER)


# ---- Vex's skills

def slip(t):
    """Q: current jumps and the air closes behind her."""
    x = mix(
        (snap(t.r, 0.006), 0.5),
        (rush(t.r, 0.24, 0.03, 700.0, 6500.0, 0.8), 1.0),
        (between(tone(0.16, 1500.0, 190.0, 0.035), 200.0, 6000.0) * decay(0.16, 0.2), 0.45),
        (spark(t.r, 0.2, 40), 0.7),
    )
    return short(t, x, 0.24, -20.0)


def slide(t):
    """Blades slide out of her arms and lock."""
    x = mix(
        (t.piece(CLACK, 0.05, 1.3), 0.7),
        (above(gliding(t.piece(DRAW, 0.5, 1.2, 0.3), 1.2, 2.0, 0.1), 1500.0), 0.8, 0.004),
        (t.piece(CLACK, 0.06, 1.0), 1.0, 0.085),
        (above(metal(t.r, 0.1, 2100.0, 5, 0.1), 1500.0), 0.5, 0.085),
    )
    return as_loud_as(room(trim(crush(above(x, 250.0), 1.5), 0.2), t.r, 0.12, -24.0), -21.0, LAYER)


def pulse(t):
    """E and F: light bursts out of her hand, a short deep push with current on it."""
    x = mix(
        (snap(t.r, 0.008), 0.9),
        (boom(0.2, 520.0, 105.0, 0.022), 1.0),
        (between(tone(0.14, 2600.0, 300.0, 0.02), 300.0, 7000.0) * decay(0.14, 0.12), 0.5),
        (spark(t.r, 0.2, 55), 0.9),
    )
    return short(t, x, 0.24, -17.5, lowest=70.0)


def overdrive(t):
    """F: current climbs up both arms, until the fist goes (0.17 seconds)."""
    long = 0.2
    s = clock(long)
    climbs = (s / long) ** 1.5
    x = mix(
        (between(tone(long, 130.0, 1500.0, 0.12), 150.0, 7000.0) * climbs, 0.9),
        (spark(t.r, long, 60)[::-1].copy(), 0.9),
        (rush(t.r, long, 0.165, 150.0, 4500.0, 0.9), 0.9),
    )
    return as_loud_as(room(ease(crush(above(x, 90.0), 1.7), 0.002, 0.02), t.r, 0.12, -24.0), -18.5, LAYER)


def inside(t):
    """The second blow of Inner Pulse: dull, because it goes off within them, and then it breaks out of their back."""
    x = mix(
        (below(t.piece(SLAM, 0.3, 0.6), 700.0), 1.2),
        (boom(0.34, 260.0, 46.0, 0.04, 3.0), 1.1),
        (t.piece(BROKEN, 0.25, 0.9, 0.3), 0.9, 0.03),
        (spark(t.r, 0.22, 60), 0.9, 0.03),
    )
    return short(t, x, 0.36, -14.0, lowest=45.0, hard=2.0)


def joint(t):
    """A joint gives way, a knee or both shoulders: it snaps, and the motor in it dies."""
    long = 0.2
    dying = between(tone(long, 1700.0, 210.0, 0.06), 250.0, 5000.0) * np.sign(np.sin(2 * np.pi * 47.0 * clock(long))).clip(0.25, 1.0)
    x = mix(
        (t.piece(SNAP, 0.14, 1.1), 1.0),
        (t.piece(BONE, 0.14, 0.9), 0.8),
        (t.piece(CRACK, 0.06, 1.2), 0.8),
        (dying * decay(long, 0.3), 0.45, 0.025),
        (spark(t.r, 0.2, 36), 0.6, 0.02),
    )
    return short(t, x, 0.28, -16.5, lowest=150.0)


# ---- moments

def counter(t):
    """On top of a blow that caught them as they struck: one sharp snap."""
    x = mix(
        (snap(t.r, 0.007), 1.0),
        (t.piece(SNAP, 0.1, 1.35), 1.0),
        (t.piece(CRACK, 0.06, 1.4), 1.0),
        (above(t.piece(CLASH, 0.1, 1.2), 2500.0), 0.5),
    )
    return short(t, x, 0.16, -15.5, lowest=500.0, hard=2.2)


def armored(t):
    """Super armour: a dull clang that stops dead. They took it and went on."""
    x = mix(
        (t.piece(PLATE, 0.14, 0.6), 1.0),
        (t.piece(THUD, 0.1, 0.8), 0.8),
        (metal(t.r, 0.14, 210.0, 6, 0.5), 0.8),
    )
    x = below(crush(x, 1.8), 1500.0)[: count(0.12)]
    return as_loud_as(ease(x, 0.0005, 0.012), -16.0, LAYER)


def dodged(t):
    """A perfect dodge: the blow tears past your ear, and is cut off."""
    x = rush(t.r, 0.16, 0.05, 1100.0, 8500.0, 0.6)
    low = rush(t.r, 0.16, 0.055, 180.0, 900.0, 0.8)
    sides = np.linspace(-0.85, 0.85, len(x))
    x = mix((x, 1.0), (low, 0.7), (snap(t.r, 0.005), 0.35, 0.05))[: len(sides)]
    both = np.stack([x * np.sqrt((1.0 - sides) / 2.0), x * np.sqrt((1.0 + sides) / 2.0)], axis=1)
    return as_loud_as(ease(both, 0.002, 0.04), -17.5, LAYER)


def break_out(t):
    """Breaking out: everything that held you flies off at once."""
    x = mix(
        (snap(t.r, 0.012), 1.0),
        (t.piece(CRACK, 0.08, 0.8), 1.0),
        (t.piece(SLAM, 0.3, 0.7), 1.0),
        (gliding(rush(t.r, 0.9, 0.03, 500.0, 5000.0, 1.0), 1.5, 0.45, 0.4), 1.2),
        (boom(0.4, 290.0, 46.0, 0.05, 3.0), 1.1),
    )
    return short(t, x, 0.42, -12.5, lowest=40.0, hard=2.2)


def caught(t):
    """Catching yourself before you hit the floor: a palm on it, and up."""
    x = mix(
        (t.piece(THUD, 0.1, 1.1), 1.0),
        (t.piece(CLACK, 0.06, 0.8), 0.5),
        (rush(t.r, 0.2, 0.05, 250.0, 2400.0, 0.8), 0.9, 0.01),
    )
    return short(t, x, 0.2, -20.0)


def wall(t):
    """Thrown against a wall: all of them at once, and the wall gives a little."""
    x = mix(
        (t.piece(SLAM, 0.3, 0.7), 1.1),
        (t.piece(SHEET, 0.3, 0.6, 0.3), 0.7),
        (t.piece(THUD, 0.2, 0.7), 1.0),
        (rattle(t.r, 0.25, 16, 1100.0), 0.4, 0.03),
        (boom(0.3, 170.0, 52.0, 0.035), 1.0),
    )
    return short(t, x, 0.36, -14.5, lowest=45.0, hard=2.0)


def rhythm(t):
    """A perfect cancel: the edge ticks once. Small, because you hear it all the time when you play well."""
    x = lay(above(t.piece(CLASH, 0.05, 1.3), 3000.0), above(metal(t.r, 0.07, 3100.0, 4, 0.06), 2500.0) * 0.5)
    return as_loud_as(trim(x, 0.07), -25.0, LAYER)


def recipes():
    """name -> what makes one take of it."""
    return {
        "skill_rise": rise, "skill_whirl": whirl, "skill_storm": storm,
        "skill_wave_small": lambda t: wave(t, False), "skill_wave_big": lambda t: wave(t, True),
        "skill_slip": slip, "skill_slide": slide, "skill_pulse": pulse, "skill_overdrive": overdrive,
        "hit_inside": inside, "hit_joint": joint, "hit_counter": counter, "hit_armored": armored,
        "perfect_dodge": dodged, "break_out": break_out, "tech": caught, "wall_bounce": wall, "perfect_cancel": rhythm,
    }
