"""Cuts the music of the stages so that it goes round without a break: python tools/sounds/music.py <folder with the originals>

Everything else in tools/sounds is made by us; these are finished pieces by other people, chosen by the owner. Who made them,
where they come from and what may be done with them: docs/ASSETS.md. The originals are too large for the repository, so this
only has to run again when a piece is changed or added, and it refuses a file that is not the one it was written for.

A piece plays from its beginning, and from its end it goes back to where it is loud already (`back`), not to the beginning.
godot/scripts/stage_music.gd has to know that moment: this prints it.
"""

import hashlib
import os
import sys

import numpy as np
import soundfile

from synth import LEAD

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "sounds", "music")
# Every piece is equally loud, loudness units: as loud as a whole fight without it, when its slider is all the way up.
LOUD = -21.0
# `end` and `back`, seconds into the original: from where to where it goes back. On a beat in both, and the same one of its
# bar. `comes`: seconds until what follows `back` is there in full. `rings`: seconds for which what followed `end` still
# sounds under it, `share`: how much of it.
PIECES = {
    # 114 beats a minute. The last blow of the piece is the first of its loud part, 136 beats earlier; what rings on fades.
    "demonic_overture": dict(file="DemonicOverture.wav", sha="283703eb054a3b40", back=13.160, end=13.160 + 136 * 60 / 114, comes=0.004, rings=2.0, share=0.5),
    # 140 beats a minute. What is played at 188 seconds was played at 44 already, sample for sample: one turns into the other.
    "giga_metal": dict(file="Loyalty Freak Music - GIGA METAL.mp3", sha="60246f343ae974c8", back=44.0, end=188.0, comes=1.0, rings=1.0, share=1.0),
}


def go_round(x, rate, back, end, comes, rings, share):
    """The piece as it is played, and the second in it to which it goes back."""
    back, end, n = round(back * rate), round(end * rate), round(rings * rate)
    here = np.minimum(np.arange(n) / (comes * rate), 1.0)[:, None]
    t = np.linspace(0.0, 1.0, n)[:, None]
    rest = np.zeros((n, x.shape[1]))
    old = x[end : end + n]
    rest[: len(old)] = old
    gone = 1.0 - t if comes == rings else np.maximum(1.0 - here, share * (1.0 - t) ** 2)
    seam = x[back : back + n] * here + rest * gone
    lead = np.zeros((round(LEAD * rate), x.shape[1]))
    return np.concatenate([lead, x[:end], seam]), (len(lead) + back + n) / rate


def lufs(x, rate):
    """Loudness as broadcasters measure it (ITU-R BS.1770), loudness units."""
    f = np.fft.rfftfreq(len(x), 1.0 / rate)
    z = np.exp(-2j * np.pi * f / 48000.0)
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z**2) / (1 - 1.69065929318241 * z + 0.73248077421585 * z**2)
    low_cut = (1 - 2 * z + z**2) / (1 - 1.99004745483398 * z + 0.99007225036621 * z**2)
    gain = np.where(f < 20000.0, np.abs(shelf * low_cut) ** 2, 0.0)
    heard = np.fft.irfft(np.fft.rfft(x, axis=0) * np.sqrt(gain)[:, None], len(x), axis=0)
    w, hop = round(0.4 * rate), round(0.1 * rate)
    run = np.concatenate([[0.0], np.cumsum((heard**2).sum(axis=1))])
    power = (run[w::hop] - run[: len(run) - w : hop]) / w
    power = power[power > 10 ** ((-70 + 0.691) / 10)]
    power = power[power > power.mean() / 10]
    return -0.691 + 10 * np.log10(power.mean())


def main(folder):
    os.makedirs(OUT, exist_ok=True)
    for name, how in PIECES.items():
        how = dict(how)
        path = os.path.join(folder, how.pop("file"))
        with open(path, "rb") as f:
            if not hashlib.sha256(f.read()).hexdigest().startswith(how.pop("sha")):
                sys.exit(f"{path} is not the file this was written for")
        x, rate = soundfile.read(path, always_2d=True)
        x, back = go_round(x, rate, **how)
        x *= 10 ** ((LOUD - lufs(x[round(back * rate) :], rate)) / 20)
        with soundfile.SoundFile(os.path.join(OUT, name + ".ogg"), "w", rate, x.shape[1], format="OGG", subtype="VORBIS", compression_level=0.4) as f:
            for start in range(0, len(x), rate):  # in one piece it runs out of memory
                f.write(x[start : start + rate])
        print(f"{name}: {len(x) / rate:.3f} s, goes back to {back:.4f}, peaks at {20 * np.log10(np.abs(x).max()):.1f} dB")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
