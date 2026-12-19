class_name Demolition
extends Node
## Breaks things where they hit each other. Reads what the engine reports about the
## last step, so it must run before anything else does.

## Slower than this is leaning, not hitting, and only the speed above it does damage. In
## metres a second.
const SLOWEST_HIT := 4.5
## Enough for a big car flat against a building. The engine drops the rest.
const CONTACTS := 256
## A crash goes on for several steps. Parts that come off in this time make one sound.
const SECONDS_OF_SOUND := 0.15
## The most parts that come off with each sound.
const DROP := 2
const CRASH := 12
## How far the sound carries at full volume, in metres, and how many play at once.
const SOUND_CARRIES := 10.0
const SOUNDS := 6

## Velocities before the step: straight, then turning.
var _before: Dictionary[RigidBody3D, Array] = {}
var _came_off := 0
var _came_off_at := Vector3.ZERO
var _came_off_for := 0.0


func _init() -> void:
	process_physics_priority = -10


## Watches a Car or Bricks for hits.
func watch(body: RigidBody3D) -> void:
	body.contact_monitor = true
	body.max_contacts_reported = CONTACTS
	_before[body] = [body.linear_velocity, body.angular_velocity]
	body.tree_exiting.connect(func() -> void: _before.erase(body))
	if body is Car:
		# Or being stood still would count as a hit on whatever it was touching.
		body.placed.connect(func() -> void: _before[body] = [Vector3.ZERO, Vector3.ZERO])


func _physics_process(delta: float) -> void:
	var broken: Array[RigidBody3D] = []
	# How much of each hit went into breaking things, from 0 to 1.
	var used: Dictionary[RigidBody3D, float] = {}
	for body in _before:
		if not body.sleeping:
			_find_hits(body, broken, used)
	for body in used:
		# The broken pieces meet again next step, so undo the bounce off the whole.
		body.linear_velocity = _before[body][0].lerp(body.linear_velocity, used[body])
		body.angular_velocity = _before[body][1].lerp(body.angular_velocity, used[body])
	for body in broken:
		_break(body)
	_sound_crash(delta)
	for body in _before:
		_before[body] = [body.linear_velocity, body.angular_velocity]


func _sound_crash(delta: float) -> void:
	if _came_off == 0:
		return
	_came_off_for += delta
	if _came_off_for < SECONDS_OF_SOUND:
		return
	if get_child_count() < SOUNDS:
		var sound := "drop" if _came_off <= DROP else "crash" if _came_off <= CRASH else "pour"
		Sounds.play_at(self, sound, _came_off_at, SOUND_CARRIES)
	_came_off = 0
	_came_off_for = 0.0


func _find_hits(body: RigidBody3D, broken: Array[RigidBody3D],
		used: Dictionary[RigidBody3D, float]) -> void:
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	var pushes: Dictionary[CarData.Part, float] = {}
	var others: Array[RigidBody3D] = []
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as RigidBody3D
		var at := state.get_contact_local_position(i)
		var closing := _speed_before(body, at)
		if other:
			closing -= _speed_before(other, at)
		var speed := absf(closing.dot(state.get_contact_local_normal(i)))
		if speed <= SLOWEST_HIT:
			continue
		var shape := state.get_contact_local_shape(i)
		if shape >= body.shape_parts.size():
			continue
		var part: CarData.Part = body.shape_parts[shape]
		pushes[part] = pushes.get(part, 0.0) \
				+ state.get_contact_impulse(i).length() * (1.0 - SLOWEST_HIT / speed)
		if other and _before.has(other):
			others.append(other)
	if pushes.is_empty():
		return
	var total: float = pushes.values().reduce(func(sum: float, push: float) -> float: return sum + push)
	if body is Car:
		# The engine counts a hit in full for every shape that touches, so share out what
		# really stopped the car.
		var real: float = body.mass * (body.linear_velocity - _before[body][0]).length()
		var share := minf(real / total, 1.0)
		for part in pushes:
			pushes[part] *= share
		total *= share
	var taken: float = body.structure.hit(pushes, total / body.mass)
	if taken == 0.0:
		return
	broken.append(body)
	for each: RigidBody3D in others + [body]:
		used[each] = maxf(used.get(each, 0.0), minf(taken / total, 1.0))


func _speed_before(body: RigidBody3D, at: Vector3) -> Vector3:
	if not _before.has(body):
		return body.linear_velocity
	return _before[body][0] + _before[body][1].cross(at - body.global_position)


func _break(body: RigidBody3D) -> void:
	var pieces: Array[Structure] = body.structure.pieces()
	var holder: Node = body.get_parent()
	if body is Car:
		holder = body.lost
	# The body's origin is not the origin of the LDraw model it was built from.
	var from := body.global_transform.translated_local(-(body.data.centre_of_gravity if body is Car else body.centre))
	var speed := body.linear_velocity
	var spin := body.angular_velocity
	var middle := body.global_position
	for piece in pieces.slice(1):
		_came_off += piece.parts.size()
	_came_off_at = middle
	for i in pieces.size():
		var piece: RigidBody3D = body
		if i == 0 and body is Car:
			body.build(LdrLoader.make_car(body.data.name, pieces[0].parts), pieces[0])
		else:
			piece = Bricks.new(pieces[i])
			piece.transform = from * piece.transform
			holder.add_child(piece)
		piece.linear_velocity = speed + spin.cross(piece.global_position - middle)
		piece.angular_velocity = spin
		if pieces[i].parts.size() > 1:
			watch(piece)
	if body is not Car:
		holder.remove_child(body)
		body.queue_free()


