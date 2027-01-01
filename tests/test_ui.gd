extends SceneTree
## Drives the real screen with gamepad events. Steam is replaced by a recorder,
## so nothing launches and your saved favorites are left alone.
## Run: godot --headless --path . --script res://tests/test_ui.gd
## Add `-- --shots=DIR` (without --headless) to save screenshots.

class FakeLibrary extends SteamLibrary:
	var opened: Array[String] = []
	func open_url(url: String) -> bool:
		opened.append(url)
		return true

var main: Control
var fake := FakeLibrary.new()
var failures := 0
var shots := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	run()


func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.library = fake
	main.save_path = "user://test_state_%d.json" % OS.get_process_id()
	main.stills.folder = "user://test_stills_%d" % OS.get_process_id()
	var started := Time.get_ticks_msec()
	root.add_child(main)
	if not main.is_node_ready():
		await main.ready
	print("startup took %d ms" % (Time.get_ticks_msec() - started))
	await settle()
	var total: int = main._grid.get_child_count()
	check(total > 0, "installed games are listed (%d)" % total)
	check(focused() is GameCard, "a game has focus at start")
	var missing: Array = main.visible_games().filter(func(g): return main.art.banner(main._art_appid(g)) == null)
	check(missing.is_empty(), "every installed game has pack art")
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 12000 and not WorkerThreadPool.is_group_task_completed(main.stills._task):
		await process_frame
	await settle()
	print("stills took %d ms" % (Time.get_ticks_msec() - began))
	var unpictured: Array = main.visible_games().filter(func(g): return main.stills.texture(g, main.library.installed_edition(g)) == null)
	check(unpictured.is_empty(), "every installed game has its own still %s" % str(unpictured.map(func(g): return g.title)))
	var silent: Array = main.visible_games().filter(func(g): return main.content.description(main.library.installed_edition(g)).length() < 15)
	check(silent.is_empty(), "every installed game has a description %s" % str(silent.map(func(g): return g.title)))
	check(main.show_art and main._logo.visible and main._blurb.visible, "details show art and text")
	check(main._grid.get_child(0)._picture.texture == main.stills.texture(main._grid.get_child(0).game, main.library.installed_edition(main._grid.get_child(0).game)), "cards swap to stills as they finish")
	await shot("1-grid")
	if not shots.is_empty():
		_check_picture()
	main._art_button.pressed.emit()
	await settle()
	check(not main.show_art and not main._logo.visible, "art can be turned off")
	main.show_art = true
	main._load_state()
	check(not main.show_art, "the art setting is remembered")
	await shot("5-art-off")
	main._art_button.pressed.emit()
	await settle()
	check(main.show_art, "and on again")
	check(main.art.banner(1) == null, "missing art falls back to the plain card")

	check(not main._updates_button.visible and not main._update_button.visible, "updates are off when running from source")
	main.updater.app_path = "/nowhere/app"
	main.updater.latest = "v9.9.9"
	main.updater._set_state(Updater.State.AVAILABLE)
	await settle()
	check(main._update_button.visible and main._update_button.text == "Update to v9.9.9", "a new version is offered")
	await shot("6-update")
	main._updates_button.grab_focus()
	await press(JOY_BUTTON_A)
	check(not main.check_updates and not main._update_button.visible, "updates can be turned off")
	main.check_updates = true
	main._load_state()
	check(not main.check_updates, "the updates setting is remembered")
	main.check_updates = true
	main.updater._set_state(Updater.State.DONE)
	await shot("7-updated")
	var page: Rect2 = main.get_global_rect()
	check(page.encloses(main._update_button.get_global_rect()) and page.encloses(main._updates_button.get_global_rect()), "the update buttons fit")
	main.updater._set_state(Updater.State.IDLE)
	main._update_button.visible = false
	main.updater.app_path = ""
	main._show_update()
	await settle()
	main._grid.get_child(0).grab_focus()
	await settle()

	var first := focused()
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(focused() != first and focused() is GameCard, "d-pad right moves to another game")
	await press(JOY_BUTTON_DPAD_DOWN)
	check(focused().get_index() == GameCard_columns() + 1, "d-pad down moves one row")
	check(main._title.text == focused().game.title, "details follow focus")

	await press(JOY_BUTTON_X)
	check(main.favorites.has(focused().game.id), "X adds a favorite")
	await press(JOY_BUTTON_X)
	check(not main.favorites.has(focused().game.id), "X again removes it")

	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(main.players == 10, "LB steps the player count")
	check(main.visible_games().all(func(g): return g.max_players >= 10), "player filter is correct")
	await shot("2-filtered")
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.players == 0, "RB steps back")

	await press(JOY_BUTTON_B)
	check(focused() == main._players_button, "B jumps to filters")
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_A)
	check(main.type_index == 1 and focused() == main._type_button, "A changes a filter and keeps focus")
	main.type_index = 0
	main.refresh()
	await settle()
	await press(JOY_BUTTON_DPAD_DOWN)
	check(focused() is GameCard, "d-pad down returns to the grid")

	hold(JOY_BUTTON_DPAD_DOWN, true)
	await create_timer(1.2).timeout
	hold(JOY_BUTTON_DPAD_DOWN, false)
	await settle()
	check(focused().get_index() >= GameCard_columns() * 3, "holding down keeps scrolling")
	check(main._scroll.scroll_vertical > 0, "the grid scrolls with focus")
	await shot("3-scrolled")

	var heights := {}
	for card in main._grid.get_children():
		card.grab_focus()
		await process_frame
		await process_frame
		heights[main._scroll.size.y] = true
	check(heights.size() == 1, "no game's details resize the page")
	var view: Rect2 = main._scroll.get_global_rect()
	check(view.grow(1).encloses(focused().get_global_rect()), "the focused card is fully visible")

	await press(JOY_BUTTON_Y)
	check(focused() is GameCard, "Y picks a game")

	for touch: bool in [true, false]:
		await _check_swiping(touch)

	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var before := focused()
	await press(JOY_BUTTON_DPAD_UP)
	await press(JOY_BUTTON_A)
	check(focused() == before and fake.opened.is_empty(), "input is ignored in the background")
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)

	await press(JOY_BUTTON_A)
	check(fake.opened.size() == 1 and fake.opened[0].begins_with("steam://run/"), "A launches: %s" % str(fake.opened))
	await press(JOY_BUTTON_A)
	check(fake.opened.size() == 1, "a second press does not launch twice")
	await shot("4-launching")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(main.save_path))
	var made: String = ProjectSettings.globalize_path(main.stills.folder)
	for file in DirAccess.get_files_at(made):
		DirAccess.remove_absolute(made.path_join(file))
	DirAccess.remove_absolute(made)
	print("%d failure(s)" % failures)
	quit(1 if failures else 0)


