extends SceneTree
## Runs the updater against pretend releases served from this computer.
## Run: godot --headless --path . --script res://tests/test_updater.gd
## Needs python3 and tar. Everything happens in a temporary folder.

const PORT := 18473
const OLD := "#!/bin/sh\necho old\n"
const NEW := "#!/bin/sh\necho new\n"

var base := "/tmp/couch-quorum-updater-%d" % OS.get_process_id()
var site := base + "/site"
var home := base + "/home"
var app := home + "/couch-quorum.x86_64"
var failures := 0


func _initialize() -> void:
	run()


func run() -> void:
	for pair: Array in [["v0.1.3", "0.1.2"], ["v0.1.10", "0.1.9"], ["v1.0", "0.9.9"], ["0.2.0", "v0.1.99"]]:
		check(Updater.is_newer(pair[0], pair[1]) and not Updater.is_newer(pair[1], pair[0]), "%s is newer than %s" % pair)
	check(not Updater.is_newer("v0.1.2", "0.1.2"), "the same version is not newer")

	DirAccess.make_dir_recursive_absolute(site)
	var server := OS.create_process("python3", ["-m", "http.server", str(PORT), "--bind", "127.0.0.1", "--directory", site])
	await create_timer(1.0).timeout

	await attempt("a good update", NEW, {}, true, "")
	check(read(app) == NEW and read(app + ".old") == OLD, "it replaces the app and keeps the old one")
	check(FileAccess.get_unix_permissions(app) & 73 == 73, "the new app can run")
	check(read(home + "/LICENSE") == "new license" and read(home + "/steam-artwork/hero.png") == "new art", "licenses and artwork are refreshed")
	check(not FileAccess.file_exists(home + "/extra.txt"), "files the folder never had are not added")

	await attempt("the same version", NEW, {"tag_name": "v0.1.2"}, false, "")
	await attempt("an older version", NEW, {"tag_name": "v0.1.1"}, false, "")
	await attempt("a download from somewhere else", NEW, {"url": "http://localhost:%d/other.tar.gz" % PORT}, false, "")
	await attempt("a release without a checksum", NEW, {"digest": ""}, false, "")
	await attempt("a release without our file", NEW, {"name": "something-else.zip"}, false, "")
	await attempt("a broken answer", NEW, {"garbage": true}, false, "")
	await attempt("no connection", NEW, {"offline": true}, false, "")
	await attempt("a wrong checksum", NEW, {"digest": "sha256:" + "0".repeat(64)}, true, "damaged")
	await attempt("a missing file", NEW, {"url": download_url("gone.tar.gz")}, true, "did not finish")
	await attempt("an app that will not start", "#!/bin/sh\nexit 1\n", {}, true, "does not run")
	await attempt("a folder we cannot write to", NEW, {"locked": true}, true, "cannot write")

	OS.kill(server)
	OS.execute("rm", ["-r", "--", base])
	print("%d failure(s)" % failures)
	quit(1 if failures else 0)


## Offers a release, accepts it if it is expected to be offered, and checks the outcome.
func attempt(what: String, program: String, changes: Dictionary, offered: bool, error: String) -> void:
	OS.execute("rm", ["-rf", "--", home, base + "/pack"])
	write(app, OLD)
	OS.execute("chmod", ["755", app])
	write(home + "/LICENSE", "old license")
	write(home + "/steam-artwork/hero.png", "old art")
	write(base + "/pack/couch-quorum/couch-quorum.x86_64", program)
	write(base + "/pack/couch-quorum/LICENSE", "new license")
	write(base + "/pack/couch-quorum/extra.txt", "extra")
	write(base + "/pack/couch-quorum/steam-artwork/hero.png", "new art")
	var archive := site + "/" + Updater.ARCHIVE
	OS.execute("tar", ["-czf", archive, "-C", base + "/pack", "couch-quorum"])
	var release := {"tag_name": changes.get("tag_name", "v0.1.3"), "assets": [{
		"name": changes.get("name", Updater.ARCHIVE),
		"size": FileAccess.get_file_as_bytes(archive).size(),
		"digest": changes.get("digest", "sha256:" + FileAccess.get_sha256(archive)),
		"browser_download_url": changes.get("url", download_url(Updater.ARCHIVE)),
	}]}
	write(site + "/latest.json", "<html>" if changes.has("garbage") else JSON.stringify(release))

	var updater := Updater.new()
	updater.version = "0.1.2"
	updater.app_path = app
	updater.api_url = "http://127.0.0.1:%d/latest.json" % (1 if changes.has("offline") else PORT)
	updater.download_prefix = download_url("")
	root.add_child(updater)
	updater.check()
	await until(updater, Updater.State.CHECKING)
	check((updater.state == Updater.State.AVAILABLE) == offered, "%s: %s" % [what, "offered" if offered else "ignored"])
	check(read(app) == OLD, "%s: nothing is installed without asking" % what)
	if offered:
		if changes.has("locked"):
			OS.execute("chmod", ["555", home])
		updater.install()
		await until(updater, Updater.State.DOWNLOADING)
		await until(updater, Updater.State.INSTALLING)
		if changes.has("locked"):
			OS.execute("chmod", ["755", home])
		if error.is_empty():
			check(updater.state == Updater.State.DONE, "%s: installed %s" % [what, updater.problem])
		else:
			check(updater.state == Updater.State.FAILED and updater.problem.contains(error), "%s: refused, %s" % [what, updater.problem])
			check(read(app) == OLD, "%s: the working app is untouched" % what)
		check(not DirAccess.dir_exists_absolute(home + "/" + Updater.WORK_FOLDER), "%s: leaves nothing behind" % what)
	updater.queue_free()
	await process_frame


func until(updater: Updater, over: Updater.State) -> void:
	var start := Time.get_ticks_msec()
	while updater.state == over and Time.get_ticks_msec() - start < 15000:
		await process_frame


func download_url(file: String) -> String:
	return "http://127.0.0.1:%d/%s" % [PORT, file]


func read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1
