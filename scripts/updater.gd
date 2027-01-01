class_name Updater
extends Node
## Finds newer releases on GitHub and, only when asked, installs one in place.
##
## The download is unpacked beside the app and checked first. The swap itself is a
## single rename, so a failure at any point leaves the working app alone.

signal changed

enum State { IDLE, CHECKING, AVAILABLE, DOWNLOADING, INSTALLING, DONE, FAILED }

const WORK_FOLDER := ".couch-quorum-update"
const ARCHIVE := "couch-quorum-linux-x86_64.tar.gz"
const APP := "couch-quorum/couch-quorum.x86_64"

var api_url := "https://api.github.com/repos/jivandabeast/couch_quorum/releases/latest"
var download_prefix := "https://github.com/jivandabeast/couch_quorum/releases/download/"
var version: String = ProjectSettings.get_setting("application/config/version")
## The file to replace. Empty when running from source, which turns updates off.
var app_path := OS.get_executable_path() if OS.has_feature("template") else ""

var state := State.IDLE
var latest := ""
var problem := ""
var _url := ""
var _sha256 := ""
var _size := 0
var _request: HTTPRequest
var _task := -1


func _exit_tree() -> void:
	_finish_task()


func check() -> void:
	if app_path.is_empty() or state not in [State.IDLE, State.FAILED]:
		return
	_set_state(State.CHECKING)
	_remove_work_folder()
	_start_request(10.0)
	_request.request_completed.connect(_on_checked)
	if _request.request(api_url, ["User-Agent: couch-quorum", "Accept: application/vnd.github+json"]) != OK:
		_set_state(State.IDLE)


## Hides an offer that has not been accepted.
func dismiss() -> void:
	if state in [State.CHECKING, State.AVAILABLE, State.FAILED]:
		if _request:
			_request.cancel_request()
		_set_state(State.IDLE)


func install() -> void:
	if state not in [State.AVAILABLE, State.FAILED] or _url.is_empty():
		return
	_remove_work_folder()
	if DirAccess.make_dir_absolute(_work_path()) != OK:
		_fail("cannot write to the app's folder")
		return
	_start_request(900.0)
	_request.download_file = _work_path(ARCHIVE)
	_request.request_completed.connect(_on_downloaded)
	if _request.request(_url, ["User-Agent: couch-quorum"]) != OK:
		_fail("could not start the download")
		return
	_set_state(State.DOWNLOADING)


func percent() -> int:
	if state != State.DOWNLOADING or _size <= 0:
		return 0
	return clampi(roundi(100.0 * _request.get_downloaded_bytes() / _size), 0, 100)


## True if `a` is a later version than `b`, such as v0.1.10 and 0.1.9.
static func is_newer(a: String, b: String) -> bool:
	var left := a.trim_prefix("v").split(".")
	var right := b.trim_prefix("v").split(".")
	for i in maxi(left.size(), right.size()):
		var x := left[i].to_int() if i < left.size() else 0
		var y := right[i].to_int() if i < right.size() else 0
		if x != y:
			return x > y
	return false


func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	# Being offline is normal, so a failed check says nothing.
	var found := false
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		found = _read_release(JSON.parse_string(body.get_string_from_utf8()))
	_set_state(State.AVAILABLE if found else State.IDLE)


func _read_release(release: Variant) -> bool:
	if release is not Dictionary or release.get("assets") is not Array:
		return false
	var tag := str(release.get("tag_name", ""))
	if not is_newer(tag, version):
		return false
	for asset: Variant in release.assets:
		if asset is not Dictionary or asset.get("name") != ARCHIVE:
			continue
		var url := str(asset.get("browser_download_url", ""))
		var digest := str(asset.get("digest", ""))
		if not url.begins_with(download_prefix) or not digest.begins_with("sha256:"):
			return false
		latest = tag
		_url = url
		_sha256 = digest.trim_prefix("sha256:")
		_size = int(asset.get("size", 0))
		return true
	return false


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("the download did not finish")
		return
	_set_state(State.INSTALLING)
	_task = WorkerThreadPool.add_task(_install_files)


## Runs on a worker thread.
func _install_files() -> void:
	var error := _try_install()
	_remove_work_folder()
	_installed.call_deferred(error)


func _installed(error: String) -> void:
	_finish_task()
	if error.is_empty():
		_set_state(State.DONE)
	else:
		_fail(error)


func _try_install() -> String:
	var archive := _work_path(ARCHIVE)
	if FileAccess.get_sha256(archive) != _sha256:
		return "the download was damaged"
	if _run(["tar", "-xzf", archive, "-C", _work_path()]) != 0:
		return "the download could not be unpacked"
	var fresh := _work_path(APP)
	if _run(["chmod", "755", fresh]) != 0 or _run([fresh, "--headless", "--version"]) != 0:
		return "the new version does not run here"
	# Keep the old version for anyone who wants to go back (493 is chmod 755).
	if DirAccess.copy_absolute(app_path, app_path + ".old", 493) != OK:
		return "there is not enough space"
	if DirAccess.rename_absolute(fresh, app_path) != OK:
		return "the app could not be replaced"
	_refresh_extras(_work_path(APP.get_base_dir()), app_path.get_base_dir())
	return ""


## Updates the licenses and artwork that came with the app, where they are present.
func _refresh_extras(from: String, to: String) -> void:
	for file in DirAccess.get_files_at(from):
		if FileAccess.file_exists(to.path_join(file)):
			DirAccess.rename_absolute(from.path_join(file), to.path_join(file))
	for folder in DirAccess.get_directories_at(from):
		if DirAccess.dir_exists_absolute(to.path_join(folder)):
			for file in DirAccess.get_files_at(from.path_join(folder)):
				DirAccess.rename_absolute(from.path_join(folder).path_join(file), to.path_join(folder).path_join(file))


## Steam's own libraries, set for apps it launches, can break system tools.
func _run(command: Array) -> int:
	return OS.execute("env", ["-u", "LD_LIBRARY_PATH", "-u", "LD_PRELOAD"] + command)


func _start_request(timeout: float) -> void:
	if _request:
		_request.queue_free()
	_request = HTTPRequest.new()
	_request.use_threads = true
	_request.timeout = timeout
	add_child(_request)


func _finish_task() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _fail(why: String) -> void:
	problem = why
	_remove_work_folder()
	_set_state(State.FAILED)


func _set_state(value: State) -> void:
	state = value
	changed.emit()


func _work_path(inside := "") -> String:
	return app_path.get_base_dir().path_join(WORK_FOLDER).path_join(inside)


func _remove_work_folder() -> void:
	if not app_path.is_empty():
		_remove_tree(app_path.get_base_dir().path_join(WORK_FOLDER))


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for file in dir.get_files():
		dir.remove(file)
	for folder in dir.get_directories():
		if dir.is_link(folder):
			dir.remove(folder)
		else:
			_remove_tree(path.path_join(folder))
	DirAccess.remove_absolute(path)
