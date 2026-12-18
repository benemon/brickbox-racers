class_name LdrLoader
extends RefCounted
## Reads and writes cars as LDraw .ldr files, using the parts catalogue.

const CATALOGUE_PATH := "res://data/parts.json"
## One stud (20 LDU) is 0.25 m.
const METRES_PER_LDU := 0.0125
## LDU. The squares a car's front is counted in.
const FRONT_CELL := 2.0
const KG_PER_GRAM := 10.0
## Furthest a tyre's origin may be from its wheel's origin, in metres.
const TYRE_REACH := 10.0 * METRES_PER_LDU

## LDraw has -Y up and Godot has +Y up. Flipping Y and Z together is a half turn
## about X, so nothing is mirrored. The front of a car is -Z in LDraw, +Z in Godot.
const TO_GODOT := Transform3D(
		Vector3(METRES_PER_LDU, 0, 0), Vector3(0, -METRES_PER_LDU, 0), Vector3(0, 0, -METRES_PER_LDU),
		Vector3.ZERO)

## Values from the official LDConfig.ldr.
const COLOURS := {
	"0": Color("#1B2A34"), "1": Color("#1E5AA8"), "2": Color("#00852B"),
	"4": Color("#B40000"), "14": Color("#FAC80A"), "15": Color("#F4F4F4"),
	"25": Color("#D67923"), "71": Color("#969696"), "72": Color("#646464"),
	"47": Color("#FCFCFC80"),
}

static var _catalogue: Dictionary


static func catalogue() -> Dictionary:
	if _catalogue.is_empty():
		_catalogue = JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE_PATH))
		# Every driver shares one entry, apart from the name on the file's first line.
		var driver: Dictionary = _catalogue["driver"]
		_catalogue.erase("driver")
		for file in DirAccess.get_files_at(LDrawLibrary.DRIVERS):
			var title := FileAccess.get_file_as_string(LDrawLibrary.DRIVERS + file).get_slice("\n", 0)
			_catalogue[file] = driver.merged({"label": title.trim_prefix("0 ")})
		for id: String in [DriverDesign.player] + DriverDesign.GUESTS:
			_catalogue[id] = driver.merged({"label": "Driver"})
	return _catalogue


static func colour(code: String) -> Color:
	return COLOURS[code] if COLOURS.has(code) else LDrawLibrary.colour(code)


static func to_godot(placement: Transform3D) -> Transform3D:
	return TO_GODOT * placement * TO_GODOT.affine_inverse()


static func make_part(id: String, colour_code: String, placement: Transform3D) -> CarData.Part:
	var part := CarData.Part.new()
	part.id = id
	part.spec = catalogue()[id]
	part.where = "part '%s'" % id
	part.colour_code = colour_code
	part.colour = colour(colour_code)
	part.size = _vector(part.spec.size) * METRES_PER_LDU
	part.mass = part.spec.mass_g * KG_PER_GRAM
	place_part(part, placement)
	return part


static func place_part(part: CarData.Part, placement: Transform3D) -> void:
	part.placement = placement
	part.transform = to_godot(placement)
	part.centre = TO_GODOT * (placement * _vector(part.spec.centre))


static func make_car(name: String, parts: Array[CarData.Part]) -> CarData:
	var car := CarData.new()
	car.name = name
	car.parts = parts
	_add_totals(car)
	_pair_wheels(car)
	return car


static func save_car(path: String, parts: Array[CarData.Part]) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_line("0 FILE " + path.get_file())
	file.store_line("0 " + path.get_file().get_basename())
	file.store_line("0 Name: " + path.get_file())
	var drivers: PackedStringArray = []
	for part in parts:
		var p := part.placement
		var numbers: Array[float] = [p.origin.x, p.origin.y, p.origin.z]
		for row in 3:
			for column in 3:
				numbers.append(p.basis[column][row])
		var fields := numbers.map(func(n: float) -> String: return String.num(n, 4))
		file.store_line("1 %s %s %s" % [part.colour_code, " ".join(fields), LDrawLibrary.file_name(part.id)])
		if part.spec.role == "driver" and part.id not in drivers:
			drivers.append(part.id)
	# Other LDraw programs do not have the drivers, so the car file carries them.
	for id in drivers:
		file.store_line("0 FILE " + id)
		file.store_string(LDrawLibrary.text(id))
	return OK


static func load_car(path: String) -> CarData:
	var car := read(path)
	_add_totals(car)
	_pair_wheels(car)
	for warning in car.warnings:
		push_warning(warning)
	return car


## Reads only the parts in a file, whether or not they make a car.
static func read(path: String) -> CarData:
	var car := CarData.new()
	car.name = path.get_file().get_basename()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_warn(car, "%s: cannot open file" % path)
		return car

	var line_number := 0
	while not file.eof_reached():
		var fields := file.get_line().replace("\t", " ").strip_edges().split(" ", false)
		line_number += 1
		if line_number > 1 and fields.size() > 1 and fields[0] == "0" and fields[1] == "FILE":
			break
		if fields.is_empty() or fields[0] != "1":
			continue
		var where := "%s line %d" % [path, line_number]
		if fields.size() < 15 or not _all_numbers(fields.slice(2, 14)):
			_warn(car, "%s: malformed part line, skipped" % where)
			continue
		var id := " ".join(fields.slice(14)).to_lower().trim_suffix(".dat")
		if not catalogue().has(id):
			_warn(car, "%s: unknown part '%s', skipped" % [where, id])
			continue
		var part := make_part(id, fields[1], LDrawLibrary.placement_from(fields))
		part.where = where
		car.parts.append(part)
	return car


static func _add_totals(car: CarData) -> void:
	var moment := Vector3.ZERO
	for part in car.parts:
		car.mass += part.mass
		moment += part.centre * part.mass
		car.engine_power += part.spec.get("engine_power", 0.0)
		car.thrust += part.spec.get("thrust", 0.0)
		car.fuel_capacity += part.spec.get("fuel_capacity", 0.0)
	if car.mass > 0.0:
		car.centre_of_gravity = moment / car.mass
	var seen: Dictionary[Vector2i, bool] = {}
	for part in car.parts:
		for box in Build.solids(part):
			for x in range(floori(box.position.x / FRONT_CELL), ceili(box.end.x / FRONT_CELL)):
				for y in range(floori(box.position.y / FRONT_CELL), ceili(box.end.y / FRONT_CELL)):
					seen[Vector2i(x, y)] = true
	car.frontal_area = seen.size() * (FRONT_CELL * METRES_PER_LDU) ** 2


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
		if absf(rim.transform.basis.z.x) < 0.9:
			_warn(car, "%s: wheel '%s' points sideways, so it will not drive" % [rim.where, rim.id])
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


static func _vector(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


static func _all_numbers(fields: PackedStringArray) -> bool:
	for field in fields:
		if not field.is_valid_float():
			return false
	return true


static func _warn(car: CarData, message: String) -> void:
	car.warnings.append(message)
