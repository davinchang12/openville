"""python scout_patch.py spans.gd.txt: in the folder of a build, times functions by name (core/spans.gd):
each is renamed, and one of its name put before it that calls it by the clock."""
import pathlib, re, shutil, sys
shutil.copy(sys.argv[1], "core/spans.gd")
WHAT = """
person: setup _ready post
humanoid: _ready _put_on set_pose _show_mesh settle come_closer be_close _take_in_hand
body_mesh: of near begin go_on make_next
wardrobe: of
hand_props: give
population: _fill _fill_on _near _people _cars _out_on_a_block _drop
scenarios: settle begin _put _look_round _look_after_visitors
traffic: _put _occupied retire
traffic_car: setup
main: spawn_vehicle _place_player_at _on_busted update_shops _add_clerk
player: enter_vehicle exit_vehicle
content: build_model
vehicle: setup
vehicle_lights: setup
vehicle_wear: setup
vehicle_damage: setup
vehicle_security: setup
vehicle_fittings: fit
vehicle_suspension: setup
plates: of
city_stream: _look _hurry _begin_solid _make_solid _finish_solid _put_prop _take_apart _let_go _finish _show
city_block: step make_small
city_solids: step
city_far: step
rooms: _look _begin _work _people_in
room: setup step let_one_in
ground_shade: lay _lay_blocks _look
terrain: build_near_now _install_near _make_mesh _lay_patch
radio: _play _process
hud: _process
gangs: stand_at
passengers: seat
wildlife: _process
parked: _look
up_close: _process
wanted: clear _set_stars
nearby: _within
minimap: _process
"""
SP = 'const Spans := preload("res://core/spans.gd")\n'
for line in WHAT.strip().splitlines():
    name, functions = line.split(": ")
    path = pathlib.Path(f"core/{name}.gd")
    if not path.exists():
        print("PATCH no", path); continue
    text = path.read_text()
    for one in functions.split():
        found = list(re.finditer(rf"^(static )?func {one}\((.*)\)( -> ([^:]+))?:\n", text, re.M))
        if len(found) != 1:
            print("PATCH", name, one, len(found), "times"); continue
        m = found[0]
        body = text[m.end():re.compile(r"^\S", re.M).search(text + "\nx", m.end()).start()]
        if re.search(r"\bawait\b|\bsuper\b", body):
            print("PATCH", name, one, "waits"); continue
        # (names of the arguments, whatever they are and stand for)
        depth, args, part = 0, [], ""
        for c in m[2] + ",":
            depth += (c in "([{") - (c in ")]}")
            if c == "," and depth == 0:
                if part.strip(): args.append(re.match(r"\s*(\w+)", part)[1])
                part = ""
            else: part += c
        call = f"{one}__timed({', '.join(args)})"
        gives = m[4] and m[4].strip() != "void"
        typed = f"var out__: {m[4]} = {call}" if gives else call
        new = m[0] + "\tvar from__ := Time.get_ticks_usec()\n\t" + typed + f'\n\tSpans.add("{name}.{one}", from__)\n' + ("\treturn out__\n" if gives else "") + "\n\n"
        new += f"{m[1] or ''}func {one}__timed({m[2]}){m[3] or ''}:\n"
        text = text[:m.start()] + new + text[m.end():]
    at = re.compile(r"^(const|var|signal|static var|enum|func|@onready) ", re.M).search(text).start()
    # (not between a comment and what it is about: that does no harm to a scout)
    path.write_text(text[:at] + SP + text[at:])
p = pathlib.Path("tests/pace.gd"); s = p.read_text()
def sub(a, b):
    global s
    assert s.count(a) == 1, (a, s.count(a)); s = s.replace(a, b)
sub("var _main: Node\n", SP + "var _main: Node\n")
sub("	var out := {}\n	for one in _each:\n		for who: String in one.just_now:\n", "	var out := {}\n	for what: String in Spans.now:\n		if Spans.now[what] >= 700:\n			out[\"~\" + what] = snappedf(Spans.now[what] / 1000.0, 0.1)\n	for one in _each:\n		for who: String in one.just_now:\n")
sub("	for one in _each:\n		one.just_now.clear()\n	_began = now\n", "	for one in _each:\n		one.just_now.clear()\n	Spans.now.clear()\n	_began = now\n")
p.write_text(s)
