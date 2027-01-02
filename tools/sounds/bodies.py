"""What a body sounds like that is not struck: a short cry, what touches the floor, dashes, and what is broken or lit in it.

Nobody speaks, and only somebody who is hit cries out, seldom (the owner, #119). In two ways, which the player chooses on the
page "Sound" (#120):
  machine  Striker's motors strain and grind, Vex's current jumps and stutters.
  throat   Striker grunts, short and dry, with a little steel in it. Vex has short breaths with metal in them.
Grunts with a blow and a last breath were built too and taken out (#118). The rule for every sound holds here too: it strikes
and is gone. Nothing hums on. Steps are quiet, because you hear them all the time.
"""

import numpy as np

from blows import CLACK, DRAW, LAYER, PLATE, STONES, TEAR, THUD, spark
from moments import gliding, tone
from synth import RATE, above, as_loud_as, bend, between, boom, clock, count, crush, decay, ease, lay, metal, mix, noise, room, rush, trim


def done(x, r, decibels, lowest=60.0, hard=1.4, wet=-24.0):
    return as_loud_as(room(crush(above(x, lowest), hard), r, 0.12, wet), decibels, LAYER)


# ---- cries

def swell(seconds, comes, holds, falls):
    """How loud a voice is over time: up in `comes` seconds, stays for `holds`, then loses 60 dB in `falls`."""
    t = clock(seconds)
    return np.minimum(1.0, t / comes) ** 0.7 * np.minimum(1.0, 10.0 ** (-3.0 * (t - comes - holds) / falls))


def cords(r, seconds, first, then, falls, rough=0.0, shakes=0.02):
    """What a throat makes before the mouth shapes it: pulses, that slide from `first` to `then` Hz. They open slowly and
    shut at once, which is what gives a voice its edge. `rough`: every second one is weaker, which makes it hoarse.
    Gives back the pulses, and how open the throat is."""
    fine = 4  # worked out four times as finely, or the instant it shuts would fall on the wrong place
    n = count(seconds)
    t = np.arange(n * fine) / (RATE * fine)
    knots = max(int(seconds * 45), 3)
    wobble = np.interp(t, np.linspace(0, seconds, knots), r.standard_normal(knots))
    f = (then + (first - then) * np.exp(-t / falls)) * (1.0 + shakes * wobble)
    turns = np.cumsum(f) / (RATE * fine)
    part = turns % 1.0
    opens, shuts = 0.42, 0.58
    wide = np.where(part < opens, 0.5 - 0.5 * np.cos(np.pi * part / opens), np.where(part < shuts, np.cos(0.5 * np.pi * (part - opens) / (shuts - opens)), 0.0))
    wide = wide * (1.0 - rough * (np.floor(turns) % 2) - 0.5 * rough * (np.floor(turns) % 3 == 1))
    wide = wide.reshape(n, fine).mean(axis=1)
    return np.diff(wide, prepend=0.0) * RATE / first * 0.1, wide


def mouth(x, vowel, wide=0.13):
    """Shapes it: each of `vowel` is (hertz, how loud)."""
    return bend(x, lambda f: 0.012 + sum(g / np.sqrt(1.0 + ((f / h - h / f) / wide) ** 2) for h, g in vowel))


def speaks(r, seconds, pitch, vowels, breath, rough=0.0, shakes=0.02):
    """A throat and a mouth that goes from one vowel to another. Never a word: one sound, that opens or closes."""
    pulses, open_ = cords(r, seconds, *pitch, rough, shakes)
    air = above(noise(r, seconds), 500.0) * (0.35 + open_)
    x = pulses * (1.0 - breath) + air * breath * 1.6
    goes = np.linspace(0.0, 1.0, len(x))
    return mouth(x, vowels[0]) * (1.0 - goes) + mouth(x, vowels[1]) * goes


def through_metal(x, hertz, how_much):
    """As if it came out of a narrow steel tube: it rings back on itself."""
    late = count(1.0 / hertz)
    out = x.copy()
    for turn in range(1, 7):
        if turn * late < len(x):
            out[turn * late :] += x[: len(x) - turn * late] * how_much**turn * (-1.0) ** turn
    return out


