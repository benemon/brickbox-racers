class_name CarList
extends VBoxContainer
## The garage's Cars tab: pictures of the saved and ready-made cars, with buttons that
## load, rename or delete the one selected.

## Height of the name at the bottom of a picture.
const NAME_HEIGHT := 28.0

var _garage: Garage
var _rows := Plate.new()
var _cards: ButtonGroup
var _buttons: Dictionary[String, Button] = {}


func _init(garage: Garage) -> void:
	_garage = garage
	name = "Cars"
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	scroll.add_child(_rows)
	var bar := HBoxContainer.new()
	add_child(bar)
	for action: Array in [["Load", ask_to_load], ["Rename", start_renaming], ["Delete", ask_to_delete]]:
		var button := Button.new()
		button.name = action[0]
		button.text = action[0]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(action[1])
		bar.add_child(button)
		_buttons[action[0]] = button
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			refresh())


func refresh() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_cards = ButtonGroup.new()
	_cards.pressed.connect(func(_card: BaseButton) -> void: _show_actions())
	for section: Array in [["Saved", Garage.cars_folder()], ["Ready-made", Garage.STOCK_FOLDER]]:
		var row := HFlowContainer.new()
		for file in DirAccess.get_files_at(section[1]):
			if file.ends_with(".ldr"):
				row.add_child(_make_card(section[1] + file))
		if row.get_child_count() == 0:
			row.free()
			continue
		_rows.add_heading(section[0])
		_rows.add_child(row)
	_show_actions()


func _make_card(path: String) -> PictureButton:
	var card := picture(path, _cards)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
			return
		var on_name: bool = event.position.y > card.size.y - NAME_HEIGHT
		if event.pressed and event.double_click and not on_name:
			card.button_pressed = true
			ask_to_load()
		elif not event.pressed and on_name and card.button_pressed and _can_change(path):
			start_renaming())
	return card


## A picture of a car to pick, one of a group.
static func picture(path: String, group: ButtonGroup) -> PictureButton:
	var visual := Node3D.new()
	var box := AABB()
	for part in LdrLoader.read(path).parts:
		visual.add_child(PartVisual.new(part))
		var part_box := LdrLoader.TO_GODOT * Build.bounds(part)
		box = part_box if not box.has_surface() else box.merge(part_box)
	var card := PictureButton.new(path.get_file().get_basename(), visual, box.get_center(),
			Vector3(6, 4, 8), box.size.length() * 0.85)
	card.tooltip_text = card.text
	card.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.toggle_mode = true
	card.button_group = group
	card.set_meta("path", path)
	Plate.show_selected(card)
	return card


## The path of the car selected, or nothing.
func _selected() -> String:
	var card := _cards.get_pressed_button()
	return card.get_meta("path") if card else ""


static func _can_change(path: String) -> bool:
	return not path.is_empty() and not path.begins_with(Garage.STOCK_FOLDER)


func _show_actions() -> void:
	_buttons["Load"].disabled = _selected().is_empty()
	_buttons["Rename"].disabled = not _can_change(_selected())
	_buttons["Delete"].disabled = not _can_change(_selected())


func ask_to_load() -> void:
	var path := _selected()
	if _garage.build.parts.is_empty():
		_garage.open(path)
	else:
		_ask("Load", "Load %s?\nIt replaces the car in the garage. Changes since it was last saved are lost."
				% path.get_file().get_basename(), _garage.open.bind(path))


func ask_to_delete() -> void:
	var path := _selected()
	_ask("Delete", "Delete %s?" % path.get_file().get_basename(), func() -> void:
		_garage.delete_car(path)
		refresh())


func _ask(action: String, question: String, do: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.theme = theme
	dialog.title = action
	dialog.dialog_text = question
	dialog.ok_button_text = action
	dialog.confirmed.connect(do)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


## Puts a box to type in over the name on the picture.
func start_renaming() -> void:
	var card: Button = _cards.get_pressed_button()
	var path := _selected()
	var box := LineEdit.new()
	box.text = path.get_file().get_basename()
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_top = -NAME_HEIGHT
	card.add_child(box)
	box.grab_focus()
	box.select_all()
	box.text_submitted.connect(func(_text: String) -> void: box.release_focus())
	box.focus_exited.connect(func() -> void:
		_garage.rename_car(path, box.text)
		refresh.call_deferred(), CONNECT_ONE_SHOT)
