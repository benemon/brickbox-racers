class_name ChaseCamera
extends Camera3D

const DISTANCE := 6.0
const HEIGHT := 2.8
const FOLLOW_RATE := 5.0

var target: Car


func _physics_process(delta: float) -> void:
	# Flattened so the camera stays level when the car rolls.
	var heading := (target.global_basis.z * Vector3(1, 0, 1)).normalized()
	var wanted := target.global_position - heading * DISTANCE + Vector3.UP * HEIGHT
	global_position = global_position.lerp(wanted, 1.0 - exp(-FOLLOW_RATE * delta))
	look_at(target.global_position + Vector3.UP * 0.8)
