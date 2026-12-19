class_name Main
extends Node3D

enum Mode { RACE, TIME_TRIAL, TEST_DRIVE, RIVALS }

const KEYS := "W, S or triggers: accelerate, brake\nA, D or left stick: steer\nDrag: look\nScroll: up, down\nPinch, Shift-scroll: zoom\nC: camera back behind the car"
## Metres behind the start line.
const START := 4.0
## In Rivals, for each player: what their keys' names end in, their lane, and the colour
## of their dot on the map.
const SIDES: Array[Array] = [["_1", 2.8, Color.RED], ["_2", -2.8, Color.MAGENTA]]
## How far behind their usual places computer cars start in Rivals, in metres.
const BEHIND_PLAYERS := 7.0
const RIVALS_KEYS := "Left player: W, S, A, D\nRight player: arrow keys\nOr a controller each"
## The most a rival changes its share of what its car can do, to stay near the player.
const RUBBER_BAND := 0.2
## Speeds are shown in miles an hour: this many to a metre a second.
const MPH := 2.237
## The speed that a test drive times the car to, in mph.
const SPRINT := 30.0
## Slower than this counts as standing still, in mph.
const STANDING := 0.6
## How long to watch a player cross the line before the podium, or their wreck before
## the other cars.
const SECONDS_TO_PODIUM := 3.0
## How long to go slower than this, in km/h, in the garage before building starts again.
## Cars roll a long way, so few stand quite still.
const PARKING := 4.0
const SECONDS_TO_PARK := 0.5
## The way out of the garage, kept clear of figures.
const WAY_OUT := AABB(Vector3(-1.5, 0, -3), Vector3(3, 2, 19))
## How much quieter than at a grandstand the crowd is under the podium's tune, in decibels.
const UNDER_TUNE := -6.0
## How many cars start a derby, and how far in from the foot of the banking, in metres.
const DERBY_CARS := 8
const DERBY_INSIDE := 3.0

static var mode := Mode.RACE
static var race_laps := 3
## Whether the race is a derby: in the arena, the last car driving wins, and nothing is
## rebuilt or put back.
static var derby := false
## The car of each player in Rivals, and the saved game their driver is from. With no
## game, the car comes as it is.
static var rivals_cars: Array[String] = ["res://cars/Rally car.ldr", "res://cars/Touring car.ldr"]
static var rivals_games: Array[String] = ["", ""]
static var rivals_mean := false
static var rivals_computers := 0
## What the computer's drivers may be given to race. When empty: the ready-made cars
## and, in a race, the cars of the game being played.
static var computer_cars: Array[String] = []

## One, or two in Rivals. The left half of the screen is first.
var players: Array[Player] = []
## The race, or null if this is not one.
var race: Race
var _results: Results
var _podium: Podium
var _best_laps := ConfigFile.new()
var _demolition := Demolition.new()
## The best of this test drive: mph, and seconds from standing to SPRINT.
var _top_speed := 0.0
var _best_sprint := 0.0
## Seconds since the car last stood still, or INF once it has reached SPRINT.
var _sprint := INF
var _parked_for := 0.0
var _menu: PauseMenu
## What the race is drawn on when two share the screen.
var _halves: CanvasLayer

func _enter_tree() -> void:
	Track.use(Track.TEST if mode == Mode.TEST_DRIVE else Track.ARENA if derby else Track.chosen)


func _ready() -> void:
	Music.silence()
	add_child(_demolition)
	# Without the library the studs are unknown, so nothing could hold together.
	if LDrawLibrary.is_installed():
		$Circuit.add_scenery(_demolition)
	if mode == Mode.TEST_DRIVE:
		_add_garage()
	if mode == Mode.RACE or mode == Mode.RIVALS:
		race = Race.new()
	if mode == Mode.RIVALS:
		_add_halves()
	else:
		var start := Transform3D.IDENTITY if mode == Mode.TEST_DRIVE else _start(0, 0.0)
		_add_player(self, Garage.kept(), start, Color.RED)
		_best_laps.load(SavedGame.folder + SavedGame.BEST_LAPS)
		players[0].laps.best = _best_laps.get_value(Track.name, players[0].car.data.name, 0.0)
	_add_menu()
	if race:
		_start_race()
	else:
		players[0].car.driven_by = Racer.Hands.PLAYER


