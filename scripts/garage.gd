class_name Garage
extends Node3D
## Where cars are built. Works on one file at a time; the race loads that file.
## The camera and keys follow Kerbal Space Program's vehicle assembly building.

const STOCK_FOLDER := "res://cars/"
const SWATCHES: Array[String] = ["4", "25", "14", "2", "1", "15", "71", "0"]
const ORBIT_PER_PIXEL := 0.008
const RISE_PER_SWIPE := 0.06
const RISE_PER_NOTCH := 0.2
const ZOOM_STEP := 1.1
const TRAY_FONT_SIZE := 19
const LABEL_FONT_SIZE := 20
## The lowest the floor is below where the first part goes, in LDU. Low enough to
## look at the car from underneath.
const FLOOR := 144.0
const LIFT_LEAST := 24.0
const BALANCE_RADIUS := 0.16
## How long the arrow's shaft is, in metres, when the centre of mass is as far from the
## middle of the wheels as the furthest wheel. Its head is always whole, so that the
## smallest lean still shows which way.
const TIP_LENGTH := 4.0
const TIP_HEAD := 0.3
## How see-through a part is in hand or lying on the floor.
const LOOSE_FADE := 0.6
## Half the size of the space clear of furniture, and its height, in metres.
const ROOM := Vector3(6.7, 6.2, 6.7)
## The doorway the camera can leave by: half its width, its height, and how far out
## its outer edge is.
const DOORWAY := Vector3(3.75, 4.8, 8.75)
const FARTHEST := 16.0
const CAMERA_CLEARANCE := 0.3
const FIELD_OF_VIEW := 75.0
const NEAR := 0.05
const FAR := 300.0
## How far the pointer moves, in pixels, before a press counts as a drag.
const DRAG_DISTANCE := 12.0

## The car on the lift and what is known of it, kept in the game's folder. Leaving the
## garage writes them; the race runs from them. Only saving writes to the cars.
const LIFT := "lift.ldr"
const LIFT_FACTS := "lift.cfg"

## The saved car that the one on the lift came from. Empty if it has never been saved.
static var car_path := ""
## Which kind of race the Race panel was last set to.
static var race_mode := Main.Mode.RACE
static var race_derby := false
## Whether the car's centre of mass is marked.
static var marks_balance := false
## Lumps of parts lying on the garage floor, in LDU with the floor at no height. They
## are kept until the game is quit or another car goes on the lift, and never race.
static var loose: Array[Array] = []

var build := Build.new()
## The parts in hand. The first is the one under the pointer.
var held: Array[CarData.Part] = []
## Whether the car has been changed since it was saved or loaded.
var is_changed := false:
	set(value):
		is_changed = value
		_unsaved.text = "Unsaved" if value else ""

## Whether what is in hand came off the car or the floor, so that undoing puts it back.
var _held_is_from_car := false
## Where the held parts would clip on, as a Transform3D in LDU, or null.
var _spot: Variant = null
## Where they would lie on the floor, likewise, when they would not clip on.
var _rest: Variant = null
var _loose_view := Node3D.new()
var _colour := "4"
var _history: Array[Array] = []
var _pointer := Vector2.ZERO
var _pressed_at := Vector2.ZERO
## Starts behind the car, looking at the door.
var _yaw := PI + 0.5
var _pitch := 0.45
var _distance := 5.0
## Whether the camera has been zoomed out through the doorway.
var _is_outside := false
## What the camera turns around. Placing a part never moves it.
var _centre := Vector3.ZERO
## Whether a left drag began on empty space, so turns the camera.
var _left_turns := false
var _name_box := LineEdit.new()
var _unsaved := Label.new()
var _message := Label.new()
var _report := Label.new()
## The lumps on the floor in the car's own LDU, worked out as they are asked for.
var _raised_lumps: Dictionary[int, Array] = {}
## A ball at the car's centre of mass, seen through the car.
var _balance := MeshInstance3D.new()
## Which way the car's weight leans from the middle of its wheels: the way it is likely to tip.
var _tip := _arrow(Color.ORANGE_RED)
var _tray := PanelContainer.new()
var _colours := HBoxContainer.new()
var _views := TabContainer.new()
var _help: Button
var _help_box := PanelContainer.new()
var _race_panel := PopupPanel.new()
var _load_panel := PopupPanel.new()
var _cars: CarList
var _driver_view := Plate.new()
## The driver in the car, or null.
var _driver: SeatedDriver

@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	if SavedGame.folder.is_empty():
		get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")
		return
	Music.play_on(get_tree())
	_build_interface()
	if FileAccess.file_exists(SavedGame.folder + LIFT):
		_restore()
	else:
		_start_new()
	if not LDrawLibrary.is_installed():
		_message.text = "LDraw library missing. See README.md."


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		keep()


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
			# A colour is for the part in hand; anywhere else on the tray puts it back.
			if over_tray and not _colours.get_global_rect().has_point(_pointer):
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
		# A drag that began on the tray is the tray's, such as its scroll bar.
		if event.button_mask & turning and not _is_over_tray(_pressed_at):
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
				if event.shift_pressed and held.is_empty():
					copy()
				else:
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
	elif event.is_action_pressed("help"):
		_help.button_pressed = not _help.button_pressed
	elif event.is_action_pressed("undo", false, true):
		undo()


