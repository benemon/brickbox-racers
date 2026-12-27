extends SceneTree
## Run with: godot --headless --fixed-fps 60 --path . --script tests/check.gd

## How much of door frame 60596 is above its opening: 8 LDU.
const DOOR_LINTEL := 0.1
## A rival from tyre to tyre, in metres.
const CAR_WIDTH := 1.65
## Where the checks keep their own games, away from the player's.
const ROOT := "user://check/"

var _failed := false
## The sounds of the last crash.
var _heard: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	Main.mode = Main.Mode.TIME_TRIAL  # Most checks need an empty track.
	seed(1)  # Rivals draw their cars by lot.
	DriverDesign.player = "check driver.ldr"
	SavedGame.root = ROOT + "games/"
	SavedGame.old_root = ROOT + "old/"
	Settings.path = ROOT + "settings.cfg"
	_remove(ROOT)
	await process_frame
	_check_sounds()
	_check_loudness()
	_check_way_out()
	await _check_road_noise()
	await _check_engine_sound()
	await _check_saved_games()
	var bad := LdrLoader.load_car("res://tests/bad_lines.ldr")
	_check("faulty lines warn and are skipped", bad.parts.size() == 3 and bad.warnings.size() == 4)
	_check("unknown part warning names ID and line",
			"99999" in bad.warnings[0] and "line 3" in bad.warnings[0])
	_check("ill-fitting tyre does not drive", bad.wheels.is_empty())
	var missing := LdrLoader.load_car("res://tests/cars/no_such_car.ldr")
	_check("missing file warns", missing.warnings.size() == 1)

	if LDrawLibrary.is_installed():
		_check_drivers()
		await _check_driver_maker()
		_check_crowd(current_scene.get_node("Building/Crowd"))
		_check_work_noise()
		unload_current_scene()
		await _check_circuits()
		await _check_buildings()
		await _check_bystanders()
		await _check_spectators()
		await _check_breaking()
		_check_brick_buttons()
	_check_models()
	_check_laps()
	await _check_rivals()
	await _check_rival_cars()
	await _check_driven_lap()
	await _check_race()
	await _check_return_to_track()
	await _check_test_drive()
	await _check_mean()
	await _check_two_players()
	await _check_controller()
	if LDrawLibrary.is_installed():
		await _check_crash_camera()

	_check_clipping()
	_check_exhausts()
	await _check_garage()
	await _check_balance()
	await _check_loose_parts()
	await _check_three_wheels()
	await _check_hard_landing()

	_lift("res://tests/cars/low_light.ldr")
	var stock := {}
	for file in DirAccess.get_files_at(Garage.STOCK_FOLDER):
		stock[file.get_basename()] = await _measure(Garage.STOCK_FOLDER + file)
	_check("there are six stock cars", stock.size() == 6)
	_check("the cube is slower than the formula car it shares an engine and wheels with (%.0f and %.0f km/h)" % [
			stock["Bjorn Kube"].top, stock["Formula 3"].top], stock["Bjorn Kube"].top < stock["Formula 3"].top * 0.9)
	_check("the formula car is the fastest and the truck the slowest", stock.keys().all(func(car: String) -> bool:
			return stock[car].top <= stock["Formula 3"].top and stock[car].top >= stock["Racing truck"].top))
	var low := await _measure("res://tests/cars/low_light.ldr")
	var tall := await _measure("res://tests/cars/tall_heavy.ldr")
	var offroad := await _measure("res://tests/cars/low_light_offroad.ldr")
	var bricks := {"wall": "", "line": ""}
	for row in 3:
		for side: int in [-1, 1]:
			bricks.wall += "1 4 %d %d 0 1 0 0 0 1 0 0 0 1 3001.dat\n" % [side * 40, -114 - row * 24]
			bricks.line += "1 4 %d -114 %d 0 0 1 0 1 0 -1 0 0 3001.dat\n" % [side * 20, (row - 1) * 80]
	var shaped := {}
	for shape: String in bricks:
		var file := FileAccess.open("user://check/%s.ldr" % shape, FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string("res://tests/cars/low_light.ldr").replace(
				"0 // Floor\n", bricks[shape]))
		file.close()
		shaped[shape] = LdrLoader.load_car("user://check/%s.ldr" % shape)
		shaped[shape + " top"] = (await _measure("user://check/%s.ldr" % shape)).top
	_check("a wall of bricks drags more than the same bricks in a line",
			is_equal_approx(shaped.wall.mass, shaped.line.mass)
			and shaped.wall.drag_area() > shaped.line.drag_area() * 1.5)
	var drags := {}
	for turn: String in ["3001 0", "3039 0", "3039 180"]:
		var part := LdrLoader.make_part(turn.get_slice(" ", 0), "4",
				Transform3D(Basis(Vector3.UP, deg_to_rad(turn.get_slice(" ", 1).to_float())), Vector3.ZERO))
		drags[turn] = Airflow.drag_area([part] as Array[CarData.Part])
	_check("a brick drags as its flat face does (%.2f m2)" % drags["3001 0"],
			drags["3001 0"] > 0.29 and drags["3001 0"] < 0.34)
	if LDrawLibrary.is_installed():
		_check("a slope drags less than a wall its size, least with the slope in front (%.3f, %.3f m2)" % [
				drags["3039 0"], drags["3039 180"]], drags["3039 0"] < drags["3039 180"]
				and drags["3039 180"] < drags["3001 0"] / 2.0 * 0.95)
	_check("the wall is slower than the line (%.0f and %.0f km/h)" % [shaped["wall top"], shaped["line top"]],
			shaped["wall top"] > 20.0 and shaped["wall top"] < shaped["line top"] * 0.9)
	_check("balloon tyres are slower on tarmac", offroad.time > low.time * 2.0 and offroad.top < low.top)
	_check("balloon tyres corner harder on rough ground", offroad.rough_cornering > low.rough_cornering * 1.2)
	_check("tall car is slower to 30 km/h", tall.time > low.time * 1.8)
	_check("tall car rolls more", tall.roll > low.roll * 1.5)
	_check("jet pushes the car with no drive to the wheels", await _jet_speed(0.0) > 5.0)
	_check("jet turned round pushes the car backwards", await _jet_speed(PI) < -5.0)
	_check("one engine keeps the tall car level", await _least_upright(1) > 0.97)
	_check("four engines lift the tall car's nose", await _least_upright(4) < 0.95)
	await _check_derby()
	_remove(ROOT)
	quit(1 if _failed else 0)


func _measure(path: String) -> Dictionary:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)  # Lets the car stay off the track.
	var data := LdrLoader.load_car(path)
	_check("%s loads cleanly with four wheels" % data.name,
			data.warnings.is_empty() and data.wheels.size() == 4)
	var car := _player(data)
	_test_drive(world, car)
	var rough_time := await _time_to_30(car, Vector3(150, 0, 0))
	var rough_cornering := await _cornering(car)
	Input.action_release("accelerate")
	var time := await _time_to_30(car, Track.at(-30.0).origin)

	Input.action_press("steer_left")
	var roll := 0.0
	var start_heading := car.global_basis.z
	for i in 90:
		await physics_frame
		roll = maxf(roll, rad_to_deg(absf(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))))
	_check("%s reaches 30 km/h in good time (%.1f s)" % [data.name, time], time < 5.0)
	_check("%s steers left" % data.name, start_heading.cross(car.global_basis.z).y > 0.0)
	Input.action_release("steer_left")
	await _wait(12.0)
	var top := car.forward_speed() * 3.6
	Input.action_release("accelerate")

	car.place(Vector3.ZERO, Vector3.BACK)
	car.global_basis = Basis(Vector3.BACK, PI / 2.0)
	car.global_position.y = 1.5
	await _wait(5.0)
	_check("%s recovers after tipping" % data.name, car.global_basis.y.y > 0.95)

	print("%s: %.0f kg, CoG %.2f m, %.0f W, %.0f l, 0-30 km/h %.2f s (rough %.2f s), rough cornering %.1f m/s2, roll %.1f deg, top %.0f km/h" % [
		data.name, data.mass, car.ride_height(), data.engine_power,
		data.fuel_capacity, time, rough_time, rough_cornering, roll, top])
	world.queue_free()
	await process_frame
	return {"time": time, "rough_cornering": rough_cornering, "roll": roll, "top": top}


func _player(data: CarData) -> Racer:
	var car := Racer.new(data)
	car.driven_by = Racer.Hands.PLAYER
	return car


func _menu_button(menu: Node, text: String) -> Button:
	return menu.find_children("*", "Button", true, false).filter(
			func(button: Button) -> bool: return button.name == text)[0]


## Puts another car in the race, and takes the scenery out of its way.
func _test_drive(world: Node3D, car: Car) -> void:
	world.players[0].map.cars = {car: Color.RED} as Dictionary[Car, Color]
	world.players[0].car.queue_free()
	world.players[0].car = car
	world.add_child(car)
	world.players[0].camera.target = car
	for scenery in world.get_node("Circuit").get_children():
		if scenery is Bricks:
			scenery.queue_free()


## Forward speed after 3 seconds with a jet in place of the engine.
func _jet_speed(turned: float) -> float:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)  # Lets the car stay off the track.
	var parts := LdrLoader.load_car("res://tests/cars/low_light.ldr").parts.filter(
			func(part: CarData.Part) -> bool: return part.spec.role != "engine")
	parts.append(LdrLoader.make_part("4229", "72", Transform3D(Basis(Vector3.UP, turned), Vector3(0, -80, 0))))
	var car := _player(LdrLoader.make_car("jet", parts))
	_test_drive(world, car)
	car.place(Track.at(-30.0).origin, Vector3.BACK)
	await _wait(1.0)
	Input.action_press("accelerate")
	await _wait(3.0)
	Input.action_release("accelerate")
	var speed := car.forward_speed() if car.engine_force == 0.0 else 0.0
	world.queue_free()
	return speed


## Upright is 1, on its side is 0.
func _least_upright(count: int) -> float:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)  # Lets the car stay off the track.
	var parts := LdrLoader.load_car("res://tests/cars/tall_heavy.ldr").parts
	for i in count - 1:
		parts.append(LdrLoader.make_part("2877", "72",
				Transform3D(Basis.IDENTITY, Vector3(0, -184 - 24 * i, 20))))
	var car := _player(LdrLoader.make_car("tall_heavy", parts))
	_test_drive(world, car)
	car.place(Track.at(-30.0).origin, Vector3.BACK)
	await _wait(1.0)
	Input.action_press("accelerate")
	var upright := 1.0
	for i in 300:
		await physics_frame
		upright = minf(upright, car.global_basis.y.y)
	Input.action_release("accelerate")
	world.queue_free()
	return upright


## Leaves the throttle held down.
func _time_to_30(car: Car, from: Vector3) -> float:
	car.place(from, Vector3.BACK)
	await _wait(1.0)
	Input.action_press("accelerate")
	var time := 0.0
	while car.forward_speed() < 30.0 / 3.6 and time < 20.0:
		await physics_frame
		time += 1.0 / 60.0
	return time


## Mean sideways acceleration over a second of full lock.
func _cornering(car: Car) -> float:
	Input.action_press("steer_left")
	await _wait(0.5)
	var total := 0.0
	for i in 60:
		await physics_frame
		total += absf(car.angular_velocity.y * car.forward_speed())
	Input.action_release("steer_left")
	return total / 60.0


## Puts a car on the garage's lift, as leaving the garage with it would.
func _lift(path: String) -> void:
	DirAccess.copy_absolute(path, SavedGame.folder + Garage.LIFT)
	var facts := ConfigFile.new()
	facts.set_value("lift", "name", path.get_file().get_basename())
	facts.set_value("lift", "from", "" if path.begins_with("res://") else path)
	facts.save(SavedGame.folder + Garage.LIFT_FACTS)


func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", what])
	_failed = _failed or not ok


func _check_drivers() -> void:
	var ready_made := DirAccess.get_files_at(LDrawLibrary.DRIVERS)
	for model: String in ["res://scenery/garage.ldr", "res://scenery/lift.ldr"]:
		var lines := Array(FileAccess.get_file_as_string(model).split("\n")).filter(
				func(line: String) -> bool: return line.begins_with("1 "))
		var made_up := lines.map(func(line: String) -> String: return line.get_slice(" ", 14)).filter(
				func(file: String) -> bool: return LDrawLibrary.model(file.trim_suffix(".dat")).triangles.is_empty())
		_check("%s uses only library parts %s" % [model, made_up], made_up.is_empty() and lines.size() > 10)
	_check("there are ten ready-made drivers", ready_made.size() == 10)
	var used: PackedStringArray = []
	for id in ready_made:
		for line in LDrawLibrary.text(id).split("\n"):
			if line.begins_with("1 "):
				used.append(line.get_slice(" ", 14).trim_suffix(".dat"))
	var options: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DriverMaker.OPTIONS_PATH))
	for group: String in options:
		for option: Dictionary in options[group]:
			used.append(option.id)
			if option.has("extra"):
				used.append(option.extra.id)
	var unknown := Array(used).filter(
			func(id: String) -> bool: return LDrawLibrary.model(id).triangles.is_empty())
	_check("drivers are made only of library parts %s" % [unknown], unknown.is_empty() and used.size() > 100)

	for id in ready_made:
		var design := DriverDesign.read(id)
		var whole := DriverDesign.PIECES.keys().all(
				func(piece: String) -> bool: return not design.part_of(piece).is_empty())
		_check("%s has every piece, and yellow hands" % id, whole and not design.part_of("Head").is_empty()
				and design.part_of("Hands")[1] == "14")
	var pilot := DriverDesign.read("mystery.ldr")
	_check("drivers stand when shown and sit in the car",
			LDrawLibrary.mesh_from(pilot.standing()).get_aabb().size.y
			> LDrawLibrary.mesh_from(pilot.text()).get_aabb().size.y * 1.2)
	pilot.wear("87995", "5")
	_check("hair replaces a helmet and its visor", pilot.part_of("Head") == PackedStringArray(["87995", "5"])
			and not pilot.text().contains("30124b") and not pilot.text().contains("2447b"))
	pilot.wear("30124b", "15", {"id": "2447b", "colour": "0", "y": 8.0, "z": 0.7})
	pilot.recolour("Head", "4")
	_check("a helmet's colour leaves its visor alone", pilot.part_of("Head")[1] == "4"
			and pilot.text().contains("1 0 0 -69.0 8.7 1 0 0 0 1 0 0 0 1 2447b.dat"))

	var low := LdrLoader.load_car("res://tests/cars/low_light.ldr")
	var empty := low.parts.duplicate()
	empty.pop_back()
	var without := LdrLoader.make_car("", empty)
	_check("a driver adds only mass", is_equal_approx(low.mass - without.mass, 32.0)
			and low.centre_of_gravity.y > without.centre_of_gravity.y and low.engine_power == without.engine_power)


func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in DirAccess.get_directories_at(folder):
		_remove(folder + name + "/")
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + name)
	DirAccess.remove_absolute(folder)


## What was saved before there were games becomes the first one. Leaves a game in play.
func _check_saved_games() -> void:
	DirAccess.make_dir_recursive_absolute(SavedGame.old_root + "drivers")
	DirAccess.make_dir_recursive_absolute(SavedGame.old_root + "cars")
	var look := DriverDesign.read("stunt.ldr")
	look.name = "Old"
	FileAccess.open(SavedGame.old_root + "drivers/" + DriverDesign.player, FileAccess.WRITE).store_string(look.text())
	DirAccess.copy_absolute("res://tests/cars/low_light.ldr", SavedGame.old_root + "cars/car 1.ldr")
	FileAccess.open(SavedGame.old_root + "best_laps.cfg", FileAccess.WRITE).store_string("[Top Tier]\n\n\"car 1\"=50.0\n")
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.2)
	_check("the game opens on the menu", current_scene is MainMenu)
	var old := SavedGame.all()
	_check("what was saved before becomes the first game", old.size() == 1
			and SavedGame.describe(old[0]).driver.name == "Old" and SavedGame.describe(old[0]).cars == 1
			and not SavedGame.describe(old[0]).is_mean and FileAccess.file_exists(old[0] + SavedGame.BEST_LAPS))
	_check("and stays where it was", FileAccess.file_exists(SavedGame.old_root + "cars/car 1.ldr"))
	SavedGame.import_old()
	_check("but only once", SavedGame.all().size() == 1)

	look.name = "Check"
	MainMenu.new_driver = look
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(0.1)
	_menu_button(current_scene, "Mean").pressed.emit()
	await _wait(0.2)
	var mine := SavedGame.folder
	_check("a new game has its rules and goes to the garage", current_scene is Garage and SavedGame.is_mean
			and SavedGame.all().size() == 2 and mine != old[0])
	_check("a new game has no cars or wins", DirAccess.get_files_at(Garage.cars_folder()).is_empty()
			and SavedGame.wins.is_empty())
	SavedGame.add_win("Top Tier")
	SavedGame.add_win("Top Tier")
	var mine_seen := LDrawLibrary.mesh(DriverDesign.player)
	SavedGame.use(old[0])
	_check("each game draws its own driver", not LDrawLibrary.is_installed()
			or LDrawLibrary.mesh(DriverDesign.player) != mine_seen)
	_check("each game has its own rules and wins", not SavedGame.is_mean and SavedGame.wins.is_empty()
			and DriverDesign.read(DriverDesign.player).name == "Old")
	_check("the last game played comes first", SavedGame.all()[0] == old[0])
	SavedGame.use(mine)
	_check("wins are kept", SavedGame.wins == {"Top Tier": 2} and SavedGame.is_mean)
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(0.1)
	_check("the menu's captions fit their bricks", current_scene.find_children("*", "BrickButton", true, false).size() == 5)
	var title: BrickButton = current_scene.find_child("Title", true, false)
	_check("the menu shows the game's name, on a longer brick, and its tagline",
			ProjectSettings.get_setting("application/config/name") == MainMenu.NAME
			and MainMenu.NAME.length() <= BrickButton.TITLE_STUDS - 1
			and title.custom_minimum_size.x > BrickButton.SIZE.x * 1.6
			and current_scene.find_children("*", "Label", true, false).any(
					func(label: Label) -> bool: return label.text == MainMenu.TAGLINE))
	_menu_button(current_scene, "Single player").pressed.emit()
	_check("a single player can go on with a game, or start or load one", ["Continue", "New game", "Load game"].all(
			func(caption: String) -> bool: return current_scene.find_child(caption, true, false) != null))
	current_scene.show_games()
	var shown := current_scene.find_children("*", "Button", true, false).filter(
			func(button: Button) -> bool: return button.text.begins_with("Check"))
	_check("the list shows each game", shown.size() == 1 and shown[0].text == "Check\nMean\nWins: 2\nCars: 0")
	current_scene.show_settings()
	var tune := Music.player
	_check("the menu plays its tune", tune != null and tune.playing)
	_menu_button(current_scene, "Music off").pressed.emit()
	_check("music can be turned off", not tune.playing)
	Settings.has_music = true
	Settings.restore(root)
	_check("settings are kept", not Settings.has_music)
	_menu_button(current_scene, "Music on").pressed.emit()
	_check("and on again", tune.playing)
	SavedGame.is_mean = false
	SavedGame.wins = {}
	unload_current_scene()


