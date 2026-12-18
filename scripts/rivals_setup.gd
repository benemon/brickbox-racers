class_name RivalsSetup
extends Node3D
## Where two players each pick a driver and a car, and then the race they will have.

const SIDES: Array[String] = ["Left player: W, A, S, D", "Right player: arrow keys"]
const READY_MADE := "Ready-made"
## How many studs wide each player's plate is.
const STUDS := 24
const MARGIN := 24.0

## What each player picks from: the saved games, and the cars of the one picked.
var _games: Array[HFlowContainer] = []
var _cars: Array[HFlowContainer] = []
var _start: BrickButton


func _ready() -> void:
	Music.play_on(get_tree())
	var layer := CanvasLayer.new()
	add_child(layer)
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	page.add_theme_constant_override("separation", 14)
	page.theme = Garage.tray_theme()
	layer.add_child(page)
	var plates := HBoxContainer.new()
	plates.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plates.alignment = BoxContainer.ALIGNMENT_CENTER
	plates.add_theme_constant_override("separation", int(MARGIN))
	page.add_child(plates)
	for side in SIDES.size():
		plates.add_child(_make_plate(side))
		_list_games(side)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(bar)
	_add_menu(bar, "Track", Track.names(), Track.chosen, func(circuit: String) -> void: Track.chosen = circuit)
	_add_menu(bar, "Laps", [1, 3, 5, 10], Main.race_laps, func(laps: int) -> void: Main.race_laps = laps)
	_add_menu(bar, "Rules", SavedGame.RULES, SavedGame.RULES[int(Main.rivals_mean)],
			func(rules: String) -> void: Main.rivals_mean = rules == SavedGame.RULES[1])
	_add_menu(bar, "Computer cars", range(Racer.GRID.size() + 1), Main.rivals_computers,
			func(computers: int) -> void: Main.rivals_computers = computers)
	var bricks := HBoxContainer.new()
	bricks.alignment = BoxContainer.ALIGNMENT_CENTER
	bricks.add_theme_constant_override("separation", int(MARGIN))
	page.add_child(bricks)
	_start = BrickButton.new("Start", "2", start)
	bricks.add_child(_start)
	bricks.add_child(BrickButton.new("Back", "4", _leave))
	add_child(PauseMenu.new([["Main menu", "4", _leave]]))
	_show_start()


func start() -> void:
	Main.mode = Main.Mode.RIVALS
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _leave() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _make_plate(side: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = STUDS * Plate.SQUARE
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
	var driver := READY_MADE if game.is_empty() else str(SavedGame.describe(game).driver.name)
	if not game.is_empty() and LDrawLibrary.is_installed():
		return PictureButton.of_text(driver, SavedGame.describe(game).driver.standing())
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
	for folder in folders:
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".ldr") or not _has_driver(folder + file):
				continue
			var card := CarList.picture(folder + file, group)
			card.button_pressed = folder + file == Main.rivals_cars[side]
			card.pressed.connect(choose_car.bind(side, folder + file))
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


static func _has_driver(path: String) -> bool:
	return LdrLoader.read(path).parts.any(func(part: CarData.Part) -> bool: return part.spec.role == "driver")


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
