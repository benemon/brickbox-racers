class_name Main
extends Node3D

enum Mode { RACE, TIME_TRIAL, TEST_DRIVE }

const KEYS := "W, S or triggers: accelerate, brake\nA, D or left stick: steer\nDrag: look\nScroll: up, down\nPinch, Shift-scroll: zoom"
## Metres behind the start line.
const START := 4.0
const SECONDS_OFF_TRACK := 5.0
const SECONDS_WRECKED := 3.0
## The speed that a test drive times the car to, in km/h.
const SPRINT := 50.0
## Slower than this counts as standing still, in km/h.
const STANDING := 1.0
## How long to watch the player cross the line before the podium, or their wreck before
## the other cars.
const SECONDS_TO_PODIUM := 3.0
## How long a new position must last before it shows, so that it does not flicker when
## two cars are side by side.
const SECONDS_IN_POSITION := 0.25
## How long to go slower than this, in km/h, in the garage before building starts again.
## Cars roll a long way, so few stand quite still.
const PARKING := 4.0
const SECONDS_TO_PARK := 0.5
## The way out of the garage, kept clear of figures.
const WAY_OUT := AABB(Vector3(-1.5, 0, -3), Vector3(3, 2, 19))

static var mode := Mode.RACE
static var race_laps := 3

var car: Racer
var laps := LapTimer.new()
## The race, or null if this is not one.
var race: Race
var _results: Results
var _podium: Podium
var _best_laps := ConfigFile.new()
var _off_track_for := 0.0
var _wrecked_for := 0.0
var _demolition := Demolition.new()
## Where the car last was on the track.
var _left_at := Vector3.ZERO
var _notice := ""
var _notice_for := 0.0
var _new_position_for := 0.0
## The best of this test drive: km/h, and seconds from standing to SPRINT.
var _top_speed := 0.0
var _best_sprint := 0.0
## Seconds since the car last stood still, or INF once it has reached SPRINT.
var _sprint := INF
## Whether a test drive has been out of the garage.
var _has_left := false
var _parked_for := 0.0
var _menu: PauseMenu

@onready var _camera: ChaseCamera = $Camera
@onready var _warning: Label = $HUD/Warning
@onready var _position: Label = $HUD/Position


func _enter_tree() -> void:
	Track.use(Track.TEST if mode == Mode.TEST_DRIVE else Track.chosen)


func _ready() -> void:
	Music.silence()
	add_child(_demolition)
	# Without the library the studs are unknown, so nothing could hold together.
	if LDrawLibrary.is_installed():
		$Circuit.add_scenery(_demolition)
	var start := Track.at(-START)
	if mode == Mode.TEST_DRIVE:
		_add_garage()
		start = Transform3D.IDENTITY
	_left_at = start.origin
	car = Racer.new(LdrLoader.load_car(Garage.car_path))
	car.along = -START
	_add_car(car, start, Color.RED)
	_camera.target = car
	_camera.global_position = start * Vector3(0, 3, -6)
	_best_laps.load(SavedGame.folder + SavedGame.BEST_LAPS)
	laps.best = _best_laps.get_value(Track.name, car.data.name, 0.0)
	var buttons: Array[Array] = [
		["Restart", "1", get_tree().reload_current_scene],
		["Garage", "4", get_tree().change_scene_to_file.bind("res://scenes/garage.tscn")],
	]
	if not car.keeps_damage:
		buttons.push_front(["Rebuild", "14", _rebuild])
	_menu = PauseMenu.new(buttons, KEYS)
	add_child(_menu)
	if mode == Mode.RACE:
		_start_race()
	else:
		car.driven_by = Racer.Hands.PLAYER
	$HUD/Lap.visible = race != null
	_position.visible = race != null
	_position.pivot_offset = _position.size / 2.0
	$HUD/Time.visible = mode != Mode.TEST_DRIVE
	$HUD/LapTimes.visible = mode == Mode.TIME_TRIAL
	$HUD/Figures.visible = mode == Mode.TEST_DRIVE


