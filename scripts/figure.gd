class_name Figure
extends Node3D
## A minifigure in pieces, jointed where a real one is.

## How fast a head turns, in radians a second, and how long it holds each glance.
const HEAD_RATE := 8.0
const SECONDS_PER_GLANCE := 1.3
const GLANCES: Array[float] = [0.0, 0.9, -0.5, 0.0, -0.9, 0.5]
## How far round a head turns to watch something.
const WATCHING_TURN := 1.3
## The group of things that crowds watch.
const WATCHED := "watched"

static var _meshes: Dictionary[String, ArrayMesh] = {}

var _joints: Dictionary[String, Node3D] = {}
var _arm_axes: Dictionary[String, Vector3] = {}


func _init(pieces: Dictionary[String, String]) -> void:
	for joint in pieces:
		var first := LDrawLibrary.placement_from(pieces[joint].get_slice("\n", 0).split(" "))
		var pivot := Node3D.new()
		pivot.position = LdrLoader.TO_GODOT * first.origin
		var visual := MeshInstance3D.new()
		if not _meshes.has(pieces[joint]):
			_meshes[pieces[joint]] = LDrawLibrary.mesh_from(pieces[joint])
		visual.mesh = _meshes[pieces[joint]]
		visual.position = -pivot.position
		PartVisual.paint(visual, Color.GRAY)
		pivot.add_child(visual)
		add_child(pivot)
		_joints[joint] = pivot
		_arm_axes[joint] = LdrLoader.to_godot(first).basis.x.normalized()


## Which way to look at a given time, when there is nothing to watch.
static func glance(seconds: float) -> float:
	return GLANCES[rand_from_seed(int(seconds / SECONDS_PER_GLANCE))[0] % GLANCES.size()]


## The nearest thing to watch, or null.
func nearest_watched() -> Node3D:
	var result: Node3D = null
	var closest := INF
	for node: Node3D in get_tree().get_nodes_in_group(WATCHED):
		var gap := node.global_position.distance_squared_to(global_position)
		# The podium is a world of its own.
		if gap < closest and node.get_world_3d() == get_world_3d():
			closest = gap
			result = node
	return result


func _turn_head(angle: float, delta: float) -> void:
	_joints["Head"].rotation.y = move_toward(_joints["Head"].rotation.y, angle, HEAD_RATE * delta)


## Turns an arm down from the driving position, or up if less than nothing.
func _arm_at(arm: String, angle: float) -> Quaternion:
	return Quaternion(_arm_axes[arm], angle)
