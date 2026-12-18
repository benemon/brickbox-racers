class_name LDrawLibrary
extends RefCounted
## Reads part models, and the studs and tubes on them, from the LDraw parts
## library while the game runs.

const ROOT := "res://ldraw/"
## Ready-made minifigures, each an LDraw model of library parts.
const DRIVERS := "res://drivers/"
## The colour code meaning "whatever colour the part is".
const PART_COLOUR := "16"
## The name under which a mesh carries another with its edge lines.
const EDGES := "edges"
## Faces that meet at less than this are one curved surface, in radians.
const SMOOTH_ANGLE := 0.6
## Corners closer than this are the same one, in metres.
const WELD := 0.0005


## One .dat file, in LDU with LDraw axes.
class Model:
	## Triangle corners for each colour code.
	var triangles: Dictionary[String, PackedVector3Array] = {}
	## Both ends of each edge line.
	var edges: PackedVector3Array = []
	## Name and placement of each stud or tube primitive.
	var studs: Array[Array] = []


static var _models: Dictionary[String, Model] = {}
static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _colours: Dictionary[String, Color] = {}
## Where to find the drivers that are not in the library or the game being played, by file.
static var guests: Dictionary[String, String] = {}


static func is_installed() -> bool:
	return DirAccess.dir_exists_absolute(ROOT + "parts")


static func model(id: String) -> Model:
	return _read(file_name(id))


static func file_name(id: String) -> String:
	return id if id.ends_with(".ldr") else id + ".dat"


## A colour from the library's own table, for codes the catalogue does not use.
static func colour(code: String) -> Color:
	if _colours.is_empty():
		for line in FileAccess.get_file_as_string(ROOT + "LDConfig.ldr").split("\n"):
			var fields := line.strip_edges().split(" ", false)
			if fields.size() > 6 and fields[1] == "!COLOUR":
				var alpha := fields.find("ALPHA")
				_colours[fields[4]] = Color(Color(fields[6]), 1.0 if alpha < 0 else fields[alpha + 1].to_int() / 255.0)
	return _colours.get(code, Color.GRAY)


## The mesh for a part in Godot axes and metres, or null if the library lacks it.
## Each surface is named after its LDraw colour code.
static func mesh(id: String) -> ArrayMesh:
	if not _meshes.has(id):
		_meshes[id] = _build(model(id))
		if _meshes[id] == null:
			push_warning("No LDraw model for part '%s' in %s, drawing a box" % [id, ROOT])
	return _meshes[id]


## The mesh for LDraw text that is not a library part.
static func mesh_from(source: String) -> ArrayMesh:
	return _build(_parse(source))


## Reads a file again next time, after it has changed.
static func forget(id: String) -> void:
	_models.erase(file_name(id))
	_meshes.erase(id)


static func _build(source: Model) -> ArrayMesh:
	if source.triangles.is_empty():
		return null
	var built := ImporterMesh.new()
	for code in source.triangles:
		var vertices := LdrLoader.TO_GODOT * source.triangles[code]
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var normals := _normals(vertices)
		for i in vertices.size():
			surface.set_normal(normals[i])
			surface.add_vertex(vertices[i])
		surface.index()
		built.add_surface(Mesh.PRIMITIVE_TRIANGLES, surface.commit_to_arrays(), [], {}, null, code)
	# Far away, the engine draws simpler versions.
	built.generate_lods(rad_to_deg(SMOOTH_ANGLE), 0.0, [])
	var result := built.get_mesh()
	if not source.edges.is_empty():
		var lines := []
		lines.resize(Mesh.ARRAY_MAX)
		lines[Mesh.ARRAY_VERTEX] = LdrLoader.TO_GODOT * source.edges
		var edges := ArrayMesh.new()
		edges.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, lines)
		result.set_meta(EDGES, edges)
	return result


## A normal for each triangle corner, shared between faces that meet at a shallow
## angle so that round parts look round.
static func _normals(vertices: PackedVector3Array) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var meeting: Dictionary[Vector3i, PackedInt32Array] = {}
	for i in range(0, vertices.size(), 3):
		faces.append((vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).normalized())
		for corner in 3:
			var place := Vector3i((vertices[i + corner] / WELD).round())
			if not meeting.has(place):
				meeting[place] = PackedInt32Array()
			meeting[place].append(faces.size() - 1)
	var shallow := cos(SMOOTH_ANGLE)
	var normals := PackedVector3Array()
	for i in vertices.size():
		var own := faces[i / 3]
		var sum := Vector3.ZERO
		for face in meeting[Vector3i((vertices[i] / WELD).round())]:
			# LDraw files mix winding directions, so a neighbour may face the other way.
			var facing := faces[face].dot(own)
			if absf(facing) > shallow:
				sum += faces[face] * signf(facing)
		normals.append(sum.normalized())
	return normals


static func _read(file: String) -> Model:
	if _models.has(file):
		return _models[file]
	_models[file] = _parse(text(file))
	return _models[file]


static func _parse(source: String) -> Model:
	var result := Model.new()
	for line in source.split("\n"):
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
				result.edges.append_array(placement * child.edges)
				if child_name.begins_with("stud"):
					result.studs.append([child_name, placement])
				else:
					for stud in child.studs:
						result.studs.append([stud[0], placement * stud[1]])
			"2":
				result.edges.append_array([_point(fields, 2), _point(fields, 5)])
			"3":
				_add(result, fields[1], [_point(fields, 2), _point(fields, 5), _point(fields, 8)])
			"4":
				_add(result, fields[1], [_point(fields, 2), _point(fields, 5), _point(fields, 8),
						_point(fields, 2), _point(fields, 8), _point(fields, 11)])
	return result


static func _add(to: Model, code: String, triangles: PackedVector3Array) -> void:
	if not to.triangles.has(code):
		to.triangles[code] = PackedVector3Array()
	to.triangles[code].append_array(triangles)


static func text(file: String) -> String:
	if guests.has(file):
		return FileAccess.get_file_as_string(guests[file])
	for folder: String in [ROOT + "parts/", ROOT + "p/", DRIVERS, SavedGame.folder, Circuit.FOLDER]:
		if FileAccess.file_exists(folder + file):
			return FileAccess.get_file_as_string(folder + file)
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
