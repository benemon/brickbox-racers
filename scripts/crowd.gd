class_name Crowd
extends Node3D
## Ready-made drivers who wander about the garage and find jobs to do. Nothing the
## player does disturbs them.

const COUNT := 5
const CELL := 0.25
## The floor they may use: the garage and the drive, in metres.
const FLOOR := Rect2(-8.25, -8.25, 16.5, 23.5)
const DRIVE_HALF_WIDTH := 4.2
const FRONT_WALL := 8.0
## How far a figure reaches from its middle, with its arms out in front.
const RADIUS := 0.57
## What stands between these heights is in the way.
const ANKLE := 0.08
const HAT := 1.6
## The floor kept clear around the lift, and around a car too big for that.
const LIFT_CLEARANCE := Vector2(2.4, 2.8)
const CAR_CLEARANCE := 0.3

## Where there is something to do: the floor point, which way to face, and the job.
static var _stations: Array[Array] = [
	[Vector2(-2.0, -7.0), PI, Walker.Job.HAMMER],
	[Vector2(0.0, -7.0), PI, Walker.Job.REACH],
	[Vector2(2.0, -7.0), PI, Walker.Job.HAMMER],
	[Vector2(-4.5, -7.0), PI, Walker.Job.REACH],
	[Vector2(4.5, -7.0), PI, Walker.Job.REACH],
	[Vector2(-6.25, -3.75), -PI / 2, Walker.Job.HAMMER],
	[Vector2(-6.75, 3.5), -PI / 2, Walker.Job.REACH],
	[Vector2(-6.75, 5.5), -PI / 2, Walker.Job.REACH],
	[Vector2(6.75, 0.0), PI / 2, Walker.Job.WATCH],
	[Vector2(6.75, -4.0), PI / 2, Walker.Job.REACH],
	[Vector2(-3.75, 0.0), PI / 2, Walker.Job.WATCH],
	[Vector2(3.75, -1.0), -PI / 2, Walker.Job.WATCH],
	[Vector2(-2.0, 12.0), 0.0, Walker.Job.WAVE],
	[Vector2(2.5, 13.5), 0.4, Walker.Job.WATCH],
	[Vector2(-3.5, 14.5), -0.4, Walker.Job.WATCH],
]

var walkers: Array[Walker] = []
var _grid := AStarGrid2D.new()
var _car := Rect2()


func _ready() -> void:
	if not LDrawLibrary.is_installed():
		return
	_grid.region = Rect2i((FLOOR.position / CELL).round(), (FLOOR.size / CELL).round())
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	_block(FLOOR.grow(CELL), false)
	_mark_obstacles()

	var ids := Array(DirAccess.get_files_at(LDrawLibrary.DRIVERS))
	ids.shuffle()
	var starts := _stations.duplicate()
	starts.shuffle()
	for id: String in ids.slice(0, COUNT):
		var walker := Walker.new(id)
		var start: Array = starts.pop_back()
		while not _is_free(start[0], walker):
			start = starts.pop_back()
		walker.position = Vector3(start[0].x, 0, start[0].y)
		walker.rotation.y = start[1]
		_give_job(walker, start)
		walker.fall_when_hit(walkers)
		walkers.append(walker)
		add_child(walker)


func _process(delta: float) -> void:
	for walker in walkers:
		if not walker.route.is_empty() and _grid.is_point_solid(_cell(walker.route[0])):
			walker.route = []
			walker.seconds_left = 0.0
		if walker.route.is_empty() and walker.seconds_left <= 0.0:
			_send(walker)
		walker.move(delta)


## The car's box, in metres, whenever it changes.
func car_grew(box: AABB) -> void:
	_car = Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(CAR_CLEARANCE)
	_mark_obstacles()


func _give_job(walker: Walker, station: Array) -> void:
	walker.facing = station[1]
	walker.job = station[2]
	walker.seconds_left = randf_range(4.0, 14.0)


## Sends a walker to a free station by a route that nobody else is using.
func _send(walker: Walker) -> void:
	var taken: Array[Vector2i] = []
	for other in walkers:
		if other != walker:
			for point in _points(other):
				_block_around(point, taken)
	var station: Array = _stations.pick_random()
	var path := PackedVector2Array()
	if _grid.is_point_solid(_cell(walker.floor_point())):
		path = _way_out(walker.floor_point())
	elif not _grid.is_point_solid(_cell(station[0])):
		path = _grid.get_point_path(_cell(walker.floor_point()), _cell(station[0]))
	for cell in taken:
		_grid.set_point_solid(cell, false)
	if path.is_empty():
		walker.seconds_left = randf_range(0.5, 2.0)
		return
	walker.route = path
	if path[-1].is_equal_approx(Vector2(_cell(station[0])) * CELL):
		_give_job(walker, station)
	else:
		walker.job = Walker.Job.WATCH
		walker.seconds_left = 1.0


## Straight to the nearest clear floor, for a walker the car has grown around.
func _way_out(from: Vector2) -> PackedVector2Array:
	var nearest := Vector2.INF
	for x in range(_grid.region.position.x, _grid.region.end.x):
		for y in range(_grid.region.position.y, _grid.region.end.y):
			var point := Vector2(x, y) * CELL
			if not _grid.is_point_solid(Vector2i(x, y)) and point.distance_to(from) < nearest.distance_to(from):
				nearest = point
	return [nearest] if nearest.is_finite() else []


func _points(walker: Walker) -> PackedVector2Array:
	var points := walker.route.duplicate()
	points.append(walker.floor_point())
	return points


func _is_free(point: Vector2, walker: Walker) -> bool:
	return not _grid.is_point_solid(_cell(point)) and walkers.all(func(other: Walker) -> bool:
			return other == walker or other.floor_point().distance_to(point) > RADIUS * 2.0)


func _mark_obstacles() -> void:
	if _grid.region.size == Vector2i.ZERO:
		return
	_block(FLOOR, false)
	for side: float in [-1.0, 1.0]:
		var outer := DRIVE_HALF_WIDTH if side > 0.0 else FLOOR.position.x
		_block(Rect2(outer, FRONT_WALL, FLOOR.end.x - DRIVE_HALF_WIDTH, FLOOR.end.y - FRONT_WALL))
	for brick: MeshInstance3D in $"../Bricks".get_children():
		var box := brick.transform * brick.mesh.get_aabb()
		if box.end.y > ANKLE and box.position.y < HAT:
			_block(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(RADIUS))
	_block(Rect2(-LIFT_CLEARANCE, LIFT_CLEARANCE * 2.0).merge(_car).grow(RADIUS))


func _block(area: Rect2, solid := true) -> void:
	var from := Vector2i((area.position / CELL).ceil())
	var to := Vector2i((area.end / CELL).floor()) + Vector2i.ONE
	_grid.fill_solid_region(Rect2i(from, to - from).intersection(_grid.region), solid)


## Blocks the cells too close to another walker, and lists those it changed.
func _block_around(point: Vector2, changed: Array[Vector2i]) -> void:
	var reach := ceili(RADIUS * 2.0 / CELL)
	var middle := _cell(point)
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			var cell := middle + Vector2i(x, y)
			if _grid.region.has_point(cell) and not _grid.is_point_solid(cell) \
					and (Vector2(cell) * CELL).distance_to(point) < RADIUS * 2.0:
				_grid.set_point_solid(cell)
				changed.append(cell)


static func _cell(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL).round())
