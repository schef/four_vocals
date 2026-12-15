extends Control

const LCD_INK = Color("101c0d")

@onready var song_list: VBoxContainer = %SongList
@onready var status: Label = %Status
@onready var import_button: Button = %ImportButton
@onready var file_dialog: FileDialog = %ImportDialog
@onready var delete_button: Button = %DeleteButton
@onready var hold_timer: Timer = %HoldTimer

var songs: Array = []
var busy = false
var pressed_style = StyleBoxFlat.new()
var card_style = StyleBoxFlat.new()
var delete_style = StyleBoxFlat.new()
var held_button: Button
var held_song: Dictionary = {}
var delete_card: Button
var delete_song: Dictionary = {}
var suppress_release = false
var player_style_scale = 1.0
var web_import_callback: JavaScriptObject

func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if not delete_song.is_empty():
			_clear_delete_selection()
		else:
			get_tree().quit()

func _ready():
	SongLibrary.configure_window(false)
	%AppVersion.text = "v%s" % ProjectSettings.get_setting("application/config/version", "development")
	%Case.add_theme_stylebox_override("panel", %Case.get_theme_stylebox("panel").duplicate())
	SongLibrary.screen_theme_changed.connect(_apply_screen_theme)
	_apply_screen_theme(SongLibrary.screen_theme_index)
	Engine.max_fps = 30
	card_style.bg_color = Color(0.06, 0.14, 0.06, 0.025)
	card_style.border_color = Color("30492b")
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(8)
	pressed_style.bg_color = Color(0.05, 0.45, 0.42, 0.26)
	pressed_style.border_color = Color("83f7ff")
	pressed_style.set_border_width_all(2)
	pressed_style.set_corner_radius_all(8)
	pressed_style.shadow_color = Color(0.3, 0.95, 1, 0.28)
	pressed_style.shadow_size = 3
	delete_style.bg_color = Color("41191e")
	delete_style.border_color = Color("ff534d")
	delete_style.set_border_width_all(2)
	delete_style.set_corner_radius_all(14)
	var delete_button_style = delete_style.duplicate()
	var import_style = import_button.get_theme_stylebox("normal")
	for corner in range(4):
		delete_button_style.set_corner_radius(corner, import_style.get_corner_radius(corner))
	delete_button.add_theme_stylebox_override("normal", delete_button_style)
	delete_button.add_theme_stylebox_override("hover", delete_button_style)
	delete_button.add_theme_stylebox_override("pressed", delete_button_style)
	delete_button.pressed.connect(_delete_selected_song)
	hold_timer.timeout.connect(_on_hold_timeout)
	%SongScroll.scroll_started.connect(_cancel_hold)
	resized.connect(_update_margins)
	_update_margins()
	import_button.pressed.connect(_choose_import)
	file_dialog.file_selected.connect(_import_song)
	_refresh()
	status.hide()

func _choose_import():
	if not OS.has_feature("web"):
		file_dialog.popup_centered_ratio(0.8)
		return
	web_import_callback = JavaScriptBridge.create_callback(_receive_web_import)
	JavaScriptBridge.get_interface("window").fourVocalsImport = web_import_callback
	JavaScriptBridge.eval("""
		const input = document.createElement('input');
		input.type = 'file';
		input.accept = '.fvsong';
		input.onchange = async () => {
			const file = input.files[0];
			if (!file) return;
			if (file.size > 512 * 1024 * 1024) {
				window.fourVocalsImport(null, 'The package exceeds the 512 MiB import limit.');
				return;
			}
			try {
				window.fourVocalsImport(await file.arrayBuffer(), '');
			} catch (error) {
				window.fourVocalsImport(null, 'Cannot read this file.');
			}
		};
		input.click();
	""")

func _receive_web_import(arguments: Array):
	if not str(arguments[1]).is_empty():
		status.text = str(arguments[1])
		status.show()
		return
	var path = "/tmp/four-vocals-browser-import.tmp"
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		status.text = "Cannot save the selected package."
		status.show()
		return
	file.store_buffer(JavaScriptBridge.js_buffer_to_packed_byte_array(arguments[0]))
	var error = file.get_error()
	file.close()
	if error == OK:
		await _import_song(path)
	else:
		status.text = "Cannot save the selected package."
		status.show()
	DirAccess.remove_absolute(path)

