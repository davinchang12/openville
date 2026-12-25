#!/usr/bin/env python3
"""Generates Openville's placeholder sound effects procedurally (no recordings), so they are
free to use under CC0. Re-run to regenerate content/sounds/*.wav:

    python tools/generate_sounds.py

Replace any file with a better recording (same name, CC0/CC BY) whenever you like.
"""
from pathlib import Path
import wave

import numpy as np
from scipy import signal

import animal_sounds

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "content" / "sounds"
rng = np.random.default_rng(2026)


def save(name: str, samples: np.ndarray, peak: float = 0.8) -> None:
    samples = samples / max(1e-9, np.max(np.abs(samples))) * peak
    data = (samples * 32767).astype(np.int16)
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())
    print(f"{name}.wav  {len(samples) / RATE:.2f}s")


def t(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * RATE)) / RATE


def lowpass(x: np.ndarray, cutoff: float, order: int = 4) -> np.ndarray:
    b, a = signal.butter(order, cutoff / (RATE / 2), "low")
    return signal.filtfilt(b, a, x)


def highpass(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    b, a = signal.butter(order, cutoff / (RATE / 2), "high")
    return signal.filtfilt(b, a, x)


def bandpass(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    b, a = signal.butter(order, [lo / (RATE / 2), hi / (RATE / 2)], "band")
    return signal.filtfilt(b, a, x)


def loopable(x: np.ndarray, fade: float = 0.25) -> np.ndarray:
    """Crossfade the tail into the head so the sound loops without a click."""
    n = int(fade * RATE)
    head, body, tail = x[:n], x[n:-n], x[-n:]
    ramp = np.linspace(0, 1, n)
    return np.concatenate([tail * (1 - ramp) + head * ramp, body])


def engine(base: float, seconds: float, buzz: float) -> np.ndarray:
    """Firing pulses: harmonics of the base frequency with a little wobble and rumble.
    Frequencies are whole cycles per loop so the loop is seamless."""
    time = t(seconds)
    out = np.zeros_like(time)
    for k in range(1, 12):
        f = round(base * k * seconds) / seconds
        amp = (1.0 / k) ** (1.0 - buzz) * (1.0 + 0.15 * np.sin(2 * np.pi * (1 / seconds) * k * time + k))
        out += amp * np.sin(2 * np.pi * f * time + rng.uniform(0, 2 * np.pi))
    rumble = lowpass(rng.standard_normal(len(time)), 180) * 0.6
    return loopable(out + rumble, 0.1)


def horn(freqs: list[float], seconds: float) -> np.ndarray:
    time = t(seconds)
    out = sum(signal.square(2 * np.pi * f * time, duty=0.45) for f in freqs)
    out = lowpass(out, 2400)
    env = np.minimum(1, time / 0.02) * np.minimum(1, (seconds - time) / 0.06)
    return out * env


def bell() -> np.ndarray:
    """A bicycle's: two strokes on a little steel dome."""
    time = t(0.9)
    out = np.zeros_like(time)
    for start, size in ((0.0, 1.0), (0.13, 0.8)):
        on = np.clip(time - start, 0.0, None)
        ring = sum(np.sin(2 * np.pi * f * on) * a * np.exp(-on * d) for f, a, d in ((2350, 1.0, 7), (4720, 0.5, 11), (7080, 0.25, 18)))
        out += np.where(time >= start, ring * size, 0.0)
    return out


def footstep(seed: int) -> np.ndarray:
    local = np.random.default_rng(seed)
    time = t(0.12)
    thump = np.sin(2 * np.pi * local.uniform(70, 95) * time) * np.exp(-time * 45)
    scuff = bandpass(local.standard_normal(len(time)), 400, local.uniform(1800, 2600)) * np.exp(-time * 38)
    return thump * 0.8 + scuff * 0.6


def city_day(seconds: float) -> np.ndarray:
    time = t(seconds)
    n = len(time)
    rumble = lowpass(np.cumsum(rng.standard_normal(n)), 300)  # brown noise
    rumble = highpass(rumble, 30)
    rumble /= np.max(np.abs(rumble))
    hiss = bandpass(rng.standard_normal(n), 300, 3000) * 0.08
    out = rumble * 0.7 + hiss
    # Distant cars passing: noise swells.
    for _ in range(7):
        start = rng.uniform(0, seconds - 3)
        length = rng.uniform(2.0, 3.5)
        mask = (time >= start) & (time < start + length)
        phase = (time[mask] - start) / length
        swell = np.sin(np.pi * phase) ** 2
        noise = bandpass(rng.standard_normal(mask.sum()), 150, 1200)
        out[mask] += noise * swell * 0.35
    # A few birds: quick chirps that sweep up.
    for _ in range(9):
        start = rng.uniform(0.5, seconds - 1.0)
        for c in range(rng.integers(2, 5)):
            s = start + c * 0.14
            length = 0.08
            mask = (time >= s) & (time < s + length)
            local_t = time[mask] - s
            f0 = rng.uniform(2800, 3600)
            chirp = np.sin(2 * np.pi * (f0 * local_t + 9000 * local_t**2)) * np.sin(np.pi * local_t / length)
            out[mask] += chirp * 0.12
    return loopable(out, 0.5)


def city_night(seconds: float) -> np.ndarray:
    time = t(seconds)
    n = len(time)
    rumble = lowpass(np.cumsum(rng.standard_normal(n)), 200)
    rumble = highpass(rumble, 30)
    rumble /= np.max(np.abs(rumble))
    out = rumble * 0.35
    # Crickets: fast trills of a high tone, a few insects at slightly different pitches.
    for _ in range(4):
        f = rng.uniform(4200, 5200)
        rate = rng.uniform(28, 40)
        gate = (np.sin(2 * np.pi * rate * time + rng.uniform(0, 6)) > 0.3).astype(float)
        chirps = (np.sin(2 * np.pi * 0.7 * time + rng.uniform(0, 6)) > -0.2).astype(float)
        out += np.sin(2 * np.pi * f * time) * lowpass(gate * chirps, 400) * 0.18
    return loopable(out, 0.5)


def cash() -> np.ndarray:
    time = t(0.7)
    click = bandpass(rng.standard_normal(len(time)), 2000, 6000) * np.exp(-time * 60) * 0.6
    bell = np.zeros_like(time)
    for start, f in [(0.03, 1318.5), (0.12, 1975.5)]:
        local = np.clip(time - start, 0, None)
        on = (time >= start).astype(float)
        bell += on * (np.sin(2 * np.pi * f * local) + 0.4 * np.sin(2 * np.pi * f * 2.76 * local)) * np.exp(-local * 7)
    return click + bell * 0.7


def punch() -> np.ndarray:
    time = t(0.25)
    thud = lowpass(rng.standard_normal(len(time)), 900) * np.exp(-time * 38)
    body = np.sin(2 * np.pi * 95 * time) * np.exp(-time * 30) * 0.8
    return thud + body


def siren(seconds: float) -> np.ndarray:
    # A wail: the pitch sweeps 650-1300 Hz and back, twice in the loop.
    time = t(seconds)
    sweep = 975 + 325 * np.sin(2 * np.pi * (2.0 / seconds) * time - np.pi / 2)
    phase = 2 * np.pi * np.cumsum(sweep) / RATE
    tone = np.sin(phase) + 0.3 * np.sin(2 * phase)
    return tone * 0.8


def crash() -> np.ndarray:
    # A thump of the body plus crunching metal and a scatter of glass.
    time = t(0.9)
    thump = lowpass(rng.standard_normal(len(time)), 300) * np.exp(-time * 9) * 1.4
    crunch = bandpass(rng.standard_normal(len(time)), 700, 3500) * np.exp(-time * 6)
    glass = highpass(rng.standard_normal(len(time)), 4500) * np.exp(-np.clip(time - 0.05, 0, None) * 10) * (time > 0.05) * 0.5
    return thump + crunch + glass


def explosion() -> np.ndarray:
    time = t(2.6)
    boom = lowpass(rng.standard_normal(len(time)), 140) * np.exp(-time * 2.2) * 2.0
    blast = bandpass(rng.standard_normal(len(time)), 200, 2500) * np.exp(-time * 4.5)
    return boom + blast


def fire(seconds: float) -> np.ndarray:
    # Crackle over a roar, looped.
    time = t(seconds)
    roar = lowpass(rng.standard_normal(len(time)), 400) * 0.8
    pops = (rng.random(len(time)) < 0.0015).astype(float)
    crackle = highpass(np.convolve(pops, np.exp(-np.arange(400) / 40.0), mode="same") * rng.standard_normal(len(time)), 1500)
    return loopable(roar + crackle * 0.8, 0.2)


def splash() -> np.ndarray:
    # Someone going into the water: a low slap, a hiss of spray, then drops falling back.
    time = t(1.1)
    slap = lowpass(rng.standard_normal(len(time)), 260) * np.exp(-time * 16) * 1.6
    spray = bandpass(rng.standard_normal(len(time)), 900, 5200) * np.exp(-time * 5.5) * np.clip(time * 60, 0, 1)
    drops = (rng.random(len(time)) < 0.004).astype(float) * (time > 0.15) * np.exp(-time * 2.5)
    patter = highpass(np.convolve(drops, np.exp(-np.arange(200) / 25.0), mode="same") * rng.standard_normal(len(time)), 2500)
    return slap + spray + patter * 0.6


def vehicle_splash() -> np.ndarray:
    # A car going into water: the slap of the body, a wash of spray, then gurgling as it
    # fills. Has its own random stream, so nothing before or after it changes its sound.
    own = np.random.default_rng(4004)
    time = t(1.8)
    slap = lowpass(own.standard_normal(len(time)), 220) * np.exp(-time * 11) * 1.8
    spray = bandpass(own.standard_normal(len(time)), 900, 6000) * np.exp(-time * 3.2) * (1 - np.exp(-time * 60))
    bubbles = np.zeros(len(time))
    for start in np.sort(own.uniform(0.25, 1.6, 22)):
        local = np.clip(time - start, 0, None)
        pitch = own.uniform(220, 520) * (1 + local * 4)  # each bubble rises in pitch as it pops
        bubbles += (time >= start) * np.sin(2 * np.pi * pitch * local) * np.exp(-local * 45)
    return slap + spray * 0.9 + bubbles * 0.35 * np.exp(-time * 1.2)


def thud() -> np.ndarray:
    # A body hit, or hitting the ground: a dull low knock and the scuff of cloth, no ring
    # to it. Has its own random stream, like vehicle_splash.
    own = np.random.default_rng(5005)
    time = t(0.45)
    knock = np.sin(2 * np.pi * (95 * np.exp(-time * 9) + 45) * time) * np.exp(-time * 22)
    body = lowpass(own.standard_normal(len(time)), 180) * np.exp(-time * 16) * 1.5
    scuff = bandpass(own.standard_normal(len(time)), 500, 2200) * np.exp(-time * 30) * 0.25
    return knock + body + scuff


def glass_break() -> np.ndarray:
    # A side window smashed: a sharp crack, then bright shards tinkling down and thinning
    # out. Has its own random stream, like vehicle_splash.
    own = np.random.default_rng(6006)
    seconds = 0.8
    time = t(seconds)
    crack = highpass(own.standard_normal(len(time)), 1500) * np.exp(-time * 90) * 1.2
    knock = np.sin(2 * np.pi * 180 * time) * np.exp(-time * 60) * 0.4  # the elbow or tool
    shards = np.zeros(len(time))
    for start in 0.01 + np.minimum(own.exponential(0.16, 70), 0.68):  # dense first, then fewer
        local = np.clip(time - start, 0, None)
        f = own.uniform(2500, 8000)
        f2 = min(f * own.uniform(1.4, 1.9), 10000)  # a second, inharmonic partial: glass, not a bell
        ping = np.sin(2 * np.pi * f * local) + 0.5 * np.sin(2 * np.pi * f2 * local)
        shards += (time >= start) * ping * np.exp(-local * own.uniform(40, 110)) * own.uniform(0.3, 1.0) * np.exp(-start * 3)
    sizzle = highpass(own.standard_normal(len(time)), 5000) * np.exp(-time * 7) * 0.25
    tail = np.minimum(1, (seconds - time) / 0.05)
    return (crack + knock + shards * 0.5 + sizzle) * tail


def car_alarm(seconds: float) -> np.ndarray:
    # A car alarm cycling through a fast warble, rising whoops and a hi-lo two-tone, a
    # second each. Odd harmonics (a band-limited square) make it harsh. The pitch is nudged
    # so the loop holds a whole number of cycles: the last sample runs straight into the first.
    time = t(seconds)
    third = seconds / 3
    warble = 1500 + 600 * signal.sawtooth(2 * np.pi * 10 * time, 0.5)
    whoop = 900 + 1100 * ((time * 4) % 1)
    two_tone = np.where((time * 8) % 2 < 1, 1800, 1250)
    freq = np.select([time < third, time < 2 * third], [warble, whoop], two_tone)
    cycles = np.sum(freq) / RATE
    freq = freq * round(cycles) / cycles
    phase = 2 * np.pi * np.concatenate([[0], np.cumsum(freq)[:-1]]) / RATE
    # Up to the 5th harmonic: at the top pitch (2.1 kHz) that is still below 11 kHz.
    return sum(np.sin(k * phase) / k for k in (1, 3, 5))


def shutter() -> np.ndarray:
    # A metal roller shutter (a garage door) going up or down: thin slats rattling past at
    # an uneven pace over the hum of its motor, with a clank as it starts and as it stops.
    # Has its own random stream, like vehicle_splash.
    own = np.random.default_rng(7007)
    seconds = 1.6
    time = t(seconds)
    run = np.clip(time / 0.12, 0, 1) * np.clip((1.48 - time) / 0.1, 0, 1)  # moving between the clanks

    hum_f = 96 * (1 + 0.02 * np.sin(2 * np.pi * 1.3 * time))  # the motor labours a little
    hum_phase = 2 * np.pi * np.cumsum(hum_f) / RATE
    hum = lowpass(sum(np.sin(k * hum_phase) / k for k in (1, 2, 3, 4)), 500) * 0.35

    # Each slat joint passing the guide: a short tick of thin metal. The pace drifts and jitters.
    ticks = np.zeros(len(time))
    s = 0.1
    while s < 1.46:
        local = np.clip(time - s, 0, None)
        f = own.uniform(1800, 3200)
        ping = np.sin(2 * np.pi * f * local) + 0.6 * np.sin(2 * np.pi * f * own.uniform(1.5, 2.3) * local)
        ticks += (time >= s) * ping * np.exp(-local * own.uniform(90, 160)) * own.uniform(0.4, 1.0)
        s += own.uniform(0.045, 0.075) * (1 + 0.15 * np.sin(2 * np.pi * 0.9 * s))
    rattle = bandpass(own.standard_normal(len(time)), 1200, 5000)
    rattle *= 0.5 + 0.5 * lowpass(np.abs(own.standard_normal(len(time))), 25) / 0.8  # uneven chatter

    def clank(start: float, size: float) -> np.ndarray:
        local = np.clip(time - start, 0, None)
        on = time >= start
        ring = sum(np.sin(2 * np.pi * f * local) * a for f, a in [(410, 1.0), (1130, 0.6), (2370, 0.35)])
        hit = bandpass(own.standard_normal(len(time)), 300, 4000) * np.exp(-local * 70)
        return on * (ring * np.exp(-local * 18) + hit) * size

    tail = np.minimum(1, (seconds - time) / 0.03)
    return ((hum + ticks * 0.45 + rattle * 0.18) * run + clank(0.0, 0.7) + clank(1.47, 1.0)) * tail


def marimba(notes: list, gap: float, seconds: float) -> np.ndarray:
    """A few soft wooden notes, one after the other: the menus."""
    time = t(seconds)
    out = np.zeros(len(time))
    for i, note in enumerate(notes):
        local = np.clip(time - i * gap, 0, None)
        ring = np.sin(2 * np.pi * note * local) * np.exp(-local * 26) + 0.25 * np.sin(2 * np.pi * note * 3.9 * local) * np.exp(-local * 90)
        out += (time >= i * gap) * ring * np.minimum(1, local / 0.002)
    return out * np.minimum(1, (seconds - time) / 0.02)


def whistle() -> np.ndarray:
    """Two notes through the teeth: "psst, over here"."""
    time = t(0.62)
    pitch = np.where(time < 0.26, 1900 + 700 * time, 2450 - 2100 * np.clip(time - 0.3, 0, None) ** 1.4)
    tone = np.sin(2 * np.pi * np.cumsum(pitch) / RATE + 0.25 * np.sin(2 * np.pi * 6.5 * time))
    air = bandpass(np.random.default_rng(3).standard_normal(len(time)), 1600, 3400) * 0.14
    first = np.clip(time / 0.02, 0, 1) * np.clip((0.25 - time) / 0.03, 0, 1)
    second = np.clip((time - 0.29) / 0.02, 0, 1) * np.clip((0.6 - time) / 0.1, 0, 1)
    return (tone + air) * (first + second)


def tuning() -> np.ndarray:
    """A dial going past what is between two stations."""
    time = t(0.45)
    dice = np.random.default_rng(12)
    noise = bandpass(dice.standard_normal(len(time)), 700, 4200) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * time))
    squeal = np.sin(2 * np.pi * np.cumsum(900 + 1500 * np.abs(np.sin(5.0 * time))) / RATE) * 0.22
    return (noise + squeal) * np.sin(np.pi * time / 0.45) ** 0.7
