extends Node3D

const CAR_FILES: Array[String] = [
	"res://cars/low_light.ldr", "res://cars/tall_heavy.ldr", "res://cars/low_light_offroad.ldr"]
const START := Vector3(30, 0, 0)
const CONES_PER_SIDE := 36

var car: Car
var _car_index := 0

@onready var _camera: ChaseCamera = $Camera
@onready var _label: Label = $HUD/Label


func _ready() -> void:
	var ground: ShaderMaterial = $Ground/Mesh.mesh.material
	ground.set_shader_parameter("oval", Track.OVAL)
	ground.set_shader_parameter("half_width", Track.HALF_WIDTH)
	for i in CONES_PER_SIDE:
		var angle := TAU * i / CONES_PER_SIDE
		for edge: float in [-Track.HALF_WIDTH, Track.HALF_WIDTH]:
			_add_cone(Vector3(cos(angle) * (Track.OVAL.x + edge), 0.4, sin(angle) * (Track.OVAL.y + edge)))
	_spawn(START, Vector3.BACK)
	_camera.global_position = START + Vector3(0, 3, -6)


func _process(_delta: float) -> void:
	_label.text = "%s\n%d kg, centre of gravity %.2f m up\n%d km/h\n\nWASD to drive, Tab to swap car" % [
		car.data.name, car.mass, car.ride_height(),
		absf(car.forward_speed()) * 3.6]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("swap_car"):
		_car_index = (_car_index + 1) % CAR_FILES.size()
		var old := car
		remove_child(old)
		_spawn(old.position, old.basis.z)
		old.queue_free()


func _spawn(where: Vector3, heading: Vector3) -> void:
	car = Car.new(LdrLoader.load_car(CAR_FILES[_car_index]))
	add_child(car)
	car.place(where, heading)
	_camera.target = car


func _add_cone(where: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.ORANGE_RED
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.3
	mesh.height = 0.8
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_convex_shape()
	var cone := RigidBody3D.new()
	cone.mass = 2.0
	cone.position = where
	cone.add_child(visual)
	cone.add_child(collision)
	add_child(cone)
