"""What there is to win and to find: content/**/races, range, pastimes, finds and jumps. Called by
tools/validate_content.py.

Places are given by name (core/places.gd, core/town_places.gd). Whether a street is where a
course says it is can only be known in the game: tests/parts/games.gd drives them all.
"""
from pathlib import Path

PLACES = {"shop", "counter", "landmark", "town", "pier", "home", "hall", "at", "node", "block", "gate", "shore", "round", "yard", "kerb", "coast"}
MORE = {"nth", "spot", "offset", "turn", "road", "along", "angle", "out", "side", "inland"}
WAYS = {"streets", "country", "water", "straight", "air"}
PASTIMES = {"darts", "hoops", "arms", "fishing", "golf"}
KINDS = {"car", "motorbike", "bicycle", "boat", "foot", "swim", "plane", "helicopter"}
ALOFT = {"plane", "helicopter"}
LOWEST = 12  # m: a ring any lower stands in the ground (core/races.gd FLAGS)


def is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def kind_of(vehicle: dict) -> str:
    """What a vehicle counts as in a race (core/races.gd kind_of)."""
    if vehicle.get("air"):
        return "plane" if "plane" in vehicle else "helicopter"
    if vehicle.get("water"):
        return "boat"
    wheels = vehicle.get("two_wheels")
    return "car" if not wheels else "bicycle" if "pedal" in wheels else "motorbike"


class Games:
    def __init__(self, root: Path, load, err, vehicles: dict, palette: set, weapons: dict, check_model):
        self.root, self.load, self.err, self.vehicles, self.palette = root, load, err, vehicles, palette
        self.weapons, self.check_model = weapons, check_model

    def check(self) -> dict:
        checks = {"races": self.race, "range": self.range, "pastimes": self.pastime, "finds": self.find, "jumps": self.jump}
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
            if (leg.get("way") == "air") != (leg.get("by") in ALOFT):
                self.err(path, f"legs[{i}] goes by 'air' if it is flown, and only then")
            elif leg.get("way") == "air":
                if len(legs) > 1:
                    self.err(path, "a race in the air has one leg: nobody lands to change")
                for k, where in enumerate(leg.get("through", [])):
                    up = (where.get("offset") or [0, 0, 0])[1] if isinstance(where, dict) else 0
                    if not is_number(up) or up < LOWEST:
                        self.err(path, f"legs[{i}].through[{k}] needs an offset at least {LOWEST} m up")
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


    def range(self, path: Path, d: dict) -> None:
        weapon = self.weapons.get(d.get("weapon"), (None, {}))[1]
        if weapon.get("class") != d.get("class") or not weapon.get("magazine"):
            self.err(path, "weapon must be a gun of the 'class' the course is for")
        if not isinstance(d.get("lane"), int) or not 0 <= d["lane"] <= 4:
            self.err(path, "lane must be 0 to 4")
        for key in ("far", "stays"):
            if not isinstance(d.get(key), list) or len(d[key]) != 2 or not all(map(is_number, d[key])):
                self.err(path, f"{key} must be [at first, at last]")
        if not d.get("kinds") or set(d["kinds"]) - {"pop", "move", "swing"}:
            self.err(path, "kinds must be out of pop, move and swing")
        medals = d.get("medals", {})
        if not 0 < medals.get("bronze", 0) < medals.get("silver", 0) < medals.get("gold", 0) <= d.get("plates", 0) * 10:
            self.err(path, "medals must rise from bronze to gold, and gold be within ten points a plate")

    def pastime(self, path: Path, d: dict) -> None:
        for key in ("about", "how"):
            self.words(path, d, key)
        self.hours(path, d)
        self.place(path, d.get("at"), "at")
        if d.get("rules") not in PASTIMES:
            self.err(path, f"rules must be one of {sorted(PASTIMES)}")
        if not d.get("stakes") or not all(isinstance(s, int) and s > 0 for s in d["stakes"]):
            self.err(path, "stakes must be sums of money")
        rival = d.get("rival", {})
        if not is_number(rival.get("skill")) or not 0 <= rival["skill"] <= 1:
            self.err(path, "rival.skill must be 0 to 1")
        self.words(path, rival, "name")
        self.look(path, rival.get("look"), "rival")
        if (d.get("rules") == "fishing") != bool(d.get("fish")):
            self.err(path, "fishing has its 'fish', and nothing else has")
        for i, fish in enumerate(d.get("fish", [])):
            self.words(path, fish, "name")
            kilos = fish.get("kilos", [])
            if len(kilos) != 2 or not 0 < kilos[0] < kilos[1] or not all(is_number(fish.get(k)) for k in ("often", "fight", "worth")):
                self.err(path, f"fish[{i}] needs kilos [from, to], often, fight and worth")
            self.hours(path, fish)

    def find(self, path: Path, d: dict) -> None:
        if d.get("take") not in ("pick", "photo"):
            self.err(path, "take must be pick or photo")
        if (d.get("take") == "pick") != ("model" in d):
            self.err(path, "what is picked up has a model, what is photographed is painted by the game")
        if "model" in d:
            self.check_model(path, d["model"], self.palette, 1.0)
        if len(d.get("places", [])) < 5:
            self.err(path, "places must be at least five")
        for i, where in enumerate(d.get("places", [])):
            self.place(path, where, f"places[{i}]")
        if d.get("notes"):
            self.words(path, d, "voice")
        self.reward(path, d.get("reward"))

    def jump(self, path: Path, d: dict) -> None:
        self.place(path, d.get("at"), "at")
        if not isinstance(d.get("size"), list) or len(d["size"]) != 3 or not all(is_number(s) and s > 0 for s in d["size"]):
            self.err(path, "size must be [wide, long, high]")
        if not is_number(d.get("needs")):
            self.err(path, "needs must say how many metres")
        self.reward(path, d.get("reward"))

    def reward(self, path: Path, what) -> None:
        if not isinstance(what, dict) or not what or what.keys() - {"money", "skill", "vehicle", "paint"}:
            self.err(path, "a reward is money, skill, vehicle (core/reward.gd)")
        elif "vehicle" in what and what["vehicle"] not in self.vehicles:
            self.err(path, f"reward gives unknown vehicle '{what['vehicle']}'")

    def region(self, path: Path, d: dict) -> None:
        """What the way to all of it is worth (region "completion", core/completion.gd)."""
        done = d.get("completion", {})
        if done:
            self.reward(path, done.get("jumps"))
            steps = [step.get("at") for step in done.get("steps", [])]
            if steps != sorted(steps) or steps[-1:] != [100]:
                self.err(path, "completion.steps must rise to 100")
            for step in done.get("steps", []):
                self.reward(path, step.get("reward"))


def check(root: Path, load, err, vehicles: dict, palette: set, weapons: dict, check_model) -> dict:
    games = Games(root, load, err, vehicles, palette, weapons, check_model)
    for path in sorted((root / "regions").glob("*/region.json")):
        games.region(path, load(path) or {})
    return games.check()
