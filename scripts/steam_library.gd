class_name SteamLibrary
extends RefCounted
## Finds installed Steam apps from Steam's local files and launches games in them.

const FLATPAK_ID := "com.valvesoftware.Steam"
const STATE_FULLY_INSTALLED := 4

## appid (int) -> absolute install directory
var installed: Dictionary = {}
var steam_root := ""


func scan() -> void:
	installed.clear()
	steam_root = _find_root()
	if steam_root.is_empty():
		return
	var libraries: Array[String] = [steam_root]
	var folders := FileAccess.get_file_as_string(steam_root.path_join("steamapps/libraryfolders.vdf"))
	for path in _values(folders, "path"):
		if not libraries.has(path):
			libraries.append(path)
	for library in libraries:
		_scan_library(library.path_join("steamapps"))


func is_installed(appid: int) -> bool:
	return installed.has(appid)


## Returns the first installed edition of a game, or an empty Dictionary.
func installed_edition(game: Dictionary) -> Dictionary:
	for edition: Dictionary in game.installs:
		if is_installed(int(edition.appid)):
			return edition
	return {}


## These builds quit at once if given any option they don't recognize, including
## the official launcher's own "-jbg.fromMegapicker".
const STRICT_ARGS: Array[int] = [3364070] # Party Pack 11


## Steam hands these options to the running game through its API, not on the command
## line, so Launcher.sh switches such as --renderer have no effect here.
func launch_url(edition: Dictionary) -> String:
	var appid := int(edition.appid)
	var wanted: String = edition.path
	if wanted.is_empty():
		return "steam://run/%d" % appid
	var dir: String = installed.get(appid, "")
	var path := resolve_path(dir, wanted)
	if path.is_empty():
		return ""
	# Windows builds running through Proton expect backslashes.
	var native := FileAccess.file_exists(dir.path_join("Launcher.sh"))
	if not native:
		path = path.replace("/", "\\")
	var args := "-launchTo %s -jbg.config isBundle=false" % path.uri_encode()
	if not (native and appid in STRICT_ARGS):
		args = "-jbg.fromMegapicker " + args
	return "steam://run/%d//%s" % [appid, args.replace(" ", "%20")]


## Matches a relative path against disk ignoring case, returning its real spelling.
## Needed because some published paths differ in case from the Linux files.
static func resolve_path(base: String, relative: String) -> String:
	var current := base
	var found := PackedStringArray()
	var parts := relative.split("/")
	for i in parts.size():
		var dir := DirAccess.open(current)
		if dir == null:
			return ""
		var names := dir.get_files() if i == parts.size() - 1 else dir.get_directories()
		var hit := ""
		for entry in names:
			if entry == parts[i]:
				hit = entry
				break
			if entry.to_lower() == parts[i].to_lower():
				hit = entry
		if hit.is_empty():
			return ""
		found.append(hit)
		current = current.path_join(hit)
	return "/".join(found)


func open_url(url: String) -> bool:
	if url.is_empty():
		return false
	return OS.create_process("env", open_command(url)) > 0


## When Steam itself started us (Game Mode), its library overrides are in our
## environment and would break the system's steam command, so drop them.
func open_command(url: String) -> PackedStringArray:
	var command := PackedStringArray(["-u", "LD_LIBRARY_PATH", "-u", "LD_PRELOAD"])
	if steam_root.contains("/.var/app/" + FLATPAK_ID):
		command.append_array(["flatpak", "run", FLATPAK_ID, url])
	else:
		command.append_array(["steam", url])
	return command


func _find_root() -> String:
	var home := OS.get_environment("HOME")
	for relative in [
		".local/share/Steam",
		".steam/steam",
		".var/app/%s/.local/share/Steam" % FLATPAK_ID,
	]:
		var root := home.path_join(relative)
		if DirAccess.dir_exists_absolute(root.path_join("steamapps")):
			return root
	return ""


func _scan_library(steamapps: String) -> void:
	var dir := DirAccess.open(steamapps)
	if dir == null:
		return
	for file in dir.get_files():
		if not (file.begins_with("appmanifest_") and file.ends_with(".acf")):
			continue
		var text := FileAccess.get_file_as_string(steamapps.path_join(file))
		var flags := _values(text, "StateFlags")
		var folder := _values(text, "installdir")
		if flags.is_empty() or folder.is_empty():
			continue
		if int(flags[0]) & STATE_FULLY_INSTALLED:
			var appid := int(file.trim_prefix("appmanifest_").trim_suffix(".acf"))
			installed[appid] = steamapps.path_join("common").path_join(folder[0])


static func _values(text: String, key: String) -> PackedStringArray:
	var regex := RegEx.create_from_string("\"%s\"\\s+\"([^\"]*)\"" % key)
	var result := PackedStringArray()
	for m in regex.search_all(text):
		result.append(m.get_string(1).replace("\\\\", "\\"))
	return result
