class_name Garage
extends Node3D
## Where cars are built. Works on one file at a time; the race loads that file.
## The camera and keys follow Kerbal Space Program's vehicle assembly building.

const CARS_FOLDER := "user://cars/"
const EXAMPLES_FOLDER := "res://cars/"
const SWATCHES: Array[String] = ["4", "25", "14", "2", "1", "15", "71", "0"]
const ORBIT_PER_PIXEL := 0.008
const RISE_PER_SWIPE := 0.06
const RISE_PER_NOTCH := 0.2
const ZOOM_STEP := 1.1
const ICON_SIZE := 118
const TRAY_FONT_SIZE := 19
const LABEL_FONT_SIZE := 20
## How far the pointer moves, in pixels, before a press counts as a drag.
const DRAG_DISTANCE := 12.0

## The car being worked on, kept while racing. Empty until it is first saved.
static var car_path := ""

var build := Build.new()
## The parts in hand. The first is the one under the pointer.
var held: Array[CarData.Part] = []

var _held_is_from_car := false
## Where the held parts would clip on, as a Transform3D in LDU, or null.
var _spot: Variant = null
var _colour := "4"
var _history: Array[Array] = []
var _pointer := Vector2.ZERO
var _pressed_at := Vector2.ZERO
var _yaw := 0.6
var _pitch := 0.45
var _distance := 5.0
## What the camera turns around. Placing a part never moves it.
var _centre := Vector3.ZERO
## Whether a left drag began on empty space, so turns the camera.
var _left_turns := false
var _name_box := LineEdit.new()
var _message := Label.new()
var _report := Label.new()
var _open_menu := MenuButton.new()
var _tray := PanelContainer.new()

@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CARS_FOLDER)
	_build_interface()
	if car_path.is_empty():
		_start_new()
	else:
		_open(car_path)
	if not LDrawLibrary.is_installed():
		_message.text = "LDraw library missing. See README.md."


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


## Sees events before the tray does, so parts can be dragged on and off it.
func _input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	_pointer = event.position
	if event is InputEventMouseMotion:
		_aim()
	elif event.button_index == MOUSE_BUTTON_LEFT and not held.is_empty():
		var over_tray := _is_over_tray(_pointer)
		if event.pressed:
			if over_tray:
				_drop()
		elif over_tray and not _is_over_tray(_pressed_at):
			_drop()
		elif not over_tray and _pointer.distance_to(_pressed_at) > DRAG_DISTANCE:
			click()
	if event is InputEventMouseButton and event.pressed:
		_pressed_at = _pointer


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var turning: int = MOUSE_BUTTON_MASK_RIGHT | (MOUSE_BUTTON_MASK_LEFT if _left_turns else 0)
		if event.button_mask & turning:
			_orbit(event.relative * ORBIT_PER_PIXEL)
	elif event is InputEventPanGesture:
		# macOS turns a swipe sideways while Shift is down.
		if event.shift_pressed:
			_zoom(pow(ZOOM_STEP, event.delta.x + event.delta.y))
		else:
			_rise(-event.delta.y * RISE_PER_SWIPE)
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_aim()
				_left_turns = held.is_empty() and _under_pointer()[0] == null
				click()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
				_scroll(1.0, event.shift_pressed)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
				_scroll(-1.0, event.shift_pressed)
	elif event.is_action_pressed("turn_part_left"):
		_turn(PI / 2)
	elif event.is_action_pressed("turn_part_right"):
		_turn(-PI / 2)
	elif event.is_action_pressed("bin_part"):
		_drop()
	elif event.is_action_pressed("undo", false, true):
		undo()


func _is_over_tray(point: Vector2) -> bool:
	return _tray.get_global_rect().has_point(point)


## Picks a new part from the tray. Anything already in hand goes back in the box.
func take(id: String) -> void:
	_drop()
	var colour: String = LdrLoader.catalogue()[id].get("colour", _colour)
	held = [LdrLoader.make_part(id, colour, Transform3D.IDENTITY)]
	_show_held()


