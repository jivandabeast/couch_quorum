extends Control
## Controller-first launcher screen: filters on top, game grid left, details right.

const COLUMNS := 3
const REPEAT_DELAY := 0.38
const REPEAT_RATE := 0.11
const LAUNCH_LOCK_SECONDS := 6.0
const MAX_PLAYER_FILTER := 10
## Catalogue features worth showing when choosing a game.
const SHOWN_FEATURES := {
	"singlePlayer": "Solo play",
	"familyFriendly": "Family friendly",
	"mature": "Mature",
	"teamWork": "Teamwork",
	"audience": "Audience can join",
	"subtitles": "Subtitles",
}

var library := SteamLibrary.new()
var art: PackArt
var content: PackContent
var stills := Stills.new()
var updater := Updater.new()
var show_art := true
var check_updates := true
var save_path := "user://state.json"
var games: Array = []
var types: Array[String] = [""]
var favorites: Dictionary = {}

var players := 0
var type_index := 0
var installed_only := true
var favorites_only := false

var _grid: GridContainer
var _scroll: SwipeScroll
var _players_button: Button
var _type_button: Button
var _installed_button: Button
var _favorites_button: Button
var _art_button: Button
var _updates_button: Button
var _update_button: Button
var _logo: TextureRect
var _count: Label
var _empty: Label
var _title: Label
var _facts: Label
var _blurb: Label
var _seats: Seats
var _status: Label
var _overlay: ColorRect
var _overlay_label: Label
var _current: Dictionary = {}
var _window_focused := true
var _launching := false
var _held_side := -1
var _held_time := 0.0


func _ready() -> void:
	_bind_accept_button()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/games.json"))
	games = data.games
	games.sort_custom(func(a, b): return a.title.naturalnocasecmp_to(b.title) < 0)
	for game: Dictionary in games:
		for type: String in game.types:
			if not types.has(type):
				types.append(type)
	art = PackArt.new(library)
	content = PackContent.new(library)
	stills.made.connect(_on_still_made)
	_load_state()
	_build_ui()
	library.scan()
	refresh()
	updater.changed.connect(_show_update)
	add_child(updater)
	_show_update()
	if check_updates:
		updater.check()
	for arg in OS.get_cmdline_user_args():
		if arg == "--windowed":
			get_window().mode = Window.MODE_WINDOWED


func _exit_tree() -> void:
	stills.stop()


## Godot's built-in accept action has no gamepad button by default.
func _bind_accept_button() -> void:
	var event := InputEventJoypadButton.new()
	event.device = -1  # any controller
	event.button_index = JOY_BUTTON_A
	if not InputMap.action_has_event("ui_accept", event):
		InputMap.action_add_event("ui_accept", event)


func _notification(what: int) -> void:
	# Godot still receives gamepad input in the background, so without this
	# playing a game would also drive the launcher behind it.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_window_focused = false
		_update_input_lock()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_window_focused = true
		_update_input_lock()
		if is_node_ready():
			var before := library.installed.duplicate()
			library.scan()
			if library.installed != before:
				refresh()


func _update_input_lock() -> void:
	if is_inside_tree():
		get_viewport().gui_disable_input = _launching or not _window_focused


func _unhandled_input(event: InputEvent) -> void:
	if _launching or not _window_focused or event.is_echo() or not event.is_pressed():
		return
	var button := (event as InputEventJoypadButton).button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	var key := (event as InputEventKey).keycode if event is InputEventKey else KEY_NONE
	if button == JOY_BUTTON_X or key == KEY_F:
		_toggle_favorite()
	elif button == JOY_BUTTON_Y or key == KEY_R:
		_pick_random()
	elif button == JOY_BUTTON_LEFT_SHOULDER or key == KEY_Q:
		_step_players(-1)
	elif button == JOY_BUTTON_RIGHT_SHOULDER or key == KEY_E:
		_step_players(1)
	elif button == JOY_BUTTON_B or key == KEY_ESCAPE:
		_players_button.grab_focus()
	else:
		return
	get_viewport().set_input_as_handled()


