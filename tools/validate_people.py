"""What people of the street do, see, get into and belong to: content/**/scenarios, reactions,
events and gangs, and the lines they say. Called by tools/validate_content.py.

What may be written is read out of the scripts that use it, so a pose, a prop or a crime that
no script knows is a mistake here and not in the game.
"""
import re
from pathlib import Path

CORE = Path(__file__).resolve().parent.parent / "core"

HAPPENINGS = {"down", "fire", "siren", "fight", "show", "crash", "gun_out", "beast"}
TEMPERS = {"bold", "timid", "nosy", "kind"}
WEATHER_AND_HOURS = {"id", "hours", "weight", "dry", "wet", "districts"}


def words_of(script: str, name: str) -> set:
    """The strings of a constant list, or the keys of a constant table, in a script."""
    text = (CORE / script).read_text(encoding="utf-8")
    found = re.search(r"^const %s := (\[.*?\]|\{.*?^\})" % name, text, re.S | re.M)
    if not found:
        raise SystemExit(f"tools/validate_people.py: no {name} in core/{script}")
    body = found.group(1)
    return set(re.findall(r'^\t"(\w+)":', body, re.M)) if body.startswith("{") else set(re.findall(r'"(\w*)"', body))


def poses() -> set:
    return words_of("body_motion.gd", "HELD") | words_of("body_motion.gd", "UPPER") | {"lean", "kneel", "dance", "stand", "crouch"}


def is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def check(root: Path, load, err, vehicles: dict, palette: set) -> dict:
    known = {
        "poses": poses(), "props": words_of("hand_props.gd", "KINDS") | {""}, "places": words_of("scenarios.gd", "PLACES"),
        "does": words_of("reactions.gd", "DOES"), "wants": words_of("random_events.gd", "WANTS"),
        "event_places": words_of("event_places.gd", "PLACES"), "checks": words_of("event_rules.gd", "CHECKS"),
        "after": words_of("aftermath.gd", "DOES"), "hows": words_of("aftermath.gd", "HOWS"), "sends": words_of("emergency.gd", "SERVICES"),
        "items": {f"{path.parent.parent.name}.{path.stem}" for path in root.glob("**/items/*.json")},
        "crimes": words_of("crimes.gd", "TABLE") | HAPPENINGS,
        "lines": check_lines(root, load, err), "vehicles": vehicles, "palette": palette,
    }
    checks = {"scenarios": check_scenario, "reactions": check_reaction, "events": check_event, "gangs": check_gang,
              "trips": check_trip, "drivers": check_driver}
    counts = {}
    gangs = {}
    folders = [(root / "base", "base")] + [(p, p.name) for p in sorted((root / "regions").iterdir()) if p.is_dir()]
    for folder, prefix in folders:
        for kind, how in checks.items():
            for path in sorted((folder / kind).glob("*.json")):
                d = load(path)
                if not isinstance(d, dict):
                    continue
                if d.get("id") != f"{prefix}.{path.stem}":
                    err(path, f"id must be '{prefix}.{path.stem}', as the file is called")
                how(path, d, known, err)
                counts[kind] = counts.get(kind, 0) + 1
                if kind == "gangs":
                    gangs[d.get("id")] = (path, d)
    for path, d in gangs.values():
        for rival in d.get("rivals", []):
            if rival not in gangs:
                err(path, f"rivals: there is no gang '{rival}'")
    return counts


def check_lines(root: Path, load, err) -> set:
    """Every file of lines beside strings.json has every line in every language, once."""
    main = load(root / "ui" / "strings.json") or {}
    languages = [code for code in main if not code.startswith("_")]
    every = set(main.get("en", {}))
    for path in sorted((root / "ui").glob("strings_*.json")):
        table = load(path) or {}
        english = table.get("en", {})
        for code in languages:
            differs = set(english) ^ set(table.get(code, {}))
            if differs:
                err(path, f"'{code}' differs from English in {sorted(differs)}")
            for key, text in english.items():
                if set(re.findall(r"\{\d\}", text)) != set(re.findall(r"\{\d\}", table.get(code, {}).get(key, ""))):
                    err(path, f"'{code}.{key}' does not have the same {{0}} as English")
        twice = every & set(english)
        if twice:
            err(path, f"already in another file: {sorted(twice)}")
        every |= set(english)
    return every