func GameCard_columns() -> int:
	return main.COLUMNS


func focused() -> Control:
	return root.gui_get_focus_owner()


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func hold(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)


func press(button: JoyButton) -> void:
	hold(button, true)
	await settle()
	hold(button, false)
	await settle()


## Swipes the grid with a finger, or with the mouse as Game Mode may send it.
func _check_swiping(touch: bool) -> void:
	var how := "finger" if touch else "mouse"
	var scroll: SwipeScroll = main._scroll
	main._grid.get_child(0).grab_focus()
	await settle()
	var area := scroll.get_global_rect()
	var low := area.position + Vector2(area.size.x * 0.2, area.size.y * 0.8)
	await point(touch, low, true)
	for i in 10:
		await slide(touch, low - Vector2(0, 20) * (i + 1), Vector2(0, -20))
	check(absi(scroll.scroll_vertical - 200) <= 20, "%s: the grid follows a swipe (%d)" % [how, scroll.scroll_vertical])
	var at_lift := scroll.scroll_vertical
	await point(touch, low - Vector2(0, 200), false)
	await create_timer(0.3).timeout
	check(scroll.scroll_vertical > at_lift, "%s: and glides after it" % how)
	check(scroll.is_processing(), "%s: still gliding" % how)
	await point(touch, low, true)
	await point(touch, low, false)
	check(not scroll.is_processing() and fake.opened.is_empty(), "%s: a tap stops the glide" % how)
	check(fake.opened.is_empty() and not main._launching, "%s: swiping opens nothing" % how)

	var held := scroll.scroll_vertical
	await point(touch, low, true)
	check(scroll.scroll_vertical == held, "%s: touching a half-hidden card does not move the grid" % how)
	for i in 5:
		await slide(touch, low + Vector2(0, 20) * (i + 1), Vector2(0, 20))
	await create_timer(0.15).timeout
	var rested := scroll.scroll_vertical
	check(rested < held, "%s: swiping down goes back up" % how)
	await point(touch, low + Vector2(0, 100), false)
	await create_timer(0.1).timeout
	check(absi(scroll.scroll_vertical - rested) <= 1, "%s: lifting after a rest does not glide" % how)
	check(scroll.follow_focus, "%s: the controller can scroll again" % how)

	if not touch:
		var hidden: GameCard
		for each: GameCard in main._grid.get_children():
			var spot := each.get_global_rect()
			if not each.has_focus() and spot.intersects(area) and not area.encloses(spot):
				hidden = each
		var over := hidden.get_global_rect().intersection(area).get_center()
		var was := scroll.scroll_vertical
		await slide(false, over, Vector2(3, 0))
		await settle()
		check(hidden.has_focus() and scroll.scroll_vertical == was, "mouse: pointing at a half-hidden card does not move the grid")

	var card: GameCard
	for each: GameCard in main._grid.get_children():
		if area.encloses(each.get_global_rect()):
			card = each
			break
	var middle := card.get_global_rect().get_center()
	await point(touch, middle, true)
	await slide(touch, middle + Vector2(0, 6), Vector2(0, 6))
	await point(touch, middle + Vector2(0, 6), false)
	check(fake.opened.size() == 1 and main._title.text == card.game.title, "%s: a slightly shaky tap opens that game" % how)
	fake.opened.clear()
	await create_timer(main.LAUNCH_LOCK_SECONDS + 0.2).timeout


