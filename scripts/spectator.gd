class_name Spectator
extends Figure
## A seated figure in the crowd. Watches the nearest car come past, and cheers when close.

enum Move { SIT, WAVE, CHEER }

## From the nearest car. Beyond WATCHING nobody moves.
const WATCHING := 45.0
const CHEERING := 22.0
const SECONDS_PER_MOVE := 2.5
const ARMS_UP := -2.0
const SECONDS_PER_LOOK := 0.5

var _time := randf() * 1000.0
var _watched: Node3D
var _looks_in := randf() * SECONDS_PER_LOOK


func _init(part: CarData.Part) -> void:
	super(DriverDesign.read(part.id).joints(true))
	transform = part.transform


func _process(delta: float) -> void:
	# The figure keeps still while what it sits on is thrown about.
	if not (get_parent() as RigidBody3D).sleeping:
		return
	# A full stadium is too many to each look for the nearest car every frame.
	_looks_in -= delta
	if _looks_in <= 0.0:
		_looks_in = SECONDS_PER_LOOK
		_watched = nearest_watched()
	var watched := _watched
	if not is_instance_valid(watched):
		return
	var to := to_local(watched.global_position)
	if to.length() > WATCHING:
		return
	_time += delta
	_turn_head(clampf(atan2(to.x, to.z), -WATCHING_TURN, WATCHING_TURN), delta)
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
