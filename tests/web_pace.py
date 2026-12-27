#!/usr/bin/env python3
"""How smoothly the browser build runs: plays the route of tests/pace.gd in Chromium and
says, for each stretch, how long the frames took and what in them took it.

    python tests/web_pace.py build/pace out [--hollow] [--slow=4] [--quality=browser] [--size=480x270] [--screen=90] [--profile] [--each] [--at-once] [--new-looks] [--share=0.5] [--check [--than=build/main [--first=pace]]]

The build is one with tests/pace.tscn as its main scene (.github/workflows/perf.yml).

There is no graphics card here, and a picture takes so long to draw that the game never
gets to its own pace. With --hollow the graphics card is asked for everything except to draw:
the engine does all its own work, the game keeps its pace, and what is left out is what the
graphics card does. So those times are what the page's own thread does, and carry over to a
player's device, faster or slower; how long its graphics card takes nobody can tell from here.
Without it the pictures are real and the times are not. --slow slows the page's thread down,
as Chrome's own tools do for a phone. --screen has it think the screen shows that many
pictures a second (Chrome's own here shows 60). --profile has Chrome say which functions the time
goes to, which itself takes time. --each times every script of the game, and says who it was in the longest pictures. --at-once is somebody who presses
Play as soon as there is something to press: the first minute from there. --new-looks has it draw what it never drew before, and fails when that is not
there in the first picture (not with --hollow). --share plays only that much of each stretch. --check fails
when the game takes more than LIMITS; with --than, only if it is also dearer than that other
build, the two played by turns (TURNS), --first being the folder with the first go of this one.
Every time is in milliseconds.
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
# one kind of processor as on another. So what is over these only counts if it is also dearer
# than on main, played on the same machine (--than). (December 2026: a laptop 0.27 to
# 0.42 and 0.4 to 0.74, a phone 0.3 to 0.9 and 0.4 to 1.4.)
#
# How long a picture takes swings by itself, on a slow machine most: one that is a little late
# has three steps of the game to make up instead of two, which makes it later still. So two
# builds are told apart by what a picture would take with the usual number of steps in it, and by the
# mean of up to three goes each. (December 2026: four machines, each with six goes of one
# phone build and three of one made 1.3 to 1.6 times as dear in a chase, in every order they
# could have come. The build against itself was red in none of 2880, where one go against one
# had 330, and the dearer one in all 2880. What is 1.3 times as dear all in all is missed one
# time in three, by an estimate, mostly with a warning.)
SLOWER = 1.25  # times main, over all goes: too slow
SUSPECT = 1.15  # and from here on they are played again
TURNS = [["main", "this"], ["main"], ["this", "main"]]  # after a first go of this one; on to the next while something is suspect
MORE = 3  # hitches, or shaders
LATE = 50  # ms of work: a picture everybody sees come late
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
# Whoever presses Play waits in the dark for the street, in ms (--at-once: December 2026, a laptop 3100
# to 3800, a phone 6300 to 6700).
WAITS = "from Play until one can move"
LIMITS = {
    "browser": {
        "steps, physics and scripts": 0.55,  # yardsticks, the median of a stretch
        "work": 0.95,  # the same, with all that drawing takes
        STANDS: 400,  # yardsticks, once
        DARK: 1500,  # ms, once
        WAITS: 4500,
        "hitch": 50,  # ms; and so many yardsticks:
        "hitch in yardsticks": 4.5,
        "hitches": 4,  # in the whole route
        "shaders": 12,  # made while playing, in the whole route (core/shader_warmth.gd)
    },
    "phone": {
        "steps, physics and scripts": 0.65,
        "work": 1.0,
        DARK: 4700,
        WAITS: 7500,
        "hitch": 120,
        "hitch in yardsticks": 3.0,
        "hitches": 6,
        "shaders": 12,
    },
}
# Straight from Play much is still being made. (December 2026: a laptop up to 0.76 and 0.97, a phone 0.66.)
AT_ONCE = {"steps, physics and scripts": 0.9, "work": 1.2}
DEARER, PERHAPS, ONCE, FINE = "too slow", "cannot be told from chance", "in one go only", "as on main"
COMPARED = ["#### Held against main, by turns on this machine: {order}", "",
            "Whether what is over a limit is this build's doing is told by the mean of these goes: over {slower} times main is too slow. "
            "Over {again} times, both are played again, up to three goes each. (Evened out: as if every picture had the usual number of steps of the game in it.)", "",
            "| what is over a limit | this, as it came | this, evened out | main, evened out | times main | |", "|---|---|---|---|---|---|"]
# (The last ones are the graphics card's side: a program that did not work out, or was used wrongly.)
ERRORS = ["WORKED OUT ANEW", "SCRIPT ERROR", "PAGE ERROR", "Parse Error", "SHADER ERROR", "shader compilation failed", "Program linking failed", "unable to bind shader", "GL_INVALID", "WebGL: INVALID"]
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


def measure(build: str, out: pathlib.Path, name: str, slow: float, quality: str, size: tuple, hollow: bool, profiled: bool, screen: float, part: float, each: bool, at_once: bool, new_looks: bool = False) -> dict:
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Isolated, directory=build))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    said, stretches, start = [], [], {}
    done = threading.Event()

    def heard(message) -> None:
        text = message.text
        if done.is_set():
            return  # (it takes itself apart, not without complaints)
        if text.startswith("PACE {"):
            stretches.append(json.loads(text[5:]))
        elif text.startswith("PACE_START {"):
            start.update(json.loads(text[11:]))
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
        page.add_init_script(f"window.share = {part:g}; window.each = {int(each)}; window.atOnce = {int(at_once)}; window.newLooks = {int(new_looks)};" + (SCREEN if screen else "") + WATCH.replace("SCREEN", f"{screen:g}") + (HOLLOW if hollow else ""))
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
        turns, marks, programs, sounds, start["seen"] = page.evaluate("[turns, marks, window.programs || [], sounds, openville.started]")
        browser.close()
    server.shutdown()
    errors = [line for line in said if any(sign in line for sign in ERRORS)]
    return {"stretches": stretches, "turns": turns, "marks": marks, "start": start, "programs": programs, "sounds": sounds, "functions": functions, "busy": busy, "errors": errors, "said": said, "done": done.is_set()}


def turns_of(got: dict, stretch: dict) -> list:
    """The page's turns within a stretch. (The one it ends in also has the yardstick in it.)"""
    begin, end = stretch["page"]
    return [(at, took) for at, took in got["turns"] if begin <= at and at + took <= end and took > 0.5]


