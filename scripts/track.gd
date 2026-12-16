class_name Track
extends RefCounted
## The tarmac oval. Everywhere else is rough ground.

## Half-lengths of the oval's centre line, in metres.
const OVAL := Vector2(30, 45)
const HALF_WIDTH := 5.0
## Enough that cutting across the grass misses one.
const SECTORS := 16


static func is_tarmac(where: Vector3) -> bool:
	var point := Vector2(where.x, where.z)
	var edge := Vector2.ONE * HALF_WIDTH
	return (point / (OVAL + edge)).length() <= 1.0 and (point / (OVAL - edge)).length() >= 1.0


## Which sector a point is in, counted from the start line in the racing direction.
static func sector(where: Vector3) -> int:
	var angle := fposmod(atan2(where.z / OVAL.y, where.x / OVAL.x), TAU)
	return mini(int(angle / TAU * SECTORS), SECTORS - 1)


## The point in the middle of the track nearest to a position, facing the racing
## direction (along +Z).
static func nearest_middle(where: Vector3) -> Transform3D:
	var nearest := Transform3D(Basis.IDENTITY, Vector3.INF)
	for i in 720:
		var angle := TAU * i / 720.0
		var point := Vector3(cos(angle) * OVAL.x, 0, sin(angle) * OVAL.y)
		if point.distance_squared_to(where) < nearest.origin.distance_squared_to(where):
			var ahead := Vector3(-sin(angle) * OVAL.x, 0, cos(angle) * OVAL.y)
			nearest = Transform3D(Basis.looking_at(ahead, Vector3.UP, true), point)
	return nearest
