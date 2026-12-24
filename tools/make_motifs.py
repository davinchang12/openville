#!/usr/bin/env python3
"""Draws the tattoos and packs them into content/base/motifs.json.

Every motif is drawn here with a few lines and circles of our own, then kept as a distance
field: how far a place is from the edge of the ink, 0.5 on it. So a sheet of 256 x 256 stays
sharp with the camera on somebody's shoulder (core/person.gdshader).

    python3 tools/make_motifs.py            (needs Pillow and numpy)
"""
import base64
import io
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

BIG = 512    # what a motif is drawn at
SMALL = 64   # and kept at
ACROSS = 4
REACH = 32   # pixels of the drawing from full to nothing


class Pen:
    def __init__(self):
        self.image = Image.new("L", (BIG, BIG), 0)
        self.draw = ImageDraw.Draw(self.image)

    def at(self, p):
        return ((p[0] * 0.44 + 0.5) * BIG, (0.5 - p[1] * 0.44) * BIG)

    def line(self, points, wide=0.05, ink=255):
        w = wide * 0.44 * BIG
        spots = [self.at(p) for p in points]
        self.draw.line(spots, fill=ink, width=max(1, round(w)), joint="curve")
        for x, y in (spots[0], spots[-1]):
            self.draw.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=ink)

    def shape(self, points, ink=255):
        self.draw.polygon([self.at(p) for p in points], fill=ink)

    def disc(self, middle, r, ink=255):
        x, y = self.at(middle)
        r *= 0.44 * BIG
        self.draw.ellipse((x - r, y - r, x + r, y + r), fill=ink)

    def ring(self, middle, r, wide=0.05):
        self.line([(middle[0] + r * math.cos(a), middle[1] + r * math.sin(a)) for a in turns(0, 360, 60)], wide)


def turns(start, end, steps):
    return [math.radians(start + (end - start) * i / steps) for i in range(steps + 1)]


def arc(middle, r, start, end, steps=24):
    return [(middle[0] + r * math.cos(a), middle[1] + r * math.sin(a)) for a in turns(start, end, steps)]


def wave(p):
    for k in range(3):
        y = 0.42 - k * 0.46
        p.line([(x / 20 - 1.0, y + 0.13 * math.sin(x / 20 * math.pi * 2.6 + k)) for x in range(41)], 0.075)
    p.disc((0.0, 0.72), 0.2)
    p.line([(-0.5, 0.62), (0.5, 0.62)], 0.05, 0)


def anchor(p):
    p.ring((0, 0.78), 0.14, 0.07)
    p.line([(0, 0.64), (0, -0.78)], 0.11)
    p.line([(-0.36, 0.4), (0.36, 0.4)], 0.09)
    p.line(arc((0, -0.12), 0.68, 200, 340), 0.1)
    for side in (-1, 1):
        p.shape([(side * 0.50, -0.42), (side * 0.86, -0.16), (side * 0.80, -0.56)])


def swallow(p):
    p.shape([(-0.98, 0.52), (-0.5, 0.5), (-0.1, 0.34), (0.12, 0.24), (0.3, 0.34), (0.42, 0.62), (0.44, 0.96), (0.62, 0.6), (0.6, 0.3), (0.86, 0.12),
             (0.58, 0.02), (0.34, -0.14), (0.1, -0.34), (-0.1, -0.95), (-0.16, -0.46), (-0.66, -0.66), (-0.3, -0.2), (-0.12, 0.02), (-0.44, 0.24)])
    p.disc((0.6, 0.12), 0.13)
    p.disc((0.65, 0.16), 0.03, 0)
    p.line([(-0.62, 0.42), (-0.2, 0.22), (0.12, 0.1)], 0.03, 0)
    p.line([(0.14, -0.1), (0.36, 0.02), (0.52, -0.02)], 0.035, 0)


def compass(p):
    p.ring((0, 0), 0.6, 0.05)
    p.ring((0, 0), 0.5, 0.025)
    for k in range(8):
        a = math.radians(k * 45)
        far = 0.98 if k % 2 == 0 else 0.55
        side = (math.cos(a + math.pi / 4) * 0.16, math.sin(a + math.pi / 4) * 0.16)
        p.shape([(0, 0), side, (math.cos(a) * far, math.sin(a) * far)])
        p.line([(0, 0), (math.cos(a) * far, math.sin(a) * far)], 0.025)