# How evenly things move. What is drawn at one place in one picture and at another in the next has
# gone some way in the time between the two: that is a speed, and the same thing's speed over the
# WINDOW of pictures round it is what the eye follows. A picture judders when the one is off the
# other by more than OFF: it stands still, or jumps. (By when the pictures were begun. When each
# is seen the page cannot know: only the browser's own trace says, and it is not what one would
# work out from when the picture was done.)
OFF, WINDOW, MOVES, PUT = 0.25, 5, 1.0, 5.0  # share, pictures, m/s, m (further in one picture: put there)
SEEN = {"camera": (9, None), "you": (12, 18), "a car": (15, 19), "a person": (20, 23), "an animal": (24, 27)}  # where in a frame its place is, and who it is


def evenness(stretch: dict) -> dict:
    """What is seen -> (share of pictures that judder, how far off they are in the mean (rms), pictures)."""
    frames = [frame for frame in stretch["frames"] if len(frame) > 19]
    out, half = {}, WINDOW // 2
    for name, (at, who) in SEEN.items():
        off = []
        for k in range(half + 1, len(frames) - half):
            about = frames[k - half - 1:k + half + 1]
            if len(frames[k]) < at + 3 or who is not None and len(frames[k]) <= who:
                continue  # (an older route says nothing of it)
            if who is not None and len({frame[who] for frame in about}) > 1 or not any(frames[k][at:at + 3]):
                continue
            gone = [math.dist(one[at:at + 3], next_[at:at + 3]) for one, next_ in zip(about, about[1:])]
            took = [(next_[8] - one[8]) / 1e6 for one, next_ in zip(about, about[1:])]
            usual = sum(gone) / sum(took)
            if max(gone) <= PUT and usual > MOVES:
                off.append(gone[half] / took[half] / usual - 1)
        if len(off) >= FEW:
            out[name] = (sum(abs(one) > OFF for one in off) / len(off), math.sqrt(statistics.mean(one * one for one in off)), len(off))
    return out


