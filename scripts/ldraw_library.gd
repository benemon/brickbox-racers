class_name LDrawLibrary
extends RefCounted
## Reads part models, and the studs and tubes on them, from the LDraw parts
## library while the game runs.

const ROOT := "res://ldraw/"
## The colour code meaning "whatever colour the part is".
const PART_COLOUR := "16"


## One .dat file, in LDU with LDraw axes.
class Model:
	## Triangle corners for each colour code.
	var triangles: Dictionary[String, PackedVector3Array] = {}
	## Name and placement of each stud or tube primitive.
	var studs: Array[Array] = []


static var _models: Dictionary[String, Model] = {}
static var _meshes: Dictionary[String, ArrayMesh] = {}


static func is_installed() -> bool:
	return DirAccess.dir_exists_absolute(ROOT + "parts")


static func model(id: String) -> Model:
	return _read(id + ".dat")


## The mesh for a part in Godot axes and metres, or null if the library lacks it.
## Each surface is named after its LDraw colour code.
static func mesh(id: String) -> ArrayMesh:
	if not _meshes.has(id):
		_meshes[id] = _build(model(id))
		if _meshes[id] == null:
			push_warning("No LDraw model for part '%s' in %s, drawing a box" % [id, ROOT])
	return _meshes[id]


static func _build(source: Model) -> ArrayMesh:
	if source.triangles.is_empty():
		return null
	var built := ArrayMesh.new()
	for code in source.triangles:
		var vertices := LdrLoader.TO_GODOT * source.triangles[code]
		var normals := PackedVector3Array()
		normals.resize(vertices.size())
		for i in range(0, vertices.size(), 3):
			var normal := (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).normalized()
			for corner in 3:
				normals[i + corner] = normal
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		built.surface_set_name(built.get_surface_count() - 1, code)
	return built


static func _read(file_name: String) -> Model:
	if _models.has(file_name):
		return _models[file_name]
	var result := Model.new()
	for line in _text(file_name).split("\n"):
		var fields := line.replace("\t", " ").strip_edges().split(" ", false)
		if fields.is_empty():
			continue
		match fields[0]:
			"1":
				var child_name := " ".join(fields.slice(14)).to_lower().replace("\\", "/")
				var child := _read(child_name)
				var placement := placement_from(fields)
				for code in child.triangles:
					_add(result, fields[1] if code == PART_COLOUR else code, placement * child.triangles[code])
				if child_name.begins_with("stud"):
					result.studs.append([child_name, placement])
				else:
					for stud in child.studs:
						result.studs.append([stud[0], placement * stud[1]])
			"3":
				_add(result, fields[1], [_point(fields, 2), _point(fields, 5), _point(fields, 8)])
			"4":
				_add(result, fields[1], [_point(fields, 2), _point(fields, 5), _point(fields, 8),
						_point(fields, 2), _point(fields, 8), _point(fields, 11)])
	_models[file_name] = result
	return result


static func _add(to: Model, code: String, triangles: PackedVector3Array) -> void:
	if not to.triangles.has(code):
		to.triangles[code] = PackedVector3Array()
	to.triangles[code].append_array(triangles)


static func _text(file_name: String) -> String:
	for folder: String in ["parts/", "p/"]:
		if FileAccess.file_exists(ROOT + folder + file_name):
			return FileAccess.get_file_as_string(ROOT + folder + file_name)
	return ""


## The position and matrix of a type 1 line. LDraw lists the matrix by row;
## Transform3D takes columns.
static func placement_from(fields: PackedStringArray) -> Transform3D:
	return Transform3D(
			Vector3(fields[5].to_float(), fields[8].to_float(), fields[11].to_float()),
			Vector3(fields[6].to_float(), fields[9].to_float(), fields[12].to_float()),
			Vector3(fields[7].to_float(), fields[10].to_float(), fields[13].to_float()),
			_point(fields, 2))


static func _point(fields: PackedStringArray, first: int) -> Vector3:
	return Vector3(fields[first].to_float(), fields[first + 1].to_float(), fields[first + 2].to_float())