def check_hours(path: Path, d: dict, err) -> None:
    hours = d.get("hours", [0, 24])
    if not (isinstance(hours, list) and len(hours) == 2 and all(is_number(h) and 0 <= h <= 24 for h in hours) and hours[0] != hours[1]):
        err(path, "hours must be [from, to], two different hours from 0 to 24")
    if not (is_number(d.get("weight", 1)) and d.get("weight", 1) > 0):
        err(path, "weight must be above 0")
    for key in ("dry", "wet", "sport"):
        if not isinstance(d.get(key, False), bool):
            err(path, f"{key} must be true or false")
    if d.get("dry") and d.get("wet"):
        err(path, "dry and wet at once is never")


def check_span(path: Path, value, label: str, err) -> None:
    if not (isinstance(value, list) and len(value) == 2 and all(map(is_number, value)) and 0 < value[0] <= value[1]):
        err(path, f"{label} must be [least, most] above 0")


def check_known(path: Path, d: dict, fields: set, where: str, err) -> None:
    for key in d:
        if key not in fields:
            err(path, f"{where}{key} is not a field (known: {', '.join(sorted(fields))})")


# How somebody is built and dressed, where a file says so (core/wardrobe.gd).
BUILD = {"woman", "size", "weight", "broad", "age", "face", "head", "hair_color", "beard", "top", "under", "legs", "hat", "cloth", "glasses", "dark", "shoe", "other", "belt"}


def check_build(path: Path, build: dict, palette, where: str, err) -> None:
    check_known(path, build, BUILD, where, err)
    mesh = (CORE / "body_mesh.gd").read_text()
    heads = (CORE / "body_head.gd").read_text()
    hair = (CORE / "body_hair.gd").read_text()
    made = {"top": set(re.findall(r'^\t"(\w+)": \{"style"', mesh, re.M)),
            "legs": set(re.findall(r'"(\w+)"', mesh[mesh.index("const LEG_CUTS"):mesh.index("const CUT_AT")])) | {"shorts", "skirt", "long_skirt"},
            "hat": set(re.findall(r'^\t"(\w+)": \[$', heads, re.M)) | {""},
            "head": set(re.findall(r'^\t"(\w+)": \{"cap"', hair, re.M)) | {"shaved"}}
    for key, known in made.items():
        if key in build and build[key] not in known:
            err(path, f"{where}{key} '{build[key]}' is none there is (known: {', '.join(sorted(known))})")
    for key in ("under", "cloth", "shoe", "other"):
        if key in build and build[key] not in palette:
            err(path, f"{where}{key} is not in content/palette.json")
    for key, low, high in (("size", 0.86, 1.07), ("weight", -1, 1), ("broad", -1, 1), ("age", 0, 1), ("beard", 0, 1)):
        if key in build and not (is_number(build[key]) and low <= build[key] <= high):
            err(path, f"{where}{key} must be from {low} to {high}")


def check_pose(path: Path, value, known: dict, where: str, err) -> None:
    for pose in value if isinstance(value, list) else [value]:
        if pose not in known["poses"]:
            err(path, f"{where} '{pose}' is no pose (known: {', '.join(sorted(known['poses']))})")


