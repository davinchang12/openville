#!/usr/bin/env python3
"""Makes Openville's radio: four stations of music written here, note by note, and played by
instruments that are a few lines of arithmetic each. No recordings and nobody else's tune, so
all of it is free to use under CC0. Re-run to make content/radio/*.mp3 again:

    python tools/make_radio.py            all of it
    python tools/make_radio.py lamp_1     one track

Needs numpy, scipy and ffmpeg (with libmp3lame). The same notes give the same file.
"""
from pathlib import Path
import subprocess
import sys

import numpy as np
from scipy import signal

RATE = 32000
KBITS = 64
OUT = Path(__file__).resolve().parent.parent / "content" / "radio"
NAMES = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
SHAPES = {
    "": [0, 4, 7], "m": [0, 3, 7], "5": [0, 7, 12], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m7": [0, 3, 7, 10],
    "m9": [0, 3, 7, 10, 14], "maj9": [0, 4, 7, 11, 14], "9": [0, 4, 7, 10, 14], "13": [0, 4, 10, 14, 21],
    "sus": [0, 5, 7], "m7b5": [0, 3, 6, 10], "7b9": [0, 4, 7, 10, 13], "add9": [0, 4, 7, 14], "6": [0, 4, 7, 9],
}


def note(name: str) -> int:
    """"A3" -> 57."""
    return NAMES[name[:-1]] + 12 * (int(name[-1]) + 1)


def hz(midi: float) -> float:
    return 440.0 * 2 ** ((midi - 69) / 12)


def chord(name: str) -> tuple[int, list[int]]:
    root = name[:2] if name[1:2] in ("#", "b") else name[:1]
    return NAMES[root], SHAPES[name[len(root):]]


def voiced(name: str, low: int) -> list[int]:
    """The chord's notes from `low` up, each the nearest there is: hands move little."""
    root, shape = chord(name)
    return sorted({low + (root + step - low) % 12 + (12 if step > 12 else 0) for step in shape})


# --- Instruments: each gives a mono sound for (pitch, seconds) -------------------------------

def clock(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * RATE)) / RATE


def held(time: np.ndarray, seconds: float, attack: float, release: float) -> np.ndarray:
    return np.minimum(1, time / attack) * np.clip((seconds - time) / release, 0, 1)


def saw(midi: float, seconds: float, cutoff, odd=False, bend=None) -> np.ndarray:
    """Harmonics up to what the ear and the file can take, dulled above `cutoff` (Hz, may
    change on the way): a filter that never aliases."""
    time = clock(seconds)
    base = hz(midi)
    phase = 2 * np.pi * np.cumsum(np.full(len(time), base) * (bend if bend is not None else 1.0)) / RATE
    cut = np.broadcast_to(cutoff, time.shape)
    out = np.zeros_like(time)
    for k in range(1, int(min(48, 11000 / base)) + 1, 2 if odd else 1):
        out += np.sin(k * phase + k * 0.7) / k / np.sqrt(1 + (k * base / cut) ** 4)
    return out


def pad(midi, seconds, bright=1400.0):
    time = clock(seconds)
    sweep = bright * (0.55 + 0.45 * np.sin(np.pi * np.clip(time / seconds, 0, 1)))
    out = sum(saw(midi + d, seconds, sweep) for d in (-0.09, 0.0, 0.1))
    return out * held(time, seconds, 0.25, 0.35) * 0.3


def stab(midi, seconds, bright=2600.0):
    time = clock(seconds)
    return saw(midi, seconds, 300 + bright * np.exp(-time * 9)) * held(time, seconds, 0.004, 0.05) * np.exp(-time * 3.5)


def pluck(midi, seconds, bright=3000.0):
    time = clock(seconds)
    return saw(midi, seconds, 250 + bright * np.exp(-time * 16), odd=True) * held(time, seconds, 0.003, 0.04) * np.exp(-time * 5)


def lead(midi, seconds, bright=2600.0):
    time = clock(seconds)
    sway = 1 + 0.006 * np.sin(2 * np.pi * 5.4 * time) * np.clip((time - 0.18) * 4, 0, 1)
    out = saw(midi, seconds, bright, bend=sway) + 0.6 * saw(midi + 0.08, seconds, bright, bend=sway)
    return out * held(time, seconds, 0.012, 0.07) * 0.6


def keys(midi, seconds, hard=0.7):
    """An electric piano: a bell that dies at once on a tone that lingers."""
    time = clock(seconds)
    f = hz(midi)
    bell = np.sin(2 * np.pi * f * 14 * time) * np.exp(-time * 22) * 0.35 * hard
    body = np.sin(2 * np.pi * f * time) * np.exp(-time * 2.4) * (0.9 + 0.8 * hard)
    out = np.sin(2 * np.pi * f * time + body * 0.8 + bell) * np.exp(-time * 1.5)
    return out * held(time, seconds, 0.003, 0.12) * (1 + 0.12 * np.sin(2 * np.pi * 4.6 * time))