## A new driver, then changes to one.
func _check_driver_maker() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(0.1)
	_menu_button(current_scene, "Single player").pressed.emit()
	_menu_button(current_scene, "New game").pressed.emit()
	await _wait(0.1)
	_check("a new game starts with making a driver", current_scene is DriverMaker)
	if not current_scene is DriverMaker:
		return
	var maker: DriverMaker = current_scene
	var facing: Vector3 = maker._camera.global_position
	await _wait(0.5)
	_check("the driver is seen from the front until turned", facing.z > 2.0
			and maker._camera.global_position.is_equal_approx(facing))
	var turn := InputEventMouseMotion.new()
	turn.position = Vector2(100, 400)
	turn.relative = Vector2(150, 0)
	turn.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(turn)
	await process_frame
	await process_frame
	_check("dragging turns the view of the driver", absf(maker._camera.global_position.x) > 1.0)
	maker._name_box.text = " "
	maker.finish()
	_check("a driver needs a name", MainMenu.new_driver == null and maker._message.text == "No name")
	var options: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DriverMaker.OPTIONS_PATH))
	maker.choose("Hair", options.Hair[1])
	maker.recolour("Head", "5")
	maker.choose("Hair", options.Hair[9])
	_check("a new hair style keeps the colour", maker.design.part_of("Head") == PackedStringArray(["87995", "5"]))
	maker.choose("Hair", options.Hair[0])
	_check("a bald driver has a bare head", maker.design.part_of("Head").is_empty()
			and not maker.design.part_of("Face").is_empty())
	maker.recolour("Head", "5")
	maker.choose("Hair", options.Hair[9])
	_check("hair grows back in its own colour", maker.design.part_of("Head") == PackedStringArray(["87995", "0"]))
	maker.choose("Hats", options.Hats[0])
	_check("a hat replaces hair, in its own colour",
			maker.design.part_of("Head") == PackedStringArray(["30124b", "4"]))
	maker.choose("Body", options.Body[4])
	_check("arms match a new body", maker.design.part_of("Left arm")[1] == options.Body[4].colour)
	maker.recolour("Body", "25")
	var shown := maker._swatches.filter(func(swatch: Array) -> bool:
			return swatch[1] == "Body" and swatch[0].button_pressed)
	_check("the driver's colours show which is worn", shown.size() == 1 and shown[0][2] == "25")
	_check("arms match a new body colour", maker.design.part_of("Left arm")[1] == "25")
	maker.choose("Legs", options.Legs[2])
	maker.recolour("Legs", "1")
	_check("printed legs go on, in one colour", maker.design.part_of("Hips") == PackedStringArray(["3815bpy5", "1"])
			and maker.design.part_of("Right leg") == PackedStringArray(["3816cpy5", "1"])
			and maker.design.part_of("Left leg") == PackedStringArray(["3817cpy5", "1"]))
	_check("printed legs still sit down", LDrawLibrary.mesh_from(maker.design.text()).get_aabb().size.y * 1.2
			< LDrawLibrary.mesh_from(maker.design.standing()).get_aabb().size.y)
	maker._name_box.text = "Check"
	maker.finish()
	await _wait(0.1)
	_check("a finished driver goes on to the rules", current_scene is MainMenu)
	_menu_button(current_scene, "Normal").pressed.emit()
	await _wait(0.1)
	_check("then to the garage", current_scene is Garage and not SavedGame.is_mean)
	var saved := DriverDesign.read(DriverDesign.player)
	_check("the driver is kept", saved.name == "Check"
			and saved.part_of("Head")[0] == "30124b" and saved.part_of("Body")[0] == "973p1h")
	DriverMaker.is_new = false
	change_scene_to_file("res://scenes/driver_maker.tscn")
	await _wait(0.1)
	_check("changing a driver starts from how they are",
			current_scene.design.text() == saved.text() and current_scene._name_box.text == "Check")
	await _push_escape()
	_check("Esc opens a menu while making a driver", paused)
	_menu_button(current_scene, "Garage").pressed.emit()
	await _wait(0.1)
	_check("which goes back to the garage", current_scene is Garage and not paused)
	current_scene._name_box.grab_focus()
	await _push_escape()
	_check("Esc opens a menu in the garage, even while typing", paused and Music.player.can_process())
	await _push_escape()
	_check("Esc again goes on building", not paused and current_scene is Garage)
	await _push_escape()
	_menu_button(current_scene, "Main menu").pressed.emit()
	await _wait(0.1)
	_check("the garage's menu goes to the main menu", current_scene is MainMenu and not paused)
	current_scene.show_settings()
	await _push_escape()
	_check("Esc goes back from the settings", current_scene.find_child("Single player", true, false) is Button)
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.1)


## Twenty minutes of the garage, with a big car arriving half way through.
## A hammer is heard when the arm is down, and the other jobs now and then.
func _check_work_noise() -> void:
	for job: Walker.Job in [Walker.Job.HAMMER, Walker.Job.REACH, Walker.Job.WATCH]:
		var walker := Walker.new("grand_prix.ldr")
		root.add_child(walker)
		walker.job = job
		var heard: Array[String] = []
		_listen(walker, heard)
		var highest := 0.0
		for i in 60 * 30:
			var before := heard.size()
			walker.move(1.0 / 60.0)
			if job == Walker.Job.HAMMER and heard.size() > before:
				highest = maxf(highest, 1.0 - sin(walker._time * Walker.HAMMER_RATE))
		match job:
			Walker.Job.HAMMER:
				_check("a hammer is heard as it lands (%d blows in 30 s, %.2f)" % [heard.size(), highest],
						heard.size() in [42, 43] and highest < 0.05 and heard.count("hammer") == heard.size())
			Walker.Job.REACH:
				_check("work at a bench is heard now and then %s" % [heard], heard.size() in range(2, 9)
						and "hammer" not in heard)
			_:
				_check("watching is silent", heard.is_empty())
		heard.clear()
		walker.route = [Vector2(0, 4)]
		while not walker.route.is_empty():
			walker.move(1.0 / 60.0)
		_check("each foot is heard as it lands (%d in 4 m)" % heard.size(), heard.size() in [11, 12]
				and heard.count("step") == heard.size())
		walker.free()


func _check_crowd(crowd: Crowd) -> void:
	var blocked := Crowd._stations.filter(
			func(station: Array) -> bool: return crowd._grid.is_point_solid(Crowd._cell(station[0])))
	_check("every job in the garage can be reached %s" % [blocked], blocked.is_empty())
	var solids: Array[AABB] = []
	for brick: MeshInstance3D in crowd.get_node("../Bricks").get_children():
		var box := brick.transform * brick.mesh.get_aabb()
		if box.end.y > Crowd.ANKLE and box.position.y < Crowd.HAT:
			solids.append(box)
	var lift := AABB(Vector3(-0.25, 0, -0.25), Vector3(0.5, 2, 0.5))
	solids.append(lift)

	var nearest := INF
	var clipped := 0
	var lowest := INF
	var highest := -INF
	var places: Dictionary[Walker, Dictionary] = {}
	var went_out := false
	var came_in := false
	for tick in 20 * 60 * 20:
		if tick == 10 * 60 * 20:
			solids.append(AABB(Vector3(-1.5, 0, -3.4), Vector3(3, 2, 6.8)))
			crowd.car_grew(solids.back())
		var before := crowd.walkers.map(func(walker: Walker) -> float: return walker.position.z)
		crowd._process(0.05)
		for i in crowd.walkers.size():
			var walker := crowd.walkers[i]
			went_out = went_out or (before[i] < 8.25 and walker.position.z >= 8.25)
			came_in = came_in or (before[i] >= 8.25 and walker.position.z < 8.25)
			if walker.route.is_empty():
				places.get_or_add(walker, {})[walker.floor_point()] = true
			for j in i:
				nearest = minf(nearest, walker.floor_point().distance_to(crowd.walkers[j].floor_point()))
		if tick % 10 == 0:
			for walker in crowd.walkers:
				var body := _outline(walker)
				lowest = minf(lowest, body.position.y)
				highest = maxf(highest, body.position.y)
				# Those under way when the car arrives get half a minute to leave.
				if tick < 10 * 60 * 20 or tick > 10 * 60 * 20 + 600:
					clipped += solids.filter(func(solid: AABB) -> bool:
							return solid.intersects(body) and _is_inside(walker, solid)).size()
	_check("figures walk through nothing in twenty minutes (%d)" % clipped, clipped == 0)
	_check("figures keep clear of each other (%.2f m)" % nearest, nearest > 0.8)
	_check("figures' feet stay on the floor (%.3f to %.3f m)" % [lowest, highest], lowest > -0.02 and highest < 0.02)
	_check("every figure keeps moving about", places.size() == Crowd.COUNT
			and places.values().all(func(visited: Dictionary) -> bool: return visited.size() > 5))
	_check("figures go out of the garage and come back", went_out and came_in)
	var caught := crowd.walkers[0]
	caught.position = Vector3(1.0, 0, -3.2)
	caught.route = []
	caught.seconds_left = 0.0
	for tick in 600:
		crowd._process(0.05)
	_check("a figure the car grows around walks out", not solids.back().has_point(caught.position + Vector3.UP))


## The box around a figure as it is posed.
func _outline(walker: Walker) -> AABB:
	var box := AABB()
	for joint: Node3D in walker._joints.values():
		var visual: MeshInstance3D = joint.get_child(0)
		var part := walker.transform * joint.transform * visual.transform * visual.mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return box


func _is_inside(walker: Walker, solid: AABB) -> bool:
	for joint: Node3D in walker._joints.values():
		var visual: MeshInstance3D = joint.get_child(0)
		var placed := walker.transform * joint.transform * visual.transform
		if not solid.intersects(placed * visual.mesh.get_aabb()):
			continue
		for surface in visual.mesh.get_surface_count():
			for point: Vector3 in visual.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				if solid.has_point(placed * point):
					return true
	return false


func _check_laps() -> void:
	var laps := LapTimer.new()
	_check("crossing the line first starts the clock", not _go_round(laps, -0.1, 0.1) and laps.current > 0.0)
	_check("a full lap counts", _go_round(laps, 0.1, TAU + 0.1) and laps.last > 0.0 and laps.best == laps.last)
	var best := laps.best
	_check("a slower lap leaves the best alone", _go_round(laps, 0.1, TAU + 0.1, 2.0)
			and laps.last > best and laps.best == best)
	_go_round(laps, 0.1, 2.0)
	var progress := laps.progress
	_check("driving on adds to the distance", absf(progress - (laps.count + 2.0 / TAU) * Track.length()) < 1.0)
	_go_round(laps, 4.0, 6.0)
	_check("missing a corner does not", laps.progress == progress)
	_check("cutting across the grass does not count", not _go_round(laps, 6.0, TAU + 0.1)
			and laps.last == INF and laps.best == best)
	_check("a lap that does not count adds no distance", laps.progress < progress)
	_check("the lap after a cut counts", _go_round(laps, 0.1, TAU + 0.1))
	_check("going round on the grass does not count", not _go_round(laps, 0.1, TAU + 0.1, 1.0, 12.0))
	laps = LapTimer.new()
	_go_round(laps, -0.1, 0.1)
	_check("shuffling over the line does not count", not _go_round(laps, 0.1, -0.1)
			and not _go_round(laps, -0.1, 0.1) and laps.last == 0.0)
	_check("driving backwards does not count", not _go_round(laps, 0.1, -TAU * 2.0))


## Moves round the track, where TAU is a lap. Returns whether a lap counted.
func _go_round(laps: LapTimer, from: float, to: float, seconds_per_step := 1.0, left := 0.0) -> bool:
	var counted := false
	for i in 401:
		var angle := lerpf(from, to, i / 400.0)
		var where := Track.at(angle / TAU * Track.length(), left).origin
		counted = laps.step(where, seconds_per_step / 60.0) or counted
	return counted


## Drives a car round each circuit, slowing for bends, with the scenery in place.
func _check_driven_lap() -> void:
	_lift("res://tests/cars/low_light.ldr")
	for circuit: String in Track.names():
		Track.use(circuit)
		var world: Node3D = load("res://scenes/main.tscn").instantiate()
		root.add_child(world)
		var car: Car = world.players[0].car
		var whole := car.data
		car.data.name = "check car"
		world.players[0].laps.best = 0.0
		var seconds := 0.0
		while world.players[0].laps.last == 0.0 and seconds < 150.0:
			_steer_round(car)
			await physics_frame
			seconds += 1.0 / 60.0
		_let_go()
		var map: MiniMap = world.players[0].map
		var frame := Rect2(Vector2.ZERO, map.size)
		_check("all of %s fits the mini map" % circuit, range(0, 100).all(func(i: int) -> bool:
				return frame.has_point(map.on_map(Track.at(Track.length() * i / 100.0).origin))))
		_check("a car laps %s in one piece" % circuit,
				world.players[0].laps.last > 15.0 and world.players[0].laps.last < seconds and car.data == whole)
		print("%s: %s" % [circuit, world.players[0]._lap_text(world.players[0].laps.last)])
		var saved := ConfigFile.new()
		saved.load(SavedGame.folder + SavedGame.BEST_LAPS)
		_check("best lap of %s is saved under the car's name" % circuit,
				is_equal_approx(saved.get_value(circuit, "check car", 0.0), world.players[0].laps.last))
		_forget_best_lap(circuit)
		world.free()
		await process_frame
	Track.use(Track.names()[0])


func _steer_round(car: Car) -> void:
	var along := Track.along(car.global_position)
	var aim := car.to_local(Track.at(along + 5.0).origin)
	var bend := Track.at(along + 3.0).basis.z.angle_to(Track.at(along + 13.0).basis.z)
	Input.action_press("steer_left", clampf(aim.x / 1.5, 0.0, 1.0))
	Input.action_press("steer_right", clampf(-aim.x / 1.5, 0.0, 1.0))
	Input.action_press("accelerate", 1.0 if car.forward_speed() < lerpf(13.0, 5.0, minf(bend, 1.0)) else 0.0)


func _let_go() -> void:
	for action: String in ["steer_left", "steer_right", "accelerate"]:
		Input.action_release(action)


## A race of one lap, from the countdown to the podium.
func _check_race() -> void:
	_lift("res://tests/cars/low_light.ldr")
	Main.mode = Main.Mode.RACE
	Main.race_laps = 1
	var world: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	var car := world.players[0].car
	car.data.name = "check car"
	var race := world.race
	Input.action_press("accelerate")
	await _wait(1.5)
	_check("the countdown shows", world.players[0]._warning.visible and world.players[0]._warning.text == "2")
	_check("nobody sets off during the countdown", race.racers.all(func(racer: Racer) -> bool:
			return absf(racer.forward_speed()) < 0.3) and race.racers.size() == 4)
	var seconds := 0.0
	var was_seen := false
	while not race.times.has(car) and seconds < 150.0:
		_steer_round(car)
		await physics_frame
		seconds += 1.0 / 60.0
		was_seen = was_seen or world.players[0]._warning.text == "Go!"
	_let_go()
	_check("Go! shows", was_seen)
	var place := race.order().find(car)
	_check("finishing sets the time and the place", race.times.has(car) and absf(race.times[car] - seconds + 1.5) < 0.1
			and place == race.times.keys().find(car))
	await _wait(0.5)
	_check("the results appear at the finish", world._results != null and world._podium == null)
	# It may have met a rival on the line.
	await _wait(5.0)
	_check("the car drives itself on", car.driven_by == Racer.Hands.ITSELF and car.forward_speed() > 3.0)
	while not race.is_podium_full() and seconds < 200.0:
		await physics_frame
		seconds += 1.0 / 60.0
	await _wait(Main.SECONDS_TO_PODIUM + 0.5)
	_check("the place at the finish stands", race.order().find(car) == place)
	if LDrawLibrary.is_installed():
		_check("the podium has three drivers", world._podium._walkers.size() == 3)
	while race.times.size() < 4 and seconds < 250.0:
		await physics_frame
		seconds += 1.0 / 60.0
	await process_frame
	var shown := world._results._rows.get_children().map(func(cell: Label) -> String: return cell.text)
	_check("only finishing first counts as a win", SavedGame.wins == ({Track.name: 1} if place == 0 else {}))
	_check("everyone gets a time %s" % [shown], shown.size() == 16 and "still racing" not in shown and "" not in shown)
	_forget_best_lap(Track.name)
	world.free()
	await process_frame

	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	race = world.race
	await _wait(Race.SECONDS_TO_GO + 1.0)
	_take_off(race.racers[1], "driver")
	await _wait(Racer.SECONDS_STUCK + 1.0)
	_check("a wrecked rival is rebuilt under Normal rules", race.outs.is_empty() and not race.racers[1].is_wrecked())
	_take_off(race.racers[1], "wheel", 1)
	race.racers[1]._rejoin()
	_check("a rival put back keeps its damage", race.racers[1].data.wheels.size() == 3)
	for i in 4:
		race.racers[i].along = [5.0, 30.0, 20.0, 10.0][i]
	_check("the car that is furthest round leads", race.order().map(func(racer: Racer) -> int:
			return race.racers.find(racer)) == [1, 2, 3, 0])
	race.racers[0].driven_by = Racer.Hands.NOBODY  # So that it stays put.
	race.racers[0].along = Track.length() + 1.0
	await _wait(0.2)
	_check("the podium waits for the others", world._results._podium.disabled and world._podium == null)
	for i in [1, 2]:
		race.racers[i].along = Track.length() + 1.0
	await _wait(0.2)
	var may_press: bool = not world._results._podium.disabled
	world._results._podium.pressed.emit()
	await _wait(0.2)
	_check("and can be asked for once three are home", may_press and world._results._podium.disabled
			and (world._podium != null or not LDrawLibrary.is_installed()))
	world.free()
	_check("leaving the podium turns the view back on", not root.disable_3d)
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await _wait(Race.SECONDS_TO_GO + 1.0)
	for racer in world.race.racers:
		racer.driven_by = Racer.Hands.NOBODY  # So that it stays put.
		racer.along = Track.length() + 1.0
	await _wait(1.0)
	_check("a close finish is seen before the podium", world.race.times.size() == 4 and world._podium == null)
	world.free()
	Main.race_laps = 3
	Main.mode = Main.Mode.TIME_TRIAL
	await process_frame