func _is_over_tray(point: Vector2) -> bool:
	return _tray.get_global_rect().has_point(point)


## Picks a new part from the tray. Anything already in hand goes back in the box.
## There is one driver, so taking them when they are in the car moves them.
func take(id: String) -> void:
	_drop()
	if id == DriverDesign.player:
		for part in build.parts:
			if part.spec.role == "driver":
				_pick_up(part)
				return
	var colour: String = LdrLoader.catalogue()[id].get("colour", _colour)
	held = [LdrLoader.make_part(id, colour, Transform3D.IDENTITY)]
	_show_held()


## Clips on what is in hand, or picks up the part under the pointer with whatever
## only it was holding on.
func click() -> void:
	if held.is_empty():
		var part: CarData.Part = _under_pointer()[0]
		if part:
			_pick_up(part)
	elif _spot != null:
		if not _held_is_from_car:
			_remember()
		build.parts.append_array(Build.moved(held, _spot))
		Sounds.play(self, "attach")
		_show_placed()
		_drop()
	elif _rest != null:
		if not _held_is_from_car:
			_remember()
		# There is one driver, and the tray gives them back.
		var lump := Build.moved(held.filter(
				func(part: CarData.Part) -> bool: return part.spec.role != "driver"), _rest)
		if not lump.is_empty():
			loose.append(Build.moved(lump, Transform3D(Basis.IDENTITY, Vector3.DOWN * _floor())))
		Sounds.play(self, "drop")
		_show_placed()
		_drop()


## Puts a copy of the part under the pointer in hand, with whatever only it was holding
## on. There is one driver, so they are left out.
func copy() -> void:
	var part: CarData.Part = _under_pointer()[0]
	if part == null:
		return
	var lump := _lump_of(part).duplicate()
	if lump.is_empty():
		var parts := build.parts.duplicate()
		lump = build.lift(part)
		build.parts = parts
	lump.erase(part)
	lump.push_front(part)
	_drop()
	held = Build.moved(lump.filter(func(p: CarData.Part) -> bool: return p.spec.role != "driver"),
			Transform3D.IDENTITY)
	_show_held()


## The parts as they were before a change, to undo it.
func _remember() -> void:
	is_changed = true
	_history.append([build.parts.duplicate(), loose.duplicate()])


## The lump on the floor that a part is in, where the part is as _under_pointer gives it.
func _lump_of(part: CarData.Part) -> Array[CarData.Part]:
	for i in loose.size():
		if part in _raised(i):
			return _raised(i)
	return []


## A lump on the floor, in the car's own LDU.
func _raised(lump: int) -> Array[CarData.Part]:
	if not _raised_lumps.has(lump):
		_raised_lumps[lump] = Build.moved(loose[lump], Transform3D(Basis.IDENTITY, Vector3.UP * _floor()))
	return _raised_lumps[lump]


## How far below the car's own origin the floor is, in LDU.
func _floor() -> float:
	return maxf(FLOOR, _car_bounds().end.y + LIFT_LEAST)


func _pick_up(part: CarData.Part) -> void:
	_remember()
	held = _lump_of(part)
	if held.is_empty():
		held = build.lift(part)
	else:
		loose.remove_at(range(loose.size()).filter(func(i: int) -> bool: return part in _raised(i))[0])
	held.erase(part)
	held.push_front(part)
	_held_is_from_car = true
	Sounds.play(self, "detach")
	_show_placed()
	_show_held()


## Makes sure the driver is in the car, taking the first free seat if not. Says why
## if they cannot be.
func _seat_driver() -> bool:
	if build.parts.any(func(part: CarData.Part) -> bool: return part.spec.role == "driver"):
		return true
	var seats := build.parts.filter(func(part: CarData.Part) -> bool: return part.spec.role == "seat")
	for seat: CarData.Part in seats:
		var driver := LdrLoader.make_part(DriverDesign.player, "16", seat.placement)
		if build.can_add([driver]):
			_remember()
			build.parts.append(driver)
			_show_placed()
			return true
	_message.text = "No seat" if seats.is_empty() else "No room for the driver"
	return false


func undo() -> void:
	_drop()
	if not _history.is_empty():
		var before: Array = _history.pop_back()
		build.parts.assign(before[0])
		loose.assign(before[1])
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
	var path := cars_folder() + car_name + ".ldr"
	if path != car_path and FileAccess.file_exists(path):
		_message.text = "Name in use: %s" % car_name
		return false
	var error := LdrLoader.save_car(path, build.parts)
	if error != OK:
		_message.text = "Not saved: %s" % error_string(error)
		return false
	car_path = path
	is_changed = false
	_message.text = "Saved: %s" % car_name
	return true


## Writes down the car on the lift, for the race and for the next time the garage opens.
func keep() -> void:
	if _held_is_from_car:
		undo()
	LdrLoader.save_car(SavedGame.folder + LIFT, build.parts)
	var facts := ConfigFile.new()
	facts.set_value("lift", "name", _name_box.text)
	facts.set_value("lift", "from", car_path)
	facts.set_value("lift", "is_changed", is_changed)
	facts.save(SavedGame.folder + LIFT_FACTS)


