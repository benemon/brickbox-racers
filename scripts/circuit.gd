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

@export var road_material: Material
@export var water_material: Material


func _ready() -> void:
	_draw_road()
	if not Track.water.is_empty():
		_draw_water()
	if LDrawLibrary.is_installed():
		_draw_kerbs()


## Sets out the scenery, and has it break when it is hit.
func add_scenery(demolition: Demolition) -> void:
	if not Track.bystanders.is_empty():
		add_child(Bystanders.new(Track.bystanders))
	var models: Dictionary[String, Array] = {}
	for item: Dictionary in Track.scenery:
		if not models.has(item.model):
			models[item.model] = Structure.new(LdrLoader.read(FOLDER + item.model + ".ldr").parts).pieces()
		for i: int in item.get("count", 1):
			var place := placement(item, i)
			for piece: Structure in models[item.model]:
				var bricks := Bricks.new(Structure.new(piece.parts, piece.joints))
				bricks.transform = place * bricks.transform
				add_child(bricks)
				bricks.sleeping = true
				demolition.watch(bricks)


## Where one of a row of scenery goes. It faces the road, or along it if it is in
## the middle.
static func placement(item: Dictionary, i: int) -> Transform3D:
	var left: float = item.side
	var turn: float = deg_to_rad(item.get("turn", 0.0)) - signf(left) * PI / 2.0
	return Track.at(item.at + i * item.get("every", 0.0), left) * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)


func _draw_road() -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	strip.set_normal(Vector3.UP)
	var steps := ceili(Track.length())
	for i in steps + 1:
		var along := Track.length() * i / steps
		for left: float in [-Track.HALF_WIDTH, Track.HALF_WIDTH]:
			var edge := Track.at(along, left).origin
			strip.set_uv(Vector2(left, along))
			strip.set_color(Color.BLACK if _is_crossing(edge) else Color.WHITE)
			strip.add_vertex(edge)
	var road := MeshInstance3D.new()
	road.mesh = strip.commit()
	road.material_override = road_material
	add_child(road)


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
