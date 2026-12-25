extends RefCounted
## core/quality.gd: the step a device ends on and how it gets there, on devices that are
## only a table of how long a frame takes them; then what a step does to the streets.

const Quality := preload("res://core/quality.gd")
const Screen := preload("res://core/screen.gd")
const TARGET := 1.0 / 30.0


func run(t: Node) -> void:
	_the_table(t)
	_the_start(t)
	_the_judge(t)
	await _the_streets(t)


func _the_table(t: Node) -> void:
	var lighter := true
	for i in range(1, Quality.STEPS.size()):
		for what in ["pixels", "msaa", "shadows", "detail", "blocks", "solid", "people", "cars"]:
			lighter = lighter and Quality.STEPS[i - 1][what] <= Quality.STEPS[i][what]
		lighter = lighter and Quality.STEPS[i - 1]["coarse"] >= Quality.STEPS[i]["coarse"]
	t.check(lighter, "every step down draws no more of anything than the one above it")
	var phone := Vector2(2532, 1170)
	var scale := Quality.render_scale(phone, 0.55)
	t.check(absf(phone.x * scale * phone.y * scale - 550000.0) < 1000.0, "a sharp phone screen is drawn at the step's pixels, not its own (scale %.2f)" % scale)
	t.check(Quality.render_scale(Vector2(1280, 720), 2.1) == 1.0, "a small window is drawn as it is")


func _the_start(t: Node) -> void:
	var name_of := func(device: Dictionary) -> String: return Quality.STEPS[Quality.starting_step(device)]["name"]
	var got: Array = [name_of.call({"strong": true, "cores": 8}), name_of.call({"strong": true, "integrated": true, "cores": 8}),
		name_of.call({"browser": true, "strong": false, "cores": 8}), name_of.call({"browser": true, "handheld": true, "strong": false, "cores": 8}),
		name_of.call({"browser": true, "handheld": true, "strong": false, "cores": 4})]
	t.check(got == ["full", "laptop", "browser", "phone", "least"], "a good laptop, a weak one, a browser, a phone and an old phone start where they should (%s)" % [got])
	t.check(Quality.starting_step({"handheld": true, "cores": 4}, 3) == 3, "a device starts where it settled last time")
	var asked: Array = []
	for args: PackedStringArray in [PackedStringArray(["--quality=low"]), PackedStringArray(["--region=jakarta", "--quality=high"]), PackedStringArray(["--quality=phone"]), PackedStringArray(["--region=jakarta"])]:
		asked.append(Quality.asked_for(args))
	t.check(asked == [2, 4, 1, -1], "--quality= holds it to a tier or a step, and nothing else does (%s)" % [asked])


## Plays `seconds` on a device that takes `costs[step]` seconds a frame (never less than
## the cap allows); `hitch` seconds come on top every `every` seconds. Every change as
## [when, step].
func _play(start: int, costs: Array, seconds: float, hitch := 0.0, every := 1e9) -> Array:
	var judge := Quality.Judge.new(start, costs.size() - 1, TARGET)
	var changes: Array = []
	var now := 0.0
	var next_hitch := every
	while now < seconds:
		var took := maxf(costs[judge.step], TARGET)
		if now >= next_hitch:
			took += hitch
			next_hitch += every
		now += took
		if judge.frame(took):
			changes.append([now, judge.step])
	return changes


func _last(changes: Array, start: int) -> int:
	return start if changes.is_empty() else changes[-1][1]


