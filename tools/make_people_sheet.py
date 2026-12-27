#!/usr/bin/env python3
"""Draws what the skin, the hair and the clothes of people have by way of relief, and packs it
into content/base/people.sheet (core/people_sheet.gd reads it, core/person.gdshader shows it).

Eight pictures of 256 x 512, each a height field of our own made of strokes, no photograph:

    0 face    a face and a neck, one half: across is how far round it from the middle, 0 to 0.18 m,
              up is 1.40 to 1.80 m on a body standing still
    1 trunk   how a top falls: once round the body from the front, 0.84 to 1.50 m up
    2 sleeve  once round an arm from the front, 0.88 to 1.42 m
    3 leg     once round a trouser leg from the front, 0.04 to 0.94 m
    4 drape   what hangs free (a skirt, a headscarf); goes on in both directions
    5 strands combed hair, 0.08 m across and 0.16 m along it; goes on in both directions
    6 curls   0.16 m by 0.32 m; goes on in both directions
    7 stuff   four weaves, a quarter each: twill, knit, linen, leather; each goes on by itself

Red and green are how steep it is across and up (0.5 is level, 0 and 1 are STEEP), blue how light
it is there (0.5: as the colour is), alpha by picture: how red the skin is (0.5: as it is), how
light a strand of hair is, and nothing in the others.

    python3 tools/make_people_sheet.py [--show DIR]      (needs Pillow and numpy)
"""
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image

W, H = 256, 512
STEEP = 0.8
OUT = Path(__file__).resolve().parent.parent / "content/base/people.sheet"


def blurred(a, sx, sy, wrap_x=False, wrap_y=False):
    """Gaussian blur, sigmas in pixels."""
    for axis, (s, wrap) in enumerate([(sy, wrap_y), (sx, wrap_x)]):
        if s <= 0.05:
            continue
        r = int(s * 3.5) + 1
        k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
        k /= k.sum()
        pad = [(0, 0), (0, 0)]
        pad[axis] = (r, r)
        b = np.pad(a, pad, mode="wrap" if wrap else "edge")
        a = np.apply_along_axis(lambda v: np.convolve(v, k, mode="valid"), axis, b)
    return a


class Field:
    """A height field (m) over `size` (m), its rows from the top down."""

    def __init__(self, size, low, wrap_x=False, wrap_y=False):
        self.size, self.low, self.wrap = size, low, (wrap_x, wrap_y)
        self.x = (np.arange(W) + 0.5) / W * size[0]
        self.y = low + (1.0 - (np.arange(H) + 0.5) / H) * size[1]
        self.X, self.Y = np.meshgrid(self.x, self.y)
        self.h = np.zeros((H, W))
        self.light = np.ones((H, W))
        self.extra = np.full((H, W), 0.5)

    def off(self, x, y):
        dx, dy = self.X - x, self.Y - y
        if self.wrap[0]:
            dx = (dx + self.size[0] / 2) % self.size[0] - self.size[0] / 2
        if self.wrap[1]:
            dy = (dy + self.size[1] / 2) % self.size[1] - self.size[1] / 2
        return dx, dy

    def blob(self, x, y, sx, sy, turn=0.0):
        dx, dy = self.off(x, y)
        c, s = np.cos(turn), np.sin(turn)
        return np.exp(-(((dx * c + dy * s) / sx) ** 2 + ((-dx * s + dy * c) / sy) ** 2))

    def stroke(self, points, wide, ends=0.35, sharp=2.0):
        """1 on a line through `points`, less towards its ends, 0 some way off."""
        best = np.full((H, W), 1e9)
        where = np.zeros((H, W))
        p = np.array(points, float)
        steps = np.linalg.norm(np.diff(p, axis=0), axis=1)
        total, gone = steps.sum(), 0.0
        for a, b, long in zip(p[:-1], p[1:], steps):
            dx, dy = self.off(a[0], a[1])
            d = b - a
            t = np.clip((dx * d[0] + dy * d[1]) / max(long * long, 1e-12), 0, 1)
            ex, ey = dx - d[0] * t, dy - d[1] * t
            far = np.hypot(ex, ey)
            on = (gone + t * long) / total
            near = far < best
            best, where = np.where(near, far, best), np.where(near, on, where)
            gone += long
        taper = np.clip(np.minimum(where, 1 - where) / max(ends, 1e-3), 0, 1)
        taper = np.sqrt(taper) if ends > 0 else 1.0
        return np.exp(-(best / (wide * (0.45 + 0.55 * taper))) ** sharp) * taper

    def packed(self, hollows=0.0, reach=0.006, mirrored=False, darkest=0.45):
        px, py = self.size[0] / W, self.size[1] / H
        h = self.h
        if self.wrap[0]:
            gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * px)
        else:
            gx = np.gradient(h, px, axis=1)
            if mirrored:
                gx[:, 0] = 0.0  # (the other half of the face goes on from there)
        if self.wrap[1]:
            gy = -(np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * py)
        else:
            gy = -np.gradient(h, py, axis=0)
        light = self.light
        if hollows:
            # What lies lower than all about it is darker, what stands out a little lighter.
            low = h - blurred(h, reach / px, reach / py, *self.wrap)
            light = light * (1.0 + np.clip(low * hollows, -darkest, 0.16))
        out = np.stack([0.5 + 0.5 * gx / STEEP, 0.5 + 0.5 * gy / STEEP, light * 0.5, self.extra], -1)
        return (np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)


