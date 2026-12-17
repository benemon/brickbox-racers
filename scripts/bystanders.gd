class_name Bystanders
extends Node3D
## Figures who stroll about a round patch of ground by the track until something
## hits them.

var walkers: Array[Walker] = []
var _radius: float
## The way to face to watch the track.
var _to_track: float


func _init(patch: Dictionary) -> void:
	transform = Track.at(patch.at, patch.side)
	_radius = patch.radius
	_to_track = -signf(patch.side) * PI / 2.0
	for i in patch.models.size():
		var walker := Walker.new(patch.models[i] + ".ldr")
		var at := Vector2.from_angle(TAU * i / patch.models.size()) * _radius * 0.6
		walker.position = Vector3(at.x, 0, at.y)
		walker.rotation.y = _to_track
		_wait(walker)
		walker.fall_when_hit(walkers)
		walkers.append(walker)
		add_child(walker)


func _process(delta: float) -> void:
	for walker in walkers:
		var watched := walker.nearest_watched()
		if watched and walker.route.is_empty() \
				and walker.global_position.distance_to(watched.global_position) < Spectator.CHEERING:
			var to := walker.to_local(watched.global_position)
			walker.gaze = clampf(atan2(to.x, to.z), -Figure.WATCHING_TURN, Figure.WATCHING_TURN)
			walker.facing = _to_track
			walker.job = Walker.Job.WAVE
			walker.seconds_left = 1.0
		if walker.route.is_empty() and walker.seconds_left <= 0.0:
			_wait(walker)
			var to := Vector2.from_angle(randf() * TAU) * _radius * sqrt(randf())
			if _is_clear(walker, to):
				walker.route = [to]
		walker.move(delta)


func _wait(walker: Walker) -> void:
	walker.seconds_left = randf_range(2.0, 8.0)
	walker.facing = _to_track + randf_range(-1.0, 1.0)
	walker.job = [Walker.Job.WATCH, Walker.Job.WATCH, Walker.Job.WAVE].pick_random()


## Whether a straight walk keeps clear of where the others are and are going.
func _is_clear(walker: Walker, to: Vector2) -> bool:
	return walkers.all(func(other: Walker) -> bool:
		var goal := other.floor_point() if other.route.is_empty() else other.route[-1]
		var gap := Geometry2D.get_closest_points_between_segments(
				walker.floor_point(), to, other.floor_point(), goal)
		return other == walker or gap[0].distance_to(gap[1]) > Crowd.RADIUS * 2.0)
