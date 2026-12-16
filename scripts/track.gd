class_name Track
extends RefCounted
## The tarmac oval. Everywhere else is rough ground.

## Half-lengths of the oval's centre line, in metres.
const OVAL := Vector2(30, 45)
const HALF_WIDTH := 5.0


static func is_tarmac(where: Vector3) -> bool:
	var point := Vector2(where.x, where.z)
	var edge := Vector2.ONE * HALF_WIDTH
	return (point / (OVAL + edge)).length() <= 1.0 and (point / (OVAL - edge)).length() >= 1.0