AGH = ([(680.0, 1.0), (1250.0, 0.8), (2500.0, 0.4)], [(480.0, 1.0), (1050.0, 0.5), (2350.0, 0.2)])
HAH = ([(880.0, 1.0), (1500.0, 0.8), (2900.0, 0.5), (4100.0, 0.3)], [(620.0, 1.0), (1250.0, 0.5), (2700.0, 0.25), (3900.0, 0.15)])
NGH = ([(720.0, 1.0), (1900.0, 1.1), (3000.0, 0.7)], [(480.0, 1.0), (1500.0, 0.5), (2700.0, 0.3)])


def grunt(t, seconds, first, then, shape, vowels, air, decibels):
    """Striker: air pushed out behind clenched teeth, and a thin edge of steel. Nothing below it, nothing that rumbles."""
    x = speaks(t.r, seconds, (first, then, seconds * 0.5), vowels, air, shakes=0.03)
    x = through_metal(x, 520.0, 0.18)
    return done(x * swell(seconds, *shape), t.r, decibels, 130.0, 1.3)


def breath(t, seconds, first, then, shape, vowels, air, decibels):
    """Vex: a breath, with a ring of metal on it."""
    x = speaks(t.r, seconds, (first, then, seconds * 0.45), vowels, air, rough=0.12)
    s = clock(seconds)[: len(x)]
    x = through_metal(x, 640.0, 0.35)
    x = x * (0.8 + 0.2 * np.sin(2 * np.pi * 95.0 * s))
    return done(x * swell(seconds, *shape), t.r, decibels, 180.0, 1.5)


def motor(t, seconds, first, then, falls, shape, decibels, grinds=0.6, teeth=0.0):
    """Striker: a big motor under load, and steel that grinds. `teeth`: gears that slip, clicks a second
    at first; they slow down with him."""
    s = clock(seconds)
    f = then + (first - then) * np.exp(-s / falls)
    turns = 2 * np.pi * np.cumsum(f) / RATE
    x = np.tanh(1.6 * np.sin(turns) + 1.0 * np.sin(2.0 * turns) + 0.6 * np.sin(5.0 * turns)) * 0.6
    grind = lay(np.zeros(len(s)), between(t.piece(TEAR, seconds, 0.6, 0.3), 300.0, 4000.0))[: len(s)]
    x = x + grinds * grind
    if teeth:
        at = 0.0
        while at < seconds * 0.9:
            x = lay(x, t.piece(CLACK, 0.04, 0.7) * 0.8, at)[: len(s)]
            at += (1.0 + 2.5 * at / seconds) / teeth
    return done(x * swell(seconds, *shape), t.r, decibels, 130.0, 1.4)


def circuit(t, seconds, first, then, falls, shape, decibels, stutters=0.0, hiss=0.3):
    """Vex: current that jumps, and a valve that lets go. `stutters`: how often a second it nearly
    fails. It never quite does, because a hole in a sound sounds like a fault."""
    s = clock(seconds)
    x = lay(np.zeros(len(s)), between(tone(seconds, first, then, falls), 180.0, 6500.0))[: len(s)]
    if stutters:
        x = x * np.where(np.sin(2 * np.pi * stutters * s * (1.0 - 0.4 * s / seconds)) > -0.2, 1.0, 0.5)
    x = mix((x, 0.8), (above(noise(t.r, seconds), 2200.0), hiss), (spark(t.r, seconds, int(seconds * 130)), 0.6))[: len(s)]
    return done(x * swell(seconds, *shape), t.r, decibels, 150.0, 1.5)


PAIN, AGONY = -20.0, -17.5
HIS = -6.0  # Striker is that much fainter: "too weird and deep, make them more faint" (#117)

