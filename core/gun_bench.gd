extends Node3D
## The bench at the end of the gun store's counter, where things are fitted to what you
## carry (core/attachments.gd). The weapon in your hand lies on it with the thing in
## question on it: what you see is what you get. Q for the next, E fits it. What you have
## paid for once is yours, on any weapon it fits, on and off as you like.

const Attachments := preload("res://core/attachments.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const Weapon := preload("res://core/weapon.gd")

const LOOK_EVERY := 0.2
const NEAR := 2.0
## The weapon lies on its side, its muzzle to the left of whoever stands before it.
const LIES := Vector3(0.0, 0.06, 0.0)
const MAT := {"parts": [
	{"type": "rounded", "size": [0.62, 0.012, 0.42], "radius": 0.005, "offset": [0, 0.006, 0], "color": "dark", "material": "cloth"},
	{"type": "rounded", "size": [0.16, 0.05, 0.09], "radius": 0.012, "offset": [0.2, 0.03, 0.15], "color": "gunmetal", "material": "metal"},
	{"type": "cylinder", "size": [0.012, 0.15, 0.012], "offset": [-0.2, 0.02, 0.16], "rot": [90, 60, 0], "color": "mustard", "material": "plastic"},
	{"type": "cylinder", "size": [0.007, 0.1, 0.007], "offset": [-0.1, 0.02, 0.19], "rot": [90, 60, 0], "color": "chrome", "material": "metal"}]}

var store: Node
var gunplay: Node
var at := 0
var _shown: Node3D
var _shown_key := ""
var _greeted := false
var _wait := 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_child(store._seen_near(Content.build_model(MAT)))


func can_interact(player: Node) -> bool:
	return store.open() and player.gunplay != null and player.gunplay.usable() and which() >= 0


func has_tag(tag: String) -> bool:
	return tag == "vendor"


## The weapon it is about: the one in your hand if anything fits it, else the first of what
## you carry that something does. -1: none.
func which() -> int:
	if gunplay.held >= 0 and not options(gunplay.weapon().id).is_empty():
		return gunplay.held
	for i: int in gunplay.carried.size():
		if not options(gunplay.carried[i].id).is_empty():
			return i
	return -1


static func options(weapon: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in Attachments.all():
		if Attachments.fits(id, weapon):
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool: return Attachments.all()[a]["price"] < Attachments.all()[b]["price"])
	return out


func current() -> String:
	var on := which()
	if on < 0:
		return ""
	var all := options(gunplay.carried[on].id)
	return all[at % all.size()]


func price(id: String) -> int:
	return 0 if gunplay.kit.has(id) else int(Attachments.all()[id]["price"])


func cycle() -> void:
	at += 1
	offer()


func offer() -> void:
	_lay_out()
	var id := current()
	if id == "":
		return
	var one: Weapon = gunplay.carried[which()]
	var what := Content.display_name(Attachments.all()[id])
	var whose := Content.display_name(one.def)
	var line := Content.t("bench_off", [what, whose]) if one.fitted.has(id) else \
		Content.t("bench_yours", [what, whose]) if gunplay.kit.has(id) else Content.t("bench_offer", [what, whose, GameState.format_money(price(id))])
	GameState.say(Content.t("store_clerk"), line)


func interact(_player: Node) -> void:
	var id := current()
	if id == "":
		return
	if not gunplay.kit.has(id):
		if not GameState.try_spend(price(id)):
			GameState.say(Content.t("store_clerk"), Content.t("vendor_short"))
			return
		gunplay.kit.append(id)
	gunplay.fit(which(), id)
	Audio.play_at("sounds/gun_reload.wav", global_position, -8.0, 1.2)
	offer()


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	var player: Node3D = gunplay.player
	var far := player.global_position.distance_to(global_position)
	if far > 12.0:
		_greeted = false
		return
	_lay_out()
	if player.focus == self and far < NEAR and not _greeted:
		_greeted = true
		offer()
	elif player.focus != self:
		_greeted = false


## The weapon, with what is fitted to it and the thing in question on it as well.
func _lay_out() -> void:
	var on := which() if store.open() else -1
	var fitted: Array[String] = []
	var id := ""
	if on >= 0:
		id = gunplay.carried[on].id
		fitted = Attachments.fitting(gunplay.carried[on].fitted + [current()], id)
	var key := id + "+".join(fitted)
	if key == _shown_key:
		return
	_shown_key = key
	if _shown:
		_shown.free()
		_shown = null
	if id == "":
		return
	_shown = store._seen_near(WeaponInHand.model_of(id, fitted))
	_shown.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5), LIES)
	add_child(_shown)
