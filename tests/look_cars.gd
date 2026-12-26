extends RefCounted
## The cars as a player meets them (tests/look.gd): each from its corner in front and behind,
## near enough to see what a lamp and a wheel are made of, in at the window, and as they are
## further off, where they are made of less.

const PAINTS := {"base.hatchback": "red", "base.sedan": "silver", "base.suv": "wall_sand", "base.pickup": "navy", "base.coupe": "awning_blue", "base.muscle": "brick",
	"base.supercar": "orange"}
const CARS := ["base.hatchback", "base.sedan", "base.coupe", "base.muscle", "base.supercar", "base.suv", "base.pickup", "base.police_car", "bayport.taxi"]
const OTHERS := ["base.motorbike", "base.scooter", "base.van", "base.truck", "base.bus", "jakarta.angkot", "base.ambulance", "base.police_van", "base.fire_truck"]
const DRIVERS := [{"shirt": "white", "pants": "denim", "skin": "skin_tan"}, {"shirt": "red", "pants": "denim", "skin": "skin_dark"}, {"shirt": "wall_mint", "pants": "navy", "skin": "skin_light"}]

var _look: Node
var _main: Node
var _here: Vector3


func run(look: Node) -> void:
	_look = look
	_main = look._main
	_here = look.STUDIO + Vector3(0, 0, 400)
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	slab.mesh.size = Vector3(80, 0.2, 80)
	slab.material_override = Content.material("asphalt", "asphalt")
	_main.add_child(slab)
	slab.global_position = _here - Vector3(0, 0.1, 0)
	for i in CARS.size():
		await _one(CARS[i], i)
	for i in OTHERS.size():
		await _one(OTHERS[i], CARS.size() + i)
	await _all_of_them()
	slab.free()


func _one(id: String, which: int) -> void:
	var named := "car_" + id.get_slice(".", 1)
	var model := Content.build_model(Content.vehicles[id]["model"], PAINTS.get(id, ""))
	_main.add_child(model)
	model.global_position = _here
	model.sit(0, DRIVERS[which % DRIVERS.size()], 1.0)
	if "plate" in model:
		model.plate = load("res://core/plates.gd").of("look:" + id)
	var box: AABB = model.get_meta("aabb")
	var nose := box.position.z
	var tail := box.end.z
	var high := box.end.y
	var by := maxf((tail - nose) / 4.6, high / 1.9)
	await _look._shot(named, _here + Vector3(-3.3 * by, high + 0.25 * by, nose - 2.7 * by), _here + Vector3(0, high * 0.36, -0.1), 42)
	await _look._shot(named + "_behind", _here + Vector3(3.2 * by, high + 0.35 * by, tail + 2.6 * by), _here + Vector3(0, high * 0.38, 0.1), 42)
	if which in [1, 3, 4, 5, 9, 10]:
		await _look._shot(named + "_side", _here + Vector3(-6.6, 1.1, 0), _here + Vector3(0, high * 0.42, 0), 40)
	if which in [1, 5, 11]:
		await _look._shot(named + "_lamp", _here + Vector3(-1.7, high * 0.75, nose - 1.0), _here + Vector3(-0.55, high * 0.38, nose + 0.4), 45)
		var wheel: Vector3 = model.wheels[0]["center"]
		await _look._shot(named + "_wheel", _here + Vector3(-2.3, 0.8, wheel.z - 0.7), _here + wheel, 40)
		await _look._shot(named + "_window", _here + Vector3(-1.9, high * 0.98, -0.7), _here + Vector3(-0.3, high * 0.66, 0.2), 50)
	model.free()


## The nearest close by, the others further and further off, a driver in every second one.
func _all_of_them() -> void:
	var there: Array[Node3D] = []
	for i in 14:
		var id: String = CARS[(i * 4 + 1) % CARS.size()]
		var paints: Array = Content.vehicles[id].get("paints", [""])
		var model := Content.build_model(Content.vehicles[id]["model"], String(paints[i % paints.size()]))
		_main.add_child(model)
		model.global_position = _here + Vector3(-1.9 if i % 2 else 1.9, 0, -(i / 2) * 6.4 + 14.0)
		model.rotation.y = PI if i % 2 else 0.0
		if i % 2 == 0:
			model.sit(0, DRIVERS[i % DRIVERS.size()], 1.0)
		there.append(model)
	await _look._shot("cars_in_a_street", _here + Vector3(-4.6, 1.7, 19.5), _here + Vector3(0.6, 0.6, 4.0), 60)
	for model in there:
		model.free()