func _process(delta: float) -> void:
	$HUD/Speed.text = "%d km/h" % (absf(car.forward_speed()) * 3.6)
	$HUD/Time.text = "Time: " + time_text(laps.current)
	$HUD/LapTimes.text = "Last: %s\nBest: %s" % [_lap_text(laps.last), _lap_text(laps.best)]
	$HUD/Figures.text = "Top speed: %s\n0 to %d km/h: %s" % ["%d km/h" % _top_speed if _top_speed >= STANDING else "-",
			SPRINT, "%.1f s" % _best_sprint if _best_sprint > 0.0 else "-"]
	if race:
		$HUD/Time.text = "Time: " + time_text(race.times.get(car, maxf(race.clock, 0.0)))
		$HUD/Lap.text = "Lap %d of %d" % [mini(laps.count + 1, race.laps), race.laps]
		_show_position(delta)


func _physics_process(delta: float) -> void:
	_notice_for -= delta
	if car.driven_by == Racer.Hands.PLAYER:
		_return_to_track(delta)
		if mode == Mode.TEST_DRIVE:
			_measure(delta)
			_park(delta)
		else:
			_time_lap(delta)
	if race:
		_run_race()
	elif car.keeps_damage and car.is_wrecked() and _results == null:
		car.driven_by = Racer.Hands.NOBODY
		_show_results("Wrecked")
	_show_warning()


func _time_lap(delta: float) -> void:
	if laps.step(car.global_position, delta) and laps.last == laps.best:
		_best_laps.set_value(Track.name, car.data.name, laps.best)
		_best_laps.save(SavedGame.folder + SavedGame.BEST_LAPS)
	if laps.progress > 0.0:
		car.along = laps.progress
	if laps.last == INF and laps.current == 0.0:
		_say("Missed a corner: lap not counted", 3.0)


func _add_garage() -> void:
	var building: Node3D = load("res://scenes/garage_building.tscn").instantiate()
	# The grass is at the height of the garage's floor.
	building.position.y = 0.005
	building.get_node("Crowd").car_grew(WAY_OUT)
	add_child(building)
	building.get_node("Bricks").make_solid()
	# As in the garage, where the floor would shine too much.
	$Sun.light_specular = 0.1


## Goes back to building once the car stops in the garage.
func _park(delta: float) -> void:
	var is_in := Track.GARAGE.has_point(Vector2(car.global_position.x, car.global_position.z))
	_has_left = _has_left or not is_in
	var is_parked := _has_left and is_in and not car.is_wrecked() and car.linear_velocity.length() * 3.6 < PARKING
	_parked_for = _parked_for + delta if is_parked else 0.0
	if _parked_for >= SECONDS_TO_PARK:
		get_tree().change_scene_to_file("res://scenes/garage.tscn")


func _measure(delta: float) -> void:
	var speed := car.forward_speed() * 3.6
	_top_speed = maxf(_top_speed, speed)
	if absf(speed) < STANDING:
		_sprint = 0.0
		return
	_sprint += delta
	if speed >= SPRINT and _sprint < INF:
		_best_sprint = _sprint if _best_sprint == 0.0 else minf(_best_sprint, _sprint)
		_sprint = INF


func _run_race() -> void:
	if race.clock < 0.0:
		_say(str(ceili(-race.clock)), 0.1)
	elif race.clock < 1.0:
		_say("Go!", 0.1)
	if not race.times.has(car) and not race.outs.has(car):
		return
	if _results == null:
		if race.times.has(car) and race.order()[0] == car:
			SavedGame.add_win(Track.name)
		_show_results("Wrecked" if race.outs.has(car) else "")
	if race.clock < race.times.get(car, race.outs.get(car)) + SECONDS_TO_PODIUM:
		return
	if race.outs.has(car) and not race.outs.has(race.order()[0]):
		_camera.target = race.order()[0]
	if _podium == null and race.is_podium_full():
		_show_podium()


func _show_results(title: String) -> void:
	# There is nothing to rebuild once the race is over.
	if not car.keeps_damage:
		_menu.disable("Rebuild")
	_results = Results.new(title, race)
	_results.podium.connect(_show_podium)
	add_child(_results)


