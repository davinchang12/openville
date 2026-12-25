#!/usr/bin/env python3
"""How smoothly the browser build runs: plays the route of tests/pace.gd in Chromium and
says, for each stretch, how long the frames took and what in them took it.

    python tests/web_pace.py build/pace out [--hollow] [--slow=4] [--quality=browser] [--size=480x270] [--screen=90] [--profile] [--each] [--share=0.5] [--check [--than=build/main]]

The build is one with tests/pace.tscn as its main scene (.github/workflows/perf.yml).

There is no graphics card here, and a picture takes so long to draw that the game never
gets to its own pace. With --hollow the graphics card is asked for everything except to draw:
the engine does all its own work, the game keeps its pace, and what is left out is what the
graphics card does. So those times are what the page's own thread does, and carry over to a
player's device, faster or slower; how long its graphics card takes nobody can tell from here.
Without it the pictures are real and the times are not. --slow slows the page's thread down,
as Chrome's own tools do for a phone. --screen has it think the screen shows that many
pictures a second (Chrome's own here shows 60). --profile has Chrome say which functions the time
goes to, which itself takes time. --each times every script of the game, and says who it was in the longest pictures. --share plays only that much of each stretch. --check fails
when the game takes more than LIMITS; with --than, only if it is also clearly slower than that
other build, played after it. Every time is in milliseconds.
"""
import functools
import http.server
import json
import math
import pathlib
import statistics
import sys
import threading

from playwright.sync_api import sync_playwright

