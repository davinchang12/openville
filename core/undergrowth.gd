extends Node3D
## What grows low on the land about you: tufts of grass, palmettos, ferns, flowers, reeds,
## stones (content/base/plants/, "kind": "cover"). Each kind is one draw of a fixed number of
## plants in a window that goes with the eye, and all the rest is up to the graphics card
## (undergrowth.gdshader): which of them there are, where they stand and how high. So however
## fast you go, nothing is laid out for it, and nothing of it can be late.
##
## What the card has to know is on one picture, the card: of each point of the ground of the
## tiles near you how high it is, how far off anything kept clear, how thick the wood and how
## wet or sandy it is (terrain_tile.gd `card`). A tile that goes takes its part of it along.

const Plants := preload("res://core/plants.gd")
const Tile := preload("res://core/terrain_tile.gd")

const SHADER := preload("res://core/undergrowth.gdshader")
## Tiles to a side of the card.
const SIDE := 3
## On a card, where nothing grows: as far as can be on something kept clear.
const NOTHING := Color(0.0, -100.0, 0.0, 0.0)
## The window reaches so much further than half its width, for the eye is at its near end.
const AHEAD := 1.4
## With less to spare than this (Quality's "detail") they stand further apart as well.
const THINNER_FROM := 0.7
const THINNER := 1.2
## Which kinds there may be about is looked up this often (s), or so much further on (m).
const LOOK := 0.2
const FURTHER_ON := 6.0

var _cells := 64
var _tile := 256.0
var _picture: Image
var _card: ImageTexture
var _changed := false
var _has: Dictionary = {}  # tile -> what of the ground there is in each square of it (Tile.HAS_...)
var _furthest := 0.0  # any kind's reach
var _kinds: Array[Dictionary] = []
var _look := 0.0
var _looked_from := Vector3.INF
var _detail := 0.0


func setup(gen: RefCounted, tile: float, cells: int) -> void:
	_cells = cells
	_tile = tile
	_picture = Image.create(cells * SIDE, cells * SIDE, false, Image.FORMAT_RGBAF)
	_picture.fill(NOTHING)
	_card = ImageTexture.create_from_image(_picture)
	for def in Plants.covers():
		var look := ShaderMaterial.new()
		look.shader = SHADER
		look.set_shader_parameter("grain", Materials.land_material(gen.sea_level).get_shader_parameter("grain"))
		look.set_shader_parameter("card", _card)
		look.set_shader_parameter("card_cell", tile / cells)
		look.set_shader_parameter("card_cells", cells)
		look.set_shader_parameter("sea_at", gen.sea_level)
		look.set_shader_parameter("sizes", _pair(def["size"]))
		for what: String in ["apart", "share", "patchy", "clear", "like_ground"]:
			look.set_shader_parameter(what, float(def.get(what, 0.0)))
		for what: String in ["wood", "wet", "sand", "height", "slope"]:
			look.set_shader_parameter(what, _pair(def[what]))
		var many := MultiMeshInstance3D.new()
		many.name = String(def["id"]).get_slice(".", 1)
		many.multimesh = MultiMesh.new()
		many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		many.multimesh.mesh = Plants.mesh(def["id"], true)
		many.material_override = look
		many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (Where they are only the graphics card knows: never out of the picture.)
		many.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
		many.layers = 1 << (Plants.LAYER - 1)
		many.visible = false
		add_child(many)
		_kinds.append({"def": def, "look": look, "many": many, "reach": 0.0, "needs": _needs(def)})
	fit(1.0)


static func _pair(range_: Array) -> Vector2:
	return Vector2(range_[0], range_[1])


## What a tile must have for one of this kind to stand on it.
static func _needs(def: Dictionary) -> int:
	if def["sand"][0] > 0.0:
		return Tile.HAS_SAND
	if def["wet"][0] > 0.0:
		return Tile.HAS_MUD
	return Tile.HAS_WOOD if def["wood"][0] > 0.0 else Tile.HAS_GROUND


