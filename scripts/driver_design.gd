class_name DriverDesign
extends RefCounted
## A minifigure as LDraw text. Each change rewrites the lines for one piece, so the
## pose comes from the design it started as.

## What marks the lines of each piece. Anything else is worn on the head.
const PIECES := {"Hips": "3815", "Right leg": "3816", "Left leg": "3817", "Body": "973",
		"Right arm": "3818", "Left arm": "3819", "Hands": "3820", "Face": "3626"}
const UPRIGHT := "1 0 0 0 1 0 0 0 1"
const SITTING := "1 0 0 0 0 1 0 -1 0"

## The player's own driver: a file in the saved game, and its part ID in a car.
static var player := "player 1.ldr"
## The part IDs of drivers from other saved games, one for each player in Rivals.
const GUESTS: Array[String] = ["rival 1.ldr", "rival 2.ldr"]

var name := ""
var _lines: PackedStringArray = []


static func player_exists() -> bool:
	return not SavedGame.folder.is_empty() and FileAccess.file_exists(SavedGame.folder + player)


static func read(id: String) -> DriverDesign:
	return parse(LDrawLibrary.text(id))


static func parse(source: String) -> DriverDesign:
	var design := DriverDesign.new()
	var lines := source.split("\n", false)
	design.name = lines[0].trim_prefix("0 ")
	design.copy(lines)
	return design


## Takes the look of another design, but not its name.
func copy(lines: PackedStringArray) -> void:
	_lines = PackedStringArray(Array(lines).filter(func(line: String) -> bool: return line.begins_with("1 ")))


func text() -> String:
	return "0 %s\n0 Name: %s\n%s\n" % [name, player, "\n".join(_lines)]


func standing() -> String:
	return text().replace(SITTING, UPRIGHT)


## The figure as a separate piece of LDraw text for each part that moves.
## Hands go with their arms, and what is worn goes with the head.
func joints(is_seated: bool) -> Dictionary[String, String]:
	var result: Dictionary[String, String] = {}
	for line in (text() if is_seated else standing()).split("\n", false):
		if not line.begins_with("1 "):
			continue
		var joint := _piece(line)
		match joint:
			"Hands":
				joint = "Right arm" if line.get_slice(" ", 2).to_float() < 0.0 else "Left arm"
			"Face":
				joint = "Head"
			"Hips":
				joint = "Body"
		result[joint] = result.get(joint, "") + line + "\n"
	return result


func save_as_player() -> Error:
	var file := FileAccess.open(SavedGame.folder + player, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text())
	LDrawLibrary.forget(player)
	return OK


func recolour(piece: String, code: String) -> void:
	for i in _lines.size():
		if _piece(_lines[i]) == piece:
			var fields := _lines[i].split(" ")
			fields[1] = code
			_lines[i] = " ".join(fields)
			# What follows on the head is a visor or goggles, with its own colour.
			if piece == "Head":
				return


## Swaps the face or the body for another part.
func swap(piece: String, id: String, code: String) -> void:
	for i in _lines.size():
		if _piece(_lines[i]) == piece:
			var fields := _lines[i].split(" ")
			fields[1] = code
			fields[14] = id + ".dat"
			_lines[i] = " ".join(fields)


## Swaps the legs for a set from the library: hips and two legs, stood up.
func wear_legs(id: String, code: String) -> void:
	for line in LDrawLibrary.text(LDrawLibrary.file_name(id)).split("\n"):
		if line.begins_with("1 "):
			swap(_piece(line.strip_edges()), line.get_slice(" ", 14).strip_edges().trim_suffix(".dat"), code)


func bare_head() -> void:
	_lines = PackedStringArray(Array(_lines).filter(func(line: String) -> bool: return _piece(line) != "Head"))


## Hair, a hat or a helmet, in place of whatever was worn. "extra" is a part that
## goes with it, such as a visor.
func wear(id: String, code: String, extra := {}) -> void:
	bare_head()
	var at := PackedStringArray()
	for line in _lines:
		if _piece(line) == "Face":
			at = line.split(" ")
	_lines.append("1 %s %s %s %s 1 0 0 0 1 0 0 0 1 %s.dat" % [code, at[2], at[3], at[4], id])
	if not extra.is_empty():
		_lines.append("1 %s %s %s %s 1 0 0 0 1 0 0 0 1 %s.dat" % [extra.colour, at[2],
				at[3].to_float() + extra.y, at[4].to_float() + extra.z, extra.id])


## The part ID and colour code of a piece, or nothing if there is none.
func part_of(piece: String) -> PackedStringArray:
	for line in _lines:
		if _piece(line) == piece:
			return [line.get_slice(" ", 14).trim_suffix(".dat"), line.get_slice(" ", 1)]
	return []


static func _piece(line: String) -> String:
	var id := line.get_slice(" ", 14)
	for piece: String in PIECES:
		if id.begins_with(PIECES[piece]):
			return piece
	return "Head"
