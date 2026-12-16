class_name ChaseCamera
extends Camera3D
## Follows the car. Takes the same camera controls as the garage.

const FOLLOW_RATE := 5.0

var target: Car
## Measured from directly behind the car.
var _yaw := 0.0
var _pitch := 0.32
var _distance := 6.3
## How far above the car's centre of gravity to look.
var _rise := 0.8


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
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
	# Only the heading is used, so the camera stays level when the car rolls.
	var heading := atan2(target.global_basis.z.x, target.global_basis.z.z)
	var offset := Basis.from_euler(Vector3(_pitch, heading + _yaw, 0)) * Vector3.FORWARD * _distance
	var focus := target.global_position + Vector3.UP * _rise
	global_position = global_position.lerp(focus + offset, 1.0 - exp(-FOLLOW_RATE * delta))
	look_at(focus)


func _scroll(direction: float, zoom: bool) -> void:
	if zoom:
		_zoom(pow(Garage.ZOOM_STEP, -direction))
	else:
		_lift(direction * Garage.RISE_PER_NOTCH)


func _lift(amount: float) -> void:
	_rise = clampf(_rise + amount, 0.0, 5.0)


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, 2.5, 30.0)
