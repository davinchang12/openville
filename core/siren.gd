extends Node3D
## A siren and the blue lights that go with it, on a vehicle you drive. Who has one on is in
## the group "siren": drivers make room for them (core/traffic_car.gd).

const FLASHES := 4.0  # a second

var on := false
var _sound: AudioStreamPlayer3D
var _lamps: Array[MeshInstance3D] = []
var _time := 0.0
var _where := Vector3(0.28, 1.6, 0.15)


## "light_bar" in the definition: where the right-hand lamp of the bar is.
func setup(def: Dictionary) -> void:
	_sound = Audio.loop_player(String(def["siren_sound"]), -2.0, 90.0)
	add_child(_sound)
	if def.has("light_bar"):
		_where = Content.vec3(def["light_bar"])


func _ready() -> void:
	set_process(on)


func siren_on() -> bool:
	return on


func switch(value: bool) -> void:
	if value == on:
		return
	on = value
	if on:
		add_to_group("siren")
		if _lamps.is_empty():
			_light_bar()
		_sound.play()
	else:
		remove_from_group("siren")
		_sound.stop()
		for lamp in _lamps:
			lamp.visible = false
	set_process(on)


func _light_bar() -> void:
	for side in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		var glow := SphereMesh.new()
		glow.radius = 0.5
		glow.height = 1.0
		glow.radial_segments = 12
		glow.rings = 6
		lamp.mesh = glow
		lamp.scale = Vector3(0.52, 0.17, 0.29)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.15, 0.1) if side < 0.0 else Color(0.2, 0.4, 1.0)
		lamp.material_override = mat
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.position = _where * Vector3(side, 1, 1)
		add_child(lamp)
		_lamps.append(lamp)


func _process(delta: float) -> void:
	_time += delta
	var lit := int(_time * FLASHES) % 2
	for k in 2:
		_lamps[k].visible = k == lit
