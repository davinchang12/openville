extends RefCounted
## Heads (core/body_mesh.gd): the neck, the face and the skull, ears, glasses and what is worn on
## the hair. The shape of a face is in rows, close together where it has features; whose it is
## is in CASTS: the same rows with another jaw, another nose, other cheeks. Eyes, brows and a
## mouth are painted (core/person.gdshader) by where a point is on the plain face, so they go
## with whatever the bones under them are.

const Loft := preload("res://core/loft.gd")
const TRUNK := [0, 1, 2]

## Points round whatever goes about a head: the outline a player sees most, his own from behind.
const ROUND := 32
const ROUND_FAR := 16
## Its rows, from the neck up: [y at the front, half width, how far the front is at each of
## AT (mm ahead of the ear), how far the back is (mm), tilt (m up for a meter back), place on
## the chain of bones, shade, the last of the three sets of triangles that keeps the row all the
## way round (-1: only the front has it)].
const AT := [0.0, 9.0, 20.0, 34.0, 52.0, 75.0]
const ROWS := [
	[1.425, 0.0640, [41.0, 40.0, 36.0, 29.0, 17.0, -1.0], 74.0, 0.0, 1.0, 0.70, 2],
	[1.476, 0.0570, [36.0, 35.0, 32.0, 25.0, 13.0, -3.0], 68.0, 0.06, 1.35, 0.78, -1],
	[1.512, 0.0545, [40.0, 38.0, 34.0, 27.0, 15.0, -3.0], 67.0, 0.30, 1.75, 0.68, 1],
	[1.5270, 0.0510, [73.0, 71.5, 65.5, 52.0, 33.0, 10.0], 77.0, 0.40, 2.0, 0.84, 2],
	[1.5390, 0.0570, [87.0, 86.0, 78.5, 62.5, 42.5, 16.0], 80.5, 0.31, 2.0, 1.0, -1],
	[1.5580, 0.0615, [82.5, 82.5, 77.5, 66.0, 47.5, 19.5], 80.8, 0.19, 2.0, 1.0, -1],
	[1.5785, 0.0648, [90.5, 88.5, 81.0, 69.5, 51.0, 21.5], 82.5, 0.09, 2.0, 1.0, 0],
	[1.5950, 0.0676, [87.5, 86.5, 81.5, 72.5, 54.0, 22.5], 86.0, 0.04, 2.0, 1.0, -1],
	[1.6060, 0.0696, [107.0, 92.5, 83.0, 75.5, 56.5, 23.0], 88.0, 0.0, 2.0, 1.0, 1],
	[1.6240, 0.0718, [100.0, 87.0, 82.5, 77.0, 58.5, 23.5], 94.5, 0.0, 2.0, 1.0, -1],
	[1.6440, 0.0732, [91.5, 85.0, 78.0, 73.0, 58.0, 24.0], 99.5, 0.0, 2.0, 1.0, -1],
	[1.6610, 0.0746, [94.0, 93.0, 90.0, 81.5, 60.0, 25.0], 103.0, 0.0, 2.0, 1.0, 2],
	[1.6880, 0.0758, [93.5, 92.5, 89.0, 80.0, 59.5, 24.5], 104.5, 0.0, 2.0, 1.0, -1],
	[1.7270, 0.0708, [86.5, 85.5, 81.5, 72.5, 53.0, 21.0], 95.5, 0.0, 2.0, 1.0, 2]]
## The crown, for whoever has nothing on it.
const CROWN := [
	[1.7510, 0.0570, [67.5, 66.5, 63.5, 56.0, 41.0, 14.5], 75.0, 0.0, 2.0, 1.0, 1],
	[1.7670, 0.0340, [40.0, 39.5, 37.5, 33.0, 24.0, 9.0], 46.0, 0.0, 2.0, 1.0, 0]]