## How much of it there is room for (core/quality.gd, "detail").
func fit(detail: float) -> void:
	if detail == _detail:
		return
	_detail = detail
	_furthest = 0.0
	for kind in _kinds:
		var reach: float = kind["def"]["reach"] * detail
		var apart: float = kind["def"]["apart"] * (THINNER if detail < THINNER_FROM else 1.0)
		var across := ceili(reach * 2.0 / AHEAD / apart)
		kind["reach"] = reach
		_furthest = maxf(_furthest, reach)
		kind["look"].set_shader_parameter("reach", reach)
		kind["look"].set_shader_parameter("apart", apart)
		kind["look"].set_shader_parameter("across", float(across))
		var squares := PackedFloat32Array()
		squares.resize(across * across * 12)
		for i in across * across:
			squares[i * 12] = 1.0
			squares[i * 12 + 3] = i % across
			squares[i * 12 + 5] = 1.0
			squares[i * 12 + 10] = 1.0
			squares[i * 12 + 11] = i / across
		kind["many"].multimesh.instance_count = across * across
		kind["many"].multimesh.buffer = squares


## A tile's ground is there.
func lay(key: Vector2i, card: PackedFloat32Array, has: PackedByteArray) -> void:
	_has[key] = has
	if card.is_empty():
		_picture.fill_rect(_part(key), NOTHING)
	else:
		_picture.blit_rect(Image.create_from_data(_cells, _cells, false, Image.FORMAT_RGBAF, card.to_byte_array()), Rect2i(0, 0, _cells, _cells), _part(key).position)
	_changed = true


## And gone again.
func take_up(key: Vector2i) -> void:
	if _has.erase(key):
		_picture.fill_rect(_part(key), NOTHING)
		_changed = true


func _part(key: Vector2i) -> Rect2i:
	return Rect2i(Vector2i(posmod(key.x, SIDE), posmod(key.y, SIDE)) * _cells, Vector2i.ONE * _cells)


## The tile you are on.
func stand_on(key: Vector2i) -> void:
	for kind in _kinds:
		kind["look"].set_shader_parameter("card_middle", Vector2(key))


func look_from(eye: Vector3, delta: float) -> void:
	if _changed:
		_changed = false
		_card.update(_picture)
		_look = 0.0
	_look -= delta
	if _look > 0.0 and eye.distance_to(_looked_from) < FURTHER_ON:
		return
	_look = LOOK
	_looked_from = eye
	var nearest := {Tile.HAS_GROUND: INF, Tile.HAS_WOOD: INF, Tile.HAS_MUD: INF, Tile.HAS_SAND: INF}
	var here := Vector2(eye.x, eye.z)
	var wide := _tile / Tile.CARD_SQUARES
	var further := Vector2.ONE * (_furthest + FURTHER_ON * 2.0)
	var first := Vector2i(((here - further) / wide).floor())
	var last := Vector2i(((here + further) / wide).floor())
	for i in range(first.x, last.x + 1):
		for j in range(first.y, last.y + 1):
			var key := Vector2i(floori(float(i) / Tile.CARD_SQUARES), floori(float(j) / Tile.CARD_SQUARES))
			if not _has.has(key):
				continue
			var what: int = _has[key][posmod(j, Tile.CARD_SQUARES) * Tile.CARD_SQUARES + posmod(i, Tile.CARD_SQUARES)]
			if what == 0:
				continue
			var off := here.distance_to(here.clamp(Vector2(i, j) * wide, Vector2(i + 1, j + 1) * wide))
			for one: int in nearest:
				if what & one:
					nearest[one] = minf(nearest[one], off)
	for kind in _kinds:
		kind["many"].visible = nearest[kind["needs"]] < kind["reach"] + FURTHER_ON * 2.0


## What the card says of a place: how high it is, how far off anything kept clear, how thick
## the wood, how wet (less than 0: how sandy). As the shader reads it, for whoever checks it.
func said_of(at: Vector2) -> Color:
	var on := at / (_tile / _cells)
	var corner := Vector2i(on.floor())
	var u := on.x - corner.x
	var v := on.y - corner.y
	var side := _cells * SIDE
	var say := func(i: int, j: int) -> Color: return _picture.get_pixel(posmod(corner.x + i, side), posmod(corner.y + j, side))
	var b: Color = say.call(1, 0)
	var c: Color = say.call(0, 1)
	if u + v <= 1.0:
		var a: Color = say.call(0, 0)
		return a + (b - a) * u + (c - a) * v
	var d: Color = say.call(1, 1)
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)


func looks() -> Array[Material]:
	var out: Array[Material] = []
	if not _kinds.is_empty():
		out.append(_kinds[0]["look"])
	return out