# From where on it is looked into, hollow, as a laptop and as a phone (four times slowed down).
# Times go by the yardstick, the same piece of script timed on the machine before and after
# each stretch. That does not even all of it out: the same game takes up to twice as many on
# one kind of processor as on another. So what is over these only counts if it is also
# SLOWER than main, played on the same machine (--than). (December 2026: a laptop 0.27 to
# 0.42 and 0.4 to 0.74, a phone 0.3 to 0.9 and 0.4 to 1.4.)
SLOWER = 1.25  # times
MORE = 3  # hitches, or shaders
FEW = 30  # frames: a median of fewer says nothing
# Put down somewhere else, the city is built round you first: with so much time a picture, so a
# picture takes four times as long until it stands. How long that is goes by the machine, and
# a median over both says no more than which of them was longer. So they are held against
# main one by one, and how long it took. (Not as a phone: there it seldom stands in the time
# there is, on main either, so all of it is one.)
STANDS = "until the city stands"
BUILDING, STANDING, LIT = ", the city being built", ", the city standing", ", in the light"
# Until the light comes back nobody sees how late a picture is, and as much as can be is built
# then: that is not held against a build, but how long it stays dark is, in ms. The game's own
# clock ends it at the latest (LONGEST_DARK in core/menu.gd), not how fast the machine is.
# (December 2026: a laptop 490 to 970, a phone 2800 to 4300.)
DARK = "until the light comes back"
LONGER = 300  # ms, than on main
LIMITS = {
    "browser": {
        "steps, physics and scripts": 0.55,  # yardsticks, the median of a stretch
        "work": 0.95,  # the same, with all that drawing takes
        STANDS: 400,  # yardsticks, once
        DARK: 1500,  # ms, once
        "hitch": 50,  # ms; and so many yardsticks:
        "hitch in yardsticks": 4.5,
        "hitches": 4,  # in the whole route
        "shaders": 12,  # made while playing, in the whole route (core/shader_warmth.gd)
    },
    "phone": {
        "steps, physics and scripts": 0.65,
        "work": 1.0,
        DARK: 4700,
        "hitch": 120,
        "hitch in yardsticks": 3.0,
        "hitches": 6,
        "shaders": 12,
    },
}
PARTS = ["steps", "physics", "scripts", "rest", "draw"]
# Every turn of the page's own loop: when, and how long it kept the thread.
WATCH = """(() => {
    const ask = window.screenOf ? screenOf(SCREEN) : window.requestAnimationFrame.bind(window);
    window.turns = []; window.marks = []; window.calls = {};
    window.requestAnimationFrame = (then) => ask((at) => { const from = performance.now(); then(at); turns.push([from, performance.now() - from]); });
    window.mark = () => {
        marks.push({ at: performance.now(), calls: Object.assign({}, calls), pace: [openville.refresh(), openville.apart, openville.step] });
        return performance.now();
    };
    // Every sound that begins or comes round again, and whether there is anything in it
    // (web/shell.html has a hand in that).
    window.sounds = { begun: 0, silent: 0 };
    const start = AudioBufferSourceNode.prototype.start, heard = new WeakMap();
    AudioBufferSourceNode.prototype.start = function (...when) {
        if (!heard.has(this.buffer)) {
            const all = new Float32Array(this.buffer.length);
            this.buffer.copyFromChannel(all, 0);
            heard.set(this.buffer, all.some((one) => one !== 0));
        }
        sounds.begun += 1;
        sounds.silent += heard.get(this.buffer) ? 0 : 1;
        return start.apply(this, when);
    };
})();"""
# A screen with turns of its own.
SCREEN = """window.screenOf = (rate) => {
    const turn = 1000 / rate;
    let asked = [], next = 0;
    function show() {
        const all = asked, at = Math.max(next, Math.floor(performance.now() / turn) * turn);
        asked = [];
        all.forEach((then) => then(at));
    }
    return (then) => {
        if (asked.push(then) === 1) {
            next = Math.max(next, Math.floor(performance.now() / turn) * turn) + turn;
            setTimeout(show, next - performance.now());
        }
        return 1;
    };
};"""
# What is asked of the graphics card, counted, and drawing left out.
HOLLOW = r"""(() => {
    const card = WebGL2RenderingContext.prototype;
    for (const [name, drawn] of [['drawArrays', 1], ['drawElements', 1], ['drawArraysInstanced', 1], ['drawElementsInstanced', 1],
            ['bufferData', 0], ['bufferSubData', 0], ['createBuffer', 0], ['linkProgram', 0], ['texImage2D', 0], ['texSubImage2D', 0]]) {
        const call = card[name], kind = drawn ? 'draws' : name;
        calls[kind] = 0;
        card[name] = drawn ? function () { calls.draws++; } : function (...all) { calls[name]++; return call.apply(this, all); };
    }
    // Every shader program made: when, how long the page waited for it, and for what it is.
    window.programs = [];
    const source = card.shaderSource, attach = card.attachShader, ask = card.getProgramParameter;
    const waits = ['compileShader', 'getShaderParameter', 'linkProgram'];
    let spent = 0;
    card.shaderSource = function (shader, text) { shader.text = text; return source.call(this, shader, text); };
    card.attachShader = function (program, shader) { program.text = (program.text || '') + shader.text; return attach.call(this, program, shader); };
    for (const name of waits) {
        const call = card[name];
        card[name] = function (...all) { const from = performance.now(); const got = call.apply(this, all); spent += performance.now() - from; return got; };
    }
    card.getProgramParameter = function (program, what) {
        const from = performance.now(), got = ask.call(this, program, what);
        if (program.text) {
            const head = program.text.slice(0, program.text.indexOf('#extension') > 0 ? program.text.indexOf('#extension') : 1500);
            programs.push({ at: from, took: spent + performance.now() - from, defines: [...new Set([...head.matchAll(/^#define (\w+)/gm)].map((one) => one[1]))],
                uniforms: [...new Set([...program.text.matchAll(/\bm_\w+/g)].map((one) => one[0]))].slice(0, 6) });
            spent = 0;
            program.text = '';
        }
        return got;
    };
})();"""


class Isolated(http.server.SimpleHTTPRequestHandler):
    """(With these a page's clock is good to 5 us instead of 100.)"""
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        super().end_headers()

    def log_message(self, *_args):
        pass