def noise(rng, sx, sy, wrap=(True, True)):
    """Uneven, 0 on average, about 1 at the most; sigmas in pixels."""
    a = blurred(rng.standard_normal((H, W)), sx, sy, True, True)
    return a / (np.abs(a).max() + 1e-9)


# --- The face -------------------------------------------------------------------------------------

def face():
    f = Field((0.18, 0.40), 1.40)
    rng = np.random.default_rng(3)
    mm = 0.001
    X, Y = f.X, f.Y
    # The brow over the eye, the lid's fold, the ball under it and the rim of the socket.
    f.h += 1.7 * mm * f.stroke([(0.010, 1.6625), (0.024, 1.6675), (0.044, 1.6655), (0.054, 1.6590)], 0.0068, 0.3)
    f.h -= 1.5 * mm * f.stroke([(0.0165, 1.6480), (0.0205, 1.6540), (0.031, 1.6572), (0.043, 1.6545), (0.050, 1.6480)], 0.0030, 0.25)
    f.h -= 2.2 * mm * f.blob(0.0150, 1.6500, 0.0062, 0.0085)
    f.h += 1.0 * mm * f.blob(0.0320, 1.6440, 0.0125, 0.0078)
    f.h -= 0.9 * mm * f.stroke([(0.0185, 1.6360), (0.027, 1.6318), (0.038, 1.6322), (0.047, 1.6370)], 0.0026, 0.4)
    f.h += 0.6 * mm * f.stroke([(0.020, 1.6325), (0.029, 1.6280), (0.040, 1.6290)], 0.0032, 0.4)
    # The nose: its back, the ball, the wing and the groove round that, the hole.
    f.h += 0.9 * mm * f.stroke([(0.0, 1.655), (0.0, 1.612)], 0.0050, 0.2)
    f.h += 0.9 * mm * f.blob(0.0035, 1.6070, 0.0062, 0.0058)
    f.h += 1.3 * mm * f.blob(0.0125, 1.6030, 0.0042, 0.0050)
    f.h -= 1.9 * mm * f.stroke([(0.0120, 1.6120), (0.0172, 1.6085), (0.0186, 1.6020), (0.0160, 1.5970)], 0.0019, 0.3)
    f.h -= 1.2 * mm * f.blob(0.0085, 1.6100, 0.0030, 0.0042)
    f.h -= 1.8 * mm * f.blob(0.0070, 1.5985, 0.0036, 0.0020)
    # Down from the nose, the two lips, the corner, the hollow over the chin and the chin.
    f.h -= 0.9 * mm * f.stroke([(0.0, 1.5965), (0.0, 1.5868)], 0.0026, 0.15)
    f.h += 0.7 * mm * f.stroke([(0.0046, 1.5960), (0.0052, 1.5862)], 0.0022, 0.2)
    f.h += 1.5 * mm * f.stroke([(0.0, 1.5822), (0.0055, 1.5838), (0.0150, 1.5806), (0.0215, 1.5788)], 0.0026, 0.45)
    f.h += 2.0 * mm * f.stroke([(0.0, 1.5738), (0.0090, 1.5742), (0.0185, 1.5770)], 0.0032, 0.5)
    f.h -= 1.6 * mm * f.stroke([(0.0, 1.5786), (0.012, 1.5787), (0.0225, 1.5783)], 0.0011, 0.12)
    f.h -= 1.6 * mm * f.blob(0.0248, 1.5775, 0.0036, 0.0042)
    f.h -= 2.0 * mm * f.stroke([(0.0, 1.5648), (0.0115, 1.5660), (0.0185, 1.5700)], 0.0034, 0.45)
    f.h += 1.8 * mm * f.blob(0.0, 1.5475, 0.0155, 0.0100)
    # Beside the mouth, the cheekbone and what is hollow under it, the edge of the jaw.
    sharp, f.h = f.h, np.zeros((H, W))
    f.h -= 1.0 * mm * f.stroke([(0.0205, 1.6040), (0.0265, 1.5960), (0.0315, 1.5850)], 0.0030, 0.35)
    f.h += 0.9 * mm * f.blob(0.0330, 1.6010, 0.0085, 0.0120, 0.5)
    f.h += 2.4 * mm * f.stroke([(0.038, 1.6190), (0.055, 1.6270), (0.082, 1.6330)], 0.0095, 0.4)
    f.h -= 2.0 * mm * f.stroke([(0.044, 1.5960), (0.062, 1.6040), (0.090, 1.6130)], 0.0120, 0.4)
    f.h += 2.2 * mm * f.stroke([(0.020, 1.5330), (0.046, 1.5400), (0.075, 1.5530), (0.115, 1.5800)], 0.0078, 0.25)
    f.h -= 1.5 * mm * f.blob(0.075, 1.668, 0.016, 0.020)
    f.h = sharp + blurred(f.h, 5.0, 5.0)
    # The neck: the two cords from behind the ears to the notch, the throat between them.
    sharp, f.h = f.h, np.zeros((H, W))
    f.h += 4.6 * mm * f.stroke([(0.128, 1.560), (0.104, 1.520), (0.066, 1.462), (0.026, 1.415)], 0.0105, 0.15)
    f.h -= 2.4 * mm * f.stroke([(0.104, 1.560), (0.080, 1.520), (0.044, 1.462), (0.012, 1.425)], 0.0095, 0.15)
    f.h -= 2.2 * mm * f.stroke([(0.150, 1.540), (0.122, 1.490), (0.092, 1.440)], 0.0110, 0.2)
    f.h -= 3.0 * mm * f.blob(0.006, 1.422, 0.013, 0.011)
    f.h = sharp + blurred(f.h, 4.5, 4.5)
    for y, high in ((1.497, 0.55), (1.476, 0.45)):
        f.h -= high * mm * f.stroke([(0.0, y - 0.004), (0.04, y), (0.08, y + 0.007)], 0.0016, 0.5)
    fine = noise(rng, 0.9, 0.9) * 0.10 + noise(rng, 2.2, 2.2) * 0.12
    f.h += fine * mm * (0.45 + 0.55 * f.blob(0.02, 1.60, 0.05, 0.05))
    f.h = blurred(f.h, 0.8, 0.8)

    # Where little light gets.
    dark = np.zeros((H, W))
    for much, shape in (
            (0.40, f.blob(0.0165, 1.6480, 0.0085, 0.0085)), (0.20, f.blob(0.030, 1.6540, 0.0210, 0.0070)), (0.12, f.blob(0.032, 1.6360, 0.0180, 0.0050)),
            (0.62, f.blob(0.0070, 1.5982, 0.0040, 0.0020)), (0.40, f.stroke([(0.0165, 1.6090), (0.0186, 1.6025), (0.0158, 1.5968)], 0.0020, 0.3)),
            (0.20, f.blob(0.0, 1.5940, 0.0120, 0.0040)), (0.24, f.blob(0.0, 1.5650, 0.0160, 0.0042)), (0.28, f.blob(0.0248, 1.5775, 0.0040, 0.0040)),
            (0.12, f.blob(0.066, 1.598, 0.026, 0.022)), (0.10, f.blob(0.080, 1.672, 0.022, 0.024)),
            (0.12, f.stroke([(0.0205, 1.6040), (0.0265, 1.5960), (0.0315, 1.5850)], 0.0034, 0.35))):
        dark = 1 - (1 - dark) * (1 - much * shape)
    under = 1 / (1 + np.exp((Y - (1.5270 + 0.34 * np.maximum(0, X - 0.030))) / 0.0050))
    under *= 1 - 0.45 * np.clip((1.52 - Y) / 0.10, 0, 1)
    f.light = (1 - 0.85 * dark) * (1 - 0.24 * under)
    f.light *= 1 + 0.02 * f.blob(0.0, 1.700, 0.040, 0.022) + 0.09 * f.blob(0.0, 1.628, 0.0042, 0.024) + 0.08 * f.blob(0.050, 1.6260, 0.016, 0.010) + 0.06 * f.blob(0.0, 1.5475, 0.012, 0.008)
    f.light *= 1 + 0.035 * noise(rng, 5, 5) + 0.02 * noise(rng, 1.2, 1.2)
    # Blood under the skin: the cheeks, the nose, the rims of the eyes, the chin; less over bone.
    red = 0.44 * f.blob(0.047, 1.6080, 0.0210, 0.0170) + 0.50 * f.blob(0.004, 1.6050, 0.0130, 0.0100) + 0.16 * f.blob(0.0, 1.5480, 0.016, 0.010)
    red += 0.24 * f.blob(0.031, 1.6370, 0.018, 0.006) + 0.20 * f.blob(0.0165, 1.6470, 0.008, 0.008) + 0.10 * f.blob(0.06, 1.46, 0.05, 0.03) - 0.16 * f.blob(0.02, 1.70, 0.05, 0.022)
    red += 0.10 * noise(rng, 7, 7)
    # Whoever has it keeps the colour they were given: over a face as a whole it is neither redder
    # nor darker. (tests/parts/people.gd holds that.)
    whole = (X < 0.090) & (Y > 1.540) & (Y < 1.712)
    f.extra = 0.5 + 0.5 * (red - red[whole].mean())
    f.light /= (f.packed(hollows=60, reach=0.004, mirrored=True)[..., 2][whole] / 127.5).mean()
    return f, f.packed(hollows=60, reach=0.004, mirrored=True)


