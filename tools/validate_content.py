#!/usr/bin/env python3
"""Validates everything under content/. Runs in CI on every pull request.

Usage: python tools/validate_content.py
Exits with 1 and prints every problem if anything is wrong.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "content"

KNOWN_TAGS = {"pickable", "edible", "vendor", "deliverable", "dropoff", "wearable", "sleep", "wardrobe", "cash"}
PART_TYPES = {"box", "cylinder", "cone", "sphere", "capsule", "prism"}
MATERIALS = {"paint", "lacquer", "concrete", "asphalt", "glass", "window", "light", "metal", "plastic", "wood", "foliage", "cloth", "skin", "rubber", "dark", "sign"}
ALLOWED_LICENSES = {"CC-BY-4.0", "CC0-1.0"}
MAX_PARTS = 16          # keeps models low-poly and cheap to draw
MAX_ITEM_SIZE = 6.0     # meters, any axis
MAX_VEHICLE_SIZE = 8.0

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
    if not isinstance(model, dict) or not isinstance(model.get("parts"), list) or not model["parts"]:
        err(path, "model.parts must be a non-empty list")
        return
    parts = model["parts"]
    if len(parts) > MAX_PARTS:
        err(path, f"model has {len(parts)} parts (max {MAX_PARTS})")
    for i, part in enumerate(parts):
        where = f"model.parts[{i}]"
        if part.get("type", "box") not in PART_TYPES:
            err(path, f"{where}.type must be one of {sorted(PART_TYPES)}")
        if check_vec3(path, part.get("size"), f"{where}.size"):
            if any(v <= 0 or v > max_size for v in part["size"]):
                err(path, f"{where}.size values must be between 0 and {max_size} m")
        if "offset" in part:
            check_vec3(path, part["offset"], f"{where}.offset")
        if "rot" in part:
            check_vec3(path, part["rot"], f"{where}.rot")
        if part.get("color") not in palette:
            err(path, f"{where}.color '{part.get('color')}' is not in content/palette.json")
        if "material" in part and part["material"] not in MATERIALS:
            err(path, f"{where}.material must be one of {sorted(MATERIALS)}")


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
}


def check_handling(path: Path, d: dict) -> None:
    if "handling" not in d:
        return
    handling = d["handling"]
    if d.get("water"):
        err(path, "boats have no handling block (it is for vehicles on wheels)")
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


def check_home(path: Path, home, city: dict, items: dict) -> None:
    """The player's home: a shophouse in one block of the grid, its bed and wardrobe."""
    if not isinstance(home, dict):
        err(path, "city.home must be an object")
        return
    block = home.get("block")
    size = (city.get("blocks_x", 3), city.get("blocks_z", 3))
    if not (isinstance(block, list) and len(block) == 2 and all(isinstance(v, int) and not isinstance(v, bool) for v in block)):
        err(path, "city.home.block must be [x, z] whole numbers")
    elif not all(0 <= v < n for v, n in zip(block, size)):
        err(path, f"city.home.block {block} is outside the {size[0]} x {size[1]} grid of blocks")
    for key, tag in (("bed", "sleep"), ("wardrobe", "wardrobe")):
        item_id = home.get(key)
        if item_id not in items:
            err(path, f"city.home.{key} uses unknown item '{item_id}'")
        elif tag not in items[item_id][1].get("tags", []):
            err(path, f"city.home.{key} '{item_id}' needs the '{tag}' tag")
        elif "pickable" in items[item_id][1].get("tags", []):
            err(path, f"city.home.{key} '{item_id}' must not be pickable (it stays where it stands)")


# What a region may choose from for its buildings and sidewalks ("city.buildings").
BUILDING_CHOICES = {
    "facades": {"deco", "arcade", "loft", "modern", "ruko"},          # core/shophouse.gd LOOKS
    "towers": {"balconies", "piers", "stepped"},                      # core/tower.gd LOOKS
    "side_walls": {"windows", "mural", "creeper", "bands"},           # core/side_wall.gd
    "street_trees": {"palm", "shade"},
    "park_trees": {"palm", "shade"},
    "street_furniture": {"bench", "planter", "hydrant", "shelter"},   # core/prop.gd KINDS
}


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


