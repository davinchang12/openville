#!/usr/bin/env python3
"""python tests/scout_profile.py <out> <goes> <build>: the same route as Pace, with the browser's profiler on (every 0.5 ms) in an
engine that kept its functions' names. By stretch: the engine's functions by the time in themselves, by groups, who calls the
dearest, what is in no script; all stacks go to <out>/stacks.json.gz, added up."""
import collections, gzip, json, pathlib, re, statistics, sys
import web_pace
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
print("MACHINE", next(line.split(":")[1].strip() for line in open("/proc/cpuinfo") if "model name" in line), flush=True)
kept = {}
def keep(profile, begun, watched):
    kept["profile"], kept["begun"] = profile, begun
    return []
web_pace._functions = keep
def short(name):
    """Without its arguments and what it is a template of."""
    if re.fullmatch(r"\([a-z ]+\)", name):
        return name  # (the browser's own: idle, program, garbage collector)
    name = re.sub(r"\(anonymous namespace\)::", "", name).replace("operator ", "operator_")
    kind = re.search(r"\b(?:A?HashMap|HashSet|RBMap|RBSet)<([\w:]+)", name.split("(")[0])
    was = None
    while was != name:
        was, name = name, re.sub(r"<[^<>]*>", "", name)
    was = None
    while was != name:
        was, name = name, re.sub(r"\([^()]*\)", "", name)
    return re.sub(r"\s*const$|\[clone[^\]]*\]", "", name).strip().split(" ")[-1] + (f"[{kind[1]}]" if kind else "") or "?"
WANTED = ("standing", "driving", "chase")
stacks = {w: collections.Counter() for w in WANTED}  # stack (outermost first) -> ms
pictures, work, plain = collections.Counter(), collections.defaultdict(list), collections.defaultdict(list)
for go in range(int(sys.argv[2])):
    for profiled in ((True, False) if go < 1 else (True,)):
        got = web_pace.measure(sys.argv[3], out, f"go{go}{profiled}", 4, "phone", (422, 195), True, profiled, 0, 1.0, False, False)
        if got["errors"] or not got["done"]:
            print("went wrong", got["errors"][:3], "\n".join(got["said"][-25:])); sys.exit(1)
        spells = {}
        for s in got["stretches"]:
            if s["stretch"] in WANTED:
                turns = web_pace.turns_of(got, s)
                (work if profiled else plain)[s["stretch"]] += [t for _, t in turns]
                if profiled:
                    spells[s["stretch"]] = turns; pictures[s["stretch"]] += len(turns)
        print("  played", go, profiled, flush=True)
        if not profiled: continue
        profile, at = kept["profile"], kept["begun"]
        nodes = {n["id"]: n for n in profile["nodes"]}
        above = {c: n["id"] for n in profile["nodes"] for c in n.get("children", [])}
        paths = {}
        def path(i):
            if i not in paths:
                f = nodes[i]["callFrame"]
                paths[i] = (path(above[i]) if i in above else ()) + (short(f["functionName"]) if f["functionName"] else f"?{f['lineNumber']}:{f['columnNumber']}",)
            return paths[i]
        sys.setrecursionlimit(100000)
        spans = sorted((a, a + t, w) for w, turns in spells.items() for a, t in turns); k = 0
        for number, gap in zip(profile["samples"], profile["timeDeltas"]):
            at += gap / 1000
            while k < len(spans) and spans[k][1] < at: k += 1
            if k < len(spans) and spans[k][0] <= at: stacks[spans[k][2]][path(number)] += gap / 1000
        if not any("GDScriptFunction::call" in p for p in stacks["driving"]):
            print("no names:", stacks["driving"].most_common(5)); sys.exit(1)
with gzip.open(out / "stacks.json.gz", "wt") as f:
    json.dump({w: {"pictures": pictures[w], "stacks": [[list(p), round(t, 2)] for p, t in c.items()]} for w, c in stacks.items()}, f)
CALL = "GDScriptFunction::call"
for w in WANTED:
    n, c = pictures[w], stacks[w]; whole = sum(c.values())
    print(f"== {w}: {n} pictures of {statistics.mean(work[w]):.1f} ms with the profiler on, {statistics.mean(plain[w]):.1f} without; {whole / n:.1f} ms a picture sampled")
    own, whole_of, callers = collections.Counter(), collections.Counter(), collections.defaultdict(collections.Counter)
    for p, t in c.items():
        own[p[-1]] += t
        for name in set(p): whole_of[name] += t
        callers[p[-1]][" < ".join(reversed(p[-4:-1]))] += t
    inside = sum(t for p, t in c.items() if CALL in p)
    print(f"INSIDE {w}: under a script {inside / n:.2f} ms a picture, not under any {(whole - inside) / n:.2f}")
    for name, t in own.most_common(70): print(f"SELF {w} {t / n:.3f} ms {100 * t / whole:.1f} % {name}")
    for name, t in whole_of.most_common(90): print(f"WITH {w} {t / n:.3f} ms {name}")
    for name, _ in own.most_common(25):
        print(f"WHO {w} {name}: " + "; ".join(f"{t / n:.3f} {who}" for who, t in callers[name].most_common(5)))