func _apply_screen_theme(index: int):
	var color = SongLibrary.SCREEN_THEME_COLORS[index]
	%Lcd.material.set_shader_parameter("background_color", color)
	%Lcd.material.set_shader_parameter("grid_color", Color(color.r * 0.10, color.g * 0.16, color.b * 0.10, 0.08))

func _update_margins():
	var margin = maxi(8, int((size.x - 480) / 2))
	var top = 10
	var bottom = 10
	var case_style: StyleBoxFlat = %Case.get_theme_stylebox("panel")
	case_style.content_margin_top = 32
	case_style.content_margin_bottom = 32
	if OS.has_feature("mobile"):
		margin = 0
		top = 0
		bottom = 0
		var safe_area = DisplayServer.get_display_safe_area()
		var window_size = get_window().size
		if window_size.y > 0 and safe_area.has_area():
			var ratio = size.y / window_size.y
			case_style.content_margin_top = maxf(32, ceili(safe_area.position.y * ratio) + 8)
			case_style.content_margin_bottom = maxf(32, ceili((window_size.y - safe_area.end.y) * ratio) + 8)
	%MarginContainer.add_theme_constant_override("margin_left", margin)
	%MarginContainer.add_theme_constant_override("margin_right", margin)
	%MarginContainer.add_theme_constant_override("margin_top", top)
	%MarginContainer.add_theme_constant_override("margin_bottom", bottom)
	_update_player_sizing()

func _update_player_sizing():
	var player_window_size = get_window().size
	if OS.has_feature("mobile"):
		player_window_size = Vector2i(maxi(player_window_size.x, player_window_size.y), mini(player_window_size.x, player_window_size.y))
	var player_scale = minf(player_window_size.x / 1920.0, player_window_size.y / 1080.0)
	var window_size = get_window().size
	var menu_scale = minf(window_size.x / maxf(size.x, 1.0), window_size.y / maxf(size.y, 1.0))
	if menu_scale <= 0 or player_scale <= 0:
		return
	# Match rendered player pixels, rather than comparing the two scenes' very
	# different logical viewport units. Song-card hit areas remain unchanged.
	player_style_scale = player_scale / menu_scale
	if OS.has_feature("web"):
		player_style_scale = maxf(player_style_scale, 0.5)
	%Title.add_theme_font_size_override("font_size", maxi(1, roundi(28 * player_style_scale)))
	%AppVersion.add_theme_font_size_override("font_size", maxi(1, roundi(20 * player_style_scale)))
	%AppVersion.offset_top = %Title.offset_top + %Title.get_theme_font_size("font_size") * 1.35 + 4 * player_style_scale
	%AppVersion.offset_bottom = %AppVersion.offset_top + maxi(10, ceili(24 * player_style_scale))
	%Subtitle.add_theme_font_size_override("font_size", maxi(1, roundi(28 * player_style_scale)))
	%HeaderCaption.add_theme_font_size_override("font_size", maxi(1, roundi(14 * player_style_scale)))
	import_button.add_theme_font_size_override("font_size", maxi(1, roundi(36 * player_style_scale)))
	delete_button.add_theme_font_size_override("font_size", maxi(1, roundi(36 * player_style_scale)))
	status.add_theme_font_size_override("font_size", maxi(1, roundi(20 * player_style_scale)))
	for card in song_list.get_children():
		for label in card.find_children("*", "Label", true, false):
			var font_size = 36 if label.name == "SongName" else 28
			label.add_theme_font_size_override("font_size", maxi(1, roundi(font_size * player_style_scale)))
	var picker = %ScreenThemeSelector
	picker.size = Vector2(340, 52)
	picker.pivot_offset = Vector2(170, 52)
	picker.scale = Vector2.ONE * player_style_scale
	%ScreenContent.add_theme_constant_override("margin_bottom", ceili(52 * player_style_scale) + 16)

func _refresh(reveal_path = ""):
	_clear_delete_selection()
	_cancel_hold()
	suppress_release = false
	songs = SongLibrary.entries()
	for child in song_list.get_children():
		song_list.remove_child(child)
		child.queue_free()
	for entry in songs:
		var button = _song_button(entry)
		button.button_down.connect(_begin_hold.bind(button, entry))
		button.button_up.connect(func(): hold_timer.stop())
		button.mouse_exited.connect(_on_card_exited.bind(button))
		button.pressed.connect(_on_card_pressed.bind(entry))
		song_list.add_child(button)
		if entry.path == reveal_path:
			%SongScroll.ensure_control_visible.call_deferred(button)

