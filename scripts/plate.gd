class_name Plate
extends VBoxContainer
## Rows of tiles, sized in squares.

## The width of a square on the screen. A tile is a little smaller than its squares.
const SQUARE := 30.5
const GAP := 4.0
## What the panels and their writing are painted.
const BEHIND := Color(0.063, 0.078, 0.102, 0.97)
const WRITING := Color(0.91, 0.93, 0.95)
const DIM := Color(0.68, 0.72, 0.77)


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


## The size of a tile that covers this many studs.
static func tile_size(across: int, down: int) -> Vector2:
	return Vector2(across, down) * SQUARE - Vector2.ONE * GAP


## A heading two squares deep, in dim capitals so that it does not look like a part to pick.
func add_heading(text: String) -> void:
	var heading := Label.new()
	heading.text = text.to_upper()
	heading.custom_minimum_size = tile_size(12, 2)
	heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	heading.add_theme_color_override("font_color", DIM)
	# Some headings lie over the scenery.
	var behind := StyleBoxFlat.new()
	behind.bg_color = BEHIND
	behind.content_margin_left = 8
	behind.content_margin_bottom = 4
	heading.add_theme_stylebox_override("normal", behind)
	add_child(heading)


## A flat tile, mid grey so that black tyres and white bricks both show on it.
static func tile(is_lit: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.4, 0.45, 0.51) if is_lit else Color(0.3, 0.34, 0.39)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(4)
	return box


## Outlines a tile while it is the one picked.
static func show_selected(card: Button) -> void:
	for state: String in ["pressed", "hover_pressed"]:
		var box := tile(true)
		box.border_color = WRITING
		box.set_border_width_all(4)
		card.add_theme_stylebox_override(state, box)
