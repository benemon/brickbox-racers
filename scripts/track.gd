class_name Track
extends RefCounted
## The circuit being raced on. Everywhere off its road is rough ground.

const CIRCUITS := "res://data/circuits.json"
const HALF_WIDTH := 7.5
## Enough that cutting across the grass misses one.
const SECTORS := 16

static var name: String
## The middle of the road, from the start line and in the racing direction. Its X is
## the world's X and its Y is the world's Z.
static var line: Curve2D
static var scenery: Array
## The edge of the sea or a lake, as X and Z. Empty if there is none.
static var water: PackedVector2Array
## A patch of ground where figures stroll about, if there is one.
static var bystanders: Dictionary


static func _static_init() -> void:
	use(names()[0])


static func names() -> Array:
	return _circuits().keys()


## Each corner is a point and the radius of the bend that rounds it off.
static func use(circuit: String) -> void:
	name = circuit
	scenery = _circuits()[circuit].scenery
	bystanders = _circuits()[circuit].get("bystanders", {})
	water = PackedVector2Array(_circuits()[circuit].get("water", []).map(_point))
	line = Curve2D.new()
	line.bake_interval = 0.5
	var corners: Array = _circuits()[circuit].corners
	for i in corners.size():
		var here := _point(corners[i])
		var back := here.direction_to(_point(corners[i - 1]))
		var on := here.direction_to(_point(corners[(i + 1) % corners.size()]))
		var radius: float = corners[i][2]
		if radius == 0.0:
			line.add_point(here)
			continue
		var turn := PI - absf(back.angle_to(on))
		var reach := radius * tan(turn / 2.0)
		var handle := radius * 4.0 / 3.0 * tan(turn / 4.0)
		line.add_point(here + back * reach, Vector2.ZERO, -back * handle)
		line.add_point(here + on * reach, -on * handle, Vector2.ZERO)
	line.add_point(_point(corners[0]))


static func length() -> float:
	return line.get_baked_length()


## A point some metres past the start line and to the left of the middle, facing the
## racing direction (along +Z).
static func at(metres: float, left := 0.0) -> Transform3D:
	var offset := fposmod(metres, length())
	var here := line.sample_baked(offset)
	# The line's two ends are the same place, so look back from the far one.
	var from := minf(offset, length() - 0.5)
	var ahead := line.sample_baked(from).direction_to(line.sample_baked(from + 0.5))
	var facing := Basis.looking_at(Vector3(ahead.x, 0, ahead.y), Vector3.UP, true)
	return Transform3D(facing, Vector3(here.x, 0, here.y) + facing.x * left)


static func is_tarmac(where: Vector3) -> bool:
	return from_middle(where) <= HALF_WIDTH


static func from_middle(where: Vector3) -> float:
	var point := Vector2(where.x, where.z)
	return line.get_closest_point(point).distance_to(point)


## Which sector a distance past the start line is in.
static func sector(metres: float) -> int:
	return mini(int(metres / length() * SECTORS), SECTORS - 1)


## The point in the middle of the track nearest to a position, facing the racing
## direction (along +Z).
static func nearest_middle(where: Vector3) -> Transform3D:
	return at(along(where))


## How far past the start line the nearest point on the track is, in metres.
static func along(where: Vector3) -> float:
	return line.get_closest_offset(Vector2(where.x, where.z))


static func _point(corner: Array) -> Vector2:
	return Vector2(corner[0], corner[1])


static func _circuits() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CIRCUITS))