func _add_halves() -> void:
	_halves = CanvasLayer.new()
	add_child(_halves)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_halves.add_child(row)
	for i in SIDES.size():
		var half := HalfScreen.new()
		row.add_child(half)
		_add_player(half.view, _rivals_car(i), _start(i, SIDES[i][1]), SIDES[i][2])
		players[i].car.keys = SIDES[i][0]
		players[i].car.engine.use("ab"[i])


func _rivals_car(side: int) -> CarData:
	var path := rivals_cars[side]
	var car := Garage.kept(path.get_base_dir() + "/") if path.get_file() == Garage.LIFT else LdrLoader.load_car(path)
	if rivals_games[side].is_empty():
		return car
	var driver := DriverDesign.GUESTS[side]
	LDrawLibrary.guests[driver] = rivals_games[side] + DriverDesign.player
	LDrawLibrary.forget(driver)
	return LdrLoader.make_car(car.name, Garage.seated(car.parts, driver))


## Where a player starts: behind the line in their lane, or in a derby one of the places
## round the foot of the banking, facing the middle.
func _start(place: int, lane: float) -> Transform3D:
	if not derby:
		return Track.at(-START, lane)
	var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * place / DERBY_CARS)
	return Transform3D(Basis.looking_at(-out, Vector3.UP, true), out * (Track.BOWL_FLAT - DERBY_INSIDE))


## "screen" is what their view is drawn in.
func _add_player(screen: Node, car: CarData, start: Transform3D, dot: Color) -> void:
	var player: Player = load("res://scenes/player.tscn").instantiate()
	player.car = Racer.new(car)
	player.car.along = -START
	player.race = race
	_add_car(player.car, start)
	screen.add_child(player)
	players.append(player)
	player.map.cars[player.car as Car] = dot


func _add_menu() -> void:
	var buttons: Array[Array] = []
	if not players[0].car.keeps_damage:
		if mode == Mode.RIVALS:
			buttons.append(["Rebuild left", "14", players[0].rebuild])
			buttons.append(["Rebuild right", "14", players[1].rebuild])
		else:
			buttons.append(["Rebuild", "14", players[0].rebuild])
	buttons.append(["Restart", "1", get_tree().reload_current_scene])
	buttons.append(way_back())
	_menu = PauseMenu.new(buttons, RIVALS_KEYS if mode == Mode.RIVALS else KEYS)
	add_child(_menu)


## The button that leaves the track: its caption, colour and what it does.
func way_back() -> Array:
	if mode == Mode.RIVALS:
		return ["Rivals menu", "4", get_tree().change_scene_to_file.bind("res://scenes/rivals.tscn")]
	return ["Garage", "4", get_tree().change_scene_to_file.bind("res://scenes/garage.tscn")]


func _process(_delta: float) -> void:
	if mode == Mode.TEST_DRIVE:
		players[0].show_figures("Top speed: %s\n0 to %d mph: %s" % ["%d mph" % _top_speed if _top_speed >= STANDING else "-",
				SPRINT, "%.1f s" % _best_sprint if _best_sprint > 0.0 else "-"])


func _physics_process(delta: float) -> void:
	for player in players:
		if player.car.driven_by == Racer.Hands.PLAYER and not derby:
			player.return_to_track(delta)
			if mode == Mode.TEST_DRIVE:
				_measure(player.car, delta)
				_park(player, delta)
			elif player.time_lap(delta) and mode != Mode.RIVALS:
				_save_best_lap(player)
	if race:
		_run_race()
	elif players[0].car.keeps_damage and players[0].car.is_wrecked() and _results == null:
		players[0].car.driven_by = Racer.Hands.NOBODY
		_show_results("Wrecked")
	for player in players:
		player.show_warning(delta)