## Clips on what is in hand, or picks up the part under the pointer with whatever
## only it was holding on.
func click() -> void:
	if held.is_empty():
		var part: CarData.Part = _under_pointer()[0]
		if part:
			_history.append(build.parts.duplicate())
			held = build.lift(part)
			held.erase(part)
			held.push_front(part)
			_held_is_from_car = true
			_show_placed()
			_show_held()
	elif _spot != null:
		if not _held_is_from_car:
			_history.append(build.parts.duplicate())
		build.parts.append_array(Build.moved(held, _spot))
		_show_placed()
		_drop()


func undo() -> void:
	_drop()
	if not _history.is_empty():
		build.parts.assign(_history.pop_back())
		_show_placed()


## Saves under the name in the box. Returns false, and says why, if it cannot.
func save() -> bool:
	if _held_is_from_car:
		undo()
	if build.parts.is_empty():
		return true
	var car_name := _name_box.text.strip_edges().validate_filename()
	if car_name.is_empty():
		_message.text = "No name"
		return false
	var path := CARS_FOLDER + car_name + ".ldr"
	if path != car_path and FileAccess.file_exists(path):
		_message.text = "Name in use: %s" % car_name
		return false
	var error := LdrLoader.save_car(path, build.parts)
	if error != OK:
		_message.text = "Not saved: %s" % error_string(error)
		return false
	car_path = path
	_message.text = "Saved: %s" % car_name
	return true


func _race() -> void:
	if build.parts.is_empty() and held.is_empty():
		_message.text = "No parts"
	elif save():
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _start_new() -> void:
	car_path = ""
	_name_box.text = _unused_name("car")
	_set_parts([])


func _open(path: String) -> void:
	car_path = path
	_name_box.text = path.get_file().get_basename()
	if path.begins_with(EXAMPLES_FOLDER):
		# Work on a copy, under a new name.
		car_path = ""
		_name_box.text = _unused_name(_name_box.text)
	_set_parts(LdrLoader.load_car(path).parts)


func _unused_name(base: String) -> String:
	var number := 1
	while FileAccess.file_exists(CARS_FOLDER + "%s %d.ldr" % [base, number]):
		number += 1
	return "%s %d" % [base, number]


func _set_parts(parts: Array[CarData.Part]) -> void:
	_drop()
	_history.clear()
	build.parts = parts
	_centre = Vector3.ZERO
	if not parts.is_empty():
		_centre = LdrLoader.TO_GODOT * _car_bounds().get_center()
	_show_placed()
	_place_camera()


func _turn(angle: float) -> void:
	held = Build.moved(held, Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO))
	_show_held()


func _drop() -> void:
	held = []
	_held_is_from_car = false
	_spot = null
	_show_held()


func _set_colour(code: String) -> void:
	_colour = code
	for i in held.size():
		if not held[i].spec.has("colour"):
			held[i] = LdrLoader.make_part(held[i].id, code, held[i].placement)
	_show_held()


## The part under the pointer and the point it was hit, in LDU. "margin" makes
## parts bigger targets. The part is null if there is none.
func _under_pointer(margin := 0.0) -> Array:
	var to_ldu := LdrLoader.TO_GODOT.affine_inverse()
	var from := to_ldu * _camera.project_ray_origin(_pointer)
	var direction := (to_ldu.basis * _camera.project_ray_normal(_pointer)).normalized()
	var nearest: CarData.Part = null
	var point := from + direction * _distance / LdrLoader.METRES_PER_LDU
	for part in build.parts:
		for box in Build.solids(part):
			var hit: Variant = box.grow(margin).intersects_ray(from, direction)
			if hit != null and (nearest == null or from.distance_to(hit) < from.distance_to(point)):
				nearest = part
				point = hit
	return [nearest, point]


func _aim() -> void:
	if held.is_empty():
		return
	var target := _under_pointer()
	if target[0] == null:
		target = _under_pointer(Build.REACH / 2.0)
	if build.parts.is_empty():
		_spot = Transform3D(Basis.IDENTITY, -held[0].placement.origin)
	elif target[0] == null:
		_spot = null
	else:
		_spot = build.find_spot(held, held[0], target[1])
	var move: Transform3D
	if _spot != null:
		move = _spot
	else:
		move = Transform3D(Basis.IDENTITY, target[1] - Build.bounds(held[0]).get_center())
	$Held.transform = LdrLoader.TO_GODOT * move * LdrLoader.TO_GODOT.affine_inverse()
	for visual: PartVisual in $Held.get_children():
		visual.transparency = 0.0 if _spot != null else 0.6


