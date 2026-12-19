class_name Build
extends RefCounted
## The parts of a car in the garage, and the rules for clipping them together.
## Works in LDraw axes and LDU. Every part with studs stands upright, as no part in the
## catalogue has a sideways stud to build on.

## Gap allowed before two parts count as overlapping.
const SLACK := 0.5
const STUD_RADIUS := 6.0
const STUD_HEIGHT := 4.0
## How far from the pointer to look for somewhere to clip.
const REACH := 70.0

## What a part offers: "gives" goes into another part's matching "takes". Keyed by
## kind: "stud", a pin name from the catalogue, or a wheel ID for its tyre seat.
class Clips:
	var gives: Dictionary[String, Array] = {}
	var takes: Dictionary[String, Array] = {}


static var _clips: Dictionary[String, Clips] = {}

## The first part is the root: whatever is not joined to it has come loose.
var parts: Array[CarData.Part] = []


static func clips(part: CarData.Part) -> Clips:
	if _clips.has(part.id):
		return _clips[part.id]
	var found := Clips.new()
	var spec := part.spec
	if spec.role == "wheel":
		found.takes[spec.mount] = [Transform3D.IDENTITY]
		found.gives[part.id] = [Transform3D(Basis.IDENTITY, Vector3(0, 0, spec.tyre_at))]
	elif spec.role == "tyre":
		for wheel: String in spec.fits:
			found.takes[wheel] = [Transform3D.IDENTITY]
	elif spec.role != "driver":
		_find_studs(part, found)
	if spec.has("sockets"):
		found.takes["stud"] = spec.sockets.map(func(at: Array) -> Transform3D:
			return Transform3D(Basis.IDENTITY, Vector3(at[0], at[1], at[2])))
	if spec.has("pin"):
		found.gives[spec.pin] = spec.pins.map(func(pin: Array) -> Transform3D:
			# A wheel's outer face is its -Z side, so turn that away from the part.
			return Transform3D(Basis(Vector3.UP, atan2(-pin[0], -pin[2])), Vector3(pin[0], pin[1], pin[2])))
	# An exhaust pipe can point any of four ways round its pin, which goes in from either side.
	if spec.has("turns"):
		var pin: Transform3D = found.gives[spec.pin][0]
		found.gives[spec.pin] = range(spec.turns).map(func(i: int) -> Transform3D:
			return pin.rotated_local(Vector3.BACK, TAU * i / spec.turns))
	if spec.has("holes"):
		found.takes["pin_hole"] = []
		for hole: Array in spec.holes:
			for side: float in [0.0, PI]:
				found.takes["pin_hole"].append(
						Transform3D(Basis(Vector3.UP, side), Vector3(hole[0], hole[1], hole[2])))
	_clips[part.id] = found
	return found


## A stud grips beside a tube, in the middle of one of the part's own stud squares,
## or inside an open tube. A part one stud wide with no tubes grips with its walls.
static func _find_studs(part: CarData.Part, found: Clips) -> void:
	var spec := part.spec
	var corner := Vector2(spec.centre[0] - spec.size[0] / 2.0, spec.centre[2] - spec.size[2] / 2.0)
	var bottom: float = spec.centre[1] + spec.size[1] / 2.0
	var studs := []
	var sockets := {}
	for stud in LDrawLibrary.model(part.id).studs:
		var name: String = stud[0]
		var at: Vector3 = stud[1].origin
		var is_open := name.begins_with("stud4")
		if not is_open and not name.begins_with("stud3"):
			studs.append(Transform3D(Basis.IDENTITY, at))
			continue
		if is_open:
			sockets[Vector3(at.x, bottom, at.z)] = true
		var sides := [Vector2(10, 10), Vector2(10, -10), Vector2(-10, 10), Vector2(-10, -10)]
		if not is_open:
			sides = [Vector2(10, 0), Vector2(-10, 0), Vector2(0, 10), Vector2(0, -10)]
		for side: Vector2 in sides:
			var square := Vector2(at.x, at.z) + side
			var across := (square - corner).posmod(20.0) - Vector2(10, 10)
			var inside := Rect2(corner, Vector2(spec.size[0], spec.size[2])).has_point(square)
			if inside and across.length() < SLACK:
				sockets[Vector3(square.x, bottom, square.y)] = true
	if sockets.is_empty() and minf(spec.size[0], spec.size[2]) == 20.0:
		for x in range(10, int(spec.size[0]), 20):
			for z in range(10, int(spec.size[2]), 20):
				sockets[Vector3(corner.x + x, bottom, corner.y + z)] = true
	found.gives["stud"] = studs
	found.takes["stud"] = sockets.keys().map(
			func(at: Vector3) -> Transform3D: return Transform3D(Basis.IDENTITY, at))


