class_name PauseMenu
extends CanvasLayer
## The menu on Esc. Whatever it is in stops while it is open.

var _resume: Button


## Each button is a caption, a colour and what it does once the menu has closed.
func _init(buttons: Array[Array], keys := "") -> void:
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
	for button in buttons:
		column.add_child(BrickButton.new(button[0], button[1], func() -> void:
			_show(false)
			button[2].call()))
	if not keys.is_empty():
		var label := Label.new()
		label.text = keys
		label.add_theme_font_size_override("font_size", 26)
		column.add_child(label)


## Comes before whatever has the keyboard, so that Esc works while typing a name.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		_show(not visible)
	elif visible and event.is_action_pressed("ui_cancel"):
		_show(false)
	else:
		return
	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	get_tree().paused = false


func disable(caption: String) -> void:
	(find_child(caption, true, false) as Button).disabled = true


func _show(is_open: bool) -> void:
	visible = is_open
	get_tree().paused = is_open
	if is_open:
		_resume.grab_focus()