func _show_held() -> void:
	_fill($Held, held)
	_aim()


func _show_placed() -> void:
	_fill($Placed, build.parts)
	var box := _car_bounds()
	$Front.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2),
			LdrLoader.TO_GODOT * Vector3(0, box.end.y, box.position.z - 60.0))
	_show_report()


## In LDU.
func _car_bounds() -> AABB:
	var box := AABB()
	for i in build.parts.size():
		var part_box := Build.bounds(build.parts[i])
		box = part_box if i == 0 else box.merge(part_box)
	return box


func _fill(holder: Node3D, parts: Array[CarData.Part]) -> void:
	for child in holder.get_children():
		holder.remove_child(child)
		child.queue_free()
	for part in parts:
		holder.add_child(PartVisual.new(part))


## Advice only: anything may race.
func _show_report() -> void:
	var car := LdrLoader.make_car("", build.parts)
	var lines: PackedStringArray = []
	if car.engine_power > 0.0:
		lines.append("Power: %d kW" % (car.engine_power / 1000.0))
	if car.thrust > 0.0:
		lines.append("Thrust: %d kN" % (car.thrust / 1000.0))
	lines.append("Mass: %d kg" % car.mass)
	lines.append("Parts: %d" % car.parts.size())
	if car.engine_power == 0.0 and car.thrust == 0.0:
		lines.append("No engine")
	if car.wheels.is_empty():
		lines.append("No wheels")
	_report.text = "" if build.parts.is_empty() else "\n".join(lines)


func _orbit(amount: Vector2) -> void:
	_yaw -= amount.x
	_pitch = clampf(_pitch + amount.y, -1.2, 1.4)
	_place_camera()


func _rise(amount: float) -> void:
	_centre.y = clampf(_centre.y + amount, -2.0, 5.0)
	_place_camera()


func _scroll(direction: float, zoom: bool) -> void:
	if zoom:
		_zoom(pow(ZOOM_STEP, -direction))
	else:
		_rise(direction * RISE_PER_NOTCH)


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, 1.5, 20.0)
	_place_camera()


func _place_camera() -> void:
	var offset := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _distance
	_camera.look_at_from_position(_centre + offset, _centre)
	# Shift the view so the car sits in the middle of the space beside the tray.
	var view_height := 2.0 * _distance * tan(deg_to_rad(_camera.fov / 2.0))
	_camera.h_offset = _tray.size.x / 2.0 * view_height / get_viewport().get_visible_rect().size.y
	_aim()


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var bar := HBoxContainer.new()
	bar.position = Vector2(16, 12)
	layer.add_child(bar)
	_name_box.custom_minimum_size.x = 200
	_name_box.text_submitted.connect(func(_text: String) -> void: _name_box.release_focus())
	bar.add_child(_name_box)
	_add_button(bar, "Save", save)
	_add_button(bar, "New", func() -> void:
		if save():
			_start_new())
	_open_menu.text = "Open"
	_open_menu.flat = false
	_open_menu.focus_mode = Control.FOCUS_NONE
	_open_menu.about_to_popup.connect(_list_cars)
	_open_menu.get_popup().index_pressed.connect(func(index: int) -> void:
		var path: String = _open_menu.get_popup().get_item_metadata(index)
		if save():
			_open(path))
	bar.add_child(_open_menu)
	_add_button(bar, "Undo", undo)
	_add_button(bar, "Race!", _race)

	_message.position = Vector2(16, 56)
	_report.position = Vector2(16, 88)
	var help := Label.new()
	help.text = "Click or drag: move part\n" \
			+ "A, D: turn part\n" \
			+ "Delete: remove part\n" \
			+ "Drag space: look\n" \
			+ "Scroll: up, down\n" \
			+ "Pinch, Shift-scroll: zoom"
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	help.offset_left = 16
	help.offset_top = -196
	for label: Label in [_message, _report, help]:
		label.add_theme_color_override("font_color", Color(0.1, 0.15, 0.25))
		label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(label)

	_tray.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_tray.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_tray)
	var column := VBoxContainer.new()
	_tray.add_child(column)
	var colours := HBoxContainer.new()
	column.add_child(colours)
	for code in SWATCHES:
		var swatch := ColorRect.new()
		swatch.color = LdrLoader.colour(code)
		swatch.custom_minimum_size = Vector2(44, 44)
		swatch.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_set_colour(code))
		colours.add_child(swatch)
	var tabs := TabContainer.new()
	tabs.clip_tabs = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_focus_mode = Control.FOCUS_NONE
	tabs.theme = _tray_theme()
	column.add_child(tabs)
	for id: String in LdrLoader.catalogue():
		var spec: Dictionary = LdrLoader.catalogue()[id]
		# Axle-hole wheels need a Technic axle, which is not in the catalogue.
		if spec.get("mount") == "technic_axle":
			continue
		_add_tray_part(_tray_row(tabs, spec.group, spec.get("row", "")), id)


