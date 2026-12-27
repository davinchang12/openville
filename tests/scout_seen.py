#!/usr/bin/env python3
"""python tests/scout_seen.py <out> <minutes> name=build ...: builds played as a phone by turns, as many rounds as fit.
Turns of the page over 50 ms by stretch: seen; seen without the time shader programs took to be made in them (plain); behind
the dark. Each arm against the first. Every long one that is seen is listed with the programs made in it."""
import json, math, os, pathlib, statistics, sys, time
import web_pace
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
until, longest, rounds = time.time() + float(sys.argv[2]) * 60, 0, []
arms = [arg.split("=") for arg in sys.argv[3:]]
print("MACHINE", next(line.split(":")[1].strip() for line in open("/proc/cpuinfo") if "model name" in line), flush=True)
KEYS = ("seen", "plain", "dark", "over100", "made", "over33", "work", "p95", "p99", "steps", "physics", "scripts", "rest", "draw")
while time.time() + longest * 1.05 < until:
    began, one, k = time.time(), {}, len(rounds) % len(arms)
    for name, build in arms[k:] + arms[:k]:
        got = web_pace.measure(build, out, f"{name}{len(rounds)}", float(os.environ.get("SLOW", 4)), "phone", (422, 195), True, False, 0, 1.0, False, False)
        if got["errors"] or not got["done"]:
            print(name, "went wrong", got["errors"][:3], "\n".join(got["said"][-25:])); sys.exit(1)
        said, every, parts = {}, [], []
        print("  STEPS", name, " ".join(f"{s['stretch']}:{s['steps_a_second']:.0f}{s['changes'] or ''}" for s in got["stretches"] if "steps_a_second" in s))
        for s in got["stretches"]:
            what, frames = s["stretch"], s["frames"]
            if what in ("title", "entering"): continue
            lit = s["page"][0] + s["light"][0] if s["light"] else (s["page"][1] if what == "arrested" else 0)
            rows = []
            for at, took in web_pace.turns_of(got, s):
                programs = [p for p in got["programs"] if at <= p["at"] < at + took]
                rows.append((took, sum(p["took"] for p in programs), at < lit))
                if took > 50 and at >= lit:
                    print(f"  LONG {name} {what} {(at - s['page'][0]) / 1000:.1f} s: {took:.0f} ms, {rows[-1][1]:.0f} of it {len(programs)} programs: "
                          + " | ".join(" ".join(d for d in p["defines"] if d.startswith(("USE_", "MODE_", "ADDITIVE", "BASE", "LIGHT", "SHADOW", "RENDER", "DISABLE")))[:160] + " " + ",".join(p["uniforms"]) for p in programs[:3]))
            every += rows
            said[what] = (rows, frames); parts += frames
        said["ALL"] = (every, parts)
        one[name] = {}
        for what, (rows, frames) in said.items():
            see = [r for r in rows if not r[2]] or [(0, 0, False)]
            mean = lambda i: statistics.mean(f[i] for f in frames) / 1000
            one[name][what] = {"seen": sum(r[0] > 50 for r in see), "plain": sum(r[0] - r[1] > 50 for r in see), "dark": sum(r[0] > 50 and r[2] for r in rows),
                "over100": sum(r[0] > 100 for r in see), "made": sum(r[1] for r in see), "over33": 100 * sum(r[0] > 33.4 for r in see) / len(see),
                "work": statistics.mean(r[0] for r in see), "p95": web_pace.share([r[0] for r in see], .95), "p99": web_pace.share([r[0] for r in see], .99),
                **{part: mean(2 + i) for i, part in enumerate(web_pace.PARTS)}}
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
