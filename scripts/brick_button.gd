class_name BrickButton
extends Button
## A row of bricks with its caption on the front, in letter tiles.

const SIZE := Vector2(588, 68)
## The length of the row, in studs, and of the game's name on the main menu.
const STUDS := 14
const TITLE_STUDS := 16
## The brick that follows a 1 x 8 to make each length.
const SECOND_BRICK := {STUDS: "3009", TITLE_STUDS: "3008"}
const STUD := 20.0
## A 1 x 1 tile for each letter. The print is silver, which is hard to read, so it is
## drawn in white.
const LETTER := "3070bpt%s"
const BLANK := "3070b"
const PRINT := "80"
const FONT_SIZE := 34
const LIT := Color(1.4, 1.4, 1.4)
const DIMMED := Color(1, 1, 1, 0.35)


func _init(caption: String, colour: String, action: Callable, scaled := 1.0, studs := STUDS) -> void:
	name = caption
	custom_minimum_size = SIZE * Vector2(float(studs) / STUDS, 1.0) * scaled
	focus_mode = Control.FOCUS_ALL if action.is_valid() else Control.FOCUS_NONE
	if action.is_valid():
		pressed.connect(action)
	if not LDrawLibrary.is_installed():
		text = caption
		theme = Garage.tray_theme()
		add_theme_font_size_override("font_size", FONT_SIZE)
		return
	flat = true
	expand_icon = true
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_color_override("icon_hover_color", LIT)
	add_theme_color_override("icon_focus_color", LIT)
	mouse_entered.connect(grab_focus)
	add_theme_color_override("icon_pressed_color", Color(0.75, 0.75, 0.75))
	add_theme_color_override("icon_disabled_color", DIMMED)
	icon = _picture(_bricks(caption, colour, studs), studs)


## The row as LDraw text: two bricks, and the tiles, sunk into the front
## so that they look like a sticker.
static func _bricks(caption: String, colour: String, studs := STUDS) -> String:
	var result := "1 %s %f 0 0 1 0 0 0 1 0 0 0 1 3008.dat\n1 %s %f 0 0 1 0 0 0 1 0 0 0 1 %s.dat\n" % [
			colour, 4.0 * STUD, colour, (4.0 + studs / 2.0) * STUD, SECOND_BRICK[studs]]
	var first := (studs - caption.length() + 1) / 2.0
	for i in caption.length():
		var tile := BLANK if caption[i] == " " else LETTER % caption[i].to_lower()
		result += "1 0 %f 12 -10.5 1 0 0 0 0 -1 0 1 0 %s.dat\n" % [(first + i) * STUD, tile]
	return result


func _picture(source: String, studs: int) -> ViewportTexture:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE * Vector2(float(studs) / STUDS, 1.0) * 2.0)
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
	light.rotation = Vector3(-0.6, 0.3, 0)
	view.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = (studs + 0.2) * STUD * LdrLoader.METRES_PER_LDU
	view.add_child(camera)
	var middle := row.mesh.get_aabb().get_center()
	camera.look_at_from_position(middle + Vector3(0, 0.8, 3), middle)
	add_child(view)
	return view.get_texture()