def note(freq: float, start: float, seconds: float, fall: float, whole: float, over: float = 0.25) -> np.ndarray:
    """One struck note in a sound `whole` seconds long."""
    local = np.clip(t(whole) - start, 0, None)
    on = (t(whole) >= start) * (local < seconds)
    tone = np.sin(2 * np.pi * freq * local) + over * np.sin(2 * np.pi * freq * 2.01 * local)
    return on * tone * np.minimum(1, local / 0.004) * np.exp(-local * fall) * np.minimum(1, (seconds - np.minimum(local, seconds)) / 0.02)


def phone_ring() -> np.ndarray:
    """Two rising calls of a marimba, and a rest."""
    return sum(note(f, s + again, 0.4, 9, 2.4) for again in (0.0, 0.62) for f, s in [(523, 0.0), (659, 0.12), (784, 0.24), (659, 0.36)])


def message() -> np.ndarray:
    return note(880, 0.0, 0.3, 14, 0.5) + note(1319, 0.09, 0.4, 11, 0.5)


def tap() -> np.ndarray:
    return note(1500, 0.0, 0.06, 70, 0.08, 0.6)


def pick_up() -> np.ndarray:
    return note(392, 0.0, 0.12, 24, 0.3) + note(587, 0.06, 0.2, 18, 0.3)