## The car on a game's lift, as the race runs it.
static func kept(game := SavedGame.folder) -> CarData:
	var facts := ConfigFile.new()
	facts.load(game + LIFT_FACTS)
	var car := LdrLoader.load_car(game + LIFT)
	car.name = facts.get_value("lift", "name", "")
	return car


func _restore() -> void:
	var facts := ConfigFile.new()
	facts.load(SavedGame.folder + LIFT_FACTS)
	car_path = facts.get_value("lift", "from", "")
	_name_box.text = facts.get_value("lift", "name", "")
	_set_parts(with_driver(LdrLoader.load_car(SavedGame.folder + LIFT).parts, DriverDesign.player))
	is_changed = facts.get_value("lift", "is_changed", false)


static func cars_folder() -> String:
	return SavedGame.folder + SavedGame.CARS


func _race(mode: Main.Mode) -> void:
	if _held_is_from_car:
		undo()
	if build.parts.is_empty():
		_message.text = "No parts"
	elif _seat_driver():
		keep()
		Main.mode = mode
		Main.derby = race_derby and mode == Main.Mode.RACE
		get_tree().change_scene_to_file("res://scenes/main.tscn")


## Clears the lift, asking first if that would lose changes.
func ask_for_new() -> void:
	if not is_changed:
		_start_new()
		return
	var dialog := ConfirmationDialog.new()
	dialog.theme = tray_theme()
	dialog.title = "New"
	dialog.dialog_text = "New car?\nChanges since this one was last saved are lost."
	dialog.ok_button_text = "New"
	dialog.confirmed.connect(_start_new)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


func _start_new() -> void:
	car_path = ""
	_name_box.text = _unused_name("car")
	loose.clear()
	_set_parts([])


func open(path: String) -> void:
	_load_panel.hide()
	car_path = path
	_name_box.text = path.get_file().get_basename()
	if path.begins_with(STOCK_FOLDER):
		# A copy, which keeps its name unless one of the player's cars has it.
		car_path = ""
		if FileAccess.file_exists(cars_folder() + path.get_file()):
			_name_box.text = _unused_name(_name_box.text)
	loose.clear()
	_set_parts(with_driver(LdrLoader.load_car(path).parts, DriverDesign.player))


func rename_car(path: String, to: String) -> void:
	var old := path.get_file().get_basename()
	var new := to.strip_edges().validate_filename()
	if new.is_empty() or new == old:
		return
	var new_path := cars_folder() + new + ".ldr"
	# Files are not told apart by capitals on a Mac.
	if FileAccess.file_exists(new_path) and new.to_lower() != old.to_lower():
		_message.text = "Name in use: %s" % new
		return
	var error := DirAccess.rename_absolute(path, new_path)
	if error != OK:
		_message.text = "Not renamed: %s" % error_string(error)
		return
	SavedGame.move_laps(old, new)
	if path == car_path:
		car_path = new_path
		_name_box.text = new


## Puts a car in the system's bin, so that it can be got back. If it is the one in the
## garage, that is cleared too.
func delete_car(path: String) -> void:
	var error := OS.move_to_trash(ProjectSettings.globalize_path(path))
	if error != OK:
		_message.text = "Not deleted: %s" % error_string(error)
	elif path == car_path:
		_start_new()


## A car with this driver in place of whoever was in it.
static func with_driver(parts: Array[CarData.Part], id: String) -> Array[CarData.Part]:
	var result: Array[CarData.Part] = []
	var is_driven := false
	for part in parts:
		if part.spec.role != "driver":
			result.append(part)
		elif not is_driven:
			result.append(LdrLoader.make_part(id, "16", part.placement))
			is_driven = true
	return result


## The same, and if nobody was in it the driver takes the first seat. A car can be saved
## before its driver has got in.
static func seated(parts: Array[CarData.Part], id: String) -> Array[CarData.Part]:
	var result := with_driver(parts, id)
	if not result.any(func(part: CarData.Part) -> bool: return part.spec.role == "driver"):
		for part in parts:
			if part.spec.role == "seat":
				result.append(LdrLoader.make_part(id, "16", part.placement))
				break
	return result


func _unused_name(base: String) -> String:
	var number := 1
	while FileAccess.file_exists(cars_folder() + "%s %d.ldr" % [base, number]):
		number += 1
	return "%s %d" % [base, number]


func _set_parts(parts: Array[CarData.Part]) -> void:
	_drop()
	_history.clear()
	build.parts = parts
	is_changed = false
	_centre = Vector3.ZERO
	if not parts.is_empty():
		_centre = LdrLoader.TO_GODOT * _car_bounds().get_center()
	_show_placed()
	# The middle of a very tall car is above the roof.
	_rise(0.0)


func _turn(angle: float) -> void:
	held = Build.moved(held, Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO))
	_show_held()


func _drop() -> void:
	held = []
	_held_is_from_car = false
	_spot = null
	_rest = null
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
	var from := to_ldu * _camera.global_position
	var direction := (to_ldu.basis * _pointer_direction()).normalized()
	var nearest: CarData.Part = null
	var point := from + direction * _distance / LdrLoader.METRES_PER_LDU
	var within_reach: Array[CarData.Part] = build.parts.duplicate()
	if held.is_empty():
		for i in loose.size():
			within_reach.append_array(_raised(i))
	for part in within_reach:
		for box in Build.solids(part):
			var hit: Variant = box.grow(margin).intersects_ray(from, direction)
			if hit != null and (nearest == null or from.distance_to(hit) < from.distance_to(point)):
				nearest = part
				point = hit
	return [nearest, point]