# --- Cloth ----------------------------------------------------------------------------------------

class Flow:
    """Which way folds run in each place: the sum of what pulls there, a fold having no head."""

    def __init__(self, f):
        self.f = f
        self.c = np.zeros((H, W))
        self.s = np.zeros((H, W))

    def add(self, angle, much):
        self.c += np.cos(2 * angle) * much
        self.s += np.sin(2 * angle) * much

    def from_point(self, x, y, reach, much):
        """Straight away from where it is held."""
        dx, dy = self.f.off(x, y)
        self.add(np.arctan2(dy, dx), much * np.exp(-(np.hypot(dx, dy) / reach) ** 2))

    def angle(self):
        return 0.5 * np.arctan2(self.s, self.c)


def sampled(a, x, y, wrap):
    """Between the pixels of a picture; past its edge what is at the edge, or at the other one."""
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    u, v = x - i, y - j
    fit = [(lambda k, many=n, w=w: k % many if w else np.clip(k, 0, many - 1)) for n, w in ((W, wrap[0]), (H, wrap[1]))]
    i0, i1, j0, j1 = fit[0](i), fit[0](i + 1), fit[1](j), fit[1](j + 1)
    return (a[j0, i0] * (1 - u) + a[j0, i1] * u) * (1 - v) + (a[j1, i0] * (1 - u) + a[j1, i1] * u) * v


