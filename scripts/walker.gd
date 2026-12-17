class_name Walker
extends Figure
## A minifigure that walks and works the way a real one can: stiff legs from the
## hip, arms from the shoulder, and a head that turns.

const SPEED := 0.8
const SIZE := Vector3(0.7, 1.3, 0.48)
## How fast a figure goes up when it is knocked over, in metres a second.
const LIFT := 2.0
const TURN_RATE := 5.0
## How far each leg swings, either way.
const STRIDE := 0.5
## From the hip to the sole, and from there to the toe, in metres.
const LEG := 28.0 * LdrLoader.METRES_PER_LDU
const TOE := 11.0 * LdrLoader.METRES_PER_LDU
## How far arms drop from the driving position to hang down.
const ARMS_DOWN := 0.5
## Blows of a hammer, in radians a second.
const HAMMER_RATE := 9.0
## How far the noise of work carries at full volume, in metres.
const NOISE_CARRIES := 4.0
## The least and most time between noises from a job that is not hammering.
const SECONDS_QUIET := Vector2(4.0, 12.0)

enum Job { WATCH, HAMMER, REACH, WAVE, CHEER }

## The floor points still to walk to, in the crowd's space.
var route: PackedVector2Array = []
var job := Job.WATCH
## Which way to face while working, as a turn about Y.
var facing := 0.0
var seconds_left := 0.0
## Which way to look while waving, as a turn of the head.
var gaze := 0.0

var _step := 0.0
var _swing := 0.0
var _time := randf() * 1000.0
var _quiet_for := randf_range(0.5, SECONDS_QUIET.y)


func _init(id: String) -> void:
	super(DriverDesign.read(id).joints(false))
	# The design's origin is a seat. Stand on the floor, centred on the hips.
	var hip := _joints["Right leg"].position
	for joint: Node3D in _joints.values():
		joint.position += Vector3(0, LEG - hip.y, -hip.z)


func floor_point() -> Vector2:
	return Vector2(position.x, position.z)


func move(delta: float) -> void:
	_time += delta
	var is_walking := not route.is_empty()
	if not is_walking:
		_make_noise(delta)
	if is_walking:
		_walk(SPEED * delta, delta)
		# One swing there and back covers four half strides, so feet do not slide.
		var before := _step
		_step += TAU * SPEED * delta / (4.0 * LEG * sin(STRIDE))
		# A foot lands when the legs are furthest apart.
		if roundi(_step / PI) > roundi(before / PI):
			Sounds.play_at(self, "step", global_position, NOISE_CARRIES)
	else:
		_turn_to(facing, delta)
		seconds_left -= delta
	_swing = move_toward(_swing, STRIDE if is_walking else 0.0, delta * 3.0)
	_pose(is_walking, delta)


func _make_noise(delta: float) -> void:
	if job == Job.HAMMER:
		# The arm is lowest a quarter of the way through each swing.
		var swings := (_time * HAMMER_RATE - PI / 2.0) / TAU
		if floori(swings) > floori(swings - delta * HAMMER_RATE / TAU):
			Sounds.play_at(self, "hammer", global_position, NOISE_CARRIES)
	elif job == Job.REACH:
		_quiet_for -= delta
		if _quiet_for <= 0.0:
			_quiet_for = randf_range(SECONDS_QUIET.x, SECONDS_QUIET.y)
			Sounds.play_at(self, "drill" if randf() < 0.3 else "tinker", global_position, NOISE_CARRIES)


func _walk(to_go: float, delta: float) -> void:
	var at := floor_point()
	while not route.is_empty() and at.distance_to(route[0]) <= to_go:
		to_go -= at.distance_to(route[0])
		at = route[0]
		route.remove_at(0)
	if not route.is_empty():
		_turn_to(atan2(route[0].x - at.x, route[0].y - at.y), delta)
		at = at.move_toward(route[0], to_go)
	position = Vector3(at.x, position.y, at.y)


func _turn_to(angle: float, delta: float) -> void:
	rotation.y = rotate_toward(rotation.y, angle, TURN_RATE * delta)


func _pose(is_walking: bool, delta: float) -> void:
	var leg := sin(_step) * _swing
	_joints["Right leg"].rotation.x = leg
	_joints["Left leg"].rotation.x = -leg
	position.y = LEG * cos(leg) + TOE * sin(absf(leg)) - LEG
	var right := ARMS_DOWN - leg
	var left := ARMS_DOWN + leg
	var look := 0.0
	if not is_walking:
		match job:
			Job.WATCH:
				look = glance(_time)
			Job.HAMMER:
				right = -0.35 + 0.35 * sin(_time * HAMMER_RATE)
			Job.REACH:
				right = 0.15 * sin(_time * 3.0)
				left = -0.15 * sin(_time * 3.0)
			Job.WAVE:
				look = gaze
				right = -1.9 + 0.3 * sin(_time * 7.0)
			Job.CHEER:
				right = -2.0 + 0.3 * sin(_time * 9.0)
				left = -2.0 - 0.3 * sin(_time * 9.0)
	_turn_head(look, delta)
	for arm: Array in [["Right arm", right], ["Left arm", left]]:
		var basis_now := _joints[arm[0]].basis.get_rotation_quaternion()
		_joints[arm[0]].basis = Basis(basis_now.slerp(_arm_at(arm[0], arm[1]), 0.25))


## Knocks this figure over, and takes it off the list, when a car or a brick hits it.
func fall_when_hit(walkers: Array[Walker]) -> void:
	var touch := Area3D.new()
	touch.add_child(_shape())
	touch.body_entered.connect(func(body: Node3D) -> void:
		if body is RigidBody3D and self in walkers:
			walkers.erase(self)
			_knock.call_deferred(body.linear_velocity))
	add_child(touch)


func _knock(speed: Vector3) -> void:
	var body := RigidBody3D.new()
	body.mass = LdrLoader.catalogue()[DriverDesign.player].mass_g * LdrLoader.KG_PER_GRAM
	body.transform = transform
	body.add_child(_shape())
	add_sibling(body)
	reparent(body)
	body.linear_velocity = speed + Vector3.UP * LIFT
	body.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))


func _shape() -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = SIZE
	shape.position.y = SIZE.y / 2.0
	return shape