def clav(midi, seconds):
    time = clock(seconds)
    out = saw(midi, seconds, 900 + 4200 * np.exp(-time * 26)) - saw(midi + 12, seconds, 2400) * 0.35
    return out * held(time, seconds, 0.002, 0.02) * np.exp(-time * 9)


def bass(midi, seconds, bright=700.0):
    time = clock(seconds)
    sub = np.sin(2 * np.pi * hz(midi) * time)
    return (sub * 0.9 + saw(midi, seconds, 120 + bright * np.exp(-time * 10)) * 0.7) * held(time, seconds, 0.004, 0.03) * np.exp(-time * 1.2)


def upright(midi, seconds):
    time = clock(seconds)
    f = hz(midi)
    out = np.sin(2 * np.pi * f * time + 0.9 * np.sin(2 * np.pi * f * time) * np.exp(-time * 7)) * np.exp(-time * 2.6)
    knock = np.sin(2 * np.pi * 190 * time) * np.exp(-time * 70) * 0.25
    return (out + knock) * held(time, seconds, 0.006, 0.05)


def string(midi, seconds, damp=0.996, dice=None):
    """A plucked string: a burst of noise going round a loop as long as its wave."""
    n = int(seconds * RATE)
    f = hz(midi)
    loop = RATE / f - 0.5
    size = int(loop)
    part = loop - size
    burst = np.zeros(n)
    kick = (dice or np.random.default_rng(int(midi * 100))).uniform(-1, 1, size)
    burst[:min(size, n)] = signal.lfilter([0.6, 0.4], [1], kick)[:n]
    a = np.zeros(size + 3)
    a[0] = 1
    a[size] -= damp * 0.5 * (1 - part)
    a[size + 1] -= damp * 0.5
    a[size + 2] -= damp * 0.5 * part
    return signal.lfilter([1], a, burst) * held(clock(seconds)[:n], seconds, 0.001, 0.03)


def driven(x, drive=7.0):
    """Through an amplifier turned up, and its speaker."""
    x = np.tanh(x * drive) + 0.25 * np.tanh(x * drive * 3)
    x = signal.sosfilt(signal.butter(2, [95, 4300], "band", fs=RATE, output="sos"), x)
    return x * 0.6


NOISE = np.random.default_rng(88)


def hiss(seconds, low, high):
    sos = signal.butter(2, [low, min(high, RATE * 0.49)], "band", fs=RATE, output="sos")
    return signal.sosfilt(sos, NOISE.standard_normal(int(seconds * RATE)))


def kick(hard=1.0, low=48.0):
    time = clock(0.42)
    phase = 2 * np.pi * np.cumsum(low + 150 * np.exp(-time * 38)) / RATE
    return (np.sin(phase) * np.exp(-time * 8.5) + hiss(0.42, 1500, 6000) * np.exp(-time * 220) * 0.4) * hard


def snare(body=190.0, long=17.0):
    time = clock(0.36)
    tone = np.sin(2 * np.pi * body * time) + 0.6 * np.sin(2 * np.pi * body * 1.51 * time)
    return tone * np.exp(-time * 30) * 0.55 + hiss(0.36, 1100, 9000) * np.exp(-time * long) * 0.85


def rim():
    time = clock(0.09)
    return (np.sin(2 * np.pi * 1730 * time) + np.sin(2 * np.pi * 820 * time)) * np.exp(-time * 85) * 0.5


def clap():
    time = clock(0.3)
    gate = sum(np.exp(-np.clip(time - s, 0, None) * 120) * (time >= s) for s in (0.0, 0.011, 0.023)) * 0.6 + np.exp(-time * 16) * 0.5
    return hiss(0.3, 900, 5000) * gate


def hat(open_=False):
    seconds = 0.32 if open_ else 0.07
    return hiss(seconds, 7000, 15000) * np.exp(-clock(seconds) * (11 if open_ else 70)) * 0.7


def shaker():
    time = clock(0.11)
    return hiss(0.11, 4500, 12000) * np.sin(np.pi * time / 0.11) ** 2 * 0.5


def crash():
    return hiss(2.2, 3500, 14000) * np.exp(-clock(2.2) * 2.1) * 0.6


def tom(pitch=110.0):
    time = clock(0.4)
    return np.sin(2 * np.pi * np.cumsum(pitch * (1 + 0.6 * np.exp(-time * 26))) / RATE) * np.exp(-time * 9)


# --- A song: sounds put down in time, with a room round them ----------------------------------

