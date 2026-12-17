class_name Results
extends CanvasLayer
## The order the cars finished in, and what to do next.

signal podium

const FONT_SIZE := 26

var _race: Race
var _rows := GridContainer.new()
var _podium: Button


func _init(race: Race) -> void:
	_race = race
	layer = 2
	var panel := PanelContainer.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.15, 0.25, 0.85)
	back.set_corner_radius_all(8)
	back.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", back)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = 40
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	_rows.columns = 4
	_rows.add_theme_constant_override("h_separation", 28)
	for i in _race.racers.size() * _rows.columns:
		var cell := Label.new()
		cell.add_theme_font_size_override("font_size", FONT_SIZE)
		_rows.add_child(cell)
		# Wide enough for a time, so the panel keeps its width when one comes in.
		if i % _rows.columns == 3:
			cell.custom_minimum_size.x = 150
	column.add_child(_rows)
	_podium = MenuButtons.make("Podium", podium.emit)
	column.add_child(_podium)
	column.add_child(MenuButtons.make("Race again", func() -> void: MenuButtons.restart(self)))
	column.add_child(MenuButtons.make("Garage", func() -> void: MenuButtons.to_garage(self)))


func _process(_delta: float) -> void:
	var order := _race.order()
	for i in order.size():
		var racer := order[i]
		var time := Main.time_text(_race.times[racer]) if _race.times.has(racer) else "still racing"
		var row := [str(i + 1), racer.driver_name(), racer.data.name, time]
		for column in row.size():
			var cell: Label = _rows.get_child(i * row.size() + column)
			cell.text = row[column]
			cell.modulate = Color.GOLD if racer == _race.racers[0] else Color.WHITE


## The button has done its job.
func hide_podium_button() -> void:
	_podium.disabled = true
