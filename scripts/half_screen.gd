class_name HalfScreen
extends TextureRect
## One of two views of the same race, side by side.

var view := SubViewport.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.size_2d_override_stretch = true
	view.audio_listener_enable_3d = true
	add_child(view)


func _ready() -> void:
	# Only the window takes these from the project's settings.
	var window := get_viewport()
	view.scaling_3d_scale = window.scaling_3d_scale
	view.msaa_3d = window.msaa_3d
	view.mesh_lod_threshold = window.mesh_lod_threshold
	texture = view.get_texture()
	resized.connect(_fit)
	window.size_changed.connect(_fit)
	_fit()


## As many pixels as it covers on the screen, with its labels the same size as ever. A
## SubViewportContainer would draw it at the size of the interface, which is coarser.
func _fit() -> void:
	view.size_2d_override = size
	view.size = size * get_viewport().get_screen_transform().get_scale()