def mission_done() -> np.ndarray:
    """Four notes up to an open chord that rings on."""
    steps = [(294, 0.0), (440, 0.16), (587, 0.32)]
    chord = [(740, 0.5), (587, 0.5), (880, 0.52)]
    return sum(note(f, s, 1.0, 5, 2.4) for f, s in steps) + sum(note(f, s, 1.9, 2.4, 2.4) * 0.8 for f, s in chord)


def camera_click() -> np.ndarray:
    own = np.random.default_rng(5)
    out = np.zeros(int(0.22 * RATE))
    for start, size in [(0.0, 1.0), (0.09, 0.7)]:
        local = np.clip(t(0.22) - start, 0, None)
        out += (t(0.22) >= start) * own.standard_normal(len(out)) * np.exp(-local * 160) * size
        out += note(2100, start, 0.03, 120, 0.22) * size * 0.5
    return out


def rotor(seconds: float) -> np.ndarray:
    # A helicopter overhead: four blades slapping the air 15 times a second, each slap a
    # low thump with a swish after it, over the whine of its turbine. Whole numbers of
    # slaps and cycles, so the loop is seamless. Has its own random stream.
    own = np.random.default_rng(8128)
    time = t(seconds)
    slaps = 15 * seconds
    phase = (time * slaps / seconds) % 1.0
    uneven = 1.0 + 0.16 * np.cos(2 * np.pi * time * 3.75)  # (one blade of the four bites harder)
    thump = np.sin(2 * np.pi * (74 * phase / 15 + 1.6 * np.exp(-phase * 9))) * np.exp(-phase * 5.5)
    swish = bandpass(own.standard_normal(len(time)), 260, 1500) * np.exp(-phase * 3.2)
    wash = lowpass(own.standard_normal(len(time)), 240)
    whine = sum(np.sin(2 * np.pi * f * time) * a for f, a in [(1180, 1.0), (1770, 0.5), (2360, 0.3)])
    out = thump * uneven + swish * 0.55 * uneven + wash * 0.5 + whine * 0.035
    return loopable(out, 2 / 15)