func point(touch: bool, at: Vector2, down: bool) -> void:
	var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
	if not touch:
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = root.get_final_transform() * at
	event.pressed = down
	Input.parse_input_event(event)
	if down:
		await settle()
	else:
		await process_frame


func slide(touch: bool, to: Vector2, by: Vector2) -> void:
	var event: InputEvent = InputEventScreenDrag.new() if touch else InputEventMouseMotion.new()
	if not touch:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = root.get_final_transform() * to
	event.relative = root.get_final_transform().basis_xform(by)
	Input.parse_input_event(event)
	await process_frame


func settle() -> void:
	for i in 4:
		await process_frame


func shot(name: String) -> void:
	if shots.is_empty():
		return
	await create_timer(0.2).timeout
	main.queue_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## Reads pixels back: pictures must appear in their true colors, unfaded.
func _check_picture() -> void:
	var screen := root.get_texture().get_image()
	var scale: Vector2 = Vector2(screen.get_size()) / root.get_visible_rect().size
	var worst := 0.0
	for index in 6:
		var picture: TextureRect = main._grid.get_child(index)._picture
		var area := picture.get_global_rect()
		var source: Image = picture.texture.get_image()
		var cover := maxf(area.size.x / source.get_width(), area.size.y / source.get_height())
		for spot: Vector2 in [Vector2(0.1, 0.3), Vector2(0.1, 0.65), Vector2(0.9, 0.65)]:
			var center := (area.position + area.size * spot) * scale
			var from := Vector2(source.get_size()) * 0.5 + (spot - Vector2(0.5, 0.5)) * area.size / cover
			# The same patch of picture, 10 layout units wide, in each image's pixels.
			var off := _average(screen, center, 5.0 * scale.x) - _average(source, from, 5.0 / cover)
			worst = maxf(worst, maxf(absf(off.x), maxf(absf(off.y), absf(off.z))))
	check(worst < 0.04, "pictures are shown at full strength (off by %.3f)" % worst)


func _average(image: Image, center: Vector2, reach: float) -> Vector3:
	var total := Vector3.ZERO
	var count := 0
	for y in range(int(center.y - reach), int(center.y + reach) + 1):
		for x in range(int(center.x - reach), int(center.x + reach) + 1):
			var color := image.get_pixel(x, y)
			total += Vector3(color.r, color.g, color.b)
			count += 1
	return total / count
