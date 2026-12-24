extends Node3D
## The lamps of a police vehicle's light bar, flashed in turn over the ones its model has.
## Where the bar is comes with the vehicle's definition: "light_bar": [height, z], a car's
## unless it says otherwise.

const PER_SECOND := 4.0

static var _lamp: BoxMesh
static var _colors: Array[StandardMaterial3D] = []

var on := false:
	set(value):
		on = value
		visible = value
var _time := 0.0


func setup(def: Dictionary) -> void:
	name = "LightBar"
	visible = false
	var bar: Array = def.get("light_bar", [1.6, 0.15])
	if _lamp == null:
		_lamp = BoxMesh.new()
		_lamp.size = Vector3(0.52, 0.16, 0.28)
		for color in [Color(1.0, 0.15, 0.1), Color(0.2, 0.4, 1.0)]:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = color
			_colors.append(mat)
	for k in 2:
		var flash := MeshInstance3D.new()
		flash.mesh = _lamp
		flash.material_override = _colors[k]
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.position = Vector3(-0.28 if k == 0 else 0.28, bar[0], bar[1])
		flash.visible = k == 0
		add_child(flash)


func _process(delta: float) -> void:
	if not on:
		return
	_time += delta
	var lit := int(_time * PER_SECOND) % 2
	for k in 2:
		get_child(k).visible = k == lit