func _forget_best_lap(circuit: String) -> void:
	var saved := ConfigFile.new()
	saved.load(SavedGame.folder + SavedGame.BEST_LAPS)
	if saved.has_section_key(circuit, "check car"):
		saved.erase_section_key(circuit, "check car")
		saved.save(SavedGame.folder + SavedGame.BEST_LAPS)


## The rivals race alone, with the player's car out of the way.
func _check_rivals() -> void:
	_lift("res://tests/cars/low_light.ldr")
	Main.mode = Main.Mode.RACE
	for circuit: String in Track.names():
		Track.use(circuit)
		var world: Node3D = load("res://scenes/main.tscn").instantiate()
		root.add_child(world)
		world.set_physics_process(false)
		var racers := world.get_children().filter(func(node: Node) -> bool: return node is Racer and node != world.players[0].car)
		var map: MiniMap = world.players[0].map
		_check("%s has three rivals on the grid and the map" % circuit, racers.size() == 3 and map.cars.size() == 4)
		var abreast: float = Racer.GRID[1][0] - Racer.GRID[0][0] + CAR_WIDTH
		_check("three cars abreast (%.1f m) leave as much road again" % abreast, Track.HALF_WIDTH * 2.0 >= abreast * 2.0)
		await _wait(Race.SECONDS_TO_GO - 0.5)
		_check("rivals wait for the start", racers.all(func(racer: Racer) -> bool:
				return racer.along <= 0.0 and racer.data == racer._whole and racer.linear_velocity.length() < 0.5))
		world.players[0].car.place(Vector3(0, 0, 250), Vector3.BACK)
		await _wait(0.5)
		var seconds := 0.0
		var put_back := 0
		while seconds < 180.0 and racers.any(func(racer: Racer) -> bool: return racer.along < Track.length()):
			var waits := racers.map(func(racer: Racer) -> float: return racer._stuck_for)
			await physics_frame
			seconds += 1.0 / 60.0
			for i in racers.size():
				put_back += int(waits[i] > Racer.SECONDS_STUCK - 0.1 and racers[i]._stuck_for == 0.0)
		_check("rivals seldom need putting back on %s (%d times)" % [circuit, put_back], put_back <= 2)
		_check("three rivals lap %s (%.0f s)" % [circuit, seconds], seconds < 180.0)
		if circuit == Track.names()[0]:
			var racer: Racer = racers[0]
			racer.place(Vector3(0, 0, 200), Vector3.BACK)
			await _wait(Racer.SECONDS_STUCK + 1.0)
			_check("a rival off the track goes back to it", Track.is_tarmac(racer.global_position))
		world.free()
		await process_frame
	Main.mode = Main.Mode.TIME_TRIAL
	Track.use(Track.names()[0])


## How far three rivals get in one car in 25 seconds, whether any tipped, and the fastest
## that one means to go anywhere on the lap.
func _rival_run(car: String) -> Array:
	Main.computer_cars = [car]
	var world: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	var rivals := world.race.racers.slice(1)
	for rival in rivals:
		rival.give = 0.0
	var fastest := 0.0
	for metres in range(0, int(Track.length()), 5):
		rivals[0].along = metres
		fastest = maxf(fastest, rivals[0]._limit())
	rivals[0].along = -Racer.GRID[0][1]
	await _wait(Race.SECONDS_TO_GO)
	var tipped := false
	for i in 25 * 60:
		await physics_frame
		tipped = tipped or rivals.any(func(rival: Racer) -> bool: return rival.is_tipped())
	var furthest: float = rivals.map(func(rival: Racer) -> float: return rival.along).max()
	world.free()
	await process_frame
	Main.computer_cars = []
	return [furthest, tipped, fastest]


func _check_derby() -> void:
	_lift("res://tests/cars/low_light.ldr")
	Main.mode = Main.Mode.RACE
	Main.derby = true
	var chosen := Track.chosen
	var world: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	var race := world.race
	var cars := race.racers
	_check("a derby is in the arena, which is not a circuit to race on", Track.name == Track.ARENA
			and Track.ARENA not in Track.names() and Track.chosen == chosen and Track.arena > 20.0)
	var drivers := {}
	for car in cars.slice(1):
		drivers[car.driver_id()] = true
	_check("eight cars start a derby, each rival with a driver of their own %s" % [drivers.keys()],
			cars.size() == 8 and drivers.size() == 7)
	_check("they start at the foot of the banking, facing the middle", cars.all(func(car: Racer) -> bool:
		var out := car.global_position * Vector3(1, 0, 1)
		var faces := car.global_basis.z.dot(-out.normalized())
		return Track.height(out) == 0.0 and out.length() > Track.BOWL_FLAT - 4.0 and faces > 0.99))
	await _wait(Race.SECONDS_TO_GO - 0.5)
	_check("and wait there, whole, for the start", cars.all(func(car: Racer) -> bool:
		return (car.global_position * Vector3(1, 0, 1)).length() > Track.BOWL_FLAT - 5.0 and car.data.parts.size() == car._whole.parts.size()))
	_check("the arena is a bowl: flat in the middle, rising to the wall", Track.height(Vector3.ZERO) == 0.0
			and is_equal_approx(Track.height(Vector3(Track.arena, 0, 0)), Track.BOWL_RIM)
			and Track.height(Vector3(33, 0, 0)) > 0.3 and Track.height(Vector3(100, 0, 0)) == 0.0)
	_check("nothing is rebuilt in a derby", cars.all(func(car: Racer) -> bool: return car.keeps_damage))
	var walls := world.get_node("Circuit").get_children().filter(func(child: Node) -> bool:
		return child is Bricks and child.freeze)
	_check("the wall and the stands do not break, and stand on the rim (%d pieces)" % walls.size(), not LDrawLibrary.is_installed()
			or (walls.size() >= 140 and walls.all(func(wall: Bricks) -> bool: return wall.position.y > Track.BOWL_RIM)))
	_check("the crowd's bank is a step above the rim, to see over the wall",
			Track.height(Vector3(Track.arena + 4.5, 0, 0)) > Track.BOWL_RIM + 0.5)
	var crowds := world.get_node("Circuit").get_children().filter(func(child: Node) -> bool:
		return child is AudioStreamPlayer3D)
	_check("the crowd round the arena is heard from near it, on a loop (%d)" % crowds.size(), not LDrawLibrary.is_installed()
			or (crowds.size() == 10 and crowds[0].playing
			and crowds[0].stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and crowds[0].max_distance < 80.0))
	await _wait(1.0)
	for frame in 60:
		cars[0].linear_velocity = cars[0].global_basis.z * (2.0 if frame % 20 < 10 else -2.0)
		await physics_frame
	await _wait(0.5)
	_check("a car that shuffles about on the spot still counts as stopped (%.1f s)" % cars[0].stopped_for,
			cars[0].stopped_for > 1.8)
	_check("speeds are shown in mph", world.players[0].get_node("HUD/Speed").text.ends_with(" mph"))
	_check("the rivals go for each other", cars.slice(1).filter(func(car: Racer) -> bool:
		return car.linear_velocity.length() > 1.0).size() >= 5)
	_check("and the player is not put back or timed for laps", world.players[0].laps.current == 0.0)
	var pinned: Array = cars.slice(1).filter(func(car: Racer) -> bool: return car._hunt().x > 0.0)
	for car: Racer in pinned:
		car._runs_up = true
	_check("a rival that was pinned reverses away for a run-up (%d)" % pinned.size(), not pinned.is_empty()
			and pinned.any(func(car: Racer) -> bool: return car._hunt().x == -1.0))
	for car: Racer in pinned:
		car._runs_up = false
	if LDrawLibrary.is_installed():
		for i in [0, 2, 3, 4, 5, 6]:
			_take_off(cars[i], "engine")
		await _wait(0.2)
		_check("a car that cannot drive is out, and the derby goes on (%d out)" % race.outs.size(),
				race.outs.size() == 6 and race.outs.has(cars[0]) and race.times.is_empty())
		_take_off(cars[7], "engine")
		_take_off(cars[1], "engine")
		await _wait(0.2)
		var winners := race.times.keys()
		_check("the last car driving wins, even if the last two fail together", winners.size() == 1
				and winners[0] in [cars[1], cars[7]] and race.outs.size() == 7 and race.order()[0] == winners[0]
				and race.order()[-1] in [cars[0], cars[2]] and winners[0].driven_by == Racer.Hands.NOBODY)
	world.free()
	await process_frame
	Main.derby = false
	Track.use(chosen)


func _check_rival_cars() -> void:
	_lift("res://tests/cars/low_light.ldr")
	Main.mode = Main.Mode.RACE
	Track.use("Top Tier")
	var saved := Garage.cars_folder() + "mine.ldr"
	DirAccess.copy_absolute("res://tests/cars/tall_heavy.ldr", saved)
	var brick := FileAccess.open(Garage.cars_folder() + "empty.ldr", FileAccess.WRITE)
	brick.store_string("1 4 0 0 0 1 0 0 0 1 0 0 0 1 3001.dat\n")
	brick.close()
	var pushed := FileAccess.open(Garage.cars_folder() + "pushed.ldr", FileAccess.WRITE)
	pushed.store_string("\n".join(Array(FileAccess.get_file_as_string(saved).split("\n")).filter(
			func(line: String) -> bool: return not line.ends_with(" 2877.dat"))))
	pushed.close()
	_check("a car saved without its engine has none", LdrLoader.load_car(Garage.cars_folder() + "pushed.ldr").engine_power == 0.0
			and LdrLoader.load_car(saved).engine_power > 0.0)
	var roster: Array[String] = ["mine"]
	for file in DirAccess.get_files_at(Garage.STOCK_FOLDER):
		roster.append(file.get_basename())
	var drawn := {}
	var drivers := {}
	var world: Main
	for go in 8:
		world = load("res://scenes/main.tscn").instantiate()
		root.add_child(world)
		for rival: Racer in world.race.racers.slice(1):
			drawn[rival.data.name] = true
			drivers[rival.driver_id()] = true
		if go < 7:
			world.free()
			await process_frame
	_check("but not a saved car with no engine or no driver", not drawn.has("pushed") and not drawn.has("empty"))
	_check("rivals race the player's cars and the ready-made ones %s" % [drawn.keys()],
			drawn.size() >= 4 and drawn.has("mine") and drawn.keys().all(
			func(car: String) -> bool: return car in roster))
	_check("each rival keeps their own driver %s" % [drivers.keys()], drivers.size() == 3
			and "check driver.ldr" not in drivers)
	var rival: Racer = world.race.racers[1]
	var me := world.players[0].car
	_check("the player's car and the rivals' are voiced by different people",
			me.engine._voice == "a" and rival.engine._voice == "b")
	rival.along = 100.0
	me.along = 100.0
	var level := rival._limit()
	me.along = 108.0
	var near := rival._limit()
	me.along = 200.0
	var behind := rival._limit()
	me.along = 0.0
	var ahead := rival._limit()
	_check("a rival near the player drives as usual", is_equal_approx(level, near))
	_check("a rival far behind pushes on and one far ahead eases off (%.1f, %.1f and %.1f m/s)" % [
			ahead, level, behind], ahead < level * 0.9 and behind > level * 1.05)
	me.along = rival.along
	rival.pace = 1.0
	var best := rival._limit()
	rival.pace = 2.0
	_check("no rival asks more of a car than it has", is_equal_approx(rival._limit(), best))
	_check("rivals give way in full under Normal rules", is_equal_approx(rival.give, Main.RUBBER_BAND))
	world.free()
	await process_frame
	SavedGame.is_mean = true
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_check("and by half under Mean ones", is_equal_approx(world.race.racers[1].give, Main.RUBBER_BAND / 2.0))
	world.free()
	await process_frame
	SavedGame.is_mean = false
	DirAccess.remove_absolute(saved)
	DirAccess.remove_absolute(Garage.cars_folder() + "empty.ldr")
	DirAccess.remove_absolute(Garage.cars_folder() + "pushed.ldr")

	Main.computer_cars = ["res://tests/cars/low_light.ldr"]
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	rival = world.race.racers[1]
	rival.give = 0.0
	var slowest: Array[float] = []
	for raised: float in [0.0, 1.0]:
		rival.data.centre_of_gravity.y += raised
		slowest.append(INF)
		for metres in range(0, int(Track.length()), 2):
			rival.along = metres
			slowest[-1] = minf(slowest[-1], rival._limit())
	world.free()
	await process_frame
	_check("the same car a metre taller is taken round the sharpest bend slower (%.1f and %.1f m/s)" % [
			slowest[0], slowest[1]], slowest[1] < slowest[0] * 0.9)
	var sleek := await _rival_run("res://cars/Formula 3.ldr")
	var cube := await _rival_run("res://cars/Bjorn Kube.ldr")
	var truck := await _rival_run("res://cars/Racing truck.ldr")
	_check("a rival in a sleek car gets further than one in a cube (%.0f and %.0f m)" % [sleek[0], cube[0]],
			sleek[0] > cube[0] * 1.08)
	_check("a rival means to go faster in a sleek car than in a cube (%.0f and %.0f km/h)" % [
			sleek[2] * 3.6, cube[2] * 3.6], sleek[2] > cube[2] * 1.1)
	_check("rivals take bends slowly enough for a tall car (tipped: truck %s, cube %s, sleek %s)" % [truck[1], cube[1], sleek[1]],
			not truck[1] and not cube[1] and not sleek[1])
	Main.mode = Main.Mode.TIME_TRIAL
	Track.use(Track.names()[0])


func _check_circuits() -> void:
	for circuit: String in Track.names() + [Track.TEST]:
		Track.use(circuit)
		var demolition := Demolition.new()
		var scene := Circuit.new()
		root.add_child(demolition)
		root.add_child(scene)
		scene.add_scenery(demolition)
		scene.add_child(_ground())
		var road: PackedVector3Array = scene.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_check("the road of %s faces up" % circuit, (road[2] - road[0]).cross(road[1] - road[0]).y > 0.0)
		var kerbs := Circuit.kerb_spots()
		var overlaps := 0
		for i in kerbs.size():
			for j in i:
				overlaps += int(_tiles_overlap(kerbs[i], kerbs[j]))
		_check("no kerb tiles of %s overlap (%d of %d)" % [circuit, overlaps, kerbs.size()],
				overlaps == 0 and kerbs.size() > 100)
		_check("no kerb tiles of %s cross the road" % circuit, kerbs.all(func(spot: Transform3D) -> bool:
				return Track.from_middle(spot.origin) > Track.HALF_WIDTH - Circuit.KERB_WIDTH))
		var on_road := []
		var stood := {}
		for bricks in scene.get_children():
			if bricks is not Bricks:
				continue
			for part: CarData.Part in bricks.structure.parts:
				var foot: Vector3 = bricks.transform * (part.centre - bricks.centre)
				if foot.y < 1.0 and Track.is_tarmac(foot):
					on_road.append(part.id)
			stood[bricks] = bricks.position
		_check("no scenery stands on the road of %s %s" % [circuit, on_road], on_road.is_empty() and not stood.is_empty())
		for i in 120:
			await physics_frame
		var moved := stood.keys().filter(func(bricks: Variant) -> bool:
				return not is_instance_valid(bricks) or bricks.position.distance_to(stood[bricks]) > 0.02)
		_check("scenery of %s stands still until it is hit (%d moved)" % [circuit, moved.size()], moved.is_empty())
		scene.free()
		demolition.free()
	Track.use(Track.names()[0])


## Whether any of a grid of points on one kerb tile lies on another.
func _tiles_overlap(a: Transform3D, b: Transform3D) -> bool:
	if a.origin.distance_to(b.origin) > 1.2:
		return false
	for x in range(-4, 5):
		for z in range(-8, 9):
			var at := b.affine_inverse() * (a * Vector3(x * 0.06, 0, z * 0.06))
			if absf(at.x) < 0.24 and absf(at.z) < 0.49:
				return true
	return false


func _check_brick_buttons() -> void:
	for caption: String in ["Resume", "Rebuild", "Rebuild left", "Rebuild right", "Restart", "Garage",
			"Main menu", "Rivals menu", "Podium", "Race again", "Go again", "Start", "Back",
			"Single player"]:
		var made_of := Array(BrickButton._bricks(caption, "4").split("\n", false)).map(
				func(line: String) -> String: return line.get_slice(" ", 14).trim_suffix(".dat"))
		var letters := made_of.slice(2).map(func(id: String) -> String:
			return " " if id == BrickButton.BLANK else LDrawLibrary.text(id + ".dat").get_slice("\"", 1))
		_check("the %s button is spelt in library tiles" % caption,
				"".join(letters) == caption.to_upper() and caption.length() <= BrickButton.STUDS - 1)


func _check_spectators() -> void:
	var stand := Bricks.new(Structure.new(LdrLoader.read(Circuit.FOLDER + "grandstand.ldr").parts))
	stand.freeze = true
	var car := Node3D.new()
	car.add_to_group(Figure.WATCHED)
	root.add_child(car)
	root.add_child(stand)
	var crowd := stand.get_children().filter(func(node: Node) -> bool: return node is Spectator)
	_check("a stand has eleven seated figures", crowd.size() == 11)
	stand.sleeping = true
	car.position = Vector3(200, 1, 0)
	_check("the crowd sits still when nobody is near", await _count_movers(crowd) == 0)
	car.position = Vector3(6, 1, 8)
	_check("the crowd moves as a car comes past", await _count_movers(crowd) == crowd.size())
	var other: Node3D = car.duplicate()
	root.add_child(other)
	var turned := []
	for x: float in [-8.0, 0.0, 8.0]:
		car.position = Vector3(x, 1, 8)
		other.position = Vector3(-x * 5.0, 1, 30)
		for i in 10:
			crowd[5]._process(0.1)
		turned.append(crowd[5]._joints["Head"].rotation.y)
	_check("heads follow the nearest car as it goes past %s" % [turned], turned[0] < -0.5 and turned[1] < 0.5
			and turned[1] > -0.5 and turned[2] > 0.5)
	other.free()
	stand.sleeping = false
	_check("the crowd keeps still while it is thrown about", await _count_movers(crowd) == 0)
	stand.free()
	car.free()


