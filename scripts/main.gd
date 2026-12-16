extends Node3D

## Just behind the start line, which is at z = 0.
const START := Vector3(30, 0, -4)
const CONES_PER_SIDE := 36
const BEST_LAPS := "user://best_laps.cfg"
const SECONDS_OFF_TRACK := 5.0

var car: Car
var laps := LapTimer.new()
var _best_laps := ConfigFile.new()
var _off_track_for := 0.0
## Where the car last was on the track.
var _left_at := START

@onready var _camera: ChaseCamera = $Camera
@onready var _label: Label = $HUD/Label
@onready var _warning: Label = $HUD/Warning


func _ready() -> void:
	var ground: ShaderMaterial = $Ground/Mesh.mesh.material
	ground.set_shader_parameter("oval", Track.OVAL)
	ground.set_shader_parameter("half_width", Track.HALF_WIDTH)
	for i in CONES_PER_SIDE:
		var angle := TAU * i / CONES_PER_SIDE
		for edge: float in [-Track.HALF_WIDTH, Track.HALF_WIDTH]:
			_add_cone(Vector3(cos(angle) * (Track.OVAL.x + edge), 0.4, sin(angle) * (Track.OVAL.y + edge)))
	_spawn(START, Vector3.BACK)
	_best_laps.load(BEST_LAPS)
	laps.best = _best_laps.get_value("laps", car.data.name, 0.0)
	_camera.global_position = START + Vector3(0, 3, -6)


func _process(_delta: float) -> void:
	_label.text = "%s\n%d km/h\n\nLap: %s\nLast: %s\nBest: %s\n\nWASD: drive\nEsc: garage" % [
		car.data.name, absf(car.forward_speed()) * 3.6,
		_lap_text(laps.current), _lap_text(laps.last), _lap_text(laps.best)]


func _physics_process(delta: float) -> void:
	_return_to_track(delta)
	if laps.step(car.global_position, delta) and laps.last == laps.best:
		_best_laps.set_value("laps", car.data.name, laps.best)
		_best_laps.save(BEST_LAPS)


func _return_to_track(delta: float) -> void:
	if Track.is_tarmac(car.global_position):
		_off_track_for = 0.0
		_left_at = car.global_position
	else:
		_off_track_for += delta
	if _off_track_for >= SECONDS_OFF_TRACK:
		_off_track_for = 0.0
		var middle := Track.nearest_middle(_left_at)
		car.place(middle.origin, middle.basis.z)
	_warning.visible = _off_track_for > 0.0
	_warning.text = "Return to track: %d" % ceili(SECONDS_OFF_TRACK - _off_track_for)


func _lap_text(seconds: float) -> String:
	if seconds == 0.0:
		return "-"
	if seconds == INF:
		return "missed a corner"
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("to_garage"):
		get_tree().change_scene_to_file("res://scenes/garage.tscn")


func _spawn(where: Vector3, heading: Vector3) -> void:
	car = Car.new(LdrLoader.load_car(Garage.car_path))
	add_child(car)
	car.place(where, heading)
	_camera.target = car


func _add_cone(where: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.ORANGE_RED
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.3
	mesh.height = 0.8
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_convex_shape()
	var cone := RigidBody3D.new()
	cone.mass = 2.0
	cone.position = where
	cone.add_child(visual)
	cone.add_child(collision)
	add_child(cone)
