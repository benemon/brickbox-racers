class_name MenuButtons
extends RefCounted
## The big buttons on the race's menus, and where they lead.

const FONT_SIZE := 34
const SIZE := Vector2(300, 60)


static func make(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme = Garage.tray_theme()
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	button.custom_minimum_size = SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


static func restart(from: Node) -> void:
	from.get_tree().reload_current_scene()


static func to_garage(from: Node) -> void:
	from.get_tree().change_scene_to_file("res://scenes/garage.tscn")
