#!/usr/bin/env python3
"""What drawing each picture of tests/look.gd takes, on a branch and on its base.

    python tools/compare_looks.py base.log branch.log

Prints a Markdown table. Draw calls and triangles do not depend on the machine that drew
the pictures, so they compare between runs; times on a machine with no graphics card
would say nothing about a player's, so there are none.
"""
import re
import sys

LINE = re.compile(r"^LOOK (\S+) draw_calls=(\d+) primitives=(\d+)", re.M)


def read(path: str) -> dict:
    try:
        with open(path, encoding="utf-8", errors="replace") as log:
            return {name: (int(calls), int(tris)) for name, calls, tris in LINE.findall(log.read())}
    except FileNotFoundError:
        return {}


def change(old: int, new: int) -> str:
    return "" if old == 0 else f" ({(new - old) / old:+.0%})"


def main() -> int:
    base, branch = read(sys.argv[1]), read(sys.argv[2])
    if not branch:
        print("No pictures were drawn on the branch: see its log.")
        return 1
    print("| Picture | Draw calls, base | Draw calls, branch | Triangles, base | Triangles, branch |")
    print("|---|---|---|---|---|")
    for name, (calls, tris) in branch.items():
        old_calls, old_tris = base.get(name, (0, 0))
        print(f"| {name} | {old_calls or '–'} | {calls}{change(old_calls, calls)} | {old_tris or '–'} | {tris}{change(old_tris, tris)} |")
    gone = [name for name in base if name not in branch]
    if gone:
        print(f"\nOn the base and not on the branch ({len(gone)}): {', '.join(gone)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