## The point on the garage floor under the pointer, in LDU, or null if it is not on the floor.
func _floor_under_pointer() -> Variant:
	var to_ldu := LdrLoader.TO_GODOT.affine_inverse()
	var from := to_ldu * _camera.global_position
	var direction := to_ldu.basis * _pointer_direction()
	if direction.y <= 0.0:
		return null
	var point := from + direction * (_floor() - from.y) / direction.y
	var room := ROOM / LdrLoader.METRES_PER_LDU
	return point if absf(point.x) < room.x and absf(point.z) < room.z else null


## Camera3D.project_ray_normal ignores the slide that frame() gives the picture.
func _pointer_direction() -> Vector3:
	var screen := get_viewport().get_visible_rect().size
	var across := (_pointer - screen / 2.0) / screen.y * _camera.size
	return _camera.global_basis * Vector3(across.x + _camera.frustum_offset.x,
			_camera.frustum_offset.y - across.y, -NEAR)


func _aim() -> void:
	if _driver:
		_driver.watching = null
	if held.is_empty():
		_meet_car(build.parts)
		return
	var target := _under_pointer()
	if target[0] == null:
		target = _under_pointer(Build.REACH / 2.0)
	if build.parts.is_empty():
		_spot = Transform3D(Basis.IDENTITY, -held[0].placement.origin)
		_spot.origin.y -= _underside(Build.moved(held, _spot))
	elif target[0] == null:
		_spot = null
	else:
		_spot = _seat_under(target[0])
		if _spot == null:
			_spot = build.find_spot(held, held[0], target[1])
	var move: Transform3D
	_rest = null
	if _spot != null:
		move = _spot
		_meet_car(build.parts + Build.moved(held, _spot))
	else:
		_meet_car(build.parts)
		move = Transform3D(Basis.IDENTITY, target[1] - Build.bounds(held[0]).get_center())
		var on_floor: Variant = _floor_under_pointer() if target[0] == null else null
		if on_floor != null:
			var lowest := -INF
			for part in held:
				lowest = maxf(lowest, Build.bounds(part).end.y)
			var to: Vector3 = (on_floor - Build.bounds(held[0]).get_center()).snappedf(20.0)
			to.y = _floor() - lowest
			move = Transform3D(Basis.IDENTITY, to)
			_rest = move
	$Held.transform = LdrLoader.TO_GODOT * move * LdrLoader.TO_GODOT.affine_inverse()
	if _driver:
		_driver.watching = $Held.global_transform * held[0].centre
	for visual: PartVisual in $Held.get_children():
		visual.transparency = 0.0 if _spot != null else LOOSE_FADE


## The move that sits a held driver in the seat pointed at, or null. The nearest
## clips are often the studs beside the seat.
func _seat_under(part: CarData.Part) -> Variant:
	if held[0].spec.role != "driver" or part.spec.role != "seat":
		return null
	var move := part.placement * held[0].placement.affine_inverse()
	return move if build.can_add(Build.moved(held, move)) else null


func _show_held() -> void:
	_fill($Held, held)
	_aim()


func _show_placed() -> void:
	_message.text = ""
	_fill($Placed, build.parts)
	_raised_lumps.clear()
	var lying: Array[CarData.Part] = []
	for i in loose.size():
		lying.append_array(_raised(i))
	_fill(_loose_view, lying)
	for visual: PartVisual in _loose_view.get_children():
		visual.transparency = LOOSE_FADE
	_driver = null
	for part in build.parts:
		if part.spec.role == "driver" and LDrawLibrary.is_installed():
			_driver = SeatedDriver.new(part, build.parts)
			var still: Node = $Placed.get_child(build.parts.find(part))
			still.replace_by(_driver)
			still.free()
	var box := _car_bounds()
	$Building.position.y = -maxf(FLOOR, box.end.y + LIFT_LEAST) * LdrLoader.METRES_PER_LDU
	$Building/Crowd.car_grew(LdrLoader.TO_GODOT * box)
	_meet_car(build.parts)
	_show_report()


func _meet_car(parts: Array[CarData.Part]) -> void:
	$Lift.position.y = -_underside(parts) * LdrLoader.METRES_PER_LDU


## An arrow that points up, drawn over the car: a shaft one metre long, then a head.
static func _arrow(colour: Color) -> Node3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.no_depth_test = true
	paint.render_priority = RenderingServer.MATERIAL_RENDER_PRIORITY_MAX
	var arrow := Node3D.new()
	# Each is a radius at the bottom, a radius at the top, and a height.
	for shape: Vector3 in [Vector3(0.04, 0.04, 1.0), Vector3(0.12, 0.0, TIP_HEAD)]:
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = shape.x
		mesh.top_radius = shape.y
		mesh.height = shape.z
		mesh.material = paint
		var drawn := MeshInstance3D.new()
		drawn.mesh = mesh
		arrow.add_child(drawn)
	arrow.visible = false
	return arrow


