class_name Car
extends VehicleBody3D
## A drivable car built from CarData. Its origin is the centre of gravity, because
## wheel_roll_influence is measured from the body's origin.

# Tuning. None of these depend on the build; the build's effect comes from CarData.
const MAX_STEER := 0.5
const STEER_AT_SPEED := 0.12
const FAST := 20.0
const STEER_RATE := 1.6
const THROTTLE_RATE := 2.5
## Below this speed engine force is constant, as power / speed would be infinite.
const FULL_FORCE_SPEED := 8.0
const REVERSE_POWER := 0.5
const REVERSE_TOP_SPEED := 6.0
const BRAKE_PER_KG := 0.02
const DRAG := 0.11
## 0 means cornering never tips the car, 1 is the full tipping force.
const ROLL_INFLUENCE := 0.2
const SUSPENSION_TRAVEL := 0.12
## Upright is 1, on its side is 0.
const TIPPED_BELOW := 0.5
const RECOVERY_SECONDS := 2.5

var data: CarData
## The tyre data for each wheel node.
var _wheels: Dictionary[VehicleWheel3D, CarData.Wheel] = {}
var _throttle := 0.0
var _tipped_for := 0.0


func _init(car_data: CarData) -> void:
	data = car_data
	mass = maxf(data.mass, 1.0)
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	linear_damp = DRAG
	can_sleep = false

	var wheel_parts: Array[CarData.Part] = []
	var middle := 0.0
	for wheel in data.wheels:
		wheel_parts.append_array(wheel.parts)
		middle += wheel.position.z / data.wheels.size()
	for wheel in data.wheels:
		_add_wheel(wheel, wheel.position.z > middle)
	for part in data.parts:
		if part not in wheel_parts:
			_add_body_part(part)


## Height of the centre of gravity when its wheels rest on the ground.
func ride_height() -> float:
	var height := 0.0
	for wheel in data.wheels:
		height = maxf(height, wheel.radius - wheel.position.y + data.centre_of_gravity.y)
	return height


func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


func _physics_process(delta: float) -> void:
	_apply_tyres()
	_drive(delta)
	_recover_if_tipped(delta)


func _apply_tyres() -> void:
	var resistance := 0.0
	for node in _wheels:
		var wheel := _wheels[node]
		var on_tarmac := Track.is_tarmac(node.global_position)
		node.wheel_friction_slip = wheel.grip_tarmac if on_tarmac else wheel.grip_rough
		if node.is_in_contact():
			resistance += wheel.rolling_resistance / _wheels.size()
	# Fades out below 1 m/s so it cannot push a stopped car backwards.
	apply_central_force(-linear_velocity.limit_length(1.0) * resistance * mass * get_gravity().length())


func _drive(delta: float) -> void:
	var speed := forward_speed()
	var pedal := Input.get_action_strength("accelerate") - Input.get_action_strength("brake")
	var braking := pedal * speed < 0.0 and absf(speed) > 1.0
	_throttle = move_toward(_throttle, pedal, THROTTLE_RATE * delta)

	brake = absf(_throttle) * mass * BRAKE_PER_KG if braking else 0.0
	var force := 0.0
	if not braking:
		force = _throttle * data.engine_power / maxf(absf(speed), FULL_FORCE_SPEED)
		if _throttle < 0.0:
			force *= REVERSE_POWER if speed > -REVERSE_TOP_SPEED else 0.0
	# engine_force applies to each driven wheel, so share the total out.
	var driven := 0
	for node in _wheels:
		if node.use_as_traction:
			driven += 1
	engine_force = force / maxi(driven, 1)

	var limit := lerpf(MAX_STEER, STEER_AT_SPEED, clampf(absf(speed) / FAST, 0.0, 1.0))
	var target := Input.get_axis("steer_right", "steer_left") * limit
	steering = move_toward(steering, target, STEER_RATE * delta)


func _recover_if_tipped(delta: float) -> void:
	if global_basis.y.y >= TIPPED_BELOW:
		_tipped_for = 0.0
		return
	_tipped_for += delta
	if _tipped_for >= RECOVERY_SECONDS:
		_tipped_for = 0.0
		place(global_position, global_basis.z)


## Stands the car still and upright on the ground at a position, facing a heading.
func place(where: Vector3, heading: Vector3) -> void:
	var yaw := atan2(heading.x, heading.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw),
			Vector3(where.x, ride_height() + 0.1, where.z))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_throttle = 0.0


func _add_wheel(wheel: CarData.Wheel, is_front: bool) -> void:
	var node := VehicleWheel3D.new()
	node.wheel_rest_length = SUSPENSION_TRAVEL
	node.position = wheel.position - data.centre_of_gravity + Vector3.UP * SUSPENSION_TRAVEL
	node.wheel_radius = wheel.radius
	node.wheel_roll_influence = ROLL_INFLUENCE
	node.suspension_travel = SUSPENSION_TRAVEL
	node.suspension_stiffness = 60.0
	node.damping_compression = 3.0
	node.damping_relaxation = 4.0
	node.suspension_max_force = mass * 40.0
	node.use_as_steering = is_front
	node.use_as_traction = not is_front
	for part in wheel.parts:
		var visual := _visual(part, wheel.position)
		# The engine mirrors wheel nodes along Z as it moves them, so mirror back.
		visual.transform = Transform3D.FLIP_Z * visual.transform
		node.add_child(visual)
	add_child(node)
	_wheels[node] = wheel


func _add_body_part(part: CarData.Part) -> void:
	add_child(_visual(part, data.centre_of_gravity))
	var shape := BoxShape3D.new()
	shape.size = part.size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = Transform3D(part.transform.basis, part.centre - data.centre_of_gravity)
	add_child(collision)


func _visual(part: CarData.Part, parent_position: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = part.colour
	material.roughness = 0.9 if part.spec.role == "tyre" else 0.25
	# LDraw files mix winding directions, so draw both sides.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var visual := MeshInstance3D.new()
	visual.material_override = material
	visual.mesh = LDrawLibrary.mesh(part.id)
	visual.transform = part.transform
	if visual.mesh == null:
		var box := BoxMesh.new()
		box.size = part.size
		visual.mesh = box
		visual.transform.origin = part.centre
	visual.position -= parent_position
	return visual
