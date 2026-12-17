class_name PauseMenu
extends CanvasLayer
## The menu on Esc. The game stops while it is open.

signal rebuild

const KEYS := "W, S or triggers: accelerate, brake\nA, D or left stick: steer\nDrag: look\nScroll: up, down\nPinch, Shift-scroll: zoom"

var _resume: Button
var _rebuild: Button


func _init() -> void:
	layer = 3
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.5)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	middle.add_child(column)
	_resume = BrickButton.new("Resume", "2", _show.bind(false))
	column.add_child(_resume)
	_rebuild = BrickButton.new("Rebuild", "14", func() -> void:
		_show(false)
		rebuild.emit())
	column.add_child(_rebuild)
	column.add_child(BrickButton.new("Restart", "1", func() -> void: get_tree().reload_current_scene()))
	column.add_child(BrickButton.new("Garage", "4", func() -> void:
		get_tree().change_scene_to_file("res://scenes/garage.tscn")))
	var keys := Label.new()
	keys.text = KEYS
	keys.add_theme_font_size_override("font_size", 26)
	column.add_child(keys)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		_show(not visible)
	elif visible and event.is_action_pressed("ui_cancel"):
		_show(false)


func _exit_tree() -> void:
	get_tree().paused = false


## For when the rules do not allow it.
func leave_out_rebuild() -> void:
	_rebuild.visible = false


## There is nothing to rebuild once the race is over.
func allow_rebuild(allowed: bool) -> void:
	_rebuild.disabled = not allowed


func _show(is_open: bool) -> void:
	visible = is_open
	get_tree().paused = is_open
	if is_open:
		_resume.grab_focus()