static func are_joined(a: CarData.Part, b: CarData.Part) -> bool:
	for kind in clips(a).gives:
		if joins(a, b, kind) > 0:
			return true
	for kind in clips(b).gives:
		if joins(b, a, kind) > 0:
			return true
	return false


## How many of one part's studs, or other clips, are in another part.
static func joins(giver: CarData.Part, taker: CarData.Part, kind: String) -> int:
	var count := 0
	for take: Transform3D in clips(taker).takes.get(kind, []):
		var wanted := taker.placement * take
		for give: Transform3D in clips(giver).gives.get(kind, []):
			var has := giver.placement * give
			if has.origin.distance_to(wanted.origin) < SLACK and (kind == "stud"
					or has.basis.z.dot(wanted.basis.z) > 0.99):
				count += 1
	return count


static func clash(a: CarData.Part, b: CarData.Part) -> bool:
	# Wide enough for studs and for solids that stick out of the bounds.
	if not bounds(a).grow(10.0).intersects(bounds(b)):
		return false
	var joined_wheel := _is_round(a) and _is_round(b) and are_joined(a, b)
	if joined_wheel:
		return false
	for box in solids(a):
		for other in solids(b):
			if _overlap(a, box, b, other):
				return true
	return _stud_blocked(a, b) or _stud_blocked(b, a)


## Whether a stud on one part pokes into another that has no socket for it.
static func _stud_blocked(below: CarData.Part, above: CarData.Part) -> bool:
	var sockets := clips(above).takes.get("stud", []) as Array
	for stud: Transform3D in clips(below).gives.get("stud", []):
		var at := below.placement * stud.origin
		var shape := AABB(at - Vector3(STUD_RADIUS, STUD_HEIGHT, STUD_RADIUS),
				Vector3(STUD_RADIUS * 2, STUD_HEIGHT, STUD_RADIUS * 2))
		if not solids(above).any(func(box: AABB) -> bool: return _overlap(below, shape, above, box, true)):
			continue
		if not sockets.any(func(socket: Transform3D) -> bool:
				return (above.placement * socket.origin).distance_to(at) < SLACK):
			return true
	return false


static func _overlap(a: CarData.Part, box_a: AABB, b: CarData.Part, box_b: AABB, a_is_stud := false) -> bool:
	if not box_a.grow(-SLACK).intersects(box_b.grow(-SLACK)):
		return false
	var round_a := _is_round(a) and not a_is_stud
	if round_a and _is_round(b):
		if absf(a.placement.basis.z.dot(b.placement.basis.z)) < 0.5:
			return true
		var apart := (box_a.get_center() - box_b.get_center()).slide(a.placement.basis.z.normalized())
		return apart.length() < (box_a.size.y + box_b.size.y) / 2.0 - SLACK
	if round_a:
		return _wheel_hits_box(a, box_a, box_b)
	if _is_round(b):
		return _wheel_hits_box(b, box_b, box_a)
	return true


static func _wheel_hits_box(wheel: CarData.Part, wheel_box: AABB, box: AABB) -> bool:
	var centre := wheel_box.get_center()
	var nearest := centre.clamp(box.position, box.end)
	var apart := (nearest - centre).slide(wheel.placement.basis.z.normalized())
	return apart.length() < wheel_box.size.y / 2.0 - SLACK


static func _is_round(part: CarData.Part) -> bool:
	return part.spec.role in ["wheel", "tyre"]


