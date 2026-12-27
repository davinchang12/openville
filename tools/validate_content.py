#!/usr/bin/env python3
"""Validates everything under content/. Runs in CI on every pull request.

Usage: python tools/validate_content.py
Exits with 1 and prints every problem if anything is wrong.
"""
import json
import re
import sys
from pathlib import Path

import validate_games
import validate_animals
import validate_transit
import validate_leads
import validate_people
import validate_plants
import validate_weather
from validate_story import Story, check_strings

ROOT = Path(__file__).resolve().parent.parent / "content"

KNOWN_TAGS = {"pickable", "edible", "vendor", "deliverable", "dropoff", "wearable", "sleep", "wardrobe", "cash", "board", "relic", "somebodys"}
PART_TYPES = {"box", "rounded", "loft", "wheel", "cylinder", "cone", "sphere", "capsule", "prism", "seat", "ring", "helm"}
MATERIALS = {"paint", "lacquer", "concrete", "asphalt", "glass", "window", "light", "metal", "plastic", "wood", "foliage", "cloth", "skin", "rubber", "dark", "sign", "carpaint", "cabin", "gloss", "bars", "net", "plate"}
# What a part of a vehicle can be made of: the finishes in core/car_paint.gd, and lamps.
CARPAINT_FINISHES = {"gloss", "bars", "net", "plate", "carpaint", "plastic", "metal", "glass", "rubber", "dark", "cloth", "wood", "paint", "light", "cabin"}
# Only there: nothing else is drawn with them.
ONLY_WITH_CARPAINT = {"gloss", "bars", "net", "plate"}
# Cross-sections of a skin, and how a wheel's spokes go (PROFILES and STYLES in core/model_faces.gd).
PROFILES = {"soft", "crisp", "square", "low", "hips", "van", "cabin", "cabin_square"}
WHEEL_STYLES = {"star", "twin", "fork", "blade", "slim"}
MARK_SIDES = {"front", "back", "top", "side", "left", "right"}
MARK_ROLES = {"head_lamp", "tail_lamp", "driver_window", "front_bumper", "rear_bumper", "door", "hood"}
ALLOWED_LICENSES = {"CC-BY-4.0", "CC0-1.0"}
MAX_PARTS = 16          # keeps models low-poly and cheap to draw
MAX_SECTIONS = 20       # in one loft
MAX_MARKS = 20          # on one loft
MAX_ITEM_SIZE = 6.0     # meters, any axis
MAX_VEHICLE_SIZE = 12.0
# (All of a vehicle is one mesh, whatever it is made of.)
MAX_VEHICLE_PARTS = 40
MAX_VEHICLE_MARKS = 60
MAX_WEAPON_SIZE = 1.5

errors: list[str] = []


def err(path: Path, message: str) -> None:
    errors.append(f"{path.relative_to(ROOT.parent)}: {message}")


