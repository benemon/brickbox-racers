extends Node3D

## Metres behind the start line.
const START := 4.0
const BEST_LAPS := "user://best_laps.cfg"
const SECONDS_OFF_TRACK := 5.0
const SECONDS_WRECKED := 3.0

var car: Car
var laps := LapTimer.new()
var _best_laps := ConfigFile.new()
var _off_track_for := 0.0
var _wrecked_for := 0.0
var _demolition := Demolition.new()
## Where the car last was on the track.
var _left_at := Vector3.ZERO

@onready var _camera: ChaseCamera = $Camera
@onready var _label: Label = $HUD/Label
@onready var _warning: Label = $HUD/Warning


func _ready() -> void:
	add_child(_demolition)
	# Without the library the studs are unknown, so nothing could hold together.
	if LDrawLibrary.is_installed():
		$Circuit.add_scenery(_demolition)
	var start := Track.at(-START)
	_left_at = start.origin
	_spawn(start.origin, start.basis.z)
	_add_rivals()
	_best_laps.load(BEST_LAPS)
	laps.best = _best_laps.get_value(Track.name, car.data.name, 0.0)
	_camera.global_position = start * Vector3(0, 3, -6)


func _process(_delta: float) -> void:
	_label.text = "%s\n%d km/h\n\nLap: %s\nLast: %s\nBest: %s\n\nWASD: drive\nR: rebuild\nEsc: garage" % [
		car.data.name, absf(car.forward_speed()) * 3.6,
		_lap_text(laps.current), _lap_text(laps.last), _lap_text(laps.best)]


func _physics_process(delta: float) -> void:
	_return_to_track(delta)
	if laps.step(car.global_position, delta) and laps.last == laps.best:
		_best_laps.set_value(Track.name, car.data.name, laps.best)
		_best_laps.save(BEST_LAPS)


func _return_to_track(delta: float) -> void:
	if Track.is_tarmac(car.global_position):
		_off_track_for = 0.0
		_left_at = car.global_position
	else:
		_off_track_for += delta
	_wrecked_for = _wrecked_for + delta if car.is_wrecked() else 0.0
	if _off_track_for >= SECONDS_OFF_TRACK or _wrecked_for >= SECONDS_WRECKED:
		_rebuild()
	_warning.visible = _off_track_for > 0.0 or _wrecked_for > 0.0
	_warning.text = "Return to track: %d" % ceili(SECONDS_OFF_TRACK - _off_track_for)
	if _wrecked_for > 0.0:
		_warning.text = "Rebuild: %d" % ceili(SECONDS_WRECKED - _wrecked_for)


func _rebuild() -> void:
	_off_track_for = 0.0
	_wrecked_for = 0.0
	var middle := Track.nearest_middle(_left_at)
	car.place(middle.origin, middle.basis.z)


func _lap_text(seconds: float) -> String:
	if seconds == 0.0:
		return "-"
	if seconds == INF:
		return "missed a corner"
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("rebuild"):
		_rebuild()
	elif event.is_action_pressed("to_garage"):
		get_tree().change_scene_to_file("res://scenes/garage.tscn")


func _spawn(where: Vector3, heading: Vector3) -> void:
	car = Car.new(LdrLoader.load_car(Garage.car_path))
	add_child(car)
	car.place(where, heading)
	if LDrawLibrary.is_installed():
		_demolition.watch(car)
	_camera.target = car
	$HUD/MiniMap.cars[car] = Color.RED


func _add_rivals() -> void:
	var cars: Array[Car] = [car]
	for i in Racer.count:
		var racer := Racer.new(LdrLoader.load_car(Racer.FOLDER + DirAccess.get_files_at(Racer.FOLDER)[i]))
		racer.cars = cars
		racer.lane = Racer.GRID[i][0]
		racer.along = -Racer.GRID[i][1]
		racer.pace = Racer.GRID[i][2]
		add_child(racer)
		var spot := Track.at(racer.along, racer.lane)
		racer.place(spot.origin, spot.basis.z)
		if LDrawLibrary.is_installed():
			_demolition.watch(racer)
		$HUD/MiniMap.cars[racer] = Racer.GRID[i][3]
		cars.append(racer)
