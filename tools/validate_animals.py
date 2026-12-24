"""Checks content/**/animals (core/animal.gd, core/animal_mesh.gd). Called by validate_content.py."""
from __future__ import annotations

import re
from pathlib import Path

HEX = re.compile(r"^[0-9a-f]{6}$")
PLACES = {"street", "bins", "beach", "shore", "shallows", "marsh", "forest", "hills", "pasture", "field"}
DOES = {"stand", "graze", "wander", "sit", "lie", "drink", "swim", "soar"}
MOVES = {"walk", "trot", "gallop", "hop", "fly", "slither"}
PRINTS = {"hoof", "paw", "bird", "claw", "hop"}
PATTERNS = {"patches", "stripes", "bands", "rings", "saddles"}
SOUND_ROOT = Path(__file__).resolve().parent.parent / "content"


def number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def pair(value, least=-1e9, most=1e9) -> bool:
    return isinstance(value, list) and len(value) == 2 and all(number(n) and least <= n <= most for n in value)


def check(root: Path, load, err) -> int:
    found: dict = {}
    folders = [(root / "base", "base")] + [(p, p.name) for p in sorted((root / "regions").iterdir()) if p.is_dir()]
    colors = set(re.findall(r'"(\w+)"', re.search(r"^const COLORS := \[(.*?)\]", (root.parent / "core" / "animal_mesh.gd").read_text(encoding="utf-8"), re.M).group(1)))
    for folder, prefix in folders:
        for path in sorted((folder / "animals").glob("*.json")):
            d = load(path)
            if not isinstance(d, dict):
                continue
            if d.get("id") != f"{prefix}.{path.stem}":
                err(path, f"id must be '{prefix}.{path.stem}', as the file is called")
            found[d.get("id")] = (path, d)
            for key in ("name", "about"):
                if not isinstance(d.get(key), dict) or not {"en", "id"} <= set(d[key]):
                    err(path, f"{key} must be in English ('en') and Indonesian ('id')")
            if not pair(d.get("size"), 0.2, 3) or d["size"][0] > d["size"][1]:
                err(path, "size must be [smallest, largest], as shares of the body in the file")
            for key in ("seen", "health"):
                if not number(d.get(key)) or d[key] <= 0:
                    err(path, f"{key} must be a number above 0")
            if not number(d.get("keeps_off")) or d["keeps_off"] < 0:
                err(path, "keeps_off must be metres")
            if set(d.get("senses", {})) != {"sight", "hearing", "nose"}:
                err(path, "senses must be {\"sight\", \"hearing\", \"nose\"}")
            if not d.get("moves") or not set(d["moves"]) <= MOVES:
                err(path, f"moves must be some of {sorted(MOVES)} (m/s)")
            if not d.get("does") or not set(d["does"]) <= DOES:
                err(path, f"does must be some of {sorted(DOES)}, each with a weight")
            if "soar" in d.get("does", {}) and not (isinstance(d.get("soars"), list) and len(d["soars"]) == 3 and "fly" in d.get("moves", {})):
                err(path, "one that soars needs \"soars\": [least and most of its circle, how high] and a \"fly\" speed")
            if not d.get("lives"):
                err(path, "lives must say where it is found")
            for k, life in enumerate(d.get("lives", [])):
                if life.get("where") not in PLACES:
                    err(path, f"lives[{k}].where must be one of {sorted(PLACES)}")
                if not pair(life.get("herd"), 1, 12) or not pair(life.get("hours"), 0, 24) or not number(life.get("weight")):
                    err(path, f"lives[{k}] needs \"herd\": [least, most], \"hours\": [from, to] and a \"weight\"")
            for what, sound in d.get("calls", {}).items():
                if what not in ("idle", "alarm") or not (SOUND_ROOT / sound).exists():
                    err(path, f"calls.{what}: no such call, or no such file as content/{sound}")
            if "attack" in d and not {"damage", "reach", "every", "warns", "guards", "bites"} <= set(d["attack"]):
                err(path, "attack needs damage, reach, every, warns, guards and bites")
            hunt = d.get("hunt", {})
            if not hunt.get("protected") and not (pair(hunt.get("season"), 1, 12) and number(hunt.get("worth"))):
                err(path, "hunt must be {\"protected\": true}, or have \"season\": [from month, to month] and \"worth\"")
            if hunt.get("trophy", "head") not in ("head", "whole"):
                err(path, "hunt.trophy must be \"head\" or \"whole\"")
            if d.get("prints", "paw") not in PRINTS:
                err(path, f"prints must be one of {sorted(PRINTS)}")
            for k, coat in enumerate(d.get("coats") or [{}]):
                if "coat" not in coat:
                    err(path, f"coats[{k}] needs at least a \"coat\", which stands for whatever it leaves out")
                for part, value in coat.items():
                    if part == "pattern":
                        if value not in PATTERNS:
                            err(path, f"coats[{k}].pattern must be one of {sorted(PATTERNS)}")
                    elif part not in colors | {"hood", "mark"} or not HEX.match(str(value)):
                        err(path, f"coats[{k}].{part} is no color of a coat, or not six hex digits")
            body = d.get("body", {})
            if not {"joints", "eye", "parts"} <= set(body):
                err(path, "body needs joints, eye and parts (see core/animal_mesh.gd, and draw it with tools/draw_animals.py)")
    for path, d in found.values():
        for prey in d.get("hunts", []):
            if prey not in found:
                err(path, f"hunts '{prey}', which is no animal")
    return len(found)
