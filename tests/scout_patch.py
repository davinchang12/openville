"""python scout_patch.py spans.gd.txt: in the folder of a build, times functions by name (core/spans.gd):
each is renamed, and one of its name put before it that calls it by the clock."""
import pathlib, re, shutil, sys
shutil.copy(sys.argv[1], "core/spans.gd")
WHAT = """
person: setup _ready post
humanoid: _ready _put_on set_pose _show_mesh settle come_closer be_close _take_in_hand
body_mesh: of near begin go_on make_next _piece
loft: add mesh _numbers smooth
model: setup sit _throw_shade
plates: of instance packed
materials: dressed_material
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
cast_member: _process
finds: _process
buses: _process
sea_traffic: _process
wakes: _process
missions: _process
leads: _process
night_lights: _process
weather: _process
touch_controls: _process
camera_rig: _process
made_ready: _process
saving: _process
pastimes: _process
quality: _process
rail_track: _process
emergency: _process
"""
if len(sys.argv) > 2:
    WHAT = """
traffic_car: _process _physics_process _go_on _drive _along _look_at_the_way _patrol _hunt_on _be_heard _show_driver _move_on _catch_up _is_close _keep_off _keep_to_the_road _plan_next _bend_speed _find_bends _slip_back _crew_foe _mind_the_light
driver_mind: look _face_ahead _look_round_the_bend blocked cruise drive _go_round _listen _free _first_ahead
pursuit: drive _go _something_ahead _round_trunks _on_the_verge _anyone_near _take_a_place
car_crew: step
car_gunner: step can_see aboard _shoot _nothing_between
trunks: taken first
nearby: _within _draw_up
person: _process _on_duty _brawl _stagger _work _chase _plan_route _go_after _search_spot_now _arrest _sits_out _on_crime witness hear _lie_there _step_to _can_go _as_far_as _phone_it_in _threatened
humanoid: animate set_pose _process settle _apply
gunman: step think _process
vehicle: _physics_process _step _ride _doze _look_up _left_alone _far_off _update_engine_sound _controls _meet _run_into _brush _wade _road_grip _skid _slip _land _crashes _lean
made_ready: _process _have
content: make_ready
city_stream: _process _look _hurry
city_block: step
city_solids: step
ground_shade: _process lay _lay_blocks _look
terrain: _process _install_near _make_mesh
rooms: _process _look _work _people_in
wanted: _process _physics_process
model: _process
wildlife: _process
population: _process _people _cars _near _drop
night_lights: _process
camera_rig: _process
lanes: seek metres_to
bodies_ready: _process
around: ground
"""
if len(sys.argv) > 2 and sys.argv[2] == "top":
    # (Only what the engine itself calls: nothing in it is counted twice, and few are timed.)
    WHAT = "\n".join(f"{path.stem}: {' '.join(its)}" for path in sorted(pathlib.Path("core").glob("*.gd"))
        if (its := re.findall(r"^func (_process|_physics_process|_integrate_forces)\(", path.read_text(), re.M)))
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
        call = f"{one}__timed_{name}({', '.join(args)})"
        gives = m[4] and m[4].strip() != "void"
        typed = f"var out__: {m[4]} = {call}" if gives else call
        new = m[0] + "\tvar from__ := Time.get_ticks_usec()\n\t" + typed + f'\n\tSpans_{name}.add("{name}.{one}", from__)\n' + ("\treturn out__\n" if gives else "") + "\n\n"
        new += f"{m[1] or ''}func {one}__timed_{name}({m[2]}){m[3] or ''}:\n"
        text = text[:m.start()] + new + text[m.end():]
    at = re.compile(r"^(const|var|signal|static var|static func|class|enum|func|@onready) ", re.M).search(text).start()
    # (not between a comment and what it is about: that does no harm to a scout)
    path.write_text(text[:at] + SP.replace("Spans", f"Spans_{name}", 1) + text[at:])
p = pathlib.Path("tests/pace.gd"); s = p.read_text()
def sub(a, b):
    global s
    assert s.count(a) == 1, (a, s.count(a)); s = s.replace(a, b)
sub("var _main: Node\n", SP + "var _main: Node\n")
sub("	var out := {}\n	for one in _each:\n		for who: String in one.just_now:\n", "	var out := {}\n	for what: String in Spans.now:\n		if Spans.now[what] >= 700:\n			out[\"~\" + what] = snappedf(Spans.now[what] / 1000.0, 0.1)\n	for one in _each:\n		for who: String in one.just_now:\n")
sub("	for one in _each:\n		one.just_now.clear()\n	_began = now\n", "	for one in _each:\n		one.just_now.clear()\n	Spans.now.clear()\n	_began = now\n")
sub("	_hitches.clear()\n", "	_hitches.clear()\n	Spans.all.clear()\n")
sub('		"frames": _frames, "hitches": _hitches}))\n', '		"frames": _frames, "hitches": _hitches}))\n	Spans.said(stretch, _frames.size())\n')
p.write_text(s)