## Where the lift meets the car, in LDU: the lowest part above the lift.
static func _underside(parts: Array[CarData.Part]) -> float:
	var lift := AABB(Vector3(-20, -10000, -20), Vector3(40, 20000, 40))
	var lowest := -INF
	for part in parts:
		for box in Build.solids(part):
			if box.intersects(lift):
				lowest = maxf(lowest, box.end.y)
	if lowest == -INF:
		for part in parts:
			lowest = maxf(lowest, Build.bounds(part).end.y)
	return lowest if lowest > -INF else 0.0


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
	if not car.parts.any(func(part: CarData.Part) -> bool: return part.spec.role in ["seat", "driver"]):
		lines.append("No seat")
	_report.text = "" if build.parts.is_empty() else "\n".join(lines)
	_balance.visible = marks_balance and not build.parts.is_empty()
	_balance.position = car.centre_of_gravity
	var middle := Vector3.ZERO
	for wheel in car.wheels:
		middle += wheel.position / car.wheels.size()
	var reach := 0.0
	for wheel in car.wheels:
		reach = maxf(reach, ((wheel.position - middle) * Vector3(1, 0, 1)).length())
	var lean := (car.centre_of_gravity - middle) * Vector3(1, 0, 1)
	_tip.visible = _balance.visible and reach > 0.0 and not lean.is_zero_approx()
	if _tip.visible:
		var length := TIP_LENGTH * lean.length() / reach
		_tip.transform = Transform3D(Basis(Quaternion(Vector3.UP, lean.normalized())),
				car.centre_of_gravity + lean.normalized() * BALANCE_RADIUS)
		_tip.get_child(0).scale.y = length
		_tip.get_child(0).position.y = length / 2.0
		_tip.get_child(1).position.y = length + TIP_HEAD / 2.0


func _orbit(amount: Vector2) -> void:
	var yaw := _yaw - amount.x
	var pitch := clampf(_pitch + amount.y, -1.2, 1.4)
	# Outside, the door frame stops a turn, or the camera would jump back in.
	if not _is_outside or _sees_out(yaw, _pitch, _centre.y):
		_yaw = yaw
	if not _is_outside or _sees_out(_yaw, pitch, _centre.y):
		_pitch = pitch
	_place_camera()


func _rise(amount: float) -> void:
	var height := clampf(_centre.y + amount, -0.8, 3.8)
	if not _is_outside or _sees_out(_yaw, _pitch, height):
		_centre.y = height
	_place_camera()


func _scroll(direction: float, zoom: bool) -> void:
	if zoom:
		_zoom(pow(ZOOM_STEP, -direction))
	else:
		_rise(direction * RISE_PER_NOTCH)


func _zoom(factor: float) -> void:
	_distance = clampf(minf(_distance, _room_behind(_camera_direction())) * factor, 1.5, FARTHEST)
	_is_outside = _sees_out(_yaw, _pitch, _centre.y) and _camera_direction().z * _distance > ROOM.z
	_place_camera()


func _place_camera() -> void:
	_is_outside = _is_outside and _sees_out(_yaw, _pitch, _centre.y)
	var direction := _camera_direction()
	var distance := minf(_distance, _room_behind(direction))
	_camera.look_at_from_position(_centre + direction * distance, _centre)
	frame(_camera, FIELD_OF_VIEW, _tray.size.x)
	_aim()


func _camera_direction() -> Vector3:
	return _direction(_yaw, _pitch)


static func _direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


## Whether the line from the car to the camera goes out through the doorway.
func _sees_out(yaw: float, pitch: float, height: float) -> bool:
	var direction := _direction(yaw, pitch)
	if direction.z <= 0.0:
		return false
	var at := Vector3(_centre.x, height, _centre.z)
	at += direction * (DOORWAY.z - at.z) / direction.z
	var above_floor: float = at.y - $Building.position.y
	return absf(at.x) < DOORWAY.x - CAMERA_CLEARANCE and above_floor > CAMERA_CLEARANCE \
			and above_floor < DOORWAY.y - CAMERA_CLEARANCE


## How far the camera can back away before it meets a wall, the floor or the roof.
func _room_behind(direction: Vector3) -> float:
	var floor_at: float = $Building.position.y
	var least := Vector3(-ROOM.x, floor_at + CAMERA_CLEARANCE, -ROOM.z)
	var most := Vector3(ROOM.x, floor_at + ROOM.y, ROOM.z)
	if _is_outside:
		most = Vector3(INF, INF, INF)
		least.x = -INF
	var room := INF
	for axis in 3:
		if not is_zero_approx(direction[axis]):
			var wall := most[axis] if direction[axis] > 0.0 else least[axis]
			room = minf(room, (wall - _centre[axis]) / direction[axis])
	return maxf(room, 0.5)


## Puts what the camera looks at in the middle of the space beside a tray on the
## right. Slides the picture, not the camera, which would go through the wall.
static func frame(camera: Camera3D, field_of_view: float, tray_width: float, lift := 0.0) -> void:
	var height := 2.0 * NEAR * tan(deg_to_rad(field_of_view / 2.0))
	var screen := camera.get_viewport().get_visible_rect().size
	camera.set_frustum(height, Vector2(tray_width / 2.0 / screen.y, lift) * height, NEAR, FAR)