def _functions(profile: dict, begun: float, watched: list) -> list:
    """What the page's thread was in, by the names Chrome has for it: all the time from the
    first stretch on, and in the turns that took too long."""
    nodes = {node["id"]: node for node in profile["nodes"]}
    above = {child: node["id"] for node in profile["nodes"] for child in node.get("children", [])}

    def called(number: int) -> str:
        frame = nodes[number]["callFrame"]
        return frame["functionName"] or f"(line {frame['lineNumber']}:{frame['columnNumber']})"

    turns, marks = watched
    long = [(at, at + took) for at, took in turns if took > 30 and at > marks[0]["at"]]
    whole, slow, at, k = {}, {}, begun, 0
    for number, gap in zip(profile["samples"], profile["timeDeltas"]):
        at += gap / 1000
        if at < marks[0]["at"]:
            continue
        while k < len(long) and long[k][1] < at:
            k += 1
        name = called(number)
        whole[name] = whole.get(name, 0) + gap / 1000
        if k < len(long) and long[k][0] <= at:
            path = [name]  # (out to the first that is the page's own, not the engine's)
            while number in above and len(path) < 4:
                number = above[number]
                path.append(called(number))
            slow[" < ".join(path)] = slow.get(" < ".join(path), 0) + gap / 1000
    out = [f"profile: {(marks[-1]['at'] - marks[0]['at']) / 1000:.0f} s in all, {len(long)} long turns of {sum(b - a for a, b in long):.0f} ms together"]
    for title, table in (("all of it", whole), ("in the long turns", slow)):
        out.append(f"- {title}: " + "; ".join(f"{name} {took:.0f} ms" for name, took in sorted(table.items(), key=lambda one: -one[1])[:45]))
    return out


def share(values: list, part: float) -> float:
    return sorted(values)[min(int(len(values) * part), len(values) - 1)] if values else 0.0


