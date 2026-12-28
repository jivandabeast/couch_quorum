class_name Seats
extends Control
## Ten seats showing which group sizes a game fits. Filled seats are playable
## counts, hollow ones are not, and the ringed seat is the current player filter.

const COUNT := 10

var fill := Color.WHITE:
	set(value):
		fill = value
		queue_redraw()
var ring := Color.WHITE:
	set(value):
		ring = value
		queue_redraw()
var low := 1
var high := COUNT
var chosen := 0
var radius := 5.0


func configure(game: Dictionary, chosen_count: int, seat_radius: float) -> void:
	low = int(game.min_players)
	high = int(game.max_players)
	chosen = chosen_count
	radius = seat_radius
	custom_minimum_size = Vector2(_step() * (COUNT - 1) + radius * 2.0, radius * 4.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _step() -> float:
	return radius * 2.9


func _draw() -> void:
	for i in COUNT:
		var center := Vector2(radius + i * _step(), size.y * 0.5)
		if i + 1 >= low and i + 1 <= high:
			draw_circle(center, radius, fill, true, -1.0, true)
		else:
			draw_circle(center, radius - 1.0, Color(fill, 0.45), false, 1.5, true)
		if i + 1 == chosen:
			draw_circle(center, radius + 3.5, ring, false, 2.0, true)
