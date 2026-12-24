#!/usr/bin/env python3
"""What the browser build weighs: each file as it is and as it travels.

    python tools/weigh_web.py build/web

Prints a Markdown table. GitHub Pages sends text and wasm with gzip, so that column is
what a player downloads the first time; after that the game is kept on the device.
"""
import gzip
import pathlib
import sys

# The first visit fetches these; the rest is icons, fallbacks that are rarely asked for, and
# the car radio's songs, each fetched when it is first played.
FIRST_VISIT = {".html", ".js", ".wasm", ".pck"}


def main() -> int:
    files = sorted((f for f in pathlib.Path(sys.argv[1]).rglob("*") if f.is_file()), key=lambda f: -f.stat().st_size)
    print("| File | As it is | Downloaded (gzip) |")
    print("|---|---|---|")
    whole, travels = 0, 0
    for file in files:
        data = file.read_bytes()
        packed = min(len(data), len(gzip.compress(data, 6)))
        if file.suffix in FIRST_VISIT and "offline" not in file.name:
            whole += len(data)
            travels += packed
        print(f"| {file.name} | {len(data):,} | {packed:,} |")
    print(f"| **First visit** | **{whole:,}** | **{travels:,}** |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