func _save_best_lap(player: Player) -> void:
	if player.laps.last == player.laps.best:
		_best_laps.set_value(Track.name, player.car.data.name, player.laps.best)
		_best_laps.save(SavedGame.folder + SavedGame.BEST_LAPS)


func _add_garage() -> void:
	var building: Node3D = load("res://scenes/garage_building.tscn").instantiate()
	# The grass is at the height of the garage's floor.
	building.position.y = 0.005
	building.get_node("Crowd").car_grew(WAY_OUT)
	add_child(building)
	building.get_node("Bricks").make_solid()
	# As in the garage, where the floor would shine too much.
	$Sun.light_specular = 0.1


## Goes back to building once the car stops in the garage.
func _park(player: Player, delta: float) -> void:
	var car := player.car
	var is_in := Track.GARAGE.has_point(Vector2(car.global_position.x, car.global_position.z))
	player.has_left = player.has_left or not is_in
	var is_parked := player.has_left and is_in and not car.is_wrecked() and car.linear_velocity.length() * 3.6 < PARKING
	_parked_for = _parked_for + delta if is_parked else 0.0
	if _parked_for >= SECONDS_TO_PARK:
		get_tree().change_scene_to_file("res://scenes/garage.tscn")


func _measure(car: Car, delta: float) -> void:
	var speed := car.forward_speed() * MPH
	_top_speed = maxf(_top_speed, speed)
	if absf(speed) < STANDING:
		_sprint = 0.0
		return
	_sprint += delta
	if speed >= SPRINT and _sprint < INF:
		_best_sprint = _sprint if _best_sprint == 0.0 else minf(_best_sprint, _sprint)
		_sprint = INF


func _run_race() -> void:
	for player in players:
		if race.clock < 0.0:
			player.say(str(ceili(-race.clock)), 0.1)
		elif race.clock < 1.0:
			player.say("Go!", 0.1)
	if not players.all(func(player: Player) -> bool: return _is_done(player)):
		for player in players:
			if _is_done(player):
				player.say("Out" if derby else "Wrecked" if race.outs.has(player.car) else "Finished", 0.1)
		return
	var car := players[0].car
	var leader := race.order()[0]
	if _results == null:
		if mode == Mode.RACE and race.times.has(car) and leader == car:
			SavedGame.add_win(Track.name)
		_show_results(("Out" if derby else "Wrecked") if mode == Mode.RACE and race.outs.has(car) else "")
	var last: float = players.map(func(player: Player) -> float:
		return race.times.get(player.car, race.outs.get(player.car))).max()
	if race.clock < last + SECONDS_TO_PODIUM:
		return
	for player in players:
		if race.outs.has(player.car) and not race.outs.has(leader):
			player.camera.target = leader
	if _podium == null and race.is_podium_full():
		_show_podium()


func _is_done(player: Player) -> bool:
	return race.times.has(player.car) or race.outs.has(player.car)


func _show_results(title: String) -> void:
	# There is nothing to rebuild once the race is over.
	if not players[0].car.keeps_damage:
		for button: String in ["Rebuild left", "Rebuild right"] if mode == Mode.RIVALS else ["Rebuild"]:
			_menu.disable(button)
	_results = Results.new(title, race, players.size(), way_back())
	_results.podium.connect(_show_podium)
	add_child(_results)


func _show_podium() -> void:
	_results.hide_podium_button()
	if not LDrawLibrary.is_installed():
		return
	var drivers := PackedStringArray()
	for racer in race.order():
		# In a derby the steps go to the last three driving.
		if derby or not race.outs.has(racer):
			drivers.append(racer.driver_id())
	if drivers.is_empty():
		return
	_podium = Podium.new(drivers, self)
	var layer := CanvasLayer.new()
	layer.add_child(_podium)
	add_child(layer)
	if _halves:
		_halves.visible = false
	for player in players:
		player.get_node("HUD").visible = false
	get_viewport().disable_3d = true
	AudioServer.set_bus_mute(AudioServer.get_bus_index(Sounds.ENGINES), true)
	var crowd := AudioStreamPlayer.new()
	crowd.name = "cheer"
	crowd.stream = Sounds.stream("cheer")
	crowd.volume_db = Sounds.VOLUMES["cheer"] + UNDER_TUNE
	add_child(crowd)
	crowd.play()
	if Settings.has_music:
		var tune := AudioStreamPlayer.new()
		tune.name = "PodiumMusic"
		tune.stream = load(Music.PODIUM)
		tune.volume_db = Music.VOLUME
		tune.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(tune)
		tune.play()


