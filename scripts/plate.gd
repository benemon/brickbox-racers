class_name Plate
extends VBoxContainer
## Rows of tiles on the studs of a big grey plate.

## The width of a stud's square on the screen. A tile is a little smaller than its studs.
const SQUARE := 30.5
const GAP := 4.0
## How much finer the picture of a stud is than the screen.
const DETAIL := 4.0
## How far the view leans, so that the sides of the studs show.
const LEAN := 0.5
## An 8 x 8 plate in dark grey.
const PLATE := "1 72 0 0 0 1 0 0 0 1 0 0 0 1 41539.dat"

var _stud: ViewportTexture


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not LDrawLibrary.is_installed():
		return
	var view := SubViewport.new()
	view.size = Vector2i(Vector2(1.0, cos(LEAN)) * SQUARE * DETAIL)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var plate := MeshInstance3D.new()
	plate.mesh = LDrawLibrary.mesh_from(PLATE)
	PartVisual.paint(plate, Color.GRAY)
	view.add_child(plate)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-1.2, 0.5, 0)
	# Shine would differ across the square, and show where the squares meet.
	light.light_specular = 0.0
	view.add_child(light)
	# One stud from the middle of the plate, so that the squares join up without a seam.
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = BrickButton.STUD * LdrLoader.METRES_PER_LDU
	camera.position = Vector3(0.5, 4.0 * cos(LEAN), 0.5 + 4.0 * sin(LEAN)) * camera.size
	camera.rotation.x = LEAN - PI / 2.0
	view.add_child(camera)
	add_child(view, false, Node.INTERNAL_MODE_FRONT)
	_stud = view.get_texture()


func _draw() -> void:
	if _stud:
		var shrink := Vector2(SQUARE, SQUARE) / _stud.get_size()
		draw_set_transform(Vector2.ONE * -GAP / 2.0, 0.0, shrink)
		draw_texture_rect(_stud, Rect2(Vector2.ZERO, (size + Vector2.ONE * GAP) / shrink), true)


## The size of a tile that covers this many studs.
static func tile_size(across: int, down: int) -> Vector2:
	return Vector2(across, down) * SQUARE - Vector2.ONE * GAP


## A dark 2 x 12 tile with white print, so that it does not look like a part to pick.
func add_heading(text: String) -> void:
	var heading := Label.new()
	heading.text = text
	heading.custom_minimum_size = tile_size(12, 2)
	heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var box := tile(false)
	box.bg_color = LdrLoader.colour("0")
	box.border_color = box.bg_color.lightened(0.12)
	box.set_border_width_all(2)
	box.content_margin_left = 16
	heading.add_theme_stylebox_override("normal", box)
	add_child(heading)


## A light grey tile, with a white sticker that leaves its edge showing.
static func tile(is_lit: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color.WHITE if is_lit else Color(0.93, 0.95, 0.97)
	box.border_color = Color(0.9, 0.9, 0.9) if is_lit else Color(0.64, 0.65, 0.66)
	box.set_border_width_all(6)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(4)
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 3
	box.shadow_offset = Vector2(2, 3)
	return box


## Outlines a tile while it is the one picked.
static func show_selected(card: Button) -> void:
	card.draw.connect(func() -> void:
		if card.button_pressed:
			card.draw_rect(Rect2(Vector2.ZERO, card.size).grow(-2.0), Color(0.1, 0.15, 0.25), false, 4.0))


## Draws the light on the edges of a tile, and a soft shine across it.
static func shine(on: Control) -> void:
	var far := on.size - Vector2.ONE
	on.draw_polyline([Vector2(1, far.y), Vector2.ONE, Vector2(far.x, 1)], Color(1, 1, 1, 0.8), 2.0)
	on.draw_polyline([Vector2(1, far.y), far, Vector2(far.x, 1)], Color(0, 0, 0, 0.35), 2.0)
	var clear := Color(1, 1, 1, 0)
	var bright := Color(1, 1, 1, 0.3)
	var edges := [0.3, 0.6, 0.9].map(func(along: float) -> Array:
		return [Vector2(minf(on.size.x, on.size.y * along), 0), Vector2(0, on.size.y * along)])
	on.draw_polygon([edges[0][0], edges[1][0], edges[1][1], edges[0][1]], [clear, bright, bright, clear])
	on.draw_polygon([edges[1][0], edges[2][0], edges[2][1], edges[1][1]], [bright, clear, clear, bright])
