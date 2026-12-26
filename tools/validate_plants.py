"""Checks what grows on the land (content/*/plants, core/plants.gd). Called by
validate_content.py."""
from __future__ import annotations

import re

PLACES = {"marsh", "shore", "village", "wood", "edge", "meadow"}
TREES = {"oak", "round", "pine", "cypress", "mangrove", "palm", "sabal", "sapling", "bush", "snag", "log", "boulder"}
COVERS = {"tuft", "fan", "fern", "flowers", "reeds", "stones"}
MOSSY = {"oak", "cypress"}
MOST_TREES = 16  # (core/plants.gd MOST_KINDS)
RINGS = 8  # (core/plants.gd)
# What grows low is drawn whole in a window about the eye, whether it grows there or not.
MOST_SQUARES = 3600
AHEAD = 1.4  # (core/undergrowth.gd)
RANGES = {"wood": (0, 1), "wet": (0, 1), "sand": (0, 1), "height": (-5, 300), "slope": (0, 3)}


def number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def pair(value, least=float("-inf"), most=float("inf")) -> bool:
    return isinstance(value, list) and len(value) == 2 and all(map(number, value)) and least <= value[0] <= value[1] <= most


def check(root, load, err) -> None:
    for home in [root / "base", *sorted(p for p in (root / "regions").iterdir() if p.is_dir())]:
        trees = 0
        shares: dict = {}
        for path in sorted((home / "plants").glob("*.json")):
            plant = load(path)
            if not isinstance(plant, dict):
                continue
            check_head(path, plant, home.name, err)
            if plant.get("kind") == "tree":
                trees += 1
                check_tree(path, plant, err)
                for how in plant.get("grows", []):
                    if "stand" not in how and "height" not in how and number(how.get("share")):
                        shares[how.get("in")] = shares.get(how.get("in"), 0) + how["share"]
            elif plant.get("kind") == "cover":
                check_cover(path, plant, err)
            else:
                err(path, "kind must be 'tree' or 'cover'")
        if trees > MOST_TREES:
            err(home / "plants", f"{trees} kinds of trees (max {MOST_TREES})")
        for place, share in shares.items():
            if share > 1:
                err(home / "plants", f"those that grow anywhere in '{place}' have shares of {share:.2f} together (max 1)")


def check_head(path, plant: dict, prefix: str, err) -> None:
    if plant.get("id") != f"{prefix}.{path.stem}":
        err(path, f"id must be '{prefix}.{path.stem}'")
    if plant.get("license") not in {"CC-BY-4.0", "CC0-1.0"} or not plant.get("author"):
        err(path, "needs a license (CC-BY-4.0 or CC0-1.0) and an author")
    colors = {"leaf": True, "bark": plant.get("kind") == "tree", "moss": plant.get("shape") in MOSSY}
    for what, needed in colors.items():
        value = plant.get(what)
        if value is None and not needed:
            continue
        if not isinstance(value, list) or len(value) != 2 or not all(isinstance(c, str) and re.fullmatch("[0-9a-f]{6}", c) for c in value):
            err(path, f"{what} must be two colors, in shade and in the sun, as 'rrggbb'")
    if not pair(plant.get("size"), 0.1, 3):
        err(path, "size must be [least, most] from 0.1 to 3")


def check_tree(path, plant: dict, err) -> None:
    if plant.get("shape") not in TREES:
        err(path, f"shape must be one of {sorted(TREES)}")
    for what, most in {"needs": 20, "shade": 12, "trunk": 2}.items():
        if not number(plant.get(what)) or not 0 <= plant[what] <= most:
            err(path, f"{what} must be a number from 0 to {most} (m)")
    # (core/trunks.gd: a thing is in the way, or gives way.)
    if ("solid" in plant) == ("gives" in plant):
        err(path, "needs either solid (what of it stops you) or gives (it gives way)")
    if "solid" in plant and not (isinstance(plant["solid"], list) and len(plant["solid"]) == 2 and all(map(number, plant["solid"])) and 0.1 <= plant["solid"][0] <= 2 and 0.3 <= plant["solid"][1] <= 20):
        err(path, "solid must be [how thick (0.1 to 2 m, from its middle), up to how high (0.3 to 20 m)]")
    if "gives" in plant and not (isinstance(plant["gives"], list) and len(plant["gives"]) == 2 and all(map(number, plant["gives"])) and 0.2 <= plant["gives"][0] <= 2 and 0 <= plant["gives"][1] <= 0.3):
        err(path, "gives must be [how far round it (0.2 to 2 m), what share of its speed it takes a car (0 to 0.3)]")
    if "lies" in plant and not ("solid" in plant and pair(plant["lies"], -6, 6)):
        err(path, "lies must be [from, to] along the plant's x, from -6 to 6 m, on one that is solid")
    outline = plant.get("outline")
    if outline is not None and (len(outline) != RINGS or not all(isinstance(ring, list) and len(ring) == 2 and all(map(number, ring)) and ring[0] >= 0 for ring in outline) or outline[-1][0] != 0):
        err(path, f"outline must be {RINGS} rings from the foot up, [how wide, how high]: two of the trunk, five of the crown, its tip (0 wide)")
    if not 0 <= plant.get("star", 0) < 1:
        err(path, "star must be from 0 to less than 1")
    if not plant.get("grows"):
        err(path, "grows must say where")
    for i, how in enumerate(plant.get("grows", [])):
        where = f"grows[{i}]"
        if how.get("in") not in PLACES:
            err(path, f"{where}.in must be one of {sorted(PLACES)}")
        if not number(how.get("share")) or not 0 < how["share"] <= 1:
            err(path, f"{where}.share must be more than 0 and at most 1")
        for what, span in {"stand": (-1, 1), "height": (-5, 300), "slope": (0, 3)}.items():
            if what in how and not pair(how[what], *span):
                err(path, f"{where}.{what} must be [least, most] from {span[0]} to {span[1]}")


def check_cover(path, plant: dict, err) -> None:
    if plant.get("shape") not in COVERS:
        err(path, f"shape must be one of {sorted(COVERS)}")
    for what, (least, most) in {"apart": (0.5, 20), "reach": (10, 120), "share": (0, 1), "patchy": (0, 1), "clear": (0, 10)}.items():
        if not number(plant.get(what)) or not least <= plant[what] <= most:
            err(path, f"{what} must be a number from {least} to {most}")
            return
    squares = (plant["reach"] * 2 / AHEAD / plant["apart"]) ** 2
    if squares > MOST_SQUARES:
        err(path, f"{squares:.0f} squares to draw (max {MOST_SQUARES}): further apart, or not so far")
    for what, span in RANGES.items():
        if not pair(plant.get(what), *span):
            err(path, f"{what} must be [least, most] from {span[0]} to {span[1]}")