func _leave() -> void:
	keep()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _build_interface() -> void:
	add_child(PauseMenu.new([
		["Main menu", "1", _leave],
		["Quit", "4", func() -> void:
			keep()
			get_tree().quit()],
	]))
	var layer := CanvasLayer.new()
	add_child(layer)

	var bar := add_strip(layer, "Main menu", _leave, "Garage / " + SavedGame.folder.trim_suffix("/").get_file())
	_tray.resized.connect(func() -> void: bar.get_parent().offset_right = -_tray.size.x)
	add_icon(bar, "new", "New", ask_for_new)
	add_icon(bar, "save", "Save", save)
	var load_button := add_icon(bar, "load", "Load", Callable())
	load_button.pressed.connect(func() -> void:
		_cars.refresh()
		_load_panel.popup()
		_load_panel.position = Vector2i(load_button.get_screen_position() + Vector2(0.0, load_button.size.y + 10.0)))
	_load_panel.theme = tray_theme()
	_cars = CarList.new(self)
	_load_panel.add_child(_cars)
	add_child(_load_panel)
	_name_box.custom_minimum_size.x = 200
	_name_box.text_submitted.connect(func(_text: String) -> void: _name_box.release_focus())
	bar.add_child(_name_box)
	# Room for the word, so that the bar does not shift when it comes and goes.
	_unsaved.custom_minimum_size.x = 110
	bar.add_child(_unsaved)
	_add_button(bar, "Test drive", _race.bind(Main.Mode.TEST_DRIVE))
	var race := _add_button(bar, "Race", Callable())
	race.pressed.connect(func() -> void:
		_race_panel.popup()
		_race_panel.position = Vector2i(race.get_screen_position()
				+ Vector2(race.size.x - _race_panel.size.x, race.size.y + 10.0)))
	paint_green(race)

	_race_panel.theme = tray_theme()
	add_child(_race_panel)
	var choices := VBoxContainer.new()
	choices.add_theme_constant_override("separation", 8)
	_race_panel.add_child(choices)
	var modes := HBoxContainer.new()
	choices.add_child(modes)
	var circuits := MenuButton.new()
	circuits.text = "Track: " + Track.chosen
	circuits.flat = false
	circuits.focus_mode = Control.FOCUS_NONE
	for circuit: String in Track.names():
		var won: int = SavedGame.wins.get(circuit, 0)
		circuits.get_popup().add_item(circuit if won == 0 else "%s (wins: %d)" % [circuit, won])
	circuits.get_popup().index_pressed.connect(func(index: int) -> void:
		Track.chosen = Track.names()[index]
		circuits.text = "Track: " + Track.chosen)
	choices.add_child(circuits)
	var for_a_race: Array[MenuButton] = [
		_add_number_menu(choices, "Rivals", range(1, Racer.GRID.size() + 1), Racer.count,
				func(number: int) -> void: Racer.count = number),
		_add_number_menu(choices, "Laps", [1, 3, 5, 10], Main.race_laps,
				func(number: int) -> void: Main.race_laps = number)]
	# A derby has its own arena and a full field.
	var show_menus := func() -> void:
		circuits.visible = not race_derby
		for menu in for_a_race:
			menu.visible = race_mode == Main.Mode.RACE and not race_derby
	var kinds := ButtonGroup.new()
	for kind_of: Array in [["Race", Main.Mode.RACE, false], ["Time trial", Main.Mode.TIME_TRIAL, false],
			["Derby", Main.Mode.RACE, true]]:
		var kind := _add_button(modes, kind_of[0], func() -> void:
			race_mode = kind_of[1]
			race_derby = kind_of[2]
			show_menus.call()
			_race_panel.reset_size())
		kind.toggle_mode = true
		kind.button_group = kinds
		kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kind.set_pressed_no_signal(kind_of[1] == race_mode and kind_of[2] == race_derby)
	show_menus.call()
	paint_green(_add_button(choices, "Start", func() -> void:
		_race_panel.hide()
		_race(race_mode)))

	var ball := SphereMesh.new()
	ball.radius = BALANCE_RADIUS
	ball.height = BALANCE_RADIUS * 2.0
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(Color.YELLOW, 0.6)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.no_depth_test = true
	# Drawn after the car, or the car would cover it.
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.render_priority = RenderingServer.MATERIAL_RENDER_PRIORITY_MAX
	ball.material = paint
	_balance.mesh = ball
	add_child(_balance)
	add_child(_tip)
	add_child(_loose_view)

	_message.position = Vector2(16, 60)
	_report.position = Vector2(16, 92)
	_help_box.theme = tray_theme()
	_help_box.visible = false
	_help_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_help_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help_box.position += Vector2(16, -16)
	_help_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var keys := Label.new()
	keys.text = "PARTS\n" \
			+ "Click or drag: move a part\n" \
			+ "Click the floor: put it down\n" \
			+ "Shift-click: copy a part\n" \
			+ "A, D: turn it\n" \
			+ "Delete: remove it\n" \
			+ "Ctrl/Cmd-Z: undo\n\n" \
			+ "CAMERA\n" \
			+ "Drag space: look\n" \
			+ "Scroll: up, down\n" \
			+ "Pinch, Shift-scroll: zoom\n\n" \
			+ "H: help"
	keys.add_theme_font_size_override("font_size", LABEL_FONT_SIZE)
	_help_box.add_child(keys)
	layer.add_child(_help_box)
	for label: Label in [_message, _report]:
		label.add_theme_constant_override("outline_size", 8)
		label.add_theme_color_override("font_outline_color", Color(0.1, 0.15, 0.25))
		label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(label)

	_tray.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_tray.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_tray)
	_views.tab_focus_mode = Control.FOCUS_NONE
	_views.use_hidden_tabs_for_min_size = true
	_views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tray.theme = tray_theme()
	var whole := VBoxContainer.new()
	_tray.add_child(whole)
	whole.add_child(_views)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	whole.add_child(tools)
	add_icon(tools, "undo", "Undo", undo)
	var balance := add_icon(tools, "balance", "Centre of mass", func() -> void:
		marks_balance = not marks_balance
		_show_report())
	balance.toggle_mode = true
	balance.button_pressed = marks_balance
	var rest := Control.new()
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(rest)
	_help = add_icon(tools, "help", "Help", Callable())
	_help.toggle_mode = true
	_help.toggled.connect(func(is_shown: bool) -> void: _help_box.visible = is_shown)
	if not SavedGame.seen_help:
		_help.button_pressed = true
		SavedGame.seen_help = true
		SavedGame.save()
	var column := VBoxContainer.new()
	column.name = "Parts"
	_views.add_child(column)
	_driver_view.name = "Driver"
	_views.add_child(_driver_view)
	if LDrawLibrary.is_installed():
		_show_driver()
	column.add_child(_colours)
	var group := ButtonGroup.new()
	for code in SWATCHES:
		var swatch := make_swatch(code, _set_colour.bind(code), group)
		swatch.set_pressed_no_signal(code == _colour)
		_colours.add_child(swatch)
	var tabs := TabContainer.new()
	tabs.tab_clicked.connect(func(_tab: int) -> void: Sounds.play(self, "rummage"))
	tabs.clip_tabs = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_focus_mode = Control.FOCUS_NONE
	column.add_child(tabs)
	for id: String in LdrLoader.catalogue():
		var spec: Dictionary = LdrLoader.catalogue()[id]
		# Axle-hole wheels need a Technic axle, which is not in the catalogue. The
		# driver has a view of their own, and scenery is not for cars.
		if spec.get("mount") == "technic_axle" or not spec.has("group"):
			continue
		_add_tray_part(_tray_row(tabs, spec.group, spec.get("row", "")), id)