def check_scenario(path: Path, d: dict, known: dict, err) -> None:
    check_known(path, d, WEATHER_AND_HOURS | {"place", "people", "pose", "prop", "seconds", "pace", "shops", "into", "sport"}, "", err)
    check_hours(path, d, err)
    if d.get("place") not in known["places"]:
        err(path, f"place must be one of {sorted(known['places'])}")
    check_span(path, d.get("seconds"), "seconds", err)
    check_pose(path, d.get("pose", "stand"), known, "pose", err)
    props = d.get("prop", "")
    if props == [] or not set(props if isinstance(props, list) else [props]) <= known["props"]:
        err(path, f"prop must be one of {sorted(known['props'])}, or a list of them")
    people = d.get("people", [1, 1])
    if not (isinstance(people, list) and len(people) == 2 and all(isinstance(n, int) for n in people) and 1 <= people[0] <= people[1] <= 6):
        err(path, "people must be [least, most], from 1 to 6")
    if (d.get("place") == "front") != bool(d.get("shops")) and not (d.get("place") == "front" and d.get("wet")):
        err(path, "'shops' (parts of their names) goes with the place 'front', and only with that (in the rain any will do)")
    if "pace" in d and not (is_number(d["pace"]) and 0.5 <= d["pace"] <= 6):
        err(path, "pace must be from 0.5 to 6 m/s")


DOES_TRIPS = {"park", "leave", "haul", "set_down", "pick_up"}


def check_trip(path: Path, d: dict, known: dict, err) -> None:
    """What a car of a street is on it for (core/trips.gd)."""
    check_known(path, d, {"id", "does", "weight", "hours", "districts", "within", "seconds", "back", "vehicles", "from", "to", "carry", "times", "stops",
                          "in_the_lane", "hazards", "wears"}, "", err)
    check_hours(path, d, err)
    does = d.get("does")
    if does not in DOES_TRIPS:
        err(path, f"does must be one of {sorted(DOES_TRIPS)}")
    for vehicle in d.get("vehicles", []):
        if vehicle != "fares" and vehicle not in known["vehicles"]:
            err(path, f"vehicles: there is no '{vehicle}' ('fares': any that takes passengers)")
    if (does in {"haul", "set_down", "pick_up"}) != bool(d.get("vehicles")):
        err(path, "'vehicles' goes with haul, set_down and pick_up, and only with those")
    for key in ("times", "stops"):
        span = d.get(key, [1, 1])
        if not (isinstance(span, list) and len(span) == 2 and all(isinstance(n, int) for n in span) and 1 <= span[0] <= span[1] <= 6):
            err(path, f"{key} must be [least, most], from 1 to 6")
    if does == "haul":
        if d.get("carry") not in known["props"] - {""} or not d.get("times"):
            err(path, f"haul needs 'times' and 'carry', one of {sorted(known['props'] - {''})}")
        if (d.get("from"), d.get("to")) not in {("car", "shop"), ("car", "kerb"), ("kerb", "car")}:
            err(path, "haul goes from 'car' to 'shop' or 'kerb', or from 'kerb' to 'car'")
    if does in {"haul", "park"}:
        check_span(path, d.get("seconds"), "seconds", err)
    if not (is_number(d.get("back", 0)) and 0 <= d.get("back", 0) <= 1):
        err(path, "back must be a share from 0 to 1")
    for key in ("shirt", "pants"):
        if key in d.get("wears", {}) and d["wears"][key] not in known["palette"]:
            err(path, f"wears.{key} is not in content/palette.json")


# What a kind of driver may differ in from the usual one, and how far (core/driver_mind.gd, take_after).
DRIVER = {"speed": (0.6, 1.4), "gap": (0.6, 2.0), "patience": (0.3, 3.0), "horn": (0.3, 4.0), "amber": (0.6, 2.2), "late": (0, 5)}


def check_driver(path: Path, d: dict, known: dict, err) -> None:
    check_known(path, d, {"id", "weight", "hours", "districts", "looks"} | set(DRIVER), "", err)
    check_hours(path, d, err)
    for key, (low, high) in DRIVER.items():
        if key in d and not (is_number(d[key]) and low <= d[key] <= high):
            err(path, f"{key} must be from {low} to {high}")
    looks = d.get("looks", {})
    if looks and not (set(looks) == {"every", "seconds", "share"} and all(map(is_number, looks.values())) and 0.3 <= looks["share"] < 1 and looks["every"] > looks["seconds"] > 0):
        err(path, "looks must have 'every' and 'seconds' (s, the first the longer) and 'share' (0.3 to 1 of the pace)")