def lighthouse(p):
    p.shape([(-0.22, -0.7), (0.22, -0.7), (0.13, 0.42), (-0.13, 0.42)])
    for y in (-0.44, -0.08, 0.24):
        p.line([(-0.3, y - 0.05), (0.3, y + 0.07)], 0.09, 0)
    p.line([(-0.22, 0.45), (0.22, 0.45)], 0.07)
    p.shape([(-0.1, 0.5), (0.1, 0.5), (0.1, 0.7), (-0.1, 0.7)])
    p.shape([(-0.17, 0.72), (0.17, 0.72), (0, 0.92)])
    for side in (-1, 1):
        p.line([(side * 0.24, 0.62), (side * 0.9, 0.82)], 0.045)
        p.line([(side * 0.24, 0.58), (side * 0.9, 0.44)], 0.045)
    p.line([(x / 10 - 1, -0.82 + 0.06 * math.sin(x * 1.3)) for x in range(21)], 0.06)


def sun(p):
    p.disc((0, 0), 0.34)
    p.disc((0, 0), 0.25, 0)
    p.disc((0, 0), 0.17)
    for k in range(16):
        a = math.radians(k * 22.5)
        far = 0.95 if k % 2 == 0 else 0.68
        for side in (-0.09,):
            p.shape([(0.42 * math.cos(a + side), 0.42 * math.sin(a + side)), (far * math.cos(a), far * math.sin(a)), (0.42 * math.cos(a - side), 0.42 * math.sin(a - side))])


def moon(p):
    p.disc((-0.1, 0), 0.82)
    p.disc((0.2, 0.12), 0.68, 0)
    for x, y, r in ((0.42, 0.5, 0.15), (0.62, 0.0, 0.10), (0.3, -0.12, 0.12)):
        p.shape([(x + (r if k % 2 == 0 else r * 0.36) * math.sin(k * math.pi / 4), y + (r if k % 2 == 0 else r * 0.36) * math.cos(k * math.pi / 4)) for k in range(8)])


def palm(p):
    p.line([(-0.12, -0.9), (-0.02, -0.4), (0.06, 0.1), (0.04, 0.34)], 0.1)
    for a, long in ((10, 0.8), (50, 0.62), (100, 0.55), (140, 0.66), (178, 0.8), (-22, 0.7), (205, 0.66)):
        a = math.radians(a)
        tip = (0.04 + long * math.cos(a), 0.34 + long * math.sin(a) * 0.8 - 0.22)
        mid = (0.04 + long * 0.55 * math.cos(a), 0.34 + long * 0.55 * math.sin(a) + 0.12)
        p.shape([(0.04, 0.38), mid, tip, (mid[0], mid[1] - 0.12), (0.04, 0.3)])
    p.line(arc((-0.12, -1.3), 0.52, 40, 140), 0.06)


def rose(p):
    for k in range(5):
        a = math.radians(90 + k * 72)
        p.disc((0.3 * math.cos(a), 0.22 + 0.3 * math.sin(a)), 0.29)
    for r, ink in ((0.42, 0), (0.38, 255), (0.27, 0), (0.23, 255), (0.12, 0), (0.08, 255)):
        p.disc((0.0, 0.22), r, ink)
    p.line([(0.0, -0.3), (0.05, -0.95)], 0.07)
    for side in (-1, 1):
        p.shape([(0.02, -0.55), (side * 0.32, -0.36), (side * 0.6, -0.52), (side * 0.3, -0.68)])
        p.line([(0.04, -0.56), (side * 0.48, -0.52)], 0.025, 0)


def knot(p):
    for turn in (0, math.pi):
        for k in range(28):
            x0, x1 = k / 14 - 1, (k + 1.4) / 14 - 1
            p.line([(x0, 0.3 * math.sin(x0 * 6.28 + turn)), (x1, 0.3 * math.sin(x1 * 6.28 + turn))], 0.13)
    for k in range(5):
        x = -1 + k * 0.5
        p.disc((x, 0), 0.05, 0)
    for y in (-0.55, 0.55):
        p.line([(-1, y), (1, y)], 0.07)