## The rows of the jaw, the chin, the cheeks, the nose and the brow, and how far the wing of a
## nose is from its middle, where it has one.
const JAW := [3, 4, 5, 6]
const CHIN := [3, 4]
const CHEEK := [7, 8, 9]
const TIP := 8
const BRIDGE := 9
const ROOT := 10
const BROW := 11
const WING := {7: 0.0118, 8: 0.0160, 9: 0.0118, 10: 0.0100}
## Whose bones: how much wider the jaw is and fuller the cheeks (shares), and in mm how far out
## the chin is and how much longer, how far out the cheekbones, the tip of the nose, its bridge
## and the brow are, and how wide the nose is (a share). Men's, then women's.
const CASTS := {
	false: [
		{},
		{"jaw": 0.10, "chin": 3.5, "long": 2.0, "brow": 2.5, "bridge": 2.0},
		{"jaw": -0.09, "chin": -1.0, "bone": 2.0, "tip": -4.0, "bridge": -2.5, "nose": 1.18},
		{"jaw": -0.02, "chin": 2.0, "long": 3.0, "full": -0.05, "bone": 3.5, "tip": 4.0, "bridge": 5.0, "nose": 0.88},
		{"jaw": 0.11, "full": 0.09, "chin": -2.0, "tip": -2.0, "nose": 1.22, "brow": 1.0},
		{"jaw": 0.05, "full": 0.03, "long": -2.0, "tip": 2.5, "bridge": -1.5, "nose": 1.08, "bone": 1.5}],
	true: [
		{"jaw": -0.05, "tip": -3.5, "bridge": -2.5, "brow": -1.5, "nose": 0.92},
		{"jaw": -0.11, "chin": 1.5, "long": 1.5, "tip": -2.0, "bridge": -0.5, "brow": -1.5, "nose": 0.86, "bone": 3.0},
		{"jaw": 0.02, "full": 0.07, "chin": -1.0, "long": -2.0, "tip": -6.0, "bridge": -4.0, "brow": -2.0, "nose": 1.04},
		{"jaw": -0.03, "chin": 1.0, "tip": 1.0, "bridge": 2.0, "brow": -0.5, "nose": 0.92, "bone": 2.0, "full": -0.03},
		{"jaw": 0.05, "full": 0.10, "chin": -2.0, "tip": -4.0, "bridge": -3.0, "brow": -1.5, "nose": 1.12}],
}
const EAR := [
	[1.602, 0.0700, 0.008, 0.005, 0.008, 0.007, 2.0, 0],
	[1.620, 0.0740, 0.011, 0.008, 0.012, 0.013, 2.0, 0, -0.1, 0.8],
	[1.646, 0.0780, 0.015, 0.0105, 0.0145, 0.0175, 2.0, 0, -0.1],
	[1.664, 0.0765, 0.017, 0.006, 0.009, 0.011, 2.0, 0]]

## A headscarf: over the hair, close about the face, under the chin and down over the chest and
## shoulders.
const HIJAB := [
	[1.310, 0, 0.000, 0.226, 0.152, 0.156, 1.0, 2, 0.26, 0.8],
	[1.385, 0, 0.000, 0.211, 0.143, 0.150, 1.12, 1, 0.12, 0.9],
	[1.448, 0, 0.002, 0.160, 0.110, 0.124, 1.4, 1],
	[1.492, 0, 0.006, 0.099, 0.092, 0.098, 1.5, 0, 0.0, 0.85],
	[1.522, 0, 0.006, 0.075, 0.098, 0.086, 1.9, 2, 0.14, 0.72],
	[1.556, 0, 0.008, 0.077, 0.070, 0.090, 2.0, 0, 0.1, 0.78],
	[1.622, 0, 0.010, 0.090, 0.050, 0.121, 2.0, 2],
	[1.690, 0, 0.008, 0.090, 0.076, 0.124, 2.0, 2, -0.1],
	[1.716, 0, 0.006, 0.085, 0.104, 0.110, 2.0, 0, -0.08],
	[1.754, 0, 0.006, 0.068, 0.083, 0.090, 2.0, 2],
	[1.780, 0, 0.006, 0.035, 0.044, 0.048, 2.0, 1]]
