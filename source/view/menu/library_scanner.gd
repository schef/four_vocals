extends Control

var phase = 0.0
var lamp = StyleBoxFlat.new()

func _ready():
	lamp.set_corner_radius_all(1.5)
	lamp.shadow_size = 4

func _process(delta):
	phase = fposmod(phase + delta * 2.0, 6.0)
	queue_redraw()

func _draw():
	# A soft light travels across four segments and reverses at each end.
	var head = 3.0 - absf(phase - 3.0)
	var gap = 3.0
	var width = (size.x - gap * 3.0) / 4.0
	for index in range(4):
		var distance = absf(index - head)
		var brightness = exp(-distance * distance * 1.8)
		lamp.bg_color = Color("263c32").lerp(Color("79ffbb"), brightness)
		lamp.shadow_color = Color(0.2, 1.0, 0.62, brightness * 0.42)
		draw_style_box(lamp, Rect2(index * (width + gap), 0, width, size.y))
