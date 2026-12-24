#!/usr/bin/env python3
"""Makes a table of what the script debugger adds up while tests/pace.gd plays (see there):
for each stretch, the functions that take most, by themselves and with all they call, and
those that take longest each time. Reads the game's output from its standard input. Times
are milliseconds a frame, or a call."""
import json
import re
import sys

TOTALS = re.compile(r"total: ([\d.e-]+)/.*self: ([\d.e-]+)/.*tcalls: (\d+)")
SHOWN = 400


def main() -> int:
    stretch, adding, name = "", False, ""
    found = {}
    for line in sys.stdin:
        line = line.rstrip("\n")
        if line.startswith("PACE_BEGIN "):
            stretch = line.split(" ", 1)[1]
        elif line.startswith("ACCUMULATED"):
            adding, found = True, {}
        elif line.startswith("PACE {"):
            adding = False
            show(stretch, found, json.loads(line[5:]))
        elif line.startswith("FRAME") or line.startswith("BEGIN PROFILING"):
            adding = False
        elif adding:
            numbers = TOTALS.search(line)
            if numbers and max(float(numbers[1]), float(numbers[2])) < 1e4:  # (what ran on another thread gets a time from nowhere)
                found[name] = (float(numbers[1]), float(numbers[2]), int(numbers[3]))
            elif not numbers and re.match(r"\d+:", line):
                name = line.split(":", 1)[1].replace("res://core/", "")
        elif "ERROR" in line or line.startswith("PACE_"):
            print(line)
    return 0


def show(stretch: str, found: dict, pace: dict) -> None:
    frames = max(len(pace["frames"]), 1)
    whole = sum(one[1] for one in found.values()) * 1000 / frames
    print(f"\n## {stretch}: {frames} frames, {whole:.2f} ms of script a frame ({pace['people']} people, {pace['cars']} cars, {pace['metres']} m, {pace['rescues']} rescues)")
    for title, key in (("by themselves", 1), ("with what they call", 0)):
        print(f"\n{title}")
        for name, one in sorted(found.items(), key=lambda item: -item[1][key])[:SHOWN]:
            print(f"{one[key] * 1000 / frames:8.3f}  {one[2] / frames:8.1f} calls  {name}")
    print("\neach time, with what they call")
    for name, one in sorted(found.items(), key=lambda item: -item[1][0] / max(item[1][2], 1))[:SHOWN]:
        print(f"{one[0] * 1000 / max(one[2], 1):8.3f}  {one[2]:8d} calls  {name}")


if __name__ == "__main__":
    sys.exit(main())