## Repeats navigation while a direction is held; Godot only does this for keyboards.
func _process(delta: float) -> void:
	if updater.state == Updater.State.DOWNLOADING:
		_show_update()
	var side := -1
	if not _launching and _window_focused:
		side = _joypad_side()
	if side != _held_side:
		_held_side = side
		_held_time = 0.0
		return
	if side < 0:
		return
	_held_time += delta
	if _held_time < REPEAT_DELAY:
		return
	_held_time -= REPEAT_RATE
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		var next := focused.find_valid_focus_neighbor(side as Side)
		if next:
			next.grab_focus()


func _joypad_side() -> int:
	var devices := Input.get_connected_joypads()
	if devices.is_empty():
		devices = [0]
	for device in devices:
		var x := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP) or y < -0.6:
			return SIDE_TOP
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN) or y > 0.6:
			return SIDE_BOTTOM
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT) or x < -0.6:
			return SIDE_LEFT
		if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT) or x > 0.6:
			return SIDE_RIGHT
	return -1


func visible_games() -> Array:
	return games.filter(func(game: Dictionary) -> bool:
		if players > 0 and (players < int(game.min_players) or players > int(game.max_players)):
			return false
		if type_index > 0 and not game.types.has(types[type_index]):
			return false
		if installed_only and library.installed_edition(game).is_empty():
			return false
		return not favorites_only or favorites.has(game.id))


func refresh() -> void:
	var filter_focus := get_viewport().gui_get_focus_owner()
	var keep_filter := filter_focus != null and not filter_focus is GameCard
	var keep_id: String = _current.get("id", "")

	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()

	var target: GameCard
	for game: Dictionary in visible_games():
		var card := GameCard.new()
		var available := not library.installed_edition(game).is_empty()
		var picture := _picture_for(game) if show_art else null
		card.setup(game, available, favorites.has(game.id), players, picture)
		card.focus_entered.connect(_show_details.bind(game))
		# Follow real mouse movement only, not cards scrolling under a still pointer.
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseMotion and event.relative != Vector2.ZERO and not card.has_focus():
				_scroll.focus_in_place(card))
		card.pressed.connect(_activate.bind(game))
		_grid.add_child(card)
		if target == null or game.id == keep_id:
			target = card

	_count.text = "%d games" % _grid.get_child_count()
	_empty.visible = target == null
	_scroll.visible = target != null
	_players_button.text = "Players: %s" % ("Any" if players == 0 else str(players))
	_type_button.text = "Type: %s" % ("All" if type_index == 0 else types[type_index].capitalize())
	_installed_button.text = "Installed only" if installed_only else "Showing all"
	_favorites_button.text = "Favorites only" if favorites_only else "Favorites"

	_art_button.text = "Art: on" if show_art else "Art: off"
	_set_active(_players_button, players > 0)
	_set_active(_type_button, type_index > 0)
	_set_active(_favorites_button, favorites_only)

	if show_art:
		_make_stills()

	if target == null:
		_current = {}
		_blurb.text = ""
		_logo.visible = false
		_seats.visible = false
		_title.text = ""
		_facts.text = ""
		_status.text = ""
		if not keep_filter:
			_players_button.grab_focus()
	elif keep_filter:
		_show_details(target.game)
	else:
		target.grab_focus.call_deferred()


func _art_appid(game: Dictionary) -> int:
	var edition := library.installed_edition(game)
	return int((edition if not edition.is_empty() else game.installs[0]).appid)


## A still from the game itself if we have one, otherwise the pack's banner.
func _picture_for(game: Dictionary) -> Texture2D:
	var still := stills.texture(game, library.installed_edition(game))
	return still if still else art.banner(_art_appid(game))


func _make_stills() -> void:
	var wanted := []
	for game: Dictionary in games:
		var edition := library.installed_edition(game)
		if not edition.is_empty():
			wanted.append({"game": game, "edition": edition, "video": content.video(edition)})
	stills.make(wanted)


