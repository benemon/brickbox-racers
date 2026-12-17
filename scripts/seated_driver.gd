class_name SeatedDriver
extends Figure
## The driver in a car that is being built. Watches the part in hand, and otherwise
## looks about, leans and pokes at things, where the car leaves room to.

enum Move { LOOK, LEAN, POKE, REACH, WAVE }

const SECONDS_PER_MOVE := 3.5
const HEAD_LIMIT := 1.2
const ABOVE_WAIST: Array[String] = ["Body", "Head", "Right arm", "Left arm"]
## How far inside a part a figure may be before it shows, in metres.
const TOUCH := 0.02

## Kept while the car is redrawn around the driver.
static var _head_turn := 0.0

## What to watch, as a global position, or null.
var watching: Variant = null
var moves: Array[Move] = []
var _waist := Node3D.new()


func _init(part: CarData.Part, car: Array[CarData.Part]) -> void:
	super(DriverDesign.read(part.id).joints(true))
	transform = part.transform
	# The body tips at the hips, as the legs are held by the seat.
	_waist.position = _joints["Right leg"].position
	add_child(_waist)
	for joint in ABOVE_WAIST:
		_joints[joint].reparent(_waist, false)
		_joints[joint].position -= _waist.position
	_joints["Head"].rotation.y = _head_turn
	_find_moves(part, car)
	_show_at(Time.get_ticks_msec() / 1000.0)


func _process(delta: float) -> void:
	var turn := _show_at(Time.get_ticks_msec() / 1000.0)
	if watching != null:
		var to: Vector3 = _waist.global_transform.affine_inverse() * watching - _joints["Head"].position
		turn = clampf(atan2(to.x, to.z), -HEAD_LIMIT, HEAD_LIMIT)
	_turn_head(turn, delta)
	_head_turn = _joints["Head"].rotation.y


## Poses everything but the head, and returns which way the head would turn.
func _show_at(seconds: float) -> float:
	var turn := int(seconds / SECONDS_PER_MOVE)
	return _pose(moves[rand_from_seed(turn)[0] % moves.size()], fposmod(seconds / SECONDS_PER_MOVE, 1.0))


## "progress" runs from 0 to 1. Every move starts and ends in the driving position.
func _pose(move: Move, progress: float) -> float:
	var amount := smoothstep(0.0, 0.25, progress) * smoothstep(1.0, 0.75, progress)
	var beat := sin(progress * TAU * 4.0)
	var lean := 0.0
	var right := 0.0
	var left := 0.0
	var head := 0.0
	match move:
		Move.LOOK:
			head = glance(Time.get_ticks_msec() / 1000.0)
		Move.LEAN:
			lean = 0.35
			head = 0.3 * signf(beat)
		Move.POKE:
			lean = 0.15
			right = -0.2 + beat * 0.2
			head = -0.3
		Move.REACH:
			lean = 0.1
			right = -0.4 + beat * 0.15
			left = -0.4 - beat * 0.15
		Move.WAVE:
			right = -2.0 + beat * 0.3
			head = -0.4
	_waist.rotation.x = lean * amount
	_joints["Right arm"].basis = Basis(_arm_at("Right arm", right * amount))
	_joints["Left arm"].basis = Basis(_arm_at("Left arm", left * amount))
	return head


func _find_moves(driver: CarData.Part, car: Array[CarData.Part]) -> void:
	var solids: Array[AABB] = []
	_pose(Move.LOOK, 0.0)
	for part in car:
		if part == driver:
			continue
		for box in Build.solids(part):
			var solid := (LdrLoader.TO_GODOT * box).grow(-TOUCH)
			# A driver touches the seat even when still.
			if solid.has_volume() and not (part.spec.role == "seat" and _is_inside(solid)):
				solids.append(solid)
	moves = [Move.LOOK]
	for move: Move in [Move.LEAN, Move.POKE, Move.REACH, Move.WAVE]:
		var fits := true
		for step in range(1, 16):
			_pose(move, step / 16.0)
			fits = fits and not solids.any(_is_inside)
		if fits:
			moves.append(move)


func _is_inside(solid: AABB) -> bool:
	for joint in ABOVE_WAIST:
		var visual: MeshInstance3D = _joints[joint].get_child(0)
		var placed := transform * _waist.transform * _joints[joint].transform * visual.transform
		if not solid.intersects(placed * visual.mesh.get_aabb()):
			continue
		for surface in visual.mesh.get_surface_count():
			for point: Vector3 in visual.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				if solid.has_point(placed * point):
					return true
	return false
