extends RefCounted
## core/stealth.gd: how far steps carry, who hears them, how well an officer sees someone
## crouched, and what can be done from behind.


## Someone with ears.
class Listener extends Node3D:
	var heard: Array[Vector3] = []

	func _ready() -> void:
		add_to_group("npc")

	func hear(where: Vector3, called: bool) -> void:
		if called:
			heard.append(where)


func run(t: Node) -> void:
	var main: Node = await t.world()
	var player: CharacterBody3D = main.player
	var stealth: Node = main.systems["stealth"]
	main.day_night.paused = true
	main.day_night.set_time(12.0)
	main.weather.forced = "clear"
	for npc in t.get_tree().get_nodes_in_group("npc"):
		if npc.get("role") != &"clerk":  # (who the shops open and shut with)
			npc.queue_free()
	await t.frames(2)
	player.global_position = Vector3(0, 0.1, 26)
	player.velocity = Vector3.ZERO
	await t.frames(5)

	var paces := {}
	for pace: Array in [["crouched", 2.0, true], ["walking", 4.0, false], ["running", 8.0, false]]:
		player.crouching = pace[2]
		player.velocity = Vector3(0, 0, -pace[1])
		paces[pace[0]] = stealth.carries()
	player.velocity = Vector3.ZERO
	paces["still"] = stealth.carries()
	t.check(paces["still"] == 0.0 and paces["crouched"] < 2.0 and paces["walking"] > paces["crouched"] * 2.0 and paces["running"] > paces["walking"] * 2.0,
		"the faster, the further off one is heard: %s" % paces)

	var near := Listener.new()
	var far := Listener.new()
	main.add_child(near)
	main.add_child(far)
	near.global_position = player.global_position + Vector3(0, 0, 9)
	far.global_position = player.global_position + Vector3(0, 0, 40)
	player.crouching = true
	await t.frames(3)
	stealth.whistle()
	t.check(near.heard.size() == 1 and near.heard[0].distance_to(player.global_position) < 0.5 and far.heard.is_empty(), "a whistle is heard by who is near, and they know where from")
	near.queue_free()
	far.queue_free()

	# An officer looking up the street, someone coming from behind and someone in front.
	var cop: Node3D = main.spawn_cop_at(player.global_position + Vector3(0, 0, -6))
	cop.go("walk")
	cop.set_process(false)
	cop.rotation.y = 0.0  # (facing -z, away)
	await t.frames(2)
	var from: Vector3 = player.global_position
	player.global_position = cop.global_position + Vector3(0, 0, 2.2)
	player.crouching = false
	var stood: bool = main.wanted.sees(cop, player.global_position)
	player.crouching = true
	t.check(stood and not main.wanted.sees(cop, player.global_position), "2.2 m behind an officer: noticed standing, not crouched")
	player.global_position = cop.global_position + Vector3(0, 0, -26)
	player.crouching = false
	stood = main.wanted.sees(cop, player.global_position)
	player.crouching = true
	t.check(stood and not main.wanted.sees(cop, player.global_position), "26 m in front of one: the same")
	# By night, under a street lamp and a long way from any.
	var here: Vector3 = player.global_position
	main.day_night.set_time(1.0)
	await t.frames(3)
	var seen := []
	for spot: Vector3 in [Vector3(Materials._lamp_spots[0].x, 0.1, Materials._lamp_spots[0].y), Vector3(0, 300, 5000)]:
		player.global_position = spot
		player.crouching = true
		seen.append(stealth.noticed(spot, 3.0).y)
	main.day_night.set_time(12.0)
	player.global_position = here
	player.velocity = Vector3.ZERO
	await t.frames(2)
	t.check(seen[1] < seen[0] * 0.8, "at night the dark hides better than the light of a lamp (seen from %.2f and %.2f as far as standing)" % [seen[1], seen[0]])

	# From behind.
	player.global_position = cop.global_position + Vector3(0, 0, 1.0)
	player.set_facing(0.0)
	player.crouching = true
	var stars: int = main.wanted.stars
	t.check(stealth.within_reach() == cop and stealth.strikes(), "right behind them there is another way than a punch")
	for i in 150:
		await t.get_tree().physics_frame
	t.check(cop.state == "down" and main.wanted.stars == stars, "they lie down, and nobody comes")
	t.check(player.crouching and not player.busy, "and one is free to creep on")
	cop.queue_free()
	await t.frames(2)
	var other: Node3D = main.spawn_cop_at(from + Vector3(0, 0, -6))
	other.go("walk")
	other.set_process(false)
	other.rotation.y = PI
	player.global_position = other.global_position + Vector3(0, 0, 1.0)
	player.crouching = true
	t.check(stealth.within_reach() == null, "not to someone who looks at you")
	other.queue_free()
