class_name PackContent
extends RefCounted
## Reads each game's description and preview video path from the installed pack's
## own menu files. Nothing here is copied into the project.

const MENU := "games/Picker"

var _library: SteamLibrary
var _packs: Dictionary = {}  # install directory -> {game folder: menu entry}


func _init(library: SteamLibrary) -> void:
	_library = library


## The pack's own blurb: a description in packs 1-7, a tagline in later ones.
func description(edition: Dictionary) -> String:
	return _entry(edition).get("text", "")


func video(edition: Dictionary) -> String:
	return _entry(edition).get("video", "")


func _entry(edition: Dictionary) -> Dictionary:
	if edition.is_empty() or not _library.is_installed(int(edition.appid)):
		return {}
	var dir: String = _library.installed[int(edition.appid)]
	if not _packs.has(dir):
		_packs[dir] = _read(dir)
	return _packs[dir].get(_folder(edition.path), {})


static func _folder(path: String) -> String:
	return path.get_base_dir().get_file().to_lower()


func _read(dir: String) -> Dictionary:
	var result := {}
	var menu := dir.path_join(MENU)
	var content: Variant = _json(menu.path_join("content.json"))
	if not content is Dictionary:
		return result
	var strings: Dictionary = {}
	var localized: Variant = _json(menu.path_join("Localization.json"))
	if localized is Dictionary:
		var table: Dictionary = localized.get("table", {})
		strings = table.get("en", {}).duplicate()
		strings.merge(table.get(OS.get_locale_language(), {}), true)
	var videos := _videos(menu.path_join("videos"))
	for item: Variant in content.get("games", content.get("content", [])):
		if not item is Dictionary:
			continue
		var text := str(item.get("description", item.get("tagline", "")))
		if item.has("descriptionFile"):
			text = _read_text(menu.path_join(str(item.descriptionFile)))
		var found := {
			"text": _clean(str(strings.get(text, text))),
			"video": videos.get(str(item.get("video", "")).get_file().get_basename().to_lower(), ""),
		}
		for key: String in [str(item.get("name", "")), str(item.get("mainSwf", "")).get_file().get_basename()]:
			if not key.is_empty() and not result.has(key.to_lower()):
				result[key.to_lower()] = found
	return result


## Video name without extension -> full path. English versions win because the
## still times in games.json were picked from them.
static func _videos(folder: String) -> Dictionary:
	var result := {}
	for sub: String in [folder.path_join("en"), folder]:
		if DirAccess.dir_exists_absolute(sub):
			for file in DirAccess.get_files_at(sub):
				var key := file.get_basename().to_lower()
				if not result.has(key):
					result[key] = sub.path_join(file)
	return result


static func _read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


static func _json(path: String) -> Variant:
	var text := _read_text(path)
	return null if text.is_empty() else JSON.parse_string(text)


static func _clean(text: String) -> String:
	var tags := RegEx.create_from_string("<[^>]*>")
	var spaces := RegEx.create_from_string("\\s+")
	return spaces.sub(tags.sub(text, " ", true).xml_unescape(), " ", true).strip_edges()
