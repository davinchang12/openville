extends RefCounted
## Money that means something: tills and a van to be robbed, shops to be bought that pay by
## the week, a small market, and the bank they all end up in.

const Places := preload("res://core/places.gd")

var _t: Node
var _main: Node


func run(t: Node) -> void:
	_t = t
	_main = await t.world()
	_main.weather.forced = "clear"
	for one: Node in _main.npc_root.get_children():
		one.process_mode = Node.PROCESS_MODE_DISABLED
	_main.day_night.set_time(12.0)
	_main.update_shops()
	await _moment()
	await _tills()
	await _van()
	await _places_of_your_own()
	_market()
	await _the_bank()

## A moment for whatever goes by the frame and whatever goes by the step. (On a slow machine
## there are several steps in a frame.)
func _moment() -> void:
	for k in 2:
		await _t.get_tree().process_frame
		await _t.frames(1)


# --- Hold-ups ---------------------------------------------------------------------------

## A day on which this shop's clerk takes it that way.
func _day_when(shop: String, nature: String) -> void:
	for day in range(_main.day_night.day + 3, _main.day_night.day + 90):
		_main.day_night.day = day
		if _main.systems["robbery"].nature_of(shop) == nature:
			return


## At the counter of a shop, looking at whoever is behind it.
func _at_the_counter(c: Dictionary) -> void:
	_main.player.global_position = Places.find(_main, {"counter": c["shop"]}).origin + Vector3.UP * 0.1
	var to: Vector3 = c["counter"] - _main.player.global_position
	_main.player.set_facing(atan2(-to.x, -to.z))
	_main.player.velocity = Vector3.ZERO
	await _moment()


func _clerk_back(shop: String) -> void:
	_main._clerks[shop].queue_free()
	_main._clerks.erase(shop)
	_main.wanted.clear()
	await _t.frames(1)
	_main.update_shops()
	await _moment()
	_main._clerks[shop]._path.clear()


func _tills() -> void:
	var robbery: Node = _main.systems["robbery"]
	var c: Dictionary = _main.shop_counters[0]
	var shop: String = c["shop"]
	_t.check(_main._clerks.has(shop), "somebody serves at %s" % shop)
	_day_when(shop, "gives")
	await _clerk_back(shop)
	await _at_the_counter(c)
	var holds: int = robbery.in_till(shop)
	var before := GameState.money
	_t.check(robbery.counter().get("shop", "") == shop, "at the counter you face the till")
	_t.check(robbery.begin(), "a punch at a counter is a hold-up")
	await _t.frames(180)
	var half := GameState.money - before
	_t.check(_main._clerks[shop]._body.pose == "hands_up", "hands go up (%s)" % _main._clerks[shop]._body.pose)
	_t.check(half > 0 and half < holds and robbery.share() > 0.3, "the till empties a little at a time (%d of %d after 3 s)" % [half, holds])
	await _t.frames(200)
	_t.check(GameState.money - before == holds and robbery.now.is_empty(), "until it is empty (%d of %d)" % [GameState.money - before, holds])
	_t.check(robbery.in_till(shop) == 0, "and there is nothing in it tomorrow")
	var till: Node3D = _main._find_by_key("shop:" + shop)
	_t.check(till.barred and not till.can_interact(_main.player), "they do not serve that shirt")
	var wore := GameState.outfit
	GameState.outfit = "another"
	robbery._bar_the_shirt()
	_t.check(not till.barred, "and do serve another one")
	GameState.outfit = wore
	var kept: Dictionary = JSON.parse_string(JSON.stringify(robbery.save()))
	robbery.restore({})
	_t.check(not till.barred, "nobody remembers what never was")
	robbery.restore(kept)
	_t.check(till.barred and robbery.in_till(shop) == 0, "after loading they still know you")
	_main.day_night.day += 4
	robbery._bar_the_shirt()
	_t.check(not till.barred and robbery.in_till(shop) > 0, "in a few days it is forgotten and the till is full")

	_day_when(shop, "rings")
	await _clerk_back(shop)
	await _at_the_counter(c)
	robbery.begin()
	await _t.frames(60)
	_t.check(_main.wanted.stars == 0, "the button under the counter is not pressed at once")
	await _t.frames(100)
	_t.check(_main.wanted.stars > 0, "but it is pressed (%d stars)" % _main.wanted.stars)
	robbery._over()

	_day_when(shop, "hits")
	await _clerk_back(shop)
	await _at_the_counter(c)
	GameState.health = 100.0
	robbery.begin()
	for k in 60 * 12:
		await _t.frames(1)
		if robbery._gun:
			robbery._gun.dice.seed = 5 + k
		if GameState.health < 100.0:
			break
	var clerk: Node3D = _main._clerks[shop]
	_t.check(GameState.health < 100.0 and robbery.now.is_empty() and robbery._gun != null, "one of them keeps a revolver under the counter, and uses it (health %.0f)" % GameState.health)
	_t.check(not robbery.begin(), "which is no time to ask for the till again")
	GameState.health = 100.0
	var till_at: Vector3 = _main.player.global_position
	await _t.frames(1)
	_main.player.global_position = till_at + Vector3(0, 0, robbery.LETS_GO + 8.0)
	await _moment()
	_t.check(robbery._gun == null and not String(clerk._body.pose).begins_with("aim_"), "until you are gone")
	await _clerk_back(shop)
	await _at_the_counter(c)
	robbery.past.clear()
	GameState.health = 100.0
	robbery.begin()
	for k in 200:
		await _t.frames(1)
		if robbery._gun:
			break
	clerk = _main._clerks[shop]
	clerk.take_hit(1000.0, _main.player)
	await _moment()
	_t.check(robbery._gun == null and clerk.state == "down", "or they are down")
	_main.wanted.clear()
	GameState.health = 100.0

	_day_when(shop, "gives")
	await _clerk_back(shop)
	await _at_the_counter(c)
	before = GameState.money
	robbery.begin()
	await _t.frames(100)
	_main.player.global_position += Vector3(0, 0, 6)
	await _moment()
	var got := GameState.money - before
	_t.check(robbery.now.is_empty() and got > 0 and got < 180, "walk out and you keep what you have (%d)" % got)
	_main.wanted.clear()


