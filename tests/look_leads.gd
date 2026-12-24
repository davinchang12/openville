extends RefCounted
## The pictures of the two people one can be (tests/look.gd, part 4): the two of them close
## by, her at what her day has her at, the way over the city from him to her, the name as you
## come down, the two together, and the phone's page. On a laptop's screen in the high tier,
## and on a phone held upright and lying down in the low one.

const Clothes := preload("res://core/clothes.gd")
const JUN := "bayport.jun"
const DITA := "bayport.dita"

var _look: Node
var _main: Node
var _leads: Node
var _player: CharacterBody3D


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if not _main.systems.has("leads") or (look._only != "" and not look._only.begins_with("lead")):
		return
	_leads = _main.systems["leads"]
	_player = _main.player
	_main.systems["missions"].restore({})
	_main.wanted.clear()
	_look._sky_now("clear", 0.0)
	await _studio()
	await _her_day()
	_main.hud.visible = true
	_player.visible = true
	var screens := {"wide": Vector2i(1280, 720)} if Materials.high_quality else {"upright": Vector2i(390, 844), "lying": Vector2i(844, 390)}
	for on: String in screens:
		_look.get_tree().root.size = screens[on]
		_main.touch.visible = on != "wide"
		await _over_the_city(on)
		await _together(on)
		await _phone(on)
	_look.get_tree().root.size = Vector2i(1280, 720)
	_main.touch.visible = false
	_main.hud.visible = false
	_leads.be(JUN)


func _studio() -> void:
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(40, 0.2, 40)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	var middle: Vector3 = _look.STUDIO + Vector3(0, 60, -200)
	floor_mesh.global_position = middle - Vector3(0, 0.1, 0)
	var made: Array[Node3D] = []
	for one: Array in [[DITA, -1.5, 0.35, "stand"], [JUN, -0.5, -0.3, "stand"], [DITA, 0.6, PI + 0.4, "stand"], [DITA, 1.7, 0.5, "box"]]:
		var body: Node3D = _leads.body_for(one[0]) if one[0] != GameState.who else null
		if body == null:
			_leads.be(DITA)
			body = _leads.body_for(one[0])
			_leads.be(JUN)
		body.process_mode = Node.PROCESS_MODE_DISABLED
		_main.add_child(body)
		body.global_position = middle + Vector3(one[1], 0, 0)
		body.rotation.y = one[2]
		body._body.set_pose(one[3])
		body._body.settle()
		made.append(body)
	await _look._shot("lead_studio", middle + Vector3(0.1, 1.5, -4.6), middle + Vector3(0.1, 0.95, 0), 42)
	await _look._shot("lead_faces", middle + Vector3(-0.9, 1.62, -1.75), middle + Vector3(-1.0, 1.5, 0), 40)
	for body in made:
		body.queue_free()
	floor_mesh.queue_free()


## At the gym, on the quay and on the beach, as you would come upon her.
func _her_day() -> void:
	for one: Array in [["lead_gym", 15.3, Vector3(1.6, 1.7, -3.4)], ["lead_quay", 8.0, Vector3(1.6, 1.7, -3.4)], ["lead_beach", 18.0, Vector3(1.6, 1.7, -3.4)], ["lead_records", 21.8, Vector3(3.2, 1.7, -1.4)]]:
		if _look._only != "" and not String(one[0]).begins_with(_look._only):
			continue
		_main.day_night.set_time(one[1])
		var at: Transform3D = _leads.whereabouts(DITA)["at"]
		_player.global_position = at.origin + Vector3(30, 0, 30)
		_main.terrain.build_near_now(at.origin)
		_leads._at.clear()
		_look._camera.make_current()
		_look._camera.global_position = at.origin + Vector3(0, 300, 0)
		_look._camera.look_at(at.origin + Vector3(0, 400, 1))
		_look._settle(at.origin)
		await _look._till(func() -> bool: return _leads.body_of(DITA) != null and _leads.body_of(DITA).global_position.distance_to(at.origin) < 3.0, 8.0)
		await _look._shot(one[0], at.origin + at.basis * (one[2] as Vector3), at.origin + Vector3(0, 1.0, 0), 55)


## From a street of his to the gym she is at.
func _over_the_city(on: String) -> void:
	_leads.be(JUN)
	_main.day_night.set_time(15.3)
	_player.global_position = Vector3(2.5, 0.1, 40)
	_player.set_facing(0.0)
	_main.wanted.clear()
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.pitch = -0.28
	_main.camera_rig.snap_to_target()
	await _look._screen("lead_%s_before" % on)
	if not _leads.switch():
		print("LOOK no flight: ", _leads.why_not(DITA))
		return
	var flight: Node = _leads.flight
	for one: Array in [["up", 0.45], ["over", flight.UP + flight._over * 0.4], ["down", flight.UP + flight._over + flight.DOWN * 0.45]]:
		while flight.on and flight._time < one[1]:
			await _look.get_tree().process_frame
		await _now("lead_%s_%s" % [on, one[0]])
	while flight.on:
		await _look.get_tree().process_frame
	print("LOOK the way over took %.1f s, waited %.1f s" % [flight.took, flight._waited])
	await _look._wait(50)
	await _now("lead_%s_there" % on)


func _together(on: String) -> void:
	_leads.be(JUN)
	_main.day_night.set_time(12.5)
	_player.global_position = Vector3(2.5, 0.1, 40)
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.snap_to_target()
	await _look._wait(10)
	var company: Node = _main.systems["company"]
	company._bring_lead(DITA)
	if company.friend:
		company.friend.place(Transform3D(Basis(Vector3.UP, 0.4), _player.global_position + Vector3(1.3, 0, 1.0)))
	await _look._screen("lead_%s_together" % on)
	_leads.switch()
	await _look._wait(60)
	await _look._screen("lead_%s_changed" % on)


func _phone(on: String) -> void:
	_main.phone.toggle()
	_main.phone._open_app("people")
	await _look._screen("lead_%s_phone" % on)
	_main.phone.toggle()
	_main.systems["company"].restore({})


## What is on the screen at this moment.
func _now(shot_name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	_look._print_cost(shot_name)
	_look.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_look._out, shot_name])
	RenderingServer.render_loop_enabled = false
