extends Node3D
## The airfield out of town (region "world.airfield"): a runway on levelled land by the water
## (RoadNetwork "at"), its taxiway, the clubhouse of the flying school and what may be flown
## from there. The apron with the hangars and the tower beside it is somebody else's: a zone
## (core/zones.gd, look "apron"). And now and then a plane that is none of yours goes over.
##
## In region data:
##   "yard"      which of the world's yards it is
##   "name"      in each language
##   "planes"    what stands there: {"vehicle", "at": [x, z] on the yard, "rot", "afloat"}
##   "goes_over" the vehicle that flies over by itself

const Yard := preload("res://core/yard.gd")
const Kit := preload("res://core/airfield_kit.gd")
const Helicopter := preload("res://core/helicopter.gd")
const Aeroplane := preload("res://core/plane.gd")

## On the yard (m): the runway's middle line and size, the taxiway's, where the clubhouse is,
## the middle of the ring a parachute is to land in, and the pad for the school's helicopter.
const RUNWAY_Z := -40.0
const RUNWAY := Vector2(456.0, 20.0)
const TAXIWAY_Z := -11.5
const CLUBHOUSE := Vector3(-68.0, 0.06, 46.0)
const TARGET := Vector3(-190.0, 0.0, 24.0)
const PAD := Vector3(-138.0, 0.0, 18.0)
const GATE := Vector2(-94.0, 7.0)
## A bridge nobody finished, in the bay: the middle of its span (y: its underside), which
## runs along Z, and how much room there is between its towers.
const BRIDGE := Vector3(180.0, 21.0, -262.0)
const BRIDGE_OPEN := 104.0
const JETTY := Vector3(-104.0, 0.0, -63.5)

## From how far off (m) the field is drawn: from the air, not from the streets of the city.
const SEEN_FROM := 1800.0

## A plane goes over this often (s), at this speed and this high over everything on its way.
const GOES_OVER := Vector2(150.0, 280.0)
const PASSES_AT := 46.0
const PASSES_OVER := 95.0
const COMES_FROM := 1300.0

var world: Node
var yard: Yard
var cfg: Dictionary = {}
var name_of_it := ""
var _dice := RandomNumberGenerator.new()
var _next := 90.0
var _passing: Node3D


func setup(p_world: Node) -> void:
	world = p_world
	cfg = world.region.get("world", {}).get("airfield", {})
	var gen: RefCounted = world.world_gen
	if cfg.is_empty() or gen == null or gen.roads == null or not gen.roads.yards.has(cfg["yard"]):
		cfg = {}
		set_process(false)
		return
	_dice.seed = 1717
	name_of_it = Content.display_name(cfg)
	yard = Yard.new()
	yard.name = "Field"
	yard.setup(gen.roads.yards[cfg["yard"]], GATE, gen, false)
	add_child(yard)
	_furnish()
	world.landmarks.append({"name": "AIRFIELD", "role": "airfield", "pos": yard.to_global(CLUBHOUSE), "yaw": yard.rotation.y})
	populate()


func populate() -> void:
	var planes: Array = cfg.get("planes", [])
	for k in planes.size():
		var entry: Dictionary = planes[k]
		var at := yard.to_global(Vector3(entry["at"][0], Yard.UP, entry["at"][1]))
		if entry.get("afloat", false):
			at.y = world.world_gen.sea_level - Aeroplane.DRAUGHT
		world.spawn_vehicle(entry["vehicle"], at, yard.rotation.y + deg_to_rad(float(entry.get("rot", 0))), "airfield:%d" % k, entry.get("paint", ""))


## Where something on the runway stands, `along` from its middle (m), and which way it looks:
## 1 along the yard's X, -1 back.
func on_the_runway(along: float, way: float) -> Transform3D:
	return yard.global_transform * Transform3D(Basis(Vector3.UP, -PI * 0.5 * way), Vector3(along, Yard.UP, RUNWAY_Z))


