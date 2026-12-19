class_name Car
extends VehicleBody3D
## A drivable car built from CarData. Its origin is the centre of gravity, because
## wheel_roll_influence is measured from the body's origin.

# Tuning. None of these depend on the build; the build's effect comes from CarData.
const MAX_STEER := 0.5
const STEER_AT_SPEED := 0.12
const FAST := 20.0
## The pitch of the road noise when nearly stopped, and when fast.
const ROAD_PITCH := Vector2(0.6, 1.4)
## How far it carries at full volume, in metres, and how fast its volume changes.
const ROAD_CARRIES := 6.0
const ROAD_FADE := 6.0
const STEER_RATE := 1.6
const THROTTLE_RATE := 2.5
## Below this speed engine force is constant, as power / speed would be infinite.
const FULL_FORCE_SPEED := 8.0
const REVERSE_POWER := 0.5
const REVERSE_TOP_SPEED := 6.0
const BRAKE_PER_KG := 0.02
## Newtons on each square metre of flat wall at 1 m/s. Drag grows with the square of
## speed.
const AIR := 3.84
## 0 means cornering never tips the car, 1 is the full tipping force.
const ROLL_INFLUENCE := 0.2
const SUSPENSION_TRAVEL := 0.12
const SPRING := 60.0
## As the spring is squeezed, and as it is let go.
const DAMPING := Vector2(3.0, 4.0)
## A spring squeezed this many times further than the standing car squeezes it starts
## to stiffen, so a wheel carrying more than its share stays out of the mudguard.
const FIRM_FROM := 1.2
## The most a spring stiffens. With no limit, a hard hit throws the car into the air.
const FIRMEST := 4.0
## How far a wheel's solid core stops short of the tread, so that it stays off the
## ground when the car squats.
const GROUND_CLEARANCE := 0.18
## Upright is 1, on its side is 0.
const TIPPED_BELOW := 0.5
const RECOVERY_SECONDS := 2.5

signal placed

var data: CarData
var structure: Structure
## The part each collision shape belongs to.
var shape_parts: Array[CarData.Part] = []
## Holds the pieces that have come off. Not a Node3D, so they do not move with the car.
var lost := Node.new()
## The wheels on the road. It plays all the time, at no volume when they are not rolling.
var road := AudioStreamPlayer3D.new()
var engine := EngineSound.new()
## Whether putting the car back leaves it as it is, rather than whole.
var keeps_damage := false
## What the names of the keys that drive it end in, when two share the screen.
var keys := ""
## The car as it was built in the garage.
var _whole: CarData
var _whole_structure: Structure
## Which wheels steer: those ahead of this, along the car.
var _middle := 0.0
## The tyre data for each wheel node.
var _wheels: Dictionary[VehicleWheel3D, CarData.Wheel] = {}
var _throttle := 0.0
var _tipped_for := 0.0


func _init(car_data: CarData) -> void:
	_whole = car_data
	_whole_structure = Structure.new(_whole.parts)
	for wheel in _whole.wheels:
		_middle += wheel.position.z / _whole.wheels.size()
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	can_sleep = false
	add_child(lost)
	road.stream = Sounds.stream("road").get_stream(0)
	road.unit_size = ROAD_CARRIES
	road.max_db = Sounds.VOLUMES["road"]
	road.max_distance = ROAD_CARRIES * 12.0
	road.volume_linear = 0.0
	add_child(road)
	add_child(engine)
	build(_whole, _whole_structure)


## Makes the car out of these parts, leaving the rest of the world where it was.
func build(car_data: CarData, its_structure: Structure) -> void:
	for child in get_children():
		if child not in [lost, road, engine]:
			remove_child(child)
			child.queue_free()
	if data and is_inside_tree():
		global_transform = global_transform.translated_local(
				car_data.centre_of_gravity - data.centre_of_gravity)
	data = car_data
	structure = Structure.new(its_structure.parts, its_structure.joints)
	shape_parts.clear()
	_wheels.clear()
	mass = maxf(data.mass, 1.0)
	var wheel_parts: Array[CarData.Part] = []
	for wheel in data.wheels:
		wheel_parts.append_array(wheel.parts)
		_add_wheel(wheel, wheel.position.z > _middle)
	for part in data.parts:
		if part not in wheel_parts:
			_add_body_part(part)


