#!/usr/bin/env python3
"""Plays builds in turn on this machine, several goes each, and sets them side by side.

    python tests/web_threads.py out phone 3 one=build/one engine=build/many:0 workers=build/many:1

After the colon: window.workers, 0 for the game's own building on the page's thread.
"""
import json
import pathlib
import statistics
import sys

import web_pace


def figures(got: dict) -> dict:
    out = {}
    for one in got["stretches"]:
        turns = sorted(took for _, took in web_pace.turns_of(got, one))
        if not turns:
            continue
        out[one["stretch"]] = {
            "median": web_pace.share(turns, 0.5), "95 %": web_pace.share(turns, 0.95), "99 %": web_pace.share(turns, 0.99), "worst": turns[-1],
            "over 33 ms": sum(t > 33.4 for t in turns), "over 50 ms": sum(t > 50 for t in turns),
            "drawing": statistics.median(frame[6] for frame in one["frames"]) / 1000,
            "pictures": len(turns), "yardstick": one["yardstick"], "rescues": one["rescues"],
        }
    out["the whole game"] = {
        "load s": got["started"] / 1000, "heap MB": got["heap"] / 2**20, "page MB": got["held"].get("renderer", 0), "gpu MB": got["held"].get("GPU", 0),
        "cpu s": got["cpu"].get("renderer", 0), "shown s": (got["marks"][-1]["at"] - got["marks"][0]["at"]) / 1000,
    }
    return out


def main() -> int:
    out, device, goes = pathlib.Path(sys.argv[1]), sys.argv[2], int(sys.argv[3])
    out.mkdir(parents=True, exist_ok=True)
    phone = device == "phone"
    builds = [one.split("=") for one in sys.argv[4:]]
    all_of, failed = {name: [] for name, _ in builds}, []
    for go in range(goes):
        for name, where in builds[go % len(builds):] + builds[:go % len(builds)]:
            path, workers, apart = (where + ":0:0").split(":")[:3]
            got = web_pace.measure(path, out, f"{name}_{go}", 4 if phone else 1, "phone" if phone else "browser", (422, 195) if phone else (480, 270), True, False, 0, 1, False, f"window.workers = {workers}; window.apart = {apart}")
            (out / f"{device}_{name}_{go}.json").write_text(json.dumps(got))
            errors = got["errors"] + (["did not play to the end"] if not got["done"] else []) + (["sounds with nothing in them"] if got["sounds"]["silent"] or not got["sounds"]["begun"] else [])
            print(f"{device}, go {go}, {name}: {len(got['stretches'])} stretches, {errors or 'no errors'}", flush=True)
            if errors:
                failed.append(name)
                print("\n".join(got["said"][-40:]), flush=True)
            else:
                all_of[name].append(figures(got))
    (out / f"{device}_figures.json").write_text(json.dumps(all_of))
    stretches = next((list(all_[0]) for all_ in all_of.values() if all_), [])
    for stretch in stretches:
        columns = list(next(all_[0][stretch] for all_ in all_of.values() if all_))
        print(f"\n#### {device}: {stretch}\n\n| build | " + " | ".join(columns) + " |\n|---|" + "---|" * len(columns))
        for name, all_ in all_of.items():
            cells = []
            for column in columns:
                values = [one[stretch][column] for one in all_ if stretch in one]
                cells.append(f"{statistics.median(values):.1f} ({min(values):.1f}-{max(values):.1f})" if values else "-")
            print(f"| {name} | " + " | ".join(cells) + " |")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
