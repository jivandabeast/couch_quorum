class_name Star
extends Control
## Favorite marker.

var color := Brand.CORAL:
	set(value):
		color = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(24, 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var points := PackedVector2Array()
	for i in 10:
		var reach := 11.0 if i % 2 == 0 else 5.0
		points.append(size * 0.5 + Vector2.UP.rotated(i * PI / 5.0) * reach)
	draw_colored_polygon(points, color)
