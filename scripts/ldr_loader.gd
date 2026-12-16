class_name LdrLoader
extends RefCounted
## Reads a car from an LDraw .ldr file using the parts catalogue.

const CATALOGUE_PATH := "res://data/parts.json"
## One stud (20 LDU) is 0.25 m.
const METRES_PER_LDU := 0.0125
const KG_PER_GRAM := 10.0
## Furthest a tyre's origin may be from its wheel's origin, in metres.
const TYRE_REACH := 10.0 * METRES_PER_LDU

## Values from the official LDConfig.ldr.
const COLOURS := {
	"0": Color("#1B2A34"), "1": Color("#1E5AA8"), "2": Color("#00852B"),
	"4": Color("#B40000"), "14": Color("#FAC80A"), "15": Color("#F4F4F4"),
	"25": Color("#D67923"), "71": Color("#969696"), "72": Color("#646464"),
}


static func load_car(path: String) -> CarData:
	var car := CarData.new()
	car.name = path.get_file().get_basename()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_warn(car, "%s: cannot open file" % path)
		return car
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE_PATH))

	var line_number := 0
	while not file.eof_reached():
		var fields := file.get_line().replace("\t", " ").strip_edges().split(" ", false)
		line_number += 1
		if fields.is_empty() or fields[0] != "1":
			continue
		var where := "%s line %d" % [path, line_number]
		if fields.size() < 15 or not _all_numbers(fields.slice(2, 14)):
			_warn(car, "%s: malformed part line, skipped" % where)
			continue
		var id := " ".join(fields.slice(14)).to_lower().trim_suffix(".dat")
		if not catalogue.has(id):
			_warn(car, "%s: unknown part '%s', skipped" % [where, id])
			continue
		var spec: Dictionary = catalogue[id]
		var part := CarData.Part.new()
		part.id = id
		part.spec = spec
		part.where = where
		part.transform = _to_godot(fields)
		part.centre = part.transform * _ldraw_vector(spec.centre)
		part.size = _vector(spec.size) * METRES_PER_LDU
		part.mass = spec.mass_g * KG_PER_GRAM
		part.colour = COLOURS.get(fields[1], Color.GRAY)
		car.parts.append(part)

	_add_totals(car)
	_pair_wheels(car)
	return car


static func _add_totals(car: CarData) -> void:
	var moment := Vector3.ZERO
	for part in car.parts:
		car.mass += part.mass
		moment += part.centre * part.mass
		car.engine_power += part.spec.get("engine_power", 0.0)
		car.fuel_capacity += part.spec.get("fuel_capacity", 0.0)
	if car.mass > 0.0:
		car.centre_of_gravity = moment / car.mass


static func _pair_wheels(car: CarData) -> void:
	var tyres := car.parts.filter(func(p: CarData.Part) -> bool: return p.spec.role == "tyre")
	for rim in car.parts:
		if rim.spec.role != "wheel":
			continue
		var tyre: CarData.Part = null
		for candidate: CarData.Part in tyres:
			if candidate.transform.origin.distance_to(rim.transform.origin) <= TYRE_REACH:
				tyre = candidate
				break
		if tyre == null:
			_warn(car, "%s: wheel '%s' has no tyre, so it will not drive" % [rim.where, rim.id])
			continue
		tyres.erase(tyre)
		if rim.id not in tyre.spec.fits:
			_warn(car, "%s: tyre '%s' does not fit wheel '%s', so it will not drive"
					% [tyre.where, tyre.id, rim.id])
			continue
		var wheel := CarData.Wheel.new()
		wheel.position = tyre.centre
		wheel.radius = tyre.size.y / 2.0
		wheel.grip_tarmac = tyre.spec.grip_tarmac
		wheel.grip_rough = tyre.spec.grip_rough
		wheel.rolling_resistance = tyre.spec.rolling_resistance
		wheel.parts = [rim, tyre]
		car.wheels.append(wheel)
	for tyre: CarData.Part in tyres:
		_warn(car, "%s: tyre '%s' is not on a wheel" % [tyre.where, tyre.id])


## LDraw has -Y up and Godot has +Y up. Flipping Y and Z together is a half turn
## about X, so nothing is mirrored. The front of a car is -Z in LDraw, +Z in Godot.
static func _to_godot(fields: PackedStringArray) -> Transform3D:
	var n: Array[float] = []
	for field in fields.slice(2, 14):
		n.append(field.to_float())
	# LDraw lists the matrix by row; Basis takes columns.
	var basis := Basis(
			Vector3(n[3], -n[6], -n[9]),
			Vector3(-n[4], n[7], n[10]),
			Vector3(-n[5], n[8], n[11]))
	return Transform3D(basis, _ldraw_vector(n.slice(0, 3)))


static func _ldraw_vector(v: Array) -> Vector3:
	return Vector3(v[0], -v[1], -v[2]) * METRES_PER_LDU


static func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


static func _all_numbers(fields: PackedStringArray) -> bool:
	for field in fields:
		if not field.is_valid_float():
			return false
	return true


static func _warn(car: CarData, message: String) -> void:
	car.warnings.append(message)
	push_warning(message)
