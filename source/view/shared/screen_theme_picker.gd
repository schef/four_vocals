extends PanelContainer

signal color_button_down
signal color_button_up

@onready var library = get_node("/root/SongLibrary")
var buttons: Array[Button] = []

func _ready():
	for index in range(library.SCREEN_THEME_COLORS.size()):
		var button = Button.new()
		button.custom_minimum_size = Vector2(44, 44)
		button.tooltip_text = library.SCREEN_THEME_NAMES[index] + " screen"
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		for style in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		button.pressed.connect(_select_color.bind(index))
		button.button_down.connect(color_button_down.emit)
		button.button_up.connect(color_button_up.emit)
		button.focus_entered.connect(_refresh)
		button.focus_exited.connect(_refresh)
		$HBoxContainer.add_child(button)
		var indicator = Panel.new()
		indicator.name = "Color"
		indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indicator.set_anchors_preset(Control.PRESET_CENTER)
		indicator.offset_left = -14
		indicator.offset_top = -14
		indicator.offset_right = 14
		indicator.offset_bottom = 14
		button.add_child(indicator)
		buttons.append(button)
	library.screen_theme_changed.connect(_refresh)
	_refresh()

func _select_color(index: int):
	library.set_screen_theme(index)

func _refresh(_index = -1):
	for index in range(buttons.size()):
		var selected = index == library.screen_theme_index
		buttons[index].get_node("Color").add_theme_stylebox_override("panel", _button_style(library.SCREEN_THEME_COLORS[index], selected or buttons[index].has_focus()))

func _button_style(color: Color, selected: bool) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(14)
	style.shadow_color = Color(color, 0.65)
	style.shadow_size = 6
	style.set_border_width_all(2)
	style.border_color = Color(0.98, 1.0, 0.9, 1) if selected else Color(0, 0, 0, 0.8)
	return style
