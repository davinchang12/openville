extends RefCounted
## Races through the air: where one starts, everyone in formation, and on the way, through the
## camera the game has, with somebody at your stick who knows the course.

const Pilot := preload("res://core/race_pilot.gd")

## race -> [hour, [picture, so many metres along]...]
const ON_THE_WAY := {
	"bayport.unfinished_business": [16.5, ["bridge", 560], ["bay", 900]],
	"bayport.salt_spray_loop": [9.0, ["pier", 10], ["lab", 860]],
	"bayport.over_the_rooftops": [18.2, ["gap", 640], ["tower", 880], ["sea", 1700]],
}

var _look: Node
var _races: Node
var _paces: PackedFloat32Array


func run(look: Node) -> void:
	_look = look
	var main: Node = look._main
	_races = main.systems["races"]
	var player: CharacterBody3D = main.player
	var card: Control = main.systems["missions"].card
	GameState.money = 9000
	player.visible = true
	for id: String in ON_THE_WAY:
		var called := id.trim_prefix("bayport.")
		main.day_night.set_time(ON_THE_WAY[id][0])
		var start: Transform3D = _races.start_of(id)
		main.hud.visible = false
		main.terrain.build_near_now(start.origin)
		player.global_position = start.origin + start.basis * Vector3(3.0, 0.1, 7.0)
		await look._wait(40)
		# (Of the pad from the other side: a helicopter stands on it.)
		var from := Vector3(6.0, 4.0, -15.0 if called == "over_the_rooftops" else 15.0)
		await look._shot("race_%s_start" % called, start.origin + start.basis * from, start.origin + Vector3.UP * 1.0, 60.0)
		player.global_position = start.origin
		await look._wait(6)
		if card.asking():
			card.pick(1)
		if not _races.begin(id):
			look._not_drawn("race_" + called, "it does not begin")
			continue
		main.hud.visible = true
		main.camera_rig._camera.make_current()
		await look._as_it_is("race_%s_grid" % called, 100)
		while _races.state == 1:
			await look._wait(5)
		var craft: Node3D = player.vehicle
		_paces = Pilot.paces_of(craft, _races.course, 0.9)
		craft.pilot = self
		for one: Array in ON_THE_WAY[id].slice(1):
			_jump_to(craft, one[1])
			await look._as_it_is("race_%s_%s" % [called, one[0]], 80)
			print("AT %s %s %d m along, %.0f m up, the others %s" % [called, one[0], _races.along, craft.global_position.y, _races.rivals.map(func(other: Node3D) -> int: return int(other.along))])
		# (And a ring from beside it, with whoever comes through.)
		if called == "unfinished_business":
			_jump_to(craft, 200)
			main.hud.visible = false
			await look._wait(30)
			var ring: Node3D = _races._rings[0]
			await look._shot("race_ring", ring.global_position + ring.global_basis * Vector3(24.0, 6.0, 34.0), ring.global_position, 58.0)
		craft.pilot = null
		_races._clear()
		player.global_position = Vector3(2.5, 0.1, 40)
	main.hud.visible = false


## Everyone so far along, the others a little ahead.
func _jump_to(craft: Node3D, metres: float) -> void:
	var course: RefCounted = _races.course
	var rings := Array(course.gates)
	_look._main.terrain.build_near_now(course.at(metres))
	Pilot.launch(craft, course.place(metres), maxf(Pilot.formation(craft), 25.0))
	_races.along = metres
	_races.passed = rings.filter(func(gate: float) -> bool: return gate < metres).size()
	_races._was = craft.global_position
	_races._stand_gates()
	for k: int in _races.rivals.size():
		var one: Node3D = _races.rivals[k]
		var there := metres + 22.0 + 20.0 * k
		one.hand.along = there
		one.hand.passed = rings.filter(func(gate: float) -> bool: return gate < there).size()
		Pilot.launch(one, course.place(there, one.hand._lane), maxf(Pilot.formation(one), 25.0))
		one.hand._was = one.global_position


## (At the controls of your own craft: core/race_pilot.gd steers.)
func hands(craft: Node3D) -> Vector3:
	return Pilot.steer(craft, _races.course, _races.along, 0.0, 0.0, _races.course.pace_at(_paces, _races.along + craft.speed * 0.3))
