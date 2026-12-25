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
        "does": words_of("reactions.gd", "DOES"), "goals": words_of("random_events.gd", "GOALS"), "wants": words_of("random_events.gd", "WANTS"),
        "crimes": words_of("crimes.gd", "TABLE") | HAPPENINGS,
        "lines": check_lines(root, load, err), "vehicles": vehicles, "palette": palette,
    }
    checks = {"scenarios": check_scenario, "reactions": check_reaction, "events": check_event, "gangs": check_gang}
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
    for key in ("dry", "wet"):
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


def check_pose(path: Path, value, known: dict, where: str, err) -> None:
    for pose in value if isinstance(value, list) else [value]:
        if pose not in known["poses"]:
            err(path, f"{where} '{pose}' is no pose (known: {', '.join(sorted(known['poses']))})")


def check_scenario(path: Path, d: dict, known: dict, err) -> None:
    check_known(path, d, WEATHER_AND_HOURS | {"place", "people", "pose", "prop", "seconds", "pace", "shops", "into"}, "", err)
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


def check_event(path: Path, d: dict, known: dict, err) -> None:
    check_known(path, d, WEATHER_AND_HOURS | {"place", "mark", "speaker", "cars", "cast", "goal", "show"}, "", err)
    check_hours(path, d, err)
    if d.get("place") not in {"corner", "front", "wall"}:
        err(path, "place must be corner, front or wall")
    if d.get("mark") not in {"help", "trouble"}:
        err(path, "mark must be help or trouble")
    if d.get("speaker") not in known["lines"]:
        err(path, f"speaker: there is no line '{d.get('speaker')}'")
    for which in ("start", "won", "lost"):
        if f"event_{path.stem}_{which}" not in known["lines"]:
            err(path, f"there is no line 'event_{path.stem}_{which}' in content/ui")
    for car in d.get("cars", []):
        if car.get("id", "base.hatchback") not in known["vehicles"]:
            err(path, f"cars: unknown vehicle '{car.get('id')}'")
    names = [one.get("as") for one in d.get("cast", [])]
    if not names or len(set(names)) != len(names):
        err(path, "cast must have at least one, each with an 'as' of their own")
    for i, one in enumerate(d.get("cast", [])):
        where = f"cast[{i}]."
        check_known(path, one, {"as", "at", "pose", "prop", "faces", "look", "wants", "foul", "drives", "armed"}, where, err)
        check_pose(path, one.get("pose", "stand"), known, where + "pose", err)
        if one.get("prop", "") not in known["props"]:
            err(path, f"{where}prop must be one of {sorted(known['props'])}")
        if one.get("wants", "") not in known["wants"]:
            err(path, f"{where}wants must be one of {sorted(known['wants'])}")
        if "faces" in one and one["faces"] not in names + ["car"]:
            err(path, f"{where}faces: nobody in it is '{one['faces']}'")
        for part in ("shirt", "pants", "skin", "cap"):
            if one.get("look", {}).get(part, "red") not in known["palette"]:
                err(path, f"{where}look.{part} is not in content/palette.json")
    goal = d.get("goal", {})
    check_known(path, goal, {"do", "who", "seconds", "reward", "for", "near", "rest"}, "goal.", err)
    if goal.get("do") not in known["goals"]:
        err(path, f"goal.do must be one of {sorted(known['goals'])}")
    if goal.get("do") in {"catch", "stay", "bring"} and goal.get("who") not in names:
        err(path, "goal.who must be one of the cast")
    if not (is_number(goal.get("seconds")) and 10 <= goal["seconds"] <= 600):
        err(path, "goal.seconds must be from 10 to 600")
    if not (isinstance(goal.get("reward", 0), int) and 0 <= goal.get("reward", 0) <= 1000):
        err(path, "goal.reward must be a whole number up to 1000")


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