func _the_judge(t: Node) -> void:
	var fast := [0.01, 0.012, 0.015, 0.02, 0.03]
	var middling := [0.02, 0.025, 0.032, 0.05, 0.08]  # step 2 is all it can do
	var poor := [0.05, 0.08, 0.1, 0.2, 0.3]           # nothing is quick enough

	var up := _play(1, fast, 200.0)
	t.check(_last(up, 1) == 4 and up.size() == 3, "a device with room to spare goes up to the top, a step at a time (%s)" % [up])
	var down := _play(4, middling, 30.0)
	t.check(_last(down, 4) == 2 and down[-1][0] < 15.0, "a device that is too slow is where it can play within 15 s (%s)" % [down])
	var hour := _play(4, middling, 3600.0)
	t.check(_last(hour, 4) == 2 and hour.size() <= 10, "in an hour it tries for more a handful of times, not all the time (%d changes)" % hour.size())
	var worst := _play(2, poor, 60.0)
	t.check(_last(worst, 2) == 0 and worst.size() == 2, "on the lowest step it stays there, however slow (%s)" % [worst])

	var asks: Array = []
	for cost: float in [0.012, 0.022]:
		var at_60 := Quality.Judge.new(0, 0, 1.0 / 60.0)
		for i in 600:
			at_60.frame(maxf(cost, 1.0 / 60.0))
		asks.append(at_60.beaten())
	t.check(asks == [false, true], "slow on the lowest step it asks for fewer pictures a second, and only then (%s)" % [asks])

	# In a browser only whole shares of what the screen shows can be had.
	var paces := {}
	var calm := true
	for screen: float in [60.0, 75.0, 90.0, 100.0, 120.0, 144.0, 165.0, 240.0]:
		var between := Screen.apart(60, screen)
		paces[int(screen)] = roundi(1.0 / between)
		var on_it := Quality.Judge.new(0, 0, between)
		for i in 1200:
			on_it.frame(between)
		calm = calm and not on_it.beaten() and roundi(1.0 / Screen.apart(30, screen)) in range(25, 38)
	t.check(paces == {60: 60, 75: 75, 90: 45, 100: 50, 120: 60, 144: 72, 165: 55, 240: 60} and calm,
			"on any screen the pictures come evenly, and keeping up with them is not slowness (%s)" % [paces])

	t.check(_play(2, middling, 15.0, 0.6, 5.0).is_empty(), "a hitch now and then changes nothing")
	var spike: Array = []
	var judge := Quality.Judge.new(2, 4, TARGET)
	for i in 600:
		if judge.frame(0.09 if i > 200 and i < 230 else TARGET):
			spike.append(i)
	t.check(spike.is_empty() or spike[0] > 260, "nor does a spike of three seconds, while it lasts (%s)" % [spike])
	var away := Quality.Judge.new(2, 4, TARGET)
	var moved := false
	for i in 20:
		moved = away.frame(30.0) or moved
	t.check(not moved, "coming back to a tab that was hidden is not slowness")
	var edge := _play(2, [0.02, 0.025, TARGET * 1.12, 0.05, 0.08], 600.0)
	t.check(edge.is_empty(), "a device a little behind its target is left alone (%s)" % [edge])


func _pedestrians(world: Node) -> Array:
	return world.npc_root.get_children().filter(func(p: Node) -> bool: return p.role == &"pedestrian")


func _the_streets(t: Node) -> void:
	var world: Node = await t.world()
	var all := _pedestrians(world).size()
	var cars: int = world.traffic.settings["count"]
	var near: Array = _pedestrians(world).filter(func(p: Node3D) -> bool: return p.global_position.distance_to(world.camera_rig.global_position) < 60.0)
	world.quality.hold(0)
	await t.frames(130)
	var out := _pedestrians(world)
	t.check(out.size() < all and out.size() >= ceili(all * 0.4), "on the lowest step fewer are out in the streets (%d of %d)" % [out.size(), all])
	t.check(near.all(func(p: Node) -> bool: return out.has(p)), "and nobody near you has vanished (%d near)" % near.size())
	t.check(world.traffic.settings["count"] < cars and int(world.region["traffic"]["count"]) == cars, "fewer cars are asked for (%d of %d), and the region's own number is not touched" % [world.traffic.settings["count"], cars])
	t.check(not world._sun.shadow_enabled, "and nothing casts a shadow")
	var swap := []
	for look: ShaderMaterial in world.terrain.looks():
		swap.append(look.get_shader_parameter("swap_at"))
	t.check(swap.size() == 2 and swap[0] == swap[1] and swap[0] >= 36.0, "even there a tree next to you is the full one, and one version ends where the other begins (%s m)" % [swap])
	var plants := 0
	var short := 0
	for thing: Node in world.terrain.find_children("*", "MultiMeshInstance3D", true, false):
		if thing.get_meta(&"in_full", false):
			plants += 1
			# (A square is 64 m to a side: its furthest corner is so far from its middle.)
			short += int(thing.visibility_range_end < swap[0] * 1.12 + 45.0)
	t.check(plants > 0 and short == 0, "and none of its square is left out before that (%d of %d)" % [short, plants])
	world.quality.hold(4)
	await t.frames(130)
	t.check(_pedestrians(world).size() > out.size() or out.size() == all, "with room again they come back out (%d of %d)" % [_pedestrians(world).size(), all])
	t.check(world.traffic.settings["count"] == cars and world._sun.shadow_enabled, "and so do the cars and the shadows")
