extends RefCounted
## Pictures of the rooms off the street and of what one buys in them, for tests/look.gd:
## each room from just inside its door, clothes, hair and ink on a few people, and the game's
## own camera at a mirror.

const Humanoid := preload("res://core/humanoid.gd")
const Clothes := preload("res://core/clothes.gd")

## Kind -> [the hour, where the camera stands and looks at in the room's own space (z below
## zero: from its back)].
const VIEWS := {
	"clothes_smart": [13.0, [0.2, 1.75, 1.0], [-0.5, 0.9, 6.0]],
	"clothes_cheap": [13.0, [0.2, 1.75, 1.0], [-0.5, 0.9, 6.0]],
	"barber": [13.0, [-1.6, 1.7, 0.8], [0.9, 0.95, 5.2]],
	"tattoo": [16.0, [-1.6, 1.7, 0.8], [0.6, 0.9, 5.2]],
	"bar": [21.0, [1.6, 1.7, 0.8], [-0.7, 1.0, 6.0]],
	"club": [23.0, [1.4, 1.8, 0.9], [-0.6, 1.0, 8.0]],
	"cinema": [19.0, [-2.6, 1.9, 4.6], [0.5, 1.5, 12.0]],
	"arcade": [19.0, [1.6, 1.7, 0.8], [-0.6, 1.0, 6.0]],
	"diner": [9.0, [1.6, 1.7, 0.8], [-0.6, 0.9, 6.0]],
	"coffee": [9.0, [1.6, 1.7, 0.8], [-0.6, 0.9, 6.0]],
	"gym": [9.0, [1.6, 1.7, 0.8], [-0.6, 0.9, 6.0]],
	"supermarket": [13.0, [1.8, 1.8, 0.7], [-0.5, 0.9, 6.0]],
	"records": [13.0, [1.6, 1.7, 0.8], [-0.6, 0.9, 6.0]],
	"hotel_lobby": [20.0, [0.2, 1.75, 0.9], [0.2, 1.0, 7.0]],
	"flat": [10.0, [0.2, 1.75, 0.7], [-0.6, 0.8, 6.5]],
}

var _look: Node
var _main: Node


func run(look: Node) -> void:
	_look = look
	_main = look._main
	var rooms: Node = _main.systems["rooms"]
	await _dressed()
	await _at_the_mirror()
	await _from_the_street()
	await _nearer()
	for kind: String in VIEWS:
		if look._only != "" and not ("room_" + kind).begins_with(look._only):
			continue
		var place: Dictionary = rooms.place("base." + kind)
		if place.is_empty():
			continue
		var view: Array = VIEWS[kind]
		_main.day_night.set_time(view[0])
		var facade: Transform3D = place["facade"]
		# (You are behind the camera; at a cinema inside, or there is no film on.)
		_main.player.global_position = facade * Vector3(0, 0.1, 1.2 if kind.begins_with("cinema") else -2.5)
		if kind.begins_with("cinema"):
			_look._settle(facade.origin)
			await _look._wait(12)
			_main.systems["indoors"].film.show_at(0, 27.0)
		await _look._shot("room_" + kind, facade * _point(view[1]), facade * _point(view[2]), 72.0)


## A row of shops as you come by it, by day and by night, with nothing hurried: who is in
## there by then is who a player sees. (Said beside each: how many have come, of how many.)
func _from_the_street() -> void:
	var rooms: Node = _main.systems["rooms"]
	for view: Array in [["front_day", 13.0], ["front_night", 21.5]]:
		if _look._only != "" and not String(view[0]).begins_with(_look._only):
			continue
		_main.day_night.set_time(view[1])
		var open: Array = rooms.places.filter(func(one: Dictionary) -> bool:
			var def: Dictionary = Content.kinds("rooms")[one["room"]]
			return def.has("guests") and _main.shop_open(def["hours"], view[1]))
		# The open one with the most others beside it.
		var best: Dictionary = open[0]
		var most := -1
		for one: Dictionary in open:
			var beside := 0
			for other: Dictionary in open:
				if (one["facade"] as Transform3D).origin.distance_to(other["facade"].origin) < 20.0 and one["facade"].basis.z.dot(other["facade"].basis.z) > 0.9:
					beside += 1
			if beside > most:
				most = beside
				best = one
		var facade: Transform3D = best["facade"]
		_main.city.settle(facade.origin)
		for from: Array in [["", 0.0, -7.0], ["_over", 0.0, -14.0], ["_aslant", 13.0, -9.0]]:
			var eye := facade * Vector3(from[1], 1.7, from[2])
			_main.player.global_position = facade * Vector3(from[1], 0.1, from[2] - 1.0)
			_look._camera.global_position = eye
			_look._camera.look_at(facade * Vector3(0, 1.4, 0))
			_look._camera.make_current()
			await _look._wait(240)
			for room: Node3D in rooms.built():
				if room.ready_now and room.is_open() and room.seen_from(eye):
					print("FRONT %s%s: %s, %.0f m off, %d of %d in%s" % [view[0], from[0], room.title, eye.distance_to(room.position), room._came, room._due.size(), ", straight ahead" if room.id == best["id"] else ""])
			await _look._shot(String(view[0]) + String(from[0]), eye, facade * Vector3(0, 1.4, 0), 68.0)