func _van() -> void:
	var rounds: Node = _main.systems["cash_van"]
	_t.check(rounds.shop_now() == "", "nobody has told you about the van on your first day")
	_main.systems["missions"].done["bayport.first_of_the_month"] = "gold"
	_main.day_night.set_time(11.0)
	var shop: String = rounds.shop_now()
	_t.check(shop != "", "then it goes from shop to shop (%s at 11)" % shop)
	_main.player.global_position = Places.find(_main, {"shop": shop}).origin + Vector3.UP * 0.2
	for k in 90:
		await _t.frames(1)
		if is_instance_valid(rounds.van):
			break
	if not is_instance_valid(rounds.van):
		_t.check(false, "it stands outside")
		return
	_t.check(rounds.guard.global_position.distance_to(rounds.van.global_position) < 6.0, "with its guard at the back")
	await _t.frames(20)
	_main.player.global_position = rounds._doors.global_position + rounds.van.global_basis.z * 0.9 + Vector3.UP * 0.1
	_main.player.velocity = Vector3.ZERO
	rounds.guard.take_hit(1000.0, _main.player)
	await _moment()
	var before := GameState.money
	_t.check(rounds._doors.can_interact(_main.player), "its doors can be forced")
	rounds._doors.interact(_main.player)
	await _t.frames(60)
	_t.check(rounds.share() > 0.05 and GameState.money == before, "which takes a while")
	_main.wanted.clear()
	rounds.at_it = rounds.SECONDS - 0.05
	await _t.frames(10)
	var got := GameState.money - before
	_t.check(got >= rounds.HOLDS.x and got <= rounds.HOLDS.y and _main.wanted.stars >= 2, "and is well paid, and heard of (%d, %d stars)" % [got, _main.wanted.stars])
	_t.check(rounds.shop_now() == "", "there is no second one that day")
	rounds.restore(JSON.parse_string(JSON.stringify(rounds.save())))
	_t.check(rounds.shop_now() == "" and not is_instance_valid(rounds.van), "nor after loading")
	_main.wanted.clear()
	await _moment()


# --- Property ---------------------------------------------------------------------------

func _places_of_your_own() -> void:
	var mine: Node = _main.systems["businesses"]
	var all: Array = mine.all()
	_t.check(all.size() >= 5 and all.all(func(def: Dictionary) -> bool: return mine.where(def["id"]) != Vector3.INF), "at least five places in the city are for sale (%d)" % all.size())
	var def: Dictionary = all[0]
	var id: String = def["id"]
	GameState.money = int(def["price"]) - 1
	mine.offer(id)
	_t.check(not _main.systems["missions"].card.asking() and not mine.buy(id), "not without the money")
	GameState.money = int(def["price"]) + 5
	mine.offer(id)
	_t.check(_main.systems["missions"].card.asking(), "with it, the board asks")
	_main.systems["missions"].card.pick(0)
	await _moment()
	_t.check(mine.owned.has(id) and GameState.money == 5 and not mine._boards[id].visible, "bought, the board is gone")
	_t.check(_main.systems["missions"].facts.get("own_" + id.get_slice(".", 1), false), "and there may be work only its owner is asked for")
	var day: int = _main.day_night.day
	_main.day_night.day = day + 6
	await _moment()
	_t.check(GameState.money == 5, "nothing before the week is over")
	_main.day_night.day = day + 7
	await _moment()
	_t.check(GameState.money == 5 + int(def["weekly"]), "a week later it pays (%d)" % (GameState.money - 5))
	var kept: Dictionary = JSON.parse_string(JSON.stringify(mine.save()))
	mine.restore({})
	_t.check(mine.owned.is_empty() and mine._boards[id].visible, "a game without it has the board out")
	mine.restore(kept)
	_main.day_night.day = day + 21
	await _moment()
	_t.check(GameState.money == 5 + 3 * int(def["weekly"]), "loaded, it pays on, two weeks at once if two went by (%d)" % (GameState.money - 5))
	var pays: Array = all.map(func(one: Dictionary) -> float: return float(one["price"]) / float(one["weekly"]))
	_t.check(pays.min() >= 6.0 and pays.max() <= 12.0, "each has paid for itself in %.1f to %.1f weeks" % [pays.min(), pays.max()])


