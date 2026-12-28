class_name PackArt
extends RefCounted
## Loads pack artwork from the user's own Steam install. Nothing is copied or bundled.

const BANNER := ["library_hero.jpg", "library_header.jpg", "header.jpg"]
const LOGO := ["library_header.jpg", "header.jpg", "library_hero.jpg"]
const ICONS := ["GameIcon.png", "icons/linux/GameIcon.png"]
const MAX_WIDTH := 1280  # enough for cards on a 2x display

var _library: SteamLibrary
var _cache: Dictionary = {}


func _init(library: SteamLibrary) -> void:
	_library = library


## Wide art for a card, or null if none is available.
func banner(appid: int) -> Texture2D:
	return _cached(appid, BANNER)


## Art carrying the pack's name, for the details panel.
func logo(appid: int) -> Texture2D:
	return _cached(appid, LOGO)


func _cached(appid: int, names: Array) -> Texture2D:
	var key := "%d/%s" % [appid, names[0]]
	if not _cache.has(key):
		var texture := _load(appid, names)
		if texture == null:
			return null  # Not cached: Steam may download the art later.
		_cache[key] = texture
	return _cache[key]


func _load(appid: int, names: Array) -> Texture2D:
	var folder := _library.steam_root.path_join("appcache/librarycache/%d" % appid)
	var candidates := PackedStringArray()
	for file_name: String in names:
		candidates.append(folder.path_join(file_name))
		# Newer Steam clients keep each image in a subfolder named by its hash.
		if DirAccess.dir_exists_absolute(folder):
			for sub in DirAccess.get_directories_at(folder):
				candidates.append(folder.path_join(sub).path_join(file_name))
	if _library.is_installed(appid):
		for icon: String in ICONS:
			candidates.append(String(_library.installed[appid]).path_join(icon))
	for path in candidates:
		if not FileAccess.file_exists(path):
			continue
		var image := Image.load_from_file(path)
		if image == null or image.is_empty():
			continue
		if image.get_width() > MAX_WIDTH:
			var height := roundi(image.get_height() * float(MAX_WIDTH) / image.get_width())
			image.resize(MAX_WIDTH, height, Image.INTERPOLATE_BILINEAR)
		image.generate_mipmaps()
		return ImageTexture.create_from_image(image)
	return null