CRIES = {
    "throat_striker_pain": lambda t: grunt(t, 0.19, t.r.uniform(188.0, 206.0), 136.0, (0.010, 0.03, 0.22), AGH, 0.35, PAIN + HIS),
    "throat_striker_agony": lambda t: grunt(t, 0.36, t.r.uniform(214.0, 234.0), 132.0, (0.015, 0.10, 0.38), AGH, 0.35, AGONY + HIS),
    "throat_vex_pain": lambda t: breath(t, 0.19, t.r.uniform(390.0, 430.0), 270.0, (0.010, 0.03, 0.22), NGH, 0.35, PAIN),
    "throat_vex_agony": lambda t: breath(t, 0.36, t.r.uniform(470.0, 520.0), 245.0, (0.015, 0.1, 0.38), HAH, 0.4, AGONY),
    "machine_striker_pain": lambda t: motor(t, 0.20, t.r.uniform(270.0, 295.0), 150.0, 0.06, (0.008, 0.03, 0.24), PAIN + HIS, 1.1),
    "machine_striker_agony": lambda t: motor(t, 0.38, t.r.uniform(310.0, 335.0), 145.0, 0.12, (0.010, 0.10, 0.40), AGONY + HIS, 1.1, 34.0),
    "machine_vex_pain": lambda t: circuit(t, 0.19, t.r.uniform(1500.0, 1700.0), 420.0, 0.04, (0.006, 0.04, 0.22), PAIN, 38.0),
    "machine_vex_agony": lambda t: circuit(t, 0.36, t.r.uniform(1900.0, 2100.0), 260.0, 0.11, (0.008, 0.12, 0.38), AGONY, 27.0),
}


# ---- what touches the floor

def sole(t, floor, body, hard):
    """A foot or a hand comes down. `hard`: 0 a step, 1 with the whole body behind it."""
    heavy = body == "steel"
    speed = (0.85 if heavy else 1.2) * (0.8 if hard else 1.0)
    low = (150.0 if heavy else 210.0) * (0.75 if hard else 1.0)
    parts = [
        (boom(0.07 + 0.06 * hard, low * 1.6, low * 0.6, 0.012, 1.6), (0.55 if heavy else 0.35) + 0.35 * hard),
        (t.piece(CLACK, 0.035, speed * 0.9), 0.7 if heavy else 0.4),
        (t.piece(THUD, 0.06 + 0.05 * hard, speed), 0.8),
    ]
    if floor == "stone":
        parts.append((between(t.piece(STONES, 0.06 + 0.06 * hard, speed * 1.1, 0.3), 500.0, 7000.0), 0.9, 0.004))
    else:
        parts.append((metal(t.r, 0.1, 260.0 * speed, 6, 0.16, bright=0.8), 0.6))
        parts.append((t.piece(PLATE, 0.06, speed * 0.8), 0.8))
    return trim(mix(*parts), 0.15 if hard else 0.09)


def touch(t, floor, body, hard, decibels):
    return done(sole(t, floor, body, hard), t.r, decibels, 55.0 if hard else 80.0)


def rolls(t, floor):
    """A back goes over the floor: plates, one after the other."""
    x = np.zeros(0)
    for i, at in enumerate((0.0, 0.035, 0.075)):
        x = mix(x, (sole(t, floor, "shell" if i else "steel", 0), (1.0, 0.8, 0.5)[i], at)) if len(x) else sole(t, floor, "steel", 0)
    return done(mix((x, 1.0), (rush(t.r, 0.16, 0.05, 180.0, 1100.0, 0.9), 0.5)), t.r, -26.0, 60.0)


# ---- going somewhere

def dash(t, body):
    """Gone with one push: cloth that snaps, air, and what drives the legs."""
    if body == "steel":  # a long coat, and a motor
        x = mix(
            (rush(t.r, 0.3, 0.06, 140.0, 1500.0, 1.0), 1.2),
            (between(crush(noise(t.r, 0.05, 0.05), 1.5), 250.0, 2600.0), 0.5),
            (tone(0.2, 78.0, 150.0, 0.06) * decay(0.2, 0.3), 0.3),
            (t.piece(THUD, 0.07, 0.7), 0.6),
        )
    else:  # silk, and current
        x = mix(
            (rush(t.r, 0.26, 0.05, 320.0, 3200.0, 0.9), 1.1),
            (between(crush(noise(t.r, 0.035, 0.035), 1.5), 700.0, 5200.0), 0.4),
            (between(tone(0.16, 210.0, 520.0, 0.05), 200.0, 3000.0) * decay(0.16, 0.22), 0.25),
        )
    return done(trim(x, 0.28), t.r, -23.0, 70.0)


def jump(t, body):
    """Off the floor: legs that stretch all at once."""
    heavy = body == "steel"
    x = mix(
        (sole(t, "stone", body, 0), 0.7),
        (tone(0.12, 95.0 if heavy else 230.0, 210.0 if heavy else 560.0, 0.05) * decay(0.12, 0.16), 0.35),
        (rush(t.r, 0.2, 0.05, 200.0 if heavy else 380.0, 1700.0 if heavy else 2800.0, 0.9), 0.9),
    )
    return done(trim(x, 0.2), t.r, -26.0, 70.0)


