extends Node3D
## Whoever sells at the workshop or the car dealer, and what they stand beside (see
## core/car_trade.gd, which knows what there is to sell).

const Humanoid := preload("res://core/humanoid.gd")
const HAILS := 4.0     # m: they speak up when you come this near
const FORGETS := 8.0
const LOOKS_EVERY := 0.2
const SEEN := 60.0     # m: further off nobody sees them breathe
const TALKS := 3.0     # s
## A tool chest on wheels, and a stand with a price list.
const FURNITURE := {
	&"garage": {"parts": [
		{"type": "rounded", "size": [0.95, 0.72, 0.5], "radius": 0.05, "color": "sign_red", "material": "lacquer", "offset": [0, 0.52, 0]},
		{"type": "rounded", "size": [0.98, 0.05, 0.53], "radius": 0.02, "color": "dark", "offset": [0, 0.9, 0]},
		{"type": "rounded", "size": [0.86, 0.03, 0.03], "radius": 0.012, "color": "chrome", "offset": [0, 0.74, -0.265]},
		{"type": "rounded", "size": [0.86, 0.03, 0.03], "radius": 0.012, "color": "chrome", "offset": [0, 0.56, -0.265]},
		{"type": "rounded", "size": [0.86, 0.03, 0.03], "radius": 0.012, "color": "chrome", "offset": [0, 0.36, -0.265]},
		{"type": "sphere", "size": [0.13, 0.13, 0.13], "color": "dark", "offset": [-0.38, 0.07, 0]},
		{"type": "sphere", "size": [0.13, 0.13, 0.13], "color": "dark", "offset": [0.38, 0.07, 0]}]},
	&"dealer": {"parts": [
		{"type": "cylinder", "size": [0.42, 0.05, 0.42], "color": "chrome", "offset": [0, 0.03, 0]},
		{"type": "cylinder", "size": [0.06, 1.0, 0.06], "color": "chrome", "offset": [0, 0.52, 0]},
		{"type": "rounded", "size": [0.62, 0.05, 0.44], "radius": 0.02, "color": "navy", "offset": [0, 1.06, 0], "rot": [-22, 0, 0]},
		{"type": "rounded", "size": [0.5, 0.012, 0.34], "radius": 0.005, "color": "white", "offset": [0, 1.093, -0.012], "rot": [-22, 0, 0]}]},
}

var trade: Node
var role: StringName
var _at := 0
var _greeted := false
var _look_in := 0.0
var _far := INF
var _talks := 0.0  # s more
var _who: Humanoid


func setup(p_trade: Node, p_role: StringName) -> void:
	trade = p_trade
	role = p_role
	name = String(role).to_pascal_case()
	add_to_group("interactable")
	var stand := Content.build_model(FURNITURE[role])
	stand.position = Vector3(1.1, 0, 0)
	add_child(stand)
	_who = Humanoid.new()
	_who.configure("teal_dark" if role == &"garage" else "white", "navy" if role == &"garage" else "dark", "skin_medium")
	if role == &"garage":
		_who.cap = "sign_red"
	add_child(_who)


func _process(delta: float) -> void:
	if _far < SEEN:
		_who.animate(0.0, delta)
	if _talks > 0.0:
		_talks -= delta
		if _talks <= 0.0:
			_who.set_pose("stand")
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOKS_EVERY
	var player: Node3D = trade.world.player
	var off := player.global_position - global_position
	_far = Vector2(off.x, off.z).length()
	if _far > FORGETS:
		_greeted = false
	elif _far < HAILS and not _greeted and player.vehicle == null and _serves():
		_greeted = true
		_at = 0
		_offer()


## Not with the police on your heels.
func _serves() -> bool:
	return trade.world.wanted.stars == 0


func can_interact(_player: Node) -> bool:
	return _serves()


func interact(_player: Node) -> void:
	var offers: Array[Dictionary] = trade.offers(role)
	if offers.is_empty():
		_offer()
	elif trade.buy(role, offers[_at % offers.size()]):
		_at = 0


func cycle() -> void:
	_at += 1
	_offer()


func _offer() -> void:
	var offers: Array[Dictionary] = trade.offers(role)
	_who.set_pose("talk")
	_talks = TALKS
	if offers.is_empty():
		GameState.say(Content.t(role), Content.t("garage_nothing" if trade.in_front(global_position) else "garage_bring"), _who)
	else:
		GameState.say(Content.t(role), offers[_at % offers.size()]["text"], _who)