## Hats: tubes of [rows, the part of the body ("cloth" or "dark"), how it is closed]. "cap" is an
## officer's, with a peak.
const HATS := {
	"cap": [
		[[[1.692, 0, 0.004, 0.0850, 0.1060, 0.106, 2.0, 2, -0.12, 0.9], [1.732, 0, 0.004, 0.0870, 0.1080, 0.107, 2.0, 1, -0.12]], "dark", {}],
		[[[1.729, 0, 0.004, 0.0880, 0.1090, 0.108, 2.0, 2, -0.12, 0.8], [1.757, 0, 0.002, 0.1120, 0.1360, 0.122, 2.0, 0, -0.16], [1.772, 0, 0.002, 0.1120, 0.1360, 0.122, 2.0, 1, -0.16], [1.782, 0, 0.004, 0.0920, 0.1120, 0.100, 2.0, 0, -0.14]], "cloth", {"high": "round"}],
		[[[1.690, 0, -0.070, 0.0720, 0.0880, 0.02, 2.0, 2, 0.34], [1.697, 0, -0.070, 0.0740, 0.0920, 0.02, 2.0, 0, 0.34]], "dark", {"low": "round", "high": "round"}]],
	"beanie": [
		[[[1.688, 0, 0.005, 0.0850, 0.1050, 0.107, 2.0, 2, -0.16, 0.85], [1.722, 0, 0.005, 0.0890, 0.1090, 0.112, 2.0, 0, -0.12], [1.756, 0, 0.006, 0.0840, 0.1015, 0.106, 2.0, 2], [1.782, 0, 0.008, 0.0685, 0.0825, 0.088, 2.0, 0], [1.802, 0, 0.009, 0.0450, 0.0540, 0.059, 2.0, 0], [1.813, 0, 0.010, 0.0210, 0.0250, 0.029, 2.0, 1]], "cloth", {"high": "round"}],
		[[[1.684, 0, 0.005, 0.0890, 0.1090, 0.111, 2.0, 2, -0.16, 0.8], [1.704, 0, 0.005, 0.0930, 0.1130, 0.115, 2.0, 0, -0.16], [1.722, 0, 0.005, 0.0890, 0.1090, 0.112, 2.0, 2, -0.12, 0.9]], "cloth", {"low": "hollow"}]],
	"ball_cap": [
		[[[1.690, 0, 0.004, 0.0850, 0.1050, 0.106, 2.0, 2, -0.10, 0.9], [1.732, 0, 0.004, 0.0885, 0.1085, 0.110, 2.0, 0, -0.08], [1.761, 0, 0.005, 0.0815, 0.1000, 0.101, 2.0, 2], [1.782, 0, 0.005, 0.0650, 0.0800, 0.081, 2.0, 0], [1.797, 0, 0.006, 0.0390, 0.0480, 0.050, 2.0, 0]], "cloth", {"high": "round"}],
		[[[1.692, 0, -0.072, 0.0700, 0.1000, 0.03, 2.0, 2, 0.24, 0.6], [1.699, 0, -0.072, 0.0730, 0.1050, 0.03, 2.0, 0, 0.24]], "cloth", {"low": "round", "high": "round"}]],
	"bucket": [
		[[[1.700, 0, 0.004, 0.0880, 0.1080, 0.109, 2.0, 2, -0.04, 0.85], [1.750, 0, 0.004, 0.0840, 0.1030, 0.104, 2.0, 0], [1.786, 0, 0.004, 0.0760, 0.0930, 0.094, 2.0, 2], [1.794, 0, 0.004, 0.0640, 0.0800, 0.080, 2.0, 0]], "cloth", {"high": "round"}],
		[[[1.664, 0, 0.004, 0.1300, 0.1520, 0.152, 2.0, 2, -0.04, 0.95], [1.670, 0, 0.004, 0.1310, 0.1530, 0.153, 2.0, 0, -0.04], [1.706, 0, 0.004, 0.0890, 0.1090, 0.110, 2.0, 2, -0.04, 0.8]], "cloth", {"low": "hollow"}]],
	"brim": [
		[[[1.700, 0, 0.004, 0.0890, 0.1090, 0.110, 2.0, 2, -0.04, 0.9], [1.756, 0, 0.004, 0.0850, 0.1050, 0.105, 2.0, 0], [1.802, 0, 0.004, 0.0720, 0.0960, 0.090, 2.0, 2], [1.812, 0, 0.004, 0.0560, 0.0780, 0.072, 2.0, 0]], "cloth", {"high": "round"}],
		[[[1.694, 0, 0.004, 0.1480, 0.1680, 0.164, 2.0, 2, -0.06, 0.95], [1.700, 0, 0.004, 0.1500, 0.1700, 0.166, 2.0, 0, -0.06], [1.710, 0, 0.004, 0.0890, 0.1090, 0.110, 2.0, 2, -0.04, 0.75]], "cloth", {"low": "hollow"}],
		[[[1.706, 0, 0.004, 0.0900, 0.1105, 0.111, 2.0, 1, -0.04], [1.728, 0, 0.004, 0.0885, 0.1090, 0.109, 2.0, 2, -0.04]], "dark", {}]],
	"peci": [
		[[[1.702, 0, 0.004, 0.0855, 0.1065, 0.107, 2.0, 2, -0.06, 0.85], [1.750, 0, 0.004, 0.0835, 0.1045, 0.105, 2.0, 0, -0.03], [1.792, 0, 0.004, 0.0790, 0.1005, 0.101, 2.0, 2], [1.797, 0, 0.004, 0.0710, 0.0925, 0.093, 2.0, 0]], "cloth", {"high": "round"}]],
	"hard_hat": [
		[[[1.714, 0, 0.004, 0.0930, 0.1130, 0.114, 2.0, 2, -0.05, 0.9], [1.754, 0, 0.004, 0.0915, 0.1110, 0.111, 2.0, 0, -0.03], [1.792, 0, 0.004, 0.0785, 0.0960, 0.096, 2.0, 2], [1.815, 0, 0.004, 0.0530, 0.0650, 0.065, 2.0, 0], [1.824, 0, 0.004, 0.0270, 0.0330, 0.033, 2.0, 1]], "cloth", {"high": "round"}],
		[[[1.705, 0, -0.006, 0.1050, 0.1420, 0.118, 2.0, 2, -0.06, 0.7], [1.711, 0, -0.006, 0.1070, 0.1440, 0.120, 2.0, 0, -0.06], [1.722, 0, 0.004, 0.0930, 0.1130, 0.114, 2.0, 2, -0.05, 0.9]], "cloth", {"low": "hollow"}]],
}
## Glasses: half the width and height of a lens, and how square its corners are (1: round).
const LENSES := {"round": [0.0215, 0.0200, 1.0], "square": [0.0235, 0.0165, 0.5], "sport": [0.0600, 0.0170, 0.7]}