## How many figures move an arm in eight seconds.
func _count_movers(crowd: Array) -> int:
	var movers := {}
	var before := crowd.map(func(figure: Spectator) -> Basis: return figure._joints["Right arm"].basis)
	for step in 80:
		for i in crowd.size():
			crowd[i]._process(0.1)
			if not crowd[i]._joints["Right arm"].basis.is_equal_approx(before[i]):
				movers[i] = true
	await process_frame
	return movers.size()


func _check_bystanders() -> void:
	Track.use("Top Tier")
	var demolition := Demolition.new()
	var scene := Circuit.new()
	root.add_child(demolition)
	root.add_child(scene)
	scene.add_scenery(demolition)
	scene.add_child(_ground())
	var group: Bystanders = scene.get_children().filter(func(node: Node) -> bool: return node is Bystanders)[0]
	_check("three figures stand by the start", group.walkers.size() == 3)
	group.set_process(false)
	await _wait(0.2)
	_check("nothing knocks them over to begin with", group.walkers.size() == 3)
	var on_track := 0
	var closest := INF
	var walked := 0.0
	for i in 12000:
		var before := group.walkers[0].floor_point()
		group._process(0.05)
		walked += before.distance_to(group.walkers[0].floor_point())
		for walker in group.walkers:
			on_track += int(Track.is_tarmac(walker.global_position + Vector3.RIGHT * Crowd.RADIUS)
					or Track.is_tarmac(walker.global_position - Vector3.RIGHT * Crowd.RADIUS))
			for other in group.walkers:
				if other != walker:
					closest = minf(closest, walker.floor_point().distance_to(other.floor_point()))
	_check("in ten minutes they walk about (%.0f m) but never on the track" % walked, walked > 20.0 and on_track == 0)
	_check("they keep out of each other (%.2f m)" % closest, closest > Crowd.RADIUS)
	var car := Node3D.new()
	car.add_to_group(Figure.WATCHED)
	root.add_child(car)
	car.global_position = group.global_position + Vector3(8, 2, 0)
	for i in 200:
		group._process(0.05)
	_check("they wave as a car comes past", group.walkers.all(func(walker: Walker) -> bool:
			return walker.route.is_empty() and walker.job == Walker.Job.WAVE))
	var looks := []
	for side: float in [-6.0, 6.0]:
		car.global_position = Track.at(Track.bystanders.at + side).origin
		for i in 20:
			group._process(0.05)
		looks.append(group.walkers[0]._joints["Head"].rotation.y)
	_check("their heads follow the car %s" % [looks], absf(looks[0] - looks[1]) > 0.5)
	car.free()
	var hit := group.walkers[0]
	var ball := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	ball.add_child(shape)
	root.add_child(ball)
	ball.global_position = hit.global_position + Vector3.UP * 0.6
	await _wait(0.2)
	_check("a figure that is hit falls over", hit not in group.walkers and hit.get_parent() is RigidBody3D)
	ball.free()
	scene.free()
	demolition.free()
	Track.use(Track.names()[0])


## Minifigures set the scale: trees are several times their height, and each building has a door they can walk through, and
## storeys taller than they are. Each is one piece until a car hits it.
func _check_buildings() -> void:
	var tallest := 0.0
	for file in DirAccess.get_files_at("res://drivers"):
		tallest = maxf(tallest, LDrawLibrary.mesh_from(DriverDesign.read(file).standing()).get_aabb().size.y)
	for file in DirAccess.get_files_at(Circuit.FOLDER):
		var kind := file.get_slice("_", 0).get_basename()
		if kind in ["tree", "pine"]:
			var tree := Structure.new(LdrLoader.read(Circuit.FOLDER + file).parts)
			var top := 0.0
			for part in tree.parts:
				top = maxf(top, (part.transform * LDrawLibrary.mesh(part.id).get_aabb()).end.y)
			_check("%s (%.1f m) is one piece, three to five figures tall" % [file, top], tree.pieces().size() == 1
					and top > tallest * 3.0 and top < tallest * 5.0)
		if kind not in ["building", "shed", "hangar", "studio"]:
			continue
		var whole := Structure.new(LdrLoader.read(Circuit.FOLDER + file).parts)
		_check("%s is one piece" % file, whole.pieces().size() == 1)
		if kind in ["building", "shed"]:
			var doors := whole.parts.filter(func(part: CarData.Part) -> bool:
					return part.id == "60596" and is_zero_approx(part.centre.y - part.size.y / 2.0))
			_check("a %.2f m minifigure can walk into %s" % [tallest, file],
					not doors.is_empty() and tallest < doors[0].size.y - DOOR_LINTEL)
	var depths: Dictionary[String, float] = {"building_3x1_red": 4.5, "building_6x4_red": 4.5, "shed_blue": 1.5, "hangar": 15.5}
	for file in depths:
		var lost := await _crash("res://tests/cars/tall_heavy.ldr", 60, file, depths[file] / 2.0)
		_check("a car at 60 km/h breaks %s (%d parts)" % [file, lost.y], lost.y > 0)


func _ground() -> StaticBody3D:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	return ground


## Runs a car into some scenery. Returns how many parts the car and the scenery lost.
func _check_loudness() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	for sound: String in Sounds.VOLUMES:
		Sounds.play_at(holder, sound, Vector3.ZERO, 4.0)
	var too_loud := holder.get_children().filter(func(player: AudioStreamPlayer3D) -> bool:
		return player.max_db > player.volume_db)
	_check("no sound gets louder than its volume close to the camera",
			holder.get_child_count() == Sounds.VOLUMES.size() and too_loud.is_empty())
	holder.free()


func _check_way_out() -> void:
	Track.use(Track.TEST)
	# The garage's door faces +Z, so right is -X.
	var pit_way := Track.on(Track.pit, Track.pit.get_baked_length() / 2.0, 0.0).basis.z
	_check("the way round the test track is right, out of the garage",
			Track.at(0.0).basis.z.x < -0.9 and pit_way.x < -0.9)
	Track.use(Track.names()[0])


func _check_road_noise() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_ground())
	var car := Car.new(LdrLoader.load_car("res://tests/cars/low_light.ldr"))
	holder.add_child(car)
	car.place(Vector3.ZERO, Vector3.BACK)
	await _wait(0.5)
	_check("a car standing still makes no road noise", car.road.volume_linear < 0.02 and car.road.playing)
	var heard: Array[Vector2] = []
	for speed: float in [4.0, 12.0]:
		car.linear_velocity = Vector3.BACK * speed
		await _wait(0.3)
		heard.append(Vector2(car.road.volume_linear, car.road.pitch_scale))
	_check("road noise is louder and higher with speed %s" % [heard],
			heard[0].x > 0.05 and heard[1].x > heard[0].x * 1.5 and heard[1].y > heard[0].y * 1.2)
	car.global_position.y += 20.0
	await _wait(0.5)
	_check("and stops in the air", car.road.volume_linear < 0.01)
	_take_off(car, "engine")
	_check("and lasts when parts come off", car.road.playing and car.road.get_parent() == car)
	var loop: AudioStreamWAV = car.road.stream
	_check("the road noise loops", loop.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and loop.loop_end >= roundi(loop.get_length() * loop.mix_rate) - 1)
	holder.free()


func _check_engine_sound() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_ground())
	Track.use(Track.names()[0])
	var car := Car.new(LdrLoader.load_car("res://tests/cars/low_light.ldr"))
	holder.add_child(car)
	car.place(Track.at(0.0).origin, Vector3.BACK)
	var engine := car.engine
	var others: Array[Car] = []
	for path: String in ["res://tests/cars/low_light.ldr", "res://cars/Racing truck.ldr"]:
		others.append(Car.new(LdrLoader.load_car(path)))
		holder.add_child(others.back())
		others.back().place(Track.at(40.0 * others.size()).origin, Vector3.BACK)
	_check("a heavy car's driver sounds deeper than a light car's (%.2f, %.2f)" % [others[1].engine.tune, engine.tune],
			others[1].engine.tune < engine.tune * 0.97 and is_equal_approx(engine.loops["idle"].pitch_scale, engine.tune))
	_check("two cars alike do not sound quite alike", others[0].engine.tune != engine.tune
			and absf(others[0].engine.tune - engine.tune) < 0.1)
	others[0].free()
	others[1].free()
	var top := pow(car.data.engine_power / (Car.AIR * car.data.drag_area()), 1.0 / 3.0)
	var full := func(sound: String) -> float: return db_to_linear(Sounds.VOLUMES[sound])
	await _wait(0.6)
	_check("a car standing still idles", engine.loops["idle"].volume_linear > 0.8 * full.call("idle")
			and engine.loops["flat"].volume_linear < 0.02 and not engine.shot.playing)
	Input.action_press("accelerate")
	await _wait(0.5)
	_check("pulling away, the driver revs up", engine.shot.playing and engine.shot_is == "rev")
	_check("and makes no other noise meanwhile", EngineSound.LOOPS.all(func(sound: String) -> bool:
		return engine.loops[sound].volume_linear == 0.0))
	var heard: Array[Vector2] = []
	for share: float in [0.2, 0.5, 0.9]:
		car.linear_velocity = Vector3.BACK * top * share
		await _wait(0.4)
		if share == 0.5:
			_check("and changes gear on the way up", engine.shot.playing and engine.shot_is == "gear")
		engine.shot.stop()
		car.linear_velocity = Vector3.BACK * top * share
		await _wait(0.2)
		heard.append(Vector2(engine.loops["flat"].volume_linear, engine.loops["flat"].pitch_scale))
	_check("the engine is louder and higher with speed %s" % [heard], heard[2].x > heard[0].x * 1.5
			and heard[2].y > heard[0].y * 1.2 and is_equal_approx(engine.shot.pitch_scale, engine.tune) and engine.loops["idle"].volume_linear < 0.3 * full.call("idle"))
	_check("a car with no jet makes no jet noise", engine.loops["jet"].volume_linear == 0.0)
	Input.action_release("accelerate")
	car.linear_velocity = Vector3.BACK * top * 0.9
	await _wait(0.4)
	_check("letting go at speed, the driver slows down", engine.shot.playing and engine.shot_is == "slow")
	Input.action_press("accelerate")
	car.linear_velocity = Vector3.BACK * top * 0.5
	await _wait(0.3)
	_check("pressing again while moving cuts that off with a gear change", engine.shot.playing and engine.shot_is == "gear")
	Input.action_release("accelerate")
	await _wait(0.3)
	_check("and letting go again slows down again", engine.shot.playing and engine.shot_is == "slow"
			and engine.shot.get_playback_position() < 0.4)
	_check("driving straight, the tyres are quiet", not engine.screech.playing)
	car.linear_velocity = Vector3.RIGHT * 8.0
	await _wait(0.1)
	_check("sliding sideways on tarmac, they screech", Track.is_tarmac(car.global_position) and engine.screech.playing)
	_take_off(car, "engine")
	car.linear_velocity = Vector3.ZERO
	await _wait(0.6)
	_check("a car with no engine makes no engine noise", LDrawLibrary.is_installed() == false
			or (engine.get_parent() == car and engine.loops["idle"].volume_linear == 0.0
			and engine.loops["flat"].volume_linear == 0.0))
	var bus := AudioServer.get_bus_index(Sounds.ENGINES)
	_check("engine noises share a bus with a chorus and the tyres do not", bus > 0 and AudioServer.get_bus_effect_count(bus) == 1
			and AudioServer.get_bus_effect(bus, 0) is AudioEffectChorus
			and engine.shot.bus == Sounds.ENGINES and engine.loops["idle"].bus == Sounds.ENGINES
			and engine.screech.bus == &"Master")
	for sound in EngineSound.LOOPS:
		var loop: AudioStreamWAV = engine.loops[sound].stream
		_check("the %s noise loops" % sound, loop.loop_mode == AudioStreamWAV.LOOP_FORWARD)
	holder.free()


func _check_sounds() -> void:
	for sound in Sounds.VOLUMES:
		var takes := Sounds.stream(sound)
		var plain := range(takes.streams_count).all(func(i: int) -> bool:
			return (takes.get_stream(i) as AudioStreamWAV).format == AudioStreamWAV.FORMAT_16_BITS)
		_check("there are uncompressed takes of %s (%d)" % [sound, takes.streams_count],
				takes.streams_count > 0 and plain)
	_check("the workshop echoes", AudioServer.get_bus_effect(AudioServer.get_bus_index(Sounds.ROOM), 0) is AudioEffectReverb)
	var demolition := Demolition.new()
	root.add_child(demolition)
	var heard: Array[String] = []
	_listen(demolition, heard)
	for parts: int in [1, 5, 40]:
		demolition._came_off = parts
		demolition._sound_crash(1.0)
	_check("a crash sounds as big as it is %s" % [heard], ", ".join(heard) == "drop, crash, pour")
	demolition.free()


## Adds the sounds that start under a node to a list.
func _listen(to: Node, heard: Array[String]) -> void:
	to.child_entered_tree.connect(func(node: Node) -> void:
		if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
			heard.append(node.name.rstrip("0123456789")))


func _crash(file: String, speed: float, scenery := "wall", behind := 0.0) -> Vector2i:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_ground())
	var demolition := Demolition.new()
	holder.add_child(demolition)
	_heard.clear()
	_listen(demolition, _heard)
	var wall := Bricks.new(Structure.new(LdrLoader.read(Circuit.FOLDER + scenery + ".ldr").parts))
	wall.position.z += behind
	wall.sleeping = true
	var bricks := wall.structure.parts.size()
	holder.add_child(wall)
	demolition.watch(wall)
	var car := Car.new(LdrLoader.load_car(file))
	holder.add_child(car)
	demolition.watch(car)
	car.place(Vector3(0, 0, -3), Vector3.BACK)
	await _wait(0.3)
	var whole := car.data.parts.size()
	car.linear_velocity = Vector3.BACK * speed / 3.6
	await _wait(1.5)
	var left := 0
	for piece in holder.get_children():
		if piece is Bricks:
			left = maxi(left, piece.structure.parts.size())
	var lost := Vector2i(whole - car.data.parts.size(), bricks - left)
	var is_wrecked := car.is_wrecked()
	car.repair()
	car.place(Vector3(0, 0, -10), Vector3.BACK)
	_check("being put back is not a hit", demolition._before[car][0] == Vector3.ZERO)
	await _wait(0.2)
	_check("a rebuilt car is whole and its lost pieces are gone (%d km/h: %d of %d parts, %d pieces)" % [
			speed, car.data.parts.size(), whole, car.lost.get_child_count()], not car.is_wrecked()
			and car.data.parts.size() == whole and car.lost.get_child_count() == 0)
	if speed > 70:
		_check("a car at %d km/h is wrecked" % speed, is_wrecked)
	holder.free()
	return lost


func _check_breaking() -> void:
	var parts := LdrLoader.read("res://scenery/wall.ldr").parts
	var wall := Structure.new(parts)
	_check("bricks of a wall hold together", wall.pieces().size() == 1)
	_check("a brick comes off if pushed harder than its studs hold",
			wall.hit({parts[0]: 8 * Structure.STUD_HOLD + 1.0}, 0.0) > 0.0 and wall.pieces().size() == 2)
	wall = Structure.new(parts)
	_check("a brick stays if pushed less than that",
			wall.hit({parts[0]: 8 * Structure.STUD_HOLD - 1.0}, 0.0) == 0.0 and wall.pieces().size() == 1)

	var car := LdrLoader.load_car("res://tests/cars/low_light.ldr")
	var structure := Structure.new(car.parts)
	_check("a car is in one piece", structure.pieces().size() == 1)
	structure.hit({} as Dictionary[CarData.Part, float], 10.0)
	var loose := structure.pieces().filter(func(piece: Structure) -> bool: return piece.parts.size() < 3)
	_check("stopping dead throws the driver out but not the wheels",
			loose.size() == 1 and loose[0].parts[0].spec.role == "driver")
	structure = Structure.new(car.parts)
	structure.hit({} as Dictionary[CarData.Part, float], 1000.0)
	_check("a tyre never leaves its wheel", structure.pieces().filter(
			func(piece: Structure) -> bool: return piece.parts.size() == 2).size() == 4)

	for file in DirAccess.get_files_at(Garage.STOCK_FOLDER):
		var tap := await _crash(Garage.STOCK_FOLDER + file, 16)
		_check("%s survives a tap" % file, tap.x == 0)
		var knock := await _crash(Garage.STOCK_FOLDER + file, 70)
		_check("%s loses parts in a crash (%d)" % [file, knock.x], knock.x > 0)
	var slow := await _crash("res://tests/cars/low_light.ldr", 12)
	_check("nothing breaks at 12 km/h %s" % slow, slow == Vector2i.ZERO and _heard.is_empty())
	var quick := await _crash("res://cars/Rally car.ldr", 22)
	_check("a bump does not sound like a big crash %s" % [_heard], not _heard.is_empty() and "pour" not in _heard)
	_check("a bump at 22 km/h costs a big car only a few parts (%d)" % quick.x, quick.x < 6)
	var fast := await _crash("res://cars/Rally car.ldr", 75)
	_check("a big crash sounds like one %s" % [_heard], "pour" in _heard)
	_check("a faster crash breaks more of the car and the wall %s %s" % [quick, fast],
			fast.x > quick.x and fast.y > quick.y and quick.y > 0)


## Breaks a spinning car against a wall, then puts it back.
func _check_crash_camera() -> void:
	_lift("res://tests/cars/tall_heavy.ldr")
	Main.mode = Main.Mode.TEST_DRIVE
	for speed: float in [70.0, 90.0]:
		var world: Main = load("res://scenes/main.tscn").instantiate()
		root.add_child(world)
		var car := world.players[0].car
		car.place(Track.at(20.0).origin, Track.at(20.0).basis.z)
		await _wait(2.0)
		car.driven_by = Racer.Hands.NOBODY
		var wall := Bricks.new(Structure.new(LdrLoader.read("res://scenery/wall.ldr").parts))
		world.add_child(wall)
		wall.global_position = car.global_position * Vector3(1, 0, 1) + car.global_basis.z * 8.0 + Vector3.UP
		world._demolition.watch(wall)
		car.linear_velocity = car.global_basis.z * speed / 3.6
		car.angular_velocity = Vector3(3, 1, 4)
		var camera := world.players[0].camera
		var fastest := 0.0
		var furthest := 0.0
		for i in 170:
			var before := camera.global_basis.get_rotation_quaternion()
			await physics_frame
			fastest = maxf(fastest, before.angle_to(camera.global_basis.get_rotation_quaternion()) * 60.0)
			furthest = maxf(furthest, (-camera.global_basis.z).angle_to(
					_driver_shape(car).global_position - camera.global_position))
		_check("a car breaks at %d km/h" % speed, car.lost.get_child_count() > 0)
		_check("the camera stays steady as it does (%d degrees a second)" % rad_to_deg(fastest),
				fastest < deg_to_rad(400.0))
		_check("and keeps the driver in view (%d degrees off)" % rad_to_deg(furthest),
				furthest > 0.0 and furthest < deg_to_rad(20.0))
		car.repair()
		car.place(car.global_position, -car.global_basis.z)
		await _wait(3.0)
		var behind := camera.global_position - car.global_position
		_check("then goes back behind the rebuilt car", behind.dot(car.global_basis.z) < -5.0)
		world.free()
	Main.mode = Main.Mode.TIME_TRIAL
	await process_frame