## The two shops with the most on their shelves as one walks up to them and in.
func _nearer() -> void:
	var rooms: Node = _main.systems["rooms"]
	_main.day_night.set_time(13.0)
	for kind: String in ["supermarket", "pharmacy"]:
		var place: Dictionary = rooms.place("base." + kind)
		var facade: Transform3D = place["facade"]
		for view: Array in [["14m", 14.0], ["7m", 7.0], ["door", 1.8], ["inside", -0.8]]:
			var shot := "walk_%s_%s" % [kind, view[0]]
			if _look._only != "" and not shot.begins_with(_look._only):
				continue
			_main.player.global_position = facade * Vector3(0, 0.1, -float(view[1]) - 1.0)
			_look._camera.global_position = facade * Vector3(0.1, 1.7, -float(view[1]))
			_look._camera.look_at(facade * Vector3(-0.1, 1.2, 6.0))
			_look._camera.make_current()
			_main.city.settle(facade.origin)
			await _look._wait(150)
			var room: Node3D = rooms.named(place["id"])
			print("WALK %s: %s" % [shot, "as it is, %d triangles" % room.triangles() if room.close else "from the street, %d triangles" % room.triangles(false)])
			await _look._shot(shot, _look._camera.global_position, facade * Vector3(-0.1, 1.2, 6.0), 30.0 if view[1] > 5.0 else 68.0)


func _point(at: Array) -> Vector3:
	return Vector3(at[0], at[1], at[2])


# --- People, dressed ---------------------------------------------------------------------------

## The sales floor of the smart clothes shop, and people in front of its door's light.
func _dressed() -> void:
	_main.day_night.set_time(13.0)
	var place: Dictionary = _main.systems["rooms"].place("base.clothes_smart")
	var facade: Transform3D = place["facade"]
	_look._settle(facade.origin)
	var room: Node3D = _main.systems["rooms"].named(place["id"])
	room._send_home()
	var clothes: Node = _main.systems["clothes"]
	var none := {"left_arm": 0, "right_arm": 0, "back": 0, "neck": 0}
	var mine: Dictionary = Clothes.HAIR
	var outfits := [
		[{"top": "base.palm_shirt", "bottom": "base.shorts", "shoes": "base.canvas_shoes", "hat": "base.bucket_hat", "glasses": "base.shades"}, mine, "man"],
		[{"top": "base.shirt", "jacket": "base.blazer", "bottom": "base.trousers", "shoes": "base.dress_shoes", "glasses": "base.round_glasses"}, {"cut": "swept", "color": "silver", "beard": "short"}, "man"],
		[{"top": "base.striped_tee", "jacket": "base.bomber", "bottom": "base.jeans", "shoes": "base.trainers", "hat": "base.ball_cap"}, {"cut": "tail", "color": "copper", "beard": "none"}, "woman"],
		[{"top": "base.dotted_tee", "bottom": "base.pleated_skirt", "shoes": "base.canvas_shoes"}, {"cut": "bob", "color": "pink", "beard": "none"}, "woman"]]
	var there: Array[Node3D] = []
	for n in outfits.size():
		there.append(_someone(clothes, facade, Vector3(-1.2 + n * 0.8, 0.02, 2.9), 0.0 if n % 2 == 0 else -0.25, _colored(outfits[n][0]), outfits[n][1], none, outfits[n][2] == "woman"))
	await _look._shot("dressed_outfits", facade * Vector3(0.0, 1.35, 0.35), facade * Vector3(0.0, 0.95, 2.9), 56.0)
	await _look._shot("dressed_outfits_back", facade * Vector3(0.0, 1.5, 5.4), facade * Vector3(0.0, 0.95, 2.9), 56.0)
	_gone(there)
	var cuts := [["curls", "black_brown", "stubble"], ["short", "blond", "none"], ["swept", "chestnut", "full"], ["crest", "teal", "short"], ["shaved", "dark", "stubble"], ["long", "copper", "none"], ["bun", "dark", "none"]]
	for n in cuts.size():
		there.append(_someone(clothes, facade, Vector3(-1.35 + n * 0.45, 0.02, 3.6), (3 - n) * 0.12, Clothes.START, {"cut": cuts[n][0], "color": cuts[n][1], "beard": cuts[n][2]}, none, n > 4))
	await _look._shot("dressed_hair", facade * Vector3(0.0, 1.66, 1.7), facade * Vector3(0.0, 1.58, 3.6), 44.0)
	_gone(there)
	for n in 3:
		var ink := [{"left_arm": 0, "right_arm": 0, "back": 3, "neck": 0}, {"left_arm": 2, "right_arm": 5, "back": 0, "neck": 0}, {"left_arm": 9, "right_arm": 8, "back": 0, "neck": 6}][n] as Dictionary
		there.append(_someone(clothes, facade, Vector3(-0.75 + n * 0.75, 0.02, 3.4), [PI, 1.0, -0.9][n], Clothes.START.merged({"top": "base.tee:white"}, true), {"cut": "crop", "color": "dark", "beard": "none"}, ink, false, n == 0))
	await _look._shot("dressed_ink", facade * Vector3(0.0, 1.35, 1.5), facade * Vector3(0.0, 1.2, 3.4), 44.0)
	_gone(there)
	room.keep_staff()