## The rows of somebody's face.
static func _rows_of(woman: bool, cast: Dictionary, bald: bool, covered: bool) -> Array:
	var rows: Array = ROWS.duplicate(true)
	for r in rows.size():
		var row: Array = rows[r]
		var ahead: Array = row[2]
		if woman and r < 3:  # (the neck)
			row[1] *= 0.86
			row[3] *= 0.90
			for k in ahead.size():
				ahead[k] *= 0.90
		if r in JAW:
			row[1] *= 1.0 + float(cast.get("jaw", 0.0)) * (1.0 if r != 6 else 0.6) + float(cast.get("full", 0.0)) * (0.5 if r < 5 else 0.9)
		if r in CHIN:
			row[0] -= float(cast.get("long", 0.0)) * 0.001
			for k in 3:
				ahead[k] += float(cast.get("chin", 0.0)) * [1.0, 0.95, 0.5][k]
		if r in CHEEK:
			row[1] *= 1.0 + float(cast.get("full", 0.0)) * 0.8
			for k in [2, 3, 4]:
				ahead[k] += float(cast.get("bone", 0.0)) * [0.35, 1.0, 0.8][k - 2] * (1.0 if r > 7 else 0.2) + float(cast.get("full", 0.0)) * 38.0 * (1.0 if r < 9 else 0.5)
		if r == TIP:
			ahead[0] += float(cast.get("tip", 0.0))
		elif r == BRIDGE:
			ahead[0] += float(cast.get("tip", 0.0)) * 0.45 + float(cast.get("bridge", 0.0)) * 0.8
		elif r == ROOT:
			ahead[0] += float(cast.get("bridge", 0.0)) * 0.7
		elif r == BROW:
			for k in 4:
				ahead[k] += float(cast.get("brow", 0.0)) * [0.7, 0.9, 1.0, 0.8][k]
		row.append(float(WING.get(r, 0.0)) * float(cast.get("nose", 1.0)))
	if covered:
		rows.remove_at(12)
	if bald:
		for row: Array in CROWN:
			rows.append(row + [0.0])
	return rows


