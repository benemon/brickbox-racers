class_name MiniMap
extends Control
## The circuit from above, with a dot for each car. North is up.

const MARGIN := 18.0
const DOT := 7.0

## The cars to show, and the colour of each one's dot.
var cars: Dictionary[Car, Color] = {}
var _outline := PackedVector2Array()
var _pit := PackedVector2Array()
## From metres to the map.
var _to_map := Transform2D()


func _ready() -> void:
	var road := Track.line.get_baked_points()
	var pit := Track.pit.get_baked_points() if Track.pit else PackedVector2Array()
	var bounds := Rect2(road[0], Vector2.ZERO)
	if Track.pit:
		bounds = bounds.merge(Track.GARAGE)
	for point in road + pit:
		bounds = bounds.expand(point)
	var zoom := (size.x - MARGIN * 2.0) / maxf(bounds.size.x, bounds.size.y)
	_to_map = Transform2D(0.0, Vector2.ONE * zoom, 0.0, size / 2.0 - bounds.get_center() * zoom)
	_outline = _to_map * road
	_pit = _to_map * pit


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.15, 0.25, 0.6))
	if not _pit.is_empty():
		draw_polyline(_pit, Color.BLACK, 7.0, true)
		draw_polyline(_pit, Color.WHITE, 3.0, true)
		draw_rect(_to_map * Track.GARAGE, Color.FIREBRICK)
	draw_polyline(_outline, Color.BLACK, 10.0, true)
	draw_polyline(_outline, Color.WHITE, 6.0, true)
	if Track.arena == 0.0:
		var across := Track.at(0.0).basis.x * Track.HALF_WIDTH * 1.8
		var start := Vector2(across.x, across.z)
		var line := Track.line.get_point_position(0)
		draw_line(_to_map * (line - start), _to_map * (line + start), Color.BLACK, 4.0)
	# The player's car is listed first, and drawn last so that it is never hidden.
	var listed := cars.keys()
	listed.reverse()
	for car: Car in listed:
		var at := on_map(car.global_position)
		draw_circle(at, DOT + 2.0, Color.BLACK, true, -1.0, true)
		draw_circle(at, DOT, cars[car], true, -1.0, true)


func on_map(where: Vector3) -> Vector2:
	return _to_map * Vector2(where.x, where.z)