def first_minute(got: dict) -> dict:
    """From the page's first moment to a minute after one can move: when (ms), the programs made and how late the pictures were."""
    start, until = got["start"], got["start"]["moves"] + 60_000
    waits = [program["took"] for program in got["programs"] if start["pressed"] <= program["at"] < start["moves"]]
    plays = [program["took"] for program in got["programs"] if start["moves"] <= program["at"] < until]
    late = [took for stretch in got["stretches"] for at, took in turns_of(got, stretch) if at < until and took > LATE]
    return {"seen": start["seen"], "pressed": start["pressed"], "moves": start["moves"], "before": sum(program["at"] < start["pressed"] for program in got["programs"]),
            "waits": waits, "plays": plays, "late": late}


def told(got: dict) -> list:
    one = first_minute(got)
    many = lambda all_: f"{len(all_)} ({sum(all_):.0f} ms, the longest {max(all_, default=0):.0f})"
    return ["", "| the title is seen after | Play is pressed | one can move | shaders made before Play | in the dark after it | in the first minute one can move | pictures over 50 ms in it |", "|---|---|---|---|---|---|---|",
            f"| {one['seen'] / 1000:.1f} s | {one['pressed'] / 1000:.1f} s | {one['moves'] / 1000:.1f} s, {(one['moves'] - one['pressed']) / 1000:.1f} after Play | {one['before']} | {many(one['waits'])} | {many(one['plays'])} | {many(one['late'])} |", ""]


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
    lines += ["", f"Pictures that judder (off their speed by more than {OFF:.0%}; in brackets the mean, rms):", ""]
    for one in got["stretches"]:
        lines.append(f"- {one['stretch']}: " + ("; ".join(f"{name} {share_:.1%} ({rms:.2f})" for name, (share_, rms, _) in evenness(one).items()) or "nothing moves"))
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
    """What a stretch takes, by its name and what of it: (a picture as it came, the median; one with the usual number
    of steps in it, the mean), in yardsticks, with STANDS and DARK as they are, twice. The hitches. The shaders made
    while playing."""
    times, hitches, shaders = {}, [], []
    # (One for all of it: timed for so short a while, a single one is a tenth off either way.)
    yard = statistics.median(one["yardstick"] for one in got["stretches"])
    if got["start"].get("moves"):
        times["the start", WAITS] = (got["start"]["moves"] - got["start"]["pressed"],) * 2
    for index, one in enumerate(got["stretches"]):
        turns = turns_of(got, one)
        if not one["frames"]:
            continue
        # (As many steps as belong in a picture: a build may take thirty a second, from somewhere in the stretch on.)
        apart = got["marks"][index * 2 + 1]["pace"][1]
        usual = max(1, round(one.get("steps_a_second", 60) * apart / 1000, 1))
        for name, frames, work in spells(one, turns, limits):
            each = [sum(frame[2:5]) / 1000 for frame in frames]
            in_steps = statistics.mean(sum(frame[2:4]) / 1000 for frame in frames)
            evened = in_steps * (usual / max(statistics.mean(frame[1] for frame in frames), 1) - 1)
            times[name, "steps, physics and scripts"] = (statistics.median(each) / yard, (statistics.mean(each) + evened) / yard)
            times[name, "work"] = (share(work, 0.5) / yard, (statistics.mean(work) + evened) / yard)
        if one["stretch"] == "arrested":
            begin, end = one["page"]
            times[one["stretch"], DARK] = (one["light"][0] if one["light"] else end - begin,) * 2
            if STANDS in limits:
                times[one["stretch"], STANDS] = ((one["stood"][0] if one["stood"] else end - begin) / yard,) * 2
        hitches += [f"{took:.0f} ms, {(at - one['page'][0]) / 1000:.0f} s into {one['stretch']}" for at, took in turns if took > max(limits["hitch"], limits["hitch in yardsticks"] * yard)]
        first, then = got["marks"][index * 2:index * 2 + 2]
        shaders += [f"{' '.join(program['uniforms'][:3])} ({one['stretch']})" for program in got["programs"] if first["at"] <= program["at"] <= then["at"]]
    return times, hitches, shaders