def propeller(seconds: float) -> np.ndarray:
    # A light aircraft: four cylinders firing 80 times a second, one a little louder than the
    # others, and the two blades of its propeller droning at half that. Whole numbers of all
    # of them, so the loop is seamless. Has its own random stream.
    own = np.random.default_rng(8131)
    time = t(seconds)
    fire = 80.0
    phase = (time * fire) % 1.0
    beat = 1.0 + 0.22 * np.cos(2 * np.pi * time * fire / 4) + 0.1 * np.cos(2 * np.pi * time * fire / 2 + 1.0)
    bang = np.exp(-phase * 6.0) * np.sin(2 * np.pi * phase * 2.4) * beat
    drone = sum(np.sin(2 * np.pi * 40 * n * time + n * 0.7) / n ** 1.15 for n in range(1, 13))
    air = bandpass(own.standard_normal(len(time)), 180, 1400) * (0.7 + 0.3 * np.cos(2 * np.pi * time * 40))
    return loopable(lowpass(bang * 0.9 + drone * 0.42 + air * 0.28, 3200), 0.1)


def stall_horn() -> np.ndarray:
    # A reed in the wing's edge: a thin, nasal note that wavers.
    time = t(1.0)
    note_of = 2 * np.pi * (620 * time + 1.2 * np.sin(2 * np.pi * 5 * time))
    return sum(np.sin(note_of * n) / n for n in (1, 2, 3, 5)) * (0.85 + 0.15 * np.sin(2 * np.pi * 10 * time))