## Whether the car has lost its driver, all its wheels or all its power.
func is_wrecked() -> bool:
	var has_driver := func(some: CarData) -> bool:
		return some.parts.any(func(part: CarData.Part) -> bool: return part.spec.role == "driver")
	return (has_driver.call(_whole) and not has_driver.call(data)) \
			or (data.wheels.is_empty() and not _whole.wheels.is_empty()) \
			or (data.engine_power + data.thrust == 0.0 and _whole.engine_power + _whole.thrust > 0.0)


func is_tipped() -> bool:
	return global_basis.y.y < TIPPED_BELOW


## Where the driver is, in the car or thrown out of it. Without one, where the car is.
func driver_position() -> Vector3:
	for part in data.parts:
		if part.spec.role == "driver":
			return to_global(part.centre - data.centre_of_gravity)
	for piece: Bricks in lost.get_children():
		for part in piece.structure.parts:
			if part.spec.role == "driver":
				return piece.to_global(part.centre - piece.centre)
	return global_position


## Height of the centre of gravity when the car rests on the ground.
func ride_height() -> float:
	var height := 0.0
	for wheel in data.wheels:
		height = maxf(height, wheel.radius - wheel.position.y + data.centre_of_gravity.y)
	for child in get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			height = maxf(height, child.shape.size.y / 2.0 - child.position.y)
	return height


func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


## How far the pedal is down, with less than nothing for the brake.
func pedal() -> float:
	return _throttle


func is_on_wheels() -> bool:
	return _wheels.keys().any(func(node: VehicleWheel3D) -> bool: return node.is_in_contact())


func _ready() -> void:
	# From a different place for each car, or a grid of them would sound like one.
	road.play(randf() * road.stream.get_length())


## The engine measures down to the road from a wheel's radius above the top of its
## spring, and scales the answer as if from the top. That sinks the tyre into the road
## as the spring is squeezed, so the tyre is drawn back up by as much.
func _process(_delta: float) -> void:
	for node in _wheels:
		var reach := node.wheel_rest_length + node.wheel_radius
		var length := _top(node) - node.position.y
		var to_road := (length + node.wheel_radius) * (reach + node.wheel_radius) / reach - node.wheel_radius
		var sunk := length + node.wheel_radius - to_road if node.is_in_contact() else 0.0
		# A leaning wheel stands on the edge of its tyre.
		sunk += absf(node.global_basis.x.y) * _wheels[node].parts[1].size.z / 2.0 if node.is_in_contact() else 0.0
		node.get_child(0).position = node.basis.inverse() * Vector3.UP * sunk


## How far the standing car squeezes each spring, as the engine reckons it.
func _standing() -> float:
	return ProjectSettings.get_setting("physics/3d/default_gravity") / (_whole.wheels.size() * SPRING)


## The height of the top of a wheel's spring. The wheel sits where it was built when the
## car stands on all its wheels, so the top is above that by the spring less the squeeze,
## which the engine reckons short by this ratio.
func _top(node: VehicleWheel3D) -> float:
	var ratio := (node.wheel_rest_length + node.wheel_radius) / (node.wheel_rest_length + node.wheel_radius * 2.0)
	return _wheels[node].position.y - data.centre_of_gravity.y + SUSPENSION_TRAVEL - _standing() / ratio


func _physics_process(delta: float) -> void:
	_apply_tyres()
	apply_central_force(-linear_velocity * linear_velocity.length() * AIR * _whole.drag_area())
	_sound_road(delta)
	_drive(delta)
	_recover_if_tipped(delta)


func _apply_tyres() -> void:
	var resistance := 0.0
	var standing := _standing()
	for node in _wheels:
		var wheel := _wheels[node]
		var on_tarmac := Track.is_tarmac(node.global_position)
		node.wheel_friction_slip = wheel.grip_tarmac if on_tarmac else wheel.grip_rough
		var squeezed := node.wheel_rest_length - (_top(node) - node.position.y)
		var firmer := minf(maxf(1.0, squeezed / (standing * FIRM_FROM)) ** 3, FIRMEST)
		node.suspension_stiffness = SPRING * firmer
		# A firmer spring needs more damping to settle as soon.
		node.damping_compression = DAMPING.x * sqrt(firmer)
		node.damping_relaxation = DAMPING.y * sqrt(firmer)
		if node.is_in_contact():
			resistance += wheel.rolling_resistance / _wheels.size()
	# Fades out below 1 m/s so it cannot push a stopped car backwards.
	apply_central_force(-linear_velocity.limit_length(1.0) * resistance * mass * get_gravity().length())


