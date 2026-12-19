class_name Player
extends Node3D
## One player's car and view of the race. Its labels and camera belong to whichever
## viewport it is in, so two players can each have half the screen.

const SECONDS_OFF_TRACK := 5.0
const SECONDS_WRECKED := 3.0
## How long a new position must last before it shows, so that it does not flicker when
## two cars are side by side.
const SECONDS_IN_POSITION := 0.25

var car: Racer
var laps := LapTimer.new()
## The race, or null if this is not one.
var race: Race
## Where the car last was on the track.
var left_at := Vector3.ZERO
## Whether a test drive has been out of the garage.
var has_left := false
var _off_track_for := 0.0
var _wrecked_for := 0.0
var _notice := ""
var _notice_for := 0.0
var _new_position_for := 0.0

@onready var camera: ChaseCamera = $Camera
@onready var map: MiniMap = $HUD/MiniMap
@onready var _warning: Label = $HUD/Warning
@onready var _position: Label = $HUD/Position


func _ready() -> void:
	$HUD/Lap.visible = race != null
	_position.visible = race != null and not Main.derby
	_position.pivot_offset = _position.size / 2.0
	$HUD/Time.visible = Main.mode != Main.Mode.TEST_DRIVE
	$HUD/LapTimes.visible = Main.mode == Main.Mode.TIME_TRIAL
	$HUD/Figures.visible = Main.mode == Main.Mode.TEST_DRIVE
	left_at = car.global_position
	camera.target = car
	camera.global_position = car.global_transform * Vector3(0, 3, -6)


func _process(delta: float) -> void:
	$HUD/Speed.text = "%d mph" % (absf(car.forward_speed()) * Main.MPH)
	$HUD/Time.text = "Time: " + Main.time_text(laps.current)
	$HUD/LapTimes.text = "Last: %s\nBest: %s" % [_lap_text(laps.last), _lap_text(laps.best)]
	if race:
		$HUD/Time.text = "Time: " + Main.time_text(race.times.get(car, maxf(race.clock, 0.0)))
		if Main.derby:
			$HUD/Lap.text = "Cars left: %d" % (race.racers.size() - race.outs.size())
		else:
			$HUD/Lap.text = "Lap %d of %d" % [mini(laps.count + 1, race.laps), race.laps]
			_show_position(delta)


## Returns whether this step finished a lap that counts.
func time_lap(delta: float) -> bool:
	var finished := laps.step(car.global_position, delta)
	if laps.progress > 0.0:
		car.along = laps.progress
	if laps.last == INF and laps.current == 0.0:
		say("Missed a corner: lap not counted", 3.0)
	return finished


func return_to_track(delta: float) -> void:
	if Main.mode == Main.Mode.TEST_DRIVE or Track.is_tarmac(car.global_position):
		_off_track_for = 0.0
		left_at = car.global_position
	else:
		_off_track_for += delta
	_wrecked_for = _wrecked_for + delta if car.is_wrecked() else 0.0
	if _wrecked_for >= SECONDS_WRECKED and not car.keeps_damage:
		rebuild()
	elif _off_track_for >= SECONDS_OFF_TRACK:
		_put_back()


func say(text: String, seconds: float) -> void:
	_notice = text
	_notice_for = seconds


func show_figures(text: String) -> void:
	$HUD/Figures.text = text


func show_warning(delta: float) -> void:
	_notice_for -= delta
	var is_playing := car.driven_by == Racer.Hands.PLAYER
	_warning.visible = true
	if is_playing and _wrecked_for > 0.0 and not car.keeps_damage:
		_warning.text = "Rebuild: %d" % ceili(SECONDS_WRECKED - _wrecked_for)
	elif is_playing and Main.derby and car.stopped_for > Race.SECONDS_STOPPED / 2.0:
		_warning.text = "Drive: %d" % ceili(Race.SECONDS_STOPPED - car.stopped_for)
	elif is_playing and _off_track_for > 0.0:
		_warning.text = "Return to track: %d" % ceili(SECONDS_OFF_TRACK - _off_track_for)
	elif _notice_for > 0.0:
		_warning.text = _notice
	else:
		_warning.visible = false


func rebuild() -> void:
	car.repair()
	_put_back()


func _put_back() -> void:
	_off_track_for = 0.0
	_wrecked_for = 0.0
	var middle := Track.at(Track.along(left_at))
	if Track.pit and Track.DRIVE.has_point(Vector2(left_at.x, left_at.z)):
		middle = Transform3D.IDENTITY
		has_left = false
	car.place(middle.origin, middle.basis.z)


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


func _lap_text(seconds: float) -> String:
	if seconds == 0.0:
		return "-"
	return "missed a corner" if seconds == INF else Main.time_text(seconds)
