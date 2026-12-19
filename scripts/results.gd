class_name Results
extends CanvasLayer
## How it ended, and what to do next. A race lists the order the cars finished in.

signal podium

const FONT_SIZE := 26

var _race: Race
var _rows: GridContainer
var _podium: Button
var _podium_is_shown := false
## With one, their row is gold. With more, the winner's is.
var _players: int


## "race" is null after a time trial. "way_back" is a caption, a colour and what it does.
func _init(title: String, race: Race, players: int, way_back: Array) -> void:
	_race = race
	_players = players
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
	if not title.is_empty():
		var heading := Label.new()
		heading.text = title
		heading.add_theme_font_size_override("font_size", BrickButton.FONT_SIZE)
		column.add_child(heading)
	if race:
		_add_rows(column)
		_podium = BrickButton.new("Podium", "14", podium.emit)
		column.add_child(_podium)
	var again := BrickButton.new("Restart" if race == null else "Go again" if race.is_derby else "Race again", "1", func() -> void:
		get_tree().reload_current_scene())
	column.add_child(again)
	again.ready.connect(again.grab_focus)
	column.add_child(BrickButton.new(way_back[0], way_back[1], way_back[2]))


func _add_rows(column: VBoxContainer) -> void:
	_rows = GridContainer.new()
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


func _process(_delta: float) -> void:
	if _race == null:
		return
	# The steps are for those who are home, so not before they are.
	_podium.disabled = _podium_is_shown or not _race.is_podium_full()
	var order := _race.order()
	for i in order.size():
		var racer := order[i]
		var time := "out" if _race.outs.has(racer) else "still driving" if _race.is_derby else "still racing"
		if _race.times.has(racer):
			time = Main.time_text(_race.times[racer])
		var row := [str(i + 1), racer.driver_name(), racer.data.name, time]
		for column in row.size():
			var cell: Label = _rows.get_child(i * row.size() + column)
			cell.text = row[column]
			cell.modulate = Color.GOLD if racer == (_race.racers[0] if _players == 1 else order[0]) else Color.WHITE


## The podium is on show, so its button stays off.
func hide_podium_button() -> void:
	_podium_is_shown = true