## The row for one size of part, in its group's tab. Adds either if it is new.
func _tray_row(tabs: TabContainer, group: String, size: String) -> HFlowContainer:
	var rows: Plate = tabs.get_node_or_null(group + "/Rows")
	if rows == null:
		var scroll := ScrollContainer.new()
		scroll.name = group
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		rows = Plate.new()
		rows.name = "Rows"
		scroll.add_child(rows)
	var row: HFlowContainer = rows.get_node_or_null("Row " + size)
	if row == null:
		if not size.is_empty():
			rows.add_heading(size)
		row = HFlowContainer.new()
		row.name = "Row " + size
		rows.add_child(row)
	return row


## A square of colour. The one picked in its group has a white frame with a dark edge, to
## show on any colour.
static func make_swatch(code: String, action: Callable, group: ButtonGroup) -> Button:
	var swatch := Button.new()
	swatch.name = code
	swatch.toggle_mode = true
	swatch.button_group = group
	swatch.focus_mode = Control.FOCUS_NONE
	swatch.custom_minimum_size = Vector2(44, 44)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = LdrLoader.colour(code)
		swatch.add_theme_stylebox_override(state, box)
	swatch.draw.connect(func() -> void:
		if swatch.button_pressed:
			var edge := Rect2(Vector2.ZERO, swatch.size)
			swatch.draw_rect(edge.grow(-2.5), Color.WHITE, false, 5.0)
			swatch.draw_rect(edge.grow(-6.0), Color.BLACK, false, 2.0))
	swatch.pressed.connect(action)
	return swatch


