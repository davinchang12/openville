#!/usr/bin/env python3
"""Two builds side by side: reads what tests/web_pace.py wrote of several goes of each and
says, stretch by stretch, how long their longest pictures took. Played on one machine, by
turns (A B B A ...), or it is the machines that are compared.

    python tests/pace_beside.py main=out/1,out/4 branch=out/2,out/3

Every figure is the median of the goes, with the least and the most of them behind it: two
builds whose ranges meet are not told apart by it.
"""
import json
import math
import pathlib
import statistics
import sys

import web_pace

# At the start of these the test itself puts the car (and you) somewhere else in full light,
# which no player sees happen: the first of it (ms) is left out, of every build alike.
PUT_DOWN = {"driving": 500.0, "leaving_town": 500.0, "chase": 500.0}
LONG = [33.4, 50.0]  # ms: a picture that a phone's screen and a laptop's has waited two and three turns for
FIGURES = {
    "worst": lambda took: max(took),
    "five longest": lambda took: statistics.mean(sorted(took)[-5:]),
    "95 %": lambda took: web_pace.share(took, 0.95),
    "median": lambda took: statistics.median(took),
} | {f"over {round(ms)} ms": (lambda took, ms=ms: sum(t > ms for t in took)) for ms in LONG}


def read(folder: str) -> dict:
    got = json.loads(next(pathlib.Path(folder).glob("*.json")).read_text())
    out = {one["stretch"]: [took for at, took in web_pace.turns_of(got, one) if at >= one["page"][0] + PUT_DOWN.get(one["stretch"], 0.0)] for one in got["stretches"]}
    for one in got["stretches"]:
        if one["stretch"] == "arrested":  # (nobody sees what is late while it is dark)
            light = one["page"][0] + (one["light"] or [math.inf])[0]
            out["arrested, in the dark"] = [took for at, took in web_pace.turns_of(got, one) if at < light]
            out["arrested, in the light"] = [took for at, took in web_pace.turns_of(got, one) if at >= light]
    return {name: took for name, took in out.items() if took} | {"": {one["stretch"]: one for one in got["stretches"]}}


def there(goes: list, stretch: str) -> str:
    """How soon it was light and the city stood, and how much of it did at the end, in each go."""
    each = []
    for one in (go[""][stretch] for go in goes if stretch in go[""]):
        light = f"light after {one['light'][0] / 1000:.1f} s, " if one["light"] else ""
        stood = f"stood after {one['stood'][0] / 1000:.1f} s, " if one["stood"] else ""
        each.append(f"{light}{stood}{one['blocks'][0]} blocks of {sum(one['blocks'])}")
    return "; ".join(each)


def main() -> int:
    sides = {name: [read(folder) for folder in folders.split(",")] for name, folders in (arg.split("=") for arg in sys.argv[1:])}
    print("| stretch | build | " + " | ".join(FIGURES) + " |\n|---|---|" + "---|" * len(FIGURES))
    for stretch in [name for name in next(iter(sides.values()))[0] if name]:
        for name, goes in sides.items():
            cells = []
            for figure in FIGURES.values():
                each = sorted(figure(go[stretch]) for go in goes if stretch in go)
                cells.append(f"{statistics.median(each):.0f} ({each[0]:.0f} to {each[-1]:.0f})")
            print(f"| {stretch} | {name}, {len(goes)} goes | " + " | ".join(cells) + " |")
    for stretch in ["driving", "leaving_town", "chase", "arrested", "changing"]:
        for name, goes in sides.items():
            print(f"- {stretch}, {name}: {there(goes, stretch)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
