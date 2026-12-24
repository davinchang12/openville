"""Checks what runs to a timetable: a region's `world.railway` and `world.buses`, and the
cars of the trains in content/base/trains (docs/plans/mechanics-parity.md 7.5, 7.6).
Called by validate_content.py."""
import math

MAX_CAR_SIZE = 17.0
STATION_APART = 250.0


def _number(v) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _place(v) -> bool:
    return isinstance(v, list) and len(v) == 2 and all(_number(n) for n in v)


def _named(v) -> bool:
    return (isinstance(v, str) and v != "") or (isinstance(v, dict) and bool(v.get("en")) and bool(v.get("id")))


def _hours(path, err, where, cfg) -> None:
    people = cfg.get("people")
    if not (isinstance(people, list) and len(people) == 12 and all(_number(n) and 0 <= n <= 12 for n in people)):
        err(path, f"{where}.people must be 12 numbers, one for each two hours, 0 to 12")


def _pace(path, err, where, cfg, fastest) -> None:
    for key, least, most in (("speed", 3, fastest), ("gain", 0.3, 2), ("stands", 8, 60), ("every", 0.5, 12)):
        if key in cfg and not (_number(cfg[key]) and least <= cfg[key] <= most):
            err(path, f"{where}.{key} must be between {least} and {most}")


def check_region(path, region: dict, err) -> None:
    world = region.get("world") or {}
    rails = world.get("railway")
    if rails is not None:
        where = "world.railway"
        way = rails.get("way")
        if not (isinstance(way, list) and len(way) >= 4 and all(_place(p) for p in way)):
            err(path, f"{where}.way must be a list of at least four [x, z]")
            return
        half = world.get("size", 0) / 2
        center = world.get("island_center", [0, 0])
        for p in way:
            if any(abs(p[k] - center[k]) > half - 50 for k in (0, 1)):
                err(path, f"{where}.way leaves the map at {p}")
        for p in rails.get("over", []):
            if not _place(p):
                err(path, f"{where}.over must be [x, z] places")
        stations = rails.get("stations", [])
        towns = set(world.get("settlements", {}).get("town_names", []) + world.get("settlements", {}).get("village_names", []) + [""])
        if len(stations) < 2:
            err(path, f"{where} needs at least two stations")
        for i, station in enumerate(stations):
            if not isinstance(station.get("name"), str) or not _place(station.get("at")):
                err(path, f"{where}.stations[{i}] needs a name and at: [x, z]")
                continue
            if station.get("town") not in towns:
                err(path, f"{where}.stations[{i}].town must be one of the region's settlements, or \"\" for the city")
            if min(_off(station["at"], a, b) for a, b in zip(way, way[1:])) > 25:
                err(path, f"{where}.stations[{i}] is more than 25 m from the line")
            if i and _place(stations[i - 1].get("at")) and math.dist(station["at"], stations[i - 1]["at"]) < STATION_APART:
                err(path, f"{where}.stations[{i}] is less than {STATION_APART:.0f} m from the one before")
        _pace(path, err, where, rails, 40)
        _hours(path, err, where, rails)
        for key in ("fare", "fine"):
            if not (isinstance(rails.get(key), int) and rails[key] > 0):
                err(path, f"{where}.{key} must be a whole number above 0")
    buses = world.get("buses")
    if buses is not None:
        if not (isinstance(buses.get("fare"), int) and buses["fare"] > 0):
            err(path, "world.buses.fare must be a whole number above 0")
        _hours(path, err, "world.buses", buses)
        for i, line in enumerate(buses.get("lines", [])):
            where = f"world.buses.lines[{i}]"
            if not _named(line.get("name")):
                err(path, f"{where}.name must be {{\"en\", \"id\"}}")
            _pace(path, err, where, line, 16)
            stops = line.get("stops", [])
            if len(stops) < 2:
                err(path, f"{where} needs at least two stops")
            for k, stop in enumerate(stops):
                if not _named(stop.get("name")) or not _place(stop.get("at")):
                    err(path, f"{where}.stops[{k}] needs a name and at: [x, z]")


def _off(p, a, b) -> float:
    ab = (b[0] - a[0], b[1] - a[1])
    long = ab[0] ** 2 + ab[1] ** 2
    t = 0 if long == 0 else max(0, min(1, ((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / long))
    return math.dist(p, (a[0] + ab[0] * t, a[1] + ab[1] * t))


def check_trains(root, load, err, check_model, palette: set) -> int:
    found = sorted((root / "base" / "trains").glob("*.json"))
    for path in found:
        car = load(path) or {}
        if car.get("id") != f"base.{path.stem}":
            err(path, "a car's id is \"base.\" and its file's name")
        check_model(path, car.get("model"), palette, MAX_CAR_SIZE)
        doors = car.get("doors")
        if not (isinstance(doors, list) and len(doors) == 2 and all(_number(z) for z in doors)):
            err(path, "doors must be two places along the car (m)")
        if not _number(car.get("mass")) or car["mass"] <= 0:
            err(path, "mass must be a number above 0")
        for key in ("license", "author", "name"):
            if not car.get(key):
                err(path, f"needs \"{key}\"")
    return len(found)