## Between the numbers `a`, `b`, `c` and `d` that follow each other, half way from b to c.
static func _between(a: float, b: float, c: float, d: float) -> float:
	return (9.0 * (b + c) - a - d) / 16.0


## Twice as many rows. Those that are new are only in front.
static func _finer(rows: Array) -> Array:
	var out: Array = []
	var last := rows.size() - 1
	for i in rows.size():
		out.append(rows[i])
		if i == last:
			break
		var four: Array = [rows[maxi(i - 1, 0)], rows[i], rows[i + 1], rows[mini(i + 2, last)]]
		var mid: Array = []
		for k in [0, 1]:
			mid.append(_between(four[0][k], four[1][k], four[2][k], four[3][k]))
		var ahead: Array = []
		for k in AT.size():
			ahead.append(_between(four[0][2][k], four[1][2][k], four[2][2][k], four[3][2][k]))
		mid.append(ahead)
		for k in [3, 4, 5, 6]:
			mid.append((float(rows[i][k]) + float(rows[i + 1][k])) * 0.5)
		mid.append(-1)
		# (Where the wings of the nose end, they go over into the cheek.)
		var wings := [float(rows[i][8]), float(rows[i + 1][8])]
		mid.append((wings[0] + wings[1]) * 0.5 if wings.min() > 0.0 else 0.0)
		out.append(mid)
	return out