func _on_still_made(id: String) -> void:
	if not show_art:
		return
	for card: GameCard in _grid.get_children():
		if card.game.id == id:
			card.set_art(_picture_for(card.game))
	if _current.get("id", "") == id:
		_logo.texture = _picture_for(_current)


func _show_details(game: Dictionary) -> void:
	_current = game
	_title.text = game.title
	_logo.texture = _picture_for(game) if show_art else null
	_logo.visible = _logo.texture != null
	_seats.visible = true
	_seats.configure(game, players, 8.0)
	_seats.fill = Brand.color_of(game)
	_seats.ring = Brand.CREAM
	var edition := library.installed_edition(game)
	_blurb.text = content.description(edition)
	_blurb.visible = not _blurb.text.is_empty()
	var product: String = edition.product if not edition.is_empty() else game.installs[0].product
	var lines := PackedStringArray([
		"%s, about %d min" % [GameCard.players_text(game), int(game.minutes)],
		"%s, %s" % [product, ", ".join(game.types.map(func(t: String) -> String: return t.capitalize().to_lower()))],
	])
	var extras := PackedStringArray()
	for feature: String in SHOWN_FEATURES:
		if game.features.has(feature) or game.tags.has(feature):
			extras.append(SHOWN_FEATURES[feature])
	if not extras.is_empty():
		lines.append(", ".join(extras))
	_facts.text = "\n".join(lines)
	_status.text = "Ready to play" if not edition.is_empty() else "Not installed: A opens the install page in Steam"


func _activate(game: Dictionary) -> void:
	if _launching:
		return
	var edition := library.installed_edition(game)
	if edition.is_empty():
		if not library.open_url("steam://install/%d" % int(game.installs[0].appid)):
			_status.text = "Could not contact Steam"
		return
	var url := library.launch_url(edition)
	if url.is_empty():
		_status.text = "This game's files were not found"
		return
	if not library.open_url(url):
		_status.text = "Could not contact Steam"
		return
	_launching = true
	_overlay_label.text = "Starting %s..." % game.title
	_overlay.visible = true
	_update_input_lock()
	await get_tree().create_timer(LAUNCH_LOCK_SECONDS).timeout
	_launching = false
	_overlay.visible = false
	_update_input_lock()


func _toggle_updates() -> void:
	check_updates = not check_updates
	_save_state()
	if check_updates:
		updater.check()
	else:
		updater.dismiss()
	_show_update()


func _on_update_pressed() -> void:
	if updater.state == Updater.State.DONE:
		get_tree().quit()
	else:
		updater.install()


func _show_update() -> void:
	_updates_button.visible = not updater.app_path.is_empty()
	_updates_button.text = "v%s, updates %s" % [updater.version, "on" if check_updates else "off"]
	var offered := true
	match updater.state:
		Updater.State.AVAILABLE:
			_update_button.text = "Update to %s" % updater.latest
		Updater.State.DOWNLOADING:
			_update_button.text = "Updating: %d%%" % updater.percent()
		Updater.State.INSTALLING:
			_update_button.text = "Installing..."
		Updater.State.DONE:
			_update_button.text = "Updated. Quit to finish"
		Updater.State.FAILED:
			_update_button.text = "Update failed. Retry"
			_status.text = "Update: %s" % updater.problem
		_:
			offered = false
	if not offered and _update_button.has_focus():
		_players_button.grab_focus()
	_update_button.visible = offered


func _toggle_favorite() -> void:
	if _current.is_empty():
		return
	if favorites.has(_current.id):
		favorites.erase(_current.id)
	else:
		favorites[_current.id] = true
	_save_state()
	if favorites_only:
		refresh()
		return
	for card: GameCard in _grid.get_children():
		if card.game.id == _current.id:
			card.set_favorite(favorites.has(_current.id))


func _pick_random() -> void:
	if _grid.get_child_count() > 0:
		(_grid.get_children().pick_random() as GameCard).grab_focus()


func _step_players(step: int) -> void:
	players = wrapi(players + step, 0, MAX_PLAYER_FILTER + 1)
	refresh()


