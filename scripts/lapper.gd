class_name Lapper
extends Node3D
## A rival going round the test track while a car is being built. Only drawn: nothing can
## hit it, and it never leaves its lane.

const ACCELERATION := 5.0

var _lane: float
var _pace: float
var _along: float
var _speed := 0.0
var _height := 0.0
## The radius of each wheel.
var _wheels: Dictionary[Node3D, float] = {}


func _init(rival: int) -> void:
	_lane = Racer.GRID[rival][0]
	_along = -Racer.GRID[rival][1]
	_pace = Racer.GRID[rival][2]
	var data := LdrLoader.load_car(Racer.FOLDER + DirAccess.get_files_at(Racer.FOLDER)[rival])
	var on_wheels: Array[CarData.Part] = []
	for wheel in data.wheels:
		on_wheels.append_array(wheel.parts)
		_height = maxf(_height, wheel.radius - wheel.position.y)
		var hub := Node3D.new()
		hub.position = wheel.position
		for part in wheel.parts:
			var visual := PartVisual.new(part)
			visual.position -= wheel.position
			hub.add_child(visual)
		add_child(hub)
		_wheels[hub] = wheel.radius
	for part in data.parts:
		if part not in on_wheels:
			add_child(PartVisual.new(part))
	add_to_group(Figure.WATCHED)


func _process(delta: float) -> void:
	_speed = move_toward(_speed, Racer.speed_at(_along) * _pace, ACCELERATION * delta)
	_along += _speed * delta
	transform = Track.at(_along, _lane).translated(Vector3.UP * _height)
	for hub in _wheels:
		hub.rotate_x(_speed * delta / _wheels[hub])
