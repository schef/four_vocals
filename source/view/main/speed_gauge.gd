class_name SpeedGauge extends Control

@export var speed_percent = 100.0
@export var min_speed_percent = 0.0
@export var max_speed_percent = 100.0

const NORMAL_COLOR = Color(0.0901961, 0.65098, 1, 1)
const FAST_COLOR = Color(1.0, 0.18, 0.15, 1)

var arc_color = NORMAL_COLOR
var tick_color = Color(0.72, 0.82, 0.95, 0.65)
var dim_tick_color = Color(0.45, 0.55, 0.68, 0.35)
var knob_color = Color(0.75, 0.9, 1, 1)

func set_speed_percent(value):
	speed_percent = value
	arc_color = FAST_COLOR if speed_percent > 100.0 else NORMAL_COLOR
	tick_color = Color(arc_color.lightened(0.65), 0.65)
	knob_color = arc_color.lightened(0.72)
	queue_redraw()

func _draw():
	var center = Vector2(size.x * 0.5, size.y * 0.82)
	var radius = min(size.x * 0.31, size.y * 0.62)
	var start_angle = deg_to_rad(180.0)
	var end_angle = deg_to_rad(360.0)
	var speed_ratio = 0.0
	if max_speed_percent > min_speed_percent:
		speed_ratio = (speed_percent - min_speed_percent) / (max_speed_percent - min_speed_percent)
		if speed_ratio < 0.0:
			speed_ratio = 0.0
		if speed_ratio > 1.0:
			speed_ratio = 1.0
	var current_angle = lerpf(start_angle, end_angle, speed_ratio)
	var arc_radius = radius + 7.0
	var tick_radius = radius - 3.0
	draw_arc(center, arc_radius, start_angle, end_angle, 96, Color(0.04, 0.08, 0.12, 0.9), 6.0, true)
	draw_arc(center, arc_radius, start_angle, current_angle, 96, Color(arc_color, 0.24), 13.0, true)
	draw_arc(center, arc_radius, start_angle, current_angle, 96, arc_color, 8.0, true)
	for index in range(9):
		var tick_ratio = float(index) / 8.0
		var tick_angle = lerpf(start_angle, end_angle, tick_ratio)
		var tick_direction = Vector2(cos(tick_angle), sin(tick_angle))
		var tick_outer = center + tick_direction * (tick_radius + 2.0)
		var tick_inner = center + tick_direction * (tick_radius - 2.0)
		var current_tick_color = dim_tick_color
		if tick_ratio <= speed_ratio:
			current_tick_color = tick_color
		draw_line(tick_inner, tick_outer, current_tick_color, 2.0, true)
	var knob_direction = Vector2(cos(current_angle), sin(current_angle))
	var knob_position = center + knob_direction * arc_radius
	draw_circle(knob_position, 13.0, Color(arc_color, 0.32))
	draw_circle(knob_position, 8.0, knob_color)
	draw_circle(knob_position, 4.0, Color(1, 1, 1, 1))
