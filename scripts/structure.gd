class_name Structure
extends RefCounted
## Parts clipped together, and how hard each joint is to pull apart.

## The push, in newton seconds, that one stud holds against.
const STUD_HOLD := 110.0
const PIN_HOLD := 900.0

class Joint:
	var a: CarData.Part
	var b: CarData.Part
	var hold: float


## Holds already worked out, by the two parts' IDs and how one sits on the other.
## Buildings repeat the same few pairs hundreds of times.
static var _known: Dictionary[Array, float] = {}

var parts: Array[CarData.Part] = []
var joints: Array[Joint] = []


## Works out the joints, unless they are already known.
func _init(its_parts: Array[CarData.Part], known: Variant = null) -> void:
	parts = its_parts
	if known != null:
		joints.assign(known)
		return
	var bounds: Array[AABB] = []
	for i in parts.size():
		# Studs and pins stick out of the bounds.
		var reach := Build.bounds(parts[i]).grow(Build.STUD_RADIUS * 5.0)
		bounds.append(Build.bounds(parts[i]))
		for j in i:
			if not reach.intersects(bounds[j]):
				continue
			var pair := [parts[i].id, parts[j].id, parts[i].placement.affine_inverse() * parts[j].placement]
			if not _known.has(pair):
				_known[pair] = _hold(parts[i], parts[j])
			var hold := _known[pair]
			if hold > 0.0:
				var joint := Joint.new()
				joint.a = parts[i]
				joint.b = parts[j]
				joint.hold = hold
				joints.append(joint)


static func _hold(a: CarData.Part, b: CarData.Part) -> float:
	var studs := Build.joins(a, b, "stud") + Build.joins(b, a, "stud")
	if studs > 0:
		return studs * STUD_HOLD
	if not Build.are_joined(a, b):
		return 0.0
	# A tyre stays on its wheel.
	return INF if a.spec.role == "tyre" or b.spec.role == "tyre" else PIN_HOLD


## Pushes on some parts, with the whole thing's change of speed. A pushed part comes
## off if the push beats all its joints together. Any other part comes off if it
## takes more than its joints to change its speed that much. Returns how much push
## the broken joints took; "pieces" then gives what is left.
func hit(pushes: Dictionary[CarData.Part, float], speed_change: float) -> float:
	var holds: Dictionary[CarData.Part, float] = {}
	var loads: Dictionary[CarData.Part, float] = {}
	for part in parts:
		loads[part] = pushes.get(part, part.mass * speed_change)
	for joint in joints:
		if joint.hold == INF:
			var wheel := joint.b if joint.a.spec.role == "tyre" else joint.a
			var tyre := joint.a if wheel == joint.b else joint.b
			loads[wheel] += loads[tyre]
			continue
		holds[joint.a] = holds.get(joint.a, 0.0) + joint.hold
		holds[joint.b] = holds.get(joint.b, 0.0) + joint.hold
	var off: Dictionary[CarData.Part, bool] = {}
	for part in holds:
		if loads[part] > holds[part]:
			off[part] = true
	var taken := 0.0
	var kept: Array[Joint] = []
	for joint in joints:
		if joint.hold < INF and (off.has(joint.a) or off.has(joint.b)):
			taken += joint.hold
		else:
			kept.append(joint)
	joints = kept
	return taken


static func mass_of(some: Array[CarData.Part]) -> float:
	return some.reduce(func(sum: float, part: CarData.Part) -> float: return sum + part.mass, 0.0)


## The pieces that are still joined up, heaviest first.
func pieces() -> Array[Structure]:
	var neighbours: Dictionary[CarData.Part, Array] = {}
	for joint in joints:
		neighbours.get_or_add(joint.a, []).append(joint)
		neighbours.get_or_add(joint.b, []).append(joint)
	var seen: Dictionary[CarData.Part, bool] = {}
	var result: Array[Structure] = []
	for first in parts:
		if seen.has(first):
			continue
		seen[first] = true
		var group: Array[CarData.Part] = [first]
		var held: Dictionary[Joint, bool] = {}
		var i := 0
		while i < group.size():
			for joint: Joint in neighbours.get(group[i], []):
				held[joint] = true
				for part: CarData.Part in [joint.a, joint.b]:
					if not seen.has(part):
						seen[part] = true
						group.append(part)
			i += 1
		result.append(Structure.new(group, held.keys()))
	result.sort_custom(func(a: Structure, b: Structure) -> bool: return mass_of(a.parts) > mass_of(b.parts))
	return result
