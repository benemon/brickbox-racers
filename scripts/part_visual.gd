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
		material_override = _material(part.colour, false)
		return
	paint(self, part.colour, part.spec.role == "tyre")


## Colours a model from the LDraw library. Surfaces with no colour of their own
## take the one given.
static func paint(visual: MeshInstance3D, colour: Color, is_rubber := false) -> void:
	for i in visual.mesh.get_surface_count():
		var code: String = (visual.mesh as ArrayMesh).surface_get_name(i)
		visual.set_surface_override_material(i,
				_material(colour if code == LDrawLibrary.PART_COLOUR else LdrLoader.colour(code), is_rubber))


static func _material(colour: Color, is_rubber: bool) -> StandardMaterial3D:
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
