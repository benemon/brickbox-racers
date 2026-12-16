class_name Scenery
extends Node3D
## Draws an LDraw model that nothing collides with or takes apart.

@export_file("*.ldr") var model: String


func _ready() -> void:
	if not LDrawLibrary.is_installed():
		return
	for line in FileAccess.get_file_as_string(model).split("\n"):
		var fields := line.split(" ", false)
		if fields.is_empty() or fields[0] != "1":
			continue
		var visual := MeshInstance3D.new()
		visual.mesh = LDrawLibrary.mesh(fields[14].trim_suffix(".dat"))
		if visual.mesh == null:
			continue
		visual.transform = LdrLoader.to_godot(LDrawLibrary.placement_from(fields))
		# The sun shines in through the roof beams.
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		PartVisual.paint(visual, LdrLoader.colour(fields[1]))
		add_child(visual)
