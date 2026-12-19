class_name Circuit
extends Node3D
## Draws the track's road and kerbs, and sets out its scenery.

const FOLDER := "res://scenery/"
const KERB_TILE := "87079"
const KERB_COLOURS: Array[String] = ["4", "15"]
## The size of a tile, in metres.
const KERB_LENGTH := 1.0
const KERB_WIDTH := 0.5
## How finely to look for the next tile's place, in metres along the middle.
const KERB_STEP := 0.05
## Bends tighter than this have kerbs, in metres.
const KERB_RADIUS := 40.0
## How far kerbs stand out of the road.
const KERB_HEIGHT := 0.03
## Where the pit lane's metres count from. The road shader draws the most metres lowest, so
## that it goes under the road.
const PIT_START := 1000.0

@export var road_material: Material
@export var water_material: Material
@export var pit_material: Material
## Whether this is the test track as seen from the garage, with rivals lapping it and
## nothing to hit.
@export var is_backdrop := false

## The colour of an arena's floor, and how finely its bowl is drawn.
const DIRT := Color(0.58, 0.47, 0.3)
const BOWL_RINGS := 10
const BOWL_SIDES := 64
## How far above the rim nothing gets out of the arena, in metres. The wall is low.
const BOWL_ROOF := 6.0
## The scenery whose crowd is heard, and how far at full volume, in metres.
const CHEERS := "grandstand"
const CHEER_CARRIES := 9.0
## In a row of them, how many stands share one crowd's noise.
const CHEER_EVERY := 8


func _enter_tree() -> void:
	if is_backdrop:
		Track.use(Track.TEST)


func _ready() -> void:
	if Track.arena > 0.0:
		_draw_floor()
	else:
		_draw_road(Track.line, Track.HALF_WIDTH, 0.0, road_material)
	if Track.pit:
		_draw_road(Track.pit, Track.PIT_HALF_WIDTH, PIT_START, pit_material)
	if not Track.water.is_empty():
		_draw_water()
	if LDrawLibrary.is_installed():
		if Track.arena == 0.0:
			_draw_kerbs()
		if is_backdrop:
			add_scenery(null)
			for i in Racer.GRID.size():
				add_child(Lapper.new(i))


## Sets out the scenery, and has it break when it is hit if there is a demolition.
func add_scenery(demolition: Demolition) -> void:
	if not Track.bystanders.is_empty():
		add_child(Bystanders.new(Track.bystanders))
	var models: Dictionary[String, Array] = {}
	for item: Dictionary in Track.scenery:
		if not models.has(item.model):
			models[item.model] = Structure.new(LdrLoader.read(FOLDER + item.model + ".ldr").parts).pieces()
		for i: int in item.get("count", 1):
			var place := placement(item, i)
			if item.model == CHEERS and demolition and i % CHEER_EVERY == 0:
				_add_cheer(place.origin)
			for piece: Structure in models[item.model]:
				var bricks := Bricks.new(Structure.new(piece.parts, piece.joints))
				bricks.transform = place * bricks.transform
				add_child(bricks)
				bricks.sleeping = true
				if item.get("solid", false):
					bricks.freeze = true
				elif demolition:
					demolition.watch(bricks)
				else:
					bricks.freeze = true
					bricks.collision_layer = 0
					bricks.collision_mask = 0


## Where one of a row of scenery goes. It faces the road, or along it if it is in
## the middle.
static func placement(item: Dictionary, i: int) -> Transform3D:
	var left: float = item.side
	var turn: float = deg_to_rad(item.get("turn", 0.0)) - signf(left) * PI / 2.0
	var spot := Track.at(item.at + i * item.get("every", 0.0), left)
	spot.origin.y = Track.height(spot.origin) + item.get("lift", 0.0)
	return spot * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)


func _draw_road(curve: Curve2D, half_width: float, start: float, material: Material) -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	strip.set_normal(Vector3.UP)
	var length := curve.get_baked_length()
	var steps := ceili(length)
	for i in steps + 1:
		var along := length * i / steps
		for left: float in [-half_width, half_width]:
			var edge := Track.on(curve, along, left).origin
			strip.set_uv(Vector2(left, start + along))
			strip.set_color(Color.BLACK if _is_crossing(edge) or (curve == Track.line and Track.is_pit(edge)) else Color.WHITE)
			strip.add_vertex(edge)
	var road := MeshInstance3D.new()
	road.mesh = strip.commit()
	road.material_override = material
	add_child(road)


## A crowd that is heard as a car drives past.
func _add_cheer(at: Vector3) -> void:
	var crowd := AudioStreamPlayer3D.new()
	crowd.stream = Sounds.stream("cheer").get_stream(0)
	crowd.unit_size = CHEER_CARRIES
	crowd.max_db = Sounds.VOLUMES["cheer"]
	crowd.volume_db = Sounds.VOLUMES["cheer"]
	crowd.max_distance = CHEER_CARRIES * 6.0
	crowd.position = at
	add_child(crowd)
	# From a different place in each stand, or a row of them would sound like one.
	crowd.play(randf() * crowd.stream.get_length())