def words(what: str, took: float) -> str:
    return f"{took:.0f} ms" if what in (DARK, WAITS) else f"{took:.0f} yardsticks" if what == STANDS else f"{took:.2f} yardsticks a picture"


def over_limits(got: dict, limits: dict) -> list:
    """What of one go is to be looked into, in words."""
    times, hitches, shaders = figures(got, limits)
    out = [f"{stretch}: {what} {words(what, took)} (from {limits[what]} on it is looked into)" for (stretch, what), (took, _) in times.items() if took > limits[what]]
    for what, all_ in (("hitches", hitches), ("shaders", shaders)):
        if len(all_) > limits[what]:
            out.append(f"{len(all_)} {what}" + (" (each a stumble on a real graphics card: has core/shader_warmth.gd got them all?)" if what == "shaders" else "") + f": {'; '.join(all_)}")
    return out


def held_against(ours: list, theirs: list, limits: dict) -> list:
    """What is over the limits in the goes of this build, held against those of main:
    (DEARER, PERHAPS, ONCE or FINE, a row of COMPARED)."""
    out = []
    mine, mains = [figures(got, limits) for got in ours], [figures(got, limits) for got in theirs]

    def judge(name: str, what: str, took: list, here: list, there: list, dearer, form: str) -> None:
        if max(took) <= limits[what]:
            return
        middle, other = statistics.mean(here), statistics.mean(there)
        once = ONCE if dearer(max(here), max(there), SLOWER) else FINE
        if statistics.mean(took) <= limits[what]:
            verdict = once
        elif dearer(middle, other, SLOWER):
            verdict = DEARER
        elif dearer(middle, other, SUSPECT):
            verdict = PERHAPS
        else:
            verdict = once
        out.append((verdict, f"| {name} | {' '.join(format(one, form) for one in took)} (from {limits[what]}) | {' '.join(format(one, form) for one in here)} | {' '.join(format(one, form) for one in there)} "
                             f"| {middle / other if other else math.inf:.2f} | {verdict} |"))

    for stretch, what in dict.fromkeys(key for times, _, _ in mine for key in times):
        here, there = ([times[stretch, what] for times, _, _ in goes if (stretch, what) in times] for goes in (mine, mains))
        if not there:
            continue  # (main had no such spell, and how long it took is held against main as well)
        dearer = (lambda one, other, _times: one > other + LONGER) if what == DARK else (lambda one, other, times: one > other * times)
        judge(f"{stretch}: {what}", what, [one[0] for one in here], [one[1] for one in here], [one[1] for one in there], dearer, ".0f" if what in (STANDS, DARK, WAITS) else ".2f")
    for k, what in ((1, "hitches"), (2, "shaders")):
        here, there = [len(go[k]) for go in mine], [len(go[k]) for go in mains]
        judge(what, what, here, here, there, lambda one, other, _times: one > other + MORE, "d")
    return out


def by_turns(play, first: list, limits: dict) -> int:
    """This build and main, turn about, for as long as something is suspect. 1 if this one is too slow."""
    goes = {"this": first, "main": []}
    order = ["this"] * len(first)
    found = []
    # (Did the first go break off? Then one that does not comes first.)
    for whose in ([] if first else ["this"]) + [whose for turn in TURNS for whose in [*turn, "look"]]:
        if whose == "look":
            found = held_against(goes["this"], goes["main"], limits)
            if not any(verdict in (DEARER, PERHAPS) for verdict, _ in found):
                break
            continue
        got = play(whose, len(goes[whose]) + 1)
        if whose == "this" and faults(got):
            return 1
        if whose == "main" and not got["done"]:
            # (It may be too old for this route. That is not the fault of who changes it now.)
            print("\n::warning::Over the limits, but main did not play to the end, so there is nothing to hold it against: "
                  + "; ".join(over_limits(goes["this"][0], limits)) + "\n" + "\n".join(got["said"][-20:]))
            return 0
        goes[whose].append(got)
        order.append(whose)
    print("\n" + "\n".join(COMPARED).format(order=", ".join(order), again=SUSPECT, slower=SLOWER))
    print("\n".join(row for _, row in found) or "| nothing was over the limits in more than a first go | | | | | |")
    for verdict, row in found:
        if verdict in (PERHAPS, ONCE):
            print(f"\n::warning::Not red, and not cleared either ({verdict}): {row.strip('| ')}")
    slow = [row for verdict, row in found if verdict == DEARER]
    print(f"\n**Too slow**: {len(slow)} of these cost more than {SLOWER} times what they do on main." if slow else "\nNothing here is told apart from main as slower.")
    return 1 if slow else 0