def measure(build: str, out: pathlib.Path, name: str, slow: float, quality: str, size: tuple, hollow: bool, profiled: bool, screen: float, part: float, each: bool) -> dict:
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Isolated, directory=build))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    said, stretches = [], []
    done = threading.Event()

    def heard(message) -> None:
        text = message.text
        if done.is_set():
            return  # (it takes itself apart, not without complaints)
        if text.startswith("PACE {"):
            stretches.append(json.loads(text[5:]))
        else:
            said.append(text)
            if text.startswith("PACE_DONE"):
                done.set()

    with sync_playwright() as play:
        browser = play.chromium.launch(args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--autoplay-policy=no-user-gesture-required"])
        page = browser.new_page(viewport={"width": size[0], "height": size[1]}, has_touch=quality == "phone", is_mobile=quality == "phone")
        page.set_default_timeout(300_000)
        page.on("console", heard)
        page.on("pageerror", lambda error: done.is_set() or said.append(f"PAGE ERROR {error}"))
        page.add_init_script(f"window.share = {part:g}; window.each = {int(each)};" + (SCREEN if screen else "") + WATCH.replace("SCREEN", f"{screen:g}") + (HOLLOW if hollow else ""))
        tools = page.context.new_cdp_session(page)
        tools.send("Performance.enable")
        if slow > 1:
            tools.send("Emulation.setCPUThrottlingRate", {"rate": slow})
        page.goto(f"http://127.0.0.1:{server.server_port}/?quality={quality}", wait_until="commit")
        if profiled:
            tools.send("Profiler.enable")
            tools.send("Profiler.setSamplingInterval", {"interval": 500})
            tools.send("Profiler.start")
            begun = page.evaluate("performance.now()")
        waited, busy = 0, []  # (how long the page's thread has worked so far, sound and all)
        while not done.is_set() and waited < 600:
            page.wait_for_timeout(1000)
            waited += 1
            spent = {one["name"]: one["value"] for one in tools.send("Performance.getMetrics")["metrics"]}
            busy.append([page.evaluate("performance.now()"), spent["TaskDuration"] * 1000])
            if waited % 60 == 0 and not hollow:
                page.screenshot(path=str(out / f"{name}_{waited}s.png"), timeout=60_000)
        functions = _functions(tools.send("Profiler.stop")["profile"], begun, page.evaluate("[turns, marks]")) if profiled else []
        turns, marks, programs, sounds = page.evaluate("[turns, marks, window.programs || [], sounds]")
        browser.close()
    server.shutdown()
    errors = [line for line in said if "SCRIPT ERROR" in line or "PAGE ERROR" in line or "Parse Error" in line]
    return {"stretches": stretches, "turns": turns, "marks": marks, "programs": programs, "sounds": sounds, "functions": functions, "busy": busy, "errors": errors, "said": said, "done": done.is_set()}


def turns_of(got: dict, stretch: dict) -> list:
    """The page's turns within a stretch. (The one it ends in also has the yardstick in it.)"""
    begin, end = stretch["page"]
    return [(at, took) for at, took in got["turns"] if begin <= at and at + took <= end and took > 0.5]


def report(got: dict) -> list:
    lines = ["| stretch | frames | steps a frame | work: median | 95 % | worst | " + " | ".join(PARTS) + " | between frames: median | 95 % | over 50 ms | thread busy | yardstick | metres | s still | cars taken |",
             "|---|" + "---|" * (16 + len(PARTS) - 2)]
    for one in got["stretches"]:
        frames = one["frames"]
        if not frames:
            continue
        begin, end = one["page"]
        turns = [took for _, took in turns_of(got, one)]
        parts = [statistics.median(frame[2 + k] for frame in frames) / 1000 for k in range(len(PARTS))]
        within = [one for one in got["busy"] if begin <= one[0] <= end]
        busy = 100 * (within[-1][1] - within[0][1]) / (within[-1][0] - within[0][0]) if len(within) > 1 else 0
        between = [frame[0] / 1000 for frame in frames]
        lines.append(f"| {one['stretch']} | {len(frames)} | {statistics.mean(f[1] for f in frames):.1f} | {share(turns, 0.5):.1f} | {share(turns, 0.95):.1f} | {max(turns, default=0):.0f} | "
                     + " | ".join(f"{part:.1f}" for part in parts)
                     + f" | {share(between, 0.5):.0f} | {share(between, 0.95):.0f} | {sum(t > 50 for t in turns)} | {busy:.0f} % | {one['yardstick']:.1f} | {one['metres']} | {one['still']} | {one['taken']} |")
    lines.append("")
    lines.append(f"- sounds begun, or come round again: {got['sounds']['begun']}, {got['sounds']['silent']} of them with nothing in them")
    if got["programs"] and got["marks"]:
        early = [program["took"] for program in got["programs"] if program["at"] < got["marks"][0]["at"]]
        lines.append(f"- before the first stretch (loading, the title): {len(early)} shaders made, {sum(early):.0f} ms")
    for index, one in enumerate(got["stretches"]):
        if one.get("light"):
            lines.append(f"- {one['stretch']}: it was dark for {one['light'][0] / 1000:.1f} s, {one['light'][1]} frames")
        if one.get("stood"):
            lines.append(f"- {one['stretch']}: the city stood after {one['stood'][0] / 1000:.1f} s, {one['stood'][1]} frames")
        lines.append(f"- {one['stretch']}: " + ", ".join(f"{key} {one[key]}" for key in ["rescues", "stars", "people", "cars", "nodes", "draw_calls"]))
        frames = max(len(one["frames"]), 1)
        first, then = got["marks"][index * 2:index * 2 + 2]
        was, now = first["calls"], then["calls"]
        lines.append("  - asked of the graphics card, a frame: " + ", ".join(f"{key} {(now[key] - was[key]) / frames:.1f}" for key in now if key != "linkProgram")
                     + f"; shaders made in all: {now.get('linkProgram', 0) - was.get('linkProgram', 0)}")
        lines.append("  - the page takes the screen for one of {:.0f} a second, and lets the game make a picture every {:.1f} ms, on the step \"{}\"".format(*then["pace"]))
        made = [program for program in got["programs"] if first["at"] <= program["at"] <= then["at"]]
        for program in sorted(made, key=lambda program: -program["took"])[:12]:
            lines.append(f"  - shader, {program['took']:.0f} ms: {' '.join(program['uniforms'])} ({' '.join(d for d in program['defines'] if not d.endswith('_USED'))})")
        worst = sorted(one["hitches"], key=lambda h: -sum(one["frames"][h[0]][2:7]))[:6]
        for number, added, took, rest in worst:
            frame = one["frames"][number]
            lines.append(f"  - frame {number}: {frame[1]} steps; " + ", ".join(f"{PARTS[k]} {frame[2 + k] / 1000:.0f}" for k in range(len(PARTS)))
                         + f"; {frame[7]} nodes came in " + str(dict(sorted(added.items(), key=lambda kv: -kv[1])[:6]))
                         + (f"; {dict(sorted(took.items(), key=lambda kv: -kv[1])[:8])} ms" if took else "") + f"; the rest: {rest}")
    return lines


def spells(stretch: dict, turns: list, limits: dict) -> list:
    """What of a stretch is judged by itself: (its name, its frames, how long its turns took)."""
    name, frames, begin = stretch["stretch"], stretch["frames"], stretch["page"][0]
    if name != "arrested":
        return [(name, frames, [took for _, took in turns])]
    if not stretch["light"]:
        return []  # (dark to the end: that is too long by itself)
    lit_ms, lit = stretch["light"]
    turns = [(at, took) for at, took in turns if at >= begin + lit_ms]
    if STANDS not in limits:
        return [(name + LIT, frames[lit:], [took for _, took in turns])] if frames[lit:] and turns else []
    stood_ms, stood = stretch["stood"] or [math.inf, len(frames)]
    both = [(name + BUILDING, frames[lit:stood], [took for at, took in turns if at < begin + stood_ms]),
            (name + STANDING, frames[max(lit, stood):], [took for at, took in turns if at >= begin + stood_ms])]
    return [one for one in both if len(one[1]) >= FEW and one[2]]


def figures(got: dict, limits: dict) -> tuple:
    """What a stretch takes (by its name and what of it, in yardsticks, DARK in ms), the hitches, and the
    shaders made while playing."""
    times, hitches, shaders = {}, [], []
    # (One for all of it: timed for so short a while, a single one is a tenth off either way.)
    yard = statistics.median(one["yardstick"] for one in got["stretches"])
    for index, one in enumerate(got["stretches"]):
        turns = turns_of(got, one)
        if not one["frames"]:
            continue
        for name, frames, work in spells(one, turns, limits):
            times[name, "steps, physics and scripts"] = statistics.median(sum(frame[2:5]) / 1000 for frame in frames) / yard
            times[name, "work"] = share(work, 0.5) / yard
        if one["stretch"] == "arrested":
            begin, end = one["page"]
            times[one["stretch"], DARK] = one["light"][0] if one["light"] else end - begin
            if STANDS in limits:
                times[one["stretch"], STANDS] = (one["stood"][0] if one["stood"] else end - begin) / yard
        hitches += [f"{took:.0f} ms, {(at - one['page'][0]) / 1000:.0f} s into {one['stretch']}" for at, took in turns if took > max(limits["hitch"], limits["hitch in yardsticks"] * yard)]
        first, then = got["marks"][index * 2:index * 2 + 2]
        shaders += [f"{' '.join(program['uniforms'][:3])} ({one['stretch']})" for program in got["programs"] if first["at"] <= program["at"] <= then["at"]]
    return times, hitches, shaders


def too_slow(got: dict, limits: dict, than: dict = None) -> list:
    """What is over the limits, in words. With another game to hold it against, only what is
    worse than there."""
    out = []
    times, hitches, shaders = figures(got, limits)
    others, other_hitches, other_shaders = figures(than, limits) if than else ({}, [], [])
    for (stretch, what), took in times.items():
        other = others.get((stretch, what), 0.0)
        if than and not other and stretch.endswith((BUILDING, STANDING)):
            continue  # (one of the two had no such spell, and how long it took is held against main as well)
        if what == DARK:
            if took > limits[what] and (not than or took > other + LONGER):
                out.append(f"{stretch}: {what} {took:.0f} ms (from {limits[what]} on it is looked into)" + (f"; on main {other:.0f}, on this machine" if than else ""))
        elif took > limits[what] and took > other * SLOWER:
            out.append(f"{stretch}: {what} {took:.2f} yardsticks{'' if what == STANDS else ' a frame'} (from {limits[what]} on it is looked into)" + (f"; on main {other:.2f}, on this machine" if other else ""))
    for what, ours, theirs in (("hitches", hitches, other_hitches), ("shaders", shaders, other_shaders)):
        if len(ours) > limits[what] and (not than or len(ours) > len(theirs) + MORE):
            out.append(f"{len(ours)} {what}" + (f", on main {len(theirs)}" if than else "") + (" (each a stumble on a real graphics card: has core/shader_warmth.gd got them all?)" if what == "shaders" else "") + f": {'; '.join(ours)}")
    return out


def main() -> int:
    options = dict((arg[2:] + "=").split("=")[:2] for arg in sys.argv[3:])
    out = pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    slow, quality, hollow = float(options.get("slow", 1)), options.get("quality", "browser"), "hollow" in options
    screen = float(options.get("screen", 0))
    name = f"{quality}_{slow:g}" + ("_hollow" if hollow else "") + ("_profiled" if "profile" in options else "") + ("_each" if "each" in options else "") + (f"_on_{screen:g}" if screen else "")
    play = functools.partial(measure, out=out, name=name, slow=slow, quality=quality, size=tuple(int(n) for n in options.get("size", "480x270").split("x")), hollow=hollow, profiled="profile" in options, screen=screen, part=float(options.get("share", 1)), each="each" in options)
    got = play(sys.argv[1])
    (out / f"{name}.json").write_text(json.dumps(got))
    table = [f"### {quality}" + (f", {slow:g} times slowed down" if slow > 1 else "") + (", hollow" if hollow else "") + (f", on a screen of {screen:g} a second" if screen else ""), ""] + report(got)
    table += got["functions"] + [line for line in got["said"] if line.startswith("EACH ")]
    (out / f"{name}.md").write_text("\n".join(table) + "\n")
    print("\n".join(table))
    if got["errors"] or not got["done"]:
        print("\n".join(got["said"][-60:]))
        print("it did not play to the end" if not got["done"] else f"it raised errors: {got['errors'][:5]}")
        return 1
    if got["sounds"]["silent"] or not got["sounds"]["begun"]:
        print(f"{got['sounds']['begun']} sounds were begun, {got['sounds']['silent']} of them with nothing in them: see createBuffer in web/shell.html")
        return 1
    slow_now = too_slow(got, LIMITS[quality]) if "check" in options else []
    if slow_now and "than" in options:
        than = play(options["than"]) if pathlib.Path(options["than"], "index.pck").exists() else {"done": False, "said": ["(it was not built)"]}
        if than["done"]:
            (out / f"{name}_main.json").write_text(json.dumps(than))
            print("\n" + "\n".join(["#### main, on the same machine", ""] + report(than)))
            slow_now = too_slow(got, LIMITS[quality], than)
        else:
            # (It may be too old for this route. That is not the fault of who changes it now.)
            print("\n::warning::Over the limits, but main cannot be played, so there is nothing to hold it against: "
                  + "; ".join(slow_now) + "\n" + "\n".join(than["said"][-20:]))
            slow_now = []
    if slow_now:
        print(("\nToo slow:" if "than" in options else "\nTo be looked into:") + "\n- " + "\n- ".join(slow_now))
    return 1 if slow_now else 0


if __name__ == "__main__":
    sys.exit(main())
