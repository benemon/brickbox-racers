class_name EngineSound
extends Node3D
## The noises a driver makes for their car, as a child does playing cars. They follow
## what the car is doing. Each voice is one person's set of recordings.

## How far it carries at full volume, in metres, and how fast its volume changes.
const CARRIES := 8.0
const FADE := 4.0
## How much deeper than the recording flat out sounds when nearly stopped, and at top
## speed. Never higher: a voice raised sounds like a smaller person.
const PITCH := Vector2(0.6, 1.0)
## The shares of top speed at which the driver changes up.
const GEARS: Array[float] = [0.35, 0.65]
## Below this share of top speed, pressing the pedal revs up and letting go is silent.
## Above it, pressing changes gear and letting go slows down.
const PULLS_AWAY_BELOW := 0.1
## Sideways metres a second at which tyres screech on tarmac.
const SLIDES_ABOVE := 3.5
## The weights, in kilograms, of the cars with the highest and the deepest voices, and how
## much higher and deeper than the recording those are.
const WEIGHTS := Vector2(300.0, 1100.0)
const TUNES := Vector2(1.05, 0.9)
## How far two cars of one weight can differ, so that they do not sound like one.
const TUNE_SPREAD := 0.04
const LOOPS: Array[String] = ["idle", "flat", "jet"]

var loops: Dictionary[String, AudioStreamPlayer3D] = {}
## Revving up, slowing down or changing gear: one at a time.
var shot := AudioStreamPlayer3D.new()
var screech := AudioStreamPlayer3D.new()
## Which of them the shot is.
var shot_is := ""
## How much higher than the recording this car's driver sounds.
var tune := 1.0

var _voice := ""
var _pace_was := 0.0
var _pedal_was := 0.0
var _is_pressed := false


func _init() -> void:
	for sound in LOOPS:
		loops[sound] = AudioStreamPlayer3D.new()
	for player: AudioStreamPlayer3D in loops.values() + [shot, screech]:
		player.unit_size = CARRIES
		player.max_distance = CARRIES * 12.0
		add_child(player)
		if player != screech:
			player.bus = Sounds.ENGINES
	use("a")


func use(voice: String) -> void:
	_voice = voice
	for sound in LOOPS:
		loops[sound].stream = Sounds.stream("%s_%s" % [sound, voice]).get_stream(0)
		loops[sound].max_db = Sounds.VOLUMES[sound]
		loops[sound].volume_linear = 0.0
		if is_inside_tree():
			loops[sound].play()
	screech.stream = Sounds.stream("screech_" + voice)
	screech.max_db = Sounds.VOLUMES["screech"]
	screech.volume_db = Sounds.VOLUMES["screech"]


func _ready() -> void:
	var car: Car = get_parent()
	tune = lerpf(TUNES.x, TUNES.y, clampf(inverse_lerp(WEIGHTS.x, WEIGHTS.y, car.data.mass), 0.0, 1.0)) \
			* randf_range(1.0 - TUNE_SPREAD, 1.0 + TUNE_SPREAD)
	for player: AudioStreamPlayer3D in loops.values() + [shot, screech]:
		player.pitch_scale = tune
	for sound in LOOPS:
		# From a different place for each car, or a grid of them would sound like one.
		loops[sound].play(randf() * loops[sound].stream.get_length())


func _physics_process(delta: float) -> void:
	var car: Car = get_parent()
	var area := Car.AIR * car.data.drag_area()
	var top := maxf(pow(car.data.engine_power / area, 1.0 / 3.0), sqrt(car.data.thrust / area))
	var runs := top > 0.0 and not car.is_wrecked()
	var pace := clampf(absf(car.forward_speed()) / top, 0.0, 1.0) if runs else 0.0
	var pedal := maxf(car.pedal(), 0.0) if runs else 0.0
	var wanted := {
		"idle": (1.0 - pace) * float(runs),
		"flat": pace * (0.4 + 0.6 * pedal) * float(car.data.engine_power > 0.0),
		"jet": pedal * float(car.data.thrust > 0.0),
	}
	# One mouth makes one noise at a time.
	var alone := float(not shot.playing)
	for sound in LOOPS:
		loops[sound].volume_linear = move_toward(loops[sound].volume_linear,
				wanted[sound] * alone * db_to_linear(Sounds.VOLUMES[sound]), FADE * delta)
	loops["flat"].pitch_scale = tune * lerpf(PITCH.x, PITCH.y, pace)

	# Each press and each lift is heard at once, cutting off the noise before it.
	# The pedal eases in and out, so its turning round is the press or the lift.
	if not _is_pressed and pedal > maxf(_pedal_was, 0.15):
		_is_pressed = true
		_play("rev" if pace < PULLS_AWAY_BELOW else "gear")
	elif _is_pressed and pedal < minf(_pedal_was, 0.85):
		_is_pressed = false
		if pace > PULLS_AWAY_BELOW:
			_play("slow")
		else:
			shot.stop()
	elif pedal > 0.5 and GEARS.any(func(gear: float) -> bool: return _pace_was < gear and pace >= gear):
		_play("gear")
	_pace_was = pace
	_pedal_was = pedal

	var sideways := absf(car.linear_velocity.dot(car.global_basis.x))
	if sideways > SLIDES_ABOVE and not screech.playing and Track.is_tarmac(car.global_position) \
			and car.is_on_wheels():
		screech.play()


func _play(sound: String) -> void:
	shot_is = sound
	shot.stream = Sounds.stream("%s_%s" % [sound, _voice])
	shot.max_db = Sounds.VOLUMES[sound]
	shot.volume_db = Sounds.VOLUMES[sound]
	shot.play()
