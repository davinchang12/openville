#!/usr/bin/env python3
"""Draws the animals of content/**/animals without the game: the same skin, bones and gaits
as core/animal_mesh.gd and core/animal_motion.gd make of them, so a new one can be shaped
before anyone runs Godot. Needs numpy and Pillow.

    python tools/draw_animals.py out.png base.deer [base.dog ...]        side, front and half turned
    python tools/draw_animals.py out.png base.deer --moves               its poses and moments of its gaits
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent / "content"
SPLIT = 2  # rows drawn for each row written


def rot(axis, a):
    c, s = math.cos(a), math.sin(a)
    x, y, z = axis
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
                     [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                     [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def arc(a, b):
    """The shortest turn that brings direction a to b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    c = np.cross(a, b)
    s = np.linalg.norm(c)
    if s < 1e-7:
        return np.eye(3)
    return rot(c / s, math.atan2(s, float(a @ b)))


def mix(a, b, t):
    return a + (b - a) * t


def smooth(lo, hi, x):
    t = min(max((x - lo) / (hi - lo), 0.0), 1.0)
    return t * t * (3 - 2 * t)


class Rig:
    """The bones, out of a body's "joints"."""

    def __init__(self, body):
        j = body["joints"]
        self.names, self.parents, self.at = [], [], []
        self.legs, self.wings, self.tail, self.spine, self.ears = [], [], [], [], []
        flat = lambda p: np.array([0.0, p[0], p[1]]) if len(p) == 2 else np.array(p, float)
        self.add("body", -1, flat(j["body"]))
        last = 0
        for k, p in enumerate(j.get("spine", [])):
            last = self.add(f"spine_{k + 1}", last, flat(p))
            self.spine.append(last)
        self.chest = last = self.add("chest", 0, flat(j["chest"])) if "chest" in j else last
        for name in ("neck", "throat", "head"):
            if name in j:
                last = self.add(name, last, flat(j[name]))
        behind = 0
        for k, p in enumerate(j.get("tail", [])):
            behind = self.add(f"tail_{k + 1}", behind, flat(p))
            self.tail.append(behind)
        for side, s in (("l", -1.0), ("r", 1.0)):
            m = np.array([s, 1, 1])
            if "ear" in j:
                self.ears.append(self.add("ear_" + side, self.find("head"), flat(j["ear"]) * m))
            for kind, on in (("front", self.chest), ("hind", 0)):
                if kind in j:
                    pts = [flat(p) * m for p in j[kind]]
                    up = on
                    bones = []
                    for k in range(3):
                        up = self.add(f"{kind}_{k + 1}_{side}", up, pts[k])
                        bones.append(up)
                    self.legs.append({"kind": kind, "side": s, "on": on, "bones": bones, "pts": pts})
            if "wing" in j:
                pts = [flat(p) * m for p in j["wing"]]
                a = self.add("wing_1_" + side, 0, pts[0])
                b = self.add("wing_2_" + side, a, pts[1])
                self.wings.append({"side": s, "bones": [a, b], "folded": self.add("folded_" + side, 0, pts[0])})
        self.mouth = flat(j["mouth"]) if "mouth" in j else self.at[last]

    def add(self, name, parent, at):
        self.names.append(name)
        self.parents.append(parent)
        self.at.append(at)
        return len(self.names) - 1

    def find(self, name):
        return self.names.index(name) if name in self.names else -1

    def chain(self, on, side):
        """The bones a part written "on" something lies along."""
        have = lambda names: [self.find(n) for n in names if n in self.names]
        if on == "trunk":
            return have(["body"] + [self.names[b] for b in self.spine] + ["chest", "neck", "throat", "head"])
        if on == "head":
            return have(["head"])
        if on == "tail":
            return [0] + self.tail
        if on == "ear":
            return have(["ear_" + side])
        if on == "folded":
            return have(["folded_" + side])
        if on == "wing":
            return [0] + have(["wing_1_" + side, "wing_2_" + side])
        return have(["chest" if on == "front" and "chest" in self.names else "body"] + [f"{on}_{k}_{side}" for k in (1, 2, 3)])

    def end(self, on, s, joints):
        """Where the last bone of a chain points."""
        if on in ("trunk", "head"):
            return self.mouth
        for leg in self.legs:
            if leg["kind"] == on and leg["side"] == s:
                return leg["pts"][3]
        return joints[-1] + (joints[-1] - joints[-2] if len(joints) > 1 else np.array([0, 0, 1.0]))