## Each piece in one of the colours it comes in.
func _colored(on: Dictionary) -> Dictionary:
	var out := {}
	for part: String in on:
		var colors: Array = Clothes.def_of(on[part])["colors"]
		out[part] = Clothes.piece(on[part], colors[hash(on[part]) % colors.size()])
	return out


func _someone(clothes: Node, facade: Transform3D, at: Vector3, turn: float, on: Dictionary, hair: Dictionary, ink: Dictionary, woman: bool, bare := false) -> Node3D:
	var body := Humanoid.new()
	# (Man or woman follows from what they first had on: core/humanoid.gd.)
	for shirt: String in ["blue", "red", "olive", "white", "mustard", "navy", "green", "orange", "yellow"]:
		body.configure(shirt, "denim", ["skin_tan", "skin_light", "skin_dark"][absi(int(at.x * 10.0)) % 3])
		if (body._own(1, 100) < 48) == woman:
			break
	_main.add_child(body)
	body.global_transform = facade * Transform3D(Basis(Vector3.UP, turn), at)
	body.dress(Clothes.look(on, hair, ink, bare).merged({"motifs": clothes._sheet}))
	body.settle()
	body.animate(0.0, 0.1)
	return body


func _gone(them: Array[Node3D]) -> void:
	for one in them:
		one.free()
	them.clear()


# --- As it is played ------------------------------------------------------------------------------

## You, before a mirror and at a bar, through the game's own camera.
func _at_the_mirror() -> void:
	for view: Array in [["clothes_smart", "mirror", 3], ["barber", "chair", 4], ["bar", "sit", 0]]:
		var shot := "played_" + String(view[0])
		if _look._only != "" and not shot.begins_with(_look._only):
			continue
		var place: Dictionary = _main.systems["rooms"].place("base." + String(view[0]))
		var hours: Array = Content.kinds("rooms")[place["room"]]["hours"]
		_main.day_night.set_time(fmod(float(hours[0]) + 2.0, 24.0))
		var indoors: Node = _main.systems["indoors"]
		_main.player.global_position = place["facade"] * Vector3(0, 0.1, 1.0)
		_look._settle(place["facade"].origin)
		var room: Node3D = _main.systems["rooms"].named(place["id"])
		room.keep_hours()
		for spot: Dictionary in room.spots:
			if spot["kind"] == view[1] and not spot.has("taken"):
				_main.player.global_position = room.transform * (spot["at"] as Transform3D).origin
				break
		await _look._wait(12)
		indoors.use()
		for k in int(view[2]):
			indoors.next()
		await _look._wait(60)
		_main.camera_rig._camera.make_current()
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await RenderingServer.frame_post_draw
		_look._print_cost(shot)
		_look.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_look._out, shot])
		RenderingServer.render_loop_enabled = false
		_main.player.get_up()
	_look._camera.make_current()
