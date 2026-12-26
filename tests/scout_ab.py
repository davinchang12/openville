#!/usr/bin/env python3
"""python tests/scout_ab.py <out> <minutes> name=build name=build ...: builds played by turns as a phone,
as many rounds as fit, and what each takes against the first."""
import json, math, pathlib, re, statistics, sys, time
import web_pace
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
until = time.time() + float(sys.argv[2]) * 60
options = dict(arg[2:].split("=") for arg in sys.argv[3:] if arg.startswith("--"))
arms = [arg.split("=") for arg in sys.argv[3:] if not arg.startswith("--")]
quality, slow = options.get("quality", "phone"), float(options.get("slow", 4))
size = tuple(int(n) for n in options.get("size", "422x195").split("x"))
hollow = options.get("hollow", "1") == "1"
rounds, longest = [], 0
table = {}


def avenue(stretch: dict) -> dict:
    """What was missing ahead at top speed: share of pictures with a block without walls nearer than so far, and with one not solid."""
    gaps = stretch.get("gaps") or []
    if not gaps:
        return {}
    gaps = gaps[len(gaps) // 10:]  # (put down there, it begins with nothing)
    stood = sorted(stretch["stood_at"])[: ]
    return {**{f"bare{m}": 100 * sum(g[0] < m for g in gaps) / len(gaps) for m in (15, 30, 45, 60, 75)}, "soft45": 100 * sum(g[2] < 45 for g in gaps) / len(gaps),
            "nearest_bare": min(g[0] for g in gaps), "nearest_soft": min(g[2] for g in gaps), "stood_p10": stood[len(stood) // 10] if stood else 0, "stood_median": stood[len(stood) // 2] if stood else 0, "stood_n": len(stood)}


beat = {}


def why(arm: str, stretch: dict) -> None:
    """What went before every picture that judders: late, a step too few or too many though in time, or neither."""
    frames = [f for f in stretch["frames"] if len(f) > 19]
    if not frames:
        return
    usual_steps = statistics.mode(f[1] for f in frames)
    n = beat.setdefault((arm, stretch["stretch"]), {})
    add = lambda what, by=1: n.__setitem__(what, n.get(what, 0) + by)
    late = [f[0] > 41700 for f in frames]
    for f, l in zip(frames, late):
        add("pictures"); add("late", l); add(f"steps {f[1]}"); add(f"in time, steps {f[1]}", not l)
    for what, (at, who) in web_pace.SEEN.items():
        for k in range(3, len(frames) - 2):
            about = frames[k - 3:k + 3]
            if who is not None and len({f[who] for f in about}) > 1 or not any(frames[k][at:at + 3]):
                continue
            gone = [math.dist(a[at:at + 3], b[at:at + 3]) for a, b in zip(about, about[1:])]
            took = [(b[8] - a[8]) / 1e6 for a, b in zip(about, about[1:])]
            usual = sum(gone) / sum(took)
            if max(gone) > web_pace.PUT or usual <= web_pace.MOVES or abs(gone[2] / took[2] / usual - 1) <= web_pace.OFF:
                continue
            near, odd = any(late[k - 2:k + 1]), any(f[1] != usual_steps for f in frames[k - 1:k + 2])
            kind = "after a late one" if near else "odd steps, in time" if odd else "neither"
            add(f"{what}: {kind}")
            if what == "camera" and not near and n.get("shown", 0) < 14:
                add("shown")
                print(f"  JUDDER {arm} {stretch['stretch']} {k}: {kind}, steps {[f[1] for f in about]}, ms {[round(t * 1000) for t in took]}, m/s {[round(g / t, 1) for g, t in zip(gone, took)]}, you {[round(math.dist(a[12:15], b[12:15]) / t, 1) for a, b, t in zip(about, about[1:], took)]}")


while time.time() + longest * 1.05 < until:
    began, one = time.time(), {}
    k = len(rounds) % len(arms)
    order = arms[k:] + arms[:k]
    if len(rounds) // len(arms) % 2:
        order.reverse()
    for name, build in order:
        got = web_pace.measure(build, out, f"{name}{len(rounds)}", slow, quality, size, hollow, False, 0, 1.0, options.get("each") == "1")
        if got["errors"] or not got["done"]:
            print(name, "went wrong", got["errors"][:3], "\n".join(got["said"][-15:]))
            sys.exit(1)
        for line in got["said"]:
            m = re.match(r"EACH (\S+) (steps|frame) (\S+)\s+([\d.]+) ms a frame,\s+([\d.]+) calls", line.strip())
            if m:
                table.setdefault((m[1], m[2], m[3]), {}).setdefault(name, {})[len(rounds)] = (float(m[4]), float(m[5]))
        said = {}
        for index, stretch in enumerate(got["stretches"]):
            work = [took for _, took in web_pace.turns_of(got, stretch)]
            frames = stretch["frames"]
            first, then = got["marks"][index * 2:index * 2 + 2]
            even = web_pace.evenness(stretch)
            why(name, stretch)
            said[stretch["stretch"]] = {"work": statistics.mean(work), "p95": web_pace.share(work, .95), "worst": max(work), "over33": 100 * sum(t > 33.4 for t in work) / len(work), "over50": 100 * sum(t > 50 for t in work) / len(work),
                "gap33": 100 * sum(f[0] > 41700 for f in frames) / len(frames), "judder_car": 100 * even["a car"][0] if "a car" in even else None, "rough": even["you"][1] if "you" in even else None,
                **avenue(stretch), "blocks": stretch["blocks"],
                "gap": statistics.mean(f[0] / 1000 for f in frames),
                **{part: statistics.mean(f[2 + i] / 1000 for f in frames) for i, part in enumerate(web_pace.PARTS)}, "n_steps": statistics.mean(f[1] for f in frames),
                "yard": stretch["yardstick"], "judder_you": 100 * even["you"][0] if "you" in even else None, "judder_camera": 100 * even["camera"][0] if "camera" in even else None,
                "draws": (then["calls"]["draws"] - first["calls"]["draws"]) / len(frames) if hollow else 0, "people": stretch["people"], "cars": stretch["cars"], "metres": stretch["metres"]}
        one[name] = said
        print(len(rounds), name, " ".join(f"{s}:{v['work']:.1f}" for s, v in said.items()), flush=True)
    rounds.append(one)
    (out / "ab.json").write_text(json.dumps(rounds))
    longest = max(longest, time.time() - began)
(out / "ab.json").write_text(json.dumps(rounds))
base = arms[0][0]
print("MACHINE", next(line.split(":")[1].strip() for line in open("/proc/cpuinfo") if "model name" in line))
print(f"machine's yardstick {statistics.mean(v['yard'] for one in rounds for arm in one.values() for v in arm.values()):.1f} ms")
WHAT = ["work", "n_steps", "p95", "over33", "over50", "gap33", "judder_you", "judder_camera", "judder_car", "draws", "rough", "steps", "physics", "scripts", "rest", "draw", "people", "cars", "metres"]
AVENUE = ["bare15", "bare30", "bare45", "bare60", "bare75", "soft45", "nearest_bare", "nearest_soft", "stood_p10", "stood_median", "stood_n"]
for name, _ in arms[1:]:
    print(f"\n### {name} against {base}, {len(rounds)} rounds (difference, standard error, share)")
    both = [s for s in ("driving", "chase") if s in rounds[0][base]]
    for stretch in [s for s in rounds[0][base] if s != "arriving"] + ["driving+chase", "all"]:
        cells = []
        for what in WHAT + (AVENUE if stretch == "avenue" else []):
            of = lambda one, arm: statistics.mean(one[arm][s][what] or 0 for s in (both if stretch == "driving+chase" else [s for s in one[arm] if s != 'arriving'] if stretch == "all" else [stretch]))
            was, off = [of(one, base) for one in rounds], [of(one, name) - of(one, base) for one in rounds]
            error = statistics.stdev(off) / math.sqrt(len(off)) if len(off) > 1 else 0
            cells.append(f"{what} {statistics.mean(was):.2f}{statistics.mean(off):+.2f}±{error:.2f}" + (f" ({100 * statistics.mean(off) / statistics.mean(was):+.0f}%)" if statistics.mean(was) else ""))
        print(f"{stretch}: " + "; ".join(cells))

for name, _ in arms[1:]:
    for stretch in dict.fromkeys(k[0] for k in table):
        rows = []
        for (where, kind, who), by in table.items():
            if where != stretch:
                continue
            get = lambda arm, i: [by.get(arm, {}).get(n, (0, 0))[i] for n in range(len(rounds))]
            off = [b - a for a, b in zip(get(base, 0), get(name, 0))]
            error = statistics.stdev(off) / math.sqrt(len(off)) if len(off) > 1 else 0
            rows.append((statistics.mean(off), error, statistics.mean(get(base, 0)), statistics.mean(get(base, 1)), statistics.mean(get(name, 1)), kind, who))
        for kind in ("steps", "frame"):
            print(f"SUM {name} {stretch} {kind}: {sum(r[2] for r in rows if r[5] == kind):.2f} {sum(r[0] for r in rows if r[5] == kind):+.2f} ms")
        for off, error, was, calls, now, kind, who in sorted(rows, key=lambda r: -abs(r[0]))[:14]:
            print(f"WHO {name} {stretch} {kind} {who}: {was:.2f} {off:+.2f}+-{error:.2f} ms, calls {calls:.1f} -> {now:.1f}")

for (arm, stretch), n in sorted(beat.items(), key=lambda one: one[0][::-1]):
    print(f"WHY {stretch} {arm}: " + "; ".join(f"{k} {v}" for k, v in sorted(n.items()) if v and k != "shown"))