def spline(rows, split):
    """More rows between those written, on a smooth line through them."""
    rows = [np.array((list(r) + [0.0])[:6], float) for r in rows]
    out = []
    for i in range(len(rows) - 1):
        p0, p1, p2, p3 = rows[max(i - 1, 0)], rows[i], rows[i + 1], rows[min(i + 2, len(rows) - 1)]
        for k in range(split):
            t = k / split
            p = 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3)
            p[3:5] = np.maximum(p[3:5], np.minimum(p1[3:5], p2[3:5]) * 0.8)
            out.append(p)
    out.append(rows[-1])
    return out


class Skin:
    def __init__(self, body, rig, male=True):
        self.rig, self.p, self.uv, self.w, self.f, self.c, self.under = rig, [], [], [], [], [], []
        for part in body["parts"]:
            if part.get("only", "male" if male else "female") != ("male" if male else "female"):
                continue
            pair = part["on"] in ("front", "hind", "ear", "wing", "folded") or part.get("pair", False)
            for side, s in ((("l", -1.0), ("r", 1.0)) if pair else (("", 1.0),)):
                self.tube(part, side, s)
        self.p = np.array(self.p)
        self.w = np.array(self.w)
        self.f = np.array(self.f)

    def tube(self, part, side, s):
        rig = self.rig
        chain = rig.chain(part["on"], side)
        rows = spline(part["rows"], SPLIT)
        around = part.get("around", 12)
        first = len(self.p)
        mid = [r[:3] * np.array([s, 1, 1]) for r in rows]
        hint = np.array(X if part.get("across", "x") == "x" else Z, float)
        hint = rot(Z, math.radians(part.get("lean", 0.0)) * s) @ hint
        joints = [rig.at[b] for b in chain]
        joints.append(rig.end(part["on"], s, joints))
        for i, r in enumerate(rows):
            t = mid[min(i + 1, len(rows) - 1)] - mid[max(i - 1, 0)]
            t /= np.linalg.norm(t)
            a = hint - t * (hint @ t)
            a /= np.linalg.norm(a)
            b = np.cross(a, t)
            # A ring keeps the turn of the one before it; the first has its back up.
            if (b @ before if i else b[1] - b[2] * 1e-3) < 0:
                b = -b
            before = b
            w = self.weights(mid[i], joints, max(r[3], r[4]))
            for k in range(around):
                turn = 2 * math.pi * k / around
                sn, cs = math.sin(turn), math.cos(turn)
                self.p.append(mid[i] + a * r[3] * sn + b * r[4] * cs)
                self.uv.append(self.p[-1])
                self.c.append((part.get("color", "coat"), part.get("to", part.get("color", "coat")), r[5], part.get("shaded", part["on"] in ("trunk", "head"))))
                self.w.append(self.spread(chain, w))
        flip = False
        for i in range(len(rows) - 1):
            for k in range(around):
                a = first + i * around + k
                b = first + i * around + (k + 1) % around
                self.f.append((a, b, a + around))
                self.f.append((b, b + around, a + around))
        for end in (0, len(rows) - 1):
            rim = first + end * around
            out = mid[end] - mid[1 if end == 0 else end - 1]
            out /= np.linalg.norm(out)
            hub = len(self.p)
            self.p.append(mid[end] + out * min(rows[end][3], rows[end][4]) * 0.5)
            self.uv.append(self.p[-1])
            self.c.append(self.c[rim])
            self.w.append(self.w[rim])
            for k in range(around):
                a, b = rim + k, rim + (k + 1) % around
                self.f.append((b, a, hub) if end == 0 else (a, b, hub))
        # Which way round is outside: the way that holds room.
        n = (len(rows) - 1) * around * 2 + 2 * around
        room = sum(float((self.p[a] - mid[0]) @ np.cross(self.p[c] - mid[0], self.p[b] - mid[0])) for a, b, c in self.f[-n:])
        if room < 0:
            self.f[-n:] = [(x, z, y) for x, y, z in self.f[-n:]]

    @staticmethod
    def weights(p, joints, thick):
        """How much of each bone of the chain a ring goes with: bent about a joint, it is shared."""
        n = len(joints) - 1
        past = [1.0]
        for i in range(1, n):
            # How far past joint i, along the way from the joint before to the one after.
            a = joints[i] - joints[i - 1]
            b = joints[i + 1] - joints[i]
            way = a / max(np.linalg.norm(a), 1e-6) + b / max(np.linalg.norm(b), 1e-6)
            way /= max(np.linalg.norm(way), 1e-6)
            soft = min(max(thick * 0.8, 0.01), 0.5 * np.linalg.norm(a) + 1e-3)
            past.append(min(past[-1], smooth(-soft, soft, float((p - joints[i]) @ way))))
        return [past[i] - (past[i + 1] if i + 1 < n else 0.0) for i in range(n)]

    def spread(self, chain, w):
        out = np.zeros(len(self.rig.names))
        for b, v in zip(chain, w):
            out[b] += v
        return out