def rush(seconds: float) -> np.ndarray:
    # The wind in your ears, falling: a roar with flutter in it.
    own = np.random.default_rng(8132)
    time = t(seconds)
    roar = lowpass(own.standard_normal(len(time)), 700) + 0.35 * bandpass(own.standard_normal(len(time)), 900, 3200)
    flutter = 1.0 + 0.3 * np.sin(2 * np.pi * 7 * time) * np.sin(2 * np.pi * 1.5 * time)
    return loopable(roar * flutter, 0.3)


def canopy() -> np.ndarray:
    # A parachute: cloth streaming out, then the crack of it filling.
    own = np.random.default_rng(8133)
    time = t(1.1)
    stream = bandpass(own.standard_normal(len(time)), 500, 3800) * np.clip(time / 0.3, 0, 1) * np.exp(-np.maximum(0.0, time - 0.42) * 9) * (0.6 + 0.4 * np.sin(2 * np.pi * 31 * time))
    after = np.maximum(0.0, time - 0.42)
    crack = lowpass(own.standard_normal(len(time)), 420) * np.exp(-after * 13) * (time > 0.42)
    return stream * 0.5 + crack * 2.6


def tyre_burst() -> np.ndarray:
    # A tyre on spikes: a bang, then the air out of it.
    own = np.random.default_rng(8129)
    time = t(0.9)
    bang = lowpass(own.standard_normal(len(time)), 1800) * np.exp(-time * 38)
    hiss = highpass(own.standard_normal(len(time)), 1900) * np.exp(-time * 4.2) * np.clip(time / 0.03, 0, 1)
    return bang * 1.6 + hiss * 0.28


def spray() -> np.ndarray:
    # A spray gun: three passes of hissing paint.
    own = np.random.default_rng(8130)
    seconds = 2.4
    time = t(seconds)
    passes = np.clip(np.sin(2 * np.pi * time * 1.25) * 3.0 + 1.6, 0, 1) * np.clip(time / 0.05, 0, 1) * np.clip((seconds - time) / 0.2, 0, 1)
    return bandpass(own.standard_normal(len(time)), 1700, 6500) * passes


def shot(seed: int, seconds: float, weight: float, snap: float, body: float, tail: float) -> np.ndarray:
    """A shot out in the street: a crack, the thump under it, and the street giving it back.
    `weight`: how low the thump is (Hz), `snap` and `body` how much of each, `tail` how long
    the street goes on (s). Has its own random stream, like vehicle_splash."""
    own = np.random.default_rng(seed)
    time = t(seconds)
    crack = highpass(own.standard_normal(len(time)), 1800) * np.exp(-time * 95) * snap
    blast = bandpass(own.standard_normal(len(time)), 160, 2600) * np.exp(-time * 34) * body
    thump = np.sin(2 * np.pi * (weight * time + 3.2 * (1 - np.exp(-time * 26)))) * np.exp(-time * 21) * 1.1
    walls = np.zeros(len(time))
    for start in own.uniform(0.03, tail * 0.7, 9):
        local = np.clip(time - start, 0, None)
        walls += (time >= start) * np.exp(-local * 30) * np.exp(-start * 9) * own.uniform(0.3, 1.0)
    echo = bandpass(own.standard_normal(len(time)), 220, 1700) * (walls * 0.45 + np.exp(-time * 3.2 / tail) * 0.10)
    out = np.tanh((crack + blast + thump + echo) * 1.6)
    return out * np.minimum(1, (seconds - time) / 0.08)