class Song:
    def __init__(self, tempo: float, bars: int, swing: float = 0.0, seed: int = 1):
        self.beat = 60.0 / tempo
        self.length = bars * 4 * self.beat
        self.swing = swing
        self.dice = np.random.default_rng(seed)
        n = int((self.length + 6.0) * RATE)
        self.dry = np.zeros((2, n))
        self.room = np.zeros((2, n))
        self.echo = np.zeros((2, n))
        self.pumped = np.zeros((2, n))  # gives way to the kick
        self.kicks: list[float] = []

    def at(self, bar: float, step: float) -> float:
        """Seconds at a sixteenth of a bar; every other one late by the swing."""
        late = self.swing * self.beat * 0.25 if step % 2 == 1 else 0.0
        return (bar * 16 + step) * self.beat * 0.25 + late

    def put(self, when: float, sound: np.ndarray, loud: float, pan=0.0, room=0.0, echo=0.0, pumped=False, loose=0.0):
        i = max(0, int((when + self.dice.normal(0, loose) if loose else when) * RATE))
        sides = np.array([np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)])[:, None] * loud * 1.414
        n = min(len(sound), self.dry.shape[1] - i)
        (self.pumped if pumped else self.dry)[:, i:i + n] += sides * sound[:n]
        if room:
            self.room[:, i:i + n] += sides * sound[:n] * room
        if echo:
            self.echo[:, i:i + n] += sides * sound[:n] * echo

    def drums(self, bar: int, **lines):
        """Sixteen steps to a line: 'x' hit, 'X' hard, 'o' soft or open."""
        for name, line in lines.items():
            for step, mark in enumerate(line.replace(" ", "")):
                if mark == ".":
                    continue
                hard = {"X": 1.0, "x": 0.8, "o": 0.45}[mark]
                when = self.at(bar, step)
                if name == "kick":
                    self.kicks.append(when)
                    self.put(when, kick(), hard * 0.95)
                elif name == "snare":
                    self.put(when, snare(), hard * 0.55, 0.04, room=0.25)
                elif name == "clap":
                    self.put(when, clap(), hard * 0.5, -0.06, room=0.3)
                elif name == "rim":
                    self.put(when, rim(), hard * 0.4, 0.2, room=0.2)
                elif name == "hat":
                    self.put(when, hat(mark == "o"), hard * 0.26, 0.3, loose=0.002)
                elif name == "shaker":
                    self.put(when, shaker(), hard * 0.3, -0.35, loose=0.003)
                elif name == "tom":
                    self.put(when, tom(90 + step * 6), hard * 0.6, 0.4 - step * 0.05, room=0.25)

    def play(self, tune, bar: float, phrase: str, loud: float, **how):
        """'A4:2 -:1 C5:1' is a tune in sixteenths; '-' is silence."""
        step = 0.0
        for word in phrase.split():
            name, length = word.split(":")
            if name != "-":
                self.put(self.at(bar + int(step // 16), step % 16), tune(note(name), float(length) * self.beat * 0.25 * 0.95 + 0.03), loud, **how)
            step += float(length)

    def finish(self, room=1.6, wet=0.5, echo_beats=0.75, pump=0.55) -> np.ndarray:
        n = self.dry.shape[1]
        gain = np.ones(n)
        for when in self.kicks:
            i = int(when * RATE)
            dip = 1 - pump * np.exp(-clock(self.beat) * 9)
            m = min(len(dip), n - i)
            gain[i:i + m] = np.minimum(gain[i:i + m], dip[:m])
        out = self.dry + self.pumped * gain
        # Echoes, from side to side and duller each time.
        tap = int(echo_beats * self.beat * RATE)
        ring = self.echo
        dull = signal.butter(1, 3200, fs=RATE, output="sos")
        for k in range(1, 6):
            ring = signal.sosfilt(dull, np.roll(ring[::-1], tap, axis=1)) * 0.52
            ring[:, :tap] = 0
            out += ring
        # The room: noise that dies away, another for each ear.
        time = clock(room)
        dice = np.random.default_rng(4)
        send = self.room + self.echo * 0.4 + self.pumped * 0.12
        for ear in range(2):
            tail = signal.sosfilt(signal.butter(2, [220, 5200], "band", fs=RATE, output="sos"), dice.standard_normal(len(time)) * np.exp(-time * 6.9 / room))
            tail /= np.sqrt(np.sum(tail**2))
            out[ear] += signal.fftconvolve(send[ear] * 0.7 + send[1 - ear] * 0.3, tail)[:n] * wet
        # What rings on past the end is heard at the beginning: it goes round.
        end = int(self.length * RATE)
        tail = out[:, end:]
        out = out[:, :end].copy()
        out[:, :tail.shape[1]] += tail
        return master(out)


def master(x: np.ndarray) -> np.ndarray:
    x = signal.sosfilt(signal.butter(2, 32, "high", fs=RATE, output="sos"), x)
    # Small speakers are what most will hear it on: less of what they lose, more of what
    # carries, and wider than the notes were put down.
    x = x - 0.42 * signal.sosfilt(signal.butter(1, 130, fs=RATE, output="sos"), x)
    x = x + 0.9 * signal.sosfilt(signal.butter(1, 2400, "high", fs=RATE, output="sos"), x)
    middle, side = (x[0] + x[1]) / 2, (x[0] - x[1]) / 2
    x = np.stack([middle + side * 1.7, middle - side * 1.7])
    # All stations as loud as each other, and what sticks out rounded off.
    x = x / np.sqrt(np.mean(x**2)) * 0.2
    x = np.tanh(x * 1.15) / np.tanh(1.15)
    return x * (0.74 / np.max(np.abs(x)))


# --- Neon Tide: synthesizers after dark --------------------------------------------------------

def tide_1() -> np.ndarray:
    verse = ["Am", "Am", "F", "F", "C", "C", "G", "Em"]
    lift = ["F", "G", "Am", "C", "F", "G", "E", "E7"]
    form = verse[:4] + verse + lift + ["Dm", "Dm", "F", "G"] + verse[:4] + lift
    s = Song(104, len(form))
    tune_a = "E5:3 D5:3 C5:2 A4:8 C5:3 D5:3 E5:2 A4:8 A4:3 C5:3 F5:2 E5:4 C5:4 A4:12 -:4"
    tune_b = "G4:3 C5:3 E5:2 G5:8 E5:3 D5:3 C5:2 E5:8 D5:6 B4:2 G4:8 B4:6 G4:2 E4:8"
    hook = "A5:4 G5:2 F5:2 C5:8 B4:4 D5:4 G5:6 F5:2 E5:4 C5:4 A4:8 G5:4 E5:4 C5:8 A5:4 G5:2 F5:2 C5:8 D5:4 G5:4 B5:8 G#5:8 E5:8 B4:8 D5:8"
    for bar, name in enumerate(form):
        root, _ = chord(name)
        low = 33 + (root - 9) % 12
        for step in range(0, 16, 2):
            s.put(s.at(bar, step), bass(low + (12 if step % 8 == 6 else 0), s.beat * 0.46), 0.42, pumped=True)
        for p in voiced(name, 55):
            s.put(s.at(bar, 0), pad(p, s.beat * 4.1), 0.16, 0.35 if p % 2 else -0.35, room=0.5, pumped=True)
        notes = voiced(name, 64)
        if bar >= 4 and not 20 <= bar < 24:
            for step in range(16):
                p = notes[[0, 1, 2, 1, 2, 1, 0, 2][step % 8] % len(notes)] + (12 if step % 8 == 4 else 0)
                s.put(s.at(bar, step), pluck(p, s.beat * 0.4, 1500 + 1500 * np.sin(bar * 0.5) ** 2), 0.10, 0.5 * (-1) ** step, echo=0.35)
        if bar >= 2 and not 20 <= bar < 23:
            s.drums(bar, kick="X... x... X... x...", hat="..x. ..x. ..x. ..o." if bar % 4 == 3 else "..x. ..x. ..x. ..x.")
        if bar >= 4 and not 20 <= bar < 24:
            s.drums(bar, snare=".... X... .... X...")
        if bar in (3, 11, 23):
            s.drums(bar, tom=".... .... x.x. xxxx")
        if bar in (4, 12, 24):
            s.put(s.at(bar, 0), crash(), 0.3, room=0.3)
    s.play(lead, 4, tune_a, 0.17, pan=0.1, echo=0.4, room=0.3)
    s.play(lead, 8, tune_b, 0.17, pan=0.1, echo=0.4, room=0.3)
    s.play(lead, 12, hook, 0.18, pan=-0.05, echo=0.4, room=0.3)
    s.play(lead, 28, hook, 0.18, pan=-0.05, echo=0.4, room=0.3)
    return s.finish(room=2.2, wet=0.55)


def tide_2() -> np.ndarray:
    a = ["Dm9", "Bbmaj7", "Gm7", "A7"]
    b = ["Bbmaj7", "C", "Am7", "Dm9", "Gm7", "C", "Fmaj7", "A7"]
    form = a + a + b + a + b + a
    s = Song(92, len(form), seed=3)
    sung = "F5:6 E5:2 D5:8 D5:6 C5:2 A4:8 Bb4:4 D5:4 G5:6 F5:2 E5:8 C#5:8"
    high = "F5:4 D5:4 Bb4:8 G5:4 E5:4 C5:8 E5:6 D5:2 C5:8 D5:12 -:4 Bb4:4 D5:4 F5:8 E5:4 G5:4 C6:8 A5:12 F5:4 E5:8 C#5:8"
    for bar, name in enumerate(form):
        root, _ = chord(name)
        low = 34 + (root - 10) % 12
        for step, long in ((0, 5), (6, 2), (8, 4), (13, 3)):
            s.put(s.at(bar, step), bass(low + (7 if step == 13 else 0), s.beat * long * 0.25, 1100), 0.45, pumped=True)
        for i, p in enumerate(voiced(name, 57)):
            s.put(s.at(bar, 0), pad(p, s.beat * 4.1, 1900), 0.15, 0.6 - 0.35 * i, room=0.6, pumped=True)
            for step in (3, 11):
                s.put(s.at(bar, step), stab(p + 12, s.beat * 0.4), 0.06, -0.3, echo=0.5)
        if bar >= 4:
            s.drums(bar, kick="X... ..x. ..X. ....", snare=".... X... .... X..o", hat="x.xx x.xx x.xx x.xo")
        if bar % 8 == 7:
            s.drums(bar, tom=".... .... .... xxxx")
        if bar in (4, 8, 20):
            s.put(s.at(bar, 0), crash(), 0.28, room=0.4)
    for bar in (4, 16):
        s.play(lambda m, d: lead(m, d, 1900), bar, sung, 0.17, pan=0.12, echo=0.45, room=0.4)
    for bar in (8, 20):
        s.play(lambda m, d: lead(m, d, 2600), bar, high, 0.16, pan=-0.1, echo=0.45, room=0.4)
    return s.finish(room=2.6, wet=0.6, echo_beats=0.75)


# --- Pelican Gold: a band that wants you to move -----------------------------------------------

def gold_1() -> np.ndarray:
    a = ["Em9", "Em9", "A13", "A13"]
    b = ["Cmaj7", "D", "Bm7", "Em9", "Am7", "Bm7", "Cmaj7", "B7b9"]
    form = a + a + a + b + a + a + b
    s = Song(112, len(form), swing=0.16, seed=5)
    line = {"Em9": "E2:3 -:1 E3:1 -:1 D3:2 -:2 B2:2 D3:1 E3:3", "A13": "A2:3 -:1 A2:1 -:1 G3:2 -:2 E3:2 F#3:1 G3:3"}
    horns = "-:4 B4:2 D5:1 E5:3 -:6 -:4 E5:1 -:1 D5:2 B4:4 -:4 -:4 C#5:2 E5:1 F#5:3 -:6 G5:2 F#5:2 E5:2 C#5:6 -:4"
    chorus = "E5:6 G5:2 B5:8 A5:6 F#5:2 D5:8 D5:4 F#5:4 A5:6 F#5:2 G5:12 -:4 E5:6 C5:2 A4:8 F#5:6 D5:2 B4:8 G5:4 B5:4 E5:8 D#5:8 F#5:4 A5:4"
    for bar, name in enumerate(form):
        root, _ = chord(name)
        if name in line:
            s.play(lambda m, d: bass(m, d, 1500), bar, line[name], 0.5)
        else:
            low = 28 + (root - 4) % 12
            for step, up in ((0, 0), (3, 12), (6, 0), (8, 0), (10, 7), (12, 10), (14, 12)):
                s.put(s.at(bar, step), bass(low + up, s.beat * 0.4, 1300), 0.46)
        notes = voiced(name, 58)
        for step, loud in ((0, 1.0), (3, 0.5), (6, 0.8), (7, 0.4), (10, 0.9), (13, 0.6), (15, 0.4)):
            for p in notes[-3:]:
                s.put(s.at(bar, step), clav(p, s.beat * (0.35 if loud > 0.7 else 0.14)), 0.10 * loud, 0.45, room=0.1, loose=0.002)
        for p in notes:
            s.put(s.at(bar, 0), keys(p, s.beat * 3.8, 0.4), 0.075, -0.4, room=0.25)
        if bar >= 4:
            s.drums(bar, kick="X..x ..x. X... ..x.", snare=".... X..o .o.. X...", hat="x.x. x.x. x.x. x.o.", shaker="oxox oxox oxox oxox")
        else:
            s.drums(bar, hat="x.x. x.x. x.x. x.x.", rim=".... x... .... x..x")
        if name not in line:
            s.drums(bar, clap=".... x... .... x...")
        if bar in (4, 12, 20, 28):
            s.put(s.at(bar, 0), crash(), 0.26, room=0.2)
    for bar in (8, 24):
        for third in (0, 7):
            s.play(lambda m, d, up=third: stab(m - 12 + up, d + 0.05, 3400) * 1.2, bar, horns, 0.13, pan=-0.15 + third * 0.05, room=0.35)
    for bar in (12, 28):
        s.play(lambda m, d: lead(m, d, 3400), bar, chorus, 0.14, pan=0.05, room=0.4, echo=0.15)
        s.play(lambda m, d: pad(m - 12, d, 2400), bar, chorus, 0.22, pan=-0.2, room=0.5)
    return s.finish(room=1.3, wet=0.4, pump=0.15)


def gold_2() -> np.ndarray:
    a = ["Fm9", "Bb9", "Ebmaj7", "Abmaj7"]
    b = ["Dbmaj7", "Eb", "Cm7", "Fm9", "Bbm7", "C7b9", "Fm9", "Fm9"]
    form = a + a + b + a + b + a + a
    s = Song(118, len(form), seed=6)
    strings = "C5:4 Eb5:4 Ab5:6 G5:2 F5:4 D5:4 Bb4:8 G5:4 Bb5:4 G5:4 D5:4 Eb5:12 C5:4"
    chorus = "F5:4 Ab5:4 C6:8 Bb5:4 G5:4 Eb5:8 G5:6 F5:2 Eb5:4 C5:4 Ab4:12 C5:4 Db5:4 F5:4 Bb5:8 E5:4 G5:4 C6:4 Bb5:4 Ab5:16 -:16"
    for bar, name in enumerate(form):
        root, _ = chord(name)
        low = 29 + (root - 5) % 12
        # The octaves the genre lives on.
        for step in range(0, 16, 2):
            s.put(s.at(bar, step), bass(low + (12 if step % 4 == 2 else 0) + (7 if step == 12 else 0), s.beat * 0.4, 1200), 0.44)
        notes = voiced(name, 60)
        for step, loud in ((2, 1.0), (6, 0.9), (7, 0.5), (10, 1.0), (14, 0.8)):
            for p in notes[-4:]:
                s.put(s.at(bar, step), string(p, s.beat * 0.3, 0.985), 0.17 * loud, 0.5, room=0.12)
        for i, p in enumerate(notes):
            s.put(s.at(bar, 0), pad(p, s.beat * 4.05, 2600), 0.075, -0.6 + 0.4 * i, room=0.4)
        if bar >= 4:
            s.drums(bar, kick="X... X... X... X...", hat="..o. ..o. ..o. ..o.", shaker="xoxo xoxo xoxo xoxo")
            s.drums(bar, snare=".... x... .... x...", clap=".... X... .... X...")
        if bar % 8 == 7:
            s.drums(bar, tom=".... .... ..x. x.xx")
        if bar in (4, 8, 20, 28):
            s.put(s.at(bar, 0), crash(), 0.24, room=0.2)
    for bar in (4, 16, 28, 32):
        s.play(lambda m, d: pad(m, d + 0.1, 3200), bar, strings, 0.36, pan=0.25, room=0.5)
        s.play(lambda m, d: pad(m + 12, d + 0.1, 3200), bar, strings, 0.14, pan=-0.3, room=0.5)
    for bar in (8, 20):
        s.play(lambda m, d: lead(m, d, 3000), bar, chorus, 0.15, pan=0.0, room=0.35, echo=0.2)
    return s.finish(room=1.5, wet=0.45, pump=0.2)


# --- Low Lamp: slow, late, and a little worn ----------------------------------------------------

def worn(x: np.ndarray, seed: int) -> np.ndarray:
    """As off an old record: the top gone, a slow wow, dust."""
    dice = np.random.default_rng(seed)
    n = x.shape[1]
    time = np.arange(n) / RATE
    turns = max(1, round(n / RATE * 0.55))  # whole turns, so that it goes round
    where = np.arange(n) + 26 * np.sin(2 * np.pi * turns * time / (n / RATE))
    out = np.stack([np.interp(where % n, np.arange(n), side) for side in x])
    out = signal.sosfilt(signal.butter(2, 6200, fs=RATE, output="sos"), out)
    dust = np.zeros(n)
    spots = dice.integers(0, n, int(n / RATE * 7))
    dust[spots] = dice.uniform(-1, 1, len(spots)) ** 3
    dust = signal.sosfilt(signal.butter(1, [900, 6000], "band", fs=RATE, output="sos"), dust) * 0.12
    return master(out + dust + dice.standard_normal(n) * 0.0016)


def lamp_1() -> np.ndarray:
    a = ["Dm9", "G13", "Cmaj9", "A7b9"]
    b = ["Fmaj7", "Em7", "Dm9", "G13", "Fmaj7", "Bm7b5", "Em7", "A7b9"]
    form = a + a + b + a + a
    s = Song(80, len(form), swing=0.34, seed=7)
    sung = "-:2 A4:2 C5:2 E5:2 F5:3 E5:1 D5:4 B4:6 -:2 A4:2 G4:6 -:2 E4:2 G4:2 B4:2 D5:4 C5:4 Bb4:3 A4:1 G4:4 E4:4 -:4"
    second = "C5:6 A4:2 E5:8 D5:3 B4:3 G4:2 E4:8 F4:2 A4:2 C5:2 E5:2 D5:8 B4:12 -:4 A5:6 G5:2 E5:4 C5:4 D5:4 F5:4 A5:8 G5:6 E5:2 D5:4 B4:4 C#5:8 A4:8"
    for bar, name in enumerate(form):
        root, shape = chord(name)
        low = 33 + (root - 9) % 12
        for step, up, long in ((0, 0, 5), (6, 7, 2), (8, 0, 4), (13, shape[1] + 0, 1.5), (14, -1 if bar % 4 != 3 else 2, 2)):
            s.put(s.at(bar, step), upright(low + up, s.beat * 0.25 * long), 0.55, loose=0.006)
        for step, loud, long in ((0, 1.0, 6), (7, 0.55, 2), (10, 0.7, 5)):
            for i, p in enumerate(voiced(name, 53)):
                s.put(s.at(bar, step) + i * 0.012, keys(p, s.beat * 0.25 * long, 0.5 * loud), 0.13 * loud, -0.3 + i * 0.12, room=0.3, loose=0.006)
        if bar >= 2:
            s.drums(bar, kick="X..o ..x. ..x. ....", rim=".... x... .... x..o", hat="x.xo x.xo x.xo x.xx")
        if bar >= 12:
            s.drums(bar, shaker="o.x. o.x. o.x. o.x.")
    s.play(lambda m, d: keys(m, d + 0.25, 0.9), 4, sung, 0.26, pan=0.25, room=0.35, echo=0.2)
    s.play(lambda m, d: string(m, d + 0.3, 0.9965) * 1.6, 8, second, 0.24, pan=0.2, room=0.4, echo=0.25)
    s.play(lambda m, d: keys(m, d + 0.25, 0.9), 20, sung, 0.24, pan=0.25, room=0.35, echo=0.25)
    return worn(s.finish(room=1.7, wet=0.45, pump=0.1), 1)


def lamp_2() -> np.ndarray:
    a = ["Ebmaj9", "Cm9", "Fm9", "Bb13"]
    b = ["Abmaj7", "Gm7", "Fm9", "Ebmaj9", "Abmaj7", "Am7b5", "Gm7", "C7b9", "Fm9", "Bb13"]
    form = a + a + b + a + a
    s = Song(74, len(form), swing=0.3, seed=8)
    sung = "G4:4 Bb4:4 D5:6 C5:2 Eb5:6 D5:2 Bb4:4 G4:4 Ab4:4 C5:4 G5:6 F5:2 D5:8 -:4 F4:2 G4:2"
    low_tune = "C5:8 Eb5:4 G5:4 F5:6 D5:2 Bb4:8 Ab4:4 C5:4 F5:8 G5:12 -:4 Eb5:4 C5:4 Ab4:8 C5:4 Eb5:4 A5:4 G5:4 F5:4 D5:4 Bb4:8 Db5:4 E5:4 G5:8 Ab5:6 F5:2 C5:8 D5:8 F5:4 Ab5:4"
    for bar, name in enumerate(form):
        root, _ = chord(name)
        low = 31 + (root - 7) % 12
        for step, up, long in ((0, 0, 6), (7, 12, 1.5), (8, 7, 3), (12, 0, 3)):
            s.put(s.at(bar, step), upright(low + up, s.beat * 0.25 * long), 0.55, loose=0.007)
        notes = voiced(name, 55)
        for i, p in enumerate(notes):
            s.put(s.at(bar, 0) + i * 0.03, string(p, s.beat * 3.4, 0.9972), 0.20, 0.4 - i * 0.12, room=0.35)
        for i, step in enumerate((6, 8, 10, 12, 14)):
            s.put(s.at(bar, step), string(notes[i % len(notes)] + (12 if i > 2 else 0), s.beat * 0.8, 0.996), 0.13, -0.35, room=0.35, loose=0.006)
        if bar >= 4:
            s.drums(bar, kick="X... ..o. .xx. ....", snare=".... o... .... o...", rim=".... x... .... x...", hat="x.x. x.xo x.x. x.x.")
    s.play(lambda m, d: pad(m, d + 0.15, 1500) + 0.4 * keys(m, d + 0.15), 4, sung, 0.42, pan=0.1, room=0.45, echo=0.2)
    s.play(lambda m, d: keys(m, d + 0.3, 1.0), 8, low_tune, 0.25, pan=0.2, room=0.4, echo=0.25)
    s.play(lambda m, d: pad(m, d + 0.15, 1500) + 0.4 * keys(m, d + 0.15), 18, sung, 0.42, pan=0.1, room=0.45, echo=0.2)
    return worn(s.finish(room=1.9, wet=0.5, pump=0.1), 2)


# --- Rust Belt Static: two guitars and no patience ----------------------------------------------

def power(s: Song, bar: int, step: float, root: int, long: float, loud: float, muted=False):
    seconds = s.beat * 0.25 * long
    for side, seed in ((-0.75, 1), (0.75, 2)):
        dice = np.random.default_rng(int(bar * 16 + step) * 2 + seed)
        strings = sum(string(root + up, seconds, 0.94 if muted else 0.997, dice) for up in (0, 7, 12))
        s.put(s.at(bar, step), driven(strings, 3.0 if muted else 5.0), loud, side, room=0.12, loose=0.002)


def rust_1() -> np.ndarray:
    a = ["E", "E", "G", "A"]
    b = ["C", "G", "D", "A", "C", "G", "B", "B"]
    form = a * 3 + b + a * 2 + ["C", "C", "D", "D"] + a + b + a
    s = Song(144, len(form), seed=9)
    riff = "E5:2 G5:2 A5:2 G5:2 E5:2 D5:2 B4:4 E5:2 G5:2 A5:2 B5:2 A5:2 G5:2 E5:4 G5:2 B5:2 D6:4 B5:2 A5:2 G5:4 A5:3 G5:3 E5:2 C#5:4 E5:4"
    sung = "G5:6 E5:2 C5:4 E5:4 D5:8 B4:8 F#5:6 E5:2 D5:4 A4:4 C#5:8 E5:8 G5:4 A5:4 G5:4 E5:4 B5:8 G5:8 F#5:8 D#5:8 B4:8 F#5:8"
    for bar, name in enumerate(form):
        root = 40 + (chord(name)[0] - 4) % 12
        quiet = 28 <= bar < 32
        verse = name in ("E", "G", "A") and not quiet
        if quiet:
            power(s, bar, 0, root, 15.5, 0.26)
        elif verse:
            for step in range(0, 16, 2):
                power(s, bar, step, root, 3 if step in (0, 6, 12) else 1.8, 0.26 if step in (0, 6, 12) else 0.21, muted=step not in (0, 6, 12))
        else:
            for step, long in ((0, 6), (6, 2), (8, 4), (12, 4)):
                power(s, bar, step, root, long * 0.98, 0.26)
        for step in range(0, 16, 2):
            s.put(s.at(bar, step), bass(root - 12, s.beat * 0.47, 1500), 0.42)
        if bar >= 4 and not quiet:
            s.drums(bar, kick="X..x ..X. X.x. ....", snare=".... X... .... X...", hat="x.x. x.x. x.x. x.x.")
        elif quiet:
            s.drums(bar, kick="X... x... X... x...", tom="..x. ..x. x.x. xxxx" if bar == 31 else "..x. ..x. ..x. ..x.")
        if bar in (4, 12, 20, 32, 36, 44):
            s.put(s.at(bar, 0), crash(), 0.36, room=0.2)
    lead_guitar = lambda m, d: driven(string(m, d + 0.1, 0.9985) + 0.7 * string(m + 0.06, d + 0.1, 0.9985), 9.0)
    for bar in (8, 24, 44):
        s.play(lead_guitar, bar, riff, 0.2, pan=0.15, room=0.3, echo=0.2)
    for bar in (12, 36):
        s.play(lead_guitar, bar, sung, 0.2, pan=-0.1, room=0.35, echo=0.25)
    return s.finish(room=1.2, wet=0.35, pump=0.0)


def rust_2() -> np.ndarray:
    a = ["A", "A", "C", "D"]
    b = ["F", "G", "A", "A", "F", "G", "E", "E"]
    form = a * 2 + b + a * 2 + b + a * 2
    s = Song(126, len(form), swing=0.1, seed=10)
    walk = {"A": "A2:2 A2:2 C3:2 D3:2 E3:2 D3:2 C3:2 G2:2", "C": "C3:2 C3:2 E3:2 G3:2 A3:2 G3:2 E3:2 C3:2", "D": "D3:2 D3:2 F3:2 G3:2 A3:2 G3:2 F3:2 E3:2"}
    riff = "A4:3 C5:3 D5:2 E5:4 D5:2 C5:2 A4:3 C5:3 A4:2 G4:4 A4:4 E5:3 G5:3 A5:2 G5:4 E5:4 F#5:3 D5:3 A4:2 D5:8"
    sung = "C5:4 A4:4 F5:6 E5:2 D5:4 B4:4 G5:8 E5:4 C5:4 A5:8 G5:4 E5:4 C5:8 A5:6 G5:2 F5:4 C5:4 B4:4 D5:4 G5:8 G#5:12 E5:4 B4:8 E5:8"
    for bar, name in enumerate(form):
        root = 40 + (chord(name)[0] - 4) % 12
        if name in walk:
            s.play(lambda m, d: bass(m, d, 1400), bar, walk[name], 0.46)
            for step, long in ((0, 3), (3, 3), (8, 2), (11, 4)):
                power(s, bar, step, root, long * 0.9, 0.22, muted=step == 8)
        else:
            for step in range(0, 16, 2):
                s.put(s.at(bar, step), bass(root - 12, s.beat * 0.47, 1400), 0.44)
            for step, long in ((0, 4), (4, 4), (8, 6), (14, 2)):
                power(s, bar, step, root, long * 0.97, 0.25)
        if bar >= 2:
            s.drums(bar, kick="X... ..x. X.x. ....", snare=".... X... .... X..o", hat="x.x. x.x. x.x. x.o.")
        if bar % 8 == 7:
            s.drums(bar, tom=".... .... xx.x xxxx")
        if bar in (4, 8, 16, 24, 32):
            s.put(s.at(bar, 0), crash(), 0.34, room=0.2)
    organ = lambda m, d: sum(np.sin(2 * np.pi * hz(m) * k * clock(d)) * g for k, g in ((1, 1), (2, 0.7), (3, 0.4), (4, 0.25))) * held(clock(d), d, 0.01, 0.03) * 0.4
    for bar, name in enumerate(form):
        for p in voiced(name, 60):
            s.put(s.at(bar, 0), organ(p, s.beat * 3.95), 0.07, 0.1, room=0.3)
    lead_guitar = lambda m, d: driven(string(m, d + 0.12, 0.9985) + 0.7 * string(m - 0.05, d + 0.12, 0.9985), 7.0)
    for bar in (4, 16, 20, 36):
        s.play(lead_guitar, bar, riff, 0.21, pan=0.15, room=0.3, echo=0.15)
    for bar in (8, 24):
        s.play(lead_guitar, bar, sung, 0.21, pan=-0.12, room=0.35, echo=0.25)
    return s.finish(room=1.2, wet=0.35, pump=0.0)


TRACKS = {track.__name__: track for track in (tide_1, tide_2, gold_1, gold_2, lamp_1, lamp_2, rust_1, rust_2)}


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / ".gdignore").touch()  # (played from the file itself: core/radio.gd)
    for name in sys.argv[1:] or TRACKS:
        global NOISE
        NOISE = np.random.default_rng(88)
        sound = TRACKS[name]()
        raw = (np.clip(sound.T, -1, 1) * 32767).astype("<i2").tobytes()
        file = OUT / f"{name}.mp3"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                        "-c:a", "libmp3lame", "-b:a", f"{KBITS}k", "-joint_stereo", "1", "-map_metadata", "-1", str(file)], input=raw, check=True)
        print(f"{file.name}  {sound.shape[1] / RATE:.1f} s  {file.stat().st_size / 1e6:.2f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