def normals(p, f):
    n = np.zeros_like(p)
    fn = np.cross(p[f[:, 2]] - p[f[:, 0]], p[f[:, 1]] - p[f[:, 0]])
    for k in range(3):
        np.add.at(n, f[:, k], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


# --- Moving ------------------------------------------------------------------------------

class Pose:
    """Where every bone is: turns in the body's own space, and where the root is."""

    def __init__(self, rig):
        self.rig = rig
        self.g = [np.eye(3) for _ in rig.names]
        self.at = [p.copy() for p in rig.at]
        self.scale = [1.0 for _ in rig.names]

    def set(self, bone, local):
        parent = self.rig.parents[bone]
        self.g[bone] = (self.g[parent] if parent >= 0 else np.eye(3)) @ local
        self.place(bone)

    def place(self, bone):
        parent = self.rig.parents[bone]
        if parent >= 0:
            self.at[bone] = self.at[parent] + self.g[parent] @ (self.rig.at[bone] - self.rig.at[parent])

    def leg(self, leg, toe, tip, least=0.0):
        """The leg to where its toe is, the foot turned by `tip` (+: toes forward)."""
        rig = self.rig
        r0, r1, r2, r3 = leg["pts"]
        b0, b1, b2 = leg["bones"]
        on = leg["on"]
        root = self.at[on] + self.g[on] @ (r0 - rig.at[on])
        turn = rot(X, tip)
        ankle = toe - turn @ (r3 - r2)
        a, b = np.linalg.norm(r1 - r0), np.linalg.norm(r2 - r1)
        to = ankle - root
        d = min(max(np.linalg.norm(to), abs(a - b) + 0.001, least * (min(0.66 * (a + b), 0.92 * np.linalg.norm(r2 - r0)) if leg["kind"] == "front" else 0.86 * np.linalg.norm(r2 - r0))), (a + b) * 0.999)
        way = to / np.linalg.norm(to)
        rest = (r2 - r0) / np.linalg.norm(r2 - r0)
        pole = (r1 - r0) - rest * ((r1 - r0) @ rest)
        if np.linalg.norm(pole) < 0.004:
            pole = np.array([0, 0, 1.0 if leg["kind"] == "front" else -1.0])
        pole = pole - way * (pole @ way)
        pole /= np.linalg.norm(pole)
        along = (a * a - b * b + d * d) / (2 * d)
        knee = root + way * along + pole * math.sqrt(max(a * a - along * along, 0.0))
        self.g[b0] = arc(r1 - r0, knee - root)
        self.at[b0] = root
        self.g[b1] = arc(r2 - r1, root + way * d - knee)
        self.at[b1] = knee
        self.g[b2] = turn
        self.at[b2] = root + way * d

    def skin(self, skin):
        out = np.zeros_like(skin.p)
        for b in range(len(self.rig.names)):
            w = skin.w[:, b:b + 1]
            if w.any():
                out += w * ((skin.p - self.rig.at[b]) * self.scale[b] @ self.g[b].T + self.at[b])
        return out


# [stance, step and lift in leg lengths, when each foot comes down: front left, hind left, front right, hind right,
#  rocking and arching of the back (degrees), how far it rises (leg lengths)]
GAITS = {
    "walk": {"stance": 0.62, "step": 0.90, "lift": 0.10, "feet": [0.25, 0.0, 0.75, 0.5], "rock": 0.6, "arch": 0.8, "rise": 0.008},
    "trot": {"stance": 0.38, "step": 0.90, "lift": 0.17, "feet": [0.0, 0.5, 0.5, 0.0], "rock": 0.5, "arch": 1.0, "rise": 0.035},
    "gallop": {"stance": 0.20, "step": 1.05, "lift": 0.30, "feet": [0.42, 0.0, 0.54, 0.10], "rock": 6.0, "arch": 11.0, "rise": 0.09},
    "hop": {"stance": 0.26, "step": 1.15, "lift": 0.34, "feet": [0.46, 0.0, 0.54, 0.0], "rock": 13.0, "arch": 17.0, "rise": 0.20},
}


def leg_length(rig):
    return max(l["pts"][0][1] for l in rig.legs)


def planted(rig, leg, g, u, L):
    """The toe at a moment of its foot's own cycle, and how far the foot is turned."""
    step, stance = g["step"] * L, g["stance"]
    front = leg["kind"] == "front"
    push, fold = -0.50, (-1.35 if front else -0.95)
    if u < stance:
        s = u / stance
        return step * (s - 0.5), 0.0, mix(0.16, 0.0, smooth(0, 0.25, s)) + push * smooth(0.55, 1.0, s)
    s = (u - stance) / (1 - stance)
    z = mix(step * 0.5, -step * 0.5, s * s * (3 - 2 * s))
    return z, g["lift"] * L * math.sin(math.pi * s) ** 0.8, mix(push, 0.16, smooth(0.25, 1, s)) + fold * math.sin(math.pi * min(1.0, s * 1.15)) ** 2


def stride(rig, body, name, at, low=0.0, down=None):
    g = dict(GAITS[name])
    g.update(body.get("gaits", {}).get(name, {}))
    pose = Pose(rig)
    L = leg_length(rig)
    sprawl = body.get("sprawl", 0.0)
    if down is None:
        down = settle(rig, body, name, low)
    turn = 2 * math.pi * at
    rock = math.radians(g["rock"]) * math.cos(turn - 0.6)
    arch = math.radians(g["arch"]) * math.cos(turn + 0.5)
    rise = g["rise"] * L * math.cos(turn * (1 if name in ("gallop", "hop") else 2) - 1.2)
    sway = math.radians(sprawl) * math.sin(turn)
    pose.at[0] = rig.at[0] + np.array([0, rise - down, 0])
    pose.g[0] = rot(Y, sway) @ rot(X, rock)
    trunk(pose, arch, -2.0 * sway, rock)
    for i, leg in enumerate(rig.legs):
        z, y, tip = planted(rig, leg, g, (at - (g["feet"][i] if len(rig.legs) == 4 else 0.5 * i)) % 1.0, L)
        pose.leg(leg, leg["pts"][3] + np.array([0, y, z]), tip * g.get("fold", 1.0), 1.0)
    for k, b in enumerate(rig.tail):
        pose.set(b, rot(Y, sway * 1.6 * math.cos(turn - 0.9 * k) if sprawl else 0.0))
    ears(pose)
    return pose


def trunk(pose, arch, yaw, rock):
    """The back bent, and the neck and head kept as level as they were."""
    rig = pose.rig
    for b in rig.spine:
        pose.set(b, np.eye(3))
    if "chest" in rig.names:
        pose.set(rig.chest, rot(Y, yaw) @ rot(X, arch))
    for name, share in (("neck", 0.6), ("throat", 0.0), ("head", 0.4)):
        b = rig.find(name)
        if b >= 0:
            pose.set(b, rot(X, -(rock + arch) * share) @ rot(Y, -yaw * 0.5 * share))


def ears(pose):
    for b in pose.rig.ears:
        pose.place(b)
        pose.g[b] = pose.g[pose.rig.parents[b]]
    for w in pose.rig.wings:
        for b in w["bones"]:
            pose.set(b, np.eye(3))
        pose.set(w["folded"], np.eye(3))


def settle(rig, body, name, low):
    """How far the body comes down for its feet to reach the ground all the way."""
    g = dict(GAITS[name])
    g.update(body.get("gaits", {}).get(name, {}))
    L = leg_length(rig)
    down = low * L
    for _ in range(40):
        ok = True
        for leg in rig.legs:
            r0, r1, r2, r3 = leg["pts"]
            most = (np.linalg.norm(r1 - r0) + np.linalg.norm(r2 - r1)) * 0.985
            for u in (0.0, 0.5, 0.999):
                z, y, tip = planted(rig, leg, g, u * g["stance"], L)
                ankle = r3 + np.array([0, y, z]) - rot(X, tip * g.get("fold", 1.0)) @ (r3 - r2)
                if np.linalg.norm(ankle - (r0 - np.array([0, down, 0]))) > most:
                    ok = False
        if ok:
            break
        down += 0.01 * L
    return down


def still(rig, body, what):
    pose = Pose(rig)
    L = leg_length(rig) if rig.legs else 0.3
    base = rig.at[0]
    if what == "stand":
        trunk(pose, 0, 0, 0)
        for leg in rig.legs:
            pose.leg(leg, leg["pts"][3], 0.0)
    elif what == "graze":
        for tilt in np.arange(0.0, 0.42, 0.02):
            done = False
            for a in np.arange(0.0, 2.3, 0.04):
                pose.g[0] = rot(X, -tilt)
                pose.at[0] = base - np.array([0, tilt * 0.10 * L, 0])
                bow(pose, a)
                h = rig.find("head")
                if (pose.at[h] + pose.g[h] @ (rig.mouth - rig.at[h]))[1] < 0.02:
                    done = True
                    break
            if done:
                break
        for leg in rig.legs:
            pose.leg(leg, leg["pts"][3], 0.0)
    elif what in ("lie", "sit"):
        r = body["rest"]
        drop, tilt = (r["lie"], 0.0) if what == "lie" else (r["sit"][0], math.radians(r["sit"][1]))
        pose.g[0] = rot(X, tilt)
        pose.at[0] = base - np.array([0, drop, 0])
        trunk(pose, 0, 0, tilt)
        for leg in rig.legs:
            p = leg["pts"]
            if what == "sit" and leg["kind"] == "front":
                pose.leg(leg, p[3], 0.0)
                continue
            # The foot flat along the ground, ahead of where it stood.
            tip = math.atan2(p[2][1] - p[3][1], p[2][2] - p[3][2])
            ahead = 0.16 * L if leg["kind"] == "front" else 0.30 * L
            toe = p[3] * np.array([1.25, 0, 1]) + np.array([0, 0.055 * L, -ahead])
            pose.leg(leg, toe, tip * 0.94)
    for b in rig.tail:
        pose.set(b, rot(X, math.radians(body.get("rest", {}).get("tail", 0.0)) if what in ("lie", "sit") else 0.0))
    ears(pose)
    return pose


def bow(pose, a):
    """The head down by `a`: shared between back, neck and head, so that the mouth is at the ground."""
    rig = pose.rig
    if "chest" in rig.names:
        pose.set(rig.chest, rot(X, -0.06 * a))
    t = rig.find("throat")
    n, h = rig.find("neck"), rig.find("head")
    if n >= 0:
        pose.set(n, rot(X, -a * (0.75 if t >= 0 else 0.95)))
    if t >= 0:
        pose.set(t, rot(X, -a * 0.25))
    if h >= 0:
        pose.set(h, rot(X, a * 0.30))


def flap(rig, body, at, glide=False):
    pose = Pose(rig)
    pose.g[0] = rot(X, math.radians(body.get("fly", {}).get("tilt", 0.0)))
    beat = math.radians(body.get("fly", {}).get("beat", 42))
    turn = 2 * math.pi * at
    pose.at[0] = rig.at[0] + np.array([0, 0 if glide else -0.05 * abs(rig.at[0][1]) * math.sin(turn), 0])
    trunk(pose, 0, 0, math.radians(body.get("fly", {}).get("tilt", 0.0)))
    tuck = body.get("fly", {}).get("neck")
    if tuck:
        for name, v in zip(("neck", "throat", "head"), tuck):
            b = rig.find(name)
            if b >= 0:
                pose.set(b, rot(X, math.radians(v)))
    for leg in rig.legs:
        b0, b1, b2 = leg["bones"]
        pose.set(b0, rot(X, -1.15))
        pose.set(b1, rot(X, -0.2))
        pose.set(b2, rot(X, -0.9))
    for b in rig.tail:
        pose.set(b, np.eye(3))
    for w in rig.wings:
        s = w["side"]
        a, b = w["bones"]
        up = math.radians(7) if glide else beat * math.sin(turn) + 0.12
        bend = math.radians(-9) if glide else 0.55 * beat * math.sin(turn - 1.1) - 0.12
        pose.set(a, rot(Z, s * up) @ rot(Y, -s * (0.05 if glide else 0.18 * max(0.0, math.cos(turn)))))
        pose.set(b, rot(Z, s * bend))
        pose.scale[w["folded"]] = 0.001
        pose.set(w["folded"], np.eye(3))
    return pose


def perch(pose):
    for w in pose.rig.wings:
        for b in w["bones"]:
            pose.scale[b] = 0.001
    return pose


def slither(rig, at, wide=0.42, waves=1.25):
    pose = Pose(rig)
    bones = [0] + rig.spine + [rig.find("head")]
    n = len(bones)
    before = 0.0
    for i, b in enumerate(bones):
        yaw = wide * math.sin(2 * math.pi * (at - waves * i / n)) * (0.5 if i == n - 1 else 1.0)
        pose.set(b, rot(Y, yaw - before)) if i else pose.g.__setitem__(0, rot(Y, yaw))
        before = yaw
    x = sum(pose.at[b][0] for b in bones) / n
    for b in range(len(rig.names)):
        pose.at[b][0] -= x
    return pose


# --- Drawing -----------------------------------------------------------------------------

def hexed(s):
    return (np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0) ** 2.2


def colors(skin, coat, n):
    """A point's colour: its part's, paler under the belly, darker along the back."""
    out = np.zeros((len(skin.p), 3))
    pal = {k: hexed(v) for k, v in coat.items() if k != "pattern"}
    base = pal["coat"]
    for i, (a, b, t, shaded) in enumerate(skin.c):
        c = mix(pal.get(a, base), pal.get(b, base), min(max(t, 0), 1))
        if shaded:
            c = mix(c, pal.get("belly", c), smooth(0.25, 0.8, -n[i][1]))
            c = mix(c, pal.get("back", c), 0.8 * smooth(0.55, 0.95, n[i][1]))
        out[i] = c
    return out


def bump(x, y, z):
    """Soft lumps, as core/animal.gdshader has them."""
    return (np.sin(x * 1.7 + 2.1 * np.sin(y * 1.3 + 0.7)) + np.sin(y * 1.9 + 1.7 * np.sin(z * 1.1 + 2.3)) + np.sin(z * 1.5 + 1.9 * np.sin(x * 1.2 + 4.1))) / 3.0


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def painted(color, pos, coat, body):
    """The marks of a coat, by where on the animal a point is."""
    x, y, z = np.abs(pos[..., 0]), pos[..., 1], pos[..., 2]
    if "hood" in coat:
        h = body["hood"]
        far = np.sqrt((x - h[0]) ** 2 + (y - h[1]) ** 2 + (z - h[2]) ** 2)
        color = mix(color, hexed(coat["hood"]) * 0.9, (1 - step(h[3] * 0.8, h[3], far))[..., None])
    if "pattern" not in coat:
        return color
    k = body["marks"]
    lumps = bump(x * k, y * k, z * k)
    kind = coat["pattern"]
    if kind == "patches":
        on = step(0.10, 0.17, bump(pos[..., 0] * k * 0.6 + 1.0, y * k, z * k)) * step(body.get("marks_from", 0.0), body.get("marks_from", 0.0) * 1.2 + 0.01, y)
    elif kind == "stripes":
        on = step(0.25, 0.75, np.sin(z * k * 3.0 + lumps * 2.2 + y * k)) * 0.45
    elif kind == "bands":
        on = step(0.1, 0.7, np.sin(z * k + lumps * 1.2)) * 0.7
    elif kind == "rings":
        on = step(-0.1, 0.4, np.sin(z * k)) * step(body["tail_from"], body["tail_from"] + 0.02, z)
    else:  # saddles
        on = step(0.0, 0.35, np.sin(z * k) + 0.25 * lumps) * step(0.008, 0.02, y)
    return mix(color, hexed(coat["mark"]) * 0.8, on[..., None])


def draw(img, zbuf, p, f, col, n, view, middle, scale, off, eye=None, coat=None, body=None):
    light = np.array([-0.45, 0.8, -0.45])
    light /= np.linalg.norm(light)
    q = (p - middle) @ view.T
    sx, sy, sz = off[0] + q[:, 0] * scale, off[1] - q[:, 1] * scale, q[:, 2]
    shade = 0.38 + 0.75 * np.clip(n @ light, 0, 1)
    rgb = np.clip(col * shade[:, None], 0, 1)
    h, w, _ = img.shape
    for a, b, c in f:
        area = (sx[b] - sx[a]) * (sy[c] - sy[a]) - (sx[c] - sx[a]) * (sy[b] - sy[a])
        if area <= 1e-6:
            continue
        x0, x1 = max(int(min(sx[a], sx[b], sx[c])), 0), min(int(max(sx[a], sx[b], sx[c])) + 1, w - 1)
        y0, y1 = max(int(min(sy[a], sy[b], sy[c])), 0), min(int(max(sy[a], sy[b], sy[c])) + 1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        wb = ((gx - sx[a]) * (sy[c] - sy[a]) - (sx[c] - sx[a]) * (gy - sy[a])) / area
        wc = ((sx[b] - sx[a]) * (gy - sy[a]) - (gx - sx[a]) * (sy[b] - sy[a])) / area
        wa = 1 - wb - wc
        inside = (wa >= -1e-3) & (wb >= -1e-3) & (wc >= -1e-3)
        z = wa * sz[a] + wb * sz[b] + wc * sz[c]
        part = zbuf[y0:y1 + 1, x0:x1 + 1]
        hit = inside & (z > part)
        if not hit.any():
            continue
        part[hit] = z[hit]
        color = wa[..., None] * rgb[a] + wb[..., None] * rgb[b] + wc[..., None] * rgb[c]
        if eye is not None:
            pos = wa[..., None] * eye[0][a] + wb[..., None] * eye[0][b] + wc[..., None] * eye[0][c]
            d = np.linalg.norm(np.stack([np.abs(pos[..., 0]), pos[..., 1], pos[..., 2]], -1) - eye[1][:3], axis=-1)
            color = painted(color, pos, coat, body)
            color[d < eye[1][3]] = 0.01
        img[y0:y1 + 1, x0:x1 + 1][hit] = color[hit]


def animals():
    out = {}
    for path in sorted(ROOT.glob("**/animals/*.json")):
        d = json.loads(path.read_text(encoding="utf-8"))
        out[d["id"]] = d
    return out


VIEWS = {"side": rot(Y, math.pi / 2), "front": rot(Y, math.pi), "turned": rot(X, 0.22) @ rot(Y, math.pi - 0.75), "above": rot(X, math.pi / 2)}


def picture(d, posed, view, size=(420, 330), male=True, coat=0, wide=None, look=None):
    body = d["body"]
    rig = Rig(body)
    skin = Skin(body, rig, male)
    n0 = normals(skin.p, skin.f)
    col = colors(skin, d["coats"][coat % len(d["coats"])], n0)
    p = posed(rig, body).skin(skin)
    img = np.ones((size[1], size[0], 3)) * np.array([0.42, 0.5, 0.36]) ** 1.0
    span = wide or max(np.ptp(skin.p[:, 2]), np.ptp(skin.p[:, 1]) * 1.3) * 1.15
    middle = np.array([0, np.ptp(skin.p[:, 1]) * 0.48, (skin.p[:, 2].max() + skin.p[:, 2].min()) * 0.5]) if look is None else np.array(look)
    scale = size[0] / span
    eye = (skin.p, np.array(body["eye"])) if "eye" in body else None
    zbuf = np.full((size[1], size[0]), -1e9)
    draw(img, zbuf, p, skin.f, col, normals(p, skin.f), VIEWS[view], middle, scale, (size[0] / 2, size[1] / 2), eye, d["coats"][coat % len(d["coats"])], body)
    if view != "above":
        y = int(size[1] / 2 + middle[1] * scale)
        if 0 < y < size[1]:
            line = zbuf[y] < -1e8
            img[y][line] = img[y][line] * 0.6
    out = Image.fromarray((np.clip(img, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8))
    return out, len(skin.p), len(skin.f)


def main():
    out, ids = sys.argv[1], [a for a in sys.argv[2:] if not a.startswith("--")]
    known = animals()
    sheets = []
    for i in ids:
        d = known[i]
        body = d["body"]
        flies = "wing" in body["joints"]
        snake = "spine" in body["joints"]
        rest = (lambda r, b: slither(r, 0.0)) if snake else (lambda r, b: perch(still(r, b, "stand"))) if flies else (lambda r, b: still(r, b, "stand"))
        if flies and "hind" not in body["joints"]:
            rest = lambda r, b: flap(r, b, 0.1)
        if "--moves" in sys.argv:
            poses = []
            if "hind" in body["joints"]:
                done = perch if flies else (lambda q: q)
                poses += [(w, "side", (lambda w: lambda r, b: done(still(r, b, w)))(w)) for w in ["graze"] + ([] if flies else ["lie", "sit"] if "sit" in body.get("rest", {}) else ["lie"] if "lie" in body.get("rest", {}) else [])]
                for name in d["moves"]:
                    if name in GAITS:
                        poses += [(f"{name} {k / 4}", "side", (lambda n, k: lambda r, b: done(stride(r, b, n, k / 4)))(name, k)) for k in range(4)]
            if snake:
                poses += [(f"slither {k / 4}", "above", (lambda k: lambda r, b: slither(r, k / 4))(k)) for k in range(4)]
            if flies:
                poses += [(f"fly {k / 4}", "turned", (lambda k: lambda r, b: flap(r, b, k / 4))(k)) for k in range(4)] + [("glide", "turned", lambda r, b: flap(r, b, 0, True)), ("glide side", "side", lambda r, b: flap(r, b, 0, True))]
        else:
            poses = [(v, v, rest) for v in ("side", "front", "turned")]
            if flies:
                poses.append(("fly", "turned", lambda r, b: flap(r, b, 0.2)))
        row = []
        for label, view, how in poses:
            im, v, f = picture(d, how, view, male="--female" not in sys.argv, coat=int(next((a[7:] for a in sys.argv if a.startswith("--coat=")), 0)))
            ImageDraw.Draw(im).text((6, 4), f"{i} {label}  {v} points {f} triangles", fill="white")
            row.append(im)
        sheets.append(row)
    cols = 5 if "--moves" in sys.argv else max(len(r) for r in sheets)
    cells = [im for r in sheets for im in (r + [None] * ((-len(r)) % cols))]
    w, h = 420, 330
    sheet = Image.new("RGB", (w * cols, h * ((len(cells) + cols - 1) // cols)))
    for k, im in enumerate(cells):
        if im:
            sheet.paste(im, (k % cols * w, k // cols * h))
    sheet.save(out)


if __name__ == "__main__":
    main()