def click(seed: int, seconds: float, knocks: list[tuple[float, float, float]]) -> np.ndarray:
    """Small metal parts: knocks of (when, pitch, how hard)."""
    own = np.random.default_rng(seed)
    time = t(seconds)
    out = np.zeros(len(time))
    for start, pitch, size in knocks:
        local = np.clip(time - start, 0, None)
        ring = np.sin(2 * np.pi * pitch * local) + 0.5 * np.sin(2 * np.pi * pitch * 2.31 * local)
        tick = highpass(own.standard_normal(len(time)), 1600) * np.exp(-local * 260)
        out += (time >= start) * (ring * np.exp(-local * 120) * 0.6 + tick) * size
    return out


def swing() -> np.ndarray:
    # A bat through the air: a breath of noise that rises and falls.
    own = np.random.default_rng(8104)
    time = t(0.28)
    return bandpass(own.standard_normal(len(time)), 350, 1900) * np.sin(np.pi * time / 0.28) ** 3


def struck(seed: int, seconds: float, partials: list[tuple[float, float, float]], knock: float, low: float) -> np.ndarray:
    """Something hard hit by something small: partials (frequency, how loud, how fast it is
    gone) over the knock itself, a burst of noise under `low` hertz."""
    dice = np.random.default_rng(seed)
    time = t(seconds)
    out = sum(a * np.sin(2 * np.pi * f * time) * np.exp(-time * fall) for f, a, fall in partials)
    out = out + knock * lowpass(dice.standard_normal(len(time)), low) * np.exp(-time * 90) * 3
    return out * np.minimum(1, time / 0.001)


def swish() -> np.ndarray:
    """A ball through a net."""
    dice = np.random.default_rng(8202)
    time = t(0.38)
    return bandpass(dice.standard_normal(len(time)), 1800, 6500) * np.sin(np.pi * np.minimum(1, time / 0.34)) ** 2 * np.exp(-time * 4)


def reel(seconds: float) -> np.ndarray:
    """A fishing reel's ratchet, a loop."""
    dice = np.random.default_rng(8203)
    out = np.zeros(int(seconds * RATE))
    tick = struck(8204, 0.03, [(2900, 0.6, 160), (4300, 0.3, 220)], 0.6, 5000)
    for k in range(int(seconds * 22)):
        start = int(k / 22 * RATE)
        out[start:start + len(tick)] += (tick * dice.uniform(0.75, 1.0))[: len(out) - start]
    return out


def glint(seconds: float) -> np.ndarray:
    """Something small that wants to be found: a few high notes that come and go, a loop."""
    time = t(seconds)
    out = np.zeros_like(time)
    for k, freq in enumerate([1319, 1760, 2093]):
        f = round(freq * seconds) / seconds
        out += np.sin(2 * np.pi * f * time) * np.sin(np.pi * ((time / seconds + k / 3) % 1.0)) ** 6 * (0.9 - 0.2 * k)
    return out


def save_games() -> None:
    """The races, the pastimes, the range and the things to find (core/races.gd and others)."""
    save("game_count", note(659, 0.0, 0.3, 14, 0.3), 0.5)
    save("game_go", note(1047, 0.0, 0.7, 6, 0.7), 0.55)
    save("game_gate", marimba([880, 1319], 0.07, 0.4), 0.45)
    save("dart", struck(8205, 0.22, [(210, 0.8, 40), (480, 0.4, 60)], 1.0, 1800), 0.6)
    save("ball_bounce", struck(8206, 0.3, [(96, 1.0, 22), (190, 0.5, 34)], 0.6, 900), 0.7)
    save("rim", struck(8207, 0.7, [(412, 0.7, 9), (905, 0.5, 11), (1630, 0.3, 14)], 0.4, 3000), 0.55)
    save("swish", swish(), 0.45)
    save("reel", reel(1.0), 0.4)
    save("plate", struck(8208, 0.9, [(1240, 0.9, 6), (2790, 0.5, 8), (4310, 0.3, 11)], 0.3, 4000), 0.5)
    save("club", struck(8209, 0.18, [(1450, 0.7, 60), (2600, 0.4, 80)], 1.0, 3500), 0.65)
    save("glint", glint(3.0), 0.35)