## The space a part fills. Hollow parts list several boxes in the catalogue. A sloped
## part lists steps to build against, and is one box in a crash.
static func solids(part: CarData.Part, to_build := true) -> Array[AABB]:
	var result: Array[AABB] = []
	var boxes: Array = part.spec.get("solids", [])
	if to_build:
		boxes = part.spec.get("steps", boxes)
	if not boxes.is_empty():
		for s: Array in boxes:
			var low := Vector3(s[0], s[1], s[2])
			result.append(part.placement * AABB(low, Vector3(s[3], s[4], s[5]) - low))
	else:
		result.append(bounds(part))
	return result


static func bounds(part: CarData.Part) -> AABB:
	var size := Vector3(part.spec.size[0], part.spec.size[1], part.spec.size[2])
	var centre := Vector3(part.spec.centre[0], part.spec.centre[1], part.spec.centre[2])
	return part.placement * AABB(centre - size / 2.0, size)


func can_add(group: Array[CarData.Part]) -> bool:
	for part in group:
		for other in parts:
			if clash(part, other):
				return false
	return parts.is_empty() or group.any(func(part: CarData.Part) -> bool:
			return parts.any(func(other: CarData.Part) -> bool: return are_joined(part, other)))


## The move that clips a group on nearest to the pointer, or null if nothing fits.
## "held" is the part under the pointer.
func find_spot(group: Array[CarData.Part], held: CarData.Part, pointer: Vector3) -> Variant:
	var moves: Dictionary[Vector3i, Dictionary] = {}
	for other in parts:
		if not bounds(other).grow(REACH).has_point(pointer):
			continue
		for part in group:
			_add_moves(moves, part, clips(part).takes, other, clips(other).gives, pointer)
			_add_moves(moves, part, clips(part).gives, other, clips(other).takes, pointer)
	var ranked := []
	for same_place: Dictionary in moves.values():
		for move: Transform3D in same_place.values():
			ranked.append([(move * bounds(held).get_center()).distance_to(pointer), move])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for candidate: Array in ranked.slice(0, 80):
		if can_add(moved(group, candidate[1])):
			return candidate[1]
	return null


static func _add_moves(moves: Dictionary[Vector3i, Dictionary], part: CarData.Part,
		own: Dictionary[String, Array], other: CarData.Part, theirs: Dictionary[String, Array],
		pointer: Vector3) -> void:
	for kind in own:
		for target: Transform3D in theirs.get(kind, []):
			var to := other.placement * target
			if to.origin.distance_to(pointer) > REACH:
				continue
			for clip: Transform3D in own[kind]:
				var from := part.placement * clip
				var turn := Basis.IDENTITY if kind == "stud" else to.basis * from.basis.inverse()
				var move := Transform3D(turn, to.origin - turn * from.origin)
				var place := Vector3i((move.origin * 2.0).round())
				moves.get_or_add(place, {})[[(turn.x * 2.0).round(), (turn.y * 2.0).round()]] = move


static func moved(group: Array[CarData.Part], move: Transform3D) -> Array[CarData.Part]:
	var result: Array[CarData.Part] = []
	for part in group:
		result.append(LdrLoader.make_part(part.id, part.colour_code, _tidy(move * part.placement)))
	return result


## Turns are quarter turns, so whole numbers stop rounding errors building up.
static func _tidy(placement: Transform3D) -> Transform3D:
	var b := placement.basis
	return Transform3D(Basis(b.x.round(), b.y.round(), b.z.round()), placement.origin.snappedf(0.5))


## Takes a part off, with everything that only it was holding on.
func lift(part: CarData.Part) -> Array[CarData.Part]:
	var root := parts[0]
	var kept: Array[CarData.Part] = []
	if part != root:
		kept.append(root)
		var next := 0
		while next < kept.size():
			for other in parts:
				if other != part and other not in kept and are_joined(kept[next], other):
					kept.append(other)
			next += 1
	var lifted: Array[CarData.Part] = []
	for other in parts:
		if other not in kept:
			lifted.append(other)
	parts = parts.filter(func(p: CarData.Part) -> bool: return p in kept)
	return lifted