def peaks(p):
    p.shape([(-0.95, -0.4), (-0.35, 0.42), (-0.1, 0.1), (0.2, 0.68), (0.95, -0.4)])
    p.shape([(-0.35, 0.3), (-0.2, 0.08), (-0.34, 0.0), (-0.5, 0.08)], 0)
    p.shape([(0.2, 0.54), (0.38, 0.24), (0.24, 0.16), (0.14, 0.26), (0.04, 0.24)], 0)
    for k in range(3):
        p.line([(-0.8 + k * 0.2, -0.55 - k * 0.14), (0.8 - k * 0.2, -0.55 - k * 0.14)], 0.05)


def octopus(p):
    p.disc((0, 0.42), 0.4)
    p.shape([(-0.38, 0.4), (0.38, 0.4), (0.26, -0.05), (-0.26, -0.05)])
    for side in (-1, 1):
        p.disc((side * 0.15, 0.3), 0.07, 0)
        for k in range(4):
            x = side * (0.06 + k * 0.06)
            out = side * (0.10 + k * 0.17)
            low = -0.78 + k * 0.17
            p.line([(x + out * t / 20 + side * 0.07 * math.sin(t / 20 * 6.28), 0.05 + (low - 0.05) * t / 20) for t in range(21)]
                   + [(x + out + side * 0.09 * (1 - math.cos(a)), low - 0.09 * math.sin(a)) for a in turns(0, 200, 10)], 0.085 - k * 0.006)


MOTIFS = [("wave", "Three waves", "Tiga ombak", wave), ("anchor", "Anchor", "Jangkar", anchor), ("swallow", "Swallow", "Burung layang-layang", swallow),
          ("compass", "Compass", "Kompas", compass), ("lighthouse", "Lighthouse", "Mercusuar", lighthouse), ("sun", "Sun", "Matahari", sun),
          ("moon", "Moon and stars", "Bulan dan bintang", moon), ("palm", "Palm", "Palem", palm), ("rose", "Rose", "Mawar", rose),
          ("knot", "Rope knot", "Simpul tali", knot), ("peaks", "Two peaks", "Dua puncak", peaks), ("octopus", "Octopus", "Gurita", octopus)]


def away(inside):
    """For each place of a drawing, how far the nearest place of `inside` is (px, up to REACH)."""
    far = float(REACH * REACH)
    out = np.where(inside, 0.0, far)
    for axis in (0, 1):
        best = out.copy()
        for d in range(1, REACH + 1):
            for way in (d, -d):
                moved = np.full_like(out, far)
                here, there = [slice(None)] * 2, [slice(None)] * 2
                here[axis] = slice(max(0, way), BIG + min(0, way))
                there[axis] = slice(max(0, -way), BIG + min(0, -way))
                moved[tuple(here)] = out[tuple(there)]
                best = np.minimum(best, moved + d * d)
        out = best
    return np.sqrt(np.minimum(out, far))


def main() -> None:
    rows = math.ceil(len(MOTIFS) / ACROSS)
    sheet = Image.new("L", (ACROSS * SMALL, ACROSS * SMALL), 0)
    for i, (_, _, _, draw) in enumerate(MOTIFS):
        pen = Pen()
        draw(pen)
        inked = np.asarray(pen.image) > 127
        field = 0.5 + (away(~inked) - away(inked)) / (2.0 * REACH)
        cell = Image.fromarray((np.clip(field, 0, 1) * 255).astype(np.uint8)).resize((SMALL, SMALL), Image.BOX)
        sheet.paste(cell, (i % ACROSS * SMALL, i // ACROSS * SMALL))
    assert rows <= ACROSS
    packed = io.BytesIO()
    sheet.save(packed, "PNG", optimize=True)
    out = {"_about": "Tattoos, drawn by tools/make_motifs.py: a sheet of 4 x 4, each a distance field, as a PNG in base64.",
           "license": "CC0-1.0", "author": "Openville", "across": ACROSS,
           "motifs": [{"id": key, "name": {"en": en, "id": idn}} for key, en, idn, _ in MOTIFS],
           "sheet": base64.b64encode(packed.getvalue()).decode()}
    path = Path(__file__).resolve().parent.parent / "content" / "base" / "motifs.json"
    path.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n")
    print(f"{len(MOTIFS)} motifs, {len(packed.getvalue())} bytes")


if __name__ == "__main__":
    main()
