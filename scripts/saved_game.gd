class_name SavedGame
extends RefCounted
## One player's driver, rules, cars, best laps and victories, in a folder of their own.

## What each folder holds, besides the driver's LDraw file.
const FILE := "game.cfg"
const CARS := "cars/"
const BEST_LAPS := "best_laps.cfg"
const RULES: Array[String] = ["Normal", "Mean"]

## Where all the games are.
static var root := "user://games/"
## Where a driver, cars and best laps were kept before there were games.
static var old_root := "user://"
## The game being played. Empty until one is chosen.
static var folder := ""
## Whether a crash ends the race, or the car is rebuilt.
static var is_mean := false
## Whether the garage has shown its help in this game.
static var seen_help := false
## How many races have been won on each circuit.
static var wins: Dictionary[String, int] = {}


## Every game's folder, the last played first.
static func all() -> Array[String]:
	var result: Array[String] = []
	var played: Dictionary[String, float] = {}
	for name in DirAccess.get_directories_at(root):
		if FileAccess.file_exists(root + name + "/" + FILE):
			result.append(root + name + "/")
			played[result[-1]] = _read(result[-1]).played
	result.sort_custom(func(a: String, b: String) -> bool: return played[a] > played[b])
	return result


static func start(driver: DriverDesign, mean: bool) -> void:
	var name := driver.name.validate_filename()
	var number := 1
	while DirAccess.dir_exists_absolute(root + "%s %d" % [name, number]):
		number += 1
	folder = root + "%s %d/" % [name, number]
	DirAccess.make_dir_recursive_absolute(folder + CARS)
	is_mean = mean
	seen_help = false
	wins = {}
	driver.save_as_player()
	save()
	use(folder)


static func use(game: String) -> void:
	folder = game
	var found := _read(game)
	is_mean = found.is_mean
	seen_help = found.seen_help
	wins = found.wins
	save()
	LDrawLibrary.forget(DriverDesign.player)
	Garage.loose.clear()


## The driver, rules, victories and cars of a game, to show in a list.
static func describe(game: String) -> Dictionary:
	var found := _read(game)
	found.driver = DriverDesign.parse(FileAccess.get_file_as_string(game + DriverDesign.player))
	found.cars = DirAccess.get_files_at(game + CARS).size()
	return found


static func add_win(circuit: String) -> void:
	wins[circuit] = wins.get(circuit, 0) + 1
	save()


## Keeps a car's best laps when its name changes.
static func move_laps(from: String, to: String) -> void:
	var laps := ConfigFile.new()
	laps.load(folder + BEST_LAPS)
	for circuit in laps.get_sections():
		if laps.has_section_key(circuit, from):
			laps.set_value(circuit, to, laps.get_value(circuit, from))
			laps.erase_section_key(circuit, from)
	laps.save(folder + BEST_LAPS)


## Puts a game in the system's bin, so that it can be got back.
static func delete(game: String) -> Error:
	if game == folder:
		folder = ""
	return OS.move_to_trash(ProjectSettings.globalize_path(game))


## Copies what was saved before there were games into a first game.
static func import_old() -> void:
	var driver := old_root + "drivers/" + DriverDesign.player
	if DirAccess.dir_exists_absolute(root) or not FileAccess.file_exists(driver):
		return
	start(DriverDesign.parse(FileAccess.get_file_as_string(driver)), false)
	for file in DirAccess.get_files_at(old_root + CARS):
		DirAccess.copy_absolute(old_root + CARS + file, folder + CARS + file)
	if FileAccess.file_exists(old_root + BEST_LAPS):
		DirAccess.copy_absolute(old_root + BEST_LAPS, folder + BEST_LAPS)


static func _read(game: String) -> Dictionary:
	var file := ConfigFile.new()
	file.load(game + FILE)
	var found: Dictionary[String, int] = {}
	if file.has_section("wins"):
		for circuit in file.get_section_keys("wins"):
			found[circuit] = file.get_value("wins", circuit)
	return {"is_mean": file.get_value("game", "is_mean", false),
			"seen_help": file.get_value("game", "seen_help", false),
			"played": file.get_value("game", "played", 0.0), "wins": found}


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("game", "is_mean", is_mean)
	file.set_value("game", "seen_help", seen_help)
	file.set_value("game", "played", Time.get_unix_time_from_system())
	for circuit in wins:
		file.set_value("wins", circuit, wins[circuit])
	file.save(folder + FILE)