func _furnish() -> void:
	Kit.runway(yard, RUNWAY_Z, RUNWAY)
	var half := RUNWAY.x * 0.5
	var edge := RUNWAY_Z + RUNWAY.y * 0.5
	Kit.paved(yard, Vector2(0, TAXIWAY_Z), Vector2(half * 2.0, 9.0), Color("585a5e"))
	Kit.stripe(yard, Vector2(0, TAXIWAY_Z), Vector2(half * 2.0 - 10.0, 0.22), Kit.AMBER)
	var side := TAXIWAY_Z - 4.5
	for x: float in [-half + 6.0, 0.0, half - 6.0]:
		Kit.paved(yard, Vector2(x, (edge + side) * 0.5), Vector2(12.0, side - edge), Color("585a5e"))
		Kit.stripe(yard, Vector2(x, (edge + side) * 0.5 + 1.0), Vector2(0.22, side - edge + 4.0), Kit.AMBER)
		for k in 2:  # (stop here, and look)
			Kit.stripe(yard, Vector2(x, edge + 3.0 + k * 0.7), Vector2(11.0, 0.24), Kit.AMBER)
	for k in 12:
		Kit.lamp(yard, Vector2(-half + 24.0 + k * (half * 2.0 - 48.0) / 11.0, side - 0.8), Color("8fb4e8"), Kit.LAMP_BLUE)
	# The way to the apron next door, and the school's own.
	Kit.paved(yard, Vector2(109.0, -2.5), Vector2(52.0, 9.0), Kit.APRON)
	Kit.paved(yard, Vector2(-85.0, 16.5), Vector2(134.0, 47.0), Kit.APRON)
	for k in 3:
		Kit.stand(yard, Vector2(-32.0 - k * 19.0, TAXIWAY_Z + 4.5), Vector2(-32.0 - k * 19.0, 6.0))
	Kit.paved(yard, Vector2(-85.0, 51.8), Vector2(134.0, 23.5), Color("77756f"))
	for k in 9:
		Kit.stripe(yard, Vector2(-48.0 + k * 3.0, 57.0), Vector2(0.14, 5.4))
	yard.landing_mark(PAD, 6.5)
	for k in 10:
		var lamp := PAD + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 10.0) * 7.5
		Kit.lamp(yard, Vector2(lamp.x, lamp.z), Color("f2e6b0"), Color(1.5, 1.25, 0.6))
	Kit.clubhouse(yard, CLUBHOUSE)
	yard.words(name_of_it.to_upper(), CLUBHOUSE + Vector3(0, 3.02, -3.62), 0.62, Color("23423f"), PI)
	yard.words(name_of_it.to_upper(), CLUBHOUSE + Vector3(0, 3.0, 3.62), 0.5, Color("23423f"))
	yard.windsock(Vector3(-160.0, 0, -8.0 + 3.0), 6.5)
	# Rings in the grass, for whoever comes down under a parachute.
	yard.ring_on_floor(TARGET, 0.02, 1.4, Color("e8641e"))
	for ring: Array in [[5.0, 0.7], [12.0, 0.7], [22.0, 0.6]]:
		yard.ring_on_floor(TARGET, ring[0], ring[1], Color("f4f4f0"))
	Kit.jetty(yard, JETTY, 32.0, yard.global_position.y - world.world_gen.sea_level)
	Kit.unfinished_bridge(yard, BRIDGE, BRIDGE_OPEN, world.world_gen.sea_level - yard.global_position.y)
	yard.floodlight(Vector3(-150.0, 0, 40.0), 9.0, Vector3(1, 0, -0.6))
	yard.floodlight(Vector3(-24.0, 0, 38.0), 9.0, Vector3(-1, 0, -0.6))
	yard.finish(SEEN_FROM)


# --- One of nobody's ----------------------------------------------------------------------

## Is the weather for flying, and is it light?
func _flying_weather() -> bool:
	return Materials.night < 0.5 and world.weather.state in ["clear", "cloudy"]


func _process(delta: float) -> void:
	if _passing:
		_go_on(delta)
		return
	_next -= delta
	if _next > 0.0:
		return
	_next = _dice.randf_range(GOES_OVER.x, GOES_OVER.y)
	if cfg.has("goes_over") and _flying_weather():
		send_over(world.player.global_position)


## A plane from out of sight, past a little beside a place, and on out of sight.
func send_over(place: Vector3) -> Node3D:
	var from := yard.global_position - place
	var way := Vector3(from.x, 0.0, from.z).normalized().rotated(Vector3.UP, _dice.randf_range(-0.5, 0.5)) * (1.0 if _dice.randf() < 0.5 else -1.0)
	var middle := place + way.cross(Vector3.UP) * _dice.randf_range(-140.0, 140.0)
	var gen: RefCounted = world.world_gen
	var high: float = gen.sea_level
	for k in 27:
		var at := middle + way * COMES_FROM * (k / 13.0 - 1.0)
		high = maxf(high, gen.height(at.x, at.z))
	var def: Dictionary = Content.vehicles[cfg["goes_over"]]
	_passing = Node3D.new()
	_passing.name = "Passing"
	add_child(_passing)
	var model := Content.build_model(def["model"], Content.paint_for(def, str(_dice.randi() % 97)))
	_passing.add_child(model)
	for turned: Dictionary in def["plane"]["propellers"]:
		var disc := Helicopter._part(Helicopter._disc_mesh(float(turned["radius"]), int(turned.get("blades", 2))), Helicopter._blur())
		disc.position = Content.vec3(turned["at"])
		disc.rotation.x = PI * 0.5
		model.add_child(disc)
	var sound := Audio.loop_player(def["engine_sound"], 6.0, 600.0)
	sound.unit_size = 24.0
	_passing.add_child(sound)
	sound.play()
	_passing.global_position = Vector3(middle.x, high + PASSES_OVER, middle.z) - way * COMES_FROM
	_passing.look_at(_passing.global_position + way)
	_passing.set_meta("left", COMES_FROM * 2.0)
	_passing.set_meta("bank", _dice.randf_range(-0.06, 0.06))
	return _passing


## Straight on, all but: a hand on the stick is never quite still.
func _go_on(delta: float) -> void:
	var left: float = _passing.get_meta("left") - PASSES_AT * delta
	if left <= 0.0:
		_passing.queue_free()
		_passing = null
		return
	_passing.set_meta("left", left)
	var time := left / PASSES_AT
	var bank: float = _passing.get_meta("bank") + 0.05 * sin(time * 0.7)
	_passing.global_position += (-_passing.global_basis.z * Vector3(1, 0, 1)).normalized() * PASSES_AT * delta + Vector3.UP * sin(time * 0.5) * 0.4 * delta
	_passing.rotation = Vector3(0.0, _passing.rotation.y - bank * 0.2 * delta, -bank)
