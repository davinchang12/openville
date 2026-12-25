"""Checks the kinds of weather (content/weather.json) and a region's climate (core/weather.gd).
Called by validate_content.py."""
from __future__ import annotations

SHARES = {"cloud", "rain", "fog", "heat", "lightning", "flood"}
NEEDS = {"cloud", "rain", "fog", "wind"}
SEASONS = {"spring", "summer", "autumn", "winter"}
SLOT = 3  # hours


def number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def check_kinds(root, load, err) -> set:
    path = root / "weather.json"
    kinds = {k: v for k, v in (load(path) or {}).items() if not k.startswith("_")}
    names: dict = {}
    for file in (root / "ui").glob("*.json"):
        for tongue, table in (load(file) or {}).items():
            if isinstance(table, dict):
                names.setdefault(tongue, set()).update(table)
    for kind, one in kinds.items():
        if NEEDS - set(one) or set(one) - SHARES - {"wind"}:
            err(path, f"{kind} needs {sorted(NEEDS)} and may have {sorted(SHARES - NEEDS)}")
        for what, much in one.items():
            if not number(much) or not 0 <= much <= (2 if what == "wind" else 1):
                err(path, f"{kind}.{what} must be a number from 0 to {2 if what == 'wind' else 1}")
        for tongue in ("en", "id"):
            for key in (f"weather_{kind}", f"host_weather_{kind}"):
                if key not in names.get(tongue, set()):
                    err(path, f"{kind} has no '{key}' in {tongue}")
    return set(kinds)


def check_great(path, great: dict, kinds: set, err) -> None:
    fields = {"kind", "months", "every", "chance", "lasts", "not_before", "before", "after"}
    if set(great) - fields or {"kind", "months", "every", "chance", "lasts"} - set(great):
        err(path, f"climate.great has {sorted(fields)}")
        return
    if {great["kind"], *great.get("before", []), *great.get("after", [])} - kinds:
        err(path, "climate.great: kind, before and after are of content/weather.json")
    if not (1 <= great["months"][0] <= great["months"][1] <= 12) or not 0 < great["chance"] <= 1:
        err(path, "climate.great: months [first, last] and a chance from 0 to 1")
    lasts = great["lasts"]
    # (One and what goes with it is over before the next can begin, and a forecast sees it whole.)
    if great["every"] < 14 or not SLOT <= lasts[0] <= lasts[1] <= 48:
        err(path, "climate.great: every at least 14 days, and it lasts [least, most] hours from 3 to 48")


def check_climate(path, region: dict, kinds: set, err) -> None:
    climate = region.get("climate")
    if climate is None:
        return
    for season, likely in climate.items():
        if season == "_about":
            continue
        if season == "great":
            check_great(path, likely, kinds, err)
            continue
        if season != "always" and season not in SEASONS:
            err(path, f"climate.{season} is no season (always, {', '.join(sorted(SEASONS))})")
            continue
        for kind, much in likely.items():
            where = f"climate.{season}.{kind}"
            if kind not in kinds:
                err(path, f"{where} is not in content/weather.json")
            timed = isinstance(much, list) and len(much) == 3 and all(map(number, much)) and all(0 <= h <= 24 for h in much[1:]) and (much[2] - much[1]) % 24 >= SLOT
            if not (number(much) or timed) or (much[0] if timed else much) < 0:
                err(path, f"{where} must be a number, or [number, from hour, to hour] at least {SLOT} hours long and less than a day")
    everything = climate.get("always", {})
    if not any(number(much) and much > 0 for much in everything.values()):
        err(path, "climate.always needs something that can come at any hour")
