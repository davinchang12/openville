extends Node
## The wanted level. Crimes the police hear about add heat; heat sets the stars (0-5).
## While wanted, every officer chases: towards the player when any of them can see the
## player (they share it by radio), otherwise towards where the player was last seen.
## Out of every officer's sight for long enough, the police give up and the stars clear.
##
## A crime counts when an officer sees it, or a pedestrian close by does (and calls it in).

signal stars_changed(stars: int)

## Heat per crime the police hear about.
const CRIME_HEAT := {
	"assault": 1.0, "assault_cop": 2.0, "carjack": 1.0, "carjack_cop": 3.0,
	"run_over": 1.0, "run_over_cop": 3.0, "break_in": 1.0, "car_alarm": 1.0,
	"house_alarm": 1.0,
}
## Crimes that are heard, not only seen: by an officer this far away (m), whether or not
## they can see it.
const HEARD := {"car_alarm": 50.0, "house_alarm": 50.0}
## Heat needed for each star.
const STAR_HEAT := [1.0, 3.0, 6.0, 10.0, 15.0]
## Seconds out of sight before the police give up, per star.
const LOSE_SECONDS := [0.0, 12.0, 16.0, 20.0, 25.0, 30.0]
const COP_SIGHT := 35.0
const WITNESS_RANGE := 20.0
const CHECK_EVERY := 0.25
## Officers chasing at each star (the foot patrol plus backup).
const RESPONDERS := [0, 2, 4, 6, 8, 10]

var world: Node
var heat := 0.0
var stars := 0
var last_seen := Vector3.ZERO
## True while at least one officer can see the player.
var seen := false
var unseen_time := 0.0
var _check := 0.0
var _backup_check := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	add_to_group("wanted")
	GameState.crime.connect(_on_crime)


func _on_crime(kind: String, where: Vector3, by: Node) -> void:
	if by == null or not by.is_in_group("player"):
		return
	var amount: float = CRIME_HEAT.get(kind, 0.0)
	if amount <= 0.0 or not (witnessed(where) or heard(where, HEARD.get(kind, 0.0))):
		return
	heat += amount
	last_seen = where
	unseen_time = 0.0
	_set_stars(_stars_for(heat))


## Did anyone who can tell see what happened at `where`? Not someone lying in the road,
## which is where whoever was run over is: a crime nobody else saw goes unheard. (Someone
## punched is still on their feet, and tells.)
func witnessed(where: Vector3) -> bool:
	for cop in get_tree().get_nodes_in_group("police"):
		var gap: float = cop.global_position.distance_to(where)
		if _can_tell(cop) and gap < COP_SIGHT and gap > 0.5 and _clear_line(cop.global_position, where):
			return true
	# (Each from as far as they notice things: nobody from further than WITNESS_RANGE.)
	for npc in Nearby.around(&"npc", where, WITNESS_RANGE):
		var gap: float = npc.global_position.distance_to(where)
		if not npc.is_in_group("police") and _can_tell(npc) and gap < npc.notices:
			return true
	return false


## Did an officer hear it from where they are (`radius` m: 0, nobody)?
func heard(where: Vector3, radius: float) -> bool:
	for cop in get_tree().get_nodes_in_group("police"):
		if _can_tell(cop) and cop.global_position.distance_to(where) < radius:
			return true
	return false


static func _can_tell(someone: Node) -> bool:
	return someone.state != "down" and someone.state != "thrown"


static func _stars_for(amount: float) -> int:
	var count := 0
	for need in STAR_HEAT:
		if amount >= need:
			count += 1
	return count


func _set_stars(value: int) -> void:
	value = clampi(value, 0, 5)
	if value == stars:
		return
	var was := stars
	stars = value
	stars_changed.emit(stars)
	if stars == 0 and was > 0:
		heat = 0.0
		GameState.notify(Content.t("lost_police"))


## Clears the stars without a "lost them" notice (busted, wasted, a fresh game).
func clear() -> void:
	heat = 0.0
	unseen_time = 0.0
	if stars != 0:
		stars = 0
		stars_changed.emit(0)


func player_position() -> Vector3:
	var player: Node3D = world.player
	return player.vehicle.global_position if player.vehicle else player.global_position


## Where officers head: the player while seen, otherwise the last place they were seen.
func target() -> Vector3:
	return player_position() if seen else last_seen


func _process(delta: float) -> void:
	if stars == 0:
		seen = false
		return
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_EVERY
		seen = _any_cop_sees(player_position())
		if seen:
			last_seen = player_position()
	if seen:
		unseen_time = 0.0
	else:
		unseen_time += delta
		if unseen_time > LOSE_SECONDS[stars]:
			_set_stars(0)
			return
	_backup_check -= delta
	if _backup_check <= 0.0:
		_backup_check = 1.0
		_call_backup()


func _any_cop_sees(where: Vector3) -> bool:
	for cop in get_tree().get_nodes_in_group("police"):
		if cop.state == "down":
			continue
		var distance: float = cop.global_position.distance_to(where)
		if distance < 3.0 or (distance < COP_SIGHT and _clear_line(cop.global_position, where)):
			return true
	return false


## Nothing solid (a building, a wall) between two points at head height.
func _clear_line(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.5, to + Vector3.UP * 1.5, 1)
	var player: CollisionObject3D = world.player
	query.exclude = [player.get_rid()]
	if player.vehicle is CollisionObject3D:
		query.exclude.append(player.vehicle.get_rid())
	return space.intersect_ray(query).is_empty()


## More officers join the chase as the stars go up, arriving from out of sight.
## How many officers on foot are up and about. Patrol cars are "police" too (they see you
## and give chase), and counting them as responders meant two patrol cars used up the
## backup for two stars: nobody else ever came.
func on_foot() -> int:
	var active := 0
	for cop in get_tree().get_nodes_in_group("police"):
		if cop.get("backup") != null and cop.state != "down":
			active += 1
	return active


func _call_backup() -> void:
	if on_foot() < RESPONDERS[stars]:
		world.spawn_backup_cop(last_seen)
