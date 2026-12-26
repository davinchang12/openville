"""Checks what tells a story: people, missions, businesses, companies and interiors
(docs/missions.md). Called by validate_content.py."""

import json
import re
from pathlib import Path

from validate_people import check_build

LANGUAGES = ("en", "id")
# The letters core/map_icons.gd can draw.
LETTERS = set("ABCDGIJKMPRSTV")
LANDMARKS = {"police_station", "hospital", "bank", "gun_store", "paint_shop", "garage", "dealer"}

# What a step may say, whatever it is.
ANY = {"do", "if", "checkpoint", "task", "say", "enter", "leave", "orders", "with", "time", "open", "alarm", "fails", "weather", "let_in", "gives", "limit"}
# kind -> (what it needs, what it may have besides)
STEPS = {
    "go": ({"to"}, {"within", "by", "passing"}),
    "get_in": ({"car"}, set()),
    "get_vehicle": ({"kinds"}, {"as", "to"}),
    "take": ({"thing", "at"}, {"item", "model", "crime"}),
    "bring": ({"to"}, {"item", "who", "car", "within", "by"}),
    "follow": ({"to"}, {"who", "car", "near", "far", "pace"}),
    "lose_police": (set(), {"crime"}),
    "shake_off": ({"cars"}, {"vehicle", "gang"}),
    "reach_before": ({"to"}, {"seconds", "pace", "rival", "within", "by", "passing"}),
    "protect": ({"who"}, {"foes", "seconds"}),
    "knock_out": ({"who"}, {"ready"}),
    "wait": (set(), {"seconds", "skill", "at", "until", "within", "by"}),
    "talk": (set(), {"who", "lines", "by_phone"}),
    "photograph": (set(), {"who", "car", "of", "from", "near"}),
    "choose": ({"question", "options"}, set()),
    "scene": ({"scene"}, set()),
    "loot": ({"at", "each", "seconds", "bags"}, {"within", "by"}),
    "change": ({"to"}, set()),
    "ride": ({"on", "to"}, {"from"}),
    "race": ({"race", "place"}, set()),
}
WEATHER = set(json.loads((Path(__file__).resolve().parent.parent / "content" / "weather.json").read_text(encoding="utf-8"))) - {"_about"}
BY = {"any", "foot", "wheels", "boat", "plane", "chute"}
FAILS = {"down", "wrecked", "police", "calm", "seen"}
LENT = {"tank"}
# One of these, too.
ONE_OF = {
    "bring": ("item", "who", "car"),
    "follow": ("who", "car"),
    "reach_before": ("seconds", "pace", "rival"),
    "wait": ("seconds", "until"),
    "photograph": ("who", "car", "of"),
    "take": ("item", "model"),
}
EXTRAS = {"under", "unhurt", "whole_car", "unseen"}
MARK_KEYS = {"at", "turn", "pose", "walk"}
SHOT_KEYS = {"from", "look", "to", "look_to", "seconds", "fov", "lines", "marks"}
# Places by what they are near, and those that core/town_places.gd knows.
LAND = {"node", "block", "gate", "shore", "kerb", "coast", "round", "yard"}
PLACE_KEYS = {"shop", "counter", "landmark", "town", "pier", "home", "hall", "who", "car", "at", "station", "stop", "site", "moored"} | LAND
PLACE_MORE = {"offset", "turn", "road", "nth", "spot", "afloat", "along", "side", "angle", "out", "inland"}


