class_name LDrawLibrary
extends RefCounted
## Builds part meshes from the LDraw parts library while the game runs.
## Everything takes the part's own colour; no catalogue part has a second one.

const ROOT := "res://ldraw/"

## Triangles of each file already read, in LDU with LDraw axes.
static var _triangles: Dictionary[String, PackedVector3Array] = {}
static var _meshes: Dictionary[String, ArrayMesh] = {}


## The mesh for a part in Godot axes and metres, or null if the library lacks it.
static func mesh(id: String) -> ArrayMesh:
	if not _meshes.has(id):
		_meshes[id] = _build(_read(id + ".dat"))
		if _meshes[id] == null:
			push_warning("No LDraw model for part '%s' in %s, drawing a box" % [id, ROOT])
	return _meshes[id]


static func _build(triangles: PackedVector3Array) -> ArrayMesh:
	if triangles.is_empty():
		return null
	var scale := LdrLoader.METRES_PER_LDU
	var vertices := Transform3D(Basis.from_scale(Vector3(scale, -scale, -scale))) * triangles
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
	var built := ArrayMesh.new()
	built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return built


static func _read(file_name: String) -> PackedVector3Array:
	if _triangles.has(file_name):
		return _triangles[file_name]
	var triangles := PackedVector3Array()
	for line in _text(file_name).split("\n"):
		var fields := line.replace("\t", " ").strip_edges().split(" ", false)
		if fields.is_empty():
			continue
		match fields[0]:
			"1":
				var child := " ".join(fields.slice(14)).to_lower().replace("\\", "/")
				triangles.append_array(_placement(fields) * _read(child))
			"3":
				triangles.append_array([_point(fields, 2), _point(fields, 5), _point(fields, 8)])
			"4":
				triangles.append_array([_point(fields, 2), _point(fields, 5), _point(fields, 8)])
				triangles.append_array([_point(fields, 2), _point(fields, 8), _point(fields, 11)])
	_triangles[file_name] = triangles
	return triangles


static func _text(file_name: String) -> String:
	for folder: String in ["parts/", "p/"]:
		if FileAccess.file_exists(ROOT + folder + file_name):
			return FileAccess.get_file_as_string(ROOT + folder + file_name)
	return ""


## LDraw lists the matrix by row; Basis takes columns.
static func _placement(fields: PackedStringArray) -> Transform3D:
	return Transform3D(
			Vector3(fields[5].to_float(), fields[8].to_float(), fields[11].to_float()),
			Vector3(fields[6].to_float(), fields[9].to_float(), fields[12].to_float()),
			Vector3(fields[7].to_float(), fields[10].to_float(), fields[13].to_float()),
			_point(fields, 2))


static func _point(fields: PackedStringArray, first: int) -> Vector3:
	return Vector3(fields[first].to_float(), fields[first + 1].to_float(), fields[first + 2].to_float())
