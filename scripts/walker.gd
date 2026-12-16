class_name Walker
extends Node3D
## A minifigure that walks and works the way a real one can: stiff legs from the
## hip, arms from the shoulder, and a head that turns.

const SPEED := 0.8
const TURN_RATE := 5.0
## How far each leg swings, either way.
const STRIDE := 0.5
## From the hip to the sole, and from there to the toe, in metres.
const LEG := 28.0 * LdrLoader.METRES_PER_LDU
const TOE := 11.0 * LdrLoader.METRES_PER_LDU
## How far arms drop from the driving position to hang down.
const ARMS_DOWN := 0.5

enum Job { WATCH, HAMMER, REACH, WAVE }

## The floor points still to walk to, in the crowd's space.
var route: PackedVector2Array = []
var job := Job.WATCH
## Which way to face while working, as a turn about Y.
var facing := 0.0
var seconds_left := 0.0

var _joints: Dictionary[String, Node3D] = {}
var _arm_axes: Dictionary[String, Vector3] = {}
var _step := 0.0
var _swing := 0.0
var _time := randf() * 10.0


func _init(id: String) -> void:
	var pieces := DriverDesign.read(id).joints()
	for joint in pieces:
		var first := LDrawLibrary.placement_from(pieces[joint].get_slice("\n", 0).split(" "))
		var pivot := Node3D.new()
		pivot.position = LdrLoader.TO_GODOT * first.origin
		var visual := MeshInstance3D.new()
		visual.mesh = LDrawLibrary.mesh_from(pieces[joint])
		visual.position = -pivot.position
		PartVisual.paint(visual, Color.GRAY)
		pivot.add_child(visual)
		add_child(pivot)
		_joints[joint] = pivot
		_arm_axes[joint] = LdrLoader.to_godot(first).basis.x.normalized()
	# The design's origin is a seat. Stand on the floor, centred on the hips.
	var hip := _joints["Right leg"].position
	for joint: Node3D in _joints.values():
		joint.position += Vector3(0, LEG - hip.y, -hip.z)


func floor_point() -> Vector2:
	return Vector2(position.x, position.z)


func move(delta: float) -> void:
	_time += delta
	var is_walking := not route.is_empty()
	if is_walking:
		_walk(SPEED * delta, delta)
		# One swing there and back covers four half strides, so feet do not slide.
		_step += TAU * SPEED * delta / (4.0 * LEG * sin(STRIDE))
	else:
		_turn_to(facing, delta)
		seconds_left -= delta
	_swing = move_toward(_swing, STRIDE if is_walking else 0.0, delta * 3.0)
	_pose(is_walking)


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


func _pose(is_walking: bool) -> void:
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
				look = sin(_time * 0.7) * 0.6
			Job.HAMMER:
				right = -0.35 + 0.35 * sin(_time * 9.0)
			Job.REACH:
				right = 0.15 * sin(_time * 3.0)
				left = -0.15 * sin(_time * 3.0)
			Job.WAVE:
				right = -1.9 + 0.3 * sin(_time * 7.0)
	_joints["Head"].rotation.y = lerpf(_joints["Head"].rotation.y, look, 0.1)
	for arm: Array in [["Right arm", right], ["Left arm", left]]:
		var basis_now := _joints[arm[0]].basis.get_rotation_quaternion()
		_joints[arm[0]].basis = Basis(basis_now.slerp(Quaternion(_arm_axes[arm[0]], arm[1]), 0.25))