## The solid shape of a car's driver, in the car or in a piece that came off.
func _driver_shape(car: Car) -> CollisionShape3D:
	for body: RigidBody3D in [car] + car.lost.get_children():
		for i: int in body.shape_parts.size():
			if body.shape_parts[i].spec.role == "driver":
				return body.find_children("*", "CollisionShape3D", false, false)[i]
	return null


## Drives and works the menu as a controller would. The engine sees the same events.
func _check_two_players() -> void:
	Main.mode = Main.Mode.RIVALS
	SavedGame.is_mean = true
	SavedGame.wins = {}
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(0.1)
	var world: Main = current_scene
	var left := world.players[0]
	var right := world.players[1]
	_check("two players race alone", world.race.racers == ([left.car, right.car] as Array[Racer]))
	_check("each has a car and a driver of their own", left.car.data.name != right.car.data.name
			and left.car.driver_id() != right.car.driver_id() and not right.car.driver_id().is_empty())
	_check("a one-player game's rules do not count", not world.race.is_mean and not left.car.keeps_damage)
	var halves := [left.get_viewport(), right.get_viewport()]
	_check("each has half of the screen, and one world", halves[0] != halves[1]
			and halves[0].get_camera_3d() == left.camera and halves[1].get_camera_3d() == right.camera
			and halves[0].find_world_3d() == halves[1].find_world_3d()
			and left.camera.target == left.car and right.camera.target == right.car)
	_check("the labels are the size they are for one", left.get_node("HUD/Position").size.x == 240.0
			and is_equal_approx(left.get_viewport().get_visible_rect().size.y, root.get_visible_rect().size.y))
	_check("both maps show both cars", left.map.cars == right.map.cars and left.map.cars.size() == 2
			and left.map.cars[left.car as Car] != left.map.cars[right.car as Car])
	await _wait(Race.SECONDS_TO_GO)
	_push_key(KEY_W, true)
	await _wait(1.0)
	_check("W drives only the left car", left.car.forward_speed() > 2.0 and absf(right.car.forward_speed()) < 0.5)
	_check("the one in front is first", left._position.text == "1" and right._position.text == "2")
	_push_key(KEY_W, false)
	_push_key(KEY_UP, true)
	_push_key(KEY_RIGHT, true)
	await _wait(1.0)
	_check("the arrows drive only the right car", right.car.forward_speed() > 2.0 and right.car.steering < -0.05
			and absf(left.car.steering) < 0.01)
	_push_key(KEY_UP, false)
	_push_key(KEY_RIGHT, false)
	await _wait(0.5)
	var speeds := [left.car.forward_speed(), right.car.forward_speed()]
	_move_stick(JOY_AXIS_TRIGGER_RIGHT, 1.0, 1)
	await _wait(1.0)
	_check("the second controller drives only the right car", right.car.forward_speed() > speeds[1] + 1.0
			and left.car.forward_speed() < speeds[0])
	_move_stick(JOY_AXIS_TRIGGER_RIGHT, 0.0, 1)
	_take_off(right.car, "wheel")
	var parts := right.car.data.parts.size()
	_menu_button(world._menu, "Rebuild right").pressed.emit()
	_check("a car can be mended from the menu", right.car.data.parts.size() > parts)
	left.laps.count = world.race.laps
	left.laps.progress = 1e6
	await _wait(0.2)
	_check("the first home waits for the other", left._warning.text == "Finished" and world._results == null
			and right.car.driven_by == Racer.Hands.PLAYER)
	right.laps.count = world.race.laps
	right.laps.progress = 1e6
	await _wait(0.2)
	_check("the results appear when both are home", world._results != null
			and world.race.order() == ([left.car, right.car] as Array[Racer]))
	await _wait(Main.SECONDS_TO_PODIUM + 0.2)
	_check("the podium has two drivers, on the whole screen", not LDrawLibrary.is_installed()
			or world._podium._walkers.size() == 2 and not world._halves.visible)
	_check("the engines are quiet on the podium", not LDrawLibrary.is_installed()
			or AudioServer.is_bus_mute(AudioServer.get_bus_index(Sounds.ENGINES)))
	var cheer: AudioStreamPlayer = world.get_node_or_null("cheer")
	_check("the crowd cheers the podium, quieter than at a grandstand", not LDrawLibrary.is_installed()
			or (cheer != null and cheer.playing and cheer.volume_db < Sounds.VOLUMES["cheer"]))
	var tune: AudioStreamPlayer = world.get_node_or_null("PodiumMusic")
	_check("and its tune plays, if music is on", not LDrawLibrary.is_installed()
			or (tune != null and tune.playing and tune.stream.resource_path == Music.PODIUM) == Settings.has_music)
	_check("nothing is kept in a saved game", SavedGame.wins.is_empty())
	_menu_button(world._results, "Rivals menu").pressed.emit()
	await _wait(0.1)
	_check("and back to choosing, with the engines heard again", current_scene is RivalsSetup
			and not AudioServer.is_bus_mute(AudioServer.get_bus_index(Sounds.ENGINES)))
	var setup: RivalsSetup = current_scene
	var game := SavedGame.all()[0]
	var mine := SavedGame.folder
	var bare := game + SavedGame.CARS + "no driver.ldr"
	FileAccess.open(bare, FileAccess.WRITE).store_string("1 4 0 0 0 1 0 0 0 1 0 0 0 1 3001.dat\n")
	var built := game + SavedGame.CARS + "built.ldr"
	DirAccess.copy_absolute(Garage.STOCK_FOLDER + "Rally car.ldr", built)
	var seat_only := game + SavedGame.CARS + "seat only.ldr"
	FileAccess.open(seat_only, FileAccess.WRITE).store_string("\n".join(Array(FileAccess.get_file_as_string(
			built).split("\n")).filter(func(line: String) -> bool: return not line.ends_with(".ldr"))))
	var lift_was := [FileAccess.get_file_as_bytes(game + Garage.LIFT), FileAccess.get_file_as_bytes(game + Garage.LIFT_FACTS)]
	DirAccess.copy_absolute(built, game + Garage.LIFT)
	var facts := ConfigFile.new()
	facts.set_value("lift", "name", "new one")
	facts.set_value("lift", "is_changed", true)
	facts.save(game + Garage.LIFT_FACTS)
	_check("each player picks from the ready-made cars or a saved game",
			setup._games.all(func(row: Control) -> bool: return row.get_child_count() == SavedGame.all().size() + 1)
			and setup._cars[0].get_child_count() == 6 and not setup._start.disabled)
	setup.choose_game(0, game)
	var offered := setup._cars[0].get_children().map(func(card: Button) -> String: return card.text)
	_check("a saved game offers its cars and the ready-made ones %s" % [offered],
			offered.size() == 9 and offered[1] == "built" and offered.has("Rally car") and setup._cars[1].get_child_count() == 6)
	_check("first of them the unsaved car in its garage", offered[0] == RivalsSetup.IN_GARAGE
			and Garage.kept(game).name == "new one")
	_check("a car with no seat is not offered, and one with an empty seat is", not offered.has("no driver")
			and offered.has("seat only") and Garage.seated(LdrLoader.load_car(seat_only).parts, "rally.ldr").any(
			func(part: CarData.Part) -> bool: return part.id == "rally.ldr"))
	facts.set_value("lift", "is_changed", false)
	facts.save(game + Garage.LIFT_FACTS)
	setup.choose_game(0, game)
	_check("a car in the garage that is saved is offered once", setup._cars[0].get_child_count() == 8)
	FileAccess.open(game + Garage.LIFT, FileAccess.WRITE).store_buffer(lift_was[0])
	FileAccess.open(game + Garage.LIFT_FACTS, FileAccess.WRITE).store_buffer(lift_was[1])
	DirAccess.remove_absolute(seat_only)
	DirAccess.remove_absolute(bare)
	DirAccess.remove_absolute(built)
	setup.choose_car(0, Garage.STOCK_FOLDER + "Go kart.ldr")
	setup.choose_game(1, game)
	setup.choose_car(1, Garage.STOCK_FOLDER + "Formula 3.ldr")
	setup.choose_game(1, "")
	_check("a car that is no longer offered is not kept", Main.rivals_cars[1] == Garage.STOCK_FOLDER + "Formula 3.ldr")
	for choice: Array in [["Rules", 1], ["Computer cars", 2], ["Laps", 0]]:
		(setup.find_child(choice[0], true, false) as MenuButton).get_popup().index_pressed.emit(choice[1])
	setup.start()
	await _wait(0.2)
	world = current_scene
	left = world.players[0]
	right = world.players[1]
	var theirs: DriverDesign = SavedGame.describe(game).driver
	_check("a saved game's driver takes the car picked", left.car.data.name == "Go kart"
			and left.car.driver_id() == DriverDesign.GUESTS[0] and left.car.driver_name() == theirs.name
			and DriverDesign.read(left.car.driver_id()).text() == theirs.text())
	_check("a ready-made car keeps its own driver", right.car.driver_id() == "grand_prix.ldr")
	_check("the game being played is left alone", SavedGame.folder == mine)
	_check("the race is as chosen", world.race.is_mean and left.car.keeps_damage and world.race.laps == 1
			and world.race.racers.size() == 4 and left.map.cars.size() == 4
			and left.map.cars.keys()[0] == left.car and right.map.cars.keys()[0] == right.car)
	_check("computer cars start behind the players", world.race.racers.slice(2).all(
			func(racer: Racer) -> bool: return racer.along < left.car.along - 4.0))
	_check("Mean leaves the rebuilding out of the menu", world._menu.find_child("Rebuild left", true, false) == null)
	_take_off(left.car, "driver")
	await _wait(Race.SECONDS_TO_GO + 0.5)
	_check("a wreck puts one player out, and the other races on", world.race.outs.has(left.car)
			and left._warning.text == "Wrecked" and world._results == null and right.car.driven_by == Racer.Hands.PLAYER)
	change_scene_to_file("res://scenes/rivals.tscn")
	await _wait(0.1)
	setup = current_scene
	var bar: Control = setup._start.get_parent()
	bar.get_node("Mode").get_popup().index_pressed.emit(1)
	_check("Rivals can be a derby, with no track, laps or number of cars to pick", RivalsSetup.is_derby
			and not bar.get_node("Track").visible and not bar.get_node("Laps").visible
			and not bar.get_node("Computer cars").visible and bar.get_node("Rules").visible)
	setup.start()
	await _wait(0.1)
	world = current_scene
	_check("with both players and six computer cars in the arena", Track.name == Track.ARENA
			and world.race.is_derby and world.race.racers.size() == Main.DERBY_CARS and world.players.size() == 2
			and world.players[0].car.global_position.distance_to(world.players[1].car.global_position) > 10.0)
	change_scene_to_file("res://scenes/rivals.tscn")
	await _wait(0.1)
	setup = current_scene
	bar = setup._start.get_parent()
	_check("the choice is kept, and can be put back to a race", bar.get_node("Mode").text == "Mode: Derby")
	bar.get_node("Mode").get_popup().index_pressed.emit(0)
	setup.start()
	await _wait(0.1)
	_check("a race after a derby is on the track", not Main.derby and Track.name != Track.ARENA
			and not current_scene.race.is_derby)
	Main.rivals_mean = false
	Main.rivals_computers = 0
	Main.race_laps = 3
	Main.rivals_games.assign(["", ""])
	unload_current_scene()
	SavedGame.is_mean = false
	Main.mode = Main.Mode.TIME_TRIAL


func _check_controller() -> void:
	_lift("res://tests/cars/low_light.ldr")
	Main.mode = Main.Mode.TEST_DRIVE
	var world: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	world.players[0].car.place(Track.at(20.0).origin, Track.at(20.0).basis.z)
	await _wait(0.5)
	_move_stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _wait(2.0)
	_check("the right trigger accelerates", world.players[0].car.forward_speed() > 3.0)
	var heading := world.players[0].car.global_basis.z
	_move_stick(JOY_AXIS_LEFT_X, -0.6)
	await _wait(0.5)
	var part_way := world.players[0].car.steering
	_move_stick(JOY_AXIS_LEFT_X, -1.0)
	await _wait(0.5)
	_check("the stick steers left, and further if pushed further", heading.cross(world.players[0].car.global_basis.z).y > 0.0
			and part_way > 0.02 and world.players[0].car.steering > part_way * 1.2)
	_move_stick(JOY_AXIS_LEFT_X, 0.0)
	_move_stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_move_stick(JOY_AXIS_TRIGGER_LEFT, 1.0)
	var speed := world.players[0].car.forward_speed()
	await _wait(0.5)
	_check("the left trigger brakes", world.players[0].car.forward_speed() < speed - 1.0)
	_move_stick(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _push(JOY_BUTTON_START)
	_check("the menu button stops the game", paused and root.gui_get_focus_owner().name == "Resume")
	await _push(JOY_BUTTON_DPAD_DOWN)
	_check("the D-pad moves down the menu", root.gui_get_focus_owner().name == "Rebuild")
	await _push(JOY_BUTTON_A)
	_check("A presses a button", not paused and world.players[0].car.forward_speed() < 0.5)
	await _push(JOY_BUTTON_START)
	await _push(JOY_BUTTON_B)
	_check("B closes the menu", not paused)
	world.free()
	Main.mode = Main.Mode.TIME_TRIAL
	await process_frame


func _push_escape() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)
	await process_frame
	await process_frame


