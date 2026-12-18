class_name CarData
extends RefCounted
## What the loader works out about a car. Godot axes, metres and kilograms.

class Part:
	var id: String
	var spec: Dictionary
	## File and line number, for warnings.
	var where: String
	## LDraw colour code.
	var colour_code: String
	## Where the part is in the file: LDraw axes, in LDU.
	var placement: Transform3D
	## The same in Godot axes and metres.
	var transform: Transform3D
	var centre: Vector3
	var size: Vector3
	var mass: float
	var colour: Color


class Wheel:
	var position: Vector3
	var radius: float
	var grip_tarmac: float
	var grip_rough: float
	## Drag as a fraction of the weight on the wheel.
	var rolling_resistance: float
	var parts: Array[Part]


var name: String
var parts: Array[Part] = []
var wheels: Array[Wheel] = []
var mass := 0.0
var centre_of_gravity := Vector3.ZERO
## Watts.
var engine_power := 0.0
## Newtons, from jets.
var thrust := 0.0
## Litres.
var fuel_capacity := 0.0
var warnings: PackedStringArray = []
var _drag_area := -1.0


## Square metres of flat wall that would drag as much as the car does, worked out once.
func drag_area() -> float:
	if _drag_area < 0.0:
		_drag_area = Airflow.drag_area(parts)
	return _drag_area
