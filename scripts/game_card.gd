class_name GameCard
extends Button
## One focusable tile, dark until focused, then lit in its type's color.
## Plain cards show type, title and seats. Cards with art put a clean picture
## above a text strip, because most game art already contains a logo.

const BORDER := 4
const PLAIN_HEIGHT := 132
const ART_HEIGHT := 196
const STRIP_HEIGHT := 62
const ART_SHADER := preload("res://scripts/card_art.gdshader")

var game: Dictionary
var _title: Label
var _type: Label
var _range: Label
var _seats: Seats
var _star: Star
var _picture: TextureRect


func setup(data: Dictionary, available: bool, favorite: bool, players: int, art: Texture2D = null) -> void:
	game = data
	custom_minimum_size = Vector2(0, ART_HEIGHT if art else PLAIN_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true

	var color := Brand.color_of(game)
	add_theme_stylebox_override("normal", Brand.box(Brand.FELT))
	add_theme_stylebox_override("hover", Brand.box(Brand.FELT_LIGHT))
	add_theme_stylebox_override("pressed", Brand.box(color.darkened(0.15), 16, Brand.CREAM, BORDER))
	add_theme_stylebox_override("focus", Brand.box(color, 16, Brand.CREAM, BORDER))

	_seats = Seats.new()
	_seats.configure(game, players, 5.0)
	_seats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_star = Star.new()
	if art:
		_build_art(art)
	else:
		_build_plain()

	focus_entered.connect(_recolor)
	focus_exited.connect(_recolor)
	_recolor()
	set_favorite(favorite)
	if not available:
		modulate = Color(1, 1, 1, 0.5)


## Swaps in better art, such as a still that has just been made.
func set_art(art: Texture2D) -> void:
	if _picture and art:
		_picture.texture = art


func set_favorite(value: bool) -> void:
	# Fade instead of hiding, so the row keeps its height.
	_star.modulate.a = 1.0 if value else 0.0


static func range_text(data: Dictionary) -> String:
	if int(data.min_players) == int(data.max_players):
		return str(int(data.min_players))
	return "%d-%d" % [int(data.min_players), int(data.max_players)]


static func players_text(data: Dictionary) -> String:
	return range_text(data) + (" player" if int(data.max_players) == 1 else " players")


func _build_plain() -> void:
	var column := _column(14, 14, 2)
	var top := _row(column)
	_type = _label(top, Brand.type_of(game).capitalize(), 14)
	_type.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_star)
	_title = _label(column, game.title, 20)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.max_lines_visible = 2
	_title.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_finish(column)


func _build_art(art: Texture2D) -> void:
	_picture = TextureRect.new()
	_picture.texture = art
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var corners := ShaderMaterial.new()
	corners.shader = ART_SHADER
	_picture.material = corners
	_picture.resized.connect(func() -> void: corners.set_shader_parameter("size", _picture.size))
	add_child(_picture)
	# Inset so the focus border stays visible around the picture.
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, BORDER)
	_picture.offset_bottom = -STRIP_HEIGHT

	var column := _column(ART_HEIGHT - STRIP_HEIGHT + 5, 8, 0)
	var top := _row(column)
	_title = _label(top, game.title, 17)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_star)
	_finish(column)


func _finish(column: Control) -> void:
	_title.add_theme_font_override("font", Brand.DISPLAY_FONT)
	_title.add_theme_constant_override("line_spacing", -3)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var bottom := _row(column)
	bottom.add_child(_seats)
	_range = _label(bottom, range_text(game), 16)


func _recolor() -> void:
	var lit := has_focus()
	var text := Brand.INK if lit else Brand.CREAM
	var accent := Brand.INK if lit else Brand.color_of(game)
	_title.add_theme_color_override("font_color", text)
	_range.add_theme_color_override("font_color", text)
	if _type:
		_type.add_theme_color_override("font_color", accent)
	_seats.fill = accent
	_seats.ring = text
	_star.color = Brand.INK if lit else Brand.CORAL


func _column(top: int, bottom: int, separation: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	return column


func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row


func _label(parent: Node, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
