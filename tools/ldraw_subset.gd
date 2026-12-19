extends SceneTree
## Copies the LDraw files a copy of the game uses into its ldraw folder, for a build to carry in
## place of the whole library. Run with: godot --headless --path . --script tools/ldraw_subset.gd -- <copy>

const SOURCES: Array[String] = ["scripts/", "data/", "cars/", "drivers/", "rivals/", "scenery/"]
const FOLDERS: Array[String] = ["parts/", "p/"]
## Read whole, not as models.
## A part ID that is made up as the game runs is at least this long, with its "%s".
const MADE_UP := 7
const WHOLE: Array[String] = ["LDConfig.ldr", "CAlicense.txt", "CAlicense4.txt", "CAreadme.txt"]

var _wanted: Dictionary[String, bool] = {}


func _initialize() -> void:
	var copy := OS.get_cmdline_user_args()[0].path_join("")
	var to := copy + "ldraw/"
	var words := RegEx.create_from_string("[A-Za-z0-9_%-]+")
	var parts := DirAccess.get_files_at(LDrawLibrary.ROOT + "parts/")
	for folder in SOURCES:
		for file in DirAccess.get_files_at(copy + folder):
			# Any word that names a part may be one, so too many are kept, never too few.
			for found in words.search_all(FileAccess.get_file_as_string(copy + folder + file)):
				var word := found.get_string().to_lower()
				if word.contains("%s") and word.length() >= MADE_UP:
					for part in parts:
						if part.match(word.replace("%s", "*") + ".dat"):
							_want(part)
				else:
					_want(word + ".dat")
	for file in WHOLE:
		_wanted[file] = true
	for file: String in _wanted:
		DirAccess.make_dir_recursive_absolute((to + file).get_base_dir())
		DirAccess.copy_absolute(LDrawLibrary.ROOT + file, to + file)
	print("%d LDraw files copied to %s" % [_wanted.size(), to])
	quit()


## Takes a file and every file it draws, wherever the library keeps them.
func _want(file: String) -> void:
	for folder in FOLDERS:
		var path := folder + file
		if _wanted.has(path) or not FileAccess.file_exists(LDrawLibrary.ROOT + path):
			continue
		_wanted[path] = true
		for line in FileAccess.get_file_as_string(LDrawLibrary.ROOT + path).split("\n"):
			var fields := line.replace("\t", " ").strip_edges().split(" ", false)
			if fields.size() > 14 and fields[0] == "1":
				_want(" ".join(fields.slice(14)).to_lower().replace("\\", "/"))
