"""What the stage and the tournament sound like: what the wire, the floor and the fire do to somebody, the warnings before it,
the horn, the ring of zone mode, who watches, and the buttons of the menu.

What the owner has said holds here too: it strikes and is gone, nothing hums on, nothing charges up for as long as
something glows, and what repeats is faint. So a warning is one short sign as it begins, not a siren.
Everything the tournament says to everybody comes out of the same horn: the start, the end, and who has the ring.
"""

import numpy as np

from blows import BONE, CLACK, CRACK, LAYER, PLATE, SHAFT, SLAM, THUD, spark
from bodies import AGH, HAH, speaks, swell
from moments import short, tone
from synth import RATE, above, as_loud_as, below, between, boom, clock, count, crumbs, crush, decay, ease, grit, lay, metal, mix, noise, room, rush, snap, trim


# ---- what it does to somebody

def current(r, seconds, hertz, rough=0.5):
    """Strong current that goes through something: it buzzes, and breaks up as it goes."""
    t = clock(seconds)
    buzz = np.tanh(4.0 * np.sin(2 * np.pi * hertz * t) + 2.0 * np.sin(2 * np.pi * hertz * 3.02 * t))
    breaks = np.interp(t, np.linspace(0, seconds, max(int(seconds * 90), 3)), r.random(max(int(seconds * 90), 3)))
    return between(buzz, 300.0, 6000.0) * (1.0 - rough + 2.0 * rough * breaks) * 0.5


def shock(t):
    """The floor goes off under somebody: a crack, and the current runs up through them."""
    x = mix(
        (snap(t.r, 0.012), 1.2),
        (t.piece(CRACK, 0.08, 1.1), 1.0),
        (current(t.r, 0.28, t.r.uniform(108.0, 122.0)) * decay(0.28, 0.6), 1.8),
        (spark(t.r, 0.28, 90), 2.2),
        (boom(0.14, 260.0, 80.0, 0.02), 0.4),
    )
    return short(t, x, 0.3, -16.0, lowest=80.0, fades=14.0)


def wire(t):
    """Somebody hangs in the wire: it bursts as they hit it, and bites for as long as it holds them (24 ticks)."""
    long = 0.44
    s = clock(long)
    holds = np.where(s < 0.36, 1.0 - 0.9 * s, (1.0 - 0.9 * 0.36) * np.maximum(0.0, 1.0 - (s - 0.36) / 0.08))
    x = mix(
        (snap(t.r, 0.014), 1.4),
        (t.piece(CRACK, 0.1, 0.8), 1.1),
        (t.piece(PLATE, 0.16, 0.7), 0.6),
        (current(t.r, long, t.r.uniform(92.0, 104.0), 0.7) * holds, 1.8),
        (crumbs(t.r, long * 0.85, 150, lambda q: above(noise(q, 0.006, 0.006), 3000.0), 1.0), 2.0),
        (boom(0.2, 240.0, 65.0, 0.025), 0.45),
    )
    return short(t, x, long, -14.5, lowest=70.0, hard=1.9, fades=7.0)


def burn(t):
    """The fire gets somebody: it slaps into them, and something on them sizzles."""
    x = mix(
        (t.piece(THUD, 0.12, 0.8), 0.9),
        (rush(t.r, 0.34, 0.04, 320.0, 2600.0, 1.2), 1.6),
        (between(grit(t.r, 0.34), 700.0, 3000.0) * decay(0.34, 0.7), 1.0),
        (above(grit(t.r, 0.34), 2500.0) * decay(0.34, 0.7), 0.9, 0.02),
        (boom(0.16, 210.0, 70.0, 0.025), 0.4),
    )
    return short(t, x, 0.36, -16.0, lowest=75.0, fades=14.0)


# ---- warnings, and what they warn of

def panel_warns(t):
    """Two dry ticks of current right under you: get off."""
    tick = mix((snap(t.r, 0.004), 0.7), (between(tone(0.045, 2100.0, 1150.0, 0.012), 500.0, 6000.0) * decay(0.045, 0.05), 1.0))
    return as_loud_as(room(lay(tick, tick * 1.15, 0.075), t.r, 0.1, -26.0), -24.5, LAYER)


def core_warns(t):
    """The same for the disc in the middle, wider and lower."""
    tick = mix((t.piece(CLACK, 0.05, 0.6), 0.5), (between(tone(0.085, 900.0, 430.0, 0.025), 250.0, 4000.0) * decay(0.085, 0.1), 1.0))
    return as_loud_as(room(lay(tick, tick * 1.15, 0.11), t.r, 0.1, -26.0), -23.5, LAYER)


def fire_warns(t):
    """Under the grate something strikes a spark, and it catches."""
    x = mix(
        (t.piece(CLACK, 0.05, 1.2), 0.9),
        (spark(t.r, 0.06, 14), 0.8),
        (rush(t.r, 0.2, 0.06, 350.0, 1900.0, 0.9), 1.2, 0.045),
    )
    return short(t, x, 0.24, -24.5)


def panel_goes(t):
    """A panel goes off and nobody is on it: short and thin."""
    x = mix((snap(t.r, 0.006), 0.8), (current(t.r, 0.12, 150.0) * decay(0.12, 0.14), 0.6), (spark(t.r, 0.14, 30), 1.0))
    return short(t, x, 0.16, -28.0, lowest=250.0)


def core_goes(t):
    """The whole disc goes off at once. Once in 20 seconds, so it may be heard."""
    x = mix(
        (snap(t.r, 0.012), 1.0),
        (t.piece(SLAM, 0.25, 0.7), 0.7),
        (current(t.r, 0.38, 88.0, 0.6) * decay(0.38, 0.7), 1.8),
        (spark(t.r, 0.38, 120), 1.8),
        (boom(0.26, 190.0, 58.0, 0.035), 0.5),
    )
    return short(t, x, 0.42, -20.0, lowest=60.0, fades=14.0)