def drawn_along(f, angle, seed, wide, long):
    """Uneven, in streaks of about `long` (m) the way `angle` goes and `wide` apart; 1 is usual."""
    rng = np.random.default_rng(seed)
    px, py = f.size[0] / W, f.size[1] / H
    grain = blurred(rng.standard_normal((H, W)), wide * 0.22 / px, wide * 0.22 / py, True, True)
    sx, sy = np.meshgrid(np.arange(W, dtype=float), np.arange(H, dtype=float))
    total = grain.copy()
    step = min(px, py) * 1.6
    many = int(long * 0.5 / step)
    for way in (-1, 1):
        x, y = sx.copy(), sy.copy()
        c, s = np.cos(angle) * way, np.sin(angle) * way
        for k in range(many):
            x += c * step / px
            y -= s * step / py
            a = sampled(angle, x, y, f.wrap)
            nc, ns = np.cos(a), np.sin(a)
            same = np.where(nc * c + ns * s < 0, -1, 1)
            c, s = nc * same, ns * same
            total += sampled(grain, x, y, f.wrap) * (0.5 + 0.5 * np.cos(np.pi * k / many))
    out = total - blurred(total, wide * 0.8 / px, wide * 0.8 / py, *f.wrap)
    return out / out.std()


def creased(n, sharp=0.55):
    """Folds have narrow backs, and wide hollows between them."""
    back = 0.8 - np.sqrt(n * n + 0.05)
    return sharp * back + (1 - sharp) * 0.6 * n


