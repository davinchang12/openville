#!/usr/bin/env python3
"""python tests/scout_hitch.py <build> <out> <minutes>: every picture over 50 ms as a phone, where it was, whether behind
the dark, and what was in it."""
import collections, json, pathlib, sys, time
import web_pace
out = pathlib.Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
until, longest, go = time.time() + float(sys.argv[3]) * 60, 0, 0
print("MACHINE", next(line.split(":")[1].strip() for line in open("/proc/cpuinfo") if "model name" in line), flush=True)
total = collections.Counter(); names = collections.defaultdict(collections.Counter); pictures = collections.Counter()
while time.time() + longest * 1.05 < until:
    began = time.time()
    got = web_pace.measure(sys.argv[1], out, f"go{go}", 4, "phone", (422, 195), True, False, 0, 1.0, len(sys.argv) > 4)
    if got["errors"] or not got["done"]:
        print("went wrong", got["errors"][:5], "\n".join(got["said"][-25:])); sys.exit(1)
    for line in got["said"]:
        if line.startswith("BASE ") or go == 0 and line.startswith("EACH "): print(line)
    for one in got["stretches"]:
        frames, what = one["frames"], one["stretch"]
        lit = one["light"][1] if one["light"] else (len(frames) if what == "arrested" else 0)
        work = [sum(f[2:7]) / 1000 for f in frames]
        at = [0.0]
        for f in frames: at.append(at[-1] + f[0] / 1e6)
        where = lambda n: what + (" DARK" if n < lit else " lit" if what == "arrested" else "")
        for n in range(len(frames)): pictures[where(n)] += 1
        mean = lambda ws: sum(ws) / max(len(ws), 1)
        print(f"GO {go} {what}: {len(frames)} pictures, dark {lit}, work {mean(work):.1f}, over 50: {sum(w > 50 for w in work[:lit])} dark {sum(w > 50 for w in work[lit:])} seen, yard {one['yardstick']:.0f}; "
              + " ".join(f"{part} {mean([f[2 + i] for f in frames]) / 1000:.1f}" for i, part in enumerate(web_pace.PARTS)), flush=True)
        for number, added, took, rest in one["hitches"]:
            if work[number] <= 45: continue
            f = frames[number]; k = where(number)
            if work[number] > 50:
                total[k] += 1
                for name, ms in took.items(): names[k][name] += float(ms)
                names[k]["(put off)"] += rest["put off"]; names[k]["(freeing)"] += rest["freeing"]; names[k]["(draw)"] += f[6] / 1000; names[k]["(engine steps)"] += f[3] / 1000
            print(f"  {k} {at[number]:.1f} s, picture {number}: {work[number]:.0f} ms, {f[1]} steps, " + " ".join(f"{web_pace.PARTS[i]} {f[2 + i] / 1000:.0f}" for i in range(5))
                  + " | " + " ".join(f"{a}={b}" for a, b in sorted(took.items(), key=lambda kv: -kv[1])[:16]) + f" | off {rest['put off']} free {rest['freeing']} | " + " ".join(f"{a}:{b}" for a, b in sorted(added.items(), key=lambda kv: -kv[1])[:5]))
    go += 1
    longest = max(longest, time.time() - began)
print("GOES", go)
for k, n in total.most_common():
    print(f"SUM {k}: {n / go:.1f} over 50 a go of {pictures[k] / go:.0f}; ms in each: " + "; ".join(f"{a} {b / n:.1f}" for a, b in names[k].most_common(24)))