## The arena's bowl and the bank outside its wall, to drive on. Studded like the grass.
func _draw_floor() -> void:
	var rings: Array[float] = [0.0]
	for i in BOWL_RINGS + 1:
		rings.append(lerpf(Track.BOWL_FLAT, Track.arena, float(i) / BOWL_RINGS))
	rings.append(Track.arena + Track.BOWL_WALL)
	rings.append(Track.arena + Track.BOWL_WALL + 0.01)
	rings.append(Track.arena + Track.BOWL_BANK)
	rings.append(Track.arena + Track.BOWL_BANK + 2.0)
	var bowl := SurfaceTool.new()
	bowl.begin(Mesh.PRIMITIVE_TRIANGLES)
	for out in rings:
		for side in BOWL_SIDES:
			var at := Vector3(out, 0.0, 0.0).rotated(Vector3.UP, TAU * side / BOWL_SIDES)
			bowl.add_vertex(at + Vector3.UP * (Track.height(at) + 0.005))
	for ring in rings.size() - 1:
		for side in BOWL_SIDES:
			var a := ring * BOWL_SIDES + side
			var b := ring * BOWL_SIDES + (side + 1) % BOWL_SIDES
			for corner: int in [a, b, a + BOWL_SIDES, b, b + BOWL_SIDES, a + BOWL_SIDES]:
				bowl.add_index(corner)
	bowl.generate_normals()
	var drawn := MeshInstance3D.new()
	drawn.mesh = bowl.commit()
	drawn.material_override = water_material.duplicate()
	drawn.material_override.set_shader_parameter("colour", DIRT)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = drawn.mesh.create_trimesh_shape()
	ground.add_child(shape)
	ground.add_child(drawn)
	# Unseen, so that nothing leaves over the low wall.
	for side in BOWL_SIDES:
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(TAU * Track.arena / BOWL_SIDES + 0.5, BOWL_ROOF, 0.5)
		box.transform = Transform3D(Basis(Vector3.UP, TAU * side / BOWL_SIDES), Vector3.ZERO) \
				* Transform3D(Basis.IDENTITY, Vector3(0, Track.BOWL_RIM + BOWL_ROOF / 2.0, Track.arena + 0.5))
		ground.add_child(box)
	add_child(ground)


func _draw_water() -> void:
	var corners := SurfaceTool.new()
	corners.begin(Mesh.PRIMITIVE_TRIANGLES)
	corners.set_normal(Vector3.UP)
	for i in Geometry2D.triangulate_polygon(Track.water):
		corners.add_vertex(Vector3(Track.water[i].x, 0.005, Track.water[i].y))
	var sea := MeshInstance3D.new()
	sea.mesh = corners.commit()
	sea.material_override = water_material
	add_child(sea)


## Where kerb tiles go, on both sides of the road. The inside of a bend is shorter than
## its middle, so each tile is fitted against the last: where two overlap, they flicker.
static func kerb_spots() -> Array[Transform3D]:
	var spots: Array[Transform3D] = []
	for left: float in [Track.HALF_WIDTH, -Track.HALF_WIDTH]:
		for i in int(Track.length() / KERB_STEP):
			var along := i * KERB_STEP
			var turn := Track.at(along - 1.0).basis.z.angle_to(Track.at(along + 1.0).basis.z)
			if turn < 2.0 / KERB_RADIUS:
				continue
			var spot := Track.at(along, left)
			if not spots.is_empty() and _overlap(spots[-1], spot):
				continue
			if not _is_crossing(spot.origin) \
					and not spots.any(func(other: Transform3D) -> bool: return _overlap(other, spot)):
				spots.append(spot)
	return spots


## Whether a point on the road's edge is on another stretch of the road.
static func _is_crossing(edge: Vector3) -> bool:
	return Track.from_middle(edge) < Track.HALF_WIDTH - KERB_WIDTH / 2.0


static func _overlap(a: Transform3D, b: Transform3D) -> bool:
	if a.origin.distance_to(b.origin) > KERB_LENGTH * 2.0:
		return false
	return not Geometry2D.intersect_polygons(_outline(a), _outline(b)).is_empty()


static func _outline(spot: Transform3D) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at := spot * Vector3(corner.x * KERB_WIDTH / 2.0, 0, corner.y * KERB_LENGTH / 2.0)
		corners.append(Vector2(at.x, at.z))
	return corners


func _draw_kerbs() -> void:
	var tile := LDrawLibrary.mesh(KERB_TILE)
	var sunk := KERB_HEIGHT - tile.get_aabb().end.y
	var places: Array[Array] = [[], []]
	var spots := kerb_spots()
	for i in spots.size():
		places[i % 2].append(spots[i] * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.UP * sunk))
	for colour in KERB_COLOURS.size():
		var tiles := MultiMesh.new()
		tiles.transform_format = MultiMesh.TRANSFORM_3D
		tiles.mesh = tile
		tiles.instance_count = places[colour].size()
		for i in places[colour].size():
			tiles.set_instance_transform(i, places[colour][i])
		var kerb := MultiMeshInstance3D.new()
		kerb.multimesh = tiles
		kerb.material_override = PartVisual.material(LdrLoader.colour(KERB_COLOURS[colour]))
		add_child(kerb)
