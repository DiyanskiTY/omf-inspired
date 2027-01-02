"""What a recorded fight or a single sound looks like, and how loud it is: python tools/sounds/draw.py <file.wav> ...

Saves a picture next to each file: the wave, and below it time against pitch (50 Hz at the bottom, 16 kHz at the top,
lines at 150, 1000 and 5000 Hz). Prints loudness as streaming services and games measure it (LUFS, BS.1770) and the peak.
Needs Pillow.
"""

import sys
import wave

import numpy as np
from PIL import Image, ImageDraw

WIDE, WAVE_HIGH, HIGH = 1500, 90, 300


def read(path):
    with wave.open(path) as f:
        x = np.frombuffer(f.readframes(f.getnframes()), "<i2").reshape(-1, f.getnchannels()) / 32768.0
        return x, f.getframerate()


def lufs(x, rate):
    """Over the whole recording; what is more than 10 dB below the rest does not count."""
    f = np.maximum(np.fft.rfftfreq(len(x), 1.0 / rate), 1.0)
    heard = (1.0 / (1.0 + (38.0 / f) ** 2)) * (1.0 + 0.585 / (1.0 + (1500.0 / f) ** 4))
    power = sum(np.fft.irfft(np.fft.rfft(channel) * heard, len(x)) ** 2 for channel in x.T)
    if x.shape[1] == 1:
        power = power * 2.0  # one channel is played on both sides
    w, step = int(0.4 * rate), int(0.1 * rate)
    sums = np.cumsum(np.concatenate([[0.0], power]))
    parts = np.array([(sums[i + w] - sums[i]) / w for i in range(0, max(len(x) - w, 1), step) if i + w < len(sums)])
    loud = lambda p: 10.0 * np.log10(max(p, 1e-12)) - 0.7
    parts = parts[parts > 10 ** ((-70 + 0.7) / 10)]
    if not len(parts):
        return -70.0, -70.0
    return loud(parts[parts > parts.mean() / 10.0].mean()), loud(parts.max())


def draw(path):
    x, rate = read(path)
    overall, most = lufs(x, rate)
    print(f"{path}: {len(x) / rate:.1f} s, {overall:.1f} LUFS, loudest 0.4 s {most:.1f}, peak {20 * np.log10(max(np.abs(x).max(), 1e-6)):.1f} dB")
    y = x.mean(axis=1)
    hop = len(y) / WIDE
    pitches = np.geomspace(50, 16000, HIGH)
    picture = np.full((WAVE_HIGH + HIGH, WIDE, 3), 18, np.uint8)
    long, short = np.hanning(2048), np.hanning(512)
    padded = np.concatenate([np.zeros(1024), y, np.zeros(2048)])
    f = np.fft.rfftfreq(2048, 1.0 / rate)
    for i in range(WIDE):
        a = int(i * hop)
        low = np.abs(np.fft.rfft(padded[a : a + 2048] * long)) * 2 / long.sum()
        high = np.abs(np.fft.rfft(padded[a + 768 : a + 1280] * short, 2048)) * 2 / short.sum()
        level = np.where(pitches < 600, np.interp(pitches, f, low), np.interp(pitches, f, high))
        d = np.clip((20 * np.log10(level + 1e-6) + 78) / 60, 0, 1)[::-1]
        picture[WAVE_HIGH:, i] = np.stack([np.clip(d * 2.2, 0, 1), np.clip(d * 2 - 0.6, 0, 1), d * np.clip(0.35 + d, 0, 1)], 1) * 255
        part = y[a : a + int(hop) + 1]
        middle = WAVE_HIGH // 2
        picture[int(middle - 43 * part.max()) : int(middle - 43 * part.min()) + 1, i] = (150, 220, 255)
    image = Image.fromarray(picture)
    pen = ImageDraw.Draw(image)
    for hertz in (150, 1000, 5000):
        line = WAVE_HIGH + int(HIGH * (1 - np.log(hertz / 50) / np.log(320)))
        pen.line((0, line, 8, line), fill=(255, 255, 255))
    for second in range(int(len(y) / rate) + 1):
        pen.line((int(second * rate / hop), 0, int(second * rate / hop), 6), fill=(255, 255, 255))
    image.save(path.rsplit(".", 1)[0] + ".png")


if __name__ == "__main__":
    for path in sys.argv[1:]:
        draw(path)
