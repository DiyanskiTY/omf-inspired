"""What every sound is made of: noise, struck metal, a deep punch, filters, and pieces cut out of recordings.

Sounds are numpy arrays at 44.1 kHz between -1 and 1, with two columns where left and right differ. Chance comes from `chance(name)`, so the same name gives the same
sound every time. Needs numpy; reading a recording needs soundfile as well.
"""

import os
import wave
import zlib

import numpy as np

RATE = 44100
# Seconds of silence before every sound in its file. Godot fades each one in over its first 512 samples, whatever it is,
# and that took 6 dB off the hardest instant of every blow (measured). So it fades in the silence.
LEAD = 0.012
RAW = os.path.join(os.path.dirname(os.path.abspath(__file__)), "raw")


def chance(name):
    return np.random.default_rng(zlib.crc32(name.encode()))


def count(seconds):
    return int(round(seconds * RATE))


def clock(seconds):
    return np.arange(count(seconds)) / RATE


# ---- what sounds

def noise(r, seconds, fades=None):
    """`fades`: seconds until it has lost 60 dB, None = it stays."""
    x = r.standard_normal(count(seconds)) * 0.3
    return x if fades is None else x * decay(seconds, fades)


def decay(seconds, fades):
    return 10.0 ** (-3.0 * clock(seconds) / fades)


def metal(r, seconds, lowest, tones, fades, bright=0.7, spread=0.02):
    """Something of metal that was struck: tones that fit no scale, the high ones gone first.
    `bright`: how much of each next tone is left. `fades`: seconds for the lowest one to lose 60 dB."""
    t = clock(seconds)
    x = np.zeros(len(t))
    pitch = lowest
    for i in range(tones):
        f = pitch * (1.0 + r.normal(0.0, spread))
        if f > RATE * 0.45:
            break
        x += bright**i * np.sin(2 * np.pi * f * t + r.uniform(0, 2 * np.pi)) * 10.0 ** (-3.0 * t * (f / lowest) ** 0.6 / fades)
        pitch *= r.uniform(1.25, 1.62)
    return x / max(np.abs(x).max(), 1e-9)


def boom(seconds, top, low, falls, hard=2.5):
    """A drop you feel: like `punch`, but it stays full for a moment, and a knock an octave higher leads into it.
    30 dB down after `seconds`."""
    t = clock(seconds * 1.3)
    f = low + (top - low) * np.exp(-t / falls)
    turns = 2 * np.pi * np.cumsum(f) / RATE
    full = np.minimum(1.0, 10.0 ** (-1.5 * (t - 0.12 * seconds) / (0.88 * seconds)))
    x = np.tanh(np.sin(turns) * hard) / np.tanh(hard) * full
    x += 0.5 * np.sin(2.0 * turns + 0.4) * full * np.exp(-t / (falls * 2.0))
    return ease(below(x, 1800.0), 0.0008, seconds * 0.4)


def rush(r, seconds, peak, low, high, wide=0.8):
    """Air torn open by something fast: noise that climbs from `low` to `high` Hz until `peak` seconds, and sinks and fades
    faster than it came. `wide`: octaves to each side."""
    size, hop = 512, 128
    n = count(seconds)
    x = r.standard_normal(n + 2 * size)
    f = np.maximum(np.fft.rfftfreq(size, 1.0 / RATE), 20.0)
    window = np.hanning(size + 1)[:-1]
    out = np.zeros(n + 2 * size)
    for start in range(0, n + size, hop):
        at = (start - size / 2) / RATE  # the middle of this frame, in the finished sound
        near = (max(at, 0.0) / peak) ** 2.0 if at < peak else np.exp(-(at - peak) / (0.4 * max(peak, 0.05)))
        middle = low * (high / low) ** near
        part = np.fft.rfft(x[start : start + size] * window) * np.exp(-((np.log2(f / middle) / wide) ** 2)) * near
        out[start : start + size] += np.fft.irfft(part / np.sqrt(middle), size) * window
    out = out[size : size + n]
    return ease(out / max(np.abs(out).max(), 1e-9), 0.0005, seconds * 0.15)


def grit(r, seconds):
    """What flies round after a blow: noise that crackles."""
    x = noise(r, seconds)
    swells = np.interp(clock(seconds), np.linspace(0, seconds, max(int(seconds * 140), 2)), r.random(max(int(seconds * 140), 2)) ** 3)
    return x * (0.25 + 1.6 * swells)


def snap(r, seconds=0.012):
    """The first instant of a hard blow: everything at once, and gone."""
    return above(noise(r, seconds, seconds), 900.0) * 3.0


