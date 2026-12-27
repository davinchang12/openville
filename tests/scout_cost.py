#!/usr/bin/env python3
"""python tests/scout_cost.py <out> <minutes> name=build ...: what an average picture consists of. The first arm has no timing in
it: its parts are what a picture costs; the others say by name (BASE lines) how the scripts share theirs."""
import collections, pathlib, statistics, sys, time
import web_pace
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
until, longest, n = time.time() + float(sys.argv[2]) * 60, 0, 0
arms = [arg.split("=") for arg in sys.argv[3:]]
print("MACHINE", next(line.split(":")[1].strip() for line in open("/proc/cpuinfo") if "model name" in line), flush=True)
parts, spans = collections.defaultdict(list), collections.defaultdict(list)
while time.time() + longest * 1.05 < until:
    began, k = time.time(), n % len(arms)
    for name, build in arms[k:] + arms[:k]:
        got = web_pace.measure(build, out, f"{name}{n}", 4, "phone", (422, 195), True, False, 0, 1.0, False, False)
        if got["errors"] or not got["done"]:
            print(name, "went wrong", got["errors"][:3], "\n".join(got["said"][-25:])); sys.exit(1)
        for s in got["stretches"]:
            if s["stretch"] in ("title", "entering"): continue
            mean = lambda i: statistics.mean(f[i] for f in s["frames"])
            parts[name, s["stretch"]].append([statistics.mean(t for _, t in web_pace.turns_of(got, s)), mean(1)] + [mean(2 + i) / 1000 for i in range(len(web_pace.PARTS))] + [len(s["frames"])])
        for line in got["said"]:
            if line.startswith("BASE "):
                stretch, what = line[5:].split(" ", 1)
                what, rest = what.rsplit(" ms a picture, ", 1)
                what, took = what.rsplit(" ", 1)
                spans[name, stretch, what].append((float(took), float(rest.split()[0])))
        print("  played", name, n, flush=True)
    n += 1; longest = max(longest, time.time() - began)
for (name, stretch), rows in sorted(parts.items(), key=lambda one: (one[0][1], one[0][0])):
    said = [statistics.mean(r[i] for r in rows) for i in range(len(rows[0]))]
    print(f"PARTS {stretch} {name} ({len(rows)} goes): picture {said[0]:.1f} ms; steps a picture {said[1]:.2f}; " + "; ".join(f"{p} {v:.2f}" for p, v in zip(web_pace.PARTS, said[2:])) + f"; pictures {said[-1]:.0f}")
for name, _ in arms[1:]:
    for stretch in ("driving", "chase", "arriving", "standing"):
        rows = [(sum(v[0] for v in vs) / n, sum(v[1] for v in vs) / n, w) for (a, s, w), vs in spans.items() if (a, s) == (name, stretch)]
        for took, calls, what in sorted(rows, reverse=True)[:45]:
            print(f"COST {name} {stretch} {what} {took:.3f} ms, {calls:.1f} calls")