# ---- what is broken, and what is lit

def limp(t):
    """A step with a broken knee: it gives way and squeals."""
    x = mix(
        (between(tone(0.11, 900.0, 320.0, 0.04), 300.0, 5000.0) * decay(0.11, 0.14), 0.7),
        (gliding(above(t.piece(DRAW, 0.3, 1.1, 0.3), 1200.0), 1.3, 0.7, 0.1), 0.6),
        (spark(t.r, 0.12, 14), 0.8),
    )
    return done(trim(x, 0.13), t.r, -27.0, 250.0)


def fizzle(t):
    """Jammed arms: current that goes nowhere."""
    x = mix((spark(t.r, 0.13, 26), 1.0), (between(tone(0.1, 130.0, 95.0, 0.05), 120.0, 2500.0) * decay(0.1, 0.12), 0.35))
    return done(trim(x, 0.14), t.r, -29.0, 120.0)


def works_again(t):
    """Legs or arms do what you want again: it locks back in."""
    x = mix(
        (t.piece(CLACK, 0.05, 1.15), 1.0),
        (between(tone(0.1, 260.0, 620.0, 0.03), 200.0, 4000.0) * decay(0.1, 0.1), 0.4, 0.01),
    )
    return done(trim(x, 0.13), t.r, -25.0, 150.0)


def beats(t):
    """Overdrive: her heart, if it is one. Twice, close together."""
    one = boom(0.09, 130.0, 62.0, 0.02, 2.0)
    light = between(tone(0.07, 420.0, 300.0, 0.03), 250.0, 2500.0) * decay(0.07, 0.08)
    x = mix((one, 1.0), (light, 0.25), (one, 0.6, 0.11), (light, 0.15, 0.11))
    return done(trim(x, 0.24), t.r, -27.0, 45.0)


def power_ends(t):
    """Overdrive is over: everything in her runs down."""
    x = mix((between(tone(0.34, 980.0, 70.0, 0.1), 60.0, 5000.0) * decay(0.34, 0.6), 1.0), (spark(t.r, 0.2, 30), 0.5), (t.piece(CLACK, 0.05, 0.9), 0.5, 0.22))
    return done(trim(x, 0.36), t.r, -22.0, 55.0)


def glow_ends(t):
    """The light in her hair goes out, unused."""
    x = mix((above(rush(t.r, 0.16, 0.02, 1200.0, 4200.0, 0.7), 900.0), 1.0), (between(tone(0.12, 1500.0, 500.0, 0.04), 400.0, 5000.0) * decay(0.12, 0.12), 0.35))
    return done(trim(x, 0.16), t.r, -28.0, 400.0)


def flies(t):
    """The blade of Striker's R on its way: it turns as it flies. Long enough for the slow one; the game ends it where the
    blade ends."""
    long = 0.9
    s = clock(long)
    air = between(noise(t.r, long), 500.0, 3800.0)
    hum = metal(t.r, long, 410.0, 6, 9.0, bright=0.75)
    x = (air * 1.3 + hum * 0.5) * (0.35 + 0.65 * np.sin(np.pi * s * 17.0) ** 2)
    return as_loud_as(ease(crush(above(x, 200.0), 1.3), 0.01, 0.1), -23.0, LAYER)


def recipes():
    """name -> what makes one take of it."""
    made = dict(CRIES)
    for body in ("steel", "shell"):
        for floor in ("stone", "steel"):
            made[f"step_{floor}_{body}"] = lambda t, f=floor, b=body: touch(t, f, b, 0, -30.0)
            made[f"stomp_{floor}_{body}"] = lambda t, f=floor, b=body: touch(t, f, b, 1, -23.5)
        made[f"dash_{body}"] = lambda t, b=body: dash(t, b)
        made[f"jump_{body}"] = lambda t, b=body: jump(t, b)
    for floor in ("stone", "steel"):
        made[f"roll_{floor}"] = lambda t, f=floor: rolls(t, f)
    return made | {
        "limp": limp, "fizzle": fizzle, "works_again": works_again, "overdrive_beats": beats, "power_ends": power_ends,
        "glow_ends": glow_ends, "blade_flies": flies,
    }