def faults(got: dict) -> bool:
    if got["errors"] or not got["done"]:
        print("\n".join(got["said"][-60:]))
        print("it did not play to the end" if not got["done"] else f"it raised errors: {got['errors'][:5]}")
        return True
    if got["sounds"]["silent"] or not got["sounds"]["begun"]:
        print(f"{got['sounds']['begun']} sounds were begun, {got['sounds']['silent']} of them with nothing in them: see createBuffer in web/shell.html")
        return True
    return False


def main() -> int:
    options = dict((arg[2:] + "=").split("=")[:2] for arg in sys.argv[3:])
    out = pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    slow, quality, hollow = float(options.get("slow", 1)), options.get("quality", "browser"), "hollow" in options
    screen = float(options.get("screen", 0))
    name = f"{quality}_{slow:g}" + ("_hollow" if hollow else "") + ("_profiled" if "profile" in options else "") + ("_each" if "each" in options else "") + ("_at_once" if "at-once" in options else "") + (f"_on_{screen:g}" if screen else "")
    title = f"{quality}" + (f", {slow:g} times slowed down" if slow > 1 else "") + (", hollow" if hollow else "") + (f", on a screen of {screen:g} a second" if screen else "") + (", Play pressed at once" if "at-once" in options else "")

    limits = LIMITS[quality] | (AT_ONCE if "at-once" in options else {})

    def play(build: str, name: str) -> tuple:
        got = measure(build, out, name, slow, quality, tuple(int(n) for n in options.get("size", "480x270").split("x")), hollow, "profile" in options, screen, float(options.get("share", 1)), "each" in options, "at-once" in options)
        (out / f"{name}.json").write_text(json.dumps(got))
        table = [f"### {title}", ""] + (told(got) if got["start"].get("moves") else []) + report(got) + got["functions"] + [line for line in got["said"] if line.startswith("EACH ")]
        (out / f"{name}.md").write_text("\n".join(table) + "\n")
        return got, table

    if "new-looks" in options:
        got = measure(sys.argv[1], out, "new_looks", slow, quality, (480, 270), False, False, 0, 1, False, False, True)
        looks = [line for line in got["said"] if line.startswith("NEW_LOOK ")]
        print("\n".join(looks))
        wrong = got["errors"] + [line for line in looks if not line.startswith("NEW_LOOK PASS")]
        if wrong or not looks or not got["done"]:
            print("\n".join(["What is drawn in a way that is new is not there, or not right:"] + wrong + got["said"][-40:]))
            return 1
        return 0

    if "than" in options:
        builds = {"this": sys.argv[1], "main": options["than"]}

        def turn(whose: str, number: int) -> dict:
            if not pathlib.Path(builds[whose], "index.pck").exists():
                return {"done": False, "said": ["(it was not built)"]}
            return play(builds[whose], f"{name}_{whose}{number}")[0]

        before = pathlib.Path(options.get("first", ""), f"{name}.json")
        first = json.loads(before.read_text()) if before.is_file() else {"done": False, "errors": []}
        print(f"### {title}, once more")
        return by_turns(turn, [first] if first["done"] and not first["errors"] else [], limits)
    got, table = play(sys.argv[1], name)
    print("\n".join(table))
    if faults(got):
        return 1
    slow_now = over_limits(got, limits) if "check" in options else []
    if slow_now:
        print("\nTo be looked into:\n- " + "\n- ".join(slow_now))
    return 1 if slow_now else 0


if __name__ == "__main__":
    sys.exit(main())
