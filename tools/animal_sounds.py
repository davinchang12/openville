"""What animals say, and what they sound like at night: made of nothing but sums, like the rest
(tools/generate_sounds.py, which calls `save_all`). A voice is a buzz whose pitch goes up and
down, through the few bands a throat lets by; wings and water are noise."""
from __future__ import annotations

import numpy as np
from scipy import signal

RATE = 22050


def times(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * RATE)) / RATE


def band(x: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(signal.butter(order, [low, min(high, RATE * 0.49)], "bandpass", fs=RATE, output="sos"), x)


def line(points: list, count: int) -> np.ndarray:
    """A curve through [share of the time, value]."""
    at, value = zip(*points)
    return np.interp(np.linspace(0, 1, count), at, value)


def voice(seconds: float, pitch: list, bands: list, loud: list, breath: float, rough: float, seed: int) -> np.ndarray:
    dice = np.random.default_rng(seed)
    n = int(seconds * RATE)
    shake = np.cumsum(dice.standard_normal(n)) / RATE ** 0.5
    shake -= signal.sosfilt(signal.butter(1, 6, "lowpass", fs=RATE, output="sos"), shake)
    hertz = line(pitch, n) * (1 + rough * 0.35 * shake + rough * 0.25 * np.sin(2 * np.pi * 31 * times(seconds)[:n]))
    phase = np.cumsum(hertz) / RATE
    buzz = 2 * (phase % 1) - 1 + breath * dice.standard_normal(n)
    out = sum(gain * band(buzz, middle * 0.82, middle * 1.2) for middle, gain in bands)
    return out * line(loud, n)


def joined(parts: list, seconds: float) -> np.ndarray:
    """[when, sound], laid over one another."""
    out = np.zeros(int(seconds * RATE))
    for when, part in parts:
        at = int(when * RATE)
        out[at:at + len(part)] += part[: max(0, len(out) - at)]
    return out


def faded(x: np.ndarray, seconds: float = 0.02) -> np.ndarray:
    n = int(seconds * RATE)
    x = x.copy()
    x[:n] *= np.linspace(0, 1, n)
    x[-n:] *= np.linspace(1, 0, n)
    return x


def bark() -> np.ndarray:
    def one(seed: int, high: float) -> np.ndarray:
        return voice(0.17, [[0, 330 * high], [0.25, 560 * high], [1, 240 * high]], [[620, 1.0], [1250, 0.8], [2500, 0.35]], [[0, 0], [0.06, 1], [0.45, 0.7], [1, 0]], 0.55, 0.5, seed)
    return joined([[0.0, one(1, 1.0)], [0.27, one(2, 0.94)]], 0.5)


def meow() -> np.ndarray:
    return voice(0.72, [[0, 480], [0.3, 760], [0.65, 640], [1, 430]], [[900, 0.8], [1700, 1.0], [3300, 0.4]], [[0, 0], [0.12, 0.6], [0.4, 1], [1, 0]], 0.08, 0.05, 3)


def coo() -> np.ndarray:
    def one(seed: int, seconds: float) -> np.ndarray:
        time = times(seconds)
        return voice(seconds, [[0, 300], [0.4, 360], [1, 290]], [[330, 1.0], [660, 0.12]], [[0, 0], [0.2, 1], [0.8, 0.8], [1, 0]], 0.02, 0.02, seed) * (0.7 + 0.3 * np.sin(2 * np.pi * 24 * time))
    return joined([[0, one(4, 0.24)], [0.3, one(5, 0.5)], [0.88, one(6, 0.22)]], 1.15)


def wings() -> np.ndarray:
    dice = np.random.default_rng(7)
    parts = []
    when, gap = 0.0, 0.075
    for k in range(13):
        n = int(0.055 * RATE)
        parts.append([when, band(dice.standard_normal(n), 420, 2600) * np.hanning(n) * (1 - k / 15)])
        when += gap
        gap *= 1.03
    return joined(parts, 1.25)


def fox() -> np.ndarray:
    return voice(0.55, [[0, 700], [0.3, 1150], [0.7, 980], [1, 620]], [[1300, 1.0], [2600, 0.7]], [[0, 0], [0.1, 1], [0.6, 0.8], [1, 0]], 0.5, 0.9, 8)


def snort() -> np.ndarray:
    n = int(0.34 * RATE)
    dice = np.random.default_rng(9)
    return band(dice.standard_normal(n), 500, 3200) * line([[0, 0], [0.05, 1], [0.3, 0.55], [1, 0]], n) * (1 + 0.5 * np.sin(2 * np.pi * 46 * times(0.34)[:n]))


def grunt() -> np.ndarray:
    def one(seed: int, low: float) -> np.ndarray:
        return voice(0.2, [[0, 95 * low], [0.4, 120 * low], [1, 78 * low]], [[320, 1.0], [780, 0.7], [1500, 0.25]], [[0, 0], [0.15, 1], [1, 0]], 0.5, 1.0, seed)
    return joined([[0, one(10, 1.0)], [0.24, one(11, 0.9)], [0.52, one(12, 1.06)]], 0.78)


def moo() -> np.ndarray:
    return voice(1.6, [[0, 105], [0.2, 142], [0.75, 150], [1, 112]], [[260, 1.0], [620, 0.8], [1250, 0.3]], [[0, 0], [0.15, 0.7], [0.5, 1], [0.85, 0.7], [1, 0]], 0.12, 0.12, 13)


def neigh() -> np.ndarray:
    time = times(1.35)
    shake = 1 + 0.16 * np.sin(2 * np.pi * 11.5 * time)
    out = voice(1.35, [[0, 620], [0.2, 1180], [0.55, 900], [1, 420]], [[1100, 1.0], [2300, 0.8], [3600, 0.3]], [[0, 0], [0.08, 1], [0.6, 0.75], [1, 0]], 0.25, 0.25, 14)
    return out * shake[: len(out)] * (0.62 + 0.38 * np.sin(2 * np.pi * 11.5 * time[: len(out)]))


def quack() -> np.ndarray:
    def one(seed: int, high: float) -> np.ndarray:
        return voice(0.15, [[0, 250 * high], [1, 205 * high]], [[1150, 1.0], [2350, 0.7]], [[0, 0], [0.12, 1], [0.6, 0.7], [1, 0]], 0.2, 0.4, seed)
    return joined([[0, one(15, 1.05)], [0.2, one(16, 1.0)], [0.39, one(17, 0.94)]], 0.6)


def hiss() -> np.ndarray:
    n = int(0.95 * RATE)
    return band(np.random.default_rng(18).standard_normal(n), 2600, 8200) * line([[0, 0], [0.12, 1], [0.7, 0.8], [1, 0]], n)


def squeak() -> np.ndarray:
    def one(seed: int, high: float) -> np.ndarray:
        return voice(0.05, [[0, 5200 * high], [1, 3900 * high]], [[4600, 1.0]], [[0, 0], [0.3, 1], [1, 0]], 0.05, 0.02, seed)
    return joined([[0, one(19, 1.0)], [0.09, one(20, 1.08)], [0.24, one(21, 0.95)]], 0.32)


def gull() -> np.ndarray:
    def one(seed: int, seconds: float, high: float) -> np.ndarray:
        return voice(seconds, [[0, 760 * high], [0.22, 1320 * high], [0.7, 1080 * high], [1, 800 * high]], [[1500, 1.0], [2900, 0.7]], [[0, 0], [0.12, 1], [0.7, 0.75], [1, 0]], 0.18, 0.3, seed)
    return joined([[0, one(22, 0.52, 1.0)], [0.6, one(23, 0.26, 1.06)], [0.92, one(24, 0.24, 1.02)], [1.22, one(25, 0.22, 0.97)]], 1.5)


def croak() -> np.ndarray:
    return voice(0.42, [[0, 190], [0.3, 240], [1, 150]], [[700, 1.0], [1600, 0.8], [2700, 0.3]], [[0, 0], [0.1, 1], [0.7, 0.7], [1, 0]], 0.5, 1.1, 26)


def chitter() -> np.ndarray:
    parts = []
    for k in range(8):
        parts.append([k * 0.072, voice(0.055, [[0, 820 + 60 * (k % 3)], [1, 600]], [[1700, 1.0], [2900, 0.6]], [[0, 0], [0.2, 1], [1, 0]], 0.3, 0.5, 30 + k) * (1 - 0.06 * k)])
    return joined(parts, 0.65)


def growl() -> np.ndarray:
    time = times(1.7)
    out = voice(1.7, [[0, 62], [0.35, 84], [0.75, 76], [1, 55]], [[210, 1.0], [520, 0.9], [1150, 0.45], [2200, 0.18]], [[0, 0], [0.2, 0.8], [0.5, 1], [0.85, 0.7], [1, 0]], 0.7, 1.3, 40)
    return out * (0.7 + 0.3 * np.sin(2 * np.pi * 23 * time[: len(out)]))


def around(parts: list, seconds: float) -> np.ndarray:
    """As `joined`, but what goes over the end goes on at the beginning: a loop with no seam."""
    out = np.zeros(int(seconds * RATE))
    for when, part in parts:
        at = (int(when * RATE) + np.arange(len(part))) % len(out)
        np.add.at(out, at, part)
    return out


def frogs() -> np.ndarray:
    """A pond: a few voices, each with its own pitch and patience."""
    dice = np.random.default_rng(50)
    seconds = 8.0
    parts = []
    for who in range(7):
        high = dice.uniform(0.8, 1.35)
        loud = dice.uniform(0.25, 1.0)
        times_over = dice.integers(5, 10)
        for k in range(times_over):
            when = (k + dice.uniform(-0.12, 0.12) + who / 7) * seconds / times_over
            if who % 3 == 0:  # (a deep one)
                call = voice(0.3, [[0, 120 * high], [1, 105 * high]], [[380, 1.0], [900, 0.4]], [[0, 0], [0.2, 1], [1, 0]], 0.1, 0.8, 60 + who * 20 + k)
            else:  # (one that peeps)
                call = voice(0.13, [[0, 1500 * high], [1, 2100 * high]], [[1900 * high, 1.0]], [[0, 0], [0.3, 1], [1, 0]], 0.03, 0.03, 60 + who * 20 + k) * 0.7
            parts.append([when, faded(call, 0.01) * loud])
    return around(parts, seconds)


def crickets() -> np.ndarray:
    """Three of them in the grass: a chirp is a few strokes of a wing."""
    dice = np.random.default_rng(51)
    seconds = 6.0
    parts = []
    for who in range(4):
        hertz = 3900 + 330 * who
        loud = [1.0, 0.55, 0.35, 0.25][who]
        rounds = [9, 8, 10, 7][who]
        for k in range(rounds):
            begin = (k + who * 0.27 + dice.uniform(-0.03, 0.03)) * seconds / rounds
            for stroke in range(3):
                time = times(0.03)
                parts.append([begin + stroke * 0.047, np.sin(2 * np.pi * hertz * time) * np.hanning(len(time)) * loud * (0.7 + 0.15 * stroke)])
    return around(parts, seconds)


def save_all(save) -> None:
    for name, sound, peak in [
            ("bark", bark(), 0.8), ("meow", meow(), 0.5), ("coo", coo(), 0.4), ("wings", wings(), 0.55), ("fox", fox(), 0.55), ("snort", snort(), 0.6),
            ("grunt", grunt(), 0.65), ("moo", moo(), 0.7), ("neigh", neigh(), 0.65), ("quack", quack(), 0.55), ("hiss", hiss(), 0.6), ("squeak", squeak(), 0.25),
            ("gull", gull(), 0.55), ("croak", croak(), 0.55), ("chitter", chitter(), 0.45), ("growl", growl(), 0.85)]:
        save(name, faded(sound, 0.004), peak)
    save("frogs", frogs(), 0.4)
    save("crickets", crickets(), 0.35)