## A head without its hair. `bald`: with a crown to it. `covered`: something comes down over the
## forehead. The points of each row go round from the front by +X, as those of a tube do; behind
## the ears a row that only the front has leaves them out.
static func face(woman: bool, which: int, bald: bool, covered: bool, near: bool, part: float) -> RefCounted:
	var casts: Array = CASTS[woman]
	var rows := _rows_of(woman, casts[which % casts.size()], bald, covered)
	if near:
		var own: Array = rows.map(func(row: Array) -> float: return row[0])
		# (Nothing between those of the neck and of a forehead.)
		rows = _finer(rows).filter(func(row: Array) -> bool: return int(row[7]) >= 0 or row[0] in own or (row[0] > 1.52 and row[0] < 1.69))
	else:
		# (From a few steps away on there is no telling a neck, a chin or a brow by more.)
		rows = rows.filter(func(row: Array) -> bool: return not is_equal_approx(row[0], 1.476) and not is_equal_approx(row[0], 1.558) and not is_equal_approx(row[0], 1.624) and not is_equal_approx(row[0], 1.688))
	var out := Loft.new()
	out.note = 1.0 if near else 0.0
	var around := ROUND if near else ROUND_FAR
	var half := around / 2
	var fine := around / ROUND_FAR
	var fronts := (AT.size() - 1) * fine  # (the last one there is a number for)
	var last := rows.size() - 1
	var grid: Array[PackedInt32Array] = []
	for r in rows.size():
		var row: Array = rows[r]
		var held := Loft.hold(TRUNK, row[5])
		var wing: float = row[8]
		# Out to the side and ahead at each of AT, and between them.
		var x := PackedFloat32Array()
		var ahead := PackedFloat32Array()
		for k in AT.size():
			x.append(row[1] * sin(deg_to_rad(AT[k])) if k != 1 or wing == 0.0 else wing)
			ahead.append(row[2][k] * 0.001)
		var line := PackedInt32Array()
		for i in around:
			var k := mini(i, around - i)
			var side := -1.0 if i > half else 1.0
			if k > fronts and int(row[7]) < 0:
				line.append(-1)
				continue
			var at := Vector2.ZERO
			if k <= fronts:
				var n := k / fine
				if k % fine == 0:
					at = Vector2(x[n], ahead[n])
				else:
					var before := n - 1 if n > 0 else 1
					var after := mini(n + 2, AT.size() - 1)
					at = Vector2(_between(x[before] if n > 0 else -x[1], x[n], x[n + 1], x[after]), _between(ahead[before], ahead[n], ahead[n + 1], ahead[after]))
			else:
				var turn := deg_to_rad(lerpf(75.0, 180.0, float(k - fronts) / (half - fronts)))
				at = Vector2(row[1] * sin(turn), 0.004 + row[3] * 0.001 * cos(turn))
				at.y = lerpf(ahead[-1], at.y, minf(1.0, float(k - fronts) / fine))
			line.append(out.point(Vector3(at.x * side, row[0] + row[4] * (row[2][0] * 0.001 - at.y), -at.y), part, row[6], held))
		grid.append(line)
	for coarse in (1 if near else 3):
		var step := 1 if coarse == 0 else 2
		var kept: Array = range(rows.size()).filter(func(r: int) -> bool: return coarse == 0 or r == 0 or r == last or int(rows[r][7]) >= coarse)
		for i in range(0, around, step):
			var n := (i + step) % around
			var left: Array = kept.filter(func(r: int) -> bool: return grid[r][i] >= 0)
			var right: Array = kept.filter(func(r: int) -> bool: return grid[r][n] >= 0)
			# Up between the two, whichever of them has the nearer row next.
			var a := 0
			var b := 0
			while a < left.size() - 1 or b < right.size() - 1:
				var one: int = grid[left[a]][i]
				var two: int = grid[right[b]][n]
				if b == right.size() - 1 or (a < left.size() - 1 and left[a + 1] <= right[b + 1]):
					a += 1
					out.face(one, two, grid[left[a]][i], coarse)
				else:
					b += 1
					out.face(two, grid[right[b]][n], one, coarse)
	if bald:
		var hub: int = out.point(Vector3(0, float(rows[last][0]) + 0.007, 0.006), part, 1.0, Loft.hold(TRUNK, 2.0))
		for coarse in (1 if near else 3):
			var step := 1 if coarse == 0 else 2
			for i in range(0, around, step):
				out.face(grid[last][i], grid[last][(i + step) % around], hub, coarse)
	if near:
		_features(out, woman)
	out.smooth()
	return out


## What there are no rows for: the lips, the balls of the eyes, the corners of the mouth, the
## groove over it, the hollow under the cheekbone and the throat.
static func _features(out: RefCounted, woman: bool) -> void:
	out.swell(0, Vector3(0.0315, 1.6430, -0.0745), Vector3(0.0125, 0.0085, 0.020), Vector3(0, 0, -0.0045))
	out.swell(0, Vector3(0.0, 1.5835, -0.090), Vector3(0.0150, 0.0042, 0.018), Vector3(0, 0, -0.0016 if not woman else -0.0022))
	out.swell(0, Vector3(0.0, 1.5735, -0.090), Vector3(0.0135, 0.0045, 0.018), Vector3(0, 0, -0.0020 if not woman else -0.0030))
	out.swell(0, Vector3(0.0, 1.5645, -0.086), Vector3(0.0180, 0.0040, 0.018), Vector3(0, 0, 0.0022))
	out.swell(0, Vector3(0.0260, 1.5780, -0.080), Vector3(0.0060, 0.0060, 0.015), Vector3(0, 0, 0.0022))
	out.swell(0, Vector3(0.0165, 1.6030, -0.088), Vector3(0.0050, 0.0055, 0.014), Vector3(0.0012, 0, -0.0024))
	if not woman:
		out.swell(0, Vector3(0.0, 1.488, -0.036), Vector3(0.012, 0.013, 0.02), Vector3(0, 0, -0.0045))