def check_reaction(path: Path, d: dict, known: dict, err) -> None:
    check_known(path, d, {"id", "sees", "within", "answers"}, "", err)
    for seen in d.get("sees") or [None]:
        if seen not in known["crimes"]:
            err(path, f"sees: '{seen}' is neither a crime (core/crimes.gd) nor a happening")
    if not (is_number(d.get("within")) and 2 <= d["within"] <= 60):
        err(path, "within must be from 2 to 60 m")
    if not d.get("answers"):
        err(path, "answers must be a list with at least one")
    for i, answer in enumerate(d.get("answers", [])):
        where = f"answers[{i}]."
        check_known(path, answer, {"do", "temper", "from", "to", "weight", "line", "seconds", "pose"}, where, err)
        if answer.get("do") not in known["does"]:
            err(path, f"{where}do must be one of {sorted(known['does'])}")
        if not set(answer.get("temper", [])) <= TEMPERS:
            err(path, f"{where}temper must be some of {sorted(TEMPERS)}")
        if answer.get("from", 0) >= answer.get("to", 1000):
            err(path, f"{where}from must be nearer than to")
        if "line" in answer and f"{answer['line']}_1" not in known["lines"]:
            err(path, f"{where}line: there is no {answer['line']}_1 in content/ui")
        if "seconds" in answer:
            check_span(path, answer["seconds"], where + "seconds", err)
        check_pose(path, answer.get("pose", "stand"), known, where + "pose", err)


# What each rule of core/event_rules.gd cannot do without.
RULE_NEEDS = {"time": {"seconds"}, "beside": {"who"}, "between": {"who"}, "caught": {"who"}, "got_away": {"who", "metres"}, "left": {"metres"}, "scared": {"who"},
              "bold": {"who"}, "carrying": {"item"}, "dropped": {"item"}, "arrived": {"who"}, "crowd": {"who", "least"}, "police": {"who", "near"},
              "led_away": {"who"}, "pays": {"money"}}
CAST = {"pose", "prop", "faces", "wants", "to", "seconds"}


def check_event(path: Path, d: dict, known: dict, err) -> None:
    check_known(path, d, WEATHER_AND_HOURS | {"place", "shops", "turf", "shouts", "begins", "mark", "speaker", "about", "alone", "show", "draws", "cars", "things", "cast", "stages", "ends"}, "", err)
    check_hours(path, d, err)
    if d.get("place") not in known["event_places"]:
        err(path, f"place must be one of {sorted(known['event_places'])}")
    if d.get("mark", "help") not in {"help", "trouble"}:
        err(path, "mark must be help or trouble")
    if d.get("speaker", "bystander") not in known["lines"]:
        err(path, f"speaker: there is no line '{d.get('speaker')}'")
    for car in d.get("cars", []):
        check_known(path, car, {"id", "ahead", "dented"}, "cars: ", err)
        if car.get("id", "base.hatchback") not in known["vehicles"]:
            err(path, f"cars: unknown vehicle '{car.get('id')}'")
        if car.get("dented", "front") not in {"front", "behind"}:
            err(path, "cars: dented must be front or behind")
    cars = max(len(d.get("cars", [])), d.get("place") == "knock")
    names = [one.get("as") for one in d.get("cast", [])]
    if not names or len(set(names)) != len(names):
        err(path, "cast must have at least one, each with an 'as' of their own")
    for i, one in enumerate(d.get("cast", [])):
        where = f"cast[{i}]."
        check_known(path, one, CAST | {"as", "name", "of", "at", "look", "foul", "drives", "armed"}, where, err)
        check_role(path, one, names, known, where, err)
        if one.get("as") != "dog" and one.get("name", d.get("speaker")) not in known["lines"]:
            err(path, f"{where}name: there is no line '{one.get('name')}'")
        if one.get("of", "driver") not in {"driver", "clerk", "gang", "skipper"}:
            err(path, f"{where}of must be driver, clerk, gang or skipper")
        if "drives" in one and one["drives"] not in range(cars):
            err(path, f"{where}drives must be which of its cars, from 0")
        for part in ("shirt", "pants", "skin", "cap"):
            if one.get("look", {}).get(part, "red") not in known["palette"]:
                err(path, f"{where}look.{part} is not in content/palette.json")
        check_build(path, one.get("look", {}).get("build", {}), known["palette"], f"{where}look.build.", err)
    for thing in d.get("things", []):
        if thing.get("item") not in known["items"] or thing.get("of") not in names:
            err(path, "things: each needs an item there is and whose it is ('of')")
    if d.get("about", names[0] if names else "") not in names + (["car"] if cars else []):
        err(path, "about must be one of the cast, or 'car' if it has one")
    check_story(path, d, names, known, err)