## Flat and dark, so that the parts are what catches the eye.
static func tray_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = TRAY_FONT_SIZE
	# Solid, as some of them lie over the scenery.
	var shades := {"normal": 0.0, "hover": 0.08, "pressed": 0.18, "disabled": -0.3}
	for state: String in shades:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.16, 0.19, 0.23).lightened(shades[state]) if shades[state] >= 0.0 \
				else Color(0.16, 0.19, 0.23).darkened(-shades[state])
		box.border_color = Color(1, 1, 1, 0.18)
		box.set_border_width_all(1)
		box.set_corner_radius_all(4)
		box.set_content_margin_all(4)
		result.set_stylebox(state, "Button", box)
	for kind: String in ["font", "icon"]:
		for state: String in ["", "hover_", "pressed_", "hover_pressed_", "focus_"]:
			result.set_color("%s_%scolor" % [kind, state], "Button", Plate.WRITING)
		result.set_color(kind + "_disabled_color", "Button", Color(Plate.DIM, 0.5))
	result.set_stylebox("normal", "LineEdit", result.get_stylebox("normal", "Button"))
	result.set_color("font_color", "LineEdit", Plate.WRITING)
	result.set_color("caret_color", "LineEdit", Plate.WRITING)
	result.set_color("font_placeholder_color", "LineEdit", Plate.DIM)
	var behind := StyleBoxFlat.new()
	behind.bg_color = Plate.BEHIND
	behind.set_content_margin_all(8)
	result.set_stylebox("panel", "PanelContainer", behind)
	var raised: StyleBoxFlat = behind.duplicate()
	raised.set_corner_radius_all(6)
	raised.set_content_margin_all(12)
	result.set_stylebox("panel", "PopupPanel", raised)
	result.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	result.set_constant("side_margin", "TabContainer", 0)
	for state: String in ["selected", "unselected", "hovered"]:
		var tab: StyleBoxFlat = ThemeDB.get_default_theme().get_stylebox("tab_" + state, "TabContainer").duplicate()
		tab.bg_color = Color(1, 1, 1, 0.14 if state == "selected" else 0.0)
		tab.set_border_width_all(0)
		tab.set_corner_radius_all(4)
		result.set_stylebox("tab_" + state, "TabContainer", tab)
	result.set_color("font_selected_color", "TabContainer", Color.WHITE)
	result.set_color("font_unselected_color", "TabContainer", Plate.DIM)
	return result


func _add_number_menu(to: Control, title: String, numbers: Array, now: int, choose: Callable) -> MenuButton:
	var menu := MenuButton.new()
	menu.text = "%s: %d" % [title, now]
	menu.flat = false
	menu.focus_mode = Control.FOCUS_NONE
	for number: int in numbers:
		menu.get_popup().add_item(str(number))
	menu.get_popup().index_pressed.connect(func(index: int) -> void:
		choose.call(numbers[index])
		menu.text = "%s: %d" % [title, numbers[index]])
	to.add_child(menu)
	return menu


static func _add_button(to: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		button.pressed.connect(action)
	to.add_child(button)
	return button


## A dark strip along the top of the screen, with a way back and the name of the place on
## its left. Returns the row to put the rest in, which is pushed to the right.
static func add_strip(layer: CanvasLayer, back_to: String, leave: Callable, place: String) -> HBoxContainer:
	var strip := PanelContainer.new()
	strip.theme = tray_theme()
	strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	layer.add_child(strip)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	strip.add_child(bar)
	add_icon(bar, "back", back_to, leave)
	var label := Label.new()
	label.text = place.to_upper()
	label.add_theme_color_override("font_color", Plate.DIM)
	bar.add_child(label)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(space)
	return bar


## A square button with a picture on it, which says what it does when pointed at.
static func add_icon(to: Control, picture: String, does: String, action: Callable) -> Button:
	var button := _add_button(to, "", action)
	button.icon = load("res://icons/%s.svg" % picture)
	button.expand_icon = true
	button.tooltip_text = does
	button.custom_minimum_size = Vector2(38, 38)
	return button


## Marks the button that starts a race.
static func paint_green(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.18, 0.62, 0.27) if state == "normal" else Color(0.24, 0.72, 0.34)
		box.set_corner_radius_all(4)
		box.set_content_margin_all(4)
		box.content_margin_left = 14
		box.content_margin_right = 14
		button.add_theme_stylebox_override(state, box)


func _add_tray_part(tray: Control, id: String) -> void:
	var spec: Dictionary = LdrLoader.catalogue()[id]
	var part := LdrLoader.make_part(id, spec.get("colour", "71"), Transform3D.IDENTITY)
	var caption: String = spec.label
	if spec.has("engine_power"):
		caption += "\n%d kW" % (spec.engine_power / 1000.0)
	if spec.has("thrust"):
		caption += "\n%d kN" % (spec.thrust / 1000.0)
	var button := PictureButton.new(caption, PartVisual.new(part), part.centre, Vector3(2, 2, 3),
			_icon_span(spec) * LdrLoader.METRES_PER_LDU)
	button.tooltip_text = spec.name
	button.button_down.connect(take.bind(id))
	tray.add_child(button)


func _show_driver() -> void:
	var driver := DriverDesign.read(DriverDesign.player)
	var row := HBoxContainer.new()
	_driver_view.add_child(row)
	var picture := PictureButton.of_text(driver.name, driver.standing())
	picture.custom_minimum_size = Plate.tile_size(8, 8)
	picture.button_down.connect(take.bind(DriverDesign.player))
	row.add_child(picture)
	var change := _add_button(_driver_view, "Change appearance", func() -> void:
		keep()
		DriverMaker.is_new = false
		get_tree().change_scene_to_file("res://scenes/driver_maker.tscn"))
	change.custom_minimum_size = Plate.tile_size(8, 2)
	change.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## How much a tray picture shows, in LDU. Wheels share one scale, and so do tyres,
## so their sizes can be compared.
func _icon_span(spec: Dictionary) -> float:
	var span := 0.0
	for other: Dictionary in LdrLoader.catalogue().values() if spec.role in ["wheel", "tyre"] else [spec]:
		if other.role == spec.role:
			span = maxf(span, Vector3(other.size[0], other.size[1], other.size[2]).length() * 0.95)
	return span