# --- The market -------------------------------------------------------------------------

func _market() -> void:
	var market: Node = _main.systems["market"]
	var ids: Array = market.board.keys()
	_t.check(ids.size() >= 5, "%d companies have a price" % ids.size())
	var kept: Dictionary = JSON.parse_string(JSON.stringify(market.save()))
	_main.day_night.day += 2
	market._catch_up()
	var slept: Array = ids.map(func(id: String) -> float: return market.price(id))
	_main.day_night.day -= 2
	market.restore(kept)
	_main.day_night.day += 1
	market._catch_up()
	_main.day_night.day += 1
	market._catch_up()
	var played: Array = ids.map(func(id: String) -> float: return market.price(id))
	var apart := 0.0
	for k in ids.size():
		apart = maxf(apart, absf(played[k] / slept[k] - 1.0))
	_t.check(apart < 0.01, "the same hours bring the same prices, slept through or not (%.3f apart)" % apart)
	var wild := 0.0
	for id: String in ids:
		var past: Array = market.board[id]["past"]
		wild = maxf(wild, past.max() / past.min())
	_t.check(wild > 1.01 and wild < 2.0, "in three days a price moves, and not wildly (at most %.2f times)" % wild)

	var id: String = ids[0]
	GameState.money = 1000
	var cost: int = market.cost(id, 5)
	_t.check(market.buy(id, 5) and GameState.money == 1000 - cost and market.shares(id) == 5, "shares cost what they say")
	_t.check(not market.buy(id, 100000) and not market.sell(id, 6), "no more than you can pay for, and no more than you have")
	_t.check(market.brings(id, 5) < cost, "bought and sold at once loses the fee")
	kept = JSON.parse_string(JSON.stringify(market.save()))
	market.restore({})
	_t.check(market.shares(id) == 0, "a game without them has none")
	market.restore(kept)
	_t.check(market.sell(id, 5) and market.shares(id) == 0 and GameState.money > 900, "loaded, they are yours to sell (%d)" % GameState.money)

	var moved := ""
	for def: Dictionary in market.companies():
		if def["moved_by"].has("fare"):
			moved = def["id"]
	var was: float = market.price(moved)
	_main.taxi_fares.paid.emit(20)
	_t.check(market.price(moved) > was, "a fare is good for the cab company (%.2f to %.2f)" % [was, market.price(moved)])


# --- The bank ---------------------------------------------------------------------------

func _the_bank() -> void:
	var bank: Node3D = Places.hall(_main, "bank")
	_t.check(bank != null, "the city has a bank to walk into")
	if bank == null:
		return
	var drawn: Array = bank.find_children("*", "MeshInstance3D", true, false)
	var from_afar := drawn.filter(func(mesh: MeshInstance3D) -> bool: return mesh.visibility_range_end <= 0.0 or mesh.visibility_range_end > bank.SEEN_WITHIN)
	_t.check(drawn.size() > 30 and from_afar.size() <= 1, "from down the street nothing in it is drawn but the glass of its door (%d of %d)" % [from_afar.size(), drawn.size()])
	_main.day_night.set_time(12.0)
	bank.keep_hours()
	_t.check(bank.is_open("front") and not bank.is_open("vault"), "at noon its door is open and its vault is not")
	_main.day_night.set_time(3.0)
	bank.keep_hours()
	_t.check(not bank.is_open("front"), "at three at night neither is")
	bank.open("front")
	bank.open("vault")
	await _moment()
	var from: Vector3 = Places.find(_main, {"landmark": "bank"}).origin
	# (Round the end of the counter and through the door behind it.)
	var path: Array[Vector3] = [from, bank.spot("door").origin, bank.spot("counter").origin, bank.to_global(Vector3(1.85, 0, 5.2)), bank.to_global(Vector3(1.85, 0, 7.6)), bank.spot("vault_door").origin, bank.spot("cash").origin]
	var clear := []
	for k in range(1, path.size()):
		var ray := PhysicsRayQueryParameters3D.create(path[k - 1] + Vector3.UP * 0.9, path[k] + Vector3.UP * 0.9, 1)
		var hit: Dictionary = _main.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			clear.append("%d: %s" % [k, hit["position"]])
	_t.check(clear.is_empty(), "both open, nothing stands in the way from the street to the money %s" % [clear])
	_main.player.global_position = bank.spot("cash").origin + Vector3.UP * 0.2
	_main.player.velocity = Vector3.ZERO
	await _t.frames(20)
	_t.check(_main.player.is_on_floor() and absf(_main.player.global_position.y - bank.spot("cash").origin.y) < 0.3, "and there is a floor to stand on in there")
	bank.shut("front")
	bank.shut("vault")
	_t.check(not bank.is_open("front") and not bank.is_open("vault"), "shut again, both are")
