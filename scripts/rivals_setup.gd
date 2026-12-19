class_name RivalsSetup
extends Node3D
## Where two players each pick a driver and a car, and then the race they will have.

const SIDES: Array[String] = ["Left player: W, A, S, D", "Right player: arrow keys"]
const READY_MADE := "Ready-made"
## What the car a game has in its garage, not yet saved, is called.
const IN_GARAGE := "In the garage"
const KINDS: Array[String] = ["Race", "Derby"]
## How many squares wide each player's panel is.
const SQUARES := 12

static var is_derby := false

## What each player picks from: the saved games, and the cars of the one picked.
var _games: Array[HFlowContainer] = []
var _cars: Array[HFlowContainer] = []
var _start: Button


func _ready() -> void:
	Music.play_on(get_tree())
	var layer := CanvasLayer.new()
	add_child(layer)
	var bar := Garage.add_strip(layer, "Main menu", _leave, "Rivals")
	var strip: Control = bar.get_parent()
	for side in SIDES.size():
		var panel := PanelContainer.new()
		panel.theme = Garage.tray_theme()
		panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE if side == 0 else Control.PRESET_RIGHT_WIDE)
		panel.grow_horizontal = Control.GROW_DIRECTION_END if side == 0 else Control.GROW_DIRECTION_BEGIN
		strip.resized.connect(func() -> void: panel.offset_top = strip.size.y)
		layer.add_child(panel)
		panel.add_child(_make_plate(side))
		_list_games(side)
	_add_menu(bar, "Mode", KINDS, KINDS[int(is_derby)], func(kind: String) -> void:
		is_derby = kind == KINDS[1]
		_show_race_menus(bar))
	_add_menu(bar, "Track", Track.names(), Track.chosen, func(circuit: String) -> void: Track.chosen = circuit)
	_add_menu(bar, "Laps", [1, 3, 5, 10], Main.race_laps, func(laps: int) -> void: Main.race_laps = laps)
	_add_menu(bar, "Rules", SavedGame.RULES, SavedGame.RULES[int(Main.rivals_mean)],
			func(rules: String) -> void: Main.rivals_mean = rules == SavedGame.RULES[1])
	_add_menu(bar, "Computer cars", range(Racer.GRID.size() + 1), Main.rivals_computers,
			func(computers: int) -> void: Main.rivals_computers = computers)
	_start = Button.new()
	_start.text = "Start"
	_start.focus_mode = Control.FOCUS_NONE
	_start.pressed.connect(start)
	Garage.paint_green(_start)
	bar.add_child(_start)
	add_child(PauseMenu.new([["Main menu", "4", _leave]]))
	_show_race_menus(bar)
	_show_start()


## A derby has no track or laps to pick, and always eight cars.
func _show_race_menus(bar: Control) -> void:
	for title: String in ["Track", "Laps", "Computer cars"]:
		bar.get_node(title).visible = not is_derby


func start() -> void:
	Main.mode = Main.Mode.RIVALS
	Main.derby = is_derby
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _leave() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _make_plate(side: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = SQUARES * Plate.SQUARE
	var plate := Plate.new()
	scroll.add_child(plate)
	plate.add_heading(SIDES[side])
	_games.append(HFlowContainer.new())
	plate.add_child(_games[side])
	plate.add_heading("Car")
	_cars.append(HFlowContainer.new())
	plate.add_child(_cars[side])
	return scroll


func _list_games(side: int) -> void:
	var group := ButtonGroup.new()
	for game: String in [""] + SavedGame.all():
		var card := _game_card(game)
		card.name = READY_MADE if game.is_empty() else game.trim_suffix("/").get_file()
		card.toggle_mode = true
		card.button_group = group
		card.button_pressed = game == Main.rivals_games[side]
		card.custom_minimum_size = Plate.tile_size(4, 4)
		Plate.show_selected(card)
		card.pressed.connect(choose_game.bind(side, game))
		_games[side].add_child(card)
	if group.get_pressed_button() == null:
		Main.rivals_games[side] = ""
		group.get_buttons()[0].button_pressed = true
	_list_cars(side)


## The ready-made cars as they come, or a saved game with its driver.
func _game_card(game: String) -> Button:
	var design: DriverDesign = null if game.is_empty() else SavedGame.describe(game).driver
	var driver := design.name if design else READY_MADE
	if design and LDrawLibrary.is_installed():
		return PictureButton.of_text(driver, design.standing())
	var card := Button.new()
	card.text = driver
	card.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, Plate.tile(state != "normal"))
	return card


func choose_game(side: int, game: String) -> void:
	Main.rivals_games[side] = game
	_list_cars(side)


## A saved game's driver takes any car, their own or ready-made.
func _list_cars(side: int) -> void:
	for child in _cars[side].get_children():
		_cars[side].remove_child(child)
		child.queue_free()
	var game := Main.rivals_games[side]
	var folders: Array[String] = [Garage.STOCK_FOLDER]
	if not game.is_empty():
		folders.push_front(game + SavedGame.CARS)
	var group := ButtonGroup.new()
	var paths: Array[String] = []
	var facts := ConfigFile.new()
	if not game.is_empty() and facts.load(game + Garage.LIFT_FACTS) == OK \
			and facts.get_value("lift", "is_changed", false):
		paths.append(game + Garage.LIFT)
	for folder in folders:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".ldr"):
				paths.append(folder + file)
	for path in paths:
		if _has_seat(path):
			var card := CarList.picture(path, group)
			if path == game + Garage.LIFT:
				card.text = IN_GARAGE
				card.tooltip_text = IN_GARAGE
			card.button_pressed = path == Main.rivals_cars[side]
			card.pressed.connect(choose_car.bind(side, path))
			_cars[side].add_child(card)
	if group.get_pressed_button() == null:
		Main.rivals_cars[side] = ""
		if not group.get_buttons().is_empty():
			group.get_buttons()[0].button_pressed = true
			Main.rivals_cars[side] = group.get_buttons()[0].get_meta("path")
	_show_start()


func choose_car(side: int, path: String) -> void:
	Main.rivals_cars[side] = path
	_show_start()


## Whether a driver is in it or could get in.
static func _has_seat(path: String) -> bool:
	return LdrLoader.read(path).parts.any(func(part: CarData.Part) -> bool: return part.spec.role in ["driver", "seat"])


func _show_start() -> void:
	if _start:
		_start.disabled = "" in Main.rivals_cars


func _add_menu(to: Control, title: String, options: Array, now: Variant, choose: Callable) -> void:
	var menu := MenuButton.new()
	menu.name = title
	menu.text = "%s: %s" % [title, now]
	menu.flat = false
	menu.focus_mode = Control.FOCUS_NONE
	for option: Variant in options:
		menu.get_popup().add_item(str(option))
	menu.get_popup().index_pressed.connect(func(index: int) -> void:
		choose.call(options[index])
		menu.text = "%s: %s" % [title, options[index]])
	to.add_child(menu)
