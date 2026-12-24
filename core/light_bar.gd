extends Node3D
## The lamps of a light bar, flashed in turn over the ones its model has. Where they are comes
## with the vehicle's definition: "light_bar": [height, z], a patrol car's unless it says
## otherwise, or "flashers": the two places themselves, on an ambulance or a fire truck, which
## flash red and red.

const PER_SECOND := 4.0

static var _lamp: SphereMesh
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
	var places: Array = def.get("flashers", [[-0.28, bar[0], bar[1]], [0.28, bar[0], bar[1]]])
	if _lamp == null:
		_lamp = SphereMesh.new()
		_lamp.radius = 0.5
		_lamp.height = 1.0
		_lamp.radial_segments = 12
		_lamp.rings = 6
		for color in [Color(1.0, 0.15, 0.1), Color(0.2, 0.4, 1.0)]:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = color
			_colors.append(mat)
	for k in 2:
		var flash := MeshInstance3D.new()
		flash.mesh = _lamp
		flash.scale = Vector3(0.52, 0.17, 0.29)
		flash.material_override = _colors[0 if def.has("service") else k]
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.position = Content.vec3(places[k])
		flash.visible = k == 0
		add_child(flash)


func _process(delta: float) -> void:
	if not on:
		return
	_time += delta
	var lit := int(_time * PER_SECOND) % 2
	for k in 2:
		get_child(k).visible = k == lit