func _song_button(entry: Dictionary) -> Button:
	var button = Button.new()
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.custom_minimum_size.y = 70
	button.tooltip_text = entry.title
	button.add_theme_stylebox_override("normal", card_style)
	button.add_theme_stylebox_override("disabled", card_style)
	button.add_theme_stylebox_override("hover", pressed_style)
	button.add_theme_stylebox_override("focus", pressed_style)
	button.add_theme_stylebox_override("pressed", pressed_style)
	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12 if side in ["left", "right"] else 6)
	button.add_child(margin)
	var labels = VBoxContainer.new()
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_theme_constant_override("separation", 4)
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(labels)
	var title = Label.new()
	title.name = "SongName"
	title.text = entry.title
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 1
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", maxi(1, roundi(36 * player_style_scale)))
	title.add_theme_color_override("font_color", LCD_INK)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(title)
	var detail = Label.new()
	var source_label = "Included song" if entry.bundled else "Imported song"
	detail.text = "%s · v%s" % [source_label, entry.get("song_version", FvSong.DEFAULT_SONG_VERSION)]
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.add_theme_font_size_override("font_size", maxi(1, roundi(28 * player_style_scale)))
	detail.add_theme_color_override("font_color", LCD_INK)
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(detail)
	return button

func _begin_hold(button: Button, entry: Dictionary):
	if busy:
		return
	suppress_release = false
	held_button = button
	held_song = entry
	hold_timer.start()

func _cancel_hold():
	hold_timer.stop()
	held_button = null
	held_song = {}
	suppress_release = true

func _on_card_exited(button: Button):
	if held_button == button:
		_cancel_hold()

func _on_hold_timeout():
	if busy or not is_instance_valid(held_button):
		return
	_clear_delete_selection()
	delete_song = held_song
	delete_card = held_button
	suppress_release = true
	for style in ["normal", "hover", "pressed"]:
		delete_card.add_theme_stylebox_override(style, delete_style)
	delete_card.add_theme_stylebox_override("focus", delete_style)
	for label in delete_card.find_children("*", "Label", true, false):
		label.add_theme_color_override("font_color", Color("fff0e8"))
	delete_button.show()

func _clear_delete_selection():
	if is_instance_valid(delete_card):
		delete_card.add_theme_stylebox_override("normal", card_style)
		delete_card.add_theme_stylebox_override("hover", pressed_style)
		delete_card.add_theme_stylebox_override("focus", pressed_style)
		delete_card.add_theme_stylebox_override("pressed", pressed_style)
		for label in delete_card.find_children("*", "Label", true, false):
			label.add_theme_color_override("font_color", LCD_INK)
	delete_card = null
	delete_song = {}
	delete_button.hide()

func _on_card_pressed(entry: Dictionary):
	if suppress_release:
		return
	var was_selected = delete_song.get("path") == entry.path
	_clear_delete_selection()
	if not was_selected:
		_open_song(entry)

func _delete_selected_song():
	if busy or delete_song.is_empty():
		return
	var error = SongLibrary.delete_song(delete_song.path)
	if error != "":
		status.text = error
		status.show()
	else:
		_refresh()
		status.hide()

func _set_busy(value: bool):
	busy = value
	if value:
		_cancel_hold()
	import_button.disabled = value
	delete_button.disabled = value
	for button in song_list.get_children():
		button.disabled = value

func _open_song(entry: Dictionary):
	if busy:
		return
	_set_busy(true)
	status.show()
	status.text = "Loading " + entry.title + "…"
	if OS.has_feature("web"):
		status.text = "Preparing " + entry.title + " and audio…"
	await get_tree().process_frame
	var error = SongLibrary.select_song(entry.path)
	if error == "":
		var scene_error = get_tree().change_scene_to_file("res://source/view/main/main.tscn")
		if scene_error == OK:
			return
		error = "Cannot open the player."
	status.text = error
	_set_busy(false)

func _import_song(path: String):
	if busy:
		return
	_set_busy(true)
	status.show()
	status.text = "Validating and importing song…"
	await get_tree().process_frame
	var result = SongLibrary.import_song(path)
	if result.error != "":
		status.text = "Import failed: " + result.error
	else:
		_refresh(result.path)
		status.text = "This song is already in your library." if result.existing else "Song imported."
	_set_busy(false)
