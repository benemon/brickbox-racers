extends SceneTree
## Prints the licences of the engine and what it is built with, to go in a build.


func _initialize() -> void:
	print(Engine.get_license_text())
	for part in Engine.get_copyright_info():
		print("\n%s" % part.name)
		for piece: Dictionary in part.parts:
			print("%s\nLicence: %s" % ["\n".join(piece.copyright), piece.license])
	var texts := Engine.get_license_info()
	for licence: String in texts:
		print("\n%s\n\n%s" % [licence, texts[licence]])
	quit()
