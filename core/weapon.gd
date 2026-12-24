extends RefCounted
## One weapon in someone's hands, yours or anyone's: what is in its magazine, how soon it
## can fire again and how far its shots stray just now. What kind of weapon it is, is data
## (content/base/weapons/*.json): this knows no weapon by name.

const Attachments := preload("res://core/attachments.gd")

## The magazine's place in a save, and what a weapon is called there.
var id := ""
## What is fitted to it (content/base/attachments): `def` is with all of it on.
var fitted: Array[String] = []
var def: Dictionary = {}
var loaded := 0
## Seconds left of a reload (0: not reloading).
var reloading := 0.0
## How far this burst has already pushed the shots apart (degrees).
var bloom := 0.0
var _bloom_then := 0.0
var _cool := 0.0
var _since := INF  # s, the last shot

## The spread of a burst goes back to nothing at this rate (degrees a second), once the
## trigger has been left alone for this long (s).
const SETTLES := 7.0
const SETTLES_AFTER := 0.16


func _init(p_id: String, p_loaded := -1, p_fitted: Array = []) -> void:
	id = p_id
	fitted = Attachments.fitting(p_fitted, id)
	def = Attachments.on(id, fitted)
	loaded = magazine() if p_loaded < 0 else mini(p_loaded, magazine())


## With these on it from now on. What no longer goes in the magazine is given back.
func fit(p_fitted: Array) -> int:
	fitted = Attachments.fitting(p_fitted, id)
	def = Attachments.on(id, fitted)
	var over := maxi(0, loaded - magazine()) if is_gun() else 0
	loaded -= over
	return over


func magazine() -> int:
	return int(def.get("magazine", 0))


## "melee", "pistol", "smg", "shotgun", "rifle", "sniper", "launcher" or "thrown".
func kind() -> String:
	return String(def.get("class", ""))


func is_gun() -> bool:
	return magazine() > 0


## Which rounds it takes, as they are counted in your pockets.
func ammo() -> String:
	return String(def.get("ammo", ""))


## A step of time. True: a reload is done, and whoever holds it fills the magazine.
func tick(delta: float) -> bool:
	_cool = maxf(0.0, _cool - delta)
	_since += delta
	if _since > SETTLES_AFTER:
		bloom = maxf(0.0, bloom - SETTLES * delta)
	if reloading <= 0.0:
		return false
	reloading -= delta
	if reloading > 0.0:
		return false
	reloading = 0.0
	return true


func ready() -> bool:
	return _cool <= 0.0 and reloading <= 0.0


## One shot out of the magazine. False: it does not fire just now, or is empty.
func fire() -> bool:
	if not ready() or loaded <= 0:
		return false
	loaded -= 1
	_since = 0.0
	rest()
	_bloom_then = bloom
	bloom = minf(bloom + float(def.get("bloom", 0.0)), float(def.get("bloom_most", 4.0)))
	return true


## Not again until its rate allows it (a blow, a throw).
func rest() -> void:
	_cool = 1.0 / float(def.get("rate", 2.0))


func reload() -> bool:
	if reloading > 0.0 or not is_gun() or loaded >= magazine():
		return false
	reloading = float(def.get("reload", 1.5))
	return true


## Fills the magazine out of `spare` rounds; how many of them it took.
func fill(spare: int) -> int:
	var took := clampi(spare, 0, magazine() - loaded)
	loaded += took
	return took


## How far a shot may stray from where it is aimed (radians, half the cone): between its
## two figures for a steady aim and for one on the run or from the hip, and the burst's.
## A shot goes by what the ones before it did, not by what it does itself.
func spread(steady: float) -> float:
	return _apart(steady, _bloom_then if _since == 0.0 else bloom)


## The same of someone who is not you: they do not hold it that still, and their own shot
## goes as wide as its kick.
func spread_of_theirs(steady: float) -> float:
	return _apart(steady, bloom)


func _apart(steady: float, wide: float) -> float:
	var ends: Array = def.get("spread", [0.0, 0.0])
	return deg_to_rad(lerpf(float(ends[1]), float(ends[0]), clampf(steady, 0.0, 1.0)) + wide)


# --- What a shot does --------------------------------------------------------------------

## A direction within `angle` (radians) of `aim`, more often near the middle than a fair
## throw at a disc would be.
static func within_cone(aim: Vector3, angle: float, dice: RandomNumberGenerator) -> Vector3:
	if angle <= 0.0:
		return aim
	var aside := aim.cross(Vector3.UP if absf(aim.y) < 0.9 else Vector3.RIGHT).normalized()
	return aim.rotated(aside, angle * dice.randf()).rotated(aim, dice.randf() * TAU)


## Damage of one bullet or pellet: whole up to the first of the weapon's two ranges, down
## to `far_share` of it at the second and beyond, times what the part hit counts for.
static func damage(p_def: Dictionary, metres: float, part: StringName) -> float:
	var ends: Array = p_def.get("range", [20.0, 60.0])
	var share := lerpf(1.0, float(p_def.get("far_share", 0.5)), clampf(inverse_lerp(float(ends[0]), float(ends[1]), metres), 0.0, 1.0))
	return float(p_def.get("damage", 0.0)) * share * float(p_def.get("parts", {}).get(String(part), 1.0))
