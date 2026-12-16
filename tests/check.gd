extends SceneTree
## Run with: godot --headless --fixed-fps 60 --path . --script tests/check.gd

var _failed := false


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var bad := LdrLoader.load_car("res://tests/bad_lines.ldr")
	_check("faulty lines warn and are skipped", bad.parts.size() == 3 and bad.warnings.size() == 4)
	_check("unknown part warning names ID and line",
			"99999" in bad.warnings[0] and "line 3" in bad.warnings[0])
	_check("ill-fitting tyre does not drive", bad.wheels.is_empty())
	var missing := LdrLoader.load_car("res://cars/no_such_car.ldr")
	_check("missing file warns", missing.warnings.size() == 1)

	_check_models()

	var low := await _measure("res://cars/low_light.ldr")
	var tall := await _measure("res://cars/tall_heavy.ldr")
	var offroad := await _measure("res://cars/low_light_offroad.ldr")
	_check("balloon tyres are slower on tarmac", offroad.time > low.time * 2.0 and offroad.top < low.top)
	_check("balloon tyres corner harder on rough ground", offroad.rough_cornering > low.rough_cornering * 1.2)
	_check("tall car is slower to 30 km/h", tall.time > low.time * 2.0)
	_check("tall car rolls more", tall.roll > low.roll * 1.5)
	quit(1 if _failed else 0)


func _measure(path: String) -> Dictionary:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for child in world.get_children():
		if child is RigidBody3D and not child is Car:
			child.queue_free()
	var data := LdrLoader.load_car(path)
	_check("%s loads cleanly with four wheels" % data.name,
			data.warnings.is_empty() and data.wheels.size() == 4)
	var car := Car.new(data)
	world.car.queue_free()
	world.car = car
	world.add_child(car)
	world.get_node("Camera").target = car
	var rough_time := await _time_to_30(car, Vector3(150, 0, 0))
	var rough_cornering := await _cornering(car)
	Input.action_release("accelerate")
	var time := await _time_to_30(car, Vector3(30, 0, -10))

	Input.action_press("steer_left")
	var roll := 0.0
	var start_heading := car.global_basis.z
	for i in 90:
		await physics_frame
		roll = maxf(roll, rad_to_deg(absf(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))))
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


func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame


func _check(what: String, ok: bool) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", what])
	_failed = _failed or not ok


func _check_models() -> void:
	_check("part missing from the library has no mesh", LDrawLibrary.mesh("no-such-part") == null)
	if not DirAccess.dir_exists_absolute(LDrawLibrary.ROOT):
		print("SKIP: no LDraw library, so models are not checked")
		return
	var catalogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LdrLoader.CATALOGUE_PATH))
	for id: String in catalogue:
		var spec: Dictionary = catalogue[id]
		var size := Vector3(spec.size[0], spec.size[1], spec.size[2]) * LdrLoader.METRES_PER_LDU
		var centre := Vector3(spec.centre[0], -spec.centre[1], -spec.centre[2]) * LdrLoader.METRES_PER_LDU
		var mesh := LDrawLibrary.mesh(id)
		# Studs and pins stick out of the box, so the model may be larger. 1 LDU of tolerance.
		_check("model of %s matches its catalogue box" % id, mesh != null
				and mesh.get_aabb().grow(LdrLoader.METRES_PER_LDU).encloses(AABB(centre - size / 2.0, size)))