func _exit_tree() -> void:
	get_viewport().disable_3d = false
	AudioServer.set_bus_mute(AudioServer.get_bus_index(Sounds.ENGINES), false)


static func time_text(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]


func _start_race() -> void:
	race.laps = race_laps
	race.players = players.size()
	race.is_mean = players[0].car.keeps_damage
	race.is_derby = derby
	for player in players:
		race.racers.append(player.car)
	var roster := computer_cars.duplicate()
	if roster.is_empty():
		for folder: String in [Garage.STOCK_FOLDER] + ([Garage.cars_folder()] if mode == Mode.RACE else []):
			for file in DirAccess.get_files_at(folder):
				roster.append(folder + file)
		# Anything can be saved; a rival needs somewhere to sit and something to push the car.
		roster = roster.filter(func(path: String) -> bool:
			var car := LdrLoader.load_car(path)
			return (car.engine_power > 0.0 or car.thrust > 0.0) and car.parts.any(
					func(part: CarData.Part) -> bool: return part.spec.role in ["driver", "seat"]))
	var drivers: Array[String] = []
	for file in DirAccess.get_files_at(Racer.FOLDER):
		drivers.append(LdrLoader.load_car(Racer.FOLDER + file).parts.filter(
				func(part: CarData.Part) -> bool: return part.spec.role == "driver")[0].id)
	if derby:
		# A derby has more rivals than there are, so the other ready-made drivers join in.
		for file in DirAccess.get_files_at(LDrawLibrary.DRIVERS):
			if file.ends_with(".ldr") and file not in drivers:
				drivers.append(file)
	var is_mean: bool = rivals_mean if mode == Mode.RIVALS else SavedGame.is_mean
	var computers: int = rivals_computers if mode == Mode.RIVALS else Racer.count
	for i in DERBY_CARS - players.size() if derby else computers:
		var car := LdrLoader.load_car(roster.pick_random())
		var racer := Racer.new(LdrLoader.make_car(car.name, Garage.seated(car.parts, drivers[i])))
		var grid: Array = Racer.GRID[i % Racer.GRID.size()]
		racer.engine.use("b")
		racer.lane = grid[0]
		racer.along = -grid[1] - (BEHIND_PLAYERS if mode == Mode.RIVALS else 0.0)
		racer.pace = grid[2]
		if derby:
			racer.grudge = 0.6 if is_mean else 1.0
		elif mode == Mode.RACE:
			racer.chases = players[0].car
			racer.give = RUBBER_BAND * (0.5 if is_mean else 1.0)
		_add_car(racer, _start(players.size() + i, 0.0) if derby else Track.at(racer.along, racer.lane))
		race.racers.append(racer)
		for player in players:
			player.map.cars[racer as Car] = grid[3] if i < Racer.GRID.size() \
					else Color.from_hsv(float(i) / DERBY_CARS, 0.5, 1.0)
	# Each map lists its own player first, so that their dot is drawn on top.
	for player in players:
		for other in players:
			player.map.cars[other.car as Car] = other.map.cars[other.car as Car]
	for racer in race.racers:
		racer.cars.assign(race.racers)
	add_child(race)


func _add_car(racer: Racer, spot: Transform3D) -> void:
	racer.keeps_damage = derby or (rivals_mean if mode == Mode.RIVALS else SavedGame.is_mean and mode != Mode.TEST_DRIVE)
	add_child(racer)
	racer.place(spot.origin, spot.basis.z)
	if LDrawLibrary.is_installed():
		_demolition.watch(racer)