func _sound_road(delta: float) -> void:
	var rolling := 0.0
	for node in _wheels:
		if node.is_in_contact():
			rolling += 1.0 / _wheels.size()
	var pace := minf(linear_velocity.length() / FAST, 1.0)
	road.pitch_scale = lerpf(ROAD_PITCH.x, ROAD_PITCH.y, pace)
	road.volume_linear = move_toward(road.volume_linear,
			rolling * pace * db_to_linear(Sounds.VOLUMES["road"]), ROAD_FADE * delta)


## The pedal, with less than nothing for the brake, and the steering, with left as
## more than nothing.
func _controls() -> Vector2:
	return Vector2(Input.get_axis("brake" + keys, "accelerate" + keys),
			Input.get_axis("steer_right" + keys, "steer_left" + keys))


func _drive(delta: float) -> void:
	var speed := forward_speed()
	var controls := _controls()
	var pedal := 0.0 if is_wrecked() else controls.x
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
	_fire_jets()

	var limit := lerpf(MAX_STEER, STEER_AT_SPEED, clampf(absf(speed) / FAST, 0.0, 1.0))
	var target := controls.y * limit
	steering = move_toward(steering, target, STEER_RATE * delta)


## Each jet pushes from where it is mounted, the way it points.
func _fire_jets() -> void:
	for part in data.parts:
		if part.spec.has("thrust"):
			var push: Vector3 = part.transform.basis.z * part.spec.thrust * maxf(_throttle, 0.0)
			apply_force(global_basis * push, global_basis * (part.centre - data.centre_of_gravity))


func _recover_if_tipped(delta: float) -> void:
	if not is_tipped():
		_tipped_for = 0.0
		return
	_tipped_for += delta
	if _tipped_for >= RECOVERY_SECONDS:
		_tipped_for = 0.0
		place(global_position, global_basis.z)


## Puts back every part that has come off.
func repair() -> void:
	if data != _whole:
		build(_whole, _whole_structure)
		for piece in lost.get_children():
			piece.queue_free()


## Stands the car still and upright on the ground at a position, facing a heading. Its
## damage stays.
func place(where: Vector3, heading: Vector3) -> void:
	var yaw := atan2(heading.x, heading.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw),
			Vector3(where.x, Track.height(where) + ride_height() + 0.1, where.z))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_throttle = 0.0
	placed.emit()


func _add_wheel(wheel: CarData.Wheel, is_front: bool) -> void:
	var node := VehicleWheel3D.new()
	node.wheel_rest_length = SUSPENSION_TRAVEL
	node.wheel_radius = wheel.radius
	_wheels[node] = wheel
	node.position = wheel.position - data.centre_of_gravity
	node.position.y = _top(node)
	node.wheel_roll_influence = ROLL_INFLUENCE
	node.suspension_travel = SUSPENSION_TRAVEL
	node.suspension_stiffness = SPRING
	node.damping_compression = DAMPING.x
	node.damping_relaxation = DAMPING.y
	node.suspension_max_force = mass * 40.0
	node.use_as_steering = is_front
	node.use_as_traction = not is_front
	var drawn := Node3D.new()
	node.add_child(drawn)
	for part in wheel.parts:
		var visual := PartVisual.new(part)
		visual.position -= wheel.position
		# The engine mirrors wheel nodes along Z as it moves them, so mirror back.
		visual.transform = Transform3D.FLIP_Z * visual.transform
		drawn.add_child(visual)
	add_child(node)
	var cylinder := CylinderShape3D.new()
	cylinder.radius = maxf(wheel.radius - GROUND_CLEARANCE, 0.05)
	cylinder.height = wheel.parts[1].size.z
	var collision := CollisionShape3D.new()
	collision.shape = cylinder
	collision.position = wheel.position - data.centre_of_gravity
	collision.basis = Basis(Vector3.BACK, PI / 2)
	add_child(collision)
	shape_parts.append(wheel.parts[1])


func _add_body_part(part: CarData.Part) -> void:
	var visual := PartVisual.new(part)
	visual.position -= data.centre_of_gravity
	add_child(visual)
	shape_parts.append_array(Bricks.add_shapes(self, part, data.centre_of_gravity))
