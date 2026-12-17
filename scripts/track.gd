class_name Track
extends RefCounted
## The circuit being raced on. Everywhere off its road is rough ground.

const CIRCUITS := "res://data/circuits.json"
const HALF_WIDTH := 7.5
const PIT_HALF_WIDTH := 4.0
## The track in front of the garage, for test drives. It has the garage's origin.
const TEST := "Test track"
## The garage's floor, and that with the drive out to the pit lane.
const GARAGE := Rect2(-8.25, -8.25, 16.5, 16.5)
const DRIVE := Rect2(-4.5, -8.25, 9.0, 37.0)
## Enough that cutting across the grass misses one.
const SECTORS := 16

static var name: String
## The circuit picked to race on.
static var chosen: String
## The middle of the road, from the start line and in the racing direction. Its X is
## the world's X and its Y is the world's Z.
static var line: Curve2D
## The middle of the pit lane, or null if there is none.
static var pit: Curve2D
static var scenery: Array
## The edge of the sea or a lake, as X and Z. Empty if there is none.
static var water: PackedVector2Array
## A patch of ground where figures stroll about, if there is one.
static var bystanders: Dictionary


static func _static_init() -> void:
	use(names()[0])


## The circuits to race on.
static func names() -> Array:
	return _circuits().keys().filter(func(circuit: String) -> bool: return circuit != TEST)


## Each corner is a point and the radius of the bend that rounds it off.
static func use(circuit: String) -> void:
	name = circuit
	if circuit != TEST:
		chosen = circuit
	scenery = _circuits()[circuit].scenery
	bystanders = _circuits()[circuit].get("bystanders", {})
	water = PackedVector2Array(_circuits()[circuit].get("water", []).map(_point))
	var corners: Array = _circuits()[circuit].corners
	line = _curve(corners)
	line.add_point(_point(corners[0]))
	pit = _curve(_circuits()[circuit].pit) if _circuits()[circuit].has("pit") else null


static func _curve(corners: Array) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 0.5
	for i in corners.size():
		var here := _point(corners[i])
		var back := here.direction_to(_point(corners[i - 1]))
		var on := here.direction_to(_point(corners[(i + 1) % corners.size()]))
		var radius: float = corners[i][2]
		if radius == 0.0:
			curve.add_point(here)
			continue
		var turn := PI - absf(back.angle_to(on))
		var reach := radius * tan(turn / 2.0)
		var handle := radius * 4.0 / 3.0 * tan(turn / 4.0)
		curve.add_point(here + back * reach, Vector2.ZERO, -back * handle)
		curve.add_point(here + on * reach, -on * handle, Vector2.ZERO)
	return curve


static func length() -> float:
	return line.get_baked_length()


## A point some metres past the start line and to the left of the middle, facing the
## racing direction (along +Z).
static func at(metres: float, left := 0.0) -> Transform3D:
	return on(line, fposmod(metres, length()), left)


## The same, for any curve and a distance that is on it.
static func on(curve: Curve2D, offset: float, left: float) -> Transform3D:
	var here := curve.sample_baked(offset)
	# Nothing is past the far end, so look back from there.
	var from := minf(offset, curve.get_baked_length() - 0.5)
	var ahead := curve.sample_baked(from).direction_to(curve.sample_baked(from + 0.5))
	var facing := Basis.looking_at(Vector3(ahead.x, 0, ahead.y), Vector3.UP, true)
	return Transform3D(facing, Vector3(here.x, 0, here.y) + facing.x * left)


static func is_tarmac(where: Vector3) -> bool:
	return from_middle(where) <= HALF_WIDTH or is_pit(where)


## Whether a point is on the pit lane, the drive or the garage's floor between them.
static func is_pit(where: Vector3) -> bool:
	if pit == null:
		return false
	var point := Vector2(where.x, where.z)
	return DRIVE.has_point(point) or pit.get_closest_point(point).distance_to(point) <= PIT_HALF_WIDTH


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
