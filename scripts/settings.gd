class_name Settings
extends RefCounted
## Choices that hold in every game.

static var path := "user://settings.cfg"
static var is_full_screen := false
static var has_music := true


static func restore(window: Window) -> void:
	var file := ConfigFile.new()
	file.load(path)
	is_full_screen = file.get_value("settings", "full_screen", false)
	has_music = file.get_value("settings", "music", true)
	_apply(window)


static func change(window: Window, full_screen: bool, music: bool) -> void:
	is_full_screen = full_screen
	has_music = music
	var file := ConfigFile.new()
	file.set_value("settings", "full_screen", full_screen)
	file.set_value("settings", "music", music)
	file.save(path)
	_apply(window)


static func _apply(window: Window) -> void:
	if is_full_screen != (window.mode == Window.MODE_FULLSCREEN):
		window.mode = Window.MODE_FULLSCREEN if is_full_screen else Window.MODE_MAXIMIZED
