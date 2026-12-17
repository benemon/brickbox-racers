class_name DriverMaker
extends Node3D
## Where the player makes the driver they take to every race.

const OPTIONS_PATH := "res://data/driver_parts.json"
const START_FROM := "grand_prix.ldr"
const COLOURS: Array[String] = ["4", "25", "484", "14", "226", "10", "2", "322", "1", "22", "5",
		"19", "70", "308", "0", "71", "15"]
## Pieces that share one colour.
const COLOURED_WITH := {"Body": ["Body", "Right arm", "Left arm"], "Legs": ["Hips", "Right leg", "Left leg"]}
const FIELD_OF_VIEW := 46.0
const CAMERA_DISTANCE := 2.7
## What the camera turns around, about the driver's chest, in metres.
const CENTRE := Vector3(0, 0.65, 0)
## How far down the picture the driver stands, so the garage's sign shows.
const LOWERED := 0.14

## Whether this is for a new game, or changes the driver of the one being played.
static var is_new := true

var design: DriverDesign
## Which tab what is worn came from, so its colour is kept within that tab.
var _worn_from := ""
var _yaw := 0.0
var _pitch := 0.03
var _name_box := LineEdit.new()
var _message := Label.new()
## Each swatch, with the piece it colours and its colour.
var _swatches: Array[Array] = []
var _panel := PanelContainer.new()

@onready var _figure: MeshInstance3D = $Figure
@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	Music.play_on(get_tree())
	design = DriverDesign.read(START_FROM if is_new else DriverDesign.player)
	_build_interface()
	if not is_new:
		_name_box.text = design.name
	_show_figure()


func _process(_delta: float) -> void:
	var direction := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_camera.look_at_from_position(CENTRE + direction * CAMERA_DISTANCE, CENTRE)
	Garage.frame(_camera, FIELD_OF_VIEW, _panel.size.x, LOWERED)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion \
			and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		_yaw -= event.relative.x * Garage.ORBIT_PER_PIXEL
		_pitch = clampf(_pitch + event.relative.y * Garage.ORBIT_PER_PIXEL, -0.1, 1.2)


func choose(group: String, option: Dictionary) -> void:
	if option.has("bare"):
		design.bare_head()
		_worn_from = ""
	elif group in ["Hair", "Hats"]:
		var code: String = design.part_of("Head")[1] if _worn_from == group else option.colour
		design.wear(option.id, code, option.get("extra", {}))
		_worn_from = group
	elif group == "Legs":
		design.wear_legs(option.id, option.colour)
	else:
		design.swap(group, option.id, option.colour)
		if group == "Body":
			recolour("Body", option.colour)
	_show_figure()


func recolour(piece: String, code: String) -> void:
	for each: String in COLOURED_WITH.get(piece, [piece]):
		design.recolour(each, code)
	_show_figure()


func start_from(id: String) -> void:
	design.copy(LDrawLibrary.text(id).split("\n", false))
	_worn_from = ""
	_show_figure()


func finish() -> void:
	design.name = _name_box.text.strip_edges()
	if design.name.is_empty():
		_message.text = "No name"
		return
	if is_new:
		MainMenu.new_driver = design
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	var error := design.save_as_player()
	if error != OK:
		_message.text = "Not saved: %s" % error_string(error)
		return
	get_tree().change_scene_to_file("res://scenes/garage.tscn")


func _show_figure() -> void:
	_figure.mesh = LDrawLibrary.mesh_from(design.standing())
	PartVisual.paint(_figure, Color.GRAY)
	for swatch in _swatches:
		var pieces: Array = COLOURED_WITH.get(swatch[1], [swatch[1]])
		var worn := design.part_of(pieces[0])
		swatch[0].set_pressed_no_signal(not worn.is_empty() and worn[1] == swatch[2])
	_figure.position.y = -_figure.mesh.get_aabb().position.y


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bar := HBoxContainer.new()
	bar.position = Vector2(16, 12)
	bar.theme = Garage.tray_theme()
	layer.add_child(bar)
	_name_box.placeholder_text = "Driver's name"
	_name_box.max_length = 20
	_name_box.custom_minimum_size.x = 260
	_name_box.text_submitted.connect(func(_text: String) -> void: finish())
	bar.add_child(_name_box)
	var done := Button.new()
	done.text = "Done"
	done.pressed.connect(finish)
	bar.add_child(done)
	var back := Button.new()
	back.text = "Back"
	var go_back := get_tree().change_scene_to_file.bind("res://scenes/%s.tscn" % ("main_menu" if is_new else "garage"))
	back.pressed.connect(go_back)
	add_child(PauseMenu.new([
		["Main menu" if is_new else "Garage", "1", go_back],
		["Quit", "4", get_tree().quit],
	]))
	bar.add_child(back)
	for control: Control in [_name_box, done, back, _message]:
		control.add_theme_font_size_override("font_size", 24)
	_message.position = Vector2(16, 68)
	_message.add_theme_constant_override("outline_size", 8)
	_message.add_theme_color_override("font_outline_color", Color(0.1, 0.15, 0.25))
	layer.add_child(_message)

	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_panel)
	var tabs := TabContainer.new()
	tabs.clip_tabs = false
	tabs.tab_focus_mode = Control.FOCUS_NONE
	tabs.use_hidden_tabs_for_min_size = true
	_panel.theme = Garage.tray_theme()
	_panel.add_child(tabs)

	var ready_made := _add_pictures(_add_tab(tabs, "Drivers"))
	for id in DirAccess.get_files_at(LDrawLibrary.DRIVERS):
		var look := DriverDesign.read(id)
		_add_picture(ready_made, PictureButton.of_text(look.name, look.standing()), start_from.bind(id))
	var options: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OPTIONS_PATH))
	for group: String in options:
		var tab := _add_tab(tabs, group)
		if group != "Face":
			_add_colours(tab, group if COLOURED_WITH.has(group) else "Head")
		var pictures := _add_pictures(tab)
		for option: Dictionary in options[group]:
			var source := "1 %s 0 0 0 1 0 0 0 1 0 0 0 1 %s.dat" % [option.colour, option.id]
			if option.has("extra"):
				source += "\n1 %s 0 %s %s 1 0 0 0 1 0 0 0 1 %s.dat" % [option.extra.colour,
						option.extra.y, option.extra.z, option.extra.id]
			_add_picture(pictures, PictureButton.of_text(option.label, source), choose.bind(group, option))


func _add_tab(tabs: TabContainer, title: String) -> VBoxContainer:
	var tab := VBoxContainer.new()
	tab.name = title
	tabs.add_child(tab)
	return tab


func _add_pictures(tab: VBoxContainer) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(scroll)
	var pictures := GridContainer.new()
	pictures.columns = 4
	var plate := Plate.new()
	scroll.add_child(plate)
	plate.add_child(pictures)
	return pictures


func _add_picture(to: GridContainer, button: PictureButton, action: Callable) -> void:
	button.pressed.connect(action)
	to.add_child(button)


func _add_colours(tab: VBoxContainer, piece: String) -> void:
	var colours := HFlowContainer.new()
	tab.add_child(colours)
	var group := ButtonGroup.new()
	for code in COLOURS:
		var swatch := Garage.make_swatch(code, recolour.bind(piece, code), group)
		colours.add_child(swatch)
		_swatches.append([swatch, piece, code])