def fire_goes(t):
    """Flames shoot up: air that is pushed away, and no roar after it."""
    x = mix(
        (rush(t.r, 0.4, 0.05, 180.0, 1300.0, 1.4), 1.8),
        (between(grit(t.r, 0.4), 250.0, 2200.0) * decay(0.4, 0.8), 1.0),
        (boom(0.2, 130.0, 62.0, 0.03), 0.25),
    )
    return short(t, x, 0.42, -24.5, lowest=90.0, fades=12.0)


# ---- the horn of the tournament

def horn(t, seconds, notes, decibels, comes=0.022, falls=0.2, players=4, dark=1500.0):
    """`notes`: (hertz, when, how long). Several blow at once, never quite together nor quite in tune, and it gets brighter the
    harder they blow, which is what makes it brass and not a buzzer."""
    x = np.zeros(count(seconds))
    for hertz, when, long in notes:
        for _ in range(players):
            s = clock(long + falls)
            blown = np.minimum(1.0, s / comes) * np.where(s < long, 1.0, np.maximum(0.0, 1.0 - (s - long) / falls) ** 2)
            f = hertz * (1.0 + t.r.normal(0.0, 0.0035)) * (1.0 - 0.05 * np.exp(-s / 0.018))
            turns = 2 * np.pi * np.cumsum(f) / RATE + t.r.uniform(0, 2 * np.pi)
            tones = sum(np.sin(k * turns) / k**0.75 * blown ** (0.6 + 0.35 * k) for k in range(1, 13) if k * hertz < 9000.0)
            x = lay(x, tones / players, when + t.r.uniform(0.0, 0.009))[: count(seconds)]
    x = crush(mix((below(x, dark, 1), 1.0), (between(x, 900.0, 2600.0), 0.35), (between(noise(t.r, seconds), 700.0, 3000.0) * np.abs(x[: count(seconds)]), 0.25)), 1.5)
    return as_loud_as(room(ease(above(x, 110.0), 0.002, 0.05), t.r, 0.3, -17.0), decibels, LAYER)


# "a bit too much" (#122): fainter and shorter than at first, and none any more for the end of a round, where they cheer.
def horn_fight(t):
    """"Fight": one blast, a fifth, open."""
    return horn(t, 0.48, [(196.0, 0.0, 0.24), (294.0, 0.0, 0.24)], -24.0)


def horn_over(t):
    """The match is decided: everybody blows, and it stays a little."""
    return horn(t, 0.78, [(165.0, 0.0, 0.48), (247.0, 0.0, 0.48), (330.0, 0.12, 0.36)], -23.5, falls=0.24, players=6)


def ring(t, notes):
    """Two short notes from far off."""
    return horn(t, 0.3, [(notes[0], 0.0, 0.05), (notes[1], 0.11, 0.07)], -27.0, comes=0.012, falls=0.07, players=3, dark=1300.0)


# ---- who watches

def crowd_orbit(t):
    """Thousands behind glass cry out as one and are quiet again. No words in it. They watch in the Foundry too: fists on steel
    were not heard there (#122), and motors that race sounded weird (#124)."""
    long = 1.15
    x = np.zeros(count(long))
    for _ in range(34):
        starts = t.r.uniform(0.0, 0.2)
        high = t.r.uniform(120.0, 420.0)
        sings = speaks(t.r, long - starts, (high * 1.12, high * 0.82, 0.5), HAH if high > 230.0 else AGH, 0.3, shakes=0.03)
        x = lay(x, sings * t.r.uniform(0.4, 1.0) / max(np.abs(sings).max(), 1e-9), starts)[: count(long)]
    x = mix((x / np.abs(x).max(), 1.0), (between(noise(t.r, long), 400.0, 2600.0), 0.35))[: count(long)]
    x = below(x, 2400.0) * swell(long, 0.2, 0.12, 1.05)
    return as_loud_as(room(ease(above(x, 160.0), 0.01, 0.2), t.r, 0.35, -12.0), -23.0, LAYER)


# ---- the menu

def press(t, speed, decibels):
    """A button goes in: a dry clack."""
    return as_loud_as(trim(above(t.piece(CLACK, 0.06, speed), 350.0), 0.055), decibels, LAYER)


def fight(t):
    """The button that starts a fight: a bolt falls into its lock."""
    x = mix((t.piece(CLACK, 0.06, 0.8), 1.0), (t.piece(THUD, 0.14, 0.7), 1.0, 0.03), (boom(0.16, 160.0, 62.0, 0.025), 0.8, 0.03), (metal(t.r, 0.1, 420.0, 4, 0.1), 0.25, 0.03))
    return short(t, x, 0.2, -22.0)


def recipes():
    """name -> what makes one take of it."""
    return {
        "shock": shock, "wire": wire, "burn": burn,
        "panel_warns": panel_warns, "core_warns": core_warns, "fire_warns": fire_warns,
        "panel_goes": panel_goes, "core_goes": core_goes, "fire_goes": fire_goes,
        "horn_fight": horn_fight, "horn_over": horn_over,
        "ring_ours": lambda t: ring(t, (294.0, 392.0)), "ring_theirs": lambda t: ring(t, (370.0, 262.0)), "ring_moves": lambda t: ring(t, (330.0, 330.0)),
        "crowd_orbit": crowd_orbit,
        "menu_press": lambda t: press(t, 1.15, -29.0), "menu_back": lambda t: press(t, 0.8, -30.0), "menu_fight": fight,
    }
