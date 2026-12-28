extends SceneTree
## Run: godot --headless --path . --script res://tests/test_library.gd
## Checks the catalogue against the packs installed on this machine.


func _init() -> void:
	var library := SteamLibrary.new()
	library.scan()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/games.json"))
	var checked := 0
	var failed := 0
	for game: Dictionary in data.games:
		for edition: Dictionary in game.installs:
			if not library.is_installed(int(edition.appid)):
				continue
			checked += 1
			var url := library.launch_url(edition)
			if url.is_empty():
				failed += 1
				printerr("MISSING  %s (%s)" % [game.title, edition.path])
			elif not edition.path.is_empty() and not url.contains(String(edition.path).uri_encode()):
				print("RESPELLED  %s -> %s" % [edition.path, url])
	failed += _check_arguments(library, data)
	print("%d installed editions checked, %d missing" % [checked, failed])
	quit(1 if failed > 0 or checked == 0 else 0)


## Pack 11 quits on options it doesn't know, so it must get only the ones it needs.
func _check_arguments(library: SteamLibrary, data: Dictionary) -> int:
	var failed := 0
	for game: Dictionary in data.games:
		for edition: Dictionary in game.installs:
			var install: String = library.installed.get(int(edition.appid), "")
			if install.is_empty() or edition.path.is_empty():
				continue
			var url := library.launch_url(edition)
			var strict: bool = int(edition.appid) == 3364070 and FileAccess.file_exists(install.path_join("Launcher.sh"))
			var wanted := "//-launchTo%20" if strict else "//-jbg.fromMegapicker%20-launchTo%20"
			if not url.contains(wanted):
				failed += 1
				printerr("ARGUMENTS  %s: %s" % [game.title, url])
	return failed
