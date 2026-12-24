#!/usr/bin/env python3
"""How smoothly the browser build runs: plays the route of tests/pace.gd in Chromium and
says, for each stretch, how long the frames took and what in them took it.

    python tests/web_pace.py build/pace out [--unseen] [--slow=4] [--quality=browser] [--size=480x270]

The build is one with tests/pace.tscn as its main scene (.github/workflows/perf.yml).

There is no graphics card here, so what is carried over to a player's device is the work on
the game's own thread: the scripts, the physics, and the engine's side of drawing. The time
between frames is not: the pictures are drawn by the processor, and even in a small window
that takes so long that the game never gets to its own pace. So there are two ways to run
it: as it is, for what drawing takes on the game's thread, and with --unseen, nothing drawn,
for all the rest, at the pace a player has it. --slow slows the page's thread down, as Chrome's own tools do for a
phone. Every time is in milliseconds.
"""
import functools
import http.server
import json
import pathlib
import statistics
import sys
import threading

from playwright.sync_api import sync_playwright

PARTS = ["steps", "physics", "scripts", "rest", "draw"]
# Every turn of the page's own loop: when, and how long it kept the thread. And what kept it
# outside of those (sound is mixed in between).
WATCH = """(() => {
    const ask = window.requestAnimationFrame.bind(window);
    window.turns = []; window.longs = [];
    window.requestAnimationFrame = (then) => ask((at) => { const from = performance.now(); then(at); turns.push([from, performance.now() - from]); });
    new PerformanceObserver((list) => { for (const one of list.getEntries()) longs.push([one.startTime, one.duration]); }).observe({ entryTypes: ['longtask'] });
})()"""


class Isolated(http.server.SimpleHTTPRequestHandler):
    """(With these a page's clock is good to 5 us instead of 100.)"""
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        super().end_headers()

    def log_message(self, *_args):
        pass


def share(values: list, part: float) -> float:
    return sorted(values)[min(int(len(values) * part), len(values) - 1)] if values else 0.0


def measure(build: str, slow: float, quality: str, size: tuple, unseen: bool) -> dict:
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Isolated, directory=build))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    said, stretches = [], []
    done = threading.Event()

    def heard(message) -> None:
        text = message.text
        if text.startswith("PACE {"):
            stretches.append(json.loads(text[5:]))
        else:
            said.append(text)
            if text.startswith("PACE_"):
                print("  " + text, flush=True)
            if text.startswith("PACE_DONE"):
                done.set()

    with sync_playwright() as play:
        browser = play.chromium.launch(args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
        page = browser.new_page(viewport={"width": size[0], "height": size[1]})
        page.set_default_timeout(300_000)
        page.on("console", heard)
        page.on("pageerror", lambda error: said.append(f"PAGE ERROR {error}"))
        page.add_init_script(WATCH + (";window.unseen = true" if unseen else ""))
        if slow > 1:
            page.context.new_cdp_session(page).send("Emulation.setCPUThrottlingRate", {"rate": slow})
        page.goto(f"http://127.0.0.1:{server.server_port}/?quality={quality}", wait_until="commit")
        waited = 0
        while not done.is_set() and waited < 900:
            page.wait_for_timeout(1000)
            waited += 1
            if waited == 60:
                page.screenshot(path=str(out / f"at_60s_{quality}_{slow:g}.png"), timeout=60_000)
        turns, longs = page.evaluate("[turns, longs]")
        browser.close()
    server.shutdown()
    errors = [line for line in said if "SCRIPT ERROR" in line or "PAGE ERROR" in line or "Parse Error" in line]
    return {"stretches": stretches, "turns": turns, "longs": longs, "errors": errors, "said": said, "done": done.is_set()}


def report(got: dict) -> list:
    lines = ["| stretch | frames | steps a frame | work: median | 95 % | worst | " + " | ".join(PARTS) + " | between frames: median | 95 % | over 50 ms | yardstick |",
             "|---|" + "---|" * (12 + len(PARTS) - 1)]
    for one in got["stretches"]:
        frames = one["frames"]
        if not frames:
            continue
        begin, end = one["page"]
        turns = [took for at, took in got["turns"] if begin <= at <= end and took > 1.0]
        parts = [statistics.median(frame[2 + k] for frame in frames) / 1000 for k in range(len(PARTS))]
        between = [frame[0] / 1000 for frame in frames]
        lines.append(f"| {one['stretch']} | {len(frames)} | {statistics.mean(f[1] for f in frames):.1f} | {share(turns, 0.5):.1f} | {share(turns, 0.95):.1f} | {max(turns, default=0):.0f} | "
                     + " | ".join(f"{part:.1f}" for part in parts)
                     + f" | {share(between, 0.5):.0f} | {share(between, 0.95):.0f} | {sum(t > 50 for t in turns)} | {one['yardstick']:.1f} |")
    lines.append("")
    for one in got["stretches"]:
        lines.append(f"- {one['stretch']}: " + ", ".join(f"{key} {one[key]}" for key in ["metres", "rescues", "stars", "people", "cars", "nodes", "draw_calls"]))
        begin, end = one["page"]
        outside = [took for at, took in got["longs"] if begin <= at <= end]
        lines.append(f"  - long tasks: {len(outside)}, {sum(outside):.0f} ms")
        worst = sorted(one["hitches"], key=lambda h: -sum(one["frames"][h[0]][2:7]))[:8]
        for index, added in worst:
            frame = one["frames"][index]
            lines.append(f"  - frame {index}: {frame[1]} steps; " + ", ".join(f"{PARTS[k]} {frame[2 + k] / 1000:.0f}" for k in range(len(PARTS)))
                         + f"; {frame[7]} nodes came in " + str(dict(sorted(added.items(), key=lambda kv: -kv[1])[:6])))
    return lines


if __name__ == "__main__":
    options = dict((arg[2:] + "=").split("=")[:2] for arg in sys.argv[3:])
    out = pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    slow, quality = float(options.get("slow", 1)), options.get("quality", "browser")
    got = measure(sys.argv[1], slow, quality, tuple(int(n) for n in options.get("size", "480x270").split("x")), "unseen" in options)
    name = f"{quality}_{slow:g}" + ("_unseen" if "unseen" in options else "")
    (out / f"{name}.json").write_text(json.dumps(got))
    table = [f"### {quality}, {slow:g} times slowed down{', nothing drawn' if 'unseen' in options else ''}", ""] + report(got)
    print("\n".join(table))
    (out / f"{name}.md").write_text("\n".join(table) + "\n")
    if got["errors"] or not got["done"]:
        print("\n".join(got["said"][-60:]))
        sys.exit("it did not play to the end" if not got["done"] else f"it raised errors: {got['errors'][:5]}")
