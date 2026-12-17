class_name Spectator
extends Figure
## A seated figure in the crowd. Watches the player come past, and cheers when close.

enum Move { SIT, WAVE, CHEER }

## From the camera, which follows the player. Beyond WATCHING nobody moves.
const WATCHING := 45.0
const CHEERING := 22.0
const SECONDS_PER_MOVE := 2.5
const HEAD_LIMIT := 1.3
const ARMS_UP := -2.0

var _time := randf() * 1000.0


func _init(part: CarData.Part) -> void:
	super(DriverDesign.read(part.id).joints(true))
	transform = part.transform


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	# The figure keeps still while what it sits on is thrown about.
	if camera == null or not (get_parent() as RigidBody3D).sleeping:
		return
	var to := to_local(camera.global_position)
	if to.length() > WATCHING:
		return
	_time += delta
	_turn_head(clampf(atan2(to.x, to.z), -HEAD_LIMIT, HEAD_LIMIT), delta)
	var picked := rand_from_seed(int(_time / SECONDS_PER_MOVE))[0] % 6
	var move := Move.SIT
	if to.length() < CHEERING:
		move = [Move.CHEER, Move.CHEER, Move.CHEER, Move.WAVE, Move.WAVE, Move.SIT][picked]
	elif picked == 0:
		move = Move.WAVE
	var beat := 0.3 * sin(_time * 9.0)
	_move_arm("Right arm", 0.0 if move == Move.SIT else ARMS_UP + beat, delta)
	_move_arm("Left arm", ARMS_UP - beat if move == Move.CHEER else 0.0, delta)


func _move_arm(arm: String, angle: float, delta: float) -> void:
	var now := _joints[arm].basis.get_rotation_quaternion()
	_joints[arm].basis = Basis(now.slerp(_arm_at(arm, angle), minf(delta * 12.0, 1.0)))
