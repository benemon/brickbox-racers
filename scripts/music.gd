class_name Music
extends AudioStreamPlayer
## The tune on the menus and in the garage. It hangs from the root, so it plays on
## from one to the other.

const TUNE := "res://music/limit_70.mp3"
## Played by the race for its podium.
const PODIUM := "res://music/mighty_like_us.mp3"
const VOLUME := -14.0

static var player: Music


static func play_on(tree: SceneTree) -> void:
	if not Settings.has_music:
		silence()
		return
	if player == null:
		player = Music.new()
		player.stream = load(TUNE)
		(player.stream as AudioStreamMP3).loop = true
		player.volume_db = VOLUME
		player.autoplay = true
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		# The root is busy while a scene starts.
		tree.root.add_child.call_deferred(player)
	elif not player.playing:
		player.play()


static func silence() -> void:
	if player:
		player.autoplay = false
		player.stop()