def check_houses(path: Path, houses, city: dict, items: dict) -> None:
    """Someone else's homes: one in each of these blocks of the grid, locked, some with an
    alarm, and something worth taking inside."""
    if not isinstance(houses, dict):
        err(path, "city.houses must be an object")
        return
    size = (city.get("blocks_x", 3), city.get("blocks_z", 3))
    blocks = houses.get("blocks")
    if not isinstance(blocks, list):
        err(path, "city.houses.blocks must be a list of [x, z] blocks")
        blocks = []
    for block in blocks:
        if not (isinstance(block, list) and len(block) == 2 and all(isinstance(v, int) and not isinstance(v, bool) for v in block)):
            err(path, f"city.houses.blocks entry {block} must be [x, z] whole numbers")
        elif not all(0 <= v < n for v, n in zip(block, size)):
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


def main() -> int:
    palette_raw = load(ROOT / "palette.json") or {}
    palette = {k for k in palette_raw if not k.startswith("_")}

    items: dict[str, tuple[Path, dict]] = {}
    vehicles: dict[str, tuple[Path, dict]] = {}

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
    collect(ROOT / "base" / "vehicles", "base", vehicles, MAX_VEHICLE_SIZE)
    region_dirs = sorted(p for p in (ROOT / "regions").iterdir() if p.is_dir())
    for region_dir in region_dirs:
        collect(region_dir / "items", region_dir.name, items, MAX_ITEM_SIZE)
        collect(region_dir / "vehicles", region_dir.name, vehicles, MAX_VEHICLE_SIZE)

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
        if "deliverable" in tags and not isinstance(d.get("deliverable", {}).get("reward"), (int, float)):
            err(path, "deliverable items need deliverable.reward")
        if "cash" in tags and not isinstance(d.get("cash", {}).get("amount"), int):
            err(path, "cash items need cash.amount (whole credits)")

    for vehicle_id, (path, d) in vehicles.items():
        for key in ("max_speed", "acceleration", "braking", "steering"):
            if not isinstance(d.get(key), (int, float)) or d[key] <= 0:
                err(path, f"{key} must be a positive number")
        if d.get("max_speed", 0) > 60:
            err(path, "max_speed above 60 m/s is not allowed")
        if "seat" in d:
            check_vec3(path, d["seat"], "seat")
        if "rider_visible" in d and not isinstance(d["rider_visible"], bool):
            err(path, "rider_visible must be true or false")
        if "wade_depth" in d and (not isinstance(d["wade_depth"], (int, float)) or d["wade_depth"] <= 0):
            err(path, "wade_depth must be a positive number (m of water the vehicle can drive through)")
        check_handling(path, d)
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
        traffic = region.get("traffic", {})
        for vid in traffic.get("vehicles", []):
            if vid not in vehicles:
                err(path, f"traffic uses unknown vehicle '{vid}'")
        if not 0 <= region.get("traffic_light_compliance", 1) <= 1:
            err(path, "traffic_light_compliance must be between 0 and 1")
        if not 0 <= traffic.get("count", 0) <= 60:
            err(path, "traffic.count must be between 0 and 60")
        if not 0 <= region.get("start_time", 12) < 24:
            err(path, "start_time must be an hour between 0 and 24")
        spawns = region.get("spawns", {})
        for i, spawn in enumerate(spawns.get("items", [])):
            if spawn.get("item") not in items:
                err(path, f"spawns.items[{i}] uses unknown item '{spawn.get('item')}'")
            check_vec3(path, spawn.get("pos"), f"spawns.items[{i}].pos")
        for i, spawn in enumerate(spawns.get("vehicles", [])):
            if spawn.get("vehicle") not in vehicles:
                err(path, f"spawns.vehicles[{i}] uses unknown vehicle '{spawn.get('vehicle')}'")
            check_vec3(path, spawn.get("pos"), f"spawns.vehicles[{i}].pos")

    # UI strings: every language must only use keys that English defines.
    strings = load(ROOT / "ui" / "strings.json") or {}
    english = set(strings.get("en", {}))
    for lang, table in strings.items():
        if lang.startswith("_"):
            continue
        for key in table:
            if key not in english:
                err(ROOT / "ui" / "strings.json", f"'{lang}.{key}' has no English version")

    if errors:
        print(f"Found {len(errors)} problem(s):")
        for e in errors:
            print("  -", e)
        return 1
    print(f"Content OK: {len(items)} items, {len(vehicles)} vehicles, {len(region_dirs)} region(s), {len(palette)} colors.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
