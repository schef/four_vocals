extends PanelContainer

const SCREW_INSET = 18.0

func _ready():
	resized.connect(queue_redraw)

func _draw():
	var corners = [
		Vector2(SCREW_INSET, SCREW_INSET),
		Vector2(size.x - SCREW_INSET, SCREW_INSET),
		Vector2(SCREW_INSET, size.y - SCREW_INSET),
		Vector2(size.x - SCREW_INSET, size.y - SCREW_INSET),
	]
	for center in corners:
		draw_circle(center + Vector2(0, 1), 6.5, Color(0, 0, 0, 0.8))
		draw_circle(center, 5.5, Color("35403b"))
		draw_circle(center, 4.5, Color("151b18"))
		draw_arc(center, 4.7, PI, TAU, 16, Color("69756c"), 0.8, true)
		draw_line(center - Vector2(2.5, 0), center + Vector2(2.5, 0), Color("030605"), 1.5, true)
		draw_line(center - Vector2(0, 2.5), center + Vector2(0, 2.5), Color("030605"), 1.5, true)
