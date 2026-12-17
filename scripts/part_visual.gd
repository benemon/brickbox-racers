class_name PartVisual
extends MeshInstance3D
## Draws one part: its LDraw model, or a plain box if there isn't one.

## A faint shadow along each edge, as where two bricks meet. Drawn just in front of the
## faces it lies on, and faded out far away.
const EDGE_SHADER := "shader_type spatial;
render_mode unshaded, shadows_disabled;
varying float fade;
void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	fade = 1.0 - smoothstep(3.0, 14.0, -seen.z);
	seen.xyz *= 0.998;
	POSITION = PROJECTION_MATRIX * seen;
}
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.12 * fade;
}"

const EDGE_RANGE := 14.0

static var _edge_material: ShaderMaterial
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
	_draw_edges(visual)


## Edges are only worth drawing close up, and never in shadows.
static func _draw_edges(visual: MeshInstance3D) -> void:
	if visual.has_node(LDrawLibrary.EDGES):
		visual.get_node(LDrawLibrary.EDGES).free()
	if not visual.mesh.has_meta(LDrawLibrary.EDGES):
		return
	var edges := MeshInstance3D.new()
	edges.name = LDrawLibrary.EDGES
	edges.mesh = visual.mesh.get_meta(LDrawLibrary.EDGES)
	if _edge_material == null:
		_edge_material = ShaderMaterial.new()
		_edge_material.shader = Shader.new()
		_edge_material.shader.code = EDGE_SHADER
	edges.material_override = _edge_material
	edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edges.visibility_range_end = EDGE_RANGE
	visual.add_child(edges)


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
