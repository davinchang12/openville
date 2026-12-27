extends RefCounted
## Some who stand together and talk (bodies, core/humanoid.gd, in the pose "talk"): one has the word
## and moves their hands to it, the others look at them, and now and then one nods or tilts the head.
## After a moment the word goes to somebody else. Whoever comes joins, and whoever goes leaves.

## How long somebody has the word (s), the silence after it, and how long until one of those who listen
## shows that they do.
const WORD := Vector2(2.0, 5.5)
const SILENCE := Vector2(0.2, 0.9)
const SIGN := Vector2(1.6, 4.5)

## (Whoever leaves the tree has left: Humanoid._exit_tree.)
var who: Array[Node3D] = []
## Which of them speaks (-1: nobody just now).
var says := -1
var _left := 0.5
var _sign_in := 1.0
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	_dice.seed = randi()


func join(body: Node3D) -> void:
	if not who.has(body):
		who.append(body)


func leave(body: Node3D) -> void:
	var at := who.find(body)
	if at < 0:
		return
	who.remove_at(at)
	if at == says:
		says = -1
		_left = minf(_left, 0.5)
	elif at < says:
		says -= 1


## Asked by each of them in every step they take: the first keeps the time for all.
func go_on(body: Node3D, delta: float) -> void:
	if who.size() < 2 or body != who[0]:
		return
	_left -= delta
	_sign_in -= delta
	if _left <= 0.0:
		if _hear_another():
			says = -1
			_left = SILENCE.y
		else:
			_give_the_word()
	elif _sign_in <= 0.0:
		_sign_in = _dice.randf_range(SIGN.x, SIGN.y)
		var hears := who[_dice.randi() % who.size()]
		if says >= 0 and hears != who[says]:
			hears.hear()


## Somebody has them listen, or one of them has something to say that is not of this talk (a line of the
## story): that goes first.
func _hear_another() -> bool:
	for one in who:
		if one.speaking() or (one.watches() != null and not who.has(one.watches())):
			return true
	return false


## Mostly to somebody else.
func _give_the_word() -> void:
	var next := _dice.randi() % who.size()
	if next == says and _dice.randf() < 0.8:
		next = (next + 1) % who.size()
	says = next
	var seconds := _dice.randf_range(WORD.x, WORD.y)
	_left = seconds + _dice.randf_range(SILENCE.x, SILENCE.y)
	_sign_in = _dice.randf_range(SIGN.x, SIGN.y)
	var speaker := who[says]
	speaker.speak(seconds, who[(says + 1 + _dice.randi() % (who.size() - 1)) % who.size()])
	for one in who:
		if one != speaker:
			one.watch(speaker, seconds + 1.0)
