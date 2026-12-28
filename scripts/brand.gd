class_name Brand
extends RefCounted
## Every brand decision lives here: name, colors, type and shared shapes.

const NAME := "Couch Quorum"

const NIGHT := Color("10231f")   # page
const FELT := Color("1b3a34")    # cards, buttons, panel
const FELT_LIGHT := Color("26504a")
const CREAM := Color("f6ebd9")   # text, focus
const INK := Color("0c1a17")     # text on bright color
const CORAL := Color("ff6b4a")   # the couch, active filters

const TYPE_COLORS := {
	"trivia": Color("6fb7e9"),
	"drawing": Color("f28cb1"),
	"writing": Color("f2b84b"),
	"sound": Color("6fd3a5"),
}
const OTHER_TYPE := Color("b7a0ee")

const MARK := preload("res://brand/mark.svg")
const DISPLAY_FONT := preload("res://brand/fonts/Montserrat-ExtraBold.otf")
const BODY_FONT := preload("res://brand/fonts/Montserrat-SemiBold.otf")


static func make_theme() -> Theme:
	var result := Theme.new()
	result.default_font = BODY_FONT
	result.default_font_size = 18
	result.set_color("font_color", "Label", CREAM)
	for state: String in ["font_color", "font_hover_color"]:
		result.set_color(state, "Button", CREAM)
	result.set_color("font_focus_color", "Button", INK)
	result.set_color("font_pressed_color", "Button", INK)
	result.set_color("font_hover_pressed_color", "Button", INK)
	result.set_stylebox("normal", "Button", pill(FELT))
	result.set_stylebox("hover", "Button", pill(FELT_LIGHT))
	result.set_stylebox("pressed", "Button", pill(CORAL))
	result.set_stylebox("focus", "Button", pill(CREAM))
	return result


## The color family a game belongs to, and the word for it.
static func type_of(game: Dictionary) -> String:
	for type: String in game.types:
		if TYPE_COLORS.has(type):
			return type
	return game.types[0] if not game.types.is_empty() else "party"


static func color_of(game: Dictionary) -> Color:
	return TYPE_COLORS.get(type_of(game), OTHER_TYPE)


static func box(fill: Color, radius := 16, border := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = border
	result.set_border_width_all(width)
	result.set_corner_radius_all(radius)
	return result


static func pill(fill: Color) -> StyleBoxFlat:
	var result := box(fill, 24)
	result.content_margin_left = 18
	result.content_margin_right = 18
	result.content_margin_top = 10
	result.content_margin_bottom = 10
	return result