## The row for one size of part, in its group's tab. Adds either if it is new.
func _tray_row(tabs: TabContainer, group: String, size: String) -> HFlowContainer:
	var rows: VBoxContainer = tabs.get_node_or_null(group + "/Rows")
	if rows == null:
		var scroll := ScrollContainer.new()
		scroll.name = group
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		rows = VBoxContainer.new()
		rows.name = "Rows"
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(rows)
	var row: HFlowContainer = rows.get_node_or_null("Row " + size)
	if row == null:
		if rows.get_child_count() > 0:
			rows.add_child(HSeparator.new())
		if not size.is_empty():
			var heading := Label.new()
			heading.text = size
			rows.add_child(heading)
		row = HFlowContainer.new()
		row.name = "Row " + size
		rows.add_child(row)
	return row


## Light buttons, so black tyres show up.
func _tray_theme() -> Theme:
	var tray_theme := Theme.new()
	tray_theme.default_font_size = TRAY_FONT_SIZE
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.78, 0.84, 0.9) if state == "normal" else Color(0.93, 0.96, 1.0)
		box.set_corner_radius_all(4)
		box.set_content_margin_all(4)
		tray_theme.set_stylebox(state, "Button", box)
		tray_theme.set_color("font_%scolor" % ("" if state == "normal" else state + "_"), "Button",
				Color(0.1, 0.15, 0.25))
	return tray_theme


func _add_button(to: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	to.add_child(button)


func _add_tray_part(tray: Control, id: String) -> void:
	var spec: Dictionary = LdrLoader.catalogue()[id]
	var part := LdrLoader.make_part(id, spec.get("colour", "71"), Transform3D.IDENTITY)
	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * ICON_SIZE * 2
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.add_child(PartVisual.new(part))
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.9, 0.2, 0)
	viewport.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = _icon_span(spec) * LdrLoader.METRES_PER_LDU
	viewport.add_child(camera)
	camera.look_at_from_position(part.centre + Vector3(2, 2, 3), part.centre)
	add_child(viewport)

	var button := Button.new()
	button.icon = viewport.get_texture()
	button.expand_icon = true
	button.text = spec.label
	if spec.has("engine_power"):
		button.text += "\n%d kW" % (spec.engine_power / 1000.0)
	if spec.has("thrust"):
		button.text += "\n%d kN" % (spec.thrust / 1000.0)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.add_theme_font_size_override("font_size", 17)
	button.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE + 16)
	button.tooltip_text = spec.name
	button.focus_mode = Control.FOCUS_NONE
	button.button_down.connect(take.bind(id))
	tray.add_child(button)


## How much a tray picture shows, in LDU. Wheels share one scale, and so do tyres,
## so their sizes can be compared.
func _icon_span(spec: Dictionary) -> float:
	var span := 0.0
	for other: Dictionary in LdrLoader.catalogue().values():
		if other == spec or (spec.role in ["wheel", "tyre"] and other.role == spec.role):
			span = maxf(span, Vector3(other.size[0], other.size[1], other.size[2]).length() * 0.95)
	return span


func _list_cars() -> void:
	var popup := _open_menu.get_popup()
	popup.clear()
	for folder: String in [CARS_FOLDER, EXAMPLES_FOLDER]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".ldr"):
				popup.add_item(file.get_basename() + (" (example)" if folder == EXAMPLES_FOLDER else ""))
				popup.set_item_metadata(popup.item_count - 1, folder + file)