def check_role(path: Path, one: dict, names: list, known: dict, where: str, err) -> None:
    check_pose(path, one.get("pose", "stand"), known, where + "pose", err)
    if one.get("prop", "") not in known["props"]:
        err(path, f"{where}prop must be one of {sorted(known['props'])}")
    if one.get("wants", "") not in known["wants"]:
        err(path, f"{where}wants must be one of {sorted(known['wants'])}")
    if one.get("faces", "") not in names + ["", "car", "you"]:
        err(path, f"{where}faces: nobody in it is '{one['faces']}'")


def check_story(path: Path, d: dict, names: list, known: dict, err) -> None:
    """Every stage and every end can be reached, and every stage left."""
    stages, ends = d.get("stages") or {}, d.get("ends") or {}
    if not stages or len(ends) < 3 or set(stages) & set(ends):
        return err(path, "needs stages, and at least three ends, none called the same")
    for name, stage in stages.items():
        where = f"stages.{name}."
        check_known(path, stage, {"say", "by", "cast", "goal", "asks", "race", "gives", "calls", "about", "within", "note", "next"}, where, err)
        check_beat(path, stage, names, known, where, err)
        if stage.get("goal", "somewhere") not in {"somewhere", "far_corner", "road"}:
            err(path, f"{where}goal must be somewhere, far_corner or road")
        if stage.get("goal") in {"somewhere", "road"} and stage.get("asks") not in known["lines"]:
            err(path, f"{where}asks: there is no line '{stage.get('asks')}'")
        if stage.get("gives", "base.cash") not in known["items"]:
            err(path, f"{where}gives: unknown item '{stage['gives']}'")
        for kind, whom in stage.get("calls", {}).items():
            if kind not in known["sends"] or whom not in names:
                err(path, f"{where}calls must be one of {sorted(known['sends'])}, for one of the cast")
        for i, rule in enumerate(stage.get("next", [])):
            check_rule(path, rule, names, set(stages) | set(ends), known, f"{where}next[{i}].", err)
        if not any(rule.get("if") == "time" or "time" in rule.get("if", []) and "carrying" not in rule["if"] for rule in stage.get("next", [])):
            err(path, f"{where}next: no line with 'time', so it could go on for ever")
    for name, end in ends.items():
        where = f"ends.{name}."
        check_known(path, end, {"say", "by", "cast", "note", "good", "money", "fuel", "rest", "crime", "after"}, where, err)
        check_beat(path, end, names, known, where, err)
        if not (isinstance(end.get("money", 0), int) and -1000 <= end.get("money", 0) <= 1000):
            err(path, f"{where}money must be a whole number up to 1000")
        if end.get("crime", "assault") not in known["crimes"]:
            err(path, f"{where}crime: '{end['crime']}' is not in core/crimes.gd")
        for i, one in enumerate(end.get("after", [])):
            check_after(path, one, names, known, f"{where}after[{i}].", err)
    reached, look = set(), [next(iter(stages))]
    while look:
        name = look.pop()
        if name not in reached:
            reached.add(name)
            look += [rule.get("to") for rule in stages.get(name, {}).get("next", [])]
    for name in sorted((set(stages) | set(ends)) - reached - {d.get("alone")}):
        err(path, f"nothing leads to '{name}'")


