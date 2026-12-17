class_name PartVisual
extends MeshInstance3D
## Draws one part: its LDraw model, or a plain box if there isn't one.

## Draws edges just in front of the faces they lie on, and fades them out far away.
const EDGE_SHADER := "shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec4 colour : source_color;
varying float fade;
void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	fade = 1.0 - smoothstep(3.0, 14.0, -seen.z);
	seen.xyz *= 0.998;
	POSITION = PROJECTION_MATRIX * seen;
}
void fragment() {
	ALBEDO = colour.rgb;
	ALPHA = colour.a * fade;
}"

const EDGE_RANGE := 14.0

static var _edge_materials: Dictionary[Color, ShaderMaterial] = {}
static var _materials: Dictionary[String, StandardMaterial3D] = {}


func _init(part: CarData.Part) -> void:
	transform = part.transform
	mesh = LDrawLibrary.mesh(part.id)
	if mesh == null:
		var box := BoxMesh.new()
		box.size = part.size
		mesh = box
		transform.origin = part.centre
		material_override = material(part.colour, false)
		return
	paint(self, part.colour, part.spec.role == "tyre")


## Colours a model from the LDraw library. Surfaces with no colour of their own
## take the one given.
static func paint(visual: MeshInstance3D, colour: Color, is_rubber := false) -> void:
	for i in visual.mesh.get_surface_count():
		var code: String = (visual.mesh as ArrayMesh).surface_get_name(i)
		visual.set_surface_override_material(i,
				material(colour if code == LDrawLibrary.PART_COLOUR else LdrLoader.colour(code), is_rubber))
	_draw_edges(visual, colour)


## Edges are only worth drawing close up, and never in shadows.
static func _draw_edges(visual: MeshInstance3D, colour: Color) -> void:
	if visual.has_node(LDrawLibrary.EDGES):
		visual.get_node(LDrawLibrary.EDGES).free()
	if not visual.mesh.has_meta(LDrawLibrary.EDGES):
		return
	var edges := MeshInstance3D.new()
	edges.name = LDrawLibrary.EDGES
	edges.mesh = visual.mesh.get_meta(LDrawLibrary.EDGES)
	edges.material_override = _edge_material(colour)
	edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edges.visibility_range_end = EDGE_RANGE
	visual.add_child(edges)


static func _edge_material(colour: Color) -> ShaderMaterial:
	if not _edge_materials.has(colour):
		var made := ShaderMaterial.new()
		made.shader = Shader.new()
		made.shader.code = EDGE_SHADER
		made.set_shader_parameter("colour", Color(colour.darkened(0.5), 0.6))
		_edge_materials[colour] = made
	return _edge_materials[colour]


static func material(colour: Color, is_rubber := false) -> StandardMaterial3D:
	var key := "%s %s" % [colour.to_html(), is_rubber]
	if _materials.has(key):
		return _materials[key]
	var made := StandardMaterial3D.new()
	_materials[key] = made
	made.albedo_color = colour
	made.roughness = 0.9 if is_rubber else 0.15
	if colour.a < 1.0:
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# LDraw files mix winding directions, so draw both sides.
	made.cull_mode = BaseMaterial3D.CULL_DISABLED
	return made
