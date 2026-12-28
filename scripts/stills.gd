class_name Stills
extends RefCounted
## Makes one picture per game from the preview video in the user's own install.
## Needs ffmpeg. Pictures are cached, so this only happens once per game.

signal made(game_id: String)

const WIDTH := 1280
const WORKERS := 4

var folder := "user://stills"
var _textures: Dictionary = {}
var _jobs: Array[Dictionary] = []
var _task := -1
var _cancelled := false


## Returns the cached still, or null if it has not been made.
func texture(game: Dictionary, edition: Dictionary) -> Texture2D:
	if not edition.has("still"):
		return null
	var path := _path(game, edition)
	if not _textures.has(path):
		if not FileAccess.file_exists(path):
			return null
		var image := Image.load_from_file(path)
		if image == null or image.is_empty():
			return null
		image.generate_mipmaps()
		_textures[path] = ImageTexture.create_from_image(image)
	return _textures[path]


## Starts making any missing stills in the background. `wanted` holds
## dictionaries with "game", "edition" and "video".
func make(wanted: Array) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_group_task_completed(_task):
			return
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	_jobs.clear()
	for item: Dictionary in wanted:
		if item.video.is_empty() or not item.edition.has("still"):
			continue
		var path := ProjectSettings.globalize_path(_path(item.game, item.edition))
		if not FileAccess.file_exists(path):
			_jobs.append({"id": item.game.id, "video": item.video, "time": float(item.edition.still), "path": path})
	if _jobs.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	_task = WorkerThreadPool.add_group_task(_make_one, _jobs.size(), WORKERS)


func stop() -> void:
	_cancelled = true
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1


## The time is part of the name, so choosing a new moment makes a new picture.
func _path(game: Dictionary, edition: Dictionary) -> String:
	return folder.path_join("%s-%d-%d.jpg" % [game.id, int(edition.appid), roundi(float(edition.still) * 100)])


func _make_one(index: int) -> void:
	if _cancelled:
		return
	var job := _jobs[index]
	var partial: String = job.path + ".part"
	# Steam's own libraries, set for games it launches, can break system tools.
	var code := OS.execute("env", [
		"-u", "LD_LIBRARY_PATH", "-u", "LD_PRELOAD",
		"ffmpeg", "-v", "error", "-nostdin", "-y", "-threads", "1",
		"-ss", str(job.time), "-i", job.video, "-an", "-frames:v", "1",
		"-vf", "scale='min(%d,iw)':-2" % WIDTH, "-q:v", "3", "-f", "mjpeg", partial,
	])
	if code == 0 and FileAccess.file_exists(partial):
		DirAccess.rename_absolute(partial, job.path)
		made.emit.call_deferred(job.id)
