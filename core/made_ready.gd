extends Node
## Gets things ready before they are needed: what takes longer to make than a picture has is
## seen as a stumble when it is made at the moment it first comes into sight.
##
## - The shape of what people take in hand or on their back and what is hidden about the
##   place, and of every kind of vehicle there is here (core/recipe.gd): a little in every
##   frame until all are done, more of it while a menu is open. What is needed before its
##   turn is finished on the spot, as ever.
## - The skin of every kind of animal (core/animal_mesh.gd): likewise, those of the street
##   first. None comes out before there is one.
## - The parked cars as they are seen from afar, in all their paints (core/parked.gd): under a menu.
## - What the bodies of the people of the street are put together from: under a menu.
## - How they walk, run and creep (core/body_motion.gd): likewise, one pace a frame.
## - What grows in the country and the parks (core/plants.gd): one kind a frame, under a menu or
##   when nobody else makes anything.
## - What grows and swims in the sea (core/sea_life.gd): one shape a frame, under a menu.
## - Every sound: read, and in a browser handed to the page, which plays them.
## - Its look (core/shader_warmth.gd), where the graphics card is given its programs one by
##   one as they are first drawn with (the Compatibility renderer): only while a menu is
##   open, since nothing can be done about how long one takes.
## - The names over the shops of a big city, as shapes (core/city_shapes.gd): one a frame,
##   under a menu, the nearest first. There are a few dozen, and a street is full of them.
## - The letters of what is said over the game (core/letters_ready.gd), a few a picture.
## - The buttons for the thumb, on a touch screen (core/touch_controls.gd): one a picture, in
##   play when nobody else makes anything in it. In a window of another size once more.

