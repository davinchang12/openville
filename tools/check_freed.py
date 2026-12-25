#!/usr/bin/env python3
"""Finds things taken into a variable with a static type and only then asked if they are gone.

Godot raises an error and leaves the function as soon as a freed object goes into such a
variable, so the is_instance_valid() after it is never reached. Take it as a Variant first.

    python3 tools/check_freed.py
"""
import re
import subprocess
import sys

# `for one: Node3D in them:`, or `var one: Node3D = them[k]` (what a function returns has been
# through a variable of its type already).
TAKEN = re.compile(r"\t+(?:for (?P<each>\w+): (?P<kind>\w+) in |var (?P<one>\w+): (?P<type>\w+) = .*[\])]\s*$)")
FROM_A_LIST = re.compile(r"= [\w.]+(\[[^\]]+\])+\s*$|\.get\([^)]*\)\s*$")
LINES_AFTER = 3


def mistakes(path: str) -> list[str]:
    lines = open(path, encoding="utf-8").read().split("\n")
    found = []
    for i, line in enumerate(lines):
        taken = TAKEN.match(line)
        if not taken or "Variant" in (taken["kind"], taken["type"]):
            continue
        if taken["one"] and not FROM_A_LIST.search(line):
            continue
        name = taken["each"] or taken["one"]
        if f"is_instance_valid({name})" in "\n".join(lines[i + 1 : i + 1 + LINES_AFTER]):
            found.append(f"{path}:{i + 1}: take `{name}` as a Variant, or this fails when it is gone: {line.strip()}")
    return found


if __name__ == "__main__":
    files = subprocess.run(["git", "ls-files", "*.gd"], capture_output=True, text=True, check=True).stdout.split()
    wrong = [one for path in files for one in mistakes(path)]
    print("\n".join(wrong) or "Nothing gone is taken for something that is there.")
    sys.exit(1 if wrong else 0)
