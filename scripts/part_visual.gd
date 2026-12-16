class_name PartVisual
extends MeshInstance3D
## Draws one part: its LDraw model, or a plain box if there isn't one.

static var _materials: Dictionary[String, StandardMaterial3D] = {}


func _init(part: CarData.Part) -> void:
	transform = part.transform
	mesh = LDrawLibrary.mesh(part.id)
	if mesh == null:
		var box := BoxMesh.new()
		box.size = part.size
		mesh = box
		transform.origin = part.centre
		material_override = _material(part, part.colour)
		return
	for i in mesh.get_surface_count():
		var code: String = (mesh as ArrayMesh).surface_get_name(i)
		var colour := part.colour if code == LDrawLibrary.PART_COLOUR else LdrLoader.colour(code)
		set_surface_override_material(i, _material(part, colour))


static func _material(part: CarData.Part, colour: Color) -> StandardMaterial3D:
	var is_rubber: bool = part.spec.role == "tyre"
	var key := "%s %s" % [colour.to_html(), is_rubber]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	_materials[key] = material
	material.albedo_color = colour
	material.roughness = 0.9 if is_rubber else 0.25
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# LDraw files mix winding directions, so draw both sides.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