const ShaderWarmth := preload("res://core/shader_warmth.gd")
const LettersReady := preload("res://core/letters_ready.gd")
const Attachments := preload("res://core/attachments.gd")
const Parachute := preload("res://core/parachute.gd")
const Salvage := preload("res://core/salvage.gd")
const Screen := preload("res://core/screen.gd")
const AnimalBody := preload("res://core/animal_body.gd")
const Humanoid := preload("res://core/humanoid.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const Plants := preload("res://core/plants.gd")

const SOUNDS := "sounds/"
## What goes on for as long as its cause does, beside the engines and sirens of vehicles.
const GO_ON := ["sounds/fire.wav", "sounds/rush.wav", "sounds/stall_horn.wav", "sounds/car_alarm.wav",
		"sounds/hull_rush.wav", "sounds/ballast.wav", "sounds/engine_electric.wav", "sounds/rain.wav", "sounds/wind.wav"]
## The share of a picture's time that goes to it: in play, and under a menu.
const IN_PLAY := 0.09
const IN_MENU := 0.5
const ANIMALS_IN_PLAY := 0.03
## So many times as many looks in a picture that is dark, of which there are few.
const IN_THE_DARK := 6
## And so long for all the rest in each of those (µs), once the street is there.
const UNSEEN := 100000.0

var _world: Node
var _models: Array[Dictionary] = []
var _left := 0.0  # µs for them; less than nothing: one step went on for longer than there was time
var _plants: Array[Plants.Grower] = []
var _bodies := false  # all there
var _paces: Array[Array] = []  # [which of SPEEDS, crouched, the manner]: those that are left
var _names: Array[String] = []  # over shops, those needed first at the end
var _sounds: Array[Array] = []  # [path, whether it goes on]
var _skins := false  # all there
var _buttons := false
var _warmth: Node3D  # null: not begun, or done
var _cold := RenderingServer.get_current_rendering_method() == "gl_compatibility" and DisplayServer.get_name() != "headless"


func setup(world: Node) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS
	var letters := LettersReady.new()
	add_child(letters)
	letters.setup.call_deferred(world)  # (when all who say something stand)
	get_viewport().size_changed.connect(set_process.bind(true))
	world.touch.visibility_changed.connect(set_process.bind(true))
	for i in Humanoid.Motion.SPEEDS.size():
		for low: bool in [false, true]:
			_paces.push_front([i, low, 0])
		for manner in Humanoid.Motion.MANNERS.size():
			if manner > 0 and i < Humanoid.Motion.ALIKE:
				_paces.push_front([i, false, manner])
	_models = models(world.region)
	for id in kinds(world.region):
		for what in ["engine_sound", "siren_sound"]:
			var path := String(Content.vehicles[id].get(what, ""))
			if path != "" and not _sounds.has([path, true]):
				_sounds.append([path, true])
	if world.city and world.city.get("lots"):
		for shop: Dictionary in world.city.lots.shops:
			if shop["name"] != "" and not _names.has(shop["name"]):
				_names.push_front(shop["name"])
	_plants = Plants.kinds().duplicate()
	var animals := Content.kinds("animals").values()
	var of_the_street := animals.filter(func(def: Dictionary) -> bool: return def["lives"].any(func(life: Dictionary) -> bool: return life["where"] == "street"))
	AnimalBody.order(of_the_street + animals)
	for path: String in GO_ON:
		_sounds.append([path, true])
	for file in ResourceLoader.list_directory(Audio.SOUND_ROOT + SOUNDS):
		if file.get_extension() == "wav":
			_sounds.append([SOUNDS + file, false])


## Whatever has a model in a region: those are what tools/make_shapes.gd works out ahead.
static func models(region: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in Content.weapons:
		out.append(Attachments.on(id, []).get("model", {}))
	out.append_array([Parachute.PACK, Salvage.TANK, Humanoid.BROOM])
	for find: Dictionary in Content.kinds("finds").values():
		if find.has("model"):
			out.append(find["model"])
	for item: Dictionary in Content.items.values():
		out.append(item.get("model", {}))
	for id in kinds(region):
		out.append(Content.vehicles[id].get("model", {}))
	if region.get("world", {}).has("railway"):
		for car: Dictionary in Content.kinds("trains").values():
			out.append(car["model"])
	return out


## Every kind of vehicle that can turn up: first those in the traffic, which come by first.
static func kinds(region: Dictionary) -> Array[String]:
	var traffic: Dictionary = region.get("traffic", {})
	var out: Array[String] = []
	for some: Array in [traffic.get("vehicles", [])] + traffic.get("variants", {}).values() + [Content.vehicles.keys()]:
		for id: String in some:
			var here := id.begins_with("base.") or id.begins_with(GameState.region_id + ".")
			if here and Content.vehicles.has(id) and not out.has(id):
				out.append(id)
	return out


## Is there something left that would be felt in the first minute out there: what a street is drawn with,
## a sound the page does not have? The dark after the title waits for it (core/menu.gd).
func is_at_work() -> bool:
	return is_processing() and (not _is_all_made() or (_cold and (_warmth == null or not _warmth.has_shown_a_street())))


func _process(_delta: float) -> void:
	var in_menu: bool = _world.systems["menu"].is_open()
	var unseen: bool = _world.city != null and _world.city.get("unseen") == true
	if _cold and in_menu:
		_warm_up(IN_THE_DARK if unseen else 1)
	if _warmth:
		_warmth.visible = in_menu
	if unseen and (_world.city.wanting() or _world.systems["population"].filling):
		return  # (the street first)
	var share := UNSEEN if unseen else Screen.between * 1e6 * (IN_MENU if in_menu else IN_PLAY)
	var began := Time.get_ticks_usec()
	var until := began + int(share)
	while unseen and not _sounds.is_empty() and Time.get_ticks_usec() < until:
		_have(_sounds.pop_front())  # (first: the longest take more than a picture of play each)
	_left = minf(_left + share, share)
	while _left > 0.0 and not _models.is_empty() and Time.get_ticks_usec() < until:
		if Content.make_ready(_models[0], until):
			_models.pop_front()
	_left -= Time.get_ticks_usec() - began
	var left := float(until - Time.get_ticks_usec()) if in_menu else Screen.between * 1e6 * ANIMALS_IN_PLAY
	_skins = AnimalBody.Shape.make_next(maxf(left, 0.0))
	_one_of_each(in_menu, until)
	while unseen and Time.get_ticks_usec() < until and not _is_all_made():
		_one_of_each(true, until)
	if not _cold and _is_all_made():
		set_process(false)


func _one_of_each(in_menu: bool, until: int) -> void:
	if in_menu:
		_world.systems["sea_life"].make_next()
		if _models.is_empty():
			_world.systems["parked"].make_next()
		if not _names.is_empty():
			CityShapes.letters_wide(_names.pop_back(), CityShapes.OVER_A_SHOP)
		if not _paces.is_empty():
			Humanoid.Motion.gait.callv(_paces.pop_back())
		elif not _bodies:
			_bodies = Humanoid.Body.make_next(until)
	if not _sounds.is_empty() and (in_menu or Screen.my_turn()):
		_have(_sounds.pop_front())
	if not _plants.is_empty() and (in_menu or Screen.my_turn()):
		Plants.mesh(_plants.pop_back().id, true)
	_buttons = _world.touch.all_made() or ((in_menu or Screen.my_turn()) and _world.touch.make_next())


## (But for what is only made under a menu: whatever of that is left when play begins is made when it is seen.)
func _is_all_made() -> bool:
	return _models.is_empty() and _sounds.is_empty() and _plants.is_empty() and _skins and _buttons


func _have(sound: Array) -> void:
	var stream := Audio.stream(sound[0], sound[1])
	if stream and OS.has_feature("web") and not AudioServer.is_stream_registered_as_sample(stream):
		AudioServer.register_stream_as_sample(stream)


func _warm_up(times: int) -> void:
	if _warmth == null:
		_warmth = ShaderWarmth.new()
		add_child(_warmth)
		_warmth.setup(_world)
	elif not _warmth.next(times):
		_warmth.queue_free()
		_warmth = null
		_cold = false