def load(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as e:
        err(path, f"invalid JSON ({e})")
        return None


def check_vec3(path: Path, value, label: str) -> bool:
    if not (isinstance(value, list) and len(value) == 3 and all(isinstance(v, (int, float)) for v in value)):
        err(path, f"{label} must be [x, y, z] numbers")
        return False
    return True


def check_model(path: Path, model, palette: set, max_size: float) -> None:
    vehicle = max_size >= MAX_VEHICLE_SIZE
    if not isinstance(model, dict) or not isinstance(model.get("parts"), list) or not model["parts"]:
        err(path, "model.parts must be a non-empty list")
        return
    parts = model["parts"]
    most = MAX_VEHICLE_PARTS if vehicle else MAX_PARTS
    if len(parts) > most:
        err(path, f"model has {len(parts)} parts (max {most})")
    for i, part in enumerate(parts):
        where = f"model.parts[{i}]"
        if part.get("type", "box") not in PART_TYPES:
            err(path, f"{where}.type must be one of {sorted(PART_TYPES)}")
        if part.get("type") == "loft":
            check_loft(path, part, where, palette, max_size)
        elif check_vec3(path, part.get("size"), f"{where}.size"):
            if any(v <= 0 or v > max_size for v in part["size"]):
                err(path, f"{where}.size values must be between 0 and {max_size} m")
            elif part.get("type") == "rounded" and not (is_number(part.get("radius", 0.05)) and 0 < part.get("radius", 0.05) <= min(part["size"]) / 2):
                err(path, f"{where}.radius must be above 0 and at most half the smallest size")
            elif part.get("type") == "ring":
                if part["size"][0] != part["size"][1]:
                    err(path, f"{where}.size must be [diameter, diameter, depth]")
                if not (is_number(part.get("hole")) and 0 < part["hole"] < part["size"][0]):
                    err(path, f"{where}.hole must be above 0 and less than the ring's diameter")
            elif part.get("type") == "seat":
                if part.get("places", 1) not in (1, 2):
                    err(path, f"{where}.places must be 1 or 2")
                if part["size"][1] < 0.4 or part["size"][2] < 0.3:
                    err(path, f"{where}.size is too small for a seat with a back (0.4 m high, 0.3 m deep)")
                if "shell" in part and part["shell"] not in palette:
                    err(path, f"{where}.shell '{part['shell']}' is not in content/palette.json")
            elif part.get("type") == "wheel":
                if part["size"][1] != part["size"][2]:
                    err(path, f"{where}.size must be [width, diameter, diameter]")
                if "rot" in part:
                    err(path, f"{where}: a wheel has no rot (its axle is the X axis)")
                if not isinstance(part.get("spokes", 5), int) or not 0 <= part.get("spokes", 5) <= 12:
                    err(path, f"{where}.spokes must be a whole number from 0 to 12")
                if part.get("style", "star") not in WHEEL_STYLES:
                    err(path, f"{where}.style must be one of {sorted(WHEEL_STYLES)}")
                if not (is_number(part.get("rim", 0.68)) and 0.4 <= part.get("rim", 0.68) <= 0.85):
                    err(path, f"{where}.rim must be from 0.4 to 0.85 (a share of the wheel)")
                if part.get("inside", "dark") not in palette:
                    err(path, f"{where}.inside '{part['inside']}' is not in content/palette.json")
                if "disc" in part and not (is_number(part["disc"]) and 0.2 <= part["disc"] <= 0.7):
                    err(path, f"{where}.disc must be from 0.2 to 0.7 (a share of the wheel)")
        if not isinstance(part.get("mirror", False), bool):
            err(path, f"{where}.mirror must be true or false")
        if part.get("seen", "close") not in ("close", "further"):
            err(path, f"{where}.seen must be close or further")
        if not isinstance(part.get("driver", False), bool) or (part.get("driver") and "offset" not in part):
            err(path, f"{where}.driver must be true or false, and needs an offset")
        if "offset" in part:
            check_vec3(path, part["offset"], f"{where}.offset")
        if "rot" in part:
            check_vec3(path, part["rot"], f"{where}.rot")
        if part.get("color") not in palette:
            err(path, f"{where}.color '{part.get('color')}' is not in content/palette.json")
        if "material" in part and part["material"] not in MATERIALS:
            err(path, f"{where}.material must be one of {sorted(MATERIALS)}")


def is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def is_points(value, size: int) -> bool:
    return isinstance(value, list) and all(isinstance(p, list) and len(p) == size and all(map(is_number, p)) for p in value)


def check_loft(path: Path, part: dict, where: str, palette: set, max_size: float) -> None:
    sections = part.get("sections")
    if not is_points(sections, 5) or not 2 <= len(sections) <= MAX_SECTIONS:
        err(path, f"{where}.sections must be 2 to {MAX_SECTIONS} of [z, half_low, half_high, y_low, y_high]")
        return
    for a, b in zip(sections, sections[1:]):
        if b[0] <= a[0]:
            err(path, f"{where}.sections must go from front to back: z {b[0]} comes after {a[0]}")
    for s in sections:
        if s[1] < 0 or s[2] < 0 or s[4] <= s[3]:
            err(path, f"{where}.sections: at z {s[0]} the half widths must not be negative, and y_high must be above y_low")
    if sections[-1][0] - sections[0][0] > max_size or any(2 * max(s[1], s[2]) > max_size for s in sections):
        err(path, f"{where} is bigger than {max_size} m")
    if not (is_number(part.get("corner", 0.4)) and 0.05 <= part.get("corner", 0.4) <= 1):
        err(path, f"{where}.corner must be from 0.05 (square) to 1 (round)")
    if part.get("profile", "soft") not in PROFILES:
        err(path, f"{where}.profile must be one of {sorted(PROFILES)}")
    if "lip" in part:
        lip = part["lip"]
        if not (isinstance(lip, list) and len(lip) in (2, 4) and is_number(lip[0]) and is_number(lip[1])) or (len(lip) == 4 and (lip[2] not in palette or lip[3] not in MATERIALS)):
            err(path, f"{where}.lip must be [wide, how far out], or with a color and a material after that")
    points = part.get("points", 16)
    if not (isinstance(points, int) and 8 <= points <= 24 and points % 2 == 0):
        err(path, f"{where}.points must be an even number from 8 to 24")
    if not isinstance(part.get("open", False), bool):
        err(path, f"{where}.open must be true or false")
    if part.get("lining", "dark") not in palette:
        err(path, f"{where}.lining: no color '{part['lining']}' in the palette")
    if "well" in part:
        check_well(path, part["well"], sections, f"{where}.well", palette)
    if not is_points(part.get("arches", []), 3) or any(a[2] <= 0 for a in part.get("arches", [])):
        err(path, f"{where}.arches must be a list of [z, y, radius]")
    marks = part.get("marks", [])
    most = MAX_VEHICLE_MARKS if max_size == MAX_VEHICLE_SIZE else MAX_MARKS
    if not isinstance(marks, list) or len(marks) > most:
        err(path, f"{where}.marks must be a list of at most {most}")
        return
    for k, mark in enumerate(marks):
        check_mark(path, mark, f"{where}.marks[{k}]", palette)


def check_well(path: Path, well: dict, sections: list, where: str, palette: set) -> None:
    """An open hull: how far it is hollowed out (core/model_faces.gd)."""
    if not isinstance(well, dict) or not all(is_number(well.get(key)) for key in ("from", "to", "floor", "wall")):
        err(path, f"{where} needs numbers for from, to, floor and wall")
        return
    if not sections[0][0] < well["from"] < well["to"] < sections[-1][0]:
        err(path, f"{where} must go from front to back inside the sections")
    if not 0 < well["wall"] < min(s[2] for s in sections if well["from"] <= s[0] <= well["to"]):
        err(path, f"{where}.wall must be above 0 and thinner than the hull is wide")
    rim = well.get("rim", [0.1, 0.1, well.get("color"), "wood"])
    if not (isinstance(rim, list) and len(rim) == 4 and is_number(rim[0]) and is_number(rim[1]) and rim[2] in palette and rim[3] in MATERIALS):
        err(path, f"{where}.rim must be [wide, high, color, material]")
    if well.get("color") not in palette or well.get("material") not in MATERIALS:
        err(path, f"{where} needs a color from content/palette.json and a material")


def check_mark(path: Path, mark: dict, where: str, palette: set) -> None:
    if mark.get("from") not in MARK_SIDES:
        err(path, f"{where}.from must be one of {sorted(MARK_SIDES)}")
    shape = mark.get("shape")
    if not is_points(shape, 2) or len(shape) < 2:
        err(path, f"{where}.shape must be the points round a flat shape, or two opposite corners of a rectangle")
    elif len(shape) == 2:
        if shape[0][0] == shape[1][0] or shape[0][1] == shape[1][1]:
            err(path, f"{where}.shape: two points must be opposite corners of a rectangle")
    else:
        turns = [(b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
                 for a, b, c in zip(shape, shape[1:] + shape[:1], shape[2:] + shape[:2])]
        if min(turns) < -1e-9 < 1e-9 < max(turns):
            err(path, f"{where}.shape has a hollow corner: cut it into shapes without one")
    if "depth" in mark and not (is_points([mark["depth"]], 2) and mark["depth"][0] < mark["depth"][1]):
        err(path, f"{where}.depth must be [from, to]")
    if mark.get("color") not in palette:
        err(path, f"{where}.color '{mark.get('color')}' is not in content/palette.json")
    if "material" in mark and mark["material"] not in MATERIALS:
        err(path, f"{where}.material must be one of {sorted(MATERIALS)}")
    if "sunk" in mark and not (is_number(mark["sunk"]) and -0.1 <= mark["sunk"] <= 0.2):
        err(path, f"{where}.sunk must be from -0.1 (out of the skin) to 0.2 m")
    if "role" in mark and mark["role"] not in MARK_ROLES:
        err(path, f"{where}.role must be one of {sorted(MARK_ROLES)}")
    if mark.get("seen", "close") != "close":
        err(path, f"{where}.seen can only be close")
    if not isinstance(mark.get("mirror", False), bool):
        err(path, f"{where}.mirror must be true or false")


def check_vehicle_model(path: Path, d: dict, palette: set) -> None:
    """What a vehicle's model needs besides being a model."""
    model = d.get("model")
    if not isinstance(model, dict) or not isinstance(model.get("parts"), list):
        return
    parts = [p for p in model["parts"] if isinstance(p, dict)]
    marks = [m for p in parts if isinstance(p.get("marks"), list) for m in p["marks"] if isinstance(m, dict)]
    if not d.get("water") and not d.get("air") and not any(p.get("type") == "wheel" for p in parts):
        err(path, "a vehicle on land needs parts of type 'wheel'")
    if "box" in model and not (is_points(model["box"], 3) and len(model["box"]) == 2 and all(a < b for a, b in zip(*model["box"]))):
        err(path, "model.box must be [[x, y, z], [x, y, z]], the lowest corner and the highest")
    painted = [p for p in parts + marks if p.get("material") == "carpaint"]
    if painted:
        for p in parts + marks:
            if "material" in p and p["material"] not in CARPAINT_FINISHES:
                err(path, f"material '{p['material']}' does not go with carpaint (use one of {sorted(CARPAINT_FINISHES)})")
    else:
        for p in parts + marks:
            if p.get("material") in ONLY_WITH_CARPAINT:
                err(path, f"material '{p['material']}' is only for a model with carpaint")
    for paint in d.get("paints", []):
        if paint not in palette:
            err(path, f"paints: '{paint}' is not in content/palette.json")
        if not painted:
            err(path, "paints needs a model with carpaint")
            break
    security = d.get("security")
    if isinstance(security, dict) and security.get("locked") and not any(m.get("role") == "driver_window" for m in marks):
        err(path, "a vehicle that can be locked needs a mark with the role 'driver_window' (the window that is broken)")


def check_common(path: Path, d: dict, prefix: str) -> None:
    item_id = d.get("id", "")
    if not item_id.startswith(prefix + "."):
        err(path, f"id '{item_id}' must start with '{prefix}.'")
    if path.stem != item_id.split(".", 1)[-1]:
        err(path, f"file name should be '{item_id.split('.', 1)[-1]}.json' to match the id")
    name = d.get("name")
    if not isinstance(name, dict) or not name.get("en"):
        err(path, "name must include at least an English ('en') entry")
    if d.get("license") not in ALLOWED_LICENSES:
        err(path, f"license must be one of {sorted(ALLOWED_LICENSES)}")
    if not d.get("author"):
        err(path, "author is required")


# What each field of a vehicle's "handling" may be: (lowest, highest).
HANDLING = {
    "grip_front": (0.3, 3.0),      # g, dry road
    "grip_rear": (0.3, 3.0),
    "weight_front": (0.2, 0.8),    # share of the weight on the front wheels
    "drive_rear": (0.0, 1.0),      # share of the drive at the rear wheels
    "peak_slip": (2.0, 30.0),      # degrees
    "slide_grip": (0.2, 1.0),      # share of grip left once sliding
    "handbrake_grip": (0.0, 1.0),  # share of the rear's grip left with the wheels locked
    "turn_in": (2.0, 40.0),        # rad/s², how fast it takes up a turn
    "soft": (0.0, 3.0),            # how much the body leans on its springs
}

# What each field of "two_wheels" may be.
TWO_WHEELS = {
    "lean": (10.0, 60.0),          # degrees
    "wheelie": (0.0, 2.0),         # how eagerly the front comes up
    "pedal": (0.0, 5.0),           # energy a second (a bicycle)
}


def check_block(path: Path, block, fields: dict, name: str) -> None:
    if not isinstance(block, dict):
        err(path, f"{name} must be an object")
        return
    for key, value in block.items():
        if key not in fields:
            err(path, f"{name}.{key} is not one of its fields ({', '.join(fields)})")
        elif not isinstance(value, (int, float)) or isinstance(value, bool) or not fields[key][0] <= value <= fields[key][1]:
            err(path, f"{name}.{key} must be a number from {fields[key][0]} to {fields[key][1]}")


def check_drive(path: Path, d: dict) -> None:
    """Weight, gears, two wheels, and where people sit."""
    if "mass" in d and not (isinstance(d["mass"], (int, float)) and 5 <= d["mass"] <= 40000):
        err(path, "mass must be a number of kilograms from 5 to 40000")
    gears = d.get("gears")
    if gears is not None and not (isinstance(gears, list) and gears and gears[-1] == 1 and all(a < b for a, b in zip([0] + gears, gears))):
        err(path, "gears must be a rising list of shares of the top speed that ends at 1")
    if "two_wheels" in d:
        check_block(path, d["two_wheels"], TWO_WHEELS, "two_wheels")
    seats = d.get("model", {}).get("seats", []) if isinstance(d.get("model"), dict) else []
    if not (seats == [] or is_points(seats, 3)):
        err(path, "model.seats must be a list of [x, y, z] (the hips of whoever sits there, the driver first)")


# What a workshop fits (content/base/workshop.json), slot by slot.
WORKSHOP = {"grip": (1.0, 1.5), "top_speed": (1.0, 2.0), "pull": (1.0, 2.0), "braking": (1.0, 2.0), "armour": (1.0, 5.0)}


def check_workshop(path: Path, table) -> None:
    if not isinstance(table, dict):
        err(path, "must be an object of slots")
        return
    for slot, parts in table.items():
        if slot.startswith("_"):
            continue
        if not isinstance(parts, list) or not parts:
            err(path, f"{slot} must be a list of parts, the simplest first")
            continue
        for k, part in enumerate(parts):
            where = f"{slot}[{k}]"
            if not isinstance(part.get("name"), dict) or not part["name"].get("en"):
                err(path, f"{where}.name must include at least an English ('en') entry")
            if not isinstance(part.get("price"), int) or part["price"] <= 0:
                err(path, f"{where}.price must be a whole number above 0")
            for key, (low, high) in WORKSHOP.items():
                if key in part and not (isinstance(part[key], (int, float)) and low <= part[key] <= high):
                    err(path, f"{where}.{key} must be a number from {low} to {high}")


def is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def is_numbers(value, count: int) -> bool:
    return isinstance(value, list) and len(value) == count and all(is_number(v) for v in value)


def check_aircraft(path: Path, d: dict) -> None:
    """A vehicle with "air": true flies on its rotors, which the game turns, or, with a
    "plane" block, on its wings (core/plane.gd)."""
    if "plane" in d:
        check_plane(path, d)
        return
    for key in ("rotor", "tail_rotor"):
        if key not in d and not d.get("air"):
            continue
        rotor = d.get(key)
        if not d.get("air"):
            err(path, f"{key} is for a vehicle with \"air\": true")
        elif not isinstance(rotor, dict) or not is_numbers(rotor.get("at"), 3) or not is_number(rotor.get("radius")) or rotor["radius"] <= 0:
            err(path, f"{key} must be {{\"at\": [x, y, z], \"radius\": m}}")


def check_plane(path: Path, d: dict) -> None:
    plane = d["plane"]
    if not d.get("air") or not isinstance(plane, dict):
        err(path, "plane must be an object, on a vehicle with \"air\": true")
        return
    for key, low, high in (("stall", 8, 60), ("thrust", 2, 25), ("glide", 3, 40), ("roll", 0.3, 5)):
        if not is_number(plane.get(key)) or not low <= plane[key] <= high:
            err(path, f"plane.{key} must be a number from {low} to {high}")
    if is_number(plane.get("stall")) and d.get("max_speed", 0) < plane["stall"] * 1.8:
        err(path, "plane.stall is too near max_speed: it would hardly fly")
    if not isinstance(plane.get("propellers"), list) or not plane["propellers"]:
        err(path, "plane.propellers must list at least one")
    else:
        for k, one in enumerate(plane["propellers"]):
            if not isinstance(one, dict) or not is_numbers(one.get("at"), 3) or not is_number(one.get("radius")) or not 0.3 <= one["radius"] <= 3:
                err(path, f"plane.propellers[{k}] must be {{\"at\": [x, y, z], \"radius\": m}}")
            elif one["at"][1] - one["radius"] < 0.1:
                err(path, f"plane.propellers[{k}] would strike the ground")
    wing = plane.get("wing")
    if not isinstance(wing, dict) or not is_numbers(wing.get("at"), 3) or not is_numbers(wing.get("size"), 3):
        err(path, "plane.wing must be {\"at\": [x, y, z], \"size\": [span, thick, deep]}")
    if not isinstance(plane.get("floats", False), bool):
        err(path, "plane.floats must be true or false")


# What each field of a boat's "hull" may be, and which it cannot do without.
HULL = {
    "draft": (0.1, 4.0),           # m of water it needs under it
    "planes_from": (0.0, 20.0),    # m/s (0: never)
    "trim": (0.0, 0.3),            # rad its bow lifts
    "answers": (0.05, 4.0),        # s it takes to swing
    "holds": (0.5, 20.0),          # m/s2 sideways, at most, in a turn
    "grip": (0.3, 6.0),            # 1/s: how soon the keel stops a slide
    "glides": (0.3, 30.0),         # s its way lasts with the engine cut
    "leans": (-0.1, 0.1),          # rad for each m/s2, into the turn (or out of it)
    "rolls": (0.5, 8.0),           # s from side to side and back
    "pitches": (0.5, 8.0),
    "freeboard": (0.1, 3.0),       # m it settles before it is gone
}
HULL_ALSO = {"motors": (0.5, 8.0)}  # m/s under its engine, for one that sails
SUBMARINE = {"depth": (5, 200), "crush": (6, 300), "air": (30, 3600)}


def check_boat(path: Path, d: dict, palette: set) -> None:
    """A vehicle with "water": true has a hull (core/boat.gd), and may go under."""
    if not d.get("water"):
        for key in ("hull", "submarine", "rigging"):
            if key in d:
                err(path, f"{key} is for a vehicle with \"water\": true")
        return
    hull = d.get("hull")
    if not isinstance(hull, dict):
        err(path, "a boat needs a \"hull\" (see CONTRIBUTING.md)")
        return
    check_block(path, {k: v for k, v in hull.items() if k not in ("jet", "astride")}, {**HULL, **HULL_ALSO}, "hull")
    for key in HULL:
        if key not in hull:
            err(path, f"hull.{key} is missing")
    for key in ("jet", "astride"):
        if not isinstance(hull.get(key, False), bool):
            err(path, f"hull.{key} must be true or false")
    if "mass" not in d:
        err(path, "a boat needs its mass: boats push each other by it")
    if "handling" in d:
        err(path, "handling is for wheels: a boat has a hull")
    rigging = d.get("rigging", {})
    if ("motors" in hull) != ("sails" in rigging) or ("sails" in rigging) != ("furled" in rigging):
        err(path, "a boat that sails has hull.motors, rigging.sails and rigging.furled")
    for name, model in rigging.items():
        if name not in ("mast", "sails", "furled"):
            err(path, f"rigging.{name} is not one of its parts (mast, sails, furled)")
        check_model(path, model, palette, MAX_VEHICLE_SIZE)
    sub = d.get("submarine")
    if sub is not None:
        check_block(path, {k: v for k, v in sub.items() if k not in ("hatch", "lamps")}, SUBMARINE, "submarine")
        if not all(key in sub for key in SUBMARINE) or sub["crush"] <= sub["depth"]:
            err(path, "submarine needs depth, a deeper crush, and air")
        if not is_numbers(sub.get("hatch"), 3) or not is_points(sub.get("lamps"), 3):
            err(path, "submarine needs a hatch [x, y, z] and lamps [[x, y, z], ...]")


def check_police_vehicle(path: Path, d: dict) -> None:
    if "light_bar" in d and not is_numbers(d["light_bar"], 2):
        err(path, "light_bar must be [height, z] (m)")
    if "crew" in d:
        crew = d["crew"]
        if not isinstance(crew, dict) or crew.get("role") not in ("officer", "tactical") or not isinstance(crew.get("count"), int) or not 1 <= crew["count"] <= 8:
            err(path, "crew must be {\"role\": \"officer\" or \"tactical\", \"count\": 1 to 8}")


# What stands on a zone's yard, and what being in there is (core/zones.gd, core/crimes.gd).
ZONE_LOOKS = {"base", "customs", "apron"}
ZONE_CRIMES = {"trespass", "trespass_base"}


LESSON_CRAFT_STARTS = {"runway", "air", "stand"}
LESSON_STEPS = {"climb", "rings", "touch_down", "bridge", "set_down", "target", "home"}
LESSON_SCORES = {"run", "off", "time"}


def check_airfield(path: Path, world: dict, vehicles: dict) -> None:
    """An airfield (core/airfield.gd) and the lessons of its school (core/flight_school.gd)."""
    field = world.get("airfield")
    if field is None:
        return
    if field.get("yard") not in world.get("yards", {}):
        err(path, f"world.airfield.yard '{field.get('yard')}' is not in world.yards")
    if not isinstance(field.get("name"), dict) or not field["name"].get("en"):
        err(path, "world.airfield.name needs at least English ('en')")
    for k, plane in enumerate(field.get("planes", [])):
        if plane.get("vehicle") not in vehicles or not vehicles[plane["vehicle"]][1].get("air") or not is_numbers(plane.get("at"), 2):
            err(path, f"world.airfield.planes[{k}] must have a vehicle that flies and \"at\": [x, z]")
    if "goes_over" in field and "plane" not in vehicles.get(field["goes_over"], (None, {}))[1]:
        err(path, "world.airfield.goes_over must be a plane")
    seen = set()
    for k, lesson in enumerate(field.get("lessons", [])):
        where = f"world.airfield.lessons[{k}]"
        if not lesson.get("id") or lesson["id"] in seen:
            err(path, f"{where}.id is missing or used twice")
        seen.add(lesson.get("id"))
        for key in ("name", "brief"):
            if not isinstance(lesson.get(key), dict) or not lesson[key].get("en"):
                err(path, f"{where}.{key} needs at least English ('en')")
        if "vehicle" in lesson and (lesson["vehicle"] not in vehicles or not vehicles[lesson["vehicle"]][1].get("air")):
            err(path, f"{where}.vehicle is not a vehicle that flies")
        if lesson.get("starts") not in LESSON_CRAFT_STARTS:
            err(path, f"{where}.starts must be one of {sorted(LESSON_CRAFT_STARTS)}")
        if not isinstance(lesson.get("steps"), list) or not lesson["steps"]:
            err(path, f"{where}.steps must be a list")
        else:
            for n, step in enumerate(lesson["steps"]):
                if not isinstance(step, dict) or step.get("do") not in LESSON_STEPS:
                    err(path, f"{where}.steps[{n}].do must be one of {sorted(LESSON_STEPS)}")
        if lesson.get("score") not in LESSON_SCORES:
            err(path, f"{where}.score must be one of {sorted(LESSON_SCORES)}")
        medals = lesson.get("medals")
        if not is_numbers(medals, 3) or not medals[0] < medals[1] < medals[2]:
            err(path, f"{where}.medals must be [gold, silver, bronze], less is better")


ROADSIDE_THINGS = {"lay_by", "stall", "bales", "trail", "nothing"}


def check_roadsides(path: Path, tables) -> None:
    """How often what comes beside the country roads (core/roadside.gd)."""
    if not isinstance(tables, dict) or not set(tables) <= {"by_town", "country"}:
        err(path, "world.roadsides must have \"by_town\" and \"country\"")
        return
    for where, shares in tables.items():
        if not isinstance(shares, dict) or not shares or not all(k in ROADSIDE_THINGS and is_number(v) and v > 0 for k, v in shares.items()):
            err(path, f"world.roadsides.{where} must say how often each of {sorted(ROADSIDE_THINGS)} is there, as numbers above 0")


def check_yards(path: Path, world: dict, vehicles: dict, palette: set) -> None:
    """The level yards a region asks for, and what is put on them."""
    yards = world.get("yards", {})
    for yard_id, yard in yards.items():
        if isinstance(yard, dict):
            for one in yard.get("worn", []):
                if not is_numbers(one, 5) or not one[4] > 0:
                    err(path, f"world.yards.{yard_id}.worn must be stretches [x, z, x, z, half the width] in metres from its middle, +z the road")
        if isinstance(yard, dict) and "at" in yard:
            if not is_numbers(yard.get("size"), 2) or not is_numbers(yard["at"], 2) or not is_numbers(yard.get("faces"), 2) or not any(yard["faces"]) or not is_number(yard.get("height")):
                err(path, f"world.yards.{yard_id} must be {{\"size\": [along its front, away from it], \"at\": [x, z], \"faces\": [x, z], \"height\": m}}")
            continue
        if not isinstance(yard, dict) or not is_numbers(yard.get("size"), 2) or not is_numbers(yard.get("from"), 2) or not yard["from"][0] < yard["from"][1]:
            err(path, f"world.yards.{yard_id} must be {{\"size\": [along the road, away from it], \"from\": [nearest, furthest]}} in metres")
    for kind in ("zones", "helipads", "paint_shops", "ranges"):
        for i, place in enumerate(world.get(kind, [])):
            if place.get("yard") not in yards:
                err(path, f"world.{kind}[{i}].yard '{place.get('yard')}' is not in world.yards")
    for i, pad in enumerate(world.get("helipads", [])):
        if pad.get("vehicle") not in vehicles or not vehicles[pad["vehicle"]][1].get("air"):
            err(path, f"world.helipads[{i}].vehicle must be a vehicle with \"air\": true")
    check_airfield(path, world, vehicles)
    for i, zone in enumerate(world.get("zones", [])):
        where = f"world.zones[{i}]"
        if zone.get("look") not in ZONE_LOOKS:
            err(path, f"{where}.look must be one of {sorted(ZONE_LOOKS)}")
        if zone.get("crime") not in ZONE_CRIMES:
            err(path, f"{where}.crime must be one of {sorted(ZONE_CRIMES)}")
        if not isinstance(zone.get("name"), dict) or not zone["name"].get("en"):
            err(path, f"{where}.name must include at least an English ('en') entry")
        for k, parked in enumerate(zone.get("vehicles", [])):
            if parked.get("vehicle") not in vehicles:
                err(path, f"{where}.vehicles[{k}] uses unknown vehicle '{parked.get('vehicle')}'")
            if not is_numbers(parked.get("at"), 2):
                err(path, f"{where}.vehicles[{k}].at must be [x, z]")
            if parked.get("paint", "white") not in palette:
                err(path, f"{where}.vehicles[{k}].paint '{parked['paint']}' is not in content/palette.json")


def check_harbour(path: Path, world: dict, vehicles: dict) -> None:
    """Where boats lie, and what went down off the coast (core/harbour.gd, core/sea_sites.gd)."""
    harbour = world.get("harbour", {})
    berths = [(f"berths[{i}]", berth) for i, berth in enumerate(harbour.get("berths", []))]
    if "lab" in harbour:
        berths.append(("lab", harbour["lab"]))
    for where, berth in berths:
        where = f"world.harbour.{where}"
        if berth.get("vehicle") not in vehicles or not vehicles[berth["vehicle"]][1].get("water"):
            err(path, f"{where}.vehicle must be a vehicle with \"water\": true")
        if "pier" not in berth and not is_numbers(berth.get("block"), 2):
            err(path, f"{where} needs a block [x, z], or \"pier\": metres back from its end")
        if "pier" not in berth and "pontoon" not in berth and not is_number(berth.get("along")):
            err(path, f"{where} needs a pontoon (at a marina) or along, 0 to 1 (at a quay)")
    if "fuel" in harbour and not (is_numbers(harbour["fuel"].get("block"), 2) and isinstance(harbour["fuel"].get("pontoon"), int)):
        err(path, "world.harbour.fuel needs a marina's block [x, z] and a pontoon")
    if "dive_shop" in harbour and not is_number(harbour["dive_shop"].get("pier")):
        err(path, "world.harbour.dive_shop needs \"pier\": metres out from the shore")
    sites = {f"base.{p.stem}" for p in (ROOT / "base" / "sites").glob("*.json")} | {f"{path.parent.name}.{p.stem}" for p in (path.parent / "sites").glob("*.json")}
    for i, place in enumerate(world.get("sea_sites", [])):
        if place.get("site") not in sites:
            err(path, f"world.sea_sites[{i}].site '{place.get('site')}' is not in content/base/sites")
        if not is_numbers(place.get("at"), 2):
            err(path, f"world.sea_sites[{i}].at must be [x, z]")


def check_site(path: Path, d: dict, items: dict, palette: set) -> None:
    """Something on the sea floor worth going down for."""
    if d.get("id") != f"{'base' if path.parent.parent.name == 'base' else path.parent.parent.name}.{path.stem}":
        err(path, "a site's id is its folder's prefix and its file's name")
    check_model(path, d.get("model"), palette, MAX_VEHICLE_SIZE * 2)
    for i, box in enumerate(d.get("solid", [])):
        if not isinstance(box, list) or len(box) < 2 or not is_numbers(box[0], 3) or not is_numbers(box[1], 3):
            err(path, f"solid[{i}] must be [[x, y, z], [width, height, length], turn in degrees]")
    for i, relic in enumerate(d.get("relics", [])):
        if not isinstance(relic, list) or len(relic) != 4 or not is_numbers(relic[1:], 3):
            err(path, f"relics[{i}] must be [item, x, y, z]")
        elif relic[0] not in items or "relic" not in items[relic[0]][1].get("tags", []):
            err(path, f"relics[{i}] '{relic[0]}' is not an item with the tag 'relic'")


def check_handling(path: Path, d: dict) -> None:
    if "handling" not in d:
        return
    handling = d["handling"]
    if d.get("water") or d.get("air"):
        err(path, "boats and aircraft have no handling block (it is for vehicles on wheels)")
        return
    if not isinstance(handling, dict):
        err(path, "handling must be an object")
        return
    for key, value in handling.items():
        if key not in HANDLING:
            err(path, f"handling.{key} is not a handling field ({', '.join(HANDLING)})")
            continue
        low, high = HANDLING[key]
        if not isinstance(value, (int, float)) or isinstance(value, bool) or not low <= value <= high:
            err(path, f"handling.{key} must be a number from {low} to {high}")


def block_range(city: dict) -> tuple:
    """The lowest block of a city, and how many there are each way."""
    plan = city.get("plan")
    if isinstance(plan, dict):
        return tuple(plan.get("first", [0, 0])), (len(plan["columns"]["blocks"]), len(plan["rows"]["blocks"]))
    return (0, 0), (city.get("blocks_x", 3), city.get("blocks_z", 3))


# What a block of a city with a plan can be (core/city_lots.gd MODES), and a building of a row.
BLOCK_MODES = {"rows", "podium", "offices", "villas", "sheds", "yard", "slabs", "park", "plaza", "square", "works", "wheel", "field", "lighthouse"}
ROW_KINDS = {"shop", "hotel", "office", "club", "workshop", "showroom", "bay"}
SHORES = {"beach", "quay", "marina", "verge"}


def check_plan(path: Path, city: dict, palette: set, vehicles: dict) -> None:
    """A city laid out by a plan: its sheet of lines, its districts and what stands where."""
    plan = city["plan"]
    for name in ("columns", "rows"):
        blocks, streets = plan.get(name, {}).get("blocks", []), plan.get(name, {}).get("streets", [])
        if not blocks or len(streets) != len(blocks) + 1:
            err(path, f"city.plan.{name} needs one more street than it has blocks")
            return
    across, down = len(plan["columns"]["blocks"]), len(plan["rows"]["blocks"])
    grid = plan.get("map", [])
    legend = plan.get("legend", {})
    if len(grid) != down or any(len(row) != across for row in grid):
        err(path, f"city.plan.map must be {down} rows of {across} letters")
        return
    districts = city.get("districts", {})
    for letter in sorted(set("".join(grid))):
        meaning = legend.get(letter)
        if not isinstance(meaning, dict) or meaning.get("district") not in districts:
            err(path, f"city.plan.legend.{letter} must name one of the city's districts")
        elif "shore" in meaning and meaning["shore"] not in SHORES:
            err(path, f"city.plan.legend.{letter}.shore must be one of {sorted(SHORES)}")
    for axis, count in (("x", down + 1), ("z", across + 1)):
        bend = plan.get("bend", {}).get(axis)
        if bend is not None and len(bend) != count:
            err(path, f"city.plan.bend.{axis} must have {count} numbers")
    for name, district in districts.items():
        where = f"city.districts.{name}"
        if not isinstance(district.get("name"), dict) or not district["name"].get("en"):
            err(path, f"{where}.name must include at least an English ('en') entry")
        for what in ("people", "cars"):
            table = district.get(what)
            if not (isinstance(table, list) and len(table) == 12 and all(is_number(v) and 0 <= v <= 60 for v in table)):
                err(path, f"{where}.{what} must be twelve numbers from 0 to 60, one for each two hours")
        check_parked(path, f"{where}.parked", district.get("parked"))
        for key in ("shirts", "pants"):
            for color in district.get("dress", {}).get(key, []):
                if color not in palette:
                    err(path, f"{where}.dress.{key}: '{color}' is not in content/palette.json")
        check_worn(path, f"{where}.dress.style", district.get("dress", {}).get("style"))
        if not is_number(district.get("prices", 1)) or not 0.5 <= district.get("prices", 1) <= 3:
            err(path, f"{where}.prices must be how dear its rooms are, 0.5 to 3")
        for vid in district.get("vehicles", []):
            if vid not in vehicles:
                err(path, f"{where}.vehicles uses unknown vehicle '{vid}'")
        for mode in district.get("blocks", {}):
            if mode not in BLOCK_MODES:
                err(path, f"{where}.blocks has unknown '{mode}' (known: {sorted(BLOCK_MODES)})")
        for key in ("row", "seafront"):
            for kind in district.get(key, {}):
                if kind not in ROW_KINDS:
                    err(path, f"{where}.{key} has unknown '{kind}' (known: {sorted(ROW_KINDS)})")
        check_building_looks(path, district.get("buildings", {}))
    first, size = block_range(city)
    named = {f"city.places.{key}": [int(v) for v in key.split(",")] for key in city.get("places", {})}
    named |= {f"city.landmarks {one.get('name')}": one.get("block", [None, None]) for one in city.get("landmarks", [])}
    for where, block in named.items():
        if not all(isinstance(v, int) and f <= v < f + n for v, f, n in zip(block, first, size)):
            err(path, f"{where} is outside the {size[0]} x {size[1]} blocks")
    for key, place in city.get("places", {}).items():
        if place.get("blocks") not in BLOCK_MODES:
            err(path, f"city.places.{key}.blocks must be one of {sorted(BLOCK_MODES)}")


# Weapons (core/weapon.gd): the classes, how each is carried, and what a gun's and a thrown
# weapon's numbers may be: (lowest, highest).
WEAPON_CLASSES = {"melee": {"melee"}, "pistol": {"sidearm"}, "smg": {"long"}, "shotgun": {"long"}, "rifle": {"long"}, "sniper": {"long"}, "launcher": {"long"}, "thrown": {"thrown"}}
AMMO = {"light", "heavy", "shell", "rifle", "canister"}  # core/gunplay.gd MOST_ROUNDS
WEAPON = {"damage": (1, 400), "reach": (0.5, 800), "rate": (0.2, 20)}  # rate: a second
GUN = {
    "pellets": (1, 16), "far_share": (0, 1), "bloom": (0, 10), "bloom_most": (0, 10),
    "magazine": (1, 200), "reload": (0.2, 10), "loudness": (10, 300), "pitch": (0.3, 3),
}
THROWN = {"throw": (3, 30), "blast": (0.5, 20), "most": (1, 50)}


def check_numbers(path: Path, d: dict, fields: dict) -> None:
    for key, (low, high) in fields.items():
        if not is_number(d.get(key)) or not low <= d[key] <= high:
            err(path, f"{key} must be a number from {low} to {high}")


def check_weapon(path: Path, d: dict) -> None:
    kind = d.get("class")
    if kind not in WEAPON_CLASSES:
        err(path, f"class must be one of {sorted(WEAPON_CLASSES)}")
        return
    if d.get("carry") not in WEAPON_CLASSES[kind]:
        err(path, f"a {kind} needs carry {sorted(WEAPON_CLASSES[kind])}")
    if d.get("hold") not in ("one", "two", "throw") or (d.get("hold") == "throw") != (kind == "thrown"):
        err(path, "hold must be 'one' or 'two' (hands), or 'throw' for what is thrown")
    check_numbers(path, d, WEAPON)
    parts = d.get("parts")
    if not isinstance(parts, dict) or set(parts) != {"head", "torso", "limb"} or not all(is_number(v) and 0 < v <= 10 for v in parts.values()):
        err(path, "parts must say what a hit counts for: {\"head\", \"torso\", \"limb\"}, each above 0 and up to 10")
    if not isinstance(d.get("economy", {}).get("price"), int):
        err(path, "a weapon needs economy.price (whole credits)")
    model = d.get("model") if isinstance(d.get("model"), dict) else {}
    finishes = [p.get("material") for p in model.get("parts", []) if isinstance(p, dict)]
    if "carpaint" not in finishes or not set(finishes) <= CARPAINT_FINISHES:
        err(path, f"one part of a weapon must be 'carpaint' and the rest one of {sorted(CARPAINT_FINISHES)}: that draws it in one go")
    if kind == "thrown":
        check_numbers(path, d, THROWN)
        if not {"fuse", "burns", "sticks", "pours"} & set(d):
            err(path, "a thrown weapon needs a fuse (s until it goes off), burns (s the ground burns where it lands), sticks (it is set off) or pours (it is petrol)")
    elif kind != "melee":
        check_numbers(path, d, GUN)
        if d.get("ammo") not in AMMO:
            err(path, f"ammo must be one of {sorted(AMMO)}")
        if not isinstance(d.get("auto"), bool):
            err(path, "auto must be true or false")
        for key in ("spread", "recoil", "range"):
            if not is_points([d.get(key)], 2) or min(d[key]) < 0:
                err(path, f"{key} must be two numbers of 0 or more")
        if is_points([d.get("spread")], 2) and d["spread"][0] > d["spread"][1]:
            err(path, "spread is [aimed and still, from the hip or on the run] in degrees: the first is the smaller")
        if is_points([d.get("range")], 2) and not d["range"][0] < d["range"][1] <= d.get("reach", 0):
            err(path, "range is [whole damage up to, far_share of it from] in m, and no further than reach")
        check_vec3(path, d.get("muzzle"), "muzzle")
        lobs = d.get("lobs", {})
        if (kind == "launcher") != ("lobs" in d) or (lobs and not (is_number(lobs.get("speed")) and is_number(lobs.get("blast")))):
            err(path, "a launcher, and nothing else, has lobs: {\"speed\" (m/s), \"blast\" (m)}")
        for slot, at in d.get("mounts", {}).items():
            if slot not in MOUNTS:
                err(path, f"mounts has unknown '{slot}' (known: {sorted(MOUNTS)})")
            check_vec3(path, at, f"mounts.{slot}")
        if d.get("hold") == "two":
            check_vec3(path, d.get("left_hand"), "left_hand")
        if not (ROOT / str(d.get("sound"))).is_file():
            err(path, f"sound '{d.get('sound')}' not found under content/")


# What can be fitted to a weapon (core/attachments.gd): where, and which of its numbers may
# be multiplied and which set.
MOUNTS = {"muzzle", "sight", "magazine", "under"}
TIMES = {"loudness", "damage", "pitch", "spread", "range", "recoil", "bloom", "magazine", "reload"}
SETS = {"zoom": (5, 60), "volume": (-40, 6), "length": (0, 0.4), "lamp": (4, 40)}


def check_attachment(path: Path, d: dict) -> None:
    if d.get("slot") not in MOUNTS:
        err(path, f"slot must be one of {sorted(MOUNTS)}")
    if not d.get("classes") or not set(d["classes"]) <= set(WEAPON_CLASSES):
        err(path, f"classes must list some of {sorted(WEAPON_CLASSES)}")
    if not isinstance(d.get("price"), int) or d["price"] <= 0:
        err(path, "price must be whole credits")
    if not d.get("times") and not d.get("sets"):
        err(path, "an attachment changes something: times or sets")
    for key, by in d.get("times", {}).items():
        if key not in TIMES or not all(is_number(v) and 0 < v <= 3 for v in (by if isinstance(by, list) else [by])):
            err(path, f"times.{key}: one of {sorted(TIMES)}, by a number above 0 and up to 3")
    for key, value in d.get("sets", {}).items():
        if key == "flash":
            fine = isinstance(value, bool)
        else:
            fine = key in SETS and is_number(value) and SETS[key][0] <= value <= SETS[key][1]
        if not fine:
            err(path, f"sets.{key}: true or false for flash, or one of {SETS}")


def check_home(path: Path, home, city: dict, items: dict) -> None:
    """The player's home: a shophouse in one block of the grid, its bed and wardrobe."""
    if not isinstance(home, dict):
        err(path, "city.home must be an object")
        return
    block = home.get("block")
    first, size = block_range(city)
    if not (isinstance(block, list) and len(block) == 2 and all(isinstance(v, int) and not isinstance(v, bool) for v in block)):
        err(path, "city.home.block must be [x, z] whole numbers")
    elif not all(f <= v < f + n for v, f, n in zip(block, first, size)):
        err(path, f"city.home.block {block} is outside the {size[0]} x {size[1]} grid of blocks")
    for key, tag in (("bed", "sleep"), ("wardrobe", "wardrobe")):
        item_id = home.get(key)
        if item_id not in items:
            err(path, f"city.home.{key} uses unknown item '{item_id}'")
        elif tag not in items[item_id][1].get("tags", []):
            err(path, f"city.home.{key} '{item_id}' needs the '{tag}' tag")
        elif "pickable" in items[item_id][1].get("tags", []):
            err(path, f"city.home.{key} '{item_id}' must not be pickable (it stays where it stands)")


# How a region's streets may be ("city.streets"): along their kerbs, and where they meet.
STREET_KERBS = {"bays", "bays_bikes", "bikes", "bare"}
STREET_MEETINGS = {"asphalt", "slabs", "net", "mural"}
# What a region may choose from for its buildings and sidewalks ("city.buildings").
BUILDING_CHOICES = {
    "facades": {"deco", "arcade", "loft", "modern", "ruko"},          # core/shophouse.gd LOOKS
    "towers": {"balconies", "piers", "stepped"},                      # core/tower.gd LOOKS
    "side_walls": {"windows", "mural", "creeper", "bands"},           # core/side_wall.gd
    "street_trees": {"palm", "shade"},
    "park_trees": {"palm", "shade"},
    "street_furniture": {"bench", "planter", "hydrant", "shelter"},   # core/prop.gd KINDS
}


# What a shop's window can show (core/shop_window.gd WIDE).
WINDOW_GOODS = {
    "arcade", "bar", "barber", "bikes", "boards", "books", "bread", "cafe", "chairs", "clothes", "flowers",
    "glasses", "groceries", "hangers", "ink", "medicine", "music", "noodles", "phones", "pictures", "plants",
    "posters", "pots", "records", "ropes", "shoes", "sweets", "tools", "toys", "treasure", "tyres", "washers",
}


def check_sells(path: Path, city: dict) -> None:
    """What the shops have in their windows: goods there are, for shops there are."""
    sells = city.get("buildings", {}).get("sells", {})
    if not isinstance(sells, dict):
        err(path, "city.buildings.sells must be an object: {shop name: goods}")
        return
    if not sells:
        return
    streets = set(city["buildings"].get("shop_names", []))
    for district in city.get("districts", {}).values():
        streets |= set(district.get("buildings", {}).get("shop_names", []))
    for name in sorted(streets - set(sells)):
        err(path, f"city.buildings.sells does not say what '{name}' has in its window")
    for name in sorted(set(sells) - streets - set(city.get("shops", {})) - set(city.get("rooms", {}))):
        err(path, f"city.buildings.sells has '{name}', which is no shop of this city")
    for name, goods in sells.items():
        if goods not in WINDOW_GOODS:
            err(path, f"city.buildings.sells.{name} is unknown '{goods}' (known: {sorted(WINDOW_GOODS)})")


def check_building_looks(path: Path, buildings: dict) -> None:
    for key, known in BUILDING_CHOICES.items():
        if key not in buildings:
            continue
        chosen = buildings[key]
        if not isinstance(chosen, list) or not chosen:
            err(path, f"city.buildings.{key} must be a list with at least one of {sorted(known)}")
            continue
        for name in chosen:
            if name not in known:
                err(path, f"city.buildings.{key} has unknown '{name}' (known: {sorted(known)})")
    neon = buildings.get("neon_colors", [])
    if not isinstance(neon, list) or not all(isinstance(c, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", c) for c in neon):
        err(path, "city.buildings.neon_colors must be a list of \"#rrggbb\" colors")
    if not isinstance(buildings.get("power_lines", True), bool):
        err(path, "city.buildings.power_lines must be true or false")


def check_parked(path: Path, where: str, table) -> None:
    """How many of a street's bays are taken, for each two hours (core/parked.gd)."""
    if table is not None and not (isinstance(table, list) and len(table) == 12 and all(is_number(v) and 0 <= v <= 100 for v in table)):
        err(path, f"{where} must be twelve numbers from 0 to 100, one for each two hours")


def check_street_paint(path: Path, city: dict) -> None:
    """What a city's streets are painted with (core/street_mesh.gd)."""
    streets = city.get("streets", {})
    for key in ("middle", "bike_lane"):
        if key in streets and not (isinstance(streets[key], str) and re.fullmatch(r"#[0-9a-fA-F]{6}", streets[key])):
            err(path, f"city.streets.{key} must be a \"#rrggbb\" color")
    if not is_number(streets.get("waiting", 0)) or not 0 <= streets.get("waiting", 0) <= 6:
        err(path, "city.streets.waiting must be how deep the box for riders is, 0 to 6 m")
    check_parked(path, "city.streets.parked", streets.get("parked"))
    for name in streets.get("verges", []):
        if name not in city.get("districts", {}):
            err(path, f"city.streets.verges has '{name}', which is no district of this city")
    shares = {"kerbs": (streets.get("kerbs"), STREET_KERBS), "meetings": (streets.get("meetings"), STREET_MEETINGS)}
    for name, theirs in streets.get("districts", {}).items():
        if name not in city.get("districts", {}):
            err(path, f"city.streets.districts has '{name}', which is no district of this city")
        shares[f"districts.{name}"] = (theirs, STREET_MEETINGS)
    for key, (given, known) in shares.items():
        if given is None:
            continue
        if not isinstance(given, dict) or not given or not all(k in known and is_number(v) and v > 0 for k, v in given.items()):
            err(path, f"city.streets.{key} must say how often each of {sorted(known)} is there, as numbers above 0")


def check_plates(path: Path, plates) -> None:
    """What the number plates of a region look like (core/plates.gd): "A" is any letter, "0" any digit."""
    if not isinstance(plates, dict):
        err(path, "plates must be an object")
        return
    form = plates.get("form", "0")
    if not (isinstance(form, str) and re.fullmatch(r"[A0*#]{1,7}", form) and "0" in form):
        err(path, "plates.form must be up to 7 of 'A' (a letter), '0' (a digit), '*' (a sun) and '#' (a leaf)")
    for key in ("ink", "field", "band"):
        if key in plates and not (isinstance(plates[key], str) and re.fullmatch(r"#[0-9a-fA-F]{6}", plates[key])):
            err(path, f"plates.{key} must be a \"#rrggbb\" color")


def check_houses(path: Path, houses, city: dict, items: dict) -> None:
    """Someone else's homes: one in each of these blocks of the grid, locked, some with an
    alarm, and something worth taking inside."""
    if not isinstance(houses, dict):
        err(path, "city.houses must be an object")
        return
    first, size = block_range(city)
    blocks = houses.get("blocks")
    if not isinstance(blocks, list):
        err(path, "city.houses.blocks must be a list of [x, z] blocks")
        blocks = []
    for block in blocks:
        if not (isinstance(block, list) and len(block) == 2 and all(isinstance(v, int) and not isinstance(v, bool) for v in block)):
            err(path, f"city.houses.blocks entry {block} must be [x, z] whole numbers")
        elif not all(f <= v < f + n for v, f, n in zip(block, first, size)):
            err(path, f"city.houses.blocks entry {block} is outside the {size[0]} x {size[1]} grid of blocks")
    alarm = houses.get("alarm", 0.0)
    if not isinstance(alarm, (int, float)) or isinstance(alarm, bool) or not 0 <= alarm <= 1:
        err(path, "city.houses.alarm must be a share between 0 and 1")
    seconds = houses.get("break_in_seconds", 3.0)
    if not isinstance(seconds, (int, float)) or isinstance(seconds, bool) or not 0.5 <= seconds <= 30:
        err(path, "city.houses.break_in_seconds must be between 0.5 and 30")
    stash = houses.get("stash")
    if stash is not None:
        if stash not in items:
            err(path, f"city.houses.stash uses unknown item '{stash}'")
        elif "cash" not in items[stash][1].get("tags", []):
            err(path, f"city.houses.stash '{stash}' needs the 'cash' tag")


# Rooms one walks into (core/room.gd) and clothes (core/clothes.gd).
ROOM_SPOTS = {"sit", "look", "play", "run", "press", "bag", "dance"}
SELLS_DO = {"pass", "song", "teach", "night", "rent"}
PARTS = {"top": "cut", "jacket": "shape", "bottom": "legs", "shoes": None, "hat": "shape", "glasses": "shape"}
SHAPES = {"cut": {"tee", "shirt"}, "legs": {"trousers", "shorts", "skirt", "long_skirt"},
          "hat": {"ball_cap", "beanie", "bucket", "brim"}, "glasses": {"round", "square", "sport"},
          "jacket": {"jacket", "blazer", "denim_jacket"}}
PRINTS = {"stripes", "dots", "checks", "sunset", "leaves"}


def check_clothes(path: Path, d: dict, palette: set) -> None:
    part = d.get("part")
    if part not in PARTS:
        err(path, f"part must be one of {sorted(PARTS)}")
        return
    if not isinstance(d.get("price"), int) or d["price"] <= 0:
        err(path, "price must be a whole number above 0")
    colors = d.get("colors")
    if not isinstance(colors, list) or not colors:
        err(path, "colors must be a list of palette colors")
        colors = []
    for color in colors + [d[k] for k in ("print_color",) if k in d]:
        if color not in palette:
            err(path, f"color '{color}' is not in content/palette.json")
    key = PARTS[part]
    if key and d.get(key) not in SHAPES.get(key, SHAPES.get(part)):
        err(path, f"{key} must be one of {sorted(SHAPES.get(key, SHAPES.get(part)))}")
    if "print" in d and d["print"] not in PRINTS:
        err(path, f"print must be one of {sorted(PRINTS)}")


def check_worn(path: Path, where: str, name) -> None:
    """What people have on somewhere, if a file says it: one of WEARS in core/wardrobe.gd."""
    source = (Path(__file__).resolve().parent.parent / "core" / "wardrobe.gd").read_text()
    known = set(re.findall(r'^\t"(\w+)": \{$', source.split("const WEARS := {")[1].split("\n}")[0], re.M))
    if name is not None and name not in known:
        err(path, f"{where} has unknown '{name}' (known: {sorted(known)})")


def check_room(path: Path, d: dict, palette: set, clothes: dict) -> None:
    kinds = set(re.findall(r"^static func ([a-z]\w*)\(", (Path(__file__).resolve().parent.parent / "core" / "furniture.gd").read_text(), re.M))

    def colors_of(where: str, block: dict) -> None:
        for key, value in block.items():
            if key in ("color", "top", "bottom", "glow", "seats", "dado", "foot", "light", "frame", "body", "seat", "pillow", "card", "name_color") and isinstance(value, str):
                if not (re.fullmatch(r"#[0-9a-fA-F]{6}", value) or value in palette):
                    err(path, f"{where}.{key} '{value}' is neither \"#rrggbb\" nor in content/palette.json")

    check_worn(path, "wardrobe", d.get("wardrobe"))
    for key in ("walls", "floor"):
        colors_of(key, d.get(key, {}))
    if "hours" in d and not is_numbers(d["hours"], 2):
        err(path, "hours must be [from, to]")
    lamps = 0
    for i, piece in enumerate(d.get("pieces", [])):
        where = f"pieces[{i}]"
        if piece.get("put") not in kinds:
            err(path, f"{where}.put '{piece.get('put')}' is not a piece of core/furniture.gd")
        if "by" in piece:
            if piece["by"] not in ("left", "right", "back", "front") or not is_number(piece.get("at")):
                err(path, f"{where} needs \"by\": left, right, back or front, and \"at\": how far along it")
        elif not is_numbers(piece.get("at"), 2):
            err(path, f"{where}.at must be [x, z]")
        colors_of(where, piece)
        lamps += piece.get("put") in ("pendant", "panel", "spotlight", "floor_lamp", "party_lamp", "paper_lamp", "oven", "nightstand", "couch", "kitchen", "fridge", "lift", "pool_table", "screen") or (piece.get("put") == "neon" and "bright" in piece)
    if lamps == 0:
        err(path, "a room needs a lamp")
    for i, who in enumerate(d.get("staff", [])):
        for point in [who.get("at")] + who.get("way", []):
            if not is_numbers(point, 2) and not (isinstance(point, list) and len(point) == 3 and point[0] in ("left", "right")):
                err(path, f"staff[{i}] has a place that is not [x, z]")
        for key in ("shirt", "pants", "cap"):
            if key in who.get("look", {}) and who["look"][key] not in palette:
                err(path, f"staff[{i}].look.{key} is not in content/palette.json")
    for i, lot in enumerate(d.get("guests", [])):
        if lot.get("spot") not in ROOM_SPOTS:
            err(path, f"guests[{i}].spot must be one of {sorted(ROOM_SPOTS)}")
    for i, thing in enumerate(d.get("sells", [])):
        if not isinstance(thing.get("name"), dict) or not thing["name"].get("en") or not isinstance(thing.get("price"), int):
            err(path, f"sells[{i}] needs a name and a price")
        if "does" in thing and thing["does"] not in SELLS_DO:
            err(path, f"sells[{i}].does must be one of {sorted(SELLS_DO)}")
        if not any(k in thing for k in ("does", "energy", "health")):
            err(path, f"sells[{i}] does nothing: energy, health or does")
    for one in d.get("clothes", []):
        if one not in clothes:
            err(path, f"clothes has unknown '{one}'")


def main() -> int:
    palette_raw = load(ROOT / "palette.json") or {}
    palette = {k for k in palette_raw if not k.startswith("_")}

    items: dict[str, tuple[Path, dict]] = {}
    vehicles: dict[str, tuple[Path, dict]] = {}
    weapons: dict[str, tuple[Path, dict]] = {}

    def collect(folder: Path, prefix: str, target: dict, max_size: float) -> None:
        if not folder.is_dir():
            return
        for path in sorted(folder.glob("*.json")):
            d = load(path)
            if not isinstance(d, dict):
                continue
            check_common(path, d, prefix)
            check_model(path, d.get("model"), palette, max_size)
            if d.get("id") in target:
                err(path, f"duplicate id '{d.get('id')}'")
            target[d.get("id")] = (path, d)

    collect(ROOT / "base" / "items", "base", items, MAX_ITEM_SIZE)
    workshop = ROOT / "base" / "workshop.json"
    check_workshop(workshop, load(workshop))
    collect(ROOT / "base" / "vehicles", "base", vehicles, MAX_VEHICLE_SIZE)
    collect(ROOT / "base" / "weapons", "base", weapons, MAX_WEAPON_SIZE)
    kinds_of_weather = validate_weather.check_kinds(ROOT, load, err)
    validate_plants.check(ROOT, load, err)
    region_dirs = sorted(p for p in (ROOT / "regions").iterdir() if p.is_dir())
    for region_dir in region_dirs:
        collect(region_dir / "items", region_dir.name, items, MAX_ITEM_SIZE)
        collect(region_dir / "vehicles", region_dir.name, vehicles, MAX_VEHICLE_SIZE)
        collect(region_dir / "weapons", region_dir.name, weapons, MAX_WEAPON_SIZE)
    attachments: dict[str, tuple[Path, dict]] = {}
    collect(ROOT / "base" / "attachments", "base", attachments, MAX_WEAPON_SIZE)
    for path, d in attachments.values():
        check_attachment(path, d)

    for path, d in weapons.values():
        check_weapon(path, d)

    for site in sorted(ROOT.glob("*/sites/*.json")) + sorted(ROOT.glob("regions/*/sites/*.json")):
        check_site(site, load(site) or {}, items, palette)

    # Item behaviour checks.
    for item_id, (path, d) in items.items():
        tags = d.get("tags", [])
        for tag in tags:
            if tag not in KNOWN_TAGS:
                err(path, f"unknown tag '{tag}' (known: {sorted(KNOWN_TAGS)})")
        if "edible" in tags and not isinstance(d.get("effects", {}).get("energy"), (int, float)):
            err(path, "edible items need effects.energy")
        if "sleep" in tags and not isinstance(d.get("effects", {}).get("sleep_until"), (int, float)):
            err(path, "sleep items need effects.sleep_until (hour of the morning)")
        if "wearable" in tags and not isinstance(d.get("effects", {}).get("outfit", {}).get("shirt"), str):
            err(path, "wearable items need effects.outfit.shirt (a palette color)")
        if "vendor" in tags:
            for product in d.get("vendor", {}).get("sells", []):
                if product not in items:
                    err(path, f"vendor sells unknown item '{product}'")
                elif not isinstance(items[product][1].get("economy", {}).get("price"), (int, float)):
                    err(path, f"'{product}' is sold here but has no economy.price")
        if "relic" in tags and not isinstance(d.get("economy", {}).get("price"), int):
            err(path, "relics need economy.price (what the dive shop gives for one)")
        if "deliverable" in tags and not isinstance(d.get("deliverable", {}).get("reward"), (int, float)):
            err(path, "deliverable items need deliverable.reward")
        if "cash" in tags and not isinstance(d.get("cash", {}).get("amount"), int):
            err(path, "cash items need cash.amount (whole credits)")

    for vehicle_id, (path, d) in vehicles.items():
        for key in ("max_speed", "acceleration", "braking", "steering"):
            if not isinstance(d.get(key), (int, float)) or d[key] <= 0:
                err(path, f"{key} must be a positive number")
        if d.get("max_speed", 0) > (100 if "plane" in d else 60):
            err(path, "max_speed above 60 m/s (100 for a plane) is not allowed")
        if "price" in d and (not isinstance(d["price"], int) or d["price"] <= 0):
            err(path, "price must be a whole number above 0 (what a dealer asks for it)")
        if "seat" in d:
            check_vec3(path, d["seat"], "seat")
        if "grips" in d:
            check_vec3(path, d["grips"], "grips")
        if "rider_visible" in d and not isinstance(d["rider_visible"], bool):
            err(path, "rider_visible must be true or false")
        if "wade_depth" in d and (not isinstance(d["wade_depth"], (int, float)) or d["wade_depth"] <= 0):
            err(path, "wade_depth must be a positive number (m of water the vehicle can drive through)")
        check_handling(path, d)
        check_drive(path, d)
        check_aircraft(path, d)
        check_boat(path, d, palette)
        check_police_vehicle(path, d)
        check_vehicle_model(path, d, palette)
        security = d.get("security", {})
        if not isinstance(security, dict):
            err(path, "security must be an object")
        else:
            for key in ("locked", "alarm"):
                if key in security and (not isinstance(security[key], (int, float)) or not 0 <= security[key] <= 1):
                    err(path, f"security.{key} must be a share from 0 to 1")
            if "break_in_seconds" in security and (not isinstance(security["break_in_seconds"], (int, float)) or security["break_in_seconds"] <= 0):
                err(path, "security.break_in_seconds must be a positive number")
        for key in ("engine_sound", "horn_sound"):
            if key in d and not (ROOT / d[key]).is_file():
                err(path, f"{key} '{d[key]}' not found under content/")

    clothes: dict[str, tuple[Path, dict]] = {}
    rooms: dict[str, tuple[Path, dict]] = {}
    for folder, target in (("clothes", clothes), ("rooms", rooms)):
        for path in sorted((ROOT / "base" / folder).glob("*.json")):
            d = load(path)
            if isinstance(d, dict):
                check_common(path, d, "base")
                target[d.get("id")] = (path, d)
    for path, d in clothes.values():
        check_clothes(path, d, palette)
    for path, d in rooms.values():
        check_room(path, d, palette, clothes)

    # Region checks.
    for region_dir in region_dirs:
        path = region_dir / "region.json"
        region = load(path) if path.exists() else None
        if not isinstance(region, dict):
            err(path, "missing or invalid region.json")
            continue
        if region.get("id") != region_dir.name:
            err(path, f"id must be '{region_dir.name}'")
        currency = region.get("currency", {})
        for key in ("code", "symbol", "credit_value"):
            if key not in currency:
                err(path, f"currency.{key} is required")
        if region.get("driving_side") not in ("left", "right"):
            err(path, "driving_side must be 'left' or 'right'")
        buildings = region.get("city", {}).get("buildings", {})
        check_building_looks(path, buildings)
        check_street_paint(path, region.get("city", {}))
        check_plates(path, region.get("plates", {}))
        check_worn(path, "npc_wardrobe", region.get("npc_wardrobe"))
        colors = list(buildings.get("wall_colors", [])) + list(buildings.get("trim_colors", [])) + region.get("npc_colors", []) + region.get("npc_skins", [])
        colors += [c for c in buildings.get("awning_colors", []) if c != "stripe"]
        for pair in buildings.get("sign_colors", []):
            if not (isinstance(pair, list) and len(pair) == 2):
                err(path, "city.buildings.sign_colors entries must be [background, text] pairs")
                continue
            colors += pair
        for color in colors:
            if color not in palette:
                err(path, f"color '{color}' is not in content/palette.json")
        floors = buildings.get("floors", [1, 3])
        if not (isinstance(floors, list) and len(floors) == 2 and 1 <= floors[0] <= floors[1] <= 6):
            err(path, "city.buildings.floors must be [min, max] between 1 and 6")
        if not buildings.get("shop_names"):
            err(path, "city.buildings.shop_names needs at least one name")
        check_sells(path, region.get("city", {}))
        if isinstance(region.get("city", {}).get("plan"), dict):
            check_plan(path, region["city"], palette, vehicles)
        for kind, table in region.get("world", {}).get("settlements", {}).get("people", {}).items():
            if kind not in ("town", "village") or not (isinstance(table, list) and len(table) == 12 and all(is_number(v) and 0 <= v <= 60 for v in table)):
                err(path, f"world.settlements.people.{kind} must be twelve numbers from 0 to 60, for a 'town' or a 'village'")
        for name, shop in region.get("city", {}).get("shops", {}).items():
            if shop.get("counter", "") and shop["counter"] not in items:
                err(path, f"city.shops.{name}.counter uses unknown item '{shop['counter']}'")
            if shop.get("walk_in") and shop.get("room") not in rooms:
                err(path, f"city.shops.{name} can be walked into and needs a room of content/base/rooms")
            elif shop.get("walk_in"):
                # (What one buys, whoever serves and the hours are the shop's own: core/main.gd.)
                own = [key for key in ("hours", "staff", "guests", "sells", "clothes", "deep") if key in rooms[shop["room"]][1]]
                if own:
                    err(path, f"city.shops.{name}: the room of a shop with a counter has no {', '.join(own)}")
        for name, room in region.get("city", {}).get("rooms", {}).items():
            if room not in rooms:
                err(path, f"city.rooms.{name} is an unknown room '{room}'")
            elif "hours" not in rooms[room][1]:
                err(path, f"city.rooms.{name}: '{room}' needs hours")
        home = region.get("city", {}).get("home")
        if home is not None:
            check_home(path, home, region.get("city", {}), items)
        houses = region.get("city", {}).get("houses")
        if houses is not None:
            check_houses(path, houses, region.get("city", {}), items)
        world = region.get("world")
        if world is not None:
            if not isinstance(world.get("seed"), int):
                err(path, "world.seed must be a whole number")
            if not 1024 <= world.get("size", 0) <= 16384:
                err(path, "world.size must be between 1024 and 16384 meters")
            if not (isinstance(world.get("island_center"), list) and len(world["island_center"]) == 2):
                err(path, "world.island_center must be [x, z]")
            if not 200 <= world.get("island_radius", 0) <= world.get("size", 0) * 0.5:
                err(path, "world.island_radius must be between 200 m and half the world size")
            check_roadsides(path, world.get("roadsides", {}))
            check_yards(path, world, vehicles, palette)
            check_harbour(path, world, vehicles)
            validate_transit.check_region(path, region, err)
        for key in ("car", "van", "heavy", "helicopter", "boat"):
            if key in region.get("police", {}) and region["police"][key] not in vehicles:
                err(path, f"police.{key} is not a vehicle")
        traffic = region.get("traffic", {})
        for vid in traffic.get("vehicles", []):
            if vid not in vehicles:
                err(path, f"traffic uses unknown vehicle '{vid}'")
        for kind, variants in traffic.get("variants", {}).items():
            for vid in [kind] + variants:
                if vid not in vehicles:
                    err(path, f"traffic.variants uses unknown vehicle '{vid}'")
        if not 0 <= region.get("traffic_light_compliance", 1) <= 1:
            err(path, "traffic_light_compliance must be between 0 and 1")
        if not 0 <= traffic.get("count", 0) <= 60:
            err(path, "traffic.count must be between 0 and 60")
        validate_weather.check_climate(path, region, kinds_of_weather, err)
        if not 0 <= region.get("start_time", 12) < 24:
            err(path, "start_time must be an hour between 0 and 24")
        spawns = region.get("spawns", {})
        # A save knows them by their key, or by what they are and where (spawn_key, core/main.gd).
        known = set()
        for spawn in spawns.get("items", []) + spawns.get("vehicles", []):
            pos = spawn.get("pos")
            if not (isinstance(pos, list) and all(isinstance(n, (int, float)) for n in pos) and pos):
                continue  # (said below)
            key = spawn.get("key") or f"{spawn.get('item') or spawn.get('vehicle')}@{pos[0]:.1f},{pos[-1]:.1f}"
            if key in known:
                err(path, f"spawns: two are '{key}' to a save; give one a \"key\" of its own")
            known.add(key)
        for i, spawn in enumerate(spawns.get("items", [])):
            if spawn.get("item") not in items:
                err(path, f"spawns.items[{i}] uses unknown item '{spawn.get('item')}'")
            check_vec3(path, spawn.get("pos"), f"spawns.items[{i}].pos")
        for i, spawn in enumerate(spawns.get("vehicles", [])):
            if spawn.get("vehicle") not in vehicles:
                err(path, f"spawns.vehicles[{i}] uses unknown vehicle '{spawn.get('vehicle')}'")
            check_vec3(path, spawn.get("pos"), f"spawns.vehicles[{i}].pos")

    story = Story(ROOT, load, err, check_model, palette, items, vehicles, weapons)
    leads = 0
    for region_dir in region_dirs:
        story.region(region_dir, load(region_dir / "region.json") or {})
        leads += validate_leads.check(ROOT, region_dir, load, err, vehicles, palette, weapons, story)
    check_strings(ROOT, load, err)

    people = validate_people.check(ROOT, load, err, vehicles, palette)
    games = validate_games.check(ROOT, load, err, vehicles, palette, weapons, check_model)
    people["animals"] = validate_animals.check(ROOT, load, err)
    people["train cars"] = validate_transit.check_trains(ROOT, load, err, check_model, palette)

    people["leads"] = leads

    if errors:
        print(f"Found {len(errors)} problem(s):")
        for e in errors:
            print("  -", e)
        return 1
    print(f"Content OK: {len(items)} items, {len(vehicles)} vehicles, {len(weapons)} weapons, {len(region_dirs)} region(s), {len(palette)} colors, {len(rooms)} rooms, {len(clothes)} clothes, "
          + ", ".join(f"{count} {kind}" for kind, count in (list(people.items()) + list(games.items()) + list(story.counts.items()))) + ".")
    return 0


if __name__ == "__main__":
    sys.exit(main())
