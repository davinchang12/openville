extends RefCounted
## You, sitting in something somebody else drives: a taxi (core/taxi_ride.gd), a train or a
## bus (core/transit.gd). Getting in, being kept in the seat, getting out, and what the
## clock does when the rest of the way is skipped are the same in all of them.


static func get_in(player: Node3D, pose := "drive") -> void:
	player.get_up()
	player.focus = null
	player.velocity = Vector3.ZERO
	player._collider.disabled = true
	player._model.set_pose(pose)


## seat: where they have their feet, and which way they face, in the world.
static func keep(player: Node3D, seat: Transform3D) -> void:
	player.global_position = seat.origin
	player._model.global_basis = seat.basis
	player.velocity = Vector3.ZERO
	player.focus = null


static func get_out(player: Node3D) -> void:
	player._collider.disabled = false
	player._model.set_pose("stand")
	player._model.rotation = Vector3.ZERO
	player.visible = true


## The clock moves on by so many seconds of play.
static func pass_time(clock: Node, seconds: float) -> void:
	var hour: float = clock.time_of_day + seconds * 24.0 / (clock.day_length_minutes * 60.0)
	while hour >= 24.0:
		clock.day += 1
		hour -= 24.0
	clock.set_time(hour)
