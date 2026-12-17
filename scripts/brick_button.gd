class_name BrickButton
extends Button
## A row of bricks with its caption in letter tiles.

const SIZE := Vector2(504, 64)
## The length of the row, in studs. The caption starts one stud in.
const STUDS := 12
const STUD := 20.0
## A 1 x 1 tile for each letter. The print is silver, which is hard to read, so it is
## drawn in white.
const LETTER := "3070bpt%s"
const PRINT := "80"
const FONT_SIZE := 34
const DIMMED := Color(1, 1, 1, 0.35)


func _init(caption: String, colour: String, action: Callable) -> void:
	name = caption
	custom_minimum_size = SIZE
	focus_mode = Control.FOCUS_NONE
	pressed.connect(action)
	if not LDrawLibrary.is_installed():
		text = caption
		theme = Garage.tray_theme()
		add_theme_font_size_override("font_size", FONT_SIZE)
		return
	flat = true
	expand_icon = true
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_color_override("icon_hover_color", Color(1.3, 1.3, 1.3))
	add_theme_color_override("icon_pressed_color", Color(0.75, 0.75, 0.75))
	add_theme_color_override("icon_disabled_color", DIMMED)
	icon = _picture(_bricks(caption, colour))


## The row as LDraw text: a 1 x 8 and a 1 x 4 brick, and the tiles.
static func _bricks(caption: String, colour: String) -> String:
	const PLACE := "1 %s %f %f 0 1 0 0 0 1 0 0 0 1 %s.dat\n"
	var result := PLACE % [colour, 4.0 * STUD, 0.0, "3008"] + PLACE % [colour, 10.0 * STUD, 0.0, "3010"]
	for i in caption.length():
		if caption[i] != " ":
			result += PLACE % ["0", (i + 1.5) * STUD, -8.0, LETTER % caption[i].to_lower()]
	return result


func _picture(source: String) -> ViewportTexture:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE * 2.0)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var row := MeshInstance3D.new()
	row.mesh = LDrawLibrary.mesh_from(source)
	PartVisual.paint(row, Color.GRAY)
	for i in row.mesh.get_surface_count():
		if (row.mesh as ArrayMesh).surface_get_name(i) == PRINT:
			row.set_surface_override_material(i, PartVisual.material(Color.WHITE))
	view.add_child(row)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-1.1, 0.4, 0)
	view.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = (STUDS + 0.2) * STUD * LdrLoader.METRES_PER_LDU
	view.add_child(camera)
	var middle := row.mesh.get_aabb().get_center()
	camera.look_at_from_position(middle + Vector3(0, 3, 1), middle)
	add_child(view)
	return view.get_texture()
