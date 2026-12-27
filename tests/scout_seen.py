#!/usr/bin/env python3
"""python tests/scout_seen.py <out> <minutes> name=build ...: builds played as a phone by turns, as many rounds as fit;
pictures over 50 ms by stretch: seen, seen without a shader (under 20 ms of drawing), behind the dark; each arm against the first."""
import json, math, pathlib, statistics, sys, time
import web_pace
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
until, longest, rounds = time.time() + float(sys.argv[2]) * 60, 0, []
arms = [arg.split("=") for arg in sys.argv[3:]]
print("MACHINE", next(line.split(":")[1].strip() for line in open("/proc/cpuinfo") if "model name" in line), flush=True)
KEYS = ("seen", "plain", "dark", "over100", "over33", "late", "work", "p99")
while time.time() + longest * 1.05 < until:
    began, one, k = time.time(), {}, len(rounds) % len(arms)
    for name, build in arms[k:] + arms[:k]:
        got = web_pace.measure(build, out, f"{name}{len(rounds)}", 4, "phone", (422, 195), True, False, 0, 1.0, False)
        if got["errors"] or not got["done"]:
            print(name, "went wrong", got["errors"][:3], "\n".join(got["said"][-25:])); sys.exit(1)
        said, every = {}, []
        for s in got["stretches"]:
            what, frames = s["stretch"], s["frames"]
            if what in ("title", "entering"): continue
            lit = s["light"][1] if s["light"] else (len(frames) if what == "arrested" else 0)
            rows = [(sum(f[2:7]) / 1000, f[6] / 1000, f[0] / 1000, n < lit) for n, f in enumerate(frames)]
            every += rows
            said[what] = rows
        said["ALL"] = every
        one[name] = {}
        for what, rows in said.items():
            see = [r for r in rows if not r[3]] or [(0, 0, 0, False)]
            one[name][what] = {"seen": sum(r[0] > 50 for r in see), "plain": sum(r[0] > 50 and r[1] < 20 for r in see), "dark": sum(r[0] > 50 and r[3] for r in rows),
                "over100": sum(r[0] > 100 for r in see), "over33": 100 * sum(r[0] > 33.4 for r in see) / len(see), "late": 100 * sum(r[2] > 41.7 for r in see) / len(see),
                "work": statistics.mean(r[0] for r in see), "p99": web_pace.share([r[0] for r in see], .99)}
        print(len(rounds), name, " ".join(f"{w}:{v['seen']}/{v['plain']}/{v['dark']}/{v['work']:.1f}" for w, v in one[name].items()), flush=True)
    rounds.append(one)
    longest = max(longest, time.time() - began)
print("ROUNDS", len(rounds)); print("JSON", json.dumps(rounds))
base = arms[0][0]
for name, _ in arms[1:]:
    for what in rounds[0][base]:
        said = []
        for key in KEYS:
            off = [r[name][what][key] - r[base][what][key] for r in rounds]
            error = statistics.stdev(off) / math.sqrt(len(off)) if len(off) > 1 else 0
            said.append(f"{key} {statistics.mean(r[base][what][key] for r in rounds):.1f}->{statistics.mean(r[name][what][key] for r in rounds):.1f}(±{error:.1f})")
        print(f"AB {name} {what}: " + "; ".join(said))