func _push_key(key: Key, is_down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = is_down
	Input.parse_input_event(event)


func _move_stick(axis: JoyAxis, to: float, device := 0) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = to
	Input.parse_input_event(event)


func _push(button: JoyButton) -> void:
	for is_down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = is_down
		Input.parse_input_event(event)
		await process_frame
		await process_frame


## Under Mean rules a wreck is out, and damage stays.
func _check_mean() -> void:
	if not LDrawLibrary.is_installed():
		return
	_lift("res://tests/cars/low_light.ldr")
	SavedGame.is_mean = true
	Main.mode = Main.Mode.RACE
	Main.race_laps = 1
	var world: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	var race := world.race
	var wins := SavedGame.wins.duplicate()
	_check("Mean leaves Rebuild out of the menu", world._menu.find_child("Rebuild", true, false) == null)
	await _wait(Race.SECONDS_TO_GO + 2.0)
	var rival := race.racers[1]
	_take_off(rival, "driver")
	await _wait(0.2)
	_check("a wrecked rival is out", race.outs.keys() == [rival] and race.order()[3] == rival)
	var car := world.players[0].car
	_take_off(car, "wheel", 1)
	var parts := car.data.parts.size()
	car.place(Track.at(30.0, 16.0).origin, Vector3.RIGHT)
	await _wait(Player.SECONDS_OFF_TRACK + 0.5)
	_check("losing a wheel is not the end", not race.outs.has(car) and world._results == null)
	_check("going back to the track mends nothing", Track.is_tarmac(car.global_position)
			and car.data.parts.size() == parts and car.data.wheels.size() == 3)
	_take_off(car, "driver")
	await _wait(0.2)
	_check("a wreck ends the player's race", race.outs.has(car) and world._results != null
			and race.order().slice(2) == [car, rival])
	await _wait(Main.SECONDS_TO_PODIUM + 0.2)
	_check("the camera goes on with the leader", world.players[0].camera.target == race.order()[0] and world.players[0].camera.target != car)
	_check("a wreck stays wrecked", car.is_wrecked())
	_check("a wreck is not a win", SavedGame.wins == wins)
	var seconds := 0.0
	while race.times.size() < 2 and seconds < 120.0:
		await physics_frame
		seconds += 1.0 / 60.0
	await _wait(0.2)
	_check("the others race on to a podium of two", race.times.size() == 2 and world._podium != null
			and world._podium._walkers.size() == 2)
	world.free()

	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	race = world.race
	await _wait(Race.SECONDS_TO_GO + 0.5)
	race.racers[3].linear_velocity = Vector3.ZERO
	race.racers[3].freeze = true  # The last on the grid, so nobody runs into it.
	await _wait(Race.SECONDS_STOPPED + 1.0)
	_check("a rival that cannot move is out", race.outs.keys() == [race.racers[3]]
			and not race.racers[3].is_wrecked())
	world.free()

	Main.mode = Main.Mode.TIME_TRIAL
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await _wait(0.5)
	_take_off(world.players[0].car, "driver")
	await _wait(0.2)
	_check("a wreck ends a time trial", world._results != null and world.players[0].car.driven_by == Racer.Hands.NOBODY)
	world.free()
	Main.mode = Main.Mode.TEST_DRIVE
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await _wait(0.5)
	_take_off(world.players[0].car, "driver")
	await _wait(Player.SECONDS_WRECKED + 0.5)
	_check("a test drive still rebuilds the car", not world.players[0].car.is_wrecked() and world._results == null
			and not _menu_button(world._menu, "Rebuild").disabled)
	world.free()
	SavedGame.is_mean = false
	Main.race_laps = 3
	Main.mode = Main.Mode.TIME_TRIAL
	await process_frame


## Takes some parts with a role off a car, or all of them.
func _take_off(car: Car, role: String, count := 100) -> void:
	var left: Array[CarData.Part] = []
	for part in car.data.parts:
		if part.spec.role == role and count > 0:
			count -= 1
		else:
			left.append(part)
	car.build(LdrLoader.make_car(car.data.name, left), Structure.new(left))


func _check_test_drive() -> void:
	_lift("res://tests/cars/low_light.ldr")
	Main.mode = Main.Mode.TEST_DRIVE
	var world: Main = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	var car := world.players[0].car
	for scenery in world.get_node("Circuit").get_children():
		if scenery is Bricks:
			scenery.queue_free()
	var grass := Track.at(30.0, -16.0).origin
	car.place(grass, Vector3.RIGHT)
	await _wait(Player.SECONDS_OFF_TRACK + 1.0)
	_check("a test drive leaves the car on the grass", car.global_position.distance_to(grass) < 2.0
			and not world.players[0]._warning.visible)
	var times := []
	for start: float in [-60.0, -40.0]:
		car.place(Track.at(start).origin, Track.at(start).basis.z)
		await _wait(1.0)
		Input.action_press("accelerate")
		var seconds := 0.0
		while car.forward_speed() * Main.MPH < Main.SPRINT and seconds < 20.0:
			await physics_frame
			seconds += 1.0 / 60.0
		Input.action_release("accelerate")
		times.append(seconds)
	await _wait(0.1)
	_check("a test drive times the car to 30 mph (%.1f s, %.1f s)" % [world._best_sprint, times.min()],
			times.max() < 20.0 and absf(world._best_sprint - times.min()) < 0.2)
	_check("a test drive shows the top speed (%.0f mph)" % world._top_speed, world._top_speed >= Main.SPRINT
			and "Top speed: %d mph" % world._top_speed in world.players[0].get_node("HUD/Figures").text)
	var shown := ["Time", "LapTimes", "Figures", "Lap", "Speed", "Position", "MiniMap"].filter(
			func(element: String) -> bool: return world.players[0].get_node("HUD/" + element).visible)
	await _check_garage_drive(world)
	_check("a test drive shows speed, figures and the map %s" % [shown], shown == ["Figures", "Speed", "MiniMap"])
	Main.mode = Main.Mode.TIME_TRIAL
	world.free()
	await process_frame


## Out of the garage, into its wall, then back in to park.
func _check_garage_drive(world: Main) -> void:
	var car := world.players[0].car
	if not LDrawLibrary.is_installed():
		return
	_check("no rivals lap during a test drive", world.find_children("*", "Lapper", true, false).is_empty())
	var bricks: Scenery = world.find_child("Bricks", true, false)
	var whole := bricks.get_child_count()
	world.players[0].left_at = Vector3.ZERO
	world.players[0].rebuild()
	await _wait(1.0)
	_check("a test drive starts in the garage, facing out", Track.GARAGE.has_point(Vector2(car.global_position.x,
			car.global_position.z)) and car.global_basis.z.z > 0.99)
	_check("the car can stand in the garage before it has been out", world.is_inside_tree() and not world.players[0].has_left)
	var crowd: Crowd = world.find_child("Crowd", true, false)
	await _wait(8.0)
	var in_the_way := crowd.walkers.filter(func(walker: Walker) -> bool:
			return Main.WAY_OUT.has_point(walker.position * Vector3(1, 0, 1)))
	_check("figures keep out of the way", crowd.walkers.size() == Crowd.COUNT and in_the_way.is_empty()
			and [0.0, 4.0, 12.0].all(func(z: float) -> bool: return crowd._grid.is_point_solid(Crowd._cell(Vector2(0, z)))))
	Input.action_press("accelerate")
	var seconds := 0.0
	while car.global_position.z < 30.0 and seconds < 12.0:
		await physics_frame
		seconds += 1.0 / 60.0
	Input.action_release("accelerate")
	_check("the car drives out to the pit lane in one piece (%.1f s)" % seconds, car.global_position.z >= 30.0
			and car.data == car._whole and Track.is_tarmac(car.global_position))
	_check("grass beside the drive is not the pit lane", not Track.is_tarmac(Vector3(9, 0, 20)))

	car.place(Vector3(6.2, 0, 14), Vector3.FORWARD)
	await _wait(0.2)
	car.linear_velocity = Vector3.FORWARD * 22.0
	await _wait(1.5)
	_check("the garage breaks the car, and stays up", car.data != car._whole and car.global_position.z > 7.0
			and bricks.get_child_count() == whole)

	car.keeps_damage = false
	car.repair()
	car.place(Vector3(0, 0, 20), Vector3.FORWARD)
	await _wait(0.5)
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(0.1)
	_check("passing the garage is not parking", current_scene is MainMenu)
	car.place(Vector3(0, 0, 2), Vector3.FORWARD)
	await _wait(Main.SECONDS_TO_PARK + 1.0)
	_check("stopping in the garage goes back to building", current_scene is Garage)
	world.players[0].has_left = false
	var lappers := current_scene.find_children("*", "Lapper", true, false)
	var before := lappers.map(func(lapper: Lapper) -> float: return lapper._along)
	await _wait(3.0)
	_check("three rivals lap the track outside", lappers.size() == 3 and range(3).all(
			func(i: int) -> bool: return lappers[i]._along > before[i] + 10.0))
	var camera: Camera3D = current_scene._camera
	_check("building starts behind the car, looking at the door", camera.global_position.z < -2.0
			and -camera.global_basis.z.z > 0.5)
	unload_current_scene()


## Exhausts clip on as the real ones do: the pipe by its pin, in a brick with a hole.
func _check_exhausts() -> void:
	if not LDrawLibrary.is_installed():
		return
	var build := Build.new()
	build.parts = [LdrLoader.make_part("3700", "4", Transform3D.IDENTITY)]
	var pipe: Array[CarData.Part] = [LdrLoader.make_part("40620", "71", Transform3D.IDENTITY)]
	var ways := {}
	for pointer: Vector3 in [Vector3(0, -50, 20), Vector3(60, 10, 20), Vector3(-60, 10, 20), Vector3(0, -50, -20)]:
		var spot: Variant = build.find_spot(pipe, pipe[0], pointer)
		if spot != null:
			var on := Build.moved(pipe, spot)[0]
			if Build.are_joined(build.parts[0], on) and not Build.clash(build.parts[0], on):
				ways[(Build.bounds(on).get_center() / 20.0).round()] = true
	_check("an exhaust pipe goes up or along, on either side %s" % [ways.keys()], ways.size() == 4)
	_check("an exhaust pipe needs a hole", not _finds_spot("3004", "40620"))
	build.parts.append(Build.moved(pipe, build.find_spot(pipe, pipe[0], Vector3(0, -50, 20)))[0])
	var below: Array[CarData.Part] = [LdrLoader.make_part("40620", "71", Transform3D.IDENTITY)]
	_check("a hole takes one pipe", build.find_spot(below, below[0], Vector3(0, 60, -20)) == null)
	_check("a pipe is held on", Structure.new(build.parts).pieces().size() == 1)
	_check("exhaust ports clip on top of a brick and under one", _joins("3004", "61072", Vector3(0, -8, 0))
			and _joins("61072", "3004", Vector3(0, -24, 0)))


func _check_return_to_track() -> void:
	_lift("res://tests/cars/low_light.ldr")
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	var car: Car = world.players[0].car
	var edge := Track.at(40.0, Track.HALF_WIDTH - 1.0).origin
	var grass := Track.at(30.0, 16.0).origin
	car.place(edge, Vector3.BACK)
	await _wait(0.5)
	_check("no countdown on the track", not world.players[0]._warning.visible)
	car.place(grass, Vector3.RIGHT)
	await _wait(3.5)
	_check("leaving the track starts a countdown", world.players[0]._warning.visible and world.players[0]._warning.text.ends_with("2"))
	car.place(edge, Vector3.BACK)
	await _wait(0.5)
	car.place(grass, Vector3.RIGHT)
	await _wait(3.0)
	_check("returning to the track starts the countdown again", car.global_position.distance_to(grass) < 2.0)
	await _wait(2.2)
	var middle := Track.at(40.0).origin + Vector3.UP * car.global_position.y
	_check("car goes back to the middle of the track where it left", car.global_position.distance_to(middle) < 0.5)
	_check("car goes back stopped, facing the racing direction",
			car.linear_velocity.length() < 1.0 and car.global_basis.z.dot(Track.at(40.0).basis.z) > 0.99)
	car.place(edge, Vector3.BACK)
	await _wait(0.5)
	_take_off(car, "wheel", 1)
	car.global_basis = Basis(Vector3.BACK, PI / 2.0)
	car.global_position.y = 1.5
	await _wait(4.0)
	_check("a car that tipped over is upright again, still damaged", car.global_basis.y.y > 0.9 and car.data.wheels.size() == 3)
	car.place(grass, Vector3.RIGHT)
	await _wait(5.5)
	_check("going back to the track does not repair the car", Track.is_tarmac(car.global_position)
			and car.data.wheels.size() == 3)
	car.place(edge, Vector3.BACK)
	await _wait(0.5)
	_menu_button(world._menu, "Rebuild").pressed.emit()
	await _wait(0.2)
	_check("Rebuild puts the car back in the middle", car.global_position.distance_to(middle) < 0.5)
	_check("and repairs it", car.data == car._whole)
	_take_off(car, "driver")
	await _wait(3.5)
	_check("a wreck is repaired after a countdown", car.data == car._whole)
	world.queue_free()
	await process_frame


func _check_models() -> void:
	_check("part missing from the library has no mesh", LDrawLibrary.mesh("no-such-part") == null)
	if not DirAccess.dir_exists_absolute(LDrawLibrary.ROOT):
		print("SKIP: no LDraw library, so models are not checked")
		return
	for id: String in LdrLoader.catalogue():
		# These are drivers from saved games, and there until Rivals has picked them.
		if id in DriverDesign.GUESTS:
			continue
		var spec: Dictionary = LdrLoader.catalogue()[id]
		var size := Vector3(spec.size[0], spec.size[1], spec.size[2]) * LdrLoader.METRES_PER_LDU
		var centre := Vector3(spec.centre[0], -spec.centre[1], -spec.centre[2]) * LdrLoader.METRES_PER_LDU
		var mesh := LDrawLibrary.mesh(id)
		# Studs and pins stick out of the box, so the model may be larger. 1 LDU of tolerance.
		_check("model of %s matches its catalogue box" % id, mesh != null
				and mesh.get_aabb().grow(LdrLoader.METRES_PER_LDU).encloses(AABB(centre - size / 2.0, size)))
		if mesh and spec.get("group") in ["Bricks", "Plates"]:
			var model := mesh.get_aabb().size
			_check("%s is as long and wide as its model" % id, absf(model.x - size.x) < 0.02
					and absf(model.z - size.z) < 0.02)


func _check_clipping() -> void:
	if not LDrawLibrary.is_installed():
		print("SKIP: no LDraw library, so clipping is not checked")
		return
	var files := Array(DirAccess.get_files_at("res://tests/cars/")).map(func(file: String) -> String: return "res://tests/cars/" + file)
	files.append_array(Array(DirAccess.get_files_at(Garage.STOCK_FOLDER)).map(func(file: String) -> String: return Garage.STOCK_FOLDER + file))
	for file: String in files:
		var build := Build.new()
		build.parts = LdrLoader.load_car(file).parts
		var clashes := 0
		for i in build.parts.size():
			for j in i:
				if Build.clash(build.parts[i], build.parts[j]):
					clashes += 1
		_check("%s has no overlapping parts" % file, clashes == 0)
		# Lifting a part that touches nothing takes everything else that is loose.
		var stray := LdrLoader.make_part("3001", "4", Transform3D(Basis.IDENTITY, Vector3(0, 1000, 0)))
		build.parts.append(stray)
		_check("%s is all clipped together" % file, build.lift(stray) == [stray])

	_check("2 x 4 brick clips onto studs", _joins("3001", "3001", Vector3(0, -24, 0)))
	_check("bricks do not clip half a stud off", not _joins("3001", "3001", Vector3(10, -24, 0)))
	_check("bricks do not clip through each other", not _joins("3001", "3001", Vector3(0, -16, 0)))
	_check("bricks side by side are not clipped", not _joins("3001", "3001", Vector3(80, 0, 0)))
	_check("a clipped brick may not overlap its neighbour",
			not _joins("3001", "3001", Vector3(0, -24, 0), "3003", Vector3(-20, -24, 0)))
	_check("a clipped plate may not sit on a stud it has no socket for",
			not _joins("3001", "3034", Vector3(40, -8, 0), "3003", Vector3(70, 0, 0)))
	_check("the same plate clips once the stud lines up",
			_joins("3001", "3034", Vector3(40, -8, 0), "3003", Vector3(80, 0, 0)))
	_check("1 x 1 brick clips onto a stud", _joins("3001", "3005", Vector3(10, -24, 10)))
	_check("one stud clips inside a tube", _joins("3001", "3040b", Vector3(0, 24, 0)))
	_check("2 x 8 plate has nothing to clip to on a tyre", not _finds_spot("18977", "3034"))
	_check("small tyre fits a small wheel only",
			_finds_spot("4624", "59895") and not _finds_spot("66727", "59895"))
	var one := LdrLoader.make_part("2877", "72", Transform3D.IDENTITY)
	var two := LdrLoader.make_part("2877", "72", Transform3D(Basis.IDENTITY, Vector3(0, -24, 0)))
	_check("engines clip together and add their power", _joins("2877", "2877", Vector3(0, -24, 0))
			and LdrLoader.make_car("", [one, two]).engine_power == 2.0 * one.spec.engine_power)
	_check("big and vintage engines clip onto a brick",
			_joins("3001", "50943", Vector3(0, -32, 0)) and _joins("3001", "30147", Vector3(0, -48, 10)))
	_check("jet engine clips under a plate", _joins("3020", "4229", Vector3(0, 8, 0)))
	_check("a brick clips under a wheel arch, a brick's height down", _joins("98282", "3005", Vector3(10, 24, 10))
			and not _joins("98282", "3005", Vector3(10, 8, 10)))
	_check("a wheel arch clips onto a plate without sinking in", _joins("3031", "98282", Vector3(0, -24, 0))
			and not _joins("3031", "98282", Vector3(0, -8, 0)))
	if LDrawLibrary.is_installed():
		# The top of each box of a sloped part against the top of its model there.
		var astray := []
		for id: String in ["3040b", "3039", "3037", "3298", "30363", "11477", "61678", "15068", "93606", "54200", "85984"]:
			var model := LDrawLibrary.model(id)
			for box in Build.solids(LdrLoader.make_part(id, "4", Transform3D.IDENTITY)):
				var top := INF
				for code in model.triangles:
					var corners: PackedVector3Array = model.triangles[code]
					for i in range(0, corners.size(), 3):
						var hit: Variant = Geometry3D.ray_intersects_triangle(
								Vector3(box.get_center().x + 0.3, -500.0, box.get_center().z + 0.3), Vector3(0, 1, 0),
								corners[i], corners[i + 1], corners[i + 2])
						if hit != null:
							top = minf(top, hit.y)
				if absf(top - box.position.y) > 4.0:
					astray.append("%s %.1f not %.1f" % [id, box.position.y, top])
		_check("sloped parts are stepped to follow their models %s" % [astray], astray.is_empty())
		# A curved part's underside steps up along it: each socket against the foot of the wall beside it.
		astray = []
		for id: String in ["3040b", "3039", "3037", "3298", "30363", "11477", "61678", "15068", "93606", "54200", "85984"]:
			var part := LdrLoader.make_part(id, "4", Transform3D.IDENTITY)
			var model := LDrawLibrary.model(id)
			for socket: Transform3D in Build.clips(part).takes["stud"]:
				var foot := -INF
				for code in model.triangles:
					var corners: PackedVector3Array = model.triangles[code]
					for i in range(0, corners.size(), 3):
						var hit: Variant = Geometry3D.ray_intersects_triangle(
								Vector3(part.spec.size[0] / 2.0 - 1.0, -500.0, socket.origin.z + 0.13), Vector3(0, 1, 0),
								corners[i], corners[i + 1], corners[i + 2])
						if hit != null:
							foot = maxf(foot, hit.y)
				if absf(foot - socket.origin.y) > 1.0:
					astray.append("%s %s not %.1f" % [id, socket.origin, foot])
		_check("sloped parts clip on at the height of their undersides %s" % [astray], astray.is_empty())
		var curve := LdrLoader.make_part("93606", "4", Transform3D.IDENTITY)
		_check("a sloped part is steps to build against and one box in a crash", Build.solids(curve).size() == 4
				and Build.solids(curve, false) == [Build.bounds(curve)]
				and Build.solids(LdrLoader.make_part("98282", "4", Transform3D.IDENTITY), false).size() > 1)
		_check("a brick fits under the high end of a curve", _joins("93606", "3005", Vector3(10, 8, 30))
				and not _joins("93606", "3005", Vector3(10, 24, 30)))
	_check("single axles hold a wheel", _joins("2458", "66727", Vector3(0, 10, -22))
			and _joins("21445", "4624", Vector3(0, 5, -21)))
	_check("single axle has no pin on its other side", not _joins("2458", "66727", Vector3(0, 10, 22)))
	var one_sided := Build.new()
	one_sided.parts = [LdrLoader.make_part("3034", "4", Transform3D.IDENTITY)]
	for side: float in [-1.0, 1.0]:
		var outwards := Basis(Vector3.UP, -side * PI / 2)
		for add: Array in [["2458", Vector3(side * 70, 8, 0)], ["66727", Vector3(side * 92, 18, 0)],
				["18977", Vector3(side * 98, 18, 0)]]:
			var part := LdrLoader.make_part(add[0], "4", Transform3D(outwards, add[1]))
			if one_sided.can_add([part]):
				one_sided.parts.append(part)
	_check("single axles under a plate give two driving wheels",
			one_sided.parts.size() == 7 and LdrLoader.make_car("", one_sided.parts).wheels.size() == 2)
	_check("small pin holds a small wheel only",
			_finds_spot("4600", "4624") and not _finds_spot("4600", "66727"))


func _joins(placed: String, held: String, at: Vector3, neighbour := "", neighbour_at := Vector3.ZERO) -> bool:
	var build := Build.new()
	build.parts = [LdrLoader.make_part(placed, "4", Transform3D.IDENTITY)]
	if neighbour:
		build.parts.append(LdrLoader.make_part(neighbour, "4", Transform3D(Basis.IDENTITY, neighbour_at)))
	return build.can_add([LdrLoader.make_part(held, "4", Transform3D(Basis.IDENTITY, at))])


func _finds_spot(placed: String, held: String) -> bool:
	var build := Build.new()
	build.parts = [LdrLoader.make_part(placed, "4", Transform3D.IDENTITY)]
	var part := LdrLoader.make_part(held, "4", Transform3D.IDENTITY)
	return build.find_spot([part], part, Vector3.ZERO) != null


## Builds a car from nothing with pointer and key events, races it and comes back.
func _check_garage() -> void:
	if not LDrawLibrary.is_installed():
		return
	var path := Garage.cars_folder() + "check car.ldr"
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(SavedGame.folder + Garage.LIFT)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.1)
	var garage: Garage = current_scene
	_check("garage starts from nothing", garage.build.parts.is_empty())
	var menus := garage.find_children("*", "MenuButton", true, false).filter(
			func(menu: MenuButton) -> bool: return menu.text.begins_with("Track"))
	var popup: PopupMenu = menus[0].get_popup()
	_check("garage lists every circuit", popup.item_count == Track.names().size() and popup.item_count == 5)
	popup.index_pressed.emit(3)
	var swatches := garage.find_children("*", "Button", true, false).filter(
			func(button: Button) -> bool: return button.name in Garage.SWATCHES)
	var picked := func() -> Array:
		return swatches.filter(func(swatch: Button) -> bool: return swatch.button_pressed).map(
				func(swatch: Button) -> String: return swatch.name)
	var at_first: Array = picked.call()
	swatches[3].button_pressed = true
	swatches[3].pressed.emit()
	_check("the colour picker shows which colour is picked", at_first == [Garage.SWATCHES[0]]
			and picked.call() == [Garage.SWATCHES[3]] and garage._colour == Garage.SWATCHES[3])
	garage.take("3001")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = swatches[2].get_global_rect().get_center()
	garage._input(press)
	swatches[2].pressed.emit()
	_check("picking a colour with a part in hand recolours it", garage.held.size() == 1
			and garage.held[0].colour_code == Garage.SWATCHES[2])
	press.position = garage._tray.get_global_rect().end - Vector2(4, 4)
	garage._input(press)
	_check("and a click elsewhere on the tray still puts it back", garage.held.is_empty())
	swatches[0].button_pressed = true
	swatches[0].pressed.emit()
	_check("choosing a circuit changes the track", Track.chosen == Track.names()[3]
			and menus[0].text == "Track: " + Track.names()[3])
	popup.index_pressed.emit(0)
	var rivals: PopupMenu = garage.find_children("*", "MenuButton", true, false).filter(
			func(menu: MenuButton) -> bool: return menu.text.begins_with("Rivals"))[0].get_popup()
	rivals.index_pressed.emit(1)
	_check("garage sets how many rivals race", Racer.count == 2 and rivals.item_count == Racer.GRID.size())
	rivals.index_pressed.emit(2)
	var icon := func(does: String) -> Button:
		return garage.find_children("*", "Button", true, false).filter(
				func(button: Button) -> bool: return button.tooltip_text == does)[0]
	var named := func(text: String, in_panel: bool) -> Button:
		return garage.find_children("*", "Button", true, false).filter(func(button: Button) -> bool:
			return button.text == text and garage._race_panel.is_ancestor_of(button) == in_panel)[0]
	_check("the strip has pictures for the menu, New, Save and Load", ["Main menu", "New", "Save", "Load"].all(
			func(does: String) -> bool: return icon.call(does).icon != null and not garage._tray.is_ancestor_of(icon.call(does))))
	_check("the foot of the panel has Undo, Centre of mass and Help", ["Undo", "Centre of mass", "Help"].all(
			func(does: String) -> bool: return icon.call(does).icon != null and garage._tray.is_ancestor_of(icon.call(does))))
	icon.call("Load").pressed.emit()
	_check("Load shows the cars", garage._load_panel.visible)
	garage._load_panel.hide()
	_check("the race's choices are out of sight until Race is pressed", not garage._race_panel.visible)
	named.call("Race", false).pressed.emit()
	await process_frame
	_check("Race opens them", garage._race_panel.visible and menus[0].is_visible_in_tree())
	named.call("Time trial", true).pressed.emit()
	_check("a time trial has a track but no rivals or laps", Garage.race_mode == Main.Mode.TIME_TRIAL
			and menus[0].visible and not rivals.get_parent().visible)
	named.call("Race", true).pressed.emit()
	_check("a race has all three", Garage.race_mode == Main.Mode.RACE and rivals.get_parent().visible)
	named.call("Start", true).pressed.emit()
	await process_frame
	_check("Start closes them and tries to race", not garage._race_panel.visible and garage._message.text == "No parts")
	_check("garage has a button to change the driver's appearance", garage.find_children("*", "Button", true, false).any(
			func(button: Button) -> bool: return button.text == "Change appearance"))
	for kind: String in ["pin", "mount", "fits"]:
		var sizes := LdrLoader.catalogue().values().filter(
				func(spec: Dictionary) -> bool: return spec.has(kind) and spec.group == "Wheels" and spec.get("mount") != "technic_axle"
				).map(func(spec: Dictionary) -> float: return spec.size[0])
		var sorted := sizes.duplicate()
		sorted.sort()
		_check("tray lists parts with '%s' from small to large" % kind, sizes == sorted and sizes.size() > 1)

	var clicks: Array[String] = []
	_listen(garage, clicks)
	for id: String in ["3001", "4079", "40687"]:
		garage.take(id)
		garage._aim()
		var sunk := Build.moved(garage.held, garage._spot)
		_check("first part %s stands on the lift, which stays put" % id, garage.get_node("Lift").position.y == 0.0
				and is_zero_approx(Garage._underside(sunk)))
		_check("first part %s is see-through until it is clicked into place" % id,
				garage.get_node("Held").get_child(0).transparency > 0.0)
	garage._drop()
	garage.take("3034")
	_press("turn_part_left")
	await _click(garage, Vector3.ZERO)
	_check_camera(garage)
	garage._pitch = -0.5
	garage.take("40687")
	garage._pointer = _on_screen(garage, Vector3(0, 8, 0))
	garage._aim()
	_check("the lift makes room for a part held under the car", garage._spot != null
			and garage.get_node("Lift").position.y < -0.05)
	garage._drop()
	_check("and comes back up when it is let go", garage.get_node("Lift").position.y == 0.0)
	for z: float in [-60.0, 60.0]:
		garage.take("40687")
		await _click(garage, Vector3(0, 8, z))
	garage._pitch = 0.3
	for side: float in [-1.0, 1.0]:
		garage._yaw = side * 1.2
		for z: float in [-60.0, 60.0]:
			garage.take("66727")
			await _click(garage, Vector3(side * 40, 12, z))
			garage.take("18977")
			await _click(garage, Vector3(side * 60, 18, z))
	garage._pitch = 0.8
	garage.take("2877")
	await _click(garage, Vector3(0, 0, 50))
	_check("car built by pointer has 12 parts", garage.build.parts.size() == 12)
	_check("nothing is left in hand", garage.held.is_empty())
	_check("each part clicks on (%d)" % clicks.size(), clicks.size() == 12 and clicks.count("attach") == 12)

	var view := garage._camera.global_transform
	await _click(garage, Vector3(0, -24, 50))
	_check("clicking a part picks it up", garage.held.size() == 1 and garage.build.parts.size() == 11)
	_check("and it clicks off", clicks.back() == "detach")
	_press("bin_part")
	_check("binned part is gone", garage.held.is_empty() and garage.build.parts.size() == 11)
	_press("undo")
	_check("undo brings it back", garage.build.parts.size() == 12)

	var on_engine := _on_screen(garage, Vector3(0, -24, 50))
	var on_tray := garage._tray.get_global_rect().get_center()
	await _drag(on_engine, on_tray)
	_check("dragging a part to the tray bins it", garage.held.is_empty() and garage.build.parts.size() == 11)
	await _drag(await _tray_button(garage, "Small\n16 kW"), _on_screen(garage, Vector3(0, -8, 50)))
	_check("dragging a part from the tray clips it on",
			garage.held.is_empty() and garage.build.parts.size() == 12)
	_check("handling parts leaves the camera alone", garage._camera.global_transform.is_equal_approx(view))

	var lift: Node3D = garage.get_node("Lift")
	_check("the lift holds the car off the floor", is_equal_approx(lift.position.y,
			-Garage._underside(garage.build.parts) * LdrLoader.METRES_PER_LDU)
			and lift.position.y > garage.get_node("Building").position.y)
	garage._name_box.text = "check car"
	garage._race(Main.Mode.TIME_TRIAL)
	await process_frame
	_check("a car without a seat cannot race", current_scene == garage and garage._message.text == "No seat")
	var width := garage._tray.size.x
	for at: Vector3 in [Vector3(0, 0, -70), Vector3(0, 0, 10)]:
		await _drag(await _tray_button(garage, "Seat"), _on_screen(garage, at))
	_check("two seats clip on", garage.build.parts.size() == 14)
	var seats := garage.build.parts.slice(12)
	_check("Race puts the driver in the first free seat", garage._seat_driver()
			and _driver_places(garage) == [seats[0].placement])
	garage._seat_driver()
	_check("a driver already in the car stays put", garage.build.parts.size() == 15)
	await _drag(await _tray_button(garage, "Check"), _on_screen(garage, seats[1].placement * Vector3(0, -36, 22)))
	_check("the panel is the same width for the driver", garage._tray.size.x == width)
	_check("dragging the driver to another seat moves them", _driver_places(garage) == [seats[1].placement])
	garage._race(Main.Mode.TIME_TRIAL)
	await _wait(1.0)
	var car: Car = current_scene.players[0].car
	_check("race loads the garage's car", car.data.parts.size() == 15 and car.data.wheels.size() == 4
			and car.data.warnings.is_empty())
	Input.action_press("accelerate")
	await _wait(2.0)
	_check("built car drives", car.forward_speed() > 3.0)
	Input.action_release("accelerate")
	car.linear_velocity = Vector3.ZERO
	await _check_chase_camera(current_scene)
	_press("menu")
	_check("Esc stops the game", paused and current_scene._menu.visible)
	_press("menu")
	_check("Esc again goes on", not paused and not current_scene._menu.visible)
	_press("menu")
	_menu_button(current_scene._menu, "Garage").pressed.emit()
	await _wait(0.1)
	_check("garage reopens the same car", current_scene is Garage and current_scene.build.parts.size() == 15
			and _driver_places(current_scene) == [seats[1].placement])
	_check("it has the name it left with, and is still to be saved",
			current_scene._name_box.text == "check car" and current_scene.is_changed)
	_check("racing a car does not save it", DirAccess.get_files_at(Garage.cars_folder()).is_empty())
	var marked: String = current_scene._unsaved.text
	_check("Save saves it", current_scene.save() and FileAccess.file_exists(path) and not current_scene.is_changed)
	_check("a car changed since it was saved says so", marked == "Unsaved" and current_scene._unsaved.text.is_empty())
	current_scene._name_box.text = "never saved"
	current_scene.keep()
	_check("the race runs the car on the lift under the name in the box",
			Garage.kept().name == "never saved" and Garage.kept().parts.size() == 15
			and not FileAccess.file_exists(Garage.cars_folder() + "never saved.ldr"))
	current_scene._name_box.text = "check car"
	_check("a saved car carries its driver's model",
			FileAccess.get_file_as_string(path).contains("0 FILE " + DriverDesign.player))
	current_scene.open("res://tests/cars/low_light.ldr")
	_check("the player takes over an opened car",
			current_scene.build.parts.back().id == DriverDesign.player and _driver_places(current_scene).size() == 1)
	_check_seat_under_pointer(current_scene)
	await _check_seated_driver(current_scene)
	await _check_car_list(current_scene)
	var tower: Array[CarData.Part] = []
	for storey in 50:
		tower.append(LdrLoader.make_part("3003", "4", Transform3D(Basis.IDENTITY, Vector3(0, -24 * storey, 0))))
	current_scene._set_parts(tower)
	_check("a tower taller than the garage keeps the camera inside",
			current_scene._camera.global_position.y < 4.5)
	current_scene._start_new()
	current_scene.build.parts.append(LdrLoader.make_part("3001", "4", Transform3D.IDENTITY))
	current_scene._name_box.text = "check car"
	_check("saving will not replace another car", not current_scene.save())
	current_scene._start_new()
	DirAccess.remove_absolute(path)

	unload_current_scene()
	await process_frame