func _build_ui() -> void:
	theme = Brand.make_theme()
	RenderingServer.set_default_clear_color(Brand.NIGHT)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	margin.add_child(page)

	var header := HBoxContainer.new()
	page.add_child(header)
	header.add_theme_constant_override("separation", 14)
	var mark := TextureRect.new()
	mark.texture = Brand.MARK
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(62, 52)
	header.add_child(mark)
	var heading := _label(header, Brand.NAME, 36)
	heading.add_theme_font_override("font", Brand.DISPLAY_FONT)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count = _label(header, "", 20)
	_updates_button = _filter(header, _toggle_updates)
	_updates_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 12)
	page.add_child(filters)
	_players_button = _filter(filters, func() -> void: _step_players(1))
	_type_button = _filter(filters, func() -> void:
		type_index = (type_index + 1) % types.size()
		refresh())
	_installed_button = _filter(filters, func() -> void:
		installed_only = not installed_only
		refresh())
	_favorites_button = _filter(filters, func() -> void:
		favorites_only = not favorites_only
		refresh())
	_art_button = _filter(filters, func() -> void:
		show_art = not show_art
		_save_state()
		refresh())
	_filter(filters, _pick_random).text = "Surprise me"
	_filter(filters, func() -> void: get_tree().quit()).text = "Quit"
	_update_button = _filter(filters, _on_update_pressed)
	_set_active(_update_button, true)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	page.add_child(body)
	_scroll = SwipeScroll.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	_scroll.add_child(_grid)
	_empty = _label(body, "No quorum. Try fewer filters.", 24)
	_empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 340
	var box := Brand.box(Brand.FELT, 20)
	box.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", box)
	body.add_child(panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 10)
	panel.add_child(details)
	_logo = TextureRect.new()
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_logo.custom_minimum_size.y = 164
	details.add_child(_logo)
	_title = _label(details, "", 26)
	_title.add_theme_font_override("font", Brand.DISPLAY_FONT)
	_seats = Seats.new()
	details.add_child(_seats)
	_blurb = _label(details, "", 16)
	_facts = _label(details, "", 16)
	_facts.modulate.a = 0.8
	_facts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Trim rather than grow, so long details can never resize the page.
	_facts.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status = _label(details, "", 18)
	_status.add_theme_color_override("font_color", Brand.TYPE_COLORS.sound)
	for label: Label in [_title, _blurb, _facts, _status]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 10)
	page.add_child(hints)
	for hint: Array in [["A", "Select"], ["X", "Favorite"], ["Y", "Surprise me"], ["LB", ""], ["RB", "Players"], ["B", "Filters"]]:
		_hint(hints, hint[0], hint[1])

	_overlay = ColorRect.new()
	_overlay.color = Color(Brand.NIGHT, 0.94)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)
	_overlay_label = _label(_overlay, "", 40)
	_overlay_label.add_theme_font_override("font", Brand.DISPLAY_FONT)
	_overlay_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _label(parent: Node, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _filter(parent: Node, action: Callable) -> Button:
	var button := Button.new()
	button.pressed.connect(action)
	parent.add_child(button)
	return button


## Marks a filter that is currently narrowing the list.
func _set_active(button: Button, active: bool) -> void:
	button.add_theme_color_override("font_color", Brand.CORAL if active else Brand.CREAM)


func _hint(parent: Node, button: String, meaning: String) -> void:
	var badge := _label(parent, button, 15)
	badge.add_theme_color_override("font_color", Brand.INK)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.custom_minimum_size.x = 28
	var shape := Brand.box(Brand.CREAM, 14)
	shape.content_margin_left = 8
	shape.content_margin_right = 8
	shape.content_margin_top = 4
	shape.content_margin_bottom = 4
	badge.add_theme_stylebox_override("normal", shape)
	if not meaning.is_empty():
		_label(parent, meaning + "    ", 16)


func _load_state() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var state: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if state is Dictionary:
		for id: String in state.get("favorites", []):
			favorites[id] = true
		show_art = state.get("show_art", true)
		check_updates = state.get("check_updates", true)


func _save_state() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"favorites": favorites.keys(), "show_art": show_art, "check_updates": check_updates}))
