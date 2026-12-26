extends Node3D
## What animals leave behind them: prints in soft ground, and droppings, for whoever goes
## after them (core/hunting.gd). A herd has already been somewhere when it is there, so it
## comes with a trail that leads to it, and lays more as it goes. The oldest print makes room
## for the newest: all of them together are one draw.
##
## Going slowly and low (crouching) near a print you read it: whose, how old, which way.

const Animal := preload("res://core/animal.gd")

const MOST := 360
## Prints to a trail, and how far apart they are, in lengths of the animal.
const TRAIL := 34
const AT_A_TIME := 2  # prints of a trail laid in a frame
const STRIDE := 0.62
const DROPPINGS := 11  # every so many prints
const LOOK := 0.25
## Prints are drawn, and laid, up to here (m); one is read from here.
const SEEN := 26.0
const LAID := 70.0
const READ := 2.6
## The order the shader has them in.
const KINDS := ["hoof", "paw", "bird", "claw", "hop", "droppings"]
## How large each is on an animal a meter long (m).
const SIZES := [0.13, 0.13, 0.12, 0.17, 0.2, 0.2]

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;

#include "res://core/screen_color.gdshaderinc"

// Which of KINDS it is, and how plain to see: fresh ones more, and those just read.
varying flat int what;
varying flat float strong;
varying float off;

void vertex() {
	what = int(INSTANCE_CUSTOM.x + 0.5);
	strong = INSTANCE_CUSTOM.y;
	vec4 seen = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	off = length(seen.xyz);
	// (A hand nearer than it is, so uneven ground does not cut through it.)
	seen.xyz *= 1.0 - min(0.05 / max(off, 0.1), 0.2);
	POSITION = PROJECTION_MATRIX * seen;
}

float dot_at(vec2 p, vec2 at, vec2 size) {
	return 1.0 - smoothstep(0.7, 1.1, length((p - at) / size));
}

