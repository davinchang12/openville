extends Node
## Gets things ready before they are needed: what takes longer to make than a picture has is
## seen as a stumble when it is made at the moment it first comes into sight.
##
## - The shape of every kind of vehicle there is here (core/recipe.gd): a little in every
##   frame until all are done, more of it while a menu is open. What is needed before its
##   turn is finished on the spot, as ever.
## - Its look (core/shader_warmth.gd), where the graphics card is given its programs one by
##   one as they are first drawn with (the Compatibility renderer): only while a menu is
##   open, since nothing can be done about how long one takes.

const ShaderWarmth := preload("res://core/shader_warmth.gd")

## What a frame gives to it (µs): in play, and under a menu.
const IN_PLAY := 1500
const IN_MENU := 8000

var _world: Node
var _models: Array[Dictionary] = []
var _warmth: Node3D  # null: not begun, or done
var _cold := RenderingServer.get_current_rendering_method() == "gl_compatibility" and DisplayServer.get_name() != "headless"


func setup(world: Node) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in _kinds():
		_models.append(Content.vehicles[id].get("model", {}))


## Every kind of vehicle that can turn up: first those in the traffic, which come by first.
func _kinds() -> Array[String]:
	var traffic: Dictionary = _world.region.get("traffic", {})
	var out: Array[String] = []
	for some: Array in [traffic.get("vehicles", [])] + traffic.get("variants", {}).values() + [Content.vehicles.keys()]:
		for id: String in some:
			var here := id.begins_with("base.") or id.begins_with(GameState.region_id + ".")
			if here and Content.vehicles.has(id) and not out.has(id):
				out.append(id)
	return out


func _process(_delta: float) -> void:
	var in_menu: bool = _world.systems["menu"].is_open()
	if _cold and in_menu:
		_warm_up()
	if _warmth:
		_warmth.visible = in_menu
	var until := Time.get_ticks_usec() + (IN_MENU if in_menu else IN_PLAY)
	while not _models.is_empty() and Content.make_ready(_models[0], until):
		_models.pop_front()
		if Time.get_ticks_usec() >= until:
			break
	if _models.is_empty() and not _cold:
		set_process(false)


func _warm_up() -> void:
	if _warmth == null:
		_warmth = ShaderWarmth.new()
		add_child(_warmth)
		_warmth.setup(_world)
	elif not _warmth.next():
		_warmth.queue_free()
		_warmth = null
		_cold = false
