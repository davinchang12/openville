"""What there is to win and to find: content/**/races, pastimes and finds. Called by
tools/validate_content.py.

Places are given by name (core/places.gd, core/town_places.gd). Whether a street is where a
course says it is can only be known in the game: tests/parts/games.gd drives them all.
"""
from pathlib import Path

PLACES = {"shop", "counter", "landmark", "town", "pier", "home", "hall", "at", "node", "block", "gate", "shore", "round", "yard"}
MORE = {"nth", "spot", "offset", "turn", "road", "along", "angle", "out"}
WAYS = {"streets", "country", "water", "straight"}
KINDS = {"car", "motorbike", "bicycle", "boat", "foot", "swim"}


def is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def kind_of(vehicle: dict) -> str:
    """What a vehicle counts as in a race (core/races.gd kind_of)."""
    if vehicle.get("air"):
        return "air"
    if vehicle.get("water"):
        return "boat"
    wheels = vehicle.get("two_wheels")
    return "car" if not wheels else "bicycle" if "pedal" in wheels else "motorbike"


class Games:
    def __init__(self, root: Path, load, err, vehicles: dict, palette: set):
        self.root, self.load, self.err, self.vehicles, self.palette = root, load, err, vehicles, palette

    def check(self) -> dict:
        checks = {"races": self.race}
        counts = {kind: 0 for kind in checks}
        folders = [(self.root / "base", "base")] + [(p, p.name) for p in sorted((self.root / "regions").iterdir()) if p.is_dir()]
        for folder, prefix in folders:
            for kind, how in checks.items():
                for path in sorted((folder / kind).glob("*.json")):
                    d = self.load(path)
                    if not isinstance(d, dict):
                        continue
                    if d.get("id") != f"{prefix}.{path.stem}":
                        self.err(path, f"id must be '{prefix}.{path.stem}', as the file is called")
                    self.words(path, d, "name")
                    how(path, d)
                    counts[kind] += 1
        return counts

    def words(self, path: Path, d: dict, key: str) -> None:
        if not isinstance(d.get(key), dict) or not d[key].get("en"):
            self.err(path, f"{key} must include at least an English ('en') entry")

    def place(self, path: Path, where, what: str) -> None:
        if not isinstance(where, dict) or len(PLACES & where.keys()) != 1 or where.keys() - PLACES - MORE:
            self.err(path, f"{what} must be a place by its name (core/places.gd, core/town_places.gd)")
        elif "offset" in where and (not isinstance(where["offset"], list) or len(where["offset"]) != 3 or not all(map(is_number, where["offset"]))):
            self.err(path, f"{what}.offset must be [right, up, out]")

    def hours(self, path: Path, d: dict) -> None:
        if "hours" in d and (not isinstance(d["hours"], list) or len(d["hours"]) != 2 or not all(is_number(h) and 0 <= h <= 24 for h in d["hours"])):
            self.err(path, "hours must be [from, to] on the clock")

    def look(self, path: Path, look, what: str) -> None:
        for key, value in (look or {}).items():
            if key in ("shirt", "pants", "skin") and value not in self.palette:
                self.err(path, f"{what}.look.{key} '{value}' is not in content/palette.json")

    def race(self, path: Path, d: dict) -> None:
        self.words(path, d, "about")
        self.hours(path, d)
        self.place(path, d.get("start"), "start")
        for key in ("fee", "prize"):
            if not is_number(d.get(key, 0)) or d.get(key, 0) < 0:
                self.err(path, f"{key} must be a sum of money")
        legs = d.get("legs", [])
        if not legs:
            self.err(path, "legs must have at least one")
        for i, leg in enumerate(legs):
            if leg.get("by") not in KINDS or leg.get("way") not in WAYS:
                self.err(path, f"legs[{i}] needs 'by' (one of {sorted(KINDS)}) and 'way' (one of {sorted(WAYS)})")
            if len(leg.get("through", [])) < 2:
                self.err(path, f"legs[{i}].through needs at least two places")
            for k, where in enumerate(leg.get("through", [])):
                self.place(path, where, f"legs[{i}].through[{k}]")
        by = [leg.get("by") for leg in legs]
        lent = d.get("lends")
        if lent is not None and lent not in self.vehicles:
            self.err(path, f"lends unknown vehicle '{lent}'")
        elif lent is None and set(by) - {"foot", "swim"}:
            self.err(path, "lends must say what whoever comes on foot gets")
        elif lent is not None and kind_of(self.vehicles[lent][1]) not in by:
            self.err(path, f"lends '{lent}', which none of its legs is done in")
        rivals = d.get("rivals", [])
        if not 1 <= len(rivals) <= 5:
            self.err(path, "rivals must be 1 to 5")
        for i, rival in enumerate(rivals):
            if not rival.get("name") or not is_number(rival.get("nerve")) or not 0.5 <= rival["nerve"] <= 1.0:
                self.err(path, f"rivals[{i}] needs a name and a nerve from 0.5 to 1")
            vehicle = rival.get("vehicle", lent)
            if by and by[0] not in ("foot", "swim"):
                if vehicle not in self.vehicles or kind_of(self.vehicles[vehicle][1]) != by[0]:
                    self.err(path, f"rivals[{i}].vehicle '{vehicle}' is no {by[0]}")
                elif rival.get("paint") and rival["paint"] not in self.vehicles[vehicle][1].get("paints", []):
                    self.err(path, f"rivals[{i}].paint '{rival['paint']}' is none of that vehicle's")
            self.look(path, rival.get("look"), f"rivals[{i}]")


def check(root: Path, load, err, vehicles: dict, palette: set) -> dict:
    return Games(root, load, err, vehicles, palette).check()