def step_up(a, low, high):
    t = np.clip((a - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def trunk():
    """Cloth is calm but where something pulls at it: from the armpits and the shoulders, over the
    waist and at a button; from there to the hem it hangs. So these are drawn one by one."""
    f = Field((1.0, 0.66), 0.84, wrap_x=True)
    rng = np.random.default_rng(11)
    mm = 0.001
    X, Y = f.X, f.Y

    def pull(points, wide, high):
        """A fold: its narrow back, and the hollow that goes along under it."""
        p = [np.array(q, float) for q in points]
        along = p[-1] - p[0]
        down = np.array([along[1], -along[0]]) / max(np.hypot(*along), 1e-9)
        down = down if down[1] < 0 else -down
        f.h += high * mm * f.stroke(points, wide, 0.55)
        f.h -= 0.75 * high * mm * f.stroke([tuple(q + down * wide * 1.5) for q in p], wide * 1.2, 0.55)

    def curved(a, b, sag):
        a, b = np.array(a, float), np.array(b, float)
        across = np.array([-(b - a)[1], (b - a)[0]])
        return [tuple(a + (b - a) * t + across * sag * np.sin(np.pi * t)) for t in np.linspace(0, 1, 7)]

    for side, to in ((0.25, -1), (0.75, 1)):  # (its own side; `to` the front middle, the other way to the back)
        for way in (1, -1):
            to_middle = to * way
            back = 1.25 if way < 0 else 1.0
            # Out of the armpit: up towards the collarbone, across, and longest down to the waist;
            # nobody stands so straight that it is the same on both sides.
            for aside, down, wide, high, sag in ((0.100, 0.022, 0.0080, 1.3, 0.10), (0.135, -0.040, 0.0095, 1.8, 0.09), (0.140, -0.120, 0.0105, 2.1, 0.07), (0.070, -0.215, 0.0100, 1.9, -0.06)):
                k = rng.uniform(0.70, 1.30, 5)
                start = (side + to_middle * 0.024 * k[4], 1.372 + 0.045 * (k[3] - 1))
                pull(curved(start, (side + to_middle * aside * k[0], start[1] + down * k[1] + 0.030 * (k[2] - 1)), sag * k[4] * to_middle), wide * k[3], high * back * rng.uniform(0.45, 1.25))
            # From the top of the shoulder a long faint one.
            k = rng.uniform(0.8, 1.2, 3)
            pull(curved((side + to_middle * 0.105 * k[2], 1.462), (side + to_middle * 0.150 * k[0], 1.300 - 0.10 * (k[1] - 0.8)), 0.06 * to_middle), 0.0130, 0.9 * back * k[1])
        # The waist: it is pushed together at the side, aslant, and gone before the middle.
        lean = rng.choice((-1, 1))
        for y, long, much, high in ((1.150, 0.150, 0.030, 1.5), (1.112, 0.215, 0.040, 2.5), (1.078, 0.190, 0.026, 2.2), (1.046, 0.130, 0.018, 1.5)):
            k = rng.uniform(0.7, 1.3, 4)
            x0 = side + 0.045 * (k[0] - 1) * 3 - long * k[1] / 2
            pull(curved((x0, y - lean * much * k[2] / 2), (x0 + long * k[1], y + lean * much * k[2] / 2), -0.05 * k[3]), 0.0095 * k[0], high * k[3])
    # At the buttons over the belly it is held, and across the small of the back it sags.
    for x, y, to_x, to_y, high in ((0.012, 1.120, 0.100, 1.085, 1.2), (0.988, 1.118, 0.905, 1.090, 1.1), (0.988, 1.215, 0.900, 1.240, 0.8), (0.012, 1.215, 0.090, 1.250, 0.8)):
        pull(curved((x, y), (to_x, to_y), 0.05), 0.0095, high)
    for y, x0, x1, high in ((1.170, 0.425, 0.545, 1.1), (1.122, 0.440, 0.610, 1.9), (1.080, 0.395, 0.560, 1.6)):
        pull(curved((x0, y), (x1, y + 0.022 * rng.uniform(-1, 1)), -0.07), 0.0115, high)
    # Down the back from between the shoulder blades, and from the waist to the hem.
    pull(curved((0.485, 1.400), (0.478, 1.225), 0.03), 0.0120, 1.0)
    for x in np.arange(12) / 12.0 + rng.uniform(-0.022, 0.022, 12) + 0.03:
        k = rng.uniform(0.75, 1.25, 2)
        pull(curved((x, 1.015 + 0.050 * (k[0] - 1)), (x + 0.030 * rng.uniform(-1, 1), 0.856), 0.05 * rng.uniform(-1, 1)), 0.0125 * k[0], 1.9 * k[1])
    # (No cloth is quite flat.)
    f.h += 0.45 * mm * noise(rng, 16, 34) * step_up(Y, 1.48, 1.40)
    f.h *= step_up(Y, 1.500, 1.450)
    f.h = blurred(f.h, 1.6, 2.4, True)
    return f, f.packed(hollows=50, reach=0.018, darkest=0.20)


def sleeve():
    around = 0.36
    f = Field((around, 0.54), 0.88, wrap_x=True)
    Y = f.Y
    mm = 0.001
    bend = np.exp(-((Y - 1.140) / 0.055) ** 2)
    wrist = step_up(Y, 0.985, 0.915)
    turns = []
    for lean in (0.38, -0.38):
        flow = Flow(f)
        flow.add(np.full((H, W), lean * 2.2), 0.7)  # (twisted a little, as an arm is)
        flow.add(np.full((H, W), lean), 3.0 * bend)
        flow.add(np.full((H, W), 0.12 * np.sign(lean)), 5.0 * wrist)
        flow.from_point(0.09, 1.430, 0.10, 2.0)
        turns.append(flow.angle())
    inside = 0.60 + 0.40 * np.cos(2 * np.pi * f.X / around)
    patchy = 0.7 + 0.5 * noise(np.random.default_rng(6), 26, 26)
    deep = (0.7 + 3.6 * bend * inside + 2.8 * wrist) * patchy
    f.h = creased(np.maximum(drawn_along(f, turns[0], 21, 0.040, 0.14), drawn_along(f, turns[1], 22, 0.042, 0.14))) * deep * 1.45 * mm
    f.h += creased(drawn_along(f, turns[0], 23, 0.021, 0.08)) * (0.3 + 1.0 * bend * inside + 0.8 * wrist) * patchy * 0.9 * mm
    f.h = blurred(f.h, 1.6, 1.4, True)
    return f, f.packed(hollows=58, reach=0.012, darkest=0.28)


def leg():
    around = 0.44
    f = Field((around, 0.90), 0.04, wrap_x=True)
    X, Y = f.X, f.Y
    mm = 0.001
    half = around / 2
    knee = np.exp(-((Y - 0.495) / 0.060) ** 2)
    shoe = step_up(Y, 0.225, 0.110)
    fork = np.exp(-((Y - 0.895) / 0.060) ** 2)
    turns = []
    for lean in (0.34, -0.34):
        flow = Flow(f)
        flow.add(np.full((H, W), np.pi / 2 - lean * 0.5), 0.9)
        flow.add(np.full((H, W), lean), 3.2 * knee)
        flow.add(np.full((H, W), 0.30 * np.sign(lean)), 5.0 * shoe)
        flow.from_point(0.0, 0.930, 0.13, 2.6)
        flow.from_point(half, 0.860, 0.11, 1.6)
        turns.append(flow.angle())
    behind = 0.62 - 0.38 * np.cos(2 * np.pi * X / around)
    patchy = 0.7 + 0.5 * noise(np.random.default_rng(7), 22, 34)
    deep = (0.9 + 3.8 * knee * behind + 4.6 * shoe + 2.6 * fork) * patchy
    f.h = creased(np.maximum(drawn_along(f, turns[0], 31, 0.054, 0.20), drawn_along(f, turns[1], 32, 0.056, 0.20))) * deep * 1.6 * mm
    f.h += creased(drawn_along(f, turns[1], 33, 0.027, 0.10)) * (0.3 + 1.0 * knee * behind + 1.0 * shoe + 0.6 * fork) * patchy * 1.0 * mm
    f.h = blurred(f.h, 1.4, 1.2, True)
    return f, f.packed(hollows=52, reach=0.015, darkest=0.28)


def drape():
    around = 1.0
    f = Field((around, 1.0), 0.0, True, True)
    rng = np.random.default_rng(41)
    # Flutes side by side, none as wide as the next, that lean and run together a little.
    aside = 0.020 * np.sin(2 * np.pi * f.Y) + 0.010 * np.sin(4 * np.pi * f.Y + 1.0) + 0.012 * noise(rng, 26, 40)
    at = (f.X + aside) / around
    h = np.zeros((H, W))
    for many, much, turn in ((13, 1.0, 0.3), (21, 0.55, 1.9), (8, 0.6, 4.0), (34, 0.2, 2.0)):
        w = np.sin(2 * np.pi * many * at + turn)
        h += much * np.where(w > 0, w, 0.55 * w)
    f.h = blurred(h * 0.0042, 1.2, 4, True, True)
    return f, f.packed(hollows=26, reach=0.020)


# --- Hair -----------------------------------------------------------------------------------------

def strands():
    f = Field((0.08, 0.16), 0.0, True, True)
    rng = np.random.default_rng(53)
    mm = 0.001
    y = f.Y / 0.16
    aside = 0.0030 * np.sin(2 * np.pi * y) + 0.0016 * np.sin(4 * np.pi * y + 2.0) + 0.0050 * noise(rng, 30, 60)
    at = ((f.X + aside) / 0.08) % 1.0

    def along(many, seed, stiff):
        # So many strands side by side, each its own height, that changes slowly along it.
        r = np.random.default_rng(seed)
        rows = 16 // stiff
        table = r.uniform(-1, 1, (rows, many))
        u = at * many
        k = np.floor(u).astype(int)
        on = u - k
        v = y * rows
        j = np.floor(v).astype(int)
        t = v - j
        t = t * t * (3 - 2 * t)
        def one(kk):
            return table[j % rows, kk % many] * (1 - t) + table[(j + 1) % rows, kk % many] * t
        return one(k), on

    locks, on = along(11, 1, 4)
    swell = np.sin(np.pi * on) ** 0.8
    h = 1.5 * mm * swell * (0.75 + 0.4 * locks)
    mid, on2 = along(37, 2, 2)
    h += 0.42 * mm * np.sin(np.pi * on2) * (0.7 + 0.5 * mid)
    hair, on3 = along(118, 3, 2)
    h += 0.10 * mm * hair
    f.h = blurred(h, 0.55, 2.0, True, True)
    tone = 1.0 + 0.12 * locks + 0.16 * mid + 0.16 * hair
    f.light = blurred(tone * (1 - 0.42 * (1 - swell) ** 2), 0.5, 1.5, True, True)
    f.extra = blurred(0.5 + 0.30 * hair + 0.22 * mid + 0.12 * locks, 0.4, 1.2, True, True)
    return f, f.packed(hollows=90, reach=0.0022)


def curls():
    f = Field((0.16, 0.32), 0.0, True, True)
    rng = np.random.default_rng(67)
    # Strands that go round and round: along the lines of equal height of an uneven field.
    hills = noise(rng, 13, 13) + 0.3 * noise(rng, 7, 7)
    gx = np.roll(hills, -1, 1) - np.roll(hills, 1, 1)
    gy = -(np.roll(hills, -1, 0) - np.roll(hills, 1, 0))
    angle = np.arctan2(gx, -gy)
    locks = drawn_along(f, angle, 68, 0.0120, 0.050)
    fine = drawn_along(f, angle, 69, 0.0042, 0.034)
    f.h = (0.95 * creased(locks, -0.35) + 0.20 * fine) * 0.001
    f.h = blurred(f.h, 0.9, 0.9, True, True)
    f.light = np.clip(1.0 + 0.16 * np.clip(locks, -2, 2) + 0.09 * np.clip(fine, -2, 2), 0.3, 1.7)
    f.extra = np.clip(0.5 + 0.16 * fine, 0, 1)
    return f, f.packed(hollows=70, reach=0.0050)


# --- What it is made of ------------------------------------------------------------------------------

def stuff():
    """Four weaves in a picture: they are only told apart close by. (Not used from further off.)"""
    f = Field((0.02, 0.04), 0.0, True, True)
    rng = np.random.default_rng(71)
    h = np.zeros((H, W))
    light = np.ones((H, W))
    x, y = np.meshgrid(np.arange(W), np.arange(H)[::-1])
    # Twill: slanting ribs with a thread of white in them. (A quarter is 128 x 256.)
    twill = np.sin(2 * np.pi * (x / 16.0 + y / 16.0))
    knit_u = (x % 16) / 16.0
    knit = np.sin(2 * np.pi * (y / 16.0 + np.abs(knit_u - 0.5) * 1.6)) * 0.5 + np.cos(2 * np.pi * knit_u * 2) * -0.5
    linen = np.where(((x // 8) + (y // 8)) % 2 == 0, np.sin(np.pi * (x % 8 + 0.5) / 8), np.sin(np.pi * (y % 8 + 0.5) / 8))
    hide = noise(rng, 2.6, 2.6)
    hide = hide - noise(rng, 6, 6) * 0.4
    left, up = x < 128, y >= 256
    for where, one, deep, tone in ((left & up, twill, 1.0, 0.16), (~left & up, knit, 1.5, 0.14), (left & ~up, linen, 0.8, 0.10), (~left & ~up, hide * 1.4, 0.9, 0.07)):
        h = np.where(where, one * deep, h)
        light = np.where(where, 1 + tone * one, light)
    f.h = blurred(h, 0.8, 0.8, True, True) * 0.000020
    f.light = light
    return f, f.packed()


def main():
    made = [face(), trunk(), sleeve(), leg(), drape(), strands(), curls(), stuff()]
    # (Where much goes on, four steps in 256 are not to be seen, and half as much to fetch. On calm
    # cloth and on a face they are: as lines round a hill on a map.)
    sheet = np.concatenate([one[1] // k * k + k // 2 for one, k in zip(made, (2, 1, 3, 3, 2, 4, 4, 4))], 0)
    raw = io.BytesIO()
    Image.fromarray(sheet, "RGBA").save(raw, "WEBP", lossless=True, quality=100, method=6, exact=True)
    OUT.write_bytes(raw.getvalue())
    print("%s: %d bytes" % (OUT.name, len(raw.getvalue())))
    if "--show" in sys.argv:
        where = Path(sys.argv[sys.argv.index("--show") + 1])
        where.mkdir(parents=True, exist_ok=True)
        lit = []
        for field, packed in made:
            a = packed.astype(float) / 255
            nx, ny = -(a[..., 0] - 0.5) * 2 * STEEP, -(a[..., 1] - 0.5) * 2 * STEEP
            n = np.stack([nx, ny, np.ones_like(nx)], -1)
            n /= np.linalg.norm(n, axis=-1, keepdims=True)
            sun = np.clip(n @ (np.array([-0.5, 0.55, 0.67])), 0, 1)
            lit.append(np.clip((0.25 + 0.75 * sun) * a[..., 2] * 2 * 0.8, 0, 1))
        Image.fromarray((np.concatenate([np.concatenate(lit[:4], 1), np.concatenate(lit[4:], 1)], 0) * 255).astype(np.uint8)).save(where / "people_sheet.png")


if __name__ == "__main__":
    main()