float toe(vec2 p, float turn, float from, float to, float wide) {
	vec2 way = vec2(sin(turn), -cos(turn));
	float along = clamp(dot(p, way), from, to);
	return 1.0 - smoothstep(wide * 0.6, wide * 1.2, length(p - way * along));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 q = vec2(abs(p.x), p.y);
	float dark = 0.0;
	if (what == 0) {  // two halves, pointed in front
		dark = dot_at(q, vec2(0.25 + 0.14 * p.y, 0.0), vec2(0.2 + 0.09 * p.y, 0.72));
	} else if (what == 1) {  // a pad and four toes
		dark = max(dot_at(p, vec2(0.0, 0.34), vec2(0.42, 0.32)), max(dot_at(q, vec2(0.22, -0.52), vec2(0.15, 0.22)), dot_at(q, vec2(0.58, -0.18), vec2(0.15, 0.21))));
	} else if (what == 2) {  // three toes and a spur
		dark = max(toe(q, 0.0, 0.0, 0.85, 0.07), max(toe(q, 0.75, 0.0, 0.8, 0.07), toe(p, 3.14, 0.0, 0.4, 0.06)));
	} else if (what == 3) {  // spread toes round a palm
		dark = max(dot_at(p, vec2(0.0, 0.25), vec2(0.34, 0.34)), max(toe(q - vec2(0.0, 0.1), 0.25, 0.2, 0.85, 0.08), toe(q - vec2(0.0, 0.1), 1.0, 0.2, 0.8, 0.08)));
	} else if (what == 4) {  // both long hind feet, and the small ones behind them
		dark = max(dot_at(q, vec2(0.36, -0.38), vec2(0.14, 0.46)), max(dot_at(p, vec2(-0.08, 0.42), vec2(0.11, 0.16)), dot_at(p, vec2(0.1, 0.78), vec2(0.11, 0.16))));
	} else {
		for (int k = 0; k < 7; k++) {
			float a = float(k) * 2.4;
			dark = max(dark, dot_at(p, vec2(cos(a), sin(a)) * 0.2 * sqrt(float(k)), vec2(0.17, 0.13)));
		}
	}
	ALBEDO = to_screen(what == 5 ? vec3(0.018, 0.011, 0.006) : vec3(0.030, 0.021, 0.013));
	ALPHA = dark * (what == 5 ? 0.9 : 0.62) * strong * (1.0 - smoothstep(0.6, 1.0, off / 26.0));
}
"""

var world: Node
var wildlife: Node
## Each print: {"kind" (of animal), "at", "way", "when" (s of play)}.
var prints: Array[Dictionary] = []
var _next := 0
var _many: MultiMesh
var _dice := RandomNumberGenerator.new()
var _now := 0.0
var _look := 0.0
## Trails still to be laid, a few prints a frame: {"who", "trail", "k", "takes"}.
var _to_lay: Array[Dictionary] = []
var _read: Dictionary = {}  # a kind of animal -> when a print of it was read


func setup(p_world: Node) -> void:
	world = p_world
	wildlife = world.get_node("Wildlife")
	_dice.seed = randi()
	var square := PlaneMesh.new()
	square.size = Vector2.ONE
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = SHADER
	square.material = look
	_many = MultiMesh.new()
	_many.transform_format = MultiMesh.TRANSFORM_3D
	_many.use_custom_data = true
	_many.mesh = square
	_many.instance_count = MOST
	_many.visible_instance_count = 0
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = _many
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	add_child(drawn)


## What a print is drawn with (core/shader_warmth.gd).
func look() -> Material:
	return _many.mesh.surface_get_material(0)


func clear() -> void:
	prints.clear()
	_to_lay.clear()
	_next = 0
	_many.visible_instance_count = 0
	_read.clear()


## A herd has come: where it was before, a line that wanders to where it is now.
func came_by(herd: Dictionary) -> void:
	var def: Dictionary = Content.kinds("animals")[herd["kind"]]
	if not def.has("prints") or herd["members"].is_empty():
		return
	var one: Animal = herd["members"][0]
	var stride: float = STRIDE * one.body.shape.length * one.size
	var turn := _dice.randf() * TAU
	var trail: Array[Vector3] = [one.position]
	for k in TRAIL:
		turn += _dice.randf_range(-0.22, 0.22)
		trail.append(trail[-1] + Vector3.FORWARD.rotated(Vector3.UP, turn) * stride * 1.6)
	_to_lay.append({"who": one, "trail": trail, "k": TRAIL, "takes": false})


## The next few prints of a herd's trail, the oldest first.
func _lay() -> void:
	var next := _to_lay[0]
	var trail: Array[Vector3] = next["trail"]
	for n in AT_A_TIME:
		var k: int = next["k"]
		if k == 0 or not is_instance_valid(next["who"]):
			_to_lay.pop_front()
			return
		if k == TRAIL or k % 6 == 0:
			next["takes"] = _soft(trail[k])
		if next["takes"]:
			_leave(next["who"], trail[k], trail[k - 1] - trail[k], k, -90.0 - k * 6.0)
		next["k"] = k - 1


## Does the ground there take a print?
func _soft(at: Vector3) -> bool:
	return wildlife.habitat(at.x, at.z) in [&"forest", &"field", &"pasture", &"marsh", &"beach", &"shore", &"hills"]


## One more print of this animal.
func _leave(one: Animal, at: Vector3, way: Vector3, nth: int, when: float) -> void:
	way = (way * Vector3(1, 0, 1)).normalized()
	if way == Vector3.ZERO:
		return
	var dropping: bool = nth % DROPPINGS == 4
	var which := KINDS.find("droppings" if dropping else String(one.def["prints"]))
	var wide: float = SIZES[which] * sqrt(one.body.shape.length * one.size)
	var aside := way.cross(Vector3.UP) * one.body.shape.girth * one.size * (0.7 if nth % 2 == 0 else -0.7)
	at = at + (Vector3.ZERO if dropping else aside)
	at.y = wildlife.ground(at.x, at.z)
	var rise: float = wildlife.ground(at.x + way.x, at.z + way.z) - at.y
	var bank: float = wildlife.ground(at.x - way.z, at.z + way.x) - at.y
	var ahead := (way + Vector3.UP * rise).normalized()
	var up := Vector3(-way.z, bank, way.x).cross(ahead).normalized()
	var print_of := {"kind": one.kind, "at": at, "way": way, "when": _now + when}
	if prints.size() < MOST:
		prints.append(print_of)
		_many.visible_instance_count = prints.size()
	else:
		prints[_next] = print_of
	var turned := Basis(ahead.cross(up).normalized(), up, -ahead) * Basis.from_scale(Vector3(wide, 1.0, wide))
	_many.set_instance_transform(_next, Transform3D(turned, at + up * 0.015))
	_many.set_instance_custom_data(_next, Color(which, 0.85 if when == 0.0 else 0.6, 0.0, 0.0))
	_next = (_next + 1) % MOST


func _process(delta: float) -> void:
	_now += delta
	if not _to_lay.is_empty():
		_lay()
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK
	for one: Animal in wildlife.animals:
		if not one.def.has("prints") or not one.on_ground or one.speed < 0.1 or not one.alive() or one.position.distance_to(wildlife.your_place) > LAID:
			continue
		var from: Vector3 = one.get_meta(&"trod", one.position)
		var stride: float = STRIDE * one.body.shape.length * one.size * (1.0 if one.speed < 3.0 else 2.4)
		if from == one.position or from.distance_to(one.position) > stride:
			var nth: int = one.get_meta(&"steps", 0)
			if _soft(one.position):
				_leave(one, one.position, one.velocity, nth, 0.0)
			one.set_meta(&"trod", one.position)
			one.set_meta(&"steps", nth + 1)
	if world.player.crouching and world.player.vehicle == null:
		read()


## The print by your foot, told once in a while for each kind: whose, how fresh, where to. The ones of
## the same animals stand out from then on.
func read() -> Dictionary:
	var here: Vector3 = world.player.global_position
	var best := {}
	var least := READ
	for one in prints:
		var gap: float = here.distance_to(one["at"])
		if gap < least:
			least = gap
			best = one
	if best.is_empty() or _now - float(_read.get(best["kind"], -INF)) < 25.0:
		return {}
	_read[best["kind"]] = _now
	for k in prints.size():
		if prints[k]["kind"] == best["kind"]:
			var data := _many.get_instance_custom_data(k)
			_many.set_instance_custom_data(k, Color(data.r, 1.0, 0.0, 0.0))
	var hunting: Node = world.systems["hunting"]
	var old: float = _now - float(best["when"])
	GameState.notify(Content.t("sign_read", [Content.display_name(Content.kinds("animals")[best["kind"]]),
			Content.t("sign_fresh" if old < 60.0 else "sign_today"), hunting.compass(best["way"])]))
	return best