static func ears(near: bool, part: float) -> RefCounted:
	var out := Loft.new()
	out.note = 1.0 if near else 0.0
	for side: float in [-1.0, 1.0]:
		out.tube(EAR if near else [EAR[0], EAR[2], EAR[3]], 8 if near else 5, part, TRUNK, {"side": side, "low": "round" if near else "", "high": "round", "sets": 1})
	out.smooth()
	return out


static func scarf(near: bool, part: float) -> RefCounted:
	var out := Loft.new()
	out.note = 1.0 if near else 0.0
	out.tube(Loft.finer(HIJAB) if near else Loft.fewer(HIJAB), 24 if near else ROUND_FAR, part, TRUNK, {"low": "hollow", "high": "round", "least": 8})
	# (Its edge goes up over the shoulders, and comes down to a corner before and behind: person.gdshader's scarf_ends.)
	for i in out.points.size():
		var at: Vector3 = out.points[i]
		if at.y < 1.44:
			at.y += (0.050 * smoothstep(0.08, 0.20, absf(at.x)) - 0.030 * exp(-pow(at.x / 0.07, 2.0))) * smoothstep(1.44, 1.33, at.y)
			out.points[i] = at
	if near:
		# (It falls in folds from the chin, and crosses over on the chest.)
		for i in out.points.size():
			var p: Vector3 = out.points[i]
			var low := smoothstep(1.53, 1.42, p.y) if p.z < 0.0 else smoothstep(1.61, 1.46, p.y)
			if low > 0.0:
				var round_it := atan2(p.x, -p.z)
				var fold := 0.0068 * sin(round_it * 8.0 + p.y * 16.0) + 0.002 * sin(round_it * 3.0 - p.y * 34.0)
				out.points[i] = p + Vector3(sin(round_it), 0.0, -cos(round_it)) * fold * low
		out.swell(0, Vector3(0.0, 1.420, -0.110), Vector3(0.050, 0.070, 0.05), Vector3(0, 0, -0.010), false)
	out.smooth()
	return out


static func hat(which: String, near: bool, cloth: float, dark: float) -> RefCounted:
	var out := Loft.new()
	out.note = 1.0 if near else 0.0
	for part: Array in HATS[which]:
		var rows: Array = part[0]
		out.tube(Loft.finer(rows) if near and rows.size() > 3 else rows, ROUND if near else 12, cloth if part[1] == "cloth" else dark, TRUNK, (part[2] as Dictionary).merged({"least": 6}))
	out.smooth()
	return out


# --- Glasses ---------------------------------------------------------------------------------

## Rims, a bridge and the temples, before the eyes; the lenses only where they are dark.
static func glasses(which: String, dark: bool, near: bool, frame: float, pane: float) -> RefCounted:
	var lens: Array = LENSES[which]
	var out := Loft.new()
	var one: bool = lens[0] > 0.05  # (a single one, right across)
	if not near:
		_glasses_afar(out, lens, one, dark, frame, pane)
		return out
	for side: float in ([0.0] if one else [-1.0, 1.0]):
		var rim := PackedVector3Array()
		for k in 16:
			var turn := TAU * k / 16.0
			var x: float = signf(cos(turn)) * pow(absf(cos(turn)), lens[2]) * lens[0] + side * 0.031
			var y: float = signf(sin(turn)) * pow(absf(sin(turn)), lens[2]) * lens[1] + 1.6440
			rim.append(Vector3(x, y, _before_the_eyes(x)))
		_wire(out, rim, 0.0034, frame, true)
		if dark:
			for i in range(1, rim.size() - 1, 2):
				_quad(out, [rim[0], rim[i], rim[i + 1], rim[mini(i + 2, rim.size() - 1)]], Vector3.FORWARD, pane)
		if side != 0.0:
			var aside := side * (0.031 + float(lens[0]))
			_wire(out, PackedVector3Array([Vector3(aside, 1.650, _before_the_eyes(aside)), Vector3(side * 0.0770, 1.650, -0.030), Vector3(side * 0.0790, 1.648, 0.012)]), 0.0034, frame, false)
		else:
			for way: float in [-1.0, 1.0]:
				_wire(out, PackedVector3Array([Vector3(way * 0.060, 1.648, _before_the_eyes(0.060)), Vector3(way * 0.0775, 1.648, -0.030), Vector3(way * 0.0790, 1.648, 0.012)]), 0.0044, frame, false)
	if not one:
		_wire(out, PackedVector3Array([Vector3(-0.031 + lens[0], 1.6490, -0.1005), Vector3(0.0, 1.6520, -0.1035), Vector3(0.031 - lens[0], 1.6490, -0.1005)]), 0.0032, frame, false)
	return out