def crumbs(r, seconds, number, make, early=2.0):
    """Many small pieces that fly off: `make(r)` gives one. `early`: the higher, the more of them come at the start."""
    x = np.zeros(count(seconds))
    for _ in range(number):
        when = r.random() ** early
        x = lay(x, make(r) * (1.0 - when) ** 1.5 * r.uniform(0.3, 1.0), when * seconds)
    return x[: count(seconds)]


def recorded(name, start=0.0, seconds=None, speed=1.0, loud=0.05):
    """A piece of tools/sounds/raw/<name>, from where it first gets as loud as `loud` (1 = its loudest moment): 0.05 from
    where it begins to sound, 0.4 from where it really strikes. `speed` 0.5 = half as fast and an octave lower."""
    import soundfile

    x, rate = soundfile.read(os.path.join(RAW, name), dtype="float64", always_2d=True)
    x = x.mean(axis=1)
    first = np.flatnonzero(np.abs(x) > loud * np.abs(x).max())[0]
    x = x[max(first - rate // 2000, 0) + int(start * rate):]
    step = speed * rate / RATE
    if step > 1.0:  # or what is too high to keep folds down
        x = bend(x, lambda f: 1.0 / (1.0 + (f * step / (RATE * 0.45)) ** 16))
    x = np.interp(np.arange(0, len(x) - 1, step), np.arange(len(x)), x)
    return trim(x / max(np.abs(x).max(), 1e-9), seconds) if seconds else x / max(np.abs(x).max(), 1e-9)


# ---- what is done to it

def bend(x, loud):
    """Filters: `loud(f)` is how much of each frequency stays. Nothing sounds before the blow (minimum phase)."""
    if x.ndim == 2:
        return np.stack([bend(x[:, side], loud) for side in (0, 1)], axis=1)
    size = 1 << int(np.ceil(np.log2(len(x) + 8192)))
    f = np.fft.rfftfreq(size, 1.0 / RATE)
    f[0] = f[1] * 0.5
    folded = np.fft.irfft(np.log(np.maximum(loud(f), 1e-5)), size)
    folded[1 : size // 2] *= 2.0
    folded[size // 2 + 1 :] = 0.0
    return np.fft.irfft(np.fft.rfft(x, size) * np.exp(np.fft.rfft(folded)), size)[: len(x)]


def above(x, hertz, steep=2):
    return bend(x, lambda f: 1.0 / np.sqrt(1.0 + (hertz / f) ** (2 * steep)))


def below(x, hertz, steep=2):
    return bend(x, lambda f: 1.0 / np.sqrt(1.0 + (f / hertz) ** (2 * steep)))


def between(x, low, high, steep=2):
    return above(below(x, high, steep), low, steep)


def crush(x, hard):
    """Dense and dirty: the loud parts are pressed down, the quiet ones come up."""
    return np.tanh(x / max(np.abs(x).max(), 1e-9) * hard) / np.tanh(hard)


def ease(x, comes=0.0005, goes=0.01):
    """No click at either end."""
    x = x.copy()
    a, b = min(count(comes), len(x)), min(count(goes), len(x))
    shape = (-1,) + (1,) * (x.ndim - 1)
    x[:a] *= np.linspace(0.0, 1.0, a).reshape(shape)
    x[len(x) - b:] *= (np.linspace(1.0, 0.0, b) ** 2).reshape(shape)
    return x


def trim(x, seconds):
    return ease(x[: count(seconds)], 0.0, min(seconds * 0.4, 0.15))


def lay(x, y, at=0.0):
    """`y` on top of `x`, `at` seconds later."""
    start = count(at)
    if x.ndim != y.ndim:
        x, y = (np.stack([q, q], axis=1) if q.ndim == 1 else q for q in (x, y))
    out = np.zeros((max(len(x), start + len(y)),) + x.shape[1:])
    out[: len(x)] += x
    out[start : start + len(y)] += y
    return out


def mix(*parts):
    """Each part is a sound, or (sound, how loud) or (sound, how loud, seconds later)."""
    out = np.zeros(0)
    for p in parts:
        x, gain, at = (*p, 0.0)[:3] if isinstance(p, tuple) else (p, 1.0, 0.0)
        out = lay(out, x * gain, at)
    return out


def mould(x, r, low, middle, edge, strikes=1.4, dies=0.022):
    """Gives a blow its shape over time. Each of the three is (decibels at the hit, decibels a second): below 400 Hz, up to
    3500 Hz, and above. Its first instant sticks out by `strikes` (1 = 6 dB) and is gone after `dies` seconds.
    Where nothing is left of the recordings, grit fills it up."""
    n = len(x)
    size = 1 << int(np.ceil(np.log2(n + 8192)))
    f = np.maximum(np.fft.rfftfreq(size, 1.0 / RATE), 1.0)
    under = [1.0 / (1.0 + (f / split) ** 6) for split in (400.0, 3500.0)]
    bands = (under[0], under[1] * (1.0 - under[0]), 1.0 - under[1])
    fill = np.fft.rfft(grit(r, n / RATE)[:n], size)
    whole = np.fft.rfft(x, size)
    out = np.zeros(n)
    t = np.arange(n) / RATE
    # The blow itself follows the shape closely. What comes after only on the whole, or the clatter would be ironed out.
    later = np.clip((t - 0.06) / 0.1, 0.0, 1.0)

    def smooth(y):
        fine, coarse = (np.sqrt(np.convolve(y * y, np.ones(w) / w)[w // 2 : w // 2 + n] + 1e-12) for w in (count(0.02), count(0.14)))
        return fine ** (1.0 - later) * coarse**later
    for band, (loud, fades) in zip(bands, (low, middle, edge)):
        wanted = 0.12 * 10.0 ** ((loud + fades * t) / 20.0) * (1.0 + strikes * np.exp(-t / dies))
        y = np.fft.irfft(whole * band, size)[:n]
        z = np.fft.irfft(fill * band, size)[:n]
        y *= (wanted / smooth(y)).clip(0.0, 6.0 * wanted[0] / smooth(y)[:count(0.06)].max())
        missing = np.sqrt(np.maximum((0.3 * wanted) ** 2 - smooth(y) ** 2, 0.0))
        out += y + z * missing / smooth(z)
    return out


def room(x, r, seconds, decibels):
    """Left and right: the blow itself in the middle, and round it what comes back from the walls, another sound in each
    ear. `seconds` until that has lost 60 dB, `decibels` against the blow."""
    t = clock(seconds)
    sides = []
    for _ in (0, 1):
        back = above(below(noise(r, seconds), 2200.0) * decay(seconds, seconds) + 0.6 * below(noise(r, seconds), 9000.0) * decay(seconds, seconds * 0.45), 220.0)
        back[: count(0.005)] = 0.0
        back *= 0.35 * np.minimum(1.0, t / 0.03)
        for when in r.uniform(0.006, 0.05, 7):  # the nearest walls
            back[count(when)] += r.choice([-1.0, 1.0]) * r.uniform(0.3, 1.0) * np.exp(-when / 0.03)
        back /= np.sqrt((back**2).sum())
        size = 1 << int(np.ceil(np.log2(len(x) + len(back))))
        sides.append(np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(back, size), size)[: len(x) + int(len(back) * 0.6)])
    return ease(lay(np.stack([x, x], axis=1), np.stack(sides, axis=1) * 10.0 ** (decibels / 20.0)), 0.0, seconds * 0.3)


# ---- how loud it is, and the file

def loudness(x):
    """As the ear has it (the K curve of BS.1770), over the loudest 0.1 seconds, in decibels."""
    if x.ndim == 2:
        return 10.0 * np.log10(np.mean([10.0 ** (loudness(x[:, side]) / 10.0) for side in (0, 1)]))
    size = len(x) + count(0.2)
    f = np.maximum(np.fft.rfftfreq(size, 1.0 / RATE), 1.0)
    heard = (1.0 / (1.0 + (38.0 / f) ** 2)) * (1.0 + 0.585 / (1.0 + (1500.0 / f) ** 4))
    y = np.fft.irfft(np.fft.rfft(x, size) * heard, size)
    w = count(0.1)
    sums = np.cumsum(np.concatenate([np.zeros(1), y * y]))
    return 10.0 * np.log10(max((sums[w:] - sums[:-w]).max() / w, 1e-12)) - 0.7


def part_between(x, low, high):
    """How much of its energy lies between two frequencies, 0 to 1."""
    power = np.abs(np.fft.rfft(x, max(len(x), 8192))) ** 2
    f = np.fft.rfftfreq(max(len(x), 8192), 1.0 / RATE)
    return power[(f >= low) & (f < high)].sum() / power.sum()


def as_loud_as(x, decibels, peak=0.94):
    """Brings it to this loudness. What would stick out over `peak` is bent, not cut off."""
    x = x * 10.0 ** ((decibels - loudness(x)) / 20.0)
    top = np.abs(x).max()
    return x if top <= peak else np.where(np.abs(x) < 0.6 * peak, x, np.sign(x) * peak * (0.6 + 0.4 * np.tanh((np.abs(x) / peak - 0.6) / 0.4)))


def save(x, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as file:
        file.setnchannels(x.ndim)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((np.clip(x, -1.0, 1.0) * 32767.0).round().astype("<i2").tobytes())