func _check_car_list(garage: Garage) -> void:
	var views: TabContainer = garage._views
	await _check_on_studs(garage._tray)
	_check("the panel's tabs are Parts and Driver", range(views.get_tab_count()).map(
			func(i: int) -> String: return views.get_tab_title(i)) == ["Parts", "Driver"])
	garage.open("res://tests/cars/low_light.ldr")
	for car_name: String in ["list one", "list two"]:
		garage._name_box.text = car_name
		garage.save()
	var one := Garage.cars_folder() + "list one.ldr"
	var two := Garage.cars_folder() + "list two.ldr"
	var load_button: Button = garage.find_children("*", "Button", true, false).filter(
			func(button: Button) -> bool: return button.tooltip_text == "Load")[0]
	load_button.pressed.emit()
	await process_frame
	await process_frame
	var list := garage._cars
	var headings := list._rows.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	_check("the cars are the saved ones, then the stock ones %s" % [headings], headings == ["SAVED", "STOCK"])
	var usable := func() -> Array:
		return list._buttons.values().map(func(button: Button) -> bool: return not button.disabled)
	var picture := Vector2(0, -20)
	var caption := Vector2(0, 55)
	_check("nothing can be done until a car is picked", usable.call() == [false, false, false])
	await _click_at(_card(list, "Go kart") + caption)
	_check("a ready-made car can be loaded, but not renamed or deleted", usable.call() == [true, false, false]
			and list.find_children("*", "LineEdit", true, false).is_empty())
	await _click_at(_card(list, "list one") + picture)
	_check("a saved car can be loaded, renamed and deleted", usable.call() == [true, true, true])

	var laps := ConfigFile.new()
	laps.set_value("Top Tier", "list one", 50.0)
	laps.save(SavedGame.folder + SavedGame.BEST_LAPS)
	await _click_at(_card(list, "list one") + caption)
	_type("renamed")
	await process_frame
	await process_frame
	laps = ConfigFile.new()
	laps.load(SavedGame.folder + SavedGame.BEST_LAPS)
	_check("clicking a car's name renames it", not FileAccess.file_exists(one)
			and FileAccess.file_exists(Garage.cars_folder() + "renamed.ldr") and _card(list, "renamed") != Vector2.ZERO)
	_check("its best laps go with it", laps.get_value("Top Tier", "renamed", 0.0) == 50.0
			and not laps.has_section_key("Top Tier", "list one"))
	one = Garage.cars_folder() + "renamed.ldr"
	garage.rename_car(one, "list two")
	_check("a car cannot take another's name", FileAccess.file_exists(one) and garage._message.text.begins_with("Name in use"))
	garage.rename_car(two, "list three")
	two = Garage.cars_folder() + "list three.ldr"
	_check("renaming the car in the garage keeps it open", garage.car_path == two and garage._name_box.text == "list three")

	list.refresh()
	await process_frame
	garage.build.parts.pop_back()
	garage.is_changed = true
	var parts := garage.build.parts.size()
	await _click_at(_card(list, "Go kart") + picture)
	await _click_at(_card(list, "Go kart") + picture, true)
	var dialog := _dialog(list)
	_check("double-clicking a car asks before it replaces the one in the garage",
			dialog != null and garage.build.parts.size() == parts)
	_push_escape()
	await process_frame
	_check("Esc closes the question, not opens the menu", not paused and _dialog(list) == null)
	list._buttons["Load"].pressed.emit()
	_dialog(list).get_cancel_button().pressed.emit()
	await process_frame
	_check("Cancel leaves the garage as it was", garage.build.parts.size() == parts and _dialog(list) == null)
	list._buttons["Load"].pressed.emit()
	_dialog(list).get_ok_button().pressed.emit()
	await process_frame
	_check("Load replaces it with a ready-made car under its own name", garage.build.parts.size() == 25
			and garage.car_path.is_empty() and garage._name_box.text == "Go kart" and not garage.is_changed)
	_check("and puts the cars away", not garage._load_panel.visible)
	load_button.pressed.emit()
	await process_frame
	var saved_cars := DirAccess.get_files_at(Garage.cars_folder())
	garage.keep()
	_check("leaving with a ready-made car saves nothing", DirAccess.get_files_at(Garage.cars_folder()) == saved_cars)
	garage.ask_for_new()
	_check("New does not ask about a car that has not changed", _dialog(garage) == null
			and garage.build.parts.is_empty())
	garage.open("res://cars/Go kart.ldr")
	_check("Save keeps a ready-made car", garage.save()
			and FileAccess.file_exists(Garage.cars_folder() + "Go kart.ldr"))
	garage.open("res://cars/Go kart.ldr")
	_check("a ready-made car gets a number when its name is taken", garage._name_box.text == "Go kart 1")
	DirAccess.remove_absolute(Garage.cars_folder() + "Go kart.ldr")
	garage._remember()
	garage.ask_for_new()
	_check("New asks before losing changes", garage.is_changed and _dialog(garage) != null
			and garage.build.parts.size() == 25)
	_dialog(garage).get_ok_button().pressed.emit()
	await process_frame
	_check("and then clears the lift", garage.build.parts.is_empty() and not garage.is_changed)
	load_button.pressed.emit()
	await process_frame
	await process_frame
	await _click_at(_card(list, "renamed") + picture, true)
	_check("an empty garage loads without asking", _dialog(list) == null and garage.car_path == one)
	load_button.pressed.emit()
	await process_frame
	await _click_at(_card(list, "renamed") + picture)

	list._buttons["Delete"].pressed.emit()
	_check("Delete asks first", FileAccess.file_exists(one))
	_dialog(list).get_ok_button().pressed.emit()
	await process_frame
	_check("a deleted car goes, from the garage too", not FileAccess.file_exists(one)
			and garage.build.parts.is_empty() and garage.save() and not FileAccess.file_exists(one)
			and usable.call() == [false, false, false])
	DirAccess.remove_absolute(two)
	views.current_tab = 0


## The middle of a car's picture in the list.
## Every tile in a panel covers whole studs of its plate, whichever tab is open.
func _check_on_studs(panel: Control) -> void:
	var tiles := 0
	var astray: Array[String] = []
	for tabs: TabContainer in panel.find_children("*", "TabContainer", true, false):
		var was := tabs.current_tab
		for i in tabs.get_tab_count():
			tabs.current_tab = i
			await process_frame
			await process_frame
			for plate in panel.find_children("*", "VBoxContainer", true, false):
				if plate is not Plate or not plate.is_visible_in_tree():
					continue
				for tile: Control in (plate.find_children("*", "Button", true, false)
						+ plate.find_children("*", "Label", true, false)):
					tiles += 1
					for where: Vector2 in [tile.global_position - plate.global_position,
							tile.size + Vector2.ONE * Plate.GAP]:
						if not (where / Plate.SQUARE).is_equal_approx((where / Plate.SQUARE).round()):
							astray.append(tile.text)
		tabs.current_tab = was
		await process_frame
	_check("every tile sits on the studs (%d) %s" % [tiles, astray], tiles > 60 and astray.is_empty())


func _card(list: CarList, car_name: String) -> Vector2:
	for card: Button in list._rows.find_children("*", "Button", true, false):
		if card.text == car_name:
			return card.get_global_rect().get_center() + Vector2(list.get_window().position)
	return Vector2.ZERO


