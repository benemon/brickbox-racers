class_name Sounds
extends RefCounted
## The recordings in sounds/. Files named "drop_1.wav", "drop_2.wav" and so on are takes
## of one sound, played in no order.

const FOLDER := "res://sounds/"
## How loud each sound is, in decibels.
const VOLUMES: Dictionary[String, float] = {
	"attach": -8.0, "detach": -8.0, "rummage": -14.0,
	"hammer": -7.0, "tinker": -6.0, "drill": -10.0, "step": -12.0,
	"drop": -2.0, "crash": 0.0, "pour": 0.0, "road": -5.5,
	"idle": -12.0, "flat": -6.0, "jet": -4.0, "rev": -8.0, "slow": -8.0, "gear": -8.0, "screech": -8.0,
	"cheer": -10.0,
}

## The bus with the echo of a big room, and what is heard through it.
const ROOM := &"Workshop"
const IN_ROOM: Array[String] = ["hammer", "tinker", "drill", "step"]
## The bus that makes a voice sound more like an engine and less like its owner.
const ENGINES := &"Engines"

static var _streams: Dictionary[String, AudioStreamRandomizer] = {}


static func stream(sound: String) -> AudioStreamRandomizer:
	if not _streams.has(sound):
		var takes := AudioStreamRandomizer.new()
		takes.random_pitch = 1.08
		takes.random_volume_offset_db = 2.0
		for file in ResourceLoader.list_directory(FOLDER):
			if file.begins_with(sound + "_"):
				takes.add_stream(-1, load(FOLDER + file))
		_streams[sound] = takes
	return _streams[sound]


## Plays a sound the same wherever the camera is.
static func play(on: Node, sound: String) -> void:
	_start(AudioStreamPlayer.new(), on, sound)


## Plays a sound from a place. It is quieter further from the camera.
static func play_at(on: Node, sound: String, at: Vector3, carries: float) -> void:
	var player := AudioStreamPlayer3D.new()
	player.unit_size = carries
	# Close to the camera, a sound would otherwise get louder than this.
	player.max_db = VOLUMES[sound]
	player.max_distance = carries * 12.0
	_start(player, on, sound)
	player.global_position = at


static func _start(player: Node, on: Node, sound: String) -> void:
	player.name = sound
	player.stream = stream(sound)
	player.volume_db = VOLUMES[sound]
	if sound in IN_ROOM:
		player.bus = ROOM
	player.finished.connect(player.queue_free)
	on.add_child(player, true)
	player.play()
