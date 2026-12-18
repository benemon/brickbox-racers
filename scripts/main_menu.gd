class_name MainMenu
extends Node3D
## Where the game opens: start a new game, or go back to a saved one.

const TEXT_SIZE := 26
## How far down each page starts, below the garage's sign.
const TOP := 285.0
const RULES_TEXT := "Normal: a wrecked car is rebuilt, and races on.\nMean: a wrecked car is out of the race.\nThis cannot be changed later."
const NAME := "Brickbox Racers"
const TAGLINE := "Build. Race. Break. Repeat."
const CREDIT := "Music: \"Limit 70\" by Kevin MacLeod (incompetech.com)\nLicensed under Creative Commons: By Attribution 4.0"

## A driver who has just been made, for a new game that still needs its rules.
static var new_driver: DriverDesign

var _page: VBoxContainer
var _middle := Control.new()


func _ready() -> void:
	Settings.restore(get_window())
	Music.play_on(get_tree())
	SavedGame.import_old()
	var layer := CanvasLayer.new()
	add_child(layer)
	_middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_middle.theme = Garage.tray_theme()
	layer.add_child(_middle)
	if new_driver:
		show_rules()
	else:
		show_first()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		new_driver = null
		show_first()


func _forget_driver() -> void:
	new_driver = null
	show_single_player()


func show_first() -> void:
	_start_page(NAME)
	_add("Single player", "14", show_single_player)
	_add("Rivals", "1", _play_rivals)
	_add("Settings", "25", show_settings)
	_add("Quit", "4", get_tree().quit)
	_add_text(TAGLINE)


func show_single_player() -> void:
	_start_page("Single player")
	var games := SavedGame.all()
	if not games.is_empty():
		_add("Continue", "2", _play.bind(games[0]))
	_add("New game", "14", _new_game)
	if not games.is_empty():
		_add("Load game", "1", show_games)
	_add("Back", "4", show_first)


func show_rules() -> void:
	_start_page("Rules")
	_add("Normal", "2", _start_game.bind(false))
	_add("Mean", "4", _start_game.bind(true))
	_add("Back", "4", _forget_driver)
	_add_text(RULES_TEXT)


func show_games() -> void:
	_start_page("Load game")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for game in SavedGame.all():
		var found := SavedGame.describe(game)
		var entry := VBoxContainer.new()
		grid.add_child(entry)
		var won: int = found.wins.values().reduce(func(sum: int, each: int) -> int: return sum + each, 0)
		var caption := "%s\n%s\nWins: %d\nCars: %d" % [found.driver.name, SavedGame.RULES[int(found.is_mean)], won, found.cars]
		var picture := _picture(caption, found.driver)
		picture.pressed.connect(_play.bind(game))
		picture.focus_mode = Control.FOCUS_ALL
		entry.add_child(picture)
		if get_viewport().gui_get_focus_owner() == null:
			picture.grab_focus()
		var delete := Button.new()
		delete.text = "Delete"
		delete.pressed.connect(show_delete.bind(game, found.driver))
		entry.add_child(delete)
	_add("Back", "4", show_single_player)


func show_delete(game: String, driver: DriverDesign) -> void:
	_start_page("Delete")
	_add_text("Delete %s's game, with its cars and lap times?" % driver.name)
	_add("Delete", "4", func() -> void:
		if SavedGame.delete(game) != OK:
			_add_text("Not deleted")
		elif SavedGame.all().is_empty():
			show_single_player()
		else:
			show_games())
	_add("Back", "4", show_games)


func show_settings() -> void:
	_start_page("Settings")
	_add("Music off" if Settings.has_music else "Music on", "14", func() -> void:
		Settings.change(get_window(), Settings.is_full_screen, not Settings.has_music)
		Music.play_on(get_tree())
		show_settings())
	_add("Window" if Settings.is_full_screen else "Fullscreen", "1", func() -> void:
		Settings.change(get_window(), not Settings.is_full_screen, Settings.has_music)
		show_settings())
	_add("Back", "4", show_first)
	_add_text(CREDIT)


func _start_page(title: String) -> void:
	if _page:
		_page.queue_free()
		_middle.remove_child(_page)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 14)
	_page.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_page.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_page.offset_top = TOP
	_middle.add_child(_page)
	var heading := BrickButton.new(title, "15", Callable(), 1.6,
			BrickButton.TITLE_STUDS if title == NAME else BrickButton.STUDS)
	heading.name = "Title"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(heading)


func _add(caption: String, colour: String, action: Callable) -> void:
	var button := BrickButton.new(caption, colour, action)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_page.add_child(button)
	if get_viewport().gui_get_focus_owner() == null:
		button.grab_focus()


func _add_text(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", TEXT_SIZE)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.15, 0.25))
	_page.add_child(label)


func _picture(caption: String, driver: DriverDesign) -> Button:
	if LDrawLibrary.is_installed():
		var picture := PictureButton.of_text(caption, driver.standing())
		picture.custom_minimum_size = Vector2(190, 270)
		return picture
	var button := Button.new()
	button.text = caption
	return button


func _new_game() -> void:
	if not LDrawLibrary.is_installed():
		# There are no pieces to make a driver from.
		new_driver = DriverDesign.read(DriverMaker.START_FROM)
		show_rules()
		return
	DriverMaker.is_new = true
	get_tree().change_scene_to_file("res://scenes/driver_maker.tscn")


func _start_game(mean: bool) -> void:
	SavedGame.start(new_driver, mean)
	new_driver = null
	get_tree().change_scene_to_file("res://scenes/garage.tscn")


func _play_rivals() -> void:
	get_tree().change_scene_to_file("res://scenes/rivals.tscn")


func _play(game: String) -> void:
	SavedGame.use(game)
	get_tree().change_scene_to_file("res://scenes/garage.tscn")