func _show_podium() -> void:
	_results.hide_podium_button()
	if not race.is_podium_full():
		# The order on the steps is the result, so nobody may change it now.
		race.set_physics_process(false)
	if not LDrawLibrary.is_installed():
		return
	var drivers := PackedStringArray()
	for racer in race.order():
		if not race.outs.has(racer):
			drivers.append(racer.driver_id())
	if drivers.is_empty():
		return
	_podium = Podium.new(drivers, self)
	var layer := CanvasLayer.new()
	layer.add_child(_podium)
	add_child(layer)
	$HUD.visible = false
	get_viewport().disable_3d = true


func _exit_tree() -> void:
	get_viewport().disable_3d = false


func _show_position(delta: float) -> void:
	var now := str(race.order().find(car) + 1)
	_new_position_for = 0.0 if now == _position.text else _new_position_for + delta
	if _position.text.is_empty():
		_position.text = now
	elif _new_position_for >= SECONDS_IN_POSITION:
		_position.text = now
		_position.scale = Vector2.ONE * 1.35
		create_tween().tween_property(_position, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK)
	_position.modulate = Color.GOLD if _position.text == "1" else Color.WHITE


func _return_to_track(delta: float) -> void:
	if mode == Mode.TEST_DRIVE or Track.is_tarmac(car.global_position):
		_off_track_for = 0.0
		_left_at = car.global_position
	else:
		_off_track_for += delta
	_wrecked_for = _wrecked_for + delta if car.is_wrecked() else 0.0
	if _wrecked_for >= SECONDS_WRECKED and not car.keeps_damage:
		_rebuild()
	elif _off_track_for >= SECONDS_OFF_TRACK:
		_put_back()


func _say(text: String, seconds: float) -> void:
	_notice = text
	_notice_for = seconds


func _show_warning() -> void:
	var is_playing := car.driven_by == Racer.Hands.PLAYER
	_warning.visible = true
	if is_playing and _wrecked_for > 0.0 and not car.keeps_damage:
		_warning.text = "Rebuild: %d" % ceili(SECONDS_WRECKED - _wrecked_for)
	elif is_playing and _off_track_for > 0.0:
		_warning.text = "Return to track: %d" % ceili(SECONDS_OFF_TRACK - _off_track_for)
	elif _notice_for > 0.0:
		_warning.text = _notice
	else:
		_warning.visible = false


func _rebuild() -> void:
	car.repair()
	_put_back()


func _put_back() -> void:
	_off_track_for = 0.0
	_wrecked_for = 0.0
	var middle := Track.nearest_middle(_left_at)
	if Track.pit and Track.DRIVE.has_point(Vector2(_left_at.x, _left_at.z)):
		middle = Transform3D.IDENTITY
		_has_left = false
	car.place(middle.origin, middle.basis.z)


func _lap_text(seconds: float) -> String:
	if seconds == 0.0:
		return "-"
	return "missed a corner" if seconds == INF else time_text(seconds)


static func time_text(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]


func _start_race() -> void:
	race = Race.new()
	race.laps = race_laps
	race.is_mean = SavedGame.is_mean
	race.racers.append(car)
	for i in Racer.count:
		var racer := Racer.new(LdrLoader.load_car(Racer.FOLDER + DirAccess.get_files_at(Racer.FOLDER)[i]))
		racer.lane = Racer.GRID[i][0]
		racer.along = -Racer.GRID[i][1]
		racer.pace = Racer.GRID[i][2]
		_add_car(racer, Track.at(racer.along, racer.lane), Racer.GRID[i][3])
		race.racers.append(racer)
	for racer in race.racers:
		racer.cars.assign(race.racers)
	add_child(race)


func _add_car(racer: Racer, spot: Transform3D, dot: Color) -> void:
	racer.keeps_damage = SavedGame.is_mean and mode != Mode.TEST_DRIVE
	add_child(racer)
	racer.place(spot.origin, spot.basis.z)
	if LDrawLibrary.is_installed():
		_demolition.watch(racer)
	$HUD/MiniMap.cars[racer] = dot
