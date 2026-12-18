class_name Airflow
extends RefCounted
## Works out how hard the air pushes back on a car from the shape of its parts, as the
## air meets them from the front and leaves them at the back. LDraw axes, in LDU.

## The side of the squares a car's front and back are measured in.
const CELL := 4.0
## How far apart, in squares, the depths are taken that give a surface its slope.
const REACH := 3
## Surfaces further apart than this in depth are separate, not one slope.
const STEP := 44.0
## The shares of the drag made where the air meets the car and where it leaves.
const FRONT := 0.65
const BACK := 0.35

## The nearest and furthest depth in each square of a part, by its ID and the way it is turned.
static var _shapes: Dictionary[String, Dictionary] = {}


## Square metres of flat wall that would drag as much as these parts.
static func drag_area(parts: Array[CarData.Part]) -> float:
	var front: Dictionary[Vector2i, float] = {}
	var back: Dictionary[Vector2i, float] = {}
	for part in parts:
		var shape := _shape(part)
		var origin := part.placement.origin
		var shift := Vector2i((Vector2(origin.x, origin.y) / CELL).round())
		for square: Vector2i in shape:
			var depths: Vector2 = shape[square]
			var at := square + shift
			front[at] = minf(front.get(at, INF), depths.x + origin.z)
			back[at] = maxf(back.get(at, -INF), depths.y + origin.z)
	var total := 0.0
	for at in front:
		total += FRONT * _facing(front, at) + BACK * _facing(back, at)
	return total * (CELL * LdrLoader.METRES_PER_LDU) ** 2


## How squarely the surface in a square faces along the car: 1 for a flat wall, less
## the more it slopes.
static func _facing(depths: Dictionary[Vector2i, float], at: Vector2i) -> float:
	var slope := Vector2.ZERO
	for axis in 2:
		var along := Vector2i(REACH, 0) if axis == 0 else Vector2i(0, REACH)
		var ends: PackedFloat32Array = []
		for side: int in [-1, 1]:
			var depth: float = depths.get(at + along * side, INF)
			if absf(depth - depths[at]) < STEP:
				ends.append((depth - depths[at]) * side)
		for end in ends:
			slope[axis] += end / (REACH * CELL * ends.size())
	return 1.0 / (1.0 + slope.length_squared())


static func _shape(part: CarData.Part) -> Dictionary:
	var turned := part.placement.basis
	var key := "%s %s" % [part.id, Vector3i((turned.x * 100.0).round()) + Vector3i((turned.y * 100.0).round()) * 1000]
	if _shapes.has(key):
		return _shapes[key]
	var shape: Dictionary[Vector2i, Vector2] = {}
	var model := LDrawLibrary.model(part.id) if LDrawLibrary.is_installed() else null
	if model == null or model.triangles.is_empty():
		# Without its model a part is the boxes the catalogue gives it.
		for box in Build.solids(part):
			box.position -= part.placement.origin
			for x in range(roundi(box.position.x / CELL), roundi(box.end.x / CELL)):
				for y in range(roundi(box.position.y / CELL), roundi(box.end.y / CELL)):
					_add(shape, Vector2i(x, y), box.position.z)
					_add(shape, Vector2i(x, y), box.end.z)
	else:
		for code in model.triangles:
			var corners: PackedVector3Array = Transform3D(turned, Vector3.ZERO) * model.triangles[code]
			for i in range(0, corners.size(), 3):
				_add_triangle(shape, corners[i], corners[i + 1], corners[i + 2])
	_shapes[key] = shape
	return shape


static func _add_triangle(shape: Dictionary[Vector2i, Vector2], a: Vector3, b: Vector3, c: Vector3) -> void:
	var across := (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
	if absf(across) < 0.01:
		return
	for x in range(floori(minf(a.x, minf(b.x, c.x)) / CELL), ceili(maxf(a.x, maxf(b.x, c.x)) / CELL)):
		for y in range(floori(minf(a.y, minf(b.y, c.y)) / CELL), ceili(maxf(a.y, maxf(b.y, c.y)) / CELL)):
			var point := (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL
			var to_b := ((point.x - a.x) * (c.y - a.y) - (c.x - a.x) * (point.y - a.y)) / across
			var to_c := ((b.x - a.x) * (point.y - a.y) - (point.x - a.x) * (b.y - a.y)) / across
			if to_b >= 0.0 and to_c >= 0.0 and to_b + to_c <= 1.0:
				_add(shape, Vector2i(x, y), a.z + (b.z - a.z) * to_b + (c.z - a.z) * to_c)


static func _add(shape: Dictionary[Vector2i, Vector2], square: Vector2i, depth: float) -> void:
	var depths: Vector2 = shape.get(square, Vector2(INF, -INF))
	shape[square] = Vector2(minf(depths.x, depth), maxf(depths.y, depth))
