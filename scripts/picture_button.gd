class_name PictureButton
extends Button
## A shiny 4 x 4 tile, with a sticker of a model and its name.

const SIZE := 4.0 * Plate.SQUARE - Plate.GAP


## "span" is how much the picture shows, in metres. "view" is where it is seen from.
func _init(caption: String, visual: Node3D, middle: Vector3, view: Vector3, span: float) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * int(SIZE * 2.0)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.add_child(visual)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.9, 0.2, 0)
	viewport.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = span
	viewport.add_child(camera)
	camera.look_at_from_position(middle + view, middle)
	add_child(viewport)

	icon = viewport.get_texture()
	expand_icon = true
	text = caption
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	add_theme_font_size_override("font_size", 17)
	custom_minimum_size = Plate.tile_size(4, 4)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, Plate.tile(state != "normal"))
	draw.connect(Plate.shine.bind(self))
	focus_mode = Control.FOCUS_NONE


## A picture of LDraw text, such as a driver, from the front.
static func of_text(caption: String, source: String) -> PictureButton:
	var visual := MeshInstance3D.new()
	visual.mesh = LDrawLibrary.mesh_from(source)
	PartVisual.paint(visual, Color.GRAY)
	var box := visual.mesh.get_aabb()
	return PictureButton.new(caption, visual, box.get_center(), Vector3(1, 0.5, 4),
			maxf(box.size.x, box.size.y) * 1.15)
