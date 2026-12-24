extends Node3D
## A ladder: two rails and rungs 30 cm apart, climbed by walking or swimming into it from the
## side it faces, and got onto from the top like anything else that is used
## (core/climbing.gd does the climbing).

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Climbing := preload("res://core/climbing.gd")
const WIDTH := 0.46

## The foot of it and the brink it leads up to, and out of the wall it stands on (flat, unit).
var bottom := Vector3.ZERO
var top := Vector3.ZERO
var out := Vector3.BACK


## For whoever puts one up. The points are the scene's; the node is placed already.
static func build(p_bottom: Vector3, p_top: Vector3, p_out: Vector3, color := Color("5b6168"), material := "metal") -> Node3D:
	var ladder: Node3D = load("res://core/ladder.gd").new()
	ladder.bottom = p_bottom
	ladder.top = p_top
	ladder.out = p_out.normalized()
	ladder.position = p_top
	var batch := MeshBatcher.new()
	var paint := Materials.get_material(color, material)
	var turned := Basis(Vector3.UP, atan2(ladder.out.x, ladder.out.z))
	var length := p_top.y - p_bottom.y
	var off: Vector3 = ladder.out * 0.07
	for side: float in [-1.0, 1.0]:
		var at := turned * Vector3(side * WIDTH * 0.5, -length * 0.5, 0.0) + off
		batch.add("box", Transform3D(turned * Basis.from_scale(Vector3(0.05, length, 0.035)), at), paint)
	var y: float = Climbing.RUNG
	while y < length - 0.05:
		batch.add("cylinder", Transform3D(turned * Basis(Vector3.BACK, PI * 0.5) * Basis.from_scale(Vector3(0.032, WIDTH, 0.032)), Vector3.UP * (y - length) + off), paint)
		y += Climbing.RUNG
	ladder.add_child(batch.build("Rungs"))
	return ladder


func _ready() -> void:
	add_to_group("ladder")
	add_to_group("interactable")


## (From below you just walk into it.)
func can_interact(player: Node) -> bool:
	return player.vehicle == null and player.is_on_floor() and absf(player.global_position.y - top.y) < 0.6 \
		and GameState.carrying == ""


func interact(player: Node) -> void:
	for mover in player.movers:
		if mover is Climbing:
			mover.take(self, true)
