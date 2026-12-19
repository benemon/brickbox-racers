class_name Bricks
extends RigidBody3D
## Parts clipped together that are not a car: scenery, or a piece that came off.

## Lego bounces and slides.
const BOUNCE := 0.5
const FRICTION := 0.4

static var _plastic: PhysicsMaterial

var structure: Structure
## The part each collision shape belongs to.
var shape_parts: Array[CarData.Part] = []
## The centre of gravity in the LDraw model it came from, in metres.
var centre: Vector3


func _init(its_structure: Structure) -> void:
	if _plastic == null:
		_plastic = PhysicsMaterial.new()
		_plastic.bounce = BOUNCE
		_plastic.friction = FRICTION
	physics_material_override = _plastic
	structure = its_structure
	var data := LdrLoader.make_car("", structure.parts)
	mass = data.mass
	centre = data.centre_of_gravity
	position = centre
	for part in structure.parts:
		# A figure on its own has been knocked off, and lies still.
		var is_seated: bool = part.spec.role == "driver" and structure.parts.size() > 1
		var visual: Node3D = Spectator.new(part) if is_seated else PartVisual.new(part)
		visual.position -= centre
		add_child(visual)
		shape_parts.append_array(add_shapes(self, part, centre))


## Adds a part's solid shape to a body, and returns the part once for each shape.
static func add_shapes(body: RigidBody3D, part: CarData.Part, origin: Vector3) -> Array[CarData.Part]:
	var result: Array[CarData.Part] = []
	for solid in Build.solids(part, false):
		var box := LdrLoader.TO_GODOT * solid
		var collision := CollisionShape3D.new()
		collision.position = box.get_center() - origin
		if part.spec.role in ["wheel", "tyre"]:
			var cylinder := CylinderShape3D.new()
			cylinder.radius = part.size.y / 2.0
			cylinder.height = part.size.z
			collision.shape = cylinder
			collision.basis = Basis(Quaternion(Vector3.UP, part.transform.basis.z.normalized()))
		else:
			var shape := BoxShape3D.new()
			shape.size = box.size
			collision.shape = shape
		body.add_child(collision)
		result.append(part)
	return result
