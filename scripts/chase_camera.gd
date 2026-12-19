class_name ChaseCamera
extends Camera3D
## Follows the car, or its driver after a crash. Takes the same camera controls as the
## garage.

const FOLLOW_RATE := 5.0
## How long a car must be upright and whole enough to drive before the camera swings
## round behind it again.
const SECONDS_TO_SETTLE := 0.5
## Where the view starts, and goes back to when asked.
const PITCH := 0.32
const DISTANCE := 6.3
const RISE := 0.8
## How far the camera keeps from an arena's wall and floor, in metres.
const WALL_CLEARANCE := 1.0

var target: Car
## Measured from directly behind the car.
var _yaw := 0.0
var _pitch := PITCH
var _distance := DISTANCE
## How far above the car's centre of gravity to look.
var _rise := RISE
var _heading := 0.0
var _unsettled_for := 0.0
## What the camera looks at, and how far that still is from what it follows.
var _focus := Vector3.ZERO
var _slip := Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_camera") and Main.mode != Main.Mode.RIVALS:
		_yaw = 0.0
		_pitch = PITCH
		_distance = DISTANCE
		_rise = RISE
	elif event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			_yaw -= event.relative.x * Garage.ORBIT_PER_PIXEL
			_pitch = clampf(_pitch + event.relative.y * Garage.ORBIT_PER_PIXEL, 0.0, 1.4)
	elif event is InputEventPanGesture:
		# macOS turns a swipe sideways while Shift is down.
		if event.shift_pressed:
			_zoom(pow(Garage.ZOOM_STEP, event.delta.x + event.delta.y))
		else:
			_lift(-event.delta.y * Garage.RISE_PER_SWIPE)
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
				_scroll(1.0, event.shift_pressed)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
				_scroll(-1.0, event.shift_pressed)


func _physics_process(delta: float) -> void:
	var was_settled := _unsettled_for <= 0.0
	_unsettled_for -= delta
	if target.is_wrecked() or target.is_tipped():
		_unsettled_for = SECONDS_TO_SETTLE
	var is_settled := _unsettled_for <= 0.0
	# Only the heading is used, so the camera stays level when the car rolls. A tumbling
	# car points every way in turn, so then the last heading is kept.
	if is_settled:
		_heading = atan2(target.global_basis.z.x, target.global_basis.z.z)
	var followed := target.global_position if is_settled else target.driver_position()
	_slip = _focus - followed if is_settled != was_settled else _slip * exp(-FOLLOW_RATE * delta)
	_focus = followed + _slip
	var middle := _focus + Vector3.UP * _rise
	var offset := Basis.from_euler(Vector3(_pitch, _heading + _yaw, 0)) * Vector3.FORWARD * _distance
	global_position = global_position.lerp(middle + offset, 1.0 - exp(-FOLLOW_RATE * delta))
	if Track.arena > 0.0:
		# Inside the wall, and above the slope up to it.
		var across := Vector2(global_position.x, global_position.z).limit_length(Track.arena - WALL_CLEARANCE)
		global_position = Vector3(across.x, global_position.y, across.y)
		global_position.y = maxf(global_position.y, Track.height(global_position) + WALL_CLEARANCE)
	look_at(middle)


func _scroll(direction: float, zoom: bool) -> void:
	if zoom:
		_zoom(pow(Garage.ZOOM_STEP, -direction))
	else:
		_lift(direction * Garage.RISE_PER_NOTCH)


func _lift(amount: float) -> void:
	_rise = clampf(_rise + amount, 0.0, 5.0)


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, 2.5, 30.0)
