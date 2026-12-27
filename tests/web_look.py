#!/usr/bin/env python3
"""Opens the exported browser build in Chromium the size of a phone, on a machine with no
graphics card, plays it with two fingers, and opens it again with no connection.

    pip install --require-hashes -r tests/web_requirements.txt && playwright install --with-deps chromium
    python tests/web_look.py build/web pictures

Fails when the game does not come up, raises a script error, draws nothing, does not let
a finger through its title and into play, or does not open offline. How fast it runs here says nothing about a
player's device; that it starts, and what it looks like at a phone's size, does.
"""
import base64
import functools
import http.server
import pathlib
import sys
import threading
import time

from playwright.sync_api import sync_playwright

PHONE = {"viewport": {"width": 844, "height": 390}, "device_scale_factor": 2, "is_mobile": True, "has_touch": True,
         "user_agent": "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36"}
SECONDS_TO_START = 240


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *_args):
        pass


# How many different colors a picture has, 32 shades to a channel: a blank one has a few.
COLORS = """async (png) => {
    const picture = await createImageBitmap(await (await fetch("data:image/png;base64," + png)).blob());
    const canvas = new OffscreenCanvas(96, 44).getContext("2d");
    canvas.drawImage(picture, 0, 0, 96, 44);
    const seen = new Set(), all = canvas.getImageData(0, 0, 96, 44).data;
    for (let i = 0; i < all.length; i += 4) seen.add((all[i] >> 3) << 10 | (all[i + 1] >> 3) << 5 | all[i + 2] >> 3);
    return seen.size;
}"""


def main() -> int:
    build, out = sys.argv[1], pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=build))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{server.server_port}/"
    failures = []

    def check(right: bool, what: str) -> None:
        print(("  PASS  " if right else "  FAIL  ") + what, flush=True)
        if not right:
            failures.append(what)

    with sync_playwright() as play:
        browser = play.chromium.launch(args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
        context = browser.new_context(**PHONE)
        page = context.new_page()
        page.set_default_timeout(SECONDS_TO_START * 1000)
        said = []
        page.on("console", lambda message: said.append(message.text))
        page.on("pageerror", lambda error: said.append(f"PAGE ERROR {error}"))

        scales = browser.new_page()  # (a page of its own to look at pictures in)

        def colors(picture: bytes) -> int:
            return scales.evaluate(COLORS, base64.b64encode(picture).decode())

        def shoot(name: str) -> bytes:
            picture = page.screenshot(path=str(out / f"{name}.png"), timeout=120_000)
            print(f"  {name}: {colors(picture)} colors", flush=True)
            return picture

        def comes_up() -> bool:
            try:
                page.wait_for_function("window.openville && openville.started > 0")
                return True
            except Exception as error:  # (what it said until then is printed below)
                print(error)
                return False

        # The curtain, with the download held up behind it, sideways and upright.
        for name, turned in (("1_loading", False), ("1_loading_upright", True)):
            waiting = context.new_page()
            if turned:
                waiting.set_viewport_size({"width": 390, "height": 844})
            waiting.route("**/*.wasm", lambda route: None)
            waiting.goto(url, wait_until="commit")
            waiting.wait_for_function("document.getElementById('much')?.textContent")
            waiting.wait_for_timeout(600)
            waiting.screenshot(path=str(out / f"{name}.png"))
            waiting.close()

        page.goto(url, wait_until="commit")
        up = comes_up()
        check(up, "the game comes up in a phone's browser")
        if up:
            print(f"  (after {page.evaluate('openville.started') / 1000:.0f} s here)")
        time.sleep(8)
        check(colors(shoot("2_title")) > 20, "and there is a picture")

        if up:
            touch = context.new_cdp_session(page)

            def fingers(kind: str, points: list) -> None:
                touch.send("Input.dispatchTouchEvent", {"type": kind, "touchPoints": [{"x": x, "y": y, "id": i} for i, (x, y) in enumerate(points)]})

            def tap(x: float, y: float) -> None:
                fingers("touchStart", [(x, y)])
                time.sleep(0.4)
                fingers("touchEnd", [])

            def comes_to(menu: str, what: str) -> None:
                try:
                    page.wait_for_function("(name) => openville.menu.page === name", arg=menu, timeout=60_000)
                    check(True, what)
                except Exception:
                    check(False, f"{what} ({page.evaluate('JSON.stringify(openville.menu)')})")
                time.sleep(4)

            def tap_first_line() -> None:
                first_line = page.evaluate("openville.menu")
                tap(first_line["x"], first_line["y"])

            comes_to("title", "the title is there")
            tap_first_line()
            comes_to("", "a tap on its first line and you are in the game")
            first = shoot("3_playing")

            fingers("touchStart", [(180, 250)])
            for step in range(1, 7):
                fingers("touchMove", [(180, 250 - step * 10)])
                time.sleep(0.2)
            time.sleep(6)
            walked = shoot("4_walking")
            fingers("touchEnd", [])
            check(walked != first, "a finger on the left walks")
            check(page.evaluate("document.scrollingElement.scrollTop") == 0 and page.evaluate("visualViewport.scale") == 1, "and does not scroll or zoom the page")
            size = page.evaluate("[document.getElementById('canvas').clientWidth, document.getElementById('canvas').clientHeight, innerWidth, innerHeight]")
            check(size[:2] == size[2:], f"the game has the whole window ({size})")
            tap(PHONE["viewport"]["width"] - 30, 30)
            comes_to("pause", "the button in the corner pauses it")
            shoot("5_paused")
            tap_first_line()
            comes_to("", "and a tap on the first line goes on")
            print("  the step it is on:", page.evaluate("openville.step"))

            try:
                page.wait_for_function("openville.kept === true", timeout=120_000)
                context.set_offline(True)
                server.shutdown()
                page.goto(url, wait_until="commit")
                check(comes_up(), "opened again with no connection, it comes up")
                shoot("6_offline")
            except Exception as error:
                check(False, f"it is kept for playing offline ({error})")
        errors = [line for line in said if "WORKED OUT ANEW" in line or "SCRIPT ERROR" in line or "PAGE ERROR" in line or "Parse Error" in line or "SHADER ERROR" in line]
        check(not errors, f"nothing raised an error {errors[:5]}")
        (out / "console.txt").write_text("\n".join(said))
        if failures:
            print("\n".join(said[-40:]))
        browser.close()
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
