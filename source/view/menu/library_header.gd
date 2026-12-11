extends Control

func _ready():
	resized.connect(queue_redraw)

func _draw():
	var points = PackedVector2Array([
		Vector2(4, 70), Vector2(size.x * 0.62, 70),
		Vector2(size.x * 0.71, 54), Vector2(size.x - 4, 54),
	])
	draw_polyline(points, Color(0.1, 0.75, 0.85, 0.14), 3.0, true)
	draw_polyline(points, Color("37cfe0"), 0.8, true)