## From a few steps away: flat rims, or panes, and a temple at each side.
static func _glasses_afar(out: RefCounted, lens: Array, one: bool, dark: bool, frame: float, pane: float) -> void:
	for side: float in ([0.0] if one else [-1.0, 1.0]):
		var edge := func(k: int, more: float) -> Vector3:
			var turn := TAU * (k + 0.5) / 8.0
			var x: float = signf(cos(turn)) * pow(absf(cos(turn)), lens[2]) * (float(lens[0]) + more) + side * 0.031
			return Vector3(x, signf(sin(turn)) * pow(absf(sin(turn)), lens[2]) * (float(lens[1]) + more) + 1.6440, _before_the_eyes(x))
		if dark:
			for pair: Array in [[0, 1, 2, 3], [0, 3, 4, 7], [4, 5, 6, 7]]:
				_quad(out, pair.map(func(k: int) -> Vector3: return edge.call(k, 0.002)), Vector3.FORWARD, pane)
		else:
			for k in 8:
				_quad(out, [edge.call(k, -0.002), edge.call(k + 1, -0.002), edge.call(k + 1, 0.002), edge.call(k, 0.002)], Vector3.FORWARD, frame)
	for side: float in [-1.0, 1.0]:
		var aside := side * (0.031 + float(lens[0]) if not one else 0.060)
		_quad(out, [Vector3(aside, 1.6515, _before_the_eyes(aside)), Vector3(side * 0.0795, 1.6515, 0.012), Vector3(side * 0.0795, 1.6475, 0.012), Vector3(aside, 1.6475, _before_the_eyes(aside))], Vector3(side, 0, -0.2).normalized(), frame)


static func _before_the_eyes(x: float) -> float:
	return -0.1020 + 4.6 * x * x


## A wire through some places, square and small.
static func _wire(out: RefCounted, through: PackedVector3Array, thick: float, part: float, closed: bool) -> void:
	var count := through.size()
	var half := thick * 0.5
	for i in (count if closed else count - 1):
		var a := through[i]
		var b := through[(i + 1) % count]
		var along := (b - a).normalized()
		var up := along.cross(Vector3.BACK if absf(along.z) < 0.7 else Vector3.UP).normalized() * half
		var aside := along.cross(up).normalized() * half
		var round_it: Array[Vector3] = [up, aside, -up, -aside]
		for k in 4:
			var way := (round_it[k] + round_it[(k + 1) % 4]).normalized()
			_quad(out, [a + round_it[k], b + round_it[k], b + round_it[(k + 1) % 4], a + round_it[(k + 1) % 4]], way, part)


## Four corners that go with the head, facing `way` whichever way round they are given.
static func _quad(out: RefCounted, corners: Array, way: Vector3, part: float) -> void:
	var held := Loft.hold(TRUNK, 2.0)
	var first := 0
	for k in 4:
		var n: int = out.point(corners[k], part, 1.0, held)
		first = n if k == 0 else first
		out.normals.append(way)
	var right: bool = (corners[2] - corners[0]).cross(corners[1] - corners[0]).dot(way) >= 0.0
	for coarse in 2:
		if right:
			out.face(first, first + 1, first + 2, coarse)
			out.face(first, first + 2, first + 3, coarse)
		else:
			out.face(first, first + 2, first + 1, coarse)
			out.face(first, first + 3, first + 2, coarse)