func _dialog(list: Node) -> ConfirmationDialog:
	for child in list.get_children():
		if child is ConfirmationDialog and not child.is_queued_for_deletion():
			return child
	return null


func _click_at(at: Vector2, is_double := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = root.get_final_transform() * at
		event.pressed = pressed
		event.double_click = is_double and pressed
		root.push_input(event)
		await process_frame


## Types over what is selected, then presses Enter.
func _type(text: String) -> void:
	for letter in text:
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		root.push_input(event)
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter)


## From behind, the studs past the seat are nearer to where this points.
func _check_seat_under_pointer(garage: Garage) -> void:
	garage._set_parts([LdrLoader.make_part("3034", "4", Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO)),
			LdrLoader.make_part("4079", "71", Transform3D(Basis.IDENTITY, Vector3(0, -8, 0)))])
	garage.take(DriverDesign.player)
	garage._yaw = 2.6
	garage._pitch = 0.3
	garage._place_camera()
	garage._pointer = _on_screen(garage, Vector3(0, -8, 0))
	garage._aim()
	garage.click()
	_check("pointing at a seat sits the driver in it",
			_driver_places(garage) == [garage.build.parts[1].placement])


func _check_seated_driver(garage: Garage) -> void:
	garage.open("res://tests/cars/low_light.ldr")
	var driver := garage._driver
	_check("the driver in an open car has room for every move", driver.moves.size() == SeatedDriver.Move.size())
	var seated := LDrawLibrary.mesh(DriverDesign.player).get_aabb()
	driver._pose(SeatedDriver.Move.LOOK, 0.0)
	var hand: Vector3 = driver._waist.transform * driver._joints["Right arm"].position
	_check("the driver is jointed where they sit", seated.grow(0.01).has_point(hand))

	garage.take("3001")
	garage._pointer = _on_screen(garage, Vector3(-200, -40, 0))
	garage._aim()
	await _wait(0.5)
	var right := driver._joints["Head"].rotation.y
	garage._pointer = _on_screen(garage, Vector3(200, -40, 0))
	garage._aim()
	await _wait(0.5)
	_check("the driver watches the part in hand", absf(right - driver._joints["Head"].rotation.y) > 1.0)
	garage._drop()
	_check("the driver stops watching when it is put down", driver.watching == null)

	var parts := garage.build.parts.duplicate()
	parts.append(LdrLoader.make_part("3001", "4", Transform3D(Basis.IDENTITY, Vector3(0, -90, -40))))
	garage._set_parts(parts)
	_check("a brick in front of the driver rules out leaning and waving",
			garage._driver.moves == [SeatedDriver.Move.LOOK, SeatedDriver.Move.POKE])
	parts[-1] = LdrLoader.make_part("3001", "4", Transform3D(Basis.IDENTITY, Vector3(0, -76, -30)))
	garage._set_parts(parts)
	_check("a driver with a brick in hand only looks about", garage._driver.moves == [SeatedDriver.Move.LOOK])


func _driver_places(garage: Garage) -> Array:
	return garage.build.parts.filter(func(part: CarData.Part) -> bool: return part.spec.role == "driver"
			).map(func(part: CarData.Part) -> Transform3D: return part.placement)


func _check_chase_camera(world: Node3D) -> void:
	var camera: ChaseCamera = world.players[0].camera
	await _wait(6.0)
	var behind: Vector3 = camera.global_position - world.players[0].car.global_position
	_check("camera starts behind the car", behind.dot(world.players[0].car.global_basis.z) < -5.0 and behind.y > 2.0)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(PI / Garage.ORBIT_PER_PIXEL, 0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 0.5
	root.push_input(pinch, true)
	var swipe := InputEventPanGesture.new()
	swipe.delta = Vector2(0, -20)
	root.push_input(swipe, true)
	await _wait(3.0)
	var ahead: Vector3 = camera.global_position - world.players[0].car.global_position
	_check("dragging looks at the car from the front", ahead.dot(world.players[0].car.global_basis.z) > 5.0)
	_check("pinching zooms while racing", ahead.length() > behind.length() * 1.7)
	_check("scrolling raises the view while racing", ahead.y > behind.y * 2.0)
	var was := Main.mode
	Main.mode = Main.Mode.RIVALS
	await _press("reset_camera")
	await _wait(3.0)
	var still: Vector3 = camera.global_position - world.players[0].car.global_position
	_check("C leaves the view alone in Rivals", still.dot(world.players[0].car.global_basis.z) > 5.0)
	Main.mode = was
	await _press("reset_camera")
	await _wait(3.0)
	var back: Vector3 = camera.global_position - world.players[0].car.global_position
	_check("C puts the view back behind the car (%.1f and %.1f m away)" % [back.length(), behind.length()],
			back.dot(world.players[0].car.global_basis.z) < -5.0 and absf(back.length() - behind.length()) < 0.3
			and absf(back.y - behind.y) < 0.3)


func _check_camera(garage: Garage) -> void:
	var yaw := garage._yaw
	var pitch := garage._pitch
	var height := garage._centre.y
	var distance := garage._distance
	var swipe := InputEventPanGesture.new()
	swipe.position = Vector2(100, 400)
	swipe.delta = Vector2(3, -2)
	root.push_input(swipe)
	_check("scrolling only moves the camera up", garage._centre.y > height and garage._yaw == yaw
			and garage._pitch == pitch and garage._distance == distance)
	height = garage._centre.y
	swipe.shift_pressed = true
	root.push_input(swipe)
	_check("shift-scrolling only zooms", garage._distance != distance and garage._centre.y == height)

	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = Vector2(100, 400)
	press.pressed = true
	root.push_input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(150, 400)
	drag.relative = Vector2(50, 0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag)
	_check("dragging empty space turns the camera", garage._yaw != yaw and garage._centre.y == height)
	press.pressed = false
	root.push_input(press)
	garage._yaw = yaw

	var strays := 0
	for rise: float in [-100.0, 100.0]:
		garage._rise(rise)
		for step in 360:
			garage._yaw = step * TAU / 36.0
			garage._pitch = lerpf(-1.2, 1.4, step / 360.0)
			garage._zoom(100.0)
			var at := garage._camera.global_position - Vector3(0, garage.get_node("Building").position.y, 0)
			var in_room := absf(at.x) < 6.71 and absf(at.z) < 6.71 and at.y > 0.29 and at.y < 6.21
			var at_door := at * 8.75 / at.z
			if not in_room and (at.z < 0.0 or absf(at_door.x) > 3.45 or at.y < 0.29):
				strays += 1
	_check("the camera stays inside the garage", strays == 0)
	_check("zooming out reaches across the garage", garage._distance > 6.0)
	garage._centre.y = height
	garage._yaw = 0.0
	garage._pitch = 0.1
	garage._zoom(0.01)
	garage._zoom(100.0)
	_check("the camera goes out through the door", garage._camera.global_position.z > 12.0)
	var steps: Array[float] = []
	for turn in 100:
		var before := garage._camera.global_position
		garage._orbit(Vector2(-0.02, 0.0))
		steps.append(garage._camera.global_position.distance_to(before))
	_check("the door frame stops it turning", garage._camera.global_position.z > 12.0
			and steps.max() < 0.5 and steps.back() == 0.0)
	garage._orbit(Vector2(0.0, 0.5))
	_check("the top of the door stops it rising", garage._pitch < 0.4 and garage._camera.global_position.z > 12.0)
	garage._zoom(0.4)
	garage._orbit(Vector2(-1.0, 0.0))
	_check("zooming in brings it back inside", garage._yaw > 1.0 and garage._camera.global_position.z < 6.71)
	var pull := InputEventMouseMotion.new()
	pull.button_mask = MOUSE_BUTTON_MASK_LEFT
	pull.relative = Vector2(40, 0)
	garage._left_turns = true
	var yaw_before := garage._yaw
	garage._pressed_at = garage._tray.get_global_rect().get_center()
	garage._unhandled_input(pull)
	_check("a drag that starts on the parts panel does not turn the camera", garage._yaw == yaw_before)
	garage._pressed_at = Vector2(200, 400)
	garage._unhandled_input(pull)
	_check("one that starts on empty floor does", garage._yaw != yaw_before)
	pull.relative = Vector2(-40, 0)
	garage._unhandled_input(pull)
	garage._left_turns = false
	garage._yaw = yaw
	garage._pitch = pitch
	garage._centre.y = height
	garage._distance = distance


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


func _on_screen(garage: Garage, at: Vector3) -> Vector2:
	return garage._camera.unproject_position(LdrLoader.TO_GODOT * at)


## Opens the tab a part is in and finds its button.
func _tray_button(garage: Garage, label: String) -> Vector2:
	for button: Button in garage._tray.find_children("*", "Button", true, false):
		if button.text == label:
			for tabs: TabContainer in garage._tray.find_children("*", "TabContainer", true, false):
				for i in tabs.get_tab_count():
					if tabs.get_tab_control(i).is_ancestor_of(button):
						tabs.current_tab = i
			await process_frame
			await process_frame
			return button.get_global_rect().get_center()
	return Vector2.ZERO


## Clicks on a point given in LDU.
func _click(garage: Garage, at: Vector3) -> void:
	garage._place_camera()
	var where := _on_screen(garage, at)
	await _drag(where, where)


func _drag(from: Vector2, to: Vector2) -> void:
	for step: Array in [[from, true], [to, false]]:
		var move := InputEventMouseMotion.new()
		move.position = root.get_final_transform() * step[0]
		root.push_input(move)
		await process_frame
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = root.get_final_transform() * step[0]
		button.pressed = step[1]
		root.push_input(button)
		await process_frame


func _check_balance() -> void:
	if not LDrawLibrary.is_installed():
		return
	_lift("res://tests/cars/tall_heavy.ldr")
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.1)
	var garage: Garage = current_scene
	_check("the centre of mass is not marked unasked", not garage._balance.visible
			and not garage._tip.visible)
	var buttons := garage.find_children("*", "Button", true, false).filter(
			func(button: Button) -> bool: return button.tooltip_text == "Centre of mass")
	buttons[0].pressed.emit()
	var car := LdrLoader.make_car("", garage.build.parts)
	_check("the mark is at the car's centre of mass", garage._balance.visible
			and garage._balance.global_position.is_equal_approx(car.centre_of_gravity)
			and car.centre_of_gravity.y > 0.1)
	var leans := func() -> Vector3: return garage._tip.basis.y.normalized()
	var load := func(z: float) -> void:
		for y in 3:
			garage.build.parts.append(LdrLoader.make_part("3001", "4", Transform3D(Basis.IDENTITY, Vector3(0, -200 - y * 24, z))))
		garage._show_placed()
	var count := garage.build.parts.size()
	load.call(400.0)
	_check("an arrow points back when the weight is at the back %s" % leans.call(), garage._tip.visible
			and leans.call().dot(Vector3.FORWARD) > 0.95
			and garage._tip.position.distance_to(garage._balance.position) < Garage.BALANCE_RADIUS + 0.01)
	var tip: Node3D = garage._tip.get_child(1)
	var short := tip.position.y
	load.call(600.0)
	_check("and is longer the further back it is", tip.position.y > short * 1.1 and tip.scale == Vector3.ONE)
	garage.build.parts.resize(count)
	load.call(-400.0)
	_check("and points forward when the weight is at the front", leans.call().dot(Vector3.BACK) > 0.95)
	garage.build.parts.resize(count)
	garage._show_placed()
	var before := garage._balance.position
	var heavy := garage.build.parts.filter(
			func(part: CarData.Part) -> bool: return part.centre.y > before.y)
	garage.build.parts.erase(heavy[0])
	garage._show_placed()
	_check("the mark moves down when a high part goes", garage._balance.position.y < before.y)
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.1)
	garage = current_scene
	_check("the mark stays on in the next car", garage._balance.visible)
	Garage.marks_balance = false


func _check_loose_parts() -> void:
	if not LDrawLibrary.is_installed():
		return
	var path := Garage.cars_folder() + "loose.ldr"
	DirAccess.copy_absolute("res://cars/Go kart.ldr", path)
	_lift(path)
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.1)
	var garage: Garage = current_scene
	var whole := garage.build.parts.size()
	var mass := LdrLoader.make_car("", garage.build.parts).mass
	var engine: CarData.Part = garage.build.parts.filter(
			func(part: CarData.Part) -> bool: return part.spec.role == "engine")[0]
	var floor_spot := Vector3(240, garage._floor(), 160)
	await _click(garage, Build.bounds(engine).get_center() + Vector3.UP * 4)
	var taken := garage.held.size()
	await _click(garage, floor_spot)
	_check("a part in hand is put down on the floor", taken > 0 and garage.held.is_empty()
			and Garage.loose.size() == 1 and garage.build.parts.size() == whole - taken)
	var lying := garage._raised(0)
	var lowest := -INF
	for part in lying:
		lowest = maxf(lowest, Build.bounds(part).end.y)
	_check("it lies on the floor, see-through (%.0f LDU off)" % absf(lowest - garage._floor()),
			is_equal_approx(lowest, garage._floor())
			and garage._loose_view.get_child_count() == taken
			and garage._loose_view.get_child(0).transparency > 0.0)
	_check("parts on the floor add no weight", LdrLoader.make_car("", garage.build.parts).mass < mass)
	garage.undo()
	garage.undo()
	_check("undoing puts it back on the car", Garage.loose.is_empty() and garage.build.parts.size() == whole)
	await _click(garage, Build.bounds(engine).get_center() + Vector3.UP * 4)
	await _click(garage, floor_spot)
	_check("the car is saved without them", garage.save()
			and LdrLoader.load_car(path).parts.size() == whole - taken)
	garage.keep()
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.1)
	garage = current_scene
	_check("they are still there when the garage is next opened", Garage.loose.size() == 1
			and garage._loose_view.get_child_count() == taken)
	await _click(garage, Build.bounds(garage._raised(0)[0]).get_center())
	_check("a part on the floor is picked up again", garage.held.size() == taken and Garage.loose.is_empty())
	garage.undo()
	garage._place_camera()
	var over := _on_screen(garage, Build.bounds(garage._raised(0)[0]).get_center())
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = root.get_final_transform() * over
	press.pressed = true
	press.shift_pressed = true
	root.push_input(press)
	await process_frame
	_check("shift-click copies a part and leaves it where it was", garage.held.size() == taken
			and Garage.loose.size() == 1 and garage.build.parts.size() == whole - taken)
	garage._drop()
	var on_car := garage.build.parts.size()
	var seat: CarData.Part = garage.build.parts.filter(
			func(part: CarData.Part) -> bool: return part.spec.role == "seat")[0]
	garage._pointer = _on_screen(garage, Build.bounds(seat).get_center())
	garage.copy()
	_check("copying a part on the car leaves the car whole (%d in hand, %d and %d)" % [garage.held.size(), on_car, garage.build.parts.size()], not garage.held.is_empty()
			and garage.build.parts.size() == on_car)
	garage._drop()
	var driver: CarData.Part = garage.build.parts.filter(
			func(part: CarData.Part) -> bool: return part.spec.role == "driver")[0]
	garage._pointer = _on_screen(garage, Build.bounds(driver).get_center())
	garage.copy()
	_check("the driver is not copied", not garage.held.any(
			func(part: CarData.Part) -> bool: return part.spec.role == "driver"))
	garage.open("res://cars/Formula 3.ldr")
	_check("another car starts with a clear floor", Garage.loose.is_empty())
	var help: Control = garage._help_box
	_check("help is closed in a game that has seen it", SavedGame.seen_help and not help.visible)
	await _press("help")
	var opened := help.visible
	await _press("help")
	_check("H opens and closes help", opened and not help.visible)
	SavedGame.seen_help = false
	change_scene_to_file("res://scenes/garage.tscn")
	await _wait(0.1)
	garage = current_scene
	help = garage._help_box
	var kept := ConfigFile.new()
	kept.load(SavedGame.folder + SavedGame.FILE)
	_check("help opens the first time a game's garage does, and the game remembers", help.visible
			and garage._help.button_pressed and kept.get_value("game", "seen_help", false))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(SavedGame.folder + Garage.LIFT)


func _check_hard_landing() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_ground())
	var car := Car.new(LdrLoader.load_car(Garage.STOCK_FOLDER + "Racing truck.ldr"))
	holder.add_child(car)
	car.place(Vector3.ZERO, Vector3.BACK)
	await _wait(1.0)
	var rest := car.global_position.y
	car.global_position.y += 2.0
	var has_landed := false
	var rebound := 0.0
	for i in 240:
		await physics_frame
		has_landed = has_landed or car.global_position.y < rest + 0.02
		if has_landed:
			rebound = maxf(rebound, car.global_position.y - rest)
	_check("a car dropped 2 m lands without being thrown back up (%.2f m)" % rebound, has_landed and rebound < 0.4)
	holder.queue_free()


func _check_three_wheels() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_ground())
	for file in DirAccess.get_files_at(Garage.STOCK_FOLDER):
		var car := Car.new(LdrLoader.load_car(Garage.STOCK_FOLDER + file))
		holder.add_child(car)
		car.place(Vector3.ZERO, Vector3.BACK)
		await _wait(1.5)
		var moved := 0.0
		for node in car._wheels:
			moved = maxf(moved, absf(car.to_local(node.get_child(0).global_position).y
					- car._wheels[node].position.y + car.data.centre_of_gravity.y))
		_check("%s stands with its wheels where they were built (%.0f mm off)" % [file.get_basename(),
				moved * 1000.0], moved < 0.035)
		var gone := car.data.wheels[0]
		var parts := car.data.parts.filter(func(part: CarData.Part) -> bool: return part not in gone.parts)
		car.build(LdrLoader.make_car(car.data.name, parts), Structure.new(parts))
		await _wait(4.0)
		var sunk := 0.0
		var risen := 0.0
		for node in car._wheels:
			if not node.is_in_contact():
				continue
			risen = maxf(risen, car.to_local(node.get_child(0).global_position).y
					- car._wheels[node].position.y + car.data.centre_of_gravity.y)
			var lean := node.global_basis.x.y
			sunk = maxf(sunk, absf(node.get_child(0).global_position.y - node.wheel_radius * sqrt(1.0 - lean * lean)
					- absf(lean) * car._wheels[node].parts[1].size.z / 2.0))
		_check("%s on three wheels keeps its tyres on the road (%.0f mm out)" % [
				file.get_basename(), sunk * 1000.0],
				sunk < 0.015)
		if file == "Touring car.ldr":
			_check("and its wheels stay out of its mudguards (%.0f mm up)" % (risen * 1000.0), risen < 0.05)
		car.free()
	holder.queue_free()
