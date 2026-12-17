class_name Podium
extends SubViewportContainer
## The first three drivers on their steps, in front of a cheering crowd.

## Where each place stands, in LDU to the right and up, as seen from the front.
const PLACES: Array[Vector2] = [Vector2(0, 104), Vector2(-80, 80), Vector2(80, 56)]
const FIELD_OF_VIEW := 48.0

var _walkers: Array[Walker] = []


## "drivers" are LDraw files, the winner's first. "scene" lends its sky, sun and ground.
func _init(drivers: PackedStringArray, scene: Node3D) -> void:
	stretch = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	add_child(view)
	for lent: String in ["Environment", "Sun", "Ground/Mesh"]:
		view.add_child(scene.get_node(lent).duplicate())
	var steps := Scenery.new()
	steps.model = Circuit.FOLDER + "podium.ldr"
	view.add_child(steps)
	for side: float in [-1.0, 1.0]:
		var stand := Bricks.new(Structure.new(LdrLoader.read(Circuit.FOLDER + "grandstand.ldr").parts))
		stand.position += Vector3(side * 3.4, 0, -3.5)
		stand.freeze = true
		stand.sleeping = true
		view.add_child(stand)
	for i in mini(drivers.size(), PLACES.size()):
		var step := Node3D.new()
		step.position = Vector3(PLACES[i].x, PLACES[i].y, 0) * LdrLoader.METRES_PER_LDU
		view.add_child(step)
		if i == 0:
			step.add_to_group(Figure.WATCHED)
		var walker := Walker.new(drivers[i])
		walker.job = Walker.Job.CHEER if i == 0 else Walker.Job.WAVE
		step.add_child(walker)
		_walkers.append(walker)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.look_at_from_position(Vector3(0, 2.2, 5.5), Vector3(0, 1.1, 0))
	# Slides the picture to the right, to leave room for the results.
	var height := 2.0 * Garage.NEAR * tan(deg_to_rad(FIELD_OF_VIEW / 2.0))
	camera.set_frustum(height, Vector2(-0.25 * height, 0), Garage.NEAR, Garage.FAR)


func _process(delta: float) -> void:
	for walker in _walkers:
		walker.move(delta)