class Story:
    def __init__(self, root: Path, load, err, check_model, palette: set, items: dict, vehicles: dict, weapons: dict):
        self.root, self.load, self.err, self.check_model = root, load, err, check_model
        self.palette, self.items, self.vehicles = palette, items, vehicles
        self.guns = {i for i, (_, w) in weapons.items() if w.get("class") not in ("melee", "thrown")}
        self.people: dict = {}
        self.interiors: dict = {}
        self.counts = {"missions": 0, "businesses": 0, "companies": 0}
        table = (root.parent / "core" / "crimes.gd").read_text(encoding="utf-8")
        self.crimes = {line.split('"')[1] for line in table.splitlines() if line.startswith('\t"')}

    def files(self, region_dir: Path, kind: str) -> dict:
        out = {}
        for path in sorted((region_dir / kind).glob("*.json")) if (region_dir / kind).is_dir() else []:
            d = self.load(path)
            if not isinstance(d, dict):
                continue
            if d.get("id") != f"{region_dir.name}.{path.stem}":
                self.err(path, f"id must be '{region_dir.name}.{path.stem}'")
            if d.get("license") not in ("CC-BY-4.0", "CC0-1.0") or not d.get("author"):
                self.err(path, "license and author are required")
            out[d.get("id")] = (path, d)
        return out

    def region(self, region_dir: Path, region: dict) -> None:
        city = region.get("city", {})
        self.shops = set(city.get("buildings", {}).get("shop_names", [])) | {l.get("name") for l in city.get("landmarks", [])}
        self.shops |= {name for place in city.get("places", {}).values() for name in place.get("shops", {}).values()}
        self.walk_in = {name for name, s in city.get("shops", {}).items() if s.get("walk_in")}
        self.roles = {l.get("role") for l in city.get("landmarks", [])}
        land = region.get("world", {})
        berths = land.get("harbour", {})
        self.named = {
            "station": {s["name"] for s in land.get("railway", {}).get("stations", [])},
            "stop": {name["en"] if isinstance(name, dict) else name for line in land.get("buses", {}).get("lines", []) for name in (s["name"] for s in line["stops"])},
            "site": {s["site"] for s in land.get("sea_sites", [])},
            "moored": {b["vehicle"] for b in berths.get("berths", []) + [berths.get("lab", {})] if "vehicle" in b and "pontoon" not in b and "pier" not in b},
            "yard": set(land.get("yards", {})),
        }
        self.zones = {z["yard"] for z in land.get("zones", [])}
        self.races = set(self.files(region_dir, "races"))
        self.people = self.files(region_dir, "people")
        self.leads = {f"{region_dir.name}.{path.stem}" for path in (region_dir / "leads").glob("*.json")}
        self.lead_order = {f"{region_dir.name}.{path.stem}": (self.load(path) or {}).get("order", 99) for path in (region_dir / "leads").glob("*.json")}
        self.interiors = self.files(region_dir, "interiors")
        for path, d in self.people.values():
            self.person(path, d)
        for path, d in self.interiors.values():
            self.interior(path, d)
        missions = self.files(region_dir, "missions")
        for path, d in missions.values():
            self.mission(path, d, missions)
        self.counts["missions"] += len(missions)
        for path, d in self.files(region_dir, "businesses").values():
            self.counts["businesses"] += 1
            self.text(path, d.get("name"), "name")
            self.text(path, d.get("about"), "about")
            if d.get("shop") not in self.shops:
                self.err(path, f"shop '{d.get('shop')}' is not one of the city's shop_names")
            if not all(isinstance(d.get(k), int) and d[k] > 0 for k in ("price", "weekly")):
                self.err(path, "price and weekly must be whole numbers above 0")
        for path, d in self.files(region_dir, "companies").values():
            self.counts["companies"] += 1
            self.text(path, d.get("about"), "about")
            if not d.get("name", {}).get("en") or not 2 <= len(d.get("code", "")) <= 4:
                self.err(path, "a company needs a name and a code of 2 to 4 letters")
            if not d.get("price", 0) > 0 or not 0 < d.get("swing", 0) <= 0.05:
                self.err(path, "price must be above 0, and swing from 0 to 0.05 (its luck in an hour, as a share)")

        for path, d in self.files(region_dir, "talk").values():
            self.counts["rumours"] = self.counts.get("rumours", 0) + len(d.get("lines", []))
            if not d.get("if") or not d.get("lines"):
                self.err(path, "talk needs an 'if' (what must be so) and its lines")
            for k, line in enumerate(d.get("lines", [])):
                self.text(path, line, f"lines[{k}]")

    # --- Small things --------------------------------------------------------------------

    def text(self, path, said, where: str) -> None:
        """Something the player reads: in every language the game has."""
        if not isinstance(said, dict) or not all(isinstance(said.get(l), str) and said[l].strip() for l in LANGUAGES):
            self.err(path, f"{where} needs text in {' and '.join(LANGUAGES)}")

    def text_now(self, path, said, where: str) -> None:
        """The same, or a list of them by what is so: the last one is for when nothing else is."""
        if not isinstance(said, list):
            self.text(path, said, where)
            return
        for k, one in enumerate(said):
            self.text(path, one, f"{where}[{k}]")
        if not said or any("if" not in one for one in said[:-1]) or "if" in said[-1]:
            self.err(path, f"{where}: each but the last has an 'if', and the last has none")

    def look(self, path, look: dict, where: str) -> None:
        for key, color in look.items():
            if isinstance(color, str) and color not in self.palette:
                self.err(path, f"{where}.{key} '{color}' is not in content/palette.json")

    def spot(self, path, place, where: str, cast=(), cars=()) -> None:
        if not isinstance(place, dict) or len(PLACE_KEYS & set(place)) != 1:
            self.err(path, f"{where} must be a place: one of {sorted(PLACE_KEYS)}")
            return
        for key in set(place) - PLACE_KEYS - PLACE_MORE:
            self.err(path, f"{where} has an unknown '{key}'")
        for key, known in self.named.items():
            if key in place and place[key] not in known:
                self.err(path, f"{where}: there is no {key} '{place[key]}' (one of {sorted(known)})")
        if "shop" in place and place["shop"] not in self.shops:
            self.err(path, f"{where}: there is no shop called '{place['shop']}'")
        if "counter" in place and place["counter"] not in self.walk_in:
            self.err(path, f"{where}: '{place['counter']}' is not a shop you can walk into")
        if "landmark" in place and place["landmark"] not in self.roles:
            self.err(path, f"{where}: the city has no landmark '{place['landmark']}'")
        if "home" in place and place["home"] not in ("front", "garage", "room"):
            self.err(path, f"{where}.home must be front, garage or room")
        if "pier" in place and place["pier"] not in ("start", "end"):
            self.err(path, f"{where}.pier must be start or end")
        if "who" in place and place["who"] not in cast:
            self.err(path, f"{where}: '{place['who']}' is not in the cast")
        if "car" in place and place["car"] not in cars:
            self.err(path, f"{where}: there is no car '{place['car']}'")
        if "hall" in place and not any(place.get("spot", "door") in d.get("spots", {}) for _, d in self.interiors.values()):
            self.err(path, f"{where}: no interior has a spot '{place.get('spot')}'")
        if "offset" in place and not (isinstance(place["offset"], list) and len(place["offset"]) == 3):
            self.err(path, f"{where}.offset must be [right, up, out]")

    # --- People and rooms ----------------------------------------------------------------

    def person(self, path, d: dict) -> None:
        if not d.get("name", {}).get("en"):
            self.err(path, "name must include at least an English ('en') entry")
        self.look(path, d.get("look", {}), "look")
        check_build(path, d.get("look", {}).get("build", {}), self.palette, "look.build.", self.err)
        if "about" in d:
            self.text(path, d["about"], "about")
        if "hello" in d:
            self.text_now(path, d["hello"], "hello")
        if "letter" in d:
            if d["letter"] not in LETTERS:
                self.err(path, f"letter must be one of {''.join(sorted(LETTERS))} (core/map_icons.gd)")
            if "at" not in d or "hello" not in d:
                self.err(path, "whoever has a letter needs 'at' (where they wait) and 'hello'")
        if "at" in d:
            self.spot(path, d["at"], "at")
        hours = d.get("hours", [])
        if hours and not (len(hours) == 2 and all(0 <= h <= 24 for h in hours)):
            self.err(path, "hours must be [from, until]")
        if "along" in d and (d["along"].get("weapon", "") not in self.guns | {""} or "hello" not in d):
            self.err(path, "along is {\"weapon\": a gun of weapons/}, for someone with a hello")
        for skill, level in d.get("skills", {}).items():
            if not isinstance(level, int) or not 1 <= level <= 5:
                self.err(path, f"skills.{skill} must be from 1 to 5")
        if not 0 <= d.get("cut", 0) <= 0.5:
            self.err(path, "cut must be a share from 0 to 0.5")

    def interior(self, path, d: dict) -> None:
        for k, piece in enumerate(d.get("pieces", [])):
            if not (isinstance(piece.get("at"), list) and len(piece["at"]) == 3):
                self.err(path, f"pieces[{k}].at must be [x, y, depth]")
            self.check_model(path, piece.get("model"), self.palette, 6.0)
        for name, door in d.get("doors", {}).items():
            if not door.get("glass") and "model" not in door:
                self.err(path, f"doors.{name} needs a model, or glass: true")
            if "model" in door:
                self.check_model(path, door["model"], self.palette, 6.0)
        for wall in d.get("walls", []) + d.get("floors", []):
            if wall.get("color") not in self.palette:
                self.err(path, f"color '{wall.get('color')}' is not in content/palette.json")
        if "door" not in d.get("spots", {}):
            self.err(path, "spots needs at least 'door'")
        who = d.get("clerk", {}).get("who")
        if who and who not in self.people:
            self.err(path, f"clerk.who '{who}' is not in people/")

    # --- Missions ------------------------------------------------------------------------

    def mission(self, path, d: dict, missions: dict) -> None:
        self.text(path, d.get("title"), "title")
        if "call" in d:
            self.text_now(path, d["call"], "call")
        if d.get("giver") not in self.people:
            self.err(path, f"giver '{d.get('giver')}' is not in people/")
        elif d.get("starts", "giver") == "giver" and "at" not in d and "at" not in self.people[d["giver"]][1]:
            self.err(path, "its giver has no place ('at') to be met at")
        if d.get("starts", "giver") not in ("giver", "board", "phone"):
            self.err(path, "starts must be giver, board or phone")
        for other in d.get("after", []) + d.get("after_any", []):
            if other not in missions:
                self.err(path, f"after: there is no mission '{other}'")
        if "lead" in d and d["lead"] not in self.leads:
            self.err(path, f"lead '{d['lead']}' is not in leads/")
        if d.get("both") not in (None, True) or ("both" in d and not any(p.get("who") in self.leads for p in d.get("cast", {}).values())):
            self.err(path, "both is true, for a mission with the other lead in its cast")
        if "both" in d and any(step.get("do") == "scene" for step in d.get("steps", [])):
            self.err(path, "both: a scene has its people on marks, and nobody can change over in one")
        cast, cars = d.get("cast", {}), d.get("cars", {})
        for name, part in cast.items():
            who = part.get("who", "")
            if not who.startswith("=") and who not in self.people:
                self.err(path, f"cast.{name}.who '{who}' is not in people/")
            self.spot(path, part.get("at"), f"cast.{name}.at", cast, cars)
            self.look(path, part.get("look", {}), f"cast.{name}.look")
            if "wheel" in part and part["wheel"] not in cars:
                self.err(path, f"cast.{name}.wheel: there is no car '{part['wheel']}'")
            if "watch" in part and part["watch"] is not True:
                self.spot(path, part["watch"], f"cast.{name}.watch", cast, cars)
            if "gun" in part and part["gun"] not in self.guns:
                self.err(path, f"cast.{name}.gun '{part['gun']}' is not a gun in content/base/weapons")
        for name, part in cars.items():
            if part.get("vehicle") not in self.vehicles:
                self.err(path, f"cars.{name}: unknown vehicle '{part.get('vehicle')}'")
            if part.get("paint", "dark") not in self.palette:
                self.err(path, f"cars.{name}.paint '{part['paint']}' is not in content/palette.json")
            self.spot(path, part.get("at"), f"cars.{name}.at", cast, cars)
        for name, scene in d.get("scenes", {}).items():
            self.scene(path, scene, f"scenes.{name}", cast, cars)
        for extra in d.get("extras", []):
            if extra.get("kind") not in EXTRAS or (extra["kind"] == "under") != ("seconds" in extra):
                self.err(path, f"extras: {extra} must be one of {sorted(EXTRAS)} ('under' with seconds)")
        steps = d.get("steps", [])
        if not steps:
            self.err(path, "steps must have at least one step")
            return
        if not any(s.get("checkpoint") for s in steps):
            self.err(path, "at least one step needs \"checkpoint\": true (where one goes back to)")
        known = set(cars)
        for k, step in enumerate(steps):
            self.step(path, step, f"steps[{k}]", d, cast, known)
            if "as" in step:
                known.add(step["as"])
        chosen = {name for s in steps for o in s.get("options", []) for name in o.get("set", {})}
        if chosen - set(d.get("skipped", {})):
            self.err(path, f"skipped must say what is so when the choices {sorted(chosen)} were never made")

    def first_lead(self) -> str:
        return min(self.lead_order, key=self.lead_order.get, default="")

    def step(self, path, step: dict, where: str, d: dict, cast, cars) -> None:
        kind = step.get("do")
        if kind not in STEPS:
            self.err(path, f"{where}.do '{kind}' must be one of {sorted(STEPS)}")
            return
        needs, may = STEPS[kind]
        for key in needs - set(step):
            self.err(path, f"{where} ({kind}) needs '{key}'")
        for key in set(step) - needs - may - ANY:
            self.err(path, f"{where} ({kind}) has an unknown '{key}'")
        if kind in ONE_OF and not any(key in step for key in ONE_OF[kind]):
            self.err(path, f"{where} ({kind}) needs one of {', '.join(ONE_OF[kind])}")
        for key in ("to", "at", "of", "from"):
            if key in step and not (key == "to" and kind in ("change", "ride")):
                self.spot(path, step[key], f"{where}.{key}", cast, cars)
        if kind == "change" and (not d.get("both") or step.get("to") not in {part.get("who") for part in cast.values()} | {d.get("lead", self.first_lead())}):
            self.err(path, f"{where} (change) is for a mission for both, to one of the two")
        if kind == "ride":
            if step.get("on") not in ("train", "bus"):
                self.err(path, f"{where}.on must be train or bus")
            elif step.get("to") not in self.named["station" if step["on"] == "train" else "stop"]:
                self.err(path, f"{where}.to: no {step['on']} calls at '{step.get('to')}'")
        if kind == "race" and (step.get("race") not in self.races or not 1 <= step.get("place", 0) <= 5):
            self.err(path, f"{where}: race is one of races/, and place from 1 to 5")
        if step.get("by", "any") not in BY:
            self.err(path, f"{where}.by must be one of {sorted(BY)}")
        if step.get("weather", "clear") not in WEATHER:
            self.err(path, f"{where}.weather must be one of {sorted(WEATHER)}")
        for yard in step.get("let_in", []):
            if yard not in self.zones:
                self.err(path, f"{where}.let_in: '{yard}' is not a zone of the region")
        for what in step.get("gives", []):
            if what not in LENT:
                self.err(path, f"{where}.gives: '{what}' is not one of {sorted(LENT)}")
        if "limit" in step and (kind == "reach_before" or not step["limit"] > 0):
            self.err(path, f"{where}.limit is seconds, for any step but reach_before (which has its own)")
        if step.get("fails", {}).get("seen") and not any("watch" in part for part in cast.values()):
            self.err(path, f"{where}.fails.seen: nobody in the cast minds a place (watch)")
        if "task" in step:
            self.text(path, step["task"], f"{where}.task")
        elif kind not in ("talk", "scene", "choose"):
            self.err(path, f"{where} ({kind}) needs a task: what the player reads")
        for key in ("say", "lines"):
            self.lines(path, step.get(key, []), f"{where}.{key}", cast)
        named = step.get("who", [])
        for name in ([named] if isinstance(named, str) else named) + step.get("foes", []) + step.get("with", []) + step.get("fails", {}).get("down", []):
            if name not in cast and not (step.get("by_phone") and f"bayport.{name}" in self.people):
                self.err(path, f"{where}: '{name}' is not in the cast")
        for name in [step["car"]] if "car" in step else []:
            if name not in cars:
                self.err(path, f"{where}: there is no car '{name}'")
        for name in step.get("enter", []) + step.get("leave", []) + list(step.get("orders", {})):
            if name not in cast and name not in cars:
                self.err(path, f"{where}: '{name}' is neither in the cast nor a car")
        for name, order in step.get("orders", {}).items():
            if isinstance(order, dict):
                self.spot(path, order, f"{where}.orders.{name}", cast, cars)
            elif order not in ("stand", "follow", "fight", "run"):
                self.err(path, f"{where}.orders.{name} must be stand, follow, fight, run or a place to walk to")
        for key in set(step.get("fails", {})) - FAILS:
            self.err(path, f"{where}.fails has an unknown '{key}'")
        for name in step.get("fails", {}).get("wrecked", []):
            if name not in cars:
                self.err(path, f"{where}.fails: there is no car '{name}'")
        for key in ("crime", "alarm"):
            if key in step and step[key] not in self.crimes:
                self.err(path, f"{where}.{key} '{step[key]}' is not in core/crimes.gd")
        for vid in step.get("kinds", []):
            if vid not in self.vehicles:
                self.err(path, f"{where}.kinds: unknown vehicle '{vid}'")
        if "item" in step and step["item"] not in self.items:
            self.err(path, f"{where}: unknown item '{step['item']}'")
        if "model" in step:
            self.check_model(path, step["model"], self.palette, 6.0)
        if "scene" in step and step["scene"] not in d.get("scenes", {}):
            self.err(path, f"{where}: there is no scene '{step['scene']}'")
        if "open" in step and not any(step["open"].split(".")[-1] in room.get("doors", {}) for _, room in self.interiors.values()):
            self.err(path, f"{where}.open: no interior has a door '{step['open']}'")
        for k, option in enumerate(step.get("options", [])):
            self.text(path, option.get("text"), f"{where}.options[{k}].text")
            if "detail" in option:
                self.text(path, option["detail"], f"{where}.options[{k}].detail")
        if kind == "choose":
            self.text(path, step.get("question"), f"{where}.question")
            if len(step.get("options", [])) < 2:
                self.err(path, f"{where}: a choice needs two options")

    def lines(self, path, lines, where: str, cast) -> None:
        for k, line in enumerate(lines):
            said_by = [key for key in line if key != "if"]
            if len(said_by) != 1:
                self.err(path, f"{where}[{k}] must be one speaker and what they say")
                continue
            who, said = said_by[0], line[said_by[0]]
            if who != "you" and who not in cast and f"bayport.{who}" not in self.people:
                self.err(path, f"{where}[{k}]: nobody is called '{who}'")
            self.text(path, said, f"{where}[{k}]")

    def scene(self, path, scene: dict, where: str, cast, cars) -> None:
        self.spot(path, scene.get("at"), f"{where}.at", cast, cars)
        if not scene.get("shots"):
            self.err(path, f"{where} needs shots")
        for k, shot in enumerate(scene.get("shots", [])):
            here = f"{where}.shots[{k}]"
            for key in set(shot) - SHOT_KEYS:
                self.err(path, f"{here} has an unknown '{key}'")
            for key in ("from", "look"):
                if key not in shot:
                    self.err(path, f"{here} needs '{key}'")
            for key in ("from", "look", "to", "look_to"):
                if key in shot and not (isinstance(shot[key], list) and len(shot[key]) == 3):
                    self.err(path, f"{here}.{key} must be [right, up, out]")
            self.lines(path, shot.get("lines", []), f"{here}.lines", cast)
            for who, mark in shot.get("marks", {}).items():
                if who != "you" and who not in cast:
                    self.err(path, f"{here}.marks: '{who}' is not in the cast")
                for key in set(mark) - MARK_KEYS:
                    self.err(path, f"{here}.marks.{who} has an unknown '{key}'")


def check_strings(root: Path, load, err) -> None:
    """Every language must only use keys that English defines, over all files of ui/, and no
    key may be in two of them."""
    seen: dict = {}
    for path in sorted((root / "ui").glob("*.json")):
        tables = load(path) or {}
        english = tables.get("en", {})
        for key in english:
            if key in seen:
                err(path, f"'{key}' is in {seen[key]} too")
            seen[key] = path.name
        for lang, table in tables.items():
            if lang.startswith("_"):
                continue
            for key in table:
                if key not in english:
                    err(path, f"'{lang}.{key}' has no English version")
                if re.search(r"%[sd]", str(table[key])):
                    err(path, f"'{lang}.{key}' says %s; what is filled in is {{0}}, {{1}} (core/content.gd)")