def check_beat(path: Path, beat: dict, names: list, known: dict, where: str, err) -> None:
    """What a stage and an end have in common: what is said, and what everybody does then."""
    for said in ("say", "note"):
        if said in beat and f"event_{path.stem}_{beat[said]}" not in known["lines"]:
            err(path, f"there is no line 'event_{path.stem}_{beat[said]}' in content/ui")
    if beat.get("by", names[0]) not in names:
        err(path, f"{where}by must be one of the cast")
    for name, role in beat.get("cast", {}).items():
        check_known(path, role, CAST, f"{where}cast.{name}.", err)
        check_role(path, role, names, known, f"{where}cast.{name}.", err)
        if name not in names:
            err(path, f"{where}cast: nobody in it is '{name}'")


def check_rule(path: Path, rule: dict, names: list, there: set, known: dict, where: str, err) -> None:
    check_known(path, rule, {"if", "who", "near", "metres", "seconds", "for", "item", "least", "money", "to"}, where, err)
    checks = rule.get("if") if isinstance(rule.get("if"), list) else [rule.get("if")]
    for check in checks:
        if check not in known["checks"]:
            err(path, f"{where}if must be one of {sorted(known['checks'])}")
        lacks = RULE_NEEDS.get(check, set()) - set(rule)
        if lacks:
            err(path, f"{where}'{check}' needs {sorted(lacks)}")
    if rule.get("who", "you") not in names + ["you"]:
        err(path, f"{where}who: nobody in it is '{rule['who']}'")
    if rule.get("item", "base.cash") not in known["items"]:
        err(path, f"{where}item: unknown item '{rule['item']}'")
    if rule.get("to") not in there:
        err(path, f"{where}to: there is no stage or end '{rule.get('to')}'")


def check_after(path: Path, one: dict, names: list, known: dict, where: str, err) -> None:
    check_known(path, one, {"do", "who", "line", "days", "glad", "money", "how", "by"}, where, err)
    do = one.get("do")
    if do not in known["after"]:
        err(path, f"{where}do must be one of {sorted(known['after'])}")
    if do in {"knows", "word"} and one.get("line") not in known["lines"]:
        err(path, f"{where}line: there is no line '{one.get('line')}'")
    if do == "knows" and one.get("who") not in names or do == "word" and one.get("who") not in set(names) | known["lines"]:
        err(path, f"{where}who: nobody in it is '{one.get('who')}'")
    if do == "word":
        check_span(path, one.get("days"), where + "days", err)
    elif do in {"knows", "shop"} and not (is_number(one.get("days")) and 0 < one["days"] <= 14):
        err(path, f"{where}days must be up to 14")
    if do == "shop" and one.get("how") not in known["hows"]:
        err(path, f"{where}how must be one of {sorted(known['hows'])}")
    if do == "gang" and not is_number(one.get("by")):
        err(path, f"{where}by must be a number")


def check_gang(path: Path, d: dict, known: dict, err) -> None:
    check_known(path, d, {"id", "name", "shirts", "pants", "districts", "blocks", "rivals", "armed", "car"}, "", err)
    if not (isinstance(d.get("name"), dict) and d["name"].get("en")):
        err(path, "name must include at least an English ('en') entry")
    for color in d.get("shirts") or [None]:
        if color not in known["palette"]:
            err(path, f"shirts: '{color}' is not in content/palette.json")
    if d.get("pants", "dark") not in known["palette"]:
        err(path, "pants is not in content/palette.json")
    if d.get("car", "base.sedan") not in known["vehicles"]:
        err(path, f"car: unknown vehicle '{d.get('car')}'")
    if not (d.get("districts") or d.get("blocks")):
        err(path, "a gang needs turf: districts or blocks")
    if not (is_number(d.get("armed", 0)) and 0 <= d.get("armed", 0) <= 1):
        err(path, "armed must be a share between 0 and 1")
