"""Checks the people one can play (content/regions/<region>/leads/, core/leads.gd). Called by
tools/validate_content.py.

A lead has the same id as their file in people/, which says who they are; this one says what
they begin with and what their day is like.
"""
import re
from pathlib import Path

from validate_people import CORE, check_known, check_pose, is_number, poses

FIELDS = {"id", "order", "ability", "build", "wears", "hair", "money", "weapons", "rounds", "skills", "flat", "home", "car", "day", "license", "author"}
PARTS = {"top", "jacket", "bottom", "shoes", "hat", "glasses"}
ENTRY = {"from", "at", "to", "pose", "inside", "does", "says"}
# Places that only core/town_places.gd knows, beside those of a mission.
LAND = {"node", "block", "gate", "shore", "kerb", "coast", "round", "yard"}


def names_in(script: str, name: str) -> set:
    """The strings of a constant list, or the keys of a constant table, in a script."""
    text = (CORE / script).read_text(encoding="utf-8")
    found = re.search(r"^const %s\b[^=]*= ?(.*?)(?=^\S)" % name, text + "\nend", re.S | re.M)
    if not found:
        raise SystemExit(f"tools/validate_leads.py: no {name} in core/{script}")
    body = found.group(1)
    return set(re.findall(r'"(\w+)":', body)) if body.startswith("{") else set(re.findall(r'"(\w+)"', body))


def check(root: Path, region: Path, load, err, vehicles: dict, palette: set, weapons: dict, story) -> int:
    """One region's, right after `story` has read that region's shops and people."""
    clothes = {}
    for path in sorted((root / "base" / "clothes").glob("*.json")):
        d = load(path) or {}
        clothes[d.get("id")] = d
    known = {"poses": poses()}
    skills = names_in("skills.gd", "ALL")
    abilities = names_in("skills.gd", "ABILITIES")
    cuts, colors, beards = (names_in("clothes.gd", name) for name in ("CUTS", "HAIR_COLORS", "BEARDS"))
    leads = []
    for path in sorted((region / "leads").glob("*.json")):
        d = load(path)
        if not isinstance(d, dict):
            continue
        leads.append((path, d))
        check_known(path, d, FIELDS, "", err)
        if d.get("id") != f"{region.name}.{path.stem}":
            err(path, f"id must be '{region.name}.{path.stem}', as the file is called")
        if d.get("license") not in ("CC-BY-4.0", "CC0-1.0") or not d.get("author"):
            err(path, "license and author are required")
        person = load(region / "people" / path.name) if (region / "people" / path.name).exists() else None
        if not person or "letter" not in person or "hello" not in person:
            err(path, "needs a file of the same name in people/, with a letter and a hello")
        if d.get("ability") not in abilities:
            err(path, f"ability must be one of {sorted(abilities)}")
        for part, piece in d.get("wears", {}).items():
            made, _, color = piece.partition(":")
            if clothes.get(made, {}).get("part") != part or color not in clothes[made].get("colors", []):
                err(path, f"wears.{part}: there is no '{piece}'")
        if "wears" in d and not {"top", "bottom", "shoes"} <= set(d["wears"]) <= PARTS:
            err(path, "wears needs a top, a bottom and shoes")
        hair = d.get("hair", {"cut": "curls", "color": "dark", "beard": "none"})
        if hair.get("cut") not in cuts or hair.get("color") not in colors or hair.get("beard") not in beards:
            err(path, "hair must be a cut, a color and a beard of core/clothes.gd")
        build = d.get("build", {})
        check_known(path, build, {"woman", "size", "weight"}, "build.", err)
        if not (0.88 <= build.get("size", 1.0) <= 1.1 and -1 <= build.get("weight", 0) <= 1.25):
            err(path, "build.size must be from 0.88 to 1.1 and weight from -1 to 1.25")
        for weapon in d.get("weapons", []):
            if weapon not in weapons:
                err(path, f"weapons: there is no '{weapon}'")
        for skill, amount in d.get("skills", {}).items():
            if skill not in skills or not is_number(amount) or not 0 <= amount <= 400:
                err(path, f"skills.{skill} must be a skill of core/skills.gd and from 0 to 400")
        if not (isinstance(d.get("money", 0), int) and 0 <= d.get("money", 0) <= 5000):
            err(path, "money must be a whole number up to 5000")
        car = d.get("car")
        if car and (car.get("vehicle") not in vehicles or car.get("paint") not in palette):
            err(path, "car needs a vehicle and a paint of content/palette.json")
        _places(path, d.get("home"), "home", err, story)
        _day(path, d, known, err, story)
    orders = [d.get("order") for _, d in leads]
    if leads and sorted(orders) != list(range(1, len(leads) + 1)):
        err(leads[0][0], f"the leads of a region are in the order 1, 2, ...: here {orders}")
    return len(leads)


def _places(path: Path, places, where: str, err, story) -> None:
    """A list of places: the first of them that there is, is meant."""
    if not isinstance(places, list) or not places:
        err(path, f"{where} must be a list of places")
        return
    for k, place in enumerate(places):
        if isinstance(place, dict) and LAND & set(place):
            for key in set(place) - LAND - {"offset", "turn", "along", "side", "inland", "angle", "out"}:
                err(path, f"{where}[{k}] has an unknown '{key}'")
        else:
            story.spot(path, place, f"{where}[{k}]")


def _day(path: Path, d: dict, known: dict, err, story) -> None:
    day = d.get("day") or [{}]
    hours = [entry.get("from") for entry in day]
    if hours[0] != 0 or not all(is_number(h) and 0 <= h < 24 for h in hours) or sorted(set(hours)) != hours:
        err(path, "day must begin at 0 and go on by the hour, up to 24")
    for k, entry in enumerate(day):
        where = f"day[{k}]."
        check_known(path, entry, ENTRY, where, err)
        _places(path, entry.get("at"), where + "at", err, story)
        story.text(path, entry.get("does"), where + "does")
        if "says" in entry:
            story.text(path, entry["says"], where + "says")
        elif not entry.get("inside") and "to" not in entry:
            err(path, f"{where}says: they are met there, and have nothing to say")
        check_pose(path, entry.get("pose", "stand"), known, where + "pose", err)
        if "to" in entry:
            _places(path, entry["to"], where + "to", err, story)
            if "car" not in d:
                err(path, f"{where}to: nobody drives there without a car")