def at_sea() -> None:
    """Boats and what is under them. Dice of their own: what is made before stays as it is."""
    dice = np.random.default_rng(4207)

    def hiss(seconds: float) -> np.ndarray:
        return dice.standard_normal(int(seconds * RATE))

    def motor(base: float, seconds: float, soft: float, grit: float, note: float) -> np.ndarray:
        """Firing pulses through a wet exhaust: harmonics that fall off with `soft`, water
        burbling over them, and a mechanical whine at `note` times the base."""
        time = t(seconds)
        out = np.zeros_like(time)
        for k in range(1, 15):
            f = round(base * k * seconds) / seconds
            uneven = 1.0 + 0.35 * np.sin(2 * np.pi * round(base * seconds / 4) / seconds * time + k * 1.7)
            out += uneven * np.sin(2 * np.pi * f * time + dice.uniform(0, 6.28)) / k**soft
        out += 0.12 * np.sin(2 * np.pi * round(base * note * seconds) / seconds * time)
        burble = bandpass(hiss(seconds), 140, 900) * (0.6 + 0.4 * np.sin(2 * np.pi * round(base * seconds / 2) / seconds * time))
        return loopable(out / np.max(np.abs(out)) + grit * burble / np.max(np.abs(burble)), 0.12)

    save("engine_outboard", motor(46, 2.0, 0.75, 0.35, 11.3), 0.6)
    save("engine_marine", motor(38, 2.0, 0.95, 0.5, 7.6), 0.65)
    save("engine_diesel", motor(17, 2.4, 0.55, 0.3, 9.0), 0.65)
    save("engine_jet_ski", motor(62, 1.6, 0.6, 0.6, 9.7), 0.55)

    # Electric thrusters: a hum with a little gear in it.
    time = t(2.0)
    hum = sum(np.sin(2 * np.pi * f * time) * a for f, a in [(110, 1.0), (220, 0.5), (331, 0.35), (662, 0.18), (1324, 0.06)])
    save("engine_electric", loopable(hum + 0.5 * lowpass(hiss(2.0), 500), 0.2), 0.4)

    # Water along a hull: hiss with a slow lap in it.
    time = t(4.0)
    lap = 0.55 + 0.45 * np.sin(2 * np.pi * 0.75 * time) * np.sin(2 * np.pi * 0.25 * time + 0.6)
    save("hull_rush", loopable(bandpass(hiss(4.0), 260, 2600) * lap + 0.6 * lowpass(hiss(4.0), 260), 0.5), 0.5)

    # The hull comes down on a wave: a hollow thump and the water it throws.
    for n, tone in [(1, 86), (2, 64)]:
        time = t(0.8)
        thump = np.sin(2 * np.pi * (tone * time + 14 * np.exp(-time * 18))) * np.exp(-time * 13)
        save(f"wave_slap_{n}", thump + 0.7 * bandpass(hiss(0.8), 500, 4200) * np.minimum(1, time / 0.03) * np.exp(-time * 6), 0.8)

    # Sand and stones under the keel.
    time = t(1.1)
    grains = np.repeat(dice.random(len(time) // 90 + 1), 90)[: len(time)] ** 3
    save("hull_scrape", bandpass(hiss(1.1), 180, 1700) * (0.25 + grains) * np.minimum(1, time / 0.02) * np.exp(-time * 2.6), 0.75)

    # A pressed hull: a groan of steel that slides, and a knock at the end.
    for n, (tone, seconds, slide) in enumerate([(92, 1.7, 0.72), (131, 1.2, 1.25), (74, 2.1, 0.85)], 1):
        time = t(seconds)
        phase = 2 * np.pi * np.cumsum(tone * slide ** (time / seconds) * (1 + 0.03 * lowpass(hiss(seconds), 14) * 20)) / RATE
        groan = signal.sawtooth(phase) * (0.4 + 0.6 * np.abs(np.sin(phase * 0.031)))
        rung = sum(bandpass(groan, f * 0.93, f * 1.07) * a for f, a in [(tone * 3.1, 1.0), (tone * 5.3, 0.8), (tone * 8.9, 0.4)])
        envelope = np.sin(np.pi * np.minimum(1, time / seconds)) ** 0.7
        knock = np.sin(2 * np.pi * 58 * time) * np.where(time > seconds * 0.82, np.exp(-(time - seconds * 0.82) * 22), 0)
        save(f"hull_creak_{n}", rung / np.max(np.abs(rung)) * envelope + 0.8 * knock, 0.75)

    def bubbles(seconds: float, count: int, low: float, high: float) -> np.ndarray:
        out = np.zeros(int(seconds * RATE))
        for _ in range(count):
            length = dice.uniform(0.02, 0.09)
            one = t(length)
            tone = dice.uniform(low, high)
            blip = np.sin(2 * np.pi * (tone * one + tone * 2.5 * one**2)) * np.sin(np.pi * one / length) * dice.uniform(0.3, 1.0)
            at = dice.integers(0, len(out) - len(blip))
            out[at : at + len(blip)] += blip
        return out

    # Air out of the tanks, a breath let go, and a ship filling up.
    save("ballast", loopable(bubbles(2.5, 150, 160, 700) + 0.5 * bandpass(hiss(2.5), 300, 1500), 0.4), 0.5)
    save("bubbles", bubbles(0.9, 26, 280, 1100) * np.exp(-t(0.9) * 1.8), 0.45)
    time = t(3.4)
    save("boat_goes_down", bubbles(3.4, 170, 70, 420) * np.exp(-time * 0.7) + 0.5 * lowpass(hiss(3.4), 300) * np.exp(-time * 1.3), 0.85)

    # A ship's horn: two low reeds.
    time = t(1.5)
    reeds = sum(signal.sawtooth(2 * np.pi * f * time, 0.35) for f in [116.5, 155.6, 117.4])
    save("horn_ship", lowpass(reeds, 900) * np.minimum(1, time / 0.08) * np.minimum(1, (1.5 - time) / 0.25), 0.7)


def weather() -> None:
    """Rain, wind and thunder (core/in_the_air.gd). Dice of their own, too."""
    dice = np.random.default_rng(3535)

    def hiss(seconds: float) -> np.ndarray:
        return dice.standard_normal(int(seconds * RATE))

    # Rain in a street: the wash of it, and single drops on whatever stands near.
    seconds = 6.0
    wash = bandpass(hiss(seconds), 700, 7000) + 0.7 * bandpass(hiss(seconds), 180, 900)
    drops = np.zeros(int(seconds * RATE))
    for _ in range(900):
        length = dice.uniform(0.004, 0.014)
        one = t(length)
        tone = dice.uniform(900, 4200)
        tap_ = np.sin(2 * np.pi * tone * one) * np.exp(-one / length * 4) * dice.uniform(0.2, 1.0) ** 2
        at = dice.integers(0, len(drops) - len(tap_))
        drops[at : at + len(tap_)] += tap_
    save("rain", loopable(wash / np.max(np.abs(wash)) + 0.55 * drops / np.max(np.abs(drops)), 0.6), 0.45)

    # Wind: air that rises and falls, and a thin whistle in the wires when it does.
    seconds = 9.0
    time = t(seconds)
    slow = 0.6 + 0.25 * np.sin(2 * np.pi * time / 4.5) + 0.15 * np.sin(2 * np.pi * time / 3.0 + 1.0)
    wires = bandpass(hiss(seconds), 560, 640, 3) * slow**4 * 2.2 + bandpass(hiss(seconds), 830, 900, 3) * slow**6 * 1.6
    save("wind", loopable(lowpass(hiss(seconds), 420) * slow * 2.4 + bandpass(hiss(seconds), 400, 1400) * slow**2 * 0.5 + 0.5 * wires, 0.8), 0.55)

    # Thunder: near, a crack and what rolls on after it; far off, only the roll.
    for n, (seconds, crack) in enumerate([(4.2, 1.0), (5.0, 0.0)], 1):
        time = t(seconds)
        rolls = np.zeros_like(time)
        for _ in range(9):
            begins = dice.uniform(0.0, seconds * 0.55)
            rolls += np.where(time > begins, np.exp(-(time - begins) * dice.uniform(1.4, 3.2)) * np.minimum(1, (time - begins) / 0.09), 0) * dice.uniform(0.35, 1.0)
        out = lowpass(hiss(seconds), 130) * 3.0 * rolls + lowpass(hiss(seconds), 60) * 4.0 * rolls
        out += crack * bandpass(hiss(seconds), 300, 4500) * np.exp(-time * 9) * (0.4 + 0.6 * (np.sin(time * 71) > 0))
        save(f"thunder_{n}", out * np.minimum(1, (seconds - time) / 0.8) * np.minimum(1, time / (0.004 if crack else 0.3)), 0.9 if crack else 0.7)


if __name__ == "__main__":
    save("engine_car", engine(42, 2.0, 0.2), 0.7)
    save("engine_scooter", engine(88, 1.0, 0.6), 0.6)
    save("horn_car", horn([415, 523], 0.55))
    save("horn_scooter", horn([660], 0.3), 0.6)
    save("bell", bell(), 0.5)
    for i in range(3):
        save(f"footstep_{i + 1}", footstep(i), 0.6)
    save("ambience_day", city_day(16.0), 0.5)
    save("ambience_night", city_night(12.0), 0.45)
    save("cash", cash(), 0.7)
    save("punch", punch(), 0.8)
    save("siren", siren(4.0), 0.5)
    save("crash", crash(), 0.85)
    save("explosion", explosion(), 0.95)
    save("fire", fire(3.0), 0.5)
    save("splash", splash(), 0.8)
    save("vehicle_splash", vehicle_splash(), 0.85)
    save("thud", thud(), 0.85)
    save("glass_break", glass_break(), 0.8)
    save("car_alarm", car_alarm(3.0), 0.6)
    save("shutter", shutter(), 0.75)
    animal_sounds.save_all(save)
    save("menu_move", marimba([523], 0.0, 0.14), 0.35)
    save("menu_pick", marimba([523, 784], 0.06, 0.26), 0.5)
    save("whistle", whistle(), 0.6)
    save("tuning", tuning(), 0.45)
    save("phone_ring", phone_ring(), 0.55)
    save("message", message(), 0.5)
    save("tap", tap(), 0.4)
    save("pick_up", pick_up(), 0.5)
    save("mission_done", mission_done(), 0.6)
    save("camera_click", camera_click(), 0.5)
    save("rotor", rotor(2.0), 0.7)
    save("propeller", propeller(2.0), 0.7)
    save("stall_horn", stall_horn(), 0.35)
    save("rush", rush(2.4), 0.5)
    save("canopy", canopy(), 0.7)
    save("tyre_burst", tyre_burst(), 0.8)
    save("spray", spray(), 0.4)
    save("shot_light", shot(8001, 0.55, 150, 1.0, 0.9, 0.35), 0.85)
    save("shot_heavy", shot(8002, 0.7, 92, 0.9, 1.3, 0.5), 0.9)
    save("shot_shell", shot(8003, 0.75, 70, 0.7, 1.7, 0.55), 0.92)
    save("shot_rifle", shot(8004, 0.75, 115, 1.5, 1.2, 0.6), 0.9)
    save("gun_empty", click(8101, 0.09, [(0.0, 2300, 1.0)]), 0.45)
    save("gun_reload", click(8102, 0.62, [(0.0, 1500, 0.6), (0.05, 900, 0.5), (0.36, 1250, 0.9), (0.54, 2100, 0.8), (0.575, 1700, 1.0)]), 0.55)
    save("swing", swing(), 0.5)
    save_games()
    at_sea()
    weather()
